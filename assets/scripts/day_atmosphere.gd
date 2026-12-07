extends Node

@export var transition_seconds: float = 1.5

var _sun: DirectionalLight3D = null
var _lamps: Array[Light3D] = []
var _environment: Environment = null
var _sky: ProceduralSkyMaterial = null

var _sun_base_energy: float = 1.0
var _sun_base_rotation: Vector3 = Vector3.ZERO
var _lamp_base_energy: Dictionary = {}
var _ambient_base: float = 1.0
var _sky_energy_base: float = 1.0

var _tween: Tween = null

func _ready() -> void:
	var level := get_parent()
	for node in level.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light == null:
			continue
		if _is_player_light(light):
			continue
		if light is DirectionalLight3D and _sun == null:
			_sun = light
			_sun_base_energy = light.light_energy
			_sun_base_rotation = light.rotation_degrees
		else:
			_lamps.append(light)
			_lamp_base_energy[light] = light.light_energy
	for node in level.find_children("*", "WorldEnvironment", true, false):
		var world_env := node as WorldEnvironment
		if world_env != null and world_env.environment != null:
			_environment = world_env.environment
			_ambient_base = world_env.environment.ambient_light_energy
			if _environment.sky != null and _environment.sky.sky_material is ProceduralSkyMaterial:
				_sky = _environment.sky.sky_material as ProceduralSkyMaterial
				_sky_energy_base = _sky.energy_multiplier
			break
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null:
		if cm.has_signal("hours_changed"):
			cm.connect("hours_changed", _on_hours_changed)
		if cm.has_signal("day_started"):
			cm.connect("day_started", _on_day_started)
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_signal("signal_requested"):
		dm.connect("signal_requested", _on_dialog_signal)
	_apply(false)

func _is_player_light(light: Light3D) -> bool:
	if light.is_in_group("player_flashlight"):
		return true
	var node := light.get_parent()
	while node != null:
		if node.is_in_group("player") or node.name == "Player":
			return true
		node = node.get_parent()
	return false

func _on_hours_changed(_hours: int) -> void:
	_apply(true)

func _on_day_started(_day: int) -> void:
	_apply(true)

func _on_dialog_signal(signal_name: String, _dialog_id: String, _line_id: String) -> void:
	var raw := signal_name.strip_edges()
	if raw.begins_with("SetFlag:power_restored") or raw.begins_with("SetFlag:blackout") or raw.begins_with("SetFlag:fuel_poured"):
		_apply(true)

func _preset_for_elapsed(elapsed: float) -> Dictionary:
	var morning := {
		"sun_energy": 1.15,
		"sun_color": Color(1.0, 0.58, 0.28, 1.0),
		"sun_pitch": -12.0,
		"lamp_ratio": 1.0,
		"ambient_ratio": 0.75,
		"sky_top": Color(0.45, 0.35, 0.55, 1.0),
		"sky_horizon": Color(0.98, 0.62, 0.35, 1.0),
		"sky_ground": Color(0.35, 0.25, 0.22, 1.0),
		"sky_energy": 0.7,
	}
	var noon := {
		"sun_energy": 1.35,
		"sun_color": Color(0.95, 0.97, 1.0, 1.0),
		"sun_pitch": -75.0,
		"lamp_ratio": 0.85,
		"ambient_ratio": 1.1,
		"sky_top": Color(0.22, 0.48, 0.95, 1.0),
		"sky_horizon": Color(0.72, 0.82, 0.95, 1.0),
		"sky_ground": Color(0.62, 0.66, 0.72, 1.0),
		"sky_energy": 1.1,
	}
	var evening := morning.duplicate()
	var night := {
		"sun_energy": 0.05,
		"sun_color": Color(0.35, 0.45, 0.75, 1.0),
		"sun_pitch": -8.0,
		"lamp_ratio": 0.55,
		"ambient_ratio": 0.18,
		"sky_top": Color(0.02, 0.03, 0.08, 1.0),
		"sky_horizon": Color(0.06, 0.08, 0.14, 1.0),
		"sky_ground": Color(0.01, 0.02, 0.04, 1.0),
		"sky_energy": 0.08,
	}

	if elapsed < 4.0:
		return morning
	if elapsed < 9.0:
		return noon
	if elapsed < 14.0:
		return evening
	return night

func _apply(animate: bool) -> void:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return
	var elapsed := float(cm.call("day_elapsed"))
	var blackout := false
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		blackout = bool(flags.get("blackout", false)) and not bool(flags.get("power_restored", false))
	var p: Dictionary = _preset_for_elapsed(elapsed).duplicate(true)
	if blackout:
		p["lamp_ratio"] = 0.0
		p["ambient_ratio"] = minf(float(p.get("ambient_ratio", 1.0)), 0.35)

	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not animate:
		_set_values(p)
		return
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _sun != null:
		_tween.tween_property(_sun, "light_energy", _sun_base_energy * float(p["sun_energy"]), transition_seconds)
		_tween.tween_property(_sun, "light_color", p["sun_color"], transition_seconds)
		var rot := _sun_base_rotation
		rot.x = float(p["sun_pitch"])
		_tween.tween_property(_sun, "rotation_degrees", rot, transition_seconds)
	for lamp in _lamps:
		if is_instance_valid(lamp):
			_tween.tween_property(lamp, "light_energy", float(_lamp_base_energy[lamp]) * float(p["lamp_ratio"]), transition_seconds)
	if _environment != null:
		_tween.tween_property(_environment, "ambient_light_energy", _ambient_base * float(p["ambient_ratio"]), transition_seconds)
	if _sky != null:
		_tween.tween_property(_sky, "sky_top_color", p["sky_top"], transition_seconds)
		_tween.tween_property(_sky, "sky_horizon_color", p["sky_horizon"], transition_seconds)
		_tween.tween_property(_sky, "ground_horizon_color", p["sky_ground"], transition_seconds)
		_tween.tween_property(_sky, "energy_multiplier", _sky_energy_base * float(p["sky_energy"]), transition_seconds)

func _set_values(p: Dictionary) -> void:
	if _sun != null:
		_sun.light_energy = _sun_base_energy * float(p["sun_energy"])
		_sun.light_color = p["sun_color"]
		var rot := _sun_base_rotation
		rot.x = float(p["sun_pitch"])
		_sun.rotation_degrees = rot
	for lamp in _lamps:
		if is_instance_valid(lamp):
			lamp.light_energy = float(_lamp_base_energy[lamp]) * float(p["lamp_ratio"])
	if _environment != null:
		_environment.ambient_light_energy = _ambient_base * float(p["ambient_ratio"])
	if _sky != null:
		_sky.sky_top_color = p["sky_top"]
		_sky.sky_horizon_color = p["sky_horizon"]
		_sky.ground_horizon_color = p["sky_ground"]
		_sky.energy_multiplier = _sky_energy_base * float(p["sky_energy"])

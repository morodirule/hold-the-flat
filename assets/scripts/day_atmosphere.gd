extends Node
## Atmosfera scen 3D zależna od godziny dnia kampanii.
##
## Wstaw jako dziecko poziomu (np. "DayAtmosphere") w scenach 3D. Skrypt sam
## znajduje DirectionalLight3D, pozostałe światła i WorldEnvironment w scenie.
## Im później w dniu, tym ciemniejsze światło: wieczorem ciepłe, w nocy
## chłodne. Bez CampaignManagera nic nie zmienia.

@export var evening_color: Color = Color(1.0, 0.62, 0.38)
@export var night_color: Color = Color(0.30, 0.38, 0.62)
## Minimalna jasność światła kierunkowego (dzień → noc).
@export var min_sun_ratio: float = 0.12
## Minimalna jasność lamp wnętrza (nie gasną całkiem, żeby dało się grać).
@export var min_lamp_ratio: float = 0.55
@export var transition_seconds: float = 1.2

var _sun: DirectionalLight3D = null
var _lamps: Array[Light3D] = []
var _environment: Environment = null
var _sun_base_energy: float = 1.0
var _sun_base_color: Color = Color.WHITE
var _lamp_base_energy: Dictionary = {}
var _ambient_base: float = 0.0
var _tween: Tween = null


func _ready() -> void:
	var level := get_parent()
	for node in level.find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light == null:
			continue
		if light is DirectionalLight3D and _sun == null:
			_sun = light
			_sun_base_energy = light.light_energy
			_sun_base_color = light.light_color
		else:
			_lamps.append(light)
			_lamp_base_energy[light] = light.light_energy
	for node in level.find_children("*", "WorldEnvironment", true, false):
		var world_env := node as WorldEnvironment
		if world_env != null and world_env.environment != null:
			_environment = world_env.environment
			_ambient_base = world_env.environment.ambient_light_energy
			break
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_signal("hours_changed"):
		cm.connect("hours_changed", _on_hours_changed)
	_apply(false)


func _on_hours_changed(_hours: int) -> void:
	_apply(true)


func _apply(animate: bool) -> void:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return
	var t := clampf(float(cm.call("day_elapsed")) / 24.0, 0.0, 1.0)
	var sun_ratio := lerpf(1.0, min_sun_ratio, smoothstep(0.18, 0.9, t))
	var lamp_ratio := lerpf(1.0, min_lamp_ratio, smoothstep(0.4, 1.0, t))
	var color := _sun_base_color
	if t > 0.45:
		color = _sun_base_color.lerp(evening_color, smoothstep(0.45, 0.7, t))
	if t > 0.7:
		color = color.lerp(night_color, smoothstep(0.7, 0.95, t))

	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not animate:
		_set_values(sun_ratio, lamp_ratio, color)
		return
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _sun != null:
		_tween.tween_property(_sun, "light_energy", _sun_base_energy * sun_ratio, transition_seconds)
		_tween.tween_property(_sun, "light_color", color, transition_seconds)
	for lamp in _lamps:
		if is_instance_valid(lamp):
			_tween.tween_property(lamp, "light_energy", float(_lamp_base_energy[lamp]) * lamp_ratio, transition_seconds)
	if _environment != null:
		_tween.tween_property(_environment, "ambient_light_energy", _ambient_base * sun_ratio, transition_seconds)


func _set_values(sun_ratio: float, lamp_ratio: float, color: Color) -> void:
	if _sun != null:
		_sun.light_energy = _sun_base_energy * sun_ratio
		_sun.light_color = color
	for lamp in _lamps:
		if is_instance_valid(lamp):
			lamp.light_energy = float(_lamp_base_energy[lamp]) * lamp_ratio
	if _environment != null:
		_environment.ambient_light_energy = _ambient_base * sun_ratio

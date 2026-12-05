extends Node
## Autoload: SettingsManager (musi być PRZED DialogManager na liście autoload).
## Trzyma ustawienia dostępności + zapisuje do user://settings.cfg.
## Inne systemy czytają przez SettingsManager.get_value(key) albo sygnał changed.

signal settings_changed(key: String)

const PATH := "user://settings.cfg"

const DEFAULTS := {
	"volume": 0.8,            # 0..1 Master
	"sfx_volume": 0.8,        # 0..1
	"fullscreen": false,
	"ui_scale": 1.0,          # 1.0..1.5 content_scale_factor
	"text_scale": 1.0,        # 1.0..1.5 mnożnik fontów dialogów/telefonu
	"post_process": true,     # RetroNTSC on/off
	"reduce_motion": false,   # bob off, instant phone/fade, no shake
	"dialog_speed": 2,        # 0=instant, 1=slow 20cps, 2=normal 45cps, 3=fast 90cps
	"auto_advance": false,    # automatyczne przewijanie linii bez wyborów
	"auto_advance_delay": 2.5,# sekundy po dopisaniu linii
	"mouse_sensitivity": 0.0025, # 0.0005..0.005
	"gamepad_look_speed": 2.2,  # 0.5..5.0 predkosc prawego analoga
	"invert_y": false,
	"fov": 70.0,              # 60..90 pole widzenia (POV)
	"high_contrast": false,   # mocniejszy kontrast dialogów/podpowiedzi
	"plain_font": false,      # SystemFont zamiast Video.otf (czytelność)
	"brightness": 1.0,        # 0.7..1.3 -> shader RetroNTSC brightness
	"language": "pl",         # pl/en (na razie menu + prompty)
	"hold_to_skip": false,    # przytrzymaj E zamiast klikania (motoryka)
}

var _data: Dictionary = {}


## Pozwala czytać ustawienia przez Object.get("key") — używane w wielu miejscach.
func _get(property: StringName) -> Variant:
	if _data.has(String(property)):
		return _data[String(property)]
	if DEFAULTS.has(String(property)):
		return DEFAULTS[String(property)]
	return null


func _set(property: StringName, value: Variant) -> bool:
	if DEFAULTS.has(String(property)):
		set_value(String(property), value)
		return true
	return false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_data = DEFAULTS.duplicate(true)
	load_settings()
	apply_all()


func get_value(key: String) -> Variant:
	return _data.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant) -> void:
	# Retro zawsze włączone, brak wyboru języka i brak reduce_motion:
	# wymuszamy stałe wartości niezależnie od starego cfg.
	if key == "post_process":
		value = true
	elif key == "reduce_motion":
		value = false
	elif key == "language":
		value = "pl"
	_data[key] = value
	save_settings()
	_apply_key(key)
	settings_changed.emit(key)


func get_text_cps() -> float:
	match int(_data.get("dialog_speed", 2)):
		0:
			return 9999.0
		1:
			return 20.0
		3:
			return 90.0
		_:
			return 45.0


func is_instant_text() -> bool:
	return int(_data.get("dialog_speed", 2)) == 0


func get_fade_duration(base: float) -> float:
	return base


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in _data.keys():
		cfg.set_value("accessibility", k, _data[k])
	cfg.save(PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in DEFAULTS.keys():
		_data[k] = cfg.get_value("accessibility", k, DEFAULTS[k])
	_normalize()


func _normalize() -> void:
	_data["volume"] = clampf(float(_data.get("volume", 0.8)), 0.0, 1.0)
	_data["sfx_volume"] = clampf(float(_data.get("sfx_volume", 0.8)), 0.0, 1.0)
	_data["ui_scale"] = clampf(float(_data.get("ui_scale", 1.0)), 1.0, 1.5)
	_data["text_scale"] = clampf(float(_data.get("text_scale", 1.0)), 1.0, 1.5)
	_data["mouse_sensitivity"] = clampf(float(_data.get("mouse_sensitivity", 0.0025)), 0.0005, 0.005)
	_data["gamepad_look_speed"] = clampf(float(_data.get("gamepad_look_speed", 2.2)), 0.5, 5.0)
	_data["fov"] = clampf(float(_data.get("fov", 70.0)), 60.0, 90.0)
	_data["brightness"] = clampf(float(_data.get("brightness", 1.0)), 0.7, 1.3)
	_data["auto_advance_delay"] = clampf(float(_data.get("auto_advance_delay", 2.5)), 1.0, 8.0)
	if int(_data.get("dialog_speed", 2)) < 0 or int(_data.get("dialog_speed", 2)) > 3:
		_data["dialog_speed"] = 2
	if str(_data.get("language", "pl")) not in ["pl", "en"]:
		_data["language"] = "pl"
	# Retro zawsze włączone, brak reduce_motion i tylko PL.
	_data["post_process"] = true
	_data["reduce_motion"] = false
	_data["language"] = "pl"


func apply_all() -> void:
	_apply_key("volume")
	_apply_key("fullscreen")
	_apply_key("ui_scale")
	_apply_key("post_process")
	_apply_key("brightness")


func _apply_key(key: String) -> void:
	match key:
		"volume":
			var v := clampf(float(_data.get("volume", 0.8)), 0.0, 1.0)
			AudioServer.set_bus_volume_db(0, -80.0 if v <= 0.001 else linear_to_db(v))
			var sfx := clampf(float(_data.get("sfx_volume", 0.8)), 0.0, 1.0)
			var idx := AudioServer.get_bus_index("SFX")
			if idx >= 0:
				AudioServer.set_bus_volume_db(idx, -80.0 if sfx <= 0.001 else linear_to_db(sfx))
		"sfx_volume":
			_apply_key("volume")
		"fullscreen":
			_apply_fullscreen()
		"ui_scale":
			_apply_ui_scale()
		"post_process", "reduce_motion", "brightness":
			_apply_post_process()
		"text_scale", "high_contrast", "plain_font", "dialog_speed":
			pass # czytane na bieżąco przez DialogUI / telefon


func _apply_fullscreen() -> void:
	if not is_inside_tree():
		return
	# Headless / brak okna (selftest) — pomiń.
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if bool(_data.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED
	)


func _apply_ui_scale() -> void:
	if not is_inside_tree():
		return
	var w := get_window()
	if w != null:
		w.content_scale_factor = clampf(float(_data.get("ui_scale", 1.0)), 1.0, 1.5)


func _apply_post_process() -> void:
	if not is_inside_tree():
		return
	var bright := clampf(float(_data.get("brightness", 1.0)), 0.7, 1.3)
	for n in get_tree().get_nodes_in_group("retro_ntsc"):
		if "enabled" in n:
			n.set("enabled", true)
		if "brightness" in n:
			n.set("brightness", bright)

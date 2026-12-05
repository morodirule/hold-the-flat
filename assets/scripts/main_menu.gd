extends Control
## Main menu logic for res://assets/scenes/main_menu.tscn
## Wires up Graj / Ustawienia / Wyjscie buttons and the settings overlay
## (volume slider, fullscreen toggle, back button).

@export var first_scene_path: String = "res://assets/scenes/mieszkanie.tscn"

@onready var _graj_button: TextureButton = $Background/GrajButton
@onready var _ustawienia_button: TextureButton = $Background/UstawieniaButton
@onready var _wyjscie_button: TextureButton = $Background/WyjscieButton
@onready var _settings_overlay: Control = $SettingsOverlay
@onready var _volume_slider: HSlider = $SettingsOverlay/Center/SettingsPanel/SettingsVBox/VolumeRow/VolumeSlider
@onready var _fullscreen_check: CheckButton = $SettingsOverlay/Center/SettingsPanel/SettingsVBox/FullscreenCheck
@onready var _back_button: Button = $SettingsOverlay/Center/SettingsPanel/SettingsVBox/BackButton


func _ready() -> void:
	_graj_button.pressed.connect(_on_graj_pressed)
	_ustawienia_button.pressed.connect(_on_ustawienia_pressed)
	_wyjscie_button.pressed.connect(_on_wyjscie_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_volume_slider.value_changed.connect(_on_volume_changed)
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)

	# Sync settings UI with current state.
	_volume_slider.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	_fullscreen_check.set_pressed_no_signal(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)

	_settings_overlay.visible = false
	_graj_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _settings_overlay.visible:
		_settings_overlay.visible = false
		_ustawienia_button.grab_focus()
		get_viewport().set_input_as_handled()


func _on_graj_pressed() -> void:
	var fade = get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		await fade.fade_to_scene(first_scene_path)
		return
	var error := get_tree().change_scene_to_file(first_scene_path)
	if error != OK:
		push_error("MainMenu: nie udalo sie zaladowac sceny: %s" % first_scene_path)


func _on_ustawienia_pressed() -> void:
	_settings_overlay.visible = true
	_back_button.grab_focus()


func _on_wyjscie_pressed() -> void:
	get_tree().quit()


func _on_back_pressed() -> void:
	_settings_overlay.visible = false
	_ustawienia_button.grab_focus()


func _on_volume_changed(value: float) -> void:
	var db := -80.0 if value <= 0.001 else linear_to_db(value)
	AudioServer.set_bus_volume_db(0, db)


func _on_fullscreen_toggled(enabled: bool) -> void:
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	)

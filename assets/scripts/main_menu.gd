extends Control
## Main menu logic for res://assets/scenes/main_menu.tscn
## Wires up Graj / Ustawienia / Wyjscie buttons and the settings overlay
## (volume slider, fullscreen toggle, back button).

@export var first_scene_path: String = "res://assets/scenes/mieszkanie.tscn"
@export var hover_scale: float = 1.06
@export var hover_duration: float = 0.12
@export var press_scale: float = 0.96
@export var hover_brighten: float = 1.12

@onready var _graj_button: TextureButton = $Background/GrajButton
@onready var _ustawienia_button: TextureButton = $Background/UstawieniaButton
@onready var _wyjscie_button: TextureButton = $Background/WyjscieButton
@onready var _settings_overlay: Control = $SettingsOverlay
@onready var _volume_slider: HSlider = $SettingsOverlay/Center/SettingsPanel/SettingsVBox/VolumeRow/VolumeSlider
@onready var _fullscreen_check: CheckButton = $SettingsOverlay/Center/SettingsPanel/SettingsVBox/FullscreenCheck
@onready var _back_button: Button = $SettingsOverlay/Center/SettingsPanel/SettingsVBox/BackButton


var _base_scales: Dictionary = {}
var _hover_tweens: Dictionary = {}


func _ready() -> void:
	_graj_button.pressed.connect(_on_graj_pressed)
	_ustawienia_button.pressed.connect(_on_ustawienia_pressed)
	_wyjscie_button.pressed.connect(_on_wyjscie_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_volume_slider.value_changed.connect(_on_volume_changed)
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)

	for button in [_graj_button, _ustawienia_button, _wyjscie_button]:
		_setup_hover_button(button)
	# Pivot must be centered after layout, otherwise scale grows from top-left.
	await get_tree().process_frame
	_center_pivots()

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


func _setup_hover_button(button: TextureButton) -> void:
	_base_scales[button] = button.scale
	button.pivot_offset = button.size * 0.5
	button.resized.connect(_on_menu_button_resized.bind(button))
	button.mouse_entered.connect(_on_menu_button_hover.bind(button, true))
	button.mouse_exited.connect(_on_menu_button_hover.bind(button, false))
	button.focus_entered.connect(_on_menu_button_hover.bind(button, true))
	button.focus_exited.connect(_on_menu_button_hover.bind(button, false))
	button.button_down.connect(_on_menu_button_press.bind(button, true))
	button.button_up.connect(_on_menu_button_press.bind(button, false))


func _center_pivots() -> void:
	for button in [_graj_button, _ustawienia_button, _wyjscie_button]:
		if is_instance_valid(button):
			button.pivot_offset = button.size * 0.5


func _on_menu_button_resized(button: TextureButton) -> void:
	# Keep scaling centered when layout changes; don't fight an active hover tween.
	if not button.is_hovered() and not button.has_focus():
		button.pivot_offset = button.size * 0.5


func _on_menu_button_hover(button: TextureButton, hovering: bool) -> void:
	_play_hover_tween(button, hovering, button.is_pressed())


func _on_menu_button_press(button: TextureButton, pressed: bool) -> void:
	_play_hover_tween(button, button.is_hovered() or button.has_focus(), pressed)


func _play_hover_tween(button: TextureButton, hovering: bool, pressed: bool) -> void:
	if not _base_scales.has(button):
		return
	if _hover_tweens.has(button):
		var old_tween: Tween = _hover_tweens[button]
		if old_tween != null and old_tween.is_valid():
			old_tween.kill()
	button.pivot_offset = button.size * 0.5
	var base_scale: Vector2 = _base_scales[button]
	var target_scale := base_scale
	var target_modulate := Color.WHITE
	if pressed:
		target_scale = base_scale * press_scale
		target_modulate = Color(0.92, 0.92, 0.92)
	elif hovering:
		target_scale = base_scale * hover_scale
		target_modulate = Color(hover_brighten, hover_brighten, hover_brighten * 0.98)
	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", target_scale, hover_duration)
	tween.tween_property(button, "modulate", target_modulate, hover_duration)
	_hover_tweens[button] = tween

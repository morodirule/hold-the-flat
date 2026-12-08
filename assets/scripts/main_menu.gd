extends Control

@export var first_scene_path: String = "res://assets/scenes/menus/prolog.tscn"
@export var hover_scale: float = 1.06
@export var hover_duration: float = 0.12
@export var press_scale: float = 0.96
@export var hover_brighten: float = 1.12

@onready var _graj_button: TextureButton = $MenuLayer/Background/GrajButton
@onready var _ustawienia_button: TextureButton = $MenuLayer/Background/UstawieniaButton
@onready var _wyjscie_button: TextureButton = $MenuLayer/Background/WyjscieButton
@onready var _settings_overlay: Control = $MenuLayer/SettingsOverlay
@onready var _fullscreen_check: CheckButton = $MenuLayer/SettingsOverlay/Center/SettingsPanel/SettingsVBox/FullscreenCheck
@onready var _back_button: Button = $MenuLayer/SettingsOverlay/Center/SettingsPanel/SettingsVBox/BackButton
@onready var _menu_layer: CanvasLayer = $MenuLayer

var _credits_overlay: Control
var _credits_button: Button
var _credits_back: Button
var _music: AudioStreamPlayer = null

var _base_scales: Dictionary = {}
var _hover_tweens: Dictionary = {}

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_graj_button.pressed.connect(_on_graj_pressed)
	_ustawienia_button.pressed.connect(_on_ustawienia_pressed)
	_wyjscie_button.pressed.connect(_on_wyjscie_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	_apply_accessible_names()
	_apply_menu_language()
	var loc := get_node_or_null("/root/Localization")
	if loc != null and loc.has_signal("language_changed"):
		loc.language_changed.connect(func(_locale: String) -> void:
			_apply_accessible_names()
			_apply_menu_language()
			_sync_credits_visibility()
		)

	for button in [_graj_button, _ustawienia_button, _wyjscie_button]:
		_setup_hover_button(button)
	await get_tree().process_frame
	_center_pivots()

	_sync_settings_ui()
	_build_accessibility_rows()
	_add_continue_button()
	_ensure_credits()
	_sync_credits_visibility()

	_settings_overlay.visible = false
	_play_music()
	_graj_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _credits_overlay != null and _credits_overlay.visible:
			_close_credits()
			get_viewport().set_input_as_handled()
			return
		if _settings_overlay.visible:
			_settings_overlay.visible = false
			_ustawienia_button.grab_focus()
			get_viewport().set_input_as_handled()

func _on_graj_pressed() -> void:
	_reset_run_state()
	var fade = get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		await fade.fade_to_scene(first_scene_path)
		return
	var error := get_tree().change_scene_to_file(first_scene_path)
	if error != OK:
		push_error("MainMenu: nie udalo sie zaladowac sceny: %s" % first_scene_path)

func _on_ustawienia_pressed() -> void:
	if _credits_overlay != null:
		_credits_overlay.visible = false
	_settings_overlay.visible = true
	_back_button.grab_focus()

func _ensure_credits() -> void:
	const Builder := preload("res://assets/scripts/credits_builder.gd")
	if _credits_overlay == null or not is_instance_valid(_credits_overlay):
		_credits_overlay = Builder.make_overlay()
		_menu_layer.add_child(_credits_overlay)
		_credits_back = _credits_overlay.get_meta("back_button") as Button
		_credits_back.pressed.connect(_close_credits)
	_add_credits_button()

func _add_credits_button() -> void:
	if _credits_button != null and is_instance_valid(_credits_button):
		return
	var btn := Button.new()
	btn.name = "NapisyButton"
	btn.text = Localization.t("NAPISY")
	btn.tooltip_text = Localization.t("Napisy — autorzy i podziękowania")
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	btn.add_theme_color_override("font_focus_color", Color(0.13, 0.1, 0.06))
	btn.add_theme_color_override("font_pressed_color", Color(0.02, 0.01, 0.0))
	btn.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.02))
	_apply_credits_button_style(btn)
	btn.anchor_left = 0.05416667
	btn.anchor_top = 0.88
	btn.anchor_right = 0.30
	btn.anchor_bottom = 0.96
	btn.offset_left = 0.0
	btn.offset_top = 0.0
	btn.offset_right = 0.0
	btn.offset_bottom = 0.0
	btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	btn.grow_vertical = Control.GROW_DIRECTION_BOTH
	btn.pressed.connect(_on_credits_pressed)
	var bg := _graj_button.get_parent()
	if bg != null:
		bg.add_child(btn)
	_credits_button = btn
	_sync_credits_visibility()

func _credits_enabled() -> bool:
	return false

func _sync_credits_visibility() -> void:
	if _credits_button != null and is_instance_valid(_credits_button):
		_credits_button.visible = _credits_enabled()

func _apply_credits_button_style(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.76, 0.71, 0.65, 1.0)
	normal.border_color = Color(0.16, 0.13, 0.1, 1.0)
	normal.set_border_width_all(2)
	normal.content_margin_left = 28.0
	normal.content_margin_top = 8.0
	normal.content_margin_right = 28.0
	normal.content_margin_bottom = 8.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.9, 0.85, 0.79, 1.0)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.6, 0.55, 0.49, 1.0)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)

func _on_credits_pressed() -> void:
	if not _credits_enabled():
		return
	_settings_overlay.visible = false
	if _credits_overlay != null:
		_credits_overlay.visible = true
		if _credits_back != null and is_instance_valid(_credits_back):
			_credits_back.grab_focus()

func _close_credits() -> void:
	if _credits_overlay != null:
		_credits_overlay.visible = false
	if _credits_button != null and is_instance_valid(_credits_button) and _credits_button.visible:
		_credits_button.grab_focus()
		return
	_graj_button.grab_focus()

func _on_wyjscie_pressed() -> void:
	get_tree().quit()


func _play_music() -> void:
	var stream := load("res://assets/sounds/Ost.wav") as AudioStream
	if stream == null:
		return
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.autoplay = true
	_music.bus = "Master"
	_music.finished.connect(_on_music_finished)
	add_child(_music)
	_music.play()


func _on_music_finished() -> void:
	if is_instance_valid(_music):
		_music.play()


func _on_back_pressed() -> void:
	_settings_overlay.visible = false
	_ustawienia_button.grab_focus()

func _on_fullscreen_toggled(enabled: bool) -> void:
	_settings_set("fullscreen", enabled)

func _sync_settings_ui() -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm == null:
		_fullscreen_check.set_pressed_no_signal(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	_fullscreen_check.set_pressed_no_signal(bool(sm.get("fullscreen")))

func _settings_set(key: String, value: Variant) -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("set_value"):
		sm.call("set_value", key, value)
	else:
		if key == "volume":
			var db := -80.0 if float(value) <= 0.001 else linear_to_db(float(value))
			AudioServer.set_bus_volume_db(0, db)
		elif key == "fullscreen":
			DisplayServer.window_set_mode(
				DisplayServer.WINDOW_MODE_FULLSCREEN if bool(value) else DisplayServer.WINDOW_MODE_WINDOWED
			)

func _build_accessibility_rows() -> void:
	var vbox := _back_button.get_parent() as VBoxContainer
	if vbox == null:
		return
	var back := _back_button
	if is_instance_valid(back) and back.get_parent() == vbox:
		vbox.remove_child(back)
	const Builder := preload("res://assets/scripts/settings_builder.gd")
	Builder.build_into(vbox)
	if is_instance_valid(back) and back.get_parent() != vbox:
		vbox.add_child(back)
	_sync_settings_ui()

func _apply_accessible_names() -> void:
	_graj_button.tooltip_text = Localization.t("Graj — rozpocznij grę")
	_ustawienia_button.tooltip_text = Localization.t("Ustawienia dostępności")
	_wyjscie_button.tooltip_text = Localization.t("Wyjście z gry")
	if is_instance_valid(_credits_button):
		_credits_button.tooltip_text = Localization.t("Napisy — autorzy i podziękowania")


func _apply_menu_language() -> void:
	var en := str(SettingsManager.get("language")) == "en"
	_set_menu_texture(_graj_button, "res://assets/ui/graj_en.png" if en else "res://assets/ui/graj.png")
	_set_menu_texture(_ustawienia_button, "res://assets/ui/ustawienia_en.png" if en else "res://assets/ui/ustawienia.png")
	_set_menu_texture(_wyjscie_button, "res://assets/ui/wyjscie_en.png" if en else "res://assets/ui/wyjscie.png")


func _set_menu_texture(button: TextureButton, path: String) -> void:
	if button == null or not ResourceLoader.exists(path):
		return
	var texture: Texture2D = load(path)
	button.texture_normal = texture
	button.texture_pressed = texture
	button.texture_hover = texture
	button.texture_focused = texture

func _add_continue_button() -> void:
	var sv := get_node_or_null("/root/SaveManager")
	if sv == null or not bool(sv.call("has_save")):
		return
	var btn := Button.new()
	btn.text = Localization.t("Kontynuuj — wczytaj zapis")
	btn.add_theme_font_size_override("font_size", 22)
	btn.pressed.connect(_on_continue_pressed)
	var bg := _graj_button.get_parent()
	if bg != null:
		bg.add_child(btn)
		btn.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		btn.offset_left = 60.0
		btn.offset_right = -60.0
		btn.offset_top = -70.0
		btn.offset_bottom = -20.0
	_update_continue_tooltip(btn)

func _update_continue_tooltip(btn: Button) -> void:
	var sv := get_node_or_null("/root/SaveManager")
	if sv != null and sv.has_method("save_summary"):
		btn.tooltip_text = str(sv.call("save_summary"))

func _on_continue_pressed() -> void:
	var sv := get_node_or_null("/root/SaveManager")
	if sv != null and sv.has_method("load_game"):
		if not bool(sv.call("load_game")):
			_graj_button.grab_focus()

func _reset_run_state() -> void:
	const ShopScript := preload("res://assets/scripts/shop_manager.gd")
	ShopScript.visited_shop_today = ""
	ShopScript.visited_day = -1
	ShopScript.claimed_items.clear()
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_method("reset"):
		tm.call("reset")
	elif tm != null and tm.has_method("reset_progress"):
		tm.call("reset_progress")
	var im := get_node_or_null("/root/InventoryManager")
	if im != null and im.has_method("reset"):
		im.call("reset")
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_method("reset_campaign"):
		cm.call("reset_campaign")
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("reset"):
		dm.call("reset")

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

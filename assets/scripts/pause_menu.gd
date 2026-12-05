extends Control
## Pauza wzorowana na main_menu, ale bez tła (przezroczysty dim zamiast obrazka).
## Scena: res://assets/scenes/menus/pause_menu.tscn
## Podpinana jako instancja pod węzeł UI w poziomach (mieszkanie, klatka, dwór).
##
## ESC (ui_cancel) pauzuje / wznawia. W trakcie dialogu (DialogManager.is_active)
## pauza jest ignorowana, żeby nie zamrozić okna dialogowego.
## Przycisk Wyjście zamyka grę (z aktywnym dialogiem: najpierw go anuluje).
## Osobny przycisk Menu wraca do menu głównego (też po anulowaniu dialogu),
## bo porzucenie bieżącej gry to inna decyzja niż zamknięcie aplikacji.

@export var main_menu_path: String = "res://assets/scenes/menus/main_menu.tscn"
@export var hover_scale: float = 1.06
@export var hover_duration: float = 0.12
@export var press_scale: float = 0.96
@export var hover_brighten: float = 1.12

@onready var _overlay: Control = $MenuLayer/PauseOverlay
@onready var _resume_button: TextureButton = $MenuLayer/PauseOverlay/Center/VBox/ResumeButton
@onready var _settings_button: TextureButton = $MenuLayer/PauseOverlay/Center/VBox/SettingsButton
@onready var _menu_button: Button = $MenuLayer/PauseOverlay/Center/VBox/MenuButton
@onready var _exit_button: TextureButton = $MenuLayer/PauseOverlay/Center/VBox/ExitButton
@onready var _settings_overlay: Control = $MenuLayer/PauseOverlay/SettingsOverlay
@onready var _fullscreen_check: CheckButton = $MenuLayer/PauseOverlay/SettingsOverlay/Center/SettingsPanel/SettingsVBox/FullscreenCheck
@onready var _back_button: Button = $MenuLayer/PauseOverlay/SettingsOverlay/Center/SettingsPanel/SettingsVBox/BackButton

var _is_paused: bool = false
var _base_scales: Dictionary = {}
var _hover_tweens: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Bezpiecznik: zmiana sceny zawsze startuje z odpauzowanym drzewem.
	get_tree().paused = false
	_resume_button.pressed.connect(resume_game)
	_settings_button.pressed.connect(_on_settings_pressed)
	_menu_button.pressed.connect(_on_menu_pressed)
	_exit_button.pressed.connect(_on_exit_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	_apply_accessible_names()

	for button in [_resume_button, _settings_button, _menu_button, _exit_button]:
		_setup_hover_button(button)
	# Pivot musi być wyśrodkowany po layoucie, inaczej skalowanie rośnie z rogu.
	await get_tree().process_frame
	_center_pivots()

	_sync_settings_ui()
	_build_accessibility_rows()

	_overlay.visible = false
	_settings_overlay.visible = false


func _input(event: InputEvent) -> void:
	# _input zamiast _unhandled_input, żeby ESC nie spadał dalej
	# (np. do mapy dworu, gdzie ESC wraca na klatkę).
	if event.is_action_pressed("ui_cancel"):
		if _settings_overlay.visible:
			_settings_overlay.visible = false
			_settings_button.grab_focus()
			get_viewport().set_input_as_handled()
		elif _is_paused:
			resume_game()
			get_viewport().set_input_as_handled()
		else:
			# Pauza dozwolona także w trakcie dialogu (DialogManager ma
			# PROCESS_ALWAYS, więc okno dialogu nie zamarza).
			pause_game()
			get_viewport().set_input_as_handled()


func pause_game() -> void:
	if _is_paused:
		return
	_is_paused = true
	_overlay.visible = true
	_settings_overlay.visible = false
	get_tree().paused = true
	_set_player_locked(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume_button.grab_focus()


func resume_game() -> void:
	if not _is_paused:
		return
	_is_paused = false
	_settings_overlay.visible = false
	_overlay.visible = false
	get_tree().paused = false
	if _is_dialog_active():
		# Dialog trzyma własny lock — nie odblokowuj gracza wbrew Managerowi.
		_set_player_locked(true)
	else:
		_set_player_locked(false)
	# Dialog wymaga widocznego kursora; wznowienie w dialogu go zostawia.
	if _is_dialog_active():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	# Sceny 3D grają z ukrytym kursorem, dwór (2D) z widocznym.
	if get_tree().get_nodes_in_group("player").is_empty():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_settings_pressed() -> void:
	_settings_overlay.visible = true
	_back_button.grab_focus()


func _on_exit_pressed() -> void:
	# Zamknij aplikację. Najpierw anuluj dialog i odpauzuj drzewo, żeby nic
	# nie zostało w połowie stanu (DialogManager.is_active itp.).
	_leave_pause_state()
	_close_active_dialog()
	get_tree().quit()


func _on_menu_pressed() -> void:
	# Powrót do menu głównego: anuluj dialog PRZED zmianą sceny, bo inaczej
	# `DialogManager.is_active` zostaje true i nowa scena jest zepsuta.
	_leave_pause_state()
	_close_active_dialog()
	# Zostaw gracza zablokowanego aż do zmiany sceny: w trakcie fade-out
	# scena gry dalej działa i odblokowany player łapałby mysz z powrotem.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var fade := get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		fade.call("fade_to_scene", main_menu_path)
		return
	if get_tree().change_scene_to_file(main_menu_path) != OK:
		push_error("PauseMenu: nie udalo sie zaladowac menu: %s" % main_menu_path)


func _leave_pause_state() -> void:
	# Odpauzuj PRZED zmianą sceny / quit: inaczej fade (tween) stanie,
	# a nowa scena wystartuje z zamrożonym drzewem.
	_is_paused = false
	_settings_overlay.visible = false
	_overlay.visible = false
	get_tree().paused = false


func _close_active_dialog() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("cancel_dialog"):
		# Gracz zostaje zablokowany: i tak wychodzimy ze sceny / zamykamy grę.
		dm.call("cancel_dialog", false)


func _on_back_pressed() -> void:
	_settings_overlay.visible = false
	_settings_button.grab_focus()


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
		return
	if key == "volume":
		var db := -80.0 if float(value) <= 0.001 else linear_to_db(float(value))
		AudioServer.set_bus_volume_db(0, db)
	elif key == "fullscreen":
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if bool(value) else DisplayServer.WINDOW_MODE_WINDOWED
		)


func _build_accessibility_rows() -> void:
	# Jak w main_menu: rodzic z żywego node'a, nie zahardkodowana ścieżka.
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


func _apply_accessible_names() -> void:
	_resume_button.tooltip_text = "Wróć — wznów grę"
	_settings_button.tooltip_text = "Ustawienia dostępności"
	_menu_button.tooltip_text = "Powrót do menu głównego — porzucisz bieżącą grę"
	_exit_button.tooltip_text = "Zamknij grę"


func _is_dialog_active() -> bool:
	var dm := get_node_or_null("/root/DialogManager")
	return dm != null and bool(dm.get("is_active"))


func _set_player_locked(locked: bool) -> void:
	for p in get_tree().get_nodes_in_group("player"):
		if "input_locked" in p:
			p.set("input_locked", locked)


func _setup_hover_button(button: BaseButton) -> void:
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
	for button in [_resume_button, _settings_button, _menu_button, _exit_button]:
		if is_instance_valid(button):
			button.pivot_offset = button.size * 0.5


func _on_menu_button_resized(button: BaseButton) -> void:
	# Trzymaj skalowanie wyśrodkowane; nie walcz z aktywnym tweenem hovera.
	if not button.is_hovered() and not button.has_focus():
		button.pivot_offset = button.size * 0.5


func _on_menu_button_hover(button: BaseButton, hovering: bool) -> void:
	_play_hover_tween(button, hovering, button.is_pressed())


func _on_menu_button_press(button: BaseButton, pressed: bool) -> void:
	_play_hover_tween(button, button.is_hovered() or button.has_focus(), pressed)


func _play_hover_tween(button: BaseButton, hovering: bool, pressed: bool) -> void:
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

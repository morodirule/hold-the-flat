extends Control
## UI dialogów. Scena: assets/ui/dialogi.tscn
## Rejestruje się w DialogManager i tylko renderuje — logika w Managerze.
## Dostępność: focusowalne wybory (pad/klawiatura), prędkość tekstu z ustawień,
## auto-advance, wysoki kontrast, skala tekstu, hold-to-skip.

@export var chars_per_second: float = 45.0

@onready var _prompt: Label = $DialogLayer/PromptLabel
@onready var _holdbar: ProgressBar = $DialogLayer/HoldProgress
@onready var _box: PanelContainer = $DialogLayer/DialogBox
@onready var _speaker: Label = $DialogLayer/DialogBox/VBox/SpeakerLabel
@onready var _text: RichTextLabel = $DialogLayer/DialogBox/VBox/TextLabel
@onready var _choices: VBoxContainer = $DialogLayer/DialogBox/VBox/ChoicesBox
@onready var _hint: Label = $DialogLayer/DialogBox/VBox/HintLabel
@onready var _arrow: TextureRect = $DialogLayer/ContinueArrow

var _manager: Node = null
var _settings: Node = null
var _current_speaker: String = ""
var _full_text: String = ""
var _typing: bool = false
var _visible_chars: float = 0.0
var _can_continue: bool = false
var _blink_time: float = 0.0
var _auto_time: float = 0.0
var _hold_time: float = 0.0
const HOLD_THRESHOLD := 0.45


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Grupa pozwala Managerowi znaleźć UI nawet przed/po rejestracji
	# (np. gdy dialog startuje w tej samej klatce co zmiana sceny).
	add_to_group("dialog_ui")
	_manager = get_node_or_null("/root/DialogManager")
	if _manager != null and _manager.has_method("register_ui"):
		_manager.call("register_ui", self)
	_settings = get_node_or_null("/root/SettingsManager")
	if _settings != null and _settings.has_signal("settings_changed"):
		_settings.settings_changed.connect(_on_settings_changed)
	_box.visible = false
	_prompt.visible = false
	_holdbar.visible = false
	_holdbar.min_value = 0.0
	_holdbar.max_value = 100.0
	_holdbar.value = 0.0
	_holdbar.show_percentage = false
	_arrow.visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	_box.gui_input.connect(_on_box_gui_input)
	_apply_text_settings()


## Wyjście sceny z dialogiem w trakcie fade/zmiany sceny. Podczas
## `change_scene_to_file` nowa scena (i jej Dialogi) jest dodawana ZANIM stara
## scena zostanie faktycznie zwolniona, więc `ui` może wskazywać już na nowe UI.
## Dlatego każdy `_exit_tree` UI anuluje aktywny dialog bezwarunkowo — inaczej
## `is_active` zostaje true bez okna i blokuje całą nową scenę.
func _exit_tree() -> void:
	if _manager == null or not is_instance_valid(_manager):
		return
	if _manager.has_method("cancel_dialog"):
		_manager.call("cancel_dialog")
	if _manager.get("ui") == self:
		_manager.set("ui", null)


func _process(delta: float) -> void:
	if _arrow.visible and not _reduce_motion():
		_blink_time += delta
		_arrow.modulate.a = 0.55 + 0.45 * sin(_blink_time * 5.0)
	elif _arrow.visible:
		_arrow.modulate.a = 1.0
	if _typing:
		_visible_chars += _current_cps() * delta
		_text.visible_characters = int(_visible_chars)
		if int(_visible_chars) >= _full_text.length():
			complete_line()
		return
	# Auto-advance dla linii bez wyborów (ustawienie dostępności).
	if _box.visible and _can_continue and _auto_enabled():
		_auto_time += delta
		if _auto_time >= _auto_delay():
			_auto_time = 0.0
			if _manager != null and _manager.has_method("advance"):
				_manager.call("advance")
	# Hold-to-skip: przytrzymanie E przewija (alternatywa motoryczna).
	if _box.visible and _can_continue and _hold_enabled():
		if Input.is_action_pressed("context") or Input.is_action_pressed("ui_accept"):
			_hold_time += delta
			if _hold_time >= HOLD_THRESHOLD:
				_hold_time = 0.0
				if _manager != null and _manager.has_method("advance"):
					_manager.call("advance")
		else:
			_hold_time = 0.0


func is_typing() -> bool:
	return _typing


func complete_line() -> void:
	_typing = false
	_text.visible_characters = -1
	_auto_time = 0.0
	_update_arrow()
	_play_blip()


func show_prompt(text: String) -> void:
	_prompt.text = "> " + text
	_prompt.visible = true


func hide_prompt() -> void:
	_prompt.visible = false
	hide_hold_progress()


func is_prompt_visible() -> bool:
	return is_instance_valid(_prompt) and _prompt.visible


## Wizualny pasek postępu hold-E (Interactable.hold_seconds).
## Pokazywany nad promptem, aktualizowany co klatkę podczas przytrzymania.
func show_hold_progress(ratio: float) -> void:
	if not is_instance_valid(_holdbar):
		return
	_holdbar.visible = true
	_holdbar.value = clampf(ratio, 0.0, 1.0) * 100.0


func hide_hold_progress() -> void:
	if is_instance_valid(_holdbar):
		_holdbar.visible = false


func show_line(speaker: String, text: String, choices: Array) -> void:
	hide_prompt()
	hide_hold_progress()
	_box.visible = true
	_auto_time = 0.0
	_hold_time = 0.0
	for child in _choices.get_children():
		child.queue_free()

	if speaker.strip_edges() == "":
		_speaker.visible = false
	else:
		_speaker.visible = true
		_speaker.text = speaker
	_current_speaker = speaker

	_apply_text_settings()
	_full_text = text
	_visible_chars = 0.0
	_text.text = text
	if text.length() > 0 and not _is_instant():
		_typing = true
		_text.visible_characters = 0
	else:
		_typing = false
		_text.visible_characters = -1

	_can_continue = choices.is_empty()
	_update_arrow()

	if choices.is_empty():
		_choices.visible = false
		_hint.visible = true
		_hint.text = _continue_hint()
	else:
		_choices.visible = true
		_hint.visible = true
		_hint.text = _choice_hint(choices.size())
		for i in choices.size():
			var c: Dictionary = choices[i]
			var btn := Button.new()
			btn.text = "%d. %s" % [i + 1, str(c.get("text", "..."))]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.focus_mode = FOCUS_ALL
			btn.mouse_filter = MOUSE_FILTER_STOP
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var idx := i
			btn.pressed.connect(func() -> void: _on_choice_pressed(idx))
			_choices.add_child(btn)
		# Focus na pierwszym wyborze: pad/strzałki działają od razu.
		await get_tree().process_frame
		if _choices.get_child_count() > 0:
			(_choices.get_child(0) as Control).grab_focus()
	if not _typing:
		_play_blip()


func hide_dialog() -> void:
	_box.visible = false
	hide_prompt()
	hide_hold_progress()
	_typing = false
	_can_continue = false
	_arrow.visible = false
	_auto_time = 0.0
	_hold_time = 0.0
	for child in _choices.get_children():
		child.queue_free()


func _update_arrow() -> void:
	_arrow.visible = _box.visible and _can_continue and not _typing


func _on_choice_pressed(index: int) -> void:
	_play_choice()
	if _manager != null and _manager.has_method("choose"):
		_manager.call("choose", index)


func _on_box_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _manager != null and _manager.has_method("advance"):
				_manager.call("advance")
			accept_event()


func _unhandled_input(event: InputEvent) -> void:
	# Strzałki góra/dół między wyborami, gdy dialog ma focus (pad/klawiatura).
	if not _box.visible or _choices.get_child_count() == 0:
		return
	if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_right"):
		_focus_neighbor(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_left"):
		_focus_neighbor(-1)
		get_viewport().set_input_as_handled()


func _focus_neighbor(dir: int) -> void:
	var kids := _choices.get_children()
	var cur := -1
	for i in kids.size():
		if (kids[i] as Control).has_focus():
			cur = i
			break
	var nxt := cur + dir
	if cur < 0:
		nxt = 0 if dir > 0 else kids.size() - 1
	nxt = clampi(nxt, 0, kids.size() - 1)
	(kids[nxt] as Control).grab_focus()


# --- ustawienia dostępności ---

func _on_settings_changed(_key: String) -> void:
	_apply_text_settings()


func _current_cps() -> float:
	if _settings != null and _settings.has_method("get_text_cps"):
		return float(_settings.call("get_text_cps"))
	return chars_per_second


func _is_instant() -> bool:
	if _settings != null and _settings.has_method("is_instant_text"):
		return bool(_settings.call("is_instant_text"))
	return false


func _auto_enabled() -> bool:
	return _settings != null and bool(_settings.get("auto_advance"))


func _auto_delay() -> float:
	if _settings == null:
		return 2.5
	return clampf(float(_settings.get("auto_advance_delay")), 1.0, 8.0)


func _hold_enabled() -> bool:
	return _settings != null and bool(_settings.get("hold_to_skip"))


func _reduce_motion() -> bool:
	return false


func _apply_text_settings() -> void:
	if _settings == null:
		return
	var ts := clampf(float(_settings.get("text_scale")), 1.0, 1.5)
	var hc := bool(_settings.get("high_contrast"))
	var plain := bool(_settings.get("plain_font"))
	var font: Font = null
	if plain:
		var sys := SystemFont.new()
		sys.font_names = ["Atkinson Hyperlegible", "Verdana", "DejaVu Sans"]
		font = sys
		_text.add_theme_font_override("normal_font", font)
		_text.add_theme_font_override("bold_font", font)
		_speaker.add_theme_font_override("font", font)
		_hint.add_theme_font_override("font", font)
		_prompt.add_theme_font_override("font", font)
	else:
		_text.remove_theme_font_override("normal_font")
		_text.remove_theme_font_override("bold_font")
		_speaker.remove_theme_font_override("font")
		_hint.remove_theme_font_override("font")
		_prompt.remove_theme_font_override("font")
	_text.add_theme_font_size_override("normal_font_size", int(22 * ts))
	_text.add_theme_font_size_override("bold_font_size", int(22 * ts))
	_speaker.add_theme_font_size_override("font_size", int(24 * ts))
	_hint.add_theme_font_size_override("font_size", int(15 * ts))
	_prompt.add_theme_font_size_override("font_size", int(22 * ts))
	if hc:
		_text.add_theme_color_override("default_color", Color(0, 0, 0))
		_hint.add_theme_color_override("font_color", Color(0, 0, 0))
		_box.modulate = Color(1.15, 1.15, 1.1)
	else:
		_text.remove_theme_color_override("default_color")
		_hint.remove_theme_color_override("font_color")
		_box.modulate = Color.WHITE
	_apply_speaker_color(hc)


## Kolor etykiety mówcy wg palety SpeakerColors. W trybie wysokiego kontrastu
## kolor jest przyciemniany, a etykieta dostaje czarny obrys dla czytelności.
func _apply_speaker_color(high_contrast: bool = false) -> void:
	var hc := high_contrast
	if _settings != null:
		hc = hc or bool(_settings.get("high_contrast"))
	var col := SpeakerColors.for_dialog(_current_speaker)
	if hc:
		col = col.darkened(0.25)
	_speaker.add_theme_color_override("font_color", col)
	if hc:
		_speaker.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_speaker.add_theme_constant_override("outline_size", 4)
	else:
		_speaker.remove_theme_color_override("font_outline_color")
		_speaker.add_theme_constant_override("outline_size", 0)


func _continue_hint() -> String:
	var en := _settings != null and str(_settings.get("language")) == "en"
	var key := _action_label("context")
	if _auto_enabled():
		if en:
			return "[%s / Space / click / pad A] — continue, auto: %.0f s" % [key, _auto_delay()]
		return "[%s / Spacja / klik / pad A] — dalej, auto: %.0f s" % [key, _auto_delay()]
	if en:
		return "[%s / Space / click / pad A] — continue" % key
	return "[%s / Spacja / klik / pad A] — dalej" % key


func _choice_hint(n: int) -> String:
	var en := _settings != null and str(_settings.get("language")) == "en"
	if en:
		return "Choose: click, 1-%d, arrows + Enter, pad" % n
	return "Wybierz odpowiedź: klik, 1-%d, strzałki + Enter, pad" % n


func _action_label(action: String) -> String:
	var events := InputMap.action_get_events(action)
	for e in events:
		if e is InputEventKey:
			return OS.get_keycode_string((e as InputEventKey).physical_keycode)
	return "E"


func _play_blip() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_dialog_blip"):
		am.call("play_dialog_blip")


func _play_choice() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_choice"):
		am.call("play_choice")

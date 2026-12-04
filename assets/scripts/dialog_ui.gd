extends Control
## UI dialogów. Scena: assets/ui/dialogi.tscn
## Rejestruje się w DialogManager i tylko renderuje — logika w Managerze.

@export var chars_per_second: float = 45.0

@onready var _prompt: Label = $DialogLayer/PromptLabel
@onready var _box: PanelContainer = $DialogLayer/DialogBox
@onready var _speaker: Label = $DialogLayer/DialogBox/VBox/SpeakerLabel
@onready var _text: RichTextLabel = $DialogLayer/DialogBox/VBox/TextLabel
@onready var _choices: VBoxContainer = $DialogLayer/DialogBox/VBox/ChoicesBox
@onready var _hint: Label = $DialogLayer/DialogBox/VBox/HintLabel
@onready var _arrow: TextureRect = $DialogLayer/ContinueArrow

var _manager: Node = null
var _full_text: String = ""
var _typing: bool = false
var _visible_chars: float = 0.0
var _can_continue: bool = false
var _blink_time: float = 0.0


func _ready() -> void:
	_manager = get_node_or_null("/root/DialogManager")
	if _manager != null and _manager.has_method("register_ui"):
		_manager.call("register_ui", self)
	_box.visible = false
	_prompt.visible = false
	_arrow.visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	# Klik LPM w dowolnym miejscu pudełka przesuwa dialog dalej.
	_box.gui_input.connect(_on_box_gui_input)


func _process(delta: float) -> void:
	# Pulsująca strzałka „dalej” (przewin dialog.png).
	if _arrow.visible:
		_blink_time += delta
		_arrow.modulate.a = 0.55 + 0.45 * sin(_blink_time * 5.0)
	if not _typing:
		return
	_visible_chars += chars_per_second * delta
	_text.visible_characters = int(_visible_chars)
	if int(_visible_chars) >= _full_text.length():
		complete_line()


func is_typing() -> bool:
	return _typing


func complete_line() -> void:
	_typing = false
	_text.visible_characters = -1
	_update_arrow()


func show_prompt(text: String) -> void:
	_prompt.text = text
	_prompt.visible = true


func hide_prompt() -> void:
	_prompt.visible = false


func show_line(speaker: String, text: String, choices: Array) -> void:
	hide_prompt()
	_box.visible = true
	# Wyczyść stare przyciski wyborów.
	for child in _choices.get_children():
		child.queue_free()

	if speaker.strip_edges() == "":
		_speaker.visible = false
	else:
		_speaker.visible = true
		_speaker.text = speaker

	_full_text = text
	_visible_chars = 0.0
	_text.text = text
	if text.length() > 0:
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
		_hint.text = "[E / Spacja / klik] — dalej"
	else:
		_choices.visible = true
		_hint.visible = true
		_hint.text = "Wybierz odpowiedź (klik lub 1-%d):" % choices.size()
		for i in choices.size():
			var c: Dictionary = choices[i]
			var btn := Button.new()
			btn.text = "%d. %s" % [i + 1, str(c.get("text", "..."))]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.focus_mode = FOCUS_NONE
			btn.mouse_filter = MOUSE_FILTER_STOP
			var idx := i
			btn.pressed.connect(func() -> void: _on_choice_pressed(idx))
			_choices.add_child(btn)


func hide_dialog() -> void:
	_box.visible = false
	hide_prompt()
	_typing = false
	_can_continue = false
	_arrow.visible = false
	for child in _choices.get_children():
		child.queue_free()


func _update_arrow() -> void:
	_arrow.visible = _box.visible and _can_continue and not _typing


func _on_choice_pressed(index: int) -> void:
	if _manager != null and _manager.has_method("choose"):
		_manager.call("choose", index)


func _on_box_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _manager != null and _manager.has_method("advance"):
				_manager.call("advance")
			accept_event()

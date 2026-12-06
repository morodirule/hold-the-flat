extends Node3D

@export var action_name: String = "context"
@export var open_angle: float = 90.0
@export var rotation_duration: float = 0.5
@export var hinge_side: int = 1 # -1 NA ODWROTNE DZWI
@export var max_interaction_distance: float = 1.5 # MAKS ZASIEG
@export var prompt_text: String = "[E] Otwórz / zamknij drzwi"
## Opcjonalnie: otwórz drzwi, gdy DialogManager wyemituje ten sygnał.
@export var open_on_signal: String = ""

var is_open: bool = false
var closed_rotation: float
var tween: Tween
var player: Node3D = null
var player_in_range: bool = false
var _manager: Node = null

func _ready() -> void:
	closed_rotation = rotation_degrees.y
	_manager = get_node_or_null("/root/DialogManager")

	for child in get_children():
		if child is CSGBox3D:
			child.position.x = (child.size.x / 2.0) * hinge_side

	if open_on_signal.strip_edges() != "" and _manager != null and _manager.has_signal("signal_requested"):
		_manager.signal_requested.connect(_on_dialog_signal)

	await get_tree().process_frame
	var players = get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		player = players[0]

func _process(_delta: float) -> void:
	if not player:
		return

	var distance = global_position.distance_to(player.global_position)
	var in_range = distance <= max_interaction_distance

	if in_range != player_in_range:
		player_in_range = in_range
		if player_in_range:
			_show_prompt()
		else:
			_clear_prompt()
	elif player_in_range:
		# Bezpiecznik: odśwież prompt, gdy dialog się skończył.
		if _manager != null and _manager.has_method("refresh_prompt_for") and not bool(_manager.get("is_active")):
			_manager.call("refresh_prompt_for", self, prompt_text)


func _show_prompt() -> void:
	if _manager == null or bool(_manager.get("is_active")):
		return
	if _manager.has_method("set_prompt"):
		_manager.call("set_prompt", prompt_text, self)


func _clear_prompt() -> void:
	if _manager != null and _manager.has_method("clear_prompt"):
		_manager.call("clear_prompt", self)

func _unhandled_input(event: InputEvent) -> void:
	if _manager != null and bool(_manager.get("is_active")):
		return
	if player_in_range and event.is_action_pressed(action_name):
		toggle_door()

func _on_dialog_signal(signal_name: String, _dialog_id: String, _line_id: String) -> void:
	if open_on_signal.strip_edges() == "":
		return
	if signal_name.strip_edges() != open_on_signal.strip_edges():
		return
	open_door()


func open_door() -> void:
	if is_open:
		return
	is_open = true
	if tween:
		tween.kill()
	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "rotation_degrees:y", closed_rotation + open_angle, rotation_duration)


func close_door() -> void:
	if not is_open:
		return
	is_open = false
	if tween:
		tween.kill()
	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "rotation_degrees:y", closed_rotation, rotation_duration)


func toggle_door() -> void:
	is_open = !is_open
	
	if tween:
		tween.kill()
		
	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var target_angle = closed_rotation + open_angle if is_open else closed_rotation
	tween.tween_property(self, "rotation_degrees:y", target_angle, rotation_duration)

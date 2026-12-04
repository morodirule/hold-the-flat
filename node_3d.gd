extends Node3D

@export var action_name: String = "interact"
@export var open_angle: float = 90.0
@export var rotation_duration: float = 0.5
@export var hinge_side: int = 1 # -1 NA ODWROTNE DZWI
@export var max_interaction_distance: float = 3.0 # MAKS ZASIEG

var is_open: bool = false
var closed_rotation: float
var tween: Tween
var player: Node3D = null
var player_in_range: bool = false

func _ready() -> void:
	closed_rotation = rotation_degrees.y
	

	for child in get_children():
		if child is CSGBox3D:
			child.position.x = (child.size.x / 2.0) * hinge_side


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
			print("Press E to open door") # Replace this with your UI prompt call (e.g., DialogManager or UI Layer)
		else:
			print("Too far away") # Hide your prompt here

func _unhandled_input(event: InputEvent) -> void:
	if player_in_range and event.is_action_pressed(action_name):
		toggle_door()

func toggle_door() -> void:
	is_open = !is_open
	
	if tween:
		tween.kill()
		
	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var target_angle = closed_rotation + open_angle if is_open else closed_rotation
	tween.tween_property(self, "rotation_degrees:y", target_angle, rotation_duration)

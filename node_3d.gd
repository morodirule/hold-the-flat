extends Node3D

@export var action_name: String = "context"
@export var open_angle: float = 90.0
@export var rotation_duration: float = 0.5
@export var hinge_side: int = 1 # WSADZ -1 ABY SIE OTWIERALY NA ODWROT

var is_open: bool = false
var closed_rotation: float
var tween: Tween

func _ready() -> void:
	closed_rotation = rotation_degrees.y
	
	for child in get_children():
		if child is CSGBox3D:
			child.position.x = (child.size.x / 2.0) * hinge_side

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(action_name):
		var manager := get_node_or_null("/root/DialogManager")
		if manager != null and bool(manager.get("is_active")):
			return
		toggle_door()

func toggle_door() -> void:
	is_open = !is_open
	
	if tween:
		tween.kill()
		
	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var target_angle = closed_rotation + open_angle if is_open else closed_rotation
	tween.tween_property(self, "rotation_degrees:y", target_angle, rotation_duration)

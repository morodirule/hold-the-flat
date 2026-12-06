extends Node3D

@export var DialougeID: String = ""
@export var open_angle: float = 15.0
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
	print("Ready")
	DialogManager.signal_requested.connect(_on_dialog_signal)

func _on_dialog_signal(signal_name: String, dialog_id: String, _line_id: String) -> void:
	print("Recieved"+signal_name)
	if dialog_id == DialougeID:
		if signal_name == "DoorOpen":
			toggle_door()
		elif signal_name == "DoorClose":
			toggle_door()
		elif signal_name == "GiveQuest":
			print("Got quest!")

func toggle_door() -> void:
	print("Opening")
	is_open = !is_open
	_play_door_sound()

	if tween:
		tween.kill()

	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var target_angle = closed_rotation + open_angle if is_open else closed_rotation
	tween.tween_property(self, "rotation_degrees:y", target_angle, rotation_duration)


func _play_door_sound() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am == null:
		return
	if is_open and am.has_method("play_door_open"):
		am.call("play_door_open")
	elif not is_open and am.has_method("play_door_close"):
		am.call("play_door_close")

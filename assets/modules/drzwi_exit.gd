extends Node3D

const SpawnManager := preload("res://assets/scripts/spawn_manager.gd")

@export var SignalName: String = "ExitToStair"
## Nazwa Marker3D w SpawnPoints sceny docelowej (gdzie pojawi się gracz).
@export var target_spawn: String = ""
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
	DialogManager.signal_requested.connect(_on_dialog_signal)

func _on_dialog_signal(signal_name: String, dialog_id: String, _line_id: String) -> void:
	if dialog_id == "DoorToStairs" and signal_name == SignalName:
		_mark_left_flat()
		toggle_door()
		SwitchScene()


func _mark_left_flat() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	flags["left_flat_today"] = true
		
func SwitchScene() -> void:
	if target_spawn.strip_edges() != "":
		SpawnManager.set_spawn(target_spawn)
	var fade = get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		await fade.fade_to_scene("res://assets/scenes/levels/klatka_schodowa.tscn")
		return
	var error = get_tree().change_scene_to_file("res://assets/scenes/levels/klatka_schodowa.tscn")
	if error != OK:
		print("Failed to load scene!")

func toggle_door() -> void:
	is_open = !is_open
	var am := get_node_or_null("/root/AudioManager")
	if am != null:
		if is_open and am.has_method("play_door_open"):
			am.call("play_door_open")
		elif not is_open and am.has_method("play_door_close"):
			am.call("play_door_close")

	if tween:
		tween.kill()
		
	tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var target_angle = closed_rotation + open_angle if is_open else closed_rotation
	tween.tween_property(self, "rotation_degrees:y", target_angle, rotation_duration)

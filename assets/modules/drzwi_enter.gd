extends Node3D

const SpawnManager := preload("res://assets/scripts/spawn_manager.gd")

@export var SignalName: String = "EnterHouse"
## Dialog, który wywołuje otwarcie drzwi (musi być z nim zgodny trigger obok).
@export var DialogID: String = "DoorToHome"
## Scena ładowana po otwarciu drzwi. Puste = drzwi tylko się otwierają
## i zamykają (np. drzwi do mieszkania, gdzie scenę zmienia Interactable).
@export_file("*.tscn") var target_scene: String = ""
## Nazwa Marker3D w SpawnPoints sceny docelowej (gdzie pojawi się gracz).
@export var target_spawn: String = ""
@export var open_angle: float = 90.0
@export var rotation_duration: float = 0.5
@export var hinge_side: int = 1 # -1 NA ODWROTNE DZWI
@export var max_interaction_distance: float = 3.0 # MAKS ZASIEG

@onready var timer: Timer = $Timer

var is_open: bool = false
var closed_rotation: float
var tween: Tween
var player: Node3D = null
var player_in_range: bool = false

func _ready() -> void:
	closed_rotation = rotation_degrees.y
	print("Ready")
	timer.one_shot = true
	DialogManager.signal_requested.connect(_on_dialog_signal)

func _on_dialog_signal(signal_name: String, dialog_id: String, _line_id: String) -> void:
	if dialog_id == DialogID and signal_name == SignalName:
		toggle_door()
		timer.start()


func SwitchScene() -> void:
	var path := target_scene.strip_edges()
	if path == "":
		return
	if target_spawn.strip_edges() != "":
		SpawnManager.set_spawn(target_spawn)
	var fade := get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		fade.call("fade_to_scene", path)
		return
	var error = get_tree().change_scene_to_file(path)
	if error != OK:
		print("Failed to load scene!")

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
	


func _on_timer_timeout() -> void:
	var path := target_scene.strip_edges()
	var fade := get_tree().get_first_node_in_group("fade_overlay")
	if path == "" or fade == null or not fade.has_method("fade_out") or not fade.has_signal("fade_finished"):
		SwitchScene()
		toggle_door()
		return
	# Najpierw zaciemnienie, a dopiero po nim zamknięcie drzwi (za kulisami):
	# gracz nie widzi ich zamykania w trakcie przenikania do czerni.
	if target_spawn.strip_edges() != "":
		SpawnManager.set_spawn(target_spawn)
	fade.call("fade_out")
	await fade.fade_finished
	toggle_door()
	get_tree().change_scene_to_file(path)

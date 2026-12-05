extends Node3D
## Kasjusz przy recepcji (model Kasjusz.glb).
##
## Widoczność zależy od dnia kampanii:
##   Dzień 1 — pojawia się dopiero po całym obchodzie: regulamin wisi,
##             gracz rozmawiał z 113/114/115/118, zapukał do 116 i zszedł
##             do piwnicy (d1_piwnica). Po rozmowie wraca do mieszkania 116
##             (flaga kasjusz_day1_talked chowa NPC — wodę dostarcza się
##             pod drzwi 116 po ekspedycji).
##   Dzień 2 — stoi przy recepcji od wejścia do sceny; rozmowa o zatrutej
##             wodzie startuje sama, gdy gracz podejdzie (raz).
##   Dzień 3+ — ukryty (Kasjusz jest w mieszkaniu 116, rozmowa przez drzwi).
##
## Skrypt przełącza też kolizję i strefę interakcji, żeby ukryty NPC nie
## blokował korytarza i nie pokazywał promptu.

const DAY1_TASKS := ["d1_regulamin", "d1_piwnica"]
const DAY1_FLAGS := ["visited_113", "visited_114", "visited_115", "visited_118", "kasjusz_door_knocked"]

@export var model_path: NodePath = ^"Model"
@export var body_collision_path: NodePath = ^"Body/CollisionShape3D"
@export var interactable_path: NodePath = ^"Interactable"
@export var idle_animation: String = "idle"
## Model z Blendera ma ręce w T-pose; animacje nie ruszają kości DEF (brak
## constraints w glTF). Opuszczamy je ręcznie o ten kąt.
@export var arm_relax_degrees: float = 45.0
## Dzień 2: automatyczny start dialogu po wejściu w strefę.
@export var day2_auto_dialog: bool = true
## Flaga ustawiana przez dialog Dnia 2 — blokuje ponowny automat.
@export var day2_dialog_flag: String = "kasjusz_water_incident"

var _model: Node3D = null
var _collision: CollisionShape3D = null
var _interactable: Interactable = null
var _day2_auto_started: bool = false
var _player_in_area: bool = false


func _ready() -> void:
	_model = get_node_or_null(model_path) as Node3D
	_collision = get_node_or_null(body_collision_path) as CollisionShape3D
	_interactable = get_node_or_null(interactable_path) as Interactable

	if _interactable != null:
		_interactable.body_entered.connect(_on_interactable_body_entered)
		_interactable.body_exited.connect(_on_interactable_body_exited)

	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_signal("task_completed"):
		tm.connect("task_completed", _on_task_completed)
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_signal("day_started"):
		cm.connect("day_started", _on_day_started)
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_signal("dialog_finished"):
		dm.connect("dialog_finished", _on_dialog_finished)

	_play_idle()
	_pose_relaxed_arms()
	_refresh()


# ------------------------------------------------------------------ widoczność

func _refresh() -> void:
	var show := _should_show()
	visible = show
	if _model != null:
		_model.visible = show
	if _collision != null:
		_collision.disabled = not show
	if _interactable != null:
		_interactable.visible = show
		_interactable.set_deferred("monitoring", show)
		_interactable.set_deferred("monitorable", show)
		if not show:
			var dm := get_node_or_null("/root/DialogManager")
			if dm != null and dm.has_method("clear_prompt"):
				dm.call("clear_prompt", _interactable)


func _should_show() -> bool:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return true
	var day := int(cm.get("day"))
	if day == 2:
		return true
	if day != 1:
		return false

	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return false
	for task_id in DAY1_TASKS:
		if not bool(tm.call("has_completed", task_id)):
			return false

	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return false
	var flags: Dictionary = dm.get("flags")
	# Po rozmowie Kasjusz wraca do mieszkania — przy recepcji go nie ma.
	if bool(flags.get("kasjusz_day1_talked", false)):
		return false
	for flag_name in DAY1_FLAGS:
		if not bool(flags.get(flag_name, false)):
			return false
	return true


# ------------------------------------------------------------------ dzień 2

func _on_interactable_body_entered(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_area = true
	_try_day2_auto_start()


func _on_interactable_body_exited(body: Node3D) -> void:
	if _is_player(body):
		_player_in_area = false


## Dzień 2: pierwsze wejście w strefę recepcji uruchamia konfrontację.
## Ponawiane po zakończeniu innego dialogu (start_dialog zwraca wtedy false).
func _try_day2_auto_start() -> void:
	if not day2_auto_dialog or _day2_auto_started or not _player_in_area:
		return
	if _interactable == null or not _interactable.visible:
		return
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or int(cm.get("day")) != 2:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	if bool(dm.get("is_active")):
		return
	var flags: Dictionary = dm.get("flags")
	if bool(flags.get(day2_dialog_flag, false)):
		return
	if _interactable.dialog_json_path.strip_edges() == "":
		return
	if dm.has_method("start_dialog"):
		_day2_auto_started = bool(dm.call("start_dialog", _interactable.dialog_json_path.strip_edges()))


func _is_player(body: Node) -> bool:
	if body == null:
		return false
	if body.is_in_group("player"):
		return true
	return body is CharacterBody3D and body.get_node_or_null("Camera3D") != null


# ------------------------------------------------------------------ animacja

func _play_idle() -> void:
	if idle_animation.strip_edges() == "":
		return
	var player := get_node_or_null(^"Model/AnimationPlayer") as AnimationPlayer
	if player == null:
		return
	if player.has_animation(idle_animation):
		player.play(idle_animation)


## Opuszcza ręce z T-pose do naturalnej pozy. Animacje w GLB poruszają tylko
## kości MCH (kontrolki IK), a widoczny mesh wisi na kościach DEF — dlatego
## ustawiamy globalną pozę kości ramion ręcznie.
func _pose_relaxed_arms() -> void:
	if is_zero_approx(arm_relax_degrees):
		return
	var skeletons := find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	for side in [["L", -1.0], ["R", 1.0]]:
		var bone_name := "DEF-upper_arm." + str(side[0])
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var rest := skeleton.get_bone_global_rest(bone)
		var rot := Basis(Vector3(1, 0, 0), deg_to_rad(arm_relax_degrees * float(side[1])))
		skeleton.set_bone_global_pose_override(bone, Transform3D(rot * rest.basis, rest.origin), 1.0, true)


# ------------------------------------------------------------------ sygnały

func _on_task_completed(_task_id: String) -> void:
	_refresh()


func _on_day_started(_day: int) -> void:
	_day2_auto_started = false
	_refresh()


func _on_dialog_finished(_dialog_id: String) -> void:
	_refresh()
	_try_day2_auto_start()

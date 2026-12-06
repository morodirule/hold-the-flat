extends Node3D
## Kasjusz przy recepcji (model Kasjusz.glb).
##
## Widoczność zależy od dnia kampanii:
## Dzień 1 — JEDEN warunek: regulamin wisi na ścianie recepcji
## (zadanie d1_regulamin ukończone). Kasjusz pojawia się, gdy gracz
## WYJDZIE z piwnicy (flaga left_basement — player stawia ją przy
## spawnie „piwnica", czyli wejściu na klatkę od strony piwnicy).
## Po rozmowie idzie do mieszkania 116 (flaga kasjusz_day1_talked;
## wodę dostarcza się pod drzwi 116 po ekspedycji).
##   Dzień 2 — stoi przy recepcji od wejścia do sceny; rozmowa o wodzie
##             startuje sama, gdy gracz podejdzie (raz). Po konfrontacji też
##             wraca do mieszkania 116 NA PIECHOTĘ (flagi
##             kasjusz_water_incident oraz kasjusz_back_home_116).
##   Dzień 3+ — ukryty (Kasjusz jest w mieszkaniu 116, rozmowa przez drzwi).
##
## Po spawnie gra zapętlone `idle_001` (fallback do `idle`, gdyby eksport
## nie zawierał tej animacji). Animacja jest wznawiana przy każdym
## ukryciu->pokazaniu, a AnimationPlayer jest szukany rekurencyjnie
## (w .glb nie zawsze wisi bezpośrednio pod Modelem).
##
## Skrypt przełącza też kolizję i strefę interakcji, żeby ukryty NPC nie
## blokował korytarza i nie pokazywał promptu.

const DAY1_REGULAMIN_TASK := "d1_regulamin"
## Flaga stawiana przez gracza przy wejściu na klatkę od strony piwnicy.
const DAY1_BASEMENT_FLAG := "left_basement"
## Flaga po rozmowie z Kasjuszem Dnia 1 — po niej wraca do mieszkania 116.
const DAY1_TALKED_FLAG := "kasjusz_day1_talked"

@export var model_path: NodePath = ^"Model"
@export var body_collision_path: NodePath = ^"Body/CollisionShape3D"
@export var interactable_path: NodePath = ^"Interactable"
## Gdy Kasjusz stoi przy recepcji, jego drzwi (116) nie powinny odpowiadać.
@export var door_trigger_path: NodePath = ^"../Door_Kasjusz116/DialogTrigger_Kasjusz"
## Zapętlona animacja odtwarzana, gdy Kasjusz stoi (recepcja, Dzień 1–2).
@export var idle_animation: String = "idle_001"
## Zapasowa idle, gdyby eksport .glb nie zawierał `idle_001`.
@export var idle_fallback_animation: String = "idle"
## Animacja chodu na przyszłość (np. droga do mieszkania); API: play_walk().
@export var walk_animation: String = "chodzenie"
## Czas blendingu przy przełączaniu animacji (s).
@export var animation_blend: float = 0.25
## Dzień 2: automatyczny start dialogu po wejściu w strefę.
@export var day2_auto_dialog: bool = true
## Flaga ustawiana przez dialog Dnia 2 — blokuje ponowny automat.
@export var day2_dialog_flag: String = "kasjusz_water_incident"
## Powrót do pokoju na piechotę: prędkość marszu (m/s).
@export var walk_speed: float = 1.3
## Jak blisko drzwi 116 podejść, zanim „wejdzie do środka" (zniknie).
@export var walk_stop_distance: float = 0.6
## Edytowalna Path3D do mieszkania 116.
@export var walk_path_node_path: NodePath = ^"../../WalkPath_Kasjusz"
## Korekta kierunku, gdy osie modelu nie zgadzają się z kierunkiem ścieżki.
@export var walk_facing_offset_degrees: float = -90.0

var _model: Node3D = null
var _collision: CollisionShape3D = null
var _interactable: Interactable = null
var _door_trigger: Node = null
var _day2_auto_started: bool = false
var _player_in_area: bool = false
## Tryb „idzie do domu": po rozmowie D1/D2 Kasjusz nie znika od razu,
## tylko maszeruje do drzwi 116 (animacja `chodzenie`) i chowa się
## dopiero pod drzwiami.
var _walking: bool = false
var _walk_target: Vector3 = Vector3.ZERO
## Kolejka punktów trasy do drzwi 116 (schodami, nie przez ściany).
var _walk_points: PackedVector3Array = PackedVector3Array()
var _walk_index: int = 0
var _walk_path: Path3D
var _walk_distance: float = 0.0
var _walk_length: float = 0.0


func _ready() -> void:
	_model = get_node_or_null(model_path) as Node3D
	_collision = get_node_or_null(body_collision_path) as CollisionShape3D
	_interactable = get_node_or_null(interactable_path) as Interactable
	_door_trigger = get_node_or_null(door_trigger_path)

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
	if dm != null:
		if dm.has_signal("dialog_finished"):
			dm.connect("dialog_finished", _on_dialog_finished)
		if dm.has_signal("signal_requested"):
			dm.connect("signal_requested", _on_dialog_signal_flag)

	_refresh()
	_play_idle()
	# Odroczone odświeżenie: gracz stawia flagę left_basement w swoim
	# _ready (spawn „piwnica"), a ten _ready leci wcześniej (drzewo sceny),
	# więc pierwsze sprawdzenie musi poczekać na gotowość całej sceny.
	call_deferred("_refresh")


func _process(delta: float) -> void:
	if not _walking:
		return
	if _walk_path == null or _walk_path.curve == null:
		_walking = false
		_refresh()
		return
	_walk_distance = minf(_walk_distance + walk_speed * delta, _walk_length)
	var curve := _walk_path.curve
	var curve_transform := _walk_path.global_transform
	global_position = curve_transform * curve.sample_baked(_walk_distance)
	var ahead := curve_transform * curve.sample_baked(minf(_walk_distance + 0.15, _walk_length))
	var direction := ahead - global_position
	if direction.length_squared() > 0.0001:
		var target_yaw := atan2(direction.x, direction.z) + deg_to_rad(walk_facing_offset_degrees)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))
	if _walk_distance >= _walk_length - walk_stop_distance:
		_walking = false
		_refresh()

# ------------------------------------------------------------------ widoczność

func _refresh() -> void:
	# W trakcie marszu do domu nic nie chowamy — zniknięcie dopiero pod drzwiami.
	if _walking:
		_set_door_trigger_enabled(false)
		return
	var show := _should_show()
	var was := visible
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
	# Kasjusz jest przy recepcji -> jego mieszkanie (drzwi 116) nie odpowiada.
	_set_door_trigger_enabled(not show)
	if show and not was:
		_play_idle()


func _set_door_trigger_enabled(enabled: bool) -> void:
	if _door_trigger == null or not is_instance_valid(_door_trigger):
		_door_trigger = get_node_or_null(door_trigger_path)
		if _door_trigger == null:
			return
	if _door_trigger is Area3D:
		var area := _door_trigger as Area3D
		area.set_deferred("monitoring", enabled)
		area.set_deferred("monitorable", enabled)
	if _door_trigger is CanvasItem:
		(_door_trigger as CanvasItem).visible = enabled
	if not enabled:
		var dm := get_node_or_null("/root/DialogManager")
		if dm != null and dm.has_method("clear_prompt"):
			dm.call("clear_prompt", _door_trigger)


func _should_show() -> bool:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return true
	var dm := get_node_or_null("/root/DialogManager")
	var flags: Dictionary = dm.get("flags") if dm != null else {}
	var day := int(cm.get("day"))
	if day == 2:
		# Po konfrontacji Kasjusz wraca do mieszkania 116 — przy recepcji go nie ma.
		if bool(flags.get("kasjusz_water_incident", false)):
			return false
		if bool(flags.get("kasjusz_back_home_116", false)):
			return false
		return true
	if day != 1:
		return false

	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return false
	# JEDYNY warunek merytoryczny: regulamin wisi na ścianie recepcji.
	if not bool(tm.call("has_completed", DAY1_REGULAMIN_TASK)):
		return false
	if dm == null:
		return false
	# Po rozmowie Kasjusz wraca do mieszkania — przy recepcji go nie ma.
	if bool(flags.get(DAY1_TALKED_FLAG, false)):
		return false
	# …ale dopiero gdy gracz wyszedł z piwnicy.
	if not bool(flags.get(DAY1_BASEMENT_FLAG, false)):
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
#
# Model ma pełne animacje na kościach DEF (idle_001 na postój, idle jako
# zapas, chodzenie 1.25 s, ...). Eksport nie ustawia im loopów, więc
# zapętlamy je w kodzie — inaczej Kasjusz zastyga po jednym odtworzeniu.
# Blend przy przełączeniu (idle_001 <-> chód).

var _anim_player: AnimationPlayer = null


func _play_idle() -> void:
	if not visible:
		return
	if _anim_player == null:
		_anim_player = _find_anim_player()
	if _anim_player == null:
		return
	if _anim_player.has_animation(idle_animation):
		play_animation(idle_animation)
	elif idle_fallback_animation.strip_edges() != "" and _anim_player.has_animation(idle_fallback_animation):
		play_animation(idle_fallback_animation)


func play_walk() -> void:
	play_animation(walk_animation)


func play_animation(anim_name: String) -> void:
	if anim_name.strip_edges() == "":
		return
	if _anim_player == null:
		_anim_player = _find_anim_player()
	if _anim_player == null:
		return
	if not _anim_player.has_animation(anim_name):
		return
	var anim := _anim_player.get_animation(anim_name)
	if anim != null and anim.loop_mode == Animation.LOOP_NONE and anim.length > 0.05:
		anim.loop_mode = Animation.LOOP_LINEAR
	_anim_player.play(anim_name, animation_blend)


## AnimationPlayer nie zawsze wisi bezpośrednio pod Modelem (zależy od
## eksportu .glb) — najpierw ścieżka bezpośrednia, potem rekurencja.
func _find_anim_player() -> AnimationPlayer:
	var direct := get_node_or_null(^"Model/AnimationPlayer") as AnimationPlayer
	if direct != null:
		return direct
	var model := get_node_or_null(model_path)
	if model != null:
		var found := model.find_child("AnimationPlayer", true, false)
		if found is AnimationPlayer:
			return found as AnimationPlayer
	return null


# ------------------------------------------------------------------ sygnały

func _on_task_completed(_task_id: String) -> void:
	_refresh()


## Flagi (SetFlag) potrafią zmieniać warunek spawnu poza końcem dialogu
## (np. pukanie do 116) — odświeżamy, ale nie w trakcie aktywnego dialogu,
## żeby nie chować NPC rozmówcy w połowie kwestii.
func _on_dialog_signal_flag(_signal_name: String, _dialog_id: String, _line_id: String) -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and bool(dm.get("is_active")):
		return
	call_deferred("_refresh")


func _on_day_started(_day: int) -> void:
	_day2_auto_started = false
	_refresh()


func _on_dialog_finished(_dialog_id: String) -> void:
	if _should_walk_home():
		_start_walk_home()
	else:
		_refresh()
	_try_day2_auto_start()


## Po rozmowie D1 (kasjusz_day1_talked) albo konfrontacji D2 wraca do
## mieszkania 116 na piechotę zamiast znikać w miejscu.
func _should_walk_home() -> bool:
	if not visible or _walking:
		return false
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return false
	var day := int(cm.get("day"))
	if day != 1 and day != 2:
		return false
	var dm := get_node_or_null("/root/DialogManager")
	var flags: Dictionary = dm.get("flags") if dm != null else {}
	if day == 1 and bool(flags.get("kasjusz_day1_talked", false)):
		return true
	if day == 2 and (bool(flags.get(day2_dialog_flag, false)) or bool(flags.get("kasjusz_back_home_116", false))):
		return true
	return false


## Start marszu do drzwi 116: koniec zaczepiania i kolizji, animacja chodu.
## Idzie po schodach (łamana przez półpiętro), nie po linii prostej —
## prosta przecinała strop i ściany korytarza. Bez drzwi w scenie —
## natychmiastowe schowanie.
func _start_walk_home() -> void:
	var door := get_parent().get_node_or_null("Door_Kasjusz116") as Node3D
	if door == null:
		_refresh()
		return
	var dp := door.global_position
	var front := Vector3(dp.x - 0.5, dp.y, dp.z + 0.7)
	_walk_target = front
	if not _build_walk_path():
		_refresh()
		return
	_walking = true
	if _collision != null:
		_collision.disabled = true
	if _interactable != null:
		_interactable.visible = false
		_interactable.set_deferred("monitoring", false)
		_interactable.set_deferred("monitorable", false)
		var dm := get_node_or_null("/root/DialogManager")
		if dm != null and dm.has_method("clear_prompt"):
			dm.call("clear_prompt", _interactable)
	play_walk()


## Follows the editable Path3D curve from Kasjusz's closest point.
func _build_walk_path() -> bool:
	_walk_path = get_node_or_null(walk_path_node_path) as Path3D
	if _walk_path == null or _walk_path.curve == null:
		push_warning("Kasjusz walk path is missing; add a Path3D with a Curve3D.")
		return false
	_walk_length = _walk_path.curve.get_baked_length()
	if _walk_length <= 0.01:
		push_warning("Kasjusz walk path curve is empty.")
		return false
	_walk_distance = _walk_path.curve.get_closest_offset(_walk_path.to_local(global_position))
	return _walk_distance < _walk_length

extends Node3D
## ENDING 1 — reżyseria finału na dachu (dach.tscn).
##
## Gracz wchodzi na dach (docelowo w Dniu 3), podchodzi do śmigłowca
## i wciska E. Wtedy:
##   1. blokujemy gracza i pokazujemy kinową cutscenkę (kamera + wirnik),
##   2. śmigłowiec unosi się, a podtytuły prowadzą przez finał,
##   3. przejście do czerni i plansza z gwiazdkami, ocalałymi i zaufaniem.
##
## ENDING 1 z game.md: „Ewakuacja przebiegła pomyślnie. Udało się uciec.”

const CUTSCENE_SECONDS := 13.0
const FADE_SECONDS := 1.5
const RESIDENT_NAMES := {
	"julia": "Julia",
	"karolina": "Karolina",
	"marek": "Marek",
	"mateusz": "Mateusz",
	"antonina": "Antonina",
	"kasjusz": "Kasjusz",
}

@onready var _player: CharacterBody3D = $Player
@onready var _heli: Node3D = $Geometry/Helicopter
@onready var _camera: Camera3D = $Cinematics/CutsceneCamera
@onready var _ending_ui: Control = $UI/EndingScreen
@onready var _board: Area3D = $Interactables/BoardHelicopter
@onready var _spawn: Node3D = $SpawnPoints/klatka

const HELI_LIFT := 12.0
var _heli_home := Vector3.ZERO
var _late_ending := false
var _running := false
var _finished := false
var _elapsed := 0.0
var _subtitle_index := -1
var _camera_keys: Array[Dictionary] = []
var _subtitles: Array[Dictionary] = []
var _end_music: AudioStreamPlayer = null
var _rotor_sound: AudioStreamPlayer = null


func _ready() -> void:
	if _heli != null:
		_heli_home = _heli.position
	_late_ending = _is_late()
	_set_flag("dach_reached", true)
	_subtitles = _build_subtitles(_late_ending)
	_play_rotor_sound()
	if _board != null and _board.has_signal("activated"):
		_board.activated.connect(_on_board_activated)
	if _late_ending:
		# Timeout drives the story straight into the departure cutscene;
		# the player must not be able to board the already-departing aircraft.
		if _board != null:
			_board.set_deferred("monitoring", false)
		call_deferred("_start_cutscene")


func _is_late() -> bool:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return false
	var flags: Dictionary = dm.get("flags")
	return bool(flags.get("ending_2_late", false)) or bool(flags.get("chopper_left", false))


func _build_subtitles(late: bool) -> Array[Dictionary]:
	if late:
		return [
			{"t": 0.7, "text": "Za późno. Śmigłowiec już odlatuje."},
			{"t": 3.5, "text": "Nie zdążyłeś spakować plecaka."},
			{"t": 6.6, "text": "Załoga nie może dłużej czekać."},
			{"t": 9.6, "text": "Zostałeś na miejscu. Ewakuacja odbyła się bez ciebie."},
		]
	return [
		{"t": 0.7, "text": "Dach. Śmigłowiec ewakuacyjny już czeka."},
		{"t": 3.5, "text": "Mateusz wyprowadził mieszkańców. Nikt nie został w mieszkaniach."},
		{"t": 6.6, "text": "Wsiadasz jako ostatni. Ewakuacja przebiegła pomyślnie."},
		{"t": 9.6, "text": "Udało się uciec."},
	]


func _process(delta: float) -> void:
	# Zabezpieczenie: gdyby gracz zszedł za attykę, wracamy na dach
	# zamiast zostawiać go w pustce pod wieżowcem.
	if _player != null and not _running and _player.global_position.y < -6.0:
		_player.global_position = _spawn.global_position
		_player.velocity = Vector3.ZERO

	if not _running:
		return
	_elapsed += delta
	_update_camera()
	_update_helicopter()
	_update_subtitles()

	if _elapsed >= CUTSCENE_SECONDS and not _finished:
		_finished = true
		_finish_sequence()


# ------------------------------------------------------------------ start

func _on_board_activated() -> void:
	_start_cutscene()


func _start_cutscene() -> void:
	if _running:
		return
	_running = true
	_elapsed = 0.0
	_subtitle_index = -1
	_set_flag("evacuation_started", true)
	_set_flag("ending_1_reached", true)

	if not _late_ending:
		_play_end_music()
		_fade_out_rotor_sound()

	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("clear_prompt"):
		dm.call("clear_prompt")

	# Odcinamy gracza od sterowania i chowamy telefon/HUD.
	_player.set("input_locked", true)
	_player.set_process(false)
	_player.set_physics_process(false)
	var player_ui := _player.get_node_or_null("PlayerUi")
	if player_ui is CanvasItem:
		(player_ui as CanvasItem).visible = false
	if player_ui != null:
		player_ui.set_process(false)
		player_ui.set_process_input(false)
		player_ui.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# W trakcie finału pauza nie powinna przykrywać cutscenki ani planszy.
	var pause_menu := get_node_or_null("UI/PauseMenu")
	if pause_menu != null:
		pause_menu.set_process(false)
		pause_menu.set_process_input(false)
		pause_menu.set_process_unhandled_input(false)

	_build_camera_keys()
	_camera.current = true
	_ending_ui.call("begin_cutscene")
	_update_camera()


func _build_camera_keys() -> void:
	var head := _player.global_position + Vector3(0.0, 1.55, 0.0)
	var heli_center := _heli.global_position + Vector3(0.0, 1.4, 0.0)
	if _late_ending:
		_camera_keys = [
			{"t": 0.0, "pos": head, "look": heli_center},
			{"t": 3.2, "pos": heli_center + Vector3(-8.0, 3.5, 11.0), "look": heli_center + Vector3(0.0, 2.0, -2.0)},
			{"t": 6.4, "pos": heli_center + Vector3(9.0, 6.0, 9.0), "look": heli_center + Vector3(0.0, 7.0, -8.0)},
			{"t": 9.4, "pos": heli_center + Vector3(0.0, 12.0, -7.0), "look": heli_center + Vector3(0.0, 12.0, -14.0)},
			{"t": 12.4, "pos": heli_center + Vector3(-7.0, 13.0, -20.0), "look": heli_center + Vector3(0.0, 12.0, -18.0)},
		]
		return
	_camera_keys = [
		{"t": 0.0, "pos": head, "look": heli_center},
		{"t": 3.2, "pos": heli_center + Vector3(-8.0, 3.5, 11.0), "look": heli_center},
		{"t": 6.4, "pos": heli_center + Vector3(9.0, 4.5, 9.0), "look": heli_center + Vector3(0.0, 0.4, 0.0)},
		{"t": 9.4, "pos": heli_center + Vector3(0.0, 8.0, -10.0), "look": heli_center + Vector3(0.0, 1.6, 0.0)},
		{"t": 12.4, "pos": heli_center + Vector3(-7.0, 2.0, -5.0), "look": heli_center + Vector3(0.0, 11.0, 0.0)},
	]


# ------------------------------------------------------------------ cutscenka

func _update_camera() -> void:
	if _camera_keys.is_empty():
		return
	var last: Dictionary = _camera_keys[_camera_keys.size() - 1]
	if _elapsed >= float(last["t"]):
		_camera.global_position = last["pos"]
		_camera.look_at(last["look"], Vector3.UP)
		return

	var a: Dictionary = _camera_keys[0]
	var b: Dictionary = _camera_keys[1]
	for i in range(_camera_keys.size() - 1):
		var current: Dictionary = _camera_keys[i]
		var next: Dictionary = _camera_keys[i + 1]
		if _elapsed >= float(current["t"]) and _elapsed <= float(next["t"]):
			a = current
			b = next
			break

	var span := maxf(0.001, float(b["t"]) - float(a["t"]))
	var t := clampf((_elapsed - float(a["t"])) / span, 0.0, 1.0)
	var eased := t * t * (3.0 - 2.0 * t)
	var pos: Vector3 = (a["pos"] as Vector3).lerp(b["pos"] as Vector3, eased)
	var look: Vector3 = (a["look"] as Vector3).lerp(b["look"] as Vector3, eased)
	_camera.global_position = pos
	_camera.look_at(look, Vector3.UP)


func _update_helicopter() -> void:
	# W ENDING 1 śmigłowiec zabiera gracza. W ENDING 2 od razu
	# nabiera wysokości, odlatując bez niego.
	var takeoff_time := _elapsed if _late_ending else _elapsed - 8.0
	var ascend := clampf(takeoff_time / (CUTSCENE_SECONDS - 1.0), 0.0, 1.0)
	var eased := ascend * ascend * (3.0 - 2.0 * ascend)
	if _heli != null:
		var departure := Vector3(0.0, eased * HELI_LIFT, -18.0 * eased if _late_ending else 0.0)
		_heli.position = _heli_home + departure
		_heli.rotation.x = (-0.2 if _late_ending else -0.16) * eased
		if _late_ending:
			_heli.rotation.y = -0.12 * eased


func _update_subtitles() -> void:
	while _subtitle_index + 1 < _subtitles.size():
		var next: Dictionary = _subtitles[_subtitle_index + 1]
		if _elapsed < float(next["t"]):
			break
		_subtitle_index += 1
		_ending_ui.call("set_cutscene_text", str(next["text"]))


# ------------------------------------------------------------------ finał

func _finish_sequence() -> void:
	var late := _is_late()
	var ending := "ending_2" if late else "ending_1"
	_set_flag("ending_2_complete" if late else "ending_1_complete", true)
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_method("finish_campaign"):
		cm.call("finish_campaign", ending)
	_ending_ui.call("fade_to_black", FADE_SECONDS)
	await get_tree().create_timer(FADE_SECONDS).timeout
	_ending_ui.call("show_result", _collect_stats(ending))
	_running = false


func _collect_stats(ending: String = "ending_1") -> Dictionary:
	var tm := get_node_or_null("/root/TaskManager")
	var cm := get_node_or_null("/root/CampaignManager")

	var stars := 0
	var stars_max := 0
	var completed := 0
	if tm != null:
		stars = int(tm.call("get_total_stars"))
		var completed_tasks: Array = tm.call("get_completed_tasks")
		completed = completed_tasks.size()
		for task in completed_tasks:
			var definition: Dictionary = tm.call("get_task_definition", str(task.get("id", "")))
			stars_max += int(definition.get("stars_max", 3))
		if stars_max < stars:
			stars_max = stars

	var dead_ids: Array = []
	if cm != null:
		dead_ids = cm.get("dead_residents")
	var dead_names: Array[String] = []
	for npc_id in dead_ids:
		dead_names.append(_resident_name(str(npc_id)))
	var total := RESIDENT_NAMES.size()
	var trust := int(cm.get("trust")) if cm != null else 0
	var summary := "Ewakuacja przebiegła pomyślnie.\nUdało się uciec."
	if ending == "ending_2":
		summary = "Nie zdążyłeś na ewakuację.\nŚmigłowiec odleciał bez ciebie."

	return {
		"summary": summary,
		"stars": stars,
		"stars_max": stars_max,
		"completed": completed,
		"alive": maxi(0, total - dead_names.size()),
		"total": total,
		"trust": trust,
		"dead_names": dead_names,
	}


func _resident_name(npc_id: String) -> String:
	return str(RESIDENT_NAMES.get(npc_id, npc_id.capitalize()))


func _set_flag(flag_name: String, value: Variant) -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	flags[flag_name] = value

func _play_end_music() -> void:
	if _end_music != null:
		return
	var stream := load("res://assets/sounds/endmusic.mp3") as AudioStream
	if stream == null:
		return
	_end_music = AudioStreamPlayer.new()
	_end_music.name = "EndMusic"
	_end_music.stream = stream
	_end_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_end_music)
	_end_music.play()

func _play_rotor_sound() -> void:
	if _rotor_sound != null:
		return
	var stream := load("res://assets/sounds/helirotor.mp3") as AudioStream
	if stream == null:
		return
	_rotor_sound = AudioStreamPlayer.new()
	_rotor_sound.name = "HeliRotor"
	_rotor_sound.stream = stream
	_rotor_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_rotor_sound)
	_rotor_sound.finished.connect(_rotor_sound.play)
	_rotor_sound.play()

func _fade_out_rotor_sound(duration: float = 2.5) -> void:
	if _rotor_sound == null:
		return
	var tween := create_tween()
	tween.tween_property(_rotor_sound, "volume_db", -40.0, maxf(0.1, duration)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(_rotor_sound.stop)

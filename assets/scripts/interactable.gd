class_name Interactable
extends Area3D

const SpawnManager := preload("res://assets/scripts/spawn_manager.gd")
## Uniwersalna strefa interakcji Day 1: tap / hold E, prompt, opcjonalny dialog,
## grant/complete/objective questów, flagi, przedmioty, blokady.
##
## Użycie (przykład):
##   Interactable z prompt_text="[E] Zbadaj",
##   dialog_json_path="res://assets/dialogs/SomeDialog.json",
##   grant_task_id="", complete_task_id="",
##   objective_task="d1_example", objective_id="step",
##   one_shot=false
##
## Blokady:
##   requires_task — zadanie musi być ukończone (has_completed),
##   requires_flag — flaga DialogManagera musi być prawdziwa,
##   require_item + require_count — przedmiot w ekwipunku,
##   locked_prompt — tekst gdy zablokowane.
## Gdy zablokowane, pokazuje locked_prompt i gra dźwięk blocked zamiast akcji.

signal activated
signal activation_blocked(reason: String)

@export_file("*.json") var dialog_json_path: String = ""
@export var dialog_id: String = ""
@export var prompt_text: String = "[E] Użyj"
@export var locked_prompt: String = ""
@export var action_name: String = "context"
@export var hold_seconds: float = 0.0
@export var one_shot: bool = false

@export_group("Questy")
@export var grant_task_id: String = ""
@export var complete_task_id: String = ""
@export var objective_task: String = ""
@export var objective_id: String = ""
@export var objective_amount: int = 1
@export var objective_absolute: bool = false

@export_group("Flagi i przedmioty")
@export var set_flag: String = ""
@export var set_flag_value: String = "true"
@export var give_item: String = ""
@export var give_count: int = 1
@export var take_item: String = ""
@export var take_count: int = 1
@export var require_item: String = ""
@export var require_count: int = 1
@export var consume_on_use: bool = false

@export_group("Blokady")
@export var requires_task: String = ""
@export var requires_flag: String = ""

@export_group("Czas")
## Prompt pokazywany, gdy skończył się czas dnia albo nie starcza go na żadne
## aktywne zadanie (np. przy łóżku: "Jesteś zmęczony. Połóż się spać.").
@export var tired_prompt: String = ""

@export_group("Widoczność")
## Ukryj ten obiekt (i disappear_node), gdy zadanie jest ukończone.
@export var disappear_when_task_completed: String = ""
## Ukryj ten obiekt (i disappear_node), gdy flaga DialogManagera jest prawdziwa.
@export var disappear_when_flag: String = ""

@export_group("Scena")
@export_file("*.tscn") var target_scene: String = ""
## Wymagany sygnał z dialogu (emit), bez którego scena się NIE zmieni.
## Np. BackHome wymaga "EnterHouse", więc wybór "Nie" zostawia gracza.
## Puste = po dialogu scena zmienia się zawsze (jak dotąd).
@export var require_signal: String = ""
## Nazwa Marker3D w SpawnPoints sceny docelowej (gdzie pojawi się gracz).
@export var target_spawn: String = ""
## Opcjonalny węzeł do ukrycia po użyciu / gdy one-shot jest już zużyty.
@export var disappear_node: NodePath
## Opcjonalny węzeł do pokazania (domyślnie disappear_node / self).
@export var appear_node: NodePath
## Pokaż ten obiekt (i appear_node), gdy zadanie jest ukończone.
@export var appear_when_task_completed: String = ""
## Pokaż ten obiekt (i appear_node), gdy flaga DialogManagera jest prawdziwa.
@export var appear_when_flag: String = ""

var _player_in_range: bool = false
var _used: bool = false
var _manager: Node = null
var _hold_timer: float = 0.0
var _waiting_dialog: bool = false
## Czy wymagany sygnał (require_signal) padł w bieżącym dialogu.
var _signal_seen: bool = false


func _ready() -> void:
	_manager = get_node_or_null("/root/DialogManager")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if _manager != null:
		if not _manager.is_connected("dialog_finished", _on_dialog_finished):
			_manager.connect("dialog_finished", _on_dialog_finished)
		if _manager.has_signal("signal_requested") and not _manager.is_connected("signal_requested", _on_signal_requested):
			_manager.connect("signal_requested", _on_signal_requested)
	_connect_task_signals()
	_maybe_consume_if_owned()
	_maybe_disappear_if_done()
	_setup_appear()


func _connect_task_signals() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return
	if tm.has_signal("task_completed") and not tm.is_connected("task_completed", _on_task_completed):
		tm.connect("task_completed", _on_task_completed)


func _on_task_completed(_task_id: String) -> void:
	_maybe_disappear_if_done()
	_update_appear()


func _setup_appear() -> void:
	if not _has_appear_config():
		return
	_update_appear()


func _has_appear_config() -> bool:
	return appear_when_task_completed.strip_edges() != "" or appear_when_flag.strip_edges() != ""


func _appear_condition_met() -> bool:
	if appear_when_task_completed.strip_edges() != "":
		var tm := get_node_or_null("/root/TaskManager")
		if tm != null and tm.has_method("has_completed"):
			if bool(tm.call("has_completed", appear_when_task_completed.strip_edges())):
				return true
	if appear_when_flag.strip_edges() != "":
		var dm := get_node_or_null("/root/DialogManager")
		if dm != null:
			var flags: Dictionary = dm.get("flags")
			if bool(flags.get(appear_when_flag.strip_edges(), false)):
				return true
	return false


func _update_appear() -> void:
	if not _has_appear_config():
		return
	var show := _appear_condition_met()
	var target := _get_appear_target()
	if target is Node3D:
		(target as Node3D).visible = show
	elif target is CanvasItem:
		(target as CanvasItem).visible = show
	# Schowany = nieaktywny: samo visible=false na Area3D NIE wyłącza
	# kolizji, więc strefa łapałaby gracza i pokazywała prompt.
	# Gdy appear_node jest jawnie ustawiony (np. kartka na recepcji),
	# to osobny wizualny towarzysz — sama strefa działa dalej.
	# W pozostałych przypadkach (cel = self albo fallback do disappear_node)
	# bramka ukrywa też interakcję.
	var gate_interaction := appear_node == NodePath("")
	if gate_interaction:
		set_deferred("monitoring", show)
		set_deferred("monitorable", show)
		if not show:
			_hold_timer = 0.0
			if _manager != null:
				if _manager.has_method("clear_prompt"):
					_manager.call("clear_prompt", self)
				if _manager.has_method("clear_hold_progress"):
					_manager.call("clear_hold_progress", self)


## Strażnik wejścia/aktywacji: dopóki warunek pojawienia się nie jest
## spełniony (np. plecak przed flagą day3_started), strefa jest martwa —
## także gdy gracz stał w środku w chwili schowania.
## Gdy appear_node jest jawnie ustawiony (np. kartka na recepcji),
## blokujemy tylko widoczność tamtego węzła, nie samą interakcję.
func _appear_allows() -> bool:
	if not _has_appear_config():
		return true
	if appear_node != NodePath(""):
		return true
	return _appear_condition_met()


func _get_appear_target() -> Node:
	var path := appear_node
	if path == NodePath(""):
		path = disappear_node
	if path == NodePath(""):
		return self
	return get_node_or_null(path)


func _maybe_disappear_if_done() -> void:
	if _used:
		return
	var should_hide := false
	if disappear_when_task_completed.strip_edges() != "":
		var tm := get_node_or_null("/root/TaskManager")
		if tm != null and tm.has_method("has_completed"):
			should_hide = bool(tm.call("has_completed", disappear_when_task_completed.strip_edges()))
	if not should_hide and disappear_when_flag.strip_edges() != "":
		var dm := get_node_or_null("/root/DialogManager")
		if dm != null:
			var flags: Dictionary = dm.get("flags")
			should_hide = bool(flags.get(disappear_when_flag.strip_edges(), false))
	if should_hide:
		_used = true
		_hide_pickup()


## Jednorazowy pickup znika, gdy gracz ma już ten przedmiot (np. po powrocie do piwnicy).
func _maybe_consume_if_owned() -> void:
	if not one_shot or give_item.strip_edges() == "":
		return
	var inv := get_node_or_null("/root/InventoryManager")
	if inv == null or not inv.has_method("count"):
		return
	if int(inv.call("count", give_item.strip_edges())) > 0:
		_used = true
		_hide_pickup()


func _hide_pickup() -> void:
	visible = false
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if disappear_node != NodePath(""):
		var target := get_node_or_null(disappear_node)
		if target is Node3D:
			(target as Node3D).visible = false
		elif target is CanvasItem:
			(target as CanvasItem).visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not _player_in_range or (_used and one_shot):
		return
	if not _appear_allows():
		return
	if _manager != null and bool(_manager.get("is_active")):
		return
	if hold_seconds > 0.0:
		return
	if event.is_action_pressed(action_name):
		_try_activate()


func _physics_process(delta: float) -> void:
	if not _player_in_range or (_used and one_shot):
		_hold_timer = 0.0
		return
	if not _appear_allows():
		_hold_timer = 0.0
		return
	if _manager == null or bool(_manager.get("is_active")):
		_hold_timer = 0.0
		if _manager != null and _manager.has_method("clear_hold_progress"):
			_manager.call("clear_hold_progress", self)
		return
	if hold_seconds <= 0.0:
		# Bezpiecznik promptu jak w DialogTrigger.
		if _manager.has_method("refresh_prompt_for"):
			_manager.call("refresh_prompt_for", self, _display_prompt())
		return
	if Input.is_action_pressed(action_name):
		_hold_timer += delta
		var ratio := clampf(_hold_timer / hold_seconds, 0.0, 1.0)
		if _manager != null and _manager.has_method("set_hold_progress"):
			_manager.call("set_hold_progress", self, ratio)
		if _hold_timer >= hold_seconds:
			_hold_timer = 0.0
			if _manager != null and _manager.has_method("clear_hold_progress"):
				_manager.call("clear_hold_progress", self)
			_try_activate()
	else:
		if _hold_timer > 0.0:
			_hold_timer = 0.0
			if _manager != null:
				if _manager.has_method("refresh_prompt_for"):
					_manager.call("refresh_prompt_for", self, _display_prompt())
				if _manager.has_method("clear_hold_progress"):
					_manager.call("clear_hold_progress", self)


func _on_body_entered(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_range = true
	if not _appear_allows():
		return
	if _used and one_shot:
		return
	if _manager != null and bool(_manager.get("is_active")):
		return
	if _manager != null and _manager.has_method("set_prompt"):
		_manager.call("set_prompt", _display_prompt(), self)


func _on_body_exited(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_range = false
	_hold_timer = 0.0
	if _manager != null and _manager.has_method("clear_hold_progress"):
		_manager.call("clear_hold_progress", self)
	if _manager != null and _manager.has_method("clear_prompt"):
		if not bool(_manager.get("is_active")):
			_manager.call("clear_prompt", self)


func _on_dialog_finished(_dialog_id: String) -> void:
	if not _waiting_dialog:
		return
	# Reaguj tylko na własny dialog.
	if _effective_dialog_id() != _dialog_id:
		return
	_waiting_dialog = false
	_apply_rewards()
	_maybe_disappear_if_done()
	_update_appear()
	_after_activation()
	_signal_seen = false
	# Pokaż prompt ponownie, jeśli gracz dalej stoi w strefie.
	if _player_in_range and not (_used and one_shot):
		if _manager != null and _manager.has_method("set_prompt"):
			_manager.call("set_prompt", _display_prompt(), self)


## Zapamiętuje wymagany sygnał z własnego dialogu (bramka require_signal).
## Niezależnie od tego odświeża widoczność (SetFlag potrafi przestawić
## appear_when_flag w trakcie sceny — np. day3_started pokazuje plecak).
func _on_signal_requested(signal_name: String, dialog_id: String, _line_id: String) -> void:
	if _has_appear_config():
		_update_appear()
	if require_signal.strip_edges() == "":
		return
	if signal_name != require_signal.strip_edges():
		return
	if _effective_dialog_id() != dialog_id:
		return
	_signal_seen = true


## Id dialogu: export albo nazwa pliku (jak DialogTrigger).
func _effective_dialog_id() -> String:
	if dialog_id.strip_edges() != "":
		return dialog_id.strip_edges()
	if dialog_json_path.strip_edges() != "":
		return dialog_json_path.get_file().get_basename()
	return ""


func _try_activate() -> void:
	# Strefa schowana bramką appear (np. plecak przed Dniem 3) — nic nie rób.
	if not _appear_allows():
		return
	# Podczas fade-out scena zaraz znika — nie konsumuj przedmiotów, nie
	# przyznawaj nagród i nie zaczynaj dialogu na starym UI.
	if _manager != null and _manager.has_method("is_scene_transitioning") and bool(_manager.call("is_scene_transitioning")):
		return
	var block_reason := _block_reason()
	if block_reason != "":
		activation_blocked.emit(block_reason)
		if _manager != null and _manager.has_method("set_prompt"):
			var text := locked_prompt.strip_edges()
			if text == "":
				text = block_reason
			_manager.call("set_prompt", text, self)
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_blocked"):
			am.call("play_blocked")
		return
	# Wymagany przedmiot: opcjonalnie konsumuj przy użyciu.
	if require_item.strip_edges() != "" and consume_on_use:
		var inv := get_node_or_null("/root/InventoryManager")
		if inv != null and inv.has_method("remove_item"):
			inv.call("remove_item", require_item.strip_edges(), maxi(require_count, 1))
	if dialog_json_path.strip_edges() != "":
		if _manager != null and _manager.has_method("start_dialog"):
			_signal_seen = false
			var ok: bool = bool(_manager.call("start_dialog", dialog_json_path.strip_edges()))
			if ok:
				_play_activation_sound()
				_waiting_dialog = true
				activated.emit()
				return
	# Brak dialogu albo start nieudany — nagrody od razu.
	_apply_rewards()
	_play_activation_sound()
	_after_activation()


func _apply_rewards() -> void:
	# Najpierw przedmioty: cele typu "item" synchronizują się z ekwipunkiem,
	# więc complete_task musi widzieć już wydany/odebrany przedmiot.
	var inv := get_node_or_null("/root/InventoryManager")
	if inv != null:
		if give_item.strip_edges() != "" and inv.has_method("add_item"):
			inv.call("add_item", give_item.strip_edges(), maxi(give_count, 1))
		if take_item.strip_edges() != "" and inv.has_method("remove_item"):
			inv.call("remove_item", take_item.strip_edges(), maxi(take_count, 1))
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null:
		if grant_task_id.strip_edges() != "" and tm.has_method("grant_task"):
			tm.call("grant_task", grant_task_id.strip_edges())
		if objective_task.strip_edges() != "" and objective_id.strip_edges() != "":
			if tm.has_method("report_objective"):
				tm.call("report_objective", objective_task.strip_edges(), objective_id.strip_edges(), maxi(objective_amount, 1), objective_absolute)
		if complete_task_id.strip_edges() != "" and tm.has_method("complete_task"):
			tm.call("complete_task", complete_task_id.strip_edges())
	if set_flag.strip_edges() != "":
		var dm := get_node_or_null("/root/DialogManager")
		if dm != null:
			var flags: Dictionary = dm.get("flags")
			flags[set_flag.strip_edges()] = _parse_value(set_flag_value)


func _after_activation() -> void:
	activated.emit()
	_go_to_scene()
	if one_shot:
		_used = true
		if _manager != null and _manager.has_method("clear_prompt"):
			_manager.call("clear_prompt", self)
		_hide_pickup()


func _go_to_scene() -> void:
	var path := target_scene.strip_edges()
	if path == "":
		return
	# Bramka sygnału: bez wymaganego emit (np. wybór "Nie" w drzwiach)
	# scena nie może się zmienić — gracz zostaje.
	if require_signal.strip_edges() != "" and not _signal_seen:
		return
	_play_door_sound()
	# Odczekaj koniec dialogu / klatkę, żeby prompt zdążył zniknąć.
	await get_tree().process_frame
	# Wskaż spawn przy drzwiach, z których wychodzimy (jeśli scena je ma).
	if target_spawn.strip_edges() != "":
		SpawnManager.set_spawn(target_spawn)
	var fade: Node = get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		fade.call("fade_to_scene", path)
	else:
		get_tree().change_scene_to_file(path)


func _block_reason() -> String:
	if requires_task.strip_edges() != "":
		var tm := get_node_or_null("/root/TaskManager")
		if tm != null and tm.has_method("has_completed"):
			for req in requires_task.split(",", false):
				var rid := req.strip_edges()
				if rid == "":
					continue
				if not bool(tm.call("has_completed", rid)):
					if locked_prompt.strip_edges() != "":
						return locked_prompt.strip_edges()
					return "Najpierw ukończ inne zadanie."
		elif tm == null:
			return "Brak TaskManagera."
	if requires_flag.strip_edges() != "":
		var dm := get_node_or_null("/root/DialogManager")
		if dm != null:
			var flags: Dictionary = dm.get("flags")
			for req in requires_flag.split(",", false):
				var rf := req.strip_edges()
				if rf == "":
					continue
				if not bool(flags.get(rf, false)):
					if locked_prompt.strip_edges() != "":
						return locked_prompt.strip_edges()
					return "Jeszcze nie teraz."
	if require_item.strip_edges() != "" and not consume_on_use:
		var inv := get_node_or_null("/root/InventoryManager")
		if inv != null and inv.has_method("has_item"):
			if not bool(inv.call("has_item", require_item.strip_edges(), maxi(require_count, 1))):
				if locked_prompt.strip_edges() != "":
					return locked_prompt.strip_edges()
				return "Brakuje przedmiotu: %s." % require_item.strip_edges()
	return ""


func _display_prompt() -> String:
	if tired_prompt.strip_edges() != "" and _block_reason() == "" and _is_tired():
		return tired_prompt
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and objective_task.strip_edges() != "":
		if tm.has_method("has_completed") and bool(tm.call("has_completed", objective_task.strip_edges())):
			return prompt_text
	return _quest_marker() + prompt_text


## Czy skończył się czas dnia albo nie starcza go na żadne inne zadanie.
func _is_tired() -> bool:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return false
	if float(cm.call("day_hours_left")) <= 0.001:
		return true
	return not bool(cm.call("has_time_for_any_task"))


func _quest_marker() -> String:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return ""
	var tid := objective_task.strip_edges()
	if tid == "":
		tid = grant_task_id.strip_edges()
		if tid != "" and tm.has_method("has_task"):
			# Grantowanie nowego zadania — oznacz gwiazdką, jeśli jeszcze nie dane.
			if tm.has_method("is_granted") and not bool(tm.call("is_granted", tid)):
				return "* "
			return ""
	if tid != "" and tm.has_method("is_task_ready_to_complete"):
		if bool(tm.call("is_task_ready_to_complete", tid)):
			return ">> "
	return ""


func _parse_value(text: String) -> Variant:
	var t := text.strip_edges()
	var lowered := t.to_lower()
	if lowered == "true":
		return true
	if lowered == "false":
		return false
	if t.is_valid_int():
		return t.to_int()
	if t.is_valid_float():
		return t.to_float()
	return t


## Dźwięk aktywacji: kartka dla papieru/regulaminu/raportu, w przeciwnym
## razie drzwi tylko gdy interakcja zmienia scenę (przejście). Bez sceny
## i bez papieru — cisza (dialogy głosowe grają własne blipy).
func _play_activation_sound() -> void:
	if _is_paper_dialog():
		var am := get_node_or_null("/root/AudioManager")
		if am != null and am.has_method("play_paper"):
			am.call("play_paper")


func _play_door_sound() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_door_open"):
		am.call("play_door_open")


## Ścieżki papieru: PaperRegulamin / ReceptionBoard / ReceptionReport (+ warianty).
func _is_paper_dialog() -> bool:
	var p := dialog_json_path.strip_edges().to_lower()
	return p.contains("paper") or p.contains("regulamin") or p.contains("board") or p.contains("report")


func _is_player(body: Node) -> bool:
	if body == null:
		return false
	if body.is_in_group("player"):
		return true
	return body is CharacterBody3D and body.get_node_or_null("Camera3D") != null

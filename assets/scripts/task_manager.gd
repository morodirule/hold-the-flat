extends Node
## Autoload: TaskManager
## Katalog zadań (questów) + osobny stan gracza, oba w JSON.
##
## KATALOG — res://assets/tasks/tasks.json (autorski, tylko do odczytu):
## {
##   "tasks": [
##     {
##       "id": "cukierek_dla_sasiada",
##       "dialog_id": "NeighbourTest",
##       "description": "Przynieś cukierka sąsiadowi",
##       "priority": 2
##     }
##   ]
## }
## - id          — techniczny identyfikator (unikalny),
## - dialog_id   — id dialogu, który daje zadanie; unikalne (max 1 zadanie na dialog),
## - description — opis widoczny dla gracza,
## - priority    — 1 = najważniejsze, 2 = normalne, 3 = najmniej ważne.
##
## STAN GRACZA — user://task_progress.json (osobno od katalogu):
## {
##   "progress": {
##     "cukierek_dla_sasiada": { "active": 1, "completed": 0, "priority": 2 }
##   }
## }
## - active    — ile kopii gracz aktualnie ma,
## - completed — ile kopii ukończył,
## - priority  — priorytet nadany przy przyznaniu (może nadpisać katalog).
##
## PRZYZNAWANIE ZADAŃ:
## Gdy dialog wyśle sygnał "GiveQuest", TaskManager szuka zadania po dialog_id
## i przyznaje je. W polu sygnału można wybrać priorytet: "GiveQuest:1",
## "GiveQuest:2" albo "GiveQuest:3" (samo "GiveQuest" używa priorytetu z katalogu).
##
## Jeden dialog może dać tylko jedno zadanie (nawet jeśli sygnał poleci dwa razy
## w jednym przebiegu). Zadania nie da się też zdobyć drugi raz — jeśli jest
## aktywne albo już ukończone, kolejny "GiveQuest" jest ignorowany.
##
## Po przyznaniu ustawiane są flagi do warunków w dialogach (węzły IF):
##   dialog_gave_quest_<dialog_id>  — true, gdy ten dialog dał już swoje zadanie
##   task_granted_<id>              — true, gdy zadanie zostało kiedykolwiek dane
##   task_completed_<id>            — true, gdy zadanie zostało ukończone
## Dzięki temu dialog może zmienić się po oddaniu questa i nie da się go zdublować.
##
## Przykład użycia:
##   for task in TaskManager.get_tasks():
##       print("%d. %s" % [task["priority"], task["description"]])
##   TaskManager.complete_task("cukierek_dla_sasiada")

signal tasks_changed
signal task_added(task: Dictionary)
signal task_completed(task_id: String)
signal progress_changed

const CATALOG_PATH := "res://assets/tasks/tasks.json"
const PROGRESS_PATH := "user://task_progress.json"
const GIVE_QUEST_SIGNAL := "GiveQuest"
const MIN_PRIORITY := 1
const MAX_PRIORITY := 3
const DEFAULT_PRIORITY := 2

var catalog_path: String = CATALOG_PATH
var progress_path: String = PROGRESS_PATH

var _definitions: Array[Dictionary] = []
## id zadania -> {"active": int, "completed": int, "priority": int}
var _progress: Dictionary = {}
## Strażnik: maksymalnie jedno zadanie na jeden przebieg dialogu.
var _granted_this_dialog: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_catalog()
	load_progress()
	_connect_dialog_signals()


# ------------------------------------------------------------------ publiczne

## Przyznaje zadanie przypisane do dialog_id. Zwraca false, gdy dialog nie ma
## zadania, zadanie już zostało dane albo ten dialog dał już zadanie.
## priority_override (1-3) nadpisuje priorytet z katalogu.
func give_task_for_dialog(dialog_id: String, priority_override: int = -1) -> bool:
	var index := _find_definition_index_by_dialog(_clean_id(dialog_id))
	if index < 0:
		push_warning("[TaskManager] Dialog '%s' nie ma przypisanego zadania." % dialog_id)
		return false

	var definition: Dictionary = _definitions[index]
	var id := str(definition["id"])
	if is_granted(id):
		return false

	var priority := int(definition.get("priority", DEFAULT_PRIORITY))
	if priority_override >= MIN_PRIORITY and priority_override <= MAX_PRIORITY:
		priority = priority_override

	var entry: Dictionary = _progress.get(id, {})
	entry["active"] = int(entry.get("active", 0)) + 1
	entry["completed"] = int(entry.get("completed", 0))
	entry["priority"] = priority
	_progress[id] = entry

	_sync_flags()
	save_progress()
	task_added.emit(_build_task_view(definition, entry))
	tasks_changed.emit()
	progress_changed.emit()
	return true


## Kończy jedną aktywną kopię zadania (active - 1, completed + 1).
func complete_task(id: String) -> bool:
	var clean_id := _clean_id(id)
	if not _progress.has(clean_id):
		return false

	var entry: Dictionary = _progress[clean_id]
	var active := int(entry.get("active", 0))
	if active <= 0:
		return false

	entry["active"] = active - 1
	entry["completed"] = int(entry.get("completed", 0)) + 1
	_progress[clean_id] = entry

	_sync_flags()
	save_progress()
	task_completed.emit(clean_id)
	tasks_changed.emit()
	progress_changed.emit()
	return true


func has_task(id: String) -> bool:
	return get_active_count(id) > 0


func has_completed(id: String) -> bool:
	return get_completed_count(id) > 0


## Czy zadanie zostało kiedykolwiek przyznane (aktywne lub ukończone).
func is_granted(id: String) -> bool:
	return has_task(id) or has_completed(id)


func get_active_count(id: String) -> int:
	var entry: Variant = _progress.get(_clean_id(id))
	if typeof(entry) != TYPE_DICTIONARY:
		return 0
	return int(entry.get("active", 0))


func get_completed_count(id: String) -> int:
	var entry: Variant = _progress.get(_clean_id(id))
	if typeof(entry) != TYPE_DICTIONARY:
		return 0
	return int(entry.get("completed", 0))


## Zwraca widok zadania (katalog + stan) albo {} gdy nie jest aktywne.
func get_task(id: String) -> Dictionary:
	var index := _find_definition_index(_clean_id(id))
	if index < 0:
		return {}
	var definition: Dictionary = _definitions[index]
	var entry: Variant = _progress.get(str(definition["id"]))
	if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
		return {}
	return _build_task_view(definition, entry)


## Aktywne zadania posortowane po priorytecie (1 → 3), potem po id.
func get_tasks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for definition in _definitions:
		var entry: Variant = _progress.get(str(definition["id"]))
		if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
			continue
		out.append(_build_task_view(definition, entry))
	_sort_task_views(out)
	return out


## Ukończone zadania (do historii / UI), też posortowane.
func get_completed_tasks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for definition in _definitions:
		var entry: Variant = _progress.get(str(definition["id"]))
		if typeof(entry) != TYPE_DICTIONARY or int(entry.get("completed", 0)) <= 0:
			continue
		out.append(_build_task_view(definition, entry))
	_sort_task_views(out)
	return out


## Surowa definicja z katalogu (kopia) albo {}.
func get_task_definition(id: String) -> Dictionary:
	var index := _find_definition_index(_clean_id(id))
	if index < 0:
		return {}
	return _definitions[index].duplicate(true)


## Definicja przypisana do dialogu (kopia) albo {}.
func get_definition_by_dialog(dialog_id: String) -> Dictionary:
	var index := _find_definition_index_by_dialog(_clean_id(dialog_id))
	if index < 0:
		return {}
	return _definitions[index].duplicate(true)


func reset_progress() -> void:
	_progress.clear()
	_sync_flags()
	save_progress()
	tasks_changed.emit()
	progress_changed.emit()


## Przeładowuje katalog i stan z plików (np. po ręcznej edycji JSON-a).
func reload() -> void:
	load_catalog()
	load_progress()
	tasks_changed.emit()


# ------------------------------------------------------------------ JSON: katalog

func load_catalog(path: String = "") -> bool:
	var file_path := path if path != "" else catalog_path
	_definitions.clear()

	if not FileAccess.file_exists(file_path):
		push_error("[TaskManager] Brak katalogu zadań: %s" % file_path)
		return false

	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_error("[TaskManager] Nie można otworzyć: %s" % file_path)
		return false

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[TaskManager] Zły format JSON: %s" % file_path)
		return false

	var data: Dictionary = parsed
	var raw: Variant = data.get("tasks", [])
	if typeof(raw) != TYPE_ARRAY:
		push_error("[TaskManager] Pole 'tasks' musi być tablicą: %s" % file_path)
		return false

	var seen_ids := {}
	var seen_dialogs := {}
	for item in raw:
		var definition := _sanitize_definition(item)
		if definition.is_empty():
			continue

		var id := str(definition["id"])
		var dialog_id := str(definition["dialog_id"])
		if seen_ids.has(id):
			push_warning("[TaskManager] Duplikat id zadania '%s' — pomijam." % id)
			continue
		if seen_dialogs.has(dialog_id):
			push_warning("[TaskManager] Dialog '%s' ma już zadanie — pomijam '%s'." % [dialog_id, id])
			continue

		seen_ids[id] = true
		seen_dialogs[dialog_id] = true
		_definitions.append(definition)

	return true


# ------------------------------------------------------------------ JSON: stan

func load_progress(path: String = "") -> bool:
	var file_path := path if path != "" else progress_path
	_progress.clear()

	if not FileAccess.file_exists(file_path):
		_sync_flags()
		progress_changed.emit()
		return false

	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_error("[TaskManager] Nie można otworzyć: %s" % file_path)
		return false

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[TaskManager] Zły format JSON: %s" % file_path)
		return false

	var data: Dictionary = parsed
	var raw: Variant = data.get("progress", {})
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("[TaskManager] Pole 'progress' musi być obiektem: %s" % file_path)
		return false

	for key in raw.keys():
		var id := _clean_id(str(key))
		if id == "" or _find_definition_index(id) < 0:
			push_warning("[TaskManager] Pomijam postęp nieznanego zadania '%s'." % id)
			continue
		var entry := _sanitize_progress_entry(raw[key])
		if entry.is_empty():
			continue
		_progress[id] = entry

	_sync_flags()
	progress_changed.emit()
	return true


func save_progress(path: String = "") -> bool:
	var file_path := path if path != "" else progress_path
	var dir := file_path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)

	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("[TaskManager] Nie można zapisać: %s" % file_path)
		return false

	file.store_string(JSON.stringify({"progress": _progress}, "\t"))
	return true


# ------------------------------------------------------------------ dialogi

func _connect_dialog_signals() -> void:
	if not is_inside_tree():
		return
	var manager := get_node_or_null("/root/DialogManager")
	if manager == null:
		push_warning("[TaskManager] Brak DialogManager — GiveQuest nie zadziała.")
		return
	manager.signal_requested.connect(_on_dialog_signal)
	manager.dialog_started.connect(_on_dialog_started)
	manager.dialog_finished.connect(_on_dialog_finished)


func _on_dialog_started(_dialog_id: String) -> void:
	_granted_this_dialog = false


func _on_dialog_finished(_dialog_id: String) -> void:
	_granted_this_dialog = false


func _on_dialog_signal(signal_name: String, dialog_id: String, _line_id: String) -> void:
	if _granted_this_dialog:
		return

	var raw := signal_name.strip_edges()
	var base := raw
	var priority_override := -1
	var separator := raw.find(":")
	if separator >= 0:
		base = raw.substr(0, separator).strip_edges()
		var priority_text := raw.substr(separator + 1).strip_edges()
		if priority_text.is_valid_int():
			priority_override = int(priority_text)

	if base != GIVE_QUEST_SIGNAL:
		return

	if give_task_for_dialog(dialog_id, priority_override):
		_granted_this_dialog = true


# ------------------------------------------------------------------ wewnętrzne

func _clean_id(id: String) -> String:
	return id.strip_edges()


func _find_definition_index(id: String) -> int:
	for i in _definitions.size():
		if str(_definitions[i].get("id", "")) == id:
			return i
	return -1


func _find_definition_index_by_dialog(dialog_id: String) -> int:
	for i in _definitions.size():
		if str(_definitions[i].get("dialog_id", "")) == dialog_id:
			return i
	return -1


func _build_task_view(definition: Dictionary, entry: Dictionary) -> Dictionary:
	return {
		"id": str(definition["id"]),
		"dialog_id": str(definition["dialog_id"]),
		"description": str(definition["description"]),
		"priority": int(entry.get("priority", definition.get("priority", DEFAULT_PRIORITY))),
		"count": int(entry.get("active", 0)),
		"completed": int(entry.get("completed", 0)),
	}


func _sort_task_views(tasks: Array[Dictionary]) -> void:
	tasks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["priority"] != b["priority"]:
			return a["priority"] < b["priority"]
		return a["id"] < b["id"]
	)


## Ustawia/usuwa flagi DialogManagera, żeby dialogi mogły reagować na stan zadań.
func _sync_flags() -> void:
	if not is_inside_tree():
		return
	var manager := get_node_or_null("/root/DialogManager")
	if manager == null:
		return

	var flags: Dictionary = manager.get("flags")
	for definition in _definitions:
		var id := str(definition["id"])
		var dialog_id := str(definition["dialog_id"])

		if is_granted(id):
			flags["task_granted_" + id] = true
			flags["dialog_gave_quest_" + dialog_id] = true
		else:
			flags.erase("task_granted_" + id)
			flags.erase("dialog_gave_quest_" + dialog_id)

		if has_completed(id):
			flags["task_completed_" + id] = true
		else:
			flags.erase("task_completed_" + id)


func _sanitize_definition(item: Variant) -> Dictionary:
	if typeof(item) != TYPE_DICTIONARY:
		push_warning("[TaskManager] Pomijam zadanie: to nie jest obiekt.")
		return {}

	var raw: Dictionary = item
	var id := _clean_id(str(raw.get("id", "")))
	var dialog_id := _clean_id(str(raw.get("dialog_id", "")))
	var description := str(raw.get("description", "")).strip_edges()
	if id == "" or dialog_id == "" or description == "":
		push_warning("[TaskManager] Pomijam zadanie bez 'id', 'dialog_id' lub 'description'.")
		return {}

	return {
		"id": id,
		"dialog_id": dialog_id,
		"description": description,
		"priority": clampi(int(raw.get("priority", DEFAULT_PRIORITY)), MIN_PRIORITY, MAX_PRIORITY),
	}


func _sanitize_progress_entry(item: Variant) -> Dictionary:
	if typeof(item) != TYPE_DICTIONARY:
		push_warning("[TaskManager] Pomijam postęp zadania: to nie jest obiekt.")
		return {}

	var raw: Dictionary = item
	var active := maxi(int(raw.get("active", 0)), 0)
	var completed := maxi(int(raw.get("completed", 0)), 0)
	if active == 0 and completed == 0:
		return {}

	var entry := {"active": active, "completed": completed}
	if raw.has("priority"):
		entry["priority"] = clampi(int(raw.get("priority", DEFAULT_PRIORITY)), MIN_PRIORITY, MAX_PRIORITY)
	return entry

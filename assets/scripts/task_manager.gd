extends Node
## Autoload: TaskManager
## Katalog zadań (questów) z JSON + stan gracza trzymany tylko w pamięci.
##
## KATALOG — res://assets/tasks/tasks.json (autorski, tylko do odczytu):
## {
##   "tasks": [
##     {
##       "id": "d1_pomoc_antonina",
##       "dialog_id": "antonina114",
##       "title": "Pomoc Antoninie",
##       "description": "Zbierz jedzenie, leki i baterie.",
##       "priority": 1,
##       "day": 1,
##       "stars_max": 3,
##       "requires": ["d1_spis_mieszkancow"],
##       "unlocks": ["d1_dostawa_antonina"],
##       "objectives": [
##         {"id": "food", "text": "Jedzenie", "type": "item", "target": "food", "amount": 2},
##         {"id": "heart", "text": "Leki na serce", "type": "item", "target": "heart_meds", "amount": 1},
##         {"id": "batteries", "text": "Baterie", "type": "item", "target": "hearing_batteries", "amount": 1, "optional": true}
##       ]
##     }
##   ]
## }
## - id          — techniczny identyfikator (unikalny),
## - dialog_id   — id dialogu, który daje zadanie; unikalne (max 1 zadanie na dialog),
## - title       — krótka nazwa (opcjonalna, domyślnie description),
## - description — opis widoczny dla gracza,
## - priority    — 1 = najważniejsze, 2 = normalne, 3 = najmniej ważne,
## - day         — dzień kampanii (1–3),
## - stars_max   — maksymalna liczba gwiazdek (1–3),
## - requires    — lista id zadań, które muszą być ukończone przed przyznaniem,
## - unlocks     — lista id zadań przyznawanych automatycznie po ukończeniu,
## - objectives  — cele zadania:
##     id       — techniczny identyfikator celu (unikalny w zadaniu),
##     text     — opis celu,
##     type     — "item", "talk", "interact", "deliver" albo "auto",
##     target   — id przedmiotu / postaci / obiektu,
##     amount   — wymagana ilość (>= 1),
##     optional — true = cel opcjonalny (nie blokuje ukończenia, daje 3. gwiazdkę).
##
## STAN GRACZA — tylko w pamięci (nie jest zapisywany między sesjami):
## {
##   "d1_pomoc_antonina": {
##     "active": 1, "completed": 0, "priority": 1, "stars": 0,
##     "objectives": {"food": 2, "heart": 1, "batteries": 0}
##   }
## }
## - active    — ile kopii gracz aktualnie ma,
## - completed — ile kopii ukończył,
## - priority  — priorytet nadany przy przyznaniu (może nadpisać katalog),
## - stars     — gwiazdki przyznane za ukończenie (0, dopóki zadanie jest aktywne),
## - objectives— postęp celów.
## Po restarcie gry lista zadań startuje pusta.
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
## ODDANIE ZADANIA I CELE:
## - "CompleteQuest"                — kończy zadanie przypisane do dialogu,
## - "CompleteQuest:<task_id>"      — kończy konkretne zadanie,
## - "TaskObjective:<task>:<cel>[:ilość]" — zgłasza postęp celu
##   (ilość poprzedzona "=" ustawia wartość bezwzględną, np. "=2").
##
## GWIAZDKI (1–3):
## - 1★ — ukończenie wymuszone z brakującymi wymaganymi celami,
## - 2★ — wszystkie wymagane cele (albo zadanie bez celów),
## - 3★ — wymagane + wszystkie cele opcjonalne (jeśli jakieś są).
##
## Flagi do warunków w dialogach (węzły IF):
##   dialog_gave_quest_<dialog_id>      — ten dialog dał już swoje zadanie,
##   task_granted_<id>                  — zadanie zostało kiedykolwiek dane,
##   task_completed_<id>                — zadanie zostało ukończone,
##   task_ready_<id>                    — można już oddać zadanie,
##   task_obj_<id>_<cel>                — cel został spełniony,
##   task_stars_<id>                    — liczba gwiazdek (po ukończeniu).

signal tasks_changed
signal task_added(task: Dictionary)
signal task_completed(task_id: String)
signal task_failed(task_id: String)
signal task_stars_awarded(task_id: String, stars: int)
signal objective_progressed(task_id: String, objective_id: String, current: int, required: int)
signal progress_changed

const CATALOG_PATH := "res://assets/tasks/tasks.json"
const GIVE_QUEST_SIGNAL := "GiveQuest"
const COMPLETE_QUEST_SIGNAL := "CompleteQuest"
const OBJECTIVE_SIGNAL := "TaskObjective"
const MIN_PRIORITY := 1
const MAX_PRIORITY := 3
const DEFAULT_PRIORITY := 2
const MIN_STARS := 1
const MAX_STARS := 3
const DEFAULT_STARS_MAX := 3

var catalog_path: String = CATALOG_PATH

var _definitions: Array[Dictionary] = []
## id zadania -> {"active", "completed", "priority", "stars", "objectives"}
var _progress: Dictionary = {}
## Strażnik: maksymalnie jedno zadanie na jeden przebieg dialogu.
var _granted_this_dialog: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_catalog()
	_connect_dialog_signals()


# ------------------------------------------------------------------ publiczne

## Przyznaje zadanie przypisane do dialog_id. Zwraca false, gdy dialog nie ma
## zadania, zadanie już zostało dane, brakuje wymagań albo ten dialog dał już
## zadanie w tym przebiegu.
func give_task_for_dialog(dialog_id: String, priority_override: int = -1) -> bool:
	var index := _find_definition_index_by_dialog(_clean_id(dialog_id))
	if index < 0:
		push_warning("[TaskManager] Dialog '%s' nie ma przypisanego zadania." % dialog_id)
		return false
	return _grant_definition(index, priority_override)


## Przyznaje zadanie po id (np. z pola "unlocks"). Sprawdza "requires".
func grant_task(id: String, priority_override: int = -1) -> bool:
	var index := _find_definition_index(_clean_id(id))
	if index < 0:
		push_warning("[TaskManager] Nieznane zadanie '%s'." % id)
		return false
	return _grant_definition(index, priority_override)


## Kończy jedną aktywną kopię zadania. Domyślnie wymaga spełnionych celów
## wymaganych; force = true pozwala zamknąć zadanie mimo braków (1★).
func complete_task(id: String, force: bool = false) -> bool:
	var clean_id := _clean_id(id)
	var entry: Variant = _progress.get(clean_id)
	if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
		return false

	var definition := get_task_definition(clean_id)
	if definition.is_empty():
		return false
	if not force and not _required_objectives_done(definition, entry):
		return false

	entry["active"] = int(entry.get("active", 0)) - 1
	entry["completed"] = int(entry.get("completed", 0)) + 1
	entry["stars"] = _calculate_stars(definition, entry, force)
	_progress[clean_id] = entry

	_sync_flags()
	task_completed.emit(clean_id)
	task_stars_awarded.emit(clean_id, int(entry["stars"]))
	tasks_changed.emit()
	progress_changed.emit()
	_unlock_tasks(definition)
	return true


## Oznacza aktywne zadanie jako nieudane (przepada na koniec dnia).
func fail_task(id: String) -> bool:
	var clean_id := _clean_id(id)
	var entry: Variant = _progress.get(clean_id)
	if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
		return false
	entry["active"] = int(entry.get("active", 0)) - 1
	entry["failed"] = int(entry.get("failed", 0)) + 1
	_progress[clean_id] = entry
	_sync_flags()
	task_failed.emit(clean_id)
	tasks_changed.emit()
	progress_changed.emit()
	return true


## Zabiera aktywne zadanie bez oznaczania go jako ukończone/nieudane.
## Używane, gdy zadanie ma się "zmienić" w inne (np. inwentaryzacja piwnicy
## → osobne zadania łomu i agregatu) i nie ma zostawiać śladu w dzienniku.
func cancel_task(id: String) -> bool:
	var clean_id := _clean_id(id)
	var entry: Variant = _progress.get(clean_id)
	if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
		return false
	entry["active"] = int(entry.get("active", 0)) - 1
	_progress[clean_id] = entry
	_sync_flags()
	tasks_changed.emit()
	progress_changed.emit()
	return true


## Koniec dnia: priorytet 3 przepada zawsze, priorytet 2 dopiero po jednym dniu,
## priorytet 1 zostaje do końca gry.
func sweep_day_end() -> void:
	var today := campaign_day()
	var to_fail: Array[String] = []
	for id in _progress.keys():
		var entry: Variant = _progress[id]
		if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
			continue
		var definition := get_task_definition(str(id))
		if definition.is_empty():
			continue
		var priority := int(entry.get("priority", definition.get("priority", DEFAULT_PRIORITY)))
		var granted := int(entry.get("grant_day", today))
		if priority >= 3 or (priority == 2 and granted < today):
			to_fail.append(str(id))
	for id in to_fail:
		fail_task(id)


## Koszt czasu zadania w godzinach (pole "hours" albo domyślnie wg priorytetu).
func get_task_hours(id: String) -> float:
	var definition := get_task_definition(id)
	if definition.is_empty():
		return 0.0
	var explicit := float(definition.get("hours", -1.0))
	if explicit >= 0.0:
		return explicit
	match int(definition.get("priority", DEFAULT_PRIORITY)):
		1:
			return 2.0
		2:
			return 1.5
		_:
			return 1.0


func has_task(id: String) -> bool:
	return get_active_count(id) > 0


func has_completed(id: String) -> bool:
	return get_completed_count(id) > 0


## Czy zadanie zostało kiedykolwiek przyznane (aktywne, ukończone lub nieudane).
func is_granted(id: String) -> bool:
	return has_task(id) or has_completed(id) or has_failed(id)


func has_failed(id: String) -> bool:
	var entry: Variant = _progress.get(_clean_id(id))
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	return int(entry.get("failed", 0)) > 0


## Dzień kampanii (bez CampaignManagera zakładamy dzień 1).
func campaign_day() -> int:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return 1
	return maxi(1, int(cm.get("day")))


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


func get_task_stars(id: String) -> int:
	var clean_id := _clean_id(id)
	var entry: Variant = _progress.get(clean_id)
	if typeof(entry) != TYPE_DICTIONARY or int(entry.get("completed", 0)) <= 0:
		return 0
	return int(entry.get("stars", 0))


func get_total_stars() -> int:
	var total := 0
	for key in _progress.keys():
		var entry: Variant = _progress[key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if int(entry.get("completed", 0)) > 0:
			total += int(entry.get("stars", 0))
	return total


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


## Nieudane zadania (przekreślone w telefonie / historii).
func get_failed_tasks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for definition in _definitions:
		var entry: Variant = _progress.get(str(definition["id"]))
		if typeof(entry) != TYPE_DICTIONARY or int(entry.get("failed", 0)) <= 0:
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


## Etap dialogu na podstawie stanu zadania:
##   "before"    — zadanie nie zostało jeszcze dane,
##   "active"    — gracz ma zadanie,
##   "completed" — zadanie zostało ukończone.
## Dialog bez przypisanego zadania zawsze zwraca "before".
func get_dialog_stage(dialog_id: String) -> String:
	var definition := get_definition_by_dialog(dialog_id)
	if definition.is_empty():
		return "before"
	var id := str(definition["id"])
	if has_completed(id) or has_failed(id):
		# Nieudane zamykamy jak ukończone: NPC nie powtarza prośby w kółko.
		return "completed"
	if has_task(id):
		return "active"
	return "before"


## Czy wszystkie wymagane cele są spełnione (można oddać zadanie).
func is_task_ready_to_complete(id: String) -> bool:
	var clean_id := _clean_id(id)
	var entry: Variant = _progress.get(clean_id)
	if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
		return false
	var definition := get_task_definition(clean_id)
	if definition.is_empty():
		return false
	return _required_objectives_done(definition, entry)


## Zgłasza postęp celu. absolute = true ustawia wartość zamiast dodawać.
func report_objective(task_id: String, objective_id: String, amount: int = 1, absolute: bool = false) -> bool:
	var clean_id := _clean_id(task_id)
	var entry: Variant = _progress.get(clean_id)
	if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
		return false

	var index := _find_definition_index(clean_id)
	if index < 0:
		return false
	var objective := _find_objective(_definitions[index], _clean_id(objective_id))
	if objective.is_empty():
		push_warning("[TaskManager] Zadanie '%s' nie ma celu '%s'." % [task_id, objective_id])
		return false

	var oid := str(objective["id"])
	var required := int(objective.get("amount", 1))
	var objectives: Dictionary = entry.get("objectives", {})
	var current := int(objectives.get(oid, 0))
	var next := amount if absolute else current + amount
	next = clampi(next, 0, required)
	if next == current:
		return true

	objectives[oid] = next
	entry["objectives"] = objectives
	_progress[clean_id] = entry

	_sync_flags()
	objective_progressed.emit(clean_id, oid, next, required)
	tasks_changed.emit()
	progress_changed.emit()
	return true


## Synchronizuje cele typu "item" z aktualnym ekwipunkiem.
## inventory można podać ręcznie (testy); domyślnie /root/InventoryManager.
func sync_item_objectives(emit_change: bool = true, inventory: Node = null) -> void:
	var inv := inventory
	if inv == null:
		if not is_inside_tree():
			return
		inv = get_node_or_null("/root/InventoryManager")
	if inv == null or not inv.has_method("count"):
		return

	var changed := false
	for id in _progress.keys():
		var entry: Variant = _progress[id]
		if typeof(entry) != TYPE_DICTIONARY or int(entry.get("active", 0)) <= 0:
			continue
		var index := _find_definition_index(str(id))
		if index < 0:
			continue
		var definition: Dictionary = _definitions[index]
		var objectives: Dictionary = entry.get("objectives", {})
		for objective in definition.get("objectives", []):
			if str(objective.get("type", "")) != "item":
				continue
			var target := str(objective.get("target", ""))
			var oid := str(objective.get("id", ""))
			if target == "" or oid == "":
				continue
			var required := int(objective.get("amount", 1))
			var current := clampi(int(inv.call("count", target)), 0, required)
			# Cel typu "item" nie może się cofać: dialogi zużywają przedmiot
			# (`TakeItem`) PRZED `CompleteTask`, więc obniżenie wartości po
			# zabraniu itemu blokowałoby domknięcie zadania u odbiorcy.
			current = maxi(int(objectives.get(oid, 0)), current)
			if int(objectives.get(oid, 0)) != current:
				objectives[oid] = current
				changed = true
		entry["objectives"] = objectives
		_progress[id] = entry

	if changed:
		_sync_flags()
		if emit_change:
			tasks_changed.emit()
			progress_changed.emit()


func reset_progress() -> void:
	_progress.clear()
	_sync_flags()
	tasks_changed.emit()
	progress_changed.emit()


## Przeładowuje katalog z pliku (np. po ręcznej edycji JSON-a).
## Stan gracza zostaje bez zmian.
func reload() -> void:
	load_catalog()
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

	_prune_progress_for_catalog()
	_sync_flags()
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
	var raw := signal_name.strip_edges()
	var parts := raw.split(":", false)
	if parts.is_empty():
		return

	var base := parts[0].strip_edges()
	if base == GIVE_QUEST_SIGNAL:
		# Tylko GiveQuest jest limitowany do jednego zadania na przebieg dialogu.
		if _granted_this_dialog:
			return
		var priority_override := -1
		var task_id_override := ""
		if parts.size() > 1:
			var arg := parts[1].strip_edges()
			if arg.is_valid_int():
				priority_override = int(arg)
			else:
				task_id_override = arg
		var granted := false
		if task_id_override != "":
			granted = grant_task(task_id_override, priority_override)
		else:
			granted = give_task_for_dialog(dialog_id, priority_override)
		if granted:
			_granted_this_dialog = true
	elif base == COMPLETE_QUEST_SIGNAL:
		var task_id := ""
		if parts.size() > 1:
			task_id = parts[1].strip_edges()
		else:
			var definition := get_definition_by_dialog(dialog_id)
			task_id = str(definition.get("id", ""))
		if task_id != "":
			complete_task(task_id)
	elif base == OBJECTIVE_SIGNAL:
		if parts.size() >= 3:
			var task_id := parts[1].strip_edges()
			var objective_id := parts[2].strip_edges()
			var amount := 1
			var absolute := false
			if parts.size() > 3:
				var value_text := parts[3].strip_edges()
				if value_text.begins_with("="):
					absolute = true
					value_text = value_text.substr(1).strip_edges()
				if value_text.is_valid_int():
					amount = int(value_text)
			report_objective(task_id, objective_id, amount, absolute)


# ------------------------------------------------------------------ wewnętrzne

func _grant_definition(index: int, priority_override: int) -> bool:
	var definition: Dictionary = _definitions[index]
	var id := str(definition["id"])
	if is_granted(id):
		return false
	# Zadania z przyszłych dni dopiero poczekają (dzień 2 nie może wpaść w dzień 1).
	var current_day := campaign_day()
	if int(definition.get("day", 1)) > current_day:
		return false
	if not _requirements_met(definition):
		push_warning("[TaskManager] Brak wymagań dla zadania '%s'." % id)
		return false

	var priority := int(definition.get("priority", DEFAULT_PRIORITY))
	if priority_override >= MIN_PRIORITY and priority_override <= MAX_PRIORITY:
		priority = priority_override

	var entry: Dictionary = _progress.get(id, {})
	entry["active"] = int(entry.get("active", 0)) + 1
	entry["completed"] = int(entry.get("completed", 0))
	entry["failed"] = int(entry.get("failed", 0))
	entry["grant_day"] = current_day
	entry["priority"] = priority
	entry["stars"] = int(entry.get("stars", 0))
	entry["objectives"] = _merge_objective_progress(definition, entry.get("objectives", {}))
	_progress[id] = entry

	sync_item_objectives(false)
	_sync_flags()
	task_added.emit(_build_task_view(definition, entry))
	tasks_changed.emit()
	progress_changed.emit()
	return true


func _unlock_tasks(definition: Dictionary) -> void:
	for unlock_id in definition.get("unlocks", []):
		grant_task(str(unlock_id))


func _requirements_met(definition: Dictionary) -> bool:
	for required_id in definition.get("requires", []):
		if not has_completed(str(required_id)):
			return false
	return true


func _required_objectives_done(definition: Dictionary, entry: Dictionary) -> bool:
	var objectives: Dictionary = entry.get("objectives", {})
	for objective in definition.get("objectives", []):
		if bool(objective.get("optional", false)):
			continue
		var oid := str(objective.get("id", ""))
		if int(objectives.get(oid, 0)) < int(objective.get("amount", 1)):
			return false
	return true


func _calculate_stars(definition: Dictionary, entry: Dictionary, _forced: bool) -> int:
	var required_total := 0
	var required_done := 0
	var optional_total := 0
	var optional_done := 0
	var progress: Dictionary = entry.get("objectives", {})

	for objective in definition.get("objectives", []):
		var oid := str(objective.get("id", ""))
		var amount := int(objective.get("amount", 1))
		var done := int(progress.get(oid, 0)) >= amount
		if bool(objective.get("optional", false)):
			optional_total += 1
			if done:
				optional_done += 1
		else:
			required_total += 1
			if done:
				required_done += 1

	var required_ok := required_total == 0 or required_done == required_total
	var stars := 1
	if required_ok:
		stars = 2
		if optional_total > 0 and optional_done == optional_total:
			stars = 3
	return clampi(stars, MIN_STARS, int(definition.get("stars_max", DEFAULT_STARS_MAX)))


func _merge_objective_progress(definition: Dictionary, existing: Variant) -> Dictionary:
	var out := {}
	var raw: Dictionary = existing if typeof(existing) == TYPE_DICTIONARY else {}
	for objective in definition.get("objectives", []):
		var oid := str(objective.get("id", ""))
		if oid == "":
			continue
		out[oid] = clampi(int(raw.get(oid, 0)), 0, int(objective.get("amount", 1)))
	return out


func _find_objective(definition: Dictionary, objective_id: String) -> Dictionary:
	for objective in definition.get("objectives", []):
		if str(objective.get("id", "")) == objective_id:
			return objective
	return {}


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
		"title": str(definition.get("title", definition["description"])),
		"description": str(definition["description"]),
		"priority": int(entry.get("priority", definition.get("priority", DEFAULT_PRIORITY))),
		"order": int(definition.get("order", 0)),
		"count": int(entry.get("active", 0)),
		"completed": int(entry.get("completed", 0)),
		"failed": int(entry.get("failed", 0)),
		"grant_day": int(entry.get("grant_day", 1)),
		"stars": int(entry.get("stars", 0)),
		"day": int(definition.get("day", 1)),
		"ready": _required_objectives_done(definition, entry),
		"objectives": _build_objective_views(definition, entry),
	}


func _build_objective_views(definition: Dictionary, entry: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var progress: Dictionary = entry.get("objectives", {})
	for objective in definition.get("objectives", []):
		var oid := str(objective.get("id", ""))
		var amount := int(objective.get("amount", 1))
		var current := clampi(int(progress.get(oid, 0)), 0, amount)
		out.append({
			"id": oid,
			"text": str(objective.get("text", oid)),
			"type": str(objective.get("type", "auto")),
			"target": str(objective.get("target", "")),
			"amount": amount,
			"current": current,
			"done": current >= amount,
			"optional": bool(objective.get("optional", false)),
		})
	return out


func _sort_task_views(tasks: Array[Dictionary]) -> void:
	tasks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["priority"] != b["priority"]:
			return a["priority"] < b["priority"]
		if int(a.get("order", 0)) != int(b.get("order", 0)):
			return int(a.get("order", 0)) < int(b.get("order", 0))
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
		var entry: Variant = _progress.get(id)
		var active := typeof(entry) == TYPE_DICTIONARY and int(entry.get("active", 0)) > 0
		var completed := has_completed(id)

		if is_granted(id):
			flags["task_granted_" + id] = true
			flags["dialog_gave_quest_" + dialog_id] = true
		else:
			flags.erase("task_granted_" + id)
			flags.erase("dialog_gave_quest_" + dialog_id)

		if completed:
			flags["task_completed_" + id] = true
			flags["task_stars_" + id] = int(entry.get("stars", 0))
		else:
			flags.erase("task_completed_" + id)
			flags.erase("task_stars_" + id)

		if active:
			flags["task_ready_" + id] = _required_objectives_done(definition, entry)
		else:
			flags.erase("task_ready_" + id)

		if typeof(entry) == TYPE_DICTIONARY and int(entry.get("failed", 0)) > 0:
			flags["task_failed_" + id] = true
		else:
			flags.erase("task_failed_" + id)

		var progress: Dictionary = entry.get("objectives", {}) if typeof(entry) == TYPE_DICTIONARY else {}
		for objective in definition.get("objectives", []):
			var oid := str(objective.get("id", ""))
			var done := int(progress.get(oid, 0)) >= int(objective.get("amount", 1))
			var flag := "task_obj_%s_%s" % [id, oid]
			if done and (active or completed):
				flags[flag] = true
			else:
				flags.erase(flag)


func _prune_progress_for_catalog() -> void:
	var valid := {}
	for definition in _definitions:
		valid[str(definition["id"])] = true

	for id in _progress.keys():
		if not valid.has(id):
			_progress.erase(id)

	for definition in _definitions:
		var id := str(definition["id"])
		var entry: Variant = _progress.get(id)
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		entry["objectives"] = _merge_objective_progress(definition, entry.get("objectives", {}))
		_progress[id] = entry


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

	var title := str(raw.get("title", "")).strip_edges()
	if title == "":
		title = description

	var objectives: Array[Dictionary] = []
	var seen_objectives := {}
	var raw_objectives: Variant = raw.get("objectives", [])
	if typeof(raw_objectives) == TYPE_ARRAY:
		for objective_raw in raw_objectives:
			var objective := _sanitize_objective(objective_raw)
			if objective.is_empty():
				continue
			var oid := str(objective["id"])
			if seen_objectives.has(oid):
				push_warning("[TaskManager] Duplikat celu '%s' w zadaniu '%s' — pomijam." % [oid, id])
				continue
			seen_objectives[oid] = true
			objectives.append(objective)

	return {
		"id": id,
		"dialog_id": dialog_id,
		"title": title,
		"description": description,
		"priority": clampi(int(raw.get("priority", DEFAULT_PRIORITY)), MIN_PRIORITY, MAX_PRIORITY),
		"day": maxi(1, int(raw.get("day", 1))),
		## Kolejność wyświetlania w obrębie tego samego priorytetu (mniejsza = wyżej).
		"order": int(raw.get("order", 0)),
		## Koszt czasu w godzinach; -1 = domyślnie wg priorytetu.
		"hours": float(raw.get("hours", -1.0)),
		## Task krytyczny: jego nieukończenie oznacza śmierć przypisanego NPC.
		"critical": bool(raw.get("critical", false)),
		## Id mieszkańca, którego dotyczy zadanie (dla śmierci/ikon w dzienniku).
		"npc": str(raw.get("npc", "")).strip_edges(),
		"stars_max": clampi(int(raw.get("stars_max", DEFAULT_STARS_MAX)), MIN_STARS, MAX_STARS),
		"requires": _sanitize_id_array(raw.get("requires", [])),
		"unlocks": _sanitize_id_array(raw.get("unlocks", [])),
		"objectives": objectives,
	}


func _sanitize_objective(item: Variant) -> Dictionary:
	if typeof(item) != TYPE_DICTIONARY:
		push_warning("[TaskManager] Pomijam cel: to nie jest obiekt.")
		return {}

	var raw: Dictionary = item
	var id := _clean_id(str(raw.get("id", "")))
	if id == "":
		push_warning("[TaskManager] Pomijam cel bez 'id'.")
		return {}

	var text := str(raw.get("text", "")).strip_edges()
	if text == "":
		text = id

	return {
		"id": id,
		"text": text,
		"type": str(raw.get("type", "auto")).strip_edges().to_lower(),
		"target": str(raw.get("target", "")).strip_edges(),
		"amount": maxi(1, int(raw.get("amount", 1))),
		"optional": bool(raw.get("optional", false)),
	}


func _sanitize_id_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for item in value:
		var id := _clean_id(str(item))
		if id != "" and not out.has(id):
			out.append(id)
	return out

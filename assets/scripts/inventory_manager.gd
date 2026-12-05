extends Node
## Autoload: InventoryManager
## Ekwipunek gracza trzymany TYLKO w pamięci (bez zapisu między sesjami).
##
## Definicje przedmiotów: res://assets/items/items.json
## {
##   "items": [
##     {"id": "food", "name": "Jedzenie", "description": "..."}
##   ]
## }
##
## Obsługuje sygnały DialogManagera:
##   "GiveItem:<item_id>[:<sztuki>]"  -> dodaje przedmiot (np. ze sklepu),
##   "TakeItem:<item_id>[:<sztuki>]"  -> zabiera przedmiot (np. oddanie NPC),
##   "CompleteTask[:<task_id>]"       -> przekazuje ukończenie do TaskManagera.
##
## Flagi w DialogManager.flags (do bramek IF w dialogach):
##   "has_<item_id>"   -> bool, czy gracz ma >= 1 sztukę,
##   "count_<item_id>" -> int, aktualna liczba sztuk.
##
## Po każdej zmianie InventoryManager prosi TaskManager o zsynchronizowanie
## celów typu "item" (sync_item_objectives).

signal inventory_changed(item_id: String, count: int)
signal item_added(item_id: String, count: int, total: int)
signal item_removed(item_id: String, count: int, total: int)

const ITEMS_PATH := "res://assets/items/items.json"

var items_path: String = ITEMS_PATH

## id -> {"id", "name", "description"}
var _definitions: Dictionary = {}
## id -> liczba sztuk (publiczne, zgodne ze starym API)
var items: Dictionary = {}

var _dialog_manager: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_catalog()
	_late_connect()


# ------------------------------------------------------------------ publiczne

func load_catalog(path: String = "") -> bool:
	var file_path := path if path != "" else items_path
	_definitions.clear()

	if not FileAccess.file_exists(file_path):
		push_error("[InventoryManager] Brak katalogu przedmiotów: %s" % file_path)
		return false

	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_error("[InventoryManager] Nie można otworzyć: %s" % file_path)
		return false

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[InventoryManager] Zły format JSON: %s" % file_path)
		return false

	var data: Dictionary = parsed
	var raw: Variant = data.get("items", [])
	if typeof(raw) != TYPE_ARRAY:
		push_error("[InventoryManager] Pole 'items' musi być tablicą: %s" % file_path)
		return false

	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			push_warning("[InventoryManager] Pomijam przedmiot: to nie jest obiekt.")
			continue
		var raw_item: Dictionary = item
		var id := str(raw_item.get("id", "")).strip_edges()
		if id == "":
			push_warning("[InventoryManager] Pomijam przedmiot bez 'id'.")
			continue
		var name := str(raw_item.get("name", "")).strip_edges()
		if name == "":
			name = id
		_definitions[id] = {
			"id": id,
			"name": name,
			"description": str(raw_item.get("description", "")).strip_edges(),
		}

	return true


## Zgodne ze starym API (sklepy/podnoszenie): dodaje i emituje sygnały.
func add_item(item_id: String, count: int = 1) -> void:
	add(item_id, count)


## Nowe API: dodaje przedmiot i zwraca nowy stan licznika.
func add(item_id: String, amount: int = 1) -> int:
	var id := item_id.strip_edges()
	if id == "" or amount <= 0:
		return count(id)
	if not _definitions.has(id):
		push_warning("[InventoryManager] Dodaję nieznany przedmiot '%s'." % id)

	items[id] = int(items.get(id, 0)) + amount
	_sync_flags(id)
	item_added.emit(id, amount, int(items[id]))
	inventory_changed.emit(id, int(items[id]))
	_sync_tasks()
	return int(items[id])


func remove_item(item_id: String, count: int = 1) -> bool:
	return remove(item_id, count)


func remove(item_id: String, amount: int = 1) -> bool:
	var id := item_id.strip_edges()
	if id == "" or amount <= 0:
		return false

	var current := int(items.get(id, 0))
	if current < amount:
		push_warning("[InventoryManager] remove_item: za mało '%s' (mam %d, chcę zabrać %d)." % [id, current, amount])
		return false

	var left := current - amount
	if left <= 0:
		items.erase(id)
	else:
		items[id] = left

	_sync_flags(id)
	item_removed.emit(id, amount, int(items.get(id, 0)))
	inventory_changed.emit(id, int(items.get(id, 0)))
	_sync_tasks()
	return true


func has_item(item_id: String, count: int = 1) -> bool:
	return int(items.get(item_id.strip_edges(), 0)) >= maxi(count, 1)


func has(item_id: String, amount: int = 1) -> bool:
	return has_item(item_id, amount)


func count(item_id: String) -> int:
	return int(items.get(item_id.strip_edges(), 0))


## Zgodne ze starym API: id -> liczba sztuk.
func get_items() -> Dictionary:
	return items.duplicate()


## Lista do UI: [{"id", "name", "description", "count"}, ...].
func get_item_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in items.keys():
		var amount := int(items[id])
		if amount <= 0:
			continue
		var definition: Dictionary = _definitions.get(id, {})
		out.append({
			"id": str(id),
			"name": str(definition.get("name", id)),
			"description": str(definition.get("description", "")),
			"count": amount,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["id"]) < str(b["id"])
	)
	return out


func get_definition(item_id: String) -> Dictionary:
	var definition: Variant = _definitions.get(item_id.strip_edges())
	if typeof(definition) != TYPE_DICTIONARY:
		return {}
	return definition.duplicate(true)


func is_known(item_id: String) -> bool:
	return _definitions.has(item_id.strip_edges())


func clear() -> void:
	reset()


func reset() -> void:
	var keys := items.keys()
	items.clear()
	for id in keys:
		_sync_flags(str(id))
		inventory_changed.emit(str(id), 0)
	_sync_tasks()


# ------------------------------------------------------------------ dialogi

func _late_connect() -> void:
	if not is_inside_tree():
		return
	_dialog_manager = get_node_or_null("/root/DialogManager")
	if _dialog_manager == null:
		push_warning("[InventoryManager] Brak autoload DialogManager — sygnały dialogów nie będą działać.")
		return
	if not _dialog_manager.signal_requested.is_connected(_on_dialog_signal):
		_dialog_manager.signal_requested.connect(_on_dialog_signal)


func _on_dialog_signal(signal_name: String, dialog_id: String, _line_id: String) -> void:
	var raw := signal_name.strip_edges()
	var parts := raw.split(":", false)
	if parts.is_empty():
		return

	var base := parts[0].strip_edges()
	match base:
		"GiveItem":
			var parsed := _parse_item_arg(raw)
			add_item(parsed[0], parsed[1])
		"TakeItem":
			var parsed := _parse_item_arg(raw)
			remove_item(parsed[0], parsed[1])
		"CompleteTask":
			var target := parts[1].strip_edges() if parts.size() > 1 else ""
			_forward_complete_task(target, dialog_id)


## "GiveItem:item_id:sztuki" -> [id, sztuki]. Puste id zwraca ["", 1].
func _parse_item_arg(raw_signal: String) -> Array:
	var parts := raw_signal.split(":", false)
	var id := ""
	var count := 1
	if parts.size() > 1:
		id = parts[1].strip_edges()
	if parts.size() > 2 and parts[2].strip_edges().is_valid_int():
		count = maxi(parts[2].strip_edges().to_int(), 1)
	if id == "":
		push_warning("[InventoryManager] Sygnał bez item_id: '%s'." % raw_signal)
	return [id, count]


func _forward_complete_task(task_id: String, dialog_id: String) -> void:
	var task_manager := get_node_or_null("/root/TaskManager")
	if task_manager == null:
		push_warning("[InventoryManager] CompleteTask '%s': brak TaskManagera." % task_id)
		return

	var target := task_id.strip_edges()
	if target == "" and task_manager.has_method("get_definition_by_dialog"):
		var definition: Dictionary = task_manager.call("get_definition_by_dialog", dialog_id)
		target = str(definition.get("id", ""))
	if target == "":
		target = dialog_id

	if task_manager.has_method("complete_task"):
		task_manager.call("complete_task", target)
	elif task_manager.has_method("try_complete"):
		task_manager.call("try_complete", target)
	else:
		push_warning("[InventoryManager] CompleteTask '%s': TaskManager nie ma metody complete_task/try_complete." % target)


# ------------------------------------------------------------------ wewnętrzne

func _sync_flags(item_id: String) -> void:
	if _dialog_manager == null:
		return
	var flags: Dictionary = _dialog_manager.get("flags")
	var have := int(items.get(item_id, 0))
	flags["has_" + item_id] = have > 0
	flags["count_" + item_id] = have


func _sync_tasks() -> void:
	if not is_inside_tree():
		return
	var manager := get_node_or_null("/root/TaskManager")
	if manager != null and manager.has_method("sync_item_objectives"):
		manager.call("sync_item_objectives")

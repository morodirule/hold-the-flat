extends Node
## Autoload: InventoryManager (dodać w project.godot PONIŻEJ DialogManager)
## Prosty ekwipunek: licznik sztuk na item_id, tylko w pamięci (reset przy restarcie gry).
##
## Nasłuchuje DialogManager.signal_requested i obsługuje sygnały:
##   "GiveItem:<item_id>[:<sztuki>]"    -> dodaje przedmiot (np. ze sklepu)
##   "TakeItem:<item_id>[:<sztuki>]"    -> zabiera przedmiot (np. oddanie NPC)
##   "CompleteTask:<task_id>"           -> przekazuje do TaskManagera (jeśli istnieje)
## Sygnału "GiveQuest" TEN skrypt nie rusza — to zadanie TaskManagera.
##
## Flagi w DialogManager.flags (do bramek IF w dialogach):
##   "has_<item_id>"   -> bool, czy gracz ma >= 1 sztukę
##   "count_<item_id>" -> int, aktualna liczba sztuk

signal inventory_changed(item_id: String, count: int)
signal item_added(item_id: String)
signal item_removed(item_id: String)

## item_id -> int (liczba sztuk)
var items: Dictionary = {}

var _dialog_manager: Node = null


func _ready() -> void:
	_late_connect()


func _late_connect() -> void:
	_dialog_manager = get_node_or_null("/root/DialogManager")
	if _dialog_manager != null:
		if not _dialog_manager.is_connected("signal_requested", _on_dialog_signal):
			_dialog_manager.connect("signal_requested", _on_dialog_signal)
	else:
		push_warning("[InventoryManager] Brak autoload DialogManager — sygnały dialogów nie będą działać.")


func add_item(item_id: String, count: int = 1) -> void:
	var id := item_id.strip_edges()
	if id == "":
		push_warning("[InventoryManager] add_item: pusty item_id.")
		return
	if count < 1:
		count = 1
	items[id] = int(items.get(id, 0)) + count
	_sync_flags(id)
	item_added.emit(id)
	inventory_changed.emit(id, int(items[id]))


func remove_item(item_id: String, count: int = 1) -> bool:
	var id := item_id.strip_edges()
	if id == "":
		push_warning("[InventoryManager] remove_item: pusty item_id.")
		return false
	if count < 1:
		count = 1
	var have := int(items.get(id, 0))
	if have < count:
		push_warning("[InventoryManager] remove_item: za mało '%s' (mam %d, chcę zabrać %d)." % [id, have, count])
		return false
	var left := have - count
	if left <= 0:
		items.erase(id)
	else:
		items[id] = left
	_sync_flags(id)
	item_removed.emit(id)
	inventory_changed.emit(id, int(items.get(id, 0)))
	return true


func has_item(item_id: String, count: int = 1) -> bool:
	return int(items.get(item_id.strip_edges(), 0)) >= maxi(count, 1)


func get_items() -> Dictionary:
	return items.duplicate()


func clear() -> void:
	var keys := items.keys()
	items.clear()
	for id in keys:
		_sync_flags(str(id))
		inventory_changed.emit(str(id), 0)


func _on_dialog_signal(signal_name: String, dialog_id: String, _line_id: String) -> void:
	var prefix := signal_name
	var arg := ""
	var sep := signal_name.find(":")
	if sep >= 0:
		prefix = signal_name.substr(0, sep)
		arg = signal_name.substr(sep + 1)
	match prefix:
		"GiveItem":
			var parsed := _parse_item_arg(arg)
			add_item(parsed[0], parsed[1])
		"TakeItem":
			var parsed := _parse_item_arg(arg)
			remove_item(parsed[0], parsed[1])
		"CompleteTask":
			_forward_complete_task(arg, dialog_id)


## "item_id" albo "item_id:sztuki" -> [id, sztuki]. Puste id zwraca ["", 1].
func _parse_item_arg(arg: String) -> Array:
	var parts := arg.split(":", true, 1)
	var id := parts[0].strip_edges()
	var count := 1
	if parts.size() > 1 and parts[1].strip_edges().is_valid_int():
		count = maxi(parts[1].strip_edges().to_int(), 1)
	if id == "":
		push_warning("[InventoryManager] Sygnał bez item_id: '%s'." % arg)
	return [id, count]


func _forward_complete_task(task_id: String, dialog_id: String) -> void:
	var target := task_id.strip_edges()
	if target == "":
		target = dialog_id
	var task_manager := get_node_or_null("/root/TaskManager")
	if task_manager == null:
		push_warning("[InventoryManager] CompleteTask '%s': brak TaskManagera, zadanie nieukończone." % target)
		return
	if task_manager.has_method("complete_task"):
		task_manager.call("complete_task", target)
	elif task_manager.has_method("try_complete"):
		task_manager.call("try_complete", target)
	else:
		push_warning("[InventoryManager] CompleteTask '%s': TaskManager nie ma metody complete_task/try_complete." % target)
		return
	if _dialog_manager != null:
		_dialog_manager.set("flags", _flags_with_task_done(_dialog_manager.get("flags"), target))


func _flags_with_task_done(flags: Variant, task_id: String) -> Dictionary:
	var d := {}
	if flags is Dictionary:
		d = (flags as Dictionary).duplicate()
	d["task_completed_" + task_id] = true
	return d


func _sync_flags(item_id: String) -> void:
	if _dialog_manager == null:
		return
	var f := _dialog_manager.get("flags") as Dictionary
	if f == null:
		return
	var have := int(items.get(item_id, 0))
	f["has_" + item_id] = have > 0
	f["count_" + item_id] = have

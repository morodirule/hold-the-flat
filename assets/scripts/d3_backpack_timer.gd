extends Node
## Timer plecaka Dnia 3 (mieszkanie): po przyznaniu d3_plecak odlicza limit,
## a po timeout kończy kampanię ENDING 2 (spóźnienie na ewakuację).
## Wzorzec cutscenki: res://assets/scripts/dach_ending.gd.
##
## Plecak to Interactable z dialogiem D3Backpack (flaga backpack_packed).
## Timer nie tyka Dnia 1–2 ani po spakowaniu / zakończeniu kampanii.

## Limit w sekundach czasu rzeczywistego (nie czasu gry).
@export var limit_seconds: float = 300.0

var _elapsed: float = 0.0
var _armed: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_signal("task_added"):
		if not tm.is_connected("task_added", _on_task_added):
			tm.connect("task_added", _on_task_added)
	_check_armed()


func _process(delta: float) -> void:
	if not _armed:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		if bool(flags.get("backpack_packed", false)):
			_armed = false
			return
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or (cm.has_method("is_finished") and bool(cm.call("is_finished"))):
		_armed = false
		return
	_elapsed += delta
	if _elapsed >= limit_seconds:
		_armed = false
		_trigger_late_ending()


func _on_task_added(_task: Dictionary) -> void:
	_check_armed()


func _check_armed() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null or not tm.has_method("has_task"):
		return
	if bool(tm.call("has_task", "d3_plecak")):
		if not _armed:
			_elapsed = 0.0
		_armed = true


## ENDING 2: spóźnienie — śmigłowiec odlatuje bez Adama.
func _trigger_late_ending() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		flags["ending_2_late"] = true
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_method("finish_campaign"):
		cm.call("finish_campaign", "ending_2")

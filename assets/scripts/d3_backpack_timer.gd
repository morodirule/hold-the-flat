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
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_signal("day_started"):
		if not cm.is_connected("day_started", _on_day_started):
			cm.connect("day_started", _on_day_started)
	_check_armed()


func _process(delta: float) -> void:
	if not _armed:
		_check_armed()
	if not _armed:
		return
	# Nie odliczaj podczas karty dnia / pełnoekranowych overlayów.
	if is_inside_tree() and not get_tree().get_nodes_in_group("day_card_overlay").is_empty():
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
	if bool(get_tree().paused):
		return
	_elapsed += delta
	if _elapsed >= limit_seconds:
		_armed = false
		_trigger_late_ending()


func _on_day_started(_day: int) -> void:
	_check_armed()


func _check_armed() -> void:
	if _armed:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	if not bool(flags.get("day3_started", false)):
		return
	if bool(flags.get("backpack_packed", false)):
		return
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or int(cm.get("day")) != 3:
		return
	_elapsed = 0.0
	_armed = true


## ENDING 2: spóźnienie — śmigłowiec odlatuje bez Adama.
## Nie kończymy kampanii natychmiast: gracz może nadal dojść na dach
## i zobaczyć scenę finałową z innym tekstem.
func _trigger_late_ending() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		flags["ending_2_late"] = true
		flags["chopper_left"] = true
	# Rozegraj zakończenie od razu: dach uruchomi automatyczną cutscenkę
	# odlotu (bez możliwości wejścia do helikoptera).
	call_deferred("_open_late_ending")


func _open_late_ending() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var err := tree.change_scene_to_file("res://assets/scenes/levels/dach.tscn")
	if err != OK:
		push_error("D3BackpackTimer: nie udało się uruchomić ENDING 2 (błąd %d)." % err)

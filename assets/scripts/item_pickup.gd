class_name ItemPickup
extends Area3D
## Podnoszenie przedmiotu z ziemi: wejdź + naciśnij E, przedmiot trafia do InventoryManager.
## Po podniesieniu ukrywa się (one_shot). Wzorowane na dialog_trigger.gd.

## Id przedmiotu z tasks.json / dialogów sklepowych (np. "cukierek", "hearing_batteries").
@export var item_id: String = "cukierek"
## Ile sztuk daje podniesienie.
@export var item_count: int = 1
## Podpis w prompcie (pusty = sam item_id).
@export var item_label: String = ""
@export var prompt_text: String = "[E] Podnieś"
@export var one_shot: bool = true
## Akcja z InputMap (domyślnie "context", czyli E).
@export var action_name: String = "context"

var _player_in_range: bool = false
var _used: bool = false
var _inventory: Node = null
var _manager: Node = null


func _ready() -> void:
	_inventory = get_node_or_null("/root/InventoryManager")
	_manager = get_node_or_null("/root/DialogManager")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _unhandled_input(event: InputEvent) -> void:
	if not _player_in_range or (_used and one_shot):
		return
	# Nie podkradaj E w trakcie aktywnego dialogu.
	if _manager != null and bool(_manager.get("is_active")):
		return
	if event.is_action_pressed(action_name):
		_pick_up()


func _pick_up() -> void:
	if _inventory == null or not _inventory.has_method("add_item"):
		push_error("[ItemPickup] Brak autoload InventoryManager — nie mogę dodać '%s'." % item_id)
		return
	_inventory.call("add_item", item_id, maxi(item_count, 1))
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_pickup"):
		am.call("play_pickup")
	if one_shot:
		_used = true
		_hide_pickup()
	if _manager != null and _manager.has_method("clear_prompt"):
		_manager.call("clear_prompt", self)


func _hide_pickup() -> void:
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	visible = false
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", true)


func _on_body_entered(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_range = true
	if _used and one_shot:
		return
	if _manager != null and bool(_manager.get("is_active")):
		return
	if _manager != null and _manager.has_method("set_prompt"):
		_manager.call("set_prompt", _make_prompt(), self)


func _physics_process(_delta: float) -> void:
	# Bezpiecznik jak w DialogTrigger: prompt wraca sam, gdyby zgasł.
	if not _player_in_range or (_used and one_shot):
		return
	if _manager == null or bool(_manager.get("is_active")):
		return
	if _manager.has_method("refresh_prompt_for"):
		_manager.call("refresh_prompt_for", self, _make_prompt())


func _on_body_exited(body: Node3D) -> void:
	if not _is_player(body):
		return
	_player_in_range = false
	if _manager != null and _manager.has_method("clear_prompt"):
		if not bool(_manager.get("is_active")):
			_manager.call("clear_prompt", self)


func _make_prompt() -> String:
	var label := item_label.strip_edges()
	if label == "":
		label = item_id
	return "%s: %s" % [prompt_text, label]


func _is_player(body: Node) -> bool:
	if body == null:
		return false
	if body.is_in_group("player"):
		return true
	# Fallback dla sceny bez grupy: Player to CharacterBody3D z kamerą.
	return body is CharacterBody3D and body.get_node_or_null("Camera3D") != null

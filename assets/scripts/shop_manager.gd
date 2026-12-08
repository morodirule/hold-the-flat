extends Node

signal shop_entered(shop_id: String)
signal shop_blocked(shop_id: String, reason: String)

const SHOPS: Dictionary = {
	"sklep": {
		"display_name": "Sklep",
		"icon": "res://assets/mapa/sklep.png",
		"scene": "res://assets/scenes/levels/sklep_sklep.tscn",
	},
	"apteka": {
		"display_name": "Apteka",
		"icon": "res://assets/mapa/apteka.png",
		"scene": "res://assets/scenes/levels/sklep_apteka.tscn",
	},
	"stonka": {
		"display_name": "Stonka",
		"icon": "res://assets/mapa/stonka.png",
		"scene": "res://assets/scenes/levels/sklep_stonka.tscn",
	},
	"galeria": {
		"display_name": "Galeria",
		"icon": "res://assets/mapa/galeria.png",
		"scene": "res://assets/scenes/levels/sklep_galeria.tscn",
	},
}

static var visited_shop_today: String = ""
static var visited_day: int = -1
static var claimed_items: Dictionary = {}

var current_day: int = -1

func can_enter(shop_id: String) -> bool:
	if not SHOPS.has(shop_id):
		return false
	_sync_day()
	if visited_shop_today != "" and visited_shop_today != shop_id:
		return false
	return true

func get_block_reason(shop_id: String) -> String:
	if not SHOPS.has(shop_id):
		return "unknown_shop"
	_sync_day()
	if visited_shop_today != "" and visited_shop_today != shop_id:
		return "one_shop_per_day"
	return ""

func enter_shop(shop_id: String) -> bool:
	if not SHOPS.has(shop_id):
		shop_blocked.emit(shop_id, "unknown_shop")
		_prompt(Localization.t("Nieznany sklep: %s.") % shop_id)
		_play_blocked()
		return false
	if not can_enter(shop_id):
		shop_blocked.emit(shop_id, "one_shop_per_day")
		var prev_name: String = str(SHOPS.get(visited_shop_today, {}).get("display_name", visited_shop_today))
		_prompt(Localization.t("Dziś byłeś już w sklepie: %s. Wróć jutro.") % prev_name)
		_play_blocked()
		return false
	visited_shop_today = shop_id
	visited_day = current_day
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		if int(current_day) == 1:
			flags["day1_shop"] = shop_id
			flags["day1_shop_" + shop_id] = true
		flags["shop_day_%d" % int(current_day)] = shop_id
		flags["shop_" + shop_id] = true
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_method("register_expedition_milestone"):
		cm.call("register_expedition_milestone")
	shop_entered.emit(shop_id)
	_play_click()
	var scene_path: String = str(SHOPS[shop_id].get("scene", "res://assets/scenes/levels/sklep_%s.tscn" % shop_id))
	if ResourceLoader.exists(scene_path):
		var fade: Node = get_tree().get_first_node_in_group("fade_overlay")
		if fade != null and fade.has_method("fade_to_scene"):
			fade.call("fade_to_scene", scene_path)
		else:
			get_tree().change_scene_to_file(scene_path)
	else:
		_prompt(Localization.t("Sklep w budowie: %s — otwarcie wkrótce.") % SHOPS[shop_id].get("display_name", shop_id))
	return true

func reset_day_stub() -> void:
	visited_shop_today = ""
	visited_day = -1
	claimed_items.clear()

func _campaign_day() -> int:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return -1
	var day_value: Variant = cm.get("day")
	if typeof(day_value) == TYPE_INT:
		return int(day_value)
	return -1

func _sync_day() -> void:
	var today := _campaign_day()
	current_day = today
	if visited_shop_today != "" and today != -1 and visited_day != -1 and visited_day != today:
		visited_shop_today = ""
		visited_day = -1
	_prune_claims(today)

static func claim_key(shop_id: String, item_id: String) -> String:
	return "%s:%s" % [shop_id.strip_edges(), item_id.strip_edges()]

func today() -> int:
	return _campaign_day()

func is_claimed(shop_id: String, item_id: String) -> bool:
	_sync_day()
	var key := claim_key(shop_id, item_id)
	if not claimed_items.has(key):
		return false
	var day: int = int(claimed_items[key])
	var now := _campaign_day()
	if now == -1:
		return true
	return day == now

static func is_claimed_static(shop_id: String, item_id: String, today: int) -> bool:
	var key := claim_key(shop_id, item_id)
	if not claimed_items.has(key):
		return false
	if today == -1:
		return true
	return int(claimed_items[key]) == today

func mark_claimed(shop_id: String, item_id: String) -> bool:
	_sync_day()
	var key := claim_key(shop_id, item_id)
	var now := _campaign_day()
	if claimed_items.has(key):
		if now == -1:
			return false
		if int(claimed_items[key]) == now:
			return false
	claimed_items[key] = now
	return true

static func mark_claimed_static(shop_id: String, item_id: String, today: int) -> bool:
	var key := claim_key(shop_id, item_id)
	if claimed_items.has(key):
		if today == -1:
			return false
		if int(claimed_items[key]) == today:
			return false
	claimed_items[key] = today
	return true

func is_shop_emptied_today(shop_id: String, item_ids: Array) -> bool:
	if item_ids.is_empty():
		return false
	for item_id in item_ids:
		if not is_claimed(shop_id, str(item_id)):
			return false
	return true

func _prune_claims(today: int) -> void:
	if today == -1:
		return
	var stale: Array = []
	for key in claimed_items.keys():
		if int(claimed_items[key]) != today:
			stale.append(key)
	for key in stale:
		claimed_items.erase(key)

func get_save_state() -> Dictionary:
	return {
		"visited_shop_today": visited_shop_today,
		"visited_day": visited_day,
		"claimed_items": claimed_items.duplicate(),
	}

func apply_save_state(state: Dictionary) -> void:
	visited_shop_today = str(state.get("visited_shop_today", ""))
	visited_day = int(state.get("visited_day", -1))
	claimed_items.clear()
	var saved: Variant = state.get("claimed_items", {})
	if typeof(saved) == TYPE_DICTIONARY:
		for key in (saved as Dictionary).keys():
			claimed_items[str(key)] = int((saved as Dictionary)[key])
	_sync_day()

func _prompt(text: String) -> void:
	var dm: Node = get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("set_prompt"):
		dm.call("set_prompt", text)

func _play_click() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_ui_click"):
		am.call("play_ui_click")

func _play_blocked() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_blocked"):
		am.call("play_blocked")

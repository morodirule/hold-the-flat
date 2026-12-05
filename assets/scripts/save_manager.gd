extends Node
## Autoload: SaveManager — zapis/wczytanie postępu do user://savegame.cfg.
## Zapisuje: aktualną scenę, zadania (TaskManager._progress), ekwipunek,
## flagi DialogManagera, stan CampaignManagera, ustawienia dnia sklepu.
## Wczytanie odtwarza stan i przeładowuje scenę.

signal game_saved
signal game_loaded
signal save_missing

const PATH := "user://savegame.cfg"
## ShopManager jest sceną-lokalną (nie autoloadem), więc jego statyczny stan
## dzienny (visited + dzienny łup anti-farming) czytamy przez klasę skryptu.
const SHOP_SCRIPT := preload("res://assets/scripts/shop_manager.gd")


func has_save() -> bool:
	return FileAccess.file_exists(PATH)


func save_game() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "scene", get_tree().current_scene.scene_file_path if get_tree().current_scene != null else "")
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null:
		cfg.set_value("tasks", "progress", tm.get("_progress"))
	var im := get_node_or_null("/root/InventoryManager")
	if im != null:
		cfg.set_value("inventory", "items", im.get("items"))
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		cfg.set_value("dialog", "flags", dm.get("flags"))
		cfg.set_value("dialog", "history", dm.get("history"))
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null:
		cfg.set_value("campaign", "day", cm.get("day"))
		cfg.set_value("campaign", "phase", cm.get("phase"))
		cfg.set_value("campaign", "hours_left", cm.get("hours_left"))
		cfg.set_value("campaign", "panic", cm.get("panic"))
		cfg.set_value("campaign", "trust", cm.get("trust"))
		cfg.set_value("campaign", "infection_risk", cm.get("infection_risk"))
		cfg.set_value("campaign", "finished", cm.get("_finished"))
		cfg.set_value("campaign", "bad_ending", cm.get("bad_ending"))
		cfg.set_value("campaign", "ending_id", cm.get("ending_id"))
		cfg.set_value("campaign", "dead_residents", cm.get("dead_residents"))
	# Stan dzienny sklepów (anti-farming: półka nie odrasta po wczytaniu).
	cfg.set_value("shop", "visited_shop_today", SHOP_SCRIPT.visited_shop_today)
	cfg.set_value("shop", "visited_day", SHOP_SCRIPT.visited_day)
	cfg.set_value("shop", "claimed_items", SHOP_SCRIPT.claimed_items.duplicate())
	var err := cfg.save(PATH)
	if err == OK:
		game_saved.emit()
		_notify(_msg("Zapisano grę.", "Game saved."))
		return true
	return false


func load_game() -> bool:
	if not has_save():
		save_missing.emit()
		return false
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return false
	_apply_state(cfg)
	game_loaded.emit()
	_notify(_msg("Wczytano zapis.", "Save loaded."))
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(PATH)


## Zwraca krótki opis zapisu do ekranu wznowienia (recap).
func save_summary() -> String:
	if not has_save():
		return _msg("Brak zapisu.", "No save found.")
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return _msg("Zapis uszkodzony.", "Save is corrupted.")
	var scene := str(cfg.get_value("meta", "scene", "?"))
	var tasks: Dictionary = cfg.get_value("tasks", "progress", {})
	var active := 0
	var done := 0
	for k in tasks.keys():
		var e: Dictionary = tasks[k]
		active += int(e.get("active", 0))
		done += int(e.get("completed", 0))
	var day := int(cfg.get_value("campaign", "day", 1))
	if _is_en():
		return "Day %d · active quests: %d · done: %d\n%s" % [day, active, done, scene.get_file()]
	return "Dzień %d · aktywne zadania: %d · ukończone: %d\n%s" % [day, active, done, scene.get_file()]


func _apply_state(cfg: ConfigFile) -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and cfg.has_section("tasks"):
		tm.set("_progress", cfg.get_value("tasks", "progress", {}))
		if tm.has_method("_sync_flags"):
			tm.call("_sync_flags")
		if tm.has_method("sync_item_objectives"):
			tm.call("sync_item_objectives", false)
		tm.emit_signal("tasks_changed")
	var im := get_node_or_null("/root/InventoryManager")
	if im != null and cfg.has_section("inventory"):
		im.set("items", cfg.get_value("inventory", "items", {}))
		for id in (im.get("items") as Dictionary).keys():
			if im.has_method("_sync_flags"):
				im.call("_sync_flags", str(id))
		im.emit_signal("inventory_changed", "", 0)
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		if cfg.has_section("dialog"):
			dm.set("flags", cfg.get_value("dialog", "flags", {}))
			dm.set("history", cfg.get_value("dialog", "history", []))
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cfg.has_section("campaign"):
		cm.set("day", int(cfg.get_value("campaign", "day", 1)))
		cm.set("phase", str(cfg.get_value("campaign", "phase", "morning")))
		cm.set("hours_left", float(cfg.get_value("campaign", "hours_left", 72.0)))
		cm.set("panic", float(cfg.get_value("campaign", "panic", 0.0)))
		cm.set("trust", float(cfg.get_value("campaign", "trust", 0.0)))
		cm.set("infection_risk", float(cfg.get_value("campaign", "infection_risk", 0.0)))
		cm.set("_finished", bool(cfg.get_value("campaign", "finished", false)))
		cm.set("bad_ending", bool(cfg.get_value("campaign", "bad_ending", false)))
		cm.set("ending_id", str(cfg.get_value("campaign", "ending_id", "")))
		# dead_residents jest typowaną tablicą - uzupełniamy w miejscu.
		var dead_list: Array = cm.get("dead_residents")
		dead_list.clear()
		var saved_dead: Variant = cfg.get_value("campaign", "dead_residents", [])
		if typeof(saved_dead) == TYPE_ARRAY:
			for npc in saved_dead:
				dead_list.append(str(npc))
		if cm.has_method("_sync_flags"):
			cm.call("_sync_flags")
	if cfg.has_section("shop"):
		SHOP_SCRIPT.visited_shop_today = str(cfg.get_value("shop", "visited_shop_today", ""))
		SHOP_SCRIPT.visited_day = int(cfg.get_value("shop", "visited_day", -1))
		SHOP_SCRIPT.claimed_items.clear()
		var saved_claims: Variant = cfg.get_value("shop", "claimed_items", {})
		if typeof(saved_claims) == TYPE_DICTIONARY:
			for key in (saved_claims as Dictionary).keys():
				SHOP_SCRIPT.claimed_items[str(key)] = int((saved_claims as Dictionary)[key])
	var scene := str(cfg.get_value("meta", "scene", ""))
	if scene != "" and ResourceLoader.exists(scene):
		var cur := get_tree().current_scene.scene_file_path if get_tree().current_scene != null else ""
		if cur != scene:
			get_tree().call_deferred("change_scene_to_file", scene)


func _notify(_text: String) -> void:
	pass


func _msg(pl: String, en: String) -> String:
	return en if _is_en() else pl


func _is_en() -> bool:
	var sm := get_node_or_null("/root/SettingsManager")
	return sm != null and str(sm.get("language")) == "en"

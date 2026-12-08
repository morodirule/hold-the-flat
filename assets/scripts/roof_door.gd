extends Interactable

@export var required_day: int = 3
@export var unlock_flag: String = "evacuation_started"

func _display_prompt() -> String:
	if not _is_unlocked():
		return _locked_text()
	return super._display_prompt()

func _block_reason() -> String:
	if not _is_unlocked():
		return _locked_text()
	return super._block_reason()

func _is_unlocked() -> bool:
	if required_day <= 0:
		return true
	var dm := get_node_or_null("/root/DialogManager")
	var flags: Dictionary = {}
	if dm != null:
		flags = dm.get("flags")
		if bool(flags.get("ending_1_reached", false)):
			return true
		if bool(flags.get("backpack_packed", false)):
			return true
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or int(cm.get("day")) < required_day:
		return false
	if int(cm.get("day")) >= 3:
		if not bool(flags.get("d3_residents_notified", false)):
			return false
		if not bool(flags.get("backpack_packed", false)):
			return false
	return true

func _locked_text() -> String:
	var cm := get_node_or_null("/root/CampaignManager")
	var dm := get_node_or_null("/root/DialogManager")
	if cm != null and dm != null and int(cm.get("day")) >= required_day:
		var flags: Dictionary = dm.get("flags")
		if not bool(flags.get("d3_residents_notified", false)):
			return Localization.t("Zanim wejdę na dach, muszę powiadomić wszystkich o gotowej ewakuacji.")
		if not bool(flags.get("backpack_packed", false)):
			return Localization.t("Jeszcze sam muszę się spakować.")
	var text := locked_prompt.strip_edges()
	if text == "":
		text = Localization.t("Dach jest zamknięty do czasu ewakuacji.")
	return text

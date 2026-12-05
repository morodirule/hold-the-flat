extends Interactable
## Drzwi z klatki schodowej na dach (ENDING 1).
##
## Dach jest dostępny dopiero w dniu ewakuacji. Zamiast ukrywać drzwi,
## pokazujemy zablokowany prompt, żeby gracz wiedział, że wejście istnieje.
## Odblokowanie: Dzień 3 kampanii ALBO flaga `evacuation_started`
## (np. ustawiona przez skrypt finałowy / przyszły harmonogram Dnia 3).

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
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		if bool(flags.get(unlock_flag, false)):
			return true
		if bool(flags.get("ending_1_reached", false)):
			return true
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and int(cm.get("day")) >= required_day:
		return true
	return false


func _locked_text() -> String:
	var text := locked_prompt.strip_edges()
	if text == "":
		text = "Dach jest zamknięty do czasu ewakuacji."
	return text

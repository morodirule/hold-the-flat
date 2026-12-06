extends Interactable
## Drzwi z klatki schodowej na dach (ENDING 1).
##
## Dach jest dostępny dopiero w dniu ewakuacji. Zamiast ukrywać drzwi,
## pokazujemy zablokowany prompt, żeby gracz wiedział, że wejście istnieje.
## Odblokowanie w Dniu 3 wymaga powiadomienia wszystkich żyjących mieszkańców
## (`d3_residents_notified`) ORAZ spakowanego plecaka (`backpack_packed`).
## Przed tymi krokami drzwi pokazują unikatowe prompty:
##   „Zanim wejdę na dach, muszę powiadomić wszystkich o gotowej ewakuacji.”
##   „Jeszcze sam muszę się spakować.”
##
## `ending_1_reached` (powrót z finału) nadal odblokowuje wejście. Flaga
## `evacuation_started` NIE jest już obejściem — ustawiał ją start Dnia 3
## i dach był otwarty zanim gracz powiadomił mieszkańców i spakował plecak.

@export var required_day: int = 3
## Zachowane dla zgodności scen (nie wpływa już na odblokowanie).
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
		# Powrót po finale — dach musi pozostać dostępny.
		if bool(flags.get("ending_1_reached", false)):
			return true
		# Spakowany plecak to dowód kompletnego przygotowania ewakuacji.
		# (Wymaga Dnia 3 + powiadomień + ekspedycji, więc jest bezpiecznym kluczem.)
		if bool(flags.get("backpack_packed", false)):
			return true
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or int(cm.get("day")) < required_day:
		return false
	# Dzień 3: dach dopiero po powiadomieniu wszystkich żyjących mieszkańców
	# i spakowaniu plecaka.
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
			return "Zanim wejdę na dach, muszę powiadomić wszystkich o gotowej ewakuacji."
		if not bool(flags.get("backpack_packed", false)):
			return "Jeszcze sam muszę się spakować."
	var text := locked_prompt.strip_edges()
	if text == "":
		text = "Dach jest zamknięty do czasu ewakuacji."
	return text

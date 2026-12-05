extends Node
## Autoload: CampaignManager
## Stan kampanii "Pandemia" trzymany TYLKO w pamięci (bez zapisu między sesjami).
##
## Kampania trwa 3 dni (72 godziny). Dzień 1 to wprowadzenie i obchód bloku.
## Restart gry = Dzień 1, godziny 72, puste zadania i ekwipunek.
##
## Sygnały dialogowe obsługiwane przez CampaignManager:
##   SetFlag:<nazwa>:<wartość>   — ustawia flagę DialogManagera,
##   AddHours:<liczba>           — odejmuje godziny od licznika kampanii,
##   ChangePanic:<liczba>        — zmienia poziom paniki (np. -5 / 5),
##   ChangeTrust:<liczba>        — zmienia poziom zaufania (np. 5 / -5),
##   RCBAlert:<tekst>            — emituje alert RCB,
##   EndDay                      — kończy bieżący dzień.

signal day_started(day: int)
signal day_finished(day: int)
signal campaign_finished
signal phase_changed(phase: String)
signal hours_changed(hours_left: int)
signal rcb_alert(text: String)
signal campaign_reset
signal resident_died(npc_id: String)

const TOTAL_DAYS := 3
const START_HOURS := 72.0
const HOURS_PER_DAY := 24.0
const PHASES := ["morning", "reception", "expedition", "evening", "night"]

var day: int = 1
var phase: String = "morning"
var hours_left: float = START_HOURS
## 0–100; rosną przy łamaniu zasad i panice mieszkańców.
var panic: float = 0.0
## 0–100; rośnie za dobrze wykonane zadania i pomoc mieszkańcom.
var trust: float = 0.0
## 0–100; rośnie przy wychodzeniu, kontakcie z chorymi i braku masek.
var infection_risk: float = 0.0
var rcb_message: String = ""
## Ustawiane przy śmierci kogokolwiek w budynku; domyślnie false.
## Prawdziwe = zakończenie gry będzie złym zakończeniem.
var bad_ending: bool = false
## Id osiągniętego zakończenia ("ending_1" itd.); puste do finału.
var ending_id: String = ""
## Id mieszkańców, którzy zmarli (nie odbierają drzwi i nie dają tasków).
var dead_residents: Array[String] = []

var _finished: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_dialog_signals()
	_connect_task_signals()
	_sync_flags()


# ------------------------------------------------------------------ publiczne

func advance_hours(hours: float) -> void:
	if hours <= 0.0 or _finished:
		return
	hours_left = maxf(0.0, hours_left - hours)
	hours_changed.emit(int(ceil(hours_left)))
	_sync_flags()


## Ile godzin mineło od początku bieżącego dnia.
func day_elapsed() -> float:
	return clampf(HOURS_PER_DAY - day_hours_left(), 0.0, HOURS_PER_DAY)


## Ile godzin zostało do końca bieżącego dnia (0–24).
func day_hours_left() -> float:
	return clampf(hours_left - float(TOTAL_DAYS - day) * HOURS_PER_DAY, 0.0, HOURS_PER_DAY)


## Czy starczy czasu dnia na rzecz o podanym koszcie.
func can_spend_hours(hours: float) -> bool:
	return hours <= 0.0 or day_hours_left() + 0.001 >= hours


## Czy zostało dość czasu na choćby jedno aktywne zadanie
## (brak zadań też oznacza "nie ma na co czekać").
func has_time_for_any_task() -> bool:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null or not tm.has_method("get_tasks") or not tm.has_method("get_task_hours"):
		return true
	var tasks: Array = tm.call("get_tasks")
	for task in tasks:
		if can_spend_hours(float(tm.call("get_task_hours", str(task.get("id", ""))))):
			return true
	return false


func set_phase(new_phase: String) -> void:
	if not PHASES.has(new_phase):
		push_warning("[CampaignManager] Nieznana faza dnia: '%s'." % new_phase)
		return
	if phase == new_phase:
		return
	phase = new_phase
	phase_changed.emit(phase)
	_sync_flags()


func set_day(new_day: int) -> void:
	day = clampi(new_day, 1, TOTAL_DAYS)
	_sync_flags()


func end_day() -> void:
	if _finished:
		return

	# Przebieg zadań: p3 przepada, p2 po jednym dniu, p1 zostaje.
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_method("sweep_day_end"):
		tm.call("sweep_day_end")

	# Spanie kończy dzień: reszta godzin dnia przepala się (ewakuacja bliżej).
	var leftover := day_hours_left()
	if leftover > 0.0:
		advance_hours(leftover)

	var finished_day := day
	day_finished.emit(finished_day)

	if day >= TOTAL_DAYS:
		_finished = true
		_sync_flags()
		campaign_finished.emit()
		return

	day += 1
	phase = "morning"
	_clear_day_flags()
	_sync_flags()
	_apply_day_story_hooks()
	day_started.emit(day)
	phase_changed.emit(phase)
	hours_changed.emit(int(ceil(hours_left)))
	_show_day_card(day)


func _apply_day_story_hooks() -> void:
	# Dzień 2: Marek potrzebuje insuliny, jeśli nie dostał zapasu w dniu 1.
	if day == 2:
		_apply_day2_story_hooks()
	elif day == 3:
		_apply_day3_story_hooks()


func _apply_day2_story_hooks() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	var flags: Dictionary = dm.get("flags") if dm != null else {}
	var tm := get_node_or_null("/root/TaskManager")

	# Dzień 2: pierwszy task po przebudzeniu — sprawdź lodówkę (pusta).
	if tm != null and tm.has_method("is_granted") and tm.has_method("grant_task"):
		if not bool(tm.call("is_granted", "d2_lodowka")):
			tm.call("grant_task", "d2_lodowka")

	# Dzień 2: Marek potrzebuje insuliny, jeśli nie dostał zapasu w dniu 1.
	if bool(flags.get("marek_insulin_delivered", false)):
		return
	var karolina_done := bool(flags.get("task_completed_d1_karolina", false)) or bool(flags.get("task_completed_d1_karolina_insulina", false))
	if not karolina_done:
		return
	if tm != null and tm.has_method("is_granted") and tm.has_method("grant_task"):
		if not bool(tm.call("is_granted", "d2_marek_insulina")):
			tm.call("grant_task", "d2_marek_insulina")


## Dzień 3: opcjonalna rozmowa z Kasjuszem pod drzwiami 116.
func _apply_day3_story_hooks() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null or not tm.has_method("grant_task"):
		return
	if tm.has_method("is_granted") and bool(tm.call("is_granted", "d3_kasjusz")):
		return
	tm.call("grant_task", "d3_kasjusz")


func _clear_day_flags() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	flags.erase("left_flat_today")
	flags.erase("expedition_left_today")


func _show_day_card(day_number: int) -> void:
	# Karta dnia pojawia się dopiero od drugiego dnia (po pierwszym śnie).
	if day_number < 2:
		return
	if not is_inside_tree():
		return
	const DAY_CARD_SCENE := preload("res://assets/scenes/menus/day_card.tscn")
	var card := DAY_CARD_SCENE.instantiate()
	if card.has_method("setup"):
		card.call("setup", day_number)
	get_tree().root.add_child(card)


func change_panic(delta: float) -> void:
	panic = clampf(panic + delta, 0.0, 100.0)
	_sync_flags()


func change_trust(delta: float) -> void:
	trust = clampf(trust + delta, 0.0, 100.0)
	_sync_flags()


func change_infection_risk(delta: float) -> void:
	infection_risk = clampf(infection_risk + delta, 0.0, 100.0)
	_sync_flags()


func trigger_rcb_alert(text: String) -> void:
	rcb_message = text
	rcb_alert.emit(text)
	_sync_flags()


func is_finished() -> bool:
	return _finished


## Zamyka kampanię konkretnym zakończeniem (używane przez finał na dachu).
## Nie zmienia dnia godzin ani zadań — to robi end_day(); tutaj tylko stan.
func finish_campaign(ending: String) -> void:
	var clean := ending.strip_edges()
	if clean == "":
		clean = "ending_1"
	ending_id = clean
	_finished = true
	_sync_flags()
	campaign_finished.emit()


## Śmierć mieszkańca: zły ending, +20 paniki, −15 zaufania, +40 ryzyka infekcji.
func kill_resident(npc_id: String) -> void:
	var id := npc_id.strip_edges()
	if id == "" or dead_residents.has(id):
		return
	dead_residents.append(id)
	bad_ending = true
	change_panic(20.0)
	change_trust(-15.0)
	change_infection_risk(40.0)
	_sync_flags()
	resident_died.emit(id)


func is_resident_dead(npc_id: String) -> bool:
	return dead_residents.has(npc_id.strip_edges())


func reset_campaign() -> void:
	day = 1
	phase = "morning"
	hours_left = START_HOURS
	panic = 0.0
	trust = 0.0
	infection_risk = 0.0
	rcb_message = ""
	bad_ending = false
	ending_id = ""
	dead_residents.clear()
	_finished = false
	_sync_flags()
	campaign_reset.emit()
	day_started.emit(day)
	phase_changed.emit(phase)
	hours_changed.emit(int(ceil(hours_left)))
	_show_day_card(day)


# ------------------------------------------------------------------ dialogi

func _connect_dialog_signals() -> void:
	if not is_inside_tree():
		return
	var manager := get_node_or_null("/root/DialogManager")
	if manager == null:
		return
	if not manager.signal_requested.is_connected(_on_dialog_signal):
		manager.signal_requested.connect(_on_dialog_signal)


func _on_dialog_signal(signal_name: String, _dialog_id: String, _line_id: String) -> void:
	var raw := signal_name.strip_edges()
	var parts := raw.split(":", false)
	if parts.is_empty():
		return

	var base := parts[0].strip_edges()
	if base == "SetFlag" and parts.size() >= 3:
		var flag_name := parts[1].strip_edges()
		if flag_name == "":
			return
		_set_flag(flag_name, _parse_value(parts[2].strip_edges()))
	elif base == "AddHours" and parts.size() >= 2:
		var value_text := parts[1].strip_edges()
		if value_text.is_valid_float():
			advance_hours(float(value_text))
	elif base == "RCBAlert" and parts.size() >= 2:
		var separator := raw.find(":")
		trigger_rcb_alert(raw.substr(separator + 1).strip_edges())
	elif base == "ChangePanic" and parts.size() >= 2:
		var panic_text := parts[1].strip_edges()
		if panic_text.is_valid_float():
			change_panic(float(panic_text))
	elif base == "ChangeTrust" and parts.size() >= 2:
		var trust_text := parts[1].strip_edges()
		if trust_text.is_valid_float():
			change_trust(float(trust_text))
	elif base == "EndDay":
		end_day()


func _connect_task_signals() -> void:
	if not is_inside_tree():
		return
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return
	if tm.has_signal("task_completed") and not tm.is_connected("task_completed", _on_task_completed):
		tm.connect("task_completed", _on_task_completed)
	if tm.has_signal("task_failed") and not tm.is_connected("task_failed", _on_task_failed):
		tm.connect("task_failed", _on_task_failed)


## Każde ukończone zadanie zajmuje czas dnia.
func _on_task_completed(task_id: String) -> void:
	var tm := get_node_or_null("/root/TaskManager")
	var hours := 0.0
	if tm != null and tm.has_method("get_task_hours"):
		hours = float(tm.call("get_task_hours", task_id))
	advance_hours(hours)
	_apply_task_completion_reward(task_id)


## P1: brak terminu, ale ukończenie daje mały bonus (więcej zaufania, mniej paniki).
func _apply_task_completion_reward(task_id: String) -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null or not tm.has_method("get_task_definition"):
		return
	var definition: Dictionary = tm.call("get_task_definition", task_id)
	var priority := int(definition.get("priority", 2))
	if priority == 1:
		change_trust(5.0)
		change_panic(-5.0)


## Nieudane zadanie: konsekwencje oparte na priorytecie.
## P3 (krytyczne): śmierć przypisanego NPC + duże kary (panic/trust/infection).
## P2: duże kary statów, bez śmierci.
## P1: bez terminu (nie powinno odpadać przez sweep).
func _on_task_failed(task_id: String) -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return
	var definition: Dictionary = tm.call("get_task_definition", task_id)
	var priority := int(definition.get("priority", 2))
	match priority:
		3:
			# Krytyczne: śmierć NPC (przestaje odpowiadać na pukanie) + duże kary.
			var npc_id := str(definition.get("npc", ""))
			if npc_id != "":
				kill_resident(npc_id) # kill_resident: panic+20, trust-15, infection+40, bad_ending
			else:
				change_trust(-20.0)
				change_panic(25.0)
				change_infection_risk(25.0)
		2:
			# Poważne kary, ale bez śmierci.
			change_trust(-15.0)
			change_panic(15.0)
			change_infection_risk(10.0)
		_:
			# P1 nie ma terminu — awaryjnie bez dużych kar.
			pass


func _set_flag(flag_name: String, value: Variant) -> void:
	if not is_inside_tree():
		return
	var manager := get_node_or_null("/root/DialogManager")
	if manager == null:
		return
	var flags: Dictionary = manager.get("flags")
	flags[flag_name] = value


func _parse_value(text: String) -> Variant:
	var lowered := text.to_lower()
	if lowered == "true":
		return true
	if lowered == "false":
		return false
	if text.is_valid_int():
		return int(text)
	if text.is_valid_float():
		return float(text)
	return text


# ------------------------------------------------------------------ flagi

func _sync_flags() -> void:
	if not is_inside_tree():
		return
	var manager := get_node_or_null("/root/DialogManager")
	if manager == null:
		return
	var flags: Dictionary = manager.get("flags")
	flags["campaign_day"] = day
	flags["campaign_phase"] = phase
	flags["campaign_hours_left"] = int(ceil(hours_left))
	flags["day_is_late"] = day_elapsed() >= 14.0
	flags["campaign_panic"] = panic
	flags["campaign_trust"] = trust
	flags["campaign_infection"] = infection_risk
	flags["campaign_finished"] = _finished
	flags["campaign_ending"] = ending_id
	flags["campaign_rcb"] = rcb_message
	flags["campaign_bad_ending"] = bad_ending
	for npc_id in dead_residents:
		flags["dead_" + str(npc_id)] = true

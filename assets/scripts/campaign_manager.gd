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

## Dzień 3: mieszkańcy, których trzeba powiadomić o ewakuacji, zanim
## plecak w mieszkaniu stanie się dostępny. 118 to Karolina + Marek.
## 116 (Kasjusz) jest opcjonalny — obsługuje go jego własny dialog.
const DAY3_NOTIFY_TASK := "d3_powiadom"
const DAY3_NOTIFIED_FLAG := "d3_residents_notified"
const DAY3_PACKING_FLAG := "d3_packing_ready"
const DAY3_NOTIFY_HOUSEHOLDS := {
	"113": {"objective": "r113", "residents": ["mateusz"]},
	"114": {"objective": "r114", "residents": ["antonina"]},
	"115": {"objective": "r115", "residents": ["julia"]},
	"118": {"objective": "r118", "residents": ["karolina", "marek"]},
}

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
	# Nowy dzień zaczyna się o 07:30 (pełny budżet dnia), niezależnie od
	# ewentualnego nadmiaru milestone'ów z poprzedniego dnia.
	hours_left = float(TOTAL_DAYS - day + 1) * HOURS_PER_DAY
	_clear_day_flags()
	_sync_flags()
	_apply_day_story_hooks()
	day_started.emit(day)
	phase_changed.emit(phase)
	hours_changed.emit(int(ceil(hours_left)))
	_show_day_card(day)


func register_expedition_milestone() -> void:
	# Ten sam koszt ekspedycji dla wszystkich sklepów, raz na dzień.
	if not is_inside_tree():
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	var key := "expedition_time_day_%d" % day
	if bool(flags.get(key, false)):
		return
	flags[key] = true
	# Stały koszt ekspedycji (taki sam dla wszystkich sklepów).
	advance_hours(4.0)
	# Dzień 3: powrót z ekspedycji odblokowuje pakowanie plecaka
	# (o ile wszyscy mieszkańcy są już powiadomieni).
	_refresh_day3_packing_ready()


func _apply_flag_milestone(flag_name: String, value: Variant) -> void:
	if not bool(value):
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	var once_key := "milestone_hours_" + str(flag_name)
	if bool(flags.get(once_key, false)):
		return
	var hours := 0.0
	match str(flag_name):
		"kasjusz_water_incident":
			hours = 2.0
		"kasjusz_day1_talked":
			hours = 1.0
		"expedition_report_shown":
			hours = 2.0
		_:
			hours = 0.0
	if hours <= 0.0:
		return
	flags[once_key] = true
	advance_hours(hours)


func _apply_day_story_hooks() -> void:
	# Dzień 2: Marek potrzebuje insuliny, jeśli nie dostał zapasu w dniu 1.
	if day == 2:
		_apply_day2_story_hooks()
	elif day == 3:
		_apply_day3_story_hooks()


func _apply_day2_story_hooks() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	var flags: Dictionary = dm.get("flags") if dm != null else {}
	# Mały milestone poranka D2 (czas mija po pobudce/ogarnięciu się).
	if dm != null and not bool(flags.get("milestone_day2_morning", false)):
		flags["milestone_day2_morning"] = true
		advance_hours(2.0)
		flags = dm.get("flags")
	if dm != null:
		dm.get("flags")["fridge_day2_active"] = true
	var tm := get_node_or_null("/root/TaskManager")

	# Dzień 2: pierwszy task po przebudzeniu — sprawdź lodówkę (pusta).
	# Zadanie lodówki pojawia się chwilę po pobudce (nie natychmiast).
	_schedule_d2_fridge_task()
	if tm != null and tm.has_method("is_granted") and tm.has_method("grant_task"):
		# Główny łańcuch D2: pobudka -> zasilanie -> wyprawa -> dostawa.
		if not bool(tm.call("is_granted", "d2_pobudka")):
			tm.call("grant_task", "d2_pobudka")
	# Alert RCB Dzień 2 (ewakuacja jutro) — flaga + SMS do telefonu.
	_send_day2_rcb_alert()
	# Blackout: brak paliwa zalanego wcześniej = ciemność + kara zaufania, bez game over.
	if dm != null:
		var flags2: Dictionary = dm.get("flags")
		if not bool(flags2.get("fuel_poured", false)) and not bool(flags2.get("blackout", false)) and not bool(flags2.get("power_restored", false)):
			flags2["blackout"] = true
			change_trust(-10.0)

	# Dzień 2: Marek potrzebuje insuliny, jeśli nie dostał zapasu w dniu 1.
	if bool(flags.get("marek_insulin_delivered", false)):
		return
	var karolina_done := bool(flags.get("task_completed_d1_karolina", false)) or bool(flags.get("task_completed_d1_karolina_insulina", false))
	if not karolina_done:
		return
	if tm != null and tm.has_method("is_granted") and tm.has_method("grant_task"):
		if not bool(tm.call("is_granted", "d2_marek_insulina")):
			tm.call("grant_task", "d2_marek_insulina")


## Dzień 3: poranny SMS Mateusza + taski finałowe.
func _schedule_d2_fridge_task() -> void:
	_grant_d2_fridge_task_delayed()


func _grant_d2_fridge_task_delayed() -> void:
	if not is_inside_tree():
		return
	# Poczekaj aż karta dnia zniknie (prawdziwa "pobudka"), potem daj ~2 s.
	while is_inside_tree() and not get_tree().get_nodes_in_group("day_card_overlay").is_empty():
		await get_tree().create_timer(0.2).timeout
	if not is_inside_tree() or _finished or day != 2:
		return
	await get_tree().create_timer(2.0).timeout
	if not is_inside_tree() or _finished or day != 2:
		return
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null or not tm.has_method("is_granted") or not tm.has_method("grant_task"):
		return
	if bool(tm.call("is_granted", "d2_lodowka")):
		return
	tm.call("grant_task", "d2_lodowka")


func _apply_day3_story_hooks() -> void:
	_notify_evacuation_ready()
	_send_day3_mateusz_sms()
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		flags["day3_started"] = true
		flags["fridge_day2_active"] = false
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_method("grant_task") and tm.has_method("is_granted"):
		if not bool(tm.call("is_granted", "d3_rano")):
			tm.call("grant_task", "d3_rano")
		if not bool(tm.call("is_granted", DAY3_NOTIFY_TASK)):
			tm.call("grant_task", DAY3_NOTIFY_TASK)
		if not bool(tm.call("is_granted", "d3_plecak")):
			tm.call("grant_task", "d3_plecak")
		if not bool(tm.call("is_granted", "d3_kasjusz")):
			tm.call("grant_task", "d3_kasjusz")
	# Uzupełnij stan powiadomień (np. mieszkańcy, którzy zginęli wcześniej)
	# i sprawdź, czy można już odblokować pakowanie plecaka.
	_refresh_day3_notifications()


## Dzień 3: sprawdza, kto został powiadomiony o ewakuacji. Zadanie
## `d3_powiadom` dostaje cele za każdy żywy lokal; mieszkańcy, którzy zginęli,
## są pomijani (nie da się do nich zapukać), żeby nie zablokować finału.
func _refresh_day3_notifications() -> void:
	if not is_inside_tree() or day != 3:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	var tm := get_node_or_null("/root/TaskManager")
	# Dla zapisów zrobionych przed wprowadzeniem kroku powiadomień: dociągnij
	# brakujące zadanie, żeby gracz widział postęp w dzienniku.
	if tm != null and tm.has_method("grant_task") and tm.has_method("is_granted"):
		if not bool(tm.call("is_granted", DAY3_NOTIFY_TASK)):
			tm.call("grant_task", DAY3_NOTIFY_TASK)
	var all_done := true
	for apt in DAY3_NOTIFY_HOUSEHOLDS.keys():
		var info: Dictionary = DAY3_NOTIFY_HOUSEHOLDS[apt]
		var notified := bool(flags.get("notified_" + str(apt), false))
		var dead := _is_household_dead(info.get("residents", []))
		if notified or dead:
			# Raport celu także wtedy, gdy flaga przyszła przed TaskObjective.
			if tm != null and tm.has_method("report_objective"):
				tm.call("report_objective", DAY3_NOTIFY_TASK, str(info.get("objective", "")), 1)
		else:
			all_done = false

	# Kasjusz (116) jest opcjonalny: powiadomienie daje trzecią gwiazdkę,
	# ale nie blokuje plecaka.
	if bool(flags.get("notified_116", false)) and tm != null and tm.has_method("report_objective"):
		tm.call("report_objective", DAY3_NOTIFY_TASK, "r116", 1)

	flags[DAY3_NOTIFIED_FLAG] = all_done
	if all_done and tm != null:
		if tm.has_method("is_granted") and bool(tm.call("is_granted", DAY3_NOTIFY_TASK)):
			if tm.has_method("is_task_ready_to_complete") and bool(tm.call("is_task_ready_to_complete", DAY3_NOTIFY_TASK)):
				tm.call("complete_task", DAY3_NOTIFY_TASK)
		if not bool(flags.get("d3_notified_notice", false)):
			flags["d3_notified_notice"] = true
			var tn := get_node_or_null("/root/TaskNotification")
			if tn != null and tn.has_method("show_notice"):
				tn.call("show_notice", "EWAKUACJA", "Wszyscy powiadomieni", "Wróć do mieszkania i spakuj plecak.")
	_refresh_day3_packing_ready()


## Czy w danym mieszkaniu ktoś zginął? Drzwi są wtedy martwe (DialogTrigger
## z dead_npc_id), więc nie da się powiadomić domowników.
func _is_household_dead(residents: Array) -> bool:
	for npc in residents:
		if is_resident_dead(str(npc)):
			return true
	return false


## Plecak + rzeczy do spakowania pojawiają się dopiero po powiadomieniu
## wszystkich mieszkańców i powrocie z ekspedycji Dnia 3.
func _refresh_day3_packing_ready() -> void:
	if not is_inside_tree() or day != 3:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	var ready: bool = bool(flags.get(DAY3_NOTIFIED_FLAG, false)) \
		and bool(flags.get("expedition_time_day_3", false)) \
		and not bool(flags.get("backpack_packed", false))
	if bool(flags.get(DAY3_PACKING_FLAG, false)) == ready:
		return
	flags[DAY3_PACKING_FLAG] = ready
	if ready and not bool(flags.get("d3_packing_ready_notice", false)):
		flags["d3_packing_ready_notice"] = true
		var tn := get_node_or_null("/root/TaskNotification")
		if tn != null and tn.has_method("show_notice"):
			tn.call("show_notice", "EWAKUACJA", "Plecak dostępny", "Wróć do mieszkania i spakuj rzeczy w 30 sekund.")


func _notify_evacuation_ready() -> void:
	# Pilne powiadomienie + SMS: eskortę/ewakuację można już przeprowadzić.
	if not is_inside_tree():
		return
	var dm := get_node_or_null("/root/DialogManager")
	var flags: Dictionary = dm.get("flags") if dm != null else {}
	if bool(flags.get("evacuation_notice_sent", false)):
		return
	if dm != null:
		flags["evacuation_notice_sent"] = true
		flags["evacuation_started"] = true

	var tn := get_node_or_null("/root/TaskNotification")
	if tn != null and tn.has_method("show_notice"):
		tn.call("show_notice", "PILNE OSTRZEŻENIE", "Można udać się po eskortę", "Punkt ewakuacyjny jest gotowy. Udaj się na dach po eskortę.")

	_send_evacuation_sms()


func _send_evacuation_sms() -> void:
	# Dodaj SMS do telefonu (jeśli UI telefonu istnieje w scenie).
	var phone := _find_phone_screen()
	if phone == null:
		return
	var msg := {
		"sender": "RCB",
		"time": "07:00",
		"text": "PILNE: Punkt ewakuacyjny aktywny. Możecie udać się na dach po eskortę. Nie zwlekajcie.",
		"outgoing": false
	}
	if phone.has_method("open_chat"):
		phone.call("open_chat", "RCB")
	if phone.has_method("add_message"):
		phone.call("add_message", msg, false)


const DAY2_RCB_TEXT := "UWAGA! W nawiązaniu do ostatniej wiadomości. Ewakuacja odbędzie się jutro pod koniec dnia. Pozostań w swoim miejscu zamieszkania i nie opuszczaj go (może to skutkować zakażeniem) Ogranicz kontakt z innymi osobami Przygotuj pozostałe zapasy wody, żywności i niezbędnych leków. Dodatkowe informacje zostaną przekazane w kolejnych komunikatach."


## Alert RCB Dnia 2 (7:30): flaga + SMS do telefonu, raz na run.
func _send_day2_rcb_alert() -> void:
	if not is_inside_tree():
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		if bool(flags.get("day2_rcb_sent", false)):
			return
		flags["day2_rcb_sent"] = true
	trigger_rcb_alert(DAY2_RCB_TEXT)
	var phone := _find_phone_screen()
	if phone == null:
		return
	var msg := {
		"sender": "RCB",
		"time": "07:30",
		"text": DAY2_RCB_TEXT,
		"outgoing": false
	}
	if phone.has_method("open_chat"):
		phone.call("open_chat", "RCB")
	if phone.has_method("add_message"):
		phone.call("add_message", msg, false)


## Poranny SMS Mateusza w Dniu 3 (plan ewakuacji).
func _send_day3_mateusz_sms() -> void:
	if not is_inside_tree():
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		if bool(flags.get("day3_mateusz_sms_sent", false)):
			return
		flags["day3_mateusz_sms_sent"] = true
	var phone := _find_phone_screen()
	if phone == null:
		return
	var msgs := [
		{"sender": "MATEUSZ", "time": "07:12", "text": "Jak tam? Dziś ewakuacja, pamiętasz?", "outgoing": false},
		{"sender": "TY", "time": "07:13", "text": "Tak. Pomóż zebrać ludzi na dach. Ja wezmę prowiant z piwnicy i wyjdę na końcu.", "outgoing": true},
		{"sender": "MATEUSZ", "time": "07:14", "text": "Nie ma problemu, zajmę się tym.", "outgoing": false},
	]
	for msg in msgs:
		if phone.has_method("add_message"):
			phone.call("add_message", msg, false)


func _find_phone_screen() -> Node:
	# Szukamy ekranu telefonu w aktywnej scenie (PlayerUi/PhoneScreen).
	if not is_inside_tree():
		return null
	var root := get_tree().current_scene
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == null:
			continue
		if node.name == "PhoneScreen" and node.has_method("add_message"):
			return node
		for child in node.get_children():
			stack.append(child)
	return null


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
	# Dzień 3: śmierć domownika nie może zablokować powiadomień/plecaka.
	if day == 3:
		_refresh_day3_notifications()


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
		var parsed_value: Variant = _parse_value(parts[2].strip_edges())
		_set_flag(flag_name, parsed_value)
		_apply_flag_milestone(flag_name, parsed_value)
		if flag_name.begins_with("notified_"):
			_refresh_day3_notifications()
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
	elif base == "GameOver" and parts.size() >= 2:
		var ending := parts[1].strip_edges()
		if ending == "":
			ending = "ending_3"
		finish_campaign(ending)
	elif base == "KillResident" and parts.size() >= 2:
		var npc := parts[1].strip_edges()
		if npc != "":
			kill_resident(npc)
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


## Zadania nie przesuwają już czasu automatycznie (Opcja 1: milestone time).
## Czas dają tylko jawne milestone'y (AddHours / flagi / ekspedycja).
func _on_task_completed(task_id: String) -> void:
	_apply_task_completion_reward(task_id)
	_apply_task_milestone_hours(task_id)


## Małe milestone'y czasowe za kluczowe taski (bez automatycznego hours-per-task).
func _apply_task_milestone_hours(task_id: String) -> void:
	var hours := 0.0
	match str(task_id):
		# Dzień 1
		"d1_zapasy":
			hours = 1.0
		"d1_regulamin":
			hours = 1.0
		"d1_piwnica":
			hours = 2.0
		"d1_spis":
			hours = 1.0
		"d1_ekspedycja":
			hours = 1.0
		"d1_dostawa_antonina", "d1_dostawa_julia", "d1_dostawa_karolina":
			hours = 0.5
		# Dzień 2 (mniejsze milestone'y)
		"d2_lodowka":
			hours = 2.0
		"d2_marek_insulina":
			hours = 1.0
		"d2_pobudka":
			hours = 0.5
		"d2_zasilanie":
			hours = 1.5
		"d2_wyprawa":
			hours = 1.0
		"d2_dostawa":
			hours = 2.0
		"d2_antonina_baterie":
			hours = 1.0
		"d2_julia_woda":
			hours = 1.0
		# Dzień 3
		"d3_rano":
			hours = 0.5
		"d3_powiadom":
			hours = 1.0
		"d3_zapas":
			hours = 1.0
		"d3_plecak":
			hours = 1.0
		"d3_ewakuacja":
			hours = 1.0
		_:
			hours = 0.0
	if hours > 0.0:
		advance_hours(hours)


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
## Kasjusz jest main-story NPC: nigdy nie odpada i nie umiera.
func _on_task_failed(task_id: String) -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return
	var definition: Dictionary = tm.call("get_task_definition", task_id)
	var priority := int(definition.get("priority", 2))
	var npc_id := str(definition.get("npc", ""))
	var is_kasjusz := npc_id == "kasjusz" or str(task_id).begins_with("d1_kasjusz") or str(task_id).begins_with("d3_kasjusz")
	if is_kasjusz:
		# Kasjusz: story NPC — brak śmierci, brak odpadnięcia z fabuły.
		return
	match priority:
		3:
			# Krytyczne: śmierć NPC (przestaje odpowiadać na pukanie) + duże kary.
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
	var evening_ready := bool(flags.get("day_evening_ready", false)) or bool(flags.get("day%d_evening_ready" % day, false))
	var expedition_done := bool(flags.get("expedition_time_day_%d" % day, false))
	# Bezpiecznik: po ekspedycji (ten sam koszt dla wszystkich sklepów) + trochę postępu
	# dzień może się skończyć, żeby zły sklep/brak itemów nie robił soft-locka.
	var late_by_story := expedition_done and day_elapsed() >= 10.0
	flags["day_is_late"] = day_elapsed() >= 14.0 or evening_ready or late_by_story
	flags["campaign_panic"] = panic
	flags["campaign_trust"] = trust
	flags["campaign_infection"] = infection_risk
	flags["campaign_finished"] = _finished
	flags["campaign_ending"] = ending_id
	flags["campaign_rcb"] = rcb_message
	flags["campaign_bad_ending"] = bad_ending
	for npc_id in dead_residents:
		flags["dead_" + str(npc_id)] = true

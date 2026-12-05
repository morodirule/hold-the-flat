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
##   RCBAlert:<tekst>            — emituje alert RCB,
##   EndDay                      — kończy bieżący dzień.

signal day_started(day: int)
signal day_finished(day: int)
signal campaign_finished
signal phase_changed(phase: String)
signal hours_changed(hours_left: int)
signal rcb_alert(text: String)
signal campaign_reset

const TOTAL_DAYS := 3
const START_HOURS := 72.0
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

var _finished: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_dialog_signals()
	_sync_flags()


# ------------------------------------------------------------------ publiczne

func advance_hours(hours: float) -> void:
	if hours <= 0.0 or _finished:
		return
	hours_left = maxf(0.0, hours_left - hours)
	hours_changed.emit(int(ceil(hours_left)))
	_sync_flags()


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

	var finished_day := day
	day_finished.emit(finished_day)

	if day >= TOTAL_DAYS:
		_finished = true
		_sync_flags()
		campaign_finished.emit()
		return

	day += 1
	phase = "morning"
	_sync_flags()
	day_started.emit(day)
	phase_changed.emit(phase)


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


func reset_campaign() -> void:
	day = 1
	phase = "morning"
	hours_left = START_HOURS
	panic = 0.0
	trust = 0.0
	infection_risk = 0.0
	rcb_message = ""
	_finished = false
	_sync_flags()
	campaign_reset.emit()
	day_started.emit(day)
	phase_changed.emit(phase)
	hours_changed.emit(int(ceil(hours_left)))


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
	elif base == "EndDay":
		end_day()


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
	flags["campaign_panic"] = panic
	flags["campaign_trust"] = trust
	flags["campaign_infection"] = infection_risk
	flags["campaign_finished"] = _finished
	flags["campaign_rcb"] = rcb_message

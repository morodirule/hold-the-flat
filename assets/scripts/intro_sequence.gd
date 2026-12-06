extends Node
## Intro dnia 1 — rozgrywane na telefonie Adama.
##
## Przebieg:
##   1. scena budzi się z czerni, telefon sam wysuwa się z kieszeni,
##   2. w aplikacji SMS pojawia się ALERT RCB (alarm dźwiękowy),
##   3. kolejne wiadomości od Mateusza i odpowiedzi Adama — E przechodzi dalej,
##   4. telefon chowa się, a myśli Adama trafiają do zwykłego okna dialogowego,
##   5. przyznane zostają zadania dnia 1 i zapisuje się flaga intro.
##
## Intro gra tylko raz: flaga "intro_played" trafia do DialogManager.flags,
## a SaveManager zapisuje ją razem z resztą stanu (wczytanie zapisu pomija intro,
## powrót do mieszkania z klatki również — flaga żyje w autoloadzie).
##
## Dane (wiadomości, id zadań, flaga) leżą w
## res://assets/dialogs/intro_morning.json — ten sam plik czyta PhoneScreen,
## więc po intro wątek SMS zostaje na telefonie.

const DATA_PATH := "res://assets/dialogs/intro_morning.json"
const DEFAULT_FLAG := "intro_played"
const DEFAULT_TASKS := ["d1_regulamin", "d1_spis", "d1_piwnica", "d1_uzupelnij"]
const DEFAULT_THOUGHTS_DIALOG := "res://assets/dialogs/IntroThoughts.json"
const PROMPT_TEXT := "[E] Dalej"
const REPLY_DELAY := 3.0

var _data: Dictionary = {}
var _active: bool = false
var _advance_pressed: bool = false
var _player_ui: Node = null
var _phone_screen: Control = null


func _ready() -> void:
	# Intro ma przeżyć chwilowe pauzy (ESC) — timer i blokada gracza działają dalej.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Po pierwszej klatce: FadeIn i PlayerUi są już gotowe.
	call_deferred("_begin")


func _process(_delta: float) -> void:
	# PauseMenu.resume_game() odblokowuje gracza, gdy nie ma dialogu — w trakcie
	# intro przywracamy blokadę, żeby nie dało się chodzić w tle filmiku.
	if _active:
		_lock_player(true)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or get_tree().paused:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and bool(dm.get("is_active")):
		# Myśli Adama idą przez zwykłe okno dialogowe — nie zabieraj mu E.
		return
	if event.is_action_pressed("context") or event.is_action_pressed("ui_accept"):
		_advance_pressed = true
		get_viewport().set_input_as_handled()


func _begin() -> void:
	_data = _read_data()
	if _already_played():
		queue_free()
		return

	_active = true
	_lock_player(true)
	_player_ui = _find_player_ui()
	_phone_screen = _find_phone_screen()
	if _player_ui != null:
		_player_ui.set("intro_active", true)
	_prepare_phone()

	# FadeIn rozjaśnia scenę ~0.8 s; animacja wyciągania telefonu trwa ~1.8 s.
	await _wait(0.6)
	if not _alive():
		return
	await _wait(1.7)
	if not _alive():
		return
	_ensure_phone_visible()

	await _play_thread()
	if not _alive():
		return
	await _finish()


# ------------------------------------------------------------------ przebieg

func _play_thread() -> void:
	var messages: Array = _data.get("messages", [])
	if _phone_screen != null:
		_phone_screen.call("clear_thread")
	_set_prompt(PROMPT_TEXT)
	var first := true
	for i in messages.size():
		if not _alive():
			return
		var message: Variant = messages[i]
		if typeof(message) != TYPE_DICTIONARY:
			continue
		if _phone_screen != null:
			# Pierwszy SMS (długi alert RCB) pokazujemy od początku, nie od dołu.
			_phone_screen.call("add_message", message, first)
		if first:
			_alarm()
			first = false
		else:
			_notify()
		await _wait(0.25)
		# Własna wiadomość "wysyła" się sama — odpowiedź rozmówcy
		# przychodzi po chwili automatycznie (E pomija czekanie).
		# W tle wisi dymek "X pisze…" w telefonie (show_typing).
		if bool(message.get("outgoing", false)) and _has_incoming_reply(messages, i):
			var sender := _reply_sender(messages, i)
			_show_typing(sender)
			_set_prompt(_reply_prompt(messages, i))
			if not await _wait_reply():
				_hide_typing()
				return
			_hide_typing()
			_set_prompt(PROMPT_TEXT)
		elif not await _wait_for_advance():
			return


## Czy po wiadomości wychodzącej idzie jeszcze jakaś przychodząca.
func _has_incoming_reply(messages: Array, index: int) -> bool:
	for j in range(index + 1, messages.size()):
		var later: Variant = messages[j]
		if typeof(later) != TYPE_DICTIONARY:
			continue
		if not bool(later.get("outgoing", false)):
			return true
	return false


## "Ktoś pisze…" z imieniem autora najbliższej przychodzącej odpowiedzi.
func _reply_prompt(messages: Array, index: int) -> String:
	var sender := _reply_sender(messages, index)
	if sender != "":
		return "[%s pisze…]  [E] Pomiń" % sender
	return "[E] Dalej"


## Nadawca najbliższej przychodzącej odpowiedzi po danej wiadomości.
func _reply_sender(messages: Array, index: int) -> String:
	for j in range(index + 1, messages.size()):
		var later: Variant = messages[j]
		if typeof(later) == TYPE_DICTIONARY and not bool(later.get("outgoing", false)):
			return str(later.get("sender", "?"))
	return ""


## Dymek "X pisze…" w telefonie (PhoneScreen.show_typing).
func _show_typing(sender: String) -> void:
	if sender == "" or _phone_screen == null:
		return
	if _phone_screen.has_method("show_typing"):
		_phone_screen.call("show_typing", sender)


func _hide_typing() -> void:
	if _phone_screen != null and _phone_screen.has_method("hide_typing"):
		_phone_screen.call("hide_typing")


## Czeka REPLY_DELAY na odpowiedź; wciśnięcie E (context) pomija czekanie.
func _wait_reply() -> bool:
	_advance_pressed = false
	var waited := 0.0
	while _alive() and not _advance_pressed and waited < REPLY_DELAY:
		await get_tree().process_frame
		waited += get_process_delta_time()
	_advance_pressed = false
	return _alive()


func _wait_for_advance() -> bool:
	_advance_pressed = false
	while _alive() and not _advance_pressed:
		await get_tree().process_frame
	return _alive()


func _finish() -> void:
	_clear_prompt()
	_hide_typing()
	if _player_ui != null:
		_player_ui.call("hide_phone")
	await _wait(1.1)
	if not _alive():
		return
	await _show_thoughts()
	if not _alive():
		return
	_grant_rewards()
	_unlock_player()
	if _player_ui != null:
		_player_ui.set("intro_active", false)
	_active = false
	queue_free()


func _show_thoughts() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null or not dm.has_method("start_dialog"):
		return
	if not bool(dm.call("start_dialog", _thoughts_dialog())):
		return
	while _alive() and bool(dm.get("is_active")):
		await get_tree().process_frame


func _grant_rewards() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		flags[_flag()] = true
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_method("trigger_rcb_alert"):
		cm.call("trigger_rcb_alert", _alert_text())
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_method("grant_task"):
		for task_id in _task_ids():
			tm.call("grant_task", task_id)


# ------------------------------------------------------------------ telefon

func _prepare_phone() -> void:
	if _phone_screen != null:
		_phone_screen.call("clear_thread")
		_phone_screen.call("open_app", "sms")
	if _player_ui != null:
		_player_ui.call("show_phone")


func _ensure_phone_visible() -> void:
	if _phone_screen == null:
		return
	if not _phone_screen.visible and _phone_screen.has_method("show_screen"):
		_phone_screen.call("show_screen", false, true)


func _find_player_ui() -> Node:
	var ui := get_tree().get_first_node_in_group("player_ui")
	if ui != null:
		return ui
	for player in get_tree().get_nodes_in_group("player"):
		var candidate := player.get_node_or_null("PlayerUi")
		if candidate != null:
			return candidate
	return null


func _find_phone_screen() -> Control:
	if _player_ui == null:
		return null
	if _player_ui.has_method("get_phone_screen"):
		return _player_ui.call("get_phone_screen") as Control
	return _player_ui.get("screen") as Control


func _set_prompt(text: String) -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("set_prompt"):
		dm.call("set_prompt", text, self)


func _clear_prompt() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("clear_prompt"):
		dm.call("clear_prompt", self)


# ------------------------------------------------------------------ dane / stan

func _read_data() -> Dictionary:
	if not FileAccess.file_exists(DATA_PATH):
		push_error("[IntroSequence] Brak pliku danych: %s" % DATA_PATH)
		return {}
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("[IntroSequence] Nie można otworzyć: %s" % DATA_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[IntroSequence] Zły format JSON: %s" % DATA_PATH)
		return {}
	return parsed


func _already_played() -> bool:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return false
	var flags: Dictionary = dm.get("flags")
	return bool(flags.get(_flag(), false))


func _flag() -> String:
	return str(_data.get("flag", DEFAULT_FLAG))


func _task_ids() -> Array:
	var raw: Variant = _data.get("task_ids", [])
	if typeof(raw) == TYPE_ARRAY:
		return raw
	return DEFAULT_TASKS


func _thoughts_dialog() -> String:
	return str(_data.get("thoughts_dialog", DEFAULT_THOUGHTS_DIALOG))


func _alert_text() -> String:
	for message in _data.get("messages", []):
		if typeof(message) == TYPE_DICTIONARY:
			var sender := str(message.get("sender", "")).to_upper()
			if sender.contains("RCB"):
				return str(message.get("text", ""))
	return ""


func _lock_player(locked: bool) -> void:
	for player in get_tree().get_nodes_in_group("player"):
		if "input_locked" in player:
			player.set("input_locked", locked)


func _unlock_player() -> void:
	_lock_player(false)


func _alive() -> bool:
	return _active and is_inside_tree()


# ------------------------------------------------------------------ dźwięk

func _alarm() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_alarm"):
		am.call("play_alarm")


func _notify() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_notification"):
		am.call("play_notification")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

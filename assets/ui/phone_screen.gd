extends Control
## Ekran telefonu na assetach z res://assets/phone/:
## tło "telefon bez przyciskow.png", ikony wiadomosci / notatnik / latarka
## jako klikalne przyciski, baner "Masz nową wiadomość!" przy nowym SMS-ie.
##
## API bez zmian (używa tego IntroSequence i PlayerUi):
## show_screen / hide_screen / next_app / open_app / current_app /
## set_thread / add_message / clear_thread.
## "phoneswitch" (G) przełącza aplikację, F chowa telefon,
## ENTER (gdy LATARKA) przełącza światło. Ikony są klikalne i focusowalne.

signal screen_opened
signal screen_closed

const APPS := ["flashlight", "sms", "tasks"]

## Intro dnia 1 (RCB + SMS od Mateusza) trzymamy w jednym pliku danych.
## Telefon czyta z niego domyślny wątek, a IntroSequence odtwarza go krok po kroku.
const INTRO_DATA_PATH := "res://assets/dialogs/intro_morning.json"
## Bezpiecznik pamięci: maksymalna liczba wiadomości w wątku. Dłuższe wątki
## są przewijane palcami/kółkiem (patrz _scroll_body), a nie ucinane na ekranie.
const SMS_MAX_MESSAGES := 60
## Jak długo wisi baner "Masz nową wiadomość!" po nowym SMS-ie.
const NOTIFY_SECONDS := 2.5
## Przewijanie treści telefonu: jedno kliknięcie kółka i prędkość prawego drążka.
const SCROLL_STEP_PX := 42.0
const SCROLL_STICK_SPEED := 620.0

const ICON_ON := Color.WHITE
const ICON_OFF := Color(0.55, 0.55, 0.6, 1)

@onready var _clock: Label = $Margin/VBox/TopRow/Clock
@onready var _battery: Label = $Margin/VBox/TopRow/Battery
@onready var _clock_big: Label = $Margin/VBox/ClockBig
@onready var _notify: TextureRect = $Margin/VBox/Notify
@onready var _app_body: RichTextLabel = $Margin/VBox/AppBody
@onready var _btn_sms: Button = $Margin/VBox/IconBar/BtnSms
@onready var _btn_tasks: Button = $Margin/VBox/IconBar/BtnTasks
@onready var _btn_flash: Button = $Margin/VBox/IconBar/BtnFlash
@onready var _hint: Label = $Margin/VBox/Hint

var _current_index: int = 0
var _show_tween: Tween = null
var _clock_timer: float = 0.0
## Wątek SMS: [{sender, time, text, outgoing}].
var _messages: Array[Dictionary] = []
var _notify_token: int = 0
## Aplikacja pokazana przy ostatnim _refresh() — reset przewijania tylko przy zmianie.
var _last_app: String = ""


func _ready() -> void:
	visible = false
	pivot_offset = size * 0.5
	resized.connect(_update_pivot)
	_btn_sms.pressed.connect(_on_icon_pressed.bind("sms"))
	_btn_tasks.pressed.connect(_on_icon_pressed.bind("tasks"))
	_btn_flash.pressed.connect(_on_icon_pressed.bind("flashlight"))
	_connect_task_signals()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_on_settings_changed)
	_update_clock()
	_update_battery()
	_load_default_thread()
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_clock_timer += delta
	if _clock_timer >= 5.0:
		_clock_timer = 0.0
		_update_clock()
		_update_battery()
	# Prawy drążek przewija treść (SMS/notatnik), gdy nie mieści się na ekranie.
	var stick := Input.get_action_strength("look_down") - Input.get_action_strength("look_up")
	if absf(stick) > 0.15 and _body_scrollable():
		_scroll_body(stick * SCROLL_STICK_SPEED * delta)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# Scrollowanie treści: kółko myszy, PgUp/PgDn i prawy drążek (_process).
	if _handle_scroll_event(event):
		get_viewport().set_input_as_handled()
		return
	# ENTER na aplikacji LATARKA przełącza światło (stary ActionButton
	# robił to przez focus; ikona robi to samo, ale łapiemy też jawnie,
	# gdyby focus uciekł na inny Control).
	if current_app() != "flashlight":
		return
	if event.is_action_pressed("ui_accept"):
		_toggle_flashlight()
		get_viewport().set_input_as_handled()


func _handle_scroll_event(event: InputEvent) -> bool:
	if not _body_scrollable():
		return false
	if event is InputEventMouseButton and event.is_pressed():
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_scroll_body(-SCROLL_STEP_PX)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				_scroll_body(SCROLL_STEP_PX)
				return true
		return false
	if event.is_action_pressed("ui_page_up"):
		_scroll_body(-_app_body.size.y * 0.8)
		return true
	if event.is_action_pressed("ui_page_down"):
		_scroll_body(_app_body.size.y * 0.8)
		return true
	return false


## Przewija treść aplikacji o podaną liczbę pikselów (ujemna = w górę).
func _scroll_body(px: float) -> void:
	if _app_body == null:
		return
	var bar := _app_body.get_v_scroll_bar()
	if bar == null:
		return
	bar.value = clampf(bar.value + px, bar.min_value, maxf(bar.min_value, bar.max_value - bar.page))


## Czy treść bieżącej aplikacji wystaje poza ekran (jest co przewijać).
func _body_scrollable() -> bool:
	if _app_body == null:
		return false
	var bar := _app_body.get_v_scroll_bar()
	if bar == null:
		return false
	return bar.max_value > bar.page + 0.5


func _scroll_to_top() -> void:
	if _app_body != null:
		_app_body.scroll_to_line(0)
	_update_scroll_hint()


func _scroll_to_bottom() -> void:
	# Dopiero po przeliczeniu układu znamy faktyczną liczbę zawiniętych linii.
	await get_tree().process_frame
	if not is_instance_valid(_app_body):
		return
	_app_body.scroll_to_line(maxi(0, _app_body.get_line_count() - 1))
	_update_scroll_hint()


## Po otwarciu/przełączeniu aplikacji: SMS pokazuje najnowszą wiadomość,
## notatnik i latarka startują od góry.
func _reset_app_scroll() -> void:
	if current_app() == "sms":
		_scroll_to_bottom()
	else:
		_scroll_to_top()


func _update_scroll_hint() -> void:
	if not is_instance_valid(_hint):
		return
	var base := "G ZMIEŃ · F SCHOWAJ"
	_hint.text = base + (" · PRZEWIŃ" if _body_scrollable() else "")


func show_screen(_instant: bool = false, reset: bool = true) -> void:
	if visible:
		return
	visible = true
	if reset:
		_current_index = 0
	_update_clock()
	_update_battery()
	_update_pivot()
	_last_app = ""
	_refresh()
	if _reduce_motion():
		scale = Vector2.ONE
		modulate = Color.WHITE
		_focus_active_control.call_deferred()
		screen_opened.emit()
		return
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()
	# Krótki "power-on": ekran rozciąga się w pionie i rozjaśnia.
	scale = Vector2(1.0, 0.03)
	modulate = Color(1.5, 1.5, 1.4, 0.0)
	_show_tween = create_tween()
	_show_tween.set_parallel(true)
	_show_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_show_tween.tween_property(self, "scale", Vector2.ONE, 0.22)
	_show_tween.tween_property(self, "modulate", Color.WHITE, 0.18)
	_focus_active_control.call_deferred()
	screen_opened.emit()


func hide_screen(_reset: bool = true) -> void:
	if not visible:
		return
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()
	visible = false
	scale = Vector2.ONE
	modulate = Color.WHITE
	if is_inside_tree():
		get_viewport().gui_release_focus()
	screen_closed.emit()


## Przełącza na następną aplikację (wywoływane przez PlayerUi przy "phoneswitch").
func next_app() -> void:
	_current_index = (_current_index + 1) % APPS.size()
	_refresh()
	if visible:
		_focus_active_control()


func current_app() -> String:
	return APPS[_current_index]


## Otwiera konkretną aplikację (np. intro wymusza "sms").
func open_app(app_id: String) -> void:
	var index := APPS.find(app_id)
	if index < 0:
		return
	_current_index = index
	if visible:
		_refresh()


## Ustawia cały wątek SMS (używane przez intro i przy wczytywaniu sceny).
func set_thread(messages: Array) -> void:
	_messages.clear()
	for message in messages:
		if typeof(message) == TYPE_DICTIONARY:
			_messages.append((message as Dictionary).duplicate(true))
	if visible:
		_refresh()


## Dokłada jedną wiadomość na koniec wątku (intro pokazuje je po kolei).
func add_message(message: Dictionary) -> void:
	_messages.append(message.duplicate(true))
	_flash_notify()
	if visible:
		_refresh()
		# Nowa wiadomość ma być widoczna od razu (SMS-y rosną od dołu).
		if current_app() == "sms":
			_scroll_to_bottom()


func clear_thread() -> void:
	_messages.clear()
	if visible:
		_refresh()


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _on_icon_pressed(app_id: String) -> void:
	# Klik w ikonę latarki przy otwartej latarce = pstryczek światła.
	if app_id == "flashlight" and current_app() == "flashlight":
		_toggle_flashlight()
		return
	open_app(app_id)
	if visible:
		_focus_active_control()


func _focus_active_control() -> void:
	if not visible:
		return
	match current_app():
		"flashlight":
			_btn_flash.grab_focus()
		"sms":
			_btn_sms.grab_focus()
		"tasks":
			_btn_tasks.grab_focus()


func _refresh() -> void:
	var app := current_app()
	_btn_flash.modulate = ICON_ON if app == "flashlight" else ICON_OFF
	_btn_sms.modulate = ICON_ON if app == "sms" else ICON_OFF
	_btn_tasks.modulate = ICON_ON if app == "tasks" else ICON_OFF
	_apply_text_settings()
	# Baner nowej wiadomości ma sens tylko na SMS-ie; na innych aplikacjach
	# i tak znika sam po czasie (patrz _flash_notify). Baner zawsze zajmuje
	# swoje miejsce w układzie (tylko alfa się zmienia), więc jego zniknięcie
	# nie przesuwa tekstu SMS-ów w stronę przycisków.
	if app != "sms":
		_notify.modulate.a = 0.0
	match app:
		"flashlight":
			_app_body.text = _flashlight_text()
		"sms":
			_app_body.text = _sms_text()
		"tasks":
			_app_body.text = _tasks_text()
	# Po zmianie aplikacji ustaw sensowną pozycję przewijania; odświeżenie
	# tej samej aplikacji (np. nowy task) nie może skakać graczowi po treści.
	if app != _last_app:
		_last_app = app
		_reset_app_scroll()
	else:
		_update_scroll_hint()


func _flashlight_text() -> String:
	if _is_flashlight_on():
		return "LATARKA: WŁĄCZONA\n\nENTER albo Q — zgaś."
	return "LATARKA: WYŁĄCZONA\n\nENTER albo Q — zapal."


func _sms_text() -> String:
	if _messages.is_empty():
		return "BRAK WIADOMOŚCI\n\nNowe wiadomości pojawią się tutaj."
	# Cały wątek (do bezpiecznika SMS_MAX_MESSAGES) trafia do RichTextLabel,
	# a gdy nie mieści się na ekranie — gracz przewija treść.
	var first := maxi(0, _messages.size() - SMS_MAX_MESSAGES)
	var blocks: Array[String] = []
	if first > 0:
		blocks.append("[color=#cfcfcf]… starsze wiadomości (%d)[/color]" % first)
	for i in range(first, _messages.size()):
		blocks.append(_format_message(_messages[i]))
	return "\n\n".join(blocks)


func _format_message(message: Dictionary) -> String:
	var sender := str(message.get("sender", "?"))
	var time := str(message.get("time", ""))
	var outgoing := bool(message.get("outgoing", false))
	var head := sender if time == "" else "%s · %s" % [sender, time]
	var color := "#b8e39a" if outgoing else "#ffd75e"
	return "[color=%s]%s[/color]\n%s" % [color, head, str(message.get("text", ""))]


func _flash_notify() -> void:
	_notify_token += 1
	var token := _notify_token
	# Baner nie zmienia układu - tylko pojawia się i gaśnie (alfa).
	if current_app() != "sms" and visible:
		# Dopiero otwierany SMS i tak pokaże nową treść w _refresh().
		return
	_notify.modulate.a = 1.0
	if not is_inside_tree():
		return
	await get_tree().create_timer(NOTIFY_SECONDS).timeout
	if token == _notify_token and is_instance_valid(_notify):
		_notify.modulate.a = 0.0


func _load_default_thread() -> void:
	var data := _read_intro_data()
	var raw: Variant = data.get("messages", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	set_thread(raw)


func _read_intro_data() -> Dictionary:
	if not FileAccess.file_exists(INTRO_DATA_PATH):
		return {}
	var file := FileAccess.open(INTRO_DATA_PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _tasks_text() -> String:
	var manager := get_node_or_null("/root/TaskManager")
	var im := get_node_or_null("/root/InventoryManager")
	if manager == null or not manager.has_method("get_tasks"):
		return "BRAK ZADAŃ"
	var tasks: Array = manager.call("get_tasks")
	if tasks.is_empty():
		return "BRAK ZADAŃ\n\nPogdaj z sąsiadem.\n[J otwiera dziennik]"
	var lines: Array[String] = []
	for task in tasks:
		var is_ready := bool(task.get("ready", false))
		var mark := "[X] " if is_ready else "[ ] "
		var desc := str(task.get("description", "?"))
		lines.append("%s%s" % [mark, desc])
		for o in task.get("objectives", []):
			var om := "[X]" if bool(o.get("done", false)) else "[ ]"
			lines.append("  %s %s %d/%d" % [om, str(o.get("text", "")), int(o.get("current", 0)), int(o.get("amount", 1))])
	if im != null and im.has_method("get_item_list"):
		var items: Array = im.call("get_item_list")
		if not items.is_empty():
			var parts: Array[String] = []
			for it in items:
				parts.append("%sx%d" % [str(it.get("name", it.get("id", "?"))), int(it.get("count", 1))])
			lines.append("\nEKWIPUNEK: " + ", ".join(parts))
	if manager.has_method("get_failed_tasks"):
		var failed: Array = manager.call("get_failed_tasks")
		if not failed.is_empty():
			lines.append("\nNIEUDANE:")
			for task in failed:
				lines.append("[s]%s[/s]" % str(task.get("description", "?")))
	if manager.has_method("get_completed_tasks"):
		var done: Array = manager.call("get_completed_tasks")
		if not done.is_empty():
			lines.append("\nUKOŃCZONE: %d" % done.size())
	return "\n".join(lines)


func _apply_text_settings() -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm == null:
		return
	var ts := clampf(float(sm.get("text_scale")), 1.0, 1.5)
	var hc := bool(sm.get("high_contrast"))
	# Minimalne fonty telefonu: ikony mają własne grafiki, tekst min. 12-13 px.
	_app_body.add_theme_font_size_override("normal_font_size", maxi(13, int(12 * ts)))
	_clock.add_theme_font_size_override("font_size", maxi(12, int(10 * ts)))
	_battery.add_theme_font_size_override("font_size", maxi(12, int(10 * ts)))
	_clock_big.add_theme_font_size_override("font_size", maxi(30, int(34 * ts)))
	_hint.add_theme_font_size_override("font_size", maxi(11, int(9 * ts)))
	if hc:
		_app_body.add_theme_color_override("default_color", Color(1, 1, 1))
	else:
		_app_body.add_theme_color_override("default_color", Color(0.96, 0.96, 0.96))


func _toggle_flashlight() -> void:
	for player in get_tree().get_nodes_in_group("player"):
		var light := player.get_node_or_null("SpotLight3D") as SpotLight3D
		if light != null:
			light.visible = not light.visible
	_refresh()
	_focus_active_control()


func _is_flashlight_on() -> bool:
	for player in get_tree().get_nodes_in_group("player"):
		var light := player.get_node_or_null("SpotLight3D") as SpotLight3D
		if light != null:
			return light.visible
	return false


func _connect_task_signals() -> void:
	var manager := get_node_or_null("/root/TaskManager")
	if manager != null and manager.has_signal("tasks_changed"):
		if not manager.tasks_changed.is_connected(_on_tasks_changed):
			manager.tasks_changed.connect(_on_tasks_changed)


func _on_tasks_changed() -> void:
	if visible and current_app() == "tasks":
		_refresh()


func _update_clock() -> void:
	var now := Time.get_time_dict_from_system()
	var text := "%02d:%02d" % [now.get("hour", 0), now.get("minute", 0)]
	_clock.text = text
	_clock_big.text = text
	_clock.modulate = Color.WHITE
	_clock_big.modulate = Color.WHITE


func _update_battery() -> void:
	# OS.get_power_percent_left() nie istnieje w części buildów Linuksa
	# (m.in. pakiet Arch) — wtedy pokazujemy sztywną wartość.
	var percent: int = 87
	if OS.has_method("get_power_percent_left"):
		percent = int(OS.call("get_power_percent_left"))
		if percent < 0:
			percent = 87
	_battery.text = "%d%%" % percent


func _on_settings_changed(_key: String) -> void:
	_refresh()


func _reduce_motion() -> bool:
	return false

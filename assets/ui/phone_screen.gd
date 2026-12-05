extends Control
## Warstwa UI nakładana na ekran telefonu (scena: assets/ui/player_ui.tscn).
## Ekran "włącza się" po zakończeniu animacji wyciągania telefonu.
## Obsługa: strzałki wybierają aplikację, ENTER ją otwiera, F chowa telefon.

signal screen_opened
signal screen_closed

const APPS := [
	{
		"id": "contacts",
		"name": "KONTAKTY",
		"title": "KONTAKTY",
		"body": "SĄSIAD\n  +48 555 20 20\n\nMAMA\n  +48 600 10 02\n\nHYDRAULIK\n  +48 512 00 11",
	},
	{
		"id": "messages",
		"name": "WIADOMOŚCI",
		"title": "WIADOMOŚCI",
		"body": "SĄSIAD · 22:13\n\"Pamiętaj o kluczach.\"\n\nMAMA · 15:02\n\"Wróć na obiad.\"\n\nOPERATOR · 09:00\n\"Pakiet 2020 GB wygasa jutro.\"",
	},
	{
		"id": "photos",
		"name": "ZDJĘCIA",
		"title": "ZDJĘCIA",
		"body": "BRAK ZDJĘĆ\n\nAparat: 0.3 MP\nPamięć: 12 / 32 MB\n\nWłóż kartę pamięci,\naby zrobić pierwsze zdjęcie.",
	},
	{
		"id": "notes",
		"name": "NOTATKI",
		"title": "NOTATKI",
		"body": "1. Kupić mleko\n2. Naprawić klamkę\n3. Oddać klucze sąsiadowi\n4. Nie otwierać drzwi\n   po 22:00",
	},
	{
		"id": "music",
		"name": "MUZYKA",
		"title": "MUZYKA",
		"body": "TERAZ GRA\nKaseta — Strona B\n\n[<]   [PLAY]   [>]\n\n01:20 / 45:00",
	},
	{
		"id": "settings",
		"name": "USTAWIENIA",
		"title": "USTAWIENIA",
		"body": "DŹWIĘK      7\nJASNOŚĆ     80%\nJĘZYK       PL\nWERSJA      2020.1",
	},
]

const WEEKDAYS := ["NIEDZIELA", "PONIEDZIAŁEK", "WTOREK", "ŚRODA", "CZWARTEK", "PIĄTEK", "SOBOTA"]
const MONTHS := ["STYCZNIA", "LUTEGO", "MARCA", "KWIETNIA", "MAJA", "CZERWCA", "LIPCA", "SIERPNIA", "WRZEŚNIA", "PAŹDZIERNIKA", "LISTOPADA", "GRUDNIA"]

@onready var _clock: Label = $ScreenPanel/Margin/VBox/StatusBar/Clock
@onready var _battery: Label = $ScreenPanel/Margin/VBox/StatusBar/Battery
@onready var _widget_date: Label = $ScreenPanel/Margin/VBox/HomePage/Widget/VBox/Date
@onready var _home_page: VBoxContainer = $ScreenPanel/Margin/VBox/HomePage
@onready var _app_page: VBoxContainer = $ScreenPanel/Margin/VBox/AppPage
@onready var _app_grid: GridContainer = $ScreenPanel/Margin/VBox/HomePage/AppGrid
@onready var _app_title: Label = $ScreenPanel/Margin/VBox/AppPage/AppHeader/AppTitle
@onready var _app_body: RichTextLabel = $ScreenPanel/Margin/VBox/AppPage/AppBody
@onready var _back_button: Button = $ScreenPanel/Margin/VBox/AppPage/AppHeader/BackButton

var _first_app: Button = null
var _opened_app: String = ""
var _show_tween: Tween = null
var _clock_timer: float = 0.0


func _ready() -> void:
	visible = false
	pivot_offset = size * 0.5
	resized.connect(_update_pivot)
	_back_button.pressed.connect(_open_home)
	_build_app_grid()
	_update_clock()
	_update_battery()


func _process(delta: float) -> void:
	if not visible:
		return
	_clock_timer += delta
	if _clock_timer >= 5.0:
		_clock_timer = 0.0
		_update_clock()
		_update_battery()


func show_screen(instant: bool = false, reset: bool = true) -> void:
	if visible:
		return
	visible = true
	if reset:
		_open_home(false)
	_update_clock()
	_update_battery()
	_update_pivot()
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()
	if instant:
		scale = Vector2.ONE
		modulate = Color.WHITE
	else:
		# Krótki "power-on": ekran rozciąga się w pionie i rozjaśnia.
		scale = Vector2(1.0, 0.03)
		modulate = Color(1.5, 1.5, 1.4, 0.0)
		_show_tween = create_tween()
		_show_tween.set_parallel(true)
		_show_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_show_tween.tween_property(self, "scale", Vector2.ONE, 0.22)
		_show_tween.tween_property(self, "modulate", Color.WHITE, 0.18)
	# Deferred: containers need one frame to lay the page out before focus works.
	_focus_active_control.call_deferred()
	screen_opened.emit()


func hide_screen(reset: bool = true) -> void:
	if not visible:
		return
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()
	visible = false
	scale = Vector2.ONE
	modulate = Color.WHITE
	if reset:
		_open_home(false)
	if is_inside_tree():
		get_viewport().gui_release_focus()
	screen_closed.emit()


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _focus_active_control() -> void:
	# The screen may have been hidden again before this deferred call runs.
	if not visible:
		return
	var target: Control = _back_button if _opened_app != "" else _first_app
	if target != null:
		target.grab_focus()


func _build_app_grid() -> void:
	for app in APPS:
		var button := Button.new()
		button.text = app["name"]
		button.custom_minimum_size = Vector2(0, 40)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_open_app.bind(app["id"]))
		_app_grid.add_child(button)
		if _first_app == null:
			_first_app = button


func _open_app(app_id: String) -> void:
	var app := _find_app(app_id)
	if app.is_empty():
		return
	_opened_app = app_id
	_app_title.text = app["title"]
	_app_body.text = app["body"]
	_home_page.visible = false
	_app_page.visible = true
	_back_button.grab_focus()


func _open_home(grab_focus: bool = true) -> void:
	_opened_app = ""
	_app_page.visible = false
	_home_page.visible = true
	if grab_focus and _first_app != null and visible:
		_first_app.grab_focus()


func _find_app(app_id: String) -> Dictionary:
	for app in APPS:
		if app["id"] == app_id:
			return app
	return {}


func _update_clock() -> void:
	var now := Time.get_time_dict_from_system()
	_clock.text = "%02d:%02d" % [now.get("hour", 0), now.get("minute", 0)]
	_clock.modulate = Color.WHITE
	var date := Time.get_date_dict_from_system()
	var weekday: int = clampi(int(date.get("weekday", 0)), 0, 6)
	var month: int = clampi(int(date.get("month", 1)), 1, 12)
	_widget_date.text = "%s, %d %s" % [WEEKDAYS[weekday], int(date.get("day", 1)), MONTHS[month - 1]]


func _update_battery() -> void:
	# OS.get_power_percent_left() nie istnieje w części buildów Linuksa
	# (m.in. pakiet Arch) — wtedy pokazujemy sztywną wartość.
	var percent: int = 87
	if OS.has_method("get_power_percent_left"):
		percent = int(OS.call("get_power_percent_left"))
		if percent < 0:
			percent = 87
	_battery.text = "%d%%" % percent

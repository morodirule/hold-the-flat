extends Control
## Prosty ekran telefonu: 3 aplikacje — LATARKA, SMS, ZADANIA.
## "phoneswitch" (G) przełącza na następną aplikację, F chowa telefon,
## ENTER (gdy LATARKA) przełącza światło. Brak siatki ikon i podstron.

signal screen_opened
signal screen_closed

const APPS := ["flashlight", "sms", "tasks"]
const APP_NAMES := {
	"flashlight": "LATARKA",
	"sms": "SMS",
	"tasks": "ZADANIA",
}

const TAB_ON := Color(0.95, 0.78, 0.45, 1)
const TAB_OFF := Color(0.55, 0.53, 0.42, 1)

@onready var _clock: Label = $ScreenPanel/Margin/VBox/StatusBar/Clock
@onready var _battery: Label = $ScreenPanel/Margin/VBox/StatusBar/Battery
@onready var _tab_flash: Label = $ScreenPanel/Margin/VBox/Page/Tabs/TabFlash
@onready var _tab_sms: Label = $ScreenPanel/Margin/VBox/Page/Tabs/TabSms
@onready var _tab_tasks: Label = $ScreenPanel/Margin/VBox/Page/Tabs/TabTasks
@onready var _app_body: RichTextLabel = $ScreenPanel/Margin/VBox/Page/AppBody
@onready var _action_button: Button = $ScreenPanel/Margin/VBox/Page/ActionButton

var _current_index: int = 0
var _show_tween: Tween = null
var _clock_timer: float = 0.0


func _ready() -> void:
	visible = false
	pivot_offset = size * 0.5
	resized.connect(_update_pivot)
	_action_button.pressed.connect(_toggle_flashlight)
	_action_button.tooltip_text = "Przełącz latarkę (Enter / Q / pad)"
	_connect_task_signals()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_on_settings_changed)
	_update_clock()
	_update_battery()
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_clock_timer += delta
	if _clock_timer >= 5.0:
		_clock_timer = 0.0
		_update_clock()
		_update_battery()


func show_screen(_instant: bool = false, reset: bool = true) -> void:
	if visible:
		return
	visible = true
	if reset:
		_current_index = 0
	_update_clock()
	_update_battery()
	_update_pivot()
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


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _focus_active_control() -> void:
	if not visible:
		return
	# Tylko LATARKA ma przycisk; na innych stronach focus jest zbędny
	# (G i tak dochodzi przez _unhandled_input w PlayerUi).
	if current_app() == "flashlight" and _action_button.visible:
		_action_button.grab_focus()


func _refresh() -> void:
	var app := current_app()
	# Stan nie tylko kolorem: aktywna zakładka w nawiasach + podkreślenie.
	_tab_flash.text = "[LATARKA]" if app == "flashlight" else "LATARKA"
	_tab_sms.text = "[SMS]" if app == "sms" else "SMS"
	_tab_tasks.text = "[ZADANIA]" if app == "tasks" else "ZADANIA"
	_tab_flash.modulate = TAB_ON if app == "flashlight" else TAB_OFF
	_tab_sms.modulate = TAB_ON if app == "sms" else TAB_OFF
	_tab_tasks.modulate = TAB_ON if app == "tasks" else TAB_OFF
	_action_button.visible = app == "flashlight"
	_apply_text_settings()
	match app:
		"flashlight":
			_app_body.text = _flashlight_text()
		"sms":
			_app_body.text = _sms_text()
		"tasks":
			_app_body.text = _tasks_text()


func _flashlight_text() -> String:
	if _is_flashlight_on():
		return "LATARKA: WŁĄCZONA\n\nENTER albo Q — zgaś."
	return "LATARKA: WYŁĄCZONA\n\nENTER albo Q — zapal."


func _sms_text() -> String:
	return "SĄSIAD · 22:13\n\"Pamiętaj o kluczach.\"\n\nMAMA · 15:02\n\"Wróć na obiad.\""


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
	# Podnieś minimalne fonty telefonu: 8-11 px -> min. 12-14 px.
	_tab_flash.add_theme_font_size_override("font_size", maxi(12, int(9 * ts)))
	_tab_sms.add_theme_font_size_override("font_size", maxi(12, int(9 * ts)))
	_tab_tasks.add_theme_font_size_override("font_size", maxi(12, int(9 * ts)))
	_app_body.add_theme_font_size_override("normal_font_size", maxi(13, int(10 * ts)))
	_clock.add_theme_font_size_override("font_size", maxi(12, int(10 * ts)))
	_battery.add_theme_font_size_override("font_size", maxi(12, int(9 * ts)))
	_action_button.add_theme_font_size_override("font_size", maxi(13, int(10 * ts)))
	if hc:
		_app_body.add_theme_color_override("default_color", Color(0.95, 0.93, 0.82))
	else:
		_app_body.remove_theme_color_override("default_color")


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
	_clock.text = "%02d:%02d" % [now.get("hour", 0), now.get("minute", 0)]
	_clock.modulate = Color.WHITE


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

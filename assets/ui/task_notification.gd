extends CanvasLayer
## Autoload: TaskNotification
## Wysuwa "powiadomienie z telefonu" u góry ekranu, gdy TaskManager przyzna
## nowe zadanie. Działa w każdej scenie (3D, mapa dworu, sklepy), niezależnie
## od tego, czy telefon jest otwarty — to HUD-owy baner w stylu heads-up.
##
## Kolejka: kilka zadań przyznanych naraz (np. "unlocks") pokazuje się po kolei,
## zamiast nadpisywać się nawzajem. Ten sam task_id nie dubluje się w kolejce.
##
## Wygląd: biały wiersz powiadomienia z telefonu ("notifikacja pusty.png"),
## z kopertą po prawej; tytuł i opis zajmują resztę karty.

const CARD_TEXTURE := "res://assets/phone/notifikacja pusty.png"
const TEXTURE_W := 1146.0
const TEXTURE_H := 277.0
const CARD_WIDTH := 640.0
const CARD_HEIGHT := CARD_WIDTH * TEXTURE_H / TEXTURE_W
const TOP_MARGIN := 28.0
const SHOW_SECONDS := 3.2
const IN_TIME := 0.32
const OUT_TIME := 0.24
const MAX_QUEUE := 8

## Marginesy tekstu dobrane do grafiki: gruba ramka po lewej, koperta
## z wykrzyknikiem zaczyna się ~80% szerokości.
const TEXT_LEFT_RATIO := 0.04
const TEXT_RIGHT_RATIO := 0.23

const HEADER_INK := Color(0.36, 0.33, 0.22, 1.0)
const TITLE_INK := Color(0.05, 0.05, 0.06, 1.0)
const BODY_INK := Color(0.28, 0.28, 0.3, 1.0)

var _card: Control = null
var _content: VBoxContainer = null
var _header: Label = null
var _title: Label = null
var _desc: Label = null

var _queue: Array[Dictionary] = []
var _busy := false
var _current_id := ""


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	var manager := get_node_or_null("/root/TaskManager")
	if manager != null and manager.has_signal("task_added"):
		if not manager.is_connected("task_added", _on_task_added):
			manager.connect("task_added", _on_task_added)


func _build_ui() -> void:
	_card = Control.new()
	_card.name = "TaskToast"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	_card.modulate.a = 0.0
	_card.clip_contents = true
	# Górny środek, szerokość stała, wysokość z proporcji grafiki (rośnie przy
	# dużym text_scale, żeby treść się nie ucinała).
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 0.0
	_card.anchor_bottom = 0.0
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_END
	_card.offset_left = -CARD_WIDTH * 0.5
	_card.offset_right = CARD_WIDTH * 0.5
	_card.offset_top = TOP_MARGIN
	_card.offset_bottom = TOP_MARGIN
	add_child(_card)

	var background := TextureRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	var texture := load(CARD_TEXTURE) as Texture2D
	if texture != null:
		background.texture = texture
	_card.add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", int(round(CARD_WIDTH * TEXT_LEFT_RATIO)))
	margin.add_theme_constant_override("margin_right", int(round(CARD_WIDTH * TEXT_RIGHT_RATIO)))
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_card.add_child(margin)

	_content = VBoxContainer.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 2)
	margin.add_child(_content)

	_header = Label.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.text = "NOWE ZADANIE"
	_header.add_theme_color_override("font_color", HEADER_INK)
	_content.add_child(_header)

	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_color_override("font_color", TITLE_INK)
	_content.add_child(_title)

	_desc = Label.new()
	_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.add_theme_color_override("font_color", BODY_INK)
	_content.add_child(_desc)

	_apply_text_scale()


func _apply_text_scale() -> void:
	var factor := 1.0
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		factor = clampf(float(sm.get("text_scale")), 1.0, 1.5)
	_header.add_theme_font_size_override("font_size", maxi(11, int(round(12.0 * factor))))
	_title.add_theme_font_size_override("font_size", maxi(17, int(round(20.0 * factor))))
	_desc.add_theme_font_size_override("font_size", maxi(12, int(round(14.0 * factor))))


func _on_task_added(task: Dictionary) -> void:
	var id := str(task.get("id", "")).strip_edges()
	if id == "":
		return
	if _busy and _current_id == id:
		return
	for queued in _queue:
		if str(queued.get("id", "")) == id:
			return
	if _queue.size() >= MAX_QUEUE:
		return
	_queue.append(task.duplicate(true))
	if not _busy:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_busy = false
		_current_id = ""
		return
	# Nie przykrywaj karty dnia / pełnoekranowych overlayów.
	while is_inside_tree() and not get_tree().get_nodes_in_group("day_card_overlay").is_empty():
		await get_tree().create_timer(0.25).timeout
	_busy = true
	var task: Dictionary = _queue.pop_front()
	_current_id = str(task.get("id", ""))
	_fill_card(task)
	_apply_text_scale()

	# Ustaw proporcje grafiki, zanim layout policzy opakowany tekst.
	_card.modulate.a = 0.0
	_card.size = Vector2(CARD_WIDTH, CARD_HEIGHT)
	_card.position.y = -900.0
	_card.visible = true
	await get_tree().process_frame
	# Przy dużym text_scale karta rośnie w dół, żeby opis się nie ucinał.
	var needed := _content.get_combined_minimum_size().y + 28.0
	var height := maxf(CARD_HEIGHT, needed)
	if not is_equal_approx(height, _card.size.y):
		_card.size = Vector2(CARD_WIDTH, height)
	var top_y := TOP_MARGIN
	_card.position.y = -height - 24.0

	_play_ping()
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_card, "position:y", top_y, IN_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_card, "modulate:a", 1.0, IN_TIME * 0.7)
	await tween.finished

	await get_tree().create_timer(SHOW_SECONDS).timeout

	var out := create_tween()
	out.set_parallel(true)
	out.tween_property(_card, "position:y", -_card.size.y - 24.0, OUT_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	out.tween_property(_card, "modulate:a", 0.0, OUT_TIME)
	await out.finished

	_card.visible = false
	_show_next()


func show_notice(header: String, title: String, description: String = "") -> void:
	var payload := {
		"id": "__notice__" + str(Time.get_ticks_msec()),
		"header": header,
		"title": title,
		"description": description,
	}
	_queue.append(payload)
	if not _busy:
		_show_next()


func _fill_card(task: Dictionary) -> void:
	var header := str(task.get("header", "")).strip_edges()
	var title := str(task.get("title", "")).strip_edges()
	var description := str(task.get("description", "")).strip_edges()
	_header.text = header if header != "" else "NOWE ZADANIE"
	_title.text = title if title != "" else "Nowe zadanie"
	_desc.text = description
	_desc.visible = description != ""


func _play_ping() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_notification"):
		audio.call("play_notification")

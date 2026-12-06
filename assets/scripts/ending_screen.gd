extends Control
## Ekran finału ENDING 1 (dach.tscn).
##
## Buduje całe UI w kodzie (jak credits_builder / debug_overlay), więc scena
## nie musi nosić ciężkiego drzewa Control. Obsługuje trzy warstwy:
##   1. listwy kinowe + podtytuły w trakcie cutscenki,
##   2. czarne przejście,
##   3. planszę wyniku (gwiazdki, ocaleni, zaufanie) + napisy końcowe.
##
## Reżyser (dach_ending.gd) woła: begin_cutscene(), set_cutscene_text(),
## fade_to_black(), show_result(stats).

const MAIN_MENU := "res://assets/scenes/menus/main_menu.tscn"
const FONT: Font = preload("res://assets/fonts/Video.otf")
const FRAME_TEXTURE: Texture2D = preload("res://assets/ui/okno dialogowe.png")
const DARK := Color(0.13, 0.1, 0.06)
const LIGHT := Color(0.92, 0.9, 0.84)

var _layer: CanvasLayer = null
var _cutscene: Control = null
var _chapter: Label = null
var _subtitle: Label = null
var _fade: ColorRect = null
var _result: Control = null
var _body: Label = null
var _stars_label: Label = null
var _alive_label: Label = null
var _trust_label: Label = null
var _dead_label: Label = null
var _completed_label: Label = null
var _credits_button: Button = null
var _menu_button: Button = null
var _credits: Control = null
var _credits_back: Button = null
var _subtitle_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


# ------------------------------------------------------------------ API

func begin_cutscene() -> void:
	_result.visible = false
	_cutscene.visible = true
	_fade.color.a = 0.0
	_subtitle.text = ""
	_subtitle.modulate.a = 1.0
	_chapter.text = "DACH · EWAKUACJA"


func set_cutscene_text(text: String) -> void:
	if _subtitle.text == text:
		return
	if _subtitle_tween != null and _subtitle_tween.is_valid():
		_subtitle_tween.kill()
	_subtitle_tween = create_tween()
	_subtitle_tween.tween_property(_subtitle, "modulate:a", 0.0, 0.16)
	_subtitle_tween.tween_callback(func() -> void: _subtitle.text = text)
	_subtitle_tween.tween_property(_subtitle, "modulate:a", 1.0, 0.32)


func fade_to_black(seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, maxf(0.05, seconds))


func show_result(stats: Dictionary) -> void:
	_cutscene.visible = false
	_fade.color.a = 1.0
	_result.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_body.text = str(stats.get("summary", "Ewakuacja przebiegła pomyślnie.\nUdało się uciec."))

	var stars := int(stats.get("stars", 0))
	var stars_max := int(stats.get("stars_max", 0))
	if stars_max > 0:
		_stars_label.text = "Gwiazdki: %d / %d" % [stars, stars_max]
	else:
		_stars_label.text = "Gwiazdki: %d" % stars

	_alive_label.text = "Ocaleli mieszkańcy: %d / %d" % [
		int(stats.get("alive", 0)), int(stats.get("total", 0))
	]
	_trust_label.text = "Zaufanie mieszkańców: %d%%" % int(stats.get("trust", 0))
	_completed_label.text = "Ukończone zadania: %d" % int(stats.get("completed", 0))

	var dead_names: Array = stats.get("dead_names", [])
	_dead_label.visible = not dead_names.is_empty()
	if not dead_names.is_empty():
		_dead_label.text = "Nie przeżyli: %s" % ", ".join(PackedStringArray(dead_names))

	_credits_button.visible = _credits_enabled()
	if _credits_enabled():
		_credits_button.grab_focus.call_deferred()
	else:
		_menu_button.grab_focus.call_deferred()


# ------------------------------------------------------------------ budowa UI

func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "EndingLayer"
	_layer.layer = 110
	add_child(_layer)

	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(root)

	_build_cutscene(root)
	_build_fade(root)
	_build_result(root)
	_build_credits(root)


func _build_cutscene(root: Control) -> void:
	_cutscene = Control.new()
	_cutscene.name = "Cutscene"
	_cutscene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cutscene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutscene.visible = false
	root.add_child(_cutscene)

	var top := ColorRect.new()
	top.name = "TopBar"
	top.color = Color(0, 0, 0, 1)
	top.anchor_right = 1.0
	top.offset_bottom = 112.0
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutscene.add_child(top)

	var bottom := ColorRect.new()
	bottom.name = "BottomBar"
	bottom.color = Color(0, 0, 0, 1)
	bottom.anchor_top = 1.0
	bottom.anchor_right = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_top = -112.0
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutscene.add_child(bottom)

	_chapter = Label.new()
	_chapter.name = "Chapter"
	_chapter.text = "DACH · EWAKUACJA"
	_chapter.add_theme_font_override("font", FONT)
	_chapter.add_theme_font_size_override("font_size", _font_size(18))
	_chapter.add_theme_color_override("font_color", LIGHT)
	_chapter.position = Vector2(48.0, 24.0)
	_cutscene.add_child(_chapter)

	_subtitle = Label.new()
	_subtitle.name = "Subtitle"
	_subtitle.text = ""
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.anchor_left = 0.12
	_subtitle.anchor_right = 0.88
	_subtitle.anchor_top = 1.0
	_subtitle.anchor_bottom = 1.0
	_subtitle.offset_top = -250.0
	_subtitle.offset_bottom = -138.0
	_subtitle.add_theme_font_override("font", FONT)
	_subtitle.add_theme_font_size_override("font_size", _font_size(27))
	_subtitle.add_theme_color_override("font_color", LIGHT)
	_subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_subtitle.add_theme_constant_override("outline_size", 8)
	_cutscene.add_child(_subtitle)


func _build_fade(root: Control) -> void:
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)


func _build_result(root: Control) -> void:
	_result = Control.new()
	_result.name = "Result"
	_result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result.visible = false
	root.add_child(_result)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "ResultPanel"
	panel.custom_minimum_size = Vector2(_panel_width(), 0.0)
	panel.add_theme_stylebox_override("panel", _frame_style())
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", _font_size(12))
	panel.add_child(vbox)

	var kicker := Label.new()
	kicker.text = "ZAKOŃCZENIE 1"
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kicker.add_theme_font_override("font", FONT)
	kicker.add_theme_font_size_override("font_size", _font_size(20))
	kicker.add_theme_color_override("font_color", Color(0.42, 0.25, 0.1, 1))
	vbox.add_child(kicker)

	var title := Label.new()
	title.text = "EWAKUACJA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT)
	title.add_theme_font_size_override("font_size", _font_size(48))
	title.add_theme_color_override("font_color", DARK)
	vbox.add_child(title)

	var rule := HSeparator.new()
	rule.add_theme_constant_override("separation", _font_size(8))
	vbox.add_child(rule)

	_body = Label.new()
	_body.name = "Body"
	_body.text = "Ewakuacja przebiegła pomyślnie.\nUdało się uciec."
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_override("font", FONT)
	_body.add_theme_font_size_override("font_size", _font_size(22))
	_body.add_theme_color_override("font_color", DARK)
	vbox.add_child(_body)

	var stats := VBoxContainer.new()
	stats.name = "Stats"
	stats.add_theme_constant_override("separation", _font_size(4))
	vbox.add_child(stats)

	_stars_label = _stat_label(stats, "Gwiazdki: 0")
	_alive_label = _stat_label(stats, "Ocaleli mieszkańcy: 0 / 0")
	_trust_label = _stat_label(stats, "Zaufanie mieszkańców: 0%")
	_completed_label = _stat_label(stats, "Ukończone zadania: 0")

	_dead_label = _stat_label(stats, "")
	_dead_label.add_theme_color_override("font_color", Color(0.48, 0.09, 0.06, 1))
	_dead_label.visible = false

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, _font_size(8))
	vbox.add_child(spacer)

	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", _font_size(18))
	vbox.add_child(buttons)

	_credits_button = _button("NAPISY")
	_credits_button.pressed.connect(_on_credits_pressed)
	buttons.add_child(_credits_button)

	_menu_button = _button("MENU GŁÓWNE")
	_menu_button.pressed.connect(_on_menu_pressed)
	buttons.add_child(_menu_button)

	var thanks := Label.new()
	thanks.text = "Dziękujemy za grę."
	thanks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thanks.add_theme_font_override("font", FONT)
	thanks.add_theme_font_size_override("font_size", _font_size(16))
	thanks.add_theme_color_override("font_color", Color(0.35, 0.3, 0.24, 1))
	vbox.add_child(thanks)


func _build_credits(root: Control) -> void:
	const Builder := preload("res://assets/scripts/credits_builder.gd")
	_credits = Builder.make_overlay()
	_credits.name = "CreditsOverlay"
	_credits.visible = false
	root.add_child(_credits)
	_credits_back = _credits.get_meta("back_button") as Button
	if _credits_back != null:
		_credits_back.pressed.connect(_on_credits_back)


# ------------------------------------------------------------------ pomocnicze UI

func _stat_label(parent: VBoxContainer, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", _font_size(19))
	label.add_theme_color_override("font_color", DARK)
	parent.add_child(label)
	return label


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", _font_size(22))
	button.add_theme_color_override("font_color", DARK)
	button.add_theme_color_override("font_focus_color", DARK)
	button.add_theme_color_override("font_pressed_color", Color(0.02, 0.01, 0.0))
	button.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.02))
	var normal := _menu_style(Color(0.76, 0.71, 0.65, 1.0))
	var hover := _menu_style(Color(0.9, 0.85, 0.79, 1.0))
	var pressed := _menu_style(Color(0.6, 0.55, 0.49, 1.0))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("disabled", normal)
	return button


func _menu_style(bg: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = Color(0.16, 0.13, 0.1, 1.0)
	box.set_border_width_all(2)
	box.content_margin_left = 28.0
	box.content_margin_top = 8.0
	box.content_margin_right = 28.0
	box.content_margin_bottom = 8.0
	return box


func _frame_style() -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = FRAME_TEXTURE
	box.content_margin_left = 48.0
	box.content_margin_top = 36.0
	box.content_margin_right = 48.0
	box.content_margin_bottom = 34.0
	box.texture_margin_left = 28.0
	box.texture_margin_top = 28.0
	box.texture_margin_right = 28.0
	box.texture_margin_bottom = 28.0
	return box


func _panel_width() -> float:
	return 760.0 * _scale()


func _font_size(base: int) -> int:
	return int(round(float(base) * _scale()))


func _scale() -> float:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm == null:
		return 1.0
	return clampf(float(sm.get("text_scale")), 1.0, 1.35)


# ------------------------------------------------------------------ przyciski

func _on_credits_pressed() -> void:
	if not _credits_enabled() or _credits == null:
		return
	_result.visible = false
	_credits.visible = true
	if _credits_back != null:
		_credits_back.grab_focus()


func _on_credits_back() -> void:
	_credits.visible = false
	_result.visible = true
	if _credits_button.visible:
		_credits_button.grab_focus()
	else:
		_menu_button.grab_focus()


## Włącznik z CreditsData.ENABLED — false chowa przycisk NAPISY.
func _credits_enabled() -> bool:
	return CreditsData.ENABLED


func _on_menu_pressed() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var fade := get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		fade.call("fade_to_scene", MAIN_MENU)
		return
	if get_tree().change_scene_to_file(MAIN_MENU) != OK:
		push_error("EndingScreen: nie udało się wrócić do menu głównego.")

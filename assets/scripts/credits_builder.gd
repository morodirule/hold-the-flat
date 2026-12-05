class_name CreditsBuilder
extends RefCounted
## Buduje overlay „Napisy" w stylu SettingsOverlay (main_menu / pause_menu).
## make_overlay() zwraca Control z metadanymi:
##   overlay.get_meta("back_button") -> Button (WRÓĆ)
##   overlay.get_meta("first_focus") -> Control (do grab_focus)
## Treść z CreditsData.SECTIONS — edytuj tam, nie tutaj.

const DARK := Color(0.13, 0.1, 0.06)


static func make_overlay() -> Control:
	const Data := preload("res://assets/scripts/credits_data.gd")
	var overlay := Control.new()
	overlay.name = "CreditsOverlay"
	overlay.visible = false
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "CreditsPanel"
	panel.add_theme_stylebox_override("panel", _frame_stylebox())
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "CreditsVBox"
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var text_scale := _text_scale()

	var title := Label.new()
	title.name = "TitleLabel"
	title.text = str(Data.TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", DARK)
	title.add_theme_font_size_override("font_size", int(36 * text_scale))
	vbox.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.name = "CreditsScroll"
	scroll.custom_minimum_size = Vector2(560, 360)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	vbox.add_child(scroll)

	var sections := VBoxContainer.new()
	sections.name = "Sections"
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_theme_constant_override("separation", 12)
	scroll.add_child(sections)

	for section in Data.SECTIONS:
		var stitle := Label.new()
		stitle.text = str(section.get("title", ""))
		stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stitle.add_theme_color_override("font_color", DARK)
		stitle.add_theme_font_size_override("font_size", int(24 * text_scale))
		sections.add_child(stitle)
		for line in section.get("lines", []):
			var lab := Label.new()
			lab.text = str(line)
			lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lab.add_theme_color_override("font_color", DARK)
			lab.add_theme_font_size_override("font_size", int(20 * text_scale))
			sections.add_child(lab)

	var back := Button.new()
	back.name = "BackButton"
	back.text = "WRÓĆ"
	back.add_theme_font_size_override("font_size", int(22 * text_scale))
	back.add_theme_color_override("font_color", DARK)
	back.add_theme_color_override("font_focus_color", DARK)
	back.add_theme_color_override("font_pressed_color", Color(0.02, 0.01, 0.0))
	back.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.02))
	_apply_menu_button_style(back)
	vbox.add_child(back)

	overlay.set_meta("back_button", back)
	overlay.set_meta("first_focus", back)
	overlay.set_meta("scroll", scroll)
	return overlay


static func _text_scale() -> float:
	var root := Engine.get_main_loop()
	if root is SceneTree:
		var sm: Node = (root as SceneTree).root.get_node_or_null("/root/SettingsManager")
		if sm != null:
			return clampf(float(sm.get("text_scale")), 1.0, 1.5)
	return 1.0


static func _frame_stylebox() -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.content_margin_left = 40.0
	sb.content_margin_top = 30.0
	sb.content_margin_right = 40.0
	sb.content_margin_bottom = 30.0
	var tex: Texture2D = load("res://assets/ui/okno dialogowe.png")
	sb.texture = tex
	sb.texture_margin_left = 28.0
	sb.texture_margin_top = 28.0
	sb.texture_margin_right = 28.0
	sb.texture_margin_bottom = 28.0
	return sb


static func _apply_menu_button_style(button: Button) -> void:
	var normal := _menu_stylebox(Color(0.76, 0.71, 0.65, 1.0))
	var hover := _menu_stylebox(Color(0.9, 0.85, 0.79, 1.0))
	var pressed := _menu_stylebox(Color(0.6, 0.55, 0.49, 1.0))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("disabled", normal)


static func _menu_stylebox(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.16, 0.13, 0.1, 1.0)
	sb.set_border_width_all(2)
	sb.content_margin_left = 28.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 28.0
	sb.content_margin_bottom = 8.0
	return sb

class_name SettingsBuilder
extends RefCounted

static func build_into(vbox: VBoxContainer) -> void:
	var sm := _settings()
	if sm == null or not is_instance_valid(vbox):
		return
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 360)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	vbox.add_child(scroll)
	var sections := VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_theme_constant_override("separation", 6)
	scroll.add_child(sections)

	var lang := _add_section(sections, _label("Język", "Language"), true)
	_add_language_option(lang)

	var snd := _add_section(sections, _label("Dźwięk", "Audio"), true)
	_add_slider(snd, _label("Głośność", "Volume"), "volume", 0.0, 1.0, 0.01)
	_add_slider(snd, _label("Głośność efektów (SFX)", "Effects volume (SFX)"), "sfx_volume", 0.0, 1.0, 0.01)

	var img := _add_section(sections, _label("Obraz", "Video"))
	_add_slider(img, _label("Skala UI", "UI scale"), "ui_scale", 1.0, 1.5, 0.05)
	_add_slider(img, _label("Skala tekstu", "Text scale"), "text_scale", 1.0, 1.5, 0.05)
	_add_slider(img, _label("Jasność", "Brightness"), "brightness", 0.7, 1.3, 0.05)
	_add_check(img, _label("Wysoki kontrast", "High contrast"), "high_contrast")
	_add_check(img, _label("Prosty font, czytelny", "Plain font, legible"), "plain_font")

	var cam := _add_section(sections, _label("Kamera", "Camera"))
	_add_slider(cam, _label("Czułość myszy", "Mouse sensitivity"), "mouse_sensitivity", 0.0005, 0.005, 0.0001)
	_add_slider(cam, _label("Szybkość rozglądania padem", "Gamepad look speed"), "gamepad_look_speed", 0.5, 5.0, 0.1)
	_add_check(cam, _label("Odwróć oś Y", "Invert Y"), "invert_y")
	_add_slider(cam, _label("Pole widzenia — FOV", "Field of view — FOV"), "fov", 60.0, 90.0, 1.0)

	var dlg := _add_section(sections, _label("Dialogi i tekst", "Dialogs & text"))
	_add_speed_option(dlg)
	_add_check(dlg, _label("Auto-dalej w dialogach", "Auto-advance dialogs"), "auto_advance")
	_add_slider(dlg, _label("Auto-dalej: opóźnienie w sek.", "Auto-advance delay, sec."), "auto_advance_delay", 1.0, 8.0, 0.5)
	_add_check(dlg, _label("Przytrzymaj E zamiast klikać", "Hold E instead of clicking"), "hold_to_skip")

	var root := Engine.get_main_loop()
	if root is SceneTree:
		var loc := (root as SceneTree).root.get_node_or_null("/root/Localization")
		if loc != null and loc.has_method("refresh_ui"):
			loc.call("refresh_ui", vbox)


static func _add_section(parent: VBoxContainer, title: String, expanded: bool = false) -> VBoxContainer:
	var header := Button.new()
	header.toggle_mode = true
	header.button_pressed = expanded
	header.set_meta("loc_section_title", title)
	header.set_meta("loc_section_expanded", expanded)
	header.text = ("v  " if expanded else ">  ") + _tr(title)
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_theme_font_size_override("font_size", 22)
	header.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	header.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.02))
	header.add_theme_color_override("font_pressed_color", Color(0.02, 0.01, 0.0))
	header.add_theme_color_override("font_focus_color", Color(0.13, 0.1, 0.06))
	_apply_menu_button_style(header)
	header.toggled.connect(func(on: bool) -> void:
		header.set_meta("loc_section_expanded", on)
		header.text = ("v  " if on else ">  ") + _tr(str(header.get_meta("loc_section_title", title)))
	)
	parent.add_child(header)
	var body := VBoxContainer.new()
	body.visible = expanded
	body.add_theme_constant_override("separation", 8)
	parent.add_child(body)
	header.toggled.connect(func(on: bool) -> void:
		body.visible = on
		header.text = ("v  " if on else ">  ") + title
	)
	return body

static var _menu_styles_cache: Dictionary = {}

static func _apply_menu_button_style(button: Button) -> void:
	var st := _menu_styles()
	button.add_theme_stylebox_override("normal", st["normal"])
	button.add_theme_stylebox_override("hover", st["hover"])
	button.add_theme_stylebox_override("pressed", st["pressed"])
	button.add_theme_stylebox_override("focus", st["hover"])
	button.add_theme_stylebox_override("disabled", st["normal"])

static func _menu_styles() -> Dictionary:
	if _menu_styles_cache.is_empty():
		_menu_styles_cache["normal"] = _menu_stylebox(Color(0.76, 0.71, 0.65, 1.0))
		_menu_styles_cache["hover"] = _menu_stylebox(Color(0.9, 0.85, 0.79, 1.0))
		_menu_styles_cache["pressed"] = _menu_stylebox(Color(0.6, 0.55, 0.49, 1.0))
	return _menu_styles_cache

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

static func _settings() -> Node:
	var root := Engine.get_main_loop()
	if root is SceneTree:
		return (root as SceneTree).root.get_node_or_null("/root/SettingsManager")
	return null


static func _tr(text: String) -> String:
	var root := Engine.get_main_loop()
	if root is SceneTree:
		var loc := (root as SceneTree).root.get_node_or_null("/root/Localization")
		if loc != null and loc.has_method("t"):
			return str(loc.call("t", text))
	return text


static func _label(pl: String, _en: String) -> String:
	return pl

static func _add_slider(vbox: VBoxContainer, title: String, key: String, mn: float, mx: float, step: float) -> void:
	var sm := _settings()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var lab := Label.new()
	lab.text = title
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	lab.add_theme_font_size_override("font_size", 20)
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(lab)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(220, 30)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = mn
	slider.max_value = mx
	slider.step = step
	slider.value = float(sm.get(key))
	_style_slider(slider)
	var val := Label.new()
	val.custom_minimum_size = Vector2(64, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	val.add_theme_font_size_override("font_size", 20)
	val.text = _slider_text(slider.value, step)
	slider.value_changed.connect(func(v: float) -> void:
		sm.call("set_value", key, v)
		val.text = _slider_text(v, step)
	)
	row.add_child(slider)
	row.add_child(val)
	vbox.add_child(row)

static func _style_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.16, 0.13, 0.10, 1.0)
	track.set_corner_radius_all(6)
	track.content_margin_top = 7.0
	track.content_margin_bottom = 7.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.84, 0.28, 1.0)
	fill.set_corner_radius_all(6)
	fill.content_margin_top = 7.0
	fill.content_margin_bottom = 7.0
	fill.border_color = Color(0.16, 0.13, 0.10, 1.0)
	fill.set_border_width_all(1)
	var area := StyleBoxEmpty.new()
	slider.add_theme_stylebox_override("background", track)
	slider.add_theme_stylebox_override("fill", fill)
	slider.add_theme_stylebox_override("grabber_area", area)
	slider.add_theme_stylebox_override("grabber_area_highlight", area)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.draw_center = false
	focus.border_color = Color(0.05, 0.04, 0.02, 1.0)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(8)
	slider.add_theme_stylebox_override("focus", focus)
	slider.add_theme_icon_override("grabber", _make_grabber_texture(Color(1.0, 0.98, 0.94, 1.0), Color(0.10, 0.08, 0.05, 1.0), false))
	slider.add_theme_icon_override("grabber_highlight", _make_grabber_texture(Color(1.0, 0.84, 0.28, 1.0), Color(0.10, 0.08, 0.05, 1.0), true))
	slider.add_theme_icon_override("grabber_disabled", _make_grabber_texture(Color(0.55, 0.52, 0.47, 1.0), Color(0.10, 0.08, 0.05, 1.0), false))

static func _make_grabber_texture(base: Color, outline: Color, highlight: bool) -> ImageTexture:
	var size := 26
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(size, size) * 0.5
	var radius := float(size) * 0.5 - 1.0
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center)
			if d <= radius:
				img.set_pixel(x, y, base)
			if d > radius - 2.5:
				img.set_pixel(x, y, outline)
			if highlight and d <= radius - 6.0:
				img.set_pixel(x, y, Color(0.16, 0.13, 0.10, 1.0))
	return ImageTexture.create_from_image(img)

static func _slider_text(v: float, step: float) -> String:
	if step >= 0.005 and step < 0.02:
		return "%d%%" % int(round(v * 100.0))
	if step >= 1.0:
		return "%d" % int(round(v))
	if step >= 0.1:
		return "%.1f" % v
	if step >= 0.01:
		return "%.2f" % v
	return "%.4f" % v

static func _add_check(vbox: VBoxContainer, title: String, key: String) -> void:
	var sm := _settings()
	var check := CheckButton.new()
	check.text = title
	check.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	check.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.02))
	check.add_theme_color_override("font_pressed_color", Color(0.02, 0.01, 0.0))
	check.add_theme_color_override("font_focus_color", Color(0.13, 0.1, 0.06))
	check.add_theme_font_size_override("font_size", 20)
	check.set_pressed_no_signal(bool(sm.get(key)))
	check.toggled.connect(func(on: bool) -> void: sm.call("set_value", key, on))
	vbox.add_child(check)


static func _add_language_option(vbox: VBoxContainer) -> void:
	var sm := _settings()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var lab := Label.new()
	lab.text = _label("Język", "Language")
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	lab.add_theme_font_size_override("font_size", 20)
	row.add_child(lab)
	var opt := OptionButton.new()
	opt.add_item("Polski", 0)
	opt.add_item("English", 1)
	opt.add_theme_font_size_override("font_size", 20)
	opt.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	opt.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.02))
	opt.add_theme_color_override("font_pressed_color", Color(0.02, 0.01, 0.0))
	opt.add_theme_color_override("font_focus_color", Color(0.13, 0.1, 0.06))
	_apply_menu_button_style(opt)
	opt.selected = 1 if sm != null and str(sm.get("language")) == "en" else 0
	opt.item_selected.connect(func(idx: int) -> void:
		if sm != null:
			sm.call("set_value", "language", "en" if opt.get_item_id(idx) == 1 else "pl")
	)
	row.add_child(opt)
	vbox.add_child(row)


static func _add_speed_option(vbox: VBoxContainer) -> void:
	var sm := _settings()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var lab := Label.new()
	lab.text = _label("Tempo tekstu", "Text speed")
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	lab.add_theme_font_size_override("font_size", 20)
	row.add_child(lab)
	var opt := OptionButton.new()
	opt.add_item("Błyskawiczny", 0)
	opt.add_item("Wolny", 1)
	opt.add_item("Normalny", 2)
	opt.add_item("Szybki", 3)
	opt.add_theme_font_size_override("font_size", 20)
	opt.add_theme_color_override("font_color", Color(0.13, 0.1, 0.06))
	opt.add_theme_color_override("font_hover_color", Color(0.04, 0.03, 0.02))
	opt.add_theme_color_override("font_pressed_color", Color(0.02, 0.01, 0.0))
	opt.add_theme_color_override("font_focus_color", Color(0.13, 0.1, 0.06))
	_apply_menu_button_style(opt)
	opt.selected = int(sm.get("dialog_speed"))
	opt.item_selected.connect(func(idx: int) -> void: sm.call("set_value", "dialog_speed", opt.get_item_id(idx)))
	row.add_child(opt)
	vbox.add_child(row)

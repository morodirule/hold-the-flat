extends CanvasLayer
## Autoload: JournalOverlay (klawisz J / pad Y) — dziennik zadań, ekwipunek,
## historia dialogów, zasady gry i podsumowanie zapisu.
## Czysty kod (bez .tscn), CanvasLayer 80, PROCESS_ALWAYS (działa w pauzie).

var _panel: PanelContainer = null
var _body: RichTextLabel = null
var _open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 80
	_build()
	# Odświeżaj po zmianach stanu gry.
	for path in ["/root/TaskManager", "/root/InventoryManager", "/root/DialogManager", "/root/SaveManager"]:
		var n := get_node_or_null(path)
		if n == null:
			continue
		for sig in ["tasks_changed", "inventory_changed", "dialog_finished", "game_saved", "game_loaded"]:
			if n.has_signal(sig) and not n.is_connected(sig, _refresh):
				n.connect(sig, _refresh)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("journal"):
		toggle()
		get_viewport().set_input_as_handled()
	elif _open and event.is_action_pressed("ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	_open = not _open
	if is_instance_valid(_panel):
		_panel.visible = _open
	if _open:
		_refresh()
		_play_click()


func is_open() -> bool:
	return _open


func _refresh(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	if not _open or _body == null:
		return
	_body.text = _compose()


func _compose() -> String:
	var en := _is_en()
	var out: Array[String] = []
	out.append("[b]%s[/b]\n" % (_t("DZIENNIK — zadania, przedmioty, historia", "JOURNAL — quests, items, history")))
	var tm := get_node_or_null("/root/TaskManager")
	if tm != null and tm.has_method("get_tasks"):
		var tasks: Array = tm.call("get_tasks")
		if tasks.is_empty():
			out.append(_t("• Brak aktywnych zadań. Porozmawiaj z sąsiadem.", "• No active quests. Talk to the neighbour."))
		for t in tasks:
			var ready := bool(t.get("ready", false))
			var mark := "[X]" if ready else "[ ]"
			out.append("%s [b]%s[/b] — %s" % [mark, str(t.get("title", "?")), str(t.get("description", ""))])
			for o in t.get("objectives", []):
				var om := "[X]" if bool(o.get("done", false)) else "[ ]"
				out.append("   %s %s (%d/%d%s)" % [om, str(o.get("text", "")), int(o.get("current", 0)), int(o.get("amount", 1)), _t(", opcjonalne", ", optional") if bool(o.get("optional", false)) else ""])
		if tm.has_method("get_completed_tasks"):
			var done: Array = tm.call("get_completed_tasks")
			if not done.is_empty():
				out.append(_t("Ukończone: %d", "Completed: %d") % done.size())
	else:
		out.append(_t("• Brak danych zadań.", "• No quest data."))
	var im := get_node_or_null("/root/InventoryManager")
	if im != null and im.has_method("get_item_list"):
		var items: Array = im.call("get_item_list")
		out.append("")
		out.append("[b]%s[/b]" % _t("Ekwipunek:", "Inventory:"))
		if items.is_empty():
			out.append(_t("• Pusto.", "• Empty."))
		for it in items:
			out.append("• %s ×%d" % [str(it.get("name", it.get("id", "?"))), int(it.get("count", 1))])
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var hist: Array = dm.get("history")
		out.append("")
		out.append("[b]%s[/b]" % _t("Historia dialogów (ostatnie):", "Dialog history (recent):"))
		if hist.is_empty():
			out.append(_t("• Brak wpisów.", "• No entries yet."))
		for h in hist.slice(maxi(0, hist.size() - 8)):
			var sp := str(h.get("speaker", ""))
			var tx := str(h.get("text", "")).substr(0, 120)
			var prefix := ""
			if sp != "":
				prefix = "%s: " % sp
			out.append("• %s%s" % [prefix, tx])
	out.append("")
	out.append("[b]%s[/b]" % _t("Zasady:", "Rules:"))
	out.append(_t("• 1 sklep / dzień (mapa DWÓR).", "• 1 shop / day (DWÓR map)."))
	out.append(_t("• E / Spacja / klik / pad A — dalej; 1-4 / strzałki — wybory; J — dziennik.", "• E / Space / click / pad A — advance; 1-4 / arrows — choices; J — journal."))
	var sv := get_node_or_null("/root/SaveManager")
	if sv != null and sv.has_method("save_summary"):
		out.append("")
		out.append("[b]%s[/b]" % _t("Zapis:", "Save:"))
		out.append(str(sv.call("save_summary")))
	out.append("")
	out.append(_t("[J / Y / Esc] — zamknij", "[J / Y / Esc] — close"))
	return "\n".join(out)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -430.0
	_panel.offset_right = 430.0
	_panel.offset_top = -300.0
	_panel.offset_bottom = 300.0
	_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.04, 0.03, 0.96)
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(0.93, 0.78, 0.42)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	_panel.add_theme_stylebox_override("panel", sb)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(scroll)
	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.fit_content = false
	_body.scroll_active = true
	_body.custom_minimum_size = Vector2(800, 560)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", 19)
	_body.add_theme_font_size_override("bold_font_size", 20)
	_body.add_theme_color_override("default_color", Color(0.94, 0.9, 0.78))
	scroll.add_child(_body)
	add_child(_panel)


func _play_click() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_ui_click"):
		am.call("play_ui_click")


func _is_en() -> bool:
	var sm := get_node_or_null("/root/SettingsManager")
	return sm != null and str(sm.get("language")) == "en"


func _t(pl: String, en: String) -> String:
	return en if _is_en() else pl

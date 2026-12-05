extends CanvasLayer
## Autoload: DebugOverlay — panel diagnostyczny (F3).
##
## Pokazuje CAŁY stan gry w jednym miejscu (tylko do odczytu):
##   PRZEGLĄD    — silnik, scena, liczniki, skrót do najważniejszych stanów,
##   KAMPANIA    — dzień, faza, godziny, panika/zaufanie/infekcja, alert RCB,
##   ZADANIA     — aktywne i ukończone zadania, cele, wymagania, odblokowania,
##   EKWIPUNEK   — wszystkie przedmioty z licznikami,
##   DIALOG      — aktywny dialog/linia/wybory, prompt, historia,
##   FLAGI       — pełna tabela DialogManager.flags (zadania + itemy + kampania),
##   GRACZ       — pozycja, obrót, prędkość, blokady, telefon, latarka, kamera,
##   SCENA       — drzewo sceny, grupy, autoloady, ShopManager, zapis,
##   USTAWIENIA  — SettingsManager, bus audio, okno, tryb myszy.
##
## Sterowanie: F3 otwiera/zamyka. Panel działa też w pauzie i w trakcie dialogu.
## Żeby móc klikać zakładki, na czas otwarcia panel blokuje wejście gracza
## (input_locked) i pokazuje kursor; po zamknięciu przywraca normalny stan.
##
## Zakładki budowane są w kodzie (jak shop_interior.gd / settings_builder.gd),
## więc panel nie wymaga własnej sceny .tscn — jest autoloadem-sceną z jednego
## pliku. Wszystkie odczyty przechodzą przez get_node_or_null + has_method,
## więc brak menedżera nigdy nie wywala panelu (np. w menu głównym).

const TOGGLE_KEY := KEY_F3

const REFRESH_INTERVAL := 0.15
const PANEL_WIDTH := 760.0
const FONT_SIZE := 14

const C_ACCENT := "#ffc857"
const C_KEY := "#8fb0d8"
const C_TEXT := "#e8e8e8"
const C_SUB := "#c3ccd6"
const C_MUTED := "#7c8794"
const C_OK := "#7fd97f"
const C_BAD := "#e08a8a"

const TABS := [
	["PRZEGLĄD", "_tab_overview"],
	["KAMPANIA", "_tab_campaign"],
	["ZADANIA", "_tab_tasks"],
	["EKWIPUNEK", "_tab_inventory"],
	["DIALOG", "_tab_dialog"],
	["FLAGI", "_tab_flags"],
	["GRACZ", "_tab_player"],
	["SCENA", "_tab_scene"],
	["USTAWIENIA", "_tab_settings"],
]

const AUTOLOADS := [
	"SettingsManager",
	"DialogManager",
	"TaskManager",
	"InventoryManager",
	"CampaignManager",
	"AudioManager",
	"SaveManager",
]

# Statyczne zmienne ShopManagera (visited_shop_today / visited_day) czytamy
# przez klasę skryptu, bo ShopManager jest węzłem sceny, nie autoloadem.
const SHOP_SCRIPT := preload("res://assets/scripts/shop_manager.gd")

var _root: Control = null
var _panel: PanelContainer = null
var _tabs: TabContainer = null
var _tab_labels: Array[RichTextLabel] = []
var _footer_label: Label = null
var _stats_label: Label = null
var _mono_font: SystemFont = null

var _refresh_accum: float = 0.0
var _current_tab_text: String = ""
var _footer_note: String = ""
var _footer_note_until: int = 0
var _start_ticks: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_start_ticks = Time.get_ticks_msec()
	_build_ui()
	visible = false


func _process(delta: float) -> void:
	if not visible:
		return
	_hold_player_input()
	_refresh_accum += delta
	if _refresh_accum >= REFRESH_INTERVAL:
		_refresh_accum = 0.0
		_refresh()
		_update_footer()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == TOGGLE_KEY or key.physical_keycode == TOGGLE_KEY:
		toggle()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ otwieranie

func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if visible:
		return
	visible = true
	_refresh_accum = 0.0
	_hold_player_input()
	_refresh_all()
	_update_footer()


func close() -> void:
	if not visible:
		return
	visible = false
	var dialog_active := _dialog_active()
	var paused := get_tree().paused
	for player in get_tree().get_nodes_in_group("player"):
		if "input_locked" in player:
			player.set("input_locked", dialog_active or paused)
	if dialog_active or paused or get_tree().get_nodes_in_group("player").is_empty():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Panel jest otwarty → gracz nie łapie myszy z powrotem (player.gd wymusza
## MOUSE_MODE_CAPTURED w _process) i nie chodzi, a kursor służy do klikania.
func _hold_player_input() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for player in get_tree().get_nodes_in_group("player"):
		if "input_locked" in player and not bool(player.get("input_locked")):
			player.set("input_locked", true)


func _dialog_active() -> bool:
	var dm := get_node_or_null("/root/DialogManager")
	return dm != null and bool(dm.get("is_active"))


# ------------------------------------------------------------------ budowa UI

func _build_ui() -> void:
	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(
		["DejaVu Sans Mono", "Liberation Mono", "Consolas", "Monospace"]
	)
	_mono_font.allow_system_fallback = true

	_root = Control.new()
	_root.name = "DebugRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.name = "DebugPanel"
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -PANEL_WIDTH
	_panel.offset_top = 16.0
	_panel.offset_right = -16.0
	_panel.offset_bottom = -16.0
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_root.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	_build_header(box)
	_build_tabs(box)
	_build_footer(box)


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	parent.add_child(header)

	var title := Label.new()
	title.text = "DEBUG · STAN GRY"
	title.add_theme_font_override("font", _mono_font)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(C_ACCENT))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var refresh := _small_button("ODŚWIEŻ")
	refresh.pressed.connect(_on_refresh_pressed)
	header.add_child(refresh)

	var copy := _small_button("KOPIUJ")
	copy.pressed.connect(_on_copy_pressed)
	header.add_child(copy)

	var close_button := _small_button("ZAMKNIJ (F3)")
	close_button.pressed.connect(close)
	header.add_child(close_button)


func _build_tabs(parent: VBoxContainer) -> void:
	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.custom_minimum_size = Vector2(0, 300)
	_tabs.add_theme_font_override("font", _mono_font)
	_tabs.add_theme_font_size_override("font_size", 12)
	parent.add_child(_tabs)

	for index in TABS.size():
		var label := RichTextLabel.new()
		label.name = "Tab%d" % index
		label.bbcode_enabled = true
		label.fit_content = false
		label.scroll_active = true
		label.selection_enabled = true
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_apply_text_theme(label)
		_tabs.add_child(label)
		_tabs.set_tab_title(index, str(TABS[index][0]))
		_tab_labels.append(label)

	# Sygnał podpinamy po zbudowaniu zakładek: TabContainer emituje
	# tab_changed przy dodawaniu pierwszego dziecka, gdy lista jest jeszcze pusta.
	_tabs.tab_changed.connect(_on_tab_changed)


func _build_footer(parent: VBoxContainer) -> void:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	parent.add_child(footer)

	_footer_label = Label.new()
	_footer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_label.add_theme_font_override("font", _mono_font)
	_footer_label.add_theme_font_size_override("font_size", 11)
	_footer_label.add_theme_color_override("font_color", Color(C_MUTED))
	footer.add_child(_footer_label)

	_stats_label = Label.new()
	_stats_label.add_theme_font_override("font", _mono_font)
	_stats_label.add_theme_font_size_override("font_size", 11)
	_stats_label.add_theme_color_override("font_color", Color(C_MUTED))
	footer.add_child(_stats_label)


func _small_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 26)
	button.add_theme_font_override("font", _mono_font)
	button.add_theme_font_size_override("font_size", 11)
	return button


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.047, 0.058, 0.95)
	style.border_color = Color(1.0, 0.784, 0.341, 0.6)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	return style


func _apply_text_theme(label: RichTextLabel) -> void:
	for font_key in ["normal_font", "bold_font", "italics_font", "mono_font"]:
		label.add_theme_font_override(font_key, _mono_font)
	for size_key in ["normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]:
		label.add_theme_font_size_override(size_key, FONT_SIZE)
	label.add_theme_color_override("default_color", Color(C_TEXT))
	label.add_theme_constant_override("line_separation", 2)


# ------------------------------------------------------------------ odświeżanie

func _on_tab_changed(_tab: int) -> void:
	_refresh()
	_update_footer()


func _on_refresh_pressed() -> void:
	_refresh()
	_flash_footer("Odświeżono.")
	_update_footer()


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(_current_tab_text)
	_flash_footer("Skopiowano zakładkę do schowka.")
	_update_footer()


func _refresh_all() -> void:
	for index in _tab_labels.size():
		_refresh_tab(index)


func _refresh() -> void:
	_refresh_tab(_tabs.current_tab)


func _refresh_tab(index: int) -> void:
	if index < 0 or index >= TABS.size():
		return
	var text: String = str(call(str(TABS[index][1]))).lstrip("\n")
	_set_tab_text(index, text)


func _set_tab_text(index: int, text: String) -> void:
	if index < 0 or index >= _tab_labels.size():
		return
	var label := _tab_labels[index]
	var scroll := label.get_v_scroll_bar()
	var scroll_value := scroll.value
	label.text = text
	scroll.value = scroll_value
	if index == _tabs.current_tab:
		_current_tab_text = text


func _update_footer() -> void:
	if _footer_label == null:
		return
	var note_active := _footer_note_until > Time.get_ticks_msec()
	_footer_label.text = _footer_note if note_active else "F3 zamyka · odświeżanie co %d ms" % int(REFRESH_INTERVAL * 1000.0)
	if _stats_label != null:
		_stats_label.text = "FPS %d · węzły %d" % [
			int(Engine.get_frames_per_second()),
			get_tree().get_node_count(),
		]


func _flash_footer(text: String) -> void:
	_footer_note = text
	_footer_note_until = Time.get_ticks_msec() + 1500


# ------------------------------------------------------------------ ZAKŁADKA: przegląd

func _tab_overview() -> String:
	var out := _section("SILNIK")
	out += _row("Godot", str(Engine.get_version_info().get("string", "?")))
	out += _row("System", OS.get_name())
	out += _row("FPS", int(Engine.get_frames_per_second()))
	out += _row("Klatka", "%s ms" % _num(get_process_delta_time() * 1000.0))
	out += _row("Węzły", get_tree().get_node_count())
	out += _row("Pamięć", "%s MB" % _num(float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0))
	out += _row("Czas działania", _uptime_text())
	out += _row("Pauza", get_tree().paused)
	out += _row("Time scale", Engine.time_scale)

	var scene := get_tree().current_scene
	out += _section("SCENA")
	out += _row("Ścieżka", scene.scene_file_path if scene != null else "(brak)")
	out += _row("Korzeń", scene.name if scene != null else "—")

	out += _section("POSTĘP")
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null:
		out += _row("Dzień", "%d / 3" % int(cm.get("day")))
		out += _row("Faza", cm.get("phase"))
		out += _row("Godziny", "%d h" % int(ceil(float(cm.get("hours_left")))))
		out += _row("Panika", _progress(float(cm.get("panic")), 100.0))
		out += _row("Zaufanie", _progress(float(cm.get("trust")), 100.0))
		out += _row("Ryzyko infekcji", _progress(float(cm.get("infection_risk")), 100.0))
	else:
		out += _muted("Brak CampaignManagera.")

	var tm := get_node_or_null("/root/TaskManager")
	if tm != null:
		var active: Variant = tm.call("get_tasks") if tm.has_method("get_tasks") else []
		var done: Variant = tm.call("get_completed_tasks") if tm.has_method("get_completed_tasks") else []
		out += _row("Zadania aktywne", (active as Array).size() if typeof(active) == TYPE_ARRAY else "?")
		out += _row("Zadania ukończone", (done as Array).size() if typeof(done) == TYPE_ARRAY else "?")
		out += _row("Gwiazdki", tm.call("get_total_stars") if tm.has_method("get_total_stars") else "?")
	else:
		out += _muted("Brak TaskManagera.")

	var im := get_node_or_null("/root/InventoryManager")
	if im != null:
		var items: Variant = im.get("items")
		out += _row("Ekwipunek", "%d pozycji" % ((items as Dictionary).size() if typeof(items) == TYPE_DICTIONARY else 0))
	else:
		out += _muted("Brak InventoryManagera.")

	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		out += _row("Dialog aktywny", dm.get("is_active"))
		if bool(dm.get("is_active")):
			out += _row("  dialog / linia", "%s / %s" % [dm.get("_dialog_id"), dm.get("_current_line_id")])
		out += _row("Flagi", _flags().size())

	var players := get_tree().get_nodes_in_group("player")
	out += _row("Gracz", "%d instancji" % players.size())
	if not players.is_empty() and players[0] is Node3D:
		out += _row("  pozycja", _vec3((players[0] as Node3D).global_position))

	var sm := get_node_or_null("/root/SaveManager")
	out += _row("Zapis istnieje", sm.call("has_save") if sm != null and sm.has_method("has_save") else "brak")
	return out


# ------------------------------------------------------------------ ZAKŁADKA: kampania

func _tab_campaign() -> String:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return _missing("CampaignManager")

	var total_days: Variant = cm.get("TOTAL_DAYS")
	if typeof(total_days) != TYPE_INT:
		total_days = 3
	var start_hours: Variant = cm.get("START_HOURS")
	if typeof(start_hours) != TYPE_INT and typeof(start_hours) != TYPE_FLOAT:
		start_hours = 72.0

	var out := _section("KAMPANIA")
	out += _row("Dzień", "%d / %d" % [int(cm.get("day")), int(total_days)])
	out += _row("Faza", cm.get("phase"))
	out += _row("Godziny", "%d h / %d h" % [int(ceil(float(cm.get("hours_left")))), int(start_hours)])
	out += _row("Panika", _progress(float(cm.get("panic")), 100.0))
	out += _row("Zaufanie", _progress(float(cm.get("trust")), 100.0))
	out += _row("Ryzyko infekcji", _progress(float(cm.get("infection_risk")), 100.0))
	out += _row("Zakończona", cm.call("is_finished") if cm.has_method("is_finished") else cm.get("_finished"))
	out += _row("Zakończenie", cm.get("ending_id"))
	out += _row("Alert RCB", cm.get("rcb_message"))

	out += _section("FLAGI KAMPANII (DialogManager.flags)")
	var flags := _flags()
	for key in [
		"campaign_day", "campaign_phase", "campaign_hours_left", "campaign_panic",
		"campaign_trust", "campaign_infection", "campaign_finished", "campaign_ending",
		"campaign_rcb",
	]:
		out += _row(str(key), flags.get(key, "—"))

	out += _section("FAZY DOSTĘPNE")
	var phases: Variant = cm.get("PHASES")
	if typeof(phases) != TYPE_ARRAY:
		phases = ["morning", "reception", "expedition", "evening", "night"]
	out += _row("Lista", _arr_text(phases))
	return out


# ------------------------------------------------------------------ ZAKŁADKA: zadania

func _tab_tasks() -> String:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return _missing("TaskManager")

	var active: Array = []
	if tm.has_method("get_tasks"):
		var value: Variant = tm.call("get_tasks")
		if typeof(value) == TYPE_ARRAY:
			active = value
	var completed: Array = []
	if tm.has_method("get_completed_tasks"):
		var value: Variant = tm.call("get_completed_tasks")
		if typeof(value) == TYPE_ARRAY:
			completed = value
	var definitions: Variant = tm.get("_definitions")

	var out := _section("PODSUMOWANIE")
	out += _row("Katalog", (definitions as Array).size() if typeof(definitions) == TYPE_ARRAY else "?")
	out += _row("Aktywne", active.size())
	out += _row("Ukończone", completed.size())
	out += _row("Gwiazdki", tm.call("get_total_stars") if tm.has_method("get_total_stars") else "?")
	out += _row("GiveQuest wykorzystany", tm.get("_granted_this_dialog"))

	if active.is_empty():
		out += "\n" + _muted("Brak aktywnych zadań.")
	else:
		out += _section("AKTYWNE")
		for entry in active:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var task: Dictionary = entry
			var task_id := str(task.get("id", "?"))
			out += "\n[color=%s]%s[/color]  [color=%s](dialog: %s)[/color]\n" % [
				C_ACCENT, _esc(task_id), C_MUTED, _esc(str(task.get("dialog_id", ""))),
			]
			out += "  [color=%s]%s[/color]\n" % [C_TEXT, _esc(str(task.get("title", "")))]
			out += "  [color=%s]priorytet %s · sztuki %s · gwiazdki %s · gotowe: %s[/color]\n" % [
				C_MUTED,
				_fmt(task.get("priority")),
				_fmt(task.get("count")),
				_fmt(task.get("stars")),
				_fmt(task.get("ready")),
			]
			for objective in task.get("objectives", []):
				if typeof(objective) != TYPE_DICTIONARY:
					continue
				var goal: Dictionary = objective
				var mark := "X" if bool(goal.get("done", false)) else " "
				var optional := " (opcjonalny)" if bool(goal.get("optional", false)) else ""
				out += "    [%s] %s  %s/%s%s\n" % [
					mark,
					_esc(str(goal.get("text", ""))),
					_fmt(goal.get("current")),
					_fmt(goal.get("amount")),
					_esc(optional),
				]
			out += _task_links(tm, task_id)

	if not completed.is_empty():
		out += _section("UKOŃCZONE")
		for entry in completed:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var task: Dictionary = entry
			out += "  [color=%s]%s[/color]  %s  [color=%s]gwiazdki: %s[/color]\n" % [
				C_OK,
				_esc(str(task.get("id", ""))),
				_esc(str(task.get("title", ""))),
				C_ACCENT,
				_fmt(task.get("stars")),
			]

	out += _section("FLAGI ZADAŃ")
	var flags := _flags()
	var task_flags := flags.keys().filter(func(key: Variant) -> bool: return str(key).begins_with("task_"))
	task_flags.sort()
	if task_flags.is_empty():
		out += _muted("(brak)")
	else:
		for key in task_flags:
			out += "  [color=%s]%s[/color] = %s\n" % [C_KEY, _esc(str(key)), _fmt(flags[key])]
	return out


func _task_links(tm: Node, task_id: String) -> String:
	if not tm.has_method("get_task_definition"):
		return ""
	var definition: Dictionary = tm.call("get_task_definition", task_id)
	if definition.is_empty():
		return ""
	var out := ""
	var requires: Variant = definition.get("requires", [])
	var unlocks: Variant = definition.get("unlocks", [])
	if typeof(requires) == TYPE_ARRAY and not (requires as Array).is_empty():
		out += "    [color=%s]wymaga:[/color] %s\n" % [C_MUTED, _esc(_arr_text(requires))]
	if typeof(unlocks) == TYPE_ARRAY and not (unlocks as Array).is_empty():
		out += "    [color=%s]odblokowuje:[/color] %s\n" % [C_MUTED, _esc(_arr_text(unlocks))]
	return out


# ------------------------------------------------------------------ ZAKŁADKA: ekwipunek

func _tab_inventory() -> String:
	var im := get_node_or_null("/root/InventoryManager")
	if im == null:
		return _missing("InventoryManager")

	var raw_items: Variant = im.get("items")
	var items: Dictionary = raw_items if typeof(raw_items) == TYPE_DICTIONARY else {}
	var raw_definitions: Variant = im.get("_definitions")
	var definitions: Dictionary = raw_definitions if typeof(raw_definitions) == TYPE_DICTIONARY else {}

	var list: Array = []
	if im.has_method("get_item_list"):
		var value: Variant = im.call("get_item_list")
		if typeof(value) == TYPE_ARRAY:
			list = value

	var total := 0
	for id in items.keys():
		total += int(items[id])

	var out := _section("EKWIPUNEK")
	out += _row("Pozycje", items.size())
	out += _row("Suma sztuk", total)
	out += _row("Katalog przedmiotów", definitions.size())

	if list.is_empty():
		out += "\n" + _muted("Pusto — gracz nic nie ma.")
	else:
		out += _section("PRZEDMIOTY")
		for entry in list:
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = entry
			out += "  [color=%s]%s[/color]  ×%s  [color=%s](%s)[/color]\n" % [
				C_TEXT,
				_esc(str(item.get("name", item.get("id", "?")))),
				_fmt(item.get("count")),
				C_MUTED,
				_esc(str(item.get("id", ""))),
			]
			var description := str(item.get("description", "")).strip_edges()
			if description != "":
				out += "      [color=%s]%s[/color]\n" % [C_MUTED, _esc(description)]

	var listed := {}
	for entry in list:
		if typeof(entry) == TYPE_DICTIONARY:
			listed[str(entry.get("id", ""))] = true
	var unlisted: Array[String] = []
	for id in items.keys():
		if not listed.has(str(id)):
			unlisted.append(str(id))
	if not unlisted.is_empty():
		out += _section("POZA KATALOGIEM / BEZ NAZWY")
		for id in unlisted:
			out += "  %s = %s\n" % [_esc(id), _fmt(items[id])]

	out += _section("FLAGI PRZEDMIOTÓW")
	var flags := _flags()
	var item_flags := flags.keys().filter(func(key: Variant) -> bool:
		var name := str(key)
		return name.begins_with("has_") or name.begins_with("count_")
	)
	item_flags.sort()
	if item_flags.is_empty():
		out += _muted("(brak)")
	else:
		for key in item_flags:
			out += "  [color=%s]%s[/color] = %s\n" % [C_KEY, _esc(str(key)), _fmt(flags[key])]
	return out


# ------------------------------------------------------------------ ZAKŁADKA: dialog

func _tab_dialog() -> String:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return _missing("DialogManager")

	var out := _section("DIALOG")
	out += _row("Aktywny", dm.get("is_active"))
	out += _row("Dialog", dm.get("_dialog_id"))
	out += _row("Bieżąca linia", dm.get("_current_line_id"))

	var raw_choices: Variant = dm.get("_current_choices")
	var choices: Array = raw_choices if typeof(raw_choices) == TYPE_ARRAY else []
	out += _row("Wybory", choices.size())
	var raw_ui: Variant = dm.get("ui")
	out += _row("UI zarejestrowane", raw_ui != null and is_instance_valid(raw_ui))
	out += _row("Prompt", dm.get("current_prompt_text"))

	var prompt_visible: Variant = dm.call("is_prompt_visible") if dm.has_method("is_prompt_visible") else "?"
	out += _row("Prompt widoczny", prompt_visible)
	out += _row("Prompt właściciel", _object_label(dm.get("current_prompt_owner")))
	out += _row("Flagi", _flags().size())
	out += _row("Historia", (dm.get("history") as Array).size() if typeof(dm.get("history")) == TYPE_ARRAY else "?")

	if not choices.is_empty():
		out += _section("WYBORY")
		for index in choices.size():
			var choice: Variant = choices[index]
			if typeof(choice) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = choice
			out += "  [color=%s]%d.[/color] %s" % [C_KEY, index + 1, _esc(str(row.get("text", "")))]
			var emit_name := str(row.get("emit", row.get("signal", "")))
			if emit_name != "":
				out += "  [color=%s]emit: %s[/color]" % [C_MUTED, _esc(emit_name)]
			out += "\n"

	out += _section("HISTORIA (ostatnie linie)")
	var raw_history: Variant = dm.get("history")
	var history: Array = raw_history if typeof(raw_history) == TYPE_ARRAY else []
	if history.is_empty():
		out += _muted("(brak)")
	else:
		var start := maxi(0, history.size() - 10)
		for index in range(start, history.size()):
			var entry: Variant = history[index]
			if typeof(entry) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = entry
			var speaker := str(row.get("speaker", "")).strip_edges()
			var text := str(row.get("text", "")).strip_edges()
			if speaker == "":
				speaker = "—"
			out += "  [color=%s]%s[/color]: %s\n" % [C_ACCENT, _esc(speaker), _esc(_ellipsis(text, 90))]
	return out


# ------------------------------------------------------------------ ZAKŁADKA: flagi

func _tab_flags() -> String:
	var flags := _flags()
	var out := _section("WSZYSTKIE FLAGI DIALOGÓW (%d)" % flags.size())
	if flags.is_empty():
		return out + _muted("(brak flag — nic się jeszcze nie wydarzyło)")

	var keys := flags.keys()
	keys.sort()
	for key in keys:
		out += "  [color=%s]%s[/color] = %s\n" % [C_KEY, _esc(str(key)), _fmt(flags[key])]
	return out


# ------------------------------------------------------------------ ZAKŁADKA: gracz

func _tab_player() -> String:
	var players := get_tree().get_nodes_in_group("player")
	var out := _section("WEJŚCIE")
	out += _row("Tryb myszy", _mouse_mode_name())
	out += _row("Pauza drzewa", get_tree().paused)
	out += _row("Time scale", Engine.time_scale)
	out += _row("Instancje gracza", players.size())

	if players.is_empty():
		return out + "\n" + _muted("Brak gracza (scena 2D/UI, np. dwór lub menu).")

	var player: Node = players[0]
	out += _section("GRACZ #0")
	out += _row("Węzeł", "%s (%s)" % [player.name, player.get_class()])
	out += _row("Scena", player.scene_file_path)

	if player is CollisionObject3D:
		out += _row("Collision layer", (player as CollisionObject3D).collision_layer)
		out += _row("Collision mask", (player as CollisionObject3D).collision_mask)
	if player is Node3D:
		var body := player as Node3D
		out += _row("Pozycja", _vec3(body.global_position))
		var rotation := body.global_rotation
		out += _row("Obrót (deg)", "%s, %s, %s" % [
			_num(rad_to_deg(rotation.x)),
			_num(rad_to_deg(rotation.y)),
			_num(rad_to_deg(rotation.z)),
		])
	if player is CharacterBody3D:
		var body := player as CharacterBody3D
		out += _row("Prędkość", _vec3(body.velocity))
		out += _row("Na podłodze", body.is_on_floor())
		out += _row("Pion", _num(body.velocity.y))

	out += _row("Input locked", _prop(player, "input_locked"))
	out += _row("Telefon otwarty", _prop(player, "phone_open"))
	out += _row("Invert Y", _prop(player, "invert_y"))
	out += _row("Czułość myszy", _prop(player, "mouse_sensitivity"))
	out += _row("Prędkość pada", _prop(player, "gamepad_look_speed"))

	var camera := player.get_node_or_null("Camera3D") as Camera3D
	if camera != null:
		out += _row("FOV", _num(camera.fov))
		out += _row("Pitch kamery", "%s°" % _num(rad_to_deg(camera.rotation.x)))
		out += _row("Kamera global", _vec3(camera.global_position))
		out += _row("Kamera current", camera.current)

	var light := player.get_node_or_null("SpotLight3D") as SpotLight3D
	if light != null:
		out += _row("Latarka", light.visible)

	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		out += _row("Dialog aktywny", dm.get("is_active"))
	return out


# ------------------------------------------------------------------ ZAKŁADKA: scena

func _tab_scene() -> String:
	var scene := get_tree().current_scene
	var out := _section("SCENA")
	out += _row("Ścieżka", scene.scene_file_path if scene != null else "(brak)")
	out += _row("Nazwa", scene.name if scene != null else "—")
	out += _row("Dzieci", scene.get_child_count() if scene != null else 0)
	if scene != null:
		for child in scene.get_children():
			out += "  · [color=%s]%s[/color] [color=%s](%s)%s[/color]\n" % [
				C_SUB,
				_esc(str(child.name)),
				C_MUTED,
				child.get_class(),
				_esc(_visibility_suffix(child)),
			]

	out += _section("GRUPY")
	for group in ["player", "fade_overlay", "retro_ntsc"]:
		out += _row(str(group), get_tree().get_nodes_in_group(str(group)).size())

	out += _section("OBIEKTY INTERAKTYWNE")
	var interactables: Array[Node] = []
	if scene != null:
		_collect_interactables(scene, interactables)
	if interactables.is_empty():
		out += _muted("(brak — drzwi, strefy dialogów i przedmioty)")
	else:
		for node in interactables:
			out += _interactable_line(node)

	out += _section("AUTOLOADY")
	for autoload_name in AUTOLOADS:
		out += _row(str(autoload_name), get_node_or_null("/root/%s" % autoload_name) != null)

	out += _section("SHOPMANAGER")
	out += _shop_state(scene)

	out += _section("ZAPIS")
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null:
		out += _muted("Brak SaveManagera.")
	else:
		out += _row("Plik istnieje", sm.call("has_save") if sm.has_method("has_save") else "?")
		if sm.has_method("save_summary"):
			out += _row("Podsumowanie", sm.call("save_summary"))
	return out


func _collect_interactables(node: Node, out: Array[Node]) -> void:
	for child in node.get_children():
		if _is_interactable(child):
			out.append(child)
		_collect_interactables(child, out)


## Drzwi, strefy dialogów i podnoszone przedmioty mają własny stan w scenie
## (_used / _taken / is_open / player_in_range) — to też jest stan gry.
func _is_interactable(node: Node) -> bool:
	return "_used" in node or "_taken" in node or "is_open" in node


func _interactable_line(node: Node) -> String:
	var parts: Array[String] = []
	if "item_id" in node:
		var item_count: Variant = node.get("item_count")
		if typeof(item_count) != TYPE_INT:
			item_count = 1
		parts.append("item: %s ×%d" % [str(node.get("item_id")), int(item_count)])
	if "dialog_id" in node:
		var dialog_id := str(node.get("dialog_id"))
		if dialog_id != "":
			parts.append("dialog: %s" % dialog_id)
	if "_used" in node:
		parts.append("użyty: " + ("tak" if bool(node.get("_used")) else "nie"))
	if "_taken" in node:
		parts.append("wzięty: " + ("tak" if bool(node.get("_taken")) else "nie"))
	if "is_open" in node:
		parts.append("otwarty: " + ("tak" if bool(node.get("is_open")) else "nie"))
	if "player_in_range" in node:
		parts.append("gracz w zasięgu: " + ("tak" if bool(node.get("player_in_range")) else "nie"))
	if "_player_in_range" in node:
		parts.append("gracz w zasięgu: " + ("tak" if bool(node.get("_player_in_range")) else "nie"))
	if "one_shot" in node:
		parts.append("one_shot: " + ("tak" if bool(node.get("one_shot")) else "nie"))
	var detail := ", ".join(parts) if not parts.is_empty() else "—"
	return "  · [color=%s]%s[/color] [color=%s](%s)[/color]\n      [color=%s]%s[/color]\n" % [
		C_SUB,
		_esc(str(node.name)),
		C_MUTED,
		node.get_class(),
		C_MUTED,
		_esc(detail),
	]


func _shop_state(scene: Node) -> String:
	var out := ""
	out += _row("visited_shop_today", SHOP_SCRIPT.visited_shop_today)
	out += _row("visited_day", SHOP_SCRIPT.visited_day)
	out += _row("claimed_items", SHOP_SCRIPT.claimed_items)
	var shop: Node = null
	if scene != null:
		shop = scene.find_child("ShopManager", true, false)
	out += _row("Węzeł w scenie", shop != null)
	if shop != null:
		out += _row("current_day", shop.get("current_day"))
		for shop_id in SHOP_SCRIPT.SHOPS.keys():
			var reason := ""
			if shop.has_method("get_block_reason"):
				reason = str(shop.call("get_block_reason", str(shop_id)))
			out += _row("  " + str(shop_id), "można wejść" if reason == "" else "blokada: " + reason)
	return out


func _visibility_suffix(node: Node) -> String:
	if node is CanvasItem:
		return " · widoczny: %s" % ("tak" if (node as CanvasItem).visible else "nie")
	if node is Node3D:
		return " · widoczny: %s" % ("tak" if (node as Node3D).visible else "nie")
	return ""


# ------------------------------------------------------------------ ZAKŁADKA: ustawienia

func _tab_settings() -> String:
	var out := _section("USTAWIENIA (SettingsManager)")
	var sm := get_node_or_null("/root/SettingsManager")
	if sm == null:
		out += _muted("Brak SettingsManagera.")
	else:
		var raw_data: Variant = sm.get("_data")
		var data: Dictionary = raw_data if typeof(raw_data) == TYPE_DICTIONARY else {}
		var keys := data.keys()
		keys.sort()
		for key in keys:
			out += _row(str(key), data[key])

	out += _section("AUDIO (busy)")
	for index in AudioServer.bus_count:
		var bus_name := AudioServer.get_bus_name(index)
		var volume := "%s dB" % _num(AudioServer.get_bus_volume_db(index))
		if AudioServer.is_bus_mute(index):
			volume += " · WYCISZONY"
		out += _row(bus_name, volume)

	out += _section("OKNO / WEJŚCIE")
	out += _row("Tryb okna", _window_mode_name())
	out += _row("Rozmiar okna", _vec2i(DisplayServer.window_get_size()))
	out += _row("Viewport", _vec2i(get_viewport().get_visible_rect().size))
	out += _row("Content scale", get_window().content_scale_factor)
	out += _row("Tryb myszy", _mouse_mode_name())
	return out


# ------------------------------------------------------------------ pomocnicze

func _section(title: String) -> String:
	return "\n[color=%s]── %s ──[/color]\n" % [C_ACCENT, _esc(title)]


func _row(key: String, value: Variant) -> String:
	return "[color=%s]%s[/color] %s\n" % [C_KEY, _esc(key).rpad(26), _fmt(value)]


func _muted(text: String) -> String:
	return "[color=%s]%s[/color]\n" % [C_MUTED, _esc(text)]


func _missing(name: String) -> String:
	return "[color=%s]Brak autoloada: %s[/color]\n" % [C_BAD, _esc(name)]


func _fmt(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "[color=%s]null[/color]" % C_MUTED
		TYPE_BOOL:
			if bool(value):
				return "[color=%s]true[/color]" % C_OK
			return "[color=%s]false[/color]" % C_BAD
		TYPE_INT:
			return "[color=%s]%d[/color]" % [C_TEXT, int(value)]
		TYPE_FLOAT:
			return "[color=%s]%s[/color]" % [C_TEXT, _num(float(value), 3)]
		TYPE_STRING:
			if str(value) == "":
				return "[color=%s](puste)[/color]" % C_MUTED
			return "[color=%s]%s[/color]" % [C_SUB, _esc(str(value))]
		TYPE_STRING_NAME:
			return "[color=%s]%s[/color]" % [C_SUB, _esc(str(value))]
		TYPE_VECTOR2:
			return "[color=%s]%s, %s[/color]" % [C_TEXT, _num((value as Vector2).x), _num((value as Vector2).y)]
		TYPE_VECTOR2I:
			var vector2 := value as Vector2i
			return "[color=%s]%d, %d[/color]" % [C_TEXT, vector2.x, vector2.y]
		TYPE_VECTOR3:
			return "[color=%s]%s[/color]" % [C_TEXT, _vec3(value as Vector3)]
		TYPE_COLOR:
			var color := value as Color
			return "[color=%s]#%s[/color]" % [
				C_TEXT,
				color.to_html(false),
			]
		TYPE_ARRAY, TYPE_DICTIONARY:
			return "[color=%s]%s[/color]" % [C_SUB, _esc(JSON.stringify(value, ""))]
	return "[color=%s]%s[/color]" % [C_SUB, _esc(str(value))]


func _esc(text: String) -> String:
	return text.replace("[", "[lb]")


func _num(value: float, decimals: int = 2) -> String:
	return String.num(value, decimals)


func _vec3(value: Vector3) -> String:
	return "%s, %s, %s" % [_num(value.x), _num(value.y), _num(value.z)]


func _vec2i(value: Vector2i) -> String:
	return "%d × %d" % [value.x, value.y]


func _progress(value: float, maximum: float) -> String:
	var ratio := 0.0
	if maximum > 0.0:
		ratio = clampf(value / maximum, 0.0, 1.0)
	var filled := int(round(ratio * 10.0))
	var bar := ""
	for index in 10:
		bar += "#" if index < filled else "-"
	return "[%s] %s / %s" % [bar, _num(value), _num(maximum)]


func _arr_text(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY:
		return str(value)
	var parts: Array[String] = []
	for item in (value as Array):
		parts.append(str(item))
	if parts.is_empty():
		return "(brak)"
	return ", ".join(parts)


func _ellipsis(text: String, limit: int) -> String:
	if text.length() <= limit:
		return text
	return text.substr(0, limit) + "…"


func _prop(object: Object, property: String) -> Variant:
	if object == null:
		return null
	if property in object:
		return object.get(property)
	return "—"


func _object_label(value: Variant) -> String:
	if value == null:
		return "(brak)"
	if value is Node and is_instance_valid(value):
		return (value as Node).get_path()
	return str(value)


func _uptime_text() -> String:
	var seconds := int((Time.get_ticks_msec() - _start_ticks) / 1000)
	return "%d:%02d:%02d" % [seconds / 3600, (seconds / 60) % 60, seconds % 60]


func _mouse_mode_name() -> String:
	match Input.mouse_mode:
		Input.MOUSE_MODE_VISIBLE:
			return "VISIBLE"
		Input.MOUSE_MODE_HIDDEN:
			return "HIDDEN"
		Input.MOUSE_MODE_CAPTURED:
			return "CAPTURED"
		Input.MOUSE_MODE_CONFINED:
			return "CONFINED"
		Input.MOUSE_MODE_CONFINED_HIDDEN:
			return "CONFINED_HIDDEN"
	return str(Input.mouse_mode)


func _window_mode_name() -> String:
	match DisplayServer.window_get_mode():
		DisplayServer.WINDOW_MODE_WINDOWED:
			return "WINDOWED"
		DisplayServer.WINDOW_MODE_MINIMIZED:
			return "MINIMIZED"
		DisplayServer.WINDOW_MODE_MAXIMIZED:
			return "MAXIMIZED"
		DisplayServer.WINDOW_MODE_FULLSCREEN:
			return "FULLSCREEN"
		DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			return "EXCLUSIVE_FULLSCREEN"
	return str(DisplayServer.window_get_mode())


func _flags() -> Dictionary:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return {}
	var value: Variant = dm.get("flags")
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	return value

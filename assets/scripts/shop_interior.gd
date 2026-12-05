extends Control
## 2D wnętrze sklepu (Sklep / Apteka / Stonka).
##
## Sceny: res://assets/scenes/levels/sklep_sklep.tscn,
##        sklep_apteka.tscn, sklep_stonka.tscn — każda ustawia tylko `shop_id`.
## Przedmioty na półce to instancje ItemPickup2D (klik / Enter / pad A),
## które dodają towar do InventoryManager. Powrót → mapa dworu.
##
## Uwaga: limit "1 sklep / dzień" nadal pilnuje ShopManager na mapie dworu.
## Ten ekran go nie powtarza — nie dubluj logiki dnia.

const BACK_SCENE := "res://assets/scenes/levels/dwor.tscn"
const ITEM_PICKUP_SCENE := "res://assets/scenes/prefabs/item_pickup_2d.tscn"
## Ikony towarów (patrz tools/generate_shop_assets.py).
const ITEM_ICON_DIR := "res://assets/items/icons/"
## ShopManager jest węzłem mapy dworu, więc stan dziennego łupu czytamy
## przez klasę skryptu (static vars), tak samo jak robi to debug_overlay.
const SHOP_SCRIPT := preload("res://assets/scripts/shop_manager.gd")

const SHOP_DATA: Dictionary = {
	"sklep": {
		"title": "SKLEP",
		"subtitle": "Spożywczy — weź, czego potrzebujesz.",
		"accent": Color(0.95, 0.78, 0.40),
		"interior": "res://assets/shops/wnetrze_sklep.png",
		"sign": "res://assets/mapa/sklep.png",
		"items": [
			{"id": "food", "count": 4},
			{"id": "water", "count": 4},
			{"id": "sugar_food", "count": 1},
			{"id": "toilet_paper", "count": 1},
		],
	},
	"apteka": {
		"title": "APTEKA",
		"subtitle": "Apteka — leki i środki opatrunkowe.",
		"accent": Color(0.55, 0.80, 0.90),
		"interior": "res://assets/shops/wnetrze_apteka.png",
		"sign": "res://assets/mapa/apteka.png",
		"items": [
			{"id": "heart_meds", "count": 1},
			{"id": "water", "count": 2},
			{"id": "insulin", "count": 1},
			{"id": "hearing_batteries", "count": 1},
			{"id": "pads", "count": 1},
		],
	},
	"stonka": {
		"title": "STONKA",
		"subtitle": "Second hand — gratownia (potrzebny łom).",
		"accent": Color(0.86, 0.62, 0.45),
		"interior": "res://assets/shops/wnetrze_stonka.png",
		"sign": "res://assets/mapa/stonka.png",
		"items": [
			{"id": "food", "count": 2},
			{"id": "water", "count": 2},
			{"id": "sugar_food", "count": 1},
			{"id": "pads", "count": 1},
			{"id": "hearing_batteries", "count": 1},
		],
	},
	"galeria": {
		"title": "GALERIA",
		"subtitle": "Galeria handlowa — wszystko w jednym miejscu.",
		"accent": Color(0.72, 0.62, 0.95),
		"interior": "res://assets/shops/wnetrze_galeria.png",
		"sign": "res://assets/mapa/galeria.png",
		"items": [
			{"id": "food", "count": 3},
			{"id": "water", "count": 3},
			{"id": "sugar_food", "count": 1},
			{"id": "fuel", "count": 1},
			{"id": "pads", "count": 1},
			{"id": "hearing_batteries", "count": 1},
		],
	},
}

## Id przedmiotu odblokowującego przeszukiwanie gratów w Stonce.
## Łom leży w piwnicy (game.md: maska, łom, krótkofalówki z piwnicy),
## więc gratownia wymaga wcześniejszego obrotu piwnicy.
const CROWBAR_ITEM_ID := "crowbar"

## Który sklep otworzyć — ustawiane w każdej scenie wnętrza.
@export var shop_id: String = "sklep"
## Dokąd wraca przycisk "Wróć".
@export var back_scene: String = BACK_SCENE

var _grid: GridContainer = null
var _inventory_body: RichTextLabel = null
var _feedback: Label = null
var _accent: Color = Color(0.95, 0.78, 0.40)


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	if _is_shelf_locked() and is_instance_valid(_feedback):
		_feedback.text = "Potrzebujesz łomu, żeby przeszukać gratownię."
	elif _is_shop_emptied_today() and is_instance_valid(_feedback):
		_feedback.text = "Półka pusta — dziś już tu byłeś. Wróć jutro."
	_refresh_inventory()
	_connect_inventory()
	await get_tree().process_frame
	if _grid != null and _grid.get_child_count() > 0 and _grid.get_child(0) is Control:
		(_grid.get_child(0) as Control).grab_focus()


func _exit_tree() -> void:
	# Wracamy do scen 3D (rozglądanie myszą); dwór ustawi to samo u siebie.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	# Bezpiecznik, gdyby scena nie miała PauseMenu (normalnie Esc pauzuje).
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ budowa UI

func _build_ui() -> void:
	var data: Dictionary = SHOP_DATA.get(shop_id, SHOP_DATA["sklep"])
	_accent = data.get("accent", _accent)

	# Tło: wspólna ilustracja wnętrza z szyldem, półkami i ladą.
	# Gdy grafiki brak (np. nowy sklep bez assetu), zostaje stary, płaski kolor.
	var background := ColorRect.new()
	background.color = Color(0.07, 0.065, 0.055, 1.0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var interior := _load_texture(str(data.get("interior", "")))
	if interior != null:
		var art := TextureRect.new()
		art.texture = interior
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)

		var tint := ColorRect.new()
		tint.color = Color(0.035, 0.030, 0.025, 0.30)
		tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tint)
	else:
		for i in range(1, 5):
			var shelf := ColorRect.new()
			shelf.color = Color(0.16, 0.13, 0.09, 0.45)
			shelf.anchor_left = 0.0
			shelf.anchor_right = 1.0
			shelf.anchor_top = float(i) / 5.0
			shelf.anchor_bottom = shelf.anchor_top + 0.004
			shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(shelf)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	# Pozostawiamy górny pas wolny, żeby szyld z ilustracji był czytelny.
	margin.add_theme_constant_override("margin_top", 290)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 16)
	margin.add_child(root_box)

	_build_body(root_box)
	_build_footer(root_box)


func _build_header(parent: VBoxContainer, data: Dictionary) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	parent.add_child(header)

	# Szyld sklepu (istniejące rysunki z assets/mapa).
	var sign_texture := _load_texture(str(data.get("sign", "")))
	if sign_texture != null:
		var sign_rect := TextureRect.new()
		sign_rect.texture = sign_texture
		sign_rect.custom_minimum_size = Vector2(92, 92)
		sign_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sign_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sign_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(sign_rect)

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 2)
	header.add_child(titles)

	var title := Label.new()
	title.text = str(data.get("title", "SKLEP"))
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", _accent)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	title.add_theme_constant_override("outline_size", 8)
	titles.add_child(title)

	var subtitle := Label.new()
	subtitle.text = str(data.get("subtitle", ""))
	subtitle.add_theme_font_size_override("font_size", 24)
	subtitle.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74))
	subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	subtitle.add_theme_constant_override("outline_size", 5)
	titles.add_child(subtitle)


func _build_body(parent: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	parent.add_child(body)

	# Lewa strona: półka z klikalnymi przedmiotami.
	var shelf_panel := PanelContainer.new()
	shelf_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shelf_panel.size_flags_stretch_ratio = 2.2
	shelf_panel.add_theme_stylebox_override("panel", _panel_style())
	body.add_child(shelf_panel)

	var shelf_margin := MarginContainer.new()
	shelf_margin.add_theme_constant_override("margin_left", 18)
	shelf_margin.add_theme_constant_override("margin_top", 14)
	shelf_margin.add_theme_constant_override("margin_right", 18)
	shelf_margin.add_theme_constant_override("margin_bottom", 14)
	shelf_panel.add_child(shelf_margin)

	var shelf_box := VBoxContainer.new()
	shelf_box.add_theme_constant_override("separation", 12)
	shelf_margin.add_child(shelf_box)

	var shelf_title := Label.new()
	shelf_title.text = "WEŹ Z PÓŁKI"
	shelf_title.add_theme_font_size_override("font_size", 20)
	shelf_title.add_theme_color_override("font_color", _accent)
	shelf_box.add_child(shelf_title)

	if _is_shelf_locked():
		shelf_title.text = "PÓŁKA — pusto"
		var locked_note := Label.new()
		locked_note.text = "Sterta gratów pod ścianą. Bez łomu nic tu nie wygrzebiesz…"
		locked_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		locked_note.add_theme_font_size_override("font_size", 20)
		locked_note.add_theme_color_override("font_color", Color(0.66, 0.62, 0.55))
		shelf_box.add_child(locked_note)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shelf_box.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_grid)

	_fill_grid()

	# Prawa strona: podgląd ekwipunku.
	var inventory_panel := PanelContainer.new()
	inventory_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_panel.size_flags_stretch_ratio = 1.0
	inventory_panel.custom_minimum_size = Vector2(400, 0)
	inventory_panel.add_theme_stylebox_override("panel", _checkout_style())
	body.add_child(inventory_panel)

	var inventory_margin := MarginContainer.new()
	inventory_margin.add_theme_constant_override("margin_left", 18)
	inventory_margin.add_theme_constant_override("margin_top", 14)
	inventory_margin.add_theme_constant_override("margin_right", 18)
	inventory_margin.add_theme_constant_override("margin_bottom", 14)
	inventory_panel.add_child(inventory_margin)

	var inventory_box := VBoxContainer.new()
	inventory_box.add_theme_constant_override("separation", 10)
	inventory_margin.add_child(inventory_box)

	var inventory_title := Label.new()
	inventory_title.text = "KASA — TWOJE PRZEDMIOTY"
	inventory_title.add_theme_font_size_override("font_size", 20)
	inventory_title.add_theme_color_override("font_color", Color(0.08, 0.10, 0.08))
	inventory_box.add_child(inventory_title)

	_inventory_body = RichTextLabel.new()
	_inventory_body.bbcode_enabled = true
	_inventory_body.scroll_active = true
	_inventory_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inventory_body.add_theme_font_size_override("normal_font_size", 22)
	_inventory_body.add_theme_color_override("default_color", Color(0.10, 0.12, 0.10))
	inventory_box.add_child(_inventory_body)

	var inventory_hint := Label.new()
	inventory_hint.text = "Podniesione rzeczy trafiają do ekwipunku."
	inventory_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inventory_hint.add_theme_font_size_override("font_size", 16)
	inventory_hint.add_theme_color_override("font_color", Color(0.22, 0.25, 0.21))
	inventory_box.add_child(inventory_hint)


func _build_footer(parent: VBoxContainer) -> void:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	parent.add_child(footer)

	var back_button := Button.new()
	back_button.text = "← Wróć na dwór"
	back_button.custom_minimum_size = Vector2(300, 52)
	back_button.add_theme_font_size_override("font_size", 24)
	back_button.pressed.connect(_on_back_pressed)
	footer.add_child(back_button)

	_feedback = Label.new()
	_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback.add_theme_font_size_override("font_size", 22)
	_feedback.add_theme_color_override("font_color", _accent)
	footer.add_child(_feedback)

	var hint := Label.new()
	hint.text = "Enter / A — weź · Esc — pauza"
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.66, 0.62, 0.55))
	footer.add_child(hint)


func _fill_grid() -> void:
	# Gratownia w Stonce: bez łomu półka jest pusta (patrz _is_shelf_locked).
	if _is_shelf_locked():
		return
	var pickup_scene := load(ITEM_PICKUP_SCENE) as PackedScene
	if pickup_scene == null:
		push_error("[ShopInterior] Nie mogę wczytać %s" % ITEM_PICKUP_SCENE)
		return
	var data: Dictionary = SHOP_DATA.get(shop_id, SHOP_DATA["sklep"])
	var entries: Array = data.get("items", [])
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var item_id := str(row.get("id", "")).strip_edges()
		if item_id == "":
			continue
		# Anti-farming: towar zabrany dziś nie odrasta po wyjściu/wejściu.
		# Pokazujemy go jako "wzięto" zamiast aktywnego przycisku.
		var already_taken := _is_claimed(item_id)
		# Bez statycznej adnotacji typu: prefab ma własny skrypt (ItemPickup2D),
		# a nazwa klasy może nie być jeszcze w cache przy pierwszym uruchomieniu.
		var pickup: Node = pickup_scene.instantiate()
		if pickup == null:
			continue
		pickup.set("item_id", item_id)
		pickup.set("item_count", maxi(int(row.get("count", 1)), 1))
		pickup.set("accent_color", _accent)
		if pickup is Control:
			(pickup as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pickup.connect("picked_up", _on_item_picked)
		_grid.add_child(pickup)
		if already_taken and pickup.has_method("mark_as_taken"):
			pickup.call("mark_as_taken")


## Gratownia w Stonce jest pusta, dopóki gracz nie ma łomu
## (nagroda ze sprzedawcy w dialogu stonka_dialog). Inne sklepy bez blokady.
func _is_shelf_locked() -> bool:
	if shop_id != "stonka":
		return false
	return not _player_has(CROWBAR_ITEM_ID)


## Dzień wg CampaignManagera (-1, gdy niedostępny).
func _today() -> int:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return -1
	var day_value: Variant = cm.get("day")
	if typeof(day_value) == TYPE_INT:
		return int(day_value)
	return -1


## Czy towar został już dziś zabrany (anti-farming między wizytami).
func _is_claimed(item_id: String) -> bool:
	return bool(SHOP_SCRIPT.is_claimed_static(shop_id, item_id, _today()))


## Próba oznaczenia towaru jako zabranego. False = już był zabrany dziś.
func _try_claim(item_id: String) -> bool:
	return bool(SHOP_SCRIPT.mark_claimed_static(shop_id, item_id, _today()))


## Czy cały asortyment sklepu jest dziś wyczerpany.
func _is_shop_emptied_today() -> bool:
	var data: Dictionary = SHOP_DATA.get(shop_id, {})
	var entries: Array = data.get("items", [])
	if entries.is_empty():
		return false
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var item_id := str((entry as Dictionary).get("id", "")).strip_edges()
		if item_id == "" or not _is_claimed(item_id):
			return false
	return true


func _player_has(item_id: String) -> bool:
	var inventory := get_node_or_null("/root/InventoryManager")
	if inventory == null or not inventory.has_method("has_item"):
		return false
	return bool(inventory.call("has_item", item_id))


func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _item_icon_path(item_id: String) -> String:
	if item_id == "":
		return ""
	var path := "%s%s.png" % [ITEM_ICON_DIR, item_id]
	return path if ResourceLoader.exists(path) else ""


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.07, 0.70)
	style.border_color = Color(_accent.r, _accent.g, _accent.b, 0.85)
	style.set_border_width_all(3)
	style.set_corner_radius_all(2)
	return style


func _checkout_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.64, 0.70, 0.64, 0.96)
	style.border_color = Color(0.04, 0.05, 0.04, 1.0)
	style.set_border_width_all(5)
	style.set_corner_radius_all(2)
	return style


# ------------------------------------------------------------------ ekwipunek / akcje

func _connect_inventory() -> void:
	var inventory := get_node_or_null("/root/InventoryManager")
	if inventory != null and inventory.has_signal("inventory_changed"):
		if not inventory.is_connected("inventory_changed", _on_inventory_changed):
			inventory.connect("inventory_changed", _on_inventory_changed)


func _on_inventory_changed(_item_id: String, _count: int) -> void:
	_refresh_inventory()


func _refresh_inventory() -> void:
	if _inventory_body == null:
		return
	var inventory := get_node_or_null("/root/InventoryManager")
	if inventory == null or not inventory.has_method("get_item_list"):
		_inventory_body.text = "[i]Brak ekwipunku.[/i]"
		return
	var items: Array = inventory.call("get_item_list")
	if items.is_empty():
		_inventory_body.text = "[i]Pusto. Weź coś z półki.[/i]"
		return
	var lines: Array[String] = []
	for item in items:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = item
		var display_name := str(row.get("name", row.get("id", "?")))
		var line := "[b]%s[/b]  ×%d" % [display_name, int(row.get("count", 1))]
		var icon_path := _item_icon_path(str(row.get("id", "")))
		if icon_path != "":
			line = "[img=26x26]%s[/img] %s" % [icon_path, line]
		lines.append(line)
	_inventory_body.text = "\n".join(lines)


func _on_item_picked(item_id: String, count: int) -> void:
	# Twardy bezpiecznik anti-farming: gdyby przycisk był mimo wszystko
	# aktywny (np. podwójny sygnał), cofamy drugie dodanie do ekwipunku.
	if not _try_claim(item_id):
		var inventory_undo := get_node_or_null("/root/InventoryManager")
		if inventory_undo != null and inventory_undo.has_method("remove"):
			inventory_undo.call("remove", item_id, count)
		if is_instance_valid(_feedback):
			_feedback.text = "Już dziś zabrano ten towar. Wróć jutro."
		_refresh_inventory()
		return
	var display_name := item_id
	var inventory := get_node_or_null("/root/InventoryManager")
	if inventory != null and inventory.has_method("get_definition"):
		var definition: Dictionary = inventory.call("get_definition", item_id)
		display_name = str(definition.get("name", item_id))
	if is_instance_valid(_feedback):
		if _is_shop_emptied_today():
			_feedback.text = "Wzięto: %s +%d (półka pusta na dziś)" % [display_name, count]
		else:
			_feedback.text = "Wzięto: %s +%d" % [display_name, count]
	_refresh_inventory()
	_try_complete_supply_tasks()


func _on_back_pressed() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_try_complete_supply_tasks()
	var fade := get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		fade.call("fade_to_scene", back_scene)
		return
	if get_tree().change_scene_to_file(back_scene) != OK:
		push_error("[ShopInterior] Nie mogę wrócić do sceny: %s" % back_scene)


## Po podniesieniu zapasów spróbuj domknąć zadania typu item (uzupełnij/paliwo).
func _try_complete_supply_tasks() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null or not tm.has_method("is_task_ready_to_complete"):
		return
	for tid in ["d1_uzupelnij", "d1_paliwo", "d1_antonina", "d1_julia", "d1_karolina"]:
		if bool(tm.call("is_task_ready_to_complete", tid)):
			tm.call("complete_task", tid)

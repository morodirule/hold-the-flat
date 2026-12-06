extends Control
## 2D wnętrze sklepu (Sklep / Apteka / Stonka / Galeria).
##
## Układ wierny przykładowi "sklep wnetrze przyklad.png":
## pełnoekranowe ręcznie rysowane tło z assets/sklepy (półki po lewej,
## lada z terminalem po prawej), towary jako sprite'y z assets/itemki
## leżące wprost na deskach (ItemPickup2D w shelf_mode), a na ladzie
## nazwa wybranego towaru + przycisk "Wziąć" (przycisk wziac.png).
##
## Sceny: res://assets/scenes/levels/sklep_sklep.tscn,
##        sklep_apteka.tscn, sklep_stonka.tscn, sklep_galeria.tscn —
##        każda ustawia tylko `shop_id`.
## Klik półki (klik / Enter / pad A) bierze towar do InventoryManager
## i ZOSTAJE w sklepie — można brać kolejne. Wychodzi się dopiero
## przyciskiem "Wziąć" (przycisk wziac.png) albo Esc: WEŹ to kasa /
## wyjście na dwór. Gdy nie ma czego wziąć (Stonka bez łomu, pusta
## półka), WEŹ po prostu wychodzi bez brania. Osobnego "Wróć" nie ma.
##
## Uwaga: limit "1 sklep / dzień" nadal pilnuje ShopManager na mapie dworu.
## Ten ekran go nie powtarza — nie dubluj logiki dnia.

const BACK_SCENE := "res://assets/scenes/levels/dwor.tscn"
const ITEM_PICKUP_SCENE := "res://assets/scenes/prefabs/item_pickup_2d.tscn"
## Ręcznie rysowane sprite'y towarów (patrz assets/itemki/ + przykład).
const ITEM_ART_DIR := "res://assets/itemki/"
## Zapasowe ikony dla towarów bez ręcznego sprite'a.
const ITEM_ICON_DIR := "res://assets/items/icons/"
## Przycisk "Wziąć" z przykładu.
const TAKE_BUTTON_TEXTURE := "res://assets/sklepy/przycisk wziac.png"
## ShopManager jest węzłem mapy dworu, więc stan dziennego łupu czytamy
## przez klasę skryptu (static vars), tak samo jak robi to debug_overlay.
const SHOP_SCRIPT := preload("res://assets/scripts/shop_manager.gd")

## Układ odniesienia: 1920×1080 (tła ze sklepy/ są w tym rozmiarze).
const REF_W := 1920.0
const REF_H := 1080.0

const SHOP_DATA: Dictionary = {
	"sklep": {
		"title": "SKLEP",
		"subtitle": "Spożywczy — weź, czego potrzebujesz.",
		"accent": Color(0.95, 0.78, 0.40),
		"interior": "res://assets/sklepy/spozywczy.png",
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
		"interior": "res://assets/sklepy/apteka wnetrze.png",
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
		"interior": "res://assets/sklepy/stonka.png",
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
		"interior": "res://assets/sklepy/galeria wnetrze.png",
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

## Ręczne sprite'y: item_id -> plik w assets/itemki/.
## sugar_food i toilet_paper nie mają ręcznego rysunku — spadają
## do ikon z assets/items/icons/.
const ITEM_ART_FILES: Dictionary = {
	"food": "chleb.png",
	"water": "woda.png",
	"heart_meds": "tabletki.png",
	"insulin": "insulina.png",
	"hearing_batteries": "bateria.png",
	"pads": "podpaski.png",
	"fuel": "paliwo.png",
}

## Rozmiar rysunku towaru na półce (px w układzie 1920×1080),
## zmierzony na przykładzie "sklep wnetrze przyklad.png".
const ITEM_DISPLAY_SIZE: Dictionary = {
	"insulin": Vector2(162, 182),
	"heart_meds": Vector2(159, 71),
	"food": Vector2(194, 93),
	"water": Vector2(210, 251),
	"hearing_batteries": Vector2(158, 87),
	"pads": Vector2(174, 177),
	"fuel": Vector2(180, 235),
	"sugar_food": Vector2(190, 145),
	"toilet_paper": Vector2(170, 155),
}

## Środki slotów (x) i linie desek (y) z tła-przykładu:
## górna deska ~y 630, dolna deska ~y 970.
const SHELF_SLOTS: Array = [
	Vector2(420, 630),
	Vector2(710, 630),
	Vector2(985, 630),
	Vector2(430, 970),
	Vector2(720, 970),
	Vector2(1040, 970),
]

## Napis z nazwą towaru na froncie lady (nad przyciskiem).
const COUNTER_LABEL_RECT := Rect2(1290, 750, 610, 140)
## Przycisk "Wziąć" na ladzie — pozycja zdjęta z przykładu (pixel w pixel).
const TAKE_BUTTON_RECT := Rect2(1373, 912, 479, 150)

## Id przedmiotu odblokowującego przeszukiwanie gratów w Stonce.
## Łom leży w piwnicy (game.md: maska, łom, krótkofalówki z piwnicy),
## więc gratownia wymaga wcześniejszego obrotu piwnicy.
const CROWBAR_ITEM_ID := "crowbar"

## Który sklep otworzyć — ustawiane w każdej scenie wnętrza.
@export var shop_id: String = "sklep"
## Dokąd wraca przycisk "Wróć".
@export var back_scene: String = BACK_SCENE

var _shelf_items: Array = []
var _selected: Node = null
var _counter_label: Label = null
var _take_button: TextureButton = null
var _feedback: Label = null
var _accent: Color = Color(0.95, 0.78, 0.40)
## Po wzięciu towaru (albo wyjściu) od razu wracamy na dwór — blokuje
## podwójny powrót, gdyby sygnał picked_up przyszedł dwa razy.
var _leaving: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	if _is_shelf_locked() and is_instance_valid(_feedback):
		_feedback.text = "Potrzebujesz łomu, żeby przeszukać gratownię."
	elif _is_shop_emptied_today() and is_instance_valid(_feedback):
		_feedback.text = "Półka pusta — dziś już tu byłeś. Wróć jutro."
	_refresh_counter()
	_connect_inventory()
	await get_tree().process_frame
	_focus_first()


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

	# Tło: pełnoekranowa ilustracja wnętrza z szyldem, półkami i ladą.
	var background := ColorRect.new()
	background.color = Color(0.07, 0.065, 0.055, 1.0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var interior := _load_texture(str(data.get("interior", "")))
	if interior == null:
		# Awaryjnie stare generowane tło, żeby nigdy nie było czerni.
		interior = _load_texture("res://assets/shops/wnetrze_%s.png" % shop_id)
	if interior != null:
		var art := TextureRect.new()
		art.texture = interior
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)

	var shelf_layer := Control.new()
	shelf_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shelf_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shelf_layer)
	_fill_shelf(shelf_layer)

	_build_counter()
	_build_chrome()


## Towary wprost na deskach — po jednym slocie na wpis z SHOP_DATA.
func _fill_shelf(layer: Control) -> void:
	# Gratownia w Stonce: bez łomu półka jest pusta (patrz _is_shelf_locked).
	if _is_shelf_locked():
		return
	var pickup_scene := load(ITEM_PICKUP_SCENE) as PackedScene
	if pickup_scene == null:
		push_error("[ShopInterior] Nie mogę wczytać %s" % ITEM_PICKUP_SCENE)
		return
	var data: Dictionary = SHOP_DATA.get(shop_id, SHOP_DATA["sklep"])
	var entries: Array = data.get("items", [])
	for i in range(entries.size()):
		var entry: Variant = entries[i]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var item_id := str(row.get("id", "")).strip_edges()
		if item_id == "":
			continue
		if i >= SHELF_SLOTS.size():
			push_warning("[ShopInterior] Za dużo towarów (%d) na 6 slotów półki." % entries.size())
			break
		var slot: Vector2 = SHELF_SLOTS[i]
		var display: Vector2 = ITEM_DISPLAY_SIZE.get(item_id, Vector2(200, 150))
		var rect := Rect2(slot.x - display.x * 0.5, slot.y - display.y, display.x, display.y)
		# Bez statycznej adnotacji typu: prefab ma własny skrypt (ItemPickup2D),
		# a nazwa klasy może nie być jeszcze w cache przy pierwszym uruchomieniu.
		var pickup: Node = pickup_scene.instantiate()
		if pickup == null:
			continue
		pickup.set("item_id", item_id)
		pickup.set("item_count", maxi(int(row.get("count", 1)), 1))
		pickup.set("accent_color", _accent)
		pickup.set("shelf_mode", true)
		pickup.set("show_description", false)
		var art := _resolve_shelf_art(item_id)
		if art != null:
			pickup.set("item_icon", art)
		_place_rect(pickup as Control, rect)
		layer.add_child(pickup)
		_shelf_items.append(pickup)
		pickup.connect("picked_up", _on_item_picked)
		# Anti-farming: towar zabrany dziś nie odrasta po wyjściu/wejściu.
		if _is_claimed(item_id) and pickup.has_method("mark_as_taken"):
			pickup.call("mark_as_taken")
		else:
			pickup.connect("pressed", _on_shelf_pressed.bind(pickup))
			if pickup.has_signal("focus_entered"):
				pickup.connect("focus_entered", _on_shelf_focused.bind(pickup))


## Leczka: nazwa towaru na froncie lady + przycisk "Wziąć".
## WEŹ kończy zakupy i wraca na dwór (towary bierze się klikiem w półkę,
## kilka pod rząd). Gdy nie ma czego wziąć (Stonka bez łomu, półka
## pusta), WEŹ po prostu wychodzi jak dawny "Wróć".
func _build_counter() -> void:
	_counter_label = Label.new()
	_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_counter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_counter_label.add_theme_font_size_override("font_size", 64)
	# Front lady jest jasny — czarny napis jak w przykładzie.
	_counter_label.add_theme_color_override("font_color", Color(0.09, 0.08, 0.07))
	_place_rect(_counter_label, COUNTER_LABEL_RECT)
	_counter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_counter_label)

	_take_button = TextureButton.new()
	var take_tex := _load_texture(TAKE_BUTTON_TEXTURE)
	if take_tex != null:
		_take_button.texture_normal = take_tex
		_take_button.texture_pressed = take_tex
		_take_button.texture_hover = take_tex
		_take_button.texture_focused = take_tex
		_take_button.texture_disabled = take_tex
	_take_button.set("expand_mode", 1) # EXPAND_IGNORE_SIZE — przez set(), bo stała enum różni się między wersjami
	_take_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_place_rect(_take_button, TAKE_BUTTON_RECT)
	_take_button.pressed.connect(_on_take_pressed)
	add_child(_take_button)


## Minimalny chrome, żeby nie zasłaniać ilustracji.
## Towary bierze się klikiem w półkę (zostajesz w sklepie),
## wychodzi się przyciskiem WEŹ na ladzie albo Esc.
func _build_chrome() -> void:
	_feedback = Label.new()
	_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback.add_theme_font_size_override("font_size", 22)
	_feedback.add_theme_color_override("font_color", Color(0.97, 0.94, 0.87))
	_feedback.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_feedback.add_theme_constant_override("outline_size", 6)
	_place_rect(_feedback, Rect2(32, 992, 900, 56))
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_feedback)

	var hint := Label.new()
	hint.text = "Klik / Enter — weź · WEŹ / Esc — wyjdź"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.92, 0.89, 0.82))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	hint.add_theme_constant_override("outline_size", 5)
	_place_rect(hint, Rect2(992, 992, 896, 56))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)


func _place_rect(c: Control, r: Rect2) -> void:
	if c == null:
		return
	c.anchor_left = r.position.x / REF_W
	c.anchor_top = r.position.y / REF_H
	c.anchor_right = r.end.x / REF_W
	c.anchor_bottom = r.end.y / REF_H
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


# ------------------------------------------------------------------ wybór / lada

func _on_shelf_focused(pickup: Node) -> void:
	if not is_instance_valid(pickup):
		return
	if bool(pickup.get("disabled")):
		return
	_select_pickup(pickup)


func _on_shelf_pressed(pickup: Node) -> void:
	if not is_instance_valid(pickup):
		return
	if bool(pickup.get("disabled")):
		return
	# Klik bierze towar, ale ZOSTAJESZ w sklepie (kolejne brania).
	# Wyjście dopiero przyciskiem WEŹ albo Esc.
	_select_pickup(pickup)
	if pickup.has_method("pick_up"):
		pickup.call("pick_up")


func _on_take_pressed() -> void:
	# WEŹ to kasa: kończy zakupy i wraca na dwór (nie dobiera towaru —
	# towary lądują w ekwipunku klikiem w półkę, kilka pod rząd).
	_on_back_pressed()


func _select_pickup(pickup: Node) -> void:
	_selected = pickup
	_refresh_counter()


func _refresh_counter() -> void:
	if _counter_label == null or _take_button == null:
		return
	# Posprzątaj martwe zaznaczenie (np. po wzięciu towaru).
	if is_instance_valid(_selected) and bool(_selected.get("disabled")):
		_selected = null
	if not is_instance_valid(_selected):
		_selected = _first_available_pickup()
	if not is_instance_valid(_selected):
		_counter_label.text = ""
		# Pusta lada: WEŹ dalej działa jako wyjście (jak dawny "Wróć").
		_take_button.disabled = false
		_take_button.modulate = Color(1, 1, 1, 1)
		return
	var display_name := str(_selected.get("item_id"))
	var inventory := get_node_or_null("/root/InventoryManager")
	if inventory != null and inventory.has_method("get_definition"):
		var definition: Dictionary = inventory.call("get_definition", str(_selected.get("item_id")))
		display_name = str(definition.get("name", display_name))
	_counter_label.text = display_name
	_take_button.disabled = false
	_take_button.modulate = Color(1, 1, 1, 1)


func _first_available_pickup() -> Node:
	for pickup in _shelf_items:
		if is_instance_valid(pickup) and not bool((pickup as Node).get("disabled")) and (pickup as CanvasItem).visible:
			return pickup
	return null


func _focus_first() -> void:
	var first := _first_available_pickup()
	if first != null and first is Control:
		_select_pickup(first)
		(first as Control).grab_focus()
	elif is_instance_valid(_take_button):
		_take_button.grab_focus()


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


## Najpierw ręczny sprite z assets/itemki, potem zapasowa ikona.
func _resolve_shelf_art(item_id: String) -> Texture2D:
	if item_id == "":
		return null
	var manual := str(ITEM_ART_FILES.get(item_id, ""))
	if manual != "":
		var art := _load_texture("%s%s" % [ITEM_ART_DIR, manual])
		if art != null:
			return art
	return _load_texture("%s%s.png" % [ITEM_ICON_DIR, item_id])


# ------------------------------------------------------------------ ekwipunek / akcje

func _connect_inventory() -> void:
	# Bez panelu ekwipunku nie ma nic do odświeżania, ale sygnał
	# utrzymujemy dla _try_complete_supply_tasks po dostawach.
	pass


func _on_inventory_changed(_item_id: String, _count: int) -> void:
	pass


func _on_item_picked(item_id: String, count: int) -> void:
	# Twardy bezpiecznik anti-farming: gdyby przycisk był mimo wszystko
	# aktywny (np. podwójny sygnał), cofamy drugie dodanie do ekwipunku.
	if not _try_claim(item_id):
		var inventory_undo := get_node_or_null("/root/InventoryManager")
		if inventory_undo != null and inventory_undo.has_method("remove"):
			inventory_undo.call("remove", item_id, count)
		if is_instance_valid(_feedback):
			_feedback.text = "Już dziś zabrano ten towar. Wróć jutro."
		_refresh_counter()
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
	_try_complete_supply_tasks()
	# Zostajesz w sklepie: odśwież ladę (następny towar) i przenieś focus,
	# żeby pad/klawiatura brały dalej bez klikania. Wyjście dopiero WEŹ/Esc.
	_refresh_counter()
	if is_instance_valid(_selected) and _selected is Control:
		(_selected as Control).grab_focus()
	elif is_instance_valid(_take_button):
		_take_button.grab_focus()


func _on_back_pressed() -> void:
	if _leaving:
		return
	_leaving = true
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
	for tid in ["d1_uzupelnij", "d1_paliwo", "d1_antonina", "d1_antonina_leki", "d1_julia", "d1_julia_pads", "d1_karolina", "d1_karolina_insulina", "d2_antonina_baterie", "d2_julia_woda", "d2_marek_insulina", "d2_dostawa", "d3_zapas"]:
		if bool(tm.call("is_task_ready_to_complete", tid)):
			tm.call("complete_task", tid)

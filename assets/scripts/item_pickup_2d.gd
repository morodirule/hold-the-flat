class_name ItemPickup2D
extends Button
## 2D wariant podnoszenia przedmiotu — używany w scenach 2D (sklepy).
##
## Kliknięcie (lub Enter / pad A, gdy przycisk ma focus) zabiera przedmiot
## do InventoryManager. Nazwa i opis domyślnie pochodzą z items.json.
## Wzorowane na 3D ItemPickup (res://assets/scripts/item_pickup.gd).

signal picked_up(item_id: String, count: int)

## Konwencja ikon: assets/items/icons/<item_id>.png (patrz tools/generate_shop_assets.py).
const ICON_DIR := "res://assets/items/icons/"
const ICON_SIZE := 76.0

## Id przedmiotu z items.json (np. "cukierek", "hearing_batteries").
@export var item_id: String = "cukierek"
## Ile sztuk daje jedno podniesienie.
@export var item_count: int = 1
## Nadpisania nazwy/opisu; puste = wartości z items.json.
@export var item_title: String = ""
@export var item_description: String = ""
## Po podniesieniu przycisk zostaje zablokowany (one_shot).
@export var one_shot: bool = true
## Czy pokazywać opis przedmiotu pod nazwą.
@export var show_description: bool = true
## Ikona towaru; puste = assets/items/icons/<item_id>.png (gdy istnieje).
@export var item_icon: Texture2D = null
## Kolor akcentu karty — sklepy ustawiają swój (patrz shop_interior.gd).
## W trybie półki (shelf_mode) przycisk jest przezroczystą ikoną towaru
## leżącą na półce — pasuje do tła z assets/sklepy (patrz przykład
## "sklep wnetrze przyklad.png"): brak karty, sam sprite + podświetlenie
## focus/hover. Kliknięcie wybiera towar (logikę dobierania wykonuje
## shop_interior.gd przez jawne pick_up()), wzięte znika z półki.
@export var accent_color: Color = Color(0.95, 0.78, 0.40)
## Tryb półki: przezroczyste tło, tylko sprite, brak tekstów.
## W tym trybie _on_pressed NIE podnosi sam — robi to sklep
## (najpierw wybór na ladę, potem przycisk "Wziąć").
@export var shelf_mode: bool = false

var _taken: bool = false
var _resolved_title: String = ""
var _resolved_description: String = ""
var _title_label: Label = null
var _description_label: Label = null
var _state_label: Label = null
var _icon_rect: TextureRect = null


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	if shelf_mode:
		custom_minimum_size = Vector2(120.0, 90.0)
	else:
		custom_minimum_size = Vector2(420.0, 128.0)
	_resolve_definition()
	_build_content()
	_apply_styles()
	pressed.connect(_on_pressed)


## Podnosi przedmiot; publiczne, żeby sceny mogły wołać to też z kodu.
func pick_up() -> void:
	if _taken and one_shot:
		return
	var inventory := get_node_or_null("/root/InventoryManager")
	if inventory == null or not inventory.has_method("add_item"):
		push_error("[ItemPickup2D] Brak autoload InventoryManager — nie mogę dodać '%s'." % item_id)
		return
	var amount := maxi(item_count, 1)
	inventory.call("add_item", item_id, amount)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_pickup"):
		audio.call("play_pickup")
	picked_up.emit(item_id, amount)
	if one_shot:
		_taken = true
		_mark_taken()


func is_taken() -> bool:
	return _taken


## Oznacza przycisk jako zabrany bez dodawania do ekwipunku.
## Używane przez wnętrza sklepów do pokazania łupu zgarniętego wcześniej
## tego samego dnia (anti-farming: półka nie odrasta po wyjściu/wejściu).
func mark_as_taken() -> void:
	_taken = true
	_mark_taken()


func get_display_name() -> String:
	return _resolved_title


# ------------------------------------------------------------------ wewnętrzne

func _resolve_definition() -> void:
	_resolved_title = item_title.strip_edges()
	_resolved_description = item_description.strip_edges()
	var inventory := get_node_or_null("/root/InventoryManager")
	if inventory != null and inventory.has_method("get_definition"):
		var definition: Dictionary = inventory.call("get_definition", item_id)
		if _resolved_title == "":
			_resolved_title = str(definition.get("name", "")).strip_edges()
		if _resolved_description == "":
			_resolved_description = str(definition.get("description", "")).strip_edges()
	if _resolved_title == "":
		_resolved_title = item_id
	if _resolved_description == "":
		_resolved_description = ""

	tooltip_text = _resolved_title if _resolved_description == "" else "%s — %s" % [_resolved_title, _resolved_description]


## Ikona z eksportu, a w razie braku — z konwencji assets/items/icons/<item_id>.png.
func _resolve_icon() -> Texture2D:
	if item_icon != null:
		return item_icon
	var path := "%s%s.png" % [ICON_DIR, item_id]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _build_content() -> void:
	if shelf_mode:
		_build_shelf_content()
		return
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 14)
	margin.add_child(content)

	var icon := _resolve_icon()
	if icon != null:
		_icon_rect = TextureRect.new()
		_icon_rect.texture = icon
		_icon_rect.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(_icon_rect)

	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	content.add_child(rows)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 10)
	rows.add_child(header)

	_title_label = Label.new()
	_title_label.text = _resolved_title
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.add_theme_color_override("font_color", Color(0.96, 0.93, 0.86))
	header.add_child(_title_label)

	_state_label = Label.new()
	_state_label.text = "×%d" % maxi(item_count, 1)
	_state_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state_label.add_theme_font_size_override("font_size", 22)
	_state_label.add_theme_color_override("font_color", accent_color)
	header.add_child(_state_label)

	if not show_description or _resolved_description == "":
		return

	_description_label = Label.new()
	_description_label.text = _resolved_description
	_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_description_label.add_theme_font_size_override("font_size", 16)
	_description_label.add_theme_color_override("font_color", Color(0.72, 0.69, 0.62))
	rows.add_child(_description_label)


func _apply_styles() -> void:
	if shelf_mode:
		_apply_shelf_styles()
		return
	var accent := accent_color
	var accent_dim := accent.darkened(0.35)
	add_theme_stylebox_override("normal", _make_style(Color(0.13, 0.12, 0.10, 1.0), accent_dim))
	add_theme_stylebox_override("hover", _make_style(Color(0.19, 0.17, 0.13, 1.0), accent))
	add_theme_stylebox_override("pressed", _make_style(Color(0.26, 0.21, 0.12, 1.0), accent.lightened(0.2)))
	add_theme_stylebox_override("disabled", _make_style(Color(0.10, 0.10, 0.09, 1.0), Color(0.25, 0.24, 0.20, 1.0)))
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = accent.lightened(0.15)
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(6)
	add_theme_stylebox_override("focus", focus)


func _make_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	return style


func _on_pressed() -> void:
	# W trybie półki kliknięcie tylko WYBIERA towar na ladę —
	# podniesienie wykonuje sklep jawnie przez pick_up()
	# (przycisk "Wziąć" albo drugie kliknięcie tego samego towaru).
	if shelf_mode:
		return
	pick_up()


## Tryb półki: sam sprite towaru, bez karty i tekstów.
func _build_shelf_content() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 2)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_right", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	add_child(margin)

	_icon_rect = TextureRect.new()
	_icon_rect.texture = _resolve_icon()
	_icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_icon_rect)


func _apply_shelf_styles() -> void:
	var accent := accent_color
	var transparent := StyleBoxFlat.new()
	transparent.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	transparent.set_border_width_all(0)
	add_theme_stylebox_override("normal", transparent)
	add_theme_stylebox_override("disabled", transparent)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1.0, 1.0, 1.0, 0.10)
	hover.border_color = accent
	hover.set_border_width_all(3)
	hover.set_corner_radius_all(6)
	add_theme_stylebox_override("hover", hover)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(1.0, 1.0, 1.0, 0.18)
	pressed.border_color = accent.lightened(0.2)
	pressed.set_border_width_all(3)
	pressed.set_corner_radius_all(6)
	add_theme_stylebox_override("pressed", pressed)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	focus.border_color = accent.lightened(0.15)
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(6)
	add_theme_stylebox_override("focus", focus)


func _mark_taken() -> void:
	disabled = true
	if shelf_mode:
		# Wzięte znika z półki — pusta deska jak na tle bez towarów.
		visible = false
		return
	if is_instance_valid(_state_label):
		_state_label.text = "✓ wzięto"
		_state_label.add_theme_color_override("font_color", Color(0.62, 0.78, 0.55))
	if is_instance_valid(_icon_rect):
		_icon_rect.modulate = Color(0.60, 0.58, 0.53)
	if is_instance_valid(_title_label):
		_title_label.modulate = Color(0.72, 0.70, 0.63)
	if is_instance_valid(_description_label):
		_description_label.modulate = Color(0.58, 0.56, 0.50)

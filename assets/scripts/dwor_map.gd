extends Node2D
## Dwor — prosta mapa 2D: podpina przyciski sklepów pod ShopManagera,
## klawisze 1/2/3 oraz przycisk "Wróć" do klatki schodowej.
##
## Na mapie mysz jest VISIBLE (sceny 3D używają CAPTURED); przy wyjściu
## ze sceny przywracamy CAPTURED w _exit_tree().

const BACK_SCENE: String = "res://assets/scenes/levels/klatka_schodowa.tscn"
const SHOP_IDS: Array[String] = ["sklep", "apteka", "stonka"]
const MAP_TEXTURES: Array[String] = [
	"res://assets/mapa/mapa.png",
	"res://assets/mapa/sklep.png",
	"res://assets/mapa/apteka.png",
	"res://assets/mapa/stonka.png",
	"res://assets/mapa/galeria.png",
]

@onready var _shop_manager: Node = $ShopManager
@onready var _buttons: Dictionary = {
	"sklep": $UI/SklepBtn,
	"apteka": $UI/AptekaBtn,
	"stonka": $UI/StonkaBtn,
}
@onready var _labels: Dictionary = {
	"sklep": $UI/SklepLabel,
	"apteka": $UI/AptekaLabel,
	"stonka": $UI/StonkaLabel,
}
@onready var _hint: Label = $UI/HintLabel
@onready var _back_btn: Button = $UI/BackBtn

var _base_scales: Dictionary = {}
var _hover_tweens: Dictionary = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_check_map_textures()
	for shop_id in SHOP_IDS:
		var btn: TextureButton = _buttons[shop_id]
		_base_scales[shop_id] = btn.scale
		btn.pressed.connect(_on_shop_pressed.bind(shop_id))
		btn.mouse_entered.connect(_on_shop_hover.bind(shop_id, true))
		btn.mouse_exited.connect(_on_shop_hover.bind(shop_id, false))
		btn.focus_entered.connect(_on_shop_hover.bind(shop_id, true))
		btn.focus_exited.connect(_on_shop_hover.bind(shop_id, false))
	_back_btn.pressed.connect(_on_back_pressed)
	if _shop_manager != null:
		if _shop_manager.has_signal("shop_entered"):
			_shop_manager.connect("shop_entered", _on_shop_entered)
	_refresh_shop_visuals()
	(_buttons["sklep"] as TextureButton).call_deferred("grab_focus")


func _unhandled_input(event: InputEvent) -> void:
	# Nie podkradaj klawiszy aktywnemu dialogowi (DialogManager ma własne 1-4).
	var dm: Node = get_node_or_null("/root/DialogManager")
	if dm != null and bool(dm.get("is_active")):
		return
	# Dziennik (J) działa też na mapie — JournalOverlay sam to obsłuży,
	# tu tylko nie blokujemy klawisza.
	if event.is_action_pressed("journal"):
		return
	if event is InputEventKey:
		var k: InputEventKey = event
		if not k.pressed or k.echo:
			return
		var code := k.physical_keycode if k.physical_keycode != 0 else k.keycode
		match code:
			KEY_1:
				_on_shop_pressed("sklep")
				get_viewport().set_input_as_handled()
			KEY_2:
				_on_shop_pressed("apteka")
				get_viewport().set_input_as_handled()
			KEY_3:
				_on_shop_pressed("stonka")
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				_on_back_pressed()
				get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	# Wracamy do trybu scen 3D (rozglądanie myszą).
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_shop_pressed(shop_id: String) -> void:
	if _shop_manager != null and _shop_manager.has_method("enter_shop"):
		_shop_manager.call("enter_shop", shop_id)
		_refresh_shop_visuals()


func _on_shop_entered(_shop_id: String) -> void:
	_refresh_shop_visuals()


## Przygasza sklepy niedostępne dziś (limit 1 sklep / dzień), żeby gracz
## widział stan bez klikania. Ten sam stan pilnuje ShopManager.can_enter().
## Stan NIE tylko kolorem: prefiks [OK]/[X] + tekst "dostepny / dzis zamkniety".
func _refresh_shop_visuals() -> void:
	if _shop_manager == null:
		return
	var names := {"sklep": "1. Sklep", "apteka": "2. Apteka", "stonka": "3. Stonka"}
	for shop_id in SHOP_IDS:
		var btn: TextureButton = _buttons[shop_id]
		var can_enter := true
		if _shop_manager.has_method("can_enter"):
			can_enter = bool(_shop_manager.call("can_enter", shop_id))
		btn.modulate = Color(1, 1, 1, 1) if can_enter else Color(0.45, 0.45, 0.45, 1)
		var base: String = str(names.get(shop_id, shop_id))
		var lbl: Label = _labels.get(shop_id)
		if is_instance_valid(lbl):
			lbl.text = ("[OK] %s — dostepny" % base) if can_enter else ("[X] %s — dzis zamkniety" % base)
		var reason := ""
		if _shop_manager.has_method("get_block_reason"):
			reason = str(_shop_manager.call("get_block_reason", shop_id))
		btn.tooltip_text = "%s [Enter/Space/pad A]%s" % [base, (" — " + reason) if reason != "" else ""]
	if is_instance_valid(_hint):
		_hint.text = "Kliknij sklep albo naciśnij 1 / 2 / 3 (pad: krzyżak + A) · J — dziennik · 1 sklep / dzień"


## Delikatny feedback hover/focus (mamy tylko po jednej teksturze na sklep,
## więc bez osobnych texture_hover — skalujemy lekko przycisk).
func _on_shop_hover(shop_id: String, hovered: bool) -> void:
	var btn: TextureButton = _buttons[shop_id]
	var base: Vector2 = _base_scales.get(shop_id, Vector2.ONE)
	var old: Tween = _hover_tweens.get(shop_id)
	if old != null and old.is_valid():
		old.kill()
	var tw: Tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", base * 1.06 if hovered else base, 0.12)
	_hover_tweens[shop_id] = tw


func _on_back_pressed() -> void:
	var fade: Node = get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		fade.call("fade_to_scene", BACK_SCENE)
	else:
		get_tree().change_scene_to_file(BACK_SCENE)


## Artów mapy nie ma w repo na starcie — ostrzegamy w konsoli zamiast
## crashować; kontrolki z tekstem i tak pozostają czytelne na dimie.
func _check_map_textures() -> void:
	for tex_path in MAP_TEXTURES:
		if not FileAccess.file_exists(tex_path):
			push_warning("[Dwor] Brak pliku arta (dodaj go do repo): %s" % tex_path)

extends Node2D
## Dwor — prosta mapa 2D: podpina przyciski sklepów pod ShopManagera,
## klawisze 1/2/3 oraz przycisk "Wróć" do klatki schodowej.
##
## Na mapie mysz jest VISIBLE (sceny 3D używają CAPTURED); przy wyjściu
## ze sceny przywracamy CAPTURED w _exit_tree().

const SpawnManager := preload("res://assets/scripts/spawn_manager.gd")

const BACK_SCENE: String = "res://assets/scenes/levels/klatka_schodowa.tscn"
const SHOP_IDS: Array[String] = ["sklep", "apteka", "stonka", "galeria"]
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
	"galeria": $UI/GaleriaBtn,
}
@onready var _labels: Dictionary = {
	"sklep": $UI/SklepLabel,
	"apteka": $UI/AptekaLabel,
	"stonka": $UI/StonkaLabel,
	"galeria": $UI/GaleriaLabel,
}
@onready var _hint: Label = $UI/HintLabel
@onready var _back_btn: Button = $UI/BackBtn

var _base_scales: Dictionary = {}
var _hover_tweens: Dictionary = {}
var _saved_ui_scale: float = 1.0


func _ready() -> void:
	_saved_ui_scale = _get_ui_scale()
	_apply_no_ui_scale()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_on_settings_changed)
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
	_ensure_ekspedycja_task()
	_register_outside_risk()
	_register_expedition_used()


func _unhandled_input(event: InputEvent) -> void:
	# Nie podkradaj klawiszy aktywnemu dialogowi (DialogManager ma własne 1-4).
	var dm: Node = get_node_or_null("/root/DialogManager")
	if dm != null and bool(dm.get("is_active")):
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
			KEY_4:
				_on_shop_pressed("galeria")
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				_on_back_pressed()
				get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	# Wracamy do trybu scen 3D (rozglądanie myszą).
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_restore_ui_scale()


func _on_shop_pressed(shop_id: String) -> void:
	if _shop_manager != null and _shop_manager.has_method("enter_shop"):
		_shop_manager.call("enter_shop", shop_id)
		_refresh_shop_visuals()


func _on_shop_entered(_shop_id: String) -> void:
	_refresh_shop_visuals()
	_report_ekspedycja()


## Przygasza sklepy niedostępne dziś (limit 1 sklep / dzień), żeby gracz
## widział stan bez klikania. Ten sam stan pilnuje ShopManager.can_enter().
## Stan NIE tylko kolorem: prefiks [OK]/[X] + tekst "dostepny / dzis zamkniety".
func _refresh_shop_visuals() -> void:
	if _shop_manager == null:
		return
	var names := {"sklep": "1. Sklep", "apteka": "2. Apteka", "stonka": "3. Stonka", "galeria": "4. Galeria"}
	for shop_id in SHOP_IDS:
		var btn: TextureButton = _buttons[shop_id]
		var can_enter := true
		if _shop_manager.has_method("can_enter"):
			can_enter = bool(_shop_manager.call("can_enter", shop_id))
		btn.modulate = _shop_modulate(shop_id)
		var base: String = str(names.get(shop_id, shop_id))
		var lbl: Label = _labels.get(shop_id)
		if is_instance_valid(lbl):
			lbl.text = base if can_enter else ("[X] %s" % base)
		var reason := ""
		if _shop_manager.has_method("get_block_reason"):
			reason = str(_shop_manager.call("get_block_reason", shop_id))
		btn.tooltip_text = "%s [Enter/Space/pad A]%s" % [base, (" — " + reason) if reason != "" else ""]
	if is_instance_valid(_hint):
		_hint.text = "Kliknij sklep albo naciśnij 1 / 2 / 3 / 4"


## Bazowy kolor przycisku: przygaszony, gdy dziś już niedostępny.
func _shop_modulate(shop_id: String) -> Color:
	if _shop_manager != null and _shop_manager.has_method("can_enter"):
		if not bool(_shop_manager.call("can_enter", shop_id)):
			return Color(0.45, 0.45, 0.45, 1.0)
	return Color(1, 1, 1, 1)


## Feedback hover/focus: lekki wzrost + rozjaśnienie (mamy tylko po jednej
## teksturze na sklep, więc bez osobnych texture_hover). Zablokowane sklepy
## zostają przygaszone — hover tylko lekko je podbija, bez pełnej jasności.
func _on_shop_hover(shop_id: String, hovered: bool) -> void:
	var btn: TextureButton = _buttons[shop_id]
	var base_scale: Vector2 = _base_scales.get(shop_id, Vector2.ONE)
	var base_mod := _shop_modulate(shop_id)
	var target_mod := base_mod
	if hovered:
		# Celowo powyżej 1.0 (bez clampa): mnożnik rozjaśnia półtony,
		# same biele i tak clipują. Z clampem do 1.0 nie byłoby widać nic.
		target_mod = Color(base_mod.r * 1.35, base_mod.g * 1.35, base_mod.b * 1.35, base_mod.a)
	var old: Tween = _hover_tweens.get(shop_id)
	if old != null and old.is_valid():
		old.kill()
	var tw: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", base_scale * 1.06 if hovered else base_scale, 0.12)
	tw.tween_property(btn, "modulate", target_mod, 0.12)
	_hover_tweens[shop_id] = tw


## Wyjście z budynku podnosi ryzyko infekcji (raz na dzień, nie przy powrocie
## ze sklepu do mapy).
func _register_outside_risk() -> void:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or not cm.has_method("change_infection_risk"):
		return
	var dm := get_node_or_null("/root/DialogManager")
	var flags: Dictionary = dm.get("flags") if dm != null else {}
	var today := int(cm.get("day"))
	if int(flags.get("outside_risk_day", -1)) == today:
		return
	flags["outside_risk_day"] = today
	cm.call("change_infection_risk", 5.0)


func _register_expedition_used() -> void:
	# Wejście na dwór = ekspedycja zużyta na dziś.
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	flags["expedition_left_today"] = true
	# Mały milestone czasu za wyjście na ekspedycję (D2: mniejsze kroki).
	var cm := get_node_or_null("/root/CampaignManager")
	var day := int(cm.get("day")) if cm != null else -1
	var key := "expedition_left_time_day_%d" % day
	var first_time := not bool(flags.get(key, false))
	if first_time:
		flags[key] = true
		# Kanoniczna flaga "ekspedycja wykonana" (używana przez Day 3 / gating).
		# Koszt sklepu (4h) nalicza osobno register_expedition_milestone() przy
		# wejściu do sklepu — tu tylko zaznaczamy wykonanie i koszt wyjścia na dwór.
		var canon_key := "expedition_time_day_%d" % day
		var cost_key := "expedition_cost_day_%d" % day
		if not bool(flags.get(canon_key, false)):
			flags[canon_key] = true
			# Jawne false = "wykonano, ale koszt sklepu jeszcze nie naliczony"
			# (odróżnia od starych zapisów, gdzie brak klucza = koszt już był).
			if not flags.has(cost_key):
				flags[cost_key] = false
		if cm != null and cm.has_method("advance_hours"):
			cm.call("advance_hours", 2.0)
	# Dzień 3: wejście na dwór spełnia warunek "ekspedycji" dla pakowania plecaka.
	if cm != null and cm.has_method("_refresh_day3_packing_ready"):
		# _refresh_day3_packing_ready nie jest publiczne, ale wywołanie jest bezpieczne w GDScript.
		cm.call("_refresh_day3_packing_ready")


func _on_back_pressed() -> void:
	# Wracamy do klatki od strony wejścia z dworu.
	SpawnManager.set_spawn("dwor")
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


## Day 1: ekspedycję raportuje wejście do sklepu (bez osobnego intra —
## tekst z dawnego ExpeditionIntro jest w gałęzi „Tak" w DoorToDwor).


func _ensure_ekspedycja_task() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null or not tm.has_method("grant_task"):
		return
	if tm.has_method("is_granted") and bool(tm.call("is_granted", "d1_ekspedycja")):
		return
	tm.call("grant_task", "d1_ekspedycja")


func _report_ekspedycja() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return
	if tm.has_method("report_objective"):
		tm.call("report_objective", "d1_ekspedycja", "sklep", 1)
	if tm.has_method("is_task_ready_to_complete") and tm.has_method("complete_task"):
		if bool(tm.call("is_task_ready_to_complete", "d1_ekspedycja")):
			tm.call("complete_task", "d1_ekspedycja")
		# Zapasy uzupełnione? Spróbuj domknąć po powrocie ze sklepu.
		for tid in ["d1_uzupelnij", "d1_paliwo", "d2_wyprawa"]:
			if tm.has_method("is_task_ready_to_complete"):
				if bool(tm.call("is_task_ready_to_complete", tid)):
					tm.call("complete_task", tid)

func _on_settings_changed(key: String) -> void:
	if key == "ui_scale":
		# Na mapie dworu UI scale psuje układ głównych elementów sceny.
		_apply_no_ui_scale()


func _apply_no_ui_scale() -> void:
	var w := get_window()
	if w != null:
		w.content_scale_factor = 1.0


func _restore_ui_scale() -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	var target := _saved_ui_scale
	if sm != null:
		target = clampf(float(sm.get_value("ui_scale")), 1.0, 1.5)
	var w := get_window()
	if w != null:
		w.content_scale_factor = target


func _get_ui_scale() -> float:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		return clampf(float(sm.get_value("ui_scale")), 1.0, 1.5)
	var w := get_window()
	if w != null:
		return w.content_scale_factor
	return 1.0

extends CanvasLayer
## Modul fade in/out. Scena: assets/modules/fadein.tscn
## Zaczyna od pelnego krycia i schodzi do zera (fade in).
## fade_to_scene() robi fade out i dopiero wtedy zmienia scene.

signal fade_finished

@export var fade_color: Color = Color(0, 0, 0, 1)
@export var fade_duration: float = 0.8
@export var fade_in_on_ready: bool = true

@onready var _rect: ColorRect = $FadeRect

var _tween: Tween = null
var _fading_out: bool = false


func _ready() -> void:
	add_to_group("fade_overlay")
	layer = 100
	_rect.color = Color(fade_color.r, fade_color.g, fade_color.b, 1.0)
	_rect.visible = true
	if fade_in_on_ready:
		# Czekamy klatke, zeby scena zdazyla sie pokazac przed startem tweensa.
		await get_tree().process_frame
		fade_in()


func fade_in() -> void:
	_fading_out = false
	_kill_tween()
	_rect.visible = true
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_rect, "color:a", 0.0, _eff_duration())
	_tween.tween_callback(_on_fade_done)


func fade_out() -> void:
	_fading_out = true
	_lock_player(true)
	_kill_tween()
	_rect.visible = true
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_rect, "color:a", 1.0, _eff_duration())
	_tween.tween_callback(_on_fade_done)


## Sciemnij ekran i dopiero wtedy zmien scene (uzywane np. przy drzwiach).
func fade_to_scene(scene_path: String) -> void:
	# Gracz stoi w miejscu od pierwszej klatki fade-out: żadnego ruchu,
	# promptów ani dialogów w trakcie zmiany sceny.
	_lock_player(true)
	fade_out()
	await fade_finished
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("FadeIn: nie udalo sie zaladowac sceny: %s" % scene_path)


func is_fading() -> bool:
	return _tween != null and _tween.is_valid()


## True tylko podczas wyjścia (fade-out), nie podczas wejścia do nowej sceny.
## Dialog/interakcje nie mogą startować, gdy stara scena właśnie znika.
func is_fading_out() -> bool:
	return _fading_out and is_fading()


## Zawsze pełny fade (bez reduce-motion).
func _eff_duration() -> float:
	return fade_duration


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _on_fade_done() -> void:
	_tween = null
	if _rect.color.a <= 0.01:
		_rect.visible = false
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Koniec fade-in nowej sceny: oddaj sterowanie, chyba że trwa dialog
		# (np. intro) — wtedy odblokuje go DialogManager przy finish_dialog.
		if not _fading_out:
			_lock_player(false)
	fade_finished.emit()


## Blokada ruchu na czas przejścia. Odblokowanie tylko gdy żaden dialog
## nie trzyma gracza (DialogManager sam ustawia input_locked przy dialogach).
func _lock_player(locked: bool) -> void:
	if not locked:
		var manager := get_node_or_null("/root/DialogManager")
		if manager != null and bool(manager.get("is_active")):
			return
		# Przypadek bez gracza (sceny 2D): nic do odblokowania.
		if get_tree().get_nodes_in_group("player").is_empty():
			return
	for p in get_tree().get_nodes_in_group("player"):
		if "input_locked" in p:
			p.set("input_locked", locked)

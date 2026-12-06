extends Node
## Karta dnia: czarny ekran + max CRT + duży tekst "DZIEŃ X".
## Pokazywana po pierwszym śnie (dzień >= 2). Lokalny RetroNTSC — nie dotyka SettingsManager.

signal finished

@export var hold_seconds: float = 2.2
@export var fade_seconds: float = 0.5

@export_group("CRT Max")
@export var crt_pixelate: bool = false
@export_range(60.0, 2160.0, 1.0) var crt_target_height: float = 180.0
@export var crt_ntsc: bool = true
@export_range(0.0, 1.0, 0.01) var crt_chroma_bleed: float = 1.0
@export_range(0.0, 2.0, 0.01) var crt_dot_crawl: float = 1.5
@export_range(0.0, 2.0, 0.01) var crt_ringing: float = 1.0
@export_range(0, 3, 1) var crt_dither_mode: int = 1
@export_range(0.0, 1.0, 0.01) var crt_dither_strength: float = 1.0
@export_range(2, 64, 1) var crt_color_levels: int = 6
@export var crt_scanlines: bool = true
@export_range(0.0, 1.0, 0.01) var crt_scanline_strength: float = 0.55
@export_range(0.0, 1.0, 0.01) var crt_interlace: float = 0.25
@export_range(0.0, 1.0, 0.001) var crt_curvature: float = 0.18
@export_range(0.0, 4.0, 0.01) var crt_aberration: float = 2.0
@export_range(0.0, 1.0, 0.01) var crt_vignette: float = 0.45
@export_range(0.0, 2.0, 0.01) var crt_saturation: float = 1.25
@export_range(0.0, 2.0, 0.01) var crt_contrast: float = 1.2

var _day: int = 2
var _started: bool = false

@onready var _root: Control = $UI/Root
@onready var _label: Label = $UI/Root/Center/Label
@onready var _retro: Node = get_node_or_null("RetroNTSC")


func setup(day_number: int) -> void:
	_day = maxi(day_number, 1)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("day_card_overlay")
	_label.text = "DZIEŃ %d" % _day
	_root.modulate.a = 0.0
	_apply_crt_max()
	_lock_player(true)
	call_deferred("_play")


func _play() -> void:
	if _started:
		return
	_started = true
	_apply_crt_max()
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 1.0, fade_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tween.finished
	await get_tree().process_frame
	_apply_crt_max()
	await get_tree().create_timer(maxf(hold_seconds, 0.0)).timeout
	var out := create_tween()
	out.tween_property(_root, "modulate:a", 0.0, fade_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await out.finished
	# Odblokuj gracza tylko jeśli nie trwa inny system blokujący (np. dialog).
	var dm := get_node_or_null("/root/DialogManager")
	var dialog_active := dm != null and bool(dm.get("is_active"))
	if not dialog_active:
		_lock_player(false)
	finished.emit()
	queue_free()


func _apply_crt_max() -> void:
	if _retro == null:
		return
	_set_retro("pixelate", crt_pixelate)
	_set_retro("target_height", crt_target_height)
	_set_retro("ntsc", crt_ntsc)
	_set_retro("chroma_bleed", crt_chroma_bleed)
	_set_retro("dot_crawl", crt_dot_crawl)
	_set_retro("ringing", crt_ringing)
	_set_retro("dither_mode", crt_dither_mode)
	_set_retro("dither_strength", crt_dither_strength)
	_set_retro("color_levels", crt_color_levels)
	_set_retro("scanlines", crt_scanlines)
	_set_retro("scanline_strength", crt_scanline_strength)
	_set_retro("interlace", crt_interlace)
	_set_retro("curvature", crt_curvature)
	_set_retro("aberration", crt_aberration)
	_set_retro("vignette", crt_vignette)
	_set_retro("saturation", crt_saturation)
	_set_retro("contrast", crt_contrast)


func _set_retro(property_name: String, value: Variant) -> void:
	if _retro == null:
		return
	if property_name in _retro:
		_retro.set(property_name, value)


func _lock_player(locked: bool) -> void:
	if not is_inside_tree():
		return
	for player in get_tree().get_nodes_in_group("player"):
		if player is Node:
			player.set("input_locked", locked)

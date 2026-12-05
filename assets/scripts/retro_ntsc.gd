extends CanvasLayer

## Full-screen retro / NTSC post-process overlay.
## Drop ui/retro_ntsc_overlay.tscn into a 3D scene; tweak the exports at runtime.

const _UNIFORMS := {
	"pixelate": "pixelate",
	"target_height": "target_height",
	"ntsc": "ntsc",
	"chroma_bleed": "chroma_bleed",
	"dot_crawl": "dot_crawl",
	"ringing": "ringing",
	"dither_mode": "dither_mode",
	"dither_strength": "dither_strength",
	"color_levels": "color_levels",
	"palette_mode": "palette_mode",
	"scanlines": "scanlines",
	"scanline_strength": "scanline_strength",
	"interlace": "interlace",
	"curvature": "curvature",
	"aberration": "aberration",
	"vignette": "vignette",
	"saturation": "saturation",
	"contrast": "contrast",
	"brightness": "brightness",
}

@export var enabled := true:
	set(value):
		enabled = value
		_update_visibility()

@export_group("Pixelation")
@export var pixelate := true:
	set(value):
		pixelate = value
		_set_param("pixelate", value)
@export_range(60.0, 2160.0, 1.0, "suffix:px") var target_height := 240.0:
	set(value):
		target_height = value
		_set_param("target_height", value)

@export_group("NTSC")
@export var ntsc := true:
	set(value):
		ntsc = value
		_set_param("ntsc", value)
@export_range(0.0, 1.0, 0.01) var chroma_bleed := 0.75:
	set(value):
		chroma_bleed = value
		_set_param("chroma_bleed", value)
@export_range(0.0, 2.0, 0.01) var dot_crawl := 0.35:
	set(value):
		dot_crawl = value
		_set_param("dot_crawl", value)
@export_range(0.0, 2.0, 0.01) var ringing := 0.35:
	set(value):
		ringing = value
		_set_param("ringing", value)

@export_group("Dither")
@export_enum("None", "Bayer 4x4", "Bayer 8x8", "Blue Noise") var dither_mode := 1:
	set(value):
		dither_mode = value
		_set_param("dither_mode", value)
@export_range(0.0, 1.0, 0.01) var dither_strength := 0.8:
	set(value):
		dither_strength = value
		_set_param("dither_strength", value)
@export_range(2, 64, 1) var color_levels := 8:
	set(value):
		color_levels = value
		_set_param("color_levels", value)
@export_enum("Per Channel", "1-bit Luma", "RGB332") var palette_mode := 0:
	set(value):
		palette_mode = value
		_set_param("palette_mode", value)

@export_group("CRT")
@export var scanlines := true:
	set(value):
		scanlines = value
		_set_param("scanlines", value)
@export_range(0.0, 1.0, 0.01) var scanline_strength := 0.18:
	set(value):
		scanline_strength = value
		_set_param("scanline_strength", value)
@export_range(0.0, 1.0, 0.01) var interlace := 0.0:
	set(value):
		interlace = value
		_set_param("interlace", value)
@export_range(0.0, 1.0, 0.001) var curvature := 0.05:
	set(value):
		curvature = value
		_set_param("curvature", value)
@export_range(0.0, 4.0, 0.01) var aberration := 0.35:
	set(value):
		aberration = value
		_set_param("aberration", value)
@export_range(0.0, 1.0, 0.01) var vignette := 0.12:
	set(value):
		vignette = value
		_set_param("vignette", value)

@export_group("Grade")
@export_range(0.0, 2.0, 0.01) var saturation := 1.05:
	set(value):
		saturation = value
		_set_param("saturation", value)
@export_range(0.0, 2.0, 0.01) var contrast := 1.03:
	set(value):
		contrast = value
		_set_param("contrast", value)
@export_range(0.0, 2.0, 0.01) var brightness := 1.02:
	set(value):
		brightness = value
		_set_param("brightness", value)

@onready var _screen: ColorRect = $Screen
var _material: ShaderMaterial

func _ready() -> void:
	add_to_group("retro_ntsc")
	enabled = true
	_material = _screen.material as ShaderMaterial
	_push_all()
	_update_visibility()
	_apply_settings()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_on_settings_changed)


func _on_settings_changed(_key: String) -> void:
	_apply_settings()


func _apply_settings() -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm == null:
		return
	# Retro zawsze włączone — brak przełącznika i brak reduce_motion.
	if not enabled:
		enabled = true
		_update_visibility()
	brightness = clampf(float(sm.get("brightness")), 0.7, 1.3)

func _push_all() -> void:
	for uniform: String in _UNIFORMS:
		_set_param(uniform, get(_UNIFORMS[uniform]))

func _set_param(param: String, value: Variant) -> void:
	if _material != null:
		_material.set_shader_parameter(param, value)

func _update_visibility() -> void:
	if is_instance_valid(_screen):
		_screen.visible = enabled

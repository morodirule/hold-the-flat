extends Control
## Prolog: czarny ekran + maksymalny CRT, kolejne akapity białego tekstu.
## Przejście E/Enter/klik odsłania następny akapit; po ostatnim idzie do next_scene_path.
## Ustawienia shadera są lokalne dla tej sceny (własna instancja RetroNTSC) — po zmianie
## sceny mieszkanie ładuje własny RetroNTSC ze zwykłymi ustawieniami.

@export var paragraphs: PackedStringArray = PackedStringArray([
	"Warszawa, jesień 2025.\n\nMiasto od dwóch dni żyje pod syrenami. RCB nadaje ten sam komunikat w kółko: zostać w domu, nie otwierać drzwi obcym, czekać na instrukcje.",
	"Zasilanie pada coraz częściej. Sieć ledwo działa. W klatce słychać kłótnie, a potem ciszę, która jest gorsza od krzyku.",
	"Wiadomo tylko tyle: coś się rozlało. Ludzie chorują szybko. Nikt nie wie, komu ufać, a pomoc nie nadchodzi.",
	"Masz zostać w mieszkaniu. Masz przetrwać. Resztę musisz wymyślić sam."
])
@export_range(0, 99) var paragraphs_to_show: int = 0 ## 0 = wszystkie
@export_file("*.tscn") var next_scene_path: String = "res://assets/scenes/levels/mieszkanie.tscn"
@export var auto_advance_seconds: float = 0.0 ## 0 = tylko ręcznie (E / Enter / klik)
@export_range(0.0, 2.0, 0.05) var paragraph_fade_seconds: float = 0.35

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

var _active_paragraphs: PackedStringArray = PackedStringArray()
var _index: int = 0
var _busy: bool = false
var _transitioning: bool = false
var _fade_tween: Tween = null
var _auto_timer: float = 0.0

@onready var _text: RichTextLabel = $TextMargin/Center/Text
@onready var _prompt: Label = $Prompt
@onready var _retro: Node = get_node_or_null("RetroNTSC")


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_active_paragraphs = _resolve_paragraphs()
	_text.text = ""
	_text.modulate.a = 0.0
	_prompt.modulate.a = 0.0
	_apply_crt_max()
	# Poczekaj na pierwszy frame (FadeIn/SettingsManager zdążą się zastosować),
	# potem pokaż pierwszy akapit i ponownie wymuś CRT max.
	await get_tree().process_frame
	_apply_crt_max()
	if _active_paragraphs.is_empty():
		_go_next_scene()
		return
	_show_paragraph(0)
	await get_tree().process_frame
	_apply_crt_max()


func _process(delta: float) -> void:
	if _transitioning or _busy or auto_advance_seconds <= 0.0:
		return
	if _active_paragraphs.is_empty():
		return
	_auto_timer += delta
	if _auto_timer >= auto_advance_seconds:
		_auto_timer = 0.0
		_advance()


func _unhandled_input(event: InputEvent) -> void:
	if _transitioning:
		return
	var pressed := event.is_action_pressed("context") or event.is_action_pressed("ui_accept")
	var clicked := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		clicked = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if not pressed and not clicked:
		return
	get_viewport().set_input_as_handled()
	_advance()


func _advance() -> void:
	if _transitioning:
		return
	if _busy:
		_finish_paragraph_fade()
		return
	_auto_timer = 0.0
	var next_index := _index + 1
	if next_index >= _active_paragraphs.size():
		_go_next_scene()
		return
	_show_paragraph(next_index)


func _show_paragraph(index: int) -> void:
	_index = clampi(index, 0, maxi(_active_paragraphs.size() - 1, 0))
	# Obsłuż zarówno prawdziwe nowe linie, jak i wpisane dosłownie "\n".
	_text.text = _active_paragraphs[_index].replace("\\n", "\n")
	_prompt.text = "[E] Dalej"
	_prompt.modulate.a = 0.0
	_fade_in_text()


func _fade_in_text() -> void:
	_busy = true
	_kill_fade()
	_text.modulate.a = 0.0
	if paragraph_fade_seconds <= 0.0:
		_text.modulate.a = 1.0
		_prompt.modulate.a = 1.0
		_busy = false
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(_text, "modulate:a", 1.0, paragraph_fade_seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade_tween.tween_callback(func() -> void:
		_busy = false
		_fade_tween = null
	)
	# Prompt pojawia się od razu po zakończeniu fade-inu akapitu.
	var prompt_tween := create_tween()
	prompt_tween.tween_interval(paragraph_fade_seconds)
	prompt_tween.tween_property(_prompt, "modulate:a", 0.85, 0.15)


func _finish_paragraph_fade() -> void:
	_kill_fade()
	_text.modulate.a = 1.0
	_prompt.modulate.a = 0.85
	_busy = false


func _kill_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _go_next_scene() -> void:
	if _transitioning:
		return
	_transitioning = true
	_prompt.modulate.a = 0.0
	# Nie dotykamy SettingsManager ani globalnych ustawień shadera.
	# Max-CRT jest lokalny dla tej instancji RetroNTSC; kolejna scena (mieszkanie)
	# ma własną instancję z domyślnymi ustawieniami, więc po intro shader wraca do normy.
	var fade = get_tree().get_first_node_in_group("fade_overlay")
	if fade != null and fade.has_method("fade_to_scene"):
		await fade.fade_to_scene(next_scene_path)
		return
	# Fallback bez fade: przywróć lokalny shader przed zmianą sceny (bezpieczne).
	_reset_crt_to_defaults()
	var err := get_tree().change_scene_to_file(next_scene_path)
	if err != OK:
		push_error("Prolog: nie udalo sie zaladowac sceny: %s" % next_scene_path)
		_transitioning = false


func _resolve_paragraphs() -> PackedStringArray:
	var out := PackedStringArray()
	var limit := paragraphs.size()
	if paragraphs_to_show > 0:
		limit = mini(paragraphs_to_show, paragraphs.size())
	for i in limit:
		var p := str(paragraphs[i]).strip_edges()
		if p != "":
			out.append(p)
	return out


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
	# brightness celowo zostawiamy pod SettingsManager (dostępność).


func _reset_crt_to_defaults() -> void:
	# Przywraca domyślne wartości RetroNTSC (zgodne z retro_ntsc.gd / overlay.tscn).
	if _retro == null:
		return
	_set_retro("pixelate", true)
	_set_retro("target_height", 240.0)
	_set_retro("ntsc", true)
	_set_retro("chroma_bleed", 0.75)
	_set_retro("dot_crawl", 0.35)
	_set_retro("ringing", 0.35)
	_set_retro("dither_mode", 1)
	_set_retro("dither_strength", 0.8)
	_set_retro("color_levels", 8)
	_set_retro("scanlines", true)
	_set_retro("scanline_strength", 0.18)
	_set_retro("interlace", 0.0)
	_set_retro("curvature", 0.05)
	_set_retro("aberration", 0.35)
	_set_retro("vignette", 0.12)
	_set_retro("saturation", 1.05)
	_set_retro("contrast", 1.03)
	# brightness nie dotykamy — SettingsManager zarządza nim globalnie.


func _set_retro(property_name: String, value: Variant) -> void:
	if _retro == null:
		return
	if property_name in _retro:
		_retro.set(property_name, value)

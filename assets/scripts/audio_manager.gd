extends Node
## Autoload: AudioManager — proceduralne SFX (bez plików audio w repo)
## + wizualne podpisy (captions) dla każdego dźwięku.
## Podpisy: CanvasLayer z labelem na górze ekranu, 2.2 s, z tłem.

signal caption_shown(text: String)

const CAPTION_HOLD := 2.2

var _sfx_bus := 0
var _caption_layer: CanvasLayer = null
var _caption_label: Label = null
var _caption_panel: PanelContainer = null
var _caption_time := 0.0
var _player: AudioStreamPlayer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_sfx_bus()
	_player = AudioStreamPlayer.new()
	_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)
	_build_caption_layer()


func play_ui_click() -> void:
	_play_tone(880.0, 0.06, 0.35)
	show_caption(_tr("Dźwięk: kliknięcie"))


func play_dialog_blip() -> void:
	_play_tone(520.0, 0.05, 0.25)


func play_choice() -> void:
	_play_tone(660.0, 0.07, 0.3)


func play_blocked() -> void:
	_play_tone(180.0, 0.15, 0.4)
	show_caption(_tr("Dźwięk: zablokowane"))


func play_pickup() -> void:
	_play_tone(990.0, 0.09, 0.35)
	show_caption(_tr("Dźwięk: podniesienie przedmiotu"))


func play_quest() -> void:
	_play_tone(660.0, 0.08, 0.35)
	show_caption(_tr("Dźwięk: nowe zadanie"))


func show_caption(text: String) -> void:
	if text.strip_edges() == "":
		return
	caption_shown.emit(text)
	if _caption_label != null:
		_caption_label.text = text
	if _caption_panel != null:
		_caption_panel.visible = true
	_caption_time = CAPTION_HOLD


func _process(delta: float) -> void:
	if _caption_time > 0.0:
		_caption_time -= delta
		if _caption_time <= 0.0 and is_instance_valid(_caption_panel):
			_caption_panel.visible = false


func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus(1)
		AudioServer.set_bus_name(1, "SFX")
		AudioServer.set_bus_send(1, "Master")


func _play_tone(freq: float, duration: float, volume: float) -> void:
	if _player == null or not is_inside_tree():
		return
	# Szanuj wyciszenie: nie graj przy volume ~0.
	var sfx_vol := 0.8
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		sfx_vol = clampf(float(sm.get("sfx_volume")), 0.0, 1.0)
	if sfx_vol <= 0.001:
		return
	var rate := 22050
	var frames := int(rate * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / rate
		var env := 1.0 - float(i) / frames
		var s := sin(TAU * freq * t) * volume * env * sfx_vol
		var v := int(clampf(s, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	_player.stream = stream
	_player.play()


func _build_caption_layer() -> void:
	_caption_layer = CanvasLayer.new()
	_caption_layer.layer = 90
	_caption_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_caption_layer)
	_caption_panel = PanelContainer.new()
	_caption_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_caption_panel.offset_left = -320.0
	_caption_panel.offset_right = 320.0
	_caption_panel.offset_top = 12.0
	_caption_panel.offset_bottom = 44.0
	_caption_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.82)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1, 1, 1, 0.9)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	_caption_panel.add_theme_stylebox_override("panel", sb)
	_caption_label = Label.new()
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.add_theme_font_size_override("font_size", 18)
	_caption_label.add_theme_color_override("font_color", Color.WHITE)
	_caption_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_caption_label.add_theme_constant_override("outline_size", 6)
	_caption_panel.add_child(_caption_label)
	_caption_layer.add_child(_caption_panel)


func _tr(pl_text: String) -> String:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and str(sm.get("language")) == "en":
		match pl_text:
			"Dźwięk: kliknięcie":
				return "Sound: click"
			"Dźwięk: zablokowane":
				return "Sound: blocked"
			"Dźwięk: podniesienie przedmiotu":
				return "Sound: item pickup"
			"Dźwięk: nowe zadanie":
				return "Sound: new quest"
	return pl_text

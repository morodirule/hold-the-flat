extends Node
## Autoload: AudioManager — proceduralne SFX (bez plików audio w repo)

var _sfx_bus := 0
var _player: AudioStreamPlayer = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_sfx_bus()
	_player = AudioStreamPlayer.new()
	_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)


func play_ui_click() -> void:
	_play_tone(880.0, 0.06, 0.35)


func play_dialog_blip() -> void:
	_play_tone(520.0, 0.05, 0.25)


func play_choice() -> void:
	_play_tone(660.0, 0.07, 0.3)


func play_blocked() -> void:
	_play_tone(180.0, 0.15, 0.4)


func play_pickup() -> void:
	_play_tone(990.0, 0.09, 0.35)


func play_quest() -> void:
	_play_tone(660.0, 0.08, 0.35)


## Sekwencja alarmu z telefonu (intro dnia 1).
func play_alarm() -> void:
	if _player == null or not is_inside_tree():
		return
	for i in 3:
		_play_tone(1180.0, 0.16, 0.45)
		await get_tree().create_timer(0.24).timeout
	_play_tone(1560.0, 0.22, 0.4)


## Krótki dwutonowy "ping" nowej wiadomości SMS.
func play_notification() -> void:
	if _player == null or not is_inside_tree():
		return
	_play_tone(1046.0, 0.08, 0.32)
	await get_tree().create_timer(0.11).timeout
	_play_tone(1568.0, 0.11, 0.28)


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

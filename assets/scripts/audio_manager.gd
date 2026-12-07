extends Node

const SOUND_DOOR_OPEN := "res://assets/sounds/drzwi otw.wav"
const SOUND_DOOR_CLOSE := "res://assets/sounds/drzwi zamk.wav"
const SOUND_PAPER := "res://assets/sounds/kartka.wav"
const SOUND_FOOTSTEP := "res://assets/sounds/kroki.wav"
const SOUND_KNOCK := "res://assets/sounds/pukanie.wav"

const POOL_SIZE := 8

var _sfx_bus := 0
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx := 0
var _cache: Dictionary = {}
var _step_player: AudioStreamPlayer = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_sfx_bus()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_pool.append(p)
	_cache["door_open"] = _load_stream(SOUND_DOOR_OPEN)
	_cache["door_close"] = _load_stream(SOUND_DOOR_CLOSE)
	_cache["paper"] = _load_stream(SOUND_PAPER)
	_cache["footstep"] = _load_stream(SOUND_FOOTSTEP)
	_cache["knock"] = _load_stream(SOUND_KNOCK)
	_setup_step_loop()
	_connect_dialog_signals()

func _load_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStream
	if s == null:
		push_warning("[AudioManager] Nie mogę wczytać: %s" % path)
	return s

func _muted() -> bool:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		if float(sm.get("sfx_volume")) <= 0.001:
			return true
	return false

func _next_player() -> AudioStreamPlayer:
	if _pool.is_empty():
		return null
	_pool_idx = (_pool_idx + 1) % _pool.size()
	return _pool[_pool_idx]

func _play_stream(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if stream == null or _muted():
		return
	var p := _next_player()
	if p == null:
		return
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var key := sfx_name.strip_edges().to_lower()
	if not _cache.has(key):
		push_warning("[AudioManager] Nieznane sfx: %s" % sfx_name)
		return
	var stream: AudioStream = _cache[key]
	if stream != null:
		_play_stream(stream, volume_db, pitch)
	else:
		_play_tone(440.0, 0.08, 0.3)

func play_door_open() -> void:
	var stream: AudioStream = _cache.get("door_open")
	if stream != null:
		_play_stream(stream)
	else:
		_play_tone(330.0, 0.12, 0.35)

func play_door_close() -> void:
	var stream: AudioStream = _cache.get("door_close")
	if stream != null:
		_play_stream(stream)
	else:
		_play_tone(220.0, 0.14, 0.35)

func play_paper() -> void:
	var stream: AudioStream = _cache.get("paper")
	if stream != null:
		_play_stream(stream, -4.0)
	else:
		_play_tone(1200.0, 0.06, 0.25)

func play_knock() -> void:
	var stream: AudioStream = _cache.get("knock")
	if stream != null:
		_play_stream(stream)
	else:
		_play_tone(180.0, 0.12, 0.4)

func play_footstep() -> void:
	set_footsteps(true)

func set_footsteps(active: bool) -> void:
	if _step_player == null:
		return
	if active and _muted():
		active = false
	if active:
		if not _step_player.playing:
			_step_player.play()
	elif _step_player.playing:
		_step_player.stop()

func _connect_dialog_signals() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_signal("signal_requested"):
		if not dm.is_connected("signal_requested", _on_dialog_signal):
			dm.connect("signal_requested", _on_dialog_signal)

func _on_dialog_signal(signal_name: String, _dialog_id: String, _line_id: String) -> void:
	if signal_name == "Knock":
		play_knock()

func _setup_step_loop() -> void:
	_step_player = AudioStreamPlayer.new()
	_step_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_step_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	_step_player.volume_db = -8.0
	add_child(_step_player)
	var src: AudioStream = _cache.get("footstep")
	if src is AudioStreamWAV:
		var looped := (src as AudioStreamWAV).duplicate() as AudioStreamWAV
		looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
		looped.loop_begin = 0
		looped.loop_end = int(looped.get_length() * looped.mix_rate)
		_step_player.stream = looped
	elif src != null:
		_step_player.stream = src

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

func play_alarm() -> void:
	if _muted():
		return
	for i in 3:
		_play_tone(1180.0, 0.16, 0.45)
		await get_tree().create_timer(0.24).timeout
	_play_tone(1560.0, 0.22, 0.4)

func play_notification() -> void:
	if _muted():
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
	if _muted():
		return
	var p := _next_player()
	if p == null:
		return
	var rate := 22050
	var frames := int(rate * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / rate
		var env := 1.0 - float(i) / frames
		var s := sin(TAU * freq * t) * volume * env
		var v := int(clampf(s, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	p.stream = stream
	p.volume_db = 0.0
	p.pitch_scale = 1.0
	p.play()

extends Control

const FRAMES_DIR := "res://assets/animations/phone/frames"
const FRAMES_SWITCH_DIR := "res://assets/animations/phone/frames.01"
const FRAMES_RESOURCE := "res://assets/animations/phone/phone_frames.tres"
const ANIM_OUT := "phone_out"
const ANIM_SWITCH := "phone_switch"
const BASE_W := 1280.0
const BASE_H := 720.0
const FPS := 24.0

@export_group("Viewmodel Bobbing")
@export var bob_enabled: bool = true
@export var bob_frequency: float = 1.1
@export var bob_horizontal: float = 4.5
@export var bob_vertical: float = 3.5
@export var bob_roll: float = 0.01
@export var bob_smooth: float = 8.0
@export var bob_reference_speed: float = 5.0
@export var bob_margin: float = 0.0

var anim: AnimatedSprite2D = null
var video: VideoStreamPlayer = null

var intro_active: bool = false

var _phone_visible: bool = false
var _use_frames: bool = false
var _has_switch: bool = false
var _putting_away: bool = false

var _player: Node = null
var _anim_base_position := Vector2.ZERO
var _anim_base_rotation: float = 0.0
var _anim_scale: float = 1.0
var _bob_time: float = 0.0
var _bob_weight: float = 0.0
var _bob_offset := Vector2.ZERO
var _bob_roll: float = 0.0

var _phone_hint: Label = null
var _hint_layer: CanvasLayer = null

@onready var screen: Control = get_node_or_null("PhoneLayer/PhoneAnim/PhoneScreen")

func _ready() -> void:
	add_to_group("player_ui")
	anim = get_node_or_null("PhoneLayer/PhoneAnim") as AnimatedSprite2D
	video = get_node_or_null("PhoneLayer/PhoneVideo") as VideoStreamPlayer
	if anim != null:
		anim.hide()
	if video != null:
		video.hide()
	_use_frames = anim != null and _prepare_frames()
	_has_switch = _use_frames and _has_frames(ANIM_SWITCH)
	if _use_frames:
		anim.animation_finished.connect(_on_anim_finished)
	elif video != null:
		video.finished.connect(_on_video_finished)
		push_warning("PlayerUi: brak klatek PNG — 'phoneout' używa fallbacku wideo, 'phoneswitch' tylko przełącza aplikację.")
	else:
		push_error("PlayerUi: brak klatek PNG i brak node'a wideo — telefon nie zadziała.")
	if not _has_switch and _use_frames:
		push_warning("PlayerUi: brak klatek w %s — 'phoneswitch' tylko przełącza aplikację." % FRAMES_SWITCH_DIR)
	if anim != null:
		_anim_base_rotation = anim.rotation
		if not get_viewport().size_changed.is_connected(_fit_anim):
			get_viewport().size_changed.connect(_fit_anim)
		_fit_anim()
	_build_phone_hint()
	_refresh_phone_hint()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_on_phone_settings_changed)

func _process(delta: float) -> void:
	_update_bob(delta)
	_refresh_phone_hint()

func _unhandled_input(event: InputEvent) -> void:
	if intro_active:
		return
	if event.is_action_pressed("phoneout"):
		if _is_dialog_active():
			return
		toggle_phone()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("phoneswitch"):
		if _is_dialog_active():
			return
		switch_phone()
		get_viewport().set_input_as_handled()

func _build_phone_hint() -> void:
	_hint_layer = CanvasLayer.new()
	_hint_layer.name = "PhoneHintLayer"
	_hint_layer.layer = 30
	add_child(_hint_layer)
	_phone_hint = Label.new()
	_phone_hint.name = "PhoneHint"
	_phone_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_phone_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_phone_hint.add_theme_color_override("font_color", Color(0.93, 0.90, 0.83))
	_phone_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_phone_hint.add_theme_constant_override("outline_size", 6)
	_phone_hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_phone_hint.anchor_left = 0.0
	_phone_hint.anchor_top = 1.0
	_phone_hint.anchor_right = 0.0
	_phone_hint.anchor_bottom = 1.0
	_phone_hint.offset_left = 16.0
	_phone_hint.offset_top = -44.0
	_phone_hint.offset_right = 900.0
	_phone_hint.offset_bottom = -12.0
	_phone_hint.visible = true
	_hint_layer.add_child(_phone_hint)
	_apply_phone_hint_settings()
	_refresh_phone_hint()

func _on_phone_settings_changed(_key: String) -> void:
	_apply_phone_hint_settings()

func _apply_phone_hint_settings() -> void:
	if _phone_hint == null:
		return
	var ts := 1.0
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		ts = clampf(float(sm.get("text_scale")), 1.0, 1.5)
	_phone_hint.add_theme_font_size_override("font_size", maxi(14, int(16 * ts)))

func _refresh_phone_hint() -> void:
	if _phone_hint == null:
		return
	if _phone_visible:
		_phone_hint.text = Localization.t("F — schowaj · G — zmień apkę · Q — latarka")
	else:
		_phone_hint.text = Localization.t("F — telefon")
	_phone_hint.visible = true

func _is_dialog_active() -> bool:
	var manager := get_node_or_null("/root/DialogManager")
	return manager != null and bool(manager.get("is_active"))

func toggle_phone() -> void:
	if not _phone_visible:
		show_phone()
	else:
		hide_phone()

func get_phone_screen() -> Control:
	if screen == null:
		screen = get_node_or_null("PhoneLayer/PhoneAnim/PhoneScreen") as Control
	return screen

func show_phone() -> void:
	_phone_visible = true
	_putting_away = false
	_hide_screen()
	_set_player_phone_mode(true)
	if _instant_show():
		if anim != null:
			anim.show()
			anim.stop()
			anim.frame = maxi(0, _frame_count(ANIM_OUT) - 1)
		_show_screen(false)
		return
	if _use_frames and anim != null:
		anim.show()
		var from := -1
		if anim.is_playing() and anim.animation == ANIM_OUT:
			from = anim.frame
		anim.play(ANIM_OUT)
		if from >= 0:
			anim.frame = clampi(from, 0, _frame_count(ANIM_OUT) - 1)
	elif video != null:
		video.show()
		video.play()
	else:
		_phone_visible = false
		_set_player_phone_mode(false)
		push_warning("PlayerUi: nie ma czego odtworzyć (brak klatek i brak wideo).")

func hide_phone() -> void:
	_hide_screen()
	_set_player_phone_mode(false)
	if _instant_show():
		_phone_visible = false
		_putting_away = false
		if anim != null:
			anim.stop()
			anim.hide()
		if video != null:
			video.stop()
			video.hide()
		return
	if _use_frames and anim != null and anim.visible:
		if anim.animation == ANIM_SWITCH and anim.is_playing():
			anim.stop()
			anim.hide()
			_phone_visible = false
			_putting_away = false
			return
		_putting_away = true
		_phone_visible = false
		var from := -1
		if anim.is_playing() and anim.animation == ANIM_OUT:
			from = anim.frame
		anim.play_backwards(ANIM_OUT)
		if from >= 0:
			anim.frame = clampi(from, 0, _frame_count(ANIM_OUT) - 1)
		return
	_phone_visible = false
	_putting_away = false
	if anim != null and anim.visible:
		anim.stop()
		anim.hide()
	if video != null and video.visible:
		video.stop()
		video.hide()

func switch_phone() -> void:
	if anim == null:
		return
	if not _phone_visible:
		show_phone()
		return
	if anim.is_playing():
		return
	if not _use_frames or not _has_switch:
		_cycle_app()
		return
	_putting_away = false
	_hide_screen()
	anim.show()
	anim.play(ANIM_SWITCH)

func _cycle_app() -> void:
	if screen != null and screen.has_method("next_app"):
		screen.call("next_app")

func _frame_count(anim_name: String) -> int:
	if anim == null or anim.sprite_frames == null:
		return 0
	if not anim.sprite_frames.has_animation(anim_name):
		return 0
	return anim.sprite_frames.get_frame_count(anim_name)

func _on_anim_finished() -> void:
	if _putting_away:
		_putting_away = false
		_phone_visible = false
		if anim != null:
			anim.stop()
			anim.hide()
		return
	if anim != null and anim.animation == ANIM_SWITCH:
		_cycle_app()
	if _phone_visible:
		_show_screen(false)

func _on_video_finished() -> void:
	if _phone_visible:
		_show_screen(false)

func _show_screen(reset: bool = true) -> void:
	if screen != null and screen.has_method("show_screen"):
		screen.call("show_screen", false, reset)

func _hide_screen(reset: bool = true) -> void:
	if screen != null and screen.has_method("hide_screen"):
		screen.call("hide_screen", reset)

func _set_player_phone_mode(open: bool) -> void:
	for player in get_tree().get_nodes_in_group("player"):
		if "phone_open" in player:
			player.set("phone_open", open)

func _prepare_frames() -> bool:
	_load_baked_frames()
	if not _has_frames(ANIM_OUT):
		_build_frames_animation(FRAMES_DIR, ANIM_OUT)
	if not _has_frames(ANIM_SWITCH):
		_build_frames_animation(FRAMES_SWITCH_DIR, ANIM_SWITCH)
	return _has_frames(ANIM_OUT)

func _has_frames(anim_name: String) -> bool:
	return anim != null and anim.sprite_frames != null \
		and anim.sprite_frames.has_animation(anim_name) \
		and anim.sprite_frames.get_frame_count(anim_name) > 0

func _load_baked_frames() -> void:
	if anim == null or anim.sprite_frames != null:
		return
	if not ResourceLoader.exists(FRAMES_RESOURCE):
		return
	var frames := load(FRAMES_RESOURCE) as SpriteFrames
	if frames == null:
		push_warning("PlayerUi: nie mogę wczytać %s." % FRAMES_RESOURCE)
		return
	anim.sprite_frames = frames

func _build_frames_animation(folder: String, anim_name: String) -> bool:
	if anim == null or not DirAccess.dir_exists_absolute(folder):
		return false
	var pngs := _frame_files(folder)
	if pngs.is_empty():
		return false
	if anim.sprite_frames == null:
		var frames := SpriteFrames.new()
		frames.remove_animation("default")
		anim.sprite_frames = frames
	if not anim.sprite_frames.has_animation(anim_name):
		anim.sprite_frames.add_animation(anim_name)
	anim.sprite_frames.set_animation_speed(anim_name, FPS)
	anim.sprite_frames.set_animation_loop(anim_name, false)
	for f in pngs:
		var tex := load(folder + "/" + f) as Texture2D
		if tex == null:
			push_warning("PlayerUi: nie mogę wczytać klatki %s/%s." % [folder, f])
			continue
		anim.sprite_frames.add_frame(anim_name, tex)
	return anim.sprite_frames.get_frame_count(anim_name) > 0

func _frame_files(folder: String) -> PackedStringArray:
	var out: Array[String] = []
	var seen := {}
	for file_name in DirAccess.get_files_at(folder):
		var clean := file_name
		if clean.to_lower().ends_with(".import"):
			clean = clean.substr(0, clean.length() - 7)
		if not clean.to_lower().ends_with(".png"):
			continue
		if seen.has(clean):
			continue
		seen[clean] = true
		out.append(clean)
	out.sort()
	return PackedStringArray(out)

func _fit_anim() -> void:
	if anim == null:
		return
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return
	var s := maxf(vp_size.x / BASE_W, vp_size.y / BASE_H)
	_anim_base_position = Vector2(
		vp_size.x - BASE_W * 0.5 * s - bob_margin * s,
		vp_size.y * 0.5
	)
	_anim_scale = s
	anim.scale = Vector2(s, s)
	_apply_anim_transform()

func _update_bob(delta: float) -> void:
	if anim == null or not bob_enabled:
		return
	if _reduce_motion():
		_anim_offset_reset()
		return

	var speed_ratio := 0.0
	if _phone_visible and anim.visible:
		var body := _get_player() as CharacterBody3D
		if body != null and body.is_on_floor():
			var velocity: Vector3 = body.velocity
			var horizontal := Vector2(velocity.x, velocity.z).length()
			speed_ratio = clampf(horizontal / maxf(bob_reference_speed, 0.001), 0.0, 1.0)

	_bob_weight = move_toward(_bob_weight, speed_ratio, delta * bob_smooth)
	if _bob_weight <= 0.0 and speed_ratio <= 0.0:
		_bob_time = 0.0
		_bob_offset = Vector2.ZERO
		_bob_roll = 0.0
	else:
		_bob_time += delta * TAU * bob_frequency * speed_ratio
		var sway := sin(_bob_time)
		var step := -absf(sin(_bob_time * 2.0))
		_bob_offset = Vector2(sway * bob_horizontal, step * bob_vertical) * _bob_weight * _anim_scale
		_bob_roll = sway * bob_roll * _bob_weight

	_apply_anim_transform()

func _get_player() -> Node:
	if is_instance_valid(_player):
		return _player
	if not is_inside_tree():
		return null
	_player = get_tree().get_first_node_in_group("player")
	return _player

func _apply_anim_transform() -> void:
	if anim == null:
		return
	anim.position = _anim_base_position + _bob_offset
	anim.rotation = _anim_base_rotation + _bob_roll

func _reduce_motion() -> bool:
	return false

func _anim_offset_reset() -> void:
	_bob_time = 0.0
	_bob_weight = 0.0
	_bob_offset = Vector2.ZERO
	_bob_roll = 0.0
	_apply_anim_transform()

func _instant_show() -> bool:
	return _reduce_motion()

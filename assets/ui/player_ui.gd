extends Control

const FRAMES_DIR := "res://assets/animations/phone/frames"
const ANIM_NAME := "phone_out"
const BASE_W := 1280.0
const BASE_H := 720.0
const FPS := 24.0

var anim: AnimatedSprite2D = null
var video: VideoStreamPlayer = null

var _phone_visible: bool = false
var _use_frames: bool = false


func _ready() -> void:
	anim = get_node_or_null("PhoneLayer/PhoneAnim") as AnimatedSprite2D
	video = get_node_or_null("PhoneLayer/PhoneVideo") as VideoStreamPlayer
	if anim != null:
		anim.hide()
	if video != null:
		video.hide()
	_use_frames = anim != null and _build_frames_animation()
	if _use_frames:
		anim.animation_finished.connect(_on_anim_finished)
	elif video != null:
		video.finished.connect(_on_video_finished)
		if DirAccess.dir_exists_absolute(FRAMES_DIR):
			push_warning("PlayerUi: brak klatek PNG w %s — używam fallbacku wideo." % FRAMES_DIR)
		else:
			push_warning("PlayerUi: folder %s nie istnieje — używam fallbacku wideo." % FRAMES_DIR)
	else:
		push_error("PlayerUi: brak klatek PNG i brak node'a wideo — telefon nie zadziała.")
	if anim != null:
		if not get_viewport().size_changed.is_connected(_fit_anim):
			get_viewport().size_changed.connect(_fit_anim)
		_fit_anim()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("phoneout"):
		toggle_phone()
		get_viewport().set_input_as_handled()


func toggle_phone() -> void:
	if not _phone_visible:
		show_phone()
	else:
		hide_phone()


func show_phone() -> void:
	_phone_visible = true
	if _use_frames and anim != null:
		anim.show()
		anim.play(ANIM_NAME)
	elif video != null:
		video.show()
		video.play()
	else:
		_phone_visible = false
		push_warning("PlayerUi: nie ma czego odtworzyć (brak klatek i brak wideo).")


func hide_phone() -> void:
	_phone_visible = false
	if anim != null and anim.visible:
		anim.stop()
		anim.hide()
	if video != null and video.visible:
		video.stop()
		video.hide()


func _on_anim_finished() -> void:
	# Keep the last frame visible (phone stays out) until "phoneout" is pressed again.
	pass


func _on_video_finished() -> void:
	# Fallback video: same hold-last-frame behaviour.
	pass


## Scans FRAMES_DIR for PNGs, builds a non-looping SpriteFrames animation.
## Returns true when at least one frame was loaded.
func _build_frames_animation() -> bool:
	if not DirAccess.dir_exists_absolute(FRAMES_DIR):
		return false
	var files: PackedStringArray = DirAccess.get_files_at(FRAMES_DIR)
	var pngs: Array[String] = []
	for f in files:
		if f.to_lower().ends_with(".png"):
			pngs.append(f)
	if pngs.is_empty():
		return false
	pngs.sort()
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	frames.add_animation(ANIM_NAME)
	frames.set_animation_speed(ANIM_NAME, FPS)
	frames.set_animation_loop(ANIM_NAME, false)
	for f in pngs:
		var tex := load(FRAMES_DIR + "/" + f) as Texture2D
		if tex == null:
			push_warning("PlayerUi: nie mogę wczytać klatki %s/%s." % [FRAMES_DIR, f])
			continue
		frames.add_frame(ANIM_NAME, tex)
	if frames.get_frame_count(ANIM_NAME) == 0:
		return false
	anim.frames = frames
	return true


## Fullscreen aspect-fill for the overlay: covers the screen, keeps 16:9.
func _fit_anim() -> void:
	if anim == null:
		return
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return
	anim.position = vp_size * 0.5
	var s := maxf(vp_size.x / BASE_W, vp_size.y / BASE_H)
	anim.scale = Vector2(s, s)

extends Control
## Player phone UI.
##
## "phoneout" (F) — pulls the phone out: plays FRAMES_DIR
##     (e.g. wyciaganie_telefonu0001.png … 0043.png). Second press plays it
##     in reverse (puts the phone down) and hides it at the end.
## "phoneswitch" (G) — plays FRAMES_SWITCH_DIR ("frames.01",
##     e.g. wyciaganie_telefonu0043.png … 0054.png): the on-phone gesture.
##     If the phone is hidden, it appears first, then the gesture plays.
##
## Frames are PNG with alpha exported from Blender (RGBA, Film → Transparent),
## zero-padded so alphabetical order == frame order. Played via AnimatedSprite2D,
## aspect-fill, game world stays visible behind the hand+phone.
##
## Fallback: if the pull-out frames folder is empty/missing but the scene contains
## a VideoStreamPlayer at PhoneLayer/PhoneVideo, "phoneout" plays that instead
## ("phoneswitch" needs frames and does nothing in fallback mode).
##
## Both nodes are optional: missing nodes are tolerated (get_node_or_null),
## so editing the scene can never crash _ready() again.

const FRAMES_DIR := "res://assets/animations/phone/frames"
const FRAMES_SWITCH_DIR := "res://assets/animations/phone/frames.01"
const ANIM_OUT := "phone_out"
const ANIM_SWITCH := "phone_switch"
const BASE_W := 1280.0
const BASE_H := 720.0
const FPS := 24.0

var anim: AnimatedSprite2D = null
var video: VideoStreamPlayer = null

var _phone_visible: bool = false
var _use_frames: bool = false
var _has_switch: bool = false
var _putting_away: bool = false
var _prev_mouse_mode: int = Input.MOUSE_MODE_CAPTURED

@onready var screen: Control = get_node_or_null("PhoneLayer/PhoneAnim/PhoneScreen")


func _ready() -> void:
	anim = get_node_or_null("PhoneLayer/PhoneAnim") as AnimatedSprite2D
	video = get_node_or_null("PhoneLayer/PhoneVideo") as VideoStreamPlayer
	if anim != null:
		anim.hide()
	if video != null:
		video.hide()
	_use_frames = anim != null and _build_frames_animation(FRAMES_DIR, ANIM_OUT)
	_has_switch = _use_frames and _build_frames_animation(FRAMES_SWITCH_DIR, ANIM_SWITCH)
	if _use_frames:
		anim.animation_finished.connect(_on_anim_finished)
	elif video != null:
		video.finished.connect(_on_video_finished)
		push_warning("PlayerUi: brak klatek PNG — 'phoneout' używa fallbacku wideo, 'phoneswitch' nieaktywny.")
	else:
		push_error("PlayerUi: brak klatek PNG i brak node'a wideo — telefon nie zadziała.")
	if not _has_switch and _use_frames:
		push_warning("PlayerUi: brak klatek w %s — 'phoneswitch' nieaktywny." % FRAMES_SWITCH_DIR)
	if anim != null:
		if not get_viewport().size_changed.is_connected(_fit_anim):
			get_viewport().size_changed.connect(_fit_anim)
		_fit_anim()


func _unhandled_input(event: InputEvent) -> void:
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


func _is_dialog_active() -> bool:
	var manager := get_node_or_null("/root/DialogManager")
	return manager != null and bool(manager.get("is_active"))


func toggle_phone() -> void:
	if not _phone_visible:
		show_phone()
	else:
		hide_phone()


func show_phone() -> void:
	_phone_visible = true
	_putting_away = false
	_hide_screen()
	_set_player_phone_mode(true)
	if _use_frames and anim != null:
		anim.show()
		anim.play(ANIM_OUT)
	elif video != null:
		video.show()
		video.play()
	else:
		_phone_visible = false
		_set_player_phone_mode(false)
		push_warning("PlayerUi: nie ma czego odtworzyć (brak klatek i brak wideo).")


func hide_phone() -> void:
	_hide_screen()
	if _use_frames and anim != null and anim.visible:
		# Put the phone down: reverse the pull-out animation, hide when done.
		# Player/mouse stay locked until the hand is gone (see _on_anim_finished).
		_putting_away = true
		_phone_visible = false
		# Note: play_backwards() always starts at the last frame. If F is hit
		# mid pull-out this jumps to phone-fully-out first, then puts it away.
		anim.play_backwards(ANIM_OUT)
		return
	_phone_visible = false
	_putting_away = false
	_set_player_phone_mode(false)
	if anim != null and anim.visible:
		anim.stop()
		anim.hide()
	if video != null and video.visible:
		video.stop()
		video.hide()


## "phoneswitch" (G): phone appears if hidden, then the switch gesture plays once.
func switch_phone() -> void:
	if not _has_switch or anim == null:
		return
	_putting_away = false
	if not _phone_visible:
		_phone_visible = true
		_set_player_phone_mode(true)
	# The gesture frames draw the thumb over the screen; hide the UI so the hand
	# stays visible, then bring the screen back when the animation ends.
	_hide_screen(false)
	anim.show()
	anim.play(ANIM_SWITCH)


func _on_anim_finished() -> void:
	# Reverse pull-out done: hand is gone, hide everything and unlock the player.
	if _putting_away:
		_putting_away = false
		_phone_visible = false
		if anim != null:
			anim.stop()
			anim.hide()
		_set_player_phone_mode(false)
		return
	# Hold the last frame (phone stays out / gesture end pose)
	# until "phoneout" hides it or another animation plays.
	if _phone_visible:
		# After the swipe gesture keep the page the player was on.
		_show_screen(anim == null or anim.animation != ANIM_SWITCH)


func _on_video_finished() -> void:
	# Fallback video: same hold-last-frame behaviour.
	if _phone_visible:
		_show_screen()


func _show_screen(reset: bool = true) -> void:
	if screen != null and screen.has_method("show_screen"):
		screen.call("show_screen", false, reset)


func _hide_screen(reset: bool = true) -> void:
	if screen != null and screen.has_method("hide_screen"):
		screen.call("hide_screen", reset)


## While the phone is out the player must not walk or look around, and the
## cursor is released so the screen can be used with the mouse.
func _set_player_phone_mode(open: bool) -> void:
	for player in get_tree().get_nodes_in_group("player"):
		if "phone_open" in player:
			player.set("phone_open", open)
	if open:
		_prev_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _prev_mouse_mode


## Loads all PNGs from a folder into a non-looping SpriteFrames animation.
## Creates the SpriteFrames resource on first call, appends on the second.
## Returns true when at least one frame was loaded.
func _build_frames_animation(folder: String, anim_name: String) -> bool:
	if anim == null or not DirAccess.dir_exists_absolute(folder):
		return false
	var files: PackedStringArray = DirAccess.get_files_at(folder)
	var pngs: Array[String] = []
	for f in files:
		if f.to_lower().ends_with(".png"):
			pngs.append(f)
	if pngs.is_empty():
		return false
	pngs.sort()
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

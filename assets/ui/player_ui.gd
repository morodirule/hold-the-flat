extends Control
## Player phone UI — plays the phone pull-out animation when "phoneout" (F) is pressed.

@onready var video: VideoStreamPlayer = $PhoneLayer/VideoStreamPlayer

var _phone_visible: bool = false


func _ready() -> void:
	video.hide()
	video.finished.connect(_on_video_finished)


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
	video.show()
	video.play()


func hide_phone() -> void:
	_phone_visible = false
	video.stop()
	video.hide()


func _on_video_finished() -> void:
	# Keep the last frame visible (phone stays out) until "phoneout" is pressed again.
	pass

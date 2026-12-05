extends CharacterBody3D


const SPEED = 5.0
const JUMP_VELOCITY = 4.5

@export var mouse_sensitivity := 0.0025
@export var min_pitch_deg := -89.0
@export var max_pitch_deg := 89.0

## Ustawiane przez DialogManager — blokuje ruch i rozglądanie w trakcie dialogu.
var input_locked: bool = false
## Ustawiane przez PlayerUi — telefon jest wyciągnięty. Ruch i rozglądanie
## działają nadal; latarka jest dostępna wyłącznie z telefonem.
var phone_open: bool = false

@onready var camera: Camera3D = $Camera3D
@onready var flashlight: SpotLight3D = $SpotLight3D


func _ready() -> void:
	add_to_group("player")
	_capture_mouse()


func _capture_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if input_locked:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		# Normal case: pointer is locked, use relative motion directly.
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_apply_look(motion.relative)
		# Fallback: let the user drag-to-look while holding right mouse,
		# so camera still moves even if pointer lock was blocked (web, etc.).
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_apply_look(motion.relative)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			# Browsers only allow pointer lock from a user gesture, so
			# clicking is the reliable way to grab the mouse.
			_capture_mouse()


func _apply_look(relative: Vector2) -> void:
	# Yaw on the body, pitch on the camera (first-person mouse look).
	rotate_y(-relative.x * mouse_sensitivity)
	camera.rotate_x(-relative.y * mouse_sensitivity)
	camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func _process(_delta: float) -> void:
	# Q toggles the flashlight while the phone is out. Putting the phone away
	# clears phone_open immediately, so the light goes out on the F press.
	if phone_open:
		if Input.is_action_just_pressed("flashlight"):
			flashlight.visible = not flashlight.visible
	elif flashlight.visible:
		flashlight.visible = false
	# The beam follows the camera pitch/yaw, but keeps its own scene offset
	# (position) so it looks like it shines out through the phone.
	if flashlight.visible:
		flashlight.global_rotation = camera.global_rotation

	if input_locked:
		return
	# The cursor is never shown during normal play — keep it captured.
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capture_mouse()


func _physics_process(delta: float) -> void:
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	if input_locked:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
		move_and_slide()
		return

	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	var input_dir := Input.get_vector("left", "right", "forwards", "backwards")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	move_and_slide()

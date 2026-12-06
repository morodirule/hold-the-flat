extends CharacterBody3D

const SpawnManager := preload("res://assets/scripts/spawn_manager.gd")

const SPEED = 4.0
const JUMP_VELOCITY = 4.5

@export var mouse_sensitivity := 0.0025
@export var min_pitch_deg := -89.0
@export var max_pitch_deg := 89.0
@export var gamepad_look_speed := 2.2

## Ustawiane przez DialogManager — blokuje ruch i rozglądanie w trakcie dialogu.
var input_locked: bool = false
## Ustawiane przez PlayerUi — telefon jest wyciągnięty. Ruch i rozglądanie
## działają nadal; latarka (Q) działa tylko przy wyjętym telefonie.
var phone_open: bool = false
## Opcja dostępności: odwrócenie osi Y (z SettingsManager).
var invert_y: bool = false

## Kroki (assets/sounds/kroki.wav): odstęp między odtworzeniami w ruchu.

@onready var camera: Camera3D = $Camera3D
@onready var flashlight: SpotLight3D = $SpotLight3D


func _ready() -> void:
	add_to_group("player")
	# Marker dla systemów atmosfery: nie traktuj latarki jako lampy sceny.
	if flashlight != null:
		flashlight.add_to_group("player_flashlight")
	_apply_spawn_point()
	_apply_settings()
	_capture_mouse()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_on_settings_changed)


## Przejście między scenami ustawia SpawnManager.next_spawn (np. "piwnica"),
## a poziom ma węzeł SpawnPoints z Marker3D o tej nazwie. Bez markera zostaje
## domyślna pozycja gracza z sceny.
func _apply_spawn_point() -> void:
	var spawn_id := SpawnManager.take_spawn()
	if spawn_id == "":
		return
	var points := get_parent().get_node_or_null("SpawnPoints")
	if points == null:
		return
	var marker := points.get_node_or_null(spawn_id) as Node3D
	if marker == null:
		return
	global_position = marker.global_position
	global_rotation.y = marker.global_rotation.y
	# Historia przybycia: wejście na klatkę od strony piwnicy (spawn
	# "piwnica") znaczy, że gracz właśnie wyszedł z piwnicy. Kasjusz
	# Dnia 1 czeka na to + regulamin na ścianie recepcji.
	if spawn_id == "piwnica":
		var dm := get_node_or_null("/root/DialogManager")
		if dm != null:
			var flags: Dictionary = dm.get("flags")
			flags["left_basement"] = true


func _on_settings_changed(_key: String) -> void:
	_apply_settings()


func _apply_settings() -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	if sm == null:
		return
	mouse_sensitivity = clampf(float(sm.get("mouse_sensitivity")), 0.0005, 0.005)
	invert_y = bool(sm.get("invert_y"))
	gamepad_look_speed = clampf(float(sm.get("gamepad_look_speed")), 0.5, 5.0)
	if is_instance_valid(camera):
		camera.fov = clampf(float(sm.get("fov")), 60.0, 90.0)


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
	var y_mult := -1.0 if invert_y else 1.0
	rotate_y(-relative.x * mouse_sensitivity)
	camera.rotate_x(y_mult * -relative.y * mouse_sensitivity)
	camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))


func _process(delta: float) -> void:
	_update_gamepad_look(delta)
	# Q przełącza latarkę tylko przy wyjętym telefonie (świeci przez telefon).
	# Schowanie telefonu gasi latarkę, żeby nie świeciła "znikąd".
	if Input.is_action_just_pressed("flashlight") and phone_open:
		flashlight.visible = not flashlight.visible
	if not phone_open and flashlight.visible:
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
	if not is_on_floor():
		velocity += get_gravity() * delta

	if input_locked:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
		move_and_slide()
		_set_footsteps(false)
		return

	var input_dir := Input.get_vector("left", "right", "forwards", "backwards")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	move_and_slide()
	_set_footsteps(direction.length() > 0.1 and is_on_floor())


func _exit_tree() -> void:
	_set_footsteps(false)


func _set_footsteps(active: bool) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("set_footsteps"):
		am.call("set_footsteps", active)


## Prawy analog (look_*): pełna obsługa pada. Martwa strefa z InputMap.
func _update_gamepad_look(delta: float) -> void:
	if input_locked:
		return
	# Telefon jest wyjęty: prawy drążek przewija treść ekranu telefonu
	# (PhoneScreen), zamiast obracać kamerę pod nakładką UI. Mysz dalej działa.
	if phone_open:
		return
	var x := Input.get_action_strength("look_right") - Input.get_action_strength("look_left")
	var y := Input.get_action_strength("look_down") - Input.get_action_strength("look_up")
	if absf(x) < 0.01 and absf(y) < 0.01:
		return
	var y_mult := -1.0 if invert_y else 1.0
	rotate_y(-x * gamepad_look_speed * delta)
	camera.rotate_x(y_mult * -y * gamepad_look_speed * delta)
	camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

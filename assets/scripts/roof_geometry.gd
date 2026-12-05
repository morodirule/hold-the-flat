extends Node3D
## Proceduralna geometria dachu dla ENDING 1 (dach.tscn).
##
## Scena nie używa zewnętrznego modelu — dach, wieżowiec, miasto w tle
## i śmigłowiec są budowane z prostych brył, żeby finał dało się uruchomić
## bez dodatkowych assetów. Śmigłowiec animuje się tutaj (wiry, światła,
## delikatne unoszenie), a `dach_ending.gd` steruje wysokością odlotu.

const CONCRETE_TEXTURE: Texture2D = preload("res://assets/models/korytarz_concrete.png")
const PLASTER_TEXTURE: Texture2D = preload("res://assets/models/korytarz_plaster.png")
const CITY_SHADER: Shader = preload("res://assets/shaders/roof_city.gdshader")
const SIGN_FONT: Font = preload("res://assets/fonts/Video.otf")

const ROOF_WIDTH := 36.0
const ROOF_DEPTH := 24.0
const ROOF_THICKNESS := 0.4
const PARAPET_HEIGHT := 1.25
const PARAPET_THICKNESS := 0.4
const GROUND_Y := -30.0
const HELIPAD_CENTER := Vector3(4.0, 0.0, 4.0)
const HELI_HOME := Vector3(4.0, 4.35, 4.0)

var helicopter: Node3D = null

var _main_rotor: Node3D = null
var _tail_rotor: Node3D = null
var _beacon: OmniLight3D = null
var _nav_lights: Array[OmniLight3D] = []
var _time := 0.0
var _lift := 0.0

var _concrete: StandardMaterial3D
var _concrete_dark: StandardMaterial3D
var _plaster: StandardMaterial3D
var _metal: StandardMaterial3D
var _dark_metal: StandardMaterial3D
var _white_paint: StandardMaterial3D
var _heli_body: StandardMaterial3D
var _heli_accent: StandardMaterial3D
var _glass: StandardMaterial3D
var _red_light: StandardMaterial3D
var _green_light: StandardMaterial3D
var _ground: StandardMaterial3D
var _city_materials: Array[ShaderMaterial] = []


func _ready() -> void:
	_build_materials()
	_build_roof()
	_build_stair_hut()
	_build_roof_props()
	_build_city()
	_build_helicopter()


func _process(delta: float) -> void:
	_time += delta
	if _main_rotor != null:
		_main_rotor.rotate_y(delta * (12.0 + _lift * 1.7))
	if _tail_rotor != null:
		_tail_rotor.rotate_x(delta * (24.0 + _lift * 2.0))
	if helicopter != null:
		var bob := sin(_time * 1.6) * 0.13
		helicopter.position = Vector3(HELI_HOME.x, HELI_HOME.y + bob + _lift, HELI_HOME.z)
		helicopter.rotation.z = sin(_time * 0.8) * 0.012
	for i in _nav_lights.size():
		var light := _nav_lights[i]
		if is_instance_valid(light):
			light.light_energy = 0.35 + 0.65 * maxf(0.0, sin(_time * 2.6 + float(i) * PI))
	if _beacon != null:
		var pulse := pow(maxf(0.0, sin(_time * 2.1)), 5.0)
		_beacon.light_energy = 0.4 + 2.4 * pulse


## Wywoływane przez reżysera finału: dodatkowa wysokość odlotu śmigłowca.
func set_lift(value: float) -> void:
	_lift = maxf(0.0, value)


# ------------------------------------------------------------------ materiały

func _build_materials() -> void:
	_concrete = _standard(Color(0.88, 0.88, 0.86), 0.0, 0.96, CONCRETE_TEXTURE)
	_concrete_dark = _standard(Color(0.58, 0.59, 0.59), 0.0, 0.98, CONCRETE_TEXTURE)
	_plaster = _standard(Color(0.76, 0.72, 0.65), 0.0, 0.95, PLASTER_TEXTURE)
	_metal = _standard(Color(0.42, 0.45, 0.48), 0.72, 0.42)
	_dark_metal = _standard(Color(0.17, 0.18, 0.19), 0.62, 0.5)
	_white_paint = _standard(Color(0.88, 0.87, 0.8), 0.12, 0.62)
	_heli_body = _standard(Color(0.1, 0.13, 0.17), 0.55, 0.28)
	_heli_accent = _standard(Color(0.72, 0.73, 0.7), 0.35, 0.4)
	_glass = _standard(Color(0.015, 0.035, 0.055), 0.92, 0.08)
	_ground = _standard(Color(0.075, 0.08, 0.09), 0.0, 1.0)
	_red_light = _emissive(Color(1.0, 0.06, 0.02), 5.0)
	_green_light = _emissive(Color(0.15, 1.0, 0.25), 4.0)

	for i in 3:
		var mat := ShaderMaterial.new()
		mat.shader = CITY_SHADER
		mat.set_shader_parameter("base_color", [
			Color(0.05, 0.06, 0.08),
			Color(0.07, 0.075, 0.085),
			Color(0.045, 0.05, 0.07),
		][i])
		mat.set_shader_parameter("window_color", [
			Color(1.0, 0.66, 0.28),
			Color(0.65, 0.82, 1.0),
			Color(1.0, 0.78, 0.45),
		][i])
		_city_materials.append(mat)


func _standard(color: Color, metallic: float, roughness: float, texture: Texture2D = null) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if texture != null:
		mat.albedo_texture = texture
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.16, 0.16, 0.16)
	return mat


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


# ------------------------------------------------------------------ pomocnicze

func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)
	return inst


func _cylinder(parent: Node3D, node_name: String, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 1
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.material_override = mat
	parent.add_child(inst)
	return inst


func _sphere(parent: Node3D, node_name: String, scale: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.position = pos
	inst.scale = scale
	inst.material_override = mat
	parent.add_child(inst)
	return inst


func _collision(node_name: String, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	return body


# ------------------------------------------------------------------ dach

func _build_roof() -> void:
	_box(self, "RoofSurface", Vector3(ROOF_WIDTH, ROOF_THICKNESS, ROOF_DEPTH), Vector3(0.0, -ROOF_THICKNESS * 0.5, 0.0), _concrete)
	_collision("RoofFloorCollision", Vector3(ROOF_WIDTH, ROOF_THICKNESS, ROOF_DEPTH), Vector3(0.0, -ROOF_THICKNESS * 0.5, 0.0))

	var h := PARAPET_HEIGHT
	var t := PARAPET_THICKNESS
	var y := h * 0.5
	var half_w := ROOF_WIDTH * 0.5
	var half_d := ROOF_DEPTH * 0.5

	# Cztery ściany attyki (widoczne i kolizyjne), z metalową listwą na górze.
	_box(self, "ParapetNorth", Vector3(ROOF_WIDTH, h, t), Vector3(0.0, y, -half_d + t * 0.5), _concrete)
	_collision("ParapetNorthCollision", Vector3(ROOF_WIDTH, h, t), Vector3(0.0, y, -half_d + t * 0.5))
	_box(self, "ParapetSouth", Vector3(ROOF_WIDTH, h, t), Vector3(0.0, y, half_d - t * 0.5), _concrete)
	_collision("ParapetSouthCollision", Vector3(ROOF_WIDTH, h, t), Vector3(0.0, y, half_d - t * 0.5))
	_box(self, "ParapetWest", Vector3(t, h, ROOF_DEPTH), Vector3(-half_w + t * 0.5, y, 0.0), _concrete)
	_collision("ParapetWestCollision", Vector3(t, h, ROOF_DEPTH), Vector3(-half_w + t * 0.5, y, 0.0))
	_box(self, "ParapetEast", Vector3(t, h, ROOF_DEPTH), Vector3(half_w - t * 0.5, y, 0.0), _concrete)
	_collision("ParapetEastCollision", Vector3(t, h, ROOF_DEPTH), Vector3(half_w - t * 0.5, y, 0.0))

	_box(self, "ParapetNorthCap", Vector3(ROOF_WIDTH, 0.08, t + 0.06), Vector3(0.0, h + 0.04, -half_d + t * 0.5), _metal)
	_box(self, "ParapetSouthCap", Vector3(ROOF_WIDTH, 0.08, t + 0.06), Vector3(0.0, h + 0.04, half_d - t * 0.5), _metal)
	_box(self, "ParapetWestCap", Vector3(t + 0.06, 0.08, ROOF_DEPTH), Vector3(-half_w + t * 0.5, h + 0.04, 0.0), _metal)
	_box(self, "ParapetEastCap", Vector3(t + 0.06, 0.08, ROOF_DEPTH), Vector3(half_w - t * 0.5, h + 0.04, 0.0), _metal)

	# Dylatacje w betonie — kilka ciemnych pasów, żeby posadzka nie była płaska.
	for x in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		_box(self, "RoofJointX", Vector3(0.07, 0.02, ROOF_DEPTH - 0.8), Vector3(x, 0.03, 0.0), _concrete_dark)
	for z in [-6.0, 0.0, 6.0]:
		_box(self, "RoofJointZ", Vector3(ROOF_WIDTH - 0.8, 0.02, 0.07), Vector3(0.0, 0.032, z), _concrete_dark)

	_build_helipad()


func _build_helipad() -> void:
	var c := HELIPAD_CENTER
	_cylinder(self, "HelipadBase", 4.7, 0.06, Vector3(c.x, 0.03, c.z), _white_paint)
	_cylinder(self, "HelipadInner", 4.25, 0.07, Vector3(c.x, 0.05, c.z), _concrete_dark)
	# Białe „H” na środku.
	_box(self, "HelipadHLeft", Vector3(0.48, 0.03, 2.6), Vector3(c.x - 0.72, 0.1, c.z), _white_paint)
	_box(self, "HelipadHRight", Vector3(0.48, 0.03, 2.6), Vector3(c.x + 0.72, 0.1, c.z), _white_paint)
	_box(self, "HelipadHBar", Vector3(1.0, 0.03, 0.48), Vector3(c.x, 0.1, c.z), _white_paint)


# ------------------------------------------------------------------ klatka schodowa

func _build_stair_hut() -> void:
	var cx := -13.0
	var cz := -8.0
	var hx := 3.0
	var hz := 2.5
	var h := 3.2
	var y := h * 0.5

	_box(self, "HutWallWest", Vector3(0.3, h, hz * 2.0), Vector3(cx - hx, y, cz), _plaster)
	_collision("HutWallWestCollision", Vector3(0.3, h, hz * 2.0), Vector3(cx - hx, y, cz))
	_box(self, "HutWallEast", Vector3(0.3, h, hz * 2.0), Vector3(cx + hx, y, cz), _plaster)
	_collision("HutWallEastCollision", Vector3(0.3, h, hz * 2.0), Vector3(cx + hx, y, cz))
	_box(self, "HutWallBack", Vector3(hx * 2.0, h, 0.3), Vector3(cx, y, cz - hz), _plaster)
	_collision("HutWallBackCollision", Vector3(hx * 2.0, h, 0.3), Vector3(cx, y, cz - hz))

	# Front z otworem na drzwi (1.6 m szerokości).
	_box(self, "HutFrontLeft", Vector3(2.2, h, 0.3), Vector3(cx - 1.9, y, cz + hz), _plaster)
	_collision("HutFrontLeftCollision", Vector3(2.2, h, 0.3), Vector3(cx - 1.9, y, cz + hz))
	_box(self, "HutFrontRight", Vector3(2.2, h, 0.3), Vector3(cx + 1.9, y, cz + hz), _plaster)
	_collision("HutFrontRightCollision", Vector3(2.2, h, 0.3), Vector3(cx + 1.9, y, cz + hz))
	_box(self, "HutFrontLintel", Vector3(1.6, 0.7, 0.3), Vector3(cx, 2.85, cz + hz), _plaster)
	_collision("HutFrontLintelCollision", Vector3(1.6, 0.7, 0.3), Vector3(cx, 2.85, cz + hz))

	_box(self, "HutRoof", Vector3(hx * 2.0 + 0.4, 0.25, hz * 2.0 + 0.4), Vector3(cx, h + 0.125, cz), _concrete_dark)
	_box(self, "HutRoofCap", Vector3(hx * 2.0 + 0.5, 0.06, hz * 2.0 + 0.5), Vector3(cx, h + 0.28, cz), _metal)

	# Otwarte drzwi stalowe na zawiasie.
	var door_pivot := Node3D.new()
	door_pivot.name = "StairDoorPivot"
	door_pivot.position = Vector3(cx - 0.8, 0.0, cz + hz + 0.1)
	door_pivot.rotation_degrees.y = -108.0
	add_child(door_pivot)
	_box(door_pivot, "StairDoor", Vector3(0.08, 2.45, 1.55), Vector3(0.0, 1.25, 0.78), _dark_metal)
	_box(door_pivot, "StairDoorHandle", Vector3(0.05, 0.05, 0.18), Vector3(-0.08, 1.1, 1.48), _metal)

	# Tabliczka „DACH” nad wejściem.
	var sign := Label3D.new()
	sign.name = "HutSign"
	sign.text = "DACH"
	sign.font = SIGN_FONT
	sign.font_size = 96
	sign.pixel_size = 0.004
	sign.position = Vector3(cx, 3.0, cz + hz + 0.17)
	sign.modulate = Color(0.88, 0.87, 0.8)
	sign.outline_size = 10
	sign.outline_modulate = Color(0.06, 0.05, 0.04)
	add_child(sign)

	# Ciepłe światło w środku klatki.
	var warm := OmniLight3D.new()
	warm.name = "HutLight"
	warm.position = Vector3(cx, 2.5, cz)
	warm.light_color = Color(1.0, 0.72, 0.42)
	warm.light_energy = 1.1
	warm.omni_range = 6.5
	add_child(warm)


# ------------------------------------------------------------------ sprzęt na dachu

func _build_roof_props() -> void:
	_build_ac_unit("ACUnitA", Vector3(9.5, 0.0, -7.5))
	_build_ac_unit("ACUnitB", Vector3(14.0, 0.0, -2.5))
	_build_ac_unit("ACUnitC", Vector3(-3.0, 0.0, -9.0))

	# Kominy wentylacyjne.
	for pos in [Vector3(13.5, 0.0, 7.5), Vector3(16.0, 0.0, 8.5)]:
		_cylinder(self, "VentPipe", 0.32, 1.8, pos + Vector3(0, 0.9, 0), _metal)
		_cylinder(self, "VentCap", 0.46, 0.12, pos + Vector3(0, 1.86, 0), _dark_metal)

	# Zbiornik wody na nogach.
	var tank := Vector3(-15.0, 0.0, 7.5)
	for dx in [-1.0, 1.0]:
		for dz in [-1.0, 1.0]:
			_box(self, "TankLeg", Vector3(0.12, 2.2, 0.12), tank + Vector3(dx, 1.1, dz), _dark_metal)
	_cylinder(self, "WaterTank", 1.55, 2.9, tank + Vector3(0, 3.0, 0), _metal)
	_cylinder(self, "WaterTankCap", 1.62, 0.16, tank + Vector3(0, 4.5, 0), _dark_metal)
	_collision("WaterTankCollision", Vector3(2.8, 4.6, 2.8), tank + Vector3(0, 2.3, 0))

	# Świetliki.
	_box(self, "SkylightFrameA", Vector3(3.0, 0.14, 3.8), Vector3(10.0, 0.08, 0.0), _metal)
	_box(self, "SkylightGlassA", Vector3(2.6, 0.08, 3.4), Vector3(10.0, 0.17, 0.0), _glass)
	_box(self, "SkylightFrameB", Vector3(3.0, 0.14, 3.8), Vector3(-4.5, 0.08, 6.5), _metal)
	_box(self, "SkylightGlassB", Vector3(2.6, 0.08, 3.4), Vector3(-4.5, 0.17, 6.5), _glass)

	# Maszt antenowy z migającym światłem.
	_cylinder(self, "AntennaMast", 0.07, 6.2, Vector3(15.0, 3.1, 9.0), _dark_metal)
	for y in [2.4, 3.6, 4.8]:
		_box(self, "AntennaBar", Vector3(1.2, 0.05, 0.05), Vector3(15.0, y, 9.0), _metal)
	_sphere(self, "AntennaBeacon", Vector3(0.1, 0.1, 0.1), Vector3(15.0, 6.3, 9.0), _red_light)
	_beacon = OmniLight3D.new()
	_beacon.name = "AntennaBeaconLight"
	_beacon.position = Vector3(15.0, 6.3, 9.0)
	_beacon.light_color = Color(1.0, 0.08, 0.03)
	_beacon.light_energy = 1.6
	_beacon.omni_range = 4.5
	add_child(_beacon)

	# Kilka beczek i skrzyń przy klatce — dach ma wyglądać użytkowo.
	for offset in [Vector3(0.9, 0.0, 0.0), Vector3(1.5, 0.0, 0.5), Vector3(2.0, 0.0, -0.4)]:
		_cylinder(self, "Barrel", 0.32, 0.95, Vector3(-8.0, 0.48, -9.5) + offset, _metal)
	_box(self, "CrateA", Vector3(1.0, 0.7, 0.8), Vector3(-6.2, 0.35, -9.8), _dark_metal)
	_box(self, "CrateB", Vector3(0.8, 0.6, 0.7), Vector3(-6.4, 1.0, -9.7), _metal)


func _build_ac_unit(node_name: String, base: Vector3) -> void:
	_box(self, node_name + "Body", Vector3(2.4, 1.1, 1.6), base + Vector3(0, 0.55, 0), _metal)
	_box(self, node_name + "Top", Vector3(2.2, 0.1, 1.4), base + Vector3(0, 1.15, 0), _dark_metal)
	_cylinder(self, node_name + "Fan", 0.58, 0.08, base + Vector3(0, 0.55, 0.82), _dark_metal, Vector3(90, 0, 0))
	_collision(node_name + "Collision", Vector3(2.4, 1.1, 1.6), base + Vector3(0, 0.55, 0))


# ------------------------------------------------------------------ miasto

func _build_city() -> void:
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(700.0, 700.0)
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = ground_mesh
	ground.position = Vector3(0.0, GROUND_Y, 0.0)
	ground.material_override = _ground
	add_child(ground)

	# Budynek, na którym stoi nasz dach.
	_box(self, "HostTower", Vector3(40.0, 30.0, 28.0), Vector3(0.0, GROUND_Y + 15.0, 0.0), _concrete_dark)

	# Miasto wokół — deterministyczny układ, żeby scena wyglądała tak samo
	# przy każdym uruchomieniu.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	for i in 46:
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(52.0, 195.0)
		var width := rng.randf_range(7.0, 18.0)
		var depth := rng.randf_range(7.0, 18.0)
		var height := rng.randf_range(12.0, 72.0)
		if i % 9 == 0:
			height += rng.randf_range(18.0, 34.0)
		var pos := Vector3(cos(angle) * radius, GROUND_Y + height * 0.5, sin(angle) * radius)
		var building := _box(self, "Building%02d" % i, Vector3(width, height, depth), pos, _city_materials[i % _city_materials.size()])
		building.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# Kilka wież ma świetlną koronę — czytelniejsza sylwetka w oddali.
		if i % 9 == 0:
			_box(self, "Building%02dCrown" % i, Vector3(width * 0.75, 0.4, depth * 0.75), pos + Vector3(0, height * 0.5 + 0.25, 0), _dark_metal)
			_sphere(self, "Building%02dBeacon" % i, Vector3(0.18, 0.18, 0.18), pos + Vector3(0, height * 0.5 + 0.7, 0), _red_light)


# ------------------------------------------------------------------ śmigłowiec

func _build_helicopter() -> void:
	var root := Node3D.new()
	root.name = "Helicopter"
	root.position = HELI_HOME
	root.rotation_degrees.y = -22.0
	add_child(root)
	helicopter = root

	_sphere(root, "Fuselage", Vector3(1.24, 1.0, 2.25), Vector3.ZERO, _heli_body)
	_sphere(root, "CockpitGlass", Vector3(0.95, 0.7, 0.86), Vector3(0.0, 0.3, 1.45), _glass)
	_box(root, "StripeLeft", Vector3(0.03, 0.2, 3.4), Vector3(-1.2, 0.02, -0.2), _heli_accent)
	_box(root, "StripeRight", Vector3(0.03, 0.2, 3.4), Vector3(1.2, 0.02, -0.2), _heli_accent)
	_box(root, "SideWindowLeft", Vector3(0.03, 0.42, 1.0), Vector3(-1.22, 0.38, 0.6), _glass)
	_box(root, "SideWindowRight", Vector3(0.03, 0.42, 1.0), Vector3(1.22, 0.38, 0.6), _glass)

	# Belka ogonowa i usterzenie.
	_cylinder(root, "TailBoom", 0.14, 3.7, Vector3(0.0, 0.24, -3.0), _heli_body, Vector3(90, 0, 0))
	_box(root, "TailStabilizer", Vector3(1.7, 0.07, 0.36), Vector3(0.0, 0.28, -4.35), _heli_accent)
	_box(root, "TailFin", Vector3(0.11, 1.0, 0.62), Vector3(0.0, 0.7, -4.6), _heli_body)

	# Wirnik ogonowy (oś X).
	_tail_rotor = Node3D.new()
	_tail_rotor.name = "TailRotor"
	_tail_rotor.position = Vector3(0.2, 0.58, -4.62)
	root.add_child(_tail_rotor)
	_box(_tail_rotor, "TailRotorBladeA", Vector3(0.06, 1.55, 0.09), Vector3.ZERO, _dark_metal)
	_box(_tail_rotor, "TailRotorBladeB", Vector3(0.06, 0.09, 1.55), Vector3.ZERO, _dark_metal)
	_sphere(_tail_rotor, "TailRotorHub", Vector3(0.08, 0.08, 0.08), Vector3.ZERO, _heli_accent)

	# Wirnik główny (oś Y).
	_cylinder(root, "RotorMast", 0.09, 0.65, Vector3(0.0, 1.16, 0.0), _dark_metal)
	_main_rotor = Node3D.new()
	_main_rotor.name = "MainRotor"
	_main_rotor.position = Vector3(0.0, 1.52, 0.0)
	root.add_child(_main_rotor)
	_box(_main_rotor, "MainRotorBladeA", Vector3(0.22, 0.045, 6.6), Vector3.ZERO, _dark_metal)
	_box(_main_rotor, "MainRotorBladeB", Vector3(6.6, 0.045, 0.22), Vector3.ZERO, _dark_metal)
	_sphere(_main_rotor, "MainRotorHub", Vector3(0.18, 0.12, 0.18), Vector3.ZERO, _heli_accent)

	# Płozy i zastrzały.
	for x in [-0.95, 0.95]:
		_box(root, "Skid", Vector3(0.1, 0.1, 3.4), Vector3(x, -1.08, 0.0), _dark_metal)
		for z in [-0.85, 0.85]:
			_box(root, "SkidStrut", Vector3(0.08, 0.66, 0.08), Vector3(x, -0.73, z), _dark_metal)

	# Światła nawigacyjne.
	var nav_red := _nav_light(root, "NavRed", Vector3(-1.22, 0.18, -0.15), Color(1.0, 0.08, 0.03), _red_light)
	var nav_green := _nav_light(root, "NavGreen", Vector3(1.22, 0.18, -0.15), Color(0.1, 1.0, 0.2), _green_light)
	_nav_lights.append(nav_red)
	_nav_lights.append(nav_green)
	_sphere(root, "TailNavLight", Vector3(0.07, 0.07, 0.07), Vector3(0.0, 0.65, -4.9), _red_light)

	# Reflektor poszukiwawczy — daje mocny akcent w cutscence.
	var search := SpotLight3D.new()
	search.name = "SearchLight"
	search.position = Vector3(0.0, -0.5, 1.5)
	search.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
	search.light_color = Color(1.0, 0.92, 0.72)
	search.light_energy = 5.0
	search.spot_range = 26.0
	search.spot_angle = 28.0
	root.add_child(search)


func _nav_light(parent: Node3D, node_name: String, pos: Vector3, color: Color, mat: Material) -> OmniLight3D:
	_sphere(parent, node_name, Vector3(0.07, 0.07, 0.07), pos, mat)
	var light := OmniLight3D.new()
	light.name = node_name + "Glow"
	light.position = pos
	light.light_color = color
	light.light_energy = 0.7
	light.omni_range = 3.0
	parent.add_child(light)
	return light

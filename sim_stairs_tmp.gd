extends SceneTree

const SPEED := 4.0

var waypoints: Array[Vector3] = [
	Vector3(-0.6, 2.2, -6.6),   # gora biegu W3 (rampa_04)
	Vector3(-0.6, 0.9, -4.6),   # polpietro_02
	Vector3(1.6, 0.9, -5.2),    # w poprzek podestu do biegu E2
	Vector3(1.6, -0.4, -7.3),   # dol rampa_02 -> pietro_01
	Vector3(-0.6, -0.4, -6.6),  # w poprzek pietro_01 do biegu W2
	Vector3(-0.6, -1.7, -4.6),  # Polpietro_01
	Vector3(1.6, -1.7, -5.2),   # w poprzek do biegu E1
	Vector3(1.6, -2.9, -7.3),   # dol -> Parter
	Vector3(1.6, -2.9, -9.5),   # spacer po Parterze
]

func _init():
	var geo := Node3D.new()
	geo.name = "Geometry"
	root.add_child(geo)
	var col_ps: PackedScene = load("res://assets/models/korytarz_colliders.glb")
	var col := col_ps.instantiate() as Node3D
	col.name = "korytarz_colliders"
	var vis_ps: PackedScene = load("res://assets/models/korytarz.glb")
	var vis := vis_ps.instantiate() as Node3D
	vis.name = "korytarz_visual"
	var t := Transform3D(Vector3(0.9, 0.0, 0.0), Vector3(0.0, 0.9, 0.0), Vector3(0.0, 0.0, 0.9), Vector3(7.441781, -2.8023572, -1.9262347))
	col.transform = t
	vis.transform = t
	geo.add_child(col)
	geo.add_child(vis)
	var fix: Script = load("res://assets/scripts/collider_visual_hider.gd")
	col.set_script(fix)
	await process_frame
	await process_frame
	await physics_frame
	await physics_frame

	var body := CharacterBody3D.new()
	var cap := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.23
	cap.shape = shape
	body.add_child(cap)
	root.add_child(body)
	body.global_position = Vector3(0.1, 2.6, -9.94)
	await physics_frame

	var wp := 0
	var idle := 0
	var last := body.global_position
	var frames := 0
	while wp < waypoints.size() and frames < 3600:
		await physics_frame
		frames += 1
		var target := waypoints[wp]
		var to := target - body.global_position
		to.y = 0.0
		if to.length() < 0.5:
			print("WP ", wp, " reached at y=", snappedf(body.global_position.y, 0.01))
			wp += 1
			idle = 0
			continue
		var dir := to.normalized()
		if not body.is_on_floor():
			body.velocity.y -= 9.8 * (1.0 / 60.0)
		else:
			body.velocity.y = -0.5
		body.velocity.x = dir.x * SPEED
		body.velocity.z = dir.z * SPEED
		body.move_and_slide()
		if frames % 60 == 0:
			if body.global_position.distance_to(last) < 0.2:
				idle += 60
			last = body.global_position
			print("f=", frames, " pos=", body.global_position, " floor=", body.is_on_floor(), " wp=", wp)
		if idle >= 240:
			print("STUCK before WP ", wp, " at ", body.global_position)
			break
	if wp >= waypoints.size():
		print("SIM OK: descended to Parter, final=", body.global_position)
	else:
		print("SIM FAIL: reached ", wp, "/", waypoints.size(), " final=", body.global_position)
	quit()

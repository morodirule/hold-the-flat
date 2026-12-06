extends SceneTree

func _init() -> void:
	var path := "res://assets/models/epilogo-sufit.glb"
	var packed: PackedScene = load(path)
	if packed == null:
		print("FAIL: cannot load ", path)
		quit(1)
		return
	var inst: Node = packed.instantiate()
	print("ROOT: ", inst.name, " class=", inst.get_class(), " children=", inst.get_child_count())
	_dump(inst, 0)
	# bounds
	var aabb := AABB()
	var first := true
	for n in _collect_meshes(inst):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var box: AABB = mi.mesh.get_aabb()
		var xform: Transform3D = mi.global_transform
		var tb := xform * box
		if first:
			aabb = tb
			first = false
		else:
			aabb = aabb.merge(tb)
	print("WORLD_AABB: pos=", aabb.position, " size=", aabb.size)
	quit(0)

func _dump(n: Node, depth: int) -> void:
	if depth > 4:
		return
	var pad := ""
	for i in depth:
		pad += "  "
	var extra := ""
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mesh := mi.mesh
		if mesh != null:
			extra = " mesh_surfaces=%d aabb=%s" % [mesh.get_surface_count(), str(mesh.get_aabb())]
		else:
			extra = " mesh=null"
	print(pad, "- ", n.name, " (", n.get_class(), ")", extra)
	if depth < 4:
		for c in n.get_children():
			_dump(c, depth + 1)

func _collect_meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_collect_meshes(c))
	return out

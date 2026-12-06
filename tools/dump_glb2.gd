extends SceneTree

var _done := false

func _initialize() -> void:
	var packed: PackedScene = load("res://assets/models/epilogo-sufit.glb")
	var inst: Node = packed.instantiate()
	get_root().add_child(inst)

func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var inst: Node = get_root().get_child(-1)
	var rows: Array = []
	for n in _collect(inst):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var tb: AABB = mi.global_transform * mi.mesh.get_aabb()
		rows.append({"name": mi.name, "org": mi.global_transform.origin, "box": tb})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["box"] as AABB).position.y < (b["box"] as AABB).position.y)
	print("COUNT: ", rows.size())
	for r in rows:
		var b: AABB = r["box"]
		print(r["name"], " origin=", r["org"], " wpos=", b.position, " wsize=", b.size)
	return true

func _collect(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_collect(c))
	return out

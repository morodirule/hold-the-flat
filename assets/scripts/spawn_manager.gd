extends RefCounted

static var next_spawn: String = ""

static func set_spawn(spawn_id: String) -> void:
	next_spawn = spawn_id.strip_edges()

static func take_spawn() -> String:
	var spawn_id := next_spawn
	next_spawn = ""
	return spawn_id

@tool
class_name DialogGraphNode
extends GraphNode

signal changed
signal delete_requested(node_id: String)

var line_id: String = ""

func output_count() -> int:
	return 0

func get_output_target(_port: int) -> String:
	return ""

func set_output_target(_port: int, _target: String) -> void:
	pass

func output_label(_port: int) -> String:
	return ""

func get_data() -> Dictionary:
	return {}

func apply_data(_data: Dictionary) -> void:
	pass

func update_slots() -> void:
	pass

func set_summary(_text: String) -> void:
	pass

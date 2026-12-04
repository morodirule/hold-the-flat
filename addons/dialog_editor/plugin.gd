@tool
extends EditorPlugin
## Rejestruje dock "Edytor Dialogów" w prawym panelu edytora.

const DOCK_SCENE := preload("res://addons/dialog_editor/dock.tscn")

var _dock: Control = null


func _enter_tree() -> void:
	_dock = DOCK_SCENE.instantiate()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)


func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null


func _get_plugin_name() -> String:
	return "Edytor Dialogów"

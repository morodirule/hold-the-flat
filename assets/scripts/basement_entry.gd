extends Node
## Po wejściu do piwnicy: "inwentaryzacja" zamienia się w osobne zadania.
## Zadanie wejścia jest zabierane (bez ✓ i bez gwiazdek), a pojawiają się
## "Łom" i "Agregat" - patrz tasks.json.

func _ready() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return
	if not tm.has_method("has_task") or not tm.has_method("grant_task"):
		return
	if bool(tm.call("has_task", "d1_piwnica")) and tm.has_method("cancel_task"):
		tm.call("cancel_task", "d1_piwnica")
	for task_id in ["d1_lom", "d1_agregat"]:
		if not bool(tm.call("is_granted", task_id)):
			tm.call("grant_task", task_id)

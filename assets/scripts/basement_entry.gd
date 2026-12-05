extends Node
## Po wejściu do piwnicy: inwentaryzacja oznaczana jako ukończona,
## a pojawiają się osobne zadania "Łom" i "Agregat".

func _ready() -> void:
	var tm := get_node_or_null("/root/TaskManager")
	if tm == null:
		return
	if not tm.has_method("has_task") or not tm.has_method("grant_task"):
		return
	if bool(tm.call("has_task", "d1_piwnica")):
		if tm.has_method("report_objective"):
			tm.call("report_objective", "d1_piwnica", "wejdz", 1)
		if tm.has_method("complete_task"):
			tm.call("complete_task", "d1_piwnica")
	for task_id in ["d1_lom", "d1_agregat"]:
		if not bool(tm.call("is_granted", task_id)):
			tm.call("grant_task", task_id)

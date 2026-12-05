extends Node3D
## Chowa MeshInstance3D w korytarz_colliders.glb (render), zostawia StaticBody.
## visible = false nie wyłącza fizyki dzieci.
## (Stan na 2026-12: siatki koliderów to już tylko ściany/podłogi/dachy z
##  otworami na schody wyciętymi w Blenderze; rampy niosą biegi schodów.)

func _ready() -> void:
	_hide_meshes(self)


func _hide_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_hide_meshes(c)

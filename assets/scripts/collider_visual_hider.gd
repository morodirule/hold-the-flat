extends Node3D
## Naprawa kolizji klatki schodowej:
## 1. Chowa wszystkie MeshInstance3D w korytarz_colliders (zostawia StaticBody).
##    visible = false nie wyłącza fizyki dzieci.
## 2. Wyłącza pełne (lite) płyty podłóg (Parter, pietro_*, Parter_001) — nie mają
##    otworów na schody i robią niewidzialne wieko nad biegami.
## 3. Dobudowuje kolizję podłóg z WIZUALNYCH siatek (podloga* ma prawidłowe
##    otwory na schody) przez trimesh. Biegi schodów dalej niesie 6 ramp (rampa*).

## HACK

const SOLID_SLABS: Array[String] = ["Parter", "pietro_01_001", "pietro_01", "pietro_02", "Parter_001"]
const VISUAL_FLOORS: Array[String] = ["podloga", "podloga_002", "podloga_003", "podloga_005"]


func _ready() -> void:
	_hide_meshes(self)
	_disable_slabs(self)
	_build_visual_floor_collision()


func _hide_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_hide_meshes(c)


func _disable_slabs(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D and str(c.name) in SOLID_SLABS:
			for b in (c as Node).find_children("*", "StaticBody3D", true, false):
				var body := b as StaticBody3D
				body.collision_layer = 0
				body.collision_mask = 0


func _build_visual_floor_collision() -> void:
	var parent_n := get_parent()
	if parent_n == null:
		return
	var visual := parent_n.get_node_or_null("korytarz_visual") as Node3D
	if visual == null:
		push_warning("collider_visual_hider: brak korytarz_visual obok " + str(get_path()))
		return
	for m in visual.find_children("*", "MeshInstance3D", true, false):
		if str(m.name) not in VISUAL_FLOORS:
			continue
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		# Nie dubluj przy przeładowaniu sceny w edytorze.
		if mi.get_node_or_null("FloorCol") != null:
			continue
		var shape := (mi.mesh as ArrayMesh).create_trimesh_shape()
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.name = "FloorCol"
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)

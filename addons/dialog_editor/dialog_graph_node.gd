@tool
class_name DialogGraphNode
extends GraphNode
## Wspólny interfejs węzłów grafu dialogu (linia dialogowa / IF).
## Edytor łączy je portami wyjściowymi numerowanymi 0..output_count()-1,
## więc dodanie nowego typu węzła nie wymaga zmian w logice połączeń.

signal changed
signal delete_requested(node_id: String)

var line_id: String = ""


## Liczba portów wyjściowych (każdy = jedno wyjście z węzła).
func output_count() -> int:
	return 0


func get_output_target(_port: int) -> String:
	return ""


func set_output_target(_port: int, _target: String) -> void:
	pass


## Etykieta portu do podsumowań w edytorze ("Dalej", "Prawda ✓", ...).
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

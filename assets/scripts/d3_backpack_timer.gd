extends Node
## Timer pakowania plecaka Dnia 3.
##
## Plecak i rzeczy do spakowania pojawiają się dopiero, gdy gracz:
##   1) powiadomi wszystkich mieszkańców o ewakuacji
##      (flaga `d3_residents_notified`, liczą się też zmarli), oraz
##   2) wróci z ekspedycji Dnia 3 (flaga `expedition_time_day_3`).
## Wtedy CampaignManager ustawia `d3_packing_ready`, a ten timer startuje
## widoczne odliczanie 30 sekund.
##
## Gracz ma zebrać 3 rzeczy (dokumenty, apteczkę, wodę). Nie może wyjść z
## mieszkania przed zebraniem wszystkich (blokada w DoorToStairs).
## Timer liczy do wyjścia na dach: po dotarciu na dach jest już nieważny
## (dobry ending gwarantowany). Timeout przed dachem = ENDING 2.

## Czas na dojście na dach (sekundy czasu rzeczywistego).
@export var limit_seconds: float = 30.0

const PACKED_FLAGS: Array[String] = ["packed_docs", "packed_medkit", "packed_water"]
const PACKING_READY_FLAG := "d3_packing_ready"
const NOTIFIED_FLAG := "d3_residents_notified"
const EXPEDITION_FLAG := "expedition_time_day_3"
const START_NOTICE_FLAG := "d3_pack_start_notice"

var _elapsed: float = 0.0
var _armed: bool = false

var _ui_layer: CanvasLayer = null
var _root: Control = null
var _time_label: Label = null
var _count_label: Label = null
var _last_second: int = -1
var _last_packed_count: int = -1
var _font: Font = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = load("res://assets/fonts/Video.otf")
	_build_ui()
	var cm := get_node_or_null("/root/CampaignManager")
	if cm != null and cm.has_signal("day_started"):
		if not cm.is_connected("day_started", _on_day_started):
			cm.connect("day_started", _on_day_started)
	_check_armed()


func _process(delta: float) -> void:
	if not _armed:
		_check_armed()
	if not _armed:
		return
	# Na dachu timer nie ma znaczenia (dobry ending gwarantowany).
	if _is_on_roof_scene() or _ending_reached():
		_disarm()
		return
	# Nie odliczaj podczas karty dnia / pełnoekranowych overlayów.
	if is_inside_tree() and not get_tree().get_nodes_in_group("day_card_overlay").is_empty():
		_update_ui()
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		if bool(flags.get("backpack_packed", false)) or bool(flags.get("ending_2_late", false)) or bool(flags.get("chopper_left", false)):
			# backpack_packed nie zatrzymuje timera — liczy się dach.
			# Ale jeśli skończyliśmy (ending 2) to koniec.
			if bool(flags.get("ending_2_late", false)) or bool(flags.get("chopper_left", false)):
				_disarm()
				return
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or (cm.has_method("is_finished") and bool(cm.call("is_finished"))):
		_disarm()
		return
	if bool(get_tree().paused):
		return
	# Dialog nie zatrzymuje czasu — to presja.
	_elapsed += delta
	_update_ui()
	if _elapsed < limit_seconds:
		return
	_elapsed = limit_seconds
	_update_ui()
	# Nie przerywaj otwartego dialogu sceną finałową — dokończ kwestię.
	if dm != null and bool(dm.get("is_active")):
		return
	_disarm()
	_trigger_late_ending()


func _on_day_started(_day: int) -> void:
	_check_armed()


func _check_armed() -> void:
	if _armed:
		return
	if _is_on_roof_scene() or _ending_reached():
		return
	# Timer startuje dopiero po wejściu do mieszkania (nie w chwili
	# powrotu z ekspedycji na dworze/klatce).
	if not _is_in_apartment_scene():
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	if not _prerequisites_met(flags):
		return
	if bool(flags.get("ending_2_late", false)) or bool(flags.get("chopper_left", false)):
		return
	if bool(flags.get("ending_1_reached", false)):
		return
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or int(cm.get("day")) != 3:
		return
	# Jeśli kampania już skończona (np. ending 1), nie armuj.
	if cm.has_method("is_finished") and bool(cm.call("is_finished")):
		return
	# Wznów odliczanie na podstawie zapisanego postępu? Nie zapisujemy elapsed,
	# więc po restarcie sceny timer startuje od zera tylko gdy jeszcze nie był
	# użyty. Dla prostoty: jeśli wszystkie rzeczy spakowane i gracz jest poza
	# mieszkaniem, timer nadal ma sens do dachu — ale bez persistence elapsed
	# w save zostawiamy jak było (start od 0 przy nowej sesji sceny/autoloadu).
	_elapsed = 0.0
	_last_second = -1
	_last_packed_count = -1
	_armed = true
	_show_ui()
	_update_ui()
	_announce_start(flags)


func _is_on_roof_scene() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	return tree.current_scene.scene_file_path == "res://assets/scenes/levels/dach.tscn"


func _is_in_apartment_scene() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	return tree.current_scene.scene_file_path == "res://assets/scenes/levels/mieszkanie.tscn"


func _ending_reached() -> bool:
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return false
	var flags: Dictionary = dm.get("flags")
	return bool(flags.get("ending_1_reached", false))


func _prerequisites_met(flags: Dictionary) -> bool:
	if not bool(flags.get("day3_started", false)):
		return false
	if not bool(flags.get(PACKING_READY_FLAG, false)):
		return false
	if not bool(flags.get(NOTIFIED_FLAG, false)):
		return false
	var expedition_done := bool(flags.get(EXPEDITION_FLAG, false)) \
		or bool(flags.get("expedition_left_time_day_3", false))
	if not expedition_done:
		return false
	return true


func _packed_count(flags: Dictionary) -> int:
	var count := 0
	for flag_name in PACKED_FLAGS:
		if bool(flags.get(flag_name, false)):
			count += 1
	return count


func _announce_start(flags: Dictionary) -> void:
	if bool(flags.get(START_NOTICE_FLAG, false)):
		return
	flags[START_NOTICE_FLAG] = true
	var tn := get_node_or_null("/root/TaskNotification")
	if tn != null and tn.has_method("show_notice"):
		tn.call("show_notice", "PAKOWANIE", "Masz 30 sekund!", "Zabierz dokumenty, apteczkę i wodę.")


func _maybe_mark_ready(flags: Dictionary, packed: int) -> void:
	if packed < PACKED_FLAGS.size():
		return
	if bool(flags.get("backpack_ready", false)):
		return
	flags["backpack_ready"] = true
	if bool(flags.get("d3_all_packed_notice", false)):
		return
	flags["d3_all_packed_notice"] = true
	var tn := get_node_or_null("/root/TaskNotification")
	if tn != null and tn.has_method("show_notice"):
		tn.call("show_notice", "PAKOWANIE", "Masz wszystko. Czas iść.", "Reszta czeka.")


func _disarm() -> void:
	_armed = false
	_hide_ui()


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "D3PackTimerUI"
	_ui_layer.layer = 9
	add_child(_ui_layer)

	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_root)

	_time_label = Label.new()
	_time_label.name = "Time"
	_time_label.text = "00:30"
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.anchor_left = 0.5
	_time_label.anchor_right = 0.5
	_time_label.anchor_top = 0.0
	_time_label.anchor_bottom = 0.0
	_time_label.offset_left = -120.0
	_time_label.offset_right = 120.0
	_time_label.offset_top = 18.0
	_time_label.offset_bottom = 74.0
	_time_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	_time_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_time_label.add_theme_constant_override("outline_size", 6)
	_time_label.add_theme_font_size_override("font_size", 44)
	if _font != null:
		_time_label.add_theme_font_override("font", _font)
	_root.add_child(_time_label)

	_count_label = Label.new()
	_count_label.name = "Count"
	_count_label.text = "0/3 rzeczy zabranych"
	_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.anchor_left = 0.5
	_count_label.anchor_right = 0.5
	_count_label.anchor_top = 0.0
	_count_label.anchor_bottom = 0.0
	_count_label.offset_left = -220.0
	_count_label.offset_right = 220.0
	_count_label.offset_top = 72.0
	_count_label.offset_bottom = 110.0
	_count_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	_count_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_count_label.add_theme_constant_override("outline_size", 4)
	_count_label.add_theme_font_size_override("font_size", 22)
	if _font != null:
		_count_label.add_theme_font_override("font", _font)
	_root.add_child(_count_label)

	_apply_text_scale()
	_hide_ui()


func _apply_text_scale() -> void:
	if _time_label == null:
		return
	var factor := 1.0
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		factor = clampf(float(sm.get_value("text_scale")), 1.0, 1.5)
	_time_label.add_theme_font_size_override("font_size", maxi(32, int(round(44.0 * factor))))
	_count_label.add_theme_font_size_override("font_size", maxi(16, int(round(22.0 * factor))))


func _show_ui() -> void:
	if _root == null:
		return
	_apply_text_scale()
	_root.visible = true


func _hide_ui() -> void:
	if _root != null:
		_root.visible = false


func _update_ui() -> void:
	if _root == null or not _root.visible:
		# Still keep it visible while armed.
		if _armed:
			_show_ui()
		else:
			return
	var remaining := maxf(0.0, limit_seconds - _elapsed)
	var seconds := int(ceil(remaining))
	if seconds != _last_second:
		_last_second = seconds
		_time_label.text = "%02d:%02d" % [seconds / 60, seconds % 60]
		var urgent := seconds <= 10
		_time_label.add_theme_color_override("font_color", Color(1.0, 0.32, 0.28, 1.0) if urgent else Color(1, 1, 1, 1))
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	var packed := _packed_count(flags)
	if packed != _last_packed_count:
		_last_packed_count = packed
		_count_label.text = "%d/3 rzeczy zabranych" % packed
	_maybe_mark_ready(flags, packed)


# ------------------------------------------------------------------ finał

## ENDING 2: spóźnienie — śmigłowiec odlatuje bez Adama.
func _trigger_late_ending() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		flags["ending_2_late"] = true
		flags["chopper_left"] = true
	call_deferred("_open_late_ending")


func _open_late_ending() -> void:
	if _is_on_roof_scene():
		return
	var tree := get_tree()
	if tree == null:
		return
	var err := tree.change_scene_to_file("res://assets/scenes/levels/dach.tscn")
	if err != OK:
		push_error("D3BackpackTimer: nie udało się uruchomić ENDING 2 (błąd %d)." % err)

extends Node
## Timer pakowania plecaka Dnia 3 (mieszkanie).
##
## Plecak i rzeczy do spakowania pojawiają się dopiero, gdy gracz:
##   1) powiadomi wszystkich mieszkańców o ewakuacji
##      (flaga `d3_residents_notified`, liczą się też zmarli — nie da się
##      do nich zapukać), oraz
##   2) wróci z ekspedycji Dnia 3 (flaga `expedition_time_day_3`).
## Wtedy CampaignManager ustawia `d3_packing_ready`, a ten timer startuje
## widoczne odliczanie 30 sekund.
##
## Gracz ma 30 s, żeby zabrać dokumenty, apteczkę i wodę. Po zebraniu
## wszystkich trzech rzeczy timer się zatrzymuje i pojawia się komunikat
## „Masz wszystko. Czas iść. Reszta czeka.”.
##
## Timeout = ENDING 2 (śmigłowiec odlatuje bez Adama), jak wcześniej.

## Czas na spakowanie rzeczy (sekundy czasu rzeczywistego).
@export var limit_seconds: float = 30.0

const PACKED_FLAGS: Array[String] = ["packed_docs", "packed_medkit", "packed_water"]
const PACKING_READY_FLAG := "d3_packing_ready"
const NOTIFIED_FLAG := "d3_residents_notified"
const EXPEDITION_FLAG := "expedition_time_day_3"
const START_NOTICE_FLAG := "d3_pack_start_notice"
const ALL_PACKED_NOTICE_FLAG := "d3_all_packed_notice"

var _elapsed: float = 0.0
var _armed: bool = false

var _ui_layer: CanvasLayer = null
var _panel: PanelContainer = null
var _time_label: Label = null
var _hint_label: Label = null
var _last_second: int = -1
var _last_packed_count: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	# Nie odliczaj podczas karty dnia / pełnoekranowych overlayów.
	if is_inside_tree() and not get_tree().get_nodes_in_group("day_card_overlay").is_empty():
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		if _all_packed(flags):
			_finish_packing(flags)
			return
		if bool(flags.get("backpack_packed", false)):
			_disarm()
			return
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or (cm.has_method("is_finished") and bool(cm.call("is_finished"))):
		_disarm()
		return
	if bool(get_tree().paused):
		return
	_elapsed += delta
	_update_ui()
	if _elapsed < limit_seconds:
		return
	_elapsed = limit_seconds
	_update_ui()
	# Nie przerywaj otwartego dialogu sceną finałową — dokończ kwestię,
	# a odlot odpali się zaraz po zamknięciu okna.
	if dm != null and bool(dm.get("is_active")):
		return
	_disarm()
	_trigger_late_ending()


func _on_day_started(_day: int) -> void:
	_check_armed()


func _check_armed() -> void:
	if _armed:
		return
	var dm := get_node_or_null("/root/DialogManager")
	if dm == null:
		return
	var flags: Dictionary = dm.get("flags")
	if not _prerequisites_met(flags):
		return
	if bool(flags.get("ending_2_late", false)) or bool(flags.get("chopper_left", false)):
		return
	if bool(flags.get("backpack_ready", false)) or bool(flags.get("backpack_packed", false)):
		return
	if _all_packed(flags):
		_finish_packing(flags)
		return
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or int(cm.get("day")) != 3:
		return
	_elapsed = 0.0
	_last_second = -1
	_last_packed_count = -1
	_armed = true
	_show_ui()
	_update_ui()
	_announce_start(flags)


## Warunki wejścia: Dzień 3 + wszyscy powiadomieni + ekspedycja.
## Flaga `d3_packing_ready` jest ustawiana przez CampaignManagera; tutaj
## dodatkowo sprawdzamy składniki, żeby timer działał też po wczytaniu zapisu.
func _prerequisites_met(flags: Dictionary) -> bool:
	if not bool(flags.get("day3_started", false)):
		return false
	if not bool(flags.get(PACKING_READY_FLAG, false)):
		return false
	if not bool(flags.get(NOTIFIED_FLAG, false)):
		return false
	if not bool(flags.get(EXPEDITION_FLAG, false)):
		return false
	return true


func _all_packed(flags: Dictionary) -> bool:
	for flag_name in PACKED_FLAGS:
		if not bool(flags.get(flag_name, false)):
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
		tn.call("show_notice", "PAKOWANIE", "Masz 30 sekund!", "Zabierz dokumenty, apteczkę i wodę, potem spakuj plecak.")


func _finish_packing(flags: Dictionary) -> void:
	_armed = false
	_hide_ui()
	flags["backpack_ready"] = true
	if bool(flags.get(ALL_PACKED_NOTICE_FLAG, false)):
		return
	flags[ALL_PACKED_NOTICE_FLAG] = true
	var tn := get_node_or_null("/root/TaskNotification")
	if tn != null and tn.has_method("show_notice"):
		tn.call("show_notice", "PAKOWANIE", "Masz wszystko. Czas iść.", "Reszta czeka.")
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_notification"):
		am.call("play_notification")


func _disarm() -> void:
	_armed = false
	_hide_ui()


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "D3PackTimerUI"
	# Pod oknem dialogowym (layer 10), nad HUD-em gracza (layer 5).
	_ui_layer.layer = 9
	add_child(_ui_layer)

	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	_panel = PanelContainer.new()
	_panel.name = "PackTimer"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -336.0
	_panel.offset_right = -24.0
	_panel.offset_top = 24.0
	_panel.offset_bottom = 124.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.06, 0.84)
	style.border_color = Color(0.85, 0.68, 0.24, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12.0)
	_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	_panel.add_child(vbox)

	var header := Label.new()
	header.name = "Header"
	header.text = "PAKOWANIE"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_color_override("font_color", Color(0.85, 0.7, 0.3, 1.0))
	header.add_theme_font_size_override("font_size", 12)
	vbox.add_child(header)

	_time_label = Label.new()
	_time_label.name = "Time"
	_time_label.text = "00:30"
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	_time_label.add_theme_font_size_override("font_size", 26)
	vbox.add_child(_time_label)

	_hint_label = Label.new()
	_hint_label.name = "Hint"
	_hint_label.text = "Dokumenty · Apteczka · Woda"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_color_override("font_color", Color(0.78, 0.78, 0.8, 1.0))
	_hint_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_hint_label)

	_apply_text_scale()


func _apply_text_scale() -> void:
	if _time_label == null:
		return
	var factor := 1.0
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null:
		factor = clampf(float(sm.get_value("text_scale")), 1.0, 1.5)
	_time_label.add_theme_font_size_override("font_size", maxi(22, int(round(26.0 * factor))))
	_hint_label.add_theme_font_size_override("font_size", maxi(11, int(round(13.0 * factor))))


func _show_ui() -> void:
	if _panel == null:
		return
	_apply_text_scale()
	_panel.visible = true


func _hide_ui() -> void:
	if _panel != null:
		_panel.visible = false


func _update_ui() -> void:
	if _panel == null or not _panel.visible:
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
		_hint_label.text = "Zebrane: %d/3 — dokumenty · apteczka · woda" % packed


# ------------------------------------------------------------------ finał

## ENDING 2: spóźnienie — śmigłowiec odlatuje bez Adama.
func _trigger_late_ending() -> void:
	var dm := get_node_or_null("/root/DialogManager")
	if dm != null:
		var flags: Dictionary = dm.get("flags")
		flags["ending_2_late"] = true
		flags["chopper_left"] = true
	# Rozegraj zakończenie od razu: dach uruchomi automatyczną cutscenkę
	# odlotu (bez możliwości wejścia do helikoptera).
	call_deferred("_open_late_ending")


func _open_late_ending() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var err := tree.change_scene_to_file("res://assets/scenes/levels/dach.tscn")
	if err != OK:
		push_error("D3BackpackTimer: nie udało się uruchomić ENDING 2 (błąd %d)." % err)

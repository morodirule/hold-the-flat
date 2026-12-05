extends SceneTree
## Tymczasowy test integracyjny edytora (usuwany po weryfikacji).

func _initialize() -> void:
	var failures: Array = []

	var data: DialogData = DialogData.load_from_file("res://assets/dialogs/sasiad_demo.json")
	if data == null:
		failures.append("nie wczytano sasiad_demo.json")
	else:
		print("Wczytano: id=%s start=%s linii=%d" % [data.dialog_id, data.start_line, data.lines.size()])
		if data.lines.size() != 6:
			failures.append("oczekiwano 6 linii, jest %d" % data.lines.size())
		var issues: Array = DialogValidator.validate(data)
		var errors := 0
		for issue in issues:
			if str(issue.get("severity", "")) == "error":
				errors += 1
		print("Walidacja demo: %d problemów, %d błędów" % [issues.size(), errors])
		if errors != 0:
			failures.append("demo ma błędy walidacji")

		# Round-trip zapis/odczyt.
		var tmp := "user://selftest_dialog.json"
		var err := data.save_to_file(tmp)
		if err != OK:
			failures.append("zapis nie powiódł się: %s" % error_string(err))
		else:
			var data2: DialogData = DialogData.load_from_file(tmp)
			if data2 == null:
				failures.append("nie wczytano zapisanego pliku")
			elif data2.lines.size() != data.lines.size():
				failures.append("round-trip zgubił linie")
			elif data2.start_line != data.start_line:
				failures.append("round-trip zgubił start")
			else:
				print("Round-trip OK (%d linii)" % data2.lines.size())

	# Test błędnego dialogu — walidator musi zgłosić błąd.
	var bad := DialogData.new()
	bad.start_line = "a"
	bad.lines["a"] = {"speaker": "", "text": "x", "next": "nie_ma", "emit": "", "end": false, "choices": []}
	var bad_issues: Array = DialogValidator.validate(bad)
	var bad_errors := 0
	for issue in bad_issues:
		if str(issue.get("severity", "")) == "error":
			bad_errors += 1
	if bad_errors == 0:
		failures.append("walidator nie wykrył złego 'next'")
	else:
		print("Walidator wykrył %d błędów dla złego dialogu" % bad_errors)

	# Węzeł IF: walidacja + round-trip JSON.
	var if_data: DialogData = DialogData.load_from_file("res://assets/dialogs/if_demo.json")
	if if_data == null:
		failures.append("nie wczytano if_demo.json")
	else:
		var if_errors := 0
		for issue in DialogValidator.validate(if_data):
			if str(issue.get("severity", "")) == "error":
				if_errors += 1
		if if_errors != 0:
			failures.append("if_demo ma %d błędów walidacji" % if_errors)
		else:
			print("if_demo OK: %d linii" % if_data.lines.size())
		if str(if_data.lines.get("sprawdz_klucze", {}).get("type", "")) != "if":
			failures.append("if_demo: brak węzła type=if po wczytaniu")
		var if_tmp := "user://selftest_if.json"
		if if_data.save_to_file(if_tmp) != OK:
			failures.append("if_demo: zapis nie powiódł się")
		else:
			var if_reloaded := DialogData.load_from_file(if_tmp)
			if if_reloaded == null or str(if_reloaded.lines.get("sprawdz_klucze", {}).get("type", "")) != "if":
				failures.append("if_demo: round-trip zgubił węzeł IF")
			else:
				print("IF round-trip OK")

	# Ewaluacja warunków (bez uruchamiania gry).
	var manager_script := load("res://assets/scripts/dialog_manager.gd")
	var mgr: Node = manager_script.new()
	var cond_cases := [
		["", {}, true],
		["ma_klucze", {"ma_klucze": true}, true],
		["ma_klucze", {"ma_klucze": false}, false],
		["!ma_klucze", {"ma_klucze": false}, true],
		["liczba >= 3", {"liczba": 5}, true],
		["liczba >= 3", {"liczba": 2}, false],
		["liczba < 3", {"liczba": 2}, true],
		["imie == Ala", {"imie": "Ala"}, true],
		["imie != Ala", {"imie": "Ala"}, false],
	]
	for case in cond_cases:
		var got: bool = mgr.eval_condition(str(case[0]), case[1])
		if got != bool(case[2]):
			failures.append("warunek '%s' dał %s, oczekiwano %s" % [case[0], got, case[2]])
	mgr.free()
	print("Sprawdzono %d warunków" % cond_cases.size())

	# Budowa panelu edytora (exercises _build_ui + _new_dialog).
	var panel := DialogEditorPanel.new()
	root.add_child(panel)
	await process_frame
	print("Panel zbudowany: węzłów=%d, start='%s'" % [panel._nodes.size(), panel._start_line_id])
	if panel._nodes.size() != 1:
		failures.append("nowy dialog powinien mieć 1 linię")
	panel._add_line_at(Vector2(600, 200))
	await process_frame
	print("Po dodaniu linii: węzłów=%d" % panel._nodes.size())
	if panel._nodes.size() != 2:
		failures.append("dodawanie linii nie zadziałało")

	# Podgląd.
	var preview := DialogPreview.new()
	root.add_child(preview)
	await process_frame
	preview.start_with(data)
	await process_frame
	print("Podgląd uruchomiony dla: %s" % preview._start_line)
	if preview._start_line != data.start_line:
		failures.append("podgląd nie dostał linii startowej")

	# Wczytanie demo do panelu + połączenia.
	panel._load_data(data)
	await process_frame
	var conns := panel._graph.get_connection_list()
	print("Demo w panelu: węzłów=%d, połączeń=%d" % [panel._nodes.size(), conns.size()])
	if panel._nodes.size() != 6:
		failures.append("panel nie wczytał 6 linii")
	if conns.size() < 6:
		failures.append("za mało połączeń w grafie: %d" % conns.size())

	var pytanie: DialogLineNode = panel._nodes.get("pytanie")
	if pytanie == null:
		failures.append("brak węzła 'pytanie'")
	else:
		print("Wybory w 'pytanie': %d, cele=%s" % [pytanie.get_choice_count(), str(pytanie.choice_targets)])
		if pytanie.get_choice_count() != 2:
			failures.append("'pytanie' powinno mieć 2 wybory")

	# Dodanie wyboru i usunięcie go — porty i połączenia muszą się zgadzać.
	if pytanie != null:
		pytanie._on_add_choice_pressed()
		await process_frame
		print("Po dodaniu wyboru: %d" % pytanie.get_choice_count())
		if pytanie.get_choice_count() != 3:
			failures.append("dodawanie wyboru nie zadziałało")
		pytanie._on_remove_choice_pressed(2)
		await process_frame
		if pytanie.get_choice_count() != 2:
			failures.append("usuwanie wyboru nie zadziałało")

	# Zapis z panelu.
	var out_path := "user://selftest_panel.json"
	var collected := panel._collect_data()
	if collected.save_to_file(out_path) != OK:
		failures.append("panel nie zapisał pliku")
	else:
		var reloaded := DialogData.load_from_file(out_path)
		if reloaded == null or reloaded.lines.size() != 6:
			failures.append("zapis z panelu nie odtwarza się poprawnie")
		else:
			print("Zapis z panelu OK: %d linii, start=%s" % [reloaded.lines.size(), reloaded.start_line])

	# Symulacja połączenia przez graf.
	if panel._nodes.has("start"):
		panel._on_connection_request(StringName("start"), 0, StringName("koniec"), 0)
		await process_frame
		var start_node: DialogLineNode = panel._nodes["start"]
		print("Połączenie start->koniec: next_target=%s" % start_node.next_target)
		if start_node.next_target != "koniec":
			failures.append("łączenie przez graf nie ustawiło next_target")
		panel._on_disconnection_request(StringName("start"), 0, StringName("koniec"), 0)
		await process_frame
		if start_node.next_target != "":
			failures.append("rozłączenie nie wyczyściło next_target")
		else:
			print("Rozłączenie OK")

	# Połączenie wyboru i usunięcie wyboru nie może zostawić martwego portu.
	if pytanie != null:
		panel._on_connection_request(StringName("pytanie"), 2, StringName("koniec"), 0)
		await process_frame
		var has_port2 := false
		for c in panel._graph.get_connection_list():
			if str(c["from_node"]) == "pytanie" and int(c["from_port"]) == 2:
				has_port2 = true
		if not has_port2:
			failures.append("nie połączono portu wyboru 3")
		pytanie._on_remove_choice_pressed(2)
		await process_frame
		for c in panel._graph.get_connection_list():
			if str(c["from_node"]) == "pytanie" and int(c["from_port"]) > 2:
				failures.append("po usunięciu wyboru został martwy port > 2")
		print("Po usunięciu wyboru: połączeń=%d" % panel._graph.get_connection_list().size())

	# Edycja przez panel szczegółów.
	var m13_node: DialogLineNode = panel._nodes.get("m13")
	if m13_node != null:
		panel._on_node_selected(m13_node)
		panel._d_speaker.text = "Sąsiad (zmiana)"
		panel._on_detail_changed()
		await process_frame
		if str(m13_node.get_data().get("speaker", "")) != "Sąsiad (zmiana)":
			failures.append("edycja w panelu szczegółów nie trafiła do węzła")
		else:
			print("Edycja szczegółów OK")
		# Zaznaczenie "Koniec dialogu" musi wyczyścić połączenie "Dalej".
		panel._d_end.button_pressed = true
		panel._on_detail_toggled(true)
		await process_frame
		if str(m13_node.get_data().get("next", "")) != "":
			failures.append("zaznaczenie końca nie wyczyściło next")
		else:
			print("Koniec dialogu czyści połączenie OK")

	panel.queue_free()
	preview.queue_free()
	await process_frame

	if failures.is_empty():
		print("SELFTEST OK")
		quit(0)
	else:
		for f in failures:
			printerr("FAIL: " + f)
		quit(1)

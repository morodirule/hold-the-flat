@tool
class_name DialogValidator
extends RefCounted
## Walidacja dialogu. Zwraca listę problemów:
## {"severity": "error"|"warning", "message": String, "line": String}

const MAX_CHOICES := 4


static func validate(data: DialogData) -> Array:
	var issues: Array = []

	if data.lines.is_empty():
		issues.append(_issue("error", "Dialog nie ma żadnej linii.", ""))
		return issues

	if data.start_line == "":
		issues.append(_issue("error", "Nie ustawiono linii startowej — połącz węzeł START.", ""))
	elif not data.lines.has(data.start_line):
		issues.append(_issue("error", "Linia startowa '%s' nie istnieje." % data.start_line, data.start_line))

	for id in data.lines.keys():
		var line_id := str(id)
		var line: Dictionary = data.lines[id]

		# Węzeł IF ma własne reguły (nie ma tekstu ani wyborów).
		if str(line.get("type", "line")).to_lower() == "if":
			if str(line.get("condition", "")).strip_edges() == "":
				issues.append(_issue("warning", "IF '%s' nie ma warunku (zawsze Prawda)." % line_id, line_id))
			var t_id := str(line.get("next_true", ""))
			var f_id := str(line.get("next_false", ""))
			if t_id == "" and f_id == "":
				issues.append(_issue("error", "IF '%s' nie ma żadnego wyjścia." % line_id, line_id))
			if t_id == "":
				issues.append(_issue("warning", "IF '%s': brak połączenia Prawda (zakończy dialog)." % line_id, line_id))
			elif not data.lines.has(t_id):
				issues.append(_issue("error", "IF '%s': Prawda prowadzi do nieistniejącej linii '%s'." % [line_id, t_id], line_id))
			if f_id == "":
				issues.append(_issue("warning", "IF '%s': brak połączenia Fałsz (zakończy dialog)." % line_id, line_id))
			elif not data.lines.has(f_id):
				issues.append(_issue("error", "IF '%s': Fałsz prowadzi do nieistniejącej linii '%s'." % [line_id, f_id], line_id))
			continue

		var text := str(line.get("text", ""))
		# Cicha linia z sygnałem to zamierzona akcja bez okna (np. cichy koniec),
		# więc brak tekstu nie jest problemem.
		var emit_name := str(line.get("emit", line.get("signal", "")))
		if text.strip_edges() == "" and not bool(line.get("end", false)) and emit_name.strip_edges() == "":
			issues.append(_issue("warning", "Linia '%s' nie ma tekstu." % line_id, line_id))

		var is_end := bool(line.get("end", false))
		var next_id := str(line.get("next", ""))
		var choices: Array = line.get("choices", [])

		if next_id != "" and not data.lines.has(next_id):
			issues.append(_issue("error", "Linia '%s' prowadzi do nieistniejącej linii '%s'." % [line_id, next_id], line_id))

		if next_id == "" and not is_end and choices.is_empty():
			issues.append(_issue("warning", "Linia '%s' kończy dialog, ale nie jest oznaczona jako koniec." % line_id, line_id))

		if choices.size() > MAX_CHOICES:
			issues.append(_issue(
				"warning",
				"Linia '%s' ma %d wyborów — w grze klawisze obsługują tylko %d." % [line_id, choices.size(), MAX_CHOICES],
				line_id
			))

		var seen_texts := {}
		for i in choices.size():
			var choice: Dictionary = choices[i]
			var c_text := str(choice.get("text", ""))
			if c_text.strip_edges() == "":
				issues.append(_issue("warning", "Wybór %d w linii '%s' nie ma tekstu." % [i + 1, line_id], line_id))
			elif seen_texts.has(c_text):
				issues.append(_issue("warning", "Linia '%s' ma dwa identyczne wybory: \"%s\"." % [line_id, c_text], line_id))
			seen_texts[c_text] = true

			var c_next := str(choice.get("next", ""))
			if c_next == "":
				issues.append(_issue("warning", "Wybór %d w linii '%s' nie prowadzi do żadnej linii (zakończy dialog)." % [i + 1, line_id], line_id))
			elif not data.lines.has(c_next):
				issues.append(_issue("error", "Wybór %d w linii '%s' prowadzi do nieistniejącej linii '%s'." % [i + 1, line_id, c_next], line_id))

	# Osiągalność z linii startowej.
	if data.lines.has(data.start_line):
		var reachable := {}
		var queue: Array = [data.start_line]
		while not queue.is_empty():
			var current := str(queue.pop_front())
			if reachable.has(current):
				continue
			reachable[current] = true
			var line: Dictionary = data.lines[current]
			if str(line.get("type", "line")).to_lower() == "if":
				for key in ["next_true", "next_false"]:
					var branch := str(line.get(key, ""))
					if branch != "" and data.lines.has(branch):
						queue.append(branch)
				continue
			var nxt := str(line.get("next", ""))
			if nxt != "" and data.lines.has(nxt):
				queue.append(nxt)
			for c in line.get("choices", []):
				var c_next := str(c.get("next", ""))
				if c_next != "" and data.lines.has(c_next):
					queue.append(c_next)

		for id in data.lines.keys():
			if not reachable.has(str(id)):
				issues.append(_issue("warning", "Linia '%s' jest nieosiągalna (nic do niej nie prowadzi)." % str(id), str(id)))

	return issues


static func has_errors(issues: Array) -> bool:
	for issue in issues:
		if str(issue.get("severity", "")) == "error":
			return true
	return false


static func _issue(severity: String, message: String, line_id: String) -> Dictionary:
	return {"severity": severity, "message": message, "line": line_id}

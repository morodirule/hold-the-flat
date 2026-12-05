@tool
class_name DialogData
extends RefCounted
## Model danych dialogu. Serializuje do tego samego formatu JSON,
## którego używa DialogManager w grze.
##
## Format:
## {
##   "id": "sasiad_demo",
##   "start": "start",
##   "lines": { "<id>": {"speaker", "text", "next", "emit", "end", "choices": [...]} },
##   "_editor": { "positions": { "<id>": [x, y] } }   # ignorowane przez grę
## }

const EDITOR_KEY := "_editor"
const START_POSITION_KEY := "__start__"

var dialog_id: String = "nowy_dialog"
var start_line: String = ""
var lines: Dictionary = {}
var positions: Dictionary = {}


static func from_dict(raw: Dictionary) -> DialogData:
	var data := DialogData.new()
	data.dialog_id = str(raw.get("id", "nowy_dialog"))
	data.start_line = str(raw.get("start", ""))

	var raw_lines: Variant = raw.get("lines", {})
	if typeof(raw_lines) == TYPE_DICTIONARY:
		var lines_dict: Dictionary = raw_lines
		for key in lines_dict.keys():
			var line_raw: Variant = lines_dict[key]
			if typeof(line_raw) != TYPE_DICTIONARY:
				continue
			data.lines[str(key)] = _clean_line(line_raw)

	var editor: Variant = raw.get(EDITOR_KEY, {})
	if typeof(editor) == TYPE_DICTIONARY:
		var pos_raw: Variant = (editor as Dictionary).get("positions", {})
		if typeof(pos_raw) == TYPE_DICTIONARY:
			var pos_dict: Dictionary = pos_raw
			for key in pos_dict.keys():
				var arr: Variant = pos_dict[key]
				if arr is Array and (arr as Array).size() >= 2:
					data.positions[str(key)] = Vector2(float(arr[0]), float(arr[1]))

	if data.start_line == "" and not data.lines.is_empty():
		data.start_line = str(data.lines.keys()[0])
	return data


static func load_from_file(path: String) -> DialogData:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	return DialogData.from_dict(parsed)


func to_dict() -> Dictionary:
	var out_lines := {}
	for id in lines.keys():
		out_lines[str(id)] = _serialize_line(lines[id])

	var positions_out := {}
	for id in positions.keys():
		var p: Vector2 = positions[id]
		positions_out[str(id)] = [p.x, p.y]

	return {
		"id": dialog_id,
		"start": start_line,
		"lines": out_lines,
		EDITOR_KEY: {"positions": positions_out},
	}


func save_to_file(path: String) -> Error:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "\t", false, true))
	file.close()
	return OK


static func _clean_line(raw: Dictionary) -> Dictionary:
	if str(raw.get("type", "line")).to_lower() == "if":
		return {
			"type": "if",
			"condition": str(raw.get("condition", "")),
			"next_true": str(raw.get("next_true", raw.get("true", ""))),
			"next_false": str(raw.get("next_false", raw.get("false", ""))),
		}
	var out := {
		"speaker": str(raw.get("speaker", "")),
		"text": str(raw.get("text", "")),
		"next": str(raw.get("next", "")),
		"emit": str(raw.get("emit", raw.get("signal", ""))),
		"end": bool(raw.get("end", false)),
		"choices": [],
	}
	var raw_choices: Variant = raw.get("choices", [])
	if raw_choices is Array:
		for c in raw_choices:
			if typeof(c) != TYPE_DICTIONARY:
				continue
			out["choices"].append({
				"text": str(c.get("text", "")),
				"next": str(c.get("next", "")),
				"emit": str(c.get("emit", c.get("signal", ""))),
			})
	return out


static func _serialize_line(line: Dictionary) -> Dictionary:
	if str(line.get("type", "line")).to_lower() == "if":
		var if_out := {"type": "if", "condition": str(line.get("condition", ""))}
		var next_true := str(line.get("next_true", ""))
		if next_true != "":
			if_out["next_true"] = next_true
		var next_false := str(line.get("next_false", ""))
		if next_false != "":
			if_out["next_false"] = next_false
		return if_out
	var out := {}
	var speaker := str(line.get("speaker", ""))
	if speaker != "":
		out["speaker"] = speaker
	out["text"] = str(line.get("text", ""))

	var emit_name := str(line.get("emit", ""))
	if emit_name != "":
		out["emit"] = emit_name

	if bool(line.get("end", false)):
		out["end"] = true

	var next_id := str(line.get("next", ""))
	if next_id != "":
		out["next"] = next_id

	var choices_out := []
	var raw_choices: Variant = line.get("choices", [])
	if raw_choices is Array:
		for c in raw_choices:
			if typeof(c) != TYPE_DICTIONARY:
				continue
			var ch := {}
			ch["text"] = str(c.get("text", ""))
			var c_next := str(c.get("next", ""))
			if c_next != "":
				ch["next"] = c_next
			var c_emit := str(c.get("emit", ""))
			if c_emit != "":
				ch["emit"] = c_emit
			choices_out.append(ch)
	if not choices_out.is_empty():
		out["choices"] = choices_out

	return out

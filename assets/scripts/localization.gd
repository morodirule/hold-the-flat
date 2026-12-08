extends Node

signal language_changed(locale: String)

const FILES := [
	"res://assets/localization/ui_en.json",
	"res://assets/localization/dialogs_en.json",
	"res://assets/localization/dialogs_extra.json",
]

var _english: Dictionary = {}
var _polish: Translation
var _translation: Translation
var _registered_domain: StringName = &"__none__"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_strings()
	_build_translations()
	get_tree().node_added.connect(_on_node_added)
	call_deferred("_ensure_domain")


func _on_node_added(node: Node) -> void:
	if node is Control:
		call_deferred("refresh_ui", node)


func _process(_delta: float) -> void:
	_ensure_domain()


func _load_strings() -> void:
	_english.clear()
	for path in FILES:
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		for key in (parsed as Dictionary).keys():
			var source := str(key)
			var target := str((parsed as Dictionary)[key])
			_english[source] = target
			var stripped := source.strip_edges()
			if stripped != "" and stripped != source and not _english.has(stripped):
				_english[stripped] = target


func _build_translations() -> void:
	_polish = Translation.new()
	_polish.locale = "pl"
	_translation = Translation.new()
	_translation.locale = "en"
	for key in _english.keys():
		_polish.add_message(str(key), str(key))
		_translation.add_message(str(key), str(_english[key]))
	TranslationServer.add_translation(_polish)
	TranslationServer.add_translation(_translation)


func _ensure_domain() -> void:
	if not is_inside_tree():
		return
	var root := get_tree().root
	var domain := root.get_translation_domain()
	if domain == _registered_domain:
		return
	_registered_domain = domain
	var translation_domain := TranslationServer.get_or_add_domain(domain)
	translation_domain.add_translation(_polish)
	translation_domain.add_translation(_translation)
	refresh_ui(root)


func t(text: String) -> String:
	if text.is_empty():
		return text
	if TranslationServer.get_locale() == "en":
		if _english.has(text):
			return str(_english[text])
		var stripped := text.strip_edges()
		if stripped != text and _english.has(stripped):
			return str(_english[stripped])
		return str(TranslationServer.translate(text))
	return text


func set_language(code: String) -> void:
	var locale := "en" if code == "en" else "pl"
	TranslationServer.set_locale(locale)
	_ensure_domain()
	refresh_ui(get_tree().root if is_inside_tree() else null)
	language_changed.emit(locale)


func refresh_ui(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	_refresh_node(root)
	for child in root.get_children():
		refresh_ui(child)


func _refresh_node(node: Node) -> void:
	if node is OptionButton:
		var option := node as OptionButton
		var sources: Array = option.get_meta("loc_option_sources") if option.has_meta("loc_option_sources") else []
		if sources.size() != option.item_count:
			sources = []
			for i in option.item_count:
				sources.append(option.get_item_text(i))
			option.set_meta("loc_option_sources", sources)
		for i in option.item_count:
			option.set_item_text(i, t(str(sources[i])))
	elif node is Label or node is Button or node is RichTextLabel or node is LineEdit:
		if node is Button and node.has_meta("loc_section_title"):
			var title := str(node.get_meta("loc_section_title", ""))
			var expanded := bool(node.get_meta("loc_section_expanded", false))
			node.set("text", ("v  " if expanded else ">  ") + t(title))
			return
		var raw: Variant = node.get("text")
		if raw is String:
			var source: Variant = node.get_meta("loc_source") if node.has_meta("loc_source") else null
			if source == null and (_english.has(raw) or _english.has(str(raw).strip_edges())):
				source = raw
				node.set_meta("loc_source", source)
			if source != null:
				var translated := t(str(source))
				if str(raw) != translated:
					node.set("text", translated)
	if node is Control:
		var tooltip: Variant = node.get("tooltip_text")
		if tooltip is String and str(tooltip) != "":
			var tooltip_source: Variant = node.get_meta("loc_tooltip_source") if node.has_meta("loc_tooltip_source") else null
			if tooltip_source == null and _english.has(tooltip):
				tooltip_source = tooltip
				node.set_meta("loc_tooltip_source", tooltip_source)
			if tooltip_source != null:
				var translated_tooltip := t(str(tooltip_source))
				if str(tooltip) != translated_tooltip:
					node.set("tooltip_text", translated_tooltip)

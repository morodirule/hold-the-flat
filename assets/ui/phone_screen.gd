extends Control
## Ekran telefonu na assetach z res://assets/phone/.
##
## Trzy aplikacje (G przełącza, ikony są klikalne):
##   SMS — lista kontaktów (tło "lista kontaktow bez kontaktow.png",
##     wiersze "kontakt pusty.png" / "kontakt z nowa wiadomoscia.png");
##     kontakt otwiera czat (tło "czat.png", dymki składane z 3 pasów
##     "chmurka wieksza.png": góra + rozciągany środek + dół z ogonem).
##     G / ikona SMS w czacie wraca do listy.
##   EKWIPUNEK — lista przedmiotów z InventoryManager (nazwy z items.json).
##   ZADANIA — tło "zadania tlo.png", karty "zadania chmurka mala/srednia/duza".
##
## Latarka NIE jest już aplikacją: Q przełącza SpotLight3D
## tylko przy wyjętym telefonie (patrz player.gd).
##
## API (używa tego IntroSequence i PlayerUi — bez zmian):
## show_screen / hide_screen / next_app / open_app / current_app /
## set_thread / add_message / clear_thread. Nowe: open_chat / close_chat,
## show_typing / hide_typing ("X pisze…" na dole otwartego czatu).

signal screen_opened
signal screen_closed

const APPS := ["sms", "inventory", "tasks"]

const BG_IDLE := "res://assets/phone/telefon bez przyciskow.png"
const BG_CONTACTS := "res://assets/phone/lista kontaktow bez kontaktow.png"
const BG_CHAT := "res://assets/phone/czat.png"
const BG_TASKS := "res://assets/phone/zadania tlo.png"
const BUBBLE_SMALL := "res://assets/phone/chmurka mniejsza.png"
const BUBBLE_BIG := "res://assets/phone/chmurka wieksza.png"
const ROW_EMPTY := "res://assets/phone/kontakt pusty.png"
const ROW_UNREAD := "res://assets/phone/kontakt z nowa wiadomoscia.png"
const TASK_SMALL := "res://assets/phone/zadania chmurka mala.png"
const TASK_MEDIUM := "res://assets/phone/zadania chmurka srednia.png"
const TASK_BIG := "res://assets/phone/zadania chmurka duza.png"

## Dzień 3: telefon nie pokazuje już listy zadań — tylko jeden cel ewakuacji.
const D3_EVAC_OBJECTIVE := "Sprawdź, czy nikt nie został w mieszkaniach, i przygotuj się do ewakuacji."

## Intro dnia 1 (RCB + SMS od Mateusza) trzymamy w jednym pliku danych.
## Telefon czyta z niego domyślny wątek, a IntroSequence odtwarza go krok po kroku.
const INTRO_DATA_PATH := "res://assets/dialogs/intro_morning.json"

const NOTIFY_SECONDS := 2.5
const ICON_ON := Color.WHITE
const ICON_OFF := Color(0.55, 0.55, 0.6, 1)
const INK := Color(0.05, 0.05, 0.06, 1)

@onready var _bg: TextureRect = $Bg
@onready var _clock: Label = $Margin/VBox/TopRow/Clock
@onready var _battery: Label = $Margin/VBox/TopRow/Battery
@onready var _clock_big: Label = $Margin/VBox/ClockBig
@onready var _app_body: RichTextLabel = $Margin/VBox/AppBody
@onready var _sms_list: ScrollContainer = $Margin/VBox/SmsList
@onready var _contacts_box: VBoxContainer = $Margin/VBox/SmsList/ContactsBox
@onready var _sms_chat: ScrollContainer = $Margin/VBox/SmsChat
@onready var _chat_box: VBoxContainer = $Margin/VBox/SmsChat/ChatBox
@onready var _tasks_list: ScrollContainer = $Margin/VBox/TasksList
@onready var _tasks_box: VBoxContainer = $Margin/VBox/TasksList/TasksBox
@onready var _notify: TextureRect = $Margin/VBox/Notify
@onready var _btn_sms: Button = $Margin/VBox/IconBar/BtnSms
@onready var _btn_tasks: Button = $Margin/VBox/IconBar/BtnTasks
@onready var _btn_inv: Button = $Margin/VBox/IconBar/BtnInv
@onready var _hint: Label = $Margin/VBox/Hint

var _current_index: int = 0
## Pusty = lista kontaktów, inaczej otwarty czat z tym nadawcą.
var _chat_with: String = ""
var _show_tween: Tween = null
var _clock_timer: float = 0.0
## Wątek SMS: [{sender, time, text, outgoing}].
var _messages: Array[Dictionary] = []
## Nadawcy z nieprzeczytaną wiadomością.
var _unread: Dictionary = {}
var _notify_token: int = 0
var _font_scale: float = 1.0
## Jednorazowo: po przebudowie czatu ustaw górę zamiast dołu (intro).
var _chat_snap_top: bool = false
## Nadawca pokazywany jako "pisze…" na dole otwartego czatu ("" = brak).
var _typing_from: String = ""
var _typing_timer: float = 0.0
var _typing_dots: int = 0
var _typing_label: Label = null


func _ready() -> void:
	visible = false
	pivot_offset = size * 0.5
	resized.connect(_update_pivot)
	_btn_sms.pressed.connect(_on_icon_pressed.bind("sms"))
	_btn_tasks.pressed.connect(_on_icon_pressed.bind("tasks"))
	_btn_inv.pressed.connect(_on_icon_pressed.bind("inventory"))
	# Ikony tylko myszką; Enter/Space nie przełącza aplikacji.
	for b in [_btn_sms, _btn_tasks, _btn_inv]:
		b.focus_mode = Control.FOCUS_NONE
	_connect_task_signals()
	_connect_inventory_signals()
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal("settings_changed"):
		sm.settings_changed.connect(_on_settings_changed)
	_update_clock()
	_update_battery()
	_load_default_thread()
	_refresh()


func _process(delta: float) -> void:
	if not visible:
		_animate_typing(delta)
		return
	_animate_typing(delta)
	_clock_timer += delta
	if _clock_timer >= 5.0:
		_clock_timer = 0.0
		_update_clock()
		_update_battery()


## Kropki "pisze…" animują się same (telefon jak żywy), też przy schowanym ekranie.
func _animate_typing(delta: float) -> void:
	if _typing_from == "":
		return
	_typing_timer += delta
	if _typing_timer < 0.45:
		return
	_typing_timer = 0.0
	_typing_dots = (_typing_dots + 1) % 4
	if is_instance_valid(_typing_label):
		_typing_label.text = "%s pisze%s" % [_typing_from, "...".substr(0, _typing_dots)]


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# Przewijanie: strzałki/d-pad, PgUp/PgDn, Home/End oraz kółko myszy.
	# Kółko obsługujemy jawnie, bo przy przechwyconym kursorze nie zawsze
	# trafia w kontrolkę pod nim. Unhandled działa po nawigacji focusu GUI,
	# więc strzałki na liście kontaktów najpierw przenoszą focus między
	# wierszami (follow_focus), a dopiero potem przewijają.
	var box := _active_scroll_box()
	if box != null:
		var scrolled := true
		if _scroll_action(event, ["ui_down"]):
			box.scroll_vertical += 30
		elif _scroll_action(event, ["ui_up"]):
			box.scroll_vertical -= 30
		elif _scroll_action(event, ["ui_page_down", "ui_pgdown"]):
			box.scroll_vertical += int(box.size.y)
		elif _scroll_action(event, ["ui_page_up", "ui_pgup"]):
			box.scroll_vertical -= int(box.size.y)
		elif _scroll_action(event, ["ui_home"]):
			box.scroll_vertical = 0
		elif _scroll_action(event, ["ui_end"]):
			box.scroll_vertical = int(box.get_v_scroll_bar().max_value)
		elif _wheel(event, MOUSE_BUTTON_WHEEL_DOWN):
			box.scroll_vertical += 60
		elif _wheel(event, MOUSE_BUTTON_WHEEL_UP):
			box.scroll_vertical -= 60
		else:
			scrolled = false
		if scrolled:
			get_viewport().set_input_as_handled()
			return
	elif current_app() == "inventory" and _app_body.visible:
		# Ekwipunek to długa lista w RichTextLabel (kółko + klawisze).
		var moved := true
		if _scroll_action(event, ["ui_down"]):
			_scroll_inventory(3)
		elif _scroll_action(event, ["ui_up"]):
			_scroll_inventory(-3)
		elif _scroll_action(event, ["ui_page_down", "ui_pgdown"]):
			_scroll_inventory(_app_body.get_visible_line_count())
		elif _scroll_action(event, ["ui_page_up", "ui_pgup"]):
			_scroll_inventory(-_app_body.get_visible_line_count())
		elif _scroll_action(event, ["ui_home"]):
			_scroll_inventory(-1000000)
		elif _scroll_action(event, ["ui_end"]):
			_scroll_inventory(1000000)
		elif _wheel(event, MOUSE_BUTTON_WHEEL_DOWN):
			_scroll_inventory(3)
		elif _wheel(event, MOUSE_BUTTON_WHEEL_UP):
			_scroll_inventory(-3)
		else:
			moved = false
		if moved:
			get_viewport().set_input_as_handled()
			return


func _wheel(event: InputEvent, button: MouseButton) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == button


## Własny offset przewijania ekwipunku (RichTextLabel nie wystawia gettera).
var _inventory_scroll: int = 0


func _scroll_inventory(delta_lines: int) -> void:
	var total := _app_body.get_line_count()
	var shown := maxi(1, _app_body.get_visible_line_count())
	_inventory_scroll = clampi(_inventory_scroll + delta_lines, 0, maxi(0, total - shown))
	_app_body.scroll_to_line(_inventory_scroll)


## ScrollContainer aktualnie widocznej listy (czat / kontakty / zadania).
## Zwraca null na latarce (tam nie ma listy do przewijania).
func _active_scroll_box() -> ScrollContainer:
	if current_app() == "sms":
		if _chat_with != "":
			return _sms_chat if _sms_chat.visible else null
		return _sms_list if _sms_list.visible else null
	if current_app() == "tasks":
		return _tasks_list if _tasks_list.visible else null
	return null


## Porównanie akcji z tolerancją na aliasy (projekt używa ui_page_*,
## starsze mapy ui_pg*). Brak has_action = brak błędu InputMap w konsoli.
func _scroll_action(event: InputEvent, names: Array[String]) -> bool:
	for action_name in names:
		if InputMap.has_action(action_name) and event.is_action(action_name):
			return true
	return false


func show_screen(_instant: bool = false, reset: bool = true) -> void:
	if visible:
		return
	visible = true
	if reset:
		_current_index = 0
		_chat_with = ""
	_update_clock()
	_update_battery()
	_update_pivot()
	_refresh()
	if _reduce_motion():
		scale = Vector2.ONE
		modulate = Color.WHITE
		_focus_active_control.call_deferred()
		screen_opened.emit()
		return
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()
	# Krótki "power-on": ekran rozciąga się w pionie i rozjaśnia.
	scale = Vector2(1.0, 0.03)
	modulate = Color(1.5, 1.5, 1.4, 0.0)
	_show_tween = create_tween()
	_show_tween.set_parallel(true)
	_show_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_show_tween.tween_property(self, "scale", Vector2.ONE, 0.22)
	_show_tween.tween_property(self, "modulate", Color.WHITE, 0.18)
	_focus_active_control.call_deferred()
	screen_opened.emit()


func hide_screen(_reset: bool = true) -> void:
	if not visible:
		return
	if _show_tween != null and _show_tween.is_valid():
		_show_tween.kill()
	visible = false
	scale = Vector2.ONE
	modulate = Color.WHITE
	if is_inside_tree():
		get_viewport().gui_release_focus()
	screen_closed.emit()


## Przełącza na następną aplikację. W otwartym czacie G wraca do listy
## kontaktów zamiast wychodzić z SMS-ów.
func next_app() -> void:
	if current_app() == "sms" and _chat_with != "":
		close_chat()
		return
	_current_index = (_current_index + 1) % APPS.size()
	_chat_with = ""
	_refresh()
	if visible:
		_focus_active_control()


func current_app() -> String:
	return APPS[_current_index]


## Otwiera konkretną aplikację (np. intro wymusza "sms").
## SMS otwiera się od razu na najnowszej rozmowie; lista kontaktów jest
## krok wstecz (G / ikona SMS w czacie). "flashlight" to stara nazwa
## aplikacji ekwipunku — mapowana dla kompatybilności.
func open_app(app_id: String) -> void:
	if app_id == "flashlight":
		app_id = "inventory"
	var index := APPS.find(app_id)
	if index < 0:
		return
	_current_index = index
	_chat_with = _latest_partner() if app_id == "sms" else ""
	if visible:
		_refresh()


## Otwiera czat z danym nadawcą (z listy kontaktów).
func open_chat(partner: String) -> void:
	if partner == "":
		return
	_current_index = APPS.find("sms")
	_chat_with = partner
	_unread.erase(partner)
	if visible:
		_refresh()
		_focus_active_control()


## Wraca z czatu do listy kontaktów.
func close_chat() -> void:
	_chat_with = ""
	if visible:
		_refresh()
		_focus_active_control()


## Pokazuje dymek "X pisze…" na dole czatu (intro: odpowiedź rozmówcy).
## Gdy lista kontaktów jest otwarta, przełącza na czat z tym nadawcą —
## tak samo jak przychodząca wiadomość w add_message.
func show_typing(sender: String) -> void:
	var who := sender.strip_edges()
	if who == "":
		return
	_typing_from = who
	_typing_dots = 0
	_typing_timer = 0.0
	_typing_label = null
	if current_app() == "sms":
		if _chat_with == "":
			_chat_with = who
			_unread.erase(who)
		if visible and _chat_with == who:
			_refresh()


## Gasi dymek "pisze…". Puste who gasi każdy, podane tylko zgodny.
func hide_typing(who: String = "") -> void:
	var target := who.strip_edges()
	if target != "" and target != _typing_from:
		return
	_typing_from = ""
	_typing_label = null
	if visible and current_app() == "sms" and _chat_with != "":
		_refresh()


func is_typing() -> bool:
	return _typing_from != ""


## Ustawia cały wątek SMS (używane przez intro i przy wczytywaniu sceny).
func set_thread(messages: Array) -> void:
	_messages.clear()
	_unread.clear()
	_chat_with = ""
	_typing_from = ""
	_typing_label = null
	for message in messages:
		if typeof(message) == TYPE_DICTIONARY:
			_messages.append((message as Dictionary).duplicate(true))
	if visible:
		_refresh()


## Dokłada jedną wiadomość na koniec wątku (intro pokazuje je po kolei).
## Gdy SMS-y są otwarte, czat przeskakuje na żywo do nowej wiadomości;
## w innych aplikacjach zapala się tylko baner.
## `snap_top` = po przebudowie pokaż początek wątku (pierwszy SMS w intro).
func add_message(message: Dictionary, snap_top: bool = false) -> void:
	var copy := message.duplicate(true)
	# Czas odbioru = bieżący czas w grze (SMS-y przychodzą "teraz").
	copy["time"] = _format_game_time()
	_messages.append(copy)
	var partner := _partner_for(copy)
	if partner != "" and current_app() == "sms":
		_chat_with = partner
		_unread.erase(partner)
	elif partner != "":
		_unread[partner] = true
	_flash_notify()
	_chat_snap_top = snap_top
	if visible:
		_refresh()


func clear_thread() -> void:
	_messages.clear()
	_unread.clear()
	_chat_with = ""
	_typing_from = ""
	_typing_label = null
	if visible:
		_refresh()


func _update_pivot() -> void:
	pivot_offset = size * 0.5


func _on_icon_pressed(app_id: String) -> void:
	# Ikona SMS w otwartym czacie wraca do listy kontaktów.
	if app_id == "sms" and current_app() == "sms" and _chat_with != "":
		close_chat()
		return
	open_app(app_id)
	if visible:
		_focus_active_control()


func _focus_active_control() -> void:
	if not visible:
		return
	match current_app():
		"inventory":
			pass # lista tylko do odczytu; Q przełącza latarkę fizycznie
		"sms":
			if _chat_with == "":
				var first := _first_contact_button()
				if first != null:
					first.grab_focus()
					return
		"tasks":
			pass


func _first_contact_button() -> Button:
	for child in _contacts_box.get_children():
		var button := child.get_node_or_null("Hit") as Button
		if button != null:
			return button
	return null


func _refresh() -> void:
	var app := current_app()
	_btn_inv.modulate = ICON_ON if app == "inventory" else ICON_OFF
	_btn_sms.modulate = ICON_ON if app == "sms" else ICON_OFF
	_btn_tasks.modulate = ICON_ON if app == "tasks" else ICON_OFF
	_apply_text_settings()
	_clock_big.visible = app == "inventory"
	_app_body.visible = app == "inventory"
	_sms_list.visible = app == "sms" and _chat_with == ""
	_sms_chat.visible = app == "sms" and _chat_with != ""
	_tasks_list.visible = app == "tasks"
	# Baner nowej wiadomości ma sens tylko na SMS-ie; na innych aplikacjach
	# i tak znika sam po czasie (patrz _flash_notify).
	_notify.visible = _notify.visible and app == "sms"
	match app:
		"inventory":
			_set_bg(BG_IDLE)
			_app_body.text = _inventory_text()
			_inventory_scroll = 0
			_app_body.scroll_to_line(0)
		"sms":
			if _chat_with == "":
				_set_bg(BG_CONTACTS)
				_rebuild_contacts()
			else:
				_set_chat_bg()
				_rebuild_chat()
		"tasks":
			_set_bg(BG_TASKS)
			_rebuild_tasks()


func _set_bg(path: String) -> void:
	var tex := load(path) as Texture2D
	if tex != null:
		_bg.texture = tex


## Czat bez wbudowanego paska "Wiadomość tekstowa.." — dolny pasek z artu
## przykrywałby pasek ikon; wycinamy go, nasza IconBar siada na tle miasta.
func _set_chat_bg() -> void:
	var tex := load(BG_CHAT) as Texture2D
	if tex == null:
		return
	var cut := AtlasTexture.new()
	cut.atlas = tex
	cut.region = Rect2(0, 0, tex.get_width(), tex.get_height() * 0.86)
	_bg.texture = cut


# ---------------------------------------------------------- kontakty / czat

## Unikalni nadawcy (bez własnych wiadomości), w kolejności ostatniej aktywności.
func _contacts() -> Array[String]:
	var out: Array[String] = []
	for message in _messages:
		if bool(message.get("outgoing", false)):
			continue
		var sender := str(message.get("sender", "?"))
		out.erase(sender)
		out.append(sender)
	return out


## Rozmówca wiadomości wychodzącej: ostatni nadawca przychodzący przed nią.
func _latest_partner() -> String:
	for i in range(_messages.size() - 1, -1, -1):
		var message: Dictionary = _messages[i]
		if not bool(message.get("outgoing", false)):
			return str(message.get("sender", ""))
	return ""


## Rozmówca wiadomości wychodzącej: ostatni nadawca przychodzący przed nią.
func _partner_for(message: Dictionary) -> String:
	if not bool(message.get("outgoing", false)):
		return str(message.get("sender", ""))
	var last := ""
	for older in _messages:
		if older == message:
			break
		if not bool(older.get("outgoing", false)):
			last = str(older.get("sender", ""))
	return last


## Wątek z danym rozmówcą (jego wiadomości + dopasowane odpowiedzi gracza).
func _thread_with(partner: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var last := ""
	for message in _messages:
		if bool(message.get("outgoing", false)):
			if last == partner:
				out.append(message)
		else:
			last = str(message.get("sender", ""))
			if last == partner:
				out.append(message)
	return out


func _rebuild_contacts() -> void:
	# Odbudowa wierszy usuwa (queue_free) przycisk, który miał focus —
	# zapamiętaj nadawcę spod focusu i przywróć go po przebudowie, żeby
	# strzałki/gamepad + Enter dalej otwierały czat.
	var keep := _focused_contact_sender()
	for child in _contacts_box.get_children():
		child.queue_free()
	for sender in _contacts():
		_contacts_box.add_child(_contact_row(sender, _unread.has(sender)))
	_snap_bottom(_sms_list)
	_restore_contacts_focus.call_deferred(keep)


## Nadawca wiersza, który ma teraz focus ("" gdy żaden).
func _focused_contact_sender() -> String:
	if not is_inside_tree():
		return ""
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner == null or not is_instance_valid(focus_owner):
		return ""
	var btn := focus_owner as Button
	if btn == null or not _contacts_box.is_ancestor_of(btn):
		return ""
	# Hit ma tooltip_text = sender (patrz _contact_row).
	return str(btn.tooltip_text)


## Po przebudowie listy kontaktów focus ląduje na wierszu `preferred`
## (poprzednio wybrany nadawca), a gdy go nie ma — na pierwszym wierszu.
func _restore_contacts_focus(preferred: String = "") -> void:
	if not visible or current_app() != "sms" or _chat_with != "":
		return
	if not is_inside_tree():
		return
	var target: Button = null
	if preferred != "":
		for child in _contacts_box.get_children():
			var hit := child.get_node_or_null("Hit") as Button
			if hit != null and str(hit.tooltip_text) == preferred:
				target = hit
				break
	if target == null:
		target = _first_contact_button()
	if target != null and is_instance_valid(target):
		target.grab_focus()


func _contact_row(sender: String, has_new: bool) -> Control:
	var row := Control.new()
	row.custom_minimum_size = Vector2(0, 46)
	var art := TextureRect.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture = load(ROW_UNREAD if has_new else ROW_EMPTY) as Texture2D
	row.add_child(art)
	var name := Label.new()
	name.set_anchors_preset(Control.PRESET_FULL_RECT)
	name.offset_left = 52
	name.offset_right = -8
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name.clip_text = true
	name.add_theme_font_size_override("font_size", _scaled(15))
	name.add_theme_color_override("font_color", INK)
	name.text = sender
	row.add_child(name)
	var hit := Button.new()
	hit.name = "Hit"
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.flat = true
	hit.text = ""
	hit.tooltip_text = sender
	hit.pressed.connect(open_chat.bind(sender))
	row.add_child(hit)
	return row


func _rebuild_chat() -> void:
	for child in _chat_box.get_children():
		child.queue_free()
	for message in _thread_with(_chat_with):
		var outgoing := bool(message.get("outgoing", false))
		var who := "TY" if outgoing else _chat_with
		var when := str(message.get("time", ""))
		var head := who if when == "" else "%s · %s" % [who, when]
		var body := str(message.get("text", ""))
		# Jeden dymek na wiadomość o dowolnej wysokości: NinePatch
		# (StyleBoxTexture) rozciąga środek, ogon i ramka zostają ostre.
		var full := body if head == "" else "%s\n%s" % [head, body]
		_chat_box.add_child(_sms_bubble(full, outgoing))
	if _typing_from != "" and _typing_from == _chat_with:
		_chat_box.add_child(_typing_card(_typing_from))
	var to_top := _chat_snap_top
	_chat_snap_top = false
	if to_top:
		_snap_top(_sms_chat)
	else:
		_snap_bottom(_sms_chat)


## 3-slice z "chmurka wieksza.png" (1136x892):
## - góra (y=0..40, 7 px na ekranie): górna czarna ramka + narożniki
## - środek (y=40..760): identyczne wiersze (lewa/prawa ramka 18 px + biały środek),
##   więc rozciąganie w pionie do dowolnej wysokości tekstu działa jak tilemapa
## - dół (y=760..892, 23 px na ekranie): dolna ramka z otworem w ogon + sam ogon
const BUBBLE_SRC_W := 1136.0
const BUBBLE_TOP_SRC_H := 40.0
const BUBBLE_MID_SRC_H := 720.0
const BUBBLE_BOT_SRC_H := 132.0
const BUBBLE_TOP_H := 7.0
const BUBBLE_BOT_H := 23.0

var _bubble_top_tex: AtlasTexture = null
var _bubble_mid_tex: AtlasTexture = null
var _bubble_bot_tex: AtlasTexture = null


func _ensure_bubble_slices() -> void:
	if _bubble_top_tex != null:
		return
	var tex := load(BUBBLE_BIG) as Texture2D
	_bubble_top_tex = AtlasTexture.new()
	_bubble_top_tex.atlas = tex
	_bubble_top_tex.region = Rect2(0.0, 0.0, BUBBLE_SRC_W, BUBBLE_TOP_SRC_H)
	_bubble_mid_tex = AtlasTexture.new()
	_bubble_mid_tex.atlas = tex
	_bubble_mid_tex.region = Rect2(0.0, BUBBLE_TOP_SRC_H, BUBBLE_SRC_W, BUBBLE_MID_SRC_H)
	_bubble_bot_tex = AtlasTexture.new()
	_bubble_bot_tex.atlas = tex
	_bubble_bot_tex.region = Rect2(0.0, BUBBLE_TOP_SRC_H + BUBBLE_MID_SRC_H, BUBBLE_SRC_W, BUBBLE_BOT_SRC_H)


func _slice_rect(slice_tex: Texture2D, min_h: float, expand_v: bool, flip_art: bool) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = slice_tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.flip_h = flip_art
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_v:
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		tr.custom_minimum_size = Vector2(0.0, min_h)
	return tr


## Jeden dymek SMS o dowolnej wysokości: MarginContainer dopasowuje się
## do wysokości wieloliniowego Labela (clip_text = false!), a pod spodem
## 3 pasy z "chmurka wieksza.png" rysują ramkę i ogon w skali 1:1 z szerokością.
func _sms_bubble(text: String, outgoing: bool = false) -> Control:
	_ensure_bubble_slices()
	var bubble := MarginContainer.new()
	bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		bubble.add_theme_constant_override(side, 0)

	var bg_box := VBoxContainer.new()
	bg_box.name = "BgBox"
	bg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bg_box.add_theme_constant_override("separation", 0)
	bg_box.add_child(_slice_rect(_bubble_top_tex, BUBBLE_TOP_H, false, outgoing))
	bg_box.add_child(_slice_rect(_bubble_mid_tex, 0.0, true, outgoing))
	bg_box.add_child(_slice_rect(_bubble_bot_tex, BUBBLE_BOT_H, false, outgoing))
	bubble.add_child(bg_box)

	var text_margin := MarginContainer.new()
	text_margin.name = "TextMargin"
	text_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_margin.add_theme_constant_override("margin_left", _scaled(12))
	text_margin.add_theme_constant_override("margin_right", _scaled(12))
	text_margin.add_theme_constant_override("margin_top", int(BUBBLE_TOP_H) + _scaled(4))
	text_margin.add_theme_constant_override("margin_bottom", int(BUBBLE_BOT_H) + _scaled(4))

	var label := Label.new()
	label.name = "Text"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = false
	label.add_theme_font_size_override("font_size", _scaled(12))
	label.add_theme_color_override("font_color", INK)
	label.text = text if text != "" else "…"
	text_margin.add_child(label)
	bubble.add_child(text_margin)
	return bubble


## Dymek "X pisze…" na dole czatu. Kropki dopisuje _animate_typing.
func _typing_card(sender: String) -> Control:
	var card := _sms_bubble("%s pisze" % sender, false)
	card.name = "TypingCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_typing_label = card.get_node_or_null("TextMargin/Text") as Label
	_typing_dots = 0
	_typing_timer = 0.0
	return card


## Po przebudowie listy pokazuje najnowszy dół (jak prawdziwy czat).
## Czeka aż layout się ustabilizuje (zawijanie tekstu rośnie klatkami).
var _snap_token: int = 0


func _snap_bottom(box: ScrollContainer) -> void:
	if not is_inside_tree():
		return
	_snap_token += 1
	var token := _snap_token
	var last := -1.0
	var stable := 0
	for i in 12:
		await get_tree().process_frame
		if token != _snap_token or not is_instance_valid(box) or not box.visible:
			return
		var m := box.get_v_scroll_bar().max_value
		if is_equal_approx(m, last):
			stable += 1
		else:
			stable = 0
		last = m
		if stable >= 2:
			break
	box.scroll_vertical = int(box.get_v_scroll_bar().max_value)


## Lustrzane odbicie _snap_bottom: po przebudowie listy zadań pokazuje jej
## górę (pierwsze zadanie). Ta sama logika stabilizacji + token, żeby nowy
## snap unieważniał starszy.
func _snap_top(box: ScrollContainer) -> void:
	if not is_inside_tree():
		return
	_snap_token += 1
	var token := _snap_token
	var last := -1.0
	var stable := 0
	for i in 12:
		await get_tree().process_frame
		if token != _snap_token or not is_instance_valid(box) or not box.visible:
			return
		var m := box.get_v_scroll_bar().max_value
		if is_equal_approx(m, last):
			stable += 1
		else:
			stable = 0
		last = m
		if stable >= 2:
			break
	box.scroll_vertical = 0


## Dzieli długi tekst na kawałki po granicach słów — każdy dymek ma
## stałą wysokość, więc zamiast upychać, dokładamy kolejny dymek.
## (Determinystyczne układanie słów; String.rfind ma tu mylącą semantykę.)
func _chunk_text(text: String, limit: int) -> Array[String]:
	var out: Array[String] = []
	var cur := ""
	for word in text.strip_edges().split(" ", false):
		var add := word if cur == "" else " " + word
		if cur.length() + add.length() > limit and cur != "":
			out.append(cur)
			cur = word
		else:
			cur += add
	if cur != "":
		out.append(cur)
	if out.is_empty():
		out.append("…")
	return out


## Sztywna karta: tło o wysokości z proporcji grafiki (telefon ma zawsze
## ~200 px szerokości środka) + przycięty napis na wierzchu. Rozmiar nie
## zależy od pomiaru tekstu, więc nic nie wypływa na sąsiednie karty.
const CARD_W := 200.0


func _art_card(tex_path: String, text: String, px: int, pad_l: float, pad_t: float, pad_r: float, pad_b: float, center: bool = false, flip_art: bool = false, clip: bool = true, extra_h: float = 0.0) -> Control:
	var tex := load(tex_path) as Texture2D
	var row := Control.new()
	var h := CARD_W * float(tex.get_height()) / maxf(1.0, float(tex.get_width())) + extra_h
	row.custom_minimum_size = Vector2(0, h)
	var art := TextureRect.new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.flip_h = flip_art
	art.texture = tex
	row.add_child(art)
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = pad_l
	label.offset_top = pad_t
	label.offset_right = -pad_r
	label.offset_bottom = -pad_b
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = clip
	if center:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", _scaled(px))
	label.add_theme_color_override("font_color", INK)
	label.text = text
	row.add_child(label)
	return row


## Zachowane dla kompatybilności: teraz jeden dymek NinePatch na tekst.
func _sms_card(group: String, outgoing: bool = false) -> Control:
	return _sms_bubble(group, outgoing)


func _bubble_card(body_text: String, head: String, outgoing: bool = false) -> Control:
	var full := body_text if head == "" else "%s\n%s" % [head, body_text]
	return _sms_bubble(full, outgoing)


# ------------------------------------------------------------------ zadania

func _rebuild_tasks() -> void:
	for child in _tasks_box.get_children():
		child.queue_free()
	_tasks_box.add_child(_tasks_header())
	# Dzień 3: wszystkie (nieukończone) zadania znikają z aplikacji ZADANIA.
	# Zamiast listy jest jeden stały cel ewakuacji.
	if _is_evacuation_day():
		for card in _note_cards(D3_EVAC_OBJECTIVE):
			_tasks_box.add_child(card)
		_snap_top(_tasks_list)
		return
	var manager := get_node_or_null("/root/TaskManager")
	if manager == null or not manager.has_method("get_tasks"):
		_tasks_box.add_child(_plain_label("BRAK ZADAŃ"))
		_snap_top(_tasks_list)
		return
	var tasks: Array = manager.call("get_tasks")
	var seen: Dictionary = {}
	var unique: Array = []
	for task in tasks:
		var tid := str(task.get("id", "")).strip_edges()
		if tid != "" and seen.has(tid):
			continue
		if tid != "":
			seen[tid] = true
		unique.append(task)
	if unique.is_empty():
		_tasks_box.add_child(_plain_label("BRAK ZADAŃ\nPogdaj z sąsiadem.\n[J otwiera dziennik]"))
		_snap_top(_tasks_list)
		return
	for task in unique:
		for card in _task_cards(task):
			_tasks_box.add_child(card)
	# Nieudane i ukończone na dole (ukończone z wypełnionym X, nie znikają).
	# Deduplikacja po id też tutaj, na wypadek niespójnego stanu.
	if manager.has_method("get_failed_tasks"):
		var failed: Array = manager.call("get_failed_tasks")
		var seen_failed: Dictionary = {}
		for task in failed:
			var tid := str(task.get("id", "")).strip_edges()
			if tid != "" and seen_failed.has(tid):
				continue
			if tid != "":
				seen_failed[tid] = true
			for card in _task_cards(task, "failed"):
				_tasks_box.add_child(card)
	if manager.has_method("get_completed_tasks"):
		var done: Array = manager.call("get_completed_tasks")
		var seen_done: Dictionary = {}
		for task in done:
			var tid := str(task.get("id", "")).strip_edges()
			if tid != "" and seen_done.has(tid):
				continue
			if tid != "":
				seen_done[tid] = true
			for card in _task_cards(task, "completed"):
				_tasks_box.add_child(card)
	_snap_top(_tasks_list)


func _tasks_header() -> Control:
	return _art_card(TASK_SMALL, "Zadania", 20, 16.0, 8.0, 16.0, 8.0, true)


## Dzień 3 = dzień ewakuacji. Od tego dnia telefon pokazuje tylko jeden cel.
func _is_evacuation_day() -> bool:
	var cm := get_node_or_null("/root/CampaignManager")
	return cm != null and int(cm.get("day")) >= 3


func _task_cards(task: Dictionary, state: String = "active") -> Array[Control]:
	var desc := str(task.get("description", "?"))
	var lines: Array[String] = []
	var is_ready := bool(task.get("ready", false))
	var is_done := state == "completed"
	var is_failed := state == "failed"
	# Stan pokazuje wbudowany kwadrat karty (i przygaszenie całości),
	# więc opis nie potrzebuje nawiasów — ukończone/gotowe dostaje "X ".
	var mark := "X " if (is_ready or is_done or is_failed) else ""
	lines.append(("%s%s" % [mark, desc]).strip_edges())
	for o in task.get("objectives", []):
		var done := bool(o.get("done", false)) or is_done
		var om := "[X]" if done else "[ ]"
		lines.append("%s %s %d/%d" % [om, str(o.get("text", "")), int(o.get("current", 0)), int(o.get("amount", 1))])
	if is_failed:
		lines.append("(nieudane)")
	var out: Array[Control] = []
	# JEDNA karta na zadanie: opis + wszystkie cele razem. Dzielenie na
	# mniejsze karty robiło „duplikaty" — każda karta ma w grafice własny
	# kwadrat-checkox, więc pocięte zadanie wyglądało jak kilka zadań.
	# Wysokość karty rośnie z szacunkiem zawiniętych linii, żeby nic się
	# nie ucinało (clip_text = false w _art_card i tak pokazuje całość).
	var text := "\n".join(lines)
	var visual := 0
	for line in lines:
		visual += maxi(1, int(ceil(float(line.length()) / 24.0)))
	var use_big := text.length() > 35 or lines.size() >= 2
	var extra := 20.0 * maxi(0, visual - 2)
	var card := _art_card(TASK_BIG if use_big else TASK_MEDIUM, text, 12, 30.0, 8.0, 10.0, 10.0, false, false, false, extra)
	if is_ready or is_done or is_failed:
		card.modulate = Color(0.72, 0.72, 0.72, 1)
	out.append(card)
	return out


func _note_cards(text: String) -> Array[Control]:
	var out: Array[Control] = []
	if text.length() <= 75:
		out.append(_art_card(TASK_MEDIUM, text, 11, 14.0, 10.0, 12.0, 12.0))
	else:
		for chunk in _chunk_text(text, 140):
			out.append(_art_card(TASK_BIG, chunk, 11, 14.0, 10.0, 12.0, 12.0))
	return out


func _plain_label(text: String) -> Label:
	return _ink_label(text, 13)


func _ink_label(text: String, px: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", _scaled(px))
	label.add_theme_color_override("font_color", INK)
	label.text = text
	return label


# ------------------------------------------------------------------ reszta

## Lista ekwipunku z InventoryManager (nazwy z items.json).
func _inventory_text() -> String:
	var lines: Array[String] = ["EKWIPUNEK", ""]
	var manager := get_node_or_null("/root/InventoryManager")
	var items: Array = []
	if manager != null and manager.has_method("get_item_list"):
		items = manager.call("get_item_list")
	if items.is_empty():
		lines.append("Pusto.")
		lines.append("Zajrzyj do sklepu na ekspedycji.")
	else:
		for it in items:
			var entry: Dictionary = it
			lines.append("• %s x%d" % [str(entry.get("name", entry.get("id", "?"))), int(entry.get("count", 1))])
	lines.append("")
	lines.append("[Q] latarka")
	return "\n".join(lines)


func _flash_notify() -> void:
	_notify_token += 1
	var token := _notify_token
	_notify.visible = current_app() == "sms" or not visible
	if not _notify.visible:
		return
	if not is_inside_tree():
		return
	await get_tree().create_timer(NOTIFY_SECONDS).timeout
	if token == _notify_token and is_instance_valid(_notify):
		_notify.visible = false


func _load_default_thread() -> void:
	var data := _read_intro_data()
	var raw: Variant = data.get("messages", [])
	if typeof(raw) != TYPE_ARRAY:
		return
	set_thread(raw)


func _read_intro_data() -> Dictionary:
	if not FileAccess.file_exists(INTRO_DATA_PATH):
		return {}
	var file := FileAccess.open(INTRO_DATA_PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _apply_text_settings() -> void:
	var sm := get_node_or_null("/root/SettingsManager")
	_font_scale = 1.0
	if sm != null:
		_font_scale = clampf(float(sm.get("text_scale")), 1.0, 1.5)
	# Minimalne fonty telefonu: tekst na białych kartach min. 12-13 px.
	_app_body.add_theme_font_size_override("normal_font_size", maxi(13, int(12 * _font_scale)))
	_clock.add_theme_font_size_override("font_size", maxi(12, int(10 * _font_scale)))
	_battery.add_theme_font_size_override("font_size", maxi(12, int(10 * _font_scale)))
	_clock_big.add_theme_font_size_override("font_size", maxi(30, int(34 * _font_scale)))
	_hint.add_theme_font_size_override("font_size", maxi(11, int(9 * _font_scale)))


func _scaled(px: int) -> int:
	return maxi(px, int(px * _font_scale))


func _connect_inventory_signals() -> void:
	var manager := get_node_or_null("/root/InventoryManager")
	if manager != null and manager.has_signal("inventory_changed"):
		if not manager.inventory_changed.is_connected(_on_inventory_changed):
			manager.inventory_changed.connect(_on_inventory_changed)


func _on_inventory_changed(_item_id: String, _count: int) -> void:
	if visible and current_app() == "inventory":
		_refresh()


func _connect_task_signals() -> void:
	var manager := get_node_or_null("/root/TaskManager")
	if manager != null and manager.has_method("tasks_changed"):
		if not manager.tasks_changed.is_connected(_on_tasks_changed):
			manager.tasks_changed.connect(_on_tasks_changed)


func _on_tasks_changed() -> void:
	if visible and current_app() == "tasks":
		_refresh()


func _update_clock() -> void:
	var text := _format_game_time()
	_clock.text = text
	_clock_big.text = text
	_clock.modulate = Color.WHITE
	_clock_big.modulate = Color.WHITE


## Czas w grze: pobudka o 07:30 + czas zużyty na zadania (CampaignManager).
## Minuty są losowane losowo, ale stabilnie dla aktualnego "slotu" czasu,
## żeby zegar nie skakał co kilka sekund przy odświeżeniu.
func _format_game_time() -> String:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null or not cm.has_method("day_elapsed"):
		var now := Time.get_time_dict_from_system()
		return "%02d:%02d" % [now.get("hour", 0), now.get("minute", 0)]
	var start_minutes := 7 * 60 + 30
	var elapsed: float = float(cm.call("day_elapsed"))
	var day_num := int(cm.get("day"))
	# Slot zmienia się co ~15 min czasu gry; seed zależy od dnia i slotu.
	var slot := int(floor(elapsed * 4.0)) + day_num * 1000
	var rng := RandomNumberGenerator.new()
	rng.seed = slot
	var minute_jitter := rng.randi_range(0, 14)
	var total := start_minutes + int(floor(elapsed * 60.0)) + minute_jitter
	total = clampi(total, start_minutes, 23 * 60 + 45)
	@warning_ignore("integer_division")
	var hour := total / 60
	var minute := total % 60
	return "%02d:%02d" % [hour, minute]


func _update_battery() -> void:
	# OS.get_power_percent_left() nie istnieje w części buildów Linuksa
	# (m.in. pakiet Arch) — wtedy pokazujemy sztywną wartość.
	var percent: int = 87
	if OS.has_method("get_power_percent_left"):
		percent = int(OS.call("get_power_percent_left"))
		if percent < 0:
			percent = 87
	_battery.text = "%d%%" % percent


func _on_settings_changed(_key: String) -> void:
	_refresh()


func _reduce_motion() -> bool:
	return false

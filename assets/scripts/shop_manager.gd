extends Node
## ShopManager — logika "1 sklep / dzień" dla mapy DWOR.
##
## Węzeł-zwykły (NIE autoload): dodaj jako dziecko sceny dwor.tscn
## o nazwie "ShopManager". Stan trzymany tylko w pamięci (jak TaskManager
## w założeniach — brak zapisu do pliku).
##
## STUB DNIA: dni NIE są zaimplementowane. `current_day` istnieje tylko jako
## kotwica pod przyszły DayManager i na razie zawsze wynosi -1.
## NIE implementuj tu postępu czasu — patrz TODO poniżej.

signal shop_entered(shop_id: String)
signal shop_blocked(shop_id: String, reason: String)

## Katalog sklepów: display_name do UI + icon (podgląd) + docelowa scena wnętrza.
## Sceny wnętrz jeszcze NIE istnieją — enter_shop() wykrywa to przez
## ResourceLoader.exists() i pokazuje "Sklep w budowie" zamiast crashować.
const SHOPS: Dictionary = {
	"sklep": {
		"display_name": "Sklep",
		"icon": "res://assets/mapa/sklep.png",
		"scene": "res://assets/scenes/levels/sklep_sklep.tscn",
	},
	"apteka": {
		"display_name": "Apteka",
		"icon": "res://assets/mapa/apteka.png",
		"scene": "res://assets/scenes/levels/sklep_apteka.tscn",
	},
	"stonka": {
		"display_name": "Stonka",
		"icon": "res://assets/mapa/stonka.png",
		"scene": "res://assets/scenes/levels/sklep_stonka.tscn",
	},
	"galeria": {
		"display_name": "Galeria",
		"icon": "res://assets/mapa/galeria.png",
		"scene": "res://assets/scenes/levels/sklep_galeria.tscn",
	},
}

## Id sklepu odwiedzonego w dniu `visited_day` ("" = żaden).
## Pamięć-ulotna, reset przy restarcie gry — jak TaskManager w założeniach.
## STATIC: ShopManager jest sceną-lokalną (odnawianą przy każdej zmianie sceny),
## więc stan dzienny trzymamy w zmiennych statycznych, żeby limit "1 sklep / dzień"
## przetrwał wyjście i powrót na mapę.
## Dzień bierze z CampaignManager.day (autoload, 1..3): zmiana dnia automatycznie
## odblokowuje sklepy. Bez CampaignManagera działa jak blokada na sesję.
static var visited_shop_today: String = ""
static var visited_day: int = -1

# TODO(DayManager): ten skrypt czyta dzień z CampaignManager (EndDay w dialogach
# kończy dzień). current_day tylko odzwierciedla CampaignManager.day.
var current_day: int = -1  # STUB: dni liczy CampaignManager, nie ten skrypt.


func can_enter(shop_id: String) -> bool:
	if not SHOPS.has(shop_id):
		return false
	_sync_day()
	if visited_shop_today != "" and visited_shop_today != shop_id:
		return false
	return true


## Zwraca powód blokady ("" = można wejść). Kody: "unknown_shop", "one_shop_per_day".
func get_block_reason(shop_id: String) -> String:
	if not SHOPS.has(shop_id):
		return "unknown_shop"
	_sync_day()
	if visited_shop_today != "" and visited_shop_today != shop_id:
		return "one_shop_per_day"
	return ""


## Próba wejścia do sklepu. Zwraca true gdy wpuszczono (i wtedy emituje
## shop_entered + próbuje fade do sceny wnętrza), false gdy zablokowano
## (emituje shop_blocked + prompt przez DialogManager).
func enter_shop(shop_id: String) -> bool:
	if not SHOPS.has(shop_id):
		shop_blocked.emit(shop_id, "unknown_shop")
		_prompt("Nieznany sklep: %s." % shop_id)
		_play_blocked()
		return false
	if not can_enter(shop_id):
		shop_blocked.emit(shop_id, "one_shop_per_day")
		var prev_name: String = str(SHOPS.get(visited_shop_today, {}).get("display_name", visited_shop_today))
		_prompt("Dziś byłeś już w sklepie: %s. Wróć jutro." % prev_name)
		_play_blocked()
		return false
	visited_shop_today = shop_id
	visited_day = current_day
	shop_entered.emit(shop_id)
	_play_click()
	var scene_path: String = str(SHOPS[shop_id].get("scene", "res://assets/scenes/levels/sklep_%s.tscn" % shop_id))
	if ResourceLoader.exists(scene_path):
		var fade: Node = get_tree().get_first_node_in_group("fade_overlay")
		if fade != null and fade.has_method("fade_to_scene"):
			fade.call("fade_to_scene", scene_path)
		else:
			get_tree().change_scene_to_file(scene_path)
	else:
		_prompt("Sklep w budowie: %s — otwarcie wkrótce." % SHOPS[shop_id].get("display_name", shop_id))
	return true


## STUB pod przyszły DayManager: czyści limit dzienny.
func reset_day_stub() -> void:
	visited_shop_today = ""
	visited_day = -1


## Dzień wg CampaignManager.day (autoload). -1, gdy niedostępny.
func _campaign_day() -> int:
	var cm := get_node_or_null("/root/CampaignManager")
	if cm == null:
		return -1
	var day_value: Variant = cm.get("day")
	if typeof(day_value) == TYPE_INT:
		return int(day_value)
	return -1


## Odświeża current_day i czyści wczorajszą wizytę po zmianie dnia.
func _sync_day() -> void:
	var today := _campaign_day()
	current_day = today
	if visited_shop_today != "" and today != -1 and visited_day != -1 and visited_day != today:
		visited_shop_today = ""
		visited_day = -1


func _prompt(text: String) -> void:
	var dm: Node = get_node_or_null("/root/DialogManager")
	if dm != null and dm.has_method("set_prompt"):
		dm.call("set_prompt", text)


func _play_click() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_ui_click"):
		am.call("play_ui_click")


func _play_blocked() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method("play_blocked"):
		am.call("play_blocked")

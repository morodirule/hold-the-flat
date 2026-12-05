extends RefCounted
## Nośnik celu spawnu między zmianami scen (bez autoloadu).
##
## Scena, z której wychodzisz, ustawia `next_spawn` (np. "mieszkanie"),
## a scena docelowa ma węzeł `SpawnPoints` z Marker3D o tej samej nazwie.
## `player.gd` w `_ready()` przenosi gracza na ten marker (raz, potem czyści).
##
## Użycie w skryptach przejść:
##   SpawnManager.set_spawn("piwnica")
## `set_spawn`/`take_spawn` celowo są statyczne, więc każdy `preload()` tego
## pliku dzieli tę samą wartość w obrębie procesu gry.

static var next_spawn: String = ""


static func set_spawn(spawn_id: String) -> void:
	next_spawn = spawn_id.strip_edges()


static func take_spawn() -> String:
	var spawn_id := next_spawn
	next_spawn = ""
	return spawn_id

class_name CreditsData
extends RefCounted
## Źródło prawdy dla napisów końcowych / ekranu „Napisy".
## Edytuj SECTIONS, żeby uzupełnić prawdziwe nazwiska i role.
## Format: Array of Dictionaries { "title": String, "lines": PackedStringArray }.

const TITLE := "AUTORZY"

## Główny włącznik napisów: false chowa przycisk NAPISY w menu
## i na ekranie końca (bez grzebania w ustawieniach).
const ENABLED := true

const SECTIONS: Array = [
	{
		"title": "ZESPÓŁ",
		"lines": [
			"Projekt i scenariusz — Wiktoria Ficner",
			"Programowanie — Szymon Kopacz, Maksymilian Mozgawa",
			"Grafika / UI — Maryia Dziadkouskaya",
			"Dźwięk — Maryia Dziadkouskaya",
			"Modele 3D i tekstury - Michał Kupiec"
		],
	},
	{
		"title": "ASSETY",
		"lines": [
			"muzyka końcowa - pixabay.com/music/pulses-final-life-sad-ambient-guitar-background-track-174434/",
			"dzwięk helikoptera - pixabay.com/sound-effects/film-special-effects-helicopter-ambience-353004/"
		],
	}
]

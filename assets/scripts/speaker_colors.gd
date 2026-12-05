class_name SpeakerColors
extends RefCounted
## Jeden spójny kolor na mówcę w oknach dialogowych (ciemne na jasnym tle).
## Używane przez DialogUI do barwienia etykiety mówcy, żeby gracz od razu
## widział, kto mówi, bez czytania podpisu.

const DIALOG_COLORS := {
	"Adam": Color(0.10, 0.28, 0.62),
	"Adam (SMS)": Color(0.00, 0.42, 0.47),
	"Adam (myśli)": Color(0.32, 0.37, 0.48),
	"Antonina": Color(0.48, 0.14, 0.38),
	"Farmaceuta": Color(0.06, 0.42, 0.30),
	"Jakiś staruch xDDDD": Color(0.40, 0.27, 0.08),
	"Julia": Color(0.42, 0.16, 0.58),
	"Karolina": Color(0.64, 0.10, 0.28),
	"Kasjusz": Color(0.08, 0.40, 0.16),
	"Kobieta": Color(0.60, 0.22, 0.32),
	"Mateusz": Color(0.62, 0.32, 0.04),
	"Mateusz (SMS)": Color(0.25, 0.42, 0.16),
	"Mężczyzna": Color(0.14, 0.20, 0.52),
	"REGULAMIN": Color(0.30, 0.06, 0.06),
	"Sprzedawca": Color(0.28, 0.38, 0.10),
	"Sąsiad": Color(0.58, 0.20, 0.06),
}

const FALLBACK_SATURATION := 0.68
const FALLBACK_VALUE := 0.44


## Zwraca kolor mówcy do jasnego okna dialogowego.
## Nieznany mówca dostaje stabilny kolor z hasha nazwy (ciemny, czytelny).
static func for_dialog(speaker: String) -> Color:
	var key := speaker.strip_edges()
	if DIALOG_COLORS.has(key):
		return DIALOG_COLORS[key]
	if key == "":
		return Color(0.12, 0.10, 0.07)
	var hue := float(absi(key.hash()) % 360) / 360.0
	return Color.from_hsv(hue, FALLBACK_SATURATION, FALLBACK_VALUE)

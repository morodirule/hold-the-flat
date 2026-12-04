# Edytor Dialogów (dodatek do Godota)

Graficzny edytor dialogów dla osób nietechnicznych. Tworzy pliki JSON,
które czyta `DialogManager` w grze.

## Otwieranie

1. Godot → **Projekt → Ustawienia projektu → Wtyczki** — upewnij się, że
   „Edytor Dialogów" jest włączony.
2. W prawym panelu (dock) kliknij **„Otwórz edytor dialogów"**.
3. Edytor otworzy się w osobnym, dużym oknie.

## Podstawy

- **START** — zielony węzeł; przeciągnij od jego kropki do linii, od której
  zaczyna się rozmowa.
- **Dodaj linię** (przycisk) albo **prawy przycisk na grafie** → nowa linia.
- **Dalej** (żółta kropka po prawej stronie wiersza „Mówca") — prowadzi do
  następnej linii.
- **Wybór gracza** — każdy wybór ma własną zieloną kropkę; połącz go z linią,
  która ma się pokazać po wybraniu.
- **Koniec dialogu** — zaznacz na ostatniej linii.
- **Sygnał** — opcjonalna nazwa; gra dostanie `signal_requested(nazwa, ...)`
  i może zareagować (otworzyć drzwi, uruchomić quest itd.).
- **Testuj ▶** — podgląd z efektem maszyny do pisania i klikalnymi wyborami.
- **Zapisz** — plik trafia do `res://assets/dialogs/`.

## Użycie w grze

Na scenie dodaj `DialogTrigger` (albo instancję `assets/scenes/dialog_trigger.tscn`)
i ustaw `dialog_json_path` na zapisany plik.

Reakcja na sygnał z dialogu:

```gdscript
func _ready() -> void:
    DialogManager.signal_requested.connect(_on_dialog_signal)

func _on_dialog_signal(signal_name: String, dialog_id: String, line_id: String) -> void:
    if signal_name == "otworz_drzwi":
        drzwi.toggle_door()
```

## Format pliku

```json
{
  "id": "sasiad",
  "start": "start",
  "lines": {
    "start": {
      "speaker": "Sąsiad",
      "text": "Nie powinieneś tu być po zmroku.",
      "next": "pytanie"
    },
    "pytanie": {
      "speaker": "Sąsiad",
      "text": "Czego szukasz?",
      "choices": [
        { "text": "Mieszkania 13.", "next": "m13", "emit": "wybrano_m13" }
      ]
    },
    "m13": { "speaker": "Sąsiad", "text": "Nie pukaj.", "end": true }
  },
  "_editor": { "positions": { "start": [340, 40] } }
}
```

Sekcja `_editor` przechowuje pozycje węzłów i jest ignorowana przez grę.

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
- **Dodaj IF** — węzeł warunku: pole **Jeżeli** + dwa wyjścia
  **Prawda ✓** i **Fałsz ✗**. Węzeł IF nic nie wyświetla w grze — tylko
  wybiera gałąź. W podglądzie wybierasz gałąź ręcznie.
- **Zapisz** — plik trafia do `res://assets/dialogs/`.

## Warunki (IF)

Pole warunku obsługuje:

| Zapis | Znaczenie |
| --- | --- |
| *(puste)* | zawsze Prawda |
| `ma_klucze` | flaga prawdziwa |
| `!ma_klucze` | flaga fałszywa |
| `liczba >= 3` | porównanie liczb (`>`, `>=`, `<`, `<=`, `==`, `!=`) |
| `imie == Ala` | porównanie tekstu |

Flagi ustawia gra:

```gdscript
DialogManager.flags["ma_klucze"] = true
DialogManager.flags["liczba_prob"] = 3
```

Dla własnej logiki można podmienić checker:

```gdscript
DialogManager.condition_checker = func(expr: String) -> bool:
    return Inventory.has(expr)
```

## Użycie w grze

Na scenie dodaj `DialogTrigger` (albo instancję `assets/scenes/prefabs/dialog_trigger.tscn`)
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
    "m13": { "speaker": "Sąsiad", "text": "Nie pukaj.", "end": true },
    "sprawdz": { "type": "if", "condition": "ma_klucze", "next_true": "m13", "next_false": "start" }
  },
  "_editor": { "positions": { "start": [340, 40] } }
}
```

Sekcja `_editor` przechowuje pozycje węzłów i jest ignorowana przez grę.

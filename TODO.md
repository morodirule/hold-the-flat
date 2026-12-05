# TODO — game.md implementation tracker

Source of truth for story: `game.md`.
Conventions: `AGENTS.md` (dialog id == filename stem, `GiveQuest`/`CompleteTask`/`GiveItem`/`TakeItem`, `dialogi.tscn` + `fadein.tscn` required, mouse discipline).

Verify after each quest/dialog change:

```bash
godot --headless -s res://addons/dialog_editor/_selftest.gd
godot --headless --quit
```

## Day 1 — intro (done)

- [x] Wake-up RCB alert + Adam monologue dialog (`assets/dialogs/`)
- [x] Mateusz SMS chain (phone `sms` app)
- [ ] `mieszkanie.tscn`: fridge interactable (`Sprawdź zapasy` → empty)
- [ ] `mieszkanie.tscn`: regulamin desk (write `REGULAMIN`, 7 rules from `game.md:226-234`)
- [ ] `mieszkanie.tscn`: pre-exit thought (`sprawdź piwnicę`)
- [ ] Reception regulamin board (hang + `task completed`)

## Day 1 — piwnica (missing)

- [ ] `piwnica.tscn`: add `Player`, `dialogi.tscn`, `fadein.tscn`, `PauseMenu`
- [ ] Interactables: agregat/paliwo (missing), maska, łom, krótkofalówka, bojler
- [ ] Quests: `przeszukaj piwnicę` → `zdobądź paliwo`

## Day 1 — census (partial)

- [ ] `klatka_schodowa.tscn`: add doors for Julia 115, Karolina+Marek 118, Mateusz 113, Kasjusz 116
- [ ] `klatka_schodowa.tscn`: add reception + regulamin board
- [ ] Wire `GiveQuest`/`CompleteTask` for `DialogJulia115.json`
- [ ] Wire `GiveQuest`/`CompleteTask` for Karolina/Marek 118 (also fix id typo `DalogKarolinaMarek118.json`)
- [ ] Wire Mateusz 113 dialog (currently nothing needed → census entry)
- [ ] Wire Kasjusz 116 knock (no answer) + reception confrontation (`Kasjusz_konfrontacja_na_recepcji.json`)
- [ ] Expand `assets/tasks/tasks.json`: add tasks for lodówka, regulamin, spis, piwnica/paliwo, Julia, Karolina/Marek, Mateusz, Kasjusz, ekspedycja, dostawa, koniec dnia (with `objectives`/`day`/`stars_max`/`requires`/`unlocks`)

## Day 1 — expedition + evening (partial)

- [X] One-shop limit already enforced by `ShopManager`; add expedition timer per `game.md`
- [ ] Door-to-door delivery loop (knock + `TakeItem` on handover)
- [ ] Evening: check list, eat, sleep → `EndDay` emit

## Day 2 (missing, `game.md` truncated at intercom)

- [ ] 7:30 wake + evacuation-tomorrow RCB alert
- [ ] Reception intercom stranger choice dialog (let in vs refuse)
- [ ] Infection path: let in → infection → death → game-over → `SaveManager.load_game()`
- [ ] Design gap: everything after the choice (Day 2 tasks, Day 3, evacuation, Kasjusz payoff, endings, star rating) — needs spec

## Housekeeping (blocks quests)

- [x] Fix dialog `id` == filename stem: `stara_baba_antonina_114.json`, `Kasjusz_konfrontacja_na_recepcji.json`, `DialogKarolinaMarek118.json` (renamed `Dalog…` → `Dialog…`, `Dialod116Kasjusz` → `Dialog116Kasjusz`, `intro_morning` id lowercased; `_before/_active/_completed` stage files intentionally share base id per `dialog_trigger.gd`)
- [x] Unify item ids: shops give `jedzenie/leki/baterie`, quests want `food/heart_meds/hearing_batteries` (plus `insulin/sugar_food/toilet_paper/pads/water/fuel/mask/crowbar/radio` unplaced) — see `assets/items/items.json` vs `assets/scripts/shop_interior.gd` → canonical EN ids (`food`, `heart_meds`, `hearing_batteries`), removed `jedzenie/leki/baterie` dupes from catalog, shops + 5 dialogs now use EN ids; all 13 catalog items placed (crowbar via `stonka_dialog`)
- [ ] Remove/rename `sklep_galeria.tscn` untracked extra or add to `ShopManager.SHOPS` + story

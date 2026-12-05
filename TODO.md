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
- [x] `mieszkanie.tscn`: fridge (`FridgeEmpty.json` → `d1_zapasy` + `d1_uzupelnij`), paper hold-E (`PaperRegulamin.json`, 7 rules), pre-exit (`PreExitThought.json`), bed (`EveningSleep.json`, requires `d1_dostawa`, sets `day1_complete`)
- [x] Reception regulamin board (`ReceptionBoard.json`, `d1_regulamin`)

## Day 1 — piwnica (done)

- [x] `piwnica.tscn`: add `Player`, `dialogi.tscn`, `fadein.tscn`, `PauseMenu` (mesh moved under new `Geometry`, empty `Interactables` + `UI` per level convention; spawn at origin+1y)
- [x] Interactables: agregat (`PiwnicaGenerator.json`), maska, łom (basement, per game.md), krótkofalówka, bojler, wyjście na klatkę
- [x] Quests: `d1_piwnica` → `d1_paliwo` (fuel in Galeria, generator check)

## Day 1 — census (done)

- [x] `klatka_schodowa.tscn`: doors Julia 115, Karolina+Marek 118, Mateusz 113 (`Mateusz113.json`), Kasjusz 116 (knock, no count) + reception confrontation
- [x] `klatka_schodowa.tscn`: reception board + report (`ReceptionReport.json`) + basement/dwor/home routing (`Interactable.target_scene`)
- [x] `DialogJulia115.json` + `_active/_completed` (GiveQuest, Take food/water/pads, Complete `d1_julia` + `d1_dostawa:julia`)
- [x] Karolina/Marek 118 + `_active/_completed` (GiveQuest, Take water/paper/sugar, Complete `d1_karolina` + `d1_dostawa:karolina`)
- [x] Mateusz 113 (GiveQuest, spis +1, Complete `d1_mateusz`)
- [x] Kasjusz 116 knock (flavor, `kasjusz_door_knocked`) + confrontation (GiveQuest, spis +1 → `d1_kasjusz`)
- [x] `assets/tasks/tasks.json`: full Day 1 chain (`d1_zapasy→d1_uzupelnij`, `d1_regulamin`, `d1_piwnica→d1_paliwo`, `d1_spis→d1_ekspedycja→d1_dostawa→d1_wieczor`, residents) with `day/objectives/stars_max/requires/unlocks`

## Day 1 — expedition + evening (done, no timer per decision)

- [x] One-shop limit enforced by `ShopManager`; no timer (decision: 1 shop/day is the only limit)
- [x] `dwor_map.gd`: expedition intro once (`ExpeditionIntro.json`), `d1_ekspedycja` grant/report/complete, supply auto-complete
- [x] `shop_interior.gd`: stock aligned to game.md (Stonka needs crowbar from basement; crowbar removed from `stonka_dialog`), supply auto-complete on pickup
- [x] Door-to-door delivery loop (TakeItem + CompleteTask in `_active` dialogs + `CompleteTask:d1_dostawa` attempts)
- [x] Evening: bed → `EveningSleep.json` → `day1_complete`, stay in apartment with banner (decision: no scene change, no EndDay yet)

## Day 2 (missing, `game.md` truncated at intercom)

- [ ] 7:30 wake + evacuation-tomorrow RCB alert
- [ ] Reception intercom stranger choice dialog (let in vs refuse)
- [ ] Infection path: let in → infection → death → game-over → `SaveManager.load_game()`
- [ ] Design gap: everything after the choice (Day 2 tasks, Day 3, evacuation, Kasjusz payoff, endings, star rating) — needs spec

## Housekeeping (blocks quests)

- [x] Fix dialog `id` == filename stem: `stara_baba_antonina_114.json`, `Kasjusz_konfrontacja_na_recepcji.json`, `DialogKarolinaMarek118.json` (renamed `Dalog…` → `Dialog…`, `Dialod116Kasjusz` → `Dialog116Kasjusz`, `intro_morning` id lowercased; `_before/_active/_completed` stage files intentionally share base id per `dialog_trigger.gd`)
- [x] Unify item ids: shops give `jedzenie/leki/baterie`, quests want `food/heart_meds/hearing_batteries` (plus `insulin/sugar_food/toilet_paper/pads/water/fuel/mask/crowbar/radio` unplaced) — see `assets/items/items.json` vs `assets/scripts/shop_interior.gd` → canonical EN ids (`food`, `heart_meds`, `hearing_batteries`), removed `jedzenie/leki/baterie` dupes from catalog, shops + 5 dialogs now use EN ids; all 13 catalog items placed (crowbar in piwnica, not `stonka_dialog`)
- [x] `sklep_galeria.tscn` extra kept and wired: `ShopManager.SHOPS` + `shop_interior.SHOP_DATA` + `dwor_map.gd` + `dwor.tscn` (GaleriaBtn/GaleriaLabel)
- [x] Interactable system: `assets/scripts/interactable.gd` + `prefabs/interactable.tscn` (tap/hold E, prompt, dialog, grant/complete/objective, flags, items, requires_task/flag comma-separated, `target_scene` via fade); Day 1 uses it for fridge/paper/bed, piwnica, reception, scene routing
- [x] New Day 1 dialogs: `FridgeEmpty`, `PaperRegulamin`, `PreExitThought`, `ReceptionBoard`, `ReceptionReport`, `PiwnicaGenerator`, `Mateusz113`, `ExpeditionIntro`, `EveningSleep`, `DialogJulia115_active/_completed`, `DialogKarolinaMarek118_active/_completed`

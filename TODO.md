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
- [x] `mieszkanie.tscn`: fridge (`FridgeEmpty.json` → `d1_zapasy` + `d1_uzupelnij`), paper hold-E (`PaperRegulamin.json`, 7 rules), pre-exit thought merged into the door (`DoorToStairs.json`: `!preexit_done` → thought once, then exit choice), bed (`EveningSleep.json`, requires `d1_dostawa`, sets `day1_complete`)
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
- [x] Kasjusz model (`assets/scenes/prefabs/kasjusz_npc.tscn` + `assets/scripts/kasjusz_npc.gd`): recepcja, zaloopowane animacje z glTF (`idle` w pętli, `chodzenie`/`idle_001`/`początek chodzenia` przez `play_animation`) + kapsuła kolizji na Body; Dzień 1 pojawia się po regulaminie + 113/114/115/118 + pukaniu 116 + piwnicy, po rozmowie wraca do mieszkania (`kasjusz_day1_talked` chowa NPC), Dzień 2 od razu, Dzień 3 ukryty
- [x] Kasjusz woda po ekspedycji: `d1_kasjusz` (wymagana, nie opcjonalna) dostarcza się pod drzwi 116 po `d1_ekspedycja` — nowa gałąź w `Dialog116Kasjusz.json` (za wcześnie / brak wody / oddanie + `d1_dostawa:kasjusz_extra`)
- [x] `assets/tasks/tasks.json`: full Day 1 chain (`d1_zapasy→d1_uzupelnij`, `d1_regulamin`, `d1_piwnica→d1_paliwo`, `d1_spis→d1_ekspedycja→d1_dostawa→d1_wieczor`, residents) with `day/objectives/stars_max/requires/unlocks`

## Day 1 — expedition + evening (done, no timer per decision)

- [x] One-shop limit enforced by `ShopManager`; no timer (decision: 1 shop/day is the only limit)
- [x] `dwor_map.gd`: expedition intro once (`ExpeditionIntro.json`), `d1_ekspedycja` grant/report/complete, supply auto-complete
- [x] `shop_interior.gd`: stock aligned to game.md (Stonka needs crowbar from basement; crowbar removed from `stonka_dialog`), supply auto-complete on pickup
- [x] Door-to-door delivery loop (TakeItem + CompleteTask in `_active` dialogs + `CompleteTask:d1_dostawa` attempts)
- [x] Evening: bed → `EveningSleep.json` → `day1_complete`, stay in apartment with banner (decision: no scene change, no EndDay yet)

## Day 2 (spec complete in `game.md`, audit B1–B13)

- [ ] 7:30 wake + evacuation-tomorrow RCB alert (`SetFlag`, `RCBAlert`)
- [ ] Reception intercom stranger choice dialog (let in vs refuse)
- [ ] Infection path: let in → infection → death → game-over → `SaveManager.load_game()`
- [x] Kasjusz confrontation: poisoned water, 2 dialogue branches (calm vs confront) — `Kasjusz_konfrontacja_na_recepcji.json`, auto-start po podejściu, `ChangePanic`/`ChangeTrust`, flagi `kasjusz_water_*`
- [ ] `day1_shop` flag (apteka/sklep/stonka/galeria) set during Day 1 expedition — **source of truth for Day 2 needs** (audit B7)
- [ ] Karolina call: two cases (insulin vs baton) driven by the flag, not by inventory
- [ ] Antonina call: heart meds (if not delivered) else food (apteka route) — batteries only as optional 3★ objective
- [ ] Blackout: restore power first only if `fuel` owned → then one-shop run; otherwise straight to one shop
- [ ] Priority choices: implement only variants 1, 3, 4 (2/5/6 are unreachable — `game.md` „Weryfikacja logiki dnia 2”)
- [ ] Fuel choice warning UI: „Marek nie dotrwa do wieczora” before game over (audit B4)
- [ ] Night: no power = darkness + trust penalty, no game over
- [ ] `tasks.json`: Day 2 chain (`d2_pobudka → d2_telefon → d2_zasilanie → d2_wyprawa → d2_dostawa`) with `stars_max` + optional objectives
- [ ] `shop_interior.gd`: Galeria + `sugar_food` + `hearing_batteries` (audit B12)

## Day 3 — evacuation (spec complete in `game.md`, payoff open)

- [ ] Final supply run (decide: limit lifted or still 1 shop — audit B11)
- [ ] Distribute leftovers + restore power (if not done on Day 2)
- [ ] Julia call: Kasjusz left before the blackout (116)
- [ ] Mateusz SMS: evacuation plan (roof vs ground floor — audit B9)
- [x] Kasjusz 116 confrontation — `Dialog116Kasjusz.json` gałąź `campaign_day >= 3` (głos zza drzwi), opcjonalne `d3_kasjusz` (grant w `CampaignManager`, ukończenie po rozmowie)
- [x] `dach.tscn` — ENDING 1: dach z lądowiskiem, cutscena śmigłowca, plansza wyniku (gwiazdki + ocaleni + zaufanie), wejście z klatki po drabinie od Dnia 3 (`assets/scripts/roof_door.gd`); ENDING 2–4 do podpięcia w tym samym reżyserze
- [ ] Finalne ocenienie (gwiazdki + ocaleni) dla pozostałych zakończeń — audit B13

## Blockers before Day 2 implementation

- [ ] **B1** Day 1 is unwinnable: bed requires `d1_dostawa` = all 3 deliveries, impossible with one shop (Antonina needs food+meds; paper only in Sklep). Fix gate to `d1_ekspedycja` (or make deliveries optional/star-based).
- [ ] **B2** Antonina: food + heart meds never in one shop (apteka has no food).
- [ ] **B3** `toilet_paper` only in Sklep — keep it and treat as canon (required by Karolina).
- [ ] **B5** Timeline: Day 1 = 13.12, Day 2 = 14.12, Day 3 = 15.12; change premise „96 godzin” → „72 godziny”.
- [ ] **B8** Kasjusz flat: unify to 116.

## Housekeeping (blocks quests)
- [x] Fix dialog `id` == filename stem: `stara_baba_antonina_114.json`, `Kasjusz_konfrontacja_na_recepcji.json`, `DialogKarolinaMarek118.json` (renamed `Dalog…` → `Dialog…`, `Dialod116Kasjusz` → `Dialog116Kasjusz`, `intro_morning` id lowercased; `_before/_active/_completed` stage files intentionally share base id per `dialog_trigger.gd`)
- [x] Unify item ids: shops give `jedzenie/leki/baterie`, quests want `food/heart_meds/hearing_batteries` (plus `insulin/sugar_food/toilet_paper/pads/water/fuel/mask/crowbar/radio` unplaced) — see `assets/items/items.json` vs `assets/scripts/shop_interior.gd` → canonical EN ids (`food`, `heart_meds`, `hearing_batteries`), removed `jedzenie/leki/baterie` dupes from catalog, shops + 5 dialogs now use EN ids; all 13 catalog items placed (crowbar in piwnica, not `stonka_dialog`)
- [x] `sklep_galeria.tscn` extra kept and wired: `ShopManager.SHOPS` + `shop_interior.SHOP_DATA` + `dwor_map.gd` + `dwor.tscn` (GaleriaBtn/GaleriaLabel)
- [x] Interactable system: `assets/scripts/interactable.gd` + `prefabs/interactable.tscn` (tap/hold E, prompt, dialog, grant/complete/objective, flags, items, requires_task/flag comma-separated, `target_scene` via fade); Day 1 uses it for fridge/paper/bed, piwnica, reception, scene routing
- [x] New Day 1 dialogs: `FridgeEmpty`, `PaperRegulamin`, `ReceptionBoard`, `ReceptionReport`, `PiwnicaGenerator`, `Mateusz113`, `ExpeditionIntro`, `EveningSleep`, `DialogJulia115_active/_completed`, `DialogKarolinaMarek118_active/_completed` (pre-exit thought merged into `DoorToStairs`, old `PreExitThought.json` removed)

## Credits (started)
- [x] Scaffold: `assets/scripts/credits_data.gd` (treść do edycji) + `assets/scripts/credits_builder.gd` (overlay w stylu Settings) + przycisk NAPISY w `main_menu.gd` (ESC zamyka, focus na WRÓĆ)
- [ ] Uzupełnić prawdziwe nazwiska/role w `credits_data.gd` (obecnie TODO)
- [ ] Opcjonalnie: ten sam overlay w `pause_menu.gd`; dedykowana grafika przycisku jak `graj/ustawienia/wyjscie.png`; przewijane napisy końcowe po ewakuacji (Dzień 3)

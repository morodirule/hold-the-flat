# TODO — game.md implementation tracker

Source of truth for story: `game.md`.
Conventions: `AGENTS.md` (dialog id == filename stem, `GiveQuest`/`CompleteTask`/`GiveItem`/`TakeItem`, `dialogi.tscn` + `fadein.tscn` required, mouse discipline).

Verify after each quest/dialog change:

```bash
godot --headless -s res://addons/dialog_editor/_selftest.gd
godot --headless --quit
```

## Sklepy + telefon + czytelność zadań (2026-12-06)

- [x] Sklepy: klik półki bierze towar i od razu wraca do `dwor.tscn` (limit 1-sklep-dziennie bez zmian, Stonka bez łomu pusta); przycisk WZIĄĆ działa jak powrót (bierze podświetlony towar albo wychodzi bez brania), osobny WRÓĆ usunięty; Esc wychodzi bez brania (`shop_interior.gd`, komentarze w `item_pickup_2d.gd`; sceny `sklep_*.tscn` bez zmian — ustawiają tylko `shop_id`)
- [x] Hinty telefonu (F/G) w lewym dolnym rogu: nowy `Label` w `player_ui.gd` (widoczny tylko gdy telefon wyjęty i brak dialogu/intra, rozmiar z `text_scale`); `phone_screen.gd` bez zmian układu
- [x] Ekwipunek zamiast latarki w telefonie: karuzela `sms → inventory → tasks` (`phone_screen.gd` + `phone_screen.tscn`: `BtnFlash` → `BtnInv`, ikona `itemki/chleb.png`), lista z `InventoryManager` (nazwy z `items.json`, odświeżanie na `inventory_changed`); latarka (Q) działa zawsze niezależnie od telefonu (`player.gd`, zdjęty wymóg `phone_open`); intro (`open_app("sms")`) i wieczór działają bez zmian
- [x] Zadania: tytuły/opisy Day 1 + stubów Day 2 w formacie `Kto (mieszkanie): co [sklep]` zgodne z `SHOP_DATA` (sklep spożywczy / apteka / Stonka z łomem / galeria) i `game.md`
- [x] Kolizja recepcji: `ReceptionCollision` (StaticBody3D + BoxShape 2.4×1.4×1.0) na ladzie w `klatka_schodowa.tscn` — trigger `ReceptionDesk` (Area3D) działa dalej
- [x] Weryfikacja: `dialog_editor/_selftest.gd` → SELFTEST OK, `godot --headless --quit` bez błędów, `--check-only` edytowanych skryptów czyste, `tasks.json` parsuje się (36 zadań)

## Day 1 — intro (done)

- [x] Wake-up RCB alert + Adam monologue dialog (`assets/dialogs/`)
- [x] Mateusz SMS chain (phone `sms` app)
- [x] `mieszkanie.tscn`: fridge (`FridgeEmpty.json` → `d1_zapasy` + `d1_uzupelnij`), paper hold-E (`PaperRegulamin.json`, 7 rules), pre-exit thought merged into the door (`DoorToStairs.json`: `!preexit_done` → thought once, then exit choice), bed (`EveningSleep.json`, follows the individual delivery tasks, sets `day1_complete`)
- [x] Reception regulamin board (`ReceptionBoard.json`, `d1_regulamin`)

## Day 1 — piwnica (done)

- [x] `piwnica.tscn`: add `Player`, `dialogi.tscn`, `fadein.tscn`, `PauseMenu` (mesh moved under new `Geometry`, empty `Interactables` + `UI` per level convention; spawn at origin+1y)
- [x] Interactables: agregat (`PiwnicaGenerator.json`), maska, łom (basement, per game.md), krótkofalówka, bojler, wyjście na klatkę
- [x] Quests: `d1_piwnica` → `d1_paliwo` (fuel in Galeria, generator check)

## Day 1 — census (done)

- [x] `klatka_schodowa.tscn`: doors Julia 115, Karolina+Marek 118, Mateusz 113 (`Mateusz113.json`), Kasjusz 116 (knock, no count) + reception confrontation
- [x] `klatka_schodowa.tscn`: reception board + report (`ReceptionReport.json`) + basement/dwor/home routing (`Interactable.target_scene`)
- [x] `DialogJulia115.json` + `_active/_completed` (GiveQuest, Take food/water/pads, Complete `d1_julia` + `d1_dostawa_julia`)
- [x] Karolina/Marek 118 + `_active/_completed` (GiveQuest, Take water/paper/sugar, Complete `d1_karolina` + `d1_dostawa_karolina`)
- [x] Mateusz 113 (GiveQuest, spis +1, Complete `d1_mateusz`)
- [x] Kasjusz 116 knock (flavor, `kasjusz_door_knocked`) + confrontation (GiveQuest, spis +1 → `d1_kasjusz`)
- [x] Kasjusz model (`assets/scenes/prefabs/kasjusz_npc.tscn` + `assets/scripts/kasjusz_npc.gd`): recepcja, zaloopowane animacje z glTF (`idle_001` w pętli, fallback `idle`, `chodzenie` przez `play_animation`, rekurencyjne szukanie AnimationPlayer + wznawianie idle przy pokazaniu) + kapsuła kolizji na Body; Dzień 1: JEDEN warunek — regulamin wisi (d1_regulamin) + gracz wyszedł z piwnicy (flaga `left_basement` ze spawnu „piwnica"), po rozmowie idzie do 116 na piechotę (`kasjusz_day1_talked` + marsz, znika pod drzwiami), Dzień 2 od razu, po konfrontacji marsz do domu (`kasjusz_water_incident` + `kasjusz_back_home_116`), Dzień 3 ukryty
- [x] Kasjusz woda po ekspedycji: `d1_kasjusz` — osobne zadanie dostawy pod drzwi 116 po `d1_ekspedycja` (za wcześnie / brak wody / oddanie), bramka wodna `has_water` → `count_water >= 1`
- [x] `assets/tasks/tasks.json`: full Day 1 chain with individual delivery tasks for Antonina, Julia and Karolina/Marek, all required before `d1_wieczor`

## Day 1 — expedition + evening (done, no timer per decision)

- [x] One-shop limit enforced by `ShopManager`; no timer (decision: 1 shop/day is the only limit)
- [x] `dwor_map.gd`: pojedynczy wybór „Gotowy? Tak/Nie” w `DoorToDwor.json` na klatce (tekst z dawnego `ExpeditionIntro.json` scalony w gałąź „Tak”, plik usunięty), `d1_ekspedycja` grant/report/complete przy prawdziwym wejściu do sklepu, supply auto-complete
- [x] `shop_interior.gd`: stock aligned to game.md (Stonka needs crowbar from basement; crowbar removed from `stonka_dialog`), supply auto-complete on pickup
- [x] Door-to-door delivery loop (TakeItem + CompleteTask in `_active` dialogs; deliveries tracked as separate tasks)
- [x] Evening: bed → `EveningSleep.json` → `day1_complete`, stay in apartment with banner (decision: no scene change, no EndDay yet)

## Day 2 (spec complete in `game.md`, audit B1–B13)

- [x] 7:30 wake + evacuation-tomorrow RCB alert (`SetFlag`, `RCBAlert`) — `Day2Wakeup.json` + `CampaignManager._send_day2_rcb_alert()` (flaga `day2_rcb_sent`, SMS RCB 07:30, tekst z game.md) przy wejściu w Dzień 2
- [x] Removed the discarded Day 2 stranger/intercom story beat and its infection/game-over branches.
- [x] Kasjusz confrontation: oskarżenie o zatrutą wodę TYLKO po faktycznej dostawie (`task_completed_d1_kasjusz` / `has_water`), inaczej ogólna niechęć bez oskarżenia; 2 gałęzie (calm vs confront) — `Kasjusz_konfrontacja_na_recepcji.json`, auto-start po podejściu, `ChangePanic`/`ChangeTrust`, flagi `kasjusz_water_*` + `kasjusz_back_home_116` (po konfrontacji NPC wraca do 116, Dzień 3 tylko głos zza drzwi)
- [x] `day1_shop` flag (apteka/sklep/stonka/galeria) set during Day 1 expedition — **source of truth for Day 2 needs** (audit B7) — `ShopManager.enter_shop()` zapisuje `day1_shop` + `day1_shop_<id>` we flagach
- [x] Karolina call: two cases (insulin vs baton) driven by the flag, not by inventory — `Day2KarolinaCall.json` (`day1_shop_apteka/galeria` → insulina, inaczej baton; warianty 1/3/4 z game.md)
- [x] Antonina call: heart meds (if not delivered) else food (apteka route) — batteries only as optional 3★ objective — `Day2AntoninaCall.json` (`task_completed_d1_antonina_leki` rozgałęzia; baterie = P1 opcjonalnie, `unlocks → d2_julia_woda`)
- [x] Blackout: restore power first only if `fuel` owned → then one-shop run; otherwise straight to one shop — `Day2Power.json` + hub w `ReceptionDesk.json` + `PiwnicaGenerator.json` (`TakeItem:fuel` + `fuel_poured` + `power_restored`/`blackout`)
- [x] Priority choices: implement only variants 1, 3, 4 (2/5/6 are unreachable — `game.md` „Weryfikacja logiki dnia 2”)
- [x] Fuel choice warning UI: „Marek nie dotrwa do wieczora” before game over (audit B4) — ostrzeżenie w `Day2Power.json` i hubie recepcji
- [x] Night: no power = darkness + trust penalty, no game over — flaga `blackout` → `day_atmosphere.gd` wymusza noc + `ChangeTrust:-10`
- [x] `tasks.json`: Day 2 chain (`d2_pobudka → d2_zasilanie → d2_wyprawa → d2_dostawa`) with `stars_max` + optional objectives + `d2_antonina_baterie`, `d2_julia_woda`, `d2_marek_insulina`; drzwi 118/114 dopisują `TaskObjective:d2_dostawa:*` przy dostawie
- [x] `shop_interior.gd`: Galeria + `sugar_food` + `hearing_batteries` (audit B12) — w `SHOP_DATA` od dawna; dopisano D2/D3 taski do auto-complete przy podniesieniu

## Day 3 — evacuation (spec complete in `game.md`, payoff open)

- [x] Final supply run (decide: limit lifted or still 1 shop — audit B11) — DECYZJA: limit 1 sklep/dzień zostaje (ShopManager odblokowuje się sam po zmianie dnia)
- [x] Distribute leftovers + restore power (if not done on Day 2) — `PiwnicaGenerator.json` gałąź `campaign_day >= 2` stawia `power_restored`
- [x] Julia call: Kasjusz left before the blackout (116) — `JuliaDay3Call.json` (dialog_id `JuliaDay3Call`, task `d3_zapas`)
- [x] Mateusz SMS: evacuation plan (roof vs ground floor — audit B9) — DECYZJA: dach (`dach.tscn`); `CampaignManager._send_day3_mateusz_sms()` + `D3Morning.json` (task `d3_rano` → unlocks `d3_zapas` + `d3_plecak`); plecak w mieszkaniu (`D3Backpack.json` + `d3_backpack_timer.gd`, limit 30 s → `ending_2`) + `D3Evacuation.json` (task `d3_ewakuacja`)
- [x] Plecak Dnia 3 dostępny dopiero po powiadomieniu mieszkańców (113/114/115/118, task `d3_powiadom` + dialogi `D3Notify*.json` przez `DialogTrigger.day3_dialog_path`) i powrocie z ekspedycji (`expedition_time_day_3`); `CampaignManager` liczy `d3_residents_notified` i `d3_packing_ready`, a `d3_backpack_timer.gd` pokazuje widoczny timer 30 s; po zebraniu dokumentów/apteczki/wody komunikat „Masz wszystko. Czas iść. Reszta czeka.”
- [x] Dzień 3 — telefon (ZADANIA) pokazuje tylko jeden cel „Sprawdź, czy nikt nie został w mieszkaniach, i przygotuj się do ewakuacji.” zamiast listy zadań; drabina na dach (`roof_door.gd`) wymaga powiadomienia wszystkich żyjących mieszkańców (113/114/115/116/118) **i** `backpack_packed`, pokazując „Zanim wejdę na dach, muszę powiadomić wszystkich o gotowej ewakuacji.” / „Jeszcze sam muszę się spakować.”; po powiadomieniu drzwi mieszkańca milkną jak po śmierci NPC (`DialogTrigger.day3_flag`).
- [x] Poprawki Dnia 1/2/3: drabina nie jest już odblokowywana przez `evacuation_started` (powiadomienie RCB ustawia tylko `evacuation_notice_sent`, obejściem pozostaje `ending_1_reached`); spis mieszkańców bez imion (`d1_spis`, `d1_mateusz`); wariant meds Antoniny (114) zaczyna się od „Kobieta” i przedstawienia; puste drzwi 116 podpowiadają recepcję i nadal nie zaliczają spisu; wieczorny dialog bez „sprawdzę listę mieszkańców”; dostawy domykają się wyłącznie u odbiorcy (sklep auto-ukończa tylko `d1_uzupelnij`/`d1_paliwo`/`d3_zapas`), `sync_item_objectives` nie cofa celów itemów po `TakeItem`; insulina tylko w Dniu 2 (wariant Dnia 1 usunięty z triggera 118).
- [x] Kasjusz 116 confrontation — `Dialog116Kasjusz.json` gałąź `campaign_day >= 3` (głos zza drzwi), opcjonalne `d3_kasjusz` (grant w `CampaignManager`, ukończenie po rozmowie)
- [x] `dach.tscn` — ENDING 1: dach z lądowiskiem, cutscena śmigłowca, plansza wyniku (gwiazdki + ocaleni + zaufanie), wejście z klatki po drabinie od Dnia 3 (`assets/scripts/roof_door.gd`); ENDING 2–4 do podpięcia w tym samym reżyserze
- [x] Finalne ocenienie (gwiazdki + ocaleni) dla pozostałych zakończeń — audit B13 — `dach_ending.gd:_collect_stats()` liczy gwiazdki/ocalonych/zaufanie generycznie; `finish_campaign(ending_2/ending_3)` ustawia `ending_id`, ENDING 2 przez timer plecaka, ENDING 3 przez ścieżkę infekcji

## Blockers before Day 2 implementation

- [ ] **B1** Day 1 is unwinnable: bed requires all three resident deliveries, which may be impossible with one shop (Antonina needs food+meds; paper only in Sklep). Revisit the bed gate or make deliveries optional/star-based.
- [ ] **B2** Antonina: food + heart meds never in one shop (apteka has no food).
- [ ] **B3** `toilet_paper` only in Sklep — keep it and treat as canon (required by Karolina).
- [ ] **B5** Timeline: Day 1 = 13.12, Day 2 = 14.12, Day 3 = 15.12; change premise „96 godzin” → „72 godziny”.
- [x] **B8** Kasjusz flat: unify to 116 (zweryfikowano: dialogi/tasks używają 114 tylko dla Antoniny, 116 tylko dla Kasjusza; ReceptionDesk/ReceptionReport wymieniają 113/114/115/116/118).

## Housekeeping (blocks quests)
- [x] Fix dialog `id` == filename stem: `stara_baba_antonina_114.json`, `Kasjusz_konfrontacja_na_recepcji.json`, `DialogKarolinaMarek118.json` (renamed `Dalog…` → `Dialog…`, `Dialod116Kasjusz` → `Dialog116Kasjusz`, `intro_morning` id lowercased; `_before/_active/_completed` stage files intentionally share base id per `dialog_trigger.gd`)
- [x] Unify item ids: shops give `jedzenie/leki/baterie`, quests want `food/heart_meds/hearing_batteries` (plus `insulin/sugar_food/toilet_paper/pads/water/fuel/mask/crowbar/radio` unplaced) — see `assets/items/items.json` vs `assets/scripts/shop_interior.gd` → canonical EN ids (`food`, `heart_meds`, `hearing_batteries`), removed `jedzenie/leki/baterie` dupes from catalog, shops + 5 dialogs now use EN ids; all 13 catalog items placed (crowbar in piwnica, not `stonka_dialog`)
- [x] `sklep_galeria.tscn` extra kept and wired: `ShopManager.SHOPS` + `shop_interior.SHOP_DATA` + `dwor_map.gd` + `dwor.tscn` (GaleriaBtn/GaleriaLabel)
- [x] Interactable system: `assets/scripts/interactable.gd` + `prefabs/interactable.tscn` (tap/hold E, prompt, dialog, grant/complete/objective, flags, items, requires_task/flag comma-separated, `target_scene` via fade); Day 1 uses it for fridge/paper/bed, piwnica, reception, scene routing
- [x] New Day 1 dialogs: `FridgeEmpty`, `PaperRegulamin`, `ReceptionBoard`, `ReceptionReport`, `PiwnicaGenerator`, `Mateusz113`, `EveningSleep`, `DialogJulia115_active/_completed`, `DialogKarolinaMarek118_active/_completed` (pre-exit thought merged into `DoorToStairs`, old `PreExitThought.json` removed; dwór-intro `ExpeditionIntro.json` scalone w gałąź „Tak" w `DoorToDwor.json` i usunięte)

## Interaction/transition fixes (done)
- [x] Hold-E progress: `dialogi.tscn` + `dialog_ui.gd` (`HoldProgress` ProgressBar, `show/hide_hold_progress`) + `DialogManager.update_prompt/set_hold_progress/clear_hold_progress`; `interactable.gd` force-updates `(%)` text and bar per frame, clears on release/exit/dialog; tap-E untouched
- [x] Player lock during fade: `fadein.gd` sets `player.input_locked=true` on `fade_out`/`fade_to_scene`, unlocks on fade-in end unless dialog active (mouse discipline unchanged)
- [x] Gray flash between scenes: `project.godot` `environment/defaults/default_clear_color=Color(0,0,0,1)` (fade already black opaque, `day_card.tscn` black, all 4 levels instance `fadein.tscn`); no loading screen exists — transitions are instant `change_scene_to_file`
- [x] `DoorToHome` no-matter-what: `interactable.gd` new `require_signal` gate in `_go_to_scene` (+ `_signal_seen` tracking, `dialog_id` fallback); klatka `BackHome` requires `EnterHouse` with `dialog_id="DoorToHome"` — "Nie" no longer changes scene
- [x] Regulamin visibility: mieszkanie `Paper` hides on `regulamin_written` flag (note gone right after writing, per game.md) instead of only on `d1_regulamin` completion; klatka `KartkaRegulamin` still appears via `ReceptionDesk.appear_when_task_completed=d1_regulamin` (live dialog is `ReceptionDesk.json`; `ReceptionBoard.json` is an orphaned duplicate, left untouched)
- [x] Reception collision: `klatka_schodowa.tscn` new `ReceptionCollision` StaticBody3D + BoxShape3D at the `ladalenia.glb` counter so the player can't walk through it
- [x] Piwnica mask/radio meshes: procedural `BoxMesh`+`CylinderMesh` children on `Maska`/`Radio` (one-shot hide covers them); item-type objectives (`d1_agregat:maska/radio`) auto-sync on pickup like `Lom` — no new dialogs, prompts kept

## Credits (started)
- [x] Scaffold: `assets/scripts/credits_data.gd` (treść do edycji) + `assets/scripts/credits_builder.gd` (overlay w stylu Settings) + przycisk NAPISY w `main_menu.gd` (ESC zamyka, focus na WRÓĆ)
- [ ] Uzupełnić prawdziwe nazwiska/role w `credits_data.gd` (obecnie TODO)
- [ ] Opcjonalnie: ten sam overlay w `pause_menu.gd`; dedykowana grafika przycisku jak `graj/ustawienia/wyjscie.png`; przewijane napisy końcowe po ewakuacji (Dzień 3)

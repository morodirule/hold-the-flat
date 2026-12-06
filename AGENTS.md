# AGENTS.md

## Project Overview

Godot 4.7 project (`Forward Plus`, `Jolt Physics` 3D). Polish-language narrative/exploration game (`menus/main_menu.tscn` → `levels/mieszkanie.tscn` ↔ `levels/klatka_schodowa.tscn` ↔ `levels/dwor.tscn`).

Scenes are grouped under `res://assets/scenes/`: `levels/` (playable `mieszkanie`, `klatka_schodowa`, `piwnica`, `dwor`, `dach`), `menus/` (`main_menu`), `prefabs/` (reusable `player`, `dialog_trigger`, `interactable`). 3D levels share the `Environment / Geometry / Interactables / Player / UI` top-level node grouping.

## Tracking

- Story spec: `game.md` (Polish design doc, Day 1 full / Day 2 half / ending open).
- Implementation checklist: `TODO.md` — update checkboxes as quests/dialogs/scenes land.

## Commands & Verification

- **Run dialog & condition self-test (headless):**
  ```bash
  godot --headless -s res://addons/dialog_editor/_selftest.gd
  ```
- **Rebake phone viewmodel frames (after adding/removing PNGs):**
  ```bash
  godot --headless -s res://tools/bake_phone_frames.gd
  ```
  Writes `res://assets/animations/phone/phone_frames.tres`. Runtime folder scanning cannot see `.png` files inside an exported PCK (only `*.png.import`), so `PlayerUi` loads this baked `SpriteFrames` first and only falls back to the directory scan in the editor.
- **Check project load & GDScript parse errors (headless):**
  ```bash
  godot --headless --quit
  ```
- **Regenerate shop art (legacy fallback):**
  ```bash
  python3 tools/generate_shop_assets.py
  ```
  Writes `res://assets/shops/wnetrze_<shop_id>.png` (16:9 backdrops) and `res://assets/items/icons/<item_id>.png` (transparent 256×256 icons). Needs Python 3 + Pillow; no AI image backend involved, so the art is reproducible from the script. Shop interiors now primarily use the hand-drawn art from `res://assets/sklepy/` (backgrounds) + `res://assets/itemki/` (item sprites) — see `shop_interior.gd`; the generated files are only a fallback when a hand-drawn backdrop is missing, and the `icons/` are a fallback for items without a hand-drawn sprite (`sugar_food`, `toilet_paper`).

## Architecture & Autoloads

Autoload order in `project.godot` matters because `TaskManager` and `InventoryManager` connect to `/root/DialogManager` in `_ready()`:

1. `SettingsManager` (`res://assets/scripts/settings_manager.gd`) — accessibility settings + `user://settings.cfg` (volume, sfx, UI/text scale, dialog speed, auto-advance, mouse sensitivity, gamepad look speed, invert-Y, FOV, contrast, plain font, brightness, hold-to-skip). Retro CRT always on (`post_process` forced true, no toggle, no F2), no reduce-motion, language forced `pl`, no key remapping. Read via `get_value(key)` / `Object.get(key)`; writes emit `settings_changed(key)`.
2. `DialogManager` (`res://assets/scripts/dialog_manager.gd`) — loads dialog JSONs, resolves `if` nodes and silent lines, locks player input (`player.input_locked`), and emits `signal_requested(signal_name, dialog_id, line_id)`. Keeps `history` (max 80).
3. `TaskManager` (`res://assets/scripts/task_manager.gd`) — loads static quest definitions from `res://assets/tasks/tasks.json`. Quest progress is in-memory only (resets on game restart; `SaveManager` can snapshot/restore it). Enforces at most 1 quest per `dialog_id` and 1 grant per dialog run.
4. `InventoryManager` (`res://assets/scripts/inventory_manager.gd`) — in-memory item counter (`item_id -> count`, resets on restart; `SaveManager` can snapshot/restore it).
5. `CampaignManager` — as before.
6. `AudioManager` (`res://assets/scripts/audio_manager.gd`) — SFX z `assets/sounds/` (drzwi/papier/kroki/pukanie, pula 8 odtwarzaczy) + proceduralne tony jako fallback (kliki UI, blipy, alarm, powiadomienia). Respects `sfx_volume`.
7. `SaveManager` (`res://assets/scripts/save_manager.gd`) — `user://savegame.cfg`: current scene, task progress, inventory, dialog flags/history, campaign state. `has_save` / `save_game` / `load_game` / `save_summary`.
8. `TaskNotification` (`res://assets/ui/task_notification.gd`) — heads-up "phone notification" for new quests: listens to `TaskManager.task_added` and slides a white notification card (`res://assets/phone/notifikacja pusty.png` — empty card with the envelope/exclamation on the right) from the top center, holds ~3.2 s, then slides out. Shows `NOWE ZADANIE` + title + description in the free left area, queues several grants at once, ignores duplicate `task_id`s, plays `AudioManager.play_notification()`, honors `text_scale`, and grows taller if large text needs it. Built in code (no `.tscn`) and works in every scene, including the 2D `dwor` map and shop interiors where `PlayerUi` does not exist.
9. `DebugOverlay` (`res://assets/ui/debug_overlay.gd`) — read-only debug panel toggled with **F3**. Shows every piece of game state: engine/scene metrics, campaign (day/phase/hours/panic/trust/infection), tasks + objectives, inventory, active dialog/line/choices/prompt/history, the full `DialogManager.flags` table, player (position/velocity/locks/phone/flashlight/camera), scene tree/groups/autoloads/`ShopManager`/save status, and all `SettingsManager` values + audio buses. UI is built in code (like `shop_interior.gd`), so there is no `.tscn`. While open it forces `MOUSE_MODE_VISIBLE` and `player.input_locked`, and restores the normal state on close; it never mutates gameplay state.

- **`ShopManager` (`res://assets/scripts/shop_manager.gd`) is NOT an autoload:** it is a scene-local child node (`$ShopManager`) in `res://assets/scenes/levels/dwor.tscn` enforcing the 1-shop-per-day limit. `current_day = -1` is an intentional stub for a future `DayManager`; do not implement time progression inside `ShopManager`. Interior scenes now exist: `res://assets/scenes/levels/sklep_sklep.tscn`, `sklep_apteka.tscn`, `sklep_stonka.tscn`, `sklep_galeria.tscn` (2D `Control` screens built by `res://assets/scripts/shop_interior.gd`). They list clickable `ItemPickup2D` shelves (`res://assets/scenes/prefabs/item_pickup_2d.tscn`) that add items to `InventoryManager` and return to `dwor.tscn`. Stonka's shelf stays visibly empty until the player owns the crowbar (basement pickup in `piwnica.tscn`, per `game.md`). Because `ShopManager` lives on the dwor scene, the visited-shop state is a `static var` (`visited_shop_today` + `visited_day`) so the daily limit survives leaving and re-entering the map; the visit is keyed to `CampaignManager.day`, so `EndDay` automatically unlocks the shops for the new day. `reset_day_stub()` is only a manual override. Each interior draws its hand-drawn backdrop (`res://assets/sklepy/spozywczy.png`, `apteka wnetrze.png`, `stonka.png`, `galeria wnetrze.png`) with items from `res://assets/itemki/` (`chleb/woda/tabletki/insulina/bateria/podpaski/paliwo.png`) placed directly on the shelf boards, exactly like the `sklep wnetrze przyklad.png` reference: 3 slots on the top board + 3 on the bottom, the picked item's name on the counter front and the `przycisk wziac.png` "Wziąć" button (both counter elements are positioned pixel-exact from the reference). Items without a hand-drawn sprite (`sugar_food`, `toilet_paper`) fall back to `res://assets/items/icons/<item_id>.png` (generated by `tools/generate_shop_assets.py`). Leaving the shop only auto-completes pickup tasks (`d1_uzupelnij`, `d1_paliwo`, `d3_zapas`); delivery tasks (`d1_antonina*`, `d1_julia*`, `d1_karolina*`, `d2_*`) must be turned in at the recipient so the dialog's `TakeItem` actually consumes the goods.
- **`Interactable` (`res://assets/scripts/interactable.gd`, prefab `res://assets/scenes/prefabs/interactable.tscn`):** generic Day-1 interaction (tap/hold E via `hold_seconds`, owner-aware prompt, optional dialog, `grant_task_id`/`complete_task_id`/`objective_task:objective_id`, `set_flag`, `give/take/require/consume` items, `requires_task`/`requires_flag` as comma-separated lists, `locked_prompt`, `one_shot`, `target_scene` via fade). Hold progress is shown as `(%)` in the prompt text; no separate progress bar in `dialogi.tscn`. Used for fridge/paper/bed (`mieszkanie.tscn`), generator/mask/crowbar/radio/boiler/exit (`piwnica.tscn`), reception board/report/Kasjusz/basement/dwor/home (`klatka_schodowa.tscn`).
- **ENDING 1 (`res://assets/scenes/levels/dach.tscn`):** self-contained roof finale. `roof_geometry.gd` builds the roof, skyline, helipad and animated helicopter procedurally (no external model); `dach_ending.gd` runs the boarding cutscene and stats; `ending_screen.gd` draws the letterbox/subtitles and the result panel (stars, survivors, trust, credits). The night skyline around the `epilogo-sufit.glb` hero roof is baked statically into the scene: `assets/models/epilogo_tower.res` (all its meshes merged into one ArrayMesh, one surface per material) instanced 18× as plain `MeshInstance3D` nodes in well-separated rings (90–380 m, pairwise non-overlapping) with dark crowns + red obstruction beacons on the taller towers, night Environment/moonlight/fog in the scene). The roof access is the metal ladder in `klatka_schodowa.tscn` (`RoofDoor` + `roof_door.gd`): before Day 3 it stays locked, and on Day 3 it requires `d3_residents_notified` **and** `backpack_packed`, showing „Zanim wejdę na dach, muszę powiadomić wszystkich o gotowej ewakuacji.” → „Jeszcze sam muszę się spakować.” until ready (only `ending_1_reached` bypasses the gate; `evacuation_started` no longer does — the Day-3 RCB notice sets only `evacuation_notice_sent`). After a household is notified, its `DialogTrigger` (`day3_flag`) goes silent like a dead NPC („Nikt nie odpowiada…”). Endings 2–4 are meant to reuse this director.

## Dialog JSON & Signal Conventions

Dialog files live in `res://assets/dialogs/*.json` and are edited/validated with the `res://addons/dialog_editor/` plugin (`DialogData`, `DialogValidator`, docs in `addons/dialog_editor/README.md`).

- **Dialog ID matching:** `DialogTrigger` (`res://assets/scripts/dialog_trigger.gd`) filters signals by comparing `dialog_json_path.get_file().get_basename() == dialog_id`. Always keep the JSON `"id"` identical to the filename stem (e.g. `NeighbourTest.json` → `"id": "NeighbourTest"`).
- **Silent lines:** A line with empty `speaker`, empty `text`, and no `choices` does not open the dialog box; it immediately fires `emit` and follows `next` (or ends).
- **Condition (`if`) nodes:** `{"type": "if", "condition": "<expr>", "next_true": "<id>", "next_false": "<id>"}` evaluates against `DialogManager.flags` (`flag`, `!flag`, or `==`, `!=`, `>=`, `<=`, `>`, `<`).
- **Reserved `emit` signals:**
  - `GiveQuest` or `GiveQuest:<1..3>` — `TaskManager` grants the task mapped to `dialog_id` in `res://assets/tasks/tasks.json` (optional priority override `1`–`3`).
  - `CompleteTask:<task_id>` — `InventoryManager` forwards completion to `TaskManager.complete_task()`.
  - `GiveItem:<item_id>[:<count>]` / `TakeItem:<item_id>[:<count>]` — `InventoryManager` adds or removes items.
  - Door/scene signals: `EnterHouse` (`drzwi_enter.gd`), `ExitToStair` (`drzwi_exit.gd`), `DoorOpen` / `DoorClose` (`hello_neighbour.gd`).
  - `Knock` (on a knock-affirming choice, e.g. "Tak" under "Czy chcesz zapukać?") — `AudioManager` plays `pukanie.wav`.
- **Auto-synced `DialogManager.flags`:**
  - `TaskManager` maintains `dialog_gave_quest_<dialog_id>`, `task_granted_<task_id>`, and `task_completed_<task_id>`.
  - `InventoryManager` maintains `has_<item_id>` (`bool`) and `count_<item_id>` (`int`).

## Scene & Input Gotchas

- **Required scene nodes:** Any scene that displays dialogs or interaction prompts (`DialogManager.set_prompt()`) must instance `res://assets/ui/dialogi.tscn` (which calls `DialogManager.register_ui(self)`). Prompts are owner-aware: `set_prompt(text, owner)` / `clear_prompt(owner)` — a trigger only clears its own prompt, and `refresh_prompt_for(owner, text)` re-asserts it while the player stays in range (safety net against stray clears). Scene transitions use `res://assets/modules/fadein.tscn` (group `"fade_overlay"`, `fade_to_scene(path)`) when present.
- **Mouse capture discipline:** 3D scenes (`assets/scripts/player.gd`, group `"player"`) force `Input.MOUSE_MODE_CAPTURED` whenever `input_locked == false`. 2D/UI scenes like `levels/dwor.tscn` (`dwor_map.gd`) and the shop interiors (`assets/scripts/shop_interior.gd`) set `MOUSE_MODE_VISIBLE` in `_ready()` and must restore `MOUSE_MODE_CAPTURED` in `_exit_tree()`.
- **InputMap actions (`project.godot`):**
  - Movement: `forwards` (W), `backwards` (S), `left` (A), `right` (D) + left stick; look: mouse + `look_left/right/up/down` (right stick, `player.gd: gamepad_look_speed`, invert-Y, sensitivity, FOV from `SettingsManager`).
  - Interaction / advance dialog: `context` (E / pad A); dialog choices also bind physical `KEY_1`–`KEY_4` (validator warns if >4 choices), arrows + Enter, clickable + focusable buttons.
  - Phone & flashlight: `phoneout` (F / pad Y?) toggles phone overlay (`res://assets/ui/player_ui.gd`), `phoneswitch` (G / pad RB) cycles apps (`flashlight` → `sms` → `tasks` in `res://assets/ui/phone_screen.gd`), `flashlight` (Q / pad LB) toggles `SpotLight3D` only while `player.phone_open == true`. SMS is two-level (art in `assets/phone/`): contacts list (`kontakt pusty.png` / `kontakt z nowa wiadomoscia.png`, unread tracked per sender) → per-sender chat (`czat.png`, `chmurka mniejsza/wieksza.png` NinePatch bubbles); G or the SMS icon in an open chat returns to the contacts list instead of leaving the app. Tasks render as `zadania chmurka mala/srednia/duza.png` cards on `zadania tlo.png`; on Day 3 the app hides the whole task list and shows a single evacuation objective instead (`D3_EVAC_OBJECTIVE`).
  - Day‑1 intro (`res://assets/scripts/intro_sequence.gd`, node `UI/Intro` in `mieszkanie.tscn`): on a fresh run it locks input, auto-pulls the phone and reveals the RCB alert + Mateusz SMS thread one message at a time (E advances), then puts the phone away, plays `IntroThoughts.json`, sets the `intro_played` flag (`DialogManager.flags`, saved by `SaveManager`) and grants the four Day‑1 tasks. The SMS thread lives in `res://assets/dialogs/intro_morning.json`, which `phone_screen.gd` also reads as the phone's default inbox; the phone screen exposes `open_app` / `set_thread` / `add_message` / `clear_thread` for the intro.
  - Post-processing: `RetroNTSC` shader overlay (`res://assets/scripts/retro_ntsc.gd`) always on, no toggle.
  - Key bindings fixed (no remap UI).
- **Legacy root files:** Root-level `door.gd`, `drzwi.gd`, and `node_3d.gd` prototypes were removed (interior collision uses `res://assets/modules/drzwi_kol.gd`, player uses `res://assets/scripts/player.gd`). `assets/models/DONTUSE.glb` is still an unused prototype. Use the modular scenes/scripts in `res://assets/modules/` and `res://assets/scripts/`.

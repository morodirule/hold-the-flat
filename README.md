# Hold the Flat

> **A first-person 3D narrative survival & crisis-management game created in 48 hours for [Guard Jam Katowice 2026](https://us.edu.pl/student/event/guard-jam-katowice-2026) (Theme: *„Bohaterowie”* / *Heroes*).**

![Hold the Flat — Main Menu](assets/ui/main%20menu.png)

---

## About the Game

In December 2026, an unidentified respiratory pandemic overwhelms Poland's healthcare and emergency services. Government RCB alerts announce rolling blackouts, suspended food deliveries, and a mandatory lockdown ahead of an evacuation scheduled in **72 hours**.

You play as **Adam**, a 28-year-old remote graphic artist living alone in a four-story apartment block on the outskirts of Katowice. When the building's administrator goes offline, the responsibility for keeping the residents safe falls on you.

There are no weapons and no monsters to fight — **helping your neighbors is the core mechanic**. You have three days to organize the building, ration 1-shop-per-day supply runs, keep panic down, and make sure everyone makes it to the roof when the evacuation helicopter arrives.

### Residents Under Your Care
- **Pani Antonina (apt. 114, age 73)** — a widow on crutches who relies on you for heart medication, hearing-aid batteries, and food.
- **Pani Karolina & Marek (apt. 118, ages 35 & 7)** — a mother caring for her 7-year-old diabetic son who urgently needs insulin and sugar rations.
- **Pani Julia (apt. 115, age 25)** — unprepared for the lockdown; needs basic supplies and keeps an eye on suspicious activity in the hallway.
- **Pan Mateusz (apt. 113, age 47)** — your deputy on the ground floor who coordinates with you via SMS and helps rally residents during evacuation.
- **Pan Kasjusz (apt. 116, age 31)** — an uncooperative neighbor who rejects the lockdown rules and stirs distrust among residents.

---

## Guard Jam Katowice 2026

| Detail | Info |
| :--- | :--- |
| **Event** | [Guard Jam Katowice 2026](https://us.edu.pl/wydzial/wnst/event/guard-jam-katowice-2026) |
| **Dates** | 4–6 December 2026 (48-hour stationary game jam) |
| **Venue** | spinPLACE, ul. Bankowa 5, Katowice |
| **Organizers & Partners** | Shaft K, Uniwersytet Śląski w Katowicach (Wydział Nauk Ścisłych i Technicznych / Instytut Informatyki), patronage: NATO DEEP eAcademy |
| **Theme** | **„Bohaterowie” (*Heroes*)** — civil defense, mutual aid, and crisis readiness: *"How do you design a game where the most important decision isn't how to defeat an enemy, but whom and how to help?"* |

---

## Key Features

- **72-Hour Crisis Loop (3 Days):**
  - **Day 1 — Organization & Census:** Draft and post the building rules (*regulamin*), inspect the basement shelter and generator, go door-to-door to compile the resident registry, and make your first supply expedition.
  - **Day 2 — Triage & Blackout:** Handle Kasjusz's public accusations at reception, respond to urgent medical calls (insulin vs. glucose, heart medication), and deal with a building-wide power outage.
  - **Day 3 — Evacuation:** Final supply run, notify every living household, pack your evacuation backpack under a 30-second countdown, and lead the block to the rooftop helipad.
- **One-Shop-Per-Day Expeditions:** Choose carefully between four locations on the 2D neighborhood map (`dwor.tscn`) — **Sklep Spożywczy** (grocery), **Apteka** (pharmacy), **Stonka** (requires the crowbar from the basement), and **Galeria** (fuel, batteries, general stock). You can only visit **one shop per day**.
- **In-Game Smartphone & Flashlight:** Pull out your phone (`F`) to read RCB emergency alerts and SMS threads with Mateusz, check your inventory, or track active tasks (`G` to cycle apps). Toggle your flashlight (`Q`) during the Day 2 blackout.
- **Multiple Endings & Rating System:** Your choices, star ratings on tasks, community trust, and whether every resident survives determine which ending plays out on the rooftop (`dach.tscn`).
---

## Controls

| Action | Keyboard / Mouse | Gamepad |
| :--- | :--- | :--- |
| **Move** | `W` `A` `S` `D` | Left Stick |
| **Look** | Mouse | Right Stick |
| **Interact / Advance Dialog** | `E` (tap or hold) | `A` ( Cross ) |
| **Dialog Choices** | `1`–`4`, Arrow keys + `Enter`, or Mouse click | D-Pad / Stick + `A` |
| **Toggle Phone** | `F` | `Y` ( Triangle ) |
| **Switch Phone App / Back** | `G` (`SMS` → `Inventory` → `Tasks`) | `RB` |
| **Toggle Flashlight** | `Q` | `LB` |
| **Pause / Back** | `Esc` | `Start` |

---

## Running from Source

### Requirements
- **Godot Engine 4.7** (Forward Plus renderer, Jolt Physics 3D enabled)

---

### Third-Party Assets
- Ending music: [Final Life — Sad Ambient Guitar Background Track (Pixabay)](https://pixabay.com/music/pulses-final-life-sad-ambient-guitar-background-track-174434/)
- Helicopter ambience: [Helicopter Ambience (Pixabay)](https://pixabay.com/sound-effects/film-special-effects-helicopter-ambience-353004/)

# Procedural City & Citizen Life Simulation — Game Plan

Based on [`idea.md`](./idea.md) and structured around the architecture and verification rules in [`AGENTS.md`](./AGENTS.md).

---

## 1. High-Level Concept & Design Pillars

A systemic, procedurally generated Roblox city populated by autonomous citizens who live out full daily lives. Every citizen has a home, a job, biological needs, and personal quirks. Players can roam the city, watch emergent routines unfold, and talk to any NPC to pull up a complete **diagnostic report** of what that citizen has done today, why their day went off-script, and what they plan to do next.

### Core Pillars

1. **Procedural Place & Population:** Both the city layout (blocks, roads, homes, workplaces, public restrooms) and its citizens (identities, schedules, traits, appearances) are generated from a seed.
2. **Routines With Organic Interrupts ("Not Always in That Order"):** Citizens have a baseline daily loop—*wake up, go to work, poop, come home, sleep*—but dynamic physiological needs (bowel urgency, fatigue), personal traits, and world contention (an occupied toilet stall) reorder those events naturally.
3. **Radical Transparency First:** Before writing flavor dialogue, NPC interaction surfaces the raw truth of the simulation: a structured diagnostic readout of vitals, today's timestamped event log, active interruptions, and the remaining planned schedule.
4. **Familiar Faces + Procedural Fill:** Whenever possible, NPC appearances and names are seeded from connected players' Roblox friends lists, seamlessly falling back to (and mixing with) procedurally generated characters.
5. **Headless-First Simulation (`src/shared/`):** The entire city generator, waypoint graph, clock, citizen brain, and diagnostic formatter run as pure `--!strict` Luau without Roblox service dependencies—allowing Lune unit tests to simulate full 24-hour days in milliseconds before touching 3D rigs.

---

## 2. Procedural City Generation

### 2.1 Deterministic RNG
- Implement a pure-Luau seeded PRNG (`src/shared/Rng.luau`) rather than relying on Roblox-only globals so identical seeds produce identical cities and citizen histories in both Lune (`tests/`) and Roblox Server runtime.

### 2.2 City Layout & Zoning
The v1 city is generated on a configurable block grid (e.g., `4x4` or `5x5` blocks separated by sidewalks and streets):

| Zone / Building Type | Purpose | Functional Stations Provided |
| :--- | :--- | :--- |
| **Residential** (Houses & Small Apartments) | Citizen homes | `Bed` (1 per resident), `Toilet` (shared per unit), `HomeLounge` |
| **Workplace** (Offices, Shops, Workshops) | Daytime & night-shift jobs | `Workstation` (1 per employee), `Toilet` (limited stalls -> contention!) |
| **Civic / Public** (Plazas, Parks, Corner Restrooms) | Mid-commute & overflow relief | `PublicToilet`, `Bench` |

### 2.3 Navigation Graph & Stations
Rather than running heavy 3D `PathfindingService` queries every tick for dozens of background NPCs:
- **Waypoint Graph:** City generation outputs a connected graph of sidewalk nodes, crosswalks, building entrances, and room waypoints.
- **Typed Stations:** Every functional object (`Bed`, `Workstation`, `Toilet`, `LoungeSpot`) has:
  - `stationId`, `buildingId`, `kind`, `worldPosition`, `occupantCitizenId?`
- **Validation Invariant:** The generator guarantees graph connectivity between every residential bed, every workplace station, and at least one accessible toilet.

---

## 3. Procedural Citizens & Friend Avatar Pipeline

### 3.1 Citizen Profile Data
Each citizen is generated with a pure data profile:
- **Identity:** `citizenId`, `displayName`, `origin` (`"Friend"` or `"Procedural"`), optional `sourceUserId` & `sourceUsername`.
- **Assignments:** `homeBuildingId`, `bedStationId`, `workBuildingId`, `workStationId`.
- **Shift Archetype:**
  - *Early Shift* (`06:00 – 14:00`)
  - *Standard Shift* (`09:00 – 17:00`)
  - *Late / Night Shift* (`15:00 – 23:00` or `22:00 – 06:00`)
- **Quirks / Modifiers (drive order variation):**
  - `bowelRateMultiplier` (e.g., *Morning Coffee Addict* vs *Iron Stomach*)
  - `sleepDiscipline` (wakes on time vs oversleeps and rushes out the door)
  - `bladderThreshold` (proactive bathroom user vs waits until emergency)

### 3.2 Friend Cloning + Procedural Appearance Fallback
Handled on the server (`src/server/NpcSpawner.luau`) behind `pcall` boundaries so Studio offline tests and API hiccups never break spawning:

1. **Harvest Friend Candidates:**
   - When a player joins, call `Players:GetFriendsAsync(player.UserId)` to gather friend `Id`, `Username`, and `DisplayName`.
   - Pool unique friends across active players (shuffled deterministically).
2. **Apply Friend Models:**
   - For friend-backed citizens, fetch `Players:GetHumanoidDescriptionFromUserId(friendId)` (cached by `userId`) and apply it to an R15/R6 NPC template rig.
3. **Procedural Makeup Fallback:**
   - Remaining population slots (or all slots when offline / 0 friends returned) receive procedural names (`FirstName + LastName`) and a procedurally constructed `HumanoidDescription` (curated skin tones, shirt/pants color palettes, hair/accessory combos, and body scale variations).

---

## 4. Simulation Loop: Routines, Needs & Emergent Ordering

### 4.1 World Clock
- Continuous 24-hour clock (`00:00` to `23:59`, tracked as `dayNumber` + `minuteOfDay`).
- Default pacing: **1 real second = 1 simulated minute** (`24 real minutes = 1 full game day`), with a server config multiplier (e.g., `2x` or `5x`) for rapid Studio debugging.

### 4.2 Core Activities
Every citizen is in one primary state at any moment:
1. `Sleeping` (at home `Bed`)
2. `WakingUp` (brief morning transition at home)
3. `CommutingToWork` (traversing waypoint graph to workplace)
4. `Working` (at assigned `Workstation`)
5. `SeekingToilet` (traversing to nearest available `Toilet`—home, workplace, or public)
6. `Pooping` (occupying `Toilet` for `5–15` sim minutes)
7. `CommutingHome` (traversing waypoint graph back to home)
8. `RelaxingAtHome` (awake at home before bedtime or between events)

### 4.3 Hybrid Schedule + Utility Interrupt Brain
Citizens combine a **Planned Daily Schedule** with **Continuous Biological Needs (`0` to `100`)**:

- **`SleepNeed` (Fatigue):** Rises while awake (`+3.5 / sim hour`), drops rapidly while `Sleeping` (`-12 / sim hour`).
- **`BowelNeed` ("Poop" Urgency):** Rises steadily over time (`+4 to +7 / sim hour`), with a configurable spike on `WakingUp` or mid-shift meal/coffee ticks. Resets to `0` after completing `Pooping`.
- **`WorkObligation`:** Active during the citizen's scheduled shift window until shift end.

#### How "Not Always in That Order" Happens Naturally
Instead of hardcoding a rigid sequence, an **Interrupt & Priority Evaluator** runs each simulation tick:

- **Proactive Bathroom Check (`BowelNeed >= personalComfortThreshold`, e.g., `55%`):** Citizen uses the bathroom *between* major blocks (e.g., right after waking up before leaving for work, or right after getting home).
- **Emergency Bathroom Interrupt (`BowelNeed >= 85%`):** Preempts *any* current state—waking a sleeping citizen at 3:00 AM, pulling a worker away from their desk mid-shift, or diverting a commuter off the sidewalk into a public park restroom.
- **Oversleep / Fatigue Override (`SleepNeed >= 95%` or late wake roll):** Citizen wakes up late, skips a proactive morning poop to make their shift on time, then gets hit with an emergency poop break at work—or passes out immediately upon getting home before using the bathroom.
- **Stall Contention:** If the target toilet is occupied, the citizen either waits outside (if urgency is critical and no faster option exists) or reroutes to the next nearest toilet, logging the detour.

**Example Emergent Day Orders:**
- *Order A (Classic):* Get up -> Poop (home) -> Go to work -> Come home -> Sleep.
- *Order B (Overslept Rush):* Get up late -> Go to work -> Poop (workplace stall) -> Come home -> Sleep.
- *Order C (Mid-Commute Crisis):* Get up -> Go to work -> Come home (diverted mid-walk!) -> Poop (public restroom) -> Come home -> Sleep.
- *Order D (Midnight Call of Nature):* Get up -> Go to work -> Come home -> Sleep -> Get up (02:15 AM interrupt) -> Poop -> Sleep.

---

## 5. NPC Interaction & Diagnostic Report System

### 5.1 Interaction Trigger
- Every NPC carries a `ProximityPrompt` (`ActionText = "Diagnostic Report"`, `ObjectText = citizen.displayName`, `MaxActivationDistance = 10`).
- Triggering the prompt requests a fresh `DiagnosticReport` snapshot from the server for that `citizenId` (and subscribes to lightweight 1-second updates while the window stays open).

### 5.2 Diagnostic Report Specification
Built in pure Luau (`src/shared/Diagnostics.luau`) so both Lune tests and the in-game UI inspect the exact same schema.

```text
============================================================
CITIZEN DIAGNOSTIC REPORT — DAY 1 @ 14:32
============================================================
Identity   : Jordan (@jordan_dev) [Source: Friend #12345678]
Traits     : Standard Shift | Morning Coffee | Heavy Sleeper
Residence  : Block A2 - Maple Apts #3 (Bed B-07)
Employer   : Block C1 - OmniCorp Office (Desk W-14, 09:00–17:00)

[CURRENT STATUS]
State      : Pooping (INTERRUPT: Bowel Urgency reached 89%)
Location   : Block C1 - OmniCorp Restroom (Toilet T-09)
Time Left  : ~6 sim mins (resuming: Working @ Desk W-14)

[VITALS & PROGRESS]
Energy     : 64% (Fatigue: 36/100)
Bowel Need : 22/100 (draining...)
Work Today : 4h 48m / 8h 00m (60% complete)
Poops Today: 1 (in progress)

[TODAY'S COMPLETED LOG]
00:00 - 08:38 | Slept at Home (overslept target 07:30 by 68m!)
08:38 - 08:42 | Woke up (skipped home toilet — late for work; Bowel 61%)
08:42 - 09:14 | Commuted to Block C1 - OmniCorp Office (14m late)
09:14 - 14:20 | Worked at Desk W-14
14:20 - 14:26 | INTERRUPT: Bowel 89% -> walked to Toilet T-04 (occupied by Alex)
              | Rerouted to Toilet T-09
14:26 - NOW   | Using Toilet T-09

[REMAINING DAY PLAN (PROJECTED)]
14:38 - 17:00 | Resume & finish work shift at Desk W-14
17:00 - 17:32 | Commute home to Block A2 - Maple Apts #3
17:32 - 22:45 | Relax at home (est. next bowel threshold: ~23:50, low risk)
22:45 - 24:00 | Sleep at Bed B-07
============================================================
```

### 5.3 Client Diagnostic UI
- Minimal, high-contrast developer/inspector HUD (`ScreenGui` created in `src/client/DiagnosticUi.luau`):
  - **Top Corner HUD:** Current Day, Sim Clock (`14:32`), City Seed, Active Population count.
  - **NPC Inspector Panel:** Structured sections (Header, Live Status + Need Bars, Scrollable Event Timeline, Upcoming Plan Queue) plus a `"Copy Raw Report"` / `"Close"` button.

---

## 6. Codebase Architecture (Mapped to `default.project.json`)

All files use `--!strict` and explicit module API types per [`AGENTS.md`](./AGENTS.md).

```text
src/
├── shared/                      # ReplicatedStorage.Shared (NO game:GetService calls)
│   ├── Types.luau               # Strict data contracts (City, Citizen, Station, Report)
│   ├── Rng.luau                 # Deterministic pure-Luau PRNG
│   ├── CityGenerator.luau       # Procedural block/building/station + nav-graph builder
│   ├── Navigation.luau          # Shortest-path (BFS/A*) across city waypoint graph
│   ├── CitizenGenerator.luau    # Names, shifts, traits, home/job assignment, outfits
│   ├── Simulation.luau          # Authoritative tick step, needs, interrupts, station locks
│   └── Diagnostics.luau         # Builds structured & formatted text diagnostic reports
│
├── server/                      # ServerScriptService.Server (Roblox world & API glue)
│   ├── init.server.luau         # Entry point: initializes city, NPCs, remotes, game loop
│   ├── CityBuilder.luau         # Instantiates 3D roads, buildings, labels, beds, stalls, desks
│   ├── FriendPool.luau          # Fetches/caches Players:GetFriendsAsync + HumanoidDescriptions
│   ├── NpcSpawner.luau          # Builds NPC rigs, applies outfits, attaches ProximityPrompts
│   └── SimRunner.luau           # Steps Simulation on Heartbeat, moves rigs, serves reports
│
└── client/                      # StarterPlayer.StarterPlayerScripts.Client
    ├── init.client.luau         # Connects RemoteEvents & HUD
    └── DiagnosticUi.luau        # World clock bar + NPC diagnostic report modal

tests/
└── run.luau                     # Lune test runner importing test suites:
    ├── city_gen_test.luau       # Connectivity, station counts, deterministic seed checks
    ├── simulation_test.luau     # Multi-day runs: everyone sleeps, works, poops, comes home;
    │                            # verifies multiple event orderings & zero deadlocks
    └── diagnostics_test.luau    # Verifies past log + active state + future plan accuracy
```

---

## 7. Implementation Roadmap & Milestones

Each milestone ends with `.\scripts\check.ps1`, `.\scripts\test.ps1`, `.\scripts\build.ps1`, and an atomic Git checkpoint commit.

### Milestone 1 — Pure Headless City & Life Simulation (`src/shared/` + `tests/`)
- Implement `Types`, `Rng`, `CityGenerator`, `Navigation`, `CitizenGenerator`, `Simulation`, and `Diagnostics`.
- Write Lune tests simulating a 30-citizen city across 3 full simulated days:
  - Assert every citizen completes sleep, work, commute, and poop cycles without getting stuck.
  - Assert at least 2 distinct daily event orderings emerge naturally across the population.
  - Assert diagnostic reports accurately reflect past timestamps, current state, and projected plans.

### Milestone 2 — 3D Procedural City Greybox (`src/server/CityBuilder.luau`)
- Render clean, color-coded architectural blocks in `Workspace`: sidewalks, crosswalks, labeled homes, offices/shops, and distinct interior/semi-open stations (beds, desks, enclosed toilet stalls with occupancy indicator lights).
- **Studio Playtest Check:** Walk around the generated city, verify scale, doorway clearance, building signage, and station placement.

### Milestone 3 — NPC Spawning, Friend Models & Physical Movement
- Implement `FriendPool`, `NpcSpawner`, and `SimRunner`.
- Spawn citizens using the player's friends (with procedural fallback), move their Humanoids/root CFrames smoothly along the sidewalk/interior waypoint paths, and pose/anchor them when using stations (`Sleeping`, `Working`, `Pooping`).
- **Studio Playtest Check:** Verify friend avatars load properly, procedural avatars look distinct, walking speeds match sim time, and stall doors/indicators reflect occupancy.

### Milestone 4 — Talk Prompt & Diagnostic Report UI
- Wire `ProximityPrompt` -> `RemoteFunction` / `RemoteEvent` -> `DiagnosticUi`.
- Add the persistent Sim Clock HUD and the live-updating NPC Diagnostic Report window.
- **Studio Playtest Check:** Follow an NPC through part of their day, talk to them before and after an interrupt (e.g., mid-shift bathroom run), and confirm the report matches observed 3D behavior.

### Milestone 5 — Pacing, Debug Controls & Polish
- Add developer debug controls (Studio-only / admin UI buttons to toggle `1x / 5x / 20x` sim speed or trigger a "coffee rush" event for testing interrupts).
- Add lightweight visual cues above NPCs (subtle state icon or debug toggle) so interesting moments are easy to spot from across the street.

---

## 8. Open Decisions & Defaults to Confirm

To move directly into **Milestone 1**, we can use these sensible defaults unless you want to adjust any of them:

1. **Initial Population Size:** `24` citizens on a `3x3` or `4x4` city block grid (dense enough for bathroom contention and bustling sidewalks, small enough to track individuals easily).
2. **Time Scale:** `1 real second = 1 sim minute` (`24 minutes` per full day), starting at `06:30 AM` on server boot so morning wake-ups and commutes happen immediately.
3. **Friend Sourcing in Multiplayer:** Seed friend NPCs from the first player who joins, plus dynamically hydrate or swap in friends of subsequent players if procedural slots remain.
4. **Building Visual Style for v1:** Open-roof or cutaway-wall procedural buildings (Sims/dollhouse style) so players can actually watch NPCs sleeping, working, and queuing for the bathroom without roofs blocking the view, and walk right inside to talk to them.

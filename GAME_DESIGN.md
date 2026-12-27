# Game Design & Technical Plan: *Relativity* (Working Title)

## 1. High Concept

**Relativity** is a coin-collecting hide-and-seek and tag game set inside procedurally generated, M.C. Escher-inspired architectural labyrinths where **"down" is local, ever-changing, and negotiable**.

Players traverse interconnected chambers, folded stairways, and multi-axis atriums where every surface can serve as someone's floor. Two players can occupy the same room simultaneously while standing at `90°` or `180°` to one another—able to make eye contact across open space, race for suspended coin caches, and yet be several rooms apart in walkable graph distance unless they know how to bend gravity in their favor.

The game is built from the ground up to support both **Solo Mode** (tactical stealth-heist against graph-navigating AI Wardens) and **Group Play** (`2–12` players across asymmetric Hide-and-Seek Tag and small-party Bounty Tag).

---

## 2. Core Design Pillars

1. **"Down" Is Always Negotiable:** There is no privileged global floor. World connectivity rules mathematically prevent staying in a single gravity orientation for long and guarantee loops that return you to the *same room* with a *different down*.
2. **Coins Drive Movement & Risk:** Pure hide-and-seek often stalls when hiders find a static corner. Coins act as spatial bait—pulling runners across exposed Escher bridges, multi-axis keystones, and cooperative vaults while creating audio/visual breadcrumbs for seekers.
3. **Perspective as Stealth & Strategy:** Hiding isn't about crawling into a dark box; it's about *orientation occlusion*—ducking beneath the underside of an inverted staircase that is invisible from `-Y` floor level, or escaping a pursuer within arm's reach by stepping over a `90°` stair-fold.
4. **First-Class Solo & Group Parity:** The same procedural state graph powers human chases in Group Play and deterministic AI perception/pathfinding in Solo Mode.
5. **Headless-Verifiable Procedural Architecture:** All spatial math, procedural generation, connectivity invariants, and match rules live in pure, strict Luau (`src/shared/`) so thousands of seeds can be validated in milliseconds under Lune (`.\scripts\test.ps1`).

---

## 3. Spatial & Gravity Mechanics

### 3.1 Discrete Local Basis + Smooth Transitions

To keep procedural snapping exact and player orientation readable, steady-state room surfaces align to the **6 cardinal gravity vectors**:

- `-Y` (Standard Down), `+Y` (Inverted / Ceiling)
- `-X` (West Wall), `+X` (East Wall)
- `-Z` (North Wall), `+Z` (South Wall)

Each player and AI entity carries an authoritative `GravityFrame` (an orthonormal `CFrame` where `UpVector = -GravityDir`). Room geometries belong to the **24 cube rotations** (the octahedral group), ensuring sockets snap without floating-point drift.

### 3.2 Four Ways Players Re-Negotiate "Down"

1. **Folded Escher Stairways (`90°` Pitch / Roll Connectors):**
   Curved or stepped stair-bridges whose steps incrementally rotate local `GravityDir` across `90°` (e.g., 6 steps of `15°` each). Walking forward up or down a folded stair smoothly rolls or pitches the world around you so a wall seamlessly becomes the floor.
2. **Twist Archways & Mobius Landings (`90°` / `180°` Thresholds):**
   Compact doorway portals and spiral landings that re-index `GravityDir` across a threshold plane, marked with hanging brass plummets that visually point toward the destination's local "down."
3. **Shared Multi-Gravity Atriums ("Relativity Halls"):**
   Large multi-cell rooms (`2×2×2` or `3×2×3` grid cells) where gravity is **history-dependent (sticky to the entrant's plane)** rather than uniform across the room volume. Entering an atrium through an East-wall balcony keeps your `Down = +X` while another player below walks around with `Down = -Y`.
4. **Active "Wall Claim" Leap (Skill Maneuver):**
   Every player has a short-cooldown **Gravity Leap** (`~4s` cooldown): if you jump and bring your feet within capture range (`~4` studs) of an eligible orthogonal walkable surface (marked with textured stone/trim), you can press Jump/Interact mid-air to *negotiate* that surface as your new `Down`. This rewards spatial mastery and prevents getting cornered without turning movement into chaotic zero-G flying.

### 3.3 Roblox Physics & Camera Implementation Notes

Standard Roblox `Humanoid` physics hardcodes global `+Y` uprightness and fights non-vertical floors. Rather than relying on default `Humanoid` floor walking:

- Keep global `Workspace.Gravity` neutralized per character via a counterweight `VectorForce` (`F = m * Workspace.Gravity * +Y + m * LocalGravity * GravityDir`), paired with an `AlignOrientation` aligning the character's root `UpVector` to `-GravityDir`.
- **Input & Camera Continuity:** During a `90°` transition (`~0.28s` quaternion slerp), project the player's pre-transition movement intent tangent onto the new surface plane. Holding `W` up an Escher staircase continues moving forward seamlessly without sudden input reversal.

---

## 4. Procedural World Generation & Connectivity Rules

To guarantee that **"down is an ever-changing, negotiable direction,"** the generator enforces strict topological and geometric invariants rather than simply gluing random rooms together.

### 4.1 Coarse Voxel Grid & Oriented Sockets

- The world occupies a 3D cell grid (e.g., `1 cell = 24×24×24 studs`).
- Each **Room Archetype** declares:
  - Occupied local integer cells (e.g., `1×1×1` Corridor/Node, `1×2×1` Folded Stairwell, `2×2×2` Relativity Atrium, `2×1×2` Cloister).
  - A list of **Oriented Sockets**, where each socket specifies:
    ```text
    Socket = {
        CellOffset: Vector3int16,
        ExitNormal: UnitAxis,   -- Direction leaving the room (+X, -X, +Y, -Y, +Z, -Z)
        LocalDown:  UnitAxis,   -- Must be orthogonal to ExitNormal (4 valid rolls per face!)
        WidthClass: "Door" | "Stair" | "Balcony"
    }
    ```
- Two rooms can connect across adjacent grid cells if `ExitNormal_A == -ExitNormal_B` and their `LocalDown` rules match the connector type (`SameDown` for flat doorways, `Rotated90` for Escher stair-folds, or `Inverted180` for flip-bridges).

### 4.2 The Five Connectivity Invariants

Every generated map is validated against an **Expanded State Graph** `G_state = (V, E)`, where each vertex `v = (RoomId, WalkableDown)` represents a specific walkable gravity plane inside a room, and edges `E` represent traversable transitions (walkways, Escher stairs, and reliable Gravity Leaps).

1. **Invariant 1 — Anti-Monotony Bound (`MaxCoplanarRun <= 2`):**
   No simple path of room transitions may preserve the same `LocalDown` vector for more than **2 consecutive connectors**. By the 2nd doorway/stairway at latest, the layout *must* pitch or roll `LocalDown` by `90°` or `180°`. Walking in any direction forces "down" to keep shifting.
2. **Invariant 2 — Non-Trivial Cycle Holonomy ("Same Room, New Down"):**
   For every Atrium / Hub room `R`, the generator constructs at least one closed cycle in the room graph starting at `(R, Down_1)` and returning to `(R, Down_2)` with `Down_1 ~= Down_2`. You can see a coin on the ceiling of an atrium, leave through a side stairwell, traverse a 3-room Escher loop, and walk right back into that same atrium standing *on* its ceiling.
3. **Invariant 3 — Full 6-Axis Parity:**
   All 6 cardinal gravity directions (`+X, -X, +Y, -Y, +Z, -Z`) must be present as walkable surfaces in every generated world, with each direction accounting for at least `10%` (target `13%–20%`) of total walkable surface nodes so no single axis feels like the "real" floor.
4. **Invariant 4 — Multi-Axis Hub Requirement:**
   Every room of degree `>= 3` (Atriums, Courtyards, Vault Chambers) must simultaneously host walkable paths in **at least 2 (and for central Atriums, at least 3) distinct `LocalDown` vectors**, guaranteeing frequent perpendicular chases and cross-gravity sightlines.
5. **Invariant 5 — Strong Connectivity & Anti-Trap Degree (`OutDegree >= 2`):**
   `G_state` must be **strongly connected** (every `(RoomId, WalkableDown)` surface can reach every other `(RoomId, WalkableDown)` surface), and every vertex in `G_state` must have **at least 2 distinct outgoing transitions** (either two sockets or one socket + one certified Gravity Leap landing) so tag chases never degenerate into inescapable 1-way dead ends.

### 4.3 Generation Pipeline (`src/shared/WorldGenerator.luau`)

```text
Seed
 └─► 1. Anchor Placement: Place 2–4 multi-cell Relativity Atriums separated in 3D space.
 └─► 2. Backbone Spanning Tree: Connect Atriums via A* in 3D cell space using Escher Stair
        modules, enforcing MaxCoplanarRun <= 2 and non-overlapping cell occupancy.
 └─► 3. Holonomy Loop Injection: For each Atrium, route cycles from an open socket on
        gravity axis D1 back to an open socket of the same Atrium on orthogonal axis D2.
 └─► 4. Axis Balancing Pass: Expand underrepresented gravity directions (+/-X, +/-Y, +/-Z)
        with side chambers, cloisters, and flip-landings until 6-axis parity holds.
 └─► 5. Dead-End Elimination: Connect remaining open sockets into micro-loops or add
        balcony Gravity Leap links so every (Room, Down) node has OutDegree >= 2.
 └─► 6. Invariant Audit: Run G_state Tarjan SCC + holonomy + parity checks; deterministically
        re-roll sub-branches if any invariant fails.
```

---

## 5. Core Gameplay Loop: Coins + Hide-and-Seek / Tag

### 5.1 Coin Economy & Push-Your-Luck Risk

Coins aren't passive collectibles—they are the heartbeat of stealth and pursuit:

| Coin / Objective Type | Value | Placement Rule | Tactical Effect |
| :--- | :--- | :--- | :--- |
| **Trail Coins** | `1` | Placed along folded stairs and wall trim | Guides players naturally across gravity transitions; quiet pickup. |
| **Keystone Coins** | `5` | Suspended in mid-air at intersections of two orthogonal paths | Reachable by jumping from either plane; emits a localized chime + brief ripple ring visible to nearby players/AI. |
| **Relativity Vaults** | `15` | Central Atriums; locked behind **2 orthogonal pressure plates** | Requires stepping on two plates with *different* `Down` vectors inside a time window (`12s` in Solo, `4s` sync in Group Co-op). |

**Unbanked Coin Shimmer & Banking Shrines:**
- Carrying unbanked coins increases your **Combo Multiplier** (`+10%` per 5 coins carried), rewarding daring runs.
- However, carrying `10+` unbanked coins gives your character a faint rhythmic **harmonic pulse** and leaves subtle golden footprints on your local floor for `3 seconds`.
- Depositing coins at **Sundial Shrines** (located on exposed multi-axis landings) locks in your score, silences your shimmer, and advances the team/solo **Extraction Quota**.

### 5.2 Hide-and-Seek & Tag Mechanics

- **3D Proximity Tagging:**
  A Seeker tags a Runner when their centers of mass come within `TagRadius` (`5.5` studs) with unobstructed line-of-sight (no solid floor/wall slab between them).
  - *Same-Plane Chase:* Classic movement, juking around pillars, and timing Gravity Leaps.
  - *Orthogonal Edge Ambush:* Where two perpendicular walkways meet at an inner edge, a Seeker running along a wall can tag a Runner on the adjacent floor!
  - *Ceiling Drop / Cross-Plane Intercept:* In shared Relativity Halls, a Seeker on the `+Y` ceiling directly "above" a `-Y` Runner can jump off their ceiling—entering local fall toward `+Y` unless they use **Gravity Leap** mid-air to flip and dive onto the Runner's plane!
- **Perceptual Stealth & Audio-Visual Telegraphing:**
  - **Orientation Rings:** Every character (and AI Warden) displays a subtle compass ring under their feet color-coded to their current gravity axis pair (`±Y` Gold, `±X` Cobalt, `±Z` Crimson), letting you read *which way is down for your pursuer* at a glance across a crowded atrium.
  - **Gravity Echoes:** Sprinting sends soft ripple rings along *your* surface plane; walking or crouching is silent.
  - **Coin Gadgets (In-Match Utility):** Runners can spend `3` unbanked coins to toss a **Decoy Chime** down an orthogonal stairwell (faking a Keystone pickup ping) or trigger a one-time **Polarity Curtain** doorway that flips the next entrant `90°`.

---

## 6. Game Modes (Solo & Group Play)

The match structure adapts dynamically to party size (`1` to `12` players) using the exact same generated room network and coin mechanics.

### 6.1 Solo Mode (`1 Player`)

Solo Mode is a full stealth-parkour heist rather than an empty multiplayer map:

1. **The Clockwork Labyrinth (Standard Solo Heist):**
   - **Goal:** Collect and bank enough coins to reach the **Prism Quota** (e.g., `50` coins), unlocking 2 **Exit Prisms** on opposite gravity axes, then escape before the round timer (`4:00`) expires.
   - **The Threat — Pendulum Wardens (AI Seekers):**
     1–3 autonomous clockwork constructs patrol the `(RoomId, WalkableDown)` state graph `G_state`.
     - *Patrol State:* Wardens follow weighted least-recently-visited paths across `G_state`, prioritizing Atriums and Sundial Shrines.
     - *Investigate State:* Picking up a Keystone Coin, banking at a Shrine, or tossing a Decoy Chime dispatches the nearest Warden via shortest path on `G_state` (measured in *gravity-aware graph distance*, not naive 3D Euclidean distance!).
     - *Pursuit State:* Wardens cast 3D vision cones across open atriums. Importantly, a Warden on the `+X` wall *can* spot you on the `-Y` floor across the atrium—and will immediately Sprint along the fastest `G_state` holonomy route (or take a certified Gravity Leap) to get onto your plane!
   - **Lives / Tag Penalty:** Being tagged by a Warden shatters your *unbanked* coins across nearby planes, teleports you via phase-blink to a distant orthogonal node, and costs 1 of your 3 **Chronometer Hearts** (and escalates Warden patrol speed slightly).
2. **Endless Delve / Daily Seed Run:**
   - Fixed daily seed leaderboard + multi-floor progression: each cleared labyrinth lets you carry banked multipliers into a deeper, denser Escher network (`12 → 18 → 26` rooms) with extra Wardens and higher Vault quotas.

### 6.2 Group Play (`2–12 Players`)

| Mode | Player Count | Rules & Win Conditions |
| :--- | :--- | :--- |
| **Escher Hunt (Prison / Rescue Tag)** | `4–12` (`1–2` Seekers vs. Runners) | Runners get a `15s` head start to scatter across gravity planes and bank coins toward the Team Vault Quota (`4:30` clock). Tagged Runners are placed inside a translucent **Prism Cage** in an Atrium; a free teammate must step on the release plate located on an *orthogonal* gravity face of that Atrium to break them out. Runners win by filling the Vault Quota and escaping (or surviving time); Seekers win by caging all Runners simultaneously. |
| **Relativity Infection** | `5–12` (`1` Alpha Seeker) | Fast party variant: tagged Runners respawn on an orthogonal gravity axis as Seekers. Surviving Runners earn escalating coin multipliers (`2x`, `3x`, `5x`) as more walls fill with Seekers. Individual winners ranked by banked coins + Seeker tags. |
| **Crown & Coin (Bounty Tag)** | `2–4` (Small Group / Duels) | Designed specifically so **2–3 player sessions are tight and replayable**. One player starts with the **Seeker's Crown** (`+15%` speed, enhanced Echo sense, *cannot collect coins*). Uncrowned players race to collect and bank coins. Tagging another player passes the Crown to them and steals `50%` of their *unbanked* coins! First player to bank `75` coins (or highest banked score at `3:30`) wins. |

---

## 7. Readability, Wayfinding & Motion Comfort

Nonuniform gravity games succeed or fail on spatial readability and player comfort. Five concrete guardrails keep *Relativity* intuitive rather than disorienting:

1. **Architectural Axis Motifs:**
   Instead of identical gray corridors, surfaces subtly encode their axis pair via Escher-lithograph material palettes and architectural trim:
   - `±Y` (Vertical Pair): Warm Limestone & Brass (`-Y` warm inlaid tile, `+Y` coffered vaults with walkable ribs).
   - `±X` (East/West Pair): Slate Blue & Silver astrolabe trim.
   - `±Z` (North/South Pair): Terracotta & Copper arches.
2. **Passive Gravity Tell-Tales:**
   Every room zone includes hanging plumb-bobs, softly drifting dust motes, or trickling sand/light-threads falling along *that zone's* local `GravityDir` so players intuitively read local gravity before stepping onto a threshold.
3. **Horizon-Preserving Camera Slerp:**
   Camera rotation uses smooth quaternion interpolation (`0.25s–0.35s`) with roll stabilization, plus a user toggle in settings:
   - *Smooth Flow* (default `0.30s` ease-in-out)
   - *Crisp Snap* (`0.12s` fast snap with subtle vignette for motion-sensitive players)
4. **Landmarks in Every Atrium:**
   Each multi-cell Atrium features an asymmetric centerpiece sculpture (e.g., Giant Astrolabe, Impossible Tribar, Hanging Sundial, Spiral Belltower) whose top, base, and arms look distinct from all 6 directions.
5. **No Blind Drop Traps:**
   All interior voids inside Atriums have deterministic wrap/catch rules: falling past an Atrium's bounding center without claiming a wall smoothly captures you onto the opposing face with brief landing recovery (no frustrating infinite void deaths).

---

## 8. Repository Architecture (`--!strict` Luau + Rojo + Lune)

Following [`AGENTS.md`](./AGENTS.md), core math, procedural generation, AI graph search, and match state machines live in `src/shared/` with **zero Roblox service dependencies** so Lune unit tests verify invariants headlessly.

```text
src/
├── shared/
│   ├── Types.luau              # Strict shared type definitions (UnitAxis, GravityFrame, RoomNode, MatchConfig)
│   ├── GravityMath.luau        # 6-axis basis math, 24 cube rotations, input-tangent projection, slerp helpers
│   ├── RoomArchetypes.luau     # Pure data catalog of room shapes, grid cells, sockets, coin anchors, leap edges
│   ├── StateGraph.luau         # (RoomId, UnitAxis) directed graph, Tarjan SCC, holonomy detector, A*/BFS search
│   ├── WorldGenerator.luau     # Seeded procedural room placement, holonomy loop builder, 5-invariant auditor
│   ├── WardenBrain.luau        # Pure deterministic AI state machine (Patrol / Investigate / Pursue on StateGraph)
│   └── MatchRules.luau         # Pure coin banking, multiplier, tag validation, Solo/Hunt/Infection/Crown rules
├── server/
│   ├── init.server.luau        # Server bootstrap & round lifecycle orchestrator
│   ├── WorldBuilder.luau       # Instantiates Roblox Parts/Models & prompts from WorldGenerator data
│   ├── MatchService.luau       # Authoritative player states, tag distance + LOS verification, coin replication
│   └── WardenService.luau      # Drives Solo Mode AI Warden rigs using WardenBrain decisions
└── client/
    ├── init.client.luau        # Client bootstrap
    ├── GravityController.luau  # VectorForce + AlignOrientation movement, stair transitions, Gravity Leap input
    ├── EscherCamera.luau       # Quaternion camera horizon tracking, comfort settings, FOV feedback
    ├── PerceptionFX.luau       # Orientation foot-rings, Gravity Echo ripples, coin shimmer, Decoy Chimes
    └── HudController.luau      # Coin counter, unbanked risk meter, mode timer, mode/lobby selector
```

### Headless Lune Test Suite (`tests/`)

- `tests/gravity_math.spec.luau`: Verifies closure of the 24 cube rotations, socket compatibility symmetry, and tangent continuity across `90°` transitions.
- `tests/world_generator.spec.luau`: Runs `WorldGenerator.generate(seed)` across `200` deterministic seeds and asserts:
  1. Zero 3D grid cell collisions.
  2. `MaxCoplanarRun <= 2` across all room transitions.
  3. At least one non-trivial holonomy cycle (`Down_1 ~= Down_2`) per Atrium.
  4. All 6 gravity directions present within target percentage bounds.
  5. `G_state` is strongly connected (`1` SCC) and every `(Room, Down)` surface has `OutDegree >= 2`.
- `tests/match_and_warden.spec.luau`: Simulates Solo Mode Warden sound/sight pursuit on `G_state` and tests coin banking, Crown passing, and Prism Cage rescue transitions.

---

## 9. Phased Implementation Roadmap

Each milestone ends with `.\scripts\check.ps1`, `.\scripts\test.ps1`, `.\scripts\build.ps1`, a Studio playtest callout, and a clean Git checkpoint commit.

### Milestone 1 — Gravity Math & Escher Movement Prototype
- Implement `GravityMath.luau` + Lune tests for 24-orientation transforms and input projection.
- Build `GravityController.luau` and `EscherCamera.luau` on a small hardcoded 2-room + folded-stair test gym.
- **Studio Playtest Gate:** Confirm walking up/down `90°` Escher stairs while holding `W` feels effortless, jumping works along local `UpVector`, and `Gravity Leap` onto an orthogonal wall feels responsive and comfortable.

### Milestone 2 — Procedural World Generator & Connectivity Solver
- Implement `RoomArchetypes.luau` (`8–10` core archetypes: Relativity Atrium, Folded Stairwell, Double-Helix Landing, Twist Archway, Cloister Balcony, Vault Chamber, Cross-Axis Bridge, Sundial Shrine Node).
- Implement `StateGraph.luau` and `WorldGenerator.luau` enforcing all 5 connectivity invariants + Lune property tests over 200 seeds.
- Implement `WorldBuilder.luau` to render generated worlds in Roblox with axis-coded materials and hanging gravity plummets.

### Milestone 3 — Coin Economy, Shrines & Perception Telegraphing
- Add Trail Coins, Keystone Coins, Sundial Banking Shrines, and 2-axis Relativity Vaults.
- Build client HUD (banked vs. unbanked coins, combo multiplier) and `PerceptionFX` (orientation rings, unbanked coin shimmer, Keystone ripple pings).

### Milestone 4 — Group Play Modes (Escher Hunt, Infection & 2–4p Crown Tag)
- Implement `MatchRules.luau` and `MatchService.luau` with authoritative 3D tag checks, Prism Cage rescue plates, and automatic mode selection/voting for `2–12` players.
- Add runner coin gadgets (Decoy Chime, Polarity Curtain).

### Milestone 5 — Solo Mode & Clockwork Wardens
- Implement `WardenBrain.luau` (graph patrol, sound-ping investigation, cross-atrium 3D line-of-sight pursuit) + `WardenService.luau` visual constructs.
- Wire Solo Extraction loop (Chronometer Hearts, Exit Prisms, Daily Seed / Endless Delve option).

### Milestone 6 — Comfort, Audio Spatialization & Visual Polish
- Add Escher architectural detailing, comfort settings (`Smooth Flow` vs. `Crisp Snap`), spatialized 3D audio cues, and lobby tutorial room teaching folded stairs + Gravity Leap in under 30 seconds.

---

## 10. Finalized Design Decisions

1. **Movement Feel — Architecture-First + Tactical Gravity Leap (`4.0s` Cooldown):**
   Players primarily re-negotiate "down" via architectural folded Escher staircases, twist thresholds, and history-dependent Multi-Gravity Atriums, paired with a `4.0s` cooldown **Gravity Leap** (`Q` or mid-air `Space`) to claim nearby orthogonal walkable surfaces.
2. **Visual & Thematic Tone — Surreal Lithograph / Clockwork Stone:**
   Warm ivory limestone (`±Y`), slate-blue astrolabe masonry (`±X`), terracotta-and-copper arches (`±Z`), hanging plumb-bob lanterns with local-gravity drifting dust motes, asymmetric Atrium landmarks (*Astrolabe*, *Tribar*, *Sundial*, *Belltower*), and bronze-and-neon **Pendulum Wardens**.
3. **Dynamic Mode Scaling & Flagship Defaults:**
   - `1 Player` -> **Solo Heist (The Clockwork Labyrinth)** against graph-navigating Pendulum Wardens, with floor-by-floor Endless Delve escalation.
   - `2–3 Players` -> **Crown & Coin (Bounty Tag)** for immediate small-party chase and unbanked coin theft.
   - `4+ Players` -> **Escher Hunt (Prison / Rescue Tag)** with orthogonal Prism Cage rescues (plus instant HUD switching to **Relativity Infection**, **Crown & Coin**, or **Solo Heist**).

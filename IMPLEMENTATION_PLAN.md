# Orthogonal Slice Platformer — Implementation Plan

> Based on [`idea.md`](./idea.md) and tailored to the architecture, strict typing, and headless verification standards in [`AGENTS.md`](./AGENTS.md).

---

## 1. Vision & Core Invariants

The game is a Mario-style side-scrolling platformer embedded inside a shared 3D coordinate lattice of **intersecting orthogonal 1D levels ("slices")**:

1. **Constrained 2D Play, 2D Global Topology, 3D Shared Space:** At any playable moment, the player is locked to a single vertical plane—either an East/West slice `H(gz)` or a North/South slice `V(gx)`—moving along one horizontal axis and jumping vertically.
2. **Flags Are Coordinate-System Intersections:** A flag at grid coordinate `(gx, gz)` exists simultaneously in `H(gz)` and `V(gx)`. Activating it switches the player's active slice without teleporting them in 3D space.
3. **Frame Membership Determines Physical Jurisdiction:** Every entity has a **Global 3D Position** and an **Authoritative Slice Membership (`SliceId`)**. Entities only collide and interact if they share the same `SliceId`. Two entities occupying the exact same 3D coordinates in orthogonal slices pass harmlessly through one another.
4. **Clean 2D View + Magical 3D Cinematic Transitions:** During normal platforming, only the active slice (and shared intersection flags) is visible. Activating a flag freezes player control—**while keeping the entire world simulation running**—pulls the camera back to reveal nearby populated orthogonal slices in 3D, orbits 90° around the flagpole, collapses non-destination slices back to invisible, and resumes 2D play.
5. **Three-Tier Enemy Ecology:** Slice-bound enemies patrol locally; flag-traversing predators (`Hunter`, `Dimensional Koopa`) and autonomous roamers (`Wanderer`, `Guardian`) navigate the same intersection graph as the player—capable of pursuing through flags or taking orthogonal shortcuts to intercept the player ahead.

---

## 2. Coordinate System & Mathematical Model

To avoid axis ambiguity between `idea.md`'s 2D `(x, y)` plane notation and Roblox's `Y`-up 3D world space, the codebase will standardize on:

| Concept | Symbol / Type | Description |
| :--- | :--- | :--- |
| **Tile Scale** | `TILE_SIZE = 4` studs | Base grid unit (classic platformer block scale; player hitbox ~`2.8 x 5.2` studs). |
| **Topological Grid** | `(gx: number, gz: number)` | Integer horizontal plane coordinates (`gx` = East/West, `gz` = North/South). |
| **Vertical Height** | `y: number` (tiles or studs) | Local platforming elevation (`Y`-up in Roblox `Workspace`). |
| **Slice Axis** | `SliceAxis = "X" \| "Z"` | `"X"` travels East/West (`H` slices); `"Z"` travels North/South (`V` slices). |
| **Slice Identifier** | `SliceId = { axis: SliceAxis, index: number }` | `H(gz)` -> `{ axis = "X", index = gz }`<br>`V(gx)` -> `{ axis = "Z", index = gx }` |
| **Local Slice Position** | `(s: number, y: number)` | `s` = 1D progress along the slice (`gx` when `axis == "X"`, `gz` when `axis == "Z"`). |
| **Intersection Point** | `IntersectionId = { gx: number, gz: number }` | Connects `{ axis = "X", index = gz }` at `s = gx` with `{ axis = "Z", index = gx }` at `s = gz`. |

### Local-to-Global 3D Mapping (`Coordinates.luau`)

- For `SliceId = { axis = "X", index = gz }` at local `(s, y)`:
  $$\text{WorldPos} = (s \cdot \text{TILE\_SIZE},\; y \cdot \text{TILE\_SIZE},\; gz \cdot \text{TILE\_SIZE})$$
- For `SliceId = { axis = "Z", index = gx }` at local `(s, y)`:
  $$\text{WorldPos} = (gx \cdot \text{TILE\_SIZE},\; y \cdot \text{TILE\_SIZE},\; s \cdot \text{TILE\_SIZE})$$

At an intersection `(gx, gz)` with elevation `y`, **both formulas yield the exact same 3D world point**, ensuring seamless camera orbits and zero positional snapping during flag transitions.

---

## 3. Deterministic Procedural Generation & Intersection Compatibility

### 3.1 Pure Deterministic PRNG (`SeedHash.luau`)
- Implement a pure Luau 32-bit integer hash (`bit32`-based SplitMix32 / Murmur3 mixer) keyed by `(worldSeed, domainSalt, a, b, c)`.
- Avoid `math.random` global state so chunk generation order never alters output and every generator test runs identically in Lune and Roblox.

### 3.2 Intersection-First Compatibility (`IntersectionRules.luau`)
Because `H(gz)` and `V(gx)` must be generatable independently on an effectively infinite plane while meeting cleanly at `(gx, gz)`, **intersections are defined by a pure O(1) coordinate function** before any slice terrain is generated:

1. **Candidate Lattice & Sparsity:**
   - Candidate intersection slots occur on a base lattice stride (e.g., every `STRIDE = 16` tiles, with bounded deterministic jitter or variable spacing per cell if aligned, or fixed lattice `gx = ix * STRIDE, gz = iz * STRIDE` so intersections always align orthogonally!).
   - *Crucial geometric insight:* For `H(gz)` and `V(gx)` to intersect frequently, active slices must share a discrete index grid. Using a **Lattice Index** `(ix, iz)` mapped to tile coordinates `gx = ix * LATTICE_SPACING` (e.g., `24` tiles = `96` studs between candidate intersections) guarantees that orthogonal slices cross at regular candidate junctions rather than missing each other across arbitrary integers.
2. **Intersection Presence & Canonical Elevation:**
   - `IntersectionRules.getAt(worldSeed, ix, iz) -> IntersectionSpec?`
   - Origin `(0, 0)` always has a starter intersection at `groundY = 2`.
   - For any `(ix, iz)`, deterministic hashing decides:
     - `exists: boolean` (e.g., ~65–75% presence density, with guaranteed minimum density rules so slices don't degenerate into endless empty corridors).
     - `groundY: number` (canonical integer tile height of the flagpole base, smoothly correlated via low-frequency 2D integer value noise over `(ix, iz)` so neighboring intersections don't differ by impossible cliff heights).
     - `padHalfWidth: number` (e.g., `2` tiles = 5-tile flat safety apron around the flagpole on *both* `X` and `Z` axes so neither slice ever spawns a pit or wall overlapping the flag).

### 3.3 Span-Based Slice Generation (`SliceGenerator.luau`)
Each slice `H(iz)` or `V(ix)` is generated lazily in **spans** between consecutive lattice indices `[k, k + 1]`:

1. Query `IntersectionRules.getAt` at the left/south endpoint `k` and right/north endpoint `k + 1` to obtain pinned endpoint elevations and flat flag pads (if flags exist there).
2. Deterministically select a **Span Archetype** from `(worldSeed, axis, sliceIndex, k)`:
   - **Standard Platforming Span:** Ground, jumpable gaps, stepped platforms, coin arcs, question/brick blocks, and slice-bound enemy spawn markers.
   - **Elevated / Multi-Tier Span:** High and low routes within the same 2D slice.
   - **Topological Barrier Span (~15–20% away from origin):** An intentionally unjumpable sheer monolith, locked gate wall, or over-wide chasm placed *between* two valid flags. The player cannot cross this span directly in 1D and must route around it via orthogonal slices!
3. **Topological Reachability Guarantee:**
   - Use a deterministic **Spanning-Tree Invariant** on the `(ix, iz)` lattice (e.g., deterministic Maze/Percolation rule where every node `(ix, iz)` guarantees at least one open East/North spanning edge plus high-probability extra cycle edges).
   - This mathematically guarantees the infinite world remains connected around topological barriers while naturally creating Metroidvania-like detours and shortcuts.

---

## 4. Physics, Movement & Frame Isolation Architecture

### Decision: Pure-Luau 2D Kinematic Platformer Stepper (`src/shared/physics/`)
Rather than using Roblox's 3D `Humanoid` physics constrained with `PlaneConstraint` and `CollisionGroups`, all gameplay physics and collisions will be driven by a **pure, deterministic 2D AABB kinematic stepper in `src/shared/`**, rendered via anchored/motor-driven visual models in `Workspace`:

| Criterion | Roblox `Humanoid` + `CollisionGroups` | Pure-Luau 2D Kinematic Stepper (Chosen) |
| :--- | :--- | :--- |
| **Slice Isolation Limit** | Roblox hard-caps `CollisionGroups` at **32 total** per place, breaking when >30 slices load. | **Unlimited slices** — collisions filter by `entityA.sliceId == entityB.sliceId` in code. |
| **Platformer Feel** | Floaty 3D humanoid inertia; awkward ledge snagging at orthogonal part intersections. | Crisp Mario-grade tuning: coyote time, jump buffer, variable jump cut, apex gravity boost. |
| **Headless Lune Testing** | Untestable outside Roblox Engine. | **100% testable in Lune** (`.\scripts\test.ps1`) — jump arcs, stomps, shells, and transitions run headlessly at 10,000+ ticks/sec. |
| **Frozen-Player Transitions** | Must fight `Humanoid` states and physics ownership. | Clean state switch: freeze player input/kinematics while `WorldSimulation.step(dt)` keeps ticking all enemies. |

### Core Mechanics in `PlatformerPhysics.luau`
- **Player Kinematics:** Horizontal acceleration, ground/air friction, skid turnaround acceleration, variable jump hold + early release cut, terminal fall velocity, `100ms` coyote time, `120ms` jump buffer.
- **Tile Collision:** Broadphase grid lookup against `SliceChunk` tilemap (`Solid`, `OneWayPlatform`, `Hazard`, `BreakableBlock`, `Coin`).
- **Flag Interaction Rule (Voluntary vs. Forced):**
  - Because levels contain multiple flags and topological puzzles require choosing *whether* to turn at a flag or continue past it, **walking past a flag does not forcibly rotate the player**.
  - Overlapping a flag displays a crisp contextual prompt (`[W / ↑]` or interact button) to trigger the orthogonal switch, with a short cooldown after completing a transition.
- **Entity-vs-Entity Interactions (Same `SliceId` Only):**
  - Top-down overlap while descending (`vy <= 0` above enemy midpoint) -> **Stomp** (bounce player upward; defeat Goomba or toggle Koopa into idle/sliding Shell).
  - Lateral/bottom overlap -> **Damage / Knockback** (respecting post-transition & post-hit invulnerability grace windows).
  - Sliding Shell collides with same-slice enemies -> defeats them along that 1D line (and continues sliding during 3D camera transitions!).

---

## 5. Visibility & The 5-Beat Cinematic Flag Transition

### 5.1 Clean 2D Framing During Normal Play (`CameraController.luau` & `VisibilityController.luau`)
- **Quasi-Orthographic Side-On Camera:**
  - Roblox `Camera` uses a narrow Field of View (`FOV = 18°–22°`) positioned far back along the slice normal (`~95–115` studs perpendicular to the active plane).
  - This eliminates perspective foreshortening at screen edges so normal gameplay reads like a clean 2D Super Mario Bros. plane, while keeping true 3D projection ready to widen smoothly during transitions.
- **Strict Non-Active Slice Hiding:**
  - During `Play2D` state, only geometry and entities belonging to `player.activeSliceId` are visible (`Transparency = 0`).
  - **Exception:** Intersection flagpoles on the active slice remain visible (with a subtle perpendicular crossbar / base marker hinting that an orthogonal slice crosses here).
  - All other loaded slices and their enemies remain completely invisible (`Transparency = 1` / pooled hidden state), preserving visual clarity and making the 3D reveal genuinely surprising.

### 5.2 The 5-Beat Transition Sequence (`TransitionController.luau`)
Total duration: **~1.8 to 2.4 seconds** (tunable via `TransitionConfig.luau`), driven by a timeline state machine while **background world simulation continues at 1x real time**:

```mermaid
stateDiagram-v2
    [*] --> Play2D
    Play2D --> Beat1_Activate : Player presses Up/Interact at Flag (ix, iz)
    Beat1_Activate --> Beat2_Reveal : Lock player at flag X/Z; simulation keeps running (0.15s)
    Beat2_Reveal --> Beat3_Orbit90 : Dolly camera out, widen FOV to 48 deg, fade in nearby slices & enemies (0.40s)
    Beat3_Orbit90 --> Beat4_Collapse : Orbit camera 90 deg around flagpole pivot; both worlds live in 3D (0.90s)
    Beat4_Collapse --> Beat5_Resume : Settle into narrow-FOV side-on view; fade out all non-destination slices (0.40s)
    Beat5_Resume --> Play2D : Commit new SliceId, grant 0.6s arrival grace, unlock controls
```

- **Depth-Graded Reveal Styling:** During Beats 2–4, the old slice and destination slice render at full opacity (`0.0` transparency), while neighboring parallel/orthogonal slices within the reveal bubble (`±2` lattice steps) fade in at subtle atmospheric opacity (`0.25–0.55` transparency + distance fog/tint) so the 3D lattice looks rich and alive without visual clutter.
- **Live Tactical Intelligence:** Because `WorldSimulation` never pauses during Beats 1–4, sliding shells continue streaking toward the horizon, Goombas keep marching on perpendicular bridges, and Hunters visibly round intersections toward the player.

---

## 6. Three-Tier Enemy Ecology & Graph Pursuit AI

### 6.1 Dual-Identity Entity Record (`EntityTypes.luau`)
Every dynamic entity maintains:
- `id: number` (persistent across slice transitions)
- `archetype: "Goomba" | "LocalKoopa" | "Shell" | "DimensionalKoopa" | "Hunter" | "Wanderer" | "Guardian"`
- `sliceId: SliceId` (authoritative physical frame)
- `s: number, y: number, vs: number, vy: number` (local 2D kinematics within `sliceId`)
- `worldPos: Vector3` (derived via `Coordinates.toWorld(sliceId, s, y)`)
- `navState: EnemyNavState` (current patrol bounds, target intersection `(ix, iz)`, planned graph route, transition cooldown)

### 6.2 Navigation Policies (`EnemyAI.luau` & `NavigationGraph.luau`)

| Tier | Enemy Archetype | Slice Mobility | AI & Graph Policy |
| :--- | :--- | :--- | :--- |
| **1. Slice-Bound** | `Goomba` | Locked to home `SliceId` | Walks 1D direction; reverses at solid walls (walks off ledges); ignores flags. |
| **1. Slice-Bound** | `LocalKoopa` / `Shell` | Locked to home `SliceId` | Patrols platforms (reverses at ledges); stomped into `Shell` that slides at high speed along home slice, knocking out same-slice foes. |
| **2. Flag-Traversing** | `DimensionalKoopa` | Switches at flags | Patrols current slice; upon reaching an intersection flag (off cooldown), rolls deterministic chance to pivot 90° into the orthogonal slice. |
| **2. Flag-Traversing** | `Hunter` | Pursuer & Interceptor | Queries `NavigationGraph` (BFS / Dijkstra over active lattice intersections, skipping `Barrier` spans!). Follows player through flags **or** routes around obstacles/parallel slices to emerge from a flag *ahead* of the player's travel vector. |
| **3. Interdimensional** | `Wanderer` | Autonomous Roamer | Picks weighted random Multi-Hop walks across connected intersections independently of the player; can enter/exit the player's slice unannounced. |
| **3. Interdimensional** | `Guardian` | Circuit Sentinel | Patrols a deterministic closed 4-intersection loop (`H(iz1) -> V(ix2) -> H(iz2) -> V(ix1)`), guarding high-value reward pockets. |

### 6.3 Fair Emergence Telegraphing
When an enemy in an orthogonal slice reaches a flag intersection that borders the player's **currently active slice** and initiates a switch *into* the player's slice:
- Trigger a **`0.75s` Flag Emergence Telegraph** before the enemy becomes active in the player's frame: the flagpole banner ripples/glows with the enemy's threat color (e.g., crimson pulse for `Hunter`, amber for `Wanderer`) and plays a distinct spatial chime.
- This turns orthogonal ambushes and shortcut interceptions into fair, readable, adrenaline-inducing moments rather than cheap zero-frame collisions.

### 6.4 Active Neighborhood Simulation Bubble (`WorldSimulation.luau`)
- Rather than simulating infinite space, maintain an **Active Neighborhood** centered on the player's nearest lattice coordinate `(ix, iz)` with radius `R = 3` lattice units (covering active slice spans + orthogonal crossing spans + 1-to-2 hop parallel shortcut spans).
- Spans entering the bubble hydrate deterministically from `(worldSeed, SliceId, spanIndex)` combined with a session **Delta State Cache** (remembering collected coins, defeated enemies, and persistent flag-traversing entities that moved across slices).

---

## 7. Repository & Module Layout

All pure game rules, procedural generation, graph pathfinding, and 2D physics live in `src/shared/` (`--!strict`, zero `game:GetService` calls) so Lune can test the entire game simulation headlessly.

```text
src/
├── shared/
│   ├── Config.luau                 # Tile size, physics constants, camera & transition timings
│   ├── Types.luau                  # Strict shared types (SliceId, IntersectionSpec, Entity, SpanData)
│   ├── math/
│   │   ├── Coordinates.luau        # (SliceId, s, y) <-> (gx, y, gz) <-> Roblox Vector3 conversions
│   │   └── SeedHash.luau           # Pure bit32 deterministic hashing & PRNG streams
│   ├── world/
│   │   ├── IntersectionRules.luau  # O(1) intersection existence, canonical groundY, spanning-tree rules
│   │   ├── SliceGenerator.luau     # Deterministic chunk/span terrain, coins, barriers & enemy spawns
│   │   └── NavigationGraph.luau    # Intersection graph builder, BFS reachability & Hunter shortcut A*
│   ├── physics/
│   │   ├── AABB.luau               # Pure 2D swept/discrete AABB helpers
│   │   └── PlatformerPhysics.luau  # Player & entity 2D kinematics, tile collisions, stomps, shells
│   └── sim/
│       ├── EnemyAI.luau            # 3-tier enemy behaviors & flag-crossing state machines
│       └── WorldSimulation.luau    # Authoritative tick loop, active neighborhood bubble, flag switches
├── server/
│   ├── init.server.luau            # Bootstraps session seed, disables default CharacterAutoLoads, binds remotes
│   └── GameServer.luau             # Hosts authoritative WorldSimulation (or validates single-player state)
└── client/
    ├── init.client.luau            # Client entry point & render loop binding
    ├── InputController.luau        # Keyboard / Gamepad / Touch platformer & flag-interact inputs
    ├── CameraController.luau       # Narrow-FOV 2D side-on camera + 3D pull-back & 90° orbit rig
    ├── TransitionController.luau   # 5-beat cinematic flag transition timeline & state coordinator
    ├── SliceRenderer.luau          # Part pooling, Workspace geometry hydration, entity visual models
    ├── VisibilityController.luau   # Strict active-slice isolation vs. depth-graded 3D reveal fading
    └── HudController.luau          # Coordinates readout (e.g. H(0) -> V(24)), coins, health, flag prompt
tests/
├── run.luau                        # Lune test runner entry point
├── coordinates_test.luau           # Orthogonal intersection 3D equivalence & round-trip tests
├── generation_test.luau            # H(iz)/V(ix) intersection groundY compatibility & barrier bypass BFS
├── physics_test.luau               # Jump arcs, coyote time, tile collisions, frame-isolated non-collision
└── enemy_graph_test.luau           # Goomba patrol, sliding shell persistence, Hunter shortcut interception
```

> [!NOTE]
> **Cross-Runtime `require` Convention:** `src/shared/` modules will use Luau relative string requires (`require("./Types")`, `require("../math/Coordinates")`) verified in Milestone 1 against all four tools (`lune`, `luau-lsp --platform=roblox`, `selene`, and Rojo/Roblox Studio) so no runtime shims are needed.
>
> **Simulation Authority Model (Single-Player Focused MVP):** For responsive Mario-tight platforming and zero-latency 90° cinematic camera synchronization, the client steps `WorldSimulation` locally at `60/120 Hz` (seeded by the server via `ReplicatedStorage`), while `Server` manages session lifecycle, seed initialization, and optional score/checkpoint persistence. Because `WorldSimulation` is pure shared code, moving to server-authoritative multiplayer later only requires running `WorldSimulation` on `GameServer` and replicating entity snapshots per client `SliceId`.

---

## 8. Phased Implementation Milestones

Each milestone ends with full verification (`.\scripts\check.ps1`, `.\scripts\test.ps1`, `.\scripts\build.ps1`), Studio playtest sign-off notes, and an atomic Git checkpoint commit.

### Milestone 1 — Foundation: Coordinate Lattice, Seed Hashing & Rojo Setup
- **Scope:**
  - Verify cross-tool relative `require` compatibility across `lune`, `luau-lsp`, `selene`, and Rojo; update `selene.toml` / `.luaurc` / `default.project.json` (`Workspace` gravity/lighting defaults, `CharacterAutoLoads = false`) if needed.
  - Implement `Types.luau`, `Config.luau`, `SeedHash.luau`, and `Coordinates.luau` (pure 3D tuple math so Lune doesn't depend on Roblox `Vector3` globals, with thin `Vector3` adapters at the client/server boundary).
- **Lune Tests:** Determinism across repeated seed hashes; exact 3D coordinate equality at `(gx, gz)` when queried from `H(gz)` vs. `V(gx)`; axis tangent/normal unit vectors for all 4 camera orientations.
- **Verification & Checkpoint:** `check.ps1` + `test.ps1` + `build.ps1` -> commit `feat(core): add orthogonal slice coordinate math and deterministic seed hashing`.

### Milestone 2 — Procedural World & Intersection-Compatible Slice Generation
- **Scope:**
  - Implement `IntersectionRules.luau` (lattice junctions, canonical `groundY`, spanning-tree connectivity rules).
  - Implement `SliceGenerator.luau` producing `SpanData` tilemaps for `H(iz)` and `V(ix)`, including flat flag pads, jumpable gaps, multi-tier platforms, coins, and `Barrier` spans.
  - Implement `NavigationGraph.luau` to query traversable edges between intersections.
- **Lune Tests:**
  - Verify across 500+ random `(ix, iz)` intersections that `H(iz)` and `V(ix)` always produce identical ground height and clear air above every shared flag.
  - Run graph BFS from `(0, 0)` across a `15 x 15` lattice for multiple seeds to prove topological barriers never create unreachable softlocked islands around the spawn graph.
- **Verification & Checkpoint:** `check.ps1` + `test.ps1` + `build.ps1` -> commit `feat(world): implement intersection-compatible procedural slice generator`.

### Milestone 3 — Pure 2D Kinematic Platformer & Single-Slice Studio Playable
- **Scope:**
  - Implement `AABB.luau` and `PlatformerPhysics.luau` (variable jump, coyote time, jump buffer, solid & one-way tiles, coins, pit respawn).
  - Implement `SliceRenderer.luau`, `InputController.luau`, and narrow-FOV 2D `CameraController.luau` so the player can run and jump cleanly along starting slice `H(0)` in Roblox Studio.
- **Lune Tests:** Headless physics tests covering ground movement, variable jump height (tap vs. hold), coyote-time jump success, solid wall stopping, and one-way platform drop/land.
- **Studio Playtest Focus:** Jump snappiness, run acceleration/skid feel, narrow-FOV camera tracking smoothness, block proportions.
- **Verification & Checkpoint:** `check.ps1` + `test.ps1` + `build.ps1` -> commit `feat(gameplay): add kinematic 2D platforming physics and active slice renderer`.

### Milestone 4 — Orthogonal Slice Switching & 5-Beat Cinematic Transition
- **Scope:**
  - Load active neighborhood slices (`H` and `V` spans around player) via `SliceRenderer` part pooling.
  - Implement `VisibilityController.luau` (hiding all non-active slices during 2D play; keeping shared intersection flags visible with `[W / ↑]` prompt).
  - Implement `TransitionController.luau` executing the 5-beat cinematic sequence (player freeze, camera pullback + FOV widen + orthogonal world fade-in, 90° orbit around flagpole, fade-out collapse to new 2D plane, control resume with orientation flip handling).
- **Lune Tests:** State transitions at intersection coordinates; preservation of exact 3D `(x, y, z)` across `H(iz) <-> V(ix)` switches; input-direction mapping across all 90° camera orientations so "Right" on screen always moves rightward relative to the camera's current facing!
- **Studio Playtest Focus:** **Core magic moment check** — camera pullback depth, 90° orbit easing curve, readability of surrounding slices during reveal, crispness of collapse back into clean 2D, intuitive left/right screen-relative controls after rotating 90°, 180°, 270°, and 360°.
- **Verification & Checkpoint:** `check.ps1` + `test.ps1` + `build.ps1` -> commit `feat(transition): add 5-beat 3D camera reveal and orthogonal slice switching`.

### Milestone 5 — Frame-Isolated Slice-Bound Enemies (`Goomba`, `LocalKoopa`, `Shell`)
- **Scope:**
  - Implement `WorldSimulation.luau` active neighborhood entity loop and `EnemyAI.luau` Tier-1 behaviors (`Goomba`, `LocalKoopa`, high-speed `Shell`).
  - Enforce strict `SliceId` collision filtering (`player` and `Shell` only hit entities in the exact same `SliceId`).
  - Keep `WorldSimulation` ticking continuously during `TransitionController` Beats 1–4; render enemy visuals fading in/out with their home slice's visibility layer.
- **Lune Tests:**
  - Stomp vs. side-hit damage resolution.
  - **Frame Jurisdiction Proof:** Place a player in `V(0)` and a sliding `Shell` in `H(0)` passing through the exact same 3D intersection `(0, y, 0)` on the same tick — assert **zero collision** because `sliceId` differs.
  - Assert non-active slice enemies continue advancing `s` while player is in `FrozenForTransition`.
- **Studio Playtest Focus:** Triggering a flag while a Koopa shell slides toward the player and watching its trajectory flatten into the background horizon during the 90° orbit.
- **Verification & Checkpoint:** `check.ps1` + `test.ps1` + `build.ps1` -> commit `feat(enemies): add frame-isolated slice enemies and live transition simulation`.

### Milestone 6 — Flag-Traversing Predators, Wanderers & Shortcut Interception
- **Scope:**
  - Implement Tier-2 (`DimensionalKoopa`, `Hunter`) and Tier-3 (`Wanderer`, `Guardian`) graph navigation in `EnemyAI.luau` using `NavigationGraph.luau`.
  - Implement `Hunter` pursuit + orthogonal shortcut routing (detecting when a parallel orthogonal route reaches a flag ahead of the player's current slice vector faster or bypasses a barrier).
  - Add the **`0.75s` Flag Emergence Telegraph** (banner glow/ripple + warning indicator) whenever a cross-slice enemy transitions into the player's active slice, plus `0.6s` post-transition arrival grace for the player.
- **Lune Tests:**
  - `Hunter` follows player across an `H(0) -> V(1)` flag switch and updates its `sliceId` upon reaching the intersection.
  - **Shortcut Interception Test:** Construct a topological barrier or parallel shortcut scenario; assert `Hunter` selects the orthogonal bypass path `H(0) -> V(0) -> H(1) -> V(1)` and emerges at `(1, 1)` ahead of target.
  - `Wanderer` and `Guardian` preserve persistent entity IDs and valid slice coordinates across 1,000+ simulation steps.
- **Studio Playtest Focus:** Watching background Wanderers cross distant intersections during a 3D reveal; escaping a `Hunter` through a flag only to watch it enter the intersection and turn toward the camera during the orbit; fairness of emergence telegraphs.
- **Verification & Checkpoint:** `check.ps1` + `test.ps1` + `build.ps1` -> commit `feat(ai): implement flag-traversing hunters, wanderers, and graph shortcuts`.

### Milestone 7 — HUD, Topological Goal Loop & Polish
- **Scope:**
  - Build `HudController.luau`: clean retro-inspired HUD showing active slice coordinate (`H(0)` / `V(1)`), grid compass/visited-intersection minimap node widget, coins/score, health/hearts, and flag prompt.
  - Add exploration progression hooks (e.g., distance/depth milestones or Beacon Towers at landmark coordinates `(ix, iz)` requiring topological detours around barriers to reach).
  - Visual & audio feedback pass: distinct color palettes/tint subtly differentiating East/West (`H`) vs. North/South (`V`) slice masonry, stomp bounce squash-and-stretch, flag activation sound cues.
- **Lune Tests:** Score/coin delta persistence across chunk unload/reload within session; respawn at last visited intersection preserving world delta state.
- **Studio Playtest Focus:** End-to-end 10-minute exploration session testing topological puzzle readability, visual distinction between `H` and `V` slices, and steady 60+ FPS frame pacing during 3D reveals.
- **Verification & Checkpoint:** `check.ps1` + `test.ps1` + `build.ps1` -> commit `feat(polish): add coordinate HUD, landmark goals, and visual/audio feedback`.

---

## 9. Key Technical Risks & Mitigations

1. **Disorienting Left/Right Controls After Multiple 90° Orbits**
   - *Risk:* After two 90° orbits in the same direction, world `+X` flips from screen-right to screen-left.
   - *Mitigation:* `CameraController` tracks an explicit `cameraHeading` normal vector, and `InputController` always maps `D / Right` to `cameraRightDotSliceAxis` (`+1` or `-1` in `s`). Pressing Right **always** moves right on screen regardless of how many clockwise or counter-clockwise flag rotations the player has performed.
2. **Perspective Edge Distortion in 2D Mode**
   - *Risk:* Wide-FOV 3D cameras let players peek around the sides of blocks in 2D mode, spoiling the flat Mario illusion before the flag reveal.
   - *Mitigation:* Use `FOV = 20°` at `~105` studs distance during `Play2D`, tweening smoothly to `FOV = 48°` at `~45` studs distance during `Beat2_Reveal`, and back to `20°` during `Beat4_Collapse`.
3. **Part Count Spikes During 3D Dimensional Reveal**
   - *Risk:* Revealing 6–10 intersecting slices simultaneously could instantiate thousands of `BasePart`s mid-tween and cause a frame hitch right at the climax.
   - *Mitigation:* Greedy-mesh contiguous horizontal runs of identical ground/brick tiles into single stretched `Part`s in `SliceRenderer` (cutting part counts by ~75%), pre-build nearby neighborhood spans off-frame while hidden (`Transparency = 1`), and pool entity visuals.
4. **Pure Shared Math Without Roblox Globals in Lune**
   - *Risk:* Using Roblox `Vector3.new` or `CFrame` directly inside `src/shared/` breaks `lune run tests/run.luau`.
   - *Mitigation:* Use plain typed Luau structs (`type Vec3 = { x: number, y: number, z: number }`) throughout `src/shared/`, converting to `Vector3`/`CFrame` strictly inside `src/client/` and `src/server/`.

---

## 10. Open Design Decisions to Confirm

Before starting **Milestone 1**, consider if you want to adjust any of these recommended defaults:

1. **Flag Activation Trigger:**
   - *Recommended:* Voluntary interaction (`W` / `Up Arrow` / `E` / touch prompt while overlapping a flag) so players can freely run past an intersection along their current slice when navigating multi-flag topological puzzles.
   - *Alternative:* Auto-trigger on touch (with a brief post-arrival cooldown so you don't immediately re-trigger).
2. **Orbit Direction Choice at Flags:**
   - *Recommended:* Always orbit 90° smoothly toward the front-most clear view (or allow `Q`/`E` / `Left`/`Right` during activation—or deterministic 90° clockwise/counter-clockwise toggle—while keeping screen-right consistent).
3. **Session Scope (Solo vs. Shared Multiplayer World):**
   - *Recommended for v1:* Single-player (`MaxPlayers = 1` or independent per-player simulation) for rock-solid zero-latency platforming and camera transitions, while keeping `SliceId` per-entity so shared-world multiplayer can be layered on later.
4. **Visual Style:**
   - *Recommended for v1:* Clean geometric voxel/stud-textured blocks (`SmoothPlastic` / classic Roblox stud aesthetic) with distinct warm vs. cool color accents for East/West (`H`) vs. North/South (`V`) slices so orientation stays effortlessly readable.

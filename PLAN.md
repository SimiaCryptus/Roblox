# Game Plan: Gyroid Rush (Momentum Tag on a Curved Manifold)

> **Concept Summary:** A high-speed, Sonic-meets-skatepark multiplayer tag game played on the surface of a giant, colorful **gyroid**—a triply periodic minimal surface with no straight lines, flat floors, or global "up." Players build speed along sweeping curves, hit tangent boost strips, follow coin ribbons that organically teach the manifold's topology, launch through 3D space under field-directed gravity for daring cross-tunnel shortcuts, and chase or evade opponents where **3D proximity and walkable surface distance diverge dramatically**.

---

## 1. Design Pillars

1. **The Geometry Is the Skill:** Escape and pursuit depend on intrinsic surface connectivity rather than straight-line 3D distance. An opponent 6 studs away across an air gap or solid arch may be 120 studs away by foot—or one well-angled jump away.
2. **Skatepark Flow Over Maze Claustrophobia:** Scale the gyroid period large relative to the character ($L \approx 180\text{--}240$ studs) so curvature feels gentle, sightlines stay wide and dramatic, and running up a wall into an inverted loop feels effortless.
3. **Speed Reinforces Tag (Risk vs. Reward):** Coins are not passive currency; consecutive pickups build a **Speed & Score Multiplier**. Going faster helps you outrun pursuers and rack up points, while making your trajectory harder to pivot—and getting tagged lets the chaser steal part of your active streak.
4. **Invisible Math, Intuitive Controls:** Players never think about gradients or tangent planes. Holding forward runs along a smooth geodesic; coin ribbons and boost pads visually telegraph fast lines and 3D transfer jumps.
5. **Headless-First Engineering:** In accordance with [`AGENTS.md`](./AGENTS.md), all field math, frame transport, movement integration, procedural mesh/track generation, and tag scoring rules live in pure `--!strict` `src/shared/` modules verified by Lune unit tests (`.\scripts\test.ps1`).

---

## 2. Mathematical & Spatial Foundation

### 2.1 Scaled Implicit Gyroid Field

Let $L$ be the spatial wavelength (in studs) of one periodic cell, and $k = \frac{2\pi}{L}$ be the wave number. For world position $\mathbf{p} = (x, y, z)$ and scaled coordinates $\mathbf{u} = k\mathbf{p} = (u_x, u_y, u_z)$:

$$f(\mathbf{p}) = \sin u_x \cos u_y + \sin u_y \cos u_z + \sin u_z \cos u_x - c$$

where $c \in (-1.5, 1.5)$ is the surface offset ($c = 0$ for the classic symmetric gyroid).

The world-space gradient is:

$$\nabla f(\mathbf{p}) = k \begin{pmatrix} \cos u_x \cos u_y - \sin u_z \sin u_x \\ -\sin u_x \sin u_y + \cos u_y \cos u_z \\ -\sin u_y \sin u_z + \cos u_z \cos u_x \end{pmatrix}$$

and the local unit surface normal is:

$$\hat{\mathbf{n}}(\mathbf{p}) = \frac{\nabla f(\mathbf{p})}{\|\nabla f(\mathbf{p})\|}$$

### 2.2 Critical Topological Choice: Solid Labyrinth vs. Thin Ribbon

The zero set $f(\mathbf{p}) = 0$ partitions $\mathbb{R}^3$ into two congruent interwoven labyrinths ($f > 0$ and $f < 0$). This creates a foundational architectural decision:

- **Recommended Default — Solid-Labyrinth Mode ($f \le c$ is solid sculpted structure; $f > c$ is playable open air; $f = c$ is the walkable skin):**
  - **Unambiguous "Up":** Everywhere on and above the surface, $\hat{\mathbf{n}} = +\frac{\nabla f}{\|\nabla f\|}$ points outward from the solid interior into playable air.
  - **Self-Consistent Field Gravity:** Because $\nabla f$ points toward increasing $f$, field gravity $\vec{\mathbf{g}}(\mathbf{p}) = -g_0 \hat{\mathbf{n}}(\mathbf{p})$ everywhere in open air ($f > c$) pulls airborne players *downward toward $f = c$*. When a player jumps hard enough to cross the medial spine of a tunnel (where $f$ peaks near $+1.5$), $\nabla f$ tips toward the opposite tunnel wall—smoothly rotating gravity in midair and pulling the player onto a completely different branch of the gyroid.
  - **Clean Visual Readability & Tag Fairness:** Solid volume prevents awkward thin-wall camera clipping and ensures players cannot accidentally tag opponents through a paper-thin sheet.
- **Future Variant — Dual-Labyrinth Phase Mode:** Track a side parity $\sigma \in \{-1, +1\}$ per player ($\hat{\mathbf{n}} = \sigma \frac{\nabla f}{\|\nabla f\|}$) on a thin shell, allowing "phase gates" that flip players onto the underside labyrinth. Keeping $\sigma$ as a parameter in `GyroidField` costs almost nothing and preserves this mode for later mutators.

### 2.3 Numerical Edge Cases Handled Up Front

1. **Gradient Degeneracy ($\|\nabla f\| \to 0$):** Near critical points in 3D space (such as tunnel maxima $f = \pm 1.5$ or saddle points during midair jumps), $\|\nabla f\|$ approaches zero. `GyroidField.normal(p, fallbackUp)` will return `fallbackUp` whenever $\|\nabla f\| < \varepsilon$, preventing `NaN` propagation.
2. **Newton-Raphson Surface Snapping:** Because $f$ is not a unit-gradient SDF, projecting a point $\mathbf{p}$ back onto $f(\mathbf{p}) = c$ uses 2–3 damped Newton iterations:
   $$\mathbf{p}_{i+1} = \mathbf{p}_i - \frac{f(\mathbf{p}_i)}{\|\nabla f(\mathbf{p}_i)\|^2} \nabla f(\mathbf{p}_i)$$
3. **Arena Bounding (Confirmed — 3D Toroidal Universe $\mathbb{T}^3$):** The arena is an edgeless $2 \times 2 \times 2$ periodic cell 3-torus ($W = NL = 400$ studs per axis, canonical domain $[-W/2, W/2)^3$) with integer wave harmonics so $f$ and $\nabla f$ are $100\%$ continuous across every wrap seam.
   - All simulation coordinates wrap modulo $W$, and all proximity checks (coins, boosts, tags, bot targeting, and remote player rendering) use the **minimum-image toroidal displacement** $\Delta\mathbf{p} \in [-W/2, W/2)^3$.
   - Visually, the client maintains a $3 \times 3 \times 3$ sliding lattice of chunk `MeshPart` clones centered on the local player's cell alongside atmospheric distance fog, creating a genuinely infinite-feeling, wall-free roller-coaster manifold.

---

## 3. Core Gameplay Systems

### 3.1 Movement & Surface Controller (`SurfaceController`)

Standard Roblox `Humanoid` floor detection assumes a fixed global $+Y$ up vector and fights continuous wall-to-ceiling transitions. Instead, characters use a **custom analytic controller** driving a root assembly while keeping visual character animations decoupled:

| State | Physics Behavior |
| :--- | :--- |
| **Grounded** | Input projected onto tangent plane: $\mathbf{v}_{\parallel} = \mathbf{v} - (\mathbf{v}\cdot\hat{\mathbf{n}})\hat{\mathbf{n}}$. Position integrated, then Newton-projected onto $f(\mathbf{p}) = c + h_{\text{hip}}$. Character `UpVector` locked directly to $\hat{\mathbf{n}}$ (never derived from velocity). |
| **Jumping / Airborne** | Triggered by jump input ($\mathbf{v} \leftarrow \mathbf{v}_{\parallel} + v_{\text{jump}}\hat{\mathbf{n}}$) or launching off high-curvature crests at extreme speed. Integrated under field gravity $\dot{\mathbf{v}} = -g_0 \hat{\mathbf{n}}(\mathbf{p})$. Airborne character `UpVector` slerps smoothly toward $\hat{\mathbf{n}}(\mathbf{p})$ so landings align naturally. |
| **Landing & Flow Bonus** | When $f(\mathbf{p}) - c$ crosses $\le 0$, snap to surface and project impact velocity onto the new tangent plane. Landing with shallow incidence angle preserves speed (or grants a small **Clean Landing Surge**); steep slams convert excess normal speed into a squash-and-recover visual without killing flow. |

**Momentum Tuning:**
- **Carving Grip:** High lateral traction at low speed for nimble dodging; progressive carving radius at boost speed so players feel the weight of sweeping around giant saddles without sliding sideways uncontrollably.
- **Speed Tiers:**
  - `CruiseSpeed` (base running cap, e.g., 55 studs/s)
  - `StreakMaxSpeed` (scales up to ~80 studs/s at max coin multiplier)
  - `BoostOverdriveSpeed` (~115 studs/s decaying smoothly back to streak cap after hitting boost strips or downhill pumps)

### 3.2 Gimbal-Lock-Free Input & Camera (`ParallelFrame`)

On a surface with no global up, computing camera/input "forward" via `worldUp:Cross(...)` fails whenever the player stands vertically ($\hat{\mathbf{n}} \parallel \pm\hat{\mathbf{y}}$).

- Maintain an explicit orthonormal tangent frame $\{\hat{\mathbf{r}}, \hat{\mathbf{u}}, \hat{\mathbf{f}}_{\text{fwd}}\}$ per player where $\hat{\mathbf{u}} = \hat{\mathbf{n}}$.
- Each tick, compute the minimal-angle rotation $R(\hat{\mathbf{u}}_{\text{prev}} \to \hat{\mathbf{u}}_{\text{new}})$ and **parallel-transport** the forward and right axes by $R$, then re-orthonormalize via Gram-Schmidt.
- Holding `W` therefore traces a true **surface geodesic** with zero discontinuities across walls, ceilings, or inverted loops.
- **Camera Smoothing:** The camera follows a damped orientation frame whose up vector lags slightly behind $\hat{\mathbf{n}}$ (`exp(-lambda * dt)` slerp, faster when grounded at speed, gentler while airborne) and widens FOV subtly with speed (`70° -> 92°`) to amplify the roller-coaster sensation without motion sickness.

### 3.3 Procedural Track Population (`TrackGenerator`)

Because the gyroid provides roller-coaster topology automatically, track elements are generated mathematically rather than hand-placed one by one:

1. **Coin Ribbons:** Integrate tangent streamlines along the surface (using RK4 + Newton projection along smooth directional fields such as $\hat{\mathbf{n}} \times \mathbf{d}_k$) to lay curved arcs of 8–15 floating coins across walls and through inverted arches. Some ribbons intentionally launch off high-curvature lips along ballistic field-gravity arcs to teach 3D transfer jumps.
2. **Boost Strips:** Glowingchevron pads anchored tangent to $f(\mathbf{p}) = c$ at key saddle entrances, accelerating players along the pad's forward tangent vector and refreshing streak timers.
3. **Sync Gates (Optional Hotspot Anchors):** High-visibility glowing rings spanning major tunnel junctions that give bonus points or bank part of a runner's volatile streak, drawing multiple players into dramatic cross-traffic near-misses.

### 3.4 Momentum Tag Rules (`TagGameState`)

Designed for **2–12 players** in fast 3-minute rounds (with **AI Bot Drones** automatically filling empty slots so 1-player Studio playtesting always has active targets/pursuers):

```mermaid
flowchart LR
    Run["Collect Coins & Hit Boosts"] --> Mult["Build Streak Multiplier (1.0x - 3.0x)"]
    Mult --> Fast["Higher Top Speed + Faster Score Rate"]
    Fast --> Risk["High Speed = Wider Lines & Predictable Arcs"]
    Risk --> Tag{"Intercepted by Chaser?"}
    Tag -- "Evaded / Jumped Gap" --> Run
    Tag -- "Tagged!" --> Steal["Chaser Steals 50% Unbanked Streak & Passes 'It'"]
    Steal --> Burst["New Chaser Locked 2s; Ex-Chaser Gets Escape Boost"]
```

- **Roles:** 1 Chaser ("It") for 2–5 players; 2 Chasers for 6–12 players.
- **Chaser Balancing:** Chasers receive a slight base speed floor (**Hunter Surge**, equivalent to a $1.5\times$ streak) plus a **Proximity Pulse HUD** that indicates Euclidean distance to the nearest runner—creating deception when a runner is physically 10 studs away behind a saddle fold.
- **Valid Tag Check:** Authoritative tag triggers when:
  1. $\|\mathbf{p}_{\text{chaser}} - \mathbf{p}_{\text{runner}}\| \le R_{\text{tag}}$ (e.g., 7 studs),
  2. Tag immunity cooldown has expired, and
  3. Line-of-sight / field-midpoint check ($f(\tfrac{1}{2}(\mathbf{p}_A + \mathbf{p}_B)) > c - \delta$) confirms the tag isn't passing through solid gyroid matter.
- **Win Condition:** Highest total score at round end. Being "It" pauses passive coin scoring, giving urgent incentive to intercept a high-streak runner, steal half their unbanked bonus, and immediately get back to running.

---

## 4. Visual, Rendering & Audio Direction

- **Procedural Surface Mesh (`MarchingCubes` + `EditableMesh`):**
  - Partition the arena into $1 \times 1 \times 1$ period chunks (e.g., $2 \times 2 \times 2 = 8$ chunks, each sampled on a $32^3$ grid $\approx 6\text{k}–9\text{k}$ triangles per chunk—well under Roblox's `EditableMesh` 60k vertex limit).
  - Compute exact vertex normals directly from $\hat{\mathbf{n}}(\mathbf{p})$ rather than face-averaged normals so curves shade smoothly even at modest grid resolutions.
  - **Tri-Axis / Curvature Vertex Coloring:** Color vertices using a vibrant tri-directional palette mapped to $\hat{\mathbf{n}}(\mathbf{p})$ (e.g., cyan/cobalt along $\pm X$, coral/magenta along $\pm Y$, gold/lime along $\pm Z$). This makes orientation and recurring topology subconsciously readable without grid clutter!
- **Readable Motion Cues:**
  - Speed lines / ribbon trails behind players colored by role (intense neon ember/crimson for Chasers; electric cyan/gold scaling with streak tier for Runners).
  - Airborne drop-shadow ring projected along $-\hat{\mathbf{n}}(\mathbf{p})$ onto the nearest $f = c$ surface below the player so 3D jumps have crisp landing feedback.
- **Dynamic Audio:**
  - Wind whoosh volume & pitch tied to tangent speed, ascending musical chime pitch per coin in an active streak, directional heartbeat/synth proximity swell when a Chaser is nearby in 3D space.

---

## 5. Technical Architecture & Repository Layout

Following [`AGENTS.md`](./AGENTS.md), we use **vanilla `--!strict` Luau** with zero external frameworks, keeping simulation deterministic and headlessly testable in Lune:

```text
src/
├── shared/                        # Pure Luau (NO game:GetService calls -> 100% Lune-testable)
│   ├── Types.luau                 # Strict shared data types (PlayerSimState, InputCmd, MatchSnapshot)
│   ├── GyroidConfig.luau          # Wavelength L, level c, speed tiers, gravity g0, arena radius, tag rules
│   ├── GyroidField.luau           # f(p), grad(p), safeNormal(p), newtonProject(p), lineOfSightFieldCheck()
│   ├── ParallelFrame.luau         # Orthonormal tangent basis, minimal rotation transport, geodesic step
│   ├── SurfaceController.luau     # Pure step(state, input, dt) movement, jump, field-gravity flight, boosts
│   ├── MarchingCubes.luau         # Pure chunked isosurface extractor -> { vertices, normals, colors, tris }
│   ├── TrackGenerator.luau        # Deterministic streamline coin ribbons, boost pads, and spawn points
│   └── TagGameState.luau          # Match timer, role assignment, streak/multiplier math, tag theft, bot AI
│
├── server/                        # Authoritative Roblox server glue (ServerScriptService.Server)
│   ├── init.server.luau           # Bootstraps arena, match loop, player lifecycle, and bot fillers
│   ├── ArenaBuilder.luau          # Instantiates visual chunks/props (boost markers, coin anchors)
│   ├── NetworkServer.luau         # RemoteEvents/UnreliableRemoteEvents, movement sanity checks, tag authority
│   └── BotRunner.luau             # Steps shared bot steering logic so solo/low-player rounds stay lively
│
└── client/                        # Responsive local experience (StarterPlayerScripts.Client)
    ├── init.client.luau           # Client bootstrap, render loop bindings, local input -> SurfaceController
    ├── GyroidRenderer.luau        # Builds EditableMesh MeshParts from MarchingCubes + drop-shadow indicator
    ├── ManifoldCamera.luau        # Smoothed normal-aligned camera, mouse/thumbstick orbit, speed FOV
    ├── RemoteReplicator.luau      # Smooth manifold-projected interpolation of remote players & bots
    ├── TrackVisuals.luau          # Local coin spin/pickup VFX, boost strip glow, trail emitters
    └── HudController.luau         # Speedometer, streak multiplier gauge, role banner, round leaderboard

tests/
├── run.luau                       # Lune test runner entry point (invoked by .\scripts\test.ps1)
├── GyroidField.spec.luau          # Level set accuracy, analytical vs finite-diff gradient, Newton convergence
├── ParallelFrame.spec.luau        # Orthonormality preservation, zero gimbal lock across 1,000 curved steps
├── SurfaceController.spec.luau    # Tangent speed caps, jump & field-gravity reattachment, dome banking
├── MarchingCubes.spec.luau        # Valid indices, non-empty chunks, vertex normals aligned with grad(f)
└── TagGameState.spec.luau         # Streak decay, boost speed bonus, valid vs through-wall tag checks, theft
```

### Networking Model (Responsive High-Speed Tag)

```mermaid
sequenceDiagram
    participant C as Local Client (60-240 Hz)
    participant S as Server Authority (20-30 Hz)
    participant O as Other Clients

    C->>C: Step SurfaceController locally (zero input lag)
    C->>S: UnreliableRemoteEvent (pos, vel, upNormal, seq)
    S->>S: Validate speed envelope & f(pos) >= c - eps
    S->>S: Check Coin Pickups, Boost Pads & Tag Proximity/LOS
    S->>O: Broadcast compact state snapshot
    S-->>C: Reliable RemoteEvent on Role Change / Score Theft / Round Reset
    O->>O: Hermite + Newton-projected surface interpolation
```

- **Why Client-Predicted Movement + Server Envelope Validation:** At 80–115 studs/s on a curved manifold, round-trip server input latency would make steering feel sluggish. Because `SurfaceController` and `GyroidField` live in `src/shared/`, the server can cheaply verify every player's speed against their active server-known multiplier/boost envelope and snap back invalid states while resolving tags and coin pickups authoritatively.

---

## 6. Phased Implementation Roadmap

Each milestone ends with mandatory verification (`.\scripts\check.ps1`, `.\scripts\test.ps1`, `.\scripts\build.ps1`), a **Git checkpoint commit**, and explicit **Roblox Studio visual playtest criteria**.

### Milestone 1: Gyroid Math Kernel & Isosurface Renderer
- **Deliverables:**
  - Implement `GyroidConfig`, `GyroidField`, and `MarchingCubes` in `src/shared/`.
  - Implement `GyroidRenderer` using `AssetService:CreateEditableMesh()` (with a clean part-triangle fallback if Studio permissions/beta flags ever restrict `EditableMesh` in a given test context) and tri-normal vertex coloring.
- **Headless Verification (Lune):**
  - Verify analytical $\nabla f$ matches central finite differences within $10^{-5}$ across random 3D points.
  - Verify `newtonProject` converges to $|f(\mathbf{p}) - c| < 10^{-6}$ within 3 steps.
  - Verify `MarchingCubes` produces NaN-free vertices whose positions satisfy $|f(\mathbf{v}) - c| < \text{tolerance}$ and normals align with $\hat{\mathbf{n}}(\mathbf{v})$.
- **Studio Playtest Check:** Fly around the generated $2 \times 2 \times 2$ arena in Studio; confirm scale feels vast and skatepark-like, lighting reads depth clearly, and chunk seams align without gaps.

### Milestone 2: Surface Controller, Field Gravity & Manifold Camera
- **Deliverables:**
  - Implement `ParallelFrame` and `SurfaceController` (grounded tangent motion, carving grip, jumping, field-directed gravity flight, landing speed preservation, outer dome banking).
  - Implement custom local character rig binding + `ManifoldCamera` + surface drop-shadow ring.
- **Headless Verification (Lune):**
  - Simulate 10,000 straight-ahead geodesic steps across curved walls/ceilings; assert frame remains orthonormal ($\|\hat{\mathbf{u}} \times \hat{\mathbf{f}} - \hat{\mathbf{r}}\| < 10^{-5}$) and player stays within $10^{-4}$ studs of $f = c$.
  - Simulate jumps across a tunnel cavity and assert gravity pulls the player back onto $f = c$ cleanly without NaNs near critical points.
- **Studio Playtest Check:** Run full vertical/inverted loops, jump across a gyroid arch to land upside-down on another branch, and tune `L`, `CruiseSpeed`, jump impulse, and camera up-vector smoothing until movement alone feels joyful for 5 minutes straight.

### Milestone 3: Procedural Coin Ribbons, Boost Strips & Momentum Loop
- **Deliverables:**
  - Implement `TrackGenerator` streamline ribbon placement for coin trails and tangent boost pads.
  - Implement server-authoritative coin pickup/respawn, boost triggers, streak multiplier escalation/decay, and dynamic FOV/trail/sound feedback.
- **Headless Verification (Lune):**
  - Verify every generated coin and boost pad sits at the expected height offset above $f(\mathbf{p}) = c$ with unit tangent forward vectors ($\hat{\mathbf{t}} \cdot \hat{\mathbf{n}} \approx 0$).
  - Verify streak multiplier math, speed cap scaling, and combo timeout decay.
- **Studio Playtest Check:** Confirm coin trails naturally guide the eye up walls and over loops, boost pads hit smoothly without snagging, and maintaining a $3.0\times$ streak feels thrilling rather than uncontrollable.

### Milestone 4: Multiplayer Tag, Bots & Match Loop
- **Deliverables:**
  - Implement `TagGameState`, `NetworkServer`, `RemoteReplicator`, `BotRunner`, and `HudController`.
  - Add round state machine (Lobby/Countdown -> 180s Active Match -> Podium Summary -> Next Round), tag transfer + score theft + escape burst, solid-wall line-of-sight tag filtering, and 3–5 geodesic-following AI bots for solo/small-server play.
- **Headless Verification (Lune):**
  - Unit-test role assignment, tag cooldown immunity, score theft conservation, through-wall tag rejection ($f(\text{midpoint}) < c$), and bot steering convergence.
- **Studio Playtest Check:** Run a 2-player local Studio test server (plus bots); verify remote player movement around curved loops looks smooth, tags register fairly at high speed, and Euclidean proximity vs. manifold path distance creates genuine fake-outs and ambushes.

### Milestone 5: Dynamic Arena Mutators & Polish (Stretch)
- **Deliverables:**
  - **Round Mutators** leveraging the implicit field directly:
    - *Breathing Gyroid:* Slow level-set oscillation $c(t) = c_0 + A \sin(\omega t)$ where passages widen and pinch over the round.
    - *Stretched Gravity Well:* Anisotropic scale matrix $A = \text{diag}(k_x, k_y, k_z)$ creating tall cathedral arches.
    - *Low-G Hyperjump:* Lower $g_0$ encouraging wild multi-branch aerial transfers.
  - Optional Open Cloud headless smoke test via the repo's `open-cloud-luau` workflow once core Studio gameplay is locked in.

---

## 7. Initial Tuning Baseline (`GyroidConfig` Starting Values)

| Parameter | Initial Value | Rationale |
| :--- | :--- | :--- |
| `PeriodLength` ($L$) | `200` studs | Tunnels ~50–65 studs across: spacious roller-coaster scale, never cramped |
| `ArenaCells` | `2 x 2 x 2` (`400^3` studs) | Large enough for multi-route chases, compact enough for constant near-misses |
| `LevelOffset` ($c$) | `0.0` | Symmetric balance between solid arches and open sky tunnels |
| `FieldGravity` ($g_0$) | `140` studs/s² | Snappy, confident arcs that pull airborne jumpers cleanly onto nearby branches |
| `CruiseSpeed` | `56` studs/s | Fast baseline (~3.5x default Roblox walk speed) appropriate for `L = 200` |
| `MaxStreakMultiplier` | `3.0x` (at 20 coins) | Raises natural run cap to `80` studs/s and triples coin point value |
| `BoostPadSpeed` | `115` studs/s | Exhilarating burst that carries effortlessly around full 360° vertical loops |
| `TagRadius` | `7.5` studs | Generous enough for 80+ studs/s closing speeds without feeling cheap |
| `TagStealFraction` | `0.50` | High stakes for streak leaders without wiping out already-banked round score |

---

## 8. Confirmed Design Decisions

1. **Arena Containment:** **3D Toroidal Wraparound ($\mathbb{T}^3$)** — edgeless periodic domain $[-W/2, W/2)^3$ using minimum-image toroidal distance for simulation and a $3 \times 3 \times 3$ sliding chunk window for seamless rendering.
2. **Solo / Bot Support:** **Enabled in Core Loop** — geodesic-steering AI Runner/Chaser bots automatically populate matches up to target headcount so single-player Studio runs are immediately playable.
3. **Scoring & Theft Model:** **Permanent Base Score + Stealable Streak Jackpot** — collected coins add permanent `base * multiplier` points immediately while also feeding an active **Streak Jackpot**; getting tagged transfers 50% of the victim's active Streak Jackpot to the Chaser and resets the victim's streak multiplier.

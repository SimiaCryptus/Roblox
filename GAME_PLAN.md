# Game Design & Engineering Plan: Urban Wildlife Simulator

> **Working Title:** *Grand Theft Audubon* (Working Concept — grounded urban wildlife simulation)  
> **Source Brainstorm:** [idea.md](./idea.md)  
> **Target Platform:** Roblox (Luau `--!strict`, Rojo/Rokit workflow, Lune headless tests)

---

## 1. Vision & Design Pillars

### High Concept
A multiplayer urban wildlife physics simulator set in a 10× scale city neighborhood where players inhabit six real-world urban animals—**Pigeon, Crow, Hawk, Squirrel, Raccoon, and Rat**—each governed by authentic locomotion, anatomy, and aerodynamics.

The humor and drama do not come from cartoon gadgets or scripted quests. They emerge from ordinary animal behavior colliding with real physics and oblivious human NPCs.

> **Guiding Principle:** *The players supply the criminal intent. The game supplies the biology.*

### The Litmus Test
Every proposed mechanic, prop, and NPC reaction must pass one design test:
> **"Could something recognizably like this happen in an actual park?"**

*(The sole deliberate comedic license is the city's statistically improbable number of plate-glass deliverymen—still obeying 100% real collision and visibility physics.)*

### Core Pillars
1. **Unforgiving Physics, Understandable Controls:** Flight and climbing should have real failure modes (stalls, missed landings, over-speed window bonks), but the player should always immediately understand *why* they crashed through clear visual and audio feedback.
2. **Anatomy Over Abilities:** No cooldown spells, no homing dives, no magical buffs. Hawks dominate because of mass and dive energy; rats dominate because they fit through a storm drain; raccoons open dumpsters because they have dexterous paws.
3. **Shared Geography, Asymmetric Networks:** The same few city blocks serve as three overlapping worlds—**Airspace**, **Surface Network**, and **Interior Network**—giving every species distinct tactical routes and blind spots.
4. **Control Burden as Natural Balance:** Flight is a massive mobility advantage balanced by a continuous control problem. A bird cannot stop moving in midair and must master landing; a rat or squirrel can stop, inspect, steal, and vanish in seconds.
5. **Systemic World, Zero Mandatory Quests:** No linear mission tracker. Hungry animals, food-carrying humans, territorial predators, wind currents, and escalating human annoyance generate emergent heists, turf wars, and short-lived cross-species alliances.

---

## 2. Core Mechanics & Simulation Systems

### 2.1 Aerodynamic Flight Model (Birds)
Jumping is flapping, **but flapping is not a flat upward impulse**. Every bird is simulated as a physical aerodynamic body with an active wing state.

* **Wing Physical State:**
  * `extension` (`0..1`): Folded (dive / perched) to fully extended (glide / flare).
  * `sweepAngle`: Controls maneuverability vs. high-speed stability.
  * `flapPhase`: Continuous cycle separating **downstroke** (lift + forward thrust) and **upstroke** (recovery / reduced drag).
  * `angleOfAttack` ($\alpha$): Angle between wing chord and relative airflow; exceeding critical $\alpha$ triggers **stall** (sharp lift drop, drag spike, nose-drop/tumble).
* **Core Forces:**
  * **Lift:** $L = \frac{1}{2} \rho v^2 S C_L(\alpha)$, where effective wing area $S$ scales with `extension`.
  * **Drag:** Parasitic drag (body + payload) + induced drag (increases sharply at high $\alpha$ and during flaring).
  * **Flap Thrust:** Active wingbeats generate forward/upward thrust independent of preexisting airspeed, allowing launches from rest and steep climbs at high stamina cost.
  * **Gravity & Momentum:** Constant downward pull; turning requires banking lift vectors rather than snapping heading.
  * **Payload Physics:** Carrying food (or an unexpected squirrel) adds mass and shifts center of gravity, increasing stall speed and flap energy cost.
* **Natural States & Perching:**
  * Birds exist in two primary states—**Perching** (or walking on ground) and **Cruising**—with takeoff and landing as high-skill transitions.
  * **Landing Sequence:** Approach perch → flare wings to bleed horizontal speed without stalling too high → extend feet → contact within safe relative velocity → grip surface → fold wings.
  * **Ground Fallback:** Walking/hopping on broad surfaces (sidewalks, roofs) is easy so novices can still forage while learning to fly and perch on thin wires or branches.
* **Collisions & Recovery:**
  * Non-lethal **bonks** (windows, walls, midair collisions) impart impulse, brief tumble/daze, and feather burst rather than instant death—preserving comedy and recovery skill.
* **Telemetry & Feedback (Understandability):**
  * Subtle diegetic/HUD cues for **airspeed/airflow**, **wing loading**, **stall onset** (wing buffet, audio flutter, feather ruffle), **stamina/energy**, and **perch-grip readiness**.

### 2.2 Ground & Arboreal Locomotion
* **Squirrel (3D Parkour):** Surface-clinging traversal up tree trunks, branches, fences, rough walls, and power lines; directional leaps with midair **tail stabilization** (pitch/yaw air control); physical collision allowing squirrels to land on moving surfaces—including passing birds.
* **Raccoon (Dexterous Heavy):** Slower walk/climb, high carrying capacity, two-paw manipulation of latches, trash lids, picnic baskets, and food bags.
* **Rat (Micro-Infiltration):** Low-profile sprint, instant stop/turn, access to grates, vents, pipe gaps, and under-furniture concealment.

### 2.3 Shared Environmental & Social Systems
* **Wind & Micro-Climate:**
  * Static and gusting wind fields: alley wind tunnels, rooftop updrafts, warm air rising off HVAC/AC units (thermals for soaring birds).
* **Food, Stamina & Caching:**
  * Food items have **mass**, **nutrition**, **grip points**, and **durability/portions** (e.g., french fry vs. sandwich vs. whole pizza).
  * **Cooperative Lift:** Heavy items expose multiple grip points; total lift/carry capacity sums across attached players, turning a 6-pigeon pizza heist into a genuine physics coordination problem.
  * **Caching:** Ground animals can stash food in tree hollows, burrows, or dumpsters.
* **Ballistic Droppings & Mischief:**
  * Bird droppings inherit velocity and obey gravity + wind (leading moving targets, cars, pedestrians).
  * Nesting (placing gathered twigs on ledges, cameras, balconies), vocalizations (chirps, alarm calls, human mimicry for crows), and triggering car alarms.
* **Glass & Perception Hazards:**
  * Reflective/transparent panes create genuine visual ambiguity during high-speed flight and chases.
  * Carrying deliverymen react physically when struck (dropping/tilting panes, startling nearby NPCs and animals).

---

## 3. Playable Species (The Six-Class Ecosystem)

The roster is a symmetric 3-air / 3-land split with intentionally asymmetric roles:

| Role | Air | Land |
| :--- | :--- | :--- |
| **Mobility** | Pigeon | Squirrel |
| **Manipulation** | Crow | Raccoon |
| **Predation / Access** | Hawk *(force & airspace)* | Rat *(stealth & interiors)* |

### Species Envelopes (Data-Driven Configs)

| Species | Primary Network | Locomotion Profile | Ecological Niche | Key Strengths | Natural Cost / Weakness |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Pigeon** | Airspace + Sidewalks | Agile general flyer; quick wingbeats, moderate glide | Flocking, foraging, bombing runs | High urban adaptability, tight turns, easy ground walking | Low carry capacity; vulnerable to hawks and cats |
| **Crow** | Airspace + Rooftops | Versatile flyer; strong gliding + beak/foot object use | Tool use, reconnaissance, shiny-object theft, alarm calls | High versatility; can manipulate small latches/objects | Slightly less agile than pigeon; awkward carrying in flight |
| **Hawk** | High Airspace | High wing-loading, fast tuck-and-dive, thermal soaring | Aerial predator, rooftop ambush | Top dive speed, highest avian lift/grip strength | Poor low-speed agility; dangerous in dense trees/alleys; slot-capped per server |
| **Squirrel** | Surface Network | High-speed climbing, power-line running, tail-stabilized leaps | Canopy parkour, food caching, vertical escapes | Effortless stopping, instant vertical escape, can leap onto birds | Vulnerable in open streets/plazas; depends on connected surfaces |
| **Raccoon** | Surface + Large Interiors | Steady climb, high grip/lift, dexterous paws | Container engineering, dumpster heists, heavy hauling | Opens sealed food sources; can stand ground against smaller threats | Slowest traversal; poor open-field escape; no flight |
| **Rat** | Interior Network | Fast sprint, tiny collision hull, instant turns | Tunnel infiltration, stealth scavenging | Accesses drains/vents/under-bench cover unreachable by predators | Very fragile and exposed in open terrain |

*Ecological Slot Balance:* Cap simultaneous **Hawks** (e.g., 1–2 per 25–30 players, or earnable/rotational queue) so predators stay terrifying and rare rather than crowding the sky.

---

## 4. World & Level Design (10× Scale Micro-City)

At 10× relative scale (making a pigeon feel small against a park bench and a 4-story apartment feel like a cliff), **4–6 dense city blocks** provide massive vertical and horizontal playspace without bloated map budgets.

### Three Overlapping Movement Networks
1. **Airspace:** Open skies (hawk hunting grounds), rooftop thermals, AC updraft vents, alley wind tunnels, power-line intersections (perch hubs), deceptive glass facades.
2. **Surface Network:** Connected park trees and branches, picket/chain-link fences, benches, awnings, drainpipes, ledges, and overhead wires.
3. **Interior Network:** Storm drains, curb grates, building foundation vents, under-bench gaps, dumpster cavities, and loading-dock crawlspaces.

### Core District Landmarks
* **Central Pocket Park:** Benches, picnic lawn, dense tree canopy (safe from hawks, risky for cats), bird feeder, fountain.
* **Outdoor Café & Hot Dog Stand:** High-density food spawns, umbrellas/awnings, human seating, prime spot for escalations and deterrents.
* **The Alley & Dumpster Yard:** Tight wind-tunnel flight corridor, stacked crates, locked dumpsters (raccoon heaven), sewer entrances (rat highway), overhanging fire escapes.
* **Glass & Glazing Co. (Loading Dock & Storefronts):** High concentration of floor-to-ceiling windows, mirrors, and active plate-glass deliverymen crossing nearby streets.
* **Main Street & Crosswalk:** Moving traffic hazards (cars/trucks with roofs and alarms), power-line grids above, parked expensive cars.
* **Apartment Ledges & Rooftops:** Spawn perches, HVAC thermal vents, balcony flowerbeds (nesting spots), hawk lookout perches.

---

## 5. NPCs & Living City Simulation

### 5.1 Human NPCs
Humans follow mundane routines: strolling, sitting to eat lunch, dropping crumbs, walking dogs, unloading trucks, or carrying plate glass. Each human tracks systemic states:
* **Awareness** (unaware → noticing movement → tracking specific animal)
* **Irritation** (tolerant → shooing → chasing → calling animal control)
* **Fear** (startled by sudden swoops or swarms)
* **Memory** (remembers recent harassment by species/area; crows and pigeons harassing a café trigger local escalation)

### 5.2 City Escalation ("Human Attention")
Tracked locally per landmark/district rather than as a personal GTA wanted timer:
1. **Tier 1 (Notice):** Humans look up, wave arms, shoo animals off tables.
2. **Tier 2 (Pursuit):** Annoyed pedestrians chase thieves; café staff guard food.
3. **Tier 3 (Animal Control):** Patrol NPCs with nets/traps respond to hotspot areas.
4. **Tier 4 (Deterrents):** Landmarks adapt—anti-bird spikes on popular ledges, weighted trash lids, closed umbrellas, covered picnic zones (creating fresh obstacle courses).
5. **Tier 5 (Lockdown):** Temporary intense cleanup wave before the district gradually cools back down.

### 5.3 Terrestrial Predators (NPC-Controlled Initially)
Kept as NPCs in initial releases so their scale doesn't break the small-animal foraging loop:
* **Cats (Ambush):** Patrol alleys, park bushes, fences, and under benches. Stalk silently and pounce on careless landings, foraging pigeons, rats, and squirrels.
* **Dogs (Pursuit & Disruption):** Walked on leashes or off-leash in the park. Fast ground chase and barking scatter entire ground operations, but dogs cannot climb trees or enter storm drains.

---

## 6. Technical Architecture (Roblox & Repo Alignment)

The project follows the repository's strict Luau architecture (`default.project.json`, `AGENTS.md`): keep all math, rules, and state transitions in pure `src/shared/` modules so **Lune** can verify them headlessly in milliseconds, while `src/server/` and `src/client/` handle Roblox services, physics constraints, and visuals.

### Proposed Directory Layout

```text
src/
├── shared/                     # ReplicatedStorage.Shared (Pure Luau, Lune-testable)
│   ├── Config/
│   │   ├── SpeciesConfig.luau  # Mass, wing area, CL/CD curves, stall alpha, dimensions
│   │   ├── FoodConfig.luau     # Food weights, grip points, nutrition
│   │   └── WorldConfig.luau    # Gravity, air density, wind/thermal constants
│   ├── Simulation/
│   │   ├── Aerodynamics.luau   # Lift, drag, thrust, stall, wing deployment, payload CoG
│   │   ├── PerchLogic.luau     # Approach angle, relative speed check, grip/release rules
│   │   ├── ClimbLogic.luau     # Surface adhesion, jump arc, tail stabilization math
│   │   ├── CarryLogic.luau     # Multi-animal lift summation & weight penalties
│   │   └── AttentionLogic.luau # Human awareness, irritation, district escalation state
│   └── Net/
│       └── Protocol.luau       # Typed RemoteEvent/RemoteFunction names & payload types
├── server/                     # ServerScriptService.Server (Authoritative glue)
│   ├── init.server.luau        # Bootstrap & lifecycle
│   ├── SpeciesManager.luau     # Spawning, rig setup, Hawk slot caps
│   ├── WorldManager.luau       # Food spawners, wind zones, caches, deterrents
│   ├── InteractionServer.luau  # Grab/drop, container opening, cooperative lift welds
│   ├── ProjectileServer.luau   # Droppings hit detection & scoring/human irritation
│   └── NPC/
│       ├── HumanAI.luau        # Pedestrians, diners, café staff, glass deliverymen
│       ├── CatAI.luau          # Ambush stealth & pounce state machine
│       └── DogAI.luau          # Pursuit & park disruption AI
├── client/                     # StarterPlayerScripts.Client (Input, feel, feedback)
│   ├── init.client.luau        # Bootstrap & state routing
│   ├── Controllers/
│   │   ├── BirdController.luau     # Custom VectorForce/AlignOrientation flight loop
│   │   ├── SquirrelController.luau # Wall/branch raycast climbing & leap controller
│   │   └── GroundController.luau   # Raccoon & Rat movement + container interaction
│   ├── Camera/
│   │   └── AnimalCamera.luau   # Velocity-smoothed flight cam vs. tight ground/tunnel cam
│   ├── UI/
│   │   ├── FlightHUD.luau      # Minimal airflow, wing load, stall, stamina, perch cues
│   │   └── SpeciesSelect.luau  # Clean species picker & Hawk queue status
│   └── Effects/
│       └── FeedbackFX.luau     # Wingbeat audio, wind rush, stall buffet, bonk feathers
└── tests/                      # Standalone Lune unit tests
    ├── run.luau                # Test runner
    ├── Aerodynamics.spec.luau  # Stall, lift^2 scaling, flap thrust, payload effects
    ├── PerchLogic.spec.luau    # Safe landing vs. crash thresholds
    ├── CarryLogic.spec.luau    # Multi-bird lift distribution
    └── AttentionLogic.spec.luau# Escalation & cooldown transitions
```

### Key Roblox Engineering Decisions & Risks
1. **Custom Physics vs. Default `Humanoid`:** Default Roblox `Humanoid` controllers fight custom aerodynamic forces and angular momentum. Birds and climbing animals should use lightweight custom physics rigs driven by `VectorForce` / `AlignOrientation` / `LinearVelocity` (or `Humanoid.PlatformStand = true` during flight/climb states) with manual `RunService.Heartbeat` force integration.
2. **Network Ownership:**
   * Player rigs: **Client-owned** for crisp, zero-latency flight and parkour feel, with lightweight server sanity checks (max speed envelopes, valid perch/grab distances).
   * Shared physics props (e.g., a pizza lifted by 6 pigeons): **Server-owned** (or dynamically assigned to a lead carrier with server-summed forces) to avoid chaotic ownership ping-pong.
   * Squirrel-on-bird riding: Use a non-rigid relative weld / constraint or velocity-coupled attachment when a squirrel lands on a bird's back, applying the squirrel's mass to the bird's `Aerodynamics` payload state.
3. **Collision Groups (`PhysicsService`):** Separate groups for `RatHull` (passes through grate openings), `LargeAnimal`, `Bird`, `GlassPane`, and `HumanNPC` so size-based access works reliably without hacky teleport triggers.
4. **Glass Visual Ambiguity:** Tune `Glass` material transparency, subtle reflectance, and faint specular highlights so windows genuinely look passable at speed—fair enough to spot when attentive, deceptive when panicked in a chase.

---

## 7. Phased Development Roadmap

Each milestone ends with a verified Git checkpoint (`.\scripts\check.ps1`, `.\scripts\test.ps1`, `.\scripts\build.ps1`) plus a dedicated **Roblox Studio playtest pass**.

### Phase 0: Flight Sandbox (Vertical Slice — Pigeon Only)
* **Goal:** Prove that realistic aerodynamic flight + perching is hilarious, understandable, and fun with one species.
* **Deliverables:**
  * `SpeciesConfig.luau` (Pigeon profile) + `Aerodynamics.luau` + `PerchLogic.luau` + full Lune unit tests.
  * `BirdController.luau` with wing extension, flap cycle, pitch/bank, stall tumble, and perch grip/release.
  * `FlightHUD.luau` showing airspeed, stall warning, stamina, and landing readiness.
  * Greybox rooftop + power line + **10-pipe Flappy Bird obstacle test course** in Roblox Studio.
* **Exit Criteria:** A player can launch from a rooftop, stall and tumble cleanly, glide through obstacles, and execute a controlled flare-and-perch on a narrow wire.

### Phase 1: The 10× Micro-City & Glass
* **Goal:** Build the vertical playground and validate multiplayer flight feel.
* **Deliverables:**
  * Compact 4-block greybox city: Central Park, Café plaza, Alleyway, Glass storefront, Rooftops, Power-line grid, Trees with climbable/perchable branches.
  * Wind zones & HVAC thermal updrafts.
  * Glass collision bonk/tumble/recovery physics (non-lethal) and feather VFX.
* **Exit Criteria:** 2+ players in Studio local server can fly, soar on thermals, perch together on wires, and bonk into windows without physics glitches.

### Phase 2: Living Humans, Food & Bird Mischief
* **Goal:** Introduce the foraging loop and systemic human reactions.
* **Deliverables:**
  * Food items with mass, carry penalties, and portion consumption (stamina/hunger).
  * Ballistic bird droppings (velocity + wind) and target scoring/reactions.
  * `HumanAI.luau`: walking pedestrians, bench diners who drop crumbs, irritated shooing/chasing, and **plate-glass deliverymen pairs** that drop panes on collision.
* **Exit Criteria:** Players can steal food from an oblivious diner, carry it to a roof (feeling the weight in flight), bomb a car, and trigger a glass-delivery chain reaction.

### Phase 3: Ground Movement & First Asymmetry (Squirrel + Hawk)
* **Goal:** Prove the multi-network ecosystem and predator-prey loop.
* **Deliverables:**
  * **Squirrel:** `ClimbLogic.luau` + `SquirrelController.luau` (tree trunks, branches, wires, wall scrambling, tail-stabilized jumps, food caching, and physical landing on passing birds).
  * **Hawk:** High-mass aerodynamic profile, wing-tuck dive mechanics, talon grab, and server slot cap.
* **Exit Criteria:** A hawk diving on a power line scatters pigeons into trees/alleys; a squirrel can out-parkour a hawk through a canopy and jump onto a passing pigeon midair.

### Phase 4: Full Six-Species Roster (Crow, Raccoon, Rat)
* **Goal:** Complete all three movement networks and cooperative heist mechanics.
* **Deliverables:**
  * **Crow:** Beak/foot object pickup, latch/shiny-object interaction, vocal mimicry/alarm calls.
  * **Raccoon:** Container-opening interactions (dumpster lids, picnic baskets), heavy carry capacity.
  * **Rat:** Micro-hull collision group + complete **Interior Network** (storm drains, sewer tunnels, under-bench cavities).
  * **Cooperative Lift:** Multi-animal grip points on heavy food (e.g., whole pizza) summing lift/force.
* **Exit Criteria:** All 6 species are playable, distinct, and able to interact across shared food targets.

### Phase 5: Terrestrial Predators & City Escalation
* **Goal:** Add ground danger and long-term city pushback.
* **Deliverables:**
  * `CatAI.luau` (stalking beneath benches, climbing fences/trees, ambushing takeoffs/landings).
  * `DogAI.luau` (park patrol, fast ground chase, loud disruption).
  * `AttentionLogic.luau` + dynamic district deterrents (bird spikes, weighted lids, animal control patrols, cooldown recovery).
* **Exit Criteria:** Sustained harassment of the café escalates from shooing to animal control and physical deterrents, forcing animals to adapt routes.

### Phase 6: Polish, Audio, Achievements & Playtest Tuning
* **Goal:** Elevate feel, readability, and replayability for public release.
* **Deliverables:**
  * Procedural wing/limb animation blending, richer city soundscape, diegetic UI polish.
  * Emergent achievements (e.g., 🏆 **"Flappy Bird"** — *fly through 10 consecutive gaps without stalling*, **"Airborne Cavalry"**, **"Glazier's Best Customer"**).
  * Performance profiling for 30–50 concurrent players + NPCs.

---

## 8. Open Design Questions (To Validate in Studio Playtesting)

These questions cannot be answered on paper and should be tested early in Phases 0–3:

1. **Flight Control Mapping:** How minimal can bird controls stay while still exposing wing extension, flapping, and pitch/bank? Candidate baseline: `Space` = Flap (tap to beat, hold to tuck/dive or flare depending on context), `WASD` / Mouse = Pitch & Bank, `Shift` = Wing Fold/Tuck, `Ctrl` or `E` = Flare / Extend Feet to Perch.
2. **Perch Assist Tolerance:** Pure rigid-body landing on a 0.1-stud wire may feel frustratingly janky at 60 FPS with ping. We should test a **strict skill check** (approach speed + angle + feet extended) followed by a clean snap-and-grip constraint once the player passes the physics criteria.
3. **Multiplayer Physics Stability:** Test how Roblox's solver handles 6 client-owned birds tethered to 1 server-owned pizza, and a squirrel riding a flying pigeon under simulated 100ms latency.
4. **Onboarding Without Tutorials:** Spawning new players as a pigeon on a broad, safe park ledge/ground with nearby crumbs lets them walk immediately and experiment with flapping at their own pace—validate whether visual airflow/stall cues are self-explanatory to first-time testers.

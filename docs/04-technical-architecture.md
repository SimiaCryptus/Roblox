# MONKEYLANDER — Roblox Luau Technical Architecture & Engineering Specification

## 1. Architectural Principles (Aligned with `AGENTS.md`)

1. **Strict Vanilla Typed Luau (`--!strict`)**: Every `.luau` file begins with `--!strict`. All public module functions, configuration tables, network payloads, and state snapshots carry explicit exported Luau type definitions.
2. **Headless-First Domain Separation**: All game rules—limb-budget math, locomotion speed/capability checks, multi-channel combat timing, poise/parry resolution, Essence scaling, aspect inheritance, and FARMER-7 market pricing—live in **pure `src/shared/` modules** with **zero `game:GetService(...)` calls** so `.\scripts\test.ps1` runs deterministically in milliseconds under **Lune**.
3. **Zero Framework Bloat**: No Knit, Aero, Roact/React-Lua, or heavy external networking wrappers unless explicitly approved later. Thin, typed `RemoteEvent` / `RemoteFunction` wrappers and clean module singletons keep startup instant and `luau-lsp analyze` 100% transparent.
4. **Client-Responsive Movement, Server-Authoritative Outcomes**: Primate acrobatics (climbing, swinging, cartwheeling) run client-predicted for zero input latency, while the server validates kinematic envelopes, weapon hitboxes (with bounded rewind history), corpse ownership, Essence mutations, and terminal purchases.

---

## 2. Rojo Project & Directory Layout

Mapped via `default.project.json`:

```text
src/
├── shared/                         # -> ReplicatedStorage.Shared (PURE LUAU; Lune-importable)
│   ├── Types.luau                  # Canonical exported data types & enums
│   ├── Constants.luau              # Tuning tables, frame timings, catalog definitions
│   ├── LimbBudget.luau             # 6-slot loadout -> free limbs, stance ID, climb/swing speeds
│   ├── LocomotionRules.luau        # Pure state-transition validator & stamina drain math
│   ├── CombatResolver.luau         # Directional attack/parry/poise/feint/multi-channel solver
│   ├── EssenceCalculator.luau      # Essence yield, diminishing returns, scale & Aspect rolls
│   ├── MerchantEconomy.luau        # FARMER-7 catalog, Peace Crisis monitor, stimulus triggers
│   └── TerminalDialogue.luau       # Literacy-filtered terminal strings & Ash interrogation tree
│
├── server/                         # -> ServerScriptService.Server (Authoritative Roblox glue)
│   ├── init.server.luau            # Explicit bootstrap sequence (deterministic init order)
│   ├── NetServer.luau              # Typed RemoteEvent/RemoteFunction registry & rate limiter
│   ├── PlayerDataService.luau      # DataStoreService profile load/save, session locking
│   ├── RigService.luau             # Spawns 6-socket primate rig, applies morphological scale
│   ├── CombatService.luau          # Rewind hitbox validation, poise breaks, kill attribution
│   ├── CorpseService.luau          # Spawns physical carcasses, carry welds, consume/conveyor hooks
│   ├── MerchantService.luau        # Conveyor intake sensors, Sword of Kings uniqueness, purchases
│   ├── PeaceDirectorService.luau   # Rolling 5-min mortality tracker & stimulus/Banana Wars state
│   └── KingdomAIService.luau       # Server-side NPC warrior state machines & boss controllers
│
└── client/                         # -> StarterPlayer.StarterPlayerScripts.Client
    ├── init.client.luau            # Client bootstrap
    ├── NetClient.luau              # Typed client networking bindings
    ├── InputController.luau        # ContextActionService bindings (PC, Gamepad, Touch)
    ├── PrimateCamera.luau          # Lock-on, vertical wall-cling pitch, inverted hang framing
    ├── LocomotionController.luau   # Raycast surface detection, brachiation arcs, blade-anchoring
    ├── RigAnimator.luau            # Procedural IK + layered multi-limb channel animations
    ├── CombatController.luau       # Directional indicator, local swing prediction, parry VFX/SFX
    └── TerminalUIController.luau   # Pictogram vs. English CRT terminal interface (ScreenGui)

tests/                              # Standalone Lune unit & simulation test suites
├── run.luau                        # Test runner entry point invoked by .\scripts\test.ps1
├── limb_budget_test.luau
├── combat_resolver_test.luau
├── essence_calculator_test.luau
└── merchant_economy_test.luau
```

---

## 3. Core Shared Data Types (`src/shared/Types.luau`)

```luau
--!strict

export type LimbSlot = "RightHand" | "LeftHand" | "RightFoot" | "LeftFoot" | "Tail" | "Mouth"

export type AttackDirection = "Left" | "Right" | "Vertical"

export type StanceId =
    "UnarmedPrimate"
    | "SingleBladeAcrobat"
    | "DualWielder"
    | "TailbladeDuelist"
    | "TriBladeHybrid"
    | "QuadWielder"
    | "HexWielder"

export type LocomotionState =
    "GroundedBipedal"
    | "QuadrupedGallop"
    | "HandstandWalk"
    | "CartwheelBlitz"
    | "AirborneLeap"
    | "SurfaceCling"
    | "WallRun"
    | "BladeAnchorClimb"
    | "BrachiationSwing"
    | "TailHang"
    | "Staggered"

export type LiteracyTier = 0 | 1 | 2

export type AspectLineage = "Martial" | "Acrobatics" | "Philosophy" | "Royalty"

export type WeaponDef = {
    id: string,
    displayName: string,
    priceMonkeys: number,
    allowedSlots: { LimbSlot },
    reachStuds: number,
    baseDamage: number,
    poiseDamage: number,
    parryWindowBonusSec: number,
    isHookCapable: boolean,
    isManufacturedSteel: boolean,
    serverUnique: boolean,
}

export type LimbLoadout = {
    RightHand: string?, -- WeaponDef.id or nil
    LeftHand: string?,
    RightFoot: string?,
    LeftFoot: string?,
    Tail: string?,
    Mouth: string?,
}

export type PlayerProfile = {
    schemaVersion: number,
    totalEssence: number,
    corpseCredits: number,
    lifetimeMonkeysSupplied: number,
    literacyTier: LiteracyTier,
    aspectPoints: {
        Martial: number,
        Acrobatics: number,
        Philosophy: number,
        Royalty: number,
    },
    unlockedTechniques: { [string]: boolean },
    ownedWeapons: { [string]: number }, -- weaponId -> quantity owned
    equippedLoadout: LimbLoadout,
    claimedKingdoms: { [string]: boolean },
}

return nil
```

---

## 4. Custom 6-Socket Primate Rig & Procedural IK

Standard R15 humanoids lack prehensile tails and foot-sword articulation. MONKEYLANDER uses a **Custom R15-Compatible Primate Rig** (`StarterCharacter` or spawned via `RigService`) augmented with `IKControl` and six standardized `Attachment` sockets:

1. **Rig Hierarchy**:
   - Standard core (`HumanoidRootPart`, `LowerTorso`, `UpperTorso`, `Head`) for reliable Roblox physics collision and humanoid floor detection (`Humanoid.EvaluateStateMachine = false` during custom climb/swing states, using `LinearVelocity` + `AlignOrientation` constraints for deterministic vertical movement).
   - Articulated 3-segment tail (`TailBase -> TailMid -> TailTip`) driven by spring/spline interpolation when free, or snappy `AnimationTrack` + `IKControl` when wielding a Tailblade or hanging from a `BrachiationBar`.
   - Six standardized `Motor6D` weapon mount points: `RightHandGrip`, `LeftHandGrip`, `RightFootTalonGrip`, `LeftFootTalonGrip`, `TailBladeGrip`, `JawBladeGrip`.
2. **Multi-Channel Animation Layering**:
   - Base locomotion plays at `AnimationPriority.Movement`.
   - Each limb combat channel (`RightHand`, `LeftHand`, `RightFoot`, `LeftFoot`, `Tail`, `Mouth`) plays masked per-limb keyframe sequences at `AnimationPriority.Action2` / `Action3`, allowing `RightHand` to parry while `LeftFoot` cleaves and `LeftHand` + `RightFoot` remain IK-pinned to wall piton points!
3. **Morphological Essence Scaling**:
   - `RigService` scales character rig dimensions smoothly between `0.90x` (Flu Survivor) and `1.50x` (Apex Monkeylander) whenever Essence Tier changes, updating weapon `reachStuds` and `AlignOrientation` mass responsiveness synchronously.

---

## 5. Networking, Hit Validation & Anti-Cheat Architecture

All client-server traffic flows through a strictly typed registry in `ReplicatedStorage.Net`:

| Remote Name | Kind | Direction | Payload & Server Validation Rules |
| :--- | :--- | :--- | :--- |
| `CombatAction` | `RemoteEvent` | C -> S | `{ channel: LimbSlot, action: "Light" \| "Heavy" \| "Parry" \| "Feint" \| "Signature", dir: AttackDirection, clientTimestamp: number }`. Server verifies slot has weapon, channel cooldown is clear, stamina >= cost, and rewinds target positions up to **`180ms` max** to validate spatial reach (`dist <= weapon.reachStuds * scale + 2.5`). |
| `CombatFeedback` | `RemoteEvent` | S -> C | Broadcasts confirmed hits, clash sparks, Perfect Parry rings, Poise breaks, and damage numbers to nearby clients (`<= 250 studs`). |
| `LocomotionSync` | `UnreliableRemoteEvent` | C -> S | `{ state: LocomotionState, surfaceNormal: Vector3?, barInstance: Instance? }` at 20 Hz. Server checks speed envelope against `LimbBudget.computeMaxSpeed(loadout, state)` and rubber-bands speed-hackers. |
| `CorpseInteract` | `RemoteEvent` | C -> S | `{ corpseId: string, mode: "Pickup" \| "Drop" \| "LoadLitter" \| "StartConsume" \| "CancelConsume" }`. Server verifies distance `<= 9 studs`, checks free hand/tail availability via `LimbBudget`, and enforces `2.5s` uninterrupted server timer before granting Essence. |
| `TerminalRequest` | `RemoteFunction` | C -> S | `{ terminalId: string, cmd: "Buy" \| "QueryDialogue" \| "AdminOverride", arg: string }`. Server validates player distance to terminal, `corpseCredits >= price`, `serverUnique` lock for *Sword of Kings*, or `literacyTier >= 2` for raw queries. |
| `WorldStateBroadcast` | `RemoteEvent` | S -> C | Announces Peace Crises, *Sword of Kings* minting/holder updates, and **Banana Wars** world-state transitions. |

### 5.1 Corpse Physics & Network Ownership
- When a monkey dies, `CorpseService` spawns a low-cost collision-simplified **Carcass Model** tagged `MonkeyCarcass` with attributes `EssenceValue`, `PrimaryAspect`, `VictimUserId`, and `ExpiryTime` (`180s`).
- While lying on the ground or sliding along a `ReceivingConveyor`, **Server** retains network ownership so conveyor intake detection (`Touched` / spatial `GetPartBoundsInBox` tick at 10 Hz) cannot be spoofed by clients.
- When picked up by a carrier, the carcass attaches via a server-created rigid/ragdoll `WeldConstraint` to the carrier's free hand/tail or towed `WoodenLitter`, applying the deterministic movement penalty on both client and server.

---

## 6. Persistence (`PlayerDataService.luau`)

- Uses Roblox `DataStoreService` (`DataStore: "MonkeylanderProfiles_v1"`) with **Session Locking** (`activeServerJobId` + `lastHeartbeatOsTime`) to prevent item/credit duplication across server hops.
- **Auto-Save Cadence**: Every `120s`, immediately on high-value transactions (*Sword of Kings* / *Monkey King's Sword*), and on `Players.PlayerRemoving` + `game:BindToClose`.
- **Server-Unique Items** (*The Sword of Kings*): Stored as a **Session Relic** rather than permanent inventory bloat—buying it grants a permanent *Royal Contender* badge/unlock in the profile, while the physical sword itself exists once per server and drops onto the battlefield if the wielder falls or disconnects.

---

## 7. Verification Strategy: Lune Tests vs. Studio Playtests

### 7.1 Mandatory Headless Lune Test Suite (`.\scripts\test.ps1`)
Every PR / milestone commit must include fast unit tests in `tests/` covering:
1. **`limb_budget_test.luau`**:
   - Verifies equipping 1, 2, 3, 4, and 6 weapons transitions `StanceId` accurately.
   - Verifies `QuadWielder` returns `freeClimbSpeed == 0` without *Blade-Anchor* and `> 0` with *Blade-Anchor*.
   - Verifies `HexWielder` forces `CartwheelBlitz` locomotion and blocks corpse pickup (`canCarryCorpse == false`).
2. **`combat_resolver_test.luau`**:
   - Verifies `160ms` directional Perfect Parry succeeds on matching vector (`Left` vs `Left`) and fails on mismatched vector (`Left` vs `Vertical`) or expired window (`175ms`).
   - Verifies `Balanced Dueling Sword` extends parry window to `195ms`.
   - Verifies multi-channel independence (Channel 1 parrying does not cancel Channel 3 active cleave at Tier 4+ Essence).
   - Verifies Scavenged vs. Manufactured Steel chip damage and Poise break thresholds.
3. **`essence_calculator_test.luau`**:
   - Verifies diminishing returns curve, Tier 1–5 scale boundaries (`0.90x` to `1.50x`), same-victim anti-farming cooldown zeroing, and Aspect Lineage shard inheritance.
   - Verifies Philosophy/Literacy progression works with `0` corpses consumed.
4. **`merchant_economy_test.luau`**:
   - Verifies catalog prices match canonical lore (`Short Sword = 1`, `Long Sword = 2`, `Reinforced Armor = 3`, `Balanced Dueling Sword = 4`, `Sword of Kings = 12`, `Monkey King's Sword = 1000`).
   - Verifies fruit/stone offerings return `REJECTED` with `0` credit change.
   - Verifies rolling 5-minute carcass drop (`< 60%` quota) triggers Peace Crisis stimulus and prevents minting a second *Sword of Kings* when one is already active.

### 7.2 Roblox Studio Playtest Checklist (Visual & Feel Sign-Off)
Static analysis (`.\scripts\check.ps1`), Lune tests (`.\scripts\test.ps1`), and `.rbxl` builds (`.\scripts\build.ps1`) cannot verify 3D primate game feel. Before closing gameplay milestones, playtest in Roblox Studio (`rojo serve`) to verify:
- **Camera Readability**: Inverted tail-hanging and high-speed rafter sword clashes never clip into walls or induce nauseating camera gimbal flips.
- **Branch & Rafter Snap Feel**: Narrow I-beam duels feel responsive without magnetic "stuck" edges when intentionally leaping off.
- **Parry Audio/Visual Juice**: `160ms` parries feel fair under simulated Studio incoming replication lag (`100ms`), with unmistakable metallic spark readability against dark industrial backgrounds.
- **Conveyor Physical Comedy**: Placing a corpse on Processing Facility 3's belt—or having a banana/wooden idol rejected back at your head—reads clearly and hits the deadpan tone of *The Monkey Farm*.

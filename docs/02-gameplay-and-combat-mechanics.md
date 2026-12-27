# MONKEYLANDER — Primate Locomotion & Multi-Limb Combat Specification

## 1. The 6-Slot Primate Limb Budget Model

Every monkey character possesses **6 anatomical equipment/grip slots**. Equipping a weapon into a slot converts that appendage from a **Locomotion Grip** into an **Offensive/Defensive Combat Channel**.

### 1.1 Anatomical Slot Table

| Slot ID | Anatomical Appendage | Default Free Utility (Unarmed) | Armed Combat Role |
| :--- | :--- | :--- | :--- |
| `RightHand` | Primary Upper Limb | Primary climb grip, brachiation lead, throw/carry | Primary directional slash/thrust & active parry |
| `LeftHand` | Secondary Upper Limb | Off-hand climb grip, shield/corpse support, ledge catch | Off-hand combo follow-up, dual-parry, or shield block |
| `RightFoot` | Primary Lower Limb | Bipedal sprint propulsion, branch balance, wall push | Inverted slash, leaping talon-cleave, blade-anchor hook |
| `LeftFoot` | Secondary Lower Limb | Bipedal sprint propulsion, branch balance, wall push | Sweeping low arc, handstand guard, blade-anchor hook |
| `Tail` | Prehensile Tail | Inverted branch hang, balance stabilizer (+35% narrow-beam stability), item snatch | 360° whip-slash, blind-spot auto-deflect (*Unexpected Fifth Sword*) |
| `Mouth` | Jaws | Bite grapple / consumable eating / vocal war-cry | Desperation 6th blade hitbox during spins & cartwheels (*Hex-Wielder* only) |

---

## 2. Weapon Count vs. Locomotion Matrix

Let:
- $N_{\text{limb}}$ = number of armed Hands + Feet ($0 \le N_{\text{limb}} \le 4$)
- $F_{\text{limb}} = 4 - N_{\text{limb}}$ = free climbing limbs
- $T_{\text{free}} \in \{0, 1\}$ = `1` if `Tail` is unarmed, `0` if wielding a Tailblade
- $M_{\text{armed}} \in \{0, 1\}$ = `1` if `Mouth` holds a blade

### 2.1 Locomotion Capability Formulas (Pure `LimbBudget.luau` Spec)

| Metric | Formula / Rule | Gameplay Consequence |
| :--- | :--- | :--- |
| **Base Ground Sprint Speed** | `24 * (1 - 0.12 * ArmedFeetCount) + AgilityBonus` studs/s *(unless Cartwheel Mode active)* | Arming feet makes normal upright running awkward; encourages handstands, leaps, or blade-hooks. |
| **Free Climb Speed** | `22 * (F_limb / 4) + (4 * T_free)` studs/s *(requires `F_limb >= 2`)* | 1-Sword (`F=3` + tail) climbs fastest (`20.5` studs/s). Quad-Wielder (`F=0`) **cannot** free-climb normally (`0` studs/s). |
| **Blade-Anchor Climb Speed** | Unlocked via *Blade-Anchor Technique* when `N_limb >= 3`: `18 + 2 * EssenceCoordTier` studs/s | Monkey stabs two swords into wood/concrete/steel surfaces as pitons while attacking with remaining free blades! |
| **Brachiation (Swing) Chain** | Requires `FreeHands >= 1` OR `T_free == 1` OR *Hook-Blade Mastery* | Tail-free duelists can hang and swing freely even with both hands armed. |
| **Cartwheel Locomotion** | Triggered automatically when `N_limb == 4` and `M_armed == 1` (Hex-Wielder) | Replaces walk/run with continuous `30` studs/s gyroscopic cartwheels; grants passive projectile deflection while draining `6` Stamina/s. |
| **Corpse Carrying** | Single corpse requires **1 Free Hand** (or **Free Tail** drag at `-25%` speed); Wooden Platform requires **2 Free Hands** (carries up to 3 corpses). | Quad/Hex-Wielders must sheathe limb blades to haul carcasses to FARMER-7 terminals! |

---

## 3. 3D Primate Locomotion State Machine

```mermaid
stateDiagram-v2
    [*] --> GroundedBipedal
    GroundedBipedal --> QuadrupedGallop : Sprint (FreeHands >= 1, FreeFeet == 2)
    GroundedBipedal --> HandstandWalk : Toggle Inverted Stance (ArmedFeet == 2, FreeHands == 2)
    GroundedBipedal --> CartwheelBlitz : Move Input (Hex-Wielder Active)
    GroundedBipedal --> AirborneLeap : Jump / Charged Essence Leap

    AirborneLeap --> SurfaceCling : Touch ClimbableSurface (F_limb >= 2 or BladeAnchor)
    AirborneLeap --> BrachiationSwing : Grab BrachiationBar / DynamicSwingLine
    AirborneLeap --> TailHang : Tail-Latch Overhead Bar (T_free == 1)
    AirborneLeap --> VaultMount : Collide with Large Enemy / Boss

    SurfaceCling --> WallRun : Lateral Sprint Input + Stamina > 0
    SurfaceCling --> BladeAnchorClimb : Alternating Attack/Climb Input (Quad-Wielder)
    SurfaceCling --> AirborneLeap : Wall Kick-Off

    BrachiationSwing --> AirborneLeap : Release at Apex (Momentum Boost x1.35)
    BrachiationSwing --> TailHang : Brake & Invert
    TailHang --> AirborneLeap : Drop / Whip-Launch
```

### 3.1 Key Movement Mechanics & Tuning Constants
1. **Charged Essence Leap**: Tapping Jump performs a crisp `22`-stud hop; holding Jump for `0.35s` channels Essence into legs/arms to launch up to `35–65` studs (scaling logarithmically with Essence Tier) directly toward the camera reticle.
2. **Narrow-Beam Auto-Balance**: Tree branches and steel I-beams (`Width < 2.5 studs`) use soft capsule snap-assist so high-speed sword duels on rafters feel heroic rather than slippery—*until* a fighter suffers a **Poise Break**, which strips snap-assist and sends them tumbling off the beam.
3. **Inverted Combat Parity**: Hanging from a `BrachiationBar` by the tail (`TailHang`) or hooking underside walkways with four curved blades flips the character's local `UpVector` while keeping the camera smooth and readable, allowing full directional attacks and parries upside down.

---

## 4. Combat Specializations & Stance Archetypes

Players are never locked into rigid classes at character creation; instead, their active **Specialization Stance** emerges dynamically from their **6-Slot Loadout** plus **Inherited Techniques**:

| Specialization | Active Weapon Slots | Free Locomotion Slots | Strengths & Weaknesses | Signature Technique |
| :--- | :--- | :--- | :--- | :--- |
| **Single-Blade Acrobat** | `1 Hand` | `1 Hand, 2 Feet, Tail` | Maximum climb/swing speed, can carry a corpse while fighting one-handed, huge dodge distance; lower raw DPS. | **Canopy Guillotine** *(high-velocity drop cleave from branch swing)* |
| **Dual-Wielder** | `2 Hands` | `2 Feet, Tail` | Ideal all-rounder; full bipedal sprint, tail-hang, and wall-scramble; rapid 2-channel cross-parry and twin combos. | **Scissor Riposte** *(simultaneous block + off-hand counter-cut)* |
| **Tailblade Duelist** | `1 Hand + Tail` *(or `2 Hands + Tail`)* | `1–2 Hands, 2 Feet` | Unmatched 360° defense; attacks while hanging from branches by free hand/feet; punishes flankers automatically. | **The Unexpected Fifth Sword** *(concealed zero-telegraph tail thrust through guard clashes)* |
| **Quad-Wielder** | `2 Hands + 2 Feet` | `Tail Only` | Overwhelming 4-channel offense, handstand/inverted transitions, spherical hitbox coverage; zero conventional climbing without *Blade-Anchor*. | **The Monkey Blender** *(360° multi-axis tornado spin hitting 12 times over 1.8s across ground or air)* |
| **The Hex-Wielder** | `2 Hands + 2 Feet + Tail + Mouth` | `NONE (0 Free Slots)` | Absurd peak lethality, passive projectile cut-down, unstoppable momentum; cannot climb ladders, open doors, or carry corpses without sheathing; moves solely via cartwheels. | **The Sixfold Banana Judgment** *(high-altitude cartwheel dive-bomb unleashing 6 synchronized Crescent Slashes on impact)* |

---

## 5. Directional Swordfighting Mechanics

### 5.1 Three-Axis Directional Guard & Attack System
Combat operates on **3 directional vectors** determined by camera movement / WASD flick (or right-stick / mouse delta lock-on):
- **`Left` (Port Arc)**
- **`Right` (Starboard Arc)**
- **`Vertical` (Overhead Chop when upright / Rising Fang when inverted)**

### 5.2 Core Combat Timings & Resolution Rules
All timings are evaluated deterministically in `CombatResolver.luau` at 60 Hz logic equivalents (with server lag-compensated validation window):

| Action | Startup | Active Window | Recovery | Stamina Cost | Mechanical Effect |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Light Slash** | `0.18s` | `0.12s` | `0.22s` | `10` | Fast directional cut; chains across equipped weapon channels (`HandR -> HandL -> FootR -> FootL`). |
| **Heavy Cleave** | `0.42s` | `0.16s` | `0.38s` | `24` | High Poise damage (`35`); breaks passive guard if unparried; embeds blade into climbable walls if missed close! |
| **Feint Cancel** | `0.05s` *(during startup)* | — | `0.10s` | `12` | Cancels attack before Active Window to bait enemy parry; shifts immediately into new direction. |
| **Directional Guard** | `0.06s` | Continuous | `0.10s` | `0` *(+Poise hit)* | Holding block in matching direction negates HP damage, costs `18` Poise. |
| **Perfect Parry** | `0.00s` | **`0.16s`** *(matching vector)* | `0.14s` *(on whiff)* | `0` *(refunds `15`)* | Matching attack direction within `160ms` of impact emits loud steel ring + sparks, deals **`45` Poise Damage** to attacker, and opens a `0.5s` **Riposte Window**. |
| **Acrobatic Dodge / Vault** | `0.04s` | `0.20s` *(i-frames vs horizontal)* | `0.16s` | `18` | Vaults over low sweeps or kicks off an opponent's chest into nearby branches. |
| **Tail / Grapple Throw** | `0.26s` | `0.10s` | `0.35s` | `20` | Requires `1 Free Hand` or `Free Tail`; breaks passive block and hurls enemy horizontally/downward (`28` studs impulse—lethal near rafters/fences!). |

### 5.3 Multi-Channel Independent Coordination (High-Essence Mechanic)
At high Essence Coordination tiers (and maximized via **`UNREASONABLE NUMBER OF SWORDS`** from defeating *The Fourth Hand*), armed limbs operate on **overlapping state timelines** instead of locking the entire character into a single animation state:
- **Channel A (`RightHand`)** can execute a `Perfect Parry` **while** **Channel B (`LeftFoot`)** is mid-startup on a `Heavy Cleave`, and **Channel C (`RightFoot` + `LeftHand`)** remain anchored into a vertical wall.

---

## 6. Health, Poise, Stamina & Weapon Durability/Quality

- **Vitality (HP)**: Base `100`, scales up to `350` with absorbed Raw Essence (with larger hitbox tradeoff!).
- **Poise (Balance Meter)**: Base `100`, regenerates `15/s` after `1.5s` of not taking hits. Reaching `0` Poise triggers **Stagger (`1.1s`)** on flat ground or **Grip Loss (Fall)** when clinging to walls/rafters.
- **Stamina**: Base `100`, regenerates `28/s` when grounded or `14/s` while hanging/clinging. Reaching `0` prevents sprinting, blade-anchoring, and feinting for `1.2s`.
- **Weapon Integrity (Scrap vs. Manufactured Steel)**:
  - **Scavenged Weapons** (sharpened rebar, aluminum vent blades) suffer **Chip Damage** when parrying heavy steel and can fracture temporarily until hammered straight.
  - **FARMER-7 Manufactured Weapons** (bought with corpses) boast superior **Steel Grade**, zero chip damage, higher Poise break multipliers, and pristine acoustic resonance on parry.

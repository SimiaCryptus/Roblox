# MONKEYLANDER — Master Game Overview & Implementation Roadmap

> *"Forget the farming simulator. You're a monkey with a sword. There can be only one."*

## 1. Executive Summary

**MONKEYLANDER** is a third-person vertical action RPG and territorial swordfighting game built on Roblox in strict, vanilla typed Luau (`--!strict`). Set in the overgrown industrial ruins of an automated agricultural complex (**Facility 07**, managed by the robotic intelligence **FARMER-7**), players control an awakened survivor of the Monkey Flu. Starting with a scrap metal shard and minimal **Essence**, players duel rival monkey warriors across treetops, barn rafters, and factory gantries—choosing with every victory whether to **consume the fallen for Essence** (inheriting their skills, traits, and royal claims) or **haul their corpses to the Iron Merchant** in exchange for high-grade steel weaponry.

---

## 2. Core Design Pillars

1. **Limb-Budgeted Primate Locomotion & Combat**
   Every monkey body has **six functional slots**: two hands, two feet, a prehensile tail, and a mouth. Equipping a weapon into a limb increases offensive channel count and unlocks radical fighting styles (Dual-Wielder, Tailblade Duelist, Quad-Wielder, Hex-Wielder), **at the direct cost of conventional climbing and swinging limbs**—until the player masters weapon-assisted locomotion (e.g., blade-anchoring into walls or cartwheel blitzing).
2. **Vertical 3D Swordplay**
   Arenas are never flat. Fights transition fluidly from forest floors to swinging industrial chains, barn rafters, electrified fences, and robotic crane arms. Combat works upright, wall-clinging, brachiating, and inverted.
3. **The Cannibal vs. Capitalist Dilemma (Consume vs. Sell)**
   A defeated monkey yields **one corpse**. Consuming it grants permanent **Essence** and **Inherited Aspects** (techniques, agility, literacy, territorial claims). Delivering it physically to a FARMER-7 Receiving Conveyor yields **Corpse Credits** used to buy superior steel weapons and armor. You cannot do both with the same body—and carrying corpses makes you a target.
4. **Emergent Factional Warfare & The Iron Merchant's Invisible Hand**
   Seven distinct Monkey Kingdoms vie for territory while FARMER-7 monitors global mortality rates. Whenever peace breaks out and corpse deliveries drop, FARMER-7 triggers **Market Stimulus Events** (such as auctioning unique contraband like *The Sword of Kings*) to destabilize alliances and restart wars.
5. **Satirical Sci-Fi Narrative With Meaningful Endgame Agency**
   Players who absorb Philosopher Essence gain **Literacy**, allowing them to read FARMER-7's raw English terminal logs instead of monkey pictograms, uncover the truth of the underground frozen meat warehouses, join or crush **Ash's Abolitionist Revolution**, or claim **The Monkey King's Sword** (1,000 corpses).

---

## 3. Target Roblox Session & Multiplayer Structure

| Parameter | Target Specification |
| :--- | :--- |
| **Genre** | Third-Person Vertical Action RPG / Extraction-Brawler Hybrid |
| **Server Size** | **16–24 Players** per server instance + active NPC Kingdom patrols, bosses, and delegations |
| **Camera** | Custom Third-Person Lock-On & Free-Aim Primate Camera (supports inverted hang & rapid vertical pitch) |
| **PvE / PvP Balance** | **Hybrid Open-World Zones**: Outer Enclosures feature PvE skirmishes and optional dueling; Central Industrial Zones, Processing Conveyors, and Kingdom Thrones enable full PvP corpse-looting and territorial claims |
| **Session Loop** | **15–30 min core loop**: Spawn -> Skirmish/Raid -> Decide (Consume Essence vs. Haul Corpse to Terminal) -> Upgrade Stance/Gear -> Challenge Boss or Territory King |
| **Death & Persistence** | Permanent character unlocks (techniques, literacy, weapon schematics, faction titles) persist; on death, your physical corpse drops in-world carrying a fraction of **Unbanked Essence** (20%, capped), creating high-stakes corpse commerce without frustrating full-wipe resets (anti-farming cooldowns prevent friend-feeding exploits) |

---

## 4. Core Gameplay Loop

```
          ┌───────────────────────────────────────────────────┐
          │   1. EXPLORE & TRAVERSE VERTICAL ENCLOSURES       │
          │   (Brachiate, climb, raid Kingdom outposts/PvP)   │
          └─────────────────────────┬─────────────────────────┘
                                    ▼
          ┌───────────────────────────────────────────────────┐
          │   2. DIRECTIONAL MULTI-LIMB SWORD DUEL            │
          │   (Parry, feint, sever poise, defeat rival)       │
          └─────────────────────────┬─────────────────────────┘
                                    ▼
          ┌───────────────────────────────────────────────────┐
          │   3. THE CORPSE DECISION (1 Body = 1 Choice)      │
          └───────────┬───────────────────────────┬───────────┘
                      │                           │
         [CONSUME IN FIELD]              [HAUL TO CONVEYOR]
                      ▼                           ▼
┌───────────────────────────────────┐ ┌───────────────────────────────────┐
│ 4A. ABSORB ESSENCE & ASPECTS      │ │ 4B. IRON MERCHANT TRANSACTION     │
│ • +Raw Essence (size, strength)   │ │ • Deposit body on receiving belt  │
│ • Inherit Combat Technique        │ │ • Earn Corpse Tally / Credits     │
│ • Inherit Mobility / Literacy     │ │ • Buy Swords, Armor, Crowns       │
│ • Inherit Royal Territory Claim   │ │ • Feed FARMER-7's quota           │
└─────────────────┬─────────────────┘ └─────────────────┬─────────────────┘
                  └─────────────────┬───────────────────┘
                                    ▼
          ┌───────────────────────────────────────────────────┐
          │   5. RECONFIGURE 6-SLOT LIMB LOADOUT              │
          │   (Balance weapon count vs. locomotion style)     │
          └─────────────────────────┬─────────────────────────┘
                                    ▼
          ┌───────────────────────────────────────────────────┐
          │   6. ENDGAME CONVERGENCE                          │
          │   • Path A: The Supreme Supplier (1,000 Monkeys)  │
          │   • Path B: Ash's Reclassification (Grow Bananas) │
          │   • Post-World Event: The Banana Wars             │
          └───────────────────────────────────────────────────┘
```

---

## 5. Specification Document Index

The complete implementation specification is organized into five modular documents under `docs/`:

| Document | Scope |
| :--- | :--- |
| [`00-overview-and-roadmap.md`](./00-overview-and-roadmap.md) | Vision, pillars, multiplayer structure, core loop, and phased engineering milestones |
| [`01-lore-and-worldbuilding.md`](./01-lore-and-worldbuilding.md) | Canonical timeline, FARMER-7 characterization, the 7 Kingdoms, map topology, NPCs, and legendary bosses |
| [`02-gameplay-and-combat-mechanics.md`](./02-gameplay-and-combat-mechanics.md) | 6-slot limb allocation model, 3D primate locomotion state machine, directional sword combat, stances, and boss mechanics |
| [`03-essence-economy-and-progression.md`](./03-essence-economy-and-progression.md) | Essence math, aspect inheritance trees, physical corpse logistics, FARMER-7 market catalog, dynamic war-stimulus events, and endgame branches |
| [`04-technical-architecture.md`](./04-technical-architecture.md) | Strict Luau module layout (`src/shared`, `src/server`, `src/client`), custom rig/IK architecture, networking & anti-cheat, DataStore schema, and Lune unit-test strategy |

---

## 6. Phased Implementation Roadmap

In alignment with `AGENTS.md`, every milestone must pass `.\scripts\check.ps1`, `.\scripts\test.ps1`, and `.\scripts\build.ps1`, followed by a verified Git checkpoint and targeted Roblox Studio playtesting.

### Phase 1: Pure Domain Foundation (`src/shared/` + `tests/`)
- Define strict Luau types for **Limb Slots**, **Weapon Definitions**, **Locomotion States**, **Combat Stances**, **Essence Profiles**, and **Terminal Catalogs**.
- Implement pure, deterministic calculation modules:
  - `LimbBudget.luau` (computes grip count, climb speed, swing capability, and stance classification from equipped slots).
  - `CombatResolver.luau` (directional parry windows, poise damage, multi-channel attack resolution, stamina costs).
  - `EssenceCalculator.luau` (diminishing returns, morphological scale curves, aspect inheritance rolls, anti-boost validation).
  - `MerchantEconomy.luau` (FARMER-7 catalog pricing, peace-index tracking, stimulus trigger logic).
- Achieve 100% Lune unit test coverage across all formulas before touching Roblox `Workspace` instances.

### Phase 2: Primate Rig & Vertical Locomotion Prototype (Vertical Slice A)
- Build custom 6-attachment Primate Rig (`RightHandSocket`, `LeftHandSocket`, `RightFootSocket`, `LeftFootSocket`, `TailTipSocket`, `JawSocket`).
- Implement `LocomotionController` on client with server kinematic validation:
  - Grounded sprint/leap, surface climbing (tagged climbable geometry), branch running, brachiation/tail-swing, and inverted ceiling hang.
  - Weapon-count locomotion modifiers (1–2 swords free climb vs. 4-sword blade-anchor climbing vs. 6-sword continuous cartwheel locomotion).
- Build greybox test arena (**Enclosure 6 Greybox**) with trees, rafters, swinging chains, and electrified fences.

### Phase 3: Directional Multi-Limb Sword Combat (Vertical Slice B)
- Implement 3-direction + overhead/thrust melee state machine (`Left`, `Right`, `Overhead` / `Inverted Sweep`).
- Implement timed parry, clash sparks, poise break, and signature specialization skills:
  - *Dual-Wielder*, *Tailblade Duelist* (*The Unexpected Fifth Sword*), *Quad-Wielder* (*The Monkey Blender*), and *Hex-Wielder* (*The Sixfold Banana Judgment*).
- Add server-authoritative raycast/boxcast hit validation with client timestamp rewind buffering.

### Phase 4: Essence Absorption & Corpse Conveyor Loop (Vertical Slice C)
- Spawn physical ragdoll/carryable **Monkey Carcass** props on NPC/player defeat.
- Build field consumption channel (hold interact -> absorb Essence & Aspect traits) vs. physical carrying (encumbrance, wooden litter multi-corpse sleds).
- Build **Processing Facility 3 Receiving Terminal**: physical conveyor belt, pictographic vs. English CRT terminal UI, FARMER-7 monotone audio/text feedback, weapon dispensing chute.

### Phase 5: The Seven Kingdoms, AI Warriors & Bosses (Alpha)
- Construct the interconnected Facility 07 world map (7 Kingdom territories + Central Processing Hub + Underground Cryo-Warehouses).
- Implement AI Monkey Archetypes (Brawler, Spearman, Scout/Spy, Philosopher, Royal Guard) using shared `CombatResolver` rules.
- Implement Legendary Boss encounters:
  - **The Fourth Hand** (inverted rafters quad-wielder; unlocks *Unreasonable Number of Swords*).
  - **King M-8841 of the Northern Iron Crown** & **Commander M-2207 of the Southern Phalanx**.

### Phase 6: Dynamic Peace Crises, Literacy Questline & Endgame (Beta -> Launch)
- Activate server-wide **FARMER-7 Peace Monitor**: detects low mortality intervals and auctions unique contraband (*The Sword of Kings*).
- Implement **Literacy & Ash's Revolution**: translating terminal screens, sneaking into Cryo-Warehouse Sublevel 4, administrative terminal confrontation (`GROW BANANAS`), and the **Banana Wars** server world-state shift.

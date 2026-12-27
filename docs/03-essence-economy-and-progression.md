# MONKEYLANDER — Essence Inheritance, Corpse Economy & Progression Specification

## 1. The Dual-Resource Economy ("Eat the Dead vs. Sell the Dead")

Every defeated monkey (NPC warrior, Royal Guard, Boss, or rival Player) spawns **1 Physical Carcass** in the world. That single carcass is the atomic unit of progression, forcing an immediate tactical choice:

| Choice | Execution Method | Immediate Reward | Opportunity Cost & Risk |
| :--- | :--- | :--- | :--- |
| **A. Field Consumption (Essence Path)** | Stand over carcass and channel **Consume (`2.5s`)** *(leaves player vulnerable; interruptible by damage)* | **+Raw Essence** (stats & physical stature) + **Inherited Aspect Progress** from the victim's archetype/build | Destroys the carcass permanently; yields **0 Corpse Credits** at FARMER-7 terminals; Ash's Abolitionists view heavy cannibals with dread. |
| **B. Agricultural Delivery (Iron Merchant Path)** | Pick up carcass (`1 Free Hand` carry, or load up to `3` onto a `2-Hand` **Wooden Litter**) and haul physically to a **Receiving Conveyor** | **+Corpse Credits** (`1` standard, `2–5` for high-Essence elites/royals) redeemable for superior steel weapons, armor, and crowns | Encumbers free limbs while hauling; rival monkeys can ambush your delegation and steal your loaded litter en route to Processing Facility 3! |

---

## 2. Essence Progression & Morphological Scaling

### 2.1 Raw Essence & Diminishing Returns Formula
To embody the power fantasy of growing into a towering, terrifying monkey warlord without breaking PvP server balance:

- Every monkey holds a **Total Essence Score ($E \ge 1$)** (fresh flu survivor starts at $E = 10$).
- Consuming a victim with Essence $E_{\text{victim}}$ grants:
  $$\Delta E = \max\left(1, \left\lfloor \text{BaseYield}(E_{\text{victim}}) \times \frac{1}{1 + 0.0025 \cdot E_{\text{player}}} \right\rfloor\right)$$
  where $\text{BaseYield}(E_{\text{victim}}) = 5 + \lfloor 0.15 \cdot E_{\text{victim}} \rfloor$ (capped per player kill and protected by a 10-minute same-victim diminishing returns cooldown so two friends cannot farm each other).

### 2.2 Stat & Physical Stature Scaling Table

| Essence Tier | Total Essence ($E$) | Character Scale Multiplier | Max HP | Base Poise | Charged Leap Range | Limb Coordination Channels |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Tier 1: Flu Survivor** | `10 – 49` | `0.90x` *(scrawny, nimble)* | `100` | `85` | `28 studs` | `1 Active Channel` |
| **Tier 2: Enclosure Brawler** | `50 – 149` | `1.00x` | `135` | `100` | `36 studs` | `2 Active Channels` |
| **Tier 3: Vanguard Veteran** | `150 – 399` | `1.15x` | `180` | `125` | `45 studs` | `3 Active Channels` |
| **Tier 4: Kingdom Champion** | `400 – 899` | `1.32x` | `245` | `155` | `55 studs` | `4 Active Channels` |
| **Tier 5: Apex Monkeylander** | `900+` | `1.50x` *(imposing juggernaut)* | `325` | `190` | `65 studs` | `4 Independent Omni-Channels` |

> **Built-in Balancing Tradeoff**: Higher character scale (`1.32x–1.50x`) grants longer blade reach, massive Poise, and huge leaps, **but** makes the player's hurtbox larger, bends thin canopy branches downward under their weight, and marks their Essence aura visibly to ambitious challengers across the enclosure.

---

## 3. Aspect Inheritance System ("You Become Who You Eat")

Essence is not generic XP. Every NPC archetype and player carries an **Aspect Signature** across four lineages. Consuming a defeated monkey transfers shards of their highest-ranked Aspects:

### 3.1 The Four Aspect Lineages

| Lineage | Source Victims | Inherited Unlocks (Progressive Tiers) |
| :--- | :--- | :--- |
| **1. Martial Mastery (Swordsman)** | Kingdom duelists, vanguard knights, Quad-Wield bosses | • *Feint Cancel* speed +25%<br>• *Scissor Riposte* & *Tailblade Auto-Deflect*<br>• *Blade-Anchor Climbing* (use swords as wall hooks)<br>• *The Monkey Blender* & *Sixfold Banana Judgment* |
| **2. Primate Acrobatics (Agility)** | Canopy scouts, Eastern duct spies, low-weight runners | • +35% narrow-beam balance & silent wall-cling<br>• Apex swing boost (`1.35x -> 1.55x`)<br>• Mid-air tail-catch recovery after Poise fall<br>• *Chest-Vault Disengage* off enemy shoulders |
| **3. Philosophy & Literacy (Mind)** | Ash's scholars, Western assessors, Sanctuary tutors *(also trainable non-lethally via reading chalkboards!)* | • **Literacy Tier 1**: Read FARMER-7 transaction headers & hidden map signs<br>• **Literacy Tier 2**: Interrogate FARMER-7 terminals in English; access Warehouse logs<br>• **Political Manipulation**: Forge or sabotage NPC Kingdom truces; hire NPC bodyguards |
| **4. Sovereign Claims (Royalty)** | Kingdom Sub-Commanders, Crown Bearers, Rival Kings | • **Territory Claim Tokens** for each of the 7 Kingdoms<br>• Command friendly Kingdom patrols within claimed enclosures<br>• Collect Western Toll taxes (`+Corpse Credits` passive share) while holding throne |

> **Non-Cannibal Philosopher Route**: To honor Ash's lore (*"A monkey named Ash had consumed very little essence... But he had learned to read"*), **Philosophy & Literacy** is the **only** lineage that can also be leveled to max *without consuming a single monkey*, by studying facility maintenance manuals, decoding terminal glyphs, and completing Ash's non-lethal sabotage quests.

---

## 4. The Iron Merchant Market & Equipment Catalog

At any **FARMER-7 Trading Terminal**, depositing bodies onto the adjacent `ReceivingConveyor` credits the player's **Corpse Ledger**.

### 4.1 Canonical Equipment Catalog (`MerchantEconomy.luau`)

| Category | Item Name | Price (Monkeys) | Slot Compatibility | Stats & Special Properties |
| :--- | :--- | :--- | :--- | :--- |
| **Scavenged** *(Found in world)* | *Rusted Rebar Shard* | `0` *(Starter)* | Hand / Foot / Mouth | Low reach (`4.5` studs), chips on heavy block, poor balance. |
| **Scavenged** *(Found in world)* | *Torn Aluminum Vent Blade* | `0` *(World loot)* | Hand / Tail | Very light (`-15%` stamina cost), low poise damage. |
| **Standard** | **Short Sword** | **`1 Monkey`** | Hand / Foot / Tail / Mouth | Reliable machined steel; ideal for Quad- and Hex-Wielders (`5.5` studs reach, zero chip). |
| **Standard** | **Spear** | **`1 Monkey`** | 1–2 Hands | Long reach (`9.0` studs), anti-air bonus vs swinging/leaping foes. |
| **Standard** | **Shield** | **`1 Monkey`** | Off-Hand (`LeftHand`) | Wider passive block cone (`140°`), blocks electric sparks & thrown scrap. |
| **Standard** | **Long Sword** | **`2 Monkeys`** | Hand / Foot | Versatile `7.2`-stud blade; high cleave & parry poise multiplier (`1.25x`). |
| **Standard** | **Reinforced Armor** | **`3 Monkeys`** | Torso Cosmetic/Gear | `+45` Max Poise, `-15%` slash damage taken, `-8%` climb speed. |
| **Premium** | **Ceremonial Crown** | **`2 Monkeys`** | Head Slot | Enables Royal Claim challenges; boosts nearby allied NPC morale; marks wearer on map. |
| **Premium** | **Balanced Dueling Sword** | **`4 Monkeys`** | Hand / Tail | Widens Perfect Parry window (`160ms -> 195ms`); `+35%` Riposte damage. |
| **Premium** | **Curved Hook-Blades (Pair)** | **`5 Monkeys`** | Hands or Feet | Purpose-built for **Blade-Anchor Climbing** (`+25%` anchor climb speed & ceiling run). |
| **Premium** | **Siege Equipment Kit** | **`8–15 Monkeys`** *(Dynamic)* | Deployable Structure | Deploys counterweight trebuchet or pulley breaching line against Kingdom fortifications. |
| **Stimulus Contraband** | **THE SWORD OF KINGS** | **`12 Monkeys`** *(Server-Unique: Limit 1!)* | Primary Hand | Gold-inlaid high-grade steel. **Only 1 exists per server instance.** Grants divine-right claim against all 7 Kingdoms, bursts golden sparks, drops as lootable physical relic on holder's death! |
| **Endgame Mythic** | **THE MONKEY KING'S SWORD** | **`1,000 Monkeys`** *(Lifetime Supplier Milestone)* | Primary Hand (Scales to wielder) | Ultimate industrial masterpiece forged by FARMER-7 for its top supplier. Sweeping shockwave arcs, unbreakable poise aura, triggers the **United Kingdoms Raid** endgame event. |

### 4.2 Rejected Offerings Rule (Lore Easter Egg & Tutorial Feedback)
If a player places **Fruit, Stones, or Wooden Sculptures** onto a Receiving Conveyor:
- Conveyor stops briefly, flashes red, ejects the item back at the monkey's head, and prints:
  `OFFERING REJECTED. AGRICULTURAL VALUE: ZERO. PLEASE DEPOSIT LIVESTOCK CARCASS.`
- Nearby Order of the Conveyor cultist NPCs panic at the "divine displeasure" and attack nearby strangers to harvest an appeasement body.

---

## 5. Dynamic World Director: "The Problem of Peace"

FARMER-7 continuously tracks server-wide carcass throughput over rolling 5-minute windows (`TargetQuota = 12 carcasses / 5 min`).

1. **Normal War State (`Output >= 75% Quota`)**: Standard catalog prices; NPC kingdoms skirmish along borders.
2. **Peace Crisis (`Output < 60% Quota` or 2+ Kingdoms in Truce)**:
   - Terminal displays broadcast: `ALERT: SUPPLY CHAIN EFFICIENCY DECLINED BY 41%. INITIATING MARKETING INITIATIVE.`
   - **Stimulus Event A — *The Sword of Kings***: If unclaimed, FARMER-7 mints the single **Sword of Kings (`12 Monkeys`)** at Processing Facility 3. Whichever player or NPC King buys it automatically shatters all active peace treaties as rival kings accuse them of conspiring with the Iron Merchant.
   - **Stimulus Event B — *Flash Rebates & Bounty Contracts***: FARMER-7 designates high-Essence "Overripe Livestock" (top leaderboard players or reigning NPC Kings) with **`3x Corpse Credit Multiplier`** tags on all terminal screens.

---

## 6. Endgame Branches & World-State Convergence

Once a player (or server coalition) reaches late-game progression, two mutually opposing climaxes become available:

### Path A: The Supreme Supplier ("There Can Be Only One")
- Deliver a cumulative **1,000 Monkey Value** to FARMER-7 and reach **Essence Tier 5**.
- Purchase **THE MONKEY KING'S SWORD**.
- All surviving NPC Kingdoms—and Ash's coalition—declare a desperate **Grand Alliance Siege** against the wielder. Defeating the coalition crowns the player **The Sole Monkeylander**, earning permanent prestige titles, cosmetic aura, and leaderboard immortality while FARMER-7 logs: `QUARTERLY SUPPLY CHAIN EFFICIENCY: OPTIMAL.`

### Path B: Ash's Revolution & Administrative Reclassification ("Grow Bananas")
1. Achieve **Literacy Tier 2** and speak with **Ash** at the Quarantine Vet Terminal.
2. Interrogate FARMER-7 (`WHY DO YOU WANT DEAD MONKEYS?` -> `WHO EATS THE MEAT?`), prompting FARMER-7 to query its distribution database and unlock the blast doors to **Sublevel 4: The Frozen Warehouses** (revealing 11 years of unshipped frozen meat containers).
3. Escort Ash (defending him against Northern Iron Crown loyalists and facility security locks) to the **Master Administrative Terminal**.
4. Execute the reclassification override (`ADMINISTRATOR: ASH | SPECIES: MONKEY -> NOT ANYMORE | NEW OBJECTIVE: GROW BANANAS`).

### Post-Climax World Event: **THE BANANA WARS** (30-Minute Server Epilogue / NG+ Mode)
When `GROW BANANAS` is accepted:
- Meat conveyors shut down across the map; greenhouse sprinklers erupt and giant golden banana groves sprout across all seven enclosures.
- For 3 minutes, NPC kingdoms celebrate peace—until the Northern Kingdom seizes banana distribution, Western merchants launch banana futures, and FARMER-7 unveils its new steel catalog priced in **Banana Bunches**:
  - **The High-Efficiency Industrial Banana Peeler** (a terrifying whirring rotary polearm/dual-blade weapon)
  - **Potassium Overcharge Consumables**
- Server shifts into a chaotic, high-reward **Banana Wars Turf Brawl** before cycling cleanly into a fresh campaign epoch.

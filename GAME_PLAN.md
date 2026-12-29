# Obby Chess — Game Design & Technical Plan

> **Source Concept:** [`idea.md`](./idea.md)  
> **Target Platform & Toolchain:** Roblox (strict typed Luau, Rojo, Rokit, Lune headless unit tests)

---

## 1. High Concept & Design Pillars

**Obby Chess** is a 1v1 competitive hybrid of **classical chess** and **head-to-head Roblox obstacle course racing**. Classical chess governs movement, board control, tactics, and win conditions—but captures are never free. Whenever a piece attempts to capture an opposing piece, both players are teleported into a fast-paced **obby duel** chosen by the **attacking piece's class**.

### Core Pillars
1. **Chess Strategy Matters:** Superior positioning, forks, pins, sacrifices, and piece value still drive victory. You cannot win on parkour alone if you blunder into unwinnable tactical positions, and smart chess players can pick favorable class matchups before initiating trades.
2. **Class Asymmetric Parkour:** Each of the six chess piece types has distinct movement physics and a signature obby style. Attacking lets you pick home-turf terrain suited to your piece's stats.
3. **Mirror-Match Spice:** Same-type captures (`Pawn vs. Pawn`, `Rook vs. Rook`, etc.) would otherwise have identical stats, so the **defender receives a random debuff**, preserving attacker initiative in equal trades.
4. **Bridging Both Skill Gaps:** Rarely do two friends have identical chess *and* obby skill. **Agreed obby handicapping** balances parkour skill differences, while built-in **Chess Assistants** warn against blunders and advise on moves.

---

## 2. Core Match Loop

```mermaid
flowchart TD
    A["Pre-Match Setup & Handshake"] -->|"Both players agree on Difficulty, Handicaps & Assistant rules"| B["Chess Board Phase (Active Turn)"]
    B -->|"Chess Assistant evaluates threats & candidate moves"| C{"Player Selects Legal Move"}
    C -->|"Quiet Move (Empty Square / Castling)"| D["Execute Move on Board Immediately"]
    C -->|"Capture Move (Target Occupied / En Passant)"| E["Capture Triggered!"]
    E --> F["Attacker Picks Obby from Attacking Class Pool (5s Draft)"]
    F --> G{"Same Piece Type? (e.g. Knight vs Knight)"}
    G -->|"Yes"| H["Roll Random Mirror Debuff on Defender"]
    G -->|"No"| I["Apply Class Stats + Agreed Player Handicaps"]
    H --> I
    I --> J["Parallel-Lane Obby Race (20–45s)"]
    J -->|"Attacker Wins Race"| K["Capture Succeeds: Defender Removed, Attacker Claims Square"]
    J -->|"Defender Wins Race"| L["Capture Repelled: Attacker Bounces Back + Defender Gains 1 Fatigue"]
    K --> M{"Checkmate / Draw / King Captured?"}
    L --> M
    D --> M
    M -->|"No"| B
    M -->|"Yes"| N["Post-Match Summary & Rematch Handshake"]
```

### Pacing Targets
- **Quiet Chess Turn:** 5–30 seconds (configurable chess clock + optional increment).
- **Obby Draft & Countdown:** ~6 seconds total (pick 1 of 2–3 class courses + debuff reveal + `3-2-1-GO`).
- **Single Obby Duel:** 15–35 seconds average, 45-second hard cap.
- **Full Match Length:** ~8–15 minutes (typically 8–16 contested captures per match).

---

## 3. Chess Framing & Capture Resolution Rules

Classical 8x8 chess rules apply to piece movement, castling, en passant, promotion, check, checkmate, and draw conditions (stalemate, threefold repetition, 50-move rule, insufficient material).

Because captures are contested via obbies, three hybrid rules keep the chess layer healthy and prevent degenerate stalling:

### 3.1 What Happens When a Capture Succeeds vs. Fails?

| Outcome | Board Resolution (Recommended Default: *Classical Repel*) | Why This Works |
| :--- | :--- | :--- |
| **Attacker Wins Obby** | Standard chess capture: defending piece is removed, attacking piece occupies target square (and promotes if a Pawn reaches rank 1/8). | Rewards winning your chosen class obby. |
| **Defender Wins Obby** | **Bounce-Back + Fatigue:** Attacking piece stays on its origin square and **consumes the attacker's turn**. The surviving defender gains **+1 Fatigue stack** (`-5%` speed/jump in future obbies while on the board, capped at 3 stacks) and a **1-turn immunity** against that *exact same attacking piece* unless either piece moves or board check requires it. | Preserves classical board structure without letting one god-tier obby player turtle indefinitely with a single immortal piece against three attackers. |

> **Optional Alternate Rule Preset (*Archon Blitz Mode*):** Selectable in pre-match settings—if an attacker loses the obby, the *attacking piece is destroyed* instead (except a King, which bounces back unless in check). Faster and higher-chaos for casual rematches.

### 3.2 How Check & Checkmate Work
- **Entering / Leaving Check:** Just like classical chess, you **cannot** make a move that leaves your King in check.
- **Capturing Out of Check:** If your King is in check and you attempt to **capture the checking piece** (with your King or another piece), you must **win the capture obby** to complete the rescue:
  - **Win the obby:** The checking piece is captured and check is cleared.
  - **Lose the obby:** Under *Classical Repel*, if you had other legal quiet moves to escape check (blocking or stepping away), your turn ends in a **failed check escape -> Checkmate loss**! This creates dramatic, high-tension tactical choices: *"Do I safely step my King aside, or gamble the match on winning an obby to take their checking Queen?"*
- **Checkmate on the Board:** Delivering a classical checkmate (where the opponent has zero legal moves—neither quiet escapes nor legal capture attempts) wins the game immediately as a **Pure Strategic Checkmate** without needing an obby.

### 3.3 Special Chess Captures
- **En Passant:** Triggers an obby duel (`Pawn vs. Pawn`, so the **Mirror-Match Debuff** always triggers!). If the attacker loses, the en passant opportunity expires naturally as the turn passes.
- **Pawn Promotion with Capture:** Pawn plays the obby using **Pawn class stats** (it hasn't promoted yet!). Upon winning the obby, the player chooses their promotion piece (`Queen`, `Rook`, `Bishop`, or `Knight`).

---

## 4. Piece Classes, Stats & Signature Obbies

Every piece class modifies the player's character controller during obby duels and unlocks its own pool of **Signature Obbies**. When attacking, the attacker chooses from **2–3 courses** belonging to their attacking piece's class (or lets auto-pick choose their favored course if the 5s draft timer expires).

### 4.1 Class Stat Matrix

*(Baseline reference: standard Roblox `WalkSpeed = 16`, `JumpHeight = 7.2`)*

| Piece Class | Archetype | Speed | Jump Height | Air Control / Traction | Class Passive Trait | Signature Obby Category (Chosen When Attacking) |
| :--- | :--- | :---: | :---: | :---: | :--- | :--- |
| **Pawn** | *Agile Sprinter* | `17.5` | `7.5` | High acceleration, compact `0.9x` hitbox | **Quick Recovery:** `-40%` respawn delay after falling | **Dash & Hurdle Lanes:** Disappearing tiles, rhythm hurdles, fast short-sprint splits |
| **Knight** | *Vault Trickster* | `16.0` | `10.5` | Very high mid-air steering | **Double-Hop / L-Vault:** One small mid-air directional boost per jump | **Vertical Pillars & Gap Vaults:** High staggered towers, 90° wrap-around jumps, steep ascents |
| **Bishop** | *Precision Glider* | `18.5` | `7.2` | Laser-tight turning, zero slide | **Feather Glide:** Hold jump in mid-air for `-35%` fall speed | **Diagonal Tightropes & Sweepers:** Angled narrow beams, rotating laser bars, long diagonal glides |
| **Rook** | *Heavy Juggernaut* | `20.0` (max) | `6.6` | Slow acceleration, wide turn arc | **Unstoppable Mass:** `75%` resistance to wind, conveyors & bumper knockback | **Crusher & Conveyor Gauntlets:** Strong headwind bridges, swinging hammers, breakable barricades |
| **Queen** | *Grandmaster Ace* | `19.0` | `9.0` | High air control & crisp traction | **Royal Poise:** Immune to minor platform stagger; balanced top-tier stats | **Grand Medley Courses:** Multi-phase courses mixing vertical vaults, tightropes, and moving hazards |
| **King** | *Royal Tactician* | `15.5` | `7.0` | Rock-steady footing (high friction) | **Second Wind:** 1 automatic void-save teleport per duel before taking a fall penalty | **Fortress Timing Courses:** Falling-tile memory/timing grids, rhythmic trapdoors (rarely seen—only when King attacks!) |

### 4.2 Tactical Matchup Examples
- **Knight attacks Rook:** Knight picks a *Vertical Pillar* course. The Rook's low `6.6` jump height makes vertical climbing much tighter (still completable via lower step-stones, which take a longer route!), giving the Knight a strong structural edge to win a 5-point Rook with a 3-point Knight.
- **Rook attacks Knight:** Rook picks a *Conveyor & Hammer Gauntlet*. The Rook charges straight through headwinds while the Knight must weave around bumpers carefully.
- **Pawn attacks Queen:** Pawn risks only 1 point of material on a snappy *Dash & Hurdle* sprint—even a 35% upset chance has huge expected value on the chessboard!

---

## 5. Mirror-Match Random Debuff System

> *"If a piece attacks a same-type piece, a random debuff is applied to the defending player."*

In classical chess, same-piece exchanges (`Pawn × Pawn`, `Knight × Knight`, `Rook × Rook`, `Queen × Queen`) happen constantly. Without a modifier, both players enter the obby with identical stats, erasing the attacker's tempo advantage.

### 5.1 Debuff Roll & Pool
When `Attacker.PieceType == Defender.PieceType`, a visible **Mirror Match Roulette** spins during the pre-race countdown and applies **one** random debuff to the **Defending Player** for that duel:

| Debuff Name | Effect on Defender | Counterplay / Skill Expression |
| :--- | :--- | :--- |
| **Lead Boots** | `-12%` top WalkSpeed | Requires cleaner racing lines and cutting corners tightly |
| **Heavy Ankles** | `-12%` JumpHeight | Must jump closer to platform edges instead of early safe jumps |
| **Frost Soles** | `-55%` ground friction (slippery stops) | Demands controlled momentum and counter-strafing on small pads |
| **Respawn Tax** | `+1.25s` respawn penalty on falls | Zero-mistake consistency beats risky shortcuts |
| **Mirror Mist** | Fog vignette limits forward sightline to ~45 studs | Tests course reading and reaction speed |
| **Tremor Step** | Mild rhythmic camera shake + narrow-pad wobble | Tests composure on precision beams |

### 5.2 Hard Fairness Invariant
Every course is designed and validated against a **Minimum Capability Envelope**: even with the lowest-jump class (`Rook`), maximum Fatigue, and `Heavy Ankles` active simultaneously, every required jump remains physically clearable (or heavy-class courses provide a slower low-step bypass route). Debuffs reduce margin for error—they never create soft-locks.

---

## 6. Agreed Player Handicapping & Difficulty Tuning

> *"Obby difficulty should also be tunable with agreed player handicapping."*

### 6.1 Parallel Dual-Lane Arena Architecture
Instead of putting both players on a single shared track where difficulty must be identical, every obby arena spawns **two parallel, side-by-side lanes** (separated by a clear 24-stud gap so rivals can see each other racing in real time):
- **Zero Body-Block Griefing:** Players have clear sightlines of their opponent's progress without physics collision exploits.
- **Per-Lane Difficulty Scaling:** Lane A and Lane B instantiate from the same course template, allowing both **global difficulty** and **per-player agreed handicaps** to tune each player's lane cleanly!

### 6.2 Pre-Match Handshake Protocol
Before Move 1 (and optionally renegotiable between rematches), a shared **Match Agreement Panel** lets players configure settings. Changing *any* setting unchecks **Ready** for both players; the match starts only when **both players lock in `Agree & Ready`**.

1. **Global Obby Difficulty (`Casual` | `Standard` | `Master`):**
   - Scales base platform width (`1.25x` / `1.0x` / `0.85x`), moving hazard speed (`0.8x` / `1.0x` / `1.2x`), and checkpoint spacing for both players equally.
2. **Per-Player Obby Handicap (`-3` Challenge to `+3` Assist, per player):**
   - Each assist tier (`+1`, `+2`, `+3`) grants a transparent, stackable package to the assisted player (or inverse challenge to a veteran):
     - **Starting Gate Head-Start:** `+0.75s` per tier earlier gate drop (up to `2.25s`).
     - **Platform Forgiveness:** `+10%` platform width & slower hazard cycle on that player's parallel lane.
     - **Safety Net Tokens:** `+1` auto-recovery void save per tier per duel.
3. **Dynamic Handicap Suggestion:** After a match ends, if one player won `>80%` of obbies while losing or dominating disproportionately, the rematch screen offers a 1-click *"Suggested Handicap Adjustment (+1 Assist)"* that both players can accept or ignore.

---

## 7. Chess Assistant System

> *"Also, chess assistants should be available to warn and advise for the chess moves."*

The Chess Assistant makes the strategic half of the game welcoming to chess newcomers while adding deep **Obby-Chess hybrid insights** even intermediate players will appreciate. Like obby handicaps, allowed Assistant levels are visible and agreed upon during the pre-match handshake (e.g., a novice can use *Full Coach* while an experienced chess player uses *Off* or *Warnings Only*).

### 7.1 Assistant Tiers

| Tier | Capabilities | UI Presentation |
| :--- | :--- | :--- |
| **0. Off (Purist)** | Legal move highlights and Check alert only. | Minimal board dots |
| **1. Threat Guardian (Warnings)** | Intercepts **before move confirmation** if a chosen move: hangs a valuable piece undefended, walks into mate-in-1/2, or allows a free royal fork. Player can click *Play Anyway* or *Cancel*. | Amber/Red warning banner + threat arrow showing opponent's punish move |
| **2. Tactical Coach (Warnings + Advice)** | All *Guardian* warnings, plus an on-demand **"Ask Assistant"** button (or automatic turn hint) showing top 2–3 recommended moves with concise plain-English explanations (*"Develops Knight toward center"*, *"Pins Bishop to King"*, *"Castles King to safety"*). | Up to 3 color-coded board arrows + short coach callout card |
| **3. Obby-Chess Strategist (Hybrid Advisor)** | Combines chess evaluation with **class matchup & risk-reward math**! Evaluates captures using expected material value weighted by class advantage, mirror debuffs, Fatigue stacks, and each player's current match obby win-rate. | Hybrid insight badges on capture targets (e.g., *"Favorable Trade: Pawn risks 1pt to challenge 5pt Rook on Sprint Obby"*) |

### 7.2 Headless Pure-Luau Engine Design
No external API or heavy framework is needed. The assistant lives in `src/shared/chess/` as pure `--!strict` Luau:
- **Board Representation:** Compact 64-square array + piece lists + Zobrist hash / FEN serialization.
- **Tactical Search:** Depth 3–4 minimax with alpha-beta pruning, quiescence search on captures, mobility + piece-square tables (completes in `<5ms` per query in Luau).
- **Hybrid Expected-Value Mode:** Replaces deterministic capture evaluation `Value(Target)` with expected capture outcome:
  $$E[\text{Capture}] = p_{\text{win}} \cdot V_{\text{capture}} + (1 - p_{\text{win}}) \cdot V_{\text{fail}}$$
  where $p_{\text{win}}$ factors in attacking class terrain bonus, mirror-match defender debuff (`+8%`), defender Fatigue stacks, and observed player obby win rate.
- **Rule-Based Move Explainer:** Pattern detectors translate engine deltas into readable tags (`HangingPiece`, `ForkThreat`, `Pin`, `BackRankMateThreat`, `CenterControl`, `HighValueUpsetCapture`) so advice reads like a human coach rather than raw engine centipawns.

---

## 8. Technical Architecture (Repo-Aligned)

Following [`AGENTS.md`](./AGENTS.md), all game rules, chess search, class math, debuff rolling, and state transitions remain in pure `src/shared/` modules without direct `game:GetService(...)` calls so Lune unit tests verify logic offline in milliseconds.

### 8.1 Planned Module Layout

```text
src/
├── shared/
│   ├── Types.luau                  # Shared strict types (MatchState, Piece, ClassStats, HandicapConfig)
│   ├── chess/
│   │   ├── Board.luau              # 8x8 state, FEN import/export, make/unmake move
│   │   ├── MoveGen.luau            # Legal moves, castling, en passant, promotion, check/mate/draw detection
│   │   ├── Assistant.luau          # Alpha-beta evaluator, blunder detector, hybrid EV capture scoring
│   │   └── MoveExplainer.luau      # Converts tactical motifs into human-readable warnings & advice
│   ├── obby/
│   │   ├── ClassStats.luau         # 6 piece class movement profiles & passive definitions
│   │   ├── MirrorDebuffs.luau      # Deterministic-seedable RNG debuff pool & stat modifiers
│   │   ├── HandicapCalc.luau       # Combines base class + fatigue + debuff + difficulty + handicap
│   │   └── CourseCatalog.luau      # Metadata & jump-envelope specs for each class's signature courses
│   └── match/
│       ├── HandshakeState.luau     # Pre-match mutual-ready negotiation state machine
│       └── MatchMachine.luau       # Authoritative phase transitions (Lobby -> ChessTurn -> Draft -> Obby -> PostMatch)
├── server/
│   ├── init.server.luau            # Bootstraps Remotes, MatchService, and ArenaBuilder
│   ├── MatchService.luau           # Server-authoritative match loop, clocks, turn & move validation
│   ├── ArenaService.luau           # Spawns dual-lane procedural/modular courses, applies lane scaling
│   └── ObbyRaceTracker.luau        # Checkpoints, fall respawns, passive triggers, finish line & anti-cheat checks
└── client/
    ├── init.client.luau            # Bootstraps UI, BoardController, and ObbyCharacterController
    ├── BoardView.luau              # 3D interactive chessboard, overhead tactical camera, Assistant arrows
    ├── ObbyController.luau         # Applies client-predicted class passives (Feather Glide, L-Vault) + debuff VFX
    └── ui/
        ├── HandshakeModal.luau     # Agreed handicapping, difficulty & assistant negotiation UI
        ├── ChessHud.luau           # Clocks, captured pieces, Fatigue badges, Assistant warning/coach cards
        └── ObbyHud.luau            # Course draft cards, Mirror Debuff roulette, rival dual-lane progress bar
tests/
├── chess_rules.spec.luau           # Castling, en passant, pins, promotion, checkmate, stalemate, FEN vectors
├── chess_assistant.spec.luau       # Hanging-piece warnings, mate-in-1 alerts, hybrid EV capture advice
├── obby_modifiers.spec.luau        # Class stats + mirror debuffs + handicap stacking + jump-reach safety bounds
└── match_flow.spec.luau            # Handshake reset-on-edit, capture win/repel resolution, check-escape failure
```

### 8.2 Spatial & Camera Layout in Roblox Studio
- **Central Board Plaza (`Y = 0`):** A stylized giant 3D chessboard in a floating sky amphitheater. During the Chess Phase, the camera smoothly tweens to an angled overhead tactical view (`BoardView`), while players' avatars stand on royal podiums flanking the board (or spectators watch from the stands).
- **Elevated Dual-Lane Obby Bay (`Y = 250+`):** Spawned far enough away (or skybox-partitioned) so obby runs never clutter the board view. Modular procedural segments (`StartGate -> Segment 1..N -> FinishCrown`) allow courses to be generated entirely from typed Luau blueprints first (zero mandatory Studio binary `.rbxm` dependencies for MVP!), then visually dressed later in Studio.

### 8.3 Authority & Anti-Exploit Boundaries
- **Chess Authority:** Client sends `{ fromSquare, toSquare, promotionChoice? }`; server re-validates against `MoveGen` and current active player.
- **Obby Authority:** Server controls gate opening timestamps (enforcing handicap head-starts), validates sequential checkpoint touches and minimum plausible segment traversal time based on max class `WalkSpeed`, and adjudicates photo-finish timestamps on the server.

---

## 9. Phased Implementation Roadmap

Each phase ends with a clean verification gate (`.\scripts\check.ps1`, `.\scripts\test.ps1`, `.\scripts\build.ps1`) and an atomic Git checkpoint per [`AGENTS.md`](./AGENTS.md).

### Phase 1 — Pure Chess Core & Match State Machine (`src/shared/` + `tests/`)
- Implement `Board`, `MoveGen`, `HandshakeState`, and `MatchMachine` (including capture interruption, *Bounce-Back + Fatigue*, and check-escape capture resolution).
- Verify all special chess rules (castling rights, en passant, underpromotion, stalemate, repetition) in Lune tests.

### Phase 2 — Chess Assistant & Hybrid Evaluator (`src/shared/chess/`)
- Implement `Assistant` (alpha-beta + tactical threat scan) and `MoveExplainer`.
- Add unit tests proving blunder warnings fire when hanging a Queen/Rook or missing mate-in-1, and verifying hybrid EV capture advice changes based on class/handicap odds.

### Phase 3 — Class Stats, Mirror Debuffs & Handicap Math (`src/shared/obby/`)
- Implement the 6 piece stat profiles, 6 mirror-match debuffs, Fatigue stacking, and handicap/difficulty lane multipliers.
- Write mathematical jump-reach invariant tests confirming every course blueprint in `CourseCatalog` remains clearable under worst-case debuff combinations.

### Phase 4 — Playable 3D Chessboard, Assistant HUD & Handshake UI (`src/server/` + `src/client/`)
- Build the procedural 3D chessboard + piece meshes/models, click-to-move selection, pre-match mutual-ready Handshake UI, and Chess Assistant warning popups + board arrows.
- *Studio Playtest Gate:* Verify full 2-player (and 1-player vs. local bot/dummy) chess flow and assistant readability in Roblox Studio.

### Phase 5 — Dual-Lane Signature Obbies & Class Passives
- Build the modular dual-lane `ArenaService` with at least **12 signature courses** (2 distinct selectable courses per piece class) so attackers have a real tactical choice during the 5-second draft.
- Hook up class passives (`L-Vault`, `Feather Glide`, `Unstoppable Mass`, `Quick Recovery`, `Second Wind`), Mirror Debuff roulette VFX, and live rival progress bar.
- *Studio Playtest Gate:* Tune jump feel, camera framing, debuff fairness, and handicap lane scaling.

### Phase 6 — Solo Practice Bot, Polish & Telemetry
- Add **Solo vs. AI Opponent** mode (uses `Assistant.luau` for chess moves + simulated rival pace runner on the parallel obby lane tuned to chosen difficulty!) so solo players in Roblox can play immediately without waiting for a second human.
- Add sound cues, capture camera transitions, post-match stats (*Chess Accuracy %*, *Obby Win Rate*, *Biggest Upset Capture*), and suggested handicap adjustments.

---

## 10. Open Design Decisions to Confirm

Before starting Phase 1 implementation, let's align on four quick design choices:

1. **Failed Capture Penalty:** Does the recommended default—**Bounce-Back + Turn Spent + Defender Fatigue** (with optional *Archon Counter-Knockout* mode toggle)—match how you envision failed captures?
2. **Solo / Practice Mode Priority:** Should **1-Player vs. Bot** (AI plays chess + paces the second obby lane) be built alongside 1v1 PvP from the start so playtesting in Studio is effortless with one client?
3. **Class Passives vs. Pure Stats:** Do you want each piece class to have the lightweight **active/passive perk** listed in Section 4.1 (e.g., Knight mini double-hop, Bishop slow-fall glide, Rook knockback resistance), or strictly stick to raw `WalkSpeed` / `JumpHeight` / `Friction` stat differences first?
4. **King Captures & Checkmate:** Should classical **Checkmate** win instantly on the board (recommended so chess tactics stay sharp), or should the defending King always get one "Last Stand Royal Obby" chance at steep debuffs?

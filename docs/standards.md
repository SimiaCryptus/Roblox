# Cognotik Roblox — Engineering, Documentation & Catalog Standards

This document defines the repository-wide standards for all Roblox experiences hosted under **SimiaCryptus/Roblox** (`Roblox/<game>/`). It aligns our Roblox projects with the sibling Cognotik portals (`Games/` and `Tools/`) while honoring Roblox's native Luau + Rokit + Rojo + Lune workflow.

The keywords **MUST**, **SHOULD**, and **MAY** are used in the RFC 2119 sense.

---

## Table of Contents

1. [Repository & Submodule Layout](#1-repository--submodule-layout)
2. [Three-Tier Documentation (`entry.json`, `COGNOTIK.md`, `README.md`)](#2-three-tier-documentation-entryjson-cognotikmd-readmemd)
3. [Luau Engineering & Toolchain Standards](#3-luau-engineering--toolchain-standards)
4. [Rojo & Place Configuration Standards](#4-rojo--place-configuration-standards)
5. [Build, Validation & Publishing Scripts](#5-build-validation--publishing-scripts)
6. [Automated Compliance Checking](#6-automated-compliance-checking)

---

## 1. Repository & Submodule Layout

Each Roblox game lives in its own standalone Git repository under `SimiaCryptus/<slug>` (kebab-case) and is mounted as a Git submodule directly under `Roblox/<slug>/` tracking `branch = main`.

### Canonical Game Root Layout

```text
Roblox/<slug>/
├── entry.json              # Catalog sidecar (source of truth for root manifest.json)
├── COGNOTIK.md             # Player-facing catalog guide (rendered in Roblox/index.html)
├── README.md               # Developer/GitHub README (overview, highlights, links)
├── TOOLCHAIN.md            # Standard "How to Use This Project, Repo & Toolchain" guide
├── AGENTS.md               # Always-on Antigravity rules for this game
├── rokit.toml              # Pinned CLI tools (rojo, luau-lsp, selene, stylua, lune)
├── default.project.json    # Rojo DataModel definition
├── selene.toml             # Roblox static analysis config
├── stylua.toml             # Luau formatter config
├── .luaurc                 # Luau LSP mode & aliases
├── fixup.sh                # Standard root auto-fix wrapper (executable)
├── validate.sh             # Standard root non-mutating validation wrapper (executable)
├── deploy.sh               # Standard root deploy wrapper (executable, safe no-op by default)
├── scripts/
│   ├── check.ps1           # Windows Rokit check script (StyLua, Selene, Rojo, Luau LSP)
│   ├── test.ps1            # Windows Lune unit test runner
│   ├── build.ps1           # Windows .rbxl place builder
│   └── publish.ps1         # Open Cloud publisher (requires -ConfirmPublish)
├── src/
│   ├── shared/             # Pure --!strict Luau modules (ReplicatedStorage.Shared)
│   ├── server/             # Authoritative server scripts (ServerScriptService.Server)
│   └── client/             # Client controllers & HUD (StarterPlayerScripts)
└── tests/
    └── run.luau            # Standalone Lune unit test entrypoint
```

### Rules

- **Submodule URLs**: `.gitmodules` MUST use HTTPS (`https://github.com/SimiaCryptus/<slug>.git`) with `branch = main`.
- **Standalone viability**: Every game repository MUST build, lint, and pass its Lune test suite when cloned independently of the parent `Roblox/` repository.
- **No build artifacts in Git**: `.rbxl`, `.rbxlx`, `sourcemap.json`, and `globalTypes.d.luau` MUST remain git-ignored.

---

## 2. Three-Tier Documentation (`entry.json`, `COGNOTIK.md`, `README.md`)

Following the Cognotik Games & Tools convention, each project separates machine-readable catalog metadata, player-facing copy, and developer documentation:

| File | Audience | Purpose |
| :--- | :--- | :--- |
| `entry.json` | Catalog build & indexers | Canonical metadata compiled into root `manifest.json` and `llms.txt` (see [`docs/entry-schema.md`](./entry-schema.md)). |
| `COGNOTIK.md` | Players & catalog visitors | Warm, plain-English game overview with zero assumed CS/Luau jargon. Rendered in the catalog reader modal. |
| `README.md` | Developers & contributors | Project overview, gameplay/engineering highlights, design doc links, and quickstart. |
| `TOOLCHAIN.md` | Developers & contributors | Standardized "How to Use This Project, Repo & Toolchain" guide (Releases, Rokit, Rojo, Lune, CI, Open Cloud). |

### `COGNOTIK.md` Rules

1. **Exact H1 Match**: The top `# <Title>` heading MUST match `entry.json`'s `title` verbatim.
2. **Player-First Tone**: Lead with what the player sees, feels, and does. Avoid exposing internal script names, Luau types, or math notation in the opening pitch.
3. **Recommended Sections** (in order):
   - `# <Game Title>` followed by a bold one-line hook (`**...**`).
   - `## What is this?` — 1–3 jargon-free paragraphs explaining the core experience.
   - `## The idea in brief` — the central design twist explained in everyday language.
   - `## Why it's interesting` — 3–5 bullet points highlighting genuine gameplay hooks.
   - `## Who might enjoy this` — 3–4 bullet points describing players who will click with it.
   - `## Controls & Gameplay` — clear controls and modes.
   - `## Feedback & Ideas on GitHub` — invitation linking to the game's repository.

---

## 3. Luau Engineering & Toolchain Standards

- **Strict Typing**: Every `.luau` file under `src/` and `tests/` MUST begin with `--!strict`.
- **Headless-First Shared Logic**: Core rules, physics math, procedural generation, and state transitions SHOULD live in pure `src/shared/` modules with zero Roblox service dependencies so Lune can execute deterministic unit tests in milliseconds.
- **Pinned Toolchain**: All CLI tools (`rojo`, `luau-lsp`, `selene`, `stylua`, `lune`) MUST be pinned in `rokit.toml`.
- **Formatting & Linting**: Code MUST pass `stylua --check` and `selene` with zero warnings before committing.

---

## 4. Rojo & Place Configuration Standards

- **Project Name**: `default.project.json`'s `"name"` SHOULD match the game's slug or title (not the template placeholder `"roblox-game-test"`).
- **Modern Chat Service**: `default.project.json` SHOULD explicitly configure `TextChatService` (`"ChatVersion": "TextChatService"`) and disable legacy `Chat.LoadDefaultChat` where applicable to avoid deprecated `ChatScript` errors in Studio.
- **Server Authority**: Gameplay state, scoring, economy, and persistence MUST be server-authoritative (`src/server/`). Client scripts (`src/client/`) handle input, camera, HUD, and local presentation only.

---

## 5. Build, Validation & Publishing Scripts

Per `cognotik-sites/docs/build-scripts.md`, both the `Roblox/` umbrella repo and every game submodule MUST expose executable root scripts:

- `./fixup.sh` — Idempotent auto-formatting (StyLua in games; `npm run build` in umbrella).
- `./validate.sh` — Strictly non-mutating build, lint, test, and schema validation.
- `./deploy.sh` — Safe deployment entrypoint. **Roblox games MUST NOT publish automatically** from `deploy.sh`; publishing to Roblox Open Cloud requires explicit human approval via `.\scripts\publish.ps1 -ConfirmPublish`.

---

## 6. Automated Compliance Checking

From `Roblox/`, run:

```bash
npm run manifest:build       # Rebuild manifest.json from all <game>/entry.json sidecars
npm run llms-txt             # Rebuild llms.txt from manifest.json
npm run standards:check      # Audit all game submodules against this standard
npm run standards:check:strict  # Fail on warnings as well as errors
npm run validate             # Check manifest drift + llms.txt drift + standards
./validate.sh                # Recursively validate all submodules, then the umbrella
```

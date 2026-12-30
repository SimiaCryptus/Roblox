# AGENTS.md — SimiaCryptus/Roblox Umbrella Repository

This repository is the catalog, standards hub, and submodule orchestrator for all SimiaCryptus Roblox experiences.

## Architecture

- Each game lives in its own standalone private Git repository (`SimiaCryptus/<slug>`) mounted as a submodule directly under `<slug>/`.
- `<slug>/entry.json` is the **source of truth** for catalog metadata. Never hand-edit `manifest.json` or `llms.txt`; always regenerate them with `npm run build`.
- Every game repository carries its own `AGENTS.md` with Luau `--!strict`, Rokit, Rojo, Selene, StyLua, and Lune rules. Read the game's `AGENTS.md` before modifying code inside a submodule.

## Standard Commands

- **Rebuild catalog (`manifest.json` + `llms.txt`):** `npm run build`
- **Validate catalog & standards:** `npm run validate`
- **Strict standards audit:** `npm run standards:check:strict`
- **Recursive repo fixup:** `./fixup.sh` (pass `--no-recurse` for umbrella only)
- **Recursive repo validation:** `./validate.sh` (pass `--no-recurse` for umbrella only)

## Safety Rules

- **Never publish to Roblox Open Cloud automatically.** `deploy.sh` in every game submodule is intentionally a safe no-op; publishing requires explicit user approval via `.\scripts\publish.ps1 -ConfirmPublish`.
- **Submodule commits first:** When editing files inside `<slug>/`, commit and push inside `<slug>/` before updating the submodule pointer and regenerating `manifest.json` in `Roblox/`.
- **Keep scripts zero-dependency:** All scripts under `Roblox/scripts/` run directly on Node.js `>= 20.11.0` without requiring `npm install`.

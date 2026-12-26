---
description: Project-level coding standards, toolchain commands, verification workflow, and safety rules for this Roblox Luau repository.
---

# Roblox Game Development Guidelines

This repository uses a lean, file-based Roblox toolchain managed by **Rokit** (`rokit.toml`) so Antigravity can generate, check, test, and build games reproducibly while **Roblox Studio** serves as the visual debugger and playtesting environment.

## Standard Commands

Prefer the repository scripts in `scripts/` as the stable automation interface:

- **Lint, format & type-check:** `.\scripts\check.ps1` (pass `-Fix` to auto-format with StyLua, `-DownloadTypes` once to cache Roblox `globalTypes.d.luau` for `luau-lsp`)
- **Run unit tests (Lune):** `.\scripts\test.ps1`
- **Build `.rbxl` place:** `.\scripts\build.ps1`
- **Live sync with Roblox Studio:** `rojo serve`
- **Publish via Open Cloud:** `.\scripts\publish.ps1 -ConfirmPublish` (ONLY after explicit user approval)
- **Install/sync pinned CLI tools:** `rokit install`

## Architecture & Coding Standards

1. **Vanilla typed Luau first:** Start with `--!strict` at the top of every `.luau` file. Use explicit parameter and return types for module APIs.
2. **File conventions:** Use `.luau` extensions (`.server.luau`, `.client.luau`, and `.luau` for ModuleScripts) mapped via `default.project.json`:
   - `src/shared/` -> `ReplicatedStorage.Shared` (pure logic, data models, shared constants/types)
   - `src/server/` -> `ServerScriptService.Server` (authoritative server scripts & Roblox service glue)
   - `src/client/` -> `StarterPlayer.StarterPlayerScripts.Client` (input, UI, camera, client effects)
   - `tests/` -> standalone Lune test scripts
3. **Design for headless verification:** Keep game rules, state transitions, math, and economy/scoring logic in pure `src/shared/` modules without direct Roblox `game:GetService(...)` calls wherever practical, so `tests/` can run them quickly under Lune.
4. **No premature frameworks:** Do not add large gameplay frameworks, state-management libraries, dependency-injection frameworks, competing sync plugins, or unverified MCP servers unless the user explicitly asks for them to solve a concrete problem.
5. **Reproducible tooling:** Pin any new CLI tool in `rokit.toml` (`rokit add <owner/repo>`) instead of assuming ad-hoc global installations. Keep scripts portable so moving development to Linux later remains straightforward.

## Verification Before Finishing

Before reporting gameplay or code changes as complete:

1. Run `.\scripts\check.ps1` (StyLua + Selene + Rojo sourcemap + `luau-lsp analyze`).
2. Run `.\scripts\test.ps1` (Lune tests) and add or update unit tests for new logic.
3. Run `.\scripts\build.ps1` to confirm `default.project.json` builds a valid `.rbxl` place without errors.
4. Clearly call out anything that requires visual playtesting in Roblox Studio—passing static checks and headless tests does not guarantee good gameplay feel.

## Git Checkpoints

- Create small, atomic commits after verified milestones (checks, tests, and build passing) when doing multi-step feature work so changes that compile but break gameplay can be rolled back cleanly.
- Never commit generated build artifacts (`build/`, `*.rbxl`, `sourcemap.json`, `.luau-types/`) or secrets (`.env`, API keys).

## Safety Boundaries

- **Never publish automatically:** Do not run `scripts/publish.ps1 -ConfirmPublish` or call Roblox Open Cloud write/publish endpoints without explicit user confirmation in the current request.
- **Keep secrets out of git:** Read Open Cloud credentials only from environment variables (`ROBLOX_OPEN_CLOUD_API_KEY`, `ROBLOX_UNIVERSE_ID`, `ROBLOX_PLACE_ID`).

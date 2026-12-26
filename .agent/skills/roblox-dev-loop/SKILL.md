---
name: roblox-dev-loop
description: >-
  Run the standard Roblox Luau build, format, lint, type-check, Lune unit-test,
  and Rojo Studio sync workflow using this repository's pinned Rokit toolchain
  and PowerShell scripts. Use when implementing, verifying, or debugging game
  code in this repo.
---

# Roblox Development Loop

Follow this loop whenever making changes to `src/`, `tests/`, or `default.project.json`.

## 1. Ensure Pinned Tools Are Installed

If any tool (`rojo`, `stylua`, `selene`, `luau-lsp`, `lune`) is missing or out of sync with `rokit.toml`:

```powershell
rokit install
```

## 2. Format, Lint, and Type-Check

Run the full check suite:

```powershell
.\scripts\check.ps1
```

- Pass `-Fix` to automatically reformat `src/` and `tests/` with StyLua.
- Pass `-DownloadTypes` on first setup (or when updating Roblox APIs) to download `.luau-types/globalTypes.d.luau` so `luau-lsp analyze` checks against Roblox DataModel types.

What `check.ps1` verifies:
1. `stylua --check src tests`
2. `selene src`
3. `rojo sourcemap default.project.json --output sourcemap.json`
4. `luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json --definitions=.luau-types/globalTypes.d.luau src` (when definitions are cached)

## 3. Run Headless Unit Tests (Lune)

```powershell
.\scripts\test.ps1
```

Guidelines for testable modules:
- Put pure game logic in `src/shared/` without calling `game:GetService(...)` at module load time so Lune can `require("../src/shared/<Module>")` directly.
- Add test cases to `tests/run.luau` (or split into `tests/*.spec.luau` required by `tests/run.luau`) for every new system or bug fix.

## 4. Build the Roblox Place

```powershell
.\scripts\build.ps1
```

Confirm `build/game.rbxl` builds cleanly with zero Rojo warnings or path errors.

## 5. Visual Playtesting in Roblox Studio

When visual or physics verification is needed:
1. Start live sync with `rojo serve` (or tell the user to run it and connect the Rojo plugin in Roblox Studio).
2. Summarize exactly what behavior the user should test in Studio play mode.

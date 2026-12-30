# Developer Experience & Workflow Guide

This guide explains how to clone, develop, validate, and add Roblox games in the `SimiaCryptus/Roblox` umbrella repository.

---

## 1. Prerequisites

- **Node.js `>= 20.11.0`** — Runs the zero-dependency catalog build, compliance checks, and `llms.txt` generator.
- **Git** — Submodule management.
- **Rokit** (for Luau development & Studio sync) — Installs pinned `rojo`, `luau-lsp`, `selene`, `stylua`, and `lune` per `rokit.toml`.
- **Roblox Studio** (Windows/macOS) — Visual debugging and playtesting via `rojo serve`.

---

## 2. Cloning & Updating Submodules

```bash
git clone --recurse-submodules https://github.com/SimiaCryptus/Roblox.git
cd Roblox
```

To pull the latest `main` commits across all game submodules:

```bash
git submodule update --init --recursive --remote
npm run build
```

---

## 3. Working on a Single Game

```bash
cd singularity-drift
rokit install                 # First time only
./validate.sh                 # Cross-platform validation (JSON + Rokit tools if present)
```

On Windows PowerShell with Rokit installed:

```powershell
.\scripts\check.ps1           # Format check, Selene lint, Rojo sourcemap, Luau LSP
.\scripts\test.ps1            # Headless Lune unit tests
.\scripts\build.ps1           # Build build/game.rbxl
rojo serve                    # Live-sync with Roblox Studio
```

---

## 4. Umbrella Catalog Commands

Run from `Roblox/`:

| Command | Purpose |
| :--- | :--- |
| `npm run manifest:build` | Compile all `<game>/entry.json` sidecars into `manifest.json` |
| `npm run manifest:build:check` | Fail if `manifest.json` is out of date with any `entry.json` or submodule commit |
| `npm run llms-txt` | Regenerate `llms.txt` from `manifest.json` |
| `npm run standards:check` | Audit all submodules against `docs/standards.md` |
| `npm run standards:check:strict` | Same as above, failing on warnings too |
| `npm run build` | Rebuild `manifest.json` and `llms.txt` |
| `npm run validate` | Verify manifest parity, `llms.txt` parity, and standards compliance |
| `./fixup.sh` | Recursively run child `fixup.sh` scripts, then rebuild catalog |
| `./validate.sh` | Recursively run child `validate.sh` scripts, then validate catalog |
| `npm run serve` | Preview the interactive catalog at `http://localhost:8080` |

---

## 5. Adding a New Roblox Game

1. Create a new private repository under `SimiaCryptus/<slug>` initialized from the Luau + Rokit template.
2. Add `entry.json`, `COGNOTIK.md`, `fixup.sh`, `validate.sh`, and `deploy.sh` conforming to [`docs/standards.md`](./standards.md).
3. Mount it in `Roblox/`:
   ```bash
   git submodule add -b main https://github.com/SimiaCryptus/<slug>.git <slug>
   ```
4. Rebuild and validate the catalog:
   ```bash
   npm run build
   npm run validate
   ```
5. Commit the submodule pointer, `.gitmodules`, `manifest.json`, and `llms.txt`.

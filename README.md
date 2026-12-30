# Cognotik Roblox

Umbrella catalog, engineering standards, and submodule orchestrator for **SimiaCryptus Roblox** experiences — built with strict Luau (`--!strict`), Rokit, Rojo, Luau LSP, Selene, StyLua, and Lune.

## Catalog & Documentation

- **Interactive Catalog:** Open [`index.html`](./index.html) via `npm run serve` (powered by [`manifest.json`](./manifest.json))
- **Machine-Readable Index:** [`manifest.json`](./manifest.json) & [`llms.txt`](./llms.txt)
- **Engineering & Catalog Standards:** [`docs/standards.md`](./docs/standards.md)
- **Entry Schema Reference:** [`docs/entry-schema.md`](./docs/entry-schema.md)
- **Developer Experience Guide:** [`docs/dev-experience.md`](./docs/dev-experience.md)
- **Agent Guidelines:** [`AGENTS.md`](./AGENTS.md)

## Games (Submodules)

| Directory | Repository | Status | Description |
| :--- | :--- | :---: | :--- |
| [`gummy-lab-simulator/`](./gummy-lab-simulator) | `SimiaCryptus/gummy-lab-simulator` | playable | 3D candy factory, flavor crafting minigame, and gummy codex |
| [`singularity-drift/`](./singularity-drift) | `SimiaCryptus/singularity-drift` | playable | 8-stage cosmic obstacle course with nonlinear 3D gravity fields |
| [`monkeylander/`](./monkeylander) | `SimiaCryptus/monkeylander` | prototype | 6-limb vertical primate swordfighting and faction economy RPG |
| [`crossaxis/`](./crossaxis) | `SimiaCryptus/crossaxis` | playable | 2D side-scrolling platformer embedded in a 3D lattice of 90° slices |
| [`relativity/`](./relativity) | `SimiaCryptus/relativity` | playable | Escher-inspired local-gravity coin heist and hide-and-seek tag |
| [`gyroid-rush/`](./gyroid-rush) | `SimiaCryptus/gyroid-rush` | playable | High-speed momentum tag on an edgeless 3-torus gyroid surface |
| [`grand-theft-audubon/`](./grand-theft-audubon) | `SimiaCryptus/grand-theft-audubon` | prototype | Physics-driven urban wildlife simulator with realistic bird flight |
| [`obby-chess/`](./obby-chess) | `SimiaCryptus/obby-chess` | playable | Classical chess where every capture is decided by an obby duel |
| [`procedural-city-sim/`](./procedural-city-sim) | `SimiaCryptus/procedural-city-sim` | playable | Seeded 3D city of autonomous citizens with transparent daily logs |

## Quick Start

```bash
# Clone with all game submodules
git clone --recurse-submodules https://github.com/SimiaCryptus/Roblox.git
cd Roblox

# Rebuild manifest.json and llms.txt from all <game>/entry.json sidecars
npm run build

# Validate manifest parity, llms.txt parity, and standards compliance
npm run validate

# Preview the interactive catalog locally
npm run serve
```

## Standard Shell Interface

Per `cognotik-sites/docs/build-scripts.md`:

- `./fixup.sh` — Recursively formats child submodules and rebuilds `manifest.json` + `llms.txt`
- `./validate.sh` — Recursively validates all child submodules and runs umbrella compliance checks
- `./deploy.sh` — Safe no-op deployment entrypoint (Roblox Open Cloud publishing always requires explicit `-ConfirmPublish`)

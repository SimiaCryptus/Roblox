# roblox-game-test

Lean Roblox game repository configured for Google Antigravity + Rokit + Rojo + Luau LSP + Selene + StyLua + Lune.

## Toolchain

All CLI tools are pinned in [`rokit.toml`](./rokit.toml). Install or sync them with:

```powershell
rokit install
```

Included tools:
- **Rojo** — builds `.rbxl` places and syncs files with Roblox Studio (`rojo serve`)
- **Luau LSP** — strict Luau type checking (`luau-lsp analyze`)
- **Selene** — Roblox-aware static analysis
- **StyLua** — consistent Luau formatting
- **Lune** — standalone Luau runtime for fast local unit tests
- **Wally** — optional package manager (kept unused until external dependencies are needed)

## Standard Commands

| Script | Purpose |
| ------ | ------- |
| `.\scripts\check.ps1` | Run StyLua format check, Selene lint, Rojo sourcemap, and Luau LSP type check (pass `-DownloadTypes` once to fetch Roblox type definitions, or `-Fix` to auto-format) |
| `.\scripts\test.ps1` | Run standalone Luau unit tests via Lune |
| `.\scripts\build.ps1` | Generate `sourcemap.json` and build `build/game.rbxl` |
| `.\scripts\publish.ps1 -ConfirmPublish` | Build and upload to Roblox Open Cloud (requires explicit confirmation and Open Cloud env vars) |
| `rojo serve` | Live-sync `src/` into Roblox Studio for visual editing and playtesting |

## Repository Layout

```text
.
├── .agent/                 # Antigravity project skills
├── AGENTS.md               # Always-on Antigravity project rules
├── src/
│   ├── client/             # StarterPlayerScripts (LocalScripts)
│   ├── server/             # ServerScriptService (Server Scripts)
│   └── shared/             # ReplicatedStorage.Shared (pure ModuleScripts)
├── tests/                  # Lune unit tests
├── scripts/                # Stable automation entry points
├── default.project.json    # Rojo project mapping
├── rokit.toml              # Pinned Roblox CLI toolchain
├── stylua.toml             # StyLua formatting rules
├── selene.toml             # Selene linter config
└── .luaurc                 # Luau strict mode config
```

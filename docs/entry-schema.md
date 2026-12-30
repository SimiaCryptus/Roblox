# Entry Schema Reference (`entry.json` & `manifest.json`)

Every Roblox game submodule under `Roblox/<slug>/` maintains a hand-edited `entry.json` sidecar at its repository root. Running `npm run manifest:build` validates every sidecar, verifies referenced files, enriches each entry with Git submodule metadata, and writes the compiled `manifest.json`.

---

## Sidecar Fields (`<slug>/entry.json`)

### Required Fields

| Field | Type | Description |
| :--- | :--- | :--- |
| `id` | `string` | Unique lowercase kebab-case identifier (should match the submodule directory name). |
| `title` | `string` | Human-readable game title. Must match `# <Title>` in `COGNOTIK.md`. |
| `description` | `string` | 1–2 crisp, jargon-free sentences (target 60–260 chars) describing what the player does. |
| `tags` | `string[]` | Non-empty array of catalog filter tags (see Canonical Tags below). |
| `category` | `string` | Always `"roblox-game"`. |
| `readme` | `string` | Relative path to the player-facing guide (standard: `"COGNOTIK.md"`). |
| `icon` | `string` | 2–3 character monogram displayed on catalog cards when no custom `thumbnail` is set. |
| `launchLabel` | `string` | Primary button label (e.g., `"Play Singularity Drift"` or `"View Guide"`). |

### Optional Fields

| Field | Type | Description |
| :--- | :--- | :--- |
| `status` | `string` | Lifecycle badge: `"prototype"`, `"playable"`, `"beta"`, `"published"`, or `"archived"`. |
| `players` | `string` | Player count summary (e.g., `"1–6"`, `"16–24"`, `"1–2"`). |
| `roblox` | `object` | Roblox platform metadata: `{ "universeId"?: number, "placeId"?: number, "url"?: string }`. |
| `href` | `string` | Optional external landing page or Roblox Experience URL (`https://www.roblox.com/games/...`). |
| `thumbnail` | `string` | Relative path to a game emblem/thumbnail (e.g., `"logo.svg"` or `"screenshot.png"`). |
| `screenshots` | `(string \| { src, caption? })[]` | Curated screenshot paths relative to the game directory. |
| `video` | `string` | Relative path to a showcase clip (e.g., `"demo/demo.mp4"`). |
| `author` | `string` | Defaults to `"SimiaCryptus"`. |
| `license` | `string` | SPDX license identifier if applicable. |
| `order` | `number` | Explicit sort priority in the catalog (lower appears first; ties sort alphabetically). |
| `section` | `string` | Defaults to `"games"`. |

---

## Canonical Catalog Tags

Use tags from this vocabulary so the catalog filter bar stays clean and scannable:

- `Action & Combat`
- `Arcade & Tag`
- `Board & Strategy`
- `Obby & Physics`
- `Platformer`
- `Simulation`
- `Sandbox`
- `Multiplayer`
- `Procedural`

---

## Compiled Fields (Added in `manifest.json`)

Do **not** hand-author these in `entry.json`; `scripts/build-manifest.mjs` injects them automatically:

- `dir`: Submodule path relative to `Roblox/` (e.g., `"singularity-drift"`).
- `source`: Path to the sidecar file (e.g., `"singularity-drift/entry.json"`).
- `repo`: `{ "url", "branch", "commit", "path", "submodule": true }` parsed from `.gitmodules` and `git submodule status`.

---

## Example `entry.json`

```json
{
  "id": "singularity-drift",
  "title": "Singularity Drift",
  "description": "Race across an 8-stage cosmic obstacle course where gravity bends into pulsing waves, orbital planetoids, magnetic arches, and twisting helical tunnels.",
  "tags": ["Obby & Physics", "Arcade & Tag"],
  "category": "roblox-game",
  "status": "playable",
  "players": "1–12",
  "readme": "COGNOTIK.md",
  "author": "SimiaCryptus",
  "order": 2,
  "section": "games",
  "icon": "SD",
  "launchLabel": "Explore Singularity Drift"
}
```

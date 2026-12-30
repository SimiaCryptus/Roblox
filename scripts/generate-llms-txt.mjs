#!/usr/bin/env node
/**
 * scripts/generate-llms-txt.mjs
 *
 * Generates `llms.txt` from `manifest.json` so AI agents and indexers have a
 * concise, structured directory of all SimiaCryptus Roblox game repositories.
 */

import { promises as fs } from 'node:fs';
import path from 'node:path';
import process from 'node:process';
import { fileURLToPath } from 'node:url';

import { MANIFEST_FILENAME } from './manifest-schema.mjs';

const CHECK = process.argv.includes('--check');
const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..');

async function main() {
  const manifestPath = path.join(ROOT, MANIFEST_FILENAME);
  const manifest = JSON.parse(await fs.readFile(manifestPath, 'utf8'));
  const entries = manifest.entries ?? [];

  const lines = [
    '# Cognotik Roblox',
    '',
    '> Umbrella catalog and engineering standards for SimiaCryptus Roblox experiences built with strict Luau (`--!strict`), Rokit, Rojo, Selene, StyLua, and Lune.',
    '',
    '## Documentation',
    '',
    '- [README](README.md): Repository overview, submodule list, and quickstart commands',
    '- [Engineering & Catalog Standards](docs/standards.md): RFC-2119 standards for Luau code, `entry.json`, `COGNOTIK.md`, and publishing',
    '- [Entry Schema Reference](docs/entry-schema.md): Field-by-field contract for `entry.json` and `manifest.json`',
    '- [Developer Experience Guide](docs/dev-experience.md): Toolchain setup, adding games, and running checks',
    '- [Agent Guidelines](AGENTS.md): Always-on rules for agentic coding in this repository',
    '- [Catalog Manifest](manifest.json): Machine-readable compiled index of all Roblox games',
    '',
    `## Games (${entries.length})`,
    '',
  ];

  for (const e of entries) {
    const tags = Array.isArray(e.tags) && e.tags.length ? ` [${e.tags.join(', ')}]` : '';
    const status = e.status ? ` (${e.status})` : '';
    const guide = `${e.dir}/${e.readme}`;
    lines.push(`- [${e.title}](${guide})${status}${tags}: ${e.description}`);
  }

  lines.push(
    '',
    '## Cognotik Web Ring',
    '',
    '- [Cognotik Games](https://games.cognotik.com/): Interactive 3D Browser Arcade',
    '- [Mathematical Explorations](https://math.cognotik.com/): Living 3D Research Pinboard',
    '- [Cognotik Tools](https://tools.cognotik.com/): Local-First 3D Workbench',
    '- [Cognotik Essays](https://essays.cognotik.com/): 3D Library & Idea Constellation',
    '',
  );

  const output = lines.join('\n');
  const outPath = path.join(ROOT, 'llms.txt');

  let existing = null;
  try {
    existing = await fs.readFile(outPath, 'utf8');
  } catch {
    existing = null;
  }

  if (CHECK) {
    if (existing !== output) {
      console.error('ERROR: llms.txt is out of date. Run "npm run llms-txt" to regenerate it.');
      process.exit(1);
    }
    console.log(`OK: llms.txt is up to date (${entries.length} games).`);
    return;
  }

  if (existing === output) {
    console.log(`OK: llms.txt unchanged (${entries.length} games).`);
    return;
  }

  await fs.writeFile(outPath, output, 'utf8');
  console.log(`Wrote llms.txt (${entries.length} games).`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});

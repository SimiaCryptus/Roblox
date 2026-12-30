#!/usr/bin/env node
/**
 * scripts/check-standards.mjs
 *
 * Audits every Roblox game submodule against docs/standards.md:
 *   1. entry.json presence & schema validity
 *   2. COGNOTIK.md presence, title match, and required player-facing sections
 *   3. Developer & agent files (README.md, AGENTS.md, rokit.toml, default.project.json)
 *   4. Rojo project hygiene (non-template project name, TextChatService configured)
 *   5. Toolchain & root shell scripts (scripts/{check,test,build}.ps1, fixup.sh, validate.sh, deploy.sh)
 *   6. Automated Lune tests directory (tests/)
 *
 * Usage:
 *   node scripts/check-standards.mjs
 *   node scripts/check-standards.mjs --strict   # treat warnings as errors
 *   node scripts/check-standards.mjs --json     # emit machine-readable report
 */

import { promises as fs } from 'node:fs';
import path from 'node:path';
import process from 'node:process';
import { fileURLToPath } from 'node:url';

import { ENTRY_FILENAME, parseGitmodules, validateEntryFile } from './manifest-schema.mjs';

const argv = process.argv.slice(2);
const STRICT = argv.includes('--strict');
const JSON_OUT = argv.includes('--json');

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..');

async function exists(p) {
  try {
    await fs.access(p);
    return true;
  } catch {
    return false;
  }
}

async function isExecutable(p) {
  try {
    const st = await fs.stat(p);
    return (st.mode & 0o111) !== 0;
  } catch {
    return false;
  }
}

async function auditGame(gameDir) {
  const absDir = path.join(ROOT, gameDir);
  const errors = [];
  const warnings = [];

  // 1. entry.json
  const entryPath = path.join(absDir, ENTRY_FILENAME);
  let entry = null;
  if (!(await exists(entryPath))) {
    errors.push('Missing entry.json');
  } else {
    try {
      entry = JSON.parse(await fs.readFile(entryPath, 'utf8'));
      const res = validateEntryFile(entry, `${gameDir}/${ENTRY_FILENAME}`);
      errors.push(...res.errors);
      warnings.push(...res.warnings);
    } catch (err) {
      errors.push(`Invalid entry.json: ${err.message}`);
    }
  }

  // 2. COGNOTIK.md
  const cognotikPath = path.join(absDir, 'COGNOTIK.md');
  if (!(await exists(cognotikPath))) {
    errors.push('Missing COGNOTIK.md');
  } else {
    const md = await fs.readFile(cognotikPath, 'utf8');
    const h1Match = md.match(/^#\s+(.+)$/m);
    if (!h1Match) {
      errors.push('COGNOTIK.md missing top-level "# <Title>" heading');
    } else if (entry?.title && h1Match[1].trim() !== entry.title.trim()) {
      errors.push(
        `COGNOTIK.md H1 ("${h1Match[1].trim()}") does not match entry.json title ("${entry.title.trim()}")`,
      );
    }

    const requiredSections = [
      { label: 'What is this?', pattern: /^##\s+What is this\?/im },
      { label: 'The idea in brief', pattern: /^##\s+(The idea in brief|A little background)/im },
      { label: "Why it's interesting", pattern: /^##\s+Why it['’]s interesting/im },
      { label: 'Controls / Playing', pattern: /^##\s+(Controls|Playing)/im },
    ];
    for (const sec of requiredSections) {
      if (!sec.pattern.test(md)) {
        warnings.push(`COGNOTIK.md missing recommended section "## ${sec.label}"`);
      }
    }
  }

  // 3. Required project files
  for (const rel of ['README.md', 'TOOLCHAIN.md', 'AGENTS.md', 'rokit.toml', 'default.project.json']) {
    if (!(await exists(path.join(absDir, rel)))) {
      errors.push(`Missing ${rel}`);
    }
  }

  const readmePath = path.join(absDir, 'README.md');
  if (await exists(readmePath)) {
    const readmeMd = await fs.readFile(readmePath, 'utf8');
    if (/^#\s+roblox-game-test\b/im.test(readmeMd)) {
      errors.push('README.md still uses the template heading "# roblox-game-test"');
    }
  }

  // 4. Rojo default.project.json checks
  const projectPath = path.join(absDir, 'default.project.json');
  if (await exists(projectPath)) {
    try {
      const proj = JSON.parse(await fs.readFile(projectPath, 'utf8'));
      if (proj.name === 'roblox-game-test') {
        warnings.push('default.project.json still uses template name "roblox-game-test"');
      }
      if (!proj.tree?.TextChatService) {
        warnings.push('default.project.json does not configure TextChatService');
      }
    } catch (err) {
      errors.push(`Invalid default.project.json: ${err.message}`);
    }
  }

  // 5. Toolchain & root shell scripts
  for (const ps of ['scripts/check.ps1', 'scripts/test.ps1', 'scripts/build.ps1']) {
    if (!(await exists(path.join(absDir, ps)))) {
      warnings.push(`Missing ${ps}`);
    }
  }

  for (const sh of ['fixup.sh', 'validate.sh', 'deploy.sh']) {
    const shPath = path.join(absDir, sh);
    if (!(await exists(shPath))) {
      errors.push(`Missing root script ${sh}`);
    } else if (!(await isExecutable(shPath))) {
      errors.push(`Root script ${sh} is not executable (chmod +x)`);
    }
  }

  // 6. Tests
  if (!(await exists(path.join(absDir, 'tests')))) {
    warnings.push('Missing tests/ directory');
  }

  return {
    game: gameDir,
    title: entry?.title ?? gameDir,
    status: errors.length > 0 ? 'FAIL' : warnings.length > 0 ? 'WARN' : 'PASS',
    errors,
    warnings,
  };
}

async function main() {
  const gitmodulesPath = path.join(ROOT, '.gitmodules');
  if (!(await exists(gitmodulesPath))) {
    console.error('ERROR: .gitmodules not found');
    process.exit(1);
  }

  const submodules = parseGitmodules(await fs.readFile(gitmodulesPath, 'utf8'));
  const games = [...submodules.keys()].sort((a, b) => a.localeCompare(b, 'en'));

  const results = [];
  for (const g of games) {
    results.push(await auditGame(g));
  }

  const totalErrors = results.reduce((acc, r) => acc + r.errors.length, 0);
  const totalWarnings = results.reduce((acc, r) => acc + r.warnings.length, 0);

  if (JSON_OUT) {
    console.log(
      JSON.stringify(
        {
          checkedAt: new Date().toISOString(),
          summary: {
            games: results.length,
            errors: totalErrors,
            warnings: totalWarnings,
          },
          results,
        },
        null,
        2,
      ),
    );
  } else {
    console.log(`Roblox Standards Check (${results.length} games)\n`);
    for (const r of results) {
      console.log(`  [${r.status}] ${r.game} (${r.title})`);
      for (const e of r.errors) console.log(`         ERROR: ${e}`);
      for (const w of r.warnings) console.log(`         WARN:  ${w}`);
    }
    console.log(`\nSummary: ${results.length} games, ${totalErrors} errors, ${totalWarnings} warnings.`);
  }

  if (totalErrors > 0 || (STRICT && totalWarnings > 0)) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});

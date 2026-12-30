#!/usr/bin/env node
/**
 * scripts/build-manifest.mjs
 *
 * Walks top-level game directories under Roblox/, validates each `entry.json`,
 * enriches it with Git submodule metadata, verifies referenced files, and
 * emits a deterministic `manifest.json`.
 *
 * Usage:
 *   node scripts/build-manifest.mjs
 *   node scripts/build-manifest.mjs --check   # CI drift detection (exit 1 if out of date)
 *   node scripts/build-manifest.mjs --quiet
 */

import { execFile } from 'node:child_process';
import { promises as fs } from 'node:fs';
import path from 'node:path';
import process from 'node:process';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

import {
  compareEntries,
  ENTRY_FILENAME,
  isExternalUrl,
  MANIFEST_FILENAME,
  MANIFEST_VERSION,
  orderKeys,
  parseGitmodules,
  parseSubmoduleStatus,
  SCAN_IGNORE,
  serializeJson,
  toPosix,
  validateEntryFile,
} from './manifest-schema.mjs';

const execFileAsync = promisify(execFile);

const argv = process.argv.slice(2);
const CHECK = argv.includes('--check');
const QUIET = argv.includes('--quiet');
const NO_VERIFY = argv.includes('--no-verify');

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..');
const OUT_PATH = path.join(ROOT, MANIFEST_FILENAME);

const log = (...args) => {
  if (!QUIET) console.log(...args);
};

async function exists(p) {
  try {
    await fs.access(p);
    return true;
  } catch {
    return false;
  }
}

async function discoverEntries(rootDir) {
  const found = [];
  const dirents = await fs.readdir(rootDir, { withFileTypes: true });
  for (const dirent of dirents) {
    if (!dirent.isDirectory()) continue;
    if (SCAN_IGNORE.has(dirent.name) || dirent.name.startsWith('.')) continue;

    const dirPath = path.join(rootDir, dirent.name);
    const entryPath = path.join(dirPath, ENTRY_FILENAME);
    if (await exists(entryPath)) {
      found.push({
        dir: toPosix(dirent.name),
        entryPath,
        source: toPosix(path.join(dirent.name, ENTRY_FILENAME)),
      });
    }
  }
  return found.sort((a, b) => a.dir.localeCompare(b.dir, 'en'));
}

async function readGitMetadata(rootDir) {
  let submodules = new Map();
  let statuses = new Map();

  const gitmodulesPath = path.join(rootDir, '.gitmodules');
  if (await exists(gitmodulesPath)) {
    const raw = await fs.readFile(gitmodulesPath, 'utf8');
    submodules = parseGitmodules(raw);
  }

  try {
    const { stdout } = await execFileAsync('git', ['submodule', 'status'], { cwd: rootDir });
    statuses = parseSubmoduleStatus(stdout);
  } catch {
    // Allow running outside a git checkout if needed.
  }

  return { submodules, statuses };
}

async function main() {
  const discovered = await discoverEntries(ROOT);
  const { submodules, statuses } = await readGitMetadata(ROOT);

  const errors = [];
  const warnings = [];
  const seenIds = new Set();
  const entries = [];

  for (const item of discovered) {
    let raw;
    try {
      raw = JSON.parse(await fs.readFile(item.entryPath, 'utf8'));
    } catch (err) {
      errors.push(`${item.source}: invalid JSON (${err.message})`);
      continue;
    }

    const validation = validateEntryFile(raw, item.source);
    errors.push(...validation.errors);
    warnings.push(...validation.warnings);
    if (validation.errors.length > 0) continue;

    if (seenIds.has(raw.id)) {
      errors.push(`${item.source}: duplicate id "${raw.id}"`);
      continue;
    }
    seenIds.add(raw.id);

    if (!NO_VERIFY) {
      const checkFile = async (rel, field) => {
        if (!rel || isExternalUrl(rel)) return;
        const resolved = rel.startsWith('/')
          ? path.join(ROOT, rel.slice(1))
          : path.join(ROOT, item.dir, rel);
        if (!(await exists(resolved))) {
          errors.push(`${item.source}: referenced ${field} "${rel}" does not exist`);
        }
      };

      await checkFile(raw.readme, 'readme');
      await checkFile(raw.thumbnail, 'thumbnail');
      await checkFile(raw.video, 'video');
      if (Array.isArray(raw.screenshots)) {
        for (const s of raw.screenshots) {
          const src = typeof s === 'string' ? s : s?.src;
          await checkFile(src, 'screenshots');
        }
      }
    }

    const sub = submodules.get(item.dir);
    const st = statuses.get(item.dir);
    const repo = sub
      ? {
          url: sub.url,
          ...(sub.branch ? { branch: sub.branch } : {}),
          ...(st?.commit ? { commit: st.commit } : {}),
          path: item.dir,
          submodule: true,
        }
      : raw.repo;

    const compiled = orderKeys({
      ...raw,
      author: raw.author ?? 'SimiaCryptus',
      section: raw.section ?? 'games',
      ...(repo ? { repo } : {}),
      dir: item.dir,
      source: item.source,
    });

    entries.push(compiled);
  }

  entries.sort(compareEntries);

  const counts = {};
  for (const entry of entries) {
    counts[entry.category] = (counts[entry.category] ?? 0) + 1;
  }

  for (const w of warnings) {
    console.warn(`WARN: ${w}`);
  }

  if (errors.length > 0) {
    for (const e of errors) {
      console.error(`ERROR: ${e}`);
    }
    process.exit(1);
  }

  let existingJson = null;
  let existingData = null;
  if (await exists(OUT_PATH)) {
    existingJson = await fs.readFile(OUT_PATH, 'utf8');
    try {
      existingData = JSON.parse(existingJson);
    } catch {
      existingData = null;
    }
  }

  const samePayload =
    existingData &&
    existingData.version === MANIFEST_VERSION &&
    JSON.stringify(existingData.counts) === JSON.stringify(counts) &&
    JSON.stringify(existingData.entries) === JSON.stringify(entries);

  const manifest = {
    version: MANIFEST_VERSION,
    generatedAt: samePayload && existingData?.generatedAt ? existingData.generatedAt : new Date().toISOString(),
    counts,
    entries,
  };

  const nextJson = serializeJson(manifest);

  if (CHECK) {
    if (existingJson !== nextJson) {
      console.error(
        `ERROR: ${MANIFEST_FILENAME} is out of date. Run "npm run manifest:build" to regenerate it.`,
      );
      process.exit(1);
    }
    log(`OK: ${MANIFEST_FILENAME} is up to date (${entries.length} entries).`);
    return;
  }

  if (existingJson === nextJson) {
    log(`OK: ${MANIFEST_FILENAME} unchanged (${entries.length} entries).`);
    return;
  }

  await fs.writeFile(OUT_PATH, nextJson, 'utf8');
  log(`Wrote ${MANIFEST_FILENAME} (${entries.length} entries).`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});

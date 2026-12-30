/**
 * scripts/manifest-schema.mjs
 *
 * Canonical schema, key ordering, validation rules, and git/submodule helpers
 * for the Roblox entry.json -> manifest.json catalog pipeline.
 *
 * Follows the Cognotik Sites sidecar architecture (cf. Games & Tools):
 *   - `<game>/entry.json` is the hand-authored source of truth.
 *   - `manifest.json` is the compiled, git-enriched catalog index consumed by
 *     `index.html`, `llms.txt`, and external aggregators.
 */

import path from 'node:path';

export const ENTRY_FILENAME = 'entry.json';
export const MANIFEST_FILENAME = 'manifest.json';
export const MANIFEST_VERSION = 1;

export const ALLOWED_STATUSES = ['prototype', 'playable', 'beta', 'published', 'archived'];

export const CATALOG_TAGS = [
  'Action & Combat',
  'Arcade & Tag',
  'Board & Strategy',
  'Obby & Physics',
  'Platformer',
  'Simulation',
  'Sandbox',
  'Multiplayer',
  'Procedural',
];

export const ENTRY_KEY_ORDER = [
  'id',
  'title',
  'description',
  'tags',
  'category',
  'status',
  'players',
  'roblox',
  'href',
  'readme',
  'thumbnail',
  'screenshots',
  'video',
  'author',
  'license',
  'order',
  'repo',
  'dir',
  'source',
  'section',
  'icon',
  'launchLabel',
];

export const SCAN_IGNORE = new Set([
  '.git',
  '.github',
  '.agent',
  '.agents',
  '.vscode',
  'node_modules',
  'logs',
  'docs',
  'scripts',
  'css',
  'js',
  'build',
  'dist',
  'terraform',
]);

export function isExternalUrl(value) {
  return typeof value === 'string' && /^https?:\/\//i.test(value);
}

export function toPosix(p) {
  return p.split(path.sep).join('/');
}

export function orderKeys(obj, preferredOrder = ENTRY_KEY_ORDER) {
  const out = {};
  for (const key of preferredOrder) {
    if (Object.prototype.hasOwnProperty.call(obj, key) && obj[key] !== undefined) {
      out[key] = obj[key];
    }
  }
  for (const key of Object.keys(obj)) {
    if (!Object.prototype.hasOwnProperty.call(out, key) && obj[key] !== undefined) {
      out[key] = obj[key];
    }
  }
  return out;
}

export function serializeJson(data) {
  return `${JSON.stringify(data, null, 2)}\n`;
}

/**
 * Parse `.gitmodules` into a Map<path, { name, path, url, branch }>.
 */
export function parseGitmodules(content) {
  const result = new Map();
  let current = null;

  for (const rawLine of content.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#') || line.startsWith(';')) continue;

    const header = line.match(/^\[submodule\s+"([^"]+)"\]$/);
    if (header) {
      current = { name: header[1], path: '', url: '', branch: undefined };
      continue;
    }

    if (!current) continue;
    const eq = line.indexOf('=');
    if (eq === -1) continue;
    const key = line.slice(0, eq).trim();
    const val = line.slice(eq + 1).trim();
    if (key === 'path') current.path = toPosix(val).replace(/\/+$/, '');
    else if (key === 'url') current.url = val;
    else if (key === 'branch') current.branch = val;

    if (current.path) {
      result.set(current.path, current);
    }
  }

  return result;
}

/**
 * Parse `git submodule status` lines into a Map<path, { commit, dirty, uninitialized }>.
 */
export function parseSubmoduleStatus(output) {
  const map = new Map();
  for (const rawLine of output.split(/\r?\n/)) {
    if (!rawLine.trim()) continue;
    const match = rawLine.match(/^([ +-U])([0-9a-f]{40})\s+(\S+)/);
    if (!match) continue;
    const [, prefix, commit, subPath] = match;
    map.set(toPosix(subPath).replace(/\/+$/, ''), {
      commit,
      dirty: prefix === '+',
      uninitialized: prefix === '-',
    });
  }
  return map;
}

/**
 * Validate a parsed `entry.json` object. Returns `{ errors: string[], warnings: string[] }`.
 */
export function validateEntryFile(entry, sourceLabel) {
  const errors = [];
  const warnings = [];

  if (!entry || typeof entry !== 'object' || Array.isArray(entry)) {
    errors.push(`${sourceLabel}: root value must be a JSON object`);
    return { errors, warnings };
  }

  const reqStr = (field) => {
    if (typeof entry[field] !== 'string' || entry[field].trim().length === 0) {
      errors.push(`${sourceLabel}: missing or empty required string field "${field}"`);
    }
  };

  reqStr('id');
  reqStr('title');
  reqStr('description');
  reqStr('category');
  reqStr('readme');
  reqStr('icon');
  reqStr('launchLabel');

  if (typeof entry.id === 'string' && !/^[a-z0-9][a-z0-9-]*$/.test(entry.id)) {
    errors.push(`${sourceLabel}: "id" must be kebab-case lowercase (got "${entry.id}")`);
  }

  if (entry.category && entry.category !== 'roblox-game') {
    warnings.push(`${sourceLabel}: expected category "roblox-game" (got "${entry.category}")`);
  }

  if (!Array.isArray(entry.tags) || entry.tags.length === 0) {
    errors.push(`${sourceLabel}: "tags" must be a non-empty array of strings`);
  } else {
    for (const tag of entry.tags) {
      if (typeof tag !== 'string' || tag.trim().length === 0) {
        errors.push(`${sourceLabel}: every item in "tags" must be a non-empty string`);
      }
    }
  }

  if (typeof entry.description === 'string') {
    const len = entry.description.trim().length;
    if (len < 40) {
      warnings.push(`${sourceLabel}: "description" is very short (${len} chars; aim for 60-260)`);
    } else if (len > 320) {
      warnings.push(`${sourceLabel}: "description" is long (${len} chars; aim for 60-260)`);
    }
  }

  if (entry.status !== undefined && !ALLOWED_STATUSES.includes(entry.status)) {
    errors.push(
      `${sourceLabel}: invalid "status" "${entry.status}" (allowed: ${ALLOWED_STATUSES.join(', ')})`,
    );
  }

  if (entry.order !== undefined && (typeof entry.order !== 'number' || !Number.isFinite(entry.order))) {
    errors.push(`${sourceLabel}: "order" must be a finite number`);
  }

  if (entry.roblox !== undefined) {
    if (typeof entry.roblox !== 'object' || entry.roblox === null || Array.isArray(entry.roblox)) {
      errors.push(`${sourceLabel}: "roblox" must be an object`);
    } else {
      if (entry.roblox.url !== undefined && !isExternalUrl(entry.roblox.url)) {
        errors.push(`${sourceLabel}: "roblox.url" must be an http(s) URL`);
      }
    }
  }

  if (entry.screenshots !== undefined) {
    if (!Array.isArray(entry.screenshots)) {
      errors.push(`${sourceLabel}: "screenshots" must be an array`);
    } else {
      for (const item of entry.screenshots) {
        if (typeof item === 'string') continue;
        if (item && typeof item === 'object' && typeof item.src === 'string') continue;
        errors.push(`${sourceLabel}: screenshot entries must be strings or { src, caption? }`);
      }
    }
  }

  return { errors, warnings };
}

export function compareEntries(a, b) {
  const orderA = typeof a.order === 'number' ? a.order : Number.MAX_SAFE_INTEGER;
  const orderB = typeof b.order === 'number' ? b.order : Number.MAX_SAFE_INTEGER;
  if (orderA !== orderB) return orderA - orderB;
  return String(a.title || a.id).localeCompare(String(b.title || b.id), 'en');
}

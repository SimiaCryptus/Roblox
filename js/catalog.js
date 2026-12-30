/**
 * js/catalog.js
 *
 * Zero-dependency catalog renderer for Roblox/index.html.
 * Loads manifest.json, builds tag filters + search, and renders each game's
 * COGNOTIK.md guide in an accessible <dialog> modal.
 */

const gridEl = document.getElementById('catalog-grid');
const tagBarEl = document.getElementById('tag-bar');
const searchEl = document.getElementById('search-input');
const summaryEl = document.getElementById('status-summary');
const themeBtn = document.getElementById('theme-toggle');

const modalEl = document.getElementById('guide-modal');
const modalTitleEl = document.getElementById('modal-title');
const modalMetaEl = document.getElementById('modal-meta');
const modalBodyEl = document.getElementById('modal-body');
const modalRepoEl = document.getElementById('modal-repo');
const modalPlayEl = document.getElementById('modal-play');
const modalCloseEl = document.getElementById('modal-close');

let allEntries = [];
let activeTag = 'All';
let searchQuery = '';

function initTheme() {
  const saved = localStorage.getItem('cognotik-roblox-theme');
  const preferred =
    saved || (window.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark');
  document.documentElement.dataset.theme = preferred;

  themeBtn?.addEventListener('click', () => {
    const next = document.documentElement.dataset.theme === 'light' ? 'dark' : 'light';
    document.documentElement.dataset.theme = next;
    localStorage.setItem('cognotik-roblox-theme', next);
  });
}

function escapeHtml(str) {
  return String(str)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function renderInlineMarkdown(text) {
  return escapeHtml(text)
    .replace(/\[([^\]]+)\]\((https?:\/\/[^)]+)\)/g, '<a href="$2" target="_blank" rel="noopener">$1</a>')
    .replace(/`([^`]+)`/g, '<code>$1</code>')
    .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
    .replace(/\*([^*]+)\*/g, '<em>$1</em>');
}

function renderMarkdown(md) {
  const lines = md.split(/\r?\n/);
  const out = [];
  let inList = false;

  const closeList = () => {
    if (inList) {
      out.push('</ul>');
      inList = false;
    }
  };

  for (const raw of lines) {
    const line = raw.trim();
    if (!line) {
      closeList();
      continue;
    }
    if (line.startsWith('# ')) {
      closeList();
      out.push(`<h1>${renderInlineMarkdown(line.slice(2))}</h1>`);
    } else if (line.startsWith('## ')) {
      closeList();
      out.push(`<h2>${renderInlineMarkdown(line.slice(3))}</h2>`);
    } else if (line.startsWith('### ')) {
      closeList();
      out.push(`<h3>${renderInlineMarkdown(line.slice(4))}</h3>`);
    } else if (line.startsWith('- ') || line.startsWith('* ')) {
      if (!inList) {
        out.push('<ul>');
        inList = true;
      }
      out.push(`<li>${renderInlineMarkdown(line.slice(2))}</li>`);
    } else {
      closeList();
      out.push(`<p>${renderInlineMarkdown(line)}</p>`);
    }
  }
  closeList();
  return out.join('\n');
}

function repoWebUrl(entry) {
  const url = entry.repo?.url;
  if (!url) return 'https://github.com/SimiaCryptus/Roblox';
  return url.replace(/\.git$/, '');
}

async function openGuide(entry) {
  modalTitleEl.textContent = entry.title;
  const metaParts = [];
  if (entry.status) metaParts.push(entry.status);
  if (entry.players) metaParts.push(`${entry.players} players`);
  if (entry.repo?.commit) metaParts.push(`commit ${entry.repo.commit.slice(0, 7)}`);
  modalMetaEl.textContent = metaParts.join(' · ');

  modalRepoEl.href = repoWebUrl(entry);
  const playUrl = entry.roblox?.url || entry.href;
  if (playUrl && /^https?:\/\//i.test(playUrl)) {
    modalPlayEl.href = playUrl;
    modalPlayEl.hidden = false;
  } else {
    modalPlayEl.hidden = true;
  }

  modalBodyEl.innerHTML = '<p>Loading guide…</p>';
  modalEl.showModal();

  try {
    const res = await fetch(`${entry.dir}/${entry.readme}`);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const md = await res.text();
    modalBodyEl.innerHTML = renderMarkdown(md);
  } catch (err) {
    modalBodyEl.innerHTML = `<p>Could not load <code>${escapeHtml(entry.dir)}/${escapeHtml(entry.readme)}</code> (${escapeHtml(err.message)}).</p>`;
  }
}

function renderTags() {
  const tags = new Set(['All']);
  for (const entry of allEntries) {
    for (const t of entry.tags || []) tags.add(t);
  }

  tagBarEl.innerHTML = '';
  for (const tag of tags) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'tag-pill';
    btn.textContent = tag;
    btn.setAttribute('aria-pressed', String(tag === activeTag));
    btn.addEventListener('click', () => {
      activeTag = tag;
      renderTags();
      renderGrid();
    });
    tagBarEl.appendChild(btn);
  }
}

function matches(entry) {
  if (activeTag !== 'All' && !(entry.tags || []).includes(activeTag)) return false;
  if (!searchQuery) return true;
  const hay = `${entry.title} ${entry.description} ${(entry.tags || []).join(' ')} ${entry.id}`.toLowerCase();
  return hay.includes(searchQuery);
}

function renderGrid() {
  const filtered = allEntries.filter(matches);
  summaryEl.textContent = `Showing ${filtered.length} of ${allEntries.length} games`;
  gridEl.innerHTML = '';

  for (const entry of filtered) {
    const card = document.createElement('article');
    card.className = 'card';

    const firstShot = Array.isArray(entry.screenshots) && entry.screenshots.length > 0
      ? (typeof entry.screenshots[0] === 'string' ? entry.screenshots[0] : entry.screenshots[0]?.src)
      : null;
    const thumbPath = entry.thumbnail || firstShot;
    const thumbHtml = thumbPath
      ? `<img class="card-thumb" src="${escapeHtml(entry.dir)}/${escapeHtml(thumbPath)}" alt="${escapeHtml(entry.title)} preview" loading="lazy" />`
      : '';

    const statusBadge = entry.status
      ? `<span class="status-badge" data-status="${escapeHtml(entry.status)}">${escapeHtml(entry.status)}</span>`
      : '';
    const playersMeta = entry.players ? `<span>${escapeHtml(entry.players)} players</span>` : '';

    const tagsHtml = (entry.tags || [])
      .map((t) => `<span class="card-tag">${escapeHtml(t)}</span>`)
      .join('');

    const playUrl = entry.roblox?.url || entry.href;
    const playBtn =
      playUrl && /^https?:\/\//i.test(playUrl)
        ? `<a class="btn btn-primary" href="${escapeHtml(playUrl)}" target="_blank" rel="noopener">Play ↗</a>`
        : '';

    card.innerHTML = `
      <div class="card-head">
        <div class="card-monogram" aria-hidden="true">${escapeHtml(entry.icon || 'RB')}</div>
        <div class="card-title-group">
          <h2>${escapeHtml(entry.title)}</h2>
          <div class="card-meta-row">${statusBadge}${playersMeta}</div>
        </div>
      </div>
      ${thumbHtml}
      <p class="card-desc">${escapeHtml(entry.description)}</p>
      <div class="card-tags">${tagsHtml}</div>
      <div class="card-actions">
        <button type="button" class="btn btn-primary js-guide">${escapeHtml(entry.launchLabel || 'Read Guide')}</button>
        ${playBtn}
        <a class="btn btn-secondary" href="${escapeHtml(repoWebUrl(entry))}" target="_blank" rel="noopener">GitHub ↗</a>
      </div>
    `;

    card.querySelector('.js-guide')?.addEventListener('click', () => openGuide(entry));
    gridEl.appendChild(card);
  }
}

async function init() {
  initTheme();

  modalCloseEl?.addEventListener('click', () => modalEl.close());
  modalEl?.addEventListener('click', (ev) => {
    if (ev.target === modalEl) modalEl.close();
  });

  searchEl?.addEventListener('input', (ev) => {
    searchQuery = ev.target.value.trim().toLowerCase();
    renderGrid();
  });

  try {
    const res = await fetch('manifest.json');
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const manifest = await res.json();
    allEntries = manifest.entries || [];
    renderTags();
    renderGrid();
  } catch (err) {
    summaryEl.textContent = `Failed to load manifest.json (${err.message}). Run "npm run serve" to preview locally.`;
  }
}

init();

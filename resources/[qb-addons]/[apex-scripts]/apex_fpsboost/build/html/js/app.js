/* ══════════════════════════════════════════════
   apex_fpsboost · NUI App
   ══════════════════════════════════════════════ */

'use strict';

// ── State ──────────────────────────────────────
let settings  = {};
let locale    = {};
let presets   = [];
let saveToDB  = true;
let activeTab = 'graphics';

// ── Helpers ────────────────────────────────────
const $ = (sel, ctx = document) => ctx.querySelector(sel);
const nuiPost = (event, data = {}) =>
  fetch(`https://apex_fpsboost/${event}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data),
  });

function t(key) { return locale[key] || key; }

// ── Apply CSS design tokens from server config ──
function applyColors(colors) {
  const root = document.documentElement;

  // Simple token map (non-brand keys)
  const simple = {
    bg           : '--bg',
    'bg-card'    : '--bg-card',
    border       : '--border',
    text         : '--text',
    'notify-bg'  : '--notify-bg',
  };
  for (const [key, prop] of Object.entries(simple)) {
    if (colors[key]) root.style.setProperty(prop, colors[key]);
  }

  // Brand — set base + every alpha variant used in the CSS
  if (colors.brand) {
    const hex = colors.brand;
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    const rgba = (a) => `rgba(${r},${g},${b},${a})`;

    root.style.setProperty('--brand',        hex);
    root.style.setProperty('--brand-text',   hex);   // overridden below with lighter tint
    root.style.setProperty('--brand-shadow', rgba(0.35));
    root.style.setProperty('--brand-a07',  rgba(0.07));
    root.style.setProperty('--brand-a08',  rgba(0.08));
    root.style.setProperty('--brand-a09',  rgba(0.09));
    root.style.setProperty('--brand-a12',  rgba(0.12));
    root.style.setProperty('--brand-a13',  rgba(0.13));
    root.style.setProperty('--brand-a14',  rgba(0.14));
    root.style.setProperty('--brand-a25',  rgba(0.25));
    root.style.setProperty('--brand-a35',  rgba(0.35));
    root.style.setProperty('--brand-a40',  rgba(0.40));
    root.style.setProperty('--brand-a50',  rgba(0.50));

    // Derive a lighter text tint from the brand colour
    const lighten = (c, amt) => Math.min(255, c + amt);
    const textTint = `rgb(${lighten(r,80)},${lighten(g,80)},${lighten(b,80)})`;
    root.style.setProperty('--brand-text', textTint);

    // Derive a slightly darker shade for hover
    const darken = (c, amt) => Math.max(0, c - amt);
    const dark = `rgb(${darken(r,30)},${darken(g,30)},${darken(b,30)})`;
    root.style.setProperty('--brand-dark', dark);
  }
}

// ── Apply locale strings to DOM ─────────────────
function applyLocale() {
  const map = {
    'txt-panel-title'      : 'panel_title',
    'txt-panel-subtitle'   : 'panel_subtitle',
    'txt-fps-label'        : 'fps_label',
    'txt-tab-graphics'     : 'tab_graphics',
    'txt-tab-world'        : 'tab_world',
    'txt-tab-weather'      : 'tab_weather',
    'txt-tab-presets'      : 'tab_presets',
    'txt-tab-advanced'     : 'tab_advanced',
    'txt-sec-shadows'      : 'sec_shadows',
    'txt-sec-reflections'  : 'sec_reflections',
    'txt-sec-particles'    : 'sec_particles',
    'txt-sec-grass'        : 'sec_grass',
    'txt-sec-postfx'       : 'sec_postfx',
    'txt-sec-ao'           : 'sec_ao',
    'txt-sec-motionblur'   : 'sec_motionblur',
    'txt-sec-dof'          : 'sec_dof',
    'txt-sec-tessellation' : 'sec_tessellation',
    'txt-sec-longshadows'  : 'sec_longshadows',
    'txt-lbl-lod'          : 'lbl_lod',
    'txt-lbl-shadowdist'   : 'lbl_shadowdist',
    'txt-lbl-renderdist'   : 'lbl_renderdist',
    'txt-lbl-distscaling'  : 'lbl_distscaling',
    'txt-sec-peddensity'   : 'sec_peddensity',
    'txt-sec-vehdensity'   : 'sec_vehdensity',
    'txt-sec-ambientpeds'  : 'sec_ambientpeds',
    'txt-sec-ambientveh'   : 'sec_ambientveh',
    'txt-sec-parkedveh'    : 'sec_parkedveh',
    'txt-sec-rain'         : 'sec_rain',
    'txt-sec-wind'         : 'sec_wind',
    'txt-sec-fog'          : 'sec_fog',
    'txt-sec-distlights'   : 'sec_distlights',
    'txt-enable-all'       : 'btn_enable_all',
    'txt-disable-all'      : 'btn_disable_all',
    'txt-btn-save'         : 'btn_save',
    'txt-btn-reset'        : 'btn_reset',
  };
  for (const [id, key] of Object.entries(map)) {
    const el = document.getElementById(id);
    if (el) el.textContent = t(key);
  }
}

// ── Render toggles & sliders from settings ──────
function renderSettings() {
  // Toggles
  document.querySelectorAll('.toggle-row[data-key]').forEach(row => {
    const key = row.dataset.key;
    const sw  = row.querySelector('.toggle-switch');
    if (!sw) return;
    const val = settings[key];
    sw.classList.toggle('on', !!val);
    row.classList.toggle('active', !!val);
  });

  // Sliders
  document.querySelectorAll('.apex-slider[data-key]').forEach(input => {
    const key = input.dataset.key;
    const val = settings[key];
    if (val !== undefined) {
      input.value = val;
      updateSliderValue(key, val);
    }
  });

  // Highlight active preset
  highlightActivePreset();

  // DB status
  const dbEl = document.getElementById('txt-db-status');
  if (dbEl) dbEl.textContent = `DB Persistence: ${saveToDB ? 'Enabled' : 'Disabled'}`;
}

function updateSliderValue(key, val) {
  const el = document.getElementById(`val-${key}`);
  if (!el) return;
  const unitEl = el.querySelector('.unit');
  const unitHTML = unitEl ? unitEl.outerHTML : '';
  const numericKeys = ['shadowDistance','renderDistance'];
  const parsed = parseFloat(val);
  const display = numericKeys.includes(key) ? Math.round(parsed) : parseFloat(parsed.toFixed(2));
  el.innerHTML = display + unitHTML;
}

function highlightActivePreset() {
  // Compare every boolean+numeric setting to find a matching preset
  const match = presets.find(p => {
    return Object.keys(p.settings).every(k => {
      if (k === 'profileName') return true; // ignore label
      return p.settings[k] === settings[k];
    });
  });
  const activeId = match ? match.id : null;
  document.querySelectorAll('.preset-card').forEach(card => {
    card.classList.toggle('active-preset', card.dataset.preset === activeId);
  });
}

// ── Build presets tab ───────────────────────────
function buildPresets(presetsData) {
  const grid = document.getElementById('preset-grid');
  if (!grid) return;
  grid.innerHTML = '';
  const descMap = {
    ultra : 'preset_desc_ultra',
    high  : 'preset_desc_high',
    medium: 'preset_desc_medium',
    low   : 'preset_desc_low',
    potato: 'preset_desc_potato',
    custom: '',
  };
  const nameMap = {
    ultra : 'preset_ultra',
    high  : 'preset_high',
    medium: 'preset_medium',
    low   : 'preset_low',
    potato: 'preset_potato',
  };
  for (const p of presetsData) {
    const card = document.createElement('div');
    card.className = 'preset-card';
    card.dataset.preset = p.id;
    card.innerHTML = `
      <div class="preset-icon"><i class="${p.icon}"></i></div>
      <div class="preset-name">${t(nameMap[p.id] || '') || p.settings.profileName}</div>
      <div class="preset-desc">${t(descMap[p.id] || '') || ''}</div>
      <button class="preset-apply-btn">${t('btn_apply_preset')}</button>
    `;
    card.querySelector('.preset-apply-btn').addEventListener('click', (e) => {
      e.stopPropagation();
      applyPreset(p.id);
    });
    card.addEventListener('click', () => applyPreset(p.id));
    grid.appendChild(card);
  }
}

function applyPreset(id) {
  const found = presets.find(p => p.id === id);
  if (!found) return;
  // Full replacement — preset defines every value
  settings = Object.assign({}, found.settings);
  renderSettings();
  nuiPost('applyPreset', { preset: id });
  showToast(t('notif_preset_applied').replace('%s', t(`preset_${id}`) || id), 'success');
}

// ── Tabs ────────────────────────────────────────
function switchTab(tab) {
  activeTab = tab;
  document.querySelectorAll('.tab').forEach(btn =>
    btn.classList.toggle('active', btn.dataset.tab === tab)
  );
  document.querySelectorAll('.tab-content').forEach(el =>
    el.classList.toggle('active', el.id === `tab-${tab}`)
  );
}

// ── Toast (in-UI fallback notification) ─────────
let toastWrap = null;
function showToast(msg, type = 'info') {
  if (!toastWrap) {
    toastWrap = document.createElement('div');
    toastWrap.className = 'apex-toast-wrap';
    document.body.appendChild(toastWrap);
  }
  const toast = document.createElement('div');
  toast.className = `apex-toast ${type}`;
  toast.textContent = msg;
  toastWrap.appendChild(toast);
  setTimeout(() => toast.remove(), 3500);
}

// ── Event bindings ───────────────────────────────
function bindEvents() {
  // Close
  document.getElementById('btn-close')?.addEventListener('click', () => {
    nuiPost('closePanel');
    hidePanel();
  });

  // Tabs
  document.querySelectorAll('.tab[data-tab]').forEach(btn =>
    btn.addEventListener('click', () => switchTab(btn.dataset.tab))
  );

  // Toggles
  document.querySelectorAll('.toggle-row[data-key]').forEach(row => {
    row.addEventListener('click', () => {
      const key = row.dataset.key;
      settings[key] = !settings[key];
      const sw = row.querySelector('.toggle-switch');
      sw?.classList.toggle('on', settings[key]);
      row.classList.toggle('active', settings[key]);
    });
  });

  // Sliders
  document.querySelectorAll('.apex-slider[data-key]').forEach(input => {
    input.addEventListener('input', () => {
      const key = input.dataset.key;
      settings[key] = parseFloat(input.value);
      updateSliderValue(key, settings[key]);
    });
  });

  // Enable / Disable all
  document.getElementById('btn-enable-all')?.addEventListener('click', () => {
    for (const key of Object.keys(settings)) {
      if (typeof settings[key] === 'boolean') settings[key] = true;
    }
    renderSettings();
    nuiPost('enableAll');
  });

  document.getElementById('btn-disable-all')?.addEventListener('click', () => {
    for (const key of Object.keys(settings)) {
      if (typeof settings[key] === 'boolean') settings[key] = false;
    }
    renderSettings();
    nuiPost('disableAll');
  });

  // Save — notification comes from server via apex_notify bridge
  document.getElementById('btn-save')?.addEventListener('click', () => {
    nuiPost('saveSettings', settings);
  });

  // Reset — server sends back defaults + notification
  document.getElementById('btn-reset')?.addEventListener('click', () => {
    nuiPost('resetSettings');
  });

  // Keyboard: Escape closes
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      nuiPost('closePanel');
      hidePanel();
    }
  });
}

// ── Panel visibility ─────────────────────────────
function showPanel(data) {
  if (data) {
    settings = Object.assign({}, settings, data.settings || {});
    if (data.fps !== undefined) document.getElementById('fps-value').textContent = data.fps;
  }
  renderSettings();
  document.getElementById('app').classList.remove('hidden');
}

function hidePanel() {
  document.getElementById('app').classList.add('hidden');
}

// ── NUI message handler ──────────────────────────
window.addEventListener('message', (ev) => {
  const data = ev.data;
  if (!data || !data.action) return;

  switch (data.action) {
    case 'init':
      if (data.colors)   applyColors(data.colors);
      if (data.locale)   locale = data.locale;
      if (data.presets)  { presets = data.presets; buildPresets(presets); }
      if (data.settings) settings = Object.assign({}, settings, data.settings);
      saveToDB = !!data.saveToDB;
      applyLocale();
      renderSettings();
      break;

    case 'open':
      showPanel(data);
      break;

    case 'close':
      hidePanel();
      break;

    case 'fps':
      if (document.getElementById('fps-value'))
        document.getElementById('fps-value').textContent = data.value;
      break;

    case 'applySettings':
      if (data.settings) {
        // Full replacement (used by reset — wipe old values, don't merge)
        settings = Object.assign({}, data.settings);
        renderSettings();
      }
      break;
  }
});

// ── Boot ─────────────────────────────────────────
document.addEventListener('DOMContentLoaded', () => {
  bindEvents();
  // Retry ready signal until Lua callback is registered
  const signalReady = () => {
    nuiPost('ready').catch(() => setTimeout(signalReady, 200));
  };
  signalReady();
});

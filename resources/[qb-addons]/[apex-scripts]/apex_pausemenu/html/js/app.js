/* ============================================================
   apex_pausemenu — Advanced Pause Menu — NUI app
   ────────────────────────────────────────────────────────────
   ONE coherent unit with index.html + style.css. Implements the
   full Lua→JS message contract (§2) and calls every JS→Lua
   callback (§4) through post(). Honours Config.features when
   rendering. Persists theme/accent/lang/mapAnim to localStorage.

   Design system, message-bus shape, post() helper and the
   hex→hsl / hsl→hex accent helpers are copied/adapted from
   apex_banking so the look + behaviour match the Apex suite.
   ============================================================ */
(() => {
'use strict';

// ─── Resource handle ───────────────────────────────────────
// In CEF, GetParentResourceName() resolves the owning resource so
// fetch() hits the right NUI callback host. Outside CEF (a normal
// browser, for dev) it is undefined → we flag DEV and self-bootstrap
// with mock data further down so the layout renders standalone.
const IN_CEF = (typeof GetParentResourceName === 'function');
const RES = IN_CEF ? GetParentResourceName() : 'apex_pausemenu';

const $  = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));
const on = (el, ev, cb, opts) => el && el.addEventListener(ev, cb, opts);

// post(name, data) — the one fetch helper for every JS→Lua callback.
// In DEV (no CEF) it resolves to {} so handlers stay side-effect-free.
const post = (name, data = {}) => {
    if (!IN_CEF) { return Promise.resolve({}); }
    return fetch(`https://${RES}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data),
    }).then(r => r.json()).catch(() => ({}));
};

// Fire a native UI sound (hover/nav/click) through the play_sound callback.
// open/close are played by client/main.lua directly. Honours Config.sounds.
const sfx = (alias) => post('play_sound', { alias });

// ════════════════════════════════════════════════════════════
// RUNTIME STATE — filled by the Lua `bootstrap` + `open` messages.
// ════════════════════════════════════════════════════════════
const Runtime = {
    version: '',
    brand:    { name: 'XYZ RP' },
    theme:    {},
    features: {},                                   // Config.features booleans
    currency: { symbol: '$', position: 'before' },
    socials:  [],
    navExtra: [],
    locales:  {},                                   // { code: { ...table } } (optional)
    locale:   {},                                   // active language table
    openHint: 'ESC',
};

// Live data sets (mutated by `open` / `data` / `pushData`).
const State = {
    player:  { name: '—', id: 0, cid: '—', job: '—', gang: 'NONE', cash: 0, bank: 0, playtime: 0 },
    server:  { name: 'Server', online: 0, max: 0 },
    isAdmin: false,
    rules:   [],
    pages:   [],
    keybinds: [],
    announcements: [],

    // UI-only state
    view: 'home',          // current main view
    adminMode: false,      // admin edit toggle
    newsIdx: 0,            // current announcement in the carousel
    activePage: null,      // selected page id in the PAGES panel
    rulesPreview: false,   // RULES Edit⇄Preview state
    pagesPreview: false,   // PAGES Edit⇄Preview state
};

// ────────────────────────────────────────────────────────────
// i18n — tiny translator over the active language table. Mirrors
// apex_banking's t(): %s placeholders replaced in order; missing
// keys fall through to the raw key (so gaps are visible, not blank).
// ────────────────────────────────────────────────────────────
const t = (key, ...args) => {
    let s = (Runtime.locale && Runtime.locale[key]);
    if (s == null) s = key;
    if (args.length) {
        let i = 0;
        s = String(s).replace(/%s/g, () => (i < args.length ? String(args[i++]) : '%s'));
    }
    return s;
};

// ────────────────────────────────────────────────────────────
// FORMATTERS
// ────────────────────────────────────────────────────────────
// Money via the configured currency symbol + position (before/after).
const fmtMoney = (n) => {
    n = Math.floor(Number(n) || 0);
    const neg = n < 0; n = Math.abs(n);
    const s = n.toLocaleString('en-US');
    const cur = Runtime.currency || { symbol: '$', position: 'before' };
    return (neg ? '-' : '') + (cur.position === 'after' ? `${s} ${cur.symbol}` : `${cur.symbol}${s}`);
};
// Playtime: minutes → HH:MM (zero-padded, hours can exceed 99).
const fmtPlaytime = (mins) => {
    mins = Math.max(0, Math.floor(Number(mins) || 0));
    const h = Math.floor(mins / 60), m = mins % 60;
    return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
};

// ────────────────────────────────────────────────────────────
// HTML ESCAPE + RICH-TEXT SANITISER
// ────────────────────────────────────────────────────────────
// esc(): plain-text escaping for any value interpolated into HTML.
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, c => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
})[c]);

// sanitizeRich(): the contract §3 whitelist. Rich bodies come from a
// contenteditable editor and are persisted server-side, so we MUST
// re-sanitise on render: strip everything except the safe tag set,
// drop all attributes except href (on <a>) and src (on <img>), and
// neutralise javascript:/data: vectors. <a> clicks route through the
// open_url callback (handled by a delegated listener), never navigate.
const RICH_TAGS = new Set(['B','I','U','STRONG','EM','P','BR','UL','OL','LI','A','IMG','H3','H4','SPAN']);
function sanitizeRich(html) {
    const tpl = document.createElement('template');
    tpl.innerHTML = String(html || '');
    const walk = (node) => {
        // Iterate over a static copy — we mutate children as we go.
        Array.from(node.childNodes).forEach((child) => {
            if (child.nodeType === Node.TEXT_NODE) return;
            if (child.nodeType !== Node.ELEMENT_NODE) { child.remove(); return; }
            const tag = child.tagName;
            if (!RICH_TAGS.has(tag)) {
                // Unwrap unknown tags: keep their (sanitised) children,
                // discard the wrapper, so pasted markup degrades safely.
                walk(child);
                while (child.firstChild) node.insertBefore(child.firstChild, child);
                child.remove();
                return;
            }
            // Strip every attribute, then re-add only the allowed ones.
            const attrs = Array.from(child.attributes);
            attrs.forEach(a => child.removeAttribute(a.name));
            if (tag === 'A') {
                const href = attrs.find(a => a.name.toLowerCase() === 'href');
                const url = (href && href.value) || '';
                if (/^https?:\/\//i.test(url)) {
                    child.setAttribute('href', url);
                    child.setAttribute('data-extern', '1');   // route via open_url
                }
            } else if (tag === 'IMG') {
                const src = attrs.find(a => a.name.toLowerCase() === 'src');
                const url = (src && src.value) || '';
                if (/^https?:\/\//i.test(url)) child.setAttribute('src', url);
                else { child.remove(); return; }
            }
            walk(child);
        });
    };
    walk(tpl.content);
    return tpl.innerHTML;
}

// ════════════════════════════════════════════════════════════
// BRAND COLOUR HELPERS (reused VERBATIM from apex_banking)
// Recompute the whole --brand-* ramp from a single accent hex so
// every token (50…900 + alpha variants) follows the chosen colour
// from the first paint — not just --brand-500.
// ════════════════════════════════════════════════════════════
function _hexToRgb(hex) {
    const h = (hex || '').replace('#', '');
    const n = h.length === 3 ? h.split('').map(c => c + c).join('') : h;
    return {
        r: parseInt(n.slice(0, 2), 16) || 0,
        g: parseInt(n.slice(2, 4), 16) || 0,
        b: parseInt(n.slice(4, 6), 16) || 0,
    };
}
function _rgbToHsl({ r, g, b }) {
    r/=255; g/=255; b/=255;
    const mx = Math.max(r,g,b), mn = Math.min(r,g,b);
    let h, s, l = (mx + mn) / 2;
    if (mx === mn) { h = s = 0 }
    else {
        const d = mx - mn;
        s = l > .5 ? d / (2 - mx - mn) : d / (mx + mn);
        switch (mx) {
            case r: h = (g - b) / d + (g < b ? 6 : 0); break;
            case g: h = (b - r) / d + 2; break;
            case b: h = (r - g) / d + 4; break;
        }
        h /= 6;
    }
    return { h: h * 360, s: s * 100, l: l * 100 };
}
function _hslToHex(h, s, l) {
    h /= 360; s /= 100; l /= 100;
    const hue2rgb = (p, q, t) => {
        if (t < 0) t += 1; if (t > 1) t -= 1;
        if (t < 1/6) return p + (q - p) * 6 * t;
        if (t < 1/2) return q;
        if (t < 2/3) return p + (q - p) * (2/3 - t) * 6;
        return p;
    };
    let r, g, b;
    if (s === 0) { r = g = b = l }
    else {
        const q = l < .5 ? l * (1 + s) : l + s - l * s;
        const p = 2 * l - q;
        r = hue2rgb(p, q, h + 1/3);
        g = hue2rgb(p, q, h);
        b = hue2rgb(p, q, h - 1/3);
    }
    const to = (x) => Math.round(x * 255).toString(16).padStart(2, '0');
    return '#' + to(r) + to(g) + to(b);
}
function _hexToRgba(hex, a) {
    const { r, g, b } = _hexToRgb(hex);
    return `rgba(${r},${g},${b},${a})`;
}

// Single source of truth for re-tinting the whole brand ramp.
function applyBrandRamp(hex) {
    if (!hex) return;
    const root = document.documentElement.style;
    const { h, s } = _rgbToHsl(_hexToRgb(hex));
    const ramp = {
        50: 96, 100: 92, 200: 84, 300: 75, 400: 65,
        500: null, 600: 47, 700: 38, 800: 30, 900: 22,
    };
    Object.entries(ramp).forEach(([step, l]) => {
        const v = l == null ? hex : _hslToHex(h, s, l);
        root.setProperty(`--brand-${step}`, v);
    });
    [['a05', .05], ['a08', .08], ['a12', .12],
     ['a18', .18], ['a25', .25], ['a40', .40]]
    .forEach(([k, a]) => root.setProperty(`--brand-${k}`, _hexToRgba(hex, a)));
}

// ════════════════════════════════════════════════════════════
// LOCAL SETTINGS — persisted per-PC in localStorage.
//   { theme:'dark'|'light', accent:'#hex', lang:'en', mapAnim:bool }
// Accent default comes from Config.theme.brand (set on bootstrap).
// ════════════════════════════════════════════════════════════
const LS_KEY = 'apex_pausemenu:settings';
const Settings = (() => {
    const DEFAULTS = { theme: 'dark', accent: '#1F5EFF', lang: 'en', mapAnim: true };
    let data = { ...DEFAULTS };
    function load() {
        try {
            const raw = localStorage.getItem(LS_KEY);
            if (raw) data = { ...DEFAULTS, ...JSON.parse(raw) };
        } catch (_) { data = { ...DEFAULTS }; }
        return data;
    }
    function save() {
        try { localStorage.setItem(LS_KEY, JSON.stringify(data)); } catch (_) {}
    }
    return {
        get(k) { return k ? data[k] : data; },
        set(k, v) { data[k] = v; save(); },
        reset() { data = { ...DEFAULTS, accent: Runtime.theme.brand || DEFAULTS.accent }; save(); return data; },
        defaults() { return { ...DEFAULTS, accent: Runtime.theme.brand || DEFAULTS.accent }; },
        load,
    };
})();

// Apply the theme attribute to BOTH the shell and <body> so the
// modal overlays (confirm/prompt) inherit the light/dark tokens too.
function applyThemeMode(mode) {
    const shell = $('.esc-shell');
    if (shell) shell.setAttribute('data-theme', mode);
    document.body.setAttribute('data-theme', mode);
    // Sync the top-bar toggle icon + the UI-settings segmented control.
    const tIcon = $('#esc-theme-toggle i');
    if (tIcon) tIcon.className = mode === 'light' ? 'fa-solid fa-sun' : 'fa-solid fa-moon';
    $$('#esc-theme-seg .esc-seg-btn').forEach(b =>
        b.classList.toggle('active', b.dataset.themeVal === mode));
}

// Apply the accent hex everywhere (ramp + picker swatch + hex chip).
function applyAccent(hex) {
    if (!hex) return;
    applyBrandRamp(hex);
    const inp = $('#esc-accent-input'); if (inp) inp.value = hex;
    const swatch = $('.color-swatch-big'); if (swatch) swatch.style.background = hex;
    const chip = $('#esc-accent-hex'); if (chip) chip.textContent = hex.toUpperCase();
    $$('#esc-accent-presets .preset-swatch').forEach(s =>
        s.classList.toggle('active', (s.dataset.hex || '').toLowerCase() === hex.toLowerCase()));
}

// ════════════════════════════════════════════════════════════
// LOCALE — apply static [data-i18n] strings + keep active table.
// ════════════════════════════════════════════════════════════
function applyLocale(loc) {
    if (!loc) return;
    Runtime.locale = loc;
    $$('[data-i18n]').forEach(el => {
        const v = loc[el.dataset.i18n]; if (v != null) el.textContent = v;
    });
    $$('[data-i18n-ph]').forEach(el => {
        const v = loc[el.dataset.i18nPh]; if (v != null) el.setAttribute('placeholder', v);
    });
    $$('[data-i18n-title]').forEach(el => {
        const v = loc[el.dataset.i18nTitle]; if (v != null) el.setAttribute('title', v);
    });
}

// ════════════════════════════════════════════════════════════
// NOTIFY (toast fallback) — verbatim aesthetic from apex_banking.
// ════════════════════════════════════════════════════════════
const Notify = (() => {
    let host;
    const ensure = () => { if (!host) host = $('#notify-container'); return host; };
    return ({ title, message, type = 'info', duration = 4000, position = 'top-right' }) => {
        if (!feat('notifications')) return;   // notifications disabled (Config.features.notifications)
        const root = ensure(); if (!root) return;
        root.className = `notify-container pos-${position}`;
        const el = document.createElement('div');
        el.className = `notify-card ${type}`;
        const icon = type === 'error' ? 'fa-circle-xmark'
                  : type === 'success' ? 'fa-circle-check'
                  : type === 'warning' ? 'fa-triangle-exclamation'
                  : 'fa-circle-info';
        el.innerHTML = `
            <div class="notify-header">
                <i class="notify-icon fa-solid ${icon}"></i>
                <span class="notify-title">${esc(title || (Runtime.brand && Runtime.brand.name) || 'Pause Menu')}</span>
            </div>
            <div class="notify-body">${esc(message ?? '')}</div>
            <div class="notify-progress"><div class="notify-progress-bar"></div></div>`;
        root.appendChild(el);
        const bar = el.querySelector('.notify-progress-bar');
        bar.animate([{ transform: 'scaleX(1)' }, { transform: 'scaleX(0)' }], { duration, easing: 'linear' });
        setTimeout(() => el.remove(), duration);
    };
})();

// ════════════════════════════════════════════════════════════
// CONFIRM + PROMPT MODALS — small promise-based helpers.
// ════════════════════════════════════════════════════════════
const Confirm = (() => {
    const overlay = $('#esc-confirm-overlay');
    const titleEl = $('#esc-confirm-title');
    const contentEl = $('#esc-confirm-content');
    const yesEl = $('#esc-confirm-yes');
    const noEl  = $('#esc-confirm-no');
    let resolver = null;
    function close(v) { overlay.hidden = true; const r = resolver; resolver = null; if (r) r(v); }
    on(yesEl, 'click', () => close(true));
    on(noEl,  'click', () => close(false));
    return (title, content, okLabel) => new Promise((resolve) => {
        resolver = resolve;
        titleEl.textContent = title || 'Confirm';
        contentEl.textContent = content || '';
        yesEl.textContent = okLabel || 'Confirm';
        overlay.hidden = false;
    });
})();

const Prompt = (() => {
    const overlay = $('#esc-prompt-overlay');
    const titleEl = $('#esc-prompt-title');
    const labelEl = $('#esc-prompt-label');
    const inputEl = $('#esc-prompt-input');
    const okEl = $('#esc-prompt-ok');
    const cancelEl = $('#esc-prompt-cancel');
    const xEl = $('#esc-prompt-x');
    let resolver = null;
    function close(v) { overlay.hidden = true; const r = resolver; resolver = null; if (r) r(v); }
    on(okEl, 'click', () => close(inputEl.value));
    on(cancelEl, 'click', () => close(null));
    on(xEl, 'click', () => close(null));
    on(inputEl, 'keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); close(inputEl.value); } });
    return (title, label, initial) => new Promise((resolve) => {
        resolver = resolve;
        titleEl.textContent = title || 'Input';
        labelEl.textContent = label || 'Value';
        inputEl.value = initial || '';
        overlay.hidden = false;
        setTimeout(() => inputEl.focus(), 30);
    });
})();

// Small id helper for new rows created in the editors.
let _seq = 0;
const uid = (p) => `${p}_${Date.now().toString(36)}_${(_seq++).toString(36)}`;

// ────────────────────────────────────────────────────────────
// CLIPBOARD — robust copy for CEF. navigator.clipboard is often
// unavailable / blocked inside Chromium Embedded Framework, so we
// primarily use a throwaway <textarea> + execCommand('copy') (which
// works reliably in CEF), and fall back to the async API if present.
// Returns true on success.
// ────────────────────────────────────────────────────────────
function copyText(text) {
    const str = String(text ?? '');
    // Primary path: temporary textarea + execCommand (CEF-friendly).
    try {
        const ta = document.createElement('textarea');
        ta.value = str;
        ta.setAttribute('readonly', '');
        // Keep it off-screen + non-interactive so it never flashes or scrolls.
        ta.style.position = 'fixed';
        ta.style.top = '-9999px';
        ta.style.left = '-9999px';
        ta.style.opacity = '0';
        ta.style.pointerEvents = 'none';
        document.body.appendChild(ta);
        ta.focus();
        ta.select();
        ta.setSelectionRange(0, str.length);
        let ok = false;
        try { ok = document.execCommand('copy'); } catch (_) { ok = false; }
        document.body.removeChild(ta);
        if (ok) return true;
    } catch (_) {}
    // Fallback: async Clipboard API when exposed (fire-and-forget).
    try {
        if (navigator.clipboard && navigator.clipboard.writeText) {
            navigator.clipboard.writeText(str).catch(() => {});
            return true;
        }
    } catch (_) {}
    return false;
}

// Does a feature toggle allow rendering? Missing key → default ON.
const feat = (name) => Runtime.features[name] !== false;

// ════════════════════════════════════════════════════════════
// NAV — built from a feature-gated list + Config.navExtra.
// Each item carries either a `view` (internal panel) or an `action`
// (builtin map/settings, command, or url routed through Lua).
// ════════════════════════════════════════════════════════════
function buildNav() {
    const nav = $('#esc-nav');
    if (!nav) return;
    const items = [];
    // HOME is always first so there's a clear way back to the home view from
    // any panel (RULES/PAGES/…). It carries view:'home' like the panels.
    items.push({ id: 'home', label: t('nav_home'), icon: 'fa-house', view: 'home' });
    if (feat('mapCard'))     items.push({ id: 'map',      label: t('nav_map'),      icon: 'fa-map-location-dot', action: 'map' });
    if (feat('rules'))       items.push({ id: 'rules',    label: t('nav_rules'),    icon: 'fa-scale-balanced',  view: 'rules' });
    if (feat('pages'))       items.push({ id: 'pages',    label: t('nav_pages'),    icon: 'fa-book-open',       view: 'pages' });
    if (feat('keybinds'))    items.push({ id: 'keybinds', label: t('nav_keybinds'), icon: 'fa-keyboard',        view: 'keybinds' });
    if (feat('settingsCard'))items.push({ id: 'settings', label: t('nav_settings'), icon: 'fa-gear',            action: 'settings' });
    if (feat('uiSettings'))  items.push({ id: 'ui',       label: t('nav_ui'),       icon: 'fa-sliders',         view: 'ui' });

    // Custom nav buttons from Config.navExtra (command / url / builtin).
    (Runtime.navExtra || []).forEach(n => {
        items.push({ id: n.id, label: n.label, icon: (n.icon || 'fa-circle').replace(/^fa-(solid|brands|regular)\s+/, ''), nav: n });
    });

    nav.innerHTML = '';
    items.forEach(it => {
        const b = document.createElement('button');
        b.className = 'esc-nav-item';
        b.dataset.navid = it.id;
        const iconClass = it.icon.startsWith('fa-solid') || it.icon.startsWith('fa-brands') || it.icon.startsWith('fa-regular')
            ? it.icon : `fa-solid ${it.icon}`;
        b.innerHTML = `<i class="${iconClass}"></i><span>${esc(it.label)}</span>`;
        on(b, 'click', () => handleNav(it));
        on(b, 'mouseenter', () => sfx('hover'));
        nav.appendChild(b);
    });
    syncNavActive();
}

function handleNav(it) {
    sfx('nav');
    if (it.view) { showView(it.view); return; }
    if (it.action === 'map') { post('open_map'); return; }
    if (it.action === 'settings') { post('open_settings'); return; }
    if (it.nav) {                                   // Config.navExtra entry
        const a = it.nav.action || {};
        if (a.type === 'url' && a.value) post('open_url', { url: a.value });
        else post('nav_action', { id: it.nav.id });
        return;
    }
    post('nav_action', { id: it.id });
}

function syncNavActive() {
    // HOME now lives in the nav (id 'home', view 'home'), so it lights up like
    // any other view-backed item — no longer excluded.
    $$('#esc-nav .esc-nav-item').forEach(b =>
        b.classList.toggle('active', b.dataset.navid === State.view));
}

// ════════════════════════════════════════════════════════════
// VIEW SWITCHER — home + sliding panels share .esc-view sections.
// ════════════════════════════════════════════════════════════
function showView(view) {
    State.view = view;
    $$('.esc-view').forEach(v => v.hidden = v.dataset.view !== view);
    syncNavActive();
    syncAdminToggle();   // keep the top-bar ADMIN MODE button correct on every view
    // Lazy re-render the panel we're entering so it always reflects
    // the latest data + admin state.
    if (view === 'home')     renderHome();
    if (view === 'rules')    renderRules();
    if (view === 'pages')    renderPages();
    if (view === 'keybinds') renderKeybinds();
    if (view === 'ui')       renderUISettings();
}

// ════════════════════════════════════════════════════════════
// SIDEBAR — profile, info rows, socials. Feature-gated.
// ════════════════════════════════════════════════════════════
function renderSidebar() {
    const sb = $('#esc-sidebar');
    if (sb) sb.style.display = feat('playerInfo') ? '' : 'none';

    $('#esc-pname').textContent = State.player.name || '—';
    // ID + CID chips hide together under the charId toggle.
    const ids = $('.esc-pids');
    if (ids) ids.style.display = feat('charId') ? '' : 'none';
    $('#esc-pid').textContent  = `ID #${State.player.id ?? 0}`;
    // CID can be a long ugly string (e.g. "char1:c14af…") — render it as a
    // truncating chip and expose the FULL value via the title tooltip.
    const cidEl = $('#esc-pcid');
    if (cidEl) {
        const cid = String(State.player.cid ?? '—');
        const cidTextEl = $('#esc-pcid-text');
        if (cidTextEl) cidTextEl.textContent = `CID ${cid}`;   // inner span only — keep the copy button
        cidEl.title = cid;   // full value on hover (text truncates with ellipsis)
    }
    $('#esc-ptag').textContent = (Runtime.locale && Runtime.locale.brand_tagline) || 'Your story starts here.';

    // Per-row feature gating + value binding.
    setRow('job', feat('job'), State.player.job || '—');
    setRow('gang', feat('gang'), State.player.gang || 'NONE');
    setRow('cash', feat('cash'), fmtMoney(State.player.cash));
    setRow('bank', feat('bank'), fmtMoney(State.player.bank));
    setRow('playtime', feat('playtime'), fmtPlaytime(State.player.playtime));
    setRow('players', feat('onlinePlayers'), `${State.server.online ?? 0}/${State.server.max ?? 0}`);

    renderSocials();
}
function setRow(key, show, value) {
    const row = $(`.esc-info-row[data-feat="${key === 'players' ? 'onlinePlayers' : key}"]`);
    if (row) row.hidden = !show;
    const val = $(`#esc-val-${key}`);
    if (val) val.textContent = value;
}
function renderSocials() {
    const wrap = $('#esc-socials');
    if (wrap) wrap.hidden = !(feat('socials') && (Runtime.socials || []).length);
    const row = $('#esc-socials-row');
    if (!row) return;
    row.innerHTML = '';
    (Runtime.socials || []).forEach(s => {
        const b = document.createElement('button');
        b.className = 'esc-social-btn';
        const ic = s.icon || 'fa-solid fa-link';
        b.innerHTML = `<i class="${ic}"></i><span>${esc(s.label || s.id)}</span>`;
        on(b, 'click', () => post('open_url', { url: s.url }));
        row.appendChild(b);
    });
}

// Live-refresh just the volatile values (money / playtime / online).
function applyRefresh(p) {
    if (p.player) {
        if (p.player.cash != null)     State.player.cash = p.player.cash;
        if (p.player.bank != null)     State.player.bank = p.player.bank;
        if (p.player.playtime != null) State.player.playtime = p.player.playtime;
    }
    if (p.server) {
        if (p.server.online != null) State.server.online = p.server.online;
        if (p.server.max != null)    State.server.max = p.server.max;
    }
    $('#esc-val-cash').textContent = fmtMoney(State.player.cash);
    $('#esc-val-bank').textContent = fmtMoney(State.player.bank);
    $('#esc-val-playtime').textContent = fmtPlaytime(State.player.playtime);
    $('#esc-val-players').textContent = `${State.server.online ?? 0}/${State.server.max ?? 0}`;
}

// ════════════════════════════════════════════════════════════
// HOME CARDS — MAP + GAME SETTINGS launchers, feature-gated.
// ════════════════════════════════════════════════════════════
function renderHome() {
    // Hero welcome (the player STATS stay in the sidebar — not repeated here).
    const heroName = $('#esc-hero-name');
    if (heroName) heroName.textContent = State.player.name || '—';
    const heroSub = $('#esc-hero-sub');
    if (heroSub) heroSub.textContent = State.server.name || '';
    const hero = $('#esc-hero');
    if (hero) hero.hidden = !feat('playerInfo');

    // Auto-rotating carousel of page summaries (pauses on hover; "See more").
    renderPagesCarousel();

    const mapCard = $('#esc-card-map');
    if (mapCard) mapCard.hidden = !feat('mapCard');
    const setCard = $('#esc-card-settings');
    if (setCard) setCard.hidden = !feat('settingsCard');

    // The ADMIN MODE toggle is a floating FAB (#esc-admin-toggle) in the
    // overlay; it's synced via syncAdminToggle() on open + every showView.
    // The old home admin-bar (#esc-admin-bar) was removed from the markup.

    // Keep the Home column FULL even when PROJECT NEWS is disabled. The news
    // panel is normally the only flex:1 child, so without it the launch cards
    // would pin to the top and leave the lower area blank. Toggling .news-off
    // lets CSS stretch the launch grid + cards to fill the column instead
    // (honours the "zero dead space" requirement for every feature config).
    const home = $('.esc-view[data-view="home"]');
    if (home) home.classList.toggle('news-off', !feat('projectNews'));

    renderNews();
}

// ── PAGES CAROUSEL — auto-rotating summaries of the custom pages. Advances
// on a timer, PAUSES while hovered, and each slide's "See more" opens the
// full page (sets State.activePage + switches to the pages view). Distinct
// from the sidebar (player stats) so no information is repeated. ──────────
let _pcarIdx = 0, _pcarTimer = null, _pcarPaused = false;

// Strip rich HTML to a short plain-text excerpt for a slide.
function plainExcerpt(html, max = 130) {
    const tpl = document.createElement('template');
    tpl.innerHTML = sanitizeRich(html || '');
    let txt = (tpl.content.textContent || '').replace(/\s+/g, ' ').trim();
    if (txt.length > max) txt = txt.slice(0, max - 1).trimEnd() + '…';
    return txt;
}
function pcarStop() { if (_pcarTimer) { clearInterval(_pcarTimer); _pcarTimer = null; } }
function pcarGo(i) {
    const track = $('#esc-pcar-track'); if (!track) return;
    const n = track.children.length; if (!n) return;
    _pcarIdx = ((i % n) + n) % n;
    track.style.transform = `translateX(-${_pcarIdx * 100}%)`;
    $$('#esc-pcar-dots .esc-pcar-dot').forEach((d, k) => d.classList.toggle('active', k === _pcarIdx));
}
function pcarStart() {
    pcarStop();
    const track = $('#esc-pcar-track');
    if (!track || track.children.length <= 1 || _reduceMotion()) return;
    _pcarTimer = setInterval(() => { if (!_pcarPaused) pcarGo(_pcarIdx + 1); }, 4500);
}
function renderPagesCarousel() {
    const wrap = $('#esc-pcar'); if (!wrap) return;
    pcarStop();
    const pages = (feat('pages') && Array.isArray(State.pages)) ? State.pages : [];
    if (!pages.length) { wrap.hidden = true; return; }
    wrap.hidden = false;

    const track = $('#esc-pcar-track');
    track.innerHTML = pages.map(p => `
        <div class="esc-pcar-slide">
            <div class="esc-pcar-card">
                <span class="esc-pcar-ic"><i class="${esc(p.icon || 'fa-solid fa-file-lines')}"></i></span>
                <div class="esc-pcar-body">
                    <strong class="esc-pcar-title">${esc(p.title || '')}</strong>
                    <p class="esc-pcar-text">${esc(plainExcerpt(p.body))}</p>
                </div>
                <button class="btn btn-ghost btn-sm esc-pcar-more" data-pcar-open="${esc(p.id)}">
                    <span data-i18n="btn_see_more">${esc(t('btn_see_more'))}</span> <i class="fa-solid fa-arrow-right"></i>
                </button>
            </div>
        </div>`).join('');

    const dots = $('#esc-pcar-dots');
    if (dots) {
        dots.innerHTML = pages.map((_, i) => `<button class="esc-pcar-dot${i === 0 ? ' active' : ''}" data-pcar-dot="${i}"></button>`).join('');
        $$('#esc-pcar-dots .esc-pcar-dot').forEach(d => on(d, 'click', () => pcarGo(Number(d.dataset.pcarDot))));
    }
    $$('#esc-pcar [data-pcar-open]').forEach(b => on(b, 'click', () => {
        sfx('nav');
        State.activePage = b.dataset.pcarOpen;
        showView('pages');
    }));

    _pcarIdx = 0; pcarGo(0); pcarStart();
}

// ════════════════════════════════════════════════════════════
// PROJECT NEWS — carousel with ◀ ▶, admin create/edit/delete.
// ════════════════════════════════════════════════════════════
function renderNews() {
    const wrap = $('#esc-news');
    if (wrap) wrap.hidden = !feat('projectNews');
    if (!feat('projectNews')) return;

    const list = State.announcements || [];
    const count = list.length;
    if (State.newsIdx >= count) State.newsIdx = Math.max(0, count - 1);

    $('#esc-news-count').textContent = count ? `${State.newsIdx + 1}/${count}` : '0/0';
    const addBtn = $('#esc-news-add');
    if (addBtn) addBtn.hidden = !State.adminMode;

    const stage = $('#esc-news-stage');
    if (!stage) return;
    if (!count) {
        stage.innerHTML = `<div class="esc-empty">${esc(t('news_empty'))}</div>`;
        return;
    }
    const a = list[State.newsIdx];
    const card = document.createElement('div');
    card.className = 'esc-news-card';

    const adminCtl = State.adminMode
        ? `<div class="esc-news-admin-ctl admin-only">
              <button class="esc-mini-btn" data-news-edit="${esc(a.id)}" title="Edit"><i class="fa-solid fa-pen"></i></button>
              <button class="esc-mini-btn danger" data-news-del="${esc(a.id)}" title="Delete"><i class="fa-solid fa-trash"></i></button>
           </div>` : '';

    const img = a.image ? `<img class="esc-news-img" src="${esc(a.image)}" alt="">` : '';
    const gps = a.waypoint ? `<button class="btn btn-ghost btn-sm esc-news-gps" data-news-gps="${esc(a.id)}"><i class="fa-solid fa-location-dot"></i> ${esc(t('btn_set_gps'))}</button>` : '';

    card.innerHTML = `
        <div class="esc-news-top">
            <div class="esc-news-headline">
                <span class="esc-news-date"><i class="fa-solid fa-calendar-day"></i> ${esc(a.date || '')}</span>
                <span class="esc-news-title">${esc(a.title || '')}</span>
            </div>
            ${adminCtl}
        </div>
        ${img}
        <div class="esc-rich esc-news-body">${sanitizeRich(a.body)}</div>
        ${gps}`;
    stage.innerHTML = '';
    stage.appendChild(card);
}

// ════════════════════════════════════════════════════════════
// RICH-TEXT EDITOR — a reusable contenteditable + toolbar factory.
// document.execCommand is deprecated but remains the most reliable
// path inside CEF (Chromium) for inline B/I/U + lists + links/images.
// ════════════════════════════════════════════════════════════
function makeEditor(html, onInput) {
    const wrap = document.createElement('div');
    wrap.className = 'esc-editor';

    const tools = [
        { cmd: 'bold',          icon: 'fa-bold',          title: t('editor_bold') },
        { cmd: 'italic',        icon: 'fa-italic',        title: t('editor_italic') },
        { cmd: 'underline',     icon: 'fa-underline',     title: t('editor_underline') },
        { sep: true },
        { cmd: 'insertUnorderedList', icon: 'fa-list-ul', title: t('editor_list') },
        { cmd: 'insertOrderedList',   icon: 'fa-list-ol', title: t('editor_numlist') },
        { sep: true },
        { cmd: 'createLink', icon: 'fa-link',  title: t('editor_link'),  prompt: t('editor_link_prompt') },
        { cmd: 'insertImage', icon: 'fa-image', title: t('editor_image'), prompt: t('editor_image_prompt') },
    ];

    const bar = document.createElement('div');
    bar.className = 'esc-toolbar';
    tools.forEach(tl => {
        if (tl.sep) { const s = document.createElement('span'); s.className = 'esc-tool-sep'; bar.appendChild(s); return; }
        const b = document.createElement('button');
        b.className = 'esc-tool';
        b.title = tl.title;
        b.innerHTML = `<i class="fa-solid ${tl.icon}"></i>`;
        // mousedown (not click) so the editor keeps its selection.
        on(b, 'mousedown', (e) => {
            e.preventDefault();
            ce.focus();
            if (tl.prompt) {
                Prompt(tl.title, tl.title, '').then((url) => {
                    if (!url || !/^https?:\/\//i.test(url)) return;
                    document.execCommand(tl.cmd, false, url);
                    onInput && onInput(ce.innerHTML);
                });
            } else {
                document.execCommand(tl.cmd, false, null);
                syncToolStates();
                onInput && onInput(ce.innerHTML);
            }
        });
        tl._btn = b;
        bar.appendChild(b);
    });

    const ce = document.createElement('div');
    ce.className = 'esc-ce';
    ce.contentEditable = 'true';
    ce.spellcheck = false;
    ce.dataset.ph = t('editor_body_ph');
    ce.innerHTML = sanitizeRich(html);
    on(ce, 'input', () => onInput && onInput(ce.innerHTML));
    on(ce, 'keyup', syncToolStates);
    on(ce, 'mouseup', syncToolStates);

    function syncToolStates() {
        tools.forEach(tl => {
            if (tl.sep || tl.prompt || !tl._btn) return;
            let active = false;
            try { active = document.queryCommandState(tl.cmd); } catch (_) {}
            tl._btn.classList.toggle('active', active);
        });
    }

    wrap.appendChild(bar);
    wrap.appendChild(ce);
    wrap._ce = ce;
    return wrap;
}

// ════════════════════════════════════════════════════════════
// DRAG-REORDER — HTML5 drag for points + subpoints. The handle
// sets draggable on its row; dragover marks the target; drop
// splices the data array and re-renders.
// ════════════════════════════════════════════════════════════
function wireDrag(container, rowSelector, arr, onDone) {
    let dragId = null;
    $$(rowSelector, container).forEach(row => {
        const grip = row.querySelector('[data-grip]');
        if (!grip) return;
        on(grip, 'mousedown', () => { row.draggable = true; });
        on(row, 'dragstart', (e) => {
            dragId = row.dataset.id;
            row.classList.add('dragging');
            e.dataTransfer.effectAllowed = 'move';
            try { e.dataTransfer.setData('text/plain', dragId); } catch (_) {}
        });
        on(row, 'dragend', () => { row.classList.remove('dragging'); row.draggable = false; dragId = null;
            $$(rowSelector, container).forEach(r => r.classList.remove('drag-over')); });
        on(row, 'dragover', (e) => { e.preventDefault(); row.classList.add('drag-over'); });
        on(row, 'dragleave', () => row.classList.remove('drag-over'));
        on(row, 'drop', (e) => {
            e.preventDefault();
            row.classList.remove('drag-over');
            const targetId = row.dataset.id;
            if (!dragId || dragId === targetId) return;
            const from = arr.findIndex(x => x.id === dragId);
            const to   = arr.findIndex(x => x.id === targetId);
            if (from < 0 || to < 0) return;
            const [moved] = arr.splice(from, 1);
            arr.splice(to, 0, moved);
            onDone();
        });
    });
}

// ════════════════════════════════════════════════════════════
// RULES PANEL
// ════════════════════════════════════════════════════════════
function renderRules() {
    const body = $('#esc-rules-body');
    if (!body) return;

    // Admin action buttons (add / preview-toggle / save).
    const showAdmin = State.adminMode;
    $('#esc-rules-add').hidden  = !showAdmin;
    $('#esc-rules-mode').hidden = !showAdmin;
    $('#esc-rules-save').hidden = !showAdmin;
    const modeBtn = $('#esc-rules-mode');
    if (modeBtn) modeBtn.innerHTML = State.rulesPreview
        ? `<i class="fa-solid fa-pen"></i> ${esc(t('btn_edit'))}`
        : `<i class="fa-solid fa-eye"></i> ${esc(t('btn_preview'))}`;

    const editing = showAdmin && !State.rulesPreview;

    if (!State.rules.length) {
        body.innerHTML = `<div class="esc-empty">${esc(t('rules_empty'))}</div>`;
        return;
    }

    body.innerHTML = '';
    State.rules.forEach((rule, i) => {
        const el = document.createElement('div');
        el.className = 'esc-rule open';
        el.dataset.id = rule.id;

        const grip = editing ? `<i class="fa-solid fa-grip-vertical esc-rule-grip" data-grip></i>` : '';
        const titleNode = editing
            ? `<input class="esc-edit-title" value="${esc(rule.title)}" data-rule-title="${esc(rule.id)}">`
            : `<span class="esc-rule-title">${esc(rule.title)}</span>`;
        const adminBtns = editing ? `
            <div class="esc-row-actions admin-only" style="display:flex">
                <button class="esc-mini-btn add" data-sub-add="${esc(rule.id)}" title="Add sub-rule"><i class="fa-solid fa-plus"></i></button>
                <button class="esc-mini-btn danger" data-rule-del="${esc(rule.id)}" title="Delete"><i class="fa-solid fa-trash"></i></button>
            </div>` : '';

        el.innerHTML = `
            <div class="esc-rule-head">
                ${grip}
                <span class="esc-rule-num">${i + 1}</span>
                ${titleNode}
                ${adminBtns}
                <i class="fa-solid fa-chevron-right esc-rule-chev"></i>
            </div>
            <div class="esc-rule-content"></div>`;

        const content = el.querySelector('.esc-rule-content');

        // Body: rich render or editor.
        if (editing) {
            const ed = makeEditor(rule.body, (h) => { rule.body = h; });
            content.appendChild(ed);
        } else {
            const div = document.createElement('div');
            div.className = 'esc-rich';
            div.innerHTML = sanitizeRich(rule.body);
            content.appendChild(div);
        }

        // Subpoints.
        (rule.subpoints || []).forEach((sp) => {
            const sub = document.createElement('div');
            sub.className = 'esc-sub';
            sub.dataset.id = sp.id;
            const sgrip = editing ? `<i class="fa-solid fa-grip-vertical esc-sub-grip" data-grip></i>` : '';
            const sTitle = editing
                ? `<input class="esc-edit-title sm" value="${esc(sp.title)}" data-sub-title="${esc(sp.id)}">`
                : `<span class="esc-sub-title">${esc(sp.title)}</span>`;
            const sDel = editing
                ? `<div class="esc-row-actions admin-only" style="display:flex"><button class="esc-mini-btn danger" data-subpoint-del="${esc(rule.id)}|${esc(sp.id)}" title="Delete"><i class="fa-solid fa-trash"></i></button></div>`
                : '';
            sub.innerHTML = `
                <div class="esc-sub-head">
                    ${sgrip}<span class="esc-sub-dot"></span>${sTitle}${sDel}
                </div>`;
            if (editing) {
                const sed = makeEditor(sp.body, (h) => { sp.body = h; });
                sub.appendChild(sed);
            } else {
                const sdiv = document.createElement('div');
                sdiv.className = 'esc-rich';
                sdiv.innerHTML = sanitizeRich(sp.body);
                sub.appendChild(sdiv);
            }
            content.appendChild(sub);
        });

        // Collapse toggle (header click, but not on inputs/buttons).
        on(el.querySelector('.esc-rule-head'), 'click', (e) => {
            if (e.target.closest('input,button,[data-grip]')) return;
            el.classList.toggle('open');
        });

        body.appendChild(el);

        // Subpoint drag (scoped to this rule).
        if (editing) wireDrag(content, '.esc-sub', rule.subpoints || [], renderRules);
    });

    // Live title binding (admin).
    if (editing) {
        $$('[data-rule-title]', body).forEach(inp =>
            on(inp, 'input', () => { const r = State.rules.find(x => x.id === inp.dataset.ruleTitle); if (r) r.title = inp.value; }));
        $$('[data-sub-title]', body).forEach(inp =>
            on(inp, 'input', () => {
                for (const r of State.rules) { const s = (r.subpoints||[]).find(x => x.id === inp.dataset.subTitle); if (s) { s.title = inp.value; return; } }
            }));
        // Point drag.
        wireDrag(body, '.esc-rule', State.rules, renderRules);
    }
}

// RULES delegated admin actions (add point / sub / delete).
on($('#esc-rules-add'), 'click', () => {
    State.rules.push({ id: uid('r'), title: 'New rule', body: '<p></p>', subpoints: [] });
    renderRules();
});
// Flash a SAVE button to a "Saved" confirmation (✓) for ~1.5s, then revert.
// ok === false instead flashes a brief red "fail" state. This is the primary
// save feedback now that toast notifications can be disabled in the config.
function flashSaved(btn, ok) {
    if (!btn) return;
    if (ok === false) {
        btn.classList.add('save-fail');
        clearTimeout(btn._failT);
        btn._failT = setTimeout(() => btn.classList.remove('save-fail'), 900);
        return;
    }
    if (!btn.classList.contains('saved')) btn._origHTML = btn.innerHTML;
    clearTimeout(btn._savedT);
    btn.classList.add('saved');
    btn.innerHTML = `<i class="fa-solid fa-check"></i> ${esc(t('btn_saved'))}`;
    btn._savedT = setTimeout(() => {
        btn.classList.remove('saved');
        if (btn._origHTML != null) btn.innerHTML = btn._origHTML;
    }, 1500);
}

on($('#esc-rules-mode'), 'click', () => { State.rulesPreview = !State.rulesPreview; renderRules(); });
on($('#esc-rules-save'), 'click', () => {
    post('save_rules', { rules: State.rules }).then(r => {
        const ok = !(r && r.ok === false);
        flashSaved($('#esc-rules-save'), ok);
        if (!ok) Notify({ message: t('notify_no_perm'), type: 'error' });
        else Notify({ message: t('notify_saved'), type: 'success' });
    });
});
on($('#esc-rules-body'), 'click', (e) => {
    const subAdd = e.target.closest('[data-sub-add]');
    if (subAdd) {
        const r = State.rules.find(x => x.id === subAdd.dataset.subAdd);
        if (r) { (r.subpoints = r.subpoints || []).push({ id: uid('rs'), title: 'New sub-rule', body: '<p></p>' }); renderRules(); }
        return;
    }
    const ruleDel = e.target.closest('[data-rule-del]');
    if (ruleDel) {
        Confirm(t('btn_delete'), `Delete this rule?`, t('btn_delete')).then(ok => {
            if (!ok) return;
            State.rules = State.rules.filter(x => x.id !== ruleDel.dataset.ruleDel);
            renderRules();
        });
        return;
    }
    const subDel = e.target.closest('[data-subpoint-del]');
    if (subDel) {
        const [rid, sid] = subDel.dataset.subpointDel.split('|');
        const r = State.rules.find(x => x.id === rid);
        if (r) r.subpoints = (r.subpoints || []).filter(x => x.id !== sid);
        renderRules();
        return;
    }
    // External link inside rendered rich text.
    handleRichLink(e);
});

// ════════════════════════════════════════════════════════════
// PAGES PANEL — list + detail.
// ════════════════════════════════════════════════════════════
function renderPages() {
    const showAdmin = State.adminMode;
    $('#esc-pages-add').hidden  = !showAdmin;
    $('#esc-pages-mode').hidden = !showAdmin;
    $('#esc-pages-save').hidden = !showAdmin;
    const modeBtn = $('#esc-pages-mode');
    if (modeBtn) modeBtn.innerHTML = State.pagesPreview
        ? `<i class="fa-solid fa-pen"></i> ${esc(t('btn_edit'))}`
        : `<i class="fa-solid fa-eye"></i> ${esc(t('btn_preview'))}`;

    const list = $('#esc-pages-list');
    const detail = $('#esc-pages-detail');
    if (!list || !detail) return;

    if (!State.pages.length) {
        list.innerHTML = '';
        detail.innerHTML = `<div class="esc-empty">${esc(t('pages_empty'))}</div>`;
        return;
    }
    // Resolve the active page (fallback to first).
    if (!State.activePage || !State.pages.some(p => p.id === State.activePage)) {
        State.activePage = State.pages[0].id;
    }

    list.innerHTML = '';
    State.pages.forEach(p => {
        const b = document.createElement('button');
        b.className = 'esc-page-item' + (p.id === State.activePage ? ' active' : '');
        b.dataset.pageId = p.id;
        const del = showAdmin ? `<span class="esc-row-actions admin-only" style="display:flex"><button class="esc-mini-btn danger" data-page-del="${esc(p.id)}"><i class="fa-solid fa-trash"></i></button></span>` : '';
        b.innerHTML = `<i class="${esc(p.icon || 'fa-solid fa-file-lines')}"></i><span>${esc(p.title)}</span>${del}`;
        on(b, 'click', (e) => {
            if (e.target.closest('[data-page-del]')) return;
            State.activePage = p.id; renderPages();
        });
        list.appendChild(b);
    });

    renderPageDetail(detail, State.pages.find(p => p.id === State.activePage), showAdmin && !State.pagesPreview);
}

function renderPageDetail(detail, page, editing) {
    if (!page) { detail.innerHTML = `<div class="esc-empty">${esc(t('pages_empty'))}</div>`; return; }
    detail.innerHTML = '';

    const head = document.createElement('div');
    head.className = 'esc-page-head';
    const titleNode = editing
        ? `<input class="esc-edit-title" id="esc-page-title-input" value="${esc(page.title)}">`
        : `<span class="esc-page-h">${esc(page.title)}</span>`;
    const setGps = editing
        ? `<button class="btn btn-ghost btn-sm" id="esc-page-setwp"><i class="fa-solid fa-location-crosshairs"></i> Set waypoint</button>`
        : (page.waypoint ? `<button class="btn btn-ghost btn-sm" id="esc-page-gps"><i class="fa-solid fa-location-dot"></i> ${esc(t('btn_set_gps'))}</button>` : '');
    head.innerHTML = `
        <span class="esc-page-icon ${editing ? 'editable' : ''}" id="esc-page-icon"><i class="${esc(page.icon || 'fa-solid fa-file-lines')}"></i></span>
        ${titleNode}
        ${setGps}`;
    detail.appendChild(head);

    if (editing) {
        const ed = makeEditor(page.body, (h) => { page.body = h; });
        detail.appendChild(ed);
        on($('#esc-page-title-input'), 'input', (e) => { page.title = e.target.value; const li = $(`.esc-page-item[data-page-id="${CSS.escape(page.id)}"] span`); if (li) li.textContent = e.target.value; });
        on($('#esc-page-icon'), 'click', () => {
            Prompt('Page icon', 'Font Awesome class (e.g. fa-solid fa-book)', page.icon || '').then(v => {
                if (v == null || !v.trim()) return;
                page.icon = v.trim();
                renderPages();
            });
        });
        on($('#esc-page-setwp'), 'click', () => {
            Prompt('Set waypoint', 'Coordinates as X,Y (leave blank to clear)', page.waypoint ? `${page.waypoint.x},${page.waypoint.y}` : '').then(v => {
                if (v == null) return;
                if (!v.trim()) { page.waypoint = null; renderPages(); return; }
                const m = v.split(',').map(s => parseFloat(s.trim()));
                if (m.length >= 2 && !isNaN(m[0]) && !isNaN(m[1])) { page.waypoint = { x: m[0], y: m[1] }; }
                renderPages();
            });
        });
    } else {
        const div = document.createElement('div');
        div.className = 'esc-rich';
        div.innerHTML = sanitizeRich(page.body);
        detail.appendChild(div);
        on($('#esc-page-gps'), 'click', () => {
            if (page.waypoint) post('set_waypoint', { x: page.waypoint.x, y: page.waypoint.y, label: page.title });
        });
    }
    // NOTE: external-link routing for this detail pane is bound ONCE on
    // the static #esc-pages-detail container at module init (see below),
    // so we deliberately do NOT re-bind it per render (would stack
    // listeners and fire open_url multiple times per click).
}

on($('#esc-pages-add'), 'click', () => {
    Prompt(t('page_new'), t('editor_title_ph'), '').then(title => {
        if (title == null || !title.trim()) return;
        const p = { id: uid('p'), title: title.trim(), icon: 'fa-solid fa-file-lines', body: '<p></p>', waypoint: null };
        State.pages.push(p);
        State.activePage = p.id;
        renderPages();
    });
});
on($('#esc-pages-mode'), 'click', () => { State.pagesPreview = !State.pagesPreview; renderPages(); });
on($('#esc-pages-save'), 'click', () => {
    post('save_pages', { pages: State.pages }).then(r => {
        const ok = !(r && r.ok === false);
        flashSaved($('#esc-pages-save'), ok);
        if (!ok) Notify({ message: t('notify_no_perm'), type: 'error' });
        else Notify({ message: t('notify_saved'), type: 'success' });
    });
});
on($('#esc-pages-list'), 'click', (e) => {
    const del = e.target.closest('[data-page-del]');
    if (!del) return;
    Confirm(t('btn_delete'), 'Delete this page?', t('btn_delete')).then(ok => {
        if (!ok) return;
        State.pages = State.pages.filter(p => p.id !== del.dataset.pageDel);
        if (State.activePage === del.dataset.pageDel) State.activePage = State.pages[0] ? State.pages[0].id : null;
        renderPages();
    });
});
// External-link routing for the page detail pane, bound ONCE on the
// static container (the inner HTML is replaced each render, but the
// container itself persists, so a single delegated listener is enough).
on($('#esc-pages-detail'), 'click', handleRichLink);

// ════════════════════════════════════════════════════════════
// KEYBINDS PANEL — grouped by category; admin add/edit/delete +
// TWO ways to assign a key, both feeding ONE assignment path:
//   1) the physical "press a key" capture (keydown while selecting), and
//   2) clicking a key on the 3D keyboard widget below the list.
// A keybind row enters "selecting" state (admin only); while a row is
// selecting, both inputs route through assignKeyToSelected(). The board
// also doubles as a live MAP of bound keys for everyone (read-only).
// ════════════════════════════════════════════════════════════

// _selectingId — the keybind id currently awaiting a key (admin assign
// flow). Drives BOTH the keyboard picker and the physical-press capture.
// null when nothing is being assigned. Replaces the old chip-element
// `_capturing` handle with a state-driven model so the keyboard and the
// row chip stay in sync from a single source of truth.
let _selectingId = null;

// ── 3D KEYBOARD LAYOUT ──────────────────────────────────────
// Each entry: [keyString, faceLabel?, sizeClass?]. keyString is the
// SAME uppercase token stored in the model ("TAB","F2","G","1","SPACE",
// "UP"…); faceLabel is what's printed on the keycap when it differs from
// the stored token (e.g. arrows). sizeClass scales the keycap width.
const KBD_ROWS = [
    // Function row
    [['ESC'], ['F1'], ['F2'], ['F3'], ['F4'], ['F5'], ['F6'],
     ['F7'], ['F8'], ['F9'], ['F10'], ['F11'], ['F12']],
    // Number row
    [['`'], ['1'], ['2'], ['3'], ['4'], ['5'], ['6'], ['7'], ['8'], ['9'],
     ['0'], ['-'], ['='], ['BACKSPACE', '⌫', 'k-2x']],
    // QWERTY top
    [['TAB', 'TAB', 'k-15x'], ['Q'], ['W'], ['E'], ['R'], ['T'], ['Y'], ['U'],
     ['I'], ['O'], ['P'], ['[' ], [']'], ['\\', '\\', 'k-15x']],
    // Home row
    [['CAPS', 'CAPS', 'k-175x'], ['A'], ['S'], ['D'], ['F'], ['G'], ['H'],
     ['J'], ['K'], ['L'], [';'], ["'"], ['ENTER', '⏎', 'k-225x']],
    // Bottom row
    [['SHIFT', 'SHIFT', 'k-225x'], ['Z'], ['X'], ['C'], ['V'], ['B'], ['N'],
     ['M'], [','], ['.'], ['/'], ['SHIFT', 'SHIFT', 'k-275x', 'dup-shift']],
    // Modifier row
    [['CTRL', 'CTRL', 'k-15x'], ['ALT', 'ALT', 'k-15x'],
     ['SPACE', '', 'k-6x'],
     ['ALT', 'ALT', 'k-15x', 'dup-alt'], ['CTRL', 'CTRL', 'k-15x', 'dup-ctrl']],
];
// Arrow cluster — rendered as a separate block to the right.
const KBD_ARROWS = { up: ['UP', '▲'], left: ['LEFT', '◀'], down: ['DOWN', '▼'], right: ['RIGHT', '▶'] };

let _kbdBuilt = false;   // build the static keyboard DOM only once

// Build the keyboard keycaps ONCE into #esc-kbd-deck. Idempotent.
function buildKeyboard() {
    const deck = $('#esc-kbd-deck');
    if (!deck || _kbdBuilt) return;
    deck.innerHTML = '';

    // Main key matrix (function → modifier rows).
    const matrix = document.createElement('div');
    matrix.className = 'esc-kbd-matrix';
    KBD_ROWS.forEach(row => {
        const r = document.createElement('div');
        r.className = 'esc-kbd-row';
        row.forEach(([keyStr, face, sizeCls]) => {
            r.appendChild(makeKeycap(keyStr, face, sizeCls));
        });
        matrix.appendChild(r);
    });

    // Arrow cluster (inverted-T).
    const arrows = document.createElement('div');
    arrows.className = 'esc-kbd-arrows';
    arrows.appendChild(makeArrowRow([null, KBD_ARROWS.up, null]));
    arrows.appendChild(makeArrowRow([KBD_ARROWS.left, KBD_ARROWS.down, KBD_ARROWS.right]));

    deck.appendChild(matrix);
    deck.appendChild(arrows);
    _kbdBuilt = true;
}

function makeKeycap(keyStr, face, sizeCls) {
    const cap = document.createElement('button');
    cap.type = 'button';
    cap.className = 'esc-keycap' + (sizeCls ? ' ' + sizeCls : '');
    cap.dataset.key = keyStr;       // the stored/compared token (uppercase tokens already)
    cap.innerHTML = `<span class="esc-keycap-face">${esc(face != null ? face : keyStr)}</span>`;
    on(cap, 'click', () => onKeycapClick(keyStr, cap));
    return cap;
}
function makeArrowRow(cells) {
    const row = document.createElement('div');
    row.className = 'esc-kbd-arrow-row';
    cells.forEach(c => {
        if (!c) { const sp = document.createElement('span'); sp.className = 'esc-keycap-spacer'; row.appendChild(sp); return; }
        row.appendChild(makeKeycap(c[0], c[1], 'k-arrow'));
    });
    return row;
}

// Click on a keyboard key. In selecting mode → assign it (with dup
// guard); otherwise it's a read-only map (no-op besides the tooltip).
function onKeycapClick(keyStr, cap) {
    if (!State.adminMode || !_selectingId) return;     // read-only map
    if (cap.classList.contains('in-use')) {            // taken by ANOTHER bind
        Notify({ message: t('notify_dup_key'), type: 'warning' });
        return;
    }
    assignKeyToSelected(keyStr);
}

// Refresh keyboard highlight state: bound keys (subtle map), the
// currently-selected bind's key (active), other binds' keys (in-use),
// plus the deck's selecting class + status line. Safe to call anytime.
function syncKeyboardState() {
    const deck = $('#esc-kbd-deck');
    const wrap = $('#esc-kbd-wrap');
    if (!deck || !wrap) return;

    const selecting = !!(State.adminMode && _selectingId);
    wrap.classList.toggle('selecting', selecting);
    wrap.classList.toggle('readonly', !State.adminMode);

    const sel = selecting ? State.keybinds.find(k => k.id === _selectingId) : null;
    const selKey = sel ? (sel.key || '').toUpperCase() : '';

    // Map every keyStr → the label(s) of binds using it (for tooltips),
    // and remember which keys are bound at all.
    const used = {};                                   // KEY -> [labels]
    State.keybinds.forEach(k => {
        const kk = (k.key || '').toUpperCase();
        if (!kk) return;
        (used[kk] = used[kk] || []).push(k.label || '');
    });

    $$('.esc-keycap', deck).forEach(cap => {
        const key = (cap.dataset.key || '').toUpperCase();
        const labels = used[key];
        const isBound = !!labels;
        const isSelf  = selecting && key === selKey;
        // "in-use" only matters while selecting, and only if another bind
        // (not the one being edited) owns it.
        const otherUse = selecting && isBound && !isSelf;

        cap.classList.toggle('bound', isBound && !selecting);
        cap.classList.toggle('active', isSelf);
        cap.classList.toggle('in-use', otherUse);

        if (isBound) cap.title = labels.join(', ');
        else cap.removeAttribute('title');
    });

    // Status line.
    const txt = $('#esc-kbd-status-text');
    if (txt) {
        if (selecting && sel) txt.textContent = t('keyboard_select', sel.label || '');
        else if (State.adminMode) txt.textContent = t('keyboard_hint');
        else txt.textContent = t('keyboard_map_hint');
    }
}

function renderKeybinds() {
    const body = $('#esc-keys-body');
    if (!body) return;
    const showAdmin = State.adminMode;
    $('#esc-keys-add').hidden  = !showAdmin;
    $('#esc-keys-save').hidden = !showAdmin;

    // The keyboard renders for everyone (read-only map); only the assign
    // flow is gated by admin mode. Build once, then sync highlight state.
    buildKeyboard();

    // Cancel any stale selection if we left admin mode.
    if (!showAdmin) _selectingId = null;

    if (!State.keybinds.length) {
        body.innerHTML = `<div class="esc-empty">${esc(t('keybinds_empty'))}</div>`;
        syncKeyboardState();
        return;
    }

    // Group by category, preserving first-seen order.
    const groups = {};
    const order = [];
    State.keybinds.forEach(k => {
        const c = k.category || 'General';
        if (!groups[c]) { groups[c] = []; order.push(c); }
        groups[c].push(k);
    });

    body.innerHTML = '';
    order.forEach(cat => {
        const g = document.createElement('div');
        g.className = 'esc-keys-group';
        g.innerHTML = `<div class="esc-keys-cat">${esc(cat)}</div>`;
        groups[cat].forEach(k => {
            const row = document.createElement('div');
            row.className = 'esc-key-row';
            row.dataset.id = k.id;
            const selecting = showAdmin && _selectingId === k.id;
            if (selecting) row.classList.add('selecting');
            const chipText = selecting ? t('keybind_press') : (k.key || '—');
            if (showAdmin) {
                row.innerHTML = `
                    <input class="esc-key-edit-label" value="${esc(k.label)}" data-key-label="${esc(k.id)}">
                    <input class="esc-key-cat-input" value="${esc(k.category || '')}" data-key-cat="${esc(k.id)}" placeholder="Category">
                    <span class="esc-key-chip${selecting ? ' capturing' : ''}" data-key-chip="${esc(k.id)}" title="Assign">${esc(chipText)}</span>
                    <button class="esc-mini-btn danger" data-key-del="${esc(k.id)}"><i class="fa-solid fa-trash"></i></button>`;
            } else {
                row.innerHTML = `
                    <span class="esc-key-label">${esc(k.label)}</span>
                    <span class="esc-key-cat-tag">${esc(k.category || 'General')}</span>
                    <span class="esc-key-chip">${esc(k.key || '—')}</span>`;
            }
            g.appendChild(row);
        });
        body.appendChild(g);
    });

    if (showAdmin) {
        $$('[data-key-label]', body).forEach(inp =>
            on(inp, 'input', () => { const k = State.keybinds.find(x => x.id === inp.dataset.keyLabel); if (k) { k.label = inp.value; if (_selectingId === k.id) syncKeyboardState(); } }));
        $$('[data-key-cat]', body).forEach(inp =>
            on(inp, 'change', () => { const k = State.keybinds.find(x => x.id === inp.dataset.keyCat); if (k) k.category = inp.value || 'General'; renderKeybinds(); }));
        $$('[data-key-chip]', body).forEach(chip => on(chip, 'click', () => toggleSelect(chip.dataset.keyChip)));
        $$('[data-key-del]', body).forEach(btn => on(btn, 'click', () => {
            if (_selectingId === btn.dataset.keyDel) _selectingId = null;
            State.keybinds = State.keybinds.filter(x => x.id !== btn.dataset.keyDel);
            renderKeybinds();
        }));
    }

    syncKeyboardState();
}

// Enter/leave "selecting" state for a given bind id. Clicking the chip
// of the row already selecting cancels it (toggle).
function toggleSelect(id) {
    if (!State.adminMode) return;
    _selectingId = (_selectingId === id) ? null : id;
    renderKeybinds();
}

// THE single assignment path — used by BOTH the keyboard click and the
// physical-press capture. `key` is already an uppercase token.
function assignKeyToSelected(key) {
    const id = _selectingId;
    if (!id) return;
    const k = State.keybinds.find(x => x.id === id);
    if (!k) { _selectingId = null; renderKeybinds(); return; }
    // Client-side duplicate protection (server re-checks on save).
    const dup = State.keybinds.some(o => o.id !== id && (o.key || '').toUpperCase() === key);
    if (dup) {
        Notify({ message: t('keybind_dup'), type: 'warning' });
        return;   // stay in selecting state so the admin can pick another
    }
    k.key = key;
    _selectingId = null;
    Notify({ message: t('keyboard_assigned', k.label || '', key), type: 'success' });
    renderKeybinds();
}

// Normalise a keydown event into a stored key token (uppercase letters,
// F-keys, named keys, arrows). Consumed while a row is selecting so the
// physical-press path stays as an alternative to the keyboard widget.
function captureKey(e) {
    if (!_selectingId) return false;
    e.preventDefault(); e.stopPropagation();
    let key = e.key;
    if (key === 'Escape') {            // cancel selecting
        _selectingId = null;
        renderKeybinds();
        return true;
    }
    // Normalise to the SAME tokens the keyboard + model use.
    if (key === ' ') key = 'SPACE';
    else if (key === 'ArrowUp')    key = 'UP';
    else if (key === 'ArrowDown')  key = 'DOWN';
    else if (key === 'ArrowLeft')  key = 'LEFT';
    else if (key === 'ArrowRight') key = 'RIGHT';
    else if (key === 'Control') key = 'CTRL';
    else if (key === 'Alt')     key = 'ALT';
    else if (key === 'Shift')   key = 'SHIFT';
    else if (key === 'Tab')     key = 'TAB';
    else if (key === 'Enter')   key = 'ENTER';
    else if (key === 'Backspace') key = 'BACKSPACE';
    else if (key === 'CapsLock')  key = 'CAPS';
    else key = key.toUpperCase();
    assignKeyToSelected(key);
    return true;
}

on($('#esc-keys-add'), 'click', () => {
    State.keybinds.push({ id: uid('k'), label: 'New action', key: '', category: 'General' });
    renderKeybinds();
});
on($('#esc-keys-save'), 'click', () => {
    // Final client-side duplicate guard before sending.
    const seen = {};
    for (const k of State.keybinds) {
        const kk = (k.key || '').toUpperCase();
        if (!kk) continue;
        if (seen[kk]) { flashSaved($('#esc-keys-save'), false); Notify({ message: t('notify_dup_key'), type: 'error' }); return; }
        seen[kk] = true;
    }
    post('save_keybinds', { keybinds: State.keybinds }).then(r => {
        const ok = !(r && r.ok === false);
        flashSaved($('#esc-keys-save'), ok);
        if (!ok) {
            Notify({ message: r.error === 'dup_key' ? t('notify_dup_key') : t('notify_no_perm'), type: 'error' });
        } else Notify({ message: t('notify_saved'), type: 'success' });
    });
});

// ════════════════════════════════════════════════════════════
// UI SETTINGS PANEL — theme/accent/lang/mapAnim (localStorage).
// ════════════════════════════════════════════════════════════
const ACCENT_PRESETS = [
    '#1F5EFF', '#0048F0', '#34C77B', '#FFC53D', '#F0556D',
    '#9B5CFF', '#FF7A1A', '#13C2C2', '#EC4899', '#64748B',
];
function renderUISettings() {
    // Feature-gate cards/controls.
    $$('[data-feat]').forEach(el => {
        const f = el.dataset.feat;
        // Only gate elements that live inside the UI panel here; the
        // shared ones (sidebar/home) are gated by their own renderers.
        if (el.closest('[data-view="ui"]')) el.hidden = !feat(f);
    });

    // Accent presets (built once).
    const pres = $('#esc-accent-presets');
    if (pres && !pres.childElementCount) {
        ACCENT_PRESETS.forEach(hex => {
            const s = document.createElement('button');
            s.className = 'preset-swatch';
            s.dataset.hex = hex;
            s.style.setProperty('--_c', hex);
            on(s, 'click', () => { Settings.set('accent', hex); applyAccent(hex); });
            pres.appendChild(s);
        });
    }
    applyAccent(Settings.get('accent'));
    applyThemeMode(Settings.get('theme'));

    // Language selector — built from bootstrap.locales codes (or just
    // the active one). Switches the active table client-side.
    const sel = $('#esc-lang-select');
    if (sel) {
        const codes = Object.keys(Runtime.locales || {});
        const cur = Settings.get('lang');
        if (!sel.childElementCount || sel.dataset.built !== String(codes.length)) {
            sel.innerHTML = '';
            (codes.length ? codes : [cur]).forEach(c => {
                const o = document.createElement('option');
                o.value = c; o.textContent = c.toUpperCase();
                sel.appendChild(o);
            });
            sel.dataset.built = String(codes.length);
        }
        sel.value = cur;
    }

    // Map-animation switch.
    const mapToggle = $('#esc-mapanim-toggle');
    if (mapToggle) mapToggle.checked = !!Settings.get('mapAnim');
}

// Theme top-bar toggle.
on($('#esc-theme-toggle'), 'click', () => {
    if (!feat('themeToggle')) return;
    const next = (Settings.get('theme') === 'light') ? 'dark' : 'light';
    if (next === 'light' && !feat('lightMode')) return;   // light disabled
    Settings.set('theme', next);
    applyThemeMode(next);
});
// Theme segmented control (UI panel).
$$('#esc-theme-seg .esc-seg-btn').forEach(b => on(b, 'click', () => {
    const val = b.dataset.themeVal;
    if (val === 'light' && !feat('lightMode')) return;
    Settings.set('theme', val);
    applyThemeMode(val);
}));
// Accent custom picker.
on($('#esc-accent-input'), 'input', (e) => { Settings.set('accent', e.target.value); applyAccent(e.target.value); });
// Language switch.
on($('#esc-lang-select'), 'change', (e) => {
    const code = e.target.value;
    Settings.set('lang', code);
    const tbl = (Runtime.locales && Runtime.locales[code]) || Runtime.locale;
    applyLocale(tbl);
    // Re-render everything that draws translated strings.
    buildNav(); renderSidebar(); renderHome();
    if (State.view !== 'home') showView(State.view);
});
// Map-animation toggle → set_setting.
on($('#esc-mapanim-toggle'), 'change', (e) => {
    Settings.set('mapAnim', e.target.checked);
    post('set_setting', { key: 'mapAnim', value: e.target.checked });
});
// Reset to defaults.
on($('#esc-ui-reset'), 'click', () => {
    const d = Settings.reset();
    applyThemeMode(d.theme);
    applyAccent(d.accent);
    const tbl = (Runtime.locales && Runtime.locales[d.lang]) || Runtime.locale;
    applyLocale(tbl);
    post('set_setting', { key: 'mapAnim', value: d.mapAnim });
    renderUISettings();
    buildNav(); renderSidebar(); renderHome();
    Notify({ message: t('ui_reset_done'), type: 'success' });
});

// ════════════════════════════════════════════════════════════
// PROJECT NEWS controls (carousel + admin create/edit/delete).
// ════════════════════════════════════════════════════════════
on($('#esc-news-prev'), 'click', () => {
    if (!State.announcements.length) return;
    State.newsIdx = (State.newsIdx - 1 + State.announcements.length) % State.announcements.length;
    renderNews();
});
on($('#esc-news-next'), 'click', () => {
    if (!State.announcements.length) return;
    State.newsIdx = (State.newsIdx + 1) % State.announcements.length;
    renderNews();
});
on($('#esc-news-add'), 'click', () => editAnnouncement(null));
on($('#esc-news-stage'), 'click', (e) => {
    const ed = e.target.closest('[data-news-edit]');
    if (ed) { editAnnouncement(ed.dataset.newsEdit); return; }
    const del = e.target.closest('[data-news-del]');
    if (del) {
        Confirm(t('btn_delete'), 'Delete this announcement?', t('btn_delete')).then(ok => {
            if (!ok) return;
            State.announcements = State.announcements.filter(a => a.id !== del.dataset.newsDel);
            saveAnnouncements();
            renderNews();
        });
        return;
    }
    const gps = e.target.closest('[data-news-gps]');
    if (gps) {
        const a = State.announcements.find(x => x.id === gps.dataset.newsGps);
        if (a && a.waypoint) post('set_waypoint', { x: a.waypoint.x, y: a.waypoint.y, label: a.title });
        return;
    }
    handleRichLink(e);
});

// Announcement editor — uses a sequence of prompts plus an inline
// rich body editor rendered into the news stage. Kept lightweight:
// title/date/image/waypoint via prompts, body via a contenteditable.
function editAnnouncement(id) {
    let a = id ? State.announcements.find(x => x.id === id) : null;
    const isNew = !a;
    if (isNew) a = { id: uid('a'), title: 'NEW UPDATE', date: new Date().toISOString().slice(0, 10), body: '<p></p>', image: null, waypoint: null };

    const stage = $('#esc-news-stage');
    stage.innerHTML = '';
    const card = document.createElement('div');
    card.className = 'esc-news-card';
    card.innerHTML = `
        <div class="form-row"><label>${esc(t('editor_title_ph'))}</label><input class="apex-input" id="esc-ann-title" value="${esc(a.title)}"></div>
        <div class="form-row"><label>Date (YYYY-MM-DD)</label><input class="apex-input" id="esc-ann-date" value="${esc(a.date)}"></div>
        <div class="form-row"><label>Image URL (optional)</label><input class="apex-input" id="esc-ann-img" value="${esc(a.image || '')}" placeholder="https://…"></div>
        <div class="form-row"><label>Waypoint X,Y (optional)</label><input class="apex-input" id="esc-ann-wp" value="${a.waypoint ? `${a.waypoint.x},${a.waypoint.y}` : ''}" placeholder="e.g. 215.3,-810.1"></div>
        <div class="form-row"><label>Body</label></div>`;
    const ed = makeEditor(a.body, (h) => { a.body = h; });
    card.appendChild(ed);
    const actions = document.createElement('div');
    actions.className = 'alert-actions';
    actions.style.borderTop = '1px solid var(--line-1)';
    actions.style.background = 'transparent';
    actions.style.padding = 'var(--s-3) 0 0';
    actions.innerHTML = `
        <button class="btn btn-ghost btn-sm" id="esc-ann-cancel">${esc(t('btn_cancel'))}</button>
        <button class="btn btn-primary btn-sm" id="esc-ann-save"><i class="fa-solid fa-floppy-disk"></i> ${esc(t('btn_save'))}</button>`;
    card.appendChild(actions);
    stage.appendChild(card);

    on($('#esc-ann-cancel'), 'click', () => renderNews());
    on($('#esc-ann-save'), 'click', () => {
        a.title = $('#esc-ann-title').value || 'UPDATE';
        a.date  = $('#esc-ann-date').value || a.date;
        a.image = ($('#esc-ann-img').value || '').trim() || null;
        const wp = ($('#esc-ann-wp').value || '').trim();
        if (wp) { const m = wp.split(',').map(s => parseFloat(s.trim())); a.waypoint = (m.length >= 2 && !isNaN(m[0]) && !isNaN(m[1])) ? { x: m[0], y: m[1] } : null; }
        else a.waypoint = null;
        if (isNew) { State.announcements.push(a); State.newsIdx = State.announcements.length - 1; }
        saveAnnouncements();
        renderNews();
    });
}
function saveAnnouncements() {
    post('save_announcements', { announcements: State.announcements }).then(r => {
        if (r && r.ok === false) Notify({ message: t('notify_no_perm'), type: 'error' });
        else Notify({ message: t('notify_saved'), type: 'success' });
    });
}

// Delegated handler for external links inside rendered rich text:
// route through Lua's open_url instead of navigating the CEF page.
function handleRichLink(e) {
    const a = e.target.closest('a[data-extern]');
    if (!a) return;
    e.preventDefault();
    const url = a.getAttribute('href');
    if (url) post('open_url', { url });
}

// ════════════════════════════════════════════════════════════
// ADMIN MODE — flips every panel into editable state. The toggle now
// lives in a FLOATING FAB pinned to the bottom-right of the overlay
// (#esc-admin-toggle) so it's reachable on EVERY view, not just HOME —
// it sits in the overlay, not inside any single view. syncAdminToggle()
// keeps its hidden/active state
// in sync from State.isAdmin + feat('adminMode') (called on open +
// showView). Clicking it flips State.adminMode, toggles .admin-on on
// the shell + .active on the button, and re-renders the current view +
// sidebar so admin affordances appear everywhere.
// ════════════════════════════════════════════════════════════
function syncAdminToggle() {
    const btn = $('#esc-admin-toggle');
    if (!btn) return;
    const allowed = !!(State.isAdmin && feat('adminMode'));
    btn.hidden = !allowed;
    btn.classList.toggle('active', allowed && State.adminMode);
    // Swap the icon to signal the live state (editing on/off).
    const ic = btn.querySelector('i');
    if (ic) ic.className = State.adminMode ? 'fa-solid fa-pen-fancy' : 'fa-solid fa-pen-ruler';
}

on($('#esc-admin-toggle'), 'click', () => {
    if (!State.isAdmin || !feat('adminMode')) return;
    State.adminMode = !State.adminMode;
    const shell = $('.esc-shell');
    if (shell) shell.classList.toggle('admin-on', State.adminMode);
    syncAdminToggle();
    // Re-render whatever is on screen + the sidebar so admin affordances
    // (add/edit/drag/save) appear everywhere the toggle now reaches.
    renderSidebar();
    renderHome();
    if (State.view !== 'home') showView(State.view);
    else { renderRules(); renderPages(); renderKeybinds(); }
});

// ════════════════════════════════════════════════════════════
// HOME launcher cards + QUIT.
// ════════════════════════════════════════════════════════════
// Brand area (logo + wordmark) → HOME. Bound ONCE here (not in buildNav).
on($('#esc-brand-home'), 'click', () => { sfx('nav'); showView('home'); });

// Pages carousel: pause auto-advance while the cursor is over it (bound once;
// the #esc-pcar wrapper persists across renders).
const _pcarEl = $('#esc-pcar');
if (_pcarEl) {
    on(_pcarEl, 'mouseenter', () => { _pcarPaused = true; });
    on(_pcarEl, 'mouseleave', () => { _pcarPaused = false; });
}

// Launch tiles: a cursor-follow spotlight (--mx/--my drive a radial glow in
// CSS) + a hover sound. Bound once — #esc-card-map / #esc-card-settings are
// static elements that persist across renders.
$$('.esc-launch-card').forEach(card => {
    on(card, 'mousemove', (e) => {
        const r = card.getBoundingClientRect();
        card.style.setProperty('--mx', ((e.clientX - r.left) / r.width * 100).toFixed(1) + '%');
        card.style.setProperty('--my', ((e.clientY - r.top) / r.height * 100).toFixed(1) + '%');
    });
    on(card, 'mouseenter', () => sfx('hover'));
});

// CID COPY — copies the FULL State.player.cid (the chip only shows a
// truncated value). Bound ONCE; gives a brief check-icon confirmation
// and a toast. The button hides with the CID under the charId gate.
let _cidCopyTimer = null;
on($('#esc-cid-copy'), 'click', () => {
    const btn = $('#esc-cid-copy');
    const ok = copyText(String(State.player.cid ?? ''));
    if (!ok) return;
    Notify({ message: t('notify_copied'), type: 'success', duration: 1800 });
    // Brief visual feedback: swap to a solid check for ~1s, then restore.
    if (btn) {
        const ic = btn.querySelector('i');
        if (ic) {
            btn.classList.add('copied');
            ic.className = 'fa-solid fa-check';
            clearTimeout(_cidCopyTimer);
            _cidCopyTimer = setTimeout(() => {
                ic.className = 'fa-regular fa-copy';
                btn.classList.remove('copied');
            }, 1000);
        }
    }
});
on($('#esc-card-map'), 'click', () => post('open_map'));
on($('#esc-card-settings'), 'click', () => post('open_settings'));
on($('#esc-quit'), 'click', () => {
    Confirm(t('confirm_quit_title'), t('confirm_quit_desc'), t('btn_quit')).then(ok => {
        if (ok) post('quit_game');
    });
});

// ════════════════════════════════════════════════════════════
// "WOW" EFFECTS — ambient parallax + stat count-up. Tasteful and
// performant: rAF-throttled, low-opacity, and fully disabled under
// prefers-reduced-motion so motion-sensitive users get a static menu.
// ════════════════════════════════════════════════════════════
const _reduceMotion = () => {
    try { return window.matchMedia('(prefers-reduced-motion: reduce)').matches; }
    catch (_) { return false; }
};

// COUNT-UP — tween a numeric value from 0 → target with an ease-out, then
// pin the exact final value. `fmt` formats each frame (money / plain int)
// so digits stay on-brand (mono / tabular-nums prevents jitter).
function countUp(el, target, fmt, dur = 900) {
    if (!el) return;
    target = Number(target) || 0;
    if (_reduceMotion() || !target) { el.textContent = fmt(target); return; }
    const start = performance.now();
    const ease = (x) => 1 - Math.pow(1 - x, 3);   // easeOutCubic
    const tick = (now) => {
        const k = Math.min(1, (now - start) / dur);
        el.textContent = fmt(Math.round(target * ease(k)));
        if (k < 1) requestAnimationFrame(tick);
        else el.textContent = fmt(target);
    };
    requestAnimationFrame(tick);
}

// Run the count-ups for CASH, BANK and CURRENT PLAYERS on open.
function runCountUps() {
    countUp($('#esc-val-cash'), State.player.cash, fmtMoney);
    countUp($('#esc-val-bank'), State.player.bank, fmtMoney);
    // Players reads "online/max" — tween only the online figure, keep max.
    const playersEl = $('#esc-val-players');
    const max = State.server.max ?? 0;
    if (playersEl) countUp(playersEl, State.server.online, (v) => `${v}/${max}`, 700);
}

// MOUSE PARALLAX — shift the glow/aurora + wordmark a few px from the cursor.
// Updates CSS vars (--par-x / --par-y in [-1..1]) on the overlay, throttled
// to one write per animation frame. Bound once; no-op under reduced motion.
let _parBound = false;
function startParallax() {
    if (_parBound || _reduceMotion()) return;
    _parBound = true;
    const overlay = $('#esc-overlay');
    if (!overlay) return;
    let px = 0, py = 0, queued = false;
    const apply = () => {
        queued = false;
        overlay.style.setProperty('--par-x', px.toFixed(3));
        overlay.style.setProperty('--par-y', py.toFixed(3));
    };
    on(window, 'mousemove', (e) => {
        px = (e.clientX / window.innerWidth)  * 2 - 1;   // -1 … 1
        py = (e.clientY / window.innerHeight) * 2 - 1;
        if (!queued) { queued = true; requestAnimationFrame(apply); }
    });
}

// ════════════════════════════════════════════════════════════
// OPEN / CLOSE the whole menu.
// ════════════════════════════════════════════════════════════
function openMenu(p) {
    // Merge the full snapshot from Lua into State.
    if (p.player)  Object.assign(State.player, p.player);
    if (p.server)  Object.assign(State.server, p.server);
    State.isAdmin = !!p.isAdmin;
    if (Array.isArray(p.rules))         State.rules = p.rules;
    if (Array.isArray(p.pages))         State.pages = p.pages;
    if (Array.isArray(p.keybinds))      State.keybinds = p.keybinds;
    if (Array.isArray(p.announcements)) State.announcements = p.announcements;

    // Leaving admin mode whenever the menu (re)opens.
    State.adminMode = false;
    const shell = $('.esc-shell');
    if (shell) shell.classList.remove('admin-on');

    // Show + reset to home.
    $('#esc-overlay').hidden = false;
    State.view = 'home';
    $$('.esc-view').forEach(v => v.hidden = v.dataset.view !== 'home');

    // Apply persisted client prefs (theme/accent/lang/mapAnim).
    applyThemeMode(Settings.get('theme'));
    applyAccent(Settings.get('accent'));

    buildNav();
    renderSidebar();
    renderHome();
    syncNavActive();
    syncAdminToggle();   // floating ADMIN MODE FAB visibility (admins only)

    // WOW: count up the numeric stats from 0 → target, and arm the
    // ambient parallax. Both honour prefers-reduced-motion internally.
    runCountUps();
    startParallax();
}

function closeMenu() {
    $('#esc-overlay').hidden = true;
    $('#esc-confirm-overlay').hidden = true;
    $('#esc-prompt-overlay').hidden = true;
    // Exit any edit mode so the next open is clean.
    State.adminMode = false;
    const shell = $('.esc-shell');
    if (shell) shell.classList.remove('admin-on');
    _selectingId = null;
}

// Merge a partial data broadcast (§2.5) and re-render live.
function applyData(p) {
    if (Array.isArray(p.rules))         State.rules = p.rules;
    if (Array.isArray(p.pages))         State.pages = p.pages;
    if (Array.isArray(p.keybinds))      State.keybinds = p.keybinds;
    if (Array.isArray(p.announcements)) State.announcements = p.announcements;
    // Only re-render the affected surfaces.
    if (p.announcements) renderNews();
    if (State.view === 'rules' && p.rules) renderRules();
    if (State.view === 'pages' && p.pages) renderPages();
    if (State.view === 'keybinds' && p.keybinds) renderKeybinds();
}

// ════════════════════════════════════════════════════════════
// BOOTSTRAP — apply Config-derived runtime (theme/locale/features).
// ════════════════════════════════════════════════════════════
function applyBootstrap(p) {
    Object.assign(Runtime, p);
    if (Runtime.brand && Runtime.brand.name) {
        // Split the wordmark: last word gets the accent treatment.
        const parts = String(Runtime.brand.name).trim().split(/\s+/);
        const last = parts.length > 1 ? parts.pop() : '';
        $('#wm-first').textContent  = parts.join(' ') || Runtime.brand.name;
        $('#wm-second').textContent = last;
        if (!last) $('#wm-second').textContent = '';
    }
    // Currency: prefer Config.currency, fall back to theme defaults.
    if (p.currency) Runtime.currency = p.currency;

    // Seed the accent default from the server theme if the player has
    // never picked one (so first-ever open matches Config.theme.brand).
    Settings.load();
    if (!localStorage.getItem(LS_KEY) && Runtime.theme && Runtime.theme.brand) {
        Settings.set('accent', Runtime.theme.brand);
    }

    // Paint the resource version into the footer (cosmetic chrome).
    const fv = $('#esc-footer-ver');
    if (fv) fv.textContent = Runtime.version ? 'v' + Runtime.version : '';

    // Brand logo (Config.brand.logo) → header mark; falls back to the icon.
    setLogo(Runtime.brand && Runtime.brand.logo);

    applyAccent(Settings.get('accent'));
    applyThemeMode(Settings.get('theme'));
    applyLocale(p.locale || Runtime.locale);
    buildNav();
    buildParticles();   // ambient premium motes (built once, skipped under reduced-motion)
}

// ════════════════════════════════════════════════════════════
// BRAND LOGO + CHARACTER FACE — image swaps with icon fallback.
// ════════════════════════════════════════════════════════════
// Logo accepts a URL / data URI / nui:// path, or a file served by this
// resource (e.g. 'logo.png' → resolved relative to html/index.html).
// Empty config or a load error falls back to the default pause icon.
function setLogo(logo) {
    const mark = document.querySelector('.esc-brand-mark');
    if (!mark) return;
    const fallback = () => { mark.classList.remove('has-logo'); mark.innerHTML = '<i class="fa-solid fa-pause"></i>'; };
    if (!logo) return fallback();
    const img = new Image();
    img.className = 'esc-brand-img'; img.alt = '';
    img.onload  = () => { mark.classList.add('has-logo'); mark.innerHTML = ''; mark.appendChild(img); };
    img.onerror = fallback;
    img.src = logo;
}

// Profile avatar — the player's STEAM profile picture (a URL resolved
// server-side, keyless, no camera/zoom) or any data URI. nil/empty/error →
// keep the default user icon.
function setFace(dataUri) {
    const av = document.querySelector('.esc-avatar');
    if (!av) return;
    const fallback = () => { av.classList.remove('has-face'); av.innerHTML = '<i class="fa-solid fa-user"></i>'; };
    if (!dataUri) return fallback();
    const img = new Image();
    img.className = 'esc-avatar-img'; img.alt = '';
    img.onload  = () => { av.classList.add('has-face'); av.innerHTML = ''; av.appendChild(img); };
    img.onerror = fallback;
    img.src = dataUri;
}

// ════════════════════════════════════════════════════════════
// LIVE ENVIRONMENT — in-game clock + street/zone location, shown in
// the header and refreshed by the client's `env` message (~1.5s).
// ════════════════════════════════════════════════════════════
function applyEnv(p) {
    const wrap = document.querySelector('#esc-env'); if (!wrap) return;
    const t = document.querySelector('#esc-env-time');
    if (t && p.time) t.textContent = p.time;
    const locItem = document.querySelector('#esc-env-loc-item');
    const l = document.querySelector('#esc-env-loc');
    if (p.location) {
        if (l) l.textContent = p.location;
        if (locItem) locItem.hidden = false;
    } else if (locItem) {
        locItem.hidden = true;
    }
    wrap.hidden = false;
}

// ════════════════════════════════════════════════════════════
// AMBIENT PARTICLES — premium, very subtle floating brand motes that
// drift up behind the panel. Built ONCE; pure CSS animation. Skipped
// entirely under prefers-reduced-motion.
// ════════════════════════════════════════════════════════════
function buildParticles() {
    const host = document.querySelector('#esc-particles');
    if (!host || host.childElementCount) return;   // build once
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    let html = '';
    for (let i = 0; i < 16; i++) {
        const size  = (2 + Math.random() * 4).toFixed(1);     // 2–6px
        const left  = (Math.random() * 100).toFixed(2);       // 0–100%
        const dur   = (16 + Math.random() * 18).toFixed(1);   // 16–34s
        const delay = (-Math.random() * 32).toFixed(1);       // staggered start
        const drift = Math.round(Math.random() * 44 - 22);    // -22..22px sideways
        html += `<span class="esc-particle" style="left:${left}%;width:${size}px;height:${size}px;`
              + `animation-duration:${dur}s;animation-delay:${delay}s;--drift:${drift}px"></span>`;
    }
    host.innerHTML = html;
}

// ════════════════════════════════════════════════════════════
// MESSAGE BUS — Lua → JS. Handles BOTH 'data' and 'pushData'.
// ════════════════════════════════════════════════════════════
window.addEventListener('message', (ev) => {
    const msg = ev.data; if (!msg || !msg.action) return;
    const p = msg.payload || {};
    switch (msg.action) {
        case 'bootstrap': applyBootstrap(p); break;
        case 'open':      openMenu(p);       break;
        case 'close':     closeMenu();       break;
        case 'refresh':   applyRefresh(p);   break;
        case 'data':      applyData(p);      break;   // primary broadcast name
        case 'pushData':  applyData(p);      break;   // alias, per contract safety note
        case 'face':      setFace(p.dataUri); break;  // Steam profile avatar
        case 'env':       applyEnv(p);       break;   // in-game clock + location
        case 'notify':    Notify({ message: p.message, type: p.type, duration: p.duration }); break;
    }
});

// ════════════════════════════════════════════════════════════
// KEY HANDLING
//   • ESC: if a chip is capturing → cancel capture; else if a modal
//     is open → close it; else close the whole menu via Lua.
//   • Any keydown while capturing a keybind → assign that key.
// ════════════════════════════════════════════════════════════
window.addEventListener('keydown', (e) => {
    // Keybind capture takes priority over everything — UNLESS the admin
    // is typing into a text field (label/category inputs, prompt input,
    // rich editor), in which case the keystroke belongs to that field.
    // ESC still falls through below to cancel the selection.
    if (_selectingId && e.key !== 'Escape') {
        const tgt = e.target;
        const inField = tgt && (
            tgt.isContentEditable ||
            tgt.tagName === 'INPUT' ||
            tgt.tagName === 'TEXTAREA' ||
            tgt.tagName === 'SELECT');
        if (!inField) { if (captureKey(e)) return; }
    }
    if (_selectingId && e.key === 'Escape') { if (captureKey(e)) return; }

    if (e.key === 'Escape') {
        if (!$('#esc-prompt-overlay').hidden) { $('#esc-prompt-overlay').hidden = true; return; }
        if (!$('#esc-confirm-overlay').hidden) { $('#esc-confirm-overlay').hidden = true; return; }
        if (!$('#esc-overlay').hidden) { post('ui_close'); }
    }
}, true);

// ════════════════════════════════════════════════════════════
// DEV FALLBACK — outside CEF, self-bootstrap with mock data so the
// layout renders standalone in a normal browser for design work.
// ════════════════════════════════════════════════════════════
if (!IN_CEF) {
    const MOCK_LOCALE = {
        brand_tagline: 'Your home in Los Santos.',
        home_welcome: 'Welcome back,',
        nav_home: 'HOME',
        nav_map: 'MAP', nav_rules: 'RULES', nav_pages: 'PAGES', nav_keybinds: 'KEYBINDS',
        nav_settings: 'GAME SETTINGS', nav_ui: 'UI SETTINGS',
        btn_quit: 'QUIT GAME', btn_open: 'OPEN', btn_admin_mode: 'ADMIN MODE', btn_save: 'SAVE', btn_saved: 'Saved',
        btn_cancel: 'CANCEL', btn_edit: 'EDIT', btn_preview: 'PREVIEW', btn_add: 'ADD',
        btn_delete: 'DELETE', btn_set_gps: 'SET GPS', btn_reset: 'RESET', btn_see_more: 'See more',
        confirm_quit_title: 'Quit to desktop?', confirm_quit_desc: 'You are about to close the game. Any unsaved progress may be lost.',
        info_job: 'JOB', info_gang: 'GANG', info_cash: 'CASH', info_bank: 'BANK',
        info_playtime: 'PLAYTIME', info_players: 'CURRENT PLAYERS',
        socials_title: 'SOCIALS', socials_desc: 'Join the community and stay up to date.',
        map_card_title: 'MAP', map_card_desc: 'Locate yourself through the Map of Los Santos.',
        settings_card_title: 'GAME SETTINGS', settings_card_desc: 'Quick access to the game settings menu.',
        news_title: 'PROJECT NEWS', news_desc: 'Latest updates & announcements.', news_empty: 'No announcements right now. Check back soon!',
        rules_title: 'SERVER RULES', rules_empty: 'No rules have been published yet.',
        pages_title: 'PAGES', pages_empty: 'No pages available yet.', page_new: 'New Page',
        keybinds_title: 'KEYBINDS', keybinds_empty: 'No keybinds have been listed yet.',
        keybind_press: 'Press any key…', keybind_dup: 'That key is already in use.',
        keyboard_hint: 'Click a key on the board to bind it.',
        keyboard_select: 'Pick a key for "%s" — click the board or press a key.',
        keyboard_assigned: 'Bound "%s" to %s.',
        keyboard_map_hint: 'Highlighted keys are already bound.',
        ui_title: 'UI SETTINGS', ui_theme: 'Theme', ui_theme_dark: 'Dark', ui_theme_light: 'Light',
        ui_accent: 'Accent Color', ui_language: 'Language', ui_map_anim: 'Map Holding Animation',
        ui_reset: 'Reset to Defaults', ui_reset_done: 'UI settings restored to defaults.',
        editor_bold: 'Bold', editor_italic: 'Italic', editor_underline: 'Underline',
        editor_list: 'Bullet List', editor_numlist: 'Numbered List', editor_link: 'Insert Link', editor_image: 'Insert Image',
        editor_link_prompt: 'Enter the link URL:', editor_image_prompt: 'Enter the image URL:',
        editor_body_ph: 'Write the content here…', editor_title_ph: 'Title…',
        notify_saved: 'Changes saved successfully.', notify_no_perm: 'You do not have permission to do that.',
        notify_dup_key: 'Duplicate key — please choose another.', notify_error: 'Something went wrong. Please try again.',
        notify_copied: 'Copied to clipboard',
    };
    applyBootstrap({
        version: 'dev',
        brand: { name: 'XYZ RP' },
        theme: { brand: '#1F5EFF' },
        features: {},
        currency: { symbol: '$', position: 'before' },
        socials: [
            { id: 'discord',   label: 'Discord',   icon: 'fa-brands fa-discord', url: '#' },
            { id: 'tiktok',    label: 'TikTok',    icon: 'fa-brands fa-tiktok',  url: '#' },
            { id: 'youtube',   label: 'YouTube',   icon: 'fa-brands fa-youtube', url: '#' },
            { id: 'instagram', label: 'Instagram', icon: 'fa-brands fa-instagram', url: '#' },
            { id: 'tebex',     label: 'Store',     icon: 'fa-solid fa-cart-shopping', url: '#' },
        ],
        navExtra: [],
        locales: { en: MOCK_LOCALE },
        locale: MOCK_LOCALE,
        openHint: 'ESC',
    });
    openMenu({
        player: { name: 'John Citizen', id: 12, cid: 'char1:c14af569131376631fcc98a32c649cf5', job: 'LSPD - Recruit', gang: 'NONE', cash: 4250, bank: 128400, playtime: 1937 },
        server: { name: 'XYZ RP', online: 42, max: 64 },
        isAdmin: true,
        rules: [
            { id: 'r1', title: 'Respect all players', body: '<p>Be respectful to everyone. Harassment and toxic behaviour are not tolerated.</p>', subpoints: [] },
            { id: 'r2', title: 'Stay in character', body: '<p>Keep roleplay immersive.</p>', subpoints: [
                { id: 'r2s1', title: 'No metagaming', body: '<p>Do not use info your character could not know.</p>' },
                { id: 'r2s2', title: 'No powergaming', body: '<p>Give others a fair chance to respond.</p>' },
            ] },
        ],
        pages: [
            { id: 'p1', title: 'Welcome', icon: 'fa-solid fa-book', body: '<p>Welcome to the server.</p>', waypoint: { x: 215.3, y: -810.1 } },
            { id: 'p2', title: 'Getting Started', icon: 'fa-solid fa-flag-checkered', body: '<p>Visit the job center and grab a starter vehicle.</p>', waypoint: null },
        ],
        keybinds: [
            { id: 'k1', label: 'Open Inventory', key: 'TAB', category: 'General' },
            { id: 'k2', label: 'Open Phone', key: 'M', category: 'General' },
            { id: 'k3', label: 'Toggle Engine', key: 'G', category: 'Vehicle' },
            { id: 'k4', label: 'Vehicle Seatbelt', key: 'B', category: 'Vehicle' },
        ],
        announcements: [
            { id: 'a1', title: 'WELCOME', date: '2026-02-07', body: '<p>Edit this announcement in the editor and press <b>SAVE</b>.</p>', image: null, waypoint: { x: 0, y: 0 } },
            { id: 'a2', title: 'NEW HEISTS', date: '2026-03-01', body: '<p>Three new heists just dropped across the city.</p>', image: null, waypoint: null },
        ],
    });
}

})();

/* ════════════════════════════════════════════════════════════
   APEX WEAPON LAB · app.js
   Core: NUI bus, boot, field editor rendering, value model,
   live apply, XML generation, weapon picker, search, toasts.
   ──────────────────────────────────────────────────────────
   The Lua side ships the ENTIRE catalog in the boot payload;
   nothing here hardcodes a field. panels.js and hud.js hang
   their features off the App namespace defined here.
   ════════════════════════════════════════════════════════════ */

'use strict';

const App = {
    open: false,
    boot: null,             // full boot payload
    caps: {},               // live-native capability probe
    fieldsByXml: {},
    weapon: null,           // current weapon descriptor (from Lua)
    values: {},             // weapon → { xml → edited value }
    flags: {},              // weapon → edited WeaponFlags string (null = untouched)
    overrides: {},          // server live overrides (weapon → field → {value, base})
    presets: [],
    recoil: {},
    components: [],
    imported: {},           // weapon → { values: {xml → value}, flags: string|null } from a .meta import
    customWeapons: [],      // addon weapon names added by hand (persisted per client)
    tab: null,
    rows: {},               // xml → row controller
    handlers: {},
};

/* ── NUI plumbing ─────────────────────────────────────────── */

const RES = (typeof GetParentResourceName === 'function')
    ? GetParentResourceName() : 'apex_weapons';

function post(name, data) {
    return fetch(`https://${RES}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {}),
    }).then(r => r.json()).catch(() => ({ ok: false, error: 'nui fetch failed' }));
}

App.on = (action, fn) => { App.handlers[action] = fn; };

window.addEventListener('message', (e) => {
    const { action, payload } = e.data || {};
    const fn = App.handlers[action];
    if (fn) fn(payload || {});
});

/* ── tiny DOM helpers ─────────────────────────────────────── */

const $ = (sel, root) => (root || document).querySelector(sel);
const $$ = (sel, root) => Array.from((root || document).querySelectorAll(sel));

function el(tag, cls, html) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (html != null) n.innerHTML = html;
    return n;
}

function esc(s) {
    return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;')
        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

/* number → clean display string (trim trailing zeros, max 6 dp) */
function fmt(v) {
    if (typeof v !== 'number' || !isFinite(v)) return String(v);
    let s = v.toFixed(6);
    s = s.replace(/(\.\d*?)0+$/, '$1').replace(/\.$/, '');
    return s;
}

/* ── i18n ─────────────────────────────────────────────────────
   The boot payload carries Locale.UI(): every UI string for the
   configured language, English filled in key by key. L() is safe
   before boot: it just answers the fallback. */

App.L = (key, fallback) => {
    const ui = App.boot && App.boot.ui;
    return (ui && typeof ui[key] === 'string' && ui[key] !== '') ? ui[key] : fallback;
};

/* templated variant: App.Lf('rng_alive', '{a}/{t} alive', {a: 2, t: 3}) */
App.Lf = (key, fallback, map) => {
    let s = App.L(key, fallback);
    for (const k of Object.keys(map || {})) {
        s = s.split('{' + k + '}').join(String(map[k]));
    }
    return s;
};

function applyI18n() {
    $$('[data-i18n]').forEach(n => {
        const v = App.L(n.dataset.i18n, null);
        if (v) n.textContent = v;
    });
    $$('[data-i18n-html]').forEach(n => {
        const v = App.L(n.dataset.i18nHtml, null);
        if (v) n.innerHTML = v;
    });
    $$('[data-i18n-ph]').forEach(n => {
        const v = App.L(n.dataset.i18nPh, null);
        if (v) n.placeholder = v;
    });
}

/* ── toasts ───────────────────────────────────────────────── */

/* built-in DOM toast: only used when Config.notify.inStudio = false */
function renderToast(message, type) {
    const t = el('div', `toast ${type || 'info'}`, esc(message));
    $('#toasts').appendChild(t);
    setTimeout(() => { t.classList.add('out'); setTimeout(() => t.remove(), 250); }, 2600);
}

/* every toast in the app funnels through here; by default it is
   handed to Lua so Config.notify's system (ox_lib) shows it */
App.toast = (message, type) => {
    const external = App.boot && App.boot.config && App.boot.config.externalToasts;
    if (external) {
        post('notify', { message: String(message), type: type || 'info' });
        return;
    }
    renderToast(message, type);
};

/* Lua only sends this in built-in mode (or before boot): render directly */
App.on('notify', (p) => renderToast(p.message, p.type));

/* an uncaught UI error surfaces as a toast instead of a dead panel */
window.addEventListener('error', (e) => {
    try { renderToast(App.L('ui_error', 'UI error: ') + e.message, 'error'); } catch (_) { /* last resort: silence */ }
});

/* ── prompt modal (share codes etc.) ──────────────────────── */

App.prompt = (title, initial, onOk, okLabel) => {
    const back = $('#prompt');
    $('#prompt-title').textContent = title;
    const ta = $('#prompt-text');
    ta.value = initial || '';
    $('#prompt-ok').textContent = okLabel || 'OK';
    back.hidden = false;
    ta.focus();
    if (initial) ta.select();

    const done = (ok) => {
        back.hidden = true;
        okBtn.removeEventListener('click', okH);
        cancel.removeEventListener('click', cancelH);
        if (ok && onOk) onOk(ta.value);
    };
    const okBtn = $('#prompt-ok'), cancel = $('#prompt-cancel');
    const okH = () => done(true), cancelH = () => done(false);
    okBtn.addEventListener('click', okH);
    cancel.addEventListener('click', cancelH);
};

/* ════════════════════════════════════════════════════════════
   CUSTOM DROPDOWN
   Native <select> popups cannot be themed in CEF, so every
   dropdown in the lab is this component: a value-input-styled
   button plus a fixed-positioned floating panel (filterable
   when the list is long). One open at a time.
   ════════════════════════════════════════════════════════════ */

const Dropdown = {
    current: null,
    closeAll() {
        if (Dropdown.current) { Dropdown.current.close(); return true; }
        return false;
    },
};

document.addEventListener('click', (e) => {
    const d = Dropdown.current;
    if (d && !d.root.contains(e.target) && !d.panel.contains(e.target)) d.close();
});

function makeDropdown(options, onChange) {
    const root = el('div', 'dd');
    const btn = el('button', 'dd-btn');
    btn.type = 'button';
    const lab = el('span', 'dd-lab', '');
    btn.appendChild(lab);
    btn.appendChild(el('span', 'dd-caret',
        '<svg viewBox="0 0 24 24" fill="none"><path d="m7 10 5 5 5-5" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>'));
    root.appendChild(btn);

    const panel = el('div', 'dd-panel');
    panel.hidden = true;
    document.body.appendChild(panel);

    let search = null;
    if (options.length > 12) {
        search = document.createElement('input');
        search.className = 'dd-search';
        search.placeholder = 'Filter…';
        search.addEventListener('input', () => renderList(search.value));
        panel.appendChild(search);
    }
    const list = el('div', 'dd-list');
    panel.appendChild(list);

    let value = null;
    const display = (v) => (v === '' || v == null) ? '(none)' : String(v);

    function renderList(filter) {
        list.innerHTML = '';
        const q = (filter || '').toLowerCase();
        let shown = 0;
        for (const o of options) {
            if (q && !String(display(o)).toLowerCase().includes(q)) continue;
            shown++;
            const it = el('button', 'dd-opt' + (o === value ? ' active' : ''), esc(display(o)));
            it.type = 'button';
            it.addEventListener('click', () => {
                inst.set(o);
                inst.close();
                onChange(o);
            });
            list.appendChild(it);
        }
        if (!shown) list.appendChild(el('div', 'dd-empty', 'no matches'));
    }

    const inst = {
        root, panel,
        set(v) {
            value = v;
            lab.textContent = display(v);
            lab.classList.toggle('none', v === '' || v == null);
        },
        open() {
            Dropdown.closeAll();
            if (search) search.value = '';
            renderList('');
            panel.hidden = false;
            btn.classList.add('open');
            const r = btn.getBoundingClientRect();
            panel.style.minWidth = Math.max(r.width, 220) + 'px';
            panel.style.left = Math.max(8, Math.min(r.left, window.innerWidth - 370)) + 'px';
            const below = window.innerHeight - r.bottom;
            if (below < 220) {
                panel.style.top = 'auto';
                panel.style.bottom = (window.innerHeight - r.top + 4) + 'px';
                list.style.maxHeight = Math.min(300, r.top - 60) + 'px';
            } else {
                panel.style.bottom = 'auto';
                panel.style.top = (r.bottom + 4) + 'px';
                list.style.maxHeight = Math.min(300, below - 16) + 'px';
            }
            Dropdown.current = inst;
            const act = $('.dd-opt.active', panel);
            if (act) act.scrollIntoView({ block: 'nearest' });
            if (search) search.focus();
        },
        close() {
            panel.hidden = true;
            btn.classList.remove('open');
            if (Dropdown.current === inst) Dropdown.current = null;
        },
    };

    btn.addEventListener('click', (e) => {
        e.stopPropagation();
        if (panel.hidden) inst.open(); else inst.close();
    });

    return inst;
}

/* dropdown panels are fixed-positioned: any scroll would desync
   them from their buttons, so scrolling simply closes them */
$('#content').addEventListener('scroll', () => Dropdown.closeAll(), { passive: true });

/* ════════════════════════════════════════════════════════════
   VALUE MODEL
   edited value  >  runtime snapshot  >  class default  >  def
   ════════════════════════════════════════════════════════════ */

function editedOf(xml) {
    const w = App.weapon;
    if (!w) return undefined;
    const bag = App.values[w.name];
    return bag ? bag[xml] : undefined;
}

/* baseline (what live modifiers are computed against):
     runtime snapshot  >  imported .meta  >  class default  >  def
   The running game stays authoritative for the few values it can
   report (damage, clip, fire rate, shake, spread): the live-modifier
   math needs the REAL base, and a loaded meta equals it anyway. */
function baselineOf(xml) {
    const w = App.weapon;
    const f = App.fieldsByXml[xml];
    if (!w) return f ? f.def : undefined;
    if (xml === 'Damage' && w.snapshot && w.snapshot.DamageBase != null) {
        return w.snapshot.DamageBase;
    }
    if (w.snapshot && w.snapshot[xml] != null) return w.snapshot[xml];
    const imp = App.imported[w.name];
    if (imp && imp.values && imp.values[xml] !== undefined) return imp.values[xml];
    const cd = App.boot.classDefaults[w.class];
    if (cd && cd[xml] != null) return cd[xml];
    return f ? f.def : undefined;
}

function effectiveOf(xml) {
    const edited = editedOf(xml);
    if (edited !== undefined) return edited;
    return baselineOf(xml);
}

function setValue(xml, value, opts) {
    const w = App.weapon;
    if (!w) return;
    if (!App.values[w.name]) App.values[w.name] = {};
    App.values[w.name][xml] = value;

    const row = App.rows[xml];
    if (row) row.refresh();
    refreshBadges();
    Panels.xmlRefresh();

    const f = App.fieldsByXml[xml];
    if (f && f.live && App.caps[f.live] && !(opts && opts.noLive)) {
        liveApplyDebounced(xml, value);
    }
}

function resetValue(xml) {
    const w = App.weapon;
    if (!w) return;
    const bag = App.values[w.name];
    if (bag && bag[xml] !== undefined) {
        delete bag[xml];
        const f = App.fieldsByXml[xml];
        if (f && f.live && App.caps[f.live]) {
            post('clearLive', { weapon: w.name, field: xml });
        }
    }
    const row = App.rows[xml];
    if (row) row.refresh();
    refreshBadges();
    Panels.xmlRefresh();
}

/* live apply, debounced per field so a slider drag = a few calls */
const liveTimers = {};
function liveApplyDebounced(xml, value) {
    const w = App.weapon;
    clearTimeout(liveTimers[xml]);
    liveTimers[xml] = setTimeout(() => {
        post('setLive', {
            weapon: w.name, field: xml,
            value: value, base: baselineOf(xml),
        });
    }, 140);
}

function dirtyCount() {
    const w = App.weapon;
    if (!w) return 0;
    let n = Object.keys(App.values[w.name] || {}).length;
    if (App.flags[w.name] != null) n += 1;
    return n;
}

function refreshBadges() {
    const w = App.weapon;
    const bag = (w && App.values[w.name]) || {};
    let live = 0;
    for (const xml of Object.keys(bag)) {
        const f = App.fieldsByXml[xml];
        if (f && f.live && App.caps[f.live]) live++;
    }
    const dn = dirtyCount();
    $('#badge-live').hidden = live === 0;
    $('#badge-live-n').textContent = live;
    $('#badge-dirty').hidden = dn === 0;
    $('#badge-dirty-n').textContent = dn;
}

App.editedOf = editedOf;
App.baselineOf = baselineOf;
App.effectiveOf = effectiveOf;
App.setValue = setValue;
App.resetValue = resetValue;
App.refreshBadges = refreshBadges;
App.fmt = fmt;
App.esc = esc;
App.el = el;
App.post = post;
App.dirtyCount = dirtyCount;

/* ════════════════════════════════════════════════════════════
   ADDON WEAPONS & .META IMPORT
   The catalog only knows the base game. Any other weapon the server
   streams is edited by NAME (the game resolves it by hash), and its
   weapons.meta can be imported so the 140 fields open on the real
   numbers instead of class defaults. Imported values are a BASELINE:
   nothing shows as edited until you change it, and the patch that
   Write & hot-load stores still carries only your own edits.
   ════════════════════════════════════════════════════════════ */

const CUSTOM_KEY = 'apex_weapons.customWeapons';

function loadCustomWeapons() {
    try {
        const raw = localStorage.getItem(CUSTOM_KEY);
        const list = raw ? JSON.parse(raw) : [];
        App.customWeapons = Array.isArray(list) ? list.filter(n => typeof n === 'string') : [];
    } catch (_) { App.customWeapons = []; }
}
function saveCustomWeapons() {
    try { localStorage.setItem(CUSTOM_KEY, JSON.stringify(App.customWeapons)); } catch (_) { /* ignore */ }
}

/* 'mygun' / 'weapon_mygun' / ' WEAPON_MyGun ' → 'WEAPON_MYGUN', or null */
App.normalizeWeaponName = (raw) => {
    let n = String(raw || '').trim().toUpperCase().replace(/[^A-Z0-9_]/g, '_');
    if (!n) return null;
    if (!n.startsWith('WEAPON_')) n = 'WEAPON_' + n;
    if (n.length > 64 || n === 'WEAPON_') return null;
    return n;
};

App.isCatalogWeapon = (name) => !!(App.boot && App.boot.weapons.some(w => w.name === name));

App.rememberCustomWeapon = (name) => {
    if (App.isCatalogWeapon(name) || App.customWeapons.includes(name)) return;
    App.customWeapons.push(name);
    App.customWeapons.sort();
    saveCustomWeapons();
};

App.forgetCustomWeapon = (name) => {
    App.customWeapons = App.customWeapons.filter(n => n !== name);
    delete App.imported[name];
    saveCustomWeapons();
};

/* every custom name the picker should show: added by hand or imported */
App.customList = () => {
    const set = new Set(App.customWeapons);
    for (const n of Object.keys(App.imported)) if (!App.isCatalogWeapon(n)) set.add(n);
    return Array.from(set).sort();
};

/* ── XML parsing (DOMParser is available in CEF) ──────────── */

function xmlChild(el, tag) {
    for (const c of el.children) if (c.tagName === tag) return c;
    return null;
}
function xmlResolve(el, dotted) {
    let cur = el;
    for (const part of dotted.split('.')) {
        cur = xmlChild(cur, part);
        if (!cur) return null;
    }
    return cur;
}
function xmlReadField(f, el) {
    if (f.kind === 'float') { const v = parseFloat(el.getAttribute('value')); return isFinite(v) ? v : undefined; }
    if (f.kind === 'int') { const v = parseInt(el.getAttribute('value'), 10); return isFinite(v) ? v : undefined; }
    if (f.kind === 'bool') {
        const a = String(el.getAttribute('value') || '').toLowerCase();
        return a === 'true' ? true : (a === 'false' ? false : undefined);
    }
    if (f.kind === 'vec2') {
        const x = parseFloat(el.getAttribute('x')), y = parseFloat(el.getAttribute('y'));
        return (isFinite(x) && isFinite(y)) ? { x, y } : undefined;
    }
    if (f.ref) {
        const r = el.getAttribute('ref');
        if (r != null) return r.trim();
    }
    return el.textContent.trim();
}

/* Every <Item type="CWeaponInfo"> in the text: a bare item, a fragment,
   or a whole weapons.meta all work. Returns { items, error }. */
App.parseWeaponXml = (text) => {
    const src = String(text || '').trim();
    if (!src) return { items: [], error: 'empty' };
    const parser = new DOMParser();
    let doc = parser.parseFromString(src, 'text/xml');
    if (doc.getElementsByTagName('parsererror').length) {
        // several items pasted side by side have no single root: wrap them
        doc = parser.parseFromString('<ApexImport>' + src.replace(/^<\?xml[^>]*\?>/, '') + '</ApexImport>', 'text/xml');
        if (doc.getElementsByTagName('parsererror').length) return { items: [], error: 'xml' };
    }
    const items = [];
    for (const it of Array.from(doc.getElementsByTagName('Item'))) {
        if ((it.getAttribute('type') || '') !== 'CWeaponInfo') continue;
        const nameEl = xmlChild(it, 'Name');
        const name = nameEl ? nameEl.textContent.trim().toUpperCase() : '';
        if (!/^[A-Z0-9_]+$/.test(name)) continue;
        const values = {};
        for (const f of App.boot.fields) {
            const el = xmlResolve(it, f.xml);
            if (!el) continue;
            const v = xmlReadField(f, el);
            if (v !== undefined) values[f.xml] = v;
        }
        const flagsEl = xmlChild(it, 'WeaponFlags');
        const flags = flagsEl ? flagsEl.textContent.trim().split(/\s+/).filter(Boolean).join(' ') : null;
        items.push({ name, values, flags, count: Object.keys(values).length + (flags != null ? 1 : 0) });
    }
    return { items, error: items.length ? null : 'none' };
};

/* Store parsed items as baselines, remember their names, and repaint
   if one of them is on the bench. Returns the stored names. */
App.importItems = (items) => {
    const names = [];
    for (const it of items) {
        App.imported[it.name] = { values: it.values, flags: it.flags };
        App.rememberCustomWeapon(it.name);
        names.push(it.name);
    }
    if (App.weapon && App.imported[App.weapon.name]) {
        refreshAllRows();
        Panels.renderFlags();
        Panels.xmlRefresh();
    }
    return names;
};

/* One entry point for both the paste box and the file import. If the
   weapon on the bench is not among the items, the bench moves to the
   first imported one (the game may not even stream it yet: the fields
   then show the file's numbers, which is the whole point). */
App.importText = async (text) => {
    const parsed = App.parseWeaponXml(text);
    if (parsed.error === 'xml') { App.toast(App.L('xml_import_bad', 'That is not valid XML'), 'error'); return 0; }
    if (!parsed.items.length) { App.toast(App.L('xml_import_none', 'No <Item type="CWeaponInfo"> found in that XML'), 'warning'); return 0; }
    const names = App.importItems(parsed.items);
    const onBench = App.weapon && names.includes(App.weapon.name);
    if (!onBench) {
        const res = await post('selectWeapon', { name: names[0], equip: false });
        if (res && res.ok) {
            App.handlers['weapon'](res.weapon);
            App.handlers['components']({ weapon: names[0], list: res.components || [] });
        }
    }
    if (names.length === 1) {
        App.toast(App.Lf('xml_import_ok', 'Imported {n} field(s) into {w} as the new baseline', { n: parsed.items[0].count, w: names[0] }), 'success');
    } else {
        App.toast(App.Lf('xml_import_many', 'Imported {n} weapon(s): {list}', { n: names.length, list: names.join(', ') }), 'success');
    }
    return names.length;
};

/* ════════════════════════════════════════════════════════════
   FIELD EDITOR RENDERING
   Built once at boot; refreshed per weapon.
   ════════════════════════════════════════════════════════════ */

const RESET_SVG = '<svg viewBox="0 0 24 24" fill="none"><path d="M4 10a8 8 0 1 1 2.3 6.3M4 10V4.5M4 10h5.5" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';

function buildFieldRow(f) {
    const row = el('div', 'field-row');
    row.dataset.xml = f.xml;

    const labelWrap = el('div', 'f-labelwrap');
    const liveOk = f.live && App.caps[f.live];
    labelWrap.appendChild(el('div', 'f-label',
        `<span class="f-name" title="${esc(f.xml)}">${esc(f.label)}</span>` +
        `<span class="badge ${liveOk ? 'badge-live' : 'badge-meta'}">${liveOk ? 'LIVE' : 'META'}</span>`));
    labelWrap.appendChild(el('div', 'f-desc', esc(f.desc)));
    labelWrap.title = f.desc;
    row.appendChild(labelWrap);

    let controls = null;

    if (f.kind === 'float' || f.kind === 'int') {
        const slider = document.createElement('input');
        slider.type = 'range';
        slider.min = f.min; slider.max = f.max; slider.step = f.step || 1;
        const num = document.createElement('input');
        num.type = 'text'; num.className = 'f-value mono';
        num.spellcheck = false;

        slider.addEventListener('input', () => {
            let v = parseFloat(slider.value);
            if (f.kind === 'int') v = Math.round(v);
            num.value = fmt(v);
            setValue(f.xml, v);
        });
        const commitNum = () => {
            let v = parseFloat(num.value.replace(',', '.'));
            if (!isFinite(v)) { row.ctrl.refresh(); return; }
            v = Math.min(Math.max(v, f.min), f.max);
            if (f.kind === 'int') v = Math.round(v);
            slider.value = v;
            num.value = fmt(v);
            setValue(f.xml, v);
        };
        num.addEventListener('change', commitNum);
        num.addEventListener('keydown', (e) => { if (e.key === 'Enter') num.blur(); });

        row.appendChild(slider);
        row.appendChild(num);
        controls = { slider, num };
    } else if (f.kind === 'bool') {
        row.appendChild(el('div'));
        const wrap = el('label', 'switch');
        const input = document.createElement('input');
        input.type = 'checkbox';
        wrap.appendChild(input);
        wrap.appendChild(el('i'));
        const cell = el('div');
        cell.style.textAlign = 'right';
        cell.appendChild(wrap);
        row.appendChild(cell);
        input.addEventListener('change', () => setValue(f.xml, input.checked));
        controls = { input };
    } else if (f.kind === 'enum') {
        row.appendChild(el('div'));
        const dd = makeDropdown(App.boot.enums[f.enum] || [], (v) => setValue(f.xml, v));
        row.appendChild(dd.root);
        controls = { dd };
        row.style.gridTemplateColumns = 'minmax(150px,190px) 0fr minmax(200px,1fr) 26px';
    } else if (f.kind === 'vec2') {
        row.appendChild(el('div'));
        const wrap = el('div', 'f-vec');
        const mk = (axis) => {
            const i = document.createElement('input');
            i.type = 'text'; i.className = 'f-value mono'; i.placeholder = axis;
            i.addEventListener('change', () => {
                const cur = effectiveOf(f.xml) || { x: 0, y: 0 };
                const v = parseFloat(i.value.replace(',', '.'));
                if (!isFinite(v)) { row.ctrl.refresh(); return; }
                const next = { x: cur.x, y: cur.y };
                next[axis] = v;
                setValue(f.xml, next);
            });
            return i;
        };
        const ix = mk('x'), iy = mk('y');
        wrap.appendChild(ix); wrap.appendChild(iy);
        row.appendChild(wrap);
        controls = { ix, iy };
        row.style.gridTemplateColumns = 'minmax(150px,190px) 0fr minmax(160px,1fr) 26px';
    } else { // text
        row.appendChild(el('div'));
        const input = document.createElement('input');
        input.type = 'text'; input.className = 'f-value f-text mono';
        input.spellcheck = false;
        input.addEventListener('change', () => setValue(f.xml, input.value.trim()));
        row.appendChild(input);
        controls = { input };
        row.style.gridTemplateColumns = 'minmax(150px,190px) 0fr minmax(200px,1fr) 26px';
    }

    const reset = el('button', 'f-reset', RESET_SVG);
    reset.title = 'Reset to baseline';
    reset.addEventListener('click', () => resetValue(f.xml));
    row.appendChild(reset);

    const ctrl = {
        row, field: f,
        refresh() {
            const dirty = editedOf(f.xml) !== undefined;
            row.classList.toggle('is-dirty', dirty);
            const v = effectiveOf(f.xml);
            if (f.kind === 'float' || f.kind === 'int') {
                if (typeof v === 'number') {
                    controls.slider.value = v;
                    controls.num.value = fmt(v);
                } else {
                    controls.num.value = '';
                }
            } else if (f.kind === 'bool') {
                controls.input.checked = v === true;
            } else if (f.kind === 'enum') {
                controls.dd.set((v != null) ? String(v) : '');
            } else if (f.kind === 'vec2') {
                controls.ix.value = v ? fmt(v.x) : '0';
                controls.iy.value = v ? fmt(v.y) : '0';
            } else {
                controls.input.value = (v != null) ? String(v) : '';
            }
        },
    };
    row.ctrl = ctrl;
    App.rows[f.xml] = ctrl;
    return row;
}

const TAB_ICONS = {
    bolt:   '<svg viewBox="0 0 24 24" fill="none"><path d="M13 2 4.5 13.5H11L9.5 22 19 10h-6.5L13 2Z" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/></svg>',
    target: '<svg viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="8.5" stroke="currentColor" stroke-width="2"/><circle cx="12" cy="12" r="4.2" stroke="currentColor" stroke-width="2"/><circle cx="12" cy="12" r="1.2" fill="currentColor"/></svg>',
    clock:  '<svg viewBox="0 0 24 24" fill="none"><circle cx="12" cy="12" r="8.5" stroke="currentColor" stroke-width="2"/><path d="M12 7.5V12l3 2" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>',
    radar:  '<svg viewBox="0 0 24 24" fill="none"><path d="M3.5 12a8.5 8.5 0 1 0 8.5-8.5" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><path d="M12 12 6.5 6.5M12 6.5V12h5.5" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>',
    ammo:   '<svg viewBox="0 0 24 24" fill="none"><path d="M9 21V9c0-2.2 1.2-4 3-5.4C13.8 5 15 6.8 15 9v12" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/><path d="M9 15h6" stroke="currentColor" stroke-width="2"/></svg>',
    camera: '<svg viewBox="0 0 24 24" fill="none"><rect x="2.5" y="7" width="14" height="12" rx="2.5" stroke="currentColor" stroke-width="2"/><path d="m16.5 12 5-3v8l-5-3" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/></svg>',
    hud:    '<svg viewBox="0 0 24 24" fill="none"><path d="M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8m8 0h2.5A1.5 1.5 0 0 1 20 5.5V8m0 8v2.5a1.5 1.5 0 0 1-1.5 1.5H16M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16" stroke="currentColor" stroke-width="2" stroke-linecap="round"/><circle cx="12" cy="12" r="2" fill="currentColor"/></svg>',
    fx:     '<svg viewBox="0 0 24 24" fill="none"><path d="M4 15.5A4.5 4.5 0 0 1 8.5 11h.6A5.5 5.5 0 0 1 19.7 12.6 3.7 3.7 0 0 1 19 20H8.5A4.5 4.5 0 0 1 4 15.5Z" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/><path d="M12 4.5v2M8 5.6l1 1.7M16 5.6l-1 1.7" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>',
};

function buildEditor() {
    // nav tabs
    const nav = $('#mode-nav');
    const anchor = $('#nav-anchor');
    for (const tab of App.boot.fieldTabs) {
        const btn = el('button', 'mode-tab');
        btn.dataset.tab = tab.key;
        btn.innerHTML = (TAB_ICONS[tab.icon] || TAB_ICONS.bolt) +
            `<span>${esc(App.L('tab_' + tab.key, tab.label))}</span>`;
        nav.insertBefore(btn, anchor);
    }

    // panels per field tab
    const content = $('#content');
    for (const tab of App.boot.fieldTabs) {
        const panel = el('section', 'panel');
        panel.dataset.panel = tab.key;
        panel.hidden = true;

        // group fields by section
        const sections = [];
        const byName = {};
        for (const f of App.boot.fields) {
            if (f.tab !== tab.key) continue;
            if (!byName[f.sec]) {
                byName[f.sec] = [];
                sections.push(f.sec);
            }
            byName[f.sec].push(f);
        }
        for (const sec of sections) {
            const wrap = el('div', 'field-section');
            const card = el('div', 'card');
            card.appendChild(el('div', 'micro-label section', esc(sec)));
            for (const f of byName[sec]) card.appendChild(buildFieldRow(f));
            wrap.appendChild(card);
            panel.appendChild(wrap);
        }
        content.insertBefore(panel, content.firstChild);
    }

    // tab switching
    $$('#mode-nav .mode-tab').forEach(btn => {
        btn.addEventListener('click', () => selectTab(btn.dataset.tab));
    });
}

function selectTab(key) {
    App.tab = key;
    $$('#mode-nav .mode-tab').forEach(b => b.classList.toggle('active', b.dataset.tab === key));
    $$('#content .panel').forEach(p => { p.hidden = p.dataset.panel !== key; });
    $('#content').scrollTop = 0;     // every page opens at the top
    const isFieldTab = App.boot.fieldTabs.some(t => t.key === key);
    $('#searchbar').style.display = isFieldTab ? '' : 'none';
    if (key === 'xml') Panels.xmlRefresh(true);
    if (key === 'attach') Panels.renderAttachments();
    if (key === 'recoil') Panels.recoilOpened();
}

function refreshAllRows() {
    for (const xml of Object.keys(App.rows)) App.rows[xml].refresh();
    refreshBadges();
}
App.refreshAllRows = refreshAllRows;
App.selectTab = selectTab;

/* ════════════════════════════════════════════════════════════
   SEARCH
   ════════════════════════════════════════════════════════════ */

function applySearch(q) {
    q = q.trim().toLowerCase();
    $('#search-clear').hidden = q === '';
    let firstHitTab = null;
    const hitsPerTab = {};

    for (const f of App.boot.fields) {
        const hit = q === '' ||
            f.label.toLowerCase().includes(q) ||
            f.xml.toLowerCase().includes(q) ||
            f.desc.toLowerCase().includes(q) ||
            f.sec.toLowerCase().includes(q);
        const ctrl = App.rows[f.xml];
        if (ctrl) ctrl.row.classList.toggle('hidden-by-search', !hit);
        if (hit) {
            hitsPerTab[f.tab] = (hitsPerTab[f.tab] || 0) + 1;
            if (!firstHitTab) firstHitTab = f.tab;
        }
    }
    // hide sections that have no visible rows
    $$('#content .field-section').forEach(sec => {
        const any = $$('.field-row', sec).some(r => !r.classList.contains('hidden-by-search'));
        sec.style.display = any ? '' : 'none';
    });
    // jump to a tab that has results
    if (q !== '' && firstHitTab && !(hitsPerTab[App.tab] > 0)) {
        selectTab(firstHitTab);
    }
}

$('#field-search').addEventListener('input', (e) => applySearch(e.target.value));
$('#search-clear').addEventListener('click', () => {
    $('#field-search').value = '';
    applySearch('');
});

/* ════════════════════════════════════════════════════════════
   XML GENERATION
   Two shapes of <Item type="CWeaponInfo"> from the value model:
     full   every catalog field (view / Export .meta / Copy)
     patch  ONLY the edited fields (Write & hot-load). The file is
            mounted as WEAPONINFO_FILE_PATCH, so this is exactly what
            the game applies on top of the vanilla weapon; untouched
            fields keep their real values instead of class defaults.
   ════════════════════════════════════════════════════════════ */

/* fallback only: Lua ships the real per-weapon fireType in the
   weapon descriptor (shared/weapons.lua knows the exceptions) */
const CLASS_FIRETYPE = {
    pistol: 'INSTANT_HIT', smg: 'INSTANT_HIT', rifle: 'INSTANT_HIT',
    mg: 'INSTANT_HIT', sniper: 'INSTANT_HIT', shotgun: 'INSTANT_HIT',
    heavy: 'PROJECTILE', thrown: 'PROJECTILE', melee: 'MELEE', misc: 'VOLUMETRIC_PARTICLE',
};

function xmlValueLine(f, indent) {
    const v = effectiveOf(f.xml);
    const name = f.xml.includes('.') ? f.xml.split('.').pop() : f.xml;
    const dirty = editedOf(f.xml) !== undefined;
    let inner;
    if (f.kind === 'float') {
        inner = `<${name} value="${typeof v === 'number' ? v.toFixed(6) : '0.000000'}" />`;
    } else if (f.kind === 'int') {
        inner = `<${name} value="${Math.round(v || 0)}" />`;
    } else if (f.kind === 'bool') {
        inner = `<${name} value="${v === true}" />`;
    } else if (f.kind === 'vec2') {
        const vv = v || { x: 0, y: 0 };
        inner = `<${name} x="${(+vv.x).toFixed(6)}" y="${(+vv.y).toFixed(6)}" />`;
    } else if (f.ref) {
        inner = `<${name} ref="${esc(v || '')}" />`;
    } else {
        inner = (v == null || v === '') ? `<${name} />` : `<${name}>${esc(v)}</${name}>`;
    }
    return { text: indent + inner, dirty };
}

/* returns [{text, dirty, comment}] lines; mode = 'full' | 'patch' */
function buildXmlLines(mode) {
    const w = App.weapon;
    if (!w) return [];
    const patch = mode === 'patch';
    const lines = [];
    const push = (text, dirty, comment) => lines.push({ text, dirty: !!dirty, comment: !!comment });
    const wanted = (f) => !patch || editedOf(f.xml) !== undefined;

    push('<Item type="CWeaponInfo">');
    push(`  <Name>${esc(w.name)}</Name>`);
    if (!patch) {
        push(`  <FireType>${w.fireType || CLASS_FIRETYPE[w.class] || 'INSTANT_HIT'}</FireType>`);
    }

    // group nested paths (Fx.*, Explosion.*) under their parent
    const nested = {};   // parent → [fields]
    const flat = [];
    for (const f of App.boot.fields) {
        if (!wanted(f)) continue;
        if (f.xml.includes('.')) {
            const parent = f.xml.split('.')[0];
            (nested[parent] = nested[parent] || []).push(f);
        } else {
            flat.push(f);
        }
    }

    for (const f of flat) {
        const line = xmlValueLine(f, '  ');
        push(line.text, line.dirty);
    }

    for (const parent of Object.keys(nested)) {
        push(`  <${parent}>`);
        for (const f of nested[parent]) {
            const line = xmlValueLine(f, '    ');
            push(line.text, line.dirty);
        }
        push(`  </${parent}>`);
    }

    // flags: the full string, but in patch mode only when edited
    const flagsDirty = App.flags[w.name] != null;
    if (!patch || flagsDirty) {
        push(`  <WeaponFlags>${esc(Panels.flagsString())}</WeaponFlags>`, flagsDirty);
    }

    push('</Item>');
    return lines;
}

App.buildXml = (mode) => buildXmlLines(mode).map(l => l.text).join('\n');
App.buildPatchXml = () => App.buildXml('patch');
App.buildXmlLines = buildXmlLines;

/* how many things the patch would carry (0 = nothing to write) */
App.patchFieldCount = () => {
    const w = App.weapon;
    if (!w) return 0;
    let n = 0;
    for (const f of App.boot.fields) if (editedOf(f.xml) !== undefined) n++;
    if (App.flags[w.name] != null) n++;
    return n;
};

/* ════════════════════════════════════════════════════════════
   RELOAD STASH
   "Write & hot-load" restarts the resource, and with it this page.
   The bench state is parked in localStorage right before, and on
   the next load the page asks Lua to reopen the lab and puts every
   edit back (minus the weapon that was just written: its edits are
   the meta now, so the fresh snapshot IS the new baseline).
   ════════════════════════════════════════════════════════════ */

const STASH_KEY = 'apex_weapons.reloadStash';
const STASH_TTL = 120000;

App.stashForReload = (writtenWeapon) => {
    try {
        localStorage.setItem(STASH_KEY, JSON.stringify({
            at: Date.now(),
            values: App.values,
            flags: App.flags,
            imported: App.imported,
            tab: App.tab,
            weapon: App.weapon ? App.weapon.name : null,
            written: writtenWeapon || null,
        }));
    } catch (_) { /* storage unavailable: the reload simply starts clean */ }
};

function peekStash() {
    try {
        const raw = localStorage.getItem(STASH_KEY);
        if (!raw) return null;
        const s = JSON.parse(raw);
        if (!s || typeof s.at !== 'number' || (Date.now() - s.at) > STASH_TTL) {
            localStorage.removeItem(STASH_KEY);
            return null;
        }
        return s;
    } catch (_) { return null; }
}

function takeStash() {
    const s = peekStash();
    try { localStorage.removeItem(STASH_KEY); } catch (_) { /* ignore */ }
    return s;
}

/* on page load: a fresh stash means we are the reloaded page */
(function reopenIfStashed() {
    if (!peekStash()) return;
    let tries = 0;
    const ask = () => {
        tries++;
        post('reopenAfterReload').then(res => {
            // the callback may not be registered yet on a fresh start
            if (!(res && res.ok) && tries < 6) setTimeout(ask, 800);
        });
    };
    setTimeout(ask, 500);
})();

/* ════════════════════════════════════════════════════════════
   WEAPON PICKER
   ════════════════════════════════════════════════════════════ */

async function pickWeapon(name, equip) {
    $('#picker').hidden = true;
    const res = await post('selectWeapon', { name, equip: equip !== false });
    if (res && res.ok) {
        App.handlers['weapon'](res.weapon);
        App.handlers['components']({ weapon: res.weapon.name, list: res.components || [] });
        return true;
    }
    return false;
}

function pickerItem(w, custom) {
    const btn = el('button', 'picker-item' + (App.weapon && App.weapon.name === w.name ? ' current' : ''));
    // weapon art straight out of ox_inventory's NUI files; a weapon it
    // has no image for just shows without one
    btn.innerHTML =
        `<img class="pi-img" src="nui://ox_inventory/web/images/${esc(w.name)}.png" onerror="this.style.visibility='hidden'">` +
        `<span class="pi-name">${esc(w.label)}</span>` +
        `<span class="pi-model">${esc(w.name.replace('WEAPON_', '').toLowerCase())}</span>` +
        (custom && App.imported[w.name] ? `<span class="pi-tag">${esc(App.L('pk_imported_tag', 'imported'))}</span>` : '');
    btn.addEventListener('click', () => pickWeapon(w.name, true));
    if (custom) {
        const x = el('span', 'pi-x', '&#x2715;');
        x.title = App.L('pk_remove', 'Remove from this list');
        x.addEventListener('click', (e) => {
            e.stopPropagation();
            App.forgetCustomWeapon(w.name);
            renderPicker($('#picker-search').value);
        });
        btn.appendChild(x);
    }
    return btn;
}

function renderPicker(filter) {
    const list = $('#picker-list');
    list.innerHTML = '';
    const q = (filter || '').trim().toLowerCase();
    const hit = (w) => q === '' || w.label.toLowerCase().includes(q) || w.name.toLowerCase().includes(q);

    // addon weapons first: they are the ones a tuner had to add by hand
    const custom = App.customList()
        .map(name => ({ name, label: name.replace(/^WEAPON_/, '').replace(/_/g, ' ') }))
        .filter(hit);
    if (custom.length) {
        const group = el('div', 'picker-group');
        group.appendChild(el('span', 'micro-label', esc(App.L('pk_custom_title', 'Custom weapons'))));
        for (const w of custom) group.appendChild(pickerItem(w, true));
        list.appendChild(group);
    }

    for (const cls of App.boot.classes) {
        const items = App.boot.weapons.filter(w => w.class === cls.key && hit(w));
        if (!items.length) continue;
        const group = el('div', 'picker-group');
        group.appendChild(el('span', 'micro-label', esc(cls.label)));
        for (const w of items) group.appendChild(pickerItem(w, false));
        list.appendChild(group);
    }
}

/* "Add by name": any addon weapon the server streams */
async function addCustomWeapon() {
    const input = $('#picker-custom');
    const name = App.normalizeWeaponName(input.value);
    if (!name) { App.toast(App.L('pk_bad_name', 'Weapon names look like WEAPON_MYGUN'), 'warning'); return; }
    input.value = '';
    App.rememberCustomWeapon(name);
    const ok = await pickWeapon(name, true);
    if (ok) App.toast(App.Lf('pk_added', '{w} is on the bench. Import its .meta from the XML tab to start from its real values', { w: name }), 'success');
}

$('#weapon-chip').addEventListener('click', () => {
    $('#picker').hidden = false;
    $('#picker-search').value = '';
    renderPicker('');
    $('#picker-search').focus();
});
$('#picker-close').addEventListener('click', () => { $('#picker').hidden = true; });
$('#picker-search').addEventListener('input', (e) => renderPicker(e.target.value));
$('#picker-add').addEventListener('click', addCustomWeapon);
$('#picker-custom').addEventListener('keydown', (e) => { if (e.key === 'Enter') addCustomWeapon(); });

/* ════════════════════════════════════════════════════════════
   TOPBAR ACTIONS
   ════════════════════════════════════════════════════════════ */

$('#btn-close').addEventListener('click', () => post('close'));
$('#wc-img').addEventListener('error', () => { $('#wc-img').hidden = true; });
$('#btn-equip').addEventListener('click', async () => {
    if (!App.weapon) return;
    const res = await post('selectWeapon', { name: App.weapon.name, equip: true });
    if (res && res.ok) App.toast(App.L('equipped', 'Equipped with ammo'), 'success');
});
$('#btn-ammo').addEventListener('click', () => {
    post('refillAmmo');
    App.toast(App.L('ammo_refilled', 'Ammo refilled'), 'success');
});

$('#btn-reset-weapon').addEventListener('click', () => {
    const w = App.weapon;
    if (!w) return;
    delete App.values[w.name];
    delete App.flags[w.name];
    post('clearLive', { weapon: w.name });
    refreshAllRows();
    Panels.renderFlags();
    Panels.xmlRefresh();
    App.toast(App.L('weapon_reset', 'Weapon reset to baseline'), 'success');
});

document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    if (Dropdown.closeAll()) return;
    if (!$('#prompt').hidden) { $('#prompt').hidden = true; return; }
    if (!$('#picker').hidden) { $('#picker').hidden = true; return; }
    post('close');
});

/* ════════════════════════════════════════════════════════════
   BOOT & WEAPON MESSAGES
   ════════════════════════════════════════════════════════════ */

let editorBuilt = false;

App.on('open', (payload) => {
    App.boot = payload;
    // fieldTabs ships from shared/fields.lua; derive from the field list
    // only if a stripped payload ever arrives without it
    if (!Array.isArray(App.boot.fieldTabs) || !App.boot.fieldTabs.length) {
        const seen = {};
        App.boot.fieldTabs = [];
        for (const f of payload.fields) {
            if (!seen[f.tab]) { seen[f.tab] = true; App.boot.fieldTabs.push({ key: f.tab, label: f.tab, icon: 'bolt' }); }
        }
    }
    App.caps = payload.caps || {};
    App.fieldsByXml = {};
    for (const f of payload.fields) App.fieldsByXml[f.xml] = f;
    App.overrides = (payload.server && payload.server.overrides) || {};
    App.presets = (payload.server && payload.server.presets) || [];
    App.recoil = (payload.server && payload.server.recoil) || {};

    applyI18n();
    if (!editorBuilt) {
        editorBuilt = true;
        loadCustomWeapons();
        buildEditor();
        Panels.init();
    }
    Panels.renderPresets();
    Panels.metaState((payload.server && payload.server.meta) || {});

    // back from a hot-load restart: put the bench state back
    const stash = takeStash();
    let wantTab = null;
    if (stash) {
        App.values = (stash.values && typeof stash.values === 'object') ? stash.values : {};
        App.flags = (stash.flags && typeof stash.flags === 'object') ? stash.flags : {};
        if (stash.imported && typeof stash.imported === 'object') App.imported = stash.imported;
        if (stash.written) {
            delete App.values[stash.written];
            delete App.flags[stash.written];
        }
        wantTab = stash.tab || null;
        App.toast(App.L('xml_restored', 'weapons.meta hot-loaded. Your edits were restored'), 'success');
    }

    App.open = true;
    $('#app').hidden = false;
    if (wantTab) selectTab(wantTab);
    else if (!App.tab) selectTab(App.boot.fieldTabs[0].key);
});

App.on('close', () => {
    App.open = false;
    $('#app').hidden = true;
    $('#picker').hidden = true;
    $('#prompt').hidden = true;
});

App.on('weapon', (w) => {
    App.weapon = w;
    // seed edited values from the server's live overrides once
    const ov = App.overrides[w.name];
    if (ov) {
        App.values[w.name] = App.values[w.name] || {};
        for (const xml of Object.keys(ov)) {
            if (App.values[w.name][xml] === undefined && ov[xml] && ov[xml].value != null) {
                App.values[w.name][xml] = ov[xml].value;
            }
        }
        delete App.overrides[w.name];   // seeded; live updates keep us fresh now
    }

    $('#wc-label').textContent = w.label;
    $('#wc-model').textContent = w.name.replace('WEAPON_', '').toLowerCase();
    // addon weapons: say so, and say when the game is not streaming it
    $('#wc-class').textContent = w.custom
        ? (w.class + (w.loaded === false ? ' · ' + App.L('pk_not_loaded', 'not loaded') : ' · addon'))
        : w.class;
    const img = $('#wc-img');
    img.hidden = false;
    img.src = `nui://ox_inventory/web/images/${w.name}.png`;
    refreshAllRows();
    Panels.renderFlags();
    Panels.renderTints();
    Panels.xmlRefresh();
    Panels.weaponChanged();
});

App.on('components', (p) => {
    if (!App.weapon || p.weapon !== App.weapon.name) return;
    App.components = p.list || [];
    Panels.renderAttachments();
});

/* another admin (or the server echo) changed a live value */
App.on('liveUpdate', (p) => {
    if (!App.weapon || p.weapon !== App.weapon.name) return;
    if (p.cleared) {
        delete App.values[App.weapon.name];
        refreshAllRows();
        Panels.xmlRefresh();
        return;
    }
    if (!p.field) return;
    if (p.entry && p.entry.value != null) {
        App.values[App.weapon.name] = App.values[App.weapon.name] || {};
        App.values[App.weapon.name][p.field] = p.entry.value;
    } else if (App.values[App.weapon.name]) {
        delete App.values[App.weapon.name][p.field];
    }
    const row = App.rows[p.field];
    if (row) row.refresh();
    refreshBadges();
    Panels.xmlRefresh();
});

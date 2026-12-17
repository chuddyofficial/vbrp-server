'use strict';
/* qb-management business console.
 * Every piece of dynamic text is placed with textContent/createTextNode (never innerHTML).
 * The server stays authoritative: this file only renders data and posts the same
 * { name, payload } envelope the previous UI used to https://<resource>/callback. */

const RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'qb-management';
const $ = (id) => document.getElementById(id);

const S = {
    org: null,            // { type, name }
    boot: null,           // result of openManagement
    con: null,            // result of consoleSummary
    tab: 'overview',
    token: 0,             // bumps on every view render so late replies are discarded
    range: 30,
    myClock: null,        // { inMs } while clocked in
    myCid: null,
    grades: null,         // [{ grade, name, isboss }] when known
    ui: { empSort: 'rank', empDir: -1, empQ: '', empFilter: 'all', txType: 'all', txLedger: 'all', txQ: '', invFilter: 'all', weekOffset: 0, perfQ: '' },
    searchEl: null,
    timers: [],
    modals: [],
    loading: false,
};

const LEDGER_LABEL = { checking: 'Checking', savings: 'Savings', petty_cash: 'Petty cash', payroll_reserve: 'Payroll reserve', emergency_fund: 'Emergency fund' };
const PERM_INFO = {
    hire: ['Hire', 'Recruit nearby players into the company.'],
    fire: ['Fire', 'Remove staff ranked below them.'],
    promote: ['Promote', 'Change grades up to their own.'],
    payroll: ['Payroll', 'Preview and run payroll.'],
    withdraw: ['Withdraw', 'Take money out and move it between ledgers.'],
    deposit: ['Deposit', 'Put cash into the company ledgers.'],
    edit_employees: ['Edit staff', 'Reviews, notes, warnings, awards.'],
    view_reports: ['View reports', 'Finance, hours and performance.'],
    inventory: ['Inventory', 'Stash, stock and purchase orders.'],
    invoices: ['Invoices', 'Send and cancel customer invoices.'],
    applications: ['Applications', 'Review and answer applicants.'],
    scheduling: ['Scheduling', 'Create shifts and approve leave.'],
    settings: ['Settings', 'Company name, colour, hours, Discord.'],
    announcements: ['Announcements', 'Broadcast to online staff.'],
};

/* ---------- DOM helpers ---------- */

function h(tag, props, ...kids) {
    const e = document.createElement(tag);
    if (props) {
        for (const k of Object.keys(props)) {
            const v = props[k];
            if (v === undefined || v === null || v === false) continue;
            if (k === 'class') e.className = v;
            else if (k === 'text') e.textContent = v;
            else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
            else if (k === 'value') e.value = v;
            else if (k === 'checked' || k === 'disabled' || k === 'selected') e[k] = !!v;
            else e.setAttribute(k, v === true ? '' : v);
        }
    }
    appendKids(e, kids);
    return e;
}
function appendKids(e, kids) {
    for (const kid of kids.flat(Infinity)) {
        if (kid === null || kid === undefined || kid === false) continue;
        e.appendChild(typeof kid === 'string' || typeof kid === 'number' ? document.createTextNode(String(kid)) : kid);
    }
}
function sv(tag, attrs, ...kids) {
    const e = document.createElementNS('http://www.w3.org/2000/svg', tag);
    if (attrs) for (const k of Object.keys(attrs)) { if (attrs[k] !== null && attrs[k] !== undefined) e.setAttribute(k, attrs[k]); }
    for (const kid of kids.flat()) { if (kid) e.appendChild(typeof kid === 'string' ? document.createTextNode(kid) : kid); }
    return e;
}
function clear(el) { while (el.firstChild) el.removeChild(el.firstChild); return el; }

/* ---------- formatting ---------- */

const MONEY = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 });
function money(n) { n = Number(n); return isNaN(n) ? '-' : MONEY.format(Math.round(n)); }
function moneySigned(n) { n = Math.round(Number(n) || 0); return (n > 0 ? '+' : '') + MONEY.format(n); }
function compact(n) {
    n = Number(n) || 0; const a = Math.abs(n); const s = n < 0 ? '-' : '';
    if (a >= 1e6) return s + '$' + (a / 1e6).toFixed(a >= 1e7 ? 0 : 1) + 'M';
    if (a >= 1e4) return s + '$' + Math.round(a / 1e3) + 'k';
    if (a >= 1e3) return s + '$' + (a / 1e3).toFixed(1) + 'k';
    return s + '$' + Math.round(a);
}
function num(n) { return Math.round(Number(n) || 0).toLocaleString('en-US'); }
function hours(sec) { const v = (Number(sec) || 0) / 3600; return (Math.round(v * 10) / 10).toFixed(1) + ' h'; }
function dur(sec) {
    sec = Math.max(0, Math.floor(Number(sec) || 0));
    const hh = Math.floor(sec / 3600), mm = Math.floor((sec % 3600) / 60);
    return hh > 0 ? hh + 'h ' + String(mm).padStart(2, '0') + 'm' : mm + 'm';
}
function clockStr(sec) {
    sec = Math.max(0, Math.floor(sec));
    return [Math.floor(sec / 3600), Math.floor((sec % 3600) / 60), sec % 60].map((x) => String(x).padStart(2, '0')).join(':');
}
function parseTs(v) {
    if (v === null || v === undefined || v === '') return null;
    if (typeof v === 'number') return v < 1e11 ? v * 1000 : v;
    const n = Number(v);
    if (!isNaN(n) && /^\d+(\.\d+)?$/.test(String(v))) return n < 1e11 ? n * 1000 : n;
    const d = Date.parse(String(v).replace(' ', 'T'));
    return isNaN(d) ? null : d;
}
function ago(ms) {
    ms = parseTs(ms); if (!ms) return '';
    const s = Math.max(0, Math.floor((Date.now() - ms) / 1000));
    if (s < 60) return 'just now';
    const m = Math.floor(s / 60); if (m < 60) return m + ' min ago';
    const hr = Math.floor(m / 60); if (hr < 48) return hr + ' h ago';
    return Math.floor(hr / 24) + ' d ago';
}
function dateTime(ms) {
    ms = parseTs(ms); if (!ms) return '-';
    return new Date(ms).toLocaleString('en-US', { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
}
function dateOnly(ms) {
    ms = parseTs(ms); if (!ms) return '-';
    return new Date(ms).toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
}
function pad2(n) { return String(n).padStart(2, '0'); }
function titleCase(s) { return String(s || '').split('_').map((w) => w ? w[0].toUpperCase() + w.slice(1) : '').join(' '); }
function initials(name) {
    const p = String(name || '?').trim().split(/\s+/);
    return ((p[0] || '?')[0] + (p.length > 1 ? p[p.length - 1][0] : '')).toUpperCase();
}
function arr(x) { return Array.isArray(x) ? x : []; }
function obj(x) { return x && typeof x === 'object' && !Array.isArray(x) ? x : {}; }
function safeColor(c) { return typeof c === 'string' && /^#[0-9a-fA-F]{3,8}$/.test(c) ? c : null; }
function safeUrl(u) { return typeof u === 'string' && /^https:\/\/[^\s"'<>]+$/i.test(u) ? u : null; }
function pctDelta(cur, prev) { if (!prev) return cur ? null : 0; return ((cur - prev) / prev) * 100; }

/* ---------- state helpers ---------- */

function can(p) { return !!S.boot && (S.boot.isBoss === true || obj(S.boot.permissions)[p] === true); }
function isShared() { return !!S.org && S.org.type === 'shared'; }
function isBoss() { return !!S.boot && S.boot.isBoss === true; }
function cfg() { return (S.con && S.con.config) || {}; }
function roster() { return arr(S.boot && S.boot.employees); }
function nameOf(cid) {
    if (!cid) return 'System';
    const e = roster().find((x) => x.citizenid === cid);
    if (e) return e.name;
    const n = S.con && obj(S.con.names)[cid];
    return n || cid;
}
function ctx(extra) { return Object.assign({ orgType: S.org.type, orgName: S.org.name }, extra || {}); }
function ledgerLabel(l) { return LEDGER_LABEL[l] || titleCase(l); }
function ledgerList() { return arr(cfg().ledgers).length ? cfg().ledgers : Object.keys(LEDGER_LABEL); }

/* ---------- transport ---------- */

async function post(name, body) {
    try {
        const r = await fetch('https://' + RES + '/' + name, {
            method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body || {}),
        });
        return await r.json();
    } catch (e) {
        return null;
    }
}
/* One server callback through the generic NUI bridge in client.lua. Returns the raw reply (or null). */
function server(name, payload) { return post('callback', { name, payload: payload || {} }); }
/* Same, with the org context added. */
function orgCall(name, extra) { return server(name, ctx(extra)); }

/* Mutating call: toasts the server's own message and resolves true on success. */
async function act(name, extra, noOrg) {
    const res = await (noOrg ? server(name, extra) : orgCall(name, extra));
    if (!res) { toast('The server did not answer.', 'error'); return false; }
    if (res.message) toast(res.message, res.success ? 'ok' : 'error');
    else if (!res.success) toast('That did not go through.', 'error');
    return res.success === true;
}

function toast(text, kind) {
    const t = h('div', { class: 'toast ' + (kind || ''), role: 'status', text: String(text) });
    $('toasts').appendChild(t);
    setTimeout(() => t.remove(), 4200);
}

/* ---------- modals ---------- */

function openModal(opts) {
    const root = $('modalRoot');
    const prevFocus = document.activeElement;
    const title = h('h2', { id: 'mt' + Date.now(), text: opts.title });
    const actions = h('div', { class: 'row end' });
    const box = h('div', { class: 'modal' + (opts.wide ? ' wide' : ''), role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': title.id },
        title, opts.lead ? h('p', { class: 'lead', text: opts.lead }) : null,
        opts.body ? h('div', { class: 'body' }, opts.body) : null, actions);
    const overlay = h('div', { class: 'modal-root', style: 'position:absolute;background:transparent' }, box);
    const m = { el: box, overlay, close() {
        const i = S.modals.indexOf(m); if (i >= 0) S.modals.splice(i, 1);
        overlay.remove();
        if (!S.modals.length) root.classList.add('hidden');
        if (prevFocus && prevFocus.focus && document.contains(prevFocus)) prevFocus.focus();
        if (opts.onClose) opts.onClose();
    } };
    for (const a of opts.actions || [{ label: 'Close' }]) {
        const b = h('button', { class: 'btn' + (a.kind ? ' btn-' + a.kind : ''), type: 'button', text: a.label });
        b.addEventListener('click', async () => {
            if (!a.run) return m.close();
            b.disabled = true;
            let keep = false;
            try { keep = (await a.run(m, b)) === false; } finally { if (document.contains(b)) b.disabled = false; }
            if (!keep) m.close();
        });
        actions.appendChild(b);
        if (a.primary) m.primary = b;
    }
    overlay.addEventListener('mousedown', (e) => { if (e.target === overlay) m.close(); });
    S.modals.push(m);
    root.appendChild(overlay);
    root.classList.remove('hidden');
    const first = box.querySelector('input:not([type=hidden]), select, textarea') || m.primary || box.querySelector('button');
    if (first) setTimeout(() => first.focus(), 20);
    return m;
}
function closeTopModal() { const m = S.modals[S.modals.length - 1]; if (m) { m.close(); return true; } return false; }
function closeAllModals() { while (S.modals.length) S.modals[S.modals.length - 1].close(); }

/* confirm: run() resolves false to keep the dialog open (e.g. validation), anything else closes it. */
function confirmAct(o) {
    return openModal({
        title: o.title, lead: o.lead, body: o.body, wide: o.wide,
        actions: [
            { label: o.cancelText || 'Cancel' },
            { label: o.confirmText || 'Confirm', kind: o.danger ? 'danger' : 'primary', primary: true, run: o.run },
        ],
    });
}

/* ---------- small components ---------- */

function field(label, input, hint) {
    return h('label', { class: 'field' }, h('span', { class: 'field-label', text: label }), input, hint ? h('span', { class: 'hint', text: hint }) : null);
}
function selectEl(options, value, props) {
    const s = h('select', props || {});
    for (const o of options) {
        const opt = h('option', { value: String(o[0]), text: o[1] });
        if (String(o[0]) === String(value)) opt.selected = true;
        s.appendChild(opt);
    }
    return s;
}
function segmented(options, value, onPick, label) {
    const wrap = h('div', { class: 'seg', role: 'group', 'aria-label': label || 'Filter' });
    for (const o of options) {
        const b = h('button', { type: 'button', 'aria-pressed': String(String(o[0]) === String(value)), text: o[1] });
        b.addEventListener('click', () => onPick(o[0]));
        wrap.appendChild(b);
    }
    return wrap;
}
function tabsEl(options, value, onPick) {
    const wrap = h('div', { class: 'tabs' });
    for (const o of options) {
        const b = h('button', { type: 'button', 'aria-pressed': String(o[0] === value), text: o[1] });
        b.addEventListener('click', () => onPick(o[0]));
        wrap.appendChild(b);
    }
    return wrap;
}
function searchBox(value, placeholder, onInput) {
    const i = h('input', { type: 'search', class: 'search', placeholder: placeholder + '   ( / )', value: value || '', 'aria-label': placeholder });
    i.addEventListener('input', () => onInput(i.value));
    S.searchEl = i;
    return i;
}
function tag(text, kind) { return h('span', { class: 'tag' + (kind ? ' ' + kind : ''), text }); }
function empty(title, sub) { return h('div', { class: 'empty' }, h('b', { text: title }), sub ? h('span', { text: sub }) : null); }
function notice(text, kind) { return h('div', { class: 'notice' + (kind ? ' ' + kind : ''), role: kind === 'bad' ? 'alert' : null, text }); }
function skeleton() {
    return h('div', { class: 'stack' },
        h('div', { class: 'grid cols-4' }, [1, 2, 3, 4].map(() => h('div', { class: 'skel', style: 'height:84px' }))),
        h('div', { class: 'skel', style: 'height:220px' }), h('div', { class: 'skel', style: 'height:120px' }));
}
function card(title, body, right, cls) {
    return h('section', { class: 'card' + (cls ? ' ' + cls : '') },
        title || right ? h('div', { class: 'card-head' }, title ? h('h2', { text: title }) : h('span'), right || null) : null, body);
}
function kpi(label, value, sub, extra) {
    return h('div', { class: 'card kpi' }, h('div', { class: 'lab', text: label }), h('div', { class: 'val', text: value }),
        sub ? h('div', { class: 'sub' }, sub) : null, extra || null);
}
function deltaEl(pct, goodWhenUp) {
    if (pct === null) return h('span', { class: 'delta flat', text: 'new' });
    const r = Math.round(pct);
    if (r === 0) return h('span', { class: 'delta flat', text: 'flat' });
    const up = r > 0;
    const good = goodWhenUp === false ? !up : up;
    return h('span', { class: 'delta ' + (good ? 'up' : 'down'), text: (up ? '+' : '') + r + '% vs prior' });
}
function who(name, extra) {
    return h('div', { class: 'who' }, h('span', { class: 'avatar', 'aria-hidden': 'true', text: initials(name) }), h('div', { class: 'nm' }, name, extra || null));
}
function meter(pct, cls) {
    return h('div', { class: 'meter' + (cls ? ' ' + cls : ''), role: 'presentation' }, h('span', { style: 'width:' + Math.max(0, Math.min(100, pct)) + '%' }));
}
function statusTag(s) {
    const map = { pending: 'warn', paid: 'ok', declined: 'bad', expired: 'bad', approved: 'ok', denied: 'bad', fulfilled: 'ok', rejected: 'bad', accepted: 'ok', interview: 'accent', scheduled: 'accent', swap_requested: 'warn', completed: 'ok', missed: 'bad' };
    return tag(titleCase(s), map[s] || '');
}

/* table builder: cols = [{ key, label, num, sort(fn row -> value), render(row) -> node|string }] */
function table(cols, rows, o) {
    o = o || {};
    const thead = h('tr');
    for (const c of cols) {
        const th = h('th', { class: (c.num ? 'num ' : '') + (c.sort && o.onSort ? 'sortable' : ''), scope: 'col', text: c.label });
        if (c.sort && o.onSort) {
            th.tabIndex = 0;
            if (o.sortKey === c.key) th.setAttribute('aria-sort', o.sortDir > 0 ? 'ascending' : 'descending');
            const go = () => o.onSort(c.key);
            th.addEventListener('click', go);
            th.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); go(); } });
        }
        thead.appendChild(th);
    }
    const tbody = h('tbody');
    for (const r of rows) {
        const tr = h('tr');
        for (const c of cols) {
            const v = c.render ? c.render(r) : r[c.key];
            tr.appendChild(h('td', { class: (c.num ? 'num ' : '') + (c.actions ? 'actions' : '') }, v === null || v === undefined ? '' : v));
        }
        tbody.appendChild(tr);
    }
    return h('div', { class: 'table-wrap' }, h('table', null, h('thead', null, thead), tbody));
}
function sortRows(rows, cols, key, dir) {
    const c = cols.find((x) => x.key === key);
    if (!c || !c.sort) return rows;
    return rows.slice().sort((a, b) => {
        const x = c.sort(a), y = c.sort(b);
        if (typeof x === 'string' || typeof y === 'string') return String(x).localeCompare(String(y)) * dir;
        return ((x || 0) - (y || 0)) * dir;
    });
}

/* ---------- charts ---------- */

function addDays(iso, n) {
    const d = new Date(iso + 'T00:00:00Z');
    d.setUTCDate(d.getUTCDate() + n);
    return d.toISOString().slice(0, 10);
}
function todayIso() {
    if (S.con && S.con.today) return S.con.today;
    const d = new Date();
    return d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
}
/* Daily figures from consoleSummary.flows. Amounts are stored signed; income = deposits and paid
 * invoices, spend = payroll, withdrawals and purchases (transfers net to zero and are ignored). */
function flowSeries(n, offset) {
    const end = addDays(todayIso(), -(offset || 0));
    const days = [];
    const byDay = {};
    for (let i = n - 1; i >= 0; i--) { const d = addDays(end, -i); const o = { day: d, income: 0, payroll: 0, other: 0, net: 0 }; days.push(o); byDay[d] = o; }
    for (const r of arr(S.con && S.con.flows)) {
        const o = byDay[r.day]; if (!o) continue;
        const t = Number(r.total) || 0;
        if (r.ledger_name === 'checking') o.net += t;
        if (r.type === 'deposit' || r.type === 'invoice') o.income += Math.max(0, t);
        else if (r.type === 'payroll') o.payroll += Math.abs(t);
        else if (r.type === 'withdraw' || r.type === 'purchase') o.other += Math.abs(t);
    }
    return days;
}
function sumOf(days, k) { return days.reduce((a, d) => a + d[k], 0); }
function balanceSeries(days) {
    const out = new Array(days.length);
    let bal = Number(S.con && S.con.ledgers && S.con.ledgers.checking) || 0;
    for (let i = days.length - 1; i >= 0; i--) { out[i] = bal; bal -= days[i].net; }
    return out;
}
function spark(values) {
    const w = 100, hgt = 26;
    const svg = sv('svg', { viewBox: '0 0 ' + w + ' ' + hgt, preserveAspectRatio: 'none', class: 'spark', 'aria-hidden': 'true' });
    if (values.length < 2) return svg;
    const min = Math.min(...values), max = Math.max(...values), span = max - min || 1;
    const pts = values.map((v, i) => [(i / (values.length - 1)) * w, hgt - 3 - ((v - min) / span) * (hgt - 6)]);
    svg.appendChild(sv('path', { d: 'M' + pts.map((p) => p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join(' L'), fill: 'none', stroke: '#d99a3a', 'stroke-width': '1.6', 'vector-effect': 'non-scaling-stroke', 'stroke-linejoin': 'round' }));
    return svg;
}
/* Mirrored cash-flow bars: income above the zero line, payroll + other spend below it. */
function flowChart(days, readout) {
    const W = 760, H = 210, L = 46, R = 8, T = 10, B = 22;
    const svg = sv('svg', { viewBox: '0 0 ' + W + ' ' + H, class: 'chart', role: 'img', 'aria-label': 'Daily income and spending' });
    const maxUp = Math.max(1, ...days.map((d) => d.income));
    const maxDown = Math.max(1, ...days.map((d) => d.payroll + d.other));
    const scale = (H - T - B) / (maxUp + maxDown);
    const zero = T + maxUp * scale;
    const slot = (W - L - R) / days.length, bw = Math.max(2, slot * 0.62);
    svg.appendChild(sv('line', { x1: L, x2: W - R, y1: T, y2: T, class: 'grid-l' }));
    svg.appendChild(sv('line', { x1: L, x2: W - R, y1: H - B, y2: H - B, class: 'grid-l' }));
    svg.appendChild(sv('line', { x1: L, x2: W - R, y1: zero, y2: zero, class: 'zero' }));
    svg.appendChild(sv('text', { x: L - 6, y: T + 9, 'text-anchor': 'end' }, compact(maxUp)));
    svg.appendChild(sv('text', { x: L - 6, y: H - B - 2, 'text-anchor': 'end' }, '-' + compact(maxDown)));
    const step = Math.max(1, Math.ceil(days.length / 8));
    days.forEach((d, i) => {
        const x = L + i * slot + (slot - bw) / 2;
        if (d.income > 0) svg.appendChild(sv('rect', { x, y: zero - d.income * scale, width: bw, height: d.income * scale, fill: '#d99a3a', rx: 1.5 }));
        const ph = d.payroll * scale, oh = d.other * scale;
        if (ph > 0) svg.appendChild(sv('rect', { x, y: zero, width: bw, height: ph, fill: '#8da2c0', rx: 1.5 }));
        if (oh > 0) svg.appendChild(sv('rect', { x, y: zero + ph, width: bw, height: oh, fill: 'rgba(255,255,255,0.3)', rx: 1.5 }));
        if ((days.length - 1 - i) % step === 0) svg.appendChild(sv('text', { x: x + bw / 2, y: H - 6, 'text-anchor': 'middle' }, d.day.slice(5)));
        const hit = sv('rect', { x: L + i * slot, y: T, width: slot, height: H - T - B, fill: 'transparent', tabindex: '-1' });
        hit.addEventListener('mouseenter', () => { readout.textContent = d.day + '   income ' + money(d.income) + '   payroll ' + money(d.payroll) + '   other spend ' + money(d.other); });
        svg.appendChild(hit);
    });
    svg.addEventListener('mouseleave', () => { readout.textContent = ''; });
    return svg;
}

/* ---------- data loading ---------- */

let lastLoad = 0;
async function loadBoot() {
    const res = await orgCall('openManagement');
    if (!res || !res.business) return false;
    S.boot = res;
    return true;
}
async function loadConsole() {
    let res = await orgCall('consoleSummary');
    if (!res) { await new Promise((r) => setTimeout(r, 900)); res = await orgCall('consoleSummary'); }
    if (res) S.con = res;
    return S.con;
}
async function loadMyClock() {
    if (isShared() || cfg().timeclockEnabled === false) { S.myClock = null; return; }
    const res = await orgCall('getTimeclockStatus');
    if (res && typeof res === 'object') {
        S.myClock = { inMs: parseTs(res.clock_in) || Date.now() };
        if (res.citizenid) S.myCid = res.citizenid;
    } else {
        S.myClock = null;
    }
}
async function loadAll(force) {
    if (!force && Date.now() - lastLoad < 15000 && S.boot) return true;
    const ok = await loadBoot();
    if (!ok) return false;
    await loadConsole();
    await loadMyClock();
    lastLoad = Date.now();
    return true;
}
async function reloadAll() {
    lastLoad = 0;
    const ok = await loadAll(true);
    if (!ok) { accessLost(); return; }
    renderChrome();
    renderView();
}
function accessLost() {
    toast('You no longer have access to this organisation.', 'error');
    closeConsole();
}

/* ---------- shell ---------- */

const TAB_ORDER = [
    ['Run', ['overview', 'employees', 'timeclock', 'schedule']],
    ['Money', ['payroll', 'finance', 'invoices']],
    ['Operations', ['inventory', 'applications', 'performance', 'announcements']],
    ['Admin', ['permissions', 'settings']],
    ['Me', ['mydesk']],
];
const TAB_META = {
    overview: ['Overview', 'Company health at a glance'],
    employees: ['People', 'Roster, grades and who is working'],
    timeclock: ['Time clock', 'Shifts, hours and attendance'],
    schedule: ['Schedule', 'Weekly shifts and leave'],
    payroll: ['Payroll', 'What is owed, what was paid'],
    finance: ['Finance', 'Ledgers, deposits and the transaction trail'],
    invoices: ['Invoices', 'Bills sent to customers'],
    inventory: ['Inventory', 'Stash, stock levels and purchase orders'],
    applications: ['Applications', 'Hiring pipeline'],
    performance: ['Performance', 'Reviews, warnings and awards'],
    announcements: ['Announcements', 'Broadcast to your staff'],
    permissions: ['Permissions', 'What each grade is allowed to do'],
    settings: ['Settings', 'Identity, hours and integrations'],
    mydesk: ['My desk', 'Your invoices, shifts, leave and pay slips'],
};
function tabAllowed(k) {
    const sh = isShared();
    switch (k) {
        case 'overview': case 'employees': return true;
        case 'timeclock': return !sh && cfg().timeclockEnabled !== false;
        case 'schedule': return !sh;
        case 'payroll': return !sh && can('payroll');
        case 'finance': return can('view_reports');
        case 'invoices': return can('invoices');
        case 'inventory': return !sh && can('inventory');
        case 'applications': return !sh && can('applications') && cfg().applicationsEnabled !== false;
        case 'performance': return !sh && (can('view_reports') || can('edit_employees'));
        case 'announcements': return !sh;
        case 'permissions': return isBoss();
        case 'settings': return isBoss() || can('settings');
        case 'mydesk': return !sh;
        default: return false;
    }
}
function visibleTabs() { const out = []; for (const [, keys] of TAB_ORDER) for (const k of keys) if (tabAllowed(k)) out.push(k); return out; }
function tabLabel(k) { return k === 'employees' && isShared() ? 'Members' : TAB_META[k][0]; }
function tabBadge(k) {
    const c = S.con; if (!c) return 0;
    if (k === 'applications') { const p = arr(c.applicationStats).find((x) => x.status === 'pending'); return p ? Number(p.n) : 0; }
    if (k === 'invoices') return 0;
    if (k === 'schedule') return Number(c.pendingLeave) || 0;
    if (k === 'inventory') return Number(c.pendingPurchases) || 0;
    return 0;
}

function renderChrome() {
    const b = S.boot.business;
    const color = safeColor(b.color) || '#d99a3a';
    document.documentElement.style.setProperty('--brand', color);
    const mark = clear($('brandMark'));
    const logo = safeUrl(b.logo_url);
    if (logo) {
        const img = h('img', { src: logo, alt: '', referrerpolicy: 'no-referrer' });
        img.addEventListener('error', () => { clear(mark); mark.textContent = initials(b.label); });
        mark.appendChild(img);
    } else mark.textContent = initials(b.label);
    $('brandName').textContent = b.label || S.org.name;
    const kind = isShared() ? 'Shared account' : (S.org.type === 'gang' ? 'Gang' : 'Company');
    $('brandSub').textContent = kind + (isBoss() ? ' - Owner' : ' - Staff');

    const nav = clear($('nav'));
    let n = 0;
    for (const [group, keys] of TAB_ORDER) {
        const ks = keys.filter(tabAllowed);
        if (!ks.length) continue;
        nav.appendChild(h('div', { class: 'nav-group', text: group }));
        for (const k of ks) {
            n++;
            const badge = tabBadge(k);
            const btn = h('button', { type: 'button', 'data-tab': k, 'aria-current': k === S.tab ? 'page' : null },
                h('span', { class: 'lbl', text: tabLabel(k) }), badge ? h('span', { class: 'cnt', text: String(badge) }) : null, n <= 9 ? h('kbd', { text: String(n) }) : null);
            btn.addEventListener('click', () => go(k));
            nav.appendChild(btn);
        }
    }

    const meta = TAB_META[S.tab] || ['', ''];
    $('topEyebrow').textContent = (b.label || S.org.name) + ' / ' + (isShared() ? 'Shared account' : 'Boss console');
    $('topTitle').textContent = tabLabel(S.tab);
    $('topSub').textContent = meta[1];

    const chips = clear($('topChips'));
    const led = S.con && S.con.ledgers;
    if (led) chips.appendChild(h('span', { class: 'chip' }, 'Checking ', h('b', { text: money(led.checking) })));
    const st = S.boot.stats || {};
    if (!isShared()) {
        const onClock = S.con && S.con.people ? arr(S.con.people.onClock).length : null;
        chips.appendChild(h('span', { class: 'chip' }, onClock !== null ? 'On clock ' : 'Online ', h('b', { text: (onClock !== null ? onClock : (st.employeesOnline || 0)) + ' / ' + (st.employeesTotal || roster().length) })));
    }
    renderFoot();
}

let clockTimer = null;
function renderFoot() {
    const foot = clear($('sideFoot'));
    if (clockTimer) { clearInterval(clockTimer); clockTimer = null; }
    if (isShared() || cfg().timeclockEnabled === false) return;
    const t = h('div', { class: 't mono', text: S.myClock ? clockStr((Date.now() - S.myClock.inMs) / 1000) : '--:--:--' });
    const s = h('div', { class: 's', text: S.myClock ? 'On the clock since ' + new Date(S.myClock.inMs).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' }) : 'Off the clock' });
    const btn = h('button', { class: 'btn ' + (S.myClock ? 'btn-danger' : 'btn-primary'), type: 'button', text: S.myClock ? 'Clock out' : 'Clock in' });
    btn.addEventListener('click', toggleClock);
    foot.appendChild(h('div', { class: 'clock-card' }, t, s));
    foot.appendChild(btn);
    if (S.myClock) clockTimer = setInterval(() => { if (document.contains(t)) t.textContent = clockStr((Date.now() - S.myClock.inMs) / 1000); }, 1000);
}
async function toggleClock() {
    const ok = await act(S.myClock ? 'clockOut' : 'clockIn');
    if (ok) { await loadMyClock(); if (S.con) await loadConsole(); lastLoad = Date.now(); renderChrome(); if (S.tab === 'timeclock' || S.tab === 'overview') renderView(); }
}

function go(tab) {
    if (!tabAllowed(tab)) return;
    S.tab = tab;
    S.searchEl = null;
    renderChrome();
    renderView();
}

const VIEWS = {};
async function renderView() {
    const tok = ++S.token;
    S.searchEl = null;
    const root = clear($('view'));
    root.appendChild(skeleton());
    let node;
    try {
        if (!(await loadAll(false))) { if (tok === S.token) accessLost(); return; }
        if (tok !== S.token) return;
        if (!tabAllowed(S.tab)) S.tab = 'overview';
        const fn = VIEWS[S.tab];
        node = await fn(tok);
    } catch (e) {
        node = notice('This section could not be drawn: ' + (e && e.message ? e.message : 'unknown error'), 'bad');
    }
    if (tok !== S.token || !node) return;
    clear(root);
    node.classList.add('view-in');
    root.appendChild(node);
    root.scrollTop = 0;
}

/* ---------- overview ---------- */

function bold(t) { return h('b', { text: t }); }

VIEWS.overview = async function (tok) {
    const st = S.boot.stats || {};
    const con = S.con || {};
    const reports = !!con.ledgers;
    const wantPayroll = !isShared() && can('payroll');
    const preview = wantPayroll ? arr(await orgCall('getPayrollPreview')) : [];
    if (tok !== S.token) return null;
    const due = preview.reduce((a, r) => a + (Number(r.total) || 0), 0);
    const checking = reports ? Number(con.ledgers.checking) || 0 : Number(st.balance) || 0;
    const pendInv = arr(con.invoiceStats).find((x) => x.status === 'pending');
    const pendApp = arr(con.applicationStats).find((x) => x.status === 'pending');
    const onClock = con.people ? arr(con.people.onClock) : null;
    const total = roster().length || st.employeesTotal || 0;

    const days = reports ? flowSeries(S.range, 0) : [];
    const spend7 = reports ? flowSeries(7, 0) : [];
    const spendPrev7 = reports ? flowSeries(7, 7) : [];
    const spendNow = sumOf(spend7, 'payroll') + sumOf(spend7, 'other');
    const spendPrev = sumOf(spendPrev7, 'payroll') + sumOf(spendPrev7, 'other');

    /* attention list */
    const attn = [];
    if (due > 0) attn.push({ tab: 'payroll', tone: due > checking ? 'bad' : '', text: 'Payroll due: ' + money(due) + ' for ' + preview.length + (preview.length === 1 ? ' employee' : ' employees') + (due > checking ? ' (checking is short by ' + money(due - checking) + ')' : '') });
    if (pendInv && Number(pendInv.n) > 0) attn.push({ tab: 'invoices', text: pendInv.n + ' open ' + (Number(pendInv.n) === 1 ? 'invoice' : 'invoices') + ' worth ' + money(pendInv.total) });
    if (pendApp && Number(pendApp.n) > 0) attn.push({ tab: 'applications', text: pendApp.n + ' new ' + (Number(pendApp.n) === 1 ? 'application' : 'applications') + ' waiting' });
    if (Number(con.pendingLeave) > 0) attn.push({ tab: 'schedule', text: con.pendingLeave + ' leave ' + (Number(con.pendingLeave) === 1 ? 'request' : 'requests') + ' to answer' });
    if (Number(con.pendingPurchases) > 0) attn.push({ tab: 'inventory', text: con.pendingPurchases + ' purchase ' + (Number(con.pendingPurchases) === 1 ? 'order' : 'orders') + ' to approve' });
    if (reports && spendNow > 0) {
        const perDay = spendNow / 7, runway = Math.floor(checking / perDay);
        if (runway < 14) attn.push({ tab: 'finance', tone: runway < 5 ? 'bad' : '', text: 'Checking covers about ' + runway + (runway === 1 ? ' day' : ' days') + ' at the last 7 days of spending' });
    }

    /* brief */
    const brief = [];
    if (reports) brief.push('Checking holds ', bold(money(checking)), '. ');
    if (!isShared()) brief.push(bold(String(onClock ? onClock.length : (st.employeesOnline || 0))), ' of ', bold(String(total)), onClock ? ' staff are on the clock' : ' staff are online', '. ');
    else brief.push(bold(String(total)), ' members share this account. ');
    if (due > 0) brief.push('Payroll of ', bold(money(due)), ' is due. ');
    const briefEl = h('div', { class: 'brief' }, h('span', { class: 'mark' }), h('div', null, h('p', null, brief), h('small', { text: S.boot.business.description || 'Daily brief, computed from live ledger and time clock data.' })));

    /* KPIs */
    const kpis = h('div', { class: 'grid ' + (reports ? 'cols-5' : 'cols-4') });
    if (reports) {
        const bal = balanceSeries(flowSeries(30, 0));
        const net30 = sumOf(flowSeries(30, 0), 'net');
        kpis.appendChild(kpi('Checking', money(checking), h('span', { class: 'delta ' + (net30 >= 0 ? 'up' : 'down'), text: moneySigned(net30) + ' in 30d' }), spark(bal)));
        const inNow = sumOf(spend7, 'income'), inPrev = sumOf(spendPrev7, 'income');
        kpis.appendChild(kpi('Income, 7 days', money(inNow), deltaEl(pctDelta(inNow, inPrev), true), spark(spend7.map((d) => d.income))));
        kpis.appendChild(kpi('Spend, 7 days', money(spendNow), deltaEl(pctDelta(spendNow, spendPrev), false), spark(spend7.map((d) => d.payroll + d.other))));
    }
    if (!isShared()) kpis.appendChild(kpi('On the clock', (onClock ? onClock.length : (st.employeesOnline || 0)) + ' / ' + total, (st.employeesOnline || 0) + ' online in city'));
    else kpis.appendChild(kpi('Members', String(total), (st.employeesOnline || 0) + ' online'));
    if (can('invoices')) kpis.appendChild(kpi('Open invoices', pendInv ? String(pendInv.n) : '0', pendInv ? money(pendInv.total) + ' outstanding' : 'Nothing outstanding'));
    else if (!isShared()) kpis.appendChild(kpi('Company rating', Number(S.boot.business.rating || 5).toFixed(1) + ' / 5', 'From staff reviews'));

    /* chart */
    let chartCard = null;
    if (reports) {
        const body = h('div');
        const draw = () => {
            clear(body);
            const ds = flowSeries(S.range, 0);
            const readout = h('div', { class: 'readout' });
            body.appendChild(h('div', { class: 'legend', style: 'margin-bottom:8px' },
                h('span', null, h('i', { style: 'background:#d99a3a' }), 'Income ', bold(money(sumOf(ds, 'income')))),
                h('span', null, h('i', { style: 'background:#8da2c0' }), 'Payroll ', bold(money(sumOf(ds, 'payroll')))),
                h('span', null, h('i', { style: 'background:rgba(255,255,255,0.3)' }), 'Other spend ', bold(money(sumOf(ds, 'other')))),
                h('span', null, 'Net ', bold(moneySigned(sumOf(ds, 'income') - sumOf(ds, 'payroll') - sumOf(ds, 'other'))))));
            body.appendChild(flowChart(ds, readout));
            body.appendChild(readout);
        };
        draw();
        const seg = segmented([[7, '7 days'], [30, '30 days']], S.range, (v) => { S.range = v; renderView(); }, 'Chart range');
        chartCard = card('Cash flow', body, seg);
    }

    /* attention */
    const attnList = h('div', { class: 'list' });
    if (!attn.length) attnList.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text muted', text: 'Nothing needs you right now.' })));
    for (const a of attn) {
        const b = h('button', { class: 'list-item', type: 'button' }, h('span', { class: 'text' + (a.tone === 'bad' ? ' neg' : ''), text: a.text }), h('span', { class: 'when', text: 'Open' }));
        b.addEventListener('click', () => go(a.tab));
        attnList.appendChild(b);
    }
    const attnCard = card('Needs attention', attnList);

    const top = chartCard ? h('div', { class: 'grid cols-21 mt' }, chartCard, attnCard) : h('div', { class: 'mt' }, attnCard);

    /* breakdown */
    const flows = days.length ? arr(con.flows).filter((r) => days.some((d) => d.day === r.day)) : [];
    const byType = (t) => flows.filter((r) => r.type === t).reduce((a, r) => a + Math.abs(Number(r.total) || 0), 0);
    const mk = (title, items) => {
        const tot = items.reduce((a, i) => a + i[1], 0) || 1;
        return card(title, h('div', null, items.map((i) => h('div', { class: 'hbar' }, h('span', { class: 'nm', text: i[0] }), meter((i[1] / tot) * 100, i[2]), h('span', { class: 'num tnum', text: money(i[1]) })))));
    };
    const lower = h('div', { class: 'grid cols-3 mt' });
    if (reports) lower.appendChild(h('div', { class: 'stack' },
        mk('Money in, ' + S.range + 'd', [['Deposits', byType('deposit')], ['Invoices paid', byType('invoice')]]),
        mk('Money out, ' + S.range + 'd', [['Payroll', byType('payroll'), 'slate'], ['Withdrawals', byType('withdraw'), 'slate'], ['Supplies', byType('purchase'), 'slate']])));
    /* on the clock */
    if (onClock) {
        const list = h('div', { class: 'list' });
        if (!onClock.length) list.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text muted', text: 'Nobody is clocked in.' })));
        for (const c of onClock) list.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text' }, h('span', { class: 'dot on' }), nameOf(c.citizenid)), h('span', { class: 'when', text: dur((Date.now() - Number(c.in_ms)) / 1000) })));
        lower.appendChild(card('On the clock now', list));
    } else lower.appendChild(card('Staff', h('div', { class: 'list' }, roster().slice(0, 8).map((e) => h('div', { class: 'list-item' }, h('span', { class: 'text' }, h('span', { class: 'dot' + (e.online ? ' on' : '') }), e.name), h('span', { class: 'when', text: e.gradeName }))))));
    /* activity */
    const acts = arr(S.boot.recentActivity);
    const al = h('div', { class: 'list' });
    if (!acts.length) al.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text muted', text: 'No activity recorded yet.' })));
    for (const a of acts) al.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text', text: a.message }), h('span', { class: 'when', text: ago(a.created_ms) })));
    lower.appendChild(card('Recent activity', al));
    if (!reports) lower.appendChild(card('Quick links', h('div', { class: 'stack-sm' }, visibleTabs().filter((k) => k !== 'overview').slice(0, 5).map((k) => { const b = h('button', { class: 'btn', type: 'button', text: tabLabel(k) }); b.addEventListener('click', () => go(k)); return b; }))));

    return h('div', null, briefEl, kpis, top, lower);
};

/* ---------- people ---------- */

function peopleModel() {
    const con = S.con || {};
    const hoursBy = {}; for (const r of arr(con.people && con.people.hours)) hoursBy[r.citizenid] = r;
    const clockBy = {}; for (const r of arr(con.people && con.people.onClock)) clockBy[r.citizenid] = Number(r.in_ms);
    const scoreBy = {}; for (const r of arr(con.performance && con.performance.scores)) scoreBy[r.citizenid] = r;
    const warnBy = {}; for (const r of arr(con.performance && con.performance.warnings)) warnBy[r.citizenid] = Number(r.n);
    const awardBy = {}; for (const r of arr(con.performance && con.performance.achievements)) awardBy[r.citizenid] = Number(r.n);
    return roster().map((e) => {
        const hr = hoursBy[e.citizenid] || {};
        const sc = scoreBy[e.citizenid];
        return {
            e, week: Number(hr.week) || 0, prev: Number(hr.prev_week) || 0, total: Number(hr.total) || 0, today: Number(hr.today) || 0,
            clockIn: clockBy[e.citizenid] || null, score: sc ? Number(sc.score) : null, reviews: sc ? Number(sc.reviews) : 0,
            warns: warnBy[e.citizenid] || 0, awards: awardBy[e.citizenid] || 0,
        };
    });
}
function gradeOptions(max) {
    const names = {};
    for (const p of arr(S.con && S.con.payTable)) names[p.grade] = p.name;
    for (const g of arr(S.grades)) names[g.grade] = g.name;
    for (const e of roster()) if (names[e.grade] === undefined) names[e.grade] = e.gradeName;
    const out = [];
    for (let g = 0; g <= max; g++) out.push([g, 'Grade ' + g + (names[g] ? ' - ' + names[g] : '')]);
    return out;
}
function scoreBadge(score, reviews) {
    if (score === null || !reviews) return h('span', { class: 'faint', text: 'No reviews' });
    const kind = score >= 4 ? 'ok' : score >= 3 ? '' : 'bad';
    return h('span', { class: 'score' }, h('b', { text: score.toFixed(1) }), meter((score / 5) * 100, kind === 'ok' ? 'ok' : ''), h('span', { class: 'faint', text: '(' + reviews + ')' }));
}

VIEWS.employees = async function () {
    return isShared() ? membersView() : staffView();
};

function staffView() {
    const root = h('div');
    const myGrade = Number(S.boot.grade) || 0;
    const hasHours = !!(S.con && S.con.people);
    const hasPerf = !!(S.con && S.con.performance);
    const model = peopleModel();
    const holder = h('div');

    const cols = [
        { key: 'name', label: 'Employee', sort: (r) => r.e.name.toLowerCase(), render: (r) => who(r.e.name, null) },
        { key: 'rank', label: 'Grade', sort: (r) => r.e.grade, render: (r) => h('span', { class: 'row', style: 'gap:6px' }, tag(r.e.gradeName || ('Grade ' + r.e.grade)), r.e.isboss ? tag('Boss', 'boss') : null) },
        { key: 'duty', label: 'Status', sort: (r) => (r.clockIn ? 2 : r.e.online ? 1 : 0), render: (r) => r.clockIn ? tag('On clock ' + dur((Date.now() - r.clockIn) / 1000), 'ok') : r.e.online ? tag('Online') : h('span', { class: 'faint', text: 'Offline' }) },
    ];
    if (hasHours) {
        cols.push({ key: 'week', label: 'Week', num: true, sort: (r) => r.week, render: (r) => hours(r.week) });
        cols.push({ key: 'total', label: 'All time', num: true, sort: (r) => r.total, render: (r) => hours(r.total) });
    }
    if (hasPerf) {
        cols.push({ key: 'score', label: 'Performance', sort: (r) => (r.score === null ? -1 : r.score), render: (r) => scoreBadge(r.score, r.reviews) });
        cols.push({ key: 'warns', label: 'Flags', num: true, sort: (r) => r.warns, render: (r) => r.warns ? tag(r.warns + (r.warns === 1 ? ' warning' : ' warnings'), 'bad') : h('span', { class: 'faint', text: '-' }) });
    }
    cols.push({ key: 'act', label: '', actions: true, render: (r) => {
        const box = h('span');
        if (can('edit_employees') || (S.myCid && r.e.citizenid === S.myCid)) { const b = h('button', { class: 'btn btn-sm', type: 'button', text: 'Profile' }); b.addEventListener('click', () => openProfile(r.e.citizenid)); box.appendChild(b); }
        if (can('promote') && r.e.grade < myGrade) { const b = h('button', { class: 'btn btn-sm', type: 'button', text: 'Grade' }); b.addEventListener('click', () => gradeModal(r.e)); box.appendChild(b); }
        if (can('fire') && r.e.grade < myGrade) { const b = h('button', { class: 'btn btn-sm btn-danger', type: 'button', text: 'Fire' }); b.addEventListener('click', () => fireModal(r.e)); box.appendChild(b); }
        return box;
    } });

    const draw = () => {
        clear(holder);
        const q = S.ui.empQ.trim().toLowerCase();
        let rows = model.filter((r) => (!q || r.e.name.toLowerCase().includes(q) || (r.e.gradeName || '').toLowerCase().includes(q))
            && (S.ui.empFilter === 'all' || (S.ui.empFilter === 'online' && r.e.online) || (S.ui.empFilter === 'clock' && r.clockIn)));
        rows = sortRows(rows, cols, S.ui.empSort, S.ui.empDir);
        if (!rows.length) { holder.appendChild(empty(roster().length ? 'No one matches that filter' : 'No employees yet', roster().length ? 'Clear the search or switch the filter.' : 'Hire someone nearby to get started.')); return; }
        holder.appendChild(table(cols, rows, { sortKey: S.ui.empSort, sortDir: S.ui.empDir, onSort: (k) => { S.ui.empDir = S.ui.empSort === k ? -S.ui.empDir : (k === 'name' ? 1 : -1); S.ui.empSort = k; draw(); } }));
    };

    const bar = h('div', { class: 'toolbar' },
        searchBox(S.ui.empQ, 'Search employees', (v) => { S.ui.empQ = v; draw(); }),
        segmented([['all', 'All'], ['online', 'Online'], ['clock', 'On clock']], S.ui.empFilter, (v) => { S.ui.empFilter = v; renderView(); }, 'Status filter'),
        h('span', { class: 'grow' }),
        h('span', { class: 'chip' }, 'Headcount ', h('b', { text: String(roster().length) })));
    if (can('hire')) { const b = h('button', { class: 'btn btn-primary', type: 'button', text: 'Hire nearby player' }); b.addEventListener('click', hireModal); bar.appendChild(b); }
    root.appendChild(bar);
    draw();
    root.appendChild(holder);
    if (hasHours) {
        const wk = model.reduce((a, r) => a + r.week, 0), pv = model.reduce((a, r) => a + r.prev, 0);
        root.appendChild(h('div', { class: 'row mt muted' }, 'Crew hours this week ', bold(hours(wk)), deltaEl(pctDelta(wk, pv), true)));
    }
    return root;
}

function nearbyPicker(onPick, valueKey) {
    const list = h('div', { class: 'pick' });
    const name = 'np' + Date.now();
    const load = async () => {
        clear(list); list.appendChild(h('div', { class: 'muted', text: 'Looking for players within 10 metres...' }));
        const res = arr(await server('getNearbyPlayers'));
        clear(list);
        if (!res.length) { list.appendChild(h('div', { class: 'muted', text: 'Nobody is close enough. Ask them to stand next to you.' })); onPick(null); return; }
        for (const p of res) {
            const r = h('input', { type: 'radio', name, value: String(p[valueKey || 'id']) });
            r.addEventListener('change', () => onPick(p));
            list.appendChild(h('label', null, r, h('span', { class: 'who' }, h('span', { class: 'avatar', text: initials(p.name) }), h('span', { class: 'nm', text: p.name })), h('span', { class: 'grow' }), h('span', { class: 'faint mono', text: 'ID ' + p.id })));
        }
    };
    load();
    const refresh = h('button', { class: 'btn btn-sm', type: 'button', text: 'Refresh list' });
    refresh.addEventListener('click', () => { onPick(null); load(); });
    return h('div', { class: 'stack-sm' }, list, h('div', { class: 'row end' }, refresh));
}

function hireModal() {
    let target = null;
    openModal({
        title: 'Hire a nearby player', lead: 'They join at grade 0 and are notified immediately.',
        body: nearbyPicker((p) => { target = p; }),
        actions: [{ label: 'Cancel' }, { label: 'Hire', kind: 'primary', primary: true, run: async () => {
            if (!target) { toast('Pick a player first.', 'error'); return false; }
            const ok = await act('hireEmployee', { targetId: target.id });
            if (!ok) return false;
            reloadAll();
        } }],
    });
}
function fireModal(e) {
    confirmAct({
        title: 'Fire ' + e.name + '?', lead: 'They lose their position straight away. This cannot be undone from here.', danger: true, confirmText: 'Fire employee',
        run: async () => { const ok = await act('fireEmployee', { citizenid: e.citizenid }); if (!ok) return false; reloadAll(); },
    });
}
function gradeModal(e) {
    const max = Number(S.boot.grade) || 0;
    const sel = selectEl(gradeOptions(max), e.grade);
    const info = h('div', { class: 'hint' });
    const upd = () => { const g = Number(sel.value); info.textContent = g === e.grade ? 'Already at this grade.' : (g > e.grade ? 'Promotion' : 'Demotion') + ': grade ' + e.grade + ' to grade ' + g; };
    sel.addEventListener('change', upd); upd();
    confirmAct({
        title: 'Change grade for ' + e.name, lead: 'You can set any grade up to your own. The employee must be online.', confirmText: 'Apply',
        body: h('div', { class: 'stack-sm' }, field('New grade', sel), info),
        run: async () => {
            const g = Number(sel.value);
            if (g === e.grade) { toast('Pick a different grade.', 'error'); return false; }
            const ok = await act('promoteEmployee', { citizenid: e.citizenid, grade: g });
            if (!ok) return false; reloadAll();
        },
    });
}

/* shared account members */
function membersView() {
    const root = h('div');
    const holder = h('div');
    const cols = [
        { key: 'name', label: 'Member', sort: (e) => e.name.toLowerCase(), render: (e) => who(e.name) },
        { key: 'role', label: 'Role', sort: (e) => (e.isboss ? 1 : 0), render: (e) => e.isboss ? tag('Owner', 'boss') : tag('Member') },
        { key: 'on', label: 'Status', sort: (e) => (e.online ? 1 : 0), render: (e) => e.online ? tag('Online', 'ok') : h('span', { class: 'faint', text: 'Offline' }) },
        { key: 'act', label: '', actions: true, render: (e) => {
            const box = h('span');
            if (isBoss() && !e.isboss) {
                const l = h('button', { class: 'btn btn-sm', type: 'button', text: 'Spending limit' }); l.addEventListener('click', () => limitModal(e)); box.appendChild(l);
                const r = h('button', { class: 'btn btn-sm btn-danger', type: 'button', text: 'Remove' }); r.addEventListener('click', () => removeMemberModal(e)); box.appendChild(r);
            }
            return box;
        } },
    ];
    const draw = () => {
        clear(holder);
        const q = S.ui.empQ.trim().toLowerCase();
        const rows = roster().filter((e) => !q || e.name.toLowerCase().includes(q));
        holder.appendChild(rows.length ? table(cols, rows) : empty('No members found'));
    };
    const bar = h('div', { class: 'toolbar' }, searchBox(S.ui.empQ, 'Search members', (v) => { S.ui.empQ = v; draw(); }), h('span', { class: 'grow' }));
    if (isBoss()) { const b = h('button', { class: 'btn btn-primary', type: 'button', text: 'Invite member' }); b.addEventListener('click', inviteModal); bar.appendChild(b); }
    root.appendChild(bar); draw(); root.appendChild(holder);
    root.appendChild(h('p', { class: 'hint mt', text: 'Spending limits cap what a member can withdraw or move per day. Owners are unlimited.' }));
    return root;
}
function inviteModal() {
    const cid = h('input', { type: 'text', maxlength: '11', placeholder: 'Citizen ID', 'aria-label': 'Citizen ID', autocomplete: 'off' });
    confirmAct({
        title: 'Invite a member', lead: 'Pick someone nearby or type their citizen ID.', confirmText: 'Add to account',
        body: h('div', { class: 'stack-sm' }, nearbyPicker((p) => { if (p) cid.value = p.citizenid; }, 'id'), field('Citizen ID', cid)),
        run: async () => {
            if (!cid.value.trim()) { toast('Enter a citizen ID.', 'error'); return false; }
            const ok = await act('inviteToSharedAccount', { orgName: S.org.name, citizenid: cid.value.trim() });
            if (!ok) return false; reloadAll();
        },
    });
}
function removeMemberModal(e) {
    confirmAct({ title: 'Remove ' + e.name + '?', lead: 'They lose access to this shared account.', danger: true, confirmText: 'Remove',
        run: async () => { const ok = await act('removeFromSharedAccount', { orgName: S.org.name, citizenid: e.citizenid }); if (!ok) return false; reloadAll(); } });
}
function limitModal(e) {
    const inp = h('input', { type: 'number', min: '0', step: '1', value: '0', 'aria-label': 'Daily spending limit' });
    confirmAct({ title: 'Spending limit for ' + e.name, lead: 'Maximum per day they can withdraw or move. 0 means unlimited.', confirmText: 'Save limit', body: field('Daily limit (USD)', inp),
        run: async () => { const v = Math.floor(Number(inp.value)); if (isNaN(v) || v < 0) { toast('Enter 0 or a positive amount.', 'error'); return false; }
            const ok = await act('setSharedMemberLimit', { orgName: S.org.name, citizenid: e.citizenid, spendingLimit: v }); if (!ok) return false; } });
}

/* ---------- employee profile ---------- */

async function openProfile(cid) {
    const first = await orgCall('getEmployeeProfile', { citizenid: cid });
    if (!first) { toast('That profile is not available to you.', 'error'); return; }
    const state = { tab: 'overview', p: first };
    const body = h('div');
    const draw = () => {
        clear(body);
        body.appendChild(profileBody(state, cid, async () => { const np = await orgCall('getEmployeeProfile', { citizenid: cid }); if (np) { state.p = np; draw(); } }, draw));
    };
    draw();
    openModal({ title: first.name, lead: (first.gradeName ? first.gradeName + ' - ' : '') + 'Citizen ' + cid, body, wide: true, actions: [{ label: 'Close' }] });
}
function starPicker(label, state, key) {
    const wrap = h('div', { class: 'row', style: 'justify-content:space-between' }, h('span', { text: label }));
    const stars = h('div', { class: 'stars', role: 'group', 'aria-label': label });
    const draw = () => { clear(stars); for (let i = 1; i <= 5; i++) { const b = h('button', { type: 'button', 'aria-pressed': String(state[key] === i), text: String(i) }); b.addEventListener('click', () => { state[key] = i; draw(); }); stars.appendChild(b); } };
    draw(); wrap.appendChild(stars); return wrap;
}
function profileBody(state, cid, refetch, redraw) {
    const p = state.p;
    const manage = can('edit_employees');
    const tabs = [['overview', 'Overview'], ['reviews', 'Reviews (' + arr(p.reviews).length + ')'], ['warnings', 'Warnings (' + arr(p.warnings).length + ')'], ['awards', 'Awards (' + arr(p.achievements).length + ')'], ['pay', 'Pay'], ['leave', 'Leave']];
    if (manage) tabs.splice(2, 0, ['notes', 'Notes (' + arr(p.notes).length + ')']);
    const box = h('div', { class: 'stack' }, tabsEl(tabs, state.tab, (t) => { state.tab = t; redraw(); }));
    const list = (rows, fn, none) => rows.length ? h('div', { class: 'list' }, rows.map(fn)) : empty(none);
    if (state.tab === 'overview') {
        const sc = Number(p.averageScore) || 0;
        box.appendChild(h('div', { class: 'grid cols-3' },
            kpi('Average score', arr(p.reviews).length ? sc.toFixed(1) + ' / 5' : 'None yet', arr(p.reviews).length + ' reviews'),
            kpi('Warnings', String(arr(p.warnings).length), 'On record'),
            kpi('Awards', String(arr(p.achievements).length), 'Earned')));
        const pay = arr(p.payrollHistory);
        box.appendChild(card('Latest pay', pay.length ? h('div', { class: 'list' }, pay.slice(0, 3).map((r) => h('div', { class: 'list-item' }, h('span', { class: 'text', text: hours((Number(r.hours) || 0) * 3600) + ' at ' + money(r.hourly_pay) + '/h' }), h('span', { class: 'when', text: money(r.total) + '  ' + dateOnly(r.date_ms) })))) : h('span', { class: 'muted', text: 'No payroll recorded.' })));
    } else if (state.tab === 'reviews') {
        if (manage) {
            const f = { attendance: 5, professionalism: 5, activity: 5, teamwork: 5 };
            const go = h('button', { class: 'btn btn-primary', type: 'button', text: 'Submit review' });
            go.addEventListener('click', async () => { go.disabled = true; const ok = await act('addReview', Object.assign({ citizenid: cid }, f)); go.disabled = false; if (ok) refetch(); });
            box.appendChild(card('New review', h('div', { class: 'stack-sm' }, starPicker('Attendance', f, 'attendance'), starPicker('Professionalism', f, 'professionalism'), starPicker('Activity', f, 'activity'), starPicker('Teamwork', f, 'teamwork'), h('div', { class: 'row end' }, go))));
        }
        box.appendChild(list(arr(p.reviews), (r) => h('div', { class: 'list-item' }, h('span', { class: 'text', text: 'Attendance ' + r.attendance + '  Professionalism ' + r.professionalism + '  Activity ' + r.activity + '  Teamwork ' + r.teamwork }), h('span', { class: 'when', text: dateOnly(r.created_ms) })), 'No reviews yet'));
    } else if (state.tab === 'notes') {
        const ta = h('textarea', { maxlength: '500', placeholder: 'Private note, visible to managers only', 'aria-label': 'New note' });
        const go = h('button', { class: 'btn btn-primary', type: 'button', text: 'Add note' });
        go.addEventListener('click', async () => { if (!ta.value.trim()) return; go.disabled = true; const ok = await act('addNote', { citizenid: cid, note: ta.value.trim() }); go.disabled = false; if (ok) refetch(); });
        box.appendChild(h('div', { class: 'stack-sm' }, ta, h('div', { class: 'row end' }, go)));
        box.appendChild(list(arr(p.notes), (r) => h('div', { class: 'list-item' }, h('span', { class: 'text' }, r.note, h('span', { class: 'sub faint', text: ' by ' + nameOf(r.author) })), h('span', { class: 'when', text: dateOnly(r.created_ms) })), 'No notes'));
    } else if (state.tab === 'warnings') {
        if (manage) {
            const inp = h('input', { type: 'text', maxlength: '200', placeholder: 'Reason for the warning', 'aria-label': 'Warning reason' });
            const go = h('button', { class: 'btn btn-danger', type: 'button', text: 'Issue warning' });
            go.addEventListener('click', async () => { if (!inp.value.trim()) return; go.disabled = true; const ok = await act('addWarning', { citizenid: cid, reason: inp.value.trim() }); go.disabled = false; if (ok) refetch(); });
            box.appendChild(h('div', { class: 'row' }, h('div', { class: 'grow' }, inp), go));
        }
        box.appendChild(list(arr(p.warnings), (r) => h('div', { class: 'list-item' }, h('span', { class: 'text' }, r.reason, h('span', { class: 'sub faint', text: ' issued by ' + nameOf(r.issued_by) })), h('span', { class: 'when', text: dateOnly(r.created_ms) })), 'No warnings on record'));
    } else if (state.tab === 'awards') {
        if (manage) {
            const have = new Set(arr(p.achievements).map((a) => a.achievement));
            const opts = Object.keys(obj(cfg().achievements)).filter((k) => !have.has(k)).map((k) => [k, cfg().achievements[k]]);
            if (opts.length) {
                const sel = selectEl(opts, opts[0][0]);
                const go = h('button', { class: 'btn btn-primary', type: 'button', text: 'Award' });
                go.addEventListener('click', async () => { go.disabled = true; const ok = await act('awardAchievement', { citizenid: cid, achievement: sel.value }); go.disabled = false; if (ok) refetch(); });
                box.appendChild(h('div', { class: 'row' }, h('div', { class: 'grow' }, sel), go));
            }
        }
        box.appendChild(list(arr(p.achievements), (a) => h('div', { class: 'list-item' }, h('span', { class: 'text', text: obj(cfg().achievements)[a.achievement] || titleCase(a.achievement) }), h('span', { class: 'when', text: dateOnly(a.awarded_at) })), 'No awards yet'));
    } else if (state.tab === 'pay') {
        box.appendChild(list(arr(p.payrollHistory), (r) => h('div', { class: 'list-item' }, h('span', { class: 'text', text: hours((Number(r.hours) || 0) * 3600) + ' at ' + money(r.hourly_pay) + '/h  (overtime ' + money(r.overtime) + ', bonus ' + money(r.bonus) + ')' }), h('span', { class: 'when', text: money(r.total) + '  ' + dateOnly(r.date_ms) })), 'No payroll recorded'));
    } else {
        box.appendChild(list(arr(p.leaveHistory), (r) => h('div', { class: 'list-item' }, h('span', { class: 'text' }, dateOnly(r.starts_ms) + ' to ' + dateOnly(r.ends_ms) + (r.reason ? ' - ' + r.reason : '')), statusTag(r.status)), 'No leave requests'));
    }
    return box;
}

/* ---------- time clock ---------- */

VIEWS.timeclock = async function (tok) {
    const [mine, att] = await Promise.all([orgCall('getEmployeeHours'), can('view_reports') ? orgCall('getAttendanceReport') : null]);
    if (tok !== S.token) return null;
    const root = h('div', { class: 'stack' });
    const clocked = !!S.myClock;
    const big = h('div', { class: 'mono', style: 'font-size:34px;letter-spacing:0.02em', text: clocked ? clockStr((Date.now() - S.myClock.inMs) / 1000) : '00:00:00' });
    if (clocked) { const iv = setInterval(() => { if (document.contains(big)) big.textContent = clockStr((Date.now() - S.myClock.inMs) / 1000); else clearInterval(iv); }, 1000); }
    const btn = h('button', { class: 'btn ' + (clocked ? 'btn-danger' : 'btn-primary'), type: 'button', text: clocked ? 'Clock out' : 'Clock in' });
    btn.addEventListener('click', toggleClock);
    const my = obj(mine);
    const myCard = card('Your shift', h('div', { class: 'row between' },
        h('div', null, big, h('div', { class: 'muted', text: clocked ? 'Clocked in at ' + new Date(S.myClock.inMs).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' }) : 'You are off the clock.' })),
        h('div', { class: 'row' }, h('div', { class: 'stack-sm' }, h('span', { class: 'muted', text: 'Today' }), bold(hours(my.secondsToday))), h('div', { class: 'stack-sm' }, h('span', { class: 'muted', text: 'All time' }), bold(hours(my.secondsTotal))), btn)));
    root.appendChild(myCard);
    root.appendChild(notice('Shifts over ' + (cfg().overtimeThresholdHours || 8) + ' hours earn the overtime rate. Open shifts are closed automatically after ' + (cfg().autoClockOutHours || 12) + ' hours or when someone disconnects.'));

    const model = S.con && S.con.people ? peopleModel() : null;
    if (model) {
        const onNow = model.filter((r) => r.clockIn);
        const nowList = h('div', { class: 'list' });
        if (!onNow.length) nowList.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text muted', text: 'Nobody is clocked in right now.' })));
        for (const r of onNow) nowList.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text' }, h('span', { class: 'dot on' }), r.e.name), h('span', { class: 'when', text: dur((Date.now() - r.clockIn) / 1000) })));
        const sorted = model.slice().sort((a, b) => b.week - a.week).filter((r) => r.week > 0 || r.total > 0).slice(0, 10);
        const maxW = Math.max(1, ...sorted.map((r) => r.week));
        const board = h('div');
        if (!sorted.length) board.appendChild(h('span', { class: 'muted', text: 'No hours logged yet.' }));
        sorted.forEach((r, i) => board.appendChild(h('div', { class: 'hbar' }, h('span', { class: 'nm', text: (i + 1) + '. ' + r.e.name }), meter((r.week / maxW) * 100), h('span', { class: 'num tnum', text: hours(r.week) }))));
        const wk = model.reduce((a, r) => a + r.week, 0), pv = model.reduce((a, r) => a + r.prev, 0);
        root.appendChild(h('div', { class: 'grid cols-3' },
            kpi('Crew hours, 7 days', hours(wk), deltaEl(pctDelta(wk, pv), true)),
            kpi('On the clock', String(onNow.length), 'of ' + model.length + ' staff'),
            kpi('Today', hours(model.reduce((a, r) => a + r.today, 0)), 'Logged so far')));
        root.appendChild(h('div', { class: 'grid cols-2' }, card('On the clock now', nowList), card('Hours this week', board)));
    }
    const a = obj(att);
    if (att && (arr(a.forgotToClockOut).length || a.longestShift)) {
        const items = h('div', { class: 'list' });
        for (const f of arr(a.forgotToClockOut)) items.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text' }, nameOf(f.citizenid) + ' has had a shift open for over ' + (cfg().autoClockOutHours || 12) + ' hours'), tag('Check', 'warn')));
        if (a.longestShift) items.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text', text: 'Longest shift on record: ' + nameOf(a.longestShift.citizenid) }), h('span', { class: 'when', text: hours(a.longestShift.seconds_worked) })));
        root.appendChild(card('Attendance flags', items));
    }
    return root;
};

/* ---------- payroll ---------- */

VIEWS.payroll = async function (tok) {
    const rows = arr(await orgCall('getPayrollPreview'));
    if (tok !== S.token) return null;
    const due = rows.reduce((a, r) => a + (Number(r.total) || 0), 0);
    const hrs = rows.reduce((a, r) => a + (Number(r.hours) || 0), 0);
    const ot = rows.reduce((a, r) => a + (Number(r.overtime) || 0), 0);
    const bonus = rows.reduce((a, r) => a + (Number(r.bonus) || 0), 0);
    const checking = Number(S.boot.stats && S.boot.stats.balance) || 0;
    const root = h('div', { class: 'stack' });

    const runBtn = h('button', { class: 'btn btn-primary', type: 'button', text: 'Run payroll', disabled: !rows.length });
    runBtn.addEventListener('click', () => runPayrollModal(rows, due, checking));
    root.appendChild(h('div', { class: 'grid cols-4' },
        kpi('Due now', money(due), rows.length + (rows.length === 1 ? ' employee' : ' employees') + ' owed'),
        kpi('Unpaid hours', hours(hrs * 3600), 'Closed shifts only'),
        kpi('Overtime and bonus', money(ot + bonus), money(ot) + ' overtime, ' + money(bonus) + ' bonus'),
        kpi('Checking after run', money(checking - due), checking - due < 0 ? h('span', { class: 'delta down', text: 'Short by ' + money(due - checking) }) : h('span', { class: 'delta up', text: 'Covered' }))));

    const cols = [
        { key: 'name', label: 'Employee', render: (r) => who(r.name) },
        { key: 'hours', label: 'Hours', num: true, render: (r) => (Number(r.hours) || 0).toFixed(2) },
        { key: 'rate', label: 'Rate', num: true, render: (r) => money(r.hourlyPay) + '/h' },
        { key: 'ot', label: 'Overtime', num: true, render: (r) => money(r.overtime) },
        { key: 'bo', label: 'Bonus', num: true, render: (r) => money(r.bonus) },
        { key: 'total', label: 'Total', num: true, render: (r) => h('b', { text: money(r.total) }) },
    ];
    root.appendChild(card('Payroll preview', rows.length ? table(cols, rows.slice().sort((a, b) => (Number(b.total) || 0) - (Number(a.total) || 0))) : empty('Nothing is owed', 'Payroll is manual. Hours appear here once staff clock out.'), runBtn));

    const pt = arr(S.con && S.con.payTable);
    if (pt.length) {
        const pc = [
            { key: 'g', label: 'Grade', render: (r) => h('span', { class: 'row', style: 'gap:6px' }, tag('Grade ' + r.grade), h('span', { text: r.name }), r.isboss ? tag('Boss', 'boss') : null) },
            { key: 'h', label: 'Hourly', num: true, render: (r) => money(r.hourlyPay) },
            { key: 'b', label: 'Bonus', num: true, render: (r) => r.bonusPercent + '%' },
            { key: 'o', label: 'Overtime', num: true, render: (r) => '+' + r.overtimePercent + '%' },
            { key: 'f', label: 'Holiday', num: true, render: (r) => '+' + r.holidayPercent + '%' },
            { key: 'a', label: '', actions: true, render: (r) => { if (!isBoss()) return ''; const b = h('button', { class: 'btn btn-sm', type: 'button', text: 'Edit' }); b.addEventListener('click', () => rankPayModal(r)); return b; } },
        ];
        root.appendChild(card('Grade pay table', table(pc, pt), h('span', { class: 'hint', text: 'Overtime applies after ' + (cfg().overtimeThresholdHours || 8) + ' hours in a shift' })));
    }
    const runs = arr(S.con && S.con.payrollRuns);
    const rc = [
        { key: 'w', label: 'When', render: (r) => dateTime(r.run_ms) },
        { key: 'by', label: 'Run by', render: (r) => nameOf(r.run_by) },
        { key: 'n', label: 'Staff', num: true, render: (r) => num(r.employees) },
        { key: 'h', label: 'Hours', num: true, render: (r) => (Number(r.hours) || 0).toFixed(1) },
        { key: 't', label: 'Paid', num: true, render: (r) => h('b', { text: money(r.total) }) },
    ];
    root.appendChild(card('Run history', runs.length ? table(rc, runs) : empty('No payroll runs yet'), null));
    return root;
};
function runPayrollModal(rows, due, checking) {
    const after = checking - due;
    confirmAct({
        title: 'Run payroll', lead: 'Pays every employee with closed, unpaid shifts straight from checking. This cannot be undone.', confirmText: 'Pay ' + money(due),
        body: h('div', { class: 'stack-sm' },
            h('div', { class: 'preview' }, h('span', { class: 'k', text: 'Employees' }), h('span', { class: 'v', text: String(rows.length) }), h('span', { class: 'k', text: 'Checking now' }), h('span', { class: 'v', text: money(checking) }), h('span', { class: 'k', text: 'Total payout' }), h('span', { class: 'v', text: '-' + money(due) }), h('div', { class: 'total' }, h('span', { text: 'Checking after' }), h('span', { class: after < 0 ? 'neg' : '', text: money(after) }))),
            after < 0 ? notice('Checking cannot cover everything. Staff are paid in roster order until the money runs out; the rest stay due.', 'warn') : null),
        run: async () => { const ok = await act('runPayroll'); if (!ok) return false; reloadAll(); },
    });
}
function rankPayModal(r) {
    const mk = (v, max, step) => h('input', { type: 'number', min: '0', max: String(max), step: step || '1', value: String(v) });
    const hp = mk(r.hourlyPay, 100000), bp = mk(r.bonusPercent, 1000, '0.5'), op = mk(r.overtimePercent, 1000, '0.5'), hol = mk(r.holidayPercent, 1000, '0.5');
    confirmAct({
        title: 'Pay for ' + r.name + ' (grade ' + r.grade + ')', lead: 'Applies to unpaid hours from the next payroll run.', confirmText: 'Save pay',
        body: h('div', { class: 'grid cols-2' }, field('Hourly pay (USD)', hp), field('Bonus (%)', bp), field('Overtime extra (%)', op), field('Holiday extra (%)', hol)),
        run: async () => {
            const v = [hp, bp, op, hol].map((i) => Number(i.value));
            if (v.some((x) => isNaN(x) || x < 0)) { toast('Use zero or positive numbers.', 'error'); return false; }
            const ok = await act('setRankPay', { grade: r.grade, hourlyPay: v[0], bonusPercent: v[1], overtimePercent: v[2], holidayPercent: v[3] });
            if (!ok) return false; reloadAll();
        },
    });
}

/* ---------- finance ---------- */

VIEWS.finance = async function (tok) {
    const [ov, tx, shared] = await Promise.all([orgCall('getFinanceOverview'), orgCall('getTransactions'), isShared() ? [] : server('getMySharedAccounts')]);
    if (tok !== S.token) return null;
    if (!ov) return notice('You do not have access to the finance reports.', 'bad');
    const ledgers = obj(ov.ledgers);
    const names = ledgerList();
    const totalFunds = names.reduce((a, n) => a + (Number(ledgers[n]) || 0), 0);
    const root = h('div', { class: 'stack' });

    const actions = h('div', { class: 'row' });
    if (can('deposit')) { const b = h('button', { class: 'btn btn-primary', type: 'button', text: 'Deposit' }); b.addEventListener('click', () => moneyModal('deposit', ledgers)); actions.appendChild(b); }
    if (can('withdraw')) {
        const w = h('button', { class: 'btn', type: 'button', text: 'Withdraw' }); w.addEventListener('click', () => moneyModal('withdraw', ledgers)); actions.appendChild(w);
        const t = h('button', { class: 'btn', type: 'button', text: 'Transfer' }); t.addEventListener('click', () => transferModal(ledgers)); actions.appendChild(t);
    }
    root.appendChild(h('div', { class: 'row between' }, h('div', { class: 'row' }, h('span', { class: 'chip' }, 'Total funds ', bold(money(totalFunds))), h('span', { class: 'chip' }, 'Today in ', h('b', { class: 'pos', text: money(ov.todayRevenue) })), h('span', { class: 'chip' }, 'Today out ', h('b', { class: 'neg', text: money(Math.abs(Number(ov.todayExpenses) || 0)) }))), actions));
    root.appendChild(h('div', { class: 'grid cols-5' }, names.map((n) => kpi(ledgerLabel(n), money(ledgers[n]), (totalFunds ? Math.round(((Number(ledgers[n]) || 0) / totalFunds) * 100) : 0) + '% of funds', h('div', { style: 'margin-top:8px' }, meter(totalFunds ? ((Number(ledgers[n]) || 0) / totalFunds) * 100 : 0))))));

    /* transactions */
    const rows = arr(tx);
    const holder = h('div');
    const types = ['all', 'deposit', 'withdraw', 'payroll', 'invoice', 'purchase', 'transfer'];
    const sortState = { key: 'date', dir: -1 };
    const cols = [
        { key: 'date', label: 'Date', sort: (r) => Number(r.date_ms) || 0, render: (r) => h('span', { style: 'white-space:nowrap', text: dateTime(r.date_ms) }) },
        { key: 'type', label: 'Type', sort: (r) => r.type, render: (r) => tag(titleCase(r.type), r.type === 'deposit' || r.type === 'invoice' ? 'ok' : r.type === 'transfer' ? '' : 'accent') },
        { key: 'ledger', label: 'Ledger', sort: (r) => r.ledger_name, render: (r) => ledgerLabel(r.ledger_name) },
        { key: 'who', label: 'By', render: (r) => nameOf(r.citizenid) },
        { key: 'reason', label: 'Reason', render: (r) => h('span', { text: r.reason || '' }) },
        { key: 'amount', label: 'Amount', num: true, sort: (r) => Number(r.amount) || 0, render: (r) => h('b', { class: (Number(r.amount) || 0) >= 0 ? 'pos' : 'neg', text: moneySigned(r.amount) }) },
        { key: 'rcp', label: 'Receipt', render: (r) => h('span', { class: 'mono faint', text: r.receipt_id || '' }) },
    ];
    const draw = () => {
        clear(holder);
        const q = S.ui.txQ.trim().toLowerCase();
        let list = rows.filter((r) => (S.ui.txType === 'all' || r.type === S.ui.txType) && (S.ui.txLedger === 'all' || r.ledger_name === S.ui.txLedger)
            && (!q || String(r.reason || '').toLowerCase().includes(q) || nameOf(r.citizenid).toLowerCase().includes(q) || String(r.receipt_id || '').toLowerCase().includes(q)));
        list = sortRows(list, cols, sortState.key, sortState.dir);
        if (!list.length) { holder.appendChild(empty(rows.length ? 'No transactions match' : 'No transactions yet', rows.length ? 'Change the filters or search.' : 'Deposits, payroll and invoices will show up here.')); return; }
        const inn = list.reduce((a, r) => a + Math.max(0, Number(r.amount) || 0), 0), out = list.reduce((a, r) => a + Math.min(0, Number(r.amount) || 0), 0);
        holder.appendChild(table(cols, list, { sortKey: sortState.key, sortDir: sortState.dir, onSort: (k) => { sortState.dir = sortState.key === k ? -sortState.dir : -1; sortState.key = k; draw(); } }));
        holder.appendChild(h('div', { class: 'row end muted mt' }, list.length + ' shown (latest 100 kept)', '   in ', h('b', { class: 'pos', text: money(inn) }), '   out ', h('b', { class: 'neg', text: money(Math.abs(out)) })));
    };
    const tb = h('div', { class: 'toolbar' },
        searchBox(S.ui.txQ, 'Search reason, person, receipt', (v) => { S.ui.txQ = v; draw(); }),
        selectEl(types.map((t) => [t, t === 'all' ? 'All types' : titleCase(t)]), S.ui.txType, { 'aria-label': 'Type filter', style: 'width:150px', onchange: (e) => { S.ui.txType = e.target.value; draw(); } }),
        selectEl([['all', 'All ledgers']].concat(names.map((n) => [n, ledgerLabel(n)])), S.ui.txLedger, { 'aria-label': 'Ledger filter', style: 'width:170px', onchange: (e) => { S.ui.txLedger = e.target.value; draw(); } }));
    draw();
    root.appendChild(card('Transaction ledger', h('div', null, tb, holder)));

    if (!isShared()) root.appendChild(sharedAccountsCard(arr(shared)));
    return root;
};
function sharedAccountsCard(list) {
    const body = h('div', { class: 'list' });
    if (!list.length) body.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text muted', text: 'You are not part of any shared account.' })));
    for (const a of list) {
        const b = h('button', { class: 'btn btn-sm', type: 'button', text: 'Open' });
        b.addEventListener('click', () => { post('openSharedAccount', { orgName: a.orgName }); });
        body.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text' }, a.label + ' ', tag(titleCase(a.role), a.role === 'owner' ? 'boss' : '')), h('span', { class: 'row' }, h('b', { class: 'tnum', text: money(a.balance) }), b)));
    }
    const mk = h('button', { class: 'btn btn-sm', type: 'button', text: 'New shared account' });
    mk.addEventListener('click', () => createSharedModal(() => renderView()));
    return card('Shared accounts', body, mk);
}
function createSharedModal(done) {
    const label = h('input', { type: 'text', maxlength: '60', placeholder: 'Account name', 'aria-label': 'Account name' });
    const amt = h('input', { type: 'number', min: '0', step: '1', value: '0', 'aria-label': 'Opening deposit' });
    confirmAct({
        title: 'Open a shared account', lead: 'A pooled account you can invite other players into. The opening deposit comes from your cash.', confirmText: 'Open account',
        body: h('div', { class: 'stack-sm' }, field('Name', label), field('Opening deposit (USD, cash)', amt)),
        run: async () => {
            const a = Math.floor(Number(amt.value) || 0);
            if (!label.value.trim() || a < 0) { toast('Enter a name and a valid amount.', 'error'); return false; }
            const ok = await act('createSharedAccount', { label: label.value.trim(), amount: a }, true);
            if (!ok) return false; if (done) done();
        },
    });
}
function previewBox(rows) {
    const box = h('div', { class: 'preview' });
    for (const r of rows) { box.appendChild(h('span', { class: 'k', text: r[0] })); box.appendChild(h('span', { class: 'v' + (r[2] ? ' ' + r[2] : ''), text: r[1] })); }
    return box;
}
function moneyModal(kind, ledgers) {
    const names = ledgerList();
    const sel = selectEl(names.map((n) => [n, ledgerLabel(n) + ' (' + money(ledgers[n]) + ')']), 'checking');
    const amt = h('input', { type: 'number', min: '1', step: '1', placeholder: '0', 'aria-label': 'Amount' });
    const reason = h('input', { type: 'text', maxlength: '150', placeholder: kind === 'deposit' ? 'Manual deposit' : 'Manual withdrawal', 'aria-label': 'Reason' });
    const prev = h('div');
    const calc = () => {
        const bal = Number(ledgers[sel.value]) || 0, a = Math.floor(Number(amt.value) || 0);
        const after = kind === 'deposit' ? bal + a : bal - a;
        clear(prev); prev.appendChild(previewBox([['Balance now', money(bal)], ['This ' + kind, (kind === 'deposit' ? '+' : '-') + money(a)], ['Balance after', money(after), after < 0 ? 'neg' : '']]));
        m.primary.disabled = !(a > 0) || after < 0;
    };
    const m = confirmAct({
        title: (kind === 'deposit' ? 'Deposit cash' : 'Withdraw cash'), lead: kind === 'deposit' ? 'Moves cash from your pocket into the ledger.' : 'Moves money from the ledger into your cash.', confirmText: kind === 'deposit' ? 'Deposit' : 'Withdraw',
        body: h('div', { class: 'stack-sm' }, field('Ledger', sel), field('Amount (USD)', amt), field('Reason (optional)', reason), prev),
        run: async () => {
            const a = Math.floor(Number(amt.value) || 0);
            if (a <= 0) { toast('Enter a whole amount above zero.', 'error'); return false; }
            const ok = await act(kind === 'deposit' ? 'depositFunds' : 'withdrawFunds', { ledgerName: sel.value, amount: a, reason: reason.value.trim() || undefined });
            if (!ok) return false; reloadAll();
        },
    });
    sel.addEventListener('change', calc); amt.addEventListener('input', calc); calc();
}
function transferModal(ledgers) {
    const names = ledgerList();
    const opts = names.map((n) => [n, ledgerLabel(n) + ' (' + money(ledgers[n]) + ')']);
    const from = selectEl(opts, 'checking'), to = selectEl(opts, names.find((n) => n !== 'checking') || names[0]);
    const amt = h('input', { type: 'number', min: '1', step: '1', placeholder: '0', 'aria-label': 'Amount' });
    const prev = h('div');
    const calc = () => {
        const a = Math.floor(Number(amt.value) || 0), fb = Number(ledgers[from.value]) || 0, tb = Number(ledgers[to.value]) || 0;
        clear(prev);
        prev.appendChild(previewBox([[ledgerLabel(from.value) + ' after', money(fb - a), fb - a < 0 ? 'neg' : ''], [ledgerLabel(to.value) + ' after', money(tb + a)]]));
        m.primary.disabled = !(a > 0) || fb - a < 0 || from.value === to.value;
    };
    const m = confirmAct({
        title: 'Transfer between ledgers', lead: 'Internal move. The total company funds do not change.', confirmText: 'Transfer',
        body: h('div', { class: 'stack-sm' }, field('From', from), field('To', to), field('Amount (USD)', amt), prev),
        run: async () => {
            const a = Math.floor(Number(amt.value) || 0);
            if (a <= 0 || from.value === to.value) { toast('Choose two different ledgers and an amount.', 'error'); return false; }
            const ok = await act('transferLedger', { fromLedger: from.value, toLedger: to.value, amount: a });
            if (!ok) return false; reloadAll();
        },
    });
    [from, to].forEach((s) => s.addEventListener('change', calc)); amt.addEventListener('input', calc); calc();
}

/* ---------- invoices ---------- */

VIEWS.invoices = async function (tok) {
    const rows = arr(await orgCall('getBusinessInvoices'));
    if (tok !== S.token) return null;
    const now = Date.now();
    const sum = (st) => rows.filter((r) => r.status === st).reduce((a, r) => a + (Number(r.amount) || 0), 0);
    const cnt = (st) => rows.filter((r) => r.status === st).length;
    const overdue = rows.filter((r) => r.status === 'pending' && Number(r.due_ms) && Number(r.due_ms) < now).length;
    const root = h('div', { class: 'stack' });
    root.appendChild(h('div', { class: 'grid cols-4' },
        kpi('Outstanding', money(sum('pending')), cnt('pending') + ' open' + (overdue ? ', ' + overdue + ' overdue' : '')),
        kpi('Collected', money(sum('paid')), cnt('paid') + ' paid'),
        kpi('Declined', String(cnt('declined')), money(sum('declined')) + ' value'),
        kpi('Expired or cancelled', String(cnt('expired')), money(sum('expired')) + ' value')));
    const holder = h('div');
    const cols = [
        { key: 'id', label: '#', render: (r) => h('span', { class: 'mono faint', text: '#' + r.id }) },
        { key: 'to', label: 'Customer', render: (r) => who(nameOf(r.citizenid)) },
        { key: 'reason', label: 'For', render: (r) => r.reason },
        { key: 'amount', label: 'Amount', num: true, render: (r) => h('b', { text: money(r.amount) }) },
        { key: 'due', label: 'Due', render: (r) => dateOnly(r.due_ms) },
        { key: 'st', label: 'Status', render: (r) => h('span', { class: 'row', style: 'gap:6px' }, statusTag(r.status), r.status === 'pending' && Number(r.due_ms) && Number(r.due_ms) < now ? tag('Overdue', 'bad') : null) },
        { key: 'act', label: '', actions: true, render: (r) => { if (r.status !== 'pending') return ''; const b = h('button', { class: 'btn btn-sm btn-danger', type: 'button', text: 'Cancel' }); b.addEventListener('click', () => confirmAct({ title: 'Cancel invoice #' + r.id + '?', lead: nameOf(r.citizenid) + ' will no longer be able to pay it.', danger: true, confirmText: 'Cancel invoice', run: async () => { const ok = await act('cancelBusinessInvoice', { invoiceId: r.id }); if (!ok) return false; renderView(); } })); return b; } },
    ];
    const draw = () => {
        clear(holder);
        const list = rows.filter((r) => S.ui.invFilter === 'all' || r.status === S.ui.invFilter);
        holder.appendChild(list.length ? table(cols, list) : empty('No invoices here', 'Send one with the button above.'));
    };
    const send = h('button', { class: 'btn btn-primary', type: 'button', text: 'New invoice' });
    send.addEventListener('click', invoiceModal);
    root.appendChild(h('div', { class: 'toolbar' }, segmented([['all', 'All'], ['pending', 'Open'], ['paid', 'Paid'], ['declined', 'Declined'], ['expired', 'Expired']], S.ui.invFilter, (v) => { S.ui.invFilter = v; renderView(); }, 'Status filter'), h('span', { class: 'grow' }), send));
    draw(); root.appendChild(holder);
    root.appendChild(h('p', { class: 'hint', text: 'Showing the latest 100 invoices. Customers pay from their bank; the money lands in checking.' }));
    return root;
};
function invoiceModal() {
    const cid = h('input', { type: 'text', maxlength: '11', placeholder: 'Citizen ID', 'aria-label': 'Citizen ID', autocomplete: 'off' });
    const amt = h('input', { type: 'number', min: '1', step: '1', placeholder: '0', 'aria-label': 'Amount' });
    const why = h('input', { type: 'text', maxlength: '150', placeholder: 'What is it for?', 'aria-label': 'Reason' });
    const days = h('input', { type: 'number', min: '1', max: '60', step: '1', placeholder: String(cfg().defaultDueDays || 3), 'aria-label': 'Due in days' });
    confirmAct({
        title: 'New invoice', lead: 'Pick a nearby customer or type their citizen ID.', confirmText: 'Send invoice',
        body: h('div', { class: 'stack-sm' }, nearbyPicker((p) => { if (p) cid.value = p.citizenid; }, 'id'), field('Citizen ID', cid), h('div', { class: 'grid cols-2' }, field('Amount (USD)', amt), field('Due in (days)', days)), field('Reason', why)),
        run: async () => {
            const a = Math.floor(Number(amt.value) || 0);
            if (!cid.value.trim() || a <= 0 || !why.value.trim()) { toast('Customer, amount and reason are required.', 'error'); return false; }
            const payload = { citizenid: cid.value.trim(), amount: a, reason: why.value.trim() };
            if (days.value) payload.dueDays = Math.max(1, Math.floor(Number(days.value)));
            const ok = await act('sendBusinessInvoice', payload);
            if (!ok) return false; renderView();
        },
    });
}

/* ---------- inventory ---------- */

VIEWS.inventory = async function (tok) {
    const [inv, orders] = await Promise.all([orgCall('getInventoryOverview'), orgCall('getPurchaseOrders')]);
    if (tok !== S.token) return null;
    if (!inv) return notice('You do not have access to inventory.', 'bad');
    const stock = arr(inv.currentStock), low = arr(inv.lowStock), popular = arr(inv.popular), po = arr(orders);
    const lowBy = {}; for (const l of low) lowBy[l.name] = l;
    const root = h('div', { class: 'stack' });
    const stash = h('button', { class: 'btn btn-primary', type: 'button', text: 'Open stash' });
    stash.addEventListener('click', async () => { await post('openStash', {}); toast('Opening the stash. You need to be at the business.', ''); });
    root.appendChild(h('div', { class: 'grid cols-4' },
        kpi('Item types', String(stock.length), 'In the company stash'),
        kpi('Units on hand', num(stock.reduce((a, s) => a + (Number(s.amount) || 0), 0)), 'All items'),
        kpi('Low stock', String(low.length), low.length ? 'Below their threshold' : 'All healthy'),
        kpi('Open orders', String(po.filter((o) => o.status === 'pending').length), 'Waiting for approval')));
    const holder = h('div');
    const cols = [
        { key: 'item', label: 'Item', render: (s) => h('span', null, s.label || s.name, h('span', { class: 'sub mono', text: s.name })) },
        { key: 'amt', label: 'On hand', num: true, render: (s) => num(s.amount) },
        { key: 'st', label: 'Level', render: (s) => lowBy[s.name] ? tag('Low (limit ' + lowBy[s.name].threshold + ')', 'bad') : tag('OK', 'ok') },
        { key: 'act', label: '', actions: true, render: (s) => { const b = h('button', { class: 'btn btn-sm', type: 'button', text: 'Set limit' }); b.addEventListener('click', () => thresholdModal(s, lowBy[s.name])); return b; } },
    ];
    const draw = () => {
        clear(holder);
        const q = (S.ui.perfQ || '').trim().toLowerCase();
        const list = stock.filter((s) => !q || String(s.label || s.name).toLowerCase().includes(q)).sort((a, b) => (lowBy[b.name] ? 1 : 0) - (lowBy[a.name] ? 1 : 0) || (Number(a.amount) || 0) - (Number(b.amount) || 0));
        holder.appendChild(list.length ? table(cols, list) : empty(stock.length ? 'No items match' : 'The stash is empty', 'Stock appears here once items are stored in the business stash.'));
    };
    const tb = h('div', { class: 'toolbar' }, searchBox(S.ui.perfQ, 'Search stock', (v) => { S.ui.perfQ = v; draw(); }), h('span', { class: 'grow' }), stash);
    draw();
    root.appendChild(card('Stock', h('div', null, tb, holder)));

    const pop = h('div');
    const maxS = Math.max(1, ...popular.map((p) => Number(p.times_sold) || 0));
    if (!popular.length) pop.appendChild(h('span', { class: 'muted', text: 'No sales tracked yet.' }));
    for (const p of popular) pop.appendChild(h('div', { class: 'hbar' }, h('span', { class: 'nm', text: p.item_name }), meter(((Number(p.times_sold) || 0) / maxS) * 100), h('span', { class: 'num tnum', text: num(p.times_sold) })));

    const item = h('input', { type: 'text', maxlength: '50', placeholder: 'item_name', list: 'stockItems', 'aria-label': 'Item name', autocomplete: 'off' });
    const dl = h('datalist', { id: 'stockItems' }, stock.map((s) => h('option', { value: s.name })));
    const qty = h('input', { type: 'number', min: '1', step: '1', value: '10', 'aria-label': 'Quantity' });
    const req = h('button', { class: 'btn', type: 'button', text: 'Request' });
    req.addEventListener('click', async () => { const q = Math.floor(Number(qty.value) || 0); if (!item.value.trim() || q <= 0) { toast('Item name and quantity are required.', 'error'); return; } req.disabled = true; const ok = await act('requestPurchase', { itemName: item.value.trim(), quantity: q }); req.disabled = false; if (ok) renderView(); });
    root.appendChild(h('div', { class: 'grid cols-2' }, card('Top sellers', pop), card('Request supplies', h('div', { class: 'stack-sm' }, dl, h('div', { class: 'grid cols-2' }, field('Item', item), field('Quantity', qty)), h('div', { class: 'row end' }, req), h('span', { class: 'hint', text: 'Requests go to a manager. Approved orders are paid from checking at the tracked unit cost.' })))));

    const oc = [
        { key: 'id', label: '#', render: (o) => h('span', { class: 'mono faint', text: '#' + o.id }) },
        { key: 'item', label: 'Item', render: (o) => o.item_name },
        { key: 'qty', label: 'Qty', num: true, render: (o) => num(o.quantity) },
        { key: 'cost', label: 'Cost', num: true, render: (o) => money((Number(o.quantity) || 0) * (Number(o.unit_cost) || 0)) },
        { key: 'by', label: 'Requested by', render: (o) => nameOf(o.requested_by) },
        { key: 'when', label: 'When', render: (o) => ago(o.created_ms) },
        { key: 'st', label: 'Status', render: (o) => statusTag(o.status) },
        { key: 'act', label: '', actions: true, render: (o) => {
            if (o.status !== 'pending') return '';
            const box = h('span');
            const ok = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Approve' }); ok.addEventListener('click', () => approveOrderModal(o)); box.appendChild(ok);
            const no = h('button', { class: 'btn btn-sm', type: 'button', text: 'Reject' }); no.addEventListener('click', () => confirmAct({ title: 'Reject order #' + o.id + '?', confirmText: 'Reject', danger: true, run: async () => { const r = await act('resolvePurchaseOrder', { orderId: o.id, approve: false }); if (!r) return false; renderView(); } })); box.appendChild(no);
            return box;
        } },
    ];
    root.appendChild(card('Purchase orders', po.length ? table(oc, po) : empty('No purchase orders yet')));
    return root;
};
function thresholdModal(s, cur) {
    const inp = h('input', { type: 'number', min: '0', step: '1', value: String(cur ? cur.threshold : (cfg().defaultLowStock || 10)), 'aria-label': 'Low stock limit' });
    confirmAct({ title: 'Low stock limit for ' + (s.label || s.name), lead: 'Flag this item when the stash holds this many or fewer.', confirmText: 'Save', body: field('Limit (units)', inp),
        run: async () => { const v = Math.floor(Number(inp.value)); if (isNaN(v) || v < 0) { toast('Enter zero or more.', 'error'); return false; } const ok = await act('setLowStockThreshold', { itemName: s.name, threshold: v }); if (!ok) return false; renderView(); } });
}
function approveOrderModal(o) {
    const qty = h('input', { type: 'number', min: '1', step: '1', value: String(o.quantity), 'aria-label': 'Quantity' });
    const prev = h('div');
    const calc = () => { const q = Math.floor(Number(qty.value) || 0); clear(prev); prev.appendChild(previewBox([['Unit cost', money(o.unit_cost)], ['Quantity', num(q)], ['Charged to checking', money(q * (Number(o.unit_cost) || 0))]])); };
    qty.addEventListener('input', calc); calc();
    confirmAct({ title: 'Approve order #' + o.id, lead: o.item_name + ' requested by ' + nameOf(o.requested_by) + '. You can adjust the quantity.', confirmText: 'Approve and pay', body: h('div', { class: 'stack-sm' }, field('Quantity', qty), prev),
        run: async () => { const q = Math.floor(Number(qty.value) || 0); if (q <= 0) { toast('Quantity must be above zero.', 'error'); return false; } const ok = await act('resolvePurchaseOrder', { orderId: o.id, approve: true, quantity: q }); if (!ok) return false; reloadAll(); } });
}

/* ---------- schedule ---------- */

function mondayOf(offsetWeeks) {
    const d = new Date(); d.setHours(0, 0, 0, 0);
    const dow = (d.getDay() + 6) % 7;
    d.setDate(d.getDate() - dow + offsetWeeks * 7);
    return d;
}
function sameDay(ms, d) { const x = new Date(ms); return x.getFullYear() === d.getFullYear() && x.getMonth() === d.getMonth() && x.getDate() === d.getDate(); }
function hourLabel(ms) { return new Date(ms).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' }).replace(':00', '').replace(' ', '').toLowerCase(); }

VIEWS.schedule = async function (tok) {
    const [shifts, leave] = await Promise.all([orgCall('getSchedule'), orgCall('getLeaveRequests')]);
    if (tok !== S.token) return null;
    const rows = arr(shifts), leaves = arr(leave);
    const root = h('div', { class: 'stack' });
    const mon = mondayOf(S.ui.weekOffset);
    const days = []; for (let i = 0; i < 7; i++) { const d = new Date(mon); d.setDate(d.getDate() + i); days.push(d); }
    const today = new Date();
    const end = days[6];
    const nav = h('div', { class: 'toolbar' });
    const prev = h('button', { class: 'btn btn-sm', type: 'button', text: 'Previous' }); prev.addEventListener('click', () => { S.ui.weekOffset--; renderView(); });
    const next = h('button', { class: 'btn btn-sm', type: 'button', text: 'Next' }); next.addEventListener('click', () => { S.ui.weekOffset++; renderView(); });
    const now = h('button', { class: 'btn btn-sm btn-ghost', type: 'button', text: 'This week' }); now.addEventListener('click', () => { S.ui.weekOffset = 0; renderView(); });
    nav.appendChild(prev); nav.appendChild(now); nav.appendChild(next);
    nav.appendChild(h('b', { text: mon.toLocaleDateString('en-US', { month: 'short', day: 'numeric' }) + ' to ' + end.toLocaleDateString('en-US', { month: 'short', day: 'numeric' }) }));
    nav.appendChild(h('span', { class: 'grow' }));
    if (can('scheduling')) { const b = h('button', { class: 'btn btn-primary', type: 'button', text: 'New shift' }); b.addEventListener('click', () => shiftModal()); nav.appendChild(b); }
    root.appendChild(nav);

    const grid = h('div', { class: 'week', role: 'table', 'aria-label': 'Weekly schedule' });
    grid.appendChild(h('div', { class: 'hd', text: 'Employee' }));
    for (const d of days) grid.appendChild(h('div', { class: 'hd' + (sameDay(d.getTime(), today) ? ' today' : ''), text: d.toLocaleDateString('en-US', { weekday: 'short', day: 'numeric' }) }));
    const people = roster().slice().sort((a, b) => a.name.localeCompare(b.name));
    const known = new Set(people.map((p) => p.citizenid));
    for (const s of rows) if (!known.has(s.citizenid)) { known.add(s.citizenid); people.push({ citizenid: s.citizenid, name: nameOf(s.citizenid) }); }
    if (!people.length) grid.appendChild(h('div', { class: 'nm', text: 'No staff' }));
    for (const p of people) {
        grid.appendChild(h('div', { class: 'nm', text: p.name }));
        for (const d of days) {
            const cell = h('div');
            for (const s of rows.filter((x) => x.citizenid === p.citizenid && sameDay(Number(x.starts_ms), d))) cell.appendChild(h('span', { class: 'shift ' + s.status, title: titleCase(s.status), text: hourLabel(Number(s.starts_ms)) + ' - ' + hourLabel(Number(s.ends_ms)) }));
            grid.appendChild(cell);
        }
    }
    root.appendChild(grid);
    root.appendChild(h('div', { class: 'legend' }, h('span', null, h('i', { style: 'background:#d99a3a' }), 'Scheduled'), h('span', null, h('i', { style: 'background:#86d3a8' }), 'Accepted'), h('span', null, h('i', { style: 'background:#e9c46a' }), 'Swap requested'), h('span', { class: 'faint', text: 'Past shifts drop off the board after a day.' })));

    const lc = [
        { key: 'who', label: 'Employee', render: (r) => who(nameOf(r.citizenid)) },
        { key: 'range', label: 'Dates', render: (r) => dateOnly(r.starts_ms) + ' to ' + dateOnly(r.ends_ms) },
        { key: 'why', label: 'Reason', render: (r) => r.reason || '' },
        { key: 'st', label: 'Status', render: (r) => statusTag(r.status) },
        { key: 'act', label: '', actions: true, render: (r) => {
            if (r.status !== 'pending' || !can('scheduling')) return '';
            const box = h('span');
            const a = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Approve' }); a.addEventListener('click', async () => { if (await act('resolveLeaveRequest', { requestId: r.id, approve: true })) renderView(); }); box.appendChild(a);
            const d = h('button', { class: 'btn btn-sm', type: 'button', text: 'Deny' }); d.addEventListener('click', async () => { if (await act('resolveLeaveRequest', { requestId: r.id, approve: false })) renderView(); }); box.appendChild(d);
            return box;
        } },
    ];
    root.appendChild(card(can('scheduling') ? 'Leave requests' : 'Your leave requests', leaves.length ? table(lc, leaves) : empty('No leave requests')));
    return root;
};
function shiftModal() {
    const people = roster().slice().sort((a, b) => a.name.localeCompare(b.name));
    const sel = selectEl(people.map((p) => [p.citizenid, p.name]), people[0] && people[0].citizenid);
    const d = new Date(); const iso = d.getFullYear() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
    const date = h('input', { type: 'date', value: iso, 'aria-label': 'Date' });
    const st = h('input', { type: 'time', value: '18:00', 'aria-label': 'Start' }), en = h('input', { type: 'time', value: '22:00', 'aria-label': 'End' });
    confirmAct({
        title: 'Create a shift', lead: 'The employee is notified if they are online. An end time earlier than the start runs overnight.', confirmText: 'Create shift',
        body: h('div', { class: 'stack-sm' }, field('Employee', sel), field('Date', date), h('div', { class: 'grid cols-2' }, field('Start', st), field('End', en))),
        run: async () => {
            if (!sel.value || !date.value || !st.value || !en.value) { toast('Fill in every field.', 'error'); return false; }
            const a = new Date(date.value + 'T' + st.value).getTime(); let b = new Date(date.value + 'T' + en.value).getTime();
            if (isNaN(a) || isNaN(b)) { toast('That date or time is not valid.', 'error'); return false; }
            if (b <= a) b += 86400000;
            const ok = await act('createShift', { citizenid: sel.value, startsAt: a, endsAt: b });
            if (!ok) return false; renderView();
        },
    });
}

/* ---------- applications ---------- */

VIEWS.applications = async function (tok) {
    const rows = arr(await orgCall('getApplications'));
    if (tok !== S.token) return null;
    const stages = [['pending', 'New'], ['interview', 'Reviewing'], ['accepted', 'Accepted'], ['denied', 'Declined']];
    const root = h('div', { class: 'stack' });
    root.appendChild(h('div', { class: 'grid cols-4' }, stages.map((s) => kpi(s[1], String(rows.filter((r) => r.status === s[0]).length), s[0] === 'pending' ? 'Waiting for a first look' : s[0] === 'interview' ? 'In interview' : 'Latest 100'))));
    const board = h('div', { class: 'board' });
    for (const [key, label] of stages) {
        const list = rows.filter((r) => r.status === key);
        const col = h('div', { class: 'col' }, h('div', { class: 'col-h' }, h('h3', { text: label }), tag(String(list.length))));
        if (!list.length) col.appendChild(h('div', { class: 'muted', style: 'padding:10px 4px;font-size:12.5px', text: 'Nothing here' }));
        for (const a of list) {
            const acts = h('div', { class: 'row', style: 'gap:6px' });
            const det = h('button', { class: 'btn btn-sm', type: 'button', text: 'Details' }); det.addEventListener('click', () => appDetails(a)); acts.appendChild(det);
            if (key === 'pending') { const b = h('button', { class: 'btn btn-sm', type: 'button', text: 'Review' }); b.addEventListener('click', async () => { if (await act('resolveApplication', { applicationId: a.id, status: 'interview' })) renderView(); }); acts.appendChild(b); }
            if (key === 'pending' || key === 'interview') {
                const ok = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Accept' }); ok.addEventListener('click', () => appDecision(a, 'accepted')); acts.appendChild(ok);
                const no = h('button', { class: 'btn btn-sm btn-danger', type: 'button', text: 'Decline' }); no.addEventListener('click', () => appDecision(a, 'denied')); acts.appendChild(no);
            }
            col.appendChild(h('div', { class: 'appcard' }, h('div', { class: 'nm', text: a.applicant_name }), h('div', { class: 'meta', text: (a.age ? 'Age ' + a.age + '  -  ' : '') + (a.availability || 'Availability not given') + '  -  ' + ago(a.created_ms) }), h('p', { text: a.experience || 'No experience listed.' }), a.review_notes ? h('p', { class: 'muted', style: 'font-size:12.5px;overflow-wrap:anywhere', text: 'Note: ' + a.review_notes }) : null, acts));
        }
        board.appendChild(col);
    }
    root.appendChild(board);
    return root;
};
function appDetails(a) {
    let answers = {};
    try { answers = typeof a.answers === 'string' ? JSON.parse(a.answers || '{}') : obj(a.answers); } catch (e) { answers = {}; }
    const body = h('div', { class: 'stack-sm' },
        h('div', { class: 'preview' }, h('span', { class: 'k', text: 'Age' }), h('span', { class: 'v', text: a.age ? String(a.age) : '-' }), h('span', { class: 'k', text: 'Availability' }), h('span', { class: 'v', text: a.availability || '-' }), h('span', { class: 'k', text: 'Applied' }), h('span', { class: 'v', text: dateTime(a.created_ms) }), h('span', { class: 'k', text: 'Stage' }), h('span', { class: 'v', text: titleCase(a.status === 'denied' ? 'declined' : a.status) })),
        card('Experience', h('p', { text: a.experience || 'None given.', style: 'overflow-wrap:anywhere' })));
    const keys = Object.keys(answers);
    if (keys.length) body.appendChild(card('Answers', h('div', { class: 'list' }, keys.map((k) => h('div', { class: 'list-item' }, h('span', { class: 'text' }, h('b', { text: k + ': ' }), String(answers[k])))))));
    const decided = a.status === 'accepted' || a.status === 'denied';
    const ta = h('textarea', { maxlength: '500', rows: '3', placeholder: 'Reviewer note, visible to managers only', 'aria-label': 'Reviewer note' });
    ta.value = a.review_notes || '';
    if (decided) ta.readOnly = true;
    const noteHint = a.reviewed_by ? 'Last updated by ' + a.reviewed_by : 'No note yet';
    body.appendChild(card('Reviewer notes', h('div', { class: 'stack-sm' }, ta, h('span', { class: 'hint', text: noteHint }))));
    const actions = [{ label: 'Close' }];
    if (!decided) {
        actions.push({ label: 'Save note', kind: 'primary', primary: true, run: async () => {
            const ok = await act('setApplicationNotes', { applicationId: a.id, notes: ta.value });
            if (!ok) return false;
            a.review_notes = ta.value; renderView();
        } });
    }
    openModal({ title: a.applicant_name, lead: 'Citizen ' + a.citizenid, body, actions });
}
function appDecision(a, status) {
    const yes = status === 'accepted';
    const ta = h('textarea', { maxlength: '500', rows: '3', placeholder: 'Optional. Kept on the application and shown to the applicant if they are online', 'aria-label': 'Note' });
    ta.value = a.review_notes || '';
    confirmAct({
        title: (yes ? 'Accept ' : 'Decline ') + a.applicant_name + '?', danger: !yes, confirmText: yes ? 'Accept and hire' : 'Decline',
        lead: yes ? 'They are hired at grade 0 right now if they are online. If they are offline the application is marked accepted but you will need to hire them later.' : 'They are told their application was declined.',
        body: field('Note', ta),
        run: async () => { const ok = await act('resolveApplication', { applicationId: a.id, status, notes: ta.value }); if (!ok) return false; reloadAll(); },
    });
}

/* ---------- performance ---------- */

VIEWS.performance = async function () {
    const model = peopleModel().slice();
    const root = h('div', { class: 'stack' });
    const reviewed = model.filter((r) => r.score !== null && r.reviews);
    const avg = reviewed.length ? reviewed.reduce((a, r) => a + r.score, 0) / reviewed.length : null;
    root.appendChild(h('div', { class: 'grid cols-4' },
        kpi('Company rating', Number(S.boot.business.rating || 5).toFixed(1) + ' / 5', 'Average of all staff reviews'),
        kpi('Crew average', avg === null ? 'No reviews' : avg.toFixed(1) + ' / 5', reviewed.length + ' of ' + model.length + ' reviewed'),
        kpi('Warnings on record', String(model.reduce((a, r) => a + r.warns, 0)), 'Across current staff'),
        kpi('Awards earned', String(model.reduce((a, r) => a + r.awards, 0)), 'Across current staff')));
    const holder = h('div', { class: 'grid cols-3' });
    const draw = () => {
        clear(holder);
        const q = S.ui.empQ.trim().toLowerCase();
        const list = model.filter((r) => !q || r.e.name.toLowerCase().includes(q)).sort((a, b) => (b.score === null ? -1 : b.score) - (a.score === null ? -1 : a.score));
        if (!list.length) { holder.appendChild(empty('No one matches')); return; }
        for (const r of list) {
            const open = h('button', { class: 'btn btn-sm', type: 'button', text: can('edit_employees') ? 'Open profile' : 'View' });
            open.addEventListener('click', () => openProfile(r.e.citizenid));
            holder.appendChild(h('div', { class: 'card stack-sm' }, who(r.e.name, h('span', { class: 'sub', text: r.e.gradeName })), scoreBadge(r.score, r.reviews),
                h('div', { class: 'row' }, r.warns ? tag(r.warns + ' warning' + (r.warns === 1 ? '' : 's'), 'bad') : tag('Clean record', 'ok'), r.awards ? tag(r.awards + ' award' + (r.awards === 1 ? '' : 's'), 'accent') : null), can('edit_employees') || (S.myCid && r.e.citizenid === S.myCid) ? open : null));
        }
    };
    root.appendChild(h('div', { class: 'toolbar' }, searchBox(S.ui.empQ, 'Search employees', (v) => { S.ui.empQ = v; draw(); })));
    draw(); root.appendChild(holder);
    const cat = obj(cfg().achievements);
    root.appendChild(card('Award catalogue', h('div', { class: 'row' }, Object.keys(cat).map((k) => tag(cat[k], 'accent'))), h('span', { class: 'hint', text: 'Awarded from a staff profile' })));
    return root;
};

/* ---------- announcements ---------- */

VIEWS.announcements = async function (tok) {
    const rows = arr(await orgCall('getAnnouncements'));
    if (tok !== S.token) return null;
    const root = h('div', { class: 'stack' });
    if (can('announcements')) {
        const ta = h('textarea', { maxlength: '400', placeholder: 'Write a message for everyone on duty...', 'aria-label': 'Announcement' });
        const cnt = h('span', { class: 'hint', text: '0 / 400' });
        ta.addEventListener('input', () => { cnt.textContent = ta.value.length + ' / 400'; });
        const post_ = h('button', { class: 'btn btn-primary', type: 'button', text: 'Review and send' });
        post_.addEventListener('click', () => {
            const msg = ta.value.trim(); if (!msg) { toast('Write a message first.', 'error'); return; }
            confirmAct({ title: 'Send announcement?', lead: 'Every online employee gets this as a pop-up and notification. It is also saved here' + (cfg().discordEnabled ? ' and posted to Discord if a webhook is set.' : '.'), confirmText: 'Send',
                body: h('div', { class: 'notice', style: 'white-space:pre-wrap', text: msg }),
                run: async () => { const ok = await act('postAnnouncement', { message: msg }); if (!ok) return false; renderView(); } });
        });
        root.appendChild(card('New announcement', h('div', { class: 'stack-sm' }, ta, h('div', { class: 'row between' }, cnt, post_))));
    }
    const list = h('div', { class: 'list' });
    if (!rows.length) list.appendChild(empty('Nothing announced yet', 'Messages you send will be kept here.'));
    for (const a of rows) list.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text', style: 'white-space:pre-wrap', text: a.message }), h('span', { class: 'when', text: nameOf(a.author) + '  -  ' + ago(a.created_ms) })));
    root.appendChild(card('Recent announcements', list));
    return root;
};

/* ---------- permissions ---------- */

VIEWS.permissions = async function (tok) {
    const ranks = arr(await orgCall('getRankPermissions'));
    if (tok !== S.token) return null;
    S.grades = ranks.map((r) => ({ grade: r.grade, name: r.name, isboss: r.isboss }));
    const keys = arr(cfg().permissions).length ? cfg().permissions : Object.keys(PERM_INFO);
    const root = h('div', { class: 'stack' });
    root.appendChild(notice(isShared() ? 'Owners always have every permission. These settings apply to all other members.' : 'Bosses always have every permission. Changes apply to the grade straight away, including anyone currently working.'));
    if (!ranks.length) { root.appendChild(empty('No grades found')); return root; }
    for (const r of ranks) {
        const state = {}; for (const k of keys) state[k] = r.isboss ? true : obj(r.permissions)[k] === true;
        const orig = Object.assign({}, state);
        const grid = h('div', { class: 'perm-grid' });
        const save = h('button', { class: 'btn btn-primary btn-sm', type: 'button', text: 'Save', disabled: true });
        const inputs = {};
        const dirty = () => { const d = keys.some((k) => state[k] !== orig[k]); save.disabled = !d; for (const k of keys) inputs[k].parentNode.classList.toggle('dirty', state[k] !== orig[k]); };
        for (const k of keys) {
            const info = PERM_INFO[k] || [titleCase(k), ''];
            const cb = h('input', { type: 'checkbox', checked: state[k], disabled: r.isboss, 'aria-label': info[0] + ' for ' + r.name });
            cb.addEventListener('change', () => { state[k] = cb.checked; dirty(); });
            inputs[k] = cb;
            grid.appendChild(h('label', { class: 'perm' + (r.isboss ? ' locked' : '') }, cb, h('span', null, h('b', { text: info[0] }), h('small', { text: info[1] }))));
        }
        const all = h('button', { class: 'btn btn-ghost btn-sm', type: 'button', text: 'Grant all' }); all.addEventListener('click', () => { for (const k of keys) { state[k] = true; inputs[k].checked = true; } dirty(); });
        const none = h('button', { class: 'btn btn-ghost btn-sm', type: 'button', text: 'Clear' }); none.addEventListener('click', () => { for (const k of keys) { state[k] = false; inputs[k].checked = false; } dirty(); });
        save.addEventListener('click', async () => { save.disabled = true; const ok = await act('setRankPermissions', { grade: r.grade, permissions: Object.assign({}, state) }); if (ok) reloadAll(); else save.disabled = false; });
        root.appendChild(h('section', { class: 'card' }, h('div', { class: 'card-head' }, h('div', { class: 'row', style: 'gap:8px' }, h('h2', { text: isShared() ? 'Members' : 'Grade ' + r.grade + ' - ' + r.name }), r.isboss ? tag('Boss, all permissions', 'boss') : null),
            r.isboss ? h('span') : h('div', { class: 'row', style: 'gap:6px' }, all, none, save)), grid));
    }
    return root;
};

/* ---------- settings ---------- */

VIEWS.settings = async function (tok) {
    const b = await orgCall('getBusinessSettings');
    if (tok !== S.token) return null;
    if (!b) return notice('Settings are not available.', 'bad');
    const root = h('div', { class: 'stack' });
    if (isShared()) {
        const label = h('input', { type: 'text', maxlength: '60', value: b.label || '', 'aria-label': 'Account name' });
        const save = h('button', { class: 'btn btn-primary', type: 'button', text: 'Rename account' });
        save.addEventListener('click', async () => { if (!label.value.trim()) { toast('Enter a name.', 'error'); return; } save.disabled = true; const ok = await act('renameSharedAccount', { orgName: S.org.name, label: label.value.trim() }); save.disabled = false; if (ok) reloadAll(); });
        root.appendChild(card('Account', h('div', { class: 'stack-sm' }, field('Name', label), h('div', { class: 'row end' }, save))));
        if (isBoss()) {
            const del = h('button', { class: 'btn btn-danger', type: 'button', text: 'Close this account' });
            del.addEventListener('click', () => {
                const typed = h('input', { type: 'text', placeholder: b.label, 'aria-label': 'Type the account name to confirm', autocomplete: 'off' });
                const m = confirmAct({ title: 'Close ' + b.label + '?', lead: 'The checking balance is paid out to your bank and every member loses access. This cannot be undone.', danger: true, confirmText: 'Close account',
                    body: field('Type the account name to confirm', typed),
                    run: async () => { if (typed.value.trim() !== b.label) { toast('The name does not match.', 'error'); return false; } const ok = await act('deleteSharedAccount', { orgName: S.org.name }); if (!ok) return false; closeConsole(); } });
            });
            root.appendChild(card('Danger zone', h('div', { class: 'row between' }, h('span', { class: 'muted', text: 'Closing refunds the checking balance to the owner.' }), del)));
        }
        return root;
    }

    const f = {
        label: h('input', { type: 'text', maxlength: '100', value: b.label || '', 'aria-label': 'Company name' }),
        desc: h('textarea', { maxlength: '500', 'aria-label': 'Description' }),
        color: h('input', { type: 'text', maxlength: '9', value: safeColor(b.color) || '#d99a3a', 'aria-label': 'Brand colour hex' }),
        picker: h('input', { type: 'color', value: (safeColor(b.color) || '#d99a3a').slice(0, 7), 'aria-label': 'Pick colour' }),
        logo: h('input', { type: 'text', maxlength: '255', value: b.logo_url || '', placeholder: 'https://...', 'aria-label': 'Logo URL' }),
        banner: h('input', { type: 'text', maxlength: '255', value: b.banner_url || '', placeholder: 'https://...', 'aria-label': 'Banner URL' }),
        open: h('input', { type: 'number', min: '0', max: '24', step: '1', value: String(b.opening_hour ?? 0), 'aria-label': 'Opening hour' }),
        close: h('input', { type: 'number', min: '0', max: '24', step: '1', value: String(b.closing_hour ?? 24), 'aria-label': 'Closing hour' }),
        tax: h('input', { type: 'number', min: '0', max: '100', step: '0.5', value: String(Number(b.tax_percent) || 0), 'aria-label': 'Tax percent' }),
        hook: h('input', { type: 'password', maxlength: '255', placeholder: b.discord_webhook_set ? 'A webhook is configured. Paste a new URL to replace it.' : 'https://discord.com/api/webhooks/...', 'aria-label': 'Discord webhook URL', autocomplete: 'off' }),
        clearHook: h('input', { type: 'checkbox', 'aria-label': 'Remove the stored webhook' }),
    };
    f.desc.value = b.description || '';
    f.picker.addEventListener('input', () => { f.color.value = f.picker.value; });
    f.color.addEventListener('input', () => { if (safeColor(f.color.value) && f.color.value.length === 7) f.picker.value = f.color.value; });

    const save = h('button', { class: 'btn btn-primary', type: 'button', text: 'Save settings' });
    save.addEventListener('click', async () => {
        const color = f.color.value.trim();
        if (!f.label.value.trim()) { toast('The company needs a name.', 'error'); return; }
        if (color && !safeColor(color)) { toast('Colour must look like #d99a3a.', 'error'); return; }
        const oh = Math.floor(Number(f.open.value)), ch = Math.floor(Number(f.close.value)), tx = Number(f.tax.value);
        if (isNaN(oh) || isNaN(ch) || oh < 0 || ch > 24 || oh > 24 || isNaN(tx) || tx < 0 || tx > 100) { toast('Check the hours (0 to 24) and the tax (0 to 100).', 'error'); return; }
        const payload = { label: f.label.value.trim(), description: f.desc.value, color: color || '#d99a3a', logoUrl: f.logo.value.trim(), bannerUrl: f.banner.value.trim(), openingHour: oh, closingHour: ch, taxPercent: tx };
        if (f.clearHook.checked) payload.discordWebhook = '';
        else if (f.hook.value.trim()) payload.discordWebhook = f.hook.value.trim();
        save.disabled = true;
        const ok = await act('updateBusinessSettings', payload);
        save.disabled = false;
        if (ok) reloadAll();
    });

    root.appendChild(h('div', { class: 'grid cols-2' },
        card('Identity', h('div', { class: 'stack-sm' }, field('Company name', f.label), field('Description', f.desc), h('div', { class: 'row' }, h('div', { class: 'grow' }, field('Brand colour', f.color)), h('div', null, h('span', { class: 'field-label', text: 'Pick' }), f.picker)), field('Logo URL', f.logo, 'https links only; shown in the rail.'), field('Banner URL', f.banner))),
        h('div', { class: 'stack' },
            card('Operations', h('div', { class: 'grid cols-3' }, field('Opens (hour)', f.open), field('Closes (hour)', f.close), field('Sales tax (%)', f.tax))),
            cfg().discordEnabled === false ? null : card('Discord log', h('div', { class: 'stack-sm' }, field('Webhook URL', f.hook, 'Write-only. The stored URL is never shown or sent back to the console.'), h('label', { class: 'row', style: 'gap:8px' }, f.clearHook, h('span', { class: 'muted', text: 'Remove the stored webhook' })))))));
    root.appendChild(h('div', { class: 'row end' }, save));
    return root;
};

/* ---------- my desk ---------- */

VIEWS.mydesk = async function (tok) {
    const [invs, shifts, sched, leave, pay, hrs] = await Promise.all([server('getMyInvoices'), orgCall('getMyShifts'), orgCall('getSchedule'), orgCall('getLeaveRequests'), orgCall('getPayrollHistory'), orgCall('getEmployeeHours')]);
    if (tok !== S.token) return null;
    const my = arr(shifts);
    if (my[0] && my[0].citizenid) S.myCid = my[0].citizenid;
    const root = h('div', { class: 'stack' });
    const mh = obj(hrs);
    root.appendChild(h('div', { class: 'grid cols-3' }, kpi('Hours today', hours(mh.secondsToday), S.myClock ? 'On the clock now' : 'Off the clock'), kpi('Hours all time', hours(mh.secondsTotal), 'With this company'), kpi('Upcoming shifts', String(my.length), 'Assigned to you')));

    /* invoices addressed to me */
    const ic = [
        { key: 'from', label: 'From', render: (r) => r.label || r.org_name },
        { key: 'why', label: 'For', render: (r) => r.reason },
        { key: 'amt', label: 'Amount', num: true, render: (r) => h('b', { text: money(r.amount) }) },
        { key: 'due', label: 'Due', render: (r) => dateOnly(r.due_at) },
        { key: 'act', label: '', actions: true, render: (r) => {
            const box = h('span');
            const pay_ = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Pay' });
            pay_.addEventListener('click', () => confirmAct({ title: 'Pay ' + money(r.amount) + '?', lead: 'Paid from your bank to ' + (r.label || r.org_name) + ' for: ' + r.reason, confirmText: 'Pay invoice', run: async () => { const ok = await act('payMyInvoice', { invoiceId: r.id }, true); if (!ok) return false; renderView(); } }));
            const dec = h('button', { class: 'btn btn-sm', type: 'button', text: 'Decline' });
            dec.addEventListener('click', () => confirmAct({ title: 'Decline this invoice?', lead: (r.label || r.org_name) + ' will be told you declined.', danger: true, confirmText: 'Decline', run: async () => { const ok = await act('declineMyInvoice', { invoiceId: r.id }, true); if (!ok) return false; renderView(); } }));
            box.appendChild(pay_); box.appendChild(dec); return box;
        } },
    ];
    root.appendChild(card('Invoices to pay', arr(invs).length ? table(ic, arr(invs)) : empty('You have no open invoices')));

    /* shifts */
    const swaps = S.myCid ? arr(sched).filter((s) => s.status === 'swap_requested' && s.swap_with === S.myCid) : [];
    const sc = [
        { key: 'when', label: 'Shift', render: (s) => dateTime(s.starts_ms) + ' - ' + hourLabel(Number(s.ends_ms)) },
        { key: 'st', label: 'Status', render: (s) => statusTag(s.status) },
        { key: 'act', label: '', actions: true, render: (s) => {
            const box = h('span');
            if (s.status === 'scheduled') { const a = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Accept' }); a.addEventListener('click', async () => { if (await act('acceptShift', { shiftId: s.id }, true)) renderView(); }); box.appendChild(a); }
            if (s.status === 'scheduled' || s.status === 'accepted') { const w = h('button', { class: 'btn btn-sm', type: 'button', text: 'Swap' }); w.addEventListener('click', () => swapModal(s)); box.appendChild(w); }
            return box;
        } },
    ];
    root.appendChild(card('My shifts', my.length ? table(sc, my) : empty('No upcoming shifts')));
    if (swaps.length) {
        const list = h('div', { class: 'list' });
        for (const s of swaps) { const a = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Take the shift' }); a.addEventListener('click', async () => { if (await act('acceptShiftSwap', { shiftId: s.id }, true)) renderView(); }); list.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text', text: nameOf(s.citizenid) + ' wants to swap: ' + dateTime(s.starts_ms) + ' - ' + hourLabel(Number(s.ends_ms)) }), a)); }
        root.appendChild(card('Swap offers for you', list));
    } else if (!S.myCid) {
        const sid = h('input', { type: 'number', min: '1', step: '1', placeholder: 'Shift #', 'aria-label': 'Shift number', style: 'width:120px' });
        const b = h('button', { class: 'btn btn-sm', type: 'button', text: 'Accept swap' });
        b.addEventListener('click', async () => { if (!sid.value) return; if (await act('acceptShiftSwap', { shiftId: Number(sid.value) }, true)) renderView(); });
        root.appendChild(card('Accept a swap offer', h('div', { class: 'row' }, sid, b)));
    }

    /* leave */
    const from = h('input', { type: 'date', 'aria-label': 'Leave from' }), to = h('input', { type: 'date', 'aria-label': 'Leave until' }), why = h('input', { type: 'text', maxlength: '200', placeholder: 'Reason', 'aria-label': 'Reason' });
    const ask = h('button', { class: 'btn btn-primary', type: 'button', text: 'Request leave' });
    ask.addEventListener('click', async () => {
        if (!from.value || !to.value) { toast('Pick both dates.', 'error'); return; }
        const a = new Date(from.value + 'T00:00').getTime(), b = new Date(to.value + 'T23:59').getTime();
        if (b <= a) { toast('The end date must be after the start.', 'error'); return; }
        ask.disabled = true; const ok = await act('requestLeave', { startsAt: a, endsAt: b, reason: why.value.trim() }); ask.disabled = false; if (ok) renderView();
    });
    const myLeave = arr(leave).filter((l) => !S.myCid || l.citizenid === S.myCid);
    const lc = [{ key: 'd', label: 'Dates', render: (l) => dateOnly(l.starts_ms) + ' to ' + dateOnly(l.ends_ms) }, { key: 'r', label: 'Reason', render: (l) => l.reason || '' }, { key: 's', label: 'Status', render: (l) => statusTag(l.status) }];
    root.appendChild(card('Leave', h('div', { class: 'stack-sm' }, h('div', { class: 'grid cols-3' }, field('From', from), field('Until', to), field('Reason', why)), h('div', { class: 'row end' }, ask), myLeave.length ? table(lc, myLeave) : null)));

    /* pay slips */
    const pc = [
        { key: 'd', label: 'Date', render: (r) => dateTime(r.date_ms) },
        { key: 'h', label: 'Hours', num: true, render: (r) => (Number(r.hours) || 0).toFixed(2) },
        { key: 'r', label: 'Rate', num: true, render: (r) => money(r.hourly_pay) + '/h' },
        { key: 'o', label: 'Overtime', num: true, render: (r) => money(r.overtime) },
        { key: 'b', label: 'Bonus', num: true, render: (r) => money(r.bonus) },
        { key: 't', label: 'Paid', num: true, render: (r) => h('b', { text: money(r.total) }) },
    ];
    root.appendChild(card('Pay slips', arr(pay).length ? table(pc, arr(pay)) : empty('No payroll yet')));
    return root;
};
function swapModal(s) {
    const people = roster().filter((e) => e.citizenid !== S.myCid);
    if (!people.length) { toast('There is nobody to swap with.', 'error'); return; }
    const sel = selectEl(people.map((p) => [p.citizenid, p.name]), people[0].citizenid);
    confirmAct({ title: 'Offer this shift to a colleague', lead: dateTime(s.starts_ms) + ' - ' + hourLabel(Number(s.ends_ms)), confirmText: 'Send offer', body: field('Colleague', sel),
        run: async () => { const ok = await act('requestShiftSwap', { shiftId: s.id, swapWithCitizenId: sel.value }, true); if (!ok) return false; renderView(); } });
}

/* ---------- shared account picker (/sharedaccounts) ---------- */

async function openPicker() {
    const root = $('picker');
    root.classList.remove('hidden');
    const draw = async () => {
        clear(root);
        const list = h('div', { class: 'list' }, h('div', { class: 'muted', text: 'Loading...' }));
        const close = h('button', { class: 'btn', type: 'button', text: 'Close' });
        close.addEventListener('click', closePicker);
        const make = h('button', { class: 'btn btn-primary', type: 'button', text: 'New account' });
        make.addEventListener('click', () => createSharedModal(draw));
        root.appendChild(h('div', { class: 'modal', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Shared accounts' }, h('h2', { text: 'Shared accounts' }), h('p', { class: 'lead', text: 'Pooled money you share with other players.' }), h('div', { class: 'body' }, list), h('div', { class: 'row end' }, make, close)));
        const accounts = arr(await server('getMySharedAccounts'));
        clear(list);
        if (!accounts.length) list.appendChild(empty('No shared accounts yet', 'Open one and invite your friends.'));
        for (const a of accounts) {
            const o = h('button', { class: 'btn btn-sm btn-primary', type: 'button', text: 'Open' });
            o.addEventListener('click', () => { root.classList.add('hidden'); post('openSharedAccount', { orgName: a.orgName }); });
            list.appendChild(h('div', { class: 'list-item' }, h('span', { class: 'text' }, a.label + ' ', tag(titleCase(a.role), a.role === 'owner' ? 'boss' : '')), h('span', { class: 'row' }, h('b', { class: 'tnum', text: money(a.balance) }), o)));
        }
    };
    await draw();
}
function closePicker() { $('picker').classList.add('hidden'); clear($('picker')); closeAllModals(); post('closeManagement', {}); }

/* ---------- lifecycle ---------- */

async function openConsole(type, name) {
    closeAllModals();
    $('picker').classList.add('hidden');
    S.org = { type, name }; S.boot = null; S.con = null; S.myClock = null; S.myCid = null; S.grades = null; S.tab = 'overview'; lastLoad = 0;
    S.ui.empQ = ''; S.ui.empFilter = 'all'; S.ui.txQ = ''; S.ui.perfQ = ''; S.ui.weekOffset = 0;
    $('app').classList.remove('hidden');
    clear($('view')).appendChild(skeleton());
    clear($('nav')); clear($('sideFoot')); clear($('topChips'));
    $('brandName').textContent = 'Loading...'; $('brandSub').textContent = ''; $('topTitle').textContent = ''; $('topSub').textContent = ''; $('topEyebrow').textContent = '';
    const ok = await loadAll(true);
    if (!S.org || S.org.name !== name) return;
    if (!ok) { accessLost(); return; }
    renderChrome();
    renderView();
}
function hideConsole() {
    closeAllModals();
    if (clockTimer) { clearInterval(clockTimer); clockTimer = null; }
    $('app').classList.add('hidden');
    S.org = null; S.boot = null; S.con = null; S.token++;
}
function closeConsole() { hideConsole(); post('closeManagement', {}); }

let announceTimer = null;
function showAnnouncement(d) {
    if (!d) return;
    const el = clear($('announce'));
    el.appendChild(h('div', { class: 'eyebrow', text: String(d.label || 'Announcement') }));
    el.appendChild(h('p', { text: String(d.message || '') }));
    el.classList.remove('hidden');
    clearTimeout(announceTimer);
    announceTimer = setTimeout(() => el.classList.add('hidden'), 8000);
}

window.addEventListener('message', (ev) => {
    const d = ev.data || {};
    if (d.action === 'open') openConsole(d.orgType, d.orgName);
    else if (d.action === 'close') { hideConsole(); $('picker').classList.add('hidden'); }
    else if (d.action === 'announcement') showAnnouncement(d.data);
    else if (d.action === 'openSharedPicker') { if (!S.org) openPicker(); }
});

document.addEventListener('keydown', (e) => {
    const appOpen = !$('app').classList.contains('hidden'), pickerOpen = !$('picker').classList.contains('hidden');
    if (!appOpen && !pickerOpen) return;
    if (e.key === 'Escape') {
        e.preventDefault();
        if (closeTopModal()) return;
        if (pickerOpen) return closePicker();
        return closeConsole();
    }
    if (!appOpen || S.modals.length) return;
    const t = e.target, typing = t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.tagName === 'SELECT');
    if (typing || e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.key === '/') { if (S.searchEl) { e.preventDefault(); S.searchEl.focus(); } return; }
    if (e.key === 'r' || e.key === 'R') { e.preventDefault(); reloadAll(); return; }
    if (/^[1-9]$/.test(e.key)) { const k = visibleTabs()[Number(e.key) - 1]; if (k) { e.preventDefault(); go(k); } }
});
$('closeBtn').addEventListener('click', closeConsole);
$('refreshBtn').addEventListener('click', reloadAll);

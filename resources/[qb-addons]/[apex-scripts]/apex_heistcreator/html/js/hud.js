/* ============================================================
   APEX HEIST CREATOR, hud.js
   Player-side HUD: the in-heist card (stages, timer, crew, police,
   keypad code, abort), the crew invite card, the idle crew card with
   the nearby-player picker, and the end-of-heist result screen.
   Global: window.HeistHUD.

   Listens (through A.emit('nui:<action>') from app.js, or straight from
   window 'message' when the bus is missing): hud, hudStage, hudTimer,
   keypadCode, crewInvite, crewUpdate, result, focus.

   Every helper from core.js is reached through a local shim with a
   fallback, so this file paints even when `A` is missing a piece.
   Own CSS prefix: .hh-* (HUD) and .rs-* (result). Nothing here carries
   the `.ui` class, so body.closed never hides these surfaces.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A || {};
    var RES = (typeof window.GetParentResourceName === 'function')
        ? window.GetParentResourceName() : 'apex_heistcreator';

    /* ==========================================================
       1. SHIM: A.* with local fallbacks
       ========================================================== */

    function t(s) {
        if (typeof A.t === 'function') { return A.t(s); }
        return s;
    }
    function tf(template) {
        if (typeof A.tf === 'function') { return A.tf.apply(A, arguments); }
        var vals = [].slice.call(arguments, 1), i = 0;
        return String(t(template)).replace(/%s/g, function () {
            return i < vals.length ? String(vals[i++]) : '';
        });
    }
    var ESCMAP = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
    function esc(s) {
        if (typeof A.esc === 'function') { return A.esc(s); }
        return String(s === null || s === undefined ? '' : s)
            .replace(/[&<>"']/g, function (c) { return ESCMAP[c]; });
    }
    function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }

    function appendKids(node, kids) {
        if (kids === null || kids === undefined || kids === false) { return; }
        if (Array.isArray(kids)) {
            for (var i = 0; i < kids.length; i++) { appendKids(node, kids[i]); }
            return;
        }
        if (kids.nodeType) { node.appendChild(kids); return; }
        node.appendChild(document.createTextNode(String(kids)));
    }
    function localEl(tag, o, children) {
        var n = document.createElement(tag || 'div'), k, v;
        o = o || {};
        if (o.cls) { n.className = o.cls; }
        if (o.id) { n.id = o.id; }
        if (o.text !== undefined && o.text !== null) { n.textContent = o.raw ? String(o.text) : t(String(o.text)); }
        if (o.html !== undefined && o.html !== null) { n.innerHTML = o.html; }
        if (o.title) { n.title = o.raw ? o.title : t(o.title); }
        if (o.attrs) {
            for (k in o.attrs) {
                v = o.attrs[k];
                if (v === false || v === null || v === undefined) { continue; }
                n.setAttribute(k, v === true ? '' : String(v));
            }
        }
        if (o.data) { for (k in o.data) { n.dataset[k] = o.data[k]; } }
        if (o.style) {
            if (typeof o.style === 'string') { n.style.cssText = o.style; }
            else { for (k in o.style) { n.style[k] = o.style[k]; } }
        }
        if (o.on) { for (k in o.on) { n.addEventListener(k, o.on[k]); } }
        appendKids(n, children);
        return n;
    }
    function el(tag, o, children) {
        if (typeof A.el === 'function') { return A.el(tag, o, children); }
        return localEl(tag, o, children);
    }

    function send(name, data) {
        if (typeof A.send === 'function') { return A.send(name, data); }
        var body;
        try { body = JSON.stringify(data === undefined ? {} : data); } catch (e) { body = '{}'; }
        return fetch('https://' + RES + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: body
        }).then(function (r) { return r.ok ? r.text() : ''; }).then(function (txt) {
            if (!txt) { return null; }
            try { return JSON.parse(txt); } catch (e) { return txt; }
        }).catch(function () { return null; });
    }

    /* Local bus, only used when A.on is missing: every Lua message lands on
       window 'message' as { action, ...fields } and is re-keyed 'nui:<action>'. */
    var localBus = Object.create(null);
    var bridged = false;
    function ensureBridge() {
        if (bridged) { return; }
        bridged = true;
        window.addEventListener('message', function (e) {
            var m = e && e.data;
            if (!m || typeof m.action !== 'string') { return; }
            var l = localBus['nui:' + m.action];
            if (!l) { return; }
            l = l.slice();
            for (var i = 0; i < l.length; i++) {
                try { l[i](m); } catch (err) { console.error('[heistcreator] hud handler', err); }
            }
        });
    }
    function on(ev, fn) {
        if (typeof A.on === 'function') { return A.on(ev, fn); }
        (localBus[ev] || (localBus[ev] = [])).push(fn);
        ensureBridge();
        return fn;
    }

    function toast(msg, kind) {
        if (typeof A.toast === 'function') { return A.toast(msg, kind); }
        return null;
    }

    /* ==========================================================
       2. ICONS: A.icon first, a local fallback set for what the
          HUD cannot do without (24x24 strokes, same grammar as core.js)
       ========================================================== */

    var ICONS = {
        key: '<circle cx="8" cy="15.5" r="4.2"/><path d="M11 12.6L20 3.6"/><path d="M17 6.6l2.4 2.4M14.4 9.2l2.4 2.4"/>',
        robot: '<rect x="5" y="8" width="14" height="11" rx="2"/><path d="M12 8V4.6"/><circle cx="12" cy="3.6" r="1"/><path d="M9 13v.01M15 13v.01"/><path d="M9.5 16.4h5"/><path d="M2.8 12v4M21.2 12v4"/>',
        drill: '<rect x="3.6" y="8.8" width="10.4" height="6.4" rx="1.4"/><path d="M14 12h6.4"/><path d="M6.8 15.2l-.6 5.2h3.4l.4-5.2"/>',
        link: '<path d="M10.2 13.8a3.4 3.4 0 000 4.8l1.4 1.4a3.4 3.4 0 004.8-4.8l-1-1"/><path d="M13.8 10.2a3.4 3.4 0 000-4.8l-1.4-1.4a3.4 3.4 0 00-4.8 4.8l1 1"/><path d="M9.4 14.6l5.2-5.2"/>',
        shirt: '<path d="M8.6 3.6L4 6.2l1.6 3.8 2-.8V20.4h8.8V9.2l2 .8L20 6.2l-4.6-2.6"/><path d="M8.6 3.6a3.4 3.4 0 006.8 0"/>',
        keyboard: '<rect x="2.6" y="6.4" width="18.8" height="11.2" rx="1.8"/><path d="M6 9.6h.01M9.4 9.6h.01M12.8 9.6h.01M16.2 9.6h.01M6 12.8h.01M9.4 12.8h.01M12.8 12.8h.01M16.2 12.8h.01"/><path d="M8 15.6h8"/>',
        zap: '<path d="M13.4 2.8L5.6 13.6h6L10.6 21.2l7.8-10.8h-6z"/>',
        wind: '<path d="M3.6 8.4h9.2a2.8 2.8 0 10-2.8-2.8"/><path d="M3.6 12.4h13a2.8 2.8 0 110 5.6"/><path d="M3.6 16.4h5.6"/>',
        box: '<path d="M3.6 7.4L12 3.4l8.4 4v9.2L12 20.6l-8.4-4z"/><path d="M3.6 7.4L12 11.4l8.4-4"/><path d="M12 11.4v9.2"/>',
        fire: '<path d="M12 21c-3.9 0-6.4-2.5-6.4-6 0-3.2 2.6-5.3 3.4-8.3 1.6 1.3 2.2 2.9 2 4.5 1.2-.8 2-2.4 1.9-4.2 3 2.1 5.5 5.2 5.5 8 0 3.5-2.5 6-6.4 6z"/>',
        scissors: '<circle cx="6.5" cy="6.5" r="2.6"/><circle cx="6.5" cy="17.5" r="2.6"/><path d="M8.6 8.2L20 19.4M8.6 15.8L20 4.6"/>',
        keypad: '<rect x="5" y="3.5" width="14" height="17" rx="2"/><path d="M8.5 8h.01M12 8h.01M15.5 8h.01M8.5 12h.01M12 12h.01M15.5 12h.01M8.5 16h.01M12 16h.01M15.5 16h.01"/>',
        safe: '<rect x="3.6" y="4" width="16.8" height="16" rx="2"/><circle cx="12" cy="12" r="4"/><circle cx="12" cy="12" r="1.2"/><path d="M12 8v1.6M12 14.4V16M8 12h1.6M14.4 12H16"/>',
        bag: '<path d="M5 8.6h14l-1 11.8H6z"/><path d="M8.8 8.6V7a3.2 3.2 0 016.4 0v1.6"/>',
        door: '<rect x="5.5" y="3.5" width="13" height="17" rx="1"/><path d="M14.6 12.4v.01"/><path d="M5.5 20.5h13"/>',
        target: '<circle cx="12" cy="12" r="8.2"/><circle cx="12" cy="12" r="4.4"/><circle cx="12" cy="12" r="1" fill="currentColor"/>',
        flag: '<path d="M5.5 21V3.8"/><path d="M5.5 4.4h12.2l-2.8 4.2 2.8 4.2H5.5"/>',
        shield: '<path d="M12 3.2l7.4 2.8v5.6c0 4.2-3 7.6-7.4 9.4-4.4-1.8-7.4-5.2-7.4-9.4V6z"/><path d="M9 12l2.2 2.2L15.4 9.8"/>',
        camera: '<path d="M3.6 8.6l11.6-3.4 1.2 4.2L4.8 12.8z"/><path d="M8 12.2l1 3.6h5.4"/><path d="M16.4 8.4l2.8-.8 1.2 4.2-2.8.8"/><path d="M5.6 15.8v4.6"/>',
        car: '<path d="M4.4 13.4l1.8-5a1.6 1.6 0 011.5-1h8.6a1.6 1.6 0 011.5 1l1.8 5"/><rect x="3" y="13.4" width="18" height="5.2" rx="1.2"/><circle cx="7.2" cy="19.4" r="1.4"/><circle cx="16.8" cy="19.4" r="1.4"/><path d="M6.5 16h1.6M15.9 16h1.6"/>',
        timer: '<circle cx="12" cy="13.4" r="7.4"/><path d="M12 9.6v3.8l2.4 1.6"/><path d="M9.8 3.4h4.4"/><path d="M12 3.4V6"/><path d="M18.4 7.2l1.2-1.2"/>',
        search: '<circle cx="10.5" cy="10.5" r="6.2"/><path d="M15.1 15.1l5.1 5.1"/>',
        siren: '<path d="M6.6 17V12a5.4 5.4 0 0110.8 0v5"/><rect x="4" y="17" width="16" height="3.4" rx="1"/><path d="M12 3.4v1.8M5.4 6.2l1.3 1.3M18.6 6.2l-1.3 1.3"/>',
        crown: '<path d="M4 17.6l-1-9.4 5 3.6L12 5.4l4 6.4 5-3.6-1 9.4z"/><path d="M4.4 20.4h15.2"/>',
        users: '<circle cx="9" cy="8" r="3.4"/><path d="M3 20a6 6 0 0112 0"/><circle cx="17" cy="9.4" r="2.6"/><path d="M15.4 14.6a5 5 0 015.6 5.4"/>',
        check: '<path d="M4.8 12.6l4.6 4.6L19.2 7.4"/>',
        x: '<path d="M6 6l12 12M18 6L6 18"/>',
        minus: '<path d="M5 12h14"/>',
        warn: '<path d="M12 3.8l9 16.4H3z"/><path d="M12 10v4.6M12 17.6v.01"/>',
        clock: '<circle cx="12" cy="12" r="8.6"/><path d="M12 6.8v5.4l3.4 2"/>',
        cash: '<rect x="2.6" y="6" width="18.8" height="12" rx="1.6"/><circle cx="12" cy="12" r="2.8"/><path d="M6 9.4v.01M18 14.6v.01"/>',
        bolt: '<path d="M13.4 2.8L5.6 13.6h6L10.6 21.2l7.8-10.8h-6z"/>',
        skull: '<path d="M12 3.4a7.2 7.2 0 00-7.2 7.2c0 2.4 1.2 4.4 3 5.6v2.4h8.4v-2.4a7 7 0 003-5.6A7.2 7.2 0 0012 3.4z"/><circle cx="9.2" cy="11" r="1.5"/><circle cx="14.8" cy="11" r="1.5"/><path d="M10.4 18.6v2M13.6 18.6v2"/>',
        'chevron-right': '<path d="M9.4 6.4L15 12l-5.6 5.6"/>',
        bank: '<path d="M3 9.4L12 4l9 5.4H3z"/><path d="M5 9.4v7.4M9.6 9.4v7.4M14.4 9.4v7.4M19 9.4v7.4"/><path d="M3.6 20h16.8"/><path d="M3.6 16.8h16.8"/>',
        store: '<path d="M4 9.4L5.4 4.6h13.2L20 9.4"/><path d="M4 9.4a2.7 2.7 0 005.3 0 2.7 2.7 0 005.4 0 2.7 2.7 0 005.3 0"/><path d="M5.4 12v8h13.2v-8"/><path d="M10 20v-5h4v5"/>',
        atm: '<rect x="5" y="3.6" width="14" height="16.8" rx="1.6"/><rect x="8" y="6.6" width="8" height="4"/><path d="M8.5 13.6h.01M12 13.6h.01M15.5 13.6h.01M8.5 16.8h.01M12 16.8h.01M15.5 16.8h.01"/>',
        jewelry: '<path d="M7 4.6h10l3.6 5L12 20 3.4 9.6z"/><path d="M3.4 9.6h17.2"/><path d="M9.2 9.6L12 20l2.8-10.4"/><path d="M7 4.6l2.2 5M17 4.6l-2.2 5"/>',
        house: '<path d="M3.6 11.4L12 4l8.4 7.4"/><path d="M6 10v10h12V10"/><path d="M10 20v-6h4v6"/>',
        truck: '<rect x="2.6" y="6.4" width="12.4" height="9.6" rx="1"/><path d="M15 9.6h3.4l3 3.4v3H15z"/><circle cx="7" cy="18.4" r="1.8"/><circle cx="17.6" cy="18.4" r="1.8"/>',
        vault: '<rect x="3.4" y="3.4" width="17.2" height="17.2" rx="2"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.4"/><path d="M12 7v2M12 15v2M7 12h2M15 12h2"/>',
        warehouse: '<path d="M3.4 20V9l8.6-4.6L20.6 9v11"/><path d="M7 20v-7h10v7"/><path d="M7 16.5h10"/><path d="M12 13v7"/>',
        casino: '<rect x="4" y="4" width="16" height="16" rx="2.4"/><path d="M8.2 8.2h.01M15.8 8.2h.01M12 12h.01M8.2 15.8h.01M15.8 15.8h.01"/>',
        lab: '<path d="M9.4 3.6h5.2"/><path d="M10.2 3.6v6L4.8 18.2a1.6 1.6 0 001.4 2.4h11.6a1.6 1.6 0 001.4-2.4L13.8 9.6v-6"/><path d="M7.4 15.4h9.2"/>',
        pawn: '<circle cx="7" cy="15.4" r="2.8"/><circle cx="17" cy="15.4" r="2.8"/><circle cx="12" cy="8" r="2.8"/><path d="M4 4h16"/><path d="M12 4v1.2M7 4v8.6M17 4v8.6"/>',
        yacht: '<path d="M3.4 16h17.2l-2.2 3.6H5.6z"/><path d="M12 3.6V16"/><path d="M12 5l7 9.4H12"/><path d="M12 8.4L7.6 14.4H12"/>',
        train: '<rect x="5" y="3.6" width="14" height="13.4" rx="2.4"/><path d="M5 10.4h14"/><path d="M8.6 13.8h.01M15.4 13.8h.01"/><path d="M8 17l-2 3.4M16 17l2 3.4"/><path d="M8.6 7.2h6.8"/>'
    };

    function localIcon(name, size) {
        var body = ICONS[name];
        if (!body) { return ''; }
        var s = size || 16;
        return '<svg class="ic ic-' + esc(name) + '" viewBox="0 0 24 24" width="' + s + '" height="' + s +
            '" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" ' +
            'stroke-linejoin="round" aria-hidden="true" focusable="false">' + body + '</svg>';
    }
    function icon(name, size) {
        if (typeof A.icon === 'function') {
            if (typeof A.hasIcon !== 'function' || A.hasIcon(name)) {
                var s = A.icon(name, size);
                if (s) { return s; }
            }
        }
        return localIcon(name, size);
    }

    /* Every stage type in the schema. The `hud` message carries the icon
       name with each stage, so this is only the fallback for a page that
       loaded before that field existed. A type missing from here shows a row
       with no icon at all, which is what an out of date map looks like. */
    var STAGE_ICON = {
        lockpick: 'key', hack: 'robot', drill: 'drill', thermite: 'fire', cut: 'scissors',
        keypad: 'keypad', safe: 'safe', grab: 'bag', door: 'door', carry: 'bag',
        deliver: 'target', escape: 'flag', guards: 'shield', cameras: 'camera',
        vehicle: 'car', wait: 'timer', search: 'search', disable_alarm: 'siren',
        outfit: 'shirt', fuse: 'bolt', terminal: 'keyboard', scanner: 'target',
        breaker: 'zap', frequency: 'wind', vent: 'box', dial: 'safe',
        memory: 'camera', lasers: 'zap', plant: 'fire',
        holdup: 'ped', register: 'cash'
    };
    var CAT_ICON = {
        bank: 'bank', store: 'store', atm: 'atm', jewelry: 'jewelry', house: 'house',
        truck: 'truck', vault: 'vault', warehouse: 'warehouse', casino: 'casino',
        lab: 'lab', pawn: 'pawn', yacht: 'yacht', train: 'train', custom: 'flag'
    };
    var ACCOUNT_LABEL = { cash: 'Cash', bank: 'Bank', black_money: 'Dirty money' };
    var BONUS_LABEL = { noAlarm: 'No alarm', fast: 'Fast', noDamage: 'No damage', stealth: 'Stealth' };

    /* ==========================================================
       3. SMALL BUILDERS
       ========================================================== */

    function kbd(k) { return el('span', { cls: 'hh-kbd', text: k, raw: true }); }

    function btn(o) {
        var kids = [];
        if (o.icon) { kids.push(el('span', { cls: 'hh-btn-i', html: icon(o.icon, 13) })); }
        if (o.label) { kids.push(el('span', { cls: 'hh-btn-l', text: o.label })); }
        if (o.kbd) { kids.push(kbd(o.kbd)); }
        var node = el('button', {
            cls: 'hh-btn ' + (o.kind || 'quiet') + (o.cls ? ' ' + o.cls : ''),
            attrs: { type: 'button' },
            title: o.title || ''
        }, kids);
        if (o.onClick) { node.addEventListener('click', function (e) { if (!node.disabled) { o.onClick(e, node); } }); }
        node.setLabel = function (s) {
            var l = node.querySelector('.hh-btn-l');
            if (l) { l.textContent = t(s); }
            return node;
        };
        node.setDisabled = function (d) { node.disabled = !!d; node.classList.toggle('disabled', !!d); return node; };
        return node;
    }

    function pad2(n) { n = Math.max(0, Math.floor(n)); return (n < 10 ? '0' : '') + n; }
    function mmss(sec) {
        sec = Math.max(0, Math.round(Number(sec) || 0));
        return pad2(Math.floor(sec / 60)) + ':' + pad2(sec % 60);
    }
    function money(n) {
        n = Math.round(Number(n) || 0);
        return '$' + String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    }
    function nowSec() { return Date.now() / 1000; }

    /* ==========================================================
       4. STATE + LAYOUT
       ========================================================== */

    var HUD = {
        lastCode: '',
        /* set by hud.js only; read by minigames.js (keypad with an empty code) */
        focus: false
    };
    window.HeistHUD = HUD;

    var root = null;
    function host() {
        if (!root) { root = document.getElementById('heisthud'); }
        return root;
    }
    var resultRoot = null;
    function rhost() {
        if (!resultRoot) { resultRoot = document.getElementById('result'); }
        return resultRoot;
    }

    var S = {
        hud: null,        /* last `hud` message */
        card: null,       /* the HUD card element */
        rows: {},         /* stageId -> row element */
        hintEl: null,
        pill: null,
        timer: { endsAt: 0, offset: 0, tick: null, el: null, val: null },
        codeEl: null,
        abortBtn: null, abortAt: 0, abortTimer: null,
        invite: null, inviteEl: null, inviteTimer: null,
        crew: [], crewEl: null, pickerEl: null, crewLeaderId: 0,
        resultEl: null, resultTimer: null
    };

    /* Cards keep a fixed vertical order: invite, HUD, crew. appendChild on an
       element that is already in the tree moves it, so this is one pass. */
    function layout() {
        var h = host();
        if (!h) { return; }
        if (S.inviteEl) { h.appendChild(S.inviteEl); }
        if (S.card) { h.appendChild(S.card); }
        if (S.crewEl) { h.appendChild(S.crewEl); }
    }

    function reveal(card) {
        window.requestAnimationFrame(function () {
            window.requestAnimationFrame(function () { card.classList.add('in'); });
        });
    }
    function dismiss(card, done) {
        if (!card) { if (done) { done(); } return; }
        card.classList.remove('in');
        card.classList.add('out');
        setTimeout(function () {
            if (card.parentNode) { card.parentNode.removeChild(card); }
            if (done) { done(); }
        }, 230);
    }

    /* ==========================================================
       5. THE HEIST HUD CARD
       ========================================================== */

    function stageIconName(st) {
        if (st.icon && typeof st.icon === 'string') { return st.icon; }
        if (st.type && STAGE_ICON[st.type]) { return STAGE_ICON[st.type]; }
        return '';
    }

    function stateGlyph(state) {
        if (state === 'done') { return icon('check', 13); }
        if (state === 'failed') { return icon('x', 13); }
        if (state === 'skipped') { return icon('minus', 13); }
        return '<span class="hh-st-dot"></span>';
    }

    function computeStatus(msg) {
        if (msg.status && typeof msg.status === 'string') { return msg.status; }
        if (msg.alarm && msg.alarm.active) { return 'alarm'; }
        var stages = msg.stages || [], open = false, i;
        for (i = 0; i < stages.length; i++) {
            var s = stages[i].state || 'pending';
            if (s === 'pending' || s === 'active') { open = true; break; }
        }
        return (stages.length && !open) ? 'done' : 'running';
    }

    function paintPill(status) {
        if (!S.pill) { return; }
        S.pill.className = 'hh-pill ' + (status === 'alarm' ? 'alarm' : (status === 'done' ? 'done' : 'run'));
        S.pill.textContent = t(status === 'alarm' ? 'ALARM' : (status === 'done' ? 'DONE' : 'RUNNING'));
    }

    function isLeader(msg) {
        if (msg.isLeader === true || msg.leader === true) { return true; }
        if (msg.isLeader === false || msg.leader === false) { return false; }
        var crew = msg.crew || [];
        /* Solo run: whoever sees the HUD is the leader. */
        return crew.length <= 1;
    }

    function buildStageRow(st, index) {
        var name = stageIconName(st);
        var state = st.state || 'pending';
        /* `current` wins over a stale 'pending': the row the player is on is active */
        if (st.current === true && state === 'pending') { state = 'active'; }
        var row = el('div', { cls: 'hh-stage ' + state, data: { id: String(st.id || '') } }, [
            el('span', { cls: 'hh-idx', text: String(index + 1), raw: true }),
            el('span', { cls: 'hh-sico' + (name ? '' : ' none'), html: name ? icon(name, 13) : '' }),
            el('span', { cls: 'hh-slab', text: st.label || '', raw: true, title: st.label || '' }),
            st.optional ? el('span', { cls: 'hh-opt', text: 'OPT', title: 'Optional stage' }) : null,
            el('span', { cls: 'hh-st', html: stateGlyph(state) })
        ]);
        row.hcHint = (typeof st.hint === 'string') ? st.hint : '';
        return row;
    }

    function placeHint() {
        if (S.hintEl && S.hintEl.parentNode) { S.hintEl.parentNode.removeChild(S.hintEl); }
        S.hintEl = null;
        var active = null, id;
        for (id in S.rows) {
            if (S.rows[id].classList.contains('active')) { active = S.rows[id]; break; }
        }
        if (!active) { return; }
        var text = active.hcHint || (S.hud && typeof S.hud.hint === 'string' ? S.hud.hint : '');
        if (!text) { return; }
        S.hintEl = el('div', { cls: 'hh-hint', text: text, raw: true });
        if (active.nextSibling) { active.parentNode.insertBefore(S.hintEl, active.nextSibling); }
        else { active.parentNode.appendChild(S.hintEl); }
    }

    function setRowState(row, state) {
        row.className = 'hh-stage ' + state;
        var g = row.querySelector('.hh-st');
        if (g) { g.innerHTML = stateGlyph(state); }
    }

    /* The HUD is drawn without a pointer, so its buttons only answer once
       the menu key hands the mouse over. The footer says which it is. */
    function paintFootHint() {
        if (!S.footHint) { return; }
        var focused = !!window.__hcHudFocus;
        var key = (A.state && A.state.config && A.state.config.hudKey) || 'F6';
        /* Short enough not to be cut off at the card's width; the whole
           sentence stays in the tooltip. */
        S.footHint.textContent = focused ? t('Leader controls') : tf('%s for the mouse', key);
        S.footHint.title = focused
            ? t('Leader controls')
            : tf('Press %s to use these buttons, or type /heistabort', key);
        S.footHint.classList.toggle('hint', !focused);
        if (S.abortBtn) { S.abortBtn.classList.toggle('waiting', !focused); }
    }

    /* Hides the whole heist panel (the step list, the crew, the footer) and
       brings it back. The page has no pointer most of the time, so the key
       Lua binds (F7 by default) does the same; either way Lua keeps the state
       so a panel rebuilt by the next stage stays hidden. */
    HUD.hidden = false;
    HUD.hideKey = 'F7';
    function setHidden(hidden, fromPage) {
        HUD.hidden = !!hidden;
        var h = host();
        if (h) { h.classList.toggle('hh-hidden', HUD.hidden); }
        if (fromPage) { send('hc:hudHidden', { hidden: HUD.hidden }); }
    }

    function armAbort(node) {
        if (S.abortTimer) { clearTimeout(S.abortTimer); S.abortTimer = null; }
        var now = Date.now();
        if (S.abortAt && now - S.abortAt < 3000) {
            S.abortAt = 0;
            node.classList.remove('armed');
            node.setLabel('Abort');
            send('hc:hudAction', { op: 'abort' });
            return;
        }
        S.abortAt = now;
        node.classList.add('armed');
        node.setLabel('Confirm abort');
        S.abortTimer = setTimeout(function () {
            S.abortAt = 0;
            node.classList.remove('armed');
            node.setLabel('Abort');
        }, 3000);
    }

    function buildCard(msg) {
        var heist = msg.heist || {};
        var stages = msg.stages || [];
        var crew = msg.crew || [];
        var police = msg.police || {};
        var catIcon = heist.icon || CAT_ICON[heist.category] || 'flag';
        var status = computeStatus(msg);

        S.rows = {};
        S.pill = el('span', { cls: 'hh-pill' });
        paintPill(status);

        var hideBtn = btn({
            icon: 'eye-off', kind: 'quiet', cls: 'hh-hide',
            title: tf('Hide the heist panel (%s shows it again)', HUD.hideKey),
            onClick: function () { setHidden(true, true); }
        });
        var head = el('div', { cls: 'hh-head' }, [
            el('span', { cls: 'hh-tile', html: icon(catIcon, 18) }),
            el('div', { cls: 'hh-titles' }, [
                el('span', { cls: 'hh-kicker', text: 'Heist in progress' }),
                el('span', { cls: 'hh-name', text: heist.name || 'Heist', raw: !!heist.name, title: heist.name || '' })
            ]),
            S.pill,
            hideBtn
        ]);

        /* timer row, only when a limit exists */
        S.timer.el = null; S.timer.val = null;
        var timer = msg.timer || {};
        var timerRow = null;
        if (Number(timer.endsAt) > 0) {
            S.timer.val = el('span', { cls: 'hh-time', text: '00:00', raw: true });
            timerRow = el('div', { cls: 'hh-timer' }, [
                el('span', { cls: 'hh-timer-i', html: icon('clock', 14) }),
                el('span', { cls: 'hh-timer-l', text: 'Time left' }),
                S.timer.val
            ]);
            S.timer.el = timerRow;
        }

        /* stages */
        var list = el('div', { cls: 'hh-stages' });
        var i;
        for (i = 0; i < stages.length; i++) {
            var row = buildStageRow(stages[i], i);
            S.rows[String(stages[i].id || i)] = row;
            list.appendChild(row);
        }

        /* keypad code chip */
        S.codeEl = el('div', { cls: 'hh-code', style: { display: 'none' } }, [
            el('span', { cls: 'hh-code-i', html: icon('keypad', 14) }),
            el('span', { cls: 'hh-code-l', text: 'Keypad code' }),
            el('span', { cls: 'hh-code-v', text: '', raw: true })
        ]);

        /* crew */
        var crewSec = null;
        if (crew.length) {
            var members = el('div', { cls: 'hh-members' });
            for (i = 0; i < crew.length; i++) {
                var m = crew[i] || {};
                members.appendChild(el('span', {
                    cls: 'hh-member' + (m.leader ? ' leader' : '') + (m.online === false ? ' off' : ''),
                    title: m.online === false ? 'Offline' : (m.leader ? 'Crew leader' : '')
                }, [
                    m.leader ? el('span', { html: icon('crown', 11) }) : null,
                    el('span', { text: m.name || '?', raw: true })
                ]));
            }
            crewSec = el('div', { cls: 'hh-sec' }, [
                el('div', { cls: 'hh-sec-h' }, [
                    el('span', { cls: 'hh-sec-l', text: 'Crew' }),
                    el('span', { cls: 'hh-sec-n', text: String(crew.length), raw: true })
                ]),
                members
            ]);
        }

        /* police */
        var policeSec = null;
        if (police.alerted) {
            policeSec = el('div', { cls: 'hh-sec' }, [
                el('span', { cls: 'hh-police' }, [
                    el('span', { html: icon('siren', 13) }),
                    el('span', { text: 'Police alerted' })
                ])
            ]);
        }

        /* Footer. The HUD holds no pointer of its own, so the buttons here
           are only clickable once the menu key hands the mouse over: say so
           instead of leaving a button that does nothing when clicked. */
        S.abortBtn = null;
        var foot = null;
        if (isLeader(msg)) {
            S.abortBtn = btn({
                label: 'Abort', kind: 'danger', icon: 'x',
                title: 'Abort the heist for the whole crew. Click twice.',
                onClick: function (e, node) { armAbort(node); }
            });
            S.footHint = el('span', { cls: 'hh-foot-l' });
            foot = el('div', { cls: 'hh-foot' }, [S.footHint, S.abortBtn]);
            paintFootHint();
        }

        var card = el('div', { cls: 'hh-card hh-main' }, [head, timerRow, list, S.codeEl, crewSec, policeSec, foot]);
        return card;
    }

    function paintCode() {
        if (!S.codeEl) { return; }
        var v = S.codeEl.querySelector('.hh-code-v');
        if (HUD.lastCode) {
            v.textContent = HUD.lastCode;
            S.codeEl.style.display = '';
        } else {
            S.codeEl.style.display = 'none';
        }
    }

    /* ── timer ────────────────────────────────────────────── */

    function setTimer(endsAt, serverNow) {
        endsAt = Number(endsAt) || 0;
        serverNow = Number(serverNow) || 0;
        S.timer.endsAt = endsAt;
        if (serverNow > 0) { S.timer.offset = nowSec() - serverNow; }
        if (S.timer.tick) { clearInterval(S.timer.tick); S.timer.tick = null; }
        if (endsAt > 0 && S.timer.el) {
            tickTimer();
            S.timer.tick = setInterval(tickTimer, 250);
        }
    }

    function tickTimer() {
        if (!S.timer.el || !S.timer.val) { return; }
        var remaining = S.timer.endsAt - (nowSec() - S.timer.offset);
        if (remaining < 0) { remaining = 0; }
        S.timer.val.textContent = mmss(remaining);
        S.timer.el.classList.toggle('warn', remaining < 60 && remaining >= 20);
        S.timer.el.classList.toggle('crit', remaining < 20);
        if (remaining <= 0 && S.timer.tick) { clearInterval(S.timer.tick); S.timer.tick = null; }
    }

    /* ── show / hide ──────────────────────────────────────── */

    function showHud(msg) {
        var h = host();
        if (!h) { return; }
        S.hud = msg;
        var fresh = buildCard(msg);
        var had = S.card;
        if (had && had.parentNode) {
            fresh.classList.add('in');
            had.parentNode.replaceChild(fresh, had);
        } else {
            h.appendChild(fresh);
            reveal(fresh);
        }
        S.card = fresh;
        placeHint();
        paintCode();
        var tm = msg.timer || {};
        setTimer(tm.endsAt, tm.serverNow);
        /* the idle crew card is redundant while the HUD shows the crew */
        if (S.crewEl) { hideCrewCard(); }
        layout();
    }

    function hideHud() {
        if (S.timer.tick) { clearInterval(S.timer.tick); S.timer.tick = null; }
        if (S.abortTimer) { clearTimeout(S.abortTimer); S.abortTimer = null; }
        S.abortAt = 0;
        S.hud = null;
        S.rows = {};
        S.hintEl = null;
        S.pill = null;
        S.codeEl = null;
        S.timer.el = null;
        HUD.lastCode = '';
        var card = S.card;
        S.card = null;
        dismiss(card, function () {
            /* the crew card comes back when there is still a crew */
            if (S.crew.length && !S.card) { showCrewCard(); }
        });
    }

    function onHud(msg) {
        msg = msg || {};
        if (msg.visible === false) { hideHud(); return; }
        if (typeof msg.hideKey === 'string' && msg.hideKey) { HUD.hideKey = msg.hideKey; }
        if (typeof msg.hidden === 'boolean') { setHidden(msg.hidden, false); }
        showHud(msg);
    }

    function onHudStage(msg) {
        msg = msg || {};
        if (!S.card) { return; }
        var row = S.rows[String(msg.stageId)];
        if (!row) { return; }
        var state = msg.state || 'pending';
        if (state === 'active') {
            var id;
            for (id in S.rows) {
                if (S.rows[id] !== row && S.rows[id].classList.contains('active')) { setRowState(S.rows[id], 'pending'); }
            }
        }
        setRowState(row, state);
        if (S.hud && S.hud.stages) {
            for (var i = 0; i < S.hud.stages.length; i++) {
                if (String(S.hud.stages[i].id) === String(msg.stageId)) { S.hud.stages[i].state = state; }
            }
            paintPill(computeStatus(S.hud));
        }
        placeHint();
    }

    function onHudTimer(msg) {
        msg = msg || {};
        if (!S.card) { return; }
        if (!S.timer.el && Number(msg.endsAt) > 0) {
            /* a limit arrived after the card was built: rebuild with it */
            if (S.hud) { S.hud.timer = { endsAt: msg.endsAt, serverNow: msg.serverNow }; showHud(S.hud); }
            return;
        }
        setTimer(msg.endsAt, msg.serverNow);
    }

    function onKeypadCode(msg) {
        msg = msg || {};
        HUD.lastCode = String(msg.code === undefined || msg.code === null ? '' : msg.code).replace(/\D/g, '');
        paintCode();
    }

    /* ==========================================================
       6. CREW INVITE CARD
       ========================================================== */

    function respondInvite(accept) {
        if (!S.invite) { return; }
        var inv = S.invite;
        S.invite = null;
        if (S.inviteTimer) { clearTimeout(S.inviteTimer); S.inviteTimer = null; }
        if (accept !== null) { send('hc:crewRespond', { leaderId: inv.leaderId, accept: !!accept }); }
        var card = S.inviteEl;
        S.inviteEl = null;
        dismiss(card);
    }

    function onCrewInvite(msg) {
        msg = msg || {};
        var h = host();
        if (!h) { return; }
        if (S.inviteEl) {
            var old = S.inviteEl;
            S.inviteEl = null;
            if (S.inviteTimer) { clearTimeout(S.inviteTimer); S.inviteTimer = null; }
            if (old.parentNode) { old.parentNode.removeChild(old); }
        }
        var expires = Math.max(3, Number(msg.expires) || 30);
        S.invite = { leaderId: msg.leaderId, leader: msg.leader || '?', heistName: msg.heistName || t('a heist'), expires: expires };

        var parts = t('%s invited you to %s').split('%s');
        var text = el('div', { cls: 'hh-inv-text' }, [
            parts[0] || '',
            el('b', { text: S.invite.leader, raw: true }),
            parts[1] || '',
            el('b', { text: S.invite.heistName, raw: true }),
            parts[2] || ''
        ]);

        var fill = el('div', { cls: 'hh-bar-fill' });
        var card = el('div', { cls: 'hh-card hh-invite' }, [
            el('div', { cls: 'hh-head' }, [
                el('span', { cls: 'hh-tile', html: icon('users', 18) }),
                el('div', { cls: 'hh-titles' }, [
                    el('span', { cls: 'hh-kicker', text: 'Crew invite' }),
                    el('span', { cls: 'hh-name', text: 'Join the crew?' })
                ])
            ]),
            text,
            el('div', { cls: 'hh-inv-actions' }, [
                btn({ label: 'Accept', kind: 'primary', kbd: 'Y', icon: 'check', onClick: function () { respondInvite(true); } }),
                btn({ label: 'Decline', kind: 'quiet', kbd: 'N', onClick: function () { respondInvite(false); } })
            ]),
            el('div', { cls: 'hh-bar' }, [fill])
        ]);
        S.inviteEl = card;
        h.appendChild(card);
        layout();
        reveal(card);
        /* the countdown is one linear transform, no per-frame work */
        window.requestAnimationFrame(function () {
            window.requestAnimationFrame(function () {
                fill.style.transition = 'transform ' + expires + 's linear';
                fill.style.transform = 'scaleX(0)';
            });
        });
        S.inviteTimer = setTimeout(function () { respondInvite(null); }, expires * 1000);
    }

    /* ==========================================================
       7. IDLE CREW CARD + NEARBY PICKER
       ========================================================== */

    function crewRow(m) {
        return el('div', { cls: 'hh-row' + (m.leader ? ' leader' : '') }, [
            el('span', { cls: 'hh-row-i', html: m.leader ? icon('crown', 12) : '' }),
            el('span', { cls: 'hh-row-t', text: m.name || '?', raw: true }),
            m.id !== undefined ? el('span', { cls: 'hh-row-m', text: '#' + m.id, raw: true }) : null
        ]);
    }

    function openPicker(card) {
        if (S.pickerEl) { closePicker(); return; }
        var list = el('div', { cls: 'hh-list' }, [el('div', { cls: 'hh-empty', text: 'Looking for players nearby.' })]);
        var picker = el('div', { cls: 'hh-picker' }, [
            el('div', { cls: 'hh-sec-h' }, [
                el('span', { cls: 'hh-sec-l', text: 'Nearby players' }),
                btn({ label: 'Close', kind: 'quiet', onClick: function () { closePicker(); } })
            ]),
            list
        ]);
        S.pickerEl = picker;
        card.appendChild(picker);
        var p = send('hc:nearby', {});
        if (!p || typeof p.then !== 'function') { p = Promise.resolve(null); }
        p.then(function (ans) {
            if (S.pickerEl !== picker) { return; }
            var players = (ans && Array.isArray(ans.players)) ? ans.players : [];
            while (list.firstChild) { list.removeChild(list.firstChild); }
            if (!players.length) {
                list.appendChild(el('div', { cls: 'hh-empty', text: 'Nobody is nearby.' }));
                return;
            }
            players.forEach(function (pl) {
                var inviteBtn = btn({ label: 'Invite', kind: 'ghost', onClick: function (e, node) {
                    send('hc:crewInvite', { targetId: pl.id });
                    node.setLabel('Invited');
                    node.setDisabled(true);
                } });
                list.appendChild(el('div', { cls: 'hh-row' }, [
                    el('span', { cls: 'hh-row-i', html: icon('users', 12) }),
                    el('span', { cls: 'hh-row-t', text: pl.name || ('#' + pl.id), raw: true }),
                    el('span', { cls: 'hh-row-m', text: tf('%s m', Math.round(Number(pl.dist) || 0)), raw: true }),
                    inviteBtn
                ]));
            });
        });
    }
    function closePicker() {
        if (S.pickerEl && S.pickerEl.parentNode) { S.pickerEl.parentNode.removeChild(S.pickerEl); }
        S.pickerEl = null;
    }

    function buildCrewCard() {
        var list = el('div', { cls: 'hh-list' });
        S.crew.forEach(function (m) { list.appendChild(crewRow(m)); });
        if (!S.crew.length) {
            list.appendChild(el('div', { cls: 'hh-empty', text: 'No crew yet. Invite the players standing near you, then start the heist at its point.' }));
        }
        var card = el('div', { cls: 'hh-card hh-crewcard' });
        card.appendChild(el('div', { cls: 'hh-head' }, [
            el('span', { cls: 'hh-tile', html: icon('users', 18) }),
            el('div', { cls: 'hh-titles' }, [
                el('span', { cls: 'hh-kicker', text: 'Your crew' }),
                el('span', { cls: 'hh-name', text: tf('%s members', S.crew.length), raw: true })
            ])
        ]));
        card.appendChild(list);
        card.appendChild(el('div', { cls: 'hh-actions' }, [
            btn({ label: 'Invite', kind: 'ghost', icon: 'users', onClick: function () { openPicker(card); } }),
            btn({ label: 'Leave', kind: 'danger', onClick: function () { send('hc:hudAction', { op: 'leaveCrew' }); } })
        ]));
        return card;
    }

    function showCrewCard() {
        var h = host();
        if (!h) { return; }
        var fresh = buildCrewCard();
        var had = S.crewEl;
        S.pickerEl = null;
        if (had && had.parentNode) {
            fresh.classList.add('in');
            had.parentNode.replaceChild(fresh, had);
        } else {
            h.appendChild(fresh);
            reveal(fresh);
        }
        S.crewEl = fresh;
        layout();
    }
    function hideCrewCard() {
        var card = S.crewEl;
        S.crewEl = null;
        S.pickerEl = null;
        dismiss(card);
    }

    function onCrewUpdate(msg) {
        msg = msg || {};
        S.crew = Array.isArray(msg.members) ? msg.members.slice() : [];
        S.crewLeaderId = msg.leaderId || 0;
        if (!S.crew.length) {
            /* While the menu holds the pointer the empty lobby stays up (the
               leader may be about to invite); otherwise nothing to show. */
            if (HUD.focus && !S.card) { showCrewCard(); } else { hideCrewCard(); }
            return;
        }
        if (S.card) { hideCrewCard(); return; }   /* the HUD already lists the crew */
        showCrewCard();
    }

    /* ==========================================================
       8. RESULT SCREEN
       ========================================================== */

    var REASONS = {
        completed: { kind: 'ok', title: 'Heist complete', sub: 'The crew got away with it.', icon: 'check' },
        failed: { kind: 'bad', title: 'Heist failed', sub: 'The job fell apart.', icon: 'x' },
        timeout: { kind: 'bad', title: 'Heist failed', sub: 'You ran out of time.', icon: 'clock' },
        aborted: { kind: 'warn', title: 'Heist aborted', sub: 'The leader called it off.', icon: 'warn' },
        admin: { kind: 'warn', title: 'Heist aborted', sub: 'An admin stopped this heist.', icon: 'warn' },
        disconnect: { kind: 'warn', title: 'Heist aborted', sub: 'The crew lost its leader.', icon: 'warn' }
    };

    function bonusChips(bonus) {
        var out = [], k;
        if (Array.isArray(bonus)) {
            bonus.forEach(function (b) {
                if (typeof b === 'string') { out.push(el('span', { cls: 'rs-chip', text: BONUS_LABEL[b] || b })); }
                else if (b && b.name) { out.push(el('span', { cls: 'rs-chip', text: BONUS_LABEL[b.name] || b.name })); }
            });
        } else if (bonus && typeof bonus === 'object') {
            /* The server sends { noAlarm, fast, multiplier }: the two bonuses as
               fractions (0 = not earned) and the resulting multiplier (1.0 =
               nothing earned). Only earned bonuses become chips; the multiplier
               is shown as a total when it changed the payout. */
            for (k in bonus) {
                var v = bonus[k];
                if (k === 'multiplier' || k === 'fastSeconds') { continue; }
                if (!v || (typeof v === 'number' && v <= 0)) { continue; }
                var label = t(BONUS_LABEL[k] || k);
                if (typeof v === 'number' && v > 0 && v <= 5) { label += ' +' + Math.round(v * 100) + '%'; }
                out.push(el('span', { cls: 'rs-chip', text: label, raw: true }));
            }
            var mult = Number(bonus.multiplier);
            if (out.length && mult > 1.001) {
                out.push(el('span', { cls: 'rs-chip total', text: 'x' + mult.toFixed(2), raw: true }));
            }
        }
        if (!out.length) { out.push(el('span', { cls: 'rs-chip dim', text: 'None' })); }
        return out;
    }

    function closeResult() {
        if (S.resultTimer) { clearTimeout(S.resultTimer); S.resultTimer = null; }
        var card = S.resultEl;
        S.resultEl = null;
        dismiss(card);
        /* The client held the pointer for this card; hand it back. */
        if (card) { send('hc:resultClosed', {}); }
    }

    function onResult(msg) {
        msg = msg || {};
        var r = rhost();
        if (!r) { return; }
        if (S.resultEl) {
            if (S.resultTimer) { clearTimeout(S.resultTimer); S.resultTimer = null; }
            if (S.resultEl.parentNode) { S.resultEl.parentNode.removeChild(S.resultEl); }
            S.resultEl = null;
        }
        /* the heist is over: the HUD card and any code go with it */
        if (S.card) { hideHud(); }

        var reason = REASONS[msg.reason] || REASONS.failed;
        var heist = msg.heist || {};
        var summary = msg.summary || {};
        var rewards = msg.rewards || {};
        var items = Array.isArray(rewards.items) ? rewards.items : [];
        var cash = Number(rewards.cash) || 0;
        var catIcon = heist.icon || CAT_ICON[heist.category] || 'flag';
        var stagesDone = Number(summary.stagesDone) || 0;
        var stagesTotal = Number(summary.stagesTotal) || 0;

        var tiles = el('div', { cls: 'rs-tiles' }, [
            el('div', { cls: 'rs-tl' }, [
                el('span', { cls: 'rs-tl-k', text: 'Time' }),
                el('span', { cls: 'rs-tl-v', text: mmss(summary.seconds), raw: true })
            ]),
            el('div', { cls: 'rs-tl' }, [
                el('span', { cls: 'rs-tl-k', text: 'Stages' }),
                el('span', { cls: 'rs-tl-v', text: stagesDone + '/' + stagesTotal, raw: true })
            ]),
            el('div', { cls: 'rs-tl' + (summary.alarm ? ' bad' : ' ok') }, [
                el('span', { cls: 'rs-tl-k', text: 'Alarm' }),
                el('span', { cls: 'rs-tl-v', text: summary.alarm ? 'Yes' : 'No' })
            ]),
            el('div', { cls: 'rs-tl rs-tl-bonus' }, [
                el('span', { cls: 'rs-tl-k', text: 'Bonus' }),
                el('div', { cls: 'rs-chips' }, bonusChips(summary.bonus))
            ])
        ]);

        /* A test run from the creator rolls the rewards but pays nothing, so
           say which of the two this is instead of leaving the builder to
           wonder why a finished heist gave them nothing. */
        var dry = msg.dryRun === true;
        var rewardsHead = dry ? 'What this would pay' : 'Your rewards';
        var rewardsBlock = null;
        if (cash > 0 || items.length) {
            var rows = [];
            if (cash > 0) {
                rows.push(el('div', { cls: 'rs-cash' }, [
                    el('span', { cls: 'rs-cash-i', html: icon('cash', 16) }),
                    el('span', { cls: 'rs-cash-v', text: money(cash), raw: true }),
                    el('span', { cls: 'rs-chip', text: ACCOUNT_LABEL[rewards.account] || rewards.account || 'Cash' })
                ]));
            }
            if (items.length) {
                var list = el('div', { cls: 'rs-items' });
                items.forEach(function (it) {
                    it = it || {};
                    list.appendChild(el('div', { cls: 'rs-item' }, [
                        el('span', { cls: 'rs-item-i', html: icon('bag', 13) }),
                        el('span', { cls: 'rs-item-t', text: it.label || it.name || '?', raw: true }),
                        el('span', { cls: 'rs-item-n', text: 'x' + (Number(it.count) || 1), raw: true })
                    ]));
                });
                rows.push(list);
            }
            if (dry) {
                rows.push(el('div', { cls: 'rs-dry', text: 'Test run: nothing was actually given. Turn on Config.creator.testRewards to be paid for real.' }));
            }
            rewardsBlock = el('div', { cls: 'rs-rewards' + (dry ? ' rs-dry-on' : '') }, [
                el('div', { cls: 'rs-rw-h' }, [
                    el('span', { text: rewardsHead }),
                    el('span', { text: rewards.split ? String(rewards.split) : '', raw: true })
                ]),
                rows
            ]);
        } else {
            rewardsBlock = el('div', { cls: 'rs-rewards rs-none' }, [
                el('div', { cls: 'rs-rw-h' }, [el('span', { text: rewardsHead })]),
                el('div', { cls: 'rs-empty', text: 'This heist pays nothing yet. Set the cash range or add item rewards in REWARDS.' })
            ]);
        }

        var autoFill = el('div', { cls: 'rs-auto-fill' });
        var card = el('div', { cls: 'rs-card ' + reason.kind, attrs: { role: 'dialog' } }, [
            el('div', { cls: 'rs-seam' }),
            el('div', { cls: 'rs-head' }, [
                el('span', { cls: 'rs-tile', html: icon(reason.icon, 22) }),
                el('div', { cls: 'rs-titles' }, [
                    el('span', { cls: 'rs-kicker', text: heist.name || 'Heist', raw: !!heist.name }),
                    el('span', { cls: 'rs-title', text: reason.title }),
                    el('span', { cls: 'rs-sub', text: reason.sub })
                ]),
                el('span', { cls: 'rs-cat', html: icon(catIcon, 18) })
            ]),
            tiles,
            rewardsBlock,
            el('div', { cls: 'rs-foot' }, [
                el('span', { cls: 'rs-auto', text: 'This closes on its own in a moment.' }),
                btn({ label: 'Close', kind: 'ghost', kbd: 'ESC', onClick: function () { closeResult(); } })
            ]),
            el('div', { cls: 'rs-auto-bar' }, [autoFill])
        ]);
        S.resultEl = card;
        r.appendChild(card);
        window.requestAnimationFrame(function () {
            window.requestAnimationFrame(function () {
                card.classList.add('in');
                autoFill.style.transition = 'transform 12s linear';
                autoFill.style.transform = 'scaleX(0)';
            });
        });
        S.resultTimer = setTimeout(closeResult, 12000);
    }

    /* ==========================================================
       9. KEYS
       The HUD never owns NUI focus; keys only reach the page while a
       minigame or the creator holds it. They are bound anyway so the
       invite (Y / N) and the result (ESC / Enter) answer whenever the
       page can hear them.
       ========================================================== */

    function isTyping(e) {
        var n = e.target;
        if (!n || !n.tagName) { return false; }
        var tag = n.tagName.toLowerCase();
        return tag === 'input' || tag === 'textarea' || n.isContentEditable === true;
    }
    function minigameOpen() {
        var m = document.getElementById('minigame');
        return !!(m && m.classList.contains('on'));
    }

    /* Answers a key whether it came from the page (focus held) or from the
       client, which reads the game controls for the cards drawn without it.
       Returns true when the key was used. */
    function handleKey(k) {
        /* /heistmenu gave the HUD the pointer; ESC hands it back. */
        if (k === 'Escape' && window.__hcHudFocus && !minigameOpen()) {
            send('hc:hudFocus', { on: false });
            return true;
        }
        if (S.invite && S.inviteEl) {
            if (k === 'y' || k === 'Y') { respondInvite(true); return true; }
            if (k === 'n' || k === 'N') { respondInvite(false); return true; }
        }
        if (S.resultEl && !minigameOpen()) {
            if (k === 'Escape' || k === 'Enter') { closeResult(); return true; }
        }
        return false;
    }

    window.addEventListener('keydown', function (e) {
        if (isTyping(e)) { return; }
        if (handleKey(e.key)) { e.preventDefault(); }
    });

    /* ==========================================================
       9b. WORLD ICON
       The marker for servers with no target resource: the client sends a
       screen position every frame and the badge is drawn here, so nothing
       is painted into the world. `ready` is false while the player is close
       enough to see it but not close enough to press the key.
       ========================================================== */

    var WI = { el: null, ring: null, glyph: null, tag: null, key: null, label: null, hideAt: 0, icon: '' };

    function wiEls() {
        if (WI.el) { return WI.el; }
        WI.el = document.getElementById('worldicon');
        if (!WI.el) { return null; }
        WI.ring = WI.el.querySelector('.wi-ring');
        WI.glyph = WI.el.querySelector('.wi-i');
        WI.tag = WI.el.querySelector('.wi-tag');
        WI.key = WI.el.querySelector('.wi-key');
        WI.label = WI.el.querySelector('.wi-label');
        return WI.el;
    }

    function onWorldIcon(msg) {
        var el = wiEls();
        if (!el) { return; }
        msg = msg || {};
        if (!msg.on) {
            el.classList.remove('show');
            /* [hidden] only lands after the fade, otherwise the next show
               drags the badge across the screen from its old position. */
            clearTimeout(WI.hideAt);
            WI.hideAt = setTimeout(function () { el.hidden = true; }, 200);
            return;
        }
        clearTimeout(WI.hideAt);
        el.hidden = false;
        el.style.left = (Number(msg.x) || 0) * window.innerWidth + 'px';
        el.style.top = (Number(msg.y) || 0) * window.innerHeight + 'px';
        el.style.setProperty('--wi-scale', String(Number(msg.scale) || 1));
        var ready = msg.ready !== false;
        el.classList.toggle('ready', ready);
        var ic = String(msg.icon || 'target');
        if (ic !== WI.icon && WI.glyph) {
            WI.icon = ic;
            WI.glyph.innerHTML = (typeof A.icon === 'function') ? A.icon(ic, 18) : '';
        }
        if (WI.label) { WI.label.textContent = A.t(String(msg.label || 'Interact')); }
        if (WI.key) { WI.key.textContent = String(msg.key || 'E'); }
        el.classList.add('show');
    }

    /* From the client: { key: 'escape' | 'enter' | 'y' | 'n' }. */
    function onCardKey(msg) {
        var map = { escape: 'Escape', enter: 'Enter', y: 'y', n: 'n' };
        var k = map[String((msg || {}).key || '').toLowerCase()];
        if (k) { handleKey(k); }
    }

    /* ==========================================================
       9b. WINCH TUNER (/heistrope)
           Read-only readout: the keys are read by Lua, because this
           panel never takes NUI focus.
       ========================================================== */

    var tuneRoot = null;
    function thost() {
        if (!tuneRoot) { tuneRoot = document.getElementById('ropetune'); }
        return tuneRoot;
    }

    /* Two rows of three. The arrows drive the first two of a row and Q/E the
       third, so every axis is reachable and the panel says which is which. */
    var TUNE_AXES = [
        { label: 'Side', src: 'pos', i: 0, mode: 'move', unit: 'm', keys: '← →' },
        { label: 'Front', src: 'pos', i: 1, mode: 'move', unit: 'm', keys: '↑ ↓' },
        { label: 'Up', src: 'pos', i: 2, mode: 'move', unit: 'm', keys: 'Q E' },
        { label: 'Yaw', src: 'rot', i: 2, mode: 'turn', unit: '°', keys: '← →' },
        { label: 'Pitch', src: 'rot', i: 0, mode: 'turn', unit: '°', keys: '↑ ↓' },
        { label: 'Roll', src: 'rot', i: 1, mode: 'turn', unit: '°', keys: 'Q E' }
    ];

    var TUNE_MODES = { move: 'Move', turn: 'Turn' };

    function tuneNum(v, unit) {
        var n = Number(v);
        if (!isFinite(n)) { n = 0; }
        return (unit === 'm' ? n.toFixed(2) : Math.round(n)) + unit;
    }

    function tuneHint(keys, what) {
        return el('div', { cls: 'rt-hint' }, [
            el('span', { cls: 'rt-keys' }, keys.map(function (k) {
                return el('span', { cls: 'rt-kbd', text: k, raw: true });
            })),
            el('span', { cls: 'rt-hint-l', text: what })
        ]);
    }

    function hideTune() {
        var h = thost();
        if (h) { h.innerHTML = ''; }
    }

    /* { visible, model, mode, pos:[x,y,z], rot:[x,y,z], saved } */
    function onRopeTune(msg) {
        msg = msg || {};
        var h = thost();
        if (!h) { return; }
        if (!msg.visible) { hideTune(); return; }

        var pos = Array.isArray(msg.pos) ? msg.pos : [0, 0, 0];
        var rot = Array.isArray(msg.rot) ? msg.rot : [0, 0, 0];
        var mode = String(msg.mode || 'move');

        function band(which) {
            return el('div', { cls: 'rt-rows' + (which === mode ? ' on' : '') },
                TUNE_AXES.filter(function (a) { return a.mode === which; }).map(function (a) {
                    var src = a.src === 'rot' ? rot : pos;
                    return el('div', { cls: 'rt-row' }, [
                        el('span', { cls: 'rt-l' }, [
                            el('span', { cls: 'rt-l-t', text: a.label }),
                            el('span', { cls: 'rt-l-k', text: a.keys, raw: true })
                        ]),
                        el('span', { cls: 'rt-v', text: tuneNum(src[a.i], a.unit), raw: true })
                    ]);
                }));
        }

        h.innerHTML = '';
        h.appendChild(el('div', { cls: 'rt-card' + (msg.saved ? ' saved' : '') }, [
            el('div', { cls: 'rt-head' }, [
                el('span', { cls: 'rt-i', html: icon('truck', 15) }),
                el('span', { cls: 'rt-t', text: 'Winch' }),
                el('span', { cls: 'rt-model', text: String(msg.model || ''), raw: true }),
                el('span', { cls: 'rt-mode', text: TUNE_MODES[mode] || TUNE_MODES.move })
            ]),
            band('move'),
            band('turn'),
            el('div', { cls: 'rt-hints' }, [
                tuneHint(['SHIFT'], 'Bigger steps'),
                tuneHint(['TAB'], 'Move or turn'),
                tuneHint(['ENTER'], msg.saved ? 'Saved' : 'Save'),
                tuneHint(['BACK'], 'Reset'),
                tuneHint(['ESC'], 'Close')
            ])
        ]));
    }

    /* ==========================================================
       10. WIRING + PUBLIC API
       ========================================================== */

    on('nui:ropeTune', onRopeTune);
    on('nui:hudHidden', function (msg) {
        msg = msg || {};
        if (typeof msg.key === 'string' && msg.key) { HUD.hideKey = msg.key; }
        setHidden(msg.hidden === true, false);
    });
    on('nui:hud', onHud);
    on('nui:hudStage', onHudStage);
    on('nui:hudTimer', onHudTimer);
    on('nui:keypadCode', onKeypadCode);
    on('nui:crewInvite', onCrewInvite);
    on('nui:crewUpdate', onCrewUpdate);
    on('nui:result', onResult);
    on('nui:cardKey', onCardKey);
    on('nui:worldIcon', onWorldIcon);
    on('nui:focus', function (msg) {
        HUD.focus = !!(msg && msg.on);
        setTimeout(paintFootHint, 0);
        var h = host();
        if (h) { h.classList.toggle('hh-focus', HUD.focus); }
        if (!msg || msg.hud !== true) { return; }
        /* /heistmenu with no heist running = the crew lobby. The card shows
           even with nobody in it, so the leader can reach INVITE. */
        if (HUD.focus && !S.card) {
            if (Array.isArray(msg.crew)) { S.crew = msg.crew.slice(); }
            showCrewCard();
        } else if (!HUD.focus && S.crewEl && !S.crew.length) {
            hideCrewCard();
        }
    });

    HUD.show = onHud;
    HUD.hide = hideHud;
    HUD.stage = onHudStage;
    HUD.timer = onHudTimer;
    HUD.code = onKeypadCode;
    HUD.invite = onCrewInvite;
    HUD.crew = onCrewUpdate;
    HUD.result = onResult;
    HUD.closeResult = closeResult;
    HUD.isVisible = function () { return !!S.card; };
    HUD.setHidden = setHidden;
    HUD.state = S;

}(window, document));

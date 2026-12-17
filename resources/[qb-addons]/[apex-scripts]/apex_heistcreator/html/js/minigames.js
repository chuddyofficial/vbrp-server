/* ============================================================
   APEX HEIST CREATOR, minigames.js
   The built-in minigames: lockpick, hack, drill, thermite, keypad,
   safe, wires, skillcheck, plus the plain progress bar.
   Global: window.Minigames.

   Contract (HC_CONTRACT §11): Lua sends `minigame` { id, difficulty,
   seed, params }. This file shows #minigame, runs the game, and calls
   A.send('hc:minigameResult', { success, detail }) EXACTLY ONCE, then
   hides. `minigameCancel` hides without answering.

   One frame, nine play areas. The frame owns the head (name, difficulty
   dots, lives), the optional timer, the key hints, the verdict overlay,
   the keyboard trap, the frame loop and the single-answer guard. A game
   only draws its play area through the `ctx` it is handed.

   Every helper from core.js is reached through a local shim with a
   fallback, so this file runs even when `A` is missing a piece.
   Own CSS prefix: .mg-*. A seeded PRNG (mulberry32) makes a run
   reproducible from `seed`.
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
    function int(v) { var n = Math.round(Number(v)); return isFinite(n) ? n : 0; }
    function pad2(n) { n = Math.max(0, Math.floor(n)); return (n < 10 ? '0' : '') + n; }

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

    var SVG_NS = 'http://www.w3.org/2000/svg';
    function svg(tag, attrs, children) {
        var n = document.createElementNS(SVG_NS, tag), k;
        if (attrs) { for (k in attrs) { n.setAttribute(k, String(attrs[k])); } }
        appendKids(n, children);
        return n;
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
                try { l[i](m); } catch (err) { console.error('[heistcreator] minigame handler', err); }
            }
        });
    }
    function on(ev, fn) {
        if (typeof A.on === 'function') { return A.on(ev, fn); }
        (localBus[ev] || (localBus[ev] = [])).push(fn);
        ensureBridge();
        return fn;
    }

    /* ==========================================================
       2. ICONS (A.icon first, local strokes as the fallback)
       ========================================================== */

    var ICONS = {
        key: '<circle cx="8" cy="15.5" r="4.2"/><path d="M11 12.6L20 3.6"/><path d="M17 6.6l2.4 2.4M14.4 9.2l2.4 2.4"/>',
        robot: '<rect x="5" y="8" width="14" height="11" rx="2"/><path d="M12 8V4.6"/><circle cx="12" cy="3.6" r="1"/><path d="M9 13v.01M15 13v.01"/><path d="M9.5 16.4h5"/><path d="M2.8 12v4M21.2 12v4"/>',
        drill: '<path d="M3.6 9.4h11.6v5.2H3.6z"/><path d="M15.2 11.2h5.4v1.6h-5.4"/><path d="M7 14.6l-1.2 5.4h4.6l-.6-5.4"/><path d="M3.6 12H2.4"/>',
        fire: '<path d="M12 21c-3.9 0-6.4-2.5-6.4-6 0-3.2 2.6-5.3 3.4-8.3 1.6 1.3 2.2 2.9 2 4.5 1.2-.8 2-2.4 1.9-4.2 3 2.1 5.5 5.2 5.5 8 0 3.5-2.5 6-6.4 6z"/>',
        scissors: '<circle cx="6.5" cy="6.5" r="2.6"/><circle cx="6.5" cy="17.5" r="2.6"/><path d="M8.6 8.2L20 19.4M8.6 15.8L20 4.6"/>',
        keypad: '<rect x="5" y="3.5" width="14" height="17" rx="2"/><path d="M8.5 8h.01M12 8h.01M15.5 8h.01M8.5 12h.01M12 12h.01M15.5 12h.01M8.5 16h.01M12 16h.01M15.5 16h.01"/>',
        safe: '<rect x="3.6" y="4" width="16.8" height="16" rx="2"/><circle cx="12" cy="12" r="4"/><circle cx="12" cy="12" r="1.2"/><path d="M12 8v1.6M12 14.4V16M8 12h1.6M14.4 12H16"/>',
        target: '<circle cx="12" cy="12" r="8.2"/><circle cx="12" cy="12" r="4.4"/><circle cx="12" cy="12" r="1" fill="currentColor"/>',
        clock: '<circle cx="12" cy="12" r="8.6"/><path d="M12 6.8v5.4l3.4 2"/>',
        check: '<path d="M4.8 12.6l4.6 4.6L19.2 7.4"/>',
        x: '<path d="M6 6l12 12M18 6L6 18"/>',
        bolt: '<path d="M13.4 2.8L5.6 13.6h6L10.6 21.2l7.8-10.8h-6z"/>',
        circuit: '<path d="M3 12h4.5M16.5 12H21"/><rect x="7.5" y="7.5" width="9" height="9" rx="2"/><path d="M12 7.5V3.5M12 16.5v4"/><circle cx="12" cy="12" r="1.2" fill="currentColor"/>',
        wave: '<path d="M2.5 12c2 0 2-6 4-6s2 12 4 12 2-12 4-12 2 12 4 12 2-6 3.5-6"/>',
        fingerprint: '<path d="M6 8.6a7 7 0 0 1 12 0"/><path d="M4.6 12.4a8.6 8.6 0 0 1 1-4"/><path d="M8.2 20a10 10 0 0 1-2.4-6.2"/><path d="M12 6.6a5.4 5.4 0 0 1 5.4 5.4c0 3.2-1 6.2-2.6 8.6"/><path d="M9.2 12a2.8 2.8 0 0 1 5.6 0c0 2.6-.6 5.2-1.8 7.4"/><path d="M12 12v1.4c0 2.2-.5 4.4-1.4 6.4"/>',
        bulb: '<path d="M9 18.5h6"/><path d="M10 21h4"/><path d="M8.2 14.2A6 6 0 1 1 15.8 14.2c-.9.8-1.3 1.6-1.3 2.3H9.5c0-.7-.4-1.5-1.3-2.3z"/>',
        pads: '<circle cx="7.5" cy="7.5" r="3.2"/><circle cx="16.5" cy="7.5" r="3.2"/><circle cx="7.5" cy="16.5" r="3.2"/><circle cx="16.5" cy="16.5" r="3.2"/>',
        maze: '<rect x="3.5" y="3.5" width="17" height="17" rx="2"/><path d="M3.5 9.5h7v-6M20.5 9.5h-5v6h-8v5M15.5 20.5v-2.5h-3"/>',
        rings: '<circle cx="12" cy="12" r="8.6"/><circle cx="12" cy="12" r="5.4"/><circle cx="12" cy="12" r="2.2"/><path d="M12 2.4v2"/>',
        letters: '<path d="M4 18l4-11 4 11M5.4 14.4h5.2"/><path d="M15 7.5h3.2a2.2 2.2 0 0 1 0 4.4H15V7.5zM15 11.9h3.8a2.4 2.4 0 0 1 0 4.8H15V11.9z"/>'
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

    /* ==========================================================
       3. CONSTANTS + PRNG
       ========================================================== */

    /* Mirrors Config.minigames.difficulty; Lua may hand tuned values in
       params, these are what the game uses when it does not. */
    var TUNE = {
        1: { speed: 0.6, size: 4, time: 40 },
        2: { speed: 0.8, size: 4, time: 32 },
        3: { speed: 1.0, size: 5, time: 26 },
        4: { speed: 1.25, size: 5, time: 20 },
        5: { speed: 1.5, size: 6, time: 15 }
    };

    var META = {
        lockpick: { name: 'Lockpick', icon: 'key' },
        hack: { name: 'Hack', icon: 'robot' },
        drill: { name: 'Drill', icon: 'drill' },
        thermite: { name: 'Thermite', icon: 'fire' },
        keypad: { name: 'Keypad', icon: 'keypad' },
        safe: { name: 'Safe dial', icon: 'safe' },
        wires: { name: 'Wires', icon: 'scissors' },
        skillcheck: { name: 'Skill check', icon: 'target' },
        progress: { name: 'Working', icon: 'clock', plain: true },
        circuit: { name: 'Circuit', icon: 'circuit' },
        signal: { name: 'Signal match', icon: 'wave' },
        fingerprint: { name: 'Fingerprint', icon: 'fingerprint' },
        lights: { name: 'Lights out', icon: 'bulb' },
        sequence: { name: 'Sequence', icon: 'pads' },
        maze: { name: 'Maze', icon: 'maze' },
        rotary: { name: 'Rotary lock', icon: 'rings' },
        anagram: { name: 'Code word', icon: 'letters' }
    };

    var FAIL_SUB = {
        cancel: 'Cancelled.',
        time: 'Out of time.',
        lives: 'Too many mistakes.',
        miss: 'You missed.'
    };

    function mulberry32(seed) {
        var a = (Number(seed) >>> 0) || 1;
        return function () {
            a = (a + 0x6D2B79F5) >>> 0;
            var x = a;
            x = Math.imul(x ^ (x >>> 15), x | 1);
            x ^= x + Math.imul(x ^ (x >>> 7), x | 61);
            return ((x ^ (x >>> 14)) >>> 0) / 4294967296;
        };
    }
    function shuffle(arr, rng) {
        for (var i = arr.length - 1; i > 0; i--) {
            var j = Math.floor(rng() * (i + 1));
            var tmp = arr[i]; arr[i] = arr[j]; arr[j] = tmp;
        }
        return arr;
    }
    function angDist(a, b) {
        var d = Math.abs(a - b) % 360;
        return d > 180 ? 360 - d : d;
    }
    function circDist(a, b, n) {
        var d = Math.abs(a - b) % n;
        return Math.min(d, n - d);
    }
    function polar(cx, cy, r, deg) {
        var rad = (deg - 90) * Math.PI / 180;
        return [cx + r * Math.cos(rad), cy + r * Math.sin(rad)];
    }
    function arcPath(cx, cy, r, a1, a2) {
        var p1 = polar(cx, cy, r, a1), p2 = polar(cx, cy, r, a2);
        var large = (a2 - a1) > 180 ? 1 : 0;
        return 'M' + p1[0].toFixed(2) + ' ' + p1[1].toFixed(2) + ' A' + r + ' ' + r + ' 0 ' + large + ' 1 ' +
            p2[0].toFixed(2) + ' ' + p2[1].toFixed(2);
    }
    function flashClass(node, cls, ms, after) {
        node.classList.add(cls);
        return setTimeout(function () { node.classList.remove(cls); if (after) { after(); } }, ms);
    }
    function retrigger(node, cls) {
        node.classList.remove(cls);
        void node.offsetWidth;
        node.classList.add(cls);
    }
    function isSpaceOrE(e) {
        return e.code === 'Space' || e.key === ' ' || e.key === 'e' || e.key === 'E';
    }

    /* ==========================================================
       4. THE FRAME
       ========================================================== */

    var root = null;
    function host() {
        if (!root) { root = document.getElementById('minigame'); }
        return root;
    }

    var cur = null;

    function kbd(k) { return el('span', { cls: 'mg-kbd', text: k, raw: true }); }
    function hint(keys, label) {
        var kids = [];
        (keys || []).forEach(function (k) { kids.push(kbd(t(k))); });
        kids.push(el('span', { text: label }));
        return el('span', { cls: 'mg-hint' }, kids);
    }

    function diffDots(d) {
        var kids = [el('span', { cls: 'mg-diff-l', text: 'Difficulty' })];
        for (var i = 1; i <= 5; i++) { kids.push(el('i', { cls: i <= d ? 'on' : '' })); }
        return el('span', { cls: 'mg-diff', title: tf('Difficulty %s of 5', d), raw: true }, kids);
    }

    function paintLives(c, n, max, label) {
        if (!c.livesEl) {
            c.livesEl = el('span', { cls: 'mg-lives' });
            c.meta.insertBefore(c.livesEl, c.meta.firstChild);
        }
        var box = c.livesEl;
        while (box.firstChild) { box.removeChild(box.firstChild); }
        box.appendChild(el('span', { cls: 'mg-lives-l', text: label || 'Lives' }));
        for (var i = 0; i < max; i++) { box.appendChild(el('i', { cls: 'mg-life' + (i < n ? '' : ' lost') })); }
    }

    function ensureStatus(c) {
        if (c.statusEl) { return; }
        c.statusT = el('span', { cls: 'mg-status-t' });
        c.statusN = el('span', { cls: 'mg-status-n' });
        c.statusEl = el('div', { cls: 'mg-status' }, [c.statusT, c.statusN]);
        c.body.insertBefore(c.statusEl, c.body.firstChild);
    }

    function startTimer(c, seconds) {
        seconds = Number(seconds);
        if (!(seconds > 0)) { return; }
        if (!c.timerEl) {
            c.timerFill = el('div', { cls: 'mg-timer-fill' });
            c.timerVal = el('span', { cls: 'mg-timer-val', text: '', raw: true });
            c.timerEl = el('div', { cls: 'mg-timer' }, [
                el('div', { cls: 'mg-timer-track' }, [c.timerFill]),
                c.timerVal
            ]);
            c.card.insertBefore(c.timerEl, c.body);
        }
        c.timer = { total: seconds, left: seconds };
        paintTimer(c);
    }
    function paintTimer(c) {
        if (!c.timer || !c.timerEl) { return; }
        var left = Math.max(0, c.timer.left);
        c.timerFill.style.transform = 'scaleX(' + (left / c.timer.total).toFixed(4) + ')';
        c.timerVal.textContent = left >= 60 ? (pad2(Math.floor(left / 60)) + ':' + pad2(left % 60)) : (left.toFixed(1) + ' s');
        c.timerEl.classList.toggle('warn', left < 10 && left >= 5);
        c.timerEl.classList.toggle('crit', left < 5);
    }

    function verdictNode(c, success, detail) {
        var word = success ? (c.winWord || 'Unlocked') : 'Failed';
        var sub = success ? '' : (FAIL_SUB[detail && detail.reason] || '');
        return el('div', { cls: 'mg-verdict' + (success ? '' : ' bad') }, [
            el('span', { cls: 'mg-verdict-i', html: icon(success ? 'check' : 'x', 26) }),
            el('span', { cls: 'mg-verdict-t', text: word }),
            sub ? el('span', { cls: 'mg-verdict-s', text: sub }) : null
        ]);
    }

    function sendResult(c, success, detail) {
        if (c.sent) { return; }
        c.sent = true;
        send('hc:minigameResult', { success: !!success, detail: detail || {} });
    }

    function finish(success, detail) {
        var c = cur;
        if (!c || c.done) { return; }
        c.done = true;
        detail = detail || {};
        c.timeouts.forEach(clearTimeout);
        c.timeouts = [];
        if (c.game && typeof c.game.destroy === 'function') {
            try { c.game.destroy(); } catch (e) { /* the game is gone anyway */ }
        }
        c.card.classList.add(success ? 'win' : 'lose');
        if (c.verdictMs > 0) {
            var v = verdictNode(c, success, detail);
            c.card.appendChild(v);
            window.requestAnimationFrame(function () { v.classList.add('in'); });
        }
        setTimeout(function () {
            sendResult(c, success, detail);
            if (cur === c) { teardown(false); }
        }, c.verdictMs);
    }

    function teardown(silent) {
        var c = cur;
        cur = null;
        if (!c) { return; }
        var wasDone = c.done;
        c.done = true;
        if (silent) { c.sent = true; }
        c.timeouts.forEach(clearTimeout);
        c.timeouts = [];
        if (c.rafId) { window.cancelAnimationFrame(c.rafId); c.rafId = 0; }
        if (!wasDone && c.game && typeof c.game.destroy === 'function') {
            try { c.game.destroy(); } catch (e) { /* noop */ }
        }
        var h = host();
        if (h) { h.classList.remove('on'); }
        c.card.classList.remove('in');
        c.card.classList.add('out');
        setTimeout(function () {
            if (c.card.parentNode) { c.card.parentNode.removeChild(c.card); }
            if (h && !h.firstChild) { h.classList.remove('mg-bottom'); }
        }, 200);
    }

    /* One frame loop per session, bound to its own `c`: a loop left over from
       a game that was replaced must never drive the game that replaced it. */
    function startLoop(c) {
        function step(now) {
            if (cur !== c || c.done) { c.rafId = 0; return; }
            c.rafId = window.requestAnimationFrame(step);
            var dt = c.last ? (now - c.last) / 1000 : 0;
            c.last = now;
            if (dt > 0.1) { dt = 0.1; }
            if (c.timer) {
                c.timer.left -= dt;
                paintTimer(c);
                if (c.timer.left <= 0) { finish(false, { reason: 'time' }); return; }
            }
            for (var i = 0; i < c.rafs.length; i++) {
                try { c.rafs[i](dt, now); } catch (e) { console.error('[heistcreator] minigame frame', e); }
                if (c.done) { return; }
            }
        }
        c.rafId = window.requestAnimationFrame(step);
    }

    function open(msg) {
        msg = msg || {};
        var h = host();
        if (!h) { return; }
        if (cur) { teardown(true); }
        while (h.firstChild) { h.removeChild(h.firstChild); }
        h.classList.remove('mg-bottom');

        var id = String(msg.id || '');
        var factory = GAMES[id];
        if (!factory) {
            send('hc:minigameResult', { success: false, detail: { reason: 'unknown', id: id } });
            return;
        }
        var meta = META[id];
        var d = clamp(int(msg.difficulty) || 2, 1, 5);
        var seed = Number(msg.seed);
        if (!isFinite(seed) || seed === 0) { seed = Date.now() % 2147483647; }
        var params = (msg.params && typeof msg.params === 'object') ? msg.params : {};
        var tune = TUNE[d];

        var body = el('div', { cls: 'mg-body' });
        var foot = el('div', { cls: 'mg-foot' });
        var metaEl = el('div', { cls: 'mg-meta' });
        var escEl = el('span', { cls: 'mg-esc' }, [kbd('ESC'), el('span', { text: 'Cancel' })]);
        var head = meta.plain ? null : el('div', { cls: 'mg-head' }, [
            el('span', { cls: 'mg-ico', html: icon(meta.icon, 18) }),
            el('div', { cls: 'mg-titles' }, [
                el('span', { cls: 'mg-kicker', text: 'Minigame' }),
                el('span', { cls: 'mg-title', text: meta.name })
            ]),
            metaEl,
            escEl
        ]);
        if (!meta.plain) { metaEl.appendChild(diffDots(d)); }
        /* `mg-g-<id>` on purpose: the play areas use `.mg-<id>` for their own
           wrappers, and a card carrying that same class picked up their layout. */
        var card = el('div', { cls: 'mg-card mg-g-' + id + (meta.plain ? ' mg-progress' : '') }, [head, body, foot]);

        var c = {
            id: id, done: false, sent: false, card: card, body: body, foot: foot, meta: metaEl, escEl: escEl,
            timer: null, timerEl: null, rafs: [], timeouts: [], keys: [], keyUps: [],
            game: null, verdictMs: 700, winWord: 'Unlocked', noEscape: false, last: 0, rafId: 0
        };
        cur = c;

        var ctx = {
            id: id,
            params: params,
            difficulty: d,
            seed: seed,
            rng: mulberry32(seed),
            tune: tune,
            speed: (Number(params.speed) > 0) ? Number(params.speed) : tune.speed,
            body: body,
            card: card,
            finish: finish,
            win: function (word) { c.winWord = word; },
            hints: function (list) {
                while (foot.firstChild) { foot.removeChild(foot.firstChild); }
                (list || []).forEach(function (hn) { foot.appendChild(hint(hn.keys, hn.label)); });
                foot.style.display = (list && list.length) ? '' : 'none';
            },
            lives: function (n, max, label) { paintLives(c, n, max, label); },
            status: function (text, kind) {
                ensureStatus(c);
                c.statusT.textContent = t(text);
                c.statusT.className = 'mg-status-t' + (kind ? ' ' + kind : '');
            },
            count: function (v) {
                ensureStatus(c);
                while (c.statusN.firstChild) { c.statusN.removeChild(c.statusN.firstChild); }
                if (v && v.nodeType) { c.statusN.appendChild(v); }
                else if (v !== undefined && v !== null) { c.statusN.textContent = String(v); }
            },
            timer: {
                start: function (seconds) { startTimer(c, seconds); },
                stop: function () { c.timer = null; if (c.timerEl) { c.timerEl.style.display = 'none'; } }
            },
            onKey: function (fn) { c.keys.push(fn); },
            onKeyUp: function (fn) { c.keyUps.push(fn); },
            raf: function (fn) { c.rafs.push(fn); },
            after: function (ms, fn) {
                var id2 = setTimeout(function () {
                    var k = c.timeouts.indexOf(id2);
                    if (k >= 0) { c.timeouts.splice(k, 1); }
                    if (!c.done) { fn(); }
                }, ms);
                c.timeouts.push(id2);
                return id2;
            },
            bump: function () { retrigger(card, 'bump'); },
            verdictMs: function (ms) { c.verdictMs = Math.max(0, int(ms)); },
            noEscape: function (v) { c.noEscape = !!v; escEl.style.display = v ? 'none' : ''; },
            wide: function () { card.classList.add('wide'); },
            bottom: function () { h.classList.add('mg-bottom'); }
        };

        h.appendChild(card);
        h.classList.add('on');
        window.requestAnimationFrame(function () {
            window.requestAnimationFrame(function () { if (cur === c) { card.classList.add('in'); } });
        });

        try {
            c.game = factory(ctx) || {};
        } catch (e) {
            console.error('[heistcreator] minigame "' + id + '" failed to start', e);
            finish(false, { reason: 'error' });
            return;
        }
        startLoop(c);
    }

    function cancel() {
        if (cur) { teardown(true); }
    }

    /* keys: captured on window while a game is open */
    window.addEventListener('keydown', function (e) {
        var c = cur;
        if (!c || c.done) { return; }
        if (e.key === 'Escape') {
            e.preventDefault();
            e.stopImmediatePropagation();
            if (!c.noEscape) { finish(false, { reason: 'cancel' }); }
            return;
        }
        var handled = false;
        for (var i = 0; i < c.keys.length; i++) {
            try { if (c.keys[i](e) === true) { handled = true; } } catch (err) { console.error('[heistcreator] minigame key', err); }
            if (c.done) { break; }
        }
        if (handled) { e.preventDefault(); e.stopImmediatePropagation(); }
    }, true);
    window.addEventListener('keyup', function (e) {
        var c = cur;
        if (!c) { return; }
        for (var i = 0; i < c.keyUps.length; i++) {
            try { c.keyUps[i](e); } catch (err) { /* noop */ }
        }
    }, true);

    /* ==========================================================
       5. GAMES
       ========================================================== */

    var GAMES = {};

    /* ── 5.1 LOCKPICK: a rotating pick, a blue zone, N pins ──── */
    GAMES.lockpick = function (ctx) {
        var pins = clamp(int(ctx.params.pins) || 3, 1, 8);
        var d = ctx.difficulty, speed = ctx.speed;
        var lives = 3, pin = 0, misses = 0, busy = false;
        var angle = ctx.rng() * 360, dir = 1, vel = 0, zc = 0, zh = 0;
        var CX = 140, CY = 140, R = 108;

        ctx.win('Unlocked');
        ctx.lives(lives, 3);
        ctx.hints([{ keys: ['SPACE', 'E'], label: 'Set the pin while the pick is inside the blue zone' }]);
        ctx.status('Find the sweet spot', 'go');

        var pinEls = [], i;
        var pinsRow = el('div', { cls: 'mg-pins' });
        for (i = 0; i < pins; i++) { pinEls.push(el('span', { cls: 'mg-pin' })); pinsRow.appendChild(pinEls[i]); }

        var zonePath = svg('path', { 'class': 'mg-lp-zone', 'stroke-width': 10, 'stroke-linecap': 'round', fill: 'none', d: '' });
        var markerG = svg('g', {}, [
            svg('path', { 'class': 'mg-lp-marker', d: 'M140 18l-7 12h14z' }),
            svg('line', { 'class': 'mg-lp-pick', x1: 140, y1: 30, x2: 140, y2: 50, 'stroke-width': 4, 'stroke-linecap': 'round' })
        ]);
        var ring = svg('svg', { viewBox: '0 0 280 280' }, [
            svg('circle', { 'class': 'mg-lp-track', cx: CX, cy: CY, r: R, 'stroke-width': 10, fill: 'none' }),
            svg('circle', { 'class': 'mg-lp-inner', cx: CX, cy: CY, r: 84, 'stroke-width': 1 }),
            zonePath,
            markerG
        ]);
        var centerV = el('span', { cls: 'mg-lp-v', text: '', raw: true });
        var centerS = el('span', { cls: 'mg-lp-s', text: 'Wait for the zone' });
        var wrap = el('div', { cls: 'mg-lp' }, [ring, el('div', { cls: 'mg-lp-center' }, [
            el('span', { cls: 'mg-lp-k', text: 'Pin' }), centerV, centerS])]);
        ctx.body.appendChild(pinsRow);
        ctx.body.appendChild(wrap);

        function paintPins() {
            for (var k = 0; k < pins; k++) {
                pinEls[k].className = 'mg-pin' + (k < pin ? ' set' : (k === pin ? ' cur' : ''));
            }
            centerV.textContent = Math.min(pin + 1, pins) + ' / ' + pins;
            ctx.count(tf('%s of %s set', pin, pins));
        }
        function newZone() {
            zh = Math.max(7, 24 - d * 2.2 - pin * 2.4);
            var prev = zc, guard = 0;
            do { zc = Math.floor(ctx.rng() * 360); guard++; } while (angDist(zc, prev) < 70 && guard < 20);
            vel = (110 + d * 22) * speed * (1 + pin * 0.14);
            if (ctx.rng() < 0.5) { dir = -dir; }
            zonePath.setAttribute('d', arcPath(CX, CY, R, zc - zh, zc + zh));
            zonePath.setAttribute('class', 'mg-lp-zone');
            centerS.className = 'mg-lp-s';
            centerS.textContent = t('Wait for the zone');
            paintPins();
            busy = false;
        }
        function attempt() {
            if (busy) { return; }
            if (angDist(angle, zc) <= zh) {
                busy = true;
                pin += 1;
                zonePath.setAttribute('class', 'mg-lp-zone ok');
                centerS.className = 'mg-lp-s ok';
                centerS.textContent = t('Pin set');
                paintPins();
                if (pin >= pins) {
                    ctx.status('Every pin is set', 'ok');
                    ctx.finish(true, { pins: pins, misses: misses });
                    return;
                }
                ctx.status('Pin set. Keep going', 'ok');
                ctx.after(220, newZone);
            } else {
                misses += 1;
                lives -= 1;
                ctx.lives(lives, 3);
                zonePath.setAttribute('class', 'mg-lp-zone bad');
                centerS.className = 'mg-lp-s bad';
                centerS.textContent = t('The pick slipped');
                ctx.status('Missed the zone', 'bad');
                ctx.bump();
                if (lives <= 0) { ctx.finish(false, { reason: 'lives', pins: pin, misses: misses }); return; }
                busy = true;
                ctx.after(260, function () {
                    zonePath.setAttribute('class', 'mg-lp-zone');
                    centerS.className = 'mg-lp-s';
                    centerS.textContent = t('Wait for the zone');
                    ctx.status('Find the sweet spot', 'go');
                    busy = false;
                });
            }
        }
        ctx.raf(function (dt) {
            angle = (angle + dir * vel * dt) % 360;
            if (angle < 0) { angle += 360; }
            markerG.setAttribute('transform', 'rotate(' + angle.toFixed(2) + ' ' + CX + ' ' + CY + ')');
        });
        ctx.onKey(function (e) {
            if (!isSpaceOrE(e)) { return false; }
            if (!e.repeat) { attempt(); }
            return true;
        });
        newZone();
        return {};
    };

    /* ── 5.2 HACK: a lit sequence on a grid, replayed by clicking ─ */
    GAMES.hack = function (ctx) {
        var size = clamp(int(ctx.params.size) || ctx.tune.size, 3, 7);
        var rounds = clamp(int(ctx.params.rounds) || 3, 1, 8);
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time;
        var lives = 3, round = 0, seq = [], k = 0, phase = 'show', mistakes = 0;
        var litMs = Math.max(200, Math.round(600 / ctx.speed)), gapMs = 130;
        var total = size * size, cells = [], i;

        ctx.win('Access granted');
        if (size >= 6) { ctx.wide(); }
        ctx.lives(lives, 3);
        ctx.hints([{ keys: ['CLICK'], label: 'Repeat the pattern in the same order' }]);

        var dots = el('span', { cls: 'mg-dots' });
        function paintDots() {
            while (dots.firstChild) { dots.removeChild(dots.firstChild); }
            for (var r = 0; r < rounds; r++) {
                dots.appendChild(el('i', { cls: 'mg-dot' + (r < round ? ' done' : (r === round ? ' on' : '')) }));
            }
        }
        var grid = el('div', {
            cls: 'mg-grid locked' + (size >= 7 ? ' small' : ''),
            style: { gridTemplateColumns: 'repeat(' + size + ', ' + (size >= 7 ? 50 : 58) + 'px)' }
        });
        for (i = 0; i < total; i++) {
            (function (idx) {
                var cell = el('button', { cls: 'mg-cell', attrs: { type: 'button' } });
                cell.addEventListener('click', function () { press(idx); });
                cells.push(cell);
                grid.appendChild(cell);
            }(i));
        }
        ctx.body.appendChild(grid);

        function newSeq() {
            var pool = [];
            for (var n = 0; n < total; n++) { pool.push(n); }
            shuffle(pool, ctx.rng);
            seq = pool.slice(0, Math.min(total, 3 + round));
        }
        function show() {
            phase = 'show';
            k = 0;
            grid.classList.add('locked');
            ctx.status('Watch the pattern');
            ctx.count(dots);
            paintDots();
            seq.forEach(function (idx, n) {
                ctx.after(n * (litMs + gapMs), function () { cells[idx].classList.add('lit'); });
                ctx.after(n * (litMs + gapMs) + litMs, function () { cells[idx].classList.remove('lit'); });
            });
            ctx.after(seq.length * (litMs + gapMs) + 80, function () {
                phase = 'input';
                grid.classList.remove('locked');
                ctx.status('Repeat the pattern', 'go');
            });
        }
        function press(idx) {
            if (phase !== 'input') { return; }
            var cell = cells[idx];
            if (idx === seq[k]) {
                flashClass(cell, 'ok', 220);
                k += 1;
                if (k >= seq.length) {
                    round += 1;
                    paintDots();
                    phase = 'wait';
                    grid.classList.add('locked');
                    if (round >= rounds) {
                        ctx.status('Sequence accepted', 'ok');
                        ctx.finish(true, { rounds: rounds, mistakes: mistakes });
                        return;
                    }
                    ctx.status('Sequence accepted', 'ok');
                    ctx.after(520, function () { newSeq(); show(); });
                }
            } else {
                mistakes += 1;
                lives -= 1;
                ctx.lives(lives, 3);
                flashClass(cell, 'bad', 320);
                ctx.bump();
                if (lives <= 0) { ctx.finish(false, { reason: 'lives', rounds: round, mistakes: mistakes }); return; }
                phase = 'wait';
                grid.classList.add('locked');
                ctx.status('Wrong cell. Watch again', 'bad');
                ctx.after(820, show);
            }
        }
        ctx.timer.start(time);
        newSeq();
        ctx.after(420, show);
        return {};
    };

    /* ── 5.3 DRILL: keep the bit in the drifting band ─────── */
    GAMES.drill = function (ctx) {
        var seconds = Number(ctx.params.seconds) > 0 ? Number(ctx.params.seconds) : 10;
        var speed = ctx.speed, d = ctx.difficulty;
        var H = 250;
        var bh = 0.135 - d * 0.013;
        var p = 0.5, target = 0.5, c = 0.5, tt = 0, progress = 0, heat = 0, overheats = 0, inside = false;
        var ph1 = ctx.rng() * 6.283, ph2 = ctx.rng() * 6.283, ph3 = ctx.rng() * 6.283;
        var keys = { up: false, down: false };
        var chuckAng = 0, stripeOff = 0;

        ctx.win('Drilled through');
        ctx.hints([
            { keys: ['MOUSE'], label: 'Move up and down to keep the bit in the green band' },
            { keys: ['W', 'S'], label: 'Steer' }
        ]);
        ctx.status('Keep the bit cool', 'go');
        if (Number(ctx.params.time) > 0) { ctx.timer.start(Number(ctx.params.time)); }

        var band = el('div', { cls: 'mg-band', style: { height: (bh * 2 * H).toFixed(1) + 'px' } });
        var needle = el('div', { cls: 'mg-needle' });
        var gauge = el('div', { cls: 'mg-gauge' }, [band, needle]);

        var chuckG = svg('g', {}, [
            svg('circle', { 'class': 'mg-drill-chuck', cx: 132, cy: 42, r: 17, 'stroke-width': 1.5 }),
            svg('line', { 'class': 'mg-drill-jaw', x1: 132, y1: 28, x2: 132, y2: 56, 'stroke-width': 2, 'stroke-linecap': 'round' }),
            svg('line', { 'class': 'mg-drill-jaw', x1: 119.9, y1: 35, x2: 144.1, y2: 49, 'stroke-width': 2, 'stroke-linecap': 'round' }),
            svg('line', { 'class': 'mg-drill-jaw', x1: 119.9, y1: 49, x2: 144.1, y2: 35, 'stroke-width': 2, 'stroke-linecap': 'round' })
        ]);
        var stripesG = svg('g', { 'clip-path': 'url(#mg-bit-clip)' });
        for (var s = -1; s < 6; s++) {
            stripesG.appendChild(svg('rect', { 'class': 'mg-drill-stripe', x: 150 + s * 14, y: 34, width: 5, height: 16, transform: 'skewX(-30)' }));
        }
        var sparks = svg('g', { 'class': 'mg-drill-sparks' }, [
            svg('circle', { 'class': 'mg-drill-spark', cx: 199, cy: 40, r: 1.6 }),
            svg('circle', { 'class': 'mg-drill-spark', cx: 201, cy: 45, r: 1.2, style: 'animation-delay:.09s' }),
            svg('circle', { 'class': 'mg-drill-spark', cx: 198, cy: 44, r: 1.4, style: 'animation-delay:.18s' })
        ]);
        var drillSvg = svg('svg', { 'class': 'mg-drill-svg', viewBox: '0 0 220 110' }, [
            svg('defs', {}, [svg('clipPath', { id: 'mg-bit-clip' }, [svg('rect', { x: 149, y: 36, width: 52, height: 12, rx: 3 })])]),
            svg('rect', { 'class': 'mg-drill-grip', x: 30, y: 52, width: 28, height: 50, rx: 7, 'stroke-width': 1.5 }),
            svg('rect', { 'class': 'mg-drill-body', x: 12, y: 20, width: 112, height: 44, rx: 11, 'stroke-width': 1.5 }),
            svg('rect', { 'class': 'mg-drill-grip', x: 62, y: 60, width: 12, height: 14, rx: 3, 'stroke-width': 1.5 }),
            svg('rect', { 'class': 'mg-drill-bit', x: 149, y: 36, width: 52, height: 12, rx: 3 }),
            stripesG,
            chuckG,
            svg('rect', { 'class': 'mg-drill-hole', x: 202, y: 10, width: 14, height: 64, rx: 2, 'stroke-width': 1 }),
            sparks
        ]);
        var pct = el('span', { cls: 'mg-pct', html: '0<small>%</small>' });
        var progFill = el('div', { cls: 'mg-prog-fill' });
        var state = el('span', { cls: 'mg-drill-s', text: 'Find the band' });
        var drillWrap = el('div', { cls: 'mg-drill-mid' }, [
            el('div', { cls: 'mg-drill-fig' }, [drillSvg]), pct,
            el('div', { cls: 'mg-prog' }, [progFill]), state
        ]);
        var heatFill = el('div', { cls: 'mg-heat-fill' });
        var heatEl = el('div', { cls: 'mg-heat' }, [heatFill, el('i', { cls: 'mg-heat-mark' })]);
        var wrap = el('div', { cls: 'mg-drill' }, [
            el('div', { cls: 'mg-gauge-wrap' }, [gauge, el('span', { cls: 'mg-gauge-l', text: 'Temp' })]),
            drillWrap,
            el('div', { cls: 'mg-heat-wrap' }, [heatEl, el('span', { cls: 'mg-gauge-l', text: 'Heat' })])
        ]);
        ctx.body.appendChild(wrap);

        function onMove(e) {
            var r = gauge.getBoundingClientRect();
            if (r.height <= 0) { return; }
            target = clamp((e.clientY - r.top) / r.height, 0, 1);
        }
        window.addEventListener('pointermove', onMove);

        ctx.onKey(function (e) {
            var k = e.key;
            if (k === 'w' || k === 'W' || k === 'ArrowUp') { keys.up = true; return true; }
            if (k === 's' || k === 'S' || k === 'ArrowDown') { keys.down = true; return true; }
            return false;
        });
        ctx.onKeyUp(function (e) {
            var k = e.key;
            if (k === 'w' || k === 'W' || k === 'ArrowUp') { keys.up = false; }
            if (k === 's' || k === 'S' || k === 'ArrowDown') { keys.down = false; }
        });

        ctx.raf(function (dt) {
            tt += dt;
            if (keys.up) { target = clamp(target - 0.75 * dt, 0, 1); }
            if (keys.down) { target = clamp(target + 0.75 * dt, 0, 1); }
            c = 0.5 + 0.3 * Math.sin(tt * 0.8 * speed + ph1) + 0.12 * Math.sin(tt * 2.1 * speed + ph2) + 0.05 * Math.sin(tt * 4.3 * speed + ph3);
            c = clamp(c, bh + 0.02, 1 - bh - 0.02);
            p +=(target - p) * Math.min(1, dt * 11);
            inside = Math.abs(p - c) <= bh;
            if (inside) {
                progress += dt * 100 / seconds;
                heat = Math.max(0, heat - 22 * dt);
            } else {
                heat += (28 + d * 7) * speed * dt;
            }
            var over = false;
            if (heat >= 100) {
                heat = 0;
                overheats += 1;
                progress = Math.max(0, progress - 25);
                over = true;
                ctx.bump();
            }
            chuckAng = (chuckAng + (inside ? 900 : 300) * dt) % 360;
            stripeOff = (stripeOff + (inside ? 150 : 45) * dt) % 14;
            chuckG.setAttribute('transform', 'rotate(' + chuckAng.toFixed(1) + ' 132 42)');
            stripesG.setAttribute('transform', 'translate(' + stripeOff.toFixed(2) + ' 0)');

            band.style.transform = 'translateY(' + ((c - bh) * H).toFixed(2) + 'px)';
            needle.style.transform = 'translateY(' + (p * H).toFixed(2) + 'px)';
            heatFill.style.transform = 'scaleY(' + (heat / 100).toFixed(4) + ')';
            progFill.style.transform = 'scaleX(' + (progress / 100).toFixed(4) + ')';
            pct.innerHTML = Math.floor(progress) + '<small>%</small>';
            gauge.classList.toggle('in', inside);
            gauge.classList.toggle('hot', !inside && heat > 60);
            heatEl.classList.toggle('hot', heat > 60);
            wrap.classList.toggle('on', inside);
            if (over) {
                state.className = 'mg-drill-s hot';
                state.textContent = t('Overheated. Progress dropped');
                ctx.status('Overheated', 'bad');
            } else if (inside) {
                state.className = 'mg-drill-s ok';
                state.textContent = t('Drilling');
                ctx.status('Keep the bit cool', 'go');
            } else if (heat > 60) {
                state.className = 'mg-drill-s hot';
                state.textContent = t('Too hot. Get back in the band');
                ctx.status('Heat is climbing', 'warn');
            } else {
                state.className = 'mg-drill-s warm';
                state.textContent = t('Outside the band');
                ctx.status('Heat is climbing', 'warn');
            }
            if (progress >= 100) {
                progress = 100;
                ctx.finish(true, { seconds: Math.round(tt * 10) / 10, overheats: overheats });
            }
        });
        return { destroy: function () { window.removeEventListener('pointermove', onMove); } };
    };

    /* ── 5.4 THERMITE: memorise the lit cells, then burn them ── */
    GAMES.thermite = function (ctx) {
        var size = clamp(int(ctx.params.size) || 5, 3, 7);
        var count = clamp(int(ctx.params.count) || (4 + ctx.difficulty), 1, size * size - 1);
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time;
        var memo = 2.5 + size * 0.4;
        var total = size * size, cells = [], i, found = 0, strikes = 0, phase = 'memo';
        var pool = [];
        for (i = 0; i < total; i++) { pool.push(i); }
        shuffle(pool, ctx.rng);
        var picks = {};
        for (i = 0; i < count; i++) { picks[pool[i]] = true; }

        ctx.win('Burned through');
        if (size >= 6) { ctx.wide(); }
        ctx.lives(3, 3, 'Strikes');
        ctx.hints([{ keys: ['CLICK'], label: 'Click every cell that was lit' }]);
        ctx.status('Memorise the pattern', 'warn');
        ctx.count(tf('%s cells', count));

        var memoFill = el('div', { cls: 'mg-memo-fill' });
        var memoBar = el('div', { cls: 'mg-memo' }, [memoFill]);
        var grid = el('div', {
            cls: 'mg-grid locked' + (size >= 7 ? ' small' : ''),
            style: { gridTemplateColumns: 'repeat(' + size + ', ' + (size >= 7 ? 50 : 58) + 'px)' }
        });
        for (i = 0; i < total; i++) {
            (function (idx) {
                var cell = el('button', { cls: 'mg-cell' + (picks[idx] ? ' lit' : ''), attrs: { type: 'button' } });
                cell.addEventListener('click', function () { press(idx); });
                cells.push(cell);
                grid.appendChild(cell);
            }(i));
        }
        ctx.body.appendChild(memoBar);
        ctx.body.appendChild(grid);

        window.requestAnimationFrame(function () {
            window.requestAnimationFrame(function () {
                memoFill.style.transition = 'transform ' + memo + 's linear';
                memoFill.style.transform = 'scaleX(0)';
            });
        });
        ctx.after(memo * 1000, function () {
            for (var n = 0; n < total; n++) { cells[n].classList.remove('lit'); }
            phase = 'input';
            grid.classList.remove('locked');
            memoBar.style.visibility = 'hidden';
            ctx.status('Burn the cells you remember', 'go');
            ctx.count(tf('%s of %s found', found, count));
            ctx.timer.start(time);
        });

        function press(idx) {
            if (phase !== 'input') { return; }
            var cell = cells[idx];
            if (cell.classList.contains('found')) { return; }
            if (picks[idx]) {
                cell.classList.add('found');
                found += 1;
                ctx.count(tf('%s of %s found', found, count));
                if (found >= count) {
                    ctx.status('Pattern complete', 'ok');
                    ctx.finish(true, { mistakes: strikes, cells: count });
                }
            } else {
                strikes += 1;
                ctx.lives(3 - strikes, 3, 'Strikes');
                flashClass(cell, 'bad', 320);
                ctx.bump();
                ctx.status('That cell was dark', 'bad');
                if (strikes >= 3) { ctx.finish(false, { reason: 'lives', mistakes: strikes, found: found }); return; }
                ctx.after(700, function () { if (phase === 'input') { ctx.status('Burn the cells you remember', 'go'); } });
            }
        }
        return {};
    };

    /* ── 5.5 KEYPAD: type the code ─────────────────────────── */
    GAMES.keypad = function (ctx) {
        var code = String(ctx.params.code === undefined || ctx.params.code === null ? '' : ctx.params.code).replace(/\D/g, '');
        var known = true;
        if (!code && window.HeistHUD && window.HeistHUD.lastCode) {
            code = String(window.HeistHUD.lastCode).replace(/\D/g, '');
        }
        var digits = clamp(int(ctx.params.digits) || 4, 2, 10);
        if (!code) {
            known = false;
            for (var n = 0; n < digits; n++) { code += String(Math.floor(ctx.rng() * 10)); }
        }
        var len = code.length;
        var attempts = clamp(int(ctx.params.attempts) || 3, 1, 9);
        var maxAttempts = attempts;
        var used = 0, entry = '', locked = false;

        ctx.win('Unlocked');
        ctx.lives(attempts, attempts, 'Tries');
        ctx.hints([
            { keys: ['0-9'], label: 'Type' },
            { keys: ['BACKSPACE'], label: 'Delete' },
            { keys: ['ENTER'], label: 'Confirm' }
        ]);
        if (Number(ctx.params.time) > 0) { ctx.timer.start(Number(ctx.params.time)); }

        var slots = [], i;
        var slotsRow = el('div', { cls: 'mg-kp-slots' });
        for (i = 0; i < len; i++) { slots.push(el('span', { cls: 'mg-slot' })); slotsRow.appendChild(slots[i]); }
        var msg = el('div', { cls: 'mg-kp-msg' + (known ? '' : ' warn'), text: known ? 'Enter the code' : 'You do not know the code' });
        var screen = el('div', { cls: 'mg-kp-screen' }, [slotsRow, msg]);

        var keyEls = {};
        var keys = el('div', { cls: 'mg-keys' });
        var layout = ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'C', '0', 'ENTER'];
        layout.forEach(function (k) {
            var b;
            if (k === 'ENTER') {
                b = el('button', { cls: 'mg-key enter', attrs: { type: 'button' }, html: icon('check', 18), title: 'Confirm' });
            } else if (k === 'C') {
                b = el('button', { cls: 'mg-key fn', attrs: { type: 'button' }, text: 'Clear' });
            } else {
                b = el('button', { cls: 'mg-key', attrs: { type: 'button' }, text: k, raw: true });
            }
            b.addEventListener('click', function () { press(k); });
            keyEls[k] = b;
            keys.appendChild(b);
        });
        ctx.body.appendChild(el('div', { cls: 'mg-kp' }, [screen, keys]));

        function paint(kind) {
            for (var s = 0; s < len; s++) {
                slots[s].textContent = entry.charAt(s) || '';
                slots[s].className = 'mg-slot' + (kind ? ' ' + kind : (s === entry.length ? ' cur' : ''));
            }
        }
        function blink(k) {
            var b = keyEls[k];
            if (b) { flashClass(b, 'press', 120); }
        }
        function press(k) {
            if (locked) { return; }
            blink(k);
            if (k === 'C') { entry = ''; }
            else if (k === 'BACK') { entry = entry.slice(0, -1); }
            else if (k === 'ENTER') { submit(); return; }
            else if (entry.length < len) { entry += k; }
            paint();
        }
        function submit() {
            if (entry.length < len) {
                msg.className = 'mg-kp-msg warn';
                msg.textContent = tf('The code has %s digits', len);
                return;
            }
            used += 1;
            if (entry === code) {
                locked = true;
                paint('ok');
                msg.className = 'mg-kp-msg ok';
                msg.textContent = t('Code accepted');
                ctx.finish(true, { attempts: used });
                return;
            }
            attempts -= 1;
            ctx.lives(attempts, maxAttempts, 'Tries');
            paint('bad');
            retrigger(slotsRow, 'shake');
            msg.className = 'mg-kp-msg bad';
            msg.textContent = attempts > 1 ? tf('Wrong code. %s tries left', attempts)
                : (attempts === 1 ? t('Wrong code. One try left') : t('Wrong code'));
            ctx.bump();
            entry = '';
            if (attempts <= 0) { locked = true; ctx.finish(false, { reason: 'lives', attempts: used }); return; }
            locked = true;
            ctx.after(420, function () { locked = false; paint(); });
        }
        ctx.onKey(function (e) {
            var k = e.key;
            if (/^[0-9]$/.test(k)) { press(k); return true; }
            if (k === 'Backspace') { press('BACK'); return true; }
            if (k === 'Enter' || k === 'NumpadEnter') { press('ENTER'); return true; }
            if (k === 'Delete' || k === 'c' || k === 'C') { press('C'); return true; }
            return false;
        });
        paint();
        return {};
    };

    /* ── 5.6 SAFE: listen to the dial, lock each number ────── */
    GAMES.safe = function (ctx) {
        var digits = clamp(int(ctx.params.digits) || 3, 1, 6);
        var speed = ctx.speed;
        var targets = [], prev = -100, i;
        for (i = 0; i < digits; i++) {
            var v, guard = 0;
            do { v = Math.floor(ctx.rng() * 100); guard++; } while (circDist(v, prev, 100) < 15 && guard < 30);
            targets.push(v);
            prev = v;
        }
        var fine = 0, value = 0, idx = 0, strikes = 0, locked = false;
        var hold = { l: false, r: false, since: 0 };
        var CX = 150, CY = 150;

        ctx.win('Safe open');
        ctx.lives(3, 3, 'Strikes');
        ctx.hints([
            { keys: ['A', 'D'], label: 'Turn the dial' },
            { keys: ['WHEEL'], label: 'Fine turn' },
            { keys: ['SPACE', 'E'], label: 'Lock the number' }
        ]);
        ctx.status('Listen for the click', 'go');
        ctx.count(tf('Number %s of %s', 1, digits));

        var slots = [];
        var slotsRow = el('div', { cls: 'mg-safe-slots' });
        for (i = 0; i < digits; i++) { slots.push(el('span', { cls: 'mg-slot dim', text: '--', raw: true })); slotsRow.appendChild(slots[i]); }

        var dialG = svg('g', {});
        for (i = 0; i < 100; i++) {
            var big = i % 10 === 0;
            var p1 = polar(CX, CY, 118, i * 3.6), p2 = polar(CX, CY, big ? 104 : 110, i * 3.6);
            dialG.appendChild(svg('line', {
                'class': 'mg-dial-tick' + (big ? ' big' : ''),
                x1: p1[0].toFixed(2), y1: p1[1].toFixed(2), x2: p2[0].toFixed(2), y2: p2[1].toFixed(2),
                'stroke-width': big ? 2 : 1, 'stroke-linecap': 'round'
            }));
            if (big) {
                var pt = polar(CX, CY, 90, i * 3.6);
                dialG.appendChild(svg('text', {
                    'class': 'mg-dial-num', x: pt[0].toFixed(2), y: pt[1].toFixed(2),
                    'text-anchor': 'middle', 'dominant-baseline': 'central',
                    transform: 'rotate(' + (i * 3.6) + ' ' + pt[0].toFixed(2) + ' ' + pt[1].toFixed(2) + ')'
                }, [String(i)]));
            }
        }
        var dial = svg('svg', { viewBox: '0 0 300 300' }, [
            svg('circle', { 'class': 'mg-dial-rim', cx: CX, cy: CY, r: 142, 'stroke-width': 1.5 }),
            svg('circle', { 'class': 'mg-dial-face', cx: CX, cy: CY, r: 122, 'stroke-width': 1 }),
            dialG,
            svg('circle', { 'class': 'mg-dial-hub', cx: CX, cy: CY, r: 56, 'stroke-width': 1 }),
            svg('path', { 'class': 'mg-dial-needle', d: 'M150 6l-7 16h14z' })
        ]);
        var rings = [el('i', { cls: 'mg-ring r1' }), el('i', { cls: 'mg-ring r2' }), el('i', { cls: 'mg-ring r3' })];
        var readout = el('span', { cls: 'mg-safe-v', text: '00', raw: true });
        var kind = el('span', { cls: 'mg-safe-k', text: 'Listen' });
        var wrap = el('div', { cls: 'mg-safe' }, [dial, rings, el('div', { cls: 'mg-safe-center' }, [readout, kind])]);
        ctx.body.appendChild(slotsRow);
        ctx.body.appendChild(wrap);

        function onWheel(e) {
            e.preventDefault();
            if (locked) { return; }
            fine += (e.deltaY > 0 ? 1 : -1) * (e.shiftKey ? 5 : 1);
        }
        ctx.card.addEventListener('wheel', onWheel, { passive: false });

        function lock() {
            if (locked) { return; }
            if (circDist(value, targets[idx], 100) <= 1) {
                slots[idx].textContent = pad2(targets[idx]);
                slots[idx].className = 'mg-slot ok';
                idx += 1;
                kind.className = 'mg-safe-k ok';
                kind.textContent = t('Click. Number locked');
                if (idx >= digits) {
                    ctx.status('The lock gave way', 'ok');
                    ctx.finish(true, { strikes: strikes });
                    return;
                }
                ctx.status('Find the next number', 'go');
                ctx.count(tf('Number %s of %s', idx + 1, digits));
                locked = true;
                ctx.after(500, function () { locked = false; });
            } else {
                strikes += 1;
                ctx.lives(3 - strikes, 3, 'Strikes');
                retrigger(wrap, 'shake');
                kind.className = 'mg-safe-k bad';
                kind.textContent = t('No click. The dial reset');
                ctx.status('Wrong number', 'bad');
                ctx.bump();
                fine = 0;
                if (strikes >= 3) { ctx.finish(false, { reason: 'lives', strikes: strikes, solved: idx }); return; }
                locked = true;
                ctx.after(520, function () { locked = false; ctx.status('Listen for the click', 'go'); });
            }
        }
        ctx.onKey(function (e) {
            var k = e.key;
            if (isSpaceOrE(e)) { if (!e.repeat) { lock(); } return true; }
            if (k === 'a' || k === 'A' || k === 'ArrowLeft') {
                if (!e.repeat && !locked) { fine -= 1; hold.l = true; hold.since = performance.now(); }
                return true;
            }
            if (k === 'd' || k === 'D' || k === 'ArrowRight') {
                if (!e.repeat && !locked) { fine += 1; hold.r = true; hold.since = performance.now(); }
                return true;
            }
            return false;
        });
        ctx.onKeyUp(function (e) {
            var k = e.key;
            if (k === 'a' || k === 'A' || k === 'ArrowLeft') { hold.l = false; }
            if (k === 'd' || k === 'D' || k === 'ArrowRight') { hold.r = false; }
        });
        ctx.raf(function (dt, now) {
            if (!locked && (hold.l || hold.r) && now - hold.since > 170) {
                fine += (hold.r ? 1 : -1) * 22 * speed * dt;
            }
            value = ((Math.round(fine) % 100) + 100) % 100;
            dialG.setAttribute('transform', 'rotate(' + (-fine * 3.6).toFixed(2) + ' ' + CX + ' ' + CY + ')');
            readout.textContent = pad2(value);
            if (locked) { return; }
            var dist = circDist(value, targets[idx], 100);
            rings[0].classList.toggle('on', dist <= 12);
            rings[1].classList.toggle('on', dist <= 6);
            rings[2].classList.toggle('on', dist <= 2);
            rings[2].classList.toggle('pulse', dist <= 2);
            rings[1].classList.toggle('pulse', dist <= 6 && dist > 2);
            if (dist <= 2) { kind.className = 'mg-safe-k near'; kind.textContent = t('Loud tick'); }
            else if (dist <= 6) { kind.className = 'mg-safe-k near'; kind.textContent = t('Clear tick'); }
            else if (dist <= 12) { kind.className = 'mg-safe-k'; kind.textContent = t('Faint tick'); }
            else { kind.className = 'mg-safe-k'; kind.textContent = t('Listen'); }
        });
        return { destroy: function () { ctx.card.removeEventListener('wheel', onWheel); } };
    };

    /* ── 5.7 WIRES: connect each colour to its match ───────── */
    GAMES.wires = function (ctx) {
        var pairs = clamp(int(ctx.params.pairs) || 4, 2, 6);
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time;
        var COLORS = [
            ['red', '#E5564B'], ['green', '#34C77B'], ['blue', '#1F5EFF'],
            ['yellow', '#E5A93C'], ['purple', '#A66DF0'], ['orange', '#F0803C']
        ];
        var left = shuffle(COLORS.slice(), ctx.rng).slice(0, pairs);
        var right = shuffle(left.slice(), ctx.rng);
        if (pairs > 1) {
            var same = true;
            for (var q = 0; q < pairs; q++) { if (right[q] !== left[q]) { same = false; break; } }
            if (same) { var tmp = right[0]; right[0] = right[1]; right[1] = tmp; }
        }
        var sel = -1, matched = 0, strikes = 0, lSock = [], rSock = [], i;

        ctx.win('Circuit cut');
        ctx.lives(3, 3, 'Strikes');
        ctx.hints([{ keys: ['CLICK'], label: 'Pick a wire on the left, then its colour on the right' }]);
        ctx.status('Match the colours', 'go');
        ctx.count(tf('%s of %s connected', 0, pairs));

        var lines = svg('svg', {});
        var live = svg('line', { 'class': 'mg-wire live', x1: 0, y1: 0, x2: 0, y2: 0 });
        live.style.display = 'none';
        lines.appendChild(live);
        var colL = el('div', { cls: 'mg-wcol l' });
        var colR = el('div', { cls: 'mg-wcol r' });
        for (i = 0; i < pairs; i++) {
            (function (n) {
                var ls = el('button', { cls: 'mg-sock', attrs: { type: 'button' }, data: { color: left[n][0] } }, [
                    el('span', { cls: 'mg-sock-t', text: String(n + 1), raw: true }),
                    el('span', { cls: 'mg-sock-w', style: { background: left[n][1] } })
                ]);
                var rs = el('button', { cls: 'mg-sock', attrs: { type: 'button' }, data: { color: right[n][0] } }, [
                    el('span', { cls: 'mg-sock-w', style: { background: right[n][1] } }),
                    el('span', { cls: 'mg-sock-t', text: '', raw: true })
                ]);
                ls.addEventListener('click', function () { pickLeft(n); });
                rs.addEventListener('click', function () { pickRight(n); });
                lSock.push(ls); rSock.push(rs);
                colL.appendChild(ls); colR.appendChild(rs);
            }(i));
        }
        var wrap = el('div', { cls: 'mg-wires' }, [lines, colL, colR]);
        ctx.body.appendChild(wrap);

        function anchor(node, side) {
            var w = wrap.getBoundingClientRect(), r = node.getBoundingClientRect();
            return [side === 'l' ? (r.right - w.left) : (r.left - w.left), r.top - w.top + r.height / 2];
        }
        function drawLine(a, b, color, cls) {
            var ln = svg('line', { 'class': 'mg-wire' + (cls ? ' ' + cls : ''), x1: a[0], y1: a[1], x2: b[0], y2: b[1] });
            if (color) { ln.setAttribute('stroke', color); }
            lines.appendChild(ln);
            return ln;
        }
        function pickLeft(n) {
            if (lSock[n].classList.contains('done')) { return; }
            if (sel >= 0) { lSock[sel].classList.remove('sel'); }
            sel = n;
            lSock[n].classList.add('sel');
            live.setAttribute('stroke', left[n][1]);
            var a = anchor(lSock[n], 'l');
            live.setAttribute('x1', a[0]); live.setAttribute('y1', a[1]);
            live.setAttribute('x2', a[0]); live.setAttribute('y2', a[1]);
            live.style.display = '';
        }
        function pickRight(n) {
            if (sel < 0 || rSock[n].classList.contains('done')) { return; }
            var a = anchor(lSock[sel], 'l'), b = anchor(rSock[n], 'r');
            live.style.display = 'none';
            if (right[n][0] === left[sel][0]) {
                drawLine(a, b, left[sel][1]);
                lSock[sel].classList.remove('sel');
                lSock[sel].classList.add('done');
                rSock[n].classList.add('done');
                matched += 1;
                sel = -1;
                ctx.count(tf('%s of %s connected', matched, pairs));
                if (matched >= pairs) {
                    ctx.status('Every wire is connected', 'ok');
                    ctx.finish(true, { strikes: strikes, pairs: pairs });
                }
            } else {
                strikes += 1;
                ctx.lives(3 - strikes, 3, 'Strikes');
                var bad = drawLine(a, b, null, 'bad');
                flashClass(rSock[n], 'bad', 340);
                ctx.after(340, function () { if (bad.parentNode) { bad.parentNode.removeChild(bad); } });
                ctx.status('Wrong wire', 'bad');
                ctx.bump();
                if (strikes >= 3) { ctx.finish(false, { reason: 'lives', strikes: strikes, matched: matched }); return; }
                ctx.after(700, function () { ctx.status('Match the colours', 'go'); });
                if (sel >= 0) {
                    var again = anchor(lSock[sel], 'l');
                    live.setAttribute('x2', again[0]); live.setAttribute('y2', again[1]);
                    live.style.display = '';
                }
            }
        }
        function onMove(e) {
            if (sel < 0) { return; }
            var w = wrap.getBoundingClientRect();
            live.setAttribute('x2', clamp(e.clientX - w.left, 0, w.width));
            live.setAttribute('y2', clamp(e.clientY - w.top, 0, w.height));
        }
        wrap.addEventListener('pointermove', onMove);
        ctx.timer.start(time);
        return {};
    };

    /* ── 5.8 SKILL CHECK: a marker, a zone, N rounds ───────── */
    GAMES.skillcheck = function (ctx) {
        var rounds = clamp(int(ctx.params.rounds) || 3, 1, 10);
        var speed = ctx.speed, d = ctx.difficulty;
        var round = 0, x = 0.02, dir = 1, zoneL = 0, zoneW = 0, vel = 0, busy = false, width = 0;

        ctx.win('Done');
        ctx.hints([{ keys: ['SPACE', 'E'], label: 'Stop the marker inside the zone' }]);
        ctx.status('Hit the zone', 'go');

        var dots = el('span', { cls: 'mg-dots' });
        function paintDots() {
            while (dots.firstChild) { dots.removeChild(dots.firstChild); }
            for (var r = 0; r < rounds; r++) {
                dots.appendChild(el('i', { cls: 'mg-dot' + (r < round ? ' done' : (r === round ? ' on' : '')) }));
            }
        }
        ctx.count(dots);
        var ticks = el('div', { cls: 'mg-sk-ticks' });
        for (var n = 0; n < 5; n++) { ticks.appendChild(el('i')); }
        var zone = el('div', { cls: 'mg-zone' });
        var marker = el('div', { cls: 'mg-marker' });
        var bar = el('div', { cls: 'mg-sk-bar' }, [ticks, zone, marker]);
        ctx.body.appendChild(el('div', { cls: 'mg-sk' }, [bar]));

        function newZone() {
            zoneW = Math.max(0.06, 0.22 - d * 0.02 - round * 0.025);
            var guard = 0;
            do { zoneL = 0.1 + ctx.rng() * (0.8 - zoneW); guard++; } while (Math.abs(zoneL + zoneW / 2 - x) < 0.22 && guard < 20);
            vel = (0.55 + d * 0.1) * speed * (1 + round * 0.16);
            zone.style.left = (zoneL * 100).toFixed(2) + '%';
            zone.style.width = (zoneW * 100).toFixed(2) + '%';
            zone.className = 'mg-zone';
            paintDots();
        }
        ctx.raf(function (dt) {
            if (!width) { width = bar.clientWidth; }
            x += dir * vel * dt;
            if (x > 1) { x = 2 - x; dir = -1; }
            if (x < 0) { x = -x; dir = 1; }
            marker.style.transform = 'translateX(' + (x * width).toFixed(2) + 'px)';
        });
        ctx.onKey(function (e) {
            if (!isSpaceOrE(e)) { return false; }
            if (e.repeat || busy) { return true; }
            hit();
            return true;
        });
        function hit() {
            if (busy) { return; }
            if (x >= zoneL && x <= zoneL + zoneW) {
                round += 1;
                zone.className = 'mg-zone ok';
                paintDots();
                if (round >= rounds) {
                    ctx.status('Clean', 'ok');
                    ctx.finish(true, { rounds: rounds });
                    return true;
                }
                ctx.status('Good. Again', 'ok');
                busy = true;
                ctx.after(280, function () { newZone(); busy = false; ctx.status('Hit the zone', 'go'); });
            } else {
                zone.className = 'mg-zone bad';
                ctx.status('Missed', 'bad');
                ctx.finish(false, { reason: 'miss', rounds: round });
            }
            return true;
        }
        newZone();
        return {};
    };

    /* ── 5.9 PROGRESS: a plain bar (Core.Progress fallback) ── */
    GAMES.progress = function (ctx) {
        var seconds = Math.max(0.2, Number(ctx.params.seconds) || 5);
        var label = (typeof ctx.params.label === 'string' && ctx.params.label) ? ctx.params.label : 'Working';
        var canCancel = !(ctx.params.cancel === false || ctx.params.cancel === 0 || ctx.params.cancel === 'false');
        var elapsed = 0;

        ctx.verdictMs(0);
        ctx.noEscape(!canCancel);
        ctx.bottom();
        ctx.hints(canCancel ? [{ keys: ['ESC'], label: 'Cancel' }] : []);

        var val = el('span', { cls: 'mg-prog-v', text: '0%', raw: true });
        var fill = el('div', { cls: 'mg-prog-fill' });
        ctx.body.appendChild(el('div', { cls: 'mg-prog-row' }, [
            el('span', { cls: 'mg-prog-l', text: label }), val]));
        ctx.body.appendChild(el('div', { cls: 'mg-prog' }, [fill]));

        ctx.raf(function (dt) {
            elapsed += dt;
            var f = clamp(elapsed / seconds, 0, 1);
            fill.style.transform = 'scaleX(' + f.toFixed(4) + ')';
            val.textContent = Math.floor(f * 100) + '%';
            if (elapsed >= seconds) { ctx.finish(true, { seconds: seconds }); }
        });
        return {};
    };

    /* ==========================================================
       5B. THE SECOND SET: circuit, signal, fingerprint, lights,
           sequence, maze, rotary, anagram
       ========================================================== */

    /* direction of an arrow key (and WASD when asked): 0 N, 1 E, 2 S, 3 W */
    var DIRS = [[0, -1], [1, 0], [0, 1], [-1, 0]];
    function arrowDir(e, wasd) {
        var k = e.key;
        if (k === 'ArrowUp') { return 0; }
        if (k === 'ArrowRight') { return 1; }
        if (k === 'ArrowDown') { return 2; }
        if (k === 'ArrowLeft') { return 3; }
        if (wasd) {
            if (k === 'w' || k === 'W') { return 0; }
            if (k === 'd' || k === 'D') { return 1; }
            if (k === 's' || k === 'S') { return 2; }
            if (k === 'a' || k === 'A') { return 3; }
        }
        return -1;
    }
    function isConfirm(e) {
        return isSpaceOrE(e) || e.key === 'Enter' || e.key === 'NumpadEnter';
    }
    /* a token colour for canvas drawing (with a fallback for a bare page) */
    function cssVar(name, fallback) {
        var v = '';
        try { v = window.getComputedStyle(document.documentElement).getPropertyValue(name); } catch (e) { v = ''; }
        v = String(v || '').trim();
        return v || fallback;
    }
    function rgba(hex, a) {
        var h = String(hex || '').replace('#', '');
        if (h.length === 3) { h = h.charAt(0) + h.charAt(0) + h.charAt(1) + h.charAt(1) + h.charAt(2) + h.charAt(2); }
        if (h.length !== 6) { return 'rgba(244,244,245,' + a + ')'; }
        return 'rgba(' + parseInt(h.slice(0, 2), 16) + ',' + parseInt(h.slice(2, 4), 16) + ',' + parseInt(h.slice(4, 6), 16) + ',' + a + ')';
    }

    /* ── 5.10 CIRCUIT: rotate the pipes until the target is live ── */
    function rotMask(mask, r) {
        for (var i = 0; i < (r % 4 + 4) % 4; i++) { mask = ((mask << 1) | (mask >> 3)) & 15; }
        return mask;
    }
    GAMES.circuit = function (ctx) {
        var size = clamp(int(ctx.params.size) || 4, 3, 8);
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time + 10;
        var rng = ctx.rng;
        var CELL = size >= 7 ? 54 : 64, PORT = 30, PAD = 7;
        var W = size * CELL + PORT * 2, H = size * CELL;
        var total = size * size;
        var src = Math.floor(rng() * size), dst = Math.floor(rng() * size);
        var base = [], rot = [], lit = [], tiles = [], onPath = [], moves = 0, litCount = 0;
        var cx = 0, cy = src, i, k, d;

        function idx(x, y) { return y * size + x; }
        function mask(n) { return rotMask(base[n], rot[n]); }
        for (i = 0; i < total; i++) { base.push(0); rot.push(0); lit.push(false); onPath.push(false); }

        /* 1. a guaranteed path: randomised depth-first search, the stack is the path */
        var seen = [], stack = [[0, src]], found = false;
        seen[idx(0, src)] = true;
        while (stack.length && !found) {
            var top = stack[stack.length - 1], x = top[0], y = top[1];
            if (x === size - 1 && y === dst) { found = true; break; }
            var order = shuffle([0, 1, 2, 3], rng), moved = false;
            for (i = 0; i < 4; i++) {
                var nx = x + DIRS[order[i]][0], ny = y + DIRS[order[i]][1];
                if (nx < 0 || ny < 0 || nx >= size || ny >= size || seen[idx(nx, ny)]) { continue; }
                seen[idx(nx, ny)] = true;
                stack.push([nx, ny]);
                moved = true;
                break;
            }
            if (!moved) { stack.pop(); }
        }
        for (i = 0; i < stack.length; i++) {
            k = idx(stack[i][0], stack[i][1]);
            onPath[k] = true;
            if (i + 1 < stack.length) {
                var dx = stack[i + 1][0] - stack[i][0], dy = stack[i + 1][1] - stack[i][1];
                for (d = 0; d < 4; d++) { if (DIRS[d][0] === dx && DIRS[d][1] === dy) { break; } }
                base[k] |= (1 << d);
                base[idx(stack[i + 1][0], stack[i + 1][1])] |= (1 << ((d + 2) % 4));
            }
        }
        base[idx(0, src)] |= 8;
        base[idx(size - 1, dst)] |= 2;

        /* 2. the filler tiles, plus a few distracting extra openings on the path */
        var FILL = [5, 5, 3, 3, 3, 7, 7, 15, 1, 1];
        for (i = 0; i < total; i++) {
            if (!base[i]) { base[i] = rotMask(FILL[Math.floor(rng() * FILL.length)], Math.floor(rng() * 4)); }
            else if (rng() < 0.22 && base[i] !== 15) {
                var extra = 1 << Math.floor(rng() * 4);
                base[i] |= extra;
            }
        }
        /* 3. scramble every rotation */
        for (i = 0; i < total; i++) { rot[i] = Math.floor(rng() * 4); }

        ctx.win('Circuit closed');
        if (size >= 7) { ctx.wide(); }
        ctx.hints([
            { keys: ['CLICK'], label: 'Rotate a tile' },
            { keys: ['ARROWS'], label: 'Move' },
            { keys: ['SPACE', 'E'], label: 'Rotate' }
        ]);
        ctx.status('Rotate the tiles to power the target', 'go');

        var board = svg('svg', { 'class': 'mg-circuit-svg', viewBox: '0 0 ' + W + ' ' + H, width: W, height: H });
        var srcY = src * CELL + CELL / 2, dstY = dst * CELL + CELL / 2;
        var srcG = svg('g', { 'class': 'mg-circuit-port on' }, [
            svg('line', { 'class': 'mg-circuit-glow', x1: 14, y1: srcY, x2: PORT, y2: srcY }),
            svg('line', { 'class': 'mg-circuit-wire', x1: 14, y1: srcY, x2: PORT, y2: srcY }),
            svg('circle', { 'class': 'mg-circuit-node', cx: 14, cy: srcY, r: 9 }),
            svg('circle', { 'class': 'mg-circuit-core', cx: 14, cy: srcY, r: 3.5 })
        ]);
        var dstG = svg('g', { 'class': 'mg-circuit-port target' }, [
            svg('line', { 'class': 'mg-circuit-glow', x1: W - PORT, y1: dstY, x2: W - 14, y2: dstY }),
            svg('line', { 'class': 'mg-circuit-wire', x1: W - PORT, y1: dstY, x2: W - 14, y2: dstY }),
            svg('circle', { 'class': 'mg-circuit-node', cx: W - 14, cy: dstY, r: 9 }),
            svg('circle', { 'class': 'mg-circuit-core', cx: W - 14, cy: dstY, r: 3.5 })
        ]);
        board.appendChild(srcG);
        board.appendChild(dstG);

        function tileNode(n) {
            var x0 = PORT + (n % size) * CELL, y0 = Math.floor(n / size) * CELL;
            var ccx = x0 + CELL / 2, ccy = y0 + CELL / 2, m = base[n];
            var kids = [
                /* full-cell hit box first, so the transform box is the whole cell */
                svg('rect', { 'class': 'mg-circuit-hit', x: x0, y: y0, width: CELL, height: CELL }),
                svg('rect', { 'class': 'mg-circuit-tile', x: x0 + PAD, y: y0 + PAD, width: CELL - PAD * 2, height: CELL - PAD * 2, rx: 7 })
            ];
            var glow = svg('g', { 'class': 'mg-circuit-g' }), wire = svg('g', { 'class': 'mg-circuit-w' });
            for (var dd = 0; dd < 4; dd++) {
                if (!(m & (1 << dd))) { continue; }
                var ex = ccx + DIRS[dd][0] * CELL / 2, ey = ccy + DIRS[dd][1] * CELL / 2;
                glow.appendChild(svg('line', { 'class': 'mg-circuit-glow', x1: ccx, y1: ccy, x2: ex, y2: ey }));
                wire.appendChild(svg('line', { 'class': 'mg-circuit-wire', x1: ccx, y1: ccy, x2: ex, y2: ey }));
            }
            kids.push(glow, wire, svg('circle', { 'class': 'mg-circuit-dot', cx: ccx, cy: ccy, r: 4.5 }));
            var g = svg('g', { 'class': 'mg-circuit-t' }, kids);
            g.style.transform = 'rotate(' + (rot[n] * 90) + 'deg)';
            g.addEventListener('click', function () { cx = n % size; cy = Math.floor(n / size); turn(n); });
            return g;
        }
        for (i = 0; i < total; i++) { tiles.push(tileNode(i)); board.appendChild(tiles[i]); }
        var cursor = svg('rect', { 'class': 'mg-circuit-cur', x: 0, y: 0, width: CELL - 2, height: CELL - 2, rx: 8 });
        board.appendChild(cursor);
        ctx.body.appendChild(el('div', { cls: 'mg-circuit' }, [board]));

        function paintCursor() {
            cursor.setAttribute('x', PORT + cx * CELL + 1);
            cursor.setAttribute('y', cy * CELL + 1);
        }
        function evaluate() {
            var q = [], n;
            for (n = 0; n < total; n++) { lit[n] = false; }
            var first = idx(0, src);
            if (mask(first) & 8) { lit[first] = true; q.push(first); }
            while (q.length) {
                var cur0 = q.shift(), x = cur0 % size, y = Math.floor(cur0 / size), m = mask(cur0);
                for (var dd = 0; dd < 4; dd++) {
                    if (!(m & (1 << dd))) { continue; }
                    var nx = x + DIRS[dd][0], ny = y + DIRS[dd][1];
                    if (nx < 0 || ny < 0 || nx >= size || ny >= size) { continue; }
                    var nk = idx(nx, ny);
                    if (lit[nk]) { continue; }
                    if (mask(nk) & (1 << ((dd + 2) % 4))) { lit[nk] = true; q.push(nk); }
                }
            }
            litCount = 0;
            for (n = 0; n < total; n++) {
                tiles[n].classList.toggle('on', lit[n]);
                if (lit[n]) { litCount += 1; }
            }
            var last = idx(size - 1, dst);
            var ok = !!(lit[last] && (mask(last) & 2));
            dstG.classList.toggle('on', ok);
            return ok;
        }
        function turn(n) {
            rot[n] += 1;
            moves += 1;
            tiles[n].style.transform = 'rotate(' + (rot[n] * 90) + 'deg)';
            paintCursor();
            ctx.count(tf('%s rotations', moves));
            if (evaluate()) {
                ctx.status('The target is live', 'ok');
                ctx.finish(true, { rotations: moves, size: size });
            } else {
                ctx.status(tf('%s of %s tiles powered', litCount, total), 'go');
            }
        }
        /* never hand out a puzzle that is already solved */
        if (evaluate()) {
            for (i = 0; i < stack.length; i++) {
                k = idx(stack[i][0], stack[i][1]);
                if (base[k] !== 15) { rot[k] += 1; tiles[k].style.transform = 'rotate(' + (rot[k] * 90) + 'deg)'; if (!evaluate()) { break; } }
            }
        }
        ctx.count(tf('%s rotations', 0));
        ctx.status(tf('%s of %s tiles powered', litCount, total), 'go');
        paintCursor();

        ctx.onKey(function (e) {
            var dd = arrowDir(e, false);
            if (dd >= 0) {
                cx = clamp(cx + DIRS[dd][0], 0, size - 1);
                cy = clamp(cy + DIRS[dd][1], 0, size - 1);
                paintCursor();
                return true;
            }
            if (isConfirm(e)) { if (!e.repeat) { turn(idx(cx, cy)); } return true; }
            return false;
        });
        ctx.timer.start(time);
        return {
            debug: {
                tiles: tiles,
                /* clicks per tile that bring the board back to the generated solution */
                solution: function () {
                    var out = [];
                    for (var n = 0; n < total; n++) {
                        var period = base[n] === 15 ? 1 : ((base[n] === 5 || base[n] === 10) ? 2 : 4);
                        var need = (period - (rot[n] % period)) % period;
                        if (need) { out.push({ index: n, turns: need }); }
                    }
                    return out;
                }
            }
        };
    };

    /* ── 5.11 LIGHTS OUT: a press toggles a lamp and its neighbours ── */
    GAMES.lights = function (ctx) {
        var size = clamp(int(ctx.params.size) || 5, 3, 7);
        var moves = clamp(int(ctx.params.moves) || 5, 1, size * size);
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time + 10;
        var total = size * size, on = [], sol = {}, cells = [], pressed = 0, idle = 0, hintAt = -1;
        var cx = Math.floor(size / 2), cy = Math.floor(size / 2), i;

        for (i = 0; i < total; i++) { on.push(false); }
        function flip(n) {
            var x = n % size, y = Math.floor(n / size);
            on[n] = !on[n];
            if (y > 0) { on[n - size] = !on[n - size]; }
            if (y < size - 1) { on[n + size] = !on[n + size]; }
            if (x > 0) { on[n - 1] = !on[n - 1]; }
            if (x < size - 1) { on[n + 1] = !on[n + 1]; }
        }
        /* scramble from all-off with `moves` distinct presses: those presses are the solution */
        var pool = [];
        for (i = 0; i < total; i++) { pool.push(i); }
        shuffle(pool, ctx.rng);
        for (i = 0; i < moves; i++) { flip(pool[i]); sol[pool[i]] = true; }

        ctx.win('Panel dark');
        ctx.hints([
            { keys: ['CLICK'], label: 'Toggle a lamp and its four neighbours' },
            { keys: ['ARROWS'], label: 'Move' },
            { keys: ['SPACE', 'E'], label: 'Press' }
        ]);
        ctx.status('Turn every lamp off', 'go');

        var grid = el('div', { cls: 'mg-lights', style: { gridTemplateColumns: 'repeat(' + size + ', 54px)' } });
        for (i = 0; i < total; i++) {
            (function (n) {
                var b = el('button', { cls: 'mg-lights-lamp', attrs: { type: 'button' } }, [el('i')]);
                b.addEventListener('click', function () { cx = n % size; cy = Math.floor(n / size); press(n); });
                cells.push(b);
                grid.appendChild(b);
            }(i));
        }
        ctx.body.appendChild(grid);

        function remaining() { var c = 0, k; for (k in sol) { c += 1; } return c; }
        function paint() {
            var litN = 0;
            for (var n = 0; n < total; n++) {
                cells[n].classList.toggle('on', on[n]);
                cells[n].classList.toggle('cur', n === cy * size + cx);
                cells[n].classList.toggle('hint', n === hintAt);
                if (on[n]) { litN += 1; }
            }
            ctx.count(tf('%s moves, %s lamps lit', pressed, litN));
            return litN;
        }
        function press(n) {
            flip(n);
            pressed += 1;
            idle = 0;
            hintAt = -1;
            if (sol[n]) { delete sol[n]; } else { sol[n] = true; }
            flashClass(cells[n], 'press', 160);
            var litN = paint();
            if (litN === 0) {
                ctx.status('The panel is dark', 'ok');
                ctx.finish(true, { moves: pressed, optimal: moves });
                return;
            }
            var left = remaining();
            ctx.status(left <= 3 ? tf('Solvable in %s presses', left) : 'Turn every lamp off', left <= 3 ? 'warn' : 'go');
        }
        ctx.onKey(function (e) {
            var dd = arrowDir(e, false);
            if (dd >= 0) {
                cx = clamp(cx + DIRS[dd][0], 0, size - 1);
                cy = clamp(cy + DIRS[dd][1], 0, size - 1);
                paint();
                return true;
            }
            if (isConfirm(e)) { if (!e.repeat) { press(cy * size + cx); } return true; }
            return false;
        });
        ctx.raf(function (dt) {
            idle += dt;
            if (idle >= 20 && hintAt < 0) {
                var keys = Object.keys(sol);
                if (keys.length) {
                    hintAt = Number(keys[Math.floor(ctx.rng() * keys.length)]);
                    paint();
                    ctx.status('Hint: try the marked lamp', 'warn');
                }
            }
        });
        paint();
        ctx.timer.start(time);
        return {
            debug: {
                cells: cells,
                solution: function () { return Object.keys(sol).map(Number); }
            }
        };
    };

    /* ── 5.12 SIGNAL: tune your wave onto the target ───────── */
    GAMES.signal = function (ctx) {
        var n = clamp(int(ctx.params.sliders) || 3, 1, 4);
        var tol = Number(ctx.params.tolerance) > 0 ? Number(ctx.params.tolerance) : 0.08;
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time;
        var rng = ctx.rng;
        var DEFS = [
            { label: 'Frequency', min: 1, max: 6, step: 0.05, dp: 2, def: 2, unit: ' Hz' },
            { label: 'Amplitude', min: 0.2, max: 1, step: 0.01, dp: 2, def: 0.7, unit: '' },
            { label: 'Phase', min: 0, max: 360, step: 2, dp: 0, def: 0, unit: '°' },
            { label: 'Offset', min: -0.4, max: 0.4, step: 0.01, dp: 2, def: 0, unit: '' }
        ];
        var W = 500, H = 170, TRACK = 296, HOLD = 1.2, SAMPLES = 120;
        var target = [], val = [], sel = 0, err = 1, held = 0, dirty = true, drag = -1;
        var hold = { l: false, r: false, since: 0, shift: false };
        var i;
        for (i = 0; i < 4; i++) {
            var df = DEFS[i], range = df.max - df.min;
            if (i < n) {
                target.push(df.min + rng() * range);
                var off = (0.3 + rng() * 0.45) * range * (rng() < 0.5 ? -1 : 1);
                var v = target[i] + off;
                if (i === 2) { v = ((v % 360) + 360) % 360; }
                else if (v < df.min || v > df.max) { v = target[i] - off; }
                val.push(clamp(v, df.min, df.max));
            } else {
                target.push(df.def);
                val.push(df.def);
            }
        }

        ctx.win('Signal locked');
        ctx.hints([
            { keys: ['DRAG'], label: 'Slide' },
            { keys: ['TAB'], label: 'Next slider' },
            { keys: ['LEFT', 'RIGHT'], label: 'Nudge' },
            { keys: ['SHIFT'], label: 'Fine' }
        ]);
        ctx.status('Match the blue wave to the grey target', 'go');

        var canvas = el('canvas', { cls: 'mg-signal-scope', attrs: { width: W, height: H } });
        var g2 = canvas.getContext('2d');
        var COL = {
            grid: cssVar('--line-2', '#2A2A2D'), mid: cssVar('--line-3', '#38383C'),
            target: 'rgba(244,244,245,.42)', mine: cssVar('--brand-400', '#5C7AFF'),
            ok: cssVar('--green', '#34C77B')
        };
        var meterFill = el('div', { cls: 'mg-signal-meter-fill' });
        var meterMark = el('i', { cls: 'mg-signal-meter-mark', style: { left: ((1 - tol) * 100).toFixed(2) + '%' } });
        var meter = el('div', { cls: 'mg-signal-meter' }, [meterFill, meterMark]);
        var lockFill = el('div', { cls: 'mg-signal-lock-fill' });
        var lockBar = el('div', { cls: 'mg-signal-lock' }, [lockFill]);
        var pctEl = el('span', { cls: 'mg-signal-pct', text: '0%', raw: true });
        var meterRow = el('div', { cls: 'mg-signal-row' }, [
            el('span', { cls: 'mg-signal-l', text: 'Match' }), meter, pctEl
        ]);
        var lockRow = el('div', { cls: 'mg-signal-row' }, [
            el('span', { cls: 'mg-signal-l', text: 'Lock' }), lockBar, el('span', { cls: 'mg-signal-pct dim', text: tf('%s s', HOLD.toFixed(1)), raw: true })
        ]);

        var rows = [], knobs = [], vals = [];
        var sliders = el('div', { cls: 'mg-signal-sliders' });
        function valueText(k) { return val[k].toFixed(DEFS[k].dp) + DEFS[k].unit; }
        function setVal(k, v) {
            if (k < 0 || k >= n) { return; }
            var df = DEFS[k];
            v = Math.round(v / df.step) * df.step;
            val[k] = clamp(v, df.min, df.max);
            dirty = true;
            paintSlider(k);
        }
        function paintSlider(k) {
            var df = DEFS[k], p = (val[k] - df.min) / (df.max - df.min);
            knobs[k].style.transform = 'translateX(' + (p * TRACK).toFixed(2) + 'px)';
            vals[k].textContent = valueText(k);
        }
        function select(k) {
            sel = ((k % n) + n) % n;
            for (var q = 0; q < n; q++) { rows[q].classList.toggle('sel', q === sel); }
        }
        for (i = 0; i < n; i++) {
            (function (k) {
                var knob = el('i', { cls: 'mg-signal-knob' });
                var track = el('div', { cls: 'mg-signal-track' }, [el('i', { cls: 'mg-signal-rail' }), knob]);
                var vEl = el('span', { cls: 'mg-signal-v', text: '', raw: true });
                var row = el('div', { cls: 'mg-signal-slider' }, [
                    el('span', { cls: 'mg-signal-k' }, [kbd(String(k + 1)), el('span', { text: DEFS[k].label })]),
                    track, vEl
                ]);
                function fromX(e) {
                    var r = track.getBoundingClientRect();
                    var p = clamp((e.clientX - r.left) / Math.max(1, r.width), 0, 1);
                    setVal(k, DEFS[k].min + p * (DEFS[k].max - DEFS[k].min));
                }
                track.addEventListener('pointerdown', function (e) {
                    e.preventDefault();
                    select(k);
                    drag = k;
                    try { track.setPointerCapture(e.pointerId); } catch (err) { /* no capture, drag still works while over the track */ }
                    fromX(e);
                });
                track.addEventListener('pointermove', function (e) { if (drag === k) { fromX(e); } });
                track.addEventListener('pointerup', function () { drag = -1; });
                track.addEventListener('pointercancel', function () { drag = -1; });
                row.addEventListener('click', function () { select(k); });
                rows.push(row); knobs.push(knob); vals.push(vEl);
                sliders.appendChild(row);
                paintSlider(k);
            }(i));
        }
        ctx.body.appendChild(el('div', { cls: 'mg-signal' }, [canvas, meterRow, lockRow, sliders]));
        select(0);

        function wave(p, x) {
            return p[1] * Math.sin(6.283185307 * p[0] * x + p[2] * Math.PI / 180) + p[3];
        }
        function toY(y) { return H / 2 - y * (H / 2 - 14) / 1.4; }
        function trace(p, color, width) {
            g2.beginPath();
            for (var s = 0; s <= SAMPLES; s++) {
                var x = s / SAMPLES, px = x * W, py = toY(wave(p, x));
                if (s === 0) { g2.moveTo(px, py); } else { g2.lineTo(px, py); }
            }
            g2.strokeStyle = color;
            g2.lineWidth = width;
            g2.lineJoin = 'round';
            g2.stroke();
        }
        function measure() {
            var sum = 0;
            for (var s = 0; s <= SAMPLES; s++) {
                var x = s / SAMPLES;
                sum += Math.abs(wave(val, x) - wave(target, x));
            }
            return clamp(sum / (SAMPLES + 1) / 1.5, 0, 1);
        }
        function draw(locked) {
            g2.clearRect(0, 0, W, H);
            g2.lineWidth = 1;
            g2.strokeStyle = COL.grid;
            for (var q = 1; q < 5; q++) {
                g2.beginPath(); g2.moveTo(q * W / 5 + 0.5, 0); g2.lineTo(q * W / 5 + 0.5, H); g2.stroke();
            }
            g2.beginPath(); g2.moveTo(0, toY(0.7) + 0.5); g2.lineTo(W, toY(0.7) + 0.5); g2.stroke();
            g2.beginPath(); g2.moveTo(0, toY(-0.7) + 0.5); g2.lineTo(W, toY(-0.7) + 0.5); g2.stroke();
            g2.strokeStyle = COL.mid;
            g2.beginPath(); g2.moveTo(0, H / 2 + 0.5); g2.lineTo(W, H / 2 + 0.5); g2.stroke();
            trace(target, COL.target, 2);
            trace(val, locked ? COL.ok : COL.mine, 2.5);
        }
        function paintMeter(locked) {
            meterFill.style.transform = 'scaleX(' + (1 - err).toFixed(4) + ')';
            meter.classList.toggle('ok', locked);
            pctEl.textContent = Math.round((1 - err) * 100) + '%';
            pctEl.classList.toggle('ok', locked);
            lockFill.style.transform = 'scaleX(' + clamp(held / HOLD, 0, 1).toFixed(4) + ')';
        }

        ctx.onKey(function (e) {
            var k = e.key;
            if (k === 'Tab') { select(sel + (e.shiftKey ? -1 : 1)); return true; }
            if (k === 'ArrowDown') { select(sel + 1); return true; }
            if (k === 'ArrowUp') { select(sel - 1); return true; }
            if (/^[1-4]$/.test(k) && Number(k) <= n) { select(Number(k) - 1); return true; }
            var dir = 0;
            if (k === 'ArrowLeft' || k === 'a' || k === 'A') { dir = -1; }
            if (k === 'ArrowRight' || k === 'd' || k === 'D') { dir = 1; }
            if (!dir) { return false; }
            if (!e.repeat) {
                setVal(sel, val[sel] + dir * DEFS[sel].step * (e.shiftKey ? 1 : 4));
                hold.l = dir < 0; hold.r = dir > 0; hold.since = performance.now(); hold.shift = e.shiftKey;
            }
            return true;
        });
        ctx.onKeyUp(function (e) {
            var k = e.key;
            if (k === 'ArrowLeft' || k === 'a' || k === 'A') { hold.l = false; }
            if (k === 'ArrowRight' || k === 'd' || k === 'D') { hold.r = false; }
            if (k === 'Shift') { hold.shift = false; }
        });
        ctx.raf(function (dt, now) {
            if ((hold.l || hold.r) && now - hold.since > 200) {
                setVal(sel, val[sel] + (hold.r ? 1 : -1) * DEFS[sel].step * (hold.shift ? 4 : 14) * dt);
            }
            if (dirty) { err = measure(); dirty = false; }
            var inside = err <= tol;
            held = inside ? held + dt : 0;
            draw(inside);
            paintMeter(inside);
            if (inside) { ctx.status(tf('Hold it. %s percent', Math.round((1 - err) * 100)), 'ok'); }
            else { ctx.status('Match the blue wave to the grey target', 'go'); }
            if (held >= HOLD) {
                ctx.status('Signal locked', 'ok');
                ctx.finish(true, { sliders: n, tolerance: tol });
            }
        });
        ctx.timer.start(time);
        return { debug: { target: target, value: val, set: setVal } };
    };

    /* ── 5.13 FINGERPRINT: pick the fragments that belong to the print ── */
    function fragSpec(r) {
        var count = 3 + (r() < 0.5 ? 1 : 0);
        return {
            count: count,
            gap: 9 + r() * 4,
            curve: (r() * 2 - 1) * 16,
            slope: (r() * 2 - 1) * 10,
            wob: (r() * 2 - 1) * 5,
            minutia: Math.floor(r() * 3),
            mAt: Math.floor(r() * count),
            mX: 0.3 + r() * 0.4
        };
    }
    function fragPaths(s, w, h) {
        var paths = [], top = (h - (s.count - 1) * s.gap) / 2, STEPS = 16;
        for (var j = 0; j < s.count; j++) {
            var y0 = top + j * s.gap, y2 = y0 + s.slope, cx0 = w / 2 + s.wob, cy0 = y0 + s.curve;
            var d = '', gapA = -1, gapB = -1, px = 0, py = 0;
            if (s.minutia === 0 && j === s.mAt) { gapA = s.mX - 0.09; gapB = s.mX + 0.09; }
            for (var q = 0; q <= STEPS; q++) {
                var tt = q / STEPS, u = 1 - tt;
                var x = u * u * 0 + 2 * u * tt * cx0 + tt * tt * w;
                var y = u * u * y0 + 2 * u * tt * cy0 + tt * tt * y2;
                var prevIn = (q - 1) / STEPS, inGap = tt > gapA && tt < gapB;
                if (inGap) { continue; }
                var startNew = q === 0 || (prevIn > gapA && prevIn < gapB);
                d += (startNew ? 'M' : 'L') + x.toFixed(1) + ' ' + y.toFixed(1);
                if (Math.abs(tt - s.mX) < 0.5 / STEPS) { px = x; py = y; }
            }
            paths.push(d);
            if (j === s.mAt && s.minutia === 1) {
                paths.push('M' + px.toFixed(1) + ' ' + py.toFixed(1) + 'l' + (7).toFixed(1) + ' ' + (s.gap * 0.85).toFixed(1));
            } else if (j === s.mAt && s.minutia === 2) {
                paths.push('M' + (px - 1.6).toFixed(1) + ' ' + (py + s.gap / 2).toFixed(1) + 'a1.6 1.6 0 1 0 3.2 0a1.6 1.6 0 1 0 -3.2 0');
            }
        }
        return paths;
    }
    function fragGroup(spec, w, h, cls) {
        var g = svg('g', { 'class': cls || '' });
        fragPaths(spec, w, h).forEach(function (d) { g.appendChild(svg('path', { d: d })); });
        return g;
    }
    GAMES.fingerprint = function (ctx) {
        var need = clamp(int(ctx.params.fragments) || 4, 1, 8);
        var decoys = clamp(int(ctx.params.decoys) || 6, 1, 12);
        var attempts = clamp(int(ctx.params.attempts) || 3, 1, 9), maxTries = attempts;
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time;
        var rng = ctx.rng, FW = 64, FH = 48, SLOTS = 8;
        var specs = [], i;
        for (i = 0; i < SLOTS; i++) { specs.push(fragSpec(rng)); }
        var slotIds = [];
        for (i = 0; i < SLOTS; i++) { slotIds.push(i); }
        shuffle(slotIds, rng);
        var cands = [];
        for (i = 0; i < need; i++) { cands.push({ spec: specs[slotIds[i]], real: true, slot: slotIds[i] }); }
        for (i = 0; i < decoys; i++) { cands.push({ spec: fragSpec(rng), real: false, slot: -1 }); }
        shuffle(cands, rng);
        var total = cands.length, tiles = [], picked = {}, lockedOk = {}, used = 0, busy = false;

        ctx.win('Print matched');
        if (total > 9) { ctx.wide(); }
        ctx.lives(attempts, attempts, 'Tries');
        ctx.hints([
            { keys: ['CLICK', '1-9'], label: 'Select a fragment' },
            { keys: ['ENTER'], label: 'Check' }
        ]);
        ctx.status(tf('Find the %s fragments that belong to the print', need), 'go');

        /* the print: 8 fragments inside an oval, clipped */
        var clipId = 'mg-fp-clip-' + String(ctx.seed);
        var printKids = [
            svg('defs', {}, [svg('clipPath', { id: clipId }, [svg('ellipse', { cx: 100, cy: 120, rx: 86, ry: 110 })])]),
            svg('ellipse', { 'class': 'mg-fingerprint-oval', cx: 100, cy: 120, rx: 86, ry: 110 })
        ];
        var body = svg('g', { 'clip-path': 'url(#' + clipId + ')' });
        for (i = 0; i < SLOTS; i++) {
            var col = i % 2, row = Math.floor(i / 2);
            var gx = 34 + col * 68, gy = 22 + row * 52;
            var fg = fragGroup(specs[i], FW, FH, 'mg-fingerprint-frag');
            fg.setAttribute('transform', 'translate(' + gx + ' ' + gy + ')');
            body.appendChild(fg);
        }
        printKids.push(body);
        var printSvg = svg('svg', { 'class': 'mg-fingerprint-svg', viewBox: '0 0 200 240', width: 200, height: 240 }, printKids);
        var printBox = el('div', { cls: 'mg-fingerprint-print' }, [printSvg, el('span', { cls: 'mg-fingerprint-cap', text: 'Target print' })]);

        var cols = total > 9 ? 4 : 3;
        var grid = el('div', { cls: 'mg-fingerprint-grid', style: { gridTemplateColumns: 'repeat(' + cols + ', 68px)' } });
        var KEYS = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 'Q', 'W', 'E', 'R'];
        for (i = 0; i < total; i++) {
            (function (k) {
                var s = svg('svg', { viewBox: '0 0 ' + FW + ' ' + FH, width: 58, height: 44 }, [fragGroup(cands[k].spec, FW, FH, 'mg-fingerprint-frag')]);
                var b = el('button', { cls: 'mg-fingerprint-tile', attrs: { type: 'button' } }, [
                    s, el('span', { cls: 'mg-fingerprint-n', text: KEYS[k] || '', raw: true })
                ]);
                b.addEventListener('click', function () { toggle(k); });
                tiles.push(b);
                grid.appendChild(b);
            }(i));
        }
        var countEl = el('span', { cls: 'mg-fingerprint-count', text: '', raw: true });
        var checkBtn = el('button', { cls: 'mg-fingerprint-check', attrs: { type: 'button' } }, [
            el('span', { html: icon('check', 16) }), el('span', { text: 'Check' })
        ]);
        checkBtn.addEventListener('click', check);
        var right = el('div', { cls: 'mg-fingerprint-side' }, [grid, el('div', { cls: 'mg-fingerprint-bar' }, [countEl, checkBtn])]);
        ctx.body.appendChild(el('div', { cls: 'mg-fingerprint' }, [printBox, right]));

        function selectedCount() { var c = 0, k; for (k in picked) { c += 1; } return c; }
        function paintCount() {
            var c = selectedCount();
            countEl.textContent = tf('%s of %s selected', c, need);
            checkBtn.classList.toggle('ready', c === need);
        }
        function toggle(k) {
            if (busy || lockedOk[k]) { return; }
            if (picked[k]) { delete picked[k]; tiles[k].classList.remove('sel'); }
            else {
                if (selectedCount() >= need) {
                    ctx.status(tf('Only %s fragments. Deselect one first', need), 'warn');
                    retrigger(countEl, 'shake');
                    return;
                }
                picked[k] = true;
                tiles[k].classList.add('sel');
            }
            paintCount();
        }
        function check() {
            if (busy) { return; }
            if (selectedCount() < need) {
                ctx.status(tf('Select %s fragments before checking', need), 'warn');
                retrigger(countEl, 'shake');
                return;
            }
            used += 1;
            var wrong = [], k;
            for (k in picked) {
                k = Number(k);
                if (cands[k].real) { lockedOk[k] = true; tiles[k].classList.remove('sel'); tiles[k].classList.add('ok'); }
                else { wrong.push(k); }
            }
            if (!wrong.length) {
                ctx.status('Every fragment belongs to the print', 'ok');
                ctx.finish(true, { tries: used });
                return;
            }
            attempts -= 1;
            ctx.lives(attempts, maxTries, 'Tries');
            busy = true;
            wrong.forEach(function (w) { tiles[w].classList.remove('sel'); tiles[w].classList.add('bad'); delete picked[w]; });
            ctx.bump();
            ctx.status(wrong.length === 1 ? 'One fragment was wrong' : tf('%s fragments were wrong', wrong.length), 'bad');
            if (attempts <= 0) { ctx.finish(false, { reason: 'lives', tries: used }); return; }
            ctx.after(520, function () {
                wrong.forEach(function (w) { tiles[w].classList.remove('bad'); });
                busy = false;
                paintCount();
                ctx.status('The green ones are right. Replace the rest', 'go');
            });
        }
        ctx.onKey(function (e) {
            var k = e.key;
            if (k === 'Enter' || k === 'NumpadEnter') { check(); return true; }
            var up = k.length === 1 ? k.toUpperCase() : k;
            var at = KEYS.indexOf(up);
            if (at >= 0 && at < total) { if (!e.repeat) { toggle(at); } return true; }
            return false;
        });
        paintCount();
        ctx.timer.start(time);
        return { debug: { tiles: tiles, answer: function () { var out = []; for (var q = 0; q < total; q++) { if (cands[q].real) { out.push(q); } } return out; } } };
    };

    /* ── 5.14 SEQUENCE: Simon on a ring of pads ────────────── */
    GAMES.sequence = function (ctx) {
        var pads = clamp(int(ctx.params.pads) || 4, 2, 6);
        var rounds = clamp(int(ctx.params.rounds) || 4, 1, 12);
        var speed = ctx.speed;
        var PADC = [
            ['#1F5EFF', 'rgba(31,94,255,.16)'], ['#34C77B', 'rgba(52,199,123,.16)'], ['#E5A93C', 'rgba(229,169,60,.16)'],
            ['#E5564B', 'rgba(229,86,75,.16)'], ['#A66DF0', 'rgba(166,109,240,.16)'], ['#F0803C', 'rgba(240,128,60,.16)']
        ];
        var litMs = Math.max(160, Math.round(460 / speed)), gapMs = Math.max(70, Math.round(170 / speed));
        var lives = 3, round = 0, seq = [], k = 0, phase = 'show', mistakes = 0, padEls = [], i;
        var SIZE = 300, PAD = 74, R = 104;

        ctx.win('Sequence matched');
        ctx.lives(lives, 3);
        ctx.hints([{ keys: ['CLICK', '1-' + pads], label: 'Repeat the pads in the same order' }]);
        ctx.status('Watch the pads', 'warn');

        var dots = el('span', { cls: 'mg-dots' });
        function paintDots() {
            while (dots.firstChild) { dots.removeChild(dots.firstChild); }
            for (var r = 0; r < rounds; r++) {
                dots.appendChild(el('i', { cls: 'mg-dot' + (r < round ? ' done' : (r === round ? ' on' : '')) }));
            }
        }
        var roundV = el('span', { cls: 'mg-sequence-v', text: '', raw: true });
        var roundS = el('span', { cls: 'mg-sequence-s', text: 'Watch' });
        var ring = el('div', { cls: 'mg-sequence locked' }, [
            el('div', { cls: 'mg-sequence-center' }, [el('span', { cls: 'mg-sequence-k', text: 'Round' }), roundV, roundS])
        ]);
        for (i = 0; i < pads; i++) {
            (function (n) {
                var p = polar(SIZE / 2, SIZE / 2, R, n * 360 / pads);
                var b = el('button', {
                    cls: 'mg-sequence-pad', attrs: { type: 'button' },
                    style: { left: (p[0] - PAD / 2).toFixed(1) + 'px', top: (p[1] - PAD / 2).toFixed(1) + 'px' }
                }, [el('span', { cls: 'mg-sequence-n', text: String(n + 1), raw: true })]);
                b.style.setProperty('--pad', PADC[n][0]);
                b.style.setProperty('--pad-dim', PADC[n][1]);
                b.addEventListener('click', function () { press(n); });
                padEls.push(b);
                ring.appendChild(b);
            }(i));
        }
        ctx.body.appendChild(ring);

        function paintRound() {
            roundV.textContent = Math.min(round + 1, rounds) + ' / ' + rounds;
            ctx.count(dots);
            paintDots();
        }
        function grow() { seq.push(Math.floor(ctx.rng() * pads)); }
        function show() {
            phase = 'show';
            k = 0;
            ring.classList.add('locked');
            roundS.className = 'mg-sequence-s';
            roundS.textContent = t('Watch');
            ctx.status('Watch the pads', 'warn');
            paintRound();
            seq.forEach(function (n, at) {
                ctx.after(at * (litMs + gapMs), function () { padEls[n].classList.add('lit'); });
                ctx.after(at * (litMs + gapMs) + litMs, function () { padEls[n].classList.remove('lit'); });
            });
            ctx.after(seq.length * (litMs + gapMs) + 60, function () {
                phase = 'input';
                ring.classList.remove('locked');
                roundS.className = 'mg-sequence-s go';
                roundS.textContent = t('Your turn');
                ctx.status(tf('Repeat the %s pads', seq.length), 'go');
            });
        }
        function press(n) {
            if (phase !== 'input') { return; }
            var b = padEls[n];
            retrigger(b, 'tap');
            if (n === seq[k]) {
                k += 1;
                if (k >= seq.length) {
                    round += 1;
                    phase = 'wait';
                    ring.classList.add('locked');
                    paintRound();
                    if (round >= rounds) {
                        ctx.status('Sequence matched', 'ok');
                        ctx.finish(true, { rounds: rounds, mistakes: mistakes });
                        return;
                    }
                    roundS.className = 'mg-sequence-s ok';
                    roundS.textContent = t('Correct');
                    ctx.status('Round complete', 'ok');
                    ctx.after(620, function () { grow(); show(); });
                }
            } else {
                mistakes += 1;
                lives -= 1;
                ctx.lives(lives, 3);
                flashClass(b, 'bad', 320);
                ctx.bump();
                if (lives <= 0) { ctx.finish(false, { reason: 'lives', rounds: round, mistakes: mistakes }); return; }
                phase = 'wait';
                ring.classList.add('locked');
                roundS.className = 'mg-sequence-s bad';
                roundS.textContent = t('Wrong pad');
                ctx.status('Wrong pad. Watch again', 'bad');
                ctx.after(820, show);
            }
        }
        ctx.onKey(function (e) {
            if (/^[1-6]$/.test(e.key) && Number(e.key) <= pads) { if (!e.repeat) { press(Number(e.key) - 1); } return true; }
            return false;
        });
        paintRound();
        grow(); grow();
        ctx.after(480, show);
        return { debug: { pads: padEls, sequence: function () { return seq.slice(); } } };
    };

    /* ── 5.15 MAZE: find the way out through the fog ───────── */
    GAMES.maze = function (ctx) {
        var size = clamp(int(ctx.params.size) || 11, 5, 21);
        if (size % 2 === 0) { size += 1; }
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time + 10;
        var rng = ctx.rng;
        var total = size * size, walls = [], visited = [], i;
        for (i = 0; i < total; i++) { walls.push(15); visited.push(false); }
        function idx(x, y) { return y * size + x; }

        /* recursive backtracking (iterative), then a light braid so dead ends are shorter */
        var stack = [[0, 0]], seen = [];
        seen[0] = true;
        while (stack.length) {
            var top = stack[stack.length - 1], x = top[0], y = top[1];
            var order = shuffle([0, 1, 2, 3], rng), moved = false;
            for (i = 0; i < 4; i++) {
                var d = order[i], nx = x + DIRS[d][0], ny = y + DIRS[d][1];
                if (nx < 0 || ny < 0 || nx >= size || ny >= size || seen[idx(nx, ny)]) { continue; }
                walls[idx(x, y)] &= ~(1 << d);
                walls[idx(nx, ny)] &= ~(1 << ((d + 2) % 4));
                seen[idx(nx, ny)] = true;
                stack.push([nx, ny]);
                moved = true;
                break;
            }
            if (!moved) { stack.pop(); }
        }
        for (i = 0; i < total; i++) {
            if (rng() >= 0.05) { continue; }
            var bx = i % size, by = Math.floor(i / size), bd = Math.floor(rng() * 4);
            var tx = bx + DIRS[bd][0], ty = by + DIRS[bd][1];
            if (tx < 0 || ty < 0 || tx >= size || ty >= size) { continue; }
            walls[i] &= ~(1 << bd);
            walls[idx(tx, ty)] &= ~(1 << ((bd + 2) % 4));
        }

        var CV = Math.max(16, Math.floor(440 / size)), W = CV * size + 2;
        var px = 0, py = 0, steps = 0, dirty = true, bumpT = 0;
        var hold = { dir: -1, since: 0, last: 0 };
        visited[0] = true;

        ctx.win('Way out found');
        ctx.hints([
            { keys: ['W', 'A', 'S', 'D'], label: 'Move' },
            { keys: ['ARROWS'], label: 'Move' },
            { keys: ['CLICK'], label: 'Step towards the cursor' }
        ]);
        ctx.status('Reach the green exit at the bottom right', 'go');
        ctx.count(tf('%s steps', 0));

        var canvas = el('canvas', { cls: 'mg-maze-canvas', attrs: { width: W, height: W } });
        canvas.style.width = W + 'px';
        canvas.style.height = W + 'px';
        var g2 = canvas.getContext('2d');
        var COL = {
            bg: cssVar('--surface-0', '#0A0A0B'), wall: cssVar('--text-1', '#F4F4F5'),
            brand: cssVar('--brand-500', '#1F5EFF'), green: cssVar('--green', '#34C77B'), red: cssVar('--red', '#E5564B')
        };
        var legend = el('div', { cls: 'mg-maze-legend' }, [
            el('span', {}, [el('i'), el('span', { text: 'You' })]),
            el('span', {}, [el('i', { cls: 'exit' }), el('span', { text: 'Exit' })]),
            el('span', {}, [el('i', { cls: 'seen' }), el('span', { text: 'Visited' })])
        ]);
        ctx.body.appendChild(el('div', { cls: 'mg-maze' }, [canvas, legend]));

        function draw() {
            g2.clearRect(0, 0, W, W);
            g2.fillStyle = COL.bg;
            g2.fillRect(0, 0, W, W);
            g2.lineWidth = 2;
            g2.lineCap = 'square';
            var ex = size - 1, ey = size - 1, near = Math.max(Math.abs(ex - px), Math.abs(ey - py)) <= 3;
            g2.fillStyle = rgba(COL.green, near ? 0.9 : 0.35);
            g2.fillRect(1 + ex * CV + CV * 0.25, 1 + ey * CV + CV * 0.25, CV * 0.5, CV * 0.5);
            for (var y = 0; y < size; y++) {
                for (var x = 0; x < size; x++) {
                    var k = idx(x, y), dist = Math.max(Math.abs(x - px), Math.abs(y - py)), a;
                    if (dist <= 3) { a = 1 - dist * 0.14; }
                    else if (visited[k]) { a = 0.22; }
                    else { continue; }
                    var x0 = 1 + x * CV, y0 = 1 + y * CV, m = walls[k];
                    if (dist <= 3) {
                        g2.fillStyle = rgba(COL.wall, 0.035 * (4 - dist));
                        g2.fillRect(x0, y0, CV, CV);
                    }
                    g2.strokeStyle = rgba(COL.wall, a * 0.85);
                    g2.beginPath();
                    if (m & 1) { g2.moveTo(x0, y0); g2.lineTo(x0 + CV, y0); }
                    if (m & 2) { g2.moveTo(x0 + CV, y0); g2.lineTo(x0 + CV, y0 + CV); }
                    if (m & 4) { g2.moveTo(x0, y0 + CV); g2.lineTo(x0 + CV, y0 + CV); }
                    if (m & 8) { g2.moveTo(x0, y0); g2.lineTo(x0, y0 + CV); }
                    g2.stroke();
                }
            }
            var cx0 = 1 + px * CV + CV / 2, cy0 = 1 + py * CV + CV / 2;
            g2.beginPath();
            g2.arc(cx0, cy0, CV * 0.42, 0, 6.2832);
            g2.fillStyle = rgba(bumpT > 0 ? COL.red : COL.brand, 0.22);
            g2.fill();
            g2.beginPath();
            g2.arc(cx0, cy0, Math.max(3, CV * 0.26), 0, 6.2832);
            g2.fillStyle = bumpT > 0 ? COL.red : COL.brand;
            g2.fill();
        }
        function move(d) {
            if (walls[idx(px, py)] & (1 << d)) { bumpT = 0.14; dirty = true; return; }
            px += DIRS[d][0];
            py += DIRS[d][1];
            steps += 1;
            visited[idx(px, py)] = true;
            dirty = true;
            ctx.count(tf('%s steps', steps));
            if (px === size - 1 && py === size - 1) {
                draw();
                ctx.status('You found the exit', 'ok');
                ctx.finish(true, { steps: steps, size: size });
            }
        }
        canvas.addEventListener('click', function (e) {
            var r = canvas.getBoundingClientRect();
            var mx = Math.floor((e.clientX - r.left - 1) / CV), my = Math.floor((e.clientY - r.top - 1) / CV);
            var dx = mx - px, dy = my - py;
            if (!dx && !dy) { return; }
            if (Math.abs(dx) >= Math.abs(dy)) { move(dx > 0 ? 1 : 3); } else { move(dy > 0 ? 2 : 0); }
        });
        ctx.onKey(function (e) {
            var d = arrowDir(e, true);
            if (d < 0) { return false; }
            if (!e.repeat) { move(d); hold.dir = d; hold.since = performance.now(); hold.last = hold.since; }
            return true;
        });
        ctx.onKeyUp(function (e) {
            var d = arrowDir(e, true);
            if (d >= 0 && d === hold.dir) { hold.dir = -1; }
        });
        ctx.raf(function (dt, now) {
            if (hold.dir >= 0 && now - hold.since > 240 && now - hold.last >= 90) { hold.last = now; move(hold.dir); }
            if (bumpT > 0) { bumpT -= dt; dirty = true; }
            if (dirty) { draw(); dirty = false; }
        });
        draw();
        ctx.timer.start(time);
        return { debug: { walls: walls, size: size, move: move } };
    };

    /* ── 5.16 ROTARY: align every ring's gap with the top marker ── */
    GAMES.rotary = function (ctx) {
        var rings = clamp(int(ctx.params.rings) || 4, 2, 8);
        var tol = Number(ctx.params.tolerance) > 0 ? Number(ctx.params.tolerance) : 5;
        var speed = ctx.speed, d = ctx.difficulty;
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time;
        var rng = ctx.rng;
        var CX = 160, CY = 160, RMIN = 54, RMAX = 146, GAP = 34;
        var stepR = rings > 1 ? (RMAX - RMIN) / (rings - 1) : 0;
        var sw = clamp(stepR - 5, 8, 18);
        var ang = [], locked = [], drift = [], groups = [], rows = [], sel = 0, lockedN = 0, i;
        var hold = { l: false, r: false, since: 0, shift: false };
        for (i = 0; i < rings; i++) {
            var a, guard = 0;
            do { a = rng() * 360; guard++; } while (angDist(a, 0) < tol * 4 + 12 && guard < 20);
            ang.push(a);
            locked.push(false);
            drift.push(d >= 4 ? (rng() < 0.5 ? -1 : 1) * (1.4 + rng() * 2.2) * speed * (d >= 5 ? 1.5 : 1) : 0);
        }

        ctx.win('Rings aligned');
        ctx.hints([
            { keys: ['A', 'D'], label: 'Turn 3 degrees' },
            { keys: ['SHIFT'], label: 'Turn 1 degree' },
            { keys: ['WHEEL'], label: 'Turn' },
            { keys: ['TAB', '1-' + rings], label: 'Pick a ring' }
        ]);
        ctx.status('Bring every gap under the top marker', 'go');
        ctx.count(tf('%s of %s locked', 0, rings));

        var svgKids = [
            svg('circle', { 'class': 'mg-rotary-face', cx: CX, cy: CY, r: RMAX + sw / 2 + 6 }),
            svg('line', { 'class': 'mg-rotary-guide', x1: CX, y1: CY, x2: CX, y2: CY - RMAX - sw / 2 - 2 })
        ];
        for (i = 0; i < rings; i++) {
            (function (n) {
                var r = RMIN + n * stepR;
                var g = svg('g', { 'class': 'mg-rotary-ring' }, [
                    svg('path', { d: arcPath(CX, CY, r, GAP / 2, 360 - GAP / 2), 'stroke-width': sw })
                ]);
                g.addEventListener('click', function () { if (!locked[n]) { select(n); } });
                groups.push(g);
                svgKids.push(g);
            }(i));
        }
        svgKids.push(svg('circle', { 'class': 'mg-rotary-hub', cx: CX, cy: CY, r: RMIN - sw / 2 - 4 }));
        svgKids.push(svg('path', { 'class': 'mg-rotary-marker', d: 'M' + CX + ' ' + (CY - RMAX - sw / 2 - 3) + 'l-6 -11h12z' }));
        var board = svg('svg', { 'class': 'mg-rotary-svg', viewBox: '0 0 320 320' }, svgKids);
        var readV = el('span', { cls: 'mg-rotary-v', text: '', raw: true });
        var readK = el('span', { cls: 'mg-rotary-k', text: 'Offset' });
        var wrap = el('div', { cls: 'mg-rotary-wrap' }, [board, el('div', { cls: 'mg-rotary-center' }, [readV, readK])]);
        var list = el('div', { cls: 'mg-rotary-list' });
        for (i = 0; i < rings; i++) {
            (function (n) {
                var st = el('span', { cls: 'mg-rotary-row-s', text: 'Open' });
                var row = el('div', { cls: 'mg-rotary-row' }, [kbd(String(n + 1)), el('span', { cls: 'mg-rotary-row-t', text: tf('Ring %s', n + 1) }), st]);
                row.stateEl = st;
                row.addEventListener('click', function () { if (!locked[n]) { select(n); } });
                rows.push(row);
                list.appendChild(row);
            }(i));
        }
        ctx.body.appendChild(el('div', { cls: 'mg-rotary' }, [wrap, list]));

        function select(n) {
            sel = n;
            for (var q = 0; q < rings; q++) {
                groups[q].classList.toggle('sel', q === sel);
                rows[q].classList.toggle('sel', q === sel);
                if (!locked[q]) { rows[q].stateEl.textContent = t(q === sel ? 'Selected' : 'Open'); }
            }
        }
        function nextUnlocked(dir) {
            for (var q = 1; q <= rings; q++) {
                var c = ((sel + q * dir) % rings + rings) % rings;
                if (!locked[c]) { select(c); return; }
            }
        }
        function checkLock() {
            if (locked[sel]) { return; }
            if (angDist(ang[sel], 0) > tol) { return; }
            locked[sel] = true;
            lockedN += 1;
            ang[sel] = 0;
            groups[sel].classList.add('locked');
            rows[sel].classList.add('locked');
            rows[sel].stateEl.textContent = t('Locked');
            ctx.count(tf('%s of %s locked', lockedN, rings));
            if (lockedN >= rings) {
                paint();
                ctx.status('Every ring is aligned', 'ok');
                ctx.finish(true, { rings: rings, tolerance: tol });
                return;
            }
            ctx.status('Ring locked. Next one', 'ok');
            nextUnlocked(1);
        }
        function rotate(delta) {
            if (locked[sel]) { return; }
            ang[sel] = ((ang[sel] + delta) % 360 + 360) % 360;
            checkLock();
        }
        function paint() {
            for (var q = 0; q < rings; q++) {
                groups[q].setAttribute('transform', 'rotate(' + ang[q].toFixed(2) + ' ' + CX + ' ' + CY + ')');
            }
            var off = ((ang[sel] % 360) + 540) % 360 - 180;
            var near = Math.abs(off) <= tol * 3;
            readV.textContent = (off > 0 ? '+' : '') + off.toFixed(0) + '°';
            groups[sel].classList.toggle('near', near && !locked[sel]);
            if (locked[sel]) { readK.className = 'mg-rotary-k ok'; readK.textContent = t('Locked'); }
            else if (near) { readK.className = 'mg-rotary-k near'; readK.textContent = t('Close'); }
            else { readK.className = 'mg-rotary-k'; readK.textContent = t('Offset'); }
        }
        function onWheel(e) {
            e.preventDefault();
            rotate((e.deltaY > 0 ? 1 : -1) * (e.shiftKey ? 1 : 3));
        }
        ctx.card.addEventListener('wheel', onWheel, { passive: false });

        ctx.onKey(function (e) {
            var k = e.key;
            if (k === 'Tab') { nextUnlocked(e.shiftKey ? -1 : 1); return true; }
            if (/^[1-8]$/.test(k) && Number(k) <= rings) { if (!locked[Number(k) - 1]) { select(Number(k) - 1); } return true; }
            var dir = 0;
            if (k === 'a' || k === 'A' || k === 'ArrowLeft') { dir = -1; }
            if (k === 'd' || k === 'D' || k === 'ArrowRight') { dir = 1; }
            if (!dir) { return false; }
            if (!e.repeat) {
                rotate(dir * (e.shiftKey ? 1 : 3));
                hold.l = dir < 0; hold.r = dir > 0; hold.since = performance.now(); hold.shift = e.shiftKey;
            }
            return true;
        });
        ctx.onKeyUp(function (e) {
            var k = e.key;
            if (k === 'a' || k === 'A' || k === 'ArrowLeft') { hold.l = false; }
            if (k === 'd' || k === 'D' || k === 'ArrowRight') { hold.r = false; }
            if (k === 'Shift') { hold.shift = false; }
        });
        ctx.raf(function (dt, now) {
            for (var q = 0; q < rings; q++) {
                if (!locked[q] && drift[q]) { ang[q] = ((ang[q] + drift[q] * dt) % 360 + 360) % 360; }
            }
            if ((hold.l || hold.r) && now - hold.since > 200) {
                rotate((hold.r ? 1 : -1) * (hold.shift ? 18 : 55) * dt);
            }
            paint();
        });
        select(0);
        paint();
        ctx.timer.start(time);
        return {
            destroy: function () { ctx.card.removeEventListener('wheel', onWheel); },
            debug: { angles: ang, rotate: rotate, selected: function () { return sel; } }
        };
    };

    /* ── 5.17 ANAGRAM: unscramble the code word ────────────── */
    var ANAGRAM_WORDS = [
        'VAULT', 'ALARM', 'CAMERA', 'HACKER', 'TUNNEL', 'ESCAPE', 'DUFFEL', 'BURNER', 'MASKED', 'CIPHER',
        'KEYCARD', 'DIAMOND', 'GETAWAY', 'CROWBAR', 'HOSTAGE', 'BULLION', 'DEPOSIT', 'LOOKOUT', 'GOLDBAR', 'PAYLOAD',
        'TRIPWIRE', 'THERMITE', 'ARMOURED', 'SECURITY', 'PASSCODE', 'LOCKPICK', 'SILENCER', 'DISGUISE', 'DRILLBIT', 'SKELETON',
        'DEADDROP', 'TIMELOCK', 'OVERRIDE', 'FIREWALL', 'BACKDOOR', 'CODEWORD', 'BLUEPRINT', 'DETONATOR', 'JEWELLERY', 'SAFEHOUSE',
        'BODYGUARD', 'PANICROOM', 'MOTORCADE', 'STRONGBOX', 'LASERGRID', 'PLASTIQUE', 'FLASHBANG', 'SMOKEBOMB', 'HELICOPTER', 'ACCOMPLICE',
        'INFILTRATE', 'MASTERMIND'
    ];
    GAMES.anagram = function (ctx) {
        var words = clamp(int(ctx.params.words) || 1, 1, 5);
        var length = clamp(int(ctx.params.length) || 7, 4, 12);
        var time = Number(ctx.params.time) > 0 ? Number(ctx.params.time) : ctx.tune.time;
        var rng = ctx.rng;
        var pool = ANAGRAM_WORDS.filter(function (w) { return w.length <= length && w.length >= length - 2; });
        if (pool.length < words) { pool = ANAGRAM_WORDS.filter(function (w) { return w.length <= length; }); }
        if (pool.length < words) { pool = ANAGRAM_WORDS.slice(); }
        shuffle(pool, rng);
        var list = pool.slice(0, words);
        var wi = 0, word = '', letters = [], used = [], entry = [], strikes = 0, busy = false, solved = 0;
        var slots = [], tiles = [];

        ctx.win('Code word accepted');
        if (length >= 11) { ctx.wide(); }
        ctx.lives(3, 3, 'Strikes');
        ctx.hints([
            { keys: ['A-Z'], label: 'Type' },
            { keys: ['CLICK'], label: 'Pick a letter' },
            { keys: ['BACKSPACE'], label: 'Undo' },
            { keys: ['ENTER'], label: 'Check' }
        ]);

        var dots = el('span', { cls: 'mg-dots' });
        function paintDots() {
            while (dots.firstChild) { dots.removeChild(dots.firstChild); }
            for (var r = 0; r < words; r++) {
                dots.appendChild(el('i', { cls: 'mg-dot' + (r < solved ? ' done' : (r === solved ? ' on' : '')) }));
            }
        }
        var slotsRow = el('div', { cls: 'mg-anagram-slots' });
        var tilesRow = el('div', { cls: 'mg-anagram-tiles' });
        var msg = el('div', { cls: 'mg-anagram-msg', text: 'Type the letters in the right order' });
        ctx.body.appendChild(el('div', { cls: 'mg-anagram' }, [slotsRow, tilesRow, msg]));

        function load() {
            word = list[wi];
            letters = word.split('');
            var guard = 0;
            do { shuffle(letters, rng); guard++; } while (letters.join('') === word && guard < 12);
            used = letters.map(function () { return false; });
            entry = [];
            slots = []; tiles = [];
            while (slotsRow.firstChild) { slotsRow.removeChild(slotsRow.firstChild); }
            while (tilesRow.firstChild) { tilesRow.removeChild(tilesRow.firstChild); }
            for (var q = 0; q < word.length; q++) {
                slots.push(el('span', { cls: 'mg-anagram-slot', text: '', raw: true }));
                slotsRow.appendChild(slots[q]);
            }
            letters.forEach(function (ch, n) {
                var b = el('button', { cls: 'mg-anagram-tile', attrs: { type: 'button' }, text: ch, raw: true });
                b.addEventListener('click', function () { pick(n); });
                tiles.push(b);
                tilesRow.appendChild(b);
            });
            ctx.status(tf('Unscramble the %s letter word', word.length), 'go');
            ctx.count(dots);
            paintDots();
            msg.className = 'mg-anagram-msg';
            msg.textContent = words > 1 ? tf('Word %s of %s', wi + 1, words) : t('Type the letters in the right order');
            paint();
        }
        function paint(kind) {
            for (var q = 0; q < word.length; q++) {
                slots[q].textContent = q < entry.length ? letters[entry[q]] : '';
                slots[q].className = 'mg-anagram-slot' + (kind ? ' ' + kind : (q === entry.length ? ' cur' : ''));
            }
            for (var n = 0; n < tiles.length; n++) { tiles[n].classList.toggle('used', used[n]); }
        }
        function pick(n) {
            if (busy || used[n] || entry.length >= word.length) { return; }
            used[n] = true;
            entry.push(n);
            paint();
        }
        function typeLetter(ch) {
            if (busy) { return; }
            for (var n = 0; n < letters.length; n++) {
                if (letters[n] === ch && !used[n]) { pick(n); return; }
            }
            retrigger(tilesRow, 'shake');
        }
        function back() {
            if (busy || !entry.length) { return; }
            used[entry.pop()] = false;
            paint();
        }
        function submit() {
            if (busy) { return; }
            if (entry.length < word.length) {
                msg.className = 'mg-anagram-msg warn';
                msg.textContent = t('Fill every slot first');
                retrigger(slotsRow, 'shake');
                return;
            }
            var typed = entry.map(function (n) { return letters[n]; }).join('');
            if (typed === word) {
                solved += 1;
                busy = true;
                paint('ok');
                paintDots();
                msg.className = 'mg-anagram-msg ok';
                msg.textContent = t('Correct');
                if (solved >= words) {
                    ctx.status('Code word accepted', 'ok');
                    ctx.finish(true, { words: words, strikes: strikes });
                    return;
                }
                ctx.status('Correct. Next word', 'ok');
                ctx.after(620, function () { wi += 1; busy = false; load(); });
                return;
            }
            strikes += 1;
            ctx.lives(3 - strikes, 3, 'Strikes');
            busy = true;
            paint('bad');
            retrigger(slotsRow, 'shake');
            msg.className = 'mg-anagram-msg bad';
            msg.textContent = t('That is not the word');
            ctx.status('Wrong word', 'bad');
            ctx.bump();
            if (strikes >= 3) { ctx.finish(false, { reason: 'lives', strikes: strikes, solved: solved }); return; }
            ctx.after(480, function () {
                entry = [];
                used = letters.map(function () { return false; });
                busy = false;
                paint();
                msg.className = 'mg-anagram-msg';
                msg.textContent = t('Try again');
                ctx.status(tf('Unscramble the %s letter word', word.length), 'go');
            });
        }
        ctx.onKey(function (e) {
            var k = e.key;
            if (k === 'Backspace') { back(); return true; }
            if (k === 'Enter' || k === 'NumpadEnter') { submit(); return true; }
            if (k.length === 1 && /[a-z]/i.test(k)) { if (!e.repeat) { typeLetter(k.toUpperCase()); } return true; }
            return false;
        });
        load();
        ctx.timer.start(time);
        return { debug: { word: function () { return word; }, tiles: function () { return tiles; } } };
    };

    /* ==========================================================
       6. WIRING + PUBLIC API
       ========================================================== */

    on('nui:minigame', open);
    on('nui:minigameCancel', cancel);

    window.Minigames = {
        run: open,
        cancel: cancel,
        isOpen: function () { return !!cur; },
        current: function () { return cur ? cur.id : null; },
        /* the object a game factory returned (test harnesses read `debug` off it) */
        game: function () { return cur ? cur.game : null; },
        ids: function () { return Object.keys(GAMES); }
    };

}(window, document));

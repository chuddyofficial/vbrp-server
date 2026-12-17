/* ============================================================
   APEX MAPBUILDER v3, core.js
   Global `A`: NUI bridge, event bus, DOM helpers, icon set,
   form controls, key registry, command registry, modals,
   theming and world-cursor forwarding.
   Every other module builds on this file and only on this file.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = {};
    window.A = A;
    /* Fallback only. The real number comes from fxmanifest via the Lua boot
       payload (A.state.config.version); this is what the About dialog shows
       if it is ever opened before boot arrives, so it must not go stale. */
    A.version = '3.2.1';

    /* ==========================================================
       1. NUI BRIDGE
       ========================================================== */

    var RES = (typeof window.GetParentResourceName === 'function')
        ? window.GetParentResourceName() : 'apex_mapbuilder';
    A.res = RES;

    /* Resolves with the parsed body, or null on any failure, never rejects,
       so a missing Lua callback can never break a UI interaction.
       ⚠ "never rejects" was only ever true of a callback that ANSWERS. A
       RegisterNUICallback that returns without calling cb(), or whose thread
       dies before it gets there, leaves this fetch PENDING FOREVER: it does
       not resolve and it does not reject, so the .then() below never runs and
       the caller is left sitting on whatever placeholder it set ("WORKING…",
       "Building JSON…") with nothing in the F8 console, because nothing threw.
       That is the whole silent-export failure: not an error, an answer that
       never comes. The race turns "no answer" into the same null every other
       failure already produces, so every caller that handles null — all of
       them — reports it instead of hanging.

       ⚠ The give-up timer MUST be cancelled when the answer arrives. The
       first version of this race never cleared it, so EVERY send logged
       "no answer from Lua callback" 20 s later even though the callback had
       answered within milliseconds — and mb:cursor sends ~60 times a second,
       so after 20 s of mouse movement the console was a wall of bogus
       timeouts. Customers pasted exactly that line into tickets about a
       server-side save failure it had nothing to do with. Only a fetch that
       is STILL unanswered when the timer fires is a real timeout. */
    var SEND_TIMEOUT = 20000;
    var noAnswerLast = {};   /* per-callback log throttle for real timeouts */

    A.send = function (name, data) {
        var body;
        try { body = JSON.stringify(data === undefined ? {} : data); }
        catch (e) { body = '{}'; }

        var timer = null;
        var settle = function (v) {
            if (timer !== null) { clearTimeout(timer); timer = null; }
            return v === undefined ? null : v;
        };

        var answered = fetch('https://' + RES + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: body
        }).then(function (r) {
            return r.ok ? r.text() : '';
        }).then(function (t) {
            if (!t) { return null; }
            try { return JSON.parse(t); } catch (e) { return t; }
        }).catch(function () { return null; }).then(settle);

        var gaveUp = new Promise(function (resolve) {
            timer = setTimeout(function () {
                timer = null;
                /* A genuine stall answers for many queued sends at once, so
                   one line every few seconds per callback name is plenty. */
                var now = Date.now();
                if (!noAnswerLast[name] || now - noAnswerLast[name] > 5000) {
                    noAnswerLast[name] = now;
                    console.error('[mb2] no answer from Lua callback "' + name
                        + '" after ' + (SEND_TIMEOUT / 1000) + 's');
                }
                resolve(null);
            }, SEND_TIMEOUT);
        });

        return Promise.race([answered, gaveUp]);
    };

    /* ==========================================================
       2. EVENT BUS + STATE CACHE
       ========================================================== */

    var bus = Object.create(null);

    A.on = function (ev, fn) {
        if (typeof fn !== 'function') { return fn; }
        (bus[ev] || (bus[ev] = [])).push(fn);
        return fn;
    };

    A.off = function (ev, fn) {
        var l = bus[ev];
        if (!l) { return; }
        var i = l.indexOf(fn);
        if (i >= 0) { l.splice(i, 1); }
    };

    A.once = function (ev, fn) {
        var w = function (d) { A.off(ev, w); fn(d); };
        return A.on(ev, w);
    };

    A.emit = function (ev, data) {
        var l = bus[ev], i;
        if (l) {
            l = l.slice();
            for (i = 0; i < l.length; i++) {
                try { l[i](data, ev); } catch (e) { console.error('[mb2] handler "' + ev + '"', e); }
            }
        }
        var star = bus['*'];
        if (star) {
            star = star.slice();
            for (i = 0; i < star.length; i++) {
                try { star[i](data, ev); } catch (e) { console.error('[mb2] handler "*"', e); }
            }
        }
    };

    A.state = {
        open: false,
        tool: 'select',
        options: {},
        counts: { objects: 0, lights: 0, hides: 0, undo: 0, redo: 0, poolWarn: 0 },
        map: { id: null, name: 'Untitled', dirty: false },
        selection: { list: [], count: 0, centroid: null, bounds: null },
        scene: { layers: [], groups: [], objects: [] },
        lights: { list: [], selected: null },
        hides: { list: [] },
        catalog: { names: [], total: 0 },
        maps: [],
        prefabs: [],
        history: { list: [], index: 0 },
        cursor: { x: 0, y: 0, z: 0, dist: 0, model: '', material: '', valid: false },
        screen: { x: 0.5, y: 0.5, px: 0, py: 0 },
        env: { hour: 12, minute: 0, weather: 'CLEAR', frozen: false },
        config: {},
        settings: {},
        binds: {}
    };

    A.setState = function (key, value) {
        A.state[key] = value;
        A.emit('state:' + key, value);
        return value;
    };

    /* ==========================================================
       3. DOM HELPERS
       ========================================================== */

    A.$ = function (sel, root) { return (root || document).querySelector(sel); };
    A.$$ = function (sel, root) {
        return Array.prototype.slice.call((root || document).querySelectorAll(sel));
    };

    var ESCMAP = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
    A.esc = function (s) {
        return String(s === null || s === undefined ? '' : s)
            .replace(/[&<>"']/g, function (c) { return ESCMAP[c]; });
    };

    function appendChildren(node, kids) {
        if (kids === null || kids === undefined || kids === false) { return; }
        if (Array.isArray(kids)) {
            for (var i = 0; i < kids.length; i++) { appendChildren(node, kids[i]); }
            return;
        }
        if (kids.nodeType) { node.appendChild(kids); return; }
        node.appendChild(document.createTextNode(String(kids)));
    }

    /* ==========================================================
       1b. LANGUAGE

       ENGLISH IS THE KEY. The dictionary maps the English string that is
       written in the code to its translation, so there are no invented key
       names to look up and no en.js to keep in step. A string a locale has
       not covered comes out in English, which is both the required default
       and the failure mode: a half finished translation is still a working
       editor.

       ⚠ THE LOOKUP LIVES IN A.el, not at the call sites. Every label, every
       tooltip, every hint in this interface is built through that one
       function, so hooking it translates the whole UI without touching the
       ~700 places that produce text. The cost is that A.el cannot tell a
       caption from data; anything that is genuinely user data and could
       collide with an English caption passes `raw: true`.

       Lua owns the dictionary and pushes it in the boot payload, so there is
       one set of locale files for the whole resource rather than one for the
       page and another for the client.
       ========================================================== */

    var dict = {};
    var langCode = 'en';
    var langList = ['en'];
    /* Did this builder pick a language, or are they inheriting the server's?
       The picker needs the difference to offer a way back to "automatic". */
    var langOwn = false;
    var langDefault = 'en';

    A.t = function (s) {
        if (typeof s !== 'string' || s === '') { return s; }
        var hit = dict[s];
        return (typeof hit === 'string' && hit !== '') ? hit : s;
    };
    /* Translate a caption that carries VALUES.
       A.t alone cannot do this: it looks the finished sentence up, and no
       dictionary can hold "12 OF 12 PROPS" for every possible pair of numbers,
       so every counter built with + stayed in English no matter how complete
       the locale was. The key here is the English TEMPLATE with %s
       placeholders, which a translator can move around freely:
           A.tf('%s OF %s PROPS', 12, 500)  ->  '12 DE 500 PROPS'
       (Lua's MBLocale.T solves the same problem the other way, by matching an
       already-formatted message back against its %d key.) */
    A.tf = function (template) {
        var vals = [].slice.call(arguments, 1);
        var i = 0;
        return A.t(String(template)).replace(/%s/g, function () {
            return i < vals.length ? String(vals[i++]) : '';
        });
    };

    A.lang = function () { return langCode; };
    A.langs = function () { return langList.slice(); };
    /* true = the builder chose this language, so Config.locale is not reaching
       them. false = they are following the server default. */
    A.langOwn = function () { return langOwn; };
    A.langDefault = function () { return langDefault; };

    /* Called by the boot payload and again whenever the picker changes it. */
    A.setDict = function (d) {
        if (!d) { return; }
        dict = (d.dict && typeof d.dict === 'object') ? d.dict : {};
        langCode = typeof d.code === 'string' ? d.code : 'en';
        langList = Array.isArray(d.list) && d.list.length ? d.list : ['en'];
        langOwn = d.own === true;
        langDefault = typeof d.serverDefault === 'string' ? d.serverDefault : 'en';
        document.documentElement.setAttribute('lang', langCode);
    };

    A.el = function (tag, o, children) {
        var n = document.createElement(tag || 'div'), k, v;
        o = o || {};
        if (o.cls) { n.className = o.cls; }
        if (o.id) { n.id = o.id; }
        if (o.text !== undefined && o.text !== null) {
            n.textContent = o.raw ? String(o.text) : A.t(String(o.text));
        }
        if (o.html !== undefined && o.html !== null) { n.innerHTML = o.html; }
        if (o.title) { n.title = o.raw ? o.title : A.t(o.title); }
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
            else {
                for (k in o.style) {
                    if (k.indexOf('-') >= 0 || k.charAt(0) === '-') { n.style.setProperty(k, o.style[k]); }
                    else { n.style[k] = o.style[k]; }
                }
            }
        }
        if (o.on) { for (k in o.on) { n.addEventListener(k, o.on[k]); } }
        appendChildren(n, children);
        return n;
    };

    A.frag = function (children) {
        var f = document.createDocumentFragment();
        appendChildren(f, children);
        return f;
    };

    A.clear = function (node) { while (node && node.firstChild) { node.removeChild(node.firstChild); } return node; };

    /* ==========================================================
       4. SMALL UTILITIES
       ========================================================== */

    function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }
    A.clamp = clamp;
    A.lerp = function (a, b, t) { return a + (b - a) * t; };

    var uidN = 0;
    A.uid = function (p) { uidN += 1; return (p || 'u') + uidN; };

    A.throttle = function (fn, ms) {
        var last = 0, timer = null, lastArgs = null;
        return function () {
            var now = Date.now(), self = this;
            lastArgs = arguments;
            if (now - last >= ms) { last = now; fn.apply(self, lastArgs); return; }
            if (timer) { return; }
            timer = setTimeout(function () {
                timer = null; last = Date.now(); fn.apply(self, lastArgs);
            }, ms - (now - last));
        };
    };

    A.debounce = function (fn, ms) {
        var t = null;
        return function () {
            var self = this, args = arguments;
            if (t) { clearTimeout(t); }
            t = setTimeout(function () { t = null; fn.apply(self, args); }, ms);
        };
    };

    /* Subsequence match used by the command palette and every search field.
       Returns -1 when the query does not fit, otherwise a score (higher = better). */
    A.fuzzy = function (q, s) {
        if (!q) { return 0; }
        q = String(q).toLowerCase();
        var t = String(s || '').toLowerCase();
        if (!t) { return -1; }
        var idx = t.indexOf(q);
        if (idx >= 0) { return 1000 - idx * 2 - (t.length - q.length) * 0.1; }
        var qi = 0, score = 0, streak = 0, i;
        for (i = 0; i < t.length && qi < q.length; i++) {
            if (t.charAt(i) === q.charAt(qi)) {
                streak += 1;
                score += 10 + streak * 4 - i * 0.15;
                if (i === 0 || t.charAt(i - 1) === ' ' || t.charAt(i - 1) === '_' || t.charAt(i - 1) === '/') { score += 12; }
                qi += 1;
            } else { streak = 0; }
        }
        return qi === q.length ? score : -1;
    };

    var LS_OK = (function () {
        try { window.localStorage.setItem('mb2_t', '1'); window.localStorage.removeItem('mb2_t'); return true; }
        catch (e) { return false; }
    }());

    function lsGet(key, fallback) {
        if (!LS_OK) { return fallback; }
        try {
            var raw = window.localStorage.getItem(key);
            return raw === null ? fallback : JSON.parse(raw);
        } catch (e) { return fallback; }
    }
    function lsSet(key, value) {
        if (!LS_OK) { return; }
        try { window.localStorage.setItem(key, JSON.stringify(value)); } catch (e) { /* quota */ }
    }
    A.store = { get: lsGet, set: lsSet };

    /* ==========================================================
       5. FORMATTING
       ========================================================== */

    function fixed(v, dp) {
        var n = Number(v);
        if (!isFinite(n)) { n = 0; }
        var s = n.toFixed(dp);
        if (s === '-' + (0).toFixed(dp)) { s = (0).toFixed(dp); }
        return s;
    }

    A.fmt = {
        num: function (v, dp) { return fixed(v, dp === undefined ? 2 : dp); },
        m: function (v) { return fixed(v, 2) + ' m'; },
        deg: function (v) { return fixed(v, 1) + '°'; },
        coord: function (v) { return fixed(v, 3); },
        int: function (v) {
            var n = Math.round(Number(v) || 0);
            return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
        },
        pct: function (v) { return Math.round((Number(v) || 0) * 100) + '%'; },
        pad2: function (v) { var n = Math.abs(Math.round(Number(v) || 0)); return (n < 10 ? '0' : '') + n; },
        time: function (h, m) { return A.fmt.pad2(h) + ':' + A.fmt.pad2(m); },
        area: function (v) { return fixed(v, 1) + ' m²'; },
        bytes: function (v) {
            var n = Number(v) || 0, u = ['B', 'KB', 'MB'], i = 0;
            while (n >= 1024 && i < u.length - 1) { n /= 1024; i += 1; }
            return fixed(n, i ? 1 : 0) + ' ' + u[i];
        },
        model: function (s) { return String(s || '').toLowerCase(); },
        name: function (s) {
            return String(s || '').replace(/^prop_|^v_|^ba_prop_|^xs_prop_/, '').replace(/_/g, ' ').trim();
        }
    };

    /* ==========================================================
       6. ICONS, original 24x24 geometric strokes, no library paths
       ========================================================== */

    var ICONS = {
        cursor: '<path d="M6 3.2l12.2 7.9-5.4 1.4L15.6 19l-2.4 1-2.9-6.5L6 17z"/>',
        pointer: '<path d="M10 12V6.2a1.5 1.5 0 013 0V11"/><path d="M13 11V9.6a1.5 1.5 0 013 0V11"/><path d="M16 11.6V11a1.5 1.5 0 013 0v4.2a4.8 4.8 0 01-4.8 4.8h-1.4a4 4 0 01-2.9-1.3l-3.7-4a1.5 1.5 0 012.2-2l1.6 1.6"/>',
        cube: '<path d="M12 3l8 4.4v9.2L12 21l-8-4.4V7.4z"/><path d="M4 7.4l8 4.4 8-4.4"/><path d="M12 11.8V21"/>',
        box: '<rect x="3.5" y="3.5" width="17" height="17" rx="1"/><path d="M3.5 9.2h17"/>',
        grid: '<rect x="3.5" y="3.5" width="17" height="17" rx="1"/><path d="M9.2 3.5v17M14.8 3.5v17M3.5 9.2h17M3.5 14.8h17"/>',
        dots: '<circle cx="6.2" cy="7" r="1.15" fill="currentColor" stroke="none"/><circle cx="12.4" cy="5.4" r="1.15" fill="currentColor" stroke="none"/><circle cx="18" cy="8.6" r="1.15" fill="currentColor" stroke="none"/><circle cx="8.4" cy="13.2" r="1.15" fill="currentColor" stroke="none"/><circle cx="15.2" cy="12.6" r="1.15" fill="currentColor" stroke="none"/><circle cx="6" cy="18.6" r="1.15" fill="currentColor" stroke="none"/><circle cx="12.8" cy="18.2" r="1.15" fill="currentColor" stroke="none"/><circle cx="18.6" cy="16.4" r="1.15" fill="currentColor" stroke="none"/>',
        bulb: '<path d="M12 3.2a5.9 5.9 0 00-3.5 10.6c.6.5.9 1 .9 1.6v1.1h5.2v-1.1c0-.6.3-1.1.9-1.6A5.9 5.9 0 0012 3.2z"/><path d="M9.4 19h5.2"/><path d="M10.6 21.2h2.8"/>',
        eraser: '<path d="M8.6 20.4H20.5"/><path d="M14.1 4.6l5.3 5.3-8.1 8.1H6.6L4 15.3z"/><path d="M9.3 9.4l5.3 5.3"/>',
        ruler: '<rect x="2.5" y="8.6" width="19" height="6.8" rx="1"/><path d="M6.6 8.6v3M10.3 8.6v4.2M14 8.6v3M17.7 8.6v4.2"/>',
        stack: '<rect x="4" y="3.6" width="16" height="4.2" rx="1"/><rect x="4" y="9.9" width="16" height="4.2" rx="1"/><rect x="4" y="16.2" width="16" height="4.2" rx="1"/>',
        layers: '<path d="M12 3l9 4.4-9 4.4-9-4.4z"/><path d="M3 12l9 4.4 9-4.4"/><path d="M3 16.6L12 21l9-4.4"/>',
        search: '<circle cx="10.5" cy="10.5" r="6.2"/><path d="M15.1 15.1l5.1 5.1"/>',
        x: '<path d="M6 6l12 12M18 6L6 18"/>',
        undo: '<path d="M4.2 9.2h11.3a5 5 0 010 10H9.4"/><path d="M8.2 5.2L4.2 9.2l4 4"/>',
        redo: '<path d="M19.8 9.2H8.5a5 5 0 000 10h6.1"/><path d="M15.8 5.2l4 4-4 4"/>',
        save: '<path d="M4 4h11.6L20 8.4V20H4z"/><path d="M8.2 4v5.2h7V4"/><path d="M7.6 13.4h8.8V20H7.6z"/>',
        folder: '<path d="M3 6.5A1.5 1.5 0 014.5 5h4.2l2 2.6h8.8A1.5 1.5 0 0121 9.1v9.4A1.5 1.5 0 0119.5 20h-15A1.5 1.5 0 013 18.5z"/>',
        upload: '<path d="M12 16.2V3.8"/><path d="M7.6 8.2L12 3.8l4.4 4.4"/><path d="M4 14.6v5.6h16v-5.6"/>',
        download: '<path d="M12 3.8v12.4"/><path d="M7.6 11.8L12 16.2l4.4-4.4"/><path d="M4 14.6v5.6h16v-5.6"/>',
        gear: '<circle cx="12" cy="12" r="3.1"/><path d="M12 2.6l1.7 2.3 2.8-.6.5 2.8 2.5 1.4-1.4 2.5 1.4 2.5-2.5 1.4-.5 2.8-2.8-.6L12 21.4l-1.7-2.3-2.8.6-.5-2.8-2.5-1.4 1.4-2.5-1.4-2.5 2.5-1.4.5-2.8 2.8.6z"/>',
        help: '<circle cx="12" cy="12" r="8.6"/><path d="M9.5 9.4a2.6 2.6 0 114 2.5c-.9.6-1.5 1.1-1.5 2.2"/><path d="M12 17.4v.01"/>',
        trash: '<path d="M4 7h16"/><path d="M9.4 7V4.4h5.2V7"/><path d="M6.4 7l1 13.2h9.2L17.6 7"/><path d="M10.4 10.8v6M13.6 10.8v6"/>',
        eye: '<path d="M2.6 12S6.2 6.2 12 6.2 21.4 12 21.4 12 17.8 17.8 12 17.8 2.6 12 2.6 12z"/><circle cx="12" cy="12" r="2.6"/>',
        'eye-off': '<path d="M4 4l16 16"/><path d="M9.6 6.7A9.4 9.4 0 0112 6.2c5.8 0 9.4 5.8 9.4 5.8a17 17 0 01-3.1 3.7"/><path d="M6.5 8.3A16.7 16.7 0 002.6 12s3.6 5.8 9.4 5.8a9.5 9.5 0 003.6-.7"/><path d="M10.2 10.3a2.6 2.6 0 003.6 3.6"/>',
        lock: '<rect x="4.6" y="10" width="14.8" height="10" rx="1.2"/><path d="M8 10V7.6a4 4 0 018 0V10"/>',
        unlock: '<rect x="4.6" y="10" width="14.8" height="10" rx="1.2"/><path d="M8 10V7.6a4 4 0 017.5-1.9"/>',
        plus: '<path d="M12 5v14M5 12h14"/>',
        minus: '<path d="M5 12h14"/>',
        'chevron-down': '<path d="M6.4 9.4L12 15l5.6-5.6"/>',
        'chevron-up': '<path d="M6.4 14.6L12 9l5.6 5.6"/>',
        'chevron-left': '<path d="M14.6 6.4L9 12l5.6 5.6"/>',
        'chevron-right': '<path d="M9.4 6.4L15 12l-5.6 5.6"/>',
        check: '<path d="M4.8 12.6l4.6 4.6L19.2 7.4"/>',
        star: '<path d="M12 3.4l2.6 5.6 6 .8-4.4 4.2 1.1 6L12 17.1l-5.3 2.9 1.1-6L3.4 9.8l6-.8z"/>',
        group: '<path d="M4 8.2V4h4.2M15.8 4H20v4.2M20 15.8V20h-4.2M8.2 20H4v-4.2"/><rect x="8.6" y="8.6" width="6.8" height="6.8"/>',
        focus: '<path d="M4 8.4V4h4.4M15.6 4H20v4.4M20 15.6V20h-4.4M8.4 20H4v-4.4"/><circle cx="12" cy="12" r="2.6"/>',
        camera: '<path d="M3.4 8.2h4.2L9.1 5.6h5.8l1.5 2.6h4.2V19.4H3.4z"/><circle cx="12" cy="13.6" r="3.5"/>',
        clock: '<circle cx="12" cy="12" r="8.6"/><path d="M12 6.8v5.4l3.4 2"/>',
        cloud: '<path d="M7.8 18.6h9.4a3.7 3.7 0 00.5-7.4 5.4 5.4 0 00-10.2-1.4 3.9 3.9 0 00.3 8.8z"/>',
        copy: '<rect x="8.6" y="8.6" width="11.8" height="11.8" rx="1.2"/><path d="M5.6 15.4H5A1.4 1.4 0 013.6 14V5A1.4 1.4 0 015 3.6h9A1.4 1.4 0 0115.4 5v.6"/>',
        paste: '<path d="M9 4.6H6.5A1.5 1.5 0 005 6.1v13.3a1.5 1.5 0 001.5 1.5h11a1.5 1.5 0 001.5-1.5V6.1a1.5 1.5 0 00-1.5-1.5H15"/><rect x="9" y="2.8" width="6" height="3.6" rx="1"/>',
        mirror: '<path d="M12 2.8v18.4"/><path d="M9.6 7L4.2 12l5.4 5z"/><path d="M14.4 7l5.4 5-5.4 5z"/>',
        align: '<path d="M3.8 3.6v16.8"/><rect x="7" y="5.4" width="12.4" height="4.6"/><rect x="7" y="14" width="8" height="4.6"/>',
        dice: '<rect x="3.8" y="3.8" width="16.4" height="16.4" rx="2"/><circle cx="8.4" cy="8.4" r="1.2" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/><circle cx="15.6" cy="15.6" r="1.2" fill="currentColor" stroke="none"/>',
        magnet: '<path d="M5 19.4V12a7 7 0 0114 0v7.4"/><path d="M5 19.4h4.6V12a2.4 2.4 0 014.8 0v7.4H19"/>',
        'arrow-up': '<path d="M12 20V4"/><path d="M6 10l6-6 6 6"/>',
        'arrow-down': '<path d="M12 4v16"/><path d="M6 14l6 6 6-6"/>',
        more: '<circle cx="5.6" cy="12" r="1.4" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.4" fill="currentColor" stroke="none"/><circle cx="18.4" cy="12" r="1.4" fill="currentColor" stroke="none"/>',
        drag: '<circle cx="9" cy="6" r="1.3" fill="currentColor" stroke="none"/><circle cx="15" cy="6" r="1.3" fill="currentColor" stroke="none"/><circle cx="9" cy="12" r="1.3" fill="currentColor" stroke="none"/><circle cx="15" cy="12" r="1.3" fill="currentColor" stroke="none"/><circle cx="9" cy="18" r="1.3" fill="currentColor" stroke="none"/><circle cx="15" cy="18" r="1.3" fill="currentColor" stroke="none"/>',
        pin: '<path d="M12 21.2v-6.4"/><path d="M8.2 3.8h7.6l-1.1 5.2 3 3v2.2H6.3v-2.2l3-3z"/>',
        filter: '<path d="M3.8 5h16.4l-6.4 7.4v6.2l-3.6 2v-8.2z"/>',
        refresh: '<path d="M20.2 12a8.2 8.2 0 11-2.6-6"/><path d="M20.2 4v4.6h-4.6"/>',
        warn: '<path d="M12 3.8l9 16.4H3z"/><path d="M12 10v4.6M12 17.6v.01"/>',
        info: '<circle cx="12" cy="12" r="8.6"/><path d="M12 11.2v5.4M12 7.9v.01"/>',
        play: '<path d="M7.4 4.6L19 12 7.4 19.4z"/>',
        pause: '<path d="M9 4.8v14.4M15 4.8v14.4"/>',
        palette: '<path d="M12 3.4a8.6 8.6 0 000 17.2c1.4 0 2.1-.9 2.1-1.9 0-1.4-1.2-1.7-1.2-2.9 0-.8.7-1.5 1.6-1.5h1.7a4.4 4.4 0 004.3-4.4c0-3.6-3.8-6.5-8.5-6.5z"/><circle cx="8" cy="10" r="1.1" fill="currentColor" stroke="none"/><circle cx="12.4" cy="7.4" r="1.1" fill="currentColor" stroke="none"/><circle cx="16.4" cy="9.8" r="1.1" fill="currentColor" stroke="none"/>',
        pipette: '<path d="M16.3 3.4a2.7 2.7 0 013.8 3.8l-1.6 1.6 1 1-1.5 1.5-5.6-5.6L13.9 4l1 1z"/><path d="M13.4 8.6L5.4 16.6 4 20.4l3.8-1.4 8-8"/>',
        command: '<rect x="9" y="9" width="6" height="6"/><path d="M9 9H7.6A2.6 2.6 0 119 6.4z"/><path d="M15 9h1.4A2.6 2.6 0 1015 6.4z"/><path d="M9 15H7.6A2.6 2.6 0 109 17.6z"/><path d="M15 15h1.4a2.6 2.6 0 11-1.4 2.6z"/>',
        keyboard: '<rect x="2.5" y="6" width="19" height="12" rx="1.5"/><path d="M6.2 9.6v.01M9.6 9.6v.01M13 9.6v.01M16.4 9.6v.01M6.2 13.2v.01M9.6 13.2h4.8M17.8 13.2v.01M8.4 16.4h7.2"/>',
        list: '<path d="M8.4 6h11.4M8.4 12h11.4M8.4 18h11.4"/><path d="M4.4 6v.01M4.4 12v.01M4.4 18v.01"/>',
        sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2.6v2.6M12 18.8v2.6M2.6 12h2.6M18.8 12h2.6M5.4 5.4l1.9 1.9M16.7 16.7l1.9 1.9M18.6 5.4l-1.9 1.9M7.3 16.7l-1.9 1.9"/>',
        moon: '<path d="M20.2 14.6A8.6 8.6 0 019.4 3.8a8.6 8.6 0 1010.8 10.8z"/>',
        wind: '<path d="M3.2 8.4h9.2a3 3 0 10-3-3"/><path d="M3.2 13h12.6a3 3 0 11-3 3"/><path d="M3.2 18h6"/>',
        path: '<path d="M4.4 17.6c4.6 0 3.6-11.2 7.6-11.2s3 11.2 7.6 11.2"/><circle cx="4.4" cy="17.6" r="1.8"/><circle cx="19.6" cy="17.6" r="1.8"/>',
        circle: '<circle cx="12" cy="12" r="8.6"/>',
        square: '<rect x="4" y="4" width="16" height="16" rx="1"/>',
        polygon: '<path d="M12 3.4l8.4 6.1-3.2 9.9H6.8L3.6 9.5z"/>',
        stairs: '<path d="M3.6 20h4.2v-4h4.2v-4h4.2V8h4.2"/>',
        wand: '<path d="M3.8 20.2L14 10"/><path d="M16.6 3.2l1.1 2.6 2.6 1.1-2.6 1.1-1.1 2.6-1.1-2.6-2.6-1.1 2.6-1.1z"/><path d="M6.2 4.6l.7 1.6 1.6.7-1.6.7-.7 1.6-.7-1.6-1.6-.7 1.6-.7z"/>',
        map: '<path d="M9 4.4L3.4 6.8v12.8L9 17.2l6 2.4 5.6-2.4V4.4L15 6.8z"/><path d="M9 4.4v12.8M15 6.8v12.8"/>',
        brush: '<path d="M9.6 14.4l-2 2a3 3 0 11-3-3l2-2"/><path d="M11 12l7.4-7.4a2.1 2.1 0 013 3L14 15z"/>',
        link: '<path d="M9.4 12.6l5.2-5.2"/><path d="M12.6 5.6l1.4-1.4a3.6 3.6 0 015.1 5.1l-2.6 2.6a3.6 3.6 0 01-5.1 0"/><path d="M11.4 18.4L10 19.8a3.6 3.6 0 01-5.1-5.1l2.6-2.6a3.6 3.6 0 015.1 0"/>',
        unlink: '<path d="M13.2 6.2l1.4-1.4a3.6 3.6 0 015.1 5.1L18.3 11.3"/><path d="M10.8 17.8L9.4 19.2a3.6 3.6 0 01-5.1-5.1l1.4-1.4"/><path d="M9.2 5.4V2.9M5.4 9.2H2.9M14.8 18.6v2.5M18.6 14.8h2.5"/>',
        duplicate: '<rect x="3.6" y="3.6" width="12" height="12" rx="1.2"/><path d="M8.4 20.4h11a1 1 0 001-1v-11"/>',
        history: '<path d="M3.6 12a8.4 8.4 0 102.6-6.1"/><path d="M3.6 3.8v4.6h4.6"/><path d="M12 7.6V12l3.2 1.9"/>',
        sliders: '<path d="M4 7.6h8.2M17.4 7.6h2.6M4 16.4h2.6M11.8 16.4h8.2"/><circle cx="15" cy="7.6" r="2.2"/><circle cx="9" cy="16.4" r="2.2"/>',
        crosshair: '<circle cx="12" cy="12" r="7.6"/><path d="M12 2.4v5M12 16.6v5M2.4 12h5M16.6 12h5"/>',
        globe: '<circle cx="12" cy="12" r="8.6"/><path d="M3.4 12h17.2"/><path d="M12 3.4a13.4 13.4 0 010 17.2 13.4 13.4 0 010-17.2z"/>',
        zap: '<path d="M13.4 2.8L5.6 13.6h6L10.6 21.2l7.8-10.8h-6z"/>'
    };

    A.icon = function (name, size) {
        var body = ICONS[name] || ICONS.box;
        var s = size || 16;
        return '<svg class="ic ic-' + A.esc(name) + '" viewBox="0 0 24 24" width="' + s + '" height="' + s +
            '" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" ' +
            'stroke-linejoin="round" aria-hidden="true" focusable="false">' + body + '</svg>';
    };

    A.hasIcon = function (name) { return Object.prototype.hasOwnProperty.call(ICONS, name); };
    A.iconNames = function () { return Object.keys(ICONS); };

    /* ==========================================================
       7. SHARED POINTER-DRAG HELPER (scrub fields, sliders, tracks)
       ========================================================== */

    function dragify(handle, o) {
        var active = false, id = null, sx = 0, sy = 0, moved = false;

        handle.addEventListener('pointerdown', function (e) {
            if (e.button !== 0) { return; }
            active = true; moved = false; id = e.pointerId; sx = e.clientX; sy = e.clientY;
            try { handle.setPointerCapture(id); } catch (err) { /* no capture */ }
            document.body.classList.add('dragging');
            if (o.start) { o.start(e); }
            e.preventDefault();
            e.stopPropagation();
        });

        handle.addEventListener('pointermove', function (e) {
            if (!active) { return; }
            var dx = e.clientX - sx, dy = e.clientY - sy;
            if (!moved && Math.abs(dx) < 2 && Math.abs(dy) < 2) { return; }
            moved = true;
            if (o.move) { o.move(dx, dy, e); }
        });

        function end(e) {
            if (!active) { return; }
            active = false;
            document.body.classList.remove('dragging');
            try { handle.releasePointerCapture(id); } catch (err) { /* already gone */ }
            if (o.end) { o.end(moved, e); }
        }
        handle.addEventListener('pointerup', end);
        handle.addEventListener('pointercancel', end);
    }
    A.dragify = dragify;

    /* Absolute position drag on a horizontal track (0..1). */
    function trackify(track, onValue) {
        function at(e) {
            var r = track.getBoundingClientRect();
            if (r.width <= 0) { return 0; }
            return clamp((e.clientX - r.left) / r.width, 0, 1);
        }
        track.addEventListener('pointerdown', function (e) {
            if (e.button !== 0) { return; }
            try { track.setPointerCapture(e.pointerId); } catch (err) { /* noop */ }
            track.classList.add('active');
            onValue(at(e), false);
            e.preventDefault();
        });
        track.addEventListener('pointermove', function (e) {
            if (!track.classList.contains('active')) { return; }
            onValue(at(e), false);
        });
        function end(e) {
            if (!track.classList.contains('active')) { return; }
            track.classList.remove('active');
            try { track.releasePointerCapture(e.pointerId); } catch (err) { /* noop */ }
            onValue(at(e), true);
        }
        track.addEventListener('pointerup', end);
        track.addEventListener('pointercancel', end);
    }
    A.trackify = trackify;

    /* ==========================================================
       8. FORM CONTROLS
       ========================================================== */

    function defStep(dp) { return dp <= 0 ? 1 : (dp === 1 ? 0.1 : 0.01); }

    A.num = function (o) {
        o = o || {};
        var dp = o.dp === undefined ? 2 : o.dp;
        var step = o.step === undefined ? defStep(dp) : o.step;
        var min = o.min === undefined ? -Infinity : o.min;
        var max = o.max === undefined ? Infinity : o.max;
        var perPx = o.scrub === undefined ? step * 5 : o.scrub;
        var value = clamp(Number(o.value) || 0, min, max);

        var lab = A.el('span', {
            cls: 'num-lab' + (o.label ? '' : ' num-grip'),
            text: o.label || '',
            title: 'Drag to scrub · SHIFT faster · ALT finer'
        });
        var input = A.el('input', {
            cls: 'num-in u-mono',
            attrs: { type: 'text', inputmode: 'decimal', spellcheck: 'false', autocomplete: 'off' }
        });
        var unit = o.unit ? A.el('span', { cls: 'num-unit u-mono', text: o.unit }) : null;
        var node = A.el('div', { cls: 'num' + (o.cls ? ' ' + o.cls : '') }, [lab, input, unit]);
        if (o.title) { node.title = o.title; }

        function round(v) {
            if (!isFinite(v)) { return 0; }
            var r = step > 0 ? Math.round(v / step) * step : v;
            return clamp(Number(r.toFixed(6)), min, max);
        }
        /* ⚠ NEVER overwrite a field somebody is typing in.
           Half the tools push their state back to the panel on a ~140 ms timer
           (the erase radius, the place spacing, the light range…), and every one
           of those pushes lands here through setValue. Without this guard the
           panel rewrote your half-typed number five times a second, so a value
           simply could not be changed with the keyboard, you got one or two
           digits in and they vanished.
           `force` is how the control's OWN edits (arrows, scrub, Enter, Escape)
           still repaint while focused: the rule is about foreign writes. */
        function paint(force) {
            if (!force && document.activeElement === input) { return; }
            input.value = fixed(value, dp);
        }
        function commit(v, live) {
            var nv = round(v);
            if (nv === value && !live) { paint(true); return; }
            value = nv;
            paint(true);
            if (o.onChange) { o.onChange(value, !!live); }
        }
        paint(true);

        input.addEventListener('focus', function () { input.select(); });
        input.addEventListener('keydown', function (e) {
            var mul = e.shiftKey ? 10 : (e.altKey ? 0.1 : 1);
            if (e.key === 'ArrowUp') { commit(value + step * mul); e.preventDefault(); }
            else if (e.key === 'ArrowDown') { commit(value - step * mul); e.preventDefault(); }
            else if (e.key === 'Enter') { commit(parseNum(input.value, value)); input.blur(); e.preventDefault(); }
            else if (e.key === 'Escape') { paint(true); input.blur(); e.preventDefault(); }
            e.stopPropagation();
        });
        input.addEventListener('blur', function () { commit(parseNum(input.value, value)); });
        input.addEventListener('wheel', function (e) {
            if (document.activeElement !== input) { return; }
            commit(value + (e.deltaY < 0 ? 1 : -1) * step * (e.shiftKey ? 10 : 1));
            e.preventDefault();
            e.stopPropagation();
        }, { passive: false });

        var base = value;
        dragify(lab, {
            start: function () { base = value; node.classList.add('scrubbing'); },
            move: function (dx, dy, e) {
                var mul = e.shiftKey ? 10 : (e.altKey ? 0.1 : 1);
                commit(base + dx * perPx * mul, true);
            },
            end: function (moved) {
                node.classList.remove('scrubbing');
                if (moved && o.onCommit) { o.onCommit(value); }
            }
        });

        node.setValue = function (v, silent) {
            value = clamp(round(Number(v) || 0), min, max);
            paint();
            if (!silent && o.onChange) { o.onChange(value, false); }
            return node;
        };
        node.getValue = function () { return value; };
        node.setRange = function (a, b) { min = a; max = b; return node; };
        node.setDisabled = function (d) { input.disabled = !!d; node.classList.toggle('disabled', !!d); return node; };
        node.input = input;
        return node;
    };

    function parseNum(raw, fallback) {
        var s = String(raw).replace(',', '.').replace(/[^0-9.\-+]/g, '');
        var v = parseFloat(s);
        return isFinite(v) ? v : fallback;
    }
    A.parseNum = parseNum;

    A.slider = function (o) {
        o = o || {};
        var min = o.min === undefined ? 0 : o.min;
        var max = o.max === undefined ? 1 : o.max;
        var step = o.step === undefined ? (max - min) / 100 : o.step;
        var dp = o.dp === undefined ? (step >= 1 ? 0 : (step >= 0.1 ? 1 : 2)) : o.dp;
        var value = clamp(Number(o.value) || 0, min, max);

        var val = A.el('span', { cls: 'slider-val u-mono' });
        var head = o.label || o.unit !== undefined || o.showValue !== false
            ? A.el('div', { cls: 'slider-head' }, [
                A.el('span', { cls: 'slider-lab', text: o.label || '' }), val])
            : null;
        var fill = A.el('div', { cls: 'slider-fill' });
        var thumb = A.el('div', { cls: 'slider-thumb' });
        var track = A.el('div', { cls: 'slider-track', attrs: { tabindex: '0', role: 'slider' } }, [fill, thumb]);
        var node = A.el('div', { cls: 'slider' + (o.cls ? ' ' + o.cls : '') }, [head, track]);

        function round(v) {
            var r = step > 0 ? Math.round((v - min) / step) * step + min : v;
            return clamp(Number(r.toFixed(6)), min, max);
        }
        function paint() {
            var t = max === min ? 0 : (value - min) / (max - min);
            fill.style.width = (t * 100) + '%';
            thumb.style.left = (t * 100) + '%';
            val.textContent = fixed(value, dp) + (o.unit ? ' ' + o.unit : '');
            track.setAttribute('aria-valuenow', String(value));
        }
        function commit(v, done) {
            var nv = round(v);
            if (nv !== value) {
                value = nv;
                paint();
                if (o.onInput) { o.onInput(value, done); }
            } else if (done && o.onInput) { o.onInput(value, true); }
        }
        track.setAttribute('aria-valuemin', String(min));
        track.setAttribute('aria-valuemax', String(max));
        paint();

        trackify(track, function (t, done) { commit(min + t * (max - min), done); });

        track.addEventListener('keydown', function (e) {
            var mul = e.shiftKey ? 10 : 1;
            if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') { commit(value - step * mul, true); e.preventDefault(); }
            else if (e.key === 'ArrowRight' || e.key === 'ArrowUp') { commit(value + step * mul, true); e.preventDefault(); }
            else if (e.key === 'Home') { commit(min, true); e.preventDefault(); }
            else if (e.key === 'End') { commit(max, true); e.preventDefault(); }
            e.stopPropagation();
        });
        track.addEventListener('wheel', function (e) {
            commit(value + (e.deltaY < 0 ? 1 : -1) * step * (e.shiftKey ? 10 : 1), true);
            e.preventDefault();
            e.stopPropagation();
        }, { passive: false });

        node.setValue = function (v, silent) {
            value = clamp(round(Number(v) || 0), min, max);
            paint();
            if (!silent && o.onInput) { o.onInput(value, true); }
            return node;
        };
        node.getValue = function () { return value; };
        return node;
    };

    A.seg = function (o) {
        o = o || {};
        var opts = o.options || [];
        var value = o.value;
        var node = A.el('div', { cls: 'seg' + (o.cls ? ' ' + o.cls : ''), attrs: { role: 'tablist' } });

        opts.forEach(function (op) {
            var b = A.el('button', {
                cls: 'seg-b u-mono',
                attrs: { type: 'button', role: 'tab', 'data-v': String(op.v) },
                title: op.title || '',
                /* Built as html, so the label misses the translation A.el does
                   for `text`. `raw` is the opt-out for the one control whose
                   labels must NOT be translated: the language picker, where
                   every name is written in its own language on purpose. */
                html: (op.icon ? A.icon(op.icon, 13) : '') + '<span>'
                    + A.esc(op.raw ? (op.label === undefined ? op.v : op.label)
                                   : A.t(String(op.label === undefined ? op.v : op.label)))
                    + '</span>'
            });
            b.addEventListener('click', function () {
                if (value === op.v) { return; }
                node.setValue(op.v, true);
                if (o.onChange) { o.onChange(op.v); }
            });
            node.appendChild(b);
        });

        node.setValue = function (v, silent) {
            value = v;
            A.$$('.seg-b', node).forEach(function (b) {
                b.classList.toggle('active', b.getAttribute('data-v') === String(v));
            });
            if (!silent && o.onChange) { o.onChange(v); }
            return node;
        };
        node.getValue = function () { return value; };
        node.setValue(value, true);
        return node;
    };

    A.toggle = function (o) {
        o = o || {};
        var value = !!o.value;
        var boxIcon = A.el('span', { cls: 'tgl-box', html: A.icon('check', 12) });
        var node = A.el('button', {
            cls: 'tgl' + (o.cls ? ' ' + o.cls : ''),
            attrs: { type: 'button', role: 'switch' },
            title: o.title || ''
        }, [boxIcon, o.label ? A.el('span', { cls: 'tgl-lab', text: o.label }) : null]);

        function paint() {
            node.classList.toggle('on', value);
            node.setAttribute('aria-checked', value ? 'true' : 'false');
        }
        node.addEventListener('click', function () {
            value = !value; paint();
            if (o.onChange) { o.onChange(value); }
        });
        node.setValue = function (v, silent) {
            value = !!v; paint();
            if (!silent && o.onChange) { o.onChange(value); }
            return node;
        };
        node.getValue = function () { return value; };
        paint();
        return node;
    };

    /* ── colour maths ─────────────────────────────────────── */

    function rgbToHex(rgb) {
        return '#' + [0, 1, 2].map(function (i) {
            var v = clamp(Math.round(rgb[i] || 0), 0, 255).toString(16);
            return v.length < 2 ? '0' + v : v;
        }).join('').toUpperCase();
    }
    function hexToRgb(hex) {
        var h = String(hex || '').trim().replace('#', '');
        if (h.length === 3) { h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2]; }
        if (!/^[0-9a-fA-F]{6}$/.test(h)) { return null; }
        return [parseInt(h.substr(0, 2), 16), parseInt(h.substr(2, 2), 16), parseInt(h.substr(4, 2), 16)];
    }
    function rgbToHsv(rgb) {
        var r = rgb[0] / 255, g = rgb[1] / 255, b = rgb[2] / 255;
        var mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn, h = 0;
        if (d > 0) {
            if (mx === r) { h = ((g - b) / d) % 6; }
            else if (mx === g) { h = (b - r) / d + 2; }
            else { h = (r - g) / d + 4; }
            h *= 60;
            if (h < 0) { h += 360; }
        }
        return [h, mx === 0 ? 0 : d / mx, mx];
    }
    function hsvToRgb(hsv) {
        var h = ((hsv[0] % 360) + 360) % 360, s = clamp(hsv[1], 0, 1), v = clamp(hsv[2], 0, 1);
        var c = v * s, x = c * (1 - Math.abs((h / 60) % 2 - 1)), m = v - c, p;
        if (h < 60) { p = [c, x, 0]; }
        else if (h < 120) { p = [x, c, 0]; }
        else if (h < 180) { p = [0, c, x]; }
        else if (h < 240) { p = [0, x, c]; }
        else if (h < 300) { p = [x, 0, c]; }
        else { p = [c, 0, x]; }
        return [Math.round((p[0] + m) * 255), Math.round((p[1] + m) * 255), Math.round((p[2] + m) * 255)];
    }
    function kelvinToRgb(k) {
        var t = clamp(k, 1000, 20000) / 100, r, g, b;
        if (t <= 66) { r = 255; g = 99.47 * Math.log(t) - 161.12; }
        else { r = 329.7 * Math.pow(t - 60, -0.1332); g = 288.12 * Math.pow(t - 60, -0.0755); }
        if (t >= 66) { b = 255; }
        else if (t <= 19) { b = 0; }
        else { b = 138.52 * Math.log(t - 10) - 305.04; }
        return [clamp(Math.round(r), 0, 255), clamp(Math.round(g), 0, 255), clamp(Math.round(b), 0, 255)];
    }
    function luminance(rgb) {
        return (0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]) / 255;
    }
    A.color2 = {
        rgbToHex: rgbToHex, hexToRgb: hexToRgb, rgbToHsv: rgbToHsv,
        hsvToRgb: hsvToRgb, kelvinToRgb: kelvinToRgb, luminance: luminance
    };

    var COLOR_PRESETS = [
        ['Apex', [31, 94, 255]], ['White', [255, 255, 255]], ['Warm', [255, 197, 143]],
        ['Amber', [255, 176, 32]], ['Red', [255, 77, 61]], ['Magenta', [255, 60, 170]],
        ['Violet', [150, 90, 255]], ['Blue', [60, 120, 255]], ['Cyan', [87, 198, 255]],
        ['Green', [80, 230, 120]]
    ];

    /* `Config.lights.kelvins` (shipped in the boot payload) is the product's
       temperature scale. The K track spans the configured stops and marks each
       one instead of running a hard-coded ramp nothing owns. */
    function kelvinStops() {
        var cfg = (A.state && A.state.config) || {};
        var src = cfg.kelvins;
        if (!src || !src.length) { return null; }
        var out = [], i, n;
        for (i = 0; i < src.length; i++) {
            n = Number(src[i]);
            if (isFinite(n) && n > 0) { out.push(n); }
        }
        if (out.length < 2) { return null; }
        out.sort(function (a, b) { return a - b; });
        return out;
    }

    A.color = function (o) {
        o = o || {};
        var rgb = (o.value && o.value.length === 3) ? o.value.slice() : [31, 94, 255];
        var hsv = rgbToHsv(rgb);
        var stops = kelvinStops();
        var kMin = stops ? stops[0] : 1500;
        var kMax = stops ? stops[stops.length - 1] : 12000;
        var kelvin = clamp(o.kelvin || 5200, kMin, kMax);

        var sw = A.el('span', { cls: 'color-sw' });
        var hex = A.el('input', {
            cls: 'color-hex u-mono',
            attrs: { type: 'text', spellcheck: 'false', maxlength: '7', autocomplete: 'off' }
        });
        var top = A.el('div', { cls: 'color-top' }, [sw, hex]);

        function mkTrack(kind, label) {
            var fill = A.el('div', { cls: 'ct-fill' });
            var thumb = A.el('div', { cls: 'ct-thumb' });
            var track = A.el('div', { cls: 'ct ct-' + kind, attrs: { 'data-k': kind } }, [fill, thumb]);
            var val = A.el('span', { cls: 'ct-val u-mono' });
            var row = A.el('div', { cls: 'color-row' }, [
                A.el('span', { cls: 'ct-lab u-mono', text: label }), track, val]);
            return { row: row, track: track, fill: fill, thumb: thumb, val: val };
        }

        var tH = mkTrack('h', 'H'), tS = mkTrack('s', 'S'), tV = mkTrack('v', 'V');
        var tK = mkTrack('k', 'K');
        if (stops) {
            /* inline-styled on purpose: no class hook without a CSS rule */
            stops.forEach(function (k) {
                tK.track.insertBefore(A.el('span', {
                    attrs: { 'aria-hidden': 'true' },
                    style: {
                        position: 'absolute', top: '50%', width: '1px', height: '7px',
                        marginTop: '-3.5px', pointerEvents: 'none',
                        background: 'var(--line-3)',
                        left: ((k - kMin) / (kMax - kMin) * 100) + '%'
                    }
                }), tK.thumb);
            });
        }
        var presets = A.el('div', { cls: 'color-presets' });
        var node = A.el('div', { cls: 'color' + (o.cls ? ' ' + o.cls : '') }, [
            top,
            A.el('div', { cls: 'color-tracks' }, [tH.row, tS.row, tV.row]),
            A.el('div', { cls: 'color-tracks color-kelvin' }, [tK.row]),
            presets
        ]);

        function paint(skipHex) {
            var css = rgbToHex(rgb);
            sw.style.background = css;
            if (!skipHex) { hex.value = css; }
            tH.fill.style.width = (hsv[0] / 360 * 100) + '%';
            tH.thumb.style.left = (hsv[0] / 360 * 100) + '%';
            tH.val.textContent = Math.round(hsv[0]);
            tS.fill.style.width = (hsv[1] * 100) + '%';
            tS.thumb.style.left = (hsv[1] * 100) + '%';
            tS.val.textContent = Math.round(hsv[1] * 100);
            tV.fill.style.width = (hsv[2] * 100) + '%';
            tV.thumb.style.left = (hsv[2] * 100) + '%';
            tV.val.textContent = Math.round(hsv[2] * 100);
            var kt = (kelvin - kMin) / (kMax - kMin);
            tK.fill.style.width = (kt * 100) + '%';
            tK.thumb.style.left = (kt * 100) + '%';
            tK.val.textContent = Math.round(kelvin);
            A.$$('.color-pre', presets).forEach(function (b) {
                b.classList.toggle('active', b.getAttribute('data-hex') === css);
            });
        }
        function fire(done) { if (o.onChange) { o.onChange(rgb.slice(), !!done); } }
        function fromHsv(done) { rgb = hsvToRgb(hsv); paint(); fire(done); }

        trackify(tH.track, function (t, done) { hsv[0] = t * 360; fromHsv(done); });
        trackify(tS.track, function (t, done) { hsv[1] = t; fromHsv(done); });
        trackify(tV.track, function (t, done) { hsv[2] = t; fromHsv(done); });
        trackify(tK.track, function (t, done) {
            kelvin = Math.round(kMin + t * (kMax - kMin));
            rgb = kelvinToRgb(kelvin);
            hsv = rgbToHsv(rgb);
            paint(); fire(done);
        });

        hex.addEventListener('keydown', function (e) {
            if (e.key === 'Enter') { hex.blur(); }
            e.stopPropagation();
        });
        hex.addEventListener('blur', function () {
            var parsed = hexToRgb(hex.value);
            if (!parsed) { paint(); return; }
            rgb = parsed; hsv = rgbToHsv(rgb); paint(); fire(true);
        });

        COLOR_PRESETS.forEach(function (p) {
            var css = rgbToHex(p[1]);
            var b = A.el('button', {
                cls: 'color-pre',
                attrs: { type: 'button', 'data-hex': css },
                title: p[0] + ' · ' + css,
                style: { background: css }
            });
            b.addEventListener('click', function () {
                rgb = p[1].slice(); hsv = rgbToHsv(rgb); paint(); fire(true);
            });
            presets.appendChild(b);
        });

        paint();
        node.setValue = function (v, silent) {
            if (!v || v.length !== 3) { return node; }
            rgb = [clamp(v[0], 0, 255), clamp(v[1], 0, 255), clamp(v[2], 0, 255)];
            hsv = rgbToHsv(rgb);
            paint();
            if (!silent) { fire(true); }
            return node;
        };
        node.getValue = function () { return rgb.slice(); };
        return node;
    };

    /* ── section / row / buttons ──────────────────────────── */

    function slug(s) {
        return String(s || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    }

    A.section = function (title, index, bodyEl, o) {
        o = o || {};
        var key = 'mb2_sec_' + slug(o.key || title);
        var collapsible = o.collapsible !== false;
        var open = collapsible ? lsGet(key, o.open !== false) : true;

        /* The Volt-era "[ 01 ]" index badge is retired (pedido do Gonçalo,
           25 jul 2026. Elevate-theme leftovers). `index` is still accepted
           so no caller breaks, it just paints nothing. */
        var chev = A.el('span', { cls: 'sec-c', html: A.icon('chevron-down', 13) });
        var head = A.el('div', { cls: 'sec-h' }, [
            A.el('span', { cls: 'sec-t u-mono', text: String(title).toUpperCase() }),
            o.tools ? A.el('div', { cls: 'sec-tools' }, o.tools) : null,
            collapsible ? chev : null
        ]);
        var body = A.el('div', { cls: 'sec-b' }, bodyEl || null);
        /* `adv: true` files the whole section under ADVANCED, one argument,
           no wrapper, no second code path for SIMPLE. A section actually
           TITLED "advanced" is one by definition and needs no argument. */
        var secAdv = (o.adv === undefined)
            ? /^advanced$/i.test(String(title || '').trim())
            : !!o.adv;
        var node = A.el('section', {
            cls: 'sec' + (secAdv ? ' mbx-adv adv-only' : '') + (o.cls ? ' ' + o.cls : ''),
            data: { key: slug(o.key || title) }
        }, [head, body]);
        /* only a section that asked for a number takes part in A.renumber */
        if (index !== null && index !== undefined) { node.dataset.idx = '1'; }

        function paint() { node.classList.toggle('closed', !open); }
        if (collapsible) {
            head.addEventListener('click', function (e) {
                if (e.target.closest && e.target.closest('.sec-tools')) { return; }
                open = !open; paint(); lsSet(key, open);
                A.emit('section:toggle', { key: key, open: open });
            });
        }
        paint();
        node.body = body;
        node.head = head;
        node.setOpen = function (v) { open = !!v; paint(); lsSet(key, open); return node; };
        node.isOpen = function () { return open; };
        return node;
    };

    /* ONE ROW GRAMMAR. Every control in the product is this row and no row
       invents its own layout: a fixed-width label column on the left, the
       control filling the rest, one consistent height. Labels that line up
       are the whole reason a long column stops reading as text on text.

       The third argument is a one-line hint. It is prose, not a data readout,
       so it drops the mono/uppercase treatment and wraps instead of clipping, and it NO LONGER PAINTS BY DEFAULT. A helper line under every row is what
       doubled the height of the panel, so the hint now lives in two places:

         · the row's `title`, one hover away at all times, and
         · a `.row-help` element that only paints when the group it sits in
           has its "?" turned on (see A.group / A.helpVisible).

       A row outside a group keeps printing its hint exactly as before, so
       popovers and dialogs are untouched.

       The fourth argument files the row under ADVANCED, so a panel can hide
       one row without wrapping it in anything: A.row('Seed', ctl, '', true).
       The third argument also accepts { hint: …, adv: true } for callers that
       would rather name what they are passing. */
    A.row = function (label, controlEl, hint, adv) {
        var text = hint, isAdv = adv, tip = '';
        if (hint && typeof hint === 'object' && !hint.nodeType) {
            text = hint.hint === undefined ? hint.help : hint.hint;
            isAdv = hint.adv;
            tip = hint.title || '';
        }
        text = (text === null || text === undefined) ? '' : String(text);
        /* EVERY row carries a tooltip, falling back to its own label.
           A browser shows the nearest ancestor's title for any child that has
           none of its own, so this one attribute is what gives a tooltip to the
           checkboxes, colour swatches, sliders and segmented controls that
           carry no words, none of which could sensibly repeat the label a few
           pixels to their left. Rows with real help text still show that. */
        var rowEl = A.el('div', {
            cls: 'row' + (isAdv ? ' mbx-adv adv-only' : ''),
            title: tip || text || (label ? String(label) : '')
        }, [
            /* No unconditional title here: the label column is 92px and is exactly
               where the pointer rests, so a title on it SHADOWS the row's own
               tooltip, which is where the help text lives now. The label only
               earns a tooltip when it is actually clipped, and that is decided
               after layout (see the rAF below). */
            label ? A.el('label', { cls: 'row-l u-mono', text: label }) : null,
            A.el('div', { cls: 'row-c' }, controlEl || null),
            text ? A.el('div', { cls: 'row-h row-help mbx-help', text: text }) : null
        ]);

        /* …and the row hands that tooltip DOWN to any wordless control inside
           it that has none of its own. Inheritance alone would already show
           something, but a checkbox is a 15px target and the row is 380px wide:
           owning the title means the tip appears over the box itself rather
           than wherever the pointer happens to be resting. */
        var rowTip = tip || text || (label ? String(label) : '');
        if (rowTip) {
            var wordless = rowEl.querySelectorAll('button:not([title]),input:not([title])');
            for (var wi = 0; wi < wordless.length; wi++) {
                var wc = wordless[wi];
                if (!(wc.textContent || '').trim()) { wc.setAttribute('title', rowTip); }
            }
        }

        /* A clipped label still needs to be readable, so it gets its own tooltip, but only once we can see that it really is clipped. */
        if (label) {
            var labEl = rowEl.firstChild;
            (window.requestAnimationFrame || window.setTimeout)(function () {
                if (labEl && labEl.scrollWidth > labEl.clientWidth + 1) {
                    labEl.title = String(label);
                }
            }, 0);
        }
        return rowEl;
    };

    A.btn = function (o) {
        o = o || {};
        var kind = o.kind || 'ghost';
        var cls = 'btn ' + kind + (kind === 'primary' ? ' u-notch' : '') + (o.cls ? ' ' + o.cls : '');
        var kids = [];
        if (o.icon) { kids.push(A.el('span', { cls: 'btn-i', html: A.icon(o.icon, o.iconSize || 14) })); }
        if (o.label) { kids.push(A.el('span', { cls: 'btn-l', text: o.label })); }
        if (o.key) { kids.push(A.kbd(o.key)); }
        var node = A.el('button', {
            cls: cls,
            attrs: { type: 'button', 'data-kind': kind },
            title: o.title || (o.key ? (o.label || '') + '  ' + A.keys.label(o.key) : '')
        }, kids);
        if (o.onClick) {
            node.addEventListener('click', function (e) {
                if (node.disabled) { return; }
                o.onClick(e, node);
            });
        }
        node.setDisabled = function (d) { node.disabled = !!d; node.classList.toggle('disabled', !!d); return node; };
        node.setLabel = function (t) {
            var l = A.$('.btn-l', node);
            if (l) { l.textContent = t; }
            return node;
        };
        if (o.disabled) { node.setDisabled(true); }
        return node;
    };

    A.chip = function (text, o) {
        o = o || {};
        var kids = [];
        if (o.icon) { kids.push(A.el('span', { cls: 'chip-i', html: A.icon(o.icon, 12) })); }
        kids.push(A.el('span', { cls: 'chip-t', text: text }));
        var node = A.el(o.onClick ? 'button' : 'span', {
            cls: 'chip u-mono' + (o.kind ? ' ' + o.kind : '') + (o.cls ? ' ' + o.cls : ''),
            attrs: o.onClick ? { type: 'button' } : null,
            title: o.title || ''
        }, kids);
        if (o.onClick) { node.addEventListener('click', o.onClick); }
        node.setText = function (t) {
            var el = A.$('.chip-t', node);
            if (el) { el.textContent = t; }
            return node;
        };
        return node;
    };

    A.kbd = function (combo) {
        var parts = String(combo || '').split('+').filter(Boolean);
        var node = A.el('span', { cls: 'kbds' });
        parts.forEach(function (p) {
            node.appendChild(A.el('kbd', { cls: 'kbd u-mono', text: p.toUpperCase() }));
        });
        return node;
    };

    /* ==========================================================
       8a. TOOLTIPS

       ⚠ CEF DOES NOT PAINT NATIVE `title` TOOLTIPS INSIDE FIVEM.
       The browser tooltip is an operating-system widget, and the game draws
       the NUI as a texture, there is no OS window for that widget to appear
       in. So every `title` in this product worked perfectly in a desktop
       browser and showed NOTHING in game, which is why the icon buttons kept
       reading as unexplained no matter how many titles were added.

       This paints them inside the page instead. It is one delegated listener
       for the whole app, so nothing at the ~200 call sites has to change: the
       `title` attribute stays the single source of truth (it is also the
       accessible one and what the audit checks), and the first hover moves it
       to `data-tip` so a real browser cannot double up on us.
       ========================================================== */

    var TIP_CSS = [
        '.mbx-tip{position:fixed;z-index:96;max-width:280px;padding:7px 10px;',
        'background:var(--surface-4,#2A2A2D);color:var(--text-1,#F4F4F5);',
        'border:1px solid var(--line-3,#38383C);border-radius:var(--r-2,6px);',
        'box-shadow:var(--shadow-md,0 6px 18px rgba(0,0,0,.5));',
        'font-family:var(--font);font-size:12px;line-height:1.45;letter-spacing:0;',
        'text-transform:none;pointer-events:none;opacity:0;',
        'transform:translateY(3px);transition:opacity 90ms linear,transform 90ms linear}',
        '.mbx-tip.on{opacity:1;transform:translateY(0)}'
    ].join('');

    (function tooltips() {
        var tip = null, timer = 0, current = null;

        function ensure() {
            if (tip) { return tip; }
            var style = document.createElement('style');
            style.id = 'mbx-tip-css';
            style.textContent = TIP_CSS;
            (document.head || document.documentElement).appendChild(style);
            tip = document.createElement('div');
            tip.className = 'mbx-tip';
            (A.$('#overlays') || document.body).appendChild(tip);
            return tip;
        }

        /* The text lives on `title` until the first hover, then on `data-tip`.
           Moving it is what stops a desktop browser drawing its own bubble on
           top of ours; in game there is nothing to collide with either way. */
        /* ⚠ data-tip keeps the ENGLISH and the translation happens on every
           display. About thirty tooltips are assigned straight onto .title
           rather than through A.el, and this is where all of them are read,
           so translating here catches the lot. Caching the translation
           instead would freeze the tooltip in whatever language was active
           the first time the pointer happened to pass over it. */
        function textOf(el) {
            var t = el.getAttribute('data-tip');
            if (t !== null) { return A.t(t); }
            t = el.getAttribute('title');
            if (t === null) { return null; }
            el.setAttribute('data-tip', t);
            el.removeAttribute('title');
            if (!el.getAttribute('aria-label') && !(el.textContent || '').trim()) {
                el.setAttribute('aria-label', A.t(t));
            }
            return A.t(t);
        }

        /* Four candidate sides, first one that fits WHOLE wins.
           Centring above the target and then clamping to the viewport is what
           a naive version does, and on the tool rail, a 40px tile hard against
           the left edge, the clamp slid the bubble straight over the button it
           was describing. Trying the sides in order and only accepting one that
           fits entirely means a rail tile gets its tooltip to the right, a top
           bar button gets it below, and nothing ever covers its own target. */
        function place(el) {
            var r = el.getBoundingClientRect();
            var vw = window.innerWidth || 1, vh = window.innerHeight || 1;
            var gap = 8, edge = 6;

            tip.style.left = '0px';
            tip.style.top = '0px';
            var tr = tip.getBoundingClientRect();
            var tw = tr.width, th = tr.height;

            function clampX(x) { return Math.max(edge, Math.min(x, vw - tw - edge)); }
            function clampY(y) { return Math.max(edge, Math.min(y, vh - th - edge)); }

            var tries = [
                { x: r.left + (r.width - tw) / 2, y: r.top - th - gap },     /* above  */
                { x: r.left + (r.width - tw) / 2, y: r.bottom + gap },       /* below  */
                { x: r.right + gap, y: r.top + (r.height - th) / 2 },        /* right  */
                { x: r.left - tw - gap, y: r.top + (r.height - th) / 2 }     /* left   */
            ];

            for (var i = 0; i < tries.length; i++) {
                var t = tries[i];
                if (t.x >= edge && t.x + tw <= vw - edge &&
                    t.y >= edge && t.y + th <= vh - edge) {
                    tip.style.left = Math.round(t.x) + 'px';
                    tip.style.top = Math.round(t.y) + 'px';
                    return;
                }
            }
            /* Nothing fit cleanly: take the side with the most room and clamp,
               but bias away from the target so it stays readable. */
            var below = vh - r.bottom, above = r.top;
            var y = below >= above ? r.bottom + gap : r.top - th - gap;
            tip.style.left = Math.round(clampX(r.left + (r.width - tw) / 2)) + 'px';
            tip.style.top = Math.round(clampY(y)) + 'px';
        }

        /* ⚠ THE BUBBLE MUST NEVER OUTLIVE THE HOVER, and events alone cannot
           guarantee that. Three real ways it went stale:
             1. Sweep a toolbar and leave for empty space inside the 320 ms
                delay: mouseout only cleaned up when a bubble was ALREADY
                showing, so the pending timer fired afterwards and the last
                button's tip appeared with the pointer nowhere near it.
             2. The hovered element is REBUILT (panels repaint constantly):
                a removed node fires no mouseout, and mouseover over plain
                elements returned early without hiding, so the orphan stayed.
             3. The chrome dims and goes inert (fly mode, a drag): no mouse
                event happens at all, the bubble just hangs there.
           So the pointer is tracked directly, showing re-verifies reality at
           fire time, and a slow watchdog re-verifies it while visible. */
        var mx = -1, my = -1;
        var pendingEl = null;
        var guard = 0;

        document.addEventListener('mousemove', function (e) {
            mx = e.clientX; my = e.clientY;
        }, true);

        /* Is the pointer genuinely over `el` right now? elementFromPoint is
           the browser's own answer, immune to lost events; it also returns
           #capture during a drag or fly mode (chrome is pointer-events:none),
           which correctly reads as "not over the control any more". */
        function pointerOn(el) {
            if (mx < 0) { return true; }
            var under = document.elementFromPoint(mx, my);
            return !!(under && el.contains && el.contains(under));
        }

        function hide() {
            clearTimeout(timer);
            if (guard) { clearInterval(guard); guard = 0; }
            pendingEl = null;
            current = null;
            if (tip) { tip.classList.remove('on'); }
        }

        function show(el, text) {
            pendingEl = null;
            /* the element may have been rebuilt, or the pointer may have
               left, during the 320 ms delay */
            if (!el.isConnected || !pointerOn(el)) { return; }
            ensure();
            current = el;
            tip.textContent = text;
            place(el);
            tip.classList.add('on');
            if (guard) { clearInterval(guard); }
            guard = setInterval(function () {
                if (!current || !current.isConnected || !pointerOn(current)) { hide(); }
            }, 350);
        }

        document.addEventListener('mouseover', function (e) {
            var el = e.target && e.target.closest
                ? e.target.closest('[title],[data-tip]')
                : null;
            if (!el) {
                /* Plain element. If a bubble is up for a node that no longer
                   contains the pointer (or no longer exists), this is the
                   moment to take it down, the mouseout for it never came. */
                if (current && (!current.isConnected
                    || !(current.contains && current.contains(e.target)))) { hide(); }
                return;
            }
            if (el === current) { return; }
            var text = textOf(el);
            if (!text) { hide(); return; }
            clearTimeout(timer);
            pendingEl = el;
            /* A short delay so sweeping across a toolbar does not strobe. */
            timer = setTimeout(function () { show(el, text); }, 320);
        }, true);

        document.addEventListener('mouseout', function (e) {
            var to = e.relatedTarget;
            if (current) {
                if (to && current.contains && current.contains(to)) { return; }
                hide();
                return;
            }
            /* No bubble yet, but one may be pending: leaving the element it
               was scheduled for must cancel it, or it pops up over nothing.
               Moving into the element's own children does not count. */
            if (pendingEl && !(to && pendingEl.contains && pendingEl.contains(to))) {
                clearTimeout(timer);
                pendingEl = null;
            }
        }, true);

        /* A control that vanishes under the pointer, a panel rebuild, a
           dialog closing, a disabled button, must not leave its bubble up. */
        document.addEventListener('mousedown', hide, true);
        document.addEventListener('scroll', hide, true);
        window.addEventListener('blur', hide);
        A.on('close', hide);
        A.on('flycam', hide);
        A.on('shell:rebuilt', hide);
    }());

    /* ==========================================================
       8b. GUIDANCE BLOCKS
       A panel is never dead. These four blocks are how a panel says
       what it needs before it can run (A.blocked), where the user is
       in a multi-step tool (A.steps), what a control means in plain
       words (A.note) and what has been folded away (A.disclosure).
       Their look ships with them: the rules below are injected once,
       after every stylesheet, so a panel built from these blocks is
       correct whatever the CSS build is. The same sheet carries the
       row grammar, the tab strip and the collapsible group, for the
       same reason, a structure helper that depends on a stylesheet
       it does not own is a structure helper that can arrive broken.
       ========================================================== */

    var GUIDE_CSS = [
        /* ── the row grammar ──────────────────────────────────
           One grid for every row in the product: a fixed label column and the
           control. `--row-lab` is the one knob, so a dense panel can tighten
           the column without any row opting out of the grammar. */
        '.row{display:grid;grid-template-columns:var(--row-lab,96px) minmax(0,1fr);',
        'align-items:center;gap:4px 10px;min-height:30px;min-width:0}',
        '.row-l{align-self:center;font-size:var(--fs-sm);letter-spacing:.05em;',
        'line-height:1.25;color:var(--text-3);white-space:nowrap;overflow:hidden;',
        'text-overflow:ellipsis}',
        /* multi-field rows (X/Y/Z, min/max) split the control side evenly
           instead of letting the widest field win */
        '.row-c > .num,.row-c > .seg,.row-c > .slider,.row-c > .color{flex:1 1 0}',

        /* one-line prose hint under a control (A.row's third argument) */
        '.row-h{white-space:normal;line-height:1.4}',
        '.mbx-help{font-family:var(--font);font-size:10.5px;letter-spacing:0;',
        'text-transform:none;color:var(--text-4)}',
        /* Help on demand: inside a group the hints wait for that group's "?".
           Outside one, a popover, a dialog, they print as they always did. */
        '.mbx-grp:not(.help-on) .row-help{display:none}',

        /* ── tab strip (A.tabs) ───────────────────────────────
           A pill capsule: the active page is the filled blue pill, the same grammar as the mode switch. */
        '.mbx-tabs{display:flex;align-items:stretch;gap:3px;min-width:0;height:34px;',
        'padding:3px;border:1px solid var(--line-1);border-radius:999px;',
        'background:rgb(var(--surface-2-rgb) / .97)}',
        '.mbx-tab{position:relative;display:flex;align-items:center;justify-content:center;',
        'gap:6px;flex:1 1 0;min-width:0;padding:0 8px;border:0;background:none;',
        'border-radius:999px;cursor:pointer;font-size:var(--fs-xs);',
        'letter-spacing:.1em;color:var(--text-3);',
        'transition:color var(--fast) var(--ease),background var(--fast) var(--ease)}',
        '.mbx-tab-i{display:flex;flex:none;color:currentColor}',
        '.mbx-tab-l{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
        '.mbx-tab:hover{color:var(--text-1);background:var(--surface-3)}',
        '.mbx-tab.active{color:var(--brand-ink);background:var(--brand-500)}',

        /* ── collapsible group (A.group) ──────────────────────
           More air between groups than inside them, and exactly one hairline
           on the join, the boundary belongs to the join so it can never be
           drawn twice. */
        '.mbx-grp{display:flex;flex-direction:column;min-width:0}',
        '.mbx-grp + .mbx-grp{margin-top:6px;padding-top:6px;border-top:1px solid var(--line-1)}',
        '.mbx-grp-h{display:flex;align-items:center;gap:6px;min-width:0;height:22px;',
        'cursor:pointer;user-select:none}',
        '.mbx-grp-t{flex:1;min-width:0;font-size:var(--fs-xs);',
        'letter-spacing:var(--track-label);color:var(--text-4);white-space:nowrap;',
        'overflow:hidden;text-overflow:ellipsis;transition:color var(--fast) var(--ease)}',
        '.mbx-grp-h:hover .mbx-grp-t{color:var(--text-2)}',
        '.mbx-grp-c{display:flex;flex:none;color:var(--text-5);',
        'transition:transform var(--fast) var(--ease),color var(--fast) var(--ease)}',
        '.mbx-grp-h:hover .mbx-grp-c{color:var(--text-3)}',
        '.mbx-grp.closed .mbx-grp-c{transform:rotate(-90deg)}',
        '.mbx-grp.closed .mbx-grp-t{color:var(--text-5)}',
        '.mbx-grp-x{display:flex;align-items:center;gap:3px;flex:none;cursor:default}',
        '.mbx-grp-q{display:flex;align-items:center;justify-content:center;flex:none;',
        'width:15px;height:15px;padding:0;border:1px solid var(--line-2);',
        'border-radius:var(--r-1);background:none;color:var(--text-5);',
        'font-size:var(--fs-xs);line-height:1;cursor:pointer;',
        'transition:color var(--fast) var(--ease),background var(--fast) var(--ease),',
        'border-color var(--fast) var(--ease)}',
        '.mbx-grp-q:hover{color:var(--text-1);border-color:var(--line-3)}',
        '.mbx-grp-q.on{color:var(--brand-400);background:var(--brand-a10);border-color:var(--brand-a40)}',
        '.mbx-grp-b{display:flex;flex-direction:column;gap:6px;padding:5px 0 2px;min-width:0}',
        '.mbx-grp.closed > .mbx-grp-b{display:none}',

        /* ── note ─────────────────────────────────────────── */
        '.mbx-note{display:flex;align-items:flex-start;gap:7px;padding:7px 8px;',
        'border:1px solid var(--line-1);border-left:2px solid var(--line-3);',
        'border-radius:var(--r-1);background:rgb(var(--surface-2-rgb) / .55)}',
        '.mbx-note-i{display:flex;flex:none;margin-top:1px;color:var(--text-4)}',
        '.mbx-note-c{display:flex;flex-direction:column;gap:4px;min-width:0;flex:1}',
        '.mbx-note-h{font-family:var(--mono);font-size:var(--fs-xs);font-weight:500;',
        'text-transform:uppercase;letter-spacing:var(--track-label);color:var(--text-3)}',
        '.mbx-note-p{font-size:11px;line-height:1.45;color:var(--text-3)}',
        '.mbx-note-x{display:flex;flex:none;align-items:center;justify-content:center;',
        'width:16px;height:16px;color:var(--text-5);border-radius:var(--r-1)}',
        '.mbx-note-x:hover{color:var(--text-2);background:var(--surface-3)}',
        '.mbx-note.k-tip{border-left-color:var(--brand)}',
        '.mbx-note.k-tip .mbx-note-i{color:var(--brand)}',
        '.mbx-note.k-warn{border-left-color:var(--warn)}',
        '.mbx-note.k-warn .mbx-note-i{color:var(--warn)}',
        '.mbx-note.k-info{border-left-color:var(--info)}',
        '.mbx-note.k-info .mbx-note-i{color:var(--info)}',

        /* ── blocked card ─────────────────────────────────── */
        '.mbx-block{display:flex;flex-direction:column;gap:8px;padding:9px 9px 10px;',
        'border:1px solid var(--line-2);border-left:2px solid var(--brand);',
        'border-radius:var(--r-2);background:rgb(var(--surface-2-rgb) / .6)}',
        '.mbx-block-h{display:flex;align-items:center;gap:6px;min-width:0}',
        '.mbx-block-i{display:flex;flex:none;color:var(--brand)}',
        '.mbx-block-t{flex:1;min-width:0;font-size:12.5px;color:var(--text-1);',
        'overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
        '.mbx-block-x{font-size:11px;line-height:1.5;color:var(--text-3)}',
        '.mbx-block-a{display:flex;gap:4px}',
        '.mbx-block-a .btn{flex:1 1 auto}',

        /* ── step strip ───────────────────────────────────── */
        '.mbx-steps{display:flex;align-items:stretch;gap:3px;min-width:0}',
        '.mbx-step{display:flex;align-items:center;gap:5px;flex:1 1 0;min-width:0;',
        'height:22px;padding:0 6px;border:1px solid var(--line-1);',
        'border-radius:var(--r-1);background:rgb(var(--surface-2-rgb) / .45)}',
        '.mbx-step-n{display:flex;align-items:center;justify-content:center;flex:none;',
        'width:11px;font-family:var(--mono);font-size:var(--fs-xs);color:var(--text-5)}',
        '.mbx-step-l{min-width:0;font-family:var(--mono);font-size:var(--fs-xs);',
        'font-weight:500;text-transform:uppercase;letter-spacing:var(--track-label);',
        'color:var(--text-4);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
        '.mbx-step.done .mbx-step-n,.mbx-step.done .mbx-step-l{color:var(--text-3)}',
        '.mbx-step.on{border-color:var(--brand-500);background:var(--brand-500)}',
        '.mbx-step.on .mbx-step-n,.mbx-step.on .mbx-step-l{color:var(--brand-ink)}',

        /* ── disclosure ───────────────────────────────────── */
        '.mbx-disc{display:flex;flex-direction:column;border-top:1px solid var(--line-1);',
        'margin-top:2px;padding-top:2px}',
        '.mbx-disc-h{display:flex;align-items:center;gap:5px;width:100%;height:22px;',
        'padding:0 2px;color:var(--text-4);background:none;border:0}',
        '.mbx-disc-h:hover{color:var(--brand)}',
        '.mbx-disc-l{font-size:var(--fs-xs);letter-spacing:var(--track-label)}',
        '.mbx-disc-c{display:flex;transform:rotate(-90deg);',
        'transition:transform var(--fast) var(--ease)}',
        '.mbx-disc.open .mbx-disc-c{transform:rotate(0)}',
        '.mbx-disc-b{display:flex;flex-direction:column;gap:6px;padding:6px 0 2px}',
        '.mbx-disc:not(.open) > .mbx-disc-b{display:none}',

        /* ── ui mode ──────────────────────────────────────── */
        /* The one rule behind A.adv(): a module tags a node once and never
           thinks about it again. The switch changes a class on <body>, it
           never rebuilds a panel, so no state is lost when the mode flips.
           `:not(.mode-advanced)` and not `.mode-simple`, an unlabelled body,
           in the frames before the first settings push lands, is a simple
           body. shell.css carries the same rule for its own marker classes;
           this copy ships with the helper so tagging works whatever the CSS
           build is. Rhythm, spacing and the switch's own look belong to the
           stylesheets, nothing here reaches into them. */
        'body:not(.mode-advanced) .mbx-adv{display:none !important}'
    ].join('');

    (function injectGuideCss() {
        if (document.getElementById('mb2-guide-css')) { return; }
        var host = document.head || document.documentElement;
        if (!host) { return; }
        var tag = document.createElement('style');
        tag.id = 'mb2-guide-css';
        tag.textContent = GUIDE_CSS;
        host.appendChild(tag);
    }());

    var NOTE_ICON = { info: 'info', tip: 'zap', warn: 'warn', help: 'help', ok: 'check' };

    /* A short plain-language explanation. `dismissKey` makes it a one-time
       coach mark: the reader can close it and it never comes back. */
    A.note = function (o) {
        if (typeof o === 'string') { o = { text: o }; }
        o = o || {};
        var kind = NOTE_ICON[o.kind] ? o.kind : 'info';
        var key = o.dismissKey ? 'mb2_note_' + slug(o.dismissKey) : null;
        var p = A.el('div', { cls: 'mbx-note-p', text: o.text === undefined ? '' : String(o.text) });
        var node = A.el('div', { cls: 'mbx-note k-' + kind + (o.cls ? ' ' + o.cls : '') }, [
            A.el('span', { cls: 'mbx-note-i', html: A.icon(o.icon || NOTE_ICON[kind], 13) }),
            A.el('div', { cls: 'mbx-note-c' }, [
                o.title ? A.el('div', { cls: 'mbx-note-h', text: String(o.title) }) : null,
                p,
                o.action ? A.el('div', { cls: 'mbx-block-a' }, [A.btn({
                    label: o.action.label, icon: o.action.icon,
                    kind: o.action.kind || 'quiet', onClick: o.action.onClick
                })]) : null
            ])
        ]);
        node.dismiss = function () {
            node.classList.add('u-hidden');
            if (key) { lsSet(key, true); }
            return node;
        };
        if (key) {
            var x = A.el('button', {
                cls: 'mbx-note-x', attrs: { type: 'button', 'aria-label': 'Dismiss' },
                title: 'Hide this', html: A.icon('x', 11)
            });
            x.addEventListener('click', function () { node.dismiss(); });
            node.appendChild(x);
            if (lsGet(key, false)) { node.classList.add('u-hidden'); }
        }
        node.setText = function (t) { p.textContent = String(t === undefined ? '' : t); return node; };
        return node;
    };

    /* "This tool needs X first", a title, one sentence and the button
       that supplies the missing thing. Never show a dead panel instead. */
    A.blocked = function (o) {
        o = o || {};
        var acts = o.actions || (o.action ? [o.action] : []);
        return A.el('div', { cls: 'mbx-block' + (o.cls ? ' ' + o.cls : '') }, [
            A.el('div', { cls: 'mbx-block-h' }, [
                A.el('span', { cls: 'mbx-block-i', html: A.icon(o.icon || 'info', 13) }),
                A.el('span', { cls: 'mbx-block-t u-disp', text: o.title || '' })
            ]),
            o.text ? A.el('div', { cls: 'mbx-block-x', text: String(o.text) }) : null,
            o.extra || null,
            acts.length ? A.el('div', { cls: 'mbx-block-a' }, acts.map(function (a, i) {
                return A.btn({
                    label: a.label, icon: a.icon,
                    kind: a.kind || (i === 0 ? 'primary' : 'quiet'),
                    title: a.title || '', onClick: a.onClick
                });
            })) : null
        ]);
    };

    /* Numbered step strip, 1 PICK · 2 SHAPE · 3 APPLY.
       The caller drives it from the tool's own phase; the strip never
       guesses. Steps before the current one tick, the rest stay dim. */
    A.steps = function (list, currentId) {
        var items = [];
        var node = A.el('div', { cls: 'mbx-steps' });
        (Array.isArray(list) ? list : []).forEach(function (s, i) {
            var n = A.el('span', { cls: 'mbx-step-n', text: String(i + 1) });
            var el = A.el('div', {
                cls: 'mbx-step', data: { id: String(s.id) }, title: s.title || ''
            }, [n, A.el('span', {
                cls: 'mbx-step-l', text: String(s.label === undefined ? s.id : s.label)
            })]);
            items.push({ id: String(s.id), el: el, n: n });
            node.appendChild(el);
        });
        node.setCurrent = function (id) {
            var cur = -1, i;
            for (i = 0; i < items.length; i++) {
                if (items[i].id === String(id)) { cur = i; break; }
            }
            for (i = 0; i < items.length; i++) {
                var done = cur >= 0 && i < cur;
                items[i].el.classList.toggle('on', i === cur);
                items[i].el.classList.toggle('done', done);
                if (done) { items[i].n.innerHTML = A.icon('check', 11); }
                else { items[i].n.textContent = String(i + 1); }
            }
            return node;
        };
        node.current = function () {
            for (var i = 0; i < items.length; i++) {
                if (items[i].el.classList.contains('on')) { return items[i].id; }
            }
            return null;
        };
        node.setCurrent(currentId);
        return node;
    };

    /* A collapsed group for everything a first-timer does not need.
       Nothing is removed by folding, the state is remembered per key. */
    A.disclosure = function (o) {
        o = o || {};
        var label = o.label === undefined ? 'ADVANCED' : String(o.label);
        var key = 'mb2_disc_' + slug(o.key || label);
        var open = !!lsGet(key, !!o.open);

        var chev = A.el('span', { cls: 'mbx-disc-c', html: A.icon('chevron-down', 12) });
        var head = A.el('button', {
            cls: 'mbx-disc-h u-mono',
            attrs: { type: 'button', 'aria-expanded': open ? 'true' : 'false' },
            title: o.title || 'Show the rest of the settings'
        }, [chev, A.el('span', { cls: 'mbx-disc-l', text: label })]);
        var body = A.el('div', { cls: 'mbx-disc-b' }, o.body || null);
        /* A disclosure labelled ADVANCED is, by definition, the advanced half
           of a panel: SIMPLE drops it entirely rather than showing a fold that
           only ever says "there is more". Any other label stays in both modes,
           and `adv` decides it outright when the caller cares. */
        var isAdv = (o.adv === undefined) ? /^advanced/i.test(label) : !!o.adv;
        var node = A.el('div', {
            cls: 'mbx-disc' + (isAdv ? ' mbx-adv adv-only' : '') + (o.cls ? ' ' + o.cls : '')
        }, [head, body]);

        function paint() {
            node.classList.toggle('open', open);
            head.setAttribute('aria-expanded', open ? 'true' : 'false');
        }
        head.addEventListener('click', function (e) {
            e.preventDefault();
            e.stopPropagation();
            open = !open;
            paint();
            lsSet(key, open);
            A.emit('disclosure:toggle', { key: key, open: open });
        });
        paint();

        node.body = body;
        node.add = function (kids) { appendChildren(body, kids); return node; };
        node.setOpen = function (v) { open = !!v; paint(); lsSet(key, open); return node; };
        node.isOpen = function () { return open; };
        return node;
    };

    /* ==========================================================
       8b-2. TABS, GROUPS AND HELP-ON-DEMAND
       Three blocks that exist to keep a long column short.

         A.tabs, one flat mono strip; exactly one page is on screen at a
                    time, so a panel is never a scroll of everything at once.
         A.group, a short mono header, a chevron and an optional "?" that
                    reveals the helper lines inside that group and nothing
                    else. Open/closed and help on/off are remembered per key.
         A.helpVisible, the single source of truth behind that "?".

       Default for help is OFF everywhere: a builder who knows the tool sees
       controls, and the words are one hover (or one "?") away. Nothing is
       deleted by hiding them.
       ========================================================== */

    var HELP_PREFIX = 'mb2_help_';

    /* Getter with one argument, setter with two. The value is a plain flag
       per group key, so two panels that share a key share the toggle. */
    A.helpVisible = function (key, on) {
        var k = HELP_PREFIX + (slug(key) || 'group');
        if (on === undefined) { return lsGet(k, false) === true; }
        var want = !!on;
        lsSet(k, want);
        A.emit('ui:help', { key: key, on: want });
        return want;
    };

    A.tabs = function (o) {
        o = o || {};
        var items = (o.items || []).filter(Boolean);
        var storeKey = o.key ? 'mb2_tabs_' + slug(o.key) : null;
        var ids = items.map(function (it) { return String(it.id); });
        var value = String(o.value === undefined || o.value === null ? '' : o.value);

        if (storeKey) {
            var saved = lsGet(storeKey, null);
            if (saved !== null && ids.indexOf(String(saved)) >= 0) { value = String(saved); }
        }
        if (ids.indexOf(value) < 0) { value = ids.length ? ids[0] : ''; }

        var node = A.el('div', {
            cls: 'mbx-tabs' + (o.cls ? ' ' + o.cls : ''),
            attrs: { role: 'tablist' }
        });

        items.forEach(function (it) {
            var b = A.el('button', {
                cls: 'mbx-tab u-mono',
                attrs: {
                    type: 'button', role: 'tab', 'data-v': String(it.id),
                    'aria-selected': 'false'
                },
                title: it.title || ''
            }, [
                it.icon ? A.el('span', { cls: 'mbx-tab-i', html: A.icon(it.icon, 12) }) : null,
                A.el('span', {
                    cls: 'mbx-tab-l',
                    text: String(it.label === undefined ? it.id : it.label)
                })
            ]);
            b.addEventListener('click', function () {
                if (node.getValue() === String(it.id)) { return; }
                node.setValue(it.id);
            });
            node.appendChild(b);
        });

        function paint() {
            A.$$('.mbx-tab', node).forEach(function (b) {
                var on = b.getAttribute('data-v') === value;
                b.classList.toggle('active', on);
                b.setAttribute('aria-selected', on ? 'true' : 'false');
            });
        }

        node.setValue = function (v, silent) {
            var next = String(v);
            if (ids.indexOf(next) < 0) { return node; }
            value = next;
            paint();
            if (storeKey) { lsSet(storeKey, value); }
            if (!silent && o.onChange) { o.onChange(value); }
            return node;
        };
        node.getValue = function () { return value; };
        /* Cycling is the keyboard's way in, so it belongs to the strip. */
        node.step = function (dir, silent) {
            if (!ids.length) { return node; }
            var i = ids.indexOf(value);
            if (i < 0) { i = 0; }
            return node.setValue(ids[(i + (dir || 1) + ids.length) % ids.length], silent);
        };
        paint();
        return node;
    };

    A.group = function (o) {
        o = o || {};
        var title = String(o.title === undefined ? '' : o.title);
        var gkey = slug(o.key || title) || 'group';
        var openKey = 'mb2_grp_' + gkey;
        var open = lsGet(openKey, o.open === undefined ? true : !!o.open) === true;
        var helpOn = A.helpVisible(gkey);

        var chev = A.el('span', { cls: 'mbx-grp-c', html: A.icon('chevron-down', 12) });
        var titleEl = A.el('span', { cls: 'mbx-grp-t u-mono', text: title.toUpperCase() });
        var help = A.el('button', {
            cls: 'mbx-grp-q u-mono',
            attrs: { type: 'button', 'aria-pressed': 'false' },
            text: '?',
            title: 'Show what these controls do'
        });
        /* The header is not a <button>: the "?" is one, and a button inside a
           button is not a thing a browser will honour. */
        var head = A.el('div', {
            cls: 'mbx-grp-h',
            attrs: { role: 'button', tabindex: '0', 'aria-expanded': 'true' }
        }, [chev, titleEl, o.tools ? A.el('div', { cls: 'mbx-grp-x' }, o.tools) : null, help]);
        var body = A.el('div', { cls: 'mbx-grp-b' }, o.body || null);
        var node = A.el('div', {
            cls: 'mbx-grp' + (o.adv ? ' mbx-adv adv-only' : '') + (o.cls ? ' ' + o.cls : ''),
            data: { grp: gkey }
        }, [head, body]);

        function paintOpen() {
            node.classList.toggle('closed', !open);
            head.setAttribute('aria-expanded', open ? 'true' : 'false');
        }
        function paintHelp() {
            node.classList.toggle('help-on', helpOn);
            help.classList.toggle('on', helpOn);
            help.setAttribute('aria-pressed', helpOn ? 'true' : 'false');
            help.title = helpOn ? 'Hide what these controls do' : 'Show what these controls do';
        }
        /* A group with nothing to explain does not carry the question mark. */
        function paintHelpBtn() {
            var has = o.help === true || (o.help !== false && !!A.$('.row-help', body));
            help.classList.toggle('u-hidden', !has);
        }

        function toggle() {
            open = !open;
            paintOpen();
            lsSet(openKey, open);
            A.emit('group:toggle', { key: gkey, open: open });
        }

        head.addEventListener('click', function (e) {
            if (e.target && e.target.closest && e.target.closest('.mbx-grp-q, .mbx-grp-x')) { return; }
            toggle();
        });
        head.addEventListener('keydown', function (e) {
            /* Only the header itself toggles. Without this, an ENTER or SPACE
               bubbling out of the "?" button or a caller's own widget in the
               tools slot collapsed the whole group and swallowed the key. */
            if (e.target !== head) { return; }
            if (e.key !== 'Enter' && e.key !== ' ' && e.key !== 'Spacebar') { return; }
            e.preventDefault();
            e.stopPropagation();
            toggle();
        });
        help.addEventListener('click', function (e) {
            e.stopPropagation();
            helpOn = A.helpVisible(gkey, !helpOn);
            paintHelp();
        });

        paintOpen();
        paintHelp();
        paintHelpBtn();

        node.head = head;
        node.body = body;
        node.add = function (kids) { appendChildren(body, kids); paintHelpBtn(); return node; };
        node.setOpen = function (v) { open = !!v; paintOpen(); lsSet(openKey, open); return node; };
        node.isOpen = function () { return open; };
        node.setHelp = function (v) { helpOn = A.helpVisible(gkey, !!v); paintHelp(); return node; };
        node.helpOn = function () { return helpOn; };
        node.refresh = function () { paintHelpBtn(); return node; };
        return node;
    };

    /* ==========================================================
       8c. UI MODE. SIMPLE / ADVANCED
       One switch for the whole product. SIMPLE is the default and is what a
       newcomer gets: the controls needed to do the job and nothing else.
       ADVANCED shows everything. No feature is deleted by SIMPLE, every
       control it hides is one class away in ADVANCED.

       The mode lives in three places, on purpose:
         · a class on <body>, so hiding is CSS and never a rebuild, switching
           modes cannot lose a half-typed field or a scroll position
         · localStorage, so the first paint is already right, before Lua's
           settings push has had time to arrive
         · the flat "uiMode" settings key, so it follows the player's profile
       ========================================================== */

    var MODE_KEY = 'mb2_uimode';

    function cleanMode(m) {
        return String(m || '').toLowerCase() === 'advanced' ? 'advanced' : 'simple';
    }

    var uiMode = cleanMode(lsGet(MODE_KEY, 'simple'));

    function paintMode() {
        var host = document.body || document.documentElement;
        if (!host || !host.classList) { return; }
        host.classList.toggle('mode-simple', uiMode === 'simple');
        host.classList.toggle('mode-advanced', uiMode === 'advanced');
    }

    A.mode = function () { return uiMode; };
    A.isAdvanced = function () { return uiMode === 'advanced'; };
    A.isSimple = function () { return uiMode === 'simple'; };

    /* `silent` skips the write back to Lua, used when Lua is the one telling
       us, so a boot echo can never bounce back as a fresh setting. */
    A.setMode = function (m, silent) {
        var next = cleanMode(m);
        if (next === uiMode) { paintMode(); return uiMode; }
        uiMode = next;
        paintMode();
        lsSet(MODE_KEY, uiMode);
        A.state.settings = Object.assign({}, A.state.settings, { uiMode: uiMode });
        if (!silent) { A.send('mb:settings', { patch: { uiMode: uiMode } }); }
        A.emit('ui:mode', uiMode);
        return uiMode;
    };

    A.toggleMode = function () { return A.setMode(uiMode === 'simple' ? 'advanced' : 'simple'); };

    /* Most of the mode is CSS, so most panels need no repaint at all. A panel
       that decides something in JS, a section it does not build in SIMPLE, an
       index it prints only in ADVANCED, still has to be redrawn, and it must
       not take a reopen to get there. So the cached pushes are replayed once,
       byte for byte, right after the mode changes. It is the same data the
       panel already renders from, so a module that handles 'ui:mode' itself
       simply draws the same thing twice and nothing is lost either way. */
    var REPLAY = ['selection', 'scene', 'lights', 'hides'];

    function replayPushes() {
        REPLAY.forEach(function (ev) {
            var payload = A.state[ev];
            if (payload) { A.emit(ev, payload); }
        });
    }

    A.on('ui:mode', function () { setTimeout(replayPushes, 0); });

    /* Mark anything as advanced-only. A module tags a row, a card or a whole
       block once and forgets about it; the body class does the rest.
       Three markers go on together, this helper's own `mbx-adv`, the
       stylesheets' `adv-only`, and `data-adv`, so a tagged node is hidden by
       whichever of the two rules a given CSS build happens to carry. They all
       mean the same thing and they are all written and cleared together. */
    A.adv = function (node, on) {
        var want = on === undefined ? true : !!on;
        if (!node) { return node; }
        if (Array.isArray(node)) {
            node.forEach(function (n) { A.adv(n, want); });
            return node;
        }
        if (node.nodeType !== 1 || !node.classList) { return node; }
        node.classList.toggle('mbx-adv', want);
        node.classList.toggle('adv-only', want);
        if (want) { node.dataset.adv = '1'; }
        else { delete node.dataset.adv; }
        return node;
    };

    /* The mirror: a node that belongs to SIMPLE and steps aside in ADVANCED,
       where the fuller control it stands in for takes over. */
    A.simpleOnly = function (node, on) {
        var want = on === undefined ? true : !!on;
        if (!node || node.nodeType !== 1 || !node.classList) { return node; }
        node.classList.toggle('simple-only', want);
        return node;
    };

    /* The "[ NN ]" index badges are retired, so there is nothing left to
       renumber, the API stays because every panel calls it after a build. */
    A.renumber = function () { return 0; };

    /* ── which page of the right panel is showing ──────────────
       ADVANCED splits the right column into three pages, the tool's
       controls, the selection, the scene, and shows exactly one. The choice
       is held here rather than in the shell so the panel modules can ask for
       it (and ask to change it) without knowing who drew the strip.

       Remembered PER MODE: SIMPLE has no strip, so it must not inherit or
       overwrite the page ADVANCED was left on.
       ────────────────────────────────────────────────────────── */

    var PANEL_TABS = ['tool', 'object', 'scene', 'ask'];

    function panelTabKey() { return 'mb2_panel_tab_' + uiMode; }

    A.panelTabs = function () { return PANEL_TABS.slice(); };

    A.panelTab = function () {
        var v = String(lsGet(panelTabKey(), 'tool'));
        return PANEL_TABS.indexOf(v) >= 0 ? v : 'tool';
    };

    /* `silent` writes the choice without announcing it, used when the shell
       is only mirroring a strip it has just painted. */
    A.setPanelTab = function (id, silent) {
        var next = String(id);
        if (PANEL_TABS.indexOf(next) < 0) { next = 'tool'; }
        lsSet(panelTabKey(), next);
        if (!silent) { A.emit('ui:tab', next); }
        return next;
    };

    /* A settings or boot push carrying the flat key wins over the local
       mirror: the profile is the home of the preference, localStorage is only
       the copy that makes the first paint correct. */
    function adoptMode(settings) {
        if (!settings) { return; }
        var m = settings.uiMode;
        if (m !== 'simple' && m !== 'advanced') { return; }
        if (m === uiMode) { paintMode(); return; }
        uiMode = m;
        paintMode();
        lsSet(MODE_KEY, uiMode);
        A.emit('ui:mode', uiMode);
    }

    A.on('boot', function (d) { if (d) { adoptMode(d.settings); } });
    A.on('theme', function (d) { if (d) { adoptMode(d.settings); } });
    A.on('settings', function (d) { if (d) { adoptMode(d.settings || d); } });

    A.state.settings.uiMode = uiMode;
    paintMode();

    /* ==========================================================
       9. KEY REGISTRY (rebindable, persisted)
       ========================================================== */

    var KEY_ALIAS = {
        ' ': 'SPACE', 'ArrowUp': 'UP', 'ArrowDown': 'DOWN', 'ArrowLeft': 'LEFT', 'ArrowRight': 'RIGHT',
        'Escape': 'ESC', 'Delete': 'DEL', 'Backspace': 'BACKSPACE', 'Enter': 'ENTER', 'Tab': 'TAB',
        'Control': 'CTRL', 'Shift': 'SHIFT', 'Alt': 'ALT', 'Meta': 'META',
        '+': 'PLUS', '-': 'MINUS', '=': 'EQUAL', '[': 'LBRACKET', ']': 'RBRACKET',
        ',': 'COMMA', '.': 'PERIOD', '/': 'SLASH', '\\': 'BACKSLASH', '`': 'BACKQUOTE', "'": 'QUOTE',
        ';': 'SEMICOLON'
    };

    function keyName(e) {
        var k = e.key;
        if (KEY_ALIAS[k]) { return KEY_ALIAS[k]; }
        if (k && k.length === 1) { return k.toUpperCase(); }
        return String(k || '').toUpperCase();
    }

    function comboOf(e) {
        var k = keyName(e), parts = [];
        if (e.ctrlKey && k !== 'CTRL') { parts.push('CTRL'); }
        if (e.altKey && k !== 'ALT') { parts.push('ALT'); }
        if (e.shiftKey && k !== 'SHIFT') { parts.push('SHIFT'); }
        parts.push(k);
        return parts.join('+');
    }

    function comboFromDef(d) {
        var parts = [];
        if (d.ctrl) { parts.push('CTRL'); }
        if (d.alt) { parts.push('ALT'); }
        if (d.shift) { parts.push('SHIFT'); }
        parts.push(String(d.def || '').toUpperCase());
        return parts.join('+');
    }

    var binds = {};          // action -> combo
    var defs = {};           // action -> definition
    var order = [];          // registration order, first match wins
    var pressed = Object.create(null);
    var camSeq = 0;
    var captureCb = null;

    /* KVP is the home of a rebind (Lua echoes the map back in `boot`);
       localStorage is only the local mirror so the drawer still remembers
       the map before the first push lands. Both are written together. */
    function saveBinds() {
        var out = {};
        order.forEach(function (a) {
            if (binds[a] && binds[a] !== comboFromDef(defs[a])) { out[a] = binds[a]; }
        });
        lsSet('mb2_binds', out);
        A.state.binds = out;
        A.send('mb:settings', { patch: { binds: out } });
        return out;
    }

    function isTypingTarget(t) {
        if (!t) { return false; }
        var tag = t.tagName;
        return tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT' || t.isContentEditable === true;
    }

    A.keys = {
        register: function (action, d) {
            d = d || {};
            defs[action] = d;
            if (order.indexOf(action) < 0) { order.push(action); }
            var saved = lsGet('mb2_binds', {});
            binds[action] = saved[action] || comboFromDef(d);
            A.emit('keys:changed', action);
            return action;
        },
        unregister: function (action) {
            delete defs[action]; delete binds[action];
            var i = order.indexOf(action);
            if (i >= 0) { order.splice(i, 1); }
            A.emit('keys:changed', action);
        },
        get: function (action) { return binds[action] || ''; },
        set: function (action, combo) {
            if (!defs[action]) { return false; }
            var next = String(combo || '').toUpperCase();
            /* the boot echo replays the stored map, never write it back */
            if (binds[action] === next) { return true; }
            binds[action] = next;
            saveBinds();
            A.emit('keys:changed', action);
            return true;
        },
        reset: function (action) {
            if (!defs[action]) { return; }
            binds[action] = comboFromDef(defs[action]);
            saveBinds();
            A.emit('keys:changed', action);
        },
        resetAll: function () {
            order.forEach(function (a) { binds[a] = comboFromDef(defs[a]); });
            saveBinds();
            A.emit('keys:changed', null);
        },
        list: function () {
            return order.map(function (a) {
                return {
                    action: a, key: binds[a], label: defs[a].label || a,
                    group: defs[a].group || 'General', cam: defs[a].cam || null,
                    def: comboFromDef(defs[a])
                };
            });
        },
        label: function (k) { return String(k || '').toUpperCase(); },
        /* Arms a one-shot capture used by the settings dialog. */
        capture: function (cb) {
            captureCb = cb;
            A.keys.armed = true;
            A.keys.releaseAll();
            if (A.refreshTyping) { A.refreshTyping(); }
        },
        cancelCapture: function () {
            captureCb = null;
            A.keys.armed = false;
            if (A.refreshTyping) { A.refreshTyping(); }
        },
        armed: false,
        pressed: pressed,
        releaseAll: function () {
            Object.keys(pressed).forEach(function (act) {
                if (!pressed[act]) { return; }
                pressed[act] = false;
                camSeq += 1;
                A.send('mb:key', { act: act, down: false, seq: camSeq });
            });
        },
        /* Which registered actions map to a raw key event. */
        match: function (e) {
            var combo = comboOf(e), hit = [];
            for (var i = 0; i < order.length; i++) {
                if (binds[order[i]] === combo) { hit.push(order[i]); }
            }
            return hit;
        }
    };

    function camActionFor(e) {
        var k = keyName(e);
        for (var i = 0; i < order.length; i++) {
            var a = order[i];
            if (!defs[a].cam) { continue; }
            var combo = binds[a];
            /* camera keys ignore modifiers so SHIFT+W still flies forward */
            if (combo === k || combo.split('+').pop() === k) { return defs[a].cam; }
        }
        return null;
    }

    function onKeyDown(e) {
        if (captureCb) {
            var k = keyName(e);
            if (k !== 'CTRL' && k !== 'SHIFT' && k !== 'ALT' && k !== 'META') {
                var cb = captureCb;
                captureCb = null; A.keys.armed = false;
                if (A.refreshTyping) { A.refreshTyping(); }
                cb(k === 'ESC' ? null : comboOf(e));
            }
            e.preventDefault();
            e.stopPropagation();
            return;
        }

        if (isTypingTarget(e.target)) { return; }

        var cam = camActionFor(e);
        if (cam) {
            if (!pressed[cam]) {
                pressed[cam] = true;
                camSeq += 1;
                A.send('mb:key', { act: cam, down: true, seq: camSeq });
            }
            e.preventDefault();
            return;
        }

        if (e.repeat) { return; }
        var hits = A.keys.match(e);
        for (var i = 0; i < hits.length; i++) {
            var d = defs[hits[i]];
            if (!d || typeof d.run !== 'function') { continue; }
            if (d.when && !d.when()) { continue; }
            e.preventDefault();
            e.stopPropagation();
            try { d.run(e); } catch (err) { console.error('[mb2] bind "' + hits[i] + '"', err); }
            return;   /* first match wins, never double-fire a combo */
        }
    }

    function onKeyUp(e) {
        if (captureCb) { e.preventDefault(); return; }
        var cam = camActionFor(e);
        if (cam && pressed[cam]) {
            pressed[cam] = false;
            camSeq += 1;
            A.send('mb:key', { act: cam, down: false, seq: camSeq });
            e.preventDefault();
        }
    }

    /* ==========================================================
       13c. FLY MODE

       A plain noclip on top of the workstation: the mouse steers the
       camera all the time and the pointer disappears, so getting
       somewhere costs nothing but the keys. Holding RMB still works
       exactly as before, this is the hands-free version of it.

       The panels stay on screen but go quiet and untouchable, because
       without a pointer there is nothing to click them with. The aim
       point becomes the crosshair in the middle, which is what every
       tool then raycasts down.
       ========================================================== */

    var flyOn = false;

    var FLY_CSS = [
        /* Every chrome element carries .ui, so one rule covers the whole
           workstation and nothing has to be listed by hand. #hud is not .ui
           and stays exactly as it is, which is the point: the world keeps its
           reticle and its chips while the panels step back.
           ⚠ !important is load-bearing: the open drawer is styled by
           `#drawer.open{opacity:1;pointer-events:auto}`, and an ID selector
           outranks any class rule, so without it the prop library sat at
           full colour while everything else dimmed. */
        'body.mb-fly .ui{opacity:.32 !important;pointer-events:none !important}',
        '.ui{transition:opacity 120ms linear}',

        /* The reticle already exists and is already the aim point. Flying
           only makes it read at a glance. */
        'body.mb-fly #hud-cross{transform:scale(1.8);box-shadow:0 0 0 1px rgba(0,0,0,.7),'
            + '0 0 10px 2px var(--brand-a40)}',
        '#hud-cross{transition:transform 120ms var(--ease,ease)}',

        /* Clear of the status bar rather than on top of it: at bottom:26px the
           pill sat across the footer, measured 751..782 against a status bar
           at 776..808. */
        '.mb-flytag{position:fixed;left:50%;bottom:calc(var(--status-h,32px) + 16px);',
        'z-index:95;transform:translateX(-50%);',
        'display:none;align-items:center;gap:9px;padding:7px 13px;border-radius:999px;',
        'background:rgba(10,10,12,.86);border:1px solid var(--brand,#1F5EFF);',
        'box-shadow:0 6px 20px rgba(0,0,0,.5);font-family:var(--mono);font-size:11px;',
        'letter-spacing:.07em;color:#fff;pointer-events:none;white-space:nowrap}',
        'body.mb-fly .mb-flytag{display:flex}',
        '.mb-flytag b{color:var(--brand-300,#8FB0FF);font-weight:400}'
    ].join('');

    function flyChrome() {
        if (document.getElementById('mb2-fly-css')) { return; }
        var style = document.createElement('style');
        style.id = 'mb2-fly-css';
        style.textContent = FLY_CSS;
        (document.head || document.documentElement).appendChild(style);

        var tag = document.createElement('div');
        tag.className = 'mb-flytag';
        tag.innerHTML = 'FLY MODE &nbsp;<b>WASD</b> move &nbsp;<b>E/Q</b> up/down '
            + '&nbsp;<b>SHIFT</b> faster &nbsp;<b>Z or ESC</b> back to the cursor';
        (A.$('#overlays') || document.body).appendChild(tag);
    }

    /* Lua owns the state, this only paints it: SetNuiFocus is what actually
       takes the pointer away, so the class must follow that call rather than
       predict it. */
    A.on('flycam', function (d) {
        flyOn = !!(d && d.on);
        flyChrome();
        document.body.classList.toggle('mb-fly', flyOn);
    });

    /* Closing resets focus in Lua without going through SetFly, so the paint
       has to be cleared here or the chrome reopens dimmed and inert. */
    A.on('close', function () {
        flyOn = false;
        document.body.classList.remove('mb-fly');
    });

    A.flying = function () { return flyOn; };
    A.setFly = function (on) {
        /* A field still holding focus would eat every key the moment the
           pointer is gone, with no way to click out of it. */
        if (on && isTypingTarget(document.activeElement)) {
            try { document.activeElement.blur(); } catch (e) { }
        }
        A.send('mb:fly', { on: !!on });
    };

    /* Default camera bindings, every other bind is registered by shell.js. */
    function registerCameraKeys() {
        /* A command rather than a bare bind: the registry gives it the Z key,
           a row in the palette and a name the assistant can invoke. */
        A.commands.add({
            id: 'view.fly', label: 'Fly mode: mouse look, no cursor',
            group: 'View', icon: 'camera', keys: 'Z',
            hint: 'Steer with the mouse, no button held. ESC or Z to come back',
            run: function () { A.setFly(!flyOn); }
        });
        /* ESC also leaves fly mode, but NOT from here: shell.js owns ESC on a
           capture listener that stops propagation, so a bind registered here
           would never be reached. It is the first layer its onEscape peels. */

        var cams = [
            ['cam.fwd', 'W', 'Fly forward', 'fwd'],
            ['cam.back', 'S', 'Fly back', 'back'],
            ['cam.left', 'A', 'Fly left', 'left'],
            ['cam.right', 'D', 'Fly right', 'right'],
            ['cam.up', 'E', 'Fly up', 'up'],
            ['cam.down', 'Q', 'Fly down', 'down'],
            ['cam.fast', 'SHIFT', 'Boost speed', 'fast'],
            ['cam.slow', 'CTRL', 'Precision speed', 'slow']
        ];
        cams.forEach(function (c) {
            A.keys.register(c[0], { def: c[1], label: c[2], group: 'Camera', cam: c[3] });
        });
    }

    /* ==========================================================
       10. COMMAND REGISTRY (palette)
       ========================================================== */

    var commands = [];
    var cmdById = Object.create(null);

    A.commands = {
        list: commands,
        add: function (c) {
            if (!c || !c.id) { return null; }
            if (cmdById[c.id]) { A.commands.remove(c.id); }
            var cmd = {
                id: c.id, label: c.label || c.id, group: c.group || 'General',
                keys: c.keys || '', icon: c.icon || 'command', run: c.run,
                when: c.when || null, hint: c.hint || ''
            };
            commands.push(cmd);
            cmdById[c.id] = cmd;
            /* A command may own its shortcut; the registry keeps it rebindable. */
            if (cmd.keys && c.bind !== false && !defs['cmd:' + cmd.id]) {
                var parts = String(cmd.keys).toUpperCase().split('+');
                var key = parts.pop();
                A.keys.register('cmd:' + cmd.id, {
                    def: key,
                    ctrl: parts.indexOf('CTRL') >= 0,
                    alt: parts.indexOf('ALT') >= 0,
                    shift: parts.indexOf('SHIFT') >= 0,
                    label: cmd.label, group: cmd.group, when: cmd.when,
                    run: function () { A.commands.run(cmd.id); }
                });
            }
            A.emit('commands:changed', cmd);
            return cmd;
        },
        remove: function (id) {
            var c = cmdById[id];
            if (!c) { return; }
            commands.splice(commands.indexOf(c), 1);
            delete cmdById[id];
            A.keys.unregister('cmd:' + id);
            A.emit('commands:changed', null);
        },
        get: function (id) { return cmdById[id] || null; },
        run: function (id) {
            var c = cmdById[id];
            if (!c || typeof c.run !== 'function') { return false; }
            if (c.when && !c.when()) { return false; }
            try { c.run(); } catch (e) { console.error('[mb2] command "' + id + '"', e); }
            return true;
        },
        search: function (q) {
            var out = [];
            commands.forEach(function (c) {
                if (c.when && !c.when()) { return; }
                var s = Math.max(A.fuzzy(q, c.label), A.fuzzy(q, c.group + ' ' + c.label));
                if (s >= 0) { out.push({ cmd: c, score: s }); }
            });
            out.sort(function (a, b) { return b.score - a.score; });
            return out.map(function (r) { return r.cmd; });
        },
        keyOf: function (id) { return A.keys.get('cmd:' + id) || (cmdById[id] ? cmdById[id].keys : ''); }
    };

    /* ==========================================================
       11. TOASTS + MODALS  (window.alert/confirm/prompt are dead in CEF)
       ========================================================== */

    var TOAST_ICON = { info: 'info', success: 'check', error: 'warn', warn: 'warn' };

    A.toast = function (msg, kind, ms) {
        var host = A.$('#toasts');
        if (!host) { return null; }
        kind = kind || 'info';
        var life = ms || (kind === 'error' ? 5200 : 3200);
        var node = A.el('div', { cls: 'toast ' + kind }, [
            A.el('span', { cls: 'toast-i', html: A.icon(TOAST_ICON[kind] || 'info', 14) }),
            A.el('span', { cls: 'toast-t', text: String(msg) })
        ]);
        host.appendChild(node);
        while (host.children.length > 5) { host.removeChild(host.firstChild); }

        var timer = setTimeout(kill, life);
        function kill() {
            clearTimeout(timer);
            node.classList.add('out');
            setTimeout(function () { if (node.parentNode) { node.parentNode.removeChild(node); } }, 180);
        }
        node.addEventListener('click', kill);
        return node;
    };

    var modalStack = [];

    A.modal = function (o) {
        o = o || {};
        var root = A.$('#modal-root');
        if (!root) { return { el: null, close: function () { } }; }
        /* A modal with no pointer to answer it is a trap, so anything that
           opens one hands the cursor back first. */
        if (flyOn) { A.setFly(false); }
        var prevFocus = document.activeElement;
        var resolved = false;

        var closeBtn = A.el('button', {
            cls: 'modal-x', attrs: { type: 'button', 'aria-label': 'Close' },
            title: 'Close  ESC',
            html: A.icon('x', 14)
        });
        var head = A.el('div', { cls: 'modal-h' }, [
            A.el('span', { cls: 'modal-t u-disp', text: o.title || '' }),
            closeBtn
        ]);
        var body = A.el('div', { cls: 'modal-b' }, o.body || null);
        var foot = A.el('div', { cls: 'modal-f' });
        var card = A.el('div', {
            cls: 'modal' + (o.wide ? ' wide' : '') + (o.cls ? ' ' + o.cls : ''),
            attrs: { role: 'dialog', 'aria-modal': 'true' }
        }, [head, body, foot]);
        var wrap = A.el('div', { cls: 'mw' }, [card]);

        function close(value) {
            if (resolved) { return; }
            resolved = true;
            var i = modalStack.indexOf(api);
            if (i >= 0) { modalStack.splice(i, 1); }
            document.removeEventListener('keydown', onKey, true);
            if (wrap.parentNode) { wrap.parentNode.removeChild(wrap); }
            if (prevFocus && prevFocus.focus) { try { prevFocus.focus(); } catch (e) { /* gone */ } }
            if (o.onClose) { o.onClose(value); }
            A.emit('modal:close', { id: o.id || null, value: value });
        }

        function onKey(e) {
            if (modalStack[modalStack.length - 1] !== api) { return; }
            if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); close(o.escValue); }
            else if (e.key === 'Enter' && !isTypingTarget(e.target) && o.onEnter) {
                e.preventDefault(); e.stopPropagation(); o.onEnter(close);
            } else { e.stopPropagation(); }
        }

        (o.actions || []).forEach(function (a) {
            foot.appendChild(A.btn({
                label: a.label, icon: a.icon, kind: a.kind || 'ghost',
                onClick: function () { if (a.run) { a.run(close); } else { close(a.value); } }
            }));
        });
        if (!foot.children.length) { foot.classList.add('u-hidden'); }

        closeBtn.addEventListener('click', function () { close(o.escValue); });
        wrap.addEventListener('mousedown', function (e) {
            if (e.target === wrap && o.dismiss !== false) { close(o.escValue); }
        });
        document.addEventListener('keydown', onKey, true);

        root.appendChild(wrap);
        var api = { el: wrap, card: card, body: body, foot: foot, close: close };
        modalStack.push(api);

        var focusTarget = o.focus || A.$('input,textarea,button', card);
        if (focusTarget && focusTarget.focus) { setTimeout(function () { focusTarget.focus(); }, 20); }
        return api;
    };

    A.confirm = function (title, text) {
        return new Promise(function (resolve) {
            var done = false;
            function finish(v) { if (!done) { done = true; resolve(!!v); } }
            var m = A.modal({
                title: title || 'Are you sure?',
                cls: 'modal-ask',
                escValue: false,
                body: A.el('p', { cls: 'modal-txt', text: text || '' }),
                actions: [
                    { label: 'Cancel', kind: 'quiet', run: function (close) { close(false); } },
                    { label: 'Confirm', kind: 'primary', run: function (close) { close(true); } }
                ],
                onEnter: function (close) { close(true); },
                onClose: finish
            });
            if (!m.el) { finish(false); }
        });
    };

    A.prompt = function (title, placeholder, value) {
        return new Promise(function (resolve) {
            var done = false;
            function finish(v) { if (!done) { done = true; resolve(v === undefined ? null : v); } }
            var input = A.el('input', {
                cls: 'modal-in',
                attrs: { type: 'text', spellcheck: 'false', autocomplete: 'off', placeholder: placeholder || '' }
            });
            input.value = value === undefined || value === null ? '' : String(value);
            input.addEventListener('keydown', function (e) {
                if (e.key === 'Enter') { e.preventDefault(); m.close(input.value.trim() || null); }
                e.stopPropagation();
            });
            var m = A.modal({
                title: title || 'Enter a value',
                cls: 'modal-ask',
                escValue: null,
                focus: input,
                body: input,
                actions: [
                    { label: 'Cancel', kind: 'quiet', run: function (close) { close(null); } },
                    { label: 'OK', kind: 'primary', run: function (close) { close(input.value.trim() || null); } }
                ],
                onClose: finish
            });
            if (!m.el) { finish(null); }
            setTimeout(function () { input.select(); }, 30);
        });
    };

    A.closeModals = function () {
        modalStack.slice().reverse().forEach(function (m) { m.close(); });
    };
    A.modalOpen = function () { return modalStack.length > 0; };

    /* ==========================================================
       12. THEME
       ========================================================== */

    function hexToHsl(hex) {
        var rgb = hexToRgb(hex) || [12, 14, 12];
        var r = rgb[0] / 255, g = rgb[1] / 255, b = rgb[2] / 255;
        var mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn;
        var h = 0, s = 0, l = (mx + mn) / 2;
        if (d > 0) {
            s = d / (1 - Math.abs(2 * l - 1));
            if (mx === r) { h = ((g - b) / d) % 6; }
            else if (mx === g) { h = (b - r) / d + 2; }
            else { h = (r - g) / d + 4; }
            h *= 60;
            if (h < 0) { h += 360; }
        }
        return [h, s, l];
    }

    function hslToRgb(h, s, l) {
        h = ((h % 360) + 360) % 360;
        var c = (1 - Math.abs(2 * l - 1)) * s, x = c * (1 - Math.abs((h / 60) % 2 - 1)), m = l - c / 2, p;
        if (h < 60) { p = [c, x, 0]; }
        else if (h < 120) { p = [x, c, 0]; }
        else if (h < 180) { p = [0, c, x]; }
        else if (h < 240) { p = [0, x, c]; }
        else if (h < 300) { p = [x, 0, c]; }
        else { p = [c, 0, x]; }
        return [Math.round((p[0] + m) * 255), Math.round((p[1] + m) * 255), Math.round((p[2] + m) * 255)];
    }

    /* Lightness targets reproduce the Apex neutral stack exactly when the
       surface tint is the stock #0A0A0B: surfaces #0A0A0B → #38383C and
       lines #1F1F21 → #4D4D52. */
    var SURFACE_L = [0.041, 0.075, 0.104, 0.141, 0.169, 0.227];
    var LINE_L = [0.125, 0.169, 0.227, 0.312];

    A.applyTheme = function (settings) {
        settings = settings || {};
        var root = document.documentElement;
        var set = function (k, v) { root.style.setProperty(k, v); };

        if (settings.accent) {
            var acc = hexToRgb(settings.accent);
            if (acc) {
                var triplet = acc.join(' ');
                set('--brand', rgbToHex(acc));
                set('--brand-rgb', triplet);
                /* the ink rule: dark text on bright accents, white on deep ones */
                set('--brand-ink', luminance(acc) > 0.55 ? '#0A0A0B' : '#FFFFFF');
                set('--brand-500', rgbToHex(acc));
                if (rgbToHex(acc).toUpperCase() === '#1F5EFF') {
                    /* stock Apex blue: the canonical ramp, verbatim */
                    set('--brand-600', '#0048F0');
                    set('--brand-400', '#5C7AFF');
                    set('--brand-300', '#859BFF');
                } else {
                    set('--brand-600', rgbToHex([
                        Math.round(acc[0] * 0.72), Math.round(acc[1] * 0.72), Math.round(acc[2] * 0.86)
                    ]));
                    set('--brand-400', rgbToHex([
                        Math.min(255, Math.round(acc[0] + (255 - acc[0]) * 0.24)),
                        Math.min(255, Math.round(acc[1] + (255 - acc[1]) * 0.24)),
                        Math.min(255, Math.round(acc[2] + (255 - acc[2]) * 0.24))
                    ]));
                    set('--brand-300', rgbToHex([
                        Math.min(255, Math.round(acc[0] + (255 - acc[0]) * 0.42)),
                        Math.min(255, Math.round(acc[1] + (255 - acc[1]) * 0.42)),
                        Math.min(255, Math.round(acc[2] + (255 - acc[2]) * 0.42))
                    ]));
                }
                set('--brand-a06', 'rgba(' + acc.join(',') + ',.06)');
                set('--brand-a10', 'rgba(' + acc.join(',') + ',.10)');
                set('--brand-a15', 'rgba(' + acc.join(',') + ',.15)');
                set('--brand-a25', 'rgba(' + acc.join(',') + ',.25)');
                set('--brand-a40', 'rgba(' + acc.join(',') + ',.40)');
            }
        }

        if (settings.surface) {
            var surfHex = (hexToRgb(settings.surface) ? rgbToHex(hexToRgb(settings.surface)) : '').toUpperCase();
            if (surfHex === '#0A0A0B') {
                /* stock neutrals: the canonical unhued stack, verbatim */
                [['#0A0A0B', '10 10 11'], ['#131314', '19 19 20'], ['#1A1A1B', '26 26 27'],
                 ['#232325', '35 35 37'], ['#2A2A2D', '42 42 45'], ['#38383C', '56 56 60']
                ].forEach(function (s, i) {
                    set('--surface-' + i, s[0]);
                    set('--surface-' + i + '-rgb', s[1]);
                });
                ['#1F1F21', '#2A2A2D', '#38383C', '#4D4D52'].forEach(function (hex, i) {
                    set('--line-' + (i + 1), hex);
                });
            } else {
                var hsl = hexToHsl(settings.surface);
                var hue = hsl[0], sat = clamp(hsl[1], 0, 0.22);
                SURFACE_L.forEach(function (l, i) {
                    var rgb = hslToRgb(hue, sat, l);
                    set('--surface-' + i, rgbToHex(rgb));
                    set('--surface-' + i + '-rgb', rgb.join(' '));
                });
                LINE_L.forEach(function (l, i) {
                    set('--line-' + (i + 1), rgbToHex(hslToRgb(hue, clamp(sat * 0.8, 0, 0.18), l)));
                });
            }
        }

        if (settings.radius !== undefined && settings.radius !== null) {
            /* One knob, five stops: the stock 8 reproduces the token scale
               4 / 6 / 8 / 10 / 14 exactly; 0 goes fully sharp. */
            var r = clamp(Number(settings.radius) || 0, 0, 14);
            set('--r-0', '0');
            set('--r-1', Math.round(r * 0.5) + 'px');
            set('--r-2', Math.round(r * 0.75) + 'px');
            set('--r-3', Math.round(r) + 'px');
            set('--r-4', (r > 0 ? Math.round(r) + 2 : 0) + 'px');
            set('--r-5', (r > 0 ? Math.round(r) + 6 : 0) + 'px');
        }

        if (settings.alpha !== undefined && settings.alpha !== null) {
            set('--panel-alpha', String(clamp(Number(settings.alpha) || 0, 0.35, 1)));
        }

        if (settings.notch !== undefined && settings.notch !== null) {
            set('--notch', clamp(Number(settings.notch) || 0, 0, 18) + 'px');
        }

        A.state.settings = Object.assign({}, A.state.settings, settings);
        A.emit('theme:applied', settings);
    };

    /* Lua pushes the persisted KVP theme right after boot. */
    A.on('theme', function (d) { if (d && d.settings) { A.applyTheme(d.settings); } });

    /* ==========================================================
       13. WORLD CURSOR FORWARDING  (#capture)
       ========================================================== */

    A.mods = { ctrl: false, shift: false, alt: false };

    function readMods(e) {
        A.mods.ctrl = !!e.ctrlKey;
        A.mods.shift = !!e.shiftKey;
        A.mods.alt = !!e.altKey;
        return A.mods;
    }

    function norm(e) {
        var w = window.innerWidth || 1, h = window.innerHeight || 1;
        return { x: clamp(e.clientX / w, 0, 1), y: clamp(e.clientY / h, 0, 1) };
    }

    /* The cursor stream is the busiest sender in the product (~60/s while
       the mouse moves) and it is IDEMPOTENT: only the latest position
       matters. So it never stacks fetches — while one is still unanswered
       the newest position waits in `queued` and goes out the moment the
       answer lands. Without this, any Lua stall (loading screen, a heavy
       export, a long frame) piled up hundreds of pending cursor fetches
       that then had to drain BEFORE the click events queued behind them,
       which players experienced as "I click and the prop does not place". */
    var cursorBusy = false;
    var cursorQueued = null;
    function pumpCursor(p) {
        cursorBusy = true;
        A.send('mb:cursor', p).then(function () {
            cursorBusy = false;
            if (cursorQueued) {
                var next = cursorQueued;
                cursorQueued = null;
                pumpCursor(next);
            }
        });
    }
    var sendCursor = A.throttle(function (p) {
        if (cursorBusy) { cursorQueued = p; return; }
        pumpCursor(p);
    }, 16);

    /* Set by whichever tool wants a bare left-drag to draw the selection box
       (see wireCapture below). tools.js flips it in build(). */
    A.dragSelect = false;

    function wireCapture() {
        var cap = A.$('#capture');
        var marquee = A.$('#marquee');
        if (!cap) { return; }

        var down = { active: false, button: -1, t: 0, px: 0, py: 0 };
        var marq = null;

        cap.addEventListener('mousemove', function (e) {
            readMods(e);
            /* Recovery for a drag whose mouseup went missing: moves with
               nothing held free the chrome again.
               ⚠ For the LOOK this needs THREE consecutive such moves, not
               one: a single mis-reported e.buttons mid-drag (CEF does this
               around odd event batches) must not stop the camera, but a
               genuinely lost mouseup still must not leave the look stuck. */
            if (e.buttons === 0) {
                if (lookOn) {
                    lookStrikes += 1;
                    if (lookStrikes >= 3) { setLook(false); }
                } else {
                    if (down.active) { down.active = false; down.button = -1; }
                    setDragging(false);
                }
            } else if (lookOn) {
                lookStrikes = 0;
            }
            var p = norm(e);
            A.state.screen = { x: p.x, y: p.y, px: e.clientX, py: e.clientY };
            /* While the look is on the cursor is being warped to the centre
               every frame; feeding those synthetic positions to the tools
               would drag the aim point to the middle of the screen. */
            if (!lookOn) { sendCursor(p); }
            if (marq) {
                marq.x1 = e.clientX; marq.y1 = e.clientY;
                paintMarquee();
            }
        });

        function paintMarquee() {
            if (!marquee || !marq) { return; }
            var x = Math.min(marq.x0, marq.x1), y = Math.min(marq.y0, marq.y1);
            var w = Math.abs(marq.x1 - marq.x0), h = Math.abs(marq.y1 - marq.y0);
            marquee.style.left = x + 'px';
            marquee.style.top = y + 'px';
            marquee.style.width = w + 'px';
            marquee.style.height = h + 'px';
            marquee.classList.add('on');
        }
        function endMarquee(e) {
            if (!marq) { return; }
            var w = window.innerWidth || 1, h = window.innerHeight || 1;
            var dragged = Math.abs(marq.x1 - marq.x0) > 4 || Math.abs(marq.y1 - marq.y0) > 4;
            if (marquee) { marquee.classList.remove('on'); }
            if (dragged) {
                A.send('mb:marquee', {
                    x0: clamp(Math.min(marq.x0, marq.x1) / w, 0, 1),
                    y0: clamp(Math.min(marq.y0, marq.y1) / h, 0, 1),
                    x1: clamp(Math.max(marq.x0, marq.x1) / w, 0, 1),
                    y1: clamp(Math.max(marq.y0, marq.y1) / h, 0, 1),
                    mode: (e && e.ctrlKey) ? 'add' : 'set'
                });
            }
            marq = null;
        }

        /* ── a drag outlives the thing it started on ──────────────
           Every pointer handler here lives on #capture, which sits BEHIND the
           chrome. So a drag that began on the world stopped the moment the
           pointer crossed a panel: no more mousemove, the gizmo froze halfway,
           the rubber band stopped growing, the camera stopped turning.

           While a drag is running the chrome stops taking the pointer, so the
           events keep falling through to #capture and the drag finishes where
           the hand actually went. The condition is deliberately "started on
           the world", not "is over the world": pressing a button on a panel
           must still press that button.

           ⚠ It must never latch. A class left on would leave the whole
           interface unclickable, so it comes off on mouseup, on blur, and on
           the first move that reports no button held. */
        function setDragging(on) {
            document.body.classList.toggle('mb-drag', !!on);
        }

        /* ── who is allowed to hear the keyboard ──────────────────
           The game only needs the MOUSE from us: freelook deltas while the
           right button is held. The movement keys never came from the game,
           they are read here and posted as mb:key. So the right button is
           what turns game input on, and letting go turns it off again, which
           is what stops T opening the chat and F2 the inventory. */
        /* ⚠ THE GESTURE NEVER TOUCHES FOCUS, AND THAT IS THE WHOLE FIX.

           Every previous version ended up hiding the pointer with
           SetNuiFocus mid-press, and that was the killer all along: pulling
           the mouse out from under CEF in the middle of a held button makes
           CEF conclude the button was released, the synthetic mouseup landed
           here, and this handler obediently ended the look. In game that
           read as "the right button only holds for a moment or a short
           drag", because the death arrived shortly after the press.

           The unlimited travel now comes from the OTHER end: the cursor
           STAYS, and Lua re-parks it every frame while the look is on
           (SetCursorLocation, bottom-right corner, where the game-drawn
           arrow hangs off the screen and is not seen). The mouse can never
           run out of travel; CEF keeps the button state it always had; the
           real mouseup arrives here like any other, and it is the one and
           only thing that ends the gesture. No focus flips, no timeouts,
           no engine button reads. On release Lua puts the cursor back where
           the button went down. */
        var lookOn = false;
        var lookStrikes = 0;         /* consecutive moves reporting no buttons */

        function setLook(on) {
            on = !!on;
            if (on === lookOn) { return; }
            lookOn = on;
            lookStrikes = 0;
            document.body.classList.toggle('mb-look', on);
            A.send('mb:look', { on: on });
        }

        A.looking = function () { return lookOn; };

        /* Every way a drag can end without a mouseup landing on us. */
        window.addEventListener('blur', function () { setLook(false); setDragging(false); });
        document.addEventListener('visibilitychange', function () {
            if (document.hidden) { setLook(false); setDragging(false); }
        });

        cap.addEventListener('mousedown', function (e) {
            readMods(e);
            var p = norm(e);
            down.active = true; down.button = e.button; down.t = Date.now();
            down.px = e.clientX; down.py = e.clientY;
            if (e.button === 2) { setLook(true); }
            setDragging(true);

            /* SHIFT always draws the box. A tool may also ask for it on a BARE
               drag, that is what the AREA tool is: a Windows-style rubber band
               and nothing else, so holding a modifier to get it would be daft. */
            if (e.button === 0 && (e.shiftKey || A.dragSelect === true)) {
                marq = { x0: e.clientX, y0: e.clientY, x1: e.clientX, y1: e.clientY };
                paintMarquee();
            }
            A.send('mb:down', {
                x: p.x, y: p.y, px: e.clientX, py: e.clientY, button: e.button,
                ctrl: !!e.ctrlKey, shift: !!e.shiftKey, alt: !!e.altKey
            });
            e.preventDefault();
        });

        window.addEventListener('mouseup', function (e) {
            if (e.button === 2) { setLook(false); }
            setDragging(false);
            if (!down.active) { return; }
            readMods(e);
            var p = norm(e);
            var moved = Math.abs(e.clientX - down.px) > 4 || Math.abs(e.clientY - down.py) > 4;
            endMarquee(e);
            A.send('mb:up', { x: p.x, y: p.y, button: e.button });
            /* A right CLICK opens the context menu; a right DRAG is a camera
               look. The distinction still works under the warp because Lua
               only starts recentring once the mouse has actually travelled:
               a genuine click leaves the cursor where it was pressed, so
               `moved` stays false; any real look yanks it to the centre and
               `moved` reads true, which is exactly the split wanted. */
            if (e.button === 2 && !moved && Date.now() - down.t < 600) {
                A.send('mb:context', { x: p.x, y: p.y, px: e.clientX, py: e.clientY });
            }
            down.active = false;
            down.button = -1;
        });

        cap.addEventListener('wheel', function (e) {
            readMods(e);
            A.send('mb:wheel', {
                delta: e.deltaY < 0 ? 1 : -1,
                ctrl: !!e.ctrlKey, shift: !!e.shiftKey, alt: !!e.altKey
            });
            e.preventDefault();
        }, { passive: false });

        cap.addEventListener('dragstart', function (e) { e.preventDefault(); });
    }

    document.addEventListener('contextmenu', function (e) { e.preventDefault(); });

    window.addEventListener('blur', function () {
        A.keys.releaseAll();
        A.mods.ctrl = A.mods.shift = A.mods.alt = false;
    });

    /* ==========================================================
       14. BOOT
       ========================================================== */

    /* ==========================================================
       13b. TYPING GUARD

       ⚠ THE EDITOR RUNS WITH SetNuiFocusKeepInput(true).
       It has to: the freecam is driven by W/A/S/D read as real game
       input, so the game keeps receiving the keyboard the whole time the
       editor is open. The consequence is that ANY text field in this UI
       is also typing into GTA, which is why writing in the assistant
       opened the chat on "t", opened an inventory on "F2", and generally
       set the server's keybinds off one letter at a time.

       The editor's own shortcuts were never the problem (onKeyDown bails
       on a typing target); the GAME was. So while a field has focus, Lua
       drops keep-input and the game hears nothing. Blur gives it back.
       ========================================================== */

    var typingNow = false;

    /* Two things must deafen the game, not one: a focused text field, and an
       armed key capture in settings (binding a shortcut to T would otherwise
       open the game chat while you bind it). */
    function typingWanted() {
        return isTypingTarget(document.activeElement) || A.keys.armed === true;
    }

    function setTyping(on) {
        on = !!on;
        if (on === typingNow) { return; }
        typingNow = on;
        /* A key held at the moment focus moves would otherwise stay latched
           in Lua forever: the keyup lands in the input, not on the world. */
        if (on) { A.keys.releaseAll(); }
        /* Typing with no pointer means no way to click out of the field. */
        if (on && flyOn) { A.setFly(false); }
        A.send('mb:typing', { on: on });
    }

    /* Deferred by a tick because focusout fires BEFORE the next focusin:
       tabbing between two fields must not hand the keyboard back in between. */
    function refreshTyping() {
        setTimeout(function () { setTyping(typingWanted()); }, 0);
    }

    A.typing = function () { return typingNow; };
    A.refreshTyping = refreshTyping;

    function wireTypingGuard() {
        document.addEventListener('focusin', function (e) {
            if (isTypingTarget(e.target)) { setTyping(true); }
        }, true);
        document.addEventListener('focusout', refreshTyping, true);
        /* Closing the editor mid-sentence must not leave the game deaf. */
        A.on('close', function () { setTyping(false); });
    }

    function boot() {
        paintMode();
        registerCameraKeys();
        wireCapture();
        wireTypingGuard();
        document.addEventListener('keydown', onKeyDown, false);
        document.addEventListener('keyup', onKeyUp, false);
        A.ready = true;
        A.emit('core:ready', null);
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', boot);
    } else {
        boot();
    }

}(window, document));

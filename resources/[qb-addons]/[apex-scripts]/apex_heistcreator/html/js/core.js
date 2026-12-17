/* ============================================================
   APEX HEIST CREATOR v1, core.js
   Global `A`: NUI bridge, event bus, DOM helpers, icon set,
   form controls, key registry, command registry, modals,
   theming, world-cursor forwarding and the blueprint helpers.
   Every other module builds on this file and only on this file.
   Same grammar as apex_mapbuilder/html/js/core.js: same names,
   same classes, so the two products read as one family.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = {};
    window.A = A;
    /* Fallback only. The real number comes from the `open` payload. */
    A.version = '1.0.0';
    A.tag = '[hc]';

    /* ==========================================================
       1. NUI BRIDGE
       ========================================================== */

    var RES = (typeof window.GetParentResourceName === 'function')
        ? window.GetParentResourceName() : 'apex_heistcreator';
    A.res = RES;
    A.dev = typeof window.GetParentResourceName !== 'function';

    /* Resolves with the parsed body, or null on any failure, never rejects,
       so a missing Lua callback can never break a UI interaction.
       A RegisterNUICallback that never answers leaves the fetch pending
       forever, so a give-up race turns "no answer" into the same null every
       other failure produces. The give-up timer is CANCELLED the moment the
       answer lands: only a fetch still unanswered when it fires is a real
       timeout (the cursor stream sends dozens of times a second, a timer
       left running would print a wall of bogus timeouts 20 s later). */
    var SEND_TIMEOUT = 20000;
    var noAnswerLast = {};

    A.send = function (name, data) {
        var body;
        try { body = JSON.stringify(data === undefined ? {} : data); }
        catch (e) { body = '{}'; }

        if (A.dev) {
            /* browser preview: the dev harness in app.js answers a few */
            var fake = A.devAnswer ? A.devAnswer(name, data) : null;
            return Promise.resolve(fake === undefined ? null : fake);
        }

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
                var now = Date.now();
                if (!noAnswerLast[name] || now - noAnswerLast[name] > 5000) {
                    noAnswerLast[name] = now;
                    console.error(A.tag + ' no answer from Lua callback "' + name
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
                try { l[i](data, ev); } catch (e) { console.error(A.tag + ' handler "' + ev + '"', e); }
            }
        }
        var star = bus['*'];
        if (star) {
            star = star.slice();
            for (i = 0; i < star.length; i++) {
                try { star[i](data, ev); } catch (e) { console.error(A.tag + ' handler "*"', e); }
            }
        }
    };

    A.state = {
        open: false,
        mode: 'creator',            /* creator | admin */
        section: 'overview',
        config: {},
        items: {},                  /* name -> label */
        heists: [],
        templates: [],
        draft: null,                /* the blueprint as Lua sees it */
        selected: '',
        dirty: false,
        placing: { active: false, what: '', stageId: '', index: 0 },
        camera: { free: false },
        cursor: { x: 0, y: 0, z: 0, dist: 0, hit: false, model: '', sx: 0, sy: 0 },
        hover: { stageId: '', kind: '' },
        screen: { x: 0.5, y: 0.5, px: 0, py: 0 },
        admin: null,
        aiScan: null,
        settings: {},
        locale: {},
        playerPos: { x: 0, y: 0, z: 0 },
        version: '1.0.0'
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
       ENGLISH IS THE KEY. The dictionary maps the English string written
       in the code to its translation. The lookup lives in A.el, so hooking
       it translates the whole UI. Genuine user data passes `raw: true`.
       Lua owns the dictionary and pushes it in `open` and `locale`.
       ========================================================== */

    var dict = {};
    var langCode = 'en';
    var langList = ['en'];
    var langOwn = false;
    var langDefault = 'en';

    A.t = function (s) {
        if (typeof s !== 'string' || s === '') { return s; }
        var hit = dict[s];
        return (typeof hit === 'string' && hit !== '') ? hit : s;
    };

    /* Translate a caption that carries VALUES: the key is the English
       TEMPLATE with %s placeholders, which a translator can move freely. */
    A.tf = function (template) {
        var vals = [].slice.call(arguments, 1);
        var i = 0;
        return A.t(String(template)).replace(/%s/g, function () {
            return i < vals.length ? String(vals[i++]) : '';
        });
    };

    A.lang = function () { return langCode; };
    A.langs = function () { return langList.slice(); };
    A.langOwn = function () { return langOwn; };
    A.langDefault = function () { return langDefault; };

    A.setDict = function (d) {
        if (!d) { return; }
        dict = (d.dict && typeof d.dict === 'object') ? d.dict : {};
        langCode = typeof d.code === 'string' ? d.code : 'en';
        langList = Array.isArray(d.list) && d.list.length ? d.list : ['en'];
        langOwn = d.own === true;
        langDefault = typeof d.serverDefault === 'string' ? d.serverDefault : 'en';
        A.state.locale = d;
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
        /* `raw` is about the TEXT (user data); a tooltip is always UI copy
           unless `titleRaw` says otherwise. A title that is not in the
           dictionary comes back unchanged, so data titles are safe too. */
        if (o.title) { n.title = o.titleRaw ? o.title : A.t(o.title); }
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
                    if (k.indexOf('-') >= 0) { n.style.setProperty(k, o.style[k]); }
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
        var wrapped = function () {
            var self = this, args = arguments;
            if (t) { clearTimeout(t); }
            t = setTimeout(function () { t = null; fn.apply(self, args); }, ms);
        };
        wrapped.cancel = function () { if (t) { clearTimeout(t); t = null; } };
        wrapped.flush = function () {
            if (t) { clearTimeout(t); t = null; fn.apply(null, arguments); }
        };
        return wrapped;
    };

    /* Subsequence match used by the palette and every search field. */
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

    /* Deep copy of plain JSON data (blueprints are JSON). */
    A.clone = function (v) {
        if (v === null || typeof v !== 'object') { return v; }
        try { return JSON.parse(JSON.stringify(v)); } catch (e) { return v; }
    };

    var LS_OK = (function () {
        try { window.localStorage.setItem('hc_t', '1'); window.localStorage.removeItem('hc_t'); return true; }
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

    /* CEF blocks the async clipboard on a nui:// page; a selection copy works. */
    A.copyText = function (text) {
        var ta = A.el('textarea', {
            cls: 'u-copybuf',
            style: { position: 'fixed', left: '-9999px', top: '0', opacity: '0' }
        });
        ta.value = String(text === undefined ? '' : text);
        document.body.appendChild(ta);
        ta.select();
        var ok = false;
        try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
        document.body.removeChild(ta);
        A.toast(ok ? 'Copied to the clipboard.' : 'Copy failed, select the text and press CTRL+C.', ok ? 'success' : 'warn');
        A.send('hc:copy', { text: String(text === undefined ? '' : text) });
        return ok;
    };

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
        coord: function (v) { return fixed(v, 2); },
        int: function (v) {
            var n = Math.round(Number(v) || 0);
            return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
        },
        money: function (v) { return '$' + A.fmt.int(v); },
        pct: function (v) { return Math.round((Number(v) || 0) * 100) + '%'; },
        pad2: function (v) { var n = Math.abs(Math.round(Number(v) || 0)); return (n < 10 ? '0' : '') + n; },
        time: function (h, m) { return A.fmt.pad2(h) + ':' + A.fmt.pad2(m); },
        /* 90 -> "1m 30s", 3600 -> "1h", 0 -> "off" */
        secs: function (v) {
            var s = Math.max(0, Math.round(Number(v) || 0));
            if (s === 0) { return A.t('off'); }
            var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60, out = [];
            if (h) { out.push(h + 'h'); }
            if (m) { out.push(m + 'm'); }
            if (r && !h) { out.push(r + 's'); }
            return out.join(' ') || '0s';
        },
        /* mm:ss countdown */
        clock: function (v) {
            var s = Math.max(0, Math.round(Number(v) || 0));
            return A.fmt.pad2(Math.floor(s / 60)) + ':' + A.fmt.pad2(s % 60);
        },
        model: function (s) { return String(s || '').toLowerCase(); },
        name: function (s) {
            return String(s || '').replace(/^prop_|^v_|^hei_prop_|^ch_prop_|^h4_prop_/, '').replace(/_/g, ' ').trim();
        },
        pos: function (p) {
            p = p || {};
            return fixed(p.x, 1) + '  ' + fixed(p.y, 1) + '  ' + fixed(p.z, 1);
        },
        /* unix seconds / millis / ISO -> "3 min ago" */
        rel: function (v) {
            if (v === undefined || v === null || v === '' || v === 0) { return A.t('never'); }
            var t = typeof v === 'number' ? v : Date.parse(v);
            if (!isFinite(t)) { return String(v); }
            if (t < 1e11) { t *= 1000; }
            var d = Math.max(0, Date.now() - t);
            var s = Math.floor(d / 1000);
            if (s < 45) { return A.t('just now'); }
            var m = Math.floor(s / 60);
            if (m < 60) { return A.tf('%s min ago', m); }
            var h = Math.floor(m / 60);
            if (h < 24) { return A.tf('%s h ago', h); }
            var dd = Math.floor(h / 24);
            if (dd < 35) { return A.tf('%s d ago', dd); }
            return A.tf('%s mo ago', Math.floor(dd / 30));
        }
    };

    /* ==========================================================
       6. ICONS, 24x24 geometric strokes, no library paths
       ========================================================== */

    var ICONS = {
        cursor: '<path d="M6 3.2l12.2 7.9-5.4 1.4L15.6 19l-2.4 1-2.9-6.5L6 17z"/>',
        cube: '<path d="M12 3l8 4.4v9.2L12 21l-8-4.4V7.4z"/><path d="M4 7.4l8 4.4 8-4.4"/><path d="M12 11.8V21"/>',
        box: '<rect x="3.5" y="3.5" width="17" height="17" rx="1"/><path d="M3.5 9.2h17"/>',
        grid: '<rect x="3.5" y="3.5" width="17" height="17" rx="1"/><path d="M9.2 3.5v17M14.8 3.5v17M3.5 9.2h17M3.5 14.8h17"/>',
        layers: '<path d="M12 3l9 4.4-9 4.4-9-4.4z"/><path d="M3 12l9 4.4 9-4.4"/><path d="M3 16.6L12 21l9-4.4"/>',
        search: '<circle cx="10.5" cy="10.5" r="6.2"/><path d="M15.1 15.1l5.1 5.1"/>',
        x: '<path d="M6 6l12 12M18 6L6 18"/>',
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
        focus: '<path d="M4 8.4V4h4.4M15.6 4H20v4.4M20 15.6V20h-4.4M8.4 20H4v-4.4"/><circle cx="12" cy="12" r="2.6"/>',
        camera: '<path d="M3.4 8.2h4.2L9.1 5.6h5.8l1.5 2.6h4.2V19.4H3.4z"/><circle cx="12" cy="13.6" r="3.5"/>',
        clock: '<circle cx="12" cy="12" r="8.6"/><path d="M12 6.8v5.4l3.4 2"/>',
        copy: '<rect x="8.6" y="8.6" width="11.8" height="11.8" rx="1.2"/><path d="M5.6 15.4H5A1.4 1.4 0 013.6 14V5A1.4 1.4 0 015 3.6h9A1.4 1.4 0 0115.4 5v.6"/>',
        paste: '<path d="M9 4.6H6.5A1.5 1.5 0 005 6.1v13.3a1.5 1.5 0 001.5 1.5h11a1.5 1.5 0 001.5-1.5V6.1a1.5 1.5 0 00-1.5-1.5H15"/><rect x="9" y="2.8" width="6" height="3.6" rx="1"/>',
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
        stop: '<rect x="6" y="6" width="12" height="12" rx="1.5"/>',
        pause: '<path d="M9 4.8v14.4M15 4.8v14.4"/>',
        command: '<rect x="9" y="9" width="6" height="6"/><path d="M9 9H7.6A2.6 2.6 0 119 6.4z"/><path d="M15 9h1.4A2.6 2.6 0 1015 6.4z"/><path d="M9 15H7.6A2.6 2.6 0 109 17.6z"/><path d="M15 15h1.4a2.6 2.6 0 11-1.4 2.6z"/>',
        keyboard: '<rect x="2.5" y="6" width="19" height="12" rx="1.5"/><path d="M6.2 9.6v.01M9.6 9.6v.01M13 9.6v.01M16.4 9.6v.01M6.2 13.2v.01M9.6 13.2h4.8M17.8 13.2v.01M8.4 16.4h7.2"/>',
        list: '<path d="M8.4 6h11.4M8.4 12h11.4M8.4 18h11.4"/><path d="M4.4 6v.01M4.4 12v.01M4.4 18v.01"/>',
        sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2.6v2.6M12 18.8v2.6M2.6 12h2.6M18.8 12h2.6M5.4 5.4l1.9 1.9M16.7 16.7l1.9 1.9M18.6 5.4l-1.9 1.9M7.3 16.7l-1.9 1.9"/>',
        moon: '<path d="M20.2 14.6A8.6 8.6 0 019.4 3.8a8.6 8.6 0 1010.8 10.8z"/>',
        wind: '<path d="M3.2 8.4h9.2a3 3 0 10-3-3"/><path d="M3.2 13h12.6a3 3 0 11-3 3"/><path d="M3.2 18h6"/>',
        path: '<path d="M4.4 17.6c4.6 0 3.6-11.2 7.6-11.2s3 11.2 7.6 11.2"/><circle cx="4.4" cy="17.6" r="1.8"/><circle cx="19.6" cy="17.6" r="1.8"/>',
        circle: '<circle cx="12" cy="12" r="8.6"/>',
        square: '<rect x="4" y="4" width="16" height="16" rx="1"/>',
        wand: '<path d="M3.8 20.2L14 10"/><path d="M16.6 3.2l1.1 2.6 2.6 1.1-2.6 1.1-1.1 2.6-1.1-2.6-2.6-1.1 2.6-1.1z"/><path d="M6.2 4.6l.7 1.6 1.6.7-1.6.7-.7 1.6-.7-1.6-1.6-.7 1.6-.7z"/>',
        map: '<path d="M9 4.4L3.4 6.8v12.8L9 17.2l6 2.4 5.6-2.4V4.4L15 6.8z"/><path d="M9 4.4v12.8M15 6.8v12.8"/>',
        link: '<path d="M9.4 12.6l5.2-5.2"/><path d="M12.6 5.6l1.4-1.4a3.6 3.6 0 015.1 5.1l-2.6 2.6a3.6 3.6 0 01-5.1 0"/><path d="M11.4 18.4L10 19.8a3.6 3.6 0 01-5.1-5.1l2.6-2.6a3.6 3.6 0 015.1 0"/>',
        duplicate: '<rect x="3.6" y="3.6" width="12" height="12" rx="1.2"/><path d="M8.4 20.4h11a1 1 0 001-1v-11"/>',
        history: '<path d="M3.6 12a8.4 8.4 0 102.6-6.1"/><path d="M3.6 3.8v4.6h4.6"/><path d="M12 7.6V12l3.2 1.9"/>',
        sliders: '<path d="M4 7.6h8.2M17.4 7.6h2.6M4 16.4h2.6M11.8 16.4h8.2"/><circle cx="15" cy="7.6" r="2.2"/><circle cx="9" cy="16.4" r="2.2"/>',
        crosshair: '<circle cx="12" cy="12" r="7.6"/><path d="M12 2.4v5M12 16.6v5M2.4 12h5M16.6 12h5"/>',
        globe: '<circle cx="12" cy="12" r="8.6"/><path d="M3.4 12h17.2"/><path d="M12 3.4a13.4 13.4 0 010 17.2 13.4 13.4 0 010-17.2z"/>',
        zap: '<path d="M13.4 2.8L5.6 13.6h6L10.6 21.2l7.8-10.8h-6z"/>',
        edit: '<path d="M4 20h4.4L19.2 9.2a1.8 1.8 0 000-2.6l-1.8-1.8a1.8 1.8 0 00-2.6 0L4 15.6z"/><path d="M13.4 6.2l4.4 4.4"/>',
        'external': '<path d="M14 4h6v6"/><path d="M20 4l-9 9"/><path d="M18 13.5V19a1 1 0 01-1 1H5a1 1 0 01-1-1V7a1 1 0 011-1h5.5"/>',

        /* ── heist vocabulary ─────────────────────────────── */
        bank: '<path d="M3.5 9.4L12 4.4l8.5 5"/><path d="M4.6 9.4h14.8"/><path d="M6.6 9.4v7.2M10.2 9.4v7.2M13.8 9.4v7.2M17.4 9.4v7.2"/><path d="M4.6 16.6h14.8"/><path d="M3.5 19.6h17"/>',
        store: '<path d="M4 9.6l1.5-4.8h13L20 9.6"/><path d="M4 9.6a2.65 2.65 0 005.3 0 2.7 2.7 0 005.4 0 2.65 2.65 0 005.3 0"/><path d="M5.6 12.2v7.4h12.8v-7.4"/><path d="M10 19.6v-5h4v5"/>',
        atm: '<rect x="5" y="3.5" width="14" height="17" rx="1.5"/><rect x="8" y="6.4" width="8" height="4.4" rx=".8"/><path d="M8.6 14h2M13.4 14h2M8.6 17.2h6.8"/>',
        jewelry: '<path d="M7 4.4h10l4 5.4L12 20 3 9.8z"/><path d="M3 9.8h18"/><path d="M9.6 4.4l-2.2 5.4L12 20M14.4 4.4l2.2 5.4L12 20"/>',
        house: '<path d="M3.5 11.4L12 4.2l8.5 7.2"/><path d="M6 10v9.6h12V10"/><path d="M10 19.6v-5.4h4v5.4"/>',
        truck: '<path d="M3.5 6.6h11v9.8h-11z"/><path d="M14.5 10h3.6l2.4 3v3.4h-6z"/><circle cx="7" cy="17.6" r="1.8"/><circle cx="17" cy="17.6" r="1.8"/>',
        vault: '<rect x="3.5" y="3.5" width="17" height="17" rx="2"/><circle cx="12" cy="12" r="4.6"/><circle cx="12" cy="12" r="1.3"/><path d="M12 7.4v1.8M12 14.8v1.8M7.4 12h1.8M14.8 12h1.8"/>',
        warehouse: '<path d="M3.5 9L12 4.4 20.5 9v10.6h-17z"/><path d="M7 19.6v-7.4h10v7.4"/><path d="M7 15.8h10"/>',
        casino: '<circle cx="12" cy="12" r="8.6"/><circle cx="12" cy="12" r="3.8"/><path d="M12 3.4v4.8M12 15.8v4.8M3.4 12h4.8M15.8 12h4.8"/>',
        lab: '<path d="M9.4 3.5h5.2"/><path d="M10.4 3.5v5.3L5 18.2a1.5 1.5 0 001.3 2.3h11.4a1.5 1.5 0 001.3-2.3L13.6 8.8V3.5"/><path d="M7.4 15.2h9.2"/>',
        pawn: '<path d="M3.6 12.4V4.4h8l8.8 8.8-8 8z"/><circle cx="7.6" cy="8.4" r="1.3"/>',
        yacht: '<path d="M3.4 15.4h17.2l-2.4 4.2H5.8z"/><path d="M6.6 15.4V9.6h10.8v5.8"/><path d="M12 9.6V3.8l4.8 5.8"/>',
        train: '<rect x="5" y="3.5" width="14" height="13" rx="2.5"/><path d="M5 10.4h14"/><circle cx="9" cy="13.6" r="1.1" fill="currentColor" stroke="none"/><circle cx="15" cy="13.6" r="1.1" fill="currentColor" stroke="none"/><path d="M8 16.5l-2 4M16 16.5l2 4M7.4 20.5h9.2"/>',
        shield: '<path d="M12 3.4l7.4 2.8v5.6c0 4.2-3 7.5-7.4 8.8-4.4-1.3-7.4-4.6-7.4-8.8V6.2z"/><path d="M9 12l2.2 2.2L15.2 10"/>',
        siren: '<path d="M6.5 16.4V11a5.5 5.5 0 0111 0v5.4"/><path d="M4 16.4h16v3.2H4z"/><path d="M12 2.8v2.2M5.2 5.4l1.5 1.5M18.8 5.4l-1.5 1.5"/>',
        cash: '<rect x="2.6" y="6.4" width="18.8" height="11.2" rx="1.4"/><circle cx="12" cy="12" r="2.6"/><path d="M6 9.4v.01M18 14.6v.01"/>',
        key: '<circle cx="8" cy="14.6" r="4"/><path d="M10.8 11.8L19.6 3"/><path d="M15.4 7.2l2.6 2.6M12.8 9.8l2.6 2.6"/>',
        drill: '<rect x="3.6" y="8.8" width="10.4" height="6.4" rx="1.4"/><path d="M14 12h6.4"/><path d="M6.8 15.2l-.6 5.2h3.4l.4-5.2"/>',
        fire: '<path d="M12 3.4c.6 3.4 4.8 5.2 4.8 9.8a4.8 4.8 0 01-9.6 0c0-1.8.8-3.2 1.8-4.2.1 1.6 1 2.6 2.2 2.9-.8-3.1.2-5.6.8-8.5z"/>',
        scissors: '<circle cx="6.5" cy="6.5" r="2.6"/><circle cx="6.5" cy="17.5" r="2.6"/><path d="M8.7 8.1L20 18M8.7 15.9L20 6"/>',
        keypad: '<rect x="5" y="3.5" width="14" height="17" rx="1.5"/><path d="M8.6 7.6h.01M12 7.6h.01M15.4 7.6h.01M8.6 11.2h.01M12 11.2h.01M15.4 11.2h.01M8.6 14.8h.01M12 14.8h.01M15.4 14.8h.01M9.6 18h4.8"/>',
        safe: '<rect x="3.5" y="4.4" width="17" height="14.8" rx="1.5"/><circle cx="13.6" cy="11.8" r="3.3"/><path d="M13.6 9.8v2l1.4 1"/><path d="M6.6 8v7.6"/><path d="M6.5 19.2v1.6M17.5 19.2v1.6"/>',
        bag: '<path d="M5 8.6h14l-1 11.4H6z"/><path d="M8.5 8.6V7.2a3.5 3.5 0 017 0v1.4"/>',
        car: '<path d="M5 13l1.6-4.6A1.5 1.5 0 018 7.4h8a1.5 1.5 0 011.4 1L19 13"/><rect x="3.5" y="13" width="17" height="5" rx="1.2"/><circle cx="7.5" cy="18.2" r="1.6"/><circle cx="16.5" cy="18.2" r="1.6"/>',
        ped: '<circle cx="12" cy="7" r="3.2"/><path d="M5.5 20.6v-2a5 5 0 015-5h3a5 5 0 015 5v2"/>',
        cctv: '<path d="M3.5 8.4l11-3.2 1.4 4.8-11 3.2z"/><path d="M15.9 10l3.7-1"/><path d="M8.6 13.4l1.6 3.6h6.2"/><path d="M3.5 8.4v11.2"/>',
        door: '<path d="M5.5 20.5V4.5a1 1 0 011-1h11a1 1 0 011 1v16"/><path d="M3.5 20.5h17"/><path d="M14.6 12.4v.01"/>',
        shirt: '<path d="M8.4 3.6L4 6.2l1.6 4.4 2.4-.8v10.6h8V9.8l2.4.8L20 6.2l-4.4-2.6a3.6 3.6 0 01-7.2 0z"/>',
        timer: '<circle cx="12" cy="13.2" r="7.4"/><path d="M12 9.8v3.4l2.4 1.6"/><path d="M9.6 2.8h4.8M12 2.8v3M18 6.8l1.4-1.4"/>',
        target: '<circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="4.4"/><circle cx="12" cy="12" r="1" fill="currentColor" stroke="none"/><path d="M12 2.6v3M12 18.4v3M2.6 12h3M18.4 12h3"/>',
        crown: '<path d="M4.4 18.6h15.2"/><path d="M4.8 15.4L3.6 6.8l4.8 3.6L12 4.8l3.6 5.6 4.8-3.6-1.2 8.6z"/>',
        users: '<circle cx="9" cy="8" r="3"/><path d="M3.5 19.6v-1.5a4.5 4.5 0 014.5-4.5h2a4.5 4.5 0 014.5 4.5v1.5"/><path d="M15.4 5.2a3 3 0 010 5.6"/><path d="M17.4 13.6a4.5 4.5 0 013.1 4.5v1.5"/>',
        robot: '<rect x="4.5" y="8" width="15" height="11" rx="2"/><path d="M12 8V4.8"/><circle cx="12" cy="3.8" r="1"/><path d="M8.6 12.4v2.2M15.4 12.4v2.2"/><path d="M9.4 16.6h5.2"/><path d="M2.6 12v4M21.4 12v4"/>',
        flag: '<path d="M5.5 21V3.8"/><path d="M5.5 4.6h12.6l-2.6 4 2.6 4H5.5"/>',
        skull: '<path d="M5 11a7 7 0 1114 0c0 2.6-1.4 4.4-3 5.4V19H8v-2.6C6.4 15.4 5 13.6 5 11z"/><circle cx="9.3" cy="11" r="1.4"/><circle cx="14.7" cy="11" r="1.4"/><path d="M10.4 19v2M13.6 19v2"/>',
        'check-circle': '<circle cx="12" cy="12" r="8.6"/><path d="M8 12.4l2.7 2.7L16.3 9.6"/>',
        alert: '<circle cx="12" cy="12" r="8.6"/><path d="M12 7.6v5.2M12 16.4v.01"/>',
        sparkles: '<path d="M12 3.4l1.6 4.4 4.4 1.6-4.4 1.6L12 15.4l-1.6-4.4L6 9.4l4.4-1.6z"/><path d="M5.2 15.4l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z"/><path d="M18.4 15l.6 1.5 1.5.6-1.5.6-.6 1.5-.6-1.5-1.5-.6 1.5-.6z"/>',
        heat: '<path d="M12 3.8v9.6"/><circle cx="12" cy="16.6" r="3.4"/><path d="M8.6 16.6a3.4 3.4 0 006.8 0"/><path d="M15.6 6.4h2.4M15.6 9.6h2.4"/>',
        calendar: '<rect x="3.5" y="5" width="17" height="15.5" rx="1.5"/><path d="M3.5 9.6h17M8 3.4v3.2M16 3.4v3.2"/><path d="M7.6 13h.01M12 13h.01M16.4 13h.01M7.6 16.6h.01M12 16.6h.01"/>',
        walk: '<circle cx="13.4" cy="4.6" r="1.6"/><path d="M9.4 21l2.2-6.2-2.6-1.6.8-4.6 3.4-1.4 2.6 3 3 1.2"/><path d="M13.4 12.6l2.2 2.6L17 21"/><path d="M9.8 8.6l-3 1.6-1.4 3.6"/>'
    };

    var ICON_ALIAS = {
        'camera-cctv': 'cctv', bolt: 'zap', money: 'cash', ai: 'robot', police: 'siren',
        settings: 'gear', heist: 'bank', crew: 'users', leader: 'crown', escape: 'flag',
        vehicle: 'car', guard: 'shield', guards: 'shield', cameras: 'cctv', wait: 'timer',
        deliver: 'target', grab: 'bag', carry: 'bag', hack: 'robot', lockpick: 'key',
        thermite: 'fire', cut: 'scissors', disable_alarm: 'siren', 'live': 'zap', test: 'play',
        overview: 'flag', stages: 'layers', security: 'shield', rewards: 'cash', access: 'lock'
    };

    A.icon = function (name, size) {
        var key = ICON_ALIAS[name] || name;
        var body = ICONS[key] || ICONS.box;
        var s = size || 16;
        return '<svg class="ic ic-' + A.esc(key) + '" viewBox="0 0 24 24" width="' + s + '" height="' + s +
            '" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" ' +
            'stroke-linejoin="round" aria-hidden="true" focusable="false">' + body + '</svg>';
    };

    A.hasIcon = function (name) {
        var key = ICON_ALIAS[name] || name;
        return Object.prototype.hasOwnProperty.call(ICONS, key);
    };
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

    function isTypingTarget(t) {
        if (!t) { return false; }
        var tag = t.tagName;
        return tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT' || t.isContentEditable === true;
    }
    A.isTyping = function (t) { return isTypingTarget(t || document.activeElement); };

    function defStep(dp) { return dp <= 0 ? 1 : (dp === 1 ? 0.1 : 0.01); }

    function parseNum(raw, fallback) {
        var s = String(raw).replace(',', '.').replace(/[^0-9.\-+]/g, '');
        var v = parseFloat(s);
        return isFinite(v) ? v : fallback;
    }
    A.parseNum = parseNum;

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
            title: 'Drag to scrub. SHIFT faster, ALT finer.'
        });
        var input = A.el('input', {
            cls: 'num-in u-mono',
            attrs: { type: 'text', inputmode: 'decimal', spellcheck: 'false', autocomplete: 'off' }
        });
        var unit = o.unit ? A.el('span', { cls: 'num-unit u-mono', text: o.unit }) : null;
        var node = A.el('div', { cls: 'num' + (o.cls ? ' ' + o.cls : '') }, [lab, input, unit]);
        if (o.title) { node.title = A.t(o.title); }

        function round(v) {
            if (!isFinite(v)) { return 0; }
            var r = step > 0 ? Math.round(v / step) * step : v;
            return clamp(Number(r.toFixed(6)), min, max);
        }
        /* NEVER overwrite a field somebody is typing in. Every state echo
           lands here through setValue; `force` is for the control's own edits. */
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
                else if (moved && o.onChange) { o.onChange(value, false); }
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

    A.slider = function (o) {
        o = o || {};
        var min = o.min === undefined ? 0 : o.min;
        var max = o.max === undefined ? 1 : o.max;
        var step = o.step === undefined ? (max - min) / 100 : o.step;
        var dp = o.dp === undefined ? (step >= 1 ? 0 : (step >= 0.1 ? 1 : 2)) : o.dp;
        var value = clamp(Number(o.value) || 0, min, max);
        var format = o.format || function (v) { return fixed(v, dp) + (o.unit ? ' ' + o.unit : ''); };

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
            val.textContent = format(value);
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
        node.setDisabled = function (d) { node.disabled = !!d; node.classList.toggle('disabled', !!d); return node; };
        paint();
        return node;
    };

    /* ── text input ──────────────────────────────────────────
       Typing is debounced: onChange fires after 400 ms idle, on blur and on
       Enter. A state echo never overwrites a focused field (setValue is a
       no-op while the field has focus, the value is re-applied on blur). */
    A.text = function (o) {
        o = o || {};
        var value = o.value === undefined || o.value === null ? '' : String(o.value);
        var input = A.el('input', {
            cls: 'txt-in' + (o.mono ? ' u-mono' : ''),
            attrs: {
                type: 'text', spellcheck: 'false', autocomplete: 'off',
                placeholder: o.placeholder ? A.t(o.placeholder) : '',
                maxlength: o.maxlength || 120
            }
        });
        var node = A.el('div', { cls: 'txt' + (o.cls ? ' ' + o.cls : '') }, [
            o.icon ? A.el('span', { cls: 'txt-i', html: A.icon(o.icon, 13) }) : null,
            o.label ? A.el('span', { cls: 'txt-lab u-mono', text: o.label }) : null,
            input,
            o.unit ? A.el('span', { cls: 'txt-unit u-mono', text: o.unit }) : null
        ]);
        if (o.title) { node.title = o.title; }
        input.value = value;

        function clean(v) {
            v = String(v);
            if (o.digits) { v = v.replace(/[^0-9]/g, ''); }
            if (o.upper) { v = v.toUpperCase(); }
            if (o.ident) { v = v.replace(/[^A-Za-z0-9_\-:.]/g, ''); }
            return v;
        }
        var fire = A.debounce(function () { commit(true); }, o.delay || 400);
        function commit(live) {
            var v = clean(input.value);
            if (v !== input.value) { input.value = v; }
            if (v === value) { return; }
            value = v;
            if (o.onChange) { o.onChange(value, !!live); }
        }
        input.addEventListener('input', function () {
            if (o.onInput) { o.onInput(clean(input.value)); }
            fire();
        });
        input.addEventListener('keydown', function (e) {
            if (e.key === 'Enter') { fire.cancel(); commit(false); input.blur(); e.preventDefault(); }
            else if (e.key === 'Escape') { fire.cancel(); input.value = value; input.blur(); e.preventDefault(); }
            e.stopPropagation();
        });
        input.addEventListener('blur', function () { fire.cancel(); commit(false); });

        node.setValue = function (v, silent) {
            v = v === undefined || v === null ? '' : String(v);
            value = v;
            if (document.activeElement !== input) { input.value = v; }
            if (!silent && o.onChange) { o.onChange(value, false); }
            return node;
        };
        node.getValue = function () { return value; };
        node.input = input;
        node.focus = function () { input.focus(); return node; };
        node.setDisabled = function (d) { input.disabled = !!d; node.classList.toggle('disabled', !!d); return node; };
        return node;
    };

    A.textarea = function (o) {
        o = o || {};
        var value = o.value === undefined || o.value === null ? '' : String(o.value);
        var ta = A.el('textarea', {
            cls: 'ta' + (o.mono ? ' ta-mono' : '') + (o.cls ? ' ' + o.cls : ''),
            attrs: {
                spellcheck: 'false', rows: String(o.rows || 3),
                placeholder: o.placeholder ? A.t(o.placeholder) : '',
                maxlength: o.maxlength || 400,
                readonly: o.readonly ? 'readonly' : null
            }
        });
        ta.value = value;
        var fire = A.debounce(function () { commit(true); }, o.delay || 400);
        function commit(live) {
            var v = ta.value;
            if (v === value) { return; }
            value = v;
            if (o.onChange) { o.onChange(value, !!live); }
        }
        ta.addEventListener('input', function () { fire(); if (o.onInput) { o.onInput(ta.value); } });
        ta.addEventListener('keydown', function (e) {
            if (e.key === 'Escape') { ta.blur(); }
            else if (e.key === 'Enter' && (e.ctrlKey || o.enterSubmits)) {
                e.preventDefault(); fire.cancel(); commit(false);
                if (o.onEnter) { o.onEnter(value); }
            }
            e.stopPropagation();
        });
        ta.addEventListener('blur', function () { fire.cancel(); commit(false); });

        ta.setValue = function (v, silent) {
            v = v === undefined || v === null ? '' : String(v);
            value = v;
            if (document.activeElement !== ta) { ta.value = v; }
            if (!silent && o.onChange) { o.onChange(value, false); }
            return ta;
        };
        ta.getValue = function () { return value; };
        ta.input = ta;
        return ta;
    };

    /* ── five-dot picker (difficulty, heat) ─────────────────── */
    A.dots = function (o) {
        o = o || {};
        var max = o.max || 5;
        var min = o.min === undefined ? 1 : o.min;
        var value = clamp(Math.round(Number(o.value) || 0), min, max);
        var node = A.el('div', {
            cls: 'dots' + (o.cls ? ' ' + o.cls : '') + (o.readonly ? ' ro' : ''),
            attrs: { role: 'slider', 'aria-valuemin': String(min), 'aria-valuemax': String(max), tabindex: o.readonly ? null : '0' },
            title: o.title || ''
        });
        var labels = o.labels || null;
        var lab = o.showLabel ? A.el('span', { cls: 'dots-l u-mono' }) : null;
        var pips = [];
        for (var i = 1; i <= max; i++) {
            (function (n) {
                var p = A.el('span', { cls: 'dot', data: { n: String(n) } });
                if (!o.readonly) {
                    p.addEventListener('click', function () {
                        var next = (n === value && min === 0) ? 0 : n;
                        if (next === value) { return; }
                        value = next; paint();
                        if (o.onChange) { o.onChange(value); }
                    });
                    p.addEventListener('mouseenter', function () { node.dataset.peek = String(n); paintPeek(n); });
                    p.addEventListener('mouseleave', function () { delete node.dataset.peek; paintPeek(-1); });
                }
                pips.push(p);
                node.appendChild(p);
            }(i));
        }
        if (lab) { node.appendChild(lab); }
        function paintPeek(n) {
            pips.forEach(function (p, i) { p.classList.toggle('peek', n > 0 && i + 1 <= n && i + 1 > value); });
        }
        function paint() {
            pips.forEach(function (p, i) { p.classList.toggle('on', i + 1 <= value); });
            node.setAttribute('aria-valuenow', String(value));
            if (lab) { lab.textContent = labels && labels[value] ? A.t(labels[value]) : String(value) + '/' + max; }
        }
        if (!o.readonly) {
            node.addEventListener('keydown', function (e) {
                if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') { value = clamp(value - 1, min, max); paint(); if (o.onChange) { o.onChange(value); } e.preventDefault(); }
                else if (e.key === 'ArrowRight' || e.key === 'ArrowUp') { value = clamp(value + 1, min, max); paint(); if (o.onChange) { o.onChange(value); } e.preventDefault(); }
                e.stopPropagation();
            });
        }
        paint();
        node.setValue = function (v, silent) {
            value = clamp(Math.round(Number(v) || 0), min, max); paint();
            if (!silent && o.onChange) { o.onChange(value); }
            return node;
        };
        node.getValue = function () { return value; };
        return node;
    };

    /* ── custom dropdown (.dd) ─────────────────────────────────
       `<select>` is dead in CEF, so this is the one dropdown in the product.
       A field-height button showing the current option (icon or swatch +
       label), and a floating menu in #overlays with an optional search box.
         A.dd({ value, options: [{ v, label, icon, swatch, hint, raw }],
                placeholder, search, onChange, allowEmpty, emptyLabel, cls })
       `search` defaults to on when there are more than 8 options. */
    var ddOpen = null;

    function closeDd() {
        if (!ddOpen) { return; }
        var d = ddOpen;
        ddOpen = null;
        if (d.menu.parentNode) { d.menu.parentNode.removeChild(d.menu); }
        d.node.classList.remove('open');
        document.body.classList.remove('dd-open');
        document.removeEventListener('mousedown', d.onOutside, true);
        document.removeEventListener('scroll', d.onScroll, true);
        window.removeEventListener('resize', d.onScroll);
        if (d.restoreFocus && d.node.focus) { try { d.node.focus(); } catch (e) { /* gone */ } }
    }
    A.closeDropdown = closeDd;

    A.dd = function (o) {
        o = o || {};
        var options = (o.options || []).slice();
        var value = o.value;
        var byV = Object.create(null);
        options.forEach(function (op) { byV[String(op.v)] = op; });

        var ico = A.el('span', { cls: 'dd-i' });
        var lab = A.el('span', { cls: 'dd-l' });
        var node = A.el('button', {
            cls: 'dd' + (o.cls ? ' ' + o.cls : ''),
            attrs: { type: 'button', 'aria-haspopup': 'listbox' },
            title: o.title || ''
        }, [ico, lab, A.el('span', { cls: 'dd-c', html: A.icon('chevron-down', 12) })]);

        function labelOf(op) {
            if (!op) { return ''; }
            var l = op.label === undefined ? String(op.v) : String(op.label);
            return op.raw ? l : A.t(l);
        }
        function paintIcon(host, op, size) {
            A.clear(host);
            if (!op) { host.classList.add('u-hidden'); return; }
            if (op.swatch) {
                host.classList.remove('u-hidden');
                host.appendChild(A.el('span', { cls: 'dd-sw', style: { background: op.swatch } }));
            } else if (op.icon) {
                host.classList.remove('u-hidden');
                host.innerHTML = A.icon(op.icon, size || 13);
            } else { host.classList.add('u-hidden'); }
        }
        function paint() {
            var op = byV[String(value)];
            if (op) {
                lab.textContent = labelOf(op);
                node.classList.remove('empty');
            } else if (!value && o.allowEmpty) {
                lab.textContent = A.t(o.emptyLabel || 'None');
                node.classList.remove('empty');
            } else {
                lab.textContent = o.placeholder ? A.t(o.placeholder) : (value ? String(value) : A.t('None'));
                node.classList.toggle('empty', !value);
            }
            paintIcon(ico, op, 13);
        }

        function choose(v) {
            closeDd();
            if (v === value) { return; }
            value = v; paint();
            if (o.onChange) { o.onChange(value, byV[String(v)] || null); }
        }

        function open() {
            if (ddOpen && ddOpen.node === node) { closeDd(); return; }
            closeDd();
            var host = A.$('#overlays') || document.body;
            var list = A.el('div', { cls: 'dd-list', attrs: { role: 'listbox' } });
            var wantSearch = o.search === undefined ? options.length > 8 : !!o.search;
            var find = null, rows = [], active = -1;

            function render(q) {
                A.clear(list);
                rows = [];
                var items = options;
                if (o.allowEmpty) {
                    items = [{ v: o.emptyValue === undefined ? '' : o.emptyValue, label: o.emptyLabel || 'None', icon: 'x', _empty: true }].concat(options);
                }
                var scored = [];
                items.forEach(function (op) {
                    var s = q ? Math.max(A.fuzzy(q, labelOf(op)), A.fuzzy(q, String(op.v)), op.hint ? A.fuzzy(q, op.hint) : -1) : 0;
                    if (s >= 0) { scored.push({ op: op, s: s }); }
                });
                if (q) { scored.sort(function (a, b) { return b.s - a.s; }); }
                scored.slice(0, 400).forEach(function (r) {
                    var op = r.op;
                    var isCur = String(op.v) === String(value);
                    var i = A.el('span', { cls: 'dd-item-i' });
                    paintIcon(i, op, 13);
                    var b = A.el('button', {
                        cls: 'dd-item' + (isCur ? ' on' : ''),
                        attrs: { type: 'button', role: 'option', 'aria-selected': isCur ? 'true' : 'false' }
                    }, [
                        i,
                        A.el('span', { cls: 'dd-item-l', text: labelOf(op), raw: true }),
                        op.hint ? A.el('span', { cls: 'dd-item-h u-mono', text: op.hint, raw: !!op.raw }) : null,
                        isCur ? A.el('span', { cls: 'dd-item-c', html: A.icon('check', 12) }) : null
                    ]);
                    b.addEventListener('click', function () { choose(op.v); });
                    b.addEventListener('mousemove', function () { setActive(rows.indexOf(b)); });
                    rows.push(b);
                    list.appendChild(b);
                });
                if (!rows.length) {
                    list.appendChild(A.el('div', { cls: 'dd-empty u-mono', text: 'No matches' }));
                }
                var curIdx = -1;
                rows.forEach(function (b, i) { if (b.classList.contains('on')) { curIdx = i; } });
                setActive(curIdx >= 0 ? curIdx : 0, true);
            }
            function setActive(i, scroll) {
                active = i;
                rows.forEach(function (b, k) { b.classList.toggle('active', k === i); });
                if (scroll && rows[i] && rows[i].scrollIntoView) { rows[i].scrollIntoView({ block: 'nearest' }); }
            }
            function onKey(e) {
                if (e.key === 'ArrowDown') { setActive(Math.min(rows.length - 1, active + 1), true); e.preventDefault(); }
                else if (e.key === 'ArrowUp') { setActive(Math.max(0, active - 1), true); e.preventDefault(); }
                else if (e.key === 'Enter') { if (rows[active]) { rows[active].click(); } e.preventDefault(); }
                else if (e.key === 'Escape') { closeDd(); e.preventDefault(); }
                e.stopPropagation();
            }

            var menu = A.el('div', { cls: 'dd-menu', attrs: { role: 'presentation' } });
            if (wantSearch) {
                find = A.el('input', {
                    cls: 'dd-find', attrs: { type: 'text', spellcheck: 'false', autocomplete: 'off', placeholder: A.t('Search') }
                });
                find.addEventListener('input', function () { render(find.value.trim()); });
                find.addEventListener('keydown', onKey);
                menu.appendChild(A.el('div', { cls: 'dd-findw' }, [A.el('span', { cls: 'dd-find-i', html: A.icon('search', 12) }), find]));
            }
            menu.addEventListener('keydown', onKey);
            menu.appendChild(list);
            host.appendChild(menu);
            render('');

            /* placement: below the button, above when there is no room */
            var r = node.getBoundingClientRect();
            var vw = window.innerWidth, vh = window.innerHeight;
            menu.style.minWidth = Math.max(180, Math.round(r.width)) + 'px';
            menu.style.maxWidth = Math.max(220, Math.min(360, vw - 16)) + 'px';
            menu.style.left = '0px'; menu.style.top = '0px';
            var mh = menu.offsetHeight, mw = menu.offsetWidth;
            var left = clamp(r.left, 8, Math.max(8, vw - mw - 8));
            var top = r.bottom + 4;
            if (top + mh > vh - 8 && r.top - mh - 4 >= 8) { top = r.top - mh - 4; menu.classList.add('up'); }
            top = clamp(top, 8, Math.max(8, vh - mh - 8));
            menu.style.left = Math.round(left) + 'px';
            menu.style.top = Math.round(top) + 'px';

            ddOpen = {
                node: node, menu: menu, restoreFocus: true,
                onOutside: function (e) {
                    if (menu.contains(e.target) || node.contains(e.target)) { return; }
                    ddOpen.restoreFocus = false;
                    closeDd();
                },
                onScroll: function (e) {
                    if (e && e.target && menu.contains(e.target)) { return; }
                    ddOpen.restoreFocus = false;
                    closeDd();
                }
            };
            node.classList.add('open');
            document.body.classList.add('dd-open');
            document.addEventListener('mousedown', ddOpen.onOutside, true);
            document.addEventListener('scroll', ddOpen.onScroll, true);
            window.addEventListener('resize', ddOpen.onScroll);
            setTimeout(function () {
                if (find) { find.focus(); } else { menu.setAttribute('tabindex', '-1'); menu.focus(); }
            }, 10);
        }

        node.addEventListener('click', function (e) { e.stopPropagation(); open(); });
        node.addEventListener('keydown', function (e) {
            if (e.key === 'ArrowDown' || e.key === 'Enter' || e.key === ' ') { open(); e.preventDefault(); e.stopPropagation(); }
        });

        node.setValue = function (v, silent) {
            value = v; paint();
            if (!silent && o.onChange) { o.onChange(value, byV[String(v)] || null); }
            return node;
        };
        node.getValue = function () { return value; };
        node.setOptions = function (list) {
            options = (list || []).slice();
            byV = Object.create(null);
            options.forEach(function (op) { byV[String(op.v)] = op; });
            paint();
            return node;
        };
        node.setDisabled = function (d) { node.disabled = !!d; node.classList.toggle('disabled', !!d); return node; };
        paint();
        return node;
    };

    /* ── colour maths + a compact picker (theme settings) ──── */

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
    function luminance(rgb) {
        return (0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]) / 255;
    }
    A.color2 = { rgbToHex: rgbToHex, hexToRgb: hexToRgb, rgbToHsv: rgbToHsv, hsvToRgb: hsvToRgb, luminance: luminance };

    var COLOR_PRESETS = [
        ['Apex', [31, 94, 255]], ['White', [255, 255, 255]], ['Amber', [255, 176, 32]],
        ['Red', [229, 86, 75]], ['Magenta', [255, 60, 170]], ['Violet', [166, 109, 240]],
        ['Cyan', [87, 198, 255]], ['Green', [52, 199, 123]], ['Mint', [127, 219, 182]], ['Gold', [229, 169, 60]]
    ];

    A.color = function (o) {
        o = o || {};
        var rgb = (o.value && o.value.length === 3) ? o.value.slice() : [31, 94, 255];
        var hsv = rgbToHsv(rgb);
        var presets = o.presets || COLOR_PRESETS;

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
            var row = A.el('div', { cls: 'color-row' }, [A.el('span', { cls: 'ct-lab u-mono', text: label, raw: true }), track, val]);
            return { row: row, track: track, fill: fill, thumb: thumb, val: val };
        }
        var tH = mkTrack('h', 'H'), tS = mkTrack('s', 'S'), tV = mkTrack('v', 'V');
        var pre = A.el('div', { cls: 'color-presets' });
        var node = A.el('div', { cls: 'color' + (o.cls ? ' ' + o.cls : '') }, [
            top, A.el('div', { cls: 'color-tracks' }, [tH.row, tS.row, tV.row]), pre
        ]);

        function paint(skipHex) {
            var css = rgbToHex(rgb);
            sw.style.background = css;
            if (!skipHex) { hex.value = css; }
            tH.fill.style.width = (hsv[0] / 360 * 100) + '%'; tH.thumb.style.left = (hsv[0] / 360 * 100) + '%'; tH.val.textContent = Math.round(hsv[0]);
            tS.fill.style.width = (hsv[1] * 100) + '%'; tS.thumb.style.left = (hsv[1] * 100) + '%'; tS.val.textContent = Math.round(hsv[1] * 100);
            tV.fill.style.width = (hsv[2] * 100) + '%'; tV.thumb.style.left = (hsv[2] * 100) + '%'; tV.val.textContent = Math.round(hsv[2] * 100);
            A.$$('.color-pre', pre).forEach(function (b) { b.classList.toggle('active', b.getAttribute('data-hex') === css); });
        }
        function fire(done) { if (o.onChange) { o.onChange(rgb.slice(), !!done); } }
        function fromHsv(done) { rgb = hsvToRgb(hsv); paint(); fire(done); }

        trackify(tH.track, function (t, done) { hsv[0] = t * 360; fromHsv(done); });
        trackify(tS.track, function (t, done) { hsv[1] = t; fromHsv(done); });
        trackify(tV.track, function (t, done) { hsv[2] = t; fromHsv(done); });

        hex.addEventListener('keydown', function (e) { if (e.key === 'Enter') { hex.blur(); } e.stopPropagation(); });
        hex.addEventListener('blur', function () {
            var parsed = hexToRgb(hex.value);
            if (!parsed) { paint(); return; }
            rgb = parsed; hsv = rgbToHsv(rgb); paint(); fire(true);
        });

        presets.forEach(function (p) {
            var css = rgbToHex(p[1]);
            var b = A.el('button', {
                cls: 'color-pre', attrs: { type: 'button', 'data-hex': css },
                title: p[0] + ' ' + css, raw: true, style: { background: css }
            });
            b.addEventListener('click', function () { rgb = p[1].slice(); hsv = rgbToHsv(rgb); paint(); fire(true); });
            pre.appendChild(b);
        });

        paint();
        node.setValue = function (v, silent) {
            if (!v || v.length !== 3) { return node; }
            rgb = [clamp(v[0], 0, 255), clamp(v[1], 0, 255), clamp(v[2], 0, 255)];
            hsv = rgbToHsv(rgb); paint();
            if (!silent) { fire(true); }
            return node;
        };
        node.getValue = function () { return rgb.slice(); };
        return node;
    };

    /* ── section / card / row / buttons ──────────────────── */

    function slug(s) {
        return String(s || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
    }
    A.slug = slug;

    A.section = function (title, index, bodyEl, o) {
        o = o || {};
        var key = 'hc_sec_' + slug(o.key || title);
        var collapsible = o.collapsible !== false;
        var open = collapsible ? lsGet(key, o.open !== false) : true;

        var chev = A.el('span', { cls: 'sec-c', html: A.icon('chevron-down', 13) });
        var head = A.el('div', { cls: 'sec-h' }, [
            A.el('span', { cls: 'sec-t u-mono', text: String(title).toUpperCase() }),
            o.tools ? A.el('div', { cls: 'sec-tools' }, o.tools) : null,
            collapsible ? chev : null
        ]);
        var body = A.el('div', { cls: 'sec-b' }, bodyEl || null);
        var node = A.el('section', { cls: 'sec' + (o.cls ? ' ' + o.cls : ''), data: { key: slug(o.key || title) } }, [head, body]);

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

    /* A CARD is the unit of the right column: an icon, a title, optional
       tools on the right, a chevron, and a body. Collapsed state is
       remembered per key. `kind` tints the seam (warn / danger / ok / brand). */
    A.card = function (o) {
        o = o || {};
        var key = 'hc_card_' + slug(o.key || o.title || 'card');
        var collapsible = o.collapsible !== false;
        var open = collapsible ? lsGet(key, o.open !== false) === true : true;

        var chev = A.el('span', { cls: 'card-c', html: A.icon('chevron-down', 13) });
        var head = A.el('div', { cls: 'card-h' }, [
            o.icon ? A.el('span', { cls: 'card-i', html: A.icon(o.icon, 14) }) : null,
            A.el('span', { cls: 'card-t u-mono', text: String(o.title || '').toUpperCase() }),
            o.badge ? A.el('span', { cls: 'card-badge u-mono', text: o.badge, raw: !!o.rawBadge }) : null,
            o.tools ? A.el('div', { cls: 'card-tools' }, o.tools) : null,
            collapsible ? chev : null
        ]);
        var body = A.el('div', { cls: 'card-b' }, o.body || null);
        var node = A.el('section', {
            cls: 'card' + (o.kind ? ' k-' + o.kind : '') + (o.cls ? ' ' + o.cls : ''),
            data: { key: slug(o.key || o.title || 'card') }
        }, [head, body]);

        function paint() { node.classList.toggle('closed', !open); }
        if (collapsible) {
            head.addEventListener('click', function (e) {
                if (e.target.closest && e.target.closest('.card-tools, button, input')) { return; }
                open = !open; paint(); lsSet(key, open);
            });
        }
        paint();
        node.body = body;
        node.head = head;
        node.add = function (kids) { appendChildren(body, kids); return node; };
        node.setOpen = function (v) { open = !!v; paint(); lsSet(key, open); return node; };
        node.isOpen = function () { return open; };
        node.setBadge = function (t) {
            var b = A.$('.card-badge', head);
            if (!b) { b = A.el('span', { cls: 'card-badge u-mono' }); head.insertBefore(b, A.$('.card-tools', head) || chev); }
            b.textContent = t;
            return node;
        };
        return node;
    };

    /* ONE ROW GRAMMAR: fixed label column on the left, the control filling
       the rest. The third argument is a hint: it is the row's title and,
       inside a group with "?" on, a helper line. */
    A.row = function (label, controlEl, hint, adv) {
        var text = hint, tip = '';
        if (hint && typeof hint === 'object' && !hint.nodeType) {
            text = hint.hint === undefined ? hint.help : hint.hint;
            tip = hint.title || '';
        }
        text = (text === null || text === undefined) ? '' : String(text);
        var rowEl = A.el('div', {
            cls: 'row' + (adv ? ' row-adv' : ''),
            title: tip || text || (label ? String(label) : '')
        }, [
            label ? A.el('label', { cls: 'row-l u-mono', text: label }) : null,
            A.el('div', { cls: 'row-c' }, controlEl || null),
            text ? A.el('div', { cls: 'row-h row-help mbx-help', text: text }) : null
        ]);
        var rowTip = tip || text || (label ? String(label) : '');
        if (rowTip) {
            var wordless = rowEl.querySelectorAll('button:not([title]),input:not([title])');
            for (var wi = 0; wi < wordless.length; wi++) {
                var wc = wordless[wi];
                if (!(wc.textContent || '').trim()) { wc.setAttribute('title', A.t(rowTip)); }
            }
        }
        if (label) {
            var labEl = rowEl.firstChild;
            (window.requestAnimationFrame || window.setTimeout)(function () {
                if (labEl && labEl.scrollWidth > labEl.clientWidth + 1) { labEl.title = A.t(String(label)); }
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
        if (o.label) { kids.push(A.el('span', { cls: 'btn-l', text: o.label, raw: !!o.raw })); }
        if (o.key) { kids.push(A.kbd(o.key)); }
        /* a shortcut title is the translated label plus the key combo */
        var keyTitle = (!o.title && o.key) ? ((o.raw ? (o.label || '') : A.t(o.label || '')) + '  ' + A.keys.label(o.key)) : '';
        var node = A.el('button', {
            cls: cls,
            attrs: { type: 'button', 'data-kind': kind },
            title: o.title || keyTitle,
            titleRaw: !!keyTitle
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
            if (l) { l.textContent = A.t(t); }
            return node;
        };
        node.setIcon = function (name) {
            var i = A.$('.btn-i', node);
            if (i) { i.innerHTML = A.icon(name, o.iconSize || 14); }
            return node;
        };
        if (o.disabled) { node.setDisabled(true); }
        return node;
    };

    /* Square icon button (list rows, card tools). */
    A.ibtn = function (o) {
        o = o || {};
        var node = A.el('button', {
            cls: 'ibtn' + (o.cls ? ' ' + o.cls : '') + (o.kind ? ' ' + o.kind : ''),
            attrs: { type: 'button' },
            title: o.title || '',
            html: A.icon(o.icon || 'more', o.size || 13)
        });
        if (o.onClick) {
            node.addEventListener('click', function (e) {
                e.stopPropagation();
                if (node.disabled) { return; }
                o.onClick(e, node);
            });
        }
        node.setDisabled = function (d) { node.disabled = !!d; return node; };
        if (o.disabled) { node.setDisabled(true); }
        return node;
    };

    A.chip = function (text, o) {
        o = o || {};
        var kids = [];
        if (o.icon) { kids.push(A.el('span', { cls: 'chip-i', html: A.icon(o.icon, 12) })); }
        if (o.dot) { kids.push(A.el('span', { cls: 'chip-dot' })); }
        kids.push(A.el('span', { cls: 'chip-t', text: text, raw: !!o.raw }));
        if (o.onRemove) {
            var x = A.el('button', { cls: 'chip-x', attrs: { type: 'button' }, title: 'Remove', html: A.icon('x', 10) });
            x.addEventListener('click', function (e) { e.stopPropagation(); o.onRemove(); });
            kids.push(x);
        }
        var node = A.el(o.onClick ? 'button' : 'span', {
            cls: 'chip u-mono' + (o.kind ? ' ' + o.kind : '') + (o.cls ? ' ' + o.cls : ''),
            attrs: o.onClick ? { type: 'button' } : null,
            title: o.title || ''
        }, kids);
        if (o.onClick) { node.addEventListener('click', o.onClick); }
        node.setText = function (t) {
            var el = A.$('.chip-t', node);
            if (el) { el.textContent = o.raw ? t : A.t(t); }
            return node;
        };
        return node;
    };

    A.kbd = function (combo) {
        var parts = String(combo || '').split('+').filter(Boolean);
        var node = A.el('span', { cls: 'kbds' });
        parts.forEach(function (p) {
            node.appendChild(A.el('kbd', { cls: 'kbd u-mono', text: p.toUpperCase(), raw: true }));
        });
        return node;
    };

    /* key / value readout pill */
    A.kv = function (k, v, o) {
        o = o || {};
        var val = A.el('span', { cls: 'kv-v u-mono' + (o.cls ? ' ' + o.cls : ''), text: v === undefined ? '' : v, raw: o.raw !== false });
        var node = A.el('div', { cls: 'kv' + (o.wide ? ' wide' : '') + (o.kind ? ' ' + o.kind : ''), title: o.title || '' }, [
            A.el('span', { cls: 'kv-k u-mono', text: k }), val
        ]);
        node.setValue = function (t) { val.textContent = t; return node; };
        return node;
    };

    A.empty = function (text, icon) {
        return A.el('div', { cls: 'empty-line' }, [
            icon ? A.el('span', { cls: 'empty-i', html: A.icon(icon, 18) }) : null,
            A.el('span', { cls: 'empty-t u-mono', text: text })
        ]);
    };

    /* ==========================================================
       8a. TOOLTIPS
       CEF does not paint native `title` tooltips in game: the browser bubble
       is an OS widget and the NUI is a texture. One delegated listener paints
       them in the page; `title` stays the source of truth and moves to
       `data-tip` on first hover so a real browser never doubles up.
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
            style.id = 'hc-tip-css';
            style.textContent = TIP_CSS;
            (document.head || document.documentElement).appendChild(style);
            tip = document.createElement('div');
            tip.className = 'mbx-tip';
            (A.$('#overlays') || document.body).appendChild(tip);
            return tip;
        }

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
                { x: r.left + (r.width - tw) / 2, y: r.top - th - gap },
                { x: r.left + (r.width - tw) / 2, y: r.bottom + gap },
                { x: r.right + gap, y: r.top + (r.height - th) / 2 },
                { x: r.left - tw - gap, y: r.top + (r.height - th) / 2 }
            ];
            for (var i = 0; i < tries.length; i++) {
                var t = tries[i];
                if (t.x >= edge && t.x + tw <= vw - edge && t.y >= edge && t.y + th <= vh - edge) {
                    tip.style.left = Math.round(t.x) + 'px';
                    tip.style.top = Math.round(t.y) + 'px';
                    return;
                }
            }
            var below = vh - r.bottom, above = r.top;
            var y = below >= above ? r.bottom + gap : r.top - th - gap;
            tip.style.left = Math.round(clampX(r.left + (r.width - tw) / 2)) + 'px';
            tip.style.top = Math.round(clampY(y)) + 'px';
        }

        var mx = -1, my = -1;
        var pendingEl = null;
        var guard = 0;

        document.addEventListener('mousemove', function (e) { mx = e.clientX; my = e.clientY; }, true);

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
            var el = e.target && e.target.closest ? e.target.closest('[title],[data-tip]') : null;
            if (!el) {
                if (current && (!current.isConnected || !(current.contains && current.contains(e.target)))) { hide(); }
                return;
            }
            if (el === current) { return; }
            var text = textOf(el);
            if (!text) { hide(); return; }
            clearTimeout(timer);
            pendingEl = el;
            timer = setTimeout(function () { show(el, text); }, 320);
        }, true);

        document.addEventListener('mouseout', function (e) {
            var to = e.relatedTarget;
            if (current) {
                if (to && current.contains && current.contains(to)) { return; }
                hide();
                return;
            }
            if (pendingEl && !(to && pendingEl.contains && pendingEl.contains(to))) {
                clearTimeout(timer);
                pendingEl = null;
            }
        }, true);

        document.addEventListener('mousedown', hide, true);
        document.addEventListener('scroll', hide, true);
        window.addEventListener('blur', hide);
        A.on('nui:close', hide);
        A.on('shell:rebuilt', hide);
    }());

    /* ==========================================================
       8b. GUIDANCE BLOCKS + injected baseline CSS
       The row grammar, tabs, groups, notes, blocked cards, step strips and
       disclosures ship with their look injected after every stylesheet, so
       a panel built from them is correct whatever the CSS build is.
       ========================================================== */

    var GUIDE_CSS = [
        '.row{display:grid;grid-template-columns:var(--row-lab,96px) minmax(0,1fr);',
        'align-items:center;gap:4px 10px;min-height:30px;min-width:0}',
        '.row-l{align-self:center;font-size:var(--fs-sm);letter-spacing:.05em;',
        'line-height:1.25;color:var(--text-3);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
        '.row-c > .num,.row-c > .seg,.row-c > .slider,.row-c > .color,.row-c > .dd,.row-c > .txt{flex:1 1 0}',
        '.row-h{white-space:normal;line-height:1.4}',
        '.mbx-help{font-family:var(--font);font-size:10.5px;letter-spacing:0;text-transform:none;color:var(--text-4)}',
        '.mbx-grp:not(.help-on) .row-help{display:none}',
        '.mbx-tabs{display:flex;align-items:stretch;gap:3px;min-width:0;height:34px;padding:3px;',
        'border:1px solid var(--line-1);border-radius:999px;background:rgb(var(--surface-2-rgb) / .97)}',
        '.mbx-tab{position:relative;display:flex;align-items:center;justify-content:center;gap:6px;flex:1 1 0;',
        'min-width:0;padding:0 8px;border:0;background:none;border-radius:999px;cursor:pointer;',
        'font-size:var(--fs-xs);letter-spacing:.1em;color:var(--text-3);',
        'transition:color var(--fast) var(--ease),background var(--fast) var(--ease)}',
        '.mbx-tab-i{display:flex;flex:none;color:currentColor}',
        '.mbx-tab-l{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
        '.mbx-tab:hover{color:var(--text-1);background:var(--surface-3)}',
        '.mbx-tab.active{color:var(--brand-ink);background:var(--brand-500)}',
        '.mbx-grp{display:flex;flex-direction:column;min-width:0}',
        '.mbx-grp + .mbx-grp{margin-top:6px;padding-top:6px;border-top:1px solid var(--line-1)}',
        '.mbx-grp-h{display:flex;align-items:center;gap:6px;min-width:0;height:22px;cursor:pointer;user-select:none}',
        '.mbx-grp-t{flex:1;min-width:0;font-size:var(--fs-xs);letter-spacing:var(--track-label);color:var(--text-4);',
        'white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
        '.mbx-grp-c{display:flex;flex:none;color:var(--text-5);transition:transform var(--fast) var(--ease)}',
        '.mbx-grp.closed .mbx-grp-c{transform:rotate(-90deg)}',
        '.mbx-grp-x{display:flex;align-items:center;gap:3px;flex:none;cursor:default}',
        '.mbx-grp-q{display:flex;align-items:center;justify-content:center;flex:none;width:15px;height:15px;padding:0;',
        'border:1px solid var(--line-2);border-radius:var(--r-1);background:none;color:var(--text-5);font-size:var(--fs-xs);cursor:pointer}',
        '.mbx-grp-q.on{color:var(--brand-400);background:var(--brand-a10);border-color:var(--brand-a40)}',
        '.mbx-grp-b{display:flex;flex-direction:column;gap:6px;padding:5px 0 2px;min-width:0}',
        '.mbx-grp.closed > .mbx-grp-b{display:none}',
        '.mbx-note{display:flex;align-items:flex-start;gap:7px;padding:7px 8px;border:1px solid var(--line-1);',
        'border-left:2px solid var(--line-3);border-radius:var(--r-1);background:rgb(var(--surface-2-rgb) / .55)}',
        '.mbx-note-i{display:flex;flex:none;margin-top:1px;color:var(--text-4)}',
        '.mbx-note-c{display:flex;flex-direction:column;gap:4px;min-width:0;flex:1}',
        '.mbx-note-h{font-family:var(--mono);font-size:var(--fs-xs);font-weight:500;text-transform:uppercase;',
        'letter-spacing:var(--track-label);color:var(--text-3)}',
        '.mbx-note-p{font-size:11px;line-height:1.45;color:var(--text-3)}',
        '.mbx-note-x{display:flex;flex:none;align-items:center;justify-content:center;width:16px;height:16px;',
        'color:var(--text-5);border-radius:var(--r-1);border:0;background:none;cursor:pointer}',
        '.mbx-note.k-tip{border-left-color:var(--brand)}.mbx-note.k-tip .mbx-note-i{color:var(--brand)}',
        '.mbx-note.k-warn{border-left-color:var(--warn)}.mbx-note.k-warn .mbx-note-i{color:var(--warn)}',
        '.mbx-note.k-info{border-left-color:var(--info)}.mbx-note.k-info .mbx-note-i{color:var(--info)}',
        '.mbx-note.k-danger{border-left-color:var(--red)}.mbx-note.k-danger .mbx-note-i{color:var(--red)}',
        '.mbx-block{display:flex;flex-direction:column;gap:8px;padding:9px 9px 10px;border:1px solid var(--line-2);',
        'border-left:2px solid var(--brand);border-radius:var(--r-2);background:rgb(var(--surface-2-rgb) / .6)}',
        '.mbx-block-h{display:flex;align-items:center;gap:6px;min-width:0}',
        '.mbx-block-i{display:flex;flex:none;color:var(--brand)}',
        '.mbx-block-t{flex:1;min-width:0;font-size:12.5px;color:var(--text-1);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
        '.mbx-block-x{font-size:11px;line-height:1.5;color:var(--text-3)}',
        '.mbx-block-a{display:flex;gap:4px}.mbx-block-a .btn{flex:1 1 auto}',
        '.mbx-steps{display:flex;align-items:stretch;gap:3px;min-width:0}',
        '.mbx-step{display:flex;align-items:center;gap:5px;flex:1 1 0;min-width:0;height:22px;padding:0 6px;',
        'border:1px solid var(--line-1);border-radius:var(--r-1);background:rgb(var(--surface-2-rgb) / .45)}',
        '.mbx-step-n{display:flex;align-items:center;justify-content:center;flex:none;width:11px;font-family:var(--mono);',
        'font-size:var(--fs-xs);color:var(--text-5)}',
        '.mbx-step-l{min-width:0;font-family:var(--mono);font-size:var(--fs-xs);font-weight:500;text-transform:uppercase;',
        'letter-spacing:var(--track-label);color:var(--text-4);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}',
        '.mbx-step.done .mbx-step-n,.mbx-step.done .mbx-step-l{color:var(--text-3)}',
        '.mbx-step.on{border-color:var(--brand-500);background:var(--brand-500)}',
        '.mbx-step.on .mbx-step-n,.mbx-step.on .mbx-step-l{color:var(--brand-ink)}',
        '.mbx-disc{display:flex;flex-direction:column;border-top:1px solid var(--line-1);margin-top:2px;padding-top:2px}',
        '.mbx-disc-h{display:flex;align-items:center;gap:5px;width:100%;height:22px;padding:0 2px;color:var(--text-4);background:none;border:0}',
        '.mbx-disc-h:hover{color:var(--brand)}',
        '.mbx-disc-l{font-size:var(--fs-xs);letter-spacing:var(--track-label)}',
        '.mbx-disc-c{display:flex;transform:rotate(-90deg);transition:transform var(--fast) var(--ease)}',
        '.mbx-disc.open .mbx-disc-c{transform:rotate(0)}',
        '.mbx-disc-b{display:flex;flex-direction:column;gap:6px;padding:6px 0 2px}',
        '.mbx-disc:not(.open) > .mbx-disc-b{display:none}'
    ].join('');

    (function injectGuideCss() {
        if (document.getElementById('hc-guide-css')) { return; }
        var host = document.head || document.documentElement;
        if (!host) { return; }
        var tag = document.createElement('style');
        tag.id = 'hc-guide-css';
        tag.textContent = GUIDE_CSS;
        host.appendChild(tag);
    }());

    var NOTE_ICON = { info: 'info', tip: 'zap', warn: 'warn', help: 'help', ok: 'check', danger: 'alert' };

    A.note = function (o) {
        if (typeof o === 'string') { o = { text: o }; }
        o = o || {};
        var kind = NOTE_ICON[o.kind] ? o.kind : 'info';
        var key = o.dismissKey ? 'hc_note_' + slug(o.dismissKey) : null;
        var p = A.el('div', { cls: 'mbx-note-p', text: o.text === undefined ? '' : String(o.text), raw: !!o.raw });
        var node = A.el('div', { cls: 'mbx-note k-' + kind + (o.cls ? ' ' + o.cls : '') }, [
            A.el('span', { cls: 'mbx-note-i', html: A.icon(o.icon || NOTE_ICON[kind], 13) }),
            A.el('div', { cls: 'mbx-note-c' }, [
                o.title ? A.el('div', { cls: 'mbx-note-h', text: String(o.title) }) : null,
                p,
                o.body || null,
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
                cls: 'mbx-note-x', attrs: { type: 'button', 'aria-label': A.t('Dismiss') },
                title: 'Hide this', html: A.icon('x', 11)
            });
            x.addEventListener('click', function () { node.dismiss(); });
            node.appendChild(x);
            if (lsGet(key, false)) { node.classList.add('u-hidden'); }
        }
        node.setText = function (t) { p.textContent = String(t === undefined ? '' : t); return node; };
        return node;
    };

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

    A.steps = function (list, currentId) {
        var items = [];
        var node = A.el('div', { cls: 'mbx-steps' });
        (Array.isArray(list) ? list : []).forEach(function (s, i) {
            var n = A.el('span', { cls: 'mbx-step-n', text: String(i + 1), raw: true });
            var el = A.el('div', { cls: 'mbx-step', data: { id: String(s.id) }, title: s.title || '' }, [
                n, A.el('span', { cls: 'mbx-step-l', text: String(s.label === undefined ? s.id : s.label) })
            ]);
            items.push({ id: String(s.id), el: el, n: n });
            node.appendChild(el);
        });
        node.setCurrent = function (id) {
            var cur = -1, i;
            for (i = 0; i < items.length; i++) { if (items[i].id === String(id)) { cur = i; break; } }
            for (i = 0; i < items.length; i++) {
                var done = cur >= 0 && i < cur;
                items[i].el.classList.toggle('on', i === cur);
                items[i].el.classList.toggle('done', done);
                if (done) { items[i].n.innerHTML = A.icon('check', 11); }
                else { items[i].n.textContent = String(i + 1); }
            }
            return node;
        };
        node.setCurrent(currentId);
        return node;
    };

    A.disclosure = function (o) {
        o = o || {};
        var label = o.label === undefined ? 'ADVANCED' : String(o.label);
        var key = 'hc_disc_' + slug(o.key || label);
        var open = !!lsGet(key, !!o.open);
        var chev = A.el('span', { cls: 'mbx-disc-c', html: A.icon('chevron-down', 12) });
        var head = A.el('button', {
            cls: 'mbx-disc-h u-mono', attrs: { type: 'button', 'aria-expanded': open ? 'true' : 'false' },
            title: o.title || 'Show the rest of the settings'
        }, [chev, A.el('span', { cls: 'mbx-disc-l', text: label })]);
        var body = A.el('div', { cls: 'mbx-disc-b' }, o.body || null);
        var node = A.el('div', { cls: 'mbx-disc' + (o.cls ? ' ' + o.cls : '') }, [head, body]);
        function paint() {
            node.classList.toggle('open', open);
            head.setAttribute('aria-expanded', open ? 'true' : 'false');
        }
        head.addEventListener('click', function (e) {
            e.preventDefault(); e.stopPropagation();
            open = !open; paint(); lsSet(key, open);
        });
        paint();
        node.body = body;
        node.add = function (kids) { appendChildren(body, kids); return node; };
        node.setOpen = function (v) { open = !!v; paint(); lsSet(key, open); return node; };
        node.isOpen = function () { return open; };
        return node;
    };

    var HELP_PREFIX = 'hc_help_';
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
        var storeKey = o.key ? 'hc_tabs_' + slug(o.key) : null;
        var ids = items.map(function (it) { return String(it.id); });
        var value = String(o.value === undefined || o.value === null ? '' : o.value);
        if (storeKey) {
            var saved = lsGet(storeKey, null);
            if (saved !== null && ids.indexOf(String(saved)) >= 0 && !o.value) { value = String(saved); }
        }
        if (ids.indexOf(value) < 0) { value = ids.length ? ids[0] : ''; }
        var node = A.el('div', { cls: 'mbx-tabs' + (o.cls ? ' ' + o.cls : ''), attrs: { role: 'tablist' } });
        items.forEach(function (it) {
            var b = A.el('button', {
                cls: 'mbx-tab u-mono',
                attrs: { type: 'button', role: 'tab', 'data-v': String(it.id), 'aria-selected': 'false' },
                title: it.title || ''
            }, [
                it.icon ? A.el('span', { cls: 'mbx-tab-i', html: A.icon(it.icon, 12) }) : null,
                A.el('span', { cls: 'mbx-tab-l', text: String(it.label === undefined ? it.id : it.label) }),
                it.count !== undefined ? A.el('span', { cls: 'mbx-tab-n u-mono', text: String(it.count), raw: true }) : null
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
            value = next; paint();
            if (storeKey) { lsSet(storeKey, value); }
            if (!silent && o.onChange) { o.onChange(value); }
            return node;
        };
        node.getValue = function () { return value; };
        node.setCount = function (id, n) {
            var b = A.$('.mbx-tab[data-v="' + id + '"] .mbx-tab-n', node);
            if (b) { b.textContent = String(n); }
            return node;
        };
        paint();
        return node;
    };

    A.group = function (o) {
        o = o || {};
        var title = String(o.title === undefined ? '' : o.title);
        var gkey = slug(o.key || title) || 'group';
        var openKey = 'hc_grp_' + gkey;
        var open = lsGet(openKey, o.open === undefined ? true : !!o.open) === true;
        var helpOn = A.helpVisible(gkey);

        var chev = A.el('span', { cls: 'mbx-grp-c', html: A.icon('chevron-down', 12) });
        var titleEl = A.el('span', { cls: 'mbx-grp-t u-mono', text: title.toUpperCase() });
        var help = A.el('button', {
            cls: 'mbx-grp-q u-mono', attrs: { type: 'button', 'aria-pressed': 'false' },
            text: '?', raw: true, title: 'Show what these controls do'
        });
        var head = A.el('div', { cls: 'mbx-grp-h', attrs: { role: 'button', tabindex: '0', 'aria-expanded': 'true' } },
            [chev, titleEl, o.tools ? A.el('div', { cls: 'mbx-grp-x' }, o.tools) : null, help]);
        var body = A.el('div', { cls: 'mbx-grp-b' }, o.body || null);
        var node = A.el('div', { cls: 'mbx-grp' + (o.cls ? ' ' + o.cls : ''), data: { grp: gkey } }, [head, body]);

        function paintOpen() { node.classList.toggle('closed', !open); head.setAttribute('aria-expanded', open ? 'true' : 'false'); }
        function paintHelp() {
            node.classList.toggle('help-on', helpOn);
            help.classList.toggle('on', helpOn);
            help.setAttribute('aria-pressed', helpOn ? 'true' : 'false');
        }
        function paintHelpBtn() {
            var has = o.help === true || (o.help !== false && !!A.$('.row-help', body));
            help.classList.toggle('u-hidden', !has);
        }
        function toggle() { open = !open; paintOpen(); lsSet(openKey, open); }
        head.addEventListener('click', function (e) {
            if (e.target && e.target.closest && e.target.closest('.mbx-grp-q, .mbx-grp-x')) { return; }
            toggle();
        });
        head.addEventListener('keydown', function (e) {
            if (e.target !== head) { return; }
            if (e.key !== 'Enter' && e.key !== ' ') { return; }
            e.preventDefault(); e.stopPropagation(); toggle();
        });
        help.addEventListener('click', function (e) { e.stopPropagation(); helpOn = A.helpVisible(gkey, !helpOn); paintHelp(); });
        paintOpen(); paintHelp(); paintHelpBtn();
        node.head = head; node.body = body;
        node.add = function (kids) { appendChildren(body, kids); paintHelpBtn(); return node; };
        node.setOpen = function (v) { open = !!v; paintOpen(); lsSet(openKey, open); return node; };
        node.isOpen = function () { return open; };
        node.refresh = function () { paintHelpBtn(); return node; };
        return node;
    };

    /* ==========================================================
       9. KEY REGISTRY (rebindable, persisted)
       Camera keys are only forwarded while the freecam is on.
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

    var binds = {}, defs = {}, order = [];
    var pressed = Object.create(null);
    var camSeq = 0;
    var captureCb = null;

    function saveBinds() {
        var out = {};
        order.forEach(function (a) {
            if (binds[a] && binds[a] !== comboFromDef(defs[a])) { out[a] = binds[a]; }
        });
        lsSet('hc_binds', out);
        A.state.binds = out;
        return out;
    }

    function freecamOn() { return !!(A.state.camera && A.state.camera.free); }

    A.keys = {
        register: function (action, d) {
            d = d || {};
            defs[action] = d;
            if (order.indexOf(action) < 0) { order.push(action); }
            var saved = lsGet('hc_binds', {});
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
                A.send('hc:key', { act: act, down: false, seq: camSeq });
            });
        },
        match: function (e) {
            var combo = comboOf(e), hit = [];
            for (var i = 0; i < order.length; i++) {
                if (binds[order[i]] === combo) { hit.push(order[i]); }
            }
            return hit;
        }
    };

    function camActionFor(e) {
        if (!freecamOn()) { return null; }
        var k = keyName(e);
        for (var i = 0; i < order.length; i++) {
            var a = order[i];
            if (!defs[a].cam) { continue; }
            var combo = binds[a];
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
            e.preventDefault(); e.stopPropagation();
            return;
        }
        if (isTypingTarget(e.target)) { return; }
        if (!A.state.open) { return; }

        var cam = camActionFor(e);
        if (cam) {
            if (!pressed[cam]) {
                pressed[cam] = true;
                camSeq += 1;
                A.send('hc:key', { act: cam, down: true, seq: camSeq });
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
            e.preventDefault(); e.stopPropagation();
            try { d.run(e); } catch (err) { console.error(A.tag + ' bind "' + hits[i] + '"', err); }
            return;
        }
    }

    function onKeyUp(e) {
        if (captureCb) { e.preventDefault(); return; }
        var k = keyName(e);
        /* release by key, regardless of the freecam gate: a key that went
           down while the cam was on must never stay latched */
        for (var i = 0; i < order.length; i++) {
            var a = order[i];
            if (!defs[a].cam) { continue; }
            var combo = binds[a];
            if ((combo === k || combo.split('+').pop() === k) && pressed[defs[a].cam]) {
                pressed[defs[a].cam] = false;
                camSeq += 1;
                A.send('hc:key', { act: defs[a].cam, down: false, seq: camSeq });
                e.preventDefault();
            }
        }
    }

    function registerCameraKeys() {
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
            A.keys.register(c[0], { def: c[1], label: c[2], group: 'Freecam', cam: c[3] });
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
            try { c.run(); } catch (e) { console.error(A.tag + ' command "' + id + '"', e); }
            return true;
        },
        search: function (q) {
            var out = [];
            commands.forEach(function (c) {
                if (c.when && !c.when()) { return; }
                var s = Math.max(A.fuzzy(q, A.t(c.label)), A.fuzzy(q, c.group + ' ' + c.label));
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
        if (kind === 'ok') { kind = 'success'; }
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
        closeDd();
        var prevFocus = document.activeElement;
        var resolved = false;

        var closeBtn = A.el('button', {
            cls: 'modal-x', attrs: { type: 'button', 'aria-label': A.t('Close') },
            title: 'Close  ESC', html: A.icon('x', 14)
        });
        var head = A.el('div', { cls: 'modal-h' }, [
            o.icon ? A.el('span', { cls: 'modal-i', html: A.icon(o.icon, 15) }) : null,
            A.el('span', { cls: 'modal-t u-disp', text: o.title || '', raw: !!o.rawTitle }),
            o.sub ? A.el('span', { cls: 'modal-sub u-mono', text: o.sub }) : null,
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
            if (e.key === 'Escape') {
                if (ddOpen) { closeDd(); e.preventDefault(); e.stopPropagation(); return; }
                e.preventDefault(); e.stopPropagation(); close(o.escValue);
            }
            else if (e.key === 'Enter' && !isTypingTarget(e.target) && o.onEnter) {
                e.preventDefault(); e.stopPropagation(); o.onEnter(close);
            } else { e.stopPropagation(); }
        }

        (o.actions || []).forEach(function (a) {
            var b = A.btn({
                label: a.label, icon: a.icon, kind: a.kind || 'ghost', cls: a.cls,
                onClick: function () { if (a.run) { a.run(close); } else { close(a.value); } }
            });
            if (a.left) { b.classList.add('modal-f-left'); }
            foot.appendChild(b);
        });
        if (!foot.children.length) { foot.classList.add('u-hidden'); }

        closeBtn.addEventListener('click', function () { close(o.escValue); });
        wrap.addEventListener('mousedown', function (e) {
            if (e.target === wrap && o.dismiss !== false) { close(o.escValue); }
        });
        document.addEventListener('keydown', onKey, true);

        root.appendChild(wrap);
        var api = { el: wrap, card: card, body: body, foot: foot, head: head, close: close };
        modalStack.push(api);

        var focusTarget = o.focus || (o.autoFocus === false ? null : A.$('input,textarea,button', card));
        if (focusTarget && focusTarget.focus) { setTimeout(function () { focusTarget.focus(); }, 20); }
        A.emit('modal:open', { id: o.id || null });
        return api;
    };

    A.confirm = function (title, text, o) {
        o = o || {};
        return new Promise(function (resolve) {
            var done = false;
            function finish(v) { if (!done) { done = true; resolve(!!v); } }
            var m = A.modal({
                title: title || 'Are you sure?',
                cls: 'modal-ask',
                icon: o.icon || 'help',
                escValue: false,
                body: A.el('p', { cls: 'modal-txt', text: text || '' }),
                actions: [
                    { label: o.cancel || 'Cancel', kind: 'quiet', run: function (close) { close(false); } },
                    { label: o.ok || 'Confirm', kind: o.danger ? 'danger' : 'primary', icon: o.okIcon, run: function (close) { close(true); } }
                ],
                onEnter: function (close) { close(true); },
                onClose: finish
            });
            if (!m.el) { finish(false); }
        });
    };

    A.prompt = function (title, placeholder, value, o) {
        o = o || {};
        return new Promise(function (resolve) {
            var done = false;
            function finish(v) { if (!done) { done = true; resolve(v === undefined ? null : v); } }
            var input = A.el('input', {
                cls: 'modal-in',
                attrs: { type: 'text', spellcheck: 'false', autocomplete: 'off', placeholder: placeholder ? A.t(placeholder) : '', maxlength: o.maxlength || 64 }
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
                body: A.el('div', { cls: 'modal-stack' }, [o.text ? A.el('p', { cls: 'modal-txt', text: o.text }) : null, input]),
                actions: [
                    { label: 'Cancel', kind: 'quiet', run: function (close) { close(null); } },
                    { label: o.ok || 'OK', kind: 'primary', run: function (close) { close(input.value.trim() || null); } }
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
    A.dropdownOpen = function () { return ddOpen !== null; };

    /* ==========================================================
       12. THEME
       ========================================================== */

    function hexToHsl(hex) {
        var rgb = hexToRgb(hex) || [10, 10, 11];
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

    var SURFACE_L = [0.041, 0.075, 0.104, 0.141, 0.169, 0.227];
    var LINE_L = [0.125, 0.169, 0.227, 0.312];

    A.themeDefaults = { accent: '#1F5EFF', surface: '#0A0A0B', radius: 8, alpha: 0.97 };

    A.applyTheme = function (settings) {
        settings = settings || {};
        var root = document.documentElement;
        var set = function (k, v) { root.style.setProperty(k, v); };

        if (settings.accent) {
            var acc = hexToRgb(settings.accent);
            if (acc) {
                set('--brand', rgbToHex(acc));
                set('--brand-rgb', acc.join(' '));
                set('--brand-ink', luminance(acc) > 0.55 ? '#0A0A0B' : '#FFFFFF');
                set('--brand-500', rgbToHex(acc));
                if (rgbToHex(acc).toUpperCase() === '#1F5EFF') {
                    set('--brand-600', '#0048F0');
                    set('--brand-400', '#5C7AFF');
                    set('--brand-300', '#859BFF');
                } else {
                    set('--brand-600', rgbToHex([Math.round(acc[0] * 0.72), Math.round(acc[1] * 0.72), Math.round(acc[2] * 0.86)]));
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
                [['#0A0A0B', '10 10 11'], ['#131314', '19 19 20'], ['#1A1A1B', '26 26 27'],
                 ['#232325', '35 35 37'], ['#2A2A2D', '42 42 45'], ['#38383C', '56 56 60']
                ].forEach(function (s, i) {
                    set('--surface-' + i, s[0]);
                    set('--surface-' + i + '-rgb', s[1]);
                });
                ['#1F1F21', '#2A2A2D', '#38383C', '#4D4D52'].forEach(function (hex, i) { set('--line-' + (i + 1), hex); });
            } else {
                var hsl = hexToHsl(settings.surface);
                var hue = hsl[0], sat = clamp(hsl[1], 0, 0.22);
                SURFACE_L.forEach(function (l, i) {
                    var rgb = hslToRgb(hue, sat, l);
                    set('--surface-' + i, rgbToHex(rgb));
                    set('--surface-' + i + '-rgb', rgb.join(' '));
                });
                LINE_L.forEach(function (l, i) { set('--line-' + (i + 1), rgbToHex(hslToRgb(hue, clamp(sat * 0.8, 0, 0.18), l))); });
            }
        }

        if (settings.radius !== undefined && settings.radius !== null) {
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

        A.state.settings = Object.assign({}, A.state.settings, settings);
        A.emit('theme:applied', settings);
    };

    /* The saved theme wins over the config default, and the first paint
       comes from localStorage so the chrome never flashes stock blue. */
    A.loadTheme = function (configTheme) {
        var saved = lsGet('hc_theme', null) || {};
        var merged = Object.assign({}, A.themeDefaults, configTheme || {}, saved);
        A.applyTheme(merged);
        return merged;
    };
    A.saveTheme = function (patch) {
        var saved = Object.assign({}, lsGet('hc_theme', null) || {}, patch || {});
        lsSet('hc_theme', saved);
        A.applyTheme(saved);
        A.send('hc:settings', { prefs: Object.assign({}, A.state.settings, { theme: saved }) });
        return saved;
    };

    /* ==========================================================
       13. WORLD CURSOR FORWARDING  (#capture)  ->  hc:mouse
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

    /* The move stream is the busiest sender and it is IDEMPOTENT: only the
       latest position matters. It never stacks fetches: while one is still
       unanswered the newest position waits in `queued` and goes out the
       moment the answer lands. Clicks are sent straight away. */
    /* ⚠ The DELTAS are not idempotent. A right-drag look is the SUM of every
       movementX/Y since the last send; keeping only the newest event's delta
       threw most of the motion away, so the camera barely turned and the
       default follow angle (a little towards the ground) never changed. The
       position is the latest one, the deltas accumulate until they go out. */
    var moveBusy = false;
    var moveLatest = null;
    var moveAcc = { dx: 0, dy: 0 };
    function flushMove() {
        if (!moveLatest || moveBusy) { return; }
        var p = moveLatest;
        moveLatest = null;
        p.dx = moveAcc.dx;
        p.dy = moveAcc.dy;
        moveAcc.dx = 0;
        moveAcc.dy = 0;
        moveBusy = true;
        A.send('hc:mouse', p).then(function () {
            moveBusy = false;
            if (moveLatest) { flushMove(); }
        });
    }
    var flushMoveSoon = A.throttle(flushMove, 16);
    function sendMove(p) {
        moveAcc.dx += Number(p.dx) || 0;
        moveAcc.dy += Number(p.dy) || 0;
        moveLatest = p;
        if (moveBusy) { return; }
        /* Looking has to feel immediate: no throttle while the button is held. */
        if (lookOn) { flushMove(); } else { flushMoveSoon(); }
    }

    var lookOn = false;
    var lookStrikes = 0;

    function setDragging(on) { document.body.classList.toggle('hc-drag', !!on); }

    function setLook(on) {
        on = !!on;
        if (on === lookOn) { return; }
        lookOn = on;
        lookStrikes = 0;
        document.body.classList.toggle('hc-look', on);
    }
    A.looking = function () { return lookOn; };

    function wireCapture() {
        var cap = A.$('#capture');
        if (!cap) { return; }
        var down = { active: false, button: -1, t: 0, px: 0, py: 0 };

        cap.addEventListener('mousemove', function (e) {
            readMods(e);
            if (e.buttons === 0) {
                if (lookOn) {
                    lookStrikes += 1;
                    if (lookStrikes >= 3) { setLook(false); A.send('hc:mouse', { type: 'up', x: 0.5, y: 0.5, button: 2 }); }
                } else {
                    if (down.active) { down.active = false; down.button = -1; }
                    setDragging(false);
                }
            } else if (lookOn) { lookStrikes = 0; }
            var p = norm(e);
            A.state.screen = { x: p.x, y: p.y, px: e.clientX, py: e.clientY };
            sendMove({
                type: 'move', x: p.x, y: p.y,
                dx: e.movementX || 0, dy: e.movementY || 0,
                button: lookOn ? 2 : (down.active ? down.button : -1),
                ctrl: !!e.ctrlKey, shift: !!e.shiftKey, alt: !!e.altKey
            });
        });

        window.addEventListener('blur', function () { setLook(false); setDragging(false); });
        document.addEventListener('visibilitychange', function () {
            if (document.hidden) { setLook(false); setDragging(false); }
        });

        cap.addEventListener('mousedown', function (e) {
            readMods(e);
            closeDd();
            var p = norm(e);
            down.active = true; down.button = e.button; down.t = Date.now();
            down.px = e.clientX; down.py = e.clientY;
            if (e.button === 2) { setLook(true); }
            setDragging(true);
            A.send('hc:mouse', {
                type: 'down', x: p.x, y: p.y, button: e.button,
                ctrl: !!e.ctrlKey, shift: !!e.shiftKey, alt: !!e.altKey
            });
            A.emit('world:down', { button: e.button });
            e.preventDefault();
        });

        window.addEventListener('mouseup', function (e) {
            if (e.button === 2) { setLook(false); }
            setDragging(false);
            if (!down.active) { return; }
            readMods(e);
            var p = norm(e);
            var moved = Math.abs(e.clientX - down.px) > 4 || Math.abs(e.clientY - down.py) > 4;
            A.send('hc:mouse', {
                type: 'up', x: p.x, y: p.y, button: e.button, moved: moved,
                ctrl: !!e.ctrlKey, shift: !!e.shiftKey, alt: !!e.altKey
            });
            A.emit('world:up', { button: e.button, moved: moved, x: p.x, y: p.y, px: e.clientX, py: e.clientY });
            down.active = false;
            down.button = -1;
        });

        cap.addEventListener('wheel', function (e) {
            readMods(e);
            var p = norm(e);
            A.send('hc:mouse', {
                type: 'wheel', x: p.x, y: p.y, delta: e.deltaY < 0 ? 1 : -1,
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

    /* Turning the freecam off releases every held key. */
    A.on('state:camera', function (c) { if (!c || !c.free) { A.keys.releaseAll(); } });

    /* ==========================================================
       13b. TYPING GUARD  ->  hc:typing
       While a text field has focus the game must hear nothing, or typing a
       name opens the chat on T. Lua drops keep-input while `on` is true.
       ========================================================== */

    var typingNow = false;

    function typingWanted() {
        return isTypingTarget(document.activeElement) || A.keys.armed === true;
    }

    function setTyping(on) {
        on = !!on;
        if (on === typingNow) { return; }
        typingNow = on;
        if (on) { A.keys.releaseAll(); }
        A.send('hc:typing', { on: on });
    }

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
        A.on('nui:close', function () { setTyping(false); });
    }

    /* ==========================================================
       14. BLUEPRINT HELPERS (A.hc)
       Pure functions over the blueprint and the config subset. The
       validator mirrors HCSchema.Validate strict rules so the LIVE card
       and the step strip agree with the server.
       ========================================================== */

    function cfg() { return A.state.config || {}; }

    function listById(list, key) {
        var m = Object.create(null);
        (list || []).forEach(function (r) { if (r && r[key || 'id'] !== undefined) { m[String(r[key || 'id'])] = r; } });
        return m;
    }

    var catCache = null, catSrc = null;
    var typeCache = null, typeSrc = null;

    function isZero(p) {
        if (!p) { return true; }
        return Math.abs(Number(p.x) || 0) < 0.001 && Math.abs(Number(p.y) || 0) < 0.001 && Math.abs(Number(p.z) || 0) < 0.001;
    }

    A.hc = {
        cats: function () { return cfg().categories || []; },
        cat: function (id) {
            var list = A.hc.cats();
            if (list !== catSrc) { catSrc = list; catCache = listById(list); }
            return catCache[String(id)] || catCache.custom || { id: 'custom', label: 'Custom', icon: 'flag', color: [244, 244, 245] };
        },
        types: function () { return cfg().stageTypes || []; },
        type: function (id) {
            var list = A.hc.types();
            if (list !== typeSrc) { typeSrc = list; typeCache = listById(list); }
            return typeCache[String(id)] || null;
        },
        typeIcon: function (id) {
            var d = A.hc.type(id);
            return (d && d.icon) || 'layers';
        },
        typeLabel: function (id) {
            var d = A.hc.type(id);
            return (d && d.label) || String(id || '');
        },
        icon: function (bp) {
            if (!bp) { return 'flag'; }
            if (bp.icon && A.hasIcon(bp.icon)) { return bp.icon; }
            return A.hc.cat(bp.category).icon || 'flag';
        },
        catColor: function (id) {
            var c = A.hc.cat(id).color || [31, 94, 255];
            return 'rgb(' + c[0] + ',' + c[1] + ',' + c[2] + ')';
        },
        isZero: isZero,
        itemLabel: function (name) {
            var items = A.state.items || {};
            return items[name] || name || '';
        },
        /* The money "items" the runtime pays straight into an account. They
           are always available, whatever the inventory holds. */
        cashItems: [
            { v: 'money', label: 'Cash', hint: 'paid as cash' },
            { v: 'bank', label: 'Bank', hint: 'paid into the bank' },
            { v: 'black_money', label: 'Dirty money', hint: 'paid as dirty money' }
        ],
        /* Money first, then every item this server actually has. `extra` is
           a name already stored that the server does not know: it is kept in
           the list, flagged, so an old blueprint is not silently rewritten. */
        itemOptions: function (extra) {
            var items = A.state.items || {};
            var out = A.hc.cashItems.map(function (c) {
                return { v: c.v, label: c.label, hint: c.hint, icon: 'cash', raw: true };
            });
            Object.keys(items).sort(function (a, b) {
                return String(items[a] || a).toLowerCase() < String(items[b] || b).toLowerCase() ? -1 : 1;
            }).forEach(function (k) {
                out.push({ v: k, label: items[k] || k, hint: k, raw: true });
            });
            if (extra && !A.hc.itemKnown(extra)) {
                out.push({ v: extra, label: extra, hint: 'not on this server', icon: 'alert', raw: true });
            }
            return out;
        },
        /* false when nothing on this server can hand the name out, which is
           exactly when a reward silently pays nothing. */
        itemKnown: function (name) {
            name = String(name || '');
            if (name === '') { return true; }
            for (var i = 0; i < A.hc.cashItems.length; i++) {
                if (A.hc.cashItems[i].v === name) { return true; }
            }
            return Object.prototype.hasOwnProperty.call(A.state.items || {}, name);
        },
        stageIndex: function (bp, id) {
            var st = (bp && bp.stages) || [];
            for (var i = 0; i < st.length; i++) { if (st[i].id === id) { return i; } }
            return -1;
        },
        stage: function (bp, id) {
            var i = A.hc.stageIndex(bp, id);
            return i >= 0 ? bp.stages[i] : null;
        },
        nextStageId: function (bp) {
            var used = Object.create(null), n = 1;
            ((bp && bp.stages) || []).forEach(function (s) { used[s.id] = true; });
            while (used['s_' + n]) { n += 1; }
            return 's_' + n;
        },
        /* mirrors HCSchema.NewStage */
        newStage: function (typeId, id) {
            var def = A.hc.type(typeId) || A.hc.type('lockpick') || { id: 'lockpick', label: 'Lockpick', minigame: 'lockpick', anim: 'lockpick', item: 'lockpick' };
            var p0 = function () { return { x: 0, y: 0, z: 0 }; };
            return {
                id: id || 's_1',
                type: def.id,
                label: def.label,
                hint: '',
                pos: p0(), heading: 0, radius: 1.5,
                item: def.item || '',
                consume: false,
                breakChance: 0,
                minigame: { id: def.minigame || 'none', difficulty: 2, provider: 'auto' },
                duration: 8,
                anim: def.anim || '',
                alarm: { chance: 0 },
                alert: { enabled: false, code: '', message: '' },
                loot: [],
                optional: false,
                timeLimit: 0,
                door: { model: '', pos: p0(), action: 'unlock' },
                prop: { model: '', pos: p0(), heading: 0, remove: true },
                target: { pos: p0(), radius: 3 },
                npc: { model: '', pos: p0(), heading: 0, drop: 'prop_poly_bag_money' },
                guards: [],
                cameras: [],
                vehicle: { model: '', pos: p0(), heading: 0, plate: '' },
                keypad: { code: '', reveal: 'stage' }
            };
        },
        payout: function (bp) {
            var lo = (bp && bp.rewards && bp.rewards.cash && Number(bp.rewards.cash.min)) || 0;
            var hi = (bp && bp.rewards && bp.rewards.cash && Number(bp.rewards.cash.max)) || 0;
            ((bp && bp.stages) || []).forEach(function (st) {
                (st.loot || []).forEach(function (l) {
                    if (l.name === 'money' || l.name === 'cash' || l.name === 'black_money') {
                        lo += (Number(l.min) || 0) * (Number(l.chance) || 0);
                        hi += Number(l.max) || 0;
                    }
                });
            });
            return [Math.floor(lo), Math.floor(hi)];
        },
        stagesWithoutPoint: function (bp) {
            var n = 0;
            ((bp && bp.stages) || []).forEach(function (st) {
                var d = A.hc.type(st.type);
                if (d && d.needsPoint && isZero(st.pos)) { n += 1; }
            });
            return n;
        },
        stageNeedsPoint: function (st) {
            var d = A.hc.type(st && st.type);
            return !!(d && d.needsPoint);
        },
        stageHasPoint: function (st, bp) {
            if (!st) { return false; }
            var d = A.hc.type(st.type);
            if (d && d.needsPoint) { return !isZero(st.pos); }
            if (st.type === 'escape') {
                var zone = !!(bp && bp.escape && bp.escape.enabled !== false && bp.escape.mode === 'zone');
                return !zone || !isZero(st.target && st.target.pos);
            }
            if (st.type === 'carry') { return !isZero(st.target && st.target.pos); }
            if (st.type === 'guards') { return (st.guards || []).length > 0; }
            if (st.type === 'cameras') { return (st.cameras || []).length > 0; }
            if (st.type === 'vehicle') { return !isZero(st.vehicle && st.vehicle.pos); }
            return true;
        },
        /* mirrors HCSchema.Validate(bp, strict) */
        validate: function (bp, strict) {
            var problems = [];
            function add(path, msg) { problems.push({ path: path, message: msg }); }
            if (!bp || typeof bp !== 'object') { add('', 'Not a blueprint.'); return problems; }
            if (!String(bp.name || '').trim()) { add('name', 'Give the heist a name.'); }
            var stages = Array.isArray(bp.stages) ? bp.stages : [];
            if (!stages.length) { add('stages', 'Add at least one stage.'); }
            if (strict) {
                if (bp.start && bp.start.mode !== 'item' && isZero(bp.start.pos)) { add('start.pos', 'Place the start point.'); }
                if (bp.start && bp.start.mode === 'item' && !bp.start.item) { add('start.item', 'Pick the item that starts the heist.'); }
                if (bp.escape && bp.escape.enabled && bp.escape.mode === 'zone' && isZero(bp.escape.pos)) { add('escape.pos', 'Place the escape zone.'); }
            }
            var keypadNeedsSearch = false;
            stages.forEach(function (st, i) {
                var def = A.hc.type(st.type);
                var path = 'stages[' + (i + 1) + ']';
                var n = i + 1, label = st.label || '';
                if (!def) { add(path + '.type', 'Unknown stage type.'); return; }
                if (strict && def.needsPoint && isZero(st.pos)) { add(path + '.pos', A.tf('Stage %s "%s" has no point yet.', n, label)); }
                if (st.type === 'door' && strict && (!st.door || !st.door.model || isZero(st.door.pos))) { add(path + '.door', A.tf('Stage %s "%s" needs a door. Use PICK DOOR.', n, label)); }
                if ((st.type === 'carry' || (st.type === 'escape' && bp.escape && bp.escape.mode === 'zone')) && strict && isZero(st.target && st.target.pos)) { add(path + '.target', A.tf('Stage %s "%s" needs a target point.', n, label)); }
                if (st.type === 'guards' && strict && !(st.guards || []).length) { add(path + '.guards', A.tf('Stage %s "%s" has no guards placed.', n, label)); }
                if (st.type === 'cameras' && strict && !(st.cameras || []).length) { add(path + '.cameras', A.tf('Stage %s "%s" has no cameras placed.', n, label)); }
                if (st.type === 'vehicle' && strict && (!st.vehicle || !st.vehicle.model || isZero(st.vehicle.pos))) { add(path + '.vehicle', A.tf('Stage %s "%s" needs a vehicle model and a spawn point.', n, label)); }
                /* a random code with no Search stage before it is the pad's own pin, shown at the pad */
            });
            if (bp.rewards && bp.rewards.cash && Number(bp.rewards.cash.max) === 0 && !(bp.rewards.items || []).length) {
                var any = stages.some(function (st) { return (st.loot || []).length > 0; });
                if (!any) { add('rewards', 'This heist pays nothing. Add cash, items or stage loot.'); }
            }
            return problems;
        },
        /* the five step-strip checks */
        steps: function (bp) {
            if (!bp) { return { overview: false, stages: false, security: false, rewards: false, access: false }; }
            var stages = bp.stages || [];
            var allPoints = stages.length > 0 && stages.every(function (st) { return A.hc.stageHasPoint(st, bp); });
            var startOk = bp.start && (bp.start.mode === 'item' ? !!bp.start.item : !isZero(bp.start.pos));
            var pay = A.hc.payout(bp);
            var crew = (bp.requirements && bp.requirements.crew) || { min: 1, max: 4 };
            return {
                overview: !!String(bp.name || '').trim() && !!startOk,
                stages: allPoints,
                security: !!(bp.police && bp.police.code) && !(bp.escape && bp.escape.enabled && bp.escape.mode === 'zone' && isZero(bp.escape.pos)),
                rewards: pay[1] > 0 || ((bp.rewards && bp.rewards.items) || []).length > 0,
                access: Number(crew.min) >= 1 && Number(crew.max) >= Number(crew.min)
            };
        }
    };

    /* ==========================================================
       15. BOOT
       ========================================================== */

    function boot() {
        registerCameraKeys();
        wireCapture();
        wireTypingGuard();
        document.addEventListener('keydown', onKeyDown, false);
        document.addEventListener('keyup', onKeyUp, false);
        A.loadTheme(null);
        A.ready = true;
        A.emit('core:ready', null);
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', boot);
    } else {
        boot();
    }

}(window, document));

/* ============================================================
   APEX EMERGENCY CREATOR, control head
   The siren controller on screen. Lua owns the truth (stage, siren,
   horn and the live controls of the apxec_ctl bag) and pushes it
   here; a click is shown at once and the next push corrects it.
   The structure is built once per shape (what the vehicle carries,
   the tab, the language); every push after that only relights keys,
   so a drag or a held horn is never cut by a rebuild.
   ============================================================ */
(function () {
    'use strict';

    var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'apex_emergencycreator';
    var root = document.getElementById('head');
    var P = null;              // last push from Lua
    var shapeKey = '';
    var tab = null;            // traffic | scene | board
    var R = {};                // element refs of the current build
    var anim = null;
    var hornDown = false;
    var draggingPad = false;
    var draft = { line1: '', line2: '', touched: false };

    function t(s) { return (window.EC && window.EC.t) ? window.EC.t(s) : s; }
    function post(name, data) {
        try { fetch('https://' + RES + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) }).catch(function () {}); } catch (e) {}
    }
    function h(tag, attrs, children) {
        var el = (tag === 'svg' || tag === 'use') ? document.createElementNS('http://www.w3.org/2000/svg', tag) : document.createElement(tag);
        attrs = attrs || {};
        Object.keys(attrs).forEach(function (k) {
            var v = attrs[k];
            if (v === null || v === undefined || v === false) return;
            if (k === 'class') el.setAttribute('class', v);
            else if (k === 'text') el.textContent = v;
            else if (k.indexOf('on') === 0 && typeof v === 'function') el.addEventListener(k.slice(2), v);
            else if (k === 'href' && tag === 'use') { el.setAttributeNS('http://www.w3.org/1999/xlink', 'href', v); el.setAttribute('href', v); }
            else if (k === 'style' && typeof v === 'object') Object.keys(v).forEach(function (p) { el.style.setProperty(p, v[p]); });
            else el.setAttribute(k, v);
        });
        (children || []).forEach(function (c) {
            if (c === null || c === undefined || c === false) return;
            el.appendChild(typeof c === 'string' || typeof c === 'number' ? document.createTextNode(String(c)) : c);
        });
        return el;
    }
    function icon(name) { return h('svg', {}, [h('use', { href: '#i-' + name })]); }
    function clear(el) { while (el.firstChild) el.removeChild(el.firstChild); return el; }

    /* ── the flash maths of client/math.lua, for the mini lightbar ── */
    function lit(mode, s, group) {
        if (!mode || mode === 'off') return false;
        if (mode === 'steady' || mode === 'beacon') return true;
        var phase = s % 1;
        if (mode === 'alternate') return Math.floor(phase * 2) === group;
        if (mode === 'double' || mode === 'triple') {
            var half = phase * 2;
            if (Math.floor(half) !== group) return false;
            var lp = half % 1, pulses = mode === 'double' ? 2 : 3;
            return lp < 0.80 && Math.floor(lp * (pulses * 2 / 0.80)) % 2 === 0;
        }
        if (mode === 'strobe') return Math.floor(s * 16 + group * 2) % 4 === 0;
        return false;
    }
    function trafficLit(mode, s, slot, n) {
        if (!mode || mode === 'off' || mode === 'auto') return false;
        if (mode === 'steady') return Math.floor(s * 2) % 2 === 0;
        var phase = s % 1, step = Math.floor(phase * (n + 1));
        if (mode === 'traffic_left') return step < n && slot >= n - 1 - step;
        if (mode === 'traffic_right') return step < n && slot <= step;
        if (mode === 'traffic_out') {
            var halfN = Math.ceil(n / 2), spread = Math.floor(phase * (halfN + 1));
            return spread < halfN && Math.abs(slot - (n - 1) / 2) <= spread + 0.5;
        }
        return false;
    }

    var PATTERN_LABEL = { steady: 'Steady', alternate: 'Alternate', double: 'Double', triple: 'Triple', strobe: 'Strobe', beacon: 'Rotating', own: 'Own' };
    var TRAFFIC_KEYS = [['auto', 'Auto', null], ['traffic_left', 'Left', 'arrow-l'], ['traffic_out', 'Split', 'arrow-out'], ['traffic_right', 'Right', 'arrow-r'], ['steady', 'Warn', 'warn-all'], ['off', 'Off', 'power']];
    var PATTERNS = ['auto', 'own', 'steady', 'alternate', 'double', 'triple', 'strobe'];

    /* ── keys ────────────────────────────────────────────────── */
    function key(act, v, label, opts) {
        opts = opts || {};
        return h('button', { class: 'hk ' + (opts.tone || 'blue') + (opts.cls ? ' ' + opts.cls : ''), 'data-act': act, 'data-v': v === undefined ? '' : String(v), title: opts.title || label }, [
            h('span', { class: 'hk-led' }),
            opts.num !== undefined ? h('span', { class: 'hk-num', text: String(opts.num) }) : (opts.icon ? icon(opts.icon) : null),
            h('span', { class: 'hk-l', text: label }),
            opts.sub ? h('span', { class: 'hk-s', text: opts.sub }) : null,
        ]);
    }
    function sec(title, right, body, cls) {
        return h('div', { class: 'hd-sec' + (cls ? ' ' + cls : '') }, [
            h('div', { class: 'hd-sec-head' }, [h('span', { class: 'hd-eyebrow', text: title }), right || null]),
        ].concat(body));
    }

    function tabsOf(c) {
        var list = [];
        if (c.traffic) list.push(['traffic', 'Traffic']);
        if (c.work || c.spot || c.aim) list.push(['scene', 'Scene']);
        if (c.board) list.push(['board', 'Board']);
        return list;
    }

    /* ── build (once per shape) ──────────────────────────────── */
    function build() {
        var c = P.caps || {};
        R = {};
        clear(root);
        var hd = h('div', { class: 'hd' + (P.focus ? ' focus' : ' passive') });
        ['tl', 'tr', 'bl', 'br'].forEach(function (s) { hd.appendChild(h('span', { class: 'hd-screw ' + s })); });

        // top bar: the grip
        R.power = h('span', { class: 'hd-power' });
        R.pin = h('button', { class: 'hd-icon', 'data-act': 'pin', title: t('Keep on screen') }, [icon('pin')]);
        var top = h('div', { class: 'hd-top' }, [
            R.power,
            h('div', { class: 'hd-id' }, [h('span', { class: 'hd-brand', text: 'APEX' }), h('span', { class: 'hd-title', text: t('Control head') })]),
            h('div', { class: 'hd-veh' }, [h('span', { class: 'hd-veh-name', text: (P.vehicle && P.vehicle.label) || '' }), h('span', { class: 'hd-veh-plate', text: (P.vehicle && P.vehicle.plate) || '' })]),
            P.focus ? h('div', { class: 'hd-btns' }, [R.pin, h('button', { class: 'hd-icon', 'data-act': 'close', title: t('Close') }, [icon('close')])]) : null,
        ]);
        R.top = top;
        hd.appendChild(top);

        // display
        R.segs = [];
        var bar = h('div', { class: 'lcd-bar' });
        for (var i = 0; i < 14; i++) { var sg = h('span', { class: 'seg' }); R.segs.push(sg); bar.appendChild(sg); }
        R.lights = h('span', { class: 'lcd-v' }); R.pattern = h('span', { class: 'lcd-s' });
        R.siren = h('span', { class: 'lcd-v' });
        R.wave = h('span', { class: 'lcd-wave' }, [h('i'), h('i'), h('i'), h('i'), h('i')]);
        R.aux = h('span', { class: 'lcd-tags' });
        hd.appendChild(h('div', { class: 'hd-lcd' }, [
            bar,
            h('div', { class: 'lcd-cells' }, [
                h('div', { class: 'lcd-cell' }, [h('span', { class: 'lcd-k', text: t('Lights') }), R.lights, R.pattern]),
                h('div', { class: 'lcd-cell' }, [h('span', { class: 'lcd-k', text: t('Siren') }), R.siren, R.wave]),
                h('div', { class: 'lcd-cell' }, [h('span', { class: 'lcd-k', text: t('Auxiliary') }), R.aux]),
            ]),
        ]));

        if (P.focus) {
            var body = h('div', { class: 'hd-body' });
            // lights
            if (c.lights) {
                var lk = [key('stage', 0, t('Off'), { icon: 'power', tone: 'neutral' })];
                (P.stages || []).forEach(function (s, n) { lk.push(key('stage', s.index, s.label, { num: n + 1 })); });
                body.appendChild(sec(t('Lights'), h('button', { class: 'hd-alloff', 'data-act': 'alloff' }, [icon('power'), h('span', { text: t('All off') })]), [h('div', { class: 'hk-grid stages' }, lk)]));
            }
            // flash pattern
            if (c.warning) {
                body.appendChild(sec(t('Flash pattern'), null, [h('div', { class: 'rot' }, PATTERNS.map(function (m) {
                    return h('button', { class: 'rot-seg', 'data-act': 'pattern', 'data-v': m }, [h('span', { class: 'rot-dot' }), h('span', { text: t(m === 'auto' ? 'Auto' : PATTERN_LABEL[m]) })]);
                }))]));
            }
            // siren
            if (c.speaker) {
                var sk = [key('siren', 0, t('Off'), { icon: 'power', tone: 'neutral' })];
                (P.tones || []).forEach(function (tn) { sk.push(key('siren', tn.index, tn.label, { tone: 'red', icon: 'siren' })); });
                sk.push(key('horn', '', t('Horn'), { tone: 'red', icon: 'horn', sub: t('Hold'), cls: 'horn' }));
                body.appendChild(sec(t('Siren'), null, [h('div', { class: 'hk-grid tones' }, sk)]));
            }
            // auxiliary
            var tabs = tabsOf(c);
            if (tabs.length) {
                if (!tab || !tabs.some(function (x) { return x[0] === tab; })) tab = tabs[0][0];
                var strip = h('div', { class: 'hd-tabs' }, tabs.map(function (x) { return h('button', { class: 'hd-tab', 'data-act': 'tab', 'data-v': x[0] }, [h('span', { text: t(x[1]) })]); }));
                var pane = h('div', { class: 'hd-pane' });
                if (tab === 'traffic') buildTraffic(pane);
                else if (tab === 'scene') buildScene(pane, c);
                else if (tab === 'board') buildBoard(pane, c);
                body.appendChild(h('div', { class: 'hd-sec aux' }, [strip, pane]));
            }
            if (!c.lights && !c.speaker && !tabs.length) body.appendChild(h('div', { class: 'hd-empty', text: t('No warning lights installed') }));
            hd.appendChild(body);
        }

        // soft keys: the bindings, lit only while their function is on
        var k = P.keys || {};
        R.soft = {};
        var soft = h('div', { class: 'hd-foot' });
        [['panel', k.panel, 'Panel'], ['lights', k.lights, 'Lights'], ['tone', k.tone, 'Tone'], ['horn', k.horn, 'Siren']].forEach(function (s) {
            if (!s[1]) return;
            var el = h('span', { class: 'sk' }, [h('kbd', { text: s[1] }), h('span', { text: t(s[2]) })]);
            R.soft[s[0]] = el;
            soft.appendChild(el);
        });
        hd.appendChild(soft);

        root.appendChild(hd);
        R.hd = hd;
    }

    function buildTraffic(pane) {
        R.arrow = [];
        var stick = h('div', { class: 'arrowstick' });
        for (var i = 0; i < 9; i++) { var cell = h('span'); R.arrow.push(cell); stick.appendChild(cell); }
        pane.appendChild(stick);
        pane.appendChild(h('div', { class: 'hk-grid traffic' }, TRAFFIC_KEYS.map(function (x) {
            return key('traffic', x[0], t(x[1]), { tone: 'amber', icon: x[2] || 'bolt' });
        })));
    }

    function buildScene(pane, c) {
        var keys = [];
        if (c.work) keys.push(key('work', '', t('Scene lights'), { tone: 'amber', icon: 'cat-worklight' }));
        if (c.spot) keys.push(key('spot', '', t('Spotlight'), { tone: 'amber', icon: 'bulb' }));
        if (c.aim) keys.push(key('sweep', '', t('Sweep'), { tone: 'amber', icon: 'sweep' }));
        if (keys.length) pane.appendChild(h('div', { class: 'hk-grid scene' }, keys));
        if (c.aim) {
            R.knob = h('span', { class: 'pad-knob' });
            R.pad = h('div', { class: 'pad' }, [h('span', { class: 'pad-h' }), h('span', { class: 'pad-v' }), R.knob, h('span', { class: 'pad-hint', text: t('Drag to aim') })]);
            R.pad.addEventListener('mousedown', padDown);
            pane.appendChild(h('div', { class: 'pad-wrap' }, [R.pad, h('button', { class: 'hd-mini', 'data-act': 'aimreset' }, [icon('crosshair'), h('span', { text: t('As built') })])]));
        }
    }

    function buildBoard(pane, c) {
        R.preview = h('div', { class: 'board-preview' }, [h('div'), h('div')]);
        pane.appendChild(R.preview);
        var row = [key('board', 'auto', t('Auto'), { tone: 'amber', icon: 'board' }), key('board', 'off', t('Off'), { tone: 'neutral', icon: 'power' })];
        if (c.raise) {
            row.push(key('raise', 'up', t('Raise'), { tone: 'amber', icon: 'up' }));
            row.push(key('raise', 'down', t('Lower'), { tone: 'amber', icon: 'down' }));
        }
        pane.appendChild(h('div', { class: 'hk-grid board' }, row));
        var presets = (P.boards || []).map(function (b, n) {
            return h('button', { class: 'preset', 'data-act': 'preset', 'data-v': String(n) }, [h('span', { text: b[0] || '' }), h('span', { text: b[1] || '' })]);
        });
        if (presets.length) pane.appendChild(h('div', { class: 'presets' }, presets));
        // own message
        if (!draft.touched && P.board) { draft.line1 = P.board.line1 || ''; draft.line2 = P.board.line2 || ''; }
        R.in1 = h('input', { class: 'hd-in', type: 'text', maxlength: 24, spellcheck: 'false', placeholder: t('Line 1'), value: draft.line1 });
        R.in2 = h('input', { class: 'hd-in', type: 'text', maxlength: 24, spellcheck: 'false', placeholder: t('Line 2'), value: draft.line2 });
        [R.in1, R.in2].forEach(function (inp, n) {
            inp.addEventListener('focus', function () { post('ec:panel:typing', { on: true }); });
            inp.addEventListener('blur', function () { post('ec:panel:typing', { on: false }); });
            inp.addEventListener('input', function () { draft.touched = true; draft['line' + (n + 1)] = inp.value; });
            inp.addEventListener('keydown', function (e) { e.stopPropagation(); if (e.key === 'Enter') { showCustom(); inp.blur(); } if (e.key === 'Escape') inp.blur(); });
        });
        var colors = h('div', { class: 'hd-chips' }, [['amber', 'Amber', '#FFB020'], ['white', 'White', '#F0F6FF'], ['red', 'Red', '#FF5A50']].map(function (x) {
            return h('button', { class: 'hd-chip', 'data-act': 'bcolor', 'data-v': x[0] }, [h('span', { class: 'dot', style: { background: x[2] } }), h('span', { text: t(x[1]) })]);
        }));
        var modes = h('div', { class: 'hd-chips' }, [['fixed', 'Fixed'], ['flash', 'Flashing'], ['scroll', 'Scrolling']].map(function (x) {
            return h('button', { class: 'hd-chip', 'data-act': 'bmode', 'data-v': x[0] }, [h('span', { text: t(x[1]) })]);
        }));
        pane.appendChild(h('div', { class: 'custom' }, [
            h('div', { class: 'custom-in' }, [R.in1, R.in2]),
            h('button', { class: 'hd-show', 'data-act': 'bshow' }, [icon('board'), h('span', { text: t('Show') })]),
        ]));
        pane.appendChild(h('div', { class: 'custom-opts' }, [colors, modes]));
    }

    /* ── update (every push) ─────────────────────────────────── */
    function isOn(act, v) {
        var c = P.ctl || {}, b = P.board;
        switch (act) {
            case 'stage': return P.stage === Number(v);
            case 'siren': return P.siren === Number(v);
            case 'horn': return !!P.horn;
            case 'pattern': return c.pattern === v;
            case 'traffic': return c.traffic === v;
            // lit from what is really on (the stage may light them too)
            case 'work': return !!(P.lit && P.lit.work);
            case 'spot': return !!(P.lit && P.lit.spot);
            case 'sweep': return !!(P.aim && P.aim.scan);
            case 'aimreset': return c.aim === 'auto';
            case 'board': return c.board === v;
            case 'raise': return c.raise === v;
            case 'preset': var pr = (P.boards || [])[Number(v)]; return c.board === 'set' && !!b && !!pr && b.line1 === (pr[0] || '') && b.line2 === (pr[1] || '');
            case 'bcolor': return !!b && b.color === v;
            case 'bmode': return !!b && b.mode === v;
            case 'tab': return tab === v;
            case 'pin': return !!P.pinned;
        }
        return false;
    }

    function update() {
        if (!P || !R.hd) return;
        Array.prototype.forEach.call(root.querySelectorAll('[data-act]'), function (el) {
            el.classList.toggle('on', isOn(el.dataset.act, el.dataset.v));
        });
        var c = P.ctl || {};
        var stage = (P.stages || []).filter(function (s) { return s.index === P.stage; })[0];
        R.lights.textContent = P.stage > 0 ? (stage ? stage.label : t('On')) : t('Off');
        // the second line says when the pattern is set by hand
        R.pattern.textContent = P.stage > 0 && c.pattern !== 'auto' && P.bar && P.bar.mode !== 'off' ? t('Pattern') + ': ' + t(PATTERN_LABEL[P.bar.mode] || P.bar.mode) : '';
        var tone = (P.tones || []).filter(function (x) { return x.index === P.siren; })[0];
        R.siren.textContent = P.horn ? t('Horn') : (P.siren > 0 && tone ? tone.label : t('Off'));
        R.wave.classList.toggle('on', P.siren > 0 || !!P.horn);
        R.hd.classList.toggle('live', P.stage > 0 || P.siren > 0);
        R.hd.classList.toggle('siren', P.siren > 0 || !!P.horn);
        // auxiliary tags
        clear(R.aux);
        var tags = [];
        if (c.traffic && c.traffic !== 'auto') tags.push(c.traffic === 'off' ? t('Arrow off') : t('Arrow') + ' ' + ({ traffic_left: '<<', traffic_right: '>>', traffic_out: '<>', steady: '||' }[c.traffic] || ''));
        if (P.lit && P.lit.work) tags.push(t('Scene'));
        if (P.lit && P.lit.spot) tags.push(t('Spot'));
        if (c.board === 'set') tags.push(t('Board'));
        if (!tags.length) tags.push(t('Standby'));
        tags.forEach(function (tg, n) { R.aux.appendChild(h('span', { class: 'lcd-tag' + (tags[0] === t('Standby') ? ' idle' : ''), text: tg })); });
        // lightbar colours
        var cols = (P.bar && P.bar.colors) || ['#1C55FF', '#FF1C14'];
        R.segs.forEach(function (s, i) { s.style.setProperty('--c', i < 7 ? cols[0] : cols[1]); });
        // soft keys light with their function
        if (R.soft.lights) R.soft.lights.classList.toggle('lit', P.stage > 0);
        if (R.soft.horn) R.soft.horn.classList.toggle('lit', P.siren > 0);
        if (R.soft.tone) R.soft.tone.classList.toggle('lit', P.siren > 0);
        if (R.soft.panel) R.soft.panel.classList.toggle('lit', !!P.focus);
        // board preview
        if (R.preview) {
            var b = P.board || { line1: '', line2: '', color: 'amber', mode: 'fixed' };
            var off = c.board === 'off' || (c.board === 'auto' && P.stage <= 0);
            R.preview.className = 'board-preview ' + (b.color || 'amber') + (b.mode === 'flash' ? ' flash' : '') + (off ? ' off' : '');
            R.preview.children[0].textContent = b.line1 || ' ';
            R.preview.children[1].textContent = b.line2 || ' ';
        }
        // aim pad
        if (R.knob && !draggingPad) placeKnob(P.aim || { yaw: 0, pitch: 0 });
        tickAnim();
    }

    /* ── animation: mini lightbar and arrow stick ────────────── */
    function tickAnim() {
        var s = performance.now() / 1000;
        var mode = P && P.bar ? P.bar.mode : 'off';
        if (R.segs) R.segs.forEach(function (sg, i) { sg.classList.toggle('lit', lit(mode, s, i < 7 ? 0 : 1)); });
        if (R.arrow) {
            var tm = P.ctl && P.ctl.traffic;
            R.arrow.forEach(function (cell, i) { cell.classList.toggle('lit', trafficLit(tm, s, i, R.arrow.length)); });
        }
    }
    function startAnim() {
        if (anim) return;
        anim = setInterval(function () {
            if (root.hidden) { clearInterval(anim); anim = null; return; }
            tickAnim();
        }, 40);
    }

    /* ── aim pad ─────────────────────────────────────────────── */
    var YAW = 100, PMIN = -45, PMAX = 60;
    function placeKnob(aim) {
        var x = 0.5 - (Number(aim.yaw) || 0) / (2 * YAW);
        var y = (PMAX - (Number(aim.pitch) || 0)) / (PMAX - PMIN);
        R.knob.style.left = (Math.max(0, Math.min(1, x)) * 100) + '%';
        R.knob.style.top = (Math.max(0, Math.min(1, y)) * 100) + '%';
    }
    var padSent = 0, padTimer = null, padLast = null;
    function padFrom(e) {
        var r = R.pad.getBoundingClientRect();
        var x = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width));
        var y = Math.max(0, Math.min(1, (e.clientY - r.top) / r.height));
        return { yaw: Math.round((0.5 - x) * 2 * YAW), pitch: Math.round(PMAX - y * (PMAX - PMIN)) };
    }
    function padSend(aim, final) {
        padLast = aim;
        var now = Date.now();
        if (padTimer) { clearTimeout(padTimer); padTimer = null; }
        var go = function () { padSent = Date.now(); post('ec:panel:ctl', { patch: { aim: { yaw: padLast.yaw, pitch: padLast.pitch, scan: false } } }); };
        if (final || now - padSent >= 110) go(); else padTimer = setTimeout(go, 110 - (now - padSent));
    }
    function padDown(e) {
        if (e.button !== 0) return;
        e.preventDefault();
        draggingPad = true;
        R.pad.classList.add('drag');
        var move = function (ev) {
            var a = padFrom(ev);
            P.aim = { yaw: a.yaw, pitch: a.pitch, scan: false };
            P.ctl.aim = 'set';
            placeKnob(P.aim);
            padSend(a, false);
        };
        var up = function (ev) {
            document.removeEventListener('mousemove', move); document.removeEventListener('mouseup', up);
            draggingPad = false;
            if (R.pad) R.pad.classList.remove('drag');
            padSend(padFrom(ev), true);
            update();
        };
        document.addEventListener('mousemove', move); document.addEventListener('mouseup', up);
        move(e);
    }

    /* ── actions ─────────────────────────────────────────────── */
    function ctl(patch) { post('ec:panel:ctl', { patch: patch }); }
    function showCustom() {
        var b = P.board || {};
        var l1 = (R.in1 ? R.in1.value : draft.line1).toUpperCase(), l2 = (R.in2 ? R.in2.value : draft.line2).toUpperCase();
        if (!l1.trim() && !l2.trim()) return;
        ctl({ board: { line1: l1, line2: l2, color: b.color || 'amber', mode: b.mode || 'fixed' } });
        P.ctl.board = 'set'; P.board = { line1: l1, line2: l2, color: b.color || 'amber', mode: b.mode || 'fixed' };
        update();
    }

    root.addEventListener('click', function (e) {
        var el = e.target.closest ? e.target.closest('[data-act]') : null;
        if (!el || !P || !P.focus) return;
        // the game keeps the keyboard while the head is open: a focused button
        // would be clicked again by Space (handbrake) or Enter
        if (el.blur) el.blur();
        var act = el.dataset.act, v = el.dataset.v, c = P.ctl;
        switch (act) {
            case 'close': post('ec:panel:close'); return;
            case 'pin': P.pinned = !P.pinned; post('ec:panel:pin', { on: P.pinned }); break;
            case 'alloff':
                P.stage = 0; P.siren = 0; P.horn = false; P.lit = { work: false, spot: false };
                P.ctl = { pattern: 'auto', traffic: 'auto', work: 'auto', spot: 'auto', aim: 'auto', board: 'auto', raise: 'auto' };
                post('ec:panel:alloff'); break;
            case 'stage': P.stage = Number(v); post('ec:panel:stage', { index: P.stage }); break;
            case 'siren': P.siren = Number(v); post('ec:panel:siren', { index: P.siren }); break;
            case 'pattern': c.pattern = v; ctl({ pattern: v }); break;
            case 'traffic': c.traffic = v; ctl({ traffic: v }); break;
            // the key flips what is lit now: on holds them on, off holds them off
            // (off lasts until the stage changes)
            case 'work': var w = !(P.lit && P.lit.work); P.lit = P.lit || {}; P.lit.work = w; c.work = w ? 'on' : 'off'; ctl({ work: w }); break;
            case 'spot': var sp = !(P.lit && P.lit.spot); P.lit = P.lit || {}; P.lit.spot = sp; c.spot = sp ? 'on' : 'off'; ctl({ spot: sp }); break;
            case 'sweep':
                var a = P.aim || { yaw: 0, pitch: 0, scan: false };
                a.scan = !a.scan; P.aim = a; c.aim = 'set';
                ctl({ aim: { yaw: a.yaw, pitch: a.pitch, scan: a.scan } }); break;
            case 'aimreset': c.aim = 'auto'; ctl({ aim: 'auto' }); break;
            case 'board': c.board = v; ctl({ board: v }); break;
            case 'raise': var nv = c.raise === v ? 'auto' : v; c.raise = nv; ctl({ raise: nv === 'up' ? true : nv === 'down' ? false : 'auto' }); break;
            case 'preset':
                var pr = (P.boards || [])[Number(v)]; if (!pr) return;
                var b = P.board || {};
                P.board = { line1: pr[0] || '', line2: pr[1] || '', color: b.color || 'amber', mode: b.mode || 'fixed' };
                c.board = 'set';
                ctl({ board: P.board }); break;
            case 'bcolor': case 'bmode':
                var cur = P.board || { line1: '', line2: '', color: 'amber', mode: 'fixed' };
                var next = { line1: cur.line1, line2: cur.line2, color: act === 'bcolor' ? v : cur.color, mode: act === 'bmode' ? v : cur.mode };
                if (!next.line1 && !next.line2) return;
                P.board = next; c.board = 'set'; ctl({ board: next }); break;
            case 'bshow': showCustom(); return;
            case 'tab': tab = v; shapeKey = ''; render(); return;
        }
        update();
    });

    // the horn sounds while the mouse holds it, released anywhere
    root.addEventListener('mousedown', function (e) {
        var el = e.target.closest ? e.target.closest('[data-act="horn"]') : null;
        if (!el || !P || !P.focus || e.button !== 0) return;
        hornDown = true; P.horn = true; post('ec:panel:horn', { on: true }); update();
    });
    function releaseHorn() {
        if (!hornDown) return;
        hornDown = false;
        if (P) P.horn = false;
        post('ec:panel:horn', { on: false });
        update();
    }
    document.addEventListener('mouseup', releaseHorn);
    window.addEventListener('blur', releaseHorn);

    /* ── moving the head by its top bar ──────────────────────── */
    root.addEventListener('mousedown', function (e) {
        if (!P || !P.focus || e.button !== 0 || !R.top || !R.top.contains(e.target) || (e.target.closest && e.target.closest('button'))) return;
        e.preventDefault();
        var rect = root.getBoundingClientRect();
        var dx = e.clientX - rect.left, dy = e.clientY - rect.top;
        root.classList.remove('br', 'bl', 'tr', 'tl');
        root.classList.add('free', 'moving');
        var z = Number(P.scale) || 1;   // zoom multiplies left/top too
        var move = function (ev) {
            var w = rect.width, hgt = rect.height;
            var x = Math.max(0, Math.min(window.innerWidth - w, ev.clientX - dx));
            var y = Math.max(0, Math.min(window.innerHeight - hgt, ev.clientY - dy));
            root.style.left = (x / z) + 'px'; root.style.top = (y / z) + 'px';
        };
        var up = function () {
            document.removeEventListener('mousemove', move); document.removeEventListener('mouseup', up);
            root.classList.remove('moving');
            var r = root.getBoundingClientRect();
            P.position = { x: r.left / window.innerWidth, y: r.top / window.innerHeight };
            post('ec:panel:pos', P.position);
        };
        document.addEventListener('mousemove', move); document.addEventListener('mouseup', up);
    });
    root.addEventListener('dblclick', function (e) {
        if (!P || !P.focus || !R.top || !R.top.contains(e.target) || (e.target.closest && e.target.closest('button'))) return;
        P.position = null;
        post('ec:panel:pos', { reset: true });
        place();
    });

    function place() {
        var anchor = { 'bottom-right': 'br', 'bottom-left': 'bl', 'top-right': 'tr', 'top-left': 'tl' }[P.anchor] || 'br';
        root.style.setProperty('--hs', String(P.scale || 1));
        root.classList.remove('br', 'bl', 'tr', 'tl', 'free');
        if (P.position && typeof P.position.x === 'number') {
            var z = Number(P.scale) || 1;   // zoom multiplies left/top too
            root.classList.add('free');
            root.style.left = (P.position.x * window.innerWidth / z) + 'px';
            root.style.top = (P.position.y * window.innerHeight / z) + 'px';
            // keep it on screen when the resolution or the panel size changed since it was moved
            var r = root.getBoundingClientRect();
            if (r.right > window.innerWidth) root.style.left = Math.max(0, window.innerWidth - r.width) / z + 'px';
            if (r.bottom > window.innerHeight) root.style.top = Math.max(0, window.innerHeight - r.height) / z + 'px';
        } else {
            root.style.left = ''; root.style.top = '';
            root.classList.add(anchor);
        }
    }

    /* ── keyboard: Esc and the panel key give the mouse back ─── */
    document.addEventListener('keydown', function (e) {
        if (!P || !P.focus || root.hidden) return;
        var tag = (e.target && e.target.tagName) || '';
        if (tag === 'INPUT') return;
        // driving keys reach the page too: they must never press a head button
        if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); return; }
        // K held a little long repeats: the head must not close right after opening
        if (e.repeat) return;
        var k = String(e.key || '').toUpperCase();
        if (e.key === 'Escape' || (P.keys && P.keys.panel && k === String(P.keys.panel).toUpperCase())) { e.preventDefault(); post('ec:panel:close'); }
    });
    // right click anywhere also lets go of the mouse
    document.addEventListener('contextmenu', function (e) {
        if (!P || !P.focus || root.hidden) return;
        var app = document.getElementById('app');
        if (app && !app.hidden) return;
        e.preventDefault();
        post('ec:panel:close');
    });

    /* ── messages ────────────────────────────────────────────── */
    function render() {
        var lang = (window.EC && window.EC.S && window.EC.S.locale && window.EC.S.locale.code) || 'en';
        var key = JSON.stringify([!!P.focus, P.caps, (P.stages || []).map(function (s) { return s.index + s.label; }), (P.tones || []).map(function (x) { return x.label; }), tab, P.boards, P.keys, lang, P.vehicle]);
        if (key !== shapeKey || !R.hd) {
            shapeKey = key;
            build();
        }
        root.hidden = false;
        place();
        update();
        startAnim();
    }

    function hide() {
        releaseHorn();
        root.hidden = true;
        clear(root);
        R = {}; shapeKey = ''; P = null;
        draft.touched = false;
        if (anim) { clearInterval(anim); anim = null; }
    }

    window.addEventListener('message', function (e) {
        var d = e.data || {};
        if (d.action === 'panel') {
            if (!d.show) { hide(); return; }
            if (!d.focus) draft.touched = false;
            P = d;
            P.ctl = P.ctl || {};
            render();
        } else if (d.action === 'locale') {
            if (P) { shapeKey = ''; render(); }
        }
    });
})();

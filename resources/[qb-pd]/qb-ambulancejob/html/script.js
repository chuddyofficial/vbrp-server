/* VBRP death / downed / killcam / hospital-bed screen.
   Input only: window 'message' events sent by the client Lua (SendNUIMessage):
       { action: 'state', mode: 'downed' | 'dead' | 'killcam' | 'treat' | 'bed' | 'hide', ... }
   The page never takes focus, has no mouse and never posts anything back.
   downed/dead arrive about every 140 ms, so every DOM write is diffed and the tips/ECG never restart on a tick. */
(function () {
    'use strict';

    // ------------------------------------------------------------------ helpers
    function $(id) { return document.getElementById(id); }
    function now() { return Date.now(); }

    function isNum(v) {
        if (typeof v === 'number') return isFinite(v);
        return typeof v === 'string' && v.replace(/\s/g, '') !== '' && isFinite(+v);
    }
    function num(v, d) { return isNum(v) ? +v : (d === undefined ? 0 : d); }
    function str(v) {
        if (typeof v === 'string') return v.replace(/\s+/g, ' ').trim();
        if (typeof v === 'number' && isFinite(v)) return String(v);
        return '';
    }
    function bool(v) { return v === true || v === 1 || v === 'true'; }
    function obj(v) { return v && typeof v === 'object' && !Array.isArray(v) ? v : null; }
    // Lua tables can arrive as real arrays or as {"1": .., "2": ..}
    function list(v) {
        if (Array.isArray(v)) return v;
        if (!v || typeof v !== 'object') return [];
        return Object.keys(v).filter(function (k) { return /^\d+$/.test(k); })
            .sort(function (a, b) { return a - b; })
            .map(function (k) { return v[k]; });
    }
    function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }
    var ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
    function esc(t) { return String(t).replace(/[&<>"']/g, function (c) { return ESC[c]; }); }
    // "bleeding a lot..." -> "Bleeding a lot"
    function tidy(v) {
        var s = str(v).replace(/[\s.…]+$/, '');
        return s ? s.charAt(0).toUpperCase() + s.slice(1) : '';
    }
    function pad2(n) { return (n < 10 ? '0' : '') + n; }
    function mmss(sec) {
        var s = Math.max(0, Math.ceil(num(sec, 0)));
        var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        return h ? h + ':' + pad2(m) + ':' + pad2(r) : m + ':' + pad2(r);
    }
    function money(n) { return '$' + String(Math.round(Math.abs(num(n, 0)))).replace(/\B(?=(\d{3})+(?!\d))/g, ','); }
    function metres(v) {
        var m = Math.max(0, num(v, 0));
        if (m < 100) return Math.round(m) + ' m';
        var r = Math.round(m / 10) * 10;
        if (r < 1000) return r + ' m';
        var km = m / 1000;
        return (km < 9.95 ? km.toFixed(1).replace(/\.0$/, '') : String(Math.round(km))) + ' km';
    }
    // 2.43 s -> "00:02.4"
    function clock(sec) {
        var t = Math.floor(Math.max(0, sec) * 10);
        return pad2(Math.floor(t / 600)) + ':' + pad2(Math.floor(t / 10) % 60) + '.' + (t % 10);
    }

    // diffed DOM writes (cache lives on the element)
    function setText(el, v) { v = v == null ? '' : String(v); if (el.__t !== v) { el.__t = v; el.textContent = v; } }
    function setHTML(el, v) { if (el.__h !== v) { el.__h = v; el.innerHTML = v; } }
    function setStyle(el, p, v) { var k = '__s_' + p; if (el[k] !== v) { el[k] = v; el.style[p] = v; } }
    function flag(el, c, on) { on = !!on; if (el.classList.contains(c) !== on) { if (on) el.classList.add(c); else el.classList.remove(c); } }
    function shown(el, on) { flag(el, 'gone', !on); }

    // ------------------------------------------------------------------ icons (inline SVG, colour = currentColor)
    var IC = {
        drop: '<svg viewBox="0 0 24 24"><path d="M12 2.6c3.7 4.5 6.6 8.2 6.6 11.6a6.6 6.6 0 0 1-13.2 0C5.4 10.8 8.3 7.1 12 2.6z"/></svg>',
        target: '<svg class="st" viewBox="0 0 24 24"><circle cx="12" cy="12" r="6.5"/><path d="M12 2.5v5M12 16.5v5M2.5 12h5M16.5 12h5"/></svg>',
        route: '<svg class="st" viewBox="0 0 24 24"><circle cx="6" cy="18" r="2.3"/><circle cx="18" cy="6" r="2.3"/><path d="M8.3 18h6.2a3.5 3.5 0 0 0 0-7h-5a3.5 3.5 0 0 1 0-7h6.2"/></svg>',
        cash: '<svg class="st" viewBox="0 0 24 24"><rect x="2.5" y="6" width="19" height="12" rx="2.2"/><circle cx="12" cy="12" r="2.6"/><path d="M6 9.5v5M18 9.5v5"/></svg>',
        check: '<svg class="st" viewBox="0 0 24 24"><path d="M4.5 12.5l5 5 10-11"/></svg>',
        idcard: '<svg class="st" viewBox="0 0 24 24"><rect x="3" y="5" width="18" height="14" rx="2.2"/><circle cx="9" cy="11" r="2.2"/><path d="M5.8 16.2c.6-1.5 1.8-2.3 3.2-2.3s2.6.8 3.2 2.3M14.5 10h4M14.5 13.5h3"/></svg>',
        gun: '<svg viewBox="0 0 24 24"><path fill-rule="evenodd" d="M2.5 5.5h17.7l1.4 1.4v2.9h-7v1.8c0 .9-.7 1.6-1.6 1.6h-2.4l-1.2 5.8c-.1.4-.4.6-.8.6H5.6c-.5 0-.8-.4-.7-.9l1.9-8.9H2.5V5.5zm8.6 4.9v1.3c0 .3.2.5.5.5h1.5c.3 0 .5-.2.5-.5v-1.3h-2.5z"/></svg>',
        npc: '<svg class="st" viewBox="0 0 24 24"><circle cx="12" cy="7.5" r="3.6"/><path d="M4.5 20.5c.9-4 3.8-6.2 7.5-6.2s6.6 2.2 7.5 6.2"/></svg>'
    };
    function chip(kind, icon, inner) { return '<span class="chip ' + kind + '">' + icon + '<span>' + inner + '</span></span>'; }

    // ------------------------------------------------------------------ elements
    var vig = $('vig'), card = $('card'), kcam = $('kcam'), bed = $('bed');
    var E = {};
    ['tagTxt', 'ems', 'emsTxt', 'ring', 'arc', 'glo', 'head', 'time', 'cap', 'title', 'sub', 'chips',
        'heart', 'ecgMove', 'ecgLine', 'ecgGlow', 'ecgDot', 'bpm', 'injCnt', 'injs', 'rLead', 'rName', 'rMeta', 'rWipe',
        'aG', 'kG', 'gT', 'gS', 'aE', 'eFill', 'eT', 'eS', 'ePct', 'aH', 'hT', 'hS', 'tip', 'tipTxt', 'dots',
        'kcClock', 'kcSkip', 'kName', 'kChips', 'kBar', 'kLeft',
        'bLbl', 'bTitle', 'bSecs', 'bSub', 'bBarW', 'bBar', 'bHint'
    ].forEach(function (id) { E[id] = $(id); });

    function layer(el, on) { flag(el, 'on', on); }

    // ------------------------------------------------------------------ timer ring
    var CIRC = 2 * Math.PI * 80;
    E.arc.style.strokeDasharray = CIRC.toFixed(2) + 'px';
    E.glo.style.strokeDasharray = CIRC.toFixed(2) + 'px';

    function setRing(p) {
        p = clamp(p, 0, 1);
        var off = (CIRC * (1 - p)).toFixed(2) + 'px';
        setStyle(E.arc, 'strokeDashoffset', off);
        setStyle(E.glo, 'strokeDashoffset', off);
        setStyle(E.head, 'transform', 'rotate(' + (p * 360).toFixed(2) + 'deg)');
        flag(E.ring, 'empty', p < 0.004);
    }

    // ------------------------------------------------------------------ heartbeat monitor (SVG, driven by rAF)
    var BEAT = 190, BASE = 38, VB_H = 64, HEAD_X = 580, NBEATS = 5, R_X = 64;
    var SHAPE = (function () {
        var p = [[0, BASE], [24, BASE]], i, t;
        for (i = 1; i <= 8; i++) { t = i / 8; p.push([24 + 20 * t, BASE - 5.5 * Math.sin(Math.PI * t)]); }   // P wave
        p.push([56, BASE], [59, BASE + 4], [R_X, 5], [69, BASE + 17], [73, BASE]);                            // QRS
        for (i = 1; i <= 10; i++) { t = i / 10; p.push([90 + 30 * t, BASE - 8.5 * Math.sin(Math.PI * t)]); } // T wave
        p.push([BEAT, BASE]);
        return p;
    })();
    function beatY(x) {
        for (var i = 1; i < SHAPE.length; i++) {
            if (x <= SHAPE[i][0]) {
                var a = SHAPE[i - 1], b = SHAPE[i], w = b[0] - a[0];
                return a[1] + (b[1] - a[1]) * (w ? (x - a[0]) / w : 0);
            }
        }
        return BASE;
    }
    function ecgPath(amp) {
        var d = '', n, i, pt;
        for (n = 0; n < NBEATS; n++) {
            for (i = n ? 1 : 0; i < SHAPE.length; i++) {
                pt = SHAPE[i];
                d += (d ? 'L' : 'M') + (pt[0] + n * BEAT).toFixed(1) + ' ' + (BASE + (pt[1] - BASE) * amp).toFixed(2);
            }
        }
        return d;
    }

    var ecg = { on: false, raf: 0, last: 0, tick: 0, phase: 0, speed: 0, tSpeed: 0, amp: 1, tAmp: 1, built: -1 };
    function ecgDraw() {
        if (Math.abs(ecg.amp - ecg.built) > 0.002) {
            var d = ecgPath(ecg.amp);
            E.ecgLine.setAttribute('d', d);
            E.ecgGlow.setAttribute('d', d);
            ecg.built = ecg.amp;
        }
        E.ecgMove.setAttribute('transform', 'translate(' + (-ecg.phase).toFixed(2) + ' 0)');
        var y = BASE + (beatY((HEAD_X + ecg.phase) % BEAT) - BASE) * ecg.amp;
        E.ecgDot.style.top = (y / VB_H * 100).toFixed(2) + '%';
        // the heart icon kicks when an R spike reaches the trace head
        var f = ((((HEAD_X + ecg.phase - R_X) % BEAT) + BEAT) % BEAT) / BEAT;
        E.heart.style.transform = 'scale(' + (1 + 0.3 * Math.max(0, 1 - f * 6) * ecg.amp).toFixed(3) + ')';
    }
    function ecgLoop(ts) {
        if (!ecg.on) return;
        var dt = ecg.last ? clamp((ts - ecg.last) / 1000, 0, 0.1) : 0;
        ecg.last = ts;
        ecg.tick = now();
        ecg.speed += (ecg.tSpeed - ecg.speed) * Math.min(1, dt * 2.2);
        ecg.amp += (ecg.tAmp - ecg.amp) * Math.min(1, dt * 2.6);
        if (Math.abs(ecg.amp - ecg.tAmp) < 0.003) ecg.amp = ecg.tAmp;
        ecg.phase = (ecg.phase + ecg.speed * dt) % BEAT;
        ecgDraw();
        ecg.raf = requestAnimationFrame(ecgLoop);
    }
    function ecgSet(bpm, amp, instant) {
        ecg.tSpeed = BEAT * Math.max(bpm, 40) / 60; // a flat line keeps drifting slowly
        ecg.tAmp = amp;
        // snap when asked, or when rAF is not running (a dead player must never show a pulse)
        if (instant || now() - ecg.tick > 500) { ecg.speed = ecg.tSpeed; ecg.amp = amp; ecgDraw(); }
    }
    function ecgStart() {
        if (ecg.on) return;
        ecg.on = true; ecg.last = 0;
        if (window.requestAnimationFrame) ecg.raf = requestAnimationFrame(ecgLoop);
    }
    function ecgStop() {
        ecg.on = false;
        if (ecg.raf && window.cancelAnimationFrame) cancelAnimationFrame(ecg.raf);
        ecg.raf = 0;
    }

    // ------------------------------------------------------------------ rotating tips (only reset when the list changes)
    var tips = { key: null, i: 0, timer: 0 };
    function setTips(v) {
        var arr = list(v).map(str).filter(function (s) { return s !== ''; }).slice(0, 10);
        var key = arr.join('\n');
        if (key === tips.key) return;
        stopTips();
        tips.key = key; tips.i = 0;
        var h = '', dh = '';
        arr.forEach(function (t, i) {
            h += '<span' + (i ? '' : ' class="on"') + '>' + esc(t) + '</span>';
            dh += '<i' + (i ? '' : ' class="on"') + '></i>';
        });
        E.tipTxt.innerHTML = h;              // every tip sits in the same grid cell: the height never jumps
        E.dots.innerHTML = arr.length > 1 ? dh : '';
        shown(E.tip, arr.length > 0);
        if (arr.length > 1) tips.timer = setInterval(nextTip, 7000);
    }
    function nextTip() {
        var spans = E.tipTxt.children, dots = E.dots.children;
        if (spans.length < 2) return;
        var prev = tips.i;
        tips.i = (prev + 1) % spans.length;
        spans[prev].className = ''; spans[tips.i].className = 'on';
        if (dots[prev]) dots[prev].className = '';
        if (dots[tips.i]) dots[tips.i].className = 'on';
    }
    function stopTips() {
        if (tips.timer) clearInterval(tips.timer);
        tips.timer = 0; tips.key = null;
    }

    // ------------------------------------------------------------------ downed / dead card
    var st = { on: false, phase: '', total: { downed: 0, dead: 0 }, watch: 0 };
    var SEV_WORD = ['', 'Minor', 'Moderate', 'Serious', 'Critical'];

    function renderInjuries(v) {
        var arr = list(v).filter(function (i) { return obj(i); }).slice(0, 5);
        var h = '';
        arr.forEach(function (i) {
            var sev = clamp(Math.round(num(i.sev, 1)), 1, 4), m = '', k;
            for (k = 1; k <= 4; k++) m += k <= sev ? '<i class="f"></i>' : '<i></i>';
            h += '<div class="inj s' + sev + '"><span class="meter">' + m + '</span>' +
                '<span class="nm">' + esc(tidy(i.label) || 'Injury') + '</span>' +
                '<span class="stt">' + esc(tidy(i.state) || SEV_WORD[sev]) + '</span></div>';
        });
        if (!h) h = '<div class="none">' + IC.check + '<span>No visible injuries</span></div>';
        setHTML(E.injs, h);
        setText(E.injCnt, arr.length ? String(arr.length) : '');
        shown(E.injCnt, arr.length > 0);
    }

    function renderRespawn(d, dead, ready) {
        var hosp = obj(d.hospital), name = hosp ? str(hosp.name) : '';
        setText(E.rLead, !dead ? 'If you bleed out you will wake up at'
            : (ready ? 'Hold E to wake up at' : 'When the timer ends you can wake up at'));
        setText(E.rName, name || 'The nearest hospital');
        var meta = '';
        if (hosp && isNum(hosp.distance)) meta += '<span class="mi cyan">' + IC.route + '<span><b>' + esc(metres(hosp.distance)) + '</b> away</span></span>';
        if (isNum(d.bill)) meta += '<span class="mi pink">' + IC.cash + '<span>' + (num(d.bill) > 0 ? 'Fee <b>' + money(d.bill) + '</b>' : 'No hospital fee') + '</span></span>';
        setHTML(E.rMeta, meta);
        shown(E.rMeta, meta !== '');
        shown(E.rWipe, bool(d.wipe));
    }

    function renderActions(o) {
        // G: distress signal (available / dim / sent)
        var g = o.notified ? 'sent' : (o.canCall ? 'avail' : 'dim');
        flag(E.aG, 'sent', g === 'sent'); flag(E.aG, 'avail', g === 'avail'); flag(E.aG, 'dim', g === 'dim');
        setHTML(E.kG, g === 'sent' ? IC.check : 'G');
        setText(E.gT, g === 'sent' ? 'Distress signal sent' : 'Send distress signal');
        setText(E.gS, g === 'sent' ? (o.ems > 0 ? 'EMS can see your location' : 'No EMS on duty right now')
            : g === 'avail' ? (o.ems > 0 ? 'Alert EMS to your location' : 'No EMS on duty right now')
            : (!o.dead && o.helpIn > 0 ? 'Locked until revive opens' : 'Not available right now'));

        // E: hold to respawn (dead only)
        shown(E.aE, o.dead);
        if (o.dead) {
            var holding = o.ready && o.hold > 0;
            flag(E.aE, 'ready', o.ready); flag(E.aE, 'dim', !o.ready); flag(E.aE, 'holding', holding);
            setStyle(E.eFill, 'width', (holding ? o.hold * 100 : 0).toFixed(1) + '%');
            setText(E.eT, !o.ready ? 'Hold to respawn' : (o.hold >= 1 ? 'Respawning' : (holding ? 'Keep holding' : 'Hold to respawn')));
            setText(E.eS, !o.ready ? 'Unlocks in ' + mmss(o.time)
                : (o.hold >= 1 ? 'Waking up at the hospital' : (holding ? 'Release to cancel' : 'Hold E · release to cancel')));
            setText(E.ePct, holding ? Math.floor(o.hold * 100) + '%' : '');
        }

        // revive window (downed only)
        shown(E.aH, !o.dead);
        if (!o.dead) {
            var open = o.helpIn <= 0;
            flag(E.aH, 'open', open);
            setText(E.hT, open ? 'Revive available' : 'Revive opens in ' + mmss(o.helpIn));
            setText(E.hS, open ? 'A medic or player can help you now' : 'Then a medic or player can help');
        }
    }

    function renderCard(d) {
        var dead = d.mode === 'dead', key = dead ? 'dead' : 'downed';
        var time = Math.max(0, num(d.time, 0));
        var tot = num(d.total, 0);
        st.total[key] = tot > 0 ? tot : Math.max(st.total[key], time);
        var total = Math.max(st.total[key], time, 1);
        var pct = clamp(time / total, 0, 1);
        var ready = dead && time <= 0;
        var crit = !dead && pct < 0.2;
        var hold = ready ? clamp(num(d.hold, 0), 0, 1) : 0;
        var helpIn = dead ? 0 : Math.max(0, num(d.helpIn, 0));
        var ems = Math.max(0, Math.floor(num(d.ems, 0)));
        var phase = dead ? (ready ? 'ready' : 'dead') : 'downed';
        var first = !st.on;

        if (first) hideBed();

        flag(card, 'dead', dead); flag(card, 'crit', crit); flag(card, 'ready', ready);
        flag(vig, 'dead', dead); flag(vig, 'crit', crit);

        // ring: snap (no sweep animation) on first show and whenever the timer changes meaning
        var snap = first || phase !== st.phase;
        if (snap) flag(E.ring, 'snap', true);
        setRing(ready ? hold : pct);
        if (snap) { void E.ring.offsetWidth; flag(E.ring, 'snap', false); }
        st.phase = phase;

        var t = mmss(time);
        setText(E.time, t);
        flag(E.time, 'long', t.length > 4);
        setText(E.cap, ready ? 'READY' : (dead ? 'RESPAWN IN' : 'BLEEDING OUT'));
        setText(E.tagTxt, dead ? 'DEAD' : (crit ? 'CRITICAL' : 'DOWNED'));

        flag(E.ems, 'none', ems < 1);
        setHTML(E.emsTxt, ems > 0 ? '<b>' + ems + '</b> EMS on duty' : 'No EMS on duty');

        setText(E.title, dead ? 'You’ve died' : 'You’re down');
        setText(E.sub, dead
            ? (ready ? 'Hold E to wake up at the hospital, or wait for a medic.' : 'Wait for a medic, or respawn when the timer ends.')
            : (crit ? 'You’re losing a lot of blood. Help has to hurry.' : 'Stay still. A medic or a player can revive you.'));

        var ch = '', bleed = tidy(d.bleed), cause = tidy(d.cause);
        if (bleed) ch += chip('red', IC.drop, esc(bleed));
        if (cause) ch += chip('fit', IC.target, '<em>Cause</em> ' + esc(cause));
        setHTML(E.chips, ch);
        shown(E.chips, ch !== '');

        // heartbeat speeds up as the bleed-out timer runs down, flat line when dead
        var bpm = dead ? 0 : Math.round(68 + (1 - pct) * 82);
        ecgSet(bpm, dead ? 0 : 1, first);
        setText(E.bpm, String(bpm));

        renderInjuries(d.injuries);
        renderRespawn(d, dead, ready);
        renderActions({ dead: dead, ready: ready, hold: hold, time: time, helpIn: helpIn, ems: ems, notified: bool(d.notified), canCall: bool(d.canCall) });
        setTips(d.tips);

        if (first) {
            st.on = true;
            ecgStart();
            layer(vig, true);
            layer(card, true);
        }
        // safety net: if the Lua stops talking (crash/restart) the screen never stays stuck
        if (st.watch) clearTimeout(st.watch);
        st.watch = setTimeout(hideCard, 5000);
    }

    function hideCard() {
        if (st.watch) clearTimeout(st.watch);
        st.watch = 0;
        ecgStop();
        stopTips();
        layer(card, false);
        layer(vig, false);
        st.on = false; st.phase = ''; st.total = { downed: 0, dead: 0 };
    }

    // ------------------------------------------------------------------ killcam
    var kc = { on: false, timer: 0, fail: 0, start: 0, dur: 1 };
    function kcTick() {
        var el = Math.max(0, (now() - kc.start) / 1000), left = Math.max(0, kc.dur - el);
        setStyle(E.kBar, 'width', (left / kc.dur * 100).toFixed(2) + '%');
        setText(E.kLeft, left.toFixed(1) + 's');
        setText(E.kcClock, clock(Math.min(el, kc.dur)));
        if (left <= 0 && kc.timer) { clearInterval(kc.timer); kc.timer = 0; }
    }
    function stopKillcam() {
        if (kc.timer) clearInterval(kc.timer);
        if (kc.fail) clearTimeout(kc.fail);
        kc.timer = 0; kc.fail = 0;
    }
    function hideKillcam() { stopKillcam(); kc.on = false; layer(kcam, false); }
    function showKillcam(d) {
        hideCard(); hideBed(); stopKillcam();
        var npc = bool(d.npc);
        setText(E.kName, npc ? 'A pedestrian' : (str(d.name) || 'Unknown'));
        var ch = '', weapon = str(d.weapon);
        if (npc) ch += chip('', IC.npc, 'NPC');
        else if (isNum(d.id)) ch += chip('', IC.idcard, 'ID <b>#' + Math.floor(num(d.id)) + '</b>');
        if (weapon) ch += chip('pink', IC.gun, esc(weapon));
        if (isNum(d.distance)) ch += chip('cyan', IC.route, '<b>' + esc(metres(d.distance)) + '</b>');
        setHTML(E.kChips, ch);
        shown(E.kChips, ch !== '');
        shown(E.kcSkip, bool(d.canSkip));
        kc.dur = Math.max(0.5, num(d.duration, 5));
        kc.start = now();
        kc.on = true;
        kcTick();
        kc.timer = setInterval(kcTick, 50);
        // safety net: the Lua sends 'hide' when the killcam is over; never stay on screen if it does not
        kc.fail = setTimeout(hideKillcam, (kc.dur + 2.5) * 1000);
        layer(kcam, true);
    }

    // ------------------------------------------------------------------ hospital bed
    var bd = { timer: 0, fail: 0, start: 0, total: 1 };
    function bedTick() {
        var el = (now() - bd.start) / 1000, left = Math.max(0, bd.total - el);
        setStyle(E.bBar, 'width', Math.min(100, el / bd.total * 100).toFixed(1) + '%');
        setText(E.bSecs, left > 0 ? Math.ceil(left) + 's' : '');
        setText(E.bSub, left > 0 ? 'The doctors are patching you up.' : 'Almost done…');
        if (left <= 0 && bd.timer) { clearInterval(bd.timer); bd.timer = 0; }
    }
    function stopBed() {
        if (bd.timer) clearInterval(bd.timer);
        if (bd.fail) clearTimeout(bd.fail);
        bd.timer = 0; bd.fail = 0;
    }
    function hideBed() { stopBed(); layer(bed, false); }
    function showBed(d) {
        hideCard(); hideKillcam(); stopBed();
        var treat = d.mode === 'treat';
        shown(E.bSecs, treat); shown(E.bBarW, treat); shown(E.bHint, !treat);
        if (treat) {
            bd.total = Math.max(1, num(d.time, 20));
            bd.start = now();
            setText(E.bLbl, 'Hospital · Treatment');
            setText(E.bTitle, 'Being treated');
            setStyle(E.bBar, 'width', '0%');
            bedTick();
            bd.timer = setInterval(bedTick, 200);
            // the Lua follows up with 'bed' or 'hide'; drop the pill if that never comes
            bd.fail = setTimeout(hideBed, (bd.total + 20) * 1000);
        } else {
            setText(E.bLbl, 'Hospital · Recovery');
            setText(E.bTitle, 'Resting in a hospital bed');
            setText(E.bSub, 'You’re patched up and free to go.');
            setText(E.bSecs, '');
        }
        layer(bed, true);
    }

    function hideAll() { hideCard(); hideKillcam(); hideBed(); }

    // ------------------------------------------------------------------ input
    window.addEventListener('message', function (e) {
        var d = e.data;
        if (!d || typeof d !== 'object' || d.action !== 'state') return;
        try {
            switch (d.mode) {
                case 'hide': hideAll(); break;
                case 'killcam': showKillcam(d); break;
                case 'treat':
                case 'bed': showBed(d); break;
                case 'downed':
                case 'dead':
                    if (kc.on) return; // the killcam owns the screen until 'hide' (or its own safety timeout)
                    renderCard(d);
                    break;
            }
        } catch (err) {
            if (window.console) console.error('[vbrp death ui]', err);
        }
    });
})();

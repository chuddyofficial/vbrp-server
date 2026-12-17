/* APEX SPY, the laptop application.
   State comes from the server as a snapshot on open and small deltas after
   that; every action goes back through one NUI callback and is answered
   with { ok, error, ... }. Nothing here decides anything on its own. */
(function () {
    'use strict';

    var RES = 'apex_spy';
    var $ = function (s, r) { return (r || document).querySelector(s); };
    var $$ = function (s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); };
    var DEV = /[?&]dev=1/.test(location.search);

    // ─── i18n ──────────────────────────────────────────────────
    var dict = {}, fmtIndex = [];
    function compileKey(key) {
        if (key.indexOf('%') < 0) return null;
        var n = 0;
        var re = '^' + key.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/%(\d*\.?\d*)([sd])/g, function () { n++; return '(.+?)'; }) + '$';
        return n ? { re: new RegExp(re), n: n } : null;
    }
    function setLocale(loc) {
        dict = (loc && loc.dict) || {};
        fmtIndex = [];
        Object.keys(dict).forEach(function (k) {
            var c = compileKey(k);
            if (c) fmtIndex.push({ re: c.re, value: dict[k], len: k.length });
        });
        fmtIndex.sort(function (a, b) { return b.len - a.len; });
        S.locale = loc || { code: 'en', list: ['en'] };
        $$('[data-t]').forEach(function (el) { el.textContent = t(el.getAttribute('data-t')); });
        if (S.open) renderAll();
    }
    function t(s) {
        if (typeof s !== 'string' || !s) return s;
        if (dict[s]) return dict[s];
        for (var i = 0; i < fmtIndex.length; i++) {
            var m = s.match(fmtIndex[i].re);
            if (m) {
                var k = 0;
                return fmtIndex[i].value.replace(/%(\d*\.?\d*)([sd])/g, function () { k++; return m[k] || ''; });
            }
        }
        return s;
    }
    function tf(s) { var a = Array.prototype.slice.call(arguments, 1); var i = 0; return t(s).replace(/%(\d*\.?\d*)([sd])/g, function () { return a[i++]; }); }

    // ─── state ─────────────────────────────────────────────────
    var S = {
        open: false, snap: null, devices: [], byId: {}, selected: null, view: 'map', filter: 'all', logFilter: 'all',
        events: [], monitor: null, audioTargets: [], talking: {}, follow: null, units: 'kmh', settings: {},
        locale: { code: 'en', list: ['en'] }, alerts: 0, inventory: {}, mapMode: null, earpiece: false, voice: true, station: null,
        cam: { id: null, label: '', night: false, fov: 55, fovRange: { min: 18, max: 70 }, rel: 0, pan: 75 },
    };
    var map, scope, audioCtx = null;

    function post(name, data) {
        if (DEV) return Promise.resolve(devAnswer(name, data));
        return fetch('https://' + RES + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) })
            .then(function (r) { return r.json(); }).catch(function () { return { ok: false, error: 'No answer' }; });
    }
    function action(data) { return post('action', data); }

    function loadSettings() {
        try { S.settings = JSON.parse(localStorage.getItem('apex_spy-settings') || '{}') || {}; } catch (e) { S.settings = {}; }
        if (S.settings.units) S.units = S.settings.units;
        if (S.settings.scan === false) $('#scanlines').classList.add('off');
    }
    function saveSettings() { try { localStorage.setItem('apex_spy-settings', JSON.stringify(S.settings)); } catch (e) {} }

    // ─── helpers ───────────────────────────────────────────────
    var TYPE_NAMES = { station: 'Listening post', tracker: 'GPS tracker', mic: 'Room microphone', wire: 'Body wire', camera: 'Spy camera', repeater: 'Signal repeater' };
    var ICONS = {
        station: '<svg viewBox="0 0 24 24"><path d="M3 5h18v11H3zm2 2v7h14V7zM2 18h20v2H2z"/></svg>',
        tracker: '<svg viewBox="0 0 24 24"><path d="M12 2 2 21h20zm0 4.6L18.4 19H5.6zM11 10h2v5h-2zm0 6h2v2h-2z"/></svg>',
        mic: '<svg viewBox="0 0 24 24"><path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3zm-7 10h2a5 5 0 0 0 10 0h2a7 7 0 0 1-6 6.9V22h-2v-3.1A7 7 0 0 1 5 12z"/></svg>',
        wire: '<svg viewBox="0 0 24 24"><path d="M12 2a4 4 0 1 1 0 8 4 4 0 0 1 0-8zm0 10c4.4 0 8 2.2 8 5v5H4v-5c0-2.8 3.6-5 8-5zm-1 2.2c-2.9.3-5 1.6-5 2.8v3h12v-3c0-1.2-2.1-2.5-5-2.8V17h-2z"/></svg>',
        camera: '<svg viewBox="0 0 24 24"><path d="M3 6h11a2 2 0 0 1 2 2v1.5l5-3v11l-5-3V16a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2zm0 2v8h11V8z"/></svg>',
        repeater: '<svg viewBox="0 0 24 24"><path d="M11 2h2v11h-2zm1 12a2 2 0 1 1 0 4 2 2 0 0 1 0-4zM6.2 4.8 7.6 6.2a6 6 0 0 0 0 8.5l-1.4 1.4a8 8 0 0 1 0-11.3zm11.6 0a8 8 0 0 1 0 11.3l-1.4-1.4a6 6 0 0 0 0-8.5zM3.4 2 4.8 3.4a10 10 0 0 0 0 14.1L3.4 19a12 12 0 0 1 0-17zm17.2 0a12 12 0 0 1 0 17l-1.4-1.4a10 10 0 0 0 0-14.1z"/></svg>',
    };
    function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
    function speed(kmh) { return S.units === 'mph' ? Math.round((kmh || 0) * 0.621371) + ' mph' : Math.round(kmh || 0) + ' km/h'; }
    function batCls(d) { if (d.type === 'station') return 'mains'; if (d.battery <= 5) return 'crit'; if (d.battery <= 20) return 'low'; return ''; }
    function timeStr(unix) { var d = unix ? new Date(unix * 1000) : new Date(); return d.toTimeString().slice(0, 5); }
    function ago(unix) {
        if (!unix) return '--';
        var s = Math.max(0, Math.floor(Date.now() / 1000 - unix));
        if (s < 60) return s + 's'; if (s < 3600) return Math.floor(s / 60) + 'm'; if (s < 86400) return Math.floor(s / 3600) + 'h'; return Math.floor(s / 86400) + 'd';
    }
    function status(d) {
        if (d.online === false) return { cls: 'off', txt: t('OFFLINE') };
        if (d.signal === false) return { cls: 'warn', txt: t('NO SIGNAL') };
        if (d.type === 'tracker' && d.moving) return { cls: 'data', txt: t('MOVING') };
        if (d.type === 'camera' && S.cam.id === d.id) return { cls: 'brand', txt: t('ON SCREEN') };
        if (d.type === 'camera' && d.present > 0) return { cls: 'warn', txt: t('MOVEMENT') };
        if ((d.type === 'mic' || d.type === 'wire') && d.listeners > 0) return { cls: 'brand', txt: t('LIVE') };
        return { cls: 'on', txt: t('ONLINE') };
    }
    function toast(msg, cls) {
        var el = $('#toast');
        el.textContent = msg; el.className = 'toast ' + (cls || ''); el.hidden = false;
        clearTimeout(toast.tm); toast.tm = setTimeout(function () { el.hidden = true; }, 2600);
    }

    // ─── sounds (tiny, synthesized) ────────────────────────────
    function beep(freq, dur, vol, type) {
        if (S.settings.sound === false) return;
        try {
            audioCtx = audioCtx || new (window.AudioContext || window.webkitAudioContext)();
            var o = audioCtx.createOscillator(), g = audioCtx.createGain();
            o.type = type || 'sine'; o.frequency.value = freq;
            g.gain.value = 0; g.gain.linearRampToValueAtTime(vol || 0.05, audioCtx.currentTime + 0.01);
            g.gain.exponentialRampToValueAtTime(0.0001, audioCtx.currentTime + (dur || 0.08));
            o.connect(g); g.connect(audioCtx.destination); o.start(); o.stop(audioCtx.currentTime + (dur || 0.08) + 0.02);
        } catch (e) {}
    }
    function chime(kind) {
        if (kind === 'alert') { beep(880, 0.12, 0.06); setTimeout(function () { beep(660, 0.16, 0.06); }, 130); }
        else if (kind === 'found') { beep(520, 0.1, 0.05); setTimeout(function () { beep(780, 0.14, 0.05); }, 110); }
        else beep(720, 0.09, 0.04);
    }

    // ─── boot ──────────────────────────────────────────────────
    function boot(done) {
        var el = $('#boot'), lines = $('#bootLines'), bar = $('#bootBar');
        el.classList.remove('done'); lines.innerHTML = ''; bar.style.width = '0%';
        var steps = [
            [t('Establishing uplink'), 'OK'], [t('Loading device network'), String(S.devices.length) + ' ' + t('devices')],
            [t('Handshake with antenna array'), 'OK'], [t('Audio bridge'), S.voice ? 'OK' : t('UNAVAILABLE')],
        ];
        var i = 0;
        var next = function () {
            if (i < steps.length) {
                var d = document.createElement('div');
                d.innerHTML = '&gt; ' + esc(steps[i][0]) + ' <b>' + esc(steps[i][1]) + '</b>';
                lines.appendChild(d);
                i++; bar.style.width = (i / steps.length * 100) + '%';
                beep(600 + i * 90, 0.05, 0.025, 'square');
                setTimeout(next, 130);
            } else {
                setTimeout(function () { el.classList.add('done'); done && done(); }, 180);
            }
        };
        setTimeout(next, 60);
    }

    // ─── open / close ──────────────────────────────────────────
    function open(msg) {
        if (msg.locale) setLocale(msg.locale);
        if (msg.theme) SpyTheme.init(msg.theme.brand);
        S.allowAccent = !msg.theme || msg.theme.accent !== false;
        S.snap = msg.snap; S.open = true;
        S.station = msg.snap.station;
        S.units = S.settings.units || msg.snap.units || 'kmh';
        S.voice = msg.snap.voice !== false;
        S.follow = msg.snap.follow || null;
        S.monitor = msg.snap.monitor || null;
        S.earpiece = !!msg.earpiece;
        S.inventory = msg.snap.inventory || {};
        // the feed comes with the snapshot: what happened while nobody was on
        // the laptop (a device planted, a battery dying) is not lost
        S.events = (msg.snap.events || []).slice(); S.alerts = 0;
        S.seen = { rail: {}, cards: {}, ticker: 0, feed: 0, insp: null, deploy: false };
        setDevices(msg.snap.devices || [], true);
        $('#laptop').hidden = false; $('#laptop').classList.remove('closing');
        var meName = msg.snap.me ? msg.snap.me.name : '';
        var words = meName.split(/\s+/).filter(Boolean);
        // first name only in the dock; the full name stays in the tooltip
        $('#meName').textContent = words[0] || '';
        $('#dockMe').title = meName;
        $('#meInitials').textContent = words.slice(0, 2).map(function (w) { return w[0].toUpperCase(); }).join('') || '--';
        loadMug();
        if (msg.snap.me) map.me = { x: msg.snap.me.x, y: msg.snap.me.y };
        if (!S.selected || !S.byId[S.selected]) S.selected = null;
        boot(function () {});
        switchView('map', true);
        renderAll();
        map.fitAll();
    }
    /**
     * The operator's real in game face, same method as apex_bossmenu: the
     * initials stay until the headshot texture actually loads, and an opaque
     * fallback is flagged so its baked backdrop is not blended.
     */
    var mugTries = 0;
    function loadMug() {
        var host = $('#meAvatar'), img = $('#meMug');
        if (DEV) return;
        post('mugshot').then(function (r) {
            if (!r || !r.ok || !r.url) {
                if (++mugTries < 3) setTimeout(loadMug, 1500);
                return;
            }
            img.classList.toggle('mug-opaque', !!r.opaque);
            img.onload = function () { host.classList.add('has-mug'); mugTries = 0; };
            img.onerror = function () {
                // the texture was not ready yet: back to initials, try again
                host.classList.remove('has-mug');
                img.removeAttribute('src');
                if (++mugTries < 3) setTimeout(loadMug, 800);
            };
            if (img.getAttribute('src') !== r.url) img.src = r.url;
        });
    }

    function close() {
        if (!S.open) return;
        if (S.cam.id) camClose();
        S.open = false;
        $('#laptop').classList.add('closing');
        map.stop(); scope.stop();
        setTimeout(function () { $('#laptop').hidden = true; }, 220);
    }
    function requestClose() { post('close'); close(); }

    function setDevices(list, full) {
        var prev = S.byId;
        S.devices = list.slice(); S.byId = {};
        S.devices.forEach(function (d) {
            if (!full && prev[d.id]) {
                d.trail = prev[d.id].trail || [];
                if (d.tail) { var last = d.trail[d.trail.length - 1]; if (!last || last.x !== d.tail.x || last.y !== d.tail.y) d.trail.push(d.tail); if (d.trail.length > 120) d.trail.shift(); }
            }
            S.byId[d.id] = d;
        });
        S.devices.sort(function (a, b) { return a.id - b.id; });
    }

    // ─── views ─────────────────────────────────────────────────
    function switchView(v, silent) {
        // walking away from the Cameras view closes the feed: the workspace
        // has to paint again for anything else to be readable
        if (S.cam.id && v !== 'cameras') post('camStop');
        S.view = v;
        $$('.dock-btn').forEach(function (b) { b.classList.toggle('active', b.getAttribute('data-view') === v); });
        $$('.view').forEach(function (s) { s.classList.toggle('active', s.getAttribute('data-view') === v); });
        $('#work').classList.toggle('feed', v === 'cameras' && !!S.cam.id);
        if (v === 'map') { map.start(); setTimeout(function () { map.resize(); map.clampView(); }, 30); } else map.stop();
        if (v === 'audio') { scope.start(); } else scope.stop();
        if (!silent) beep(500, 0.04, 0.02, 'square');
        if (v === 'log') { S.alerts = 0; renderSys(); }
        renderView();
    }

    function renderAll() { renderSys(); renderRail(); renderInspector(); renderView(); renderTicker(); }

    function renderSys() {
        var online = 0, low = 0;
        S.devices.forEach(function (d) { if (d.online !== false && d.type !== 'station') online++; if (d.type !== 'station' && d.battery <= 20) low++; });
        $('#sysOnline').textContent = online; $('#sysLow').textContent = low; $('#sysAlerts').textContent = S.alerts;
        $('#sysAlertLed').classList.toggle('pulse', S.alerts > 0);
        var net = S.snap && S.snap.net;
        if (net) {
            $('#sysNetLabel').textContent = t(net.label);
            $('#sysNetKind').textContent = net.kind === 'job' ? t('JOB') : net.kind === 'crew' ? t('CREW') : net.kind === 'admin' ? t('ADMIN') : t('PRIVATE');
        }
        var a = $('#sysAudio');
        var m = S.monitor && S.byId[S.monitor];
        a.classList.toggle('live', !!m);
        $('#sysAudioText').textContent = m ? (m.label + ' · ' + (S.audioTargets.length) + ' ' + t('in range')) : t('AUDIO IDLE');
        $('.led', a).className = 'led' + (m ? ' brand pulse' : '');
        var badge = $('.dock-btn[data-view="log"] .badge');
        if (S.alerts > 0) { if (!badge) { badge = document.createElement('i'); badge.className = 'badge'; $('.dock-btn[data-view="log"]').appendChild(badge); } badge.textContent = S.alerts; }
        else if (badge) badge.remove();
    }

    function railRow(d) {
        var st = status(d);
        var sub = '';
        if (d.type === 'tracker') sub = (d.plate ? d.plate + ' · ' : '') + (d.model || '');
        else if (d.type === 'wire') sub = (d.carrierName || '');
        else if (d.type === 'mic') sub = tf('%s in range', d.present || 0);
        else if (d.type === 'camera') sub = d.present > 0 ? tf('%s in view', d.present) : t('Nothing in view');
        else if (d.type === 'repeater') sub = tf('%s m coverage', Math.round(d.range || 0));
        else if (d.type === 'station') sub = (d.id === S.station ? t('This laptop') : t('Listening post'));
        var isNew = !S.seen.rail[d.id]; S.seen.rail[d.id] = true;
        return '<div class="dev' + (isNew ? ' new' : '') + (d.id === S.selected ? ' selected' : '') + (d.online === false ? ' offline' : '') + '" data-id="' + d.id + '">' +
            '<div class="dev-ic ' + d.type + '">' + ICONS[d.type] + '</div>' +
            '<div class="dev-body"><div class="dev-name"><span class="led ' + st.cls + '"></span><span class="nm">' + esc(d.label) + '</span></div>' +
            '<div class="dev-sub">' + esc(sub) + '</div></div>' +
            '<div class="dev-side">' + (d.type === 'station' ? '<span class="dev-mode">MAINS</span>' :
                '<div class="bat ' + batCls(d) + '"><i style="width:' + Math.round(d.battery) + '%"></i></div>') +
            (d.type === 'tracker' ? '<span class="dev-speed">' + esc(speed(d.speed)) + '</span>' : '<span class="dev-mode ' + (d.mode || '') + '">' + (d.mode || 'live').toUpperCase() + '</span>') +
            '</div></div>';
    }
    function renderRail() {
        var list = S.devices.filter(function (d) { return S.filter === 'all' || d.type === S.filter; });
        $('#railCount').textContent = list.length + '/' + S.devices.length;
        var html = list.map(railRow).join('');
        $('#railList').innerHTML = html || '<div class="rail-empty">' + esc(t('Nothing in the field yet. Use a device from your inventory to deploy it.')) + '</div>';
        $$('#railList .dev').forEach(function (el, i) { if (el.classList.contains('new')) el.style.animationDelay = Math.min(i * 22, 220) + 'ms'; el.addEventListener('click', function () { select(Number(el.getAttribute('data-id')), true); }); });
    }

    function select(id, focus) {
        S.selected = id && S.byId[id] ? id : null;
        map.selected = S.selected;
        renderRail(); renderInspector();
        if (S.view === 'devices') renderDevices();
        if (focus && S.selected && S.view === 'map') { var d = S.byId[S.selected]; map.center(d.x, d.y, Math.max(map.scale, 0.9)); }
    }

    // ─── inspector ─────────────────────────────────────────────
    function renderInspector(force) {
        var d = S.selected && S.byId[S.selected];
        $('#inspEmpty').hidden = !!d; $('#insp').hidden = !d;
        if (!d) { S.seen.insp = null; return; }
        // never rebuild under a hand that is typing in it
        var box = $('#insp');
        if (!force && document.activeElement && box.contains(document.activeElement) && document.activeElement.matches('input')) return;
        var fresh = S.seen.insp !== d.id; S.seen.insp = d.id;
        box.classList.toggle('new', fresh);
        var st = status(d);
        var q = d.signalQ || 0;
        var h = '<div class="insp-head"><div class="dev-ic ' + d.type + '">' + ICONS[d.type] + '</div><div class="insp-title">' +
            '<div class="insp-name"><input id="inspName" value="' + esc(d.label) + '" maxlength="20" spellcheck="false"></div>' +
            '<div class="insp-type">' + esc(t(TYPE_NAMES[d.type] || d.type).toUpperCase()) + ' · #' + d.id + '</div></div>' +
            '<button class="insp-close" id="inspClose" title="' + esc(t('Deselect')) + '">✕</button></div>';
        h += '<div class="insp-status"><span class="pill ' + st.cls + '"><span class="led ' + st.cls + '"></span>' + esc(st.txt) + '</span>';
        if (d.mode === 'stealth') h += '<span class="pill threat">' + esc(t('STEALTH')) + '</span>';
        if (d.type !== 'station') h += '<span class="pill">' + esc(t('SIGNAL')) + ' ' + q + '/4</span>';
        h += '<span class="pill">' + esc(ago(d.createdAt)) + '</span></div>';

        // gauges
        if (d.type !== 'station') {
            var bc = d.battery <= 5 ? 'var(--alert)' : d.battery <= 20 ? 'var(--warn)' : 'var(--online)';
            h += '<div class="gauges"><div class="gauge"><div class="ring" style="--p:' + Math.round(d.battery) + ';--ring-c:' + bc + '"><b>' + Math.round(d.battery) + '%</b></div><div><div class="lbl">' + esc(t('Battery')) + '</div><div class="val">' + esc(batteryEta(d)) + '</div></div></div>' +
                '<div class="gauge"><div class="sig' + (q <= 1 ? ' weak' : '') + '">' + [1, 2, 3, 4].map(function (i) { return '<i class="' + (i <= q ? 'on' : '') + '"></i>'; }).join('') + '</div><div><div class="lbl">' + esc(t('Uplink')) + '</div><div class="val">' + esc(q >= 3 ? t('Strong') : q === 2 ? t('Fair') : t('Weak')) + '</div></div></div></div>';
        }

        if (d.type === 'tracker') {
            h += '<div class="big' + (d.moving ? ' moving' : '') + '"><div class="n">' + (S.units === 'mph' ? Math.round((d.speed || 0) * 0.621371) : Math.round(d.speed || 0)) + '<small>' + (S.units === 'mph' ? 'mph' : 'km/h') + '</small></div><div class="l">' + esc(d.moving ? t('In motion') : d.signal === false ? t('Last known position') : t('Stationary')) + '</div></div>';
            h += '<div class="section"><div class="row"><span>' + esc(t('Plate')) + '</span><b>' + esc(d.plate || '--') + '</b></div><div class="row"><span>' + esc(t('Vehicle')) + '</span><b>' + esc(d.model || '--') + '</b></div><div class="row"><span>' + esc(t('Last movement')) + '</span><b>' + esc(d.lastMove ? ago(d.lastMove) + ' ' + t('ago') : '--') + '</b></div><div class="row"><span>' + esc(t('Breadcrumbs')) + '</span><b>' + ((d.trail || []).length) + '</b></div></div>';
            h += '<div class="btnrow"><button class="btn-soft' + (S.follow === d.id ? ' active' : '') + '" id="inspFollow">' + esc(S.follow === d.id ? t('Following on GPS') : t('Follow on GPS')) + '</button><button class="btn-ghost" id="inspWaypoint">' + esc(t('Waypoint')) + '</button></div>';
            h += '<div class="section"><span class="eyebrow">' + esc(t('PERIMETER ALERT')) + '</span>' +
                (d.perimeter && d.perimeter.r ? '<div class="row"><span>' + esc(t('Radius')) + '</span><input class="num" id="inspPerR" type="number" min="25" max="3000" step="25" value="' + d.perimeter.r + '"></div><div class="btnrow"><button class="btn-ghost sm" id="inspPerMove">' + esc(t('Move centre')) + '</button><button class="btn-danger sm" id="inspPerClear">' + esc(t('Clear')) + '</button></div>'
                    : '<button class="btn-ghost" id="inspPerSet">' + esc(t('Set a perimeter on the map')) + '</button>') + '</div>';
            h += '<div class="section"><span class="eyebrow">' + esc(t('SPEED ALERT')) + '</span><div class="row"><span>' + esc(t('Above (km/h)')) + '</span><input class="num" id="inspSpeed" type="number" min="0" max="400" step="5" placeholder="off" value="' + (d.speedAlert || '') + '"></div></div>';
        } else if (d.type === 'mic' || d.type === 'wire') {
            var live = S.monitor === d.id;
            h += '<div class="big' + (live ? ' moving' : '') + '"><div class="n">' + (d.present || 0) + '<small>' + esc(t('in range')) + '</small></div><div class="l">' + esc(d.type === 'wire' ? (t('Worn by') + ' ' + (d.carrierName || '?')) : tf('%s m radius', d.type === 'mic' ? 9 : 6)) + '</div></div>';
            h += '<div class="btnrow"><button class="btn' + (live ? ' on' : '') + '" id="inspListen">' + esc(live ? t('Listening · stop') : t('Listen')) + '</button></div>';
            if (!S.voice) h += '<div class="note"><span class="led alert"></span>' + esc(t('No voice bridge on this server: activity only, no live audio.')) + '</div>';
            h += '<div class="section"><div class="row"><span>' + esc(t('Listeners')) + '</span><b>' + (d.listeners || 0) + '</b></div></div>';
        } else if (d.type === 'camera') {
            var live = S.cam.id === d.id;
            h += '<div class="big' + (d.present > 0 ? ' moving' : '') + '"><div class="n">' + (d.present || 0) + '<small>' + esc(t('in view')) + '</small></div><div class="l">' + esc(d.lastMotion ? t('Last movement') + ' ' + ago(d.lastMotion) + ' ' + t('ago') : t('Nothing has moved')) + '</div></div>';
            h += '<div class="btnrow"><button class="btn' + (live ? ' on' : '') + '" id="inspWatch"' + (d.online === false ? ' disabled' : '') + '>' + esc(live ? t('Watching · close') : t('Watch the feed')) + '</button></div>';
            h += '<div class="section"><div class="row"><span>' + esc(t('Movement alerts')) + '</span><label class="tog"><input type="checkbox" id="inspMotion"' + (d.motion !== false ? ' checked' : '') + '><span></span></label></div>' +
                '<div class="row"><span>' + esc(t('Watching now')) + '</span><b>' + (d.viewers || 0) + '</b></div></div>';
        } else if (d.type === 'repeater') {
            h += '<div class="big"><div class="n">' + Math.round(d.range || 0) + '<small>m</small></div><div class="l">' + esc(t('Coverage radius')) + '</div></div>';
            h += '<div class="section"><div class="row"><span>' + esc(t('Extends the signal for every device inside it.')) + '</span></div></div>';
            h += '<div class="btnrow"><button class="btn-ghost" id="inspWaypoint">' + esc(t('Waypoint')) + '</button></div>';
        } else if (d.type === 'station') {
            h += '<div class="section"><div class="row"><span>' + esc(t('Antenna range')) + '</span><b>2.5 km</b></div><div class="row"><span>' + esc(t('Deployed by')) + '</span><b>' + esc(d.ownerName || '--') + '</b></div></div>';
            h += '<div class="btnrow"><button class="btn-ghost" id="inspWaypoint">' + esc(t('Waypoint')) + '</button></div>';
        }

        if (d.type !== 'station') {
            h += '<div class="section"><span class="eyebrow">' + esc(t('POWER MODE')) + '</span><div class="modes">' +
                ['live', 'eco', 'stealth'].map(function (m) {
                    var sub = m === 'live' ? t('fast updates') : m === 'eco' ? t('half the drain') : t('harder to detect');
                    return '<button class="mode ' + m + (d.mode === m ? ' active' : '') + '" data-mode="' + m + '"><b>' + m.toUpperCase() + '</b><small>' + esc(sub) + '</small></button>';
                }).join('') + '</div></div>';
        }
        h += '<div class="section"><div class="row"><span>' + esc(t('Position')) + '</span><b>' + Math.round(d.x) + ', ' + Math.round(d.y) + '</b></div></div>';
        if (d.type !== 'station' && d.type !== 'tracker') h += '<div class="btnrow"><button class="btn-ghost" id="inspWaypoint">' + esc(t('Waypoint')) + '</button></div>';

        box.innerHTML = h;

        $('#inspClose').addEventListener('click', function () { select(null); });
        var name = $('#inspName');
        name.addEventListener('change', function () { action({ action: 'rename', id: d.id, label: name.value }).then(function (r) { if (!r.ok) toast(t(r.error), 'err'); else { d.label = name.value; renderRail(); renderTicker(); } }); });
        name.addEventListener('keydown', function (e) { if (e.key === 'Enter') name.blur(); e.stopPropagation(); });
        $$('.mode', box).forEach(function (b) { b.addEventListener('click', function () { setMode(d, b.getAttribute('data-mode')); }); });
        var wp = $('#inspWaypoint'); if (wp) wp.addEventListener('click', function () { post('waypoint', { x: d.x, y: d.y }); toast(t('Waypoint set'), 'ok'); });
        var fl = $('#inspFollow'); if (fl) fl.addEventListener('click', function () {
            var on = S.follow !== d.id;
            action({ action: 'follow', id: on ? d.id : null }).then(function (r) { if (r.ok) { S.follow = on ? d.id : null; renderInspector(); toast(on ? t('The tracker now shows on your GPS') : t('GPS follow off'), 'ok'); } else toast(t(r.error), 'err'); });
        });
        var ps = $('#inspPerSet'); if (ps) ps.addEventListener('click', function () { startPerimeter(d); });
        var pm = $('#inspPerMove'); if (pm) pm.addEventListener('click', function () { startPerimeter(d); });
        var pc = $('#inspPerClear'); if (pc) pc.addEventListener('click', function () { action({ action: 'perimeter', id: d.id, r: null }).then(function (r) { if (r.ok) { d.perimeter = null; renderInspector(); } }); });
        var pr = $('#inspPerR'); if (pr) pr.addEventListener('change', function () { var r = Number(pr.value) || 100; action({ action: 'perimeter', id: d.id, x: d.perimeter.x, y: d.perimeter.y, r: r }).then(function (res) { if (res.ok) d.perimeter.r = Math.max(25, Math.min(3000, r)); }); });
        var sp = $('#inspSpeed'); if (sp) { sp.addEventListener('change', function () { var v = Number(sp.value) || null; action({ action: 'speedAlert', id: d.id, kmh: v }).then(function (r) { if (r.ok) d.speedAlert = v; else toast(t(r.error), 'err'); }); }); sp.addEventListener('keydown', function (e) { e.stopPropagation(); }); }
        var ls = $('#inspListen'); if (ls) ls.addEventListener('click', function () { listen(S.monitor === d.id ? null : d.id); });
        var wt = $('#inspWatch'); if (wt) wt.addEventListener('click', function () { if (S.cam.id === d.id) post('camStop'); else post('camWatch', { id: d.id }); });
        var mo = $('#inspMotion'); if (mo) mo.addEventListener('change', function () { action({ action: 'camera', op: 'motion', id: d.id, on: mo.checked }).then(function (r) { if (r.ok) d.motion = r.motion; else toast(t(r.error), 'err'); }); });
    }

    function batteryEta(d) {
        var hours = { tracker: 8, mic: 5, wire: 3, camera: 10, repeater: 18 }[d.type] || 6;
        var mult = { live: 1, eco: 0.5, stealth: 1.6 }[d.mode || 'live'] || 1;
        var left = d.battery / 100 * hours / mult;
        if (d.online === false) return t('Empty');
        if (left < 1) return Math.round(left * 60) + ' ' + t('min left');
        return left.toFixed(1) + ' ' + t('h left');
    }

    function setMode(d, mode) {
        action({ action: 'mode', id: d.id, mode: mode }).then(function (r) {
            if (r.ok) { d.mode = mode; renderInspector(); renderRail(); beep(mode === 'stealth' ? 300 : 640, 0.06, 0.03); }
            else toast(t(r.error), 'err');
        });
    }

    function startPerimeter(d) {
        S.mapMode = { id: d.id };
        map.mode = 'perimeter'; $('#map').classList.add('mode'); $('#mapMode').hidden = false;
        switchView('map');
    }
    function endPerimeter() { S.mapMode = null; map.mode = null; $('#map').classList.remove('mode'); $('#mapMode').hidden = true; }

    function listen(id) {
        action({ action: 'monitor', id: id }).then(function (r) {
            if (!r.ok) { toast(t(r.error), 'err'); return; }
            S.monitor = id || null;
            if (!id) { S.audioTargets = []; S.talking = {}; scope.active = false; scope.talking = 0; }
            renderInspector(); renderSys(); renderAudio();
            if (id) { switchView('audio'); toast(t('Feed open. Close the laptop with an earpiece in to keep listening.'), 'ok'); }
        });
    }

    // ─── views: devices / audio / log / deploy / network / system ──
    // ─── cameras ───────────────────────────────────────────────
    function renderCameras() {
        var cams = S.devices.filter(function (d) { return d.type === 'camera'; });
        $('#camGrid').innerHTML = cams.map(function (d) {
            var live = S.cam.id === d.id;
            return '<div class="camtile' + (live ? ' on' : '') + (d.id === S.selected ? ' selected' : '') + '" data-id="' + d.id + '">' +
                '<div class="camtile-shot"><span class="tag' + (live ? ' live' : '') + '">' + esc(live ? t('LIVE') : (d.online === false ? t('OFFLINE') : t('STANDBY'))) + '</span>' +
                '<span class="eye">' + ICONS.camera + '</span></div>' +
                '<div class="camtile-body"><div class="camtile-name"><span>' + esc(d.label) + '</span><span class="dev-mode ' + (d.mode || '') + '">' + (d.mode || 'live').toUpperCase() + '</span></div>' +
                '<div class="camtile-sub"><span>' + esc(d.present > 0 ? tf('%s in view', d.present) : t('Nothing in view')) + '</span><span class="mono">' + Math.round(d.battery) + '%</span></div></div></div>';
        }).join('') || '<div class="empty"><div class="big">◌</div>' + esc(t('No cameras yet. Fit one with the camera item, or with /spycamera.')) + '</div>';
        $$('#camGrid .camtile').forEach(function (el) {
            el.addEventListener('click', function () {
                var id = Number(el.getAttribute('data-id'));
                select(id);
                var d = S.byId[id];
                if (d && d.online === false) { toast(tf('%s is offline', d.label), 'err'); return; }
                post('camWatch', { id: id });
            });
        });
    }

    function camOpen(m) {
        S.cam.id = m.id; S.cam.label = m.label || ''; S.cam.night = false;
        S.cam.pan = m.pan || 75; S.cam.fovRange = m.fovRange || { min: 18, max: 70 };
        $('#camIdle').hidden = true; $('#camLive').hidden = false;
        $('#work').classList.add('feed');
        $('#laptop').classList.add('feedmode');
        $('#camName').textContent = m.label || '';
        $('#camNight').hidden = m.canNight === false;
        switchView('cameras', true);
        renderCameras(); renderRail(); renderInspector(true);
        beep(420, 0.08, 0.035, 'square');
    }
    function camClose() {
        S.cam.id = null;
        $('#camIdle').hidden = false; $('#camLive').hidden = true;
        $('#work').classList.remove('feed');
        $('#laptop').classList.remove('feedmode');
        // the map canvas was sized against a laptop sized workspace
        if (S.view === 'map') setTimeout(function () { map.resize(); map.clampView(); }, 30);
        renderCameras(); renderRail(); renderInspector(true);
        beep(360, 0.06, 0.03, 'square');
    }
    /** The readouts that keep changing while the feed is the only thing on screen. */
    function camOsd() {
        var d = S.byId[S.cam.id];
        if (!d) return;
        $('#camBat').textContent = Math.round(d.battery) + '%';
        $('#camWatch').textContent = tf('%s WATCHING', d.viewers || 1);
        $('#camName').textContent = d.label;
    }

    /** Steps to the next camera that is actually up, without leaving the feed. */
    function camStep(dir) {
        var cams = S.devices.filter(function (d) { return d.type === 'camera' && d.online !== false; });
        if (cams.length < 2) return;
        var i = 0;
        cams.forEach(function (d, k) { if (d.id === S.cam.id) i = k; });
        var next = cams[(i + dir + cams.length) % cams.length];
        if (next && next.id !== S.cam.id) { select(next.id); post('camWatch', { id: next.id }); }
    }

    function camState(m) {
        S.cam.night = !!m.night; S.cam.fov = m.fov; S.cam.rel = m.rel || 0; S.cam.pan = m.pan || S.cam.pan;
        var zoom = (S.cam.fovRange.max / Math.max(1, m.fov));
        $('#camZoomTxt').textContent = 'ZOOM ' + zoom.toFixed(1) + 'x';
        $('#camMode').textContent = m.night ? t('NIGHT') : t('DAY');
        $('#camNight').classList.toggle('active', !!m.night);
        $('#camPanDot').style.left = (50 + (S.cam.rel / (S.cam.pan || 75)) * 50) + '%';
        camOsd();
    }

    function bindCamera() {
        var port = $('#camPort'), drag = null, pend = { dx: 0, dy: 0 }, timer = null;
        var flush = function () {
            timer = null;
            if (!pend.dx && !pend.dy) return;
            post('camDrag', { dx: pend.dx, dy: pend.dy });
            pend.dx = 0; pend.dy = 0;
        };
        port.addEventListener('mousedown', function (e) { drag = { x: e.clientX, y: e.clientY }; port.classList.add('dragging'); });
        window.addEventListener('mouseup', function () { drag = null; port.classList.remove('dragging'); });
        window.addEventListener('mousemove', function (e) {
            if (!drag || !S.cam.id) return;
            pend.dx += e.clientX - drag.x; pend.dy += e.clientY - drag.y;
            drag.x = e.clientX; drag.y = e.clientY;
            // one message every 50 ms, never one per mouse move
            if (!timer) timer = setTimeout(flush, 50);
        });
        port.addEventListener('wheel', function (e) { e.preventDefault(); post('camZoom', { step: e.deltaY < 0 ? 4 : -4 }); }, { passive: false });
        $('#camIn').addEventListener('click', function () { post('camZoom', { step: 4 }); });
        $('#camOut').addEventListener('click', function () { post('camZoom', { step: -4 }); });
        $('#camCentre').addEventListener('click', function () { post('camRecentre'); });
        $('#camNight').addEventListener('click', function () { post('camNight', { on: !S.cam.night }); });
        $('#camClose').addEventListener('click', function () { post('camStop'); });
        $('#camPrev').addEventListener('click', function () { camStep(-1); });
        $('#camNext').addEventListener('click', function () { camStep(1); });
        setInterval(function () {
            if (!S.cam.id) return;
            $('#camClock').textContent = new Date().toTimeString().slice(0, 8);
        }, 1000);
    }

    function renderView() {
        if (S.view === 'cameras') renderCameras();
        else if (S.view === 'devices') renderDevices();
        else if (S.view === 'audio') renderAudio();
        else if (S.view === 'log') renderLog();
        else if (S.view === 'deploy') renderDeploy();
        else if (S.view === 'network') renderNetwork();
        else if (S.view === 'system') renderSystem();
        else if (S.view === 'map') {
            map.setData(S.devices, map.me, S.units);
            map.coverage = (S.snap && S.snap.coverage) || [];
            map.layers.trails = $('#layTrails').checked; map.layers.perims = $('#layPerims').checked;
            map.layers.stations = $('#layStations').checked;
            var lc = $('#layCoverage'); map.layers.coverage = lc ? lc.checked : true;
            $('#mapHint').textContent = t('drag · wheel zoom · click a device');
        }
    }

    function renderDevices() {
        var html = S.devices.map(function (d) {
            var st = status(d);
            var stat = d.type === 'tracker' ? '<div class="card-stat"><span>' + esc(t('Speed')) + '</span><b>' + esc(speed(d.speed)) + '</b></div><div class="card-stat"><span>' + esc(t('Plate')) + '</span><b>' + esc(d.plate || '--') + '</b></div>'
                : d.type === 'station' ? '<div class="card-stat"><span>' + esc(t('Deployed by')) + '</span><b>' + esc(d.ownerName || '--') + '</b></div>'
                : d.type === 'repeater' ? '<div class="card-stat"><span>' + esc(t('Coverage')) + '</span><b>' + Math.round(d.range || 0) + ' m</b></div>'
                : '<div class="card-stat"><span>' + esc(t('In range')) + '</span><b>' + (d.present || 0) + '</b></div>';
            var isNew = !S.seen.cards[d.id]; S.seen.cards[d.id] = true;
            return '<div class="card' + (isNew ? ' new' : '') + (d.id === S.selected ? ' selected' : '') + '" data-id="' + d.id + '"><div class="card-top"><div class="dev-ic ' + d.type + '">' + ICONS[d.type] + '</div><div><div class="card-title">' + esc(d.label) + '</div><div class="card-type">' + esc(t(TYPE_NAMES[d.type]).toUpperCase()) + '</div></div></div>' +
                stat + (d.type !== 'station' ? '<div class="card-stat"><span>' + esc(t('Battery')) + '</span><b>' + Math.round(d.battery) + '%</b></div>' : '') +
                '<div class="card-foot"><span class="pill ' + st.cls + '"><span class="led ' + st.cls + '"></span>' + esc(st.txt) + '</span>' + (d.type !== 'station' ? '<span class="dev-mode ' + (d.mode || '') + '">' + (d.mode || 'live').toUpperCase() + '</span>' : '') + '</div></div>';
        }).join('');
        $('#devGrid').innerHTML = html || '<div class="empty"><div class="big">◌</div>' + esc(t('Nothing in the field yet. Use a device from your inventory to deploy it.')) + '</div>';
        $$('#devGrid .card').forEach(function (el, i) { if (el.classList.contains('new')) el.style.animationDelay = Math.min(i * 30, 240) + 'ms'; el.addEventListener('click', function () { select(Number(el.getAttribute('data-id'))); }); });
    }

    function renderAudio() {
        var m = S.monitor && S.byId[S.monitor];
        $('#audioDevice').textContent = m ? m.label : t('No feed selected');
        $('#audioSub').textContent = m ? (m.type === 'wire' ? t('Body wire worn by') + ' ' + (m.carrierName || '?') : t('Room microphone, one way. They hear nothing.')) : t('Pick a microphone or a wire and press Listen.');
        $('#audioStop').hidden = !m;
        $('#scopeTag').textContent = m ? 'LIVE · ' + m.label : 'IDLE';
        $('#scopeTag').classList.toggle('live', !!m);
        $('#voiceNote').hidden = S.voice;
        scope.active = !!m;
        var talking = 0; Object.keys(S.talking).forEach(function (k) { if (S.talking[k]) talking++; });
        scope.talking = talking;
        $('#voicesCount').textContent = S.audioTargets.length;
        $('#voices').innerHTML = S.audioTargets.map(function (v) {
            var on = !!S.talking[v.sid];
            return '<div class="voice' + (on ? ' talking' : '') + '"><div class="bars"><i></i><i></i><i></i><i></i></div><div class="voice-name">' + esc(v.who || ('#' + v.sid)) + '</div><div class="voice-dist">' + (v.dist != null ? v.dist.toFixed(1) + ' m' : '') + '</div><div class="voice-vol">' + Math.round((v.vol || 1) * 100) + '%</div></div>';
        }).join('') || '<div class="empty">' + esc(m ? t('Nobody inside the range right now.') : t('No feed.')) + '</div>';
        $('#audioInfo').innerHTML = m ? '<span>' + esc(t('Device')) + '</span><b>' + esc(m.label) + '</b><span>' + esc(t('Range')) + '</span><b>' + (m.type === 'mic' ? 9 : 6) + ' m</b><span>' + esc(t('Direction')) + '</span><b>' + esc(t('one way')) + '</b><span>' + esc(t('Earpiece')) + '</span><b>' + esc(S.earpiece ? t('in') : t('out')) + '</b><span>' + esc(t('Battery')) + '</span><b>' + Math.round(m.battery) + '%</b>' : '';
    }

    function renderLog() {
        var list = S.events.filter(function (e) { return S.logFilter === 'all' || e.kind === S.logFilter || (S.logFilter === 'alert' && e.kind === 'alert'); });
        $('#feed').innerHTML = list.slice().reverse().map(function (e) {
            var led = e.kind === 'alert' ? 'alert' : e.kind === 'battery' ? 'warn' : e.kind === 'track' ? 'data' : e.kind === 'audio' ? 'brand' : e.kind === 'deploy' ? 'on' : '';
            var isNew = !e._shown; e._shown = true;
            return '<div class="ev ' + e.kind + (isNew ? ' new' : '') + '"><span class="t">' + timeStr(e.t) + '</span><span class="led ' + led + '"></span><span class="txt">' + esc(t(e.text)) + '</span></div>';
        }).join('') || '<div class="empty">' + esc(t('Quiet. Events show up here as they happen.')) + '</div>';
    }

    var DEPLOY = [
        ['station', 'Listening post', 'Laptop, cable and antenna. Place it on flat ground: it is the only way into this interface, and the antenna gives every device its uplink.'],
        ['tracker', 'GPS tracker', 'Sticks under a vehicle. Live position, speed, breadcrumbs, perimeter and speed alerts, GPS follow.'],
        ['mic', 'Room microphone', 'Sticks to any surface. Listen in one way to everyone within 9 m. They hear nothing.'],
        ['wire', 'Body wire', 'Planted on a person, or worn by an undercover operator. Follows them everywhere.'],
        ['camera', 'Spy camera', 'Fitted to any surface and watched live from this laptop. Pans, tilts, zooms, sees in the dark, and calls you when something moves.'],
        ['repeater', 'Signal repeater', 'Stood on the ground to extend the coverage circle. Devices inside a repeater keep a strong signal far from any station. Also with /spyantena.'],
        ['earpiece', 'Earpiece', 'Keeps the audio feed and alerts with you after you close the laptop.'],
        ['detector', 'Detector', 'Handheld sweep. Finds hidden devices within 24 m (12 m in stealth) and pulls them.'],
        ['battery', 'Battery', 'Swap into any device in the field to bring it back to 100%.'],
    ];
    function renderDeploy() {
        var lim = (S.snap && S.snap.limits) || {};
        $('#deployGrid').innerHTML = DEPLOY.map(function (r) {
            var n = S.inventory[r[0]] || 0;
            var used = S.devices.filter(function (d) { return d.type === r[0]; }).length;
            var max = lim[r[0]];
            return '<div class="dep"><div class="dep-img"><img src="../inventory_images/spy_' + r[0] + '.png" alt=""></div><div><div class="dep-title"><span>' + esc(t(r[1])) + '</span><span class="dep-count' + (n ? '' : ' zero') + '">×' + n + '</span></div><p>' + esc(t(r[2])) + '</p>' +
                (max ? '<div class="dep-limit"><span>' + esc(t('FIELDED')) + '</span><i><b style="width:' + Math.round(used / max * 100) + '%"></b></i><span>' + used + '/' + max + '</span></div>' : '') + '</div></div>';
        }).join('');
        if (!S.seen.deploy) { S.seen.deploy = true; $$('#deployGrid .dep').forEach(function (el, i) { el.classList.add('new'); el.style.animationDelay = (i * 30) + 'ms'; }); }
    }

    function renderNetwork() {
        var net = S.snap && S.snap.net; if (!net) return;
        $('#netDesc').textContent = net.kind === 'job' ? t('Shared automatically with everyone in your job. Every device your colleagues place shows up here.')
            : net.kind === 'crew' ? t('A crew. Devices placed by any member show up for everyone in it.')
            : t('Your private network. Create a pairing code to bring others in, or enter one to join theirs.');
        var mem = net.members || [];
        $('#memCount').textContent = net.kind === 'job' ? '∞' : (mem.length + 1);
        var html = '<div class="mem"><span class="led on"></span><div class="n">' + esc(S.snap.me.name) + '<small>' + esc(net.leader ? t('LEADER') : t('MEMBER')) + '</small></div><span class="pill brand">' + esc(t('YOU')) + '</span></div>';
        html += mem.map(function (m) {
            return '<div class="mem"><span class="led ' + (m.online ? 'on' : '') + '"></span><div class="n">' + esc(m.name || t('Offline member')) + '<small>' + esc(m.license.slice(0, 14)) + '…</small></div>' + (net.leader ? '<button class="btn-danger sm" data-kick="' + esc(m.license) + '">' + esc(t('Remove')) + '</button>' : '') + '</div>';
        }).join('');
        if (net.kind === 'job') html = '<div class="empty">' + esc(t('Everyone on duty in your job is a member.')) + '</div>';
        $('#memCount').textContent = net.kind === 'job' ? '' : (mem.length + 1);
        $('#members').innerHTML = html;
        $$('#members [data-kick]').forEach(function (b) { b.addEventListener('click', function () { action({ action: 'pairing', op: 'kick', license: b.getAttribute('data-kick') }).then(function (r) { if (r.ok) refresh(); else toast(t(r.error), 'err'); }); }); });

        var p = '';
        if (net.kind === 'job') p = '<div class="empty">' + esc(t('Job networks need no pairing.')) + '</div>';
        else {
            if (net.leader) {
                p += net.code ? '<div class="code"><b>' + esc(net.code.code) + '</b><small>' + esc(t('EXPIRES')) + ' ' + timeStr(net.code.expires) + '</small></div><p>' + esc(t('Give this code to someone at their own laptop. Their devices merge into your network.')) + '</p><button class="btn-ghost" id="pairNew">' + esc(t('New code')) + '</button>'
                    : '<p>' + esc(t('Invite others: they enter your code at their laptop and their devices merge into your network.')) + '</p><button class="btn" id="pairNew">' + esc(t('Create a pairing code')) + '</button>';
            }
            if (net.kind === 'crew') p += '<button class="btn-danger" id="pairLeave">' + esc(t('Leave the crew')) + '</button>';
            else p += '<div class="field"><input class="inp" id="pairCode" maxlength="6" placeholder="' + esc(t('CODE')) + '"><button class="btn-soft" id="pairJoin">' + esc(t('Join')) + '</button></div>';
        }
        $('#pairing').innerHTML = p;
        var pn = $('#pairNew'); if (pn) pn.addEventListener('click', function () { action({ action: 'pairing', op: 'create' }).then(function (r) { if (r.ok) { S.snap.net.code = r.code; renderNetwork(); beep(700, 0.08, 0.04); } else toast(t(r.error), 'err'); }); });
        var pj = $('#pairJoin'); if (pj) pj.addEventListener('click', function () { action({ action: 'pairing', op: 'join', code: $('#pairCode').value }).then(function (r) { if (r.ok) toast(t('Joined. Open the laptop again.'), 'ok'); else toast(t(r.error), 'err'); }); });
        var pc = $('#pairCode'); if (pc) pc.addEventListener('keydown', function (e) { e.stopPropagation(); if (e.key === 'Enter') pj.click(); });
        var pl = $('#pairLeave'); if (pl) pl.addEventListener('click', function () { action({ action: 'pairing', op: 'leave' }).then(function (r) { if (!r.ok) toast(t(r.error), 'err'); }); });
    }

    function renderSystem() {
        $$('#setUnits button').forEach(function (b) { b.classList.toggle('active', b.getAttribute('data-v') === S.units); });
        var accentRow = $('#setAccent') && $('#setAccent').closest('.setrow');
        if (accentRow) accentRow.hidden = S.allowAccent === false;
        if (S.allowAccent !== false) {
            var cur = SpyTheme.current().toUpperCase();
            $('#setAccent').innerHTML = SpyTheme.PRESETS.map(function (c) { return '<button class="sw' + (c.toUpperCase() === cur ? ' active' : '') + '" style="background:' + c + '" data-c="' + c + '" title="' + c + '"></button>'; }).join('');
            $$('#setAccent .sw').forEach(function (b) { b.addEventListener('click', function () { SpyTheme.pick(b.getAttribute('data-c')); renderSystem(); }); });
        }
        $('#setScan').checked = S.settings.scan !== false;
        $('#setSound').checked = S.settings.sound !== false;
        $('#aboutKv').innerHTML = '<span>' + esc(t('Version')) + '</span><b>1.0.0</b><span>' + esc(t('Station')) + '</span><b>#' + (S.station || '--') + '</b><span>' + esc(t('Voice bridge')) + '</span><b>' + esc(S.voice ? t('online') : t('missing')) + '</b><span>' + esc(t('Operator')) + '</span><b>' + esc(S.snap && S.snap.me ? S.snap.me.name : '') + '</b>';
    }

    function renderTicker() {
        var last = S.events.slice(-6).reverse();
        $('#ticker').innerHTML = last.map(function (e) {
            var led = e.kind === 'alert' ? 'alert' : e.kind === 'battery' ? 'warn' : e.kind === 'track' ? 'data' : e.kind === 'audio' ? 'brand' : 'on';
            var isNew = !e._ticked; e._ticked = true;
            return '<span' + (isNew ? ' class="new"' : '') + '><i class="led ' + led + '"></i><b>' + timeStr(e.t) + '</b> ' + esc(t(e.text)) + '</span>';
        }).join('') || '<span>' + esc(t('Uplink established. Waiting for events.')) + '</span>';
    }

    function refresh() {
        action({ action: 'refresh' }).then(function (snap) {
            if (!snap || !snap.ok) return;
            S.snap = snap; S.inventory = snap.inventory || {}; S.follow = snap.follow || null; S.monitor = snap.monitor || null;
            if (snap.events) S.events = snap.events.slice();
            setDevices(snap.devices || [], true);
            renderAll();
        });
    }

    // ─── incoming ──────────────────────────────────────────────
    function onDelta(d) {
        if (!d) return;
        setDevices(d.devices || [], false);
        if (d.me) map.me = { x: d.me.x, y: d.me.y };
        map.setData(S.devices, map.me, S.units);
        renderSys(); renderRail();
        if (S.selected) renderInspector();
        if (S.view === 'devices') renderDevices();
        if (S.view === 'audio') renderAudio();
        if (S.view === 'cameras') renderCameras();
        if (S.cam.id) camOsd();
    }
    function onEvent(ev) {
        if (!ev) return;
        S.events.push(ev); if (S.events.length > 300) S.events.shift();
        if (ev.kind === 'alert' || ev.kind === 'battery') { S.alerts++; chime(ev.kind === 'alert' ? 'alert' : 'soft'); toast(t(ev.text), ev.kind === 'alert' ? 'err' : ''); }
        renderTicker(); renderSys();
        if (S.view === 'log') renderLog();
    }

    window.addEventListener('message', function (e) {
        var m = e.data || {};
        switch (m.a) {
            case 'open': open(m); break;
            case 'close': close(); break;
            case 'delta': if (S.open) onDelta(m.delta); break;
            case 'event': if (S.open) onEvent(m.event); break;
            case 'locale': setLocale(m.locale); break;
            case 'audio':
                S.audioTargets = m.targets || [];
                if (!m.active) { S.monitor = null; S.talking = {}; }
                else S.monitor = m.device || S.monitor;
                if (S.open) { renderSys(); renderAudio(); if (S.selected) renderInspector(); }
                break;
            case 'va':
                S.talking[m.sid] = !!m.on;
                if (S.open) renderAudio();
                break;
            case 'comms': renderComms(m); break;
            case 'camOpen': camOpen(m); break;
            case 'camClose': camClose(); break;
            case 'camState': camState(m); break;
            case 'chime': chime(m.kind); break;
            case 'placeHud': placeHud(m); break;
            case 'detector': if (m.locale) setLocale(m.locale); detector(m); break;
            case 'fit': if (m.locale) setLocale(m.locale); fitShow(m); break;
        }
    });

    // ─── Two way comms indicator ───────────────────────────────
    function renderComms(m) {
        var el = $('#sysComms'); if (!el) return;
        if (!m.ready) { el.hidden = true; el.classList.remove('live'); return; }
        el.hidden = false;
        var on = !!m.on;
        el.classList.toggle('live', on);
        var txt = $('#sysCommsText');
        if (txt) txt.textContent = on
            ? (t('COMMS') + ' · ' + t('LINK'))
            : (t('COMMS') + ' ' + t('STANDBY'));
        el.title = on && m.channel ? (t('Channel') + ' ' + m.channel) : '';
    }

    // ─── HUD: placement ────────────────────────────────────────
    function placeHud(m) {
        var el = $('#placeHud');
        if (!m.on) { el.hidden = true; return; }
        el.hidden = false;
        var ok = m.ok !== false;
        var st = el.querySelector('.hp-status');
        st.classList.toggle('ok', ok); st.classList.toggle('bad', !ok);
        $('#placeState').textContent = ok ? t('READY') : t('BLOCKED');
        $('#placeTitle').textContent = m.title || '';
        if (m.keys) $('#placeKeys').innerHTML = m.keys.map(function (k) { return '<div><kbd>' + esc(k.k) + '</kbd><span>' + esc(k.l) + '</span></div>'; }).join('');
    }

    // ─── HUD: detector ─────────────────────────────────────────
    var det = { on: false, hits: [], heading: 0, range: 24, sweep: 0, nextClick: 0, mode: 'foreign', strength: 0, lockId: null };

    /** Does this contact drive the readouts in the current mode? */
    function detCounts(h) { return det.mode === 'all' || !h.mine; }

    /** Contact position in the player's own frame: +ahead, +right (metres). */
    function detLocal(h) {
        // heading h looks along (-sin h, cos h); its right hand is (cos h, sin h)
        var hr = det.heading * Math.PI / 180;
        return {
            right: h.dx * Math.cos(hr) + h.dy * Math.sin(hr),
            ahead: -h.dx * Math.sin(hr) + h.dy * Math.cos(hr),
        };
    }

    function detector(m) {
        var el = $('#detector');
        if (!m.on) { det.on = false; el.hidden = true; return; }
        el.hidden = false;
        if (!det.on) { det.on = true; det.hits = []; detLoop(); }
        if (m.hits) det.hits = m.hits;
        if (m.heading !== undefined) det.heading = m.heading;
        if (m.range) det.range = m.range;
        if (m.mode) det.mode = m.mode;
        if (m.key) $('#detKey').textContent = String(m.key).toUpperCase();
        $$('#detMode .det-mode-opt').forEach(function (o) { o.classList.toggle('on', o.getAttribute('data-m') === det.mode); });

        var nearest = null, count = 0;
        det.hits.forEach(function (h) { if (!detCounts(h)) return; count++; if (!nearest || h.dist < nearest.dist) nearest = h; });

        $('#detCount').textContent = count;
        var pct = nearest ? Math.round(Math.max(0, Math.min(1, nearest.strength)) * 100) : 0;
        var fill = $('#detMeter');
        fill.style.width = pct + '%';
        // the colour ramp belongs to the whole bar, not to the filled part:
        // stretch the gradient back to full width so 70% really reads amber
        fill.style.backgroundSize = (pct > 0 ? (10000 / pct) : 100) + '% 100%';
        $('#detPct').textContent = pct + '%';

        var dist = $('#detDist');
        if (nearest) {
            dist.innerHTML = nearest.dist.toFixed(1) + '<small>m</small>';
            var l = detLocal(nearest);
            var brg = Math.round((Math.atan2(l.right, l.ahead) * 180 / Math.PI + 360) % 360);
            $('#detBrg').textContent = ('00' + brg).slice(-3) + '°';
        } else {
            dist.innerHTML = '<span class="det-none">' + esc(t('No contact')) + '</span>';
            $('#detBrg').textContent = '---';
        }
        var lock = !!nearest && nearest.dist < 3;
        dist.classList.toggle('hot', lock);

        var st = $('#detStatus');
        st.classList.remove('ok', 'bad', 'lock', 'warn');
        if (m.pulling) { st.classList.add('warn'); $('#detLabel').textContent = t('PULLING'); }
        else if (lock) { st.classList.add('lock'); $('#detLabel').textContent = t('SIGNAL LOCK'); }
        else if (nearest) { st.classList.add('warn'); $('#detLabel').textContent = t('SIGNAL'); }
        else { st.classList.add('ok'); $('#detLabel').textContent = t('SWEEPING'); }

        $('#detPull').hidden = !m.pull;
        det.strength = nearest ? nearest.strength : 0;
        det.lockId = nearest ? nearest.id : null;
    }

    function detLoop() {
        if (!det.on) return;
        var c = $('#detRadar'), ctx = c.getContext('2d');
        var W = c.width, H = c.height, cx = W / 2, cy = H / 2, R = W / 2 - 14;
        var k = W / 228;
        var brand = SpyTheme.css('--brand-500'), threat = SpyTheme.css('--threat'), online = SpyTheme.css('--online');
        ctx.clearRect(0, 0, W, H);

        // bezel and face
        var face = ctx.createRadialGradient(cx, cy, 0, cx, cy, R + 12 * k);
        face.addColorStop(0, '#0F151D'); face.addColorStop(1, '#05070A');
        ctx.fillStyle = face; ctx.beginPath(); ctx.arc(cx, cy, R + 12 * k, 0, Math.PI * 2); ctx.fill();
        ctx.strokeStyle = 'rgba(255,255,255,.10)'; ctx.lineWidth = 1.5 * k; ctx.beginPath(); ctx.arc(cx, cy, R + 11 * k, 0, Math.PI * 2); ctx.stroke();

        // range rings and cross
        ctx.strokeStyle = 'rgba(242,244,248,.08)'; ctx.lineWidth = 1 * k;
        [1 / 3, 2 / 3, 1].forEach(function (f) { ctx.beginPath(); ctx.arc(cx, cy, R * f, 0, Math.PI * 2); ctx.stroke(); });
        ctx.beginPath(); ctx.moveTo(cx, cy - R); ctx.lineTo(cx, cy + R); ctx.moveTo(cx - R, cy); ctx.lineTo(cx + R, cy); ctx.stroke();

        // bearing ticks, every 10 degrees, longer every 30 and 90
        for (var a = 0; a < 360; a += 10) {
            var ar = a * Math.PI / 180, len = a % 90 === 0 ? 9 : a % 30 === 0 ? 6 : 3;
            ctx.strokeStyle = a % 90 === 0 ? 'rgba(242,244,248,.45)' : 'rgba(242,244,248,.18)';
            ctx.beginPath();
            ctx.moveTo(cx + Math.sin(ar) * (R + 1 * k), cy - Math.cos(ar) * (R + 1 * k));
            ctx.lineTo(cx + Math.sin(ar) * (R + (1 + len) * k), cy - Math.cos(ar) * (R + (1 + len) * k));
            ctx.stroke();
        }
        // ring labels: metres at each third
        ctx.font = '600 ' + Math.round(8 * k) + 'px "Geist Mono", monospace';
        ctx.fillStyle = 'rgba(242,244,248,.28)'; ctx.textAlign = 'left'; ctx.textBaseline = 'middle';
        [1 / 3, 2 / 3].forEach(function (f) { ctx.fillText(Math.round(det.range * f) + '', cx + 3 * k, cy - R * f + 6 * k); });

        // sweep with a fading wake
        det.sweep = (det.sweep + 0.045) % (Math.PI * 2);
        if (ctx.createConicGradient) {
            var g = ctx.createConicGradient(det.sweep - Math.PI / 2 - 0.9, cx, cy);
            g.addColorStop(0, SpyTheme.rgba(brand, 0));
            g.addColorStop(0.14, SpyTheme.rgba(brand, .22));
            g.addColorStop(0.145, SpyTheme.rgba(brand, .55));
            g.addColorStop(0.15, SpyTheme.rgba(brand, 0));
            g.addColorStop(1, SpyTheme.rgba(brand, 0));
            ctx.fillStyle = g; ctx.beginPath(); ctx.arc(cx, cy, R, 0, Math.PI * 2); ctx.fill();
        }

        // contacts, in the player's frame: ahead is up, right is right
        var t0 = performance.now();
        det.hits.forEach(function (h) {
            var l = detLocal(h);
            var scale = Math.min(1, Math.hypot(l.right, l.ahead) / det.range);
            var len = Math.hypot(l.right, l.ahead) || 1;
            var px = cx + (l.right / len) * scale * R, py = cy - (l.ahead / len) * scale * R;
            var live = detCounts(h);
            var col = h.mine ? online : threat;
            ctx.globalAlpha = live ? 1 : .45;
            ctx.shadowColor = col; ctx.shadowBlur = (live ? 10 : 0) * k; ctx.fillStyle = col;
            ctx.beginPath(); ctx.arc(px, py, (3 + 2.5 * h.strength) * k, 0, Math.PI * 2); ctx.fill();
            ctx.shadowBlur = 0; ctx.globalAlpha = 1;
            if (live && h.id === det.lockId) {
                // a target box around the one the readouts are about
                var s = (9 + 1.5 * Math.sin(t0 / 140)) * k;
                ctx.strokeStyle = SpyTheme.rgba(col, .85); ctx.lineWidth = 1.4 * k;
                var q = s * 0.45;
                [[-1, -1], [1, -1], [1, 1], [-1, 1]].forEach(function (d) {
                    ctx.beginPath();
                    ctx.moveTo(px + d[0] * s, py + d[1] * (s - q)); ctx.lineTo(px + d[0] * s, py + d[1] * s); ctx.lineTo(px + d[0] * (s - q), py + d[1] * s);
                    ctx.stroke();
                });
            }
        });

        // the operator, pointing ahead
        ctx.fillStyle = '#F2F4F8';
        ctx.beginPath(); ctx.moveTo(cx, cy - 6 * k); ctx.lineTo(cx + 4.5 * k, cy + 5 * k); ctx.lineTo(cx, cy + 2.5 * k); ctx.lineTo(cx - 4.5 * k, cy + 5 * k); ctx.closePath(); ctx.fill();

        // geiger clicks, only for contacts that count in this mode
        if (det.strength > 0.02 && t0 > det.nextClick) {
            beep(1400 + det.strength * 900, 0.03, 0.035 + det.strength * 0.04, 'square');
            det.nextClick = t0 + Math.max(70, 900 * (1 - det.strength) * (1 - det.strength));
        }
        requestAnimationFrame(detLoop);
    }

    // ─── HUD: detector fit editor ──────────────────────────────
    var FIT_STEPS = { fine: { pos: 0.001, rot: 0.5 }, normal: { pos: 0.005, rot: 2 }, coarse: { pos: 0.02, rot: 10 } };
    var fit = { on: false, offset: { x: 0, y: 0, z: 0 }, rot: { x: 0, y: 0, z: 0 }, step: 'normal', view: 'hand' };

    function fitRow(group, ax) {
        var isRot = group === 'rot';
        var v = fit[group][ax];
        var txt = isRot ? v.toFixed(1) + '<small>°</small>' : v.toFixed(3) + '<small>m</small>';
        return '<div class="fit-row" data-g="' + group + '" data-ax="' + ax + '"><span class="ax ' + ax + '">' + ax.toUpperCase() + '</span>' +
            '<button data-d="-1">−</button><span class="val">' + txt + '</span><button data-d="1">+</button></div>';
    }
    function fitRender() {
        $('#fitPos').innerHTML = ['x', 'y', 'z'].map(function (a) { return fitRow('offset', a); }).join('');
        $('#fitRot').innerHTML = ['x', 'y', 'z'].map(function (a) { return fitRow('rot', a); }).join('');
        $$('#fitStep button').forEach(function (b) { b.classList.toggle('active', b.getAttribute('data-s') === fit.step); });
        $$('#fitView button').forEach(function (b) { b.classList.toggle('active', b.getAttribute('data-v') === fit.view); });
    }
    function fitNudge(group, ax, dir) {
        var s = FIT_STEPS[fit.step];
        var amt = group === 'rot' ? s.rot : s.pos;
        var v = fit[group][ax] + dir * amt;
        if (group === 'rot') { v = ((v + 180) % 360 + 360) % 360 - 180; v = Math.round(v * 10) / 10; }
        else { v = Math.max(-0.5, Math.min(0.5, Math.round(v * 10000) / 10000)); }
        fit[group][ax] = v;
        // only the one value label changes: rebuilding the rows mid hold would
        // drop the button under the pointer and end the repeat
        var row = document.querySelector('.fit-row[data-g="' + group + '"][data-ax="' + ax + '"] .val');
        if (row) row.innerHTML = group === 'rot' ? v.toFixed(1) + '<small>°</small>' : v.toFixed(3) + '<small>m</small>';
        post('fitSet', { offset: fit.offset, rot: fit.rot });
    }
    function fitShow(m) {
        var el = $('#fit');
        if (!m.on) { fit.on = false; el.hidden = true; return; }
        fit.on = true; el.hidden = false;
        if (m.offset) fit.offset = { x: +m.offset.x, y: +m.offset.y, z: +m.offset.z };
        if (m.rot) fit.rot = { x: +m.rot.x, y: +m.rot.y, z: +m.rot.z };
        if (m.view) fit.view = m.view;
        fitRender();
    }
    function bindFit() {
        var hold = null;
        var stop = function () { if (hold) { clearTimeout(hold.t); clearInterval(hold.i); hold = null; } };
        $('#fit').addEventListener('mousedown', function (e) {
            var b = e.target.closest('.fit-row button'); if (!b) return;
            var row = b.closest('.fit-row');
            var g = row.getAttribute('data-g'), ax = row.getAttribute('data-ax'), d = Number(b.getAttribute('data-d'));
            fitNudge(g, ax, d);
            stop();
            hold = { t: setTimeout(function () { hold.i = setInterval(function () { fitNudge(g, ax, d); }, 70); }, 320) };
        });
        window.addEventListener('mouseup', stop);
        $('#fit').addEventListener('mouseleave', stop);
        $('#fit').addEventListener('wheel', function (e) {
            var row = e.target.closest('.fit-row'); if (!row) return;
            e.preventDefault();
            fitNudge(row.getAttribute('data-g'), row.getAttribute('data-ax'), e.deltaY < 0 ? 1 : -1);
        }, { passive: false });
        $$('#fitStep button').forEach(function (b) { b.addEventListener('click', function () { fit.step = b.getAttribute('data-s'); fitRender(); }); });
        $$('#fitView button').forEach(function (b) { b.addEventListener('click', function () { fit.view = b.getAttribute('data-v'); fitRender(); post('fitView', { view: fit.view }); }); });
        $('#fitReset').addEventListener('click', function () { post('fitReset'); });
        $('#fitCancel').addEventListener('click', function () { post('fitCancel'); });
        $('#fitSave').addEventListener('click', function () { post('fitSave'); });
        document.addEventListener('keydown', function (e) { if (fit.on && e.key === 'Escape') post('fitCancel'); });
    }

    // ─── wiring ────────────────────────────────────────────────
    function init() {
        loadSettings();
        SpyTheme.init('#FFB020');
        map = new SpyMap($('#map'), {
            onSelect: function (id) { select(id); },
            onPerimeter: function (x, y) {
                var mm = S.mapMode; if (!mm) return;
                var d = S.byId[mm.id]; endPerimeter(); if (!d) return;
                var r = (d.perimeter && d.perimeter.r) || 150;
                action({ action: 'perimeter', id: d.id, x: x, y: y, r: r }).then(function (res) { if (res.ok) { d.perimeter = { x: x, y: y, r: r }; renderInspector(); toast(t('Perimeter set'), 'ok'); } else toast(t(res.error), 'err'); });
            },
        });
        scope = new SpyScope($('#scope'));

        $$('.dock-btn').forEach(function (b) { b.addEventListener('click', function () { switchView(b.getAttribute('data-view')); }); });
        $$('#railChips .chip').forEach(function (c) { c.addEventListener('click', function () { S.filter = c.getAttribute('data-f'); $$('#railChips .chip').forEach(function (x) { x.classList.toggle('active', x === c); }); renderRail(); }); });
        $$('#logChips .chip').forEach(function (c) { c.addEventListener('click', function () { S.logFilter = c.getAttribute('data-f'); $$('#logChips .chip').forEach(function (x) { x.classList.toggle('active', x === c); }); renderLog(); }); });
        $('#btnClose').addEventListener('click', requestClose);
        $('#mapZoomIn').addEventListener('click', function () { map.zoomBy(1.4); });
        $('#mapZoomOut').addEventListener('click', function () { map.zoomBy(1 / 1.4); });
        $('#mapCenterMe').addEventListener('click', function () { if (map.me) map.center(map.me.x, map.me.y, Math.max(map.scale, 1.0)); });
        $('#mapFit').addEventListener('click', function () { map.fitAll(); });
        ['layTrails', 'layPerims', 'layStations', 'layCoverage'].forEach(function (id) { var el = $('#' + id); if (el) el.addEventListener('change', renderView); });
        $('#mapModeCancel').addEventListener('click', endPerimeter);
        $('#audioStop').addEventListener('click', function () { listen(null); });
        $$('#setUnits button').forEach(function (b) { b.addEventListener('click', function () { S.units = b.getAttribute('data-v'); S.settings.units = S.units; saveSettings(); renderSystem(); renderRail(); if (S.selected) renderInspector(); }); });
        $('#setScan').addEventListener('change', function () { S.settings.scan = $('#setScan').checked; saveSettings(); $('#scanlines').classList.toggle('off', !S.settings.scan); });
        $('#setSound').addEventListener('change', function () { S.settings.sound = $('#setSound').checked; saveSettings(); });
        bindCamera();
        bindFit();

        document.addEventListener('keydown', function (e) {
            if (!S.open) return;
            // ESC steps back one layer at a time: out of the feed, out of a
            // map tool, and only then out of the laptop itself
            if (e.key === 'Escape') { if (S.cam.id) post('camStop'); else if (S.mapMode) endPerimeter(); else requestClose(); }
            else if (e.key >= '1' && e.key <= '8' && !e.target.matches('input,select')) { var v = ['map', 'devices', 'cameras', 'audio', 'log', 'deploy', 'network', 'system'][Number(e.key) - 1]; if (v) switchView(v); }
        });

        setInterval(function () { if (S.open) $('#sysClock').textContent = timeStr(); }, 1000);
        $('#sysClock').textContent = timeStr();

        // VU follows the scope energy
        setInterval(function () { if (S.open && S.view === 'audio') $('#vuFill').style.width = Math.round(scope.level * 100) + '%'; }, 90);

        if (DEV) devBoot();
    }

    // ─── dev harness (open the page with ?dev=1 in a browser) ──
    function devAnswer(name, data) {
        if (name === 'action') {
            if (data.action === 'pairing' && data.op === 'create') return { ok: true, code: { code: 'K7X2PQ', expires: Date.now() / 1000 + 600 } };
            if (data.action === 'monitor') return { ok: true };
            return { ok: true };
        }
        return { ok: true };
    }
    function devBoot() {
        var q = location.search;
        var now = Date.now() / 1000;
        var trail = []; for (var i = 0; i < 40; i++) trail.push({ x: -1200 + i * 38 + Math.sin(i / 3) * 60, y: -1000 + i * 22 + Math.cos(i / 4) * 40, t: now - (40 - i) * 20 });
        var snap = {
            ok: true, station: 1, units: 'kmh', voice: !/novoice/.test(q), follow: null, monitor: /monitor/.test(q) ? 3 : null, limits: { station: 3, tracker: 8, mic: 8, wire: 4, camera: 6, repeater: 6 },
            inventory: { station: 0, tracker: 2, mic: 1, wire: 1, camera: 1, repeater: 1, earpiece: 1, detector: 1, battery: 3 },
            net: { key: 'own:x', label: 'Private network', kind: /crew/.test(q) ? 'crew' : /job/.test(q) ? 'job' : 'own', leader: true, code: null, members: [{ license: 'abcdef1234567890', name: 'Dana Cole', online: true }, { license: '00ff00ff00ff00ff', name: null, online: false }] },
            coverage: [{ x: 215, y: -912, range: 700, kind: 'station' }, { x: -600, y: -1200, range: 600, kind: 'repeater' }, { x: 900, y: -1700, range: 600, kind: 'repeater' }],
            me: { name: 'Operator Vega', x: 210, y: -900 },
            devices: [
                { id: 1, type: 'station', label: 'STN-01', x: 215.4, y: -912.2, z: 30, heading: 90, battery: 100, mode: 'live', online: true, signal: true, ownerName: 'Operator Vega', createdAt: now - 4000 },
                { id: 2, type: 'tracker', label: 'TRK-01', x: trail[39].x, y: trail[39].y, z: 30, heading: 48, battery: 64, mode: 'live', online: true, signal: true, speed: 84, moving: true, plate: '46KLM829', model: 'SULTAN', trail: trail, perimeter: { x: -300, y: -200, r: 600 }, speedAlert: 120, lastMove: now - 5, ownerName: 'Dana Cole', createdAt: now - 7200, signalQ: 3 },
                { id: 3, type: 'mic', label: 'MIC-01', x: -46, y: -1100, z: 29, heading: 0, battery: 18, mode: 'stealth', online: true, signal: true, present: 2, listeners: /monitor/.test(q) ? 1 : 0, ownerName: 'Operator Vega', createdAt: now - 900, signalQ: 4 },
                { id: 4, type: 'wire', label: 'WIR-01', x: 400, y: -1700, z: 29, heading: 0, battery: 41, mode: 'eco', online: true, signal: true, present: 1, carrierName: 'Marcus Reed', ownerName: 'Operator Vega', createdAt: now - 300, signalQ: 2 },
                { id: 7, type: 'camera', label: 'CAM-01', x: 120, y: -1050, z: 30, heading: 210, battery: 77, mode: 'live', online: true, signal: true, present: 2, motion: true, viewers: 1, lastMotion: now - 40, yaw: 210, pitch: -12, fov: 48, ownerName: 'Operator Vega', createdAt: now - 1800, signalQ: 4 },
                { id: 8, type: 'camera', label: 'CAM-02', x: -820, y: -180, z: 37, heading: 15, battery: 12, mode: 'eco', online: true, signal: true, present: 0, motion: false, viewers: 0, yaw: 15, pitch: -8, fov: 55, ownerName: 'Dana Cole', createdAt: now - 9000, signalQ: 2 },
                { id: 9, type: 'repeater', label: 'RPT-01', x: -600, y: -1200, z: 30, heading: 0, battery: 88, mode: 'live', online: true, signal: true, range: 600, ownerName: 'Operator Vega', createdAt: now - 2400, signalQ: 4 },
                { id: 6, type: 'tracker', label: 'TRK-02', x: -1060, y: -2700, z: 13, heading: 200, battery: 92, mode: 'eco', online: true, signal: false, speed: 0, moving: false, plate: '88ABC123', model: 'BALLER', trail: [], ownerName: 'Dana Cole', createdAt: now - 60, signalQ: 2 },
            ],
        };
        snap.events = [
            { t: now - 200, kind: 'deploy', text: 'TRK-02 deployed by Dana Cole' }, { t: now - 150, kind: 'battery', text: 'MIC-01 battery at 20%' },
            { t: now - 90, kind: 'alert', text: 'TRK-01 LEFT its perimeter' }, { t: now - 30, kind: 'track', text: 'TRK-02: vehicle out of range, holding last position' },
            { t: now - 5, kind: 'audio', text: 'Operator Vega listening on MIC-01' },
        ];
        open({ snap: snap, locale: { code: 'en', dict: {}, list: ['en', 'pt'] }, theme: { brand: '#FFB020', bg: '#0B0E13' }, earpiece: true });
        $('#boot').classList.add('done');
        var view = (q.match(/view=(\w+)/) || [])[1];
        var sel = (q.match(/sel=(\d+)/) || [])[1];
        if (sel) select(Number(sel));
        if (view) switchView(view, true);
        S.alerts = 1;
        if (/monitor/.test(q)) { S.audioTargets = [{ sid: 4, who: 'Marcus Reed', dist: 2.4, vol: 0.9 }, { sid: 9, who: 'Voice B', dist: 6.8, vol: 0.5 }]; S.talking = { 4: true }; }
        if (/detector/.test(q)) { detector({ on: true, mode: /detall/.test(q) ? 'all' : 'foreign', key: 'H', hits: [{ id: 3, type: 'mic', dx: 4, dy: 6, dist: 7.2, mine: false, strength: 0.7 }, { id: 2, type: 'tracker', dx: -12, dy: -3, dist: 12.4, mine: true, strength: 0.48 }], heading: 30, range: 24, pull: /pull/.test(q) ? 3 : null }); }
        if (/place/.test(q)) placeHud({ on: true, ok: true, title: 'Place the listening post', keys: [{ k: 'MOUSE', l: 'aim' }, { k: 'SCROLL', l: 'turn' }, { k: 'ENTER', l: 'place' }, { k: 'BACKSPACE', l: 'cancel' }] });
        if (/fit=1/.test(q)) fitShow({ on: true, offset: { x: 0.085, y: 0.014, z: -0.047 }, rot: { x: 0, y: 0, z: 0 }, view: 'hand' });
        if (/cam=1/.test(q)) {
            camOpen({ id: 7, label: 'CAM-01', canNight: true, pan: 75, tilt: { min: -60, max: 20 }, fovRange: { min: 18, max: 70 } });
            camState({ yaw: 210, rel: 18, pan: 75, pitch: -12, fov: 48, night: /night/.test(q) });
        }
        renderAll();
        setTimeout(function () { map.fitAll(); }, 400);
    }

    document.addEventListener('DOMContentLoaded', init);
})();

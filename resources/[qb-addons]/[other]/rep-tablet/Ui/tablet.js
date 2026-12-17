(function () {
    'use strict';

    // ------------------------------------------------------------------ helpers
    var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'rep-tablet';
    function $(s, r) { return (r || document).querySelector(s); }
    function post(name, data) {
        return fetch('https://' + RES + '/' + name, {
            method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data || {}),
        }).then(function (r) { return r.text(); }).then(function (t) { try { return JSON.parse(t); } catch (e) { return t; } }).catch(function () { return null; });
    }
    // DOM builder. Everything from the game goes in through textContent, never innerHTML.
    function h(tag, props, kids) {
        var e = document.createElement(tag);
        if (props) {
            for (var k in props) {
                var v = props[k];
                if (v === null || v === undefined || v === false) continue;
                if (k === 'class') e.className = v;
                else if (k === 'text') e.textContent = v;
                else if (k === 'style') e.setAttribute('style', v);
                else if (k.slice(0, 2) === 'on') e.addEventListener(k.slice(2), v);
                else e.setAttribute(k, v);
            }
        }
        (kids || []).forEach(function (c) {
            if (c === null || c === undefined || c === false) return;
            e.appendChild(typeof c === 'string' || typeof c === 'number' ? document.createTextNode(String(c)) : c);
        });
        return e;
    }
    function ic(cls) { return h('i', { class: cls }); }
    function clear(node) { while (node.firstChild) node.removeChild(node.firstChild); return node; }
    function money(n) { return (n === null || n === undefined) ? '-' : '$' + Math.round(n).toLocaleString('en-US'); }
    function pad(n) { return n < 10 ? '0' + n : String(n); }
    function ago(ms) {
        var d = Math.floor((Date.now() - ms) / 1000);
        if (d < 60) return 'just now';
        if (d < 3600) return Math.floor(d / 60) + ' min ago';
        if (d < 86400) return Math.floor(d / 3600) + ' h ago';
        return Math.floor(d / 86400) + ' d ago';
    }

    // ------------------------------------------------------------------ state + settings
    var S = { me: null, time: null, weather: null, vpn: false, jobs: [], places: [], hasCrews: false, hasMdt: false, crew: { mode: 'none' }, app: null,
        profile: null, myjobs: null, jobFilter: 'all', jobQuery: '', placeFilter: 'all', feed: null };
    var WALLS = {
        aurora: 'linear-gradient(145deg,#0d1b3a 0%,#1c1f4f 45%,#3a1d5c 100%)',
        sunset: 'linear-gradient(145deg,#3a1c3d 0%,#a2436b 55%,#f08a5d 100%)',
        forest: 'linear-gradient(145deg,#0f2a1f 0%,#1f4d3a 55%,#3a7d5c 100%)',
        ocean: 'linear-gradient(145deg,#06283d 0%,#0b6e8a 60%,#38bdf8 100%)',
        graphite: 'linear-gradient(145deg,#10131a 0%,#232834 100%)',
        ember: 'linear-gradient(145deg,#2a0f12 0%,#7a1d2b 55%,#e8643a 100%)',
    };
    var ACCENTS = ['#3fa6ff', '#3ecf8e', '#ffb020', '#ff5d73', '#b48cff', '#f472b6'];
    var cfg = { wall: 'aurora', accent: '#3fa6ff', brightness: 100, sound: true, h24: false, scale: 100 };
    try { var raw = localStorage.getItem('vbrp-tablet'); if (raw) cfg = Object.assign(cfg, JSON.parse(raw)); } catch (e) { /* storage may be blocked */ }
    function saveCfg() { try { localStorage.setItem('vbrp-tablet', JSON.stringify(cfg)); } catch (e) { /* ignore */ } applyCfg(); }

    var stage = $('#stage'), tablet = $('#tablet'), screen = $('#screen'), viewport = $('#viewport');
    function fit() {
        var s = Math.min(window.innerWidth * 0.94 / 1180, window.innerHeight * 0.94 / 740) * (cfg.scale / 100);
        tablet.style.setProperty('--s', s);
        tablet.style.transform = 'scale(' + s + ')';
    }
    function applyCfg() {
        var root = document.documentElement.style;
        root.setProperty('--accent', cfg.accent);
        root.setProperty('--wall', WALLS[cfg.wall] || WALLS.aurora);
        screen.style.filter = 'brightness(' + (cfg.brightness / 100) + ')';
        fit();
    }
    window.addEventListener('resize', fit);
    applyCfg();

    var audio = null;
    function ping() { if (!cfg.sound) return; try { if (!audio) audio = new Audio('./sounds/notify.ogg'); audio.volume = 0.5; audio.currentTime = 0; audio.play(); } catch (e) { /* ignore */ } }

    // ------------------------------------------------------------------ status bar
    var DOW = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    var MON = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    function fmtTime(t) {
        if (!t) return '--:--';
        if (cfg.h24) return pad(t.h) + ':' + pad(t.m);
        var hh = t.h % 12 || 12;
        return hh + ':' + pad(t.m) + ' ' + (t.h >= 12 ? 'PM' : 'AM');
    }
    function renderStatus() {
        $('#sb-time').textContent = fmtTime(S.time);
        $('#sb-date').textContent = S.time && S.time.dow !== undefined ? DOW[S.time.dow % 7].slice(0, 3) + ' ' + S.time.d + ' ' + MON[(S.time.mo || 0) % 12].slice(0, 3) : '';
        var w = $('#sb-weather'); clear(w);
        if (S.weather) { w.appendChild(ic('fas ' + S.weather.icon)); w.appendChild(document.createTextNode(S.weather.label)); }
        var d = $('#sb-duty'), job = S.me && S.me.job;
        if (job && job.name && job.name !== 'unemployed') { d.textContent = (job.label || job.name) + (job.onduty ? ' - on duty' : ' - off duty'); d.className = 'sb-duty' + (job.onduty ? ' on' : ''); d.classList.remove('hidden'); }
        else d.classList.add('hidden');
    }

    // ------------------------------------------------------------------ sheets, toasts, requests
    function closeSheet() { var m = $('.modal', screen); if (m) m.parentNode.removeChild(m); }
    function sheet(content) {
        closeSheet();
        var m = h('div', { class: 'modal', onmousedown: function (e) { if (e.target === m) closeSheet(); } }, [h('div', { class: 'sheet' }, content)]);
        screen.appendChild(m);
        return m;
    }
    function toast(d) {
        var host = $('#toasts');
        var el = h('div', { class: 'toast', style: '--k:' + (d.color || '#3fa6ff') }, [
            h('div', { class: 'ti' }, [ic(d.icon || 'fas fa-bell')]),
            h('div', null, [h('div', { class: 'tt', text: d.title || 'Tablet' }), h('div', { class: 'tx', text: d.text || '' })]),
        ]);
        host.appendChild(el); ping();
        setTimeout(function () { if (el.parentNode) el.parentNode.removeChild(el); }, d.timeout || 4500);
    }
    var reqTimer = null;
    function hideRequest() { clearTimeout(reqTimer); var r = $('#request'); r.classList.add('hidden'); clear(r); }
    function request(d) {
        var r = $('#request'); clear(r);
        r.appendChild(h('div', { class: 'rt', text: d.title || 'Tablet' }));
        r.appendChild(h('div', { class: 'rx', text: d.text || '' }));
        r.appendChild(h('div', { class: 'ra' }, [
            h('button', { class: 'btn', text: 'Decline', onclick: function () { hideRequest(); post('DenyNotification'); } }),
            h('button', { class: 'btn primary', text: 'Accept', onclick: function () { hideRequest(); post('AcceptNotification'); } }),
        ]));
        r.classList.remove('hidden'); ping();
        clearTimeout(reqTimer);
        if (typeof d.timeout === 'number') reqTimer = setTimeout(function () { hideRequest(); post('DenyNotification'); }, d.timeout);
    }

    // ------------------------------------------------------------------ app shell
    var APPS = [
        { id: 'jobs', label: 'Job Center', icon: 'fas fa-briefcase', c: ['#3fa6ff', '#2563eb'], sub: 'Find work around the city', render: viewJobs },
        { id: 'myjobs', label: 'My Jobs', icon: 'fas fa-id-badge', c: ['#ffb020', '#f97316'], sub: 'Your saved jobs and duty', render: viewMyJobs },
        { id: 'career', label: 'Career', icon: 'fas fa-chart-line', c: ['#3ecf8e', '#059669'], sub: 'Levels, reputation and coins', render: viewCareer },
        { id: 'crews', label: 'Crews', icon: 'fas fa-people-group', c: ['#b48cff', '#7c3aed'], sub: 'Work together', render: viewCrews, when: function () { return S.hasCrews; } },
        { id: 'places', label: 'Places', icon: 'fas fa-location-dot', c: ['#ff5d73', '#e11d48'], sub: 'GPS shortcuts', render: viewPlaces },
        { id: 'pulse', label: 'Pulse', icon: 'fas fa-bolt', c: ['#f472b6', '#db2777'], sub: 'What the city is saying', render: viewPulse },
        { id: 'mdt', label: 'Civil Portal', icon: 'fas fa-scale-balanced', c: ['#94a3b8', '#475569'], action: function () { post('openMDT'); }, when: function () { return S.hasMdt; } },
        { id: 'settings', label: 'Settings', icon: 'fas fa-gear', c: ['#64748b', '#334155'], sub: 'Make it yours', render: viewSettings },
    ];
    function visibleApps() { return APPS.filter(function (a) { return !a.when || a.when(); }); }

    function goHome() { S.app = null; closeSheet(); renderHome(); }
    function openApp(id) {
        var app = APPS.filter(function (a) { return a.id === id; })[0];
        if (!app) return;
        if (app.action) return app.action();
        S.app = id; closeSheet();
        var body = h('div', { class: 'appbody' });
        var right = h('div', { class: 'row' });
        clear(viewport).appendChild(h('div', { class: 'page' }, [
            h('div', { class: 'apphead' }, [
                h('button', { class: 'back', onclick: goHome, 'aria-label': 'Back' }, [ic('fas fa-chevron-left')]),
                h('div', { class: 'grow' }, [h('div', { class: 'apptitle', text: app.label }), h('div', { class: 'appsub', text: app.sub || '' })]),
                right,
            ]),
            body,
        ]));
        app.render(body, right);
    }
    function emptyState(icon, text) { return h('div', { class: 'empty' }, [ic(icon), h('div', { text: text })]); }

    // ------------------------------------------------------------------ home
    function greeting() {
        var hr = S.time ? S.time.h : 12;
        return hr < 5 ? 'Good night' : hr < 12 ? 'Good morning' : hr < 18 ? 'Good afternoon' : 'Good evening';
    }
    function renderHome() {
        S.app = null;
        var me = S.me || { job: {} }, job = me.job || {};
        var hasJob = job.name && job.name !== 'unemployed';
        var widgets = h('div', { class: 'widgets' }, [
            h('div', { class: 'hello' }, [
                h('div', { class: 'big', text: fmtTime(S.time) }),
                h('div', { class: 'date', text: S.time && S.time.dow !== undefined ? DOW[S.time.dow % 7] + ', ' + S.time.d + ' ' + MON[(S.time.mo || 0) % 12] + ' ' + (S.time.y || '') : '' }),
                h('div', { class: 'greet', text: greeting() + ', ' + (me.name || '').split(' ')[0] }),
            ]),
            h('div', { class: 'card' }, [
                h('h4', { text: 'Current job' }),
                h('div', { class: 'job-now' }, [
                    h('div', { class: 'ico' }, [ic(hasJob ? 'fas fa-briefcase' : 'fas fa-user')]),
                    h('div', { class: 'grow' }, [h('div', { class: 't', text: hasJob ? (job.label || job.name) : 'Unemployed' }), h('div', { class: 's', text: hasJob ? (job.grade || '') + (job.onduty ? ' - on duty' : ' - off duty') : 'Open the Job Center to find work' })]),
                    hasJob ? h('button', { class: 'btn sm' + (job.onduty ? '' : ' primary'), text: job.onduty ? 'Clock out' : 'Clock in', onclick: function () { post('jobs.duty'); } }) : null,
                ]),
            ]),
            h('div', { class: 'card wallet' }, [
                h('div', null, [h('div', { class: 'l', text: 'Bank' }), h('div', { class: 'v', text: money(me.bank) })]),
                h('div', null, [h('div', { class: 'l', text: 'Cash' }), h('div', { class: 'v', text: money(me.cash) })]),
            ]),
        ]);
        var grid = h('div', { class: 'apps' }, visibleApps().map(function (a) {
            return h('button', { class: 'app', onclick: function () { openApp(a.id); }, style: '--c1:' + a.c[0] + ';--c2:' + a.c[1] }, [
                h('div', { class: 'tile' }, [ic(a.icon)]), h('div', { class: 'name', text: a.label }),
            ]);
        }));
        clear(viewport).appendChild(h('div', { class: 'page' }, [h('div', { class: 'home' }, [widgets, grid])]));
        renderStatus();
    }

    // ------------------------------------------------------------------ job center
    var CATS = { all: 'All', service: 'Public service', trade: 'Trades', logistics: 'Logistics', illegal: 'Hidden' };
    var CAT_COLOR = { service: '#3fa6ff', trade: '#ffb020', logistics: '#3ecf8e', illegal: '#ff5d73' };
    function trackLevel(track) {
        if (!S.profile || !S.profile.ok || !track) return null;
        var t = S.profile.tracks.filter(function (x) { return x.key === track; })[0];
        return t ? t.level : null;
    }
    function requirementBadges(j) {
        var out = [];
        var lvl = trackLevel(j.track);
        if (j.track && lvl !== null) {
            var need = j.minLevel || 0;
            out.push(h('span', { class: 'badge ' + (lvl >= need ? 'good' : 'bad'), text: need ? (lvl >= need ? 'Level ' + lvl : 'Needs level ' + need + ' (you: ' + lvl + ')') : 'Your level: ' + lvl }));
        }
        if (j.jobReq) {
            var has = S.me && S.me.job && S.me.job.name === j.jobReq;
            out.push(h('span', { class: 'badge ' + (has ? 'good' : 'warn'), text: has ? 'Job: ' + j.jobReq : 'Needs the ' + j.jobReq + ' job' }));
        }
        if (j.itemReq) out.push(h('span', { class: 'badge warn', text: 'Needs ' + (j.itemLabel || j.itemReq) }));
        return out;
    }
    function jobDetails(j) {
        var k = CAT_COLOR[j.category] || '#3fa6ff';
        sheet([
            h('div', { class: 'jcard', style: '--k:' + k }, [
                h('div', { class: 'ico' }, [ic(j.icon)]),
                h('div', { class: 'grow' }, [h('h3', { text: j.label }), h('div', { class: 'appsub', text: j.blurb })]),
            ]),
            h('div', { class: 'meta', style: 'display:flex;gap:6px;flex-wrap:wrap;margin:12px 0' }, [
                h('span', { class: 'badge pay-' + j.pay, text: 'Pay: ' + j.pay }),
                j.payText ? h('span', { class: 'badge', text: j.payText }) : null,
                j.crew ? h('span', { class: 'badge', text: 'Crew of up to ' + j.mem }) : h('span', { class: 'badge', text: 'Solo' }),
            ].concat(requirementBadges(j))),
            j.steps && j.steps.length ? h('div', null, [h('h4', { class: 'appsub', text: 'HOW IT WORKS' }), h('ol', null, j.steps.map(function (s) { return h('li', { text: s }); }))]) : null,
            h('div', { class: 'acts' }, [
                h('button', { class: 'btn', text: 'Close', onclick: closeSheet }),
                j.crew ? h('button', { class: 'btn', text: 'Open crew lobby', onclick: function () { post('crew.signin', { key: j.key }).then(function () { openApp('crews'); }); } }) : null,
                j.hasGps ? h('button', { class: 'btn primary', text: 'Set GPS', onclick: function () { post('gps', { x: j.x, y: j.y }); closeSheet(); } }) : null,
            ]),
        ]);
    }
    function viewJobs(body, right) {
        var search = h('input', { placeholder: 'Search jobs', value: S.jobQuery, oninput: function () { S.jobQuery = this.value.toLowerCase(); paint(); } });
        right.appendChild(h('div', { class: 'search' }, [ic('fas fa-magnifying-glass'), search]));
        var chipBox = h('div', { class: 'chips' }), list = h('div', { class: 'grid2' });
        body.appendChild(chipBox); body.appendChild(list);
        if (!S.profile) post('profile.get').then(function (p) { S.profile = p && p.ok ? p : { ok: false }; if (S.app === 'jobs') paint(); });
        function paint() {
            clear(chipBox);
            var cats = ['all'];
            S.jobs.forEach(function (j) { if (cats.indexOf(j.category) < 0) cats.push(j.category); });
            cats.forEach(function (c) { chipBox.appendChild(h('button', { class: 'chip' + (S.jobFilter === c ? ' on' : ''), text: CATS[c] || c, onclick: function () { S.jobFilter = c; paint(); } })); });
            clear(list);
            var shown = S.jobs.filter(function (j) {
                return (S.jobFilter === 'all' || j.category === S.jobFilter) && (!S.jobQuery || (j.label + ' ' + j.blurb).toLowerCase().indexOf(S.jobQuery) >= 0);
            });
            if (!shown.length) { list.className = ''; list.appendChild(emptyState('fas fa-briefcase', 'No jobs match.')); return; }
            list.className = 'grid2';
            shown.forEach(function (j) {
                var k = CAT_COLOR[j.category] || '#3fa6ff';
                list.appendChild(h('div', { class: 'card jcard', style: '--k:' + k }, [
                    h('div', { class: 'ico' }, [ic(j.icon)]),
                    h('div', { class: 'grow' }, [
                        h('div', { class: 't', text: j.label }), h('div', { class: 'b', text: j.blurb }),
                        h('div', { class: 'meta' }, [h('span', { class: 'badge pay-' + j.pay, text: 'Pay: ' + j.pay }), j.crew ? h('span', { class: 'badge', text: 'Crew' }) : null].concat(requirementBadges(j))),
                        h('div', { class: 'acts' }, [
                            h('button', { class: 'btn sm', text: 'Details', onclick: function () { jobDetails(j); } }),
                            j.hasGps ? h('button', { class: 'btn sm primary', text: 'Set GPS', onclick: function () { post('gps', { x: j.x, y: j.y }); } }) : null,
                        ]),
                    ]),
                ]));
            });
        }
        paint();
    }

    // ------------------------------------------------------------------ my jobs
    function viewMyJobs(body) {
        body.appendChild(h('div', { class: 'skeleton empty', text: 'Loading...' }));
        post('jobs.get').then(function (d) { S.myjobs = d; if (S.app === 'myjobs') paintMyJobs(body); });
    }
    function paintMyJobs(body) {
        clear(body);
        var d = S.myjobs;
        if (!d || !d.ok) { body.appendChild(emptyState('fas fa-id-badge', 'The job list is not available.')); return; }
        var cur = d.current || {};
        var has = cur.name && !cur.isDefault;
        body.appendChild(h('div', { class: 'card mjob', style: '--k:' + (cur.color || '#3fa6ff'), 'data-cur': '1' }, [
            h('div', { class: 'ring', style: '--p:' + (cur.onduty ? 100 : 0) + ';--k:' + (cur.onduty ? '#3ecf8e' : '#3fa6ff') }, [h('span', null, [ic(cur.onduty ? 'fas fa-check' : 'fas fa-power-off')])]),
            h('div', { class: 'grow' }, [
                h('div', { class: 'appsub', text: 'WORKING AS' }),
                h('div', { class: 'apptitle', text: has ? cur.label : (cur.label || 'Unemployed') }),
                h('div', { class: 'appsub', text: has ? cur.gradeName + ' - ' + money(cur.payment) + ' per paycheck' + (cur.onduty ? ' - on duty' : ' - off duty') : 'No active job' }),
            ]),
            has && !d.dutyDisabled ? h('button', { class: 'btn' + (cur.onduty ? '' : ' primary'), text: cur.onduty ? 'Clock out' : 'Clock in', onclick: function () { post('jobs.duty'); } }) : null,
        ]));
        body.appendChild(h('div', { class: 'appsub', style: 'margin:16px 0 8px', text: 'SAVED JOBS - ' + d.jobs.length + ' OF ' + d.max + ' SLOTS' }));
        var list = h('div', { class: 'grid2' });
        d.jobs.forEach(function (j) {
            list.appendChild(h('div', { class: 'card mjob' + (j.current ? ' cur' : ''), style: '--k:' + (j.color || '#3fa6ff') }, [
                h('div', { class: 'ico jcard', style: '--k:' + (j.color || '#3fa6ff') }, []),
                h('div', { class: 'grow' }, [
                    h('div', { class: 't', style: 'font-weight:700', text: j.label + (j.pinned ? ' *' : '') }),
                    h('div', { class: 'appsub', text: j.gradeName + ' - ' + money(j.payment) }),
                    j.blocked ? h('div', { class: 'appsub', style: 'color:var(--warn)', text: j.blocked }) : null,
                ]),
                j.current ? h('span', { class: 'badge good', text: 'Current' }) : h('button', { class: 'btn sm primary', text: 'Switch', disabled: j.blocked ? 'disabled' : null, onclick: function () { post('jobs.switch', { job: j.name, duty: !d.dutyDisabled }); } }),
            ]));
        });
        for (var i = d.jobs.length; i < d.max; i++) list.appendChild(h('div', { class: 'card', style: 'border-style:dashed;color:var(--muted)', text: 'Free slot. Get hired and the job saves here by itself.' }));
        body.appendChild(list);
    }

    // ------------------------------------------------------------------ career
    function viewCareer(body) {
        body.appendChild(h('div', { class: 'empty', text: 'Loading...' }));
        post('profile.get').then(function (p) {
            S.profile = p && p.ok ? p : { ok: false };
            if (S.app !== 'career') return;
            clear(body);
            if (!S.profile.ok) { body.appendChild(emptyState('fas fa-chart-line', 'Career data is not available right now.')); return; }
            var gen = S.profile.tracks.filter(function (t) { return t.key === 'general'; })[0];
            var pct = function (t) { return t.maxed || !t.nextLevelXp ? 100 : Math.max(0, Math.min(100, ((t.xp - t.levelXp) / Math.max(1, t.nextLevelXp - t.levelXp)) * 100)); };
            if (gen) body.appendChild(h('div', { class: 'card track', style: 'margin-bottom:14px' }, [
                h('div', { class: 'ring', style: '--p:' + pct(gen) }, [h('span', { text: String(gen.level) })]),
                h('div', { class: 'grow' }, [h('div', { class: 'appsub', text: 'OVERALL LEVEL' }), h('div', { class: 'apptitle', text: 'Level ' + gen.level }),
                    h('div', { class: 'appsub', text: gen.maxed ? 'Max level' : (gen.xp.toLocaleString('en-US') + ' / ' + gen.nextLevelXp.toLocaleString('en-US') + ' XP') + ' - reputation: ' + gen.repTier })]),
                h('div', { style: 'text-align:right' }, [h('div', { class: 'appsub', text: 'BEACH COINS' }), h('div', { class: 'apptitle', text: (S.profile.coins || 0).toLocaleString('en-US') })]),
            ]));
            var grid = h('div', { class: 'grid3' });
            S.profile.tracks.filter(function (t) { return t.key !== 'general'; }).forEach(function (t) {
                grid.appendChild(h('div', { class: 'card' }, [
                    h('div', { class: 'row' }, [h('div', { class: 'grow n', style: 'font-weight:700;text-transform:capitalize', text: t.key }), h('span', { class: 'badge', text: 'Lv ' + t.level })]),
                    h('div', { class: 'bar', style: 'margin:10px 0 6px' }, [h('i', { style: 'width:' + pct(t) + '%' })]),
                    h('div', { class: 'appsub', text: (t.maxed ? 'Max level' : t.xp.toLocaleString('en-US') + ' XP') + ' - ' + t.repTier }),
                ]));
            });
            body.appendChild(grid);
        });
    }

    // ------------------------------------------------------------------ crews
    function viewCrews(body) {
        var c = S.crew || { mode: 'none' };
        clear(body);
        if (c.mode === 'none') {
            var crewJobs = S.jobs.filter(function (j) { return j.crew; });
            body.appendChild(h('div', { class: 'appsub', style: 'margin-bottom:10px', text: 'Pick a crew job to open its lobby.' }));
            var g = h('div', { class: 'grid2' });
            crewJobs.forEach(function (j) {
                g.appendChild(h('div', { class: 'card row' }, [h('div', { class: 'grow', style: 'font-weight:700', text: j.label + ' (up to ' + j.mem + ')' }),
                    h('button', { class: 'btn sm primary', text: 'Open lobby', onclick: function () { post('crew.signin', { key: j.key }); } })]));
            });
            body.appendChild(g);
        } else if (c.mode === 'lobby') {
            var def = S.jobs.filter(function (j) { return j.key === c.job; })[0];
            body.appendChild(h('div', { class: 'row', style: 'margin-bottom:14px;gap:8px' }, [
                h('div', { class: 'grow', style: 'font-weight:700;font-size:18px', text: def ? def.label : c.job }),
                h('button', { class: 'btn primary', text: 'Create a crew', onclick: function () { post('crew.create'); } }),
                h('button', { class: 'btn', text: 'Check out', onclick: function () { post('crew.checkout'); } }),
            ]));
            var idle = (c.groups || []).filter(function (x) { return !x.busy; }), busy = (c.groups || []).filter(function (x) { return x.busy; });
            body.appendChild(h('div', { class: 'appsub', style: 'margin-bottom:8px', text: 'OPEN CREWS' }));
            var gi = h('div', { class: 'grid3' });
            idle.forEach(function (x) { gi.appendChild(h('div', { class: 'card' }, [h('div', { style: 'font-weight:700', text: x.name }), h('div', { class: 'appsub', text: x.users + ' of ' + c.max + ' members' }), h('button', { class: 'btn sm primary', style: 'margin-top:10px', text: 'Ask to join', onclick: function () { post('crew.join', { id: x.id }); } })])); });
            if (!idle.length) gi.appendChild(h('div', { class: 'appsub', text: 'No open crews. Create one.' }));
            body.appendChild(gi);
            if (busy.length) {
                body.appendChild(h('div', { class: 'appsub', style: 'margin:16px 0 8px', text: 'WORKING NOW' }));
                var gb = h('div', { class: 'grid3' });
                busy.forEach(function (x) { gb.appendChild(h('div', { class: 'card', style: 'opacity:.7' }, [h('div', { style: 'font-weight:700', text: x.name }), h('div', { class: 'appsub', text: x.users + ' members' })])); });
                body.appendChild(gb);
            }
        } else {
            var isRoom = c.mode === 'room';
            body.appendChild(h('div', { class: 'row', style: 'margin-bottom:14px;gap:8px' }, [
                h('div', { class: 'grow' }, [h('div', { style: 'font-weight:700;font-size:18px', text: c.name || 'Your crew' }), h('div', { class: 'appsub', text: (c.members || []).length + ' of ' + c.max + ' members' })]),
                isRoom && c.leader ? h('button', { class: 'btn primary', text: 'Start the job', onclick: function () { post('crew.ready'); } }) : null,
                isRoom && c.leader ? h('button', { class: 'btn danger', text: 'Disband', onclick: function () { post('crew.disband'); } }) : null,
                isRoom && !c.leader ? h('button', { class: 'btn', text: 'Leave', onclick: function () { post('crew.leave'); } }) : null,
            ]));
            var mem = h('div', { class: 'grid2' });
            (c.members || []).forEach(function (m) { mem.appendChild(h('div', { class: 'member' }, [ic(m.leader ? 'fas fa-crown' : 'fas fa-user'), h('div', { class: 'grow', text: m.name + (m.you ? ' (you)' : '') }), h('span', { class: 'badge', text: m.leader ? 'Leader' : 'Member' })])); });
            body.appendChild(mem);
            if (c.mode === 'working') {
                body.appendChild(h('div', { class: 'appsub', style: 'margin:16px 0 8px', text: 'TASKS' }));
                var tasks = h('div', { class: 'grid2' });
                (c.stage || []).forEach(function (t) {
                    tasks.appendChild(h('div', { class: 'card task' + (t.isDone ? ' done' : '') }, [ic(t.isDone ? 'fas fa-circle-check' : 'fas fa-circle-dot'), h('div', { class: 'grow n', text: t.name }), h('span', { class: 'badge ' + (t.isDone ? 'good' : ''), text: (t.isDone ? t.max : t.count) + ' / ' + t.max })]));
                });
                body.appendChild(tasks);
            }
        }
    }

    // ------------------------------------------------------------------ places
    function viewPlaces(body, right) {
        right.appendChild(h('button', { class: 'btn sm', text: 'Clear GPS', onclick: function () { post('gps.clear'); } }));
        var cats = ['all'];
        S.places.forEach(function (p) { if (cats.indexOf(p.cat) < 0) cats.push(p.cat); });
        var chipBox = h('div', { class: 'chips' }), list = h('div', { class: 'grid2' });
        body.appendChild(chipBox); body.appendChild(list);
        function paint() {
            clear(chipBox);
            cats.forEach(function (c) { chipBox.appendChild(h('button', { class: 'chip' + (S.placeFilter === c ? ' on' : ''), text: c === 'all' ? 'All' : c, onclick: function () { S.placeFilter = c; paint(); } })); });
            clear(list);
            S.places.filter(function (p) { return S.placeFilter === 'all' || p.cat === S.placeFilter; }).forEach(function (p) {
                list.appendChild(h('div', { class: 'card row' }, [
                    h('div', { class: 'ico jcard', style: 'width:44px;height:44px;border-radius:14px;display:grid;place-items:center;background:var(--card-hi)' }, [ic(p.icon)]),
                    h('div', { class: 'grow' }, [h('div', { style: 'font-weight:700', text: p.label }), h('div', { class: 'appsub', text: p.cat })]),
                    h('button', { class: 'btn sm primary', text: 'Set GPS', onclick: function () { post('gps', { x: p.x, y: p.y }); } }),
                ]));
            });
        }
        paint();
    }

    // ------------------------------------------------------------------ pulse
    function viewPulse(body) {
        var cap = h('textarea', { placeholder: 'What is happening?', maxlength: '280' });
        var img = h('input', { placeholder: 'Image link (optional, https)' });
        var feed = h('div');
        body.appendChild(h('div', { class: 'card composer', style: 'margin-bottom:14px' }, [
            cap, img,
            h('div', { class: 'row', style: 'margin-top:10px;justify-content:flex-end' }, [h('button', { class: 'btn primary sm', text: 'Post', onclick: function () {
                var c = cap.value.trim(), i = img.value.trim();
                if (!c && !i) return;
                post('feed.post', { caption: c, image: i }).then(function (p) { cap.value = ''; img.value = ''; paint(p); });
            } })]),
        ]));
        body.appendChild(feed);
        function paint(posts) {
            S.feed = posts || [];
            clear(feed);
            if (!S.feed.length) { feed.appendChild(emptyState('fas fa-bolt', 'Nothing here yet. Be the first to post.')); return; }
            S.feed.forEach(function (p) {
                feed.appendChild(h('div', { class: 'card post' }, [
                    h('div', { class: 'row' }, [h('div', { class: 'grow' }, [h('div', { class: 'who', text: p.author }), h('div', { class: 'when', text: ago(p.createdAt) })]),
                        p.mine ? h('button', { class: 'btn sm', text: 'Delete', onclick: function () { post('feed.delete', { id: p.id }).then(paint); } }) : null]),
                    p.image ? h('img', { src: p.image, referrerpolicy: 'no-referrer', loading: 'lazy', onerror: function () { this.style.display = 'none'; } }) : null,
                    p.caption ? h('div', { class: 'cap', text: p.caption }) : null,
                    h('div', { class: 'row', style: 'margin-top:8px' }, [h('button', { class: 'btn sm like' + (p.likedByMe ? ' on' : ''), onclick: function () { post('feed.like', { id: p.id }).then(paint); } }, [ic(p.likedByMe ? 'fas fa-heart' : 'far fa-heart'), ' ' + p.likes])]),
                ]));
            });
        }
        post('feed.get').then(paint);
    }

    // ------------------------------------------------------------------ settings
    function viewSettings(body) {
        function toggle(key) { var s = h('button', { class: 'switch' + (cfg[key] ? ' on' : ''), onclick: function () { cfg[key] = !cfg[key]; saveCfg(); this.classList.toggle('on', cfg[key]); if (S.app === null) renderHome(); } }); return s; }
        var walls = h('div', { class: 'swatches' }, Object.keys(WALLS).map(function (k) {
            return h('button', { class: 'sw' + (cfg.wall === k ? ' on' : ''), style: 'background:' + WALLS[k], 'aria-label': k, onclick: function () { cfg.wall = k; saveCfg(); viewSettingsRefresh(); } });
        }));
        var accents = h('div', { class: 'swatches' }, ACCENTS.map(function (c) {
            return h('button', { class: 'dot' + (cfg.accent === c ? ' on' : ''), style: 'background:' + c, 'aria-label': c, onclick: function () { cfg.accent = c; saveCfg(); viewSettingsRefresh(); } });
        }));
        function slider(key, min, max) { return h('input', { type: 'range', min: String(min), max: String(max), value: String(cfg[key]), oninput: function () { cfg[key] = Number(this.value); saveCfg(); } }); }
        function viewSettingsRefresh() { openApp('settings'); }
        body.appendChild(h('div', { class: 'card' }, [
            h('div', { class: 'set-row' }, [h('div', null, [h('div', { style: 'font-weight:600', text: 'Wallpaper' })]), walls]),
            h('div', { class: 'set-row' }, [h('div', { style: 'font-weight:600', text: 'Accent colour' }), accents]),
            h('div', { class: 'set-row' }, [h('div', { style: 'font-weight:600', text: 'Brightness' }), slider('brightness', 50, 110)]),
            h('div', { class: 'set-row' }, [h('div', { style: 'font-weight:600', text: 'Tablet size' }), slider('scale', 70, 110)]),
            h('div', { class: 'set-row' }, [h('div', { style: 'font-weight:600', text: '24-hour clock' }), toggle('h24')]),
            h('div', { class: 'set-row' }, [h('div', { style: 'font-weight:600', text: 'Notification sound' }), toggle('sound')]),
        ]));
        body.appendChild(h('div', { class: 'appsub', style: 'margin-top:12px', text: 'Owner: ' + (S.me ? S.me.name : '-') + ' - settings are saved on this computer.' }));
    }

    // ------------------------------------------------------------------ game messages
    window.addEventListener('message', function (ev) {
        var m = ev.data || {}, d = m.data;
        if (m.type === 'open') {
            S.me = d.me; S.time = d.time; S.weather = d.weather; S.vpn = d.vpn; S.jobs = d.jobs || []; S.places = d.places || [];
            S.hasCrews = !!d.hasCrews; S.hasMdt = !!d.hasMdt; S.profile = null; S.myjobs = null; S.crew = { mode: 'none' };
            stage.classList.remove('hidden'); fit(); renderStatus(); renderHome();
        } else if (m.type === 'close') {
            stage.classList.add('hidden'); closeSheet(); hideRequest(); clear($('#toasts'));
        } else if (m.type === 'tick') {
            S.time = d.time; S.weather = d.weather; renderStatus();
            if (S.app === null) { var big = $('.hello .big'); if (big) big.textContent = fmtTime(S.time); }
        } else if (m.type === 'toast') { toast(d); }
        else if (m.type === 'request') { request(d); }
        else if (m.type === 'closeRequest') { hideRequest(); }
        else if (m.type === 'crew') { S.crew = d; if (S.app === 'crews') viewCrews($('.appbody')); }
        else if (m.type === 'jobs') { S.jobs = d || []; if (S.app === 'jobs') openApp('jobs'); }
        else if (m.type === 'myjobs') {
            S.myjobs = d;
            if (d && d.current && S.me) { S.me.job = { name: d.current.name, label: d.current.label, grade: d.current.gradeName, onduty: d.current.onduty, type: d.current.type }; renderStatus(); }
            if (S.app === 'myjobs') paintMyJobs($('.appbody')); else if (S.app === null) renderHome();
        }
        else if (m.type === 'cancelReady') { /* the crew view repaints from its own state */ }
    });

    // ------------------------------------------------------------------ keys + home bar
    $('#homebar').addEventListener('click', goHome);
    window.addEventListener('keydown', function (e) {
        if (stage.classList.contains('hidden')) return;
        if (e.key === 'Escape') {
            if ($('.modal', screen)) return closeSheet();
            if (!$('#request').classList.contains('hidden')) { hideRequest(); post('DenyNotification'); return; }
            post('close');
        }
    });
})();

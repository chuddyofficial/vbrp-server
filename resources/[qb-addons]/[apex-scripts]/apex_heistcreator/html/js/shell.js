/* ============================================================
   APEX HEIST CREATOR v1, shell.js
   Global `A.Shell`: the workstation chrome.
     #topbar   wordmark, heist chip, step strip, LIVE / TEST / SAVE / X
     #rail     section tiles + foot (freecam, go to start, drawers, settings)
     #status   cursor readout, the teaching line, counters
     #palette  command palette
     popovers  (.pop) next to rail buttons
   Owns the section switching layer and the chrome's shortcuts.
   Builds on core.js (`A`) and reaches sibling modules only through
   the command registry or their public objects when present.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var Shell = {};
    A.Shell = Shell;

    /* ==========================================================
       1. STATIC TABLES
       ========================================================== */

    var SECTIONS = [
        { id: 'overview', label: 'Overview', rail: 'OVERVIEW', icon: 'flag', key: '1', hint: 'Name the heist, pick a category and place the start point.' },
        { id: 'stages', label: 'Stages', rail: 'STAGES', icon: 'layers', key: '2', hint: 'Select a stage or add one. Click in the world to place its point.' },
        { id: 'security', label: 'Security', rail: 'SECURITY', icon: 'shield', key: '3', hint: 'Decide how the police, the alarm and the escape behave.' },
        { id: 'rewards', label: 'Rewards', rail: 'REWARDS', icon: 'cash', key: '4', hint: 'Set the cash, the items and how the crew splits them.' },
        { id: 'access', label: 'Access', rail: 'ACCESS', icon: 'lock', key: '5', hint: 'Decide who can start this heist, when, and how often.' },
        { id: 'ai', label: 'AI designer', rail: 'AI', icon: 'robot', key: '6', hint: 'Let the AI design a heist around you, or balance the draft.' },
        { id: 'test', label: 'Test and admin', rail: 'TEST', icon: 'play', key: '7', hint: 'Run a solo dry run of the draft, or manage the live heists.' }
    ];

    var STEPS = [
        { id: 'overview', label: 'Overview' },
        { id: 'stages', label: 'Stages' },
        { id: 'security', label: 'Security' },
        { id: 'rewards', label: 'Rewards' },
        { id: 'access', label: 'Access' }
    ];

    var SECTION_BY_ID = {};
    SECTIONS.forEach(function (s) { SECTION_BY_ID[s.id] = s; });

    /* ==========================================================
       2. SMALL SHARED HELPERS
       ========================================================== */

    function draft() { return A.state.draft || null; }
    function config() { return A.state.config || {}; }
    function section() { return A.state.section || 'overview'; }
    function placing() { return A.state.placing || { active: false }; }
    function freecam() { return !!(A.state.camera && A.state.camera.free); }

    function isTyping(t) { return A.isTyping(t); }

    function runCmd(ids, fallback) {
        for (var i = 0; i < ids.length; i++) {
            if (A.commands.get(ids[i]) && A.commands.run(ids[i])) { return true; }
        }
        if (fallback) { fallback(); }
        return false;
    }

    function keyOf(cmdId) { return A.commands.keyOf(cmdId) || ''; }

    function withKey(title, id) {
        var k = keyOf(id);
        var t = A.t(title);
        return k ? t + '  ' + k : t;
    }

    function sep() { return A.el('span', { cls: 'tb-sep' }); }

    function openDialog(name, data) {
        if (A.Dialogs && typeof A.Dialogs.open === 'function') {
            try { A.Dialogs.open(name, data); return true; } catch (e) { console.error(A.tag + ' dialog "' + name + '"', e); }
        }
        return false;
    }

    /* ==========================================================
       3. POPOVERS (rail foot)
       ========================================================== */

    var pop = null;

    function closePop() {
        if (!pop) { return; }
        if (pop.node.parentNode) { pop.node.parentNode.removeChild(pop.node); }
        if (pop.anchor) { pop.anchor.classList.remove('open'); }
        pop = null;
        document.body.classList.remove('pop-open');
    }

    function openPop(id, anchor, cls, title, build, align) {
        var reopen = pop && pop.id === id;
        closePop();
        if (reopen) { return null; }
        var host = A.$('#overlays');
        if (!host || !anchor) { return null; }
        var body = A.el('div', { cls: 'pop-body' });
        var node = A.el('div', { cls: 'pop ' + (cls || ''), attrs: { role: 'dialog' } }, [
            title ? A.el('div', { cls: 'pop-head u-mono', text: title }) : null,
            body
        ]);
        host.appendChild(node);
        pop = { id: id, node: node, body: body, anchor: anchor, build: build, align: align || 'side' };
        anchor.classList.add('open');
        document.body.classList.add('pop-open');
        build(body, closePop);
        placePop(pop);
        return pop;
    }

    function placePop(p) {
        var node = p.node;
        var r = p.anchor.getBoundingClientRect();
        var vw = window.innerWidth, vh = window.innerHeight;
        node.style.position = 'fixed';
        node.style.visibility = 'hidden';
        node.style.left = '0px';
        node.style.top = '0px';
        var w = node.offsetWidth, h = node.offsetHeight;
        var left, top;
        if (p.align === 'below') {
            left = r.right - w;
            top = r.bottom + 6;
        } else {
            left = r.left < vw * 0.5 ? r.right + 8 : r.left - w - 8;
            top = r.top + r.height * 0.5 - h * 0.5;
        }
        node.style.left = Math.round(A.clamp(left, 8, Math.max(8, vw - w - 8))) + 'px';
        node.style.top = Math.round(A.clamp(top, 8, Math.max(8, vh - h - 8))) + 'px';
        node.style.visibility = '';
    }

    function popItem(o) {
        var kids = [
            A.el('span', { cls: 'pop-i', html: A.icon(o.icon || 'chevron-right', 13) }),
            A.el('span', { cls: 'pop-l', text: o.label, raw: !!o.raw })
        ];
        if (o.value) { kids.push(A.el('span', { cls: 'pop-v u-mono', text: o.value, raw: true })); }
        if (o.key) { kids.push(A.kbd(o.key)); }
        var node = A.el('button', {
            cls: 'pop-item' + (o.active ? ' active' : '') + (o.kind ? ' ' + o.kind : ''),
            attrs: { type: 'button' },
            title: o.title || ''
        }, kids);
        node.addEventListener('click', function () { if (o.run) { o.run(); } });
        return node;
    }

    Shell.openPop = openPop;
    Shell.closePop = closePop;
    Shell.popItem = popItem;

    /* ==========================================================
       4. TOPBAR
       ========================================================== */

    var heistBtn, heistIcon, heistName, heistDot, versionEl;
    var stepHost, stepEls = {};
    var btnLive, btnTest, btnAI, btnTemplates, btnSettings, btnHelp, btnSave, saveKbd, btnExit;

    function buildTopbar() {
        var left = A.clear(A.$('#tb-left'));
        var center = A.clear(A.$('#tb-center'));
        var right = A.clear(A.$('#tb-right'));
        if (!left || !center || !right) { return; }

        /* wordmark */
        versionEl = A.el('span', { cls: 'tb-ver u-mono', text: 'v' + (A.state.version || A.version), raw: true });
        left.appendChild(A.el('div', { cls: 'tb-brand' }, [
            A.el('span', { cls: 'tb-mark', html: A.icon('bank', 14) }),
            A.el('span', { cls: 'tb-name u-disp', text: 'Apex Heist Creator', raw: true }),
            versionEl
        ]));

        /* heist chip */
        heistIcon = A.el('span', { cls: 'tb-map-i', html: A.icon('bank', 13) });
        heistName = A.el('span', { cls: 'tb-map-name', text: 'New heist' });
        heistDot = A.el('span', { cls: 'tb-map-dot' });
        heistBtn = A.el('button', {
            cls: 'tb-map', attrs: { type: 'button' }, title: 'Heists. Open, duplicate, delete, export'
        }, [heistIcon, heistName, heistDot]);
        heistBtn.addEventListener('click', function () { Shell.toggleDrawer('heists'); });
        left.appendChild(heistBtn);

        /* step strip */
        stepHost = A.el('div', { cls: 'tb-steps' });
        stepEls = {};
        STEPS.forEach(function (s, i) {
            var n = A.el('span', { cls: 'tb-step-n u-mono', text: String(i + 1), raw: true });
            var b = A.el('button', {
                cls: 'tb-step', attrs: { type: 'button', 'data-step': s.id },
                title: SECTION_BY_ID[s.id].hint
            }, [n, A.el('span', { cls: 'tb-step-l u-mono', text: s.label })]);
            b.addEventListener('click', function () { Shell.setSection(s.id); });
            stepEls[s.id] = { node: b, n: n };
            stepHost.appendChild(b);
        });
        center.appendChild(stepHost);

        /* right cluster */
        btnLive = A.el('button', { cls: 'tb-live', attrs: { type: 'button' } }, [
            A.el('span', { cls: 'tb-live-dot' }),
            A.el('span', { cls: 'tb-live-l u-mono', text: 'LIVE' })
        ]);
        btnLive.addEventListener('click', toggleLive);
        right.appendChild(btnLive);

        btnTest = A.btn({ icon: 'play', label: 'TEST', kind: 'ghost', cls: 'tb-b tb-test', onClick: testRun });
        right.appendChild(btnTest);
        right.appendChild(sep());

        btnAI = A.btn({ icon: 'wand', kind: 'quiet', cls: 'tb-b tb-ai', onClick: function () { Shell.setSection('ai'); } });
        btnTemplates = A.btn({ icon: 'folder', kind: 'quiet', cls: 'tb-b', onClick: function () { Shell.toggleDrawer('templates'); } });
        btnSettings = A.btn({ icon: 'gear', kind: 'quiet', cls: 'tb-b', onClick: function () { openDialog('settings'); } });
        btnHelp = A.btn({ icon: 'help', kind: 'quiet', cls: 'tb-b', onClick: function () { openDialog('help'); } });
        right.appendChild(btnAI);
        right.appendChild(btnTemplates);
        right.appendChild(btnSettings);
        right.appendChild(btnHelp);
        right.appendChild(sep());

        saveKbd = A.el('span', { cls: 'tb-save-k' });
        btnSave = A.btn({ label: 'SAVE', icon: 'save', kind: 'primary', cls: 'tb-save', onClick: function () { Shell.save(); } });
        btnSave.appendChild(saveKbd);
        right.appendChild(btnSave);
        right.appendChild(sep());

        btnExit = A.btn({ icon: 'x', kind: 'danger', cls: 'tb-b tb-exit', title: 'Close the creator', onClick: function () { Shell.exit(); } });
        right.appendChild(btnExit);

        syncKeycaps();
    }

    function syncKeycaps() {
        if (!btnSave) { return; }
        var saveKey = keyOf('app.save');
        A.clear(saveKbd);
        if (saveKey) { saveKbd.appendChild(A.kbd(saveKey)); }
        btnSave.title = withKey('Save this heist', 'app.save');
        btnTest.title = withKey('Test run: a solo dry run of the draft', 'app.test');
        btnAI.title = withKey('AI designer: design from the surroundings, from a sentence, or balance the draft', 'section.ai');
        btnTemplates.title = withKey('Templates: ready heists you can place where you stand', 'app.templates');
        btnSettings.title = withKey('Settings: language and theme', 'app.settings');
        btnHelp.title = withKey('Help and shortcuts', 'app.help');
        if (heistBtn) { heistBtn.title = withKey('Heists. Open, duplicate, delete, export', 'app.heists'); }
        paintRailKeys();
        paintFoot();
    }

    function paintTopbar() {
        var bp = draft();
        var aiOn = !!(config().ai && config().ai.enabled);
        if (btnAI) { btnAI.classList.toggle('u-hidden', !aiOn); }
        if (versionEl) { versionEl.textContent = 'v' + (A.state.version || A.version); }

        if (heistName) { heistName.textContent = bp && bp.name ? bp.name : A.t('New heist'); }
        if (heistIcon) { heistIcon.innerHTML = A.icon(A.hc.icon(bp), 13); }
        if (heistBtn) {
            heistBtn.classList.toggle('dirty', A.state.dirty === true);
            heistBtn.classList.toggle('open', Shell.drawerTab() === 'heists');
        }
        if (heistDot) { heistDot.title = A.t(A.state.dirty ? 'Unsaved changes' : 'Saved'); }
        if (btnTemplates) { btnTemplates.classList.toggle('active', Shell.drawerTab() === 'templates'); }

        var ok = A.hc.steps(bp);
        var cur = section();
        STEPS.forEach(function (s, i) {
            var e = stepEls[s.id];
            if (!e) { return; }
            var good = !!ok[s.id];
            e.node.classList.toggle('ok', good);
            e.node.classList.toggle('active', cur === s.id);
            if (good) { e.n.innerHTML = A.icon('check', 11); } else { e.n.textContent = String(i + 1); }
        });

        if (btnLive) {
            var live = !!(bp && bp.live);
            var saved = !!(bp && bp.id);
            btnLive.classList.toggle('on', live);
            btnLive.classList.toggle('off', !saved);
            btnLive.title = A.t(!saved ? 'Save the heist before publishing it to players'
                : (live ? 'LIVE: players can see and start this heist. Click to take it offline'
                    : 'Publish this heist to players. It needs a name, stages and every point placed'));
        }
        if (btnAI) { btnAI.classList.toggle('active', cur === 'ai'); }
    }

    /* ── LIVE ── */
    function toggleLive() {
        var bp = draft();
        if (!bp) { return; }
        if (!bp.id) { A.toast('Save the heist first. LIVE publishes the saved copy.', 'warn'); return; }
        if (bp.live) { A.send('hc:setLive', { id: bp.id, live: false }); return; }
        var problems = A.hc.validate(bp, true);
        if (problems.length) {
            A.toast(problems[0].message, 'warn');
            Shell.setSection('access');
            return;
        }
        if (A.state.dirty) {
            A.confirm('Save and go live', 'The draft has unsaved changes. Save it and publish it to players?', { ok: 'Save and go live', okIcon: 'zap' })
                .then(function (yes) {
                    if (!yes) { return; }
                    Shell.save().then(function (ok) { if (ok) { A.send('hc:setLive', { id: bp.id, live: true }); } });
                });
            return;
        }
        A.send('hc:setLive', { id: bp.id, live: true });
    }

    /* ── TEST ── */
    function testRun() {
        var bp = draft();
        if (!bp) { return; }
        if (!(bp.stages || []).length) { A.toast('Add at least one stage before testing.', 'warn'); Shell.setSection('stages'); return; }
        var problems = A.hc.validate(bp, true);
        if (problems.length) { A.toast(problems[0].message, 'warn'); return; }
        A.send('hc:test', {}).then(function (res) {
            if (res && res.ok === false) { A.toast(res.reason || 'The test could not start.', 'error'); }
        });
    }

    /* ==========================================================
       5. RAIL
       ========================================================== */

    var railBtns = {}, drawerBtns = {}, footEls = {};

    function buildRail() {
        var host = A.clear(A.$('#rail-tools'));
        var foot = A.clear(A.$('#rail-foot'));
        if (!host || !foot) { return; }

        railBtns = {};
        SECTIONS.forEach(function (s) {
            var b = A.el('button', {
                cls: 'rail-b', attrs: { type: 'button', 'data-section': s.id }
            }, [
                A.el('span', { cls: 'rail-i', html: A.icon(s.icon, 18) }),
                A.el('span', { cls: 'rail-x u-mono', text: s.rail }),
                A.el('span', { cls: 'rail-t' })
            ]);
            b.addEventListener('click', function () { Shell.setSection(s.id); });
            railBtns[s.id] = b;
            host.appendChild(b);
        });

        /* The two library drawers sit with the sections, labelled like them,
           rather than as bare icons in the foot: they are how a heist gets
           opened, which is the first thing anyone does here. */
        host.appendChild(A.el('div', { cls: 'rail-sep' }));
        drawerBtns = {};
        [{ id: 'heists', icon: 'list', label: 'HEISTS', title: 'Saved heists' },
         { id: 'templates', icon: 'folder', label: 'TEMPLATES', title: 'Ready-made heists to start from' }
        ].forEach(function (d) {
            var b = A.el('button', {
                cls: 'rail-b rail-d', attrs: { type: 'button', 'data-drawer': d.id }, title: A.t(d.title)
            }, [
                A.el('span', { cls: 'rail-i', html: A.icon(d.icon, 18) }),
                A.el('span', { cls: 'rail-x u-mono', text: d.label }),
                A.el('span', { cls: 'rail-t' })
            ]);
            b.addEventListener('click', function () { Shell.toggleDrawer(d.id); });
            drawerBtns[d.id] = b;
            host.appendChild(b);
        });

        footEls = {};
        function add(key, node) { footEls[key] = node; foot.appendChild(node); return node; }

        foot.appendChild(A.el('div', { cls: 'rail-sep' }));
        add('freecam', footBtn('freecam', 'camera', 'Freecam. Fly with W A S D, Q E up and down, SHIFT faster, right-drag to look', function () {
            Shell.toggleFreecam();
        }, true));
        add('goto', footBtn('goto', 'pin', 'Go to the start point', function () { Shell.gotoStart(); }));
        foot.appendChild(A.el('div', { cls: 'rail-sep' }));
        add('settings', footBtn('settings', 'gear', 'Settings', function () { openDialog('settings'); }));

        paintRail();
        paintRailKeys();
        paintFoot();
    }

    function footBtn(id, icon, title, run, withValue) {
        var ico = A.el('span', { cls: 'rail-o-i', html: A.icon(icon, 16) });
        var val = withValue ? A.el('span', { cls: 'rail-o-v u-mono', text: '', raw: true }) : null;
        var node = A.el('button', { cls: 'rail-o', attrs: { type: 'button', 'data-o': id }, title: title }, [ico, val]);
        node.icoEl = ico;
        node.valEl = val;
        node.addEventListener('click', function () { run(node); });
        return node;
    }

    function paintRail() {
        var cur = section();
        Object.keys(railBtns).forEach(function (id) {
            railBtns[id].classList.toggle('active', id === cur);
        });
        /* A drawer button lights up while its own drawer is the open one. */
        var lib = A.Library;
        var open = !!(lib && lib.isOpen && lib.isOpen());
        var which = open && lib.tab ? lib.tab() : '';
        Object.keys(drawerBtns).forEach(function (id) {
            drawerBtns[id].classList.toggle('active', open && id === which);
        });
    }

    function paintRailKeys() {
        SECTIONS.forEach(function (s) {
            var b = railBtns[s.id];
            if (!b) { return; }
            var tip = A.$('.rail-t', b);
            if (!tip) { return; }
            var key = keyOf('section.' + s.id) || s.key;
            A.clear(tip);
            tip.appendChild(A.el('span', { cls: 'rail-t-l', text: s.label }));
            if (key) { tip.appendChild(A.kbd(key)); }
            b.removeAttribute('title');
            b.removeAttribute('data-tip');
            b.setAttribute('aria-label', A.t(s.label) + (key ? '  ' + key : ''));
        });
    }

    function paintFoot() {
        if (footEls.freecam) {
            footEls.freecam.classList.toggle('on', freecam());
            if (footEls.freecam.valEl) { footEls.freecam.valEl.textContent = A.t(freecam() ? 'ON' : 'OFF'); }
            footEls.freecam.title = withKey('Freecam. Fly with W A S D, Q E up and down, SHIFT faster, right-drag to look', 'view.freecam');
        }
        if (footEls.goto) { footEls.goto.title = withKey('Go to the start point', 'view.gotoStart'); }
        if (footEls.settings) { footEls.settings.title = withKey('Settings', 'app.settings'); }
        /* The two drawer buttons live in the rail now; keep their shortcut
           in the tooltip the way the section buttons do. */
        if (drawerBtns.heists) { drawerBtns.heists.title = withKey('Saved heists', 'app.heists'); }
        if (drawerBtns.templates) { drawerBtns.templates.title = withKey('Ready-made heists to start from', 'app.templates'); }
    }

    /* ==========================================================
       6. STATUS BAR
       ========================================================== */

    var stCoord = {}, stModel, stHint, stTool, stStages, stPay, stDiff, stDiffDots, stCam, stTurn, stTurnV;

    function statItem(cls, label, icon) {
        var val = A.el('span', { cls: 'st-v u-mono', text: '-', raw: true });
        var node = A.el('div', { cls: 'st-item ' + cls }, [
            icon ? A.el('span', { cls: 'st-i', html: A.icon(icon, 12) }) : null,
            label ? A.el('span', { cls: 'st-k u-mono', text: label }) : null,
            val
        ]);
        node.val = val;
        return node;
    }

    function buildStatus() {
        var left = A.clear(A.$('#st-left'));
        var center = A.clear(A.$('#st-center'));
        var right = A.clear(A.$('#st-right'));
        if (!left || !center || !right) { return; }

        var coords = A.el('div', { cls: 'st-coords' });
        ['x', 'y', 'z'].forEach(function (axis) {
            var v = A.el('span', { cls: 'st-v u-mono', text: '0.00', raw: true });
            stCoord[axis] = v;
            coords.appendChild(A.el('div', { cls: 'st-axis st-axis-' + axis }, [
                A.el('span', { cls: 'st-k u-mono', text: axis.toUpperCase(), raw: true }), v
            ]));
        });
        left.appendChild(coords);
        stModel = statItem('st-model', '', 'cube');
        left.appendChild(stModel);

        stTool = A.el('span', { cls: 'st-tool u-mono', text: 'OVERVIEW' });
        stHint = A.el('span', { cls: 'st-hint-t', text: SECTIONS[0].hint });
        /* Turning the ghost: the arrow keys do it in the world, these do it
           for anyone with a hand on the mouse. Hidden unless placing. */
        stTurn = A.el('span', { cls: 'st-turn', hidden: true }, [
            A.el('button', { cls: 'st-turn-b', title: 'Turn left', text: '↺', on: { click: function () { A.send('hc:placeRotate', { delta: -15 }); } } }),
            (stTurnV = A.el('span', { cls: 'st-turn-v u-mono', text: 'CAM' })),
            A.el('button', { cls: 'st-turn-b', title: 'Turn right', text: '↻', on: { click: function () { A.send('hc:placeRotate', { delta: 15 }); } } }),
            A.el('button', { cls: 'st-turn-b wide', title: 'Face the camera again', text: 'CAM', on: { click: function () { A.send('hc:placeRotate', { reset: true }); } } })
        ]);
        center.appendChild(A.el('div', { cls: 'st-hint' }, [stTool, stHint, stTurn]));

        stStages = statItem('st-stages', 'STAGES', 'layers');
        stPay = statItem('st-pay', 'PAYOUT', 'cash');
        stDiffDots = A.dots({ value: 1, readonly: true, cls: 'sm' });
        stDiff = A.el('div', { cls: 'st-item st-diff', title: 'Difficulty' }, [
            A.el('span', { cls: 'st-k u-mono', text: 'DIFF' }), stDiffDots
        ]);
        stCam = A.chip('FREECAM', { icon: 'camera', kind: 'info', cls: 'st-cam' });
        right.appendChild(stStages);
        right.appendChild(stPay);
        right.appendChild(stDiff);
        right.appendChild(stCam);
        paintStatusRight();
        paintHint();
    }

    function paintCursor(d) {
        if (!stCoord.x) { return; }
        var hit = !!(d && d.hit);
        stCoord.x.textContent = hit ? A.fmt.coord(d.x) : '-';
        stCoord.y.textContent = hit ? A.fmt.coord(d.y) : '-';
        stCoord.z.textContent = hit ? A.fmt.coord(d.z) : '-';
        stModel.val.textContent = hit && d.model ? A.fmt.model(d.model) : '-';
        stModel.classList.toggle('off', !(hit && d.model));
        var left = A.$('#st-left');
        if (left) { left.classList.toggle('off', !hit); }
    }

    function paintStatusRight() {
        if (!stStages) { return; }
        var bp = draft();
        var n = bp ? (bp.stages || []).length : 0;
        var missing = bp ? A.hc.stagesWithoutPoint(bp) : 0;
        stStages.val.textContent = missing ? (n + ' (' + missing + ')') : String(n);
        stStages.classList.toggle('off', n === 0);
        stStages.classList.toggle('warn', missing > 0);
        stStages.title = missing ? A.tf('%s stages, %s without a point', n, missing) : A.tf('%s stages', n);
        var pay = bp ? A.hc.payout(bp) : [0, 0];
        stPay.val.textContent = pay[1] > 0 ? (A.fmt.money(pay[0]) + ' .. ' + A.fmt.money(pay[1])) : '-';
        stPay.classList.toggle('off', pay[1] <= 0);
        stDiffDots.setValue(bp ? bp.difficulty || 1 : 1, true);
        stCam.classList.toggle('u-hidden', !freecam());
    }

    /* The teaching line: what to do next, in plain words. */
    function placingTarget(p) {
        var bp = draft();
        var st = p.stageId ? A.hc.stage(bp, p.stageId) : null;
        var idx = st ? A.hc.stageIndex(bp, p.stageId) + 1 : 0;
        var name = st ? (A.tf('stage %s', idx) + (st.label ? ' (' + st.label + ')' : '')) : '';
        switch (p.what) {
            case 'start': return A.t('the start point');
            case 'stage': return name || A.t('the stage');
            case 'target': return A.tf('the target of %s', name);
            case 'escape': return A.t('the escape zone');
            case 'prop': return A.tf('the loot prop of %s', name);
            case 'guard': return A.tf('guard %s of %s', (Number(p.index) || 0) + 1, name);
            case 'camera': return A.tf('camera %s of %s', (Number(p.index) || 0) + 1, name);
            case 'vehicle': return A.tf('the vehicle of %s', name);
            case 'door': return A.tf('the door of %s', name);
            default: return name || A.t('the point');
        }
    }

    function paintHint() {
        if (!stHint) { return; }
        var p = placing();
        var s = SECTION_BY_ID[section()] || SECTIONS[0];
        var text;
        /* Everything but the escape zone is placed with an angle, so the turn
           controls follow the whole of placing mode. */
        var turns = !!(p && p.active && p.what !== 'escape');
        if (stTurn) {
            stTurn.hidden = !turns;
            if (turns && stTurnV) {
                stTurnV.textContent = (typeof p.rot === 'number' && p.rot >= 0) ? (p.rot + '°') : A.t('CAM');
            }
        }
        if (p && p.active) {
            stTool.textContent = A.t('PLACING');
            stTool.classList.add('placing');
            text = turns
                ? A.tf('Click in the world to place %s. The wheel or the arrows turn the preview, SHIFT turns it faster. ESC cancels.', placingTarget(p))
                : A.tf('Click in the world to place %s. ESC cancels.', placingTarget(p));
        } else {
            stTool.textContent = A.t(s.label).toUpperCase();
            stTool.classList.remove('placing');
            text = A.t(s.hint);
            var bp = draft();
            if (section() === 'stages' && bp) {
                var stages = bp.stages || [];
                var sel = A.hc.stage(bp, A.state.selected);
                if (!stages.length) { text = A.t('No stages yet. Press ADD STAGE, pick a type, then click in the world to place it.'); }
                else if (sel && A.hc.stageNeedsPoint(sel) && A.hc.isZero(sel.pos)) {
                    text = A.tf('Stage %s has no point yet. Press PLACE and click in the world.', A.hc.stageIndex(bp, sel.id) + 1);
                } else if (sel) {
                    text = A.tf('Editing stage %s. Drag its marker in the world to move it, scroll to turn it.', A.hc.stageIndex(bp, sel.id) + 1);
                }
            } else if (section() === 'overview' && bp && bp.start && bp.start.mode !== 'item' && A.hc.isZero(bp.start.pos)) {
                text = A.t('The start point is not placed yet. Press PLACE START and click in the world.');
            }
            if (freecam()) { text = A.t('Freecam on. W A S D to fly, Q E up and down, hold the right button to look. F to leave.') + ' ' + text; }
        }
        stHint.textContent = text;
        stHint.title = text;
    }

    /* ==========================================================
       7. COMMAND PALETTE (#palette)
       ========================================================== */

    var palBox = null, palInput = null, palList = null, palRows = [], palIndex = 0;

    function paletteOpen() { return palBox !== null; }

    function openPalette(prefill) {
        var host = A.$('#palette');
        if (!host) { return; }
        if (paletteOpen()) { palInput.focus(); palInput.select(); return; }
        closePop();
        A.closeDropdown();
        A.clear(host);

        palInput = A.el('input', {
            cls: 'pal-in',
            attrs: { type: 'text', spellcheck: 'false', autocomplete: 'off', placeholder: A.t('Search commands, sections and stage types') }
        });
        palList = A.el('div', { cls: 'pal-list' });
        palBox = A.el('div', { cls: 'pal-box' }, [
            A.el('div', { cls: 'pal-head' }, [
                A.el('span', { cls: 'pal-head-i', html: A.icon('command', 14) }),
                palInput,
                A.kbd('ESC')
            ]),
            palList,
            A.el('div', { cls: 'pal-foot u-mono' }, [
                A.el('span', { text: 'UP DOWN MOVE' }),
                A.el('span', { text: 'ENTER RUN' }),
                A.el('span', { text: 'TYPE A STAGE TYPE TO ADD IT' })
            ])
        ]);
        host.appendChild(palBox);
        host.classList.add('on');
        document.body.classList.add('pal-open');

        palInput.value = prefill || '';
        palInput.addEventListener('input', function () { renderPalette(); });
        palInput.addEventListener('keydown', onPaletteKey);
        host.addEventListener('mousedown', onPaletteBackdrop);
        renderPalette();
        setTimeout(function () { if (palInput) { palInput.focus(); palInput.select(); } }, 10);
    }

    function onPaletteBackdrop(e) { if (e.target === A.$('#palette')) { closePalette(); } }

    function closePalette() {
        var host = A.$('#palette');
        if (!host) { return; }
        host.removeEventListener('mousedown', onPaletteBackdrop);
        A.clear(host);
        host.classList.remove('on');
        document.body.classList.remove('pal-open');
        palBox = palInput = palList = null;
        palRows = [];
        palIndex = 0;
    }

    function onPaletteKey(e) {
        if (e.key === 'ArrowDown') { movePalette(1); e.preventDefault(); }
        else if (e.key === 'ArrowUp') { movePalette(-1); e.preventDefault(); }
        else if (e.key === 'Home') { palIndex = 0; paintPaletteActive(); e.preventDefault(); }
        else if (e.key === 'End') { palIndex = palRows.length - 1; paintPaletteActive(); e.preventDefault(); }
        else if (e.key === 'Enter') { runPaletteRow(palRows[palIndex]); e.preventDefault(); }
        else if (e.key === 'Escape') { closePalette(); e.preventDefault(); }
        e.stopPropagation();
    }

    function movePalette(dir) {
        if (!palRows.length) { return; }
        palIndex = (palIndex + dir + palRows.length) % palRows.length;
        paintPaletteActive();
    }

    function paintPaletteActive() {
        palRows.forEach(function (r, i) { r.node.classList.toggle('active', i === palIndex); });
        var cur = palRows[palIndex];
        if (cur && cur.node.scrollIntoView) { cur.node.scrollIntoView({ block: 'nearest' }); }
    }

    function runPaletteRow(row) {
        if (!row) { return; }
        closePalette();
        A.commands.run(row.id);
    }

    function renderPalette() {
        if (!palList) { return; }
        A.clear(palList);
        palRows = [];
        palIndex = 0;
        var q = palInput.value.trim();
        var cmds = q ? A.commands.search(q) : A.commands.list.filter(function (c) { return !c.when || c.when(); });
        var groups = [], byName = {};
        cmds.forEach(function (c) {
            var g = byName[c.group];
            if (!g) { g = byName[c.group] = { name: c.group, rows: [] }; groups.push(g); }
            g.rows.push(c);
        });
        if (!q) {
            var ORDER = ['Sections', 'Heist', 'Stages', 'View', 'General'];
            groups.sort(function (a, b) {
                var ia = ORDER.indexOf(a.name), ib = ORDER.indexOf(b.name);
                if (ia < 0) { ia = 99; }
                if (ib < 0) { ib = 99; }
                return ia - ib || a.name.localeCompare(b.name);
            });
        }
        groups.forEach(function (g) {
            palList.appendChild(A.el('div', { cls: 'pal-grp u-mono', text: g.name.toUpperCase() }));
            g.rows.forEach(function (c) {
                var key = A.commands.keyOf(c.id);
                var node = A.el('button', { cls: 'pal-row', attrs: { type: 'button' } }, [
                    A.el('span', { cls: 'pal-i', html: A.icon(A.hasIcon(c.icon) ? c.icon : 'command', 14) }),
                    A.el('span', { cls: 'pal-l', text: c.label }),
                    c.hint ? A.el('span', { cls: 'pal-h u-mono', text: c.hint }) : null,
                    key ? A.kbd(key) : null
                ]);
                var row = { id: c.id, node: node };
                var index = palRows.length;
                node.addEventListener('click', function () { palIndex = index; runPaletteRow(row); });
                node.addEventListener('mousemove', function () {
                    if (palIndex === index) { return; }
                    palIndex = index; paintPaletteActive();
                });
                palRows.push(row);
                palList.appendChild(node);
            });
        });
        if (!palRows.length) {
            palList.appendChild(A.el('div', { cls: 'pal-empty u-mono', text: 'No matches' }));
        }
        paintPaletteActive();
    }

    /* ==========================================================
       8. ACTIONS
       ========================================================== */

    Shell.save = function () {
        var bp = draft();
        if (!bp) { return Promise.resolve(false); }
        function doSave() {
            return A.send('hc:save', {}).then(function (res) {
                if (res && res.ok === false) {
                    A.toast(res.reason || 'The heist could not be saved.', 'error');
                    return false;
                }
                return true;
            });
        }
        if (!String(bp.name || '').trim()) {
            return A.prompt('Name this heist', 'Heist name', '', { ok: 'Save', maxlength: 48 }).then(function (name) {
                if (!name) { return false; }
                if (A.Editor && A.Editor.edit) {
                    return A.Editor.edit(function (b) { b.name = name; }).then(doSave);
                }
                return doSave();
            });
        }
        return doSave();
    };

    Shell.exit = function () {
        if (!A.state.dirty) { A.send('hc:close', {}); return; }
        A.modal({
            title: 'Save before leaving?',
            icon: 'save',
            cls: 'modal-ask',
            escValue: 'cancel',
            body: A.el('p', { cls: 'modal-txt', text: 'This heist has unsaved changes. Save them, discard them, or stay in the creator.' }),
            actions: [
                { label: 'Cancel', kind: 'quiet', run: function (close) { close('cancel'); } },
                { label: 'Discard', kind: 'danger', icon: 'trash', run: function (close) { close('discard'); A.send('hc:close', {}); } },
                { label: 'Save', kind: 'primary', icon: 'save', run: function (close) {
                    close('save');
                    Shell.save().then(function (ok) { if (ok) { A.send('hc:close', {}); } });
                } }
            ],
            onEnter: function (close) { close('save'); Shell.save().then(function (ok) { if (ok) { A.send('hc:close', {}); } }); }
        });
    };

    Shell.toggleFreecam = function () {
        var on = !freecam();
        if (on && A.isTyping()) { try { document.activeElement.blur(); } catch (e) { /* nothing */ } }
        A.send('hc:camera', { free: on });
    };

    Shell.gotoStart = function () { A.send('hc:goto', { stageId: 'start' }); };

    Shell.drawerTab = function () {
        var L = A.Library;
        if (L && typeof L.isOpen === 'function' && L.isOpen() && typeof L.tab === 'function') { return L.tab(); }
        return '';
    };

    Shell.toggleDrawer = function (tab) {
        var L = A.Library;
        if (!L) { return; }
        if (L.isOpen() && L.tab() === tab) { L.close(); }
        else { L.open(tab); }
        paintFoot();
        paintTopbar();
    };

    var hintOverride = null;
    Shell.hint = function (text) { hintOverride = text ? String(text) : null; paintHint(); };

    Shell.setSection = function (id) {
        if (!SECTION_BY_ID[id]) { return; }
        if (id === 'ai' && !(config().ai && config().ai.enabled)) {
            A.toast('The AI designer is disabled in config.lua.', 'warn');
        }
        closePop();
        A.closeDropdown();
        A.setState('section', id);
        paintRail();
        paintTopbar();
        paintHint();
        A.emit('shell:section', id);
    };

    Shell.section = section;
    Shell.sections = SECTIONS;
    Shell.openPalette = openPalette;
    Shell.closePalette = closePalette;
    Shell.closeMenus = function () { closePop(); closePalette(); A.closeDropdown(); };
    Shell.paletteOpen = paletteOpen;

    Shell.refresh = function () {
        paintTopbar();
        paintRail();
        paintFoot();
        paintStatusRight();
        paintHint();
    };

    /* ==========================================================
       9. COMMANDS + SHORTCUTS
       ========================================================== */

    var stageCmdsFor = null;

    function registerStageCommands() {
        var types = A.hc.types();
        if (types === stageCmdsFor) { return; }
        stageCmdsFor = types;
        types.forEach(function (t) {
            A.commands.add({
                id: 'stage.add.' + t.id, label: A.tf('Add stage: %s', A.t(t.label)), group: 'Stages',
                icon: t.icon, hint: t.help ? '' : '',
                run: function () { if (A.Editor && A.Editor.addStage) { A.Editor.addStage(t.id); } }
            });
        });
    }

    function registerCommands() {
        SECTIONS.forEach(function (s) {
            A.commands.add({
                id: 'section.' + s.id, label: A.tf('Go to %s', A.t(s.label)), group: 'Sections', icon: s.icon, keys: s.key,
                run: function () { Shell.setSection(s.id); }
            });
        });

        A.commands.add({ id: 'app.save', label: 'Save the heist', group: 'Heist', icon: 'save', keys: 'CTRL+S', run: function () { Shell.save(); } });
        A.commands.add({ id: 'app.test', label: 'Test run the draft', group: 'Heist', icon: 'play', keys: 'CTRL+T', run: testRun });
        A.commands.add({ id: 'app.live', label: 'Toggle LIVE', group: 'Heist', icon: 'zap', run: toggleLive });
        A.commands.add({ id: 'app.new', label: 'New heist', group: 'Heist', icon: 'plus', keys: 'CTRL+N', run: function () {
            if (A.Library && A.Library.newHeist) { A.Library.newHeist(); }
        } });
        A.commands.add({ id: 'app.heists', label: 'Saved heists', group: 'Heist', icon: 'list', keys: 'H', run: function () { Shell.toggleDrawer('heists'); } });
        A.commands.add({ id: 'app.templates', label: 'Templates', group: 'Heist', icon: 'folder', keys: 'T', run: function () { Shell.toggleDrawer('templates'); } });
        A.commands.add({ id: 'app.export', label: 'Export this heist as JSON', group: 'Heist', icon: 'download', run: function () {
            var bp = draft();
            if (A.Library && A.Library.exportDraft) { A.Library.exportDraft(bp); }
        } });
        A.commands.add({ id: 'app.import', label: 'Import a heist from JSON', group: 'Heist', icon: 'upload', run: function () {
            if (A.Library && A.Library.importDialog) { A.Library.importDialog(); }
        } });
        A.commands.add({ id: 'app.close', label: 'Close the creator', group: 'Heist', icon: 'x', run: function () { Shell.exit(); } });

        A.commands.add({ id: 'stage.add', label: 'Add a stage', group: 'Stages', icon: 'plus', keys: 'N', run: function () {
            if (A.Editor && A.Editor.addStagePicker) { A.Editor.addStagePicker(); }
        } });
        A.commands.add({ id: 'stage.place', label: 'Place the selected stage', group: 'Stages', icon: 'crosshair', keys: 'P',
            when: function () { return !!A.state.selected; },
            run: function () { if (A.Editor && A.Editor.placeSelected) { A.Editor.placeSelected(); } } });
        A.commands.add({ id: 'stage.delete', label: 'Delete the selected stage', group: 'Stages', icon: 'trash', keys: 'DEL',
            when: function () { return !!A.state.selected; },
            run: function () { if (A.Editor && A.Editor.deleteSelected) { A.Editor.deleteSelected(); } } });
        A.commands.add({ id: 'stage.next', label: 'Select the next stage', group: 'Stages', icon: 'arrow-down', keys: 'RBRACKET',
            run: function () { if (A.Editor && A.Editor.selectRelative) { A.Editor.selectRelative(1); } } });
        A.commands.add({ id: 'stage.prev', label: 'Select the previous stage', group: 'Stages', icon: 'arrow-up', keys: 'LBRACKET',
            run: function () { if (A.Editor && A.Editor.selectRelative) { A.Editor.selectRelative(-1); } } });
        A.commands.add({ id: 'stage.goto', label: 'Go to the selected stage', group: 'Stages', icon: 'pin', keys: 'G',
            when: function () { return !!A.state.selected; },
            run: function () { A.send('hc:goto', { stageId: A.state.selected }); } });

        A.commands.add({ id: 'view.freecam', label: 'Toggle the freecam', group: 'View', icon: 'camera', keys: 'F', run: function () { Shell.toggleFreecam(); } });
        A.commands.add({ id: 'view.gotoStart', label: 'Go to the start point', group: 'View', icon: 'pin', keys: 'SHIFT+G', run: function () { Shell.gotoStart(); } });

        A.commands.add({ id: 'app.palette', label: 'Command palette', group: 'General', icon: 'command', keys: 'CTRL+K', run: function () { openPalette(''); } });
        A.commands.add({ id: 'app.settings', label: 'Settings', group: 'General', icon: 'gear', keys: 'CTRL+COMMA', run: function () { openDialog('settings'); } });
        A.commands.add({ id: 'app.help', label: 'Help and shortcuts', group: 'General', icon: 'help', keys: 'F1', run: function () { openDialog('help'); } });
        A.commands.add({ id: 'app.tour', label: 'Show the tour again', group: 'General', icon: 'sparkles', run: function () {
            if (A.Dialogs && A.Dialogs.tour) { A.Dialogs.tour.start(0); }
        } });
        A.commands.add({ id: 'app.ai', label: 'AI designer', group: 'General', icon: 'wand', keys: 'F2', run: function () { Shell.setSection('ai'); } });

        A.keys.register('app.paletteSpace', { def: 'SPACE', label: 'Command palette (space)', group: 'General', run: function () { openPalette(''); } });
    }

    /* ESC peels one layer at a time, and with nothing left it leaves the
       creator through the unsaved-changes question. Never a dead key. */
    function onEscape(e) {
        if (e.key !== 'Escape' || A.keys.armed || isTyping(e.target)) { return; }
        if (A.modalOpen()) { return; }
        var T = A.Dialogs && A.Dialogs.tour;
        if (T && T.isRunning && T.isRunning()) { return; }
        if (A.dropdownOpen()) { A.closeDropdown(); }
        else if (paletteOpen()) { closePalette(); }
        else if (pop) { closePop(); }
        else if (A.Library && A.Library.isOpen && A.Library.isOpen()) { A.Library.close(); Shell.refresh(); }
        else if (placing().active) { A.send('hc:placeCancel', {}); }
        else if (freecam()) { A.send('hc:camera', { free: false }); }
        else { Shell.exit(); }
        e.preventDefault();
        e.stopImmediatePropagation();
    }

    /* Modifier combos are resolved before core's key handler, so CTRL+S
       saves even while the freecam listens for S. */
    function preKeys(e) {
        if (!A.state.open || A.keys.armed || A.modalOpen()) { return; }
        if (e.repeat || !(e.ctrlKey || e.altKey || e.metaKey)) { return; }
        if (isTyping(e.target)) { return; }
        var hits = A.keys.match(e), i, id;
        for (i = 0; i < hits.length; i++) {
            if (hits[i].indexOf('cmd:') !== 0) { continue; }
            id = hits[i].slice(4);
            if (!A.commands.get(id)) { continue; }
            e.preventDefault(); e.stopPropagation();
            A.commands.run(id);
            return;
        }
    }

    /* ==========================================================
       10. LUA PUSH SUBSCRIPTIONS
       ========================================================== */

    var resync = A.debounce(syncKeycaps, 60);

    function wirePushes() {
        A.on('nui:open', function () {
            registerStageCommands();
            Shell.refresh();
        });
        A.on('state:draft', Shell.refresh);
        A.on('state:selected', function () { paintHint(); });
        A.on('state:dirty', paintTopbar);
        A.on('state:placing', function () { paintHint(); });
        A.on('state:camera', function () { paintFoot(); paintStatusRight(); paintHint(); });
        A.on('state:section', function () { paintRail(); paintTopbar(); paintHint(); });
        A.on('nui:cursor', paintCursor);
        A.on('library:open', function () { paintFoot(); paintRail(); paintTopbar(); });
        A.on('library:close', function () { paintFoot(); paintRail(); paintTopbar(); });
        A.on('nui:close', function () { Shell.closeMenus(); A.closeModals(); });
        A.on('keys:changed', resync);
        A.on('commands:changed', resync);
    }

    /* ==========================================================
       11. BOOT
       ========================================================== */

    function closeOnOutside(e) {
        if (pop && !pop.node.contains(e.target) && !pop.anchor.contains(e.target)) { closePop(); }
    }

    var booted = false;

    function boot() {
        if (booted) { return; }
        booted = true;
        registerCommands();
        buildTopbar();
        buildRail();
        buildStatus();
        wirePushes();
        document.addEventListener('keydown', preKeys, true);
        document.addEventListener('keydown', onEscape, true);
        document.addEventListener('mousedown', closeOnOutside, true);
        window.addEventListener('resize', function () { if (pop) { placePop(pop); } });
        Shell.refresh();
        paintCursor(null);
        A.emit('shell:ready', null);
    }

    Shell.init = boot;

    /* Rebuilt on a language change: every label was resolved at build time. */
    Shell.rebuild = function () {
        if (!booted) { return; }
        Shell.closeMenus();
        A.closeModals();
        stageCmdsFor = null;
        registerCommands();
        registerStageCommands();
        buildTopbar();
        buildRail();
        buildStatus();
        Shell.refresh();
        paintCursor(A.state.cursor);
        A.emit('shell:rebuilt', null);
    };

    if (A.ready) { boot(); } else { A.on('core:ready', boot); }

}(window, document));

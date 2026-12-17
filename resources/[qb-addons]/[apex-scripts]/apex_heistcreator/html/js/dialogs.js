/* ============================================================
   APEX HEIST CREATOR v1, dialogs.js
   Global `A.Dialogs`: SETTINGS (language, theme, tour), HELP
   (task guide, stage types, keys) and the FIRST-RUN TOUR (five
   coach cards, remembered in localStorage).
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var Dialogs = {};
    A.Dialogs = Dialogs;

    var current = null;      /* { name, modal } */

    var LANG_NAMES = {
        en: 'English', pt: 'Português', es: 'Español', fr: 'Français', de: 'Deutsch', it: 'Italiano',
        nl: 'Nederlands', pl: 'Polski', ro: 'Română', tr: 'Türkçe', ru: 'Русский', cs: 'Čeština',
        sv: 'Svenska', da: 'Dansk', fi: 'Suomi', no: 'Norsk', hu: 'Magyar', el: 'Ελληνικά', ar: 'العربية',
        'pt-br': 'Português (Brasil)', 'pt-BR': 'Português (Brasil)'
    };

    function closeCurrent() {
        if (current && current.modal) { current.modal.close(); }
        current = null;
    }

    function stack(kids, gap) {
        return A.el('div', { cls: 'modal-stack', style: gap !== undefined ? { gap: gap + 'px' } : null }, kids);
    }

    function label(text) {
        return A.el('div', { cls: 'dlg-lab u-mono', text: text });
    }

    /* ==========================================================
       1. SETTINGS
       ========================================================== */

    var ACCENTS = [
        ['Apex blue', '#1F5EFF'], ['Green', '#34C77B'], ['Amber', '#E5A93C'], ['Red', '#E5564B'],
        ['Violet', '#A66DF0'], ['Cyan', '#4E9CE5'], ['Mint', '#7FDBB6'], ['White', '#F4F4F5']
    ];
    var SURFACES = [
        ['Neutral', '#0A0A0B'], ['Slate', '#0B0D12'], ['Ink', '#0E0B14'], ['Forest', '#0A0F0C'], ['Wine', '#120A0C']
    ];

    function buildSettings() {
        var theme = Object.assign({}, A.themeDefaults, A.store.get('hc_theme', null) || {});
        var body = stack([]);

        /* language */
        var langs = A.langs();
        var own = A.langOwn();
        var cur = own ? A.lang() : '';
        var langOpts = [{ v: '', label: A.tf('Automatic (server: %s)', LANG_NAMES[A.langDefault()] || A.langDefault()), icon: 'globe', raw: true }]
            .concat(langs.map(function (c) { return { v: c, label: LANG_NAMES[c] || c.toUpperCase(), raw: true, hint: c }; }));
        var langDd = A.dd({
            value: cur, options: langOpts, search: langs.length > 8,
            onChange: function (v) { A.send('hc:locale', { code: v || '' }); A.toast('Changing the language.', 'info'); }
        });
        body.appendChild(A.el('div', { cls: 'dlg-sec' }, [
            label('LANGUAGE'),
            A.row('Interface', langDd, 'Remembered on this machine. Automatic follows Config.locale.')
        ]));

        /* theme */
        var accentRow = A.el('div', { cls: 'swatches' });
        var surfaceRow = A.el('div', { cls: 'swatches' });
        function paintSwatches() {
            A.clear(accentRow);
            ACCENTS.forEach(function (p) {
                var b = A.el('button', {
                    cls: 'swatch' + (String(theme.accent).toUpperCase() === p[1] ? ' on' : ''),
                    attrs: { type: 'button' }, title: p[0], style: { background: p[1] }
                });
                b.addEventListener('click', function () { theme.accent = p[1]; A.saveTheme({ accent: p[1] }); paintSwatches(); });
                accentRow.appendChild(b);
            });
            A.clear(surfaceRow);
            SURFACES.forEach(function (p) {
                var b = A.el('button', {
                    cls: 'swatch surf' + (String(theme.surface).toUpperCase() === p[1] ? ' on' : ''),
                    attrs: { type: 'button' }, title: p[0], style: { background: p[1] }
                });
                b.addEventListener('click', function () { theme.surface = p[1]; A.saveTheme({ surface: p[1] }); paintSwatches(); });
                surfaceRow.appendChild(b);
            });
        }
        paintSwatches();
        var hex = A.text({
            value: theme.accent, mono: true, upper: true, maxlength: 7, placeholder: '#1F5EFF',
            onChange: function (v) {
                if (!/^#[0-9A-F]{6}$/i.test(v)) { A.toast('Use a hex colour like #1F5EFF.', 'warn'); return; }
                theme.accent = v.toUpperCase(); A.saveTheme({ accent: theme.accent }); paintSwatches();
            }
        });
        body.appendChild(A.el('div', { cls: 'dlg-sec' }, [
            label('THEME'),
            A.row('Accent', A.el('div', { cls: 'vstack' }, [accentRow, hex]), 'The one colour that means "active". Filled elements ink to white or black on their own.'),
            A.row('Surface', surfaceRow, 'The tint of every panel.'),
            A.row('Corners', A.slider({
                value: theme.radius, min: 0, max: 14, step: 1, dp: 0, unit: 'px',
                onInput: function (v, done) { A.applyTheme({ radius: v }); if (done) { theme.radius = v; A.saveTheme({ radius: v }); } }
            })),
            A.row('Opacity', A.slider({
                value: theme.alpha, min: 0.5, max: 1, step: 0.01, dp: 2,
                format: function (v) { return Math.round(v * 100) + '%'; },
                onInput: function (v, done) { A.applyTheme({ alpha: v }); if (done) { theme.alpha = v; A.saveTheme({ alpha: v }); } }
            }), 'How much of the world shows through the panels.'),
            A.btn({ label: 'RESET THEME', icon: 'refresh', kind: 'quiet', onClick: function () {
                theme = Object.assign({}, A.themeDefaults);
                A.store.set('hc_theme', {});
                A.saveTheme(A.themeDefaults);
                closeCurrent(); Dialogs.open('settings');
            } })
        ]));

        /* guidance */
        body.appendChild(A.el('div', { cls: 'dlg-sec' }, [
            label('GUIDANCE'),
            A.el('div', { cls: 'hrow' }, [
                A.btn({ label: 'SHOW THE TOUR AGAIN', icon: 'sparkles', kind: 'ghost', onClick: function () { closeCurrent(); Tour.start(0); } }),
                A.btn({ label: 'RESET HINTS', icon: 'help', kind: 'quiet', title: 'Every dismissed note comes back', onClick: function () {
                    try {
                        var keys = [];
                        for (var i = 0; i < window.localStorage.length; i++) { var k = window.localStorage.key(i); if (k && k.indexOf('hc_note_') === 0) { keys.push(k); } }
                        keys.forEach(function (k) { window.localStorage.removeItem(k); });
                    } catch (e) { /* nothing */ }
                    A.store.set('hc_tour_done', false);
                    A.toast('Hints reset.', 'success');
                } })
            ])
        ]));

        return {
            title: 'Settings', icon: 'gear', body: body,
            actions: [{ label: 'Done', kind: 'primary', run: function (close) { close(); } }]
        };
    }

    /* ==========================================================
       2. HELP
       ========================================================== */

    var TASKS = [
        {
            id: 'bank', title: 'Make a bank heist in 2 minutes', icon: 'bank',
            steps: [
                'Stand at the bank door. Open TEMPLATES and press USE HERE on "Fleeca Bank (classic)".',
                'Go to STAGES. Every marker is placed around you: drag each one onto the real thing (the panel, the vault door, the trolleys).',
                'Press PICK DOOR on the two Door stages while standing next to the real doors.',
                'Give it a name in OVERVIEW, press SAVE, then switch LIVE on in ACCESS.'
            ]
        },
        {
            id: 'placing', title: 'How placing works', icon: 'crosshair',
            steps: [
                'PLACE puts the creator in placing mode: the status line says what you are placing, the cursor is a crosshair.',
                'Click in the world to set the point. Scroll turns the heading. ESC cancels.',
                'HERE uses where you are standing, useful inside interiors where the cursor cannot reach.',
                'Once placed, drag the marker in the world to move it. GO TO teleports you there.',
                'FREECAM (F) lets you fly: W A S D, Q E for up and down, hold the right button to look.'
            ]
        },
        {
            id: 'types', title: 'Stage types explained', icon: 'layers', types: true
        },
        {
            id: 'police', title: 'Police and alarms', icon: 'siren',
            steps: [
                'An alert reaches every officer online through your dispatch resource, or the built-in blip.',
                'ON START alerts the moment the heist begins. Otherwise only stages with their own alert, or the alarm, call the police.',
                'The alarm trips from a stage with an alarm chance, a camera that sees the crew, or a guard that shoots.',
                'A Disable alarm stage that succeeds silences the alarm and the cameras for the rest of the heist.',
                'MIN. COPS blocks the start when too few officers are online. Heat raises every cooldown across the server.'
            ]
        },
        {
            id: 'rewards', title: 'Rewards and splits', icon: 'cash',
            steps: [
                'CASH is rolled between MIN and MAX on the server when the heist completes.',
                'Stage LOOT is given when that stage completes, even if the heist fails later.',
                'EVEN divides the cash between the crew, LEADER gives everything to the leader, EACH pays everyone the full amount.',
                'Bonuses add a percentage when the alarm never tripped, or when the heist finished under the fast time.'
            ]
        },
        {
            id: 'crews', title: 'Crews', icon: 'users',
            steps: [
                'The leader starts the heist. Members are invited from the HUD before starting.',
                'CREW MIN and MAX in ACCESS decide the size. Blacklisted jobs can never join.',
                'Members further than the start radius when the heist begins are dropped.',
                'Any member can do a stage, optional stages can be skipped, and the escape counts when the crew is clear.'
            ]
        },
        {
            id: 'ai', title: 'AI designer', icon: 'robot',
            steps: [
                'DESIGN FROM WHAT IS AROUND ME scans ATMs, tills, safes and doors near you and proposes a heist on them.',
                'DESIGN FROM A DESCRIPTION turns one sentence into a full blueprint placed around you.',
                'BALANCE reviews the payout against the stages, the difficulty and the cooldowns.',
                'Nothing is saved until you press REPLACE DRAFT or ADD STAGES, and then SAVE.',
                'ASK answers questions about this creator. Its chips jump to a section, drop a template or add a stage.'
            ]
        },
        {
            id: 'live', title: 'Going live', icon: 'zap',
            steps: [
                'LIVE publishes the SAVED copy to players. Save first.',
                'The LIVE card in ACCESS lists what is missing: a name, a stage, an unplaced point, a door not picked.',
                'ENABLED is the master switch. Off hides the heist from everyone, live or not.',
                'RESET COOLDOWN clears the timers of this heist. The admin page does it for all of them.'
            ]
        }
    ];

    function accordionItem(t, openByDefault) {
        var body = A.el('div', { cls: 'acc-b' });
        if (t.types) {
            A.hc.types().forEach(function (d) {
                body.appendChild(A.el('div', { cls: 'acc-type' }, [
                    A.el('span', { cls: 'acc-type-i', html: A.icon(d.icon || 'layers', 14) }),
                    A.el('div', { cls: 'acc-type-c' }, [
                        A.el('div', { cls: 'acc-type-t', text: d.label }),
                        A.el('div', { cls: 'acc-type-h', text: d.help || '' })
                    ])
                ]));
            });
        } else {
            (t.steps || []).forEach(function (s, i) {
                body.appendChild(A.el('div', { cls: 'acc-step' }, [
                    A.el('span', { cls: 'acc-step-n u-mono', text: String(i + 1), raw: true }),
                    A.el('span', { cls: 'acc-step-t', text: s })
                ]));
            });
        }
        var open = !!openByDefault;
        var chev = A.el('span', { cls: 'acc-c', html: A.icon('chevron-down', 13) });
        var head = A.el('button', { cls: 'acc-h', attrs: { type: 'button' } }, [
            A.el('span', { cls: 'acc-i', html: A.icon(t.icon || 'help', 14) }),
            A.el('span', { cls: 'acc-t', text: t.title }),
            chev
        ]);
        var node = A.el('div', { cls: 'acc' + (open ? ' open' : '') }, [head, body]);
        head.addEventListener('click', function () { open = !open; node.classList.toggle('open', open); });
        return node;
    }

    function keysTable() {
        var groups = {}, order = [];
        A.keys.list().forEach(function (k) {
            if (!k.key) { return; }
            if (!groups[k.group]) { groups[k.group] = []; order.push(k.group); }
            groups[k.group].push(k);
        });
        var node = A.el('div', { cls: 'keysheet' });
        order.forEach(function (g) {
            node.appendChild(A.el('div', { cls: 'keysheet-g u-mono', text: g.toUpperCase() }));
            groups[g].forEach(function (k) {
                node.appendChild(A.el('div', { cls: 'keysheet-r' }, [
                    A.el('span', { cls: 'keysheet-l', text: k.label }),
                    A.kbd(k.key)
                ]));
            });
        });
        node.appendChild(A.el('div', { cls: 'keysheet-g u-mono', text: 'WORLD' }));
        [['Left click', 'Place the point, or select a marker'], ['Drag a marker', 'Move it'], ['Scroll', 'Turn the heading'], ['Right drag', 'Look around'], ['ESC', 'Cancel placing, close menus, leave']].forEach(function (r) {
            node.appendChild(A.el('div', { cls: 'keysheet-r' }, [A.el('span', { cls: 'keysheet-l', text: r[1] }), A.el('span', { cls: 'kbd u-mono', text: r[0] })]));
        });
        return node;
    }

    function buildHelp(o) {
        o = o || {};
        var tabs = A.tabs({
            key: 'help', value: o.tab || 'guide',
            items: [{ id: 'guide', label: 'GUIDE', icon: 'help' }, { id: 'keys', label: 'KEYS', icon: 'keyboard' }],
            onChange: function (v) { paint(v); }
        });
        var pageHost = A.el('div', { cls: 'help-page' });
        function paint(v) {
            A.clear(pageHost);
            if (v === 'keys') { pageHost.appendChild(keysTable()); return; }
            var acc = A.el('div', { cls: 'accs' });
            TASKS.forEach(function (t, i) { acc.appendChild(accordionItem(t, i === 0)); });
            pageHost.appendChild(acc);
        }
        paint(tabs.getValue());
        return {
            title: 'Help', icon: 'help', wide: true,
            body: stack([tabs, pageHost], 12),
            actions: [
                { label: 'Show the tour', icon: 'sparkles', kind: 'quiet', run: function (close) { close(); Tour.start(0); } },
                { label: 'Done', kind: 'primary', run: function (close) { close(); } }
            ]
        };
    }

    /* ==========================================================
       3. FIRST-RUN TOUR: five coach cards
       ========================================================== */

    var TOUR_STEPS = [
        {
            sel: ['#rail-tools'], side: 'right', title: 'Seven sections, one heist',
            text: 'The rail on the left is the whole creator: OVERVIEW names it and places the start, STAGES is what the crew does, then SECURITY, REWARDS and ACCESS. The blue tile is where you are.'
        },
        {
            sel: ['#panel'], side: 'left', title: 'Everything is set over here',
            text: 'The right column always shows the section you picked. Nothing here is saved until you press SAVE, and every number is checked by the server.'
        },
        {
            sel: ['#tb-center', '#topbar'], side: 'below', title: 'Five checks before going live',
            text: 'The strip in the middle ticks each part as it becomes complete: a name and a start point, stages with their points, police, rewards, access. Click a step to jump there.'
        },
        {
            sel: ['#status', '#st-center'], side: 'above', title: 'The line that tells you what to do',
            text: 'The bar at the bottom always names your next move in plain words: what to click, what to place, when to press ESC. If you are unsure, read that line.'
        },
        {
            sel: ['#tb-right', '#topbar'], side: 'below', title: 'Save, test, go live',
            text: 'SAVE keeps the heist on the server. TEST runs it solo with no cooldown. LIVE publishes it to players once every check passes. CTRL+K opens the command palette, F1 the help.'
        }
    ];

    var Tour = (function () {
        var host = null, ring = null, call = null;
        var idx = 0, running = false;

        function ensure() {
            if (host) { return host; }
            var overlays = A.$('#overlays') || document.body;
            host = A.el('div', { cls: 'tour', attrs: { id: 'tour' } });
            ring = A.el('div', { cls: 'tour-ring' });
            call = A.el('div', { cls: 'tour-call', attrs: { role: 'dialog' } });
            host.appendChild(ring);
            host.appendChild(call);
            overlays.appendChild(host);
            return host;
        }

        function rectOf(step) {
            var r = null;
            (step.sel || []).forEach(function (s) {
                if (r) { return; }
                var n = A.$(s);
                if (!n) { return; }
                var b = n.getBoundingClientRect();
                if (b.width > 6 && b.height > 6) { r = b; }
            });
            if (!r) {
                var vw = window.innerWidth, vh = window.innerHeight;
                r = { left: vw / 2 - 160, top: vh / 2 - 120, width: 320, height: 240, right: vw / 2 + 160, bottom: vh / 2 + 120 };
            }
            return r;
        }

        function paint() {
            var step = TOUR_STEPS[idx];
            var r = rectOf(step);
            var pad = 6;
            ring.style.left = Math.round(r.left - pad) + 'px';
            ring.style.top = Math.round(r.top - pad) + 'px';
            ring.style.width = Math.round(r.width + pad * 2) + 'px';
            ring.style.height = Math.round(r.height + pad * 2) + 'px';

            A.clear(call);
            var dots = A.el('div', { cls: 'tour-dots' }, TOUR_STEPS.map(function (s, i) {
                return A.el('span', { cls: 'tour-dot' + (i === idx ? ' on' : '') });
            }));
            call.appendChild(A.el('div', { cls: 'tour-top' }, [
                A.el('span', { cls: 'tour-step u-mono', text: A.tf('STEP %s OF %s', idx + 1, TOUR_STEPS.length), raw: true }),
                dots
            ]));
            call.appendChild(A.el('div', { cls: 'tour-title u-disp', text: step.title }));
            call.appendChild(A.el('p', { cls: 'tour-text', text: step.text }));
            call.appendChild(A.el('div', { cls: 'tour-acts' }, [
                A.btn({ label: 'Skip', kind: 'quiet', onClick: stop }),
                A.el('span', { cls: 'grow' }),
                A.btn({ label: 'Back', icon: 'chevron-left', kind: 'ghost', disabled: idx === 0, onClick: back }),
                A.btn({ label: idx === TOUR_STEPS.length - 1 ? 'Finish' : 'Next', icon: 'chevron-right', kind: 'primary', onClick: next })
            ]));

            var cw = call.offsetWidth || 340, ch = call.offsetHeight || 180;
            var vw = window.innerWidth, vh = window.innerHeight, gap = 14, edge = 12;
            var x, y;
            if (step.side === 'right') { x = r.right + gap; y = r.top; }
            else if (step.side === 'left') { x = r.left - gap - cw; y = r.top + 40; }
            else if (step.side === 'above') { x = r.left + r.width / 2 - cw / 2; y = r.top - gap - ch; }
            else { x = r.left + r.width / 2 - cw / 2; y = r.bottom + gap; }
            if (x + cw > vw - edge) { x = vw - cw - edge; }
            if (y + ch > vh - edge) { y = vh - ch - edge; }
            call.style.left = Math.round(Math.max(edge, x)) + 'px';
            call.style.top = Math.round(Math.max(edge, y)) + 'px';
        }

        function next() { if (idx >= TOUR_STEPS.length - 1) { stop(); return; } idx += 1; paint(); }
        function back() { if (idx <= 0) { return; } idx -= 1; paint(); }

        function onKey(e) {
            if (!running) { return; }
            if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); stop(); }
            else if (e.key === 'ArrowRight' || e.key === 'Enter' || e.key === ' ') { e.preventDefault(); e.stopPropagation(); next(); }
            else if (e.key === 'ArrowLeft') { e.preventDefault(); e.stopPropagation(); back(); }
            else { e.stopPropagation(); }
        }
        var onResize = A.throttle(function () { if (running) { paint(); } }, 80);

        function start(at) {
            if (!ensure()) { return; }
            closeCurrent();
            if (A.modalOpen()) { return; }
            idx = A.clamp(Number(at) || 0, 0, TOUR_STEPS.length - 1);
            running = true;
            host.classList.add('on');
            document.body.classList.add('touring');
            document.addEventListener('keydown', onKey, true);
            window.addEventListener('resize', onResize);
            A.keys.releaseAll();
            paint();
            A.emit('tour:start', idx);
        }

        function stop() {
            if (!running) { return; }
            running = false;
            if (host) { host.classList.remove('on'); }
            document.body.classList.remove('touring');
            document.removeEventListener('keydown', onKey, true);
            window.removeEventListener('resize', onResize);
            A.store.set('hc_tour_done', true);
            A.send('hc:settings', { prefs: Object.assign({}, A.state.settings, { tourDone: true }) });
            A.emit('tour:end', idx);
        }

        return {
            start: start, stop: stop, next: next, back: back,
            isRunning: function () { return running; },
            seen: function () { return A.store.get('hc_tour_done', false) === true; }
        };
    }());

    Dialogs.tour = Tour;
    Dialogs.closeTour = Tour.stop;

    /* ==========================================================
       4. PUBLIC API
       ========================================================== */

    var BUILDERS = { settings: buildSettings, help: buildHelp };

    Dialogs.open = function (name, data) {
        var build = BUILDERS[name];
        if (!build) { return false; }
        closeCurrent();
        var spec = build(data || {});
        spec.onClose = function () { if (current && current.name === name) { current = null; } };
        spec.cls = 'dlg';
        var m = A.modal(spec);
        current = { name: name, modal: m };
        A.emit('dialog:open', name);
        return true;
    };

    Dialogs.close = closeCurrent;
    Dialogs.isOpen = function () { return current !== null; };

    /* The tour offers itself once, after the first open lands and the
       panel has drawn. */
    var offered = false;
    A.on('nui:open', function (d) {
        if (offered) { return; }
        offered = true;
        var prefs = (d && d.prefs) || A.state.settings || {};
        if (Tour.seen() || prefs.tourDone === true || (d && d.mode === 'admin')) { return; }
        setTimeout(function () { if (A.state.open && !A.modalOpen()) { Tour.start(0); } }, 900);
    });
    A.on('nui:close', function () { Tour.stop(); closeCurrent(); });

    Dialogs.init = function () { };

}(window, document));

/* ============================================================
   APEX MAPBUILDER v3, shell.js
   Global `A.Shell`: the workstation chrome.
     #topbar   wordmark · map chip · counters · actions
     #rail     tool column + option foot (snap, gizmo, camera, env)
     #status   world readout · tool hint · grid / speed / sel / fps
     #ctx      right-click menu (object + world prop)
     #palette  command palette (commands + prop catalog)
   Owns the tool-switching layer and the chrome's keyboard shortcuts.
   Builds on core.js (`A`) and on nothing else; every sibling module is
   reached through the command registry, never by direct call.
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

    /* Rail order is the product's /01…/08 numbering, never reorder.
       `key` is the shell's own letter bind (tools.js separately binds the
       digits 1-8 to the same tools); both routes end in Shell.setTool.
       `hint` is the tool's DEFAULT next physical action, in plain words. It is
       the last fallback of the status line. Lua's live hint and the phase
       rules in section 6 both come first. Never a key legend: the status line
       teaches what to DO, the shortcut table in Help lists the keys. */
    var TOOLS = [
        {
            id: 'select', label: 'Select', icon: 'cursor', key: 'V',
            hint: 'Click an object to select it. Hold SHIFT and drag to select several at once.'
        },
        {
            id: 'region', label: 'Area', icon: 'square', key: 'T',
            hint: 'Drag on the ground to mark an area, then drag inside it to move everything at once.'
        },
        {
            id: 'place', label: 'Place', icon: 'cube', key: 'B',
            hint: 'Click on the ground to drop the prop. Scroll to turn it.'
        },
        {
            id: 'array', label: 'Array', icon: 'grid', key: 'R',
            hint: 'Drag on the ground to set the direction, then press APPLY.'
        },
        {
            id: 'scatter', label: 'Scatter', icon: 'dots', key: 'F',
            hint: 'Hold the left mouse button and paint on the ground.'
        },
        {
            id: 'light', label: 'Light', icon: 'bulb', key: 'L',
            hint: 'Click where the light should go. Scroll to change how far it reaches.'
        },
        {
            id: 'prefab', label: 'Prefab', icon: 'stack', key: 'P',
            hint: 'Pick a prefab in the panel, then click on the ground to drop it.'
        },
        {
            id: 'erase', label: 'Erase', icon: 'eraser', key: 'N',
            hint: 'Click a map prop to remove it. Hold ALT to clear everything in the radius.'
        },
        {
            id: 'measure', label: 'Measure', icon: 'ruler', key: 'M',
            hint: 'Click a point on the ground, then click the next one. Press ENTER to finish.'
        }
    ];

    /* What each tool is FOR, in two sentences, plus the first thing to do with
       it. Shown once per tool as a coach callout (section 6b) the first time
       that tool is picked, and reused by the Help dialog's task guide. */
    var TOOL_COACH = {
        select: {
            text: 'Select is how you pick what you already placed. Click an object, then drag the arrows to move it or the rings to turn it.',
            first: 'Click any object in the world.'
        },
        region: {
            text: 'Area draws a box on the ground and treats everything standing in it as one block. Drag inside the box to move the whole thing, hold ALT to leave a copy behind, and scroll to turn it.',
            first: 'Drag on the ground to draw the box.'
        },
        place: {
            text: 'Place drops one prop at a time wherever you point. The prop library opens with the tool so you can choose what to drop.',
            first: 'Pick a prop in the library, then click on the ground.'
        },
        array: {
            text: 'Array repeats objects you already placed, a row of fences, a grid of chairs, a spiral of cones. It copies whatever is selected, so you select first and Array second.',
            first: 'Select an object, then drag on the ground to set the direction.'
        },
        scatter: {
            text: 'Scatter paints many props over an area at once, trees, rocks, rubbish. You give it a short list of props and it spreads them for you.',
            first: 'Add at least one prop to the list, then paint on the ground.'
        },
        light: {
            text: 'Light adds lamps you can keep editing, colour, brightness, how far they reach. Turn on Night preview to see them properly.',
            first: 'Click where the light should go.'
        },
        prefab: {
            text: 'A prefab is a group of objects saved as one piece, so you can drop the whole thing again later. Save your current selection as a prefab, or drop one you saved before.',
            first: 'Pick a prefab in the panel, then click on the ground.'
        },
        erase: {
            text: 'Erase removes props that came with the GTA map, not the ones you placed. The removal is saved with your map and re-applied every time it loads.',
            first: 'Point at a map prop and click it.'
        },
        measure: {
            text: 'Measure is a tape for checking distances before you build. Every click adds a point and the total keeps running.',
            first: 'Click a point on the ground.'
        }
    };

    var TOOL_BY_ID = {};
    TOOLS.forEach(function (t) { TOOL_BY_ID[t.id] = t; });

    /* Fallbacks. Lua's boot config carries the authoritative lists. */
    var WEATHERS = ['EXTRASUNNY', 'CLEAR', 'CLOUDS', 'OVERCAST', 'SMOG', 'FOGGY', 'RAIN',
        'THUNDER', 'CLEARING', 'NEUTRAL', 'SNOW', 'BLIZZARD', 'SNOWLIGHT', 'XMAS', 'HALLOWEEN'];

    var GRID_STEPS = [0, 0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10];

    var EXPORT_FORMATS = [
        { v: 'json', label: 'JSON' }, { v: 'lua', label: 'LUA' }, { v: 'ymap', label: 'YMAP' },
        { v: 'menyoo', label: 'MENYOO' }, { v: 'csv', label: 'CSV' }
    ];

    /* ==========================================================
       2. SMALL SHARED HELPERS
       ========================================================== */

    function counts() { return A.state.counts || {}; }
    function options() { return A.state.options || (A.state.options = {}); }
    function config() { return A.state.config || {}; }
    function mapMeta() { return A.state.map || {}; }
    function selCount() { return (A.state.selection && A.state.selection.count) || 0; }

    function opt(key, fallback) {
        var v = options()[key];
        return v === undefined || v === null ? fallback : v;
    }

    function setOpt(key, value) {
        options()[key] = value;
        A.send('mb:setOption', { key: key, value: value });
        paintFoot();
        paintStatusRight();
    }

    function gridSteps() {
        var g = config().gridSteps;
        return (g && g.length) ? g : GRID_STEPS;
    }

    function weathers() {
        var w = config().weathers;
        return (w && w.length) ? w : WEATHERS;
    }

    /* The volt bar fills toward `warn`; `max` is the spawn-refusing hard cap.
       Lua names the second step `hard` in the boot config, both spellings
       are read so the meter never silently falls back to the defaults. */
    function poolCaps() {
        var p = config().pool || {};
        return {
            warn: Number(p.warn) || 1200,
            high: Number(p.high || p.hard) || 1800,
            max: Number(p.max || p.cap) || 2200
        };
    }

    function isTyping(t) {
        if (!t) { return false; }
        return t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' ||
            t.tagName === 'SELECT' || t.isContentEditable === true;
    }

    /* The chrome never owns a feature twice: it runs the sibling module's
       registered command when there is one and only falls back to its own
       built-in when that module failed to load. */
    function runCmd(ids, fallback) {
        for (var i = 0; i < ids.length; i++) {
            if (A.commands.get(ids[i]) && A.commands.run(ids[i])) { return true; }
        }
        if (fallback) { fallback(); }
        return false;
    }

    function openDialog(name) {
        if (A.App && typeof A.App.openDialog === 'function') { return A.App.openDialog(name); }
        if (A.Dialogs && typeof A.Dialogs.open === 'function') {
            try { A.Dialogs.open(name); return true; } catch (e) { console.error('[mb2] dialog "' + name + '"', e); }
        }
        return false;
    }

    /* Shortcut of a command id, whichever module ended up owning it. */
    function keyOf(cmdId) { return A.commands.keyOf(cmdId) || ''; }

    function firstKey(ids) {
        for (var i = 0; i < ids.length; i++) {
            var k = keyOf(ids[i]);
            if (k) { return k; }
        }
        return '';
    }

    /* Translated BEFORE the shortcut is appended: once "Save this map" has
       "  CTRL+S" glued to it the result is no longer a dictionary key, and
       the tooltip layer's own lookup would find nothing. */
    function withKey(title, ids) {
        var k = firstKey(ids);
        var t = A.t(title);
        return k ? t + '  ' + k : t;
    }

    function slugify(s) {
        return String(s || '').toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '') || 'untitled';
    }

    function sep() { return A.el('span', { cls: 'tb-sep' }); }

    /* CEF blocks the async clipboard on a nui:// page; a selection copy works. */
    function copyText(text) {
        var ta = A.el('textarea', {
            cls: 'u-copybuf',
            style: { position: 'fixed', left: '-9999px', top: '0', opacity: '0' }
        });
        ta.value = text;
        document.body.appendChild(ta);
        ta.select();
        var ok = false;
        try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
        document.body.removeChild(ta);
        A.toast(ok ? 'Copied to the clipboard' : 'Copy failed, select the text manually', ok ? 'success' : 'warn');
    }

    /* Press-and-hold, used by undo/redo to reveal the history. The click
       handler asks consumedLongPress() first: target-phase listeners run in
       registration order, so a capture blocker here would fire too late. */
    function longPress(el, ms, fn) {
        var timer = null;
        function clear() { if (timer) { clearTimeout(timer); timer = null; } }
        el.addEventListener('pointerdown', function () {
            clear();
            delete el.dataset.lp;
            timer = setTimeout(function () { timer = null; el.dataset.lp = '1'; fn(); }, ms);
        });
        ['pointerup', 'pointerleave', 'pointercancel'].forEach(function (ev) {
            el.addEventListener(ev, clear);
        });
    }

    function consumedLongPress(el) {
        if (!el || !el.dataset.lp) { return false; }
        delete el.dataset.lp;
        return true;
    }

    /* ==========================================================
       3. POPOVERS (rail foot + topbar history)
       ========================================================== */

    var pop = null;

    function closePop() {
        if (!pop) { return; }
        if (pop.node.parentNode) { pop.node.parentNode.removeChild(pop.node); }
        if (pop.anchor) { pop.anchor.classList.remove('open'); }
        pop = null;
        document.body.classList.remove('pop-open');
    }

    /* Floating panel next to `anchor`; `build(body, close)` fills it.
       `align` is 'side' (rail) or 'below' (topbar). */
    function openPop(id, anchor, cls, title, build, align) {
        var reopen = pop && pop.id === id;
        closePop();
        if (reopen) { return null; }

        var host = A.$('#overlays');
        if (!host || !anchor) { return null; }

        var body = A.el('div', { cls: 'pop-body' });
        var node = A.el('div', { cls: 'pop ' + (cls || ''), attrs: { role: 'dialog' } }, [
            title ? A.el('div', { cls: 'pop-head u-mono', text: title.toUpperCase() }) : null,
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

    /* Positional styles only, everything visual belongs to shell.css. */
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

    function repaintPop() {
        if (!pop) { return; }
        A.clear(pop.body);
        pop.build(pop.body, closePop);
        placePop(pop);
    }

    function popItem(o) {
        var kids = [
            A.el('span', { cls: 'pop-i', html: A.icon(o.icon || 'chevron-right', 13) }),
            A.el('span', { cls: 'pop-l', text: o.label })
        ];
        if (o.value) { kids.push(A.el('span', { cls: 'pop-v u-mono', text: o.value })); }
        if (o.key) { kids.push(A.kbd(o.key)); }
        var node = A.el('button', {
            cls: 'pop-item' + (o.active ? ' active' : '') + (o.kind ? ' ' + o.kind : ''),
            attrs: { type: 'button' },
            title: o.title || ''
        }, kids);
        node.addEventListener('click', function () { if (o.run) { o.run(); } });
        return node;
    }

    /* ==========================================================
       4. TOPBAR
       ========================================================== */

    var mapBtn, mapNameEl, mapDot, modeSeg;
    var countEls = {}, poolFill, poolBar;
    var btnUndo, btnRedo, btnSave, saveKbd, btnPublish, btnImport, btnExport;
    var btnSettings, btnHelp, btnAsk, btnExit, histCaret;

    function counter(key, label, icon) {
        var val = A.el('span', { cls: 'tb-count-v u-mono', text: '0' });
        var node = A.el('div', { cls: 'tb-count', data: { k: key } }, [
            A.el('span', { cls: 'tb-count-i', html: A.icon(icon, 12) }),
            A.el('span', { cls: 'tb-count-l u-mono', text: label }),
            val
        ]);
        countEls[key] = { node: node, val: val };
        return node;
    }

    function buildTopbar() {
        var left = A.clear(A.$('#tb-left'));
        var center = A.clear(A.$('#tb-center'));
        var right = A.clear(A.$('#tb-right'));
        if (!left || !center || !right) { return; }

        /* ── wordmark ── the mark is a volt tile with an ink glyph (never the
           bitmap logo: it read as a stray artifact at 20px on a dark bar) */
        left.appendChild(A.el('div', { cls: 'tb-brand' }, [
            A.el('span', { cls: 'tb-mark', html: A.icon('layers', 13) }),
            A.el('span', { cls: 'tb-name u-disp', text: 'MAPBUILDER' }),
            A.el('span', { cls: 'tb-ver u-mono', text: '/ FORGE v3' })
        ]));

        /* ── map chip ── */
        mapNameEl = A.el('span', { cls: 'tb-map-name', text: 'Untitled' });
        mapDot = A.el('span', { cls: 'tb-map-dot' });
        mapBtn = A.el('button', {
            cls: 'tb-map', attrs: { type: 'button' }, title: 'Maps, open, save, duplicate, delete'
        }, [
            A.el('span', { cls: 'tb-map-i', html: A.icon('map', 13) }),
            mapNameEl,
            mapDot
        ]);
        mapBtn.addEventListener('click', openMaps);
        left.appendChild(mapBtn);

        /* ── simple / advanced ── one switch for the whole editor. It sits
           beside the map chip because it describes the workspace, not the
           tool: SIMPLE keeps the right panel to the controls a job needs,
           ADVANCED shows every one of them. Nothing is removed either way, core.js hides by a body class, so no panel is rebuilt and no
           half-finished edit is lost when it flips. */
        modeSeg = A.seg({
            cls: 'tb-mode',
            options: [
                { v: 'simple', label: 'SIMPLE', title: 'Only the controls a job needs' },
                { v: 'advanced', label: 'ADVANCED', title: 'Every control this editor has' }
            ],
            value: curMode(),
            onChange: function (v) { chooseMode(v); }
        });
        modeSeg.title = 'Simple keeps the right panel to the essentials, advanced shows every control.';
        left.appendChild(modeSeg);

        /* ── counters + pool bar ── */
        var row = A.el('div', { cls: 'tb-counts' }, [
            counter('objects', 'OBJ', 'cube'),
            counter('lights', 'LGT', 'bulb'),
            counter('hides', 'RMV', 'eraser')
        ]);
        poolFill = A.el('i', { cls: 'tb-pool-fill' });
        poolBar = A.el('div', { cls: 'tb-pool' }, [poolFill]);
        center.appendChild(A.el('div', { cls: 'tb-meter' }, [row, poolBar]));

        /* ── history cluster ── */
        histCaret = A.el('button', {
            cls: 'tb-caret', attrs: { type: 'button', 'aria-label': 'History' },
            title: 'History, jump to any state', html: A.icon('chevron-down', 11)
        });
        btnUndo = A.btn({
            icon: 'undo', kind: 'quiet', cls: 'tb-b',
            onClick: function () { if (!consumedLongPress(btnUndo)) { sendHistory('undo'); } }
        });
        btnRedo = A.btn({
            icon: 'redo', kind: 'quiet', cls: 'tb-b',
            onClick: function () { if (!consumedLongPress(btnRedo)) { sendHistory('redo'); } }
        });
        histCaret.addEventListener('click', function (e) { e.stopPropagation(); openHistoryPop(histCaret); });
        longPress(btnUndo, 380, function () { openHistoryPop(histCaret); });
        longPress(btnRedo, 380, function () { openHistoryPop(histCaret); });

        right.appendChild(A.el('div', { cls: 'tb-hist' }, [btnUndo, btnRedo, histCaret]));
        right.appendChild(sep());

        /* ── utilities ── */
        btnImport = A.btn({ icon: 'upload', kind: 'quiet', cls: 'tb-b', onClick: importMap });
        btnExport = A.btn({ icon: 'download', kind: 'quiet', cls: 'tb-b', onClick: exportMap });
        btnSettings = A.btn({ icon: 'gear', kind: 'quiet', cls: 'tb-b', onClick: openSettings });
        btnHelp = A.btn({ icon: 'help', kind: 'quiet', cls: 'tb-b', onClick: openHelp });
        right.appendChild(btnImport);
        right.appendChild(btnExport);
        right.appendChild(btnSettings);
        right.appendChild(btnHelp);
        /* ⚠ Built ALWAYS, shown conditionally.
           The chrome is built before the `boot` message lands, so testing
           A.state.config here meant the button was never created at all.
           It exists from the start and paintTopbar decides whether it is
           on screen once the config has actually arrived. */
        btnAsk = A.btn({
            icon: 'wand', kind: 'quiet', cls: 'tb-b tb-ask',
            onClick: function () { Shell.openAsk(); }
        });
        btnAsk.classList.add('u-hidden');
        right.appendChild(btnAsk);
        right.appendChild(sep());

        /* ── primary actions, parked at the far end: PUBLISH · SAVE · X ── */
        saveKbd = A.el('span', { cls: 'tb-save-k' });
        btnSave = A.btn({ label: 'SAVE', icon: 'save', kind: 'primary', cls: 'tb-save', onClick: saveMap });
        btnSave.appendChild(saveKbd);
        btnPublish = A.btn({ icon: 'zap', label: 'PUBLISH', kind: 'ghost', cls: 'tb-b tb-pub', onClick: publishMap });
        right.appendChild(btnPublish);
        right.appendChild(btnSave);
        right.appendChild(sep());

        btnExit = A.btn({ icon: 'x', kind: 'danger', cls: 'tb-b tb-exit', title: 'Exit the editor', onClick: exitEditor });
        right.appendChild(btnExit);

        syncKeycaps();
    }

    /* Sibling modules register their commands after the shell has built, so
       every keycap and tooltip in the chrome is refreshed, not baked in. */
    function syncKeycaps() {
        if (!btnSave) { return; }
        var saveKey = firstKey(['map.save']);
        A.clear(saveKbd);
        if (saveKey) { saveKbd.appendChild(A.kbd(saveKey)); }

        btnSave.title = withKey('Save this map', ['map.save']);
        btnUndo.title = withKey('Undo, hold for the history', ['edit.undo']);
        btnRedo.title = withKey('Redo, hold for the history', ['edit.redo']);
        btnPublish.title = withKey('Publish as a standalone resource', ['dlg.publish', 'map.publish']);
        btnImport.title = withKey('Import. JSON, Menyoo XML, YMAP XML', ['dlg.io', 'map.import']);
        btnExport.title = withKey('Export the map', ['dlg.io', 'map.export']);
        btnSettings.title = withKey('Settings, keys, editor, theme', ['dlg.settings', 'app.settings']);
        btnHelp.title = withKey('Help & shortcuts', ['dlg.help', 'app.help']);
        if (btnAsk) { btnAsk.title = withKey('Ask the assistant, how to, prop ideas, why something is not working', ['dlg.ask']); }
        if (mapBtn) { mapBtn.title = withKey('Maps, open, save, duplicate, delete', ['dlg.maps', 'map.browse']); }
        paintRailKeys();
        paintTabKeys();
        paintFoot();
    }

    function paintTopbar() {
        var c = counts(), m = mapMeta(), caps = poolCaps();

        /* The wand and the ASK tab appear together, and only once the boot
           payload has said an assistant is configured. The key never
           travels; only whether there is one. */
        var aiOn = !!(A.state.config && A.state.config.ai && A.state.config.ai.enabled);
        if (btnAsk) { btnAsk.classList.toggle('u-hidden', !aiOn); }
        var askTab = tabsHost && A.$('.mbx-tab[data-v="ask"]', tabsHost);
        if (askTab) { askTab.classList.toggle('u-hidden', !aiOn); }
        paintRailAsk();

        if (countEls.objects) { countEls.objects.val.textContent = A.fmt.int(c.objects || 0); }
        if (countEls.lights) { countEls.lights.val.textContent = A.fmt.int(c.lights || 0); }
        if (countEls.hides) { countEls.hides.val.textContent = A.fmt.int(c.hides || 0); }

        var level = Number(c.poolWarn) || 0;
        /* The meter tracks the SHARED object budget, placed objects plus every
           live preview ghost, because that is what poolWarn is graded on. Filling
           it from counts.objects alone made it turn red while reading half empty
           during a big scatter or array preview. */
        var used = (c.pool !== undefined) ? Number(c.pool) || 0 : (c.objects || 0);
        if (poolFill) {
            poolFill.style.width = (A.clamp(used / Math.max(1, caps.warn), 0, 1) * 100) + '%';
        }
        if (poolBar) {
            poolBar.classList.toggle('warn', level === 1);
            poolBar.classList.toggle('hot', level >= 2);
            var ghosts = used - (c.objects || 0);
            poolBar.title = A.fmt.int(used) + ' of ' + A.fmt.int(caps.warn) +
                ' objects before the pool warning · hard cap ' + A.fmt.int(caps.max) +
                (ghosts > 0 ? ' · ' + A.fmt.int(ghosts) + ' of them preview ghosts' : '');
        }
        if (countEls.objects) {
            countEls.objects.node.classList.toggle('warn', level === 1);
            countEls.objects.node.classList.toggle('hot', level >= 2);
        }

        if (mapNameEl) { mapNameEl.textContent = m.name || 'Untitled'; }
        if (mapBtn) { mapBtn.classList.toggle('dirty', m.dirty === true); }
        if (mapDot) { mapDot.title = m.dirty ? 'Unsaved changes' : 'Saved'; }

        /* Every topbar action stays ACTIVE by default (pedido do Gonçalo,
           25 jul 2026): an empty scene used to grey out SAVE / PUBLISH /
           EXPORT and an empty history greyed undo/redo, which read as a
           broken toolbar. Each action already copes with an empty state on
           its own (the dialogs explain themselves, undo/redo are no-ops),
           so the buttons never need to be disabled. setDisabled(false)
           still runs to clear any state a previous session's build left. */
        if (btnUndo) { btnUndo.setDisabled(false); }
        if (btnRedo) { btnRedo.setDisabled(false); }
        if (btnSave) { btnSave.setDisabled(false); }
        if (btnPublish) { btnPublish.setDisabled(false); }
        if (btnExport) { btnExport.setDisabled(false); }
    }

    /* core.js owns the mode; the chrome only reads it and asks for changes.
       Read through a guard so a stale cached core.js leaves the chrome intact
       instead of throwing halfway through building the topbar. */
    function curMode() {
        return (typeof A.mode === 'function' && A.mode() === 'advanced') ? 'advanced' : 'simple';
    }

    /* Files a control under ADVANCED. Same guard: an older core simply shows
       everything rather than losing a rail button to a missing helper. */
    function adv(node) {
        return (typeof A.adv === 'function') ? (A.adv(node) || node) : node;
    }

    /* The switch and the palette command are the same action, so they say the
       same thing. The toast names what changed, because what changed is in a
       panel the builder may not be looking at. */
    function chooseMode(v) {
        if (typeof A.setMode !== 'function') { return; }
        A.setMode(v);
        A.toast(curMode() === 'simple'
            ? 'Simple mode, the panel keeps the controls a job needs'
            : 'Advanced mode, every control is shown', 'info');
    }

    function paintMode() {
        if (modeSeg && modeSeg.setValue) { modeSeg.setValue(curMode(), true); }
    }

    /* ── history dropdown ── */

    function openHistoryPop(anchor) {
        if (!anchor) { return; }
        A.send('mb:history', { op: 'list' });
        openPop('history', anchor, 'pop-history', 'History', function (body, close) {
            var h = A.state.history || { list: [], index: 0 };
            var list = h.list || [];
            if (!list.length) {
                body.appendChild(A.el('div', { cls: 'pop-empty u-mono', text: 'NOTHING TO UNDO YET' }));
                return;
            }
            /* newest first, the way a builder reads their own session */
            for (var i = list.length - 1; i >= 0; i--) {
                (function (entry) {
                    var idx = Number(entry.i);
                    body.appendChild(popItem({
                        icon: idx <= h.index ? 'check' : 'history',
                        label: entry.label || 'Step',
                        value: idx === h.index ? 'NOW' : '',
                        active: idx === h.index,
                        run: function () { A.send('mb:history', { op: 'jump', index: idx }); close(); }
                    }));
                }(list[i]));
            }
        }, 'below');
    }

    /* ==========================================================
       5. RAIL
       ========================================================== */

    var railBtns = {}, footEls = {};

    function buildRail() {
        var host = A.clear(A.$('#rail-tools'));
        var foot = A.clear(A.$('#rail-foot'));
        if (!host || !foot) { return; }

        railBtns = {};
        TOOLS.forEach(function (t, i) {
            var b = A.el('button', {
                cls: 'rail-b', attrs: { type: 'button', 'data-tool': t.id }
            }, [
                A.el('span', { cls: 'rail-i', html: A.icon(t.icon, 18) }),
                A.el('span', { cls: 'rail-t' })
            ]);
            b.addEventListener('click', function () { chooseTool(t.id); });
            railBtns[t.id] = b;
            host.appendChild(b);
        });

        footEls = {};
        function add(key, node) { footEls[key] = node; foot.appendChild(node); return node; }

        foot.appendChild(A.el('div', { cls: 'rail-sep' }));
        add('grid', footBtn('grid', 'grid', 'Grid snap', function (b) { openGridPop(b); }, true));
        add('surface', footBtn('surface', 'arrow-down',
            'Surface snap, drop placements onto whatever is under the cursor', function () {
                setOpt('snapSurface', !opt('snapSurface', true));
            }));
        /* Magnet and the transform space are power tools, not first steps:
           SIMPLE leaves them out of the rail and the command palette still
           reaches both (view.magnet, view.space). */
        adv(add('magnet', footBtn('magnet', 'magnet',
            'Magnet, snap bounding-box faces while dragging the gizmo', function () {
                setOpt('magnet', !opt('magnet', false));
            })));
        add('gizmo', footBtn('gizmo', 'drag', 'Gizmo mode, move / rotate', function () {
            setOpt('gizmoMode', opt('gizmoMode', 'move') === 'move' ? 'rotate' : 'move');
        }, true));
        adv(add('space', footBtn('space', 'globe', 'Transform space, world / local', function () {
            setOpt('gizmoSpace', opt('gizmoSpace', 'world') === 'world' ? 'local' : 'world');
        }, true)));

        foot.appendChild(A.el('div', { cls: 'rail-sep' }));
        /* Next to the camera because that is what it is: a way of moving, not
           a way of editing. It is an ENTRANCE only, and deliberately so: once
           fly mode is on there is no pointer left to click it with, which is
           why the on-screen tag names Z and ESC as the way back. It still
           paints as pressed, so the rail agrees with what the screen is
           doing rather than looking untouched. */
        add('fly', footBtn('fly', 'wind',
            'Fly mode, steer with the mouse without holding a button  ·  Z',
            function () { if (A.setFly) { A.setFly(!(A.flying && A.flying())); } }));
        add('camera', footBtn('camera', 'camera', 'Camera, focus, top view, bookmarks', function (b) { openCameraPop(b); }));
        add('env', footBtn('env', 'sun', 'Time, weather & night preview', function (b) { openEnvPop(b); }));
        /* The assistant belongs in the rail, not only in the top bar: the rail
           is where you already are while building, and the top bar is where
           you go to finish. It sits in the foot rather than among the TOOLS
           because it is not a tool, it does not take the cursor. */
        add('ask', footBtn('ask', 'wand',
            'Ask the assistant, how to do it, prop ideas, why something is not working',
            function () { Shell.toggleAsk(); }));
        add('panel', footBtn('panel', 'chevron-right', 'Collapse the right panel', togglePanel));

        paintRail();
        paintRailKeys();
        paintFoot();
    }

    function footBtn(id, icon, title, run, withValue) {
        var ico = A.el('span', { cls: 'rail-o-i', html: A.icon(icon, 16) });
        var val = withValue ? A.el('span', { cls: 'rail-o-v u-mono', text: '' }) : null;
        var node = A.el('button', {
            cls: 'rail-o', attrs: { type: 'button', 'data-o': id }, title: title
        }, [ico, val]);
        node.icoEl = ico;
        node.valEl = val;
        node.baseTitle = title;
        node.addEventListener('click', function () { run(node); });
        return node;
    }

    function setFootIcon(node, name) {
        if (node && node.icoEl) { node.icoEl.innerHTML = A.icon(name, 16); }
    }

    /* The place tool is useless without a model: the first press arms it and
       opens the library, a second press toggles the drawer back. */
    function placeHasModel() {
        var t = A.state.toolData;
        return !!(t && t.tool === 'place' && t.data && t.data.model);
    }

    function chooseTool(id) {
        if (id === 'place') {
            var onPlace = (A.state.tool || 'select') === 'place';
            if (onPlace && A.Library && typeof A.Library.toggle === 'function') { A.Library.toggle(); return; }
            if (!onPlace && !placeHasModel() && A.Library && typeof A.Library.open === 'function') {
                A.Library.open('place');
            }
        }
        Shell.setTool(id);
    }

    function paintRail() {
        var cur = A.state.tool || 'select';
        Object.keys(railBtns).forEach(function (id) {
            railBtns[id].classList.toggle('active', id === cur);
        });
    }

    function paintRailKeys() {
        TOOLS.forEach(function (t) {
            var b = railBtns[t.id];
            if (!b) { return; }
            var tip = A.$('.rail-t', b);
            if (!tip) { return; }
            var letter = A.keys.get('tool.' + t.id) || t.key;
            var digit = keyOf('tool.' + t.id);
            A.clear(tip);
            tip.appendChild(A.el('span', { cls: 'rail-t-l', text: t.label }));
            tip.appendChild(A.kbd(letter));
            if (digit && digit !== letter) { tip.appendChild(A.kbd(digit)); }
            /* ⚠ NO title on a rail tool, and strip the data-tip the tooltip
               layer may have captured from an earlier paint. These tiles have
               their own hover flyout (.rail-t) carrying the label and the
               keycaps; a title on top of that made TWO help bubbles fight
               over one button. aria-label keeps the name for screen readers
               without feeding the tooltip layer, which only reads
               [title] / [data-tip]. */
            b.removeAttribute('title');
            b.removeAttribute('data-tip');
            b.setAttribute('aria-label',
                A.t(t.label) + '  ' + letter + (digit && digit !== letter ? ' / ' + digit : ''));
        });
    }

    function paintFoot() {
        var g = Number(opt('grid', 0)) || 0;
        if (footEls.grid) {
            footEls.grid.classList.toggle('on', g > 0);
            if (footEls.grid.valEl) { footEls.grid.valEl.textContent = g > 0 ? A.fmt.num(g, 2) : 'OFF'; }
        }
        if (footEls.surface) { footEls.surface.classList.toggle('on', opt('snapSurface', true) === true); }
        if (footEls.magnet) { footEls.magnet.classList.toggle('on', opt('magnet', false) === true); }

        var mode = opt('gizmoMode', 'move');
        if (footEls.gizmo) {
            setFootIcon(footEls.gizmo, mode === 'rotate' ? 'refresh' : 'drag');
            footEls.gizmo.classList.toggle('on', mode === 'rotate');
            footEls.gizmo.title = withKey('Gizmo mode, move / rotate', ['view.gizmo']);
            if (footEls.gizmo.valEl) { footEls.gizmo.valEl.textContent = mode === 'rotate' ? 'ROT' : 'MOV'; }
        }
        var space = opt('gizmoSpace', 'world');
        if (footEls.space) {
            setFootIcon(footEls.space, space === 'local' ? 'box' : 'globe');
            footEls.space.classList.toggle('on', space === 'local');
            if (footEls.space.valEl) { footEls.space.valEl.textContent = space === 'local' ? 'LCL' : 'WLD'; }
        }
        if (footEls.env) {
            footEls.env.classList.toggle('on', isNight());
            setFootIcon(footEls.env, isNight() ? 'moon' : 'sun');
        }
        if (footEls.fly) {
            footEls.fly.classList.toggle('on', !!(A.flying && A.flying()));
            footEls.fly.title = withKey(
                'Fly mode, steer with the mouse without holding a button', ['view.fly']);
        }
        if (footEls.panel) {
            var off = document.body.classList.contains('panel-off');
            setFootIcon(footEls.panel, off ? 'chevron-left' : 'chevron-right');
            /* the two panel keys are taught together, where a builder looks
               for them: TAB puts the column away, SHIFT+TAB walks its pages */
            footEls.panel.title = withKey((off ? 'Show' : 'Collapse') + ' the right panel', ['view.panel']) +
                (tabsSupported() && curMode() === 'advanced'
                    ? '  ·  ' + cycleKey() + ' switches tab' : '');
        }
    }

    /* ── grid popover ── */

    function openGridPop(anchor) {
        openPop('grid', anchor, 'pop-grid', 'Grid snap', function (body, close) {
            var cur = Number(opt('grid', 0)) || 0;
            gridSteps().forEach(function (v) {
                var n = Number(v) || 0;
                body.appendChild(popItem({
                    icon: n > 0 ? 'grid' : 'x',
                    label: n > 0 ? A.fmt.num(n, 2) + ' m' : 'Off, free placement',
                    active: Math.abs(n - cur) < 0.0001,
                    run: function () { setOpt('grid', n); close(); }
                }));
            });
            body.appendChild(A.el('div', { cls: 'pop-sep' }));
            /* The step list above is the whole of grid snap for most people.
               What follows tunes it, so it belongs to ADVANCED. */
            body.appendChild(A.row('Snap rotation', A.toggle({
                value: opt('snapAngle', true) === true,
                onChange: function (v) { setOpt('snapAngle', v); }
            })));
            body.appendChild(A.row('Grid origin', A.seg({
                options: [{ v: 'world', label: 'WORLD' }, { v: 'selection', label: 'SEL' }],
                value: opt('gridOrigin', 'world'),
                onChange: function (v) { setOpt('gridOrigin', v); }
            }), null, true));
            body.appendChild(A.row('Angle step', A.num({
                value: Number(opt('angleStep', 15)) || 15,
                min: 1, max: 180, step: 1, dp: 0, unit: '°',
                /* a scrub fires per pixel, only the settled value goes to Lua */
                onChange: function (v, live) { if (!live) { setOpt('angleStep', v); } },
                onCommit: function (v) { setOpt('angleStep', v); }
            }), null, true));
            body.appendChild(A.row('Show world grid', A.toggle({
                value: opt('showGrid', false) === true,
                onChange: function (v) { setOpt('showGrid', v); }
            }), null, true));
        });
    }

    /* ── camera popover ── */

    var bookmarkMode = 'go';

    function openCameraPop(anchor) {
        openPop('camera', anchor, 'pop-camera', 'Camera', function (body, close) {
            body.appendChild(popItem({
                icon: 'focus', label: 'Focus selection', key: A.keys.get('view.focusKey'),
                run: function () { focusSelection(); close(); }
            }));
            body.appendChild(popItem({
                icon: 'grid', label: 'Top-down view', key: keyOf('view.top'),
                run: function () { A.send('mb:camera', { op: 'top' }); close(); }
            }));
            body.appendChild(popItem({
                icon: 'pin', label: 'Go to waypoint',
                run: function () { A.send('mb:camera', { op: 'waypoint' }); close(); }
            }));
            body.appendChild(popItem({
                icon: 'crosshair', label: 'Go to coordinates…',
                run: function () { close(); gotoCoords(); }
            }));

            body.appendChild(A.el('div', { cls: 'pop-sep' }));
            body.appendChild(A.el('div', { cls: 'pop-lab u-mono' }, [
                A.el('span', { text: 'BOOKMARKS' }),
                A.seg({
                    cls: 'pop-seg',
                    options: [{ v: 'go', label: 'GO' }, { v: 'set', label: 'SET' }],
                    value: bookmarkMode,
                    onChange: function (v) { bookmarkMode = v; }
                })
            ]));

            var cells = A.el('div', { cls: 'pop-marks' });
            for (var i = 1; i <= 9; i++) {
                (function (slot) {
                    var b = A.el('button', {
                        cls: 'pop-mark u-mono', attrs: { type: 'button' }, text: String(slot),
                        title: 'Slot ' + slot + '. ALT+' + slot + ' to fly there, CTRL+' + slot + ' to store this view'
                    });
                    b.addEventListener('click', function (e) {
                        var set = bookmarkMode === 'set' || e.ctrlKey;
                        A.send('mb:camera', { op: set ? 'bookmarkSet' : 'bookmarkGo', slot: slot });
                        if (set) { A.toast('Bookmark ' + slot + ' set', 'success'); }
                        close();
                    });
                    cells.appendChild(b);
                }(i));
            }
            body.appendChild(cells);

            body.appendChild(A.el('div', { cls: 'pop-sep' }));
            body.appendChild(A.row('Fly speed', A.num({
                value: Number(opt('camSpeed', config().camSpeed || 8)) || 8,
                min: 0.25, max: 140, step: 0.25, dp: 2, unit: 'm/s',
                onChange: function (v, live) { if (!live) { setOpt('camSpeed', v); } },
                onCommit: function (v) { setOpt('camSpeed', v); }
            }), 'wheel over the world'));
        });
    }

    function focusSelection() {
        runCmd(['sel.focus', 'view.focus'], function () { A.send('mb:camera', { op: 'focus' }); });
    }

    function gotoCoords() {
        A.prompt('Go to coordinates', 'x y z', '').then(function (txt) {
            if (!txt) { return; }
            var p = String(txt).split(/[\s,]+/).map(parseFloat).filter(function (n) { return isFinite(n); });
            if (p.length < 2) { A.toast('Give at least X and Y.', 'warn'); return; }
            A.send('mb:camera', { op: 'goto', x: p[0], y: p[1], z: p.length > 2 ? p[2] : 60 });
        });
    }

    /* ── environment popover ── */

    var nightLocal = false;

    /* Dragging the clock would otherwise fire one fetch per pixel. */
    var sendEnv = A.throttle(function (p) { A.send('mb:env', p); }, 90);

    function isNight() {
        if (A.App && typeof A.App.isNight === 'function') { return A.App.isNight(); }
        return nightLocal;
    }

    function toggleNight() {
        var on = !isNight();
        if (A.App && typeof A.App.nightPreview === 'function') {
            A.App.nightPreview(on);
        } else {
            nightLocal = on;
            A.send('mb:env', { preview: on });
            A.emit('night', on);
        }
        paintFoot();
        A.toast(on ? 'Night preview on, the light rig reads true' : 'World time restored', 'info');
    }

    function openEnvPop(anchor) {
        openPop('env', anchor, 'pop-env', 'Time & weather', function (body) {
            var env = A.state.env || { hour: 12, minute: 0, weather: 'CLEAR', frozen: false };
            var hour = Number(env.hour) || 0, minute = Number(env.minute) || 0;

            var clock = A.el('span', { cls: 'pop-clock u-disp', text: A.fmt.time(hour, minute) });
            body.appendChild(A.el('div', { cls: 'pop-lab u-mono' }, [A.el('span', { text: 'CLOCK' }), clock]));

            function pushClock() {
                clock.textContent = A.fmt.time(hour, minute);
                sendEnv({ hour: Math.round(hour), minute: Math.round(minute) });
            }
            body.appendChild(A.slider({
                label: 'Hour', value: hour, min: 0, max: 23, step: 1, dp: 0,
                onInput: function (v) { hour = v; pushClock(); }
            }));
            body.appendChild(A.slider({
                label: 'Minute', value: minute, min: 0, max: 59, step: 1, dp: 0,
                onInput: function (v) { minute = v; pushClock(); }
            }));

            body.appendChild(A.row('Freeze clock', A.toggle({
                value: env.frozen === true,
                onChange: function (v) { A.send('mb:env', { freeze: v }); }
            })));

            body.appendChild(A.el('div', { cls: 'pop-sep' }));
            body.appendChild(A.el('div', { cls: 'pop-lab u-mono' }, [A.el('span', { text: 'WEATHER' })]));
            var wrap = A.el('div', { cls: 'pop-weathers' });
            weathers().forEach(function (w) {
                var b = A.el('button', {
                    cls: 'pop-weather u-mono' + (w === env.weather ? ' active' : ''),
                    attrs: { type: 'button' }, text: w
                });
                b.addEventListener('click', function () {
                    A.send('mb:env', { weather: w });
                    A.$$('.pop-weather', wrap).forEach(function (o) { o.classList.toggle('active', o === b); });
                });
                wrap.appendChild(b);
            });
            body.appendChild(wrap);

            body.appendChild(A.el('div', { cls: 'pop-sep' }));
            body.appendChild(popItem({
                icon: isNight() ? 'sun' : 'moon',
                label: isNight() ? 'Restore the world' : 'Night preview',
                key: firstKey(['env.night', 'light.nightPreview']),
                active: isNight(),
                run: function () { toggleNight(); repaintPop(); }
            }));
        });
    }

    /* ==========================================================
       5b. RIGHT PANEL TABS  (ADVANCED only)
       The right column holds three different things, the active tool's
       controls, the selection, the scene. In SIMPLE there are few enough of
       them to read as one short scroll, which is what it stays. In ADVANCED
       the same column would be thirty controls and a dozen headings stacked
       in 344px, and no amount of spacing fixes a list that long.

       So ADVANCED shows exactly ONE of the three at a time, behind a flat
       mono strip with the volt seam under the active tab. Nothing is removed
       and nothing moves: the same control lives in the same place in both
       modes, it is only the page it sits on that can now be put away.

       The pages are the three sections index.html already ships, so no panel
       module has to know this strip exists:
         TOOL   -> #panel-tool    OBJECT -> #panel-sel    SCENE -> #panel-scene
       ========================================================== */

    var PANEL_PAGES = [
        { id: 'tool', label: 'TOOL', what: 'The controls of the tool you are using' },
        { id: 'object', label: 'OBJECT', what: 'Everything about what you have selected' },
        { id: 'scene', label: 'SCENE', what: 'Layers, the object list, lights and removed props' },
        { id: 'ask', label: 'ASK', what: 'The assistant: how to do it, prop ideas, why something is not working' }
    ];

    /* One scroller per page, never one for the whole column: a long tool must
       not be able to push the strip off the top of the screen. The rules are
       injected after every <link> so the strip is correct whatever the CSS
       build is, and every one of them hangs off `#panel[data-tab]`, which only
       exists while the tabs are up. SIMPLE is byte-for-byte untouched. */
    var TABS_CSS = [
        '#panel[data-tab]{overflow-y:hidden}',
        '#panel[data-tab] > .panel-tabs{flex:0 0 auto}',
        '#panel[data-tab] > section{display:none;flex:0 0 auto;border-top:0}',
        /* the 3px canvas band between stacked sections has nothing to
           separate once a single page is on screen */
        '#panel[data-tab] > section + section::before{display:none}',
        '#panel[data-tab="tool"] > #panel-tool,',
        '#panel[data-tab="object"] > #panel-sel,',
        '#panel[data-tab="scene"] > #panel-scene{',
        'display:block;flex:1 1 auto;min-height:0;overflow-x:hidden;overflow-y:auto;',
        'overscroll-behavior:contain;scrollbar-width:thin;',
        'scrollbar-color:var(--line-3) transparent}',
        /* ASK owns its own scroller (the transcript) and must fill the
           column instead of scrolling as one block, so it is flex, not
           block, and never scrolls at the section level. */
        '#panel[data-tab="ask"] > #panel-ask{display:flex;flex:1 1 auto;min-height:0;',
        'overflow:hidden}',

        /* ⚠ SIMPLE gets the assistant too, WITHOUT being switched to
           ADVANCED. Forcing the density mode to reach a panel is a bad
           trade: someone who wants to ask a question has not asked for
           every advanced control in the product to appear as well. SIMPLE
           has no tab strip, so `body.ask-open` stands in for one, showing
           the assistant and standing the other sections down. */
        '#panel:not([data-tab]) > #panel-ask{display:none}',
        'body.ask-open #panel:not([data-tab]){overflow-y:hidden}',
        'body.ask-open #panel:not([data-tab]) > section:not(#panel-ask){display:none}',
        'body.ask-open #panel:not([data-tab]) > #panel-ask{display:flex;flex:1 1 auto;',
        'min-height:0;overflow:hidden}',
        '#panel[data-tab] > section::-webkit-scrollbar{width:6px}',
        '#panel[data-tab] > section::-webkit-scrollbar-thumb{background:var(--line-3);',
        'border:2px solid transparent;background-clip:padding-box}',
        '#panel[data-tab] > section::-webkit-scrollbar-thumb:hover{background:var(--brand-a40);',
        'background-clip:padding-box}'
    ].join('');

    (function injectTabsCss() {
        if (document.getElementById('mb2-shell-tabs-css')) { return; }
        var host = document.head || document.documentElement;
        if (!host) { return; }
        var tag = document.createElement('style');
        tag.id = 'mb2-shell-tabs-css';
        tag.textContent = TABS_CSS;
        host.appendChild(tag);
    }());

    var tabsHost = null, tabsStrip = null, tabsMode = '';
    /* Once per session, never twice, a tab that jumps on every click in the
       world is worse than the wall of controls it replaced. */
    var objectAutoShown = false;

    function tabsSupported() {
        return typeof A.tabs === 'function' &&
            typeof A.panelTab === 'function' &&
            typeof A.setPanelTab === 'function';
    }

    function cycleKey() { return keyOf('view.panelTab') || 'SHIFT+TAB'; }

    function tabTitle(p) { return p.what + '  ·  ' + cycleKey() + ' cycles the tabs'; }

    /* The shortcut is rebindable, so the tooltip is refreshed with every other
       keycap in the chrome rather than baked in when the strip is built. */
    function paintTabKeys() {
        if (!tabsHost) { return; }
        PANEL_PAGES.forEach(function (p) {
            var b = A.$('.mbx-tab[data-v="' + p.id + '"]', tabsHost);
            if (b) { b.title = tabTitle(p); }
        });
    }

    function buildPanelTabs() {
        var mode = curMode();
        tabsStrip = A.tabs({
            key: 'panel-' + mode,
            value: A.panelTab(),
            items: PANEL_PAGES.map(function (p) {
                return { id: p.id, label: p.label, title: tabTitle(p) };
            }),
            onChange: function (v) { A.setPanelTab(v); }
        });
        tabsHost = A.el('div', { cls: 'panel-tabs' }, [tabsStrip]);
        tabsMode = mode;
    }

    function dropPanelTabs() {
        if (tabsHost && tabsHost.parentNode) { tabsHost.parentNode.removeChild(tabsHost); }
        tabsHost = null;
        tabsStrip = null;
        tabsMode = '';
    }

    function paintPanelTabs() {
        var panel = A.$('#panel');
        if (!panel) { return; }
        if (!tabsSupported() || curMode() !== 'advanced') {
            dropPanelTabs();
            panel.removeAttribute('data-tab');
            return;
        }
        /* the choice is kept per mode, so the strip is rebuilt when the mode
           flips rather than carrying the other mode's memory across */
        if (!tabsHost || tabsMode !== curMode()) { dropPanelTabs(); buildPanelTabs(); }
        if (tabsHost.parentNode !== panel) { panel.insertBefore(tabsHost, panel.firstChild); }
        var cur = A.panelTab();
        if (tabsStrip) { tabsStrip.setValue(cur, true); }
        panel.dataset.tab = cur;
    }

    /* Reaching a page always shows it: cycling with the panel collapsed would
       otherwise change something nobody can see. */
    function showPanelTab(id) {
        if (!tabsSupported()) { return; }
        if (document.body.classList.contains('panel-off')) { togglePanel(); }
        A.setPanelTab(id);
    }

    function cyclePanelTab(dir) {
        if (!tabsSupported()) { return; }
        var ids = A.panelTabs();
        var i = ids.indexOf(A.panelTab());
        if (i < 0) { i = 0; }
        showPanelTab(ids[(i + (dir || 1) + ids.length) % ids.length]);
    }

    /* Picking a tool is a request to see that tool's controls. This is the one
       automatic tab move besides the first selection, and it only ever follows
       a deliberate act by the builder. */
    function showToolTab() {
        if (!tabsSupported() || curMode() !== 'advanced') { return; }
        if (A.panelTab() === 'tool') { return; }
        A.setPanelTab('tool');
    }

    /* The one-shot is spent only when there is a strip to move, so a builder
       who works in SIMPLE first still gets the introduction the first time
       they select something with the tabs up. */
    function maybeShowObjectTab() {
        if (objectAutoShown || selCount() <= 0) { return; }
        if (!tabsSupported() || curMode() !== 'advanced') { return; }
        objectAutoShown = true;
        if (A.panelTab() === 'object') { return; }
        A.setPanelTab('object');
    }

    /* ==========================================================
       6. STATUS BAR
       ========================================================== */

    var stCoord = {}, stDist, stMat, stModel, stHint, stTool;
    var stGrid, stSpeed, stSel, stFps;

    function statItem(cls, label, icon) {
        var val = A.el('span', { cls: 'st-v u-mono', text: ', ' });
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
            var v = A.el('span', { cls: 'st-v u-mono', text: '0.000' });
            stCoord[axis] = v;
            coords.appendChild(A.el('div', { cls: 'st-axis st-axis-' + axis }, [
                A.el('span', { cls: 'st-k u-mono', text: axis.toUpperCase() }), v
            ]));
        });
        left.appendChild(coords);

        stDist = statItem('st-dist', 'DIST', 'ruler');
        stMat = statItem('st-mat', 'SURF', 'layers');
        stModel = statItem('st-model', '', 'cube');
        left.appendChild(stDist);
        left.appendChild(stMat);
        left.appendChild(stModel);

        /* The teaching line. Deliberately the loudest thing on the bar: full
           text brightness, one step up in size, a volt seam down its left
           edge. Everything else on the status bar is a readout, this is the
           only part that tells the builder what to do next, so it wins. */
        stTool = A.el('span', { cls: 'st-tool u-mono', text: 'SELECT' });
        stHint = A.el('span', {
            cls: 'st-hint-t',
            text: TOOLS[0].hint,
            style: {
                fontFamily: 'var(--font)', fontSize: '12px', fontWeight: '500',
                lineHeight: '1.35', color: 'var(--text-1)',
                letterSpacing: '0', textTransform: 'none'
            }
        });
        center.appendChild(A.el('div', {
            cls: 'st-hint',
            style: {
                padding: '2px 10px', boxShadow: 'inset 2px 0 0 var(--brand)',
                background: 'var(--surface-2)', borderRadius: 'var(--r-1)', maxWidth: '100%'
            }
        }, [stTool, stHint]));

        stGrid = statItem('st-grid', 'GRID', 'grid');
        stSpeed = statItem('st-speed', 'SPD', 'camera');
        stSel = statItem('st-sel', 'SEL', 'cursor');
        stFps = statItem('st-fps', 'FPS', 'zap');
        right.appendChild(stGrid);
        right.appendChild(stSpeed);
        right.appendChild(stSel);
        right.appendChild(stFps);

        paintStatusRight();
    }

    function paintCursor(d) {
        if (!stCoord.x) { return; }
        var valid = d && d.valid === true;
        stCoord.x.textContent = valid ? A.fmt.coord(d.x) : ', ';
        stCoord.y.textContent = valid ? A.fmt.coord(d.y) : ', ';
        stCoord.z.textContent = valid ? A.fmt.coord(d.z) : ', ';
        stDist.val.textContent = valid ? A.fmt.m(d.dist) : ', ';
        stMat.val.textContent = valid && d.material ? String(d.material).toUpperCase() : ', ';
        stModel.val.textContent = valid && d.model ? A.fmt.model(d.model) : ', ';
        var left = A.$('#st-left');
        if (left) { left.classList.toggle('off', !valid); }
    }

    function paintStatusRight() {
        if (!stGrid) { return; }
        var g = Number(opt('grid', 0)) || 0;
        stGrid.val.textContent = g > 0 ? A.fmt.num(g, 2) + ' m' : 'OFF';
        stGrid.classList.toggle('off', g <= 0);
        stSpeed.val.textContent = A.fmt.num(opt('camSpeed', config().camSpeed || 8), 1) + ' m/s';
        stSel.val.textContent = A.fmt.int(selCount());
        stSel.classList.toggle('off', selCount() === 0);
    }

    /* ── the teaching line ──────────────────────────────────────
       The centre of the status bar always names the NEXT PHYSICAL ACTION for
       the phase the tool is actually in. It is resolved in this order:

         1. `hint`, the live line Lua pushes beside the tool feedback
         2. a phase rule below, read from that same feedback
         3. the tool's own default action line in TOOLS

       Nothing here guesses. Every branch hangs off a flag the tool itself
       reports (phase / ready / dragging / points) or off the selection count,
       which is the precondition Array is gated on.
       ────────────────────────────────────────────────────────── */

    var hintOverride = null;

    /* A pushed hint is used only when it reads like an instruction. Some tools
       still publish an all-caps key legend ("HOLD LMB PAINT · WHEEL RADIUS");
       that is a shortcut list, not a next action, so it falls through to the
       plain rules below rather than teaching nothing. */
    function isSentence(s) { return !!s && /[a-z]/.test(String(s)); }

    function toolFeed(id) {
        var t = A.state.toolData;
        return (t && t.tool === id && t.data) ? t.data : {};
    }

    function toolParams(id) {
        try {
            if (A.Tools && typeof A.Tools.params === 'function') { return A.Tools.params(id) || {}; }
        } catch (e) { /* tools.js not up yet */ }
        return {};
    }

    function scatterPaletteCount() {
        var p = toolParams('scatter').palette;
        return (p && p.length) || 0;
    }

    /* Array's own vocabulary, straight out of tool_array.lua's currentPhase(). */
    var ARRAY_HINT = {
        noselection: 'Nothing selected yet. Pick an object with the Select tool, then come back to Array.',
        dragging: 'Keep dragging to set the direction and the length. Let go when it looks right.',
        path: 'Click on the ground to add points. Two or more make the path, then press APPLY.',
        applying: 'Placing the copies. One moment.',
        ready: 'Drag on the ground to set the direction, then press APPLY to keep the copies.'
    };

    /* Scatter's vocabulary, straight out of tool_scatter.lua. */
    var SCATTER_HINT = {
        nopalette: 'No props chosen yet. Add at least one prop to the list in the panel on the right.',
        idle: 'Hold the left mouse button and paint on the ground.',
        drawing: 'Keep drawing the area. Press APPLY when the shape looks right.',
        building: 'Working out where the props go. One moment.',
        painting: 'Keep the left mouse button held and paint over the ground.',
        erasing: 'Hold ALT and the left mouse button to rub props out again.',
        ready: 'The preview is ready. Press APPLY to keep it.',
        empty: 'Nothing fitted in there. Make the area bigger, or raise how many per area.',
        applying: 'Placing the props. One moment.'
    };

    var SCATTER_AREA_HINT = {
        brush: 'Hold the left mouse button and paint on the ground.',
        rect: 'Drag on the ground from one corner to the other, then press APPLY.',
        circle: 'Drag on the ground from the centre outwards, then press APPLY.',
        poly: 'Click three corners or more, then press APPLY.'
    };

    function phaseHint(id) {
        var d = toolFeed(id);
        var phase = d.phase ? String(d.phase) : '';

        if (id === 'array') {
            /* the tool's own phase wins; the selection count is only the
               stand-in for the moment before the first feedback lands */
            if (phase && ARRAY_HINT[phase]) { return ARRAY_HINT[phase]; }
            if (selCount() === 0) { return ARRAY_HINT.noselection; }
            if (d.dragging === true) { return ARRAY_HINT.dragging; }
            if (d.mode === 'path') { return ARRAY_HINT.path; }
            return ARRAY_HINT.ready;
        }

        if (id === 'scatter') {
            if (phase === 'nopalette' || scatterPaletteCount() === 0) { return SCATTER_HINT.nopalette; }
            if (phase && phase !== 'idle' && SCATTER_HINT[phase]) { return SCATTER_HINT[phase]; }
            return SCATTER_AREA_HINT[d.kind || toolParams('scatter').area] || SCATTER_AREA_HINT.brush;
        }

        if (id === 'place') {
            if (!placeHasModel()) { return 'No prop chosen yet. Pick one in the library on the left.'; }
            return null;
        }

        if (id === 'prefab') {
            if (!toolParams('prefab').name) {
                return 'No prefab chosen yet. Pick one in the panel on the right, or save your selection as a new one.';
            }
            return null;
        }

        if (id === 'measure') {
            var pts = Number(d.points) || 0;
            if (pts === 0) { return 'Click a point on the ground to start the tape.'; }
            return 'Click the next point. The total keeps running, press ENTER to finish.';
        }

        return null;
    }

    function paintHint() {
        if (!stHint) { return; }
        var id = A.state.tool || 'select';
        var t = TOOL_BY_ID[id];
        if (stTool) { stTool.textContent = (t ? t.label : id).toUpperCase(); }

        var live = isSentence(hintOverride) ? hintOverride : null;
        if (!live) { live = phaseHint(id); }
        if (!live) { live = t ? t.hint : ''; }

        stHint.textContent = live;
        stHint.title = live;
    }

    /* CEF frames follow the game's render loop closely enough to be the
       builder's "is this scene still cheap?" gauge. */
    function startFps() {
        var frames = 0, at = 0;
        function tick(ts) {
            frames += 1;
            if (!at) { at = ts; }
            if (ts - at >= 500) {
                if (stFps) { stFps.val.textContent = String(Math.round(frames * 1000 / (ts - at))); }
                frames = 0;
                at = ts;
            }
            window.requestAnimationFrame(tick);
        }
        window.requestAnimationFrame(tick);
    }

    /* ==========================================================
       6b. FIRST-RUN COACHING (tool callouts)
       The first time a tool is picked, a small card next to the right
       panel says what that tool is for and what to do first. One flag per
       tool in localStorage, so it never nags twice; Settings can clear
       them all through Shell.resetCoach().

       It never fights for the screen: a modal, an open dialog, the tour,
       the palette, the context menu or a live mouse drag all postpone it,
       and any of them appearing later takes it straight back down.
       ========================================================== */

    var coach = null;             /* {node, tool} */
    var coachTimer = null;
    var dragging = false;

    function coachKey(id) { return 'mb2_coach_' + id; }
    function coachSeen(id) { return A.store.get(coachKey(id), false) === true; }

    function tourRunning() {
        var T = A.Dialogs && A.Dialogs.tour;
        return !!(T && typeof T.isRunning === 'function' && T.isRunning());
    }

    function coachBlocked() {
        if (A.state.open === false) { return true; }
        if (A.modalOpen()) { return true; }
        if (A.Dialogs && typeof A.Dialogs.isOpen === 'function' && A.Dialogs.isOpen()) { return true; }
        if (tourRunning()) { return true; }
        if (paletteOpen() || ctxOpen || dragging) { return true; }
        return false;
    }

    function closeCoach() {
        if (coachTimer) { clearTimeout(coachTimer); coachTimer = null; }
        if (!coach) { return; }
        if (coach.node.parentNode) { coach.node.parentNode.removeChild(coach.node); }
        coach = null;
    }

    function coachLine(text, o) {
        o = o || {};
        return A.el('p', {
            text: text,
            style: {
                margin: '0', fontFamily: 'var(--font)', fontSize: '11.5px',
                lineHeight: '1.65', color: o.color || 'var(--text-2)'
            }
        });
    }

    function buildCoachCard(id) {
        var t = TOOL_BY_ID[id], c = TOOL_COACH[id];
        var letter = A.keys.get('tool.' + id) || t.key;

        return A.el('div', {
            cls: 'coach u-notch',
            attrs: { role: 'dialog', 'aria-label': t.label + ' tool' },
            style: {
                /* under the modal layer on purpose: a dialog, a confirm or the
                   tour must always cover a coach mark, never the other way */
                position: 'fixed', zIndex: 'calc(var(--z-modal) - 10)', width: '304px',
                maxWidth: 'calc(100vw - 24px)', padding: '12px',
                background: 'var(--surface-2)', border: '1px solid var(--line-2)',
                borderRadius: 'var(--r-1)', boxShadow: 'inset 0 2px 0 var(--brand)'
            }
        }, [
            A.el('div', { style: { display: 'flex', alignItems: 'center', gap: '8px' } }, [
                A.el('span', {
                    html: A.icon(t.icon, 14),
                    style: { color: 'var(--brand)', display: 'flex', flex: 'none' }
                }),
                A.el('span', {
                    cls: 'u-disp', text: t.label,
                    style: { fontSize: '14px', color: 'var(--text-1)', flex: '1 1 auto', minWidth: '0' }
                }),
                A.kbd(letter)
            ]),
            A.el('div', { style: { marginTop: '9px' } }, coachLine(c.text)),
            A.el('div', {
                style: {
                    marginTop: '10px', padding: '8px 10px',
                    background: 'var(--surface-0)', border: '1px solid var(--line-1)',
                    borderRadius: 'var(--r-1)'
                }
            }, [
                A.el('div', {
                    cls: 'u-mono', text: 'DO THIS FIRST',
                    style: {
                        fontSize: 'var(--fs-xs)', letterSpacing: 'var(--track-label)',
                        color: 'var(--brand)', marginBottom: '4px'
                    }
                }),
                coachLine(c.first, { color: 'var(--text-1)' })
            ]),
            A.el('div', {
                style: { display: 'flex', alignItems: 'center', gap: '8px', marginTop: '12px' }
            }, [
                A.el('span', {
                    cls: 'u-mono', text: 'SHOWN ONCE',
                    style: {
                        fontSize: 'var(--fs-xs)', letterSpacing: 'var(--track-label)',
                        color: 'var(--text-5)', flex: '1 1 auto'
                    }
                }),
                A.btn({ label: 'Got it', kind: 'primary', onClick: closeCoach })
            ])
        ]);
    }

    /* Sits beside the panel the tool's controls live in. With the panel
       collapsed it falls back to the tool's own rail button, so the card is
       always attached to something the builder can see. */
    function placeCoach() {
        if (!coach) { return; }
        var node = coach.node;
        var vw = window.innerWidth, vh = window.innerHeight, edge = 12, gap = 10;

        node.style.visibility = 'hidden';
        node.style.left = '0px';
        node.style.top = '0px';
        var w = node.offsetWidth, h = node.offsetHeight;

        var panelOff = document.body.classList.contains('panel-off');
        var host = panelOff ? null : A.$('#panel-tool');
        var r = host ? host.getBoundingClientRect() : null;
        var left, top;

        if (r && r.width > 6 && r.height > 6) {
            left = r.left - gap - w;
            top = r.top;
        } else {
            var rail = railBtns[coach.tool];
            var rr = rail ? rail.getBoundingClientRect() : null;
            left = rr ? rr.right + gap : (vw - w) / 2;
            top = rr ? rr.top : vh - h - 64;
        }

        node.style.left = Math.round(A.clamp(left, edge, Math.max(edge, vw - w - edge))) + 'px';
        node.style.top = Math.round(A.clamp(top, edge, Math.max(edge, vh - h - edge))) + 'px';
        node.style.visibility = '';
    }

    function showCoach(id, attempt) {
        coachTimer = null;
        if (!TOOL_BY_ID[id] || !TOOL_COACH[id] || coachSeen(id)) { return; }
        if ((A.state.tool || 'select') !== id) { return; }

        if (coachBlocked()) {
            /* something else owns the screen, wait for it instead of taking
               the cursor off it. A few tries, then the next pick of this tool
               gets its turn. */
            var n = (attempt || 0) + 1;
            if (n > 4) { return; }
            coachTimer = setTimeout(function () { showCoach(id, n); }, 900);
            return;
        }

        var overlays = A.$('#overlays');
        if (!overlays) { return; }

        closeCoach();
        var node = buildCoachCard(id);
        overlays.appendChild(node);
        coach = { node: node, tool: id };
        /* marked the moment it is on screen: whichever way it goes away, the
           button, ESC, a tool switch, a modal, it has been shown, and a coach
           mark that comes back is a coach mark that nags. */
        A.store.set(coachKey(id), true);
        placeCoach();
    }

    /* Called on every tool pick. The small delay lets tools.js finish building
       the panel the card points at. */
    function maybeCoach(id) {
        closeCoach();
        if (coachSeen(id) || !TOOL_COACH[id]) { return; }
        coachTimer = setTimeout(function () { showCoach(id, 0); }, 280);
    }

    /* ==========================================================
       7. CONTEXT MENU (#ctx)
       ========================================================== */

    var ctxOpen = false;

    function closeCtx() {
        if (!ctxOpen) { return; }
        ctxOpen = false;
        var node = A.$('#ctx');
        if (node) { node.classList.remove('on'); A.clear(node); }
        document.body.classList.remove('ctx-open');
    }

    function ctxItem(o) {
        var kids = [
            A.el('span', { cls: 'ctx-i', html: A.icon(o.icon || 'chevron-right', 13) }),
            A.el('span', { cls: 'ctx-l', text: o.label })
        ];
        if (o.key) { kids.push(A.kbd(o.key)); }
        if (o.state !== undefined) {
            kids.push(A.el('span', { cls: 'ctx-s u-mono', text: o.state ? 'ON' : 'OFF' }));
        }
        var node = A.el('button', {
            cls: 'ctx-item' + (o.kind ? ' ' + o.kind : '') + (o.state ? ' on' : ''),
            attrs: { type: 'button' }
        }, kids);
        node.addEventListener('click', function () {
            closeCtx();
            if (o.run) { o.run(); }
        });
        return node;
    }

    function ctxSep() { return A.el('div', { cls: 'ctx-sep' }); }

    function openCtx(d) {
        var node = A.$('#ctx');
        if (!node) { return; }
        closePop();
        A.clear(node);

        var isObject = d.id !== undefined && d.id !== null;
        var label = d.model ? A.fmt.model(d.model) : (isObject ? 'Object' : 'World');
        node.appendChild(A.el('div', { cls: 'ctx-head' }, [
            A.el('span', { cls: 'ctx-head-t u-mono', text: label }),
            A.el('span', { cls: 'ctx-head-i u-idx', text: isObject ? '#' + d.id : 'WORLD PROP' })
        ]));

        if (isObject) { buildObjectCtx(node, d); } else { buildWorldCtx(node, d); }

        node.classList.add('on');
        document.body.classList.add('ctx-open');
        ctxOpen = true;

        /* keep the whole menu on screen, cursor-anchored */
        node.style.position = 'fixed';
        node.style.left = '0px';
        node.style.top = '0px';
        var w = node.offsetWidth, h = node.offsetHeight;
        var x = A.clamp(Number(d.x) || 0, 4, Math.max(4, window.innerWidth - w - 4));
        var y = A.clamp(Number(d.y) || 0, 4, Math.max(4, window.innerHeight - h - 4));
        node.style.left = Math.round(x) + 'px';
        node.style.top = Math.round(y) + 'px';
    }

    function act(action, value) { A.send('mb:selAction', { action: action, value: value }); }

    function buildObjectCtx(node, d) {
        var o = d.obj || {};

        node.appendChild(ctxItem({
            icon: 'focus', label: 'Focus', key: A.keys.get('view.focusKey'),
            run: focusSelection
        }));
        node.appendChild(ctxItem({
            icon: 'duplicate', label: 'Clone', key: firstKey(['sel.clone', 'edit.clone']),
            run: function () { runCmd(['sel.clone'], function () { act('clone'); }); }
        }));
        node.appendChild(ctxItem({
            icon: 'copy', label: 'Copy', key: firstKey(['sel.copy']),
            run: function () { runCmd(['sel.copy'], function () { act('copy'); }); }
        }));
        node.appendChild(ctxSep());

        node.appendChild(ctxItem({ icon: 'arrow-down', label: 'Drop to ground', key: firstKey(['sel.ground']), run: function () { act('ground'); } }));
        node.appendChild(ctxItem({ icon: 'align', label: 'Align to normal', run: function () { act('alignNormal'); } }));
        node.appendChild(ctxItem({ icon: 'grid', label: 'Snap to grid', run: function () { act('snapGrid'); } }));
        node.appendChild(ctxSep());

        node.appendChild(ctxItem({
            icon: 'pin', label: 'Frozen', state: o.frozen !== false,
            run: function () { act('freeze', o.frozen === false); }
        }));
        node.appendChild(ctxItem({
            icon: 'box', label: 'Collision', state: o.collision !== false,
            run: function () { act('collision', o.collision === false); }
        }));
        node.appendChild(ctxItem({
            icon: o.visible === false ? 'eye-off' : 'eye', label: 'Visible', state: o.visible !== false,
            run: function () { act('visible', o.visible === false); }
        }));
        node.appendChild(ctxItem({
            icon: o.locked ? 'lock' : 'unlock', label: 'Locked', state: o.locked === true,
            run: function () { act('lock', o.locked !== true); }
        }));
        node.appendChild(ctxSep());

        node.appendChild(ctxItem({
            icon: 'group', label: 'Group selection', key: firstKey(['sel.group', 'edit.group']),
            run: function () { runCmd(['sel.group'], function () { act('group'); }); }
        }));
        node.appendChild(ctxItem({
            icon: 'filter', label: 'Select same model',
            run: function () { A.send('mb:select', { mode: 'same' }); }
        }));
        node.appendChild(ctxSep());
        node.appendChild(ctxItem({
            icon: 'trash', label: 'Delete', kind: 'danger', key: firstKey(['sel.delete', 'edit.delete']),
            run: function () { runCmd(['sel.delete'], function () { act('delete'); }); }
        }));
    }

    function buildWorldCtx(node, d) {
        var w = d.world || {};
        var hasProp = !!d.model;

        node.appendChild(ctxItem({
            icon: 'eraser', label: 'Erase this prop', kind: hasProp ? '' : 'disabled',
            run: function () { if (hasProp) { armErase(false, d); } }
        }));
        node.appendChild(ctxItem({
            icon: 'dots', label: 'Erase every match in radius', kind: hasProp ? '' : 'disabled',
            run: function () { if (hasProp) { armErase(true, d); } }
        }));
        node.appendChild(ctxSep());
        node.appendChild(ctxItem({
            icon: 'pipette', label: 'Eyedrop this model',
            run: function () { A.send('mb:library', { op: 'eyedropper' }); }
        }));
        node.appendChild(ctxItem({
            icon: 'paste', label: 'Paste here', key: firstKey(['sel.paste']),
            run: function () {
                var at = (w.x !== undefined) ? { x: w.x, y: w.y, z: w.z } : undefined;
                A.send('mb:selAction', { action: 'paste', value: at });
            }
        }));
        node.appendChild(ctxSep());
        node.appendChild(ctxItem({
            icon: 'crosshair', label: 'Copy coordinates',
            run: function () {
                copyText(A.fmt.coord(w.x) + ', ' + A.fmt.coord(w.y) + ', ' + A.fmt.coord(w.z));
            }
        }));
    }

    /* The erase tool works on whatever the world cursor points at, so a menu
       entry has to arm the tool and replay the click that opened the menu.
       Lua enters the tool asynchronously, wait for its `tool` echo. */
    function armErase(alt, d) {
        var px = Number(d.x) || 0, py = Number(d.y) || 0;
        var nx = px / (window.innerWidth || 1), ny = py / (window.innerHeight || 1);

        function fire() {
            A.send('mb:down', {
                x: nx, y: ny, px: px, py: py, button: 0,
                ctrl: false, shift: false, alt: !!alt
            });
            A.send('mb:up', { x: nx, y: ny, button: 0 });
        }

        if ((A.state.tool || '') === 'erase') { fire(); return; }
        Shell.setTool('erase');

        var done = false;
        function onTool(p) {
            if (done || !p || p.tool !== 'erase') { return; }
            done = true;
            A.off('tool', onTool);
            fire();
        }
        A.on('tool', onTool);
        setTimeout(function () {
            if (done) { return; }
            done = true;
            A.off('tool', onTool);
            fire();
        }, 400);
    }

    /* ==========================================================
       8. COMMAND PALETTE (#palette)
       ========================================================== */

    var palBox = null, palInput = null, palList = null, palRows = [], palIndex = 0;

    function paletteOpen() { return palBox !== null; }

    function openPalette(prefill) {
        var host = A.$('#palette');
        if (!host) { return; }
        if (paletteOpen()) { palInput.focus(); palInput.select(); return; }
        closePop();
        closeCtx();
        A.clear(host);

        palInput = A.el('input', {
            cls: 'pal-in',
            attrs: {
                type: 'text', spellcheck: 'false', autocomplete: 'off',
                placeholder: 'Search commands and props…'
            }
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
                A.el('span', { text: '↑↓ MOVE' }),
                A.el('span', { text: 'ENTER RUN' }),
                A.el('span', { text: 'TYPE A PROP NAME TO PLACE IT' })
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

    function onPaletteBackdrop(e) {
        if (e.target === A.$('#palette')) { closePalette(); }
    }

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
        if (row.kind === 'prop') { placeProp(row.model); return; }
        A.commands.run(row.id);
    }

    function placeProp(model) {
        if (!model) { return; }
        if (A.Library && typeof A.Library.note === 'function') { A.Library.note(model); }
        A.send('mb:library', { op: 'place', model: model });
        A.setState('tool', 'place');
        showToolTab();
        paintRail();
        paintHint();
        A.toast('Placing ' + model, 'info');
    }

    function searchProps(q) {
        var names = (A.state.catalog && A.state.catalog.names) || [];
        if (!names.length || q.length < 2 || !/^[a-z]/i.test(q)) { return []; }
        var out = [], i, s;
        for (i = 0; i < names.length; i++) {
            s = A.fuzzy(q, names[i]);
            if (s >= 0) { out.push({ model: names[i], score: s }); }
        }
        out.sort(function (a, b) { return b.score - a.score; });
        return out.slice(0, 30);
    }

    function renderPalette() {
        if (!palList) { return; }
        A.clear(palList);
        palRows = [];
        palIndex = 0;

        var q = palInput.value.trim();
        var cmds = q ? A.commands.search(q) : A.commands.list.filter(function (c) {
            return !c.when || c.when();
        });

        /* grouped, but in best-score order so the strongest match sits on top */
        var groups = [], byName = {};
        cmds.forEach(function (c) {
            var g = byName[c.group];
            if (!g) { g = byName[c.group] = { name: c.group, rows: [] }; groups.push(g); }
            g.rows.push(c);
        });
        if (!q) { groups.sort(function (a, b) { return a.name.localeCompare(b.name); }); }

        groups.forEach(function (g) {
            palList.appendChild(A.el('div', { cls: 'pal-grp u-mono', text: g.name.toUpperCase() }));
            g.rows.forEach(function (c) { addPaletteRow(rowForCommand(c)); });
        });

        var props = searchProps(q);
        if (props.length) {
            palList.appendChild(A.el('div', { cls: 'pal-grp u-mono' }, [
                A.el('span', { text: 'PROPS' }),
                A.el('span', { cls: 'pal-grp-n u-idx', text: String(props.length) })
            ]));
            props.forEach(function (p) { addPaletteRow(rowForProp(p.model)); });
        }

        if (!palRows.length) {
            palList.appendChild(A.el('div', { cls: 'pal-empty u-mono', text: 'NO MATCHES' }));
        }
        paintPaletteActive();
    }

    function rowForCommand(c) {
        var key = A.commands.keyOf(c.id);
        var node = A.el('button', { cls: 'pal-row', attrs: { type: 'button' } }, [
            A.el('span', { cls: 'pal-i', html: A.icon(A.hasIcon(c.icon) ? c.icon : 'command', 14) }),
            A.el('span', { cls: 'pal-l', text: c.label }),
            c.hint ? A.el('span', { cls: 'pal-h u-mono', text: c.hint }) : null,
            key ? A.kbd(key) : null
        ]);
        return { kind: 'cmd', id: c.id, node: node };
    }

    function rowForProp(model) {
        var node = A.el('button', { cls: 'pal-row pal-prop', attrs: { type: 'button' } }, [
            A.el('span', { cls: 'pal-i', html: A.icon('cube', 14) }),
            A.el('span', { cls: 'pal-l u-mono', text: model }),
            A.el('span', { cls: 'pal-h u-mono', text: 'PLACE' })
        ]);
        return { kind: 'prop', model: model, node: node };
    }

    function addPaletteRow(row) {
        var index = palRows.length;
        row.node.addEventListener('click', function () { palIndex = index; runPaletteRow(row); });
        row.node.addEventListener('mousemove', function () {
            if (palIndex === index) { return; }
            palIndex = index;
            paintPaletteActive();
        });
        palRows.push(row);
        palList.appendChild(row.node);
    }

    /* ==========================================================
       9. MAP ACTIONS
       dialogs.js owns the real panels; these fallbacks only run when
       that module is absent, so no chrome button is ever a dead end.
       ========================================================== */

    function sendHistory(op) { A.send('mb:history', { op: op }); }

    var mapsModal = null;

    function openMaps() {
        A.send('mb:map', { op: 'list' });
        runCmd(['dlg.maps', 'map.browse'], function () {
            if (!openDialog('maps')) { fallbackMaps(); }
        });
    }

    function fallbackMaps() {
        var list = A.el('div', { cls: 'pop-body' });
        function paint() {
            A.clear(list);
            var rows = A.state.maps || [];
            if (!rows.length) {
                list.appendChild(A.el('div', { cls: 'pop-empty u-mono', text: 'NO SAVED MAPS' }));
                return;
            }
            rows.forEach(function (m) {
                list.appendChild(popItem({
                    icon: 'map',
                    label: m.name || 'Untitled',
                    value: A.fmt.int(m.objects || 0) + ' OBJ',
                    active: m.id === mapMeta().id,
                    run: function () {
                        A.send('mb:map', { op: 'load', id: m.id });
                        mapsModal.close();
                    }
                }));
            });
        }
        paint();
        mapsModal = A.modal({
            title: 'Maps',
            index: 1,
            body: list,
            actions: [
                { label: 'New map', icon: 'plus', kind: 'quiet', run: function (close) { close(); newMap(); } },
                { label: 'Save as…', icon: 'save', kind: 'primary', run: function (close) { close(); saveMapAs(); } }
            ],
            onClose: function () { mapsModal = null; }
        });
        mapsModal.repaint = paint;
    }

    function saveMap() {
        runCmd(['map.save'], function () {
            var m = mapMeta();
            if (!m.id) { saveMapAs(); return; }
            A.send('mb:map', { op: 'save', id: m.id, name: m.name });
        });
    }

    function saveMapAs() {
        runCmd(['map.saveAs'], function () {
            A.prompt('Save map as', 'Map name', mapMeta().name || 'Untitled').then(function (name) {
                if (!name) { return; }
                A.send('mb:map', { op: 'saveAs', name: name });
            });
        });
    }

    function newMap() {
        A.confirm('New map', 'The current scene is cleared. Anything unsaved is lost.').then(function (ok) {
            if (!ok) { return; }
            A.send('mb:map', { op: 'new', name: 'Untitled' });
        });
    }

    function publishMap() {
        runCmd(['dlg.publish', 'map.publish'], function () {
            if (openDialog('publish')) { return; }
            A.prompt('Publish resource', 'resource name', slugify(mapMeta().name)).then(function (name) {
                if (!name) { return; }
                A.send('mb:map', { op: 'publish', name: slugify(name) });
                A.toast('Publishing ' + slugify(name) + '…', 'info');
            });
        });
    }

    function importMap() {
        runCmd(['dlg.io', 'map.import'], function () {
            if (openDialog('io')) { return; }
            var area = A.el('textarea', {
                cls: 'modal-in modal-area',
                attrs: { spellcheck: 'false', placeholder: 'Paste JSON, Menyoo XML or a CodeWalker YMAP XML here' }
            });
            A.modal({
                title: 'Import map data',
                index: 2,
                body: area,
                focus: area,
                actions: [
                    { label: 'Cancel', kind: 'quiet', run: function (close) { close(); } },
                    {
                        label: 'Import', kind: 'primary', run: function (close) {
                            var text = area.value.trim();
                            if (!text) { A.toast('Nothing to import.', 'warn'); return; }
                            A.send('mb:map', { op: 'import', text: text });
                            close();
                        }
                    }
                ]
            });
        });
    }

    function exportMap() {
        runCmd(['dlg.io', 'map.export'], function () {
            if (openDialog('io')) { return; }
            var fmt = 'json';
            var area = A.el('textarea', { cls: 'modal-in modal-area', attrs: { spellcheck: 'false', readonly: 'readonly' } });
            var seg = A.seg({
                options: EXPORT_FORMATS, value: fmt,
                onChange: function (v) { fmt = v; pull(); }
            });
            function pull() {
                area.value = 'Building ' + fmt.toUpperCase() + '…';
                A.send('mb:map', { op: 'export', fmt: fmt, name: mapMeta().name }).then(function (res) {
                    area.value = (res && res.text) || 'The exporter returned nothing for this format.';
                });
            }
            pull();
            A.modal({
                title: 'Export map',
                index: 3,
                wide: true,
                body: A.frag([A.row('Format', seg), area]),
                actions: [
                    { label: 'Close', kind: 'quiet', run: function (close) { close(); } },
                    {
                        label: 'Copy', icon: 'copy', kind: 'primary', run: function () {
                            area.focus();
                            area.select();
                            copyText(area.value);
                        }
                    }
                ]
            });
        });
    }

    function openSettings() {
        runCmd(['dlg.settings', 'app.settings'], function () {
            if (!openDialog('settings')) { Shell.toastKeys(); }
        });
    }

    function openHelp() {
        runCmd(['dlg.help', 'app.help'], function () {
            if (!openDialog('help')) { Shell.toastKeys(); }
        });
    }

    function exitEditor() {
        runCmd(['app.exit'], function () {
            if (!mapMeta().dirty) { A.send('mb:close', {}); return; }
            A.confirm('Exit the map builder', 'This map has unsaved changes. Leave anyway?').then(function (ok) {
                if (ok) { A.send('mb:close', {}); }
            });
        });
    }

    function togglePanel() {
        var off = document.body.classList.toggle('panel-off');
        paintFoot();
        A.emit('shell:panel', { collapsed: off });
    }

    /* ==========================================================
       10. PUBLIC API
       ========================================================== */

    Shell.tools = TOOLS;

    Shell.setTool = function (name) {
        if (!TOOL_BY_ID[name]) { return; }
        hintOverride = null;
        closePop();
        closeCtx();
        /* setState so the right panel rebuilds now instead of waiting for Lua */
        A.setState('tool', name);
        showToolTab();
        paintRail();
        paintHint();
        A.send('mb:setTool', { tool: name });
        A.emit('shell:tool', name);
        maybeCoach(name);
    };

    Shell.hint = function (text) {
        hintOverride = text ? String(text) : null;
        paintHint();
    };

    Shell.openPalette = openPalette;
    Shell.closePalette = closePalette;
    Shell.closeCoach = closeCoach;
    Shell.isDragging = function () { return dragging; };

    /* Settings' "Show tool tips again", every tool callout comes back and the
       guided tour offers itself on the next open. */
    Shell.resetCoach = function () {
        closeCoach();
        TOOLS.forEach(function (t) { A.store.set(coachKey(t.id), false); });
        A.store.set('mb2_tour_seen', false);
        A.store.set('mb2_seen_editor', false);
    };

    Shell.closeMenus = function () { closePop(); closeCtx(); closePalette(); closeCoach(); };
    Shell.togglePanel = togglePanel;

    /* The right panel's page, for any module that wants to send the builder to
       the tab its own button belongs to. */
    Shell.panelTab = function () { return tabsSupported() ? A.panelTab() : 'tool'; };
    Shell.setPanelTab = showPanelTab;
    Shell.cyclePanelTab = cyclePanelTab;

    /* One way in from anywhere: the topbar wand, the rail, F2 and the
       command palette all land here.

       ⚠ It must NEVER change the SIMPLE/ADVANCED mode. It used to flip to
       ADVANCED because the tab strip only exists there, which meant asking
       one question redecorated every panel in the product. In ADVANCED it
       is a tab; in SIMPLE a body class stands in for one. */
    function askOpen() {
        return document.body.classList.contains('ask-open')
            || (typeof A.panelTab === 'function' && A.panelTab() === 'ask');
    }

    Shell.openAsk = function () {
        if (curMode() === 'advanced') {
            document.body.classList.remove('ask-open');
            if (typeof A.setPanelTab === 'function') { A.setPanelTab('ask'); }
        } else {
            document.body.classList.add('ask-open');
        }
        paintRailAsk();
        setTimeout(function () {
            if (A.Ask && A.Ask.focus) { A.Ask.focus(); }
        }, 60);
    };

    /* Leaving is the same button, so the assistant is a place you step into
       and back out of rather than a state you get stuck in. */
    Shell.closeAsk = function () {
        document.body.classList.remove('ask-open');
        if (curMode() === 'advanced' && typeof A.panelTab === 'function' && A.panelTab() === 'ask') {
            A.setPanelTab('tool');
        }
        paintRailAsk();
    };

    Shell.toggleAsk = function () {
        if (askOpen()) { Shell.closeAsk(); } else { Shell.openAsk(); }
    };

    Shell.askOpen = askOpen;

    /* The rail tile lights while the assistant is up, and hides entirely when
       no assistant is configured, exactly like the wand in the top bar. */
    function paintRailAsk() {
        var b = footEls && footEls.ask;
        if (!b) { return; }
        var on = !!(A.state.config && A.state.config.ai && A.state.config.ai.enabled);
        b.classList.toggle('u-hidden', !on);
        b.classList.toggle('active', askOpen());
    }

    Shell.nightPreview = toggleNight;
    Shell.isNight = isNight;

    Shell.refresh = function () {
        paintTopbar();
        paintMode();
        paintPanelTabs();
        paintRail();
        paintFoot();
        paintHint();
        paintStatusRight();
    };

    /* Settings and any sibling module change the mode through here so the
       switch, the toast and the persisted key stay one action. */
    Shell.setMode = chooseMode;
    Shell.mode = curMode;

    /* The full, live keyboard map, the shell's own fallback for help and
       settings when dialogs.js is not there to show the real panels. */
    Shell.toastKeys = function () {
        var body = A.el('div', { cls: 'keysheet' });
        var groups = {}, order = [];
        A.keys.list().forEach(function (k) {
            if (!k.key) { return; }
            if (!groups[k.group]) { groups[k.group] = []; order.push(k.group); }
            groups[k.group].push(k);
        });
        order.sort();
        order.forEach(function (g) {
            body.appendChild(A.el('div', { cls: 'keysheet-g u-mono', text: g.toUpperCase() }));
            groups[g].forEach(function (k) {
                body.appendChild(A.el('div', { cls: 'keysheet-r' }, [
                    A.el('span', { cls: 'keysheet-l', text: k.label }),
                    A.kbd(k.key)
                ]));
            });
        });
        A.modal({
            title: 'Keyboard',
            index: 4,
            wide: true,
            body: body,
            actions: [
                { label: 'Reset all', kind: 'quiet', run: function (close) { A.keys.resetAll(); close(); Shell.toastKeys(); } },
                { label: 'Done', kind: 'primary', run: function (close) { close(); } }
            ]
        });
    };

    /* ==========================================================
       11. COMMANDS + SHORTCUTS
       Ids and combos claimed here are the chrome's alone: the tool
       letters, undo/redo, the palette, the view toggles and the camera.
       Selection, transform, dialog and file commands belong to the
       modules that implement them and are only *run* from here.
       ========================================================== */

    function registerCommands() {
        /* ── tools: the rail letters, registered as plain binds so they sit
           beside (not on top of) the digit binds tools.js owns ── */
        TOOLS.forEach(function (t) {
            A.keys.register('tool.' + t.id, {
                def: t.key, label: t.label + ' tool', group: 'Tools',
                run: function () { chooseTool(t.id); }
            });
        });

        A.commands.add({
            id: 'shell.cancelTool', label: 'Cancel the active tool', group: 'Tools', icon: 'x', keys: 'X',
            run: function () {
                A.send('mb:tool', { op: 'cancel' });
                if ((A.state.tool || 'select') !== 'select') { Shell.setTool('select'); }
            }
        });

        /* ── history ── */
        A.commands.add({
            id: 'edit.undo', label: 'Undo', group: 'Edit', icon: 'undo', keys: 'CTRL+Z',
            run: function () { sendHistory('undo'); }
        });
        A.commands.add({
            id: 'edit.redo', label: 'Redo', group: 'Edit', icon: 'redo', keys: 'CTRL+Y',
            run: function () { sendHistory('redo'); }
        });

        /* ── selection scope (scene.js owns everything that edits objects) ── */
        A.commands.add({
            id: 'select.all', label: 'Select everything', group: 'Select', icon: 'layers', keys: 'CTRL+SHIFT+A',
            run: function () { A.send('mb:select', { mode: 'all' }); }
        });
        A.commands.add({
            id: 'select.none', label: 'Clear the selection', group: 'Select', icon: 'x',
            when: function () { return selCount() > 0; },
            run: function () { A.send('mb:select', { mode: 'none' }); }
        });
        A.commands.add({
            id: 'select.invert', label: 'Invert the selection', group: 'Select', icon: 'mirror', keys: 'CTRL+SHIFT+I',
            run: function () { A.send('mb:select', { mode: 'invert' }); }
        });

        /* ── view / camera ── */
        A.commands.add({
            id: 'view.top', label: 'Top-down view', group: 'View', icon: 'grid', keys: 'CTRL+T',
            run: function () { A.send('mb:camera', { op: 'top' }); }
        });
        A.commands.add({
            id: 'view.waypoint', label: 'Fly to the waypoint', group: 'View', icon: 'pin',
            run: function () { A.send('mb:camera', { op: 'waypoint' }); }
        });
        A.commands.add({ id: 'view.goto', label: 'Go to coordinates…', group: 'View', icon: 'crosshair', run: gotoCoords });
        A.commands.add({
            id: 'view.gizmo', label: 'Gizmo: move / rotate', group: 'View', icon: 'drag', keys: 'G',
            run: function () { setOpt('gizmoMode', opt('gizmoMode', 'move') === 'move' ? 'rotate' : 'move'); }
        });
        A.commands.add({
            id: 'view.space', label: 'Transform space: world / local', group: 'View', icon: 'globe',
            run: function () { setOpt('gizmoSpace', opt('gizmoSpace', 'world') === 'world' ? 'local' : 'world'); }
        });
        A.commands.add({
            id: 'view.magnet', label: 'Toggle magnet snap', group: 'View', icon: 'magnet',
            run: function () { setOpt('magnet', !opt('magnet', false)); }
        });
        A.commands.add({
            id: 'view.surface', label: 'Toggle surface snap', group: 'View', icon: 'arrow-down',
            run: function () { setOpt('snapSurface', !opt('snapSurface', true)); }
        });
        A.commands.add({
            id: 'view.worldgrid', label: 'Toggle the world grid', group: 'View', icon: 'grid',
            run: function () { setOpt('showGrid', !opt('showGrid', false)); }
        });
        A.commands.add({
            id: 'view.outlines', label: 'Toggle selection outlines', group: 'View', icon: 'eye',
            run: function () { setOpt('outlines', !opt('outlines', true)); }
        });
        A.commands.add({
            id: 'app.ask', label: 'Ask the assistant', group: 'Application', icon: 'wand', keys: 'F2',
        run: function () { Shell.openAsk(); }
    });

    A.commands.add({
        id: 'view.panel', label: 'Collapse the right panel', group: 'View', icon: 'chevron-right', keys: 'TAB',
            run: togglePanel
        });
        /* TAB puts the panel away, SHIFT+TAB walks its three pages, the pair
           reads as one idea and SHIFT+TAB was the only free combo next to it.
           Advanced only: SIMPLE has no strip to cycle, so in SIMPLE the key is
           inert and the command stays out of the palette. */
        A.commands.add({
            id: 'view.panelTab', label: 'Next panel tab, tool, object, scene',
            group: 'View', icon: 'list', keys: 'SHIFT+TAB',
            hint: 'ADVANCED',
            when: function () { return tabsSupported() && curMode() === 'advanced'; },
            run: function () { cyclePanelTab(1); }
        });
        PANEL_PAGES.forEach(function (p) {
            A.commands.add({
                id: 'view.panelTab.' + p.id, label: 'Show the ' + p.label.toLowerCase() + ' tab',
                group: 'View', icon: 'list', hint: p.what,
                when: function () { return tabsSupported() && curMode() === 'advanced'; },
                run: function () { showPanelTab(p.id); }
            });
        });

        /* ── map ── */
        A.commands.add({ id: 'map.new', label: 'New map', group: 'Map', icon: 'plus', keys: 'CTRL+N', run: newMap });

        /* ── application ── */
        A.commands.add({
            id: 'app.palette', label: 'Command palette', group: 'General', icon: 'command', keys: 'CTRL+K',
            run: function () { openPalette(''); }
        });
        A.commands.add({
            id: 'shell.keysheet', label: 'Keyboard map', group: 'General', icon: 'keyboard',
            run: function () { Shell.toastKeys(); }
        });
        A.commands.add({
            id: 'app.uiMode', label: 'Switch between simple and advanced mode',
            group: 'General', icon: 'sliders',
            when: function () { return typeof A.setMode === 'function'; },
            run: function () { chooseMode(curMode() === 'simple' ? 'advanced' : 'simple'); }
        });

        /* SPACE is the second, unlisted door into the palette. */
        A.keys.register('app.paletteSpace', {
            def: 'SPACE', label: 'Command palette (space)', group: 'General',
            run: function () { openPalette(''); }
        });

        /* F belongs to the scatter tool on the rail, so focus keeps its own
           letter instead of losing the shortcut entirely. */
        A.keys.register('view.focusKey', {
            def: 'C', label: 'Focus the selection', group: 'View', run: focusSelection
        });

        /* Camera bookmarks, the bare digits are the tool row, so the slots
           take a modifier: ALT flies there, CTRL stores the current view. */
        for (var slot = 1; slot <= 9; slot++) {
            (function (n) {
                A.keys.register('cam.bookmarkGo' + n, {
                    def: String(n), alt: true, label: 'Go to bookmark ' + n, group: 'Camera',
                    run: function () { A.send('mb:camera', { op: 'bookmarkGo', slot: n }); }
                });
                A.keys.register('cam.bookmarkSet' + n, {
                    def: String(n), ctrl: true, label: 'Set bookmark ' + n, group: 'Camera',
                    run: function () {
                        A.send('mb:camera', { op: 'bookmarkSet', slot: n });
                        A.toast('Bookmark ' + n + ' set', 'success');
                    }
                });
            }(slot));
        }
    }

    /* ESC belongs to whatever overlay is on top; with the chrome clear it
       cancels the pending tool, which is what every tool hint promises. */
    function libraryOpen() {
        var L = A.Library;
        if (!L) { return false; }
        if (typeof L.isOpen === 'function' && L.isOpen()) { return true; }
        /* The eyedropper hides the drawer but keeps its pick armed; ESC has to
           reach library.js's own capture handler to cancel it, not be eaten
           here as a tool cancel. */
        return typeof L.picking === 'function' && L.picking();
    }

    function onEscape(e) {
        if (e.key !== 'Escape' || A.modalOpen() || A.keys.armed || isTyping(e.target)) { return; }
        /* The tour covers the screen and closes on its own ESC. This handler
           was registered first, so without this line it would swallow the key
           and cancel the tool, or exit the editor, out from under it. */
        if (tourRunning()) { return; }
        /* ESC peels one layer at a time and, when there is nothing left to
           peel, LEAVES THE EDITOR. Never a dead key: the last press always
           gets the player back to the game (through the unsaved-changes
           confirmation when the map is dirty). */
        var handled = true;
        /* Fly mode is peeled first. There is no pointer while it is on, so
           every layer below it is unreachable anyway and ESC must be the way
           back to the cursor before it is the way back to anything else. */
        if (A.flying && A.flying()) { A.setFly(false); }
        else if (coach) { closeCoach(); }
        else if (paletteOpen()) { closePalette(); }
        else if (pop) { closePop(); }
        else if (ctxOpen) { closeCtx(); }
        else if (libraryOpen()) { A.Library.close(); }
        else if ((A.state.tool || 'select') !== 'select') {
            A.send('mb:tool', { op: 'cancel' });
            Shell.setTool('select');
        }
        else { exitEditor(); }
        if (handled) { e.preventDefault(); e.stopImmediatePropagation(); }
    }

    /* ==========================================================
       12. LUA PUSH SUBSCRIPTIONS
       ========================================================== */

    var resync = A.debounce(syncKeycaps, 60);

    function wirePushes() {
        A.on('boot', function () {
            paintFoot();
            paintTopbar();
            paintStatusRight();
        });

        A.on('state', Shell.refresh);
        /* the teaching line repaints with the selection too: Array's first
           instruction depends on whether anything is selected yet */
        A.on('selection', function () {
            paintStatusRight();
            paintHint();
            maybeShowObjectTab();
        });

        /* Whoever asked for the page, the strip, the palette, a sibling
           module, the panel is repainted in one place. */
        A.on('ui:tab', paintPanelTabs);
        A.on('cursor', paintCursor);

        A.on('tool', function (d) {
            if (!d) { return; }
            var switched = false;
            if (d.tool && d.tool !== A.state.tool) { switched = true; }
            if (d.tool) { A.state.tool = d.tool; paintRail(); }
            hintOverride = d.hint ? String(d.hint) : null;
            paintHint();
            var cap = A.$('#capture');
            if (cap) { cap.dataset.cursor = d.cursor || 'default'; }
            /* Lua can switch the tool on its own (a prefab drop, an eyedrop);
               the callout follows the tool, not the click that chose it */
            if (switched) { maybeCoach(d.tool); }
        });

        /* Anything that takes the screen takes the callout with it. */
        A.on('ui:dismiss', closeCoach);
        A.on('tour:start', closeCoach);
        A.on('dialog:open', closeCoach);
        A.on('shell:panel', function () { placeCoach(); });
        A.on('tools:panel', function () { placeCoach(); });

        A.on('ctx', function (d) {
            if (!d || d.open === false) { closeCtx(); return; }
            openCtx(d);
        });

        A.on('history', function () {
            if (pop && pop.id === 'history') { repaintPop(); }
        });

        A.on('maps', function () {
            if (mapsModal && mapsModal.repaint) { mapsModal.repaint(); }
        });

        /* Deliberately does NOT repaint an open env popover: every clock drag
           echoes back through here and rebuilding would kill the drag. */
        A.on('env', function (d) {
            if (d && d.preview !== undefined) { nightLocal = !!d.preview; paintFoot(); }
        });

        A.on('night', function (v) { nightLocal = !!v; paintFoot(); });

        /* core.js owns fly mode and flips the body class; the rail only has to
           agree with it. Menus are shut on the way in because a popover left
           hanging with no pointer to close it is the one thing worse than the
           dimmed chrome. */
        A.on('flycam', function (d) {
            if (d && d.on) { Shell.closeMenus(); }
            paintFoot();
        });

        A.on('catalog', function () { if (paletteOpen()) { renderPalette(); } });

        A.on('close', function () {
            Shell.closeMenus();
            A.closeModals();
        });

        A.on('open', function () {
            Shell.refresh();
            A.send('mb:history', { op: 'list' });
        });

        /* The mode is a class on <body>: nothing here is rebuilt, the chrome
           only re-reads the state that the newly visible controls display. An
           open popover is closed because it was laid out for the other mode. */
        A.on('ui:mode', function () {
            paintMode();
            closePop();
            closeCoach();
            Shell.refresh();
        });

        A.on('keys:changed', resync);
        A.on('commands:changed', resync);
    }

    /* ==========================================================
       13. BOOT
       ========================================================== */

    function closeOnOutside(e) {
        if (pop && !pop.node.contains(e.target) && !pop.anchor.contains(e.target)) { closePop(); }
        var ctx = A.$('#ctx');
        if (ctxOpen && ctx && !ctx.contains(e.target)) { closeCtx(); }
        /* the callout survives clicks on the panel it points at, that is the
           work it is asking for, and steps aside for anything else */
        if (coach && !coach.node.contains(e.target)) {
            var panel = A.$('#panel');
            if (!panel || !panel.contains(e.target)) { closeCoach(); }
        }
    }

    var booted = false;

    /* app.js calls Shell.init(); the core:ready hook below is the safety net
       for a boot where the router never ran. Either way this runs once. */
    function boot() {
        if (booted) { return; }
        booted = true;

        /* commands first: every tooltip and keycap in the chrome reads its
           shortcut back out of the registry. */
        registerCommands();
        buildTopbar();
        buildRail();
        buildStatus();
        paintPanelTabs();
        wirePushes();
        startFps();

        document.addEventListener('keydown', onEscape, true);
        document.addEventListener('mousedown', closeOnOutside, true);
        window.addEventListener('resize', function () {
            if (pop) { placePop(pop); }
            if (coach) { placeCoach(); }
        });

        /* A press on the world layer is a tool gesture in progress. Nothing
           that teaches may appear over it, and the callout gets out of the way
           the moment the builder starts doing the thing it asked for. */
        var capture = A.$('#capture');
        if (capture) {
            capture.addEventListener('mousedown', function () {
                dragging = true;
                closeCoach();
            }, true);
        }
        window.addEventListener('mouseup', function () { dragging = false; }, true);
        window.addEventListener('blur', function () { dragging = false; });

        Shell.refresh();
        paintCursor(null);
        A.emit('shell:ready', null);
    }

    Shell.init = boot;

    /* Rebuilds every piece of chrome from scratch. Used when the language
       changes: the labels, tooltips and keycaps were all resolved at build
       time, so there is nothing to "update", only to build again. The panel
       and the drawer redraw themselves off the events below. */
    Shell.rebuild = function () {
        if (!booted) { return; }
        var tab = A.panelTab();
        Shell.closeMenus();
        A.closeModals();
        registerCommands();
        buildTopbar();
        buildRail();
        buildStatus();
        paintPanelTabs();
        /* paintPanelTabs rebuilds the strip from A.panelTab(), so the page
           the builder was on survives the rebuild rather than snapping back
           to TOOL underneath them. */
        if (tab) { A.setPanelTab(tab); }
        Shell.refresh();
        paintCursor(null);
        /* tools.js, scene.js, library.js and ask.js each rebuild their own
           page when this lands, which is what makes the panel follow. */
        A.emit('shell:rebuilt', null);
    };

    if (A.ready) { boot(); } else { A.on('core:ready', boot); }

}(window, document));

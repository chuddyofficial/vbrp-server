/* ============================================================
   APEX MAPBUILDER v3, app.js
   The router and the boot sequence.
   Owns: the window 'message' bridge (Lua -> UI), the state cache
   writes, module boot order, app-level commands and the crash guard.
   Every panel is built by its own module; this file only wires them.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) {
        console.error('[mb2] core.js did not load, the UI cannot start');
        return;
    }

    var DEV = typeof window.GetParentResourceName !== 'function';

    /* ==========================================================
       1. CRASH GUARD, a silent NUI is an unfixable NUI
       ========================================================== */

    var lastErr = { msg: '', t: 0 };

    function reportError(text, where) {
        var now = Date.now();
        text = String(text || 'Unknown error');
        if (text === lastErr.msg && now - lastErr.t < 4000) { return; }
        lastErr.msg = text;
        lastErr.t = now;
        A.toast(where ? text + '  (' + where + ')' : text, 'error');
    }

    window.onerror = function (msg, src, line, col, err) {
        var file = src ? String(src).split('/').pop() + ':' + (line || 0) : '';
        reportError((err && err.message) || msg, file);
        return false;   /* keep the console log too */
    };

    window.addEventListener('unhandledrejection', function (e) {
        var r = e && e.reason;
        reportError((r && r.message) || r || 'Promise rejected', '');
    });

    /* ==========================================================
       2. LUA -> UI ROUTER
       ========================================================== */

    var booted = false;
    var queue = [];          /* pushes that land before the modules exist */
    var QUEUE_MAX = 240;

    function obj(v) { return (v && typeof v === 'object') ? v : {}; }

    function merge(target, src) { return Object.assign({}, obj(target), obj(src)); }

    /* Lua pushes {id,label,pct,done} while publishing/exporting. overlays.css
       draws the determinate fill from --pct and keeps a sweep running under it,
       so the renderer only has to toggle .on and write the percentage. */
    var progressTimer = 0;

    function paintProgress(d) {
        var el = A.$('#progress');
        if (!el) { return; }
        var pct = Number(d.pct);
        if (!isFinite(pct)) { pct = 0; }
        el.style.setProperty('--pct', Math.max(0, Math.min(100, pct)) + '%');
        el.title = d.label ? String(d.label) : '';
        if (progressTimer) { window.clearTimeout(progressTimer); progressTimer = 0; }
        if (d.done) {
            progressTimer = window.setTimeout(function () {
                progressTimer = 0;
                el.classList.remove('on');
                el.style.setProperty('--pct', '0%');
            }, 400);
        } else {
            el.classList.add('on');
        }
    }

    var HANDLERS = {

        boot: function (d) {
            /* ⚠ THE CHROME IS ALREADY BUILT BY NOW. shell.js builds on
               core:ready, which fires while this page is still alone; the
               boot payload, and with it the language, only lands afterwards.
               So setting the dictionary is not enough, the interface has to
               be built a second time or it stays in the English it was
               stamped with. Measured: the SAVE button read "SAVE" on open
               and only became "GUARDAR" after touching the picker. */
            var had = A.lang();
            A.setDict(d.locale);
            if (A.lang() !== had && A.Shell && A.Shell.rebuild) { A.Shell.rebuild(); }
            A.state.config = obj(d.config);
            A.state.settings = merge(A.state.settings, d.settings);
            A.state.binds = obj(d.binds);
            if (d.settings) { A.applyTheme(d.settings); }
            applyBinds(d.binds);
        },

        /* The picker changed the language. Lua has already saved it and sent
           the new dictionary back; the interface is rebuilt from scratch
           because almost every string in it was baked in at build time. */
        locale: function (d) {
            A.setDict(d);
            if (A.Shell && A.Shell.rebuild) { A.Shell.rebuild(); }
            A.emit('locale:changed', d);
        },

        open: function () {
            A.state.open = true;
            clearTransient();
            document.body.classList.remove('closed');
            /* nothing may hold focus on open or the camera keys go into an input */
            if (document.activeElement && document.activeElement.blur) {
                try { document.activeElement.blur(); } catch (e) { /* detached */ }
            }
            requestState();
        },

        close: function () {
            A.state.open = false;
            night = false;
            A.state.night = false;
            clearTransient();
            A.keys.releaseAll();
            /* ⚠ THE TOOL MIRROR HAS TO GO HOME TOO.
               `A.state.tool` / `A.state.toolData` are a copy of Lua's tool
               state, and this page is never reloaded: it survives the editor
               closing, so without this the copy stays on whatever tool the
               builder left on. shell.js's chooseTool() reads exactly that copy
               to decide between OPENING the prop drawer and TOGGLING it, so a
               stale copy sends the first press after re-entering down the
               toggle branch and the drawer flips instead of opening, which is
               the "press it and the Place menu flashes" report, and why
               pressing it a few more times, or anything that rebuilds the
               shell, settles it again.
               Lua re-pushes the real tool on the next open (tools.lua's
               Tools.Resume), so 'select' here is only the safe assumption for
               the frame in between, never a fight with the authority. */
            A.state.tool = 'select';
            A.state.toolData = null;
            document.body.classList.add('closed');
        },

        state: function (d) {
            if (d.tool !== undefined) { A.state.tool = d.tool; }
            if (d.options !== undefined) { A.state.options = merge(A.state.options, d.options); }
            if (d.counts !== undefined) { A.state.counts = merge(A.state.counts, d.counts); }
            if (d.map !== undefined) { A.state.map = merge(A.state.map, d.map); }
        },

        selection: function (d) {
            A.state.selection = {
                list: d.list || [],
                count: d.count === undefined ? (d.list || []).length : d.count,
                centroid: d.centroid || null,
                bounds: d.bounds || null
            };
        },

        scene: function (d) {
            A.state.scene = {
                layers: d.layers || [],
                groups: d.groups || [],
                objects: d.objects || []
            };
        },

        lights: function (d) {
            A.state.lights = { list: d.list || [], selected: d.selected === undefined ? null : d.selected };
        },

        hides: function (d) { A.state.hides = { list: d.list || [] }; },

        catalog: function (d) {
            A.state.catalog = {
                names: d.names || [],
                total: d.total === undefined ? (d.names || []).length : d.total,
                invalid: A.state.catalog ? (A.state.catalog.invalid || []) : []
            };
        },

        catalogInvalid: function (d) {
            A.state.catalog.invalid = d.models || [];
        },

        tool: function (d) {
            A.state.toolData = { tool: d.tool || A.state.tool, data: obj(d.data) };
        },

        maps: function (d) { A.state.maps = d.list || []; },

        mapSaved: function (d) {
            A.state.map = { id: d.id, name: d.name, dirty: false };
        },

        mapLoaded: function (d) {
            A.state.map = { id: d.id, name: d.name, dirty: false };
        },

        prefabs: function (d) { A.state.prefabs = d.list || []; },

        history: function (d) {
            A.state.history = { list: d.list || [], index: d.index || 0 };
        },

        cursor: function (d) {
            A.state.cursor = {
                x: d.x || 0, y: d.y || 0, z: d.z || 0, dist: d.dist || 0,
                model: d.model || '', material: d.material || '', valid: !!d.valid
            };
        },

        env: function (d) { A.state.env = merge(A.state.env, d); },

        toast: function (d) { A.toast(d.msg, d.kind || 'info'); },

        progress: function (d) { A.state.progress = d; paintProgress(d); },

        /* A finished publish is the one moment the builder needs instructions
           rather than a toast: where the folder went and what to put in
           server.cfg. Lua sends this instead of a notification. */
        published: function (d) { openDialog('published', d); },

        ctx: function (d) { A.state.ctx = d; },

        theme: function (d) {
            /* core.js owns the A.on('theme') subscription that applies it */
            if (d.settings) { A.state.settings = merge(A.state.settings, d.settings); }
        }
    };

    function route(action, data) {
        data = obj(data);
        var fn = HANDLERS[action];
        if (fn) {
            try { fn(data); } catch (e) { console.error('[mb2] router "' + action + '"', e); }
        }
        A.emit(action, data);   /* unknown actions still reach any listener */
    }
    A.route = route;

    window.addEventListener('message', function (e) {
        var d = e.data;
        if (typeof d === 'string') {
            try { d = JSON.parse(d); } catch (err) { return; }
        }
        if (!d || typeof d !== 'object' || typeof d.action !== 'string') { return; }
        if (!booted) {
            if (queue.length < QUEUE_MAX) { queue.push(d); }
            return;
        }
        route(d.action, d);
    });

    function flushQueue() {
        var pending = queue;
        queue = [];
        pending.forEach(function (d) { route(d.action, d); });
    }

    /* Lua persists rebinds in KVP and echoes them in `boot`. */
    function applyBinds(map) {
        if (!map) { return; }
        Object.keys(map).forEach(function (action) {
            if (map[action]) { A.keys.set(action, map[action]); }
        });
    }

    var lastReady = 0;
    function requestState() {
        var now = Date.now();
        /* rate-limited so a Lua 'open' echoing our ready can never loop */
        if (now - lastReady < 500) { return; }
        lastReady = now;
        A.send('mb:ready', {});
    }

    /* ==========================================================
       3. TRANSIENT UI
       ========================================================== */

    function callIf(target, names, arg) {
        if (!target) { return false; }
        for (var i = 0; i < names.length; i++) {
            if (typeof target[names[i]] === 'function') {
                try { target[names[i]](arg); } catch (e) { console.error('[mb2] ' + names[i], e); }
                return true;
            }
        }
        return false;
    }

    /* Everything that floats above the panels: palette, context menu,
       modals, tour and the library drawer's pick mode. */
    function clearTransient() {
        A.closeModals();
        route('ctx', { action: 'ctx', open: false });
        A.emit('ui:dismiss', null);
        callIf(A.Shell, ['closePalette', 'hidePalette']);
        /* A.Library only exposes close(), it takes the drawer and any pending
           pick down together, so it is the last (and always present) name. */
        callIf(A.Library, ['cancelPick', 'stopPick', 'close']);
        callIf(A.Dialogs, ['closeTour', 'endTour']);
        paintProgress({ pct: 0, done: true });
    }

    /* ==========================================================
       4. DIALOG DISPATCH
       ========================================================== */

    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1); }

    /* dialogs.js may name its entry points a few ways; the event is the last resort. */
    function openDialog(name, data) {
        var D = A.Dialogs, i;
        var fns = ['open' + cap(name), name, 'show' + cap(name)];
        if (D) {
            for (i = 0; i < fns.length; i++) {
                if (typeof D[fns[i]] === 'function') {
                    try { D[fns[i]](data); } catch (e) { console.error('[mb2] dialog ' + name, e); }
                    return true;
                }
            }
            if (typeof D.open === 'function') {
                try { D.open(name, data); } catch (e) { console.error('[mb2] dialog ' + name, e); }
                return true;
            }
        }
        A.emit('dialog:' + name, data || null);
        return false;
    }

    /* ==========================================================
       5. APP-LEVEL COMMANDS
       ========================================================== */

    var night = false;

    function hasSelection() {
        return !!(A.state.selection && A.state.selection.count > 0);
    }

    /* A map still called "Untitled" has never really been named, an autosave
       recovery or an import can hand it an id without ever asking. Saving one
       of those silently buries it in the list as another "Untitled", so the
       name is asked for once, the first time it matters. */
    function unnamed(m) {
        var n = String((m && m.name) || '').trim().toLowerCase();
        return n === '' || n === 'untitled' || n === 'new map';
    }

    function saveMap() {
        var m = A.state.map || {};
        if (m.id && !unnamed(m)) { A.send('mb:map', { op: 'save' }); return; }
        saveMapAs();
    }

    function saveMapAs() {
        var m = A.state.map || {};
        A.prompt('Name this map', 'Map name', unnamed(m) ? '' : m.name).then(function (name) {
            name = String(name || '').trim();
            if (!name) { return; }
            A.send('mb:map', { op: 'saveAs', name: name });
        });
    }

    function clearMap() {
        A.confirm('Clear map', 'Every object, light and light rig in this map will be removed. This can be undone.')
            .then(function (ok) {
                if (ok) { A.send('mb:map', { op: 'new' }); }
            });
    }

    function exitEditor() {
        var m = A.state.map || {};
        if (!m.dirty) { A.send('mb:close', {}); return; }
        A.confirm('Exit editor', 'This map has unsaved changes. Leave without saving?')
            .then(function (ok) {
                if (ok) { A.send('mb:close', {}); }
            });
    }

    function setNight(on) {
        night = !!on;
        A.state.night = night;
        A.send('mb:env', { preview: night });
        A.emit('night', night);
    }

    function registerCommands() {
        var cmds = [
            {
                id: 'map.save', label: 'Save map', group: 'File', icon: 'save',
                keys: 'CTRL+S', run: saveMap
            },
            {
                id: 'map.saveAs', label: 'Save map as…', group: 'File', icon: 'save',
                keys: 'CTRL+SHIFT+S', run: saveMapAs
            },
            {
                id: 'map.browse', label: 'Open map…', group: 'File', icon: 'folder',
                keys: 'CTRL+O',
                run: function () { A.send('mb:map', { op: 'list' }); openDialog('maps'); }
            },
            /* Import and export live in the one 'io' dialog; `focus` tells it
               which half to put the caret in. CTRL+E belongs to dialogs.js's
               dlg.io command, binding it twice let the loser win the keystroke. */
            {
                id: 'map.import', label: 'Import map…', group: 'File', icon: 'upload',
                keys: 'CTRL+I', hint: 'JSON · Menyoo XML · YMAP XML',
                run: function () { openDialog('io', { focus: 'import' }); }
            },
            {
                id: 'map.export', label: 'Export map…', group: 'File', icon: 'download',
                hint: 'JSON · Lua · YMAP · Menyoo · CSV',
                run: function () { openDialog('io', { focus: 'export' }); }
            },
            {
                id: 'map.publish', label: 'Publish as resource…', group: 'File', icon: 'zap',
                keys: 'CTRL+SHIFT+P',
                run: function () { openDialog('publish'); }
            },
            {
                id: 'map.clear', label: 'Clear map', group: 'File', icon: 'trash',
                run: clearMap
            },
            /* No `keys`: 'F' is the scatter tool's rail letter (shell.js binds
               it first and wins), so an 'F' here was a shortcut the palette
               advertised and never fired. The live focus bind is shell.js's
               `view.focusKey`; this command stays palette- and menu-runnable. */
            {
                id: 'view.focus', label: 'Focus selection', group: 'View', icon: 'focus',
                when: hasSelection,
                run: function () { A.send('mb:camera', { op: 'focus' }); }
            },
            {
                id: 'env.night', label: 'Night preview', group: 'View', icon: 'moon',
                keys: 'CTRL+SHIFT+N',
                run: function () { setNight(!night); }
            },
            {
                id: 'app.settings', label: 'Settings', group: 'Editor', icon: 'gear',
                keys: 'CTRL+COMMA',
                run: function () { openDialog('settings'); }
            },
            {
                id: 'app.help', label: 'Help & shortcuts', group: 'Editor', icon: 'help',
                keys: 'F1',
                run: function () { openDialog('help'); }
            },
            {
                id: 'app.exit', label: 'Exit editor', group: 'Editor', icon: 'x',
                run: exitEditor
            }
        ];
        cmds.forEach(function (c) { A.commands.add(c); });
    }

    /* core.js resolves camera keys (W A S D Q E SHIFT CTRL) before shortcuts, so a
       combo like CTRL+S would fly the camera back instead of saving. A modifier
       combo is never a camera move, resolve those here, ahead of core's handler. */
    function preKeys(e) {
        if (!A.state.open || A.keys.armed || A.modalOpen()) { return; }
        if (e.repeat || !(e.ctrlKey || e.altKey || e.metaKey)) { return; }
        var t = e.target;
        if (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' ||
            t.tagName === 'SELECT' || t.isContentEditable === true)) { return; }

        var hits = A.keys.match(e), i, id;
        for (i = 0; i < hits.length; i++) {
            if (hits[i].indexOf('cmd:') !== 0) { continue; }
            id = hits[i].slice(4);
            if (!A.commands.get(id)) { continue; }
            e.preventDefault();
            e.stopPropagation();
            A.commands.run(id);
            return;
        }
    }

    /* ==========================================================
       6. BOOT
       ========================================================== */

    /* Every module exposes an idempotent init(); a module that self-booted on
       'core:ready' simply returns. A missing init is not an error, the module
       is already up, so this stays silent instead of crying on every launch. */
    function safeInit(name, mod) {
        if (!mod || typeof mod.init !== 'function') { return false; }
        try { mod.init(); return true; }
        catch (e) {
            console.error('[mb2] A.' + name + '.init', e);
            A.toast(name + ' failed to start', 'error');
            return false;
        }
    }

    function boot() {
        document.addEventListener('keydown', preKeys, true);

        safeInit('Shell', A.Shell);
        safeInit('Library', A.Library);
        safeInit('Inspector', A.Inspector);
        safeInit('Outliner', A.Outliner);
        safeInit('Tools', A.Tools);
        safeInit('Ask', A.Ask);
        safeInit('Dialogs', A.Dialogs);

        registerCommands();

        booted = true;
        A.App.ready = true;
        A.emit('app:ready', null);
        flushQueue();

        if (DEV) { devBoot(); } else { requestState(); }
    }

    /* The assistant may ask the app to open a tool, a dialog, the prop
       library or one whitelisted palette command, client/ai.lua has already
       checked that the request is one of those and nothing else. The dialog
       itself handles the conversation ops; these are app-level because they
       outlive it. */
    A.on('ai', function (d) {
        if (!d) { return; }
        if (d.op === 'openDialog' && d.dialog) {
            openDialog(d.dialog);
        } else if (d.op === 'search' && d.query) {
            try {
                if (A.Library && A.Library.open) { A.Library.open(String(d.query)); }
            } catch (e) { /* the drawer is optional */ }
        } else if (d.op === 'command' && d.command) {
            /* A.commands.run is itself a no-op for an unknown id or one whose
               when() says it does not apply, so a stale suggestion is inert
               rather than an error. */
            try { A.commands.run(String(d.command)); }
            catch (e) { console.error('[mb2] assistant command ' + d.command, e); }
        }
    });

    A.App = {
        ready: false,
        dev: DEV,
        dismiss: clearTransient,
        openDialog: openDialog,
        requestState: requestState,
        saveMap: saveMap,
        exit: exitEditor,
        nightPreview: setNight,
        isNight: function () { return night; }
    };

    /* ==========================================================
       7. BROWSER FALLBACK, never reachable in game
       (GetParentResourceName only exists inside CEF)
       ========================================================== */

    function devBoot() {
        var post = function (action, data) {
            data = data || {};
            data.action = action;
            window.postMessage(data, '*');
        };

        post('boot', {
            config: {
                version: A.version,
                access: true,
                grid: { steps: [0, 0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10], def: 0.25 },
                angle: { steps: [1, 5, 15, 22.5, 45, 90], def: 15 },
                camSpeed: { min: 0.5, max: 60, def: 8 },
                lights: {
                    presets: [
                        { name: 'Warm bulb', rgb: [255, 197, 143], range: 8, intensity: 3 },
                        { name: 'Street', rgb: [255, 226, 168], range: 14, intensity: 5 },
                        { name: 'Apex', rgb: [31, 94, 255], range: 6, intensity: 4 }
                    ]
                },
                scatter: { density: 12, minDist: 1.2, maxSlope: 35, cap: 400 },
                props: { atlas: 'atlas.json', cols: 8, size: 96 },
                pool: { warn: 1200, high: 1800, cap: 2200 }
            },
            settings: { accent: '#1F5EFF', surface: '#0A0A0B', radius: 8, alpha: 0.97 },
            binds: {}
        });

        post('open', {});

        post('catalog', {
            names: [
                'prop_barrier_work05', 'prop_bench_01a', 'prop_streetlight_01',
                'prop_container_01a', 'prop_fncwood_16a', 'prop_tree_birch_01',
                'prop_bush_lrg_01', 'prop_rub_binbag_01', 'prop_crate_02a',
                'prop_roadcone02a', 'prop_pallet_02a', 'prop_wall_light_04a'
            ],
            total: 12
        });

        post('scene', {
            layers: [
                { id: 'l1', name: 'Base', visible: true, locked: false, active: true, count: 3 },
                { id: 'l2', name: 'Props', visible: true, locked: false, active: false, count: 0 }
            ],
            groups: [{ id: 'g1', name: 'Fence run', count: 2 }],
            objects: [
                { id: 1, model: 'prop_fncwood_16a', name: 'Fence A', layer: 'l1', group: 'g1', hidden: false, locked: false, selected: true },
                { id: 2, model: 'prop_fncwood_16a', name: 'Fence B', layer: 'l1', group: 'g1', hidden: false, locked: false, selected: false },
                { id: 3, model: 'prop_streetlight_01', name: 'Street light', layer: 'l1', group: null, hidden: false, locked: false, selected: false }
            ]
        });

        post('selection', {
            list: [{
                id: 1, model: 'prop_fncwood_16a', name: 'Fence A',
                pos: { x: 215.482, y: -810.336, z: 30.742 },
                rot: { x: 0, y: 0, z: 128.5 },
                frozen: true, collision: true, visible: true, locked: false,
                layer: 'l1', group: 'g1', variant: 0, lodDist: 300,
                dims: { x: 2.4, y: 0.18, z: 1.9 }
            }],
            count: 1,
            centroid: { x: 215.482, y: -810.336, z: 30.742 },
            bounds: { min: { x: 214.2, y: -811.1, z: 29.8 }, max: { x: 216.7, y: -809.5, z: 31.7 } }
        });

        post('lights', {
            list: [{
                id: 'lt1', name: 'Key light', type: 'spot',
                pos: { x: 217.1, y: -812.4, z: 34.2 }, rot: { x: -35, y: 0, z: 140 },
                rgb: [255, 197, 143], range: 18, intensity: 6, falloff: 1.2,
                inner: 20, outer: 46, shadow: true, anim: 'none', animSpeed: 1,
                animAmount: 0.3, enabled: true, attachTo: null,
                offset: { x: 0, y: 0, z: 0 }, layer: 'l1'
            }],
            selected: null
        });

        post('state', {
            tool: 'select',
            options: {
                grid: 0.25, gridOrigin: 'world', snapSurface: true, snapAngle: true,
                angleStep: 15, gizmoMode: 'move', gizmoSpace: 'world', magnet: false,
                alignNormal: false, networked: false, showGrid: true, camSpeed: 8,
                outlines: true, hideHud: false
            },
            counts: { objects: 3, lights: 1, hides: 0, undo: 4, redo: 0, poolWarn: 0 },
            map: { id: 'demo', name: 'Vespucci Yard', dirty: true }
        });

        post('maps', {
            list: [
                { id: 'demo', name: 'Vespucci Yard', objects: 3, by: 'Local', updated: '2026-07-21 18:40' },
                { id: 'demo2', name: 'Paleto Depot', objects: 128, by: 'Local', updated: '2026-07-19 22:05' }
            ]
        });

        post('prefabs', { list: [{ id: 'pf1', name: 'Wood fence 8m', count: 4, by: 'Local' }] });

        post('history', {
            list: [
                { i: 1, label: 'Place prop_fncwood_16a' },
                { i: 2, label: 'Array 2 objects' },
                { i: 3, label: 'Add light' },
                { i: 4, label: 'Move selection' }
            ],
            index: 4
        });

        post('env', { hour: 13, minute: 20, weather: 'EXTRASUNNY', frozen: false });

        /* keeps the status bar readout alive while the layout is inspected */
        window.setInterval(function () {
            var s = A.state.screen;
            post('cursor', {
                x: 210 + s.x * 40, y: -830 + s.y * 40, z: 30.5 + s.y * 2,
                dist: 6 + s.x * 20, model: 'prop_fncwood_16a', material: 'CONCRETE', valid: true
            });
        }, 200);
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', boot);
    } else {
        boot();
    }

}(window, document));

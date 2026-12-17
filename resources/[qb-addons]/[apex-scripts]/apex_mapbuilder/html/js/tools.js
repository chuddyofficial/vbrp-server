/* ============================================================
   APEX MAPBUILDER v3, tools.js
   Global `A.Tools`: owns #panel-tool, the contextual control
   panel of every tool. One definition per tool in A.Tools.defs;
   the active definition renders its own body and receives the
   live 'tool' feedback pushed by Lua.
   Only this file writes inside #panel-tool.

   THE ROW GRAMMAR (v2.3, advanced made easy)
   The right column used to be one endless scroll. The shell now
   splits it into TOOL · OBJECT · SCENE and hands this file the
   TOOL page; everything below is what goes on that page:

     1. TOP       the lead, the step strip and the blocked card,
                  in one block with one hairline under it
     2. GROUPS    short mono headers. SNAPPING, HANDLE, PATTERN,
                  RANDOMNESS, OUTPUT. Collapsible, remembered per
                  tool, first one open and the rest folded
     3. FOOT      the tool's own actions and HOW TO USE

   Four rules hold the whole panel together:

     · EVERY row is A.row(label, control, help). The label column
       is fixed width, so the labels line up down the panel and a
       long column stops reading as text on text. No row invents
       its own layout; multi-field rows put a grid2/grid3 in the
       control column and keep the label.
     · NO helper line paints by default. A.row files it under the
       row's title (hover) and under the group's "?" (reveal all
       at once). Default hidden, a builder who knows the tool
       sees only controls.
     · NOTHING moves between SIMPLE and ADVANCED. The same control
       lives in the same group in the same order; SIMPLE just shows
       fewer of them, through A.adv() and one CSS rule.
     · The next-action sentence belongs to the STATUS BAR alone.
       The panel used to print the same sentence character for
       character under itself, that copy is gone.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var Tools = {};
    A.Tools = Tools;

    /* ==========================================================
       1. PARAMETER STORE
       Every tool owns one flat param object. `mb:tool {op:'set'}`
       always carries the WHOLE object so Lua never has to merge.
       ========================================================== */

    function clone(v) {
        if (v === null || typeof v !== 'object') { return v; }
        if (Array.isArray(v)) { return v.map(clone); }
        var out = {}, k;
        for (k in v) { if (Object.prototype.hasOwnProperty.call(v, k)) { out[k] = clone(v[k]); } }
        return out;
    }

    function merge(dst, src) {
        if (!src || typeof src !== 'object') { return dst; }
        Object.keys(src).forEach(function (k) {
            var v = src[k];
            if (v && typeof v === 'object' && !Array.isArray(v) && dst[k] && typeof dst[k] === 'object' && !Array.isArray(dst[k])) {
                merge(dst[k], v);
            } else if (v !== undefined && v !== null) {
                dst[k] = clone(v);
            }
        });
        return dst;
    }

    var DEFAULTS = {
        select: {},

        place: {
            model: '', mode: 'surface', zOffset: 0, heading: 0,
            randomHeading: false, tilt: 0, keepPlacing: true, minDist: 1.5
        },

        array: {
            mode: 'line',
            count: 6, spacing: 2.5, gapMode: 'spacing', padding: 0,
            countX: 4, countY: 3, spacingX: 2.5, spacingY: 2.5, stagger: 0,
            radius: 6, arcStart: 0, arcEnd: 360, faceCenter: true,
            pathSpacing: 2.5, alignPath: true,
            rise: 0.2, run: 0.3, twist: 0,
            rotStep: { x: 0, y: 0, z: 0 },
            offStep: { x: 0, y: 0, z: 0 },
            jitterPos: 0, jitterRot: 0, seed: 1337,
            groundSnap: false, alignNormal: false,
            /* the wheel latches this in PATH mode; tool_array.lua clears it
               again on any set that leaves it out, so the panel owns it too */
            lockCount: false
        },

        scatter: {
            area: 'brush',
            palette: [],
            spacingMode: 'density', density: 12, spacing: 2.5, minDist: 1.2,
            brushRadius: 6, flow: 2,
            rotMode: 'random', rotJitter: 180, heading: 0,
            zOffset: 0, zJitter: 0,
            slopeMax: 35, alignNormal: false, avoidWater: true,
            seed: 4242,
            /* Config.scatter.maxPerApply overwrites this on boot */
            maxPerApply: 800
        },

        light: {
            type: 'point', rgb: [255, 197, 143],
            range: 12, intensity: 2, falloff: 1,
            inner: 20, outer: 45, hardness: 0.5,
            anim: 'none', animSpeed: 1, animAmount: 0.35,
            shadow: false, enabled: true
        },

        prefab: { name: '' },

        erase: { radius: 8, areaMode: false, scope: 'all' },

        measure: {},

        /* the AREA tool, id 'region' so it can never be typo'd into 'array' */
        region: { reach: 80 }
    };

    var P = {};
    Object.keys(DEFAULTS).forEach(function (k) { P[k] = clone(DEFAULTS[k]); });

    Tools.params = function (tool) { return P[tool] || null; };

    /* ==========================================================
       2. OUTBOUND MESSAGES
       ========================================================== */

    var pendingTool = null;

    /* The light panel edits the SELECTED light through `mb:light {op:'update'}`
       patches, so a `mb:tool {op:'set'}` from here is ALWAYS the new-light
       template. Tagging it target:'template' stops tool_light.lua replaying the
       template over the selected light, which the panel echo in build() did on
       every light click, wiping its colour, range, cone and animation. */
    function paramsFor(tool) {
        var out = clone(P[tool] || {});
        if (tool === 'light') { out.target = 'template'; }
        return out;
    }

    var flushSet = A.debounce(function () {
        if (!pendingTool) { return; }
        var t = pendingTool;
        pendingTool = null;
        A.send('mb:tool', { op: 'set', tool: t, params: paramsFor(t) });
    }, 60);

    /* Debounced so a scrub drag never floods the bridge. */
    function sync(tool) {
        pendingTool = tool || current;
        touch();
        flushSet();
    }

    function syncNow(tool) {
        var t = tool || current;
        pendingTool = null;
        A.send('mb:tool', { op: 'set', tool: t, params: paramsFor(t) });
    }

    function toolApply() { A.send('mb:tool', { op: 'apply', tool: current }); }
    function toolCancel() { A.send('mb:tool', { op: 'cancel', tool: current }); }
    function toolAction(action, data) {
        var msg = { op: 'action', tool: current, action: action };
        if (data) { Object.keys(data).forEach(function (k) { msg[k] = data[k]; }); }
        A.send('mb:tool', msg);
    }

    function setOpt(key, value) {
        A.state.options = A.state.options || {};
        A.state.options[key] = value;
        A.send('mb:setOption', { key: key, value: value });
    }

    function opt(key, fallback) {
        var o = A.state.options || {};
        return (o[key] === undefined || o[key] === null) ? fallback : o[key];
    }

    /* Guards the panel against echo pushes overwriting a field mid-edit. */
    var lastEdit = 0;
    function touch() { lastEdit = Date.now(); }
    function editing() { return Date.now() - lastEdit < 420; }

    /* ==========================================================
       3. RENDER HELPERS
       Everything a panel is built from lives here, and there are
       only four things: a row, a group, a full-width block and
       the foot. A tool that needs a fifth is a tool that is about
       to start reading like a different product.
       ========================================================== */

    var refs = {};      // rebuilt with every panel
    var current = null;
    var root = null;
    var body = null;
    var groups = [];    // the groups of the panel being built, in order

    /* Tags a node as advanced-only. core.js hides `.mbx-adv` while the body
       is not `mode-advanced`, so this is one class and no second code path.
       An older core without A.adv simply shows everything, the panel never
       loses a control because the marker is missing. */
    function advOnly(node) {
        if (!node) { return node; }
        return (A && typeof A.adv === 'function') ? (A.adv(node) || node) : node;
    }

    function isAdvancedMode() {
        return (A && typeof A.isAdvanced === 'function') ? A.isAdvanced() : true;
    }

    /* THE row. label · control · help, and the help never paints until the
       group above it is asked for it. Passing `adv` files the whole row
       under ADVANCED without wrapping it in anything. */
    function row(label, control, help, adv) {
        return A.row(label, control, help || '', !!adv);
    }

    /* A block that has no label of its own, a card, a list, a table, a bar
       of buttons. It still goes through A.row, so it sits on the same left
       edge as every labelled control instead of starting a second column. */
    function full(control, help, adv) {
        return A.row(null, control, help || '', !!adv);
    }

    /* Repaints the helper text of a row whose explanation follows the choice
       made inside it (the placement mode, the array shape, the scatter area). */
    function setRowHelp(r, text) {
        if (!r) { return; }
        var h = A.$('.row-h', r);
        if (h) { h.textContent = text || ''; }
        r.title = text || '';
    }

    function grid(n, kids) { return A.el('div', { cls: 'grid' + n }, kids); }

    function stack(kids) { return A.el('div', { cls: 'tx-stack' }, kids); }

    function keyRow(combo, text) {
        return A.el('li', { cls: 'keys-r' }, [
            A.kbd(combo),
            A.el('span', { cls: 'keys-t', text: text })
        ]);
    }

    function readout(cls) {
        return A.el('div', { cls: 'readout u-mono' + (cls ? ' ' + cls : '') });
    }

    function callout(text, kind) {
        return A.el('div', { cls: 'callout' + (kind ? ' ' + kind : '') }, [
            A.el('span', { cls: 'callout-i', html: A.icon(kind === 'warn' ? 'warn' : 'info', 13) }),
            A.el('span', { cls: 'callout-t', text: text })
        ]);
    }

    function acts(kids) { return A.el('div', { cls: 'acts' }, kids); }

    function note(text) { return A.el('p', { cls: 'note u-mono', text: text }); }

    function textField(o) {
        o = o || {};
        var input = A.el('input', {
            cls: 'tool-input u-mono',
            attrs: {
                type: 'text', spellcheck: 'false', autocomplete: 'off',
                maxlength: o.maxlength || '48', placeholder: o.placeholder || ''
            }
        });
        input.value = o.value || '';
        input.addEventListener('keydown', function (e) {
            if (e.key === 'Enter' && o.onEnter) { e.preventDefault(); o.onEnter(input.value.trim()); }
            if (e.key === 'Escape') { input.blur(); }
            e.stopPropagation();
        });
        if (o.onInput) {
            input.addEventListener('input', function () { o.onInput(input.value); });
        }
        return input;
    }

    function iconBtn(icon, title, onClick, kind) {
        var b = A.el('button', {
            cls: 'ibtn' + (kind ? ' ' + kind : ''),
            attrs: { type: 'button' },
            title: title,
            html: A.icon(icon, 13)
        });
        b.addEventListener('click', onClick);
        return b;
    }

    /* A collapsible group with a short mono header, its own "?" and its own
       memory. The key is per tool, so SNAPPING folded in SELECT says nothing
       about SNAPPING in ARRAY. The first group of a panel opens, the rest are
       folded: a panel opens on the two or three controls that matter.
       `adv:true` files the whole group under ADVANCED, used only when every
       row inside it is advanced anyway, so SIMPLE never meets an empty one. */
    function group(o) {
        o = o || {};
        var spec = {
            title: o.title,
            key: (current || 'tool') + '-' + o.key,
            open: o.open === true,
            adv: !!o.adv,
            body: o.body || null
        };
        /* A.group is the shared block; A.section is the older one and keeps the
           same node.body / setOpen surface, so a core that has not been rebuilt
           yet still renders every control instead of an empty panel. */
        var g = (typeof A.group === 'function')
            ? A.group(spec)
            : A.section(spec.title, null, spec.body, {
                key: spec.key, open: spec.open, adv: spec.adv
            });
        if (typeof g.refresh !== 'function') { g.refresh = function () { return g; }; }
        if (o.adv) { g.dataset.advFixed = '1'; }
        if (body) { body.appendChild(g); }
        groups.push(g);
        return g;
    }

    /* A group left with nothing to show in SIMPLE would print a header over
       thin air, so it steps aside with its rows. A stack built after the fact
       (the array shape rebuilds two of them) is looked through, not counted.
       Deliberately-advanced groups are left alone, they are already tagged
       and must never be un-tagged. */
    function anyVisibleIn(node) {
        var kids = node ? node.children : null, i, k;
        if (!kids) { return false; }
        for (i = 0; i < kids.length; i++) {
            k = kids[i];
            if (!k.classList) { continue; }
            if (k.classList.contains('mbx-adv') || k.classList.contains('u-hidden')) { continue; }
            if (k.classList.contains('tx-stack')) {
                if (anyVisibleIn(k)) { return true; }
                continue;
            }
            return true;
        }
        return false;
    }

    function autoAdv(g) {
        if (!g || !g.body || g.dataset.advFixed === '1') { return g; }
        A.adv(g, !anyVisibleIn(g.body));
        return g;
    }

    function hiddenNow(el) {
        if (!el || !el.classList) { return true; }
        if (el.classList.contains('u-hidden')) { return true; }
        return !isAdvancedMode() && el.classList.contains('mbx-adv');
    }

    /* RHYTHM. One hairline per boundary and never two touching: the join
       between two groups carries the line, so the first group that is really
       on screen must not open with one of its own. The top block goes away
       entirely when everything inside it is advanced and the mode is SIMPLE. */
    function paintJoins() {
        if (!body) { return; }
        groups.forEach(autoAdv);

        var top = A.$('.tx-top', body), kids, i, any;
        if (top) {
            kids = top.children;
            any = false;
            for (i = 0; i < kids.length; i++) {
                if (!hiddenNow(kids[i])) { any = true; break; }
            }
            top.classList.toggle('u-hidden', !any);
        }

        var first = true;
        groups.forEach(function (g) {
            var off = hiddenNow(g);
            g.classList.toggle('first-vis', first && !off);
            if (!off) { first = false; }
        });
    }

    /* ==========================================================
       3b. THE TOP BLOCK
       One sentence, the step strip and the blocked card, in that
       order, in one container with one hairline under it. Three
       things that all answer "where am I" belong together; three
       separately-bordered plates stacked on each other is the
       wall this pass exists to remove.
       ========================================================== */

    var UX_CSS = [
        /* the top block ------------------------------------------------ */
        '.tool-host .tool > .tx-top{display:flex;flex-direction:column;gap:8px;',
        'padding:9px var(--pad) 11px;border-bottom:1px solid var(--line-1)}',
        '.tool .tx-lead{margin:0;font-size:11.5px;line-height:1.5;color:var(--text-2)}',
        '.tool .tx-blocked-n{margin:6px 0 0;font-size:11px;line-height:1.45;color:var(--text-4)}',

        /* groups inside the tool page ----------------------------------- */
        '.tool-host .tool > .mbx-grp{margin:0;padding:8px var(--pad) 0;',
        'border-top:1px solid var(--line-1)}',
        '.tool-host .tool > .tx-top + .mbx-grp{border-top:0}',
        '.tool-host .tool > .mbx-grp.first-vis{border-top:0}',
        '.tool-host .tool > .mbx-grp > .mbx-grp-h{height:24px}',
        '.tool-host .tool > .mbx-grp > .mbx-grp-b{gap:6px;padding:5px 0 11px}',
        '.tool-host .tool > .mbx-grp.closed > .mbx-grp-b{display:none}',

        /* a stack of rows built after the group, array rebuilds its own, keeps the group's own rhythm instead of collapsing to one gap */
        '.tool .tx-stack{display:flex;flex-direction:column;gap:6px;min-width:0}',

        /* a control column holding a checkbox and nothing else reads better
           as a field the width of every other field on the row */
        '.tool .row-c > .tgl{justify-content:flex-start}',

        /* the foot: the tool's own actions, then how to use --------------- */
        '.tool .tx-howto{display:flex;flex-direction:column;gap:6px}',
        '.tool .tx-howto-h{font-size:var(--fs-xs);letter-spacing:var(--track-label);color:var(--text-4)}',
        /* the last group ends on air, so the foot draws the boundary once */
        '#panel .tool-host .tool > .mbx-grp + .foot{border-top:1px solid var(--line-1)}'
    ].join('');

    (function injectUxCss() {
        if (document.getElementById('mb2-tools-ux')) { return; }
        var style = A.el('style', { id: 'mb2-tools-ux', attrs: { type: 'text/css' } });
        style.appendChild(document.createTextNode(UX_CSS));
        (document.head || document.documentElement).appendChild(style);
    }());

    function topBlock(kids) {
        var node = A.el('div', { cls: 'tx-top' }, kids);
        if (body) { body.appendChild(node); }
        return node;
    }

    /* One short line: what this tool is for. The rail, the tool name and the
       status hint all say it too, so SIMPLE drops it. */
    function lead(text) { return advOnly(A.el('p', { cls: 'tx-lead', text: text })); }

    /* 1 PICK · 2 SHAPE · 3 APPLY. `setStep(n)` ticks everything before n,
       lights n and dims the rest. The number never comes from the UI's own
       guesswork, see stepOf() on each definition. */
    function stepStrip(labels) {
        var list = labels.map(function (t, i) { return { id: String(i + 1), label: t }; });
        var node = A.steps(list, '1');
        node.setStep = function (n) {
            var i = Math.max(1, Math.min(list.length, Math.round(Number(n) || 1)));
            node.setCurrent(String(i));
            return node;
        };
        return node;
    }

    /* The panel is never dead: when a tool cannot run yet this says what is
       missing, in plain words, and carries the button that fixes it. */
    function blockedCard(o) {
        o = o || {};
        var node = A.blocked({
            title: o.title || 'NOT READY YET',
            text: o.text || '',
            icon: 'warn',
            extra: o.after ? advOnly(A.el('p', { cls: 'tx-blocked-n', text: o.after })) : null,
            actions: o.button ? [{
                label: o.button.label,
                icon: o.button.icon || 'chevron-right',
                onClick: o.button.onClick
            }] : []
        });
        node.setShown = function (v) { node.classList.toggle('u-hidden', !v); return node; };
        node.setShown(false);
        return node;
    }

    /* The live combo behind a command id, never a hardcoded letter. */
    function bindOf(cmdId, fallback) {
        var k = '';
        try { k = (A.commands && A.commands.keyOf) ? (A.commands.keyOf(cmdId) || '') : ''; } catch (e) { k = ''; }
        return k || fallback || '';
    }

    function toolCombo(tool) {
        return (A.keys && typeof A.keys.get === 'function') ? A.keys.get('tool.' + tool) : '';
    }

    /* The 2-4 real gestures of the active tool, at the bottom of the page.
       This is the ONE place a tool panel is allowed to teach. */
    function howToBlock() {
        refs.howto = A.el('div', { cls: 'tx-howto' });
        paintHowTo();
        return refs.howto;
    }

    function paintHowTo() {
        var d = defs[current];
        if (!refs.howto || !d || typeof d.howto !== 'function') { return; }
        var rows = [];
        try { rows = d.howto() || []; } catch (e) { rows = []; }
        rows = rows.filter(function (r) { return r && r[0] && r[1]; });
        A.clear(refs.howto);
        refs.howto.appendChild(A.el('div', { cls: 'tx-howto-h u-mono', text: 'HOW TO USE' }));
        refs.howto.appendChild(A.el('ul', { cls: 'keys' }, rows.map(function (r) {
            return keyRow(r[0], r[1]);
        })));
    }

    function foot(kids) {
        var node = A.el('div', { cls: 'foot' }, kids);
        if (body) { body.appendChild(node); }
        return node;
    }

    function selCount() { return (A.state.selection && A.state.selection.count) || 0; }

    /* Last full feedback payload per tool. Lua merges, so it is always the
       complete picture of that tool's state. */
    var lastData = {};
    var lastHint = {};

    function feed(tool) { return lastData[tool || current] || {}; }

    function goSelect() {
        if (A.Shell && typeof A.Shell.setTool === 'function') { A.Shell.setTool('select'); return; }
        Tools.setTool('select');
    }

    /* ==========================================================
       4. LIBRARY BRIDGE
       A.Library.request(reason) may resolve a promise or fire the
       'library:pick' event, accept whichever answers first.
       ========================================================== */

    var pickToken = 0;
    var pending = null;

    function requestModel(reason, cb) {
        if (!A.Library || typeof A.Library.request !== 'function') {
            A.toast('The prop library is not available yet', 'warn');
            return;
        }
        pickToken += 1;
        var mine = pickToken, done = false;
        function take(model) {
            if (done || mine !== pickToken || !model) { return; }
            done = true;
            pickToken += 1;
            cb(String(model).toLowerCase());
        }
        pending = take;
        var r;
        try { r = A.Library.request(reason); } catch (e) { r = null; }
        if (r && typeof r.then === 'function') {
            r.then(function (m) { take(m && m.model ? m.model : m); }, function () { });
        }
    }

    A.on('library:pick', function (d) {
        if (!pending) { return; }
        var model = d && (d.model || d.name || (typeof d === 'string' ? d : null));
        if (!model) { return; }
        var fn = pending;
        pending = null;
        fn(model);
    });

    /* ==========================================================
       5. TOOL DEFINITIONS
       ========================================================== */

    var defs = {};
    Tools.defs = defs;

    /* ---------- 5.1 SELECT ---------------------------------- */

    var GRID_FALLBACK = [0, 0.1, 0.25, 0.5, 1, 2, 5];

    function gridSteps() {
        var cfg = A.state.config || {};
        var list = cfg.gridSteps || cfg.grid || GRID_FALLBACK;
        if (!Array.isArray(list) || !list.length) { list = GRID_FALLBACK; }
        return list.map(function (v) { return Number(v) || 0; });
    }

    defs.select = {
        label: 'SELECT',
        icon: 'cursor',
        key: '1',
        lead: 'Picks and moves objects you have placed.',
        hint: 'Click an object to pick it, then drag the arrows to move it',

        howto: function () {
            return [
                ['LMB', 'Pick the object under the cursor'],
                ['LMB+DRAG', 'Drag an arrow to move, a ring to turn'],
                ['SHIFT+LMB', 'Drag a box to pick several at once'],
                ['ALT+DRAG', 'Drag off a copy of the selection']
            ];
        },

        panel: function () {
            topBlock([lead(defs.select.lead)]);

            var steps = gridSteps();
            refs.gridSeg = A.seg({
                cls: 'wrap',
                options: steps.map(function (v) {
                    return { v: v, label: v <= 0 ? 'OFF' : String(v), title: v <= 0 ? 'Free movement' : v + ' m grid' };
                }),
                value: Number(opt('grid', 0)),
                onChange: function (v) {
                    refs.gridNum.setValue(Number(v), true);
                    setOpt('grid', Number(v));
                }
            });
            refs.gridNum = A.num({
                value: Number(opt('grid', 0)), min: 0, max: 50, step: 0.05, dp: 2, unit: 'm',
                onChange: function (v) {
                    refs.gridSeg.setValue(v, true);
                    setOpt('grid', v);
                }
            });
            refs.gridOrigin = A.seg({
                options: [{ v: 'world', label: 'WORLD' }, { v: 'selection', label: 'SELECTION' }],
                value: opt('gridOrigin', 'world'),
                onChange: function (v) { setOpt('gridOrigin', v); }
            });
            refs.showGrid = A.toggle({
                value: !!opt('showGrid', false),
                onChange: function (v) { setOpt('showGrid', v); }
            });
            refs.snapSurface = A.toggle({
                value: !!opt('snapSurface', true),
                onChange: function (v) { setOpt('snapSurface', v); }
            });
            refs.magnet = A.toggle({
                value: !!opt('magnet', false),
                onChange: function (v) { setOpt('magnet', v); }
            });
            refs.alignNormal = A.toggle({
                value: !!opt('alignNormal', false),
                onChange: function (v) { setOpt('alignNormal', v); }
            });

            group({
                title: 'SNAPPING', key: 'snap', open: true, body: [
                    row('GRID', refs.gridSeg,
                        'Objects jump in steps of this size. OFF moves them freely.'),
                    row('OWN STEP', refs.gridNum,
                        'Any step size you like. Hold ALT while dragging to ignore the grid once.', true),
                    row('GRID FROM', refs.gridOrigin,
                        'WORLD lines up with the map. SELECTION lines up with what you picked.', true),
                    row('SHOW GRID', refs.showGrid,
                        'Draws the grid on the ground at the cursor.', true),
                    row('ON GROUND', refs.snapSurface,
                        'Keeps objects sitting on the surface below them.', true),
                    row('TO PROPS', refs.magnet,
                        'Snaps the object against the prop under the cursor.', true),
                    row('MATCH SLOPE', refs.alignNormal,
                        'Tilts objects to match the ground they land on.', true)
                ]
            });

            refs.gizmoMode = A.seg({
                options: [
                    { v: 'move', label: 'MOVE', icon: 'drag' },
                    { v: 'rotate', label: 'ROTATE', icon: 'refresh' }
                ],
                value: opt('gizmoMode', 'move'),
                onChange: function (v) { setOpt('gizmoMode', v); }
            });
            refs.gizmoSpace = A.seg({
                options: [
                    { v: 'world', label: 'WORLD', icon: 'globe' },
                    { v: 'local', label: 'LOCAL', icon: 'cube' }
                ],
                value: opt('gizmoSpace', 'world'),
                onChange: function (v) { setOpt('gizmoSpace', v); }
            });
            refs.angleStep = A.num({
                value: Number(opt('angleStep', 15)), min: 1, max: 180, step: 1, dp: 0, unit: '°',
                onChange: function (v) { setOpt('angleStep', v); }
            });
            refs.snapAngle = A.toggle({
                value: !!opt('snapAngle', true),
                onChange: function (v) { setOpt('snapAngle', v); }
            });

            group({
                title: 'HANDLE', key: 'handle', body: [
                    row('HANDLE', refs.gizmoMode,
                        'MOVE shows arrows to slide the object. ROTATE shows rings to turn it.'),
                    row('ARROWS', refs.gizmoSpace,
                        'WORLD keeps the arrows north-south. LOCAL follows the object itself.', true),
                    row('TURN STEP', refs.angleStep,
                        'How many degrees one step of the rotate ring is.', true),
                    row('STEP TURNS', refs.snapAngle,
                        'Turning moves in fixed steps instead of freely.', true)
                ]
            });

            refs.outlines = A.toggle({
                value: !!opt('outlines', true),
                onChange: function (v) { setOpt('outlines', v); }
            });
            refs.hover = readout('hover');
            refs.hover.textContent = 'NO PROP UNDER THE CURSOR';

            group({
                title: 'OUTLINES', key: 'outlines', adv: true, body: [
                    row('OUTLINE', refs.outlines, 'Draws an outline around everything selected.'),
                    row('AT CURSOR', refs.hover, 'The map prop the cursor is pointing at, and how far away it is.')
                ]
            });

            foot([howToBlock()]);
        },

        update: function (d) {
            if (!refs.hover) { return; }
            if (d && d.hover) {
                refs.hover.textContent = String(d.hover).toUpperCase() +
                    (d.dist !== undefined ? '  ·  ' + A.fmt.m(d.dist) : '');
            } else {
                refs.hover.textContent = 'NO PROP UNDER THE CURSOR';
            }
        },

        /* Options live outside the param object, so re-read them on every state push. */
        sync: function () {
            if (!refs.gridSeg || editing()) { return; }
            refs.gridSeg.setValue(Number(opt('grid', 0)), true);
            refs.gridNum.setValue(Number(opt('grid', 0)), true);
            refs.gridOrigin.setValue(opt('gridOrigin', 'world'), true);
            refs.angleStep.setValue(Number(opt('angleStep', 15)), true);
            refs.snapAngle.setValue(!!opt('snapAngle', true), true);
            refs.snapSurface.setValue(!!opt('snapSurface', true), true);
            refs.magnet.setValue(!!opt('magnet', false), true);
            refs.alignNormal.setValue(!!opt('alignNormal', false), true);
            refs.showGrid.setValue(!!opt('showGrid', false), true);
            refs.gizmoMode.setValue(opt('gizmoMode', 'move'), true);
            refs.gizmoSpace.setValue(opt('gizmoSpace', 'world'), true);
            refs.outlines.setValue(!!opt('outlines', true), true);
        }
    };

    /* ---------- 5.2 PLACE ----------------------------------- */

    var PLACE_MODE_HELP = {
        surface: 'The prop lands on whatever the cursor is pointing at.',
        free: 'The prop floats at the height you set, whatever is below it.',
        stack: 'The prop lands on top of the prop under the cursor.'
    };

    function paintModelCard() {
        if (!refs.card) { return; }
        var m = P.place.model;
        refs.cardName.textContent = m ? m.toUpperCase() : 'NO PROP CHOSEN';
        refs.cardSub.textContent = m ? A.fmt.name(m).toUpperCase() : 'CLICK TO BROWSE THE LIBRARY';
        refs.card.classList.toggle('empty', !m);
    }

    function pickPlaceModel() {
        requestModel('place model', function (model) {
            P.place.model = model;
            paintModelCard();
            sync('place');
            paintCommon(feed('place'));
        });
    }

    defs.place = {
        label: 'PLACE',
        icon: 'cube',
        key: '2',
        lead: 'Drops the prop you choose wherever you click.',
        hint: 'Choose a prop, then click on the ground to drop it',
        steps: ['PROP', 'DROP'],

        stepOf: function (d) {
            var ph = d && d.phase;
            if (ph === 'nomodel' || ph === 'needmodel') { return 1; }
            return P.place.model ? 2 : 1;
        },

        gate: function () {
            var missing = !P.place.model;
            if (refs.blocked) { refs.blocked.setShown(missing); }
        },

        howto: function () {
            return [
                ['LMB', 'Drop the prop where the cursor points'],
                ['LMB+DRAG', 'Paint a trail of props'],
                ['SCROLL', 'Turn the prop before it lands'],
                [bindOf('shell.cancelTool', 'X'), 'Stop placing']
            ];
        },

        panel: function () {
            var p = P.place;

            refs.steps = stepStrip(defs.place.steps);
            refs.blocked = blockedCard({
                title: 'NO PROP CHOSEN',
                text: 'Place needs to know what to drop. Open the library and pick a prop.',
                button: { label: 'CHOOSE A PROP', icon: 'search', onClick: pickPlaceModel },
                after: 'The prop you pick stays chosen until you pick another one.'
            });
            topBlock([lead(defs.place.lead), refs.steps, refs.blocked]);

            /*, the prop, */
            refs.cardName = A.el('span', { cls: 'card-n u-mono' });
            refs.cardSub = A.el('span', { cls: 'card-s' });
            refs.card = A.el('button', {
                cls: 'card', attrs: { type: 'button' }, title: 'Open the prop library'
            }, [
                A.el('span', { cls: 'card-i', html: A.icon('cube', 18) }),
                A.el('span', { cls: 'card-t' }, [refs.cardName, refs.cardSub]),
                A.el('span', { cls: 'card-c', html: A.icon('chevron-right', 14) })
            ]);
            refs.card.addEventListener('click', pickPlaceModel);
            paintModelCard();

            group({
                title: 'PROP', key: 'prop', open: true, body: [
                    full(refs.card, 'The prop being dropped. Click it to pick another one.'),
                    full(acts([
                        A.btn({ label: 'LIBRARY', icon: 'search', kind: 'ghost', onClick: pickPlaceModel }),
                        A.btn({
                            label: 'COPY FROM WORLD', icon: 'pipette', kind: 'ghost',
                            title: 'Use the same prop as something already in the map',
                            onClick: function () { A.send('mb:library', { op: 'eyedropper' }); }
                        })
                    ]), 'COPY FROM WORLD takes the prop you click on and makes it the one you drop.', true)
                ]
            });

            /*, placement, */
            refs.mode = A.seg({
                cls: 'wrap',
                options: [
                    { v: 'surface', label: 'ON THE GROUND', title: 'Drop on whatever the cursor hits' },
                    { v: 'free', label: 'FIXED HEIGHT', title: 'Hold a set height above the ground' },
                    { v: 'stack', label: 'ON TOP', title: 'Stack on top of the prop under the cursor' }
                ],
                value: p.mode,
                onChange: function (v) {
                    p.mode = v;
                    refs.zOffset.setDisabled(v === 'stack');
                    setRowHelp(refs.modeRow, PLACE_MODE_HELP[v] || '');
                    sync('place');
                }
            });
            refs.zOffset = A.num({
                value: p.zOffset, min: -50, max: 200, step: 0.05, dp: 2, unit: 'm',
                onChange: function (v) { p.zOffset = v; sync('place'); }
            });
            refs.zOffset.setDisabled(p.mode === 'stack');
            refs.heading = A.num({
                value: p.heading, min: -360, max: 360, step: 1, dp: 1, unit: '°',
                onChange: function (v) { p.heading = v; sync('place'); }
            });
            refs.modeRow = row('WHERE', refs.mode, PLACE_MODE_HELP[p.mode] || '');

            group({
                title: 'PLACEMENT', key: 'set', body: [
                    refs.modeRow,
                    row('HEIGHT', refs.zOffset,
                        'Raises or lowers the prop from where the cursor points.'),
                    row('FACING', refs.heading, 'Which way the prop looks, in degrees.', true)
                ]
            });

            /*, repeat, */
            refs.keepPlacing = A.toggle({
                value: p.keepPlacing,
                onChange: function (v) { p.keepPlacing = v; sync('place'); }
            });
            refs.minDist = A.num({
                value: p.minDist, min: 0, max: 25, step: 0.1, dp: 2, unit: 'm',
                onChange: function (v) { p.minDist = v; sync('place'); }
            });

            group({
                title: 'REPEAT', key: 'repeat', body: [
                    row('KEEP GOING', refs.keepPlacing,
                        'Stay in Place after each click instead of stopping at one prop.'),
                    row('TRAIL GAP', refs.minDist,
                        'While you hold the mouse and paint, props stay at least this far apart.', true)
                ]
            });

            /*, randomness, */
            refs.randomHeading = A.toggle({
                value: p.randomHeading,
                onChange: function (v) { p.randomHeading = v; refs.heading.setDisabled(v); sync('place'); }
            });
            refs.heading.setDisabled(p.randomHeading);
            refs.tilt = A.num({
                value: p.tilt, min: 0, max: 45, step: 0.5, dp: 1, unit: '°',
                onChange: function (v) { p.tilt = v; sync('place'); }
            });

            group({
                title: 'RANDOMNESS', key: 'rnd', adv: true, body: [
                    row('ANY FACING', refs.randomHeading, 'Turns every drop a random way.'),
                    row('RANDOM LEAN', refs.tilt,
                        'Leans each prop by up to this much, so a row never looks stamped out.')
                ]
            });

            refs.count = readout('count');
            refs.count.textContent = '0 DROPPED';
            foot([refs.count, howToBlock()]);
        },

        update: function (d) {
            if (!d) { return; }
            if (d.model && d.model !== P.place.model) {
                P.place.model = String(d.model).toLowerCase();
                paintModelCard();
            }
            if (refs.heading && d.heading !== undefined && !editing()) {
                P.place.heading = d.heading;
                refs.heading.setValue(d.heading, true);
            }
            if (refs.zOffset && d.zOffset !== undefined && !editing()) {
                P.place.zOffset = d.zOffset;
                refs.zOffset.setValue(d.zOffset, true);
            }
            if (refs.count && d.dropped !== undefined) {
                refs.count.textContent = A.fmt.int(d.dropped) + ' DROPPED';
            }
        }
    };

    /* ---------- 5.3 ARRAY ----------------------------------- */

    var ARRAY_MODES = [
        { v: 'line', label: 'LINE' },
        { v: 'grid', label: 'GRID' },
        { v: 'radial', label: 'CIRCLE' },
        { v: 'path', label: 'ALONG A PATH' },
        { v: 'stair', label: 'STAIRS' }
    ];

    /* What the shape IS. How to drag it is taught once, in HOW TO USE. */
    var ARRAY_MODE_HELP = {
        line: 'Copies follow a straight line.',
        grid: 'Copies fill rows and columns, like tiles.',
        radial: 'Copies sit on a ring around the middle.',
        path: 'Copies follow a line you draw on the ground.',
        stair: 'Copies climb one step at a time.'
    };

    var GAP_HELP = 'FIXED uses the gap you type. AUTO-FIT puts copies edge to edge, so fences and kerbs meet with no gap.';
    var PAD_HELP = 'Only used by AUTO-FIT. Adds or removes a little space between copies.';

    function arrayTotals(d) {
        var p = P.array, n, gap, len;
        d = d || {};
        if (p.mode === 'grid') {
            n = (d.count !== undefined) ? d.count : p.countX * p.countY;
            gap = (d.spacing !== undefined) ? d.spacing : p.spacingX;
            len = (d.length !== undefined) ? d.length : Math.max(0, p.countX - 1) * p.spacingX;
        } else if (p.mode === 'radial') {
            n = (d.count !== undefined) ? d.count : p.count;
            gap = (d.spacing !== undefined) ? d.spacing : 0;
            len = (d.length !== undefined) ? d.length
                : Math.abs(p.arcEnd - p.arcStart) * Math.PI / 180 * p.radius;
        } else if (p.mode === 'path') {
            n = (d.count !== undefined) ? d.count : 0;
            gap = (d.spacing !== undefined) ? d.spacing : p.pathSpacing;
            len = (d.length !== undefined) ? d.length : 0;
        } else if (p.mode === 'stair') {
            n = (d.count !== undefined) ? d.count : p.count;
            gap = (d.spacing !== undefined) ? d.spacing : p.run;
            len = (d.length !== undefined) ? d.length : Math.max(0, p.count - 1) * p.run;
        } else {
            n = (d.count !== undefined) ? d.count : p.count;
            gap = (d.spacing !== undefined) ? d.spacing : p.spacing;
            len = (d.length !== undefined) ? d.length : Math.max(0, n - 1) * gap;
        }
        return { n: Math.max(0, Math.round(n || 0)), gap: gap || 0, len: len || 0 };
    }

    function paintArrayReadout(d) {
        if (!refs.readout) { return; }
        var t = arrayTotals(d);
        refs.readout.textContent = A.fmt.int(t.n) + ' × ' + A.fmt.num(t.gap, 2) + ' m = ' + A.fmt.num(t.len, 2) + ' m';
        /* only Lua knows how many points the polyline has, never clear it locally */
        if (refs.points && d && d.points !== undefined) {
            refs.points.textContent = A.fmt.int(d.points) + (d.points === 1 ? ' POINT' : ' POINTS');
        }
        if (refs.capWarn) {
            var cap = (d && d.cap) || P.array.maxPerApply || 0;
            var over = !!(d && d.capped);
            refs.capWarn.classList.toggle('u-hidden', !over);
            if (over) {
                A.$('.callout-t', refs.capWarn).textContent =
                    'Only ' + A.fmt.int(cap) + ' copies fit in one go. Use fewer copies or a wider gap.';
            }
        }
    }

    /* Lua's dirVec, not a stored panel param: the heading is pushed as a
       one-key set so a later sync('array') can never replay a stale angle
       over a world drag. */
    var arrayHeading = 0;

    function directionRow() {
        refs.heading = A.num({
            value: Number(arrayHeading) || 0, min: -360, max: 360, step: 1, dp: 1, unit: '°',
            onChange: function (v) {
                arrayHeading = v;
                touch();
                A.send('mb:tool', { op: 'set', tool: 'array', params: { heading: v } });
            }
        });
        return row('DIRECTION', A.el('div', { cls: 'seedrow' }, [
            refs.heading,
            A.btn({
                label: 'FLIP', icon: 'refresh', kind: 'ghost',
                title: 'Send the copies the other way',
                onClick: function () { toolAction('reverse'); }
            })
        ]), 'Which way the copies go. Dragging the blue handle in the world sets this too.', true);
    }

    /* Replays the enable/disable bookkeeping the gap-mode segment does in its
       own onChange, needed when Lua flips gapMode behind the panel's back. */
    function applyGapMode() {
        var bounds = P.array.gapMode === 'bounds';
        if (refs.spacing) { refs.spacing.setDisabled(bounds); }
        if (refs.spacingX) { refs.spacingX.setDisabled(bounds); }
        if (refs.spacingY) { refs.spacingY.setDisabled(bounds); }
        if (refs.pathSpacing) { refs.pathSpacing.setDisabled(bounds); }
        if (refs.padding) { refs.padding.setDisabled(!bounds); }
    }

    function gapModeSeg(onFlip) {
        return A.seg({
            cls: 'wrap',
            options: [
                { v: 'spacing', label: 'FIXED', title: 'You set the gap' },
                { v: 'bounds', label: 'AUTO-FIT', title: 'Copies touch, edge to edge' }
            ],
            value: P.array.gapMode,
            onChange: function (v) {
                P.array.gapMode = v;
                onFlip(v);
                sync('array');
            }
        });
    }

    var ARRAY_MODE_REFS = [
        'points', 'heading', 'gapMode', 'spacing', 'spacingX', 'spacingY', 'pathSpacing',
        'padding', 'arcStart', 'arcEnd', 'run', 'rise', 'twist', 'radius', 'count',
        'countX', 'countY', 'stagger', 'faceCenter', 'alignPath'
    ];

    /* The shape decides which rows exist, so PATTERN and SPACING are refilled
       whenever it changes. The GROUPS never move: a builder who learned that
       the gap lives under SPACING finds it there in every shape. */
    function buildArrayLayout() {
        var p = P.array, host = refs.layout, gap = refs.gapHost;
        if (!host || !gap) { return; }
        A.clear(host);
        A.clear(gap);
        ARRAY_MODE_REFS.forEach(function (k) { refs[k] = null; });

        setRowHelp(refs.shapeRow, ARRAY_MODE_HELP[p.mode] || '');

        function n(key, o) {
            o = o || {};
            return A.num({
                value: p[key], min: o.min, max: o.max, step: o.step, dp: o.dp,
                unit: o.unit, label: o.label,
                onChange: function (v) { p[key] = v; paintArrayReadout(null); sync('array'); }
            });
        }

        if (p.mode === 'line') {
            refs.count = n('count', { min: 1, max: 500, step: 1, dp: 0 });
            refs.spacing = n('spacing', { min: 0.01, max: 100, step: 0.05, dp: 2, unit: 'm' });
            refs.padding = n('padding', { min: -5, max: 20, step: 0.01, dp: 3, unit: 'm' });
            refs.gapMode = gapModeSeg(function (v) {
                refs.spacing.setDisabled(v === 'bounds');
                refs.padding.setDisabled(v !== 'bounds');
            });
            refs.spacing.setDisabled(p.gapMode === 'bounds');
            refs.padding.setDisabled(p.gapMode !== 'bounds');

            host.appendChild(row('COPIES', refs.count, 'How many copies to make, the original included.'));
            host.appendChild(directionRow());

            gap.appendChild(row('SPACING', refs.gapMode, GAP_HELP));
            gap.appendChild(row('GAP', refs.spacing, 'The distance between one copy and the next.'));
            gap.appendChild(row('EXTRA GAP', refs.padding, PAD_HELP, true));

        } else if (p.mode === 'grid') {
            refs.countX = n('countX', { min: 1, max: 200, step: 1, dp: 0, label: 'X' });
            refs.countY = n('countY', { min: 1, max: 200, step: 1, dp: 0, label: 'Y' });
            refs.spacingX = n('spacingX', { min: 0.01, max: 100, step: 0.05, dp: 2, label: 'X' });
            refs.spacingY = n('spacingY', { min: 0.01, max: 100, step: 0.05, dp: 2, label: 'Y' });
            refs.padding = n('padding', { min: -5, max: 20, step: 0.01, dp: 3, unit: 'm' });
            refs.stagger = n('stagger', { min: 0, max: 1, step: 0.05, dp: 2 });
            refs.gapMode = gapModeSeg(function (v) {
                refs.spacingX.setDisabled(v === 'bounds');
                refs.spacingY.setDisabled(v === 'bounds');
                refs.padding.setDisabled(v !== 'bounds');
            });
            refs.spacingX.setDisabled(p.gapMode === 'bounds');
            refs.spacingY.setDisabled(p.gapMode === 'bounds');
            refs.padding.setDisabled(p.gapMode !== 'bounds');

            host.appendChild(row('COPIES', grid(2, [refs.countX, refs.countY]),
                'Copies across (X) and copies back (Y).'));
            host.appendChild(directionRow());

            gap.appendChild(row('SPACING', refs.gapMode, GAP_HELP));
            gap.appendChild(row('GAP', grid(2, [refs.spacingX, refs.spacingY]),
                'The gap across (X) and back (Y).'));
            gap.appendChild(row('EXTRA GAP', refs.padding, PAD_HELP, true));
            gap.appendChild(row('OFFSET ROWS', refs.stagger,
                'Pushes every second row sideways. 0.5 gives a brick pattern.', true));

        } else if (p.mode === 'radial') {
            refs.count = n('count', { min: 1, max: 360, step: 1, dp: 0 });
            refs.radius = n('radius', { min: 0.1, max: 200, step: 0.1, dp: 2, unit: 'm' });
            refs.arcStart = n('arcStart', { min: -360, max: 360, step: 1, dp: 1, label: 'FROM' });
            refs.arcEnd = n('arcEnd', { min: -360, max: 720, step: 1, dp: 1, label: 'TO' });
            refs.faceCenter = A.toggle({
                value: p.faceCenter,
                onChange: function (v) { p.faceCenter = v; sync('array'); }
            });

            host.appendChild(row('COPIES', refs.count, 'How many copies sit on the ring.'));

            gap.appendChild(row('RING SIZE', refs.radius, 'Distance from the middle to each copy.'));
            gap.appendChild(row('ARC', grid(2, [refs.arcStart, refs.arcEnd]),
                'Where the first and last copy sit. 0 to 360 makes a full ring.', true));
            gap.appendChild(row('FACE MIDDLE', refs.faceCenter,
                'Turns every copy to point at the centre of the ring.', true));

        } else if (p.mode === 'path') {
            refs.pathSpacing = n('pathSpacing', { min: 0.05, max: 100, step: 0.05, dp: 2, unit: 'm' });
            refs.padding = n('padding', { min: -5, max: 20, step: 0.01, dp: 3, unit: 'm' });
            refs.gapMode = gapModeSeg(function (v) {
                refs.pathSpacing.setDisabled(v === 'bounds');
                refs.padding.setDisabled(v !== 'bounds');
            });
            refs.pathSpacing.setDisabled(p.gapMode === 'bounds');
            refs.padding.setDisabled(p.gapMode !== 'bounds');
            refs.alignPath = A.toggle({
                value: p.alignPath,
                onChange: function (v) { p.alignPath = v; sync('array'); }
            });
            refs.points = readout('points');
            refs.points.textContent = '0 POINTS';

            host.appendChild(row('POINTS', A.el('div', { cls: 'pathbar' }, [
                refs.points,
                iconBtn('undo', 'Remove the last point', function () { toolAction('undoPoint'); }),
                iconBtn('trash', 'Start the path again', function () { toolAction('clearPoints'); }, 'danger')
            ]), 'Click on the ground to drop points. Two points make a line, more make a curve.'));
            host.appendChild(row('FOLLOW PATH', refs.alignPath,
                'Turns each copy to face along the path.', true));

            gap.appendChild(row('SPACING', refs.gapMode, GAP_HELP));
            gap.appendChild(row('GAP', refs.pathSpacing, 'The distance along the path between copies.'));
            gap.appendChild(row('EXTRA GAP', refs.padding, PAD_HELP, true));

        } else {
            refs.count = n('count', { min: 1, max: 200, step: 1, dp: 0 });
            refs.rise = n('rise', { min: -5, max: 5, step: 0.01, dp: 3, unit: 'm' });
            refs.run = n('run', { min: 0.01, max: 20, step: 0.01, dp: 3, unit: 'm' });
            refs.twist = n('twist', { min: -90, max: 90, step: 0.5, dp: 2, unit: '°' });

            host.appendChild(row('STEPS', refs.count, 'How many steps the staircase has.'));
            host.appendChild(directionRow());

            gap.appendChild(row('STEP HEIGHT', refs.rise, 'How much higher each step sits.'));
            gap.appendChild(row('STEP DEPTH', refs.run, 'How much further forward each step sits.'));
            gap.appendChild(row('TWIST', refs.twist, 'Turns each step a little. Use it for spiral stairs.', true));
        }

        if (refs.gPattern) { refs.gPattern.refresh(); }
        if (refs.gSpacing) { refs.gSpacing.refresh(); }
        paintArrayReadout(null);
        paintJoins();
    }

    defs.array = {
        label: 'ARRAY',
        icon: 'stack',
        key: '3',
        lead: 'Repeats the objects you have selected.',
        hint: 'Click an object in the world to choose what Array repeats',
        steps: ['SELECT', 'SHAPE', 'APPLY'],

        /* noselection | dragging | path | ready | applying, anything else
           counts as ready, so a new Lua phase can never dead-end the strip. */
        stepOf: function (d) {
            var ph = d && d.phase;
            if (ph === 'noselection') { return 1; }
            if (ph === 'applying') { return 3; }
            if (!hasArraySource(d)) { return 1; }
            if (ph === 'dragging') { return 2; }
            if (d && d.ready === false) { return 2; }
            if (d && d.ready === true) { return 3; }
            return 2;
        },

        gate: function (d) {
            var has = hasArraySource(d);
            if (refs.blocked) { refs.blocked.setShown(!has); }
            if (refs.applyBtn) {
                var ready = (d && d.ready !== undefined) ? !!d.ready : has;
                refs.applyBtn.setDisabled(!ready);
            }
        },

        howto: function () {
            var mode = P.array.mode;
            var pathMode = mode === 'path';
            /* The modifier wheels are the fastest way to work and were taught
               nowhere, the panel is the only place a first-timer will find them. */
            var shiftLabel = (mode === 'radial') ? 'Wider or narrower arc'
                : (mode === 'stair') ? 'Longer or shorter steps'
                    : 'More or less spacing';
            return [
                ['LMB', pathMode ? 'Drop a point on the ground' : 'Drag the blue handle to grow the array'],
                ['SCROLL', 'More or fewer copies'],
                ['SHIFT+SCROLL', shiftLabel],
                [bindOf('tool.apply', 'ENTER'), 'Place the copies for real'],
                [bindOf('shell.cancelTool', 'X'), 'Throw the preview away']
            ];
        },

        panel: function () {
            var p = P.array;

            refs.steps = stepStrip(defs.array.steps);
            refs.blocked = blockedCard({
                title: 'NOTHING SELECTED',
                text: 'Array repeats objects you have already placed, so it needs to know which ones. Pick at least one object first.',
                button: { label: 'PICK AN OBJECT', icon: 'cursor', onClick: goSelect },
                after: 'Pick your objects with the Select tool, then come back to Array. Clicking an object while Array is open works too.'
            });
            topBlock([lead(defs.array.lead), refs.steps, refs.blocked]);

            /*, pattern: the shape, then whatever that shape counts, */
            refs.modeSeg = A.seg({
                cls: 'wrap',
                options: ARRAY_MODES,
                value: p.mode,
                onChange: function (v) { p.mode = v; buildArrayLayout(); sync('array'); paintHowTo(); }
            });
            refs.shapeRow = row('SHAPE', refs.modeSeg, ARRAY_MODE_HELP[p.mode] || '');
            refs.layout = stack([]);
            refs.gapHost = stack([]);

            refs.gPattern = group({
                title: 'PATTERN', key: 'pattern', open: true, body: [refs.shapeRow, refs.layout]
            });
            refs.gSpacing = group({ title: 'SPACING', key: 'spacing', body: [refs.gapHost] });

            /*, per copy, */
            function delta(g, axis, o) {
                return A.num({
                    value: p[g][axis], label: axis.toUpperCase(),
                    min: o.min, max: o.max, step: o.step, dp: o.dp,
                    onChange: function (v) { p[g][axis] = v; sync('array'); }
                });
            }
            refs.rotX = delta('rotStep', 'x', { min: -180, max: 180, step: 0.5, dp: 2 });
            refs.rotY = delta('rotStep', 'y', { min: -180, max: 180, step: 0.5, dp: 2 });
            refs.rotZ = delta('rotStep', 'z', { min: -180, max: 180, step: 0.5, dp: 2 });
            refs.offX = delta('offStep', 'x', { min: -20, max: 20, step: 0.01, dp: 3 });
            refs.offY = delta('offStep', 'y', { min: -20, max: 20, step: 0.01, dp: 3 });
            refs.offZ = delta('offStep', 'z', { min: -20, max: 20, step: 0.01, dp: 3 });

            group({
                title: 'PER COPY', key: 'percopy', adv: true, body: [
                    row('TURN BY', grid(3, [refs.rotX, refs.rotY, refs.rotZ]),
                        'Degrees added to every copy after the first. Use it for fans and spirals.'),
                    row('MOVE BY', grid(3, [refs.offX, refs.offY, refs.offZ]),
                        'Metres added to every copy after the first.')
                ]
            });

            /*, randomness, */
            refs.jitterPos = A.num({
                value: p.jitterPos, min: 0, max: 10, step: 0.01, dp: 3, unit: 'm',
                onChange: function (v) { p.jitterPos = v; sync('array'); }
            });
            refs.jitterRot = A.num({
                value: p.jitterRot, min: 0, max: 180, step: 0.5, dp: 1, unit: '°',
                onChange: function (v) { p.jitterRot = v; sync('array'); }
            });
            refs.seed = A.num({
                value: p.seed, min: 0, max: 999999, step: 1, dp: 0,
                onChange: function (v) { p.seed = v; sync('array'); }
            });

            group({
                title: 'RANDOMNESS', key: 'rnd', adv: true, body: [
                    row('MOVE', refs.jitterPos,
                        'Nudges each copy by up to this much, so the row looks less perfect.'),
                    row('TURN', refs.jitterRot, 'Turns each copy by up to this much.'),
                    row('PATTERN', A.el('div', { cls: 'seedrow' }, [
                        refs.seed,
                        A.btn({ label: 'SHUFFLE', icon: 'dice', kind: 'ghost', onClick: reroll })
                    ]), 'The same number always gives the same random result. SHUFFLE tries another one.')
                ]
            });

            /*, output, */
            refs.readout = readout('big');
            refs.capWarn = callout('', 'warn');
            refs.capWarn.classList.add('u-hidden');
            refs.groundSnap = A.toggle({
                value: p.groundSnap,
                onChange: function (v) { p.groundSnap = v; sync('array'); }
            });
            refs.alignN = A.toggle({
                value: p.alignNormal,
                onChange: function (v) { p.alignNormal = v; sync('array'); }
            });
            refs.lockCount = A.toggle({
                value: !!p.lockCount,
                onChange: function (v) { p.lockCount = v; sync('array'); }
            });

            group({
                title: 'OUTPUT', key: 'output', body: [
                    full(refs.readout, 'Copies × gap = total length. Nothing is placed until you press APPLY.'),
                    /* an alert is not a control row: it carries its own width and
                       it is u-hidden until it has something to say, so wrapping it
                       in a row would reserve an empty 26px line for it */
                    refs.capWarn,
                    row('TO GROUND', refs.groundSnap, 'Drops every copy down onto the ground.', true),
                    row('MATCH SLOPE', refs.alignN, 'Tilts every copy to match the ground under it.', true),
                    row('LOCK COUNT', refs.lockCount,
                        'Keeps the number of copies fixed while you drag in the world.', true)
                ]
            });

            buildArrayLayout();

            refs.applyBtn = A.btn({ label: 'APPLY', icon: 'check', kind: 'primary', onClick: toolApply });
            foot([
                acts([
                    refs.applyBtn,
                    A.btn({ label: 'CANCEL', icon: 'x', kind: 'quiet', onClick: toolCancel })
                ]),
                howToBlock()
            ]);
        },

        update: function (d) {
            paintArrayReadout(d);
            if (d && d.heading !== undefined) { arrayHeading = d.heading; }
            if (!d || editing()) { return; }
            var p = P.array;
            if (refs.heading && d.heading !== undefined) { refs.heading.setValue(d.heading, true); }
            /* the world drag handle is authoritative while it is being dragged */
            if (d.count !== undefined && refs.count && p.mode !== 'grid' && p.mode !== 'path') {
                p.count = Math.round(d.count);
                refs.count.setValue(p.count, true);
            }
            /* grid keeps its counts in the drag handle too, mirror them back */
            if (p.mode === 'grid') {
                var q = d.params || {};
                var gx = (q.countX !== undefined) ? q.countX : d.countX;
                var gy = (q.countY !== undefined) ? q.countY : d.countY;
                if (gx !== undefined && refs.countX) {
                    p.countX = Math.round(gx);
                    refs.countX.setValue(p.countX, true);
                }
                if (gy !== undefined && refs.countY) {
                    p.countY = Math.round(gy);
                    refs.countY.setValue(p.countY, true);
                }
            }
            if (d.spacing !== undefined && p.gapMode === 'bounds') {
                if (p.mode === 'line' && refs.spacing) { refs.spacing.setValue(d.spacing, true); }
                if (p.mode === 'grid' && refs.spacingX) { refs.spacingX.setValue(d.spacing, true); }
                if (p.mode === 'path' && refs.pathSpacing) { refs.pathSpacing.setValue(d.spacing, true); }
            }
            if (d.radius !== undefined && refs.radius && p.mode === 'radial') {
                p.radius = d.radius;
                refs.radius.setValue(d.radius, true);
            }
            /* SHIFT+wheel also edits the spacings, the arc, the stair run and
               forces gapMode to 'spacing'. Lua ships the whole parameter table
               as `params`, mirror it, or the next panel edit pushes the stale
               numbers straight back over the wheel. */
            var qp = d.params;
            if (!qp) { return; }
            if (qp.gapMode !== undefined && qp.gapMode !== p.gapMode) {
                p.gapMode = qp.gapMode;
                if (refs.gapMode) { refs.gapMode.setValue(qp.gapMode, true); }
                applyGapMode();
            }
            if (qp.lockCount !== undefined && !!qp.lockCount !== !!p.lockCount) {
                p.lockCount = !!qp.lockCount;
                if (refs.lockCount) { refs.lockCount.setValue(p.lockCount, true); }
            }
            function mirror(key, ref, mode) {
                if (qp[key] === undefined || !refs[ref] || p.mode !== mode) { return; }
                p[key] = qp[key];
                refs[ref].setValue(qp[key], true);
            }
            /* in AUTO-FIT the spacing fields show Lua's COMPUTED gap (handled
               above), so only mirror the parameters when they are the input */
            if (p.gapMode !== 'bounds') {
                mirror('spacing', 'spacing', 'line');
                mirror('spacingX', 'spacingX', 'grid');
                mirror('spacingY', 'spacingY', 'grid');
                mirror('pathSpacing', 'pathSpacing', 'path');
            }
            mirror('arcEnd', 'arcEnd', 'radial');
            mirror('run', 'run', 'stair');
            mirror('twist', 'twist', 'stair');
        }
    };

    /* tool_array.lua can hold a source cluster the selection no longer has
       (click-to-pick), so its own flag wins whenever it has spoken. */
    function hasArraySource(d) {
        if (d && d.hasSource !== undefined) { return !!d.hasSource; }
        if (d && d.phase === 'noselection') { return false; }
        return selCount() > 0;
    }

    function reroll() {
        var t = current;
        if (!P[t] || P[t].seed === undefined) { return; }
        P[t].seed = Math.floor(Math.random() * 999999);
        if (refs.seed) { refs.seed.setValue(P[t].seed, true); }
        sync(t);
    }

    /* ---------- 5.4 SCATTER --------------------------------- */

    /* What the area IS. The gestures live in HOW TO USE, once. */
    var SCATTER_AREA_HELP = {
        brush: 'Props follow the cursor while you paint.',
        rect: 'Props fill a box you drag on the ground.',
        circle: 'Props fill a circle you drag from the middle.',
        poly: 'Props fill any shape you click out, corner by corner.'
    };

    function paletteTotal() {
        return P.scatter.palette.reduce(function (a, e) { return a + (Number(e.weight) || 0); }, 0);
    }

    function paintPalette() {
        var host = refs.pal;
        if (!host) { return; }
        A.clear(host);
        var list = P.scatter.palette;
        if (!list.length) {
            host.appendChild(note('NO PROPS CHOSEN YET'));
            return;
        }
        var total = paletteTotal() || 1;
        list.forEach(function (entry, i) {
            var share = A.el('span', { cls: 'pal-p u-mono', text: Math.round((entry.weight / total) * 100) + '%' });
            var w = A.num({
                value: entry.weight, min: 1, max: 999, step: 1, dp: 0, cls: 'pal-w',
                title: 'How often this prop is used compared with the others',
                onChange: function (v) {
                    entry.weight = v;
                    var t = paletteTotal() || 1;
                    A.$$('.pal-r', host).forEach(function (rowEl, j) {
                        var pEl = A.$('.pal-p', rowEl);
                        if (pEl) { pEl.textContent = Math.round((list[j].weight / t) * 100) + '%'; }
                    });
                    sync('scatter');
                }
            });
            host.appendChild(A.el('div', { cls: 'pal-r' }, [
                A.el('span', { cls: 'pal-n u-mono', text: entry.model.toUpperCase(), title: entry.model }),
                share,
                w,
                iconBtn('x', 'Remove ' + entry.model, function () {
                    list.splice(i, 1);
                    paintPalette();
                    sync('scatter');
                    paintCommon(feed('scatter'));
                }, 'danger')
            ]));
        });
    }

    function addToPalette(model) {
        if (!model) { return; }
        var list = P.scatter.palette, i;
        for (i = 0; i < list.length; i++) {
            if (list[i].model === model) {
                list[i].weight += 10;
                paintPalette();
                sync('scatter');
                paintCommon(feed('scatter'));
                return;
            }
        }
        list.push({ model: model, weight: 10 });
        paintPalette();
        sync('scatter');
        paintCommon(feed('scatter'));
    }

    function pickScatterProp() { requestModel('scatter palette', addToPalette); }

    Tools.addScatterModel = addToPalette;

    Tools.setModel = function (model) {
        if (!model) { return; }
        P.place.model = String(model).toLowerCase();
        if (current === 'place') {
            paintModelCard();
            sync('place');
            paintCommon(feed('place'));
        }
    };

    function paintScatterCount(d) {
        if (!refs.readout) { return; }
        var n = (d && d.count !== undefined) ? Math.round(d.count) : 0;
        var cap = (d && d.cap) || P.scatter.maxPerApply || 0;
        var area = (d && d.area !== undefined) ? d.area : 0;
        refs.readout.textContent = A.fmt.int(n) + ' PROPS' + (area ? '  ·  ' + A.fmt.area(area) : '');
        if (refs.capWarn) {
            var over = cap > 0 && n >= cap;
            refs.capWarn.classList.toggle('u-hidden', !over);
            if (over) {
                A.$('.callout-t', refs.capWarn).textContent =
                    'Only ' + A.fmt.int(cap) + ' props fit in one go. Use a smaller area or a lower amount.';
            }
        }
        if (refs.points && d && d.points !== undefined) {
            refs.points.textContent = A.fmt.int(d.points) + (d.points === 1 ? ' CORNER' : ' CORNERS');
        }
    }

    /* The phases tool_scatter.lua reports, in the user's words. */
    var SCATTER_PHASE = {
        idle: 'READY',
        nopalette: 'CHOOSE A PROP FIRST',
        drawing: 'DRAWING THE AREA',
        building: 'WORKING OUT WHERE THE PROPS GO',
        painting: 'PAINTING',
        erasing: 'REMOVING',
        applying: 'PLACING THE PROPS',
        ready: 'READY',
        empty: 'NOTHING TO PLACE YET'
    };

    function paintScatterPhase(d) {
        if (!refs.phase) { return; }
        var phase = d && d.phase;
        refs.phase.textContent = SCATTER_PHASE[phase] || (phase ? String(phase).toUpperCase() : 'READY');
    }

    /* The brush is not a preview: painting drops real props as you go. Telling
       someone their work is pending until APPLY, while props appear under the
       cursor, is worse than saying nothing. */
    function paintCommitNote(kind) {
        setRowHelp(refs.outRow, (kind === 'brush')
            ? 'Painting places props straight away. APPLY stamps one full brush at the cursor.'
            : 'Nothing is placed for real until you press APPLY.');
    }

    function hasPalette(d) {
        if (d && d.hasPalette !== undefined) { return !!d.hasPalette; }
        return P.scatter.palette.length > 0;
    }

    defs.scatter = {
        label: 'SCATTER',
        icon: 'dots',
        key: '4',
        lead: 'Paints props over an area of ground.',
        hint: 'Choose at least one prop, then paint on the ground',
        steps: ['PROPS', 'AREA', 'APPLY'],

        /* nopalette | drawing | painting | erasing | building | ready | applying */
        stepOf: function (d) {
            if (!hasPalette(d)) { return 1; }
            var ph = d && d.phase;
            if (ph === 'applying') { return 3; }
            /* BRUSH places props the moment you paint, there is no third step
               to walk towards, so the strip must not light APPLY and imply the
               work is still pending. */
            if ((d && d.kind === 'brush') && !(d.placed > 0)) { return 2; }
            if (ph === 'drawing' || ph === 'building') { return 2; }
            if (ph === 'painting' || ph === 'erasing') { return 2; }
            if (d && d.ready === true) { return 3; }
            if (d && d.ready === false) { return 2; }
            return 2;
        },

        gate: function (d) {
            var has = hasPalette(d);
            if (refs.blocked) { refs.blocked.setShown(!has); }
            if (refs.applyBtn) {
                var ready = (d && d.ready !== undefined) ? !!d.ready : has;
                refs.applyBtn.setDisabled(!ready);
            }
        },

        howto: function () {
            var area = P.scatter.area;
            var poly = area === 'poly';
            var rows = [
                ['LMB', poly ? 'Click a corner of the area' : 'Hold and paint, or drag out the area'],
                ['ALT+LMB', 'Remove props again']
            ];
            /* Plain wheel only resizes the brush in BRUSH mode, promising it
               everywhere is how a panel teaches something that does not happen. */
            if (area === 'brush') { rows.push(['SCROLL', 'Bigger or smaller brush']); }
            rows.push(['SHIFT+SCROLL', 'More or fewer props per area']);
            rows.push(['CTRL+SCROLL', 'Keep props further apart']);
            rows.push([bindOf('tool.apply', 'ENTER'),
                area === 'brush' ? 'Stamp one full brush here' : 'Place the props for real']);
            return rows;
        },

        panel: function () {
            var p = P.scatter;

            refs.steps = stepStrip(defs.scatter.steps);
            refs.blocked = blockedCard({
                title: 'NO PROPS CHOSEN YET',
                text: 'Scatter paints props onto the ground, so it needs to know which props to use. Choose one or more to start.',
                button: { label: 'CHOOSE PROPS', icon: 'search', onClick: pickScatterProp },
                after: 'You can add as many as you like. Painting does nothing until at least one is chosen.'
            });
            topBlock([lead(defs.scatter.lead), refs.steps, refs.blocked]);

            /*, props, */
            refs.pal = A.el('div', { cls: 'pal' });
            paintPalette();

            group({
                title: 'PROPS', key: 'props', open: true, body: [
                    full(refs.pal,
                        'The number beside each prop is how often it shows up. 60 / 30 / 10 means the first prop appears six times as often as the last.'),
                    full(acts([
                        A.btn({ label: 'ADD PROP', icon: 'plus', kind: 'ghost', onClick: pickScatterProp }),
                        advOnly(A.btn({
                            label: 'COPY FROM WORLD', icon: 'pipette', kind: 'ghost',
                            title: 'Add the same prop as something already in the map',
                            /* `mode` tells Lua to answer without switching to Place. */
                            onClick: function () { A.send('mb:library', { op: 'eyedropper', mode: 'scatter' }); }
                        }))
                    ]), 'COPY FROM WORLD adds the prop you click on in the map.')
                ]
            });

            /*, area, */
            refs.area = A.seg({
                cls: 'wrap',
                options: [
                    { v: 'brush', label: 'BRUSH' },
                    { v: 'rect', label: 'RECTANGLE' },
                    { v: 'circle', label: 'CIRCLE' },
                    { v: 'poly', label: 'POLYGON' }
                ],
                value: p.area,
                onChange: function (v) {
                    p.area = v;
                    refs.brushRow.classList.toggle('u-hidden', v !== 'brush');
                    refs.polyRow.classList.toggle('u-hidden', v !== 'poly');
                    setRowHelp(refs.areaRow, SCATTER_AREA_HELP[v] || '');
                    paintCommitNote(v);
                    sync('scatter');
                    paintHowTo();
                    paintJoins();
                }
            });
            refs.brushRadius = A.num({
                value: p.brushRadius, min: 0.5, max: 60, step: 0.25, dp: 2, unit: 'm',
                onChange: function (v) { p.brushRadius = v; sync('scatter'); }
            });
            refs.points = readout('points');
            refs.points.textContent = '0 CORNERS';

            refs.areaRow = row('AREA', refs.area, SCATTER_AREA_HELP[p.area] || '');
            refs.brushRow = row('BRUSH SIZE', refs.brushRadius,
                'How wide the painted band is. Scrolling in the world changes it too.');
            refs.polyRow = row('CORNERS', A.el('div', { cls: 'pathbar' }, [
                refs.points,
                iconBtn('undo', 'Remove the last corner', function () { toolAction('undoPoint'); }),
                iconBtn('trash', 'Start the shape again', function () { toolAction('clearPoints'); }, 'danger')
            ]), 'Click on the ground to place each corner of the shape.');
            refs.brushRow.classList.toggle('u-hidden', p.area !== 'brush');
            refs.polyRow.classList.toggle('u-hidden', p.area !== 'poly');

            group({
                title: 'AREA', key: 'area', body: [refs.areaRow, refs.brushRow, refs.polyRow]
            });

            /*, amount, */
            refs.spacingMode = A.seg({
                options: [
                    { v: 'density', label: 'BY AMOUNT' },
                    { v: 'spacing', label: 'BY DISTANCE' }
                ],
                value: p.spacingMode,
                onChange: function (v) {
                    p.spacingMode = v;
                    refs.density.setDisabled(v !== 'density');
                    refs.spacing.setDisabled(v !== 'spacing');
                    sync('scatter');
                }
            });
            refs.density = A.num({
                value: p.density, min: 0.1, max: 400, step: 0.5, dp: 1,
                onChange: function (v) { p.density = v; sync('scatter'); }
            });
            refs.density.setDisabled(p.spacingMode !== 'density');
            refs.spacing = A.num({
                value: p.spacing, min: 0.1, max: 60, step: 0.05, dp: 2, unit: 'm',
                onChange: function (v) { p.spacing = v; sync('scatter'); }
            });
            refs.spacing.setDisabled(p.spacingMode !== 'spacing');
            refs.minDist = A.num({
                value: p.minDist, min: 0, max: 30, step: 0.05, dp: 2, unit: 'm',
                onChange: function (v) { p.minDist = v; sync('scatter'); }
            });
            refs.flow = A.slider({
                value: p.flow, min: 1, max: 40, step: 1, dp: 0,
                onInput: function (v) { p.flow = v; sync('scatter'); }
            });

            group({
                title: 'AMOUNT', key: 'amount', body: [
                    row('HOW MANY', refs.density,
                        'Props per 100 m², about a ten by ten metre patch. Higher means thicker cover.'),
                    row('SET BY', refs.spacingMode,
                        'BY AMOUNT uses props per 100 m². BY DISTANCE puts one prop every so many metres.', true),
                    row('EVERY', refs.spacing, 'Used by BY DISTANCE. One prop every this many metres.', true),
                    row('KEEP APART', refs.minDist,
                        'No prop lands closer than this to another one. Raise it to stop props overlapping.', true),
                    row('PAINT SPEED', refs.flow,
                        'How fast the brush drops props while you hold the mouse.', true)
                ]
            });

            /*, placement rules, */
            refs.rotMode = A.seg({
                cls: 'wrap',
                options: [
                    { v: 'random', label: 'ANY WAY' },
                    { v: 'aligned', label: 'ALL THE SAME' },
                    { v: 'radial', label: 'AWAY FROM CENTRE' }
                ],
                value: p.rotMode,
                onChange: function (v) {
                    p.rotMode = v;
                    refs.headingRow.classList.toggle('u-hidden', v !== 'aligned');
                    sync('scatter');
                }
            });
            refs.heading = A.num({
                value: p.heading, min: -360, max: 360, step: 1, dp: 1, unit: '°',
                onChange: function (v) { p.heading = v; sync('scatter'); }
            });
            refs.zOffset = A.num({
                value: p.zOffset, min: -10, max: 10, step: 0.01, dp: 3, unit: 'm',
                onChange: function (v) { p.zOffset = v; sync('scatter'); }
            });
            refs.slopeMax = A.num({
                value: p.slopeMax, min: 0, max: 89, step: 1, dp: 0, unit: '°',
                onChange: function (v) { p.slopeMax = v; sync('scatter'); }
            });
            refs.alignN = A.toggle({
                value: p.alignNormal,
                onChange: function (v) { p.alignNormal = v; sync('scatter'); }
            });
            refs.avoidWater = A.toggle({
                value: p.avoidWater,
                onChange: function (v) { p.avoidWater = v; sync('scatter'); }
            });
            refs.headingRow = row('ANGLE', refs.heading, 'The one angle every prop is turned to.');
            refs.headingRow.classList.toggle('u-hidden', p.rotMode !== 'aligned');

            group({
                title: 'PLACEMENT', key: 'rules', adv: true, body: [
                    row('FACING', refs.rotMode,
                        'ANY WAY turns each prop randomly. ALL THE SAME uses one angle. AWAY FROM CENTRE points them outwards.'),
                    refs.headingRow,
                    row('HEIGHT', refs.zOffset, 'Raises or lowers every prop from the ground.'),
                    row('MAX SLOPE', refs.slopeMax, 'Ground steeper than this is left empty.'),
                    row('MATCH SLOPE', refs.alignN, 'Tilts props to match the ground under them.'),
                    row('NO WATER', refs.avoidWater, 'Never places a prop on water.')
                ]
            });

            /*, randomness, */
            refs.rotJitter = A.num({
                value: p.rotJitter, min: 0, max: 180, step: 1, dp: 0, unit: '°',
                onChange: function (v) { p.rotJitter = v; sync('scatter'); }
            });
            refs.zJitter = A.num({
                value: p.zJitter, min: 0, max: 10, step: 0.01, dp: 3, unit: 'm',
                onChange: function (v) { p.zJitter = v; sync('scatter'); }
            });
            refs.seed = A.num({
                value: p.seed, min: 0, max: 999999, step: 1, dp: 0,
                onChange: function (v) { p.seed = v; sync('scatter'); }
            });

            group({
                title: 'RANDOMNESS', key: 'rnd', adv: true, body: [
                    row('TURN', refs.rotJitter,
                        'Turns each prop by up to this much on top of the choice above.'),
                    row('HEIGHT', refs.zJitter, 'Raises or lowers each prop by up to this much.'),
                    row('PATTERN', A.el('div', { cls: 'seedrow' }, [
                        refs.seed,
                        A.btn({ label: 'SHUFFLE', icon: 'dice', kind: 'ghost', onClick: reroll })
                    ]), 'The same number always gives the same layout. SHUFFLE tries another one.')
                ]
            });

            /*, output, */
            refs.readout = readout('big');
            /* Was a bare <p> stacked straight under the readout, two unlabelled
               text blocks with no control between them, which is the exact wall
               this pass exists to remove. It goes through the row grammar like
               everything else now, so it reads as a labelled value. */
            refs.phase = A.el('span', { cls: 'ro u-mono' });
            refs.capWarn = callout('', 'warn');
            refs.capWarn.classList.add('u-hidden');
            refs.maxPerApply = A.num({
                value: p.maxPerApply, min: 1, max: 4000, step: 10, dp: 0,
                onChange: function (v) { p.maxPerApply = v; sync('scatter'); }
            });
            refs.outRow = full(refs.readout, 'Nothing is placed for real until you press APPLY.');

            group({
                title: 'OUTPUT', key: 'output', body: [
                    refs.outRow,
                    row('STATUS', refs.phase, 'What Scatter is doing right now.', true),
                    refs.capWarn,
                    row('MOST IN ONE GO', refs.maxPerApply,
                        'Safety limit on how many props a single APPLY may place.', true),
                    full(acts([
                        A.btn({
                            label: 'CLEAR AREA', icon: 'eraser', kind: 'danger',
                            title: 'Remove every prop inside the area you drew',
                            onClick: function () { toolAction('clearArea'); }
                        })
                    ]), 'Removes every prop inside the area you drew.', true)
                ]
            });

            paintScatterCount(null);
            paintScatterPhase(null);
            paintCommitNote(P.scatter.area);

            refs.applyBtn = A.btn({ label: 'APPLY', icon: 'check', kind: 'primary', onClick: toolApply });
            foot([
                acts([
                    refs.applyBtn,
                    A.btn({ label: 'CANCEL', icon: 'x', kind: 'quiet', onClick: toolCancel })
                ]),
                howToBlock()
            ]);
        },

        update: function (d) {
            paintScatterCount(d);
            paintScatterPhase(d);
            if (d && d.kind) { paintCommitNote(d.kind); }
            if (!d) { return; }
            /* Lua echoes the palette it is really using; adopt it only when the
               panel has none, so a rebuilt panel is never left empty. */
            if (Array.isArray(d.palette) && d.palette.length && !P.scatter.palette.length) {
                P.scatter.palette = d.palette.map(function (e) {
                    return { model: String(e.model || e.name || '').toLowerCase(), weight: Number(e.weight) || 10 };
                }).filter(function (e) { return e.model; });
                paintPalette();
            }
            if (editing()) { return; }
            /* SCROLL sizes the brush, SHIFT+SCROLL the density and CTRL+SCROLL
               the spacing, all in Lua. Mirror what comes back, or the next
               panel edit pushes the stale numbers over the wheel. */
            var p = P.scatter;
            function mirror(key, ref) {
                if (d[key] === undefined || !refs[ref]) { return; }
                p[key] = d[key];
                refs[ref].setValue(d[key], true);
            }
            mirror('brushRadius', 'brushRadius');
            mirror('density', 'density');
            mirror('spacing', 'spacing');
            mirror('minDist', 'minDist');
            mirror('seed', 'seed');
            if (d.spacingMode !== undefined && d.spacingMode !== p.spacingMode && refs.spacingMode) {
                p.spacingMode = d.spacingMode;
                refs.spacingMode.setValue(d.spacingMode, true);
                if (refs.density) { refs.density.setDisabled(d.spacingMode !== 'density'); }
                if (refs.spacing) { refs.spacing.setDisabled(d.spacingMode !== 'spacing'); }
            }
        }
    };

    /* ---------- 5.5 LIGHT ----------------------------------- */

    var ANIMS = [
        { v: 'none', label: 'STEADY' },
        { v: 'flicker', label: 'FLICKER' },
        { v: 'pulse', label: 'PULSE' },
        { v: 'strobe', label: 'STROBE' },
        { v: 'candle', label: 'CANDLE' }
    ];

    function lightSelId() {
        var L = A.state.lights;
        if (!L) { return null; }
        return (L.selected === undefined || L.selected === null) ? null : L.selected;
    }

    function lightSel() {
        var id = lightSelId();
        if (id === null) { return null; }
        var list = (A.state.lights && A.state.lights.list) || [];
        for (var i = 0; i < list.length; i++) { if (list[i].id === id) { return list[i]; } }
        return null;
    }

    /* Values shown by the panel: the selected light, else the "next light" template. */
    function lightModel() {
        var l = lightSel();
        if (!l) { return P.light; }
        var out = clone(P.light);
        Object.keys(out).forEach(function (k) {
            if (l[k] !== undefined && l[k] !== null) { out[k] = clone(l[k]); }
        });
        return out;
    }

    var lightPatch = null;
    var lightPatchId = null;

    var flushLight = A.debounce(function () {
        if (lightPatchId === null || !lightPatch) { return; }
        var id = lightPatchId, patch = lightPatch;
        lightPatch = null;
        A.send('mb:light', { op: 'update', id: id, patch: patch });
    }, 60);

    function lightSet(key, value) {
        P.light[key] = value;                  /* the template always inherits the last edit */
        touch();
        var id = lightSelId();
        if (id === null) { sync('light'); return; }
        if (lightPatchId !== id) {
            if (lightPatch && lightPatchId !== null) {
                A.send('mb:light', { op: 'update', id: lightPatchId, patch: lightPatch });
            }
            lightPatchId = id;
            lightPatch = null;
        }
        if (!lightPatch) { lightPatch = {}; }
        lightPatch[key] = value;
        flushLight();
    }

    /* True while tool_light.lua waits for the world click that picks the
       object to attach to, it clears the phase in its own feedback. */
    var attachPhase = false;

    function paintLightTarget() {
        if (!refs.target) { return; }
        var l = lightSel();
        var n = ((A.state.lights && A.state.lights.list) || []).length;
        refs.target.textContent = l
            ? 'EDITING ' + String(l.name || ('LIGHT ' + l.id)).toUpperCase() + '  ·  ' + A.fmt.int(n) + ' IN SCENE'
            : 'NEW LIGHT  ·  ' + A.fmt.int(n) + ' IN SCENE';
        refs.target.classList.toggle('live', !!l);
        setRowHelp(refs.targetRow, l
            ? 'You are changing the light you clicked. Every change shows up straight away.'
            : 'Nothing is selected, so these settings are for the next light you place.');
        if (refs.attachBtn) {
            var attached = !!(l && l.attachTo);
            refs.attachBtn.setLabel(attachPhase ? 'CLICK THE OBJECT' : (attached ? 'ATTACHED' : 'ATTACH TO OBJECT'));
            refs.attachBtn.setDisabled(!l);
            refs.detachBtn.setDisabled(!attached);
            refs.dupBtn.setDisabled(!l);
            refs.delBtn.setDisabled(!l);
            refs.newBtn.setDisabled(!l);
        }
    }

    function paintSpotRows() {
        var spot = (refs.type ? refs.type.getValue() : P.light.type) === 'spot';
        if (refs.gBeam) {
            refs.gBeam.classList.toggle('u-hidden', !spot);
            paintJoins();
        }
    }

    defs.light = {
        label: 'LIGHT',
        icon: 'bulb',
        key: '5',
        lead: 'Adds lamps and glows to the map.',
        hint: 'Click to place a light, or click a light you already placed to change it',
        steps: ['PLACE ONE', 'ADJUST IT'],

        stepOf: function () {
            return lightSel() ? 2 : 1;
        },

        howto: function () {
            return [
                ['LMB', 'Place a light where the cursor points'],
                ['LMB', 'Click a light you placed to change it'],
                ['SCROLL', 'How far the light reaches'],
                ['ALT+LMB', 'Delete the light under the cursor'],
                [bindOf('light.nightPreview', 'SHIFT+N'), 'Switch between night and day']
            ];
        },

        panel: function () {
            var m = lightModel();

            refs.steps = stepStrip(defs.light.steps);
            topBlock([lead(defs.light.lead), refs.steps]);

            /*, which light, */
            refs.target = readout('target');
            /* The sentence is rewritten by paintLightTarget on every push, but
               A.row only builds the helper element when it is given text, so it
               is seeded here rather than left empty. */
            refs.targetRow = full(refs.target,
                'Nothing is selected, so these settings are for the next light you place.');
            refs.newBtn = A.btn({
                label: 'NEW', icon: 'plus', kind: 'ghost',
                title: 'Stop editing this light and set up the next one',
                onClick: function () { A.send('mb:light', { op: 'select', id: null }); }
            });
            refs.dupBtn = A.btn({
                label: 'DUPLICATE', icon: 'duplicate', kind: 'ghost',
                onClick: function () {
                    var id = lightSelId();
                    if (id !== null) { A.send('mb:light', { op: 'duplicate', id: id }); }
                }
            });
            refs.delBtn = A.btn({
                label: 'DELETE', icon: 'trash', kind: 'danger',
                onClick: function () {
                    var id = lightSelId();
                    if (id !== null) { A.send('mb:light', { op: 'delete', id: id }); }
                }
            });
            refs.type = A.seg({
                options: [
                    { v: 'point', label: 'ALL ROUND', icon: 'circle' },
                    { v: 'spot', label: 'BEAM', icon: 'zap' }
                ],
                value: m.type,
                onChange: function (v) { lightSet('type', v); paintSpotRows(); }
            });
            refs.enabled = A.toggle({
                title: 'Switch this light off without deleting it',
                value: m.enabled !== false,
                onChange: function (v) { lightSet('enabled', v); }
            });
            refs.night = A.toggle({
                title: 'Hold the world at night so you can see what the light really does',
                value: !!nightPreview,
                onChange: function (v) { setNightPreview(v); }
            });

            group({
                title: 'WHICH LIGHT', key: 'target', open: true, body: [
                    refs.targetRow,
                    row('NIGHT VIEW', refs.night,
                        'Lights are invisible in daylight. This holds the world at night so you can see them, it turns on by itself when you open this tool during the day.'),
                    full(acts([refs.newBtn, refs.dupBtn, refs.delBtn]),
                        'NEW stops editing this light and sets up the next one.')
                ]
            });

            /*, the look: kind, colour, reach, brightness. Everything a light
                 needs to be right, in one open group., */
            refs.color = A.color({
                value: m.rgb,
                onChange: function (rgb) { lightSet('rgb', rgb); }
            });

            var presets = (A.state.config && A.state.config.lightPresets) || [];
            var presetRow = null;
            if (Array.isArray(presets) && presets.length) {
                presetRow = full(A.el('div', { cls: 'lit-presets' }, presets.map(function (pr) {
                    return A.chip(String(pr.label || pr.name || 'PRESET').toUpperCase(), {
                        icon: 'bulb',
                        title: 'Set this light up like a ' + (pr.label || pr.name || 'preset'),
                        onClick: function () {
                            ['rgb', 'range', 'intensity', 'falloff', 'inner', 'outer', 'hardness',
                                'anim', 'animSpeed', 'animAmount', 'shadow', 'type'].forEach(function (k) {
                                    if (pr[k] === undefined || pr[k] === null) { return; }
                                    lightSet(k, clone(pr[k]));
                                });
                            refreshLightControls(lightModel());
                        }
                    });
                })), 'A ready-made colour. Click one and the light takes it straight away.');
            }

            refs.range = A.num({
                value: m.range, min: 0.5, max: 200, step: 0.5, dp: 2, unit: 'm',
                onChange: function (v) { lightSet('range', v); }
            });
            refs.intensity = A.num({
                value: m.intensity, min: 0, max: 20, step: 0.05, dp: 2, unit: '×',
                onChange: function (v) { lightSet('intensity', v); }
            });
            refs.falloff = A.num({
                value: m.falloff, min: 0, max: 20, step: 0.05, dp: 2,
                onChange: function (v) { lightSet('falloff', v); }
            });

            group({
                title: 'THE LIGHT ITSELF', key: 'look', open: true, body: [
                    row('KIND', refs.type,
                        'ALL ROUND glows in every direction. BEAM points one way, like a spotlight.'),
                    full(refs.color, 'The colour the light throws.'),
                    presetRow,
                    row('REACH', refs.range, 'How far the light carries, in metres.'),
                    row('BRIGHTNESS', refs.intensity, 'How strong the light is.'),
                    row('SWITCHED ON', refs.enabled, 'Turns this light off without deleting it.', true),
                    row('FADE', refs.falloff, 'Higher numbers make the light fade out faster.', true)
                ]
            });

            /*, beam shape, spotlights only, */
            refs.inner = A.num({
                value: m.inner, min: 0, max: 90, step: 0.5, dp: 1, unit: '°',
                onChange: function (v) { lightSet('inner', v); }
            });
            refs.outer = A.num({
                value: m.outer, min: 0.5, max: 90, step: 0.5, dp: 1, unit: '°',
                onChange: function (v) { lightSet('outer', v); }
            });
            refs.hardness = A.slider({
                value: m.hardness, min: 0, max: 1, step: 0.01,
                onInput: function (v) { lightSet('hardness', v); }
            });

            refs.gBeam = group({
                title: 'BEAM', key: 'beam', adv: true, body: [
                    row('INNER CONE', refs.inner, 'The bright middle of the beam, in degrees.'),
                    row('OUTER CONE', refs.outer, 'The full width of the beam. Aim it with the rotate handle.'),
                    row('EDGE', refs.hardness, 'How sharp the edge of the beam is.')
                ]
            });
            paintSpotRows();

            /*, movement, */
            refs.anim = A.seg({
                cls: 'wrap',
                options: ANIMS,
                value: m.anim,
                onChange: function (v) {
                    lightSet('anim', v);
                    refs.animSpeed.setDisabled(v === 'none');
                }
            });
            refs.animSpeed = A.num({
                value: m.animSpeed, min: 0.05, max: 20, step: 0.05, dp: 2, unit: 'hz',
                onChange: function (v) { lightSet('animSpeed', v); }
            });
            refs.animAmount = A.slider({
                value: m.animAmount, min: 0, max: 1, step: 0.01,
                onInput: function (v) { lightSet('animAmount', v); }
            });
            refs.animSpeed.setDisabled(m.anim === 'none');
            refs.shadow = A.toggle({
                value: !!m.shadow,
                onChange: function (v) { lightSet('shadow', v); }
            });

            group({
                title: 'MOVEMENT', key: 'movement', adv: true, body: [
                    row('MOVEMENT', refs.anim,
                        'Makes the light flicker, pulse or strobe instead of standing still.'),
                    row('SPEED', refs.animSpeed, 'How fast the movement runs.'),
                    row('AMOUNT', refs.animAmount, 'How far the brightness swings while it moves.'),
                    row('SHADOWS', refs.shadow, 'Casts shadows. It costs performance.')
                ]
            });

            /*, attach, */
            refs.attachBtn = A.btn({
                label: 'ATTACH TO OBJECT', icon: 'link', kind: 'ghost',
                title: 'Then click an object, the light follows it from then on',
                onClick: function () {
                    var id = lightSelId();
                    if (id === null) { A.toast('Click a light first', 'warn'); return; }
                    /* arms the attach-pick phase in tool_light.lua: the next
                       world click raycasts the object and does the attaching */
                    attachPhase = true;
                    paintLightTarget();
                    toolAction('attachPick', { id: id });
                    A.toast('Click the object to attach the light to', 'info');
                }
            });
            refs.detachBtn = A.btn({
                label: 'DETACH', icon: 'unlink', kind: 'ghost',
                onClick: function () {
                    var id = lightSelId();
                    if (id !== null) { A.send('mb:light', { op: 'detach', id: id }); }
                }
            });
            refs.copyAll = A.btn({
                label: 'COPY SETTINGS TO ALL', icon: 'copy', kind: 'ghost',
                title: 'Make every light in the map look like this one',
                onClick: function () {
                    A.confirm('Copy to every light?',
                        'Colour, reach, brightness, falloff, cone and movement will be applied to all lights in the scene.')
                        .then(function (ok) {
                            if (!ok) { return; }
                            A.send('mb:light', { op: 'copyToAll', id: lightSelId(), patch: clone(P.light) });
                        });
                }
            });

            group({
                title: 'ATTACH', key: 'attach', adv: true, body: [
                    full(acts([refs.attachBtn, refs.detachBtn]),
                        'Attaching makes the light follow an object, for example a lamp post you can still move.'),
                    full(acts([refs.copyAll]),
                        'Gives every light in the map the settings of this one.')
                ]
            });

            foot([howToBlock()]);
            paintLightTarget();
        },

        update: function (d) {
            if (!d) { return; }
            if (d.attachPhase !== undefined) { attachPhase = !!d.attachPhase; }
            /* With nothing selected the wheel edits Lua's template, mirror it
               back or the next lightSet() would push the stale values over it.
               A selected light travels in the 'lights' push instead. */
            if (d.template && lightSelId() === null && !editing()) {
                /* only the keys the panel owns, rot, layer and dropOffset stay
                   Lua's business and must not start riding the wire back */
                Object.keys(P.light).forEach(function (k) {
                    var v = d.template[k];
                    if (v !== undefined && v !== null) { P.light[k] = clone(v); }
                });
                refreshLightControls(lightModel());
                return;
            }
            paintLightTarget();
        }
    };

    function refreshLightControls(m) {
        if (current !== 'light' || !refs.type) { return; }
        refs.type.setValue(m.type, true);
        refs.color.setValue(m.rgb, true);
        refs.range.setValue(m.range, true);
        refs.intensity.setValue(m.intensity, true);
        refs.falloff.setValue(m.falloff, true);
        refs.inner.setValue(m.inner, true);
        refs.outer.setValue(m.outer, true);
        refs.hardness.setValue(m.hardness, true);
        refs.anim.setValue(m.anim, true);
        refs.animSpeed.setValue(m.animSpeed, true);
        refs.animAmount.setValue(m.animAmount, true);
        refs.shadow.setValue(!!m.shadow, true);
        refs.enabled.setValue(m.enabled !== false, true);
        refs.animSpeed.setDisabled(m.anim === 'none');
        paintSpotRows();
        paintLightTarget();
    }

    var nightPreview = false;

    function setNightPreview(on) {
        nightPreview = !!on;
        A.send('mb:env', { preview: nightPreview });
        if (refs.night && refs.night.getValue() !== nightPreview) {
            refs.night.setValue(nightPreview, true);
        }
        A.toast(nightPreview ? 'Night preview on' : 'World time restored', 'info');
    }

    Tools.nightPreview = function () { return nightPreview; };

    /* ---------- 5.6 PREFAB ---------------------------------- */

    var prefabSig = null;

    /* ⚠ Rebuilt ONLY when the list really changed.
       The prefab tool pushes its feedback every 150 ms, and `update` called
       this on every one of them, clearing and re-appending the whole list
       seven times a second. That is what the flicker was: the rows were being
       destroyed and recreated under the cursor, which also ate hover states and
       made the buttons hard to hit. A prefab list only changes when somebody
       saves, renames or deletes one, so the contents are signed and compared. */
    function paintPrefabs(force) {
        var host = refs.list;
        if (!host) { return; }
        var list = A.state.prefabs || [];
        var sig = list.map(function (p) {
            return [p.id, p.name, p.count, p.by].join('');
        }).join('');
        if (!force && sig === prefabSig) { return; }
        prefabSig = sig;

        A.clear(host);
        if (!list.length) {
            host.appendChild(note('NO PREFABS SAVED YET'));
            return;
        }
        list.forEach(function (pf) {
            var meta = A.fmt.int(pf.count || 0) + (Math.abs(pf.count) === 1 ? ' OBJECT' : ' OBJECTS') +
                (pf.by ? '  ·  ' + String(pf.by).toUpperCase() : '');
            host.appendChild(A.el('div', { cls: 'pf-r' }, [
                A.el('div', { cls: 'pf-t' }, [
                    A.el('span', { cls: 'pf-n', text: pf.name || 'Prefab' }),
                    A.el('span', { cls: 'pf-m u-mono', text: meta })
                ]),
                A.el('div', { cls: 'pf-a' }, [
                    iconBtn('cube', 'Drop this prefab in the world', function () {
                        A.send('mb:prefab', { op: 'place', id: pf.id });
                    }),
                    iconBtn('sliders', 'Rename this prefab', function () {
                        A.prompt('Rename prefab', 'Prefab name', pf.name || '').then(function (name) {
                            if (name) { A.send('mb:prefab', { op: 'rename', id: pf.id, name: name }); }
                        });
                    }),
                    iconBtn('trash', 'Delete this prefab', function () {
                        A.confirm('Delete prefab?', '"' + (pf.name || 'Prefab') + '" will be removed for everyone.')
                            .then(function (ok) {
                                if (ok) { A.send('mb:prefab', { op: 'delete', id: pf.id }); }
                            });
                    }, 'danger')
                ])
            ]));
        });
    }

    function savePrefab() {
        var name = refs.pfName ? refs.pfName.value.trim() : '';
        if (!name) {
            A.toast('Give the prefab a name first', 'warn');
            if (refs.pfName) { refs.pfName.focus(); }
            return;
        }
        if (!selCount()) {
            A.toast('Select the objects to save first', 'warn');
            return;
        }
        A.send('mb:prefab', { op: 'save', name: name });
        refs.pfName.value = '';
    }

    defs.prefab = {
        label: 'PREFAB',
        icon: 'group',
        key: '6',
        lead: 'A prefab is a group of objects saved as one piece, so you can drop the whole thing again later.',
        hint: 'Pick one below and click the world to drop it, or select objects and save a new one',
        steps: ['SELECT', 'NAME IT', 'SAVE'],

        /* The two halves are separate jobs, so the strip follows the one the
           builder is actually in: with something selected they are making a
           prefab, otherwise they are dropping one. */
        stepOf: function () {
            if (selCount() === 0) { return 1; }
            return (refs.pfName && refs.pfName.value.trim()) ? 3 : 2;
        },

        gate: function () {
            var none = selCount() === 0;
            if (refs.blocked) { refs.blocked.setShown(none); }
            if (refs.saveBtn) { refs.saveBtn.setDisabled(none); }
            if (refs.selOut) {
                refs.selOut.textContent = none
                    ? 'NOTHING SELECTED'
                    : (A.fmt.int(selCount()) + (selCount() === 1 ? ' OBJECT READY' : ' OBJECTS READY'));
                refs.selOut.classList.toggle('live', !none);
            }
        },

        howto: function () {
            return [
                ['LMB', 'Drop the prefab you picked'],
                [bindOf('shell.cancelTool', 'X'), 'Stop dropping'],
                [bindOf('edit.undo', 'CTRL+Z'), 'Undo the last drop']
            ];
        },

        panel: function () {
            refs.steps = stepStrip(defs.prefab.steps);
            topBlock([lead(defs.prefab.lead), refs.steps]);

            /* MAKING one comes first. It is the half that needs teaching, the
               library below is self-explanatory once there is something in it,
               and putting it on top left the "how do I make one" answer under
               a list the builder had no rows in yet. */
            refs.blocked = blockedCard({
                title: 'NOTHING SELECTED',
                text: 'A prefab is made out of a selection. Pick the objects you want to keep together, then come back.',
                button: { label: 'PICK OBJECTS', icon: 'cursor', onClick: goSelect },
                after: 'You can still drop the prefabs listed below without selecting anything.'
            });
            refs.selOut = readout('');
            refs.pfName = textField({ placeholder: 'NAME IT, THEN PRESS ENTER', onEnter: savePrefab });
            refs.saveBtn = A.btn({
                label: 'SAVE AS A NEW PREFAB', icon: 'save', kind: 'primary',
                onClick: savePrefab
            });

            group({
                title: 'MAKE ONE', key: 'save', open: true, body: [
                    refs.blocked,
                    full(refs.selOut, 'Everything selected right now goes into the prefab.'),
                    row('NAME', refs.pfName, 'How it will be listed below, for you and for everyone else on this server.'),
                    full(acts([refs.saveBtn]))
                ]
            });

            refs.list = A.el('div', { cls: 'pf' });

            group({
                title: 'DROP ONE', key: 'library', open: true, body: [
                    full(refs.list,
                        'Press the cube on a row to pick it up, then click in the world to drop it. The other two buttons rename and delete.'),
                    full(acts([
                        A.btn({
                            label: 'REFRESH', icon: 'refresh', kind: 'ghost',
                            onClick: function () { A.send('mb:prefab', { op: 'list' }); }
                        })
                    ]), 'Fetches the prefab list from the server again.', true)
                ]
            });

            foot([howToBlock()]);

            prefabSig = null;          /* refs.list is a brand-new node */
            paintPrefabs(true);
            A.send('mb:prefab', { op: 'list' });
        },

        update: function () { paintPrefabs(); }
    };

    /* ---------- 5.7 ERASE ----------------------------------- */

    function paintErase(d) {
        if (!refs.readout) { return; }
        /* SCROLL resizes the radius in Lua, mirror it back before the next
           panel edit pushes the stale value straight over the wheel. */
        if (d && !editing()) {
            if (d.radius !== undefined && refs.radius) {
                P.erase.radius = d.radius;
                refs.radius.setValue(d.radius, true);
            }
            if (d.areaMode !== undefined && refs.areaMode) {
                P.erase.areaMode = d.areaMode === true;
                refs.areaMode.setValue(P.erase.areaMode, true);
            }
            if (d.scope !== undefined && refs.scope) {
                P.erase.scope = (d.scope === 'same') ? 'same' : 'all';
                refs.scope.setValue(P.erase.scope, true);
            }
        }
        if (refs.matches) {
            var m = (d && d.matches) || 0;
            refs.matches.textContent = m
                ? (A.fmt.int(m) + (m === 1 ? ' PROP IN THE CIRCLE' : ' PROPS IN THE CIRCLE'))
                : 'NOTHING IN THE CIRCLE';
            refs.matches.classList.toggle('live', m > 0);
        }
        var removed = (d && d.removed !== undefined)
            ? d.removed
            : ((A.state.counts && A.state.counts.hides) || 0);
        refs.readout.textContent = A.fmt.int(removed) + (Math.abs(removed) === 1 ? ' PROP HIDDEN' : ' PROPS HIDDEN');
        if (refs.restoreBtn) { refs.restoreBtn.setDisabled(!removed); }
    }

    defs.erase = {
        label: 'ERASE',
        icon: 'eraser',
        key: '7',
        lead: 'Hides map props that are in your way, one at a time, or a whole circle of them.',
        hint: 'Click a map prop to hide it, or hold ALT to clear the circle',

        howto: function () {
            return [
                ['LMB', 'Hide the prop under the cursor'],
                ['ALT+LMB', 'Clear the whole circle, ground included'],
                ['SCROLL', 'Bigger or smaller circle'],
                [bindOf('edit.undo', 'CTRL+Z'), 'Bring the last one back']
            ];
        },

        panel: function () {
            var p = P.erase;

            topBlock([lead(defs.erase.lead)]);

            /* Lua clamps to 1 m, offering 0 here only makes the field snap. */
            refs.radius = A.num({
                value: p.radius, min: 1, max: 60, step: 0.25, dp: 2, unit: 'm',
                onChange: function (v) { p.radius = v; sync('erase'); }
            });
            refs.areaMode = A.toggle({
                value: p.areaMode,
                onChange: function (v) { p.areaMode = v; sync('erase'); }
            });
            /* The fix for "erase by area does not work" is this control existing
               at all: before, both the toggle and ALT ran the same same-model
               sweep, so clearing a corner left everything that was not a copy
               of whatever you happened to be pointing at still standing. */
            refs.scope = A.seg({
                /* No icons and short words: two segments share the control
                   column, and at the larger type "EVERYTHING" ellipsed. The
                   row label and the help line carry the meaning. */
                options: [
                    { v: 'all', label: 'ALL' },
                    { v: 'same', label: 'THIS PROP' }
                ],
                value: p.scope,
                onChange: function (v) { p.scope = v; sync('erase'); }
            });
            refs.matches = readout('');

            group({
                title: 'THE CIRCLE', key: 'target', open: true, body: [
                    row('CIRCLE SIZE', refs.radius,
                        'Scroll over the world to resize it without coming back here.'),
                    row('IT TAKES', refs.scope,
                        'ALL clears the circle of everything. THIS PROP keeps to copies of the one under the cursor, good for thinning out one kind of bush.'),
                    row('ALWAYS USE IT', refs.areaMode,
                        'Leave this off and the circle only runs while you hold ALT. Turn it on and every click uses it.'),
                    full(refs.matches,
                        'What the circle would take right now, so you can size it before you commit.')
                ]
            });

            refs.readout = readout('big');
            refs.restoreBtn = A.btn({
                label: 'BRING EVERYTHING BACK', icon: 'undo', kind: 'ghost',
                title: 'Show every prop you have hidden',
                onClick: function () {
                    A.confirm('Bring every prop back?', 'All hidden map props come back at once.')
                        .then(function (ok) { if (ok) { toolAction('restoreAll'); } });
                }
            });

            group({
                title: 'HIDDEN', key: 'hidden', body: [
                    full(refs.readout,
                        'Nothing is really deleted. Hidden props are stored with the map and can come back at any time.'),
                    full(acts([refs.restoreBtn]), 'Shows every prop you have hidden, all at once.', true)
                ]
            });

            foot([howToBlock()]);

            paintErase(null);
        },

        update: function (d) { paintErase(d); }
    };

    /* ---------- 5.7b AREA (tool id 'region') ----------------
       A desktop-style rubber band: drag a box on the SCREEN, work on what it
       caught. Moving is the gizmo's job (this tool does not block it), so the
       panel is only the catch, the block verbs, and GTA's own props. */

    var regionData = { phase: 'idle', count: 0, world: 0, boxed: false, reach: 80 };

    function paintRegion(d) {
        if (d) {
            ['phase', 'count', 'world', 'boxed', 'reach'].forEach(function (k) {
                if (d[k] !== undefined) { regionData[k] = d[k]; }
            });
            if (d.reach !== undefined) {
                P.region.reach = d.reach;
                if (refs.reach && !editing()) { refs.reach.setValue(d.reach, true); }
            }
        }
        if (!refs.readout) { return; }

        var n = regionData.count || 0;
        var w = regionData.world || 0;

        refs.readout.textContent = n
            ? (A.fmt.int(n) + (n === 1 ? ' OBJECT SELECTED' : ' OBJECTS SELECTED'))
            : (regionData.boxed ? 'THE BOX CAUGHT NOTHING' : 'NOTHING SELECTED');
        refs.readout.classList.toggle('live', n > 0);

        /* The map-prop line only exists when there is something to say. It is
           the answer to "I dragged a box over a street and it found nothing":
           the palm trees and benches belong to GTA until you take them. */
        if (refs.worldRow) { refs.worldRow.classList.toggle('u-hidden', w < 1); }
        if (refs.adoptRow) { refs.adoptRow.classList.toggle('u-hidden', w < 1); }
        if (refs.worldOut) {
            refs.worldOut.textContent = A.fmt.int(w)
                + (w === 1 ? ' MAP PROP IN THE BOX' : ' MAP PROPS IN THE BOX');
        }
        if (refs.adoptBtn) {
            refs.adoptBtn.setDisabled(w < 1);
            refs.adoptBtn.setLabel(w > 0 ? ('TAKE THE ' + A.fmt.int(w) + ' MAP PROPS') : 'TAKE THE MAP PROPS');
        }

        [refs.dupBtn, refs.delBtn, refs.groundBtn, refs.leftBtn, refs.rightBtn, refs.handBtn]
            .forEach(function (b) { if (b) { b.setDisabled(n < 1); } });
        if (refs.clearBtn) { refs.clearBtn.setDisabled(n < 1 && w < 1); }
    }

    defs.region = {
        label: 'AREA',
        icon: 'square',
        key: '9',
        lead: 'Drag a box on the screen, like selecting files on the desktop, '
            + 'then work on everything it caught at once.',
        hint: 'Drag a box over what you want',
        steps: ['DRAG A BOX', 'DO IT'],

        stepOf: function () {
            return (regionData.count || 0) > 0 ? 2 : 1;
        },

        /* A.kbd splits on '+' and draws one keycap per part, so every gesture
           here stays short enough to sit on one line in the 210px column. */
        howto: function () {
            return [
                ['LMB+DRAG', 'Draw the box over what you want'],
                ['CTRL+DRAG', 'Add another box to what is already picked'],
                ['LMB', 'Click one object, or empty space to clear'],
                ['DRAG A GIZMO', 'Move or turn the whole catch'],
                ['ALT+GIZMO', 'Leave a copy behind and move the copy'],
                ['ALT+SCROLL', 'Turn it'],
                [bindOf('edit.undo', 'CTRL+Z'), 'Undo anything here']
            ];
        },

        panel: function () {
            var p = P.region;

            refs.steps = stepStrip(defs.region.steps);
            topBlock([lead(defs.region.lead), refs.steps]);

            /*, what the box caught, */
            refs.readout = readout('big');
            refs.handBtn = A.btn({
                label: 'HAND IT TO SELECT', icon: 'cursor', kind: 'ghost',
                title: 'Keep everything selected and switch to the Select tool',
                onClick: toolApply
            });
            refs.clearBtn = A.btn({
                label: 'CLEAR', icon: 'x', kind: 'ghost',
                onClick: function () { toolAction('clear'); }
            });

            /*. GTA's own props, and the one button that makes them yours, */
            refs.worldOut = readout('');
            refs.worldRow = full(refs.worldOut,
                'These came with the GTA map, so the game owns them and they cannot be moved yet.');
            refs.adoptBtn = A.btn({
                label: 'TAKE THE MAP PROPS', icon: 'download', kind: 'primary',
                title: 'Hide the originals and stand editable copies in exactly the same place',
                onClick: function () { toolAction('adopt'); }
            });
            refs.adoptRow = full(acts([refs.adoptBtn]),
                'Each one is hidden and replaced by a copy you own, in the same spot. CTRL+Z puts the street back.');

            group({
                title: 'THE BOX', key: 'catch', open: true, body: [
                    full(refs.readout,
                        'It stays an ordinary selection, the gizmo, CTRL+C, DELETE and the inspector all work on it.'),
                    refs.worldRow,
                    refs.adoptRow,
                    full(acts([refs.handBtn, refs.clearBtn]))
                ]
            });

            /*, the block verbs, */
            refs.dupBtn = A.btn({
                label: 'DUPLICATE', icon: 'duplicate', kind: 'primary',
                title: 'Copy the whole catch and park the copy beside it',
                onClick: function () { toolAction('duplicate'); }
            });
            refs.leftBtn = A.btn({
                label: 'TURN LEFT', icon: 'undo', kind: 'ghost',
                onClick: function () { toolAction('turnLeft'); }
            });
            refs.rightBtn = A.btn({
                label: 'TURN RIGHT', icon: 'redo', kind: 'ghost',
                onClick: function () { toolAction('turnRight'); }
            });
            refs.groundBtn = A.btn({
                label: 'DROP TO GROUND', icon: 'arrow-down', kind: 'ghost',
                onClick: function () { toolAction('ground'); }
            });
            refs.delBtn = A.btn({
                label: 'DELETE', icon: 'trash', kind: 'danger',
                onClick: function () {
                    A.confirm('Delete everything in the box?',
                        A.fmt.int(regionData.count || 0) + ' object(s) will be removed. CTRL+Z brings them back.')
                        .then(function (ok) { if (ok) { toolAction('delete'); } });
                }
            });

            group({
                title: 'DO IT TO EVERYTHING', key: 'verbs', open: true, body: [
                    full(acts([refs.dupBtn]),
                        'Copies the whole catch and parks the copy right beside the original.'),
                    full(acts([refs.leftBtn, refs.rightBtn]),
                        'Turns it a quarter turn around the middle of the catch.'),
                    full(acts([refs.groundBtn, refs.delBtn]),
                        'DROP TO GROUND sits every object back down on the surface below it.')
                ]
            });

            /*, how far the box reaches, */
            refs.reach = A.num({
                value: p.reach, min: 5, max: 500, step: 5, dp: 0, unit: 'm',
                onChange: function (v) { p.reach = v; sync('region'); }
            });

            group({
                title: 'REACH', key: 'reach', adv: true, body: [
                    row('MAX DISTANCE', refs.reach,
                        'A box on screen is a cone in the world, so it would otherwise catch things all the way to the horizon. Nothing further than this is picked up.')
                ]
            });

            foot([howToBlock()]);

            paintRegion(null);
        },

        update: function (d) { paintRegion(d); }
    };

    /* ---------- 5.8 MEASURE --------------------------------- */

    var measureData = { segments: [], total: 0, angle: 0, direct: 0, flat: 0, rise: 0, points: 0 };

    function segLen(s) {
        return Number(s.len === undefined ? s.length : s.len) || 0;
    }

    /* Lua sends the slope of the only segment while the tape is a single leg,
       and the corner angle at the last vertex from two segments on, so the
       label has to follow the number instead of always promising a horizon. */
    function angleLabel() {
        return measureData.segments.length > 1 ? 'CORNER' : 'SLOPE';
    }

    /* One leg per row: "1 → 2", the length, and the climb only when there is
       one. The old five-column DX/DY/DZ table is still here, folded away under
       ADVANCED, for the times those numbers are the point. */
    function legRow(s, i) {
        var dz = Number(s.dz) || 0;
        /* The climb column is ALWAYS rendered, empty or not: a column that
           appears on some rows and not on others pushes the length left and
           right down the list, which is the ragged look this pass removes. */
        return A.el('div', { cls: 'leg' }, [
            A.el('span', { cls: 'leg-i u-mono', text: (i + 1) + ' → ' + (i + 2) }),
            A.el('span', { cls: 'leg-v u-mono', text: A.fmt.num(segLen(s), 2) + ' m' }),
            A.el('span', {
                cls: 'leg-z u-mono',
                text: Math.abs(dz) < 0.05 ? '' :
                    (dz > 0 ? '↑ ' : '↓ ') + A.fmt.num(Math.abs(dz), 2) + ' m'
            })
        ]);
    }

    function paintMeasure(d) {
        if (!refs.legs) { return; }
        if (d) {
            measureData.segments = Array.isArray(d.segments) ? d.segments : [];
            measureData.total = d.total || 0;
            measureData.angle = d.angle || 0;
            measureData.direct = d.direct || 0;
            measureData.flat = d.flat || 0;
            measureData.rise = d.rise || 0;
            measureData.points = d.points || (measureData.segments.length
                ? measureData.segments.length + 1 : 0);
        }
        var segs = measureData.segments;
        var pts = measureData.points;

        /*, the legs, */
        A.clear(refs.legs);
        if (!segs.length) {
            refs.legs.appendChild(A.el('div', {
                cls: 'leg-empty u-mono',
                text: pts === 1 ? 'NOW CLICK THE SECOND POINT' : 'CLICK A POINT TO START'
            }));
        } else {
            segs.forEach(function (s, i) { refs.legs.appendChild(legRow(s, i)); });
        }

        /*, the DX/DY/DZ table, advanced only, */
        if (refs.tbody) {
            A.clear(refs.tbody);
            if (!segs.length) {
                refs.tbody.appendChild(A.el('tr', { cls: 'ms-empty' }, [
                    A.el('td', { attrs: { colspan: '4' }, text: 'NOTHING MEASURED YET' })
                ]));
            } else {
                segs.forEach(function (s) {
                    refs.tbody.appendChild(A.el('tr', {}, [
                        A.el('td', { text: A.fmt.num(s.dx, 2) }),
                        A.el('td', { text: A.fmt.num(s.dy, 2) }),
                        A.el('td', { text: A.fmt.num(s.dz, 2) }),
                        A.el('td', { cls: 'ms-l', text: A.fmt.num(segLen(s), 2) })
                    ]));
                });
            }
        }

        /*, the four numbers, */
        if (refs.total) { refs.total.textContent = A.fmt.num(measureData.total, 2) + ' m'; }
        if (refs.direct) { refs.direct.textContent = A.fmt.num(measureData.direct, 2) + ' m'; }
        if (refs.flat) { refs.flat.textContent = A.fmt.num(measureData.flat, 2) + ' m'; }
        if (refs.rise) {
            var r = measureData.rise;
            refs.rise.textContent = (Math.abs(r) < 0.005 ? '' : (r > 0 ? '+' : '−'))
                + A.fmt.num(Math.abs(r), 2) + ' m';
        }
        if (refs.angle) { refs.angle.textContent = A.fmt.num(measureData.angle, 1) + '°'; }
        if (refs.angleLabel) { refs.angleLabel.textContent = angleLabel(); }

        if (refs.pointCount) {
            refs.pointCount.textContent = pts
                ? (A.fmt.int(pts) + (pts === 1 ? ' POINT DROPPED' : ' POINTS DROPPED'))
                : 'NO POINTS YET';
        }
        if (refs.undoBtn) { refs.undoBtn.setDisabled(!pts); }
        if (refs.clearBtn) { refs.clearBtn.setDisabled(!pts); }
        if (refs.copyBtn) { refs.copyBtn.setDisabled(!segs.length); }
    }

    function measureText() {
        var lines = ['APEX MAPBUILDER. MEASURE'];
        measureData.segments.forEach(function (s, i) {
            lines.push((i + 1) + ' -> ' + (i + 2) + '   ' + A.fmt.num(segLen(s), 2) + ' m'
                + '   (dx ' + A.fmt.num(s.dx, 2) + '  dy ' + A.fmt.num(s.dy, 2)
                + '  dz ' + A.fmt.num(s.dz, 2) + ')');
        });
        lines.push('');
        lines.push('WALKING     ' + A.fmt.num(measureData.total, 2) + ' m');
        lines.push('STRAIGHT    ' + A.fmt.num(measureData.direct, 2) + ' m');
        lines.push('ON GROUND   ' + A.fmt.num(measureData.flat, 2) + ' m');
        lines.push('HEIGHT      ' + A.fmt.num(measureData.rise, 2) + ' m');
        lines.push(angleLabel() + '      ' + A.fmt.num(measureData.angle, 1) + ' deg');
        return lines.join('\n');
    }

    function copyMeasure() {
        if (!measureData.segments.length) { A.toast('Nothing measured yet', 'warn'); return; }
        var text = measureText();
        function fallback() {
            /* execCommand needs a real, focusable node, park it off-screen. */
            var ta = A.el('textarea', {
                style: 'position:fixed;left:-9999px;top:0;opacity:0;width:1px;height:1px'
            });
            ta.value = text;
            document.body.appendChild(ta);
            ta.select();
            var ok = false;
            try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
            document.body.removeChild(ta);
            A.toast(ok ? 'Readout copied' : 'Could not reach the clipboard', ok ? 'success' : 'error');
        }
        /* The Clipboard API is unavailable inside CEF, execCommand only. */
        fallback();
    }

    function stat(label, valueEl) {
        return A.el('div', { cls: 'stat' }, [
            A.el('span', { cls: 'stat-l u-mono', text: label }), valueEl
        ]);
    }

    defs.measure = {
        label: 'MEASURE',
        icon: 'ruler',
        key: '8',
        lead: 'A tape measure. Nothing is ever placed in the world.',
        hint: 'Click a point, then click the next one',
        steps: ['START', 'POINTS', 'READ'],

        stepOf: function () {
            var pts = measureData.points || 0;
            if (pts === 0) { return 1; }
            if (pts === 1) { return 2; }
            return 3;
        },

        howto: function () {
            return [
                ['LMB', 'Drop a point where the cursor is'],
                [bindOf('measure.pop', 'BACKSPACE'), 'Take the last point back'],
                [bindOf('shell.cancelTool', 'X'), 'Clear the tape and start again']
            ];
        },

        panel: function () {
            refs.steps = stepStrip(defs.measure.steps);
            topBlock([lead(defs.measure.lead), refs.steps]);

            /*, the four numbers, biggest first, */
            refs.total = A.el('span', { cls: 'stat-v u-disp' });
            refs.direct = A.el('span', { cls: 'stat-v u-disp' });
            refs.flat = A.el('span', { cls: 'stat-v u-disp' });
            refs.rise = A.el('span', { cls: 'stat-v u-disp' });

            group({
                title: 'DISTANCE', key: 'readout', open: true, body: [
                    full(A.el('div', { cls: 'stats' }, [
                        stat('WALKING THE LINE', refs.total),
                        stat('STRAIGHT ACROSS', refs.direct),
                        stat('FLAT ON THE MAP', refs.flat),
                        stat('UP OR DOWN', refs.rise)
                    ]), 'WALKING adds every leg up. STRAIGHT is first point to last, ignoring the corners.')
                ]
            });

            /*, the legs, */
            refs.legs = A.el('div', { cls: 'legs' });
            refs.pointCount = readout('');
            refs.undoBtn = A.btn({
                label: 'UNDO LAST POINT', icon: 'undo', kind: 'ghost',
                onClick: function () { toolAction('pop'); }
            });
            refs.clearBtn = A.btn({
                label: 'START AGAIN', icon: 'trash', kind: 'ghost',
                onClick: function () {
                    toolAction('clear');
                    measureData = { segments: [], total: 0, angle: 0, direct: 0, flat: 0, rise: 0, points: 0 };
                    paintMeasure(null);
                    paintCommon(feed('measure'));
                }
            });

            group({
                title: 'POINTS', key: 'points', open: true, body: [
                    full(refs.pointCount),
                    full(refs.legs, 'One row per leg of the tape, with the climb when the ground moves.'),
                    full(acts([refs.undoBtn, refs.clearBtn]))
                ]
            });

            /*, the raw numbers, for the times they are the point, */
            refs.tbody = A.el('tbody');
            var table = A.el('table', { cls: 'ms u-mono' }, [
                A.el('thead', {}, [
                    A.el('tr', {}, [
                        A.el('th', { text: 'DX' }),
                        A.el('th', { text: 'DY' }),
                        A.el('th', { text: 'DZ' }),
                        A.el('th', { text: 'LEN' })
                    ])
                ]),
                refs.tbody
            ]);
            refs.angle = A.el('span', { cls: 'stat-v u-disp' });
            refs.angleLabel = A.el('span', { cls: 'stat-l u-mono', text: angleLabel() });
            refs.copyBtn = A.btn({ label: 'COPY THE NUMBERS', icon: 'copy', kind: 'ghost', onClick: copyMeasure });

            group({
                title: 'EXACT NUMBERS', key: 'exact', adv: true, body: [
                    full(A.el('div', { cls: 'stats' }, [
                        A.el('div', { cls: 'stat' }, [refs.angleLabel, refs.angle])
                    ])),
                    full(A.el('div', { cls: 'ms-wrap' }, [table]),
                        'DX, DY and DZ are how far the leg travels east, north and up.'),
                    full(acts([refs.copyBtn]))
                ]
            });

            foot([howToBlock()]);

            paintMeasure(null);
        },

        update: function (d) { paintMeasure(d); }
    };

    /* ==========================================================
       6. PANEL LIFECYCLE
       ========================================================== */

    var ORDER = ['select', 'region', 'place', 'array', 'scatter', 'light', 'prefab', 'erase', 'measure'];
    Tools.order = ORDER;

    var headHost = null;
    var headKbd = null;

    function paintToolKey() {
        if (!headHost || !headKbd || !current) { return; }
        var next = A.kbd(toolCombo(current));
        headHost.replaceChild(next, headKbd);
        headKbd = next;
    }

    A.on('keys:changed', function () {
        paintToolKey();
        paintHowTo();
    });

    /* SIMPLE ⇄ ADVANCED. The hiding itself is one CSS rule on the body class,
       so the switch is already instant and nothing on screen is thrown away.
       The panel only has to re-decide the two things JavaScript owns: which
       groups have nothing left to show, and which join draws the hairline.
       A rebuild would cost the half-typed prefab name and the scroll position,
       and buys nothing. */
    A.on('ui:mode', function () {
        if (!current || !root) { return; }
        paintJoins();
        paintHowTo();
    });

    /* The shell owns the TOOL · OBJECT · SCENE strip and hands this file the
       page the tool controls live on. #panel-tool is the fallback, and it is
       the element index.html ships, so a shell that has not grown a strip yet
       lands in exactly the same place. */
    function panelHost() {
        var h = null;
        try {
            if (A.Shell && typeof A.Shell.tabHost === 'function') { h = A.Shell.tabHost('tool'); }
            else if (A.Shell && typeof A.Shell.panelHost === 'function') { h = A.Shell.panelHost('tool'); }
        } catch (e) { h = null; }
        return h || A.$('#panel-tool');
    }

    /* Step strip + blocked card + APPLY state, all from the tool's own
       feedback. Safe to call with an empty payload. */
    function paintCommon(d) {
        var def = defs[current];
        if (!def) { return; }
        d = d || {};
        if (refs.steps && typeof def.stepOf === 'function') {
            var n = 1;
            try { n = def.stepOf(d); } catch (e) { n = 1; }
            refs.steps.setStep(n);
        }
        if (typeof def.gate === 'function') {
            try { def.gate(d); } catch (e) { /* a gate must never break a panel */ }
        }
        paintJoins();
    }

    function build(tool) {
        if (!defs[tool]) { tool = 'select'; }
        root = panelHost();
        if (!root) { return; }

        current = tool;
        refs = {};
        groups = [];
        pending = null;
        A.clear(root);

        var d = defs[tool];
        root.classList.add('tool-host');
        if (tool === 'light') { lastLightId = lightSelId(); }
        if (tool !== 'light') { attachPhase = false; }
        /* AREA is a desktop-style rubber band, so a BARE left-drag has to draw
           the selection box. Every other tool keeps SHIFT+drag for it. */
        A.dragSelect = (tool === 'region');

        headKbd = A.kbd(toolCombo(tool));
        var head = A.el('div', { cls: 'tool-head' }, [
            A.el('span', { cls: 'tool-ico', html: A.icon(d.icon, 15) }),
            A.el('span', { cls: 'tool-name u-disp', text: d.label }),
            headKbd
        ]);
        headHost = head;
        body = A.el('div', { cls: 'tool tool-' + tool });
        root.appendChild(head);
        root.appendChild(body);

        /* The next-action sentence is the status bar's, and only the status
           bar's. The panel used to print the very same string under itself. */
        try { d.panel(body); } catch (e) { console.error('[mb2] tool panel "' + tool + '"', e); }

        paintCommon(feed(tool));

        if (tool !== 'select') { syncNow(tool); }
        A.emit('tools:panel', { tool: tool });
    }

    Tools.build = build;
    Tools.current = function () { return current; };

    Tools.rebuild = function () { if (current) { build(current); } };

    /* The tool panel is built once per tool and every label in it is resolved
       at that moment, so a language change has to build it again. shell.js
       announces its own rebuild with this event; without listening, the panel
       kept the language it was born in while the topbar around it switched. */
    A.on('shell:rebuilt', function () { Tools.rebuild(); });

    Tools.setTool = function (tool) {
        if (!defs[tool] || tool === current) { return; }
        /* Route through the shell when it is there: it owns the rail seam AND
           the first-time coach card for each tool. Switching tools from inside
           a panel used to bypass both, so the one explanation a newcomer gets
           never appeared when they arrived via a panel button. */
        if (A.Shell && typeof A.Shell.setTool === 'function') {
            A.Shell.setTool(tool);
            return;
        }
        A.send('mb:setTool', { tool: tool });
        build(tool);
        /* setState (not a bare assignment) so the rail seam and the status
           hint repaint straight away instead of waiting for Lua to echo. */
        A.setState('tool', tool);
    };

    /* The status bar asks for this. It is the live, phase-aware sentence
       whenever Lua has published one, never a stale menu of key names. */
    Tools.hintFor = function (tool) {
        var t = tool || current;
        var d = defs[t];
        return lastHint[t] || (d ? d.hint : '') || '';
    };

    /* ==========================================================
       7. INBOUND PUSHES
       ========================================================== */

    A.on('state', function (d) {
        var t = (d && d.tool) || A.state.tool || 'select';
        if (t !== current) { build(t); return; }
        if (defs[current] && defs[current].sync) { defs[current].sync(); }
        if (current === 'erase') { paintErase(null); }
    });

    A.on('state:tool', function (t) {
        if (t && t !== current) { build(t); }
    });

    A.on('tool', function (p) {
        if (!p) { return; }
        var t = p.tool || current;
        if (t !== current && defs[t]) { build(t); }
        var data = p.data || p;
        lastData[current] = data || {};
        /* Only adopt a hint that is a SENTENCE. Several tools still push an
           all-caps key legend ("LMB SELECT · SHIFT+DRAG MARQUEE · …") on this
           field; the status bar prints this, so a legend would put the wall of
           shorthand back on screen. A lowercase letter is the test. */
        if (p.hint !== undefined && p.hint !== null && /[a-z]/.test(String(p.hint))) {
            lastHint[current] = String(p.hint);
        }
        var d = defs[current];
        if (d && d.update) {
            try { d.update(data); } catch (e) { console.error('[mb2] tool update "' + current + '"', e); }
        }
        paintCommon(data);
    });

    A.on('selection', function () {
        paintCommon(feed());
    });

    var lastLightId = null;

    A.on('lights', function (d) {
        if (current !== 'light') { return; }
        var id = (d && d.selected !== undefined) ? d.selected : lightSelId();
        if (id === undefined) { id = null; }
        if (id !== lastLightId) {
            lastLightId = id;
            build('light');
            return;
        }
        if (!editing()) { refreshLightControls(lightModel()); }
    });

    A.on('prefabs', function () { if (current === 'prefab') { paintPrefabs(); } });

    A.on('env', function (d) {
        if (!d) { return; }
        if (d.preview !== undefined && !!d.preview !== nightPreview) {
            nightPreview = !!d.preview;
            if (refs.night) { refs.night.setValue(nightPreview, true); }
        }
    });

    /* The library answers an eyedropper straight into the active tool:
       Lua replies with 'library' {op:'eyedropper', model}. When a panel is
       waiting on requestModel the 'library:pick' path above already owns
       the answer, so only the unsolicited case is handled here. */
    A.on('library', function (d) {
        if (!d || d.op !== 'eyedropper' || pending) { return; }
        var model = d.model || d.name;
        if (!model) { return; }
        model = String(model).toLowerCase();
        if (current === 'scatter') { addToPalette(model); }
        else { Tools.setModel(model); }
    });

    A.on('boot', function (d) {
        var cfg = (d && d.config) || A.state.config || {};
        ['place', 'array', 'scatter', 'light', 'erase'].forEach(function (k) {
            if (cfg[k]) { merge(P[k], cfg[k]); }
        });
        if (cfg.lightDefaults) { merge(P.light, cfg.lightDefaults); }
        if (current) { build(current); }
    });

    A.on('open', function () { build(A.state.tool || current || 'select'); });

    /* ==========================================================
       8. COMMANDS + SHORTCUTS
       ========================================================== */

    function isPending(tool) { return current === tool; }
    function hasApply() { return current === 'array' || current === 'scatter'; }

    ORDER.forEach(function (name) {
        var d = defs[name];
        A.commands.add({
            id: 'tool.' + name,
            label: d.label + ' tool',
            group: 'Tools',
            icon: d.icon,
            keys: d.key,
            hint: d.hint,
            run: function () { Tools.setTool(name); }
        });
    });

    A.commands.add({
        id: 'tool.apply', label: 'Apply the active tool', group: 'Tools', icon: 'check',
        keys: 'ENTER', when: hasApply, run: toolApply
    });

    A.commands.add({
        id: 'tool.cancel', label: 'Cancel the active tool', group: 'Tools', icon: 'x',
        when: hasApply, run: toolCancel, bind: false
    });

    A.commands.add({
        id: 'tool.reroll', label: 'Try another random pattern', group: 'Tools', icon: 'dice',
        keys: 'SHIFT+R',
        when: function () { return isPending('array') || isPending('scatter'); },
        run: reroll
    });

    A.commands.add({
        id: 'scatter.clearArea', label: 'Scatter: clear the painted area', group: 'Tools', icon: 'eraser',
        when: function () { return isPending('scatter'); },
        run: function () { toolAction('clearArea'); }
    });

    A.commands.add({
        id: 'light.nightPreview', label: 'Toggle night preview', group: 'Lights', icon: 'moon',
        keys: 'SHIFT+N',
        run: function () { setNightPreview(!nightPreview); }
    });

    A.commands.add({
        id: 'light.newTemplate', label: 'Lights: set up the next light', group: 'Lights', icon: 'plus',
        run: function () { A.send('mb:light', { op: 'select', id: null }); }
    });

    A.commands.add({
        id: 'erase.restoreAll', label: 'Bring every hidden map prop back', group: 'Tools', icon: 'undo',
        run: function () { A.send('mb:tool', { op: 'action', tool: 'erase', action: 'restoreAll' }); }
    });

    A.commands.add({
        id: 'measure.copy', label: 'Copy the measure readout', group: 'Tools', icon: 'copy',
        when: function () { return isPending('measure'); },
        run: copyMeasure
    });

    /* The panel advertises BACKSPACE, this is the binding behind it. */
    A.commands.add({
        id: 'measure.pop', label: 'Measure: remove the last point', group: 'Tools', icon: 'undo',
        keys: 'BACKSPACE',
        when: function () { return isPending('measure'); },
        run: function () { A.send('mb:tool', { op: 'action', tool: 'measure', action: 'pop' }); }
    });

    A.commands.add({
        id: 'measure.clear', label: 'Clear the measure tape', group: 'Tools', icon: 'trash',
        when: function () { return isPending('measure'); },
        run: function () {
            A.send('mb:tool', { op: 'action', tool: 'measure', action: 'clear' });
            measureData = { segments: [], total: 0, angle: 0, direct: 0, flat: 0, rise: 0, points: 0 };
            paintMeasure(null);
        }
    });

    A.commands.add({
        id: 'prefab.save', label: 'Save the selection as a prefab', group: 'Tools', icon: 'save',
        run: function () {
            if (current !== 'prefab') { Tools.setTool('prefab'); }
            A.prompt('Save prefab', 'Prefab name', '').then(function (name) {
                if (name) { A.send('mb:prefab', { op: 'save', name: name }); }
            });
        }
    });

    A.commands.add({
        id: 'place.keep', label: 'Place: keep dropping after each click', group: 'Tools', icon: 'pin',
        when: function () { return isPending('place'); },
        run: function () {
            P.place.keepPlacing = !P.place.keepPlacing;
            if (refs.keepPlacing) { refs.keepPlacing.setValue(P.place.keepPlacing, true); }
            sync('place');
        }
    });

    /* ==========================================================
       9. BOOT
       ========================================================== */

    var booted = false;

    function start() { build(A.state.tool || 'select'); }

    /* app.js boots every module through init(); calling it twice (or before
       core is ready) must be harmless, the wiring happens exactly once. */
    Tools.init = function () {
        if (booted) { return; }
        booted = true;
        if (A.ready) { start(); } else { A.on('core:ready', start); }
    };

    Tools.init();

}(window, document));

/* ============================================================
   APEX MAPBUILDER v3, scene.js
   A.Inspector  -> owns #panel-sel, the OBJECT tab
   A.Outliner   -> owns #panel-scene, the SCENE tab
   Consumes the 'selection', 'scene', 'lights', 'hides' and 'state' pushes.

   STRUCTURE (v2.3)
   Neither panel is a scroll of everything any more. shell.js gives the
   column three tabs and one scroller per tab; this file fills two of them,
   and each tab is a short stack of GROUPS:

     OBJECT   TRANSFORM · SIZE AND FLAGS · ARRANGE · ACTIONS
     SCENE    LAYERS · OBJECTS · LIGHTS · REMOVED PROPS

   Three rules hold the whole file together:
     · every control is an A.row, a fixed label column, the control
       filling the rest. Multi-field rows (X/Y/Z, MIN/CTR/MAX) keep the
       label and put the fields in an even sub-grid;
     · no helper line prints by default. It is in the row's title and in
       the group's "?", one press shows every line in that group;
     · the same control sits in the same group in both modes. SIMPLE only
       shows fewer of them, and never re-orders what a builder has learnt.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    /* ── UI MODE ────────────────────────────────────────────
       SIMPLE is the default and shows only what the job needs. ADVANCED shows
       everything. The switch lives in the topbar; this module only reads it.
       A.mode() is the source of truth, the body class covers a render that
       happens before the shell has published one, and the stored value covers
       a render before either exists. */
    var MODE_KEYS = ['mb2_uiMode', 'mb2_uimode', 'mb2_ui_mode'];

    function mode() {
        var m = '', i, v;
        if (typeof A.mode === 'function') {
            try { m = String(A.mode() || ''); } catch (e) { m = ''; }
        }
        if (m !== 'simple' && m !== 'advanced' && document.body) {
            if (document.body.classList.contains('mode-advanced')) { m = 'advanced'; }
            else if (document.body.classList.contains('mode-simple')) { m = 'simple'; }
        }
        if (m !== 'simple' && m !== 'advanced' && A.store) {
            for (i = 0; i < MODE_KEYS.length; i++) {
                v = A.store.get(MODE_KEYS[i], '');
                if (v === 'simple' || v === 'advanced') { m = v; break; }
            }
        }
        return m === 'advanced' ? 'advanced' : 'simple';
    }
    function advanced() { return mode() === 'advanced'; }

    /* Both panels are built of groups, and a group carries no index badge: the
       tab strip says which page you are on, so numbering the blocks inside it
       is one more piece of text with nothing to say. */

    var VIRT_MIN = 300;      /* virtualise the object tree past this many rows */
    var VIRT_PAD = 8;        /* rows rendered above/below the viewport */

    /* ==========================================================
       0. LOCAL STATE, mirrors of the Lua pushes
       ========================================================== */

    var sel = { list: [], count: 0, centroid: null, bounds: null };
    var scene = { layers: [], groups: [], objects: [] };
    var lights = { list: [], selected: null };
    var hides = { list: [] };
    var opts = {};

    var space = 'world';     /* world | local, mirrored into MB.opt.gizmoSpace */
    var deltaMode = false;   /* transform fields act as offsets */

    function opt() {
        if (Object.keys(opts).length) { return opts; }
        return (A.state && A.state.options) || {};
    }
    function gridStep() {
        var g = Number(opt().grid) || 0;
        return g > 0 ? g : 0.1;
    }
    function angleStep() {
        var a = Number(opt().angleStep) || 0;
        return a > 0 ? a : 15;
    }
    function primary() { return sel.list.length ? sel.list[0] : null; }

    /* ==========================================================
       1. SHARED HELPERS
       ========================================================== */

    function act(action, value) {
        A.send('mb:selAction', { action: action, value: value === undefined ? null : value });
    }
    function selectIds(ids, mode, focus) {
        A.send('mb:select', { ids: ids || [], mode: mode || 'set', focus: !!focus });
    }

    function iconBtn(icon, title, onClick, cls) {
        var b = A.el('button', {
            cls: 'ib' + (cls ? ' ' + cls : ''),
            attrs: { type: 'button', 'aria-label': title },
            title: title,
            html: A.icon(icon, 13)
        });
        b.addEventListener('click', function (e) {
            e.stopPropagation();
            e.preventDefault();
            if (b.disabled) { return; }
            onClick(e, b);
        });
        return b;
    }

    function kv(label, value, cls) {
        var v = A.el('span', { cls: 'kv-v u-mono', text: value === undefined ? ', ' : String(value) });
        var node = A.el('div', { cls: 'kv' + (cls ? ' ' + cls : '') }, [
            A.el('span', { cls: 'kv-k u-mono', text: label }), v
        ]);
        node.set = function (t) { v.textContent = t === undefined || t === null ? ', ' : String(t); return node; };
        return node;
    }

    /* ── THE ROW GRAMMAR ────────────────────────────────────
       Every control in both panels goes through `row`: a fixed label column on
       the left, the control filling the rest. No row invents its own layout, so
       the labels line up down the whole column and the panel stops reading as
       text stacked on text.

       Help is never on screen by default. The sentence that used to sit under
       every control now lives in the row's title (hover) and in one hidden line
       that the group header's "?" reveals for the whole group at once. */

    /* A helper line that belongs to a group: `row-help` is the class the group's
       "?" switches on, so it starts hidden and never lengthens the panel. The
       same line outside a group, the empty inspector, still prints. */
    function help(text) {
        return A.el('div', { cls: 'mbx-help row-help', text: text });
    }

    function row(label, control, hint, adv) {
        var r = A.row(label, control, hint, adv);
        if (hint && typeof hint === 'string' && !r.title) { r.title = hint; }
        return r;
    }

    /* A row whose control is several fields. X/Y/Z, MIN/CTR/MAX. The label
       column stays put and the fields share an even sub-grid on the right. */
    function rowGrid(label, cells, hint, o) {
        o = o || {};
        var g = A.el('div', { cls: o.cls || 'trio', style: { flex: '1 1 auto' } }, cells);
        var r = row(label, g, hint, o.adv);
        r.grid = g;
        return r;
    }

    /* A read-only value that sits in the control column like any other. */
    function ro() {
        var n = A.el('span', {
            cls: 'ro kv-v u-mono',
            style: { flex: '1 1 auto', textAlign: 'left' },
            text: ', '
        });
        n.set = function (t) { n.textContent = t === undefined || t === null ? ', ' : String(t); return n; };
        return n;
    }

    /* A GROUP is the unit both tabs are made of: a short mono header, a chevron,
       the count the caller hangs in it and the "?" that reveals every help line
       inside that group. Open state and help state are remembered per key.
       The section fallback covers a build where core has not shipped A.group. */
    function group(o) {
        o = o || {};
        if (typeof A.group === 'function') { return A.group(o); }
        return A.section(o.title, null, o.body, {
            key: o.key, open: o.open, adv: o.adv, tools: o.tools, cls: o.cls
        });
    }

    /* The page a tab shows: one padded body, groups inside it. The column's
       side padding is paid once, here, exactly as a section body pays it, a group is inset inside the page, never against the panel edge. */
    function page(kids) {
        return A.el('div', { cls: 'sec-b' }, kids);
    }

    /* Keycaps printed in copy always come from the live registry, never from a
       letter typed into a string, the binds are rebindable. */
    function bindKey(action, fallback) {
        var k = (A.keys && typeof A.keys.get === 'function') ? A.keys.get(action) : '';
        return k || fallback || '';
    }
    function cmdKey(id, fallback) {
        var k = (A.commands && typeof A.commands.keyOf === 'function') ? A.commands.keyOf(id) : '';
        return k || fallback || '';
    }

    /* FiveM joaat, lets the inspector show the model hash without a round trip. */
    function joaat(str) {
        var s = String(str || '').toLowerCase(), h = 0, i;
        for (i = 0; i < s.length; i++) {
            h = (h + s.charCodeAt(i)) >>> 0;
            h = (h + (h << 10)) >>> 0;
            h = (h ^ (h >>> 6)) >>> 0;
        }
        h = (h + (h << 3)) >>> 0;
        h = (h ^ (h >>> 11)) >>> 0;
        h = (h + (h << 15)) >>> 0;
        return h >>> 0;
    }
    function hexHash(model) {
        var h = joaat(model).toString(16).toUpperCase();
        while (h.length < 8) { h = '0' + h; }
        return '0x' + h;
    }

    /* Inline rename: swaps the label for an input, Enter/blur commits, ESC cancels. */
    function startRename(labelEl, current, commit) {
        if (!labelEl || labelEl.dataset.editing === '1') { return; }
        var parent = labelEl.parentNode;
        if (!parent) { return; }
        var input = A.el('input', {
            cls: 'ren-in',
            attrs: { type: 'text', spellcheck: 'false', autocomplete: 'off', maxlength: '48' }
        });
        input.value = current === null || current === undefined ? '' : String(current);
        labelEl.dataset.editing = '1';
        labelEl.classList.add('u-hidden');
        parent.insertBefore(input, labelEl);

        var done = false;
        function finish(save) {
            if (done) { return; }
            done = true;
            var val = input.value.trim();
            if (input.parentNode) { input.parentNode.removeChild(input); }
            labelEl.classList.remove('u-hidden');
            delete labelEl.dataset.editing;
            if (save && val && val !== String(current)) { commit(val); }
        }
        input.addEventListener('keydown', function (e) {
            if (e.key === 'Enter') { e.preventDefault(); finish(true); }
            else if (e.key === 'Escape') { e.preventDefault(); finish(false); }
            e.stopPropagation();
        });
        input.addEventListener('blur', function () { finish(true); });
        input.addEventListener('click', function (e) { e.stopPropagation(); });
        input.addEventListener('dblclick', function (e) { e.stopPropagation(); });
        setTimeout(function () { input.focus(); input.select(); }, 10);
    }

    /* panels.css owns the look; this only guarantees a scroll viewport exists
       so the virtualiser has a measurable client height to work against. */
    function ensureScroll(el, px) {
        if (!el || !el.isConnected) { return; }
        var ov = '';
        try { ov = window.getComputedStyle(el).overflowY; } catch (e) { ov = ''; }
        if (ov === 'auto' || ov === 'scroll' || ov === 'overlay') { return; }
        el.style.overflowY = 'auto';
        el.style.maxHeight = px + 'px';
    }

    /* ==========================================================
       2. INSPECTOR, #panel-sel
       ========================================================== */

    var Inspector = {};
    var I = {};              /* live element references for value-only syncs */
    var lastSig = null;

    function signature() {
        /* The mode decides which sections exist, so it is part of the identity
           of the rendered panel. So is the live tool while nothing is selected:
           the empty state offers to switch to Select only when it is not on. */
        if (!sel.count) { return 'empty|' + mode() + '|' + (A.state && A.state.tool ? A.state.tool : ''); }
        var ids = [], i;
        for (i = 0; i < sel.list.length; i++) { ids.push(sel.list[i].id); }
        return ids.join(',') + '|' + sel.count + '|' + (primary() ? primary().model : '') + '|' + mode();
    }

    /* Never overwrite a field the user is typing in or scrubbing. */
    function inspectorBusy() {
        var box = A.$('#panel-sel');
        if (!box) { return false; }
        if (document.body.classList.contains('dragging')) { return true; }
        var ae = document.activeElement;
        return !!(ae && ae !== document.body && box.contains(ae) && ae.tagName === 'INPUT');
    }

    /* ── transform ─────────────────────────────────────────── */

    var sendLive = A.throttle(function (payload) { A.send('mb:transform', payload); }, 45);

    function absoluteIds() {
        /* With several objects selected an absolute value only makes sense for the
           primary one, everything else keeps its own place. */
        return (sel.count > 1 && !deltaMode && primary()) ? [primary().id] : null;
    }

    function pushAbsolute(live) {
        var p = primary();
        if (!p || !I.pos) { return; }
        var payload = {
            pos: { x: I.pos.x.getValue(), y: I.pos.y.getValue(), z: I.pos.z.getValue() },
            rot: { x: I.rot.x.getValue(), y: I.rot.y.getValue(), z: I.rot.z.getValue() },
            space: space,
            mode: 'set'
        };
        var ids = absoluteIds();
        if (ids) { payload.ids = ids; }
        if (live) { sendLive(payload); } else { A.send('mb:transform', payload); }
    }

    function pushDelta(kind, axis, amount) {
        if (!amount) { return; }
        var d = { x: 0, y: 0, z: 0 };
        d[axis] = amount;
        var payload = { space: space, mode: 'delta' };
        payload[kind] = d;
        A.send('mb:transform', payload);
    }

    /* One axis field. The cell keeps the axis class so the tint and the focus
       colour still come from the stylesheet. */
    function axisCell(kind, axis) {
        var isPos = kind === 'pos';
        var field = A.num({
            label: axis.toUpperCase(),
            value: 0,
            dp: isPos ? 3 : 1,
            step: isPos ? 0.001 : 0.1,
            scrub: isPos ? 0.01 : 0.25,
            unit: isPos ? 'm' : '°',
            title: (isPos ? 'Position ' : 'Rotation ') + axis.toUpperCase(),
            onChange: function (v, live) {
                if (deltaMode) {
                    if (live) { return; }          /* offsets fire once, on commit */
                    pushDelta(kind, axis, v);
                    field.setValue(0, true);
                    return;
                }
                pushAbsolute(live);
            },
            onCommit: function (v) {
                if (deltaMode) {
                    pushDelta(kind, axis, v);
                    field.setValue(0, true);
                    return;
                }
                pushAbsolute(false);
            }
        });
        (isPos ? I.pos : I.rot)[axis] = field;
        return A.el('div', { cls: 'xrow x-' + axis }, [field]);
    }

    /* The minus / plus pair for one axis, in its own row under the fields so
       the numbers keep their width and the buttons keep their target. */
    function nudgeCell(kind, axis) {
        var isPos = kind === 'pos';
        function nudge(dir) { pushDelta(kind, axis, (isPos ? gridStep() : angleStep()) * dir); }
        /* The step is whatever the grid / angle snap is set to right now, so the
           tooltip says the amount rather than a fixed number that would lie the
           moment somebody changed the snap. */
        function tip(dir) {
            var A_ = axis.toUpperCase();
            return isPos
                ? (dir < 0 ? 'Move ' + A_ + ' back by one grid step' : 'Move ' + A_ + ' forward by one grid step')
                : (dir < 0 ? 'Turn ' + A_ + ' back by one angle step' : 'Turn ' + A_ + ' forward by one angle step');
        }
        var minus = iconBtn('minus', tip(-1), function () { nudge(-1); }, 'nudge');
        var plus = iconBtn('plus', tip(1), function () { nudge(1); }, 'nudge');
        minus.style.flex = '1 1 auto';
        plus.style.flex = '1 1 auto';

        /* The pair keeps the height of a field so the two rows read as one
           block instead of a thin strip under a fat one. */
        var cell = A.el('div', { cls: 'xrow x-' + axis, style: { height: '22px' } }, [minus, plus]);
        cell.retitle = function () {
            var st = isPos ? gridStep() : angleStep();
            var t = isPos ? A.fmt.num(st, 3) + ' m' : A.fmt.num(st, 1) + '°';
            minus.title = axis.toUpperCase() + '  −' + t;
            plus.title = axis.toUpperCase() + '  +' + t;
        };
        cell.retitle();
        I.rows.push(cell);
        return cell;
    }

    function axisCells(kind, make) {
        return ['x', 'y', 'z'].map(function (ax) { return make(kind, ax); });
    }

    /* TRANSFORM, position, nudge, rotation, turn, space, offset. Six rows of
       the same shape, in the same order in both modes. */
    function buildTransform() {
        I.pos = {};
        I.rot = {};
        I.rows = [];

        /* Offset mode and world / local space change what the fields mean, so
           their switches stay next to the fields they change. Both are ADVANCED
           rows: SIMPLE hides them, it does not move them. */
        I.deltaTgl = A.toggle({
            value: deltaMode,
            title: 'Type how far to move instead of an exact place',
            cls: 'sm',
            onChange: function (v) {
                deltaMode = v;
                var box = A.$('#panel-sel');
                if (box) { box.classList.toggle('delta-on', v); }
                paintDeltaLabels();
                syncTransform(true);
            }
        });

        I.spaceSeg = A.seg({
            options: [{ v: 'world', label: 'WORLD' }, { v: 'local', label: 'LOCAL' }],
            value: space,
            title: 'WORLD moves along the map axes. LOCAL moves along the object’s own axes.',
            cls: 'sm',
            onChange: function (v) {
                space = v;
                A.send('mb:setOption', { key: 'gizmoSpace', value: v });
            }
        });

        var posRow = rowGrid('Position', axisCells('pos', axisCell),
            'Where the object stands, in metres. Drag an axis letter sideways to slide the value, or type it.');
        var rotRow = rowGrid('Rotation', axisCells('rot', axisCell),
            'Which way the object faces, in degrees. Z turns it left and right; X and Y tip it over.');

        I.posLab = A.$('.row-l', posRow);
        I.rotLab = A.$('.row-l', rotRow);

        return [
            posRow,
            rowGrid('Nudge', axisCells('pos', nudgeCell),
                'Move it one grid step at a time. The step comes from the grid setting.'),
            rotRow,
            rowGrid('Turn', axisCells('rot', nudgeCell),
                'Turn it one angle step at a time. The step comes from the angle setting.'),
            row('Space', I.spaceSeg,
                'World moves along the map axes. Local moves along the object own axes.', true),
            row('Offset', I.deltaTgl,
                'Offset mode: the fields become how far to move, not where to be.', true)
        ];
    }

    /* Offset mode has no other cue on screen, so the two labels say it. */
    function paintDeltaLabels() {
        if (I.posLab) { I.posLab.textContent = deltaMode ? 'Move by' : 'Position'; }
        if (I.rotLab) { I.rotLab.textContent = deltaMode ? 'Turn by' : 'Rotation'; }
    }

    function syncTransform(force) {
        var p = primary();
        if (!I.pos) { return; }
        if (!force && inspectorBusy()) { return; }
        if (deltaMode) {
            ['x', 'y', 'z'].forEach(function (ax) {
                I.pos[ax].setValue(0, true);
                I.rot[ax].setValue(0, true);
            });
            return;
        }
        if (!p) { return; }
        var pos = p.pos || { x: 0, y: 0, z: 0 };
        var rot = p.rot || { x: 0, y: 0, z: 0 };
        ['x', 'y', 'z'].forEach(function (ax) {
            I.pos[ax].setValue(pos[ax] || 0, true);
            I.rot[ax].setValue(rot[ax] || 0, true);
        });
    }

    /* ── dimensions / identity ─────────────────────────────── */

    function buildDims() {
        I.dimX = kv('X', ', ');
        I.dimY = kv('Y', ', ');
        I.dimZ = kv('Z', ', ');
        I.volume = ro();
        I.model = ro();
        I.hash = ro();
        I.layerKv = ro();
        I.groupKv = ro();
        return [
            rowGrid('Size (m)', [I.dimX, I.dimY, I.dimZ],
                'Read only, in metres. A prop is the size the game ships it at, so pick a bigger or smaller model when you need another size.',
                { adv: true }),
            row('Volume', I.volume, '', true),
            row('Model', I.model, 'The prop this object is built from.', true),
            row('Hash', I.hash, '', true),
            row('Layer', I.layerKv, '', true),
            row('Group', I.groupKv, '', true)
        ];
    }

    function layerName(id) {
        for (var i = 0; i < scene.layers.length; i++) {
            if (scene.layers[i].id === id) { return scene.layers[i].name; }
        }
        return id === null || id === undefined ? ', ' : String(id);
    }
    function groupName(id) {
        for (var i = 0; i < scene.groups.length; i++) {
            if (scene.groups[i].id === id) { return scene.groups[i].name; }
        }
        return id === null || id === undefined ? 'NONE' : String(id);
    }

    function syncDims() {
        var p = primary();
        if (!I.dimX) { return; }
        var d = (p && p.dims) || null;
        /* The unit is in the row's label and its help line, so three cells do
           not have to print "m" three times in a 72px column. */
        I.dimX.set(d ? A.fmt.num(d.x, 2) : ', ');
        I.dimY.set(d ? A.fmt.num(d.y, 2) : ', ');
        I.dimZ.set(d ? A.fmt.num(d.z, 2) : ', ');
        I.volume.set(d ? A.fmt.num(Math.abs(d.x * d.y * d.z), 2) + ' m³' : ', ');
        I.model.set(p ? A.fmt.model(p.model) : ', ');
        I.hash.set(p ? hexHash(p.model) : ', ');
        I.layerKv.set(p ? layerName(p.layer) : ', ');
        I.groupKv.set(p ? groupName(p.group) : ', ');
    }

    /* ── flags ─────────────────────────────────────────────── */

    /* SIZE AND FLAGS, the read-outs first, then the four switches, then the
       two settings most maps never touch. Every one of them is a plain row. */
    function buildFlags() {
        function flag(key, label, action, hint) {
            var t = A.toggle({
                value: false, title: hint,
                onChange: function (v) { act(action, v); }
            });
            I.flags[key] = t;
            return row(label, t, hint);
        }
        I.flags = {};

        I.variant = A.num({
            label: 'VAR', value: 0, min: -1, max: 32, step: 1, dp: 0, scrub: 0.08,
            title: 'Look number. -1 keeps the default one.',
            onChange: function (v, live) { if (!live) { act('setVariant', v); } },
            onCommit: function (v) { act('setVariant', v); }
        });
        I.lod = A.num({
            label: 'LOD', value: 0, min: 0, max: 4000, step: 5, dp: 0, scrub: 2, unit: 'm',
            title: 'How far away the object is still drawn. 0 lets the game decide.',
            onChange: function (v, live) { if (!live) { act('setLod', v); } },
            onCommit: function (v) { act('setLod', v); }
        });

        return buildDims().concat([
            flag('frozen', 'Frozen', 'freeze', 'Stays exactly where you put it.'),
            flag('collision', 'Solid', 'collision', 'Players and cars bump into it.'),
            flag('visible', 'Visible', 'visible', 'Shown in the world.'),
            flag('locked', 'Locked', 'lock', 'Cannot be clicked or moved by mistake.'),
            row('Look', I.variant,
                'Some props ship with more than one look. Leave it at -1 for the normal one.', true),
            row('Draw range', I.lod,
                'How far away players still see it, in metres. 0 lets the game decide.', true)
        ]);
    }

    function syncFlags() {
        var p = primary();
        if (!I.flags || !p) { return; }
        I.flags.frozen.setValue(!!p.frozen, true);
        I.flags.collision.setValue(p.collision !== false, true);
        I.flags.visible.setValue(p.visible !== false, true);
        I.flags.locked.setValue(!!p.locked, true);
        if (I.variant && I.lod && !inspectorBusy()) {
            I.variant.setValue(p.variant === undefined || p.variant === null ? -1 : p.variant, true);
            I.lod.setValue(p.lodDist || 0, true);
        }
    }

    /* ── batch ops ─────────────────────────────────────────── */

    var AXES = ['X', 'Y', 'Z'];
    var ALIGN_COLS = [
        { k: 'Min', label: 'MIN', title: 'Line the low edges up on' },
        { k: 'Center', label: 'CTR', title: 'Line the centres up on' },
        { k: 'Max', label: 'MAX', title: 'Line the high edges up on' }
    ];

    /* ARRANGE, line up, spread, mirror, randomise. Three align rows carry the
       axis in the label and MIN / CTR / MAX in the sub-grid, so the old header
       strip above a grid of unlabelled buttons is gone. */
    function buildBatch() {
        I.batch = [];
        function bbtn(o) {
            var b = A.btn(o);
            I.batch.push(b);
            return b;
        }

        function alignRow(ax) {
            return rowGrid('Align ' + ax, ALIGN_COLS.map(function (c) {
                return bbtn({
                    label: c.label, kind: 'quiet', cls: 'ag-b u-mono',
                    title: c.title + ' ' + ax,
                    onClick: function () { act('align' + c.k + ax); }
                });
            }), ax === 'X'
                ? 'Moves every selected object onto the same low edge, centre or high edge of that axis.'
                : '');
        }

        function axisTrio(prefix, title) {
            return AXES.map(function (ax) {
                return bbtn({
                    label: ax, kind: 'quiet', cls: 'trio-b u-mono',
                    title: title + ' ' + ax,
                    onClick: function () { act(prefix + ax); }
                });
            });
        }

        I.randRot = A.num({
            label: 'UP TO', value: 180, min: 0, max: 360, step: 5, dp: 0, scrub: 1, unit: '°',
            title: 'The largest turn any one object may get'
        });
        I.randPos = A.num({
            label: 'UP TO', value: 0.5, min: 0, max: 25, step: 0.05, dp: 2, scrub: 0.05, unit: 'm',
            title: 'The furthest any one object may be nudged'
        });

        /* One line, and only while it is the reason the buttons are dead. */
        I.batchNote = A.el('div', {
            cls: 'empty-line u-mono',
            text: 'SELECT TWO OR MORE OBJECTS'
        });

        return [
            I.batchNote,
            alignRow('X'), alignRow('Y'), alignRow('Z'),
            rowGrid('Spread', axisTrio('distribute', 'Spread them evenly along'),
                'Keeps the two outer objects where they are and gives everything between them the same gap.'),
            rowGrid('Mirror', axisTrio('mirror', 'Flip the whole selection across'),
                'Flips the whole selection to the other side of its own centre.'),
            rowGrid('Random turn', [
                I.randRot,
                bbtn({
                    label: 'Turn', icon: 'dice', kind: 'ghost',
                    title: 'Give every object a random turn within the range',
                    onClick: function () { act('randomizeRot', I.randRot.getValue()); }
                })
            ], 'Breaks up a row of identical props so it stops looking copy-pasted.', { cls: 'grid2' }),
            rowGrid('Random move', [
                I.randPos,
                bbtn({
                    label: 'Move', icon: 'dice', kind: 'ghost',
                    title: 'Nudge every object a random amount within the radius',
                    onClick: function () { act('randomizePos', I.randPos.getValue()); }
                })
            ], 'Nudges every object by a random amount up to that distance.', { cls: 'grid2' })
        ];
    }

    function syncBatch() {
        var off = sel.count < 2;
        if (!I.batch) { return; }
        for (var i = 0; i < I.batch.length; i++) { I.batch[i].setDisabled(off); }
        if (I.batchNote) { I.batchNote.classList.toggle('u-hidden', !off); }
    }

    /* ── quick actions ─────────────────────────────────────── */

    /* ACTIONS, one row per family, short verbs in the buttons, the sentence
       in the title. The 92px label column names the family, so the buttons
       never have to repeat it. */
    function buildActions() {
        /* `keyAction` overrides the keycap for a command whose shortcut is
           owned by another module's bind, never a literal letter. */
        function ab(label, icon, id, kind, keyAction) {
            return A.btn({
                label: label, icon: icon, kind: kind || 'quiet',
                key: keyAction ? A.keys.get(keyAction) : A.commands.keyOf(id),
                title: (A.commands.get(id) && A.commands.get(id).hint) || label,
                onClick: function () { A.commands.run(id); }
            });
        }

        I.radius = A.num({
            label: 'R', value: 10, min: 0.5, max: 250, step: 0.5, dp: 1, scrub: 0.4, unit: 'm',
            title: 'How far around the selection to look'
        });

        return A.el('div', { cls: 'qa' }, [
            rowGrid('Object', [
                ab('Focus', 'focus', 'sel.focus', null, 'view.focusKey'),
                ab('Clone', 'duplicate', 'sel.clone'),
                ab('Isolate', 'eye', 'sel.isolate')
            ], 'Focus flies the camera to it. Clone makes a copy beside it. Isolate hides everything else while you work.',
                { cls: 'grid3' }),
            rowGrid('Clipboard', [
                ab('Copy', 'copy', 'sel.copy'),
                ab('Cut', 'eraser', 'sel.cut'),
                ab('Paste', 'paste', 'sel.paste')
            ], 'Paste drops the clipboard at the world cursor.', { cls: 'grid3' }),
            /* Placement works on a single object too, so it lives here and not
               in the two-or-more group where it used to be greyed out. */
            rowGrid('Place', [
                A.btn({
                    label: 'Ground', icon: 'arrow-down', kind: 'quiet',
                    title: 'Drop it onto the surface below it',
                    onClick: function () { act('ground'); }
                }),
                A.btn({
                    label: 'Slope', icon: 'magnet', kind: 'quiet',
                    title: 'Tilt it to match the ground under it',
                    onClick: function () { act('alignNormal'); }
                }),
                A.btn({
                    label: 'Grid', icon: 'grid', kind: 'quiet',
                    title: 'Snap it to the nearest grid step',
                    onClick: function () { act('snapGrid'); }
                })
            ], 'Ground drops it onto whatever is below. Slope tilts it to match a hill or a ramp.',
                { cls: 'grid3' }),
            /* Grouping and the two bulk pickers only pay off on a map that is
               already big, so SIMPLE hides them, in place, not elsewhere. */
            rowGrid('Group', [
                ab('Group', 'group', 'sel.group'),
                ab('Ungroup', 'unlink', 'sel.ungroup')
            ], 'A group ties objects together so they move as one. Select two or more, then press ' +
                cmdKey('sel.group', 'CTRL+G') + '.', { cls: 'grid2', adv: true }),
            rowGrid('Select', [
                ab('Same model', 'wand', 'sel.selectSame'),
                A.btn({
                    label: 'Near', icon: 'circle', kind: 'quiet',
                    title: 'Select every object within the distance below',
                    onClick: function () { act('selectRadius', I.radius.getValue()); }
                })
            ], 'Same model picks every copy of this prop in the map. Near picks everything within the distance below.',
                { cls: 'grid2', adv: true }),
            row('Distance', I.radius, 'How far around the selection Near reaches, in metres.', true),
            A.row(null, A.btn({
                label: 'Delete selection', icon: 'trash', kind: 'danger', cls: 'wide',
                key: A.commands.keyOf('sel.delete'),
                onClick: function () { A.commands.run('sel.delete'); }
            }))
        ]);
    }

    /* ── empty state ───────────────────────────────────────── */

    /* One line and, when the Select tool is not the live one, the button that
       fixes that. The mouse language is taught by the tool panel above and by
       the status bar, it does not need a third copy here. */
    function buildEmpty() {
        var onSelect = (A.state && A.state.tool ? A.state.tool : 'select') === 'select';
        /* Not a group's help line: it is the only sentence on the page and it
           always prints. */
        return A.el('div', { cls: 'insp-empty' }, [
            A.el('div', {
                cls: 'mbx-help',
                text: advanced()
                    ? 'Nothing is selected. Click an object in the world, or pick one on the SCENE tab.'
                    : 'Nothing is selected. Click an object in the world, or a row in the list below.'
            }),
            onSelect ? null : A.btn({
                label: 'Use the Select tool',
                icon: 'pointer',
                kind: 'quiet',
                cls: 'wide',
                title: 'Switch to the Select tool  ' + bindKey('tool.select', 'V'),
                onClick: function () {
                    if (A.Shell && typeof A.Shell.setTool === 'function') { A.Shell.setTool('select'); }
                }
            })
        ]);
    }

    /* ── header ────────────────────────────────────────────── */

    function buildHead() {
        I.name = A.el('div', { cls: 'insp-name u-disp', text: ', ' });
        I.idChip = A.el('span', { cls: 'insp-id u-mono', text: ', ' });
        I.countChip = A.el('span', { cls: 'insp-count u-mono', text: '0 SEL' });
        return A.el('div', { cls: 'insp-head' }, [
            I.name,
            A.el('div', { cls: 'insp-sub' }, [I.idChip, I.countChip])
        ]);
    }

    function syncHead() {
        var p = primary();
        if (!I.name) { return; }
        if (!p) {
            I.name.textContent = 'NO SELECTION';
            I.idChip.textContent = ', ';
            I.countChip.textContent = '0 SEL';
            return;
        }
        I.name.textContent = (p.name && p.name.length ? p.name : A.fmt.name(p.model)) || p.model;
        I.name.title = p.model;
        I.idChip.textContent = '#' + p.id;
        I.countChip.textContent = sel.count > 1
            ? A.fmt.int(sel.count) + ' SELECTED'
            : '1 SELECTED';
    }

    /* ── build + render ────────────────────────────────────── */

    Inspector.render = function () {
        var box = A.$('#panel-sel');
        if (!box) { return; }
        var sig = signature();
        if (sig === lastSig && box.childNodes.length) {
            Inspector.sync();
            return;
        }
        lastSig = sig;
        A.clear(box);
        I = {};

        var full = advanced();

        if (!sel.count) {
            box.appendChild(page(buildEmpty()));
            return;
        }

        /* Offset mode has no switch on screen in SIMPLE, so it never survives
           into it, fields that silently mean something else are a trap. */
        if (!full) { deltaMode = false; }
        box.classList.toggle('delta-on', deltaMode);

        /* Four groups, same order in both modes. The first is open, the rest
           are folded until the builder opens them; every choice is remembered. */
        box.appendChild(buildHead());
        box.appendChild(page([
            group({
                title: 'TRANSFORM', key: 'sel-transform',
                open: true, body: buildTransform()
            }),
            group({
                title: 'SIZE AND FLAGS', key: 'sel-flags',
                open: false, body: buildFlags()
            }),
            group({
                title: 'ARRANGE', key: 'sel-arrange',
                open: false, adv: true, body: buildBatch()
            }),
            group({
                title: 'ACTIONS', key: 'sel-actions',
                open: false, body: buildActions()
            })
        ]));

        paintDeltaLabels();
        Inspector.sync();
    };

    Inspector.sync = function () {
        if (!sel.count) { return; }
        syncHead();
        syncTransform(false);
        syncDims();
        syncFlags();
        syncBatch();
    };

    Inspector.space = function () { return space; };
    Inspector.setSpace = function (v) {
        space = v === 'local' ? 'local' : 'world';
        if (I.spaceSeg) { I.spaceSeg.setValue(space, true); }
    };

    /* ==========================================================
       3. OUTLINER, #panel-scene
       ========================================================== */

    var Outliner = {};
    var O = {};                       /* persistent shell elements */
    var query = '';
    var selIds = Object.create(null);
    var collapsed = Object.create(null);
    var lastRowId = null;
    var rows = [];                    /* flat row model for the object tree */
    var flatIds = [];                 /* object ids in display order (range select) */
    var rowH = { obj: 24, group: 24, layer: 22 };
    var measured = false;

    /* ── layers ────────────────────────────────────────────── */

    function layerRow(l) {
        var eye = iconBtn(l.visible === false ? 'eye-off' : 'eye',
            l.visible === false ? 'Show layer' : 'Hide layer',
            function () { A.send('mb:layer', { op: 'visible', id: l.id, value: l.visible === false }); });
        var lock = iconBtn(l.locked ? 'lock' : 'unlock',
            l.locked ? 'Unlock layer' : 'Lock layer',
            function () { A.send('mb:layer', { op: 'lock', id: l.id, value: !l.locked }); });

        var name = A.el('span', { cls: 'lr-name', text: l.name || ('Layer ' + l.id), title: 'Double-click to rename' });
        var count = A.el('span', { cls: 'lr-n u-mono', text: A.fmt.int(l.count || 0) });

        var assign = iconBtn('pin', 'Move the selection to this layer', function () {
            if (!sel.count) { A.toast('Select something first', 'warn'); return; }
            A.send('mb:layer', { op: 'assign', id: l.id });
        }, 'lr-assign');
        assign.classList.toggle('u-hidden', !sel.count);

        var del = iconBtn('trash', 'Delete layer', function () {
            A.confirm('Delete layer?', 'Every object on "' + (l.name || l.id) + '" is deleted with it.')
                .then(function (ok) { if (ok) { A.send('mb:layer', { op: 'delete', id: l.id }); } });
        }, 'danger');

        var row = A.el('div', {
            cls: 'lr' + (l.active ? ' active u-seam-l' : ''),
            data: { id: String(l.id) },
            attrs: { role: 'row' }
        }, [
            A.el('span', { cls: 'lr-radio' + (l.active ? ' on' : ''), html: l.active ? A.icon('check', 11) : '' }),
            eye, lock, name, count, assign, del
        ]);

        row.addEventListener('click', function () {
            if (!l.active) { A.send('mb:layer', { op: 'activate', id: l.id }); }
        });
        name.addEventListener('dblclick', function (e) {
            e.stopPropagation();
            startRename(name, l.name, function (v) {
                A.send('mb:layer', { op: 'rename', id: l.id, name: v });
            });
        });
        return row;
    }

    function paintLayers() {
        if (!O.layers) { return; }
        A.clear(O.layers);
        if (O.layerCount) { O.layerCount.textContent = A.fmt.int(scene.layers.length); }
        if (!scene.layers.length) {
            O.layers.appendChild(A.el('div', { cls: 'empty-line u-mono', text: 'NO LAYERS YET' }));
            return;
        }
        scene.layers.forEach(function (l) { O.layers.appendChild(layerRow(l)); });
    }

    /* ── object tree ───────────────────────────────────────── */

    function matches(o, ordinal) {
        if (!query) { return true; }
        var q = query;
        if (A.fuzzy(q, o.model) >= 0) { return true; }
        if (o.name && A.fuzzy(q, o.name) >= 0) { return true; }
        if (String(o.id) === q || String(ordinal) === q) { return true; }
        return false;
    }

    function bucketKey(kind, id) { return kind + ':' + (id === null || id === undefined ? '-' : id); }

    function buildRows() {
        var out = [], ids = [];
        var byGroup = Object.create(null), gOrder = [];
        var i, o, gk, lk;

        for (i = 0; i < scene.objects.length; i++) {
            o = scene.objects[i];
            if (!matches(o, i + 1)) { continue; }
            gk = o.group === null || o.group === undefined ? '' : String(o.group);
            if (!byGroup[gk]) { byGroup[gk] = { key: gk, layers: Object.create(null), lOrder: [], n: 0 }; byGroup[gk].id = o.group; gOrder.push(gk); }
            lk = o.layer === null || o.layer === undefined ? '' : String(o.layer);
            if (!byGroup[gk].layers[lk]) { byGroup[gk].layers[lk] = { key: lk, id: o.layer, items: [] }; byGroup[gk].lOrder.push(lk); }
            byGroup[gk].layers[lk].items.push({ obj: o, ordinal: i + 1 });
            byGroup[gk].n += 1;
        }

        /* ungrouped last so real groups read first */
        gOrder.sort(function (a, b) {
            if (a === '' ) { return 1; }
            if (b === '' ) { return -1; }
            return 0;
        });

        /* SIMPLE has no layers and no groups, so the tree is one flat list. */
        var full = advanced();
        var multiGroup = full && (gOrder.length > 1 || (gOrder.length === 1 && gOrder[0] !== ''));
        var multiLayer = full && scene.layers.length > 1;

        gOrder.forEach(function (gkk) {
            var g = byGroup[gkk];
            var gClosed = false;
            if (multiGroup) {
                var gKey = bucketKey('g', g.key);
                gClosed = !!collapsed[gKey];
                out.push({ k: 'group', key: gKey, id: g.id, name: g.key === '' ? 'UNGROUPED' : groupName(g.id), n: g.n, closed: gClosed });
                if (gClosed) { return; }
            }
            g.lOrder.forEach(function (lkk) {
                var L = g.layers[lkk];
                var lClosed = false;
                if (multiLayer) {
                    var lKey = bucketKey('l', g.key + '/' + L.key);
                    lClosed = !!collapsed[lKey];
                    out.push({ k: 'layer', key: lKey, id: L.id, name: layerName(L.id), n: L.items.length, closed: lClosed });
                    if (lClosed) { return; }
                }
                L.items.forEach(function (it) {
                    out.push({ k: 'obj', obj: it.obj, ordinal: it.ordinal });
                    ids.push(it.obj.id);
                });
            });
        });

        flatIds = ids;
        return out;
    }

    function onObjectClick(o, e) {
        var id = o.id;
        if (e.shiftKey && lastRowId !== null) {
            var a = flatIds.indexOf(lastRowId), b = flatIds.indexOf(id);
            if (a >= 0 && b >= 0) {
                var lo = Math.min(a, b), hi = Math.max(a, b);
                selectIds(flatIds.slice(lo, hi + 1), 'set');
                return;
            }
        }
        lastRowId = id;
        selectIds([id], e.ctrlKey ? 'toggle' : 'set');
    }

    /* Row-level eye/lock act through the selection, so the row becomes the
       selection first when it is not already part of it. */
    function rowFlag(o, action, value) {
        if (!selIds[o.id]) {
            selectIds([o.id], 'set');
            lastRowId = o.id;
        }
        act(action, value);
    }

    function objectRow(r) {
        var o = r.obj;
        var hidden = !!o.hidden;
        var locked = !!o.locked;

        var eye = iconBtn(hidden ? 'eye-off' : 'eye', hidden ? 'Show' : 'Hide', function () {
            rowFlag(o, 'visible', hidden);
        }, 'sm');
        var lock = iconBtn(locked ? 'lock' : 'unlock', locked ? 'Unlock' : 'Lock', function () {
            rowFlag(o, 'lock', !locked);
        }, 'sm');

        var label = o.name && o.name.length ? o.name : A.fmt.name(o.model);
        var kids = [
            A.el('span', { cls: 'or-t', text: label })
        ];
        if (o.name && o.name.length) {
            kids.push(A.el('span', { cls: 'or-m u-mono', text: A.fmt.model(o.model) }));
        }
        kids.push(lock, eye);

        var row = A.el('div', {
            cls: 'or tree-row r-obj' +
                (selIds[o.id] ? ' on u-seam-l' : '') +
                (hidden ? ' hidden' : '') +
                (locked ? ' locked' : ''),
            data: { id: String(o.id) },
            title: o.model + '  #' + o.id
        }, kids);

        row.addEventListener('click', function (e) { onObjectClick(o, e); });
        row.addEventListener('dblclick', function (e) {
            e.preventDefault();
            lastRowId = o.id;
            selectIds([o.id], 'set', true);
        });
        return row;
    }

    function bucketRow(r) {
        var isGroup = r.k === 'group';
        var chev = A.el('span', {
            cls: 'br-c', html: A.icon(r.closed ? 'chevron-right' : 'chevron-down', 12)
        });
        var name = A.el('span', { cls: 'br-t u-mono', text: r.name });
        var kids = [
            chev,
            A.el('span', { cls: 'br-i', html: A.icon(isGroup ? 'group' : 'layers', 12) }),
            name,
            A.el('span', { cls: 'br-n u-idx', text: A.fmt.int(r.n) })
        ];

        if (isGroup && r.id !== null && r.id !== undefined) {
            kids.push(iconBtn('focus', 'Select every object in this group', function () {
                A.send('mb:group', { op: 'select', id: r.id });
            }, 'sm'));
            kids.push(iconBtn('unlink', 'Ungroup', function () {
                A.send('mb:group', { op: 'ungroup', id: r.id });
            }, 'sm'));
        }

        var row = A.el('div', {
            cls: 'br tree-row r-' + r.k + (r.closed ? ' closed' : ''),
            data: { key: r.key }
        }, kids);

        row.addEventListener('click', function () {
            collapsed[r.key] = !collapsed[r.key];
            paintTree(true);
        });
        if (isGroup && r.id !== null && r.id !== undefined) {
            name.addEventListener('dblclick', function (e) {
                e.stopPropagation();
                startRename(name, r.name, function (v) {
                    A.send('mb:group', { op: 'rename', id: r.id, name: v });
                });
            });
        }
        return row;
    }

    function measureRows() {
        if (measured || !O.rowsBox) { return; }
        var probe = A.$('.r-obj', O.rowsBox);
        var pg = A.$('.r-group', O.rowsBox);
        var pl = A.$('.r-layer', O.rowsBox);
        var changed = false;
        function take(node, key) {
            if (!node) { return; }
            var h = node.getBoundingClientRect().height;
            if (h > 4 && Math.abs(h - rowH[key]) > 0.5) { rowH[key] = h; changed = true; }
        }
        take(probe, 'obj'); take(pg, 'group'); take(pl, 'layer');
        if (probe || pg || pl) { measured = true; }
        return changed;
    }

    function paintWindow() {
        if (!O.rowsBox) { return; }
        var view = O.scroll, i;
        var offs = new Array(rows.length + 1);
        var total = 0;
        for (i = 0; i < rows.length; i++) { offs[i] = total; total += rowH[rows[i].k] || 24; }
        offs[rows.length] = total;

        var from = 0, to = rows.length;
        if (rows.length > VIRT_MIN && view) {
            var st = view.scrollTop, vh = view.clientHeight || 320;
            while (from < rows.length && offs[from + 1] < st) { from += 1; }
            to = from;
            while (to < rows.length && offs[to] < st + vh) { to += 1; }
            from = Math.max(0, from - VIRT_PAD);
            to = Math.min(rows.length, to + VIRT_PAD);
        }

        O.padTop.style.height = offs[from] + 'px';
        O.padBot.style.height = Math.max(0, total - offs[to]) + 'px';

        A.clear(O.rowsBox);
        var frag = document.createDocumentFragment();
        for (i = from; i < to; i++) {
            frag.appendChild(rows[i].k === 'obj' ? objectRow(rows[i]) : bucketRow(rows[i]));
        }
        O.rowsBox.appendChild(frag);
        O.win = { from: from, to: to };

        if (measureRows()) { paintWindow(); }
    }

    function paintTree(keepScroll) {
        if (!O.rowsBox) { return; }
        var st = keepScroll && O.scroll ? O.scroll.scrollTop : null;
        rows = buildRows();
        ensureScroll(O.scroll, 360);
        paintWindow();
        if (st !== null && O.scroll) { O.scroll.scrollTop = st; }
        if (O.objCount) {
            O.objCount.textContent = query
                ? A.fmt.int(flatIds.length) + ' / ' + A.fmt.int(scene.objects.length)
                : A.fmt.int(scene.objects.length);
        }
        if (O.treeEmpty) {
            O.treeEmpty.classList.toggle('u-hidden', rows.length > 0);
            O.treeEmpty.textContent = scene.objects.length
                ? 'NO MATCH FOR "' + query.toUpperCase() + '"'
                : 'NOTHING PLACED YET';
        }
    }

    /* Repaint just the selection highlight, cheap enough to run on every push. */
    function paintSelection() {
        if (!O.rowsBox) { return; }
        A.$$('.or', O.rowsBox).forEach(function (row) {
            var on = !!selIds[row.dataset.id];
            row.classList.toggle('on', on);
            row.classList.toggle('u-seam-l', on);
        });
    }

    /* ── lights ────────────────────────────────────────────── */

    function lightRow(l) {
        var rgb = (l.rgb && l.rgb.length === 3) ? l.rgb : [255, 255, 255];
        var dot = A.el('span', {
            cls: 'lg-dot', style: { background: A.color2.rgbToHex(rgb) },
            title: A.color2.rgbToHex(rgb)
        });
        var tgl = A.toggle({
            value: l.enabled !== false, cls: 'sm', title: 'Enable / disable this light',
            onChange: function (v) { A.send('mb:light', { op: 'update', id: l.id, patch: { enabled: v } }); }
        });
        tgl.addEventListener('click', function (e) { e.stopPropagation(); });

        var del = iconBtn('trash', 'Delete light', function () {
            A.send('mb:light', { op: 'delete', id: l.id });
        }, 'danger sm');

        var on = lights.selected === l.id;
        var row = A.el('div', {
            cls: 'lg' + (on ? ' on u-seam-l' : '') + (l.enabled === false ? ' off' : ''),
            data: { id: String(l.id) },
            title: (l.type || 'point').toUpperCase() + '  #' + l.id
        }, [
            dot,
            A.el('span', { cls: 'lg-t', text: l.name || ('Light ' + l.id) }),
            A.el('span', { cls: 'lg-b u-mono', text: (l.type || 'point').toUpperCase() }),
            l.attachTo ? A.el('span', { cls: 'lg-a', html: A.icon('link', 11), title: 'Attached to an object' }) : null,
            tgl, del
        ]);
        row.addEventListener('click', function () { A.send('mb:light', { op: 'select', id: l.id }); });
        return row;
    }

    function paintLights() {
        if (!O.lights) { return; }
        A.clear(O.lights);
        if (!lights.list.length) {
            O.lights.appendChild(A.el('div', { cls: 'empty-line u-mono', text: 'NO LIGHTS YET' }));
        } else {
            lights.list.forEach(function (l) { O.lights.appendChild(lightRow(l)); });
        }
        if (O.lightCount) { O.lightCount.textContent = A.fmt.int(lights.list.length); }
        /* An empty LIGHTS section is dead weight for a newcomer, it comes back
           the moment the Light tool places one. */
        if (O.lightSec) {
            O.lightSec.classList.toggle('u-hidden', !advanced() && !lights.list.length);
        }
    }

    /* ── removed world props ───────────────────────────────── */

    function hideRow(h, i) {
        var label = h.name && h.name.length ? h.name : A.fmt.name(h.model);
        return A.el('div', { cls: 'hd', title: h.model }, [
            A.el('span', { cls: 'hd-t', text: label }),
            A.el('span', {
                cls: 'hd-c u-mono',
                text: A.fmt.num(h.x, 0) + ' ' + A.fmt.num(h.y, 0) + ' ' + A.fmt.num(h.z, 0)
            }),
            iconBtn('refresh', 'Restore this prop', function () { act('restoreHide', i + 1); })
        ]);
    }

    function paintHides() {
        if (!O.hides) { return; }
        A.clear(O.hides);
        if (!hides.list.length) {
            O.hides.appendChild(A.el('div', { cls: 'empty-line u-mono', text: 'NOTHING REMOVED' }));
        } else {
            hides.list.forEach(function (h, i) { O.hides.appendChild(hideRow(h, i)); });
        }
        if (O.hideCount) { O.hideCount.textContent = A.fmt.int(hides.list.length); }
        if (O.restoreAll) { O.restoreAll.setDisabled(!hides.list.length); }
    }

    /* ── shell ─────────────────────────────────────────────── */

    function buildShell(box) {
        A.clear(box);
        O = {};

        var groups = [];

        /* LAYERS, an advanced idea, so SIMPLE hides the group. It is built in
           both modes and always sits first, so nothing moves when the mode
           changes. */
        O.layers = A.el('div', { cls: 'layer-list' });
        O.layerCount = A.el('span', { cls: 'sec-n u-mono', text: '00' });
        var addLayer = iconBtn('plus', 'Add a layer', function () {
            A.prompt('New layer', 'Layer name').then(function (name) {
                if (name) { A.send('mb:layer', { op: 'add', name: name }); }
            });
        });
        groups.push(group({
            title: 'LAYERS', key: 'out-layers', open: false, adv: true,
            tools: [O.layerCount, addLayer],
            body: [
                help('A layer is a folder for objects. Put a whole build on its own layer and you can hide it, lock it or delete it in one click. New objects land on the ticked layer.'),
                O.layers
            ]
        }));

        /* OBJECTS */
        O.search = A.el('input', {
            cls: 'tree-q u-mono',
            attrs: {
                type: 'text', spellcheck: 'false', autocomplete: 'off',
                placeholder: 'NAME OR MODEL'
            }
        });
        var clearQ = iconBtn('x', 'Clear the search', function () {
            O.search.value = '';
            query = '';
            paintTree(false);
        }, 'sm');
        var onQuery = A.debounce(function () {
            query = O.search.value.trim().toLowerCase();
            paintTree(false);
        }, 120);
        O.search.addEventListener('input', onQuery);
        O.search.addEventListener('keydown', function (e) {
            if (e.key === 'Escape') { O.search.value = ''; query = ''; paintTree(false); O.search.blur(); }
            e.stopPropagation();
        });

        O.padTop = A.el('div', { cls: 'tree-pad' });
        O.padBot = A.el('div', { cls: 'tree-pad' });
        O.rowsBox = A.el('div', { cls: 'tree-rows' });
        O.treeEmpty = A.el('div', { cls: 'empty-line u-mono u-hidden', text: 'NOTHING PLACED YET' });
        O.scroll = A.el('div', { cls: 'tree-scroll' }, [O.padTop, O.rowsBox, O.padBot]);
        O.scroll.addEventListener('scroll', A.throttle(function () {
            if (rows.length > VIRT_MIN) { paintWindow(); }
        }, 32));

        /* A mode switch rebuilds this shell, so the live search has to survive it. */
        O.search.value = query;

        O.objCount = A.el('span', { cls: 'sec-n u-mono', text: '0' });

        /* The search box is a row like any other; the list under it is not a
           control, so it runs the full width. */
        var treeBody = A.el('div', { cls: 'tree' }, [
            O.treeEmpty,
            O.scroll
        ]);
        groups.push(group({
            title: 'OBJECTS', key: 'out-objects', open: true,
            tools: [O.objCount],
            body: [
                row('Search', A.el('div', { cls: 'tree-head', style: { flex: '1 1 auto' } }, [
                    A.el('span', { cls: 'tree-qi', html: A.icon('search', 13) }),
                    O.search, clearQ
                ]), 'Type part of a name or a model. Groups and layers show up in this list with everything inside them.'),
                help('A group ties objects together so they move, turn and copy as one. Select two or more and press ' +
                    cmdKey('sel.group', 'CTRL+G') + '.'),
                treeBody
            ]
        }));

        /* LIGHTS, in SIMPLE the group only appears once a light exists. */
        O.lights = A.el('div', { cls: 'light-list' });
        O.lightCount = A.el('span', { cls: 'sec-n u-mono', text: '00' });
        O.lightSec = group({
            title: 'LIGHTS', key: 'out-lights', open: false,
            tools: [O.lightCount],
            body: [
                help('Lights are placed with the Light tool on the left rail (' +
                    bindKey('tool.light', 'L') + '). Every light you place is listed here.'),
                O.lights
            ]
        });
        groups.push(O.lightSec);

        /* REMOVED PROPS */
        O.hides = A.el('div', { cls: 'hide-list' });
        O.hideCount = A.el('span', { cls: 'sec-n u-mono', text: '00' });
        O.restoreAll = A.btn({
            label: 'Restore all', icon: 'refresh', kind: 'quiet', cls: 'wide',
            onClick: function () { act('restoreAllHides'); }
        });
        groups.push(group({
            title: 'REMOVED PROPS', key: 'out-hides', open: false, adv: true,
            tools: [O.hideCount],
            body: [
                help('The map removes these GTA props when it loads. Restore puts one back.'),
                O.hides,
                A.row(null, O.restoreAll)
            ]
        }));

        box.appendChild(page(groups));
        O.root = box;
    }

    Outliner.render = function () {
        var box = A.$('#panel-scene');
        if (!box) { return; }
        if (O.root !== box || !box.childNodes.length) { buildShell(box); }
        paintLayers();
        paintTree(true);
        paintLights();
        paintHides();
    };

    Outliner.focusSearch = function () {
        if (O.search) { O.search.focus(); O.search.select(); }
    };
    Outliner.setQuery = function (q) {
        query = String(q || '').trim().toLowerCase();
        if (O.search) { O.search.value = query; }
        paintTree(false);
    };
    /* The tree can only measure itself while it is on screen. Opening its group, or the SCENE tab, has to repaint the window, or a virtualised list
       comes back with the wrong rows in it. */
    function objectsGroup() {
        if (!O.root) { return null; }
        return A.$('[data-grp="out-objects"]', O.root) || A.$('[data-key="out-objects"]', O.root);
    }
    Outliner.reflow = function () {
        if (!O.rowsBox) { return; }
        measured = false;
        paintTree(true);
    };

    Outliner.revealSelection = function () {
        if (!O.scroll || !O.rowsBox) { return; }
        var g = objectsGroup();
        if (g && g.isOpen && !g.isOpen()) { g.setOpen(true); Outliner.reflow(); }
        var p = primary();
        if (!p) { return; }
        var i = flatIds.indexOf(p.id);
        if (i < 0) { return; }
        var off = 0, j;
        for (j = 0; j < rows.length; j++) {
            if (rows[j].k === 'obj' && rows[j].obj.id === p.id) { break; }
            off += rowH[rows[j].k] || 24;
        }
        var vh = O.scroll.clientHeight || 320;
        if (off < O.scroll.scrollTop || off > O.scroll.scrollTop + vh - 24) {
            O.scroll.scrollTop = Math.max(0, off - vh / 2);
            if (rows.length > VIRT_MIN) { paintWindow(); }
        }
    };

    /* ==========================================================
       4. COMMANDS + SHORTCUTS
       ========================================================== */

    function hasSel() { return sel.count > 0; }
    function hasMulti() { return sel.count > 1; }

    function addCmd(id, label, group, keys, icon, run, when, hint) {
        A.commands.add({
            id: id, label: label, group: group, keys: keys, icon: icon,
            run: run, when: when, hint: hint || ''
        });
    }

    function registerCommands() {
        /* No `keys` here: 'F' is the scatter tool's rail letter (shell.js's
           TOOLS table registers it first and wins every keystroke), so a
           second 'F' bind would only be a shortcut the UI advertises and
           never fires. Focus keeps its live bind in shell.js's
           `view.focusKey`; this command stays runnable from the palette,
           the quick-action button and the context menu. */
        addCmd('sel.focus', 'Focus selection', 'Selection', '', 'focus',
            function () { act('focus'); }, hasSel, 'Fly the camera to the selection');
        addCmd('sel.clone', 'Clone selection', 'Selection', 'CTRL+D', 'duplicate',
            function () { act('clone'); }, hasSel, 'Duplicate and offset the selection');
        addCmd('sel.cloneInPlace', 'Clone in place', 'Selection', '', 'copy',
            function () { act('cloneInPlace'); }, hasSel);
        addCmd('sel.copy', 'Copy', 'Selection', 'CTRL+C', 'copy',
            function () { act('copy'); }, hasSel);
        addCmd('sel.cut', 'Cut', 'Selection', 'CTRL+X', 'eraser',
            function () { act('cut'); }, hasSel);
        addCmd('sel.paste', 'Paste at cursor', 'Selection', 'CTRL+V', 'paste',
            function () { act('paste'); }, null, 'Paste the clipboard at the world cursor');
        addCmd('sel.isolate', 'Isolate selection', 'Selection', 'SHIFT+I', 'eye',
            function () { act('isolate'); }, hasSel, 'Hide everything except the selection');
        addCmd('sel.group', 'Group selection', 'Selection', 'CTRL+G', 'group',
            function () { act('group'); }, hasMulti);
        addCmd('sel.ungroup', 'Ungroup selection', 'Selection', 'CTRL+SHIFT+G', 'unlink',
            function () { act('ungroup'); }, hasSel);
        addCmd('sel.rename', 'Rename selection', 'Selection', '', 'list', function () {
            var p = primary();
            if (!p) { return; }
            A.prompt('Rename object', 'Custom name', p.name || '').then(function (v) {
                if (v) { act('rename', v); }
            });
        }, hasSel);
        addCmd('sel.delete', 'Delete selection', 'Selection', 'DEL', 'trash', function () {
            if (!sel.count) { return; }
            if (sel.count === 1) { act('delete'); return; }
            A.confirm('Delete ' + sel.count + ' objects?', 'This can be undone with CTRL+Z.')
                .then(function (ok) { if (ok) { act('delete'); } });
        }, hasSel);

        addCmd('sel.ground', 'Drop to ground', 'Transform', 'END', 'arrow-down',
            function () { act('ground'); }, hasSel);
        addCmd('sel.gravity', 'Drop with gravity', 'Transform', '', 'arrow-down',
            function () { act('gravity'); }, hasSel);
        addCmd('sel.alignNormal', 'Align to surface normal', 'Transform', '', 'magnet',
            function () { act('alignNormal'); }, hasSel);
        addCmd('sel.snapGrid', 'Snap to grid', 'Transform', '', 'grid',
            function () { act('snapGrid'); }, hasSel);
        addCmd('sel.resetRot', 'Reset rotation', 'Transform', '', 'refresh',
            function () { act('resetRot'); }, hasSel);
        addCmd('sel.resetPos', 'Reset position', 'Transform', '', 'refresh',
            function () { act('resetPos'); }, hasSel);
        /* Both of these change what the transform fields mean. Their switch is
           only on screen in ADVANCED, so the command follows it there. */
        addCmd('sel.space', 'Toggle world / local space', 'Transform', '', 'globe', function () {
            Inspector.setSpace(space === 'world' ? 'local' : 'world');
            A.send('mb:setOption', { key: 'gizmoSpace', value: space });
        }, advanced);
        addCmd('sel.delta', 'Toggle delta transform mode', 'Transform', '', 'sliders', function () {
            deltaMode = !deltaMode;
            if (I.deltaTgl) { I.deltaTgl.setValue(deltaMode, true); }
            var box = A.$('#panel-sel');
            if (box) { box.classList.toggle('delta-on', deltaMode); }
            syncTransform(true);
        }, advanced);

        AXES.forEach(function (ax) {
            addCmd('sel.mirror' + ax, 'Mirror ' + ax, 'Batch', '', 'mirror',
                function () { act('mirror' + ax); }, hasMulti);
            addCmd('sel.distribute' + ax, 'Distribute ' + ax, 'Batch', '', 'align',
                function () { act('distribute' + ax); }, hasMulti);
            ALIGN_COLS.forEach(function (c) {
                addCmd('sel.align' + c.k + ax, 'Align ' + c.label + ' ' + ax, 'Batch', '', 'align',
                    function () { act('align' + c.k + ax); }, hasMulti);
            });
        });
        addCmd('sel.randomizeRot', 'Randomize rotation', 'Batch', '', 'dice', function () {
            act('randomizeRot', I.randRot ? I.randRot.getValue() : 180);
        }, hasSel);
        addCmd('sel.randomizePos', 'Randomize position', 'Batch', '', 'dice', function () {
            act('randomizePos', I.randPos ? I.randPos.getValue() : 0.5);
        }, hasSel);
        addCmd('sel.selectSame', 'Select same model', 'Selection', '', 'wand',
            function () { act('selectSame'); }, hasSel);
        addCmd('sel.selectRadius', 'Select in radius', 'Selection', '', 'circle', function () {
            act('selectRadius', I.radius ? I.radius.getValue() : 10);
        }, hasSel);

        addCmd('outliner.search', 'Search the outliner', 'Outliner', 'CTRL+F', 'search',
            function () { Outliner.focusSearch(); });
        addCmd('outliner.reveal', 'Reveal selection in the outliner', 'Outliner', '', 'crosshair',
            function () { Outliner.revealSelection(); }, hasSel);
        /* The LAYERS section only exists in ADVANCED, so the command that feeds
           it lives there too. Restoring a removed prop stays available in both:
           it is a way back out of a mistake, not a power feature. */
        addCmd('outliner.newLayer', 'New layer', 'Outliner', '', 'layers', function () {
            A.prompt('New layer', 'Layer name').then(function (name) {
                if (name) { A.send('mb:layer', { op: 'add', name: name }); }
            });
        }, advanced);
        addCmd('outliner.restoreAll', 'Restore every removed prop', 'Outliner', '', 'refresh',
            function () { act('restoreAllHides'); }, function () { return hides.list.length > 0; });
    }

    /* ==========================================================
       5. PUSH SUBSCRIPTIONS
       ========================================================== */

    A.on('selection', function (d) {
        d = d || {};
        sel = {
            list: Array.isArray(d.list) ? d.list : [],
            count: d.count === undefined ? (Array.isArray(d.list) ? d.list.length : 0) : d.count,
            centroid: d.centroid || null,
            bounds: d.bounds || null
        };
        selIds = Object.create(null);
        sel.list.forEach(function (o) { selIds[o.id] = true; });
        if (sel.count === 1) { lastRowId = sel.list[0].id; }
        Inspector.render();
        paintSelection();
        A.$$('.lr-assign').forEach(function (b) { b.classList.toggle('u-hidden', !sel.count); });
    });

    A.on('scene', function (d) {
        d = d || {};
        scene = {
            layers: Array.isArray(d.layers) ? d.layers : [],
            groups: Array.isArray(d.groups) ? d.groups : [],
            objects: Array.isArray(d.objects) ? d.objects : []
        };
        scene.objects.forEach(function (o) { if (o.selected) { selIds[o.id] = true; } });
        Outliner.render();
        syncDims();
    });

    A.on('lights', function (d) {
        d = d || {};
        lights = { list: Array.isArray(d.list) ? d.list : [], selected: d.selected === undefined ? null : d.selected };
        paintLights();
    });

    A.on('hides', function (d) {
        d = d || {};
        hides = { list: Array.isArray(d.list) ? d.list : [] };
        paintHides();
    });

    A.on('state', function (d) {
        if (!d) { return; }
        if (d.options) {
            opts = d.options;
            if (opts.gizmoSpace && opts.gizmoSpace !== space) { Inspector.setSpace(opts.gizmoSpace); }
            if (I.rows) { I.rows.forEach(function (r) { r.retitle(); }); }
        }
    });

    /* A fresh session must not keep the previous scene's rows on screen. */
    A.on('open', function () {
        lastSig = null;
        Inspector.render();
        Outliner.render();
    });

    /* The empty inspector offers the Select tool only when another one is live. */
    A.on('shell:tool', function () { if (!sel.count) { Inspector.render(); } });

    /* A group that was closed measured nothing while it was closed, so the
       object tree has to re-window itself the moment it is on screen again. */
    function onGroupOpen(d) {
        if (!d || !d.open) { return; }
        if (String(d.key).indexOf('out-objects') >= 0) { Outliner.reflow(); }
    }
    A.on('group:toggle', onGroupOpen);
    A.on('section:toggle', onGroupOpen);

    /* The shell publishes this when the right column changes tab. */
    A.on('ui:tab', function (id) {
        if (id === undefined || id === 'scene') { Outliner.reflow(); }
    });

    /* ==========================================================
       5b. MODE CHANGES
       ========================================================== */

    var lastMode = null;

    /* Both panels are rebuilt from scratch: sections appear and disappear, and
       the outliner shell has to be re-cut. Selection, search text and every
       tool parameter live outside the DOM, so nothing is lost on the way. */
    function rebuildForMode() {
        var m = mode();
        if (m === lastMode) { return; }
        lastMode = m;
        lastSig = null;
        O.root = null;
        Inspector.render();
        Outliner.render();
    }

    A.on('ui:mode', rebuildForMode);

    /* The topbar switch is the only writer, but a mode set before this module
       subscribed still has to land, so the body class is watched as a backstop.
       Every other class change costs one string compare. */
    (function watchBodyClass() {
        if (typeof window.MutationObserver !== 'function' || !document.body) { return; }
        var mo = new window.MutationObserver(function () { rebuildForMode(); });
        mo.observe(document.body, { attributes: true, attributeFilter: ['class'] });
    }());

    /* ==========================================================
       6. BOOT
       ========================================================== */

    var booted = false;

    /* Both panels live in this file, so both init()s are the same one-shot:
       app.js calls each of them and the core:ready hook below is the safety
       net for a boot where the router never ran. Either way this runs once. */
    function init() {
        if (booted) { return; }
        booted = true;
        registerCommands();
        lastMode = mode();
        lastSig = null;              /* rebuild so buttons pick up their keycaps */
        Inspector.render();
        Outliner.render();
    }

    Inspector.init = init;
    Outliner.init = init;

    A.Inspector = Inspector;
    A.Outliner = Outliner;

    /* A language change means rebuilding, not updating: every label in the
       inspector and the outliner was resolved when they were last drawn.
       shell.js announces its own rebuild with this event, and these two panels
       have to follow it or they keep the language they were born in. */
    A.on('shell:rebuilt', function () {
        try { Inspector.render(); } catch (e) { /* a half-built panel must not break the rest */ }
        try { Outliner.render(); } catch (e) { /* ditto */ }
    });

    if (A.ready) { init(); } else { A.on('core:ready', init); }

}(window, document));

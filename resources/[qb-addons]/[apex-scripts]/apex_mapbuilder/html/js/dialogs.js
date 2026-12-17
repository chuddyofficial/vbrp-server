/* ============================================================
   APEX MAPBUILDER v3, dialogs.js
   Global `A.Dialogs`: owns #modal-root (maps, io, publish,
   settings, help, history, about) and #tour (spotlight tour).
   Chrome comes from A.modal; every control comes from core.js.
   Structural styling is inline on purpose: these surfaces are
   built at runtime and must not depend on selectors owned by
   another stylesheet.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var Dialogs = {};
    A.Dialogs = Dialogs;

    var NAMES = ['maps', 'io', 'publish', 'settings', 'help', 'history', 'about'];
    var current = null;          /* {name, modal, dispose} */

    /* ==========================================================
       1. SMALL HELPERS
       ========================================================== */

    function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }

    function subs() {
        var l = [];
        return {
            on: function (ev, fn) { A.on(ev, fn); l.push([ev, fn]); return fn; },
            dispose: function () {
                for (var i = 0; i < l.length; i++) { A.off(l[i][0], l[i][1]); }
                l.length = 0;
            }
        };
    }

    /* Timestamps arrive as unix seconds, unix millis or an ISO string. */
    function relTime(v) {
        if (v === undefined || v === null || v === '') { return 'NEVER'; }
        var t = typeof v === 'number' ? v : Date.parse(v);
        if (!isFinite(t)) {
            var n = parseFloat(v);
            t = isFinite(n) ? n : NaN;
        }
        if (!isFinite(t)) { return String(v).toUpperCase(); }
        if (t < 1e11) { t *= 1000; }
        var d = Date.now() - t;
        if (d < 0) { d = 0; }
        var s = Math.floor(d / 1000);
        if (s < 45) { return 'JUST NOW'; }
        var m = Math.floor(s / 60);
        if (m < 60) { return m + ' MIN AGO'; }
        var h = Math.floor(m / 60);
        if (h < 24) { return h + ' H AGO'; }
        var dd = Math.floor(h / 24);
        if (dd < 7) { return dd + ' D AGO'; }
        if (dd < 35) { return Math.floor(dd / 7) + ' W AGO'; }
        if (dd < 365) { return Math.floor(dd / 30) + ' MO AGO'; }
        return Math.floor(dd / 365) + ' Y AGO';
    }

    function slugify(s) {
        return String(s || '').toLowerCase()
            .replace(/[^a-z0-9]+/g, '_')
            .replace(/^_+|_+$/g, '')
            .substr(0, 48);
    }

    function mono(text, o) {
        o = o || {};
        return A.el('span', {
            cls: 'u-mono' + (o.cls ? ' ' + o.cls : ''),
            text: text,
            title: o.title || '',
            style: Object.assign({
                fontSize: o.size || 'var(--fs-sm)',
                color: o.color || 'var(--text-3)'
            }, o.style || {})
        });
    }

    function label(text) {
        /* the Volt-era '// ' label prefix is retired, plain micro-labels */
        text = String(text || '').replace(/^\/\/\s*/, '');
        return A.el('div', {
            cls: 'dlg-lab u-mono',
            text: text,
            style: {
                fontSize: 'var(--fs-xs)', letterSpacing: 'var(--track-label)',
                color: 'var(--text-4)', margin: '2px 0 8px'
            }
        });
    }

    function note(text, kind) {
        var col = kind === 'warn' ? 'var(--warn)' : (kind === 'danger' ? 'var(--danger)' : 'var(--text-4)');
        return A.el('p', {
            cls: 'dlg-note',
            text: text,
            style: {
                fontSize: '11px', lineHeight: '1.6', color: col,
                margin: '8px 0 0', fontFamily: 'var(--font)'
            }
        });
    }

    function subtitle(text) {
        return A.el('div', {
            cls: 'dlg-sub u-mono',
            text: text,
            style: {
                fontSize: 'var(--fs-xs)', letterSpacing: 'var(--track-label)',
                color: 'var(--text-4)', padding: '0 0 10px',
                borderBottom: '1px solid var(--line-1)', marginBottom: '14px'
            }
        });
    }

    function block(children, o) {
        o = o || {};
        return A.el('div', {
            cls: 'dlg-block' + (o.cls ? ' ' + o.cls : ''),
            style: Object.assign({
                background: 'var(--surface-2)',
                border: '1px solid var(--line-1)',
                borderRadius: 'var(--r-1)',
                padding: '12px'
            }, o.style || {})
        }, children);
    }

    function stack(children, gap) {
        return A.el('div', {
            cls: 'dlg-stack',
            style: { display: 'flex', flexDirection: 'column', gap: (gap === undefined ? 10 : gap) + 'px' }
        }, children);
    }

    function cols(children, template, gap) {
        return A.el('div', {
            cls: 'dlg-cols',
            style: {
                display: 'grid', gridTemplateColumns: template || '1fr 1fr',
                gap: (gap === undefined ? 12 : gap) + 'px', alignItems: 'start'
            }
        }, children);
    }

    function bar(children, o) {
        o = o || {};
        return A.el('div', {
            cls: 'dlg-bar',
            style: Object.assign({
                display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap'
            }, o.style || {})
        }, children);
    }

    function listRow(children, o) {
        o = o || {};
        return A.el('div', {
            cls: 'dlg-row' + (o.cls ? ' ' + o.cls : ''),
            style: Object.assign({
                display: 'grid',
                gridTemplateColumns: o.cols || '1fr auto',
                alignItems: 'center',
                gap: '10px',
                padding: '8px 10px',
                background: o.active ? 'var(--surface-3)' : 'var(--surface-2)',
                border: '1px solid ' + (o.active ? 'var(--line-2)' : 'var(--line-1)'),
                borderRadius: 'var(--r-1)',
                boxShadow: o.active ? 'inset 2px 0 0 var(--brand)' : 'none'
            }, o.style || {})
        }, children);
    }

    function empty(text) {
        return A.el('div', {
            cls: 'dlg-empty u-mono',
            text: text,
            style: {
                padding: '26px 12px', textAlign: 'center', color: 'var(--text-5)',
                fontSize: 'var(--fs-sm)', border: '1px dashed var(--line-2)',
                borderRadius: 'var(--r-1)'
            }
        });
    }

    function textField(o) {
        o = o || {};
        var input = A.el('input', {
            cls: 'dlg-in u-mono',
            attrs: {
                type: 'text', spellcheck: 'false', autocomplete: 'off',
                placeholder: o.placeholder || '', maxlength: o.maxlength || 64
            },
            style: {
                width: '100%', height: '26px', padding: '0 8px',
                background: 'var(--surface-0)', color: 'var(--text-1)',
                border: '1px solid var(--line-2)', borderRadius: 'var(--r-1)',
                fontSize: 'var(--fs-sm)', outline: 'none'
            }
        });
        input.value = o.value === undefined || o.value === null ? '' : String(o.value);
        input.addEventListener('keydown', function (e) {
            if (e.key === 'Enter' && o.onEnter) { e.preventDefault(); o.onEnter(input.value.trim()); }
            e.stopPropagation();
        });
        if (o.onInput) { input.addEventListener('input', function () { o.onInput(input.value); }); }
        return input;
    }

    function textArea(o) {
        o = o || {};
        var ta = A.el('textarea', {
            cls: 'dlg-ta u-mono',
            attrs: {
                spellcheck: 'false', autocomplete: 'off', wrap: 'off',
                placeholder: o.placeholder || '', readonly: !!o.readonly
            },
            style: {
                width: '100%', minHeight: (o.minHeight || 190) + 'px', resize: 'vertical',
                background: 'var(--surface-0)', color: 'var(--text-2)',
                border: '1px solid var(--line-2)', borderRadius: 'var(--r-1)',
                padding: '10px', fontFamily: 'var(--mono)', fontSize: '11px',
                lineHeight: '1.55', letterSpacing: '.02em', textTransform: 'none',
                whiteSpace: 'pre', overflow: 'auto', outline: 'none'
            }
        });
        ta.value = o.value || '';
        ta.addEventListener('keydown', function (e) { e.stopPropagation(); });
        return ta;
    }

    /* Clipboard API is unavailable inside CEF, execCommand is the only path. */
    function copyFrom(el) {
        var ok = false;
        try {
            el.focus();
            el.select();
            el.setSelectionRange(0, el.value.length);
            ok = document.execCommand('copy');
        } catch (e) { ok = false; }
        A.toast(ok ? 'Copied to clipboard' : 'Copy blocked, press CTRL+C', ok ? 'success' : 'warn');
        return ok;
    }

    function styleCard(m) {
        m.card.style.width = 'min(860px, 94vw)';
        m.card.style.maxWidth = '860px';
        var head = A.$('.modal-h', m.card);
        if (head) { head.classList.add('u-notch'); }
        m.body.style.maxHeight = 'min(62vh, 560px)';
        m.body.style.overflowY = 'auto';
        m.body.style.overflowX = 'hidden';
    }

    /* ==========================================================
       2. STATE READERS
       ========================================================== */

    function listOf(v) {
        if (!v) { return []; }
        if (Array.isArray(v)) { return v; }
        if (Array.isArray(v.list)) { return v.list; }
        return [];
    }

    function getMaps() { return listOf(A.state.maps); }
    function getHistory() {
        var h = A.state.history || {};
        return { list: listOf(h), index: Number(h.index) || 0 };
    }
    /* The recovery point is whatever the server flags in its map list with
       `autosave = true`; that entry's `id` IS the recovery id, so loading it
       goes through the normal mb:map {op:'load'} path. Names are never sniffed, a map called "Recovery Depot" is not an autosave. */
    function isAutosave(entry) {
        return !!entry && entry.autosave === true;
    }

    /* ==========================================================
       3. MODAL SHELL
       ========================================================== */

    function closeCurrent() {
        if (!current) { return; }
        var c = current;
        current = null;
        if (c.modal) { c.modal.close(); }
    }

    function openShell(name, spec) {
        closeCurrent();
        var m = A.modal({
            id: 'dlg:' + name,
            title: spec.title,
            index: spec.index,
            cls: 'dlg dlg-' + name,
            wide: true,
            body: [subtitle(spec.sub), spec.body],
            actions: spec.actions || [{ label: 'Close', kind: 'quiet', run: function (close) { close(); } }],
            focus: spec.focus || null,
            onClose: function () {
                if (spec.onClose) { spec.onClose(); }
                if (current && current.name === name) { current = null; }
            }
        });
        if (!m.el) { return null; }
        styleCard(m);
        current = { name: name, modal: m };
        A.emit('dialog:open', name);
        return m;
    }

    /* ==========================================================
       4. MAPS
       ========================================================== */

    function buildMaps() {
        var S = subs();
        var dismissed = false;
        var banner = A.el('div');
        var listHost = A.el('div', { style: { display: 'flex', flexDirection: 'column', gap: '6px' } });
        var headHost = A.el('div');
        var nameInput = textField({ placeholder: 'new map name', maxlength: 48, onEnter: saveAsNew });

        function refresh() { A.send('mb:map', { op: 'list' }); }

        function saveAsNew() {
            var n = nameInput.value.trim();
            if (!n) { A.toast('Type a name first', 'warn'); nameInput.focus(); return; }
            A.send('mb:map', { op: 'saveAs', name: n });
            nameInput.value = '';
            setTimeout(refresh, 250);
        }

        function loadMap(entry) {
            function go() {
                A.send('mb:map', { op: 'load', id: entry.id });
                Dialogs.close();
            }
            if (A.state.map && A.state.map.dirty) {
                A.confirm('Load "' + entry.name + '"?',
                    'The current map has unsaved changes. Loading replaces the scene and they will be lost.')
                    .then(function (ok) { if (ok) { go(); } });
            } else { go(); }
        }

        function deleteMap(entry) {
            A.confirm('Delete "' + entry.name + '"?',
                'This removes the saved map from the server. It cannot be undone.')
                .then(function (ok) {
                    if (!ok) { return; }
                    A.send('mb:map', { op: 'delete', id: entry.id });
                    setTimeout(refresh, 250);
                });
        }

        /* 'duplicate' copies the SAVED entry server-side. saveAs would have
           stored whatever scene is currently loaded under the new name. */
        function duplicateMap(entry) {
            A.prompt('Duplicate map', 'name for the copy', entry.name + ' copy').then(function (n) {
                if (!n) { return; }
                A.send('mb:map', { op: 'duplicate', id: entry.id, name: n });
                setTimeout(refresh, 250);
            });
        }

        function newMap() {
            A.confirm('Start a new map?',
                'Every object, light and world-prop removal in the scene is cleared. Save first if you need it.')
                .then(function (ok) {
                    if (!ok) { return; }
                    A.send('mb:map', { op: 'new' });
                    Dialogs.close();
                });
        }

        function paintHead() {
            var map = A.state.map || {};
            var counts = A.state.counts || {};
            A.clear(headHost);
            headHost.appendChild(block([
                bar([
                    A.el('span', {
                        cls: 'u-disp',
                        text: map.name || 'Untitled',
                        style: { fontSize: '15px', color: 'var(--text-1)', flex: '1 1 auto', minWidth: '0' }
                    }),
                    map.dirty ? A.chip('UNSAVED', { kind: 'warn', icon: 'warn' }) : A.chip('SAVED', { icon: 'check' }),
                    A.btn({
                        label: 'Save', icon: 'save', kind: 'primary', onClick: function () {
                            if (map.id) { A.send('mb:map', { op: 'save' }); setTimeout(refresh, 250); }
                            else { A.toast('Give the map a name below, then SAVE AS NEW', 'info'); nameInput.focus(); }
                        }
                    })
                ]),
                bar([
                    mono('ID ' + (map.id || ', ')),
                    mono('·', { color: 'var(--text-5)' }),
                    mono(A.fmt.int(counts.objects || 0) + ' OBJECTS'),
                    mono('·', { color: 'var(--text-5)' }),
                    mono(A.fmt.int(counts.lights || 0) + ' LIGHTS'),
                    mono('·', { color: 'var(--text-5)' }),
                    mono(A.fmt.int(counts.hides || 0) + ' REMOVALS')
                ], { style: { marginTop: '8px' } })
            ], { style: { padding: '12px', background: 'var(--surface-3)' } }));
        }

        function paintBanner() {
            A.clear(banner);
            if (dismissed) { return; }
            var auto = null;
            getMaps().forEach(function (e) { if (!auto && isAutosave(e)) { auto = e; } });
            if (!auto) { return; }
            banner.appendChild(A.el('div', {
                cls: 'dlg-banner',
                style: {
                    display: 'flex', alignItems: 'center', gap: '10px', padding: '10px 12px',
                    background: 'var(--surface-2)', border: '1px solid var(--line-2)',
                    borderRadius: 'var(--r-1)', boxShadow: 'inset 2px 0 0 var(--warn)',
                    marginBottom: '12px'
                }
            }, [
                A.el('span', { html: A.icon('history', 15), style: { color: 'var(--warn)', display: 'flex' } }),
                A.el('div', { style: { flex: '1 1 auto', minWidth: '0' } }, [
                    A.el('div', {
                        cls: 'u-mono', text: 'AUTOSAVE AVAILABLE',
                        style: { fontSize: 'var(--fs-xs)', letterSpacing: 'var(--track-label)', color: 'var(--warn)' }
                    }),
                    mono(A.fmt.int(auto.objects || 0) + ' OBJECTS · ' + relTime(auto.updated),
                        { style: { display: 'block', marginTop: '3px' } })
                ]),
                A.btn({
                    label: 'Recover', icon: 'refresh', kind: 'primary',
                    onClick: function () { loadMap(auto); }
                }),
                A.btn({
                    label: 'Dismiss', kind: 'quiet',
                    onClick: function () { dismissed = true; paintBanner(); }
                })
            ]));
        }

        function paintList() {
            A.clear(listHost);
            var maps = getMaps().slice().sort(function (a, b) {
                var av = typeof a.updated === 'number' ? a.updated : Date.parse(a.updated) || 0;
                var bv = typeof b.updated === 'number' ? b.updated : Date.parse(b.updated) || 0;
                return bv - av;
            });
            if (!maps.length) {
                listHost.appendChild(empty('NO SAVED MAPS YET'));
                return;
            }
            maps.forEach(function (e) {
                var isCur = A.state.map && A.state.map.id && String(A.state.map.id) === String(e.id);
                listHost.appendChild(listRow([
                    A.el('div', { style: { display: 'flex', alignItems: 'center', gap: '10px', minWidth: '0' } }, [
                        A.el('div', { style: { minWidth: '0' } }, [
                            A.el('div', {
                                cls: 'u-mono',
                                text: String(e.name || 'untitled') + (isAutosave(e) ? '  ·  AUTOSAVE' : ''),
                                style: {
                                    fontSize: 'var(--fs-md)', color: 'var(--text-1)',
                                    overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap'
                                }
                            }),
                            bar([
                                mono(A.fmt.int(e.objects || 0) + ' OBJ', { color: 'var(--text-4)' }),
                                mono('·', { color: 'var(--text-5)' }),
                                mono(String(e.by || 'unknown'), { color: 'var(--text-4)' }),
                                mono('·', { color: 'var(--text-5)' }),
                                mono(relTime(e.updated), { color: 'var(--text-4)' })
                            ], { style: { marginTop: '3px', gap: '6px' } })
                        ])
                    ]),
                    bar([
                        A.btn({ label: 'Load', icon: 'folder', onClick: function () { loadMap(e); } }),
                        A.btn({ icon: 'duplicate', title: 'Duplicate', onClick: function () { duplicateMap(e); } }),
                        A.btn({ icon: 'trash', kind: 'danger', title: 'Delete', onClick: function () { deleteMap(e); } })
                    ], { style: { gap: '6px', flexWrap: 'nowrap' } })
                ], { active: isCur }));
            });
        }

        function paintAll() { paintHead(); paintBanner(); paintList(); }

        S.on('maps', paintAll);
        S.on('state', paintHead);
        S.on('mapSaved', function () { paintHead(); refresh(); });
        S.on('mapLoaded', function () { paintHead(); refresh(); });
        paintAll();
        refresh();

        var body = stack([
            headHost,
            banner,
            A.el('div', {}, [
                label('// SAVED MAPS'),
                listHost
            ]),
            A.el('div', {}, [
                label('// SAVE A COPY'),
                bar([
                    A.el('div', { style: { flex: '1 1 220px', minWidth: '0' } }, nameInput),
                    A.btn({ label: 'Save as new', icon: 'save', kind: 'primary', onClick: saveAsNew })
                ]),
                note('Saving as new keeps the current scene and stores it under a fresh entry on the server.')
            ])
        ], 16);

        return {
            title: 'Maps', index: 1,
            sub: 'LOAD · SAVE · DUPLICATE · DELETE',
            body: body,
            focus: nameInput,
            actions: [
                { label: 'New map', icon: 'plus', kind: 'ghost', run: function () { newMap(); } },
                { label: 'Refresh', icon: 'refresh', kind: 'quiet', run: function () { refresh(); } },
                { label: 'Close', kind: 'quiet', run: function (close) { close(); } }
            ],
            onClose: S.dispose
        };
    }

    /* ==========================================================
       5. IMPORT / EXPORT
       ========================================================== */

    var IO_FORMATS = [
        { v: 'json', label: 'JSON', hint: 'Native map format, lossless, re-importable.' },
        { v: 'lua', label: 'LUA', hint: 'A drop-in client script that spawns the scene.' },
        { v: 'ymap', label: 'YMAP', hint: 'CodeWalker YMAP XML, build it into a stream resource.' },
        { v: 'menyoo', label: 'MENYOO', hint: 'Menyoo SpoonerLegacy XML.' },
        { v: 'csv', label: 'CSV', hint: 'model,x,y,z,rx,ry,rz per row, for spreadsheets.' },
        /* Built on the SERVER by the same pipeline as PUBLISH, then handed
           back as one text bundle — for the builder who cannot reach the
           server's exports/ folder. Takes a moment longer than the local
           formats: the map does a round trip. */
        { v: 'resource', label: 'RESOURCE', hint: 'A complete ready-to-run resource (fxmanifest + client + map + README). Split the text into the marked files, drop the folder into resources/, ensure it.' }
    ];

    /* `o.focus` = 'import' opens straight on the paste box (the Import map…
       command routes here, there is no separate import dialog). */
    function buildIO(o) {
        var S = subs();
        var fmt = 'json';
        var out = textArea({ readonly: true, minHeight: 200, placeholder: 'export output' });
        var meta = mono('', { color: 'var(--text-4)' });
        var hint = note(IO_FORMATS[0].hint);
        var inp = textArea({
            minHeight: 130,
            placeholder: 'paste JSON, Menyoo XML or CodeWalker YMAP XML here'
        });
        var additive = A.toggle({
            value: false, label: 'Additive, keep what is already in the scene'
        });

        function exportNow() {
            out.value = 'WORKING…';
            meta.textContent = '';
            A.send('mb:map', { op: 'export', fmt: fmt }).then(function (r) {
                var text = '';
                if (r && typeof r === 'object') { text = r.text || ''; }
                else if (typeof r === 'string') { text = r; }
                out.value = text;
                meta.textContent = text
                    ? (A.fmt.int(text.split('\n').length) + ' LINES · ' + A.fmt.bytes(text.length).toUpperCase())
                    : 'NOTHING TO EXPORT';
            });
        }

        var tabs = A.seg({
            options: IO_FORMATS.map(function (f) { return { v: f.v, label: f.label }; }),
            value: fmt,
            onChange: function (v) {
                fmt = v;
                /* through A.t: a raw textContent write kept every hint after
                   the first one English in translated locales */
                IO_FORMATS.forEach(function (f) { if (f.v === v) { hint.textContent = A.t(f.hint); } });
                exportNow();
            }
        });

        function importNow() {
            var text = inp.value.trim();
            if (!text) { A.toast('Paste something to import first', 'warn'); inp.focus(); return; }
            A.send('mb:map', { op: 'import', text: text, additive: additive.getValue() });
            inp.value = '';
        }

        S.on('open', exportNow);
        exportNow();

        var body = stack([
            A.el('div', {}, [
                label('// EXPORT'),
                bar([
                    A.el('div', { style: { flex: '1 1 auto' } }, tabs),
                    A.btn({ label: 'Rebuild', icon: 'refresh', kind: 'quiet', onClick: exportNow }),
                    A.btn({ label: 'Copy', icon: 'copy', kind: 'primary', onClick: function () { copyFrom(out); } })
                ]),
                A.el('div', { style: { marginTop: '10px' } }, out),
                bar([meta], { style: { marginTop: '6px' } }),
                hint
            ]),
            A.el('div', {}, [
                label('// IMPORT'),
                inp,
                bar([
                    A.el('div', { style: { flex: '1 1 auto' } }, additive),
                    A.btn({ label: 'Import', icon: 'upload', kind: 'primary', onClick: importNow })
                ], { style: { marginTop: '10px' } }),
                note('JSON, Menyoo XML and CodeWalker YMAP XML are auto-detected, no need to pick a format. '
                    + 'Without the additive toggle the current scene is replaced.')
            ])
        ], 18);

        return {
            title: 'Import / Export', index: 2,
            sub: 'FIVE FORMATS · AUTO-DETECTED IMPORT',
            body: body,
            focus: (o && o.focus === 'import') ? inp : null,
            onClose: S.dispose
        };
    }

    /* ==========================================================
       6. PUBLISH
       ========================================================== */

    var PUBLISH_FILES = [
        ['fxmanifest.lua', 'Resource manifest with the client script and the map file.'],
        ['client.lua', 'Spawns every object and light on resource start.'],
        ['map.json', 'The full scene, re-importable into the editor.'],
        ['README.md', 'Install notes, object counts and the build stamp.'],
        ['stream/<name>.ymap.xml', 'CodeWalker source for a streamed YMAP build.']
    ];

    function buildPublish() {
        var opts = {
            lights: true,
            removals: true,
            freeze: true,
            lodDist: 500
        };
        var slugEl = mono(', ', { color: 'var(--brand)' });
        var fileHost = A.el('div', { style: { display: 'flex', flexDirection: 'column', gap: '4px' } });
        var pubBtn;

        var nameInput = textField({
            placeholder: 'my_map_resource',
            value: slugify(A.state.map && A.state.map.name ? A.state.map.name : ''),
            onInput: paintSlug,
            onEnter: function () { publish(); }
        });

        function slug() { return slugify(nameInput.value); }

        function paintSlug() {
            var s = slug();
            slugEl.textContent = s || ', ';
            slugEl.style.color = s ? 'var(--brand)' : 'var(--text-5)';
            if (pubBtn) { pubBtn.setDisabled(!s); }
            paintFiles();
        }

        function paintFiles() {
            var s = slug() || 'resource';
            A.clear(fileHost);
            PUBLISH_FILES.forEach(function (f) {
                fileHost.appendChild(listRow([
                    A.el('div', { style: { display: 'flex', alignItems: 'center', gap: '10px', minWidth: '0' } }, [
                        A.el('div', { style: { minWidth: '0' } }, [
                            mono(f[0].replace('<name>', s), { color: 'var(--text-1)', size: 'var(--fs-md)' }),
                            A.el('div', {
                                text: f[1],
                                style: {
                                    fontSize: '11px', color: 'var(--text-4)',
                                    fontFamily: 'var(--font)', marginTop: '2px'
                                }
                            })
                        ])
                    ]),
                    A.el('span', { html: A.icon('check', 13), style: { color: 'var(--brand)', display: 'flex' } })
                ], { style: { padding: '7px 10px' } }));
            });
        }

        function publish() {
            var s = slug();
            if (!s) { A.toast('Name the resource first', 'warn'); nameInput.focus(); return; }
            var counts = A.state.counts || {};
            A.confirm('Publish "' + s + '"?',
                'Writes a complete FiveM resource with ' + A.fmt.int(counts.objects || 0)
                + ' objects and ' + A.fmt.int(counts.lights || 0) + ' lights. '
                + 'An existing folder with the same name is overwritten.')
                .then(function (ok) {
                    if (!ok) { return; }
                    A.send('mb:map', {
                        op: 'publish', name: s,
                        options: {
                            lights: opts.lights, removals: opts.removals,
                            freeze: opts.freeze, lodDist: opts.lodDist
                        }
                    });
                    Dialogs.close();
                });
        }

        pubBtn = A.btn({ label: 'Publish resource', icon: 'zap', kind: 'primary', onClick: publish });

        var body = stack([
            A.el('div', {}, [
                label('// RESOURCE NAME'),
                bar([
                    A.el('div', { style: { flex: '1 1 240px', minWidth: '0' } }, nameInput),
                    A.el('div', { style: { display: 'flex', alignItems: 'center', gap: '8px' } }, [
                        mono('FOLDER', { color: 'var(--text-5)' }), slugEl
                    ])
                ]),
                note('Lowercase, digits and underscores only, the slug above is the folder that gets written.')
            ]),
            A.el('div', {}, [label('// WHAT WILL BE WRITTEN'), fileHost]),
            A.el('div', {}, [
                label('// OPTIONS'),
                block(stack([
                    A.row('Include lights', A.toggle({
                        value: opts.lights, onChange: function (v) { opts.lights = v; }
                    }), 'Rebuilds the light rig on start'),
                    A.row('Include world-prop removals', A.toggle({
                        value: opts.removals, onChange: function (v) { opts.removals = v; }
                    }), 'Re-applies every deleted map prop'),
                    A.row('Freeze objects', A.toggle({
                        value: opts.freeze, onChange: function (v) { opts.freeze = v; }
                    }), 'Static props, cheaper and never drift'),
                    A.row('LOD distance', A.num({
                        value: opts.lodDist, min: 50, max: 4000, step: 25, dp: 0, unit: 'm',
                        onChange: function (v) { opts.lodDist = v; }
                    }), 'Draw distance written per object')
                ], 8))
            ]),
            note('Publishing writes the map into the server as a normal resource and starts it for everyone; it comes back after every restart.'),
            bar([
                A.el('div', { style: { flex: '1 1 auto' } }),
                pubBtn
            ])
        ], 18);

        paintSlug();

        return {
            title: 'Publish', index: 3,
            sub: 'BUILD A STANDALONE FIVEM RESOURCE',
            body: body,
            focus: nameInput,
            actions: [
                { label: 'Cancel', kind: 'quiet', run: function (close) { close(); } }
            ]
        };
    }

    /* ==========================================================
       6b. PUBLISHED, the "what do I do now" screen
       ========================================================== */

    /* A publish ends with a folder on a server the builder is not looking at,
       so a toast saying "published" leaves them to guess. Since 3.2.0 the
       default outcome is a resource under resources/ that is already RUNNING
       (d.dest === 'resources', d.live); this screen says so, and when the
       host needs one server.cfg line first (d.auto === 'needs_refresh_ace')
       it hands over that line ready to copy. The pre-3.2.0 exports/ layout
       keeps its path + ensure line + three steps. */
    function buildPublished(d) {
        d = d || {};
        var slug = String(d.slug || 'my_map');
        var pathText = String(d.path || 'exports/' + slug);
        var nested = d.nested !== false;
        var atRoot = d.atRoot === true;
        var prefix = String(d.prefix || (slug + '__'));
        var ensureLine = 'ensure ' + slug;
        var inResources = d.dest === 'resources';
        var live = d.live === true;
        var auto = String(d.auto || 'n/a');
        var aceLine = String(d.ace || 'add_ace resource.apex_mapbuilder command.refresh allow');

        /* Both readouts are real inputs so CEF's execCommand copy can reach
           them; they are styled to read as text, not as fields. */
        function copyRow(value, caption) {
            var input = A.el('input', {
                attrs: { type: 'text', readonly: 'readonly', value: value },
                style: {
                    flex: '1 1 auto', minWidth: '0', background: 'transparent',
                    border: 'none', outline: 'none', color: 'var(--text-1)',
                    font: '12.5px/1.5 var(--font-mono)', letterSpacing: '.02em'
                }
            });
            input.addEventListener('keydown', function (e) { e.stopPropagation(); });
            return A.el('div', {}, [
                label('// ' + caption),
                block(A.el('div', {
                    style: { display: 'flex', alignItems: 'center', gap: '10px' }
                }, [
                    input,
                    A.btn({
                        label: 'Copy', icon: 'copy', kind: 'quiet',
                        onClick: function () { copyFrom(input); }
                    })
                ]))
            ]);
        }

        function step(n, title, detail) {
            return listRow([
                A.el('div', { style: { display: 'flex', gap: '10px', minWidth: '0' } }, [
                    mono(String(n), { color: 'var(--brand)' }),
                    A.el('div', { style: { minWidth: '0' } }, [
                        A.el('div', { text: title, style: { color: 'var(--text-1)', fontSize: 'var(--fs-md)' } }),
                        A.el('div', {
                            text: detail,
                            style: { fontSize: '11px', color: 'var(--text-4)', marginTop: '2px' }
                        })
                    ])
                ])
            ], { style: { padding: '8px 10px' } });
        }

        /* ⚠ Every sentence here is a WHOLE, STATIC English string, because the
           NUI translates by exact lookup (A.t in core.js) and a sentence built
           with + around a slug can never match a dictionary key. The slug,
           the path and the cfg lines are data, so they are shown on their own
           lines with raw: true rather than being spliced into prose. */
        function para(text, color) {
            return A.el('div', {
                text: text,
                style: { fontSize: '12px', color: color || 'var(--text-3)', lineHeight: '1.6' }
            });
        }

        var pathBlock = A.el('div', {}, [
            label('// WHERE IT WAS WRITTEN'),
            block(A.el('span', {
                cls: 'u-mono', text: pathText, raw: true,
                style: { fontSize: 'var(--fs-sm)', color: 'var(--text-1)' }
            })),
            note(inResources
                ? 'That path is on the SERVER, not on your machine. It is a normal resource folder, copy it anywhere you like.'
                : 'That path is on the SERVER, not on your machine.')
        ]);

        var standalone = note('The resource is standalone: no framework, no dependency, no database. '
            + 'Everything it spawns is removed again when you stop it.');

        if (inResources) {
            /* A real resource under resources/. What the builder has to do
               next depends only on whether it is running. */
            var status;
            if (live) {
                status = A.el('div', {}, [
                    label('// STATUS'),
                    block(stack([
                        para('This map is LIVE. Every player on this server sees it right now.', 'var(--brand)'),
                        para('It comes back by itself after every server restart, as long as Apex Map Builder is running.'),
                        d.handedOver
                            ? para('Your working copy was handed over: the editor is empty now and the map is saved in Maps. Load it from there to edit it again, its live copy steps aside while you do.')
                            : null,
                        para('To take it offline later, run this in the server console:'),
                        A.el('span', {
                            cls: 'u-mono', text: 'mapbuilder_offline ' + slug, raw: true,
                            style: { fontSize: 'var(--fs-sm)', color: 'var(--text-1)' }
                        })
                    ].filter(Boolean), 6))
                ]);
            } else if (auto === 'needs_refresh_ace') {
                status = A.el('div', {}, [
                    label('// ONE LINE TO ADD'),
                    block(stack([
                        para('The map folder is ready, but this server did not allow the editor to run the refresh command, so FXServer cannot see the new map until the next server start.', 'var(--warn)'),
                        para('Add this line to server.cfg once. After the next restart, every publish goes live by itself:')
                    ], 6)),
                    copyRow(aceLine, 'ADD THIS TO SERVER.CFG, ONCE'),
                    note('To make this map live right now instead: run refresh in the server console, then the ensure line below.')
                ]);
            } else if (auto === 'failed') {
                status = A.el('div', {}, [
                    label('// STATUS'),
                    block(para('The map folder is ready and FXServer knows it, but it refused to start. Run the ensure line below in the server console and read the error it prints.', 'var(--warn)'))
                ]);
            } else {
                status = A.el('div', {}, [
                    label('// STATUS'),
                    block(para('Auto-start is off in the config. Run the ensure line below in the server console, or add it to server.cfg.'))
                ]);
            }

            var liveBody = stack([
                status,
                pathBlock,
                copyRow(ensureLine, live ? 'OPTIONAL: SERVER.CFG LINE' : 'START IT FROM THE CONSOLE'),
                live ? note('Add that line to server.cfg only if you want the map to start even while Apex Map Builder is stopped.') : null,
                standalone
            ].filter(Boolean), 18);

            return {
                title: 'Published', index: 3,
                sub: live ? 'LIVE ON THIS SERVER' : 'READY, ONE STEP LEFT',
                body: liveBody,
                actions: [{ label: 'Done', kind: 'primary', run: function (close) { close(); } }]
            };
        }

        var steps = A.el('div', { style: { display: 'flex', flexDirection: 'column', gap: '4px' } }, [
            step(1, 'Copy the folder into resources/',
                nested ? 'The whole folder, exactly as it is.'
                       : 'Create a folder with that name and put the files in it first.'),
            step(2, 'Add the line above to server.cfg',
                'Anywhere after your other resources.'),
            step(3, 'Restart the server',
                'Or run refresh and then the line above in the console.')
        ]);

        var body = stack([
            pathBlock,
            copyRow(ensureLine, 'ADD THIS TO SERVER.CFG'),
            A.el('div', {}, [label('// THREE STEPS'), steps]),
            nested ? null : A.el('div', {}, [
                label('// HEADS UP'),
                block(stack([
                    A.el('div', {
                        text: atRoot
                            ? 'The exports/ folder is missing on this server, so the files were written at the resource root under this prefix:'
                            : 'This server would not let the editor create a folder, so the '
                            + 'files were written loose into exports/ under this prefix:',
                        style: { fontSize: '12px', color: 'var(--warn)', lineHeight: '1.6' }
                    }),
                    A.el('span', {
                        cls: 'u-mono', text: prefix, raw: true,
                        style: { fontSize: 'var(--fs-sm)', color: 'var(--text-1)' }
                    }),
                    A.el('div', {
                        text: atRoot
                            ? 'Create the exports/ folder, then a folder named after the map inside it, move the files in, drop the prefix, and follow the steps above. The map itself is complete.'
                            : 'Move them into a folder with that name, drop the prefix, then '
                            + 'follow the steps above. The map itself is complete.',
                        style: { fontSize: '12px', color: 'var(--warn)', lineHeight: '1.6' }
                    }),
                    A.el('div', {
                        text: 'A "0_INSTALL" text file was written next to the files with these exact steps, so whoever handles them later needs nothing from this screen.',
                        style: { fontSize: '12px', color: 'var(--text-4)', lineHeight: '1.6' }
                    })
                ], 8))
            ]),
            standalone
        ].filter(Boolean), 18);

        return {
            title: 'Published', index: 3,
            sub: 'READY TO INSTALL',
            body: body,
            actions: [{ label: 'Done', kind: 'primary', run: function (close) { close(); } }]
        };
    }

    /* ==========================================================
       7. SETTINGS
       ========================================================== */

    var EDITOR_DEFAULTS = {
        camSpeed: 8, camBoost: 4, rayDist: 220, outlines: true,
        hideHud: false, networked: false, autosave: 5, poolWarn: 800,
        /* consumed by core.lua's freecam, they need a control here or the
           stored pref can never be changed from the editor */
        lookSens: 1, invertLook: false, camSmooth: 0.1, camFov: 55
    };
    var THEME_DEFAULTS = { accent: '#1F5EFF', surface: '#0A0A0B', radius: 8, alpha: 0.97 };
    var OPTION_KEYS = { camSpeed: 1, outlines: 1, hideHud: 1, networked: 1 };

    /* The settings wire is FLAT in both directions: these sixteen keys and no
       others. Lua (core.lua) buckets them into theme/prefs/opts on the way in
       and flattens them again into the `boot` push. */
    var WIRE_KEYS = [
        'accent', 'surface', 'radius', 'alpha',
        'camSpeed', 'camBoost', 'rayDist', 'outlines',
        'hideHud', 'networked', 'autosave', 'poolWarn',
        'lookSens', 'invertLook', 'camSmooth', 'camFov'
    ];

    var ACCENT_PRESETS = [
        ['Apex', '#1F5EFF'], ['Sky', '#4E9CE5'], ['Emerald', '#34C77B'],
        ['Amber', '#E5A93C'], ['Violet', '#A66DF0'], ['Volt', '#C8FF00']
    ];
    var TINT_PRESETS = [
        ['Carbon', 0, 0], ['Forest', 110, 0.42], ['Ocean', 205, 0.42],
        ['Violet', 272, 0.40], ['Ember', 22, 0.42], ['Slate', 215, 0.20]
    ];

    function readSetting(key, fallback) {
        var opt = A.state.options || {};
        var set = A.state.settings || {};
        if (OPTION_KEYS[key] && opt[key] !== undefined && opt[key] !== null) { return opt[key]; }
        if (set[key] !== undefined && set[key] !== null) { return set[key]; }
        return fallback;
    }

    function currentAccent() {
        var v = (A.state.settings && A.state.settings.accent) || '';
        if (!v) {
            v = getComputedStyle(document.documentElement).getPropertyValue('--brand').trim();
        }
        return A.color2.hexToRgb(v) ? v : THEME_DEFAULTS.accent;
    }

    function tintToHex(hue, tint) {
        return A.color2.rgbToHex(A.color2.hsvToRgb([hue, clamp(tint, 0, 1), 0.5]));
    }

    function buildSettings() {
        var S = subs();
        var draft = {};
        var k;
        for (k in EDITOR_DEFAULTS) { draft[k] = readSetting(k, EDITOR_DEFAULTS[k]); }
        draft.camBoost = readSetting('camBoost', EDITOR_DEFAULTS.camBoost);
        draft.accent = currentAccent();
        draft.surface = (A.state.settings && A.state.settings.surface) || THEME_DEFAULTS.surface;
        draft.radius = readSetting('radius', THEME_DEFAULTS.radius);
        draft.alpha = readSetting('alpha', THEME_DEFAULTS.alpha);

        var surfHsv = A.color2.rgbToHsv(A.color2.hexToRgb(draft.surface) || [10, 10, 11]);
        var tintHue = surfHsv[0];
        var tintAmt = clamp(surfHsv[1], 0, 1);

        function setEditor(key, value) {
            draft[key] = value;
            if (OPTION_KEYS[key]) { A.send('mb:setOption', { key: key, value: value }); }
        }

        /* ── 7.1 keybinds ─────────────────────────────────── */

        var keyHost = A.el('div', { style: { display: 'flex', flexDirection: 'column', gap: '14px' } });
        var capturing = false;

        function conflictMap() {
            var byCombo = {};
            A.keys.list().forEach(function (e) {
                if (!e.key) { return; }
                (byCombo[e.key] || (byCombo[e.key] = [])).push(e);
            });
            return byCombo;
        }

        function paintKeys() {
            A.clear(keyHost);
            var entries = A.keys.list();
            var byCombo = conflictMap();
            var groups = [], byGroup = {};
            entries.forEach(function (e) {
                if (!byGroup[e.group]) { byGroup[e.group] = []; groups.push(e.group); }
                byGroup[e.group].push(e);
            });
            if (!groups.length) { keyHost.appendChild(empty('NO BINDINGS REGISTERED')); return; }

            groups.forEach(function (g) {
                var rows = A.el('div', { style: { display: 'flex', flexDirection: 'column', gap: '4px' } });
                byGroup[g].forEach(function (e) {
                    var dupes = (byCombo[e.key] || []).filter(function (o) { return o.action !== e.action; });
                    var cap = A.el('button', {
                        cls: 'keycap u-mono',
                        attrs: { type: 'button' },
                        text: e.key || 'UNBOUND',
                        title: 'Click, then press the new key · ESC cancels',
                        style: {
                            minWidth: '108px', height: '24px', padding: '0 8px',
                            background: 'var(--surface-0)', color: dupes.length ? 'var(--warn)' : 'var(--text-1)',
                            border: '1px solid ' + (dupes.length ? 'var(--warn)' : 'var(--line-2)'),
                            borderRadius: 'var(--r-1)', fontSize: 'var(--fs-sm)', cursor: 'pointer'
                        }
                    });
                    cap.addEventListener('click', function () {
                        if (capturing) { return; }
                        capturing = true;
                        cap.textContent = 'PRESS A KEY';
                        cap.style.color = 'var(--brand-ink)';
                        cap.style.background = 'var(--brand)';
                        A.keys.capture(function (combo) {
                            capturing = false;
                            if (combo) { A.keys.set(e.action, combo); }
                            paintKeys();
                        });
                    });
                    var right = A.el('div', {
                        style: { display: 'flex', alignItems: 'center', gap: '8px' }
                    }, [
                        e.key !== e.def
                            ? A.btn({
                                icon: 'refresh', kind: 'quiet', title: 'Restore default (' + e.def + ')',
                                onClick: function () { A.keys.reset(e.action); paintKeys(); }
                            })
                            : null,
                        cap
                    ]);
                    rows.appendChild(listRow([
                        A.el('div', { style: { minWidth: '0' } }, [
                            A.el('div', {
                                text: e.label,
                                style: {
                                    fontFamily: 'var(--font)', fontSize: 'var(--fs-md)',
                                    color: 'var(--text-1)', overflow: 'hidden',
                                    textOverflow: 'ellipsis', whiteSpace: 'nowrap'
                                }
                            }),
                            dupes.length
                                ? mono('CONFLICTS WITH ' + dupes[0].label.toUpperCase(), {
                                    color: 'var(--warn)', style: { display: 'block', marginTop: '3px' }
                                })
                                : null
                        ]),
                        right
                    ], { style: { padding: '6px 10px' } }));
                });
                keyHost.appendChild(A.el('div', {}, [label('// ' + String(g).toUpperCase()), rows]));
            });
        }

        S.on('keys:changed', function () { if (!capturing) { paintKeys(); } });
        paintKeys();

        var keysBody = stack([
            note('Click a keycap, then press the new combination. ESC cancels the capture. '
                + 'Conflicting bindings are flagged in amber, the first registered one wins.'),
            keyHost,
            bar([
                A.btn({
                    label: 'Reset defaults', icon: 'refresh', kind: 'danger', onClick: function () {
                        A.confirm('Reset every binding?', 'All custom keys go back to the factory layout.')
                            .then(function (ok) { if (ok) { A.keys.resetAll(); paintKeys(); } });
                    }
                })
            ])
        ], 12);

        /* ── 7.2 editor ───────────────────────────────────── */

        var editorBody = stack([
            A.row('Camera speed', A.num({
                value: draft.camSpeed, min: 1, max: 60, step: 1, dp: 1, unit: 'm/s',
                onChange: function (v) { setEditor('camSpeed', v); }
            }), 'Base fly speed, scroll in world to change live'),
            A.row('Boost multiplier', A.num({
                value: draft.camBoost, min: 1, max: 12, step: 0.5, dp: 1, unit: 'x',
                onChange: function (v) { setEditor('camBoost', v); }
            }), 'Applied while the boost key is held'),
            A.row('Look sensitivity', A.num({
                value: draft.lookSens, min: 0.2, max: 3, step: 0.05, dp: 2, unit: 'x',
                onChange: function (v) { setEditor('lookSens', v); }
            }), 'Mouse speed while the right button holds freelook'),
            A.row('Invert look', A.toggle({
                value: !!draft.invertLook, onChange: function (v) { setEditor('invertLook', v); }
            }), 'Push the mouse forward to look up'),
            A.row('Camera smoothing', A.num({
                value: draft.camSmooth, min: 0.01, max: 0.6, step: 0.01, dp: 2, unit: 's',
                onChange: function (v) { setEditor('camSmooth', v); }
            }), 'Time the fly speed takes to catch up, 0.01 is snappy'),
            A.row('Field of view', A.num({
                value: draft.camFov, min: 30, max: 100, step: 1, dp: 0, unit: '°',
                onChange: function (v) { setEditor('camFov', v); }
            }), 'Applied the next time the editor opens'),
            A.row('Ray distance', A.num({
                value: draft.rayDist, min: 20, max: 1200, step: 10, dp: 0, unit: 'm',
                onChange: function (v) { setEditor('rayDist', v); }
            }), 'How far the cursor raycast reaches'),
            A.row('Selection outlines', A.toggle({
                value: !!draft.outlines, onChange: function (v) { setEditor('outlines', v); }
            }), 'Draw a blue outline on hover and selection'),
            A.row('Hide game HUD', A.toggle({
                value: !!draft.hideHud, onChange: function (v) { setEditor('hideHud', v); }
            }), 'Cleaner screenshots while building'),
            A.row('Networked objects', A.toggle({
                value: !!draft.networked, onChange: function (v) { setEditor('networked', v); }
            }), 'Spawn objects so other players see them'),
            A.row('Autosave interval', A.num({
                value: draft.autosave, min: 0, max: 60, step: 1, dp: 0, unit: 'min',
                onChange: function (v) { setEditor('autosave', v); }
            }), '0 disables autosave'),
            A.row('Pool warning', A.num({
                value: draft.poolWarn, min: 200, max: 1500, step: 50, dp: 0, unit: 'obj',
                onChange: function (v) { setEditor('poolWarn', v); }
            }), 'Warn once the shared object budget passes this, the hard cap is 1500')
        ], 8);

        /* ── 7.3 theme ────────────────────────────────────── */

        var accentCtl = A.color({
            value: A.color2.hexToRgb(draft.accent) || [31, 94, 255],
            onChange: function (rgb) {
                draft.accent = A.color2.rgbToHex(rgb);
                A.applyTheme({ accent: draft.accent });
                paintAccentPresets();
            }
        });

        var accentPresets = A.el('div', {
            style: { display: 'flex', gap: '6px', flexWrap: 'wrap' }
        });
        function paintAccentPresets() {
            A.clear(accentPresets);
            ACCENT_PRESETS.forEach(function (p) {
                var on = p[1].toUpperCase() === String(draft.accent).toUpperCase();
                var b = A.el('button', {
                    cls: 'theme-pre u-mono',
                    attrs: { type: 'button' },
                    title: p[1],
                    style: {
                        display: 'flex', alignItems: 'center', gap: '6px', height: '24px',
                        padding: '0 8px', cursor: 'pointer', fontSize: 'var(--fs-xs)',
                        letterSpacing: 'var(--track-label)',
                        background: on ? 'var(--surface-4)' : 'var(--surface-2)',
                        color: on ? 'var(--text-1)' : 'var(--text-3)',
                        border: '1px solid ' + (on ? 'var(--line-3)' : 'var(--line-1)'),
                        borderRadius: 'var(--r-1)'
                    }
                }, [
                    A.el('span', {
                        style: {
                            width: '10px', height: '10px', background: p[1],
                            borderRadius: 'var(--r-1)', display: 'block'
                        }
                    }),
                    A.el('span', { text: p[0] })
                ]);
                b.addEventListener('click', function () {
                    draft.accent = p[1];
                    accentCtl.setValue(A.color2.hexToRgb(p[1]), true);
                    A.applyTheme({ accent: p[1] });
                    paintAccentPresets();
                });
                accentPresets.appendChild(b);
            });
        }
        paintAccentPresets();

        var hueSlider, tintSlider;
        function applyTint() {
            draft.surface = tintToHex(tintHue, tintAmt);
            A.applyTheme({ surface: draft.surface });
            paintTintPresets();
        }

        var tintPresets = A.el('div', { style: { display: 'flex', gap: '6px', flexWrap: 'wrap' } });
        function paintTintPresets() {
            A.clear(tintPresets);
            TINT_PRESETS.forEach(function (p) {
                var on = Math.abs(p[1] - tintHue) < 4 && Math.abs(p[2] - tintAmt) < 0.05;
                var b = A.el('button', {
                    cls: 'theme-pre u-mono',
                    attrs: { type: 'button' },
                    text: p[0],
                    style: {
                        height: '24px', padding: '0 10px', cursor: 'pointer',
                        fontSize: 'var(--fs-xs)', letterSpacing: 'var(--track-label)',
                        background: on ? 'var(--surface-4)' : 'var(--surface-2)',
                        color: on ? 'var(--text-1)' : 'var(--text-3)',
                        border: '1px solid ' + (on ? 'var(--line-3)' : 'var(--line-1)'),
                        borderRadius: 'var(--r-1)'
                    }
                });
                b.addEventListener('click', function () {
                    tintHue = p[1]; tintAmt = p[2];
                    hueSlider.setValue(tintHue, true);
                    tintSlider.setValue(Math.round(tintAmt * 100), true);
                    applyTint();
                });
                tintPresets.appendChild(b);
            });
        }

        hueSlider = A.slider({
            value: tintHue, min: 0, max: 360, step: 1, dp: 0, label: 'Tint hue', unit: '°',
            onInput: function (v) { tintHue = v; applyTint(); }
        });
        tintSlider = A.slider({
            value: Math.round(tintAmt * 100), min: 0, max: 100, step: 1, dp: 0,
            label: 'Tint strength', unit: '%',
            onInput: function (v) { tintAmt = v / 100; applyTint(); }
        });
        paintTintPresets();

        var radiusSlider = A.slider({
            value: draft.radius, min: 0, max: 14, step: 1, dp: 0, label: 'Corner radius', unit: 'px',
            onInput: function (v) { draft.radius = v; A.applyTheme({ radius: v }); }
        });
        var alphaSlider = A.slider({
            value: Math.round(draft.alpha * 100), min: 35, max: 100, step: 1, dp: 0,
            label: 'Panel opacity', unit: '%',
            onInput: function (v) { draft.alpha = v / 100; A.applyTheme({ alpha: draft.alpha }); }
        });

        function resetTheme() {
            draft.accent = THEME_DEFAULTS.accent;
            draft.surface = THEME_DEFAULTS.surface;
            draft.radius = THEME_DEFAULTS.radius;
            draft.alpha = THEME_DEFAULTS.alpha;
            var hsv = A.color2.rgbToHsv(A.color2.hexToRgb(draft.surface));
            tintHue = hsv[0]; tintAmt = hsv[1];
            accentCtl.setValue(A.color2.hexToRgb(draft.accent), true);
            hueSlider.setValue(tintHue, true);
            tintSlider.setValue(Math.round(tintAmt * 100), true);
            radiusSlider.setValue(draft.radius, true);
            alphaSlider.setValue(Math.round(draft.alpha * 100), true);
            A.applyTheme(THEME_DEFAULTS);
            paintAccentPresets();
            paintTintPresets();
        }

        var themeBody = stack([
            A.el('div', {}, [label('// ACCENT'), accentCtl, A.el('div', { style: { marginTop: '10px' } }, accentPresets)]),
            A.el('div', {}, [label('// SURFACE TINT'), tintPresets,
                A.el('div', { style: { marginTop: '10px' } }, stack([hueSlider, tintSlider], 8))]),
            A.el('div', {}, [label('// SHAPE'), stack([radiusSlider, alphaSlider], 8)]),
            note('Changes preview live. SAVE writes them to your profile so they come back next session.'),
            bar([A.btn({ label: 'Reset theme', icon: 'refresh', kind: 'quiet', onClick: resetTheme })])
        ], 16);

        function saveAll() {
            var patch = {};
            WIRE_KEYS.forEach(function (key) {
                if (draft[key] !== undefined) { patch[key] = draft[key]; }
            });
            A.send('mb:settings', { patch: patch });
            A.state.settings = Object.assign({}, A.state.settings, patch);
            A.toast('Settings saved', 'success');
        }

        /* ── 7.4 guidance ─────────────────────────────────── */

        /* `tourDone` is not a WIRE_KEY: it is a one-off flag the tour itself
           already patches through this same channel, so clearing it here uses
           the wire that exists rather than adding a new one. */
        function showTipsAgain() {
            if (A.Shell && typeof A.Shell.resetCoach === 'function') {
                A.Shell.resetCoach();
            } else {
                A.store.set('mb2_tour_seen', false);
                A.store.set('mb2_seen_editor', false);
            }
            A.state.settings = Object.assign({}, A.state.settings, { tourDone: false });
            A.send('mb:settings', { patch: { tourDone: false } });
            A.toast('Tool tips are back. Pick a tool to see its callout.', 'success');
        }

        /* ── language ──
           Lives on the first page because it is the first thing a builder who
           does not read English needs, and hunting for it through three other
           pages of settings in a language you cannot read is the exact
           problem it exists to solve.

           ⚠ The names are written in their OWN language, never translated.
           "Alemão" is no use to somebody looking for German. */
        var LANG_NAMES = {
            en: 'English', pt: 'Português', es: 'Español',
            fr: 'Français', de: 'Deutsch', it: 'Italiano',
            nl: 'Nederlands', pl: 'Polski', sv: 'Svenska',
            tr: 'Türkçe', cs: 'Čeština', ro: 'Română',
            hu: 'Magyar', fi: 'Suomi', da: 'Dansk', no: 'Norsk',
            ru: 'Русский', ar: 'العربية', zh: '中文', ja: '日本語', ko: '한국어'
        };

        function langBody() {
            /* ⚠ AUTOMATIC IS FIRST AND IT MATTERS. Picking a language saves it
               against this machine, and a saved pick WINS over the server's
               Config.locale from then on. Without a way back, an owner who
               changed Config.locale saw nothing happen and concluded the
               translations were broken. "Automatic" clears the pick. */
            var codes = A.langs();
            var defName = LANG_NAMES[A.langDefault()] || String(A.langDefault()).toUpperCase();

            /* The option labels are `raw` so the language names are never run
               through the dictionary ("Alemão" is no use to a German), but the
               word "Automatic" is ours, so it is translated explicitly and the
               server's language is appended as data. */
            var options = [{ v: 'auto', label: A.t('Automatic') + ' (' + defName + ')', raw: true }]
                .concat(codes.map(function (c) {
                    return { v: c, label: LANG_NAMES[c] || c.toUpperCase(), raw: true };
                }));

            var seg = A.seg({
                value: A.langOwn() ? A.lang() : 'auto',
                options: options,
                onChange: function (code) {
                    /* Lua saves it and sends the dictionary back, which is what
                       repaints the interface. Nothing is applied optimistically:
                       an unknown code lands on English and the picker has to end
                       up showing what actually happened. */
                    A.send('mb:locale', { code: code });
                }
            });

            /* ⚠ Both hints are WHOLE static sentences. The NUI translates by
               exact lookup, so a sentence with the language name spliced into
               it could never match a dictionary key; the name lives in the
               option label above instead. */
            return A.row('Language', seg, {
                hint: A.langOwn()
                    ? 'Your own choice, saved on this machine. Automatic follows the server instead.'
                    : 'Following the server. Picking one here overrides it for you only.'
            });
        }

        var guidanceBody = stack([
            langBody(),
            note('The editor explains each tool with a short callout the first time you pick it, and offers '
                + 'the guided tour the first time it opens. Both are remembered, so they only ever appear once.'),
            bar([
                A.btn({
                    label: 'Show tool tips again', icon: 'help', kind: 'primary',
                    onClick: showTipsAgain
                }),
                A.btn({
                    label: 'Start the guided tour', icon: 'play', kind: 'ghost',
                    onClick: function () { Dialogs.close(); Tour.start(0); }
                })
            ])
        ], 12);

        /* ── 7.5 the page strip ───────────────────────────────
           Four pages, one strip, one on screen at a time. The old dialog
           stacked all four and made you scroll past every keybind in the
           product to reach the theme picker; the subtitle even listed the
           four names, which read like navigation but did nothing. This is
           that line, made real. */
        var PAGES = [
            { id: 'guidance', label: 'START',    icon: 'help',     title: 'Tool tips and the guided tour' },
            { id: 'keys',     label: 'KEYBINDS', icon: 'keyboard', title: 'Every shortcut, rebindable' },
            { id: 'editor',   label: 'EDITOR',   icon: 'sliders',  title: 'How the editor behaves' },
            { id: 'theme',    label: 'THEME',    icon: 'palette',  title: 'Colour, corners, opacity' }
        ];

        var pages = {
            guidance: A.section('Getting started', null, guidanceBody, { key: 'set-guidance', collapsible: false }),
            keys:     A.section('Keybinds', null, keysBody, { key: 'set-keys', collapsible: false }),
            editor:   A.section('Editor', null, editorBody, { key: 'set-editor', collapsible: false }),
            theme:    A.section('Theme', null, themeBody, { key: 'set-theme', collapsible: false })
        };

        var pageHost = A.el('div', {
            style: { display: 'flex', flexDirection: 'column', minWidth: '0' }
        }, PAGES.map(function (p) { return pages[p.id]; }));

        function showPage(id) {
            PAGES.forEach(function (p) {
                pages[p.id].classList.toggle('u-hidden', p.id !== id);
            });
            /* A fresh page starts at the top, landing halfway down KEYBINDS
               because that is where the last page was scrolled is the exact
               confusion the strip exists to remove. */
            var scroller = nav.closest ? nav.closest('.modal-b') : null;
            if (scroller) { scroller.scrollTop = 0; }
        }

        var nav = A.tabs({
            key: 'settings-page',
            value: 'guidance',
            items: PAGES,
            onChange: showPage
        });

        var body = stack([nav, pageHost], 14);
        showPage(nav.getValue());

        return {
            title: 'Settings', index: 4,
            sub: 'REMEMBERED ON THIS MACHINE',
            body: body,
            actions: [
                { label: 'Close', kind: 'quiet', run: function (close) { close(); } },
                { label: 'Save settings', icon: 'save', kind: 'primary', run: function () { saveAll(); } }
            ],
            onClose: function () {
                A.keys.cancelCapture();
                S.dispose();
            }
        };
    }

    /* ==========================================================
       8. HELP
       ========================================================== */

    /* Help answers questions, it does not list features. Every entry is a
       thing somebody actually wants to do, written as the clicks that do it.
       The key tables still live underneath, for the day they are wanted. */
    var TASKS = [
        {
            q: 'How do I get around?',
            steps: [
                'Hold the right mouse button and move the mouse to look around.',
                'W, A, S and D fly. Q goes down and E goes up.',
                'Hold SHIFT to fly faster. Scroll the wheel over the world to change the normal speed.',
                'Select something and press C to fly straight to it.'
            ]
        },
        {
            q: 'How do I place a prop?',
            steps: [
                'Click PLACE in the tool column on the left, or press B.',
                'The prop library opens. Type in its search box and click the prop you want.',
                'Move the mouse over the world, a see-through copy follows the cursor.',
                'Scroll the wheel to turn it, then click the ground to drop it.',
                'Press ESC when you have finished placing.'
            ]
        },
        {
            q: 'How do I move, turn or delete something?',
            steps: [
                'Click SELECT in the tool column, or press V.',
                'Click the object. Arrows and rings appear on it.',
                'Drag an arrow to slide it that way. Drag a ring to turn it.',
                'Press G to swap the handles between moving and turning.',
                'DELETE removes it. CTRL+Z undoes anything you regret.'
            ]
        },
        {
            q: 'How do I move a whole group of things at once?',
            steps: [
                'Click AREA in the tool column on the left.',
                'Drag on the ground to draw a box around everything you want.',
                'Everything standing in the box is now picked, the panel says how many.',
                'Drag inside the box to slide the whole lot, or scroll to turn it.',
                'Hold ALT while dragging to leave the originals behind and move a copy instead.'
            ],
            note: 'Drag a corner of the box to make it bigger or smaller. '
                + 'The box only catches things up to a certain height, raise REACHES UP in the panel for tall buildings.'
        },
        {
            q: 'How do I repeat something in a line or a grid?',
            steps: [
                'Click SELECT and click the object you want repeated.',
                'Click ARRAY in the tool column, or press R.',
                'Pick the pattern: LINE for a row, GRID for rows and columns, CIRCLE for a ring.',
                'Drag on the ground away from the object. Copies appear along the drag.',
                'Set how many and the spacing in the panel, then press APPLY.'
            ],
            note: 'Array repeats what is selected, so the selection comes first. '
                + 'With nothing selected the panel tells you and offers a button that picks an object for you.'
        },
        {
            q: 'How do I paint trees over an area?',
            steps: [
                'Click SCATTER in the tool column, or press F.',
                'In the panel, add the props you want to the list. Two or three make a natural mix.',
                'Choose BRUSH to paint freehand, or a shape to fill a rectangle, a circle or an outline.',
                'Set the brush size and how many props per area.',
                'Hold the left mouse button and paint on the ground. Hold ALT while painting to rub props out.',
                'Press APPLY to keep what you painted.'
            ],
            note: 'Scatter needs at least one prop in its list before it can paint anything. '
                + 'Until then the panel says so and offers a button that opens the library.'
        },
        {
            q: 'How do I light a build?',
            steps: [
                'Open the sun icon at the bottom of the tool column and turn on Night preview, so the lights read true.',
                'Click LIGHT in the tool column, or press L.',
                'Click where the light should go.',
                'With the light selected, set its colour, its brightness and how far it reaches in the panel.',
                'Use DUPLICATE in the light panel to copy it, then drag the copy to the next spot.'
            ]
        },
        {
            q: 'How do I remove a prop that came with the map?',
            steps: [
                'Click ERASE in the tool column, or press N.',
                'Point at the prop. It highlights when the editor can remove it.',
                'Click to remove that one, or hold ALT and click to clear everything within the radius.',
                'The removal is saved with your map and re-applied every time the map loads.'
            ]
        },
        {
            q: 'How do I save and use my map?',
            steps: [
                'Press SAVE in the top bar, or CTRL+S, and give the map a name.',
                'Open it again any time from the map name in the top bar.',
                'When it is finished, press PUBLISH and name the resource.',
                'The editor writes a normal FiveM resource folder into your server.',
                'Add it to your server config and restart the server.'
            ],
            note: 'Autosave keeps a recovery point on its own. If something goes wrong, the maps panel offers it back.'
        }
    ];

    var GESTURES = [
        ['LEFT CLICK', 'Use the tool you picked, or select the object under the cursor'],
        ['LEFT DRAG', 'Drag a handle, a gizmo arrow or a brush stroke'],
        ['SHIFT + LEFT DRAG', 'Draw a box to select everything inside it'],
        ['CTRL + LEFT CLICK', 'Add one more object to the selection, or take it out'],
        ['ALT + LEFT CLICK', 'Rub out instead of add. Scatter and Erase'],
        ['ALT + DRAG A GIZMO', 'Leave a copy behind and move the copy'],
        ['RIGHT DRAG', 'Look around'],
        ['RIGHT CLICK', 'Menu for whatever is under the cursor'],
        ['WHEEL', 'Whatever the tool is set up to change, turn a prop, brush size, how many copies'],
        ['SHIFT + WHEEL', 'The same, in smaller steps'],
        ['CTRL + WHEEL', 'How fast the camera flies'],
        ['DRAG A FIELD NAME', 'Slide the number up and down. SHIFT is faster, ALT is finer'],
        ['DOUBLE CLICK A LIST ROW', 'Rename it']
    ];

    /* Everything in Help sits on ONE grid: a fixed column for the gesture or
       the key, the explanation filling the rest. The old version mixed a
       two-column card grid (cards of eight different heights, so nothing
       lined up), inline 150px grids and a 2-up key list whose groups had
       different row counts, three different left edges on one page. */
    var HELP_CSS = [
        /* A.section is styled for the tool column, where it is inset by --pad.
           Inside a dialog that inset is a THIRD left edge next to the intro
           line and the content, so it is taken back to zero here. */
        '.dlg-help .sec-h,.dlg-help .sec-b{padding-left:0;padding-right:0}',
        '.dlg-help .help-list{display:flex;flex-direction:column;',
        'border:1px solid var(--line-1);border-radius:var(--r-3);overflow:hidden}',
        '.dlg-help .help-item + .help-item{border-top:1px solid var(--line-1)}',
        '.dlg-help .help-q{display:flex;align-items:center;gap:10px;width:100%;',
        'padding:11px 13px;background:var(--surface-2);border:0;color:var(--text-1);',
        'font:inherit;text-align:left;cursor:pointer}',
        '.dlg-help .help-q:hover{background:var(--surface-3)}',
        '.dlg-help .help-q:focus-visible{outline:2px solid var(--brand-a40);outline-offset:-2px}',
        '.dlg-help .help-qt{flex:1 1 auto;min-width:0;font-size:13px;line-height:1.3}',
        '.dlg-help .help-c{display:flex;flex:0 0 auto;color:var(--text-4);',
        'transition:transform 140ms var(--ease)}',
        '.dlg-help .help-item.closed .help-c{transform:rotate(-90deg)}',
        '.dlg-help .help-item.closed .help-a{display:none}',
        '.dlg-help .help-a{padding:10px 13px 13px;background:var(--surface-1);',
        'box-shadow:inset 2px 0 0 var(--brand)}',
        '.dlg-help .help-steps{margin:0;padding:0;list-style:none;',
        'display:flex;flex-direction:column;gap:6px}',
        '.dlg-help .help-steps li{display:grid;grid-template-columns:16px minmax(0,1fr);',
        'gap:10px;align-items:baseline}',
        '.dlg-help .help-sn{font-size:var(--fs-sm);color:var(--brand);text-align:right}',
        '.dlg-help .help-st{font-size:11.5px;line-height:1.6;color:var(--text-2)}',
        /* the one grid every key / gesture row uses */
        '.dlg-help .help-row{display:grid;grid-template-columns:210px minmax(0,1fr);',
        'gap:14px;align-items:center;padding:7px 0;border-bottom:1px solid var(--line-1)}',
        '.dlg-help .help-row:last-child{border-bottom:0}',
        '.dlg-help .help-k{display:flex;align-items:center;flex-wrap:wrap;gap:4px;min-width:0}',
        '.dlg-help .help-t{font-size:11.5px;line-height:1.5;color:var(--text-3)}',
        '.dlg-help .help-grp + .help-grp{margin-top:16px}'
    ].join('');

    (function injectHelpCss() {
        if (document.getElementById('mb2-help-css')) { return; }
        var style = A.el('style', { id: 'mb2-help-css', attrs: { type: 'text/css' } });
        style.appendChild(document.createTextNode(HELP_CSS));
        (document.head || document.documentElement).appendChild(style);
    }());

    function cheatRow(k, text) {
        return A.el('div', { cls: 'help-row' }, [
            A.el('div', { cls: 'help-k' }, [
                k ? A.kbd(k) : mono('UNBOUND', { color: 'var(--text-5)' })
            ]),
            A.el('span', { cls: 'help-t', text: text })
        ]);
    }

    /* One question per row, folded shut. Eight answers open at once is the
       wall; eight questions you can scan in a second is the page. */
    function taskRow(t) {
        var steps = A.el('ol', { cls: 'help-steps' });
        t.steps.forEach(function (s, n) {
            steps.appendChild(A.el('li', {}, [
                A.el('span', { cls: 'help-sn u-mono', text: String(n + 1) }),
                A.el('span', { cls: 'help-st', text: s })
            ]));
        });

        var answer = A.el('div', { cls: 'help-a' }, [steps, t.note ? note(t.note) : null]);
        var head = A.el('button', { cls: 'help-q', attrs: { type: 'button' } }, [
            A.el('span', { cls: 'help-qt u-disp', text: t.q }),
            A.el('span', { cls: 'help-c', html: A.icon('chevron-down', 13) })
        ]);
        var node = A.el('div', { cls: 'help-item closed' }, [head, answer]);
        head.addEventListener('click', function () { node.classList.toggle('closed'); });
        return node;
    }

    function buildHelp() {
        var S = subs();
        var keyHost = A.el('div');

        function paintKeys() {
            A.clear(keyHost);
            var byGroup = {}, groups = [];
            A.keys.list().forEach(function (e) {
                if (!byGroup[e.group]) { byGroup[e.group] = []; groups.push(e.group); }
                byGroup[e.group].push(e);
            });
            if (!groups.length) { keyHost.appendChild(empty('NO BINDINGS REGISTERED')); return; }

            /* ONE column. Two columns meant two key edges at different heights
               and groups that ran out at different points, the ragged look. */
            groups.forEach(function (g) {
                var rows = A.el('div');
                byGroup[g].forEach(function (e) { rows.appendChild(cheatRow(e.key, e.label)); });
                keyHost.appendChild(A.el('div', { cls: 'help-grp' }, [
                    label(String(g).toUpperCase()), rows
                ]));
            });
        }

        S.on('keys:changed', paintKeys);
        paintKeys();

        var tasksBody = A.el('div', { cls: 'help-list' }, TASKS.map(taskRow));

        var gestureHost = A.el('div');
        GESTURES.forEach(function (g) { gestureHost.appendChild(cheatRow(g[0], g[1])); });

        var body = stack([
            note('Answers first. Click a question to see the exact clicks, in order. '
                + 'The mouse and keyboard lists are underneath if you want them.'),
            A.section('How do I…', null, tasksBody, { key: 'help-tasks' }),
            A.section('What the mouse does', null, gestureHost, { key: 'help-mouse', open: false }),
            A.section('Every shortcut', null, keyHost, { key: 'help-keys', open: false })
        ], 14);

        return {
            title: 'Help', index: 5,
            sub: 'STEP BY STEP · MOUSE · SHORTCUTS',
            body: body,
            actions: [
                {
                    label: 'Start the tour', icon: 'play', kind: 'primary',
                    run: function (close) { close(); Tour.start(); }
                },
                { label: 'Close', kind: 'quiet', run: function (close) { close(); } }
            ],
            onClose: S.dispose
        };
    }

    /* ==========================================================
       9. HISTORY
       ========================================================== */

    function buildHistory() {
        var S = subs();
        var host = A.el('div', { style: { display: 'flex', flexDirection: 'column', gap: '4px' } });
        var head = A.el('div');

        function paint() {
            var h = getHistory();
            A.clear(head);
            head.appendChild(bar([
                mono(A.fmt.int(h.list.length) + ' STATES'),
                mono('·', { color: 'var(--text-5)' }),
                mono('STEP ' + A.fmt.int(h.index), { color: 'var(--brand)' })
            ]));

            A.clear(host);
            if (!h.list.length) { host.appendChild(empty('NOTHING TO UNDO YET')); return; }
            h.list.forEach(function (row, n) {
                var idx = row.i === undefined ? n : row.i;
                var isCur = Number(idx) === Number(h.index);
                var el = listRow([
                    A.el('div', { style: { display: 'flex', alignItems: 'center', gap: '10px', minWidth: '0' } }, [
                        mono(String(row.label || 'step'), {
                            color: isCur ? 'var(--text-1)' : 'var(--text-3)', size: 'var(--fs-md)',
                            style: { overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }
                        })
                    ]),
                    isCur
                        ? mono('CURRENT', { color: 'var(--brand)' })
                        : mono(idx < h.index ? 'UNDO TO' : 'REDO TO', { color: 'var(--text-5)' })
                ], { active: isCur, style: { padding: '6px 10px', cursor: isCur ? 'default' : 'pointer' } });
                if (!isCur) {
                    el.addEventListener('click', function () {
                        A.send('mb:history', { op: 'jump', index: idx });
                    });
                }
                host.appendChild(el);
            });
        }

        S.on('history', paint);
        paint();
        A.send('mb:history', { op: 'list' });

        var body = stack([
            head,
            note('Click any state to jump straight to it. Jumping past the current step replays the commands in order.'),
            host
        ], 12);

        return {
            title: 'History', index: 6,
            sub: 'UNDO STACK · JUMP TO ANY STATE',
            body: body,
            actions: [
                { label: 'Undo', icon: 'undo', kind: 'quiet', run: function () { A.send('mb:history', { op: 'undo' }); } },
                { label: 'Redo', icon: 'redo', kind: 'quiet', run: function () { A.send('mb:history', { op: 'redo' }); } },
                { label: 'Close', kind: 'quiet', run: function (close) { close(); } }
            ],
            onClose: S.dispose
        };
    }

    /* ==========================================================
       10. ABOUT
       ========================================================== */

    var LIMITS = [
        ['Object cap', '2 200 hard · warning at 1 200 and 1 800'],
        ['Undo depth', 'Bounded by the editor config, old steps drop off the stack'],
        ['Network', 'Nothing leaves the machine: no CDN, no telemetry, no external fetch'],
        ['Lights', 'Drawn per frame by the client, heavy rigs cost frames at night'],
        ['World removals', 'Client-side only, re-applied from the map on load'],
        ['Publish', 'Writes into the server resources folder, a restart picks it up']
    ];

    var CREDITS = [
        ['Build', 'Apex Mapbuilder v3, "Forge"'],
        ['Author', 'Apex Scriptz'],
        ['Engine', 'FiveM natives only · Lua 5.4 · no external libraries'],
        ['Interface', 'Apex Studio · Space Grotesk + Geist + Geist Mono, self-hosted'],
        ['Icons', 'Original geometric set drawn for this build'],
        ['Formats', 'JSON · Lua · CodeWalker YMAP XML · Menyoo XML · CSV']
    ];

    function kvRow(k, v) {
        return A.el('div', {
            style: {
                display: 'grid', gridTemplateColumns: '130px 1fr', gap: '10px',
                alignItems: 'baseline', padding: '6px 0', borderBottom: '1px solid var(--line-1)'
            }
        }, [
            mono(k, { color: 'var(--text-4)' }),
            A.el('span', {
                text: v,
                style: { fontFamily: 'var(--font)', fontSize: '11.5px', color: 'var(--text-2)', lineHeight: '1.55' }
            })
        ]);
    }

    function buildAbout() {
        var ver = (A.state.config && A.state.config.version) || A.version || '3.1.0';
        var counts = A.state.counts || {};

        var hero = block(bar([
            A.el('div', { style: { flex: '1 1 auto', minWidth: '0' } }, [
                A.el('div', {
                    cls: 'u-disp', text: 'APEX MAPBUILDER',
                    style: { fontSize: '22px', color: 'var(--text-1)', lineHeight: '1.1' }
                }),
                mono('FORGE · BY APEX SCRIPTZ', { style: { display: 'block', marginTop: '6px' } })
            ]),
            A.el('div', {
                cls: 'u-disp', text: 'V' + ver,
                style: { fontSize: '26px', color: 'var(--brand)', letterSpacing: '-.02em' }
            })
        ]), { style: { background: 'var(--surface-3)', padding: '16px' } });
        hero.classList.add('u-notch');

        var scene = block(bar([
            mono(A.fmt.int(counts.objects || 0) + ' OBJECTS'),
            mono('·', { color: 'var(--text-5)' }),
            mono(A.fmt.int(counts.lights || 0) + ' LIGHTS'),
            mono('·', { color: 'var(--text-5)' }),
            mono(A.fmt.int(counts.hides || 0) + ' REMOVALS'),
            mono('·', { color: 'var(--text-5)' }),
            mono(A.fmt.int(counts.undo || 0) + ' UNDO STEPS')
        ]));

        var creditsHost = A.el('div');
        CREDITS.forEach(function (c) { creditsHost.appendChild(kvRow(c[0], c[1])); });
        var limitsHost = A.el('div');
        LIMITS.forEach(function (c) { limitsHost.appendChild(kvRow(c[0], c[1])); });

        var body = stack([
            hero,
            scene,
            cols([
                A.el('div', {}, [label('// CREDITS'), creditsHost]),
                A.el('div', {}, [label('// LIMITS'), limitsHost])
            ], '1fr 1fr', 22),
            note('Built for the Record Server RecordKit. Report anything odd with the exact steps that produced it, '
                + 'the history panel tells you what the editor thought it was doing.')
        ], 16);

        return {
            title: 'About', index: 7,
            sub: 'VERSION · CREDITS · LIMITS',
            body: body,
            actions: [
                {
                    label: 'Start the tour', icon: 'play', kind: 'quiet',
                    run: function (close) { close(); Tour.start(); }
                },
                { label: 'Close', kind: 'primary', run: function (close) { close(); } }
            ]
        };
    }

    /* ==========================================================
       11. SPOTLIGHT TOUR (#tour)
       ========================================================== */

    function centreRect(w, h) {
        var vw = window.innerWidth || 1280, vh = window.innerHeight || 720;
        var left = Math.round((vw - w) / 2), top = Math.round((vh - h) / 2);
        return { left: left, top: top, width: w, height: h, right: left + w, bottom: top + h };
    }

    /* The first two steps are the two things a first-timer has to understand
       before anything else works: the rail picks the tool, the right panel is
       where that tool is set up. Everything after that is a feature tour. */
    var TOUR_STEPS = [
        {
            sel: ['#rail-tools'],
            title: 'Start here: pick a tool',
            text: 'This column is every tool the editor has. Click one and the editor does that one job, '
                + 'Place drops props, Array repeats them, Scatter paints them over an area. '
                + 'The tool you are using is the blue tile.'
        },
        {
            sel: ['#panel-tool', '#panel'],
            title: 'Then set it up over here',
            text: 'The panel on the right always belongs to the tool you just picked, and it walks you through it: '
                + 'numbered steps at the top, the few settings that matter in the middle, APPLY at the bottom. '
                + 'Anything fussy is folded away under ADVANCED until you want it.'
        },
        {
            sel: ['#status', '#st-center'],
            title: 'The line that tells you what to do',
            text: 'The bar along the bottom always names your next move in plain words, '
                + 'what to click, where to drag, when to press APPLY. '
                + 'If you are ever unsure, read that line.'
        },
        {
            sel: ['#drawer', '#rail-tools'],
            title: 'The prop library',
            text: 'Search thousands of props, filter by category, star favourites and build collections. '
                + 'Hovering a prop shows it in the world before you commit.'
        },
        {
            rect: function () { return centreRect(320, 300); },
            title: 'Moving what you placed',
            text: 'Click an object and arrows appear on it. Drag an arrow to move it along one direction, '
                + 'the flat squares to slide it, the rings to turn it. Hold ALT while dragging to leave a copy behind.'
        },
        {
            sel: ['#panel-scene', '#panel'],
            title: 'The list of everything',
            text: 'Every object, light and removal in the map is listed here. Rename, lock, hide, group '
                + 'and jump the camera to anything. This is how a big build stays manageable.'
        },
        {
            sel: ['#tb-right', '#topbar'],
            title: 'Saving',
            text: 'SAVE keeps the map on the server, and autosave quietly keeps a recovery point. '
                + 'The map name in the top bar tells you when there are unsaved changes.'
        },
        {
            sel: ['#tb-right', '#topbar'],
            title: 'Publishing',
            text: 'PUBLISH turns the map into a normal FiveM resource, manifest, script, map file and a README. '
                + 'Drop the folder into your server and restart.'
        },
        {
            sel: ['#tb-center', '#topbar'],
            title: 'When you cannot find something',
            text: 'Press CTRL+K and type. It searches every command and every prop by name. '
                + 'F1 opens the help guide with step-by-step answers.'
        }
    ];

    var Tour = (function () {
        var host = null, panes = null, ring = null, call = null;
        var idx = 0, running = false;

        function ensure() {
            if (host) { return host; }
            host = A.$('#tour');
            if (!host) { return null; }
            A.clear(host);
            host.style.position = 'fixed';
            host.style.left = '0';
            host.style.top = '0';
            host.style.right = '0';
            host.style.bottom = '0';
            host.style.zIndex = '90';
            host.style.pointerEvents = 'auto';
            host.style.display = 'none';

            panes = ['t', 'b', 'l', 'r'].map(function (k) {
                return A.el('div', {
                    cls: 'tour-pane tour-pane-' + k,
                    style: { position: 'fixed', background: 'var(--scrim)' }
                });
            });
            /* A ring is a ring. The old one also carried `inset 0 2px 0`, the
               seam every active row in the product wears, which drew a blue
               bar across the top INSIDE the cut-out, over whatever was being
               pointed at. On a spotlight that reads as a misdrawn edge. */
            ring = A.el('div', {
                cls: 'tour-ring',
                style: {
                    position: 'fixed', border: '1px solid var(--brand)',
                    borderRadius: '0px', pointerEvents: 'none'
                }
            });
            call = A.el('div', {
                cls: 'tour-call u-notch',
                style: {
                    position: 'fixed', width: '340px', maxWidth: 'calc(100vw - 24px)',
                    background: 'var(--surface-2)', border: '1px solid var(--line-2)',
                    padding: '14px', boxShadow: 'inset 0 2px 0 var(--brand)'
                }
            });
            panes.forEach(function (p) { host.appendChild(p); });
            host.appendChild(ring);
            host.appendChild(call);
            return host;
        }

        /* The highlight follows the target's own corner radius. A square ring
           drawn around the rail, whose tiles and panel are rounded, is the
           other half of "the outline does not line up". */
        var lastRadius = '0px';

        function rectOf(step) {
            lastRadius = '0px';
            if (step.rect) { return step.rect(); }
            var el = null;
            (step.sel || []).forEach(function (s) {
                if (el) { return; }
                var n = A.$(s);
                if (!n) { return; }
                var r = n.getBoundingClientRect();
                if (r.width > 6 && r.height > 6) {
                    el = r;
                    try {
                        var br = getComputedStyle(n).borderTopLeftRadius;
                        if (br && parseFloat(br) > 0) {
                            lastRadius = (parseFloat(br) + 6) + 'px';
                        }
                    } catch (e) { /* computed style is best-effort */ }
                }
            });
            return el || centreRect(320, 300);
        }

        /* ⚠ Clamp the EDGES, not the origin-plus-size.
           The old maths clamped `left` to 0 and then still added the full
           padding to the width, so a target flush against a screen edge, the
           rail, the top bar, the status bar, got 0px of padding on one side
           and 12px on the other. The cut-out sat visibly off-centre from the
           thing it was supposed to be pointing at. Working in edges keeps the
           padding symmetrical wherever there is room and simply truncates
           where there is not. */
        function paintPanes(r) {
            var pad = 6;
            var vw = window.innerWidth, vh = window.innerHeight;
            var x = clamp(r.left - pad, 0, vw);
            var y = clamp(r.top - pad, 0, vh);
            var x2 = clamp((r.left + r.width) + pad, 0, vw);
            var y2 = clamp((r.top + r.height) + pad, 0, vh);
            var w = Math.max(0, x2 - x), h = Math.max(0, y2 - y);

            panes[0].style.cssText = base('0px', '0px', vw + 'px', y + 'px');
            panes[1].style.cssText = base('0px', (y + h) + 'px', vw + 'px', Math.max(0, vh - y - h) + 'px');
            panes[2].style.cssText = base('0px', y + 'px', x + 'px', h + 'px');
            panes[3].style.cssText = base((x + w) + 'px', y + 'px', Math.max(0, vw - x - w) + 'px', h + 'px');

            ring.style.left = x + 'px';
            ring.style.top = y + 'px';
            ring.style.width = w + 'px';
            ring.style.height = h + 'px';
            ring.style.borderRadius = lastRadius;
            return { left: x, top: y, width: w, height: h, right: x + w, bottom: y + h };
        }

        function base(l, t, w, h) {
            return 'position:fixed;background:var(--scrim);left:' + l + ';top:' + t
                + ';width:' + w + ';height:' + h + ';';
        }

        function place(r) {
            var cw = call.offsetWidth, ch = call.offsetHeight;
            var vw = window.innerWidth, vh = window.innerHeight, gap = 14, edge = 12;
            var x, y;
            if (r.bottom + gap + ch + edge <= vh) { x = r.left; y = r.bottom + gap; }
            else if (r.top - gap - ch >= edge) { x = r.left; y = r.top - gap - ch; }
            else if (r.right + gap + cw + edge <= vw) { x = r.right + gap; y = r.top; }
            else if (r.left - gap - cw >= edge) { x = r.left - gap - cw; y = r.top; }
            else { x = (vw - cw) / 2; y = vh - ch - 24; }
            call.style.left = Math.round(clamp(x, edge, Math.max(edge, vw - cw - edge))) + 'px';
            call.style.top = Math.round(clamp(y, edge, Math.max(edge, vh - ch - edge))) + 'px';
        }

        function dots() {
            var row = A.el('div', { style: { display: 'flex', gap: '4px', alignItems: 'center' } });
            TOUR_STEPS.forEach(function (s, i) {
                row.appendChild(A.el('span', {
                    style: {
                        width: i === idx ? '14px' : '5px', height: '5px',
                        background: i === idx ? 'var(--brand)' : 'var(--line-3)',
                        transition: 'width var(--fast) var(--ease)'
                    }
                }));
            });
            return row;
        }

        function paint() {
            var step = TOUR_STEPS[idx];
            A.clear(call);
            call.appendChild(bar([
                mono(A.tf('STEP %s OF %s', A.fmt.int(idx + 1), A.fmt.int(TOUR_STEPS.length)),
                    { color: 'var(--brand)' }),
                A.el('div', { style: { flex: '1 1 auto' } }),
                dots()
            ]));
            call.appendChild(A.el('div', {
                cls: 'u-disp', text: step.title,
                style: { fontSize: '15px', color: 'var(--text-1)', margin: '10px 0 6px' }
            }));
            call.appendChild(A.el('p', {
                text: step.text,
                style: {
                    margin: '0', fontFamily: 'var(--font)', fontSize: '11.5px',
                    lineHeight: '1.65', color: 'var(--text-2)'
                }
            }));
            call.appendChild(bar([
                A.btn({ label: 'Exit', kind: 'quiet', onClick: stop }),
                A.el('div', { style: { flex: '1 1 auto' } }),
                A.btn({ label: 'Back', icon: 'chevron-left', kind: 'ghost', disabled: idx === 0, onClick: back }),
                A.btn({
                    label: idx === TOUR_STEPS.length - 1 ? 'Finish' : 'Next',
                    icon: 'chevron-right', kind: 'primary', onClick: next
                })
            ], { style: { marginTop: '14px', gap: '6px' } }));

            var r = paintPanes(rectOf(step));
            place(r);
        }

        function next() {
            if (idx >= TOUR_STEPS.length - 1) { stop(); return; }
            idx += 1;
            paint();
        }
        function back() {
            if (idx <= 0) { return; }
            idx -= 1;
            paint();
        }

        function onKey(e) {
            if (!running) { return; }
            if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); stop(); }
            else if (e.key === 'ArrowRight' || e.key === 'Enter' || e.key === ' ') {
                e.preventDefault(); e.stopPropagation(); next();
            } else if (e.key === 'ArrowLeft') { e.preventDefault(); e.stopPropagation(); back(); }
            else { e.stopPropagation(); }
        }
        var onResize = A.throttle(function () { if (running) { paint(); } }, 80);

        /* The spotlight covers the whole screen, so it only ever goes up when
           nothing else needs the cursor: no question waiting for an answer,
           no tool gesture halfway through. */
        function blocked() {
            if (A.modalOpen()) { return true; }
            var S = A.Shell;
            return !!(S && typeof S.isDragging === 'function' && S.isDragging());
        }

        function start(at) {
            if (!ensure()) { return; }
            closeCurrent();
            if (blocked()) { return; }
            idx = clamp(Number(at) || 0, 0, TOUR_STEPS.length - 1);
            running = true;
            host.style.display = 'block';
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
            if (host) { host.style.display = 'none'; }
            document.body.classList.remove('touring');
            document.removeEventListener('keydown', onKey, true);
            window.removeEventListener('resize', onResize);
            A.store.set('mb2_tour_seen', true);
            /* localStorage only covers this client; the flat `tourDone` pref
               is KVP-backed, so the tour stays done after a cache wipe. */
            A.state.settings = Object.assign({}, A.state.settings, { tourDone: true });
            A.send('mb:settings', { patch: { tourDone: true } });
            A.emit('tour:end', idx);
        }

        return {
            start: start, stop: stop,
            next: next, back: back,
            isRunning: function () { return running; },
            steps: TOUR_STEPS,
            seen: function () { return A.store.get('mb2_tour_seen', false) === true; }
        };
    }());

    Dialogs.tour = Tour;

    /* ==========================================================
       12. PUBLIC API + REGISTRATION
       ========================================================== */

    var BUILDERS = {
        maps: buildMaps,
        io: buildIO,
        publish: buildPublish,
        published: buildPublished,
        settings: buildSettings,
        help: buildHelp,
        history: buildHistory,
        about: buildAbout
    };

    Dialogs.open = function (name, data) {
        if (!BUILDERS[name]) {
            A.toast('Unknown dialog "' + name + '"', 'error');
            return null;
        }
        if (Tour.isRunning()) { Tour.stop(); }
        var spec;
        try { spec = BUILDERS[name](data); }
        catch (e) {
            console.error('[mb2] dialog "' + name + '"', e);
            A.toast('That panel failed to open', 'error');
            return null;
        }
        return openShell(name, spec);
    };

    Dialogs.close = function () { closeCurrent(); };
    Dialogs.isOpen = function (name) {
        return !!current && (name === undefined || current.name === name);
    };
    Dialogs.current = function () { return current ? current.name : null; };
    Dialogs.names = NAMES.slice();
    Dialogs.toggle = function (name) {
        if (Dialogs.isOpen(name)) { Dialogs.close(); return null; }
        return Dialogs.open(name);
    };
    /* app.js's clearTransient() takes the spotlight down with the rest of the
       floating UI whenever the editor opens or closes. */
    Dialogs.closeTour = function () { Tour.stop(); };

    /* The Lua side closing the editor must not leave a modal behind. */
    A.on('close', function () { Tour.stop(); closeCurrent(); });

    /* First run: the tour IS the onboarding, so it has to start itself.
       The flag it keys on is "has this person ever opened the editor", held
       locally AND, through the settings wire, in their KVP profile, so a
       cleared cache does not run the tour a second time.

       app.js's router runs its own `open` handler (which clears transient UI)
       before this listener, so the spotlight is not taken back down the moment
       it goes up; the delay only lets the first state push paint the chrome
       the steps point at. */
    var OPENED_KEY = 'mb2_seen_editor';
    var tourChecked = false;

    function neverOpenedBefore() {
        if (A.store.get(OPENED_KEY, false) === true) { return false; }
        if (Tour.seen()) { return false; }
        return !(A.state.settings && A.state.settings.tourDone);
    }

    A.on('open', function () {
        if (tourChecked) { return; }
        tourChecked = true;

        var first = neverOpenedBefore();
        A.store.set(OPENED_KEY, true);
        if (!first) { return; }

        var tries = 0;

        /* OFFER it, do not seize the screen. The tour dims the whole viewport
           with scrim panes, and starting that by itself over someone's first
           look at the world reads as the editor being broken, not as help.
           A toast with an action is the polite version: ignore it and it goes
           away, click it and the tour runs. */
        function offer() {
            tries += 1;
            if (!A.state.open || Tour.isRunning()) { return; }
            var busy = Dialogs.isOpen() || A.modalOpen()
                || (A.Shell && typeof A.Shell.isDragging === 'function' && A.Shell.isDragging());
            if (busy) {
                if (tries < 6) { window.setTimeout(offer, 1200); }
                return;
            }
            A.toast('First time here? Press F1 for the step-by-step guide, or run the tour from Help.', 'info');
        }

        window.setTimeout(offer, 1400);
    });

    var COMMANDS = [
        ['dlg.maps', 'Maps: load, save, duplicate', 'Project', 'CTRL+O', 'folder', 'maps'],
        ['dlg.io', 'Import / export the map', 'Project', 'CTRL+E', 'download', 'io'],
        ['dlg.publish', 'Publish as a resource', 'Project', 'CTRL+SHIFT+P', 'zap', 'publish'],
        ['dlg.history', 'History: jump to a state', 'Edit', 'CTRL+SHIFT+H', 'history', 'history'],
        ['dlg.settings', 'Settings: keys, editor, theme', 'Application', 'CTRL+COMMA', 'gear', 'settings'],
        ['dlg.help', 'Help & shortcuts', 'Application', 'F1', 'help', 'help'],
        ['dlg.about', 'About Apex Mapbuilder', 'Application', '', 'info', 'about']
    ];

    var booted = false;

    function registerCommands() {
        if (booted) { return; }
        booted = true;
        COMMANDS.forEach(function (c) {
            A.commands.add({
                id: c[0], label: c[1], group: c[2], keys: c[3], icon: c[4],
                run: function () { Dialogs.toggle(c[5]); }
            });
        });
        A.commands.add({
            id: 'dlg.tour', label: 'Start the guided tour', group: 'Application',
            icon: 'play', run: function () { Tour.start(0); }
        });
        A.keys.register('dialog.close', {
            def: 'ESC', label: 'Close the open dialog', group: 'Application',
            when: function () { return Dialogs.isOpen() || Tour.isRunning(); },
            run: function () {
                if (Tour.isRunning()) { Tour.stop(); } else { closeCurrent(); }
            }
        });
    }

    /* Idempotent boot: self-boots on core:ready, and app.js may call it again. */
    Dialogs.init = registerCommands;

    if (A.ready) { registerCommands(); }
    else { A.once('core:ready', registerCommands); }

}(window, document));

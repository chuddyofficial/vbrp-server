/* ============================================================
   APEX HEIST CREATOR v1, library.js
   Global `A.Library`: the left drawer (#drawer).
     HEISTS     every saved heist: search, load, duplicate, delete,
                export, toggle live / enabled, NEW HEIST, IMPORT
     TEMPLATES  the catalog templates: USE HERE / USE REAL COORDINATES
   Bus events: library:open, library:close.
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var Library = {};
    A.Library = Library;

    var isOpen = false;
    var tab = 'heists';
    var query = '';
    var templatesAsked = false;

    var elHead = null, elBody = null, elDrawer = null;
    var elTabs = null, elFind = null, elCount = null, elTitle = null, elActs = null;

    /* ==========================================================
       1. HELPERS
       ========================================================== */

    function heists() { return Array.isArray(A.state.heists) ? A.state.heists : []; }
    function templates() { return Array.isArray(A.state.templates) ? A.state.templates : []; }
    function draft() { return A.state.draft || null; }

    function filtered(list, fields) {
        if (!query) { return list.slice(); }
        var out = [];
        list.forEach(function (row) {
            var best = -1;
            fields.forEach(function (f) {
                var s = A.fuzzy(query, String(row[f] || ''));
                if (s > best) { best = s; }
            });
            if (best >= 0) { out.push({ row: row, s: best }); }
        });
        out.sort(function (a, b) { return b.s - a.s; });
        return out.map(function (r) { return r.row; });
    }

    /* Loading another heist while the draft is dirty asks first. */
    function guardDirty(what) {
        if (!A.state.dirty) { return Promise.resolve(true); }
        return A.confirm('Unsaved changes', A.tf('The current draft has unsaved changes. %s and lose them?', what), { ok: 'Continue', danger: true });
    }

    function catTile(catId, size) {
        var c = A.hc.cat(catId);
        return A.el('span', {
            cls: 'hcard-ico', html: A.icon(c.icon || 'flag', size || 16),
            style: { color: A.hc.catColor(catId) }
        });
    }

    /* ==========================================================
       2. HEAD
       ========================================================== */

    function buildHead() {
        A.clear(elHead);

        elTitle = A.el('span', { cls: 'dr-t u-mono', text: 'HEISTS' });
        elCount = A.el('span', { cls: 'dr-n u-mono', text: '0', raw: true });
        var close = A.el('button', { cls: 'dr-x', attrs: { type: 'button' }, title: 'Close  ESC', html: A.icon('x', 14) });
        close.addEventListener('click', function () { Library.close(); });
        elHead.appendChild(A.el('div', { cls: 'dr-bar' }, [elTitle, elCount, close]));

        elTabs = A.tabs({
            cls: 'dr-tabs',
            value: tab,
            items: [
                { id: 'heists', label: 'HEISTS', icon: 'list', title: 'Every saved heist on this server' },
                { id: 'templates', label: 'TEMPLATES', icon: 'folder', title: 'Ready heists you can drop where you stand' }
            ],
            onChange: function (v) { Library.setTab(v); }
        });
        elHead.appendChild(A.el('div', { cls: 'dr-tabs-w' }, [elTabs]));

        var input = A.el('input', {
            cls: 'dr-in', attrs: { type: 'text', spellcheck: 'false', autocomplete: 'off', placeholder: A.t('Search') }
        });
        input.value = query;
        var clear = A.el('button', { cls: 'dr-clear', attrs: { type: 'button' }, title: 'Clear', html: A.icon('x', 12) });
        clear.addEventListener('click', function () { input.value = ''; query = ''; render(); input.focus(); });
        input.addEventListener('input', function () { query = input.value.trim(); render(); });
        input.addEventListener('keydown', function (e) {
            if (e.key === 'Escape') { if (input.value) { input.value = ''; query = ''; render(); } else { input.blur(); Library.close(); } e.preventDefault(); }
            e.stopPropagation();
        });
        elFind = A.el('div', { cls: 'dr-find' }, [A.el('span', { cls: 'dr-find-i', html: A.icon('search', 13) }), input, clear]);
        elFind.input = input;
        elHead.appendChild(elFind);

        elActs = A.el('div', { cls: 'dr-acts' });
        elHead.appendChild(elActs);
    }

    function paintHead() {
        if (!elTitle) { return; }
        elTitle.textContent = A.t(tab === 'heists' ? 'HEISTS' : 'TEMPLATES');
        elCount.textContent = String(tab === 'heists' ? heists().length : templates().length);
        elTabs.setValue(tab, true);
        A.clear(elActs);
        if (tab === 'heists') {
            elActs.appendChild(A.btn({ label: 'NEW HEIST', icon: 'plus', kind: 'primary', cls: 'dr-new', onClick: function () { Library.newHeist(); } }));
            elActs.appendChild(A.btn({ label: 'IMPORT', icon: 'upload', kind: 'quiet', cls: 'dr-imp', onClick: function () { Library.importDialog(); } }));
        } else {
            elActs.appendChild(A.el('div', { cls: 'dr-lead', text: 'A template is a finished heist. USE HERE drops every point around you, with your heading. Then drag the markers into place.' }));
        }
    }

    /* ==========================================================
       3. HEIST CARDS
       ========================================================== */

    function heistCard(h) {
        var bp = draft();
        var active = !!(bp && bp.id && bp.id === h.id);
        var c = A.hc.cat(h.category);

        var go = A.ibtn({
            icon: 'pin', title: 'Travel to its start point',
            onClick: function (e) { e.stopPropagation(); A.send('hc:gotoHeist', { id: h.id }); }
        });
        var more = A.ibtn({ icon: 'more', title: 'Actions', onClick: function (e, node) { openHeistMenu(h, node); } });
        var live = A.el('span', {
            cls: 'hcard-live u-mono' + (h.live ? ' on' : '') + (h.enabled === false ? ' off' : ''),
            text: h.enabled === false ? 'DISABLED' : (h.live ? 'LIVE' : 'OFF')
        });
        var node = A.el('div', {
            cls: 'hcard' + (active ? ' active' : ''),
            attrs: { role: 'button', tabindex: '0' },
            title: A.tf('Open %s', h.name || 'Untitled')
        }, [
            catTile(h.category, 17),
            A.el('div', { cls: 'hcard-c' }, [
                A.el('div', { cls: 'hcard-top' }, [
                    A.el('span', { cls: 'hcard-name', text: h.name || 'Untitled', raw: true }),
                    live
                ]),
                A.el('div', { cls: 'hcard-meta u-mono' }, [
                    A.el('span', { text: A.t(c.label || h.category), raw: true }),
                    A.el('span', { cls: 'hcard-sep', text: '·', raw: true }),
                    A.el('span', { text: A.tf('%s stages', h.stages || 0), raw: true }),
                    A.el('span', { cls: 'hcard-sep', text: '·', raw: true }),
                    A.el('span', { text: A.tf('%s plays', h.plays || 0), raw: true })
                ]),
                A.el('div', { cls: 'hcard-foot' }, [
                    A.dots({ value: h.difficulty || 1, readonly: true, cls: 'sm', title: 'Difficulty' }),
                    A.el('span', { cls: 'hcard-when u-mono', text: h.updated ? A.fmt.rel(h.updated) : '', raw: true })
                ])
            ]),
            go,
            more
        ]);
        node.addEventListener('click', function (e) {
            if (e.target.closest && e.target.closest('.ibtn')) { return; }
            loadHeist(h);
        });
        node.addEventListener('keydown', function (e) {
            if (e.key === 'Enter') { loadHeist(h); e.preventDefault(); }
        });
        node.addEventListener('contextmenu', function (e) { e.preventDefault(); openHeistMenu(h, more); });
        return node;
    }

    function loadHeist(h) {
        var bp = draft();
        if (bp && bp.id === h.id && !A.state.dirty) { A.toast('This heist is already open.', 'info'); return; }
        guardDirty(A.tf('Open "%s"', h.name || 'Untitled')).then(function (ok) {
            if (!ok) { return; }
            A.send('hc:load', { id: h.id });
            A.toast(A.tf('Opening %s', h.name || 'Untitled'), 'info');
        });
    }

    function openHeistMenu(h, anchor) {
        var S = A.Shell;
        if (!S || !S.openPop) { return; }
        S.openPop('heist-' + h.id, anchor, 'pop-heist', h.name || 'Untitled', function (body, close) {
            body.appendChild(S.popItem({ icon: 'folder', label: 'Open', run: function () { close(); loadHeist(h); } }));
            body.appendChild(S.popItem({ icon: 'duplicate', label: 'Duplicate', run: function () { close(); A.send('hc:duplicate', { id: h.id }); } }));
            body.appendChild(S.popItem({
                icon: 'pin', label: 'Travel to it',
                run: function () { close(); A.send('hc:gotoHeist', { id: h.id }); }
            }));
            body.appendChild(A.el('div', { cls: 'pop-sep' }));
            body.appendChild(S.popItem({
                icon: 'zap', label: h.live ? 'Take offline' : 'Go live', active: !!h.live,
                run: function () { close(); A.send('hc:setLive', { id: h.id, live: !h.live }); }
            }));
            body.appendChild(S.popItem({
                icon: h.enabled === false ? 'eye-off' : 'eye', label: h.enabled === false ? 'Enable' : 'Disable',
                run: function () { close(); A.send('hc:setEnabled', { id: h.id, enabled: h.enabled === false }); }
            }));
            body.appendChild(S.popItem({ icon: 'refresh', label: 'Reset cooldown', run: function () { close(); A.send('hc:resetCooldown', { id: h.id }); } }));
            body.appendChild(A.el('div', { cls: 'pop-sep' }));
            body.appendChild(S.popItem({ icon: 'download', label: 'Export JSON', run: function () { close(); A.send('hc:export', { id: h.id }); } }));
            body.appendChild(S.popItem({
                icon: 'trash', label: 'Delete', kind: 'danger',
                run: function () {
                    close();
                    A.confirm('Delete heist', A.tf('Delete "%s" for good? Players will no longer see it.', h.name || 'Untitled'), { ok: 'Delete', danger: true, okIcon: 'trash' })
                        .then(function (yes) { if (yes) { A.send('hc:delete', { id: h.id }); } });
                }
            }));
        });
    }

    /* ==========================================================
       4. TEMPLATE CARDS
       ========================================================== */

    function templateCard(t) {
        var useHere = A.btn({
            label: 'USE HERE', icon: 'pin', kind: 'primary', cls: 'tcard-b',
            title: 'Drop this template around where you stand, with your heading',
            onClick: function () { useTemplate(t, 'player'); }
        });
        var useReal = t.hasCoords ? A.btn({
            label: 'REAL COORDINATES', icon: 'map', kind: 'quiet', cls: 'tcard-b',
            title: 'Keep the template at its real place on the default map',
            onClick: function () { useTemplate(t, 'catalog'); }
        }) : null;
        return A.el('div', { cls: 'tcard' }, [
            A.el('div', { cls: 'tcard-h' }, [
                catTile(t.category, 17),
                A.el('div', { cls: 'tcard-hc' }, [
                    A.el('span', { cls: 'tcard-name', text: t.name }),
                    A.el('span', { cls: 'tcard-meta u-mono', text: A.tf('%s stages', t.stages || 0), raw: true })
                ]),
                A.dots({ value: t.difficulty || 1, readonly: true, cls: 'sm', title: 'Difficulty' })
            ]),
            t.description ? A.el('p', { cls: 'tcard-d', text: t.description }) : null,
            A.el('div', { cls: 'tcard-acts' }, [useHere, useReal])
        ]);
    }

    function useTemplate(t, at) {
        guardDirty(A.tf('Start from the template "%s"', t.name)).then(function (ok) {
            if (!ok) { return; }
            A.send('hc:template', { id: t.id, at: at });
            A.toast(at === 'player' ? A.tf('%s placed around you. Drag the markers into place.', t.name) : A.tf('%s loaded at its real coordinates.', t.name), 'success');
            Library.close();
            if (A.Shell) { A.Shell.setSection('stages'); }
        });
    }

    /* ==========================================================
       5. RENDER
       ========================================================== */

    function render() {
        if (!elBody) { return; }
        paintHead();
        A.clear(elBody);
        if (tab === 'heists') {
            var list = filtered(heists(), ['name', 'category', 'author']);
            if (!list.length) {
                elBody.appendChild(A.el('div', { cls: 'lib-empty' }, [
                    A.el('span', { cls: 'lib-empty-i', html: A.icon('bank', 22) }),
                    A.el('div', { cls: 'lib-empty-t u-mono', text: query ? 'No heist matches' : 'No saved heists yet' }),
                    A.el('div', { cls: 'lib-empty-h', text: query ? 'Try another word, or clear the search.' : 'Press NEW HEIST, or drop a template from the TEMPLATES tab.' })
                ]));
                return;
            }
            var grid = A.el('div', { cls: 'hlist' });
            list.forEach(function (h) { grid.appendChild(heistCard(h)); });
            elBody.appendChild(grid);
        } else {
            var tl = filtered(templates(), ['name', 'category', 'description']);
            if (!tl.length) {
                elBody.appendChild(A.el('div', { cls: 'lib-empty' }, [
                    A.el('span', { cls: 'lib-empty-i', html: A.icon('folder', 22) }),
                    A.el('div', { cls: 'lib-empty-t u-mono', text: query ? 'No template matches' : 'Loading templates' }),
                    A.el('div', { cls: 'lib-empty-h', text: query ? 'Try another word.' : 'The template list is on its way from the server.' })
                ]));
                return;
            }
            var tg = A.el('div', { cls: 'tlist' });
            tl.forEach(function (t) { tg.appendChild(templateCard(t)); });
            elBody.appendChild(tg);
        }
    }

    /* ==========================================================
       6. DIALOGS: NEW HEIST, IMPORT, EXPORT
       ========================================================== */

    Library.newHeist = function () {
        guardDirty('Start a new heist').then(function (ok) {
            if (!ok) { return; }
            var cats = A.hc.cats();
            var grid = A.el('div', { cls: 'cat-grid' });
            var m;
            cats.forEach(function (c) {
                var b = A.el('button', { cls: 'cat-tile', attrs: { type: 'button' }, title: c.label }, [
                    A.el('span', { cls: 'cat-tile-i', html: A.icon(c.icon || 'flag', 20), style: { color: A.hc.catColor(c.id) } }),
                    A.el('span', { cls: 'cat-tile-l', text: c.label })
                ]);
                b.addEventListener('click', function () {
                    m.close();
                    A.send('hc:new', { category: c.id });
                    A.toast(A.tf('New %s heist. Give it a name and place the start point.', A.t(c.label).toLowerCase()), 'success');
                    Library.close();
                    if (A.Shell) { A.Shell.setSection('overview'); }
                });
                grid.appendChild(b);
            });
            m = A.modal({
                title: 'New heist',
                icon: 'plus',
                sub: 'Pick a category',
                body: A.el('div', { cls: 'modal-stack' }, [
                    A.el('p', { cls: 'modal-txt', text: 'The category sets the icon, the blip and the default police code. Everything can be changed later.' }),
                    grid
                ]),
                autoFocus: false
            });
        });
    };

    Library.importDialog = function () {
        var area = A.el('textarea', {
            cls: 'modal-in modal-area',
            attrs: { spellcheck: 'false', placeholder: A.t('Paste the heist JSON here') }
        });
        area.addEventListener('keydown', function (e) { e.stopPropagation(); });
        A.modal({
            title: 'Import heist',
            icon: 'upload',
            wide: true,
            body: A.el('div', { cls: 'modal-stack' }, [
                A.el('p', { cls: 'modal-txt', text: 'Paste a heist exported from this creator. It is added to the list as a new heist, nothing is overwritten.' }),
                area
            ]),
            focus: area,
            actions: [
                { label: 'Cancel', kind: 'quiet', run: function (close) { close(); } },
                {
                    label: 'Import', icon: 'upload', kind: 'primary', run: function (close) {
                        var text = area.value.trim();
                        if (!text) { A.toast('Nothing to import.', 'warn'); return; }
                        try { JSON.parse(text); } catch (e) { A.toast('That is not valid JSON.', 'error'); return; }
                        A.send('hc:import', { json: text });
                        close();
                        A.toast('Importing the heist.', 'info');
                    }
                }
            ]
        });
    };

    Library.exportModal = function (name, json) {
        var area = A.el('textarea', { cls: 'modal-in modal-area', attrs: { spellcheck: 'false', readonly: 'readonly' } });
        area.value = json || '';
        area.addEventListener('keydown', function (e) { e.stopPropagation(); });
        A.modal({
            title: A.tf('Export %s', name || 'heist'),
            rawTitle: true,
            icon: 'download',
            wide: true,
            body: A.el('div', { cls: 'modal-stack' }, [
                A.el('p', { cls: 'modal-txt', text: 'Copy this JSON and paste it into IMPORT on another server, or keep it as a backup.' }),
                area
            ]),
            autoFocus: false,
            actions: [
                { label: 'Close', kind: 'quiet', run: function (close) { close(); } },
                { label: 'Copy', icon: 'copy', kind: 'primary', run: function () { area.focus(); area.select(); A.copyText(area.value); } }
            ]
        });
    };

    Library.exportDraft = function (bp) {
        if (!bp) { A.toast('There is no draft to export.', 'warn'); return; }
        var json;
        try { json = JSON.stringify(bp, null, 2); } catch (e) { json = ''; }
        Library.exportModal(bp.name || 'draft', json);
    };

    /* ==========================================================
       7. PUBLIC API
       ========================================================== */

    Library.isOpen = function () { return isOpen; };
    Library.tab = function () { return tab; };

    Library.setTab = function (v) {
        tab = v === 'templates' ? 'templates' : 'heists';
        if (tab === 'templates' && !templatesAsked) { templatesAsked = true; A.send('hc:templates', {}); }
        render();
        A.emit('library:open', tab);
    };

    Library.open = function (which) {
        if (which) { tab = which === 'templates' ? 'templates' : 'heists'; }
        if (tab === 'templates' && !templatesAsked) { templatesAsked = true; A.send('hc:templates', {}); }
        if (tab === 'heists') { A.send('hc:list', {}); }
        isOpen = true;
        if (elDrawer) { elDrawer.classList.add('open'); }
        render();
        A.emit('library:open', tab);
        setTimeout(function () { if (elFind && elFind.input && isOpen) { elFind.input.focus(); } }, 60);
    };

    Library.close = function () {
        if (!isOpen) { return; }
        isOpen = false;
        if (elDrawer) { elDrawer.classList.remove('open'); }
        if (A.Shell) { A.Shell.closePop(); }
        A.emit('library:close', tab);
    };

    Library.toggle = function (which) {
        if (isOpen && (!which || which === tab)) { Library.close(); } else { Library.open(which); }
    };

    Library.render = render;

    /* ==========================================================
       8. BOOT + PUSHES
       ========================================================== */

    function build() {
        elDrawer = A.$('#drawer');
        elHead = A.$('#drawer-head');
        elBody = A.$('#drawer-body');
        if (!elDrawer || !elHead || !elBody) { return; }
        buildHead();
        render();
    }

    var booted = false;
    function boot() {
        if (booted) { return; }
        booted = true;
        build();
        A.on('nui:heistList', function () { if (isOpen) { render(); } });
        A.on('nui:templates', function () { templatesAsked = true; if (isOpen) { render(); } });
        A.on('nui:exported', function (d) { if (d && d.json !== undefined) { Library.exportModal(d.name, d.json); } });
        A.on('state:draft', function () { if (isOpen && tab === 'heists') { render(); } });
        A.on('nui:close', function () { Library.close(); });
        A.on('shell:rebuilt', function () { build(); });
    }

    Library.init = boot;

    if (A.ready) { boot(); } else { A.on('core:ready', boot); }

}(window, document));

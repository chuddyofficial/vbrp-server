(function () {
    'use strict';

    const $ = (id) => document.getElementById(id);
    const app = $('app');
    const loginScreen = $('loginScreen');
    const desktopScreen = $('desktopScreen');
    const windowsEl = $('windows');
    const taskApps = $('taskApps');
    const startMenu = $('startMenu');

    const officer = {
        name: 'Officer', rank: '-', callsign: '---', dept: 'Police',
        onDuty: false, terminalId: '-', version: '-', station: '-',
    };

    // ---------------------------------------------------------------- helpers
    function pad(n) { return String(n).padStart(2, '0'); }

    function el(tag, cls, text) {
        const e = document.createElement(tag);
        if (cls) e.className = cls;
        if (text !== undefined && text !== null) e.textContent = String(text);
        return e;
    }

    function fmtDur(sec) {
        sec = Math.max(0, Math.floor(sec || 0));
        return pad(Math.floor(sec / 3600)) + ':' + pad(Math.floor((sec % 3600) / 60)) + ':' + pad(sec % 60);
    }

    function fmtStamp(epoch) {
        if (!epoch) return '-';
        const d = new Date(epoch * 1000);
        return d.toLocaleDateString() + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes());
    }

    function post(name, data) {
        return fetch('https://' + GetParentResourceName() + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).then((r) => r.json()).catch(() => null);
    }

    // server call through the whitelisted client bridge; resolves { ok, data }
    async function api(method, arg) {
        const res = await post('api', { method: method, arg: arg === undefined ? null : arg });
        return res && res.ok ? res : { ok: false };
    }

    // icons are static constants (never built from data)
    const ICONS = {
        duty: 'M12 2a5 5 0 1 0 0 10 5 5 0 0 0 0-10Zm0 12c-4.4 0-8 2.2-8 5v3h16v-3c0-2.8-3.6-5-8-5Z',
        mdt: 'M4 3h16a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2h-6v2h3v2H7v-2h3v-2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Zm1 2v9h14V5H5Zm2 2h6v2H7V7Zm0 3h10v2H7v-2Z',
        roster: 'M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8Zm8 0a3 3 0 1 0 0-6 3 3 0 0 0 0 6ZM9 13c-3.3 0-7 1.6-7 4v3h14v-3c0-2.4-3.7-4-7-4Zm8 .2c3 .3 5 1.7 5 3.8v3h-4v-3c0-1.3-.4-2.5-1-3.8Z',
        bulletin: 'M4 4h16v13H8l-4 4V4Zm3 4v2h10V8H7Zm0 4v2h7v-2H7Z',
        shift: 'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Zm1 5v5.4l4 2.4-1 1.7-5-3V7h2Z',
        reports: 'M6 2h9l5 5v15H6V2Zm8 1.5V8h4.5L14 3.5ZM8 12v2h8v-2H8Zm0 4v2h8v-2H8Z',
        about: 'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Zm-1 5h2v2h-2V7Zm0 4h2v7h-2v-7Z',
    };

    function svgIcon(key) {
        const wrap = document.createElement('span');
        wrap.innerHTML = '<svg viewBox="0 0 24 24"><path d="' + ICONS[key] + '"/></svg>';
        return wrap.firstChild;
    }

    // coloured app tile (Windows style flat icon); size is set by the parent class
    function tile(key) {
        const t = el('span', 'tile c-' + key);
        t.appendChild(svgIcon(key));
        return t;
    }

    // ---------------------------------------------------------------- clock / tray
    function tick() {
        const now = new Date();
        const t = now.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
        $('trayTime').textContent = t;
        $('trayDate').textContent = now.toLocaleDateString();
        $('lockTime').textContent = t;
        $('lockDate').textContent = now.toLocaleDateString([], { weekday: 'long', month: 'long', day: 'numeric' });
    }
    setInterval(tick, 1000);
    tick();

    function renderTray() {
        $('trayName').textContent = officer.name;
        $('trayMeta').textContent = officer.callsign + ' | ' + officer.rank;
        const s = $('trayStatus');
        s.textContent = officer.onDuty ? 'ON DUTY' : 'OFF DUTY';
        s.className = 'tray-status ' + (officer.onDuty ? 'on' : 'off');
        $('smName').textContent = officer.name;
        $('smMeta').textContent = officer.callsign + ' | ' + officer.rank + ' | ' + officer.dept;
    }

    // ---------------------------------------------------------------- window manager
    const wins = {};
    const tbtns = {};
    let zTop = 10;
    let focusedId = null;
    let cascade = 0;

    function closeMenus() {
        Array.from(document.querySelectorAll('.menu-pop')).forEach((m) => m.remove());
        Array.from(document.querySelectorAll('.menu-btn.open')).forEach((m) => m.classList.remove('open'));
    }

    function paintTaskbar() {
        Object.keys(tbtns).forEach((k) => {
            const w = wins[k];
            tbtns[k].classList.toggle('running', !!w);
            tbtns[k].classList.toggle('focused', !!w && focusedId === k && !w.el.classList.contains('hidden'));
        });
    }

    function focusWin(id) {
        Object.keys(wins).forEach((k) => wins[k].el.classList.remove('focused'));
        const w = wins[id];
        if (!w) { focusedId = null; paintTaskbar(); return; }
        zTop += 1;
        w.el.style.zIndex = zTop;
        w.el.classList.add('focused');
        focusedId = id;
        paintTaskbar();
    }

    function minimizeWin(id) {
        const w = wins[id];
        if (!w) return;
        w.el.classList.add('hidden');
        w.el.classList.remove('focused');
        if (focusedId === id) focusedId = null;
        paintTaskbar();
    }

    function restoreWin(id) {
        const w = wins[id];
        if (!w) return;
        w.el.classList.remove('hidden');
        focusWin(id);
    }

    function closeWin(id) {
        const w = wins[id];
        if (!w) return;
        if (w.cleanup) { try { w.cleanup(); } catch (e) { /* ignore */ } }
        w.el.remove();
        delete wins[id];
        if (focusedId === id) focusedId = null;
        paintTaskbar();
    }

    function closeAllWins() {
        Object.keys(wins).forEach(closeWin);
        closeMenus();
    }

    function toggleMax(id) {
        const w = wins[id];
        if (!w) return;
        w.el.classList.toggle('max');
        w.maxBtn.classList.toggle('is-max', w.el.classList.contains('max'));
        w.maxBtn.title = w.el.classList.contains('max') ? 'Restore Down' : 'Maximize';
    }

    function makeDraggable(win, bar) {
        let dragging = false, ox = 0, oy = 0;
        bar.addEventListener('mousedown', (e) => {
            if (e.target.closest('button') || win.classList.contains('max')) return;
            dragging = true;
            const r = win.getBoundingClientRect();
            ox = e.clientX - r.left;
            oy = e.clientY - r.top;
            e.preventDefault();
        });
        window.addEventListener('mousemove', (e) => {
            if (!dragging) return;
            const host = windowsEl.getBoundingClientRect();
            let x = e.clientX - host.left - ox;
            let y = e.clientY - host.top - oy;
            x = Math.max(0, Math.min(x, host.width - win.offsetWidth));
            y = Math.max(0, Math.min(y, host.height - win.offsetHeight));
            win.style.left = x + 'px';
            win.style.top = y + 'px';
        });
        window.addEventListener('mouseup', () => { dragging = false; });
    }

    // menu bar with working dropdowns: File / View / Help
    function buildMenubar(id, extraFile, extraView) {
        const bar = el('div', 'menubar');
        function add(label, items) {
            const b = el('button', 'menu-btn', label);
            b.type = 'button';
            b.addEventListener('mousedown', (e) => e.stopPropagation());
            b.addEventListener('click', (e) => {
                e.stopPropagation();
                const was = b.classList.contains('open');
                closeMenus();
                if (was) return;
                b.classList.add('open');
                const pop = el('div', 'menu-pop');
                items.forEach((it) => {
                    if (it === '-') { pop.appendChild(el('div', 'menu-sep')); return; }
                    const mi = el('button', 'menu-item', it[0]);
                    mi.type = 'button';
                    mi.addEventListener('click', (ev) => { ev.stopPropagation(); closeMenus(); it[1](); });
                    pop.appendChild(mi);
                });
                pop.style.left = b.offsetLeft + 'px';
                bar.appendChild(pop);
            });
            bar.appendChild(b);
        }
        add('File', (extraFile || []).concat(extraFile && extraFile.length ? ['-'] : [], [['Close', () => closeWin(id)]]));
        add('View', (extraView || []).concat(extraView && extraView.length ? ['-'] : [], [
            ['Maximize / Restore', () => toggleMax(id)],
            ['Minimize', () => minimizeWin(id)],
        ]));
        add('Help', [['About this workstation', () => openApp('about')]]);
        return bar;
    }

    function openApp(id) {
        startMenu.classList.add('hidden');
        closeMenus();
        const def = APPS.find((a) => a.id === id);
        if (!def) return;
        if (wins[id]) {
            if (wins[id].el.classList.contains('hidden') || focusedId !== id) restoreWin(id);
            return;
        }

        const win = el('div', 'win');
        win.style.width = def.w + 'rem';
        win.style.height = def.h + 'rem';
        const off = (cascade % 6) * 2.6;
        cascade += 1;

        const bar = el('div', 'win-bar');
        const title = el('div', 'win-title');
        title.appendChild(tile(def.icon));
        title.appendChild(el('span', null, def.title));
        const ctl = el('div', 'win-ctl');
        const bMin = el('button', 'c-min'); bMin.title = 'Minimize';
        const bMax = el('button', 'c-max'); bMax.title = 'Maximize';
        const bX = el('button', 'c-x'); bX.title = 'Close';
        bMin.type = bMax.type = bX.type = 'button';
        bMin.appendChild(el('i')); bMax.appendChild(el('i')); bX.appendChild(el('i'));
        ctl.appendChild(bMin); ctl.appendChild(bMax); ctl.appendChild(bX);
        bar.appendChild(title); bar.appendChild(ctl);

        const body = el('div', 'win-body');
        const status = el('div', 'win-status');
        const statusText = el('span', null, 'Ready');
        status.appendChild(statusText);
        const ctx = {
            setStatus: (t) => { statusText.textContent = t; },
            menus: { file: [], view: [] },
        };
        // app code may fill ctx.menus before the menu bar is built
        win.appendChild(bar);
        const menuHolder = el('div', 'menu-holder');
        win.appendChild(menuHolder);
        win.appendChild(body);
        win.appendChild(status);
        windowsEl.appendChild(win);

        const host = windowsEl.getBoundingClientRect();
        const rem = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
        win.style.left = Math.max(0, Math.min(12 + off, host.width / rem - def.w)) + 'rem';
        win.style.top = Math.max(0, Math.min(2 + off, host.height / rem - def.h)) + 'rem';

        wins[id] = { el: win, cleanup: null, maxBtn: bMax };

        win.addEventListener('mousedown', () => { closeMenus(); if (focusedId !== id) focusWin(id); });
        bMin.addEventListener('click', () => minimizeWin(id));
        bMax.addEventListener('click', () => toggleMax(id));
        bX.addEventListener('click', () => closeWin(id));
        bar.addEventListener('dblclick', (e) => { if (!e.target.closest('button')) toggleMax(id); });
        makeDraggable(win, bar);

        wins[id].cleanup = def.render(body, ctx) || null;
        menuHolder.appendChild(buildMenubar(id, ctx.menus.file, ctx.menus.view));
        focusWin(id);
    }

    // ---------------------------------------------------------------- app: Duty
    function renderDuty(body, ctx) {
        body.classList.add('pad');
        const top = el('div', 'duty-top');
        const av = el('div', 'user-avatar');
        const avImg = document.createElement('img'); avImg.src = 'badge.png'; avImg.alt = '';
        av.appendChild(avImg);
        const left = el('div', 'grow');
        left.appendChild(el('div', 'h2', officer.name));
        left.appendChild(el('div', 'sub', officer.callsign + ' | ' + officer.rank + ' | ' + officer.dept));
        const pill = el('span', 'pill off', 'OFF DUTY');
        top.appendChild(av); top.appendChild(left); top.appendChild(pill);

        const card = el('div', 'card timer-card');
        card.appendChild(el('div', 'sub', 'Current shift time'));
        const timer = el('div', 'big-timer', '00:00:00');
        card.appendChild(timer);

        const grid = el('div', 'stat-grid');
        function stat(k) {
            const s = el('div', 'card stat');
            s.appendChild(el('div', 'k', k));
            const v = el('div', 'v', '-');
            s.appendChild(v);
            grid.appendChild(s);
            return v;
        }
        const vSince = stat('On duty since');
        const vTotal = stat('Total this session');
        const vStation = stat('Station');
        const vTerm = stat('Terminal');
        vStation.textContent = officer.station;
        vTerm.textContent = officer.terminalId;

        const btn = el('button', 'duty-btn go', 'GO ON DUTY');
        btn.type = 'button';
        const msg = el('div', 'err');
        msg.style.minHeight = '2rem';

        body.appendChild(top); body.appendChild(card); body.appendChild(grid); body.appendChild(btn); body.appendChild(msg);

        let snap = null, fetchedAt = 0, busy = false;

        function paint() {
            const on = officer.onDuty;
            pill.textContent = on ? 'ON DUTY' : 'OFF DUTY';
            pill.className = 'pill ' + (on ? 'on' : 'off');
            btn.textContent = on ? 'GO OFF DUTY' : 'GO ON DUTY';
            btn.className = 'duty-btn ' + (on ? 'stop' : 'go');
            ctx.setStatus(on ? 'Status: on duty' : 'Status: off duty');
            if (snap) {
                const el_s = (Date.now() - fetchedAt) / 1000;
                const running = snap.onDuty && snap.since;
                timer.textContent = running ? fmtDur((snap.now - snap.since) + el_s) : '00:00:00';
                vSince.textContent = running ? fmtStamp(snap.since) : 'Not on duty';
                vTotal.textContent = fmtDur(snap.totalSeconds + (running ? el_s : 0));
            }
        }

        async function refresh() {
            const r = await api('dutyState');
            if (r.ok && r.data) {
                snap = r.data;
                fetchedAt = Date.now();
                officer.onDuty = !!snap.onDuty;
                renderTray();
            }
            paint();
        }
        ctx.menus.view.push(['Refresh', refresh]);

        btn.addEventListener('click', async () => {
            if (busy) return;
            busy = true; btn.disabled = true; msg.textContent = '';
            const res = await post('toggleDuty', {});
            if (res && typeof res.onDuty === 'boolean') {
                officer.onDuty = res.onDuty;
                renderTray();
                await refresh();
            } else {
                msg.textContent = 'Uplink error - status unchanged.';
            }
            btn.disabled = false; busy = false;
        });

        paint();
        refresh();
        const iv = setInterval(paint, 1000);
        return () => clearInterval(iv);
    }

    // ---------------------------------------------------------------- app: MDT
    function renderMDT(body, ctx) {
        const wrap = el('div', 'mdt-wrap');
        const g = el('div', 'big-tile');
        g.appendChild(tile('mdt'));
        wrap.appendChild(g);
        wrap.appendChild(el('div', 'h2', 'Mobile Data Terminal'));
        wrap.appendChild(el('div', 'sub', 'Records, warrants, vehicles, citizens, cases and dispatch.'));
        const btn = el('button', 'btn pri big', 'Launch MDT');
        btn.type = 'button';
        const msg = el('div', 'err');
        wrap.appendChild(btn); wrap.appendChild(msg);
        body.appendChild(wrap);
        ctx.setStatus('MDT launcher');
        btn.addEventListener('click', async () => {
            btn.disabled = true; msg.textContent = '';
            const res = await post('openMDT', {});
            if (res && res.ok) {
                msg.className = 'okmsg';
                msg.textContent = 'Opening MDT...';
            } else {
                msg.className = 'err';
                msg.textContent = (res && res.error) || 'Could not reach the MDT.';
                btn.disabled = false;
            }
        });
    }

    // ---------------------------------------------------------------- app: Roster
    function renderRoster(body, ctx) {
        const tb = el('div', 'toolbar');
        const rb = el('button', 'btn', 'Refresh');
        rb.type = 'button';
        const t = el('div', 'tb-title grow', 'Units on Duty');
        tb.appendChild(rb); tb.appendChild(t);
        const holder = el('div', 'lv-wrap');
        body.appendChild(tb); body.appendChild(holder);

        async function load() {
            holder.textContent = '';
            holder.appendChild(el('div', 'empty', 'Loading...'));
            ctx.setStatus('Loading...');
            const r = await api('roster');
            holder.textContent = '';
            if (!r.ok || !Array.isArray(r.data)) {
                holder.appendChild(el('div', 'empty', 'Roster unavailable.'));
                ctx.setStatus('Roster unavailable');
                return;
            }
            t.textContent = 'Units on Duty (' + r.data.length + ')';
            ctx.setStatus(r.data.length + ' item(s)');
            if (r.data.length === 0) { holder.appendChild(el('div', 'empty', 'No units on duty.')); return; }
            const tbl = el('table', 'tbl');
            const thead = el('thead');
            const hr = el('tr');
            ['Callsign', 'Name', 'Rank', 'Department'].forEach((h) => hr.appendChild(el('th', null, h)));
            thead.appendChild(hr); tbl.appendChild(thead);
            const tbd = el('tbody');
            r.data.forEach((u) => {
                const tr = el('tr');
                tr.appendChild(el('td', null, u.callsign));
                tr.appendChild(el('td', null, u.name));
                tr.appendChild(el('td', null, u.grade));
                tr.appendChild(el('td', null, u.dept));
                tr.addEventListener('click', () => {
                    Array.from(tbd.children).forEach((c) => c.classList.remove('sel'));
                    tr.classList.add('sel');
                });
                tbd.appendChild(tr);
            });
            tbl.appendChild(tbd);
            holder.appendChild(tbl);
        }
        rb.addEventListener('click', load);
        ctx.menus.view.push(['Refresh', load]);
        load();
    }

    // ---------------------------------------------------------------- app: Bulletin
    function renderBulletin(body, ctx) {
        body.classList.add('pad');
        body.appendChild(el('div', 'h2', 'Station Bulletin'));
        const holder = el('div');
        holder.style.marginTop = '1.2rem';
        body.appendChild(holder);
        holder.appendChild(el('div', 'empty', 'Loading...'));
        ctx.setStatus('Loading...');
        api('bulletins').then((r) => {
            holder.textContent = '';
            if (!r.ok || !Array.isArray(r.data) || r.data.length === 0) {
                holder.appendChild(el('div', 'empty', 'No notices posted.'));
                ctx.setStatus('0 notices');
                return;
            }
            ctx.setStatus(r.data.length + ' notice(s)');
            r.data.forEach((b) => {
                const lvl = (b.level === 'urgent' || b.level === 'warning') ? b.level : 'info';
                const c = el('div', 'card bul ' + lvl);
                const col = el('div', 'grow');
                col.appendChild(el('div', 't', b.title));
                col.appendChild(el('div', 'd', lvl.toUpperCase() + (b.date ? ' | ' + b.date : '')));
                col.appendChild(el('div', 'x', b.text));
                c.appendChild(col);
                holder.appendChild(c);
            });
        });
    }

    // ---------------------------------------------------------------- app: Shift log
    function renderShift(body, ctx) {
        const tb = el('div', 'toolbar');
        const total = el('div', 'tb-title grow', 'My Shift Log');
        tb.appendChild(total);
        const holder = el('div', 'lv-wrap');
        body.appendChild(tb); body.appendChild(holder);
        holder.appendChild(el('div', 'empty', 'Loading...'));
        ctx.setStatus('Loading...');
        api('shiftLog').then((r) => {
            holder.textContent = '';
            if (!r.ok || !r.data) {
                holder.appendChild(el('div', 'empty', 'Shift log unavailable.'));
                ctx.setStatus('Unavailable');
                return;
            }
            total.textContent = 'Time on duty this server session: ' + fmtDur(r.data.totalSeconds) + '  (resets when the server restarts)';
            const list = r.data.entries || [];
            ctx.setStatus(list.length + ' item(s)');
            if (list.length === 0) { holder.appendChild(el('div', 'empty', 'No duty changes recorded yet.')); return; }
            const tbl = el('table', 'tbl');
            const thead = el('thead');
            const hr = el('tr');
            ['Date / time', 'Status', 'Note'].forEach((h) => hr.appendChild(el('th', null, h)));
            thead.appendChild(hr); tbl.appendChild(thead);
            const tbd = el('tbody');
            list.forEach((e) => {
                const tr = el('tr');
                tr.appendChild(el('td', null, fmtStamp(e.t)));
                const td = el('td');
                td.appendChild(el('span', 'pill ' + (e.on ? 'on' : 'off'), e.on ? 'ON DUTY' : 'OFF DUTY'));
                tr.appendChild(td);
                tr.appendChild(el('td', null, e.note || ''));
                tr.addEventListener('click', () => {
                    Array.from(tbd.children).forEach((c) => c.classList.remove('sel'));
                    tr.classList.add('sel');
                });
                tbd.appendChild(tr);
            });
            tbl.appendChild(tbd);
            holder.appendChild(tbl);
        });
    }

    // ---------------------------------------------------------------- app: Reports
    const REPORT_TYPES = [
        ['incident', 'Incident'], ['arrest', 'Arrest'], ['traffic', 'Traffic'], ['general', 'General'],
    ];

    function renderReports(body, ctx) {
        body.classList.add('col');
        const tb = el('div', 'toolbar');
        const newBtn = el('button', 'btn', 'New');
        const saveBtn = el('button', 'btn pri', 'Save');
        const delBtn = el('button', 'btn red', 'Delete');
        const scopeBtn = el('button', 'btn', 'Showing: my reports');
        newBtn.type = saveBtn.type = delBtn.type = scopeBtn.type = 'button';
        scopeBtn.classList.add('hidden');
        tb.appendChild(newBtn); tb.appendChild(saveBtn); tb.appendChild(delBtn);
        tb.appendChild(el('div', 'grow'));
        tb.appendChild(scopeBtn);

        const root = el('div', 'rep');
        const listCol = el('div', 'rep-list');
        const formCol = el('div', 'rep-doc');
        root.appendChild(listCol); root.appendChild(formCol);
        body.appendChild(tb); body.appendChild(root);

        // list view with column headers
        const lvHead = el('div', 'lv-head');
        ['#', 'Type', 'Title', 'Filed', 'Author'].forEach((h) => lvHead.appendChild(el('div', null, h)));
        const items = el('div', 'rep-items');
        listCol.appendChild(lvHead); listCol.appendChild(items);

        let scope = 'mine';
        let selId = 0;
        let reports = [];

        function showMsg(text, good) {
            msgEl.className = good ? 'okmsg' : 'err';
            msgEl.textContent = text || '';
        }

        // ---- document form
        const fType = el('select');
        REPORT_TYPES.forEach((t) => {
            const o = el('option', null, t[1]);
            o.value = t[0];
            fType.appendChild(o);
        });
        const fTitle = el('input'); fTitle.maxLength = 100; fTitle.placeholder = 'Report title';
        const fLoc = el('input'); fLoc.maxLength = 150; fLoc.placeholder = 'Street / area';
        const fInv = el('textarea'); fInv.maxLength = 500; fInv.rows = 1; fInv.placeholder = 'Names of citizens involved (free text)';
        const fPlates = el('input'); fPlates.maxLength = 255; fPlates.placeholder = 'Plates involved, e.g. ABC123, XYZ789';
        const fNarr = el('textarea'); fNarr.maxLength = 4000; fNarr.rows = 6; fNarr.placeholder = 'Narrative: what happened, in order.';
        fNarr.className = 'narr';
        const cnt = el('div', 'cnt', '0 / 4000');
        const metaEl = el('div', 'doc-meta', '');
        const msgEl = el('div', 'err', '');
        const sheet = el('div', 'sheet');
        const page = el('div', 'page');
        page.appendChild(sheet);
        formCol.appendChild(page);

        function field(label, node) {
            const d = el('div', 'fld');
            d.appendChild(el('label', null, label));
            d.appendChild(node);
            return d;
        }
        const head = el('div', 'doc-head');
        head.appendChild(el('div', 'doc-org', 'VBRP POLICE DEPARTMENT'));
        head.appendChild(el('div', 'doc-kind', 'Police Report'));
        sheet.appendChild(head);
        sheet.appendChild(metaEl);
        const g1 = el('div', 'rep-grid');
        g1.appendChild(field('Type', fType));
        g1.appendChild(field('Location', fLoc));
        sheet.appendChild(g1);
        sheet.appendChild(field('Title', fTitle));
        sheet.appendChild(field('Involved citizens', fInv));
        sheet.appendChild(field('Involved plates', fPlates));
        sheet.appendChild(field('Narrative', fNarr));
        sheet.appendChild(cnt);
        sheet.appendChild(msgEl);

        fNarr.addEventListener('input', () => { cnt.textContent = fNarr.value.length + ' / 4000'; });

        function setReadOnly(ro) {
            [fType, fTitle, fLoc, fInv, fPlates, fNarr].forEach((n) => { n.disabled = ro; });
            saveBtn.classList.toggle('hidden', ro);
            delBtn.classList.toggle('hidden', ro || !selId);
        }

        function blankForm() {
            selId = 0;
            fType.value = 'incident'; fTitle.value = ''; fLoc.value = ''; fInv.value = ''; fPlates.value = ''; fNarr.value = '';
            cnt.textContent = '0 / 4000';
            metaEl.textContent = 'New report - author: ' + officer.name + ' (' + officer.callsign + ')';
            setReadOnly(false);
            showMsg('');
            markSel();
        }

        function markSel() {
            Array.from(items.children).forEach((c) => {
                c.classList.toggle('sel', Number(c.dataset.id) === selId);
            });
        }

        async function openReport(id) {
            showMsg('');
            const r = await api('reportGet', id);
            if (!r.ok || !r.data) { showMsg('Could not load that report.'); return; }
            const d = r.data;
            selId = d.id;
            fType.value = d.type; fTitle.value = d.title; fLoc.value = d.location;
            fInv.value = d.involved; fPlates.value = d.plates; fNarr.value = d.narrative;
            cnt.textContent = d.narrative.length + ' / 4000';
            metaEl.textContent = 'Report #' + d.id + ' by ' + d.author + ' (' + d.callsign + ') | filed ' + fmtStamp(d.created) +
                (d.updated && d.updated !== d.created ? ' | edited ' + fmtStamp(d.updated) : '') +
                (d.own ? '' : ' | READ ONLY');
            setReadOnly(!d.own);
            markSel();
        }

        function paintList() {
            items.textContent = '';
            listCol.classList.toggle('all', scope === 'all');
            ctx.setStatus(reports.length + ' report(s)');
            if (reports.length === 0) {
                items.appendChild(el('div', 'empty', scope === 'all' ? 'No reports filed.' : 'You have not filed any reports yet.'));
                return;
            }
            reports.forEach((rp) => {
                const b = el('div', 'rep-item');
                b.dataset.id = rp.id;
                b.appendChild(el('div', null, '#' + rp.id));
                const ty = el('div');
                ty.appendChild(el('span', 'tag', rp.type));
                b.appendChild(ty);
                b.appendChild(el('div', 'ttl', rp.title));
                b.appendChild(el('div', null, fmtStamp(rp.created)));
                b.appendChild(el('div', 'au', rp.author || ''));
                b.addEventListener('click', () => openReport(rp.id));
                items.appendChild(b);
            });
            markSel();
        }

        async function loadList() {
            const r = await api('reportList', scope);
            if (!r.ok || !r.data) {
                items.textContent = '';
                items.appendChild(el('div', 'empty', 'Reports unavailable.'));
                return;
            }
            reports = r.data.reports || [];
            scopeBtn.classList.toggle('hidden', !r.data.canViewAll);
            scopeBtn.textContent = scope === 'all' ? 'Showing: all officers (view only)' : 'Showing: my reports';
            paintList();
        }

        newBtn.addEventListener('click', blankForm);
        scopeBtn.addEventListener('click', () => {
            scope = scope === 'all' ? 'mine' : 'all';
            blankForm();
            loadList();
        });
        ctx.menus.file.push(['New report', blankForm]);
        ctx.menus.view.push(['Refresh list', loadList]);

        saveBtn.addEventListener('click', async () => {
            showMsg('');
            if (!fTitle.value.trim()) { showMsg('A title is required.'); return; }
            if (!fNarr.value.trim()) { showMsg('The narrative cannot be empty.'); return; }
            saveBtn.disabled = true;
            const r = await api('reportSave', {
                id: selId || null, type: fType.value, title: fTitle.value, location: fLoc.value,
                involved: fInv.value, plates: fPlates.value, narrative: fNarr.value,
            });
            saveBtn.disabled = false;
            if (r.ok && r.data && r.data.ok) {
                selId = r.data.id;
                showMsg('Report saved.', true);
                await loadList();
                markSel();
                delBtn.classList.remove('hidden');
            } else {
                showMsg((r.data && r.data.error) || 'Could not save the report.');
            }
        });

        let delArmed = false;
        delBtn.addEventListener('click', async () => {
            if (!selId) return;
            if (!delArmed) {
                delArmed = true;
                delBtn.textContent = 'Click again to confirm';
                setTimeout(() => { delArmed = false; delBtn.textContent = 'Delete'; }, 3000);
                return;
            }
            delArmed = false; delBtn.textContent = 'Delete';
            const r = await api('reportDelete', selId);
            if (r.ok && r.data && r.data.ok) {
                blankForm();
                showMsg('Report deleted.', true);
                loadList();
            } else {
                showMsg((r.data && r.data.error) || 'Could not delete the report.');
            }
        });

        blankForm();
        loadList();
    }

    // ---------------------------------------------------------------- app: About
    function renderAbout(body, ctx) {
        const wrap = el('div', 'about');
        const img = document.createElement('img');
        img.src = 'badge.png';
        img.alt = '';
        wrap.appendChild(img);
        wrap.appendChild(el('div', 'h2', 'VBRP Police Workstation'));
        wrap.appendChild(el('div', 'sub', 'VBRP - Police Network'));
        const list = el('div', 'kv-list');
        [
            ['Terminal ID', officer.terminalId],
            ['Station', officer.station],
            ['Version', officer.version],
            ['Signed in as', officer.name + ' (' + officer.callsign + ')'],
            ['Network', 'VBRP Police Network'],
        ].forEach((kv) => {
            const row = el('div', 'kv');
            row.appendChild(el('span', null, kv[0]));
            row.appendChild(el('span', null, kv[1]));
            list.appendChild(row);
        });
        wrap.appendChild(list);
        body.appendChild(wrap);
        ctx.setStatus('System information');
    }

    const APPS = [
        { id: 'duty', title: 'Duty', icon: 'duty', w: 62, h: 60, render: renderDuty },
        { id: 'mdt', title: 'MDT', icon: 'mdt', w: 56, h: 40, render: renderMDT },
        { id: 'roster', title: 'Units on Duty', icon: 'roster', w: 76, h: 44, render: renderRoster },
        { id: 'bulletin', title: 'Bulletin', icon: 'bulletin', w: 70, h: 46, render: renderBulletin },
        { id: 'reports', title: 'Reports', icon: 'reports', w: 104, h: 56, render: renderReports },
        { id: 'shift', title: 'Shift Log', icon: 'shift', w: 70, h: 46, render: renderShift },
        { id: 'about', title: 'About', icon: 'about', w: 52, h: 46, render: renderAbout },
    ];

    // ---------------------------------------------------------------- desktop + start menu + taskbar
    function selectIcon(btn) {
        Array.from($('desktopIcons').children).forEach((c) => c.classList.remove('sel'));
        if (btn) { btn.classList.add('sel'); btn.focus(); }
    }

    function buildDesktop() {
        const icons = $('desktopIcons');
        const sm = $('smApps');
        icons.textContent = '';
        sm.textContent = '';
        taskApps.textContent = '';
        Object.keys(tbtns).forEach((k) => { delete tbtns[k]; });
        APPS.forEach((a) => {
            const b = el('button', 'd-icon');
            b.type = 'button';
            const g = el('div', 'd-glyph');
            g.appendChild(tile(a.icon));
            b.appendChild(g);
            b.appendChild(el('div', 'd-label', a.title));
            b.addEventListener('click', (e) => { e.stopPropagation(); startMenu.classList.add('hidden'); closeMenus(); selectIcon(b); });
            b.addEventListener('dblclick', () => openApp(a.id));
            b.addEventListener('keydown', (e) => { if (e.key === 'Enter') openApp(a.id); });
            icons.appendChild(b);

            const s = el('button', 'sm-app');
            s.type = 'button';
            s.appendChild(tile(a.icon));
            s.appendChild(el('span', null, a.title));
            s.addEventListener('click', () => openApp(a.id));
            sm.appendChild(s);

            const t = el('button', 'task-btn');
            t.type = 'button';
            t.title = a.title;
            t.appendChild(tile(a.icon));
            t.addEventListener('click', () => {
                startMenu.classList.add('hidden');
                const w = wins[a.id];
                if (!w) openApp(a.id);
                else if (w.el.classList.contains('hidden') || focusedId !== a.id) restoreWin(a.id);
                else minimizeWin(a.id);
            });
            taskApps.appendChild(t);
            tbtns[a.id] = t;
        });
        paintTaskbar();
    }

    $('startBtn').addEventListener('click', (e) => {
        e.stopPropagation();
        closeMenus();
        startMenu.classList.toggle('hidden');
        $('startBtn').classList.toggle('open', !startMenu.classList.contains('hidden'));
    });
    startMenu.addEventListener('click', (e) => e.stopPropagation());
    desktopScreen.addEventListener('click', () => {
        startMenu.classList.add('hidden');
        $('startBtn').classList.remove('open');
        closeMenus();
        selectIcon(null);
    });
    document.addEventListener('mousedown', (e) => {
        if (!e.target.closest('.menubar')) closeMenus();
        if (!e.target.closest('.start-menu') && !e.target.closest('.start-btn')) {
            startMenu.classList.add('hidden');
            $('startBtn').classList.remove('open');
        }
    });
    $('smExit').addEventListener('click', closeTerminal);

    // ---------------------------------------------------------------- session
    function closeTerminal() {
        post('closeTerminal', {});
        hideTerminal();
    }

    function hideTerminal() {
        closeAllWins();
        startMenu.classList.add('hidden');
        $('startBtn').classList.remove('open');
        app.classList.add('hidden');
    }

    $('loginBtn').addEventListener('click', () => {
        loginScreen.classList.add('hidden');
        desktopScreen.classList.remove('hidden');
        buildDesktop();
        renderTray();
        openApp('duty');
    });

    window.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && !app.classList.contains('hidden')) {
            e.preventDefault();
            closeTerminal();
        }
    });

    window.addEventListener('message', (event) => {
        const d = event.data;
        if (!d) return;
        if (d.action === 'close') { hideTerminal(); return; }
        if (d.action !== 'open') return;

        officer.onDuty = !!d.onDuty;
        officer.name = d.officerName || 'Officer';
        officer.rank = d.officerRank || '-';
        officer.callsign = d.callsign || '---';
        officer.dept = d.dept || 'Police';
        officer.terminalId = d.terminalId || '-';
        officer.version = d.version || '-';
        officer.station = d.station || '-';

        closeAllWins();
        $('loginName').textContent = officer.name;
        $('loginSub').textContent = officer.callsign + ' | ' + officer.rank + ' | ' + officer.dept;
        desktopScreen.classList.add('hidden');
        loginScreen.classList.remove('hidden');
        app.classList.remove('hidden');
    });
})();

// VBRP police garage UI: department fleet with a 3D showroom, and the vehicle workshop.
//
// Messages from the game:
//   { action: 'open', mode: 'fleet', fleet, showroom }   fleet = { categories, vehicles, stored, active, rankName, playerGrade }
//   { action: 'open', mode: 'workshop', workshop }       workshop = { label, plate, liveries, livery, liveryNames, extras, condition }
//   { action: 'close' }
// NUI callbacks (client/main.lua, client/workshop.lua):
//   close, refresh, takeVehicle {model}, takeStored {plate}, recall
//   previewShow {model, plate} -> { ok, stats: { topMph, speed, accel, brake, grip, seats } }
//   previewClear, previewRotate {delta}, previewZoom {delta}, previewView {name}, previewToggle {name, on}
//   workshopRepair, workshopLivery {index}, workshopExtra {index, enabled}
// Server text always goes in through textContent; innerHTML is only used for the fixed SVG icons below.
(function () {
    'use strict';

    const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'qb-policegarage';
    const $ = (id) => document.getElementById(id);

    const VIEWS = ['front', 'quarter', 'side', 'rear'];
    const ZOOM_STEP = 0.08;       // per wheel notch / zoom button press (> 0 = zoom in)
    const KEY_DEG = 12;           // arrow keys
    const BUTTON_DEG = 15;        // rotate buttons, one click
    const HOLD_DEG = 3;           // rotate buttons, held down (every 45ms)
    const DRAG_DEG_PER_REM = 5.5; // drag sensitivity, scales with the screen
    const BROWSE_DELAY = 150;     // keyboard browsing: only preview the unit the officer stops on
    const PREVIEW_GUARD = 9000;   // give up on a preview that never answers

    const svg = (inner) => '<svg viewBox="0 0 24 24" aria-hidden="true">' + inner + '</svg>';
    const CAR = '<path d="M5 11l1.6-4.3A2 2 0 0 1 8.5 5.4h7a2 2 0 0 1 1.9 1.3L19 11"/><rect x="3" y="11" width="18" height="6" rx="2"/><path d="M6 17v2M18 17v2M6.5 14h1M16.5 14h1"/>';
    const ICONS = {
        patrol: svg(CAR + '<path d="M9.5 2.6h5"/>'),
        slicktop: svg(CAR),
        supervisor: svg('<path d="M12 2.8l7.5 3v5.6c0 4.6-3.1 8.4-7.5 10-4.4-1.6-7.5-5.4-7.5-10V5.8z"/><path d="M12 7.6l1.3 2.7 3 .4-2.2 2.1.5 2.9-2.6-1.4-2.6 1.4.5-2.9-2.2-2.1 3-.4z"/>'),
        unmarked: svg('<path d="M3 10.5h18M6 10.5L7.6 5h8.8l1.6 5.5"/><circle cx="7" cy="16" r="3"/><circle cx="17" cy="16" r="3"/><path d="M10 16h4"/>'),
        motorcycle: svg('<circle cx="5.5" cy="16.5" r="3"/><circle cx="18.5" cy="16.5" r="3"/><path d="M5.5 16.5L9 10h5l4.5 6.5M14 10l-1.5-3H10M9 10l3 6.5h2"/>'),
        specialized: svg('<path d="M2 16V8a2 2 0 0 1 2-2h11l4 4.5 3 1V16z"/><path d="M15 6v4.5h4M6 10h5"/><circle cx="6.5" cy="17" r="2"/><circle cx="17.5" cy="17" r="2"/>'),
        all: svg('<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>'),
        car: svg(CAR),
        lock: svg('<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>'),
        ok: svg('<path d="M5 12.5l4.5 4.5L19 7.5"/>'),
        bad: svg('<path d="M12 7v6M12 16.5v.1"/>'),
        info: svg('<path d="M12 11v5.5M12 7.5v.1"/>'),
    };
    const iconFor = (category) => ICONS[category] || ICONS.car;

    const state = {
        open: false,
        mode: 'fleet',
        showroom: false,
        categories: [],
        vehicles: [],
        stored: [],
        active: null,
        rankName: '',
        playerGrade: 0,
        tab: 'fleet',
        category: 'all',
        search: '',
        selected: null, // { kind: 'fleet' | 'stored', key: model or plate }
        order: [],      // keys of the rows in the order they are shown, for arrow-key browsing
        busy: false,
        loading: false,
        error: '',
        toggles: { spin: true, lights: false, beacons: false, doors: false },
        view: null,
        workshop: null,
    };
    const preview = { token: 0, key: null, loading: false, stats: null, failed: false };
    const timers = { preview: 0, guard: 0, holdDelay: 0, holdRepeat: 0, enter: 0 };
    const drag = { on: false, x: 0 };
    const queued = { rotate: 0, zoom: 0, raf: 0, timer: 0 };
    let captionKey = null;
    let remPx = 16;

    function post(name, body) {
        return fetch(`https://${resource}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {}),
        }).then((r) => r.json()).catch(() => null);
    }

    function el(tag, className, text) {
        const node = document.createElement(tag);
        if (className) node.className = className;
        if (text !== undefined && text !== null) node.textContent = text;
        return node;
    }

    function icon(markup, className) {
        const node = el('span', className || '');
        node.innerHTML = markup; // fixed markup from ICONS only
        return node;
    }

    const num = (v, d) => (Number.isFinite(Number(v)) ? Number(v) : (d || 0));
    const clampPct = (v) => Math.max(0, Math.min(100, Math.round(num(v))));
    const plural = (n, word) => n + ' ' + word + (n === 1 ? '' : 's');
    const levelColor = (p) => (p >= 60 ? 'var(--good)' : (p >= 30 ? 'var(--warn)' : 'var(--bad)'));

    function setBar(fillId, textId, percent) {
        const p = clampPct(percent);
        const fill = $(fillId);
        fill.style.width = p + '%';
        fill.style.setProperty('--c', levelColor(p));
        if (textId) $(textId).textContent = p + '%';
    }

    /* ---------- toasts ---------- */

    function toast(message, kind) {
        if (!message) return;
        const box = $('toasts');
        const t = el('div', 'toast ' + (kind || ''));
        t.appendChild(icon(kind === 'ok' ? ICONS.ok : (kind === 'bad' ? ICONS.bad : ICONS.info), 'ti'));
        t.appendChild(el('span', '', message));
        box.appendChild(t);
        while (box.children.length > 3) box.removeChild(box.firstChild);
        setTimeout(() => t.classList.add('gone'), 4200);
        setTimeout(() => { if (t.parentNode) t.parentNode.removeChild(t); }, 4600);
    }

    /* ---------- fleet data ---------- */

    function categoryLabel(key) {
        const c = state.categories.find((x) => x.key === key);
        return c ? c.label : (key ? String(key) : 'Other');
    }

    function fleetEntry(model) {
        const m = String(model || '').toLowerCase();
        return state.vehicles.find((v) => String(v.model).toLowerCase() === m) || null;
    }

    function applyFleet(fleet) {
        fleet = fleet && typeof fleet === 'object' ? fleet : {};
        state.categories = Array.isArray(fleet.categories) ? fleet.categories : [];
        state.vehicles = Array.isArray(fleet.vehicles) ? fleet.vehicles : [];
        state.stored = Array.isArray(fleet.stored) ? fleet.stored : [];
        state.active = fleet.active && fleet.active.plate ? fleet.active : null;
        state.rankName = fleet.rankName || '';
        state.playerGrade = num(fleet.playerGrade);
        state.error = '';
        renderDuty();
    }

    function renderDuty() {
        $('rankName').textContent = state.rankName || 'Officer';
        $('gradePill').textContent = 'Grade ' + state.playerGrade;
        const box = $('activeUnit');
        if (state.active) {
            $('auName').textContent = state.active.label || state.active.model || 'Unit';
            $('auPlate').textContent = state.active.plate;
            box.classList.remove('hidden');
        } else {
            box.classList.add('hidden');
        }
        $('tabFleetN').textContent = String(state.vehicles.length);
        $('tabStoredN').textContent = String(state.stored.length);
    }

    function setLoading(on) {
        state.loading = on;
        $('listLoading').classList.toggle('hidden', !on);
        $('refreshBtn').disabled = on;
    }

    let refreshing = null;
    function refresh() {
        if (refreshing) return refreshing;
        refreshing = (async () => {
            setLoading(true);
            let res = await post('refresh');
            if (!(res && res.ok && res.fleet) && state.open) {
                // the server rate-limits fleet requests, so one quick retry covers a refresh right after an action
                await new Promise((resolve) => setTimeout(resolve, 700));
                res = await post('refresh');
            }
            setLoading(false);
            refreshing = null;
            if (!state.open || state.mode !== 'fleet') return false;
            if (res && res.ok && res.fleet) {
                applyFleet(res.fleet);
                renderAll(false);
                return true;
            }
            const message = (res && res.message) || 'The fleet could not be refreshed.';
            if (state.vehicles.length === 0 && state.stored.length === 0) {
                state.error = message;
                renderList();
            }
            toast(message, 'bad');
            return false;
        })();
        return refreshing;
    }

    /* ---------- list ---------- */

    function tabItems() {
        return state.tab === 'fleet' ? state.vehicles : state.stored;
    }

    function itemKey(item) {
        return state.tab === 'fleet' ? item.model : item.plate;
    }

    function matchesSearch(item) {
        const q = state.search.trim().toLowerCase();
        if (!q) return true;
        const text = [item.label, item.model, item.plate, categoryLabel(item.category), item.rankLabel].join(' ').toLowerCase();
        return text.includes(q);
    }

    function visibleItems() {
        return tabItems().filter((it) => (state.category === 'all' || it.category === state.category) && matchesSearch(it));
    }

    function renderChips() {
        const box = $('chips');
        box.replaceChildren();
        const items = tabItems();
        const make = (key, label, count, title) => {
            const b = el('button', 'chip' + (state.category === key ? ' active' : '') + (count === 0 && key !== 'all' ? ' empty' : ''));
            b.type = 'button';
            if (title) b.title = title;
            b.appendChild(el('span', '', label));
            b.appendChild(el('i', '', String(count)));
            b.addEventListener('click', () => {
                state.category = key;
                renderChips();
                renderList();
            });
            box.appendChild(b);
        };
        make('all', 'All', items.length);
        state.categories.forEach((c) => make(c.key, c.label, items.filter((it) => it.category === c.key).length, c.description));
    }

    function fleetRow(v) {
        const row = el('div', 'row' + (v.allowed ? '' : ' locked'));
        row.appendChild(icon(iconFor(v.category), 'emb'));

        const main = el('div', 'rmain');
        main.appendChild(el('div', 'rname', v.label));
        const meta = el('div', 'rmeta');
        meta.appendChild(el('span', 'rk', v.rankLabel || ''));
        meta.appendChild(el('i', 'dot'));
        meta.appendChild(el('span', '', plural(num(v.seats, 4), 'seat')));
        main.appendChild(meta);
        row.appendChild(main);

        const side = el('div', 'rside');
        if (!v.allowed) {
            const b = el('span', 'lockb');
            b.title = v.reason || '';
            b.appendChild(icon(ICONS.lock));
            b.appendChild(el('span', '', v.rankLabel || 'Locked'));
            side.appendChild(b);
        } else if (!v.available) {
            const b = el('span', 'lockb warn');
            b.appendChild(el('span', '', 'None free'));
            side.appendChild(b);
        } else {
            const max = Math.max(0, num(v.maxService));
            const out = Math.max(0, num(v.inService));
            const stored = Math.max(0, num(v.stored));
            const a = el('div', 'avail', out + '/' + max + ' ');
            a.appendChild(el('small', '', 'out'));
            side.appendChild(a);
            const pips = el('div', 'pips');
            for (let i = 0; i < Math.min(max, 8); i++) pips.appendChild(el('i', i < out ? 'out' : (i < out + stored ? 'stored' : '')));
            side.appendChild(pips);
        }
        row.appendChild(side);
        return row;
    }

    function storedRow(s) {
        const row = el('div', 'row');
        row.appendChild(icon(iconFor(s.category), 'emb'));

        const main = el('div', 'rmain');
        main.appendChild(el('div', 'rname', s.label || s.model));
        const meta = el('div', 'rmeta');
        meta.appendChild(el('span', 'plate sm', s.plate));
        meta.appendChild(el('span', '', 'Fuel ' + clampPct(s.fuel) + '%'));
        main.appendChild(meta);
        row.appendChild(main);

        const side = el('div', 'rside');
        const cond = clampPct(s.condition);
        const meter = el('div', 'meter');
        [clampPct(s.fuel), cond].forEach((p) => {
            const bar = el('i');
            bar.style.setProperty('--v', p + '%');
            bar.style.setProperty('--c', levelColor(p));
            meter.appendChild(bar);
        });
        side.appendChild(meter);
        side.appendChild(el('span', 'mlab', cond + '% cond.'));
        row.appendChild(side);
        return row;
    }

    function nothing(title, text, button, className) {
        const box = el('div', 'nothing' + (className ? ' ' + className : ''));
        const img = el('img');
        img.src = 'badge.png';
        img.alt = '';
        img.draggable = false;
        box.appendChild(img);
        box.appendChild(el('b', '', title));
        box.appendChild(el('span', '', text));
        if (button) {
            const b = el('button', 'ghost', button.label);
            b.type = 'button';
            b.addEventListener('click', button.onClick);
            box.appendChild(b);
        }
        return box;
    }

    function renderList() {
        const list = $('list');
        list.replaceChildren();
        state.order = [];
        const items = visibleItems();
        $('listTitle').textContent = state.tab === 'fleet' ? 'Units' : 'Stored units';
        $('listCount').textContent = String(items.length);

        if (state.error) {
            list.appendChild(nothing('Fleet unavailable', state.error, { label: 'Try again', onClick: () => refresh() }, 'err'));
            return;
        }
        if (items.length === 0) {
            const filtered = state.search.trim() !== '' || state.category !== 'all';
            if (filtered) {
                list.appendChild(nothing('No units match', 'Nothing in this view matches your search or category.', { label: 'Clear filters', onClick: clearFilters }));
            } else if (state.tab === 'stored') {
                list.appendChild(nothing('Garage is empty', 'No units your rank may take are stored here. Units you park at the garage show up in this list.'));
            } else {
                list.appendChild(nothing('No units issued', 'There are no vehicles in this department fleet.'));
            }
            return;
        }

        // grouped by category, in the configured order, when every category is shown
        const groups = [];
        if (state.category === 'all') {
            const known = new Set(state.categories.map((c) => c.key));
            state.categories.forEach((c) => {
                const g = items.filter((it) => it.category === c.key);
                if (g.length) groups.push({ label: c.label, items: g });
            });
            const rest = items.filter((it) => !known.has(it.category));
            if (rest.length) groups.push({ label: 'Other', items: rest });
        } else {
            groups.push({ label: null, items });
        }

        groups.forEach((g) => {
            if (g.label && groups.length > 1) list.appendChild(el('div', 'group', g.label));
            g.items.forEach((it) => {
                const key = itemKey(it);
                const row = state.tab === 'fleet' ? fleetRow(it) : storedRow(it);
                row.tabIndex = -1;
                row.setAttribute('role', 'option');
                row.dataset.key = key;
                if (isSelected(key)) row.classList.add('sel');
                row.addEventListener('click', () => select(key));
                row.addEventListener('dblclick', () => { select(key); takeOut(); });
                list.appendChild(row);
                state.order.push(key);
            });
        });
    }

    function isSelected(key) {
        return !!state.selected && state.selected.kind === state.tab && state.selected.key === key;
    }

    function markSelectedRow(scroll) {
        const rows = $('list').querySelectorAll('.row');
        rows.forEach((r) => {
            const on = isSelected(r.dataset.key);
            r.classList.toggle('sel', on);
            if (on && scroll) r.scrollIntoView({ block: 'nearest' });
        });
    }

    function clearFilters() {
        state.search = '';
        state.category = 'all';
        $('search').value = '';
        $('searchClear').classList.add('hidden');
        renderChips();
        renderList();
    }

    /* ---------- detail ---------- */

    function currentItem() {
        if (!state.selected) return null;
        if (state.selected.kind === 'fleet') return state.vehicles.find((v) => v.model === state.selected.key) || null;
        return state.stored.find((s) => s.plate === state.selected.key) || null;
    }

    function takeDisabledReason(kind, item) {
        if (kind === 'fleet') {
            if (!item.allowed) return item.reason || 'Your rank cannot take this unit.';
            if (!item.available) return item.reason || 'No units of this vehicle are available right now.';
        }
        if (state.active) return 'You already have a unit in service. Recall it first.';
        return '';
    }

    function renderFleetSection(entry) {
        const sec = $('secFleet');
        if (!entry) { sec.classList.add('hidden'); return; }
        sec.classList.remove('hidden');
        const max = Math.max(0, num(entry.maxService));
        const out = Math.max(0, num(entry.inService));
        const stored = Math.max(0, num(entry.stored));
        $('fOut').textContent = String(out);
        $('fStored').textContent = String(stored);
        $('fTotal').textContent = String(max);
        const free = Math.max(0, max - out - stored);
        const aside = $('fleetAside');
        if (entry.available) {
            aside.textContent = (stored + free) + ' can be issued';
            aside.className = 'aside' + (entry.allowed === false ? '' : ' good');
        } else {
            aside.textContent = 'None available';
            aside.className = 'aside bad';
        }
        const bar = $('fBar');
        bar.replaceChildren();
        const slots = Math.max(max, out + stored, 1);
        for (let i = 0; i < Math.min(slots, 12); i++) bar.appendChild(el('i', i < out ? 'out' : (i < out + stored ? 'stored' : '')));
    }

    function renderPerf() {
        const sec = $('secPerf');
        const item = currentItem();
        const s = preview.stats;
        const show = state.showroom && !!item && (preview.loading || !!s);
        sec.classList.toggle('hidden', !show);
        if (!show) return;
        sec.classList.toggle('loading', preview.loading);
        $('perfState').classList.toggle('hidden', !preview.loading);
        if (preview.loading || !s) return;
        $('pTop').textContent = String(Math.max(0, Math.round(num(s.topMph))));
        $('pSpeed').style.width = clampPct(s.speed) + '%';
        [['pAccel', 'vAccel', s.accel], ['pBrake', 'vBrake', s.brake], ['pGrip', 'vGrip', s.grip]].forEach(([bar, text, v]) => {
            $(bar).style.width = clampPct(v) + '%';
            $(text).textContent = String(clampPct(v));
        });
    }

    function renderDetail() {
        const item = currentItem();
        $('dEmpty').classList.toggle('hidden', !!item);
        $('detail').classList.toggle('hidden', !item);
        if (!item) { renderStage(); return; }

        const kind = state.selected.kind;
        const entry = kind === 'fleet' ? item : fleetEntry(item.model);
        const locked = kind === 'fleet' && !item.allowed;

        const dIcon = $('dIcon');
        dIcon.innerHTML = iconFor(item.category);
        dIcon.classList.toggle('locked', locked);

        const dept = String((entry && entry.department) || 'lspd').toUpperCase();
        $('dEyebrow').textContent = categoryLabel(item.category) + ' · ' + (kind === 'fleet' ? dept : 'Stored unit');
        const name = $('dName');
        name.textContent = item.label || item.model;
        name.classList.toggle('long', String(name.textContent).length > 30);

        const rank = $('dRank');
        rank.textContent = locked ? 'Requires ' + (item.rankLabel || 'a higher rank') : (item.rankLabel || 'All ranks');
        rank.className = 'pill rank ' + (locked ? 'locked' : 'ok');
        rank.classList.toggle('hidden', !item.rankLabel && kind !== 'fleet');

        const seats = num(entry && entry.seats, 0) || num(preview.stats && preview.stats.seats, 0);
        $('dSeats').classList.toggle('hidden', !seats);
        $('dSeatsN').textContent = plural(seats, 'seat');

        const plate = $('dPlate');
        plate.textContent = kind === 'stored' ? item.plate : '';
        plate.classList.toggle('hidden', kind !== 'stored');

        // lock / availability note
        const lock = $('dLock');
        let note = '';
        let warn = false;
        if (locked) {
            note = (item.reason || 'Your rank cannot take this unit.') + (state.rankName ? '. You are ' + state.rankName + '.' : '');
            note = note.replace('..', '.');
        } else if (kind === 'fleet' && !item.available) {
            note = item.reason || 'Every unit of this vehicle is in service right now.';
            warn = true;
        }
        $('dLockText').textContent = note;
        lock.className = 'note lock' + (warn ? ' warn' : '') + (note ? '' : ' hidden');

        renderFleetSection(entry);

        const cond = $('secCond');
        cond.classList.toggle('hidden', kind !== 'stored');
        if (kind === 'stored') {
            setBar('bFuel', 'vFuel', item.fuel);
            setBar('bEngine', 'vEngine', num(item.engine) / 10);
            setBar('bBody', 'vBody', num(item.body) / 10);
            $('condAside').textContent = 'Overall ' + clampPct(item.condition) + '%';
        }

        renderPerf();

        let desc = (entry && entry.description) || '';
        if (kind === 'stored') desc = (desc ? desc + ' ' : '') + 'Comes out with the fuel, condition, livery and extras it was stored with.';
        $('dDesc').textContent = desc;
        $('dDesc').classList.toggle('hidden', !desc);

        renderTakeButton();
        renderStage();
    }

    function renderTakeButton() {
        const item = currentItem();
        if (!item) return;
        const kind = state.selected.kind;
        const reason = takeDisabledReason(kind, item);
        const btn = $('takeBtn');
        btn.disabled = state.busy || reason !== '';
        btn.classList.toggle('busy', state.busy);
        btn.title = reason;
        let text = 'Take out';
        if (state.busy) text = 'Requesting unit…';
        else if (kind === 'fleet' && !item.allowed) text = 'Locked for your rank';
        else if (kind === 'fleet' && !item.available) text = 'No units available';
        else if (kind === 'stored') text = 'Take out ' + item.plate;
        else if (num(item.stored) > 0) text = 'Take out stored unit';
        else text = 'Issue new unit';
        $('takeText').textContent = text;
        const why = $('takeWhy');
        // the lock note above already explains rank and availability; here only what the note does not cover
        const extra = reason && !(kind === 'fleet' && (!item.allowed || !item.available)) ? reason : '';
        why.textContent = extra;
        why.classList.toggle('hidden', !extra);
    }

    function renderAll(scroll) {
        const dropped = !!state.selected && !currentItem();
        if (dropped) state.selected = null;
        renderDuty();
        renderChips();
        renderList();
        renderDetail();
        if (scroll) markSelectedRow(true);
        if (dropped) startPreview(0); // the unit left the list (taken by someone else): clear the bay
    }

    function select(key, opts) {
        opts = opts || {};
        state.selected = key ? { kind: state.tab, key } : null;
        markSelectedRow(!!opts.scroll);
        renderDetail();
        startPreview(opts.delay || 0);
    }

    function setTab(tab) {
        if (state.tab === tab) return;
        state.tab = tab;
        state.category = 'all';
        $('tabFleet').classList.toggle('active', tab === 'fleet');
        $('tabStored').classList.toggle('active', tab === 'stored');
        $('tabFleet').setAttribute('aria-selected', String(tab === 'fleet'));
        $('tabStored').setAttribute('aria-selected', String(tab === 'stored'));
        $('search').placeholder = tab === 'fleet' ? 'Search units' : 'Search by model or plate';
        renderChips();
        renderList();
        // keep the stage busy: select the first unit of the new tab
        select(state.order[0] || null);
    }

    function move(step) {
        if (state.order.length === 0) return;
        const at = state.selected && state.selected.kind === state.tab ? state.order.indexOf(state.selected.key) : -1;
        let next = at === -1 ? (step > 0 ? 0 : state.order.length - 1) : at + step;
        next = Math.max(0, Math.min(state.order.length - 1, next));
        if (next !== at) select(state.order[next], { scroll: true, delay: BROWSE_DELAY });
    }

    /* ---------- actions ---------- */

    async function takeOut() {
        const item = currentItem();
        if (!item || state.busy || takeDisabledReason(state.selected.kind, item) !== '') return;
        state.busy = true;
        renderTakeButton();

        const res = state.selected.kind === 'fleet'
            ? await post('takeVehicle', { model: item.model })
            : await post('takeStored', { plate: item.plate });

        state.busy = false;
        if (!state.open) return;
        if (res && res.ok) {
            toast(res.message || 'Vehicle issued.', 'ok'); // the game closes the panel right after
            renderTakeButton();
        } else {
            toast((res && res.message) || 'The vehicle could not be taken out.', 'bad');
            renderTakeButton();
            await refresh();
        }
    }

    async function recall() {
        if (state.busy) return;
        state.busy = true;
        $('recallBtn').disabled = true;
        renderTakeButton();
        const res = await post('recall');
        state.busy = false;
        $('recallBtn').disabled = false;
        if (!state.open) return;
        renderTakeButton();
        if (res && res.ok) {
            toast(res.message || 'Your unit was returned to the fleet.', 'ok');
            await refresh();
        } else {
            toast((res && res.message) || 'The unit could not be recalled.', 'bad');
        }
    }

    function close() {
        post('close');
    }

    /* ---------- stage: caption, preview state, controls ---------- */

    function renderCaption() {
        const item = state.mode === 'fleet' ? currentItem() : null;
        const box = $('caption');
        const key = item ? state.selected.kind + ':' + state.selected.key : null;
        if (key === captionKey) return;
        captionKey = key;
        Array.from(box.children).forEach((old) => {
            old.classList.remove('in');
            old.classList.add('out');
            setTimeout(() => { if (old.parentNode) old.parentNode.removeChild(old); }, 400);
        });
        if (!item) return;
        const cap = el('div', 'cap');
        const top = el('div', 'cap-top');
        top.appendChild(el('span', 'cap-brand', categoryLabel(item.category)));
        if (state.selected.kind === 'stored') top.appendChild(el('span', 'plate sm', item.plate));
        cap.appendChild(top);
        cap.appendChild(el('div', 'cap-name', item.label || item.model));
        if (String(item.label || '').length > 28) cap.classList.add('long');
        box.appendChild(cap);
        requestAnimationFrame(() => requestAnimationFrame(() => cap.classList.add('in')));
    }

    function renderStage() {
        renderCaption();
        const item = currentItem();
        const pill = $('pstate');
        if (state.showroom && item && preview.loading) {
            pill.className = 'pstate show';
            $('pstateText').textContent = 'Bringing the unit into the bay…';
        } else if (state.showroom && item && preview.failed) {
            pill.className = 'pstate show warn';
            $('pstateText').textContent = '3D preview unavailable for this model';
        } else {
            pill.className = 'pstate';
        }
        $('controls').classList.toggle('off', !state.showroom || !item || preview.failed);
        renderControls();
    }

    function renderControls() {
        document.querySelectorAll('[data-toggle]').forEach((b) => {
            const on = !!state.toggles[b.dataset.toggle];
            b.classList.toggle('on', on);
            b.setAttribute('aria-pressed', String(on));
        });
        document.querySelectorAll('[data-view]').forEach((b) => b.classList.toggle('on', b.dataset.view === state.view));
    }

    /* ---------- preview ---------- */

    function finishPreview(token, stats) {
        if (token !== preview.token) return;
        clearTimeout(timers.guard);
        preview.loading = false;
        preview.stats = stats;
        preview.failed = !stats;
        renderPerf();
        renderStage();
        // the seat count can come from the model when the fleet entry has none
        if (stats && currentItem()) {
            const seatsEl = $('dSeatsN');
            if ($('dSeats').classList.contains('hidden') && num(stats.seats) > 0) {
                seatsEl.textContent = plural(num(stats.seats), 'seat');
                $('dSeats').classList.remove('hidden');
            }
        }
    }

    function parseStats(res) {
        const s = res && res.ok && res.stats && typeof res.stats === 'object' && !Array.isArray(res.stats) ? res.stats : null;
        if (!s || !Number.isFinite(Number(s.topMph))) return null;
        return s;
    }

    function startPreview(delay, force) {
        if (!state.showroom) return;
        const item = currentItem();
        const key = item ? state.selected.kind + ':' + state.selected.key : null;
        if (key === preview.key && !force) return;
        preview.key = key;
        clearTimeout(timers.preview);
        clearTimeout(timers.guard);
        const token = ++preview.token;
        preview.stats = null;
        preview.failed = false;
        preview.loading = !!item;
        renderPerf();
        renderStage();

        if (!item) {
            post('previewClear');
            return;
        }
        const body = { model: String(item.model) };
        if (state.selected.kind === 'stored') body.plate = String(item.plate);
        const fire = () => {
            if (token !== preview.token || !state.open) return;
            post('previewShow', body).then((res) => {
                if (token !== preview.token || !state.open) return; // a newer unit took the bay
                finishPreview(token, parseStats(res));
            });
            timers.guard = setTimeout(() => finishPreview(token, null), PREVIEW_GUARD);
        };
        if (delay > 0) timers.preview = setTimeout(fire, delay); else fire();
    }

    /* ---------- camera: rotate / zoom / views / toggles ---------- */

    function flushCamera() {
        cancelAnimationFrame(queued.raf);
        clearTimeout(queued.timer);
        queued.raf = 0;
        queued.timer = 0;
        if (!state.open || !state.showroom) { queued.rotate = 0; queued.zoom = 0; return; }
        if (Math.abs(queued.rotate) >= 0.01) post('previewRotate', { delta: Math.round(queued.rotate * 100) / 100 });
        if (Math.abs(queued.zoom) >= 0.001) post('previewZoom', { delta: Math.round(queued.zoom * 1000) / 1000 });
        queued.rotate = 0;
        queued.zoom = 0;
    }

    function scheduleFlush() {
        if (queued.raf || queued.timer) return;
        queued.raf = requestAnimationFrame(flushCamera);
        queued.timer = setTimeout(flushCamera, 50);
    }

    function canDrive() {
        return state.open && state.mode === 'fleet' && state.showroom && !!currentItem() && !preview.failed;
    }

    // deg > 0 = turn as if the officer dragged to the right
    function rotateBy(deg) {
        if (!canDrive()) return;
        queued.rotate += deg;
        if (state.view) { state.view = null; renderControls(); }
        scheduleFlush();
    }

    // delta > 0 = zoom in
    function zoomBy(delta) {
        if (!canDrive()) return;
        queued.zoom += delta;
        scheduleFlush();
    }

    function setView(name) {
        if (!canDrive() || VIEWS.indexOf(name) === -1) return;
        state.view = name;
        state.toggles.spin = false; // the game stops the turntable when a view is picked
        post('previewView', { name });
        renderControls();
    }

    function cycleView() {
        setView(VIEWS[(VIEWS.indexOf(state.view) + 1) % VIEWS.length]);
    }

    function toggle(name) {
        if (!canDrive() || !(name in state.toggles)) return;
        const on = !state.toggles[name];
        state.toggles[name] = on;
        if (name === 'spin' && on) state.view = null;
        post('previewToggle', { name, on });
        renderControls();
    }

    function bindHold(button, step) {
        button.addEventListener('mousedown', (e) => {
            if (e.button !== 0) return;
            holdStop();
            step(false);
            timers.holdDelay = setTimeout(() => {
                timers.holdRepeat = setInterval(() => step(true), 45);
            }, 320);
        });
    }

    function holdStop() {
        clearTimeout(timers.holdDelay);
        clearInterval(timers.holdRepeat);
    }

    function dragStart(e) {
        if (e.button !== 0 || !canDrive()) return;
        drag.on = true;
        drag.x = e.clientX;
        document.body.classList.add('dragging');
    }

    function dragMove(e) {
        if (!drag.on) return;
        if (!(e.buttons & 1)) { dragEnd(); return; }
        const dx = e.clientX - drag.x;
        drag.x = e.clientX;
        if (dx) rotateBy((dx / remPx) * DRAG_DEG_PER_REM);
    }

    function dragEnd() {
        if (!drag.on) return;
        drag.on = false;
        document.body.classList.remove('dragging');
    }

    function onWheel(e) {
        e.preventDefault();
        const n = Math.max(-3, Math.min(3, e.deltaY / 100));
        if (n) zoomBy(-n * ZOOM_STEP);
    }

    /* ---------- workshop ---------- */

    function renderWorkshopCondition(c) {
        c = c && typeof c === 'object' ? c : {};
        setBar('wbEngine', 'wvEngine', num(c.engine, 100));
        setBar('wbBody', 'wvBody', num(c.body, 100));
        setBar('wbFuel', 'wvFuel', num(c.fuel, 100));
        const worst = Math.min(clampPct(num(c.engine, 100)), clampPct(num(c.body, 100)));
        const aside = $('wsCondAside');
        aside.textContent = worst >= 95 ? 'Road ready' : (worst >= 50 ? 'Worn' : 'Needs repair');
        aside.className = 'aside ' + (worst >= 95 ? 'good' : (worst >= 50 ? '' : 'bad'));
    }

    function renderLiveries(data) {
        const count = Math.max(0, Math.min(64, Math.floor(num(data.liveries))));
        const names = Array.isArray(data.liveryNames) ? data.liveryNames : [];
        $('wsLiveryBlock').classList.toggle('hidden', count < 2);
        const box = $('wsLiveries');
        box.replaceChildren();
        let current = Math.max(0, Math.min(count - 1, Math.floor(num(data.livery))));
        let pending = false;
        $('wsLiveryAside').textContent = plural(count, 'livery').replace('liverys', 'liveries');

        const paint = () => box.querySelectorAll('.opt').forEach((b) => b.classList.toggle('on', Number(b.dataset.index) === current));
        for (let i = 0; i < count; i++) {
            const b = el('button', 'opt');
            b.type = 'button';
            b.dataset.index = String(i);
            b.appendChild(el('i', '', String(i + 1)));
            const name = typeof names[i] === 'string' && names[i] !== '' ? names[i] : 'Livery ' + (i + 1);
            b.appendChild(el('span', '', name));
            b.title = name;
            b.addEventListener('click', async () => {
                if (pending || i === current) return;
                pending = true;
                const before = current;
                current = i; // live: the change shows on the vehicle right away
                paint();
                b.classList.add('pending');
                const res = await post('workshopLivery', { index: i });
                b.classList.remove('pending');
                pending = false;
                if (res && res.ok) {
                    toast(res.message || 'Livery updated', 'ok');
                } else {
                    current = before;
                    paint();
                    toast((res && res.message) || 'That livery could not be applied.', 'bad');
                }
            });
            box.appendChild(b);
        }
        paint();
    }

    function renderExtras(extras) {
        const box = $('wsExtras');
        box.replaceChildren();
        const list = Array.isArray(extras) ? extras : [];
        const aside = $('wsExtrasAside');
        const updateAside = () => {
            const on = box.querySelectorAll('.extra.on').length;
            aside.textContent = list.length ? on + ' of ' + list.length + ' on' : '';
        };
        if (list.length === 0) {
            box.appendChild(el('div', 'empty-sm', 'This vehicle has no extras.'));
            updateAside();
            return;
        }
        list.forEach((extra) => {
            const b = el('button', 'extra' + (extra.on ? ' on' : ''));
            b.type = 'button';
            b.appendChild(el('span', '', 'Extra ' + extra.id));
            b.appendChild(el('i', 'sw'));
            let pending = false;
            b.addEventListener('click', async () => {
                if (pending) return;
                pending = true;
                b.classList.add('pending');
                const next = !b.classList.contains('on');
                const res = await post('workshopExtra', { index: extra.id, enabled: next });
                pending = false;
                b.classList.remove('pending');
                if (res && res.ok) b.classList.toggle('on', next);
                else toast((res && res.message) || 'That extra could not be changed.', 'bad');
                updateAside();
            });
            box.appendChild(b);
        });
        updateAside();
    }

    function openWorkshop(data) {
        data = data && typeof data === 'object' ? data : {};
        state.workshop = data;
        const name = $('wsName');
        name.textContent = data.label || 'Vehicle';
        name.classList.toggle('long', String(name.textContent).length > 22);
        $('wsPlate').textContent = data.plate || '';
        $('wsPlate').classList.toggle('hidden', !data.plate);
        $('wsRepair').disabled = false;
        renderWorkshopCondition(data.condition);
        renderLiveries(data);
        renderExtras(data.extras);
        $('workshop').querySelector('.wsbody').scrollTop = 0;
    }

    /* ---------- open / close ---------- */

    function resetTransient() {
        preview.token++;
        preview.key = null;
        preview.loading = false;
        preview.stats = null;
        preview.failed = false;
        clearTimeout(timers.preview);
        clearTimeout(timers.guard);
        holdStop();
        dragEnd();
        cancelAnimationFrame(queued.raf);
        clearTimeout(queued.timer);
        queued.raf = 0;
        queued.timer = 0;
        queued.rotate = 0;
        queued.zoom = 0;
        state.busy = false;
        setLoading(false);
    }

    function openFleet(data) {
        state.showroom = data.showroom === true;
        state.tab = 'fleet';
        state.category = 'all';
        state.search = '';
        state.selected = null;
        state.view = null;
        state.toggles = { spin: true, lights: false, beacons: false, doors: false };
        captionKey = null;
        $('caption').replaceChildren();
        $('search').value = '';
        $('searchClear').classList.add('hidden');
        $('tabFleet').classList.add('active');
        $('tabStored').classList.remove('active');
        $('tabFleet').setAttribute('aria-selected', 'true');
        $('tabStored').setAttribute('aria-selected', 'false');
        $('search').placeholder = 'Search units';
        $('recallBtn').disabled = false;
        $('app').classList.toggle('no-showroom', !state.showroom);

        applyFleet(data.fleet);
        if (!data.fleet || !Array.isArray(data.fleet.vehicles)) state.error = 'The fleet could not be loaded.';
        renderAll(false);

        // bring the first unit the officer can actually take into the bay
        const first = state.vehicles.find((v) => v.allowed && v.available) || state.vehicles[0];
        if (first && state.order.indexOf(first.model) !== -1) select(first.model, { scroll: true });
    }

    window.addEventListener('message', (event) => {
        const data = event.data || {};
        if (data.action === 'open') {
            resetTransient();
            state.open = true;
            state.mode = data.mode === 'workshop' ? 'workshop' : 'fleet';
            const app = $('app');
            app.classList.toggle('workshop', state.mode === 'workshop');
            $('workshop').classList.toggle('hidden', state.mode !== 'workshop');
            $('toasts').replaceChildren();
            if (state.mode === 'workshop') openWorkshop(data.workshop);
            else openFleet(data);
            app.classList.remove('hidden');
            app.classList.remove('enter');
            void app.offsetWidth;
            app.classList.add('enter');
            clearTimeout(timers.enter);
            timers.enter = setTimeout(() => app.classList.remove('enter'), 700);
        } else if (data.action === 'close') {
            state.open = false;
            resetTransient();
            state.selected = null;
            captionKey = null;
            $('caption').replaceChildren();
            $('app').classList.add('hidden');
        }
    });

    /* ---------- wiring ---------- */

    function measureRem() {
        remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
    }
    measureRem();
    window.addEventListener('resize', measureRem);

    $('closeBtn').addEventListener('click', close);
    $('wsCloseBtn').addEventListener('click', close);
    $('takeBtn').addEventListener('click', takeOut);
    $('recallBtn').addEventListener('click', recall);
    $('refreshBtn').addEventListener('click', () => refresh());
    $('tabFleet').addEventListener('click', () => setTab('fleet'));
    $('tabStored').addEventListener('click', () => setTab('stored'));
    $('wsRepair').addEventListener('click', () => {
        $('wsRepair').disabled = true;
        post('workshopRepair').then((res) => {
            if (state.open && !(res && res.ok)) {
                $('wsRepair').disabled = false;
                toast('The vehicle could not be repaired here.', 'bad');
            }
        });
    });

    $('search').addEventListener('input', (e) => {
        state.search = e.target.value;
        $('searchClear').classList.toggle('hidden', state.search === '');
        renderList();
    });
    $('searchClear').addEventListener('click', () => {
        state.search = '';
        $('search').value = '';
        $('searchClear').classList.add('hidden');
        renderList();
        $('search').focus();
    });

    document.querySelectorAll('[data-view]').forEach((b) => b.addEventListener('click', () => setView(b.dataset.view)));
    document.querySelectorAll('[data-toggle]').forEach((b) => b.addEventListener('click', () => toggle(b.dataset.toggle)));
    bindHold($('rotL'), (repeat) => rotateBy(repeat ? -HOLD_DEG : -BUTTON_DEG));
    bindHold($('rotR'), (repeat) => rotateBy(repeat ? HOLD_DEG : BUTTON_DEG));
    bindHold($('zoomOut'), (repeat) => zoomBy(repeat ? -ZOOM_STEP / 3 : -ZOOM_STEP));
    bindHold($('zoomIn'), (repeat) => zoomBy(repeat ? ZOOM_STEP / 3 : ZOOM_STEP));

    const dragEl = $('drag');
    dragEl.addEventListener('mousedown', dragStart);
    dragEl.addEventListener('wheel', onWheel, { passive: false });
    window.addEventListener('mousemove', dragMove);
    window.addEventListener('mouseup', () => { holdStop(); dragEnd(); });
    window.addEventListener('blur', () => { holdStop(); dragEnd(); });

    document.addEventListener('keydown', (e) => {
        if (!state.open) return;
        if (e.key === 'Escape') { e.preventDefault(); close(); return; }
        if (state.mode !== 'fleet') return;

        const typing = e.target && e.target.tagName === 'INPUT';
        const onButton = e.target && e.target.tagName === 'BUTTON';
        switch (e.key) {
            case 'ArrowDown': e.preventDefault(); move(1); return;
            case 'ArrowUp': e.preventDefault(); move(-1); return;
            case 'Enter':
                if (onButton) return; // the focused button handles its own Enter
                e.preventDefault();
                if (!e.repeat) takeOut();
                return;
            default: break;
        }
        if (typing || e.ctrlKey || e.altKey || e.metaKey) return;
        switch (e.key) {
            case 'ArrowLeft': e.preventDefault(); rotateBy(-KEY_DEG); break;
            case 'ArrowRight': e.preventDefault(); rotateBy(KEY_DEG); break;
            case 'v': case 'V': if (!e.repeat) cycleView(); break;
            case ' ': case 'Spacebar': if (!onButton) { e.preventDefault(); if (!e.repeat) toggle('spin'); } break;
            case 'l': case 'L': if (!e.repeat) toggle('lights'); break;
            case 'b': case 'B': if (!e.repeat) toggle('beacons'); break;
            case 'o': case 'O': if (!e.repeat) toggle('doors'); break;
            default: break;
        }
    });
})();

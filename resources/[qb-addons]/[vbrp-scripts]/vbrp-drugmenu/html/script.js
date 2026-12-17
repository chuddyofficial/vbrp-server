'use strict';

(function () {
    const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vbrp-drugmenu';

    const SECTIONS = [
        { id: 'overview', label: 'Overview', perm: 'manage_drugs', sub: 'Operation status at a glance' },
        { id: 'inventory', label: 'Inventory', perm: 'view_inventory', sub: 'What the operation holds' },
        { id: 'production', label: 'Production', perm: 'manage_drugs', sub: 'Grow zones and labs' },
        { id: 'processing', label: 'Processing', perm: 'view_inventory', sub: 'Turn stock into sellable product' },
        { id: 'distribution', label: 'Distribution', perm: 'view_inventory', sub: 'Hand stock to members' },
        { id: 'sales', label: 'Sales', perm: 'view_sales', sub: 'Prices, limits and recent deals' },
        { id: 'supply', label: 'Supply', perm: 'view_inventory', sub: 'Inputs needed and held' },
        { id: 'members', label: 'Members', perm: 'view_members', sub: 'Who produced and sold what' },
        { id: 'locations', label: 'Locations', perm: 'manage_drugs', sub: 'Sites, turfs, pickups and buyers' },
        { id: 'history', label: 'History', perm: 'view_history', sub: 'Transaction log' },
        { id: 'permissions', label: 'Permissions', perm: 'manage_drugs', sub: 'Which rank can do what' },
    ];

    const ACTION_LABELS = {
        sell: 'Menu sale', sell_ext: 'Street sale', deposit: 'Deposit', withdraw: 'Withdraw', distribute: 'Distribute',
        process_start: 'Processing started', process_collect: 'Processing collected', supply_buy: 'Supply purchase',
        seized: 'Seized', harvest: 'Harvest', process_ext: 'Lab craft', pickup_ext: 'Pickup', perm_change: 'Permission change',
    };

    const state = { data: null, section: 'overview', imageBase: '', token: 0, busy: false, historyPage: 1, historyFilter: '', memberDays: 7 };

    const $ = (id) => document.getElementById(id);

    /* ---------- helpers ---------- */
    function h(tag, attrs, ...kids) {
        const el = document.createElement(tag);
        if (attrs) {
            for (const [k, v] of Object.entries(attrs)) {
                if (v === undefined || v === null || v === false) continue;
                if (k === 'class') el.className = v;
                else if (k === 'text') el.textContent = v;
                else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
                else if (k === 'disabled' || k === 'checked' || k === 'selected') el[k] = !!v;
                else if (k === 'value') el.value = v;
                else el.setAttribute(k, v === true ? '' : v);
            }
        }
        for (const kid of kids.flat()) {
            if (kid === null || kid === undefined || kid === false) continue;
            el.appendChild(typeof kid === 'string' || typeof kid === 'number' ? document.createTextNode(String(kid)) : kid);
        }
        return el;
    }

    const money = (n) => '$' + Math.round(Number(n) || 0).toLocaleString('en-US');
    const num = (n) => Math.round(Number(n) || 0).toLocaleString('en-US');
    const pct = (n, d = 0) => (Number(n || 0) * 100).toFixed(d) + '%';

    function dur(sec) {
        sec = Math.max(0, Math.floor(sec));
        const hh = Math.floor(sec / 3600), mm = Math.floor((sec % 3600) / 60), ss = sec % 60;
        if (hh > 0) return hh + 'h ' + String(mm).padStart(2, '0') + 'm';
        return mm + ':' + String(ss).padStart(2, '0');
    }

    function when(t) {
        if (!t) return 'never';
        const d = new Date(t * 1000);
        return d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) + ' ' + d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
    }

    async function api(action, payload) {
        try {
            const r = await fetch('https://' + RES + '/call', {
                method: 'POST', headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ action, payload: payload || {} }),
            });
            return await r.json();
        } catch (e) {
            return { ok: false, error: 'Connection error' };
        }
    }

    function toast(msg, kind) {
        const t = h('div', { class: 'toast ' + (kind || ''), role: 'status', text: msg });
        $('toasts').appendChild(t);
        setTimeout(() => t.remove(), 4500);
    }

    function confirmDialog(title, body, okLabel) {
        return new Promise((resolve) => {
            $('modalTitle').textContent = title;
            $('modalBody').textContent = body;
            $('modalOk').textContent = okLabel || 'Confirm';
            const modal = $('modal');
            modal.classList.remove('hidden');
            const prev = document.activeElement;
            const done = (v) => {
                modal.classList.add('hidden');
                $('modalOk').onclick = null; $('modalCancel').onclick = null;
                if (prev && prev.focus) prev.focus();
                resolve(v);
            };
            $('modalOk').onclick = () => done(true);
            $('modalCancel').onclick = () => done(false);
            $('modalOk').focus();
        });
    }

    const can = (perm) => !!(state.data && state.data.perms && state.data.perms[perm]);

    function itemCell(row) {
        const img = h('img', { alt: '', src: state.imageBase + (row.image || 'placeholder.png') });
        img.addEventListener('error', () => { img.style.visibility = 'hidden'; });
        return h('div', { class: 'item' }, img, h('span', { text: row.label || row.item }));
    }

    function table(headers, rows, emptyText) {
        if (!rows.length) return h('div', { class: 'table-wrap' }, h('div', { class: 'empty', text: emptyText || 'Nothing here yet.' }));
        const head = h('tr', null, headers.map((x) => h('th', { class: x.num ? 'num' : '', text: x.label })));
        return h('div', { class: 'table-wrap' }, h('table', null, h('thead', null, head), h('tbody', null, rows)));
    }

    function qtyInput(max, value) {
        return h('input', { type: 'number', min: 1, max: max, step: 1, value: value || 1, 'aria-label': 'Quantity' });
    }

    function stat(label, value, sub, extra) {
        return h('div', { class: 'card' }, h('div', { class: 'eyebrow', text: label }), h('div', { class: 'big', text: value }),
            sub ? h('div', { class: 'sub', text: sub }) : null, extra || null);
    }

    function bar(fraction, cls) {
        const f = Math.max(0, Math.min(1, fraction || 0));
        return h('div', { class: 'bar ' + (cls || '') }, h('span', { style: 'width:' + (f * 100).toFixed(1) + '%' }));
    }

    function countdown(sec, readyText) {
        const el = h('span', { text: sec > 0 ? dur(sec) : readyText || 'Ready' });
        if (sec > 0) { el.dataset.end = String(Date.now() + sec * 1000); el.dataset.ready = readyText || 'Ready'; }
        return el;
    }

    setInterval(() => {
        document.querySelectorAll('[data-end]').forEach((el) => {
            const left = (Number(el.dataset.end) - Date.now()) / 1000;
            if (left <= 0) { el.textContent = el.dataset.ready || 'Ready'; el.removeAttribute('data-end'); }
            else el.textContent = dur(left);
        });
    }, 1000);

    /* ---------- actions ---------- */
    async function act(action, payload, opts) {
        if (state.busy) return;
        state.busy = true;
        const res = await api(action, payload);
        state.busy = false;
        if (res && res.ok) {
            toast(res.message || 'Done.', res.warn ? 'warn' : 'ok');
            if (!opts || opts.reload !== false) load(state.section, true);
        } else {
            toast((res && res.error) || 'Something went wrong.', 'bad');
        }
        return res;
    }

    /* ---------- section renderers ---------- */
    const R = {};

    R.overview = (d) => {
        const lvlSpan = d.nextXp ? d.nextXp - d.floorXp : 1;
        const lvlFrac = d.nextXp ? (d.xp - d.floorXp) / lvlSpan : 1;
        const statusChip = h('span', { class: 'chip ' + (d.status === 'Active' ? 'ok' : ''), text: d.status });
        const heatPct = d.heat / d.heatMax;
        return h('div', null,
            h('div', { class: 'grid cols-3' },
                h('div', { class: 'card' }, h('div', { class: 'eyebrow', text: 'Operation status' }), h('div', { class: 'row' }, statusChip),
                    h('div', { class: 'sub', text: d.jobsQueued + ' processing job(s), ' + d.jobsReady + ' ready to collect' })),
                stat('Drug reputation', 'Level ' + d.level, d.nextXp ? num(d.xp) + ' / ' + num(d.nextXp) + ' xp' : num(d.xp) + ' xp (max level)', bar(lvlFrac)),
                stat('Heat', d.heat.toFixed(0) + ' / ' + d.heatMax, d.seizeChance > 0 ? 'Seizure risk ' + pct(d.seizeChance, 1) + ' per sale' : 'No seizure risk right now', bar(heatPct, 'heat' + (heatPct > 0.5 ? ' hot' : '')))),
            h('div', { class: 'grid cols-3' },
                stat('Stock value', money(d.stockValue), num(d.stockUnits) + ' units held (base prices)'),
                stat('Sales this hour', money(d.grossHour), 'Limit ' + money(d.grossCap) + ' per rolling hour', bar(d.grossHour / Math.max(1, d.grossCap))),
                stat('Last 24 hours', money(d.day.sold), num(d.day.produced) + ' units produced, ' + d.day.active + ' active member(s)')),
            h('div', { class: 'grid cols-3' },
                stat('Processing slots', d.jobsQueued + ' / ' + d.jobSlots, 'Slots unlock with reputation'),
                stat('Production sites', d.sites.available ? d.sites.zones + ' zones, ' + d.sites.labs + ' labs' : 'Not available', d.sites.available ? d.sites.readySlots + ' plant(s) ready, ' + d.sites.growingSlots + ' growing' : 'vbrp-drugcreator data not found'),
                stat('Turfs owned', String(d.turfs.owned), d.turfs.owned ? money(d.turfs.incomePerHour) + ' per hour to the gang account' : 'Own a turf to use it as an ops spot')),
            h('div', { class: 'card' }, h('div', { class: 'eyebrow', text: 'Reputation bonuses (capped)' }),
                h('div', { class: 'row' },
                    h('span', { class: 'chip', text: 'Sell price +' + pct(d.bonuses.price) }),
                    h('span', { class: 'chip', text: 'Processing yield +' + pct(d.bonuses.yield) }),
                    h('span', { class: 'chip', text: 'Supply discount ' + pct(d.bonuses.discount) }))));
    };

    function spotNotice(needed, at) {
        if (!needed || at) return null;
        return h('div', { class: 'notice warn', text: 'You are not at one of your ops spots (owned turf or safehouse). This action will be refused until you are.' });
    }

    R.inventory = (d) => {
        const stockRows = d.stock.map((r) => {
            const q = qtyInput(d.maxTransfer, 1);
            const btn = h('button', { class: 'btn small', type: 'button', disabled: !can('withdraw'), text: 'Withdraw',
                onclick: () => act('withdraw', { item: r.item, qty: Number(q.value) }) });
            return h('tr', null, h('td', null, itemCell(r)), h('td', { text: r.category || '' }), h('td', { class: 'num', text: num(r.amount) }),
                h('td', { class: 'num', text: r.price ? money(r.price) : '-' }), h('td', null, h('div', { class: 'row' }, q, btn)));
        });
        const carryRows = d.carry.map((r) => {
            const q = qtyInput(d.maxTransfer, Math.min(r.amount, d.maxTransfer));
            const btn = h('button', { class: 'btn small', type: 'button', disabled: !can('deposit'), text: 'Deposit',
                onclick: () => act('deposit', { item: r.item, qty: Number(q.value) }) });
            return h('tr', null, h('td', null, itemCell(r)), h('td', { class: 'num', text: num(r.amount) }), h('td', null, h('div', { class: 'row' }, q, btn)));
        });
        return h('div', null,
            spotNotice(d.needSpot.deposit || d.needSpot.withdraw, d.atSpot),
            h('div', { class: 'eyebrow', text: 'Operation stock (limit ' + num(d.maxPerItem) + ' per item)' }),
            table([{ label: 'Item' }, { label: 'Type' }, { label: 'Held', num: true }, { label: 'Base price', num: true }, { label: 'Withdraw' }], stockRows, 'The stock is empty. Deposit items you carry or collect processing jobs.'),
            h('div', { class: 'eyebrow group-title', text: 'You are carrying' }),
            table([{ label: 'Item' }, { label: 'Carried', num: true }, { label: 'Deposit' }], carryRows, 'You carry nothing the operation can store.'));
    };

    R.production = (d) => {
        if (!d.available) return h('div', { class: 'empty', text: 'Production data is not available (vbrp-drugcreator not found).' });
        const zoneRows = d.zones.map((z) => h('tr', null,
            h('td', { text: '#' + z.id }), h('td', { class: 'num', text: z.ready + ' / ' + d.slotsPerZone }),
            h('td', { class: 'num', text: String(z.growing) }), h('td', { class: 'num', text: String(z.empty) }),
            h('td', null, z.nextReadySec != null ? countdown(z.nextReadySec) : h('span', { class: 'faint', text: z.ready > 0 ? 'Harvest now' : '-' })),
            h('td', null, h('button', { class: 'btn small', type: 'button', text: 'Waypoint', onclick: () => waypoint(z.coords) }))));
        const labRows = d.labs.map((l) => h('tr', null,
            h('td', { text: '#' + l.id }), h('td', { text: l.typeLabel }),
            h('td', { text: l.hasRecipe ? (l.output + (l.strain ? ' (' + l.strain + ')' : '')) : 'No recipe set' }),
            h('td', { text: l.ingredient || '-' }), h('td', { class: 'num', text: l.processSec ? l.processSec + ' s' : '-' }),
            h('td', { class: 'num', text: l.price ? money(l.price) : '-' }),
            h('td', null, h('button', { class: 'btn small', type: 'button', text: 'Waypoint', onclick: () => waypoint(l.coords) }))));
        const notes = h('div', { class: 'notice', text: 'Grow zones and labs are staff placed and shared by everyone; planting needs no seed. Each slot yields 1 ' + d.rawPlant + ' every ' + d.growTimeMin + ' min (about ' + d.plantsPerHourPerZone + ' per hour per zone). Labs consume the listed input per craft.' });
        const last = h('div', { class: 'grid cols-3' },
            stat('Harvested (24h)', num(d.last24.harvest), 'by your members'),
            stat('Lab crafts (24h)', num(d.last24.process_ext), 'by your members'),
            stat('Product pickups (24h)', num(d.last24.pickup_ext), d.runs ? d.runs.points + ' pickup points, ' + d.runs.cooldownSec + ' s cooldown each' : ''));
        return h('div', null, notes, last,
            h('div', { class: 'eyebrow group-title', text: 'Grow zones' }),
            table([{ label: 'Zone' }, { label: 'Ready', num: true }, { label: 'Growing', num: true }, { label: 'Empty', num: true }, { label: 'Next ready' }, { label: '' }], zoneRows, 'No grow zones placed.'),
            h('div', { class: 'eyebrow group-title', text: 'Labs' }),
            table([{ label: 'Lab' }, { label: 'Type' }, { label: 'Recipe' }, { label: 'Input per craft' }, { label: 'Time', num: true }, { label: 'Menu price', num: true }, { label: '' }], labRows, 'No labs placed.'));
    };

    R.processing = (d) => {
        const cards = d.recipes.map((r) => {
            const batches = qtyInput(r.maxBatches, 1);
            const btn = h('button', { class: 'btn primary small', type: 'button', disabled: r.locked || !can('process'), text: 'Start',
                onclick: async () => {
                    const n = Number(batches.value);
                    const ok = await confirmDialog('Start processing', r.label + ' x' + n + '\nThis consumes the listed inputs from stock now.', 'Start');
                    if (ok) act('procStart', { recipe: r.key, batches: n });
                } });
            const inputs = r.inputs.map((i) => h('div', { class: 'row between' }, itemCell(i), h('span', { class: i.have >= i.need ? 'muted' : 'bad', text: i.have + ' held, ' + i.need + ' per batch' })));
            return h('div', { class: 'card' },
                h('div', { class: 'row between' }, h('strong', { text: r.label }), r.locked ? h('span', { class: 'chip warn', text: 'Level ' + r.minLevel }) : h('span', { class: 'chip', text: r.timeSec + ' s per batch' })),
                h('div', { class: 'eyebrow', style: 'margin-top:12px', text: 'Inputs' }), inputs,
                h('div', { class: 'eyebrow', style: 'margin-top:12px', text: 'Output per batch' }),
                h('div', { class: 'row between' }, itemCell(r.output), h('span', { text: r.output.amount === r.output.withBonus ? 'x' + r.output.amount : 'x' + r.output.amount + ' (x' + r.output.withBonus + ' with bonus)' })),
                h('div', { class: 'sub', text: 'Base value in ' + money(r.valueIn) + ', out ' + money(r.valueOut) + ' per batch. Up to ' + r.maxByStock + ' batch(es) possible from stock.' }),
                h('div', { class: 'row', style: 'margin-top:12px' }, h('label', { class: 'muted', text: 'Batches' }), batches, btn));
        });
        const jobRows = d.jobs.map((j) => h('tr', null,
            h('td', { text: j.recipe + ' x' + j.batches }), h('td', null, itemCell(j)), h('td', { class: 'num', text: 'x' + j.amount }),
            h('td', { text: j.by }), h('td', null, countdown(j.remainingSec, 'Ready')),
            h('td', null, h('button', { class: 'btn small', type: 'button', disabled: !j.ready || !can('process'), text: 'Collect',
                onclick: () => act('procCollect', { id: j.id }) }))));
        return h('div', null, spotNotice(d.needSpot, d.atSpot),
            h('div', { class: 'eyebrow', text: 'Queue (' + d.jobs.length + ' / ' + d.slots + ' slots)' }),
            table([{ label: 'Job' }, { label: 'Output' }, { label: 'Amount', num: true }, { label: 'Started by' }, { label: 'Time left' }, { label: '' }], jobRows, 'No jobs running.'),
            h('div', { class: 'eyebrow group-title', text: 'Recipes' }),
            h('div', { class: 'grid cols-2' }, cards));
    };

    R.distribution = (d) => {
        const memberSel = h('select', { 'aria-label': 'Member' }, d.members.map((m) => h('option', { value: m.cid, text: m.name + ' (' + m.gradeName + ')' })));
        const itemSel = h('select', { 'aria-label': 'Item' }, d.stock.map((s) => h('option', { value: s.item, text: s.label + ' (' + s.amount + ')' })));
        const q = qtyInput(d.maxDistribute, 1);
        const btn = h('button', { class: 'btn primary', type: 'button', disabled: !can('distribute') || !d.members.length || !d.stock.length, text: 'Hand over',
            onclick: async () => {
                const label = itemSel.options[itemSel.selectedIndex].text;
                const who = memberSel.options[memberSel.selectedIndex].text;
                const ok = await confirmDialog('Hand over stock', 'Give ' + q.value + 'x ' + label.replace(/ \(\d+\)$/, '') + ' to ' + who + '?', 'Hand over');
                if (ok) act('distribute', { cid: memberSel.value, item: itemSel.value, qty: Number(q.value) });
            } });
        const memberRows = d.members.map((m) => h('tr', null, h('td', { text: m.name }), h('td', { text: m.gradeName }), h('td', { class: 'num', text: String(m.id) })));
        return h('div', null, spotNotice(d.needSpot, d.atSpot),
            h('div', { class: 'notice', text: 'The member must be online, in your operation and within ' + d.range + ' m of you. Up to ' + d.maxDistribute + ' units per hand-over.' }),
            h('div', { class: 'card' }, h('div', { class: 'row' }, memberSel, itemSel, q, btn)),
            h('div', { class: 'eyebrow group-title', text: 'Members online' }),
            table([{ label: 'Name' }, { label: 'Rank' }, { label: 'ID', num: true }], memberRows, 'No other members online.'));
    };

    R.sales = (d) => {
        const rows = d.market.map((m) => {
            const q = qtyInput(d.maxUnits, Math.min(Math.max(m.held, 1), d.maxUnits));
            const btn = h('button', { class: 'btn small primary', type: 'button', disabled: m.locked || m.held < 1 || !can('sell') || !d.atBuyer, text: 'Sell',
                onclick: async () => {
                    const n = Number(q.value);
                    const est = Math.round(m.price * n * (1 - d.feePct / 100));
                    const ok = await confirmDialog('Confirm sale', 'Sell ' + n + 'x ' + m.label + ' at about ' + money(m.price) + ' each.\nEstimated payout after the ' + d.feePct + '% fee: ' + money(est) + '. The final price is set by the server.', 'Sell');
                    if (ok) act('sell', { item: m.item, qty: n });
                } });
            return h('tr', null, h('td', null, itemCell(m)), h('td', { text: m.category }), h('td', { class: 'num', text: money(m.base) }),
                h('td', { class: 'num', text: money(m.price) }),
                h('td', { class: 'num ' + (m.saturation > 25 ? 'warn' : ''), text: m.saturation + '%' }),
                h('td', { class: 'num', text: num(m.held) }),
                h('td', null, m.locked ? h('span', { class: 'chip warn', text: 'Level ' + m.minLevel }) : h('div', { class: 'row' }, q, btn)));
        });
        const hist = d.history.map((x) => h('tr', null, h('td', { text: when(x.t) }), h('td', { text: x.who }), h('td', null, itemCell(x)),
            h('td', { class: 'num', text: num(x.amount) }), h('td', { class: 'num', text: money(x.value) }),
            h('td', { class: 'faint', text: x.action === 'sell_ext' ? 'street (estimated)' : (x.note || '') })));
        const ex = d.existing;
        const exCard = ex ? h('div', { class: 'card' }, h('div', { class: 'eyebrow', text: 'Street selling (qb-gangs, unchanged)' }),
            h('div', { class: 'sub', text: ex.label + ': ' + money(ex.min) + ' to ' + money(ex.max) + ' each, ' + ex.perDeal + ' per deal, ' + ex.cooldownSec + ' s cooldown, ' + ex.points + ' sell point(s). Paid in cash by qb-gangs; the menu only records it.' })) : null;
        return h('div', null,
            d.atBuyer ? null : h('div', { class: 'notice warn', text: 'Go to a buyer or sell point to sell from stock. Prices below are what you would get.' }),
            h('div', { class: 'grid cols-3' },
                stat('Hourly sales limit', money(d.grossHour) + ' / ' + money(d.grossCap), 'Rolling hour, gross', bar(d.grossHour / Math.max(1, d.grossCap))),
                stat('Fee and payout', d.feePct + '% fee', 'Paid to: ' + d.payout + '. Reputation price bonus +' + pct(d.priceBonus)),
                stat('Seizure risk', d.seizeChance > 0 ? pct(d.seizeChance, 1) : 'None', 'Heat ' + d.heat.toFixed(0) + '. A seizure loses ' + pct(d.seizeFraction) + ' of that sale.')),
            exCard,
            h('div', { class: 'eyebrow group-title', text: 'Market (max ' + d.maxUnits + ' units per deal, ' + d.cooldownSec + ' s between deals)' }),
            table([{ label: 'Product' }, { label: 'Type' }, { label: 'Base', num: true }, { label: 'Your price', num: true }, { label: 'Saturation', num: true }, { label: 'Held', num: true }, { label: 'Sell' }], rows, 'No products configured.'),
            h('div', { class: 'eyebrow group-title', text: 'Recent sales' }),
            table([{ label: 'When' }, { label: 'Member' }, { label: 'Item' }, { label: 'Units', num: true }, { label: 'Value', num: true }, { label: 'Note' }], hist, 'No sales recorded yet.'));
    };

    R.supply = (d) => {
        const supRows = d.supplies.map((s) => {
            const q = qtyInput(s.maxPerBuy, 1);
            const btn = h('button', { class: 'btn small', type: 'button', disabled: !can('buy_supplies'), text: 'Buy',
                onclick: async () => {
                    const n = Number(q.value);
                    const ok = await confirmDialog('Buy supplies', 'Buy ' + n + 'x ' + s.label + ' for about ' + money(s.price * n) + ' cash? It is delivered to the operation stock.', 'Buy');
                    if (ok) act('buySupply', { item: s.item, qty: n });
                } });
            return h('tr', null, h('td', null, itemCell(s)), h('td', { class: 'num', text: money(s.price) + (s.price < s.basePrice ? ' (was ' + money(s.basePrice) + ')' : '') }),
                h('td', { class: 'num', text: num(s.held) }), h('td', { class: 'num', text: s.hourlyUsed + ' / ' + s.hourlyCap }),
                h('td', null, h('div', { class: 'row' }, q, btn)));
        });
        const needCards = d.needs.map((n) => h('div', { class: 'card' },
            h('div', { class: 'row between' }, h('strong', { text: n.recipe }), n.minLevel > 0 ? h('span', { class: 'chip warn', text: 'Level ' + n.minLevel }) : null),
            n.inputs.map((i) => h('div', { class: 'row between', style: 'margin-top:8px' }, itemCell(i),
                h('span', { class: i.have >= i.need ? 'ok' : 'bad', text: i.have + ' held / ' + i.need + ' per batch' })))));
        const labRows = d.labInputs.map((i) => h('tr', null, h('td', { text: i.type }), h('td', null, itemCell(i)), h('td', { class: 'num', text: String(i.need) }), h('td', { class: 'num', text: num(i.have) })));
        return h('div', null,
            h('div', { class: 'notice', text: 'Supplies are bought with cash into the operation stock. Withdraw what you need to use it at a lab. Reputation discount: ' + pct(d.discount) + '.' }),
            h('div', { class: 'eyebrow', text: 'Supplier' }),
            table([{ label: 'Supply' }, { label: 'Price', num: true }, { label: 'Held', num: true }, { label: 'Bought this hour', num: true }, { label: 'Buy' }], supRows, 'No supplies configured.'),
            h('div', { class: 'eyebrow group-title', text: 'Processing inputs held' }),
            h('div', { class: 'grid cols-2' }, needCards),
            h('div', { class: 'eyebrow group-title', text: 'Lab inputs (carried from stock to the lab)' }),
            table([{ label: 'Lab type' }, { label: 'Input' }, { label: 'Per craft', num: true }, { label: 'Held in stock', num: true }], labRows, 'No lab types found.'));
    };

    R.members = (d) => {
        const toggle = h('div', { class: 'row' },
            h('button', { class: 'btn small ' + (d.days === 7 ? 'primary' : ''), type: 'button', text: '7 days', onclick: () => { state.memberDays = 7; load('members', true); } }),
            h('button', { class: 'btn small ' + (d.days === 30 ? 'primary' : ''), type: 'button', text: '30 days', onclick: () => { state.memberDays = 30; load('members', true); } }));
        const rows = d.members.map((m) => h('tr', null,
            h('td', null, h('div', { class: 'row' }, h('span', { text: m.name }), m.online ? h('span', { class: 'chip ok', text: 'Online' }) : null)),
            h('td', { text: m.grade }), h('td', { class: 'num', text: num(m.produced) }), h('td', { class: 'num', text: num(m.sold) }),
            h('td', { class: 'num', text: money(m.soldValue) }), h('td', { class: 'num', text: num(m.deposited) }), h('td', { text: m.lastT ? when(m.lastT) : '-' })));
        return h('div', null, h('div', { class: 'row between', style: 'margin-bottom:12px' }, h('div', { class: 'faint', text: 'Activity from the transaction log, last ' + d.days + ' days' }), toggle),
            table([{ label: 'Member' }, { label: 'Rank' }, { label: 'Produced', num: true }, { label: 'Units sold', num: true }, { label: 'Menu sales', num: true }, { label: 'Deposited', num: true }, { label: 'Last active' }], rows, 'No members found.'));
    };

    function waypoint(c) {
        fetch('https://' + RES + '/waypoint', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ x: c.x, y: c.y }) }).catch(() => {});
    }

    R.locations = (d) => {
        const kinds = [...new Set(d.locations.map((l) => l.kind))];
        const blocks = kinds.map((k) => {
            const rows = d.locations.filter((l) => l.kind === k).map((l) => h('tr', null, h('td', { text: l.label }), h('td', { class: 'faint', text: l.detail || '' }),
                h('td', { class: 'num faint', text: l.coords.x.toFixed(0) + ', ' + l.coords.y.toFixed(0) }),
                h('td', null, h('button', { class: 'btn small', type: 'button', text: 'Waypoint', onclick: () => waypoint(l.coords) }))));
            return h('div', null, h('div', { class: 'eyebrow group-title', text: k }), table([{ label: 'Name' }, { label: 'Details' }, { label: 'Position', num: true }, { label: '' }], rows));
        });
        return h('div', null, blocks.length ? blocks : h('div', { class: 'empty', text: 'No locations configured.' }));
    };

    R.history = (d) => {
        state.historyPage = d.page;
        const sel = h('select', { 'aria-label': 'Filter' }, h('option', { value: '', text: 'All actions' }),
            d.filters.map((f) => h('option', { value: f, text: ACTION_LABELS[f] || f, selected: f === d.filter })));
        sel.addEventListener('change', () => { state.historyFilter = sel.value; state.historyPage = 1; load('history', true); });
        const rows = d.rows.map((r) => h('tr', null, h('td', { text: when(r.t) }), h('td', { text: r.who }), h('td', { text: ACTION_LABELS[r.action] || r.action }),
            h('td', { text: r.itemLabel || '-' }), h('td', { class: 'num', text: num(r.amount) }), h('td', { class: 'num', text: r.value ? money(r.value) : '-' }), h('td', { class: 'faint', text: r.note || '' })));
        const prev = h('button', { class: 'btn small', type: 'button', disabled: d.page <= 1, text: 'Previous', onclick: () => { state.historyPage = d.page - 1; load('history', true); } });
        const next = h('button', { class: 'btn small', type: 'button', disabled: d.page >= d.pages, text: 'Next', onclick: () => { state.historyPage = d.page + 1; load('history', true); } });
        return h('div', null, h('div', { class: 'row', style: 'margin-bottom:12px' }, sel, h('span', { class: 'faint', text: num(d.total) + ' entries' })),
            table([{ label: 'When' }, { label: 'Member' }, { label: 'Action' }, { label: 'Item' }, { label: 'Units', num: true }, { label: 'Value', num: true }, { label: 'Note' }], rows, 'No transactions yet.'),
            h('div', { class: 'pager' }, prev, h('span', { text: 'Page ' + d.page + ' of ' + d.pages }), next));
    };

    R.permissions = (d) => {
        const rows = d.perms.map((p) => {
            let cell;
            if (p.locked) {
                cell = h('span', { class: 'chip', text: 'Boss only' });
            } else {
                const sel = h('select', { 'aria-label': p.label, disabled: !d.canEdit },
                    d.grades.map((g) => h('option', { value: g.level, selected: g.level === p.grade, text: g.name + ' and above' })));
                sel.addEventListener('change', async () => {
                    const g = sel.options[sel.selectedIndex].text;
                    const ok = await confirmDialog('Change permission', '"' + p.label + '" will require: ' + g + '.', 'Save');
                    if (ok) act('savePerm', { perm: p.key, grade: Number(sel.value) });
                    else load('permissions', true);
                });
                cell = sel;
            }
            return h('tr', null, h('td', { text: p.label }), h('td', { class: 'faint', text: p.key }), h('td', null, cell));
        });
        return h('div', null,
            h('div', { class: 'notice', text: d.canEdit ? 'Choose the lowest rank that may use each function. The boss always has every permission.' : 'Only the boss can change these. You can see what each rank may do.' }),
            table([{ label: 'Function' }, { label: 'Key' }, { label: 'Minimum rank' }], rows));
    };

    /* ---------- navigation ---------- */
    function buildNav() {
        const nav = $('nav');
        nav.textContent = '';
        SECTIONS.filter((s) => can(s.perm)).forEach((s) => {
            nav.appendChild(h('button', { type: 'button', 'data-id': s.id, class: s.id === state.section ? 'active' : '', text: s.label, onclick: () => go(s.id) }));
        });
    }

    function go(id) {
        state.section = id;
        document.querySelectorAll('#nav button').forEach((b) => b.classList.toggle('active', b.dataset.id === id));
        load(id, false);
    }

    function setContent(node) {
        const c = $('content');
        c.textContent = '';
        c.appendChild(node);
    }

    async function load(id, keepScroll) {
        const sec = SECTIONS.find((s) => s.id === id);
        if (!sec) return;
        $('sectionTitle').textContent = sec.label;
        $('sectionSub').textContent = sec.sub;
        const token = ++state.token;
        const scroll = keepScroll ? $('content').scrollTop : 0;
        if (!keepScroll) setContent(h('div', { class: 'state' }, h('div', { class: 'spinner' }), h('div', { text: 'Loading...' })));

        let payload = {};
        if (id === 'history') payload = { page: state.historyPage, filter: state.historyFilter || undefined };
        if (id === 'members') payload = { days: state.memberDays };
        const res = await api(id, payload);
        if (token !== state.token) return;

        if (!res || !res.ok) {
            setContent(h('div', { class: 'state' }, h('div', { class: 'bad', text: (res && res.error) || 'Could not load this section.' }),
                h('div', { style: 'margin-top:12px' }, h('button', { class: 'btn', type: 'button', text: 'Try again', onclick: () => load(id, false) }))));
            return;
        }
        let node;
        try { node = R[id](res.data); } catch (e) { node = h('div', { class: 'state bad', text: 'Display error.' }); }
        setContent(node);
        $('content').scrollTop = scroll;
    }

    function openMenu(data, imageBase) {
        state.data = data;
        state.imageBase = imageBase || '';
        state.section = 'overview';
        state.historyPage = 1; state.historyFilter = ''; state.memberDays = 7; state.busy = false;
        $('orgTitle').textContent = data.org.label;
        $('rankChip').textContent = (data.org.gradeName || 'Member') + (data.org.isboss ? ' (boss)' : '');
        $('app').classList.remove('hidden');
        buildNav();
        load('overview', false);
        $('content').focus();
    }

    function closeMenu() {
        $('app').classList.add('hidden');
        $('modal').classList.add('hidden');
        state.data = null;
        fetch('https://' + RES + '/close', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {});
    }

    $('closeBtn').addEventListener('click', closeMenu);
    $('refreshBtn').addEventListener('click', () => load(state.section, true));

    window.addEventListener('keydown', (e) => {
        if (e.key !== 'Escape' || $('app').classList.contains('hidden')) return;
        if (!$('modal').classList.contains('hidden')) { $('modalCancel').click(); return; }
        closeMenu();
    });

    window.addEventListener('message', (e) => {
        const m = e.data;
        if (!m || typeof m !== 'object') return;
        if (m.action === 'open' && m.data) openMenu(m.data, m.imageBase);
        else if (m.action === 'close') {
            $('app').classList.add('hidden');
            $('modal').classList.add('hidden');
            state.data = null;
        }
    });
})();

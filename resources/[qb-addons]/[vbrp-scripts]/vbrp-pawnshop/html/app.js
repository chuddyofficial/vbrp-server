'use strict';

(function () {
    const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vbrp-pawnshop';

    const state = {
        items: [],
        category: 'all',
        search: '',
        busy: false,
        shop: { title: 'Vice Beach Pawn', subtitle: 'Sell scavenged valuables for instant cash' },
    };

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

    async function api(action, payload) {
        try {
            const r = await fetch('https://' + RES + '/' + action, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload || {}),
            });
            return await r.json();
        } catch (e) {
            return { ok: false, message: 'Connection error' };
        }
    }

    function toast(msg, kind) {
        const t = h('div', { class: 'toast ' + (kind || ''), role: 'status', text: msg });
        $('toasts').appendChild(t);
        setTimeout(() => t.remove(), 4000);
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
                $('modalOk').onclick = null;
                $('modalCancel').onclick = null;
                if (prev && prev.focus) prev.focus();
                resolve(v);
            };
            $('modalOk').onclick = () => done(true);
            $('modalCancel').onclick = () => done(false);
            $('modalOk').focus();
        });
    }

    function qtyInput(max, value) {
        return h('input', {
            type: 'number',
            min: 1,
            max: max,
            step: 1,
            value: value || 1,
            'aria-label': 'Quantity',
        });
    }

    function itemCell(row) {
        const letter = (row.label || row.item || '?').charAt(0).toUpperCase();
        return h('div', { class: 'item' },
            h('div', { class: 'icon', text: letter }),
            h('span', { text: row.label || row.item })
        );
    }

    function table(headers, rows, emptyText) {
        if (!rows.length) {
            return h('div', { class: 'table-wrap' },
                h('div', { class: 'empty', text: emptyText || 'Nothing here yet.' })
            );
        }
        const head = h('tr', null, headers.map((x) => h('th', { class: x.num ? 'num' : '', text: x.label })));
        return h('div', { class: 'table-wrap' },
            h('table', null, h('thead', null, head), h('tbody', null, rows))
        );
    }

    /* ---------- data helpers ---------- */
    function getCategories() {
        const map = new Map();
        state.items.forEach((i) => {
            const cat = i.category || 'Misc';
            map.set(cat, (map.get(cat) || 0) + Number(i.amount || 0));
        });
        return map;
    }

    function filteredItems() {
        const q = state.search.trim().toLowerCase();
        return state.items.filter((x) => {
            const matchCat = state.category === 'all' || (x.category || 'Misc') === state.category;
            const matchSearch = !q ||
                (x.label || '').toLowerCase().includes(q) ||
                (x.item || '').toLowerCase().includes(q) ||
                (x.category || '').toLowerCase().includes(q);
            return matchCat && matchSearch;
        });
    }

    function totalCount() {
        return state.items.reduce((s, x) => s + Number(x.amount || 0), 0);
    }

    function totalValue() {
        return state.items.reduce((s, x) => s + Number(x.amount || 0) * Number(x.price || 0), 0);
    }

    /* ---------- render ---------- */
    function buildNav() {
        const nav = $('nav');
        nav.textContent = '';
        const cats = getCategories();
        const allCount = totalCount();

        const allBtn = h('button', {
            type: 'button',
            class: state.category === 'all' ? 'active' : '',
            onclick: () => { state.category = 'all'; render(); },
        }, 'All', h('span', { class: 'count', text: String(allCount) }));
        nav.appendChild(allBtn);

        [...cats.entries()].sort((a, b) => a[0].localeCompare(b[0])).forEach(([cat, count]) => {
            nav.appendChild(h('button', {
                type: 'button',
                class: state.category === cat ? 'active' : '',
                onclick: () => { state.category = cat; render(); },
            }, cat, h('span', { class: 'count', text: String(count) })));
        });
    }

    function renderStats() {
        const items = filteredItems();
        const count = items.reduce((s, x) => s + Number(x.amount || 0), 0);
        const value = items.reduce((s, x) => s + Number(x.amount || 0) * Number(x.price || 0), 0);

        return h('div', { class: 'grid cols-3', style: 'margin-bottom:14px' },
            h('div', { class: 'card' },
                h('div', { class: 'eyebrow', text: 'Items shown' }),
                h('div', { class: 'big', text: num(count) }),
                h('div', { class: 'sub', text: items.length + ' unique' })
            ),
            h('div', { class: 'card' },
                h('div', { class: 'eyebrow', text: 'Estimated value' }),
                h('div', { class: 'big', text: money(value) }),
                h('div', { class: 'sub', text: 'At current prices' })
            ),
            h('div', { class: 'card' },
                h('div', { class: 'eyebrow', text: 'Total carried' }),
                h('div', { class: 'big', text: num(totalCount()) }),
                h('div', { class: 'sub', text: money(totalValue()) + ' overall' })
            )
        );
    }

    function renderTable() {
        const list = filteredItems();
        const rows = list.map((r) => {
            const max = Math.max(1, Number(r.amount) || 1);
            const q = qtyInput(max, 1);
            const btn = h('button', {
                class: 'btn small primary',
                type: 'button',
                text: 'Sell',
                disabled: state.busy,
                onclick: async () => {
                    const amount = Math.max(1, Math.min(max, Math.floor(Number(q.value) || 1)));
                    const ok = await confirmDialog(
                        'Confirm sale',
                        'Sell ' + amount + 'x ' + (r.label || r.item) + ' for about ' + money(amount * (r.price || 0)) + '?',
                        'Sell'
                    );
                    if (!ok) return;
                    await doSell(r.item, amount);
                },
            });
            return h('tr', null,
                h('td', null, itemCell(r)),
                h('td', { text: r.category || 'Misc' }),
                h('td', { class: 'num', text: num(r.amount) }),
                h('td', { class: 'num', text: money(r.price) }),
                h('td', { class: 'num', text: money(Number(r.amount) * Number(r.price || 0)) }),
                h('td', null, h('div', { class: 'row' }, q, btn))
            );
        });

        return table(
            [
                { label: 'Item' },
                { label: 'Type' },
                { label: 'Owned', num: true },
                { label: 'Each', num: true },
                { label: 'Total', num: true },
                { label: 'Sell' },
            ],
            rows,
            'No sellable valuables found. Scavenge bins and dumpsters, then come back.'
        );
    }

    function render() {
        buildNav();
        $('countChip').textContent = num(totalCount()) + ' item' + (totalCount() !== 1 ? 's' : '');
        $('sectionTitle').textContent = state.category === 'all' ? 'Inventory' : state.category;
        $('sectionSub').textContent = state.shop.subtitle || 'Sell scavenged valuables for instant cash';

        const content = $('content');
        content.textContent = '';
        content.appendChild(renderStats());
        content.appendChild(renderTable());
    }

    /* ---------- actions ---------- */
    async function doSell(item, amount) {
        if (state.busy) return;
        state.busy = true;
        const res = await api('sell', { item, amount });
        state.busy = false;
        if (res && res.ok) {
            toast(res.message || 'Sold successfully.', 'ok');
            await refresh();
        } else {
            toast((res && (res.message || res.error)) || 'Sale failed.', 'bad');
        }
    }

    async function doSellAll() {
        if (state.busy || !state.items.length) return;
        const value = totalValue();
        const ok = await confirmDialog(
            'Sell everything?',
            'Sell all ' + num(totalCount()) + ' items for about ' + money(value) + '?',
            'Sell All'
        );
        if (!ok) return;
        state.busy = true;
        const res = await api('sellAll');
        state.busy = false;
        if (res && res.ok) {
            toast(res.message || 'Sold everything.', 'ok');
            await refresh();
        } else {
            toast((res && (res.message || res.error)) || 'Nothing sold.', 'bad');
        }
    }

    async function refresh() {
        const res = await api('refresh');
        if (res && res.ok) {
            state.items = res.items || [];
            // keep category if still present
            const cats = getCategories();
            if (state.category !== 'all' && !cats.has(state.category)) {
                state.category = 'all';
            }
            render();
        }
    }

    function openMenu(data) {
        state.items = data.items || [];
        state.category = 'all';
        state.search = '';
        state.busy = false;
        state.shop = data.shop || { title: 'Vice Beach Pawn', subtitle: 'Sell scavenged valuables for instant cash' };

        $('shopTitle').textContent = state.shop.title || 'Vice Beach Pawn';
        $('search').value = '';
        $('app').classList.remove('hidden');
        render();
        $('content').focus();
    }

    function closeMenu() {
        $('app').classList.add('hidden');
        $('modal').classList.add('hidden');
        state.items = [];
        api('close').catch(() => {});
    }

    /* ---------- events ---------- */
    $('closeBtn').addEventListener('click', closeMenu);
    $('refreshBtn').addEventListener('click', () => refresh());
    $('sellAllBtn').addEventListener('click', () => doSellAll());

    $('search').addEventListener('input', (e) => {
        state.search = e.target.value;
        render();
    });

    window.addEventListener('keydown', (e) => {
        if (e.key !== 'Escape' || $('app').classList.contains('hidden')) return;
        if (!$('modal').classList.contains('hidden')) {
            $('modalCancel').click();
            return;
        }
        closeMenu();
    });

    window.addEventListener('message', (e) => {
        const m = e.data;
        if (!m || typeof m !== 'object') return;
        if (m.action === 'open') {
            openMenu(m);
        } else if (m.action === 'close') {
            $('app').classList.add('hidden');
            $('modal').classList.add('hidden');
            state.items = [];
        } else if (m.action === 'updateItems') {
            state.items = m.items || [];
            const cats = getCategories();
            if (state.category !== 'all' && !cats.has(state.category)) {
                state.category = 'all';
            }
            render();
        }
    });
})();
(() => {
    const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vbrp-dealership';
    const $ = (id) => document.getElementById(id);
    const LIST_LIMIT = 200;

    const state = {
        data: null,
        category: null,       // category id, or 'all'
        search: '',
        affordOnly: false,
        sort: 'price-asc',
        selected: null,
        color: null,
        method: 'full',
        account: 'bank',
        down: null,
        termIndex: 1,
        quote: null,
        busy: false,
    };

    const money = (n) => '$' + Math.round(n).toLocaleString('en-US');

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
        if (text !== undefined) node.textContent = text;
        return node;
    }

    let toastTimer;
    function toast(message, kind) {
        const t = $('toast');
        t.textContent = message;
        t.className = 'toast ' + (kind || '');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => t.classList.add('hidden'), 4500);
    }

    /* ---------- showroom list ---------- */

    function categoryLabel(id) {
        const c = state.data.categories.find((x) => x.id === id);
        return c ? c.label : id;
    }

    function renderCategories() {
        const box = $('cats');
        box.replaceChildren();
        const make = (id, label) => {
            const b = el('button', 'chip' + (state.category === id ? ' active' : ''), label);
            b.addEventListener('click', () => {
                state.category = id;
                renderCategories();
                renderList();
            });
            box.appendChild(b);
        };
        make('all', 'All');
        state.data.categories.forEach((c) => make(c.id, c.label));
    }

    // Most the player could pay today: the full price in one account, or the smallest down payment if financing is possible.
    function canAfford(v) {
        const accounts = Object.keys(state.data.accounts).filter((k) => state.data.accounts[k]);
        const best = Math.max(0, ...accounts.map((a) => state.data.money[a] || 0));
        if (best >= v.price) return true;
        const f = state.data.finance;
        if (f && v.price >= f.minPrice) {
            const minDown = Math.min(...f.downOptions);
            return best >= Math.ceil(v.price * minDown / 100);
        }
        return false;
    }

    function filteredVehicles() {
        const q = state.search.trim().toLowerCase();
        let list = state.data.vehicles.filter((v) => {
            if (state.category !== 'all' && v.category !== state.category) return false;
            if (state.affordOnly && !canAfford(v)) return false;
            if (!q) return true;
            return (v.name + ' ' + v.brand + ' ' + v.model).toLowerCase().includes(q);
        });
        if (state.sort === 'price-asc') list.sort((a, b) => a.price - b.price);
        else if (state.sort === 'price-desc') list.sort((a, b) => b.price - a.price);
        else list.sort((a, b) => a.name.localeCompare(b.name));
        return list;
    }

    function renderList() {
        const ul = $('list');
        ul.replaceChildren();
        const all = filteredVehicles();
        const shown = all.slice(0, LIST_LIMIT);

        shown.forEach((v) => {
            const li = el('li', 'row' + (state.selected && state.selected.model === v.model ? ' active' : ''));
            const left = el('div');
            const nameEl = el('div', 'name', v.name);
            if (state.data.finance && v.price >= state.data.finance.minPrice) nameEl.appendChild(el('span', 'tag', 'FINANCE'));
            left.appendChild(nameEl);
            const sub = [v.brand, categoryLabel(v.category)].filter(Boolean).join(' · ');
            left.appendChild(el('div', 'sub', sub));
            li.appendChild(left);
            li.appendChild(el('div', 'amount', money(v.price)));
            li.addEventListener('click', () => select(v));
            ul.appendChild(li);
        });

        $('list-note').textContent = all.length === 0
            ? 'No vehicles match.'
            : all.length > LIST_LIMIT
                ? `Showing ${LIST_LIMIT} of ${all.length}. Search or pick a category to narrow it down.`
                : `${all.length} vehicle${all.length === 1 ? '' : 's'}`;
    }

    /* ---------- detail panel ---------- */

    let previewTimer;
    function requestPreview() {
        const v = state.selected;
        if (!v) return;
        clearTimeout(previewTimer);
        previewTimer = setTimeout(async () => {
            const res = await post('preview', { model: v.model, type: v.type, color: state.color });
            if (!state.selected || state.selected.model !== v.model) return;
            renderStats(res && res.stats, v);
        }, 180);
    }

    function renderStats(stats, vehicle) {
        const box = $('d-stats');
        box.replaceChildren();
        if (!stats) {
            const canPreview = state.data.previewTypes[vehicle.type];
            box.appendChild(el('div', 'note', canPreview ? 'Loading preview...' : 'No showroom preview for this vehicle type.'));
            return;
        }
        const row = (label, pct, value) => {
            const r = el('div', 'stat');
            r.appendChild(el('span', '', label));
            const bar = el('div', 'bar');
            const fill = document.createElement('i');
            fill.style.width = pct + '%';
            bar.appendChild(fill);
            r.appendChild(bar);
            r.appendChild(el('b', '', value));
            box.appendChild(r);
        };
        row('Top speed', stats.speed, stats.topSpeedMph + ' mph');
        row('Acceleration', stats.acceleration, stats.acceleration + '%');
        row('Braking', stats.braking, stats.braking + '%');
        row('Handling', stats.traction, stats.traction + '%');
        const seats = el('div', 'stat');
        seats.appendChild(el('span', '', 'Seats'));
        seats.appendChild(el('span'));
        seats.appendChild(el('b', '', String(stats.seats)));
        box.appendChild(seats);
    }

    function select(vehicle) {
        state.selected = vehicle;
        state.color = state.data.colors.length ? state.data.colors[0].id : null;
        state.method = 'full';
        state.down = state.data.finance ? state.data.finance.downOptions[0] : null;
        state.termIndex = 1;

        const meta = [vehicle.brand, categoryLabel(vehicle.category)];
        if (vehicle.rarity) meta.push(vehicle.rarity);
        $('d-meta').textContent = meta.filter(Boolean).join(' · ');
        $('d-name').textContent = vehicle.name;
        $('d-price').textContent = money(vehicle.price);

        renderColors();
        renderStats(null, vehicle);
        renderPaymentControls();
        updateSummary();

        $('right').classList.remove('hidden');
        $('btn-test').style.display = state.data.testDrive && state.data.previewTypes[vehicle.type] ? '' : 'none';
        renderList();
        requestPreview();
    }

    function renderColors() {
        const box = $('d-colors');
        box.replaceChildren();
        state.data.colors.forEach((c) => {
            const s = el('div', 'swatch' + (state.color === c.id ? ' active' : ''));
            s.style.background = c.hex;
            s.title = c.label;
            s.addEventListener('click', () => {
                state.color = c.id;
                renderColors();
                post('color', { color: c.id });
            });
            box.appendChild(s);
        });
    }

    /* ---------- payment ---------- */

    function canFinance() {
        const f = state.data.finance;
        return !!(f && state.selected && state.selected.price >= f.minPrice);
    }

    function segment(container, items, activeValue, onPick) {
        container.replaceChildren();
        items.forEach((item) => {
            const b = el('button', item.value === activeValue ? 'active' : '', item.label);
            if (item.disabled) b.disabled = true;
            b.addEventListener('click', () => onPick(item.value));
            container.appendChild(b);
        });
    }

    function renderPaymentControls() {
        const financeBtn = $('method-finance');
        financeBtn.disabled = !canFinance();
        if (!canFinance() && state.method === 'finance') state.method = 'full';
        $('method').querySelectorAll('button').forEach((b) => {
            b.classList.toggle('active', b.dataset.method === state.method);
        });

        const accounts = Object.keys(state.data.accounts).filter((k) => state.data.accounts[k]);
        if (!accounts.includes(state.account)) state.account = accounts[0];
        segment($('account'), accounts.map((a) => ({
            value: a,
            label: (a === 'cash' ? 'Cash ' : 'Bank ') + money(state.data.money[a] || 0),
        })), state.account, (v) => { state.account = v; renderPaymentControls(); updateSummary(); });

        const opts = $('finance-opts');
        opts.classList.toggle('hidden', state.method !== 'finance');
        if (state.method === 'finance') {
            const f = state.data.finance;
            segment($('down'), f.downOptions.map((d) => ({ value: d, label: d + '%' })), state.down,
                (v) => { state.down = v; renderPaymentControls(); updateSummary(); });
            segment($('term'), f.terms.map((t, i) => ({
                value: i + 1,
                label: `${t.payments} pmts · ${(t.interest * 100).toFixed(0)}%`,
            })), state.termIndex, (v) => { state.termIndex = v; renderPaymentControls(); updateSummary(); });
        }
    }

    function addRow(table, label, value, cls) {
        const tr = el('tr', cls);
        tr.appendChild(el('td', '', label));
        tr.appendChild(el('td', '', value));
        table.appendChild(tr);
    }

    async function updateSummary() {
        const v = state.selected;
        if (!v) return;
        const table = $('summary');
        const warn = $('d-warn');
        table.replaceChildren();
        warn.textContent = '';
        let dueNow = v.price;

        if (state.method === 'full') {
            addRow(table, 'Vehicle price', money(v.price));
            addRow(table, 'Due today', money(v.price), 'total');
            state.quote = null;
        } else {
            const quote = await post('quote', { price: v.price, term: state.termIndex, down: state.down });
            if (!quote || !quote.payment) { state.quote = null; return; }
            // a newer click may have replaced this request while it was in flight
            if (state.selected !== v || state.method !== 'finance') return;
            state.quote = quote;
            dueNow = quote.down;
            const f = state.data.finance;
            addRow(table, 'Vehicle price', money(quote.price));
            addRow(table, `Down payment (${state.down}%)`, money(quote.down), 'total');
            addRow(table, 'Amount financed', money(quote.principal));
            addRow(table, `Interest (${(quote.rate * 100).toFixed(0)}%)`, money(quote.interest));
            addRow(table, `Recurring payment`, `${money(quote.payment)} x ${quote.payments}`, 'total');
            addRow(table, 'Payment every', `${f.intervalHours} h, from your bank`, 'muted');
            addRow(table, 'Total financed cost', money(quote.totalCost), 'total');
            warn.textContent = `Missing ${f.maxMissed} payments in a row means repossession.`;
            warn.style.color = 'var(--muted)';
        }

        const balance = state.data.money[state.account] || 0;
        const buy = $('btn-buy');
        if (balance < dueNow) {
            warn.textContent = `Not enough in your ${state.account} account (need ${money(dueNow)}).`;
            warn.style.color = 'var(--bad)';
            buy.disabled = true;
        } else {
            buy.disabled = state.busy;
        }
        buy.textContent = state.method === 'finance' ? 'Finance' : 'Purchase';
    }

    // A purchase is never sent on the first click: a summary of exactly what will be charged is shown first.
    function askToPurchase() {
        const v = state.selected;
        if (!v || state.busy) return;
        const rows = $('confirm-rows');
        rows.replaceChildren();
        $('confirm-name').textContent = v.name;
        const accountLabel = state.account === 'cash' ? 'cash' : 'bank';
        if (state.method === 'finance' && state.quote) {
            const q = state.quote;
            addRow(rows, 'Vehicle price', money(q.price));
            addRow(rows, `Down payment (${state.down}%) from ${accountLabel}`, money(q.down), 'total');
            addRow(rows, 'Recurring payment', `${money(q.payment)} x ${q.payments}`);
            addRow(rows, 'Total financed cost', money(q.totalCost));
            $('confirm-note').textContent = `Payments come from your bank every ${state.data.finance.intervalHours} hours. Missing ${state.data.finance.maxMissed} in a row means repossession.`;
        } else {
            addRow(rows, 'Vehicle price', money(v.price));
            addRow(rows, `Charged to your ${accountLabel} account`, money(v.price), 'total');
            $('confirm-note').textContent = 'The vehicle is delivered to the dealership delivery spot, marked on your map.';
        }
        $('confirm').classList.remove('hidden');
        $('confirm-ok').focus();
    }

    function closeConfirm() {
        $('confirm').classList.add('hidden');
    }

    async function purchase() {
        const v = state.selected;
        if (!v || state.busy) return;
        closeConfirm();
        state.busy = true;
        $('btn-buy').disabled = true;
        const result = await post('purchase', {
            model: v.model,
            method: state.method,
            account: state.account,
            term: state.termIndex,
            down: state.down,
            color: state.color,
        });
        state.busy = false;
        if (result && result.success) {
            toast(result.message, 'ok');
        } else {
            toast((result && result.message) || 'Purchase failed.', 'bad');
            updateSummary();
        }
    }

    async function testDrive() {
        const v = state.selected;
        if (!v || state.busy) return;
        state.busy = true;
        const result = await post('testDrive', { model: v.model });
        state.busy = false;
        if (!result || !result.success) toast((result && result.message) || 'Test drive unavailable.', 'bad');
    }

    /* ---------- finance tab ---------- */

    async function loadLoans() {
        const ul = $('loans');
        ul.replaceChildren();
        const loans = (await post('getLoans')) || [];
        $('loans-note').textContent = loans.length ? '' : 'You have no active vehicle loans.';

        loans.forEach((loan) => {
            const li = el('li', 'row loan');
            const top = el('div', 'top');
            const info = el('div');
            info.appendChild(el('div', 'name', `${loan.name} · ${loan.plate}`));
            info.appendChild(el('div', 'sub', `${money(loan.payment_amount)} x ${loan.payments_left} left`));
            top.appendChild(info);
            top.appendChild(el('div', 'amount', money(loan.balance)));
            li.appendChild(top);

            const paid = loan.payments_total - loan.payments_left;
            const bar = el('div', 'bar');
            const fill = document.createElement('i');
            fill.style.width = Math.round((paid / loan.payments_total) * 100) + '%';
            bar.appendChild(fill);
            li.appendChild(bar);

            const foot = el('div', 'top');
            const due = new Date(loan.next_due * 1000);
            foot.appendChild(el('div', 'sub', 'Next payment ' + due.toLocaleString()
                + (loan.missed ? ` · ${loan.missed} missed` : '')));
            const pay = el('button', 'btn', 'Pay off');
            pay.addEventListener('click', async () => {
                pay.disabled = true;
                const result = await post('payOff', { plate: loan.plate });
                toast((result && result.message) || 'Payment failed.', result && result.success ? 'ok' : 'bad');
                if (result && result.success) {
                    const fresh = await post('refreshMoney');
                    if (fresh) state.data.money = fresh;
                    updateWallet();
                }
                loadLoans();
            });
            foot.appendChild(pay);
            li.appendChild(foot);
            ul.appendChild(li);
        });
    }

    /* ---------- chrome ---------- */

    function updateWallet() {
        $('cash').textContent = money(state.data.money.cash || 0);
        $('bank').textContent = money(state.data.money.bank || 0);
    }

    function setTab(tab) {
        document.querySelectorAll('.tab').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
        $('view-showroom').classList.toggle('hidden', tab !== 'showroom');
        $('view-finance').classList.toggle('hidden', tab !== 'finance');
        if (tab === 'finance') loadLoans();
    }

    function openUi(data) {
        state.data = data;
        state.category = data.categories.length ? data.categories[0].id : 'all';
        state.search = '';
        state.affordOnly = false;
        state.selected = null;
        $('search').value = '';
        $('afford').checked = false;
        closeConfirm();
        $('right').classList.add('hidden');
        $('btn-buy').disabled = false;
        updateWallet();
        renderCategories();
        renderList();
        setTab('showroom');
        $('app').classList.remove('hidden');
    }

    function closeUi() {
        $('app').classList.add('hidden');
        state.data = null;
        state.selected = null;
    }

    window.addEventListener('message', (event) => {
        const msg = event.data;
        if (msg.action === 'open') openUi(msg.data);
        else if (msg.action === 'close') closeUi();
    });

    $('close').addEventListener('click', () => post('close'));
    $('btn-buy').addEventListener('click', askToPurchase);
    $('confirm-ok').addEventListener('click', purchase);
    $('confirm-cancel').addEventListener('click', closeConfirm);
    $('afford').addEventListener('change', (e) => { state.affordOnly = e.target.checked; renderList(); });
    $('btn-test').addEventListener('click', testDrive);
    document.querySelectorAll('.tab').forEach((b) => b.addEventListener('click', () => setTab(b.dataset.tab)));
    $('method').querySelectorAll('button').forEach((b) => b.addEventListener('click', () => {
        if (b.disabled) return;
        state.method = b.dataset.method;
        renderPaymentControls();
        updateSummary();
    }));
    $('search').addEventListener('input', (e) => { state.search = e.target.value; renderList(); });
    $('sort').addEventListener('change', (e) => { state.sort = e.target.value; renderList(); });

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') {
            // Esc first backs out of the confirmation, and only then closes the shop
            if (!$('confirm').classList.contains('hidden')) closeConfirm();
            else post('close');
        } else if (document.activeElement !== $('search')) {
            if (e.key === 'ArrowLeft') post('rotate', { delta: -8 });
            else if (e.key === 'ArrowRight') post('rotate', { delta: 8 });
        }
    });

    /* drag the empty middle of the screen to rotate the vehicle */
    let dragX = null;
    let pendingRotate = 0;
    setInterval(() => {
        if (pendingRotate !== 0) {
            post('rotate', { delta: pendingRotate });
            pendingRotate = 0;
        }
    }, 33);
    $('stage').addEventListener('mousedown', (e) => { dragX = e.clientX; });
    window.addEventListener('mouseup', () => { dragX = null; });
    window.addEventListener('mousemove', (e) => {
        if (dragX === null) return;
        pendingRotate += (e.clientX - dragX) * 0.6;
        dragX = e.clientX;
    });
})();

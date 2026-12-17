(function () {
    const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'qb-policevehicleshop';
    const $ = (id) => document.getElementById(id);

    const state = {
        categories: [],
        vehicles: [],
        presets: {},
        spawnLocations: [],
        player: { grade: 0, rank: '', department: '' },
        limits: { maxOut: 1, outCount: 0 },
        category: 'all',
        search: '',
        selected: null,
        previewToken: 0,
    };

    function post(name, body) {
        return fetch(`https://${resource}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {}),
        }).then((r) => r.json()).catch(() => null);
    }

    // Server text always goes in through textContent, never innerHTML.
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

    function categoryLabel(key) {
        const c = state.categories.find((x) => x.key === key);
        return c ? c.label : key;
    }

    /* ---------- list ---------- */

    function renderCategories() {
        const box = $('categoryList');
        box.replaceChildren();
        const make = (key, label, title) => {
            const b = el('button', 'chip' + (state.category === key ? ' active' : ''), label);
            if (title) b.title = title;
            b.addEventListener('click', () => {
                state.category = key;
                renderCategories();
                renderList();
            });
            box.appendChild(b);
        };
        make('all', 'All');
        state.categories.forEach((c) => make(c.key, c.label, c.description));
    }

    function visibleVehicles() {
        const q = state.search.trim().toLowerCase();
        return state.vehicles.filter((v) => {
            if (state.category !== 'all' && v.category !== state.category) return false;
            if (!q) return true;
            return (v.label + ' ' + v.model + ' ' + categoryLabel(v.category)).toLowerCase().includes(q);
        });
    }

    function renderList() {
        const ul = $('vehicleList');
        ul.replaceChildren();
        const list = visibleVehicles();

        list.forEach((v) => {
            const active = state.selected && state.selected.model === v.model;
            const li = el('li', 'row-item' + (active ? ' active' : '') + (v.allowed ? '' : ' locked'));
            const left = el('div');
            left.appendChild(el('div', 'name', v.label));
            left.appendChild(el('div', 'sub', categoryLabel(v.category) + ' · ' + v.seats + ' seats'));
            li.appendChild(left);

            if (!v.allowed) li.appendChild(el('div', 'state bad', 'Requires ' + v.rankLabel));
            else if (v.fleetFull) li.appendChild(el('div', 'state bad', 'Fleet full'));
            else li.appendChild(el('div', 'state', v.price > 0 ? '$' + v.price.toLocaleString('en-US') : 'Issued'));

            li.addEventListener('click', () => selectVehicle(v));
            ul.appendChild(li);
        });

        $('listNote').textContent = list.length === 0
            ? 'No vehicles match.'
            : list.length + ' vehicle' + (list.length === 1 ? '' : 's');
    }

    /* ---------- detail ---------- */

    function fillSelect(select, items, value) {
        select.replaceChildren();
        items.forEach((item) => {
            const o = document.createElement('option');
            o.value = String(item.value);
            o.textContent = item.label;
            select.appendChild(o);
        });
        if (value !== undefined && value !== null) select.value = String(value);
    }

    function renderExtras(extras) {
        const box = $('extrasList');
        box.replaceChildren();
        if (!extras || extras.length === 0) {
            box.appendChild(el('div', 'empty-extras', 'This vehicle has no extras.'));
            return;
        }
        extras.forEach((extra) => {
            const row = el('div', 'extra' + (extra.on ? ' on' : ''));
            row.appendChild(el('span', '', 'Extra ' + extra.id));
            row.appendChild(el('span', 'switch'));
            row.addEventListener('click', async () => {
                const next = !row.classList.contains('on');
                const res = await post('toggleExtra', { index: extra.id, enabled: next });
                if (res && res.ok) row.classList.toggle('on', next);
                else toast('That extra could not be changed.', 'bad');
            });
            box.appendChild(row);
        });
    }

    function renderSummary(v) {
        $('vPrice').textContent = v.price > 0 ? '$' + v.price.toLocaleString('en-US') : 'Issued by the department';
        $('vFleet').textContent = v.fleetCount + ' of ' + v.fleetMax;
        $('vOut').textContent = state.limits.outCount + ' of ' + state.limits.maxOut;
    }

    function updatePurchaseButton() {
        const v = state.selected;
        const btn = $('purchaseBtn');
        let reason = '';
        if (!v) reason = 'Select a vehicle.';
        else if (!v.allowed) reason = 'Requires ' + v.rankLabel + '.';
        else if (v.fleetFull) reason = 'Every unit of this vehicle is already registered. Take a stored one from the garage.';
        else if (state.limits.outCount >= state.limits.maxOut) reason = 'You already have the maximum number of department vehicles out.';

        btn.disabled = reason !== '';
        btn.title = reason;
        btn.textContent = v && v.price > 0 ? 'Purchase and issue' : 'Issue vehicle';

        const lock = $('vLock');
        lock.textContent = reason && v ? reason : '';
        lock.classList.toggle('hidden', !(reason && v));
    }

    async function selectVehicle(v) {
        state.selected = v;
        const token = ++state.previewToken;
        renderList();

        $('detailEmpty').classList.add('hidden');
        $('detailContent').classList.remove('hidden');

        $('vName').textContent = v.label;
        $('vDescription').textContent = v.description || '';
        $('vCategory').textContent = categoryLabel(v.category);
        $('vRank').textContent = v.minGrade > 0 ? v.rankLabel + '+' : 'All ranks';
        $('vSeats').textContent = v.seats + ' seats';
        renderSummary(v);
        updatePurchaseButton();

        // presets this vehicle offers (the server only accepts keys from this list)
        const presetKeys = v.presets || [];
        $('presetBlock').classList.toggle('hidden', presetKeys.length < 2);
        fillSelect($('presetSelect'), presetKeys.map((key) => ({
            value: key,
            label: (state.presets[key] && state.presets[key].label) || key,
        })), v.defaultPreset);
        updatePresetNote();

        fillSelect($('spawnSelect'), state.spawnLocations.map((loc) => ({ value: loc.id, label: loc.label })));

        if (!v.allowed) {
            $('liveryBlock').classList.add('hidden');
            renderExtras([]);
            $('extrasBlock').classList.add('hidden');
            return;
        }

        $('extrasBlock').classList.remove('hidden');
        renderExtras(null);
        const res = await post('previewVehicle', { model: v.model });
        if (token !== state.previewToken) return; // a newer selection replaced this one

        if (!res || !res.ok) {
            if (res && res.message) toast(res.message, 'bad');
            $('liveryBlock').classList.add('hidden');
            renderExtras([]);
            return;
        }

        const liveries = Math.max(0, res.liveries || 0);
        $('liveryBlock').classList.toggle('hidden', liveries < 2);
        const options = [];
        for (let i = 0; i < liveries; i++) options.push({ value: i, label: 'Livery ' + (i + 1) });
        fillSelect($('liverySelect'), options, 0);

        if (res.preset && presetKeys.includes(res.preset)) $('presetSelect').value = res.preset;
        updatePresetNote();
        renderExtras(res.extras);
    }

    function updatePresetNote() {
        const key = $('presetSelect').value;
        $('presetNote').textContent = (state.presets[key] && state.presets[key].description) || '';
    }

    /* ---------- actions ---------- */

    $('presetSelect').addEventListener('change', async (e) => {
        updatePresetNote();
        const res = await post('setPreset', { preset: e.target.value });
        if (res && res.ok) renderExtras(res.extras);
        else toast('That configuration could not be applied.', 'bad');
    });

    $('liverySelect').addEventListener('change', async (e) => {
        const res = await post('setLivery', { index: Number(e.target.value) });
        if (!res || !res.ok) toast('That livery could not be applied.', 'bad');
    });

    let purchasing = false;
    $('purchaseBtn').addEventListener('click', async () => {
        if (purchasing || !state.selected) return;
        purchasing = true;
        $('purchaseBtn').disabled = true;
        const res = await post('purchase', { spawnIndex: Number($('spawnSelect').value) });
        purchasing = false;
        if (res && res.ok) {
            toast(res.message || 'Vehicle issued.', 'ok'); // the shop closes itself right after
        } else {
            toast((res && res.message) || 'The vehicle could not be issued.', 'bad');
            updatePurchaseButton();
        }
    });

    $('closeBtn').addEventListener('click', () => post('close'));
    $('rotateLeft').addEventListener('click', () => { post('rotateCam', { delta: -15 }); $('toggleRotate').classList.remove('active'); });
    $('rotateRight').addEventListener('click', () => { post('rotateCam', { delta: 15 }); $('toggleRotate').classList.remove('active'); });
    $('zoomIn').addEventListener('click', () => post('zoomCam', { delta: -1 }));
    $('zoomOut').addEventListener('click', () => post('zoomCam', { delta: 1 }));
    $('toggleRotate').addEventListener('click', (e) => {
        const enabled = !e.currentTarget.classList.contains('active');
        e.currentTarget.classList.toggle('active', enabled);
        post('toggleAutoRotate', { enabled });
    });
    $('search').addEventListener('input', (e) => { state.search = e.target.value; renderList(); });

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') post('close');
    });

    /* drag the empty middle of the screen to turn the vehicle */
    let dragX = null;
    let pending = 0;
    setInterval(() => {
        if (pending !== 0) {
            post('rotateCam', { delta: pending });
            pending = 0;
        }
    }, 33);
    $('stage').addEventListener('mousedown', (e) => { dragX = e.clientX; $('toggleRotate').classList.remove('active'); });
    window.addEventListener('mouseup', () => { dragX = null; });
    window.addEventListener('mousemove', (e) => {
        if (dragX === null) return;
        pending += (e.clientX - dragX) * 0.6;
        dragX = e.clientX;
    });

    /* ---------- messages from the game ---------- */

    window.addEventListener('message', (event) => {
        const data = event.data || {};
        if (data.action === 'open') {
            state.categories = data.categories || [];
            state.vehicles = data.vehicles || [];
            state.presets = data.presets || {};
            state.spawnLocations = data.spawnLocations || [];
            state.player = data.player || state.player;
            state.limits = data.limits || state.limits;
            state.category = 'all';
            state.search = '';
            state.selected = null;
            state.previewToken++;
            $('search').value = '';
            $('toggleRotate').classList.toggle('active', data.autoRotate !== false);

            $('topbarSub').textContent = [state.player.rank, state.player.department].filter(Boolean).join(' · ');
            $('app').classList.remove('hidden');
            $('detailEmpty').classList.remove('hidden');
            $('detailContent').classList.add('hidden');
            renderCategories();
            renderList();

            // open on the first vehicle this officer is allowed to take
            const first = state.vehicles.find((v) => v.allowed && !v.fleetFull) || state.vehicles.find((v) => v.allowed);
            if (first) selectVehicle(first);
        } else if (data.action === 'close') {
            $('app').classList.add('hidden');
            state.selected = null;
        }
    });
})();

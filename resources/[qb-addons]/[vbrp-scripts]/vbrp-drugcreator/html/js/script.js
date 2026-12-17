(() => {
    const resourceName = 'vbrp-drugcreator';

    function post(endpoint, data) {
        return fetch(`https://${resourceName}/${endpoint}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).then((r) => r.json()).catch(() => ({}));
    }

    const growzoneScreen = document.getElementById('growzone-screen');
    const growzoneSlots = document.getElementById('growzone-slots');
    const growzoneClose = document.getElementById('growzone-close');

    const recipeScreen = document.getElementById('recipe-screen');
    const recipeClose = document.getElementById('recipe-close');
    const itemSearch = document.getElementById('item-search');
    const itemResults = document.getElementById('item-results');
    const selectedItemEl = document.getElementById('selected-item');
    const strainNameInput = document.getElementById('strain-name');
    const effectPresetSelect = document.getElementById('effect-preset');
    const recipeSaveBtn = document.getElementById('recipe-save');
    const recipeErrorEl = document.getElementById('recipe-error');

    let currentZoneId = null;
    let currentLabId = null;
    let selectedItem = null;

    function hideAll() {
        growzoneScreen.classList.add('hidden');
        recipeScreen.classList.add('hidden');
    }

    // ---------------- Grow Zone ----------------

    function renderSlots(slots) {
        growzoneSlots.innerHTML = '';
        slots.forEach((slot) => {
            const card = document.createElement('div');
            card.className = 'slot-card';

            const title = document.createElement('div');
            title.className = 'slot-title';
            title.textContent = `Slot ${slot.index}`;
            card.appendChild(title);

            const state = document.createElement('div');
            state.className = `slot-state ${slot.state}`;
            state.textContent = slot.state.charAt(0).toUpperCase() + slot.state.slice(1);
            card.appendChild(state);

            const btn = document.createElement('button');
            btn.className = 'slot-btn';
            if (slot.state === 'empty') {
                btn.textContent = 'Plant';
                btn.addEventListener('click', () => plantSlot(slot.index));
            } else if (slot.state === 'ready') {
                btn.textContent = 'Harvest';
                btn.addEventListener('click', () => harvestSlot(slot.index));
            } else {
                btn.textContent = 'Growing...';
                btn.disabled = true;
            }
            card.appendChild(btn);

            growzoneSlots.appendChild(card);
        });
    }

    async function refreshSlots() {
        const res = await post('growzone:refresh', { zoneId: currentZoneId });
        if (res && res.slots) renderSlots(res.slots);
    }

    async function plantSlot(index) {
        const res = await post('growzone:plant', { zoneId: currentZoneId, slotIndex: index });
        if (res && res.success) refreshSlots();
    }

    async function harvestSlot(index) {
        const res = await post('growzone:harvest', { zoneId: currentZoneId, slotIndex: index });
        if (res && res.success) refreshSlots();
    }

    growzoneClose.addEventListener('click', async () => {
        await post('growzone:close');
        hideAll();
    });

    // ---------------- Recipe Editor ----------------

    function selectItem(item) {
        selectedItem = item;
        selectedItemEl.innerHTML = '';
        const img = document.createElement('img');
        img.src = `nui://qb-inventory/html/images/${item.image}`;
        img.onerror = () => { img.style.display = 'none'; };
        const label = document.createElement('span');
        label.textContent = item.label;
        selectedItemEl.appendChild(img);
        selectedItemEl.appendChild(label);
    }

    async function searchItems(query) {
        const res = await post('recipe:searchItems', { query });
        itemResults.innerHTML = '';
        (res.results || []).forEach((item) => {
            const row = document.createElement('div');
            row.className = 'item-row';

            const img = document.createElement('img');
            img.src = `nui://qb-inventory/html/images/${item.image}`;
            img.onerror = () => { img.style.display = 'none'; };

            const label = document.createElement('span');
            label.textContent = item.label;

            row.appendChild(img);
            row.appendChild(label);
            row.addEventListener('click', () => selectItem(item));

            itemResults.appendChild(row);
        });
    }

    let searchDebounce = null;
    itemSearch.addEventListener('input', () => {
        clearTimeout(searchDebounce);
        searchDebounce = setTimeout(() => searchItems(itemSearch.value.trim()), 200);
    });

    function populateEffectPresets(presets, current) {
        effectPresetSelect.innerHTML = '';
        const autoOpt = document.createElement('option');
        autoOpt.value = '';
        autoOpt.textContent = "Default for this lab's type";
        effectPresetSelect.appendChild(autoOpt);

        (presets || []).forEach((preset) => {
            const opt = document.createElement('option');
            opt.value = preset;
            opt.textContent = preset;
            if (preset === current) opt.selected = true;
            effectPresetSelect.appendChild(opt);
        });
    }

    recipeSaveBtn.addEventListener('click', async () => {
        recipeErrorEl.textContent = '';
        if (!selectedItem) {
            recipeErrorEl.textContent = 'Select an item first.';
            return;
        }
        const strainName = strainNameInput.value.trim();
        if (!strainName) {
            recipeErrorEl.textContent = 'Enter a strain/batch name.';
            return;
        }

        const res = await post('recipe:save', {
            labId: currentLabId,
            itemName: selectedItem.name,
            strainName,
            effectPreset: effectPresetSelect.value || null,
        });

        if (res && res.success) {
            await post('recipe:close');
            hideAll();
        } else {
            recipeErrorEl.textContent = (res && res.error) || 'Failed to save recipe.';
        }
    });

    recipeClose.addEventListener('click', async () => {
        await post('recipe:close');
        hideAll();
    });

    // ---------------- NUI message router ----------------

    window.addEventListener('message', (event) => {
        const data = event.data;
        if (!data || !data.action) return;

        if (data.action === 'openGrowZone') {
            hideAll();
            currentZoneId = data.zoneId;
            renderSlots(data.slots || []);
            growzoneScreen.classList.remove('hidden');
        } else if (data.action === 'openRecipeEditor') {
            hideAll();
            currentLabId = data.labId;
            selectedItem = null;
            selectedItemEl.innerHTML = '<span class="muted">No item selected</span>';
            strainNameInput.value = (data.recipe && data.recipe.strainName) || '';
            itemSearch.value = '';
            itemResults.innerHTML = '';
            recipeErrorEl.textContent = '';
            populateEffectPresets(data.effectPresets, data.recipe && data.recipe.effectPreset);

            if (data.recipe) {
                selectItem({
                    name: data.recipe.itemName,
                    label: data.recipe.itemLabel || data.recipe.itemName,
                    image: data.recipe.itemImage || 'placeholder.png',
                });
            }

            recipeScreen.classList.remove('hidden');
        }
    });

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') {
            if (!growzoneScreen.classList.contains('hidden')) growzoneClose.click();
            if (!recipeScreen.classList.contains('hidden')) recipeClose.click();
        }
    });
})();

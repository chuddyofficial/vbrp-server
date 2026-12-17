'use strict';
// vbrp-doorlock NUI: keypad + staff door manager. The server validates everything; this only collects input.

const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vbrp-doorlock';
const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

function post(name, data) {
    return fetch(`https://${RES}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {}),
    }).then((r) => r.json()).catch(() => ({ ok: false, error: 'No response.' }));
}

// Lua sends an empty table as {} or [] depending on the path, so never trust it to be an array
function arr(value) { return Array.isArray(value) ? value : []; }

function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

const ICONS = {
    key: '<svg viewBox="0 0 24 24"><circle cx="8" cy="14" r="3.5"/><path d="M11 12.5l8-6M16 9l2 2.2M14 10.5l1.6 1.8"/></svg>',
    keypad: '<svg viewBox="0 0 24 24"><rect x="5" y="3.5" width="14" height="17" rx="2.5"/><path d="M9 8h.01M12 8h.01M15 8h.01M9 12h.01M12 12h.01M15 12h.01M9 16h.01M12 16h.01M15 16h.01"/></svg>',
    pin: '<svg viewBox="0 0 24 24"><path d="M12 21s-6.5-5.6-6.5-11a6.5 6.5 0 0113 0c0 5.4-6.5 11-6.5 11z"/><circle cx="12" cy="10" r="2.3"/></svg>',
    edit: '<svg viewBox="0 0 24 24"><path d="M4 20h4L19 9l-4-4L4 16v4zM13.5 6.5l4 4"/></svg>',
    lock: '<svg viewBox="0 0 24 24"><rect x="5" y="10.5" width="14" height="10" rx="2.2"/><path d="M8 10.5V7.5a4 4 0 018 0v3"/></svg>',
    unlock: '<svg viewBox="0 0 24 24"><rect x="5" y="10.5" width="14" height="10" rx="2.2"/><path d="M8 10.5V7.5a4 4 0 017.6-1.7"/></svg>',
    trash: '<svg viewBox="0 0 24 24"><path d="M5 7h14M10 7V4.5h4V7M7 7l1 13h8l1-13"/></svg>',
    x: '<svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg>',
    door: '<svg viewBox="0 0 24 24"><path d="M6 21V4.5A1.5 1.5 0 017.5 3h9A1.5 1.5 0 0118 4.5V21M3.5 21h17"/><path d="M14.5 12.5h.01"/></svg>',
};

/* ------------------------------------------------------------------ keypad */

const Keypad = (() => {
    const root = $('#keypad');
    const card = $('#kpCard');
    const screen = $('.kp-screen', root);
    const dots = $('#kpDots');
    const light = $('#kpLight');
    const stateText = $('#kpState');
    const msg = $('#kpMsg');
    const MAX = 8;
    let code = '';
    let busy = false;
    let open = false;
    let lockTimer = null;
    let lockedUntil = 0;

    function renderDots() {
        dots.innerHTML = '';
        for (let i = 0; i < MAX; i++) {
            const s = document.createElement('span');
            if (i < code.length) s.className = 'on';
            dots.appendChild(s);
        }
    }

    function setLight(kind, text) {
        light.className = 'kp-light' + (kind ? ' ' + kind : '');
        stateText.textContent = text;
        screen.classList.toggle('good', kind === 'good');
    }

    function setMsg(text, kind) {
        msg.textContent = text;
        msg.className = 'kp-msg' + (kind ? ' ' + kind : '');
    }

    function shake() {
        card.classList.remove('shake');
        void card.offsetWidth; // restart the animation
        card.classList.add('shake');
    }

    function flash(key) {
        const btn = $(`[data-key="${key}"]`, root);
        if (!btn) return;
        btn.classList.add('press');
        setTimeout(() => btn.classList.remove('press'), 110);
    }

    function locked() { return Date.now() < lockedUntil; }

    function setDisabled(state) { $$('#kpGrid button').forEach((b) => { b.disabled = state; }); }

    function startLockout(seconds) {
        lockedUntil = Date.now() + seconds * 1000;
        setDisabled(true);
        clearInterval(lockTimer);
        const tick = () => {
            const left = Math.ceil((lockedUntil - Date.now()) / 1000);
            if (left <= 0) {
                clearInterval(lockTimer);
                lockTimer = null;
                setDisabled(false);
                setLight('', 'Locked');
                setMsg('Enter the access code');
                return;
            }
            setMsg(`Too many attempts. Try again in ${left}s`, 'bad');
        };
        tick();
        lockTimer = setInterval(tick, 250);
    }

    function press(digit) {
        if (!open || busy || locked() || code.length >= MAX) return;
        code += digit;
        flash(digit);
        renderDots();
        if (light.classList.contains('bad')) { setLight('', 'Locked'); setMsg('Enter the access code'); }
    }

    function backspace() {
        if (!open || busy || locked()) return;
        code = code.slice(0, -1);
        renderDots();
    }

    function clear() {
        if (!open || busy || locked()) return;
        code = '';
        flash('clear');
        renderDots();
        setLight('', 'Locked');
        setMsg('Enter the access code');
    }

    function submit() {
        if (!open || busy || locked()) return;
        flash('enter');
        if (code.length < 3) {
            setLight('bad', 'Too short');
            setMsg('Codes are at least 3 digits', 'bad');
            shake();
            return;
        }
        busy = true;
        setLight('busy', 'Checking');
        setMsg('Verifying...');
        post('keypadSubmit', { code }).then((res) => {
            busy = false;
            if (!open) return;
            res = res || {};
            if (res.ok) {
                setLight('good', 'Unlocked');
                setMsg(res.relock > 0 ? `Access granted. Relocks in ${res.relock}s` : 'Access granted', 'good');
                setDisabled(true);
                setTimeout(() => { if (open) close(true); }, 900);
                return;
            }
            code = '';
            renderDots();
            shake();
            if (res.reason === 'wrong') {
                setLight('bad', 'Denied');
                setMsg(`Wrong code. ${res.left} attempt${res.left === 1 ? '' : 's'} left`, 'bad');
            } else if (res.reason === 'lockout') {
                setLight('bad', 'Lockout');
                startLockout(res.seconds || 30);
            } else if (res.reason === 'slow') {
                setLight('', 'Locked');
                setMsg('Too fast, try again', 'bad');
            } else if (res.reason === 'far') {
                setLight('bad', 'Denied');
                setMsg('You are too far from the door', 'bad');
            } else {
                setLight('bad', 'Error');
                setMsg('Keypad unavailable', 'bad');
            }
        });
    }

    function show(name) {
        open = true;
        busy = false;
        code = '';
        clearInterval(lockTimer);
        lockTimer = null;
        lockedUntil = 0;
        setDisabled(false);
        $('#kpName').textContent = name || 'Door';
        setLight('', 'Locked');
        setMsg('Enter the access code');
        renderDots();
        root.classList.remove('hidden');
    }

    function hide() {
        open = false;
        clearInterval(lockTimer);
        lockTimer = null;
        root.classList.add('hidden');
    }

    function close(notify) {
        if (!open) return;
        hide();
        if (notify) post('keypadClose');
    }

    $('#kpGrid').addEventListener('click', (e) => {
        const btn = e.target.closest('button');
        if (!btn) return;
        const key = btn.dataset.key;
        if (key === 'clear') clear();
        else if (key === 'enter') submit();
        else press(key);
    });
    $('#kpClose').addEventListener('click', () => close(true));
    root.addEventListener('mousedown', (e) => { if (e.target === root) close(true); });

    function onKey(e) {
        if (!open) return false;
        if (/^[0-9]$/.test(e.key)) press(e.key);
        else if (e.key === 'Backspace') backspace();
        else if (e.key === 'Delete') clear();
        else if (e.key === 'Enter') submit();
        else if (e.key === 'Escape') close(true);
        else return false;
        e.preventDefault();
        return true;
    }

    return { show, hide, onKey, isOpen: () => open };
})();

/* ------------------------------------------------------------------ admin */

const Admin = (() => {
    const root = $('#admin');
    const S = { doors: [], jobs: [], gangs: [], jobTypes: [], search: '', filter: 'all', draft: null, open: false, busy: false };
    let toastTimer = null;
    let confirmAction = null;

    function toast(text, kind) {
        const t = $('#toast');
        t.textContent = text;
        t.className = 'toast' + (kind ? ' ' + kind : '');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => t.classList.add('hidden'), 3200);
    }

    function action(name, payload) {
        return post('adminAction', { action: name, payload: payload || {} }).then((res) => {
            res = res || { ok: false, error: 'No response.' };
            if (Array.isArray(res.doors)) S.doors = res.doors;
            return res;
        });
    }

    /* ---------- list ---------- */

    function accessTags(door) {
        const a = door.access || {};
        const tags = [];
        Object.entries(a.jobs || {}).forEach(([k, g]) => tags.push(`${k} ${g}+`));
        Object.entries(a.jobTypes || {}).forEach(([k, g]) => tags.push(`type ${k} ${g}+`));
        Object.entries(a.gangs || {}).forEach(([k, g]) => tags.push(`gang ${k} ${g}+`));
        arr(a.citizenids).forEach((c) => tags.push(`cid ${c}`));
        arr(a.items).forEach((i) => tags.push(`item ${i}`));
        return tags;
    }

    function matches(door) {
        const f = S.filter;
        if (f === 'locked' && !door.locked) return false;
        if (f === 'unlocked' && door.locked) return false;
        if (f === 'keypad' && door.lockType !== 'keypad') return false;
        const q = S.search.trim().toLowerCase();
        if (!q) return true;
        const hay = [door.name, '#' + door.id, String(door.id), door.lockType, ...accessTags(door)].join(' ').toLowerCase();
        return hay.includes(q);
    }

    function renderStats() {
        const total = S.doors.length;
        const lockedCount = S.doors.filter((d) => d.locked).length;
        const keypads = S.doors.filter((d) => d.lockType === 'keypad').length;
        $('#admStats').innerHTML = `
            <div class="stat"><b>${total}</b><span>Doors</span></div>
            <div class="stat pink"><b>${lockedCount}</b><span>Locked</span></div>
            <div class="stat cyan"><b>${keypads}</b><span>Keypads</span></div>`;
    }

    function renderList() {
        renderStats();
        const list = $('#doorList');
        const doors = S.doors.filter(matches);
        if (S.doors.length === 0) {
            list.innerHTML = `
                <div class="empty">
                    <div class="empty-icon">${ICONS.door}</div>
                    <h3>No doors yet</h3>
                    <p>Create a door, aim at it in the world and choose who can open it. It goes live for everyone the moment you save.</p>
                    <button class="btn btn-primary" data-act="new">${ICONS.key} Create the first door</button>
                </div>`;
            return;
        }
        if (doors.length === 0) {
            list.innerHTML = `<div class="empty"><h3>Nothing matches</h3><p>Try another search or filter.</p></div>`;
            return;
        }
        list.innerHTML = doors.map((d) => {
            const tags = accessTags(d);
            const keypad = d.lockType === 'keypad';
            const parts = arr(d.parts).length;
            const extras = [];
            if (d.settings && d.settings.slides) extras.push('Sliding');
            if (d.settings && d.settings.garage) extras.push('Garage');
            if (d.settings && d.settings.autoLockSeconds > 0) extras.push(`Relock ${d.settings.autoLockSeconds}s`);
            return `
            <div class="door" data-id="${d.id}">
                <div class="door-icon ${keypad ? 'keypad' : ''}">${keypad ? ICONS.keypad : ICONS.key}</div>
                <div>
                    <div class="door-name">${esc(d.name)}</div>
                    <div class="door-meta">
                        <span>#${d.id}</span><span class="sep">&bull;</span>
                        <span>${keypad ? 'Keypad' : 'Standard'}</span><span class="sep">&bull;</span>
                        <span>${parts > 1 ? 'Double door' : 'Single door'}</span>
                        ${extras.map((x) => `<span class="sep">&bull;</span><span>${esc(x)}</span>`).join('')}
                    </div>
                </div>
                <div class="door-access">
                    ${tags.length ? tags.slice(0, 6).map((t) => `<span class="tag">${esc(t)}</span>`).join('') + (tags.length > 6 ? `<span class="tag none">+${tags.length - 6}</span>` : '') : `<span class="tag none">${keypad ? 'Code only' : 'Nobody has access'}</span>`}
                </div>
                <span class="pill ${d.locked ? 'locked' : 'unlocked'}">${d.locked ? 'Locked' : 'Unlocked'}</span>
                <div class="door-actions">
                    <button class="act cyan" data-act="teleport" title="Teleport to this door">${ICONS.pin}Go</button>
                    <button class="act pink" data-act="toggle" title="${d.locked ? 'Unlock' : 'Lock'} for everyone">${d.locked ? ICONS.unlock + 'Unlock' : ICONS.lock + 'Lock'}</button>
                    <button class="act" data-act="edit" title="Edit">${ICONS.edit}Edit</button>
                    <button class="act red" data-act="delete" title="Delete">${ICONS.trash}</button>
                </div>
            </div>`;
        }).join('');
    }

    $('#doorList').addEventListener('click', (e) => {
        const btn = e.target.closest('[data-act]');
        if (!btn || S.busy) return;
        const act = btn.dataset.act;
        if (act === 'new') return openEditor(null);
        const row = btn.closest('.door');
        const id = row && Number(row.dataset.id);
        const door = S.doors.find((d) => d.id === id);
        if (!door) return;
        if (act === 'edit') return openEditor(door);
        if (act === 'delete') {
            return askConfirm(`Delete "${door.name}"?`, 'The door unlocks and is removed for every player right away. This cannot be undone.', () => {
                action('delete', { id }).then((res) => {
                    if (res.ok) { renderList(); toast(`Deleted "${door.name}"`, 'good'); } else toast(res.error || 'Delete failed', 'bad');
                });
            });
        }
        S.busy = true;
        action(act, { id }).then((res) => {
            S.busy = false;
            if (!res.ok) return toast(res.error || 'Action failed', 'bad');
            if (act === 'toggle') {
                renderList();
                const now = S.doors.find((d) => d.id === id);
                toast(`${door.name} ${now && now.locked ? 'locked' : 'unlocked'}`, 'good');
            } else if (act === 'teleport') {
                toast(`Teleported to ${door.name}`, 'good');
            }
        });
    });

    $('#search').addEventListener('input', (e) => { S.search = e.target.value; renderList(); });
    $('#filter').addEventListener('click', (e) => {
        const btn = e.target.closest('button');
        if (!btn) return;
        S.filter = btn.dataset.filter;
        $$('#filter button').forEach((b) => b.classList.toggle('on', b === btn));
        renderList();
    });
    $('#btnNew').addEventListener('click', () => openEditor(null));

    /* ---------- confirm ---------- */

    function askConfirm(title, text, fn) {
        $('#confirmTitle').textContent = title;
        $('#confirmText').textContent = text;
        confirmAction = fn;
        $('#confirm').classList.remove('hidden');
    }
    function closeConfirm() { confirmAction = null; $('#confirm').classList.add('hidden'); }
    $('#confirmNo').addEventListener('click', closeConfirm);
    $('#confirmYes').addEventListener('click', () => { const fn = confirmAction; closeConfirm(); if (fn) fn(); });

    /* ---------- editor ---------- */

    function rowsFrom(map) {
        return Object.entries(map || {}).map(([name, grade]) => ({ name, grade: Number(grade) || 0 }));
    }

    function newDraft(door) {
        if (!door) {
            return {
                id: null, name: '', lockType: 'standard', code: '', hasCode: false, parts: [],
                access: { jobs: [], jobTypes: [], gangs: [], citizenids: [], items: [], bypass: false },
                settings: { maxDistance: 2, autoLockSeconds: 0, slides: false, garage: false, onDutyOnly: false, alertJob: '' },
                touchedRelock: false,
            };
        }
        const a = door.access || {};
        const s = door.settings || {};
        return {
            id: door.id, name: door.name, lockType: door.lockType, code: '', hasCode: !!door.hasCode,
            parts: arr(door.parts).map((p) => ({ ...p })),
            access: {
                jobs: rowsFrom(a.jobs), jobTypes: rowsFrom(a.jobTypes), gangs: rowsFrom(a.gangs),
                citizenids: arr(a.citizenids).slice(), items: arr(a.items).slice(), bypass: !!a.bypass,
            },
            settings: {
                maxDistance: s.maxDistance || 2, autoLockSeconds: s.autoLockSeconds || 0, slides: !!s.slides, garage: !!s.garage,
                onDutyOnly: !!s.onDutyOnly, alertJob: s.alertJob || '',
            },
            touchedRelock: true,
        };
    }

    function setView(name) {
        $('#viewList').classList.toggle('hidden', name !== 'list');
        $('#viewEdit').classList.toggle('hidden', name !== 'edit');
    }

    function setType(type) {
        S.draft.lockType = type;
        root.dataset.type = type;
        $$('#fType button').forEach((b) => b.classList.toggle('on', b.dataset.type === type));
        // keypad doors relock by default; respect a value the admin already typed
        if (type === 'keypad' && !S.draft.touchedRelock && S.draft.settings.autoLockSeconds === 0) {
            S.draft.settings.autoLockSeconds = 10;
            $('#fRelock').value = 10;
        } else if (type === 'standard' && !S.draft.touchedRelock) {
            S.draft.settings.autoLockSeconds = 0;
            $('#fRelock').value = 0;
        }
        updateCodeHint();
    }

    function updateCodeHint() {
        const d = S.draft;
        $('#codeHint').textContent = d.hasCode ? 'leave blank to keep the current code' : '3-8 digits';
        $('#fCode').placeholder = d.hasCode ? '•••• (unchanged)' : 'e.g. 4512';
    }

    function fmtModel(m) {
        const n = Number(m) >>> 0;
        return '0x' + n.toString(16).toUpperCase().padStart(8, '0');
    }

    function renderParts() {
        const parts = S.draft.parts;
        const box = $('#fParts');
        if (!parts.length) {
            box.innerHTML = '<div class="parts-empty">No door selected yet. Use the button below and aim at the door.</div>';
        } else {
            box.innerHTML = parts.map((p, i) => `
                <div class="part">
                    <div class="part-n">${i + 1}</div>
                    <div class="part-info">
                        <b>${parts.length > 1 ? (i === 0 ? 'Left / first leaf' : 'Right / second leaf') : 'Single door'}</b>
                        <span>${fmtModel(p.model)} &nbsp; ${Number(p.x).toFixed(2)}, ${Number(p.y).toFixed(2)}, ${Number(p.z).toFixed(2)}</span>
                    </div>
                </div>`).join('');
        }
        $('#btnPick').lastChild.textContent = parts.length ? ' Select again' : ' Select door in world';
    }

    const GRADED = { jobs: 'dlJobs', jobTypes: 'dlJobTypes', gangs: 'dlGangs' };
    const PLACEHOLDER = { jobs: 'job name, e.g. lspd', jobTypes: 'job type, e.g. leo', gangs: 'gang name, e.g. ballas' };

    function renderGraded(kind) {
        const box = $(`[data-acc="${kind}"] .acc-rows`);
        box.innerHTML = S.draft.access[kind].map((r, i) => `
            <div class="acc-row" data-i="${i}">
                <input type="text" list="${GRADED[kind]}" value="${esc(r.name)}" data-f="name" maxlength="50" placeholder="${PLACEHOLDER[kind]}" autocomplete="off" spellcheck="false">
                <label class="grade"><input type="number" min="0" max="50" step="1" value="${Number(r.grade) || 0}" data-f="grade"></label>
                <button class="icon-btn" data-remove title="Remove">${ICONS.x}</button>
            </div>`).join('');
    }

    function renderChips(kind) {
        const box = $(`[data-chips="${kind}"] .chips`);
        $$('.chip', box).forEach((c) => c.remove());
        const input = $('input', box);
        S.draft.access[kind].forEach((v, i) => {
            const chip = document.createElement('span');
            chip.className = 'chip';
            chip.innerHTML = `${esc(v)}<button data-i="${i}" title="Remove">${ICONS.x}</button>`;
            box.insertBefore(chip, input);
        });
    }

    Object.keys(GRADED).forEach((kind) => {
        const acc = $(`[data-acc="${kind}"]`);
        $(`[data-add="${kind}"]`).addEventListener('click', () => {
            S.draft.access[kind].push({ name: '', grade: 0 });
            renderGraded(kind);
            const inputs = $$('.acc-row input[data-f="name"]', acc);
            if (inputs.length) inputs[inputs.length - 1].focus();
        });
        acc.addEventListener('input', (e) => {
            const row = e.target.closest('.acc-row');
            if (!row) return;
            const r = S.draft.access[kind][Number(row.dataset.i)];
            if (!r) return;
            e.target.classList.remove('err');
            if (e.target.dataset.f === 'name') r.name = e.target.value;
            else r.grade = e.target.value === '' ? 0 : Number(e.target.value);
        });
        acc.addEventListener('click', (e) => {
            const btn = e.target.closest('[data-remove]');
            if (!btn) return;
            S.draft.access[kind].splice(Number(btn.closest('.acc-row').dataset.i), 1);
            renderGraded(kind);
        });
    });

    ['citizenids', 'items'].forEach((kind) => {
        const box = $(`[data-chips="${kind}"] .chips`);
        const input = $('input', box);
        const add = () => {
            const v = input.value.trim();
            if (!v) return;
            const clean = kind === 'citizenids' ? v.toUpperCase() : v.toLowerCase();
            const ok = kind === 'citizenids' ? /^[A-Za-z0-9]{1,20}$/.test(clean) : /^[A-Za-z0-9_-]{1,50}$/.test(clean);
            if (!ok) return toast(kind === 'citizenids' ? 'Citizen IDs are letters and digits only' : 'Item names are letters, digits, _ and -', 'bad');
            if (!S.draft.access[kind].includes(clean)) S.draft.access[kind].push(clean);
            input.value = '';
            renderChips(kind);
        };
        input.addEventListener('keydown', (e) => {
            if (e.key === 'Enter' || e.key === ',') { e.preventDefault(); add(); }
            else if (e.key === 'Backspace' && !input.value && S.draft.access[kind].length) {
                S.draft.access[kind].pop();
                renderChips(kind);
            }
        });
        input.addEventListener('blur', add);
        box.addEventListener('click', (e) => {
            const btn = e.target.closest('.chip button');
            if (btn) {
                S.draft.access[kind].splice(Number(btn.dataset.i), 1);
                renderChips(kind);
            } else input.focus();
        });
    });

    function openEditor(door) {
        S.draft = newDraft(door);
        const d = S.draft;
        $('#editTitle').textContent = door ? `Edit door #${door.id}` : 'New door';
        $('#fName').value = d.name;
        $('#fCode').value = '';
        $('#fDist').value = d.settings.maxDistance;
        $('#fRelock').value = d.settings.autoLockSeconds;
        $('#fSlides').checked = d.settings.slides;
        $('#fGarage').checked = d.settings.garage;
        $('#fDuty').checked = d.settings.onDutyOnly;
        $('#fAlert').value = d.settings.alertJob;
        $('#fBypass').checked = d.access.bypass;
        $$('.err', root).forEach((el) => el.classList.remove('err'));
        setFormMsg('');
        setType(d.lockType);
        renderParts();
        Object.keys(GRADED).forEach(renderGraded);
        renderChips('citizenids');
        renderChips('items');
        $$('.chips input', root).forEach((i) => { i.value = ''; });
        setView('edit');
        $$('.edit-col, .card-grow', root).forEach((el) => { el.scrollTop = 0; });
        if (!door) $('#fName').focus();
    }

    function closeEditor() {
        S.draft = null;
        setView('list');
        renderList();
    }

    function setFormMsg(text, kind) {
        const m = $('#formMsg');
        m.textContent = text;
        m.className = 'form-msg' + (kind ? ' ' + kind : '');
    }

    $('#fType').addEventListener('click', (e) => {
        const btn = e.target.closest('button');
        if (btn && S.draft) setType(btn.dataset.type);
    });
    $('#fName').addEventListener('input', (e) => { S.draft.name = e.target.value; e.target.classList.remove('err'); });
    $('#fCode').addEventListener('input', (e) => {
        e.target.value = e.target.value.replace(/\D/g, '').slice(0, 8);
        S.draft.code = e.target.value;
        e.target.classList.remove('err');
    });
    $('#fDist').addEventListener('input', (e) => { S.draft.settings.maxDistance = Number(e.target.value); e.target.classList.remove('err'); });
    $('#fRelock').addEventListener('input', (e) => { S.draft.settings.autoLockSeconds = Number(e.target.value); S.draft.touchedRelock = true; e.target.classList.remove('err'); });
    $('#fSlides').addEventListener('change', (e) => { S.draft.settings.slides = e.target.checked; });
    $('#fGarage').addEventListener('change', (e) => { S.draft.settings.garage = e.target.checked; });
    $('#fDuty').addEventListener('change', (e) => { S.draft.settings.onDutyOnly = e.target.checked; });
    $('#fAlert').addEventListener('input', (e) => { S.draft.settings.alertJob = e.target.value; });
    $('#fBypass').addEventListener('change', (e) => { S.draft.access.bypass = e.target.checked; });

    $('#btnBack').addEventListener('click', closeEditor);
    $('#btnCancel').addEventListener('click', closeEditor);
    $('#btnPick').addEventListener('click', () => {
        if (!S.draft) return;
        post('adminPick');
    });

    function fail(el, text) {
        if (el) { el.classList.add('err'); el.focus(); }
        setFormMsg(text, 'bad');
        return false;
    }

    function validate() {
        const d = S.draft;
        $$('.err', root).forEach((el) => el.classList.remove('err'));
        d.name = d.name.trim();
        if (!d.name) return fail($('#fName'), 'Give the door a name.');
        if (!d.parts.length) return fail(null, 'Select the door in the world first.');
        if (d.lockType === 'keypad') {
            if (d.code && (d.code.length < 3 || d.code.length > 8)) return fail($('#fCode'), 'The code must be 3-8 digits.');
            if (!d.code && !d.hasCode) return fail($('#fCode'), 'Keypad doors need a code.');
        }
        const dist = d.settings.maxDistance;
        if (!(dist >= 1 && dist <= 15)) return fail($('#fDist'), 'Max distance must be 1-15 m.');
        const relock = d.settings.autoLockSeconds;
        if (!(Number.isInteger(relock) && relock >= 0 && relock <= 3600)) return fail($('#fRelock'), 'Auto relock must be 0-3600 whole seconds.');
        for (const kind of Object.keys(GRADED)) {
            const rows = $$(`[data-acc="${kind}"] .acc-row`);
            for (let i = 0; i < d.access[kind].length; i++) {
                const r = d.access[kind][i];
                r.name = r.name.trim().toLowerCase();
                if (!r.name) continue;
                if (!/^[a-z0-9_-]{1,50}$/.test(r.name)) return fail(rows[i] && $('input[data-f="name"]', rows[i]), `"${r.name}" is not a valid name.`);
                if (!(Number.isInteger(r.grade) && r.grade >= 0 && r.grade <= 50)) return fail(rows[i] && $('input[data-f="grade"]', rows[i]), 'Grades are whole numbers 0-50.');
            }
        }
        return true;
    }

    $('#btnSave').addEventListener('click', () => {
        if (!S.draft || S.busy || !validate()) return;
        const d = S.draft;
        const graded = (kind) => d.access[kind].filter((r) => r.name).map((r) => ({ name: r.name, grade: r.grade }));
        const payload = {
            id: d.id, name: d.name, lockType: d.lockType, code: d.lockType === 'keypad' ? d.code : '',
            parts: d.parts,
            access: {
                jobs: graded('jobs'), jobTypes: graded('jobTypes'), gangs: graded('gangs'),
                citizenids: d.access.citizenids, items: d.access.items, bypass: d.lockType === 'keypad' && d.access.bypass,
            },
            settings: {
                maxDistance: d.settings.maxDistance, autoLockSeconds: d.settings.autoLockSeconds, slides: d.settings.slides,
                garage: d.settings.garage, onDutyOnly: d.settings.onDutyOnly, alertJob: d.lockType === 'keypad' ? d.settings.alertJob.trim() : '',
            },
        };
        S.busy = true;
        $('#btnSave').disabled = true;
        setFormMsg('Saving...');
        action('save', payload).then((res) => {
            S.busy = false;
            $('#btnSave').disabled = false;
            if (!res.ok) return setFormMsg(res.error || 'Save failed.', 'bad');
            toast(`Saved "${d.name}". Live for everyone now.`, 'good');
            closeEditor();
        });
    });

    /* ---------- open / close ---------- */

    function fillDatalists() {
        $('#dlJobs').innerHTML = S.jobs.map((j) => `<option value="${esc(j.name)}">${esc(j.label)}</option>`).join('');
        $('#dlGangs').innerHTML = S.gangs.map((g) => `<option value="${esc(g.name)}">${esc(g.label)}</option>`).join('');
        $('#dlJobTypes').innerHTML = S.jobTypes.map((t) => `<option value="${esc(t)}"></option>`).join('');
    }

    function show(data) {
        data = data || {};
        S.doors = Array.isArray(data.doors) ? data.doors : [];
        S.jobs = Array.isArray(data.jobs) ? data.jobs : [];
        S.gangs = Array.isArray(data.gangs) ? data.gangs : [];
        S.jobTypes = Array.isArray(data.jobTypes) ? data.jobTypes : [];
        S.busy = false;
        S.open = true;
        fillDatalists();
        closeConfirm();
        S.draft = null;
        setView('list');
        renderList();
        root.classList.remove('hidden');
    }

    function hide() {
        S.open = false;
        S.busy = false;
        closeConfirm();
        root.classList.add('hidden');
    }

    function close() {
        if (!S.open) return;
        hide();
        post('adminClose');
    }

    $('#admClose').addEventListener('click', close);

    function picked(parts) {
        root.classList.remove('hidden');
        if (!S.draft) return;
        if (Array.isArray(parts) && parts.length) {
            S.draft.parts = parts.slice(0, 2);
            renderParts();
            setFormMsg(parts.length > 1 ? 'Double door selected.' : 'Door selected.', 'good');
        } else {
            setFormMsg('Selection cancelled.');
        }
    }

    // live updates while the panel is open (another admin, a heist export, a relock)
    function updateDoors(doors) {
        if (!Array.isArray(doors)) return;
        S.doors = doors;
        if (!S.draft) renderList(); else renderStats();
    }
    function updateState(id, locked) {
        const d = S.doors.find((x) => x.id === id);
        if (!d) return;
        d.locked = !!locked;
        if (!S.draft) renderList(); else renderStats();
    }

    function onKey(e) {
        if (!S.open || root.classList.contains('hidden')) return false;
        if (e.key !== 'Escape') return false;
        e.preventDefault();
        if (!$('#confirm').classList.contains('hidden')) closeConfirm();
        else close();
        return true;
    }

    return { show, hide, picked, updateDoors, updateState, onKey, toast };
})();

/* ------------------------------------------------------------------ messages */

window.addEventListener('message', (event) => {
    const m = event.data || {};
    switch (m.action) {
        case 'openKeypad': Keypad.show(m.name); break;
        case 'closeKeypad': Keypad.hide(); break;
        case 'openAdmin': Admin.show(m.data); break;
        case 'closeAdmin': Admin.hide(); break;
        case 'hideAdmin': $('#admin').classList.add('hidden'); break;
        case 'picked': Admin.picked(m.parts); break;
        case 'adminDoors': Admin.updateDoors(m.doors); break;
        case 'adminState': Admin.updateState(m.id, m.locked); break;
        default: break;
    }
});

document.addEventListener('keydown', (e) => {
    if (Keypad.onKey(e)) return;
    Admin.onKey(e);
});

(() => {
'use strict';

const RES = 'qb-multicharacter';
const $ = (id) => document.getElementById(id);
const post = (name, body) => fetch(`https://${RES}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(body || {}),
}).catch(() => {});

const NATIONS = ['American', 'British', 'Canadian', 'Mexican', 'Puerto Rican', 'Cuban', 'Colombian', 'Brazilian', 'Argentinian', 'Dominican',
    'Jamaican', 'Haitian', 'Italian', 'Irish', 'Scottish', 'French', 'German', 'Spanish', 'Portuguese', 'Dutch', 'Swedish', 'Norwegian',
    'Polish', 'Russian', 'Ukrainian', 'Greek', 'Turkish', 'Albanian', 'Serbian', 'Croatian', 'Nigerian', 'Ghanaian', 'Kenyan', 'South African',
    'Egyptian', 'Moroccan', 'Lebanese', 'Israeli', 'Saudi', 'Iranian', 'Indian', 'Pakistani', 'Chinese', 'Japanese', 'Korean', 'Vietnamese',
    'Filipino', 'Thai', 'Australian', 'New Zealander', 'Samoan'];

const FIRST_M = ['James', 'Marcus', 'Tony', 'Nolan', 'Dante', 'Elias', 'Mateo', 'Jordan', 'Vince', 'Rafael', 'Caleb', 'Declan'];
const FIRST_F = ['Maya', 'Sofia', 'Aaliyah', 'Chloe', 'Isabella', 'Camila', 'Nina', 'Tessa', 'Gianna', 'Lena', 'Harper', 'Zoe'];
const LAST = ['Rivera', 'Bennett', 'Castillo', 'Hayes', 'Moretti', 'Brooks', 'Delgado', 'Sinclair', 'Navarro', 'Whitaker', 'Okafor', 'Vasquez'];

const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

const state = {
    cfg: { serverName: 'Vice Beach Roleplay', discord: '', slots: 5, minAge: 18, maxAge: 90, backstoryMax: 300 },
    chars: {},        // slot (cid) -> character
    selected: null,   // slot number
    mode: 'info',     // 'info' | 'create'
    gender: 0,
    busy: false,
    faces: {},        // citizenid -> face picture url (sent by the game)
};

/* ------------------------------------------------------------------ helpers */

const esc = (s) => String(s == null ? '' : s);
const money = (n) => '$' + (Math.round(Number(n) || 0)).toLocaleString('en-US');
function setFace(node, c) {
    const url = c && state.faces[c.citizenid];
    node.classList.toggle('face', !!url);
    node.style.backgroundImage = url ? 'url("' + url + '")' : '';
}
const initials = (c) => ((c.charinfo.firstname || '?')[0] + (c.charinfo.lastname || '')[0]).toUpperCase();

function ageOf(birth) {
    const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(birth || '');
    if (!m) return null;
    const now = new Date();
    let age = now.getFullYear() - Number(m[1]);
    if (now.getMonth() + 1 < Number(m[2]) || (now.getMonth() + 1 === Number(m[2]) && now.getDate() < Number(m[3]))) age--;
    return age;
}

function ago(ts) {
    if (!ts) return 'Never';
    const t = Date.parse(String(ts).replace(' ', 'T'));
    if (!t || isNaN(t)) return String(ts).slice(0, 10);
    const d = Math.floor((Date.now() - t) / 86400000);
    if (d <= 0) return 'Today';
    if (d === 1) return 'Yesterday';
    if (d < 30) return d + ' days ago';
    return new Date(t).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });
}

function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
}

/* ------------------------------------------------------------------ slot list */

function renderSlots() {
    const list = $('slotList');
    list.textContent = '';
    let used = 0;
    for (let i = 1; i <= state.cfg.slots; i++) {
        const c = state.chars[i];
        const b = el('button', 'slot' + (c ? '' : ' vacant') + (state.selected === i ? ' sel' : ''));
        b.type = 'button';
        b.setAttribute('role', 'option');
        b.setAttribute('aria-selected', state.selected === i ? 'true' : 'false');
        b.dataset.slot = String(i);
        const ico = el('div', 'slot-ico', c ? initials(c) : '+');
        if (c) setFace(ico, c);
        const body = el('div', 'slot-body');
        if (c) {
            used++;
            body.appendChild(el('span', 'slot-name', `${c.charinfo.firstname} ${c.charinfo.lastname}`));
            body.appendChild(el('span', 'slot-meta', `${(c.job && c.job.label) || 'Unemployed'} · ${ago(c.last_updated)}`));
        } else {
            body.appendChild(el('span', 'slot-name', 'Empty slot'));
            body.appendChild(el('span', 'slot-meta', 'Create a new character'));
        }
        b.append(ico, body, el('span', 'slot-num', 'SLOT ' + i));
        b.addEventListener('click', () => selectSlot(i));
        list.appendChild(b);
    }
    $('slotSummary').textContent = `${used} / ${state.cfg.slots} characters`;
}

function selectSlot(i, silent) {
    if (state.busy) return;
    state.selected = i;
    state.mode = 'info';
    renderSlots();
    renderSide();
    if (!silent) previewSlot();
}

function previewSlot() {
    const c = state.chars[state.selected];
    if (c) post('cDataPed', { cData: c });
    else post('cDataPed', { gender: 0 });
}

/* ------------------------------------------------------------------ info panel */

function fact(parent, label, value, wide) {
    const f = el('div', 'fact' + (wide ? ' wide' : ''));
    f.append(el('dt', null, label), el('dd', null, value));
    parent.appendChild(f);
}

function chip(parent, text, cls) {
    parent.appendChild(el('span', 'chip ' + (cls || ''), text));
}

function renderSide() {
    const create = state.mode === 'create';
    $('viewCreate').hidden = !create;
    $('viewInfo').hidden = create;
    if (create) return;

    const c = state.chars[state.selected];
    $('infoEmpty').hidden = !!c;
    $('infoFull').hidden = !c;
    if (!c) return;

    const ci = c.charinfo || {};
    $('heroAvatar').textContent = initials(c);
    setFace($('heroAvatar'), c);
    $('heroName').textContent = `${esc(ci.firstname)} ${esc(ci.lastname)}`;
    const chips = $('heroChips');
    chips.textContent = '';
    const job = c.job || {};
    chip(chips, job.label ? `${job.label}${job.grade && job.grade.name ? ' · ' + job.grade.name : ''}` : 'Unemployed', 'cyan');
    if (c.gang && c.gang.name && c.gang.name !== 'none') chip(chips, c.gang.label || c.gang.name, 'pink');
    if (job.onduty) chip(chips, 'On duty', '');

    $('mCash').textContent = money(c.money && c.money.cash);
    $('mBank').textContent = money(c.money && c.money.bank);

    const f = $('facts');
    f.textContent = '';
    const age = ageOf(ci.birthdate);
    fact(f, 'Date of birth', esc(ci.birthdate) || 'Unknown');
    fact(f, 'Age', age == null ? 'Unknown' : age + ' years');
    fact(f, 'Gender', ci.gender == 1 || ci.gender === 'Female' || ci.gender === 'woman' ? 'Female' : 'Male');
    fact(f, 'Nationality', esc(ci.nationality) || 'Unknown');
    fact(f, 'Phone', esc(ci.phone) || '-');
    fact(f, 'Last played', ago(c.last_updated));
    fact(f, 'Bank account', esc(ci.account) || '-', true);
    fact(f, 'Citizen ID', esc(c.citizenid), true);

    const story = $('story');
    if (ci.backstory && String(ci.backstory).trim()) {
        story.hidden = false;
        story.textContent = '“' + String(ci.backstory).trim() + '”';
    } else {
        story.hidden = true;
    }
}

/* ------------------------------------------------------------------ create form */

function fillDateSelects() {
    const m = $('fMonth'), d = $('fDay'), y = $('fYear');
    if (m.options.length) return;
    MONTHS.forEach((name, i) => m.add(new Option(name, String(i + 1).padStart(2, '0'))));
    for (let i = 1; i <= 31; i++) d.add(new Option(String(i), String(i).padStart(2, '0')));
    const now = new Date().getFullYear();
    for (let yr = now - state.cfg.minAge; yr >= now - state.cfg.maxAge; yr--) y.add(new Option(String(yr), String(yr)));
    m.value = '06'; d.value = '15'; y.selectedIndex = Math.min(12, y.options.length - 1);
    [m, d, y].forEach((s) => s.addEventListener('change', updateAge));
    const dl = $('nations');
    NATIONS.forEach((n) => dl.appendChild(new Option(n)));
}

function updateAge() {
    const date = `${$('fYear').value}-${$('fMonth').value}-${$('fDay').value}`;
    const age = ageOf(date);
    const note = $('ageNote');
    if (age == null) { note.textContent = ''; return; }
    note.textContent = `Your character is ${age} years old.`;
    note.className = 'note good';
}

function startCreate() {
    if (state.busy || state.selected == null || state.chars[state.selected]) return;
    state.mode = 'create';
    fillDateSelects();
    $('createSlotLabel').textContent = 'Slot ' + state.selected;
    $('storyMax').textContent = String(state.cfg.backstoryMax);
    $('fStory').maxLength = state.cfg.backstoryMax;
    ['fFirst', 'fLast', 'fNation', 'fStory'].forEach((id) => { $(id).value = ''; $(id).classList.remove('bad'); });
    $('storyCount').textContent = '0';
    showError('');
    setGender(0);
    updateAge();
    renderSide();
    setTimeout(() => $('fFirst').focus(), 60);
}

function setGender(g) {
    state.gender = g;
    document.querySelectorAll('#genderSeg .seg-btn').forEach((b) => {
        const on = Number(b.dataset.gender) === g;
        b.classList.toggle('on', on);
        b.setAttribute('aria-checked', on ? 'true' : 'false');
    });
    post('cDataPed', { gender: g });
}

function showError(msg) {
    const e = $('createError');
    e.hidden = !msg;
    e.textContent = msg || '';
}

const NAME_RE = /^[A-Za-zÀ-ɏ'\-]{2,20}$/;

function validate() {
    const first = $('fFirst').value.trim();
    const last = $('fLast').value.trim();
    const nation = $('fNation').value.trim();
    ['fFirst', 'fLast', 'fNation'].forEach((id) => $(id).classList.remove('bad'));
    if (!NAME_RE.test(first)) { $('fFirst').classList.add('bad'); return 'First name: letters only, 2 to 20 characters, no spaces.'; }
    if (!NAME_RE.test(last)) { $('fLast').classList.add('bad'); return 'Last name: letters only, 2 to 20 characters, no spaces.'; }
    if (nation.length < 2 || !/^[A-Za-zÀ-ɏ'\- ]+$/.test(nation)) { $('fNation').classList.add('bad'); return 'Pick or type a nationality.'; }
    return null;
}

function submitCreate() {
    if (state.busy) return;
    const err = validate();
    if (err) return showError(err);
    showError('');
    state.busy = true;
    $('btnConfirm').disabled = true;
    $('btnConfirm').textContent = 'Creating...';
    post('createNewCharacter', {
        firstname: $('fFirst').value.trim(),
        lastname: $('fLast').value.trim(),
        nationality: $('fNation').value.trim(),
        birthdate: `${$('fYear').value}-${$('fMonth').value}-${$('fDay').value}`,
        gender: state.gender,
        backstory: $('fStory').value.trim(),
        cid: state.selected,
    });
    $('app').hidden = true;
}

function randomName() {
    const pool = state.gender === 1 ? FIRST_F : FIRST_M;
    $('fFirst').value = pool[Math.floor(Math.random() * pool.length)];
    $('fLast').value = LAST[Math.floor(Math.random() * LAST.length)];
    $('fFirst').classList.remove('bad');
    $('fLast').classList.remove('bad');
}

/* ------------------------------------------------------------------ delete */

function openDelete() {
    const c = state.chars[state.selected];
    if (!c || state.busy) return;
    $('dlgText').textContent = `${c.charinfo.firstname} ${c.charinfo.lastname}, their money, vehicles, properties and items will be removed permanently.`;
    $('dlgInput').value = '';
    $('dlgOk').disabled = true;
    $('modal').hidden = false;
    setTimeout(() => $('dlgInput').focus(), 60);
}

function closeDelete() { $('modal').hidden = true; }

function confirmDelete() {
    const c = state.chars[state.selected];
    if (!c || $('dlgInput').value.trim().toUpperCase() !== 'DELETE') return;
    closeDelete();
    post('removeCharacter', { citizenid: c.citizenid });
    delete state.chars[state.selected];
    state.mode = 'info';
    renderSlots();
    renderSide();
    setTimeout(() => post('setupCharacters'), 700);
}

/* ------------------------------------------------------------------ play */

function play() {
    const c = state.chars[state.selected];
    if (!c || state.busy) return;
    state.busy = true;
    $('btnPlay').disabled = true;
    $('btnPlay').textContent = 'Loading...';
    post('selectCharacter', { cData: c });
    setTimeout(() => { $('app').hidden = true; }, 600);
}

/* ------------------------------------------------------------------ open / close */

const LOADING_STEPS = ['Retrieving your characters', 'Checking your account', 'Preparing the city'];

function openUi(cfg) {
    if (cfg) Object.assign(state.cfg, cfg);
    state.busy = false;
    state.mode = 'info';
    state.selected = null;
    state.chars = {};
    state.faces = {};
    $('serverName').textContent = state.cfg.serverName;
    const dc = $('discordChip');
    dc.hidden = !state.cfg.discord;
    dc.textContent = state.cfg.discord || '';
    $('btnPlay').disabled = false;
    $('btnPlay').textContent = 'Play';
    $('btnConfirm').disabled = false;
    $('btnConfirm').textContent = 'Create';
    $('app').hidden = false;
    $('main').hidden = true;
    $('foot').hidden = true;
    $('loading').hidden = false;
    $('modal').hidden = true;

    let step = 0;
    $('loadingText').textContent = LOADING_STEPS[0];
    const timer = setInterval(() => {
        step = Math.min(step + 1, LOADING_STEPS.length - 1);
        $('loadingText').textContent = LOADING_STEPS[step];
    }, 700);
    openUi.timer = timer;
    setTimeout(() => post('setupCharacters'), 400);
}

function onCharacters(list) {
    clearInterval(openUi.timer);
    const first = !$('loading').hidden;
    state.chars = {};
    (list || []).forEach((c) => { if (c && c.cid) state.chars[c.cid] = c; });
    renderSlots();
    $('loading').hidden = true;
    $('main').hidden = false;
    $('foot').hidden = false;
    if (first || state.selected == null) {
        const firstUsed = Object.keys(state.chars).map(Number).sort((a, b) => a - b)[0];
        const firstFree = (() => { for (let i = 1; i <= state.cfg.slots; i++) if (!state.chars[i]) return i; return 1; })();
        selectSlot(firstUsed || firstFree);
    } else {
        renderSlots();
        renderSide();
        if (!state.chars[state.selected]) previewSlot();
    }
    post('removeBlur');
}

window.addEventListener('message', (ev) => {
    const d = ev.data || {};
    if (d.action === 'ui') {
        if (d.toggle) openUi(d.config);
        else { $('app').hidden = true; clearInterval(openUi.timer); }
    } else if (d.action === 'headshot') {
        state.faces[d.citizenid] = d.url;
        renderSlots();
        if (state.mode === 'info') renderSide();
    } else if (d.action === 'headshotGone') {
        delete state.faces[d.citizenid];
        renderSlots();
        if (state.mode === 'info') renderSide();
    } else if (d.action === 'setupCharacters') {
        onCharacters(d.characters);
    } else if (d.action === 'createRejected') {
        state.busy = false;
        $('app').hidden = false;
        $('btnConfirm').disabled = false;
        $('btnConfirm').textContent = 'Create';
        state.mode = 'create';
        renderSide();
        showError(d.reason || 'That character could not be created.');
    }
});

/* ------------------------------------------------------------------ wiring */

$('btnCreate').addEventListener('click', startCreate);
$('btnBack').addEventListener('click', () => { state.mode = 'info'; renderSide(); previewSlot(); });
$('btnConfirm').addEventListener('click', submitCreate);
$('btnRandom').addEventListener('click', randomName);
$('btnPlay').addEventListener('click', play);
$('btnDelete').addEventListener('click', openDelete);
$('btnQuit').addEventListener('click', () => { post('closeUI'); post('disconnectButton'); });
$('dlgCancel').addEventListener('click', closeDelete);
$('dlgOk').addEventListener('click', confirmDelete);
$('dlgInput').addEventListener('input', () => { $('dlgOk').disabled = $('dlgInput').value.trim().toUpperCase() !== 'DELETE'; });
$('fStory').addEventListener('input', () => { $('storyCount').textContent = String($('fStory').value.length); });
document.querySelectorAll('#genderSeg .seg-btn').forEach((b) => b.addEventListener('click', () => setGender(Number(b.dataset.gender))));
['fFirst', 'fLast', 'fNation'].forEach((id) => $(id).addEventListener('input', () => $(id).classList.remove('bad')));

// turn the character: drag on the empty scene, or A / D / arrow keys when no field is focused
let dragging = false, lastX = 0;
const stage = $('stage');
stage.addEventListener('mousedown', (e) => { dragging = true; lastX = e.clientX; stage.classList.add('dragging'); });
window.addEventListener('mouseup', () => { dragging = false; stage.classList.remove('dragging'); });
window.addEventListener('mousemove', (e) => {
    if (!dragging) return;
    const dx = e.clientX - lastX;
    lastX = e.clientX;
    if (dx) post('rotatePed', { delta: dx * 0.6 });
});
window.addEventListener('keydown', (e) => {
    const t = e.target && e.target.tagName;
    if (t === 'INPUT' || t === 'TEXTAREA' || t === 'SELECT') {
        if (e.key === 'Enter' && state.mode === 'create' && t !== 'TEXTAREA') submitCreate();
        return;
    }
    if (e.key === 'a' || e.key === 'A' || e.key === 'ArrowLeft') post('rotatePed', { delta: -14 });
    else if (e.key === 'd' || e.key === 'D' || e.key === 'ArrowRight') post('rotatePed', { delta: 14 });
    else if (e.key === 'Escape' && !$('modal').hidden) closeDelete();
    else if (e.key === 'Enter' && state.mode === 'info' && state.chars[state.selected] && $('modal').hidden) play();
});

})();

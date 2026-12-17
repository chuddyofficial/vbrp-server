/* ════════════════════════════════════════════════════════════
   APEX WEAPON LAB · panels.js
   Feature panels: flags, attachments, AI assistant, recoil
   designer, testing range / target manager, presets, XML.
   ════════════════════════════════════════════════════════════ */

'use strict';

const Panels = {};

/* ════════════════════════════════════════════════════════════
   FLAGS
   ════════════════════════════════════════════════════════════ */

let flagInputs = {};   // flag name → checkbox

/* an imported .meta carries the weapon's REAL flag string; class
   defaults only stand in when nothing better is known */
function flagsBaseline() {
    const w = App.weapon;
    if (!w) return '';
    const imp = App.imported[w.name];
    if (imp && typeof imp.flags === 'string') return imp.flags;
    return w.flagDefaults || '';
}

Panels.flagsString = () => {
    const w = App.weapon;
    if (!w) return '';
    if (App.flags[w.name] != null) return App.flags[w.name];
    return flagsBaseline();
};

function flagsRecompute() {
    const w = App.weapon;
    if (!w) return;
    const parts = [];
    for (const name of Object.keys(flagInputs)) {
        if (flagInputs[name].checked) parts.push(name);
    }
    const custom = $('#flags-custom').value.trim();
    if (custom) parts.push(...custom.split(/\s+/));
    App.flags[w.name] = parts.join(' ');
    $('#flags-result').textContent = App.flags[w.name];
    App.refreshBadges();
    Panels.xmlRefresh();
}

function buildFlagsPanel() {
    const wrap = $('#flags-list');
    wrap.innerHTML = '';
    flagInputs = {};
    for (const group of App.boot.flagGroups) {
        const card = App.el('div', 'card flag-group');
        card.appendChild(App.el('div', 'micro-label section', App.esc(group.label)));
        const grid = App.el('div', 'flag-grid');
        for (const [name, desc] of group.flags) {
            const item = App.el('label', 'flag-item');
            const input = document.createElement('input');
            input.type = 'checkbox';
            item.appendChild(input);
            item.appendChild(App.el('div', '',
                `<div class="fl-name mono">${App.esc(name)}</div><div class="fl-desc">${App.esc(desc)}</div>`));
            input.addEventListener('change', () => {
                item.classList.toggle('on', input.checked);
                flagsRecompute();
            });
            flagInputs[name] = input;
            grid.appendChild(item);
        }
        card.appendChild(grid);
        wrap.appendChild(card);
    }
    $('#flags-custom').addEventListener('change', flagsRecompute);
}

Panels.renderFlags = () => {
    if (!App.weapon) return;
    const current = Panels.flagsString();
    const tokens = new Set(current.split(/\s+/).filter(Boolean));
    const custom = [];
    for (const t of tokens) {
        if (!(t in flagInputs)) custom.push(t);
    }
    for (const name of Object.keys(flagInputs)) {
        const input = flagInputs[name];
        input.checked = tokens.has(name);
        input.closest('.flag-item').classList.toggle('on', input.checked);
    }
    $('#flags-custom').value = custom.join(' ');
    $('#flags-result').textContent = current;
};

/* ════════════════════════════════════════════════════════════
   ATTACHMENTS & TINTS
   ════════════════════════════════════════════════════════════ */

const COMP_WORDS = {
    PI: 'Pistol', AR: 'Rifle', SR: 'Sniper', MG: 'MG', SB: 'SMG', BP: 'Bullpup',
    FLSH: 'Flashlight', SUPP: 'Suppressor', AFGRIP: 'Grip', SCOPE: 'Scope',
    MACRO: 'Macro', SMALL: 'Small', MEDIUM: 'Medium', LARGE: 'Large', MAX: 'Max',
    NV: 'Night Vision', THERMAL: 'Thermal', SIGHTS: 'Holo Sights', MUZZLE: 'Muzzle Brake',
    BARREL: 'Barrel', CLIP: 'Extended Clip', COMP: 'Compensator', RAIL: 'Rail',
    VARMOD: 'Finish', LUXE: 'Luxury', LOWRIDER: 'Etched', MK2: 'Mk II',
    FIXED: 'Fixed', ZOOM: 'Zoom', SMG: 'SMG', REH: '(Heavy Rifle)', XMAS23: 'Festive',
};

function prettyComponent(name) {
    const raw = name.replace(/^COMPONENT_/, '');
    const tokens = raw.split('_').filter(t => t !== 'AT');
    const out = [];
    for (const t of tokens) {
        if (/^\d+$/.test(t)) { out.push('#' + t.replace(/^0/, '')); continue; }
        out.push(COMP_WORDS[t] || (t.charAt(0) + t.slice(1).toLowerCase()));
    }
    return out.join(' ');
}

Panels.renderAttachments = () => {
    const wrap = $('#attach-list');
    wrap.innerHTML = '';
    if (!App.components.length) {
        wrap.appendChild(App.el('div', 'card attach-empty',
            App.esc(App.L('attach_none', 'This weapon accepts no known components.'))));
        return;
    }
    const card = App.el('div', 'card');
    card.appendChild(App.el('div', 'micro-label section', App.esc(App.L('attach_components', 'Components'))));
    for (const c of App.components) {
        const row = App.el('div', 'attach-row');
        row.appendChild(App.el('div', '',
            `<div class="at-name">${App.esc(prettyComponent(c.name))}</div>` +
            `<div class="at-comp">${App.esc(c.name)}</div>`));
        const sw = App.el('label', 'switch');
        const input = document.createElement('input');
        input.type = 'checkbox';
        input.checked = !!c.equipped;
        sw.appendChild(input);
        sw.appendChild(App.el('i'));
        input.addEventListener('change', async () => {
            const res = await App.post('componentToggle', {
                weapon: App.weapon.name, component: c.name, on: input.checked,
            });
            if (res && res.list) { App.components = res.list; }
        });
        row.appendChild(sw);
        card.appendChild(row);
    }
    wrap.appendChild(card);
};

const TINT_NAMES = ['Black', 'Green', 'Gold', 'Pink', 'Army', 'LSPD', 'Orange', 'Platinum'];

Panels.renderTints = () => {
    const rowEl = $('#tint-row');
    rowEl.innerHTML = '';
    if (!App.weapon) return;
    const count = Math.min(App.weapon.tintCount || 8, 32);
    for (let i = 0; i < count; i++) {
        const b = App.el('button', i === App.weapon.tint ? 'active' : '');
        b.textContent = i;
        b.title = TINT_NAMES[i] || ('Tint ' + i);
        b.addEventListener('click', async () => {
            await App.post('tintSet', { weapon: App.weapon.name, index: i });
            App.weapon.tint = i;
            Panels.renderTints();
        });
        rowEl.appendChild(b);
    }
};

/* ════════════════════════════════════════════════════════════
   AI ASSISTANT
   ════════════════════════════════════════════════════════════ */

const ai = { history: [], busy: false, reqId: 0 };

function aiCtx() {
    const w = App.weapon;
    if (!w) return {};
    const values = {};
    for (const f of App.boot.fields) {
        const v = App.effectiveOf(f.xml);
        if (v != null && f.kind !== 'vec2') values[f.xml] = v;
    }
    values['WeaponFlags'] = Panels.flagsString();
    return {
        weapon: w.name, class: w.class, values,
        stats: window.Hud ? Hud.lastStats : null,
    };
}

function aiBubble(role, text, extraClass) {
    const thread = $('#ai-thread');
    const hello = $('.ai-hello', thread);
    if (hello) hello.remove();
    const msg = App.el('div', `ai-msg ${role} ${extraClass || ''}`);
    msg.appendChild(App.el('div', 'ai-bubble', App.esc(text)));
    thread.appendChild(msg);
    thread.scrollTop = thread.scrollHeight;
    return msg;
}

function aiRenderChanges(msg, changes) {
    if (!changes || !changes.length) return;
    const wrap = App.el('div', 'ai-changes');
    const cards = [];

    const applyOne = (c, card) => {
        if (c.field === 'WeaponFlags') {
            App.flags[App.weapon.name] = String(c.value);
            Panels.renderFlags();
            App.refreshBadges();
            Panels.xmlRefresh();
        } else {
            App.setValue(c.field, c.value);
        }
        card.classList.add('applied');
        $('button', card).textContent = App.L('ai_applied', 'Applied');
    };

    for (const c of changes) {
        const f = App.fieldsByXml[c.field];
        const label = f ? f.label : c.field;
        const oldV = c.field === 'WeaponFlags' ? '…' : App.fmt(App.effectiveOf(c.field));
        const newV = typeof c.value === 'number' ? App.fmt(c.value) : String(c.value);
        const card = App.el('div', 'ai-change');
        card.innerHTML =
            `<span class="ac-field" title="${App.esc(c.field)}">${App.esc(label)}</span>` +
            `<span class="ac-vals">${App.esc(oldV)} → <b>${App.esc(newV)}</b></span>`;
        const btn = App.el('button', '', App.esc(App.L('ai_apply', 'Apply')));
        btn.addEventListener('click', () => applyOne(c, card));
        card.appendChild(btn);
        wrap.appendChild(card);
        cards.push({ c, card });
    }
    msg.appendChild(wrap);

    if (changes.length > 1) {
        const all = App.el('button', 'btn btn-primary ai-applyall',
            App.esc(App.Lf('ai_apply_all', 'Apply all {n}', { n: changes.length })));
        all.addEventListener('click', () => {
            for (const { c, card } of cards) {
                // the class, not the button text, is the applied marker
                // (button labels are localised)
                if (!card.classList.contains('applied')) {
                    applyOne(c, card);
                }
            }
            App.refreshBadges();
            Panels.xmlRefresh();
            all.remove();
            App.toast(App.L('all_applied', 'All changes applied'), 'success');
        });
        msg.appendChild(all);
    }
    $('#ai-thread').scrollTop = $('#ai-thread').scrollHeight;
}

function aiAsk(question) {
    if (ai.busy || !question.trim()) return;
    if (!App.boot.config.ai) {
        aiBubble('bot', App.L('ai_off', 'The assistant is switched off in the config (Config.ai.enabled).'), 'error');
        return;
    }
    ai.busy = true;
    aiBubble('user', question);
    ai.history.push({ role: 'user', content: question });
    const thinking = aiBubble('bot', App.L('ai_thinking', 'Thinking…'), 'ai-thinking');
    const id = 'q' + (++ai.reqId);

    App.post('aiAsk', { id, question, history: ai.history.slice(0, -1), ctx: aiCtx() });

    ai.pending = { id, thinking };
    $('#ai-input').value = '';
}

App.on('aiAnswer', (p) => {
    if (!ai.pending || p.id !== ai.pending.id) return;
    ai.pending.thinking.remove();
    ai.busy = false;
    if (!p.ok) {
        aiBubble('bot', (p.payload && p.payload.error) || App.L('ai_no_answer', 'The assistant did not answer.'), 'error');
        ai.pending = null;
        return;
    }
    const answer = p.payload.answer || '…';
    ai.history.push({ role: 'assistant', content: answer });
    const msg = aiBubble('bot', answer);
    aiRenderChanges(msg, p.payload.changes);
    ai.pending = null;
});

/* ════════════════════════════════════════════════════════════
   RECOIL DESIGNER
   ════════════════════════════════════════════════════════════ */

const RECOIL_PARAMS = [
    { key: 'kickUp',       label: 'Vertical kick',   desc: 'Degrees the camera climbs per shot.',            min: 0, max: 3, step: 0.02, def: 0.35 },
    { key: 'kickSide',     label: 'Horizontal kick', desc: 'Degrees of sideways push per shot.',             min: 0, max: 2, step: 0.02, def: 0.12 },
    { key: 'sideBias',     label: 'Side bias',       desc: '-1 pulls left, +1 pulls right, 0 alternates.',   min: -1, max: 1, step: 0.05, def: 0 },
    { key: 'randomness',   label: 'Randomness',      desc: 'Jitter applied to both axes.',                   min: 0, max: 1, step: 0.02, def: 0.3 },
    { key: 'climb',        label: 'Climb rate',      desc: 'Multiplier ramp while spraying (1 = flat).',     min: 0.5, max: 3, step: 0.05, def: 1.15 },
    { key: 'recovery',     label: 'Recovery',        desc: 'Fraction of the climb pulled back after a burst.', min: 0, max: 1, step: 0.05, def: 0.6 },
    { key: 'smoothing',    label: 'Smoothing',       desc: 'Low = snappy kick, high = soft cinematic push.', min: 0.05, max: 1, step: 0.05, def: 0.5 },
    { key: 'blurStrength', label: 'Blur strength',   desc: 'Intensity of the per-shot blur pulse.',          min: 0, max: 1, step: 0.05, def: 0.35 },
];

const rec = { class: 'rifle', recording: false, lastPattern: null, controls: {} };

function recoilProfile(cls) {
    if (!App.recoil[cls]) {
        const p = { enabled: false, blur: false, muzzleRing: false, patternMode: 'procedural', pattern: [] };
        for (const prm of RECOIL_PARAMS) p[prm.key] = prm.def;
        App.recoil[cls] = p;
    }
    return App.recoil[cls];
}

let recoilPushTimer = null;
function recoilChanged() {
    drawRecoilCanvas();
    clearTimeout(recoilPushTimer);
    recoilPushTimer = setTimeout(() => {
        App.post('recoilSet', { class: rec.class, profile: recoilProfile(rec.class) });
    }, 160);
}

function buildRecoilPanel() {
    // class pills
    const pills = $('#recoil-classes');
    pills.innerHTML = '';
    for (const cls of App.boot.classes) {
        if (['thrown', 'melee', 'misc'].includes(cls.key)) continue;
        const b = App.el('button', '', App.esc(cls.label));
        b.dataset.v = cls.key;
        b.addEventListener('click', () => {
            rec.class = cls.key;
            $$('#recoil-classes button').forEach(x => x.classList.toggle('active', x === b));
            renderRecoilParams();
        });
        pills.appendChild(b);
    }

    // param sliders
    const wrap = $('#recoil-params');
    wrap.innerHTML = '';
    for (const prm of RECOIL_PARAMS) {
        const rowEl = App.el('div', 'slider-row');
        rowEl.innerHTML = `<label>${App.esc(App.L('rec_' + prm.key, prm.label))} <b class="mono" data-v></b></label>`;
        rowEl.title = prm.desc;
        const slider = document.createElement('input');
        slider.type = 'range';
        slider.min = prm.min; slider.max = prm.max; slider.step = prm.step;
        slider.addEventListener('input', () => {
            const p = recoilProfile(rec.class);
            p[prm.key] = parseFloat(slider.value);
            $('[data-v]', rowEl).textContent = App.fmt(p[prm.key]);
            recoilChanged();
        });
        rowEl.appendChild(slider);
        wrap.appendChild(rowEl);
        rec.controls[prm.key] = { slider, out: $('[data-v]', rowEl) };
    }

    // fx toggles
    const fx = App.el('div');
    fx.innerHTML =
        `<label class="switch-row"><span>${App.esc(App.L('rec_blur', 'Layered blur pulse'))}</span><span class="switch"><input type="checkbox" id="rc-blur"><i></i></span></label>` +
        `<label class="switch-row"><span>${App.esc(App.L('rec_ring', 'Muzzle ring'))}</span><span class="switch"><input type="checkbox" id="rc-ring"><i></i></span></label>`;
    wrap.appendChild(fx);
    $('#rc-blur').addEventListener('change', (e) => { recoilProfile(rec.class).blur = e.target.checked; recoilChanged(); });
    $('#rc-ring').addEventListener('change', (e) => { recoilProfile(rec.class).muzzleRing = e.target.checked; recoilChanged(); });

    $('#recoil-enabled').addEventListener('change', (e) => {
        recoilProfile(rec.class).enabled = e.target.checked;
        recoilChanged();
    });

    $$('#recoil-mode button').forEach(b => {
        b.addEventListener('click', () => {
            recoilProfile(rec.class).patternMode = b.dataset.mode;
            $$('#recoil-mode button').forEach(x => x.classList.toggle('active', x === b));
            recoilChanged();
        });
    });

    $('#recoil-record').addEventListener('click', async () => {
        if (!rec.recording) {
            rec.recording = true;
            $('#recoil-record').classList.add('recording');
            await App.post('recoilRecord', { on: true });
            App.toast(App.L('rec_recording', 'Recording: fire a burst, then reopen the lab'), 'info');
            App.post('close');
        } else {
            rec.recording = false;
            $('#recoil-record').classList.remove('recording');
            const res = await App.post('recoilRecord', { on: false });
            if (res && res.pattern && res.pattern.length) {
                rec.lastPattern = res.pattern;
                $('#recoil-use-pattern').disabled = false;
                drawRecoilCanvas();
                App.toast(App.Lf('rec_captured', 'Captured {n} shots', { n: res.pattern.length }), 'success');
            } else {
                App.toast(App.L('rec_nothing', 'Nothing captured: fire while recording'), 'warning');
            }
        }
    });

    $('#recoil-use-pattern').addEventListener('click', () => {
        if (!rec.lastPattern) return;
        const p = recoilProfile(rec.class);
        p.pattern = rec.lastPattern;
        p.patternMode = 'recorded';
        $$('#recoil-mode button').forEach(x => x.classList.toggle('active', x.dataset.mode === 'recorded'));
        recoilChanged();
        App.toast(App.L('rec_pattern_used', 'Recording set as the spray pattern'), 'success');
    });

    $('#recoil-save').addEventListener('click', async () => {
        const res = await App.post('recoilSave', { class: rec.class, profile: recoilProfile(rec.class) });
        if (res && res.ok) {
            if (res.profiles) App.recoil = res.profiles;
            App.toast(App.L('rec_saved', 'Recoil profile saved'), 'success');
        } else {
            App.toast(App.L('rec_save_failed', 'Could not save the profile'), 'error');
        }
    });

    $('#recoil-scope-hint').textContent = App.boot.config.recoilApplyToEveryone
        ? App.L('rec_scope_on', 'Config.recoil.applyToEveryone is ON: saved profiles shape recoil for every player on the server.')
        : App.L('rec_scope_off', 'Saved profiles apply to lab users. Turn on Config.recoil.applyToEveryone to make them a server-wide gameplay feature.');
}

function renderRecoilParams() {
    const p = recoilProfile(rec.class);
    for (const prm of RECOIL_PARAMS) {
        const c = rec.controls[prm.key];
        if (!c) continue;
        c.slider.value = p[prm.key] != null ? p[prm.key] : prm.def;
        c.out.textContent = App.fmt(parseFloat(c.slider.value));
    }
    $('#recoil-enabled').checked = !!p.enabled;
    $('#rc-blur').checked = !!p.blur;
    $('#rc-ring').checked = !!p.muzzleRing;
    $$('#recoil-mode button').forEach(x =>
        x.classList.toggle('active', x.dataset.mode === (p.patternMode || 'procedural')));
    drawRecoilCanvas();
}

/* pattern plot: x = lateral deviation, y = climb (up = up) */
function drawPattern(canvas, pts, color) {
    const ctx = canvas.getContext('2d');
    const W = canvas.width, H = canvas.height;
    ctx.clearRect(0, 0, W, H);

    // grid
    ctx.strokeStyle = 'rgba(244,244,245,.07)';
    ctx.lineWidth = 1;
    for (let gx = 0; gx <= W; gx += W / 8) {
        ctx.beginPath(); ctx.moveTo(gx, 0); ctx.lineTo(gx, H); ctx.stroke();
    }
    for (let gy = 0; gy <= H; gy += H / 6) {
        ctx.beginPath(); ctx.moveTo(0, gy); ctx.lineTo(W, gy); ctx.stroke();
    }
    ctx.strokeStyle = 'rgba(244,244,245,.14)';
    ctx.beginPath(); ctx.moveTo(W / 2, 0); ctx.lineTo(W / 2, H); ctx.stroke();

    if (!pts || !pts.length) {
        ctx.fillStyle = 'rgba(244,244,245,.3)';
        ctx.font = '11px Inter';
        ctx.textAlign = 'center';
        ctx.fillText('no pattern yet', W / 2, H / 2);
        return;
    }

    let maxX = 0.5, maxY = 0.5;
    for (const p of pts) {
        maxX = Math.max(maxX, Math.abs(p.x));
        maxY = Math.max(maxY, Math.abs(p.y));
    }
    const pad = 18;
    const sx = (W / 2 - pad) / maxX;
    const sy = (H - pad * 2) / maxY;

    const px = (p) => W / 2 + p.x * sx;
    const py = (p) => H - pad - Math.max(p.y, 0) * sy + Math.min(p.y, 0) * -sy * 0;

    ctx.strokeStyle = color || '#1F5EFF';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(W / 2, H - pad);
    for (const p of pts) ctx.lineTo(px(p), py(p));
    ctx.stroke();

    for (let i = 0; i < pts.length; i++) {
        const p = pts[i];
        ctx.fillStyle = i === pts.length - 1 ? '#F4F4F5' : (color || '#1F5EFF');
        ctx.beginPath();
        ctx.arc(px(p), py(p), i === pts.length - 1 ? 3.4 : 2.4, 0, Math.PI * 2);
        ctx.fill();
    }
}

function proceduralPreview(p, shots) {
    const pts = [];
    let x = 0, y = 0;
    for (let i = 0; i < (shots || 12); i++) {
        const climbMul = 1 + ((p.climb || 1) - 1) * Math.min(i / 8, 1);
        y += (p.kickUp || 0.3) * climbMul * (1 + (Math.random() * 2 - 1) * (p.randomness || 0) * 0.4);
        x += (p.kickSide || 0.1) * ((p.sideBias || 0) + (Math.random() * 2 - 1) * (p.randomness || 0));
        pts.push({ x, y });
    }
    return pts;
}

function drawRecoilCanvas() {
    const canvas = $('#recoil-canvas');
    const p = recoilProfile(rec.class);
    if (p.patternMode === 'recorded' && p.pattern && p.pattern.length) {
        drawPattern(canvas, p.pattern, '#34C77B');
    } else if (rec.lastPattern && p.patternMode === 'recorded') {
        drawPattern(canvas, rec.lastPattern, '#34C77B');
    } else {
        drawPattern(canvas, proceduralPreview(p), '#1F5EFF');
    }
}

Panels.recoilOpened = () => {
    if (App.weapon) {
        const cls = App.weapon.class;
        if (!['thrown', 'melee', 'misc'].includes(cls)) rec.class = cls;
    }
    $$('#recoil-classes button').forEach(x => x.classList.toggle('active', x.dataset.v === rec.class));
    renderRecoilParams();
};

App.on('recoilProfiles', (profiles) => {
    if (profiles && typeof profiles === 'object') {
        App.recoil = profiles;
        if (App.open && App.tab === 'recoil') renderRecoilParams();
    }
});

App.on('recoilRecording', (p) => {
    if (p && p.pattern) {
        rec.lastPattern = p.pattern;
        $('#recoil-use-pattern').disabled = !p.pattern.length;
        if (App.open && App.tab === 'recoil') {
            drawPattern($('#recoil-canvas'), p.pattern, '#E5564B');
        }
    }
});

/* ════════════════════════════════════════════════════════════
   RANGE & TARGETS
   ════════════════════════════════════════════════════════════ */

const tgt = { behavior: 'stationary', layout: 'line', count: 3, distance: 15, health: 200, respawn: true };
let rangeActive = false;

function renderRangeState(state) {
    if (!state) return;
    rangeActive = !!state.active;
    const hero = $('.range-hero');
    hero.classList.toggle('active', rangeActive);
    $('#range-title').textContent = rangeActive
        ? App.L('rng_on_title', 'On the range') : App.L('rng_title', 'Testing range');
    $('#range-sub').textContent = rangeActive
        ? App.L('rng_on_sub', 'Everything you fire is being measured. Leaving restores your position.')
        : App.L('rng_sub', 'Teleports you to a clear firing line and remembers where you were.');
    $('#range-toggle').textContent = rangeActive
        ? App.L('rng_leave', 'Leave range') : App.L('rng_enter', 'Enter range');
    $('#range-toggle').classList.toggle('btn-primary', !rangeActive);
    $('#range-toggle').classList.toggle('btn-danger', rangeActive);
    $('#range-ammo').checked = !!state.infiniteAmmo;
    if (state.targets) {
        $('#targets-count').textContent = App.Lf('rng_alive', '{a}/{t} alive',
            { a: state.targets.alive, t: state.targets.total });
    }
}

function wireRangePanel() {
    $('#range-toggle').addEventListener('click', async () => {
        const res = await App.post(rangeActive ? 'rangeExit' : 'rangeEnter');
        if (res && res.state) {
            renderRangeState(res.state);
            $('#range-hud').checked = res.state.active;
            $('#range-numbers').checked = res.state.active;
        }
    });
    $('#range-ammo').addEventListener('change', (e) => App.post('rangeInfiniteAmmo', { on: e.target.checked }));
    $('#range-hud').addEventListener('change', (e) => App.post('rangeHud', { on: e.target.checked }));
    $('#range-numbers').addEventListener('change', (e) => App.post('rangeNumbers', { on: e.target.checked }));
    $('#stats-reset').addEventListener('click', () => { App.post('statsReset'); App.toast(App.L('counters_reset', 'Counters reset'), 'success'); });

    const pill = (sel, key, cast) => {
        $$(sel + ' button').forEach(b => {
            b.addEventListener('click', () => {
                $$(sel + ' button').forEach(x => x.classList.toggle('active', x === b));
                tgt[key] = cast ? cast(b.dataset.v) : b.dataset.v;
            });
        });
    };
    pill('#tgt-behavior', 'behavior');
    pill('#tgt-layout', 'layout');
    pill('#tgt-health', 'health', Number);

    $('#tgt-count').addEventListener('input', (e) => {
        tgt.count = +e.target.value;
        $('#tgt-count-v').textContent = tgt.count;
    });
    $('#tgt-dist').addEventListener('input', (e) => {
        tgt.distance = +e.target.value;
        $('#tgt-dist-v').textContent = tgt.distance + ' m';
    });
    $('#tgt-respawn').addEventListener('change', (e) => { tgt.respawn = e.target.checked; });

    $('#tgt-spawn').addEventListener('click', async () => {
        const res = await App.post('targetsSpawn', tgt);
        if (res && res.ok) {
            renderRangeState(res.state);
            App.toast(App.Lf('rng_up', '{n} target(s) up', { n: res.count }), 'success');
        } else if (res && res.error) {
            App.toast(App.L('rng_enter_first', 'enter the range first'), 'error');
        } else {
            App.toast(App.L('rng_spawn_failed', 'Could not spawn targets'), 'error');
        }
    });
    $('#tgt-clear').addEventListener('click', async () => {
        const res = await App.post('targetsClear');
        if (res) renderRangeState(res.state);
    });

    // keep the alive counter honest while the panel is visible
    setInterval(async () => {
        if (App.open && App.tab === 'testrange') {
            const res = await App.post('rangeState');
            if (res && res.state) renderRangeState(res.state);
        }
    }, 2000);
}

App.on('rangeState', renderRangeState);

/* ════════════════════════════════════════════════════════════
   PRESETS
   ════════════════════════════════════════════════════════════ */

Panels.renderPresets = () => {
    const wrap = $('#preset-list');
    wrap.innerHTML = '';
    if (!App.presets.length) {
        wrap.appendChild(App.el('div', 'preset-empty',
            App.esc(App.L('pr_empty', 'No presets yet. Tune something and save it: presets carry values, flags and (optionally) the recoil profile.'))));
        return;
    }
    for (const p of App.presets) {
        const row = App.el('div', 'preset-row');
        row.appendChild(App.el('div', 'preset-main',
            `<div class="preset-name">${App.esc(p.name)}</div>` +
            `<div class="preset-meta"><span class="mono">${App.esc((p.weapon || '').replace('WEAPON_', '').toLowerCase())}</span>` +
            `<span>${App.esc(App.Lf('pr_fields', '{n} fields', { n: p.count }))}</span>` +
            `${p.hasRecoil ? '<span>' + App.esc(App.L('pr_recoil_tag', '+recoil')) + '</span>' : ''}` +
            `<span>${App.esc(p.author || '')}</span><span>${App.esc(p.date || '')}</span></div>`));
        const actions = App.el('div', 'row-gap');

        const apply = App.el('button', 'btn btn-ghost', App.esc(App.L('pr_apply', 'Apply')));
        apply.addEventListener('click', async () => {
            const res = await App.post('presetGet', { id: p.id });
            if (!res || !res.ok || !res.preset) { App.toast(App.L('pr_unavailable', 'Preset unavailable'), 'error'); return; }
            applyPresetValues(res.preset);
        });

        const share = App.el('button', 'btn btn-ghost', App.esc(App.L('pr_share', 'Share')));
        share.addEventListener('click', async () => {
            const res = await App.post('presetGet', { id: p.id });
            if (!res || !res.ok || !res.preset) return;
            const code = btoa(unescape(encodeURIComponent(JSON.stringify({
                name: res.preset.name, weapon: res.preset.weapon,
                values: res.preset.values, recoil: res.preset.recoil || null,
            }))));
            App.prompt(App.L('pr_code_title', 'Share code: copy and send it'), code, null, App.L('pm_done', 'Done'));
        });

        const del = App.el('button', 'btn btn-danger', '✕');
        del.addEventListener('click', async () => {
            const res = await App.post('presetDelete', { id: p.id });
            if (res && res.ok) {
                App.presets = res.presets || [];
                Panels.renderPresets();
                App.toast(App.L('pr_deleted', 'Preset deleted'), 'success');
            }
        });

        actions.appendChild(apply);
        actions.appendChild(share);
        actions.appendChild(del);
        row.appendChild(actions);
        wrap.appendChild(row);
    }
};

function applyPresetValues(preset) {
    const w = App.weapon;
    if (!w || !preset.values) return;
    let n = 0;
    for (const xml of Object.keys(preset.values)) {
        if (xml === 'WeaponFlags') {
            App.flags[w.name] = String(preset.values[xml]);
            Panels.renderFlags();
            n++;
        } else if (App.fieldsByXml[xml]) {
            App.setValue(xml, preset.values[xml]);
            n++;
        }
    }
    if (preset.recoil && preset.recoil.class && preset.recoil.profile) {
        App.recoil[preset.recoil.class] = preset.recoil.profile;
        App.post('recoilSet', preset.recoil);
    }
    App.toast(App.Lf('pr_applied', 'Preset applied: {n} value(s)', { n }), 'success');
}

function wirePresets() {
    $('#preset-save').addEventListener('click', async () => {
        const w = App.weapon;
        if (!w) return;
        const name = $('#preset-name').value.trim();
        if (!name) { App.toast(App.L('pr_name_needed', 'Give the preset a name'), 'warning'); return; }
        const values = Object.assign({}, App.values[w.name] || {});
        if (App.flags[w.name] != null) values['WeaponFlags'] = App.flags[w.name];
        if (!Object.keys(values).length) { App.toast(App.L('pr_nothing', 'Nothing edited to save'), 'warning'); return; }

        let recoilPayload = null;
        if ($('#preset-recoil').checked) {
            const cls = ['thrown', 'melee', 'misc'].includes(w.class) ? null : w.class;
            if (cls && App.recoil[cls]) recoilPayload = { class: cls, profile: App.recoil[cls] };
        }
        const res = await App.post('presetSave', { name, weapon: w.name, values, recoil: recoilPayload });
        if (res && res.ok) {
            App.presets = res.presets || [];
            Panels.renderPresets();
            $('#preset-name').value = '';
            App.toast(App.L('pr_saved', 'Preset saved'), 'success');
        } else {
            App.toast((res && res.error) || App.L('pr_save_failed', 'Could not save'), 'error');
        }
    });

    $('#preset-import').addEventListener('click', () => {
        App.prompt(App.L('pr_code_paste', 'Paste a share code'), '', async (code) => {
            try {
                const decoded = JSON.parse(decodeURIComponent(escape(atob(code.trim()))));
                if (!decoded || typeof decoded.values !== 'object') throw new Error('bad');
                const res = await App.post('presetSave', {
                    name: (decoded.name || 'Imported') + ' (import)',
                    weapon: decoded.weapon || (App.weapon && App.weapon.name),
                    values: decoded.values, recoil: decoded.recoil || null,
                });
                if (res && res.ok) {
                    App.presets = res.presets || [];
                    Panels.renderPresets();
                    App.toast(App.L('pr_imported', 'Share code imported'), 'success');
                } else {
                    App.toast((res && res.error) || App.L('pr_import_failed', 'Import failed'), 'error');
                }
            } catch (e) {
                App.toast(App.L('pr_code_invalid', 'That is not a valid share code'), 'error');
            }
        }, App.L('pm_import', 'Import'));
    });
}

/* ════════════════════════════════════════════════════════════
   XML PANEL
   ════════════════════════════════════════════════════════════ */

let xmlStale = true;

/* what the server told us about the patch file (boot + every write) */
const metaInfo = { canRestart: true, autoRestart: true, ace: '', file: 'meta/weapons_custom.meta', written: [] };

function renderWrittenList() {
    const wrap = $('#xml-written');
    if (!wrap) return;
    wrap.innerHTML = '';
    const card = App.el('div', 'card');
    card.appendChild(App.el('div', 'micro-label section',
        App.esc(App.L('xml_written_title', 'Weapons in weapons_custom.meta'))));
    const list = Array.isArray(metaInfo.written) ? metaInfo.written : [];
    if (!list.length) {
        card.appendChild(App.el('div', 'preset-empty',
            App.esc(App.L('xml_written_empty', 'No weapon patched yet'))));
    }
    for (const name of list) {
        const row = App.el('div', 'preset-row');
        row.appendChild(App.el('div', 'preset-main',
            `<div class="preset-name mono">${App.esc(name.replace('WEAPON_', '').toLowerCase())}</div>`));
        const revert = App.el('button', 'btn btn-danger', App.esc(App.L('xml_revert', 'Revert')));
        revert.addEventListener('click', async () => {
            revert.disabled = true;
            const res = await App.post('removeMeta', { weapon: name });
            if (res && res.ok) {
                afterMetaChange(res.result || {}, null);
                App.toast(App.L('xml_reverted', 'Patch removed. Vanilla values return after players reconnect'), 'success');
            } else {
                revert.disabled = false;
                App.toast((res && res.error) || App.L('xml_write_failed', 'Write failed'), 'error');
            }
        });
        row.appendChild(revert);
        card.appendChild(row);
    }
    wrap.appendChild(card);
}

/* server answer after a write / revert: refresh the list and, when
   the resource is about to restart, park the bench state */
function afterMetaChange(info, writtenWeapon) {
    if (Array.isArray(info.written)) metaInfo.written = info.written;
    if (typeof info.canRestart === 'boolean') metaInfo.canRestart = info.canRestart;
    if (info.ace) metaInfo.ace = info.ace;
    renderWrittenList();
    if (info.restarting) {
        App.stashForReload(writtenWeapon);
        return true;
    }
    return false;
}

Panels.metaState = (meta) => {
    Object.assign(metaInfo, meta || {});
    $('#xml-write').disabled = false;
    const hint = $('#xml-hint');
    if (metaInfo.autoRestart && !metaInfo.canRestart) {
        hint.innerHTML = App.Lf('xml_no_ace',
            'Auto hot-load looks off: this resource may not be allowed to restart itself. Add ' +
            '<span class="mono">{ace}</span> to server.cfg and restart the <b>server</b> once (a resource restart ' +
            'is not enough, server.cfg is only read at boot). Write still lands the file either way, and you can ' +
            'mount it with <span class="mono">restart {res}</span> in the console. Already added it and still see ' +
            'this? Run <span class="mono">apexweapons_hotload</span> in the server console: it prints exactly what ' +
            'the permission check sees.',
            { ace: App.esc(metaInfo.ace), res: App.esc(RES) });
        hint.classList.add('hint-warn');
    } else {
        hint.innerHTML = App.L('xml_hint',
            'Live XML of this weapon\'s <code>CWeaponInfo</code>. Changed lines glow blue. <b>Write &amp; hot-load</b> ' +
            'writes only the changed fields as a patch into <span class="mono">meta/weapons_custom.meta</span> inside ' +
            'this resource and restarts it: no server restart, players just re-equip and your edits come back with the lab.');
        hint.classList.remove('hint-warn');
    }
    renderWrittenList();
};

Panels.xmlRefresh = (force) => {
    if (!force && App.tab !== 'xml') { xmlStale = true; return; }
    xmlStale = false;
    const lines = App.buildXmlLines();
    let changed = 0;
    // ⚠ ONE pass with a callback. Two chained .replace() calls mangled
    // the markup: the quote pass matched the quotes of the class="x-tag"
    // attribute the first pass had just inserted, producing unbalanced
    // HTML that could swallow the whole view.
    const html = lines.map(l => {
        if (l.dirty) changed++;
        const escaped = App.esc(l.text).replace(/&lt;\/?\w+|&quot;.*?&quot;/g, (m) =>
            m.startsWith('&lt;')
                ? `<span class="x-tag">${m}</span>`
                : `<span class="x-val">${m}</span>`);
        return `<span class="x-line${l.dirty ? ' changed' : ''}">${escaped}</span>`;
    }).join('');
    $('#xml-view').innerHTML = html;
    $('#xml-stat').textContent = App.Lf('xml_changed', '{n} field(s) changed', { n: changed });
};

function wireXml() {
    /* Import: paste an item / a whole weapons.meta, or leave the box
       empty to load imports/<weapon>.meta from the resource */
    $('#xml-import').addEventListener('click', () => {
        const w = App.weapon;
        if (!w) return;
        const short = w.name.toLowerCase();
        App.prompt(
            App.Lf('xml_import_title', 'Paste a <Item type="CWeaponInfo"> or a whole weapons.meta. Leave empty to load imports/{w}.meta from the resource', { w: short }),
            '',
            async (text) => {
                if (text.trim()) { await App.importText(text); return; }
                const res = await App.post('importMeta', { weapon: w.name });
                if (res && res.ok && res.xml) {
                    const n = await App.importText(res.xml);
                    if (n) App.toast(App.Lf('xml_import_file', 'Loaded {f}', { f: res.file }), 'info');
                } else {
                    App.toast(App.Lf('xml_import_nofile', 'No file found. Put it at imports/{w}.meta (or exports/{w}.meta) inside apex_weapons', { w: short }), 'warning');
                }
            },
            App.L('pm_import', 'Import'));
    });
    $('#xml-copy').addEventListener('click', () => {
        const ta = document.createElement('textarea');
        ta.value = App.buildXml();
        document.body.appendChild(ta);
        ta.select();
        document.execCommand('copy');
        ta.remove();
        App.toast(App.L('xml_copied', 'XML copied'), 'success');
    });
    $('#xml-export').addEventListener('click', async () => {
        const res = await App.post('exportMeta', { weapon: App.weapon.name, xml: App.buildXml() });
        if (res && res.ok) App.toast(App.Lf('xml_exported', 'Exported to {f}', { f: res.file }), 'success');
        else App.toast((res && res.error) || App.L('xml_export_failed', 'Export failed'), 'error');
    });
    $('#xml-write').addEventListener('click', async () => {
        const w = App.weapon;
        if (!w) return;
        if (!App.patchFieldCount()) {
            App.toast(App.L('xml_nothing', 'Nothing edited on this weapon yet'), 'warning');
            return;
        }
        const btn = $('#xml-write');
        btn.disabled = true;
        const res = await App.post('writeMeta', { weapon: w.name, xml: App.buildPatchXml() });
        btn.disabled = false;
        if (res && res.ok) {
            const restarting = afterMetaChange(res.result || {}, w.name);
            if (restarting) {
                App.toast(App.L('xml_written', 'Written. Restarting the lab to mount the meta, weapons re-equip in a moment'), 'success');
            } else {
                App.toast(App.Lf('xml_written_manual',
                    'Written to meta/weapons_custom.meta. Run restart {res} in the console to mount it', { res: RES }), 'info');
            }
        } else {
            App.toast((res && res.error) || App.L('xml_write_failed', 'Write failed'), 'error');
        }
    });
}

/* ════════════════════════════════════════════════════════════
   INIT & WEAPON CHANGE
   ════════════════════════════════════════════════════════════ */

Panels.weaponChanged = () => {
    if (App.tab === 'recoil') Panels.recoilOpened();
};

Panels.init = () => {
    buildFlagsPanel();
    buildRecoilPanel();
    wireRangePanel();
    wirePresets();
    wireXml();

    // AI wiring
    $('#ai-send').addEventListener('click', () => aiAsk($('#ai-input').value));
    $('#ai-input').addEventListener('keydown', (e) => {
        if (e.key === 'Enter') aiAsk($('#ai-input').value);
    });
    $$('.ai-chip').forEach(chip => {
        chip.addEventListener('click', () =>
            aiAsk(App.L(chip.dataset.i18nQ, chip.dataset.q)));
    });
};

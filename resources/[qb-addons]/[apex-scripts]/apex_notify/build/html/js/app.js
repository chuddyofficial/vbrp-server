'use strict';

// ── NUI ───────────────────────────────────────────────────────
const resourceName =
    typeof GetParentResourceName === 'function'
        ? GetParentResourceName() : 'apex_notify';

async function nuiPost(name, data = {}) {
    return fetch(`https://${resourceName}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data),
    }).catch(() => {});
}

// ── Estado ────────────────────────────────────────────────────
const DEFAULTS = {
    position:  'top-right',
    customPos: null,
    animation: 'slide',
    volume:    0.6,
    maxStack:  5,
    notifyTemplate: 'default',
    notifyStyle: { bar: 'left', iconSize: 'md', layout: 'default', progress: 'show' },
    notifyCard: {
        bg:       '#161c2a',
        borderC:  '#1F2638',
        borderW:  1,
        barW:     3,
        radius:   10,
        width:    340,
        shadow:   1,
    },
    // todas as cores vêm do servidor (Config.UIColors) — sem localStorage
    notifyColors: {
        info:    '#4A90D9',
        success: '#3DBE6E',
        warning: '#E8A33A',
        error:   '#D94A4A',
    },
    uiColors: {
        brand:      '#8D21E8',
        bg:         '#0C0E16',
        'bg-card':  '#111420',
        border:     '#1F2638',
        text:       '#E4E8F4',
        'notify-bg':'#161c2a',
    },
};

let cfg         = JSON.parse(JSON.stringify(DEFAULTS));
let customTypes = [];
let isAdmin     = false;

// ── Locale ────────────────────────────────────────────────────
let _locale = {};
function L(key) { return _locale[key] || key; }

function applyLocale(strings) {
    if (!strings) return;
    _locale = strings;
    // text content
    document.querySelectorAll('[data-i18n]').forEach(el => {
        const v = strings[el.dataset.i18n];
        if (v !== undefined) el.textContent = v;
    });
    // placeholder
    document.querySelectorAll('[data-i18n-ph]').forEach(el => {
        const v = strings[el.dataset.i18nPh];
        if (v !== undefined) el.placeholder = v;
    });
}


// ── Cores ─────────────────────────────────────────────────────
// notify color CSS vars
const NOTIFY_COLOR_VARS = { info: '--c-info', success: '--c-success', warning: '--c-warning', error: '--c-error' };
// UI color CSS vars
const UI_COLOR_VARS = {
    brand:      '--brand',
    bg:         '--bg',
    'bg-card':  '--bg-card',
    border:     '--border',
    text:       '--text',
    'notify-bg':'--notify-bg',
};

function hexToRgb(hex) {
    const h = hex.replace('#', '');
    const n = h.length === 3
        ? h.split('').map(c => parseInt(c+c, 16))
        : [parseInt(h.slice(0,2),16), parseInt(h.slice(2,4),16), parseInt(h.slice(4,6),16)];
    return n.join(',');
}

function hexDarken(hex, amount = 0.15) {
    const h = hex.replace('#', '');
    const rgb = [parseInt(h.slice(0,2),16), parseInt(h.slice(2,4),16), parseInt(h.slice(4,6),16)];
    const d = rgb.map(c => Math.max(0, Math.round(c * (1 - amount))));
    return '#' + d.map(c => c.toString(16).padStart(2,'0')).join('');
}

function applyBrandDerivatives(hex) {
    const root = document.documentElement;
    const rgb  = hexToRgb(hex);
    const dark = hexDarken(hex, 0.18);
    const r = parseInt(hex.slice(1,3),16), g = parseInt(hex.slice(3,5),16), b = parseInt(hex.slice(5,7),16);
    const lt = [Math.min(255,r+100), Math.min(255,g+100), Math.min(255,b+80)];
    const brandText = '#' + lt.map(c => c.toString(16).padStart(2,'0')).join('');

    root.style.setProperty('--brand-dark',   dark);
    root.style.setProperty('--brand-text',   brandText);
    root.style.setProperty('--brand-shadow', `rgba(${rgb},.4)`);
    const opacities = { a07:.07, a08:.08, a09:.09, a12:.12, a13:.13, a14:.14, a15:.15, a25:.25, a30:.30, a35:.35, a40:.40, a50:.50 };
    for (const [key, alpha] of Object.entries(opacities)) {
        root.style.setProperty(`--brand-${key}`, `rgba(${rgb},${alpha})`);
    }
}

// Apply notify type colors (info/success/warning/error) — from DB
function applyNotifyColors(colors) {
    if (!colors) return;
    const root = document.documentElement;
    for (const [k, cssVar] of Object.entries(NOTIFY_COLOR_VARS)) {
        if (colors[k]) {
            root.style.setProperty(cssVar, colors[k]);
            cfg.notifyColors[k] = colors[k];
        }
    }
    // sync pickers + labels + dots
    for (const [k] of Object.entries(NOTIFY_COLOR_VARS)) {
        const val = cfg.notifyColors[k];
        if (!val) continue;
        const picker = document.querySelector(`.type-color-pick[data-type="${k}"]`);
        const hexLbl = document.querySelector(`.color-hex-lbl[data-type="${k}"]`);
        const dot    = document.getElementById(`dot-${k}`);
        if (picker) picker.value        = val;
        if (hexLbl) hexLbl.textContent  = val;
        if (dot)    dot.style.background = val;
    }
}

// Apply UI colors — all from Config.UIColors on server
function applyUiColors(colors) {
    if (!colors) return;
    const root = document.documentElement;
    for (const [k, cssVar] of Object.entries(UI_COLOR_VARS)) {
        if (colors[k]) {
            root.style.setProperty(cssVar, colors[k]);
            cfg.uiColors[k] = colors[k];
            // notify-bg also updates the notify card gradient
            if (k === 'notify-bg') {
                root.style.setProperty('--notify-bg', colors[k]);
            }
        }
    }
    if (cfg.uiColors.brand) applyBrandDerivatives(cfg.uiColors.brand);
    // sync UI pickers + labels + dots
    for (const [k] of Object.entries(UI_COLOR_VARS)) {
        const val = cfg.uiColors[k];
        if (!val) continue;
        const picker = document.querySelector(`.ui-color-pick[data-ui="${k}"]`);
        const hexLbl = document.querySelector(`.ui-hex-lbl[data-ui="${k}"]`);
        const dot    = document.getElementById(`dot-${k === 'brand' ? 'brand' : 'ui-' + k}`);
        if (picker) picker.value         = val;
        if (hexLbl) hexLbl.textContent   = val;
        if (dot)    dot.style.background = val;
    }
}

// Apply notify card visual settings
function applyNotifyCard(nc) {
    if (!nc) return;
    const root = document.documentElement;
    if (nc.bg      !== undefined) root.style.setProperty('--notify-bg',       nc.bg);
    if (nc.borderC !== undefined) root.style.setProperty('--notify-border-c', nc.borderC);
    if (nc.borderW !== undefined) root.style.setProperty('--notify-border-w', nc.borderW + 'px');
    if (nc.barW    !== undefined) root.style.setProperty('--notify-bar-w',    nc.barW + 'px');
    if (nc.radius  !== undefined) root.style.setProperty('--notify-radius',   nc.radius + 'px');
    if (nc.width   !== undefined) root.style.setProperty('--notify-w',        nc.width + 'px');
    Object.assign(cfg.notifyCard, nc);

    // sync designer controls
    const pickBg = document.getElementById('pick-notify-bg');
    const hexBg  = document.getElementById('hex-notify-bg');
    const dotBg  = document.getElementById('dot-notify-bg-d');
    if (pickBg && nc.bg !== undefined) { pickBg.value = nc.bg; if (hexBg) hexBg.textContent = nc.bg; if (dotBg) dotBg.style.background = nc.bg; }

    const pickBorder = document.getElementById('pick-notify-border');
    const hexBorder  = document.getElementById('hex-notify-border');
    const dotBorder  = document.getElementById('dot-notify-border');
    if (pickBorder && nc.borderC !== undefined) { pickBorder.value = nc.borderC; if (hexBorder) hexBorder.textContent = nc.borderC; if (dotBorder) dotBorder.style.background = nc.borderC; }

    const slBw = document.getElementById('notify-border-w');
    const slBwV = document.getElementById('notify-border-w-val');
    if (slBw && nc.borderW !== undefined) { slBw.value = nc.borderW; if (slBwV) slBwV.textContent = nc.borderW + 'px'; }

    const slBarW = document.getElementById('notify-bar-w');
    const slBarWV = document.getElementById('notify-bar-w-val');
    if (slBarW && nc.barW !== undefined) { slBarW.value = nc.barW; if (slBarWV) slBarWV.textContent = nc.barW + 'px'; }

    const slR = document.getElementById('notify-radius');
    const slRV = document.getElementById('notify-radius-val');
    if (slR && nc.radius !== undefined) { slR.value = nc.radius; if (slRV) slRV.textContent = nc.radius + 'px'; }

    const slW = document.getElementById('notify-width');
    const slWV = document.getElementById('notify-width-val');
    if (slW && nc.width !== undefined) { slW.value = nc.width; if (slWV) slWV.textContent = nc.width + 'px'; }

    const shadowGrid = document.getElementById('notify-shadow-grid');
    if (shadowGrid && nc.shadow !== undefined) {
        shadowGrid.querySelectorAll('.pill').forEach(b => b.classList.toggle('active', Number(b.dataset.shadow) === nc.shadow));
    }
}

// Called on init: apply Config.UIColors from server (always authoritative)
function applyServerColors(colors) {
    if (!colors) return;
    const root = document.documentElement;
    for (const [k, cssVar] of Object.entries(UI_COLOR_VARS)) {
        if (!colors[k]) continue;
        cfg.uiColors[k] = colors[k];
        root.style.setProperty(cssVar, colors[k]);
        if (k === 'notify-bg') root.style.setProperty('--notify-bg', colors[k]);
    }
    if (cfg.uiColors.brand) applyBrandDerivatives(cfg.uiColors.brand);
    // sync all pickers to cfg.uiColors
    for (const [k] of Object.entries(UI_COLOR_VARS)) {
        const val    = cfg.uiColors[k];
        if (!val) continue;
        const picker = document.querySelector(`.ui-color-pick[data-ui="${k}"]`);
        const hexLbl = document.querySelector(`.ui-hex-lbl[data-ui="${k}"]`);
        const dotId  = k === 'brand' ? 'dot-brand' : `dot-ui-${k}`;
        const dot    = document.getElementById(dotId);
        if (picker) picker.value         = val;
        if (hexLbl) hexLbl.textContent   = val;
        if (dot)    dot.style.background = val;
    }
}

// ── Sons ──────────────────────────────────────────────────────
let _audioCtx = null;
const _soundCache = {};
const SOUND_FILES = {
    info:    'sounds/info.wav',
    success: 'sounds/success.wav',
    warning: 'sounds/HelpNotification.wav',
    error:   'sounds/error.wav',
};

async function playSound(type, vol) {
    try {
        if (!_audioCtx) _audioCtx = new (window.AudioContext || window.webkitAudioContext)();
        if (_audioCtx.state === 'suspended') await _audioCtx.resume();
        const path = SOUND_FILES[type] || SOUND_FILES.info;
        if (!_soundCache[path]) {
            const res = await fetch(path);
            if (!res.ok) return;
            _soundCache[path] = await _audioCtx.decodeAudioData(await res.arrayBuffer());
        }
        const src  = _audioCtx.createBufferSource();
        const gain = _audioCtx.createGain();
        src.buffer      = _soundCache[path];
        gain.gain.value = Math.max(0, Math.min(1, vol ?? cfg.volume));
        src.connect(gain);
        gain.connect(_audioCtx.destination);
        src.start(0);
    } catch { /* sem áudio */ }
}

// ── Notificações ──────────────────────────────────────────────
const notifyContainer = document.getElementById('notify-container');
let activeCount = 0;

const BUILTIN = {
    info:    { icon: 'fa-solid fa-circle-info',          color: () => cfg.notifyColors.info    },
    success: { icon: 'fa-solid fa-circle-check',         color: () => cfg.notifyColors.success },
    warning: { icon: 'fa-solid fa-triangle-exclamation', color: () => cfg.notifyColors.warning },
    error:   { icon: 'fa-solid fa-circle-xmark',         color: () => cfg.notifyColors.error   },
};

function setPosition(pos) {
    cfg.position = pos;
    if (pos === 'custom') {
        notifyContainer.className = 'notify-container pos-custom';
        if (cfg.customPos) {
            notifyContainer.style.left = cfg.customPos.x + 'px';
            notifyContainer.style.top  = cfg.customPos.y + 'px';
        }
    } else {
        notifyContainer.className = `notify-container pos-${pos}`;
        notifyContainer.style.left = '';
        notifyContainer.style.top  = '';
    }
}

function getTypeInfo(type) {
    const ct = customTypes.find(t => t.id === type);
    if (ct) return { icon: ct.icon || '●', color: ct.color || cfg.uiColors.brand, custom: true };
    const bi = BUILTIN[type];
    return bi ? { icon: bi.icon, color: bi.color(), custom: false } : { icon: 'ℹ', color: cfg.notifyColors.info, custom: false };
}

function createNotify({ ntype, title, value, time, volume, style: nStyle }) {
    if (activeCount >= cfg.maxStack) return;
    activeCount++;

    const type     = ntype || 'info';
    const duration = Math.max(3000, time || 5000);
    const ti       = getTypeInfo(type);
    const enterCls = `anim-${cfg.animation}-enter`;
    const exitCls  = `anim-${cfg.animation}-exit`;
    // merge: per-notification style overrides global editor style
    const gs = cfg.notifyStyle || {};
    const s  = nStyle ? { ...gs, ...nStyle } : gs;

    const barMode    = s.bar      || 'left';
    const iconSize   = s.iconSize || 'md';
    const layout     = s.layout   || 'default';
    const showProg   = s.progress !== 'hide';

    const card = document.createElement('div');
    const typeClass = ti.custom ? 'custom' : type;
    const barClass  = barMode === 'left' ? '' : `bar-${barMode}`;
    const layoutClass = layout !== 'default' ? `layout-${layout}` : '';
    const progressClass = showProg ? '' : 'progress-hide';
    const shadowClass = cfg.notifyCard.shadow === 0 ? 'shadow-off' : '';
    const tpl = cfg.notifyTemplate && cfg.notifyTemplate !== 'default' ? `tpl-${cfg.notifyTemplate}` : '';
    card.className = `notify-card ${typeClass} icon-${iconSize} ${barClass} ${layoutClass} ${progressClass} ${shadowClass} ${tpl} ${enterCls}`.replace(/\s+/g,' ').trim();

    if (ti.custom) card.style.setProperty('--type-color', ti.color);
    if (barMode === 'top') card.style.setProperty('--bar-color', ti.custom ? ti.color : `var(--c-${type})`);

    const header = document.createElement('div');
    header.className = 'notify-header';

    const iconEl = document.createElement('span');
    iconEl.className = 'notify-icon';
    iconEl.innerHTML = iconHtml(ti.icon);

    const titleEl = document.createElement('span');
    titleEl.className = 'notify-title';
    titleEl.textContent = title || type[0].toUpperCase() + type.slice(1);

    header.append(iconEl, titleEl);

    const body = document.createElement('div');
    body.className = 'notify-body';
    body.textContent = value || '';

    const progress = document.createElement('div');
    progress.className = 'notify-progress';
    const bar = document.createElement('div');
    bar.className = 'notify-progress-bar';
    progress.appendChild(bar);

    card.append(header, body, progress);
    notifyContainer.appendChild(card);

    requestAnimationFrame(() => {
        bar.style.transition = `transform ${duration}ms linear`;
        bar.style.transform  = 'scaleX(0)';
    });

    playSound(type, volume ?? cfg.volume);

    const timer = setTimeout(() => dismiss(), duration);
    function dismiss() {
        clearTimeout(timer);
        card.classList.remove(enterCls);
        card.classList.add(exitCls);
        setTimeout(() => { card.remove(); activeCount = Math.max(0, activeCount - 1); }, 220);
    }
}

// ── Tabs ──────────────────────────────────────────────────────
const overlay = document.getElementById('settings-overlay');

const TAB_TITLE_KEYS = {
    types:    'tab_title_types',
    settings: 'tab_title_settings',
    designer: 'tab_title_designer',
    broadcast:'tab_title_broadcast',
};

function switchTab(name) {
    overlay.querySelectorAll('.nav-item').forEach(b => b.classList.toggle('active', b.dataset.tab === name));
    overlay.querySelectorAll('.tab-pane').forEach(p => p.classList.toggle('active', p.id === `tab-${name}`));
    const titleEl = document.getElementById('content-topbar-title');
    if (titleEl) titleEl.textContent = L(TAB_TITLE_KEYS[name] || name);
}

overlay.querySelectorAll('.nav-item').forEach(btn => {
    btn.addEventListener('click', () => switchTab(btn.dataset.tab));
});

// ── Posição ───────────────────────────────────────────────────
const posGrid       = document.getElementById('position-grid');
const btnDragToggle = document.getElementById('btn-drag-toggle');
const dragHud       = document.getElementById('drag-hud');
const btnDragCancel = document.getElementById('btn-drag-cancel');
const btnDragApply  = document.getElementById('btn-drag-apply');

let dragging       = false;
let _disableDrag   = null;
let _pendingPos    = null;
let _savedOverlayState = false;

posGrid.querySelectorAll('.pos-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        posGrid.querySelectorAll('.pos-btn').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        stopDrag(false);
        cfg.customPos = null;
        setPosition(btn.dataset.pos);
    });
});

function enableDragModeEl(el, onMove) {
    let ox = 0, oy = 0, held = false;
    function down(e) {
        if (e.button !== 0) return;
        held = true;
        const r = el.getBoundingClientRect();
        ox = e.clientX - r.left; oy = e.clientY - r.top;
        el.style.cursor = 'grabbing';
        e.preventDefault();
    }
    function move(e) {
        if (!held) return;
        const x = Math.max(0, e.clientX - ox);
        const y = Math.max(0, e.clientY - oy);
        el.style.left   = x + 'px';
        el.style.top    = y + 'px';
        el.style.right  = 'auto';
        el.style.bottom = 'auto';
        onMove(x, y);
    }
    function up() { held = false; el.style.cursor = 'grab'; }
    el.addEventListener('mousedown', down);
    document.addEventListener('mousemove', move);
    document.addEventListener('mouseup', up);
    return () => {
        el.removeEventListener('mousedown', down);
        document.removeEventListener('mousemove', move);
        document.removeEventListener('mouseup', up);
    };
}

function startDrag() {
    dragging = true;
    _pendingPos = cfg.customPos ? { ...cfg.customPos } : null;

    // close overlay, show HUD
    _savedOverlayState = !overlay.hasAttribute('hidden');
    overlay.setAttribute('hidden', '');
    dragHud.removeAttribute('hidden');

    posGrid.querySelectorAll('.pos-btn').forEach(b => b.classList.remove('active'));

    // build draggable notification placeholder
    notifyContainer.className = 'notify-container pos-custom';
    notifyContainer.style.cursor = 'grab';
    notifyContainer.style.pointerEvents = 'all';

    // create placeholder card if not present
    if (!document.getElementById('drag-ph')) {
        const ph = document.createElement('div');
        ph.id = 'drag-ph';
        ph.className = 'notify-card info';
        ph.style.cssText = 'pointer-events:all;cursor:grab;user-select:none';
        ph.innerHTML = `
            <div class="notify-header">
                <span class="notify-icon"><i class="fa-solid fa-up-down-left-right"></i></span>
                <span class="notify-title">${L('pos_drag_btn')}</span>
            </div>
            <div class="notify-body">${L('drag_hud_label')}</div>
            <div class="notify-progress"><div class="notify-progress-bar" style="transform:scaleX(.4)"></div></div>`;
        notifyContainer.appendChild(ph);
    }

    // center on screen if no custom pos
    const vw = window.innerWidth, vh = window.innerHeight;
    const startX = _pendingPos ? _pendingPos.x : Math.round(vw / 2 - 170);
    const startY = _pendingPos ? _pendingPos.y : Math.round(vh / 2 - 50);
    notifyContainer.style.left = startX + 'px';
    notifyContainer.style.top  = startY + 'px';
    _pendingPos = { x: startX, y: startY };

    _disableDrag = enableDragModeEl(notifyContainer, (x, y) => {
        _pendingPos = { x, y };
    });
}

function stopDrag(apply) {
    if (!dragging) return;
    dragging = false;

    const ph = document.getElementById('drag-ph');
    if (ph) ph.remove();
    notifyContainer.style.cursor = '';
    notifyContainer.style.pointerEvents = '';
    if (_disableDrag) { _disableDrag(); _disableDrag = null; }

    dragHud.setAttribute('hidden', '');

    if (apply && _pendingPos) {
        cfg.customPos = { ..._pendingPos };
        cfg.position  = 'custom';
        setPosition('custom');
    } else {
        // restore previous position
        setPosition(cfg.position);
    }
    _pendingPos = null;

    // reopen settings if it was open before
    if (_savedOverlayState) {
        overlay.removeAttribute('hidden');
    }
}

btnDragToggle.addEventListener('click', () => {
    if (dragging) stopDrag(false);
    else startDrag();
});
btnDragCancel.addEventListener('click', () => stopDrag(false));
btnDragApply.addEventListener('click',  () => stopDrag(true));

// ── Aparência ─────────────────────────────────────────────────
const sliderVol    = document.getElementById('setting-volume');
const sliderVolVal = document.getElementById('setting-volume-val');
const sliderStack  = document.getElementById('setting-stack');
const sliderStVal  = document.getElementById('setting-stack-val');
const animGrid     = document.getElementById('anim-grid');

sliderVol.addEventListener('input',   () => sliderVolVal.textContent = sliderVol.value + '%');
sliderStack.addEventListener('input', () => sliderStVal.textContent  = sliderStack.value);

animGrid.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => {
        animGrid.querySelectorAll('.pill').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        cfg.animation = btn.dataset.anim;
    });
});

overlay.querySelectorAll('.btn-sound').forEach(btn => {
    btn.addEventListener('click', () => playSound(btn.dataset.sound, sliderVol.value / 100));
});

// Notify type color pickers (info/success/warning/error) — saved to DB
overlay.querySelectorAll('.type-color-pick').forEach(picker => {
    picker.addEventListener('input', () => {
        const type = picker.dataset.type;
        const val  = picker.value;
        const lbl  = overlay.querySelector(`.color-hex-lbl[data-type="${type}"]`);
        const dot  = document.getElementById(`dot-${type}`);
        if (lbl) lbl.textContent  = val;
        if (dot) dot.style.background = val;
        cfg.notifyColors[type] = val;
        document.documentElement.style.setProperty(NOTIFY_COLOR_VARS[type], val);
        updateStylePreview();
    });
});

// UI color pickers (brand + panel colors) — saved to DB
overlay.querySelectorAll('.ui-color-pick').forEach(picker => {
    picker.addEventListener('input', () => {
        const key = picker.dataset.ui;
        const val = picker.value;
        const lbl = overlay.querySelector(`.ui-hex-lbl[data-ui="${key}"]`);
        const dot = document.getElementById(key === 'brand' ? 'dot-brand' : `dot-ui-${key}`);
        if (lbl) lbl.textContent  = val;
        if (dot) dot.style.background = val;
        cfg.uiColors[key] = val;
        const cssVar = UI_COLOR_VARS[key];
        if (cssVar) document.documentElement.style.setProperty(cssVar, val);
        if (key === 'brand') applyBrandDerivatives(val);
        updateStylePreview();
    });
});


document.getElementById('btn-reset-ui-colors')?.addEventListener('click', () => {
    cfg.uiColors = { ...DEFAULTS.uiColors };
    applyUiColors(cfg.uiColors);
});

// ── Notify card visual controls (Designer tab) ─────────────────
function bindCardControl(pickId, hexId, dotId, key, isColor) {
    const pick = document.getElementById(pickId);
    if (!pick) return;
    pick.addEventListener('input', () => {
        const val = isColor ? pick.value : Number(pick.value);
        if (hexId) { const h = document.getElementById(hexId); if (h) h.textContent = isColor ? val : val + 'px'; }
        if (dotId) { const d = document.getElementById(dotId); if (d && isColor) d.style.background = val; }
        cfg.notifyCard[key] = val;
        applyNotifyCard({ [key]: val });
        updateStylePreview();
    });
}
bindCardControl('pick-notify-bg',     'hex-notify-bg',     'dot-notify-bg-d',   'bg',      true);
bindCardControl('pick-notify-border', 'hex-notify-border', 'dot-notify-border', 'borderC', true);

function bindCardSlider(sliderId, labelId, key) {
    const sl = document.getElementById(sliderId);
    if (!sl) return;
    sl.addEventListener('input', () => {
        const val = Number(sl.value);
        const lbl = document.getElementById(labelId);
        if (lbl) lbl.textContent = val + 'px';
        cfg.notifyCard[key] = val;
        applyNotifyCard({ [key]: val });
        updateStylePreview();
    });
}
bindCardSlider('notify-border-w', 'notify-border-w-val', 'borderW');
bindCardSlider('notify-bar-w',    'notify-bar-w-val',    'barW');
bindCardSlider('notify-radius',   'notify-radius-val',   'radius');
bindCardSlider('notify-width',    'notify-width-val',    'width');

// Template grid
document.getElementById('tpl-grid')?.querySelectorAll('.tpl-btn').forEach(btn => {
    btn.addEventListener('click', () => {
        document.getElementById('tpl-grid').querySelectorAll('.tpl-btn').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        cfg.notifyTemplate = btn.dataset.tpl;
        updateStylePreview();
    });
});

document.getElementById('notify-shadow-grid')?.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => {
        document.getElementById('notify-shadow-grid').querySelectorAll('.pill').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        cfg.notifyCard.shadow = Number(btn.dataset.shadow);
        applyNotifyCard({ shadow: cfg.notifyCard.shadow });
        updateStylePreview();
    });
});

// ── Tipos ─────────────────────────────────────────────────────
const builtinList = document.getElementById('builtin-types-list');
const customList  = document.getElementById('custom-types-list');
const addTypeForm = document.getElementById('add-type-form');
const adminWall   = document.getElementById('admin-wall');
// admin-scope-hint removed from HTML

function escHtml(s) {
    return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
}

function copyText(text) {
    if (navigator.clipboard) navigator.clipboard.writeText(text).catch(() => fbCopy(text));
    else fbCopy(text);
}
function fbCopy(text) {
    const ta = document.createElement('textarea');
    ta.value = text; Object.assign(ta.style,{position:'fixed',opacity:'0'});
    document.body.appendChild(ta); ta.select(); document.execCommand('copy'); ta.remove();
}

function getBuiltins(colorMode) {
    // colorMode: 'cssVar' | 'notifyColors' | 'cfg'
    const nc = cfg.notifyColors;
    return [
        { id: 'info',    name: L('type_name_info'),    icon: 'fa-solid fa-circle-info',          cssVar: '--c-info',    color: colorMode === 'cfg' ? nc.info    : 'var(--c-info)'    },
        { id: 'success', name: L('type_name_success'), icon: 'fa-solid fa-circle-check',         cssVar: '--c-success', color: colorMode === 'cfg' ? nc.success : 'var(--c-success)' },
        { id: 'warning', name: L('type_name_warning'), icon: 'fa-solid fa-triangle-exclamation', cssVar: '--c-warning', color: colorMode === 'cfg' ? nc.warning : 'var(--c-warning)' },
        { id: 'error',   name: L('type_name_error'),   icon: 'fa-solid fa-circle-xmark',         cssVar: '--c-error',   color: colorMode === 'cfg' ? nc.error   : 'var(--c-error)'   },
    ];
}

function exportLine(id, title) {
    const es = cfg.notifyStyle;
    const styleOpts = [];
    if (es.bar      !== 'left')    styleOpts.push(`bar = '${es.bar}'`);
    if (es.iconSize !== 'md')      styleOpts.push(`iconSize = '${es.iconSize}'`);
    if (es.layout   !== 'default') styleOpts.push(`layout = '${es.layout}'`);
    if (es.progress === 'hide')    styleOpts.push(`progress = 'hide'`);
    const styleStr = styleOpts.length ? `, { ${styleOpts.join(', ')} }` : '';
    return `exports['apex_notify']:NotifyClient(source, "${L('export_sample_msg')}", "${id}", "${title || id}", 5000${styleStr})`;
}

function iconHtml(icon) {
    if (!icon) return '<span>●</span>';
    if (icon.startsWith('fa-')) return `<i class="${icon}"></i>`;
    // bare FA name like "thumbs-up" or "fa-solid fa-star" (already handled above)
    if (/^[a-z][a-z0-9-]*$/.test(icon)) return `<i class="fa-solid fa-${icon}"></i>`;
    const safe = icon.replace(/</g,'&lt;').replace(/>/g,'&gt;');
    return `<span>${safe}</span>`;
}

function renderBuiltinTypes() {
    builtinList.innerHTML = '';
    const builtins = getBuiltins();
    for (const bt of builtins) {
        const row = document.createElement('div');
        row.className = 'type-row';
        row.style.setProperty('--type-color', `var(${bt.cssVar})`);
        row.innerHTML = `
            <span class="type-icon">${iconHtml(bt.icon)}</span>
            <span class="type-name">${bt.name}</span>
            <span class="type-id">${bt.id}</span>
            <div class="type-actions">
                <button class="btn-sm btn-copy-builtin" data-id="${bt.id}" data-name="${bt.name}">${L('btn_copy_export')}</button>
            </div>`;
        builtinList.appendChild(row);
    }
    builtinList.querySelectorAll('.btn-copy-builtin').forEach(btn => {
        btn.addEventListener('click', () => {
            copyText(exportLine(btn.dataset.id, btn.dataset.name));
            btn.textContent = L('btn_copied');
            btn.classList.add('copied');
            setTimeout(() => { btn.textContent = L('btn_copy_export'); btn.classList.remove('copied'); }, 1400);
        });
    });
}

function renderCustomTypes() {
    customList.innerHTML = '';
    if (customTypes.length === 0) {
        customList.innerHTML = `<div class="empty-hint">${L('types_empty')}</div>`;
        return;
    }
    for (const ct of customTypes) {
        const row = document.createElement('div');
        row.className = 'type-row';
        row.style.setProperty('--type-color', ct.color || 'var(--brand)');
        row.innerHTML = `
            <span class="type-icon">${iconHtml(ct.icon || '●')}</span>
            <span class="type-name">${escHtml(ct.name)}</span>
            <span class="type-id">${escHtml(ct.id)}</span>
            <div class="type-actions">
                <button class="btn-sm btn-copy-ct" data-id="${escHtml(ct.id)}" data-name="${escHtml(ct.name)}">${L('btn_copy_export')}</button>
                <button class="btn-sm btn-del btn-del-ct" data-id="${escHtml(ct.id)}">${L('btn_delete')}</button>
            </div>`;
        customList.appendChild(row);
    }
    customList.querySelectorAll('.btn-copy-ct').forEach(btn => {
        btn.addEventListener('click', () => {
            copyText(exportLine(btn.dataset.id, btn.dataset.name));
            btn.textContent = L('btn_copied');
            btn.classList.add('copied');
            setTimeout(() => { btn.textContent = L('btn_copy_export'); btn.classList.remove('copied'); }, 1400);
        });
    });
    customList.querySelectorAll('.btn-del-ct').forEach(btn => {
        btn.addEventListener('click', () => {
            customTypes = customTypes.filter(t => t.id !== btn.dataset.id);
            renderCustomTypes();
            nuiPost('saveCustomTypes', { types: customTypes });
            refreshEditorSelect();
            renderQuickRow();
        });
    });
}

document.getElementById('btn-add-type').addEventListener('click', () => {
    const idIn    = document.getElementById('new-type-id');
    const nameIn  = document.getElementById('new-type-name');
    const iconIn  = document.getElementById('new-type-icon');
    const colorIn = document.getElementById('new-type-color');
    const id   = idIn.value.trim().toLowerCase().replace(/\s+/g,'_');
    const name = nameIn.value.trim();
    if (!id || !name) { (id ? nameIn : idIn).focus(); return; }
    if (customTypes.find(t => t.id === id) || ['info','success','warning','error'].includes(id)) {
        idIn.style.borderColor = 'var(--c-error)';
        setTimeout(() => { idIn.style.borderColor = ''; }, 1400);
        return;
    }
    customTypes.push({ id, name, icon: iconIn.value.trim() || '●', color: colorIn.value });
    idIn.value = nameIn.value = '';
    iconIn.value = '';
    renderCustomTypes();
    nuiPost('saveCustomTypes', { types: customTypes });
    refreshEditorSelect();
    renderQuickRow();
});

// ── Designer / Editor ─────────────────────────────────────────
const editorTitle    = document.getElementById('editor-title');
const editorMessage  = document.getElementById('editor-message');
const editorDuration = document.getElementById('editor-duration');
const quickRow       = document.getElementById('quick-row');

// ── Custom select ──────────────────────────────────────────────
let _editorTypeValue = 'info';
const csdDisplay    = document.getElementById('editor-type-display');
const csdDropdown   = document.getElementById('editor-type-dropdown');
const csdIcon       = document.getElementById('csd-icon');
const csdLabel      = document.getElementById('csd-label');

function getTypeIcon(id) {
    const icons = { info:'fa-solid fa-circle-info', success:'fa-solid fa-circle-check', warning:'fa-solid fa-triangle-exclamation', error:'fa-solid fa-circle-xmark' };
    if (icons[id]) return icons[id];
    const ct = customTypes.find(t => t.id === id);
    return ct ? (ct.icon || '●') : 'fa-solid fa-bell';
}
function getTypeColor(id) {
    const vars = { info:'var(--c-info)', success:'var(--c-success)', warning:'var(--c-warning)', error:'var(--c-error)' };
    if (vars[id]) return vars[id];
    const ct = customTypes.find(t => t.id === id);
    return ct ? (ct.color || 'var(--brand)') : 'var(--brand)';
}

function csdOpen() {
    csdDropdown.removeAttribute('hidden');
    csdDisplay.classList.add('open');
}
function csdClose() {
    csdDropdown.setAttribute('hidden', '');
    csdDisplay.classList.remove('open');
}
function csdSelect(id, name, icon, color) {
    _editorTypeValue = id;
    csdIcon.innerHTML = iconHtml(icon);
    csdIcon.style.color = color;
    csdLabel.textContent = name;
    csdDropdown.querySelectorAll('.csd-option').forEach(o => o.classList.toggle('selected', o.dataset.val === id));
    csdClose();
    updateStylePreview();
}

csdDisplay.addEventListener('click', (e) => {
    e.stopPropagation();
    if (csdDropdown.hasAttribute('hidden')) csdOpen(); else csdClose();
});
document.addEventListener('click', () => {
    csdClose();
    bcDropdown?.setAttribute('hidden', '');
    bcDisplay?.classList.remove('open');
});
csdDropdown.addEventListener('click', e => e.stopPropagation());

function refreshEditorSelect() {
    const all = [
        ...getBuiltins(),
        ...customTypes.map(ct => ({ id: ct.id, name: ct.name, icon: ct.icon || '●', color: ct.color || 'var(--brand)' })),
    ];
    csdDropdown.innerHTML = '';
    for (const t of all) {
        const opt = document.createElement('div');
        opt.className = 'csd-option' + (_editorTypeValue === t.id ? ' selected' : '');
        opt.dataset.val = t.id;
        opt.innerHTML = `<span class="csd-option-icon" style="color:${t.color}">${iconHtml(t.icon)}</span><span class="csd-option-name">${t.name}</span><span class="csd-option-id">${t.id}</span>`;
        opt.addEventListener('click', () => csdSelect(t.id, t.name, t.icon, t.color));
        csdDropdown.appendChild(opt);
    }
    // keep selected valid
    const still = all.find(t => t.id === _editorTypeValue);
    if (still) {
        csdIcon.innerHTML = iconHtml(still.icon);
        csdIcon.style.color = still.color;
        csdLabel.textContent = still.name;
    } else if (all.length) {
        csdSelect(all[0].id, all[0].name, all[0].icon, all[0].color);
    }
}

// ── Style pills (global editorStyle = cfg.notifyStyle) ────────
function bindPillGroup(gridId, stateKey) {
    const grid = document.getElementById(gridId);
    if (!grid) return;
    grid.querySelectorAll('.pill').forEach(btn => {
        btn.addEventListener('click', () => {
            grid.querySelectorAll('.pill').forEach(b => b.classList.remove('active'));
            btn.classList.add('active');
        });
    });
}
bindPillGroup('bar-style-grid',  'bar');
bindPillGroup('icon-size-grid',  'iconsize');
bindPillGroup('layout-grid',     'layout');
bindPillGroup('progress-grid',   'progress');

document.getElementById('bar-style-grid')?.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => { cfg.notifyStyle.bar = btn.dataset.bar; updateStylePreview(); });
});
document.getElementById('icon-size-grid')?.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => { cfg.notifyStyle.iconSize = btn.dataset.iconsize; updateStylePreview(); });
});
document.getElementById('layout-grid')?.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => { cfg.notifyStyle.layout = btn.dataset.layout; updateStylePreview(); });
});
document.getElementById('progress-grid')?.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => { cfg.notifyStyle.progress = btn.dataset.progress; updateStylePreview(); });
});

// ── Live style preview ─────────────────────────────────────────
const stylePreviewContainer = document.getElementById('style-preview-container');

function buildStaticNotifyCard({ ntype, title, value, style: nStyle }) {
    const type = ntype || 'info';
    const ti   = getTypeInfo(type);
    const s    = nStyle || {};

    const barMode  = s.bar      || 'left';
    const iconSize = s.iconSize || 'md';
    const layout   = s.layout   || 'default';
    const showProg = s.progress !== 'hide';

    const barClass      = barMode === 'left' ? '' : `bar-${barMode}`;
    const layoutClass   = layout !== 'default' ? `layout-${layout}` : '';
    const progressClass = showProg ? '' : 'progress-hide';
    const typeClass     = ti.custom ? 'custom' : type;

    const shadowCls = cfg.notifyCard.shadow === 0 ? 'shadow-off' : '';
    const tplCls = cfg.notifyTemplate && cfg.notifyTemplate !== 'default' ? `tpl-${cfg.notifyTemplate}` : '';
    const card = document.createElement('div');
    card.className = `notify-card ${typeClass} icon-${iconSize} ${barClass} ${layoutClass} ${progressClass} ${shadowCls} ${tplCls}`.replace(/\s+/g,' ').trim();
    if (ti.custom) card.style.setProperty('--type-color', ti.color);
    if (barMode === 'top') card.style.setProperty('--bar-color', ti.custom ? ti.color : `var(--c-${type})`);

    card.innerHTML = `
        <div class="notify-header">
            <span class="notify-icon">${iconHtml(ti.icon)}</span>
            <span class="notify-title">${title || type[0].toUpperCase() + type.slice(1)}</span>
        </div>
        <div class="notify-body">${value || L('preview_sample_msg')}</div>
        <div class="notify-progress"><div class="notify-progress-bar"></div></div>`;
    return card;
}

function updateStylePreview() {
    if (!stylePreviewContainer) return;
    stylePreviewContainer.innerHTML = '';
    const type  = _editorTypeValue || 'info';
    const title = editorTitle?.value.trim() || null;
    const value = editorMessage?.value.trim() || L('preview_sample_msg');
    stylePreviewContainer.appendChild(buildStaticNotifyCard({
        ntype: type, title, value,
        style: { ...cfg.notifyStyle },
    }));
}

// Update preview when user types in title/message fields
document.getElementById('editor-title')?.addEventListener('input',   updateStylePreview);
document.getElementById('editor-message')?.addEventListener('input', updateStylePreview);

function renderQuickRow() {
    quickRow.innerHTML = '';
    const all = [
        ...getBuiltins('cfg'),
        ...customTypes.map(ct => ({ id:ct.id, name:ct.name, icon:ct.icon||'fa-solid fa-bell', color:ct.color||cfg.uiColors.brand })),
    ];
    for (const t of all) {
        const btn = document.createElement('button');
        btn.className = 'btn-quick';
        btn.style.setProperty('--qcolor', t.color);
        btn.innerHTML = `${iconHtml(t.icon)}${t.name}`;
        btn.addEventListener('click', () => {
            createNotify({ ntype: t.id, title: t.name, value: L('preview_quick_msg'), time: 4000, volume: sliderVol.value / 100 });
        });
        quickRow.appendChild(btn);
    }
}

// ── Broadcast tab ─────────────────────────────────────────────
let _bcTypeValue = 'info';
const bcDisplay  = document.getElementById('bc-type-display');
const bcDropdown = document.getElementById('bc-type-dropdown');
const bcCsdIcon  = document.getElementById('bc-csd-icon');
const bcCsdLabel = document.getElementById('bc-csd-label');
const bcPreview  = document.getElementById('bc-preview-container');
let _bcTarget = 'all';

function bcSelect(id, name, icon, color) {
    _bcTypeValue = id;
    if (bcCsdIcon)  { bcCsdIcon.innerHTML = iconHtml(icon); bcCsdIcon.style.color = color; }
    if (bcCsdLabel) bcCsdLabel.textContent = name;
    bcDropdown?.querySelectorAll('.csd-option').forEach(o => o.classList.toggle('selected', o.dataset.val === id));
    bcDropdown?.setAttribute('hidden', '');
    bcDisplay?.classList.remove('open');
    updateBcPreview();
}

function refreshBcSelect() {
    if (!bcDropdown) return;
    const all = [
        ...getBuiltins(),
        ...customTypes.map(ct => ({ id: ct.id, name: ct.name, icon: ct.icon || '●', color: ct.color || 'var(--brand)' })),
    ];
    bcDropdown.innerHTML = '';
    for (const t of all) {
        const opt = document.createElement('div');
        opt.className = 'csd-option' + (_bcTypeValue === t.id ? ' selected' : '');
        opt.dataset.val = t.id;
        opt.innerHTML = `<span class="csd-option-icon" style="color:${t.color}">${iconHtml(t.icon)}</span><span class="csd-option-name">${t.name}</span><span class="csd-option-id">${t.id}</span>`;
        opt.addEventListener('click', () => bcSelect(t.id, t.name, t.icon, t.color));
        bcDropdown.appendChild(opt);
    }
    const still = all.find(t => t.id === _bcTypeValue);
    if (still) {
        if (bcCsdIcon)  { bcCsdIcon.innerHTML = iconHtml(still.icon); bcCsdIcon.style.color = still.color; }
        if (bcCsdLabel) bcCsdLabel.textContent = still.name;
    } else if (all.length) {
        bcSelect(all[0].id, all[0].name, all[0].icon, all[0].color);
    }
}

bcDisplay?.addEventListener('click', e => {
    e.stopPropagation();
    if (bcDropdown?.hasAttribute('hidden')) {
        bcDropdown.removeAttribute('hidden'); bcDisplay.classList.add('open');
    } else {
        bcDropdown?.setAttribute('hidden', ''); bcDisplay?.classList.remove('open');
    }
});
bcDropdown?.addEventListener('click', e => e.stopPropagation());

document.getElementById('bc-target-grid')?.querySelectorAll('.pill').forEach(btn => {
    btn.addEventListener('click', () => {
        document.getElementById('bc-target-grid').querySelectorAll('.pill').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        _bcTarget = btn.dataset.target;
        document.getElementById('bc-job-row')?.toggleAttribute('hidden', _bcTarget !== 'job');
    });
});

function updateBcPreview() {
    if (!bcPreview) return;
    bcPreview.innerHTML = '';
    const type  = _bcTypeValue || 'info';
    const title = document.getElementById('bc-title')?.value.trim() || null;
    const value = document.getElementById('bc-message')?.value.trim() || L('preview_sample_msg');
    bcPreview.appendChild(buildStaticNotifyCard({ ntype: type, title, value, style: { ...cfg.notifyStyle } }));
}

document.getElementById('bc-title')?.addEventListener('input',   updateBcPreview);
document.getElementById('bc-message')?.addEventListener('input', updateBcPreview);

document.getElementById('btn-bc-send')?.addEventListener('click', () => {
    const msg   = document.getElementById('bc-message')?.value.trim();
    const title = document.getElementById('bc-title')?.value.trim() || null;
    const dur   = parseInt(document.getElementById('bc-duration')?.value, 10) || 6000;
    if (!msg) { document.getElementById('bc-message')?.focus(); return; }

    if (_bcTarget === 'job') {
        const job = document.getElementById('bc-job')?.value.trim();
        if (!job) { document.getElementById('bc-job')?.focus(); return; }
        nuiPost('broadcastJob', { job, message: msg, nType: _bcTypeValue, title, duration: dur });
    } else {
        nuiPost('broadcastAll', { message: msg, nType: _bcTypeValue, title, duration: dur });
    }

    const confirm = document.getElementById('bc-sent-confirm');
    if (confirm) {
        confirm.removeAttribute('hidden');
        setTimeout(() => confirm.setAttribute('hidden', ''), 2200);
    }
});

// ── Test button: fire all 4 built-in notifications
document.getElementById('btn-preview-send')?.addEventListener('click', () => {
    const vol = sliderVol.value / 100;
    const msg = L('test_notify_message');
    let delay = 0;
    for (const t of getBuiltins('cfg')) {
        setTimeout(() => {
            createNotify({ ntype: t.id, title: t.name, value: msg, time: 5000, volume: vol });
        }, delay);
        delay += 350;
    }
});

// Designer: apply global style
document.getElementById('btn-apply-style')?.addEventListener('click', () => {
    nuiPost('closeSettings', { settings: gatherSettings(), isAdmin });
    const confirm = document.getElementById('apply-style-confirm');
    if (confirm) {
        confirm.removeAttribute('hidden');
        setTimeout(() => confirm.setAttribute('hidden', ''), 2200);
    }
});

// ── Populate / Open / Close ───────────────────────────────────
function populateSettings() {
    sliderVol.value        = Math.round(cfg.volume * 100);
    sliderVolVal.textContent = sliderVol.value + '%';
    sliderStack.value      = cfg.maxStack;
    sliderStVal.textContent  = cfg.maxStack;

    posGrid.querySelectorAll('.pos-btn').forEach(btn =>
        btn.classList.toggle('active', btn.dataset.pos === cfg.position && cfg.position !== 'custom'));
    animGrid.querySelectorAll('.pill').forEach(btn =>
        btn.classList.toggle('active', btn.dataset.anim === cfg.animation));

    document.getElementById('tpl-grid')?.querySelectorAll('.tpl-btn').forEach(btn =>
        btn.classList.toggle('active', btn.dataset.tpl === (cfg.notifyTemplate || 'default')));

    addTypeForm.toggleAttribute('hidden', !isAdmin);
    adminWall.toggleAttribute('hidden', isAdmin);
    document.getElementById('nav-broadcast')?.toggleAttribute('hidden', !isAdmin);

    // sync style pills to cfg.notifyStyle
    const ns = cfg.notifyStyle || {};
    document.getElementById('bar-style-grid')?.querySelectorAll('.pill').forEach(b =>
        b.classList.toggle('active', b.dataset.bar === (ns.bar || 'left')));
    document.getElementById('icon-size-grid')?.querySelectorAll('.pill').forEach(b =>
        b.classList.toggle('active', b.dataset.iconsize === (ns.iconSize || 'md')));
    document.getElementById('layout-grid')?.querySelectorAll('.pill').forEach(b =>
        b.classList.toggle('active', b.dataset.layout === (ns.layout || 'default')));
    document.getElementById('progress-grid')?.querySelectorAll('.pill').forEach(b =>
        b.classList.toggle('active', b.dataset.progress === (ns.progress || 'show')));

    applyNotifyColors(cfg.notifyColors);
    applyUiColors(cfg.uiColors);
    applyNotifyCard(cfg.notifyCard);
    renderBuiltinTypes();
    renderCustomTypes();
    refreshEditorSelect();
    refreshBcSelect();
    renderQuickRow();
    setPosition(cfg.position);
    updateStylePreview();
    updateBcPreview();
}

function gatherSettings() {
    return {
        position:       cfg.position,
        customPos:      cfg.position === 'custom' ? cfg.customPos : null,
        animation:      cfg.animation,
        volume:         sliderVol.value / 100,
        maxStack:       parseInt(sliderStack.value, 10),
        notifyTemplate: cfg.notifyTemplate || 'default',
        notifyStyle:    { ...cfg.notifyStyle  },
        notifyCard:     { ...cfg.notifyCard   },
        notifyColors:   { ...cfg.notifyColors },
        uiColors:       { ...cfg.uiColors     },
    };
}

function animClose(cb) {
    overlay.classList.remove('opening');
    overlay.classList.add('closing');
    setTimeout(() => {
        overlay.setAttribute('hidden', '');
        overlay.classList.remove('closing');
        if (cb) cb();
    }, 190);
}

function animOpen() {
    overlay.removeAttribute('hidden');
    overlay.classList.remove('closing');
    overlay.classList.add('opening');
    setTimeout(() => overlay.classList.remove('opening'), 280);
}

function applyAndClose() {
    cfg.volume   = sliderVol.value / 100;
    cfg.maxStack = parseInt(sliderStack.value, 10);
    stopDrag(false);
    nuiPost('closeSettings', { settings: gatherSettings(), isAdmin });
    animClose();
}

function openSettings(serverSettings, adminMode, serverTypes) {
    isAdmin = !!adminMode;
    if (serverSettings) {
        if (serverSettings.position     !== undefined) cfg.position     = serverSettings.position;
        if (serverSettings.customPos    !== undefined) cfg.customPos    = serverSettings.customPos;
        if (serverSettings.animation      !== undefined) cfg.animation      = serverSettings.animation;
        if (serverSettings.volume         !== undefined) cfg.volume         = serverSettings.volume;
        if (serverSettings.maxStack       !== undefined) cfg.maxStack       = serverSettings.maxStack;
        if (serverSettings.notifyTemplate !== undefined) cfg.notifyTemplate = serverSettings.notifyTemplate;
        if (serverSettings.notifyStyle)  cfg.notifyStyle  = { ...DEFAULTS.notifyStyle,  ...serverSettings.notifyStyle  };
        if (serverSettings.notifyCard)   cfg.notifyCard   = { ...DEFAULTS.notifyCard,   ...serverSettings.notifyCard   };
        if (serverSettings.notifyColors) cfg.notifyColors = { ...DEFAULTS.notifyColors, ...serverSettings.notifyColors };
    }
    if (Array.isArray(serverTypes)) { customTypes = serverTypes; }

    populateSettings();
    switchTab('types');
    animOpen();
}

// ── Confirm dialog ────────────────────────────────────────────
function showConfirm(title, message, onConfirm) {
    const existing = document.getElementById('apex-confirm-overlay');
    if (existing) existing.remove();

    const backdrop = document.createElement('div');
    backdrop.id = 'apex-confirm-overlay';
    backdrop.innerHTML = `
        <div id="apex-confirm-box">
            <div class="confirm-title">${title}</div>
            <div class="confirm-message">${message}</div>
            <div class="confirm-btns">
                <button class="btn-ghost" id="confirm-cancel">Cancelar</button>
                <button class="btn-primary" id="confirm-ok">Confirmar</button>
            </div>
        </div>`;
    document.body.appendChild(backdrop);

    const close = () => backdrop.remove();
    document.getElementById('confirm-cancel').addEventListener('click', close);
    document.getElementById('confirm-ok').addEventListener('click', () => {
        close();
        onConfirm();
    });
    backdrop.addEventListener('click', e => { if (e.target === backdrop) close(); });
}

// footer buttons
document.getElementById('settings-close-btn').addEventListener('click', applyAndClose);
document.getElementById('btn-save').addEventListener('click', applyAndClose);
document.getElementById('btn-reset').addEventListener('click', () => {
    showConfirm(
        L('reset_title'),
        L('reset_body'),
        () => {
            nuiPost('resetSettings');
        }
    );
});
document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && !overlay.hasAttribute('hidden')) applyAndClose();
});

// ── Boot ──────────────────────────────────────────────────────
nuiPost('ready');

window.addEventListener('message', ({ data }) => {
    if (!data?.action) return;
    switch (data.action) {

        case 'init':
            // all settings come from DB (server authoritative)
            if (data.position       !== undefined) cfg.position       = data.position;
            if (data.customPos      !== undefined) cfg.customPos      = data.customPos;
            if (data.animation      !== undefined) cfg.animation      = data.animation;
            if (data.volume         !== undefined) cfg.volume         = data.volume;
            if (data.maxStack       !== undefined) cfg.maxStack       = data.maxStack;
            if (data.notifyTemplate !== undefined) cfg.notifyTemplate = data.notifyTemplate;
            if (data.notifyStyle)  cfg.notifyStyle  = { ...DEFAULTS.notifyStyle,  ...data.notifyStyle  };
            if (data.notifyCard)   cfg.notifyCard   = { ...DEFAULTS.notifyCard,   ...data.notifyCard   };
            if (data.notifyColors) cfg.notifyColors = { ...DEFAULTS.notifyColors, ...data.notifyColors };
            if (data.customTypes)  customTypes = data.customTypes;
            if (data.locale)       applyLocale(data.locale);
            // apply all settings from DB to CSS + DOM
            applyNotifyColors(cfg.notifyColors);
            applyUiColors(cfg.uiColors);
            applyNotifyCard(cfg.notifyCard);
            // server config.lua colors — always authoritative
            if (data.colors) applyServerColors(data.colors);
            setPosition(cfg.position);
            // refresh panel UI if open (e.g. after reset)
            if (!overlay.hasAttribute('hidden')) populateSettings();
            break;

        case 'Notify':
            createNotify(data);
            break;

        case 'OpenSettings':
            if (data.locale) applyLocale(data.locale);
            openSettings(data.settings, data.isAdmin, data.customTypes);
            if (data.colors) applyServerColors(data.colors);
            break;

        case 'CloseSettings':
            animClose();
            break;
    }
});

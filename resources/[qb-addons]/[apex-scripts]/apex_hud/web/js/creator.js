// APEX HUD — the Creator: full drag-and-drop studio over the live HUD.
(function () {
  window.APX = window.APX || {};
  const Store = () => APX.Store;
  const icon = (n) => APX.icon(n);
  const L = (k, f) => APX.L(k, f);

  const ACCENT_SWATCHES = ['#1F5EFF', '#C8FF00', '#FF6B35', '#C084FC', '#2BD576', '#38BDF8', '#E5564B', '#F4F4F5'];
  const CANVAS_SWATCHES = ['#0A0A0B', '#0C0E08', '#120D0A', '#0D0A14', '#0A100C', '#101014'];
  const STAT_LIST = [
    { id: 'health', lkey: 'v_health' }, { id: 'armour', lkey: 'v_armour' },
    { id: 'hunger', lkey: 'v_hunger' }, { id: 'thirst', lkey: 'v_thirst' },
    { id: 'stamina', lkey: 'v_stamina' }, { id: 'oxygen', lkey: 'v_oxygen' },
    { id: 'stress', lkey: 'v_stress' },
  ];

  const SCHEMAS = {
    status: {
      archetypes: [
        { id: 'pills', label: 'Pills' }, { id: 'bars', label: 'Bars' },
        { id: 'segments', label: 'Segments' }, { id: 'orbs', label: 'Orbs' },
        { id: 'tiles', label: 'Tiles' }, { id: 'edge', label: 'Edge' },
        { id: 'dots', label: 'Dots' }, { id: 'glyphs', label: 'Glyphs' },
      ],
      opts: [
        { type: 'toggle', path: 'opts.bg', label: 'Background' },
        { type: 'select', path: 'opts.direction', label: 'Direction', options: [['row', 'Row'], ['column', 'Column']] },
        { type: 'toggle', path: 'opts.values', label: 'Values' },
      ],
      statColors: true,
      thresholds: true,
    },
    minimap: {
      archetypes: [
        { id: 'seam', label: 'Seam' }, { id: 'hairline', label: 'Hairline' },
        { id: 'corners', label: 'Corners' }, { id: 'glow', label: 'Glow' },
        { id: 'none', label: 'None' },
      ],
      opts: [
        { type: 'slider', key: 'ox', styleKeyed: true, label: 'Radar X', min: -120, max: 120, step: 1, minimap: true },
        { type: 'slider', key: 'oy', styleKeyed: true, label: 'Radar Y', min: -120, max: 120, step: 1, minimap: true },
        { type: 'slider', key: 'rw', styleKeyed: true, label: 'Radar W %', min: -25, max: 25, step: 1, minimap: true },
        { type: 'slider', key: 'rh', styleKeyed: true, label: 'Radar H %', min: -25, max: 25, step: 1, minimap: true },
      ],
    },
    compass: {
      archetypes: [
        { id: 'tape', label: 'Tape' }, { id: 'strip', label: 'Strip' },
        { id: 'chip', label: 'Chip' }, { id: 'rose', label: 'Rose' },
        { id: 'degrees', label: 'Degrees' },
      ],
      opts: [
        { type: 'toggle', path: 'opts.bg', label: 'Background' },
        { type: 'toggle', path: 'opts.degrees', label: 'Degrees' },
        { type: 'toggle', path: 'opts.street', label: 'Street under' },
        { type: 'slider', path: 'opts.width', label: 'Width', min: 220, max: 560, step: 10, rebuild: true },
      ],
    },
    location: {
      archetypes: [
        { id: 'card', label: 'Card' }, { id: 'split', label: 'Split' },
        { id: 'inline', label: 'Inline' }, { id: 'stacked', label: 'Stacked' },
      ],
      opts: [
        { type: 'toggle', path: 'opts.bg', label: 'Background' },
        { type: 'toggle', path: 'opts.zone', label: 'Zone' },
      ],
    },
    clock: {
      archetypes: [{ id: 'chip', label: 'Chip' }, { id: 'block', label: 'Block' }, { id: 'mono', label: 'Mono' }],
      opts: [{ type: 'toggle', path: 'opts.bg', label: 'Background' }],
    },
    identity: {
      archetypes: [
        { id: 'stack', label: 'Stack' }, { id: 'dock', label: 'Dock' },
        { id: 'card', label: 'Card' }, { id: 'strip', label: 'Strip' },
      ],
      opts: [
        { type: 'toggle', path: 'opts.bg', label: 'Background' },
        { type: 'toggle', path: 'opts.avatar', label: 'Avatar' },
        { type: 'toggle', path: 'opts.id', label: 'ID' },
        { type: 'toggle', path: 'opts.job', label: 'Job' },
        { type: 'toggle', path: 'opts.cash', label: 'Cash' },
        { type: 'toggle', path: 'opts.bank', label: 'Bank' },
      ],
    },
    voice: {
      archetypes: [
        { id: 'pill', label: 'Pill' }, { id: 'orb', label: 'Orb' },
        { id: 'bars', label: 'Bars' }, { id: 'dot', label: 'Dot' },
      ],
      opts: [
        { type: 'toggle', path: 'opts.bg', label: 'Background' },
        { type: 'toggle', path: 'opts.radio', label: 'Radio badge' },
      ],
    },
    weapon: {
      archetypes: [
        { id: 'chip', label: 'Chip' }, { id: 'card', label: 'Card' },
        { id: 'slot', label: 'Slot' }, { id: 'minimal', label: 'Minimal' },
      ],
      opts: [{ type: 'toggle', path: 'opts.bg', label: 'Background' }],
    },
    speedo: {
      archetypes: [
        { id: 'classic', label: 'Classic' }, { id: 'needle', label: 'Needle' },
        { id: 'apex', label: 'Apex' }, { id: 'ring', label: 'Ring' },
        { id: 'arc', label: 'Arc' }, { id: 'race', label: 'Race' },
        { id: 'digits', label: 'Digits' }, { id: 'slim', label: 'Slim' },
        { id: 'marine', label: 'Marine' }, { id: 'avionics', label: 'Avionics' },
        { id: 'cycle', label: 'Cycle' }, { id: 'fitness', label: 'Fitness' },
        { id: 'bikebar', label: 'Bar' }, { id: 'helm', label: 'Helm' },
        { id: 'regatta', label: 'Regatta' }, { id: 'jethud', label: 'Jet HUD' },
        { id: 'cockpit', label: 'Cockpit' }, { id: 'loco', label: 'Loco' },
      ],
      opts: [
        { type: 'toggle', path: 'opts.rpm', label: 'RPM bar' },
        { type: 'toggle', path: 'opts.gear', label: 'Gear' },
        { type: 'toggle', path: 'opts.fuel', label: 'Fuel' },
        { type: 'toggle', path: 'opts.engine', label: 'Engine health' },
        { type: 'toggle', path: 'opts.limitFlash', label: 'Limit flash' },
      ],
    },
    speedlimit: {
      archetypes: [
        { id: 'eu', label: 'EU sign' }, { id: 'us', label: 'US sign' },
        { id: 'chip', label: 'Chip' },
      ],
      opts: [],
    },
    logo: { archetypes: [{ id: 'plain', label: 'Plain' }], opts: [] },
  };

  // ── DOM scaffolding ──────────────────────────────────────────────────────
  let built = false;
  let selected = null;
  let activeTab = 'elements';
  let speedoClass = 'car';   // which vehicle class the speedo inspector edits
  const SPEEDO_CLASSES = [['car', 'Car'], ['bicycle', 'Bike'], ['boat', 'Boat'], ['air', 'Air'], ['train', 'Train']];
  const SPEEDO_ARCH_FIELD = { car: 'archetype', bicycle: 'archBicycle', boat: 'archBoat', air: 'archAir', train: 'archTrain' };
  const SPEEDO_PREVIEW_TYPE = { car: 'car', bicycle: 'bicycle', boat: 'boat', air: 'plane', train: 'train' };
  let openSnapshot = null;
  let closing = false;

  function el(html) {
    const t = document.createElement('template');
    t.innerHTML = html.trim();
    return t.content.firstChild;
  }

  function buildChrome() {
    if (built) return;
    built = true;
    const root = document.getElementById('creator');
    root.innerHTML =
      '<div class="cr-veil"></div>' +
      '<div class="cr-top">' +
      '  <div class="cr-brand"><i class="cr-mark"></i><b>APEX&nbsp;HUD</b><span class="cr-eyebrow">' + L('creator_title', 'CREATOR') + '</span></div>' +
      '  <span class="cr-dirty mono" id="cr-dirty" hidden>' + L('creator_unsaved', 'UNSAVED') + '</span>' +
      '  <div class="cr-top-actions">' +
      '    <button class="cr-ibtn" id="cr-undo" title="' + L('creator_undo', 'Undo') + '">' + icon('undo') + '</button>' +
      '    <button class="cr-ibtn" id="cr-redo" title="' + L('creator_redo', 'Redo') + '">' + icon('redo') + '</button>' +
      '    <span class="cr-vr"></span>' +
      (APX.runtime.isAdmin
        ? '    <button class="cr-btn ghost cr-holdable" id="cr-applyall" title="' + L('creator_apply_all_hint', 'Hold to push your HUD to every player') + '">' +
          icon('users') + '<span id="cr-applyall-lb">' + L('creator_apply_all', 'Apply to all') + '</span>' +
          '<span class="kcap mono">' + L('creator_hold', 'HOLD') + '</span><i class="cr-hold"></i></button>'
        : '') +
      '    <button class="cr-btn ghost" id="cr-discard">' + L('creator_discard', 'Discard') + '</button>' +
      '    <button class="cr-btn primary" id="cr-save">' + L('creator_save', 'Save & Close') + '<span class="kcap mono">ESC</span></button>' +
      '  </div>' +
      '</div>' +
      '<div class="cr-rail" id="cr-rail">' +
      '  <button data-tab="elements" class="on" title="' + L('tab_elements', 'Elements') + '">' + icon('layers') + '<span>' + L('tab_elements', 'Elements') + '</span></button>' +
      // VBRP: Visibility tab (Always / When needed / Hidden per widget + presets)
      '  <button data-tab="visibility" title="' + L('tab_visibility', 'Visibility') + '">' + icon('eye') + '<span>' + L('tab_visibility', 'Visibility') + '</span></button>' +
      '  <button data-tab="theme" title="' + L('tab_theme', 'Theme') + '">' + icon('palette') + '<span>' + L('tab_theme', 'Theme') + '</span></button>' +
      '  <button data-tab="presets" title="' + L('tab_presets', 'Presets') + '">' + icon('sparkle') + '<span>' + L('tab_presets', 'Presets') + '</span></button>' +
      '  <button data-tab="settings" title="' + L('tab_settings', 'Settings') + '">' + icon('settings') + '<span>' + L('tab_settings', 'Settings') + '</span></button>' +
      '  <i class="cr-rail-ind" id="cr-rail-ind"></i>' +
      '</div>' +
      '<div class="cr-panel" id="cr-panel"></div>' +
      '<div class="cr-inspector" id="cr-ins" hidden></div>' +
      '<div class="cr-hint mono">' + L('creator_drag_hint', 'Drag widgets anywhere · arrows nudge · scroll over a widget to scale') + '</div>';

    root.querySelector('#cr-save').addEventListener('click', () => APX.creator.close());
    root.querySelector('#cr-discard').addEventListener('click', () => APX.creator.discard());

    // admin: hold to broadcast the current HUD to every player
    const applyAll = root.querySelector('#cr-applyall');
    if (applyAll) {
      let applyTimer = null;
      const start = () => {
        applyAll.classList.add('holding');
        applyTimer = setTimeout(() => {
          applyAll.classList.remove('holding');
          const out = JSON.parse(JSON.stringify(Store().state));
          out.savedAt = Date.now();
          APX.nui('adminApply', { json: JSON.stringify(out) });
          const lb = applyAll.querySelector('#cr-applyall-lb');
          const old = lb.textContent;
          lb.textContent = L('creator_applied', 'Sent to everyone');
          applyAll.classList.add('done');
          setTimeout(() => { lb.textContent = old; applyAll.classList.remove('done'); }, 1800);
        }, 900);
      };
      const cancel = () => { applyAll.classList.remove('holding'); clearTimeout(applyTimer); };
      applyAll.addEventListener('mousedown', start);
      applyAll.addEventListener('mouseup', cancel);
      applyAll.addEventListener('mouseleave', cancel);
    }
    root.querySelector('#cr-undo').addEventListener('click', () => { Store().undo(); refreshAll(); });
    root.querySelector('#cr-redo').addEventListener('click', () => { Store().redo(); refreshAll(); });
    root.querySelectorAll('#cr-rail button').forEach((b) => {
      b.addEventListener('click', () => setTab(b.dataset.tab));
    });
  }

  function setTab(tab) {
    activeTab = tab;
    const rail = document.getElementById('cr-rail');
    const btns = Array.from(rail.querySelectorAll('button'));
    btns.forEach((b, i) => {
      const on = b.dataset.tab === tab;
      b.classList.toggle('on', on);
      if (on) {
        const ind = document.getElementById('cr-rail-ind');
        ind.style.setProperty('--i', i);
      }
    });
    renderPanel();
  }

  // ── generic controls ─────────────────────────────────────────────────────
  function rowToggle(label, value, locked, onChange) {
    const r = el('<div class="cr-row' + (locked ? ' locked' : '') + '"><span class="cr-lb">' + label + '</span>' +
      '<button class="cr-switch' + (value ? ' on' : '') + '"><i></i></button></div>');
    r.querySelector('button').addEventListener('click', function () {
      if (locked) return;
      const now = !this.classList.contains('on');
      this.classList.toggle('on', now);
      onChange(now);
    });
    return r;
  }

  function rowSlider(label, value, min, max, step, locked, onChange, fmt) {
    const r = el('<div class="cr-row cr-row-sl' + (locked ? ' locked' : '') + '"><span class="cr-lb">' + label + '</span>' +
      '<input type="range" min="' + min + '" max="' + max + '" step="' + step + '" value="' + value + '">' +
      '<span class="cr-val mono">' + (fmt ? fmt(value) : value) + '</span></div>');
    const input = r.querySelector('input');
    const out = r.querySelector('.cr-val');
    input.addEventListener('input', () => {
      if (locked) { input.value = value; return; }
      const v = parseFloat(input.value);
      out.textContent = fmt ? fmt(v) : v;
      onChange(v);
    });
    return r;
  }

  function rowSelect(label, value, options, locked, onChange) {
    let opts = '';
    for (const [v, lb] of options) {
      opts += '<button data-v="' + v + '" class="' + (v === value ? 'on' : '') + '">' + lb + '</button>';
    }
    const r = el('<div class="cr-row cr-row-seg' + (locked ? ' locked' : '') + '"><span class="cr-lb">' + label + '</span>' +
      '<div class="cr-seg">' + opts + '</div></div>');
    r.querySelectorAll('.cr-seg button').forEach((b) => {
      b.addEventListener('click', () => {
        if (locked) return;
        r.querySelectorAll('.cr-seg button').forEach((x) => x.classList.remove('on'));
        b.classList.add('on');
        onChange(b.dataset.v);
      });
    });
    return r;
  }

  // ── custom color picker: CEF in-game has NO native color input ──────────
  function hexToHsv(hexStr) {
    const { r, g, b } = APX.theme.hexToRgb(hexStr);
    const rn = r / 255, gn = g / 255, bn = b / 255;
    const max = Math.max(rn, gn, bn), min = Math.min(rn, gn, bn), d = max - min;
    let h = 0;
    if (d) {
      if (max === rn) h = ((gn - bn) / d) % 6;
      else if (max === gn) h = (bn - rn) / d + 2;
      else h = (rn - gn) / d + 4;
      h *= 60;
      if (h < 0) h += 360;
    }
    return { h, s: max ? d / max : 0, v: max };
  }
  function hsvToHex(h, s, v) {
    const c = v * s, x = c * (1 - Math.abs(((h / 60) % 2) - 1)), m = v - c;
    let r = 0, g = 0, b = 0;
    if (h < 60) { r = c; g = x; } else if (h < 120) { r = x; g = c; }
    else if (h < 180) { g = c; b = x; } else if (h < 240) { g = x; b = c; }
    else if (h < 300) { r = x; b = c; } else { r = c; b = x; }
    const f = (n) => Math.round((n + m) * 255).toString(16).padStart(2, '0');
    return ('#' + f(r) + f(g) + f(b)).toUpperCase();
  }

  const Picker = {
    el: null, live: null, onClose: null, hsv: { h: 220, s: 1, v: 1 },
    ensure() {
      if (this.el) return;
      this.el = el('<div id="apx-picker" hidden>' +
        '<div class="pk-sv"><i></i></div>' +
        '<div class="pk-hue"><i></i></div>' +
        '<div class="pk-foot"><span class="pk-chip"></span><input class="pk-hex mono" maxlength="7"><button class="pk-ok">OK</button></div>' +
        '</div>');
      document.getElementById('creator').appendChild(this.el);
      const sv = this.el.querySelector('.pk-sv');
      const hue = this.el.querySelector('.pk-hue');
      const hexIn = this.el.querySelector('.pk-hex');
      const track = (node, fn) => {
        node.addEventListener('pointerdown', (e) => {
          e.stopPropagation();
          e.preventDefault();
          try { node.setPointerCapture(e.pointerId); } catch (err) {}
          fn(e);
          const mv = (ev) => fn(ev);
          const up = () => {
            node.removeEventListener('pointermove', mv);
            node.removeEventListener('pointerup', up);
          };
          node.addEventListener('pointermove', mv);
          node.addEventListener('pointerup', up);
        });
      };
      track(sv, (e) => {
        const r = sv.getBoundingClientRect();
        this.hsv.s = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width));
        this.hsv.v = 1 - Math.max(0, Math.min(1, (e.clientY - r.top) / r.height));
        this.emit();
      });
      track(hue, (e) => {
        const r = hue.getBoundingClientRect();
        this.hsv.h = Math.max(0, Math.min(359.9, ((e.clientX - r.left) / r.width) * 360));
        this.emit();
      });
      hexIn.addEventListener('change', () => {
        let v = hexIn.value.trim();
        if (v && v[0] !== '#') v = '#' + v;
        if (/^#[0-9a-fA-F]{6}$/.test(v)) { this.hsv = hexToHsv(v); this.emit(); }
      });
      this.el.querySelector('.pk-ok').addEventListener('click', () => this.close());
      this.el.addEventListener('pointerdown', (e) => e.stopPropagation());
    },
    paint() {
      const { h, s, v } = this.hsv;
      const sv = this.el.querySelector('.pk-sv');
      sv.style.background =
        'linear-gradient(180deg, rgba(0,0,0,0), #000), linear-gradient(90deg, #fff, hsl(' + Math.round(h) + ',100%,50%))';
      const dot = sv.querySelector('i');
      dot.style.left = (s * 100) + '%';
      dot.style.top = ((1 - v) * 100) + '%';
      this.el.querySelector('.pk-hue i').style.left = (h / 360 * 100) + '%';
      const hexv = hsvToHex(h, s, v);
      this.el.querySelector('.pk-hex').value = hexv;
      this.el.querySelector('.pk-chip').style.background = hexv;
      return hexv;
    },
    emit() {
      const hexv = this.paint();
      if (this.live) this.live(hexv);
    },
    open(anchor, initial, onLive, onClose) {
      this.ensure();
      Store().pushUndo();
      this.live = onLive;
      this.onClose = onClose || null;
      this.hsv = hexToHsv(initial || '#1F5EFF');
      this.el.hidden = false;
      this.paint();
      const r = anchor.getBoundingClientRect();
      const pw = 210, ph = 176;
      let x = r.left - pw - 10;
      if (x < 8) x = Math.min(window.innerWidth - pw - 8, r.right + 10);
      const y = Math.min(Math.max(8, r.top - 46), window.innerHeight - ph - 8);
      this.el.style.left = x + 'px';
      this.el.style.top = y + 'px';
    },
    close() {
      if (this.el) this.el.hidden = true;
      this.live = null;
      const cb = this.onClose;
      this.onClose = null;
      if (cb) cb();
    },
  };
  document.addEventListener('pointerdown', (e) => {
    if (Picker.el && !Picker.el.hidden && !e.target.closest('#apx-picker')) Picker.close();
  });

  // onChange(value, live) — live=true while dragging inside the picker
  function colorControl(label, value, swatches, locked, onChange, allowNull) {
    const r = el('<div class="cr-color' + (locked ? ' locked' : '') + '">' +
      '<div class="cr-row"><span class="cr-lb">' + label + '</span>' +
      '<span class="cr-hexwrap"><input class="cr-hex mono" maxlength="7" value="' + (value || '') + '">' +
      '<button class="cr-pick" style="background:' + (value || '#2A2A2D') + '"></button></span></div>' +
      '<div class="cr-swatches"></div></div>');
    const hex = r.querySelector('.cr-hex');
    const chip = r.querySelector('.cr-pick');
    const sw = r.querySelector('.cr-swatches');
    let current = value;

    function sync(v) {
      current = v;
      hex.value = v || '';
      chip.style.background = v || '#2A2A2D';
      sw.querySelectorAll('.cr-swatch').forEach((b) => {
        b.classList.toggle('on', (b.dataset.v || null) === (v || null));
      });
    }
    function apply(v, live) {
      sync(v);
      onChange(v, live === true);
    }

    if (allowNull) {
      const b = el('<button class="cr-swatch cr-swatch-null' + (value == null ? ' on' : '') + '" title="' + L('ins_use_theme', 'Theme') + '">' + icon('palette') + '</button>');
      b.addEventListener('click', () => { if (!locked) apply(null); });
      sw.appendChild(b);
    }
    for (const c of swatches) {
      const b = el('<button class="cr-swatch' + (value === c ? ' on' : '') + '" data-v="' + c + '" style="background:' + c + '"></button>');
      b.addEventListener('click', () => { if (!locked) apply(c); });
      sw.appendChild(b);
    }
    hex.addEventListener('change', () => {
      if (locked) return;
      let v = hex.value.trim();
      if (v && v[0] !== '#') v = '#' + v;
      if (/^#[0-9a-fA-F]{6}$/.test(v)) apply(v.toUpperCase());
      else sync(current);
    });
    chip.addEventListener('click', (e) => {
      e.stopPropagation();
      if (locked) return;
      Picker.open(chip, current || '#1F5EFF', (v) => apply(v, true), () => apply(Picker.paint()));
    });
    return r;
  }

  function section(title) {
    return el('<div class="cr-sec-title cr-eyebrow">' + title + '</div>');
  }

  // ── panels ───────────────────────────────────────────────────────────────
  function markScroll(node) {
    requestAnimationFrame(() => {
      node.classList.toggle('scrollable', node.scrollHeight > node.clientHeight + 2);
    });
    node.classList.toggle('scrollable', node.scrollHeight > node.clientHeight + 2);
  }

  function renderPanel() {
    const panel = document.getElementById('cr-panel');
    panel.innerHTML = '';
    panel.appendChild(el('<div class="cr-grip" title="drag · 2x click = reset"><i></i></div>'));
    if (activeTab === 'elements') renderElements(panel);
    else if (activeTab === 'visibility') renderVisibility(panel);   // VBRP
    else if (activeTab === 'theme') renderTheme(panel);
    else if (activeTab === 'presets') renderPresets(panel);
    else renderSettings(panel);
    markScroll(panel);
  }

  // ── movable creator chrome ───────────────────────────────────────────────
  const crPos = {
    load() { try { return JSON.parse(localStorage.getItem('apex_hud:crpos') || '{}'); } catch (e) { return {}; } },
    save(p) { try { localStorage.setItem('apex_hud:crpos', JSON.stringify(p)); } catch (e) {} },
  };

  function panelKeyOf(node) {
    if (node.classList.contains('cr-top')) return 'top';
    if (node.classList.contains('cr-panel')) return 'panel';
    return 'ins';
  }

  function pinPanel(node, xPx, yPx) {
    // kill the entrance transition first — otherwise the panel animates
    // towards the pointer for 420ms and the drag feels broken
    node.style.transition = 'none';
    node.style.left = Math.max(0, Math.min(window.innerWidth - 90, xPx)) + 'px';
    node.style.top = Math.max(0, Math.min(window.innerHeight - 60, yPx)) + 'px';
    node.style.right = 'auto';
    node.style.bottom = 'auto';
    node.style.marginLeft = '0';
    node.style.transform = 'none';
  }

  function applyPanelPositions() {
    const k = APX.uiScale();
    const stored = crPos.load();
    const map = { top: '.cr-top', panel: '.cr-panel', ins: '.cr-inspector' };
    for (const key in map) {
      const node = document.querySelector('#creator ' + map[key]);
      if (node && stored[key] && stored[key].x != null) {
        pinPanel(node, stored[key].x * k, stored[key].y * k);
      }
    }
  }

  document.addEventListener('pointerdown', (e) => {
    if (!APX.runtime.editMode) return;
    const grip = e.target.closest('.cr-grip, #creator .cr-brand, #creator .cr-ins-head');
    if (!grip || e.target.closest('button, input, textarea')) return;
    const node = grip.closest('.cr-top, .cr-panel, .cr-inspector');
    if (!node) return;
    e.preventDefault();
    const key = panelKeyOf(node);
    const r = node.getBoundingClientRect();
    const sx = e.clientX, sy = e.clientY;
    const move = (ev) => pinPanel(node, r.left + (ev.clientX - sx), r.top + (ev.clientY - sy));
    const up = () => {
      document.removeEventListener('pointermove', move);
      document.removeEventListener('pointerup', up);
      const k = APX.uiScale();
      const r2 = node.getBoundingClientRect();
      const stored = crPos.load();
      stored[key] = { x: Math.round(r2.left / k), y: Math.round(r2.top / k) };
      crPos.save(stored);
    };
    document.addEventListener('pointermove', move);
    document.addEventListener('pointerup', up);
  });

  document.addEventListener('dblclick', (e) => {
    if (!APX.runtime.editMode) return;
    const grip = e.target.closest('.cr-grip, #creator .cr-brand, #creator .cr-ins-head');
    if (!grip) return;
    const node = grip.closest('.cr-top, .cr-panel, .cr-inspector');
    if (!node) return;
    const stored = crPos.load();
    delete stored[panelKeyOf(node)];
    crPos.save(stored);
    ['left', 'top', 'right', 'bottom', 'margin-left', 'transform', 'transition'].forEach((p) => node.style.removeProperty(p));
  });

  // ═════════════ VBRP: visibility UI ═════════════════════════════════════════
  // Per widget: Always / When needed / Hidden. Hidden is the stock `on:false`;
  // the other two are `visibility` (see store.js). The rules for "When needed"
  // are in js/vbrp.js.
  const VIS_HINT = {
    minimap: 'in a vehicle', compass: 'in a vehicle · new zone', location: 'in a vehicle · new zone',
    clock: 'only when you peek', identity: 'money or job changes', voice: 'while talking · range change',
    weapon: 'drawn · firing · reloading', logo: 'only when you peek',
  };
  const VIS_SELF = {   // widgets that already show themselves when relevant
    speedo: 'Appears by itself when you are in a vehicle',
    speedlimit: 'Appears by itself on road vehicles inside a speed zone',
  };
  function visLabel(m) {
    return ({
      always: L('vis_always', 'Always'), auto: L('vis_auto', 'When needed'),
      hidden: L('vis_hidden', 'Hidden'), off: L('vis_off', 'Off'),
    })[m] || m;
  }
  function vitalList() {
    return Store().vitalIds().filter((v) => v !== 'stress' || APX.runtime.stressEnabled);
  }
  function vitalLabel(vid) {
    const s = STAT_LIST.find((x) => x.id === vid);
    if (s) return L(s.lkey, vid.charAt(0).toUpperCase() + vid.slice(1));
    const c = (APX.runtime.customStats || []).find((x) => x.id === vid);
    return (c && c.label) || vid;
  }
  function rerenderKeepScroll() {
    const p = document.getElementById('cr-panel');
    const i = document.getElementById('cr-ins');
    const sp = p ? p.scrollTop : 0, si = i ? i.scrollTop : 0;
    renderPanel();
    renderInspector();
    if (p) p.scrollTop = sp;
    if (i) i.scrollTop = si;
  }

  // segmented control: value + list of modes -> onChange(mode)
  function visSeg(value, modes, locked, onChange, small) {
    const r = el('<div class="cr-vis' + (small ? ' sm' : '') + (locked ? ' locked' : '') + '"></div>');
    modes.forEach((m) => {
      const b = el('<button data-v="' + m + '" class="m-' + m + (m === value ? ' on' : '') + '">' + (small && m === 'auto' ? L('vis_auto_short', 'Auto') : visLabel(m)) + '</button>');
      b.addEventListener('click', () => {
        if (locked || b.classList.contains('on')) return;
        r.querySelectorAll('button').forEach((x) => x.classList.toggle('on', x === b));
        onChange(m);
      });
      r.appendChild(b);
    });
    return r;
  }

  // the vitals list: one mode per vital (+ the "show when" slider, optionally)
  function vitalRows(container, withSliders) {
    const wrap = el('<div class="cr-vitals"></div>');
    const st = Store().state.widgets.status;
    for (const vid of vitalList()) {
      const mode = Store().itemMode(vid);
      const locked = Store().isLocked('widgets.status.itemVis.' + vid);
      const row = el('<div class="cr-vital"><span class="cr-vital-lb">' + vitalLabel(vid) + '</span></div>');
      row.appendChild(visSeg(mode, ['always', 'auto', 'off'], locked, (m) => {
        Store().setItemMode(vid, m);
        rerenderKeepScroll();
      }, true));
      wrap.appendChild(row);
      if (withSliders && mode === 'auto' && vid !== 'oxygen') {
        const hi = vid === 'stress';
        const cur = st.autoAt && st.autoAt[vid] != null ? st.autoAt[vid] : 50;
        wrap.appendChild(rowSlider(hi ? L('vis_when_above', 'Show above') : L('vis_when_below', 'Show below'),
          cur, 0, 100, 5, Store().isLocked('widgets.status.autoAt.' + vid),
          (v) => Store().set('widgets.status.autoAt.' + vid, v, { noSnapshot: true }),
          (v) => (v <= 0 ? L('vis_on_change', 'CHANGE') : (hi ? '≥' : '≤') + v)));
      }
    }
    container.appendChild(wrap);
  }

  // one widget's three-way control (+ hint). Used by the tab and the inspector.
  function visControl(container, id) {
    const isStatus = id === 'status';
    const mode = isStatus ? Store().statusMode() : Store().visMode(id);
    const locked = Store().isLocked('widgets.' + id + '.on') || Store().isLocked('widgets.' + id + '.visibility');
    const modes = VIS_SELF[id] ? ['always', 'hidden'] : ['always', 'auto', 'hidden'];
    container.appendChild(visSeg(mode, modes, locked, (m) => {
      if (isStatus) { if (m === 'hidden') Store().setVisMode('status', 'hidden'); else Store().setAllItemModes(m); }
      else Store().setVisMode(id, m);
      if (id === 'minimap') APX.pushMinimapRect();
      rerenderKeepScroll();
    }));
    if (VIS_SELF[id]) container.appendChild(el('<div class="cr-vhint">' + VIS_SELF[id] + '</div>'));
    else if (mode === 'auto' && VIS_HINT[id]) container.appendChild(el('<div class="cr-vhint">' + L('vis_shows', 'Shows') + ': ' + VIS_HINT[id] + ' · ' + L('vis_peek_word', 'peek') + '</div>'));
    else if (isStatus && mode === 'auto') container.appendChild(el('<div class="cr-vhint">' + L('vis_status_hint', 'Each vital shows when low or just changed') + '</div>'));
  }

  function visCard(id) {
    const wd = APX.widgets[id];
    const mode = id === 'status' ? Store().statusMode() : Store().visMode(id);
    const card = el('<div class="cr-vcard' + (selected === id ? ' sel' : '') + (mode === 'hidden' ? ' off' : '') + '" data-id="' + id + '">' +
      '<div class="cr-vcard-h"><span class="cr-el-ic">' + icon(wd.meta.icon) + '</span>' +
      '<span class="cr-el-name">' + L(wd.meta.lkey, id.charAt(0).toUpperCase() + id.slice(1)) + '</span>' +
      (mode === 'mixed' ? '<span class="cr-vtag mono">' + L('vis_custom', 'CUSTOM') + '</span>' : '') +
      '</div></div>');
    card.querySelector('.cr-vcard-h').addEventListener('click', () => selectWidget(id));
    visControl(card, id);
    if (id === 'status' && mode !== 'hidden') vitalRows(card, false);
    return card;
  }

  function renderVisibility(panel) {
    panel.appendChild(section(L('tab_visibility', 'Visibility')));
    panel.appendChild(el('<div class="cr-note cr-note-top">' + L('vis_intro', 'Choose what stays on screen and what only shows up when it matters.') + '</div>'));

    const act = Store().activeVisPreset();
    const grid = el('<div class="cr-vpresets"></div>');
    for (const vp of Store().visPresets()) {
      const b = el('<button class="cr-vpreset' + (act === vp.id ? ' on' : '') + '" title="' + vp.desc + '"><b>' + L('vp_' + vp.id, vp.label) + '</b></button>');
      b.addEventListener('click', () => { Store().applyVisPreset(vp.id); rerenderKeepScroll(); });
      grid.appendChild(b);
    }
    panel.appendChild(grid);
    const ap = Store().visPresets().find((x) => x.id === act);
    panel.appendChild(el('<div class="cr-vpdesc">' + (ap ? ap.desc : L('vis_custom_desc', 'Custom mix')) + '</div>'));

    panel.appendChild(section(L('vis_all', 'All elements')));
    for (const id of APX.widgetOrder) {
      const wd = APX.widgets[id];
      if (!wd || !wd.meta || !Store().get('widgets.' + id)) continue;
      panel.appendChild(visCard(id));
    }

    panel.appendChild(section(L('vis_timing', 'Timing')));
    panel.appendChild(rowSlider(L('vis_hold', 'Hold time'), Store().state.general.visHold || 5, 2, 15, 1,
      Store().isLocked('general.visHold'),
      (v) => Store().set('general.visHold', v, { noSnapshot: true }), (v) => v + ' s'));

    const key = (APX.vis && APX.vis.info && APX.vis.info.peekKey) || 'F9';
    panel.appendChild(el('<div class="cr-note">' + L('vis_peek_a', 'In game, hold') + ' <span class="kcap mono">' + key + '</span> ' +
      L('vis_peek_b', 'to peek: everything shows while the key is held.') + '</div>'));
  }

  // inspector: the selected widget's visibility control
  function renderInsVisibility(ins, id) {
    ins.appendChild(section(L('vis_title', 'Visibility')));
    const box = el('<div class="cr-vbox"></div>');
    visControl(box, id);
    ins.appendChild(box);
    if (id === 'status' && Store().statusMode() !== 'hidden') vitalRows(ins, true);
  }

  function renderElements(panel) {
    panel.appendChild(section(L('tab_elements', 'Elements')));
    for (const id of APX.widgetOrder) {
      const wd = APX.widgets[id];
      if (!wd || !wd.meta) continue;
      const w = Store().get('widgets.' + id);
      if (!w) continue;
      const locked = Store().isLocked('widgets.' + id + '.on');
      const fallbackName = id.charAt(0).toUpperCase() + id.slice(1);
      const row = el('<div class="cr-el' + (selected === id ? ' sel' : '') + (w.on ? '' : ' off') + '" data-id="' + id + '">' +
        '<span class="cr-el-ic">' + icon(wd.meta.icon) + '</span>' +
        '<span class="cr-el-name">' + L(wd.meta.lkey, fallbackName) + '</span>' +
        // VBRP: small tag for widgets in "When needed" mode
        ((w.on && (id === 'status' ? ['auto', 'mixed'].indexOf(Store().statusMode()) >= 0 : Store().visMode(id) === 'auto'))
          ? '<span class="cr-vtag mono">' + L('vis_tag_auto', 'AUTO') + '</span>' : '') +
        '<button class="cr-el-eye' + (locked ? ' locked' : '') + '">' + icon(w.on ? 'eye' : 'eyeOff') + '</button>' +
        '</div>');
      row.addEventListener('click', (e) => {
        if (e.target.closest('.cr-el-eye')) return;
        selectWidget(id);
      });
      row.querySelector('.cr-el-eye').addEventListener('click', () => {
        if (locked) return;
        Store().set('widgets.' + id + '.on', !Store().get('widgets.' + id + '.on'));
        if (id === 'minimap') APX.pushMinimapRect();
        renderPanel();
        renderInspector();
      });
      panel.appendChild(row);
    }
    const hint = el('<div class="cr-note">' + L('el_select_hint', 'Select a widget on the canvas or in this list to edit it.') + '</div>');
    panel.appendChild(hint);
  }

  function renderTheme(panel) {
    const t = Store().state.theme;
    panel.appendChild(section(L('tab_theme', 'Theme')));
    panel.appendChild(colorControl(L('th_accent', 'Accent'), t.accent, ACCENT_SWATCHES,
      Store().isLocked('theme.accent'), (v, live) => {
        Store().set('theme.accent', v || '#1F5EFF', { noSnapshot: live });
        if (!live) renderPanel();
      }));
    panel.appendChild(colorControl(L('th_canvas', 'Surface base'), t.canvas, CANVAS_SWATCHES,
      Store().isLocked('theme.canvas'), (v, live) => {
        Store().set('theme.canvas', v || '#0A0A0B', { noSnapshot: live });
        if (!live) renderPanel();
      }));

    // live WCAG readout for accent-as-ink situations
    const tok = APX.theme.build(t).tokens;
    const lum = (hex) => {
      const { r, g, b } = APX.theme.hexToRgb(hex);
      const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); };
      return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
    };
    const ratio = ((Math.max(lum(t.accent), lum(tok.sf2)) + 0.05) / (Math.min(lum(t.accent), lum(tok.sf2)) + 0.05));
    const grade = ratio >= 7 ? 'AAA' : ratio >= 4.5 ? 'AA' : ratio >= 3 ? 'AA·L' : 'LOW';
    panel.appendChild(el('<div class="cr-row"><span class="cr-lb">' + L('th_contrast', 'Contrast') + '</span>' +
      '<span class="cr-wcag mono ' + (grade === 'LOW' ? 'bad' : 'good') + '">' + grade + ' · ' + ratio.toFixed(1) + ':1</span></div>'));

    panel.appendChild(rowSlider(L('th_glow', 'Glow'), t.glow, 0, 1.5, 0.05, Store().isLocked('theme.glow'),
      (v) => Store().set('theme.glow', v, { noSnapshot: true }), (v) => Math.round(v * 100) + '%'));
    panel.appendChild(rowSlider(L('th_radius', 'Radius'), t.radius, 0, 1.6, 0.05, Store().isLocked('theme.radius'),
      (v) => Store().set('theme.radius', v, { noSnapshot: true }), (v) => Math.round(v * 100) + '%'));
    panel.appendChild(rowSlider(L('th_opacity', 'Opacity'), t.opacity, 0.6, 1, 0.01, Store().isLocked('theme.opacity'),
      (v) => Store().set('theme.opacity', v, { noSnapshot: true }), (v) => Math.round(v * 100) + '%'));
    panel.appendChild(rowToggle(L('th_animations', 'Animations'), t.animations !== false,
      Store().isLocked('theme.animations'), (v) => Store().set('theme.animations', v)));
  }

  function renderPresets(panel) {
    // layout presets: models only — theme/colors untouched
    panel.appendChild(section(L('pr_models', 'Layout presets')));
    const st = Store().state;
    const isActive = (mp) =>
      mp.p['widgets.status.archetype'] === st.widgets.status.archetype &&
      mp.p['widgets.speedo.archetype'] === st.widgets.speedo.archetype &&
      mp.p['widgets.minimap.archetype'] === st.widgets.minimap.archetype;
    const mlist = el('<div class="cr-mpresets"></div>');
    for (const mp of Store().modelPresets()) {
      const card = el('<button class="cr-mpreset' + (isActive(mp) ? ' on' : '') + '">' +
        '<span class="cr-mp-scene s-' + mp.id + '"><i class="m1"></i><i class="m2"></i><i class="m3"></i><i class="m4"></i></span>' +
        '<span class="cr-mp-tx"><b>' + mp.label + '</b><span>' + mp.desc + '</span></span>' +
        (isActive(mp) ? '<span class="cr-mp-check">' + icon('check') + '</span>' : '') +
        '</button>');
      card.addEventListener('click', () => {
        Store().applyModelPreset(mp.id);
        refreshAll();
      });
      mlist.appendChild(card);
    }
    panel.appendChild(mlist);

    panel.appendChild(section(L('pr_builtin', 'Built-in presets')));
    const grid = el('<div class="cr-presets"></div>');
    for (const p of Store().presets()) {
      const card = el('<button class="cr-preset' + (Store().state.preset === p.id ? ' on' : '') + '">' +
        '<i style="background:' + p.accent + ';box-shadow:0 0 12px ' + APX.theme.alpha(p.accent, 0.55) + '"></i>' +
        '<b>' + p.label + '</b></button>');
      card.addEventListener('click', () => {
        Store().applyPreset(p.id);
        refreshAll();
      });
      grid.appendChild(card);
    }
    panel.appendChild(grid);

    panel.appendChild(section(L('pr_mine', 'My presets')));
    const mine = Store().userPresets();
    for (let i = 0; i < 4; i++) {
      const slot = mine[i];
      const row = el('<div class="cr-slot">' +
        '<span class="cr-slot-name">' + (slot ? slot.name : L('pr_slot_empty', 'Empty slot')) + '</span>' +
        (slot ? '<button class="cr-mini" data-a="apply">' + L('pr_apply', 'Apply') + '</button>' : '') +
        '<button class="cr-mini" data-a="save">' + L('pr_save_slot', 'Save') + '</button>' +
        (slot ? '<button class="cr-mini danger" data-a="del">' + icon('close') + '</button>' : '') +
        '</div>');
      row.addEventListener('click', (e) => {
        const a = e.target.closest('button');
        if (!a) return;
        if (a.dataset.a === 'apply') { Store().applyUserPreset(i); refreshAll(); }
        if (a.dataset.a === 'save') { Store().saveUserPreset(i, 'Preset ' + (i + 1)); renderPanel(); }
        if (a.dataset.a === 'del') { Store().deleteUserPreset(i); renderPanel(); }
      });
      panel.appendChild(row);
    }

    panel.appendChild(section(L('pr_export', 'Export')));
    const io = el('<div class="cr-io">' +
      '<textarea class="cr-code mono" placeholder="' + L('pr_import_ph', 'Paste a preset code…') + '"></textarea>' +
      '<div class="cr-io-btns">' +
      '<button class="cr-btn ghost" data-a="export">' + icon('copy') + L('pr_export', 'Export code') + '</button>' +
      '<button class="cr-btn ghost" data-a="import">' + icon('code') + L('pr_import', 'Import code') + '</button>' +
      '</div><div class="cr-io-msg mono"></div></div>');
    const ta = io.querySelector('textarea');
    const msg = io.querySelector('.cr-io-msg');
    io.querySelector('[data-a=export]').addEventListener('click', () => {
      ta.value = Store().exportCode();
      ta.select();
      try { document.execCommand('copy'); } catch (e) {}
      msg.textContent = L('pr_copied', 'Code copied');
      setTimeout(() => { msg.textContent = ''; }, 1800);
    });
    io.querySelector('[data-a=import]').addEventListener('click', () => {
      if (Store().importCode(ta.value)) { refreshAll(); msg.textContent = 'OK'; }
      else msg.textContent = L('pr_bad_code', 'Invalid code');
      setTimeout(() => { msg.textContent = ''; }, 1800);
    });
    panel.appendChild(io);
  }

  function renderSettings(panel) {
    const g = Store().state.general;
    const set = (k) => (v) => {
      Store().set('general.' + k, v);
      if (k === 'minimapStyle' || k === 'showMinimapOnFoot' || k === 'showNorthBlip' || k === 'ultrawide') {
        APX.nui('save', { mirror: Store().mirror(), minimap: APX.pushMinimapRect(true) });
      }
    };
    panel.appendChild(section(L('st_units', 'Units')));
    panel.appendChild(rowSelect(L('st_speed', 'Speed'), g.speedUnit, [['kmh', 'KM/H'], ['mph', 'MPH']],
      Store().isLocked('general.speedUnit'), set('speedUnit')));
    panel.appendChild(rowToggle('24h', g.clock24 !== false, Store().isLocked('general.clock24'), set('clock24')));

    panel.appendChild(section(L('st_performance', 'Update rate')));
    panel.appendChild(rowSelect('', g.performanceMode,
      [['normal', L('st_perf_normal', 'Smooth')], ['balanced', L('st_perf_balanced', 'Balanced')], ['performance', L('st_perf_performance', 'Low')]],
      Store().isLocked('general.performanceMode'), set('performanceMode')));

    panel.appendChild(section(L('el_minimap', 'Minimap')));
    panel.appendChild(rowSelect(L('st_minimap_style', 'Shape'), g.minimapStyle,
      [['squaremap', L('st_square', 'Square')], ['circlemap', L('st_circle', 'Round')]],
      Store().isLocked('general.minimapStyle'), set('minimapStyle')));
    panel.appendChild(rowToggle(L('st_minimap_foot', 'On foot'), g.showMinimapOnFoot !== false,
      Store().isLocked('general.showMinimapOnFoot'), set('showMinimapOnFoot')));
    panel.appendChild(rowToggle('North blip', g.showNorthBlip !== false,
      Store().isLocked('general.showNorthBlip'), set('showNorthBlip')));
    panel.appendChild(rowToggle(L('st_ultrawide', 'Ultrawide'), g.ultrawide === true,
      Store().isLocked('general.ultrawide'), set('ultrawide')));

    panel.appendChild(section(L('el_compass', 'Compass')));
    panel.appendChild(rowToggle(L('st_compass_cam', 'Follow camera'), g.compassFollowsCamera !== false,
      Store().isLocked('general.compassFollowsCamera'), set('compassFollowsCamera')));

    panel.appendChild(section('Audio'));
    panel.appendChild(rowToggle(L('st_belt_sound', 'Belt click'), g.seatbeltSound !== false,
      Store().isLocked('general.seatbeltSound'), set('seatbeltSound')));
    panel.appendChild(rowToggle(L('st_belt_warning', 'Belt warning'), g.seatbeltWarning !== false,
      Store().isLocked('general.seatbeltWarning'), set('seatbeltWarning')));
    panel.appendChild(rowToggle(L('st_indicator_sound', 'Indicator ticks'), g.indicatorTicks !== false,
      Store().isLocked('general.indicatorTicks'), set('indicatorTicks')));

    panel.appendChild(section(''));
    const reset = el('<button class="cr-btn danger cr-reset">' + icon('reset') + L('st_reset_all', 'Reset everything') +
      '<span class="kcap mono">' + L('creator_hold', 'HOLD') + '</span><i class="cr-hold"></i></button>');
    let holdTimer = null;
    reset.addEventListener('mousedown', () => {
      reset.classList.add('holding');
      holdTimer = setTimeout(() => {
        Store().pushUndo();
        Store().state = Store().defaults();
        Store().state.savedAt = undefined;
        Store().saveLocalSoon();
        // also put the customization UI itself back in place: moved creator
        // panels and the vehicle control panel return to their default spots
        try { localStorage.removeItem('apex_hud:crpos'); } catch (e) {}
        try { localStorage.removeItem('apex_hud:vpanel'); } catch (e) {}
        document.querySelectorAll('#creator .cr-top, #creator .cr-panel, #creator .cr-inspector').forEach((n) => {
          ['left', 'top', 'right', 'bottom', 'margin-left', 'transform', 'transition'].forEach((p) => n.style.removeProperty(p));
        });
        if (APX.vpanel && APX.vpanel.el) {
          APX.vpanel.el.style.removeProperty('left');
          APX.vpanel.el.style.removeProperty('top');
        }
        Store().emit('apply');
        refreshAll();
      }, 900);
    });
    const cancel = () => { reset.classList.remove('holding'); clearTimeout(holdTimer); };
    reset.addEventListener('mouseup', cancel);
    reset.addEventListener('mouseleave', cancel);
    panel.appendChild(reset);
  }

  // ── inspector ────────────────────────────────────────────────────────────
  function renderInspector() {
    const ins = document.getElementById('cr-ins');
    if (!selected) { ins.hidden = true; return; }
    const id = selected;
    const wd = APX.widgets[id];
    const w = Store().get('widgets.' + id);
    const schema = SCHEMAS[id] || { archetypes: [], opts: [] };
    if (!wd || !w) { ins.hidden = true; return; }
    ins.hidden = false;
    ins.innerHTML = '';

    ins.appendChild(el('<div class="cr-ins-head">' +
      '<span class="cr-el-ic">' + icon(wd.meta.icon) + '</span>' +
      '<b>' + L(wd.meta.lkey, id.charAt(0).toUpperCase() + id.slice(1)) + '</b>' +
      '<button class="cr-ibtn" id="cr-ins-close">' + icon('close') + '</button></div>'));
    ins.querySelector('#cr-ins-close').addEventListener('click', () => selectWidget(null));

    const wpath = 'widgets.' + id + '.';

    renderInsVisibility(ins, id);   // VBRP: Always / When needed / Hidden

    if (schema.archetypes.length > 1) {
      ins.appendChild(section(L('ins_style', 'Style')));

      // speedo: one gauge style PER vehicle class, with live preview
      let archField = 'archetype';
      if (id === 'speedo') {
        archField = SPEEDO_ARCH_FIELD[speedoClass] || 'archetype';
        ins.appendChild(rowSelect('', speedoClass, SPEEDO_CLASSES, false, (v) => {
          speedoClass = v;
          const sp = APX.widgets.speedo;
          sp.lastType = SPEEDO_PREVIEW_TYPE[v] || 'car';
          if (APX.runtime.editMode && sp.el) sp.build(sp.el, Store().get('widgets.speedo'));
          renderInspector();
        }));
      }

      const grid = el('<div class="cr-archs"></div>');
      const locked = Store().isLocked(wpath + archField);
      const curArch = Store().get(wpath + archField) || w.archetype;
      // speedo: only class-appropriate designs are offered
      let archList = schema.archetypes;
      if (id === 'speedo' && APX.speedoAllowed) {
        const allowed = APX.speedoAllowed[speedoClass] || [];
        archList = schema.archetypes.filter((a) => allowed.indexOf(a.id) >= 0);
      }
      for (const a of archList) {
        const b = el('<button class="cr-arch' + (curArch === a.id ? ' on' : '') + (locked ? ' locked' : '') + '" data-arch="' + a.id + '">' +
          '<i class="cr-arch-mock m-' + id + '-' + a.id + '"></i><span>' + a.label + '</span></button>');
        b.addEventListener('click', () => {
          if (locked) return;
          Store().set(wpath + archField, a.id);
          renderInspector();
        });
        grid.appendChild(b);
      }
      ins.appendChild(grid);
    }

    ins.appendChild(section(L('ins_options', 'Options')));
    ins.appendChild(rowSlider(L('ins_scale', 'Scale'), w.scale || 1, 0.6, 1.7, 0.02,
      Store().isLocked(wpath + 'scale'),
      (v) => {
        Store().set(wpath + 'scale', v, { noSnapshot: true });
        if (id === 'minimap') throttledMinimapPush();
      }, (v) => Math.round(v * 100) + '%'));
    ins.appendChild(rowSlider(L('ins_opacity', 'Opacity'), w.opacity == null ? 1 : w.opacity, 0.25, 1, 0.01,
      Store().isLocked(wpath + 'opacity'),
      (v) => Store().set(wpath + 'opacity', v, { noSnapshot: true }), (v) => Math.round(v * 100) + '%'));

    for (const opt of schema.opts) {
      // style-keyed opts (minimap radar trims) resolve to the ACTIVE style
      const optPath = opt.styleKeyed
        ? 'opts.' + (Store().get('general.minimapStyle') === 'circlemap' ? 'rd' : 'sq') + '.' + opt.key
        : opt.path;
      const cur = Store().get(wpath + optPath);
      const locked = Store().isLocked(wpath + optPath);
      if (opt.type === 'toggle') {
        ins.appendChild(rowToggle(opt.label, cur !== false, locked, (v) => Store().set(wpath + optPath, v)));
      } else if (opt.type === 'slider') {
        ins.appendChild(rowSlider(opt.label, cur != null ? cur : (opt.min < 0 ? 0 : opt.min), opt.min, opt.max, opt.step, locked,
          (v) => {
            Store().set(wpath + optPath, v, { noSnapshot: true });
            if (opt.minimap) throttledMinimapPush();
          }));
      } else if (opt.type === 'select') {
        ins.appendChild(rowSelect(opt.label, cur, opt.options, locked, (v) => Store().set(wpath + optPath, v)));
      }
    }

    ins.appendChild(section(L('ins_colors', 'Colors')));
    ins.appendChild(colorControl(L('th_accent', 'Accent'), w.accent, ACCENT_SWATCHES,
      Store().isLocked(wpath + 'accent'),
      (v, live) => { Store().set(wpath + 'accent', v, { noSnapshot: live }); }, true));

    if (schema.statColors) {
      const defs = STAT_LIST.filter((s) => s.id !== 'stress' || APX.runtime.stressEnabled);
      for (const s of defs) {
        ins.appendChild(colorControl(L(s.lkey, s.id), w.colors[s.id], [],
          Store().isLocked(wpath + 'colors.' + s.id),
          (v, live) => { if (v) Store().set(wpath + 'colors.' + s.id, v, { noSnapshot: live }); }));
      }
    }

    // VBRP: the per-vital "Auto-hide" sliders are replaced by the Visibility
    // section above (per-vital mode + "show below"); kept for builds without it
    if (schema.thresholds && !APX.vis) {
      ins.appendChild(section('Auto-hide'));
      const defs = STAT_LIST.filter((s) => s.id !== 'stress' || APX.runtime.stressEnabled);
      for (const s of defs) {
        ins.appendChild(rowSlider(L(s.lkey, s.id), w.thresholds[s.id] != null ? w.thresholds[s.id] : 100, 0, 100, 5,
          Store().isLocked(wpath + 'thresholds.' + s.id),
          (v) => Store().set(wpath + 'thresholds.' + s.id, v, { noSnapshot: true }),
          (v) => (v >= 100 ? 'ON' : v === 0 ? 'OFF' : '≤' + v)));
      }
    }

    const rst = el('<button class="cr-btn ghost cr-wreset">' + icon('reset') + L('ins_reset_widget', 'Reset widget') + '</button>');
    rst.addEventListener('click', () => {
      const d = Store().defaults().widgets[id];
      Store().set('widgets.' + id, d);
      if (id === 'minimap') APX.pushMinimapRect();
      renderInspector();
    });
    ins.appendChild(rst);
    markScroll(ins);
  }

  function selectWidget(id) {
    selected = id;
    document.querySelectorAll('#hud .widget').forEach((n) => {
      n.classList.toggle('sel', n.dataset.id === id);
    });
    if (activeTab === 'elements') renderPanel();
    renderInspector();
  }

  function refreshAll() {
    renderPanel();
    renderInspector();
    updateDirty();
  }
  APX.creatorRefresh = function () {
    if (!APX.runtime.editMode) return;
    updateDirty();
    document.querySelectorAll('#hud .widget').forEach((n) => {
      n.classList.toggle('sel', n.dataset.id === selected);
    });
  };

  function updateDirty() {
    const b = document.getElementById('cr-dirty');
    if (b) b.hidden = !Store().isDirty();
  }

  // ── canvas interactions ──────────────────────────────────────────────────
  let drag = null;
  let mmPushTimer = null;
  function throttledMinimapPush() {
    if (mmPushTimer) return;
    mmPushTimer = setTimeout(() => {
      mmPushTimer = null;
      APX.pushMinimapRect();
    }, 120);
  }

  function guides(show, v, h) {
    let g = document.getElementById('cr-guides');
    if (!g) {
      g = el('<div id="cr-guides"><i class="gv"></i><i class="gh"></i></div>');
      document.getElementById('creator').appendChild(g);
    }
    g.style.display = show ? 'block' : 'none';
    g.querySelector('.gv').style.display = v ? 'block' : 'none';
    g.querySelector('.gh').style.display = h ? 'block' : 'none';
  }

  // Traz de volta widgets que ficaram guardados fora do ecrã — de uma versão
  // anterior a estes limites, de uma mudança de resolução, ou de um preset
  // feito noutro ecrã. Sem isto o widget existe mas nunca mais se vê, e a
  // única saída era repor tudo. Corre ao abrir o Creator, quando o HUD já
  // renderou e as caixas já têm medidas reais.
  function rescueOffscreen() {
    const k = APX.uiScale();
    const dw = window.innerWidth / k, dh = 1080;
    let saved = 0;

    document.querySelectorAll('#hud .widget').forEach((node) => {
      const id = node.dataset.id;
      const w = Store().get('widgets.' + id);
      if (!w || !w.pos) return;

      const r = node.getBoundingClientRect();
      const cw = r.width / k, ch = r.height / k;
      if (!(cw > 0 && ch > 0)) return;   // escondido: nada a medir

      const p = w.pos;
      const maxX = p.ax === 0.5 ? Math.max(0, (dw - cw) / 2) : Math.max(0, dw - cw);
      const maxY = p.ay === 0.5 ? Math.max(0, (dh - ch) / 2) : Math.max(0, dh - ch);
      const minX = p.ax === 0.5 ? -maxX : 0;
      const minY = p.ay === 0.5 ? -maxY : 0;

      const dx = Math.max(minX, Math.min(maxX, p.dx));
      const dy = Math.max(minY, Math.min(maxY, p.dy));
      if (dx === p.dx && dy === p.dy) return;

      Store().set('widgets.' + id + '.pos.dx', Math.round(dx), { noSnapshot: true });
      Store().set('widgets.' + id + '.pos.dy', Math.round(dy), { noSnapshot: true });
      saved++;
    });

    if (saved) {
      APX.renderAll();
      updateDirty();
    }
  }

  function onPointerDown(e) {
    if (!APX.runtime.editMode) return;
    const wEl = e.target.closest('#hud .widget');
    if (!wEl) return;

    // Um arrasto anterior ainda aberto significa que o `pointerup` se perdeu —
    // acontece no CEF do FiveM quando o jogo rouba o input a meio do gesto.
    // Sem isto o `drag` continuava a apontar para o widget ANTERIOR: o clique
    // seguinte era tratado como continuação desse gesto e o widget saltava
    // (medido a 518 px). Fechar o gesto pendente antes de abrir o novo é o que
    // impede o salto — era esta a causa de "movo umas coisas e desaparecem".
    if (drag) onPointerUp();

    const id = wEl.dataset.id;
    selectWidget(id);
    const k = APX.uiScale();
    const rect = wEl.getBoundingClientRect();
    Store().pushUndo();
    // vw/vh = caixa VISÍVEL em px de design (o rect já inclui o scale do
    // widget). É a caixa que o jogador vê, e é a que place() ancora, por isso
    // é a que o clamp e a conversão para dx/dy têm de usar — as duas pontas
    // com a mesma medida.
    drag = {
      id, el: wEl,
      startX: e.clientX, startY: e.clientY,
      left: rect.left / k, top: rect.top / k,
      vw: rect.width / k, vh: rect.height / k,
      moved: false,
    };
    e.preventDefault();
  }

  function onPointerMove(e) {
    if (!drag) return;
    const k = APX.uiScale();
    const dw = window.innerWidth / k;
    const dh = 1080;
    let nl = drag.left + (e.clientX - drag.startX) / k;
    let nt = drag.top + (e.clientY - drag.startY) / k;
    drag.moved = true;

    // snap: 4px grid + center guides
    nl = Math.round(nl / 2) * 2;
    nt = Math.round(nt / 2) * 2;
    // Centrar e limitar usam a caixa VISÍVEL (com scale) — é essa que o
    // jogador vê tocar nas bordas.
    const cx = nl + drag.vw / 2, cy = nt + drag.vh / 2;
    let gv = false, gh = false;
    if (Math.abs(cx - dw / 2) < 7) { nl = dw / 2 - drag.vw / 2; gv = true; }
    if (Math.abs(cy - dh / 2) < 7) { nt = dh / 2 - drag.vh / 2; gh = true; }
    guides(true, gv, gh);

    // clamp inside screen
    nl = Math.max(0, Math.min(dw - drag.vw, nl));
    nt = Math.max(0, Math.min(dh - drag.vh, nt));

    const w = Store().get('widgets.' + drag.id);
    const p = w.pos;
    const inset = APX.runtime.safeInset || 0;
    const ixd = inset * dw, iyd = inset * dh;
    // place() ancora sempre a caixa VISÍVEL: `right` é medido até ao lado
    // direito depois do scale, e o translate(-50%) centra a caixa já escalada.
    // Por isso a conversão inversa usa vw/vh — com w/h um widget escalado
    // ficava com dx errado por (vw − w) e saltava ao largar.
    let dx, dy;
    if (p.ax === 0) dx = nl - ixd;
    else if (p.ax === 1) dx = dw - (nl + drag.vw) - ixd;
    else dx = nl + drag.vw / 2 - dw / 2;
    if (p.ay === 0) dy = nt - iyd;
    else if (p.ay === 1) dy = dh - (nt + drag.vh) - iyd;
    else dy = nt + drag.vh / 2 - dh / 2;

    Store().set('widgets.' + drag.id + '.pos.dx', Math.round(dx), { noSnapshot: true });
    Store().set('widgets.' + drag.id + '.pos.dy', Math.round(dy), { noSnapshot: true });
    if (drag.id === 'minimap') throttledMinimapPush();
  }

  function onPointerUp() {
    if (!drag) return;
    guides(false);
    const id = drag.id;
    const el2 = drag.el;
    const moved = drag.moved;
    drag = null;

    // Um clique sem arrasto só seleciona: re-ancorar aqui só introduzia
    // arredondamentos numa posição que o jogador não mexeu.
    if (!moved) { updateDirty(); return; }

    // re-anchor to the nearest screen third
    const k = APX.uiScale();
    const dw = window.innerWidth / k;
    const dh = 1080;
    const rect = el2.getBoundingClientRect();
    const nl = rect.left / k, nt = rect.top / k;
    const cw = rect.width / k, ch = rect.height / k;

    // Um widget escondido (display:none) ou ainda por renderizar mede 0×0, e
    // daí saía uma posição no canto que parecia o widget ter desaparecido.
    // Sem medida fiável, o dx/dy que o drag já escreveu fica como está.
    if (!(cw > 0 && ch > 0) || !isFinite(nl) || !isFinite(nt)) { updateDirty(); return; }

    const cx = nl + cw / 2, cy = nt + ch / 2;
    const ax = cx < dw / 3 ? 0 : cx > (2 * dw) / 3 ? 1 : 0.5;
    const ay = cy < 360 ? 0 : cy > 720 ? 1 : 0.5;
    const inset2 = APX.runtime.safeInset || 0;
    const ixd2 = inset2 * dw, iyd2 = inset2 * dh;
    let dx, dy;
    if (ax === 0) dx = nl - ixd2; else if (ax === 1) dx = dw - (nl + cw) - ixd2; else dx = cx - dw / 2;
    if (ay === 0) dy = nt - iyd2; else if (ay === 1) dy = dh - (nt + ch) - iyd2; else dy = cy - 540;

    // Rede de segurança: a re-âncora acima é geometria pura e qualquer medida
    // estranha (widget a animar, fonte a carregar, resize a meio do arrasto)
    // dava um dx/dy que atirava o widget para fora do ecrã sem volta. Limitar
    // ao que mantém a caixa visível é o que faltava para nunca "desaparecer".
    // Ancorado a uma borda, dx é a distância a essa borda: 0 … (ecrã − caixa).
    // Centrado, dx é o desvio a partir do meio, e o limite é METADE da folga
    // — (ecrã − caixa)/2 — senão metade do widget ainda saía do ecrã.
    const maxX = ax === 0.5 ? Math.max(0, (dw - cw) / 2) : Math.max(0, dw - cw);
    const maxY = ay === 0.5 ? Math.max(0, (dh - ch) / 2) : Math.max(0, dh - ch);
    dx = Math.max(ax === 0.5 ? -maxX : 0, Math.min(maxX, dx));
    dy = Math.max(ay === 0.5 ? -maxY : 0, Math.min(maxY, dy));

    const pos = { ax, ay, dx: Math.round(dx), dy: Math.round(dy) };
    Store().set('widgets.' + id + '.pos', pos, { noSnapshot: true });
    if (id === 'minimap') APX.pushMinimapRect();
    updateDirty();
  }

  function onWheel(e) {
    if (!APX.runtime.editMode) return;
    const wEl = e.target.closest('#hud .widget');
    if (!wEl) return;
    const id = wEl.dataset.id;
    if (Store().isLocked('widgets.' + id + '.scale')) return;
    e.preventDefault();
    const cur = Store().get('widgets.' + id + '.scale') || 1;
    const next = Math.max(0.6, Math.min(1.7, cur + (e.deltaY < 0 ? 0.04 : -0.04)));
    Store().set('widgets.' + id + '.scale', Math.round(next * 100) / 100, { noSnapshot: true });
    if (id === 'minimap') throttledMinimapPush();
    if (selected === id) renderInspector();
  }

  function onKey(e) {
    if (!APX.runtime.editMode) return;
    if (e.key === 'Escape') {
      e.preventDefault();
      if (Picker.el && !Picker.el.hidden) { Picker.close(); return; }
      APX.creator.close();
      return;
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z') {
      e.preventDefault();
      if (e.shiftKey) Store().redo(); else Store().undo();
      refreshAll();
      return;
    }
    if (!selected) return;
    const step = e.shiftKey ? 10 : 1;
    const map = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step] };
    const mv = map[e.key];
    if (!mv) return;
    e.preventDefault();
    const w = Store().get('widgets.' + selected);
    const p = w.pos;
    const sx = p.ax === 1 ? -1 : 1;
    const sy = p.ay === 1 ? -1 : 1;

    // Sem limite, uma seta premida somava para sempre e empurrava o widget
    // para fora do ecrã — a mesma rede que o largar do rato já leva.
    const k = APX.uiScale();
    const dw = window.innerWidth / k, dh = 1080;
    const node = document.querySelector('#hud .widget[data-id="' + selected + '"]');
    const r = node ? node.getBoundingClientRect() : null;
    const cw = r ? r.width / k : 0, ch = r ? r.height / k : 0;
    const maxX = p.ax === 0.5 ? Math.max(0, (dw - cw) / 2) : Math.max(0, dw - cw);
    const maxY = p.ay === 0.5 ? Math.max(0, (dh - ch) / 2) : Math.max(0, dh - ch);
    const minX = p.ax === 0.5 ? -maxX : 0;
    const minY = p.ay === 0.5 ? -maxY : 0;

    const ndx = Math.max(minX, Math.min(maxX, p.dx + mv[0] * sx));
    const ndy = Math.max(minY, Math.min(maxY, p.dy + mv[1] * sy));
    Store().set('widgets.' + selected + '.pos.dx', Math.round(ndx), { noSnapshot: true });
    Store().set('widgets.' + selected + '.pos.dy', Math.round(ndy), { noSnapshot: true });
    if (selected === 'minimap') throttledMinimapPush();
  }

  // ── public API ───────────────────────────────────────────────────────────
  APX.creator = {
    open() {
      buildChrome();
      openSnapshot = JSON.stringify(Store().state);
      closing = false;
      APX.runtime.editMode = true;
      document.body.classList.add('editing');
      const root = document.getElementById('creator');
      root.hidden = false;
      void root.offsetWidth;   // commit the closed state, then transition in
      root.classList.add('open');
      applyPanelPositions();
      setTab(activeTab || 'elements');
      selectWidget(selected);
      APX.renderAll();
      // Um frame depois: o renderAll acabou de escrever o DOM e as caixas só
      // têm medidas reais no layout seguinte — medir já dava 0×0 e o resgate
      // ignorava toda a gente.
      requestAnimationFrame(rescueOffscreen);
    },
    close(fromLua) {
      if (closing) return;
      closing = true;
      APX.commit();
      APX.runtime.editMode = false;
      document.body.classList.remove('editing');
      const root = document.getElementById('creator');
      root.classList.remove('open');
      root.hidden = true;
      selectWidget(null);
      APX.renderAll();
      if (!fromLua) APX.nui('closeCreator');
    },
    discard() {
      if (openSnapshot) {
        Store().state = JSON.parse(openSnapshot);
        Store().saveLocalSoon();
        Store().emit('apply');
        Store().markClean();
      }
      this.close();
    },
    select(id) { selectWidget(id); },
  };

  document.addEventListener('pointerdown', onPointerDown);
  document.addEventListener('pointermove', onPointerMove);
  document.addEventListener('pointerup', onPointerUp);

  // Sem isto o arrasto podia ficar PRESO: o CEF do FiveM cancela o ponteiro com
  // facilidade (o jogo rouba o foco, a janela perde-o, o rato sai da página) e
  // nesse caso o `pointerup` NUNCA chega. O `drag` ficava com as coordenadas do
  // widget anterior, e o clique seguinte — noutro widget qualquer — arrancava
  // com esse ponto de partida errado e atirava-o para fora do ecrã.
  // Era isto o "movo umas coisas e desaparecem do nada".
  document.addEventListener('pointercancel', onPointerUp);
  window.addEventListener('blur', onPointerUp);
  document.addEventListener('visibilitychange', () => { if (document.hidden) onPointerUp(); });

  document.addEventListener('wheel', onWheel, { passive: false });
  document.addEventListener('keydown', onKey);
})();

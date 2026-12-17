// APEX HUD — widget registry: every HUD element, each with multiple archetypes,
// rebuilt on style changes and fed by tiny update() calls on data ticks.
(function () {
  window.APX = window.APX || {};
  const Store = () => APX.Store;
  const icon = (n, c) => APX.icon(n, c);

  const BASE_STATS = [
    { id: 'health', icon: 'heart', lkey: 'v_health' },
    { id: 'armour', icon: 'shield', lkey: 'v_armour' },
    { id: 'hunger', icon: 'food', lkey: 'v_hunger' },
    { id: 'thirst', icon: 'droplet', lkey: 'v_thirst' },
    { id: 'stamina', icon: 'bolt', lkey: 'v_stamina' },
    { id: 'oxygen', icon: 'lungs', lkey: 'v_oxygen' },
    { id: 'stress', icon: 'brain', lkey: 'v_stress' },
  ];

  APX.runtime = {
    locales: {},
    customStats: [],
    customFields: [],
    playerInfo: {},
    serverLogo: {},
    stressEnabled: false,
    avatarUrl: null,
    editMode: false,
  };

  function L(key, fallback) {
    const v = APX.runtime.locales[key];
    if (v != null && v !== '') return v;
    return fallback !== undefined ? fallback : key;
  }
  APX.L = L;

  // Minimap frame sizes in design px (1080p base) — the EXACT dimensions the
  // original calibration constants were tuned against (recovered from the
  // original bundle: square w-[246px] h-[154px], circle w-[259px] h-[208px],
  // default top-left 19/872).
  const MINIMAP_SIZE = {
    squaremap: { w: 246, h: 154 },
    circlemap: { w: 259, h: 208 },
  };
  const MINIMAP_REF = { x: 19, yTop: 872 };
  APX.minimapSize = function () {
    const style = Store().get('general.minimapStyle') || 'squaremap';
    return MINIMAP_SIZE[style] || MINIMAP_SIZE.squaremap;
  };

  // ── placement ────────────────────────────────────────────────────────────
  function uiScale() { return window.innerHeight / 1080; }
  APX.uiScale = uiScale;

  function place(el, w) {
    const k = uiScale();
    const s = (w.scale || 1) * k;
    const p = w.pos;
    // respect the game's safe zone: edge-anchored widgets move inward with it
    const inset = APX.runtime.safeInset || 0;
    const ix = inset * window.innerWidth;
    const iy = inset * window.innerHeight;
    let tx = '';
    el.style.left = el.style.right = el.style.top = el.style.bottom = 'auto';
    // As margens TÊM de ser limpas aqui, não só definidas no ramo do centro.
    // Só a âncora central as escreve; ao mudar para uma borda, a margem antiga
    // ficava aplicada — medida a -474px — e empurrava o widget para fora do
    // ecrã com uma posição perfeitamente válida guardada. Era esta a razão de
    // os widgets desaparecerem depois de os mover algumas vezes: o salto só
    // acontece quando a âncora muda de centro para borda, o que explica ser
    // intermitente.
    el.style.marginLeft = el.style.marginTop = '0px';
    if (p.ax === 0) { el.style.left = (p.dx * k + ix) + 'px'; }
    else if (p.ax === 1) { el.style.right = (p.dx * k + ix) + 'px'; }
    else { el.style.left = '50%'; tx = 'translateX(-50%) '; el.style.marginLeft = (p.dx * k) + 'px'; }
    if (p.ay === 0) { el.style.top = (p.dy * k + iy) + 'px'; }
    else if (p.ay === 1) { el.style.bottom = (p.dy * k + iy) + 'px'; }
    else { el.style.top = '50%'; tx += 'translateY(-50%) '; el.style.marginTop = (p.dy * k) + 'px'; }
    const ox = p.ax === 0 ? 'left' : p.ax === 1 ? 'right' : 'center';
    const oy = p.ay === 0 ? 'top' : p.ay === 1 ? 'bottom' : 'center';
    el.style.transformOrigin = ox + ' ' + oy;
    el.style.transform = tx + 'scale(' + s + ')';
    el.style.opacity = w.opacity == null ? 1 : w.opacity;
  }

  // Visual top-left rect in design px (for the minimap native follow + guides)
  APX.widgetRect = function (id) {
    const w = Store().get('widgets.' + id);
    const el = document.querySelector('.widget[data-id="' + id + '"]');
    if (!w || !el) return null;
    const k = uiScale();
    const r = el.getBoundingClientRect();
    return { x: r.left / k, y: r.top / k, w: r.width / k, h: r.height / k };
  };

  // ── widget base ──────────────────────────────────────────────────────────
  function makeWidget(def) {
    return Object.assign({
      el: null,
      refs: {},
      ensure(host) {
        if (!this.el) {
          this.el = document.createElement('div');
          this.el.className = 'widget';
          this.el.dataset.id = this.id;
          host.appendChild(this.el);
        }
        return this.el;
      },
      render(host) {
        const w = Store().get('widgets.' + this.id);
        const el = this.ensure(host);
        el.classList.toggle('off', !w.on);
        el.classList.toggle('nbg', !!(w.opts && w.opts.bg === false));
        APX.theme.applyWidgetAccent(el, w.accent, Store().get('theme.glow'));
        el.dataset.arch = w.archetype || 'default';
        this.build(el, w);
        place(el, w);
      },
      reposition() {
        const w = Store().get('widgets.' + this.id);
        if (this.el) place(this.el, w);
      },
      build() {},
      update() {},
    }, def);
  }

  const widgets = {};
  APX.widgetOrder = ['minimap', 'status', 'location', 'compass', 'clock', 'voice', 'identity', 'weapon', 'speedo', 'speedlimit', 'logo'];

  // ═════════════════════════════ STATUS (vitals) ═══════════════════════════
  widgets.status = makeWidget({
    id: 'status',
    meta: { lkey: 'el_status', icon: 'heart' },
    statDefs() {
      const defs = BASE_STATS.filter((s) => s.id !== 'stress' || APX.runtime.stressEnabled);
      const customs = (APX.runtime.customStats || []).map((c) => ({
        id: c.id, icon: c.icon || 'sparkle', label: c.label, custom: true, color: c.color || '#8B8B8C',
      }));
      return defs.concat(customs);
    },
    build(el, w) {
      const arch = w.archetype;
      el.innerHTML = '';
      this.refs = { items: {} };
      const wrap = document.createElement('div');
      wrap.className = 'st st-' + arch + (w.opts.direction === 'column' ? ' st-col' : '');
      el.appendChild(wrap);

      for (const def of this.statDefs()) {
        const color = def.custom ? def.color : (w.colors[def.id] || '#8B8B8C');
        const item = document.createElement('div');
        // VBRP: start collapsed ('vh') until the first value decides — no flash
        item.className = 'st-item' + (APX.vis && !APX.runtime.editMode ? ' vh' : '');
        item.dataset.stat = def.id;
        item.style.setProperty('--stc', color);
        item.style.setProperty('--stc-a12', APX.theme.alpha(color, 0.14));
        item.style.setProperty('--stc-a30', APX.theme.alpha(color, 0.30));

        const ic = def.custom ? APX.iconPath(def.icon) : icon(def.icon);
        if (arch === 'pills') {
          item.innerHTML =
            '<div class="st-ic">' + ic + '</div>' +
            (w.opts.values ? '<div class="st-val mono">100</div>' : '') +
            '<div class="st-track"><div class="st-fill"></div></div>';
        } else if (arch === 'bars' || arch === 'segments') {
          item.innerHTML =
            '<div class="st-ic">' + ic + '</div>' +
            '<div class="st-track' + (arch === 'segments' ? ' st-segtrack' : '') + '"><div class="st-fill"></div>' +
            (arch === 'segments' ? '<i class="st-notches"></i>' : '') + '</div>' +
            (w.opts.values ? '<div class="st-val mono">100</div>' : '');
        } else if (arch === 'orbs') {
          item.innerHTML =
            '<svg class="st-orb" viewBox="0 0 40 40">' +
            '<circle class="st-orb-track" cx="20" cy="20" r="16.5"/>' +
            '<circle class="st-orb-fill" cx="20" cy="20" r="16.5"/>' +
            '</svg><div class="st-ic">' + ic + '</div>' +
            (w.opts.values ? '<div class="st-val mono">100</div>' : '');
        } else if (arch === 'tiles' || arch === 'edge') {
          item.innerHTML =
            '<div class="st-track"><div class="st-fill"></div></div>' +
            '<div class="st-ic">' + ic + '</div>';
        } else if (arch === 'dots') {
          item.innerHTML =
            '<div class="st-ic">' + ic + '</div>' +
            '<div class="st-dots"><i></i><i></i><i></i><i></i><i></i></div>' +
            (w.opts.values ? '<div class="st-val mono">100</div>' : '');
        } else { // glyphs
          item.innerHTML =
            '<div class="st-ic">' + ic + '</div>' +
            '<div class="st-val mono">100</div>';
        }
        wrap.appendChild(item);
        this.refs.items[def.id] = {
          el: item,
          fill: item.querySelector('.st-fill') || item.querySelector('.st-orb-fill'),
          val: item.querySelector('.st-val'),
          dots: item.querySelectorAll('.st-dots i'),
        };
      }
      this.update(this.lastData || {});
    },
    lastData: null,
    update(d) {
      this.lastData = d;
      const w = Store().get('widgets.status');
      if (!w) return;
      const arch = this._arch || w.archetype;   // _arch: showcase override
      const values = {
        health: d.hp, armour: d.armour, hunger: d.hunger, thirst: d.thirst,
        stamina: d.stamina, oxygen: d.oxygen, stress: d.stress,
      };
      if (d.custom) for (const k in d.custom) values[k] = d.custom[k];

      for (const id in this.refs.items) {
        const r = this.refs.items[id];
        let v = values[id];
        if (v == null) continue;
        v = Math.max(0, Math.min(100, v));
        const th = (w.thresholds && w.thresholds[id] != null) ? w.thresholds[id] : 100;
        let show = th >= 100 || v <= th;
        if (id === 'armour' && v <= 0) show = false;
        if (id === 'oxygen' && !d.underwater && v >= 100) show = false;
        if (id === 'stress' && v <= 0) show = false;
        // in the creator every stat stays visible at full strength so it can
        // be customized; only an explicit OFF (threshold 0) ghosts it there.
        // NEVER force a display value — archetypes lay st-items out differently
        const editing = APX.runtime.editMode;
        if (APX.vis) {
          // VBRP: visibility mode / "when needed" rules + animated collapse
          // ('vh') instead of display:none, so vitals fade and slide, never jump
          r.el.classList.remove('gone');
          r.el.classList.toggle('vh', !APX.vis.statVisible(id, v, show) && !editing);
        } else {
          r.el.classList.toggle('gone', !show && !editing);
        }
        r.el.classList.toggle('ghost', editing && th <= 0);
        r.el.classList.toggle('low', v <= 20 && id !== 'stress');
        r.el.classList.toggle('crit', (id === 'health' && v <= 10) || (id === 'stress' && v >= 90));
        if (r.val) r.val.textContent = Math.round(v);
        if (r.dots && r.dots.length) {
          const lit = Math.max(v > 0 ? 1 : 0, Math.round(v / 20));
          for (let i = 0; i < r.dots.length; i++) r.dots[i].classList.toggle('on', i < lit);
        }
        if (r.fill) {
          if (arch === 'orbs') {
            const c = 2 * Math.PI * 16.5;
            r.fill.style.strokeDasharray = c.toFixed(1);
            r.fill.style.strokeDashoffset = (c * (1 - v / 100)).toFixed(1);
          } else if (arch === 'tiles' || arch === 'edge') {
            r.fill.style.height = v + '%';
          } else {
            r.fill.style.width = v + '%';
          }
        }
      }
    },
  });

  // ═════════════════════════════ MINIMAP frame ═════════════════════════════
  widgets.minimap = makeWidget({
    id: 'minimap',
    meta: { lkey: 'el_minimap', icon: 'map' },
    build(el, w) {
      const size = APX.minimapSize();
      const round = (Store().get('general.minimapStyle') === 'circlemap');
      el.innerHTML = '';
      const f = document.createElement('div');
      f.className = 'mm mm-' + w.archetype + (round ? ' mm-round' : '');
      f.style.width = size.w + 'px';
      f.style.height = size.h + 'px';
      if (w.archetype === 'corners') {
        f.innerHTML = '<i class="c c1"></i><i class="c c2"></i><i class="c c3"></i><i class="c c4"></i>';
      } else if (w.archetype === 'seam') {
        f.innerHTML = '<i class="seam"></i>';
      }
      if (APX.MOCK) {
        const ph = document.createElement('div');
        ph.className = 'mm-mock';
        f.appendChild(ph);
      }
      el.appendChild(f);
      this.refs = { root: f };   // showcase self-heal checks refs.root
    },
    // native follow: creator calls APX.pushMinimapRect() after drag/scale
  });

  APX.pushMinimapRect = function (persistOnly) {
    const w = Store().get('widgets.minimap');
    if (!w) return null;
    const size = APX.minimapSize();
    const s = w.scale || 1;
    const p = w.pos;
    // raw design coords, WITHOUT the safe-zone inset: the native radar anchors
    // shift with the safe zone by themselves, matching the frame's inset.
    let x, y;
    if (p.ax === 0) x = p.dx;
    else if (p.ax === 1) x = 1920 - p.dx - size.w * s;
    else x = 960 + p.dx - (size.w * s) / 2;
    if (p.ay === 0) y = p.dy;
    else if (p.ay === 1) y = 1080 - p.dy - size.h * s;
    else y = 540 + p.dy - (size.h * s) / 2;
    // final fractional offsets, anchored on the frame BOTTOM so scaling grows
    // upward in sync with the native components; per-style bottom reference
    // per-style radar trims: square and round each keep their own
    const styleKey = (Store().get('general.minimapStyle') === 'circlemap') ? 'rd' : 'sq';
    const tr = (w.opts && w.opts[styleKey]) || {};
    const ox = tr.ox || 0;
    const oy = tr.oy || 0;
    const rw = tr.rw || 0;   // radar size trims, in %
    const rh = tr.rh || 0;
    // fx/fy = deslocamento da moldura em relação à posição de calibração.
    //
    // A referência TAMBÉM tem de escalar. O Lua reconstrói o radar como
    // `cal * s + pos`, ou seja a figura de calibração inteira cresce com a
    // escala; se `pos` medir o desvio contra a referência por escalar, sobra
    // um erro proporcional a (s − 1) — o radar ficava certo a 100% e deslizava
    // para fora da moldura a qualquer outra escala (medido até 120 px).
    // Descontar a referência escalada elimina esse termo: verificado a 0.000 px
    // em todas as âncoras, escalas (0.6–2.2) e posições.
    const refBottom = 1080 - (MINIMAP_REF.yTop + size.h);   // fundo da moldura de referência
    const frameBottom = 1080 - (y + size.h * s);            // fundo da moldura actual
    const rect = {
      x: Math.round(x),
      y: Math.round(y),
      yb: Math.round(y + size.h * s),
      fx: (x - MINIMAP_REF.x * s + ox) / 1920,
      fy: (frameBottom - refBottom * s + oy) / 1080,
      scale: s,
      ox: ox, oy: oy, rw: rw, rh: rh,
      // VBRP: a minimap set to "When needed" hides the native radar too — but
      // only live pushes follow that; the persisted copy always says w.on
      visible: persistOnly ? w.on : (w.on && !(APX.vis && APX.vis.hidden('minimap'))),
    };
    if (!persistOnly) APX.nui('minimapRect', rect);
    return rect;
  };

  // ═════════════════════════════ COMPASS ═══════════════════════════════════
  widgets.compass = makeWidget({
    id: 'compass',
    meta: { lkey: 'el_compass', icon: 'compassIc' },
    heading: 0, shown: 0,
    build(el, w) {
      el.innerHTML = '';
      this.refs = {};
      if (w.archetype === 'tape' || w.archetype === 'strip') {
        const width = w.opts.width || 360;
        el.innerHTML =
          '<div class="cp-tape' + (w.archetype === 'strip' ? ' cp-naked naked' : '') + '" style="width:' + width + 'px">' +
          '<div class="cp-strip"></div>' +
          '<div class="cp-needle"></div>' +
          '<div class="cp-fade"></div>' +
          (w.opts.degrees ? '<div class="cp-deg mono">000</div>' : '') +
          '</div>' +
          (w.opts.street ? '<div class="cp-street"><span class="cp-street-txt"></span></div>' : '');
        const strip = el.querySelector('.cp-strip');
        let html = '';
        // 3 copies for wrap-around, 2px per degree
        for (let c = 0; c < 3; c++) {
          for (let d = 0; d < 360; d += 5) {
            const major = d % 45 === 0;
            html += '<i class="t' + (major ? ' M' : '') + '" style="left:' + ((c * 360 + d) * 2) + 'px"></i>';
            if (major) {
              const names = { 0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW' };
              html += '<b class="' + (d === 0 ? 'north' : '') + '" style="left:' + ((c * 360 + d) * 2) + 'px">' + names[d] + '</b>';
            }
          }
        }
        strip.innerHTML = html;
        this.refs.strip = strip;
        this.refs.deg = el.querySelector('.cp-deg');
        this.refs.street = el.querySelector('.cp-street-txt');
        this.refs.width = width;
      } else if (w.archetype === 'degrees') {
        el.innerHTML =
          '<div class="cp-degbig naked">' +
          '<b class="cp-dnum mono">000</b><span class="cp-dsep">°</span>' +
          '<span class="cp-dcard mono">N</span>' +
          '</div>';
        this.refs.deg = el.querySelector('.cp-dnum');
        this.refs.card = el.querySelector('.cp-dcard');
        this.refs.degRaw = true;
      } else if (w.archetype === 'rose') {
        el.innerHTML =
          '<div class="cp-rose">' +
          '<div class="cp-dial"><b>N</b><b class="e">E</b><b class="s">S</b><b class="w">W</b><i></i><i class="i2"></i></div>' +
          '<div class="cp-pin"></div>' +
          '<div class="cp-deg mono">000</div>' +
          '</div>';
        this.refs.dial = el.querySelector('.cp-dial');
        this.refs.deg = el.querySelector('.cp-deg');
      } else { // chip
        el.innerHTML =
          '<div class="cp-chip">' +
          '<span class="cp-card mono">N</span>' +
          (w.opts.degrees ? '<span class="cp-deg mono">000°</span>' : '') +
          '</div>';
        this.refs.card = el.querySelector('.cp-card');
        this.refs.deg = el.querySelector('.cp-deg');
      }
      this.applyFrame();
    },
    setHeading(h) { this.heading = h; },
    setStreet(s) {
      if (this.refs.street) this.refs.street.textContent = s || '';
    },
    applyFrame() {
      // lerp shown → heading (shortest way around)
      let diff = ((this.heading - this.shown + 540) % 360) - 180;
      this.shown = (this.shown + diff * 0.18 + 360) % 360;
      const w = Store().get('widgets.compass');
      if (!w) return;
      const archC = this._arch || w.archetype;   // _arch: showcase override
      if ((archC === 'tape' || archC === 'strip') && this.refs.strip) {
        const px = (this.shown + 360) * 2 - (this.refs.width / 2);
        this.refs.strip.style.transform = 'translateX(' + (-px) + 'px)';
        if (this.refs.deg) this.refs.deg.textContent = String(Math.round(this.shown) % 360).padStart(3, '0');
      } else if (archC === 'rose' && this.refs.dial) {
        this.refs.dial.style.transform = 'rotate(' + (-this.shown) + 'deg)';
        if (this.refs.deg) this.refs.deg.textContent = String(Math.round(this.shown) % 360).padStart(3, '0');
      } else if (this.refs.card) {
        const names = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
        this.refs.card.textContent = names[Math.floor(((this.shown + 22.5) % 360) / 45)];
        if (this.refs.deg) {
          const txt = String(Math.round(this.shown) % 360).padStart(3, '0');
          this.refs.deg.textContent = this.refs.degRaw ? txt : txt + '°';
        }
      }
    },
  });

  // ═════════════════════════════ LOCATION ══════════════════════════════════
  widgets.location = makeWidget({
    id: 'location',
    meta: { lkey: 'el_location', icon: 'pin' },
    build(el, w) {
      el.innerHTML = '';
      if (w.archetype === 'card') {
        el.innerHTML =
          '<div class="loc loc-card">' +
          '<div class="loc-ic">' + icon('pin') + '</div>' +
          '<div class="loc-body"><div class="loc-street"></div>' +
          (w.opts.zone ? '<div class="loc-zone mono"></div>' : '') + '</div>' +
          '</div>';
      } else if (w.archetype === 'split') {
        el.innerHTML =
          '<div class="loc loc-split">' +
          '<div class="loc-chipA"><span class="loc-street"></span></div>' +
          (w.opts.zone ? '<div class="loc-chipB mono"><span class="loc-zone"></span></div>' : '') +
          '</div>';
      } else if (w.archetype === 'stacked') {
        el.innerHTML =
          '<div class="loc loc-stacked naked">' +
          '<span class="loc-street"></span>' +
          (w.opts.zone ? '<span class="loc-zone mono"></span>' : '') +
          '</div>';
      } else { // inline (naked)
        el.innerHTML =
          '<div class="loc loc-inline naked">' +
          '<span class="loc-street"></span>' +
          (w.opts.zone ? '<span class="loc-dot">·</span><span class="loc-zone"></span>' : '') +
          '</div>';
      }
      this.refs = {
        street: el.querySelector('.loc-street'),
        zone: el.querySelector('.loc-zone'),
      };
      this.update(this.last || {});
    },
    last: null,
    update(d) {
      this.last = d;
      if (this.refs.street && d.street != null) this.refs.street.textContent = d.street || '—';
      if (this.refs.zone && d.zone != null) this.refs.zone.textContent = (d.zone || '').toUpperCase();
    },
  });

  // ═════════════════════════════ CLOCK ═════════════════════════════════════
  widgets.clock = makeWidget({
    id: 'clock',
    meta: { lkey: 'el_clock', icon: 'clock' },
    build(el, w) {
      if (w.archetype === 'mono') {
        el.innerHTML =
          '<div class="clk clk-mono naked"><span class="clk-t mono">00:00</span><span class="clk-p mono"></span></div>';
      } else if (w.archetype === 'block') {
        el.innerHTML =
          '<div class="clk clk-block">' + icon('clock') +
          '<span class="clk-col"><span class="clk-t mono">00:00</span><span class="clk-p mono"></span></span></div>';
      } else {
        el.innerHTML =
          '<div class="clk">' + icon('clock') + '<span class="clk-t mono">00:00</span><span class="clk-p mono"></span></div>';
      }
      this.refs = { t: el.querySelector('.clk-t'), p: el.querySelector('.clk-p') };
      this.update(this.last || { hours: 12, minutes: 0 });
    },
    last: null,
    update(d) {
      if (d.hours == null) return;
      this.last = d;
      const g = Store().get('general.clock24');
      let h = d.hours, suffix = '';
      if (!g) {
        suffix = h >= 12 ? 'PM' : 'AM';
        h = h % 12; if (h === 0) h = 12;
      }
      this.refs.t.textContent = String(h).padStart(2, '0') + ':' + String(d.minutes).padStart(2, '0');
      this.refs.p.textContent = suffix;
      this.refs.p.style.display = suffix ? '' : 'none';
    },
  });

  // ═════════════════════════════ IDENTITY ══════════════════════════════════
  widgets.identity = makeWidget({
    id: 'identity',
    meta: { lkey: 'el_identity', icon: 'badge' },
    fieldDefs(w) {
      const out = [];
      const pi = APX.runtime.playerInfo || {};
      if (w.opts.id && pi.playerId !== false) out.push({ id: 'id', icon: 'badge', lkey: 'id_id' });
      if (w.opts.job && pi.jobTime !== false) out.push({ id: 'job', icon: 'briefcase', lkey: 'id_job' });
      if (w.opts.cash && pi.bankCash !== false) out.push({ id: 'cash', icon: 'wallet', lkey: 'id_cash' });
      if (w.opts.bank && pi.bankCash !== false) out.push({ id: 'bank', icon: 'bank', lkey: 'id_bank' });
      for (const f of APX.runtime.customFields || []) {
        out.push({ id: 'cf_' + f.id, icon: f.icon || 'users', label: f.label, custom: f.id });
      }
      return out;
    },
    build(el, w) {
      el.innerHTML = '';
      this.refs = { vals: {} };
      const defs = this.fieldDefs(w);
      const wrap = document.createElement('div');
      wrap.className = 'idn idn-' + w.archetype;
      el.appendChild(wrap);

      let avatarHtml = '';
      if (w.opts.avatar) {
        const photo = APX.runtime.avatarUrl || APX.runtime.mugshotUrl;
        avatarHtml = '<div class="idn-ava">' +
          (photo ? '<img src="' + photo + '" alt="">' : icon('badge')) +
          '</div>';
      }

      if (w.archetype === 'card') {
        let rows = '';
        for (const d of defs) {
          const label = d.label || L(d.lkey, d.id);
          rows += '<div class="idn-row" data-f="' + d.id + '">' +
            '<span class="idn-l">' + label + '</span><span class="idn-v mono">—</span></div>';
        }
        wrap.innerHTML = avatarHtml + '<div class="idn-rows">' + rows + '</div>';
      } else if (w.archetype === 'dock') {
        let cells = avatarHtml;
        for (const d of defs) {
          cells += '<div class="idn-cell" data-f="' + d.id + '">' +
            '<span class="idn-ic">' + (d.custom ? APX.iconPath(d.icon) : icon(d.icon)) + '</span>' +
            '<span class="idn-v mono">—</span></div>';
        }
        wrap.innerHTML = cells;
      } else if (w.archetype === 'strip') {
        let lines = '';
        for (const d of defs) {
          lines += '<div class="idn-line naked" data-f="' + d.id + '">' +
            '<span class="idn-ic">' + (d.custom ? APX.iconPath(d.icon) : icon(d.icon)) + '</span>' +
            '<span class="idn-v mono">—</span></div>';
        }
        wrap.innerHTML = (avatarHtml ? '<div class="idn-top">' + avatarHtml + '</div>' : '') + lines;
      } else { // stack
        let chips = '';
        for (const d of defs) {
          chips += '<div class="idn-chip" data-f="' + d.id + '">' +
            '<span class="idn-ic">' + (d.custom ? APX.iconPath(d.icon) : icon(d.icon)) + '</span>' +
            '<span class="idn-v mono">—</span></div>';
        }
        wrap.innerHTML = (avatarHtml ? '<div class="idn-top">' + avatarHtml + '</div>' : '') + chips;
      }
      for (const d of defs) {
        const cell = wrap.querySelector('[data-f="' + d.id + '"] .idn-v');
        this.refs.vals[d.id] = { el: cell, custom: d.custom };
      }
      // if the mugshot texture fails to load, fall back to the icon
      const avaImg = wrap.querySelector('.idn-ava img');
      if (avaImg) {
        avaImg.addEventListener('error', () => {
          if (avaImg.src === APX.runtime.mugshotUrl) APX.runtime.mugshotUrl = null;
          avaImg.parentNode.innerHTML = icon('badge');
        });
      }
      // no portrait yet? pull one from Lua (throttled) — dual path with the
      // push loop so the avatar always ends up populated
      if (w.opts.avatar && !APX.runtime.avatarUrl && !APX.runtime.mugshotUrl && !APX.MOCK) {
        const now = Date.now();
        if (!APX._mugReqAt || now - APX._mugReqAt > 3000) {
          APX._mugReqAt = now;
          APX.nui('mugshot').then((r) => {
            if (r && r.url) {
              APX.runtime.mugshotUrl = r.url;
              this.render(this.el.parentNode);
            }
          });
        }
      }
      this.update(this.last || {});
    },
    last: null,
    fmtMoney(v) {
      return '$' + (v || 0).toLocaleString('en-US');
    },
    update(d) {
      if (d && Object.keys(d).length) this.last = Object.assign({}, this.last, d);
      const data = this.last || {};
      const r = this.refs.vals || {};
      if (r.id && r.id.el && data.id != null) r.id.el.textContent = data.id;
      if (r.job && r.job.el && data.job != null) r.job.el.textContent = data.job || '—';
      if (r.cash && r.cash.el && data.cash != null) r.cash.el.textContent = this.fmtMoney(data.cash);
      if (r.bank && r.bank.el && data.bank != null) r.bank.el.textContent = this.fmtMoney(data.bank);
      if (data.fields) {
        for (const k in data.fields) {
          const ref = r['cf_' + k];
          if (ref && ref.el) ref.el.textContent = data.fields[k];
        }
      }
    },
  });

  // ═════════════════════════════ VOICE ═════════════════════════════════════
  widgets.voice = makeWidget({
    id: 'voice',
    meta: { lkey: 'el_voice', icon: 'mic' },
    build(el, w) {
      el.innerHTML = '';
      if (w.archetype === 'orb') {
        el.innerHTML = '<div class="vc vc-orb"><span class="vc-ic">' + icon('mic') + '</span></div>';
      } else if (w.archetype === 'dot') {
        el.innerHTML = '<div class="vc vc-dotm"><i class="vc-dot-i"></i>' +
          (w.opts.radio ? '<span class="vc-radio mono">' + icon('radio') + '<b></b></span>' : '') + '</div>';
      } else if (w.archetype === 'bars') {
        el.innerHTML = '<div class="vc vc-bars"><i></i><i></i><i></i><i></i></div>';
      } else {
        el.innerHTML =
          '<div class="vc vc-pill">' +
          '<span class="vc-ic">' + icon('mic') + '</span>' +
          '<span class="vc-lv"><i></i><i></i><i></i></span>' +
          (w.opts.radio ? '<span class="vc-radio mono">' + icon('radio') + '<b></b></span>' : '') +
          '</div>';
      }
      this.refs = {
        root: el.firstChild,
        lv: el.querySelectorAll('.vc-lv i'),
        radio: el.querySelector('.vc-radio'),
        radioCh: el.querySelector('.vc-radio b'),
      };
      this.update(this.last || {});
    },
    last: null,
    update(d) {
      if (d.voiceLevel == null && this.last) d = this.last;
      this.last = d;
      if (!this.refs.root) return;
      this.refs.root.classList.toggle('talking', !!d.talking);
      if (this.refs.lv && this.refs.lv.length) {
        for (let i = 0; i < this.refs.lv.length; i++) {
          this.refs.lv[i].classList.toggle('on', i < (d.voiceLevel || 2));
        }
      }
      if (this.refs.radio) {
        const showRadio = (d.radio || 0) > 0 && (APX.runtime.playerInfo.radio !== false);
        this.refs.radio.classList.toggle('gone', !showRadio);
        if (this.refs.radioCh) this.refs.radioCh.textContent = d.radio || '';
      }
    },
  });

  // ═════════════════════════════ WEAPON ════════════════════════════════════
  widgets.weapon = makeWidget({
    id: 'weapon',
    meta: { lkey: 'el_weapon', icon: 'gun' },
    build(el, w) {
      el.innerHTML = '';
      if (w.archetype === 'minimal') {
        el.innerHTML =
          '<div class="wp wp-min naked"><span class="wp-ic">' + icon('crosshair') + '</span>' +
          '<span class="wp-ammo mono"><b class="wp-clip">0</b><i>/</i><span class="wp-res">0</span></span></div>';
      } else if (w.archetype === 'slot') {
        el.innerHTML =
          '<div class="wp wp-slot">' +
          '<span class="wp-ic">' + icon('gun') + '</span>' +
          '<span class="wp-ammo mono"><b class="wp-clip">0</b><i>/</i><span class="wp-res">0</span></span>' +
          '</div>';
      } else if (w.archetype === 'card') {
        el.innerHTML =
          '<div class="wp wp-card">' +
          '<div class="wp-ic">' + icon('gun') + '</div>' +
          '<div class="wp-body"><div class="wp-name"></div>' +
          '<div class="wp-ammo mono"><b class="wp-clip">0</b><i>/</i><span class="wp-res">0</span></div></div>' +
          '</div>';
      } else { // chip
        el.innerHTML =
          '<div class="wp wp-chip">' +
          '<span class="wp-ic">' + icon('gun') + '</span>' +
          '<span class="wp-name"></span>' +
          '<span class="wp-ammo mono"><b class="wp-clip">0</b><i>/</i><span class="wp-res">0</span></span>' +
          '</div>';
      }
      this.refs = {
        root: el.firstChild,
        name: el.querySelector('.wp-name'),
        clip: el.querySelector('.wp-clip'),
        res: el.querySelector('.wp-res'),
      };
      this.update(this.last || { equipped: false });
    },
    last: null,
    update(d) {
      this.last = d;
      if (!this.refs.root) return;
      const show = !!d.equipped && APX.runtime.playerInfo.weapon !== false;
      this.refs.root.classList.toggle('gone', !show && !APX.runtime.editMode);
      if (!show && APX.runtime.editMode) {
        if (this.refs.name) this.refs.name.textContent = 'Pistol Mk II';
        if (this.refs.clip) this.refs.clip.textContent = '12';
        if (this.refs.res) this.refs.res.textContent = '48';
        this.refs.root.classList.remove('gone');
        return;
      }
      if (!show) return;
      if (this.refs.name) this.refs.name.textContent = d.label || '';
      if (this.refs.clip) this.refs.clip.textContent = d.clip != null ? d.clip : 0;
      if (this.refs.res) this.refs.res.textContent = d.reserve != null ? d.reserve : 0;
    },
  });

  // ═════════════════════════════ SPEED LIMIT ═══════════════════════════════
  widgets.speedlimit = makeWidget({
    id: 'speedlimit',
    meta: { lkey: 'el_speedlimit', icon: 'limit' },
    build(el, w) {
      el.innerHTML = w.archetype === 'us'
        ? '<div class="sl sl-us"><span class="sl-cap">SPEED<br>LIMIT</span><b class="sl-v mono">50</b></div>'
        : w.archetype === 'chip'
          ? '<div class="sl sl-chip"><span class="sl-cap mono">' + L('w_limit', 'LIMIT') + '</span><b class="sl-v mono">50</b></div>'
          : '<div class="sl sl-eu"><b class="sl-v mono">50</b></div>';
      this.refs = { root: el.firstChild, v: el.querySelector('.sl-v') };
      this.update(this.last || { limit: 0 });
    },
    last: null,
    update(d) {
      this.last = d;
      if (!this.refs.root) return;
      const show = (d.limit || 0) > 0 || APX.runtime.editMode;
      // VBRP: fade the whole widget ('vs') instead of display:none — but keep the
      // old behaviour for the showcase, whose cells share this widget's code
      if (APX.vis && this.el && !APX.runtime.showcaseOpen) {
        this.refs.root.classList.remove('gone');
        this.el.classList.toggle('vs', !show);
      } else {
        this.refs.root.classList.toggle('gone', !show);
      }
      if (this.refs.v && (d.limit || !APX.vis)) this.refs.v.textContent = d.limit || 50;   // VBRP: keep the last value while fading out
      this.refs.root.classList.toggle('over', !!d.over);
    },
  });

  // ═════════════════════════════ LOGO ══════════════════════════════════════
  widgets.logo = makeWidget({
    id: 'logo',
    meta: { lkey: 'el_logo', icon: 'image' },
    build(el, w) {
      const cfg = APX.runtime.serverLogo || {};
      const wpx = cfg.width || 60, hpx = cfg.height || 60;
      el.innerHTML = '<img class="logo-img" src="assets/Logo.png" alt="" style="width:' + wpx + 'px;height:' + hpx + 'px">';
    },
  });

  APX.widgets = widgets;
  APX.place = place;

  // compass animation loop (single rAF for cheap lerp)
  function loop() {
    if (widgets.compass.el && !widgets.compass.el.classList.contains('off')) {
      widgets.compass.applyFrame();
    }
    requestAnimationFrame(loop);
  }
  requestAnimationFrame(loop);
})();

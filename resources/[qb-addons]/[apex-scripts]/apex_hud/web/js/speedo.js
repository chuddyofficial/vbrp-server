// APEX HUD — speedometer widget: six archetypes, adapting to the vehicle
// type (car/bike, bicycle, boat, aircraft, train). Visibility is driven by a
// real in-vehicle flag — creator preview data never leaks into it.
(function () {
  window.APX = window.APX || {};
  const Store = () => APX.Store;
  const icon = (n, c) => APX.icon(n, c);
  const L = (k, f) => APX.L(k, f);

  // Gauge styles are class-appropriate: each vehicle class only ever uses
  // (and the creator only ever offers) designs made for it.
  const ALLOWED = {
    car: ['classic', 'needle', 'apex', 'ring', 'arc', 'race', 'digits', 'slim'],
    bicycle: ['cycle', 'fitness', 'bikebar', 'digits'],
    boat: ['marine', 'helm', 'regatta', 'digits'],
    air: ['avionics', 'jethud', 'cockpit', 'digits'],
    train: ['loco', 'slim', 'digits', 'classic'],
  };
  APX.speedoAllowed = ALLOWED;

  function classOf(type) {
    if (type === 'bicycle') return 'bicycle';
    if (type === 'boat') return 'boat';
    if (type === 'heli' || type === 'plane') return 'air';
    if (type === 'train') return 'train';
    return 'car';
  }
  APX.speedoClassOf = classOf;

  function effArch(w, type) {
    const cls = classOf(type);
    let a = cls === 'bicycle' ? w.archBicycle
      : cls === 'boat' ? w.archBoat
      : cls === 'air' ? w.archAir
      : cls === 'train' ? w.archTrain
      : w.archetype;
    if (!a || ALLOWED[cls].indexOf(a) < 0) a = ALLOWED[cls][0];
    return a;
  }

  function features(type, opts) {
    const f = {
      rpm: opts.rpm !== false, fuel: opts.fuel !== false, engine: opts.engine !== false,
      gear: opts.gear !== false, belt: opts.belt !== false, extra: null,
    };
    if (type === 'bicycle') { f.rpm = false; f.fuel = false; f.engine = false; f.gear = false; f.belt = false; f.extra = 'bike'; }
    else if (type === 'boat') { f.gear = false; f.belt = false; f.extra = 'hdg'; }
    else if (type === 'heli' || type === 'plane') { f.gear = false; f.belt = false; f.extra = 'alt'; }
    else if (type === 'train') { f.fuel = false; f.belt = false; }
    return f;
  }

  const statusRow = (f) =>
    '<div class="sp-status">' +
    (f.belt ? '<span class="sp-st sp-belt">' + icon('belt') + '</span>' : '') +
    '<span class="sp-st sp-lights">' + icon('beamLow') + '</span>' +
    '<span class="sp-st sp-indL">' + icon('arrowL') + '</span>' +
    '<span class="sp-st sp-indR">' + icon('arrowR') + '</span>' +
    '<span class="sp-st sp-cruise mono">' + L('w_cruise', 'CRUISE') + '</span>' +
    '<span class="sp-st sp-limit mono"><b>50</b></span>' +
    '</div>';

  const microBars = (f) =>
    '<div class="sp-micro">' +
    (f.fuel ? '<div class="sp-mb sp-fuel"><span class="sp-mb-ic">' + icon('fuel') + '</span><span class="sp-mb-track"><i></i></span></div>' : '') +
    (f.engine ? '<div class="sp-mb sp-eng"><span class="sp-mb-ic">' + icon('engine') + '</span><span class="sp-mb-track"><i></i></span></div>' : '') +
    '</div>';

  const extraBlock = (f) => {
    if (f.extra === 'alt') {
      return '<div class="sp-extra mono"><span class="sp-x-l">' + L('w_alt', 'ALT') + '</span><b class="sp-alt">0</b>' +
             '<span class="sp-x-l">' + L('w_hdg', 'HDG') + '</span><b class="sp-hdg">000</b>' +
             '<span class="sp-stall">' + L('w_stall', 'STALL') + '</span></div>';
    }
    if (f.extra === 'hdg') {
      return '<div class="sp-extra mono"><span class="sp-x-l">' + L('w_hdg', 'HDG') + '</span><b class="sp-hdg">000</b></div>';
    }
    if (f.extra === 'bike') {
      return '<div class="sp-extra mono"><span class="sp-x-ic">' + icon('heartbeat') + '</span><b class="sp-bpm">72</b>' +
             '<span class="sp-x-l">' + L('w_bpm', 'BPM') + '</span></div>';
    }
    return '';
  };

  // classic 270° arc geometry (prism-style gauge)
  const ARC = { cx: 85, cy: 85, r: 70 };
  const ARC_LEN = 2 * Math.PI * ARC.r * 0.75;   // 329.87
  function classicTicks() {
    let out = '';
    for (let i = 0; i <= 27; i++) {
      const a = (135 + (i / 27) * 270) * Math.PI / 180;
      const major = i % 9 === 0;
      const r1 = major ? 54 : 58, r2 = 62;
      out += '<line class="sp-tick' + (major ? ' M' : '') + '" x1="' + (ARC.cx + r1 * Math.cos(a)).toFixed(1) +
        '" y1="' + (ARC.cy + r1 * Math.sin(a)).toFixed(1) + '" x2="' + (ARC.cx + r2 * Math.cos(a)).toFixed(1) +
        '" y2="' + (ARC.cy + r2 * Math.sin(a)).toFixed(1) + '"/>';
    }
    return out;
  }

  APX.widgets.speedo = {
    id: 'speedo',
    meta: { lkey: 'el_speedo', icon: 'speedo' },
    lastType: 'car',
    last: null,
    inVehicle: false,

    ensure(host) {
      if (!this.el) {
        this.el = document.createElement('div');
        this.el.className = 'widget';
        this.el.dataset.id = 'speedo';
        host.appendChild(this.el);
      }
      return this.el;
    },
    render(host) {
      const w = Store().get('widgets.speedo');
      const el = this.ensure(host);
      el.classList.toggle('off', !w.on);
      APX.theme.applyWidgetAccent(el, w.accent, Store().get('theme.glow'));
      el.dataset.arch = effArch(w, this.lastType);
      this.build(el, w);
      APX.place(el, w);
    },
    reposition() {
      const w = Store().get('widgets.speedo');
      if (this.el) APX.place(this.el, w);
    },

    build(el, w) {
      const f = features(this.lastType, w.opts);
      el.innerHTML = '';
      const arch = effArch(w, this.lastType);
      el.dataset.arch = arch;
      let html = '';

      if (arch === 'classic') {
        html =
          '<div class="sp sp-classic">' +
          '<svg viewBox="0 0 170 170">' +
          '<path class="sp-carc-track" d="M 35.5 134.5 A 70 70 0 1 1 134.5 134.5"/>' +
          '<path class="sp-carc-fill" d="M 35.5 134.5 A 70 70 0 1 1 134.5 134.5" style="stroke-dasharray:' + ARC_LEN.toFixed(1) + ';stroke-dashoffset:' + ARC_LEN.toFixed(1) + '"/>' +
          classicTicks() +
          '</svg>' +
          '<div class="sp-classic-c">' +
          '<b class="sp-speed mono">0</b>' +
          '<span class="sp-unit mono">KMH</span>' +
          '</div>' +
          '<div class="sp-classic-foot">' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') +
          '</div>' +
          extraBlock(f) + microBars(f) + statusRow(f) +
          '</div>';
      } else if (arch === 'needle') {
        html =
          '<div class="sp sp-classic sp-needle">' +
          '<svg viewBox="0 0 170 170">' +
          '<path class="sp-carc-track" d="M 35.5 134.5 A 70 70 0 1 1 134.5 134.5"/>' +
          classicTicks() +
          '<g class="sp-ndl"><line x1="85" y1="85" x2="85" y2="30"/><circle cx="85" cy="85" r="5"/></g>' +
          '</svg>' +
          '<div class="sp-needle-c">' +
          '<b class="sp-speed mono">0</b>' +
          '<span class="sp-unit mono">KMH</span>' +
          '</div>' +
          '<div class="sp-classic-foot">' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') +
          '</div>' +
          extraBlock(f) + microBars(f) + statusRow(f) +
          '</div>';
      } else if (arch === 'race') {
        html =
          '<div class="sp sp-race">' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') +
          '<div class="sp-race-mid">' +
          (f.rpm ? '<div class="sp-race-rpm"><i class="sp-rpmfill"></i></div>' : '') +
          '<div class="sp-race-row">' + microBars(f) + statusRow(f) + '</div>' +
          '</div>' +
          '<span class="sp-main"><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></span>' +
          extraBlock(f) +
          '</div>';
      } else if (arch === 'marine') {
        let bezelTicks = '';
        for (let i = 0; i < 8; i++) {
          const a = (i * 45) * Math.PI / 180;
          bezelTicks += '<line class="sp-mar-tick' + (i === 0 ? ' N' : '') + '" x1="' + (27 + 20 * Math.sin(a)).toFixed(1) +
            '" y1="' + (27 - 20 * Math.cos(a)).toFixed(1) + '" x2="' + (27 + 24 * Math.sin(a)).toFixed(1) +
            '" y2="' + (27 - 24 * Math.cos(a)).toFixed(1) + '"/>';
        }
        html =
          '<div class="sp sp-marine">' +
          '<div class="sp-mar-main">' +
          '<div class="sp-speedcol"><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></div>' +
          '<div class="sp-mar-comp"><svg viewBox="0 0 54 54">' +
          '<circle class="sp-mar-bezel" cx="27" cy="27" r="24"/>' + bezelTicks +
          '<g class="sp-mar-needle"><path d="M 27 9 L 31 29 L 27 25.5 L 23 29 Z"/></g>' +
          '</svg><b class="sp-hdg mono">000</b></div>' +
          '</div>' +
          (f.rpm ? '<div class="sp-throttle"><i class="sp-rpmfill"></i></div>' : '') +
          microBars(f) + statusRow(f) +
          '</div>';
      } else if (arch === 'avionics') {
        html =
          '<div class="sp sp-avio">' +
          (f.rpm ? '<div class="sp-rpmbar"><i class="sp-rpmfill"></i></div>' : '') +
          '<div class="sp-avio-main">' +
          '<div class="sp-speedcol"><span class="sp-x-l">SPD</span><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></div>' +
          '<div class="sp-avio-alt"><span class="sp-x-l">' + L('w_alt', 'ALT') + '</span>' +
          '<div class="sp-alt-track"><i class="sp-alt-fill"></i></div><b class="sp-alt mono">0</b></div>' +
          '<div class="sp-avio-side"><span class="sp-x-l">' + L('w_hdg', 'HDG') + '</span><b class="sp-hdg mono">000</b>' +
          '<span class="sp-stall">' + L('w_stall', 'STALL') + '</span></div>' +
          '</div>' +
          statusRow(f) +
          '</div>';
      } else if (arch === 'cycle') {
        const CC = (2 * Math.PI * 20).toFixed(1);
        html =
          '<div class="sp sp-cycle">' +
          '<div class="sp-speedcol"><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></div>' +
          '<div class="sp-cycle-side">' +
          '<div class="sp-cyc-ring"><svg viewBox="0 0 48 48">' +
          '<circle class="sp-cyc-track" cx="24" cy="24" r="20"/>' +
          '<circle class="sp-cyc-fill" cx="24" cy="24" r="20" style="stroke-dasharray:' + CC + ';stroke-dashoffset:' + CC + '"/>' +
          '</svg><b class="sp-cad mono">0</b></div>' +
          '<div class="sp-extra mono"><span class="sp-x-ic">' + icon('heartbeat') + '</span><b class="sp-bpm">72</b>' +
          '<span class="sp-x-l">' + L('w_bpm', 'BPM') + '</span></div>' +
          '</div>' +
          '</div>';
      } else if (arch === 'fitness') {
        html =
          '<div class="sp sp-fitness naked">' +
          '<div class="sp-fit-main"><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></div>' +
          '<div class="sp-fit-rows">' +
          '<div class="sp-fit-row"><span class="sp-x-l">CAD</span><span class="sp-fit-track"><i class="sp-cadfill"></i></span><b class="sp-cad mono">0</b></div>' +
          '<div class="sp-fit-row"><span class="sp-x-ic">' + icon('heartbeat') + '</span><span class="sp-fit-track hr"><i class="sp-bpmfill"></i></span><b class="sp-bpm mono">72</b></div>' +
          '</div>' +
          '</div>';
      } else if (arch === 'bikebar') {
        html =
          '<div class="sp sp-bikebar">' +
          '<span class="sp-main"><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></span>' +
          '<span class="sp-rpmline"><i></i></span>' +
          '<span class="sp-x-ic">' + icon('heartbeat') + '</span><b class="sp-bpm mono">72</b>' +
          '</div>';
      } else if (arch === 'helm') {
        let helmTicks = '';
        for (let i = 0; i < 16; i++) {
          const a = (i * 22.5) * Math.PI / 180;
          helmTicks += '<line class="sp-helm-tick' + (i % 4 === 0 ? ' M' : '') + '" x1="' + (75 + 63 * Math.sin(a)).toFixed(1) +
            '" y1="' + (75 - 63 * Math.cos(a)).toFixed(1) + '" x2="' + (75 + 69 * Math.sin(a)).toFixed(1) +
            '" y2="' + (75 - 69 * Math.cos(a)).toFixed(1) + '"/>';
        }
        const HC = (2 * Math.PI * 55).toFixed(1);
        html =
          '<div class="sp sp-helm">' +
          '<svg viewBox="0 0 150 150">' +
          '<circle class="sp-helm-bezel" cx="75" cy="75" r="72"/>' + helmTicks +
          '<circle class="sp-helm-track" cx="75" cy="75" r="55"/>' +
          '<circle class="sp-helm-fill" cx="75" cy="75" r="55" style="stroke-dasharray:' + HC + ';stroke-dashoffset:' + HC + '"/>' +
          '</svg>' +
          '<div class="sp-helm-c">' +
          '<b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span>' +
          '<b class="sp-hdg mono">000</b>' +
          '</div>' +
          microBars(f) + statusRow(f) +
          '</div>';
      } else if (arch === 'regatta') {
        html =
          '<div class="sp sp-regatta naked">' +
          '<div class="sp-main"><b class="sp-speed mono">0</b>' +
          '<span class="sp-side"><span class="sp-unit mono">KMH</span></span></div>' +
          (f.rpm ? '<div class="sp-rpmline"><i></i></div>' : '') +
          extraBlock(f) +
          '</div>';
      } else if (arch === 'jethud') {
        html =
          '<div class="sp sp-jet naked">' +
          '<div class="sp-jet-row">' +
          '<span class="sp-jet-box"><span class="sp-x-l">SPD</span><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></span>' +
          '<span class="sp-jet-fpm"><svg viewBox="0 0 44 20"><circle cx="22" cy="10" r="4"/><path d="M 2 10 H 14 M 30 10 H 42 M 22 2 V 6"/></svg></span>' +
          '<span class="sp-jet-box"><span class="sp-x-l">' + L('w_alt', 'ALT') + '</span><b class="sp-alt mono">0</b></span>' +
          '</div>' +
          '<div class="sp-jet-hdg"><b class="sp-hdg mono">000</b><span class="sp-stall">' + L('w_stall', 'STALL') + '</span></div>' +
          '</div>';
      } else if (arch === 'cockpit') {
        html =
          '<div class="sp sp-classic sp-cockpit">' +
          '<svg viewBox="0 0 170 170">' +
          '<path class="sp-carc-track" d="M 35.5 134.5 A 70 70 0 1 1 134.5 134.5"/>' +
          '<path class="sp-carc-fill" d="M 35.5 134.5 A 70 70 0 1 1 134.5 134.5" style="stroke-dasharray:' + ARC_LEN.toFixed(1) + ';stroke-dashoffset:' + ARC_LEN.toFixed(1) + '"/>' +
          classicTicks() +
          '</svg>' +
          '<div class="sp-classic-c">' +
          '<b class="sp-speed mono">0</b>' +
          '<span class="sp-unit mono">KMH</span>' +
          '</div>' +
          '<div class="sp-cockpit-alt">' +
          '<span class="sp-x-l">' + L('w_alt', 'ALT') + '</span>' +
          '<div class="sp-alt-track"><i class="sp-alt-fill"></i></div>' +
          '<b class="sp-alt mono">0</b>' +
          '<b class="sp-hdg mono">000</b>' +
          '<span class="sp-stall">' + L('w_stall', 'STALL') + '</span>' +
          '</div>' +
          statusRow(f) +
          '</div>';
      } else if (arch === 'loco') {
        html =
          '<div class="sp sp-loco">' +
          '<div class="sp-loco-panel"><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></div>' +
          (f.rpm ? '<div class="sp-throttle"><i class="sp-rpmfill"></i></div>' : '') +
          (f.engine ? microBars({ fuel: false, engine: true }) : '') +
          statusRow(f) +
          '</div>';
      } else if (arch === 'ring') {
        const R = 64, C = (2 * Math.PI * R);
        html =
          '<div class="sp sp-ring">' +
          '<svg viewBox="0 0 150 150">' +
          '<circle class="sp-ring-track" cx="75" cy="75" r="' + R + '"/>' +
          '<circle class="sp-ring-fill" cx="75" cy="75" r="' + R + '" style="stroke-dasharray:' + C.toFixed(1) + '"/>' +
          '</svg>' +
          '<div class="sp-ring-c">' +
          '<b class="sp-speed mono">0</b>' +
          '<span class="sp-unit mono">KMH</span>' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') +
          '</div>' +
          extraBlock(f) + microBars(f) + statusRow(f) +
          '</div>';
      } else if (arch === 'arc') {
        html =
          '<div class="sp sp-arc">' +
          '<svg viewBox="0 0 220 120">' +
          '<path class="sp-arc-track" d="M 20 110 A 90 90 0 1 1 200 110"/>' +
          '<path class="sp-arc-fill" d="M 20 110 A 90 90 0 1 1 200 110"/>' +
          '</svg>' +
          '<div class="sp-arc-c">' +
          '<b class="sp-speed mono">0</b>' +
          '<span class="sp-unit mono">KMH</span>' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') +
          '</div>' +
          extraBlock(f) + microBars(f) + statusRow(f) +
          '</div>';
      } else if (arch === 'digits') {
        html =
          '<div class="sp sp-digits naked">' +
          '<div class="sp-main"><b class="sp-speed mono">0</b>' +
          '<span class="sp-side"><span class="sp-unit mono">KMH</span>' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') + '</span></div>' +
          (f.rpm ? '<div class="sp-rpmline"><i></i></div>' : '') +
          extraBlock(f) +
          '<div class="sp-underrow">' + (f.fuel ? '<div class="sp-mb sp-fuel"><span class="sp-mb-ic">' + icon('fuel') + '</span><span class="sp-mb-track"><i></i></span></div>' : '') +
          statusRow(f) + '</div>' +
          '</div>';
      } else if (arch === 'slim') {
        html =
          '<div class="sp sp-slim">' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') +
          '<span class="sp-main"><b class="sp-speed mono">0</b><span class="sp-unit mono">KMH</span></span>' +
          (f.rpm ? '<span class="sp-rpmline"><i></i></span>' : '') +
          microBars(f) + extraBlock(f) + statusRow(f) +
          '</div>';
      } else { // apex signature card
        html =
          '<div class="sp sp-apex">' +
          (f.rpm ? '<div class="sp-rpmbar"><i class="sp-rpmfill"></i><i class="sp-redline"></i></div>' : '') +
          (f.extra === 'bike' ? '<div class="sp-rpmbar sp-cad"><i class="sp-rpmfill"></i></div>' : '') +
          '<div class="sp-main">' +
          '<div class="sp-speedcol"><b class="sp-speed mono">0</b>' +
          '<div class="sp-unitrow"><span class="sp-unit mono">KMH</span></div></div>' +
          '<div class="sp-sidecol">' +
          (f.gear ? '<span class="sp-gear mono">N</span>' : '') +
          microBars(f) +
          '</div></div>' +
          extraBlock(f) +
          statusRow(f) +
          '<i class="sp-seam"></i>' +
          '</div>';
      }
      el.innerHTML = html;
      this.refs = {
        root: el.firstChild,
        speed: el.querySelector('.sp-speed'),
        unit: el.querySelector('.sp-unit'),
        gear: el.querySelector('.sp-gear'),
        rpmFill: el.querySelector('.sp-rpmfill') || el.querySelector('.sp-rpmline i'),
        ringFill: el.querySelector('.sp-ring-fill'),
        arcFill: el.querySelector('.sp-arc-fill'),
        carcFill: el.querySelector('.sp-carc-fill'),
        needle: el.querySelector('.sp-ndl'),
        marNeedle: el.querySelector('.sp-mar-needle'),
        altFill: el.querySelector('.sp-alt-fill'),
        cycFill: el.querySelector('.sp-cyc-fill'),
        cad: el.querySelector('.sp-cad'),
        helmFill: el.querySelector('.sp-helm-fill'),
        cadFill: el.querySelector('.sp-cadfill'),
        bpmFill: el.querySelector('.sp-bpmfill'),
        fuel: el.querySelector('.sp-fuel .sp-mb-track i'),
        eng: el.querySelector('.sp-eng .sp-mb-track i'),
        belt: el.querySelector('.sp-belt'),
        lights: el.querySelector('.sp-lights'),
        indL: el.querySelector('.sp-indL'),
        indR: el.querySelector('.sp-indR'),
        cruise: el.querySelector('.sp-cruise'),
        limit: el.querySelectorAll('.sp-limit'),
        alt: el.querySelector('.sp-alt'),
        hdg: el.querySelector('.sp-hdg'),
        stall: el.querySelector('.sp-stall'),
        bpm: el.querySelector('.sp-bpm'),
      };
      if (this.refs.arcFill) {
        const len = this.refs.arcFill.getTotalLength ? this.refs.arcFill.getTotalLength() : 440;
        this.refs.arcLen = len;
        this.refs.arcFill.style.strokeDasharray = len.toFixed(1);
        this.refs.arcFill.style.strokeDashoffset = len.toFixed(1);
      }
      this.syncVisible();
      if (this.last) this.update(this.last);
      else if (APX.runtime.editMode) {
        this.preview();
      }
    },

    preview() {
      // creator sample — shown only while editing, never stored as real data
      const sample = { type: this.lastType === 'car' ? 'car' : this.lastType, speed: 29.7, rpm: 0.55, fuel: 64, engine: 92, gear: '3', seatbelt: true, indicators: {}, lightsOn: true, cadence: 88, bpm: 128, altitude: 320, agl: 240, heading: 72 };
      const keep = this.last;
      this.update(sample);
      this.last = keep;
    },

    syncVisible() {
      // VBRP: fade in/out ('vs' then display:none) instead of popping
      if (this.el && APX.vis && APX.vis.softHide && !APX.runtime.showcaseOpen) {
        APX.vis.softHide(this.el, !(this.inVehicle || APX.runtime.editMode), 'sp-hidden');
      } else if (this.el) this.el.classList.toggle('sp-hidden', !(this.inVehicle || APX.runtime.editMode));
    },

    update(d, real) {
      const w = Store().get('widgets.speedo');
      if (!w || !this.refs || !this.refs.root) return;
      if (real) this.inVehicle = true;
      if (d.type && d.type !== this.lastType) {
        this.lastType = d.type;
        this.build(this.el, w);
      }
      this.last = real ? d : this.last;
      this.syncVisible();

      const unit = Store().get('general.speedUnit') || 'kmh';
      const spd = Math.round((d.speed || 0) * (unit === 'mph' ? 2.236936 : 3.6));
      if (this.refs.speed) this.refs.speed.textContent = spd;
      if (this.refs.unit) this.refs.unit.textContent = unit.toUpperCase();
      if (this.refs.gear) this.refs.gear.textContent = d.gear || 'N';

      let rpm = Math.max(0, Math.min(1, d.rpm || 0));
      if (this.lastType === 'bicycle') rpm = Math.max(0, Math.min(1, (d.cadence || 0) / 140));
      if (this.refs.rpmFill) this.refs.rpmFill.style.transform = 'scaleX(' + rpm.toFixed(3) + ')';
      if (this.refs.ringFill) {
        const C = 2 * Math.PI * 64;
        this.refs.ringFill.style.strokeDashoffset = (C * (1 - rpm * 0.999)).toFixed(1);
      }
      if (this.refs.arcFill && this.refs.arcLen) {
        this.refs.arcFill.style.strokeDashoffset = (this.refs.arcLen * (1 - rpm)).toFixed(1);
      }
      if (this.refs.carcFill) {
        this.refs.carcFill.style.strokeDashoffset = (ARC_LEN * (1 - rpm)).toFixed(1);
      }
      if (this.refs.needle) {
        this.refs.needle.style.transform = 'rotate(' + (-135 + rpm * 270).toFixed(1) + 'deg)';
      }
      if (this.refs.marNeedle) {
        this.refs.marNeedle.style.transform = 'rotate(' + (d.heading || 0) + 'deg)';
      }
      if (this.refs.altFill) {
        const alt = d.agl != null ? d.agl : (d.altitude || 0);
        this.refs.altFill.style.height = Math.min(100, (alt / 400) * 100).toFixed(1) + '%';
      }
      if (this.refs.cycFill) {
        const CC = 2 * Math.PI * 20;
        this.refs.cycFill.style.strokeDashoffset = (CC * (1 - rpm)).toFixed(1);
      }
      if (this.refs.cad) this.refs.cad.textContent = d.cadence || 0;
      if (this.refs.helmFill) {
        const HC = 2 * Math.PI * 55;
        this.refs.helmFill.style.strokeDashoffset = (HC * (1 - rpm * 0.999)).toFixed(1);
      }
      if (this.refs.cadFill) this.refs.cadFill.style.transform = 'scaleX(' + rpm.toFixed(3) + ')';
      if (this.refs.bpmFill) {
        const hb = Math.max(0, Math.min(1, ((d.bpm || 72) - 60) / 140));
        this.refs.bpmFill.style.transform = 'scaleX(' + hb.toFixed(3) + ')';
      }
      this.refs.root.classList.toggle('redline', rpm > 0.92);

      if (this.refs.fuel) {
        const fl = Math.max(0, Math.min(100, d.fuel || 0));
        this.refs.fuel.style.transform = 'scaleX(' + (fl / 100).toFixed(3) + ')';
        this.refs.fuel.parentNode.parentNode.classList.toggle('lowres', fl < 15);
      }
      if (this.refs.eng) {
        const eh = Math.max(0, Math.min(100, d.engine || 0));
        this.refs.eng.style.transform = 'scaleX(' + (eh / 100).toFixed(3) + ')';
        this.refs.eng.parentNode.parentNode.classList.toggle('lowres', eh < 30);
      }

      if (this.refs.belt) this.refs.belt.classList.toggle('alert', !d.seatbelt);
      if (this.refs.lights) {
        this.refs.lights.classList.toggle('on', !!d.lightsOn || !!d.highbeams);
        this.refs.lights.classList.toggle('high', !!d.highbeams);
      }
      // road-only concepts: speed limits, indicators and cruise mean nothing
      // in a plane, boat, bicycle or train
      const road = classOf(this.lastType) === 'car';
      const ind = d.indicators || {};
      if (this.refs.indL) {
        this.refs.indL.classList.toggle('gone', !road);
        this.refs.indL.classList.toggle('blink', road && !!(ind.left || ind.hazard));
      }
      if (this.refs.indR) {
        this.refs.indR.classList.toggle('gone', !road);
        this.refs.indR.classList.toggle('blink', road && !!(ind.right || ind.hazard));
      }
      if (this.refs.cruise) {
        this.refs.cruise.classList.toggle('gone', !road);
        this.refs.cruise.classList.toggle('on', road && !!d.cruise);
      }

      const limit = road ? (APX.speedLimit || 0) : 0;
      const over = limit > 0 && spd > limit;
      this.refs.limit.forEach((n) => {
        n.classList.toggle('gone', !(limit > 0));
        n.classList.toggle('over', over && w.opts.limitFlash !== false);
        const b = n.querySelector('b');
        if (b) b.textContent = limit;
      });

      if (this.refs.alt) this.refs.alt.textContent = d.agl != null ? d.agl : (d.altitude || 0);
      if (this.refs.hdg) this.refs.hdg.textContent = String(d.heading || 0).padStart(3, '0');
      if (this.refs.stall) this.refs.stall.classList.toggle('on', !!d.stall);
      if (this.refs.bpm) this.refs.bpm.textContent = d.bpm || 72;
    },

    vehicleOff() {
      this.inVehicle = false;
      this.last = null;
      this.syncVisible();
    },
  };
})();

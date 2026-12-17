// APEX HUD — creator state: defaults, presets, persistence, undo/redo.
(function () {
  window.APX = window.APX || {};

  // VBRP: REV 9 = per-widget visibility mode (`visibility`), per-vital modes
  // (`status.itemVis`/`autoAt`), `general.visHold`, and the "Vice Beach" default
  // look. Saves from REV < 9 are migrated to keep behaving exactly as before
  // (everything 'always'), see migrateVis().
  const REV = 9;

  const DEFAULT = {
    rev: REV,
    preset: 'vice',   // VBRP: was 'apex'
    // VBRP: Vice Beach look — pink accent, dark violet-tinted canvas, restrained glow
    theme: { accent: '#ff4f9e', canvas: '#0B0A12', glow: 0.5, radius: 0.9, opacity: 0.9, animations: true },
    general: {
      // VBRP: mph + 'circlemap' (round minimap) by default; visHold = seconds a
      // "when needed" widget stays after what revealed it
      speedUnit: 'mph', performanceMode: 'balanced',
      minimapStyle: 'circlemap', showMinimapOnFoot: true, showNorthBlip: true,
      compassFollowsCamera: true, ultrawide: false, clock24: true,
      seatbeltSound: true, seatbeltWarning: true, indicatorTicks: true,
      visHold: 5,
    },
    // VBRP: every widget has `visibility: 'always' | 'auto'` next to `on`.
    //   Always      = on + visibility 'always'
    //   When needed = on + visibility 'auto'   (rules live in js/vbrp.js)
    //   Hidden      = on:false
    // Positions are design px at 1080p (16:9 -> identical at 1440p).
    widgets: {
      status: {
        on: true, visibility: 'always', pos: { ax: 0, ay: 1, dx: 300, dy: 26 }, scale: 1, opacity: 1,
        archetype: 'pills', accent: null,
        opts: { direction: 'row', values: true, labels: false },
        colors: {
          health: '#ff6b81', armour: '#2fd8ee', hunger: '#ffb454', thirst: '#5ab8ff',
          stamina: '#53e0a6', oxygen: '#9be7ff', stress: '#b58cff',
        },
        thresholds: { health: 100, armour: 100, hunger: 100, thirst: 100, stamina: 100, oxygen: 100, stress: 100 },
        // per vital: 'always' | 'auto' | 'off'. Auto = shown while the value is
        // past autoAt (<= for most, >= for stress; 0 = no threshold) or for
        // `general.visHold` seconds after it changed noticeably.
        itemVis: { health: 'always', armour: 'always', hunger: 'auto', thirst: 'auto', stamina: 'auto', oxygen: 'auto', stress: 'auto' },
        autoAt: { health: 60, armour: 0, hunger: 50, thirst: 50, stamina: 40, oxygen: 100, stress: 50 },
      },
      minimap: {
        on: true, visibility: 'always', pos: { ax: 0, ay: 1, dx: 22, dy: 22 }, scale: 1, opacity: 1,
        archetype: 'seam', accent: null,
        // radar fine-tune is PER STYLE — square and round never share trims
        opts: { sq: { ox: 0, oy: 0, rw: 0, rh: 0 }, rd: { ox: 0, oy: 0, rw: 0, rh: 0 } },
      },
      compass: {
        on: true, visibility: 'auto', pos: { ax: 0.5, ay: 0, dx: 0, dy: 16 }, scale: 1, opacity: 1,
        archetype: 'tape', accent: null, opts: { degrees: true, street: false, width: 380 },
      },
      location: { on: true, visibility: 'auto', pos: { ax: 0.5, ay: 0, dx: 0, dy: 62 }, scale: 1, opacity: 1, archetype: 'split', accent: null, opts: { zone: true } },
      clock: { on: true, visibility: 'auto', pos: { ax: 0, ay: 0, dx: 22, dy: 18 }, scale: 1, opacity: 1, archetype: 'chip', accent: null, opts: {} },
      identity: {
        on: true, visibility: 'auto', pos: { ax: 1, ay: 0, dx: 22, dy: 18 }, scale: 1, opacity: 1,
        archetype: 'card', accent: null,
        opts: { avatar: true, id: true, job: true, cash: true, bank: true },
      },
      voice: { on: true, visibility: 'auto', pos: { ax: 0, ay: 1, dx: 300, dy: 72 }, scale: 1, opacity: 1, archetype: 'pill', accent: null, opts: { radio: true } },
      weapon: { on: true, visibility: 'auto', pos: { ax: 0.5, ay: 1, dx: 0, dy: 80 }, scale: 1, opacity: 1, archetype: 'chip', accent: null, opts: {} },
      speedo: {
        on: true, visibility: 'always', pos: { ax: 1, ay: 1, dx: 22, dy: 18 }, scale: 1, opacity: 1,
        archetype: 'classic', accent: null,
        // each vehicle class gets its own class-appropriate gauge
        archBicycle: 'cycle', archBoat: 'marine', archAir: 'avionics', archTrain: 'loco',
        opts: { gear: true, fuel: true, engine: true, belt: true, rpm: true, limitFlash: true },
      },
      // off by default: the speedo already carries its own limit chip
      speedlimit: { on: false, visibility: 'always', pos: { ax: 1, ay: 1, dx: 232, dy: 24 }, scale: 1, opacity: 1, archetype: 'us', accent: null, opts: {} },
      logo: { on: false, visibility: 'always', pos: { ax: 0, ay: 0, dx: 19, dy: 58 }, scale: 1, opacity: 0.9, archetype: 'plain', accent: null, opts: {} },
    },
  };

  // VBRP: the original Apex defaults, kept so the legacy built-in presets
  // (Apex, Volt, Ghost, Ember, Pulse, Emerald) still produce exactly what they
  // did before the default changed. Applied underneath each legacy preset patch.
  const LEGACY_BASE = {
    theme: { accent: '#1F5EFF', canvas: '#0A0A0B', glow: 1, radius: 1, opacity: 0.94, animations: true },
    'general.speedUnit': 'kmh',
    'general.minimapStyle': 'squaremap',
    'widgets.status.pos': { ax: 0, ay: 1, dx: 19, dy: 8 },
    'widgets.status.colors': {
      health: '#E5564B', armour: '#5C7AFF', hunger: '#E5A93C', thirst: '#38BDF8',
      stamina: '#34C77B', oxygen: '#22D3EE', stress: '#C084FC',
    },
    'widgets.minimap.pos': { ax: 0, ay: 1, dx: 19, dy: 50 },
    'widgets.compass.pos': { ax: 0.5, ay: 0, dx: 0, dy: 14 },
    'widgets.location.pos': { ax: 0, ay: 1, dx: 19, dy: 214 },
    'widgets.location.archetype': 'card',
    'widgets.clock.pos': { ax: 0, ay: 0, dx: 19, dy: 14 },
    'widgets.identity.pos': { ax: 1, ay: 0, dx: 16, dy: 60 },
    'widgets.identity.archetype': 'stack',
    'widgets.voice.pos': { ax: 1, ay: 0, dx: 16, dy: 14 },
    'widgets.weapon.pos': { ax: 1, ay: 1, dx: 16, dy: 272 },
    'widgets.speedo.pos': { ax: 1, ay: 1, dx: 16, dy: 14 },
    'widgets.speedlimit.on': false,
    'widgets.speedlimit.pos': { ax: 1, ay: 1, dx: 320, dy: 20 },
    'widgets.speedlimit.archetype': 'eu',
  };

  // Built-in presets: each patches the defaults into a distinct product.
  const PRESETS = [
    // VBRP: Vice Beach is the DEFAULT state itself, so its patch is empty.
    { id: 'vice', label: 'Vice Beach', accent: '#ff4f9e', patch: {}, vice: true },
    {
      id: 'apex', label: 'Apex', accent: '#1F5EFF',
      patch: {},
    },
    {
      id: 'volt', label: 'Volt', accent: '#C8FF00',
      patch: {
        theme: { accent: '#C8FF00', canvas: '#0C0E08', glow: 1.1, radius: 0.7, opacity: 0.95 },
        'widgets.status.archetype': 'bars',
        'widgets.status.accent': '#C8FF00',
        'widgets.speedo.archetype': 'ring',
        'widgets.location.archetype': 'inline',
        'widgets.identity.archetype': 'dock',
      },
    },
    {
      id: 'ghost', label: 'Ghost', accent: '#F4F4F5',
      patch: {
        theme: { accent: '#F4F4F5', canvas: '#0A0A0B', glow: 0, radius: 1.3, opacity: 0.8 },
        'widgets.status.archetype': 'glyphs',
        'widgets.status.accent': '#F4F4F5',
        'widgets.speedo.archetype': 'digits',
        'widgets.location.archetype': 'inline',
        'widgets.compass.archetype': 'chip',
        'widgets.weapon.archetype': 'minimal',
        'widgets.minimap.archetype': 'none',
      },
    },
    {
      id: 'ember', label: 'Ember', accent: '#FF6B35',
      patch: {
        theme: { accent: '#FF6B35', canvas: '#120D0A', glow: 1.15, radius: 1, opacity: 0.93 },
        'widgets.status.archetype': 'orbs',
        'widgets.speedo.archetype': 'arc',
        'widgets.minimap.archetype': 'hairline',
      },
    },
    {
      id: 'pulse', label: 'Pulse', accent: '#C084FC',
      patch: {
        theme: { accent: '#C084FC', canvas: '#0D0A14', glow: 1.4, radius: 1.15, opacity: 0.92 },
        'widgets.status.archetype': 'orbs',
        'widgets.status.accent': '#C084FC',
        'widgets.speedo.archetype': 'ring',
        'widgets.compass.archetype': 'rose',
        'widgets.identity.archetype': 'card',
      },
    },
    {
      id: 'emerald', label: 'Emerald', accent: '#2BD576',
      patch: {
        theme: { accent: '#2BD576', canvas: '#0A100C', glow: 0.9, radius: 0.9, opacity: 0.94 },
        'widgets.status.archetype': 'tiles',
        'widgets.speedo.archetype': 'apex',
        'widgets.minimap.archetype': 'corners',
        'widgets.location.archetype': 'split',
      },
    },
  ];

  // Layout presets: swap every widget's MODEL only — theme, colors and
  // positions are left exactly as the player has them. Every preset also
  // restores widget visibility so switching never leaves pieces hidden.
  const MODEL_PRESETS = [
    // VBRP: the models of the Vice Beach default look
    { id: 'mVice', label: 'Vice Beach', desc: 'Pills · Classic · Split', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'pills', 'widgets.speedo.archetype': 'classic',
      'widgets.speedo.archBicycle': 'cycle', 'widgets.speedo.archBoat': 'marine',
      'widgets.speedo.archAir': 'avionics', 'widgets.speedo.archTrain': 'loco',
      'widgets.compass.archetype': 'tape', 'widgets.location.archetype': 'split',
      'widgets.clock.archetype': 'chip', 'widgets.identity.archetype': 'card',
      'widgets.voice.archetype': 'pill', 'widgets.weapon.archetype': 'chip',
      'widgets.minimap.archetype': 'seam',
      'widgets.status.opts.bg': true, 'widgets.compass.opts.bg': true,
      'widgets.location.opts.bg': true, 'widgets.clock.opts.bg': true,
      'widgets.identity.opts.bg': true, 'widgets.voice.opts.bg': true, 'widgets.weapon.opts.bg': true,
    } },
    { id: 'mApex', label: 'Apex', desc: 'Pills · Classic · Tape', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'pills', 'widgets.speedo.archetype': 'classic',
      'widgets.speedo.archBicycle': 'cycle', 'widgets.speedo.archBoat': 'marine',
      'widgets.speedo.archAir': 'avionics', 'widgets.speedo.archTrain': 'slim',
      'widgets.compass.archetype': 'tape', 'widgets.location.archetype': 'card',
      'widgets.clock.archetype': 'chip', 'widgets.identity.archetype': 'stack',
      'widgets.voice.archetype': 'pill', 'widgets.weapon.archetype': 'chip',
      'widgets.minimap.archetype': 'seam',
      'widgets.status.opts.bg': true, 'widgets.compass.opts.bg': true,
      'widgets.location.opts.bg': true, 'widgets.clock.opts.bg': true,
      'widgets.identity.opts.bg': true, 'widgets.voice.opts.bg': true, 'widgets.weapon.opts.bg': true,
    } },
    { id: 'mMinimal', label: 'Minimal', desc: 'Glyphs · Digits · sem fundos', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'glyphs', 'widgets.speedo.archetype': 'digits',
      'widgets.speedo.archBicycle': 'digits', 'widgets.speedo.archBoat': 'digits',
      'widgets.speedo.archAir': 'digits', 'widgets.speedo.archTrain': 'digits',
      'widgets.compass.archetype': 'chip', 'widgets.location.archetype': 'inline',
      'widgets.clock.archetype': 'mono', 'widgets.identity.archetype': 'strip',
      'widgets.voice.archetype': 'dot', 'widgets.weapon.archetype': 'minimal',
      'widgets.minimap.archetype': 'none',
      'widgets.status.opts.bg': false, 'widgets.compass.opts.bg': false,
      'widgets.location.opts.bg': false, 'widgets.clock.opts.bg': false,
      'widgets.identity.opts.bg': false, 'widgets.voice.opts.bg': false, 'widgets.weapon.opts.bg': false,
    } },
    { id: 'mRacing', label: 'Racing', desc: 'Segments · Race gauge · Glow', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'segments', 'widgets.speedo.archetype': 'race',
      'widgets.speedo.archBicycle': 'digits', 'widgets.speedo.archBoat': 'slim',
      'widgets.speedo.archAir': 'needle', 'widgets.speedo.archTrain': 'slim',
      'widgets.compass.archetype': 'strip', 'widgets.location.archetype': 'stacked',
      'widgets.clock.archetype': 'block', 'widgets.identity.archetype': 'dock',
      'widgets.voice.archetype': 'bars', 'widgets.weapon.archetype': 'slot',
      'widgets.minimap.archetype': 'glow',
      'widgets.status.opts.bg': true, 'widgets.compass.opts.bg': true,
      'widgets.location.opts.bg': true, 'widgets.clock.opts.bg': true,
      'widgets.identity.opts.bg': true, 'widgets.voice.opts.bg': true, 'widgets.weapon.opts.bg': true,
    } },
    { id: 'mAnalog', label: 'Analog', desc: 'Orbs · Needle · Rose', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'orbs', 'widgets.speedo.archetype': 'needle',
      'widgets.speedo.archBicycle': 'digits', 'widgets.speedo.archBoat': 'classic',
      'widgets.speedo.archAir': 'needle', 'widgets.speedo.archTrain': 'classic',
      'widgets.compass.archetype': 'rose', 'widgets.location.archetype': 'card',
      'widgets.clock.archetype': 'block', 'widgets.identity.archetype': 'card',
      'widgets.voice.archetype': 'orb', 'widgets.weapon.archetype': 'card',
      'widgets.minimap.archetype': 'hairline',
      'widgets.status.opts.bg': true, 'widgets.compass.opts.bg': true,
      'widgets.location.opts.bg': true, 'widgets.clock.opts.bg': true,
      'widgets.identity.opts.bg': true, 'widgets.voice.opts.bg': true, 'widgets.weapon.opts.bg': true,
    } },
    { id: 'mTactical', label: 'Tactical', desc: 'Dots · Slim · Degrees', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'dots', 'widgets.speedo.archetype': 'slim',
      'widgets.speedo.archBicycle': 'digits', 'widgets.speedo.archBoat': 'slim',
      'widgets.speedo.archAir': 'digits', 'widgets.speedo.archTrain': 'slim',
      'widgets.compass.archetype': 'degrees', 'widgets.location.archetype': 'split',
      'widgets.clock.archetype': 'chip', 'widgets.identity.archetype': 'dock',
      'widgets.voice.archetype': 'bars', 'widgets.weapon.archetype': 'slot',
      'widgets.minimap.archetype': 'corners',
      'widgets.status.opts.bg': false, 'widgets.compass.opts.bg': false,
      'widgets.location.opts.bg': true, 'widgets.clock.opts.bg': true,
      'widgets.identity.opts.bg': true, 'widgets.voice.opts.bg': false, 'widgets.weapon.opts.bg': true,
    } },
    { id: 'mStreet', label: 'Street', desc: 'Bars nus · Apex card · Mono', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'bars', 'widgets.speedo.archetype': 'apex',
      'widgets.speedo.archBicycle': 'digits', 'widgets.speedo.archBoat': 'ring',
      'widgets.speedo.archAir': 'classic', 'widgets.speedo.archTrain': 'slim',
      'widgets.compass.archetype': 'tape', 'widgets.location.archetype': 'stacked',
      'widgets.clock.archetype': 'mono', 'widgets.identity.archetype': 'stack',
      'widgets.voice.archetype': 'pill', 'widgets.weapon.archetype': 'chip',
      'widgets.minimap.archetype': 'seam',
      'widgets.status.opts.bg': false, 'widgets.compass.opts.bg': true,
      'widgets.location.opts.bg': false, 'widgets.clock.opts.bg': false,
      'widgets.identity.opts.bg': true, 'widgets.voice.opts.bg': true, 'widgets.weapon.opts.bg': true,
    } },
    { id: 'mImmersive', label: 'Immersive', desc: 'RP limpo · só o essencial', p: {
      'widgets.compass.on': false, 'widgets.clock.on': false, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'glyphs', 'widgets.speedo.archetype': 'digits',
      'widgets.speedo.archBicycle': 'digits', 'widgets.speedo.archBoat': 'digits',
      'widgets.speedo.archAir': 'digits', 'widgets.speedo.archTrain': 'digits',
      'widgets.location.archetype': 'inline', 'widgets.identity.archetype': 'strip',
      'widgets.voice.archetype': 'dot', 'widgets.weapon.archetype': 'minimal',
      'widgets.minimap.archetype': 'none',
      'widgets.status.opts.bg': false, 'widgets.location.opts.bg': false,
      'widgets.identity.opts.bg': false, 'widgets.voice.opts.bg': false, 'widgets.weapon.opts.bg': false,
    } },
    { id: 'mBroadcast', label: 'Broadcast', desc: 'Grande e legível p/ stream', p: {
      'widgets.compass.on': true, 'widgets.clock.on': true, 'widgets.weapon.on': true,
      'widgets.status.archetype': 'pills', 'widgets.speedo.archetype': 'classic',
      'widgets.speedo.archBicycle': 'cycle', 'widgets.speedo.archBoat': 'marine',
      'widgets.speedo.archAir': 'avionics', 'widgets.speedo.archTrain': 'slim',
      'widgets.compass.archetype': 'tape', 'widgets.location.archetype': 'card',
      'widgets.clock.archetype': 'block', 'widgets.identity.archetype': 'card',
      'widgets.voice.archetype': 'pill', 'widgets.weapon.archetype': 'card',
      'widgets.minimap.archetype': 'glow',
      'widgets.status.opts.bg': true, 'widgets.compass.opts.bg': true,
      'widgets.location.opts.bg': true, 'widgets.clock.opts.bg': true,
      'widgets.identity.opts.bg': true, 'widgets.voice.opts.bg': true, 'widgets.weapon.opts.bg': true,
    } },
  ];

  // VBRP: ── visibility presets ─────────────────────────────────────────────
  // They only touch visibility (never models, colors or positions). The
  // "when needed" rules themselves live in js/vbrp.js.
  const VITALS = ['health', 'armour', 'hunger', 'thirst', 'stamina', 'oxygen', 'stress'];
  const VIS_WIDGETS = ['minimap', 'compass', 'location', 'clock', 'identity', 'voice', 'weapon', 'speedo', 'speedlimit', 'logo'];
  const VIS_PRESETS = [
    {
      id: 'vImmersive', label: 'Immersive', desc: 'Almost everything only when needed',
      widgets: { minimap: 'auto', compass: 'auto', location: 'auto', clock: 'auto', identity: 'auto', voice: 'auto', weapon: 'auto', speedo: 'always', speedlimit: 'always', logo: 'always' },
      items: 'auto', custom: 'auto',
      at: { health: 50, armour: 0, hunger: 35, thirst: 35, stamina: 35, oxygen: 100, stress: 60 },
    },
    {
      id: 'vBalanced', label: 'Balanced', desc: 'Map, health and gauges stay · the rest when needed',
      widgets: { minimap: 'always', compass: 'auto', location: 'auto', clock: 'auto', identity: 'auto', voice: 'auto', weapon: 'auto', speedo: 'always', speedlimit: 'always', logo: 'always' },
      items: { health: 'always', armour: 'always', hunger: 'auto', thirst: 'auto', stamina: 'auto', oxygen: 'auto', stress: 'auto' }, custom: 'always',
      at: { health: 60, armour: 0, hunger: 50, thirst: 50, stamina: 40, oxygen: 100, stress: 50 },
    },
    {
      id: 'vAlways', label: 'Always on', desc: 'Everything stays on screen',
      widgets: { minimap: 'always', compass: 'always', location: 'always', clock: 'always', identity: 'always', voice: 'always', weapon: 'always', speedo: 'always', speedlimit: 'always', logo: 'always' },
      items: 'always', custom: 'always', allOn: true,
      at: { health: 60, armour: 0, hunger: 50, thirst: 50, stamina: 40, oxygen: 100, stress: 50 },
    },
  ];

  function allVitalIds() {
    const customs = (window.APX && APX.runtime && APX.runtime.customStats) || [];
    return VITALS.concat(customs.map((c) => c.id));
  }

  // Saves from before REV 9 had no visibility concept: pin everything to
  // 'always' so an existing player's HUD behaves exactly as they left it.
  function migrateVis(obj) {
    if (!obj || typeof obj !== 'object' || !obj.widgets) return obj;
    if ((obj.rev || 1) >= 9) return obj;
    for (const id of VIS_WIDGETS.concat(['status'])) {
      if (!obj.widgets[id] || typeof obj.widgets[id] !== 'object') obj.widgets[id] = {};
      if (obj.widgets[id].visibility == null) obj.widgets[id].visibility = 'always';
    }
    const iv = {};
    for (const id of allVitalIds()) iv[id] = 'always';
    obj.widgets.status.itemVis = Object.assign(iv, obj.widgets.status.itemVis || {});
    return obj;
  }

  // look presets / resets must not wipe the visibility choices a player made
  function copyVis(from, to) {
    try {
      if (from.general && from.general.visHold != null) to.general.visHold = from.general.visHold;
      for (const id of VIS_WIDGETS) {
        if (from.widgets[id] && from.widgets[id].visibility && to.widgets[id]) to.widgets[id].visibility = from.widgets[id].visibility;
      }
      const fs = from.widgets.status, ts = to.widgets.status;
      if (fs && ts) {
        if (fs.itemVis) ts.itemVis = clone(fs.itemVis);
        if (fs.autoAt) ts.autoAt = clone(fs.autoAt);
      }
    } catch (e) {}
  }

  // ── helpers ──────────────────────────────────────────────────────────────
  function clone(o) { return JSON.parse(JSON.stringify(o)); }

  function getPath(obj, path) {
    let node = obj;
    for (const part of path.split('.')) {
      if (node == null) return undefined;
      node = node[part];
    }
    return node;
  }
  function setPath(obj, path, value) {
    const parts = path.split('.');
    let node = obj;
    for (let i = 0; i < parts.length - 1; i++) {
      if (typeof node[parts[i]] !== 'object' || node[parts[i]] === null) node[parts[i]] = {};
      node = node[parts[i]];
    }
    node[parts[parts.length - 1]] = value;
  }

  function deepMerge(base, extra) {
    if (typeof extra !== 'object' || extra === null) return base;
    for (const k in extra) {
      const v = extra[k];
      if (v && typeof v === 'object' && !Array.isArray(v) && base[k] && typeof base[k] === 'object') {
        deepMerge(base[k], v);
      } else if (v !== undefined) {
        base[k] = clone(v);
      }
    }
    return base;
  }

  function applyPatch(state, patch) {
    for (const key in patch) {
      const v = patch[key];
      if (key.indexOf('.') >= 0) setPath(state, key, clone(v));
      else if (typeof v === 'object' && v !== null && !Array.isArray(v)) deepMerge(state[key] = state[key] || {}, v);
      else state[key] = v;
    }
    return state;
  }

  function b64encode(str) {
    return btoa(unescape(encodeURIComponent(str)));
  }
  function b64decode(str) {
    return decodeURIComponent(escape(atob(str)));
  }

  // ── store ────────────────────────────────────────────────────────────────
  const listeners = { change: [], apply: [] };
  let undoStack = [], redoStack = [];
  let dirty = false;
  let saveTimer = null;

  const Store = {
    state: clone(DEFAULT),
    locked: [],
    serverDefaults: {},

    on(evt, fn) { (listeners[evt] = listeners[evt] || []).push(fn); },
    emit(evt, arg) { (listeners[evt] || []).forEach((fn) => { try { fn(arg); } catch (e) { console.error(e); } }); },

    isLocked(path) {
      return this.locked.some((l) => path === l || path.indexOf(l + '.') === 0 || l.indexOf(path + '.') === 0);
    },

    defaults() { return clone(DEFAULT); },
    presets() { return PRESETS; },
    modelPresets() { return MODEL_PRESETS; },
    applyModelPreset(id) {
      const mp = MODEL_PRESETS.find((x) => x.id === id);
      if (!mp) return false;
      this.pushUndo();
      for (const path in mp.p) {
        if (!this.isLocked(path)) setPath(this.state, path, mp.p[path]);
      }
      dirty = true;
      this.saveLocalSoon();
      this.emit('apply');
      return true;
    },
    presetState(id) {
      const p = PRESETS.find((x) => x.id === id);
      const st = clone(DEFAULT);
      // VBRP: legacy presets sit on the original Apex base, Vice Beach IS the default
      if (p && !p.vice) applyPatch(st, LEGACY_BASE);
      if (p) { applyPatch(st, p.patch); st.preset = p.id; }
      return st;
    },

    // VBRP: ── visibility API (used by the Creator and js/vbrp.js) ──────────
    visPresets() { return VIS_PRESETS; },
    vitalIds() { return allVitalIds(); },
    // 'always' | 'auto' | 'hidden' for a widget
    visMode(id) {
      const w = this.state.widgets[id];
      if (!w) return 'always';
      if (!w.on) return 'hidden';
      return w.visibility === 'auto' ? 'auto' : 'always';
    },
    setVisMode(id, mode) {
      const base = 'widgets.' + id + '.';
      if (this.isLocked(base + 'on') || this.isLocked(base + 'visibility')) return false;
      this.pushUndo();
      if (mode === 'hidden') {
        setPath(this.state, base + 'on', false);
      } else {
        setPath(this.state, base + 'on', true);
        setPath(this.state, base + 'visibility', mode === 'auto' ? 'auto' : 'always');
      }
      dirty = true;
      this.saveLocalSoon();
      this.emit('change', base + 'on');
      return true;
    },
    // 'always' | 'auto' | 'off' for one vital of the status widget
    itemMode(vid) {
      const st = this.state.widgets.status;
      const m = st && st.itemVis && st.itemVis[vid];
      return m === 'auto' || m === 'off' ? m : 'always';
    },
    setItemMode(vid, mode) {
      const path = 'widgets.status.itemVis.' + vid;
      if (this.isLocked(path)) return false;
      this.pushUndo();
      setPath(this.state, path, mode);
      dirty = true;
      this.saveLocalSoon();
      this.emit('change', path);
      return true;
    },
    // master switch of the vitals widget: every vital to one mode, ONE undo step
    setAllItemModes(mode) {
      this.pushUndo();
      for (const vid of allVitalIds()) {
        if (!this.isLocked('widgets.status.itemVis.' + vid)) setPath(this.state, 'widgets.status.itemVis.' + vid, mode);
      }
      if (!this.isLocked('widgets.status.on')) setPath(this.state, 'widgets.status.on', true);
      dirty = true;
      this.saveLocalSoon();
      this.emit('change', 'widgets.status.itemVis');
      return true;
    },
    // 'always' | 'auto' | 'hidden' | 'mixed' for the vitals widget as a whole
    statusMode() {
      const st = this.state.widgets.status;
      if (!st.on) return 'hidden';
      const modes = allVitalIds().map((vid) => this.itemMode(vid));
      if (modes.every((m) => m === 'always')) return 'always';
      if (modes.every((m) => m === 'auto')) return 'auto';
      return 'mixed';
    },
    applyVisPreset(id) {
      const vp = VIS_PRESETS.find((x) => x.id === id);
      if (!vp) return false;
      this.pushUndo();
      const put = (path, v) => { if (!this.isLocked(path)) setPath(this.state, path, v); };
      for (const wid of VIS_WIDGETS) {
        put('widgets.' + wid + '.visibility', vp.widgets[wid]);
        if (vp.allOn && wid !== 'logo') put('widgets.' + wid + '.on', true);
      }
      if (vp.allOn) put('widgets.status.on', true);
      for (const vid of allVitalIds()) {
        const m = vp.items === 'always' || vp.items === 'auto' ? vp.items : (vp.items[vid] || vp.custom);
        put('widgets.status.itemVis.' + vid, m);
        if (vp.at[vid] != null) put('widgets.status.autoAt.' + vid, vp.at[vid]);
      }
      dirty = true;
      this.saveLocalSoon();
      this.emit('apply');
      return true;
    },
    // which preset (if any) matches the current state
    activeVisPreset() {
      const st = this.state;
      const wmode = (id) => (st.widgets[id].visibility === 'auto' ? 'auto' : 'always');
      for (const vp of VIS_PRESETS) {
        let ok = VIS_WIDGETS.every((wid) => wid === 'logo' || wmode(wid) === vp.widgets[wid]);
        if (ok) {
          ok = allVitalIds().every((vid) => {
            const want = vp.items === 'always' || vp.items === 'auto' ? vp.items : (vp.items[vid] || vp.custom);
            return this.itemMode(vid) === want;
          });
        }
        if (ok) return vp.id;
      }
      return null;
    },

    init(initData) {
      let st = clone(DEFAULT);
      // server-enforced defaults
      this.serverDefaults = (initData && initData.defaults) || {};
      applyPatch(st, this.serverDefaults);
      this.locked = (initData && initData.locked) || [];

      // newest of localStorage / KVP wins
      let savedLocal = null, savedKvp = null;
      try { savedLocal = JSON.parse(localStorage.getItem('apex_hud:state') || 'null'); } catch (e) {}
      try { savedKvp = initData && initData.saved ? JSON.parse(initData.saved) : null; } catch (e) {}
      const lt = (savedLocal && savedLocal.savedAt) || 0;
      const kt = (savedKvp && savedKvp.savedAt) || 0;
      const saved = kt > lt ? savedKvp : savedLocal;
      if (saved && typeof saved === 'object') {
        delete saved.savedAt;
        // layout migrations: styles/colors the player set are always kept
        const savedRev = saved.rev || 1;
        if (savedRev < 3 && saved.widgets) {
          for (const id in saved.widgets) {
            if (saved.widgets[id]) delete saved.widgets[id].pos;
          }
          if (saved.widgets.compass && saved.widgets.compass.opts) {
            delete saved.widgets.compass.opts.street;
          }
        }
        if (savedRev < 4 && saved.widgets) {
          if (saved.widgets.speedo) delete saved.widgets.speedo.archetype;   // new 'classic' default
          if (saved.widgets.weapon) delete saved.widgets.weapon.pos;         // clears the taller gauge
        }
        if (savedRev < 7 && saved.widgets && saved.widgets.speedo) {
          // new class-dedicated gauges become the defaults
          delete saved.widgets.speedo.archBicycle;
          delete saved.widgets.speedo.archBoat;
          delete saved.widgets.speedo.archAir;
        }
        if (savedRev < 8 && saved.widgets && saved.widgets.speedo) {
          delete saved.widgets.speedo.archTrain;   // 'loco' cab panel default
        }
        if (savedRev < 6 && saved.widgets && saved.widgets.minimap && saved.widgets.minimap.opts) {
          // rev5: safe-zone inset became automatic; rev6: the circle-style
          // calibration got baked into Config — manual radar trims from
          // before were counteracting exactly those
          const mo = saved.widgets.minimap.opts;
          delete mo.ox; delete mo.oy; delete mo.rw; delete mo.rh;
        }
        migrateVis(saved);   // VBRP: rev < 9 saves keep everything 'always'
        deepMerge(st, saved);
      }
      // locked paths always resolve to the server value
      applyPatch(st, this.serverDefaults);
      for (const path of this.locked) {
        const dv = getPath(this.serverDefaults, path);
        if (dv !== undefined) setPath(st, path, clone(dv));
        else {
          const bv = getPath(DEFAULT, path);
          if (bv !== undefined) setPath(st, path, clone(bv));
        }
      }
      st.rev = REV;
      this.state = st;
      dirty = false;
      undoStack = []; redoStack = [];
      this.emit('apply');
    },

    get(path) { return getPath(this.state, path); },

    set(path, value, opts) {
      if (this.isLocked(path)) return false;
      if (!opts || !opts.noSnapshot) this.pushUndo();
      setPath(this.state, path, value);
      dirty = true;
      this.saveLocalSoon();
      this.emit('change', path);
      return true;
    },

    pushUndo() {
      undoStack.push(JSON.stringify(this.state));
      if (undoStack.length > 60) undoStack.shift();
      redoStack = [];
    },
    undo() {
      if (!undoStack.length) return false;
      redoStack.push(JSON.stringify(this.state));
      this.state = JSON.parse(undoStack.pop());
      dirty = true;
      this.saveLocalSoon();
      this.emit('apply');
      return true;
    },
    redo() {
      if (!redoStack.length) return false;
      undoStack.push(JSON.stringify(this.state));
      this.state = JSON.parse(redoStack.pop());
      dirty = true;
      this.saveLocalSoon();
      this.emit('apply');
      return true;
    },

    isDirty() { return dirty; },
    markClean() { dirty = false; },

    saveLocalSoon() {
      clearTimeout(saveTimer);
      saveTimer = setTimeout(() => {
        try {
          const out = clone(this.state);
          out.savedAt = Date.now();
          localStorage.setItem('apex_hud:state', JSON.stringify(out));
        } catch (e) {}
      }, 250);
    },

    // what the Lua side needs to mirror
    mirror() {
      const g = this.state.general;
      return {
        minimapStyle: g.minimapStyle,
        showMinimapOnFoot: g.showMinimapOnFoot,
        showNorthBlip: g.showNorthBlip,
        ultrawide: g.ultrawide,
        performanceMode: g.performanceMode,
        compassFollowsCamera: g.compassFollowsCamera,
        seatbeltSound: g.seatbeltSound,
        seatbeltWarning: g.seatbeltWarning,
      };
    },

    exportCode() {
      const out = clone(this.state);
      delete out.savedAt;
      return 'APX1.' + b64encode(JSON.stringify(out));
    },
    importJson(jsonStr) {
      try {
        const parsed = typeof jsonStr === 'string' ? JSON.parse(jsonStr) : jsonStr;
        if (!parsed || typeof parsed !== 'object' || !parsed.widgets) return false;
        this.pushUndo();
        delete parsed.savedAt;
        migrateVis(parsed);   // VBRP
        const st = clone(DEFAULT);
        deepMerge(st, parsed);
        st.rev = REV;
        for (const path of this.locked) {
          const dv = getPath(this.serverDefaults, path);
          if (dv !== undefined) setPath(st, path, clone(dv));
        }
        this.state = st;
        dirty = true;
        this.saveLocalSoon();
        this.emit('apply');
        return true;
      } catch (e) { return false; }
    },

    importCode(code) {
      try {
        const trimmed = (code || '').trim();
        if (trimmed.indexOf('APX1.') !== 0) return false;
        const parsed = JSON.parse(b64decode(trimmed.slice(5)));
        if (!parsed || typeof parsed !== 'object' || !parsed.widgets) return false;
        this.pushUndo();
        migrateVis(parsed);   // VBRP
        const st = clone(DEFAULT);
        deepMerge(st, parsed);
        st.rev = REV;
        // keep server locks
        for (const path of this.locked) {
          const dv = getPath(this.serverDefaults, path);
          if (dv !== undefined) setPath(st, path, clone(dv));
        }
        this.state = st;
        dirty = true;
        this.saveLocalSoon();
        this.emit('apply');
        return true;
      } catch (e) { return false; }
    },

    applyPreset(id) {
      this.pushUndo();
      const st = this.presetState(id);
      copyVis(this.state, st);   // VBRP: a look preset never resets visibility choices
      applyPatch(st, this.serverDefaults);
      for (const path of this.locked) {
        const dv = getPath(this.serverDefaults, path);
        if (dv !== undefined) setPath(st, path, clone(dv));
      }
      this.state = st;
      dirty = true;
      this.saveLocalSoon();
      this.emit('apply');
    },

    userPresets() {
      try { return JSON.parse(localStorage.getItem('apex_hud:userPresets') || '[]'); } catch (e) { return []; }
    },
    saveUserPreset(slot, name) {
      const list = this.userPresets();
      const out = clone(this.state);
      delete out.savedAt;
      list[slot] = { name: name || ('Preset ' + (slot + 1)), state: out };
      localStorage.setItem('apex_hud:userPresets', JSON.stringify(list));
    },
    applyUserPreset(slot) {
      const list = this.userPresets();
      if (!list[slot]) return false;
      this.pushUndo();
      const st = clone(DEFAULT);
      deepMerge(st, migrateVis(clone(list[slot].state)));   // VBRP: migrate old slots
      st.rev = REV;
      for (const path of this.locked) {
        const dv = getPath(this.serverDefaults, path);
        if (dv !== undefined) setPath(st, path, clone(dv));
      }
      this.state = st;
      dirty = true;
      this.saveLocalSoon();
      this.emit('apply');
      return true;
    },
    deleteUserPreset(slot) {
      const list = this.userPresets();
      list[slot] = null;
      localStorage.setItem('apex_hud:userPresets', JSON.stringify(list));
    },
  };

  APX.Store = Store;
  APX.getPath = getPath;
  APX.setPath = setPath;
})();

// VBRP — Vice Beach Roleplay additions to APEX HUD (this whole file is ours).
//
//  1. "When needed" visibility engine: every widget (and every vital) can be
//     Always / When needed / Hidden. This file decides, from the data the NUI
//     already receives, when a "When needed" piece is on screen.
//  2. PEEK: a key held in game (see Config.Peek, client/cl_bridge.lua) reveals
//     everything for as long as it is held.
//  3. Speed-limit unit conversion (zones are configured in mph).
//  4. softHide(): fade-out-then-hide helper used by the speedo.
//
// Nothing here changes the NUI <-> Lua contract: it only listens to the same
// window 'message' events the HUD already handles, plus one new action,
// `peek` ({ on = bool, ms = optional }).
//
// Upgrade note: the hooks in the stock files are all marked VBRP; if a future
// Apex update replaces them, this file simply stays idle (APX.vis is only
// consulted where those hooks exist).
(function () {
  window.APX = window.APX || {};
  const Store = () => APX.Store;
  const now = () => Date.now();

  // ── speed-limit units ────────────────────────────────────────────────────
  // Config.SpeedLimits zones (and exports.SetSpeedLimit) are written in MPH.
  // The HUD compares the limit with the speed in the player's own unit, so
  // convert here once: everything else keeps reading APX.speedLimit.
  let rawLimit = 0;
  Object.defineProperty(APX, 'speedLimit', {
    configurable: true,
    enumerable: true,
    get() {
      if (!rawLimit) return 0;
      return Store().get('general.speedUnit') === 'kmh' ? Math.round(rawLimit * 1.609344 / 5) * 5 : rawLimit;
    },
    set(v) { rawLimit = Number(v) || 0; },
  });

  // ── tuning ───────────────────────────────────────────────────────────────
  const T = {
    talkLinger: 1600,    // voice stays this long after you stop talking
    peekLinger: 1400,    // peek fades this long after the key is released
    peekMax: 60000,      // failsafe if the key-up message is ever lost
    greet: 6000,         // everything shows briefly when the HUD boots
    afterCreator: 4000,  // ...and after closing the Creator, to show the result
    exitVehicle: 3500,   // compass / location / map linger after leaving a car
    zonePop: 6000,       // compass + location after the zone name changes
  };
  // how far a vital must move from its last baseline to count as "changed"
  const DELTA = { health: 2, armour: 1, hunger: 3, thirst: 3, stamina: 15, oxygen: 6, stress: 5 };

  const until = {};      // widget id -> epoch ms it stays revealed ("pop")
  const itemUntil = {};  // vital id  -> epoch ms
  const base = {};       // vital id  -> baseline value for change detection
  const last = {};       // last seen values of the pieces that trigger pops
  let peekUntil = 0;
  let inVeh = false;
  let talking = false;
  let weaponBusy = false;
  let wasEditing = false;

  const holdMs = () => Math.max(1000, (Number(Store().get('general.visHold')) || 5) * 1000);
  const editing = () => !!(APX.runtime && (APX.runtime.editMode || APX.runtime.showcaseOpen));
  const peeking = (t) => t < peekUntil;
  function pop(id, ms) { until[id] = Math.max(until[id] || 0, now() + (ms || holdMs())); }

  // ── vitals ───────────────────────────────────────────────────────────────
  // Called by widgets.status.update for every vital on every data tick.
  // `baseShow` is the stock rule (armour 0, oxygen full, old thresholds...).
  function statVisible(id, v, baseShow) {
    if (editing()) return true;
    if (!baseShow) return false;
    const t = now();
    // change detection runs in every mode so switching to "When needed" later
    // never starts with a phantom pop
    const b = base[id];
    if (b == null) base[id] = v;
    else if (Math.abs(v - b) >= (DELTA[id] || 3)) { itemUntil[id] = t + holdMs(); base[id] = v; }

    const mode = Store().itemMode(id);
    if (mode === 'off') return false;
    if (mode === 'always') return true;
    if (peeking(t)) return true;
    if ((itemUntil[id] || 0) > t) return true;
    const w = Store().get('widgets.status');
    const at = (w && w.autoAt && w.autoAt[id] != null) ? w.autoAt[id] : 50;
    if (at <= 0) return false;                       // 0 = "only when it changes"
    return id === 'stress' ? v >= at : v <= at;      // stress is bad when HIGH
  }

  // ── whole widgets ────────────────────────────────────────────────────────
  // Rules for a widget in "When needed" mode (besides pops and peek).
  function needed(id) {
    switch (id) {
      case 'compass':
      case 'location':
      case 'minimap': return inVeh;                  // on foot: zone change / peek only
      case 'voice': return talking;
      case 'weapon': return weaponBusy;              // armed: pops on draw/shoot/reload
      default: return false;                         // clock, identity, logo: peek / pops only
    }
  }

  function tick() {
    const t = now();
    const ed = editing();
    if (wasEditing && !ed) peekUntil = Math.max(peekUntil, t + T.afterCreator);
    wasEditing = ed;
    if (!APX.widgets || !APX.widgetOrder) return;

    let mapChanged = false;
    for (const id of APX.widgetOrder) {
      // status decides per vital; the speedo and the limit sign already
      // follow the vehicle / the zone themselves
      if (id === 'status' || id === 'speedo' || id === 'speedlimit') continue;
      const wd = APX.widgets[id];
      const w = Store().get('widgets.' + id);
      if (!wd || !wd.el || !w) continue;
      const hide = !ed && !!w.on && w.visibility === 'auto' &&
        !(peeking(t) || (until[id] || 0) > t || needed(id));
      if (hide !== wd.el.classList.contains('vh')) {
        wd.el.classList.toggle('vh', hide);
        if (id === 'minimap') mapChanged = true;
      }
    }
    const st = APX.widgets.status;
    if (st && st.refs && st.refs.items && st.lastData) st.update(st.lastData);
    // the native radar follows the frame (it cannot fade, only switch)
    if (mapChanged && APX.pushMinimapRect) APX.pushMinimapRect();
  }

  // ── data observers (same messages the HUD itself handles) ────────────────
  const liveData = { status: 1, context: 1, identity: 1, weapon: 1, vehicle: 1, vehicleOff: 1 };

  window.addEventListener('message', (ev) => {
    const m = ev.data || {};
    const d = m.data || {};
    const t = now();
    if (m.action === 'init') {
      peekUntil = Math.max(peekUntil, t + T.greet);
      fetchInfo();
      return;
    }
    if (m.action === 'peek') {
      if (d.on) peekUntil = t + (d.ms > 0 ? d.ms : T.peekMax);
      else peekUntil = t + T.peekLinger;
      tick();
      return;
    }
    if (APX.runtime && APX.runtime.showcaseOpen && liveData[m.action]) return;

    if (m.action === 'status') {
      talking = !!d.talking;
      if (talking) until.voice = Math.max(until.voice || 0, t + T.talkLinger);
      if (last.voiceLevel !== undefined && d.voiceLevel != null && d.voiceLevel !== last.voiceLevel) pop('voice', 3500);
      if (last.radio !== undefined && (d.radio || 0) !== last.radio) pop('voice', 4000);
      last.voiceLevel = d.voiceLevel;
      last.radio = d.radio || 0;
    } else if (m.action === 'context') {
      if (d.zone != null) {
        if (last.zone != null && d.zone !== last.zone) { pop('compass', T.zonePop); pop('location', T.zonePop); }
        last.zone = d.zone;
      }
    } else if (m.action === 'identity') {
      let changed = false;
      ['cash', 'bank', 'job'].forEach((k) => {
        if (d[k] == null) return;
        if (last['id_' + k] !== undefined && last['id_' + k] !== d[k]) changed = true;
        last['id_' + k] = d[k];
      });
      if (changed) pop('identity', holdMs() + 1000);
    } else if (m.action === 'weapon') {
      if (!d.equipped) { last.weapon = null; weaponBusy = false; return; }
      const sig = [d.label, d.clip, d.reserve].join('|');
      if (sig !== last.weapon) { pop('weapon'); last.weapon = sig; }   // draw, shoot, reload
      weaponBusy = !!(d.aiming || d.reloading);                       // if the data carries them
    } else if (m.action === 'vehicle') {
      inVeh = true;
    } else if (m.action === 'vehicleOff') {
      inVeh = false;
      pop('compass', T.exitVehicle); pop('location', T.exitVehicle); pop('minimap', T.exitVehicle);
    }
  });

  // ── helpers ──────────────────────────────────────────────────────────────
  // Fade a widget out, then apply `cls` (display:none); the reverse on show.
  function softHide(el, hide, cls) {
    if (hide) {
      if (el.classList.contains(cls) || el._vsTimer) return;
      el.classList.add('vs');
      el._vsTimer = setTimeout(() => {
        el._vsTimer = null;
        if (el.classList.contains('vs')) el.classList.add(cls);
      }, 300);
    } else {
      if (el._vsTimer) { clearTimeout(el._vsTimer); el._vsTimer = null; }
      if (el.classList.contains(cls)) { el.classList.remove(cls); void el.offsetWidth; }
      el.classList.remove('vs');
    }
  }

  // the Vice Beach polish in hud.css is scoped to this class
  function syncLook() {
    try { document.documentElement.classList.toggle('look-vice', Store().state.preset === 'vice'); } catch (e) {}
  }

  // extra info from client/cl_bridge.lua (the peek key's name for the Creator)
  const info = { peekKey: 'F9' };
  function fetchInfo() {
    if (!APX.nui) return;
    APX.nui('vbrpInfo').then((r) => {
      if (r && r.peekKey) { info.peekKey = r.peekKey; if (APX.creatorRefresh) APX.creatorRefresh(); }
    }).catch(() => {});
  }

  APX.vis = {
    statVisible,
    softHide,
    info,
    hidden(id) {
      const wd = APX.widgets && APX.widgets[id];
      return !!(wd && wd.el && wd.el.classList.contains('vh'));
    },
    pulse(id, ms) { pop(id, ms); tick(); },
    peek(on, ms) {
      peekUntil = on ? now() + (ms > 0 ? ms : T.peekMax) : now() + T.peekLinger;
      tick();
    },
    tick,
  };

  Store().on('apply', syncLook);
  syncLook();
  setInterval(tick, 200);
})();

// APEX HUD — orchestrator: NUI plumbing, message routing, sounds, lifecycle.
(function () {
  window.APX = window.APX || {};
  const Store = () => APX.Store;

  // ── NUI plumbing ─────────────────────────────────────────────────────────
  const resName = (typeof window.GetParentResourceName === 'function')
    ? window.GetParentResourceName() : 'apex_hud';

  APX.nui = function (name, data) {
    if (APX.MOCK) { if (APX.mockNui) APX.mockNui(name, data); return Promise.resolve({}); }
    return fetch('https://' + resName + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {}),
    }).then((r) => r.json()).catch(() => ({}));
  };

  APX.speedLimit = 0;

  // ── sounds ───────────────────────────────────────────────────────────────
  const soundFiles = {
    bell: 'sounds/bell-ring.mp3',
    buckle: 'sounds/carbuckle_left.wav',
    unbuckle: 'sounds/carunbuckle_left.wav',
    seatbeltWarning: 'sounds/SeatbeltAlertSound.mp3',
  };
  const audioCache = {};
  let actx = null;

  function playSfx(name) {
    if (soundFiles[name]) {
      let a = audioCache[name];
      if (!a) { a = new Audio(soundFiles[name]); audioCache[name] = a; }
      a.currentTime = 0;
      a.volume = 0.5;
      a.play().catch(() => {});
      return;
    }
    if (name === 'stall') beep(660, 0.18, 0.25, 'square');
    if (name === 'tick') beep(1900, 0.03, 0.12, 'square');
    if (name === 'uiTap') beep(2400, 0.02, 0.06, 'sine');
  }
  APX.playSfx = playSfx;

  function beep(freq, dur, vol, type) {
    try {
      actx = actx || new (window.AudioContext || window.webkitAudioContext)();
      const o = actx.createOscillator();
      const g = actx.createGain();
      o.type = type || 'sine';
      o.frequency.value = freq;
      g.gain.setValueAtTime(vol, actx.currentTime);
      g.gain.exponentialRampToValueAtTime(0.0001, actx.currentTime + dur);
      o.connect(g); g.connect(actx.destination);
      o.start(); o.stop(actx.currentTime + dur);
    } catch (e) {}
  }

  // indicator tick loop
  let indActive = false, indTimer = null;
  function setIndicatorTicks(active) {
    if (active === indActive) return;
    indActive = active;
    clearInterval(indTimer);
    if (active && Store().get('general.indicatorTicks') !== false) {
      playSfx('tick');
      indTimer = setInterval(() => playSfx('tick'), 700);
    }
  }

  // ── rendering ────────────────────────────────────────────────────────────
  const host = () => document.getElementById('hud');

  function renderAll() {
    APX.theme.apply(Store().state.theme);
    document.documentElement.classList.toggle('no-anim', Store().get('theme.animations') === false);
    for (const id of APX.widgetOrder) {
      const wd = APX.widgets[id];
      if (wd) wd.render(host());
    }
    if (APX.creatorRefresh) APX.creatorRefresh();
  }
  APX.renderAll = renderAll;

  function repositionAll() {
    for (const id of APX.widgetOrder) {
      const wd = APX.widgets[id];
      if (wd && wd.el) wd.reposition();
    }
  }

  Store().on('apply', () => {
    renderAll();
    APX.pushMinimapRect();
  });
  Store().on('change', (path) => {
    if (path.indexOf('widgets.') === 0) {
      const id = path.split('.')[1];
      const sub = path.split('.').slice(2).join('.');
      const wd = APX.widgets[id];
      if (wd) {
        if (sub === 'pos.dx' || sub === 'pos.dy' || sub === 'pos' || sub === 'scale' || sub === 'opacity' || sub.indexOf('pos.') === 0) {
          wd.reposition();
        } else {
          wd.render(host());
        }
        if (id === 'minimap') APX.pushMinimapRect();
      }
    } else if (path.indexOf('theme.') === 0) {
      renderAll();
    } else if (path.indexOf('general.') === 0) {
      if (path === 'general.minimapStyle') {
        APX.widgets.minimap.render(host());
        APX.pushMinimapRect();
      }
      // units / clock format need touch-ups
      if (path === 'general.speedUnit') refreshSpeedLimit();   // VBRP: limits are stored in mph, shown in the player's unit
      if (APX.widgets.speedo.last) APX.widgets.speedo.update(APX.widgets.speedo.last);
      if (APX.widgets.clock.last) APX.widgets.clock.update(APX.widgets.clock.last);
    }
  });

  window.addEventListener('resize', repositionAll);

  // the speed-limit sign is a road-vehicle concept: never on foot, never in
  // boats, planes, bicycles or trains — the same rule the speedo's chip uses
  function refreshSpeedLimit() {
    const sl = APX.widgets.speedlimit;
    if (!sl) return;
    const sp = APX.widgets.speedo;
    const road = sp.inVehicle && APX.speedoClassOf(sp.lastType) === 'car';
    const limit = road ? (APX.speedLimit || 0) : 0;
    const spd = (road && sp.last)
      ? (sp.last.speed || 0) * (Store().get('general.speedUnit') === 'mph' ? 2.236936 : 3.6) : 0;
    sl.update({ limit: limit, over: limit > 0 && spd > limit });
  }

  // ── message router ───────────────────────────────────────────────────────
  const handlers = {
    init(d) {
      APX.runtime.locales = d.locales || {};
      APX.runtime.playerInfo = d.playerInfo || {};
      APX.runtime.serverLogo = d.serverLogo || {};
      APX.runtime.customStats = d.customStats || [];
      APX.runtime.customFields = d.customFields || [];
      APX.runtime.stressEnabled = !!d.stressEnabled;
      APX.runtime.safeInset = Math.max(0, (1 - (d.safeZone || 1)) / 2);
      APX.runtime.isAdmin = !!d.isAdmin;
      Store().init(d);
      // apply a pending admin push that this client hasn't seen yet
      if (d.push) handlers.forceState({ payload: d.push });
      const hudEl = document.getElementById('hud');
      hudEl.classList.add('booted');
      // safety: whatever happens to the entrance animation, end fully visible
      setTimeout(() => hudEl.classList.add('settled'), 1300);
      // hand Lua the mirror + minimap rect once so natives match the saved layout
      APX.commit(true);
    },
    status(d) {
      APX.widgets.status.update(d);
      APX.widgets.voice.update(d);
      APX.widgets.compass.setHeading(d.heading || 0);
      document.getElementById('hud').classList.toggle('dead', !!d.dead);
    },
    context(d) {
      APX.widgets.location.update(d);
      APX.widgets.clock.update(d);
      APX.widgets.compass.setStreet(d.street);
      // follow live safe-zone changes from the GTA settings menu
      if (d.safeZone) {
        const inset = Math.max(0, (1 - d.safeZone) / 2);
        if (Math.abs(inset - (APX.runtime.safeInset || 0)) > 0.0005) {
          APX.runtime.safeInset = inset;
          for (const id of APX.widgetOrder) {
            const wd = APX.widgets[id];
            if (wd && wd.el) wd.reposition();
          }
          APX.pushMinimapRect();
        }
      }
      APX.speedLimit = d.speedZone || 0;
      refreshSpeedLimit();
    },
    identity(d) { APX.widgets.identity.update(d); },
    weapon(d) { APX.widgets.weapon.update(d); },
    vehicle(d) {
      APX.widgets.speedo.update(d, true);
      const ind = d.indicators || {};
      setIndicatorTicks(!!(ind.left || ind.right || ind.hazard));
      refreshSpeedLimit();
    },
    vehicleOff() {
      APX.widgets.speedo.vehicleOff();
      setIndicatorTicks(false);
      refreshSpeedLimit();
    },
    seatbelt(d) {
      const sp = APX.widgets.speedo;
      if (sp.last) { sp.last.seatbelt = d.on; sp.update(sp.last); }
    },
    avatar(d) {
      if (d.url) APX.runtime.avatarUrl = d.url;
      if (d.mugshot) APX.runtime.mugshotUrl = d.mugshot;
      APX.widgets.identity.render(host());
    },
    forceState(d) {
      // admin "apply to all": applied once per push id, stays editable after
      try {
        const payload = JSON.parse(d.payload || '{}');
        if (!payload.state) return;
        const seen = localStorage.getItem('apex_hud:pushSeen');
        if (seen === String(payload.id)) return;
        localStorage.setItem('apex_hud:pushSeen', String(payload.id));
        if (Store().importJson(payload.state)) APX.commit();
      } catch (e) {}
    },
    minimapCal(d) {
      // baked-in result of the /minimapfix in-game alignment mode — stored
      // for the CURRENTLY ACTIVE style only
      const sk = (Store().get('general.minimapStyle') === 'circlemap') ? 'rd' : 'sq';
      Store().set('widgets.minimap.opts.' + sk + '.ox', d.ox || 0, { noSnapshot: true });
      Store().set('widgets.minimap.opts.' + sk + '.oy', d.oy || 0, { noSnapshot: true });
      Store().set('widgets.minimap.opts.' + sk + '.rw', d.rw || 0, { noSnapshot: true });
      Store().set('widgets.minimap.opts.' + sk + '.rh', d.rh || 0, { noSnapshot: true });
      APX.pushMinimapRect();
      APX.commit();
    },
    sfx(d) { playSfx(d.name); },
    visibility(d) {
      document.getElementById('hud').classList.toggle('hud-hidden', !!d.hidden);
    },
    openCreator() { if (APX.creator) APX.creator.open(); },
    closeCreator() { if (APX.creator) APX.creator.close(true); },
    openShowcase() { if (APX.showcase) APX.showcase.open(); },
    closeShowcase() { if (APX.showcase) APX.showcase.close(true); },
    vehiclePanel(d) { if (APX.vpanel) APX.vpanel.toggle(d); },
  };

  // while the showcase drives the widgets with sample data, live game data
  // must not fight it for the same DOM refs
  const liveData = { status: 1, context: 1, identity: 1, weapon: 1, vehicle: 1, vehicleOff: 1, seatbelt: 1 };

  window.addEventListener('message', (ev) => {
    const msg = ev.data || {};
    if (APX.runtime.showcaseOpen && liveData[msg.action]) return;
    const fn = handlers[msg.action];
    if (fn) fn(msg.data || {});
  });

  // Persist: localStorage is written continuously by the store; commit() also
  // pushes KVP + the Lua mirror. Called on creator save and once at init.
  APX.commit = function (initial) {
    const out = JSON.parse(JSON.stringify(Store().state));
    out.savedAt = Date.now();
    APX.nui('save', {
      json: JSON.stringify(out),
      mirror: Store().mirror(),
      minimap: APX.pushMinimapRect(true),
    });
    if (!initial) Store().markClean();
  };

  window.addEventListener('DOMContentLoaded', () => {
    renderAll();
    APX.nui('ready');
  });
})();

// APEX HUD — browser mock: simulates the Lua data streams when running
// outside CEF (dev preview / screenshots). Activated automatically when
// GetParentResourceName is missing. Query params: ?scene=vehicle|foot|bike|plane
// &creator=1 &preset=volt
(function () {
  window.APX = window.APX || {};
  if (typeof window.GetParentResourceName === 'function') return;
  APX.MOCK = true;

  const q = new URLSearchParams(location.search);
  const scene = q.get('scene') || 'foot';
  const wantCreator = q.get('creator') === '1';
  const preset = q.get('preset');

  APX.mockNui = function (name) {
    if (name === 'closeCreator') {
      setTimeout(() => post('closeCreator'), 10);
    }
  };

  function post(action, data) {
    window.postMessage({ action, data: data || {} }, '*');
  }

  const initData = {
    locales: {},
    saved: null,
    locked: [],
    defaults: {},
    playerInfo: { voice: true, jobTime: true, bankCash: true, playerId: true, radio: true, weapon: true },
    serverLogo: { enabled: true, width: 60, height: 60 },
    customStats: [],
    customFields: [],
    seatbeltEnabled: true,
    stressEnabled: true,
    safeZone: 1.0,
    isAdmin: true,
  };

  let t = 0;
  let vitals = { hp: 78, armour: 45, hunger: 62, thirst: 48, stamina: 100, oxygen: 100, stress: 34 };
  // VBRP: ?vit=hp:15,hunger:12  overrides vitals for screenshots
  (q.get('vit') || '').split(',').forEach((p) => { const kv = p.split(':'); if (kv[1] != null && kv[0] in vitals) vitals[kv[0]] = Number(kv[1]); });

  window.addEventListener('DOMContentLoaded', () => {
    // fake night-drive backdrop so the design reads like in-game
    document.body.style.background =
      'radial-gradient(1100px 480px at 62% 30%, #2a3242 0%, transparent 60%),' +
      'radial-gradient(700px 340px at 20% 75%, #232a24 0%, transparent 65%),' +
      'radial-gradient(900px 500px at 85% 85%, #1d2129 0%, transparent 60%),' +
      'linear-gradient(180deg, #10141c 0%, #171b22 45%, #14171a 100%)';
    if (preset) localStorage.removeItem('apex_hud:state');
    setTimeout(() => {
      post('init', initData);
      // init travels via postMessage: apply the preset only after it lands
      if (preset) setTimeout(() => APX.Store.applyPreset(preset), 150);
      const setarch = q.get('setarch');
      if (setarch) setTimeout(() => {
        for (const pair of setarch.split(',')) {
          const [wid, arch] = pair.split(':');
          if (!wid || !arch) continue;
          // 'speedo:ring' sets the car archetype; 'speedo.archAir:jethud' sets a field
          if (wid.indexOf('.') >= 0) APX.Store.set('widgets.' + wid, arch);
          else APX.Store.set('widgets.' + wid + '.archetype', arch);
        }
      }, 250);
      post('identity', { id: 214, job: 'LSPD (Sergeant)', bank: 145230, cash: 3875 });
      post('weapon', { equipped: scene !== 'foot', label: 'Combat Pistol', clip: 12, reserve: 84 });
      if (q.get('vpanel') === '1') {
        setTimeout(() => post('vehiclePanel', {
          visible: true,
          vehicleData: {
            vehicleClass: 0, maxSeats: 4,
            doors: {
              frontLeft: { exists: true, index: 0, open: false }, frontRight: { exists: true, index: 1, open: false },
              rearLeft: { exists: true, index: 2, open: false }, rearRight: { exists: true, index: 3, open: true },
              hood: { exists: true, index: 4, open: false }, trunk: { exists: true, index: 5, open: false },
            },
            windows: {
              frontLeft: { exists: true, index: 0, down: true }, frontRight: { exists: true, index: 1, down: false },
              rearLeft: { exists: true, index: 2, down: false }, rearRight: { exists: true, index: 3, down: false },
            },
            engineRunning: true, locked: false,
            hasNeon: true, hasCruiseControl: true, hasIndicators: true, hasHeadlights: true,
            indicators: { left: false, right: false, hazard: true },
            cruise: false, headlights: true,
          },
        }), 400);
      }
      if (q.get('showcase') === '1') {
        setTimeout(() => post('openShowcase'), 400);
        const cat = parseInt(q.get('sccat') || '0', 10);
        if (cat > 0) setTimeout(() => {
          for (let i = 0; i < cat; i++) {
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }));
          }
        }, 700);
      }
      if (wantCreator) {
        setTimeout(() => {
          post('openCreator');
          const sel = q.get('sel');
          if (sel) setTimeout(() => APX.creator.select(sel), 200);
          const tab = q.get('tab');
          if (tab) setTimeout(() => {
            const btn = document.querySelector('#cr-rail [data-tab="' + tab + '"]');
            if (btn) btn.click();
          }, 250);
          if (q.get('picker') === '1') setTimeout(() => {
            const chip = document.querySelector('#cr-ins .cr-pick') || document.querySelector('#cr-panel .cr-pick');
            if (chip) chip.click();
          }, 500);
        }, 300);
      }
    }, 60);

    setInterval(() => {
      t += 0.1;
      vitals.stamina = 62 + Math.sin(t / 3) * 30;
      post('status', {
        hp: vitals.hp, armour: vitals.armour, hunger: vitals.hunger, thirst: vitals.thirst,
        stamina: q.get('vit') && q.get('vit').indexOf('stamina') >= 0 ? vitals.stamina : Math.round(vitals.stamina), oxygen: vitals.oxygen, stress: vitals.stress,
        underwater: false,
        talking: Math.sin(t) > 0.4, voiceLevel: 2, radio: 42,
        heading: (t * 12) % 360,
        dead: false,
      });
    }, 100);

    setInterval(() => {
      post('context', {
        street: 'Vespucci Blvd · Alta St', zone: 'Downtown',
        hours: 21, minutes: Math.floor(t / 6) % 60,
        speedZone: 35,
      });
    }, 600);

    if (scene === 'vehicle' || scene === 'bike' || scene === 'plane' || scene === 'boat') {
      const type = scene === 'bike' ? 'bicycle' : scene === 'plane' ? 'plane' : scene === 'boat' ? 'boat' : 'car';
      setInterval(() => {
        const base = scene === 'plane' ? 62 : 24;
        const speed = base + Math.sin(t / 2.2) * (scene === 'plane' ? 18 : 14);
        post('vehicle', {
          type,
          speed: Math.max(0, speed),
          rpm: 0.35 + (Math.sin(t / 2.2) * 0.5 + 0.5) * 0.55,
          fuel: 64, engine: 88,
          seatbelt: Math.sin(t / 8) > -0.6,
          cruise: false,
          indicators: { left: Math.sin(t / 4) > 0.6, right: false, hazard: false },
          lightsOn: true, highbeams: false,
          gear: String(2 + Math.round((Math.sin(t / 2.2) * 0.5 + 0.5) * 3)),
          altitude: 320, agl: 240, heading: Math.round((t * 12) % 360),
          stall: false,
          cadence: 88, bpm: 132,
        });
      }, 100);
    }
  });
})();

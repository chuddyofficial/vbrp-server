// APEX HUD — showcase mode: every model of every widget at once, centred on
// a magenta chroma background (UltraKey-ready — deliberately NOT green so
// keying the background never eats HUD colors). Fully automatic: every
// category holds for exactly AUTO_MS (= the 20.000s voiceover clips) then
// slides sideways into the next, looping. ←/→ still jump manually, ESC exit.
(function () {
  window.APX = window.APX || {};
  const Store = () => APX.Store;
  const clone = (o) => JSON.parse(JSON.stringify(o));

  const AUTO_MS = 10000;    // per-category hold — matches the 10.000s VO clips
  const OUT_MS = 220;       // sideways slide-out before the next category lands
  const SPOT_START = 700;   // spotlight kicks in once the cascade settles
  const SPOT_TAIL = 800;    // calm, settled beat before the slide-out

  const CATS = [
    { id: 'speedo', label: 'SPEEDOMETERS', scale: 0.6, cells: [
      ['classic', 'car'], ['needle', 'car'], ['apex', 'car'], ['ring', 'car'],
      ['arc', 'car'], ['race', 'car'], ['digits', 'car'], ['slim', 'car'],
      ['cycle', 'bicycle'], ['fitness', 'bicycle'], ['bikebar', 'bicycle'],
      ['marine', 'boat'], ['helm', 'boat'], ['regatta', 'boat'],
      ['avionics', 'plane'], ['jethud', 'plane'], ['cockpit', 'plane'], ['loco', 'train'],
    ] },
    { id: 'status', label: 'VITALS', scale: 0.9, archs: ['pills', 'bars', 'segments', 'orbs', 'tiles', 'edge', 'dots', 'glyphs'] },
    { id: 'compass', label: 'COMPASS', scale: 0.95, archs: ['tape', 'strip', 'chip', 'rose', 'degrees'] },
    { id: 'location', label: 'LOCATION', scale: 1, archs: ['card', 'split', 'inline', 'stacked'] },
    { id: 'clock', label: 'CLOCK', scale: 1.1, archs: ['chip', 'block', 'mono'] },
    { id: 'identity', label: 'IDENTITY', scale: 0.9, archs: ['stack', 'dock', 'card', 'strip'] },
    { id: 'voice', label: 'VOICE', scale: 1.2, archs: ['pill', 'orb', 'bars', 'dot'] },
    { id: 'weapon', label: 'WEAPON', scale: 1.1, archs: ['chip', 'card', 'slot', 'minimal'] },
    { id: 'minimap', label: 'MINIMAP FRAMES', scale: 0.7, archs: ['seam', 'hairline', 'corners', 'glow', 'none'] },
    { id: 'speedlimit', label: 'SPEED LIMIT', scale: 1.2, archs: ['eu', 'us', 'chip'] },
  ];

  let root = null;
  let current = 0;
  let cells = [];
  let ticker = null;
  let t = 0;
  let spotTimer = null;
  let spotIdx = -1;
  let autoTimer = null;

  // auto-advance: category holds AUTO_MS total, the slide-out eats the tail
  // so the NEXT category lands exactly on the AUTO_MS boundary (audio sync)
  function stopAuto() {
    clearTimeout(autoTimer);
    autoTimer = null;
    clearTimeout(APX._scOut);
  }
  function armAuto() {
    stopAuto();
    autoTimer = setTimeout(() => slideTo(current + 1, 1), AUTO_MS - OUT_MS);
  }
  function slideTo(idx, dir) {
    stopAuto();
    const grid = root.querySelector('.sc-grid');
    const title = root.querySelector('.sc-title');
    grid.style.setProperty('--scdir', dir || 1);
    grid.classList.add('sc-out');
    title.classList.add('sc-out');
    APX._scOut = setTimeout(() => {
      // snap the grid back without animating the return trip — only the
      // fresh cells animate in (sideways, direction-aware)
      grid.style.transition = 'none';
      grid.classList.remove('sc-out');
      title.classList.remove('sc-out');
      buildCategory(idx);
      void grid.offsetWidth;
      grid.style.transition = '';
    }, OUT_MS);
  }

  // spotlight cycle: each cell takes the stage one by one, in order
  function stopSpot() {
    clearInterval(spotTimer);
    spotTimer = null;
    clearTimeout(APX._scSpotStart);
    if (spotIdx >= 0 && cells[spotIdx] && cells[spotIdx].el) {
      cells[spotIdx].el.classList.remove('sc-spot');
    }
    spotIdx = -1;
    const grid = root && root.querySelector('.sc-grid');
    if (grid) grid.classList.remove('sc-has-spot');
  }
  function startSpot() {
    if (!cells.length) return;
    const grid = root && root.querySelector('.sc-grid');
    if (grid) grid.classList.add('sc-has-spot');
    // ONE lap only: every model gets exactly one moment, the pace stretches
    // so the full pass fits the category's hold — then everything settles
    const avail = AUTO_MS - SPOT_START - SPOT_TAIL;
    const step = Math.max(450, Math.min(2200, Math.floor(avail / cells.length)));
    const advance = () => {
      if (spotIdx >= 0 && cells[spotIdx] && cells[spotIdx].el) {
        cells[spotIdx].el.classList.remove('sc-spot');
      }
      spotIdx++;
      if (spotIdx >= cells.length) { stopSpot(); return; }   // lap complete
      const c = cells[spotIdx];
      if (c && c.el) c.el.classList.add('sc-spot');
    };
    advance();   // first cell takes the stage immediately
    spotTimer = setInterval(advance, step);
  }

  function el(html) {
    const tpl = document.createElement('template');
    tpl.innerHTML = html.trim();
    return tpl.content.firstChild;
  }

  function spSample(type, tt) {
    const osc = Math.sin(tt / 2.2) * 0.5 + 0.5;
    return {
      type: type,
      speed: (type === 'plane' ? 55 : type === 'bicycle' ? 6 : 16) + osc * (type === 'plane' ? 28 : type === 'bicycle' ? 6 : 22),
      rpm: 0.22 + osc * 0.72,
      fuel: 40 + osc * 45, engine: 90,
      seatbelt: Math.sin(tt / 6) > -0.4,
      cruise: false,
      indicators: { left: Math.sin(tt / 3) > 0.55, right: false, hazard: false },
      lightsOn: true, highbeams: false,
      gear: String(1 + Math.round(osc * 4)),
      altitude: 320, agl: Math.round(120 + osc * 240),
      heading: Math.round((tt * 24) % 360),
      stall: type === 'plane' && osc < 0.1,
      cadence: Math.round(55 + osc * 80), bpm: Math.round(100 + osc * 55),
    };
  }

  function vitalsSample(tt) {
    const o = (p, s) => Math.sin(tt / s + p) * 0.5 + 0.5;
    return {
      hp: Math.round(45 + o(0, 4.1) * 50),
      armour: Math.round(25 + o(1.3, 5.3) * 60),
      hunger: Math.round(35 + o(2.6, 6.1) * 55),
      thirst: Math.round(30 + o(3.9, 4.7) * 55),
      stamina: Math.round(30 + o(0.7, 2.3) * 68),
      oxygen: 100,
      stress: Math.round(20 + o(5.1, 7.3) * 45),
      underwater: false,
      talking: Math.sin(tt / 1.6) > 0.3,
      voiceLevel: 1 + Math.floor((tt / 2) % 3),
      radio: 42,
      heading: (tt * 24) % 360, dead: false,
    };
  }

  const STREETS = [
    ['Vespucci Blvd · Alta St', 'Downtown'],
    ['Del Perro Fwy', 'Little Seoul'],
    ['Great Ocean Hwy', 'Pacific Bluffs'],
  ];

  function speedoArchApply(w, arch, type) {
    const cls = APX.speedoClassOf(type);
    if (cls === 'car') w.archetype = arch;
    else if (cls === 'bicycle') w.archBicycle = arch;
    else if (cls === 'boat') w.archBoat = arch;
    else if (cls === 'air') w.archAir = arch;
    else w.archTrain = arch;
  }

  function buildCategory(idx) {
    stopSpot();
    current = (idx + CATS.length) % CATS.length;
    const cat = CATS[current];
    const wd = APX.widgets[cat.id];
    cells = [];

    const title = root.querySelector('.sc-title');
    title.textContent = cat.label;
    title.classList.remove('sc-pop');
    void title.offsetWidth;
    title.classList.add('sc-pop');
    const grid = root.querySelector('.sc-grid');
    grid.innerHTML = '';
    grid.style.setProperty('--scs', cat.scale);
    // safety: whatever happens to the entrance animation, end fully visible
    grid.classList.remove('sc-settled');
    clearTimeout(APX._scSettle);
    APX._scSettle = setTimeout(() => grid.classList.add('sc-settled'), 1500);

    const base = clone(Store().get('widgets.' + cat.id));
    base.on = true;
    base.opts = base.opts || {};

    const list = cat.cells || cat.archs.map((a) => [a, null]);
    let cellNo = 0;
    for (const [arch, type] of list) {
      const cell = el('<div class="sc-cell"><div class="sc-inner"></div><span class="sc-label mono">' + arch.toUpperCase() + '</span></div>');
      cell.style.animationDelay = (cellNo * 16) + 'ms';
      grid.appendChild(cell);
      const inner = cell.querySelector('.sc-inner');
      // negative delay = start mid-cycle: cells float out of phase from frame 1
      inner.style.animationDelay = '-' + ((cellNo * 0.73) % 3.8).toFixed(2) + 's';
      cellNo++;

      const w = clone(base);
      if (cat.id === 'speedo') {
        speedoArchApply(w, arch, type);
        wd.lastType = type;
      } else {
        w.archetype = arch;
        wd._arch = arch;
      }
      wd.build(inner, w);
      // minimap frames get a fake map backdrop so they read on chroma
      if (cat.id === 'minimap') {
        const mm = inner.querySelector('.mm');
        if (mm && !mm.querySelector('.mm-mock')) {
          mm.insertAdjacentHTML('beforeend', '<div class="mm-mock"></div>');
        }
      }
      cells.push({
        refs: wd.refs, arch: arch, type: type,
        host: inner, w: w, labelEl: cell.querySelector('.sc-label'),
        el: cell,
      });
    }
    if (cat.id !== 'speedo') wd._arch = null;

    // the one-by-one zoom pass starts once the entrance cascade settles
    APX._scSpotStart = setTimeout(startSpot, SPOT_START);

    // progress underline: fills over the category's hold, then it slides on
    const prog = root.querySelector('.sc-prog');
    if (prog) {
      prog.style.transition = 'none';
      prog.style.width = '0%';
      void prog.offsetWidth;
      prog.style.transition = 'width ' + AUTO_MS + 'ms linear';
      prog.style.width = '100%';
    }
    armAuto();
  }

  function tick() {
    t += 0.1;
    const cat = CATS[current];
    const wd = APX.widgets[cat.id];
    let i = 0;
    for (const cell of cells) {
      i++;
      const tt = t + i * 0.9;   // per-cell phase: every model moves distinctly
      try {
        // self-heal: if anything wiped this cell's DOM or refs, rebuild it
        if (!cell.refs || !cell.refs.root || !cell.refs.root.isConnected) {
          if (cat.id === 'speedo') { wd.lastType = cell.type || 'car'; }
          else { wd._arch = cell.arch; }
          cell.host.innerHTML = '';
          wd.build(cell.host, cell.w);
          cell.refs = wd.refs;
          if (cat.id === 'minimap') {
            const mm = cell.host.querySelector('.mm');
            if (mm && !mm.querySelector('.mm-mock')) {
              mm.insertAdjacentHTML('beforeend', '<div class="mm-mock"></div>');
            }
          }
        }
        wd.refs = cell.refs;
        if (cat.id === 'speedo') {
          wd.lastType = cell.type;
          wd.update(spSample(cell.type, tt));
        } else if (cat.id === 'status') {
          wd._arch = cell.arch;
          wd.update(vitalsSample(tt));
        } else if (cat.id === 'compass') {
          wd._arch = cell.arch;
          wd.heading = (tt * 24) % 360;
          wd.shown = wd.heading;
          wd.applyFrame();
          wd.setStreet && wd.setStreet('Vespucci Blvd · Alta St');
        } else if (cat.id === 'location') {
          const st = STREETS[Math.floor(tt / 4) % STREETS.length];
          wd.update({ street: st[0], zone: st[1] });
        } else if (cat.id === 'clock') {
          wd.update({ hours: (21 + Math.floor(tt / 30)) % 24, minutes: Math.floor(tt * 2) % 60 });
        } else if (cat.id === 'identity') {
          wd.update({
            id: 214, job: 'LSPD (Captain)',
            bank: 159073 + Math.floor(tt * 197) % 9000,
            cash: 992819 - Math.floor(tt * 83) % 4000,
          });
        } else if (cat.id === 'voice') {
          wd.update({ talking: Math.sin(tt / 1.6) > 0.3, voiceLevel: 1 + Math.floor((tt / 2) % 3), radio: 42 });
        } else if (cat.id === 'weapon') {
          wd.update({ equipped: true, label: 'Combat Pistol', clip: 15 - (Math.floor(tt * 2) % 15), reserve: 84 });
        } else if (cat.id === 'speedlimit') {
          wd.update({ limit: [30, 50, 80][Math.floor(tt / 3) % 3], over: Math.sin(tt / 2) > 0.4 });
        }
      } catch (e) {
        // one bad cell must NEVER freeze the rest — and the label becomes
        // the diagnosis so a single screenshot tells us what broke
        if (cell.labelEl && !cell.labelEl.classList.contains('sc-err')) {
          cell.labelEl.classList.add('sc-err');
          cell.labelEl.textContent = String((e && e.message) || e).slice(0, 44);
        }
      }
    }
    if (cat.id === 'status' || cat.id === 'compass') wd._arch = null;
  }

  APX.showcase = {
    savedLast: null,
    open() {
      // CRITICAL: if the player opens the showcase INSIDE a vehicle,
      // speedo.last holds real 'car' data — every non-car cell build would
      // then end with update(last) → type mismatch → rebuild into the live
      // widget, stealing that cell's refs (cells frozen at 0). Clear it.
      const sp = APX.widgets.speedo;
      if (sp) {
        this.savedLast = sp.last;
        sp.last = null;
      }
      if (!root) {
        root = el(
          '<div id="showcase" hidden>' +
          '<div class="sc-bar">' +
          '<span class="kcap mono">◄</span>' +
          '<span class="sc-title mono"></span>' +
          '<span class="kcap mono">►</span>' +
          '<span class="sc-sep"></span>' +
          '<span class="sc-auto mono">AUTO</span>' +
          '<span class="sc-hint mono">ESC</span>' +
          '<span class="sc-progtrack"><i class="sc-prog"></i></span>' +
          '</div>' +
          '<div class="sc-grid"></div>' +
          '</div>');
        document.body.appendChild(root);
      }
      APX.runtime.showcaseOpen = true;
      root.hidden = false;
      buildCategory(current);
      clearInterval(ticker);
      ticker = setInterval(tick, 100);
    },
    close(fromLua) {
      APX.runtime.showcaseOpen = false;
      stopSpot();
      stopAuto();
      clearInterval(ticker);
      ticker = null;
      if (root) root.hidden = true;
      const sp = APX.widgets.speedo;
      if (sp) {
        sp.last = this.savedLast;   // resume live vehicle data seamlessly
        this.savedLast = null;
      }
      APX.renderAll();   // restore the real widgets' refs and DOM
      if (!fromLua) APX.nui('closeShowcase');
    },
  };

  document.addEventListener('keydown', (e) => {
    if (!APX.runtime.showcaseOpen) return;
    if (e.key === 'ArrowRight') { e.preventDefault(); slideTo(current + 1, 1); }
    else if (e.key === 'ArrowLeft') { e.preventDefault(); slideTo(current - 1, -1); }
    else if (e.key === 'Escape') { e.preventDefault(); APX.showcase.close(); }
  });
})();

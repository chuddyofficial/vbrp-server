(function () {
  'use strict';

  var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'vbrp-lockpick';

  // geometry (rem)
  var SLOT_H = 18, KEY_H = 5, DRV_H = 4, MAX_LIFT = 8, SET_LIFT = 5;

  var $ = function (id) { return document.getElementById(id); };
  var rootEl = $('root'), panelEl = $('panel'), pinsEl = $('pins'), lockEl = $('lock'), pickWrap = $('pickWrap');
  var plugEl = $('plug'), flashEl = $('flash');
  var titleEl = $('title'), tierEl = $('tier'), dotsEl = $('pinDots');
  var durFill = $('durFill'), timeFill = $('timeFill'), timeTxt = $('timeTxt'), timeStat = $('timeStat');
  var resultEl = $('result'), resTitle = $('resTitle'), resSub = $('resSub'), tipEl = $('tip');

  var S = null;        // game state, null when idle
  var rafId = 0;
  var remPx = 16;
  var keys = { space: false, mouse: false };

  function clamp(v, a, b) { return v < a ? a : (v > b ? b : v); }
  function rnd(a, b) { return a + Math.random() * (b - a); }
  function post(name, data) {
    try {
      fetch('https://' + RES + '/' + name, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {})
      }).catch(function () {});
    } catch (e) {}
  }

  /* ---------------------------------------------------------------- audio */
  var AC = null, master = null, creak = null;

  function ensureAudio(volume) {
    try {
      if (!AC) {
        var Ctx = window.AudioContext || window.webkitAudioContext;
        if (!Ctx) return;
        AC = new Ctx();
        master = AC.createGain();
        master.connect(AC.destination);
      }
      if (AC.state === 'suspended') AC.resume();
      master.gain.value = clamp(volume == null ? 0.5 : volume, 0, 1);
    } catch (e) { AC = null; }
  }

  function noiseBuffer(sec) {
    var len = Math.floor(AC.sampleRate * sec);
    var buf = AC.createBuffer(1, len, AC.sampleRate);
    var d = buf.getChannelData(0);
    for (var i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / len);
    return buf;
  }

  function startCreak() {
    if (!AC || creak) return;
    try {
      var osc = AC.createOscillator();
      osc.type = 'sawtooth';
      osc.frequency.value = 90;
      var lp = AC.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = 700;
      var g = AC.createGain();
      g.gain.value = 0;
      var lfo = AC.createOscillator();
      lfo.frequency.value = 9;
      var lfoG = AC.createGain();
      lfoG.gain.value = 0;
      lfo.connect(lfoG);
      lfoG.connect(g.gain);
      osc.connect(lp); lp.connect(g); g.connect(master);
      osc.start(); lfo.start();
      creak = { osc: osc, lfo: lfo, lfoG: lfoG, g: g, lp: lp };
    } catch (e) { creak = null; }
  }

  function setCreak(level, p, tremble) {
    if (!AC || !creak) return;
    var t = AC.currentTime;
    try {
      creak.g.gain.setTargetAtTime(level * 0.09, t, 0.04);
      creak.osc.frequency.setTargetAtTime(70 + p * 150 + tremble * 40, t, 0.05);
      creak.lp.frequency.setTargetAtTime(500 + p * 900, t, 0.05);
      creak.lfo.frequency.setTargetAtTime(7 + tremble * 14, t, 0.05);
      creak.lfoG.gain.setTargetAtTime(tremble * 0.06, t, 0.05);
    } catch (e) {}
  }

  function stopCreak() {
    if (!creak) return;
    try { creak.osc.stop(); creak.lfo.stop(); } catch (e) {}
    try { creak.osc.disconnect(); creak.g.disconnect(); } catch (e) {}
    creak = null;
  }

  function sndClick() {
    if (!AC) return;
    try {
      var t = AC.currentTime;
      var o = AC.createOscillator(); o.type = 'square';
      o.frequency.setValueAtTime(1700, t); o.frequency.exponentialRampToValueAtTime(800, t + 0.06);
      var g = AC.createGain(); g.gain.setValueAtTime(0.22, t); g.gain.exponentialRampToValueAtTime(0.001, t + 0.09);
      o.connect(g); g.connect(master); o.start(t); o.stop(t + 0.1);
      var o2 = AC.createOscillator(); o2.type = 'sine';
      o2.frequency.setValueAtTime(190, t); o2.frequency.exponentialRampToValueAtTime(80, t + 0.12);
      var g2 = AC.createGain(); g2.gain.setValueAtTime(0.35, t); g2.gain.exponentialRampToValueAtTime(0.001, t + 0.14);
      o2.connect(g2); g2.connect(master); o2.start(t); o2.stop(t + 0.15);
    } catch (e) {}
  }

  function sndBend() {
    if (!AC) return;
    try {
      var t = AC.currentTime;
      var o = AC.createOscillator(); o.type = 'triangle';
      o.frequency.setValueAtTime(520, t); o.frequency.exponentialRampToValueAtTime(140, t + 0.35);
      var g = AC.createGain(); g.gain.setValueAtTime(0.3, t); g.gain.exponentialRampToValueAtTime(0.001, t + 0.38);
      o.connect(g); g.connect(master); o.start(t); o.stop(t + 0.4);
    } catch (e) {}
  }

  function sndSnap() {
    if (!AC) return;
    try {
      var t = AC.currentTime;
      var n = AC.createBufferSource(); n.buffer = noiseBuffer(0.25);
      var hp = AC.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 1800;
      var gn = AC.createGain(); gn.gain.setValueAtTime(0.7, t); gn.gain.exponentialRampToValueAtTime(0.001, t + 0.22);
      n.connect(hp); hp.connect(gn); gn.connect(master); n.start(t);
      var o = AC.createOscillator(); o.type = 'sawtooth';
      o.frequency.setValueAtTime(900, t); o.frequency.exponentialRampToValueAtTime(90, t + 0.3);
      var g = AC.createGain(); g.gain.setValueAtTime(0.25, t); g.gain.exponentialRampToValueAtTime(0.001, t + 0.32);
      o.connect(g); g.connect(master); o.start(t); o.stop(t + 0.35);
    } catch (e) {}
  }

  function sndOpen() {
    if (!AC) return;
    try {
      var t = AC.currentTime;
      [660, 880, 1320].forEach(function (f, i) {
        var o = AC.createOscillator(); o.type = 'sine'; o.frequency.value = f;
        var g = AC.createGain();
        g.gain.setValueAtTime(0.0001, t + i * 0.09);
        g.gain.exponentialRampToValueAtTime(0.22, t + i * 0.09 + 0.02);
        g.gain.exponentialRampToValueAtTime(0.001, t + i * 0.09 + 0.35);
        o.connect(g); g.connect(master); o.start(t + i * 0.09); o.stop(t + i * 0.09 + 0.4);
      });
    } catch (e) {}
  }

  /* ----------------------------------------------------------------- build */
  function shuffle(a) {
    for (var i = a.length - 1; i > 0; i--) {
      var j = Math.floor(Math.random() * (i + 1));
      var t = a[i]; a[i] = a[j]; a[j] = t;
    }
    return a;
  }

  function build(cfg) {
    pinsEl.innerHTML = '';
    dotsEl.innerHTML = '';
    var pins = [];
    var order = [];
    for (var i = 0; i < cfg.pins; i++) order.push(i);
    shuffle(order);

    for (var k = 0; k < cfg.pins; k++) {
      var el = document.createElement('div');
      el.className = 'pin';
      var mark = document.createElement('div'); mark.className = 'mark';
      var slot = document.createElement('div'); slot.className = 'slot';
      var spring = document.createElement('div'); spring.className = 'spring';
      var drv = document.createElement('div'); drv.className = 'drv';
      var key = document.createElement('div'); key.className = 'key';
      slot.appendChild(spring); slot.appendChild(drv); slot.appendChild(key);
      var num = document.createElement('div'); num.className = 'pinNum'; num.textContent = String(k + 1);
      el.appendChild(mark); el.appendChild(slot); el.appendChild(num);
      pinsEl.appendChild(el);

      var start = rnd(0.30, Math.max(0.31, 0.92 - cfg.sweet - cfg.over));
      pins.push({
        el: el, spring: spring, drv: drv, key: key,
        s: start, e: start + cfg.sweet,
        p: 0, shown: 0, set: false, hold: 0, setAnim: 0
      });

      var dot = document.createElement('i');
      dotsEl.appendChild(dot);
    }
    return { pins: pins, order: order };
  }

  /* ------------------------------------------------------------- game flow */
  function tip(msg, ms) {
    if (!S) return;
    var now = performance.now();
    if (S.tipUntil && now < S.tipUntil && !msg.force) { /* keep current */ }
    tipEl.textContent = msg;
    S.tipUntil = now + (ms || 1800);
  }

  function start(msg) {
    if (S) return;
    ensureAudio(msg.volume);
    remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;

    var cfg = {};
    var src = msg.cfg || {};
    ['pins', 'sweet', 'hold', 'rise', 'catch', 'zone', 'over', 'fall', 'wrongCost', 'time', 'hint', 'showBinding'].forEach(function (k) { cfg[k] = src[k]; });
    cfg.pins = clamp(parseInt(cfg.pins, 10) || 4, 1, 8);
    cfg.sweet = clamp(Number(cfg.sweet) || 0.15, 0.03, 0.5);
    cfg.hold = clamp(Number(cfg.hold) || 0.5, 0.1, 3);
    cfg.rise = clamp(Number(cfg.rise) || 0.8, 0.2, 3);
    cfg.catch = clamp(Number(cfg.catch) || 0.4, 0.05, 1);
    cfg.zone = clamp(Number(cfg.zone) || 0.15, 0.03, 0.4);
    cfg.over = clamp(Number(cfg.over) || 0.04, 0.005, 0.2);
    cfg.fall = clamp(Number(cfg.fall) || 0.95, 0.2, 4);
    cfg.wrongCost = clamp(Number(cfg.wrongCost) || 25, 1, 100);
    cfg.time = Number(cfg.time) > 0 ? Number(cfg.time) : 0;
    if (msg.time != null && Number(msg.time) >= 0) cfg.time = Number(msg.time);
    cfg.hint = !!cfg.hint;
    cfg.showBinding = !!cfg.showBinding;

    var b = build(cfg);
    var maxDur = clamp(Number(msg.durability) || 100, 20, 400);

    S = {
      cfg: cfg, pins: b.pins, order: b.order, bindIdx: 0,
      sel: 0, pickX: 0, pickY: 0, pickRot: 0,
      dur: maxDur, maxDur: maxDur,
      tLeft: cfg.time, elapsed: 0, last: performance.now(),
      ended: false, shakeAmp: 0, tipUntil: 0, pressing: false, lastLoose: 0
    };
    S.pickX = null;

    var tierName = String(msg.tier || 'medium').toLowerCase();
    tierEl.textContent = tierName.toUpperCase();
    tierEl.className = 'chip t-' + tierName.replace(/[^a-z]/g, '');
    titleEl.textContent = (typeof msg.label === 'string' && msg.label.length) ? msg.label.slice(0, 28).toUpperCase() : 'LOCKPICK';
    timeStat.style.display = cfg.time > 0 ? '' : 'none';
    plugEl.className = '';
    resultEl.className = 'hidden';
    flashEl.className = '';
    rootEl.className = '';
    durFill.className = '';
    keys.space = false; keys.mouse = false;
    tipEl.textContent = cfg.showBinding
      ? 'The marked pin is binding. Push it slowly and feel for the shake.'
      : 'Find the binding pin by feel. Loose pins move freely, the binding pin resists.';
    S.tipUntil = performance.now() + 4500;

    refreshPins(true);
    startCreak();
    cancelAnimationFrame(rafId);
    rafId = requestAnimationFrame(frame);
  }

  function bindingPin() {
    if (!S || S.bindIdx >= S.order.length) return -1;
    return S.order[S.bindIdx];
  }

  function refreshPins(initial) {
    var bi = bindingPin();
    for (var i = 0; i < S.pins.length; i++) {
      var pin = S.pins[i];
      var cls = 'pin';
      if (i === S.sel) cls += ' sel';
      if (pin.set) cls += ' done';
      if (S.cfg.showBinding && i === bi) cls += ' bind';
      if (pin.bentUntil && performance.now() < pin.bentUntil) cls += ' bent';
      if (S.cfg.hint && !pin.set && i === bi && pin.p >= pin.s && pin.p <= pin.e) cls += ' glow';
      if (pin.el.className !== cls) pin.el.className = cls;
    }
    var dots = dotsEl.children;
    for (var d = 0; d < dots.length; d++) {
      var on = S.pins[d] && S.pins[d].set;
      dots[d].className = on ? 'on' : '';
    }
  }

  function selectPin(i) {
    if (!S || S.ended) return;
    i = clamp(i, 0, S.pins.length - 1);
    if (i !== S.sel) S.sel = i;
  }

  function nearestPin(clientX) {
    var best = 0, bd = 1e9;
    for (var i = 0; i < S.pins.length; i++) {
      var r = S.pins[i].el.getBoundingClientRect();
      var c = r.left + r.width / 2;
      var d = Math.abs(clientX - c);
      if (d < bd) { bd = d; best = i; }
    }
    return best;
  }

  function frame(now) {
    if (!S) return;
    var dt = Math.min(0.05, Math.max(0.001, (now - S.last) / 1000));
    S.last = now;
    if (!S.ended) update(dt);
    render(dt);
    rafId = requestAnimationFrame(frame);
  }

  function update(dt) {
    var cfg = S.cfg;
    S.elapsed += dt;
    var pushing = keys.space || keys.mouse;
    S.pressing = pushing;

    if (cfg.time > 0) {
      S.tLeft -= dt;
      if (S.tLeft <= 0) { S.tLeft = 0; finish(false, 'timeout'); return; }
    }

    var bi = bindingPin();
    var feel = 0;     // 0..1 how hard the selected pin resists
    var inWin = false;

    for (var i = 0; i < S.pins.length; i++) {
      var pin = S.pins[i];
      if (pin.set) continue;
      var active = (i === S.sel) && pushing;
      var isBind = (i === bi);
      var inside = isBind && pin.p >= pin.s && pin.p <= pin.e;
      var zoneStart = pin.s - cfg.zone;

      if (active) {
        var rate = cfg.rise;
        if (isBind) {
          if (pin.p >= pin.s) rate = cfg.rise * cfg.catch;
          else if (pin.p > zoneStart) {
            var prog = (pin.p - zoneStart) / cfg.zone;
            rate = cfg.rise * (1 - (1 - cfg.catch) * 0.8 * prog);
          }
        } else {
          rate = cfg.rise * 1.5;
        }
        pin.p = clamp(pin.p + rate * dt, 0, 1);
      } else {
        var fall = cfg.fall * (inside ? 0.5 : 1);
        pin.p = clamp(pin.p - fall * dt, 0, 1);
      }

      if (isBind) {
        inside = pin.p >= pin.s && pin.p <= pin.e;
        if (inside) pin.hold += dt; else pin.hold = Math.max(0, pin.hold - dt * 1.5);

        if (pin.p > pin.e + cfg.over) {
          bend(pin);
          if (S.ended) return;
        } else if (pin.hold >= cfg.hold) {
          setPin(pin, i);
          if (S.ended) return;
          continue;
        }

        if (i === S.sel) {
          var f = clamp((pin.p - zoneStart) / (pin.e - zoneStart), 0, 1);
          feel = inside ? 1 : f * f;
          inWin = inside;
        }
      }
    }

    // feedback strength for the selected pin
    var targetShake = pushing ? feel : feel * 0.35;
    S.shakeAmp += (targetShake - S.shakeAmp) * Math.min(1, dt * 14);

    var sp = S.pins[S.sel];
    if (sp && !sp.set) {
      setCreak(pushing ? (0.25 + 0.75 * Math.max(feel, sp.p * 0.4)) : 0, sp.p, inWin ? 1 : feel * 0.4);
      if (pushing && sp !== S.pins[bi] && sp.p > 0.85 && performance.now() - S.lastLoose > 3500) {
        S.lastLoose = performance.now();
        tip('This pin is loose. Try another one.', 1800);
      }
    } else {
      setCreak(0, 0, 0);
    }
  }

  function bend(pin) {
    var cfg = S.cfg;
    S.dur -= cfg.wrongCost;
    pin.p = 0;
    pin.hold = 0;
    pin.bentUntil = performance.now() + 350;
    S.shakeAmp = 1.4;
    flashEl.className = '';
    void flashEl.offsetWidth;
    flashEl.className = 'bad';
    plugEl.classList.remove('jam');
    void plugEl.offsetWidth;
    plugEl.classList.add('jam');
    if (S.dur <= 0) {
      S.dur = 0;
      sndSnap();
      finish(false, 'snap');
    } else {
      sndBend();
      tip('The pick bent! Ease off sooner.', 1800);
    }
  }

  function setPin(pin, idx) {
    pin.set = true;
    pin.p = pin.s + (pin.e - pin.s) / 2;
    S.bindIdx++;
    sndClick();
    var left = S.pins.length - S.bindIdx;
    if (left <= 0) {
      finish(true, 'success');
    } else {
      tip('Pin set. ' + left + ' to go.', 1500);
      // jump selection to next unset pin when current one is done
      if (S.sel === idx) {
        for (var d = 1; d < S.pins.length; d++) {
          var n = idx + d;
          if (n < S.pins.length && !S.pins[n].set) { S.sel = n; break; }
          n = idx - d;
          if (n >= 0 && !S.pins[n].set) { S.sel = n; break; }
        }
      }
    }
  }

  function finish(success, reason) {
    if (!S || S.ended) return;
    S.ended = true;
    stopCreak();
    refreshPins();

    var title, sub, cls;
    if (success) {
      title = 'UNLOCKED'; sub = 'All pins set'; cls = 'ok';
      plugEl.classList.add('open');
      sndOpen();
    } else if (reason === 'snap') {
      title = 'PICK SNAPPED'; sub = 'Too much pressure'; cls = 'fail';
    } else if (reason === 'timeout') {
      title = 'TOO SLOW'; sub = 'Out of time'; cls = 'fail';
      sndBend();
    } else if (reason === 'cancel') {
      title = 'CANCELLED'; sub = 'You put the pick away'; cls = 'cancel';
    } else {
      title = 'FAILED'; sub = ''; cls = 'fail';
    }
    resTitle.textContent = title;
    resSub.textContent = sub;
    resultEl.className = cls;
    var delay = reason === 'cancel' ? 250 : 1250;
    var elapsed = S.elapsed;
    var dur = S.dur;
    var state = S;
    setTimeout(function () {
      if (S !== state) return; // already stopped by Lua
      rootEl.className = 'leaving';
      post('done', { success: success, reason: reason, elapsed: elapsed, durability: dur });
    }, delay);
  }

  function hardStop() {
    stopCreak();
    cancelAnimationFrame(rafId);
    S = null;
    keys.space = false; keys.mouse = false;
    rootEl.className = 'hidden';
  }

  /* ---------------------------------------------------------------- render */
  function render() {
    var cfg = S.cfg;
    var bi = bindingPin();
    refreshPins();

    var shake = S.shakeAmp;
    var t = performance.now() / 1000;
    var shx = Math.sin(t * 83) * shake * 0.22 * remPx + Math.sin(t * 131) * shake * 0.1 * remPx;
    var shy = Math.cos(t * 97) * shake * 0.1 * remPx;

    for (var i = 0; i < S.pins.length; i++) {
      var pin = S.pins[i];
      var target = pin.set ? SET_LIFT : pin.p * MAX_LIFT;
      pin.shown += (target - pin.shown) * (pin.set ? 0.35 : 0.6);
      var liftPx = pin.shown * remPx;
      var jitter = (i === S.sel && !pin.set) ? shx * 0.5 : 0;
      pin.key.style.transform = 'translate(' + jitter.toFixed(2) + 'px,' + (-liftPx).toFixed(2) + 'px)';
      pin.drv.style.transform = 'translate(' + jitter.toFixed(2) + 'px,' + (-liftPx).toFixed(2) + 'px)';
      var sh = Math.max(0.5, SLOT_H - KEY_H - DRV_H - pin.shown - 0.3);
      pin.spring.style.height = sh.toFixed(2) + 'rem';
    }

    // pick follows the selected pin
    var sel = S.pins[S.sel];
    var tx = pinsEl.offsetLeft + sel.el.offsetLeft + sel.el.offsetWidth / 2;
    if (S.pickX === null) S.pickX = tx;
    S.pickX += (tx - S.pickX) * 0.28;
    var lift = (sel.set ? SET_LIFT : sel.p * MAX_LIFT) * remPx;
    var pushing = S.pressing && !sel.set;
    var tgtY = -(sel.shown * remPx);
    S.pickY += (tgtY - S.pickY) * 0.6;
    var rot = (pushing ? -2.5 : 0) + shake * 1.4 * Math.sin(t * 70);
    S.pickRot += (rot - S.pickRot) * 0.3;
    pickWrap.style.transform = 'translate(' + (S.pickX + shx).toFixed(2) + 'px,' + (S.pickY + shy).toFixed(2) + 'px) rotate(' + S.pickRot.toFixed(2) + 'deg)';

    lockEl.style.transform = 'translate(' + (shx * 0.25).toFixed(2) + 'px,' + (shy * 0.25).toFixed(2) + 'px)';

    // HUD
    var dpct = clamp(S.dur / S.maxDur, 0, 1) * 100;
    durFill.style.width = dpct.toFixed(1) + '%';
    durFill.className = dpct < 25 ? 'crit' : (dpct < 55 ? 'warn' : '');
    if (cfg.time > 0) {
      var tp = clamp(S.tLeft / cfg.time, 0, 1) * 100;
      timeFill.style.width = tp.toFixed(1) + '%';
      timeFill.className = tp < 20 ? 'low' : '';
      timeTxt.textContent = Math.ceil(S.tLeft) + 's';
    }
    if (S.tipUntil && performance.now() > S.tipUntil && !S.ended) {
      S.tipUntil = 0;
      tipEl.textContent = 'Feather the pressure to hold the pin in its sweet spot.';
    }
  }

  /* ---------------------------------------------------------------- input */
  document.addEventListener('keydown', function (e) {
    if (!S) return;
    var k = e.key;
    if (k === 'Escape' || k === 'Backspace') {
      e.preventDefault();
      if (!S.ended) finish(false, 'cancel');
      return;
    }
    if (S.ended) return;
    if (k === 'a' || k === 'A' || k === 'ArrowLeft') { e.preventDefault(); if (!e.repeat) selectPin(S.sel - 1); }
    else if (k === 'd' || k === 'D' || k === 'ArrowRight') { e.preventDefault(); if (!e.repeat) selectPin(S.sel + 1); }
    else if (k === ' ' || k === 'Spacebar') { e.preventDefault(); keys.space = true; }
  });

  document.addEventListener('keyup', function (e) {
    if (!S) return;
    if (e.key === ' ' || e.key === 'Spacebar') keys.space = false;
  });

  document.addEventListener('mousemove', function (e) {
    if (!S || S.ended) return;
    selectPin(nearestPin(e.clientX));
  });

  document.addEventListener('mousedown', function (e) {
    if (!S || S.ended) return;
    if (e.button === 0) { keys.mouse = true; selectPin(nearestPin(e.clientX)); }
    ensureAudio(AC && master ? master.gain.value : 0.5);
  });

  document.addEventListener('mouseup', function (e) {
    if (e.button === 0) keys.mouse = false;
  });

  document.addEventListener('contextmenu', function (e) { e.preventDefault(); });
  window.addEventListener('blur', function () { keys.space = false; keys.mouse = false; });

  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || typeof d !== 'object') return;
    if (d.action === 'start') {
      if (S) hardStop();
      start(d);
    } else if (d.action === 'stop') {
      hardStop();
    }
  });

  // exposed for the offline preview page only
  window.__lp = {
    state: function () { return S; },
    press: function (v) { keys.space = !!v; },
    select: function (i) { selectPin(i); },
    step: function (dt) { if (S && !S.ended) update(dt); }
  };
})();

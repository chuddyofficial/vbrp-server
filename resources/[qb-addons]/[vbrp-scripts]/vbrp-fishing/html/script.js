// vbrp-fishing reel mini-game (cosmetic: the catch itself is decided by the server)
(function () {
  'use strict';
  var root = document.getElementById('fish');
  var title = document.getElementById('fishTitle');
  var track = document.getElementById('track');
  var zone = document.getElementById('zone');
  var marker = document.getElementById('marker');
  var pips = document.getElementById('pips');
  var hint = document.getElementById('fishHint');

  var state = null;       // active reel state
  var raf = 0;

  function resName() {
    try { return GetParentResourceName(); } catch (e) { return 'vbrp-fishing'; }
  }

  function post(name, data) {
    try {
      fetch('https://' + resName() + '/' + name, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {})
      }).catch(function () {});
    } catch (e) { /* ignore */ }
  }

  function setClass(c) {
    root.className = 'fish' + (c ? ' ' + c : '');
  }

  function renderPips() {
    pips.innerHTML = '';
    if (!state) return;
    for (var i = 0; i < state.rounds; i++) {
      var p = document.createElement('div');
      p.className = 'pip' + (state.results[i] === true ? ' hit' : (state.results[i] === false ? ' miss' : ''));
      pips.appendChild(p);
    }
  }

  function newZone() {
    var w = state.zoneW;
    var left = 8 + Math.random() * (100 - 16 - w);
    state.zoneL = left;
    zone.style.width = w + '%';
    zone.style.left = left + '%';
  }

  function finish(ok) {
    if (!state) return;
    var s = state;
    state = null;
    cancelAnimationFrame(raf);
    setClass(ok ? 'won' : 'lost');
    title.textContent = ok ? 'Hooked!' : 'It got away...';
    hint.textContent = '';
    post('reelDone', { ok: ok === true });
    setTimeout(function () { if (!state) root.classList.add('hidden'); }, 900);
  }

  function frame(now) {
    if (!state) return;
    var t = now - state.t0;
    if (t >= state.ms) {
      // time is up: whatever hits we have decide it
      finish(state.hits >= state.need);
      return;
    }
    // triangle wave 0..100 with a period that gets quicker each round
    var period = state.sweepMs;
    var ph = ((now - state.sweepStart) % period) / period;
    var pos = ph < 0.5 ? ph * 2 : (1 - ph) * 2;
    state.pos = pos * 100;
    marker.style.left = 'calc(' + state.pos + '% - 2px)';
    raf = requestAnimationFrame(frame);
  }

  function startReel(ms, rounds) {
    ms = Math.max(1500, Math.min(ms || 4500, 12000));
    rounds = Math.max(1, Math.min(rounds || 3, 5));
    state = {
      ms: ms, rounds: rounds, need: Math.ceil(rounds * 0.6), hits: 0, results: [],
      zoneW: 24, zoneL: 40, pos: 0, sweepMs: 1100,
      t0: performance.now(), sweepStart: performance.now()
    };
    setClass('bite');
    title.textContent = 'Fish on! Reel it in!';
    hint.innerHTML = '<span class="kbd">E</span> when the marker is in the green zone';
    newZone();
    renderPips();
    root.classList.remove('hidden');
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(frame);
  }

  function press() {
    if (!state) return;
    var hit = state.pos >= state.zoneL && state.pos <= state.zoneL + state.zoneW;
    state.results.push(hit);
    if (hit) state.hits++;
    renderPips();
    if (state.results.length >= state.rounds) {
      finish(state.hits >= state.need);
      return;
    }
    state.zoneW = Math.max(14, state.zoneW - 3);
    state.sweepMs = Math.max(650, state.sweepMs - 150);
    state.sweepStart = performance.now();
    newZone();
  }

  window.addEventListener('message', function (ev) {
    var d = ev.data || {};
    switch (d.type) {
      case 'wait':
        state = null; cancelAnimationFrame(raf);
        setClass('');
        title.textContent = d.text || 'Waiting for a bite...';
        hint.textContent = 'Stay put. Press X to reel in early.';
        marker.style.left = '0';
        pips.innerHTML = '';
        zone.style.width = '0';
        root.classList.remove('hidden');
        break;
      case 'reel':
        startReel(Number(d.ms), Number(d.rounds));
        break;
      case 'press':
        press();
        break;
      case 'hide':
        state = null; cancelAnimationFrame(raf);
        root.classList.add('hidden');
        break;
    }
  });
})();

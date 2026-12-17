(function () {
  var app = document.getElementById('app');
  var state = null;
  var resetAt = 0;

  function post(name, data) {
    try {
      fetch('https://' + (typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'vbrp-rewards') + '/' + name, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {})
      });
    } catch (e) {}
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }

  function rewardLine(r) {
    var d = el('div', 'r' + (r.kind === 'coins' ? ' coin' : ''));
    var b = el('b', '', (r.kind === 'xp' ? '+' : r.amount > 0 ? '' : '') + (r.kind === 'xp' ? r.amount : r.amount + 'x'));
    d.appendChild(b);
    d.appendChild(document.createTextNode(' ' + r.label));
    return d;
  }

  function fmtPlay(s) {
    var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60);
    return h + 'h ' + m + 'm';
  }

  function pad(n) { return (n < 10 ? '0' : '') + n; }

  function tickReset() {
    var left = Math.max(0, Math.floor((resetAt - Date.now()) / 1000));
    document.getElementById('reset').textContent = pad(Math.floor(left / 3600)) + ':' + pad(Math.floor((left % 3600) / 60)) + ':' + pad(left % 60);
  }
  setInterval(tickReset, 1000);

  function render() {
    if (!state) return;
    resetAt = Date.now() + state.resetIn * 1000;
    tickReset();
    document.getElementById('streak').textContent = 'Streak ' + state.streak + (state.streak === 1 ? ' day' : ' days');
    var days = document.getElementById('days');
    days.textContent = '';
    state.days.forEach(function (d) {
      var c = el('div', 'day ' + d.state);
      c.appendChild(el('div', 'dn', 'Day ' + d.day));
      d.rewards.forEach(function (r) { c.appendChild(rewardLine(r)); });
      c.appendChild(el('div', 'tag', d.state === 'claimed' ? 'Claimed' : d.state === 'today' ? 'Today' : 'Locked'));
      days.appendChild(c);
    });
    var btn = document.getElementById('claim');
    btn.disabled = !state.canClaim;
    btn.textContent = state.canClaim ? "Claim today's reward" : 'Claimed - come back after the reset';

    document.getElementById('play').textContent = fmtPlay(state.playSeconds);
    var ms = document.getElementById('ms');
    ms.textContent = '';
    var next = null, prevH = 0, maxH = 0;
    state.milestones.forEach(function (m) {
      maxH = m.hours;
      if (!next && state.playSeconds < m.hours * 3600) next = m;
    });
    var pct = 100;
    var lbl = 'All milestones reached. Thank you for playing!';
    if (next) {
      state.milestones.forEach(function (m) { if (m.hours < next.hours) prevH = m.hours; });
      pct = Math.max(0, Math.min(100, ((state.playSeconds / 3600 - prevH) / (next.hours - prevH)) * 100));
      lbl = 'Next: ' + next.hours + 'h (' + next.label + ') - ' + fmtPlay(Math.max(0, next.hours * 3600 - state.playSeconds)) + ' to go';
    }
    document.getElementById('barfill').style.width = pct + '%';
    document.getElementById('barlbl').textContent = lbl;
    state.milestones.forEach(function (m) {
      var c = el('div', 'm' + (m.claimed ? ' done' : m.reached ? ' reached' : ''));
      var h = el('div', 'mh');
      h.appendChild(el('span', 'hh', m.hours + 'h'));
      h.appendChild(el('span', 'nm', m.label));
      c.appendChild(h);
      m.rewards.forEach(function (r) { c.appendChild(rewardLine(r)); });
      if (m.claimed) c.appendChild(el('div', 'st', 'Claimed'));
      else if (m.reached) {
        var b = el('button', '', 'Claim');
        b.addEventListener('click', function () { post('claimMilestone', { hours: m.hours }); });
        c.appendChild(b);
      } else c.appendChild(el('div', 'st', 'Locked'));
      ms.appendChild(c);
    });
  }

  window.addEventListener('message', function (e) {
    var d = e.data || {};
    if (d.action === 'show') app.classList.remove('hidden');
    else if (d.action === 'hide') app.classList.add('hidden');
    else if (d.action === 'state') { state = d.data; render(); }
  });

  document.getElementById('close').addEventListener('click', function () { post('close'); });
  document.getElementById('claim').addEventListener('click', function () { post('claimDaily'); });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') post('close'); });
  window.__render = function (s) { state = s; render(); app.classList.remove('hidden'); };
})();

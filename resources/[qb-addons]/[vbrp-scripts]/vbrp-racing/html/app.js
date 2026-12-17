(function () {
  var $ = function (id) { return document.getElementById(id); };
  var panel = $('panel');

  function fmt(ms) {
    if (ms === null || ms === undefined) return '--';
    ms = Math.floor(ms);
    var m = Math.floor(ms / 60000), s = Math.floor((ms % 60000) / 1000), c = ms % 1000;
    return m + ':' + (s < 10 ? '0' : '') + s + '.' + ('00' + c).slice(-3);
  }

  function setRows(head, rows) {
    var h = $('p-head'), b = $('p-body');
    h.textContent = ''; b.textContent = '';
    var tr = document.createElement('tr');
    head.forEach(function (t) { var th = document.createElement('th'); th.textContent = t; tr.appendChild(th); });
    h.appendChild(tr);
    rows.forEach(function (r, i) {
      var row = document.createElement('tr');
      if (i === 0) row.className = 'top';
      r.forEach(function (v) { var td = document.createElement('td'); td.textContent = String(v); row.appendChild(td); });
      b.appendChild(row);
    });
  }

  function close() {
    panel.classList.add('hidden');
    fetch('https://' + GetParentResourceName() + '/close', { method: 'POST', body: '{}' });
  }
  $('p-close').addEventListener('click', close);
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') close(); });

  window.addEventListener('message', function (ev) {
    var d = ev.data;
    if (!d || !d.a) return;
    if (d.a === 'count') {
      $('count').textContent = d.n === undefined ? '' : String(d.n);
    } else if (d.a === 'hud') {
      var hud = $('hud');
      if (!d.show) { hud.classList.add('hidden'); return; }
      hud.classList.remove('hidden');
      $('h-track').textContent = d.track || '';
      $('h-pot').textContent = 'Pot $' + (d.pot || 0);
      $('h-pos').textContent = d.pos;
      $('h-cnt').textContent = d.count;
      $('h-lap').textContent = d.lap + ' / ' + d.laps;
      $('h-cp').textContent = d.cp + ' / ' + d.cps;
      $('h-time').textContent = d.time;
      var list = $('h-list');
      list.textContent = '';
      (d.list || []).slice(0, 5).forEach(function (e, i) {
        var li = document.createElement('div');
        li.className = 'li' + (i + 1 === d.pos ? ' me' : '');
        var n = document.createElement('span'); n.className = 'n'; n.textContent = String(i + 1);
        var nm = document.createElement('span'); nm.className = 'nm'; nm.textContent = e.name;
        var t = document.createElement('span'); t.className = 't';
        t.textContent = e.fin ? fmt(e.time) : 'L' + e.lap;
        li.appendChild(n); li.appendChild(nm); li.appendChild(t);
        list.appendChild(li);
      });
    } else if (d.a === 'board') {
      $('p-title').textContent = 'Leaderboard';
      $('p-sub').textContent = d.data.track + ' - fastest laps';
      setRows(['#', 'Driver', 'Best lap', 'Best total', 'Wins', 'Runs'],
        d.data.rows.map(function (r) { return [r.pos, r.name, r.lap, r.total, r.wins, r.runs]; }));
      if (!d.data.rows.length) setRows(['No times set yet'], []);
      panel.classList.remove('hidden');
    } else if (d.a === 'results') {
      var r = d.data;
      $('p-title').textContent = 'Race results';
      $('p-sub').textContent = r.track + ' - pot $' + r.pot;
      setRows(['#', 'Driver', 'Time', 'Best lap'],
        r.results.map(function (x, i) { return [x.dnf ? 'DNF' : x.place, x.name, x.dnf ? '--' : fmt(x.time), x.dnf ? '--' : fmt(x.bestLap)]; }));
      panel.classList.remove('hidden');
    }
  });
})();

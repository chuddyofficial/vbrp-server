(function () {
  var $ = function (id) { return document.getElementById(id); };
  var el = $('meter');

  function money(n) { return '$' + (Number(n) || 0).toFixed(2); }
  function clock(s) {
    s = Math.max(0, Math.floor(Number(s) || 0));
    var m = Math.floor(s / 60), r = s % 60;
    return (m < 10 ? '0' : '') + m + ':' + (r < 10 ? '0' : '') + r;
  }
  function set(id, txt) { $(id).textContent = txt; }

  function render(d) {
    el.classList.remove('hidden');
    set('driver', d.driverName || 'Driver');
    set('mode', d.mode === 'npc' ? 'NPC FARE' : 'LIVE');
    set('total', String(Math.floor(d.total || 0)));
    set('dist', (Number(d.distKm) || 0).toFixed(2));
    set('time', clock(d.moveSec));
    set('wait', clock(d.waitSec));
    set('base', money(d.base));
    set('dAmt', money(d.distAmt));
    set('tAmt', money(d.timeAmt));
    set('wAmt', money(d.waitAmt));
    set('rKm', '$' + (Number(d.rateKm) || 0).toFixed(2) + '/km');
    set('rMin', '$' + (Number(d.rateMin) || 0).toFixed(2) + '/min');
    set('rWait', '$' + (Number(d.rateWait) || 0).toFixed(2) + '/min');

    var night = !!d.night;
    $('night').classList.toggle('hidden', !night);
    $('nRow').classList.toggle('hidden', !night);
    set('nightPct', String(d.nightPct || 0));
    set('nAmt', money(d.nightAmt));

    var dest = $('dest');
    if (d.destLabel) { dest.classList.remove('hidden'); dest.textContent = d.destLabel; }
    else { dest.classList.add('hidden'); }

    set('rating', d.rating ? ('★ ' + Number(d.rating).toFixed(1) + ' (' + d.ratings + ')') : '');
  }

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.action === 'meter') render(m.data || {});
    else if (m.action === 'hide') el.classList.add('hidden');
  });
})();

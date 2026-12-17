(function () {
  var root = document.getElementById('root');
  var speedo = document.getElementById('speedo');
  var voice = document.getElementById('voice');

  function set(id, val, hideLow, lowBelow, invert) {
    var el = document.getElementById('s-' + id);
    if (!el) return;
    if (val < 0) { el.classList.add('off'); return; }
    el.classList.remove('off');
    el.querySelector('i').style.width = val + '%';
    el.querySelector('b').textContent = val;
    var low = invert ? val >= lowBelow : val <= lowBelow;
    el.classList.toggle('low', low);
    if (hideLow) el.classList.toggle('off', invert ? val <= 0 : val >= 100);
  }

  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || !d.action) return;
    if (d.action === 'hide') { root.classList.add('hidden'); return; }
    if (d.action !== 'update') return;
    root.classList.remove('hidden');
    root.classList.toggle('dead', !!d.dead);
    set('health', d.health, false, 25);
    set('armor', d.armor, false, -1);
    document.getElementById('s-armor').classList.toggle('off', d.armor <= 0);
    set('hunger', d.hunger, d.hideLow, 20);
    set('thirst', d.thirst, d.hideLow, 20);
    set('stress', d.stress, d.hideLow, 80, true);
    voice.classList.toggle('talk', !!d.talking);
    if (d.range !== null && d.range !== undefined) document.getElementById('range').textContent = String(d.range).toUpperCase();
    if (d.veh) {
      speedo.classList.remove('hidden');
      document.getElementById('speed').textContent = d.veh.speed;
      document.getElementById('unit').textContent = d.veh.unit;
      var g = d.veh.air ? '' : (d.veh.gear === 0 ? 'R' : (d.veh.speed < 1 ? 'N' : 'G' + d.veh.gear));
      document.getElementById('gear').textContent = g;
      var f = document.getElementById('fuel');
      f.textContent = 'FUEL ' + d.veh.fuel + '%';
      f.classList.toggle('low', d.veh.fuel <= 15);
      document.getElementById('fuelfill').style.width = d.veh.fuel + '%';
      var b = document.getElementById('belt');
      b.classList.toggle('on', !!d.veh.belt);
      b.style.visibility = d.veh.air ? 'hidden' : 'visible';
    } else {
      speedo.classList.add('hidden');
    }
  });
})();

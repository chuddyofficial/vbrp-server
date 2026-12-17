// Spawn selector UI. Talks to the (escrowed) client script through the same NUI messages and callbacks as before:
//   in : OpenMenu { Server_Data, Texts, Spawns }, CloseMenu, Loading { location }
//   out: NewLocation { Selected }, SpawnLocation { Location }, SpawnLastLocation
(function () {
  'use strict';

  var spawns = [];
  var selectedId = null;
  var busy = false;
  var visible = false;

  var $ = window.jQuery;
  var resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'qb-spawn';

  function post(name, data) {
    return $.post('https://' + resource + '/' + name, JSON.stringify(data || {}));
  }

  function setText(id, value, fallback) {
    var el = document.getElementById(id);
    if (!el) return;
    var text = value === undefined || value === null || value === '' ? fallback : String(value);
    if (text !== undefined) el.textContent = text;
  }

  function el(tag, className, text) {
    var node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  }

  function findSpawn(id) {
    for (var i = 0; i < spawns.length; i++) {
      if (String(spawns[i].Spawn_ID) === String(id)) return spawns[i];
    }
    return null;
  }

  function render() {
    var list = document.getElementById('list');
    list.textContent = '';
    spawns.forEach(function (spawn, index) {
      var card = el('button', 'card');
      card.type = 'button';
      card.setAttribute('role', 'option');
      card.dataset.id = String(spawn.Spawn_ID);

      var thumb = el('img', 'thumb');
      thumb.src = spawn.Image || spawn.Banner || '';
      thumb.alt = '';
      thumb.draggable = false;

      var body = el('div', 'card-body');
      body.appendChild(el('span', 'card-name', spawn.Label));

      card.appendChild(thumb);
      card.appendChild(body);
      card.appendChild(el('span', 'key', String(index + 1)));

      card.addEventListener('click', function () { select(spawn.Spawn_ID, true); });
      card.addEventListener('dblclick', function () { select(spawn.Spawn_ID, true); spawnSelected(); });
      list.appendChild(card);
    });
  }

  function paintSelection() {
    var cards = document.querySelectorAll('.card');
    for (var i = 0; i < cards.length; i++) {
      var on = cards[i].dataset.id === String(selectedId);
      cards[i].classList.toggle('selected', on);
      cards[i].setAttribute('aria-selected', on ? 'true' : 'false');
    }
  }

  // notify = tell the game to move the preview camera (only when the player picked it, not on the first open)
  function select(id, notify) {
    if (busy) return;
    var spawn = findSpawn(id);
    if (!spawn) return;
    var changed = String(selectedId) !== String(id);
    selectedId = spawn.Spawn_ID;
    paintSelection();
    setText('mapName', spawn.Label, '--');
    setText('detailName', spawn.Label, '--');
    setText('detailDesc', spawn.Description, '');
    if (spawn.Spawn_Coords) goToCoords(Number(spawn.Spawn_Coords.x), Number(spawn.Spawn_Coords.y));
    if (notify && changed) post('NewLocation', { Selected: Number(selectedId) });
  }

  var busyTimer = null;

  function setBusy(on, id) {
    busy = on;
    clearTimeout(busyTimer);
    // if the game never closes the menu (for example it refuses the spawn), hand the buttons back after a few seconds
    if (on) busyTimer = setTimeout(function () { if (visible) setBusy(false); }, 6000);
    document.getElementById('spawnBtn').disabled = on;
    document.getElementById('lastBtn').disabled = on;
    var cards = document.querySelectorAll('.card');
    for (var i = 0; i < cards.length; i++) {
      cards[i].classList.toggle('busy', on && id !== undefined && cards[i].dataset.id === String(id));
    }
  }

  function spawnSelected() {
    if (busy || selectedId === null) return;
    setBusy(true, selectedId);
    post('SpawnLocation', { Location: Number(selectedId) });
  }

  function spawnLast() {
    if (busy) return;
    setBusy(true);
    post('SpawnLastLocation');
  }

  function open(data) {
    var server = data.Server_Data || {};
    var texts = data.Texts || {};

    var wind = parseFloat(Number(server.WindSpeed).toFixed(1));
    setText('wind', isNaN(wind) ? '--' : wind + ' m/s');
    setText('weather', server.Weather, '--');
    setText('temp', server.Temperature, '--');
    setText('time', server.Time, '--:--');
    setText('day', server.Day, '');

    setText('weatherHead', texts.Weather, 'Weather');
    setText('windHead', texts.Wind_Speed, 'Wind');
    setText('tempHead', texts.Temparature, 'Temperature');
    setText('lastLabel', texts.Last_Location, 'Spawn last location');

    spawns = Array.isArray(data.Spawns) ? data.Spawns : [];
    selectedId = null;
    setBusy(false);
    render();

    document.body.style.display = 'block';
    createMap();
    if (spawns.length) select(spawns[0].Spawn_ID, false);
    visible = true;
    // the map needs its container to be laid out before it can size itself
    setTimeout(function () {
      if (mymap) mymap.invalidateSize();
      var current = findSpawn(selectedId);
      if (current && current.Spawn_Coords) goToCoords(Number(current.Spawn_Coords.x), Number(current.Spawn_Coords.y));
      document.body.style.opacity = '1';
    }, 120);
  }

  function close() {
    visible = false;
    document.body.style.opacity = '0';
    setTimeout(function () {
      if (!visible) {
        document.body.style.display = 'none';
        selectedId = null;
        setBusy(false);
      }
    }, 350);
  }

  window.addEventListener('message', function (event) {
    var data = event.data || {};
    if (data.type === 'OpenMenu') open(data);
    else if (data.type === 'CloseMenu') close();
    else if (data.type === 'Loading') setBusy(true, data.location);
  });

  window.addEventListener('keydown', function (event) {
    if (!visible || busy) return;
    var key = event.key;
    var index = -1;
    for (var i = 0; i < spawns.length; i++) {
      if (String(spawns[i].Spawn_ID) === String(selectedId)) index = i;
    }
    if (key >= '1' && key <= '9') {
      var target = spawns[Number(key) - 1];
      if (target) select(target.Spawn_ID, true);
    } else if (key === 'ArrowDown' || key === 'ArrowRight') {
      var next = spawns[Math.min(index + 1, spawns.length - 1)];
      if (next) select(next.Spawn_ID, true);
      event.preventDefault();
    } else if (key === 'ArrowUp' || key === 'ArrowLeft') {
      var prev = spawns[Math.max(index - 1, 0)];
      if (prev) select(prev.Spawn_ID, true);
      event.preventDefault();
    } else if (key === 'Enter') {
      spawnSelected();
    } else if (key === 'l' || key === 'L') {
      spawnLast();
    }
  });

  document.getElementById('spawnBtn').addEventListener('click', spawnSelected);
  document.getElementById('lastBtn').addEventListener('click', spawnLast);
})();

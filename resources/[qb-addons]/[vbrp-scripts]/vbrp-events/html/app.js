(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var S = { staff: false, events: [], types: [], limits: {}, tab: 'upcoming', sel: null, editing: null, nowStr: '', now: 0, extra: {} };
  var TYPE_LABEL = {};

  function post(name, data) {
    var res = (window.GetParentResourceName ? window.GetParentResourceName() : 'vbrp-events');
    return fetch('https://' + res + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) })
      .then(function (r) { return r.json(); }).catch(function () { return {}; });
  }
  window.__post = post;
  function rpc(name) { return post('rpc', { name: name, args: Array.prototype.slice.call(arguments, 1) }); }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }
  function toast(msg, bad) {
    var t = $('toast'); t.textContent = msg; t.className = 'ev-toast' + (bad ? ' bad' : ''); t.style.display = 'block';
    clearTimeout(toast.h); toast.h = setTimeout(function () { t.style.display = 'none'; }, 3200);
  }
  function durStr(m) { return m >= 60 ? (Math.floor(m / 60) + 'h' + (m % 60 ? ' ' + (m % 60) + 'm' : '')) : (m + ' min'); }
  function relStr(ev) {
    var d = ev.start - S.now;
    if (ev.state === 'active') return 'Live now';
    if (ev.state !== 'upcoming') return ev.startStr;
    if (d < 3600) return 'in ' + Math.max(1, Math.round(d / 60)) + ' min';
    if (d < 86400) return 'in ' + Math.round(d / 3600) + ' h';
    return 'in ' + Math.round(d / 86400) + ' d';
  }

  function tabEvents() {
    return S.events.filter(function (e) {
      if (S.tab === 'upcoming') return e.state === 'upcoming';
      if (S.tab === 'active') return e.state === 'active';
      return e.state === 'past' || e.state === 'cancelled';
    }).sort(function (a, b) { return S.tab === 'past' ? b.start - a.start : a.start - b.start; });
  }

  function renderList() {
    var box = $('list'); box.textContent = '';
    var evs = tabEvents();
    if (!evs.length) box.appendChild(el('div', 'ev-empty', 'Nothing here yet.'));
    evs.forEach(function (ev) {
      var c = el('div', 'ev-card' + (S.sel === ev.id && !S.editing ? ' sel' : ''));
      var top = el('div');
      var tag = el('span', 'ev-tag' + (ev.state === 'active' ? ' live' : ev.state === 'cancelled' ? ' cancelled' : ev.state === 'past' ? ' past' : ''), ev.state === 'active' ? 'Live' : ev.state === 'cancelled' ? 'Cancelled' : (TYPE_LABEL[ev.type] || ev.type));
      top.appendChild(tag);
      c.appendChild(top);
      c.appendChild(el('div', 't', ev.title));
      c.appendChild(el('div', 'm', ev.startStr + '  -  ' + relStr(ev) + (ev.loc ? '  -  ' + ev.loc : '')));
      c.addEventListener('click', function () { S.sel = ev.id; S.editing = null; S.extra = {}; render(); });
      box.appendChild(c);
    });
  }

  function stat(box, val, label) {
    var s = el('div', 'ev-stat'); s.appendChild(el('b', '', val)); s.appendChild(el('span', '', label)); box.appendChild(s);
  }
  function btn(cls, text, fn) { var b = el('button', 'ev-btn ' + cls, text); b.addEventListener('click', fn); return b; }
  function names(rows) { return rows.length ? rows.map(function (r, i) { return (i + 1) + '. ' + (r.name || r.cid || r.citizenid) + (r.citizenid ? '  [' + r.citizenid + ']' : ''); }).join('\n') : 'Nobody yet.'; }

  function reload(keepSel) {
    return rpc('list').then(function (r) {
      var d = r.raw; if (!d) return;
      S.events = d.events; S.now = d.now; S.nowStr = d.nowStr; S.staff = d.staff;
      if (!keepSel) S.sel = null;
      render();
    });
  }

  function renderDetail() {
    var box = $('detail'); box.textContent = '';
    if (S.editing) return renderEditor(box);
    var ev = S.events.filter(function (e) { return e.id === S.sel; })[0];
    if (!ev) { box.appendChild(el('div', 'ev-empty', 'Select an event to see the details.')); return; }

    var tg = el('div'); tg.appendChild(el('span', 'ev-tag' + (ev.state === 'active' ? ' live' : ev.state === 'cancelled' ? ' cancelled' : ev.state === 'past' ? ' past' : ''), (TYPE_LABEL[ev.type] || ev.type) + (ev.state !== 'upcoming' ? ' - ' + ev.state : '')));
    box.appendChild(tg);
    box.appendChild(el('div', 'ev-h', ev.title));
    box.appendChild(el('div', 'ev-sub', ev.startStr + ' (server time)  -  ' + durStr(ev.dur) + '  -  ' + relStr(ev)));
    if (ev.desc) box.appendChild(el('div', 'ev-desc', ev.desc));

    var g = el('div', 'ev-grid');
    stat(g, ev.going + (ev.max > 0 ? ' / ' + ev.max : ''), 'Going');
    stat(g, String(ev.attended), 'Attended');
    stat(g, ev.going > 0 ? Math.round(ev.attended / ev.going * 100) + '%' : '-', 'Show-up rate');
    stat(g, ev.reward ? 'Yes' : 'No', 'Reward');
    box.appendChild(g);

    var i1 = el('div', 'ev-info'); i1.appendChild(el('b', '', 'Location:  ')); i1.appendChild(document.createTextNode(ev.loc || 'Pinned on the map')); box.appendChild(i1);
    if (ev.reward) { var i2 = el('div', 'ev-info'); i2.appendChild(el('b', '', 'Reward:  ')); i2.appendChild(document.createTextNode(ev.reward)); box.appendChild(i2); }
    if (ev.winners && ev.winners.length) {
      var i3 = el('div', 'ev-info'); i3.appendChild(el('b', '', 'Winners:  ')); i3.appendChild(document.createTextNode(ev.winners.map(function (w) { return w.name; }).join(', '))); box.appendChild(i3);
    }

    var row = el('div', 'ev-row'); row.style.marginTop = '1.6rem';
    var live = ev.state === 'upcoming' || ev.state === 'active';
    row.appendChild(btn('cyan', 'Set waypoint', function () { post('waypoint', { x: ev.x, y: ev.y }); }));
    if (live) {
      var going = btn(ev.myGoing ? 'on' : 'pink', ev.myGoing ? "You're going - cancel" : "I'm going", function () {
        rpc('going', ev.id, !ev.myGoing).then(function (r) { if (!r.raw) toast(r.res || 'Failed', true); else toast(ev.myGoing ? 'Removed from the list' : 'You are on the list'); reload(true); });
      });
      row.appendChild(going);
    }
    if (ev.state === 'upcoming') {
      row.appendChild(btn(ev.myRemind ? 'on' : '', ev.myRemind ? 'Reminder on' : 'Remind me', function () {
        rpc('remind', ev.id, !ev.myRemind).then(function () { toast(ev.myRemind ? 'Reminder removed' : 'You will be reminded'); reload(true); });
      }));
    }
    box.appendChild(row);

    if (S.staff) renderStaff(box, ev);
  }

  function renderStaff(box, ev) {
    box.appendChild(el('div', 'ev-sec', 'Staff tools'));
    var row = el('div', 'ev-row');
    if (ev.state !== 'cancelled') {
      row.appendChild(btn('', 'Edit', function () { S.editing = JSON.parse(JSON.stringify(ev)); render(); }));
      row.appendChild(btn('danger', 'Cancel event', function () {
        if (!confirm('Cancel "' + ev.title + '"? Everyone will be told.')) return;
        rpc('cancel', ev.id).then(function () { toast('Event cancelled'); reload(true); });
      }));
    }
    row.appendChild(btn('', 'Show lists', function () {
      rpc('lists', ev.id).then(function (r) { if (r.raw) { S.extra = { lists: r.raw }; renderDetail(); } });
    }));
    row.appendChild(btn('', 'Export (CSV)', function () {
      rpc('export', ev.id).then(function (r) {
        if (!r.raw) return toast('Export failed', true);
        S.extra = { csv: r.raw.csv, file: r.raw.file }; renderDetail();
      });
    }));
    box.appendChild(row);

    if (S.extra.lists) {
      box.appendChild(el('div', 'ev-info', 'Going (' + S.extra.lists.going.length + ')'));
      box.appendChild(el('div', 'ev-names', names(S.extra.lists.going)));
      var ai = el('div', 'ev-info', 'Attended (' + S.extra.lists.attended.length + ')'); ai.style.marginTop = '1rem'; box.appendChild(ai);
      box.appendChild(el('div', 'ev-names', names(S.extra.lists.attended)));
    }
    if (S.extra.csv) {
      box.appendChild(el('div', 'ev-info', 'CSV (also saved to resources/vbrp-events/' + S.extra.file + '). Select all and copy:'));
      var ta = el('textarea'); ta.className = 'ev-names'; ta.style.width = '100%'; ta.style.height = '12rem'; ta.value = S.extra.csv; ta.readOnly = true;
      ta.addEventListener('focus', function () { ta.select(); });
      box.appendChild(ta);
    }

    box.appendChild(el('div', 'ev-sec', 'Attendance'));
    var ar = el('div', 'ev-row');
    ar.appendChild(btn('cyan', 'Snapshot attendance (' + S.limits.radius + 'm radius)', function () {
      rpc('snapshot', ev.id).then(function (r) { if (r.raw) toast(r.res + ' new players recorded'); else toast('Failed', true); reload(true); });
    }));
    box.appendChild(ar);

    box.appendChild(el('div', 'ev-sec', 'Giveaway'));
    var gm = el('div', 'ev-mini');
    var cnt = el('input'); cnt.type = 'number'; cnt.min = 1; cnt.max = S.limits.winners; cnt.value = 1;
    gm.appendChild(el('span', 'ev-info', 'Winners'));
    gm.appendChild(cnt);
    gm.appendChild(btn('pink', 'Pick from "going" list', function () {
      rpc('giveaway', ev.id, Number(cnt.value)).then(function (r) {
        if (!r.raw) return toast(r.res || 'Failed', true);
        toast('Winners: ' + r.res.map(function (w) { return w.name; }).join(', ')); reload(true);
      });
    }));
    box.appendChild(gm);

    box.appendChild(el('div', 'ev-sec', 'Reward helper'));
    var rm = el('div', 'ev-mini');
    var who = el('select'); [['attended', 'Attended'], ['going', 'Going list']].forEach(function (o) { var op = el('option', '', o[1]); op.value = o[0]; who.appendChild(op); });
    var kind = el('select'); [['cash', 'Cash'], ['coins', 'Beach Coins'], ['item', 'Item']].forEach(function (o) { var op = el('option', '', o[1]); op.value = o[0]; kind.appendChild(op); });
    var item = el('input', 'wide'); item.placeholder = 'item name (e.g. water)'; item.style.display = 'none';
    var amt = el('input'); amt.type = 'number'; amt.min = 1; amt.value = 100;
    var hint = el('span', 'ev-info', '');
    function hintSet() {
      item.style.display = kind.value === 'item' ? '' : 'none';
      var mx = kind.value === 'cash' ? S.limits.cash : kind.value === 'coins' ? S.limits.coins : S.limits.item;
      hint.textContent = 'max ' + mx + ' each'; amt.max = mx;
    }
    kind.addEventListener('change', hintSet); hintSet();
    rm.appendChild(who); rm.appendChild(kind); rm.appendChild(item); rm.appendChild(amt); rm.appendChild(hint);
    rm.appendChild(btn('pink', 'Give', function () {
      if (!confirm('Give ' + amt.value + ' ' + kind.value + (kind.value === 'item' ? ' (' + item.value + ')' : '') + ' to everyone on the "' + who.value + '" list who is online?')) return;
      rpc('reward', ev.id, who.value, kind.value, item.value, Number(amt.value)).then(function (r) { toast(r.res || (r.raw ? 'Done' : 'Failed'), !r.raw); });
    }));
    box.appendChild(rm);
  }

  function field(label, input, full) {
    var f = el('div', 'ev-f' + (full ? ' full' : '')); f.appendChild(el('label', '', label)); f.appendChild(input); return f;
  }
  function inp(type, val, ph) { var i = el('input'); i.type = type; i.value = val === undefined || val === null ? '' : val; if (ph) i.placeholder = ph; return i; }

  function renderEditor(box) {
    var ev = S.editing, isNew = !ev.id;
    box.appendChild(el('div', 'ev-h', isNew ? 'New event' : 'Edit event'));
    box.appendChild(el('div', 'ev-sub', 'Times are server local time. Server time now: ' + S.nowStr));
    var f = el('div', 'ev-form');
    var title = inp('text', ev.title, 'Sunday Night Car Meet'); title.maxLength = 60;
    var type = el('select'); S.types.forEach(function (t) { var o = el('option', '', t.label); o.value = t.id; if (t.id === ev.type) o.selected = true; type.appendChild(o); });
    var desc = el('textarea'); desc.value = ev.desc || ''; desc.maxLength = 600;
    var start = inp('text', ev.startStr || S.nowStr, 'YYYY-MM-DD HH:MM');
    var startRow = el('div', 'ev-inline'); startRow.appendChild(start);
    var useNow = false;
    startRow.appendChild(btn('', 'Now', function () { useNow = true; start.value = S.nowStr + ' (starts immediately)'; }));
    start.addEventListener('input', function () { useNow = false; });
    var dur = inp('number', ev.dur || 60); dur.min = 5;
    var max = inp('number', ev.max || 0); max.min = 0;
    var reward = inp('text', ev.reward, 'e.g. $5,000 + trophy for the winner'); reward.maxLength = 200;
    var loc = inp('text', ev.loc, 'Location name'); loc.maxLength = 100;
    var x = inp('number', ev.x !== undefined ? ev.x : ''), y = inp('number', ev.y !== undefined ? ev.y : ''), z = inp('number', ev.z !== undefined ? ev.z : '');
    [x, y, z].forEach(function (i) { i.step = 'any'; });
    var pin = el('div', 'ev-inline');
    pin.appendChild(x); pin.appendChild(y); pin.appendChild(z);
    pin.appendChild(btn('cyan', 'My position', function () {
      post('here').then(function (r) { x.value = r.x.toFixed(2); y.value = r.y.toFixed(2); z.value = r.z.toFixed(2); if (!loc.value && r.street) loc.value = r.street; });
    }));
    pin.appendChild(btn('', 'My waypoint', function () {
      post('fromWaypoint').then(function (r) { if (!r.ok) return toast('Set a waypoint on the map first', true); x.value = r.x.toFixed(2); y.value = r.y.toFixed(2); z.value = r.z.toFixed(2); if (!loc.value && r.street) loc.value = r.street; });
    }));
    f.appendChild(field('Title', title, true));
    f.appendChild(field('Type', type));
    f.appendChild(field('Max players (0 = unlimited)', max));
    f.appendChild(field('Start (server time)', startRow));
    f.appendChild(field('Duration (minutes)', dur));
    f.appendChild(field('Description', desc, true));
    f.appendChild(field('Location name', loc, true));
    f.appendChild(field('Map pin (X, Y, Z)', pin, true));
    f.appendChild(field('Reward text', reward, true));
    box.appendChild(f);
    var row = el('div', 'ev-row'); row.style.marginTop = '2rem';
    row.appendChild(btn('pink', isNew ? 'Create event' : 'Save changes', function () {
      rpc('save', {
        id: ev.id, title: title.value, type: type.value, desc: desc.value, now: useNow, startStr: start.value, dur: Number(dur.value),
        max: Number(max.value), reward: reward.value, loc: loc.value, x: x.value, y: y.value, z: z.value
      }).then(function (r) {
        if (!r.raw) return toast(r.res || 'Could not save', true);
        toast(isNew ? 'Event created' : 'Event saved'); S.editing = null; S.sel = r.res;
        S.tab = 'upcoming'; reload(true);
      });
    }));
    row.appendChild(btn('', 'Back', function () { S.editing = null; render(); }));
    box.appendChild(row);
  }

  function render() {
    $('btnNew').style.display = S.staff ? '' : 'none';
    $('tSub').textContent = S.staff ? 'Staff manager' : 'Community events';
    Array.prototype.forEach.call($('tabs').children, function (b) { b.className = b.getAttribute('data-t') === S.tab ? 'on' : ''; });
    renderList(); renderDetail();
  }

  $('tabs').addEventListener('click', function (e) {
    var t = e.target.getAttribute && e.target.getAttribute('data-t');
    if (!t) return; S.tab = t; S.sel = null; S.editing = null; S.extra = {}; render();
  });
  $('btnNew').addEventListener('click', function () {
    S.editing = { type: 'carmeet', dur: 60, max: 0, startStr: S.nowStr }; S.sel = null; render();
  });
  function close() { $('root').classList.remove('open'); post('close'); }
  $('btnClose').addEventListener('click', close);
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && $('root').classList.contains('open')) close(); });

  /* banner */
  var bTimer = null, bCount = null;
  var KICK = { soon15: 'Event in 15 minutes', soon1: 'Event starting in 1 minute', start: 'Event is starting now', winners: 'Giveaway winners' };
  function bannerShow(b, key, secs) {
    var bn = $('banner');
    $('bKicker').textContent = KICK[b.kind] || 'Event';
    $('bTitle').textContent = b.title || '';
    $('bKey').style.display = b.kind === 'winners' ? 'none' : '';
    if (b.kind === 'winners') {
      $('bMeta').textContent = b.winners || ''; $('bCount').textContent = '';
    } else {
      $('bMeta').textContent = (b.loc || 'Location on map') + (b.reward ? '  -  ' + b.reward : '');
      $('bKey').textContent = 'Press ' + (key || 'PAGEDOWN') + ' to set waypoint';
      var end = Date.now() + (b.remaining || 0) * 1000;
      clearInterval(bCount);
      var tick = function () {
        var r = Math.max(0, Math.round((end - Date.now()) / 1000));
        $('bCount').textContent = r > 0 ? (Math.floor(r / 60) + ':' + ('0' + (r % 60)).slice(-2)) : 'NOW';
      };
      tick(); bCount = setInterval(tick, 500);
    }
    bn.classList.add('show');
    clearTimeout(bTimer); bTimer = setTimeout(bannerHide, (secs || 15) * 1000);
  }
  function bannerHide() { $('banner').classList.remove('show'); clearInterval(bCount); }

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.a === 'open') {
      var d = m.data;
      S.staff = d.staff; S.events = d.events; S.types = d.types; S.limits = d.limits; S.now = d.now; S.nowStr = d.nowStr;
      TYPE_LABEL = {}; d.types.forEach(function (t) { TYPE_LABEL[t.id] = t.label; });
      S.tab = 'upcoming'; S.sel = null; S.editing = null; S.extra = {};
      var up = tabEvents(); if (!up.length) { var act = S.events.filter(function (v) { return v.state === 'active'; }); if (act.length) S.tab = 'active'; }
      $('root').classList.add('open'); render();
    } else if (m.a === 'close') {
      $('root').classList.remove('open');
    } else if (m.a === 'banner') {
      bannerShow(m.b, m.key, m.secs);
    } else if (m.a === 'bannerHide') {
      bannerHide();
    }
  });
})();

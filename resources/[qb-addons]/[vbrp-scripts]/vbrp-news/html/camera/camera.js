/*
 NUI MESSAGES (window message event, data.action):
  camera:show   { show:bool }                        viewfinder visible
  camera:update { zoom:number (x factor), zfrac:0..1, battery:0..100, focus:bool(lock), overlay:bool (full guides) }
  camera:rec    { on:bool }                           REC indicator + timecode runs while live
  camera:overlay{ full:bool }                         full overlay (guides/brackets) vs minimal
  camera:air    { on:bool, name:string }              ON AIR tag / mic holder name
  camera:hint   { show:bool }
  bar:show      { show:bool, viewer:bool }            news bar; viewer=true lifts it above the letterbox
  bar:state     { channel, title, reporter, ticker, lowerThird:{name,title}, breaking:bool, breakingText,
                  onAir:bool, onAirName, viewers }
  bar:alert     { headline, body, duration, channel } server wide breaking alert banner
  bar:letterbox { show:bool }                         viewer letterbox + "WATCHING LIVE" tag
 No NUI callbacks are sent by this file.
*/
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var recOn = false, recStart = 0, tickerText = null, alertTimer = null;

  function show(el, on) { if (el) el.classList.toggle('hidden', !on); }
  function txt(id, v) { var e = $(id); if (e) e.textContent = (v == null ? '' : String(v)); }
  function pad(n, l) { n = String(n); while (n.length < (l || 2)) n = '0' + n; return n; }

  function setTicker(text) {
    text = String(text || '').trim();
    if (text === tickerText) return;
    tickerText = text;
    var track = $('tktrack');
    track.textContent = '';
    if (!text) return;
    var view = track.parentNode.clientWidth || 1200;
    var probe = document.createElement('span'); probe.textContent = text; track.appendChild(probe);
    var one = probe.offsetWidth || 200;
    track.textContent = '';
    var reps = Math.max(1, Math.ceil(view / one));
    for (var g = 0; g < 2; g++) {
      for (var i = 0; i < reps; i++) { var s = document.createElement('span'); s.textContent = text; track.appendChild(s); }
    }
    track.style.setProperty('--dur', Math.max(12, (one * reps) / 110) + 's');
    track.style.animation = 'none'; void track.offsetWidth; track.style.animation = '';
  }

  function clock() {
    var d = new Date();
    txt('clock', pad(d.getHours()) + ':' + pad(d.getMinutes()));
    if (recOn) {
      var ms = Date.now() - recStart, f = Math.floor((ms % 1000) / 33.34), s = Math.floor(ms / 1000);
      txt('tc', pad(Math.floor(s / 3600)) + ':' + pad(Math.floor(s / 60) % 60) + ':' + pad(s % 60) + ':' + pad(f));
    }
  }
  setInterval(clock, 33);

  var H = {
    'camera:show': function (d) { show($('cam'), !!d.show); },
    'camera:update': function (d) {
      if (typeof d.zoom === 'number') txt('zoomtxt', 'ZOOM x' + d.zoom.toFixed(1));
      if (typeof d.zfrac === 'number') $('zfill').style.width = Math.max(0, Math.min(1, d.zfrac)) * 100 + '%';
      if (typeof d.battery === 'number') {
        var b = Math.max(0, Math.min(100, d.battery));
        $('battfill').style.width = b + '%'; txt('battpct', Math.round(b) + '%');
        $('battfill').parentNode.parentNode.classList.toggle('low', b < 20);
      }
      if (typeof d.focus === 'boolean') $('focus').classList.toggle('lock', d.focus);
    },
    'camera:rec': function (d) {
      recOn = !!d.on; if (recOn) recStart = Date.now(); else txt('tc', '00:00:00:00');
      document.querySelector('.rec').classList.toggle('on', recOn);
      txt('rectxt', recOn ? 'REC' : 'STBY');
    },
    'camera:overlay': function (d) { $('cam').classList.toggle('min', !d.full); },
    'camera:air': function (d) { show($('airtag'), !!d.on); txt('micname', d.name || '--'); },
    'camera:hint': function (d) { show($('hint'), !!d.show); },
    'bar:show': function (d) {
      show($('bar'), !!d.show); $('bar').classList.toggle('viewer', !!d.viewer);
      if (d.show) { tickerText = null; if (window.__lastBar) H['bar:state'](window.__lastBar); }
    },
    'bar:state': function (d) {
      window.__lastBar = d;
      var ch = d.channel || 'VICE BEACH NEWS';
      txt('chname', ch); txt('chsub', d.title ? String(d.title).toUpperCase() : 'LOS SANTOS');
      var lt = d.lowerThird || {};
      var name = lt.name || (d.onAir && d.onAirName) || d.reporter || '';
      if (d.onAir && d.onAirName && (!lt.name || lt.name === d.reporter)) name = d.onAirName;
      txt('whoName', name); txt('whoTitle', lt.title || (d.title || 'Reporting live'));
      show($('breaking'), !!d.breaking); txt('bktext', d.breakingText || 'BREAKING NEWS');
      txt('tkhead', d.breaking ? 'BREAKING' : 'HEADLINES');
      setTicker(d.ticker || '');
    },
    'bar:alert': function (d) {
      txt('alhead', d.headline); txt('albody', d.body); txt('alch', d.channel || 'VICE BEACH NEWS');
      show($('alert'), true);
      clearTimeout(alertTimer);
      alertTimer = setTimeout(function () { show($('alert'), false); }, Math.max(3000, Math.min(20000, d.duration || 9000)));
    },
    'bar:letterbox': function (d) { show($('letter'), !!d.show); show($('tvtag'), !!d.show); }
  };

  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || typeof d.action !== 'string') return;
    var f = H[d.action];
    if (f) f(d);
  });
})();

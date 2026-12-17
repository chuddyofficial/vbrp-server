/* VBRP UI kit runtime: window.VB */
(function () {
  'use strict';
  var VB = window.VB || {};

  var ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;', '`': '&#96;' };
  VB.esc = function (s) { return (s === null || s === undefined ? '' : String(s)).replace(/[&<>"'`]/g, function (c) { return ESC[c]; }); };

  function num(n) { n = Number(n); return isFinite(n) ? n : 0; }
  function group(n) { return Math.round(num(n)).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ','); }
  VB.fmt = {
    coins: function (n) { return group(n) + ' BC'; },
    cash: function (n) { n = Math.round(num(n)); return (n < 0 ? '-$' : '$') + group(Math.abs(n)); },
    num: function (n) { return group(n); },
    pct: function (n, d) { return num(n).toFixed(d === undefined ? 0 : d) + '%'; },
    // ts: unix seconds, unix ms, ISO string or Date
    time: function (ts) {
      var d;
      if (ts instanceof Date) d = ts;
      else if (typeof ts === 'number' || /^\d+$/.test(String(ts))) { var v = Number(ts); d = new Date(v < 1e11 ? v * 1000 : v); }
      else d = new Date(ts);
      if (isNaN(d.getTime())) return '-';
      var p = function (x) { return (x < 10 ? '0' : '') + x; };
      return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' ' + p(d.getHours()) + ':' + p(d.getMinutes());
    },
    duration: function (sec) {
      sec = Math.max(0, Math.floor(num(sec)));
      var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60;
      return h > 0 ? h + 'h ' + m + 'm' : m > 0 ? m + 'm ' + s + 's' : s + 's';
    }
  };

  VB.resource = function () {
    try { if (typeof GetParentResourceName === 'function') return GetParentResourceName(); } catch (e) { /* ignore */ }
    return 'vbrp-ui';
  };

  VB.post = function (name, data) {
    var url = 'https://' + VB.resource() + '/' + name;
    return fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data === undefined ? {} : data)
    }).then(function (r) { return r.text().then(function (t) { try { return JSON.parse(t); } catch (e) { return t; } }); })
      .catch(function () { return null; });
  };

  var handlers = {};
  VB.onMessage = function (type, fn) {
    (handlers[type] = handlers[type] || []).push(fn);
    return function () { handlers[type] = (handlers[type] || []).filter(function (f) { return f !== fn; }); };
  };
  window.addEventListener('message', function (ev) {
    var d = ev.data;
    if (!d || typeof d !== 'object') return;
    var t = d.type || d.action;
    var list = handlers[t];
    if (!list) return;
    list.slice().forEach(function (fn) { try { fn(d.data !== undefined ? d.data : d, d); } catch (e) { console.error('[VB] handler error', e); } });
  });

  /* ---------- toast ---------- */
  var ICONS = {
    success: '<svg viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>',
    error: '<svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg>',
    info: '<span>i</span>',
    level: '<span>UP</span>',
    reward: '<svg viewBox="0 0 24 24"><path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/></svg>'
  };
  var DEFAULT_MS = { success: 4000, error: 5000, info: 4000, level: 7000, reward: 6500 };
  var MAX_TOASTS = 5;

  function toastHost() {
    var h = document.querySelector('.vb-toasts');
    if (!h) { h = document.createElement('div'); h.className = 'vb-toasts'; (document.body || document.documentElement).appendChild(h); }
    return h;
  }
  VB.toast = function (kind, title, msg, ms) {
    kind = ICONS[kind] ? kind : 'info';
    ms = num(ms) > 0 ? Math.min(num(ms), 30000) : DEFAULT_MS[kind];
    var host = toastHost();
    var el = document.createElement('div');
    el.className = 'vb-toast vb-toast--' + kind;
    el.setAttribute('role', kind === 'error' ? 'alert' : 'status');
    el.innerHTML = '<div class="vb-toast__icon">' + ICONS[kind] + '</div><div class="vb-toast__body"><div class="vb-toast__title">' +
      VB.esc(title) + '</div>' + (msg ? '<div class="vb-toast__msg">' + VB.esc(msg) + '</div>' : '') +
      '</div><div class="vb-toast__time" style="animation-duration:' + ms + 'ms"></div>';
    host.appendChild(el);
    while (host.children.length > MAX_TOASTS) host.removeChild(host.firstChild);
    var gone = false;
    function close() {
      if (gone) return; gone = true;
      el.classList.add('is-out');
      setTimeout(function () { if (el.parentNode) el.parentNode.removeChild(el); }, 260);
    }
    setTimeout(close, ms);
    return { close: close, el: el };
  };

  /* ---------- modal ---------- */
  // opts: {title, body (html string or Node), actions:[{label, kind:'primary'|'ghost'|'danger', value, onClick}], dismissible}
  // returns Promise resolving to the clicked action's value (or null if dismissed). Handle: promise.close()
  VB.modal = function (opts) {
    opts = opts || {};
    var root = document.createElement('div');
    root.className = 'vb-modal';
    var panel = document.createElement('div');
    panel.className = 'vb-modal__panel';
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-modal', 'true');
    var title = document.createElement('div'); title.className = 'vb-modal__title'; title.textContent = opts.title || '';
    var body = document.createElement('div'); body.className = 'vb-modal__body';
    if (opts.body instanceof Node) body.appendChild(opts.body); else body.innerHTML = opts.body || ''; // callers must VB.esc dynamic data
    var actions = document.createElement('div'); actions.className = 'vb-modal__actions';
    panel.appendChild(title); panel.appendChild(body); panel.appendChild(actions); root.appendChild(panel);
    var done, finished = false;
    var p = new Promise(function (res) { done = res; });
    function finish(v) { if (finished) return; finished = true; document.removeEventListener('keydown', onKey, true); if (root.parentNode) root.parentNode.removeChild(root); done(v); }
    function onKey(e) { if (e.key === 'Escape' && opts.dismissible !== false) { e.stopPropagation(); finish(null); } }
    var acts = (opts.actions && opts.actions.length) ? opts.actions : [{ label: 'OK', kind: 'primary', value: true }];
    acts.forEach(function (a) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'vb-btn' + (a.kind ? ' vb-btn--' + a.kind : '');
      b.textContent = a.label || 'OK';
      b.addEventListener('click', function () {
        var r = a.onClick ? a.onClick(panel) : undefined;
        if (r === false) return; // keep open
        finish(a.value !== undefined ? a.value : a.label);
      });
      actions.appendChild(b);
    });
    if (opts.dismissible !== false) root.addEventListener('mousedown', function (e) { if (e.target === root) finish(null); });
    document.addEventListener('keydown', onKey, true);
    document.body.appendChild(root);
    var first = actions.querySelector('.vb-btn--primary, .vb-btn--danger') || actions.lastChild;
    if (first && first.focus) first.focus();
    p.close = function () { finish(null); };
    p.panel = panel;
    return p;
  };
  VB.confirm = function (title, body, okLabel, danger) {
    return VB.modal({ title: title, body: body, actions: [
      { label: 'Cancel', kind: 'ghost', value: false },
      { label: okLabel || 'Confirm', kind: danger ? 'danger' : 'primary', value: true }] });
  };

  /* ---------- helpers ---------- */
  // Set progress bar fill: VB.progress(el, value, max)
  VB.progress = function (el, value, max) {
    if (typeof el === 'string') el = document.querySelector(el);
    if (!el) return;
    var bar = el.classList.contains('vb-progress__bar') ? el : el.querySelector('.vb-progress__bar');
    var pct = max > 0 ? Math.max(0, Math.min(100, (num(value) / num(max)) * 100)) : 0;
    if (bar) bar.style.width = pct + '%';
  };
  // Close on Escape: VB.onEscape(fn)
  VB.onEscape = function (fn) { document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && !document.querySelector('.vb-modal')) fn(e); }); };
  // Convenience: shorthand to build an element
  VB.el = function (tag, cls, html) { var e = document.createElement(tag); if (cls) e.className = cls; if (html !== undefined) e.innerHTML = html; return e; };
  VB.debounce = function (fn, ms) { var t; return function () { var a = arguments, c = this; clearTimeout(t); t = setTimeout(function () { fn.apply(c, a); }, ms || 150); }; };
  // Chips: VB.chips(container, onChange) wires .vb-chip single-select toggling
  VB.chips = function (container, onChange) {
    if (typeof container === 'string') container = document.querySelector(container);
    if (!container) return;
    container.addEventListener('click', function (e) {
      var c = e.target.closest('.vb-chip'); if (!c || !container.contains(c)) return;
      container.querySelectorAll('.vb-chip').forEach(function (x) { x.classList.toggle('is-active', x === c); });
      if (onChange) onChange(c.dataset.value !== undefined ? c.dataset.value : c.textContent.trim(), c);
    });
  };
  VB.rarityClass = function (r) { r = String(r || 'common').toLowerCase(); return 'vb-tag vb-tag--' + (['common', 'uncommon', 'rare', 'legendary'].indexOf(r) >= 0 ? r : 'common'); };

  window.VB = VB;
})();

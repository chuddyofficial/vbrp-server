/* Vice Beach News phone app (iframe inside apex_phone). All server data goes into the DOM through textContent / properties,
   never innerHTML. Server access = NUI callbacks of the vbrp-news-phone resource (client.lua). */
(function () {
  'use strict';
  var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'vbrp-news-phone';
  var PAGE = 15, LIVE_MS = 5000, FEED_MS = 60000;

  var $ = function (id) { return document.getElementById(id); };
  var paneLive = $('paneLive'), paneTop = $('paneTop'), scroller = $('scroll');
  var tab = 'live', paused = false;
  var live = { list: [], err: false, loaded: false, busy: false };
  var feed = { posts: [], err: false, loaded: false, busy: false, more: true, cat: 'All' };
  var watching = null;

  /* ---------- helpers ---------- */
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = String(text); return e; }
  function nowSec() { return Math.floor(Date.now() / 1000); }
  function clip(v, n) { v = v == null ? '' : String(v); return v.length > n ? v.slice(0, n) : v; }
  function asList(r) {
    if (!r || r.error || !r.list) return null;
    var l = r.list; if (Array.isArray(l)) return l;
    if (typeof l === 'object') return Object.keys(l).map(function (k) { return l[k]; });
    return [];
  }
  function post(name, data) {
    return new Promise(function (resolve) {
      var done = false, t = setTimeout(function () { if (!done) { done = true; resolve({ error: 'offline' }); } }, 8000);
      fetch('https://' + RES + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) })
        .then(function (r) { return r.json(); })
        .then(function (j) { if (!done) { done = true; clearTimeout(t); resolve(j); } })
        .catch(function () { if (!done) { done = true; clearTimeout(t); resolve({ error: 'offline' }); } });
    });
  }
  function fmtDur(s) {
    s = Math.max(0, Math.floor(s)); var h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
    var p = function (n) { return n < 10 ? '0' + n : '' + n; };
    return h > 0 ? h + ':' + p(m) + ':' + p(sec) : m + ':' + p(sec);
  }
  function toSec(v) {
    if (v == null || v === '') return null;
    if (typeof v === 'number' || /^\d+(\.\d+)?$/.test(String(v))) { var n = Number(v); return n > 1e11 ? Math.floor(n / 1000) : Math.floor(n); }
    var d = Date.parse(String(v).replace(' ', 'T')); return isFinite(d) ? Math.floor(d / 1000) : null;
  }
  function ago(v) {
    var s = toSec(v); if (s == null) return '';
    var d = nowSec() - s; if (d < 45) return 'just now';
    if (d < 3600) return Math.max(1, Math.round(d / 60)) + ' min ago';
    if (d < 86400) return Math.round(d / 3600) + ' h ago';
    if (d < 172800) return 'yesterday';
    if (d < 2592000) return Math.round(d / 86400) + ' days ago';
    return new Date(s * 1000).toLocaleDateString();
  }
  function httpsUrl(u) {
    if (typeof u !== 'string' || u.length > 600) return null;
    try { var x = new URL(u.trim()); return x.protocol === 'https:' ? x.href : null; } catch (e) { return null; }
  }
  function photoEl(url, cls) {
    var safe = httpsUrl(url); if (!safe) return null;
    var img = document.createElement('img'); img.className = cls; img.alt = ''; img.referrerPolicy = 'no-referrer'; img.loading = 'lazy';
    img.onerror = function () { if (img.parentNode) img.parentNode.removeChild(img); };
    img.src = safe; return img;
  }
  function emptyState(title, sub, retry) {
    var d = el('div', 'empty'); d.appendChild(el('div', 'tv')); d.appendChild(el('b', null, title)); d.appendChild(el('div', null, sub));
    if (retry) { var b = el('button', 'retry', 'Try again'); b.type = 'button'; b.onclick = retry; d.appendChild(b); }
    return d;
  }

  /* ---------- LIVE ---------- */
  var liveTimers = [];
  function renderLive() {
    paneLive.textContent = ''; liveTimers = [];
    $('tabLive').querySelector('.dot').classList.toggle('pulse', live.list.length > 0);
    if (!live.loaded) { paneLive.appendChild(emptyState('Tuning in...', 'Contacting the newsroom', null)); return; }
    if (live.err && !live.list.length) { paneLive.appendChild(emptyState('Newsroom is offline', 'We could not reach the news desk. Retrying automatically.', refreshLive)); return; }
    if (!live.list.length) { paneLive.appendChild(emptyState('No live broadcasts right now', 'Check Top Stories, or come back when the crew goes live.', null)); return; }
    live.list.forEach(function (b) {
      var card = el('div', 'live-card' + (b.breaking ? ' breaking' : ''));
      var top = el('div', 'row');
      var pill = el('span', 'pill'); pill.appendChild(el('i')); pill.appendChild(document.createTextNode('LIVE')); top.appendChild(pill);
      if (b.breaking) top.appendChild(el('span', 'pill brk', 'BREAKING'));
      var meta = el('span', 'meta'); top.appendChild(meta); card.appendChild(top);
      card.appendChild(el('div', 'live-title', clip(b.title, 80) || 'Live broadcast'));
      var by = el('div', 'live-by'); by.appendChild(document.createTextNode('Reporting: ')); by.appendChild(el('b', null, clip(b.reporter, 50) || 'Vice Beach News')); card.appendChild(by);
      if (b.ticker) { var t = el('div', 'ticker'); t.appendChild(el('em', null, 'NEWS')); t.appendChild(el('span', null, clip(b.ticker, 180))); card.appendChild(t); }
      var btn = el('button', 'watch', watching === b.id ? 'Tuning in...' : 'Watch live'); btn.type = 'button';
      if (watching === b.id) btn.disabled = true;
      btn.onclick = function () { watchLive(b.id, btn); };
      card.appendChild(btn);
      var started = toSec(b.startedAt), views = Math.max(0, Math.floor(Number(b.viewers) || 0));
      function tick() { meta.textContent = (started ? 'live for ' + fmtDur(nowSec() - started) : 'live now') + '  |  ' + views + (views === 1 ? ' viewer' : ' viewers'); }
      tick(); liveTimers.push(tick);
      paneLive.appendChild(card);
    });
  }
  function refreshLive() {
    if (live.busy) return; live.busy = true;
    post('getLive').then(function (r) {
      live.busy = false; var l = asList(r);
      if (l === null) { live.err = true; if (!live.loaded) live.list = []; }
      else { live.err = false; live.list = l.filter(function (b) { return b && b.id != null; }); }
      var first = !live.loaded; live.loaded = true;
      if (tab === 'live') { if (first || signature(live.list) !== live.sig || live.err !== live.lastErr) renderLive(); else tickAll(); }
      live.sig = signature(live.list); live.lastErr = live.err;
    });
  }
  function signature(l) { return l.map(function (b) { return [b.id, b.title, b.reporter, b.ticker, b.breaking ? 1 : 0, b.viewers, b.startedAt].join('~'); }).join('|') + (watching || ''); }
  function tickAll() { liveTimers.forEach(function (f) { f(); }); }
  function watchLive(id, btn) {
    if (watching != null) return; watching = id; btn.textContent = 'Tuning in...'; btn.disabled = true;
    post('watch', { id: id }).then(function (r) {
      if (r && r.error) { watching = null; btn.disabled = false; btn.textContent = 'Watch live'; try { window.parent.postMessage({ apexphone: 'toast', msg: 'Could not tune in' }, '*'); } catch (e) {} return; }
      setTimeout(function () { watching = null; if (tab === 'live') renderLive(); }, 3000);
    });
  }

  /* ---------- TOP STORIES ---------- */
  function ordered() {
    var list = feed.posts.filter(function (p) { return feed.cat === 'All' || (p.category || 'General') === feed.cat; });
    var b = list.filter(function (p) { return p.breaking; }), n = list.filter(function (p) { return !p.breaking; });
    return b.concat(n);
  }
  function renderTop() {
    paneTop.textContent = '';
    if (!feed.loaded) { paneTop.appendChild(emptyState('Loading stories...', 'Contacting the newsroom', null)); return; }
    if (feed.err && !feed.posts.length) { paneTop.appendChild(emptyState('Newsroom is offline', 'We could not load the news feed.', function () { loadFeed(true); })); return; }
    if (!feed.posts.length) { paneTop.appendChild(emptyState('No stories yet', 'The media team has not published anything.', null)); return; }
    var cats = ['All']; feed.posts.forEach(function (p) { var c = p.category || 'General'; if (cats.indexOf(c) < 0) cats.push(c); });
    if (cats.indexOf(feed.cat) < 0) feed.cat = 'All';
    var bar = el('div', 'cats');
    cats.forEach(function (c) { var b = el('button', 'chip' + (c === feed.cat ? ' on' : ''), clip(c, 24)); b.type = 'button'; b.onclick = function () { feed.cat = c; renderTop(); }; bar.appendChild(b); });
    paneTop.appendChild(bar);
    ordered().forEach(function (p) {
      var a = el('button', 'post' + (p.breaking ? ' breaking' : '')); a.type = 'button';
      var ph = photoEl(p.photo, 'ph'); if (ph) a.appendChild(ph);
      var pb = el('div', 'pb'), line = el('div');
      if (p.breaking) { var bp = el('span', 'pill brk', 'BREAKING'); bp.style.marginRight = '8px'; line.appendChild(bp); }
      line.appendChild(el('span', 'cat', clip(p.category || 'General', 24))); line.appendChild(el('span', 'when', ago(p.published_at)));
      pb.appendChild(line); pb.appendChild(el('div', 'hl', clip(p.headline, 140)));
      if (p.summary) pb.appendChild(el('div', 'sm', clip(p.summary, 300)));
      a.appendChild(pb); a.onclick = function () { openStory(p); }; paneTop.appendChild(a);
    });
    if (feed.more) paneTop.appendChild(el('div', 'more', feed.busy ? 'Loading more...' : 'Scroll for more'));
    else paneTop.appendChild(el('div', 'more', 'You are all caught up'));
  }
  function loadFeed(reset) {
    if (feed.busy) return;
    var before = null;
    if (!reset && feed.posts.length) { before = feed.posts.reduce(function (m, p) { var i = Number(p.id); return isFinite(i) && i < m ? i : m; }, Infinity); if (!isFinite(before)) before = null; }
    feed.busy = true;
    post('getFeed', { limit: PAGE, beforeId: before }).then(function (r) {
      feed.busy = false; var l = asList(r);
      if (l === null) { feed.err = true; feed.loaded = true; if (tab === 'top') renderTop(); return; }
      feed.err = false; feed.loaded = true;
      l = l.filter(function (p) { return p && p.id != null; });
      if (reset) { feed.posts = l; } else { var have = {}; feed.posts.forEach(function (p) { have[p.id] = 1; }); l.forEach(function (p) { if (!have[p.id]) feed.posts.push(p); }); }
      feed.more = l.length >= PAGE;
      if (tab === 'top' && !storyOpen) renderTop();
    });
  }
  scroller.addEventListener('scroll', function () {
    if (tab !== 'top' || !feed.more || feed.busy || !feed.loaded || feed.err) return;
    if (scroller.scrollHeight - scroller.scrollTop - scroller.clientHeight < 160) { loadFeed(false); }
  });

  /* ---------- story view ---------- */
  var storyOpen = false;
  function openStory(p) {
    var body = $('storyBody'); body.textContent = '';
    if (p.breaking) body.appendChild(el('div', 'bstripe'));
    var ph = photoEl(p.photo, 'ph'); if (ph) body.appendChild(ph);
    var inn = el('div', 'in'), line = el('div');
    if (p.breaking) { var bp = el('span', 'pill brk', 'BREAKING'); bp.style.marginRight = '8px'; line.appendChild(bp); }
    line.appendChild(el('span', 'cat', clip(p.category || 'General', 24))); line.appendChild(el('span', 'when', ago(p.published_at)));
    inn.appendChild(line); inn.appendChild(el('div', 'hl', clip(p.headline, 200)));
    inn.appendChild(el('div', 'by', 'By ' + (clip(p.author_name, 60) || 'Vice Beach News')));
    if (p.summary) inn.appendChild(el('div', 'sum', clip(p.summary, 600)));
    inn.appendChild(el('div', 'txt', clip(p.body, 12000)));
    body.appendChild(inn); body.scrollTop = 0; $('story').hidden = false; storyOpen = true;
  }
  $('storyBack').onclick = function () { $('story').hidden = true; storyOpen = false; if (tab === 'top') renderTop(); };

  /* ---------- tabs / lifecycle ---------- */
  function setTab(t) {
    tab = t; $('tabLive').classList.toggle('on', t === 'live'); $('tabTop').classList.toggle('on', t === 'top');
    paneLive.hidden = t !== 'live'; paneTop.hidden = t !== 'top'; scroller.scrollTop = 0;
    if (t === 'live') { renderLive(); refreshLive(); } else { renderTop(); loadFeed(true); }
  }
  $('tabLive').onclick = function () { setTab('live'); };
  $('tabTop').onclick = function () { setTab('top'); };

  setInterval(function () { if (!paused && tab === 'live') refreshLive(); }, LIVE_MS);
  setInterval(function () { if (!paused && tab === 'live') tickAll(); }, 1000);
  setInterval(function () { if (!paused && tab === 'top' && !storyOpen && !feed.busy && scroller.scrollTop < 40) loadFeed(true); }, FEED_MS);

  function applyTheme(m) {
    document.body.classList.toggle('dark', m.dark !== false);
    /* the VBRP channel look keeps pink/cyan; the phone accent is deliberately not applied */
  }
  window.addEventListener('message', function (e) {
    var m = e.data; if (!m || !m.apexphone) return;
    if (m.apexphone === 'init' || m.apexphone === 'theme') applyTheme(m);
    else if (m.apexphone === 'pause') paused = true;
    else if (m.apexphone === 'resume') { paused = false; watching = null; if (tab === 'live') refreshLive(); else if (!storyOpen) loadFeed(true); }
  });

  renderLive(); refreshLive();
  window.__vbrpNews = { setTab: setTab, openStory: openStory };
})();

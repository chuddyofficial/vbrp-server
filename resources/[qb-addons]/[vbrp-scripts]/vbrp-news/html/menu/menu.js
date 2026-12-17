/*
 * vbrp-news media team menu (NUI)
 * ---------------------------------------------------------------
 * Lua -> NUI messages (only actions starting with "menu:" are handled):
 *   {action:'menu:open', data:{channel,name,src,job,grade,boss,admin,now,reporter,categories,statuses,priorities}}
 *   {action:'menu:close'}
 * NUI -> Lua callbacks (POST https://<resource>/<name>):
 *   menu_close {}                      close + release focus
 *   menu_call  {name, args}            forwarded to server callback vbrp-news:menu:call
 * Server actions (name): live.state live.start live.end live.ticker live.lowerthird live.breaking live.alert
 *   preset.list preset.save preset.delete story.list story.save story.delete story.setStatus story.toTicker
 *   rundown.list rundown.add rundown.remove rundown.move rundown.clear publish.list publish.post publish.unpublish
 *   team.list team.duty team.recruit team.fire equip.state equip.collect archive.list
 * All text is inserted with textContent. Root element: #newsMenuRoot. CSS prefix: nm-
 */
(function () {
  'use strict';

  var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'vbrp-news';
  var root = document.getElementById('newsMenuRoot');
  if (!root) { root = document.createElement('div'); root.id = 'newsMenuRoot'; document.body.appendChild(root); }

  var ICON = {
    live: '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="2.2"/><path d="M7.8 7.8a6 6 0 0 0 0 8.4M16.2 7.8a6 6 0 0 1 0 8.4M4.9 4.9a10 10 0 0 0 0 14.2M19.1 4.9a10 10 0 0 1 0 14.2"/></svg>',
    news: '<svg viewBox="0 0 24 24"><rect x="4" y="3.5" width="16" height="17" rx="2"/><path d="M8 8h8M8 12h8M8 16h5"/></svg>',
    pub: '<svg viewBox="0 0 24 24"><path d="M3 11l15-7v16L3 13z"/><path d="M7 14l1.5 6h3L10 15.5"/></svg>',
    team: '<svg viewBox="0 0 24 24"><circle cx="9" cy="8" r="3.2"/><path d="M3 20c0-3.5 2.7-6 6-6s6 2.5 6 6"/><circle cx="17" cy="9" r="2.4"/><path d="M17 14c2.6 0 4.2 2 4.2 5"/></svg>',
    gear: '<svg viewBox="0 0 24 24"><rect x="3" y="7" width="14" height="11" rx="2"/><path d="M17 11l4-2.5v7L17 13"/><circle cx="10" cy="12.5" r="2.6"/></svg>',
    arch: '<svg viewBox="0 0 24 24"><rect x="3" y="4" width="18" height="4.5" rx="1"/><path d="M5 8.5V19a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V8.5M10 12.5h4"/></svg>',
    mic: '<svg viewBox="0 0 24 24"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21M8.5 21h7"/></svg>',
    boom: '<svg viewBox="0 0 24 24"><path d="M3 20L19 4"/><rect x="15" y="2" width="6" height="5" rx="2" transform="rotate(45 18 4.5)"/><path d="M6 17l-2 2"/></svg>'
  };
  var TABS = [
    { id: 'live', label: 'Live Control', icon: 'live' },
    { id: 'news', label: 'Newsroom', icon: 'news' },
    { id: 'pub', label: 'Publish', icon: 'pub' },
    { id: 'team', label: 'Team', icon: 'team' },
    { id: 'gear', label: 'Equipment', icon: 'gear' },
    { id: 'arch', label: 'Archive', icon: 'arch' }
  ];

  var S = null;          // session info from menu:open
  var tab = 'live';
  var pollT = null, tickT = null, clockOffset = 0;
  var ui = {};           // refs for live tab
  var mainEl, toastT;

  // ---------------------------------------------------------------- helpers
  function el(tag, cls, text, attrs) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = String(text);
    if (attrs) for (var k in attrs) e.setAttribute(k, attrs[k]);
    return e;
  }
  function add(parent) { for (var i = 1; i < arguments.length; i++) if (arguments[i]) parent.appendChild(arguments[i]); return parent; }
  function svg(name, cls) { var s = el('span', cls); s.innerHTML = ICON[name] || ''; return s; }
  function clear(n) { while (n.firstChild) n.removeChild(n.firstChild); }
  function post(name, data) {
    return fetch('https://' + RES + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) })
      .then(function (r) { return r.json(); }).catch(function () { return { ok: false, err: 'Connection lost.' }; });
  }
  function call(name, args) { return post('menu_call', { name: name, args: args || {} }); }
  function fmtDur(sec) {
    sec = Math.max(0, Math.floor(sec || 0));
    var h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60;
    var p = function (n) { return (n < 10 ? '0' : '') + n; };
    return (h ? h + ':' : '') + p(m) + ':' + p(s);
  }
  function fmtDate(u) {
    if (!u) return '-';
    var d = new Date(u * 1000);
    return d.toLocaleDateString(undefined, { day: '2-digit', month: 'short' }) + ' ' + d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' });
  }
  function nowSrv() { return Date.now() / 1000 + clockOffset; }
  function toast(msg, good) {
    if (!mainEl) return;
    var old = mainEl.querySelector('.nm-toast'); if (old) old.remove();
    var t = el('div', 'nm-toast ' + (good ? 'nm-good' : 'nm-bad'), msg);
    mainEl.appendChild(t);
    clearTimeout(toastT); toastT = setTimeout(function () { t.remove(); }, 3200);
  }
  function result(r, okMsg) {
    if (r && r.ok) { if (okMsg) toast(okMsg, true); return true; }
    toast((r && r.err) || 'Something went wrong.', false); return false;
  }
  function confirmBox(msg, yes, yesLabel) {
    var m = el('div', 'nm-modal'), d = el('div', 'nm-dlg');
    var row = el('div', 'nm-row');
    var no = el('button', 'nm-btn', 'Cancel'), ok = el('button', 'nm-btn nm-danger', yesLabel || 'Confirm');
    no.onclick = function () { m.remove(); };
    ok.onclick = function () { m.remove(); yes(); };
    add(d, el('p', '', msg), add(row, no, ok)); m.appendChild(d); root.firstChild.appendChild(m);
  }
  function field(label, input, hint) {
    var f = el('div', 'nm-field'); add(f, el('label', 'nm-lbl', label), input);
    if (hint) f.appendChild(el('div', 'nm-hint', hint));
    return f;
  }
  function input(ph, max, val) {
    var i = el('input', 'nm-in'); i.type = 'text'; i.placeholder = ph || ''; i.maxLength = max || 120; if (val) i.value = val; return i;
  }
  function select(opts, val) {
    var s = el('select', 'nm-sel');
    opts.forEach(function (o) { var op = el('option', '', o.label || o); op.value = o.value !== undefined ? o.value : o; s.appendChild(op); });
    if (val !== undefined) s.value = val; return s;
  }
  function btn(text, cls, fn) { var b = el('button', 'nm-btn ' + (cls || ''), text); b.onclick = function () { fn(b); }; return b; }
  function card(title, cls) {
    var c = el('div', 'nm-card ' + (cls || ''));
    if (title) { var h = el('h3'); add(h, el('i'), el('span', '', title)); c.appendChild(h); }
    return c;
  }
  function head(title, sub) {
    var h = el('div', 'nm-h'); var d = el('div'); add(d, el('h2', '', title)); if (sub) d.appendChild(el('p', '', sub)); h.appendChild(d); return h;
  }
  function chip(text, cls) { return el('span', 'nm-chip ' + (cls || ''), text); }
  function priChip(p) { return chip(p, p === 'urgent' ? 'nm-live' : p === 'high' ? 'nm-warn' : p === 'low' ? '' : 'nm-cyan'); }
  function statChip(s) { return chip(s, s === 'Ready' ? 'nm-ok' : s === 'Aired' ? 'nm-pink' : s === 'Archived' ? '' : 'nm-warn'); }
  function table(cols) {
    var w = el('div', 'nm-tw'), t = el('table', 'nm-tbl'), th = el('thead'), tr = el('tr');
    cols.forEach(function (c) { tr.appendChild(el('th', '', c)); });
    add(th, tr); var tb = el('tbody'); add(t, th, tb); w.appendChild(t); w._body = tb; w._cols = cols.length; return w;
  }
  function emptyRow(tw, msg) { var tr = el('tr'), td = el('td', 'nm-empty', msg); td.colSpan = tw._cols; tr.appendChild(td); tw._body.appendChild(tr); }
  function td(tr, content, cls) { var c = el('td', cls || ''); if (content instanceof Node) c.appendChild(content); else c.textContent = content == null ? '' : String(content); tr.appendChild(c); return c; }

  // ---------------------------------------------------------------- shell
  function build() {
    clear(root);
    var shell = el('div', 'nm-shell');
    var top = el('div', 'nm-top');
    var badge = el('img', 'nm-badge'); badge.src = 'badge.png'; badge.alt = '';
    badge.onerror = function () { badge.style.display = 'none'; };
    var brand = el('div', 'nm-brand'); add(brand, el('b', '', S.channel || 'Vice Beach News'), el('span', '', 'Media Team Control Center'));
    ui.liveChip = chip('OFF AIR'); ui.liveChip.style.marginLeft = '1rem';
    var who = el('div', 'nm-brand'); who.style.alignItems = 'flex-end';
    add(who, el('b', '', S.name || ''), el('span', '', [S.job, S.grade].filter(Boolean).join(' / ') + (S.admin ? ' / Admin' : '')));
    who.querySelector('b').style.fontSize = '1.1rem'; who.querySelector('b').style.letterSpacing = '0';
    var x = el('button', 'nm-x', '✕'); x.onclick = closeMenu;
    add(top, badge, brand, ui.liveChip, el('div', 'nm-spacer'), who, x);

    var body = el('div', 'nm-body'), nav = el('div', 'nm-nav');
    ui.navBtns = {};
    TABS.forEach(function (t) {
      var b = el('button', 'nm-navbtn'); add(b, svg(t.icon), el('span', '', t.label));
      b.onclick = function () { setTab(t.id); }; ui.navBtns[t.id] = b; nav.appendChild(b);
    });
    var foot = el('div', 'nm-navfoot'); foot.innerHTML = 'Press <kbd>ESC</kbd> to close.<br>Command: <kbd>/newsmenu</kbd>';
    nav.appendChild(foot);
    mainEl = el('div', 'nm-main');
    add(body, nav, mainEl); add(shell, top, body); root.appendChild(shell);
  }

  function setTab(id) {
    tab = id; ui = { liveChip: ui.liveChip, navBtns: ui.navBtns };
    for (var k in ui.navBtns) ui.navBtns[k].classList.toggle('nm-on', k === id);
    stopLoops(); clear(mainEl);
    ({ live: renderLive, news: renderNews, pub: renderPub, team: renderTeam, gear: renderGear, arch: renderArch })[id]();
  }
  function stopLoops() { clearInterval(pollT); clearInterval(tickT); pollT = tickT = null; }

  // ---------------------------------------------------------------- LIVE
  var live = { mine: null, all: [], coreOnline: true, presets: { ticker: [], talent: [] } };

  function renderLive() {
    mainEl.appendChild(head('Live Control', 'Run your broadcast: title, ticker, lower third and breaking news.'));
    var wrap = el('div', 'nm-stack'); mainEl.appendChild(wrap);
    ui.offline = el('div', 'nm-off', 'News core is offline: broadcast controls are unavailable until the vbrp-news main script is running.');
    ui.offline.style.display = 'none'; wrap.appendChild(ui.offline);

    // status
    ui.onair = el('div', 'nm-onair');
    ui.sign = el('div', 'nm-sign'); add(ui.sign, el('span', '', 'OFF'), el('small', '', 'AIR'));
    var info = el('div', 'nm-grow');
    ui.ttl = el('h3', 'nm-ttl', 'Not broadcasting'); ui.ttl.style.cssText = 'font-size:2rem;text-transform:none;letter-spacing:0;color:inherit;display:block;margin:0 0 .5rem';
    ui.sub = el('div', 'nm-meta', 'Pick up a news camera and go live to start.');
    var stats = el('div', 'nm-stats');
    ui.timer = el('b', '', '00:00'); ui.viewers = el('b', '', '0'); ui.others = el('b', '', '0');
    [['On air', ui.timer], ['Viewers', ui.viewers], ['Live channels', ui.others]].forEach(function (p) {
      var s = el('div', 'nm-stat'); add(s, p[1], el('span', '', p[0])); stats.appendChild(s);
    });
    add(info, ui.ttl, ui.sub, stats);
    var ctl = el('div', 'nm-stack'); ctl.style.width = '30rem';
    ui.title = input('Broadcast title, e.g. Evening Bulletin', 120);
    ui.goBtn = btn('GO LIVE', 'nm-pri nm-big', function (b) {
      b.disabled = true;
      call('live.start', { title: ui.title.value }).then(function (r) { b.disabled = false; if (result(r, 'You are live!')) pollNow(); });
    });
    ui.endBtn = btn('END BROADCAST', 'nm-danger nm-big', function (b) {
      confirmBox('End your broadcast now?', function () { call('live.end').then(function (r) { if (result(r, 'Broadcast ended.')) pollNow(); }); }, 'End broadcast');
    });
    add(ctl, field('Broadcast title', ui.title), ui.goBtn, ui.endBtn);
    add(ui.onair, ui.sign, info, ctl); wrap.appendChild(ui.onair);

    var g = el('div', 'nm-grid nm-g2'); wrap.appendChild(g);
    // ticker
    var ct = card('News ticker');
    ui.tick = input('Scrolling ticker text (max 200)', 200);
    var tr = el('div', 'nm-row'); add(tr, el('div', 'nm-grow', null), btn('Push to ticker', 'nm-cy', function () {
      call('live.ticker', { text: ui.tick.value }).then(function (r) { result(r, 'Ticker updated.'); });
    }), btn('Save preset', '', function () {
      call('preset.save', { kind: 'ticker', a: ui.tick.value }).then(function (r) { if (result(r, 'Preset saved.')) loadPresets(); });
    }));
    tr.firstChild.remove();
    ui.tickPresets = el('div', 'nm-chips');
    add(ct, field('Ticker text', ui.tick), el('div', 'nm-row'), ui.tickPresets);
    ct.children[2].remove();
    var tbar = el('div', 'nm-row'); tbar.style.marginTop = '1rem'; tbar.style.justifyContent = 'flex-end';
    tbar.appendChild(tr.children[0]); tbar.appendChild(tr.children[0]); ct.insertBefore(tbar, ui.tickPresets);
    // lower third
    var cl = card('Lower third', 'nm-cy');
    ui.ltName = input('Name, e.g. Jordan Blake', 60); ui.ltTitle = input('Title, e.g. Chief Reporter', 60);
    var lr = el('div', 'nm-row'); add(lr, field('Name', ui.ltName), field('Title', ui.ltTitle));
    lr.children[0].classList.add('nm-grow'); lr.children[1].classList.add('nm-grow');
    var lb = el('div', 'nm-row'); lb.style.cssText = 'margin-top:1rem;justify-content:flex-end';
    add(lb, btn('Show lower third', 'nm-cy', function () {
      call('live.lowerthird', { name: ui.ltName.value, title: ui.ltTitle.value }).then(function (r) { result(r, 'Lower third sent.'); });
    }), btn('Save talent', '', function () {
      call('preset.save', { kind: 'talent', a: ui.ltName.value, b: ui.ltTitle.value }).then(function (r) { if (result(r, 'Talent saved.')) loadPresets(); });
    }));
    ui.talentPresets = el('div', 'nm-chips');
    add(cl, lr, lb, ui.talentPresets);
    add(g, ct, cl);

    var g2 = el('div', 'nm-grid nm-g2'); wrap.appendChild(g2);
    // breaking
    var cb = card('Breaking news');
    ui.brkHead = input('Breaking headline (max 200)', 200);
    ui.brkSw = el('div', 'nm-switch'); add(ui.brkSw, el('div', 'nm-sw'), el('b', '', 'Breaking banner on air'));
    ui.brkOn = false;
    ui.brkSw.onclick = function () {
      ui.brkOn = !ui.brkOn; ui.brkSw.classList.toggle('nm-on', ui.brkOn);
      call('live.breaking', { on: ui.brkOn, headline: ui.brkHead.value }).then(function (r) {
        if (!result(r, ui.brkOn ? 'Breaking banner ON.' : 'Breaking banner OFF.')) { ui.brkOn = !ui.brkOn; ui.brkSw.classList.toggle('nm-on', ui.brkOn); }
      });
    };
    add(cb, field('Headline', ui.brkHead), el('div', 'nm-row'), ui.brkSw);
    cb.children[2].remove(); ui.brkSw.style.marginTop = '1.1rem';
    // city alert
    var ca = card('City-wide alert', 'nm-cy');
    ui.alH = input('Alert headline (max 120)', 120); ui.alB = input('Short details (optional)', 200);
    var ab = el('div', 'nm-row'); ab.style.cssText = 'margin-top:1rem;justify-content:flex-end';
    ab.appendChild(btn('Send breaking alert to the city', 'nm-danger', function () {
      confirmBox('Send this breaking alert to EVERY player on the server?', function () {
        call('live.alert', { headline: ui.alH.value, body: ui.alB.value }).then(function (r) { result(r, 'Alert sent to the city.'); });
      }, 'Send alert');
    }));
    add(ca, field('Headline', ui.alH), field('Details', ui.alB), ab);
    ca.children[2].style.marginTop = '1rem';
    add(g2, cb, ca);

    loadPresets(); pollNow();
    pollT = setInterval(pollNow, 2000);
    tickT = setInterval(tickTimer, 1000);
  }

  function loadPresets() {
    call('preset.list').then(function (r) {
      if (!r || !r.ok || tab !== 'live') return;
      live.presets = r.data;
      clear(ui.tickPresets); clear(ui.talentPresets);
      if (!r.data.ticker.length) ui.tickPresets.appendChild(el('span', 'nm-hint', 'No saved ticker presets yet.'));
      if (!r.data.talent.length) ui.talentPresets.appendChild(el('span', 'nm-hint', 'No saved on-air talent yet.'));
      r.data.ticker.forEach(function (p) {
        var c = el('button', 'nm-pc', p.a); c.title = p.a; c.onclick = function () { ui.tick.value = p.a; };
        var d = el('em', '', '✕'); d.onclick = function (e) { e.stopPropagation(); call('preset.delete', { id: p.id }).then(function (rr) { if (result(rr)) loadPresets(); }); };
        c.appendChild(d); ui.tickPresets.appendChild(c);
      });
      r.data.talent.forEach(function (p) {
        var c = el('button', 'nm-pc nm-t', p.a + (p.b ? ' - ' + p.b : '')); c.onclick = function () { ui.ltName.value = p.a; ui.ltTitle.value = p.b; };
        var d = el('em', '', '✕'); d.onclick = function (e) { e.stopPropagation(); call('preset.delete', { id: p.id }).then(function (rr) { if (result(rr)) loadPresets(); }); };
        c.appendChild(d); ui.talentPresets.appendChild(c);
      });
    });
  }

  function pollNow() {
    call('live.state').then(function (r) {
      if (!r || !r.ok) { if (r && r.denied) return; return; }
      live.mine = r.data.mine; live.all = r.data.all || []; live.coreOnline = r.data.coreOnline !== false;
      if (r.data.now) clockOffset = r.data.now - Date.now() / 1000;
      paintLive();
    });
  }
  function paintLive() {
    var b = live.mine;
    ui.liveChip.className = 'nm-chip ' + (b ? 'nm-live' : '');
    clear(ui.liveChip); add(ui.liveChip, el('span', 'nm-dot'), document.createTextNode(b ? 'LIVE' : 'OFF AIR'));
    if (tab !== 'live' || !ui.onair) return;
    ui.offline.style.display = live.coreOnline ? 'none' : 'block';
    ui.onair.classList.toggle('nm-isLive', !!b);
    ui.sign.firstChild.textContent = b ? 'LIVE' : 'OFF';
    ui.ttl.textContent = b ? (b.title || 'Untitled broadcast') : 'Not broadcasting';
    ui.sub.textContent = b ? (b.reporter ? 'Reporter: ' + b.reporter : 'You are on air.') : 'Pick up a news camera and go live to start.';
    ui.viewers.textContent = b ? (b.viewers || 0) : 0;
    ui.others.textContent = live.all.length;
    ui.goBtn.style.display = b ? 'none' : ''; ui.endBtn.style.display = b ? '' : 'none';
    ui.title.disabled = !!b;
    if (b && document.activeElement !== ui.brkHead && b.ticker && document.activeElement !== ui.tick && !ui.tick.value) ui.tick.value = b.ticker;
    if (b) {
      var on = !!b.breaking;
      if (on !== ui.brkOn) { ui.brkOn = on; ui.brkSw.classList.toggle('nm-on', on); }
    }
    tickTimer();
  }
  function tickTimer() {
    if (!ui.timer) return;
    ui.timer.textContent = live.mine && live.mine.startedAt ? fmtDur(nowSrv() - live.mine.startedAt) : '00:00';
  }

  // ---------------------------------------------------------------- NEWSROOM
  var NR = { view: 'stories', stories: [], rundown: [], me: '', boss: false, q: '', st: 'all', editing: null };

  function renderNews() {
    mainEl.appendChild(head('Newsroom', 'Write, assign and organise stories. Build the rundown for the next broadcast.'));
    var bar = el('div', 'nm-bar'), seg = el('div', 'nm-seg');
    [['stories', 'Stories'], ['rundown', 'Rundown']].forEach(function (v) {
      var b = el('button', NR.view === v[0] ? 'nm-on' : '', v[1]); b.onclick = function () { NR.view = v[0]; NR.editing = null; setTab('news'); }; seg.appendChild(b);
    });
    bar.appendChild(seg); mainEl.appendChild(bar);
    ui.nrBody = el('div'); mainEl.appendChild(ui.nrBody);
    if (NR.view === 'stories') loadStories(); else loadRundown();
  }

  function loadStories() {
    call('story.list').then(function (r) {
      if (!result(r) || tab !== 'news') return;
      NR.stories = r.data.stories; NR.me = r.data.me; NR.boss = r.data.boss; paintStories();
    });
  }
  function paintStories() {
    var b = ui.nrBody; clear(b);
    var layout = el('div', 'nm-grid'); layout.style.gridTemplateColumns = NR.editing ? 'minmax(0,1.2fr) minmax(0,1fr)' : 'minmax(0,1fr)'; b.appendChild(layout);
    var left = el('div'); layout.appendChild(left);
    var bar = el('div', 'nm-bar');
    var q = input('Search title, author, category...', 60, NR.q); q.style.width = '26rem';
    var sf = select([{ value: 'all', label: 'All (open)' }, 'Draft', 'Ready', 'Aired', 'Archived'], NR.st);
    sf.style.width = '14rem';
    q.oninput = function () { NR.q = q.value; paintRows(); }; sf.onchange = function () { NR.st = sf.value; paintRows(); };
    add(bar, q, sf, el('div', 'nm-spacer'), btn('+ New story', 'nm-pri', function () { NR.editing = { id: 0, title: '', category: 'Community', body: '', photo: '', status: 'Draft', priority: 'normal', assigned: '' }; paintStories(); }));
    left.appendChild(bar);
    var tw = table(['Title', 'Category', 'Priority', 'Status', 'Author', 'Updated', '']); tw.style.maxHeight = '40rem'; left.appendChild(tw);
    function paintRows() {
      clear(tw._body); var n = 0, ql = NR.q.toLowerCase();
      NR.stories.forEach(function (s) {
        if (NR.st === 'all' ? s.status === 'Archived' : s.status !== NR.st) return;
        if (ql && (s.title + ' ' + s.author + ' ' + s.category + ' ' + s.assigned).toLowerCase().indexOf(ql) < 0) return;
        n++;
        var tr = el('tr', NR.editing && NR.editing.id === s.id ? 'nm-sel' : '');
        var t = td(tr, s.title, 'nm-tt'); t.title = s.title; t.style.maxWidth = NR.editing ? '16rem' : '30rem';
        td(tr, s.category); td(tr, priChip(s.priority)); td(tr, statChip(s.status));
        td(tr, s.author); td(tr, fmtDate(s.updatedAt), 'nm-nw');
        var a = el('div', 'nm-acts');
        add(a, btn('Edit', 'nm-sm', function () { NR.editing = JSON.parse(JSON.stringify(s)); paintStories(); }),
          btn('Ticker', 'nm-sm nm-cy', function () { call('story.toTicker', { id: s.id }).then(function (rr) { result(rr, 'Pushed to ticker.'); }); }),
          btn('+Rundown', 'nm-sm', function () { call('rundown.add', { id: s.id }).then(function (rr) { result(rr, 'Added to rundown.'); }); }));
        if (s.status !== 'Aired') a.appendChild(btn('Aired', 'nm-sm', function () { call('story.setStatus', { id: s.id, status: 'Aired' }).then(function (rr) { if (result(rr, 'Marked as aired.')) loadStories(); }); }));
        td(tr, a); tw._body.appendChild(tr);
      });
      if (!n) emptyRow(tw, 'No stories match. Click "+ New story" to write one.');
    }
    paintRows();
    if (NR.editing) layout.appendChild(storyEditor(NR.editing));
  }

  function storyEditor(s) {
    var c = card(s.id ? 'Edit story #' + s.id : 'New story');
    var can = !s.id || s.authorCid === NR.me || NR.boss;
    var title = input('Headline (max 120)', 120, s.title);
    var cat = select(S.categories, s.category), pri = select(S.priorities, s.priority), st = select(S.statuses, s.status);
    var asg = input('Assigned reporter (name)', 60, s.assigned);
    var body = el('textarea', 'nm-ta'); body.maxLength = 8000; body.value = s.body || ''; body.placeholder = 'Write the story...';
    var cnt = el('div', 'nm-hint', (body.value.length) + ' / 8000'); body.oninput = function () { cnt.textContent = body.value.length + ' / 8000'; };
    var photo = input('https://... (optional)', 300, s.photo);
    var prev = el('img', 'nm-photo'); prev.style.display = 'none'; prev.onerror = function () { prev.style.display = 'none'; };
    function pv() { var v = photo.value.trim(); if (/^https:\/\/[^\s"'<>]+$/i.test(v)) { prev.src = v; prev.style.display = ''; } else prev.style.display = 'none'; }
    photo.oninput = pv; pv();
    var r1 = el('div', 'nm-row'); add(r1, field('Category', cat), field('Priority', pri), field('Status', st));
    [].forEach.call(r1.children, function (x) { x.classList.add('nm-grow'); });
    var pr = el('div', 'nm-row'); add(pr, field('Photo URL (https only)', photo), prev); pr.firstChild.classList.add('nm-grow'); pr.style.alignItems = 'flex-end';
    var acts = el('div', 'nm-row'); acts.style.cssText = 'justify-content:flex-end;margin-top:.4rem';
    var stack = el('div', 'nm-stack');
    if (!can) stack.appendChild(el('div', 'nm-off', 'Only the author or a boss can edit this story. You can still push it to the ticker or mark it aired from the list.'));
    add(acts, btn('Close', '', function () { NR.editing = null; paintStories(); }));
    if (s.id) acts.appendChild(btn('Delete', 'nm-danger', function () {
      confirmBox('Delete "' + s.title + '" permanently?', function () { call('story.delete', { id: s.id }).then(function (r) { if (result(r, 'Story deleted.')) { NR.editing = null; loadStories(); } }); }, 'Delete');
    }));
    var save = btn(s.id ? 'Save changes' : 'Create story', 'nm-pri', function (b) {
      b.disabled = true;
      call('story.save', { id: s.id, title: title.value, category: cat.value, body: body.value, photo: photo.value.trim(), status: st.value, priority: pri.value, assigned: asg.value })
        .then(function (r) { b.disabled = false; if (result(r, 'Story saved.')) { NR.editing = null; loadStories(); } });
    });
    save.disabled = !can; acts.appendChild(save);
    [title, cat, pri, st, asg, body, photo].forEach(function (x) { if (!can) x.disabled = true; });
    add(stack, field('Headline', title), r1, field('Assigned reporter', asg), add(el('div'), field('Story body', body), cnt), pr, acts);
    c.appendChild(stack); c.style.alignSelf = 'start'; return c;
  }

  function loadRundown() {
    Promise.all([call('rundown.list'), call('story.list')]).then(function (rs) {
      if (!result(rs[0]) || !result(rs[1]) || tab !== 'news') return;
      NR.rundown = rs[0].data; NR.stories = rs[1].stories || rs[1].data.stories; paintRundown();
    });
  }
  function paintRundown() {
    var b = ui.nrBody; clear(b);
    var g = el('div', 'nm-grid nm-g2'); b.appendChild(g);
    var c = card('Next broadcast rundown');
    if (!NR.rundown.length) c.appendChild(el('div', 'nm-empty', 'The rundown is empty. Add stories from the picker.'));
    NR.rundown.forEach(function (s, i) {
      var it = el('div', 'nm-item'), tx = el('div', 'nm-grow');
      add(tx, el('div', '', s.title), el('div', 'nm-meta', s.category + ' / ' + s.priority + ' / ' + s.status + (s.assigned ? ' / ' + s.assigned : '')));
      tx.firstChild.style.fontWeight = '700';
      var a = el('div', 'nm-acts');
      var up = btn('▲', 'nm-sm', function () { call('rundown.move', { id: s.id, dir: 'up' }).then(function () { loadRundown(); }); });
      var dn = btn('▼', 'nm-sm', function () { call('rundown.move', { id: s.id, dir: 'down' }).then(function () { loadRundown(); }); });
      up.disabled = i === 0; dn.disabled = i === NR.rundown.length - 1;
      add(a, up, dn, btn('Ticker', 'nm-sm nm-cy', function () { call('story.toTicker', { id: s.id }).then(function (r) { result(r, 'Pushed to ticker.'); }); }),
        btn('Aired', 'nm-sm', function () { call('story.setStatus', { id: s.id, status: 'Aired' }).then(function (r) { if (result(r, 'Marked as aired.')) loadRundown(); }); }),
        btn('Remove', 'nm-sm nm-danger', function () { call('rundown.remove', { id: s.id }).then(function () { loadRundown(); }); }));
      add(it, el('div', 'nm-num', i + 1), tx, a); c.appendChild(it);
    });
    if (NR.rundown.length) {
      var cl = el('div', 'nm-row'); cl.style.cssText = 'justify-content:flex-end;margin-top:1.2rem';
      cl.appendChild(btn('Clear rundown', 'nm-danger', function () { confirmBox('Clear the whole rundown?', function () { call('rundown.clear').then(function () { loadRundown(); }); }, 'Clear'); }));
      c.appendChild(cl);
    }
    var inR = {}; NR.rundown.forEach(function (s) { inR[s.id] = 1; });
    var p = card('Add a story', 'nm-cy'), list = NR.stories.filter(function (s) { return !inR[s.id] && s.status !== 'Archived'; });
    if (!list.length) p.appendChild(el('div', 'nm-empty', 'Nothing left to add.'));
    list.slice(0, 40).forEach(function (s) {
      var it = el('div', 'nm-item'), tx = el('div', 'nm-grow');
      add(tx, el('div', '', s.title), el('div', 'nm-meta', s.category + ' / ' + s.status)); tx.firstChild.style.fontWeight = '700';
      add(it, tx, btn('Add', 'nm-sm nm-cy', function () { call('rundown.add', { id: s.id }).then(function (r) { if (result(r)) loadRundown(); }); })); p.appendChild(it);
    });
    add(g, c, p);
  }

  // ---------------------------------------------------------------- PUBLISH
  function renderPub() {
    mainEl.appendChild(head('Publish to the city', 'Ready stories appear in the News app on every phone. Breaking posts also send a city alert.'));
    ui.pubBody = el('div', 'nm-grid nm-g2'); mainEl.appendChild(ui.pubBody); loadPub();
  }
  function loadPub() {
    call('publish.list').then(function (r) {
      if (!result(r) || tab !== 'pub') return;
      var d = r.data, b = ui.pubBody; clear(b);
      var left = card('Ready to publish'), right = card('Live in the news feed', 'nm-cy');
      var rdy = d.stories.filter(function (s) { return s.status === 'Ready' && !s.postId; });
      if (!rdy.length) left.appendChild(el('div', 'nm-empty', 'No Ready stories. Set a story to "Ready" in the Newsroom.'));
      rdy.forEach(function (s) {
        var wrap = el('div', 'nm-item'); wrap.style.flexDirection = 'column'; wrap.style.alignItems = 'stretch';
        var top = el('div', 'nm-row'), tx = el('div', 'nm-grow');
        add(tx, el('div', '', s.title), el('div', 'nm-meta', s.category + ' / ' + s.author + ' / ' + s.priority)); tx.firstChild.style.fontWeight = '700';
        var open = btn('Publish...', 'nm-sm nm-pri', function () { form.style.display = form.style.display === 'none' ? '' : 'none'; });
        add(top, tx, open);
        var form = el('div', 'nm-stack'); form.style.display = 'none'; form.style.marginTop = '1rem';
        var hl = input('Headline', 120, s.title), sm = input('Summary shown in the feed (max 300)', 300, (s.body || '').slice(0, 200).replace(/\s+/g, ' '));
        var brk = false, sw = el('div', 'nm-switch'); add(sw, el('div', 'nm-sw'), el('b', '', 'Breaking news (sends a city-wide alert)'));
        sw.onclick = function () { brk = !brk; sw.classList.toggle('nm-on', brk); };
        var go = btn('Publish now', 'nm-pri', function (bb) {
          bb.disabled = true;
          call('publish.post', { id: s.id, headline: hl.value, summary: sm.value, breaking: brk }).then(function (rr) {
            bb.disabled = false; if (result(rr, rr && rr.ok && rr.data.alerted ? 'Published and city alerted.' : 'Published to the city.')) loadPub();
          });
        });
        add(form, field('Headline', hl), field('Summary', sm), sw, go); add(wrap, top, form); left.appendChild(wrap);
      });
      if (!d.posts.length) right.appendChild(el('div', 'nm-empty', 'Nothing published yet.'));
      d.posts.forEach(function (p) {
        var it = el('div', 'nm-item'), tx = el('div', 'nm-grow');
        add(tx, el('div', '', p.headline), el('div', 'nm-meta', p.category + ' / ' + p.author + ' / ' + fmtDate(p.publishedAt))); tx.firstChild.style.fontWeight = '700';
        it.appendChild(tx); if (p.breaking) it.appendChild(chip('BREAKING', 'nm-live'));
        if (p.authorCid === d.me || d.boss) it.appendChild(btn('Unpublish', 'nm-sm nm-danger', function () {
          confirmBox('Remove "' + p.headline + '" from the city news feed?', function () { call('publish.unpublish', { id: p.id }).then(function (rr) { if (result(rr, 'Unpublished.')) loadPub(); }); }, 'Unpublish');
        }));
        right.appendChild(it);
      });
      add(b, left, right);
    });
  }

  // ---------------------------------------------------------------- TEAM
  function renderTeam() {
    mainEl.appendChild(head('Newsroom team', 'Reporters currently online.'));
    ui.teamBody = el('div', 'nm-stack'); mainEl.appendChild(ui.teamBody); loadTeam();
    pollT = setInterval(loadTeam, 5000);
  }
  function loadTeam() {
    call('team.list').then(function (r) {
      if (!r || !r.ok || tab !== 'team') return;
      var d = r.data, b = ui.teamBody; clear(b);
      if (d.isReporter) {
        var c = card('Your shift'), row = el('div', 'nm-row');
        add(row, chip(d.onduty ? 'ON DUTY' : 'OFF DUTY', d.onduty ? 'nm-ok' : 'nm-warn'), el('div', 'nm-grow'),
          btn(d.onduty ? 'Clock out' : 'Clock in', d.onduty ? 'nm-danger' : 'nm-pri', function () { call('team.duty', { on: !d.onduty }).then(function (rr) { if (result(rr, !d.onduty ? 'Clocked in.' : 'Clocked out.')) loadTeam(); }); }));
        c.appendChild(row); b.appendChild(c);
      }
      var tc = card('On the team (' + d.members.length + ')');
      var tw = table(d.bossControls ? ['Name', 'Grade', 'Duty', 'Broadcast', ''] : ['Name', 'Grade', 'Duty', 'Broadcast']);
      tw.classList.add('nm-short');
      if (!d.members.length) emptyRow(tw, 'No reporters online.');
      d.members.forEach(function (m) {
        var tr = el('tr'); td(tr, m.name + (m.src === d.me ? ' (you)' : ''), 'nm-tt'); td(tr, m.grade + (m.boss ? ' *' : ''));
        td(tr, chip(m.onduty ? 'On duty' : 'Off duty', m.onduty ? 'nm-ok' : ''));
        td(tr, m.live ? chip('LIVE: ' + (typeof m.live === 'string' ? m.live : ''), 'nm-live') : chip('-'));
        if (d.bossControls) td(tr, m.src === d.me ? '' : btn('Remove', 'nm-sm nm-danger', function () {
          confirmBox('Remove ' + m.name + ' from the news team?', function () { call('team.fire', { id: m.src }).then(function (rr) { if (result(rr, 'Removed.')) loadTeam(); }); }, 'Remove');
        }));
        tw._body.appendChild(tr);
      });
      tc.appendChild(tw); b.appendChild(tc);
      if (d.bossControls) {
        var bc = card('Boss controls', 'nm-cy'), rid = input('Player server ID', 6); rid.style.width = '16rem';
        var rr = el('div', 'nm-row'); add(rr, field('Recruit by server ID', rid), btn('Recruit as reporter', 'nm-pri', function () {
          call('team.recruit', { id: parseInt(rid.value, 10) }).then(function (x) { if (result(x, 'Recruited.')) { rid.value = ''; loadTeam(); } });
        })); rr.style.alignItems = 'flex-end'; bc.appendChild(rr); b.appendChild(bc);
      }
    });
  }

  // ---------------------------------------------------------------- EQUIPMENT
  function renderGear() {
    mainEl.appendChild(head('Equipment', 'Camera gear you currently carry. Collect missing gear free once an hour.'));
    ui.gearBody = el('div', 'nm-stack'); mainEl.appendChild(ui.gearBody); loadGear();
  }
  function loadGear() {
    call('equip.state').then(function (r) {
      if (!result(r) || tab !== 'gear') return;
      paintGear(r.data);
    });
  }
  function paintGear(d) {
    var b = ui.gearBody; clear(b);
    var g = el('div', 'nm-grid nm-g3'); b.appendChild(g);
    var ico = { newscam: 'gear', newsmic: 'mic', newsbmic: 'boom' };
    d.gear.forEach(function (it) {
      var c = card(null, 'nm-gear' + (it.has ? '' : ' nm-miss'));
      c.style.textAlign = 'center';
      add(c, svg(ico[it.name] || 'gear'), el('h4', '', it.label), chip(!it.exists ? 'Not available' : it.has ? 'In your bag' : 'Missing', it.has ? 'nm-ok' : 'nm-warn')); g.appendChild(c);
    });
    var c = card('Collect equipment'), row = el('div', 'nm-row');
    var cd = d.cooldown > 0;
    var info = el('div', 'nm-grow');
    add(info, el('div', '', cd ? 'Next free collection in ' + Math.ceil(d.cooldown / 60) + ' min.' : 'Missing gear is issued for free once per hour.'),
      el('div', 'nm-hint', d.needsHQ ? 'You must be standing at the news HQ.' : 'Available anywhere.'));
    var bt = btn('Collect equipment', 'nm-pri nm-big', function (x) {
      x.disabled = true;
      call('equip.collect').then(function (rr) { x.disabled = false; if (result(rr, 'Equipment issued.')) loadGear(); });
    });
    bt.disabled = !d.isReporter || cd;
    add(row, info, bt); c.appendChild(row);
    if (!d.isReporter) c.appendChild(el('div', 'nm-off', 'Only members of the news team can collect equipment.'));
    b.appendChild(c);
  }

  // ---------------------------------------------------------------- ARCHIVE
  var AR = { q: '', f: 'all', t: null };
  function renderArch() {
    mainEl.appendChild(head('Archive', 'Past broadcasts and aired stories.'));
    var bar = el('div', 'nm-bar'), q = input('Search...', 60, AR.q); q.style.width = '28rem';
    var seg = el('div', 'nm-seg');
    [['all', 'All'], ['broadcasts', 'Broadcasts'], ['stories', 'Aired stories']].forEach(function (v) {
      var bb = el('button', AR.f === v[0] ? 'nm-on' : '', v[1]); bb.onclick = function () { AR.f = v[0]; [].forEach.call(seg.children, function (x) { x.classList.toggle('nm-on', x === bb); }); loadArch(); }; seg.appendChild(bb);
    });
    q.oninput = function () { AR.q = q.value; clearTimeout(AR.t); AR.t = setTimeout(loadArch, 300); };
    add(bar, q, seg); mainEl.appendChild(bar);
    ui.arBody = el('div', 'nm-stack'); mainEl.appendChild(ui.arBody); loadArch();
  }
  function loadArch() {
    call('archive.list', { q: AR.q, filter: AR.f }).then(function (r) {
      if (!result(r) || tab !== 'arch') return;
      var b = ui.arBody; clear(b);
      if (AR.f !== 'stories') {
        var c = card('Past broadcasts'), tw = table(['Title', 'Reporter', 'Started', 'Duration', 'Peak viewers']); tw.classList.add('nm-short');
        if (!r.data.broadcasts.length) emptyRow(tw, 'No broadcasts recorded yet.');
        r.data.broadcasts.forEach(function (x) {
          var tr = el('tr'); td(tr, x.title, 'nm-tt'); td(tr, x.reporter); td(tr, fmtDate(x.startedAt)); td(tr, x.duration ? fmtDur(x.duration) : '-'); td(tr, x.peak);
          tw._body.appendChild(tr);
        });
        c.appendChild(tw); b.appendChild(c);
      }
      if (AR.f !== 'broadcasts') {
        var c2 = card('Aired stories', 'nm-cy'), t2 = table(['Title', 'Category', 'Author', 'Aired']); t2.classList.add('nm-short');
        if (!r.data.stories.length) emptyRow(t2, 'No aired stories yet.');
        r.data.stories.forEach(function (x) {
          var tr = el('tr'); td(tr, x.title, 'nm-tt'); td(tr, x.category); td(tr, x.author); td(tr, fmtDate(x.airedAt)); t2._body.appendChild(tr);
        });
        c2.appendChild(t2); b.appendChild(c2);
      }
    });
  }

  // ---------------------------------------------------------------- open / close
  function openMenu(data) {
    S = data || {}; if (S.now) clockOffset = S.now - Date.now() / 1000;
    live.mine = null; NR.editing = null;
    ui = {}; build(); root.classList.add('nm-open'); setTab(tab || 'live');
  }
  function hideMenu() { stopLoops(); root.classList.remove('nm-open'); clear(root); }
  function closeMenu() { hideMenu(); post('menu_close', {}); }

  window.addEventListener('message', function (e) {
    var d = e.data;
    if (!d || typeof d.action !== 'string' || d.action.indexOf('menu:') !== 0) return;
    if (d.action === 'menu:open') openMenu(d.data);
    else if (d.action === 'menu:close') hideMenu();
  });
  window.addEventListener('keydown', function (e) {
    if (!root.classList.contains('nm-open')) return;
    if (e.key === 'Escape') {
      var m = root.querySelector('.nm-modal'); if (m) { m.remove(); return; }
      closeMenu();
    }
  });
})();

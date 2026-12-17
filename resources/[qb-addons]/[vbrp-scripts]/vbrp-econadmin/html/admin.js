(function () {
  'use strict';
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var esc = VB.esc;
  var app = $('#app'), main = $('#main');
  var S = { tab: 'players', tracks: [], max: {}, kinds: [], target: null, profile: null, online: [], logKind: 'transactions', logCid: '' };

  function call(action, payload) { return VB.post('call', { action: action, payload: payload || {} }); }
  function errText(r) {
    if (!r) return 'No response';
    var m = { forbidden: 'Not allowed', rate_limited: 'Slow down', reason_required: 'A reason (3+ characters) is required', bad_amount: 'Amount out of range',
      insufficient_funds: 'Player does not have enough', player_not_online: 'Player must be online', inventory_full: 'Inventory is full', bad_item: 'Unknown item',
      bad_value: 'Value out of range', setting_not_allowed: 'That setting cannot be edited here', shop_unavailable: 'Shop resource is not running',
      refinery_unavailable: 'Refinery resource is not running', not_enough_items: 'Player does not have that many', unknown_citizen: 'Unknown citizen' };
    return m[r.error] || r.error || 'Failed';
  }
  function setMsg(el, ok, text) { if (!el) return; el.className = 'ea-msg ' + (ok ? 'is-good' : 'is-bad'); el.textContent = text; }
  function num(v) { var n = Number(v); return isFinite(n) ? n : NaN; }
  function trackOpts() { return S.tracks.map(function (t) { return '<option value="' + esc(t) + '">' + esc(t) + '</option>'; }).join(''); }

  // ------------------------------------------------------------------ players
  function viewPlayers() {
    main.innerHTML = '<div class="ea-split"><div><div class="ea-toolbar"><input class="vb-input vb-input--search" id="q" placeholder="Name, id or citizenid" style="flex:1"><button class="vb-btn" id="go">Find</button></div>' +
      '<div class="ea-list" id="plist"><div class="vb-skeleton" style="height:40px"></div></div></div><div id="pbox"><div class="vb-empty"><div class="vb-empty__title">Select a player</div><div>Pick someone online or search by name or citizenid.</div></div></div></div>';
    $('#go').onclick = doFind;
    $('#q').addEventListener('keydown', function (e) { if (e.key === 'Enter') doFind(); });
    call('players').then(function (r) {
      if (!r || !r.ok) return;
      S.online = r.players; renderList(r.players.map(function (p) { return { cid: p.cid, name: p.name, id: p.id, online: true, job: p.job }; }));
    });
    if (S.target) loadProfile(S.target);
  }
  function renderList(rows) {
    var el = $('#plist'); if (!el) return;
    if (!rows.length) { el.innerHTML = '<div class="vb-empty"><div>No results</div></div>'; return; }
    el.innerHTML = rows.map(function (p) {
      return '<button class="vb-card is-clickable ea-person' + (S.target === p.cid ? ' is-active' : '') + '" data-cid="' + esc(p.cid) + '"><span>' + esc(p.name) +
        (p.id ? ' <span class="vb-badge vb-badge--muted">' + esc(p.id) + '</span>' : '') + '</span><span class="vb-muted">' + (p.online ? esc(p.job || 'online') : 'offline') + '</span></button>';
    }).join('');
    el.querySelectorAll('.ea-person').forEach(function (b) { b.onclick = function () { S.target = b.dataset.cid; loadProfile(S.target); renderListActive(); }; });
  }
  function renderListActive() { document.querySelectorAll('.ea-person').forEach(function (b) { b.classList.toggle('is-active', b.dataset.cid === S.target); }); }
  function doFind() {
    var q = $('#q').value.trim(); if (!q) return;
    call('find', { q: q }).then(function (r) { if (r && r.ok) renderList(r.results); else VB.toast('error', 'Search', errText(r)); });
  }
  function loadProfile(cid) {
    var box = $('#pbox'); if (!box) return;
    box.innerHTML = '<div class="vb-skeleton" style="height:120px"></div>';
    call('profile', { target: cid }).then(function (r) {
      if (!r || !r.ok) { box.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Could not load</div><div>' + esc(errText(r)) + '</div></div>'; return; }
      S.profile = r; renderProfile(r);
    });
  }
  function renderProfile(p) {
    var box = $('#pbox'); if (!box) return;
    var rows = p.tracks.map(function (t) {
      return '<tr><td>' + esc(t.track) + '</td><td class="is-num">' + VB.fmt.num(t.level) + '</td><td class="is-num">' + VB.fmt.num(t.xp) + '</td><td class="is-num">' + VB.fmt.num(t.rep) + '</td><td>' + esc(t.repTier) + '</td></tr>';
    }).join('');
    var boosters = (p.boosters || []).map(function (b) { return '<span class="vb-badge vb-badge--cyan">' + esc(b.kind) + ' x' + esc(b.multiplier) + '</span>'; }).join(' ') || '<span class="vb-muted">none</span>';
    box.innerHTML =
      '<div class="vb-grid vb-grid--4"><div class="vb-stat"><span class="vb-stat__label">Player</span><span class="vb-stat__value">' + esc(p.name || p.cid) + '</span><span class="vb-stat__sub ea-mono">' + esc(p.cid) + (p.online ? ' - online (' + esc(p.id) + ')' : ' - offline') + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Beach Coins</span><span class="vb-stat__value is-gold">' + VB.fmt.num(p.coins) + '</span><span class="vb-stat__sub">earned ' + VB.fmt.num(p.wallet && p.wallet.lifetimeEarned) + ' / spent ' + VB.fmt.num(p.wallet && p.wallet.lifetimeSpent) + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">General level</span><span class="vb-stat__value is-accent">' + esc((p.tracks[0] || {}).level || 0) + '</span><span class="vb-stat__sub">' + esc(p.job || '') + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Boosters</span><span class="vb-stat__sub">' + boosters + '</span></div></div>' +
      '<div class="ea-forms">' +
      form('coins', 'Beach Coins', '<select class="vb-select" name="op"><option value="add">Give</option><option value="remove">Remove</option></select><input class="vb-input" name="amount" type="number" min="1" max="' + S.max.coins + '" placeholder="Amount">') +
      form('xp', 'Give XP', '<select class="vb-select" name="track">' + trackOpts() + '</select><input class="vb-input" name="amount" type="number" min="1" max="' + S.max.xp + '" placeholder="Amount (multipliers apply)">') +
      form('rep', 'Give reputation', '<select class="vb-select" name="track">' + trackOpts() + '</select><input class="vb-input" name="amount" type="number" min="1" max="' + S.max.rep + '" placeholder="Amount">') +
      form('item', 'Items (online only)', '<select class="vb-select" name="op"><option value="add">Give</option><option value="remove">Remove</option></select><input class="vb-input" name="item" placeholder="item id, e.g. pickaxe"><input class="vb-input" name="amount" type="number" min="1" max="' + S.max.items + '" placeholder="Amount">') +
      form('booster', 'Booster', '<select class="vb-select" name="kind">' + S.kinds.map(function (k) { return '<option>' + esc(k) + '</option>'; }).join('') + '</select><input class="vb-input" name="multiplier" type="number" step="0.1" min="1" max="' + S.max.boosterMult + '" placeholder="Multiplier, e.g. 2"><input class="vb-input" name="minutes" type="number" min="1" max="' + S.max.boosterMinutes + '" placeholder="Minutes">') +
      '</div>' +
      '<div class="vb-section-title" style="margin-top:18px">Progress</div><div class="vb-table-wrap ea-scroll"><table class="vb-table"><thead><tr><th>Track</th><th class="is-num">Level</th><th class="is-num">XP</th><th class="is-num">Rep</th><th>Tier</th></tr></thead><tbody>' + rows + '</tbody></table></div>' +
      '<div class="ea-toolbar" style="margin-top:14px"><button class="vb-btn" id="lg-tx">Coin history</button><button class="vb-btn" id="lg-au">Audit and flags</button></div>';
    box.querySelectorAll('form.ea-form').forEach(function (f) { f.onsubmit = function (e) { e.preventDefault(); submitForm(f); }; });
    $('#lg-tx').onclick = function () { S.logKind = 'transactions'; S.logCid = p.cid; goTab('logs'); };
    $('#lg-au').onclick = function () { S.logKind = 'audit'; S.logCid = p.cid; goTab('logs'); };
  }
  function form(action, title, fields) {
    return '<form class="vb-card ea-form" data-action="' + action + '"><div class="vb-card-title">' + esc(title) + '</div>' + fields +
      '<input class="vb-input" name="reason" maxlength="120" placeholder="Reason (required)"><div class="vb-row"><button class="vb-btn vb-btn--primary vb-btn--sm" type="submit">Apply</button></div><div class="ea-msg"></div></form>';
  }
  function submitForm(f) {
    var action = f.dataset.action, d = { target: S.target }, msg = $('.ea-msg', f);
    new FormData(f).forEach(function (v, k) { d[k] = v; });
    ['amount', 'multiplier', 'minutes'].forEach(function (k) { if (k in d) d[k] = num(d[k]); });
    if (!d.reason || d.reason.trim().length < 3) return setMsg(msg, false, 'Reason required (3+ characters).');
    var line = action + ' ' + (d.op || '') + ' ' + (d.amount !== undefined ? d.amount : '') + ' ' + (d.track || d.item || d.kind || '') + ' for ' + (S.profile && (S.profile.name || S.profile.cid));
    VB.confirm('Confirm', esc(line.replace(/\s+/g, ' ').trim()), 'Apply', d.op === 'remove').then(function (yes) {
      if (!yes) return;
      call(action, d).then(function (r) {
        if (r && r.ok) { setMsg(msg, true, 'Done.'); VB.toast('success', 'Applied', action); loadProfile(S.target); }
        else setMsg(msg, false, errText(r));
      });
    });
  }

  // ------------------------------------------------------------------ settings
  function viewSettings() {
    main.innerHTML = '<div class="vb-skeleton" style="height:80px"></div>';
    call('settings').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Unavailable</div></div>'; return; }
      var s = r.settings || {};
      function val(k, d) { return s[k] === undefined ? d : s[k]; }
      var globals = [
        ['xp.multiplier', 'Global XP multiplier', 'mult', 1], ['rep.multiplier', 'Global rep multiplier', 'mult', 1],
        ['mining.reward_mult', 'Mining reward multiplier', 'mult', 1], ['mining.rare_mult', 'Mining rare chance multiplier', 'mult', 1],
        ['mining.legendary_mult', 'Mining legendary chance multiplier', 'mult', 1], ['referral.reward_coins', 'Referral reward (BC)', 'int', ''],
      ];
      var h = '<div class="vb-section-title">Global</div><div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Setting</th><th>Key</th><th>Value</th><th></th></tr></thead><tbody>';
      globals.forEach(function (g) { h += settingRow(g[1], g[0], val(g[0], g[3]), g[2]); });
      h += settingRow('Shop enabled', 'shop.enabled', val('shop.enabled', true), 'bool') + '</tbody></table></div>';
      h += '<div class="vb-section-title" style="margin-top:18px">XP multiplier per track</div><div class="vb-table-wrap"><table class="vb-table"><tbody>';
      r.tracks.forEach(function (t) { h += settingRow(t, 'xp.multiplier.' + t, val('xp.multiplier.' + t, 1), 'mult'); });
      h += '</tbody></table></div>';
      h += '<div class="vb-section-title" style="margin-top:18px">Mining drop weights (override)</div><div class="vb-table-wrap ea-scroll"><table class="vb-table"><thead><tr><th>Item</th><th>Tier</th><th class="is-num">Base</th><th>Override</th><th></th></tr></thead><tbody>';
      (r.drops || []).forEach(function (d) { h += settingRow(d.item, 'mining.drop.' + d.item, d.override === undefined || d.override === null ? '' : d.override, 'weight', '<td>' + esc(d.tier) + '</td><td class="is-num">' + esc(d.base) + '</td>'); });
      h += '</tbody></table></div>';
      var caps = Object.keys(s).filter(function (k) { return k.indexOf('payout.hourly_cap.') === 0; });
      h += '<div class="vb-section-title" style="margin-top:18px">Hourly payout caps (cash per source)</div><div class="vb-table-wrap"><table class="vb-table"><tbody>';
      caps.forEach(function (k) { h += settingRow(k.replace('payout.hourly_cap.', ''), k, s[k], 'int'); });
      h += '</tbody></table></div><div class="ea-toolbar" style="margin-top:10px"><input class="vb-input" id="cap-src" placeholder="source id, e.g. mining_haul"><input class="vb-input" id="cap-val" type="number" min="0" placeholder="cap"><button class="vb-btn" id="cap-add">Set cap</button><span class="ea-msg" id="cap-msg"></span></div>';
      main.innerHTML = h;
      wireSettings();
      $('#cap-add').onclick = function () {
        var src = $('#cap-src').value.trim(), v = num($('#cap-val').value);
        if (!/^[A-Za-z0-9_\-]{1,40}$/.test(src) || !(v >= 0)) return setMsg($('#cap-msg'), false, 'Bad source or value');
        saveSetting('payout.hourly_cap.' + src, v, false, 'cap set', $('#cap-msg'), viewSettings);
      };
    });
  }
  function settingRow(label, key, value, kind, extra) {
    var input;
    if (kind === 'bool') input = '<select class="vb-select ea-edit" data-key="' + esc(key) + '" data-kind="bool"><option value="true"' + (value === true || value === 'true' ? ' selected' : '') + '>On</option><option value="false"' + (value === false || value === 'false' ? ' selected' : '') + '>Off</option></select>';
    else input = '<input class="vb-input ea-edit" data-key="' + esc(key) + '" data-kind="' + kind + '" type="number" step="any" min="0" value="' + esc(value) + '">';
    return '<tr><td>' + esc(label) + '</td>' + (extra || '<td class="ea-mono vb-muted">' + esc(key) + '</td>') + '<td>' + input + '</td><td><button class="vb-btn vb-btn--sm" data-save="' + esc(key) + '">Save</button> <button class="vb-btn vb-btn--ghost vb-btn--sm" data-reset="' + esc(key) + '">Reset</button></td></tr>';
  }
  function saveSetting(key, value, reset, label, msgEl, after) {
    VB.modal({ title: reset ? 'Reset setting' : 'Change setting', body: '<div class="ea-mono">' + esc(key) + '</div><label class="vb-field"><span class="vb-label">Reason</span><input class="vb-input" id="rsn" maxlength="120"></label>',
      actions: [{ label: 'Cancel', kind: 'ghost', value: false }, { label: 'Apply', kind: 'primary', value: true, onClick: function (panel) { if (($('#rsn', panel).value || '').trim().length < 3) { $('#rsn', panel).focus(); return false; } window.__rsn = $('#rsn', panel).value.trim(); } }] }).then(function (yes) {
      if (!yes) return;
      call('setting', { key: key, value: value, reset: !!reset, reason: window.__rsn }).then(function (r) {
        if (r && r.ok) { VB.toast('success', 'Saved', key); if (after) after(); } else { VB.toast('error', 'Failed', errText(r)); if (msgEl) setMsg(msgEl, false, errText(r)); }
      });
    });
  }
  function wireSettings() {
    main.querySelectorAll('[data-save]').forEach(function (b) {
      b.onclick = function () {
        var el = main.querySelector('[data-key="' + b.dataset.save.replace(/"/g, '') + '"]'); if (!el) return;
        var v = el.dataset.kind === 'bool' ? el.value === 'true' : num(el.value);
        if (el.dataset.kind !== 'bool' && !isFinite(v)) return VB.toast('error', 'Bad value', 'Enter a number');
        saveSetting(b.dataset.save, v, false, '', null, viewSettings);
      };
    });
    main.querySelectorAll('[data-reset]').forEach(function (b) { b.onclick = function () { saveSetting(b.dataset.reset, null, true, '', null, viewSettings); }; });
  }

  // ------------------------------------------------------------------ priced lists (shop / refinery)
  function priceModal(title, current, cb) {
    VB.modal({ title: title, body: '<label class="vb-field"><span class="vb-label">New price</span><input class="vb-input" id="np" type="number" min="0" value="' + esc(current) + '"></label><label class="vb-field"><span class="vb-label">Reason</span><input class="vb-input" id="rsn" maxlength="120"></label>',
      actions: [{ label: 'Cancel', kind: 'ghost', value: false }, { label: 'Apply', kind: 'primary', value: true, onClick: function (panel) {
        var p = num($('#np', panel).value), r = ($('#rsn', panel).value || '').trim();
        if (!(p >= 0) || r.length < 3) return false;
        window.__np = Math.floor(p); window.__rsn = r; } }] }).then(function (yes) { if (yes) cb(window.__np, window.__rsn); });
  }
  function viewShop() {
    main.innerHTML = '<div class="vb-skeleton" style="height:80px"></div>';
    call('shop').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Shop unavailable</div><div>' + esc(errText(r)) + '</div></div>'; return; }
      var st = r.stats || {};
      var h = '<div class="vb-grid vb-grid--4"><div class="vb-stat"><span class="vb-stat__label">Shop</span><span class="vb-stat__value ' + (r.enabled === false ? '' : 'is-cyan') + '">' + (r.enabled === false ? 'Closed' : 'Open') + '</span><span class="vb-stat__sub">toggle in Settings</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Purchases</span><span class="vb-stat__value">' + VB.fmt.num(st.purchases || 0) + '</span><span class="vb-stat__sub">24h: ' + VB.fmt.num((st.last24h || {}).purchases || 0) + '</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Revenue</span><span class="vb-stat__value is-gold">' + VB.fmt.num(st.revenue || 0) + '</span><span class="vb-stat__sub">Beach Coins</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Products</span><span class="vb-stat__value">' + VB.fmt.num(st.activeProducts || 0) + ' / ' + VB.fmt.num(st.products || 0) + '</span><span class="vb-stat__sub">active</span></div></div>' +
        '<div class="ea-toolbar" style="margin-top:14px"><input class="vb-input vb-input--search" id="flt" placeholder="Filter products"></div><div class="vb-table-wrap ea-scroll"><table class="vb-table"><thead><tr><th>Product</th><th>Kind</th><th>Category</th><th class="is-num">Price (BC)</th><th>Active</th><th></th></tr></thead><tbody id="tb"></tbody></table></div>';
      main.innerHTML = h;
      var list = r.products;
      function draw() {
        var q = ($('#flt').value || '').toLowerCase();
        $('#tb').innerHTML = list.filter(function (p) { return !q || (p.name + ' ' + p.sku).toLowerCase().indexOf(q) >= 0; }).map(function (p) {
          return '<tr><td>' + esc(p.name) + '<div class="vb-muted ea-mono">' + esc(p.sku) + '</div></td><td>' + esc(p.kind) + '</td><td>' + esc(p.category) + '</td><td class="is-num vb-coin">' + VB.fmt.num(p.price) + '</td><td>' + (p.active ? 'yes' : 'no') + '</td><td><button class="vb-btn vb-btn--sm" data-id="' + esc(p.id) + '" data-price="' + esc(p.price) + '" data-name="' + esc(p.name) + '">Set price</button></td></tr>';
        }).join('');
        $('#tb').querySelectorAll('button').forEach(function (b) {
          b.onclick = function () {
            priceModal('Price: ' + b.dataset.name, b.dataset.price, function (price, reason) {
              call('shopPrice', { id: Number(b.dataset.id), price: price, reason: reason }).then(function (res) { if (res && res.ok) { VB.toast('success', 'Price updated', b.dataset.name); viewShop(); } else VB.toast('error', 'Failed', errText(res)); });
            });
          };
        });
      }
      $('#flt').oninput = draw; draw();
    });
  }
  function viewRefinery() {
    main.innerHTML = '<div class="vb-skeleton" style="height:80px"></div>';
    call('refinery').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Refinery unavailable</div><div>' + esc(errText(r)) + '</div></div>'; return; }
      main.innerHTML = '<div class="vb-table-wrap ea-scroll"><table class="vb-table"><thead><tr><th>Item</th><th>Tier</th><th class="is-num">Price</th><th class="is-num">Base</th><th class="is-num">Default</th><th class="is-num">Drift %</th><th></th></tr></thead><tbody>' +
        r.prices.map(function (p) { return '<tr><td>' + esc(p.label || p.item) + '<div class="vb-muted ea-mono">' + esc(p.item) + '</div></td><td>' + esc(p.tier) + '</td><td class="is-num vb-cash">' + VB.fmt.num(p.price) + '</td><td class="is-num">' + VB.fmt.num(p.base) + '</td><td class="is-num">' + VB.fmt.num(p.default) + '</td><td class="is-num">' + esc(p.change) + '</td><td><button class="vb-btn vb-btn--sm" data-item="' + esc(p.item) + '" data-price="' + esc(p.price) + '">Set price</button></td></tr>'; }).join('') + '</tbody></table></div>';
      main.querySelectorAll('button[data-item]').forEach(function (b) {
        b.onclick = function () {
          priceModal('Price: ' + b.dataset.item, b.dataset.price, function (price, reason) {
            call('refineryPrice', { item: b.dataset.item, price: price, reason: reason }).then(function (res) { if (res && res.ok) { VB.toast('success', 'Price updated', b.dataset.item); viewRefinery(); } else VB.toast('error', 'Failed', errText(res)); });
          });
        };
      });
    });
  }

  // ------------------------------------------------------------------ logs
  var logOffset = 0;
  function viewLogs() {
    var kinds = [['transactions', 'Coin ledger'], ['audit', 'Audit'], ['flags', 'Flags'], ['admin', 'Admin actions']];
    main.innerHTML = '<div class="ea-toolbar"><div class="vb-chips" id="kinds">' + kinds.map(function (k) { return '<button class="vb-chip' + (S.logKind === k[0] ? ' is-active' : '') + '" data-value="' + k[0] + '">' + k[1] + '</button>'; }).join('') + '</div>' +
      '<input class="vb-input" id="lcid" placeholder="citizenid (optional)" value="' + esc(S.logCid) + '"><button class="vb-btn" id="lgo">Load</button><button class="vb-btn vb-btn--ghost" id="lprev">Newer</button><button class="vb-btn vb-btn--ghost" id="lnext">Older</button></div><div id="lrows"></div>';
    VB.chips('#kinds', function (v) { S.logKind = v; logOffset = 0; load(); });
    $('#lgo').onclick = function () { S.logCid = $('#lcid').value.trim(); logOffset = 0; load(); };
    $('#lprev').onclick = function () { logOffset = Math.max(0, logOffset - 50); load(); };
    $('#lnext').onclick = function () { logOffset += 50; load(); };
    logOffset = 0; load();
    function load() {
      $('#lrows').innerHTML = '<div class="vb-skeleton" style="height:80px"></div>';
      var p = { kind: S.logKind, limit: 50, offset: logOffset }; if (S.logCid) p.citizenid = S.logCid;
      call('logs', p).then(function (r) {
        if (!r || !r.ok) { $('#lrows').innerHTML = '<div class="vb-empty"><div>' + esc(errText(r)) + '</div></div>'; return; }
        if (!r.rows.length) { $('#lrows').innerHTML = '<div class="vb-empty"><div class="vb-empty__title">No rows</div></div>'; return; }
        var h;
        if (r.kind === 'transactions') {
          h = '<thead><tr><th>When</th><th>Citizen</th><th class="is-num">Amount</th><th class="is-num">Balance</th><th>Reason</th><th>Actor</th></tr></thead><tbody>' + r.rows.map(function (x) {
            return '<tr><td class="vb-muted">' + esc(VB.fmt.time(x.created_ts)) + '</td><td class="ea-mono">' + esc(x.citizenid) + '</td><td class="is-num vb-coin">' + (x.amount > 0 ? '+' : '') + VB.fmt.num(x.amount) + '</td><td class="is-num">' + VB.fmt.num(x.balance_after) + '</td><td class="ea-detail">' + esc(x.reason) + '</td><td class="ea-mono">' + esc(x.actor || '') + '</td></tr>'; }).join('');
        } else {
          h = '<thead><tr><th>When</th><th>Sev</th><th>Action</th><th>Actor</th><th>Target</th><th>Detail</th></tr></thead><tbody>' + r.rows.map(function (x) {
            var sevCls = x.severity >= 3 ? 'vb-badge--warn' : (x.severity >= 2 ? 'vb-badge--cyan' : 'vb-badge--muted');
            return '<tr><td class="vb-muted">' + esc(VB.fmt.time(x.created_ts)) + '</td><td><span class="vb-badge ' + sevCls + '">' + esc(x.severity) + '</span></td><td class="ea-mono">' + esc(x.action) + '</td><td class="ea-mono">' + esc(x.actor || '') + '</td><td class="ea-mono">' + esc(x.target || '') + '</td><td class="ea-detail ea-mono">' + esc(x.detail || '') + '</td></tr>'; }).join('');
        }
        $('#lrows').innerHTML = '<div class="vb-table-wrap ea-scroll"><table class="vb-table">' + h + '</tbody></table></div>';
      });
    }
  }

  // ------------------------------------------------------------------ shell
  function goTab(t) {
    S.tab = t;
    document.querySelectorAll('#nav .vb-nav-item').forEach(function (b) { b.classList.toggle('is-active', b.dataset.tab === t); });
    ({ players: viewPlayers, settings: viewSettings, shop: viewShop, refinery: viewRefinery, logs: viewLogs })[t]();
  }
  $('#nav').addEventListener('click', function (e) { var b = e.target.closest('.vb-nav-item'); if (b) goTab(b.dataset.tab); });
  function closeUI() { app.hidden = true; VB.post('close', {}); }
  $('#btn-close').onclick = closeUI;
  VB.onEscape(closeUI);
  VB.onMessage('open', function (d) {
    S.tracks = d.tracks || []; S.max = d.max || {}; S.kinds = d.kinds || []; S.target = null; S.profile = null;
    app.hidden = false; goTab('players');
  });
  VB.onMessage('close', function () { app.hidden = true; });
})();

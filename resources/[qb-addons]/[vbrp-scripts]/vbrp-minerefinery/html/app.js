/* vbrp-minerefinery NUI. Display only: all numbers come from the server and are re-validated there. */
(function () {
  'use strict';
  var $ = function (id) { return document.getElementById(id); };
  var esc = VB.esc;
  var state = { mode: null, data: null, tab: null, steps: {}, filter: 'all', contracts: null, profile: null, sellInputs: {} };

  var TIER_LABEL = { common: 'Common', uncommon: 'Uncommon', rare: 'Rare', legendary: 'Legendary' };
  var STAT_LABEL = {
    refinery_bars: 'Bars refined', refinery_gems_cut: 'Gems cut', refinery_sold_value: 'Sold at the refinery',
    refinery_crafted: 'Items crafted', contracts_done: 'Contracts completed',
    mining_nodes: 'Rock nodes mined', mining_ore: 'Ore units collected', mining_rare: 'Rare finds',
    mining_legendary: 'Legendary finds', mining_hauled: 'Ore units hauled'
  };
  var MINING_ORDER = ['mining_nodes', 'mining_ore', 'mining_rare', 'mining_legendary', 'mining_hauled'];
  var REFINING_ORDER = ['refinery_bars', 'refinery_gems_cut', 'refinery_crafted', 'contracts_done'];

  function img(item, cls) {
    return '<img class="rf-thumb ' + (cls || '') + '" src="nui://qb-inventory/html/images/' + esc(item) + '.png" alt="" onerror="this.style.visibility=\'hidden\'">';
  }
  function tier(t) { return '<span class="' + VB.rarityClass(t) + '">' + esc(TIER_LABEL[t] || t) + '</span>'; }
  function prettyKey(k) {
    if (STAT_LABEL[k]) return STAT_LABEL[k];
    var s = String(k).replace(/_/g, ' ');
    return s.charAt(0).toUpperCase() + s.slice(1);
  }
  function pct(v) { var n = Number(v) || 0; return (n > 0 ? '+' : '') + n.toFixed(1) + '%'; }
  function changeHtml(c) {
    c = Number(c) || 0;
    return '<span class="' + (c > 0.05 ? 'rf-up' : c < -0.05 ? 'rf-down' : 'vb-muted') + '">' + pct(c) + '</span>';
  }

  // ---------- shared side panel ----------
  function trackBlock(name, p, accent) {
    p = p || { level: 0, xp: 0, nextLevelXp: 0, levelXp: 0, rep: 0, repTier: 'Newcomer' };
    var span = Math.max(1, (p.nextLevelXp || 0) - (p.levelXp || 0));
    var cur = Math.max(0, (p.xp || 0) - (p.levelXp || 0));
    var xpTxt = p.maxed ? 'Max level' : VB.fmt.num(cur) + ' / ' + VB.fmt.num(span) + ' XP';
    return '<div class="rf-side-track"><h4>' + esc(name) + '</h4>' +
      '<div class="vb-progress-label"><span>Level ' + (p.level || 0) + '</span><span>' + xpTxt + '</span></div>' +
      '<div class="vb-progress' + (accent ? ' vb-progress--' + accent : '') + '"><div class="vb-progress__bar" style="width:' + (p.maxed ? 100 : Math.min(100, cur / span * 100)) + '%"></div></div>' +
      '<div class="vb-progress-label" style="margin-top:10px"><span>Rep: ' + esc(p.repTier || 'Newcomer') + '</span><span>' + (p.rep || 0) + ' / 1000</span></div>' +
      '<div class="vb-progress vb-progress--good"><div class="vb-progress__bar" style="width:' + Math.min(100, (p.rep || 0) / 10) + '%"></div></div></div>';
  }
  function renderSide(extra) {
    var d = state.data || {};
    var pr = d.progress || {};
    var html = '';
    if (state.mode === 'station') html += trackBlock('Refining', pr, 'cyan');
    else html += trackBlock('Refining', pr.refining, 'cyan') + trackBlock('Mining', pr.mining, '');
    html += extra || '';
    $('side').innerHTML = html;
  }

  // ---------- STATION ----------
  function recipeCard(r) {
    var step = state.steps[r.key] || 1;
    var maxQ = Math.max(1, Math.min(state.data.maxBatch, r.canMake || 1));
    if (step > maxQ) step = maxQ;
    state.steps[r.key] = step;
    var ins = r.inputs.map(function (i) {
      var ok = i.have >= i.need * step;
      return '<div class="rf-line">' + img(i.item, 'rf-thumb--sm') + '<span>' + esc(i.label) + '</span><span class="rf-qty ' + (ok ? 'is-ok' : 'is-missing') + '">' + i.have + ' / ' + (i.need * step) + '</span></div>';
    }).join('');
    if (r.tool) {
      var tOk = r.tool.have && r.tool.durability >= r.tool.wear * step;
      ins += '<div class="rf-line">' + img(r.tool.item, 'rf-thumb--sm') + '<span>' + esc(r.tool.label) + '</span><span class="rf-qty ' + (tOk ? 'is-ok' : 'is-missing') + '">' + (r.tool.have ? r.tool.durability + ' dur' : 'missing') + '</span></div>';
    }
    var outs = r.outputs.map(function (o) {
      return '<div class="rf-line">' + img(o.item, 'rf-thumb--sm') + '<span>' + esc(o.label) + '</span><span class="rf-qty">x' + (o.n * step) + '</span></div>';
    }).join('');
    var meta = '<span class="vb-badge vb-badge--muted">' + (r.secs * step) + 's</span><span class="vb-badge vb-badge--cyan">+' + (r.xp * step) + ' XP</span>';
    if (r.bonusPct > 0) meta += '<span class="vb-badge vb-badge--good">' + r.bonusPct + '% bonus yield</span>';
    if (r.flawPct > 0) meta += '<span class="vb-badge vb-badge--warn">' + r.flawPct + '% flaw risk</span>';
    if (r.sell) meta += '<span class="vb-badge vb-badge--muted">sells $' + VB.fmt.num(r.sell) + '</span>';
    var can = !r.locked && r.canMake >= 1 && (!r.tool || (r.tool.have && r.tool.durability >= r.tool.wear * step)) && !state.data.busy;
    return '<div class="rf-recipe' + (r.locked ? ' is-locked' : '') + '" data-key="' + esc(r.key) + '">' +
      '<div class="rf-recipe__head"><h3>' + esc(r.label) + '</h3>' + (r.locked ? '<span class="vb-badge vb-badge--bad">Refining Lv ' + r.level + '</span>' : (r.level > 0 ? '<span class="vb-badge vb-badge--muted">Lv ' + r.level + '</span>' : '')) + '</div>' +
      '<div class="rf-flow"><div class="rf-flow__col">' + ins + '</div><div class="rf-flow__arrow">&rarr;</div><div class="rf-flow__col">' + outs + '</div></div>' +
      '<div class="rf-meta">' + meta + '</div>' +
      '<div class="rf-foot"><div class="rf-stepper"><button data-act="dec" aria-label="Less">-</button><span>' + step + '</span><button data-act="inc" aria-label="More">+</button></div>' +
      '<button class="vb-btn vb-btn--primary" data-act="start"' + (can ? '' : ' disabled') + '>' + esc(state.data.verb || 'Start') + '</button></div></div>';
  }
  function renderStation() {
    var d = state.data;
    $('title').textContent = d.label;
    $('subtitle').textContent = 'Your Refining level improves yields and lowers flaw risk';
    $('tabs').innerHTML = '';
    var html = '<div class="rf-recipes">' + d.recipes.map(recipeCard).join('') + '</div>';
    if (!d.recipes.length) html = '<div class="vb-empty"><div class="vb-empty__title">Nothing to do here</div></div>';
    $('main').innerHTML = html;
    renderSide('<div class="rf-hint">Jobs run on the server. Stay at the station until the bar finishes.</div>');
  }
  function onStationClick(e) {
    var b = e.target.closest('button[data-act]');
    if (!b) return;
    var card = b.closest('.rf-recipe');
    var key = card.getAttribute('data-key');
    var r = state.data.recipes.filter(function (x) { return x.key === key; })[0];
    if (!r) return;
    var act = b.getAttribute('data-act');
    var maxQ = Math.max(1, Math.min(state.data.maxBatch, r.canMake || 1));
    if (act === 'inc') state.steps[key] = Math.min(maxQ, (state.steps[key] || 1) + 1);
    if (act === 'dec') state.steps[key] = Math.max(1, (state.steps[key] || 1) - 1);
    if (act === 'start') { VB.post('start', { recipe: key, qty: state.steps[key] || 1 }); return; }
    renderStation();
  }

  // ---------- BUYER: sell ----------
  function sellTotal() {
    var t = 0;
    state.data.items.forEach(function (i) { t += Math.min(i.have, state.data.maxQty) * i.price; });
    return t;
  }
  function renderSell() {
    var d = state.data;
    var rows = d.items.map(function (i) {
      var q = state.sellInputs[i.item];
      if (q === undefined) q = i.have;
      q = Math.max(0, Math.min(i.have, Number(q) || 0));
      return '<tr class="' + (i.have ? '' : 'rf-rowhave0') + '" data-item="' + esc(i.item) + '">' +
        '<td><div class="rf-cell">' + img(i.item) + '<span class="rf-name">' + esc(i.label) + '</span></div></td>' +
        '<td>' + tier(i.tier) + '</td>' +
        '<td class="is-num vb-num">' + i.have + '</td>' +
        '<td class="is-num vb-num vb-cash">$' + VB.fmt.num(i.price) + '</td>' +
        '<td class="is-num">' + changeHtml(i.change) + '</td>' +
        '<td class="is-num"><input class="vb-input rf-qtyinput" type="number" min="0" max="' + Math.min(i.have, d.maxQty) + '" value="' + q + '"' + (i.have ? '' : ' disabled') + '></td>' +
        '<td class="is-num"><button class="vb-btn vb-btn--sm" data-act="sell1"' + (i.have ? '' : ' disabled') + '>Sell</button></td></tr>';
    }).join('');
    var total = sellTotal();
    $('main').innerHTML = '<div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Item</th><th>Tier</th><th class="is-num">You have</th><th class="is-num">Price</th><th class="is-num">Today</th><th class="is-num">Quantity</th><th></th></tr></thead><tbody>' + rows + '</tbody></table></div>' +
      '<div class="rf-bar"><div><div class="rf-hint">Prices drift a little every day with supply. Hourly sales limit applies.</div></div><div class="vb-spacer"></div>' +
      '<span>Everything you carry here: <span class="vb-cash">$' + VB.fmt.num(total) + '</span></span><button class="vb-btn vb-btn--primary" data-act="sellall"' + (total ? '' : ' disabled') + '>Sell all</button></div>';
  }
  function afterSell(res) {
    if (!res) return;
    if (res.ok) VB.toast('success', 'Sold', res.msg, 3500);
    else VB.toast('error', 'Could not sell', res.msg || 'Try again.', 4500);
    state.sellInputs = {};
    VB.post('refresh', {}).then(function (d) {
      if (d && d.ok) { state.data = d; $('coins').textContent = VB.fmt.coins(d.coins); render(); }
    });
  }
  function onSellClick(e) {
    var b = e.target.closest('button[data-act]');
    if (!b) return;
    var act = b.getAttribute('data-act');
    if (act === 'sell1') {
      var tr = b.closest('tr'), item = tr.getAttribute('data-item');
      var q = Math.floor(Number(tr.querySelector('input').value) || 0);
      if (q < 1) return;
      var sel = {}; sel[item] = q;
      VB.post('sell', { sel: sel }).then(afterSell);
    } else if (act === 'sellall') {
      VB.confirm('Sell everything?', 'This sells all matching items you carry for about <span class="vb-cash">$' + VB.fmt.num(sellTotal()) + '</span>.', 'Sell all').then(function (ok) {
        if (ok) VB.post('sell', { sel: 'all' }).then(afterSell);
      });
    }
  }
  function onSellInput(e) {
    var tr = e.target.closest('tr');
    if (!tr || !e.target.classList.contains('rf-qtyinput')) return;
    state.sellInputs[tr.getAttribute('data-item')] = e.target.value;
  }

  // ---------- Price board ----------
  function renderBoard() {
    var list = state.mode === 'buyer' && state.profile ? state.profile.board : state.data.items;
    var chips = ['all', 'common', 'uncommon', 'rare', 'legendary'].map(function (t) {
      return '<button class="vb-chip' + (state.filter === t ? ' is-active' : '') + '" data-value="' + t + '">' + (t === 'all' ? 'All tiers' : TIER_LABEL[t]) + '</button>';
    }).join('');
    var rows = list.filter(function (i) { return state.filter === 'all' || i.tier === state.filter; }).map(function (i) {
      return '<tr><td><div class="rf-cell">' + img(i.item) + '<span class="rf-name">' + esc(i.label) + '</span></div></td><td>' + tier(i.tier) + '</td>' +
        '<td class="is-num vb-num vb-muted">$' + VB.fmt.num(i.base) + '</td><td class="is-num vb-num vb-cash">$' + VB.fmt.num(i.price) + '</td><td class="is-num">' + changeHtml(i.change) + '</td></tr>';
    }).join('');
    $('main').innerHTML = '<div class="rf-pad"><div class="vb-row vb-wrap"><div class="vb-chips" id="chips">' + chips + '</div><span class="rf-hint">Prices move by up to 10% a day. Heavy selling pushes a price down.</span></div>' +
      '<div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Item</th><th>Tier</th><th class="is-num">Base</th><th class="is-num">Today</th><th class="is-num">Change</th></tr></thead><tbody>' + rows + '</tbody></table></div></div>';
    VB.chips('#chips', function (v) { state.filter = v; renderBoard(); });
  }

  // ---------- Contracts ----------
  function contractCard(c) {
    var rew = '<span class="vb-cash">$' + VB.fmt.num(c.cash) + '</span><span class="vb-cyan">+' + c.xp + ' XP</span><span>+' + c.rep + ' rep</span>' + (c.bc ? '<span class="vb-coin">+' + c.bc + ' BC</span>' : '');
    var body = '<div class="rf-contract__top">' + img(c.item) + '<h3>Deliver ' + c.qty + 'x ' + esc(c.label) + '</h3>' + tier(c.tier) + '</div><div class="rf-rewards">' + rew + '</div>';
    var left = '<span class="vb-badge vb-badge--muted">' + VB.fmt.duration(c.expiresIn) + ' left</span>';
    if (c.mine) {
      var have = Math.min(c.have || 0, c.qty), ok = have >= c.qty;
      body += '<div><div class="vb-progress-label"><span>Items on you</span><span>' + (c.have || 0) + ' / ' + c.qty + '</span></div><div class="vb-progress vb-progress--good"><div class="vb-progress__bar" style="width:' + (have / c.qty * 100) + '%"></div></div></div>' +
        '<div class="rf-actions">' + left + '<div class="vb-spacer"></div><button class="vb-btn vb-btn--ghost vb-btn--sm" data-act="abandon" data-id="' + c.id + '">Return</button><button class="vb-btn vb-btn--primary" data-act="turnin" data-id="' + c.id + '"' + (ok ? '' : ' disabled') + '>Turn in</button></div>';
    } else {
      body += '<div class="rf-actions">' + left + (c.locked ? '<span class="vb-badge vb-badge--bad">Refining Lv ' + c.needLevel + (c.needRep ? ' / Mining rep ' + c.needRep : '') + '</span>' : '') +
        '<div class="vb-spacer"></div><button class="vb-btn vb-btn--primary" data-act="accept" data-id="' + c.id + '"' + (c.locked ? ' disabled' : '') + '>Accept</button></div>';
    }
    return '<div class="rf-contract' + (c.mine ? ' is-mine' : '') + (c.locked ? ' is-locked' : '') + '">' + body + '</div>';
  }
  function renderContracts() {
    var c = state.contracts;
    if (!c) { $('main').innerHTML = '<div class="vb-skeleton" style="height:120px"></div>'; return; }
    var mine = c.mine.map(contractCard).join('') || '<div class="vb-empty"><div class="vb-empty__title">No active contracts</div><div>Accept one from the board.</div></div>';
    var board = c.board.map(contractCard).join('') || '<div class="vb-empty"><div class="vb-empty__title">Board is empty</div><div>New contracts appear every few minutes.</div></div>';
    $('main').innerHTML = '<div class="rf-cols"><div><div class="vb-section-title">My contracts (' + c.mine.length + ' / ' + c.max + ')</div>' + mine + '</div><div><div class="vb-section-title">Open board</div>' + board + '</div></div>';
  }
  function loadContracts(msg) {
    VB.post('contracts', {}).then(function (res) {
      if (res && res.ok) { state.contracts = res; state.data.progress = res.progress; if (msg) VB.toast('success', 'Contracts', msg, 3000); if (state.tab === 'contracts') { renderContracts(); renderSide(); } }
      else if (res && res.msg) VB.toast('error', 'Contracts', res.msg, 4000);
    });
  }
  function onContractClick(e) {
    var b = e.target.closest('button[data-act]');
    if (!b) return;
    var act = b.getAttribute('data-act'), id = Number(b.getAttribute('data-id'));
    var map = { accept: 'contractAccept', abandon: 'contractAbandon', turnin: 'contractTurnin' };
    if (!map[act]) return;
    b.disabled = true;
    VB.post(map[act], { id: id }).then(function (res) {
      if (!res) return;
      if (res.ok) {
        state.contracts = res; state.data.progress = res.progress;
        VB.toast(act === 'turnin' ? 'reward' : 'success', act === 'turnin' ? 'Contract complete' : 'Contracts', res.msg, 4000);
        renderContracts(); renderSide();
        VB.post('refresh', {}).then(function (d) { if (d && d.ok) { state.data = d; $('coins').textContent = VB.fmt.coins(d.coins); } });
      } else { VB.toast('error', 'Contracts', res.msg || 'Failed.', 4500); b.disabled = false; }
    });
  }

  // ---------- Statistics ----------
  function renderStats() {
    var p = state.profile;
    if (!p) { $('main').innerHTML = '<div class="vb-skeleton" style="height:120px"></div>'; return; }
    var rf = p.progress.refining, mn = p.progress.mining;
    function track(name, t, cls) {
      var span = Math.max(1, (t.nextLevelXp || 0) - (t.levelXp || 0)), cur = Math.max(0, (t.xp || 0) - (t.levelXp || 0));
      return '<div class="rf-track"><div class="rf-track__head"><span class="rf-lvl">' + t.level + '</span><h3>' + name + '</h3><span class="vb-badge vb-badge--muted">' + esc(t.repTier) + '</span></div>' +
        '<div class="vb-progress-label"><span>' + (t.maxed ? 'Max level' : VB.fmt.num(cur) + ' / ' + VB.fmt.num(span) + ' XP') + '</span><span>Rep ' + t.rep + ' / 1000</span></div>' +
        '<div class="vb-progress vb-progress--lg' + (cls ? ' vb-progress--' + cls : '') + '"><div class="vb-progress__bar" style="width:' + (t.maxed ? 100 : Math.min(100, cur / span * 100)) + '%"></div></div></div>';
    }
    var tiles = '<div class="vb-stat"><span class="vb-stat__label">Sold at refinery</span><span class="vb-stat__value is-cyan">' + VB.fmt.cash(p.sold) + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Contracts done</span><span class="vb-stat__value">' + VB.fmt.num(p.contractsDone) + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Beach Coins</span><span class="vb-stat__value is-gold">' + VB.fmt.num(p.coins) + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Items crafted</span><span class="vb-stat__value is-accent">' + VB.fmt.num(statVal(p, 'refinery_crafted')) + '</span></div>';
    function group(title, order, extraPrefix) {
      var known = order;
      var more = p.stats.filter(function (s) { return s.key.indexOf(extraPrefix) === 0 && order.indexOf(s.key) < 0 && s.key !== 'refinery_sold_value'; }).map(function (s) { return s.key; });
      var rows = known.concat(more).map(function (k) {
        return '<tr><td>' + esc(prettyKey(k)) + '</td><td class="is-num vb-num">' + VB.fmt.num(statVal(p, k)) + '</td></tr>';
      }).join('') || '<tr><td colspan="2" class="vb-muted">Nothing recorded yet.</td></tr>';
      return '<div><div class="vb-section-title">' + title + '</div><div class="vb-table-wrap"><table class="vb-table"><tbody>' + rows + '</tbody></table></div></div>';
    }
    var ms = p.milestones.map(function (m) {
      return '<span class="vb-badge ' + (p.sold >= m.value ? 'vb-badge--good' : 'vb-badge--muted') + '">' + VB.fmt.cash(m.value) + ' sold: +' + m.bc + ' BC</span>';
    }).join('');
    $('main').innerHTML = '<div class="rf-pad"><div class="vb-grid vb-grid--4">' + tiles + '</div>' +
      '<div class="vb-grid vb-grid--2">' + track('Mining', mn, '') + track('Refining', rf, 'cyan') + '</div>' +
      '<div class="vb-grid vb-grid--2">' + group('Mining statistics', MINING_ORDER, 'mining_') + group('Refining statistics', REFINING_ORDER, 'refinery_') + '</div>' +
      '<div><div class="vb-section-title">Selling milestones</div><div class="rf-ms">' + ms + '</div></div></div>';
  }
  function statVal(p, key) {
    for (var i = 0; i < p.stats.length; i++) if (p.stats[i].key === key) return p.stats[i].value;
    return key === 'contracts_done' ? (p.contractsDone || 0) : null;
  }

  // ---------- tabs / render ----------
  function buildTabs() {
    var d = state.data, tabs = [{ id: 'sell', label: 'Sell' }, { id: 'board', label: 'Price board' }];
    if (d.office) tabs.push({ id: 'contracts', label: 'Contracts' });
    if (d.stats) tabs.push({ id: 'stats', label: 'Statistics' });
    $('tabs').innerHTML = tabs.map(function (t) {
      return '<button class="vb-nav-item' + (state.tab === t.id ? ' is-active' : '') + '" data-tab="' + t.id + '">' + t.label + '</button>';
    }).join('');
  }
  function render() {
    var d = state.data;
    $('coins').textContent = VB.fmt.coins(d.coins || 0);
    if (state.mode === 'station') return renderStation();
    $('title').textContent = d.label;
    $('subtitle').textContent = 'Prices are set by the server';
    buildTabs();
    if (state.tab === 'sell') renderSell();
    else if (state.tab === 'board') renderBoard();
    else if (state.tab === 'contracts') renderContracts();
    else if (state.tab === 'stats') renderStats();
    renderSide();
  }
  function setTab(t) {
    state.tab = t;
    render();
    if (t === 'contracts') loadContracts();
    if (t === 'stats' || t === 'board') {
      VB.post('profile', {}).then(function (res) {
        if (res && res.ok) { state.profile = res; if (state.tab === t) render(); }
      });
    }
  }

  $('tabs').addEventListener('click', function (e) { var b = e.target.closest('[data-tab]'); if (b) setTab(b.getAttribute('data-tab')); });
  $('main').addEventListener('click', function (e) {
    if (state.mode === 'station') return onStationClick(e);
    if (state.tab === 'sell') return onSellClick(e);
    if (state.tab === 'contracts') return onContractClick(e);
  });
  $('main').addEventListener('input', onSellInput);
  $('close').addEventListener('click', function () { VB.post('close', {}); });
  VB.onEscape(function () { VB.post('close', {}); });

  VB.onMessage('open', function (d) {
    state = { mode: d.mode, data: d, tab: d.mode === 'buyer' ? 'sell' : null, steps: {}, filter: 'all', contracts: null, profile: null, sellInputs: {} };
    $('app').hidden = false;
    render();
  });
  VB.onMessage('close', function () { $('app').hidden = true; });
})();

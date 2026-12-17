/* vbrp-progression NUI. Server state in, intent out; nothing here is trusted by the server. */
(function () {
  'use strict';
  var esc = VB.esc, fmt = VB.fmt;
  var $app = document.getElementById('app'), $main = document.getElementById('main'), $nav = document.getElementById('nav');

  var TABS = [
    { id: 'overview', label: 'Overview' },
    { id: 'achievements', label: 'Achievements' },
    { id: 'rewards', label: 'Level rewards' },
    { id: 'stats', label: 'Stats' },
    { id: 'referral', label: 'Referral' },
    { id: 'perks', label: 'Titles & perks' }
  ];
  var BOOSTER_LABEL = { xp: 'XP boost', rep: 'Reputation boost', mining_luck: 'Mining luck' };
  var CHECK = '<svg class="pg-check" viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';

  var S = null;            // last state from the server
  var stateAt = 0;         // Date.now() when S arrived (booster countdowns)
  var tab = 'overview';
  var ui = { achFilter: 'all', achGroup: 'all', rewardTrack: 'all', busy: false, redeemText: '' };

  function num(n) { n = Number(n); return isFinite(n) ? n : 0; }
  function hours(min) { min = Math.floor(num(min)); var h = Math.floor(min / 60), m = min % 60; return h > 0 ? h + 'h ' + (m < 10 ? '0' : '') + m + 'm' : m + 'm'; }
  function clock(sec) {
    sec = Math.max(0, Math.floor(sec));
    var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60, p = function (x) { return (x < 10 ? '0' : '') + x; };
    return h > 0 ? h + ':' + p(m) + ':' + p(s) : m + ':' + p(s);
  }
  function rw(part) {
    var cls = /\bBC$/.test(part) ? ' is-bc' : (/^Title:/.test(part) ? ' is-title' : '');
    return '<span class="pg-rw' + cls + '">' + esc(part) + '</span>';
  }
  function rewards(list) { return (list && list.length) ? list.map(rw).join('') : '<span class="pg-rw">No reward</span>'; }
  function trackLabel(id) { var t = (S.tracks || []).filter(function (x) { return x.id === id; })[0]; return t ? t.label : id; }

  /* ---------------------------------------------------------------- shell */
  function renderHeader() {
    document.getElementById('whoName').textContent = S.name || 'Progress';
    document.getElementById('whoTitle').textContent = S.activeTitleLabel || 'No title selected';
    document.getElementById('coins').textContent = fmt.coins(S.coins);
  }
  function claimable() { return (S.levelRewards || []).filter(function (r) { return r.state === 'claimable'; }).length; }
  function pendingPerks() { return (S.perks || []).filter(function (p) { return p.kind === 'voucher' || p.kind === 'item_pending'; }).length; }
  function renderNav() {
    var badges = { rewards: claimable(), perks: pendingPerks() };
    $nav.innerHTML = TABS.map(function (t) {
      var b = badges[t.id] ? '<span class="vb-badge">' + badges[t.id] + '</span>' : '';
      return '<button type="button" class="vb-nav-item' + (t.id === tab ? ' is-active' : '') + '" data-tab="' + t.id + '">' + esc(t.label) + b + '</button>';
    }).join('');
  }

  /* ---------------------------------------------------------------- overview */
  function trackCard(t) {
    var idle = t.level <= 0 && t.xp <= 0 && t.rep <= 0;
    var span = Math.max(1, t.nextLevelXp - t.levelXp);
    var cur = t.maxed ? span : Math.max(0, t.xp - t.levelXp);
    var pct = t.maxed ? 100 : Math.min(100, (cur / span) * 100);
    var ri = t.rep_info || { tierIndex: 1, pct: 0 };
    var ticks = '';
    for (var i = 1; i <= 5; i++) {
      var f = i < ri.tierIndex ? 100 : (i === ri.tierIndex ? (ri.nextAt ? ri.pct * 100 : 100) : 0);
      ticks += '<div class="pg-tick"><i style="width:' + f.toFixed(1) + '%"></i></div>';
    }
    var xpLine = t.maxed ? 'Max level' : fmt.num(cur) + ' / ' + fmt.num(span) + ' XP';
    var nxt = t.maxed ? '' : 'to level ' + (t.level + 1);
    return '<div class="pg-track' + (idle ? ' is-idle' : '') + (t.maxed ? ' is-max' : '') + '">' +
      '<div class="pg-lvl"><b>' + t.level + '</b><span>Level</span></div>' +
      '<div><div class="pg-track__name">' + esc(t.label) + (idle ? '<em>Not started</em>' : '') + '</div>' +
      '<div class="vb-progress"><div class="vb-progress__bar" style="width:' + pct.toFixed(1) + '%"></div></div>' +
      '<div class="pg-xp"><span>' + xpLine + '</span><span>' + nxt + '</span></div>' +
      '<div class="pg-rep"><div class="pg-rep__head"><span class="pg-rep__tier">' + esc(ri.tier || 'Newcomer') + '</span>' +
      '<span class="pg-rep__next">' + (ri.nextAt ? fmt.num(t.rep) + ' / ' + fmt.num(ri.nextAt) + ' rep to ' + esc(ri.nextTier) : fmt.num(t.rep) + ' rep, top tier') + '</span></div>' +
      '<div class="pg-ticks">' + ticks + '</div></div></div></div>';
  }
  function achCard(a) {
    var pct = a.goal > 0 ? Math.min(100, (a.cur / a.goal) * 100) : 0;
    var done = a.unlocked;
    var meter = done
      ? '<div class="pg-ach__date">' + CHECK + 'Unlocked' + (a.unlockedAt ? ' ' + esc(fmt.time(a.unlockedAt).slice(0, 10)) : '') + '</div>'
      : '<div><div class="pg-ach__prog"><span>' + fmt.num(a.cur) + ' / ' + fmt.num(a.goal) + '</span><span>' + Math.floor(pct) + '%</span></div>' +
        '<div class="vb-progress"><div class="vb-progress__bar" style="width:' + pct.toFixed(1) + '%"></div></div></div>';
    return '<div class="pg-ach' + (done ? ' is-done' : ' is-locked') + '" data-r="' + esc(a.rarity) + '">' +
      '<div class="pg-ach__top"><span class="pg-ach__name" title="' + esc(a.name) + '">' + esc(a.name) + '</span><span class="' + VB.rarityClass(a.rarity) + '">' + esc(a.rarity) + '</span></div>' +
      '<div class="pg-ach__desc">' + esc(a.desc) + '</div>' + meter +
      '<div class="pg-reward">' + rewards(a.reward) + '</div></div>';
  }
  function boosterRows() {
    var b = S.boosters || [];
    if (!b.length) return '<div class="pg-none">No boosters active. Level rewards and achievements can grant XP, reputation and mining luck boosters.</div>';
    return '<div class="pg-boost">' + b.map(function (x) {
      return '<div class="pg-boost__row"><span class="pg-boost__mult">x' + esc(num(x.multiplier).toFixed(2).replace(/\.?0+$/, '')) + '</span><span>' + esc(BOOSTER_LABEL[x.kind] || x.kind) +
        '</span><span class="pg-boost__time" data-rem="' + num(x.remaining) + '">' + clock(num(x.remaining)) + '</span></div>';
    }).join('') + '</div>';
  }
  function closest() {
    return S.achievements.filter(function (a) { return !a.unlocked && a.cur > 0; })
      .sort(function (a, b) { return (b.cur / b.goal) - (a.cur / a.goal); }).slice(0, 3);
  }
  function renderOverview() {
    var g = S.tracks.filter(function (t) { return t.id === 'general'; })[0] || S.tracks[0];
    var span = Math.max(1, g.nextLevelXp - g.levelXp), cur = g.maxed ? span : Math.max(0, g.xp - g.levelXp);
    var pct = g.maxed ? 100 : Math.min(100, cur / span * 100);
    var ready = claimable();
    var pctA = S.achievementsTotal ? S.achievementsUnlocked / S.achievementsTotal * 100 : 0;
    var h = '';
    h += '<div class="pg-top">' +
      '<div class="pg-hero"><div class="pg-hero__lvl"><b>' + g.level + '</b><span>General</span></div><div>' +
      '<h3>' + esc(S.name) + (S.activeTitleLabel ? ' <span class="vb-cyan" style="font-weight:600">&middot; ' + esc(S.activeTitleLabel) + '</span>' : '') + '</h3>' +
      '<div class="vb-progress-label"><span>' + (g.maxed ? 'Max level' : fmt.num(cur) + ' / ' + fmt.num(span) + ' XP') + '</span><span>' + (g.maxed ? '' : 'Level ' + (g.level + 1)) + '</span></div>' +
      '<div class="vb-progress vb-progress--lg"><div class="vb-progress__bar" style="width:' + pct.toFixed(1) + '%"></div></div></div></div>' +
      '<div class="vb-stat"><div class="vb-stat__label">Achievements</div><div class="vb-stat__value">' + S.achievementsUnlocked + '<span class="vb-dim" style="font-size:.55em"> / ' + S.achievementsTotal + '</span></div>' +
      '<div class="vb-progress vb-progress--cyan" style="margin-top:6px;height:6px"><div class="vb-progress__bar" style="width:' + pctA.toFixed(1) + '%"></div></div></div>' +
      '<div class="vb-stat"><div class="vb-stat__label">Time played</div><div class="vb-stat__value is-cyan">' + hours(S.playtime) + '</div><div class="vb-stat__sub">on this character</div></div>' +
      '<div class="vb-stat"><div class="vb-stat__label">Rewards ready</div><div class="vb-stat__value ' + (ready ? 'is-accent' : '') + '">' + ready + '</div><div class="vb-stat__sub">' + (ready ? 'open Level rewards to claim' : 'nothing waiting') + '</div></div>' +
      '</div>';
    var near = closest();
    h += '<div class="pg-cols pg-cols--wide">' +
      '<div><div class="pg-section"><h3>Boosters</h3></div>' + boosterRows() + '</div>' +
      '<div><div class="pg-section"><h3>Closest achievements</h3></div>' +
      (near.length ? '<div class="pg-ach-grid pg-ach-grid--tight">' + near.map(achCard).join('') + '</div>'
        : '<div class="pg-none">Start working and your nearest goals appear here.</div>') + '</div></div>';
    h += '<div class="pg-section"><h3>Tracks</h3><small>level, XP to next level and reputation tier for each trade</small></div>';
    var order = S.tracks.filter(function (t) { return t.id !== 'general'; }).sort(function (a, b) {
      return (b.xp + b.rep * 3) - (a.xp + a.rep * 3);
    });
    h += '<div class="pg-tracks">' + order.map(trackCard).join('') + '</div>';
    return h;
  }

  /* ---------------------------------------------------------------- achievements */
  function renderAchievements() {
    var groups = []; S.achievements.forEach(function (a) { if (groups.indexOf(a.group) < 0) groups.push(a.group); });
    var list = S.achievements.filter(function (a) {
      if (ui.achGroup !== 'all' && a.group !== ui.achGroup) return false;
      if (ui.achFilter === 'unlocked') return a.unlocked;
      if (ui.achFilter === 'locked') return !a.unlocked;
      if (ui.achFilter === 'progress') return !a.unlocked && a.cur > 0;
      return true;
    });
    list.sort(function (a, b) {
      if (a.unlocked !== b.unlocked) return a.unlocked ? 1 : -1;
      if (a.unlocked) return num(b.unlockedAt) - num(a.unlockedAt);
      return (b.cur / b.goal) - (a.cur / a.goal);
    });
    var chips = [['all', 'All'], ['progress', 'In progress'], ['locked', 'Locked'], ['unlocked', 'Unlocked']].map(function (c) {
      return '<button type="button" class="vb-chip' + (ui.achFilter === c[0] ? ' is-active' : '') + '" data-ach="' + c[0] + '">' + c[1] + '</button>';
    }).join('');
    var sel = '<select class="vb-select" id="achGroup"><option value="all">All categories</option>' + groups.map(function (g) {
      return '<option value="' + esc(g) + '"' + (ui.achGroup === g ? ' selected' : '') + '>' + esc(g) + '</option>';
    }).join('') + '</select>';
    return '<div class="pg-filters"><div class="vb-chips">' + chips + '</div>' + sel + '<span class="vb-spacer"></span><span class="vb-muted">' +
      S.achievementsUnlocked + ' of ' + S.achievementsTotal + ' unlocked</span></div>' +
      (list.length ? '<div class="pg-ach-grid">' + list.map(achCard).join('') + '</div>' :
        '<div class="vb-empty"><div class="vb-empty__title">Nothing here</div>No achievements match this filter.</div>');
  }

  /* ---------------------------------------------------------------- level rewards */
  function renderRewards() {
    var tracksWith = S.tracks.filter(function (t) { return S.levelRewards.some(function (r) { return r.track === t.id; }); });
    var side = '<button type="button" class="vb-nav-item' + (ui.rewardTrack === 'all' ? ' is-active' : '') + '" data-rt="all">All tracks' + (claimable() ? '<span class="vb-badge">' + claimable() + '</span>' : '') + '</button>' +
      tracksWith.map(function (t) {
        var n = S.levelRewards.filter(function (r) { return r.track === t.id && r.state === 'claimable'; }).length;
        return '<button type="button" class="vb-nav-item' + (ui.rewardTrack === t.id ? ' is-active' : '') + '" data-rt="' + esc(t.id) + '">' + esc(t.label) +
          '<span class="vb-dim" style="margin-left:auto;font-size:.82em">L' + t.level + '</span>' + (n ? '<span class="vb-badge" style="margin-left:8px">' + n + '</span>' : '') + '</button>';
      }).join('');
    var rows = S.levelRewards.filter(function (r) { return ui.rewardTrack === 'all' ? true : r.track === ui.rewardTrack; });
    var order = { claimable: 0, locked: 1, claimed: 2 };
    rows.sort(function (a, b) { return order[a.state] - order[b.state] || (a.track === b.track ? a.level - b.level : (a.track < b.track ? -1 : 1)); });
    var lv = {}; S.tracks.forEach(function (t) { lv[t.id] = t.level; });
    var list = rows.map(function (r) {
      var action = r.state === 'claimable'
        ? '<button type="button" class="vb-btn vb-btn--primary" data-claim="' + esc(r.track) + ':' + r.level + '">Claim</button>'
        : (r.state === 'claimed' ? '<span class="vb-good" style="font-weight:700">Claimed</span>'
          : '<span class="pg-lr-need">Reach level ' + r.level + '<br>(you are ' + (lv[r.track] || 0) + ')</span>');
      return '<div class="pg-lr-row is-' + r.state + '"><div class="pg-lr-lv">' + r.level + '<small>' + esc(trackLabel(r.track)) + '</small></div>' +
        '<div class="pg-reward" style="margin:0">' + rewards(r.reward) + '</div><div>' + action + '</div></div>';
    }).join('');
    var head = '<div class="pg-filters"><span class="vb-muted">Each reward can be claimed once per character. Items that do not fit your inventory wait under Titles &amp; perks.</span><span class="vb-spacer"></span>' +
      '<button type="button" class="vb-btn vb-btn--primary"' + (claimable() ? '' : ' disabled') + ' id="claimAll">Claim all (' + claimable() + ')</button></div>';
    return head + '<div class="pg-lr"><div class="pg-lr-side">' + side + '</div><div class="pg-lr-list">' + (list || '<div class="vb-empty">No rewards.</div>') + '</div></div>';
  }

  /* ---------------------------------------------------------------- stats */
  function renderStats() {
    var groups = {}, order = [];
    S.stats.forEach(function (s) { if (!groups[s.group]) { groups[s.group] = []; order.push(s.group); } groups[s.group].push(s); });
    var out = order.map(function (g) {
      return '<div class="pg-stat-group"><h4>' + esc(g) + '</h4>' + groups[g].map(function (s) {
        var v = s.kind === 'minutes' ? hours(s.value) : (s.kind === 'cash' ? fmt.cash(s.value) : fmt.num(s.value));
        return '<div class="pg-stat-row' + (num(s.value) === 0 ? ' is-zero' : '') + '"><span>' + esc(s.label) + '</span><b>' + esc(v) + '</b></div>';
      }).join('') + '</div>';
    }).join('');
    return '<div class="pg-stats">' + out + '</div>';
  }

  /* ---------------------------------------------------------------- referral */
  var STATUS = { pending: ['Waiting', 'muted'], active: ['In progress', 'cyan'], complete: ['Complete', 'good'], held: ['Under review', 'warn'], revoked: ['Revoked', 'bad'] };
  function statusBadge(s) { var x = STATUS[s] || [s, 'muted']; return '<span class="vb-badge vb-badge--' + x[1] + '">' + esc(x[0]) + '</span>'; }
  function renderReferral() {
    var R = S.referral;
    if (!R) return '<div class="vb-empty"><div class="vb-empty__title">Referral unavailable</div>Try again in a moment.</div>';
    var stages = R.stages.map(function (s) {
      return '<div class="pg-step"><div class="pg-step__n">' + s.id + '</div><div><b>' + esc(s.label) + '</b><small>Friend reaches level ' + s.anyLevel + ' in any trade and ' + hours(s.minutes) + ' played</small></div>' +
        '<span class="pg-rw is-bc">' + fmt.coins(s.coins) + '</span></div>';
    }).join('');
    var left = '<div class="pg-panel"><h4>Your referral code</h4>' +
      '<div class="pg-code"><div class="pg-code__val" id="myCode">' + esc(R.code || '------') + '</div><button type="button" class="vb-btn" id="copyCode">Copy</button></div>' +
      '<div class="pg-note">Give this code to a new player. They enter it with <span class="vb-kbd">/referral ' + esc(R.code || 'CODE') + '</span> in their first ' + R.windowHours + ' hours. You are paid as they progress.</div>' +
      '<div class="pg-mini"><div class="vb-stat"><div class="vb-stat__label">BC earned</div><div class="vb-stat__value is-gold">' + fmt.num(R.totalEarned) + '</div></div>' +
      '<div class="vb-stat"><div class="vb-stat__label">Referred</div><div class="vb-stat__value">' + R.total + '<span class="vb-dim" style="font-size:.55em"> / ' + R.maxTotal + '</span></div></div>' +
      '<div class="vb-stat"><div class="vb-stat__label">Today</div><div class="vb-stat__value">' + R.today + '<span class="vb-dim" style="font-size:.55em"> / ' + R.maxPerDay + '</span></div></div></div></div>' +
      '<div class="pg-panel"><h4>Payout stages</h4><div class="pg-steps">' + stages + '</div>' +
      '<div class="pg-note">Each stage pays once, when your friend meets both goals.</div></div>' +
      '<div class="pg-panel"><h4>People you referred</h4>' + (R.referrals.length ?
        '<div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Player</th><th>Status</th><th class="is-num">Stage</th><th class="is-num">Paid</th><th>Joined</th></tr></thead><tbody>' +
        R.referrals.map(function (r) {
          return '<tr><td>' + esc(r.name) + '</td><td>' + statusBadge(r.status) + '</td><td class="is-num">' + r.stage + ' / ' + r.stages + '</td><td class="is-num vb-coin">' + fmt.num(r.coinsPaid) + ' BC</td><td class="vb-muted">' + esc(fmt.time(r.createdAt).slice(0, 10)) + '</td></tr>';
        }).join('') + '</tbody></table></div>' : '<div class="pg-none">Nobody yet. Share your code.</div>') + '</div>';

    var right;
    if (R.referredBy) {
      var rb = R.referredBy;
      right = '<div class="pg-panel"><h4>You joined with a code</h4><div>Referred by <b>' + esc(rb.name) + '</b> ' + statusBadge(rb.status) + '</div>' +
        '<div class="pg-note">Your progress so far: level ' + R.progress.level + ' (best trade), ' + hours(R.progress.minutes) + ' played. Your friend earns BC as you hit the stage goals.</div></div>';
    } else if (R.canRedeem) {
      right = '<div class="pg-panel"><h4>Have a friend\'s code?</h4><div class="pg-redeem"><input class="vb-input" id="redeemInput" maxlength="12" placeholder="VB-XXXXXX" autocomplete="off" spellcheck="false" value="' + esc(ui.redeemText) + '">' +
        '<button type="button" class="vb-btn vb-btn--primary" id="redeemBtn">Redeem</button></div>' +
        '<div class="pg-note">One code per player. You cannot use your own, and codes from the same account, device or network are rejected.</div></div>';
    } else {
      right = '<div class="pg-panel"><h4>Redeem a code</h4><div class="pg-note is-bad">' + esc(R.redeemReason || 'Not available.') + '</div></div>';
    }
    right += '<div class="pg-panel"><h4>Welcome pack</h4><div class="pg-pack">' + rewards(R.welcome) + '</div><div class="pg-note">Given once to the new player when they redeem a code.</div></div>';
    return '<div class="pg-ref"><div>' + left + '</div><div>' + right + '</div></div>';
  }

  /* ---------------------------------------------------------------- titles & perks */
  function renderPerks() {
    var titles = S.titles.slice().sort(function (a, b) { return (b.owned - a.owned) || (S.activeTitle === b.id) - (S.activeTitle === a.id) || (a.label < b.label ? -1 : 1); }).map(function (t) {
      var active = S.activeTitle === t.id;
      return '<button type="button" class="pg-title' + (active ? ' is-active' : '') + (t.owned ? '' : ' is-locked') + '" data-r="' + esc(t.rarity) + '"' + (t.owned ? ' data-title="' + esc(t.id) + '"' : ' tabindex="-1"') + '>' +
        '<b>' + esc(t.label) + '</b><small>' + (active ? 'Equipped' : (t.owned ? esc(t.rarity) + ' &middot; click to equip' : 'Locked')) + '</small></button>';
    }).join('');
    var owned = S.titles.filter(function (t) { return t.owned; }).length;
    var perks = (S.perks || []).map(function (p) {
      var can = p.kind === 'voucher' || p.kind === 'item_pending';
      var sub = p.kind === 'shop_discount' ? 'Applied automatically in /shop' + (p.expiresAt ? ' until ' + esc(fmt.time(p.expiresAt).slice(0, 10)) : '') : (p.kind === 'voucher' ? 'Tool voucher: redeem for the item' : 'Waiting for inventory space');
      return '<div class="pg-perk"><div><b>' + esc(p.label) + '</b><small>' + sub + '</small></div>' +
        (can ? '<button type="button" class="vb-btn vb-btn--primary vb-btn--sm" data-perk="' + p.id + '">Claim item</button>' : '<span class="' + VB.rarityClass('uncommon') + '">Active</span>') + '</div>';
    }).join('');
    return '<div class="pg-cols"><div><div class="pg-section"><h3>Titles</h3><small>' + owned + ' of ' + S.titles.length + ' unlocked</small>' +
      (S.activeTitle ? '<button type="button" class="vb-btn vb-btn--ghost vb-btn--sm" id="clearTitle" style="margin-left:auto;order:2">Unequip</button>' : '') + '</div>' +
      '<div class="pg-titles">' + titles + '</div></div>' +
      '<div><div class="pg-section"><h3>Perks</h3></div>' + (perks ? '<div class="pg-perks">' + perks + '</div>' : '<div class="pg-none">No perks right now. Vouchers, shop discounts and items that did not fit your inventory show up here.</div>') +
      '<div class="pg-section"><h3>Boosters</h3></div>' + boosterRows() + '</div></div>';
  }

  /* ---------------------------------------------------------------- render + actions */
  var VIEWS = { overview: renderOverview, achievements: renderAchievements, rewards: renderRewards, stats: renderStats, referral: renderReferral, perks: renderPerks };
  function render() {
    if (!S) return;
    var top = $main.scrollTop;
    renderHeader(); renderNav();
    $main.innerHTML = VIEWS[tab]();
    $main.scrollTop = top;
    tickBoosters();
  }
  function setTab(t) { tab = VIEWS[t] ? t : 'overview'; $main.scrollTop = 0; render(); }
  function setState(st) { if (st && typeof st === 'object') { S = st; stateAt = Date.now(); } }
  function result(r) {
    if (!r) { VB.toast('error', 'No response', 'Try again in a moment.'); return; }
    if (r.state) setState(r.state);
    if (r.ok) VB.toast('success', 'Done', r.message || '', 4500); else VB.toast('error', 'Not available', r.error || 'Something went wrong.', 5000);
    render();
  }
  function act(name, data) {
    if (ui.busy) return Promise.resolve();
    ui.busy = true;
    return VB.post(name, data).then(function (r) { ui.busy = false; result(r); }, function () { ui.busy = false; });
  }
  function tickBoosters() {
    var el = $main.querySelectorAll('[data-rem]'), dt = (Date.now() - stateAt) / 1000;
    for (var i = 0; i < el.length; i++) el[i].textContent = clock(num(el[i].getAttribute('data-rem')) - dt);
  }
  setInterval(tickBoosters, 1000);

  function copyCode(code) {
    function fallback() {
      var ta = document.createElement('textarea'); ta.value = code; ta.style.position = 'fixed'; ta.style.opacity = '0';
      document.body.appendChild(ta); ta.select();
      var ok = false; try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
      document.body.removeChild(ta);
      VB.toast(ok ? 'success' : 'info', ok ? 'Code copied' : 'Copy it by hand', ok ? code : 'Select the code and press Ctrl+C.', 3000);
    }
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(code).then(function () { VB.toast('success', 'Code copied', code, 3000); }, fallback);
        return;
      }
    } catch (e) { /* fall through */ }
    fallback();
  }

  function closeUi() { $app.hidden = true; VB.post('close', {}); }

  document.addEventListener('click', function (e) {
    var t = e.target.closest('button'); if (!t) return;
    if (t.dataset.tab) return setTab(t.dataset.tab);
    if (t.dataset.ach) { ui.achFilter = t.dataset.ach; return render(); }
    if (t.dataset.rt) { ui.rewardTrack = t.dataset.rt; return render(); }
    if (t.dataset.claim) { var p = t.dataset.claim.split(':'); return act('claimLevel', { track: p[0], level: Number(p[1]) }); }
    if (t.id === 'claimAll') return act('claimAll', {});
    if (t.dataset.title) return act('setTitle', { title: t.dataset.title });
    if (t.id === 'clearTitle') return act('setTitle', {});
    if (t.dataset.perk) return act('claimPerk', { id: Number(t.dataset.perk) });
    if (t.id === 'copyCode') return copyCode((S.referral && S.referral.code) || '');
    if (t.id === 'redeemBtn') {
      var v = document.getElementById('redeemInput').value.trim();
      if (v) return act('redeem', { code: v });
      return VB.toast('error', 'Enter a code', 'Codes look like VB-7KQ2M9.');
    }
    if (t.id === 'closeBtn') return closeUi();
  });
  document.addEventListener('change', function (e) { if (e.target.id === 'achGroup') { ui.achGroup = e.target.value; render(); } });
  document.addEventListener('input', function (e) { if (e.target.id === 'redeemInput') ui.redeemText = e.target.value; });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Enter' && e.target.id === 'redeemInput') { document.getElementById('redeemBtn').click(); }
  });
  VB.onEscape(function () { closeUi(); });

  VB.onMessage('open', function (d) {
    setState(d.state);
    ui.redeemText = '';
    tab = VIEWS[d.tab] ? d.tab : 'overview';
    $app.hidden = false;
    render();
  });
  VB.onMessage('close', function () { $app.hidden = true; });
})();

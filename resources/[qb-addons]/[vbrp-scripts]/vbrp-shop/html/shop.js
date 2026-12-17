/* VBRP Marketplace UI. The page only ever shows data the server sent and only sends intent: { id, qty, currency }.
   Prices on screen are for display; the server recomputes every price, promo, limit and requirement on purchase. */
(function () {
  'use strict';
  var VB = window.VB;
  var esc = VB.esc;
  var $ = function (id) { return document.getElementById(id); };
  var REDUCED = false;
  try { REDUCED = window.matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) { /* ignore */ }

  var CATS = [
    { id: 'packages',   label: 'Packages',   icon: 'box',  sub: 'Job starter kits and ready-made bundles' },
    { id: 'items',      label: 'Items',      icon: 'bag',  sub: 'Everyday supplies, payable in Beach Coins or cash' },
    { id: 'mining',     label: 'Mining',     icon: 'pick', sub: 'Tools, safety gear and workshop supplies for the mine' },
    { id: 'civilian',   label: 'Civilian',   icon: 'hat',  sub: 'Equipment for fishing, lumber, recycling, construction and more' },
    { id: 'xp',         label: 'XP',         icon: 'xp',   sub: 'Instant experience for any career track' },
    { id: 'reputation', label: 'Reputation', icon: 'star', sub: 'Climb reputation tiers faster for better contracts' },
    { id: 'boosters',   label: 'Boosters',   icon: 'bolt', sub: 'Timed multipliers for XP, reputation and mining luck' },
    { id: 'special',    label: 'Special',    icon: 'gem',  sub: 'Limited runs, gifts and rare collectibles' }
  ];
  var CAT = {}; CATS.forEach(function (c) { CAT[c.id] = c; });
  var KIND = { item: 'Item', package: 'Package', booster: 'Booster', xp: 'XP', rep: 'Reputation', special: 'Special' };
  var RARITY = { common: 'Common', uncommon: 'Uncommon', rare: 'Rare', legendary: 'Legendary' };
  var BOOST = { xp: 'XP', rep: 'Reputation', mining_luck: 'Mining Luck' };
  var NO_IMG = { xp: 1, rep: 1, booster_xp: 1, booster_rep: 1, booster_mining_luck: 1, booster: 1 };

  var S = {
    cat: null, byId: {}, view: 'home', q: '', history: null, histLoading: false,
    f: { rarity: 'all', price: 'any', stock: false, unlocked: false, sort: 'featured' },
    heroIdx: 0, heroTimer: null, open: false, busy: false, receivedAt: 0, coinsShown: 0, dlg: null
  };

  /* ------------------------------------------------------------ small helpers */
  function icon(n, cls) { return '<svg class="ic' + (cls ? ' ' + cls : '') + '" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; }
  function coin(cls) { return '<svg class="ic ic--fill' + (cls ? ' ' + cls : '') + '" aria-hidden="true"><use href="#i-coin"/></svg>'; }
  function num(n) { return VB.fmt.num(n); }
  function plural(n, w) { return n + ' ' + w + (n === 1 ? '' : 's'); }
  function rarityOf(p) { return RARITY[p.rarity] ? p.rarity : 'common'; }
  function mins(m) { return m % 60 === 0 && m >= 60 ? plural(m / 60, 'hour') : m + ' min'; }
  function titleCase(s) { return String(s || '').replace(/_/g, ' ').replace(/\b\w/g, function (c) { return c.toUpperCase(); }); }
  function untilText(ts) {
    var s = Math.floor(ts - Date.now() / 1000);
    if (!isFinite(s) || s <= 0) return 'ended';
    var d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60);
    return d > 0 ? d + 'd ' + h + 'h' : h > 0 ? h + 'h ' + m + 'm' : m + 'm';
  }

  /* ------------------------------------------------------------ art (item PNG, or built-in vector for XP / rep / boosters) */
  function fallbackArt(key, rar) {
    var h = '<svg class="art r-' + esc(rar || 'common') + '" viewBox="0 0 120 120" aria-hidden="true">';
    var ring = '<circle cx="60" cy="60" r="46" fill="#10141d" stroke="var(--rc)" stroke-width="3"/><circle cx="60" cy="60" r="38" fill="none" stroke="var(--rc)" stroke-opacity=".28" stroke-width="1.5"/>';
    switch (key) {
      case 'xp':
        h += ring + '<path d="M38 66l22-22 22 22M38 82l22-22 22 22" fill="none" stroke="url(#g-green)" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>'; break;
      case 'rep':
        h += ring + '<path d="M60 30l8.6 17.4 19.2 2.8-13.9 13.5 3.3 19.1L60 73.8 42.8 82.8l3.3-19.1L32.2 50.2l19.2-2.8z" fill="url(#g-pink)" stroke="#ffd0e6" stroke-width="2" stroke-linejoin="round"/>'; break;
      case 'booster_xp': case 'booster':
        h += ring + '<path d="M66 28 42 64h15l-5 28 26-40H63z" fill="url(#g-gold)" stroke="#fff3c9" stroke-width="2" stroke-linejoin="round"/>'; break;
      case 'booster_rep':
        h += ring + '<path d="M60 32l7 14 15 2-11 11 3 15-14-8-14 8 3-15-11-11 15-2z" fill="url(#g-pink)" stroke="#ffd0e6" stroke-width="2" stroke-linejoin="round"/><path d="M82 70 68 92l-3-12-12-2z" fill="url(#g-gold)" opacity=".95"/>'; break;
      case 'booster_mining_luck':
        h += ring + '<path d="M44 48h32l10 12-26 28-26-28z" fill="url(#g-cyan)" stroke="#c9f6fc" stroke-width="2" stroke-linejoin="round"/><path d="M34 60h52M52 48l8 40 8-40M44 48l16 12 16-12" fill="none" stroke="#0b5666" stroke-width="2" stroke-linejoin="round" opacity=".7"/>'; break;
      case 'package':
        h += '<path d="M18 40 60 20l42 20v42L60 102 18 82z" fill="#1d2230" stroke="var(--rc)" stroke-width="3" stroke-linejoin="round"/><path d="M18 40l42 20 42-20M60 60v42" fill="none" stroke="var(--rc)" stroke-width="3"/><path d="M48 25l42 20v12L48 37z" fill="url(#g-pink)"/>'; break;
      case 'special':
        h += '<path d="M34 28h52l20 26-46 48L14 54z" fill="url(#g-cyan)" stroke="#c9f6fc" stroke-width="2.5" stroke-linejoin="round"/><path d="M14 54h92M44 28 36 54l24 48 24-48-8-26" fill="none" stroke="#0b5666" stroke-width="2" opacity=".6" stroke-linejoin="round"/>'; break;
      default:
        h += '<path d="M18 40 60 20l42 20v42L60 102 18 82z" fill="#1d2230" stroke="var(--rc)" stroke-width="3" stroke-linejoin="round"/><path d="M18 40l42 20 42-20M60 60v42" fill="none" stroke="var(--rc)" stroke-width="3"/>';
    }
    return h + '</svg>';
  }
  function artKey(p) { return NO_IMG[p.image] ? p.image : (p.image ? '' : p.kind); }
  function artHTML(p) {
    var r = rarityOf(p);
    if (p.image && !NO_IMG[p.image]) {
      return '<img src="img/items/' + esc(p.image) + '.png" alt="" draggable="false" data-fb="' + esc(p.kind) + '" data-r="' + r + '">';
    }
    return fallbackArt(artKey(p) || p.kind, r);
  }
  function itemImg(name, kindFb) {
    return '<img src="img/items/' + esc(name) + '.png" alt="" draggable="false" data-fb="' + (kindFb || 'item') + '" data-r="common">';
  }
  // missing item PNG -> built-in vector (capture phase: image errors do not bubble)
  document.addEventListener('error', function (e) {
    var t = e.target;
    if (!t || t.tagName !== 'IMG' || !t.dataset || !t.dataset.fb) return;
    var wrap = document.createElement('span'); wrap.innerHTML = fallbackArt(t.dataset.fb, t.dataset.r);
    var svg = wrap.firstChild; t.replaceWith(svg);
  }, true);

  /* ------------------------------------------------------------ catalogue state */
  function setCatalog(c) {
    if (!c || !c.products) return;
    S.cat = c; S.receivedAt = Date.now(); S.byId = {};
    c.products.forEach(function (p) { S.byId[p.id] = p; });
    renderWallet(true); renderRail();
  }
  function products() { return (S.cat && S.cat.products) || []; }
  function inCat(id) { return products().filter(function (p) { return p.category === id; }); }
  function sales() { return products().filter(function (p) { return p.discountPct > 0 && !p.soldOut; }); }
  function unitPrice(p, cur) { return cur === 'cash' ? p.priceCash : p.price; }
  function reqText(p) {
    var t = p.reqTrackLabel || 'General', out = [];
    if (p.reqLevel > 0) out.push(t + ' Lv ' + p.reqLevel);
    if (p.reqRep > 0) out.push(t + ' Rep ' + p.reqRep);
    return out.join(' + ');
  }
  function summary(p) {
    var c = p.contents || {}, items = c.items || [];
    if (p.kind === 'booster' && c.booster) return BOOST[c.booster.kind] + ' x' + c.booster.multiplier + ' for ' + mins(c.booster.minutes);
    if (p.kind === 'xp' && c.xp && c.xp[0]) return 'Instant ' + c.xp[0].label + ' XP';
    if (p.kind === 'rep' && c.rep && c.rep[0]) return 'Instant ' + c.rep[0].label + ' reputation';
    if (p.kind === 'package' || items.length > 1) {
      var n = 0; items.forEach(function (i) { n += i.amount; });
      var extra = (c.xp && c.xp.length ? ' + XP' : '') + (c.booster ? ' + booster' : '');
      return plural(n, 'item') + extra;
    }
    if (items.length === 1) {
      if (items[0].amount > 1) return items[0].amount + 'x ' + items[0].label;
      var first = String(p.description || '').split(/[.!]/)[0];
      return first && first.length < 60 ? first : (KIND[p.kind] || 'Item');
    }
    return KIND[p.kind] || '';
  }
  function contentRows(p) {
    var c = p.contents || {}, rows = [];
    (c.items || []).forEach(function (i) { rows.push({ img: itemImg(i.name), title: i.label, sub: 'Item', x: i.amount > 1 ? 'x' + i.amount : '' }); });
    (c.xp || []).forEach(function (i) { rows.push({ art: fallbackArt('xp', 'uncommon'), title: '+' + num(i.amount) + ' ' + i.label + ' XP', sub: 'Experience', x: '' }); });
    (c.rep || []).forEach(function (i) { rows.push({ art: fallbackArt('rep', 'rare'), title: '+' + num(i.amount) + ' ' + i.label + ' reputation', sub: 'Reputation', x: '' }); });
    if (c.booster) rows.push({ art: fallbackArt('booster_' + c.booster.kind, 'rare'), title: BOOST[c.booster.kind] + ' x' + c.booster.multiplier, sub: mins(c.booster.minutes) + ' booster', x: '' });
    if (c.coins) rows.push({ art: coin(), title: '+' + num(c.coins) + ' Beach Coins', sub: 'Bonus', x: '' });
    return rows;
  }

  /* ------------------------------------------------------------ wallet / rail */
  function renderWallet(bump) {
    if (!S.cat) return;
    var el = $('coins'), to = Number(S.cat.coins) || 0, from = S.coinsShown;
    if (bump && from !== to && S.open && !REDUCED && from !== 0) {
      var t0 = performance.now();
      (function step(t) {
        var k = Math.min(1, (t - t0) / 520), e = 1 - Math.pow(1 - k, 3);
        el.textContent = num(from + (to - from) * e);
        if (k < 1) requestAnimationFrame(step); else el.textContent = num(to);
      })(t0);
      var chip = el.closest('.wchip'); chip.classList.remove('is-bump'); void chip.offsetWidth; chip.classList.add('is-bump');
    } else el.textContent = num(to);
    S.coinsShown = to;
    $('cash').textContent = VB.fmt.cash(S.cat.cash || 0);
  }
  function railItem(id, label, ic, right, active) {
    return '<button type="button" class="rail-item' + (active ? ' is-active' : '') + '" data-view="' + id + '">' + icon(ic) + '<span>' + esc(label) + '</span>' + (right || '') + '</button>';
  }
  function renderRail() {
    var h = railItem('home', 'Home', 'home', '', S.view === 'home');
    h += '<div class="rail-label">Store</div>';
    CATS.forEach(function (c) { h += railItem(c.id, c.label, c.icon, '<span class="n">' + inCat(c.id).length + '</span>', S.view === c.id); });
    h += '<div class="rail-label">Account</div>';
    var np = (S.cat && S.cat.promos ? S.cat.promos.length : 0);
    h += railItem('promos', 'Promotions', 'tag', np ? '<span class="vb-badge">' + np + '</span>' : '', S.view === 'promos');
    h += railItem('history', 'Purchase history', 'clock', '', S.view === 'history');
    var nm = S.cat && S.cat.player ? S.cat.player.name : '';
    h += '<div class="rail-foot">Signed in as <b>' + esc(nm) + '</b><br>Prices are in Beach Coins (BC), earned from level-ups, achievements and referrals.</div>';
    $('rail').innerHTML = h;
  }

  /* ------------------------------------------------------------ cards */
  function priceHTML(p) {
    var h = '<div class="card__price">' + coin() + '<span>' + num(p.price) + '</span>';
    if (p.discountPct > 0) h += '<s>' + num(p.basePrice) + '</s>';
    if (p.priceCash != null) h += '<span class="cashalt">or ' + VB.fmt.cash(p.priceCash) + '</span>';
    return h + '</div>';
  }
  function cardHTML(p, i) {
    var r = rarityOf(p), cls = 'card r-' + r + (p.locked ? ' is-locked' : '') + (p.soldOut ? ' is-sold' : '');
    var chip = '';
    if (p.soldOut) chip = '';
    else if (p.locked) chip = '<span class="card__chip card__chip--lock">' + icon('lock', 'ic--sm') + esc(reqText(p) || 'Locked') + '</span>';
    else if (p.stock != null && p.stock <= 10) chip = '<span class="card__chip card__chip--warn">Only ' + p.stock + ' left</span>';
    else if (p.limit != null) chip = '<span class="card__chip">Limit ' + p.limit + '</span>';
    return '<button type="button" class="' + cls + '" data-id="' + p.id + '" style="--i:' + Math.min(i || 0, 24) + '" aria-label="' + esc(p.name) + ', ' + num(p.price) + ' Beach Coins' + (p.locked ? ', locked' : '') + '">' +
      '<div class="card__art">' + artHTML(p) +
      '<span class="' + VB.rarityClass(r) + '">' + RARITY[r] + '</span>' +
      (p.discountPct > 0 ? '<span class="ribbon">-' + p.discountPct + '%</span>' : '') +
      '<span class="card__kind">' + esc(KIND[p.kind] || '') + '</span>' + chip +
      (p.soldOut ? '<div class="stamp"><span>Sold out</span></div>' : '') +
      '</div><div class="card__body"><div class="card__name">' + esc(p.name) + '</div><div class="card__meta">' + esc(summary(p)) + '</div>' + priceHTML(p) + '</div></button>';
  }
  function gridHTML(list, cls) {
    return '<div class="' + (cls || 'grid') + '">' + list.map(function (p, i) { return cardHTML(p, i); }).join('') + '</div>';
  }

  /* ------------------------------------------------------------ views */
  function setView(v, opts) {
    opts = opts || {};
    S.view = v;
    if (!opts.keepQuery && v !== 'all') { S.q = ''; $('q').value = ''; }
    stopHero();
    renderRail(); renderView(); $('main').scrollTop = 0;
    if (v === 'history') loadHistory();
  }
  function renderView() {
    var m = $('main');
    if (!S.cat) { m.innerHTML = skeleton(); return; }
    if (S.view === 'home') renderHome(m);
    else if (S.view === 'promos') renderPromos(m);
    else if (S.view === 'history') renderHistory(m);
    else renderBrowse(m);
    m.firstElementChild && m.classList.remove('view-in');
    void m.offsetWidth; m.classList.add('view-in');
  }
  function skeleton() {
    var h = '<div class="skel-grid">'; for (var i = 0; i < 10; i++) h += '<div class="vb-skeleton"></div>'; return h + '</div>';
  }
  function boosterStrip() {
    var b = S.cat.boosters || [];
    if (!b.length) return '';
    return '<div class="strip">' + b.map(function (x) {
      return '<div class="live"><i></i>' + esc(BOOST[x.kind] || x.kind) + ' x' + esc(x.multiplier) + '<span data-rem="' + Math.floor(x.remaining || 0) + '">' + esc(VB.fmt.duration(x.remaining || 0)) + ' left</span></div>';
    }).join('') + '</div>';
  }

  /* ---- home */
  function heroList() {
    var f = products().filter(function (p) { return p.featured && !p.soldOut; });
    if (f.length < 3) sales().forEach(function (p) { if (f.indexOf(p) < 0 && f.length < 4) f.push(p); });
    if (!f.length) f = products().slice(0, 4);
    return f.slice(0, 4);
  }
  function heroHTML() {
    var list = heroList(); if (!list.length) return '';
    if (S.heroIdx >= list.length) S.heroIdx = 0;
    var p = list[S.heroIdx], r = rarityOf(p), c = p.contents || {};
    var incl = [];
    (c.items || []).slice(0, 5).forEach(function (i) { incl.push('<span class="vb-tag vb-tag--common">' + (i.amount > 1 ? i.amount + 'x ' : '') + esc(i.label) + '</span>'); });
    (c.xp || []).slice(0, 1).forEach(function (i) { incl.push('<span class="vb-tag vb-tag--uncommon">+' + num(i.amount) + ' ' + esc(i.label) + ' XP</span>'); });
    if (c.booster) incl.push('<span class="vb-tag vb-tag--rare">' + esc(BOOST[c.booster.kind]) + ' x' + c.booster.multiplier + ' / ' + mins(c.booster.minutes) + '</span>');
    var h = '<div class="hero" id="hero"><div class="hero__slide is-swap r-' + r + '" role="button" tabindex="0" data-id="' + p.id + '" aria-label="' + esc(p.name) + '">' +
      '<div class="hero__copy"><div class="hero__eyebrow"><span class="vb-badge">Featured</span><span class="' + VB.rarityClass(r) + '">' + RARITY[r] + '</span>' +
      (p.discountPct > 0 ? '<span class="vb-badge vb-badge--cyan">-' + p.discountPct + '% off</span>' : '') + (p.locked ? '<span class="vb-badge vb-badge--muted">' + icon('lock', 'ic--sm') + esc(reqText(p)) + '</span>' : '') + '</div>' +
      '<h2 class="hero__title">' + esc(p.name) + '</h2><p class="hero__desc">' + esc(p.description) + '</p>' +
      '<div class="hero__incl">' + incl.join('') + '</div>' +
      '<div class="hero__foot"><div class="hero__price"><small class="vb-dim">PRICE</small><b class="hero__bc">' + coin() + num(p.price) + (p.discountPct > 0 ? '<s>' + num(p.basePrice) + '</s>' : '') + '</b></div>' +
      '<span class="vb-btn vb-btn--primary">' + (p.kind === 'package' ? 'View package' : 'View product') + icon('arrow') + '</span></div></div>' +
      '<div class="hero__art r-' + r + '">' + artHTML(p) + '</div></div>' +
      '<div class="hero__list">' + list.map(function (q, i) {
        return '<button type="button" class="hero__thumb r-' + rarityOf(q) + (i === S.heroIdx ? ' is-active' : '') + '" data-hero="' + i + '"><span class="mini">' + artHTML(q) + '</span><span style="min-width:0"><b>' + esc(q.name) + '</b><span class="s">' + coin('ic--sm') + ' ' + num(q.price) + ' BC</span></span><i class="bar"></i></button>';
      }).join('') + '</div></div>';
    return h;
  }
  function startHero() {
    stopHero();
    var list = heroList();
    if (list.length < 2 || REDUCED) return;
    S.heroTimer = setTimeout(function () { S.heroIdx = (S.heroIdx + 1) % list.length; refreshHero(); }, 7000);
  }
  function stopHero() { if (S.heroTimer) { clearTimeout(S.heroTimer); S.heroTimer = null; } }
  function refreshHero() {
    var h = $('hero'); if (!h || S.view !== 'home') return;
    h.outerHTML = heroHTML();
    wireHero(); startHero();
  }
  function wireHero() {
    var h = $('hero'); if (!h) return;
    h.addEventListener('mouseenter', function () { h.classList.add('is-paused'); stopHero(); });
    h.addEventListener('mouseleave', function () { h.classList.remove('is-paused'); refreshHero(); });
  }
  function shelf(title, ic, list, goView, sub) {
    if (!list.length) return '';
    return '<div class="sec-head"><h2>' + icon(ic) + esc(title) + '</h2>' + (sub ? '<span class="sub">' + esc(sub) + '</span>' : '') +
      (goView ? '<button type="button" class="more" data-view="' + goView + '">View all' + icon('right', 'ic--sm') + '</button>' : '') + '</div>' +
      gridHTML(list.slice(0, 10), 'shelf');
  }
  function renderHome(m) {
    var h = boosterStrip() + heroHTML();
    h += '<div class="sec-head"><h2>' + icon('cart') + 'Browse the store</h2></div><div class="tiles">' + CATS.map(function (c) {
      return '<button type="button" class="tile" data-view="' + c.id + '">' + icon(c.icon) + '<span><b>' + c.label + '</b><span>' + plural(inCat(c.id).length, 'product') + '</span></span></button>';
    }).join('') + '</div>';
    var starters = inCat('packages');
    h += shelf('Starter packages', 'box', starters, 'packages', 'Job kits, ready to work');
    var onSale = sales(), shown = {};
    onSale.slice(0, 10).forEach(function (p) { shown[p.id] = 1; });
    var fresh = function (list) { return list.filter(function (p) { return !shown[p.id]; }); };
    h += shelf('On sale', 'tag', onSale, 'promos', 'Limited-time discounts');
    h += shelf('Mining gear', 'pick', inCat('mining'), 'mining');
    h += shelf('Boosters', 'bolt', fresh(inCat('boosters')), 'boosters', 'Earn faster for a while');
    h += shelf('Level up faster', 'xp', inCat('xp'), 'xp', 'Instant XP for any career');
    h += shelf('Special offers', 'gem', inCat('special'), 'special', 'Limited runs and gifts');
    m.innerHTML = h;
    wireHero(); startHero();
  }

  /* ---- browse (category / search) */
  var PRICE_RANGES = { any: null, p100: [0, 100], p250: [101, 250], p500: [251, 500], p501: [501, 1e9] };
  function filtered() {
    var list = S.view === 'all' ? products() : inCat(S.view), f = S.f;
    var terms = S.q.toLowerCase().split(/\s+/).filter(Boolean);
    if (terms.length) {
      list = list.filter(function (p) {
        var hay = (p.name + ' ' + p.description + ' ' + p.sku + ' ' + (KIND[p.kind] || '') + ' ' + (CAT[p.category] ? CAT[p.category].label : '') + ' ' + (p.tags || []).join(' ') + ' ' +
          ((p.contents && p.contents.items) || []).map(function (i) { return i.label; }).join(' ')).toLowerCase();
        return terms.every(function (t) { return hay.indexOf(t) >= 0; });
      });
    }
    if (f.rarity !== 'all') list = list.filter(function (p) { return rarityOf(p) === f.rarity; });
    var pr = PRICE_RANGES[f.price]; if (pr) list = list.filter(function (p) { return p.price >= pr[0] && p.price <= pr[1]; });
    if (f.stock) list = list.filter(function (p) { return !p.soldOut; });
    if (f.unlocked) list = list.filter(function (p) { return !p.locked; });
    var idx = {}; list.forEach(function (p, i) { idx[p.id] = i; });
    var by = {
      featured: function (a, b) { return (b.featured ? 1 : 0) - (a.featured ? 1 : 0) || idx[a.id] - idx[b.id]; },
      low: function (a, b) { return a.price - b.price || idx[a.id] - idx[b.id]; },
      high: function (a, b) { return b.price - a.price || idx[a.id] - idx[b.id]; },
      name: function (a, b) { return a.name.localeCompare(b.name); },
      discount: function (a, b) { return b.discountPct - a.discountPct || idx[a.id] - idx[b.id]; },
      newest: function (a, b) { return (b.createdTs || 0) - (a.createdTs || 0) || b.id - a.id; }
    };
    return list.slice().sort(by[f.sort] || by.featured);
  }
  function renderBrowse(m) {
    var c = CAT[S.view], f = S.f;
    var title = c ? c.label : 'Search results', sub = c ? c.sub : 'Across every category';
    var h = '<div class="page-title"><span class="badgeic">' + icon(c ? c.icon : 'cart') + '</span><div><h1>' + esc(title) + '</h1><p>' + esc(sub) + '</p></div></div>';
    if (S.view === 'boosters') h += boosterStrip();
    h += '<div class="toolbar" id="toolbar">' +
      '<div class="grp"><span class="lbl">Rarity</span><div class="vb-chips" id="fRarity">' +
      ['all', 'common', 'uncommon', 'rare', 'legendary'].map(function (r) { return '<button type="button" class="vb-chip' + (f.rarity === r ? ' is-active' : '') + '" data-value="' + r + '">' + (r === 'all' ? 'All' : RARITY[r]) + '</button>'; }).join('') + '</div></div>' +
      '<div class="grp"><span class="lbl">Price</span><select class="vb-select" id="fPrice" aria-label="Price range">' +
      [['any', 'Any price'], ['p100', 'Up to 100 BC'], ['p250', '101 - 250 BC'], ['p500', '251 - 500 BC'], ['p501', '501+ BC']].map(function (o) { return '<option value="' + o[0] + '"' + (f.price === o[0] ? ' selected' : '') + '>' + o[1] + '</option>'; }).join('') + '</select></div>' +
      '<div class="grp"><button type="button" class="vb-chip chip--toggle' + (f.stock ? ' is-active' : '') + '" id="fStock" aria-pressed="' + f.stock + '">In stock</button>' +
      '<button type="button" class="vb-chip chip--toggle' + (f.unlocked ? ' is-active' : '') + '" id="fUnlocked" aria-pressed="' + f.unlocked + '">' + icon('lock', 'ic--sm') + 'Unlocked for me</button></div>' +
      '<div class="grp"><span class="lbl">Sort</span><select class="vb-select" id="fSort" aria-label="Sort products">' +
      [['featured', 'Featured'], ['low', 'Price: low to high'], ['high', 'Price: high to low'], ['discount', 'Biggest discount'], ['name', 'Name A-Z'], ['newest', 'Newest']].map(function (o) { return '<option value="' + o[0] + '"' + (f.sort === o[0] ? ' selected' : '') + '>' + o[1] + '</option>'; }).join('') + '</select></div>' +
      '<span class="count" id="fCount"></span></div><div id="gridHost"></div>';
    m.innerHTML = h;
    renderGrid();
  }
  function renderGrid() {
    var host = $('gridHost'); if (!host) return;
    var list = filtered();
    $('fCount').textContent = plural(list.length, 'product');
    host.innerHTML = list.length ? gridHTML(list) :
      '<div class="vb-empty"><div class="vb-empty__title">Nothing matches</div><p>Try clearing a filter' + (S.q ? ' or searching for something else' : '') + '.</p><button type="button" class="vb-btn vb-btn--ghost" id="btnReset">Reset filters</button></div>';
  }

  /* ---- promotions */
  function promoScope(pr) {
    if (pr.productId && S.byId[pr.productId]) return 'Applies to ' + S.byId[pr.productId].name;
    if (pr.category && CAT[pr.category]) return 'Applies to all ' + CAT[pr.category].label;
    return 'Applies to everything in the store';
  }
  function renderPromos(m) {
    var promos = (S.cat.promos || []);
    var h = '<div class="page-title"><span class="badgeic">' + icon('tag') + '</span><div><h1>Promotions</h1><p>Live discounts are applied automatically at checkout. The best offer for a product is used (offers do not stack).</p></div></div>';
    h += '<div class="promo-layout"><div><div class="promo-list">';
    if (!promos.length) h += '<div class="vb-empty"><div class="vb-empty__title">No active promotions</div><p>Check back soon, or redeem a code on the right.</p></div>';
    promos.forEach(function (pr) {
      var locked = pr.needsCode && !pr.active;
      h += '<div class="promo' + (locked ? ' is-locked' : '') + '"><div class="pct">-' + pr.pct + '%<small>OFF</small></div><div><h3>' + esc(pr.title) + '</h3><p>' + esc(promoScope(pr)) +
        (pr.ends ? ' &middot; ends in ' + esc(untilText(pr.ends)) : '') + '</p>' +
        (locked ? '<p><span class="vb-badge vb-badge--muted">' + icon('lock', 'ic--sm') + 'Code required</span></p>' : '') + '</div>' +
        (locked ? '' : '<button type="button" class="vb-btn go" data-promo="' + pr.id + '">Shop now' + icon('arrow') + '</button>') + '</div>';
    });
    h += '</div>';
    var sl = sales();
    if (sl.length) h += '<div class="sec-head"><h2>' + icon('flame') + 'Discounted right now</h2><span class="sub">' + plural(sl.length, 'product') + '</span></div>' + gridHTML(sl);
    h += '</div><aside class="redeem"><h3>' + icon('tag') + 'Redeem a code</h3><p>Got a promo code from staff or an event? Enter it to unlock the discount on your account for this session.</p>' +
      '<div class="row"><input class="vb-input" id="codeIn" maxlength="32" placeholder="ENTER CODE" autocomplete="off" spellcheck="false"><button type="button" class="vb-btn vb-btn--primary" id="btnRedeem">Redeem</button></div><div class="msg" id="codeMsg" role="status"></div></aside></div>';
    m.innerHTML = h;
  }

  /* ---- history */
  function loadHistory() {
    if (S.histLoading) return;
    S.histLoading = true;
    VB.post('history', {}).then(function (rows) {
      S.history = Array.isArray(rows) ? rows : [];
      S.histLoading = false;
      if (S.view === 'history') renderView();
    });
  }
  function renderHistory(m) {
    var h = '<div class="page-title"><span class="badgeic">' + icon('clock') + '</span><div><h1>Purchase history</h1><p>Your most recent store purchases.</p></div></div>';
    if (S.history === null) { m.innerHTML = h + skeleton(); return; }
    var rows = S.history, spent = 0, units = 0;
    rows.forEach(function (r) { if (r.status === 'completed') { if (r.currency !== 'cash') spent += Number(r.total) || 0; units += Number(r.qty) || 0; } });
    h += '<div class="hist-stats"><div class="vb-stat"><span class="vb-stat__label">Purchases</span><span class="vb-stat__value">' + rows.length + '</span><span class="vb-stat__sub">last ' + rows.length + ' on record</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Units bought</span><span class="vb-stat__value is-cyan">' + num(units) + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Coins spent</span><span class="vb-stat__value is-gold">' + num(spent) + ' BC</span></div></div>';
    if (!rows.length) { m.innerHTML = h + '<div class="vb-empty"><div class="vb-empty__title">No purchases yet</div><p>Your orders will show up here after your first purchase.</p><button type="button" class="vb-btn vb-btn--primary" data-view="packages">Browse packages</button></div>'; return; }
    h += '<div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Product</th><th class="is-num">Qty</th><th class="is-num">Unit</th><th class="is-num">Total</th><th>Date</th><th>Status</th></tr></thead><tbody>';
    rows.forEach(function (r) {
      var p = { image: r.image, kind: r.kind || 'item', rarity: r.rarity || 'common' };
      h += '<tr><td><div class="hrow-prod"><span class="mini r-' + rarityOf(p) + '">' + (r.image ? artHTML(p) : fallbackArt('item', 'common')) + '</span><span><b>' + esc(r.name || r.sku) + '</b><br><small class="vb-dim">' + esc(r.sku) + '</small></span></div></td>' +
        '<td class="is-num">' + num(r.qty) + '</td><td class="is-num">' + (r.currency === 'cash' ? VB.fmt.cash(r.unit_price) : num(r.unit_price) + ' BC') + '</td><td class="is-num"><b class="' + (r.currency === 'cash' ? 'vb-cash' : 'vb-coin') + '">' + (r.currency === 'cash' ? VB.fmt.cash(r.total) : num(r.total) + ' BC') + '</b>' + (r.promo_id ? ' <span class="vb-badge vb-badge--cyan">Promo</span>' : '') + '</td>' +
        '<td>' + esc(VB.fmt.time(r.ts)) + '</td><td><span class="vb-badge ' + (r.status === 'completed' ? 'vb-badge--good' : 'vb-badge--muted') + '">' + esc(r.status) + '</span></td></tr>';
    });
    m.innerHTML = h + '</tbody></table></div>';
  }

  /* ------------------------------------------------------------ dialogs */
  var layer = function () { return $('layer'); };
  function openLayer(kind, html, onClose) {
    var el = document.createElement('div');
    el.className = 'vb-modal'; el.dataset.layer = kind;
    el.innerHTML = html;
    el._onClose = onClose;
    el.addEventListener('mousedown', function (e) { if (e.target === el) closeLayer(el); });
    el._opener = document.activeElement;
    layer().appendChild(el);
    return el;
  }
  function closeLayer(el) {
    if (!el || !el.parentNode) return;
    if (el.dataset.busy === '1') return;
    el.parentNode.removeChild(el);
    if (el._onClose) el._onClose();
    var top = layer().lastElementChild;
    if (!top && el._opener && el._opener.focus && document.contains(el._opener)) el._opener.focus();
  }
  function closeAllLayers() { while (layer().lastElementChild) { var e = layer().lastElementChild; e.dataset.busy = '0'; closeLayer(e); } S.dlg = null; }
  function topLayer() { return layer().lastElementChild; }

  function maxQty(p) {
    var m = p.maxQty || 1;
    if (p.left != null) m = Math.min(m, p.left);
    if (p.stock != null) m = Math.min(m, p.stock);
    return Math.max(1, m);
  }
  function reqRows(p) {
    var rows = [], prog = (S.cat.progress || {})[p.reqTrack || 'general'] || { level: 0, rep: 0, nextLevelXp: 0 }, t = p.reqTrackLabel || 'General';
    if (p.reqLevel > 0) {
      var ok = prog.level >= p.reqLevel;
      rows.push('<div class="req__row' + (ok ? '' : ' is-bad') + '"><span class="st">' + icon(ok ? 'check' : 'lock') + '</span><div><b>' + esc(t) + ' level ' + p.reqLevel + '</b>' +
        '<div class="vb-progress vb-progress--' + (ok ? 'good' : 'cyan') + '"><div class="vb-progress__bar" style="width:' + Math.min(100, Math.round(prog.level / p.reqLevel * 100)) + '%"></div></div></div><small>You: ' + prog.level + ' / ' + p.reqLevel + '</small></div>');
    }
    if (p.reqRep > 0) {
      var ok2 = prog.rep >= p.reqRep;
      rows.push('<div class="req__row' + (ok2 ? '' : ' is-bad') + '"><span class="st">' + icon(ok2 ? 'check' : 'lock') + '</span><div><b>' + esc(t) + ' reputation ' + p.reqRep + '</b>' +
        '<div class="vb-progress vb-progress--' + (ok2 ? 'good' : 'cyan') + '"><div class="vb-progress__bar" style="width:' + Math.min(100, Math.round(prog.rep / p.reqRep * 100)) + '%"></div></div></div><small>You: ' + prog.rep + ' / ' + p.reqRep + '</small></div>');
    }
    return rows.join('');
  }
  function openProduct(id) {
    var p = S.byId[id]; if (!p) return;
    if (topLayer()) closeAllLayers();
    S.dlg = { id: id, qty: 1, cur: 'coins', perk: false };
    var r = rarityOf(p);
    var rows = contentRows(p).map(function (x) {
      return '<div class="incl__row"><span class="mini">' + (x.img || x.art) + '</span><span style="min-width:0"><b>' + esc(x.title) + '</b><small>' + esc(x.sub) + '</small></span>' + (x.x ? '<span class="x">' + esc(x.x) + '</span>' : '') + '</div>';
    }).join('');
    var rq = reqRows(p);
    var avail = [];
    if (p.stock != null) avail.push('<span class="vb-badge vb-badge--warn">Limited stock: ' + p.stock + ' left</span>');
    if (p.limit != null) avail.push('<span class="vb-badge vb-badge--muted">Limit ' + p.limit + ' per player' + (p.bought ? ' &middot; you own ' + p.bought : '') + '</span>');
    if (p.discountPct > 0 && p.promoTitle) avail.push('<span class="vb-badge vb-badge--cyan">' + esc(p.promoTitle) + (p.promoEnds ? ' &middot; ends in ' + esc(untilText(p.promoEnds)) : '') + '</span>');
    var html = '<div class="dlg r-' + r + '" role="dialog" aria-modal="true" aria-label="' + esc(p.name) + '">' +
      '<button type="button" class="vb-btn vb-btn--ghost dlg__x" data-act="close" aria-label="Close">' + icon('close') + '</button>' +
      '<div class="dlg__art">' + artHTML(p) + (p.discountPct > 0 ? '<span class="ribbon">-' + p.discountPct + '%</span>' : '') + '<img class="wm" src="nui://vbrp-ui/html/img/vbrp_wordmark.png" alt="" aria-hidden="true"></div>' +
      '<div class="dlg__info"><div class="dlg__scroll"><div class="dlg__tags"><span class="' + VB.rarityClass(r) + '">' + RARITY[r] + '</span><span class="vb-badge vb-badge--muted">' + esc(KIND[p.kind] || '') + '</span>' +
      (p.locked ? '<span class="vb-badge vb-badge--bad">' + icon('lock', 'ic--sm') + 'Locked</span>' : '') + '</div>' +
      '<h2 class="dlg__title">' + esc(p.name) + '</h2><p class="dlg__desc">' + esc(p.description) + '</p>' +
      (rows ? '<div><h4>' + (p.kind === 'package' ? 'Package contents' : 'You receive') + '</h4><div class="incl">' + rows + '</div></div>' : '') +
      (rq ? '<div><h4>Requirements</h4><div class="req">' + rq + '</div></div>' : '') +
      (avail.length ? '<div class="avail">' + avail.join('') + '</div>' : '') +
      '</div><div class="buybox" id="buybox"></div></div></div>';
    var el = openLayer('product', html, function () { S.dlg = null; });
    renderBuybox();
    var b = el.querySelector('.buybtn:not([disabled])') || el.querySelector('.dlg__x'); b && b.focus();
  }
  function perkPct() { return S.cat && S.cat.perk && S.dlg && S.dlg.perk ? S.cat.perk.pct : 0; }
  // display estimate only; the server recomputes: promo first, then the perk, rounded half up, minimum 1
  function curPrice(p) {
    var v = S.dlg.cur === 'cash' && p.priceCash != null ? p.priceCash : p.price, k = perkPct();
    if (k > 0 && v > 0) v = Math.max(1, Math.round(v * (100 - k) / 100));
    return v;
  }
  function renderBuybox() {
    var d = S.dlg, box = $('buybox'); if (!d || !box) return;
    var p = S.byId[d.id], mq = maxQty(p);
    if (d.qty > mq) d.qty = mq; if (d.qty < 1) d.qty = 1;
    if (d.cur === 'cash' && p.priceCash == null) d.cur = 'coins';
    var unit = curPrice(p), total = unit * d.qty, isCash = d.cur === 'cash';
    var have = isCash ? (S.cat.cash || 0) : (S.cat.coins || 0), short = total - have;
    var base = isCash ? p.baseCash : p.basePrice;
    var struck = p.discountPct > 0 || perkPct() > 0;
    var h = '';
    if (S.cat.perk) h += '<label class="perkrow' + (d.perk ? ' is-on' : '') + '">' + '<input type="checkbox" id="perkUse"' + (d.perk ? ' checked' : '') + '><span class="perkrow__box">' + icon('check') + '</span><span><b>Use your ' + S.cat.perk.pct + '% discount perk</b><small>One-time voucher from level rewards. Applied on top of any promotion' + (S.cat.perk.expiresAt ? ' (expires ' + esc(VB.fmt.time(S.cat.perk.expiresAt)) + ')' : '') + '.</small></span></label>';
    h += '<div class="buybox__row">';
    if (mq > 1) h += '<div class="stepper" role="group" aria-label="Quantity"><button type="button" data-act="dec" aria-label="Decrease" ' + (d.qty <= 1 ? 'disabled' : '') + '>' + icon('minus') + '</button><input id="qtyIn" inputmode="numeric" value="' + d.qty + '" aria-label="Quantity" maxlength="2"><button type="button" data-act="inc" aria-label="Increase" ' + (d.qty >= mq ? 'disabled' : '') + '>' + icon('plus') + '</button></div>';
    if (p.priceCash != null) h += '<div class="seg" role="group" aria-label="Pay with"><button type="button" data-cur="coins" class="' + (!isCash ? 'is-active' : '') + '">' + coin() + 'Beach Coins</button><button type="button" data-cur="cash" class="' + (isCash ? 'is-active' : '') + '">' + icon('cash', 'ic--fill') + 'Cash</button></div>';
    h += '<div class="totalline"><small>Total</small><b class="' + (isCash ? 'is-cash' : '') + '">' + (struck ? '<s>' + (isCash ? VB.fmt.cash(base * d.qty) : num(base * d.qty)) + '</s>' : '') + (isCash ? VB.fmt.cash(total) : coin() + num(total)) + '</b></div></div>';
    var label, dis = false, note = '';
    if (p.soldOut) { label = 'Sold out'; dis = true; }
    else if (p.locked) { label = 'Locked: ' + (reqText(p) || 'requirements not met'); dis = true; note = p.lockReason || ''; }
    else if (short > 0) { label = isCash ? 'Not enough cash' : 'Not enough Beach Coins'; dis = true; note = 'You need ' + (isCash ? VB.fmt.cash(short) : num(short) + ' more BC') + '. Earn Beach Coins from level-ups, achievements and referrals.'; }
    else label = 'Purchase';
    h += '<button type="button" class="vb-btn vb-btn--primary buybtn" data-act="buy" ' + (dis ? 'disabled' : '') + '>' + icon(dis ? 'lock' : 'cart') + esc(label) + '</button>';
    if (note) h += '<p class="note ' + (p.locked ? 'bad' : '') + '">' + esc(note) + '</p>';
    else h += '<p class="note">Balance: ' + (isCash ? VB.fmt.cash(have) : num(have) + ' BC') + '. Prices are verified by the server at checkout.</p>';
    box.innerHTML = h;
  }
  function setQty(v) {
    if (!S.dlg) return;
    v = parseInt(v, 10); if (!isFinite(v)) v = 1;
    S.dlg.qty = v; renderBuybox();
    var inp = $('qtyIn'); if (inp && document.activeElement !== inp) { /* keep focus on the stepper */ }
  }

  /* ---- confirm -> request -> success/failure */
  function openConfirm() {
    var d = S.dlg; if (!d) return;
    var p = S.byId[d.id], isCash = d.cur === 'cash', unit = curPrice(p), total = unit * d.qty;
    var have = isCash ? (S.cat.cash || 0) : (S.cat.coins || 0);
    var fm = function (n) { return isCash ? VB.fmt.cash(n) : coin() + num(n) + ' BC'; };
    var saved = ((isCash ? p.baseCash : p.basePrice) - unit) * d.qty;
    var html = '<div class="cdlg r-' + rarityOf(p) + '" role="alertdialog" aria-modal="true" aria-label="Confirm purchase"><div class="cdlg__in" id="cbody">' +
      '<h3>Confirm purchase</h3><div class="cprod"><span class="mini">' + artHTML(p) + '</span><div><b>' + esc(p.name) + '</b><small>' + esc(summary(p)) + (d.qty > 1 ? ' &middot; quantity ' + d.qty : '') + '</small></div></div>' +
      '<div class="sumtable"><span class="k">Unit price</span><span class="v">' + fm(unit) + '</span><span class="k">Quantity</span><span class="v">' + d.qty + '</span>' +
      (perkPct() > 0 ? '<span class="k">Discount perk</span><span class="v vb-good">-' + perkPct() + '% (one-time)</span>' : '') + (saved > 0 ? '<span class="k">Total saving</span><span class="v vb-good">-' + (isCash ? VB.fmt.cash(saved) : num(saved) + ' BC') + '</span>' : '') +
      '<span class="k">Your balance</span><span class="v">' + fm(have) + '</span><span class="sep"></span><span class="k tot">Total</span><span class="v tot">' + fm(total) + '</span><span class="k">Balance after</span><span class="v">' + fm(have - total) + '</span></div>' +
      '<p class="note">Delivered instantly to your inventory or profile. If delivery fails you are refunded automatically.</p>' +
      '<div class="cdlg__act"><button type="button" class="vb-btn vb-btn--ghost" data-act="cancel">Cancel</button><button type="button" class="vb-btn vb-btn--primary" data-act="confirm">Confirm purchase</button></div></div></div>';
    var el = openLayer('confirm', html);
    el.querySelector('[data-act="confirm"]').focus();
  }
  function doBuy(btn) {
    var d = S.dlg, el = btn.closest('.vb-modal'); if (!d || S.busy) return;
    S.busy = true; el.dataset.busy = '1';
    btn.disabled = true; btn.innerHTML = '<span class="spin"></span>Processing';
    var p = S.byId[d.id], qty = d.qty, cur = d.cur;
    var done = function (res) {
      S.busy = false; el.dataset.busy = '0';
      if (res && res.ok) {
        if (res.catalog) setCatalog(res.catalog); else if (S.cat) { S.cat.coins = res.balance; if (res.cash != null) S.cat.cash = res.cash; renderWallet(true); }
        S.history = null;
        showSuccess(el, res.receipt || {}, p);
        if (S.view !== 'history') renderView(); else loadHistory();
      } else {
        var msg = (res && res.message) || 'The server did not respond. Nothing was charged.';
        showFailure(el, msg);
        VB.toast('error', 'Purchase failed', msg, 5000);
        if (res && res.error === 'locked') VB.post('catalog', {}).then(function (c) { if (c && c.products) { setCatalog(c); renderView(); } });
      }
    };
    VB.post('buy', { id: p.id, qty: qty, currency: cur, usePerk: perkPct() > 0 }).then(done, function () { done(null); });
  }
  function showSuccess(el, rc, p) {
    var isCash = rc.currency === 'cash', fm = function (n) { return isCash ? VB.fmt.cash(n) : coin() + num(n) + ' BC'; };
    var cols = ['#ff4f9e', '#2fd8ee', '#ffb52e', '#4ade80', '#ffffff'], sp = '';
    for (var i = 0; i < 18; i++) {
      var a = (i / 18) * Math.PI * 2, dist = 70 + (i % 3) * 22;
      sp += '<i style="--c:' + cols[i % cols.length] + ';--r:' + Math.round(a * 57.3) + 'deg;--x:' + Math.round(Math.cos(a) * dist) + 'px;--y:' + Math.round(Math.sin(a) * dist) + 'px;--d:' + (0.3 + (i % 4) * 0.04) + 's"></i>';
    }
    var body = $('cbody') || el.querySelector('.cdlg__in');
    body.className = 'cdlg__in success';
    body.innerHTML = '<div class="burst"><span class="ringa"></span><span class="ringb"></span><svg class="chk" viewBox="0 0 100 100"><circle class="disc" cx="50" cy="50" r="44"/><path class="tick" d="M30 52l14 14 27-30"/></svg></div><div class="sparks" aria-hidden="true">' + sp + '</div>' +
      '<h3>Purchase complete</h3><div class="sumtable"><span class="k">Product</span><span class="v">' + esc(rc.name || p.name) + '</span><span class="k">Quantity</span><span class="v">' + esc(rc.qty || 1) + '</span>' +
      '<span class="sep"></span><span class="k tot">Paid</span><span class="v tot">' + fm(rc.total || 0) + '</span>' + (rc.promo ? '<span class="k">Promotion</span><span class="v">' + esc(rc.promo) + '</span>' : '') + (rc.perkPct ? '<span class="k">Discount perk</span><span class="v">-' + esc(rc.perkPct) + '%</span>' : '') +
      '<span class="k">Order</span><span class="v">#' + esc(rc.id || '-') + '</span></div>' +
      '<div class="cdlg__act"><button type="button" class="vb-btn vb-btn--ghost" data-act="history">View history</button><button type="button" class="vb-btn vb-btn--primary" data-act="done">Continue shopping</button></div>';
    var b = body.querySelector('[data-act="done"]'); b && b.focus();
  }
  function showFailure(el, msg) {
    var body = $('cbody') || el.querySelector('.cdlg__in');
    body.innerHTML = '<h3>Purchase not completed</h3><div class="failbox" role="alert">' + esc(msg) + '</div><div class="cdlg__act"><button type="button" class="vb-btn vb-btn--primary" data-act="done-keep">Back to product</button></div>';
    var b = body.querySelector('button'); b && b.focus();
  }

  /* ------------------------------------------------------------ events */
  function onClick(e) {
    var t = e.target;
    var act = t.closest('[data-act]');
    if (act) {
      var a = act.dataset.act, lay = act.closest('.vb-modal');
      if (a === 'close') { closeLayer(lay); return; }
      if (a === 'inc') { setQty(S.dlg.qty + 1); return; }
      if (a === 'dec') { setQty(S.dlg.qty - 1); return; }
      if (a === 'buy') { openConfirm(); return; }
      if (a === 'cancel') { closeLayer(lay); return; }
      if (a === 'confirm') { doBuy(act); return; }
      if (a === 'done') { closeAllLayers(); return; }
      if (a === 'done-keep') { closeLayer(lay); renderBuybox(); return; }
      if (a === 'history') { closeAllLayers(); setView('history'); return; }
    }
    var cur = t.closest('[data-cur]');
    if (cur && S.dlg) { S.dlg.cur = cur.dataset.cur; renderBuybox(); return; }
    var hero = t.closest('[data-hero]');
    if (hero) { S.heroIdx = parseInt(hero.dataset.hero, 10) || 0; refreshHero(); return; }
    var card = t.closest('[data-id]');
    if (card && card.dataset.id) { openProduct(parseInt(card.dataset.id, 10)); return; }
    var go = t.closest('[data-view]');
    if (go) { setView(go.dataset.view); return; }
    var pr = t.closest('[data-promo]');
    if (pr) {
      var promo = (S.cat.promos || []).filter(function (x) { return String(x.id) === pr.dataset.promo; })[0];
      if (promo && promo.productId && S.byId[promo.productId]) openProduct(promo.productId);
      else if (promo && promo.category && CAT[promo.category]) setView(promo.category);
      else setView('packages');
      return;
    }
    if (t.closest('#btnClose')) { closeShop(); return; }
    if (t.closest('#btnReset')) { S.f = { rarity: 'all', price: 'any', stock: false, unlocked: false, sort: 'featured' }; S.q = ''; $('q').value = ''; if (S.view === 'all') { setView('home'); } else renderView(); return; }
    if (t.closest('#btnRedeem')) { redeem(); return; }
    if (t.closest('#fStock')) { S.f.stock = !S.f.stock; t.closest('#fStock').classList.toggle('is-active', S.f.stock); renderGrid(); return; }
    if (t.closest('#fUnlocked')) { S.f.unlocked = !S.f.unlocked; t.closest('#fUnlocked').classList.toggle('is-active', S.f.unlocked); renderGrid(); return; }
    var chip = t.closest('#fRarity .vb-chip');
    if (chip) { S.f.rarity = chip.dataset.value; document.querySelectorAll('#fRarity .vb-chip').forEach(function (x) { x.classList.toggle('is-active', x === chip); }); renderGrid(); return; }
    if (t.id === 'app') closeShop();
  }
  function onChange(e) {
    var t = e.target;
    if (t.id === 'fPrice') { S.f.price = t.value; renderGrid(); }
    else if (t.id === 'fSort') { S.f.sort = t.value; renderGrid(); }
    else if (t.id === 'qtyIn') setQty(t.value);
    else if (t.id === 'perkUse' && S.dlg) { S.dlg.perk = t.checked; renderBuybox(); var pk = perkUse; pk && pk.focus(); }
  }
  function onKey(e) {
    if (!S.open) return;
    var top = topLayer();
    if (e.key === 'Escape') {
      e.preventDefault();
      if (top) { closeLayer(top); return; }
      if (document.activeElement === $('q') && $('q').value) { $('q').value = ''; onSearch(); return; }
      closeShop(); return;
    }
    var tag = (e.target.tagName || '').toLowerCase(), typing = tag === 'input' || tag === 'select' || tag === 'textarea';
    if (e.key === '/' && !typing && !top) { e.preventDefault(); $('q').focus(); return; }
    if (e.target.id === 'qtyIn' && (e.key === 'ArrowUp' || e.key === 'ArrowDown')) { e.preventDefault(); setQty(S.dlg.qty + (e.key === 'ArrowUp' ? 1 : -1)); var i = $('qtyIn'); i && i.focus(); return; }
    if (e.target.id === 'codeIn' && e.key === 'Enter') { redeem(); return; }
    if (e.key === 'Enter' && e.target.classList && e.target.classList.contains('hero__slide')) { openProduct(parseInt(e.target.dataset.id, 10)); return; }
    if (e.key === 'Tab' && top) { // keep focus inside the open dialog
      var f = top.querySelectorAll('button:not([disabled]), input, select, [tabindex="0"]');
      if (!f.length) return;
      var first = f[0], last = f[f.length - 1];
      if (e.shiftKey && (document.activeElement === first || !top.contains(document.activeElement))) { e.preventDefault(); last.focus(); }
      else if (!e.shiftKey && (document.activeElement === last || !top.contains(document.activeElement))) { e.preventDefault(); first.focus(); }
    }
  }
  function onSearch() {
    S.q = $('q').value.trim();
    if (S.q) {
      if (S.view !== 'all') { S.prev = S.view; S.view = 'all'; stopHero(); renderRail(); renderView(); $('main').scrollTop = 0; }
      else renderGrid();
    } else if (S.view === 'all') {
      var back = S.prev || 'home'; S.prev = null;
      setView(back);
    }
  }
  function redeem() {
    var inp = $('codeIn'), msg = $('codeMsg'); if (!inp) return;
    var code = inp.value.trim();
    if (!code) { msg.className = 'msg vb-warn'; msg.textContent = 'Enter a code first.'; return; }
    var b = $('btnRedeem'); b.disabled = true;
    VB.post('redeem', { code: code }).then(function (res) {
      b.disabled = false;
      if (res && res.ok) {
        if (res.catalog) setCatalog(res.catalog);
        VB.toast('success', 'Code accepted', res.message, 4500);
        renderView();
      } else {
        var m2 = (res && res.message) || 'Could not redeem that code.';
        msg.className = 'msg vb-bad'; msg.textContent = m2; VB.toast('error', 'Code not accepted', m2, 3500);
      }
    });
  }

  /* ------------------------------------------------------------ open / close */
  function openShop(cat) {
    S.open = true; S.view = 'home'; S.q = ''; $('q').value = ''; S.history = null; S.heroIdx = 0;
    S.f = { rarity: 'all', price: 'any', stock: false, unlocked: false, sort: 'featured' };
    S.coinsShown = 0;
    var app = $('app'); app.hidden = false; app.classList.remove('is-in'); void app.offsetWidth; app.classList.add('is-in');
    setCatalog(cat);
    renderRail(); renderView(); $('main').scrollTop = 0;
    setTimeout(function () { var m = $('main'); m && m.focus({ preventScroll: true }); }, 60);
  }
  function hideShop() {
    S.open = false; stopHero(); closeAllLayers();
    var app = $('app'); app.hidden = true; app.classList.remove('is-in');
  }
  function closeShop() {
    if (S.busy) return;
    hideShop();
    VB.post('close', {});
  }

  VB.onMessage('open', function (d) { if (d && d.products) openShop(d); });
  VB.onMessage('close', function () { hideShop(); });

  // live countdowns (boosters / promos) once a second, only while open
  setInterval(function () {
    if (!S.open) return;
    var el = document.querySelectorAll('[data-rem]');
    for (var i = 0; i < el.length; i++) {
      var left = Math.max(0, Number(el[i].dataset.rem) - Math.floor((Date.now() - S.receivedAt) / 1000));
      el[i].textContent = VB.fmt.duration(left) + ' left';
    }
  }, 1000);

  document.addEventListener('click', onClick);
  document.addEventListener('change', onChange);
  document.addEventListener('keydown', onKey, true);
  $('q').addEventListener('input', VB.debounce(onSearch, 120));
  // block the browser context menu / text drag inside the store
  document.addEventListener('contextmenu', function (e) { e.preventDefault(); });
  document.addEventListener('dragstart', function (e) { e.preventDefault(); });

  window.__shop = { S: S, openShop: openShop, setView: setView, openProduct: openProduct };
})();

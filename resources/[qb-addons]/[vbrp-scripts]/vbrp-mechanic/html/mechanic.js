(function () {
  'use strict';
  var $ = function (s, r) { return (r || document).querySelector(s); };
  var esc = VB.esc;
  var app = $('#app'), main = $('#main'), nav = $('#nav');
  var S = {
    tab: 'home', boot: null, ctx: 'home', vehicle: null, veh: null, cart: [], order: null, parts: null, cat: null,
    svc: 'repair', cosCat: null, customer: 'self', account: 'bank', people: [], dyno: null, working: false,
  };

  function call(action, payload) { return VB.post('call', { action: action, payload: payload || {} }); }
  function money(n) { return VB.fmt.cash(n || 0); }
  function num(v) { var n = Number(v); return isFinite(n) ? n : NaN; }

  var ERR = {
    forbidden: 'Not allowed', rate_limited: 'Slow down', not_mechanic: 'You are not a mechanic', off_duty: 'Go on duty first', bad_plate: 'No vehicle linked',
    vehicle_not_here: 'The vehicle is not next to you', vehicle_not_in_bay: 'Park the vehicle inside the service bay', not_at_bay: 'Stand in the service bay',
    need_toolbox: 'You need your mechanic toolbox for roadside work', bad_lines: 'Add at least one job', open_order: 'You still have an open order',
    customer_offline: 'That customer is not online', customer_far: 'The customer is too far away', bad_customer: 'Pick a customer',
    level_too_low: 'Your mechanic level is too low for that', nothing_to_repair: 'Nothing to repair there', nothing_to_do: 'Nothing to charge for',
    too_damaged: 'That system is too damaged to tune: repair it first', no_change: 'Already like that', not_in_field: 'Not possible at the roadside',
    duplicate_line: 'The same job twice', insufficient_funds: 'Not enough money', shop_funds: 'The shop account cannot pay for that', daily_limit: 'Daily parts limit reached',
    inventory_full: 'Inventory is full', missing_materials: 'Missing materials', not_at_counter: 'Go to the parts counter', bad_amount: 'Amount out of range',
    already_crafting: 'Already crafting', bad_value: 'Value out of range', busy: 'Busy, try again', failed: 'Failed', server_error: 'Server error (see console)',
    unknown_shop: 'Unknown shop', bad_type: 'Bad type', too_many: 'Too many stations for this shop', unknown_station: 'Unknown station', not_open: 'That order is not open',
    shop_account_error: 'The shop account could not process that', unknown_order: 'Unknown order', bad_order: 'Unknown order',
  };
  function errText(r) {
    if (!r) return 'No response';
    var m = ERR[r.error] || r.error || 'Failed';
    if (r.error === 'level_too_low' && r.need) m += ' (needs level ' + r.need + ')';
    return m;
  }
  function toastErr(r) { VB.toast('error', 'Mechanic', errText(r)); }

  // ------------------------------------------------------------------ helpers
  function tone(v) { return v >= 70 ? '' : (v >= 40 ? 'warn' : 'bad'); }
  function ring(label, v) {
    return '<div class="vb-card mx-gauge"><div class="mx-ring ' + tone(v) + '" style="--p:' + Math.max(0, Math.min(100, v)) + '"><span>' + Math.round(v) + '%</span></div><div>' + esc(label) + '</div></div>';
  }
  function bar(v) { return '<div class="mx-bar ' + tone(v) + '"><i style="width:' + Math.max(0, Math.min(100, v)) + '%"></i></div>'; }
  function lvl() { return S.boot ? S.boot.me.level : 1; }
  function systemDef(key) { var l = S.boot.systems; for (var i = 0; i < l.length; i++) if (l[i].key === key) return l[i]; return null; }
  function inField() { return S.ctx === 'field'; }
  function canWork() { return (S.ctx === 'bay' || S.ctx === 'field') && S.vehicle; }

  // ------------------------------------------------------------------ cart
  function cartKey(l) {
    if (l.t === 'repair') return 'repair:' + l.system;
    if (l.t === 'tune') return 'tune:' + l.stat;
    if (l.t === 'swap') return 'swap';
    if (l.t === 'handling') return 'handling:' + l.key;
    if (l.t === 'dyno') return 'dyno';
    if (l.t === 'cosmetic') return 'cos:' + l.ck;
    return l.t;
  }
  function cartSet(line) {
    var k = cartKey(line);
    S.cart = S.cart.filter(function (l) { return cartKey(l) !== k; });
    S.cart.push(line);
    renderCart();
  }
  function cartDel(k) { S.cart = S.cart.filter(function (l) { return cartKey(l) !== k; }); renderCart(); }
  function cartHas(k) { return S.cart.some(function (l) { return cartKey(l) === k; }); }
  function cartTotal() { return S.cart.reduce(function (a, l) { return a + (l.price || 0); }, 0); }

  function repairEstimate(sysKey) {
    var s = systemDef(sysKey), cur = S.veh ? S.veh.condition[sysKey] : 100;
    var cap = inField() ? S.boot.field.maxRestore : 100;
    if (!s || cur >= cap - 0.5) return null;
    var kits = Math.ceil((cap - cur) / s.restore);
    return { kits: kits, price: Math.round(kits * s.price * (inField() ? S.boot.field.multiplier : 1)), system: s };
  }
  function addRepair(sysKey) {
    var e = repairEstimate(sysKey); if (!e) return;
    cartSet({ t: 'repair', system: sysKey, price: e.price, label: e.system.label + ' repair (' + e.kits + ' x ' + e.system.partLabel + ')' });
  }

  function renderCart() {
    var el = $('#cart'); if (!el) return;
    var lines = S.cart.map(function (l) {
      return '<div class="mx-line"><span>' + esc(l.label) + '</span><span>' + money(l.price) + ' <span class="mx-x" data-k="' + esc(cartKey(l)) + '">&#10005;</span></span></div>';
    }).join('') || '<div class="vb-muted">Nothing added yet.</div>';
    var people = '<option value="self">Myself (I pay)</option>' + (S.boot.orders.freeForBoss ? '<option value="free">No charge (boss)</option>' : '') +
      S.people.map(function (p) { return '<option value="' + esc(p.id) + '">' + esc(p.name) + ' (' + esc(p.id) + ')</option>'; }).join('');
    el.innerHTML = '<div class="vb-card-title">Work order</div><div class="mx-cart-lines">' + lines + '</div>' +
      '<div class="mx-total"><span>Total</span><span>' + money(cartTotal()) + '</span></div>' +
      '<label class="vb-field"><span class="vb-label">Customer</span><select class="vb-select" id="cust">' + people + '</select></label>' +
      '<div class="vb-row"><button class="vb-btn vb-btn--sm" id="cust-r">Refresh people nearby</button></div>' +
      '<label class="vb-field"><span class="vb-label">If I pay, use</span><select class="vb-select" id="acct"><option value="bank">Bank</option><option value="cash">Cash</option></select></label>' +
      '<button class="vb-btn vb-btn--primary vb-btn--block" id="send"' + (S.cart.length && !S.order ? '' : ' disabled') + '>Send quote</button>' +
      '<div class="mx-msg" id="cart-msg">' + (S.order ? 'You have an open order: finish it in the Orders tab first.' : '') + '</div>';
    $('#cust').value = S.customer; $('#acct').value = S.account;
    $('#cust').onchange = function () { S.customer = this.value; };
    $('#acct').onchange = function () { S.account = this.value; };
    $('#cust-r').onclick = function () { loadPeople(renderCart); };
    $('#send').onclick = sendQuote;
    el.querySelectorAll('.mx-x').forEach(function (x) { x.onclick = function () { removeLine(x.dataset.k); }; });
  }
  function removeLine(k) {
    // taking a cosmetic back out also takes it off the car
    var line = S.cart.filter(function (l) { return cartKey(l) === k; })[0];
    cartDel(k);
    if (line && line.t === 'cosmetic' && line.orig !== undefined) VB.post('preview', { kind: line.kind, value: line.orig });
    if (S.tab === 'service') renderService();
  }
  function loadPeople(cb) {
    call('nearby').then(function (r) { if (r && r.ok) S.people = r.people; if (cb) cb(); });
  }

  function sendQuote() {
    var msg = $('#cart-msg');
    VB.post('previewReset', {}).then(function () {
      var lines = S.cart.map(function (l) {
        var o = { t: l.t };
        ['system', 'stat', 'level', 'key', 'value', 'kind'].forEach(function (k) { if (l[k] !== undefined) o[k] = l[k]; });
        if (l.t === 'cosmetic') { o.kind = l.kind; o.value = l.value; o.label = l.label; }
        return o;
      });
      call('quote', { lines: lines, customer: S.customer, account: S.account }).then(function (r) {
        if (!r || !r.ok) { msg.className = 'mx-msg is-bad'; msg.textContent = errText(r); if (r && r.error === 'open_order') loadOrders(); return; }
        S.order = r.order; S.cart = [];
        VB.toast('success', 'Quote', r.waiting ? 'Waiting for the customer to accept' : 'Paid, ready to start');
        goTab('orders');
      });
    });
  }

  // ------------------------------------------------------------------ vehicle
  function loadVehicle(cb) {
    if (!S.vehicle) { S.veh = null; if (cb) cb(); return; }
    call('vehicle', {}).then(function (r) {
      S.veh = r && r.ok ? r.vehicle : null;
      if (!S.veh && r) S.vehErr = errText(r);
      if (cb) cb();
    });
  }
  function relink() {
    VB.post('relink', {}).then(function (r) {
      S.vehicle = r && r.vehicle || null; S.cart = []; S.cat = null;
      loadVehicle(function () { goTab(S.tab); });
    });
  }
  function noVehicle() {
    return '<div class="vb-empty"><div class="vb-empty__title">No vehicle linked</div><div>Stand in a service bay (or next to a car with your toolbox) and press Re-link.</div>' +
      '<div style="margin-top:10px"><button class="vb-btn vb-btn--primary" id="relink">Re-link vehicle</button></div></div>';
  }
  function wireRelink() { var b = $('#relink'); if (b) b.onclick = relink; }

  function viewVehicle() {
    if (!S.vehicle) { main.innerHTML = noVehicle(); return wireRelink(); }
    main.innerHTML = '<div class="vb-skeleton" style="height:120px"></div>';
    loadVehicle(function () {
      var v = S.veh;
      if (!v) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Cannot read this vehicle</div><div>' + esc(S.vehErr || '') + '</div><div style="margin-top:10px"><button class="vb-btn" id="relink">Re-link vehicle</button></div></div>'; return wireRelink(); }
      var gauges = S.boot.systems.map(function (s) { return ring(s.label, v.condition[s.key]); }).join('');
      var tuneTxt = Object.keys(v.tune || {}).filter(function (k) { return v.tune[k] > 0; }).map(function (k) { return k + ' ' + v.tune[k]; }).join(', ') || 'stock';
      main.innerHTML =
        '<div class="vb-grid vb-grid--4">' +
        '<div class="vb-stat"><span class="vb-stat__label">Vehicle</span><span class="vb-stat__value">' + esc(S.vehicle.label || 'Vehicle') + '</span><span class="vb-stat__sub mx-mono">' + esc(v.plate) + '</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Overall</span><span class="vb-stat__value ' + (v.average >= 70 ? 'is-good' : '') + '">' + Math.round(v.average) + '%</span><span class="vb-stat__sub">' + (v.roadworthy ? 'Roadworthy' : 'NOT roadworthy') + (v.beyondRepair ? ' - total loss' : '') + '</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Owner</span><span class="vb-stat__value">' + esc(v.owner ? v.owner.name : 'Unregistered') + '</span><span class="vb-stat__sub">' + VB.fmt.num(v.mileage) + ' km</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Tuning</span><span class="vb-stat__value">' + esc(v.swap === 'stock' ? 'Stock engine' : v.swap) + '</span><span class="vb-stat__sub">' + esc(tuneTxt) + '</span></div></div>' +
        '<div class="vb-section-title" style="margin-top:16px">System condition</div><div class="mx-gauges">' + gauges + '</div>' +
        '<div class="vb-row" style="margin-top:14px;gap:10px"><button class="vb-btn vb-btn--primary" id="full">Quote a full repair</button><button class="vb-btn" id="relink">Re-link vehicle</button><button class="vb-btn" id="rescan">Scan again</button>' +
        '<span class="vb-muted">' + (v.lastService ? 'Last service ' + esc(VB.fmt.time(v.lastService)) : 'Never serviced here') + '</span></div>';
      wireRelink();
      $('#rescan').onclick = viewVehicle;
      $('#full').onclick = function () {
        if (!canWork()) return VB.toast('error', 'Mechanic', 'Open this from a service bay (or roadside with your toolbox)');
        var n = 0;
        S.boot.systems.forEach(function (s) { if (lvl() >= s.level && repairEstimate(s.key)) { addRepair(s.key); n++; } });
        VB.toast(n ? 'success' : 'info', 'Work order', n ? n + ' repair job(s) added' : 'Nothing to repair (or your level is too low)');
        goTab('service');
      };
    });
  }

  // ------------------------------------------------------------------ service (builder)
  var SVC = [['repair', 'Repairs'], ['tune', 'Tuning'], ['swap', 'Engine'], ['handling', 'Handling'], ['dyno', 'Dyno'], ['cos', 'Customise']];

  function viewService() {
    if (!canWork()) {
      main.innerHTML = S.vehicle ? '<div class="vb-empty"><div class="vb-empty__title">Open this from a service bay</div><div>Quotes need the vehicle inside one of your bays, or roadside work with your toolbox.</div></div>' : noVehicle();
      return wireRelink();
    }
    if (!S.veh) { main.innerHTML = '<div class="vb-skeleton" style="height:120px"></div>'; return loadVehicle(renderService); }
    renderService();
  }
  function renderService() {
    var chips = SVC.filter(function (c) { return !(inField() && c[0] !== 'repair'); }).map(function (c) {
      return '<button class="vb-chip' + (S.svc === c[0] ? ' is-active' : '') + '" data-s="' + c[0] + '">' + c[1] + '</button>';
    }).join('');
    main.innerHTML = '<div class="mx-split"><div><div class="mx-chips" id="svc-chips">' + chips + '</div><div id="svc-body"></div></div><div class="vb-card mx-cart" id="cart"></div></div>';
    main.querySelectorAll('#svc-chips .vb-chip').forEach(function (b) { b.onclick = function () { S.svc = b.dataset.s; renderService(); }; });
    if (inField() && S.svc !== 'repair') S.svc = 'repair';
    renderCart();
    var body = $('#svc-body');
    ({ repair: svcRepair, tune: svcTune, swap: svcSwap, handling: svcHandling, dyno: svcDyno, cos: svcCos })[S.svc](body);
  }

  function svcRepair(body) {
    var rows = S.boot.systems.map(function (s) {
      var cur = S.veh.condition[s.key], e = repairEstimate(s.key), locked = lvl() < s.level, on = cartHas('repair:' + s.key);
      var act = locked ? '<span class="vb-badge vb-badge--muted">Level ' + s.level + '</span>' : (!e ? '<span class="vb-badge vb-badge--good">OK</span>' :
        '<button class="vb-btn vb-btn--sm' + (on ? '' : ' vb-btn--primary') + '" data-r="' + s.key + '">' + (on ? 'Remove' : 'Add') + '</button>');
      return '<div class="mx-row' + (locked ? ' mx-lock' : '') + '"><div>' + esc(s.label) + '</div><div>' + bar(cur) + '</div><div>' + Math.round(cur) + '%</div>' +
        '<div class="vb-muted">' + (e ? e.kits + ' x ' + esc(s.partLabel) + '<br>' + money(e.price) : '') + (s.have ? '<br>you have ' + s.have : '') + '</div><div>' + act + '</div></div>';
    }).join('');
    body.innerHTML = '<div class="vb-card"><div class="vb-card-title">Repairs' + (inField() ? ' (roadside: up to ' + S.boot.field.maxRestore + '%, +' + Math.round((S.boot.field.multiplier - 1) * 100) + '%)' : '') + '</div>' +
      '<div class="vb-muted" style="margin-bottom:8px">You supply the parts from your inventory (buy or craft them at the parts counter). The customer pays labour and parts to the shop.</div>' + rows + '</div>';
    body.querySelectorAll('[data-r]').forEach(function (b) {
      b.onclick = function () { cartHas('repair:' + b.dataset.r) ? cartDel('repair:' + b.dataset.r) : addRepair(b.dataset.r); renderService(); };
    });
  }

  function svcTune(body) {
    var rows = S.boot.tuning.map(function (t) {
      var cur = Number((S.veh.tune || {})[t.key]) || 0, sysCond = S.veh.condition[t.system];
      var stages = '<button class="mx-opt' + (cur === 0 ? ' is-orig' : '') + (cartHas('tune:' + t.key) && lineLevel('tune:' + t.key) === 0 ? ' is-on' : '') + '" data-t="' + t.key + '" data-l="0">Stock</button>';
      for (var i = 1; i <= t.prices.length; i++) {
        var inc = 0; for (var j = cur + 1; j <= i; j++) inc += t.prices[j - 1];
        var locked = lvl() < t.levels[i - 1];
        stages += '<button class="mx-opt' + (cur === i ? ' is-orig' : '') + (lineLevel('tune:' + t.key) === i ? ' is-on' : '') + (locked ? ' mx-lock' : '') + '" data-t="' + t.key + '" data-l="' + i + '"' + (locked ? ' data-lock="' + t.levels[i - 1] + '"' : '') + '>Stage ' + i + (i > cur ? ' - ' + money(inc) : '') + (locked ? ' (Lv ' + t.levels[i - 1] + ')' : '') + '</button>';
      }
      return '<div class="mx-row mx-row-t"><div>' + esc(t.label) + '<br><span class="vb-muted">now: stage ' + cur + '</span></div><div class="mx-stages">' + stages + '</div><div class="vb-muted">' + esc(t.system) + ' ' + Math.round(sysCond) + '%' + (sysCond < 60 ? '<br><span class="vb-badge vb-badge--bad">repair first</span>' : '') + '</div></div>';
    }).join('');
    body.innerHTML = '<div class="vb-card"><div class="vb-card-title">Performance tuning</div><div class="vb-muted" style="margin-bottom:8px">Permanent, saved on the vehicle. The related system must be at least 60%.</div>' + rows + '</div>';
    body.querySelectorAll('[data-t]').forEach(function (b) {
      b.onclick = function () {
        if (b.dataset.lock) return VB.toast('error', 'Mechanic', 'Needs mechanic level ' + b.dataset.lock);
        var key = b.dataset.t, level = Number(b.dataset.l), cur = Number((S.veh.tune || {})[key]) || 0, t = S.boot.tuning.filter(function (x) { return x.key === key; })[0];
        if (level === cur) { cartDel('tune:' + key); return renderService(); }
        var price = 0; for (var i = cur + 1; i <= level; i++) price += t.prices[i - 1];
        cartSet({ t: 'tune', stat: key, level: level, price: price, label: level === 0 ? t.label + ': remove tuning' : t.label + ': stage ' + level });
        renderService();
      };
    });
  }
  function lineLevel(k) { var l = S.cart.filter(function (x) { return cartKey(x) === k; })[0]; return l ? l.level : -1; }

  function svcSwap(body) {
    var rows = S.boot.swaps.map(function (s) {
      var cur = S.veh.swap === s.key, on = cartHas('swap') && S.cart.filter(function (l) { return l.t === 'swap'; })[0].key === s.key, locked = lvl() < s.level;
      return '<div class="mx-row mx-row-t' + (locked ? ' mx-lock' : '') + '"><div>' + esc(s.label) + (cur ? ' <span class="vb-badge vb-badge--good">installed</span>' : '') + '</div><div class="vb-muted">' + esc(s.desc) + '</div><div>' +
        (cur ? '' : (locked ? '<span class="vb-badge vb-badge--muted">Level ' + s.level + '</span>' : '<button class="vb-btn vb-btn--sm' + (on ? '' : ' vb-btn--primary') + '" data-w="' + s.key + '">' + (on ? 'Remove' : 'Add - ' + money(s.price)) + '</button>')) + '</div></div>';
    }).join('');
    body.innerHTML = '<div class="vb-card"><div class="vb-card-title">Engine swap</div>' + rows + '</div>';
    body.querySelectorAll('[data-w]').forEach(function (b) {
      b.onclick = function () {
        var s = S.boot.swaps.filter(function (x) { return x.key === b.dataset.w; })[0];
        if (cartHas('swap') && S.cart.filter(function (l) { return l.t === 'swap'; })[0].key === s.key) cartDel('swap');
        else cartSet({ t: 'swap', key: s.key, price: s.price, label: 'Engine: ' + s.label });
        renderService();
      };
    });
  }

  function svcHandling(body) {
    var H = S.boot.handling;
    if (lvl() < H.level) { body.innerHTML = '<div class="vb-card"><div class="vb-empty"><div class="vb-empty__title">Handling tune unlocks at level ' + H.level + '</div></div></div>'; return; }
    var rows = H.sliders.map(function (s) {
      var cur = Number((S.veh.handling || {})[s.key]) || 0, pending = S.cart.filter(function (l) { return cartKey(l) === 'handling:' + s.key; })[0];
      var val = pending ? pending.value : cur;
      return '<div class="mx-slider"><div>' + esc(s.label) + '<br><span class="vb-muted">' + esc(s.side) + '</span></div><input type="range" min="' + (-H.range) + '" max="' + H.range + '" step="1" value="' + val + '" data-h="' + s.key + '"><div class="mx-mono" data-hv="' + s.key + '">' + (val > 0 ? '+' : '') + val + '%</div></div>';
    }).join('');
    body.innerHTML = '<div class="vb-card"><div class="vb-card-title">Handling fine tune (' + money(H.price) + ' per change)</div><div class="vb-muted" style="margin-bottom:8px">Offsets from the car\'s own numbers. Applies when it is driven.</div>' + rows + '</div>';
    body.querySelectorAll('[data-h]').forEach(function (inp) {
      inp.oninput = function () { var v = Number(inp.value); $('[data-hv="' + inp.dataset.h + '"]').textContent = (v > 0 ? '+' : '') + v + '%'; };
      inp.onchange = function () {
        var key = inp.dataset.h, v = Number(inp.value), cur = Number((S.veh.handling || {})[key]) || 0, sl = H.sliders.filter(function (x) { return x.key === key; })[0];
        if (v === cur) { cartDel('handling:' + key); return renderCart(); }
        cartSet({ t: 'handling', key: key, value: v, price: H.price, label: sl.label + ': ' + (v > 0 ? '+' : '') + v + '%' });
      };
    });
  }

  function svcDyno(body) {
    var on = cartHas('dyno');
    var res = S.dyno ? '<div class="mx-dyno"><div class="vb-stat"><span class="vb-stat__label">Power</span><span class="vb-stat__value is-accent">' + S.dyno.hp + ' hp</span></div><div class="vb-stat"><span class="vb-stat__label">Torque</span><span class="vb-stat__value">' + S.dyno.torque + ' Nm</span></div><div class="vb-stat"><span class="vb-stat__label">0-60</span><span class="vb-stat__value">' + S.dyno.zeroToSixty + ' s</span></div></div>' : '';
    body.innerHTML = '<div class="vb-card"><div class="vb-card-title">Dyno run</div><div class="vb-muted">A paid power readout from the current tune, engine and condition. Changes nothing on the car.</div>' +
      '<div class="vb-row" style="margin-top:10px"><button class="vb-btn' + (on ? '' : ' vb-btn--primary') + '" id="dyno">' + (on ? 'Remove from order' : 'Add a dyno run - ' + money(Math.round(S.boot.dyno.price * S.boot.shop.labour))) + '</button></div>' + res + '</div>';
    $('#dyno').onclick = function () {
      if (on) cartDel('dyno'); else cartSet({ t: 'dyno', price: Math.round(S.boot.dyno.price * S.boot.shop.labour), label: 'Dyno run' });
      renderService();
    };
  }

  // ------------------------------------------------------------------ customise studio
  function cosPrice(kind, value) {
    var P = S.boot.cosmetics, k = kind === 'mod' ? String(value.type) : ({ color1: 'paint', color2: 'secondary' })[kind] || kind;
    return P.prices[k] !== undefined ? P.prices[k] : P.default;
  }
  function cosSet(kind, value, label, ck, orig) {
    // putting the original value back removes the line instead of charging for nothing
    if (JSON.stringify(value) === JSON.stringify(orig)) { cartDel('cos:' + ck); VB.post('preview', { kind: kind, value: value }); return; }
    VB.post('preview', { kind: kind, value: value });
    cartSet({ t: 'cosmetic', kind: kind, value: value, label: label, ck: ck, orig: orig, price: cosPrice(kind, value) });
  }
  function cosLine(ck) { return S.cart.filter(function (l) { return cartKey(l) === 'cos:' + ck; })[0]; }

  function svcCos(body) {
    if (lvl() < S.boot.cosmetics.level) { body.innerHTML = '<div class="vb-card"><div class="vb-empty"><div class="vb-empty__title">Customising unlocks at level ' + S.boot.cosmetics.level + '</div></div></div>'; return; }
    if (!S.cat) { body.innerHTML = '<div class="vb-skeleton" style="height:120px"></div>'; return VB.post('catalog', {}).then(function (r) { if (r && r.ok) { S.cat = r; renderService(); } else body.innerHTML = '<div class="vb-empty"><div>Could not read the vehicle (is it still in the bay?)</div></div>'; }); }
    var C = S.cat, cur = C.current;
    var cats = [['paint', 'Paint and colours'], ['wheels', 'Wheels'], ['glass', 'Glass and plate'], ['lights', 'Lights'], ['extras', 'Extras'].concat([])];
    if (C.liveries) cats.push(['livery', 'Livery']);
    C.mods.forEach(function (m) { if (m.type !== 23 && m.type !== 24 && m.type !== 48) cats.push(['mod' + m.type, m.label]); });
    if (!S.cosCat || !cats.some(function (c) { return c[0] === S.cosCat; })) S.cosCat = 'paint';
    var list = cats.map(function (c) { return '<button class="vb-nav-item' + (S.cosCat === c[0] ? ' is-active' : '') + '" data-c="' + c[0] + '">' + esc(c[1]) + '</button>'; }).join('');
    body.innerHTML = '<div class="vb-card"><div class="vb-card-title">Customisation studio</div><div class="vb-muted" style="margin-bottom:8px">Click an option to see it on the car. Nothing is saved or charged until the customer accepts the quote.</div><div class="mx-cos"><div class="mx-cos-cats vb-nav vb-nav--vertical" id="cats">' + list + '</div><div id="opts"></div></div></div>';
    body.querySelectorAll('#cats [data-c]').forEach(function (b) { b.onclick = function () { S.cosCat = b.dataset.c; renderService(); }; });
    var o = $('#opts');

    function picker(title, items, curVal, kind, ck, mk) {
      var line = cosLine(ck), sel = curVal;
      if (line) sel = kind === 'mod' ? line.value.index : (kind === 'xenon' ? (line.value.on ? line.value.color : -2) : line.value);
      var h = '<div class="vb-section-title">' + esc(title) + ' <span class="vb-muted">' + money(cosPrice(kind, kind === 'mod' ? { type: Number(ck.replace('mod', '')) } : curVal)) + '</span></div><div class="mx-cos-opts">';
      items.forEach(function (it) { h += '<div class="mx-opt' + (String(it.value) === String(sel) ? ' is-on' : '') + (String(it.value) === String(curVal) ? ' is-orig' : '') + '" data-v="' + esc(it.value) + '">' + esc(it.label) + '</div>'; });
      o.insertAdjacentHTML('beforeend', h + '</div>');
      var last = o.querySelectorAll('.mx-cos-opts'); var grid = last[last.length - 1];
      grid.querySelectorAll('[data-v]').forEach(function (el) {
        el.onclick = function () {
          var v = Number(el.dataset.v);
          cosSet(kind, mk(v), title + ': ' + el.textContent, ck, mk(curVal));
          renderService();
        };
      });
    }
    function modSlot(m, extra) {
      var items = m.options.map(function (op) { return { value: op.index, label: op.label }; });
      picker(m.label, items, m.current, 'mod', 'mod' + m.type, function (v) { return { type: m.type, index: v }; });
    }

    if (S.cosCat === 'paint') {
      picker('Primary colour', C.colors, cur.color1, 'color1', 'color1', function (v) { return v; });
      picker('Secondary colour', C.colors, cur.color2, 'color2', 'color2', function (v) { return v; });
      picker('Pearlescent', C.colors, cur.pearl, 'pearl', 'pearl', function (v) { return v; });
    } else if (S.cosCat === 'wheels') {
      picker('Wheel type', C.wheelTypes, cur.wheeltype, 'wheeltype', 'wheeltype', function (v) { return v; });
      picker('Wheel colour', C.colors, cur.wheelcolor, 'wheelcolor', 'wheelcolor', function (v) { return v; });
      C.mods.forEach(function (m) { if (m.type === 23 || m.type === 24) modSlot(m); });
    } else if (S.cosCat === 'glass') {
      picker('Window tint', C.tints, cur.tint, 'tint', 'tint', function (v) { return v; });
      picker('Plate style', C.plates, cur.plate, 'plate', 'plate', function (v) { return v; });
    } else if (S.cosCat === 'lights') {
      picker('Xenon headlights', [{ value: -2, label: 'Off' }].concat(C.xenonColors), cur.xenon.on ? cur.xenon.color : -2, 'xenon', 'xenon', function (v) { return v === -2 ? { on: false, color: -1 } : { on: true, color: v }; });
      var nl = cosLine('neon'), neon = nl ? nl.value : cur.neon;
      var hex = neon.on ? '#' + [neon.r, neon.g, neon.b].map(function (x) { var s = Number(x).toString(16); return s.length < 2 ? '0' + s : s; }).join('') : '#ff3b7f';
      o.insertAdjacentHTML('beforeend', '<div class="vb-section-title">Underglow <span class="vb-muted">' + money(cosPrice('neon', {})) + '</span></div><div class="vb-row" style="gap:10px"><input type="color" id="neonc" value="' + hex + '"><button class="mx-opt' + (neon.on ? ' is-on' : '') + '" id="neon-on">On with this colour</button><button class="mx-opt' + (!neon.on ? ' is-on' : '') + '" id="neon-off">Off</button></div>');
      var origNeon = cur.neon.on ? { on: true, r: cur.neon.r, g: cur.neon.g, b: cur.neon.b } : { on: false };
      function rgb() { var h2 = $('#neonc').value; return { on: true, r: parseInt(h2.substr(1, 2), 16), g: parseInt(h2.substr(3, 2), 16), b: parseInt(h2.substr(5, 2), 16) }; }
      $('#neon-on').onclick = function () { cosSet('neon', rgb(), 'Underglow', 'neon', origNeon); renderService(); };
      $('#neon-off').onclick = function () { cosSet('neon', { on: false }, 'Underglow off', 'neon', origNeon); renderService(); };
    } else if (S.cosCat === 'extras') {
      var h = '<div class="vb-section-title">Extras <span class="vb-muted">' + money(cosPrice('extra', {})) + ' each</span></div><div class="mx-cos-opts">';
      if (!C.extras.length) h += '<div class="vb-muted">This vehicle has no extras.</div>';
      C.extras.forEach(function (ex) {
        var ln = cosLine('extra' + ex.id), on = ln ? ln.value.on : ex.on;
        h += '<div class="mx-opt' + (on ? ' is-on' : '') + (ex.on ? ' is-orig' : '') + '" data-x="' + ex.id + '">Extra ' + ex.id + ': ' + (on ? 'on' : 'off') + '</div>';
      });
      o.innerHTML = h + '</div>';
      o.querySelectorAll('[data-x]').forEach(function (el) {
        el.onclick = function () {
          var id = Number(el.dataset.x), ex = C.extras.filter(function (e) { return e.id === id; })[0], ln = cosLine('extra' + id), on = ln ? ln.value.on : ex.on;
          cosSet('extra', { id: id, on: !on }, 'Extra ' + id + (!on ? ' on' : ' off'), 'extra' + id, { id: id, on: ex.on });
          renderService();
        };
      });
    } else if (S.cosCat === 'livery') {
      var lv = []; lv.push({ value: -1, label: 'None' }); for (var i = 0; i < C.liveries; i++) lv.push({ value: i, label: 'Livery ' + (i + 1) });
      picker('Livery', lv, cur.livery, 'livery', 'livery', function (v) { return v; });
    } else {
      var m = C.mods.filter(function (x) { return 'mod' + x.type === S.cosCat; })[0];
      if (m) modSlot(m);
    }
  }

  // ------------------------------------------------------------------ orders
  function loadOrders(cb) {
    call('orders').then(function (r) {
      if (r && r.ok) { S.orders = r.orders; S.order = r.open || null; }
      if (cb) cb();
    });
  }
  function statusBadge(st) {
    var m = { quote: ['cyan', 'Waiting'], paid: ['good', 'Paid'], done: ['good', 'Done'], declined: ['bad', 'Declined'], expired: ['muted', 'Expired'], cancelled: ['muted', 'Cancelled'] }[st] || ['muted', st];
    return '<span class="vb-badge vb-badge--' + m[0] + '">' + esc(m[1]) + '</span>';
  }
  function viewOrders() {
    main.innerHTML = '<div class="vb-skeleton" style="height:100px"></div>';
    loadOrders(function () {
      var o = S.order, cur = '';
      if (o) {
        var lines = o.lines.map(function (l, i) { return '<div class="mx-line"><span>' + (i < o.done ? '&#10003; ' : '') + esc(l.label) + '</span><span>' + money(l.price) + '</span></div>'; }).join('');
        var act = '';
        if (o.status === 'quote') act = '<div class="vb-muted">Waiting for the customer to accept...</div><button class="vb-btn vb-btn--sm" id="oc">Cancel quote</button>';
        if (o.status === 'paid') act = '<button class="vb-btn vb-btn--primary" id="ow">' + (o.done ? 'Continue work' : 'Start work') + '</button>' + (S.boot.me.boss ? ' <button class="vb-btn vb-btn--sm" id="oc">Cancel and refund</button>' : '');
        cur = '<div class="vb-card"><div class="vb-card-title">Open order #' + esc(o.id) + ' ' + statusBadge(o.status) + '</div><div class="vb-muted mx-mono">' + esc(o.plate) + ' - ' + esc(o.customer || 'no customer') + '</div>' +
          '<div class="mx-cart-lines" style="margin:10px 0">' + lines + '</div><div class="mx-total"><span>Total</span><span>' + money(o.total) + '</span></div><div class="vb-row" style="margin-top:10px;gap:10px">' + act + '</div></div>';
      } else cur = '<div class="vb-card"><div class="vb-muted">No open order. Build one in the Service tab.</div></div>';
      var rows = (S.orders || []).map(function (x) {
        return '<tr><td class="mx-mono">#' + esc(x.id) + '</td><td>' + statusBadge(x.status) + '</td><td class="mx-mono">' + esc(x.plate) + '</td><td>' + esc(x.customer || '-') + '</td><td>' + esc(x.mechanic) + '</td><td class="is-num">' + money(x.total) + '</td><td class="is-num">' + (x.commission ? money(x.commission) : '-') + '</td><td>' + esc(x.lines.length) + ' job(s)</td></tr>';
      }).join('') || '<tr><td colspan="8" class="vb-muted">No orders yet</td></tr>';
      main.innerHTML = cur + '<div class="vb-section-title" style="margin-top:16px">' + (S.boot.me.boss ? 'All shop orders' : 'My orders') + '</div><div class="vb-table-wrap mx-scroll"><table class="vb-table"><thead><tr><th>#</th><th>Status</th><th>Plate</th><th>Customer</th><th>Mechanic</th><th class="is-num">Total</th><th class="is-num">Commission</th><th>Jobs</th></tr></thead><tbody>' + rows + '</tbody></table></div>';
      var ow = $('#ow'); if (ow) ow.onclick = function () { startWork(); };
      var oc = $('#oc'); if (oc) oc.onclick = function () {
        VB.confirm('Cancel order', o.status === 'paid' ? 'Cancel this order? If no work was done the customer is refunded from the shop account.' : 'Cancel this quote?', 'Cancel order', true).then(function (yes) {
          if (!yes) return;
          call('cancel', { id: o.id }).then(function (r) { if (r && r.ok) { S.order = null; VB.toast('success', 'Order', 'Cancelled'); viewOrders(); } else toastErr(r); });
        });
      };
    });
  }
  function startWork() {
    if (!S.order || !S.vehicle) return VB.toast('error', 'Mechanic', 'Link the vehicle first (Re-link)');
    VB.post('perform', { order: S.order });
  }

  // ------------------------------------------------------------------ parts counter
  function viewParts() {
    main.innerHTML = '<div class="vb-skeleton" style="height:100px"></div>';
    call('parts').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Parts counter</div><div>' + esc(errText(r)) + '</div><div style="margin-top:8px" class="vb-muted">Stand at your shop\'s parts counter.</div></div>'; return; }
      S.parts = r;
      var rows = r.parts.map(function (p) {
        var craft = p.craft ? p.craft.needs.map(function (n) { return '<span class="' + (n.have >= n.qty ? '' : 'vb-muted') + '">' + n.qty + ' ' + esc(n.label) + '</span>'; }).join(', ') + '<br><span class="vb-muted">' + p.craft.seconds + ' s' + (p.craft.ok ? '' : ' - level ' + p.craft.level) + '</span>' : '';
        return '<tr><td>' + esc(p.label) + '<br><span class="vb-muted">' + esc(p.system) + '</span></td><td class="is-num">' + p.have + '</td><td class="is-num">' + money(p.cost) + '</td><td>' +
          '<div class="vb-row" style="gap:6px"><input class="vb-input" type="number" min="1" max="' + r.perTrip + '" value="1" style="width:60px" data-q="' + esc(p.item) + '"><button class="vb-btn vb-btn--sm vb-btn--primary" data-b="' + esc(p.item) + '" data-f="shop">Shop pays</button><button class="vb-btn vb-btn--sm" data-b="' + esc(p.item) + '" data-f="self">I pay</button></div></td><td>' + craft + '</td><td>' +
          (p.craft ? '<button class="vb-btn vb-btn--sm" data-c="' + esc(p.item) + '"' + (p.craft.ok ? '' : ' disabled') + '>Craft</button>' : '') + '</td></tr>';
      }).join('');
      var mats = r.materials.map(function (m) {
        return '<tr><td>' + esc(m.label) + '</td><td class="is-num">' + m.have + '</td><td class="is-num">' + money(m.price) + '</td><td><div class="vb-row" style="gap:6px"><input class="vb-input" type="number" min="1" max="' + r.perTrip + '" value="1" style="width:60px" data-q="' + esc(m.item) + '"><button class="vb-btn vb-btn--sm vb-btn--primary" data-b="' + esc(m.item) + '" data-f="shop">Shop pays</button><button class="vb-btn vb-btn--sm" data-b="' + esc(m.item) + '" data-f="self">I pay</button></div></td></tr>';
      }).join('');
      main.innerHTML = '<div class="vb-grid vb-grid--3"><div class="vb-stat"><span class="vb-stat__label">Shop account</span><span class="vb-stat__value is-gold">' + (r.balance === null ? 'n/a' : money(r.balance)) + '</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">My parts today</span><span class="vb-stat__value">' + r.boughtToday + ' / ' + r.limit + '</span><span class="vb-stat__sub">bought on the shop account</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Level</span><span class="vb-stat__value">' + lvl() + '</span><span class="vb-stat__sub">' + esc(S.boot.me.title) + '</span></div></div>' +
        '<div class="vb-section-title" style="margin-top:16px">Parts</div><div class="vb-table-wrap"><table class="vb-table mx-ptable"><thead><tr><th>Part</th><th class="is-num">Have</th><th class="is-num">Counter</th><th>Buy</th><th>Craft needs</th><th></th></tr></thead><tbody>' + rows + '</tbody></table></div>' +
        '<div class="vb-section-title" style="margin-top:16px">Materials</div><div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Material</th><th class="is-num">Have</th><th class="is-num">Price</th><th>Buy</th></tr></thead><tbody>' + mats + '</tbody></table></div>';
      main.querySelectorAll('[data-b]').forEach(function (b) {
        b.onclick = function () {
          var q = num($('[data-q="' + b.dataset.b + '"]').value);
          if (!(q >= 1)) return;
          call('buy', { item: b.dataset.b, qty: Math.floor(q), from: b.dataset.f, account: S.account }).then(function (res) {
            if (res && res.ok) { VB.toast('success', 'Bought', Math.floor(q) + ' x ' + b.dataset.b + ' (' + money(res.total) + ')'); viewParts(); } else toastErr(res);
          });
        };
      });
      main.querySelectorAll('[data-c]').forEach(function (b) { b.onclick = function () { VB.post('craft', { item: b.dataset.c }); }; });
    });
  }

  // ------------------------------------------------------------------ shop (boss)
  function viewShop() {
    main.innerHTML = '<div class="vb-skeleton" style="height:100px"></div>';
    call('shop').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Bosses only</div></div>'; return; }
      var staff = r.staff.map(function (s) { return '<tr><td>' + esc(s.name) + '</td><td>' + s.level + ' - ' + esc(s.title) + '</td><td class="is-num">' + VB.fmt.num(s.xp) + '</td><td class="is-num">' + s.jobs + '</td><td class="is-num">' + money(s.earned) + '</td></tr>'; }).join('') || '<tr><td colspan="5" class="vb-muted">No staff yet</td></tr>';
      main.innerHTML = '<div class="vb-grid vb-grid--4"><div class="vb-stat"><span class="vb-stat__label">Shop account</span><span class="vb-stat__value is-gold">' + (r.balance === null ? 'n/a' : money(r.balance)) + '</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Today</span><span class="vb-stat__value">' + money(r.today.revenue) + '</span><span class="vb-stat__sub">' + r.today.orders + ' jobs</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">7 days</span><span class="vb-stat__value">' + money(r.week.revenue) + '</span><span class="vb-stat__sub">' + r.week.orders + ' jobs</span></div>' +
        '<div class="vb-stat"><span class="vb-stat__label">Commission paid (7d)</span><span class="vb-stat__value">' + money(r.week.commission) + '</span></div></div>' +
        '<div class="mx-forms"><form class="vb-card mx-form" id="sf"><div class="vb-card-title">Prices and pay</div>' +
        '<label class="vb-field"><span class="vb-label">Labour multiplier (' + r.limits.labourMin + ' to ' + r.limits.labourMax + ') on every service price</span><input class="vb-input" name="labour" type="number" step="0.05" min="' + r.limits.labourMin + '" max="' + r.limits.labourMax + '" value="' + r.labour + '"></label>' +
        '<label class="vb-field"><span class="vb-label">Mechanic commission % (0 to ' + r.limits.commissionMax + '), paid from the shop account when a job is finished</span><input class="vb-input" name="commission" type="number" step="1" min="0" max="' + r.limits.commissionMax + '" value="' + r.commission + '"></label>' +
        '<div class="vb-row"><button class="vb-btn vb-btn--primary vb-btn--sm" type="submit">Save</button></div><div class="mx-msg" id="sm"></div></form></div>' +
        '<div class="vb-section-title" style="margin-top:16px">Staff</div><div class="vb-table-wrap mx-scroll"><table class="vb-table"><thead><tr><th>Name</th><th>Level</th><th class="is-num">XP</th><th class="is-num">Jobs</th><th class="is-num">Earned</th></tr></thead><tbody>' + staff + '</tbody></table></div>';
      $('#sf').onsubmit = function (e) {
        e.preventDefault();
        var fd = new FormData(this), d = { labour: num(fd.get('labour')), commission: num(fd.get('commission')) };
        call('shop_set', d).then(function (res) { var m = $('#sm'); if (res && res.ok) { m.className = 'mx-msg is-good'; m.textContent = 'Saved'; S.boot.shop.labour = d.labour; S.boot.shop.commission = d.commission; } else { m.className = 'mx-msg is-bad'; m.textContent = errText(res); } });
      };
    });
  }

  // ------------------------------------------------------------------ admin (stations, vehicle reset, audit)
  function viewAdmin() {
    main.innerHTML = '<div class="vb-skeleton" style="height:100px"></div>';
    call('stations').then(function (r) {
      if (!r || !r.ok) { main.innerHTML = '<div class="vb-empty"><div class="vb-empty__title">Not allowed</div></div>'; return; }
      var rows = r.stations.map(function (s) {
        return '<tr><td class="mx-mono">#' + s.id + '</td><td>' + esc(s.shop) + '</td><td>' + esc(s.type) + '</td><td>' + esc(s.label) + '</td><td class="is-num">' + s.radius + ' m</td><td>' + (r.admin ? '<button class="vb-btn vb-btn--sm" data-g="' + s.id + '">Go to</button> ' : '') + '<button class="vb-btn vb-btn--ghost vb-btn--sm" data-d="' + s.id + '">Delete</button></td></tr>';
      }).join('') || '<tr><td colspan="6" class="vb-muted">No stations placed yet</td></tr>';
      var shops = r.shops.map(function (s) { return '<option value="' + esc(s.name) + '">' + esc(s.label) + ' (' + esc(s.name) + ')</option>'; }).join('');
      main.innerHTML = '<div class="mx-forms"><form class="vb-card mx-form" id="af"><div class="vb-card-title">Place a station where you stand</div>' +
        (r.admin ? '<select class="vb-select" name="shop">' + shops + '</select>' : '') +
        '<select class="vb-select" name="type"><option value="bay">Service bay (park the car here)</option><option value="parts">Parts counter</option><option value="stash">Shop stash</option></select>' +
        '<input class="vb-input" name="label" maxlength="60" placeholder="Label (optional)"><input class="vb-input" name="radius" type="number" step="0.5" min="0.8" max="9" placeholder="Radius in metres (bay 4.5, counter 1.8)">' +
        '<div class="vb-row"><button class="vb-btn vb-btn--primary vb-btn--sm" type="submit">Place here</button></div><div class="mx-msg" id="am">Bays: stand in the middle of the spot where the car is parked. The position is taken from you on the server.</div></form>' +
        (r.admin ? '<form class="vb-card mx-form" id="rf"><div class="vb-card-title">Reset a vehicle\'s condition</div><input class="vb-input" name="plate" placeholder="Plate" maxlength="12"><input class="vb-input" name="value" type="number" min="0" max="100" placeholder="Condition % (blank = 100)"><div class="vb-row"><button class="vb-btn vb-btn--sm" type="submit">Reset</button></div><div class="mx-msg" id="rm"></div></form>' : '') +
        '</div><div class="vb-section-title" style="margin-top:16px">Stations</div><div class="vb-table-wrap mx-scroll"><table class="vb-table"><thead><tr><th>#</th><th>Shop</th><th>Type</th><th>Label</th><th class="is-num">Radius</th><th></th></tr></thead><tbody>' + rows + '</tbody></table></div>' +
        '<div class="ga-toolbar" style="margin-top:14px"><button class="vb-btn" id="audit">Audit log</button></div><div id="aud"></div>';
      $('#af').onsubmit = function (e) {
        e.preventDefault();
        var fd = new FormData(this), d = { type: fd.get('type'), label: fd.get('label'), radius: num(fd.get('radius')) };
        if (r.admin) d.shop = fd.get('shop');
        if (!isFinite(d.radius)) delete d.radius;
        call('station_add', d).then(function (res) { if (res && res.ok) { VB.toast('success', 'Station', 'Placed'); viewAdmin(); } else { $('#am').className = 'mx-msg is-bad'; $('#am').textContent = errText(res); } });
      };
      var rf = $('#rf');
      if (rf) rf.onsubmit = function (e) {
        e.preventDefault();
        var fd = new FormData(this), d = { plate: fd.get('plate') }, v = fd.get('value'); if (v !== '') d.value = num(v);
        call('reset_vehicle', d).then(function (res) { var m = $('#rm'); if (res && res.ok) { m.className = 'mx-msg is-good'; m.textContent = 'Done'; } else { m.className = 'mx-msg is-bad'; m.textContent = errText(res); } });
      };
      main.querySelectorAll('[data-d]').forEach(function (b) { b.onclick = function () { VB.confirm('Delete station', 'Remove station #' + b.dataset.d + '?', 'Delete', true).then(function (y) { if (y) call('station_del', { id: Number(b.dataset.d) }).then(function (res) { if (res && res.ok) viewAdmin(); else toastErr(res); }); }); }; });
      main.querySelectorAll('[data-g]').forEach(function (b) { b.onclick = function () { call('station_goto', { id: Number(b.dataset.g) }).then(function (res) { if (res && res.ok) VB.toast('success', 'Teleported', ''); else toastErr(res); }); }; });
      $('#audit').onclick = function () {
        call('audit', {}).then(function (res) {
          if (!res || !res.ok) return toastErr(res);
          $('#aud').innerHTML = '<div class="vb-table-wrap mx-scroll" style="margin-top:10px"><table class="vb-table"><thead><tr><th>Time</th><th>Who</th><th>Shop</th><th>Action</th><th>Target</th><th>Detail</th></tr></thead><tbody>' + res.rows.map(function (a) {
            return '<tr><td>' + esc(VB.fmt.time(a.t)) + '</td><td>' + esc(a.actor) + '</td><td>' + esc(a.shop || '') + '</td><td>' + esc(a.action) + '</td><td class="mx-mono">' + esc(a.target || '') + '</td><td class="mx-mono">' + esc((a.detail || '').slice(0, 140)) + '</td></tr>';
          }).join('') + '</tbody></table></div>';
        });
      };
    });
  }

  // ------------------------------------------------------------------ home
  function viewHome() {
    var m = S.boot.me, pct = m.nextXp ? Math.max(0, Math.min(100, ((m.xp - m.levelXp) / (m.nextXp - m.levelXp)) * 100)) : 100;
    var tips = { bay: 'You are in a service bay. Open Vehicle to see the car, Service to build a quote.', parts: 'You are at the parts counter: buy and craft in the Parts tab.', field: 'Roadside mode: repairs only, needs your toolbox.', scan: 'Scanner mode: read-only diagnostics.', home: 'Stand in a service bay, at the parts counter, or next to a car with your toolbox.' };
    main.innerHTML = '<div class="vb-grid vb-grid--4">' +
      '<div class="vb-stat"><span class="vb-stat__label">Mechanic</span><span class="vb-stat__value">' + esc(m.name) + '</span><span class="vb-stat__sub">' + esc(m.shopLabel) + ' - ' + esc(m.grade) + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Level ' + m.level + '</span><span class="vb-stat__value is-accent">' + esc(m.title) + '</span><span class="vb-stat__sub">' + VB.fmt.num(m.xp) + ' XP' + (m.nextXp ? ' / ' + VB.fmt.num(m.nextXp) : '') + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Jobs done</span><span class="vb-stat__value">' + VB.fmt.num(m.jobs) + '</span><span class="vb-stat__sub">commission ' + money(m.earned) + '</span></div>' +
      '<div class="vb-stat"><span class="vb-stat__label">Shop rates</span><span class="vb-stat__value">x' + S.boot.shop.labour + '</span><span class="vb-stat__sub">' + S.boot.shop.commission + '% commission' + (S.boot.shop.balance !== null && S.boot.shop.balance !== undefined ? ' - account ' + money(S.boot.shop.balance) : '') + '</span></div></div>' +
      '<div class="vb-card" style="margin-top:14px"><div class="vb-card-title">' + (m.duty ? 'On duty' : 'Off duty') + '</div><div class="vb-muted">' + esc(tips[S.ctx] || tips.home) + '</div>' + (m.duty ? '' : '<div style="margin-top:6px" class="vb-badge vb-badge--warn">Paid work needs you on duty</div>') + '</div>' +
      '<div class="vb-section-title" style="margin-top:16px">What unlocks when</div><div class="vb-table-wrap"><table class="vb-table"><thead><tr><th>Level</th><th>Title</th><th>XP</th><th>Unlocks</th></tr></thead><tbody>' +
      S.boot.levels.map(function (l) {
        var u = []; S.boot.systems.forEach(function (s) { if (s.level === l.level) u.push(s.label + ' repairs'); });
        S.boot.tuning.forEach(function (t) { t.levels.forEach(function (x, i) { if (x === l.level) u.push(t.label + ' stage ' + (i + 1)); }); });
        S.boot.swaps.forEach(function (s) { if (s.level === l.level && s.price > 0) u.push(s.label); });
        if (S.boot.handling.level === l.level) u.push('Handling tune'); if (S.boot.cosmetics.level === l.level) u.push('Customisation');
        return '<tr' + (l.level === m.level ? ' style="background:rgba(63,166,255,.12)"' : '') + '><td>' + l.level + '</td><td>' + esc(l.title) + '</td><td class="is-num">' + VB.fmt.num(l.xp) + '</td><td>' + esc(u.join(', ') || '-') + '</td></tr>';
      }).join('') + '</tbody></table></div>';
  }

  // ------------------------------------------------------------------ shell
  function navItems() {
    var m = S.boot.me, items = [['home', 'Home'], ['vehicle', 'Vehicle']];
    if (S.ctx === 'bay' || S.ctx === 'field') items.push(['service', 'Service']);
    items.push(['orders', 'Orders']);
    if (S.ctx === 'parts') items.push(['parts', 'Parts counter']);
    if (m.boss) items.push(['shop', 'Shop']);
    if (m.boss || m.admin) items.push(['admin', 'Stations']);
    return items;
  }
  function renderNav() {
    nav.innerHTML = navItems().map(function (i) { return '<button class="vb-nav-item' + (S.tab === i[0] ? ' is-active' : '') + '" data-tab="' + i[0] + '">' + i[1] + '</button>'; }).join('');
    var m = S.boot.me, pct = m.nextXp ? Math.max(0, Math.min(100, ((m.xp - m.levelXp) / (m.nextXp - m.levelXp)) * 100)) : 100;
    $('#lvl').innerHTML = '<div>Level ' + m.level + ' - ' + esc(m.title) + '</div><div class="vb-progress"><div class="vb-progress__bar" style="width:' + pct + '%"></div></div>';
    $('#sub').textContent = ({ bay: 'Service bay', parts: 'Parts counter', field: 'Roadside', scan: 'Scanner', home: 'Service tablet' })[S.ctx] + ' - ' + m.shopLabel;
  }
  function goTab(t) {
    var ok = navItems().some(function (i) { return i[0] === t; });
    if (!ok) t = 'home';
    S.tab = t; renderNav();
    ({ home: viewHome, vehicle: viewVehicle, service: viewService, orders: viewOrders, parts: viewParts, shop: viewShop, admin: viewAdmin })[t]();
  }
  nav.addEventListener('click', function (e) { var b = e.target.closest('.vb-nav-item'); if (b) goTab(b.dataset.tab); });
  function closeUI() { app.hidden = true; VB.post('close', {}); }
  $('#btn-close').onclick = closeUI;
  VB.onEscape(closeUI);

  VB.onMessage('open', function (d) {
    S.ctx = d.ctx || 'home'; S.vehicle = d.vehicle || null; S.cart = []; S.cat = null; S.cosCat = null; S.veh = null; S.dyno = null; S.svc = 'repair'; S.tab = 'home'; S.order = null;
    app.hidden = false; $('#work').hidden = true;
    call('bootstrap').then(function (r) {
      if (!r || !r.ok) { app.hidden = true; VB.post('close', {}); VB.toast('error', 'Mechanic', errText(r)); return; }
      S.boot = r;
      loadPeople(function () { loadOrders(function () { loadVehicle(function () { goTab(S.ctx === 'parts' ? 'parts' : (S.ctx === 'bay' || S.ctx === 'field' ? 'vehicle' : 'home')); }); }); });
    });
  });
  VB.onMessage('close', function () { app.hidden = true; $('#work').hidden = true; });

  // the customer answered / the order changed
  VB.onMessage('order', function (o) {
    if (!o) return;
    if (o.error) VB.toast('error', 'Order', errText({ error: o.error }));
    if (S.order && S.order.id === o.id) {
      S.order = o.status === 'quote' || o.status === 'paid' ? o : null;
      if (o.status === 'paid') VB.toast('success', 'Order #' + o.id, 'The customer paid. You can start the work.');
      else if (o.status === 'declined') VB.toast('error', 'Order #' + o.id, 'The customer declined.');
      else if (o.status === 'expired') VB.toast('info', 'Order #' + o.id, 'The quote expired.');
      else if (o.status === 'cancelled') VB.toast('info', 'Order #' + o.id, 'Cancelled.');
    } else if (o.status === 'paid') { S.order = o; }
    if (!app.hidden && S.tab === 'orders') viewOrders();
    if (!app.hidden && S.tab === 'service') renderCart();
  });

  // while the progress bar runs the window steps aside
  VB.onMessage('working', function (on) { S.working = !!on; app.hidden = !!on; if (!on) $('#work').hidden = true; });
  VB.onMessage('progress', function (d) {
    $('#work').hidden = false; $('#work-t').textContent = d.label; $('#work-s').textContent = 'Step ' + d.idx + ' of ' + d.total;
    $('#work-b').style.width = Math.round(((d.idx - 1) / d.total) * 100) + '%';
  });
  VB.onMessage('lineDone', function (d) {
    $('#work-b').style.width = Math.round((d.idx / d.total) * 100) + '%';
    if (S.order && S.order.id === d.id) S.order.done = d.idx;
    if (S.veh && d.condition) S.veh.condition = d.condition;
  });
  VB.onMessage('progressStop', function () { $('#work').hidden = true; });
  VB.onMessage('completed', function (d) {
    $('#work').hidden = true; S.order = null; S.cart = []; S.cat = null;
    if (d.levelUp) VB.toast('success', 'Level up', 'You are now mechanic level ' + d.levelUp);
    if (S.boot) { S.boot.me.xp += d.xp || 0; S.boot.me.jobs += 1; S.boot.me.earned += d.commission || 0; }
    loadVehicle(function () { if (!app.hidden) goTab('vehicle'); });
  });
  VB.onMessage('dyno', function (r) { S.dyno = r; });
  VB.onMessage('craftDone', function () { if (!app.hidden && S.tab === 'parts') viewParts(); });
})();

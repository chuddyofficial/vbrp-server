(function () {
  var $ = function (id) { return document.getElementById(id); };
  var app = $('app'), main = $('main'), tabs = $('tabs'), toastEl = $('toast');
  var S = { data: null, cart: {}, method: 'bank', tip: true, tab: 'menu', timer: null };
  var toastT = null;

  function post(name, body) {
    return fetch('https://vbrp-restaurant/' + name, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {})
    }).then(function (r) { return r.json(); }).catch(function () { return { ok: false }; });
  }
  function call(name, args) { return post('call', { name: name, args: args || {} }); }
  function h(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }
  function money(n) { return '$' + Math.floor(n || 0).toLocaleString('en-US'); }
  function toast(msg, good) {
    if (!msg) return;
    toastEl.textContent = msg;
    toastEl.className = 'toast ' + (good ? 'good' : 'bad');
    clearTimeout(toastT);
    toastT = setTimeout(function () { toastEl.className = 'toast hidden'; }, 3200);
  }
  function close() { clearInterval(S.timer); app.classList.add('hidden'); post('close'); }

  /* ---------------- ORDER ---------------- */
  function cartTotals() {
    var t = 0, n = 0;
    S.data.dishes.forEach(function (d) { var q = S.cart[d.item] || 0; t += q * d.price; n += q; });
    return { total: t, count: n };
  }
  function renderOrder() {
    var d = S.data;
    main.textContent = '';
    var grid = h('div', 'grid');
    d.dishes.forEach(function (dish) {
      var q = S.cart[dish.item] || 0;
      var c = h('div', 'dish' + (q > 0 ? ' sel' : ''));
      var im = h('div', 'im');
      var img = document.createElement('img');
      img.src = 'nui://qb-inventory/html/images/' + dish.image;
      img.onerror = function () { img.remove(); im.textContent = dish.label.charAt(0); };
      im.appendChild(img);
      c.appendChild(im);
      c.appendChild(h('div', 'nm', dish.label));
      c.appendChild(h('div', 'pr', money(dish.price)));
      var qty = h('div', 'qty');
      var minus = h('button', '', '-'), plus = h('button', '', '+'), val = h('span', '', String(q));
      minus.onclick = function () { S.cart[dish.item] = Math.max(0, (S.cart[dish.item] || 0) - 1); renderOrder(); };
      plus.onclick = function () {
        var cur = S.cart[dish.item] || 0, tot = cartTotals().count;
        if (cur >= d.maxPerDish || tot >= d.maxItems) return toast('Order limit reached');
        S.cart[dish.item] = cur + 1; renderOrder();
      };
      qty.appendChild(minus); qty.appendChild(val); qty.appendChild(plus);
      c.appendChild(qty);
      grid.appendChild(c);
    });
    if (!d.dishes.length) grid.appendChild(h('div', 'empty', 'The menu is empty right now.'));
    main.appendChild(grid);

    var cart = h('div', 'cart');
    cart.appendChild(h('h2', '', 'Your order'));
    var lines = h('div', 'lines');
    var tot = cartTotals();
    if (!tot.count) lines.appendChild(h('div', 'empty', 'Pick something delicious'));
    d.dishes.forEach(function (dish) {
      var q = S.cart[dish.item] || 0;
      if (!q) return;
      var l = h('div', 'line');
      l.appendChild(h('span', '', q + 'x ' + dish.label));
      l.appendChild(h('span', '', money(q * dish.price)));
      lines.appendChild(l);
    });
    cart.appendChild(lines);
    var seg = h('div', 'seg');
    ['bank', 'cash'].forEach(function (m) {
      var s = h('div', S.method === m ? 'on' : '', m === 'bank' ? 'Card' : 'Cash');
      s.appendChild(h('small', '', money(d[m])));
      s.onclick = function () { S.method = m; renderOrder(); };
      seg.appendChild(s);
    });
    cart.appendChild(seg);
    var chk = h('div', 'chk' + (S.tip ? ' on' : ''));
    chk.appendChild(h('i', '', S.tip ? 'x' : ''));
    chk.appendChild(h('span', '', 'Tip by satisfaction (up to ' + d.tipPct + '%)'));
    chk.onclick = function () { S.tip = !S.tip; renderOrder(); };
    cart.appendChild(chk);
    if (!d.open) cart.appendChild(h('div', 'closed', 'No staff on duty at the moment'));
    var tt = h('div', 'total'); tt.appendChild(h('span', '', 'Total')); tt.appendChild(h('b', '', money(tot.total)));
    cart.appendChild(tt);
    var go = h('button', 'btn', 'Place order');
    go.disabled = !tot.count;
    go.onclick = function () {
      go.disabled = true;
      call('order', { cart: S.cart, method: S.method, tip: S.tip }).then(function (r) {
        if (r && r.ok) { toast(r.msg, true); setTimeout(close, 1400); } else { toast((r && r.msg) || 'Order failed'); go.disabled = false; }
      });
    };
    cart.appendChild(go);
    main.appendChild(cart);
  }

  /* ---------------- KITCHEN ---------------- */
  function fmtAge(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2); }
  function renderKitchen() {
    var d = S.data;
    main.textContent = '';
    var cols = h('div', 'cols');
    [['new', 'NEW'], ['cooking', 'COOKING'], ['ready', 'ON THE PASS']].forEach(function (c) {
      var col = h('div', 'col ' + c[0]);
      var list = d.tickets.filter(function (t) { return t.status === c[0]; });
      var head = h('h3', '', c[1]); head.appendChild(h('em', '', String(list.length)));
      col.appendChild(head);
      var body = h('div', 'tk-list');
      list.forEach(function (t) {
        var mine = t.cookCid && t.cookCid === d.me;
        var k = h('div', 'tk' + (mine ? ' mine' : ''));
        var top = h('div', 'top');
        top.appendChild(h('span', '', '#' + t.id + '  ' + (t.customer || 'Guest')));
        var age = (t.age || 0) + Math.floor((Date.now() - d.stamp) / 1000);
        var a = h('span', 'age' + (age > 600 ? ' late' : age > 300 ? ' mid' : ''), fmtAge(age));
        a.dataset.base = t.age || 0;
        top.appendChild(a);
        k.appendChild(top);
        t.items.forEach(function (it) {
          var r = h('div', 'it'); r.appendChild(h('span', '', it.label)); r.appendChild(h('b', '', 'x' + it.qty)); k.appendChild(r);
        });
        k.appendChild(h('div', 'meta', money(t.total) + (t.cook ? '  -  ' + t.cook : '')));
        var acts = h('div', 'acts');
        function act(label, cls, action) {
          var b = h('button', 'btn ' + cls, label);
          b.onclick = function () {
            b.disabled = true;
            call('ticket', { id: t.id, action: action }).then(function (r) {
              if (!r || !r.ok) toast((r && r.msg) || 'Failed');
              refreshKitchen();
            });
          };
          acts.appendChild(b);
        }
        if (t.status === 'new') { act('Start cooking', 'cy', 'cook'); act('Cancel', 'bad', 'cancel'); }
        if (t.status === 'cooking') { act('Bump to pass', '', 'ready'); act('Cancel', 'bad', 'cancel'); }
        if (t.status === 'ready') { act('Cancel', 'bad', 'cancel'); }
        k.appendChild(acts);
        body.appendChild(k);
      });
      if (!list.length) body.appendChild(h('div', 'empty', 'Nothing here'));
      col.appendChild(body);
      cols.appendChild(col);
    });
    main.appendChild(cols);
  }
  function refreshKitchen() {
    call('kitchen').then(function (r) { if (r && r.ok) { r.stamp = Date.now(); S.data = r; renderKitchen(); } });
  }

  /* ---------------- MANAGER ---------------- */
  function renderManage() {
    var d = S.data;
    tabs.textContent = '';
    [['menu', 'Menu'], ['staff', 'Staff'], ['sales', 'Sales']].forEach(function (t) {
      var b = h('div', 'tab' + (S.tab === t[0] ? ' on' : ''), t[1]);
      b.onclick = function () { S.tab = t[0]; renderManage(); };
      tabs.appendChild(b);
    });
    main.textContent = '';
    var mg = h('div', 'mg');
    if (S.tab === 'menu') {
      d.dishes.forEach(function (dish) {
        var row = h('div', 'row');
        var sw = h('div', 'sw' + (dish.enabled ? ' on' : ''));
        var g = h('div', 'g', dish.label);
        g.appendChild(h('div', 's', 'allowed ' + money(dish.min) + ' - ' + money(dish.max)));
        var inp = document.createElement('input'); inp.type = 'number'; inp.value = dish.price; inp.min = dish.min; inp.max = dish.max;
        var save = h('button', 'btn cy', 'Save');
        sw.onclick = function () { dish.enabled = !dish.enabled; sw.classList.toggle('on', dish.enabled); };
        save.onclick = function () {
          call('setDish', { item: dish.item, enabled: dish.enabled, price: Number(inp.value) }).then(function (r) {
            toast(r && r.ok ? 'Saved' : ((r && r.msg) || 'Failed'), r && r.ok);
          });
        };
        row.appendChild(sw); row.appendChild(g); row.appendChild(inp); row.appendChild(save);
        mg.appendChild(row);
      });
    } else if (S.tab === 'staff') {
      mg.appendChild(h('div', 'sub', 'Hire (player server id)'));
      var hire = h('div', 'hire');
      var idIn = document.createElement('input'); idIn.type = 'number'; idIn.placeholder = 'Server ID';
      var gsel = document.createElement('select');
      d.grades.forEach(function (g) {
        var o = document.createElement('option'); o.value = g.level; o.textContent = g.name + ' (' + money(g.pay) + '/pay)' + (g.boss ? ' - boss' : ''); gsel.appendChild(o);
      });
      var hb = h('button', 'btn', 'Hire');
      hb.onclick = function () {
        call('hire', { target: Number(idIn.value), grade: Number(gsel.value) }).then(function (r) { toast(r && r.msg, r && r.ok); reloadManage(); });
      };
      hire.appendChild(idIn); hire.appendChild(gsel); hire.appendChild(hb);
      mg.appendChild(hire);
      mg.appendChild(h('div', 'sub', 'Employees online'));
      d.staff.forEach(function (p) {
        var row = h('div', 'row');
        var g = h('div', 'g', p.name); g.appendChild(h('div', 's', p.gradeName + (p.duty ? ' - on duty' : ' - off duty')));
        row.appendChild(g);
        if (!p.boss) {
          var sel = document.createElement('select');
          d.grades.forEach(function (gr) {
            var o = document.createElement('option'); o.value = gr.level; o.textContent = gr.name; if (gr.level === p.grade) o.selected = true; sel.appendChild(o);
          });
          var set = h('button', 'btn cy', 'Set grade'), fire = h('button', 'btn bad', 'Fire');
          set.onclick = function () { call('setGrade', { cid: p.cid, grade: Number(sel.value) }).then(function (r) { toast(r && r.msg, r && r.ok); reloadManage(); }); };
          fire.onclick = function () { call('fire', { cid: p.cid }).then(function (r) { toast(r && r.msg, r && r.ok); reloadManage(); }); };
          row.appendChild(sel); row.appendChild(set); row.appendChild(fire);
        } else row.appendChild(h('div', 's', 'Manager'));
        mg.appendChild(row);
      });
      mg.appendChild(h('div', 'sub', 'Pay grades'));
      d.grades.forEach(function (g) {
        var row = h('div', 'row'); row.appendChild(h('div', 'g', g.name)); row.appendChild(h('div', 's', money(g.pay) + ' per pay cycle' + (g.boss ? ' - boss' : '')));
        mg.appendChild(row);
      });
    } else {
      var st = h('div', 'stats');
      [['Orders today', String(d.sales.orders)], ['Revenue today', money(d.sales.revenue)], ['Tips today', money(d.sales.tips)],
       ['Avg satisfaction', d.sales.sat + '%']].forEach(function (s) {
        var c = h('div', 'stat'); c.appendChild(h('small', '', s[0])); c.appendChild(h('b', '', s[1])); st.appendChild(c);
      });
      mg.appendChild(st);
      var st2 = h('div', 'stats');
      [['Avg serve time', fmtAge(d.sales.speed)], ['Business balance', money(d.balance)], ['Account', d.balanceMode === 'ledger' ? 'Company ledger' : 'Local balance']].forEach(function (s) {
        var c = h('div', 'stat'); c.appendChild(h('small', '', s[0])); c.appendChild(h('b', '', s[1])); st2.appendChild(c);
      });
      mg.appendChild(st2);
      if (d.balanceMode === 'local') {
        var w = h('div', 'hire');
        var amt = document.createElement('input'); amt.type = 'number'; amt.placeholder = 'Amount';
        var wb = h('button', 'btn', 'Withdraw to bank');
        wb.onclick = function () { call('withdraw', { amount: Number(amt.value) }).then(function (r) { toast(r && r.msg, r && r.ok); reloadManage(); }); };
        w.appendChild(amt); w.appendChild(wb); mg.appendChild(w);
      }
      mg.appendChild(h('div', 'sub', 'Last days'));
      d.sales.week.forEach(function (w) {
        var row = h('div', 'row'); row.appendChild(h('div', 'g', w.day)); row.appendChild(h('div', 's', w.n + ' orders')); row.appendChild(h('b', '', money(w.rev)));
        mg.appendChild(row);
      });
      if (!d.sales.week.length) mg.appendChild(h('div', 'empty', 'No sales yet'));
    }
    main.appendChild(mg);
  }
  function reloadManage() {
    var y = main.firstChild ? main.firstChild.scrollTop : 0;
    call('manage').then(function (r) { if (r && r.ok) { S.data = r; renderManage(); if (main.firstChild) main.firstChild.scrollTop = y; } });
  }

  /* ---------------- OPEN ---------------- */
  function open(data) {
    clearInterval(S.timer);
    S.data = data; data.stamp = Date.now();
    tabs.textContent = '';
    $('title').textContent = data.restaurant || 'Restaurant';
    $('eyebrow').textContent = data.mode === 'order' ? 'MENU' : data.mode === 'kitchen' ? 'KITCHEN ORDERS' : 'MANAGER';
    app.classList.remove('hidden');
    if (data.mode === 'order') { S.cart = {}; renderOrder(); }
    else if (data.mode === 'kitchen') {
      renderKitchen();
      S.timer = setInterval(function () {
        var els = document.querySelectorAll('.age');
        for (var i = 0; i < els.length; i++) {
          var age = Number(els[i].dataset.base) + Math.floor((Date.now() - S.data.stamp) / 1000);
          els[i].textContent = fmtAge(age);
          els[i].className = 'age' + (age > 600 ? ' late' : age > 300 ? ' mid' : '');
        }
      }, 1000);
    } else { S.tab = 'menu'; renderManage(); }
  }

  window.addEventListener('message', function (e) {
    var m = e.data || {};
    if (m.action === 'open') open(m.data);
    else if (m.action === 'update' && S.data && S.data.mode === 'kitchen') { m.data.stamp = Date.now(); S.data = m.data; renderKitchen(); }
    else if (m.action === 'close') { clearInterval(S.timer); app.classList.add('hidden'); }
  });
  $('closeBtn').onclick = close;
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') close(); });
})();

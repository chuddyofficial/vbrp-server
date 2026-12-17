(function () {
  var $ = function (id) { return document.getElementById(id); };
  var shop = null, cart = {}, picks = {}, cat = 'all', account = 'cash', busy = false;

  function money(n) { return '$' + Math.floor(n).toLocaleString('en-US'); }
  function img(p) { return 'nui://qb-inventory/html/images/' + p.image; }
  function find(item) { for (var i = 0; i < shop.products.length; i++) if (shop.products[i].item === item) return shop.products[i]; return null; }
  function el(tag, cls, txt) { var e = document.createElement(tag); if (cls) e.className = cls; if (txt !== undefined) e.textContent = txt; return e; }

  function total() {
    var t = 0;
    Object.keys(cart).forEach(function (k) { var p = find(k); if (p) t += p.price * cart[k]; });
    return t;
  }

  function renderChips() {
    var box = $('chips'); box.textContent = '';
    var cats = [{ id: 'all', label: 'All' }], seen = {};
    shop.products.forEach(function (p) { if (!seen[p.cat]) { seen[p.cat] = 1; cats.push({ id: p.cat, label: p.catLabel }); } });
    cats.forEach(function (c) {
      var b = el('button', 'chip' + (cat === c.id ? ' on' : ''), c.label);
      b.onclick = function () { cat = c.id; renderChips(); renderGrid(); };
      box.appendChild(b);
    });
  }

  function qtyBox(val, onMinus, onPlus) {
    var q = el('div', 'qty');
    var m = el('button', '', '-'), s = el('span', '', String(val)), p = el('button', '', '+');
    m.onclick = onMinus; p.onclick = onPlus;
    q.appendChild(m); q.appendChild(s); q.appendChild(p);
    return { box: q, span: s };
  }

  function renderGrid() {
    var g = $('grid'); g.textContent = '';
    var term = $('search').value.trim().toLowerCase();
    shop.products.forEach(function (p) {
      if (cat !== 'all' && p.cat !== cat) return;
      if (term && p.label.toLowerCase().indexOf(term) < 0) return;
      var left = p.stock - (cart[p.item] || 0);
      var c = el('div', 'card' + (p.stock <= 0 ? ' out' : ''));
      var im = el('img'); im.src = img(p); c.appendChild(im);
      c.appendChild(el('div', 'nm', p.label));
      c.appendChild(el('div', 'pr', money(p.price)));
      var st = el('div', 'st' + (p.stock <= 0 ? ' none' : (p.stock <= Math.ceil(p.max * 0.2) ? ' low' : '')), p.stock <= 0 ? 'Sold out' : (p.stock + ' in stock'));
      c.appendChild(st);
      var n = picks[p.item] || 1;
      var qb = qtyBox(n,
        function () { picks[p.item] = Math.max(1, (picks[p.item] || 1) - 1); qb.span.textContent = picks[p.item]; },
        function () { picks[p.item] = Math.min(shop.maxPer, Math.max(1, left), (picks[p.item] || 1) + 1); qb.span.textContent = picks[p.item]; });
      c.appendChild(qb.box);
      var add = el('button', 'add', 'Add to basket');
      add.disabled = left <= 0;
      add.onclick = function () {
        var want = picks[p.item] || 1;
        var cur = cart[p.item] || 0;
        var nv = Math.min(cur + want, p.stock, shop.maxPer);
        if (nv > 0) cart[p.item] = nv;
        picks[p.item] = 1;
        renderGrid(); renderCart();
      };
      c.appendChild(add);
      g.appendChild(c);
    });
  }

  function renderCart() {
    var box = $('cart'); box.textContent = '';
    var keys = Object.keys(cart);
    if (!keys.length) box.appendChild(el('div', 'empty', 'Your basket is empty'));
    keys.forEach(function (k) {
      var p = find(k); if (!p) return;
      var l = el('div', 'line');
      var im = el('img'); im.src = img(p); l.appendChild(im);
      var li = el('div', 'li');
      li.appendChild(el('div', 'ln', p.label));
      li.appendChild(el('div', 'lp', money(p.price) + ' each'));
      l.appendChild(li);
      var qb = qtyBox(cart[k],
        function () { cart[k]--; if (cart[k] <= 0) delete cart[k]; renderGrid(); renderCart(); },
        function () { if (cart[k] < Math.min(p.stock, shop.maxPer)) cart[k]++; renderGrid(); renderCart(); });
      l.appendChild(qb.box);
      l.appendChild(el('div', 'sum', money(p.price * cart[k])));
      box.appendChild(l);
    });
    var t = total();
    $('total').textContent = money(t);
    var have = account === 'cash' ? shop.cash : shop.bank;
    $('payBtn').disabled = busy || t <= 0 || t > have;
    $('payBtn').textContent = t > have && t > 0 ? 'Not enough ' + account : 'Pay ' + money(t);
    $('cashAmt').textContent = money(shop.cash);
    $('bankAmt').textContent = money(shop.bank);
  }

  function setMsg(t, ok) { var m = $('msg'); m.textContent = t || ''; m.className = 'msg' + (ok ? ' ok' : ''); }

  function post(name, data) {
    fetch('https://' + GetParentResourceName() + '/' + name, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {})
    }).catch(function () {});
  }

  function sync() {
    // drop cart lines that no longer fit new stock
    Object.keys(cart).forEach(function (k) {
      var p = find(k);
      if (!p || p.stock <= 0) delete cart[k]; else cart[k] = Math.min(cart[k], p.stock);
    });
  }

  function openShop(s) {
    shop = s; cart = {}; picks = {}; cat = 'all'; busy = false;
    $('shopName').textContent = s.label;
    $('shopType').textContent = s.typeLabel;
    $('search').value = '';
    setMsg('');
    $('app').classList.remove('hidden');
    renderChips(); renderGrid(); renderCart();
  }

  function close() { $('app').classList.add('hidden'); shop = null; }

  $('closeBtn').onclick = function () { post('close'); };
  $('search').oninput = function () { if (shop) renderGrid(); };
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && shop) post('close'); });
  $('clearBtn').onclick = function () { cart = {}; renderGrid(); renderCart(); setMsg(''); };
  $('acct').onclick = function (e) {
    var b = e.target.closest('button'); if (!b) return;
    account = b.getAttribute('data-a');
    Array.prototype.forEach.call($('acct').children, function (x) { x.classList.toggle('on', x === b); });
    renderCart();
  };
  $('payBtn').onclick = function () {
    if (!shop || busy) return;
    var lines = Object.keys(cart).map(function (k) { return { item: k, qty: cart[k] }; });
    if (!lines.length) return;
    busy = true; renderCart(); setMsg('Processing...', true);
    post('buy', { cart: lines, account: account });
    setTimeout(function () { if (busy) { busy = false; if (shop) renderCart(); } }, 4000);
  };

  window.addEventListener('message', function (e) {
    var d = e.data || {};
    if (d.action === 'open') openShop(d.shop);
    else if (d.action === 'close') close();
    else if (d.action === 'refresh' && shop) {
      shop = d.shop; busy = false;
      if (d.success) cart = {};
      sync();
      setMsg(d.msg, d.success);
      renderGrid(); renderCart();
    }
  });
})();

// qb-blackmarket custom shop UI.
// Single script, styles injected inline at runtime - no separate CSS file,
// no external fonts/CDN, no dependency on pre-existing element ids beyond #root.

(function () {
    'use strict';

    window.onerror = function (msg, src, line) {
        var root = document.getElementById('root');
        if (root) {
            root.innerHTML =
                '<div style="position:fixed;inset:0;background:#2a0000;color:#fff;font:14px monospace;' +
                'padding:20px;white-space:pre-wrap;z-index:999999;">qb-blackmarket UI error:\n' +
                msg + '\n' + src + ':' + line + '</div>';
        }
        return false;
    };

    var isNui = typeof GetParentResourceName === 'function';
    var resourceName = isNui ? GetParentResourceName() : 'qb-blackmarket';

    var css = ''
        + 'html,body{margin:0;padding:0;width:100%;height:100%;background:transparent;'
        + 'font-family:-apple-system,Segoe UI,Roboto,Arial,sans-serif;color:#f2ede9;}'
        + '#root{position:fixed;inset:0;display:none;align-items:center;justify-content:center;z-index:1000;}'
        + '#root.bm-open{display:flex;}'
        + '.bm-shop{width:900px;max-width:94vw;height:620px;max-height:88vh;background:#1c1414;'
        + 'border:1px solid #2e2222;border-radius:14px;box-shadow:0 30px 70px rgba(0,0,0,.6);'
        + 'display:flex;flex-direction:column;overflow:hidden;}'
        + '.bm-header{display:flex;align-items:center;gap:14px;padding:16px 22px;border-bottom:1px solid #2e2222;flex-shrink:0;}'
        + '.bm-header-title{display:flex;align-items:center;gap:10px;font-size:16px;font-weight:700;color:#f2ede9;}'
        + '.bm-header-icon{width:20px;height:20px;color:#e8425b;}'
        + '.bm-search-wrap{flex:1;position:relative;max-width:340px;margin-left:20px;}'
        + '.bm-search{width:100%;background:#251c1c;border:1px solid #3a2b2b;color:#f2ede9;border-radius:8px;'
        + 'padding:9px 12px 9px 34px;font-size:13px;outline:none;box-sizing:border-box;}'
        + '.bm-search-icon{position:absolute;left:11px;top:50%;transform:translateY(-50%);color:#8a7373;font-size:13px;}'
        + '.bm-cart{margin-left:auto;width:38px;height:38px;border-radius:8px;background:#251c1c;'
        + 'border:1px solid #3a2b2b;display:flex;align-items:center;justify-content:center;cursor:pointer;color:#f2ede9;font-size:15px;position:relative;}'
        + '.bm-cart:hover{border-color:#e8425b;}'
        + '.bm-cart-badge{position:absolute;top:-6px;right:-6px;background:#e8425b;color:#fff;font-size:10px;'
        + 'font-weight:700;border-radius:10px;min-width:18px;height:18px;display:flex;align-items:center;justify-content:center;padding:0 4px;}'
        + '.bm-close{width:32px;height:32px;border-radius:8px;background:#251c1c;border:1px solid #3a2b2b;'
        + 'color:#f2ede9;cursor:pointer;font-size:14px;}'
        + '.bm-close:hover{background:#e8425b;border-color:#e8425b;}'
        + '.bm-titlebar{padding:18px 22px 0 22px;flex-shrink:0;}'
        + '.bm-titlebar h1{font-size:22px;margin:0 0 4px 0;color:#f2ede9;}'
        + '.bm-titlebar .bm-cash{font-size:13px;color:#e8425b;font-weight:700;}'
        + '.bm-tabs{display:flex;gap:22px;padding:14px 22px 0 22px;border-bottom:1px solid #2e2222;flex-shrink:0;}'
        + '.bm-tab{background:none;border:none;color:#8a7373;font-size:13px;font-weight:600;padding:0 0 12px 0;'
        + 'cursor:pointer;border-bottom:2px solid transparent;}'
        + '.bm-tab.on{color:#f2ede9;border-bottom-color:#e8425b;}'
        + '.bm-content{flex:1;overflow-y:auto;padding:18px 22px;}'
        + '.bm-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:14px;}'
        + '.bm-card{background:#251c1c;border:1px solid #3a2b2b;border-radius:10px;padding:12px;display:flex;flex-direction:column;gap:8px;}'
        + '.bm-card-img{width:100%;height:64px;display:flex;align-items:center;justify-content:center;}'
        + '.bm-card-img img{max-width:80%;max-height:100%;object-fit:contain;}'
        + '.bm-card-name{font-size:13px;font-weight:700;color:#f2ede9;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;}'
        + '.bm-card-price{font-size:12px;color:#a89393;}'
        + '.bm-card-stock{font-size:11px;color:#6e5f5f;}'
        + '.bm-card-stock.low{color:#e8425b;}'
        + '.bm-card-btn{margin-top:2px;border:none;border-radius:6px;padding:8px;font-size:12px;font-weight:700;cursor:pointer;'
        + 'background:#e8425b;color:#fff;}'
        + '.bm-card-btn:hover{background:#d12f47;}'
        + '.bm-card-btn:disabled{background:#3a2b2b;color:#6e5f5f;cursor:not-allowed;}'
        + '.bm-empty{text-align:center;color:#6e5f5f;padding:60px 0;font-size:13px;}'
        + '.bm-modal-bg{position:fixed;inset:0;background:rgba(0,0,0,.6);display:flex;align-items:center;'
        + 'justify-content:center;z-index:2000;border-radius:14px;}'
        + '.bm-modal{background:#1c1414;border:1px solid #3a2b2b;border-radius:12px;padding:22px;width:300px;}'
        + '.bm-modal h2{font-size:15px;color:#f2ede9;margin:0 0 6px 0;}'
        + '.bm-modal p{font-size:12px;color:#a89393;margin:0 0 16px 0;line-height:1.4;}'
        + '.bm-qtyrow{display:flex;align-items:center;gap:8px;margin-bottom:16px;}'
        + '.bm-qtyrow button{width:32px;height:32px;background:#251c1c;border:1px solid #3a2b2b;color:#f2ede9;'
        + 'border-radius:8px;cursor:pointer;font-size:16px;}'
        + '.bm-qtyrow input{flex:1;text-align:center;background:#251c1c;border:1px solid #3a2b2b;color:#f2ede9;'
        + 'border-radius:8px;padding:7px;font-family:inherit;box-sizing:border-box;}'
        + '.bm-modalbtns{display:flex;gap:8px;}'
        + '.bm-modalbtns button{flex:1;padding:11px;border-radius:8px;border:1px solid #3a2b2b;background:#251c1c;'
        + 'color:#f2ede9;cursor:pointer;font-family:inherit;font-size:13px;}'
        + '.bm-buybtn{background:#e8425b!important;border-color:#e8425b!important;color:#fff!important;font-weight:700;}'
        + '.bm-buybtn:disabled{opacity:.4;cursor:not-allowed;background:#3a2b2b!important;border-color:#3a2b2b!important;color:#6e5f5f!important;}'
        + '.bm-toast{position:fixed;bottom:28px;left:50%;transform:translateX(-50%);background:#251c1c;'
        + 'border:1px solid #e8425b;color:#f2ede9;padding:10px 20px;border-radius:20px;font-size:13px;z-index:3000;}'
        + '.bm-toast.ok{border-color:#3ecf6e;}'
        + '#root ::-webkit-scrollbar{width:7px;}'
        + '#root ::-webkit-scrollbar-thumb{background:#3a2b2b;border-radius:4px;}';

    var styleTag = document.createElement('style');
    styleTag.textContent = css;
    document.head.appendChild(styleTag);

    var state = {
        header: 'Black Market',
        imageResource: 'qb-inventory',
        imagePath: 'html/images/',
        items: [],
        cash: 0,
        category: 'All',
        search: '',
        modalItem: null,
        modalQty: 1,
    };

    function post(endpoint, data) {
        if (!isNui) { console.log('[mock]', endpoint, data); return; }
        fetch('https://' + resourceName + '/' + endpoint, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        }).catch(function () {});
    }

    function money(n) { return '$' + Math.round(n).toLocaleString('en-US'); }

    function imageUrl(item) {
        if (!item.image) return '';
        return 'nui://' + state.imageResource + '/' + state.imagePath + item.image;
    }

    function esc(s) {
        return String(s).replace(/[&<>"']/g, function (c) {
            return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
        });
    }

    function categories() {
        var set = {};
        state.items.forEach(function (i) { set[i.category] = true; });
        return ['All'].concat(Object.keys(set).sort());
    }

    function filteredItems() {
        var items = state.items;
        if (state.category !== 'All') items = items.filter(function (i) { return i.category === state.category; });
        if (state.search.trim()) {
            var q = state.search.trim().toLowerCase();
            items = items.filter(function (i) { return i.label.toLowerCase().indexOf(q) !== -1; });
        }
        return items.slice().sort(function (a, b) { return a.label.localeCompare(b.label); });
    }

    function render() {
        var root = document.getElementById('root');
        if (!root) return;

        var cats = categories();
        var items = filteredItems();

        var html = '<div class="bm-shop">';

        html += '<div class="bm-header">'
            + '<div class="bm-header-title">&#9670; ' + esc(state.header) + '</div>'
            + '<div class="bm-search-wrap"><span class="bm-search-icon">&#128269;</span>'
            + '<input class="bm-search" id="bmSearch" placeholder="Search..." value="' + esc(state.search) + '" /></div>'
            + '<div style="margin-left:auto;display:flex;align-items:center;gap:8px;">'
            + '<div class="bm-cash">' + money(state.cash) + '</div>'
            + '<button class="bm-close" id="bmClose">&#10005;</button>'
            + '</div></div>';

        html += '<div class="bm-titlebar"><h1>' + esc(state.header) + '</h1></div>';

        html += '<div class="bm-tabs">';
        cats.forEach(function (c) {
            html += '<button class="bm-tab' + (c === state.category ? ' on' : '') + '" data-cat="' + esc(c) + '">' + esc(c) + '</button>';
        });
        html += '</div>';

        html += '<div class="bm-content">';
        if (items.length === 0) {
            html += '<div class="bm-empty">No items found.</div>';
        } else {
            html += '<div class="bm-grid">';
            items.forEach(function (item) {
                var off = item.stock === 0;
                html += '<div class="bm-card">'
                    + '<div class="bm-card-img"><img src="' + imageUrl(item) + '" onerror="this.style.display=\'none\'" /></div>'
                    + '<div class="bm-card-name">' + esc(item.label) + '</div>'
                    + '<div class="bm-card-price">Price: ' + money(item.price) + '</div>'
                    + '<div class="bm-card-stock' + (item.stock !== -1 && item.stock <= 3 && item.stock > 0 ? ' low' : '') + '">Stock: ' + (item.stock === -1 ? '∞' : item.stock) + '</div>'
                    + '<button class="bm-card-btn" data-item="' + esc(item.name) + '"' + (off ? ' disabled' : '') + '>' + (off ? 'Out of Stock' : 'Add to Cart') + '</button>'
                    + '</div>';
            });
            html += '</div>';
        }
        html += '</div>';

        html += '</div>'; // .bm-shop

        if (state.modalItem) {
            var item = state.modalItem;
            var maxQty = item.stock === -1 ? 20 : Math.max(item.stock, 0);
            var total = item.price * state.modalQty;
            var canAfford = state.cash >= total;
            var outOfStock = item.stock === 0;

            html += '<div class="bm-modal-bg" id="bmModalBg"><div class="bm-modal">'
                + '<h2>' + esc(item.label) + '</h2>'
                + '<p>' + esc(item.description || 'No further intel available.') + '</p>'
                + '<div class="bm-qtyrow"><button id="bmQtyMinus">-</button>'
                + '<input id="bmQtyInput" type="number" min="1" max="' + maxQty + '" value="' + state.modalQty + '" />'
                + '<button id="bmQtyPlus">+</button></div>'
                + '<div class="bm-modalbtns"><button id="bmCancel">Cancel</button>'
                + '<button id="bmBuy" class="bm-buybtn"' + (outOfStock || !canAfford ? ' disabled' : '') + '>'
                + (outOfStock ? 'Out of stock' : (canAfford ? 'Buy ' + money(total) : 'Not enough cash')) + '</button></div>'
                + '</div></div>';
        }

        root.innerHTML = html;
        bind();
    }

    function bind() {
        var q = function (id) { return document.getElementById(id); };

        if (q('bmClose')) q('bmClose').addEventListener('click', closeShop);

        if (q('bmSearch')) {
            q('bmSearch').addEventListener('input', function (e) {
                var caret = e.target.selectionStart;
                state.search = e.target.value;
                render();
                var el = q('bmSearch');
                if (el) { el.focus(); el.selectionStart = el.selectionEnd = caret; }
            });
        }

        document.querySelectorAll('.bm-tab').forEach(function (btn) {
            btn.addEventListener('click', function () {
                state.category = btn.getAttribute('data-cat');
                render();
            });
        });

        document.querySelectorAll('.bm-card-btn').forEach(function (btn) {
            btn.addEventListener('click', function () {
                if (btn.disabled) return;
                var item = state.items.find(function (i) { return i.name === btn.getAttribute('data-item'); });
                if (!item) return;
                state.modalItem = item;
                state.modalQty = 1;
                render();
            });
        });

        if (q('bmQtyMinus')) q('bmQtyMinus').addEventListener('click', function () { adjustQty(-1); });
        if (q('bmQtyPlus')) q('bmQtyPlus').addEventListener('click', function () { adjustQty(1); });
        if (q('bmQtyInput')) q('bmQtyInput').addEventListener('change', function (e) {
            var max = state.modalItem.stock === -1 ? 20 : Math.max(state.modalItem.stock, 1);
            state.modalQty = Math.min(Math.max(parseInt(e.target.value, 10) || 1, 1), max);
            render();
        });

        if (q('bmCancel')) q('bmCancel').addEventListener('click', function () { state.modalItem = null; render(); });

        if (q('bmModalBg')) q('bmModalBg').addEventListener('click', function (e) {
            if (e.target.id === 'bmModalBg') { state.modalItem = null; render(); }
        });

        if (q('bmBuy')) q('bmBuy').addEventListener('click', function () {
            if (q('bmBuy').disabled) return;
            post('buyItem', { item: state.modalItem.name, quantity: state.modalQty });
        });
    }

    function adjustQty(delta) {
        var max = state.modalItem.stock === -1 ? 20 : Math.max(state.modalItem.stock, 1);
        state.modalQty = Math.min(Math.max(state.modalQty + delta, 1), max);
        render();
    }

    function toast(message, ok) {
        var old = document.querySelector('.bm-toast');
        if (old) old.remove();
        var t = document.createElement('div');
        t.className = 'bm-toast' + (ok ? ' ok' : '');
        t.textContent = message;
        document.body.appendChild(t);
        setTimeout(function () { t.remove(); }, 2500);
    }

    function openShop(data) {
        state.header = data.header || state.header;
        state.imageResource = data.imageResource || state.imageResource;
        state.imagePath = data.imagePath || state.imagePath;
        state.items = data.items || [];
        state.cash = data.cash || 0;
        state.category = 'All';
        state.search = '';
        state.modalItem = null;

        var root = document.getElementById('root');
        root.classList.add('bm-open');
        render();
    }

    function closeShop() {
        var root = document.getElementById('root');
        root.classList.remove('bm-open');
        root.innerHTML = '';
        post('close');
    }

    function applyStockUpdate(itemName, newStock) {
        var item = state.items.find(function (i) { return i.name === itemName; });
        if (item) item.stock = newStock;
        if (state.modalItem && state.modalItem.name === itemName) state.modalItem.stock = newStock;
        render();
    }

    document.addEventListener('keydown', function (e) {
        if (e.key === 'Escape') closeShop();
    });

    window.addEventListener('message', function (event) {
        var data = event.data || {};
        if (data.action === 'open') openShop(data);
        else if (data.action === 'close') closeShop();
        else if (data.action === 'setCash') { state.cash = data.cash; render(); }
        else if (data.action === 'stockUpdate') applyStockUpdate(data.item, data.stock);
        else if (data.action === 'purchaseResult') {
            toast(data.message, data.success);
            if (data.success) { state.modalItem = null; render(); }
        }
    });

    if (isNui) post('nuiReady');

    if (!isNui) {
        window.__mockOpen = function () {
            openShop({
                header: 'Black Market',
                cash: 15000,
                items: [
                    { name: 'weapon_pistol', label: 'Walther P99', description: 'A small firearm.', image: 'weapon_pistol.png', category: 'Pistol', price: 2500, stock: 5 },
                    { name: 'weapon_carbinerifle', label: 'Carbine Rifle', description: 'A light weight automatic rifle', image: 'weapon_carbinerifle.png', category: 'Rifles', price: 15000, stock: 50 },
                    { name: 'lockpick', label: 'Lockpick', description: 'Useful for locks.', image: 'lockpick.png', category: 'Illegal Tools', price: 600, stock: 0 },
                ],
            });
        };
    }
})();

(function () {
    'use strict';
    var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'vbrp-cooking';
    var IMG = 'nui://qb-inventory/html/images/';
    var $ = function (id) { return document.getElementById(id); };

    var data = null, selected = null, qty = 1, onlyCan = true, filter = '';

    function esc(v) {
        return String(v == null ? '' : v).replace(/[&<>"']/g, function (c) {
            return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
        });
    }
    function post(name, body) {
        try {
            fetch('https://' + RES + '/' + name, {
                method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {})
            }).catch(function () {});
        } catch (e) {}
    }
    function secs(ms) { return (ms / 1000).toFixed(ms % 1000 ? 1 : 0) + 's'; }
    function icon(name, img, cls) {
        var letter = esc((name || '?').charAt(0).toUpperCase());
        if (!img) return '<span class="' + cls + '">' + letter + '</span>';
        return '<span class="' + cls + '"><img data-fb="' + letter + '" src="' + IMG + esc(img) + '" alt=""></span>';
    }
    function fixImages(root) {
        var imgs = root.querySelectorAll('img[data-fb]');
        for (var i = 0; i < imgs.length; i++) {
            imgs[i].addEventListener('error', function (e) {
                var el = e.target;
                el.parentNode.textContent = el.getAttribute('data-fb');
            });
        }
    }
    function find(id) {
        for (var i = 0; i < data.recipes.length; i++) if (data.recipes[i].id === id) return data.recipes[i];
        return null;
    }
    function canNow(r) { return !r.locked && r.max > 0; }

    function renderHead() {
        var s = data.skill;
        $('eyebrow').textContent = data.station.typeLabel;
        $('title').textContent = data.station.label;
        $('lvlName').textContent = 'Cooking Lv ' + s.level;
        var pct = 100;
        if (!s.max) pct = Math.max(0, Math.min(100, Math.round((s.xp - s.base) / (s.next - s.base) * 100)));
        $('lvlXp').textContent = s.max ? s.xp + ' XP (max)' : s.xp + ' / ' + s.next + ' XP';
        $('lvlBar').style.width = pct + '%';
    }

    function renderList() {
        var q = filter.toLowerCase();
        var rows = data.recipes.filter(function (r) {
            if (q && r.label.toLowerCase().indexOf(q) === -1) return false;
            if (onlyCan && !canNow(r)) return false;
            return true;
        });
        var html = '';
        rows.forEach(function (r) {
            var pill = r.locked ? '<span class="pill lock">LV ' + esc(r.level) + '</span>'
                : (r.max > 0 ? '<span class="pill ok">x' + esc(r.max) + '</span>' : '<span class="pill no">MISSING</span>');
            html += '<button class="row' + (selected === r.id ? ' on' : '') + (r.locked ? ' locked' : '') + '" data-id="' + esc(r.id) + '">' +
                icon(r.result.label, r.result.img, 'ico') +
                '<span class="row-main"><div class="row-name">' + esc(r.label) + '</div>' +
                '<div class="row-sub">' + esc(r.method) + ' &middot; ' + secs(r.time) + '</div></span>' + pill + '</button>';
        });
        if (!rows.length) {
            html = '<div class="empty">' + (onlyCan
                ? 'Nothing you can cook right now.<br>Switch to <b>All</b> to see every recipe at this station.'
                : 'No recipes found.') + '</div>';
        }
        $('list').innerHTML = html;
        fixImages($('list'));
        var els = $('list').querySelectorAll('.row');
        for (var i = 0; i < els.length; i++) {
            els[i].addEventListener('click', function (e) {
                selected = e.currentTarget.getAttribute('data-id');
                qty = 1;
                renderList(); renderDetail();
            });
        }
    }

    function renderDetail() {
        var box = $('detail');
        var r = selected ? find(selected) : null;
        if (!r) {
            box.innerHTML = '<div class="empty" style="margin:auto">Pick a recipe on the left<br>to see what it needs.</div>';
            return;
        }
        var maxQ = Math.max(1, Math.min(r.max, data.maxQty));
        if (qty > maxQ) qty = maxQ;
        if (qty < 1) qty = 1;
        var chips = '';
        r.ing.forEach(function (g) {
            var need = g.need * qty;
            var ok = g.have >= need;
            chips += '<div class="chip ' + (ok ? 'good' : 'bad') + '">' + icon(g.label, g.img, 'ico') +
                '<span>' + esc(g.label) + ' <small>' + esc(g.have) + ' / ' + esc(need) + '</small></span></div>';
        });
        var can = canNow(r);
        var note = '';
        if (r.locked) note = '<div class="note warn">Requires cooking level ' + esc(r.level) + '.</div>';
        else if (!can) note = '<div class="note warn">You are missing ingredients.</div>';
        else if (r.skill) note = '<div class="note">Skill check: miss it and the dish may burn.</div>';
        var total = r.result.amount * qty;
        box.innerHTML =
            '<div class="d-head">' + icon(r.result.label, r.result.img, 'd-ico') +
            '<div><div class="d-name">' + esc(r.label) + '</div>' +
            '<div class="d-out">Makes ' + esc(r.result.amount) + 'x ' + esc(r.result.label) + '</div></div></div>' +
            '<div class="meta"><span class="tag">Method <b>' + esc(r.method) + '</b></span>' +
            '<span class="tag">Time <b>' + secs(r.time) + '</b> each</span>' +
            '<span class="tag">XP <b>+' + esc(r.xp) + '</b></span>' +
            (r.skill ? '<span class="tag">Skill check <b>yes</b></span>' : '') + '</div>' +
            '<div class="sec">Ingredients</div><div class="chips">' + chips + '</div>' +
            note +
            '<div class="spacer"></div>' +
            '<div class="actions">' +
            '<div class="qty"><button id="qm">&minus;</button><span id="qv">' + qty + '</span><button id="qp">+</button></div>' +
            '<button class="maxbtn" id="qmax">MAX</button>' +
            '<button class="cook" id="goCook"' + (can ? '' : ' disabled') + '>COOK ' + esc(total) + 'x</button></div>';
        fixImages(box);
        $('qm').onclick = function () { if (qty > 1) { qty--; renderDetail(); } };
        $('qp').onclick = function () { if (qty < maxQ) { qty++; renderDetail(); } };
        $('qmax').onclick = function () { qty = maxQ; renderDetail(); };
        $('goCook').onclick = function () {
            if (!can) return;
            post('cook', { recipe: r.id, qty: qty });
        };
    }

    function open(d) {
        data = d; filter = ''; $('search').value = '';
        var any = d.recipes.some(canNow);
        onlyCan = any;
        $('tabCan').className = 'tab' + (onlyCan ? ' on' : '');
        $('tabAll').className = 'tab' + (!onlyCan ? ' on' : '');
        selected = null;
        var first = d.recipes.filter(function (r) { return onlyCan ? canNow(r) : true; })[0];
        if (first) selected = first.id;
        qty = 1;
        $('footHint').textContent = d.recipes.length + ' recipes at this station';
        renderHead(); renderList(); renderDetail();
        $('app').classList.remove('hidden');
    }
    function close() { $('app').classList.add('hidden'); }

    $('closeBtn').onclick = function () { post('close'); };
    $('tabCan').onclick = function () { onlyCan = true; $('tabCan').className = 'tab on'; $('tabAll').className = 'tab'; renderList(); };
    $('tabAll').onclick = function () { onlyCan = false; $('tabAll').className = 'tab on'; $('tabCan').className = 'tab'; renderList(); };
    $('search').addEventListener('input', function (e) { filter = e.target.value; renderList(); });
    document.addEventListener('keydown', function (e) {
        if (e.key === 'Escape') post('close');
    });
    window.addEventListener('message', function (e) {
        var m = e.data || {};
        if (m.action === 'open' && m.data) open(m.data);
        else if (m.action === 'close') close();
    });
})();

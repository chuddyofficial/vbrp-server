(function () {
    'use strict';
    var $ = function (id) { return document.getElementById(id); };
    var C = null, status = {}, manual = {}, tab = 'welcome', query = '';
    var isNui = typeof GetParentResourceName === 'function';

    function post(name, data) {
        if (!isNui) return;
        fetch('https://' + GetParentResourceName() + '/' + name, {
            method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data || {})
        }).catch(function () {});
    }

    function el(tag, cls, text) {
        var e = document.createElement(tag);
        if (cls) e.className = cls;
        if (text != null) e.textContent = text;
        return e;
    }
    function add(parent) { for (var i = 1; i < arguments.length; i++) if (arguments[i]) parent.appendChild(arguments[i]); return parent; }

    function isDone(item) {
        if (item.auto) return status[item.auto] === true;
        return manual[item.id] === true;
    }

    /* ------------------------------------------------ search index */
    function buildIndex() {
        var idx = [];
        var tl = {}; C.tabs.forEach(function (t) { tl[t.id] = t.label; });
        idx.push({ tab: 'welcome', title: C.welcome.title, text: [C.welcome.lead].concat(C.welcome.paragraphs).join(' ') });
        C.welcome.pillars.forEach(function (p) { idx.push({ tab: 'welcome', title: p.title, text: p.text }); });
        C.checklist.forEach(function (c) { idx.push({ tab: 'start', title: c.label, text: c.text }); });
        C.jobGroups.forEach(function (g) { g.jobs.forEach(function (j) { idx.push({ tab: 'jobs', title: j.label, text: j.text, extra: j.type + ' ' + j.access + ' ' + (j.name || '') }); }); });
        C.controls.forEach(function (g) { g.items.forEach(function (k) { idx.push({ tab: 'controls', title: k.action, text: k.key + ' - ' + k.text }); }); });
        C.commands.forEach(function (c) { idx.push({ tab: 'commands', title: c.cmd + (c.args ? ' ' + c.args : ''), text: c.text }); });
        C.rules.forEach(function (r) { idx.push({ tab: 'rules', title: r.title, text: r.text }); });
        C.support.cards.forEach(function (s) { idx.push({ tab: 'support', title: s.label, text: s.text }); });
        idx.forEach(function (i) { i.tabLabel = tl[i.tab] || i.tab; i.hay = (i.title + ' ' + i.text + ' ' + (i.extra || '')).toLowerCase(); });
        return idx;
    }
    var index = [];

    /* ------------------------------------------------ pages */
    function pageWelcome() {
        var w = C.welcome, p = el('div', 'page');
        var hero = el('div', 'hero');
        var img = el('img'); img.src = 'badge.png'; img.alt = '';
        var t = el('div');
        add(t, el('div', 'eyebrow', C.server), el('div', 'lead', w.lead));
        add(hero, img, t);
        add(p, hero);
        var grid = el('div', 'pillars');
        w.pillars.forEach(function (x) { add(grid, add(el('div', 'pillar'), el('h3', null, x.title), el('p', null, x.text))); });
        add(p, grid);
        w.paragraphs.forEach(function (x) { add(p, el('p', 'para', x)); });
        var b = el('button', 'btn primary', w.cta || 'Getting started'); b.style.marginTop = '2.4rem';
        b.addEventListener('click', function () { go('start'); });
        add(p, b);
        return p;
    }

    function pageStart() {
        var p = el('div', 'page');
        var done = 0; C.checklist.forEach(function (c) { if (isDone(c)) done++; });
        var pr = el('div', 'prog'), bar = el('div', 'bar'), fill = el('i');
        fill.style.width = (C.checklist.length ? Math.round(done / C.checklist.length * 100) : 0) + '%';
        add(pr, add(bar, fill), el('b', null, done + ' / ' + C.checklist.length));
        add(p, pr);
        C.checklist.forEach(function (c) {
            var row = el('button', 'check' + (isDone(c) ? ' done' : '') + (c.auto ? ' lock' : ''));
            var h = el('h3', null, c.label);
            if (c.auto) add(h, el('span', 'auto', 'auto'));
            add(row, el('span', 'box'), add(el('div'), h, el('p', null, c.text)));
            if (!c.auto) row.addEventListener('click', function () {
                manual[c.id] = !manual[c.id];
                post('saveChecks', { checks: manual });
                render();
            });
            add(p, row);
        });
        return p;
    }

    function pageJobs() {
        var p = el('div', 'page');
        C.jobGroups.forEach(function (g) {
            add(p, add(el('div', 'gh'), el('h2', null, g.label), g.text ? el('p', null, g.text) : null));
            var grid = el('div', 'grid');
            g.jobs.forEach(function (j) {
                var h = el('h3', null, j.label); add(h, el('span', 'chip ' + j.type, j.type));
                var meta = el('div', 'meta'); add(meta, el('span', null, 'Access:'), el('b', 'acc-' + j.access.split(' ')[0], j.access));
                add(grid, add(el('div', 'tile'), h, el('p', null, j.text), meta));
            });
            add(p, grid);
        });
        return p;
    }

    function keyRow(k) {
        return add(el('div', 'keyrow'), el('div', 'cap', k.key), add(el('div'), el('h3', null, k.action), el('p', null, k.text)));
    }
    function pageControls() {
        var p = el('div', 'page');
        add(p, el('div', 'note', C.controlsNote));
        C.controls.forEach(function (g) {
            add(p, add(el('div', 'gh'), el('h2', null, g.group)));
            var grid = el('div', 'grid'); g.items.forEach(function (k) { add(grid, keyRow(k)); });
            add(p, grid);
        });
        return p;
    }

    function pageCommands() {
        var p = el('div', 'page');
        C.commands.forEach(function (c) {
            var code = el('code', null, c.cmd); if (c.args) add(code, el('em', null, c.args));
            add(p, add(el('div', 'cmd'), code, el('p', null, c.text)));
        });
        return p;
    }

    function pageRules() {
        var p = el('div', 'page');
        add(p, el('div', 'note', C.rulesIntro));
        C.rules.forEach(function (r, i) {
            add(p, add(el('div', 'rule'), el('div', 'num', String(i + 1)), add(el('div'), el('h3', null, r.title), el('p', null, r.text))));
        });
        return p;
    }

    function copyText(txt, btn) {
        var ta = document.createElement('textarea');
        ta.value = txt; ta.style.position = 'fixed'; ta.style.opacity = '0';
        document.body.appendChild(ta); ta.select();
        var ok = false; try { ok = document.execCommand('copy'); } catch (e) {}
        document.body.removeChild(ta);
        btn.textContent = ok ? 'Copied' : 'Select the link and press Ctrl+C';
        setTimeout(function () { btn.textContent = 'Copy link'; }, 2200);
    }
    function pageSupport() {
        var p = el('div', 'page');
        add(p, el('p', 'lead', C.support.intro));
        var grid = el('div', 'grid'); grid.style.marginTop = '2.4rem';
        C.support.cards.forEach(function (s) {
            var b = el('button', 'btn', 'Copy link');
            b.addEventListener('click', function () { copyText(s.url, b); });
            add(grid, add(el('div', 'sup'), el('h3', null, s.label), el('p', null, s.text), el('div', 'url', s.url), b));
        });
        add(p, grid);
        return p;
    }

    function pageSearch() {
        var p = el('div', 'page'), q = query.toLowerCase(), n = 0;
        var words = q.split(/\s+/).filter(Boolean);
        index.forEach(function (i) {
            for (var w = 0; w < words.length; w++) if (i.hay.indexOf(words[w]) < 0) return;
            n++;
            var h = el('h3', null, i.title); add(h, el('span', 'chip', i.tabLabel));
            var r = add(el('button', 'res'), h, el('p', null, i.text.length > 160 ? i.text.slice(0, 157) + '...' : i.text));
            r.addEventListener('click', function () { $('q').value = ''; query = ''; $('qx').hidden = true; go(i.tab); });
            add(p, r);
        });
        if (!n) add(p, el('div', 'empty', 'Nothing matches "' + query + '".'));
        return p;
    }

    var PAGES = { welcome: pageWelcome, start: pageStart, jobs: pageJobs, controls: pageControls, commands: pageCommands, rules: pageRules, support: pageSupport };

    function render() {
        var body = $('body'), scroll = body.scrollTop;
        body.textContent = '';
        var title;
        if (query) { title = 'Search'; body.appendChild(pageSearch()); }
        else {
            var t = C.tabs.filter(function (x) { return x.id === tab; })[0] || C.tabs[0];
            title = t.label; body.appendChild((PAGES[t.id] || pageWelcome)());
        }
        $('pageTitle').textContent = title;
        var nav = $('nav'); nav.textContent = '';
        C.tabs.forEach(function (t, i) {
            var b = el('button', 'tab' + (!query && t.id === tab ? ' on' : ''));
            add(b, el('span', 'n', String(i + 1)), el('span', null, t.label));
            b.addEventListener('click', function () { $('q').value = ''; query = ''; $('qx').hidden = true; go(t.id); });
            nav.appendChild(b);
        });
        body.scrollTop = scroll;
    }

    function go(id) { tab = id; $('body').scrollTop = 0; render(); }

    /* ------------------------------------------------ open / close */
    function openGuide(m) {
        C = m.content; status = m.status || {}; manual = m.manual || {}; tab = m.tab || 'welcome'; query = '';
        index = buildIndex();
        $('brandName').textContent = C.server; $('brandSub').textContent = C.tagline;
        $('q').value = ''; $('qx').hidden = true;
        $('popup').hidden = true; $('app').hidden = false;
        render();
    }
    function closeAll() { $('app').hidden = true; $('popup').hidden = true; }

    $('q').addEventListener('input', function () {
        query = this.value.trim(); $('qx').hidden = !this.value;
        render();
    });
    $('qx').addEventListener('click', function () { $('q').value = ''; query = ''; this.hidden = true; render(); $('q').focus(); });
    $('closeBtn').addEventListener('click', function () { post('close'); closeAll(); });
    $('popOpen').addEventListener('click', function () { post('popupOpen'); });
    $('popLater').addEventListener('click', function () { post('popupLater'); closeAll(); });

    document.addEventListener('keydown', function (e) {
        if (e.key === 'Escape') {
            if (document.activeElement === $('q') && $('q').value) { $('q').value = ''; query = ''; $('qx').hidden = true; render(); return; }
            post(!$('popup').hidden ? 'popupLater' : 'close'); closeAll(); return;
        }
        if ($('app').hidden || document.activeElement === $('q') || !C) return;
        var n = parseInt(e.key, 10);
        if (n >= 1 && n <= C.tabs.length) { $('q').value = ''; query = ''; go(C.tabs[n - 1].id); }
        else if (e.key === '/') { e.preventDefault(); $('q').focus(); }
    });

    window.addEventListener('message', function (ev) {
        var m = ev.data || {};
        if (m.action === 'open') openGuide(m);
        else if (m.action === 'close') closeAll();
        else if (m.action === 'popup') {
            $('popTitle').textContent = m.popup.title; $('popText').textContent = m.popup.text;
            $('popFoot').textContent = 'Reopen it any time with /help' + (m.key ? ' or ' + m.key : '');
            $('app').hidden = true; $('popup').hidden = false;
        }
    });

    window.__vbrpGuide = { open: openGuide };
})();

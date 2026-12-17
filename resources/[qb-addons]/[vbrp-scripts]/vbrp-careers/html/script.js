(function () {
    'use strict';
    var $ = function (id) { return document.getElementById(id); };
    var hud = $('hud'), panel = $('panel');
    var deadlineAt = 0, hardAt = 0, tick = null;

    function post(name, data) {
        fetch('https://' + GetParentResourceName() + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {})
        }).catch(function () {});
    }

    function fmt(sec) {
        sec = Math.max(0, Math.floor(sec));
        var m = Math.floor(sec / 60), s = sec % 60;
        return m + ':' + (s < 10 ? '0' : '') + s;
    }

    function renderTimer() {
        var el = $('hud-timer');
        if (!deadlineAt) { el.textContent = ''; return; }
        var now = Date.now();
        var left = (deadlineAt - now) / 1000;
        if (left >= 0) {
            el.textContent = fmt(left);
            el.className = 'hud-timer' + (left < 120 ? ' warn' : '');
        } else {
            var hardLeft = hardAt ? (hardAt - now) / 1000 : 0;
            el.textContent = hardAt ? 'LATE ' + fmt(hardLeft) : 'LATE';
            el.className = 'hud-timer bad';
        }
    }

    function showHud(d) {
        hud.classList.remove('hidden');
        $('hud-career').textContent = d.career || '';
        $('hud-route').textContent = d.route || '';
        $('hud-stops').textContent = d.done + ' / ' + d.total;
        var hasLoad = d.cap && d.cap > 0;
        $('hud-loadrow').classList.toggle('hidden', !hasLoad);
        $('hud-bar').classList.toggle('hidden', !hasLoad);
        if (hasLoad) {
            $('hud-loadlabel').textContent = d.loadLabel || 'Load';
            $('hud-load').textContent = d.load + ' / ' + d.cap;
            var pct = Math.min(100, Math.round(d.load / d.cap * 100));
            var f = $('hud-barfill');
            f.style.width = pct + '%';
            f.className = 'fill' + (pct >= 100 ? ' full' : '');
        }
        $('hud-earned').textContent = '$' + (d.earned || 0);
        $('hud-task').textContent = d.task || '';
        deadlineAt = d.remain != null ? Date.now() + d.remain * 1000 : 0;
        hardAt = d.hardRemain != null ? Date.now() + d.hardRemain * 1000 : 0;
        renderTimer();
        if (!tick) tick = setInterval(renderTimer, 500);
    }

    function hideHud() {
        hud.classList.add('hidden');
        deadlineAt = 0;
        if (tick) { clearInterval(tick); tick = null; }
    }

    function esc(s) {
        return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) {
            return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c];
        });
    }

    function showPanel(list) {
        var root = $('list');
        root.innerHTML = '';
        $('empty').classList.toggle('hidden', list && list.length > 0);
        (list || []).forEach(function (c) {
            var el = document.createElement('div');
            el.className = 'career';
            var next = c.nextXp != null ? (c.xp + ' / ' + c.nextXp + ' XP') : (c.xp + ' XP (max level)');
            var pips = (c.levels || []).map(function (lv, i) {
                return '<span class="pip' + (i < c.level ? ' on' : '') + '">' + esc(lv.title) + ' x' + Number(lv.payMult).toFixed(2) + '</span>';
            }).join('');
            el.innerHTML =
                '<div class="career-top"><span class="career-name">' + esc(c.label) + '</span>' +
                '<span class="career-title">Level ' + c.level + ' - ' + esc(c.title) + '</span></div>' +
                '<div class="career-meta">Pay multiplier x' + Number(c.payMult).toFixed(2) + '</div>' +
                '<div class="bar"><div class="fill" style="width:' + c.pct + '%"></div></div>' +
                '<div class="career-foot"><span>' + next + '</span><span>' + c.pct + '%</span></div>' +
                '<div class="ladder">' + pips + '</div>';
            root.appendChild(el);
        });
        panel.classList.remove('hidden');
    }

    function closePanel() {
        panel.classList.add('hidden');
        post('close');
    }

    window.addEventListener('message', function (e) {
        var m = e.data || {};
        if (m.action === 'hud') showHud(m.data || {});
        else if (m.action === 'hudHide') hideHud();
        else if (m.action === 'panel') showPanel(m.data);
        else if (m.action === 'panelClose') panel.classList.add('hidden');
    });

    $('close').addEventListener('click', closePanel);
    document.addEventListener('keydown', function (e) {
        if (e.key === 'Escape' && !panel.classList.contains('hidden')) closePanel();
    });
})();

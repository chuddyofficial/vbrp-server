(function () {
    var $ = function (id) { return document.getElementById(id); };
    var unit = $('unit');
    var shown = false;
    var bootTimer = null;
    var editing = false;
    var lastState = null;

    // the officer's own placement: left/top in % of the screen and a scale (null = the default corner)
    var layout = null;

    function post(name, data) {
        try {
            fetch('https://' + GetParentResourceName() + '/' + name, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json; charset=UTF-8' },
                body: JSON.stringify(data || {})
            }).catch(function () {});
        } catch (e) {}
    }

    function pad3(n) {
        n = Number(n) || 0;
        return n < 10 ? '00' + n : n < 100 ? '0' + n : String(n);
    }
    function rgb(c) {
        if (!c) return '255,255,255';
        return (c.r | 0) + ',' + (c.g | 0) + ',' + (c.b | 0);
    }
    function flag(id, on) { $(id).classList.toggle('on', !!on); }

    function setCell(el, on, color, alt) {
        el.style.setProperty('--col', rgb(color));
        el.classList.toggle('on', !!on);
        el.classList.toggle('alt', !!alt);
    }

    function applyLayout(l, fallbackScale) {
        var root = document.documentElement.style;
        if (l && isFinite(l.l) && isFinite(l.t) && isFinite(l.s)) {
            unit.classList.add('placed');
            unit.style.left = l.l + '%';
            unit.style.top = l.t + '%';
            root.setProperty('--scale', l.s);
        } else {
            unit.classList.remove('placed');
            unit.style.left = '';
            unit.style.top = '';
            root.setProperty('--scale', fallbackScale || 1);
        }
    }

    function render(s) {
        var root = document.documentElement.style;
        root.setProperty('--btn', rgb(s.btn));
        if (!editing) {
            layout = s.layout || null;
            applyLayout(layout, s.scale);
        }
        root.setProperty('--ox', s.ox || 0);
        root.setProperty('--oy', s.oy || 0);

        $('vehName').textContent = s.name || 'UNIT';
        $('pwrLed').parentNode.classList.toggle('on', !!s.engine);
        $('pwrTxt').textContent = s.engine ? 'PWR' : 'OFF';
        unit.classList.toggle('off', !s.engine);

        $('lcdStage').textContent = s.stage || 0;
        var tone = s.tone || 0;
        $('lcdTone').textContent = tone > 0 ? ('T' + tone + (s.aux > 0 ? '+' + s.aux : '')) : (s.aux > 0 ? 'AUX' + s.aux : 'OFF');

        flag('fHorn', s.horn); flag('fDual', s.dual); flag('fCrs', s.cruise);
        flag('fTkd', s.tkd); flag('fScl', s.scl);

        $('vPrim').textContent = 'E-' + pad3(s.prim.pat);
        $('vSec').textContent = 'E-' + pad3(s.sec.pat);
        $('vWrn').textContent = 'E-' + pad3(s.wrn.pat);
        $('pPrim').classList.toggle('on', s.prim.on);
        $('pSec').classList.toggle('on', s.sec.on);
        $('pWrn').classList.toggle('on', s.wrn.on);

        ['bS1', 'bS2', 'bS3'].forEach(function (id, i) { flag(id, s.stage === i + 1); });
        flag('bPrim', s.prim.on); flag('bSec', s.sec.on); flag('bWrn', s.wrn.on);
        flag('bCrs', s.cruise); flag('bTkd', s.tkd);

        var cells = document.querySelectorAll('.c');
        for (var i = 0; i < cells.length; i++) {
            var x = Number(cells[i].getAttribute('data-x'));
            var col = s.cols ? s.cols[x] : null;
            var on = false;
            if (x <= 4) on = s.prim.on;
            else if (x <= 6) on = s.wrn.on;
            else on = s.sec.on;
            if (!s.engine) on = false;
            setCell(cells[i], on, col, x % 2 === 0);
        }
        var t = !!s.tkd && s.engine, sc = !!s.scl && s.engine;
        $('tkdL').classList.toggle('on', t); $('tkdR').classList.toggle('on', t);
        $('sceneL').classList.toggle('on', sc); $('sceneR').classList.toggle('on', sc);
    }

    function boot() {
        var b = $('boot');
        b.classList.add('show');
        clearTimeout(bootTimer);
        bootTimer = setTimeout(function () { b.classList.remove('show'); }, 1100);
    }

    // ---------------------------------------------------------------- edit mode (/elsedit)
    var DEMO = {
        visible: true, name: 'Demo', engine: true, stage: 2,
        prim: { on: true, pat: 12 }, sec: { on: true, pat: 33 }, wrn: { on: false, pat: 17 },
        tone: 1, aux: 0, horn: false, dual: false, cruise: false, tkd: false, scl: false,
        btn: { r: 255, g: 160, b: 40 },
        cols: { 1: { r: 255, g: 0, b: 0 }, 2: { r: 255, g: 0, b: 0 }, 3: { r: 0, g: 60, b: 255 }, 4: { r: 0, g: 60, b: 255 },
                5: { r: 255, g: 255, b: 255 }, 6: { r: 255, g: 255, b: 255 }, 7: { r: 255, g: 170, b: 0 }, 8: { r: 255, g: 170, b: 0 }, 9: { r: 255, g: 170, b: 0 } }
    };

    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }

    function enterEdit(msg) {
        editing = true;
        layout = msg.layout || null;
        if (msg.demo || !lastState) {
            var d = {}; for (var k in DEMO) d[k] = DEMO[k];
            render(d);
        } else {
            render(lastState);
        }
        // start from where the panel is now so nothing jumps
        var r = unit.getBoundingClientRect();
        var baseW = unit.offsetWidth || 1;
        var cur = {
            l: r.left / window.innerWidth * 100,
            t: r.top / window.innerHeight * 100,
            s: r.width / baseW
        };
        if (!layout) layout = cur;
        unit.classList.remove('hidden');
        unit.classList.add('edit');
        shown = true;
        applyLayout(layout, 1);
        // applying the placed class changes the origin; re-measure so the panel stays put
        var r2 = unit.getBoundingClientRect();
        layout.l += (r.left - r2.left) / window.innerWidth * 100;
        layout.t += (r.top - r2.top) / window.innerHeight * 100;
        applyLayout(layout, 1);
        $('editbar').classList.remove('hidden');
    }

    function leaveEdit() {
        editing = false;
        unit.classList.remove('edit');
        $('editbar').classList.add('hidden');
        unit.classList.add('hidden');
        shown = false;
        lastState = null;
    }

    var drag = null;
    unit.addEventListener('mousedown', function (e) {
        if (!editing || e.button !== 0) return;
        var rect = unit.getBoundingClientRect();
        if (e.target === $('handle')) {
            drag = { mode: 'size', left: rect.left, w0: unit.offsetWidth || 1 };
        } else {
            drag = { mode: 'move', x: e.clientX, y: e.clientY, l: layout.l, t: layout.t };
        }
        e.preventDefault();
    });
    window.addEventListener('mousemove', function (e) {
        if (!drag || !editing) return;
        if (drag.mode === 'move') {
            layout.l = clamp(drag.l + (e.clientX - drag.x) / window.innerWidth * 100, -20, 100);
            layout.t = clamp(drag.t + (e.clientY - drag.y) / window.innerHeight * 100, -20, 100);
        } else {
            layout.s = clamp((e.clientX - drag.left) / drag.w0, 0.4, 2.5);
        }
        applyLayout(layout, 1);
    });
    window.addEventListener('mouseup', function () { drag = null; });

    $('eSave').addEventListener('click', function () {
        post('els:editSave', { l: layout.l, t: layout.t, s: layout.s });
        leaveEdit();
    });
    $('eReset').addEventListener('click', function () {
        post('els:editReset', {});
        layout = null;
        leaveEdit();
    });
    $('eCancel').addEventListener('click', function () {
        post('els:editClose', {});
        leaveEdit();
    });
    window.addEventListener('keydown', function (e) {
        if (editing && e.key === 'Escape') {
            post('els:editClose', {});
            leaveEdit();
        }
    });

    window.addEventListener('message', function (ev) {
        var d = ev.data;
        if (!d) return;
        if (d.action === 'edit') {
            if (d.on) enterEdit(d); else leaveEdit();
            return;
        }
        if (d.action !== 'state') return;
        if (editing) return;
        if (!d.visible) {
            shown = false;
            unit.classList.add('hidden');
            return;
        }
        lastState = d;
        if (!shown) {
            shown = true;
            unit.classList.remove('hidden');
            boot();
        }
        render(d);
    });
})();

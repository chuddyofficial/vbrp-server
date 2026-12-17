(function () {
    var $ = function (id) { return document.getElementById(id); };
    var live = $('live'), prev = $('prev'), editor = $('editor');
    var S = null, DEF = null;
    var SWATCH = ['#2fd8ee', '#ff4f9e', '#35e07a', '#ffd24a', '#ffffff', '#ff3b4f', '#8b5cf6', '#ff9a3c'];
    var PRESETS = {
        'Classic':   { style: 'cross', color: '#ffffff', size: 10, thickness: 2, gap: 4, opacity: 100, outline: true, outlineThickness: 1, dot: false },
        'Neon cyan': { style: 'cross', color: '#2fd8ee', size: 12, thickness: 2, gap: 5, opacity: 100, outline: true, outlineThickness: 1, dot: true },
        'Neon pink': { style: 'circledot', color: '#ff4f9e', size: 14, thickness: 2, gap: 0, opacity: 100, outline: true, outlineThickness: 1, dot: false },
        'Tiny dot':  { style: 'dot', color: '#35e07a', size: 3, thickness: 2, gap: 0, opacity: 100, outline: true, outlineThickness: 1, dot: false },
        'Tight T':   { style: 'tee', color: '#ffd24a', size: 9, thickness: 2, gap: 3, opacity: 95, outline: true, outlineThickness: 1, dot: true },
        'Chevron':   { style: 'chevron', color: '#ff3b4f', size: 14, thickness: 3, gap: 0, opacity: 100, outline: true, outlineThickness: 1, dot: false }
    };

    function draw(cv, s, scale) {
        var c = cv.getContext('2d');
        var w = cv.width, h = cv.height, cx = w / 2, cy = h / 2, k = scale || 1;
        c.clearRect(0, 0, w, h);
        c.globalAlpha = Math.max(0.1, Math.min(1, s.opacity / 100));
        c.lineCap = 'butt';
        var size = s.size * k, gap = s.gap * k, th = s.thickness * k, ol = s.outline ? s.outlineThickness * k : 0;

        function stroke(fn, lw, col) { c.lineWidth = lw; c.strokeStyle = col; c.beginPath(); fn(); c.stroke(); }
        function shape(lw, col) {
            switch (s.style) {
                case 'cross':
                    stroke(function () { c.moveTo(cx - gap - size, cy); c.lineTo(cx - gap, cy); c.moveTo(cx + gap, cy); c.lineTo(cx + gap + size, cy);
                                          c.moveTo(cx, cy - gap - size); c.lineTo(cx, cy - gap); c.moveTo(cx, cy + gap); c.lineTo(cx, cy + gap + size); }, lw, col); break;
                case 'tee':
                    stroke(function () { c.moveTo(cx - gap - size, cy); c.lineTo(cx - gap, cy); c.moveTo(cx + gap, cy); c.lineTo(cx + gap + size, cy);
                                          c.moveTo(cx, cy + gap); c.lineTo(cx, cy + gap + size); }, lw, col); break;
                case 'circle': case 'circledot':
                    stroke(function () { c.arc(cx, cy, Math.max(2, size), 0, Math.PI * 2); }, lw, col); break;
                case 'chevron':
                    stroke(function () { c.moveTo(cx - size, cy + size * 0.8); c.lineTo(cx, cy + gap); c.lineTo(cx + size, cy + size * 0.8); }, lw, col); break;
                case 'x':
                    stroke(function () { var g = gap * 0.7, s2 = size * 0.7;
                        c.moveTo(cx - g - s2, cy - g - s2); c.lineTo(cx - g, cy - g); c.moveTo(cx + g, cy + g); c.lineTo(cx + g + s2, cy + g + s2);
                        c.moveTo(cx + g + s2, cy - g - s2); c.lineTo(cx + g, cy - g); c.moveTo(cx - g, cy + g); c.lineTo(cx - g - s2, cy + g + s2); }, lw, col); break;
            }
        }
        function dot(r, col) { c.fillStyle = col; c.beginPath(); c.arc(cx, cy, r, 0, Math.PI * 2); c.fill(); }
        var showsDot = s.style === 'dot' || s.style === 'circledot' || s.dot;
        var dr = Math.max(1.2, th * 0.8);
        if (ol > 0 && s.style !== 'dot') shape(th + ol * 2, '#000');
        if (ol > 0 && showsDot) dot(dr + ol, '#000');
        if (s.style !== 'dot') shape(th, s.color);
        if (showsDot) dot(dr, s.color);
        c.globalAlpha = 1;
    }

    function redraw() { if (!S) return; draw(live, S, 1); draw(prev, S, 2.2); }

    function post(name, data) {
        try {
            fetch('https://' + GetParentResourceName() + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data || {}) }).catch(function () {});
        } catch (e) {}
    }

    var RANGES = ['size', 'thickness', 'gap', 'opacity', 'outlineThickness'];
    function fillForm() {
        $('style').value = S.style; $('show').value = S.show; $('color').value = S.color;
        RANGES.forEach(function (k) { $(k).value = S[k]; $('o_' + k).textContent = S[k]; });
        $('dot').checked = !!S.dot; $('outline').checked = !!S.outline; $('enabled').checked = S.enabled !== false;
    }
    function readForm() {
        S.style = $('style').value; S.show = $('show').value; S.color = $('color').value;
        RANGES.forEach(function (k) { S[k] = Number($(k).value); $('o_' + k).textContent = S[k]; });
        S.dot = $('dot').checked; S.outline = $('outline').checked; S.enabled = $('enabled').checked;
        redraw();
    }

    // static widgets
    SWATCH.forEach(function (col) { var i = document.createElement('i'); i.style.background = col; i.title = col; i.onclick = function () { $('color').value = col; readForm(); }; $('sw').appendChild(i); });
    Object.keys(PRESETS).forEach(function (name) { var b = document.createElement('button'); b.textContent = name;
        b.onclick = function () { for (var k in PRESETS[name]) S[k] = PRESETS[name][k]; fillForm(); redraw(); }; $('presets').appendChild(b); });
    ['style', 'show', 'color', 'dot', 'outline', 'enabled'].concat(RANGES).forEach(function (id) { $(id).addEventListener('input', readForm); $(id).addEventListener('change', readForm); });
    $('save').onclick = function () { post('save', S); post('close'); };
    $('x').onclick = function () { post('close'); };
    $('reset').onclick = function () { if (DEF) { for (var k in DEF) S[k] = DEF[k]; fillForm(); redraw(); } };
    window.addEventListener('keydown', function (e) { if (e.key === 'Escape' && !editor.classList.contains('hidden')) post('close'); });

    window.addEventListener('message', function (ev) {
        var d = ev.data; if (!d) return;
        if (d.action === 'apply') {
            S = d.settings; redraw();
            live.classList.toggle('on', !!d.visible && S.enabled !== false);
        } else if (d.action === 'editor') {
            if (d.on) { S = d.settings; DEF = d.defaults; fillForm(); redraw(); editor.classList.remove('hidden'); live.classList.add('on'); }
            else { editor.classList.add('hidden'); live.classList.remove('on'); }
        }
    });
})();
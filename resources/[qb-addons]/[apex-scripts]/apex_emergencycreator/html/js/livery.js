/* ============================================================
   APEX EMERGENCY CREATOR, livery renderer
   One function draws a sticker into a box of w x h pixels. The DUI
   page uses it to paint the texture atlas the game samples, the
   editor uses it for every preview, so both always look the same.
   Plain DOM + inline SVG + CSS gradients, no canvas readback, no CDN.
   ============================================================ */
(function (root) {
    'use strict';

    var FONTS = {
        bahnschrift:      { label: 'Bahnschrift',            family: "'Bahnschrift', 'Segoe UI', Arial, sans-serif", stretch: 'normal' },
        bahnschrift_cond: { label: 'Bahnschrift Condensed',  family: "'Bahnschrift', 'Segoe UI', 'Arial Narrow', sans-serif", stretch: 'condensed' },
        archivo:          { label: 'Archivo Black',          family: "'Archivo', 'Arial Black', sans-serif", stretch: 'normal' },
        // display faces with a single heavy cut: asking them for 900 makes the
        // browser smear a fake bold over them, so they always draw at 400
        impact:           { label: 'Impact',                 family: "Impact, 'Arial Black', sans-serif", stretch: 'normal', weight: 400 },
        arialblack:       { label: 'Arial Black',            family: "'Arial Black', Arial, sans-serif", stretch: 'normal' },
        franklin:         { label: 'Franklin Gothic',        family: "'Franklin Gothic Medium', 'Arial Narrow', Arial, sans-serif", stretch: 'normal', weight: 400 },
        franklin_cond:    { label: 'Franklin Condensed',     family: "'Franklin Gothic Medium Cond', 'Franklin Gothic Medium', 'Arial Narrow', sans-serif", stretch: 'condensed', weight: 400 },
        geist:            { label: 'Geist',                  family: "'Geist', 'Segoe UI', sans-serif", stretch: 'normal' },
        geistmono:        { label: 'Geist Mono',             family: "'Geist Mono', Consolas, monospace", stretch: 'normal' }
    };

    function esc(s) {
        return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; });
    }

    /* ── geometry helpers (viewBox 0 0 100 100) ─────────────── */
    function starPoints(n, ro, ri, cx, cy, turn) {
        var pts = [];
        for (var i = 0; i < n * 2; i++) {
            var r = i % 2 === 0 ? ro : ri;
            var a = (turn || -90) * Math.PI / 180 + i * Math.PI / n;
            pts.push((cx + r * Math.cos(a)).toFixed(2) + ',' + (cy + r * Math.sin(a)).toFixed(2));
        }
        return pts.join(' ');
    }
    function tips(n, r, cx, cy) {
        var out = [];
        for (var i = 0; i < n; i++) {
            var a = -Math.PI / 2 + i * 2 * Math.PI / n;
            out.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]);
        }
        return out;
    }
    // size: the largest font size; the text is also fitted to `size * 2` units of width
    function centerText(text, c, size, y) {
        if (!text) return '';
        var s = Math.min(size, (size * 2) / (Math.max(1, String(text).length) * 0.66));
        return '<text x="50" y="' + (y || 50) + '" text-anchor="middle" dominant-baseline="central" font-family="Archivo, \'Arial Black\', sans-serif" font-weight="900" font-size="' + s.toFixed(1) + '" fill="' + c + '">' + esc(text) + '</text>';
    }

    /* ── emblems: (c1 main, c2 detail, text) -> svg body ────── */
    var EMBLEMS = {
        star7: { label: 'Police star', draw: function (c1, c2, t) {
            return '<polygon points="' + starPoints(7, 48, 25, 50, 51) + '" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="2.5" stroke-linejoin="round"/>' +
                '<circle cx="50" cy="51" r="17" fill="' + c2 + '"/><circle cx="50" cy="51" r="13.5" fill="none" stroke="' + c1 + '" stroke-width="1.6"/>' + centerText(t, c1, 13, 51);
        } },
        star6: { label: 'Sheriff star', draw: function (c1, c2, t) {
            var balls = tips(6, 44, 50, 50).map(function (p) { return '<circle cx="' + p[0].toFixed(2) + '" cy="' + p[1].toFixed(2) + '" r="5.2" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="1.6"/>'; }).join('');
            return '<polygon points="' + starPoints(6, 43, 23, 50, 50) + '" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="2.5" stroke-linejoin="round"/>' + balls +
                '<circle cx="50" cy="50" r="15" fill="' + c2 + '"/>' + centerText(t, c1, 12, 50);
        } },
        starlife: { label: 'Star of life', draw: function (c1, c2) {
            var bar = function (deg) { return '<rect x="38.5" y="4" width="23" height="92" rx="3" transform="rotate(' + deg + ' 50 50)" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="3"/>'; };
            return bar(0) + bar(60) + bar(120) + '<rect x="38.5" y="4" width="23" height="92" rx="3" fill="' + c1 + '"/>' +
                '<line x1="50" y1="20" x2="50" y2="82" stroke="' + c2 + '" stroke-width="4.5" stroke-linecap="round"/>' +
                '<path d="M43 28 C58 31 58 40 50 44 C42 48 42 56 50 60 C58 64 57 71 50 75" fill="none" stroke="' + c2 + '" stroke-width="3.6" stroke-linecap="round"/>' +
                '<circle cx="50" cy="19" r="3.4" fill="' + c2 + '"/>';
        } },
        maltese: { label: 'Fire cross', draw: function (c1, c2, t) {
            var arm = function (deg) { return '<polygon points="50,50 34,5 50,15 66,5" transform="rotate(' + deg + ' 50 50)" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="2.4" stroke-linejoin="round"/>'; };
            return arm(0) + arm(90) + arm(180) + arm(270) + '<circle cx="50" cy="50" r="15" fill="' + c2 + '"/><circle cx="50" cy="50" r="11.5" fill="none" stroke="' + c1 + '" stroke-width="1.6"/>' + centerText(t, c1, 12, 50);
        } },
        shield: { label: 'Shield', draw: function (c1, c2, t) {
            return '<path d="M50 4 L90 15 V45 C90 71 72 87 50 96 C28 87 10 71 10 45 V15 Z" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="4" stroke-linejoin="round"/>' +
                '<path d="M50 13 L81 22 V45 C81 65 67 78 50 86 C33 78 19 65 19 45 V22 Z" fill="none" stroke="' + c2 + '" stroke-width="1.6"/>' +
                (t ? centerText(t, c2, 24, 50) : '<polygon points="' + starPoints(5, 20, 8.5, 50, 50) + '" fill="' + c2 + '"/>');
        } },
        badge: { label: 'Round badge', draw: function (c1, c2, t) {
            return '<circle cx="50" cy="50" r="46" fill="' + c2 + '" stroke="' + c1 + '" stroke-width="6"/>' +
                '<circle cx="50" cy="50" r="36" fill="none" stroke="' + c1 + '" stroke-width="1.8" stroke-dasharray="2.4 2.2"/>' +
                (t ? centerText(t, c1, 26, 50) : '<polygon points="' + starPoints(5, 25, 10.5, 50, 52) + '" fill="' + c1 + '"/>');
        } },
        cross: { label: 'Medical cross', draw: function (c1, c2) {
            return '<path d="M36 6 H64 V36 H94 V64 H64 V94 H36 V64 H6 V36 H36 Z" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="4" stroke-linejoin="round"/>';
        } },
        paw: { label: 'K9 paw', draw: function (c1, c2) {
            var toe = function (x, y, rx, ry, deg) { return '<ellipse cx="' + x + '" cy="' + y + '" rx="' + rx + '" ry="' + ry + '" transform="rotate(' + deg + ' ' + x + ' ' + y + ')" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="2.5"/>'; };
            return '<path d="M50 50 C66 50 80 64 78 78 C76 90 64 92 50 88 C36 92 24 90 22 78 C20 64 34 50 50 50 Z" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="2.5"/>' +
                toe(21, 40, 9, 12, -20) + toe(38, 22, 9, 13, -8) + toe(62, 22, 9, 13, 8) + toe(79, 40, 9, 12, 20);
        } },
        bolt: { label: 'Bolt', draw: function (c1, c2) {
            return '<polygon points="60,3 18,56 45,56 36,97 82,40 55,40 67,3" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="3" stroke-linejoin="round"/>';
        } },
        wings: { label: 'Wings', draw: function (c1, c2, t) {
            var wing = function (flip) {
                var s = flip ? 'transform="translate(100 0) scale(-1 1)"' : '';
                return '<g ' + s + '><path d="M40 44 C28 34 14 32 2 34 C10 38 14 40 18 42 C10 42 6 44 2 46 C12 48 18 49 22 50 C16 52 12 54 8 57 C20 58 30 57 40 54 Z" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="1.8" stroke-linejoin="round"/></g>';
            };
            return wing(false) + wing(true) + '<circle cx="50" cy="48" r="13" fill="' + c1 + '" stroke="' + c2 + '" stroke-width="2.4"/>' + centerText(t, c2, 11, 48);
        } }
    };

    var PATTERNS = {
        stripe: { label: 'Stripe' },
        dualstripe: { label: 'Dual stripe' },
        battenburg: { label: 'Battenburg' },
        sillitoe: { label: 'Sillitoe check' },
        chevron: { label: 'Chevrons' },
        hazard: { label: 'Hazard stripes' }
    };

    /* ── the box a sticker of this aspect uses inside a slot ── */
    function boxFor(aspect, slotW, slotH) {
        aspect = Math.max(0.05, Math.min(40, aspect || 1));
        var w, h;
        if (aspect >= slotW / slotH) { w = slotW; h = slotW / aspect; } else { h = slotH; w = slotH * aspect; }
        w = Math.max(1, Math.floor(w)); h = Math.max(1, Math.floor(h));
        return { x: Math.floor((slotW - w) / 2), y: Math.floor((slotH - h) / 2), w: w, h: h };
    }

    function el(tag, css, html) {
        var e = document.createElement(tag);
        if (css) e.style.cssText = css;
        if (html != null) e.innerHTML = html;
        return e;
    }

    function patternNode(spec, w, h) {
        var c1 = spec.color || '#FFFFFF', c2 = spec.color2 || '#0B1B3F';
        var rows = Math.max(1, Math.min(3, spec.rows || 2));
        var base = 'position:absolute;inset:0;';
        switch (spec.pattern) {
            case 'dualstripe':
                return el('div', base, '<div style="position:absolute;left:0;right:0;top:0;height:60%;background:' + c1 + '"></div>' +
                    '<div style="position:absolute;left:0;right:0;bottom:0;height:28%;background:' + c2 + '"></div>');
            case 'battenburg':
            case 'sillitoe': {
                var cell = h / rows;
                return el('div', base + 'background:conic-gradient(' + c1 + ' 25%, ' + c2 + ' 0 50%, ' + c1 + ' 0 75%, ' + c2 + ' 0);background-size:' + (cell * 2).toFixed(2) + 'px ' + (cell * 2).toFixed(2) + 'px;background-position:0 0;');
            }
            case 'chevron': {
                var s = Math.max(4, h * 0.34);
                var g = function (deg) { return 'repeating-linear-gradient(' + deg + 'deg,' + c1 + ' 0 ' + s.toFixed(1) + 'px,' + c2 + ' ' + s.toFixed(1) + 'px ' + (s * 2).toFixed(1) + 'px)'; };
                return el('div', base, '<div style="position:absolute;left:0;top:0;bottom:0;width:50%;background:' + g(45) + '"></div>' +
                    '<div style="position:absolute;right:0;top:0;bottom:0;width:50%;background:' + g(-45) + '"></div>');
            }
            case 'hazard': {
                var z = Math.max(4, h * 0.34);
                return el('div', base + 'background:repeating-linear-gradient(-45deg,' + c1 + ' 0 ' + z.toFixed(1) + 'px,' + c2 + ' ' + z.toFixed(1) + 'px ' + (z * 2).toFixed(1) + 'px);');
            }
            default:
                return el('div', base + 'background:' + c1 + ';');
        }
    }

    function fitText(node, w, h) {
        var layers = node.querySelectorAll('span');
        var size = h * 0.84;
        var apply = function (px) { for (var i = 0; i < layers.length; i++) layers[i].style.fontSize = px.toFixed(2) + 'px'; };
        apply(size);
        var front = layers[layers.length - 1];
        var width = front.getBoundingClientRect().width || front.scrollWidth;
        if (width > w * 0.97 && width > 0) apply(size * (w * 0.97) / width);
    }

    function textNode(spec, w, h) {
        var f = FONTS[spec.font] || FONTS.bahnschrift;
        var c1 = spec.color || '#FFFFFF', c2 = spec.color2 || '#0B1B3F';
        var common = 'position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);white-space:nowrap;line-height:1;' +
            'font-family:' + f.family + ';font-stretch:' + f.stretch + ';font-weight:' + (f.weight || spec.weight || 900) + ';' +
            'font-style:' + (spec.italic ? 'italic' : 'normal') + ';letter-spacing:' + (spec.spacing || 0) + 'em;padding-left:' + Math.max(0, spec.spacing || 0) + 'em;';
        var wrap = el('div', 'position:absolute;inset:0;overflow:hidden;');
        var stroke = spec.stroke || 0;
        if (stroke > 0) {
            // the outline is a second layer BEHIND the fill, so it never eats the letters
            wrap.appendChild(el('span', common + 'color:' + c2 + ';-webkit-text-stroke:' + (stroke * 2).toFixed(3) + 'em ' + c2 + ';', esc(spec.text)));
        }
        wrap.appendChild(el('span', common + 'color:' + c1 + ';', esc(spec.text)));
        return wrap;
    }

    /**
     * Draws a sticker into `host` (cleared first), sized w x h pixels.
     * spec: { kind: text|emblem|pattern|image, ... } as sanitised by the server.
     */
    function render(host, spec, w, h) {
        while (host.firstChild) host.removeChild(host.firstChild);
        host.style.width = w + 'px';
        host.style.height = h + 'px';
        if (!spec) return;
        var op = spec.opacity == null ? 1 : spec.opacity;
        var box = el('div', 'position:absolute;inset:0;opacity:' + op + ';');
        host.appendChild(box);
        if (spec.kind === 'text') {
            var node = textNode(spec, w, h);
            box.appendChild(node);
            fitText(node, w, h);
            host._fit = function () { fitText(node, w, h); };
        } else if (spec.kind === 'emblem') {
            var em = EMBLEMS[spec.emblem] || EMBLEMS.star7;
            var side = Math.min(w, h);
            // size in the style attribute too: a page stylesheet that sizes every svg
            // (the editor has one for its icons) would beat the width/height attributes
            box.innerHTML = '<svg viewBox="0 0 100 100" width="' + side + '" height="' + side + '" style="position:absolute;left:' + ((w - side) / 2) + 'px;top:' + ((h - side) / 2) + 'px;width:' + side + 'px;height:' + side + 'px;fill:#000;stroke:none;stroke-width:1;stroke-linecap:butt;stroke-linejoin:miter">' +
                em.draw(spec.color || '#F2C14E', spec.color2 || '#0B1B3F', spec.text || '') + '</svg>';
        } else if (spec.kind === 'pattern') {
            box.appendChild(patternNode(spec, w, h));
        } else if (spec.kind === 'image' && spec.url) {
            var src = resolveUrl(spec.url);
            // an uploaded image not here yet: nothing is drawn until it arrives
            if (!src) { host._waiting = uploadId(spec.url); return; }
            // no crossOrigin: pixels are only shown, never read, so any host works
            var img = el('img', 'position:absolute;inset:0;width:100%;height:100%;object-fit:contain;');
            img.referrerPolicy = 'no-referrer';
            img.draggable = false;
            img.src = src;
            box.appendChild(img);
        }
    }

    /* ── uploaded images: 'apxec:<id>' in a sticker, the data kept here ── */
    var IMAGES = {};
    function uploadId(url) {
        var m = /^apxec:([0-9a-f]{8,24})$/i.exec(String(url || ''));
        return m ? m[1].toLowerCase() : null;
    }
    function resolveUrl(url) {
        var id = uploadId(url);
        if (!id) return url;
        return IMAGES[id] || null;
    }

    root.ApexLivery = {
        FONTS: FONTS, EMBLEMS: EMBLEMS, PATTERNS: PATTERNS,
        render: render, boxFor: boxFor, esc: esc,
        images: IMAGES, uploadId: uploadId, resolveUrl: resolveUrl
    };
})(typeof window !== 'undefined' ? window : this);

/* APEX SPY, theme engine.
   Rebuilds the brand ramp from one hex (Config.laptop.theme.brand, or the
   player's own pick). Ink over the brand is chosen by WCAG contrast, never
   by a guessed threshold. */
window.SpyTheme = (function () {
    'use strict';
    var root = document.documentElement.style;
    var KEY = 'apex_spy-accent';

    function hexToRgb(hex) {
        var h = String(hex || '').replace('#', '');
        if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
        return { r: parseInt(h.slice(0, 2), 16), g: parseInt(h.slice(2, 4), 16), b: parseInt(h.slice(4, 6), 16) };
    }
    function rgbToHsl(c) {
        var r = c.r / 255, g = c.g / 255, b = c.b / 255;
        var max = Math.max(r, g, b), min = Math.min(r, g, b);
        var h = 0, s = 0, l = (max + min) / 2;
        if (max !== min) {
            var d = max - min;
            s = l > .5 ? d / (2 - max - min) : d / (max + min);
            if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
            else if (max === g) h = (b - r) / d + 2;
            else h = (r - g) / d + 4;
            h /= 6;
        }
        return { h: h * 360, s: s * 100, l: l * 100 };
    }
    function hslToHex(h, s, l) {
        h /= 360; s /= 100; l /= 100;
        var f = function (p, q, t) {
            if (t < 0) t += 1; if (t > 1) t -= 1;
            if (t < 1 / 6) return p + (q - p) * 6 * t;
            if (t < 1 / 2) return q;
            if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
            return p;
        };
        var r, g, b;
        if (s === 0) { r = g = b = l; }
        else {
            var q = l < .5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q;
            r = f(p, q, h + 1 / 3); g = f(p, q, h); b = f(p, q, h - 1 / 3);
        }
        var to = function (x) { return Math.round(x * 255).toString(16).padStart(2, '0'); };
        return '#' + to(r) + to(g) + to(b);
    }
    function rgba(hex, a) { var c = hexToRgb(hex); return 'rgba(' + c.r + ',' + c.g + ',' + c.b + ',' + a + ')'; }
    function luminance(hex) {
        var c = hexToRgb(hex);
        var f = function (v) { v /= 255; return v <= .03928 ? v / 12.92 : Math.pow((v + .055) / 1.055, 2.4); };
        return .2126 * f(c.r) + .7152 * f(c.g) + .0722 * f(c.b);
    }

    function applyBrand(hex) {
        if (!hex) return;
        var c = rgbToHsl(hexToRgb(hex));
        root.setProperty('--brand-500', hex);
        root.setProperty('--brand-600', hslToHex(c.h, c.s, Math.max(30, c.l - 9)));
        root.setProperty('--brand-400', hslToHex(c.h, c.s, Math.min(88, c.l + 9)));
        root.setProperty('--brand-300', hslToHex(c.h, Math.max(0, c.s - 10), Math.min(92, c.l + 18)));
        var L = luminance(hex);
        root.setProperty('--brand-ink', (1.05 / (L + .05)) >= ((L + .05) / .05) ? '#FFFFFF' : '#0B0E13');
        [['a06', .06], ['a10', .10], ['a15', .15], ['a25', .25], ['a40', .40], ['a60', .60]]
            .forEach(function (p) { root.setProperty('--brand-' + p[0], rgba(hex, p[1])); });
    }

    var PRESETS = ['#FFB020', '#38D9F5', '#3DDC84', '#F056B8', '#FF6B3D', '#B58CFF', '#E8E8E8'];

    function init(brand) {
        var saved = null;
        try { saved = localStorage.getItem(KEY); } catch (e) {}
        applyBrand(saved || brand || '#FFB020');
        return saved || brand || '#FFB020';
    }
    function pick(hex) {
        try { if (hex) localStorage.setItem(KEY, hex); else localStorage.removeItem(KEY); } catch (e) {}
        applyBrand(hex);
    }
    function current() {
        return getComputedStyle(document.documentElement).getPropertyValue('--brand-500').trim();
    }
    function css(name) { return getComputedStyle(document.documentElement).getPropertyValue(name).trim(); }

    return { init: init, pick: pick, applyBrand: applyBrand, current: current, css: css, rgba: rgba, PRESETS: PRESETS };
})();

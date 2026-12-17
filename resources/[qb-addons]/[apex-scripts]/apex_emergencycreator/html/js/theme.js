/* ============================================================
   APEX UI, THEME ENGINE
   Rebuilds the whole palette from TWO hex values: the brand colour
   and the base tone of the background.

   Minimal use:

       ApexTheme.init({
           brand: data.theme.brand,   // from Config.theme (Lua)
           bg:    data.theme.bg,
           prefix: 'myscript'         // localStorage namespace
       });

   Precedence applied by init(), weakest to strongest:
       Config.theme  ->  server override  ->  player choice
   ============================================================ */
window.ApexTheme = (function () {
    'use strict';

    var root = document.documentElement.style;
    var prefix = 'apex';

    /* ── Conversions ────────────────────────────────────────── */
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
    function hexToRgba(hex, a) { var c = hexToRgb(hex); return 'rgba(' + c.r + ',' + c.g + ',' + c.b + ',' + a + ')'; }

    /* ── Brand ramp ─────────────────────────────────────────────
       Fixed lightness per step, hue and saturation from the choice.
       That keeps 300/400 readable whatever the colour: 500 fills,
       400 and 300 write. */
    function applyBrand(hex) {
        if (!hex) return;
        var c = rgbToHsl(hexToRgb(hex));
        root.setProperty('--brand-500', hex);
        root.setProperty('--brand-600', hslToHex(c.h, c.s, 47));
        root.setProperty('--brand-400', hslToHex(c.h, c.s, 65));
        root.setProperty('--brand-300', hslToHex(c.h, c.s, 75));
        [['a06', .06], ['a10', .10], ['a15', .15], ['a25', .25], ['a40', .40]]
            .forEach(function (p) { root.setProperty('--brand-' + p[0], hexToRgba(hex, p[1])); });
    }

    /* ── Background ramp ────────────────────────────────────────
       The chosen hex is the BASE tone (--surface-1, the side rail
       level). The page background sits one step BELOW. Lightness is
       held between 3.5% and 12% and saturation capped at 50%, so no
       choice can break legibility. */
    function applyBackground(hex) {
        if (!hex) return;
        var c = rgbToHsl(hexToRgb(hex));
        var clamp = function (v, lo, hi) { return Math.max(lo, Math.min(hi, v)); };
        var base = clamp(c.l, 3.5, 12), sat = Math.min(c.s, 50);
        var set = function (name, dl) { root.setProperty(name, hslToHex(c.h, sat, clamp(base + dl, 0, 100))); };

        set('--surface-0', -3.5); set('--surface-1', 0);   set('--surface-2', 3);
        set('--surface-3', 7);    set('--surface-4', 11);  set('--surface-5', 15);
        set('--line-1', 5);       set('--line-2', 9.5);    set('--line-3', 15.5); set('--line-4', 23);
        // aliases: some selectors read --bg-*, others --surface-*
        set('--bg', -3.5); set('--bg-sidebar', 0); set('--bg-card', 3); set('--bg-raised', 7);
        set('--border', 5); set('--border-hi', 9.5);
    }

    /* ── Shell size and opacity ─────────────────────────────── */
    function applySize(size, selector) {
        var shell = document.querySelector(selector || '.apex-shell');
        if (!shell) return;
        shell.classList.remove('size-s', 'size-m', 'size-l', 'size-full');
        shell.classList.add('size-' + (size || 'm'));
    }
    function applyOpacity(pct) {
        pct = Math.max(55, Math.min(100, Math.round(Number(pct) || 100)));
        root.setProperty('--ui-opacity', (pct / 100).toFixed(2));
        return pct;
    }

    /* ── Presets ────────────────────────────────────────────────
       The first entry of each list is the Config.theme default. */
    var PRESET_COLORS = ['#1F5EFF', '#4E9CE5', '#34C77B', '#E5A93C', '#E5564B', '#A66DF0', '#F0B429', '#0BA5A4'];
    var PRESET_BGS    = ['#131314', '#0A0A0B', '#0F1218', '#101616', '#15110F', '#141019', '#0E1614', '#181613'];

    var ls = function (k) { try { return localStorage.getItem(prefix + '-theme-' + k); } catch (e) { return null; } };
    var save = function (k, v) { try { localStorage.setItem(prefix + '-theme-' + k, String(v)); } catch (e) {} };

    function init(opts) {
        opts = opts || {};
        if (opts.prefix) prefix = opts.prefix;
        applyBrand(ls('color') || opts.brand || '#1F5EFF');
        applyBackground(ls('bg') || opts.bg || '#131314');
        applySize(ls('size') || opts.size || 'm', opts.shell);
        applyOpacity(ls('opacity') || opts.opacity || 100);
    }

    return {
        init: init,
        applyBrand: applyBrand,
        applyBackground: applyBackground,
        applySize: applySize,
        applyOpacity: applyOpacity,
        save: save,
        read: ls,
        PRESET_COLORS: PRESET_COLORS,
        PRESET_BGS: PRESET_BGS,
        util: { hexToRgb: hexToRgb, rgbToHsl: rgbToHsl, hslToHex: hslToHex, hexToRgba: hexToRgba }
    };
})();

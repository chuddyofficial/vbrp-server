/* ============================================================
   Apex Minimap Studio: colorpicker.js
   ------------------------------------------------------------
   The studio's own colour picker.

   Why it exists: <input type="color"> opens the OPERATING SYSTEM
   dialog, and FiveM's CEF has none wired up. The swatch looks
   clickable and nothing happens. v1 used it for every colour in
   the studio (brush, text, shapes, zones, postals, theme tint), so
   in game none of them could actually be changed.

   What it adds on top of "working":
     * saturation/value square + hue strip + hex field
     * an eyedropper that samples the MAP (click anywhere on it)
     * recent colours (remembered per player), the colours already
       used in this map, and the studio presets

   API
     ApexColor.control(value, { onInput, onChange, title }) > button
         a swatch button that opens the picker; .setValue(hex)
     ApexColor.open(anchor, { value, onInput, onChange, title })
     ApexColor.close()   ApexColor.isOpen()
   ============================================================ */
'use strict';

window.ApexColor = (function () {

    const PRESETS = ['#FFFFFF', '#0A0A0B', '#1F5EFF', '#34C77B', '#F0556D',
        '#FFC53D', '#A66DF0', '#4E9CE5', '#FF7A3C', '#19B5A5', '#8B8B8C', '#E03A3A'];
    const MAX_RECENT = 12;

    const t = (k, f) => (window.App ? App.t(k, f) : f);

    /* ── colour maths ─────────────────────────────────────── */
    function norm(hex) {
        const m = /^#?([0-9a-f]{6}|[0-9a-f]{3})$/i.exec(String(hex || '').trim());
        if (!m) { return null; }
        let h = m[1];
        if (h.length === 3) { h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2]; }
        return '#' + h.toUpperCase();
    }
    function hexToRgb(hex) {
        const v = parseInt(norm(hex).slice(1), 16);
        return { r: (v >> 16) & 255, g: (v >> 8) & 255, b: v & 255 };
    }
    function rgbToHex(r, g, b) {
        return '#' + [r, g, b].map(v => Math.max(0, Math.min(255, Math.round(v)))
            .toString(16).padStart(2, '0')).join('').toUpperCase();
    }
    function rgbToHsv(r, g, b) {
        r /= 255; g /= 255; b /= 255;
        const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min;
        let h = 0;
        if (d) {
            if (max === r) { h = ((g - b) / d) % 6; }
            else if (max === g) { h = (b - r) / d + 2; }
            else { h = (r - g) / d + 4; }
            h *= 60; if (h < 0) { h += 360; }
        }
        return { h, s: max ? d / max : 0, v: max };
    }
    function hsvToRgb(h, s, v) {
        const c = v * s, x = c * (1 - Math.abs((h / 60) % 2 - 1)), m = v - c;
        let r = 0, g = 0, b = 0;
        if (h < 60) { r = c; g = x; } else if (h < 120) { r = x; g = c; }
        else if (h < 180) { g = c; b = x; } else if (h < 240) { g = x; b = c; }
        else if (h < 300) { r = x; b = c; } else { r = c; b = x; }
        return { r: (r + m) * 255, g: (g + m) * 255, b: (b + m) * 255 };
    }

    /* ── recent colours (per player, via App prefs) ───────── */
    function recent() {
        const p = window.App && App.prefs ? App.prefs() : null;
        return (p && Array.isArray(p.recentColors)) ? p.recentColors.filter(norm).slice(0, MAX_RECENT) : [];
    }
    function pushRecent(hex) {
        hex = norm(hex);
        if (!hex || !window.App || !App.setPref) { return; }
        const list = [hex].concat(recent().filter(c => c !== hex)).slice(0, MAX_RECENT);
        App.setPref('recentColors', list);
    }

    /* ── the popover ──────────────────────────────────────── */
    let pop = null;          // { el, opts, hsv, start, anchor, picking }

    function isOpen() { return !!pop; }

    function close(commit) {
        if (!pop) { return; }
        const p = pop;
        pop = null;
        document.removeEventListener('mousedown', p.onOutside, true);
        window.removeEventListener('keydown', p.onKey, true);
        window.removeEventListener('resize', p.onResize);
        if (p.el.parentNode) { p.el.parentNode.removeChild(p.el); }
        if (p.anchor) { p.anchor.classList.remove('open'); }
        if (window.Editor && Editor.cancelPick) { Editor.cancelPick(); }
        const hex = currentHex(p);
        if (commit === false) {
            if (p.opts.onCancel) { p.opts.onCancel(p.start); }
            return;
        }
        if (hex !== p.start) {
            pushRecent(hex);
            if (p.opts.onChange) { p.opts.onChange(hex); }
        }
    }

    function currentHex(p) {
        const c = hsvToRgb(p.hsv.h, p.hsv.s, p.hsv.v);
        return rgbToHex(c.r, c.g, c.b);
    }

    function swatchRow(label, colors, onPick) {
        if (!colors.length) { return ''; }
        return `<div class="cp-row-label">${label}</div>
            <div class="cp-swatches">${colors.map(c =>
                `<button type="button" class="cp-sw" data-c="${c}" style="background:${c}" title="${c}"></button>`).join('')}</div>`;
    }

    function render(p) {
        const hex = currentHex(p);
        const hueRgb = hsvToRgb(p.hsv.h, 1, 1);
        const sq = p.el.querySelector('.cp-sv');
        sq.style.backgroundColor = rgbToHex(hueRgb.r, hueRgb.g, hueRgb.b);
        const th = p.el.querySelector('.cp-sv-thumb');
        th.style.left = (p.hsv.s * 100) + '%';
        th.style.top = ((1 - p.hsv.v) * 100) + '%';
        th.style.background = hex;
        p.el.querySelector('.cp-hue-thumb').style.left = (p.hsv.h / 360 * 100) + '%';
        p.el.querySelector('.cp-preview').style.background = hex;
        const input = p.el.querySelector('.cp-hex');
        if (document.activeElement !== input) { input.value = hex; }
    }

    function emitInput(p) {
        render(p);
        if (p.opts.onInput) { p.opts.onInput(currentHex(p)); }
    }

    function setFromHex(p, hex, live) {
        hex = norm(hex);
        if (!hex) { return; }
        const c = hexToRgb(hex);
        const hsv = rgbToHsv(c.r, c.g, c.b);
        // keep the hue when the colour has none (grey/black/white), so the
        // square does not jump back to red under the player's cursor
        if (hsv.s === 0 || hsv.v === 0) { hsv.h = p.hsv.h; }
        p.hsv = hsv;
        if (live) { emitInput(p); } else { render(p); }
    }

    function dragIn(el, onMove) {
        el.addEventListener('mousedown', (e) => {
            if (e.button !== 0) { return; }
            e.preventDefault();
            const move = (ev) => {
                const r = el.getBoundingClientRect();
                onMove(Math.max(0, Math.min(1, (ev.clientX - r.left) / r.width)),
                       Math.max(0, Math.min(1, (ev.clientY - r.top) / r.height)));
            };
            const up = () => {
                window.removeEventListener('mousemove', move);
                window.removeEventListener('mouseup', up);
            };
            window.addEventListener('mousemove', move);
            window.addEventListener('mouseup', up);
            move(e);
        });
    }

    function place(p) {
        const r = p.anchor.getBoundingClientRect();
        const w = p.el.offsetWidth, h = p.el.offsetHeight;
        let x = r.left, y = r.bottom + 6;
        if (y + h > window.innerHeight - 8) { y = Math.max(8, r.top - h - 6); }
        x = Math.max(8, Math.min(window.innerWidth - w - 8, x));
        p.el.style.left = x + 'px';
        p.el.style.top = y + 'px';
    }

    function open(anchor, opts) {
        close();
        opts = opts || {};
        const start = norm(opts.value) || '#FFFFFF';
        const el = document.createElement('div');
        el.className = 'cp-pop';
        const used = (window.Editor && Editor.usedColors) ? Editor.usedColors().filter(c => PRESETS.indexOf(c) < 0).slice(0, 12) : [];
        el.innerHTML = `
            ${opts.title ? `<div class="cp-title">${opts.title}</div>` : ''}
            <div class="cp-sv"><div class="cp-sv-w"></div><div class="cp-sv-b"></div><span class="cp-sv-thumb"></span></div>
            <div class="cp-hue"><span class="cp-hue-thumb"></span></div>
            <div class="cp-main">
                <span class="cp-preview"></span>
                <input class="cp-hex input mono" type="text" maxlength="7" spellcheck="false" autocomplete="off">
                <button type="button" class="cp-pick btn-icon sm" data-tip="${t('cp_pick_tip', 'Pick a colour from the map')}">
                    <i class="fa-solid fa-eye-dropper"></i></button>
            </div>
            ${swatchRow(t('cp_recent', 'Recent'), recent())}
            ${swatchRow(t('cp_used', 'In this map'), used)}
            ${swatchRow(t('cp_presets', 'Presets'), PRESETS)}`;
        document.body.appendChild(el);
        if (anchor) { anchor.classList.add('open'); }

        const c = hexToRgb(start);
        const p = pop = { el, opts, anchor, start, hsv: rgbToHsv(c.r, c.g, c.b), picking: false };

        dragIn(el.querySelector('.cp-sv'), (x, y) => { p.hsv.s = x; p.hsv.v = 1 - y; emitInput(p); });
        dragIn(el.querySelector('.cp-hue'), (x) => { p.hsv.h = Math.min(359.9, x * 360); emitInput(p); });

        const hexIn = el.querySelector('.cp-hex');
        hexIn.addEventListener('input', () => { if (norm(hexIn.value)) { setFromHex(p, hexIn.value, true); } });
        hexIn.addEventListener('keydown', (e) => {
            e.stopPropagation();                 // tool shortcuts must not fire here
            if (e.key === 'Enter') { e.preventDefault(); setFromHex(p, hexIn.value, true); close(); }
        });
        hexIn.addEventListener('blur', () => { hexIn.value = currentHex(p); });

        el.querySelectorAll('.cp-sw').forEach(b => b.addEventListener('click', () => {
            setFromHex(p, b.dataset.c, true);
        }));

        // eyedropper: the popover steps aside, the NEXT click on the map
        // samples the colour there, and the popover comes back with it
        const pickBtn = el.querySelector('.cp-pick');
        if (!window.Editor || !Editor.requestPick || opts.pick === false) {
            pickBtn.hidden = true;
        } else {
            pickBtn.addEventListener('click', () => {
                p.picking = true;
                el.classList.add('picking');
                if (window.App) { App.toast(t('cp_pick_hint', 'Click anywhere on the map to take its colour, Esc cancels'), 'info'); }
                Editor.requestPick((hex) => {
                    if (pop !== p) { return; }
                    p.picking = false;
                    el.classList.remove('picking');
                    if (hex) { setFromHex(p, hex, true); }
                });
            });
        }

        p.onOutside = (e) => {
            if (p.picking) { return; }               // the click belongs to the map
            if (el.contains(e.target) || (anchor && anchor.contains(e.target))) { return; }
            close();
        };
        p.onKey = (e) => {
            if (e.key !== 'Escape') { return; }
            e.preventDefault();
            e.stopImmediatePropagation();
            if (p.picking) {
                p.picking = false;
                el.classList.remove('picking');
                if (window.Editor && Editor.cancelPick) { Editor.cancelPick(); }
                return;
            }
            // Esc = throw the change away and put the start colour back
            setFromHex(p, p.start, true);
            close(false);
        };
        p.onResize = () => { if (pop === p && anchor) { place(p); } };
        setTimeout(() => {
            if (pop !== p) { return; }
            document.addEventListener('mousedown', p.onOutside, true);
        }, 0);
        window.addEventListener('keydown', p.onKey, true);
        window.addEventListener('resize', p.onResize);

        render(p);
        if (anchor) { place(p); }
        return el;
    }

    /* ── a ready-made swatch control ──────────────────────── */
    function control(value, opts) {
        opts = opts || {};
        let cur = norm(value) || '#FFFFFF';
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'cp-btn';
        btn.innerHTML = `<span class="cp-btn-sw"></span><span class="cp-btn-hex mono"></span>`;
        const paint = () => {
            btn.querySelector('.cp-btn-sw').style.background = cur;
            btn.querySelector('.cp-btn-hex').textContent = cur;
        };
        paint();
        btn.addEventListener('click', (e) => {
            e.stopPropagation();
            if (pop && pop.anchor === btn) { close(); return; }
            open(btn, {
                value: cur, title: opts.title,
                onInput: (hex) => { cur = hex; paint(); if (opts.onInput) { opts.onInput(hex); } },
                onChange: (hex) => { cur = hex; paint(); if (opts.onChange) { opts.onChange(hex); } },
                onCancel: (hex) => { cur = hex; paint(); if (opts.onCancel) { opts.onCancel(hex); } },
            });
        });
        btn.setValue = (hex) => {
            const n = norm(hex);
            if (!n || (pop && pop.anchor === btn)) { return; }   // never under the player's hands
            cur = n; paint();
        };
        btn.getValue = () => cur;
        return btn;
    }

    // the element the open popover belongs to (so a panel that is about to
    // rebuild itself can close a picker hanging off one of its controls)
    function anchorEl() { return pop ? pop.anchor : null; }

    return { open, close, isOpen, anchorEl, control, pushRecent, norm, PRESETS };
})();

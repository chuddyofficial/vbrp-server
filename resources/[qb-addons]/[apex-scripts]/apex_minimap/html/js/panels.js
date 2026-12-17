/* ============================================================
   Apex Minimap Studio: panels.js
   ------------------------------------------------------------
   Everything around the canvas: tool rail wiring, contextual
   tool options, layers dock + inspector, themes, projects,
   export, the live manager modal, statusbar readouts.
   ============================================================ */
'use strict';

(function () {

    const $ = (sel) => document.querySelector(sel);
    const $$ = (sel) => Array.from(document.querySelectorAll(sel));

    let currentProject = { id: null, name: '' };
    let booted = false;

    /* ════════ CUSTOM SELECT ════════
       The native <select> popup is drawn by Chromium, not by us, so it
       never matches the studio. Every select is hidden (it stays in the
       DOM as the value/event source) and driven by a styled button + a
       floating menu appended to <body>: position:fixed, so no scroll
       container can clip it. A MutationObserver picks up selects that
       are built later (modals, dynamically-filled pickers) on its own. */

    let openCsel = null;   // { close } of the menu currently open

    function closeCsel() {
        if (openCsel) { openCsel.close(); openCsel = null; }
    }

    function mk(tag, cls, text) {
        const n = document.createElement(tag);
        if (cls) { n.className = cls; }
        if (text != null) { n.textContent = text; }
        return n;
    }

    function enhanceSelect(select) {
        if (!select || select.dataset.csel || !select.parentNode) { return; }
        select.dataset.csel = '1';

        const wrap = mk('div', 'csel');
        select.parentNode.insertBefore(wrap, select);
        wrap.appendChild(select);
        select.classList.add('csel-native');
        // the native select carried the sizing classes/inline height; the
        // button replaces it visually, so hand those over to the wrapper
        if (select.style.width) { wrap.style.width = select.style.width; }

        const btn = mk('button', 'csel-btn');
        btn.type = 'button';
        const label = mk('span', 'csel-label');
        const caret = mk('i', 'fa-solid fa-chevron-down csel-caret');
        btn.appendChild(label);
        btn.appendChild(caret);
        wrap.appendChild(btn);

        // Font pickers preview each face in its own typeface.
        const isFontPicker = select.id === 'ps-font' || select.dataset.fontpicker === '1';

        const optText = () => {
            const o = select.options[select.selectedIndex];
            return o ? o.textContent : '';
        };
        const syncLabel = () => {
            label.textContent = optText();
            if (isFontPicker) { label.style.fontFamily = `'${optText()}', 'Inter', sans-serif`; }
        };
        syncLabel();

        function openMenu() {
            closeCsel();
            const menu = mk('div', 'csel-menu' + (isFontPicker ? ' font-preview' : ''));
            Array.prototype.forEach.call(select.options, (opt, i) => {
                const it = mk('button', 'csel-item' + (i === select.selectedIndex ? ' active' : ''));
                it.type = 'button';
                const lbl = mk('span', 'csel-item-label', opt.textContent);
                if (isFontPicker) { lbl.style.fontFamily = `'${opt.value || opt.textContent}', 'Inter', sans-serif`; }
                it.appendChild(lbl);
                it.addEventListener('click', (e) => {
                    e.stopPropagation();
                    if (select.selectedIndex !== i) {
                        select.selectedIndex = i;
                        select.dispatchEvent(new Event('change', { bubbles: true }));
                    }
                    syncLabel();
                    closeCsel();
                });
                menu.appendChild(it);
            });
            document.body.appendChild(menu);

            // fixed-position, clamped to the viewport, flips up when the
            // list would run off the bottom
            const r = btn.getBoundingClientRect();
            menu.style.minWidth = r.width + 'px';
            const mh = menu.offsetHeight, mw = menu.offsetWidth;
            const below = window.innerHeight - r.bottom;
            const top = (mh <= below || below >= r.top) ? (r.bottom + 4) : Math.max(6, r.top - mh - 4);
            const left = Math.min(r.left, window.innerWidth - mw - 6);
            menu.style.top = top + 'px';
            menu.style.left = Math.max(6, left) + 'px';
            const act = menu.querySelector('.csel-item.active');
            if (act && act.scrollIntoView) { act.scrollIntoView({ block: 'nearest' }); }

            btn.classList.add('open');
            const onDoc = (e) => {
                if (!menu.contains(e.target) && !btn.contains(e.target)) { closeCsel(); }
            };
            const onScroll = () => closeCsel();
            setTimeout(() => document.addEventListener('mousedown', onDoc, true), 0);
            window.addEventListener('scroll', onScroll, true);

            openCsel = {
                close: () => {
                    document.removeEventListener('mousedown', onDoc, true);
                    window.removeEventListener('scroll', onScroll, true);
                    if (menu.parentNode) { menu.parentNode.removeChild(menu); }
                    btn.classList.remove('open');
                },
            };
        }

        btn.addEventListener('click', (e) => {
            e.stopPropagation();
            if (openCsel) { closeCsel(); return; }
            openMenu();
        });
        // stay in sync when CODE (not the user) changes the value…
        select.addEventListener('change', syncLabel);
        // …and when code rebuilds the <option> list (the font and Cayo
        // pickers are filled after boot).
        if (typeof MutationObserver === 'function') {
            new MutationObserver(syncLabel).observe(select, { childList: true });
        }
    }

    function enhanceSelects(root) {
        (root || document).querySelectorAll('select:not([data-csel])').forEach(enhanceSelect);
    }

    function watchSelects() {
        enhanceSelects(document);
        if (typeof MutationObserver !== 'function') { return; }
        new MutationObserver((muts) => {
            for (const m of muts) {
                for (const n of m.addedNodes) {
                    if (n.nodeType !== 1) { continue; }
                    if (n.tagName === 'SELECT') { enhanceSelect(n); }
                    else if (n.querySelectorAll) { enhanceSelects(n); }
                }
            }
        }).observe(document.body, { childList: true, subtree: true });
    }

    /* ════════ BOOT ════════ */

    document.addEventListener('apex:boot', async () => {
        const first = !booted;
        if (!booted) {
            booted = true;
            await Editor.boot();
            bindAll();
            // autosave: a light tick; the real cadence is autosaveSeconds
            setInterval(autosaveTick, 15000);
            document.dispatchEvent(new CustomEvent('apex:studio-ready'));
        }
        syncCanvasTitle();
        // the export name the player typed survives closing the studio
        // (v1 put the config default back on every open)
        const nameIn = $('#export-name');
        if (first || !nameIn.value) {
            nameIn.value = App.prefs().exportName || App.state.config.exportName || 'my_minimap';
        }
        loadMaps();
        renderThemeCards();
        renderToolOptions();
        renderLayers();
        updateExportNote();
        refreshProjects();
        if (first) {
            setProjectName(currentProject.name);
            // the "what's new" window first; recovery right after it
            maybeShowWhatsNew();
            setTimeout(() => {
                if (App.modalOpen()) {
                    // wait for the player to close the first window
                    const wait = setInterval(() => {
                        if (!App.modalOpen()) { clearInterval(wait); checkRecovery(); }
                    }, 400);
                } else { checkRecovery(); }
            }, 600);
        }
    });

    function syncCanvasTitle() {
        const d = Editor.dims();
        const m = mapsCatalog.find(x => x.id === Editor.currentMap);
        $('#canvas-title').textContent = (m && m.cayo)
            ? m.label
            : `Los Santos  ${d.COLS * d.FULL_TILE}×${d.ROWS * d.FULL_TILE}`;
    }

    document.addEventListener('apex:open', () => {
        // The NUI page is never reloaded. Closing the studio only hides
        // #app: so any rail the player expanded would still be expanded
        // the next time they open it. The tool rail always starts closed.
        const ws = $('.workspace');
        if (ws) { ws.classList.add('rail-collapsed'); }
        if (booted) {
            Editor.resizeView();
            Editor.zoomFit();
        }
    });

    /* ════════ TOOL RAIL ════════ */

    function bindRail() {
        $$('#tool-rail .tool-btn[data-tool]').forEach(btn => {
            btn.addEventListener('click', () => Editor.setTool(btn.dataset.tool));
        });
        $('#rail-collapse').addEventListener('click', () => {
            $('.workspace').classList.toggle('rail-collapsed');
            setTimeout(Editor.resizeView, 200);
        });
        $('#btn-undo').addEventListener('click', Editor.undo);
        $('#btn-redo').addEventListener('click', Editor.redo);
        Editor.onEvent('history', updateUndoButtons);
        updateUndoButtons();
        Editor.onEvent('tool', renderToolOptions);
    }

    function updateUndoButtons() {
        $('#btn-undo').disabled = !Editor.canUndo();
        $('#btn-redo').disabled = !Editor.canRedo();
    }

    /* ════════ TOOL OPTIONS BAR ════════ */

    const T = (k, f) => App.t(k, f);

    const SWATCHES = ['#FFFFFF', '#0A0A0B', '#1F5EFF', '#34C77B', '#F0556D',
        '#FFC53D', '#A66DF0', '#4E9CE5', '#FF7A3C', '#19B5A5'];

    // Faces the player can paint onto the map (loaded from Google Fonts in
    // index.html: the UI itself uses the self-hosted Geist).
    const FONTS = ['Inter', 'Outfit', 'Oswald', 'Bebas Neue', 'Anton', 'Montserrat',
        'Roboto Condensed', 'Permanent Marker', 'Righteous', 'Archivo Black', 'Teko'];

    function optLabel(text) {
        const l = document.createElement('span');
        l.className = 'opt-label';
        l.textContent = text;
        return l;
    }

    function optSlider(label, min, max, val, unit, oninput, step) {
        const wrap = document.createElement('div');
        wrap.className = 'opt-group';
        wrap.innerHTML = `
            <span class="opt-label"></span>
            <input type="range" min="${min}" max="${max}" step="${step || 1}" value="${val}">
            <span class="opt-val mono">${val}${unit}</span>`;
        wrap.querySelector('.opt-label').textContent = label;
        const range = wrap.querySelector('input');
        const out = wrap.querySelector('.opt-val');
        range.addEventListener('input', () => {
            out.textContent = range.value + unit;
            oninput(Number(range.value));
        });
        return wrap;
    }

    // The studio's own colour picker. <input type=color> is dead in CEF.
    function optColor(label, val, oninput) {
        const wrap = document.createElement('div');
        wrap.className = 'opt-group';
        wrap.appendChild(optLabel(label));
        wrap.appendChild(ApexColor.control(val, { onInput: oninput, onChange: oninput, onCancel: oninput, title: label }));
        return wrap;
    }

    function optSwatches(get, set) {
        const wrap = document.createElement('div');
        wrap.className = 'opt-group swatch-row';
        for (const c of SWATCHES) {
            const sw = document.createElement('button');
            sw.className = 'swatch' + (get() === c ? ' active' : '');
            sw.style.background = c;
            sw.title = c;
            sw.addEventListener('click', () => {
                set(c);
                renderToolOptions();
            });
            wrap.appendChild(sw);
        }
        return wrap;
    }

    function optSeg(items, get, set) {
        const wrap = document.createElement('div');
        wrap.className = 'seg-group';
        for (const it of items) {
            const btn = document.createElement('button');
            btn.className = 'seg-btn' + (get() === it.v ? ' active' : '');
            btn.innerHTML = it.icon ? `<i class="${it.icon}"></i>` : '';
            if (it.label) {
                const sp = document.createElement('span');
                sp.textContent = it.label;
                btn.appendChild(sp);
            }
            if (it.tip) { btn.setAttribute('data-tip', it.tip); }
            btn.addEventListener('click', () => {
                set(it.v);
                wrap.querySelectorAll('.seg-btn').forEach(x => x.classList.remove('active'));
                btn.classList.add('active');
            });
            wrap.appendChild(btn);
        }
        return wrap;
    }

    function optToggle(label, get, set, icon) {
        const t = document.createElement('label');
        t.className = 'toggle-chip';
        t.innerHTML = `<input type="checkbox" ${get() ? 'checked' : ''}>${icon ? `<i class="${icon}"></i>` : ''}<span></span>`;
        t.querySelector('span').textContent = label;
        t.querySelector('input').addEventListener('change', (e) => set(e.target.checked));
        return t;
    }

    function optHint(text) {
        const h = document.createElement('span');
        h.className = 'opt-label opt-hint';
        h.textContent = text;
        return h;
    }

    const DASH_ITEMS = () => [
        { v: 'solid', icon: 'fa-solid fa-minus', tip: T('dash_solid', 'Solid') },
        { v: 'dash', icon: 'fa-solid fa-grip-lines', tip: T('dash_dash', 'Dashed') },
        { v: 'dot', icon: 'fa-solid fa-ellipsis', tip: T('dash_dot', 'Dotted') },
    ];
    const PATTERN_ITEMS = () => [
        { v: 'solid', icon: 'fa-solid fa-square', tip: T('pattern_solid', 'Solid fill') },
        { v: 'hatch', icon: 'fa-solid fa-bars-staggered', tip: T('pattern_hatch', 'Hatched') },
        { v: 'cross', icon: 'fa-solid fa-hashtag', tip: T('pattern_cross', 'Cross-hatched') },
        { v: 'dots', icon: 'fa-solid fa-braille', tip: T('pattern_dots', 'Dots') },
    ];

    function renderToolOptions() {
        const bar = $('#tool-options');
        bar.innerHTML = '';
        const tool = Editor.tool;
        const B = Editor.brush;

        if (tool === 'brush') {
            bar.appendChild(optSeg([
                { v: 'normal', icon: 'fa-solid fa-paintbrush', tip: T('brush_normal', 'Brush') },
                { v: 'marker', icon: 'fa-solid fa-marker', tip: T('brush_marker', 'Marker (see-through)') },
            ], () => B.mode, v => B.mode = v));
            bar.appendChild(optSlider(T('opt_size', 'Size'), 2, 220, B.size, 'px', v => { B.size = v; Editor.requestDraw(); }));
            bar.appendChild(optSlider(T('opt_opacity', 'Opacity'), 5, 100, Math.round(B.opacity * 100), '%', v => B.opacity = v / 100));
            bar.appendChild(optColor(T('opt_color', 'Colour'), B.color, v => B.color = v));
            bar.appendChild(optSwatches(() => B.color, v => B.color = v));
        } else if (tool === 'eraser') {
            bar.appendChild(optSlider(T('opt_size', 'Size'), 2, 260, B.size, 'px', v => { B.size = v; Editor.requestDraw(); }));
        } else if (tool === 'fill') {
            bar.appendChild(optColor(T('opt_color', 'Colour'), B.color, v => B.color = v));
            bar.appendChild(optSwatches(() => B.color, v => B.color = v));
            bar.appendChild(optSlider(T('opt_opacity', 'Opacity'), 5, 100, Math.round(B.opacity * 100), '%', v => B.opacity = v / 100));
            bar.appendChild(optSlider(T('opt_tolerance', 'Tolerance'), 4, 96, Editor.fillOpts.tolerance, '', v => Editor.fillOpts.tolerance = v));
        } else if (tool === 'picker') {
            bar.appendChild(optHint(T('picker_hint', 'Click the map to take a colour. It becomes the colour of every drawing tool')));
        } else if (tool === 'zone') {
            const Z = Editor.zoneOpts;
            bar.appendChild(optSeg([
                { v: 'rect', icon: 'fa-regular fa-square', tip: T('kind_rect', 'Rectangle') },
                { v: 'ellipse', icon: 'fa-regular fa-circle', tip: T('kind_ellipse', 'Ellipse') },
                { v: 'poly', icon: 'fa-solid fa-draw-polygon', tip: T('kind_poly', 'Polygon') },
            ], () => Z.kind, v => { Z.kind = v; renderToolOptions(); }));
            bar.appendChild(optColor(T('opt_color', 'Colour'), Z.color, v => Z.color = v));
            bar.appendChild(optSlider(T('opt_opacity', 'Opacity'), 5, 95, Math.round(Z.opacity * 100), '%', v => Z.opacity = v / 100));
            bar.appendChild(optSeg(PATTERN_ITEMS(), () => Z.pattern, v => Z.pattern = v));
            bar.appendChild(optToggle(T('opt_border', 'Border'), () => Z.stroke, v => Z.stroke = v));
            if (Z.kind === 'poly') {
                bar.appendChild(optHint(T('zone_poly_hint', 'Click corners, click the first point or Enter to close, Esc cancels')));
            } else {
                bar.appendChild(optHint(T('shift_square_hint', 'Shift = square / circle')));
            }
        } else if (tool === 'shape') {
            const S = Editor.shapeOpts;
            bar.appendChild(optSeg([
                { v: 'rect', icon: 'fa-regular fa-square', tip: T('kind_rect', 'Rectangle') },
                { v: 'ellipse', icon: 'fa-regular fa-circle', tip: T('kind_ellipse', 'Ellipse') },
                { v: 'line', icon: 'fa-solid fa-slash', tip: T('kind_line', 'Line') },
                { v: 'arrow', icon: 'fa-solid fa-arrow-right-long', tip: T('kind_arrow', 'Arrow') },
            ], () => S.kind, v => { S.kind = v; renderToolOptions(); }));
            bar.appendChild(optColor(T('opt_stroke', 'Stroke'), S.stroke, v => S.stroke = v));
            bar.appendChild(optSlider(T('opt_width', 'Width'), 1, 40, S.width, 'px', v => S.width = v));
            bar.appendChild(optSeg(DASH_ITEMS(), () => S.dash, v => S.dash = v));
            if (S.kind === 'rect' || S.kind === 'ellipse') {
                bar.appendChild(optToggle(T('opt_fill', 'Fill'), () => S.fill, v => { S.fill = v; renderToolOptions(); }));
                if (S.fill) { bar.appendChild(optColor(T('opt_fill', 'Fill'), S.fillColor, v => S.fillColor = v)); }
            }
            if (S.kind === 'rect') {
                bar.appendChild(optSlider(T('opt_radius', 'Corners'), 0, 80, S.radius, 'px', v => S.radius = v));
            }
            if (S.kind === 'arrow') {
                bar.appendChild(optSeg([
                    { v: 'end', icon: 'fa-solid fa-arrow-right-long', tip: T('heads_end', 'Head at the end') },
                    { v: 'both', icon: 'fa-solid fa-arrows-left-right', tip: T('heads_both', 'Heads at both ends') },
                ], () => S.heads, v => S.heads = v));
            }
            bar.appendChild(optHint(S.kind === 'line' || S.kind === 'arrow'
                ? T('shift_angle_hint', 'Shift = straight (45° steps)')
                : T('shift_square_hint', 'Shift = square / circle')));
        } else if (tool === 'text') {
            const TO = Editor.textOpts;
            const sel = document.createElement('div');
            sel.className = 'opt-group';
            sel.appendChild(optLabel(T('opt_font', 'Font')));
            const select = document.createElement('select');
            select.className = 'input mono';
            select.style.width = '170px';
            select.style.height = '28px';
            select.dataset.fontpicker = '1';
            select.innerHTML = FONTS.map(f => `<option ${f === TO.font ? 'selected' : ''}>${f}</option>`).join('');
            select.addEventListener('change', (e) => TO.font = e.target.value);
            sel.appendChild(select);
            bar.appendChild(sel);
            bar.appendChild(optSlider(T('opt_size', 'Size'), 14, 300, TO.size, 'px', v => TO.size = v));
            bar.appendChild(optColor(T('opt_color', 'Colour'), TO.color, v => TO.color = v));
            bar.appendChild(optToggle(T('opt_bold', 'Bold'), () => TO.bold, v => TO.bold = v, 'fa-solid fa-bold'));
            bar.appendChild(optToggle(T('opt_italic', 'Italic'), () => TO.italic, v => TO.italic = v, 'fa-solid fa-italic'));
            bar.appendChild(optToggle(T('opt_upper', 'CAPS'), () => TO.upper, v => TO.upper = v));
        } else if (tool === 'blip') {
            const BO = Editor.blipOpts;
            // sprite picker: opens the searchable grid of REAL GTA blips
            const sp = document.createElement('div');
            sp.className = 'opt-group';
            const spBtn = document.createElement('button');
            spBtn.className = 'btn btn-ghost blip-pick-btn';
            spBtn.innerHTML = `<span class="blip-pick-preview"></span><span class="blip-pick-name"></span>`;
            const syncPickBtn = () => {
                const prev = spBtn.querySelector('.blip-pick-preview');
                const nm = spBtn.querySelector('.blip-pick-name');
                if (BO.img) {
                    prev.innerHTML = `<img src="${escapeHtml(Editor.blipSrc(BO.img))}" alt="">`;
                    nm.textContent = BO.name || ('#' + BO.sprite);
                } else {
                    prev.innerHTML = `<span class="blip-cell-glyph">${escapeHtml(BO.glyph || '')}</span>`;
                    nm.textContent = BO.name || 'Pin';
                }
            };
            syncPickBtn();
            spBtn.addEventListener('click', () => openBlipPicker(BO, syncPickBtn));
            sp.appendChild(optLabel(T('opt_blip', 'Blip')));
            sp.appendChild(spBtn);
            bar.appendChild(sp);
            // colour swatches (GTA blip colours)
            const cw = document.createElement('div');
            cw.className = 'opt-group swatch-row';
            for (const c of Editor.BLIP_COLORS) {
                const sw = document.createElement('button');
                sw.className = 'swatch' + (c.id === BO.color ? ' active' : '');
                sw.style.background = c.hex;
                sw.title = c.name;
                sw.addEventListener('click', () => {
                    BO.color = c.id; BO.colorHex = c.hex;
                    cw.querySelectorAll('.swatch').forEach(x => x.classList.remove('active'));
                    sw.classList.add('active');
                });
                cw.appendChild(sw);
            }
            bar.appendChild(cw);
            bar.appendChild(optSlider(T('opt_size', 'Size'), 24, 120, BO.size, 'px', v => BO.size = v));
            bar.appendChild(optHint(T('blip_hint', 'Click to place, drag to move, exports a blips script')));
        } else if (tool === 'postalmove') {
            bar.appendChild(optHint(T('postal_drag_hint', 'Drag anywhere on the map to move the whole postal set')));
        } else if (tool === 'ext') {
            bar.appendChild(optHint(T('ext_draw_hint', 'Drag on the map to mark the area the add-on covers')));
        }

        bar.classList.toggle('open', bar.children.length > 0);
    }

    /* ════════ LAYERS DOCK ════════ */

    const LAYER_ICONS = { paint: 'fa-solid fa-paintbrush', text: 'fa-solid fa-font', shape: 'fa-solid fa-shapes', zone: 'fa-solid fa-vector-square', image: 'fa-regular fa-image', blip: 'fa-solid fa-location-dot', postals: 'fa-solid fa-signs-post' };

    const TYPE_LABELS = () => ({
        paint: T('type_paint', 'Paint'), text: T('type_text', 'Text'), shape: T('type_shape', 'Shape'),
        zone: T('type_zone', 'Zone'), image: T('type_image', 'Image'), blip: T('type_blip', 'Blip'),
        postals: T('type_postals', 'Postal codes'),
    });
    const typeLabel = (type) => TYPE_LABELS()[type] || type;

    /* Cache das miniaturas. Cada `renderLayers` desenhava um canvas + um
       toDataURL POR LINHA: e a lista é reconstruída a cada traço, a cada
       reordenação, a cada mudança de camada. A assinatura cobre TUDO o que
       muda o aspeto (incluindo os estilos novos da v2), menos a posição. */
    const thumbCache = new Map();
    const THUMB_SKIP = { img: 1, cv: 1, _mip: 1, _mipRev: 1, src: 1, x: 1, y: 1, name: 1, hidden: 1, locked: 1 };

    function thumbSig(o) {
        const img = typeof o.img === 'string' ? o.img.length : (o.img ? 1 : 0);
        return o.type + '|' + (o.rev || 0) + '|' + img + '|' +
            JSON.stringify(o, (k, v) => (THUMB_SKIP[k] ? undefined : v));
    }

    function thumbFor(o) {
        if (o.type === 'image' && o.src) { return o.src; }
        // a camada dos postais não tem desenho próprio: fica o ícone
        if (o.type === 'postals') { return null; }
        const sig = thumbSig(o);
        const hit = thumbCache.get(o.id);
        if (hit && hit.sig === sig) { return hit.url; }
        const url = Editor.objectThumb(o, 38);
        thumbCache.set(o.id, { sig, url });
        // a cache não pode crescer para sempre com ids apagados
        if (thumbCache.size > 160) {
            const live = new Set(Editor.objects.map(x => x.id));
            for (const k of Array.from(thumbCache.keys())) {
                if (!live.has(k)) { thumbCache.delete(k); }
            }
        }
        return url;
    }

    /* Trocar de camada NÃO reconstrói a lista: só troca as classes das
       linhas. Reconstruir redesenhava um thumbnail (um canvas!) por linha
       a cada clique: era isso que fazia a seleção piscar e o scroll saltar
       para o topo a meio do trabalho. */
    function syncSelection() {
        const id = Editor.selectedId;
        $$('#layer-list .layer-row').forEach(r => {
            r.classList.toggle('active', Number(r.dataset.id) === id);
        });
        const ops = $('#layer-ops');
        if (ops) { ops.hidden = id == null; }
        renderInspector();
        const row = $(`#layer-list .layer-row[data-id="${id}"]`);
        if (row && row.scrollIntoView) { row.scrollIntoView({ block: 'nearest' }); }
    }

    /* O objeto mudou por fora (arrastar/escrever na tela, setas, undo): os
       controlos do inspector acompanham, menos o que estiver focado. */
    function refreshLive(o) {
        if (!o || o.id !== Editor.selectedId) { return; }
        for (const b of liveBindings) {
            try { b.apply(b.key === '*' ? o : o[b.key]); } catch (e) { /* ignora */ }
        }
    }

    // Rename in place (double-click the name). Text layers are named by
    // their text, so for them the double-click edits the text on the map.
    function renameLayerInline(row, o) {
        const nameEl = row.querySelector('.layer-name');
        if (!nameEl || row.querySelector('.layer-rename')) { return; }
        const input = document.createElement('input');
        input.className = 'input layer-rename';
        input.maxLength = 40;
        input.value = o.name || '';
        nameEl.replaceWith(input);
        input.focus();
        input.select();
        let done = false;
        const finish = (keep) => {
            if (done) { return; }
            done = true;
            const v = input.value.trim();
            if (keep && v && v !== o.name) { Editor.patchObject(o.id, { name: v }); }
            else { renderLayers(); }
        };
        input.addEventListener('keydown', (e) => {
            e.stopPropagation();
            if (e.key === 'Enter') { e.preventDefault(); finish(true); }
            if (e.key === 'Escape') { e.preventDefault(); finish(false); }
        });
        input.addEventListener('blur', () => finish(true));
        input.addEventListener('mousedown', (e) => e.stopPropagation());
        input.addEventListener('click', (e) => e.stopPropagation());
    }

    function renderLayers(opts) {
        const listOnly = !!(opts && opts.listOnly);
        const list = $('#layer-list');
        const keepScroll = list.scrollTop;
        const objs = Editor.objects;
        $('.dock-tab[data-tab=layers] .tab-count').textContent = objs.length ? String(objs.length) : '';
        if (!objs.length) {
            list.innerHTML = `<div class="empty-state">
                <i class="fa-solid fa-layer-group"></i>
                <span>${escapeHtml(T('layers_empty', 'No layers yet: pick a tool to start designing'))}</span></div>`;
            $('#layer-ops').hidden = true;
            if (!listOnly) { renderInspector(); }
            return;
        }
        list.innerHTML = '';
        // topmost first in the list (visual order)
        for (let i = objs.length - 1; i >= 0; i--) {
            const o = objs[i];
            const row = document.createElement('div');
            row.className = 'layer-row'
                + (o.id === Editor.selectedId ? ' active' : '')
                + (o.hidden ? ' hidden-layer' : '')
                + (o.locked ? ' locked' : '');
            row.draggable = true;
            row.dataset.id = o.id;
            row.dataset.type = o.type;      // drives the identity colour notch
            // real rendered thumbnail (fallback to the type icon)
            let thumbHtml = `<i class="${LAYER_ICONS[o.type] || 'fa-solid fa-square'}"></i>`;
            try {
                const url = thumbFor(o);
                if (url) { thumbHtml = `<img src="${url}" alt="">`; }
            } catch (e) { /* keep icon */ }
            row.innerHTML = `
                <span class="layer-thumb">${thumbHtml}</span>
                <span class="layer-txt">
                    <span class="layer-name">${escapeHtml(layerLabel(o))}</span>
                    <span class="layer-type">${escapeHtml(typeLabel(o.type))}</span>
                </span>
                <span class="layer-actions">
                    <button class="layer-act" data-act="dup" data-tip="${escapeHtml(T('tip_duplicate', 'Duplicate'))}"><i class="fa-regular fa-clone"></i></button>
                    <button class="layer-act layer-lock ${o.locked ? 'on' : 'off'}" data-act="lock" data-tip="${escapeHtml(T('tip_lock', 'Lock / unlock'))}"><i class="fa-solid ${o.locked ? 'fa-lock' : 'fa-lock-open'}"></i></button>
                    <button class="layer-act layer-eye ${o.hidden ? 'off' : 'on'}" data-act="eye" data-tip="${escapeHtml(T('tip_eye', 'Show / hide'))}"><i class="fa-regular ${o.hidden ? 'fa-eye-slash' : 'fa-eye'}"></i></button>
                    <button class="layer-act danger" data-act="del" data-tip="${escapeHtml(T('tip_delete', 'Delete'))}"><i class="fa-solid fa-trash"></i></button>
                </span>`;
            row.addEventListener('click', (e) => {
                const act = e.target.closest('.layer-act');
                if (act) {
                    // through the editor, so each click is ONE undo step and
                    // the project is flagged as changed (v1 did neither)
                    if (act.dataset.act === 'eye') { Editor.patchObject(o.id, { hidden: !o.hidden }); }
                    else if (act.dataset.act === 'lock') { Editor.patchObject(o.id, { locked: !o.locked }); }
                    else if (act.dataset.act === 'dup') { Editor.duplicateObject(o.id); }
                    else if (act.dataset.act === 'del') {
                        if (o.locked) { App.toast(T('layer_locked', 'This layer is locked. Unlock it first'), 'warning'); }
                        else { Editor.removeObject(o.id); }
                    }
                    return;
                }
                Editor.selectObject(o.id);
            });
            // double-click: a text layer opens on the map; anything else renames
            row.addEventListener('dblclick', (e) => {
                if (e.target.closest('.layer-act')) { return; }
                if (o.type === 'text' && !o.locked) {
                    Editor.setTool('text');
                    Editor.beginTextEdit(o, false);
                    return;
                }
                if (o.type !== 'postals') { renameLayerInline(row, o); }
            });
            bindLayerDrag(row);
            list.appendChild(row);
        }
        $('#layer-ops').hidden = Editor.selectedId == null;
        list.scrollTop = keepScroll;   // reconstruir não pode roubar o scroll
        if (!listOnly) { renderInspector(); }
    }

    // HTML5 drag-and-drop reordering (clothing parity).
    let dragLayerId = null;
    function bindLayerDrag(row) {
        row.addEventListener('dragstart', (e) => {
            dragLayerId = row.dataset.id;
            row.classList.add('dragging');
            e.dataTransfer.effectAllowed = 'move';
            try { e.dataTransfer.setData('text/plain', dragLayerId); } catch (err) { /* */ }
        });
        row.addEventListener('dragend', () => {
            dragLayerId = null;
            $$('#layer-list .layer-row').forEach(r => r.classList.remove('dragging', 'drop-above', 'drop-below'));
        });
        row.addEventListener('dragover', (e) => {
            e.preventDefault();
            if (row.dataset.id === dragLayerId) { return; }
            const r = row.getBoundingClientRect();
            const above = (e.clientY - r.top) < r.height / 2;
            row.classList.toggle('drop-above', above);
            row.classList.toggle('drop-below', !above);
        });
        row.addEventListener('dragleave', () => row.classList.remove('drop-above', 'drop-below'));
        row.addEventListener('drop', (e) => {
            e.preventDefault();
            const targetId = row.dataset.id;
            const above = row.classList.contains('drop-above');
            row.classList.remove('drop-above', 'drop-below');
            if (!dragLayerId || dragLayerId === targetId) { return; }
            // visual order (top -> bottom) = objects reversed
            const visual = Editor.objects.map(o => o.id).reverse();
            const from = visual.indexOf(Number(dragLayerId));
            if (from >= 0) { visual.splice(from, 1); }
            let to = visual.indexOf(Number(targetId));
            if (!above) { to += 1; }
            visual.splice(to, 0, Number(dragLayerId));
            Editor.setObjectOrder(visual.slice().reverse());   // back to bottom -> top
            renderLayers();
        });
    }

    /* ════════ BLIP PICKER ════════
       A searchable grid of the REAL GTA blips (html/blips/, ~900 sprites)
       with the curated custom markers pinned at the top. `target` is either
       Editor.blipOpts (placing) or a blip object (editing); onPick re-syncs
       whatever button opened it. */
    function openBlipPicker(target, onPick) {
        const custom = Editor.BLIP_SPRITES.map(s => ({
            id: s.id, name: s.name, file: null, glyph: s.glyph, custom: true,
        }));
        const real = Editor.BLIP_CATALOGUE || [];
        const all = custom.concat(real);

        App.modal({
            title: App.t('blip_pick_title', 'Pick a blip'),
            icon: 'fa-solid fa-location-dot',
            wide: true,
            hideCancel: true,
            confirmLabel: App.t('tip_close', 'Close'),
            bodyHTML:
                `<div class="tpl-search blip-search">
                     <i class="fa-solid fa-magnifying-glass"></i>
                     <input id="blip-search" class="tpl-search-input" type="text" spellcheck="false"
                            autocomplete="off" placeholder="${escapeHtml(App.t('blip_search_ph', 'Search by name or id…'))}">
                 </div>
                 <div class="blip-custom-row">
                     <button id="blip-upload" class="btn btn-ghost">
                        <i class="fa-solid fa-upload"></i><span>${escapeHtml(App.t('blip_upload', 'Upload image'))}</span>
                     </button>
                     <input id="blip-url" class="input" type="text" spellcheck="false" autocomplete="off"
                            placeholder="${escapeHtml(App.t('blip_url_ph', '…or paste an image URL'))}">
                     <button id="blip-url-add" class="btn btn-ghost">${escapeHtml(App.t('blip_add', 'Add'))}</button>
                     <input id="blip-file" type="file" accept="image/*" hidden>
                 </div>
                 <p class="pane-hint">${escapeHtml(App.t('blip_custom_hint',
                     'A custom image is painted onto the map itself. The game can only show its own sprite ids.'))}</p>
                 <div id="blip-grid" class="blip-grid"></div>
                 <p class="pane-hint" id="blip-count"></p>`,
        });
        bindCustomBlipInputs(target, onPick);

        const grid = $('#modal-root #blip-grid');
        const count = $('#modal-root #blip-count');
        const search = $('#modal-root #blip-search');

        function render(filter) {
            const q = (filter || '').trim().toLowerCase();
            const list = q
                ? all.filter(s => String(s.id) === q
                    || String(s.name || '').toLowerCase().includes(q))
                : all;
            // Cap the DOM: ~900 <img> at once is a visible hitch in CEF.
            const shown = list.slice(0, 240);
            grid.innerHTML = shown.map(s => `
                <button class="blip-cell${s.custom ? ' is-custom' : ''}" data-blip="${s.id}" data-file="${escapeHtml(s.file || '')}" title="${escapeHtml(s.name)} (${s.id})">
                    <span class="blip-cell-img">${s.file
                        ? `<img loading="lazy" src="${escapeHtml(Editor.blipSrc(s.file))}" alt=""
                               onerror="this.replaceWith(Object.assign(document.createElement('i'),{className:'fa-solid fa-location-dot'}))">`
                        // each curated marker draws its OWN Font Awesome glyph:
                        // they were all rendering the same pin before
                        : `<span class="blip-cell-glyph">${escapeHtml(s.glyph || '')}</span>`}</span>
                    <span class="blip-cell-id mono">${escapeHtml(s.name)}</span>
                </button>`).join('');
            // Say so out loud when only the custom set is present. Silently
            // showing 14 made a missing catalogue look like "blips are broken".
            if (!real.length) {
                count.innerHTML = `<span style="color:var(--red)">${escapeHtml(
                    App.t('blip_catalogue_missing', 'Real GTA blips did not load. Restart the resource (html/js/blipdata.js).'))}</span>`;
            } else {
                count.textContent = App.fmt('blip_count', '%s of %s blips', shown.length, list.length);
            }
            grid.querySelectorAll('.blip-cell').forEach((cell) => {
                cell.addEventListener('click', () => {
                    const id = Number(cell.dataset.blip);
                    const s = list.find(x => x.id === id && (x.file || '') === cell.dataset.file);
                    if (!s) { return; }
                    applyBlipChoice(target, s);
                    if (onPick) { onPick(); }
                    App.closeModal();
                });
            });
        }

        let t = null;
        search.addEventListener('input', () => {
            clearTimeout(t);
            t = setTimeout(() => render(search.value), 120);
        });
        render('');
        search.focus();
    }

    /* Custom marker art: upload a file, or paste a URL.
       Everything is normalised to a data: URL on purpose, an external image
       drawn into the atlas would taint the canvas and make toDataURL() throw,
       killing both Export and the PNG save. */
    const MAX_BLIP_IMG = 512 * 1024;

    function readFileAsDataUrl(file) {
        return new Promise((resolve, reject) => {
            const fr = new FileReader();
            fr.onload = () => resolve(String(fr.result || ''));
            fr.onerror = () => reject(new Error('read failed'));
            fr.readAsDataURL(file);
        });
    }

    async function urlToDataUrl(url) {
        const res = await fetch(url, { mode: 'cors' });
        if (!res.ok) { throw new Error('HTTP ' + res.status); }
        const blob = await res.blob();
        if (!/^image\//.test(blob.type)) { throw new Error('not an image'); }
        return await readFileAsDataUrl(blob);
    }

    function useCustomBlipImage(target, onPick, dataUrl, label) {
        if (!dataUrl || !/^data:image\//i.test(dataUrl)) {
            App.toast(App.t('blip_img_bad', 'That is not a usable image'), 'error');
            return;
        }
        if (dataUrl.length > MAX_BLIP_IMG * 1.4) {
            App.toast(App.t('blip_img_big', 'Image is too large. Use one under 512 KB'), 'warning');
            return;
        }
        applyBlipChoice(target, { id: target.sprite || 1, name: label, file: dataUrl, customImg: true });
        if (onPick) { onPick(); }
        App.closeModal();
        App.toast(App.t('blip_img_added', 'Custom blip image set'), 'success');
    }

    function bindCustomBlipInputs(target, onPick) {
        const fileInput = $('#modal-root #blip-file');
        const upBtn = $('#modal-root #blip-upload');
        const urlIn = $('#modal-root #blip-url');
        const urlBtn = $('#modal-root #blip-url-add');
        if (!fileInput || !upBtn || !urlIn || !urlBtn) { return; }

        upBtn.addEventListener('click', () => fileInput.click());
        fileInput.addEventListener('change', async () => {
            const f = fileInput.files && fileInput.files[0];
            if (!f) { return; }
            if (f.size > MAX_BLIP_IMG) {
                App.toast(App.t('blip_img_big', 'Image is too large. Use one under 512 KB'), 'warning');
                return;
            }
            try {
                useCustomBlipImage(target, onPick, await readFileAsDataUrl(f), f.name.replace(/\.[^.]+$/, ''));
            } catch (e) {
                App.toast(App.t('blip_img_bad', 'That is not a usable image'), 'error');
            }
        });

        const addUrl = async () => {
            const url = (urlIn.value || '').trim();
            if (!url) { return; }
            urlBtn.classList.add('busy');
            try {
                useCustomBlipImage(target, onPick, await urlToDataUrl(url), 'Custom');
            } catch (e) {
                // usually CORS: the host has to allow us to read the bytes
                App.toast(App.t('blip_url_fail', 'Could not fetch that URL (the host must allow cross-origin reads)'), 'error');
            } finally {
                urlBtn.classList.remove('busy');
            }
        };
        urlBtn.addEventListener('click', addUrl);
        urlIn.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); addUrl(); } });
    }

    // Write a catalogue entry onto blipOpts or an existing blip object.
    function applyBlipChoice(target, s) {
        const isObject = target && target.type === 'blip';
        const before = isObject ? Object.assign({}, target) : null;
        target.sprite = s.id;
        target.name = s.name;
        target.img = s.file || null;
        target.customImg = !!s.customImg;
        target.glyph = s.glyph || target.glyph;
        if (isObject) {
            Editor.objectPatchOp(target.id, before, Object.assign({}, target));
            Editor.requestDraw();
        }
    }

    function layerLabel(o) {
        if (o.type === 'postals') { return T('postal_layer', 'Postal codes'); }
        if (o.type === 'text') { return (o.text || T('type_text', 'Text')).slice(0, 26); }
        if (o.type === 'zone' && o.label && !o.name) { return o.label.slice(0, 26); }
        return o.name || typeLabel(o.type);
    }

    function escapeHtml(s) {
        return String(s).replace(/[&<>"']/g, c => ({
            '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
        }[c]));
    }

    /* ════════ INSPECTOR ════════
       Every control edits the layer LIVE and records ONE undo step per
       gesture (a slider drag, a colour pick, a toggle). Sections fold, and
       remember whether they were open for the rest of the session. */

    const secOpen = {};             // "type:section" -> bool

    function inspRow(label, control) {
        const row = document.createElement('div');
        row.className = 'insp-row';
        const lab = document.createElement('span');
        lab.className = 'micro-label';
        lab.textContent = label;
        row.appendChild(lab);
        row.appendChild(control);
        return row;
    }

    function inspSection(box, o, key, title, openByDefault) {
        const id = o.type + ':' + key;
        if (!(id in secOpen)) { secOpen[id] = openByDefault !== false; }
        const sec = document.createElement('div');
        sec.className = 'insp-sec' + (secOpen[id] ? ' open' : '');
        const head = document.createElement('button');
        head.type = 'button';
        head.className = 'insp-sec-head';
        head.innerHTML = '<span></span><i class="fa-solid fa-chevron-down"></i>';
        head.querySelector('span').textContent = title;
        const body = document.createElement('div');
        body.className = 'insp-sec-body';
        head.addEventListener('click', () => {
            secOpen[id] = !secOpen[id];
            sec.classList.toggle('open', secOpen[id]);
        });
        sec.appendChild(head);
        sec.appendChild(body);
        box.appendChild(sec);
        return body;
    }

    // snapshot for undo: the WHOLE object, so any key can be restored
    const snap = (o) => Object.assign({}, o, Array.isArray(o.pts) ? { pts: o.pts.map(p => ({ x: p.x, y: p.y })) } : {});
    const TEXT_MEASURE_KEYS = { size: 1, bold: 1, italic: 1, upper: 1, spacing: 1, font: 1, bg: 1, bgPad: 1, text: 1 };

    // range + value readout. mul converts stored -> shown (opacity 0..1 -> %)
    function inspRange(o, key, min, max, opts) {
        opts = opts || {};
        const mul = opts.mul || 1, unit = opts.unit || '';
        const def = opts.def != null ? opts.def : min;
        const wrap = document.createElement('div');
        wrap.className = 'insp-range';
        const input = document.createElement('input');
        input.type = 'range';
        input.min = min; input.max = max; input.step = opts.step || 1;
        const out = document.createElement('span');
        out.className = 'mono opt-val';
        const shown = (v) => (opts.fmt ? opts.fmt(v) : (Math.round(v * mul * 10) / 10) + unit);
        const cur = () => (o[key] != null ? +o[key] : def);
        input.value = cur() * mul;
        out.textContent = shown(cur());
        let before = null;
        input.addEventListener('input', () => {
            if (!before) { before = snap(o); }
            o[key] = Number(input.value) / mul;
            if (o.type === 'text' && TEXT_MEASURE_KEYS[key]) { Editor.remeasureText(o); }
            out.textContent = shown(o[key]);
            Editor.requestDraw();
            Editor.emit('objectlive', o);
        });
        input.addEventListener('change', () => {
            if (before) {
                Editor.objectPatchOp(o.id, before, snap(o));
                before = null;
            }
            if (opts.done) { opts.done(); }
        });
        liveBind(key, (val) => {
            if (document.activeElement === input) { return; }
            const v = val != null ? +val : def;
            input.value = v * mul;
            out.textContent = shown(v);
        });
        wrap.appendChild(input);
        wrap.appendChild(out);
        return wrap;
    }

    function inspColor(o, key, fallback) {
        let before = null;
        const ctl = ApexColor.control(o[key] || fallback || '#FFFFFF', {
            title: '',
            onInput: (hex) => {
                if (!before) { before = snap(o); }
                o[key] = hex;
                Editor.requestDraw();
                Editor.emit('objectlive', o);
            },
            onChange: (hex) => {
                o[key] = hex;
                if (before) { Editor.objectPatchOp(o.id, before, snap(o)); }
                before = null;
                Editor.requestDraw();
                renderLayersSoon();
            },
            onCancel: (hex) => {
                if (before) { Object.assign(o, before); }
                before = null;
                Editor.requestDraw();
            },
        });
        liveBind(key, (val) => ctl.setValue(val || fallback || '#FFFFFF'));
        return ctl;
    }

    function inspToggle(o, key, label, icon, rerender) {
        const t = document.createElement('label');
        t.className = 'toggle-chip';
        t.innerHTML = `<input type="checkbox" ${o[key] ? 'checked' : ''}>${icon ? `<i class="${icon}"></i>` : ''}<span></span>`;
        t.querySelector('span').textContent = label;
        const input = t.querySelector('input');
        input.addEventListener('change', () => {
            Editor.patchObject(o.id, { [key]: input.checked });
            if (rerender) { renderInspector(); }
            renderLayersSoon();
        });
        liveBind(key, (val) => { input.checked = !!val; });
        return t;
    }

    function inspSeg(o, key, items, def, rerender) {
        const wrap = document.createElement('div');
        wrap.className = 'seg-group';
        const cur = () => (o[key] != null ? o[key] : def);
        for (const it of items) {
            const btn = document.createElement('button');
            btn.type = 'button';
            btn.className = 'seg-btn' + (cur() === it.v ? ' active' : '');
            btn.innerHTML = it.icon ? `<i class="${it.icon}"></i>` : '';
            if (it.label) { const sp = document.createElement('span'); sp.textContent = it.label; btn.appendChild(sp); }
            if (it.tip) { btn.setAttribute('data-tip', it.tip); }
            btn.addEventListener('click', () => {
                if (cur() === it.v) { return; }
                Editor.patchObject(o.id, { [key]: it.v });
                wrap.querySelectorAll('.seg-btn').forEach(x => x.classList.remove('active'));
                btn.classList.add('active');
                if (rerender) { renderInspector(); }
                renderLayersSoon();
            });
            wrap.appendChild(btn);
        }
        return wrap;
    }

    function inspFont(o, key) {
        const sel = document.createElement('select');
        sel.className = 'input mono';
        sel.dataset.fontpicker = '1';
        const cur = o[key] || 'Inter';
        const list = FONTS.indexOf(cur) >= 0 ? FONTS : [cur].concat(FONTS);
        sel.innerHTML = list.map(f => `<option ${f === cur ? 'selected' : ''}>${escapeHtml(f)}</option>`).join('');
        sel.addEventListener('change', () => { Editor.patchObject(o.id, { [key]: sel.value }); renderLayersSoon(); });
        return sel;
    }

    /* Campos de texto do inspector: escrevem ao VIVO, com UMA entrada de
       histórico por pausa (600 ms): undo devolve a frase, não a letra. */
    function inspText(o, key, placeholder) {
        const input = document.createElement('input');
        input.type = 'text';
        input.className = 'input';
        input.maxLength = 80;
        input.value = o[key] || '';
        if (placeholder) { input.placeholder = placeholder; }
        let before = null, timer = null;

        const commit = () => {
            clearTimeout(timer);
            if (!before) { return; }
            if (before[key] !== o[key]) {
                Editor.objectPatchOp(o.id, before, snap(o));
            }
            before = null;
            renderLayersSoon();
        };

        input.addEventListener('input', () => {
            if (!before) { before = snap(o); }
            o[key] = input.value;
            if (o.type === 'text' && key === 'text') { Editor.remeasureText(o); }
            touchLayerName(o);
            Editor.requestDraw();
            Editor.emit('objectlive', o);
            clearTimeout(timer);
            timer = setTimeout(commit, 600);
        });
        input.addEventListener('blur', commit);
        input.addEventListener('keydown', (e) => { if (e.key === 'Enter') { input.blur(); } });
        liveBind(key, (val) => { if (document.activeElement !== input) { input.value = val || ''; } });
        return input;
    }

    /* O nome da camada segue o texto enquanto se escreve, sem reconstruir
       a lista toda (que redesenharia um thumbnail por linha a cada tecla). */
    function touchLayerName(o) {
        const row = $(`#layer-list .layer-row[data-id="${o.id}"]`);
        if (!row) { return; }
        const nameEl = row.querySelector('.layer-name');
        if (nameEl) { nameEl.textContent = layerLabel(o); }
    }

    // The thumbnails follow a style change, but not on every slider tick:
    // and ONLY the list is rebuilt: rebuilding the inspector here would pull
    // the field out from under someone who paused mid-sentence.
    let layersSoonTimer = null;
    function renderLayersSoon() {
        clearTimeout(layersSoonTimer);
        layersSoonTimer = setTimeout(() => renderLayers({ listOnly: true }), 250);
    }

    /* Ligações vivas do inspector: quando o objeto muda POR FORA (arrastar
       na tela, escrever na tela, setas do teclado), os controlos seguem:
       exceto aquele que o utilizador tem debaixo dos dedos. */
    let liveBindings = [];
    function liveBind(key, apply) { liveBindings.push({ key, apply }); }

    function renderInspector() {
        const box = $('#inspector');
        const o = Editor.getObject(Editor.selectedId);
        // a colour picker hanging off a control that is about to disappear
        // is closed (and its colour kept) instead of left orphaned
        const anchor = ApexColor.anchorEl();
        if (anchor && box.contains(anchor)) { ApexColor.close(); }
        liveBindings = [];
        const keepScroll = box.scrollTop;
        if (!o) {
            box.innerHTML = `<div class="empty-state small">
                <i class="fa-solid fa-crosshairs"></i>
                <span>${escapeHtml(T('inspector_empty', 'Select a layer to edit its properties'))}</span></div>`;
            return;
        }
        box.innerHTML = '';

        /* ── head: type, name, quick actions ── */
        const head = document.createElement('div');
        head.className = 'insp-head';
        head.innerHTML = `
            <span class="insp-type"><i class="${LAYER_ICONS[o.type] || 'fa-solid fa-square'}"></i><span></span></span>
            <span class="insp-head-actions">
                <button class="btn-icon sm" data-h="frame" data-tip="${escapeHtml(T('tip_frame', 'Zoom to this layer (Shift+F)'))}"><i class="fa-solid fa-expand"></i></button>
                <button class="btn-icon sm" data-h="dup" data-tip="${escapeHtml(T('tip_duplicate', 'Duplicate'))}"><i class="fa-regular fa-clone"></i></button>
                <button class="btn-icon sm danger" data-h="del" data-tip="${escapeHtml(T('tip_delete', 'Delete'))}"><i class="fa-solid fa-trash"></i></button>
            </span>`;
        head.querySelector('.insp-type span').textContent = typeLabel(o.type);
        head.querySelector('[data-h=frame]').addEventListener('click', () => Editor.zoomToSelection());
        head.querySelector('[data-h=dup]').addEventListener('click', () => Editor.duplicateObject(o.id));
        head.querySelector('[data-h=del]').addEventListener('click', () => {
            if (o.locked) { App.toast(T('layer_locked', 'This layer is locked. Unlock it first'), 'warning'); return; }
            Editor.removeObject(o.id);
        });
        if (o.type === 'postals') { head.querySelector('[data-h=dup]').hidden = true; }
        box.appendChild(head);

        if (o.locked) {
            const lk = document.createElement('div');
            lk.className = 'insp-locked';
            lk.innerHTML = `<i class="fa-solid fa-lock"></i><span></span><button class="btn btn-ghost btn-mini"></button>`;
            lk.querySelector('span').textContent = T('insp_locked', 'Locked: it cannot be moved on the map.');
            lk.querySelector('button').textContent = T('unlock', 'Unlock');
            lk.querySelector('button').addEventListener('click', () => Editor.patchObject(o.id, { locked: false }));
            box.appendChild(lk);
        }

        // a name for every layer that is not named by its own text
        if (o.type !== 'text' && o.type !== 'postals') {
            box.appendChild(inspRow(T('insp_name', 'Name'), inspText(o, 'name', typeLabel(o.type))));
        }

        // posição/tamanho ao vivo: o que muda ao arrastar na tela
        if (o.type !== 'paint' && o.type !== 'postals') {
            const geo = document.createElement('div');
            geo.className = 'insp-row insp-geo';
            const fmt = () => o.type === 'text'
                ? `${Math.round(o.x * 2)}, ${Math.round(o.y * 2)}   ${o.size}px   ${Math.round(o.rot || 0)}°`
                : `${Math.round(o.x * 2)}, ${Math.round(o.y * 2)}   ${Math.round(o.w * 2)}×${Math.round(o.h * 2)}   ${Math.round(o.rot || 0)}°`;
            geo.innerHTML = `<span class="micro-label">${escapeHtml(T('insp_geo', 'Position'))}</span>
                <span class="mono insp-geo-val">${fmt()}</span>`;
            box.appendChild(geo);
            liveBind('*', () => { geo.querySelector('.insp-geo-val').textContent = fmt(); });
        }

        const pct = { mul: 100, unit: '%' };

        if (o.type === 'postals') {
            const n = document.createElement('span');
            n.className = 'mono opt-val';
            n.textContent = String(Editor.getPostals().points.length);
            box.appendChild(inspRow(T('postal_count_lbl', 'Codes'), n));
            box.appendChild(inspRow(T('opt_opacity', 'Opacity'), inspRange(o, 'opacity', 5, 100, Object.assign({ def: 1 }, pct))));
            const go = document.createElement('button');
            go.className = 'btn btn-soft btn-block';
            go.innerHTML = `<i class="fa-solid fa-signs-post"></i><span></span>`;
            go.querySelector('span').textContent = T('postal_open_tab', 'Open the Postals tab');
            go.addEventListener('click', () => switchTab('postals'));
            box.appendChild(go);
        } else if (o.type === 'paint') {
            box.appendChild(inspRow(T('opt_opacity', 'Opacity'), inspRange(o, 'opacity', 5, 100, Object.assign({ def: 1 }, pct))));
            const clr = document.createElement('button');
            clr.className = 'btn btn-ghost btn-block';
            clr.innerHTML = `<i class="fa-solid fa-eraser"></i><span></span>`;
            clr.querySelector('span').textContent = T('layer_clear', 'Clear this layer');
            clr.addEventListener('click', () => Editor.clearPaintLayer(o.id));   // undoable
            box.appendChild(clr);
        } else if (o.type === 'text') {
            const sec = inspSection(box, o, 'text', T('sec_text', 'Text'));
            sec.appendChild(inspRow(T('insp_text', 'Text'), inspText(o, 'text')));
            const edit = document.createElement('button');
            edit.className = 'btn btn-soft btn-block';
            edit.innerHTML = `<i class="fa-solid fa-i-cursor"></i><span></span>`;
            edit.querySelector('span').textContent = T('text_edit_on_map', 'Edit on the map');
            edit.addEventListener('click', () => { Editor.setTool('text'); Editor.beginTextEdit(o, false); });
            sec.appendChild(edit);
            sec.appendChild(inspRow(T('opt_font', 'Font'), inspFont(o, 'font')));
            sec.appendChild(inspRow(T('opt_size', 'Size'), inspRange(o, 'size', 10, 300, { unit: 'px' })));
            sec.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'color')));
            const styleRow = document.createElement('div');
            styleRow.className = 'insp-chips';
            styleRow.appendChild(inspToggle(o, 'bold', T('opt_bold', 'Bold'), 'fa-solid fa-bold'));
            styleRow.appendChild(inspToggle(o, 'italic', T('opt_italic', 'Italic'), 'fa-solid fa-italic'));
            styleRow.appendChild(inspToggle(o, 'upper', T('opt_upper', 'CAPS')));
            sec.appendChild(styleRow);
            sec.appendChild(inspRow(T('opt_spacing', 'Spacing'), inspRange(o, 'spacing', -4, 40, { unit: 'px', def: 0 })));

            const fx = inspSection(box, o, 'effects', T('sec_effects', 'Outline & shadow'));
            fx.appendChild(inspToggle(o, 'outline', T('opt_outline', 'Outline'), null, true));
            if (o.outline) {
                fx.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'outlineColor', '#0A0A0B')));
                fx.appendChild(inspRow(T('opt_width', 'Width'), inspRange(o, 'outlineWidth', 0, 24, {
                    def: 0, fmt: (v) => (+v > 0 ? v + 'px' : T('auto', 'auto')) })));
            }
            fx.appendChild(inspToggle(o, 'shadow', T('opt_shadow', 'Shadow / glow'), null, true));
            if (o.shadow) {
                fx.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'shadowColor', '#000000')));
                fx.appendChild(inspRow(T('opt_blur', 'Blur'), inspRange(o, 'shadowBlur', 0, 60, { unit: 'px', def: 8 })));
                fx.appendChild(inspRow(T('opt_offset', 'Offset'), inspRange(o, 'shadowOffset', 0, 30, { unit: 'px', def: 0 })));
            }

            const bg = inspSection(box, o, 'bg', T('sec_background', 'Background'), !!(o.bg && o.bg !== 'none'));
            bg.appendChild(inspSeg(o, 'bg', [
                { v: 'none', label: T('bg_none', 'None') },
                { v: 'box', icon: 'fa-regular fa-square', label: T('bg_box', 'Box') },
                { v: 'pill', icon: 'fa-solid fa-capsules', label: T('bg_pill', 'Pill') },
            ], 'none', true));
            if (o.bg && o.bg !== 'none') {
                bg.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'bgColor', '#0A0A0B')));
                bg.appendChild(inspRow(T('opt_opacity', 'Opacity'), inspRange(o, 'bgOpacity', 5, 100, Object.assign({ def: 0.8 }, pct))));
                bg.appendChild(inspRow(T('opt_padding', 'Padding'), inspRange(o, 'bgPad', 0, 60, { unit: 'px', def: 10 })));
            }
        } else if (o.type === 'zone') {
            const lab = inspSection(box, o, 'label', T('sec_label', 'Label'));
            lab.appendChild(inspRow(T('insp_label', 'Label'), inspText(o, 'label', T('zone_label_ph', 'e.g. GROVE STREET'))));
            lab.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'labelColor', '#FFFFFF')));
            lab.appendChild(inspRow(T('opt_font', 'Font'), inspFont(o, 'labelFont')));
            lab.appendChild(inspRow(T('opt_size', 'Size'), inspRange(o, 'labelSize', 0, 140, {
                def: 0, fmt: (v) => (+v > 0 ? v + 'px' : T('auto', 'auto')) })));
            const lchips = document.createElement('div');
            lchips.className = 'insp-chips';
            lchips.appendChild(inspToggle(o, 'labelUpper', T('opt_upper', 'CAPS')));
            lchips.appendChild(inspToggle(o, 'labelOutline', T('opt_outline', 'Outline')));
            lab.appendChild(lchips);

            const fill = inspSection(box, o, 'fill', T('sec_fill', 'Fill'));
            fill.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'color', '#1F5EFF')));
            fill.appendChild(inspRow(T('opt_opacity', 'Opacity'), inspRange(o, 'opacity', 5, 95, Object.assign({ def: 0.35 }, pct))));
            fill.appendChild(inspRow(T('opt_pattern', 'Pattern'), inspSeg(o, 'pattern', PATTERN_ITEMS(), 'solid', true)));
            if (o.pattern && o.pattern !== 'solid') {
                fill.appendChild(inspRow(T('opt_pattern_size', 'Spacing'), inspRange(o, 'patternSize', 8, 80, { unit: 'px', def: 16 })));
            }
            if (o.kind !== 'ellipse' && o.kind !== 'poly') {
                fill.appendChild(inspRow(T('opt_radius', 'Corners'), inspRange(o, 'radius', -1, 120, {
                    def: -1, fmt: (v) => (+v >= 0 ? v + 'px' : T('auto', 'auto')) })));
            }

            const bd = inspSection(box, o, 'border', T('sec_border', 'Border'));
            bd.appendChild(inspToggle(o, 'stroke', T('opt_border', 'Border'), null, true));
            if (o.stroke) {
                bd.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'strokeColor', o.color || '#1F5EFF')));
                bd.appendChild(inspRow(T('opt_width', 'Width'), inspRange(o, 'strokeWidth', 1, 24, { unit: 'px', def: 3 })));
                bd.appendChild(inspRow(T('opt_style', 'Style'), inspSeg(o, 'dash', DASH_ITEMS(), 'solid')));
            }
            if (o.kind === 'poly') {
                const hint = document.createElement('p');
                hint.className = 'pane-hint';
                hint.textContent = T('poly_edit_hint', 'Drag a corner to move it, Alt+click a corner to delete it');
                box.appendChild(hint);
            }
        } else if (o.type === 'shape') {
            const lineLike = o.kind === 'line' || o.kind === 'arrow';
            const st = inspSection(box, o, 'stroke', T('sec_stroke', 'Stroke'));
            st.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'stroke', '#FFFFFF')));
            st.appendChild(inspRow(T('opt_width', 'Width'), inspRange(o, 'width', lineLike ? 1 : 0, 40, { unit: 'px' })));
            st.appendChild(inspRow(T('opt_style', 'Style'), inspSeg(o, 'dash', DASH_ITEMS(), 'solid')));
            if (o.kind === 'arrow') {
                st.appendChild(inspRow(T('opt_heads', 'Heads'), inspSeg(o, 'heads', [
                    { v: 'end', icon: 'fa-solid fa-arrow-right-long', tip: T('heads_end', 'Head at the end') },
                    { v: 'both', icon: 'fa-solid fa-arrows-left-right', tip: T('heads_both', 'Heads at both ends') },
                ], 'end')));
            }
            if (!lineLike) {
                const fl = inspSection(box, o, 'fill', T('sec_fill', 'Fill'));
                fl.appendChild(inspToggle(o, 'fill', T('opt_fill', 'Fill'), null, true));
                if (o.fill) {
                    fl.appendChild(inspRow(T('opt_color', 'Colour'), inspColor(o, 'fillColor', '#1F5EFF')));
                    fl.appendChild(inspRow(T('opt_opacity', 'Opacity'), inspRange(o, 'fillOpacity', 5, 100, Object.assign({ def: 1 }, pct))));
                }
                if (o.kind === 'rect') {
                    fl.appendChild(inspRow(T('opt_radius', 'Corners'), inspRange(o, 'radius', 0, 120, { unit: 'px', def: 0 })));
                }
            }
            box.appendChild(inspRow(T('opt_opacity', 'Opacity'), inspRange(o, 'opacity', 5, 100, Object.assign({ def: 1 }, pct))));
        } else if (o.type === 'image') {
            box.appendChild(inspRow(T('opt_opacity', 'Opacity'), inspRange(o, 'opacity', 5, 100, Object.assign({ def: 1 }, pct))));
            box.appendChild(inspRow(T('opt_radius', 'Corners'), inspRange(o, 'radius', 0, 200, { unit: 'px', def: 0 })));
            const fit = document.createElement('button');
            fit.className = 'btn btn-ghost btn-block';
            fit.innerHTML = `<i class="fa-solid fa-up-right-and-down-left-from-center"></i><span></span>`;
            fit.querySelector('span').textContent = T('img_reset_ratio', 'Restore the original proportions');
            fit.addEventListener('click', () => {
                if (!o.img || !o.img.naturalWidth) { return; }
                const r = o.img.naturalHeight / o.img.naturalWidth;
                const cx = o.x + o.w / 2, cy = o.y + o.h / 2;
                const h = o.w * r;
                Editor.patchObject(o.id, { h, y: cy - h / 2, x: cx - o.w / 2 });
            });
            box.appendChild(fit);
        } else if (o.type === 'blip') {
            box.appendChild(inspRow(T('insp_label', 'Label'), inspText(o, 'label', T('blip_label_ph', 'Shown when you hover the blip'))));
            // same searchable picker as the tool bar, so an already-placed
            // blip can be swapped to any of the ~900 real GTA sprites
            const spBtn = document.createElement('button');
            spBtn.className = 'btn btn-ghost blip-pick-btn';
            const syncBtn = () => {
                spBtn.innerHTML =
                    `<span class="blip-pick-preview">${o.img
                        ? `<img src="${escapeHtml(Editor.blipSrc(o.img))}" alt="">`
                        : `<span class="blip-cell-glyph">${escapeHtml(o.glyph || '')}</span>`}</span>` +
                    `<span class="blip-pick-name">${escapeHtml(o.name || ('#' + o.sprite))}</span>`;
            };
            syncBtn();
            spBtn.addEventListener('click', () => openBlipPicker(o, () => { syncBtn(); renderLayersSoon(); }));
            box.appendChild(inspRow(T('opt_blip', 'Blip'), spBtn));
            const cwrap = document.createElement('div');
            cwrap.className = 'swatch-row';
            for (const c of Editor.BLIP_COLORS) {
                const sw = document.createElement('button');
                sw.className = 'swatch' + (c.id === o.color ? ' active' : '');
                sw.style.background = c.hex; sw.title = c.name;
                sw.addEventListener('click', () => {
                    Editor.patchObject(o.id, { color: c.id, colorHex: c.hex });
                    cwrap.querySelectorAll('.swatch').forEach(x => x.classList.remove('active'));
                    sw.classList.add('active');
                });
                cwrap.appendChild(sw);
            }
            box.appendChild(inspRow(T('opt_color', 'Colour'), cwrap));
            // Size AFTER placing. A blip is square and anchored by its
            // top-left corner, so resize around the CENTRE. Otherwise the
            // marker slides off the spot you put it on. The exported scale
            // is derived from o.w, so this drives the in-game blip too.
            const szInput = document.createElement('input');
            szInput.type = 'range';
            szInput.min = 24; szInput.max = 120;
            szInput.value = Math.round(o.w);
            const szVal = document.createElement('span');
            szVal.className = 'mono opt-val';
            szVal.textContent = Math.round(o.w) + 'px';
            let szBefore = null;
            szInput.addEventListener('input', () => {
                if (!szBefore) { szBefore = snap(o); }
                const n = Number(szInput.value);
                const cx = o.x + o.w / 2, cy = o.y + o.h / 2;
                o.w = n; o.h = n;
                o.x = cx - n / 2; o.y = cy - n / 2;
                szVal.textContent = n + 'px';
                Editor.requestDraw();
            });
            szInput.addEventListener('change', () => {
                if (szBefore) {
                    Editor.objectPatchOp(o.id, szBefore, snap(o));
                    szBefore = null;
                }
            });
            const szWrap = document.createElement('div');
            szWrap.className = 'insp-range';
            szWrap.appendChild(szInput);
            szWrap.appendChild(szVal);
            box.appendChild(inspRow(T('opt_size', 'Size'), szWrap));
        }
        if (o.type !== 'blip' && o.type !== 'paint' && o.type !== 'postals') {
            box.appendChild(inspRow(T('opt_rotation', 'Rotation'), inspRange(o, 'rot', -180, 180, { unit: '°', def: 0 })));
        }
        box.scrollTop = keepScroll;
    }

    // "+" -> the same add-layer menu the clothing studio uses: a grid of
    // layer types with a name + one-line description.
    function openAddLayerMenu() {
        const items = [
            { id: 'paint', icon: 'fa-solid fa-paintbrush', name: App.t('add_paint', 'Paint layer'), desc: App.t('add_paint_d', 'Empty raster to brush, erase and fill on') },
            { id: 'text',  icon: 'fa-solid fa-font',        name: App.t('add_text', 'Text'),        desc: App.t('add_text_d', 'Place a label anywhere on the map') },
            { id: 'zone',  icon: 'fa-solid fa-vector-square', name: App.t('add_zone', 'Zone'),      desc: App.t('add_zone_d', 'Highlight an area: box, ellipse or polygon') },
            { id: 'shape', icon: 'fa-solid fa-shapes',      name: App.t('add_shape', 'Shape'),      desc: App.t('add_shape_d', 'Rectangle, ellipse, line or arrow') },
            { id: 'image', icon: 'fa-regular fa-image',     name: App.t('add_image', 'Image'),      desc: App.t('add_image_d', 'Upload a logo or picture from your PC') },
            { id: 'blip',  icon: 'fa-solid fa-location-dot', name: App.t('add_blip', 'Blip'),       desc: App.t('add_blip_d', 'A GTA map blip, exported as a script') },
        ];
        App.modal({
            title: App.t('add_layer_title', 'Add layer'),
            icon: 'fa-solid fa-layer-group',
            wide: true,
            hideCancel: true,
            confirmLabel: App.t('tip_close', 'Close'),
            bodyHTML: `<div class="add-layer-menu">${items.map(it => `
                <button class="menu-item" data-add="${it.id}">
                    <i class="${it.icon}"></i>
                    <span class="mi-text">
                        <span class="mi-name">${escapeHtml(it.name)}</span>
                        <span class="mi-desc">${escapeHtml(it.desc)}</span>
                    </span>
                </button>`).join('')}</div>`,
        });
        $$('#modal-root .menu-item').forEach(btn => {
            btn.addEventListener('click', () => {
                const kind = btn.dataset.add;
                App.closeModal();
                if (kind === 'paint') { Editor.newPaintLayer(); return; }
                if (kind === 'image') { Editor.setTool('image'); $('#file-image').click(); return; }
                // the remaining types are placed by clicking on the map
                Editor.setTool(kind);
                App.toast(App.fmt('add_place_hint', 'Now click on the map to place the %s', typeLabel(kind).toLowerCase()), 'info');
            });
        });
    }

    function bindLayerOps() {
        const add = $('#btn-add-layer');
        if (add) { add.addEventListener('click', openAddLayerMenu); }
        $('#lop-up').addEventListener('click', () => Editor.moveObjectLayer(Editor.selectedId, +1));
        $('#lop-down').addEventListener('click', () => Editor.moveObjectLayer(Editor.selectedId, -1));
        $('#lop-dup').addEventListener('click', () => Editor.duplicateObject(Editor.selectedId));
        $('#lop-del').addEventListener('click', () => {
            const o = Editor.getObject(Editor.selectedId);
            if (!o) { return; }
            if (o.locked) { App.toast(T('layer_locked', 'This layer is locked. Unlock it first'), 'warning'); return; }
            Editor.removeObject(o.id);
        });
        Editor.onEvent('layers', renderLayers);
        Editor.onEvent('select', syncSelection);
        Editor.onEvent('objectlive', refreshLive);
        // enquanto se escreve NA TELA o inspector segue o texto
        Editor.onEvent('textedit', () => renderInspector());
    }

    /* ════════ MAPS RAIL ════════ */

    let mapsCatalog = [];
    let mapFilter = 'ls';   // 'ls' | 'cayo'

    async function loadMaps() {
        try {
            const res = await fetch('tiles/maps.json', { cache: 'no-cache' });
            mapsCatalog = await res.json();
        } catch (e) {
            mapsCatalog = [];
        }
        renderMaps();
        populateCayoStyles();
    }

    function populateCayoStyles() {
        const sel = $('#export-cayo-style');
        if (!sel) { return; }
        sel.innerHTML = `<option value="match">${App.t('export_cayo_match', 'Match the base map')}</option>`
            + mapsCatalog.map(m => `<option value="${m.id}">${escapeHtml(m.label)}</option>`).join('');
    }

    function renderMaps(filter) {
        const grid = $('#maps-grid');
        if (!grid) { return; }
        const q = (filter || '').trim().toLowerCase();
        const inGroup = (m) => mapFilter === 'cayo' ? m.cayo : !m.cayo;
        const list = mapsCatalog.filter(m => inGroup(m) &&
            (!q || m.label.toLowerCase().includes(q) || m.id.toLowerCase().includes(q)));
        $('#maps-count').textContent = String(mapsCatalog.filter(inGroup).length || '');
        if (!list.length) {
            grid.innerHTML = `<div class="empty-state small">
                <i class="fa-solid fa-map-location-dot"></i>
                <span>${escapeHtml(q ? App.t('maps_none', 'No maps match') : App.t('maps_loading', 'Loading maps…'))}</span></div>`;
            return;
        }
        grid.innerHTML = '';
        for (const m of list) { grid.appendChild(mapCard(m)); }
    }

    function mapCard(m) {
        const card = document.createElement('div');
        card.className = 'map-card' + (m.id === Editor.currentMap ? ' active' : '');
        card.dataset.map = m.id;
        const fmt = m.cayo ? 'GFX' : (m.native >= 4096 ? 'HD' : (m.format || ''));
        // Cayo tiles are a single minimap_0_0; LS maps use minimap_1_1 as the thumb
        const thumb = m.cayo ? `tiles/${m.id}/minimap_0_0.png` : `tiles/${m.id}/minimap_1_1.png`;
        card.innerHTML = `
            <div class="map-thumb" style="background-image:url('${thumb}')"></div>
            ${fmt ? `<span class="map-fmt">${fmt}</span>` : ''}
            ${m.imported ? `<span class="map-mine">${App.t('maps_mine', 'MINE')}</span>` : ''}
            <div class="map-card-body">
                <div class="map-card-name">${escapeHtml(m.label)}<i class="fa-solid fa-circle-check"></i></div>
                <div class="map-card-desc">${escapeHtml(m.description || '')}</div>
            </div>`;
        card.addEventListener('click', () => {
            if (m.id === Editor.currentMap) { return; }
            // Los Santos ↔ Cayo is a different canvas: the layers cannot come
            // along. v1 switched and silently threw the work away.
            const shapeChange = !!m.cayo !== Editor.isCayo();
            if (shapeChange && Editor.objects.length) {
                App.modal({
                    title: T('map_switch_title', 'Start a new map?'),
                    icon: 'fa-solid fa-triangle-exclamation',
                    danger: true,
                    bodyHTML: `<p>${escapeHtml(T('map_switch_body', 'Cayo Perico and Los Santos are different canvases. Your layers cannot move between them. Switching starts an empty map.'))}</p>
                        <p class="pane-hint">${escapeHtml(T('unsaved_hint', 'To keep them, cancel and press Save first.'))}</p>`,
                    confirmLabel: T('map_switch_ok', 'Switch and start empty'),
                    onConfirm: () => { Editor.setMap(m); currentProject = { id: null, name: '' }; setProjectName(''); },
                });
                return;
            }
            Editor.setMap(m);
        });
        return card;
    }

    function bindMaps() {
        const search = $('#maps-search');
        if (search) { search.addEventListener('input', () => renderMaps(search.value)); }

        // "Use my own map": the conversion happens on disk (tools/import_map),
        // so the pane only explains it and re-reads the catalog afterwards.
        const help = $('#maps-help'), importBtn = $('#maps-import');
        if (importBtn && help) {
            importBtn.addEventListener('click', () => {
                help.hidden = !help.hidden;
                importBtn.classList.toggle('active', !help.hidden);
                if (!help.hidden) { help.scrollIntoView({ block: 'nearest' }); }
            });
        }
        const reload = $('#maps-reload');
        if (reload) {
            reload.addEventListener('click', async () => {
                const before = mapsCatalog.length;
                await loadMaps();
                const added = mapsCatalog.length - before;
                App.toast(added > 0
                    ? App.t('maps_reload_new', 'Found new maps: ') + added
                    : App.t('maps_reload_none', 'No new maps. Did you restart the resource after importing?'),
                    added > 0 ? 'success' : 'info');
            });
        }
        $$('.maps-toggle .seg-btn').forEach(btn => {
            btn.addEventListener('click', () => {
                mapFilter = btn.dataset.mapfilter;
                $$('.maps-toggle .seg-btn').forEach(b => b.classList.toggle('active', b === btn));
                if (search) { search.value = ''; }
                renderMaps();
            });
        });
        // A base tile that fails to load leaves a blank square on the canvas.
        // Say which one, instead of leaving the map looking half-empty.
        Editor.onEvent('tileerror', (info) => {
            App.toast(App.fmt('tiles_failed', '%s/%s tiles of "%s" failed to load: %s',
                info.missing.length, info.expected, info.map, info.missing.join(', ')), 'error');
        });
        Editor.onEvent('map', () => {
            const cur = mapsCatalog.find(x => x.id === Editor.currentMap);
            // the theme swatches preview the active base map
            renderThemeCards();
            // keep the LS/Cayo toggle in sync with the active map's group
            const wantFilter = (cur && cur.cayo) ? 'cayo' : 'ls';
            if (wantFilter !== mapFilter) {
                mapFilter = wantFilter;
                $$('.maps-toggle .seg-btn').forEach(b => b.classList.toggle('active', b.dataset.mapfilter === mapFilter));
                renderMaps();
            }
            $$('#maps-grid .map-card').forEach(c =>
                c.classList.toggle('active', c.dataset.map === Editor.currentMap));
            if (cur) { App.toast(cur.label, 'info'); }
            syncCanvasTitle();
        });
    }

    /* ════════ POSTALS ════════ */

    const POSTAL_FONTS = ['Outfit', 'Inter', 'Oswald', 'Bebas Neue', 'Anton',
        'Montserrat', 'Roboto Condensed', 'Righteous', 'Archivo Black', 'Teko'];

    // Postal sets bundled with the resource (html/postals/<id>.json).
    // id -> display name shown as the active set name.
    const POSTAL_PRESETS = { ocrp: 'OCRP', new: 'New', oulsen: 'Oulsen' };

    function parsePostals(text) {
        text = (text || '').trim();
        if (!text) { return []; }
        const out = [];
        // JSON array first
        if (text[0] === '[' || text[0] === '{') {
            try {
                let data = JSON.parse(text);
                if (!Array.isArray(data)) {
                    const nested = data.postals || data.points || data.codes;
                    if (Array.isArray(nested)) {
                        data = nested;
                    } else {
                        // Keyed map shape: { "100": { x, y }, ... }, what the
                        // fivem-tools.com postals.json ships (and our bundled
                        // OCRP / New / Oulsen sets). The key IS the code.
                        data = Object.keys(nested || data).map((code) => {
                            const v = (nested || data)[code] || {};
                            return { code, x: v.x, y: v.y };
                        });
                    }
                }
                for (const p of data) {
                    const code = p.code != null ? p.code : (p.number != null ? p.number : p.postal);
                    const x = Number(p.x), y = Number(p.y);
                    if (code != null && isFinite(x) && isFinite(y)) { out.push({ code: String(code), x, y }); }
                }
                return out;
            } catch (e) { /* fall through to CSV */ }
        }
        // CSV / lines: code,x,y  (header line auto-skipped)
        for (const line of text.split(/\r?\n/)) {
            const parts = line.split(/[,;\t]/).map(s => s.trim());
            if (parts.length < 3) { continue; }
            const code = parts[0], x = Number(parts[1]), y = Number(parts[2]);
            if (code && isFinite(x) && isFinite(y) && !/[a-z]/i.test(parts[1])) {
                out.push({ code: String(code), x, y });
            }
        }
        return out;
    }

    function generateGridPostals() {
        const wb = App.state.config.worldBounds || { left: -4137.4, top: 8397.6, right: 4860.5, bottom: -5099.4 };
        const step = 500;
        const pts = [];
        let n = 1;
        // top -> bottom, left -> right, numbered sequentially (like real postal sets)
        for (let y = wb.top; y >= wb.bottom; y -= step) {
            for (let x = wb.left; x <= wb.right; x += step) {
                pts.push({ code: String(n++), x: Math.round(x), y: Math.round(y) });
            }
        }
        return pts;
    }

    const postalColorCtls = {};     // style key -> colour control

    function syncPostalUI() {
        const P = Editor.getPostals();
        const s = P.style;
        $('#postal-enabled').checked = P.enabled;
        $('#postal-ingame').checked = P.ingameScript;
        $('#postal-set-name').textContent = P.setName || 'New';
        $('#postal-count').textContent = String(P.points.length);
        for (const k of Object.keys(postalColorCtls)) { postalColorCtls[k].setValue(s[k]); }
        $('#ps-size').value = s.size; $('#ps-size-val').textContent = s.size;
        $('#ps-opacity').value = s.opacity; $('#ps-opacity-val').textContent = s.opacity + '%';
        $('#ps-outline').checked = s.outline;
        $('#ps-outline-w').value = s.outlineWidth; $('#ps-outline-w-val').textContent = s.outlineWidth;
        $('#ps-shadow').checked = s.shadow;
        $('#ps-shadow-blur').value = s.shadowBlur; $('#ps-shadow-blur-val').textContent = s.shadowBlur;
        $('#ps-shadow-off').value = s.shadowOffset; $('#ps-shadow-off-val').textContent = s.shadowOffset;
        const fontSel = $('#ps-font');
        if (fontSel && !fontSel.options.length) {
            fontSel.innerHTML = POSTAL_FONTS.map(f => `<option>${f}</option>`).join('');
        }
        if (fontSel) { fontSel.value = s.font; }
        renderOverrides();
    }

    function renderOverrides() {
        const P = Editor.getPostals();
        const list = $('#postal-ov-list');
        const codes = Object.keys(P.overrides);
        if (!codes.length) {
            list.innerHTML = `<div class="empty-state small"><i class="fa-solid fa-signs-post"></i><span>${App.t('postal_no_ov', 'No per-code overrides')}</span></div>`;
            return;
        }
        // Codes present in the set that is actually loaded. An override on a
        // code that isn't there can never show up, which reads as "broken".
        const present = new Set(P.points.map(p => String(p.code)));
        list.innerHTML = '';
        for (const code of codes) {
            const ov = P.overrides[code];
            const missing = P.points.length > 0 && !present.has(String(code));
            const row = document.createElement('div');
            row.className = 'postal-ov-row' + (missing ? ' is-missing' : '');
            row.innerHTML = `
                <span class="ov-code mono">${escapeHtml(code)}</span>
                <span class="ov-color"></span>
                ${missing ? `<i class="fa-solid fa-triangle-exclamation ov-warn"
                                title="${escapeHtml(App.t('postal_ov_missing', 'This code is not in the loaded set'))}"></i>` : ''}
                <span class="ov-spacer"></span>
                <button class="btn-icon sm danger" data-tip="${escapeHtml(T('tip_delete', 'Delete'))}"><i class="fa-solid fa-trash"></i></button>`;
            const setOv = (hex) => Editor.setPostalOverride(code, { color: hex });
            row.querySelector('.ov-color').appendChild(ApexColor.control(ov.color || P.style.color, {
                onInput: setOv, onChange: setOv, onCancel: setOv,
            }));
            // Re-render HERE rather than from the 'postals' event: that event
            // also fires while the colour picker is being dragged, and
            // rebuilding the list mid-drag would rip the <input> out.
            row.querySelector('button').addEventListener('click', () => {
                Editor.clearPostalOverride(code);
                renderOverrides();
            });
            list.appendChild(row);
        }
    }

    /* ── posição do conjunto de postais ──────────────────────
       Os conjuntos prontos foram desenhados para outros mapas e caem
       quase sempre uns metros ao lado. Isto move os 1687 de uma vez,
       mostra a posição exata (para se poder repetir a partir de um
       screenshot) e fica guardado no projeto e no /gps exportado. */
    function syncPostalOffset() {
        const o = Editor.getPostalOffset();
        const x = $('#postal-off-x'), y = $('#postal-off-y'), read = $('#postal-off-read');
        if (x && document.activeElement !== x) { x.value = Math.round(o.x); }
        if (y && document.activeElement !== y) { y.value = Math.round(o.y); }
        if (read) { read.textContent = `${o.x.toFixed(1)}, ${o.y.toFixed(1)}`; }
    }

    function bindPostalOffset() {
        const apply = () => {
            Editor.setPostalOffset(Number($('#postal-off-x').value) || 0,
                Number($('#postal-off-y').value) || 0);
            syncPostalOffset();
        };
        ['#postal-off-x', '#postal-off-y'].forEach(sel => {
            const el = $(sel);
            if (el) { el.addEventListener('input', apply); }
        });
        $$('.postal-nudge [data-nudge]').forEach(btn => {
            btn.addEventListener('click', () => {
                const [dx, dy] = btn.dataset.nudge.split(',').map(Number);
                Editor.nudgePostals(dx, dy);
                syncPostalOffset();
            });
        });
        const drag = $('#postal-drag');
        if (drag) {
            drag.addEventListener('click', () => {
                Editor.setTool('postalmove');
                App.toast(App.t('postal_drag_hint', 'Drag anywhere on the map to move the whole postal set'), 'info');
            });
        }
        const reset = $('#postal-offset-reset');
        if (reset) {
            reset.addEventListener('click', () => { Editor.setPostalOffset(0, 0); syncPostalOffset(); });
        }
        Editor.onEvent('postals', syncPostalOffset);
        syncPostalOffset();
    }

    function bindPostals() {
        bindPostalOffset();
        $('#postal-enabled').addEventListener('change', (e) => Editor.setPostalEnabled(e.target.checked));
        $('#postal-ingame').addEventListener('change', (e) => Editor.setPostalIngame(e.target.checked));

        $('#postal-import').addEventListener('click', () => {
            App.modal({
                title: App.t('postal_import', 'Import'),
                icon: 'fa-solid fa-file-import',
                wide: true,
                bodyHTML: `
                    <p>${App.t('postal_import_hint', 'Paste a postal set. A JSON array of {code, x, y} or CSV lines "code,x,y". Works with OCRP / Oulsen exports.')}</p>
                    <input id="postal-import-name" class="input" type="text" placeholder="Set name" value="Imported">
                    <textarea id="postal-import-data" class="input textarea" rows="8" spellcheck="false" placeholder='[{"code":"100","x":0.0,"y":0.0}, ...]'></textarea>`,
                confirmLabel: App.t('postal_import', 'Import'),
                onConfirm: () => {
                    const name = ($('#postal-import-name') || {}).value || 'Imported';
                    const pts = parsePostals(($('#postal-import-data') || {}).value || '');
                    if (!pts.length) { App.toast(App.t('postal_import_empty', 'No valid postals found'), 'error'); return; }
                    Editor.setPostalPoints(pts, name);
                    Editor.setPostalEnabled(true);
                    syncPostalUI();
                    App.toast(App.fmt('postal_imported', '%s postals imported', pts.length), 'success');
                },
            });
        });

        $('#postal-grid').addEventListener('click', () => {
            const pts = generateGridPostals();
            Editor.setPostalPoints(pts, 'Grid');
            Editor.setPostalEnabled(true);
            syncPostalUI();
            App.toast(App.fmt('postal_grid_made', 'Generated %s grid postals', pts.length), 'success');
        });

        $('#postal-clear').addEventListener('click', () => {
            Editor.setPostalPoints([], 'New');
            syncPostalUI();
        });

        // Style back to the shipped defaults (and drop every per-code
        // override). The imported set is untouched. that's Clear's job.
        $('#postal-style-reset').addEventListener('click', () => {
            Editor.resetPostalStyle();
            syncPostalUI();
            renderOverrides();
            App.toast(App.t('postal_reset_done', 'Postal style reset'), 'success');
        });

        // Bundled postal sets (html/postals/*.json, keyed { code: {x,y} }).
        // Fetched on demand so the ~110 KB of coordinates never load unless asked.
        document.querySelectorAll('[data-postal-preset]').forEach((btn) => {
            btn.addEventListener('click', async () => {
                const id = btn.getAttribute('data-postal-preset');
                const label = POSTAL_PRESETS[id] || id;
                if (btn.disabled) { return; }
                btn.disabled = true;
                try {
                    const res = await fetch(`./postals/${id}.json`, { cache: 'force-cache' });
                    if (!res.ok) { throw new Error(`HTTP ${res.status}`); }
                    const pts = parsePostals(await res.text());
                    if (!pts.length) { throw new Error('empty set'); }
                    Editor.setPostalPoints(pts, label);
                    Editor.setPostalEnabled(true);
                    syncPostalUI();
                    App.toast(App.fmt('postal_imported', '%s postals imported', pts.length), 'success');
                } catch (e) {
                    App.toast(App.fmt('postal_preset_fail', 'Could not load the %s postal set', label), 'error');
                } finally {
                    btn.disabled = false;
                }
            });
        });

        // style controls
        const styleBind = (id, key, isRange, unit, labelId) => {
            const el = $(id);
            el.addEventListener('input', () => {
                let v = el.type === 'checkbox' ? el.checked : (isRange ? Number(el.value) : el.value);
                if (labelId) { $(labelId).textContent = v + (unit || ''); }
                const patch = {}; patch[key] = v;
                Editor.setPostalStyle(patch);
            });
        };
        // colours: the studio's own picker (the native input is dead in CEF)
        const S0 = Editor.getPostals().style;
        [['#ps-color-slot', 'color'], ['#ps-outline-color-slot', 'outlineColor'], ['#ps-shadow-color-slot', 'shadowColor']]
            .forEach(([sel, key]) => {
                const slot = $(sel);
                if (!slot) { return; }
                const set = (hex) => Editor.setPostalStyle({ [key]: hex });
                postalColorCtls[key] = ApexColor.control(S0[key], { onInput: set, onChange: set, onCancel: set });
                slot.appendChild(postalColorCtls[key]);
            });
        $('#ps-font').addEventListener('change', () => Editor.setPostalStyle({ font: $('#ps-font').value }));
        styleBind('#ps-size', 'size', true, '', '#ps-size-val');
        styleBind('#ps-opacity', 'opacity', true, '%', '#ps-opacity-val');
        styleBind('#ps-outline', 'outline');
        styleBind('#ps-outline-w', 'outlineWidth', true, '', '#ps-outline-w-val');
        styleBind('#ps-shadow', 'shadow');
        styleBind('#ps-shadow-blur', 'shadowBlur', true, '', '#ps-shadow-blur-val');
        styleBind('#ps-shadow-off', 'shadowOffset', true, '', '#ps-shadow-off-val');

        const addOverride = () => {
            const code = ($('#postal-ov-code').value || '').trim();
            if (!code) { return; }
            const P = Editor.getPostals();
            if (!P.points.length) {
                App.toast(App.t('postal_ov_no_set', 'Load a postal set first'), 'warning');
                return;
            }
            // Silently accepting a code that is not in the set is what made
            // this look broken: nothing could ever change on the map.
            if (!P.points.some(p => String(p.code) === code)) {
                App.toast(App.fmt('postal_ov_unknown', 'Postal %s is not in "%s"', code, P.setName || 'this set'), 'warning');
                return;
            }
            Editor.setPostalOverride(code, { color: P.style.color });
            $('#postal-ov-code').value = '';
            renderOverrides();
        };
        $('#postal-ov-add').addEventListener('click', addOverride);
        $('#postal-ov-code').addEventListener('keydown', (e) => {
            if (e.key === 'Enter') { e.preventDefault(); addOverride(); }
        });

        Editor.onEvent('postals', () => {
            $('#postal-count').textContent = String(Editor.getPostals().points.length);
            $('#postal-set-name').textContent = Editor.getPostals().setName || 'New';
        });
    }

    /* ════════ THEMES ════════ */

    const THEMES = [
        { id: 'original', name: 'Original', t: { hue: 0, sat: 100, bri: 100, con: 100, tintAmt: 0 } },
        { id: 'noir', name: 'Noir', t: { hue: 0, sat: 0, bri: 82, con: 118, tintAmt: 0 } },
        { id: 'midnight', name: 'Midnight', t: { hue: 0, sat: 42, bri: 52, con: 116, tint: '#0B1B4A', tintAmt: 38 } },
        { id: 'blueprint', name: 'Blueprint', t: { hue: 0, sat: 12, bri: 84, con: 122, tint: '#1F5EFF', tintAmt: 44 } },
        { id: 'sepia', name: 'Vintage', t: { hue: -18, sat: 58, bri: 104, con: 96, tint: '#B98A4A', tintAmt: 22 } },
        { id: 'emerald', name: 'Emerald', t: { hue: 62, sat: 82, bri: 92, con: 108, tint: '#1C7E50', tintAmt: 14 } },
        { id: 'inferno', name: 'Inferno', t: { hue: -48, sat: 118, bri: 88, con: 112, tint: '#8A1E12', tintAmt: 18 } },
        { id: 'toner', name: 'Toner', t: { hue: 0, sat: 0, bri: 122, con: 138, tintAmt: 0 } },
        { id: 'frost', name: 'Frost', t: { hue: 18, sat: 62, bri: 108, con: 104, tint: '#9CC7FF', tintAmt: 18 } },
        { id: 'desert', name: 'Desert', t: { hue: -12, sat: 86, bri: 102, con: 104, tint: '#D9A45B', tintAmt: 16 } },
    ];
    const MAX_LOOKS = 24;
    const MAX_RULES = 12;

    function cssFilterOf(t) {
        return `hue-rotate(${t.hue || 0}deg) saturate(${t.sat != null ? t.sat : 100}%) brightness(${t.bri != null ? t.bri : 100}%) contrast(${t.con != null ? t.con : 100}%)`;
    }

    /* Theme swatches preview the CURRENT base map. The tile lives inside the
       map's own folder: `tiles/minimap_1_0.png` (no folder) does not exist,
       so every swatch used to 404 on that one name. Cayo has a single tile. */
    function themeThumbUrl() {
        const id = String(Editor.currentMap || 'original');
        return id.indexOf('cayo-') === 0
            ? `tiles/${id}/minimap_0_0.png`
            : `tiles/${id}/minimap_1_0.png`;
    }

    // what a theme card applies: the look's filter + tint, KEEPING the
    // recolor rules (they are their own customisation, not part of a preset)
    function applyPreset(t, id) {
        Editor.setTheme(Object.assign({ hue: 0, sat: 100, bri: 100, con: 100, tintAmt: 0, tint: Editor.theme.tint }, t), id);
        syncThemeSliders();
        renderThemeCards();
    }

    function themeCard(id, name, t, extra) {
        const card = document.createElement('div');
        card.className = 'theme-card' + (Editor.theme.preset === id ? ' active' : '');
        card.dataset.theme = id;
        card.innerHTML = `
            <div class="theme-thumb" style="background-image:url('${themeThumbUrl()}');filter:${cssFilterOf(t)}"></div>
            <div class="theme-name"></div>`;
        card.querySelector('.theme-name').textContent = name;
        if (extra) { extra(card); }
        return card;
    }

    function renderThemeCards() {
        const grid = $('#theme-grid');
        grid.innerHTML = '';
        for (const th of THEMES) {
            const card = themeCard(th.id, T('theme_' + th.id, th.name), th.t);
            card.addEventListener('click', () => applyPreset(th.t, th.id));
            grid.appendChild(card);
        }
        renderLooks();
    }

    /* ── saved looks (per player) ─────────────────────────────
       "My looks": the current theme (filter, tint AND recolor rules):
       saved under a name, available in every project from then on. */
    function looks() {
        const l = App.prefs().looks;
        return Array.isArray(l) ? l.filter(x => x && x.id && x.t) : [];
    }

    function renderLooks() {
        const grid = $('#looks-grid');
        if (!grid) { return; }
        const list = looks();
        grid.innerHTML = '';
        if (!list.length) {
            grid.innerHTML = `<div class="empty-state small"><i class="fa-regular fa-bookmark"></i><span></span></div>`;
            grid.querySelector('span').textContent = T('looks_empty', 'Nothing saved yet: tune a look and save it here');
            return;
        }
        for (const lk of list) {
            const id = 'look:' + lk.id;
            const card = themeCard(id, lk.name, lk.t, (c) => {
                const n = (lk.t.recolor || []).filter(r => r && r.on !== false).length;
                if (n) {
                    const badge = document.createElement('span');
                    badge.className = 'look-badge mono';
                    badge.textContent = '+' + n;
                    badge.title = T('looks_rules', 'Colour changes in this look');
                    c.appendChild(badge);
                }
                const del = document.createElement('button');
                del.className = 'look-del';
                del.innerHTML = '<i class="fa-solid fa-xmark"></i>';
                del.setAttribute('data-tip', T('tip_delete', 'Delete'));
                del.addEventListener('click', (e) => {
                    e.stopPropagation();
                    App.setPref('looks', looks().filter(x => x.id !== lk.id));
                    renderLooks();
                });
                c.appendChild(del);
            });
            card.addEventListener('click', () => {
                const t = JSON.parse(JSON.stringify(lk.t));
                Editor.setTheme(Object.assign({ recolor: [] }, t), id);
                syncThemeSliders();
                renderThemeCards();
                renderRecolor();
                App.toast(App.fmt('look_applied', 'Look "%s" applied', lk.name), 'success');
            });
            grid.appendChild(card);
        }
    }

    function saveLook() {
        if (looks().length >= MAX_LOOKS) {
            App.toast(App.fmt('looks_full', 'You can keep up to %s looks. Delete one first', MAX_LOOKS), 'warning');
            return;
        }
        App.modal({
            title: T('looks_save', 'Save this look'),
            icon: 'fa-regular fa-bookmark',
            bodyHTML: `<p>${escapeHtml(T('looks_save_hint', 'The colours, tint and colour changes of the map, saved under a name. Ready for any project.'))}</p>
                <input id="look-name" class="input" type="text" maxlength="28" spellcheck="false" autocomplete="off">`,
            confirmLabel: T('save', 'Save'),
            onConfirm: () => {
                const name = (($('#look-name') || {}).value || '').trim();
                if (!name) { App.toast(T('looks_need_name', 'Give the look a name'), 'warning'); return false; }
                const th = Editor.theme;
                const t = {
                    hue: th.hue, sat: th.sat, bri: th.bri, con: th.con, tint: th.tint, tintAmt: th.tintAmt,
                    recolor: (th.recolor || []).map(r => Object.assign({}, r)),
                };
                const id = Date.now().toString(36);
                App.setPref('looks', [{ id, name, t }].concat(looks()).slice(0, MAX_LOOKS));
                Editor.setTheme({}, 'look:' + id);
                renderThemeCards();
                App.toast(App.fmt('look_saved', 'Look "%s" saved', name), 'success');
                return true;
            },
        });
        setTimeout(() => { const i = $('#look-name'); if (i) { i.value = T('looks_default_name', 'My look'); i.focus(); i.select(); } }, 40);
    }

    /* ── recolor rules ───────────────────────────────────────
       "Turn this colour into that one", over the whole base map: the sea
       teal, the land darker, the roads gold. Applied after the filter and
       the tint, shown live, and baked into the export by make_ytd with the
       exact same maths (recolor.js ↔ make_ytd.js). */
    function recolorRules() { return (Editor.theme.recolor || []).map(r => Object.assign({}, r)); }

    let recolorTimer = null;
    function setRecolor(rules, rerender) {
        Editor.setTheme({ recolor: rules }, Editor.theme.preset && Editor.theme.preset.indexOf('look:') === 0 ? 'custom' : Editor.theme.preset);
        if (rerender !== false) { renderRecolor(); }
    }

    function pickRecolorSource(onHex) {
        switchTab('themes');
        App.toast(T('recolor_pick_hint', 'Click the colour on the map you want to change, Esc cancels'), 'info');
        Editor.requestPick((hex) => { if (hex) { onHex(hex); } }, 'base');
    }

    function addRecolorRule() {
        if (recolorRules().length >= MAX_RULES) {
            App.toast(App.fmt('recolor_full', 'Up to %s colour changes per map', MAX_RULES), 'warning');
            return;
        }
        pickRecolorSource((hex) => {
            const rules = recolorRules();
            rules.push({ from: hex, to: hex, tol: 18, on: true });
            setRecolor(rules);
            // straight to "into what?": open the target picker of the new row
            setTimeout(() => {
                const rows = $$('#recolor-list .rc-row');
                const last = rows[rows.length - 1];
                const btn = last && last.querySelector('.rc-to .cp-btn');
                if (btn) { btn.click(); }
            }, 30);
        });
    }

    function renderRecolor() {
        const list = $('#recolor-list');
        if (!list) { return; }
        const rules = recolorRules();
        const count = $('#recolor-count');
        if (count) { count.textContent = rules.length ? String(rules.length) : ''; }
        list.innerHTML = '';
        if (!rules.length) {
            list.innerHTML = `<div class="empty-state small"><i class="fa-solid fa-fill-drip"></i><span></span></div>`;
            list.querySelector('span').textContent = T('recolor_empty', 'No colour changes: add one and click a colour on the map');
            return;
        }
        rules.forEach((r, i) => {
            const row = document.createElement('div');
            row.className = 'rc-row' + (r.on === false ? ' off' : '');
            row.innerHTML = `
                <label class="rc-on" data-tip="${escapeHtml(T('recolor_toggle', 'On / off'))}"><input type="checkbox" ${r.on !== false ? 'checked' : ''}></label>
                <button type="button" class="rc-from" data-tip="${escapeHtml(T('recolor_from_tip', 'Colour on the map. Click to pick it again'))}">
                    <span class="rc-sw" style="background:${escapeHtml(r.from)}"></span><i class="fa-solid fa-eye-dropper"></i></button>
                <i class="fa-solid fa-arrow-right rc-arrow"></i>
                <span class="rc-to"></span>
                <span class="rc-spacer"></span>
                <button type="button" class="btn-icon sm danger rc-del" data-tip="${escapeHtml(T('tip_delete', 'Delete'))}"><i class="fa-solid fa-trash"></i></button>
                <div class="rc-tol">
                    <span class="micro-label">${escapeHtml(T('recolor_tol', 'Reach'))}</span>
                    <input type="range" min="0" max="100" value="${Math.round(+r.tol || 0)}">
                    <span class="mono opt-val">${Math.round(+r.tol || 0)}</span>
                </div>`;
            row.querySelector('.rc-to').appendChild(ApexColor.control(r.to, {
                title: T('recolor_to', 'New colour'),
                onInput: (hex) => {
                    const rs = recolorRules();
                    if (!rs[i]) { return; }
                    rs[i].to = hex;
                    setRecolor(rs, false);
                },
                onChange: () => {},
                onCancel: (hex) => {
                    const rs = recolorRules();
                    if (!rs[i]) { return; }
                    rs[i].to = hex;
                    setRecolor(rs, false);
                },
            }));
            row.querySelector('.rc-on input').addEventListener('change', (e) => {
                const rs = recolorRules();
                rs[i].on = e.target.checked;
                setRecolor(rs);
            });
            row.querySelector('.rc-from').addEventListener('click', () => {
                pickRecolorSource((hex) => {
                    const rs = recolorRules();
                    if (!rs[i]) { return; }
                    rs[i].from = hex;
                    setRecolor(rs);
                });
            });
            row.querySelector('.rc-del').addEventListener('click', () => {
                const rs = recolorRules();
                rs.splice(i, 1);
                setRecolor(rs);
            });
            const tol = row.querySelector('.rc-tol input');
            const tolVal = row.querySelector('.rc-tol .opt-val');
            tol.addEventListener('input', () => {
                tolVal.textContent = tol.value;
                clearTimeout(recolorTimer);
                // the restyle is coalesced per frame anyway; this just keeps
                // the list from re-rendering under the slider
                const rs = recolorRules();
                rs[i].tol = Number(tol.value);
                setRecolor(rs, false);
            });
            list.appendChild(row);
        });
    }

    let tintCtl = null;
    function syncThemeSliders() {
        const t = Editor.theme;
        $('#adj-hue').value = t.hue; $('#adj-hue-val').textContent = t.hue + '°';
        $('#adj-sat').value = t.sat; $('#adj-sat-val').textContent = t.sat + '%';
        $('#adj-bri').value = t.bri; $('#adj-bri-val').textContent = t.bri + '%';
        $('#adj-con').value = t.con; $('#adj-con-val').textContent = t.con + '%';
        $('#adj-tint-amt').value = t.tintAmt; $('#adj-tint-val').textContent = t.tintAmt + '%';
        if (tintCtl) { tintCtl.setValue(t.tint || '#1F5EFF'); }
        renderRecolor();
    }

    function bindThemes() {
        const bind = (id, key, unit, labelSel) => {
            const el = $(id);
            const label = $(labelSel || (id + '-val'));
            el.addEventListener('input', () => {
                if (label) { label.textContent = el.value + unit; }
                const patch = {};
                patch[key] = Number(el.value);
                Editor.setTheme(patch, 'custom');
                renderThemeCards();
            });
        };
        bind('#adj-hue', 'hue', '°');
        bind('#adj-sat', 'sat', '%');
        bind('#adj-bri', 'bri', '%');
        bind('#adj-con', 'con', '%');
        bind('#adj-tint-amt', 'tintAmt', '%', '#adj-tint-val');
        const slot = $('#adj-tint-slot');
        if (slot) {
            const setTint = (hex) => { Editor.setTheme({ tint: hex }, 'custom'); };
            tintCtl = ApexColor.control(Editor.theme.tint || '#1F5EFF', {
                title: T('theme_tint_color', 'Tint colour'),
                onInput: setTint,
                onChange: (hex) => { setTint(hex); renderThemeCards(); },
                onCancel: setTint,
            });
            slot.appendChild(tintCtl);
        }
        $('#btn-theme-reset').addEventListener('click', () => applyPreset(THEMES[0].t, 'original'));
        const add = $('#recolor-add');
        if (add) { add.addEventListener('click', addRecolorRule); }
        const clr = $('#recolor-clear');
        if (clr) {
            clr.addEventListener('click', () => {
                if (!recolorRules().length) { return; }
                setRecolor([]);
                App.toast(T('recolor_cleared', 'Colour changes removed'), 'info');
            });
        }
        const save = $('#looks-save');
        if (save) { save.addEventListener('click', saveLook); }
        Editor.onEvent('theme', () => {
            // the tint swatch / sliders follow a look, a project load or undo
            if (tintCtl) { tintCtl.setValue(Editor.theme.tint || '#1F5EFF'); }
        });
        syncThemeSliders();
    }

    /* ════════ PROJECTS ════════ */

    function refreshProjects() {
        App.post('projectList');
    }

    /* Anything that would REPLACE the open map (opening a project, a new map,
       restoring an autosave) asks first when there are unsaved changes. v1
       just loaded over them. */
    function guardDirty(proceed) {
        if (!Editor.dirty) { proceed(); return; }
        App.modal({
            title: T('unsaved_title', 'Unsaved changes'),
            icon: 'fa-solid fa-triangle-exclamation',
            danger: true,
            bodyHTML: `<p>${escapeHtml(T('unsaved_body', 'This map has changes that are not saved. If you continue they are lost.'))}</p>
                <p class="pane-hint">${escapeHtml(T('unsaved_hint', 'To keep them, cancel and press Save first.'))}</p>`,
            confirmLabel: T('unsaved_discard', 'Discard and continue'),
            cancelLabel: T('unsaved_keep', 'Keep editing'),
            onConfirm: () => { proceed(); },
        });
    }

    function fmtWhen(sec) {
        if (!sec) { return ''; }
        const d = new Date(sec * 1000);
        const mins = Math.round((Date.now() - d.getTime()) / 60000);
        if (mins < 1) { return T('when_now', 'just now'); }
        if (mins < 60) { return App.fmt('when_min', '%s min ago', mins); }
        const hrs = Math.round(mins / 60);
        if (hrs < 24) { return App.fmt('when_hr', '%s h ago', hrs); }
        return d.toLocaleDateString() + ' ' + d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    }

    function mapLabel(id) {
        const m = mapsCatalog.find(x => x.id === id);
        return m ? m.label : (id || '');
    }

    App.on('projectsList', (p) => {
        const grid = $('#projects-mine');
        const items = p.items || [];
        const count = $('#projects-count');
        if (count) { count.textContent = items.length ? String(items.length) : ''; }
        if (!items.length) {
            grid.innerHTML = `<div class="empty-state small">
                <i class="fa-regular fa-folder-open"></i>
                <span>${escapeHtml(T('projects_empty', 'No projects saved yet'))}</span></div>`;
            return;
        }
        grid.innerHTML = '';
        for (const it of items) {
            const card = document.createElement('div');
            card.className = 'project-card' + (it.id === currentProject.id ? ' selected' : '');
            card.innerHTML = `
                <div class="project-thumb">${it.thumb
                    ? `<img src="${escapeHtml(it.thumb)}" alt="">`
                    : '<i class="fa-solid fa-map"></i>'}</div>
                <div class="project-body">
                    <div class="project-name"></div>
                    <div class="project-meta mono"></div>
                    ${it.map ? '<div class="project-map"></div>' : ''}
                </div>
                <div class="project-actions">
                    <button class="btn-icon sm" data-act="rename" data-tip="${escapeHtml(T('rename', 'Rename'))}"><i class="fa-solid fa-pen"></i></button>
                    <button class="btn-icon sm danger" data-act="del" data-tip="${escapeHtml(T('tip_delete', 'Delete'))}"><i class="fa-solid fa-trash"></i></button>
                </div>`;
            card.querySelector('.project-name').textContent = it.name;
            card.querySelector('.project-meta').textContent = fmtWhen(it.savedAt);
            const ml = card.querySelector('.project-map');
            if (ml) { ml.textContent = mapLabel(it.map); }
            card.addEventListener('click', (e) => {
                const act = e.target.closest('[data-act]');
                if (act) {
                    if (act.dataset.act === 'del') { confirmDeleteProject(it); }
                    if (act.dataset.act === 'rename') { renameProject(it); }
                    return;
                }
                if (it.id === currentProject.id && !Editor.dirty) { return; }
                guardDirty(() => {
                    App.toast(T('project_loading', 'Opening…'), 'info');
                    App.post('projectLoad', { id: it.id });
                });
            });
            grid.appendChild(card);
        }
    });

    function confirmDeleteProject(it) {
        App.modal({
            title: it.name,
            icon: 'fa-solid fa-trash',
            danger: true,
            bodyHTML: `<p>${escapeHtml(T('project_delete_confirm', 'Delete this project? This cannot be undone.'))}</p>`,
            confirmLabel: T('tip_delete', 'Delete'),
            onConfirm: async () => {
                await App.post('projectDelete', { id: it.id });
                if (currentProject.id === it.id) { currentProject = { id: null, name: '' }; }
                refreshProjects();
            },
        });
    }

    function renameProject(it) {
        App.modal({
            title: T('rename', 'Rename'),
            icon: 'fa-solid fa-pen',
            bodyHTML: `<input id="rename-input" class="input" type="text" maxlength="60" value="${escapeHtml(it.name)}">`,
            confirmLabel: T('save', 'Save'),
            onConfirm: () => {
                const name = (($('#rename-input') || {}).value || '').trim();
                if (!name) { App.toast(T('name_needed', 'Type a name'), 'warning'); return false; }
                App.post('projectRename', { id: it.id, name }).then(() => {
                    if (currentProject.id === it.id) { setProjectName(name); }
                    refreshProjects();
                });
                return true;
            },
        });
        setTimeout(() => { const i = $('#rename-input'); if (i) { i.focus(); i.select(); } }, 60);
    }

    function setProjectName(name) {
        currentProject.name = name || '';
        $('#project-name').textContent = name || T('project_untitled', 'Untitled map');
        $('#project-name-input').value = name || '';
    }

    // a blank map (same base map), no project attached
    function newProject() {
        guardDirty(() => {
            Editor.resetAll();
            currentProject = { id: null, name: '' };
            setProjectName('');
            syncThemeSliders();
            renderThemeCards();
            syncPostalUI();
            Editor.markClean();
            refreshProjects();
            App.toast(T('project_new_done', 'New blank map'), 'info');
        });
    }

    let saveBusy = false;
    let saveTimeout = null;

    async function buildSavePayload(extra) {
        const state = await Editor.serializeAsync();
        return Object.assign({
            id: currentProject.id,
            name: (($('#project-name-input').value || currentProject.name || '').trim()) || T('project_untitled', 'Untitled map'),
            thumb: Editor.thumbnail(160),
            state,
        }, extra || {});
    }

    function payloadSize(payload) {
        try { return JSON.stringify(payload).length; } catch (e) { return -1; }
    }

    async function saveProject() {
        if (saveBusy) { return; }
        if (Editor.isEditingText()) { Editor.commitTextEdit(); }
        saveBusy = true;
        App.toast(T('saving', 'Saving…'), 'info');
        // codifica as camadas de pintura fora da thread principal (um PNG de
        // 2048×3072 por camada de uma vez só pendurava o jogo ao guardar)
        let payload;
        try { payload = await buildSavePayload(); }
        catch (e) {
            saveBusy = false;
            App.toast(T('project_save_serialize', 'This project could not be prepared for saving'), 'error');
            return;
        }
        setProjectName(payload.name);

        // The server silently DROPS a blob over the limit. No reply, so the
        // UI would wait forever. Check here and say something useful instead.
        const limit = App.state.config.maxTransferBytes || (24 * 1024 * 1024);
        const size = payloadSize(payload);
        if (size < 0) {
            saveBusy = false;
            App.toast(T('project_save_serialize', 'This project could not be prepared for saving'), 'error');
            return;
        }
        if (size > limit) {
            saveBusy = false;
            App.toast(App.fmt('project_too_big',
                'Project is too large to save (%s MB, limit %s MB). Flatten or delete a paint layer',
                (size / 1048576).toFixed(1), Math.round(limit / 1048576)), 'error');
            return;
        }

        /* The upload reports every piece that lands, so the guard watches for
           SILENCE, not total time: v2.0.0 gave up after a flat 30 s, which a
           big map on a home upload needs more than, and said "the server did
           not answer" while the upload was still going. */
        const watch = (ms) => {
            clearTimeout(saveTimeout);
            saveTimeout = setTimeout(() => {
                if (!saveBusy) { return; }
                endSave();
                App.toast(T('project_save_timeout', 'The server did not answer the save. Check the server console'), 'error');
            }, ms);
        };
        watch(60000);
        setSaveProgress(0);

        const res = await App.sendBlob('project', payload, {
            onTransfer: (p) => {
                if (!saveBusy) { return; }
                if (p.failed) {
                    endSave();
                    if (p.reason !== 'cancelled') { App.toast(transferError(p.reason), 'error'); }
                    return;
                }
                if (p.done) {
                    // all of it is on the server: the answer is the next thing
                    setSaveProgress(1);
                    watch(45000);
                    return;
                }
                setSaveProgress(p.total ? p.sent / p.total : 0);
                watch(60000);
            },
        });
        if (!res || res.ok !== true) {
            endSave();
            App.toast(App.fmt('project_save_failed', 'Could not save the project (%s).', 'upload'), 'error');
        }
    }

    function endSave() {
        saveBusy = false;
        clearTimeout(saveTimeout);
        setSaveProgress(null);
    }

    // The buttons stay pressed and the canvas pill counts up while a save is
    // on its way: a big map on a slow upload takes a while, and a save with
    // no sign of life is what made players press it again and again.
    function setSaveProgress(frac) {
        ['#btn-save', '#btn-save-project'].forEach(sel => {
            const b = $(sel);
            if (b) { b.classList.toggle('busy', frac != null); }
        });
        if (frac == null) {
            const el = $('#autosave-state');
            if (el && el.dataset.state === 'upload') { el.hidden = true; el.dataset.state = ''; }
            return;
        }
        setAutosaveState('upload', null, Math.round(frac * 100));
    }

    function transferError(reason) {
        const r = String(reason || '');
        if (r === 'timeout') {
            return T('save_err_link', 'Your connection stopped answering during the save. Try again');
        }
        if (r === 'denied') { return T('err_no_access', "You don't have access to the minimap studio."); }
        return App.fmt('project_save_failed', 'Could not save the project (%s).', r || 'upload');
    }

    const SAVE_ERRORS = () => ({
        cooldown: T('save_err_cooldown', 'Saving too fast: wait a moment and try again'),
        decode: T('save_err_decode', 'The project data could not be read by the server'),
        write: T('save_err_write', 'The server could not store the project. Check the server console'),
    });

    App.on('projectSaved', (p) => {
        endSave();
        if (p.ok) {
            currentProject.id = p.id;
            setProjectName(p.name);
            Editor.markClean();
            refreshProjects();
            App.toast(App.fmt('project_saved', 'Project "%s" saved.', p.name || ''), 'success');
            return;
        }
        // Failures used to be swallowed entirely, which is why "save does
        // nothing" was the symptom instead of an error.
        const r = String(p.reason || '');
        let msg = SAVE_ERRORS()[r];
        if (!msg && r.startsWith('limit:')) {
            msg = App.fmt('project_limit', 'Project limit reached (%s): delete one first', r.split(':')[1]);
        }
        App.toast(msg || App.fmt('project_save_failed', 'Could not save the project (%s).', r || '?'), 'error');
    });

    App.onBlob('projectLoad', (data) => {
        const recovered = data.autosave === true;
        // an autosave belongs to the project it was taken from (baseId)
        currentProject.id = recovered ? (data.baseId || null) : (data.id || null);
        setProjectName(data.name || '');
        Editor.loadState(data.state || {}, () => {
            renderLayers();
            syncThemeSliders();
            renderThemeCards();
            syncPostalUI();
            if (recovered) {
                Editor.markDirty();          // it is recovered, not saved
                App.toast(T('autosave_restored', 'Unsaved work restored: press Save to keep it'), 'success');
            } else {
                App.toast(data.name || T('project_loaded', 'Project opened'), 'success');
            }
        });
        refreshProjects();
    });

    /* ── autosave (crash recovery) ───────────────────────────
       While there are unsaved changes, a private copy goes to the server
       every Config.editor.autosaveSeconds. It is NOT a project: it is not
       listed and does not count toward the limit, and a real save removes
       it. If the game or the server went down, the next time the studio
       opens it offers to bring the work back. */
    let autosaveBusy = false;
    let lastAutosaveAt = 0;
    let lastAutosaveRev = -1;

    async function autosaveTick() {
        const every = +App.state.config.autosaveSeconds || 0;
        if (every <= 0 || !booted || !Editor.dirty) { return; }
        if (autosaveBusy || saveBusy || exportRunning) { return; }
        if (Date.now() - lastAutosaveAt < every * 1000) { return; }
        // nothing changed since the last copy: v2.0.0 re-sent the whole map
        // every few minutes for as long as the studio stayed open
        if (Editor.revision === lastAutosaveRev) { return; }
        // never interrupt the player: typing on the map, a stroke, a drag
        if (Editor.isEditingText() || Editor.pointerActive) { return; }
        autosaveBusy = true;
        lastAutosaveAt = Date.now();
        const rev = Editor.revision;
        let inFlight = false;
        try {
            const payload = await buildSavePayload({ autosave: true, baseId: currentProject.id });
            delete payload.id;
            // the player pressed Save while this copy was being encoded: the
            // save replaces it, and sent after it, it would bring back the
            // recovery slot the save just cleared
            if (saveBusy) { return; }
            const size = payloadSize(payload);
            const limit = App.state.config.maxTransferBytes || (24 * 1024 * 1024);
            if (size > 0 && size <= limit) {
                setAutosaveState('saving');
                // busy until the upload is over, not just handed to Lua: on a
                // slow upload a big copy can outlast the interval, and two
                // copies on the wire at once is what we are avoiding
                const res = await App.sendBlob('project', payload, {
                    tag: 'autosave',
                    onTransfer: (p) => {
                        if (!p.done && !p.failed) { return; }
                        autosaveBusy = false;
                        lastAutosaveAt = Date.now();
                        if (p.done) { lastAutosaveRev = rev; }
                        else if (p.reason === 'cancelled') {
                            // a real save took over: say nothing about it
                            const el = $('#autosave-state');
                            if (el && el.dataset.state === 'saving') { el.hidden = true; }
                        } else { setAutosaveState('failed'); }
                    },
                });
                inFlight = !!(res && res.ok === true);
                if (!inFlight) { setAutosaveState('failed'); }
            } else {
                lastAutosaveRev = rev;
                setAutosaveState('toobig');
            }
        } catch (e) {
            setAutosaveState('failed');
        } finally {
            if (!inFlight) { autosaveBusy = false; }
        }
    }

    function setAutosaveState(st, at, pct) {
        const el = $('#autosave-state');
        if (!el) { return; }
        // a save in progress owns the pill: an autosave answer that lands
        // meanwhile must not cover its percentage
        if (saveBusy && st !== 'upload' && el.dataset.state === 'upload') { return; }
        el.hidden = false;
        el.dataset.state = st;
        const txt = {
            saving: T('autosave_saving', 'Autosaving…'),
            upload: `${T('saving', 'Saving…')} ${pct || 0}%`,
            ok: App.fmt('autosave_ok', 'Autosaved %s', at ? new Date(at * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }) : ''),
            failed: T('autosave_failed', 'Autosave failed'),
            toobig: T('autosave_toobig', 'Too big to autosave. Save it yourself'),
        }[st] || '';
        el.textContent = txt;
        el.setAttribute('data-tip', T('autosave_tip', 'A private recovery copy on the server while you have unsaved changes'));
    }

    App.on('autosaved', (p) => { setAutosaveState(p.ok ? 'ok' : 'failed', p.savedAt); });

    // Once per session, when the studio first opens: is there work to bring back?
    let recoveryChecked = false;
    async function checkRecovery() {
        if (recoveryChecked) { return; }
        recoveryChecked = true;
        const info = await App.post('autosaveInfo');
        if (!info || info.none || !info.savedAt) { return; }
        // a document is already being edited in this session -> do not interrupt
        if (Editor.objects.length || Editor.dirty) { return; }
        App.modal({
            title: T('autosave_found_title', 'Recover unsaved work?'),
            icon: 'fa-solid fa-life-ring',
            bodyHTML: `<p>${escapeHtml(App.fmt('autosave_found_body',
                'The studio kept a copy of a map you had not saved: "%s", %s, %s layer(s).',
                info.name || T('project_untitled', 'Untitled map'), fmtWhen(info.savedAt), info.layers || 0))}</p>
                <p class="pane-hint">${escapeHtml(T('autosave_found_hint', 'Discard it and it is gone for good.'))}</p>`,
            confirmLabel: T('autosave_restore', 'Restore it'),
            cancelLabel: T('autosave_discard', 'Discard'),
            sticky: true,
            onConfirm: () => { App.post('autosaveLoad'); },
            onCancel: () => { App.post('autosaveClear'); },
        });
    }

    /* ════════ EXPORT ════════ */

    function updateExportNote() {
        $('#export-mode-note').textContent = App.t('export_note_package', '');
    }

    let exportRunning = false;
    function setExportBusy(busy, label) {
        exportRunning = !!busy;
        $('#btn-export-run').classList.toggle('busy', busy);
        $('#btn-export-run').disabled = !!busy;
        $('#export-progress').hidden = !busy;
        if (label) { $('#export-progress-label').textContent = label; }
    }

    /* ── "In game": how the built resource behaves ─────────────
       Chosen here, remembered per player, written into the generated Lua as
       plain values (make_ytd clamps every one of them). */
    const HUD_CODES = [
        { c: 'y', hex: '#F0C850' }, { c: 'w', hex: '#FFFFFF' }, { c: 'b', hex: '#5DADE2' },
        { c: 'g', hex: '#72CC72' }, { c: 'r', hex: '#E0474C' }, { c: 'o', hex: '#F59A42' },
        { c: 'p', hex: '#B071D8' }, { c: 'c', hex: '#9FA0A0' },
    ];
    const EXPORT_DEFAULTS = {
        radarZoom: 1100, hudEnabled: true, hudPos: 'above', hudScale: 0.5,
        hudLabel: 'Postal', hudCodeColor: 'y', gpsCommand: 'gps', blipsShortRange: true,
    };

    function exportOpts() {
        return Object.assign({}, EXPORT_DEFAULTS, App.prefs().exportOpts || {});
    }
    function setExportOpt(key, value) {
        const o = exportOpts();
        o[key] = value;
        App.setPref('exportOpts', o);
    }

    function syncIngame() {
        const o = exportOpts();
        const z = $('#ig-radar-zoom');
        if (!z) { return; }
        z.value = o.radarZoom;
        $('#ig-radar-zoom-val').textContent = o.radarZoom === 0 ? T('ig_default', 'GTA default') : String(o.radarZoom);
        $('#ig-hud').checked = !!o.hudEnabled;
        $$('#ig-hud-pos .seg-btn').forEach(b => b.classList.toggle('active', b.dataset.hudpos === o.hudPos));
        $('#ig-hud-scale').value = Math.round(o.hudScale * 100);
        $('#ig-hud-scale-val').textContent = Math.round(o.hudScale * 100) + '%';
        $('#ig-hud-label').value = o.hudLabel;
        $$('#ig-hud-code .swatch').forEach(b => b.classList.toggle('active', b.dataset.code === o.hudCodeColor));
        $('#ig-gps').value = o.gpsCommand;
        $('#ig-blips-short').checked = !!o.blipsShortRange;
        $('#ig-hud-opts').classList.toggle('dim', !o.hudEnabled);
        // a live read-out of what the HUD line will say
        const code = HUD_CODES.find(x => x.c === o.hudCodeColor) || HUD_CODES[0];
        const prev = $('#ig-hud-preview');
        if (prev) {
            prev.innerHTML = '';
            const l = document.createElement('span'); l.textContent = (o.hudLabel || 'Postal') + ' ';
            const n = document.createElement('b'); n.textContent = '1024'; n.style.color = code.hex;
            prev.appendChild(l); prev.appendChild(n);
        }
    }

    function bindIngame() {
        const z = $('#ig-radar-zoom');
        if (!z) { return; }
        const codes = $('#ig-hud-code');
        codes.innerHTML = HUD_CODES.map(x =>
            `<button type="button" class="swatch" data-code="${x.c}" style="background:${x.hex}" title="~${x.c}~"></button>`).join('');
        z.addEventListener('input', () => { setExportOpt('radarZoom', Number(z.value)); syncIngame(); });
        $('#ig-hud').addEventListener('change', (e) => { setExportOpt('hudEnabled', e.target.checked); syncIngame(); });
        $$('#ig-hud-pos .seg-btn').forEach(b => b.addEventListener('click', () => { setExportOpt('hudPos', b.dataset.hudpos); syncIngame(); }));
        $('#ig-hud-scale').addEventListener('input', (e) => { setExportOpt('hudScale', Number(e.target.value) / 100); syncIngame(); });
        $('#ig-hud-label').addEventListener('input', (e) => {
            setExportOpt('hudLabel', e.target.value.replace(/[\r\n\\"'\[\]]/g, '').slice(0, 24));
            syncIngame();
        });
        codes.querySelectorAll('.swatch').forEach(b => b.addEventListener('click', () => { setExportOpt('hudCodeColor', b.dataset.code); syncIngame(); }));
        $('#ig-gps').addEventListener('input', (e) => {
            const v = e.target.value.replace(/[^A-Za-z0-9_]/g, '').slice(0, 24);
            if (v !== e.target.value) { e.target.value = v; }
            setExportOpt('gpsCommand', v || 'gps');
        });
        $('#ig-blips-short').addEventListener('change', (e) => setExportOpt('blipsShortRange', e.target.checked));
        $('#ig-reset').addEventListener('click', () => { App.setPref('exportOpts', Object.assign({}, EXPORT_DEFAULTS)); syncIngame(); });
        syncIngame();
    }

    /* ── staging protocol (one tile per transfer) ───────────────
       O servidor DESCARTAVA em silêncio qualquer blob acima de
       Config.limits.maxTransferBytes (24 MB). Os seis tiles compostos são
       25-55 MB de base64, por isso TODO o export batia no tecto: a UI
       largava os overlays nativos para caber, o build caía para o molde
       2048 comprimido e o mapa saía suave. A causa do blur era o tecto do
       transporte, não o gerador.
       Agora cada passo é uma transferência pequena e ESPERA pela
       confirmação do servidor antes da seguinte. Nada é descartado, e o
       progresso passa a ser real em vez de estimado. */
    const exportAcks = new Map();     // step number -> resolver
    let exportSeq = 0;

    // Every step carries a number and the server echoes it back, so a late
    // reply from an export that timed out cannot answer a step of the next
    // one: it simply finds no waiter and is dropped.
    App.on('exportAck', (p) => {
        const w = p && exportAcks.get(p.seq);
        if (w) { exportAcks.delete(p.seq); w(p); }
    });

    // onUpload(fraction) follows the upload of a big step (a tile). The timer
    // measures SILENCE: each piece that lands restarts it, so a big tile on a
    // slow upload is not cut off halfway, and a dead upload fails at once.
    function stageStep(payload, timeoutMs, onUpload) {
        const seq = ++exportSeq;
        const step = Object.assign({ seq }, payload);
        return new Promise((resolve, reject) => {
            let timer = null;
            const arm = () => {
                clearTimeout(timer);
                timer = setTimeout(() => {
                    if (!exportAcks.delete(seq)) { return; }
                    reject(new Error('export step "' + step.step + '" timed out'));
                }, timeoutMs || 120000);
            };
            const fail = (err) => {
                if (!exportAcks.delete(seq)) { return; }
                clearTimeout(timer);
                reject(err);
            };
            arm();
            exportAcks.set(seq, (p) => {
                clearTimeout(timer);
                if (p.ok === false) {
                    const e = new Error(p.error || 'export step failed');
                    e.localeKey = p.error;
                    reject(e);
                    return;
                }
                resolve(p);
            });
            App.sendBlob('stage', step, {
                onTransfer: (p) => {
                    if (!exportAcks.has(seq)) { return; }
                    if (p.failed) { fail(new Error('upload of "' + step.step + '" failed: ' + p.reason)); return; }
                    arm();
                    if (onUpload && p.total) { onUpload(p.sent / p.total); }
                },
            }).then((res) => {
                if (!res || res.ok !== true) { fail(new Error('upload of "' + step.step + '" could not start')); }
            }).catch(fail);
        });
    }

    async function runExport() {
        if (exportRunning) { return; }
        if (Editor.isEditingText()) { Editor.commitTextEdit(); }
        const name = ($('#export-name').value || 'my_minimap').trim()
            .replace(/[^\w-]/g, '_').slice(0, 40) || 'my_minimap';
        $('#export-name').value = name;
        App.setPref('exportName', name);
        $('#export-result').hidden = true;
        $('#export-steps').hidden = true;

        setExportBusy(true, App.t('loading', 'Loading…'));
        // give the progress bar a frame before the heavy compose
        await new Promise(r => setTimeout(r, 30));

        try {
            if (Editor.isCayo()) {
                // Cayo Perico -> re-embed the painted island back into the
                // style's .gfx (single composited tile).
                const d = Editor.dims();
                await stageStep({ step: 'begin', name, map: Editor.currentMap, rows: 1, cols: 1 });
                setExportBusy(true, `${App.t('export_composing', 'Composing')}…`);
                const image = await Editor.composeTileAsync(0, 0, d.FULL_TILE, null);
                setExportBusy(true, `${App.t('export_uploading', 'Uploading')}…`);
                await stageStep({ step: 'tile', kind: 'base', row: 0, col: 0, image }, 300000);
                const fin = await stageStep({
                    step: 'finish', cayoPaint: true, cayoStyle: Editor.cayoStyle(),
                    quality: 'native', ingame: exportOpts(),
                });
                setExportBusy(false);
                showInstallSteps(fin.name || name, fin.root);
            } else {
                const d = Editor.dims();
                const quality = exportQuality();
                const mapMeta = mapsCatalog.find(m => m.id === Editor.currentMap) || {};
                const native = mapMeta.native || d.FULL_TILE;

                /* ── QUALIDADE MÁXIMA = COMPOSIÇÃO NATIVA, E SÓ O OVERLAY ──
                   A base NÃO sai do jogo. O make_ytd vai buscá-la ao próprio
                   template .ytd do mapa (4096, sem compressão) e compõe por
                   cima o overlay que o estúdio renderiza à MESMA resolução
                   nativa. Onde não desenhaste nada, os bytes do tile são os
                   do mapa original: não há upscale nem recompressão em lado
                   nenhum, por isso não há nada que possa sair desfocado.

                   Mandar também o design composto a 2048 (o que se fazia
                   antes) não era só desperdício: eram 25-55 MB de base64 que
                   estouravam o tecto do transporte, e a UI largava os
                   overlays para caber. Resultado: TODOS os exports caíam para
                   o molde 2048 comprimido. Era essa a origem do blur. */
                const nativeMode = quality !== 'light';
                const outSize = nativeMode ? native : Math.min(2048, d.FULL_TILE);
                // the ONLY path that also ships blips.lua -> don't bake them
                const tileOpts = nativeMode
                    ? { forExport: true, overlayOnly: true }
                    : { forExport: true };
                const th = Editor.theme;
                const theme = nativeMode
                    ? { hue: th.hue, sat: th.sat, bri: th.bri, con: th.con, tint: th.tint, tintAmt: th.tintAmt }
                    : null;
                // colour changes of the base: in native quality make_ytd applies
                // them to the full-resolution base (the light path already has
                // them baked into the composed tiles)
                const recolor = nativeMode && Array.isArray(th.recolor) && th.recolor.length
                    ? th.recolor.map(r => Object.assign({}, r)) : null;

                await stageStep({
                    step: 'begin', name, map: Editor.currentMap,
                    rows: d.ROWS, cols: d.COLS,
                });

                const totalTiles = d.ROWS * d.COLS;
                let doneTiles = 0;
                for (let r = 0; r < d.ROWS; r++) {
                    for (let c = 0; c < d.COLS; c++) {
                        setExportBusy(true, `${nativeMode
                            ? App.t('export_overlay', 'Rendering native detail')
                            : App.t('export_composing', 'Composing')}… `
                            + `${Math.round((doneTiles / totalTiles) * 100)}%`);
                        const image = await Editor.composeTileAsync(r, c, outSize, tileOpts);
                        const uploading = (f) => setExportBusy(true, `${App.t('export_uploading', 'Uploading')}… `
                            + `${Math.round(((doneTiles + f) / totalTiles) * 100)}%`);
                        uploading(0);
                        // one tile per transfer, and we wait for the server to
                        // confirm it landed before composing the next one
                        await stageStep({
                            step: 'tile', kind: nativeMode ? 'overlay' : 'base',
                            row: r, col: c, image,
                        }, 300000, uploading);
                        doneTiles++;
                    }
                }

                const P = Editor.getPostals();
                // com o deslocamento JÁ aplicado: o /gps em jogo tem de
                // apontar para onde os números estão desenhados no mapa
                const postals = P.ingameScript
                    ? { setName: P.setName, style: P.style, overrides: P.overrides,
                        points: Editor.getPostalPointsResolved() }
                    : null;
                const cayoStyleSel = ($('#export-cayo-style') || {}).value || 'match';
                const blips = Editor.getBlips();
                const exts = Editor.getExtensions();
                setExportBusy(true, App.t('export_finishing', 'Finishing'));
                const fin = await stageStep({
                    step: 'finish',
                    postals,
                    native: native || null, theme, recolor,
                    ingame: exportOpts(),
                    blips: blips.length ? blips : null,
                    extensions: exts.length ? exts : null,
                    cayo: $('#export-cayo').checked,
                    cayoStyle: cayoStyleSel === 'match' ? null : cayoStyleSel,
                    hideRoads: $('#export-hideroads').checked,
                    quality,
                });
                setExportBusy(false);
                showInstallSteps(fin.name || name, fin.root);
            }
        } catch (err) {
            console.error(err);
            setExportBusy(false);
            // the server says WHY it refused (no write access, session lost,
            // bad tile): show that instead of a generic failure
            App.toast(err && err.localeKey
                ? App.t(err.localeKey, App.t('export_failed', 'Export failed.'))
                : App.t('export_failed', 'Export failed.'), 'error');
        }
    }

    /* ════════ DOWNLOAD ATLAS PNG ════════ */

    let downloadBusy = false;

    function setDownloadBusy(b) {
        downloadBusy = b;
        const btn = $('#btn-download-png');
        if (btn) { btn.classList.toggle('busy', b); }
    }

    App.on('downloadResult', (p) => {
        setDownloadBusy(false);
        if (!p.ok) {
            App.toast(p.message || App.t('download_failed', 'Could not save the PNG.'), 'error');
            return;
        }
        // Show the folder, not just "saved": the file lands on the machine
        // running the SERVER, so the player needs the actual path.
        App.modal({
            title: App.t('download_title', 'Atlas PNG saved'),
            icon: 'fa-solid fa-download',
            hideCancel: true,
            confirmLabel: App.t('tip_close', 'Close'),
            bodyHTML:
                `<p>${escapeHtml(App.t('download_hint', 'Written on the machine running the server:'))}</p>` +
                `<div class="result-box mono ok">${escapeHtml(p.dir || '')}</div>` +
                `<p class="pane-hint">${escapeHtml(p.file || '')}</p>`,
        });
        App.toast(p.message || App.t('download_done', 'Saved'), 'success');
    });

    /* ════════ DEPOIS DO EXPORT: CONSTRUIR, INSTALAR, ARRANCAR ════════
       O export só deixa os tiles preparados no servidor. Sem estes passos o
       jogador fica com "export concluído" e nenhum mapa novo. E o passo
       que mais falha é o último: os tiles do minimapa são assets de stream
       que só entram quando o servidor ARRANCA e os jogadores ligam, por
       isso `ensure`/`restart <nome>` não chega, é preciso reiniciar o
       servidor inteiro. Os caminhos vêm do servidor (GetResourcePath),
       para o jogador ver as pastas reais e não um exemplo. */
    function installStepsHTML(name, root) {
        const res = root || 'resources/[…]/apex_minimap';
        const code = (s) => `<code class="mono">${escapeHtml(s)}</code>`;
        const steps = [
            [App.t('inst_1_t', 'Build the resource'),
             App.fmt('inst_1_b', 'On the server machine, open %s and double-click %s (needs Node.js). Wait until the window says "Done".',
                 code(res + '/tools/'), code('make_ytd.bat'))],
            [App.t('inst_2_t', 'Copy it into resources'),
             App.fmt('inst_2_b', 'Move the folder %s into your server\'s resources folder.',
                 code(res + '/tools/out/' + name))],
            [App.t('inst_3_t', 'Add it to server.cfg'),
             App.fmt('inst_3_b', 'Add %s to server.cfg, below your framework and core resources.',
                 code('ensure ' + name))],
            [App.t('inst_4_t', 'Only one minimap'),
             App.t('inst_4_b', 'Remove (or comment out) the ensure line of any other custom minimap resource. Two packs replace the same tiles and the wrong one wins.')],
            [App.t('inst_5_t', 'Restart the WHOLE server'),
             App.t('inst_5_b', 'Restart the server itself (txAdmin > Restart Server, or stop and start FXServer). "ensure" or "restart" on the resource is NOT enough: minimap tiles are streamed assets that only load when the server starts.')],
            [App.t('inst_6_t', 'Reconnect'),
             App.t('inst_6_b', 'Every player has to reconnect. If someone still sees the old map, they should close FiveM and clear the cache folder (FiveM Application Data > data > cache).')],
        ];
        return `<div class="inst-head">${escapeHtml(App.t('inst_title', 'Next steps: install your minimap'))}</div>`
            + '<ol class="inst-list">'
            + steps.map(([t, b], i) =>
                `<li class="inst-step${i === 4 ? ' inst-warn' : ''}">`
                + `<span class="inst-num mono">${i + 1}</span>`
                + `<span class="inst-body"><span class="inst-title">${escapeHtml(t)}</span>`
                + `<span class="inst-text">${b}</span></span></li>`).join('')
            + '</ol>';
    }

    function showInstallSteps(name, root) {
        const html = installStepsHTML(name, root);
        // stays in the Export tab for later…
        const box = $('#export-steps');
        if (box) { box.innerHTML = html; box.hidden = false; }
        // …and pops up once, right now, so nobody misses the restart
        App.modal({
            title: App.fmt('inst_modal_title', 'Export ready: "%s"', name),
            icon: 'fa-solid fa-list-check',
            wide: true,
            hideCancel: true,
            confirmLabel: App.t('inst_ok', 'Got it'),
            bodyHTML: `<div class="export-steps">${html}</div>`,
        });
    }

    App.on('exportResult', (p) => {
        setExportBusy(false);
        const box = $('#export-result');
        box.hidden = false;
        box.className = 'result-box mono ' + (p.ok ? 'ok' : 'fail');
        box.textContent = p.message || (p.ok ? 'OK' : 'Failed');
        // on success the install-steps window already says it all
        if (!p.ok) { App.toast(p.message || T('export_failed', 'Export failed.'), 'error'); }
    });

    /* ════════ TOPBAR / HELP / RESET ════════ */

    const HELP = () => [
        ['help_sec_text', 'Text', [
            ['help_text_place', 'Place a label: type straight on the map', 'T  /  Click'],
            ['help_text_edit', 'Edit an existing label', T('key_dblclick', 'Double-click')],
            ['help_text_edit_sel', 'Edit the selected label', 'Enter / F2'],
            ['help_text_finish', 'Finish / discard while typing', 'Enter / Esc'],
        ]],
        ['help_sec_select', 'Select & transform', [
            ['help_move', 'Move', T('key_drag', 'Drag')],
            ['help_move_axis', 'Straight line while moving', 'Shift + ' + T('key_drag', 'Drag')],
            ['help_move_dup', 'Duplicate while moving', 'Alt + ' + T('key_drag', 'Drag')],
            ['help_nosnap', 'Ignore the snapping guides', 'Ctrl + ' + T('key_drag', 'Drag')],
            ['help_resize', 'Resize (Shift keeps proportions, Alt from the centre)', T('key_handle', 'Drag a handle')],
            ['help_rotate', 'Rotate (15° steps with Shift)', T('key_rot_handle', 'Top handle')],
            ['help_under', 'Pick what is UNDER the selection', 'Alt + ' + T('key_click', 'Click')],
            ['help_copy', 'Copy / cut / paste a layer', 'Ctrl+C / X / V'],
            ['help_dup', 'Duplicate the selected layer', 'Ctrl+D'],
            ['help_frame', 'Zoom to the selected layer', 'Shift+F'],
            ['help_rename', 'Rename a layer', T('key_dblclick', 'Double-click') + ' (' + T('dock_layers', 'Layers') + ')'],
            ['help_nudge', 'Nudge (×10 with Shift)', T('key_arrows', 'Arrows')],
            ['help_delete', 'Delete the selected layer', 'Del'],
            ['help_deselect', 'Drop the selection', 'Esc'],
        ]],
        ['help_sec_tools', 'Tools', [
            ['tool_pan', 'Pan / select', 'V'], ['tool_brush', 'Brush', 'B'], ['tool_eraser', 'Eraser', 'E'],
            ['tool_fill', 'Fill', 'F'], ['tool_picker', 'Eyedropper', 'I'], ['tool_text', 'Text', 'T'],
            ['tool_shape', 'Shape', 'S'], ['tool_zone', 'Zone', 'Z'], ['tool_blip', 'Blip', 'P'],
            ['help_shift_draw', 'Square / circle / straight line while drawing', 'Shift'],
        ]],
        ['help_sec_poly', 'Polygon zone', [
            ['help_poly_add', 'Add a corner', T('key_click', 'Click')],
            ['help_poly_close', 'Close the zone', 'Enter / ' + T('key_first_point', 'first point')],
            ['help_poly_undo', 'Take back the last corner', 'Ctrl+Z'],
            ['help_poly_del', 'Delete one corner', 'Alt + ' + T('key_click', 'Click')],
            ['help_poly_cancel', 'Cancel the zone', 'Esc'],
        ]],
        ['help_sec_canvas', 'Canvas', [
            ['help_zoom', 'Zoom', T('key_scroll', 'Scroll') + '  /  + / −'],
            ['help_pan', 'Pan', T('key_space_drag', 'Space + drag')],
            ['help_fit', 'Fit to view', '0'],
            ['help_undo', 'Undo / redo', 'Ctrl+Z / Ctrl+Y'],
            ['help_brush_size', 'Brush size', '[ / ]'],
            ['help_paste_img', 'Paste an image from the clipboard', 'Ctrl+V'],
        ]],
        ['help_sec_studio', 'Studio', [
            ['tip_settings', 'Appearance & theme', '/' + (App.state.config.command || 'minimapstudio') + 'settings'],
            ['help_close', 'Close the studio', 'Esc'],
        ]],
    ];

    function openHelp() {
        const body = HELP().map(([k, f, rows]) =>
            `<div class="help-sect">${escapeHtml(T(k, f))}</div>` +
            rows.map(([rk, rf, keys]) =>
                `<div class="help-row"><span>${escapeHtml(T(rk, rf))}</span><kbd>${escapeHtml(keys)}</kbd></div>`).join('')
        ).join('');
        App.modal({
            title: T('help_title', 'Controls & shortcuts'),
            icon: 'fa-regular fa-keyboard',
            wide: true,
            hideCancel: true,
            confirmLabel: 'OK',
            bodyHTML: `<div class="help-grid">${body}</div>`,
        });
    }

    /* V2: once per player, the first time the new studio opens. */
    function maybeShowWhatsNew() {
        if (App.prefs().seenV2) { return; }
        App.setPref('seenV2', true);
        const items = [
            ['wn_color', 'fa-solid fa-palette', 'A real colour picker everywhere. With an eyedropper for the map, recent colours and the colours already in your map.'],
            ['wn_recolor', 'fa-solid fa-fill-drip', 'Themes > Colour changes: turn the sea, the land or the roads into any colour. The export does exactly the same.'],
            ['wn_styles', 'fa-solid fa-wand-magic-sparkles', 'Richer layers: letter spacing, shadows and background plates for text; patterns, dashed borders and rounded corners for zones and shapes.'],
            ['wn_radar', 'fa-solid fa-satellite-dish', 'Radar preview: see how your design reads at radar size, right in the editor.'],
            ['wn_ingame', 'fa-solid fa-gamepad', 'Export > In game: radar zoom, the postal HUD and the /gps command of the resource you build.'],
            ['wn_safety', 'fa-solid fa-life-ring', 'Autosave with recovery, looks you can save, project thumbnails, copy & paste layers.'],
        ];
        App.modal({
            title: T('wn_title', "What's new in Minimap Studio V2"),
            icon: 'fa-solid fa-rocket',
            wide: true,
            hideCancel: true,
            confirmLabel: T('wn_ok', "Let's go"),
            bodyHTML: '<div class="wn-list">' + items.map(([k, icon, f]) =>
                `<div class="wn-item"><i class="${icon}"></i><span>${escapeHtml(T(k, f))}</span></div>`).join('') + '</div>',
        });
    }

    function bindTopbar() {
        $('#btn-help').addEventListener('click', openHelp);
        const settingsBtn = $('#btn-settings');
        if (settingsBtn && window.ApexTheme) {
            settingsBtn.addEventListener('click', () => ApexTheme.open());
        }
        $('#btn-save').addEventListener('click', saveProject);
        $('#btn-save-project').addEventListener('click', saveProject);
        $('#btn-export').addEventListener('click', () => {
            switchTab('export');
        });
        $('#project-pill').addEventListener('click', () => switchTab('projects'));
        // "Reset everything" = a new blank map (asks only when something
        // unsaved would be lost)
        $('#btn-reset-all').addEventListener('click', newProject);
        const np = $('#btn-new-project');
        if (np) { np.addEventListener('click', newProject); }
    }

    /* ════════ MAP EXTENSIONS ════════
       Um mapa add-on (Roxwood e companhia) fica fora da caixa onde o jogo
       deixa o jogador andar. Aqui marca-se a área em coordenadas de MUNDO
       e o export gera um extensions.lua com ExtendWorldBoundaryForPlayer,
       que é exatamente o native que faz o sítio passar a ser alcançável. */

    function extRow(e) {
        const row = document.createElement('div');
        row.className = 'ext-row';
        row.innerHTML = `
            <div class="ext-head">
                <input class="input ext-name" type="text" maxlength="32" value="${escapeHtml(e.name || '')}"
                       spellcheck="false" autocomplete="off">
                <button class="btn-icon sm danger ext-del" data-tip="${escapeHtml(T('tip_delete', 'Delete'))}"><i class="fa-solid fa-trash"></i></button>
            </div>
            <div class="ext-grid">
                <label class="ext-field"><span class="micro-label">X1</span><input class="input mono" type="number" data-k="x1" value="${Math.round(e.x1)}"></label>
                <label class="ext-field"><span class="micro-label">Y1</span><input class="input mono" type="number" data-k="y1" value="${Math.round(e.y1)}"></label>
                <label class="ext-field"><span class="micro-label">X2</span><input class="input mono" type="number" data-k="x2" value="${Math.round(e.x2)}"></label>
                <label class="ext-field"><span class="micro-label">Y2</span><input class="input mono" type="number" data-k="y2" value="${Math.round(e.y2)}"></label>
                <label class="ext-field"><span class="micro-label">Z</span><input class="input mono" type="number" data-k="z" value="${Math.round(e.z || 0)}"></label>
                <span class="ext-size mono"></span>
            </div>
            <label class="check-row">
                <input type="checkbox" class="ext-bounds" ${e.bounds !== false ? 'checked' : ''}>
                <span>${App.t('ext_bounds', 'Extend the world boundary here')}</span>
            </label>`;

        const sizeEl = row.querySelector('.ext-size');
        const syncSize = () => {
            sizeEl.textContent = `${Math.abs(Math.round(e.x2 - e.x1))} × ${Math.abs(Math.round(e.y2 - e.y1))} m`;
        };
        syncSize();

        row.querySelector('.ext-name').addEventListener('input', (ev) => {
            Editor.updateExtension(e.id, { name: ev.target.value });
        });
        row.querySelectorAll('.ext-grid input').forEach(inp => {
            inp.addEventListener('input', () => {
                const v = Number(inp.value);
                if (!isFinite(v)) { return; }
                Editor.updateExtension(e.id, { [inp.dataset.k]: v });
                syncSize();
            });
        });
        row.querySelector('.ext-bounds').addEventListener('change', (ev) => {
            Editor.updateExtension(e.id, { bounds: ev.target.checked });
        });
        row.querySelector('.ext-del').addEventListener('click', () => Editor.removeExtension(e.id));
        return row;
    }

    function renderExtensions() {
        const list = $('#ext-list');
        if (!list) { return; }
        const items = Editor.getExtensions();
        const tab = $('.dock-tab[data-tab=extensions] .tab-count');
        if (tab) { tab.textContent = items.length ? String(items.length) : ''; }
        if (!items.length) {
            list.innerHTML = `<div class="empty-state small">
                <i class="fa-solid fa-maximize"></i>
                <span>${App.t('ext_empty', 'No extensions yet: draw the area your add-on map covers')}</span></div>`;
            return;
        }
        list.innerHTML = '';
        for (const e of items) { list.appendChild(extRow(e)); }
    }

    function bindExtensions() {
        const draw = $('#ext-draw');
        if (draw) {
            draw.addEventListener('click', () => {
                Editor.setTool('ext');
                App.toast(App.t('ext_draw_hint', 'Drag on the map to mark the area the add-on covers'), 'info');
            });
        }
        const add = $('#ext-add');
        if (add) {
            add.addEventListener('click', () => {
                // uma área ao lado do centro do mapa, para depois se afinar
                Editor.addExtension({
                    name: 'Extension ' + (Editor.getExtensions().length + 1),
                    x1: 3000, y1: 7000, x2: 5000, y2: 9000, z: 100, bounds: true,
                });
            });
        }
        Editor.onEvent('extensions', renderExtensions);
        renderExtensions();
    }

    /* ════════ ASSISTENTE ════════
       O cliente só transporta: a pergunta e o retrato do estúdio vão para
       o servidor (que tem a chave) e a resposta volta. As acções que o
       modelo sugere são executadas AQUI, contra uma lista fechada. Nunca
       mexem no mapa, só abrem separadores e escolhem ferramentas. */

    const askHistory = [];
    let askBusy = false;
    let askSeq = 0;
    let askPending = null;

    const ASK_ACTIONS = {
        'tool.move':  () => Editor.setTool('pan'),
        'tool.brush': () => Editor.setTool('brush'),
        'tool.eraser': () => Editor.setTool('eraser'),
        'tool.fill':  () => Editor.setTool('fill'),
        'tool.picker': () => Editor.setTool('picker'),
        'tool.zone':  () => Editor.setTool('zone'),
        'tool.text':  () => Editor.setTool('text'),
        'tool.shape': () => Editor.setTool('shape'),
        'tool.image': () => Editor.setTool('image'),
        'tool.blip':  () => Editor.setTool('blip'),
        'dock.layers': () => switchTab('layers'),
        'dock.themes': () => switchTab('themes'),
        'dock.projects': () => switchTab('projects'),
        'dock.postals': () => switchTab('postals'),
        'dock.extensions': () => switchTab('extensions'),
        'dock.export': () => switchTab('export'),
        'view.fit': () => Editor.zoomFit(),
        'view.in': () => Editor.setZoom(Editor.zoom * 1.25),
        'view.out': () => Editor.setZoom(Editor.zoom / 1.25),
        'view.tiles': () => { const t = $('#tiles-toggle'); t.checked = !t.checked; Editor.setShowTiles(t.checked); },
        'view.grid': () => { const g = $('#grid-toggle'); g.checked = !g.checked; Editor.setShowGrid(g.checked); },
        'layer.add': () => { switchTab('layers'); openAddLayerMenu(); },
        'app.settings': () => { if (window.ApexTheme) { ApexTheme.open(); } },
        'app.help': () => openHelp(),
        'postals.drag': () => { switchTab('postals'); Editor.setTool('postalmove'); },
        'ext.draw': () => { switchTab('extensions'); Editor.setTool('ext'); },
    };

    function askContext() {
        const sel = Editor.getObject(Editor.selectedId);
        const P = Editor.getPostals();
        const openTab = ($('.dock-tab.active') || {}).dataset;
        return {
            tool: Editor.tool,
            layers: Editor.objects.length,
            selected: sel ? sel.type : 'none',
            map: Editor.currentMap,
            postals: !!P.enabled,
            postalCount: P.points.length,
            extensions: Editor.getExtensions().length,
            zoom: Math.round(Editor.zoom * 100) + '%',
            dirty: Editor.dirty,
            tab: openTab ? openTab.tab : '',
        };
    }

    function askBubble(role, text, actions) {
        const log = $('#ask-log');
        const intro = log.querySelector('.ask-intro');
        if (intro) { intro.remove(); }
        const el = document.createElement('div');
        el.className = 'ask-msg ask-' + role;
        const body = document.createElement('div');
        body.className = 'ask-body';
        body.textContent = text;
        el.appendChild(body);
        if (actions && actions.length) {
            const row = document.createElement('div');
            row.className = 'ask-actions';
            for (const a of actions) {
                if (!ASK_ACTIONS[a.id]) { continue; }   // nunca confiar no id
                const b = document.createElement('button');
                b.className = 'btn btn-soft btn-mini';
                b.textContent = a.label || a.id;
                b.addEventListener('click', () => {
                    try { ASK_ACTIONS[a.id](); } catch (e) { /* */ }
                });
                row.appendChild(b);
            }
            if (row.children.length) { el.appendChild(row); }
        }
        log.appendChild(el);
        log.scrollTop = log.scrollHeight;
        return el;
    }

    function askSend(text) {
        const q = String(text || $('#ask-input').value || '').trim();
        if (!q || askBusy) { return; }
        $('#ask-input').value = '';
        askBubble('user', q);
        askHistory.push({ role: 'user', content: q });
        askBusy = true;
        $('#ask-send').classList.add('busy');
        const thinking = askBubble('bot', App.t('ask_thinking', 'Thinking…'));
        thinking.classList.add('ask-thinking');
        askPending = { id: 'ask_' + (++askSeq), el: thinking };
        App.post('aiAsk', { id: askPending.id, question: q, history: askHistory.slice(-12), ctx: askContext() });
        // rede lenta ou servidor sem resposta: não deixar o balão a pensar
        setTimeout(() => {
            if (askPending && askPending.el === thinking) { askAnswer({ id: askPending.id, ok: false, error: App.t('ask_timeout', 'No answer from the server.') }); }
        }, 60000);
    }

    function askAnswer(p) {
        if (!askPending || (p.id && p.id !== askPending.id)) { return; }
        const el = askPending.el;
        askPending = null;
        askBusy = false;
        $('#ask-send').classList.remove('busy');
        el.remove();
        if (p.ok && p.answer) {
            askBubble('bot', p.answer, p.actions);
            askHistory.push({ role: 'assistant', content: String(p.answer).slice(0, 1200) });
        } else {
            const e = askBubble('bot', p.error || App.t('ask_failed', 'The assistant could not answer.'));
            e.classList.add('ask-error');
        }
    }

    function bindAsk() {
        const send = $('#ask-send');
        const input = $('#ask-input');
        if (!send || !input) { return; }
        send.addEventListener('click', () => askSend());
        input.addEventListener('keydown', (e) => {
            if (e.key === 'Enter') { e.preventDefault(); askSend(); }
            e.stopPropagation();          // as teclas de ferramenta não roubam
        });
        $$('.ask-chip').forEach(c => c.addEventListener('click', () => askSend(c.dataset.ask)));
        App.on('aiAnswer', askAnswer);
        // o separador só existe se o assistente estiver ligado na config
        if (App.state.config.aiEnabled === false) {
            const tab = $('.dock-tab[data-tab=ask]');
            if (tab) { tab.hidden = true; }
        }
    }

    /* ════════ DOCK TABS ════════ */

    function switchTab(name) {
        const tabs = $$('.dock-tab');
        tabs.forEach(t => t.classList.toggle('active', t.dataset.tab === name));
        $$('.dock-pane').forEach(p => p.classList.toggle('active', p.dataset.pane === name));
        // the active tile SLIDES between positions. The spine owns one
        // indicator, not five painted backgrounds
        const idx = tabs.findIndex(t => t.dataset.tab === name);
        const spine = $('.dock-tabs');
        if (spine && idx >= 0) { spine.style.setProperty('--i', String(idx)); }
        if (name === 'projects') { refreshProjects(); }
        if (name === 'export') { updateExportNote(); }
    }

    /* ── qualidade do export ──────────────────────────────────
       "Full" reconstrói cada tile no formato nativo do mapa base (4096
       sem compressão): é o melhor que há e são centenas de MB. "Light"
       compõe a metade da resolução e manda o build usar o template leve
       (2048 DXT5): o mesmo desenho num resource dezenas de vezes mais
       pequeno, e um export que não pendura o jogo a meio. */
    let exportQualityMode = 'native';
    function exportQuality() { return exportQualityMode; }

    function updateQualityNote() {
        const note = $('#quality-note');
        if (!note) { return; }
        note.textContent = exportQualityMode === 'light'
            ? App.t('export_q_light_note', 'Half-resolution tiles rebuilt as compressed 2048 textures. A much smaller resource and a much faster export. Best for servers that care about download size.')
            : App.t('export_q_native_note', 'The base comes straight from the map’s native 4096 texture (zero upscale) with your design rendered on top at native resolution. Sharpest result possible, biggest resource, slowest export.');
    }

    function bindQuality() {
        const seg = $('.quality-seg');
        if (!seg) { return; }
        seg.querySelectorAll('.seg-btn').forEach(btn => {
            btn.addEventListener('click', () => {
                exportQualityMode = btn.dataset.quality;
                seg.querySelectorAll('.seg-btn').forEach(b => b.classList.toggle('active', b === btn));
                updateQualityNote();
            });
        });
        updateQualityNote();
    }

    function bindDock() {
        $$('.dock-tab').forEach(tab => {
            tab.addEventListener('click', () => switchTab(tab.dataset.tab));
        });
        bindQuality();
        $('#btn-export-run').addEventListener('click', runExport);
        // Cayo style row only matters when the island is included
        const cayoToggle = $('#export-cayo');
        const cayoRow = $('#cayo-style-row');
        const syncCayoRow = () => { if (cayoRow) { cayoRow.style.display = cayoToggle.checked ? '' : 'none'; } };
        if (cayoToggle) { cayoToggle.addEventListener('change', syncCayoRow); syncCayoRow(); }
    }

    /* ════════ CANVAS HEAD + STATUSBAR ════════ */

    function bindCanvasHead() {
        $('#zoom-in').addEventListener('click', () => Editor.setZoom(Editor.zoom * 1.25));
        $('#zoom-out').addEventListener('click', () => Editor.setZoom(Editor.zoom / 1.25));
        $('#btn-zoom-fit').addEventListener('click', Editor.zoomFit);
        $('#tiles-toggle').addEventListener('change', (e) => { Editor.setShowTiles(e.target.checked); App.setPref('showTiles', e.target.checked); });
        $('#grid-toggle').addEventListener('change', (e) => { Editor.setShowGrid(e.target.checked); App.setPref('showGrid', e.target.checked); });
        const snapT = $('#snap-toggle');
        if (snapT) {
            snapT.addEventListener('change', (e) => { Editor.setSnap(e.target.checked); App.setPref('snap', e.target.checked); });
        }
        // the canvas toggles are remembered per player
        const pf = App.prefs();
        if (pf.showTiles === false) { $('#tiles-toggle').checked = false; Editor.setShowTiles(false); }
        if (pf.showGrid === true) { $('#grid-toggle').checked = true; Editor.setShowGrid(true); }
        if (pf.snap === false && snapT) { snapT.checked = false; Editor.setSnap(false); }
        // CEF has no download handler, so `<a download>` did nothing at all.
        // Compose the atlas, ship it to the server and let it write a real
        // .png: then tell the player exactly where it landed.
        $('#btn-download-png').addEventListener('click', async () => {
            if (downloadBusy) { return; }
            const d = Editor.dims();
            /* The atlas PNG stays at the editor's working size on purpose:
               unlike the export, it rides to the server as ONE blob, and the
               transport drops anything over Config.limits.maxTransferBytes.
               A 4096×6144 atlas would be past that on most maps. */
            const TS = d.EDIT_TILE;
            const cv = document.createElement('canvas');
            cv.width = d.AW; cv.height = d.AH;
            setDownloadBusy(true);
            const tiles = await Editor.composeTilesAsync(TS);
            if (!tiles.length) { setDownloadBusy(false); return; }
            let left = tiles.length;
            const ctx = cv.getContext('2d');
            tiles.forEach(t => {
                const img = new Image();
                img.onload = async () => {
                    ctx.drawImage(img, t.col * TS, t.row * TS);
                    if (--left > 0) { return; }
                    try {
                        const name = (currentProject.name || 'minimap_atlas')
                            .replace(/[^\w\-]+/g, '_') || 'minimap_atlas';
                        // encode assíncrono: o atlas inteiro em PNG bloqueava
                        const image = await Editor.encodeCanvas(cv);
                        // the answer is 'downloadResult'; a failed upload never
                        // gets one, so it has to release the button itself
                        const failed = () => {
                            setDownloadBusy(false);
                            App.toast(App.t('download_failed', 'Could not save the PNG.'), 'error');
                        };
                        const res = await App.sendBlob('download_png', { name, image }, {
                            onTransfer: (p) => { if (p.failed) { failed(); } },
                        });
                        if (!res || res.ok !== true) { failed(); }
                    } catch (err) {
                        setDownloadBusy(false);
                        App.toast(App.t('download_failed', 'Could not save the PNG.'), 'error');
                    }
                };
                img.onerror = () => {
                    if (--left <= 0) { setDownloadBusy(false); }
                };
                img.src = t.image;
            });
        });

        Editor.onEvent('zoom', (z) => {
            $('#zoom-value').textContent = Math.round(z * 100) + '%';
        });
        // detalhe da base à vista: 1K atlas de trabalho, 2K em alta, 4K nativo
        Editor.onEvent('quality', (q) => {
            const b = $('#view-quality');
            if (!b) { return; }
            b.textContent = q.level === 2 ? '4K' : (q.level === 1 ? '2K' : '1K');
            b.dataset.level = String(q.level);
        });

        Editor.onEvent('cursor', (p) => {
            const d = Editor.dims();
            const wb = App.state.config.worldBounds;
            const inMap = p.x >= 0 && p.y >= 0 && p.x < d.AW && p.y < d.AH;
            const tileEl = $('#status-tile');
            // fora do mapa a leitura some, em vez de mostrar marcadores vazios
            const readout = $('.head-readout');
            readout.hidden = !inMap;
            if (readout.nextElementSibling) { readout.nextElementSibling.hidden = !inMap; }
            if (!inMap) { return; }
            const row = Math.floor(p.y / d.EDIT_TILE), col = Math.floor(p.x / d.EDIT_TILE);
            tileEl.hidden = false;
            tileEl.textContent = `minimap_${row}_${col}`;
            $('#status-px').textContent = `${Math.round(p.x * 2)}, ${Math.round(p.y * 2)} px`;
            const wx = wb.left + (p.x / d.AW) * (wb.right - wb.left);
            const wy = wb.top + (p.y / d.AH) * (wb.bottom - wb.top);
            $('#status-world').textContent = `${wx.toFixed(0)}, ${wy.toFixed(0)}`;
        });

        Editor.onEvent('brush', () => renderToolOptions());
    }

    /* ════════ WIRE EVERYTHING ════════ */

    function bindAll() {
        watchSelects();   // must run first so every select is styled from the start
        bindRail();
        bindLayerOps();
        bindThemes();
        bindDock();
        bindTopbar();
        bindCanvasHead();
        bindMaps();
        bindPostals();
        bindExtensions();
        bindAsk();
        bindIngame();
        syncPostalUI();
    }

})();

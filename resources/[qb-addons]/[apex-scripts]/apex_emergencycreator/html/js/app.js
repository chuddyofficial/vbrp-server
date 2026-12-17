/* ============================================================
   APEX EMERGENCY CREATOR, interface script
   Plain JS, no build step. The Lua side owns the truth (items,
   selection, camera); this page renders it and sends intents.
   ============================================================ */
(function () {
    'use strict';

    var RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'apex_emergencycreator';
    var $ = function (sel, root) { return (root || document).querySelector(sel); };
    var $$ = function (sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); };

    var S = {
        open: false, catalog: [], byId: {}, categories: [], palette: [], paletteById: {}, modes: [], stages: [], sirens: [],
        kits: [], items: [], selected: null, hovered: null, gizmo: { mode: 'move', space: 'vehicle', snap: true },
        dict: {}, locale: { code: 'en', list: ['en'], own: false, serverDefault: 'en' }, vehicle: {}, limits: { maxItems: 16 }, keys: {},
        dirty: false, canUndo: false, canRedo: false, category: 'lighting', search: '', preview: 1, siren: 0, busy: false,
        editor: { snapPosition: 0.01, snapRotation: 5 }, persist: true, inspectorAsset: null, modal: null, dragging: false,
        decals: [], selDecal: null, hoverDecal: null, tab: 'equipment', placing: false, livery: { maxPerVehicle: 16, allowImages: true, hosts: [] },
    };

    /* ── Helpers ─────────────────────────────────────────────── */
    function post(name, data) {
        try {
            fetch('https://' + RES + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) }).catch(function () {});
        } catch (e) {}
    }
    function t(s) { if (s === undefined || s === null) return ''; var k = String(s); return (S.dict && S.dict[k]) || k; }
    function tf(template) {
        var vals = [].slice.call(arguments, 1), i = 0;
        return t(String(template)).replace(/%s/g, function () { return i < vals.length ? String(vals[i++]) : ''; });
    }
    function h(tag, attrs, children) {
        var el;
        if (tag === 'svg' || tag === 'use') el = document.createElementNS('http://www.w3.org/2000/svg', tag);
        else el = document.createElement(tag);
        attrs = attrs || {};
        Object.keys(attrs).forEach(function (k) {
            var v = attrs[k];
            if (v === null || v === undefined || v === false) return;
            if (k === 'class') el.setAttribute('class', v);
            else if (k === 'text') el.textContent = v;
            else if (k === 'html') el.innerHTML = v;
            else if (k.indexOf('on') === 0 && typeof v === 'function') el.addEventListener(k.slice(2), v);
            else if (k === 'href' && tag === 'use') el.setAttributeNS('http://www.w3.org/1999/xlink', 'href', v), el.setAttribute('href', v);
            else if (k === 'style' && typeof v === 'object') Object.keys(v).forEach(function (p) { el.style.setProperty(p, v[p]); });
            else el.setAttribute(k, v);
        });
        (children || []).forEach(function (c) {
            if (c === null || c === undefined || c === false) return;
            if (typeof c === 'string' || typeof c === 'number') el.appendChild(document.createTextNode(String(c)));
            else el.appendChild(c);
        });
        return el;
    }
    function icon(name, cls) { return h('svg', { class: cls || '' }, [h('use', { href: '#i-' + name })]); }
    function clear(el) { while (el.firstChild) el.removeChild(el.firstChild); return el; }
    function fmt(v, d) { v = Number(v) || 0; return v.toFixed(d === undefined ? 3 : d); }
    function rgb(id) { var p = S.paletteById[id]; return p ? 'rgb(' + p.rgb.join(',') + ')' : 'rgb(120,120,120)'; }
    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
    function spec(id) { return S.byId[id]; }
    function keyName(v) { return String(v || '').toUpperCase(); }

    var SIDED = { front: 1, rear: 1, side: 1, dash: 1, rear_window: 1, trunk: 1 };
    var CAT_ICON = { lighting: 'cat-lighting', worklight: 'cat-worklight', traffic: 'cat-traffic', audio: 'cat-audio', guards: 'cat-guards', exterior: 'cat-exterior', comms: 'cat-comms', recovery: 'cat-recovery', fire: 'cat-fire' };

    /* ── Static text translation ─────────────────────────────── */
    function translateStatic() {
        $$('[data-t]').forEach(function (el) {
            if (!el.dataset.en) el.dataset.en = el.textContent.trim();
            el.textContent = t(el.dataset.en);
        });
        $$('[data-t-placeholder]').forEach(function (el) { el.placeholder = t(el.dataset.tPlaceholder); });
        $$('[data-tip]').forEach(function (el) {
            if (!el.dataset.tipEn) el.dataset.tipEn = el.dataset.tip;
            el.dataset.tip = t(el.dataset.tipEn);
        });
    }

    /* ── Toasts ──────────────────────────────────────────────── */
    var TOAST_ICON = { success: 'ok', error: 'err', warning: 'warn', inform: 'info' };
    function toast(text, kind, duration) {
        kind = TOAST_ICON[kind] ? kind : 'inform';
        var root = $('#toasts');
        var el = h('div', { class: 'toast ' + kind }, [icon(TOAST_ICON[kind]), h('span', { text: text })]);
        root.appendChild(el);
        while (root.children.length > 4) root.removeChild(root.firstChild);
        setTimeout(function () {
            el.classList.add('out');
            setTimeout(function () { if (el.parentNode) el.parentNode.removeChild(el); }, 260);
        }, duration || 3500);
    }

    /* ── Modals ──────────────────────────────────────────────── */
    function closeModal() {
        var root = $('#modal-root');
        clear(root);
        S.modal = null;
    }
    function openModal(build) {
        closeModal();
        var root = $('#modal-root');
        var scrim = h('div', { class: 'scrim', onmousedown: function (e) { if (e.target === scrim) closeModal(); } });
        var modal = build(scrim);
        scrim.appendChild(modal);
        root.appendChild(scrim);
        S.modal = scrim;
        return modal;
    }
    function confirmModal(opts) {
        return new Promise(function (resolve) {
            openModal(function () {
                var actions = opts.actions.map(function (a) {
                    return h('button', { class: a.kind || 'btn-ghost', onclick: function () { closeModal(); resolve(a.id); } }, [h('span', { text: a.label }), a.key ? h('kbd', { text: a.key }) : null]);
                });
                var m = h('div', { class: 'modal narrow' }, [
                    h('div', { class: 'modal-head' }, [h('div', {}, [h('div', { class: 'modal-title', text: opts.title }), opts.sub ? h('div', { class: 'modal-sub', text: opts.sub }) : null])]),
                    opts.body ? h('div', { class: 'modal-body' }, [opts.body]) : null,
                    h('div', { class: 'modal-foot' }, actions),
                ]);
                m._resolve = resolve;
                m._default = opts.defaultId;
                m._escape = opts.escapeId;
                return m;
            });
        });
    }

    /* ── Catalogue ───────────────────────────────────────────── */
    function catalogFiltered() {
        var q = S.search.trim().toLowerCase();
        return S.catalog.filter(function (p) {
            if (q) {
                var hay = (p.name + ' ' + t(p.type) + ' ' + p.type + ' ' + t(p.description) + ' ' + p.id).toLowerCase();
                return hay.indexOf(q) >= 0;
            }
            return p.category === S.category;
        });
    }

    function renderRail() {
        var rail = clear($('#cat-rail'));
        S.categories.forEach(function (c) {
            var count = S.catalog.filter(function (p) { return p.category === c.id; }).length;
            rail.appendChild(h('button', {
                class: 'rail-btn' + (c.id === S.category && !S.search ? ' active' : ''), 'data-cat': c.id,
                onclick: function () { S.category = c.id; S.search = ''; $('#search').value = ''; renderRail(); renderCatalog(); },
            }, [icon(CAT_ICON[c.id] || 'cat-exterior'), h('span', { class: 'rb-tip', text: t(c.label) }), h('span', { class: 'rb-count', text: count })]));
        });
    }

    function pieceTags(p) {
        var tags = [];
        if (p.cap.profile !== 'none') tags.push(h('span', { class: 'tag', title: t('Lights') }, [icon('bulb')]));
        if (p.cap.speaker) tags.push(h('span', { class: 'tag', title: t('Siren speaker') }, [icon('siren')]));
        if (p.cap.hasMotion) tags.push(h('span', { class: 'tag', title: t('Moving parts') }, [icon('gear')]));
        if (p.cap.screen) tags.push(h('span', { class: 'tag', title: t('Message board') }, [icon('board')]));
        return tags;
    }

    function renderCatalog() {
        var list = catalogFiltered();
        var grid = clear($('#cat-grid'));
        var title = $('#cat-title');
        var cat = S.categories.filter(function (c) { return c.id === S.category; })[0];
        clear(title);
        title.appendChild(h('span', { text: S.search ? tf('Results for "%s"', S.search) : t(cat ? cat.label : '') }));
        title.appendChild(h('small', { text: tf('%s pieces', list.length) }));
        $('#cat-count').textContent = String(S.catalog.length);
        if (!list.length) {
            grid.appendChild(h('div', { class: 'empty', style: { 'grid-column': '1 / -1' } }, [h('div', { class: 'empty-tile' }, [icon('search')]), h('span', { text: t('No piece matches that search') })]));
            return;
        }
        list.forEach(function (p, i) {
            var add = [];
            if (SIDED[p.placement]) {
                add.push(h('button', { text: 'L', title: t('Add on the left'), onclick: function (e) { e.stopPropagation(); addPiece(p.id, -1); } }));
                add.push(h('button', { text: 'R', title: t('Add on the right'), onclick: function (e) { e.stopPropagation(); addPiece(p.id, 1); } }));
            }
            add.push(h('button', { title: t('Add'), onclick: function (e) { e.stopPropagation(); addPiece(p.id, 0); } }, [icon('plus')]));
            grid.appendChild(h('div', { class: 'card', style: { '--i': Math.min(i, 12) }, onclick: function () { addPiece(p.id, 0); } }, [
                h('div', { class: 'card-img' }, [h('img', { src: p.image, alt: '', loading: 'lazy', draggable: 'false' })]),
                h('div', { class: 'card-tags' }, pieceTags(p)),
                h('div', { class: 'card-add' }, add),
                h('div', { class: 'card-body' }, [h('div', { class: 'card-name', text: p.name }), h('div', { class: 'card-type', text: t(p.type) })]),
            ]));
        });
    }

    function addPiece(id, side) {
        if (S.items.length >= (S.limits.maxItems || 16)) { toast(tf('A build may carry at most %s pieces', S.limits.maxItems || 16), 'error'); return; }
        post('ec:add', { asset: id, side: side || 0 });
    }

    /* ── Livery (stickers) ───────────────────────────────────── */
    var LIVERY_COLORS = ['#FFFFFF', '#111111', '#0B1B3F', '#1F5EFF', '#1565C0', '#C62828', '#8E0E14', '#F2C14E', '#F2E600', '#FF8F00', '#2E7D32', '#8E8E93'];
    var TEXT_PRESETS = ['POLICE', 'SHERIFF', 'STATE TROOPER', 'HIGHWAY PATROL', 'AMBULANCE', 'PARAMEDIC', 'FIRE RESCUE', 'FIRE DEPT', 'K-9 UNIT', 'SWAT', 'DIAL 911', '911', '12'];
    var QUICK_SETS = [['police', 'Police', 'star7'], ['sheriff', 'Sheriff', 'star6'], ['ems', 'Medical', 'starlife'], ['fire', 'Fire', 'maltese'], ['highway', 'Highway patrol', 'wings'], ['tow', 'Recovery', 'bolt']];
    var EMBLEM_DEFAULTS = { star7: ['#F2C14E', '#0B1B3F'], star6: ['#C9A227', '#3B2F1A'], starlife: ['#1F5EFF', '#FFFFFF'], maltese: ['#C1121F', '#F2C14E'], shield: ['#0B1B3F', '#FFFFFF'], badge: ['#F2C14E', '#0B1B3F'], cross: ['#2E7D32', '#FFFFFF'], paw: ['#111111', '#F2C14E'], bolt: ['#F2C14E', '#111111'], wings: ['#C9A227', '#0B1B3F'] };
    // pattern: colour A, colour B, rows, width m, height m
    var PATTERN_DEFAULTS = { stripe: ['#1F5EFF', '#FFFFFF', 1, 1.6, 0.12], dualstripe: ['#1F5EFF', '#C62828', 1, 2.0, 0.14], battenburg: ['#1F5EFF', '#F2E600', 2, 1.6, 0.26], sillitoe: ['#111111', '#FFFFFF', 3, 1.6, 0.18], chevron: ['#C62828', '#F2E600', 1, 0.9, 0.35], hazard: ['#111111', '#F2C14E', 1, 1.2, 0.12] };
    var livDraft = { text: 'POLICE', font: 'bahnschrift', color: '#FFFFFF', color2: '#0B1B3F', url: '' };
    var keepAspect = true;

    function remPx() { return parseFloat(getComputedStyle(document.documentElement).fontSize) || 10; }
    function textAspect(text) { return Math.max(1.2, String(text || '').length * 0.62 + 0.25); }
    function decalAspect(d) { return (d.w || 1) / Math.max(0.001, d.h || 1); }
    function decalLabel(d) {
        if (d.kind === 'text') return d.text;
        if (d.kind === 'emblem') return t((ApexLivery.EMBLEMS[d.emblem] || {}).label || d.emblem) + (d.text ? ' · ' + d.text : '');
        if (d.kind === 'pattern') return t((ApexLivery.PATTERNS[d.pattern] || {}).label || d.pattern);
        return t('Custom image');
    }
    function decalKindLabel(d) { return { text: t('Text'), emblem: t('Emblem'), pattern: t('Pattern'), image: t('Image') }[d.kind] || d.kind; }

    /** A live preview of a sticker, drawn by the same code the game atlas uses. */
    function livPreview(specObj, pw, ph, aspect) {
        var wrap = h('div', { class: 'lp', style: { width: pw + 'px', height: ph + 'px' } });
        var bx = ApexLivery.boxFor(aspect || 1, pw, ph);
        var inner = h('div', { class: 'lp-box', style: { left: bx.x + 'px', top: bx.y + 'px' } });
        wrap.appendChild(inner);
        ApexLivery.render(inner, specObj, bx.w, bx.h);
        // text is fitted against its real width: fit again once it is in the page and the fonts are in
        var refit = function () { if (inner._fit) inner._fit(); };
        setTimeout(refit, 0);
        if (document.fonts && document.fonts.ready) document.fonts.ready.then(refit);
        return wrap;
    }

    function armDecal(specObj) {
        var max = (S.livery && S.livery.maxPerVehicle) || 16;
        if (S.decals.length >= max) { toast(tf('A livery may carry at most %s stickers', max), 'error'); return; }
        post('ec:decal:arm', { spec: specObj });
        S.placing = true;
        renderPlacing();
    }

    function cancelPlacing() {
        if (!S.placing) return;
        S.placing = false;
        post('ec:decal:cancel');
        renderPlacing();
    }

    function renderPlacing() {
        $('#placing').hidden = !S.placing;
        $('#viewport').classList.toggle('placing', !!S.placing);
    }

    /** Same rule as ECLivery.CleanUrl on the server: https, and the host list when there is one. */
    function imageUrlProblem(u) {
        if (!/^https:\/\/[A-Za-z0-9.-]+[A-Za-z0-9]([\/:?#]\S*)?$/.test(u) || u.length > 300 || /["'<>`\\]/.test(u)) return t('Paste a direct https link to an image');
        var hosts = (S.livery && S.livery.hosts) || [];
        if (!hosts.length) return null;
        var host = ((u.match(/^https:\/\/([^\/:]+)/) || [])[1] || '').toLowerCase();
        var ok = hosts.some(function (a) { a = String(a).toLowerCase(); return host === a || host.slice(-(a.length + 1)) === '.' + a; });
        return ok ? null : tf('Images may only come from: %s', hosts.join(', '));
    }

    /* ── uploading an image from this PC ─────────────────────── */
    // The sticker texture shows at most 512 x 256: the image is shrunk to
    // that box and compressed before it leaves. The server keeps it and sends
    // it to every player who sees the sticker; the sticker keeps 'apxec:<id>'.
    function prepareImage(file) {
        return new Promise(function (resolve, reject) {
            if (!file || !/^image\/(png|jpe?g|webp|gif|bmp)$/i.test(file.type || '')) { reject(t('That file is not an image')); return; }
            var reader = new FileReader();
            reader.onerror = function () { reject(t('That file is not an image')); };
            reader.onload = function () {
                var img = new Image();
                img.onerror = function () { reject(t('That file is not an image')); };
                img.onload = function () {
                    var nw = img.naturalWidth, nh = img.naturalHeight;
                    if (!nw || !nh) { reject(t('That file is not an image')); return; }
                    var scale = Math.min(1, 512 / nw, 256 / nh);
                    var w = Math.max(1, Math.round(nw * scale)), ht = Math.max(1, Math.round(nh * scale));
                    var maxChars = Math.floor(((S.livery && S.livery.maxUploadKB) || 256) * 1024 * 4 / 3);
                    var canvas = document.createElement('canvas'), out = null;
                    for (var attempt = 0; attempt < 10; attempt++) {
                        canvas.width = w; canvas.height = ht;
                        var ctx = canvas.getContext('2d');
                        ctx.clearRect(0, 0, w, ht);
                        ctx.drawImage(img, 0, 0, w, ht);
                        // WEBP keeps the transparency and is small; PNG where WEBP cannot be written
                        out = canvas.toDataURL('image/webp', Math.max(0.5, 0.92 - attempt * 0.07));
                        if (out.indexOf('data:image/webp') !== 0) out = canvas.toDataURL('image/png');
                        if (out.length <= maxChars) break;
                        if (attempt >= 4) { w = Math.max(1, Math.round(w * 0.8)); ht = Math.max(1, Math.round(ht * 0.8)); }
                    }
                    if (!out || out.length > maxChars) { reject(t('That image is too big or not an image')); return; }
                    resolve({ data: out, aspect: nw / nh });
                };
                img.src = reader.result;
            };
            reader.readAsDataURL(file);
        });
    }

    // { data, aspect, index }: an upload waiting for the server (index = the
    // sticker whose image it replaces, null for a new sticker)
    var uploading = null;
    function uploadImage(file, index) {
        if (uploading) { toast(t('An image is still uploading'), 'warning'); return; }
        prepareImage(file).then(function (img) {
            uploading = { data: img.data, aspect: img.aspect, index: index || null };
            post('ec:image:upload', { data: img.data });
            if (S.tab === 'livery') renderLivery();
            if (index) renderInspector(true);
        }, function (reason) { toast(reason, 'error'); });
    }

    function onImageStored(d) {
        var up = uploading;
        uploading = null;
        if (S.tab === 'livery') renderLivery();
        if (!up) return;
        if (!d.ok) {
            toast(d.reason || t('The image could not be stored'), 'error');
            if (up.index) renderInspector(true);
            return;
        }
        ApexLivery.images[d.id] = up.data;
        var url = 'apxec:' + d.id;
        if (up.index) {
            var c = S.decals[up.index - 1];
            if (c && c.kind === 'image') sendDecalUpdate(up.index, { url: url, h: Number(clamp(c.w / up.aspect, 0.02, 2).toFixed(3)) }, false);
            return;
        }
        var w = up.aspect >= 1 ? 0.6 : 0.6 * up.aspect;
        armDecal({ kind: 'image', url: url, w: w, h: w / up.aspect, color: '#FFFFFF', color2: '#000000' });
    }

    function fileInput(onFile) {
        var input = h('input', { type: 'file', accept: 'image/png,image/jpeg,image/webp,image/gif', style: { display: 'none' } });
        input.addEventListener('change', function () { if (input.files && input.files[0]) onFile(input.files[0]); input.value = ''; });
        return input;
    }

    function textSpec(text) {
        return { kind: 'text', text: text, font: livDraft.font, color: livDraft.color, color2: livDraft.color2, stroke: 0.06, spacing: 0.05, weight: 900, italic: false, w: 1.0, h: 1.0 / textAspect(text) };
    }

    function colorRow(current, onPick) {
        var hex = h('input', { type: 'text', class: 'hex mono', maxlength: 7, value: current || '', spellcheck: 'false' });
        hex.addEventListener('change', function () {
            var v = hex.value.trim().toUpperCase(); if (v.charAt(0) !== '#') v = '#' + v;
            if (/^#[0-9A-F]{6}$/.test(v)) { hex.value = v; onPick(v); } else { hex.value = current || ''; toast(t('Use a colour like #1F5EFF'), 'warning'); }
        });
        hex.addEventListener('keydown', function (e) { if (e.key === 'Enter') hex.blur(); e.stopPropagation(); });
        var row = h('div', { class: 'color-row' }, LIVERY_COLORS.map(function (c) {
            return h('button', { class: 'cs' + (String(current).toUpperCase() === c ? ' active' : ''), style: { background: c }, title: c, onclick: function () { onPick(c); } });
        }).concat([hex]));
        return row;
    }

    function livSection(title, iconName, sub, body) {
        return h('div', { class: 'liv-sec' }, [
            h('div', { class: 'liv-sec-head' }, [h('div', { class: 'eyebrow' }, [icon(iconName), h('span', { text: title })])]),
            sub ? h('div', { class: 'liv-sub', text: sub }) : null,
            body,
        ]);
    }

    function renderLivery() {
        var scroller = $('#liv-scroll');
        var keepScroll = scroller.scrollTop;
        var box = clear(scroller);
        $('#liv-count').textContent = String(S.decals.length);
        var R = remPx();

        // quick sets
        box.appendChild(livSection(t('Quick sets'), 'bolt', t('A complete livery in one click, stuck to this vehicle. Every sticker stays editable.'),
            h('div', { class: 'qs-grid' }, QUICK_SETS.map(function (q) {
                var d = EMBLEM_DEFAULTS[q[2]];
                return h('button', { class: 'qs', onclick: function () { post('ec:decal:quick', { set: q[0] }); } }, [
                    livPreview({ kind: 'emblem', emblem: q[2], color: d[0], color2: d[1] }, R * 3.4, R * 3.4, 1),
                    h('span', { text: t(q[1]) }),
                ]);
            }))));

        // text
        var prevHost = h('div', { class: 'liv-text-prev' });
        var paintText = function () {
            clear(prevHost);
            var txt = livDraft.text || ' ';
            prevHost.appendChild(livPreview(textSpec(txt), R * 29, R * 5.6, textAspect(txt)));
        };
        var input = h('input', { type: 'text', class: 'liv-input', maxlength: 32, value: livDraft.text, spellcheck: 'false', placeholder: t('Type the text') });
        input.addEventListener('input', function () { livDraft.text = input.value; paintText(); });
        input.addEventListener('keydown', function (e) { if (e.key === 'Enter' && livDraft.text.trim()) armDecal(textSpec(livDraft.text.trim())); e.stopPropagation(); if (e.key === 'Escape') input.blur(); });
        var fonts = h('div', { class: 'chips font-chips' }, Object.keys(ApexLivery.FONTS).map(function (id) {
            var f = ApexLivery.FONTS[id];
            return h('button', { class: 'chip sm' + (livDraft.font === id ? ' active' : ''), style: { 'font-family': f.family, 'font-stretch': f.stretch, 'font-weight': String(f.weight || 800) }, onclick: function () { livDraft.font = id; renderLivery(); } }, [h('span', { text: f.label })]);
        }));
        var presets = h('div', { class: 'chips' }, TEXT_PRESETS.map(function (p) {
            return h('button', { class: 'chip sm', onclick: function () { livDraft.text = p; input.value = p; paintText(); } }, [h('span', { text: p })]);
        }));
        paintText();
        box.appendChild(livSection(t('Text'), 'text', t('Words, unit numbers, call signs. Up to 32 characters.'), h('div', {}, [
            prevHost, input, presets,
            h('div', { class: 'liv-lab', text: t('Font') }), fonts,
            h('div', { class: 'liv-duo' }, [
                h('div', {}, [h('div', { class: 'liv-lab', text: t('Fill') }), colorRow(livDraft.color, function (c) { livDraft.color = c; renderLivery(); })]),
                h('div', {}, [h('div', { class: 'liv-lab', text: t('Outline') }), colorRow(livDraft.color2, function (c) { livDraft.color2 = c; renderLivery(); })]),
            ]),
            h('button', { class: 'btn-primary liv-go', onclick: function () { if (livDraft.text.trim()) armDecal(textSpec(livDraft.text.trim())); else input.focus(); } }, [icon('sticker'), h('span', { text: t('Stick on the vehicle') })]),
        ])));

        // emblems
        box.appendChild(livSection(t('Emblems'), 'emblem', t('Badges and symbols. Colours and the text inside are set after placing.'),
            h('div', { class: 'emb-grid' }, Object.keys(ApexLivery.EMBLEMS).map(function (id) {
                var d = EMBLEM_DEFAULTS[id] || ['#F2C14E', '#0B1B3F'];
                var aspect = id === 'wings' ? 1.6 : 1;
                var s = { kind: 'emblem', emblem: id, color: d[0], color2: d[1], text: '' };
                return h('button', { class: 'emb', title: t(ApexLivery.EMBLEMS[id].label), onclick: function () {
                    var o = Object.assign({}, s); o.h = 0.34; o.w = 0.34 * aspect; armDecal(o);
                } }, [livPreview(s, R * 4.4, R * 4.4, 1), h('span', { text: t(ApexLivery.EMBLEMS[id].label) })]);
            }))));

        // patterns
        box.appendChild(livSection(t('Patterns'), 'pattern', t('Stripes, checks and chevrons of emergency vehicles.'),
            h('div', { class: 'pat-grid' }, Object.keys(ApexLivery.PATTERNS).map(function (id) {
                var d = PATTERN_DEFAULTS[id];
                var s = { kind: 'pattern', pattern: id, color: d[0], color2: d[1], rows: d[2] };
                return h('button', { class: 'pat', onclick: function () {
                    var o = Object.assign({}, s); o.w = d[3]; o.h = d[4]; armDecal(o);
                } }, [livPreview(s, R * 14, R * 2.8, Math.max(3, d[3] / d[4])), h('span', { text: t(ApexLivery.PATTERNS[id].label) })]);
            }))));

        // custom image
        if (!S.livery || S.livery.allowImages !== false) {
            var url = h('input', { type: 'text', class: 'liv-input mono', value: livDraft.url, spellcheck: 'false', placeholder: 'https://i.imgur.com/example.png' });
            url.addEventListener('input', function () { livDraft.url = url.value.trim(); });
            url.addEventListener('keydown', function (e) { e.stopPropagation(); if (e.key === 'Enter') addImage(); if (e.key === 'Escape') url.blur(); });
            var addImage = function () {
                var u = livDraft.url;
                var problem = imageUrlProblem(u);
                if (problem) { toast(problem, 'warning'); return; }
                var img = new Image();
                img.referrerPolicy = 'no-referrer';
                img.onload = function () {
                    var aspect = img.naturalWidth / Math.max(1, img.naturalHeight);
                    var w = aspect >= 1 ? 0.6 : 0.6 * aspect;
                    armDecal({ kind: 'image', url: u, w: w, h: w / aspect, color: '#FFFFFF', color2: '#000000' });
                };
                img.onerror = function () { toast(t('That link is not an image the game can load'), 'error'); };
                img.src = u;
            };
            // from this PC: click, drop a file, or paste one (Ctrl+V)
            var pick = fileInput(function (f) { uploadImage(f, null); });
            var busyNew = !!(uploading && !uploading.index);
            var drop = h('button', { class: 'liv-drop' + (busyNew ? ' busy' : ''), onclick: function () { if (!uploading) pick.click(); } }, [
                busyNew ? h('span', { class: 'spin' }) : icon('upload'),
                h('span', { class: 'ld-title', text: busyNew ? t('Uploading') : t('Upload an image') }),
                h('span', { class: 'ld-sub', text: t('Click, drop a file here or paste one (Ctrl+V). PNG, JPG or WEBP.') }),
            ]);
            drop.addEventListener('dragover', function (e) { e.preventDefault(); drop.classList.add('over'); });
            drop.addEventListener('dragleave', function () { drop.classList.remove('over'); });
            drop.addEventListener('drop', function (e) {
                e.preventDefault(); drop.classList.remove('over');
                var f = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
                if (f) uploadImage(f, null);
            });
            var hostsNote = (S.livery && S.livery.hosts && S.livery.hosts.length) ? h('div', { class: 'liv-note', text: tf('Allowed hosts: %s', S.livery.hosts.join(', ')) }) : null;
            box.appendChild(livSection(t('Custom image'), 'image', t('An image from this PC or a direct link to one. Transparent PNGs keep their shape.'), h('div', {}, [
                drop, pick,
                h('div', { class: 'liv-or' }, [h('span', { text: t('or a link') })]),
                url,
                hostsNote,
                h('button', { class: 'btn-soft liv-go', onclick: addImage }, [icon('sticker'), h('span', { text: t('Stick on the vehicle') })]),
            ])));
        }
        // the rebuild emptied the list first: put the reader back where they were
        scroller.scrollTop = keepScroll;
    }

    function setTab(tab) {
        S.tab = tab === 'livery' ? 'livery' : 'equipment';
        $$('#left-tabs .tab').forEach(function (b) { b.classList.toggle('active', b.dataset.tab === S.tab); });
        $('#pane-equipment').hidden = S.tab !== 'equipment';
        $('#pane-livery').hidden = S.tab !== 'livery';
        if (S.tab === 'livery') renderLivery();
    }

    /* ── Installed list ──────────────────────────────────────── */
    function listSignature() {
        return S.selected + '|' + S.selDecal + '|' + S.items.map(function (it) { return it.asset + ':' + it.primary + ':' + it.secondary + ':' + (it.lights !== false); }).join(',') +
            '|' + S.decals.map(function (d) { return d.kind + ':' + (d.text || d.emblem || d.pattern || d.url) + ':' + d.color + ':' + d.color2 + ':' + decalAspect(d).toFixed(2); }).join(',');
    }

    function renderDecalRows(list) {
        var max = (S.livery && S.livery.maxPerVehicle) || 16;
        list.appendChild(h('div', { class: 'inst-sub' }, [icon('brush'), h('span', { text: t('Livery') }), h('span', { class: 'count mono', text: S.decals.length + ' / ' + max })]));
        var R = remPx();
        S.decals.forEach(function (d, i) {
            var index = i + 1;
            list.appendChild(h('div', {
                class: 'row decal' + (S.selDecal === index ? ' active' : '') + (S.hoverDecal === index ? ' hovered' : ''), 'data-decal': index,
                onclick: function () { post('ec:decal:select', { index: index }); S.selDecal = index; S.selected = null; renderInstalled(); renderInspector(true); },
                ondblclick: function () { post('ec:decal:focus', { index: index }); },
            }, [
                h('span', { class: 'row-idx', text: String(index).padStart(2, '0') }),
                h('div', { class: 'row-thumb wide' }, [livPreview(d, R * 5.0, R * 2.8, decalAspect(d))]),
                h('div', { class: 'row-body' }, [h('div', { class: 'row-name', text: decalLabel(d) }), h('div', { class: 'row-meta' }, [h('span', { text: decalKindLabel(d) + ' · ' + d.w.toFixed(2) + ' x ' + d.h.toFixed(2) + ' m' })])]),
                h('button', { class: 'row-x', title: t('Remove'), onclick: function (e) { e.stopPropagation(); post('ec:decal:remove', { index: index }); } }, [icon('trash')]),
            ]));
        });
    }

    function renderInstalled() {
        S.listSig = listSignature();
        var list = clear($('#inst-list'));
        $('#inst-count').textContent = S.items.length + ' / ' + (S.limits.maxItems || 16);
        $('#liv-count').textContent = String(S.decals.length);
        if (!S.items.length && !S.decals.length) {
            list.appendChild(h('div', { class: 'empty' }, [h('div', { class: 'empty-tile' }, [icon('car')]), h('span', {}, [h('strong', { text: t('Nothing installed yet') }), h('br'), t('Pick a piece from the catalogue')])]));
            return;
        }
        S.items.forEach(function (it, i) {
            var p = spec(it.asset) || { name: it.asset, type: '', image: '', cap: { profile: 'none' } };
            var index = i + 1;
            var meta = [h('span', { text: t(p.type) })];
            if (p.cap.profile !== 'none' && p.cap.profile !== 'message') {
                meta.push(h('span', { class: 'sw', style: { background: rgb(it.primary) } }));
                if (!p.cap.single) meta.push(h('span', { class: 'sw', style: { background: rgb(it.secondary) } }));
            }
            list.appendChild(h('div', {
                class: 'row' + (S.selected === index ? ' active' : '') + (S.hovered === index ? ' hovered' : ''), 'data-index': index,
                onclick: function () { post('ec:select', { index: index }); S.selected = index; S.selDecal = null; renderInstalled(); renderInspector(true); },
                ondblclick: function () { post('ec:focus', { index: index }); },
            }, [
                h('span', { class: 'row-idx', text: String(index).padStart(2, '0') }),
                h('div', { class: 'row-thumb' }, [h('img', { src: p.image, alt: '', draggable: 'false' })]),
                h('div', { class: 'row-body' }, [h('div', { class: 'row-name', text: p.name }), h('div', { class: 'row-meta' }, meta)]),
                // the lights of this piece, on and off (kept in the build)
                p.cap.profile !== 'none' ? h('button', {
                    class: 'row-light' + (it.lights !== false ? ' on' : ''), title: it.lights !== false ? t('Lights on: click to switch them off') : t('Lights off: click to switch them on'),
                    onclick: function (e) { e.stopPropagation(); post('ec:update', { index: index, patch: { lights: it.lights === false }, live: false }); },
                }, [icon('bulb')]) : null,
                h('button', { class: 'row-x', title: t('Remove'), onclick: function (e) { e.stopPropagation(); post('ec:remove', { index: index }); } }, [icon('trash')]),
            ]));
        });
        if (S.decals.length) renderDecalRows(list);
    }

    /* ── Inspector ───────────────────────────────────────────── */
    var liveTimer = null;
    function sendUpdate(index, patch, live) {
        if (live) {
            if (liveTimer) clearTimeout(liveTimer);
            liveTimer = setTimeout(function () { liveTimer = null; post('ec:update', { index: index, patch: patch, live: true }); }, 24);
        } else {
            if (liveTimer) { clearTimeout(liveTimer); liveTimer = null; }
            post('ec:update', { index: index, patch: patch, live: false });
        }
    }

    function numField(axis, label, value, step, decimals, onChange, unit) {
        var input = h('input', { type: 'number', step: step, value: fmt(value, decimals) });
        var lab = h('label', { class: axis }, [h('span', { text: label }), h('small', { text: unit || '' })]);
        var wrap = h('div', { class: 'num' }, [lab, input]);
        input.addEventListener('input', function () { var v = parseFloat(input.value); if (!isNaN(v)) onChange(v, true); });
        input.addEventListener('change', function () { var v = parseFloat(input.value); if (!isNaN(v)) { onChange(v, false); input.value = fmt(v, decimals); } });
        input.addEventListener('keydown', function (e) {
            if (e.key === 'Enter') { input.blur(); }
            if (e.key === 'ArrowUp' || e.key === 'ArrowDown') {
                e.preventDefault();
                var mult = e.shiftKey ? 10 : (e.altKey ? 0.1 : 1);
                var v = (parseFloat(input.value) || 0) + (e.key === 'ArrowUp' ? 1 : -1) * step * mult;
                input.value = fmt(v, decimals); onChange(v, false);
            }
        });
        // scrub on the label: drag horizontally to change the value
        lab.addEventListener('mousedown', function (e) {
            e.preventDefault();
            var startX = e.clientX, startV = parseFloat(input.value) || 0;
            var move = function (ev) {
                var mult = ev.shiftKey ? 10 : (ev.altKey ? 0.1 : 1);
                var v = startV + (ev.clientX - startX) * step * mult * 0.5;
                input.value = fmt(v, decimals); onChange(v, true);
            };
            var up = function () { document.removeEventListener('mousemove', move); document.removeEventListener('mouseup', up); var v = parseFloat(input.value); if (!isNaN(v)) onChange(v, false); };
            document.addEventListener('mousemove', move); document.addEventListener('mouseup', up);
        });
        wrap._input = input;
        return wrap;
    }

    function sliderField(label, value, min, max, step, format, onChange) {
        var input = h('input', { type: 'range', min: min, max: max, step: step, value: value });
        var val = h('span', { text: format(value) });
        var head = h('div', { class: 'sl-head' }, [h('span', { text: label }), val]);
        var wrap = h('div', { class: 'slider' }, [head, input]);
        var paint = function () { input.style.setProperty('--p', ((input.value - min) / (max - min) * 100) + '%'); };
        paint();
        input.addEventListener('input', function () { paint(); val.textContent = format(parseFloat(input.value)); onChange(parseFloat(input.value), true); });
        input.addEventListener('change', function () { onChange(parseFloat(input.value), false); });
        wrap._input = input; wrap._val = val; wrap._paint = paint; wrap._format = format;
        return wrap;
    }

    function switchRow(label, sub, on, onChange) {
        var sw = h('button', { class: 'switch' + (on ? ' on' : '') });
        sw.addEventListener('click', function () { var next = !sw.classList.contains('on'); sw.classList.toggle('on', next); onChange(next); });
        return h('div', { class: 'switch-row' }, [h('div', {}, [label, sub ? h('small', { text: sub }) : null]), sw]);
    }

    function section(title, iconName, children, index, valueChip) {
        return h('div', { class: 'sec', style: { '--i': index || 0 } }, [
            h('div', { class: 'sec-head' }, [h('div', { class: 'eyebrow' }, [icon(iconName), h('span', { text: title })]), valueChip ? h('span', { class: 'sec-val', text: valueChip }) : null]),
        ].concat(children));
    }

    function renderInspectorEmpty() {
        var box = clear($('#inspector'));
        box.appendChild(h('div', { class: 'hint' }, [icon('info'), h('div', { html: '<b>' + t('No piece selected') + '</b><br>' + t('Click a piece on the vehicle to select it, or pick one from the catalogue to install it.') })]));
        box.appendChild(h('div', { class: 'steps' }, [
            h('div', { class: 'step' }, [h('span', { class: 'n', text: '1' }), h('span', { html: '<b>' + t('Install') + '</b> ' + t('a piece from the catalogue. It lands on a sensible spot of the vehicle.') })]),
            h('div', { class: 'step' }, [h('span', { class: 'n', text: '2' }), h('span', { html: '<b>' + t('Drag the arrows') + '</b> ' + t('to move it, press E for the rotation rings. Hold the left mouse button on the vehicle to orbit, the right button to pan, the wheel to zoom.') })]),
            h('div', { class: 'step' }, [h('span', { class: 'n', text: '3' }), h('span', { html: '<b>' + t('Set the lights') + '</b> ' + t('here: channel colours, pattern, speed, intensity and range. The dock below previews every stage.') })]),
            h('div', { class: 'step' }, [h('span', { class: 'n', text: '4' }), h('span', { html: '<b>' + t('Dress it') + '</b> ' + t('in the Livery tab: words, unit numbers, emblems, stripes or your own image.') })]),
            h('div', { class: 'step' }, [h('span', { class: 'n', text: '5' }), h('span', { html: '<b>' + t('Save') + '</b> ' + t('and every player sees the vehicle equipped. The build follows the plate.') })]),
        ]));
    }

    var insp = { index: null, fields: {} };

    function renderInspector(force) {
        if (S.selDecal) { renderDecalInspector(force); return; }
        var index = S.selected;
        var it = index ? S.items[index - 1] : null;
        if (!it) { insp.index = null; renderInspectorEmpty(); return; }
        var p = spec(it.asset);
        if (!p) { renderInspectorEmpty(); return; }
        var host = $('#inspector');
        if (!force && insp.index === index && insp.asset === it.asset) {
            var act = document.activeElement;
            var editing = act && act.tagName === 'INPUT' && host.contains(act);
            var snap = inspSnap(it);
            if (snap === insp.snap || editing) { insp.snap = snap; patchInspector(it, p); return; }
            // switches, chips and board text changed from outside (undo, folding):
            // rebuild in place, quietly, keeping the scroll position
            var keepScroll = host.scrollTop;
            renderInspectorBody(index, it, p, true);
            host.scrollTop = keepScroll;
            return;
        }
        renderInspectorBody(index, it, p, false);
    }

    function inspSnap(it) {
        return JSON.stringify([it.primary, it.secondary, it.mode, it.lights !== false, it.motion ? [it.motion.enabled, it.motion.scan] : 0, it.board || 0]);
    }

    function renderInspectorBody(index, it, p, quiet) {
        insp = { index: index, asset: it.asset, fields: {}, snap: inspSnap(it) };
        var box = clear($('#inspector'));
        box.classList.toggle('quiet', !!quiet);
        var upd = function (patch, live) { sendUpdate(index, patch, live); };

        box.appendChild(h('div', { class: 'insp-head' }, [
            h('div', { class: 'insp-img' }, [h('img', { src: p.image, alt: '', draggable: 'false' })]),
            h('div', { class: 'insp-title' }, [h('div', { class: 'insp-name', text: p.name }), h('div', { class: 'insp-type', text: t(p.type) }), h('div', { class: 'insp-desc', text: t(p.description) })]),
        ]));
        box.appendChild(h('div', { class: 'insp-actions' }, [
            h('button', { class: 'tool', 'data-tip': t('Frame the camera on it (F)'), onclick: function () { post('ec:focus', { index: index }); } }, [icon('focus'), h('span', { text: t('Focus') })]),
            h('button', { class: 'tool', 'data-tip': t('Copy next to it (Ctrl+D)'), onclick: function () { post('ec:duplicate', { index: index }); } }, [icon('copy'), h('span', { text: t('Duplicate') })]),
            h('button', { class: 'tool', 'data-tip': t('Copy to the other side (Ctrl+M)'), onclick: function () { post('ec:mirror', { index: index }); } }, [icon('mirror'), h('span', { text: t('Mirror') })]),
            h('button', { class: 'tool danger', 'data-tip': t('Remove (Del)'), onclick: function () { post('ec:remove', { index: index }); } }, [icon('trash'), h('span', { text: t('Remove') })]),
        ]));

        // Position and rotation. Every change reads the LIVE item: the gizmo, undo
        // and the other fields move it after this section was built.
        var current = function () { var x = S.items[index - 1]; return (x && x.asset === it.asset) ? x : it; };
        var posFields = ['x', 'y', 'z'].map(function (axis, a) {
            return numField(axis, axis.toUpperCase(), it.pos[a], 0.005, 3, function (v, live) {
                var c = current(); var np = [c.pos[0], c.pos[1], c.pos[2]]; np[a] = v; c.pos = np; upd({ pos: np }, live);
            }, 'm');
        });
        var rotFields = ['x', 'y', 'z'].map(function (axis, a) {
            return numField(axis, axis.toUpperCase(), it.rot[a], 1, 1, function (v, live) {
                var c = current(); var nr = [c.rot[0], c.rot[1], c.rot[2]]; nr[a] = v; c.rot = nr; upd({ rot: nr }, live);
            }, '°');
        });
        insp.fields.pos = posFields; insp.fields.rot = rotFields;
        box.appendChild(section(t('Position'), 'move', [h('div', { class: 'fields' }, posFields)], 0, t('drag the labels')));
        box.appendChild(section(t('Rotation'), 'rotate', [h('div', { class: 'fields' }, rotFields)], 1));

        // Lights
        if (p.cap.profile !== 'none' && p.cap.profile !== 'message') {
            var kids = [];
            kids.push(switchRow(t('Lights of this piece'), it.lights !== false ? t('On: it follows the light stages') : t('Off: it stays dark in every stage, here and in game'),
                it.lights !== false, function (on) { upd({ lights: on }, false); }));
            var colorRow = function (channel, current) {
                var sw = h('div', { class: 'swatches' }, S.palette.map(function (c) {
                    var allowed = p.cap.colors.indexOf(c.id) >= 0;
                    return h('button', { class: 'sw-btn' + (current === c.id ? ' active' : ''), style: { background: rgb(c.id) }, title: t(c.label), disabled: !allowed, 'data-color': c.id,
                        onclick: function () { var patch = {}; patch[channel] = c.id; upd(patch, false); } });
                }));
                return sw;
            };
            if (p.cap.single) {
                kids.push(h('div', { class: 'chan', style: { 'grid-template-columns': '1fr' } }, [h('div', {}, [h('div', { class: 'lab', text: p.cap.fixed ? t('Fixed lens colour') : t('Lens colour') }), colorRow('primary', it.primary)])]));
            } else {
                kids.push(h('div', { class: 'chan' }, [
                    h('div', {}, [h('div', { class: 'lab' }, [h('b', { text: 'A' }), t('Channel A')]), colorRow('primary', it.primary)]),
                    h('div', {}, [h('div', { class: 'lab' }, [h('b', { text: 'B' }), t('Channel B')]), colorRow('secondary', it.secondary)]),
                ]));
            }
            var modeChips = h('div', { class: 'chips', style: { 'margin-top': '1rem' } }, S.modes.filter(function (m) { return p.cap.modes.indexOf(m.value) >= 0; }).map(function (m) {
                return h('button', { class: 'chip' + (it.mode === m.value ? ' active' : ''), 'data-mode': m.value, onclick: function () { upd({ mode: m.value }, false); } }, [h('span', { class: 'led' }), h('span', { text: t(m.label) })]);
            }));
            kids.push(h('div', { class: 'lab', style: { 'margin-top': '1rem', 'font-size': '1rem', 'font-weight': '700', color: 'var(--text-3)' }, text: t('Own pattern (used when a stage asks for something this piece cannot do)') }));
            kids.push(modeChips);
            var sliders = h('div', { style: { 'margin-top': '1.1rem' } });
            if (p.cap.modes.length > 2 || p.cap.profile === 'rotating') {
                sliders.appendChild(insp.fields.speed = sliderField(p.cap.profile === 'rotating' ? t('Rotation speed') : t('Pattern speed'), it.speed, 0.25, 3, 0.05, function (v) { return v.toFixed(2) + 'x'; }, function (v, live) { upd({ speed: v }, live); }));
            }
            sliders.appendChild(insp.fields.intensity = sliderField(t('Light intensity'), it.intensity, 0.1, 10, 0.1, function (v) { return v.toFixed(1); }, function (v, live) { upd({ intensity: v }, live); }));
            var rmin = p.cap.work ? 5 : 0.5, rmax = p.cap.work ? 120 : 25;
            sliders.appendChild(insp.fields.range = sliderField(t('Projection range'), it.range, rmin, rmax, 0.5, function (v) { return v.toFixed(1) + ' m'; }, function (v, live) { upd({ range: v }, live); }));
            if (p.cap.work) sliders.appendChild(insp.fields.cone = sliderField(t('Beam width'), it.cone, 5, 60, 1, function (v) { return v.toFixed(0) + '°'; }, function (v, live) { upd({ cone: v }, live); }));
            kids.push(sliders);
            box.appendChild(section(t('Lights'), 'bulb', kids, 2));
        }

        // Mechanism
        if (p.cap.hasMotion) {
            var mk = [];
            var mo = it.motion || {};
            if (p.cap.motion.rotate) mk.push(switchRow(t('Rotation running'), t('Rotor, drum or reel turns while the piece is on'), mo.enabled !== false, function (on) { upd({ motion: { enabled: on } }, false); }));
            if (p.cap.motion.hinge) mk.push(insp.fields.open = sliderField(t('Open / tilt'), Math.round((mo.open || 0) * 100), 0, 100, 1, function (v) { return v.toFixed(0) + '%'; }, function (v, live) { upd({ motion: { open: v / 100 } }, live); }));
            if (p.cap.motion.aim) {
                mk.push(insp.fields.yaw = sliderField(t('Horizontal aim'), mo.yaw || 0, -100, 100, 1, function (v) { return v.toFixed(0) + '°'; }, function (v, live) { upd({ motion: { yaw: v } }, live); }));
                mk.push(insp.fields.pitch = sliderField(t('Vertical aim'), mo.pitch || 0, -45, 60, 1, function (v) { return v.toFixed(0) + '°'; }, function (v, live) { upd({ motion: { pitch: v } }, live); }));
                mk.push(switchRow(t('Automatic sweep'), t('The head scans from side to side'), mo.scan === true, function (on) { upd({ motion: { scan: on } }, false); }));
            }
            box.appendChild(section(t('Mechanism'), 'gear', mk, 3));
        }

        // Message board
        if (p.cap.screen) {
            var b = it.board || { enabled: true, line1: 'EMERGENCY', line2: 'KEEP BACK', color: 'amber', mode: 'fixed', speed: 1 };
            var preview = h('div', { class: 'board-preview ' + b.color + (b.mode === 'flash' ? ' flash' : '') + (b.enabled ? '' : ' off') }, [h('div', { text: b.line1 || ' ' }), h('div', { text: b.line2 || ' ' })]);
            var l1 = h('input', { type: 'text', maxlength: 24, value: b.line1 || '', class: b.color, spellcheck: 'false' });
            var l2 = h('input', { type: 'text', maxlength: 24, value: b.line2 || '', class: b.color, spellcheck: 'false' });
            var bind = function (input, key, previewLine) {
                input.addEventListener('input', function () { previewLine.textContent = input.value.toUpperCase() || ' '; });
                input.addEventListener('change', function () { var patch = { board: {} }; patch.board[key] = input.value; upd(patch, false); });
                input.addEventListener('keydown', function (e) { if (e.key === 'Enter') input.blur(); });
            };
            bind(l1, 'line1', preview.children[0]); bind(l2, 'line2', preview.children[1]);
            var colorChips = h('div', { class: 'chips' }, [['amber', 'Amber'], ['white', 'White'], ['red', 'Red']].map(function (c) {
                return h('button', { class: 'chip sm' + (b.color === c[0] ? ' active' : ''), onclick: function () { upd({ board: { color: c[0] } }, false); } }, [h('span', { class: 'led', style: { background: c[0] === 'amber' ? '#FFB020' : c[0] === 'white' ? '#F0F6FF' : '#FF5A50' } }), h('span', { text: t(c[1]) })]);
            }));
            var modeChips2 = h('div', { class: 'chips', style: { 'margin-top': '.6rem' } }, [['fixed', 'Fixed'], ['flash', 'Flashing'], ['scroll', 'Scrolling']].map(function (c) {
                return h('button', { class: 'chip sm' + (b.mode === c[0] ? ' active' : ''), onclick: function () { upd({ board: { mode: c[0] } }, false); } }, [h('span', { text: t(c[1]) })]);
            }));
            var bk = [
                switchRow(t('Board on'), null, b.enabled !== false, function (on) { upd({ board: { enabled: on } }, false); }),
                preview,
                h('div', { class: 'text' }, [h('label', {}, [h('span', { text: t('Line 1') }), h('span', { class: 'mono', text: '24' })]), l1]),
                h('div', { class: 'text' }, [h('label', {}, [h('span', { text: t('Line 2') }), h('span', { class: 'mono', text: '24' })]), l2]),
                colorChips, modeChips2,
                insp.fields.bspeed = sliderField(t('Board speed'), b.speed || 1, 0.25, 3, 0.05, function (v) { return v.toFixed(2) + 'x'; }, function (v, live) { upd({ board: { speed: v } }, live); }),
            ];
            box.appendChild(section(t('Message board'), 'board', bk, 4));
        }
    }

    function patchInspector(it, p) {
        var f = insp.fields;
        var active = document.activeElement;
        var setNum = function (fields, values, decimals) {
            if (!fields) return;
            fields.forEach(function (w, a) { if (w._input !== active) w._input.value = fmt(values[a], decimals); });
        };
        setNum(f.pos, it.pos, 3); setNum(f.rot, it.rot, 1);
        var setSlider = function (w, v) { if (!w || w._input === active) return; w._input.value = v; w._paint(); w._val.textContent = w._format(v); };
        setSlider(f.speed, it.speed); setSlider(f.intensity, it.intensity); setSlider(f.range, it.range); setSlider(f.cone, it.cone);
        if (it.motion) { setSlider(f.open, Math.round((it.motion.open || 0) * 100)); setSlider(f.yaw, it.motion.yaw || 0); setSlider(f.pitch, it.motion.pitch || 0); }
        $$('.sw-btn', $('#inspector')).forEach(function (b) {
            var channel = b.parentNode.parentNode.querySelector('.lab b');
            var isB = channel && channel.textContent === 'B';
            b.classList.toggle('active', b.dataset.color === (isB ? it.secondary : it.primary));
        });
        $$('.chip[data-mode]', $('#inspector')).forEach(function (c) { c.classList.toggle('active', c.dataset.mode === it.mode); });
        if (it.board) {
            var pv = $('.board-preview', $('#inspector'));
            if (pv) {
                pv.className = 'board-preview ' + it.board.color + (it.board.mode === 'flash' ? ' flash' : '') + (it.board.enabled ? '' : ' off');
                if (active.tagName !== 'INPUT' || active.type !== 'text') { pv.children[0].textContent = it.board.line1 || ' '; pv.children[1].textContent = it.board.line2 || ' '; }
            }
            $$('.text input', $('#inspector')).forEach(function (i) { i.className = it.board.color; });
        }
    }

    /* ── Sticker inspector ───────────────────────────────────── */
    function sendDecalUpdate(index, patch, live) {
        if (live) {
            if (liveTimer) clearTimeout(liveTimer);
            liveTimer = setTimeout(function () { liveTimer = null; post('ec:decal:update', { index: index, patch: patch, live: true }); }, 24);
        } else {
            if (liveTimer) { clearTimeout(liveTimer); liveTimer = null; }
            post('ec:decal:update', { index: index, patch: patch, live: false });
        }
    }

    // what needs a rebuild of the inspector (chips, switches, text); the rest is patched in place
    function decalSnap(d) {
        return JSON.stringify([d.kind, d.text, d.font, d.color, d.color2, d.italic, d.weight, d.emblem, d.pattern, d.rows, d.url, d.reflective, d.conform]);
    }
    // what the texture looks like: the head preview is redrawn when it changes
    function decalLook(d) {
        return [d.kind, d.text, d.font, d.color, d.color2, d.stroke, d.spacing, d.italic, d.weight, d.emblem, d.pattern, d.rows, d.url, d.opacity, decalAspect(d).toFixed(2)].join('|');
    }

    function renderDecalInspector(force) {
        var index = S.selDecal;
        var d = index ? S.decals[index - 1] : null;
        if (!d) { insp = { index: null, fields: {} }; renderInspectorEmpty(); return; }
        var host = $('#inspector');
        if (!force && insp.decal === index && insp.kind === d.kind) {
            var act = document.activeElement;
            var editing = act && act.tagName === 'INPUT' && host.contains(act);
            var snap = decalSnap(d);
            if (snap === insp.snap || editing) { insp.snap = snap; patchDecalInspector(d); return; }
            var keepScroll = host.scrollTop;
            renderDecalBody(index, d, true);
            host.scrollTop = keepScroll;
            return;
        }
        renderDecalBody(index, d, false);
    }

    function decalHeadPreview(d) {
        var R = remPx();
        return livPreview(d, R * 6.6, R * 6.6, decalAspect(d));
    }

    function renderDecalBody(index, d, quiet) {
        insp = { index: null, decal: index, kind: d.kind, fields: {}, snap: decalSnap(d), look: decalLook(d) };
        var box = clear($('#inspector'));
        box.classList.toggle('quiet', !!quiet);
        var upd = function (patch, live) { sendDecalUpdate(index, patch, live); };
        // every change reads the LIVE sticker: the gizmo and undo move it after this was built
        var current = function () { var x = S.decals[index - 1]; return (x && x.kind === d.kind) ? x : d; };
        var sub = { text: t('Text sticker'), emblem: t('Emblem sticker'), pattern: t('Pattern sticker'), image: t('Image sticker') }[d.kind];
        var desc = d.kind === 'image' ? t('Your own image, drawn on the body.') : t('Drawn on the body and bent to its shape. Every player sees it.');

        var imgBox = h('div', { class: 'insp-img decal' }, [decalHeadPreview(d)]);
        insp.fields.preview = imgBox;
        box.appendChild(h('div', { class: 'insp-head' }, [
            imgBox,
            h('div', { class: 'insp-title' }, [h('div', { class: 'insp-name', text: decalLabel(d) }), h('div', { class: 'insp-type', text: sub }), h('div', { class: 'insp-desc', text: desc })]),
        ]));
        box.appendChild(h('div', { class: 'insp-actions' }, [
            h('button', { class: 'tool', 'data-tip': t('Frame the camera on it (F)'), onclick: function () { post('ec:decal:focus', { index: index }); } }, [icon('focus'), h('span', { text: t('Focus') })]),
            h('button', { class: 'tool', 'data-tip': t('Copy next to it (Ctrl+D)'), onclick: function () { post('ec:decal:duplicate', { index: index }); } }, [icon('copy'), h('span', { text: t('Duplicate') })]),
            h('button', { class: 'tool', 'data-tip': t('Copy to the other side (Ctrl+M)'), onclick: function () { post('ec:decal:mirror', { index: index }); } }, [icon('mirror'), h('span', { text: t('Mirror') })]),
            h('button', { class: 'tool danger', 'data-tip': t('Remove (Del)'), onclick: function () { post('ec:decal:remove', { index: index }); } }, [icon('trash'), h('span', { text: t('Remove') })]),
        ]));

        var n = 0;
        // ── content, per kind
        if (d.kind === 'text') {
            var txt = h('input', { type: 'text', class: 'liv-input', maxlength: 32, value: d.text, spellcheck: 'false' });
            txt.addEventListener('input', function () {
                var probe = Object.assign({}, current(), { text: txt.value || ' ' });
                clear(imgBox).appendChild(decalHeadPreview(probe));
            });
            txt.addEventListener('change', function () {
                var c = current(), v = txt.value.trim();
                if (!v) { txt.value = c.text; clear(imgBox).appendChild(decalHeadPreview(c)); return; }
                if (v === c.text) return;
                // keep the letter height: the sticker grows or shrinks with the text
                var w = clamp(c.w * textAspect(v) / textAspect(c.text), 0.05, 4);
                upd({ text: v, w: Number(w.toFixed(3)) }, false);
            });
            txt.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === 'Escape') txt.blur(); e.stopPropagation(); });
            var fonts = h('div', { class: 'chips font-chips' }, Object.keys(ApexLivery.FONTS).map(function (id) {
                var f = ApexLivery.FONTS[id];
                return h('button', { class: 'chip sm' + (d.font === id ? ' active' : ''), style: { 'font-family': f.family, 'font-stretch': f.stretch, 'font-weight': String(f.weight || 800) }, onclick: function () { upd({ font: id }, false); } }, [h('span', { text: f.label })]);
            }));
            var weight = h('div', { class: 'chips' }, [[900, 'Black'], [700, 'Bold']].map(function (wv) {
                return h('button', { class: 'chip sm' + (d.weight === wv[0] ? ' active' : ''), onclick: function () { upd({ weight: wv[0] }, false); } }, [h('span', { text: t(wv[1]) })]);
            }));
            box.appendChild(section(t('Text'), 'text', [
                txt,
                h('div', { class: 'liv-lab', text: t('Font') }), fonts,
                h('div', { class: 'liv-lab', text: t('Weight') }), weight,
                h('div', { style: { height: '.8rem' } }),
                switchRow(t('Italic'), null, d.italic === true, function (on) { upd({ italic: on }, false); }),
                insp.fields.spacing = sliderField(t('Letter spacing'), d.spacing || 0, -0.05, 0.4, 0.005, function (v) { return v.toFixed(2) + ' em'; }, function (v, live) { upd({ spacing: v }, live); }),
                insp.fields.stroke = sliderField(t('Outline'), d.stroke || 0, 0, 0.25, 0.005, function (v) { return v <= 0 ? t('None') : (v * 100).toFixed(1) + '%'; }, function (v, live) { upd({ stroke: v }, live); }),
            ], n++));
            box.appendChild(section(t('Colours'), 'brush', [
                h('div', { class: 'liv-lab', text: t('Fill') }), colorRow(d.color, function (c) { upd({ color: c }, false); }),
                h('div', { class: 'liv-lab', text: t('Outline') }), colorRow(d.color2, function (c) { upd({ color2: c }, false); }),
            ], n++));
        } else if (d.kind === 'emblem') {
            var R = remPx();
            var emb = h('div', { class: 'emb-pick' }, Object.keys(ApexLivery.EMBLEMS).map(function (id) {
                return h('button', { class: 'emb-mini' + (d.emblem === id ? ' active' : ''), title: t(ApexLivery.EMBLEMS[id].label), onclick: function () { upd({ emblem: id }, false); } },
                    [livPreview({ kind: 'emblem', emblem: id, color: d.color, color2: d.color2 }, R * 3.6, R * 3.6, 1)]);
            }));
            var et = h('input', { type: 'text', class: 'liv-input', maxlength: 6, value: d.text || '', spellcheck: 'false', placeholder: t('Optional, up to 6 characters') });
            et.addEventListener('change', function () { upd({ text: et.value.trim() }, false); });
            et.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === 'Escape') et.blur(); e.stopPropagation(); });
            box.appendChild(section(t('Emblem'), 'emblem', [
                emb,
                h('div', { class: 'liv-lab', text: t('Text in the centre') }), et,
            ], n++));
            box.appendChild(section(t('Colours'), 'brush', [
                h('div', { class: 'liv-lab', text: t('Main') }), colorRow(d.color, function (c) { upd({ color: c }, false); }),
                h('div', { class: 'liv-lab', text: t('Detail') }), colorRow(d.color2, function (c) { upd({ color2: c }, false); }),
            ], n++));
        } else if (d.kind === 'pattern') {
            var pats = h('div', { class: 'chips' }, Object.keys(ApexLivery.PATTERNS).map(function (id) {
                return h('button', { class: 'chip sm' + (d.pattern === id ? ' active' : ''), onclick: function () { upd({ pattern: id }, false); } }, [h('span', { text: t(ApexLivery.PATTERNS[id].label) })]);
            }));
            var kids = [pats];
            if (d.pattern === 'battenburg' || d.pattern === 'sillitoe') {
                kids.push(h('div', { class: 'liv-lab', text: t('Rows of squares') }));
                kids.push(h('div', { class: 'chips' }, [1, 2, 3].map(function (r) {
                    return h('button', { class: 'chip sm' + (d.rows === r ? ' active' : ''), onclick: function () { upd({ rows: r }, false); } }, [h('span', { class: 'mono', text: String(r) })]);
                })));
            }
            box.appendChild(section(t('Pattern'), 'pattern', kids, n++));
            box.appendChild(section(t('Colours'), 'brush', [
                h('div', { class: 'liv-lab', text: t('Colour A') }), colorRow(d.color, function (c) { upd({ color: c }, false); }),
                h('div', { class: 'liv-lab', text: t('Colour B') }), colorRow(d.color2, function (c) { upd({ color2: c }, false); }),
            ], n++));
        } else if (d.kind === 'image') {
            var upId = ApexLivery.uploadId(d.url);
            var busyHere = !!(uploading && uploading.index === index);
            var replace = fileInput(function (f) { uploadImage(f, index); });
            var ui = h('input', { type: 'text', class: 'liv-input mono', value: upId ? '' : (d.url || ''), spellcheck: 'false', placeholder: 'https://i.imgur.com/example.png' });
            // what the field shows for the current image: an uploaded one has no link
            var shownUrl = function () { var cu = current().url; return ApexLivery.uploadId(cu) ? '' : cu; };
            ui.addEventListener('change', function () {
                var u = ui.value.trim();
                if (u === current().url || (!u && upId)) { ui.value = shownUrl(); return; }
                var problem = imageUrlProblem(u);
                if (problem) { ui.value = shownUrl(); toast(problem, 'warning'); return; }
                var img = new Image();
                img.referrerPolicy = 'no-referrer';
                img.onload = function () {
                    var c = current(), aspect = img.naturalWidth / Math.max(1, img.naturalHeight);
                    upd({ url: u, h: Number(clamp(c.w / aspect, 0.02, 2).toFixed(3)) }, false);
                };
                img.onerror = function () { ui.value = shownUrl(); toast(t('That link is not an image the game can load'), 'error'); };
                img.src = u;
            });
            ui.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === 'Escape') ui.blur(); e.stopPropagation(); });
            box.appendChild(section(t('Image'), 'image', [
                upId ? h('div', { class: 'up-chip' }, [icon('image'), h('span', { text: t('Uploaded image') }), h('span', { class: 'mono', text: upId })]) : null,
                h('button', { class: 'btn-ghost restick', onclick: function () { if (!uploading) replace.click(); } }, [
                    busyHere ? h('span', { class: 'spin' }) : icon('upload'),
                    h('span', { text: busyHere ? t('Uploading') : (upId ? t('Replace with another image') : t('Upload an image instead')) }),
                ]),
                replace,
                h('div', { class: 'liv-lab', text: upId ? t('Or use a link') : t('Link') }), ui,
                h('div', { class: 'liv-note', text: upId ? t('Uploaded images are kept on the server and sent to every player who sees the sticker.') : t('Transparent PNGs keep their shape. The image is loaded by every player from this link.') }),
            ], n++));
        }

        // ── size and surface
        var ratio = decalAspect(d);
        // With the lock on, the proportion is the one the sticker had when the
        // lock was set: never read back from a value that was just clamped, and
        // the dragged side stops where the other one would leave its range.
        var lockRatio = ratio;
        var setW = function (v, live) {
            var patch;
            if (keepAspect) {
                v = clamp(v, Math.max(0.05, 0.02 * lockRatio), Math.min(4, 2 * lockRatio));
                patch = { w: Number(v.toFixed(3)), h: Number((v / lockRatio).toFixed(3)) };
            } else {
                patch = { w: Number(clamp(v, 0.05, 4).toFixed(3)) };
            }
            upd(patch, live);
            mirrorSize(patch);
        };
        var setH = function (v, live) {
            var patch;
            if (keepAspect) {
                v = clamp(v, Math.max(0.02, 0.05 / lockRatio), Math.min(2, 4 / lockRatio));
                patch = { h: Number(v.toFixed(3)), w: Number((v * lockRatio).toFixed(3)) };
            } else {
                patch = { h: Number(clamp(v, 0.02, 2).toFixed(3)) };
            }
            upd(patch, live);
            mirrorSize(patch);
        };
        // keep the other controls in step while one of them is being dragged
        var mirrorSize = function (patch) {
            var f = insp.fields, act = document.activeElement;
            if (patch.w !== undefined) {
                if (f.w && f.w._input !== act) f.w._input.value = fmt(patch.w, 2);
                if (f.wbar && f.wbar._input !== act) { f.wbar._input.value = patch.w; f.wbar._paint(); f.wbar._val.textContent = f.wbar._format(patch.w); }
            }
            if (patch.h !== undefined) {
                if (f.h && f.h._input !== act) f.h._input.value = fmt(patch.h, 2);
                if (f.hbar && f.hbar._input !== act) { f.hbar._input.value = patch.h; f.hbar._paint(); f.hbar._val.textContent = f.hbar._format(patch.h); }
            }
        };
        var wField = numField('', t('Width'), d.w, 0.01, 2, setW, 'm');
        var hField = numField('', t('Height'), d.h, 0.01, 2, setH, 'm');
        insp.fields.w = wField; insp.fields.h = hField;
        insp.fields.wbar = sliderField(t('Width'), d.w, 0.05, 4, 0.01, function (v) { return v.toFixed(2) + ' m'; }, setW);
        insp.fields.hbar = sliderField(t('Height'), d.h, 0.02, 2, 0.01, function (v) { return v.toFixed(2) + ' m'; }, setH);
        var lock = h('button', { class: 'tool icon sm lock' + (keepAspect ? ' active' : ''), 'data-tip': t('Keep proportions'), onclick: function () {
            keepAspect = !keepAspect;
            // locking takes the proportion the sticker has now
            if (keepAspect) lockRatio = decalAspect(current());
            lock.classList.toggle('active', keepAspect);
        } }, [icon('link')]);
        var sizeSec = section(t('Size'), 'scale', [
            h('div', { class: 'fields size' }, [wField, hField, lock]),
            h('div', { style: { height: '1rem' } }),
            insp.fields.wbar,
            insp.fields.hbar,
            insp.fields.opacity = sliderField(t('Opacity'), Math.round((d.opacity == null ? 1 : d.opacity) * 100), 20, 100, 1, function (v) { return v.toFixed(0) + '%'; }, function (v, live) { upd({ opacity: v / 100 }, live); }),
            switchRow(t('Bend to the body'), t('Follows the curves of the panels'), d.conform !== false, function (on) { upd({ conform: on }, false); }),
            switchRow(t('Reflective'), t('Stays bright at night, like real reflective vinyl'), d.reflective === true, function (on) { upd({ reflective: on }, false); }),
        ], n++, ratio.toFixed(2) + ' : 1');
        insp.fields.ratio = sizeSec.querySelector('.sec-val');
        box.appendChild(sizeSec);

        // ── position and rotation
        var posFields = ['x', 'y', 'z'].map(function (axis, a) {
            return numField(axis, axis.toUpperCase(), d.pos[a], 0.005, 3, function (v, live) {
                var c = current(); var np = [c.pos[0], c.pos[1], c.pos[2]]; np[a] = v; c.pos = np; upd({ pos: np }, live);
            }, 'm');
        });
        var rotFields = ['x', 'y', 'z'].map(function (axis, a) {
            return numField(axis, axis.toUpperCase(), d.rot[a], 1, 1, function (v, live) {
                var c = current(); var nr = [c.rot[0], c.rot[1], c.rot[2]]; nr[a] = v; c.rot = nr; upd({ rot: nr }, live);
            }, '°');
        });
        insp.fields.pos = posFields; insp.fields.rot = rotFields;
        // depth: how far the sticker sits out of the panel (negative = into it).
        // The gizmo moves it too; nothing pulls it back on its own.
        insp.fields.lift = sliderField(t('Depth'), Math.round((d.lift || 0) * 1000), -30, 250, 1, function (v) { return (v > 0 ? '+' : '') + v.toFixed(0) + ' mm'; }, function (v, live) { upd({ lift: v / 1000 }, live); });
        box.appendChild(section(t('Position'), 'move', [
            h('div', { class: 'fields' }, posFields),
            h('div', { style: { height: '1rem' } }),
            insp.fields.lift,
            h('div', { class: 'layer-row' }, [
                h('button', { class: 'tool', 'data-tip': t('Above the stickers it overlaps'), onclick: function () { post('ec:decal:layer', { index: index, dir: 1 }); } }, [icon('layers-up'), h('span', { text: t('Bring to front') })]),
                h('button', { class: 'tool', 'data-tip': t('Under the stickers it overlaps'), onclick: function () { post('ec:decal:layer', { index: index, dir: -1 }); } }, [icon('layers-down'), h('span', { text: t('Send to back') })]),
            ]),
            h('button', { class: 'btn-ghost restick', onclick: function () { post('ec:decal:restick', { index: index }); } }, [icon('magnet'), h('span', { text: t('Stick to the body again') })]),
        ], n++, t('drag the labels')));
        box.appendChild(section(t('Rotation'), 'rotate', [h('div', { class: 'fields' }, rotFields)], n++));
    }

    function patchDecalInspector(d) {
        var f = insp.fields;
        var active = document.activeElement;
        var setNum = function (fields, values, decimals) {
            if (!fields) return;
            fields.forEach(function (w, a) { if (w._input !== active) w._input.value = fmt(values[a], decimals); });
        };
        setNum(f.pos, d.pos, 3); setNum(f.rot, d.rot, 1);
        setNum(f.w ? [f.w] : null, [d.w], 2); setNum(f.h ? [f.h] : null, [d.h], 2);
        var setSlider = function (w, v) { if (!w || w._input === active) return; w._input.value = v; w._paint(); w._val.textContent = w._format(v); };
        setSlider(f.spacing, d.spacing || 0); setSlider(f.stroke, d.stroke || 0);
        setSlider(f.opacity, Math.round((d.opacity == null ? 1 : d.opacity) * 100)); setSlider(f.lift, Math.round((d.lift || 0) * 1000));
        setSlider(f.wbar, d.w); setSlider(f.hbar, d.h);
        if (f.ratio) f.ratio.textContent = decalAspect(d).toFixed(2) + ' : 1';
        var look = decalLook(d);
        if (look !== insp.look && f.preview) { insp.look = look; clear(f.preview).appendChild(decalHeadPreview(d)); }
        var name = $('.insp-name', $('#inspector'));
        if (name) name.textContent = decalLabel(d);
    }

    /* ── Top bar, dock ───────────────────────────────────────── */
    function renderTopbar() {
        $$('#gizmo-mode .seg-btn').forEach(function (b) { b.classList.toggle('active', b.dataset.mode === S.gizmo.mode); });
        $('#gizmo-space').classList.toggle('active', S.gizmo.space === 'local');
        $('#gizmo-space-label').textContent = S.gizmo.space === 'local' ? t('Piece axes') : t('Vehicle axes');
        $('#gizmo-snap').classList.toggle('active', !!S.gizmo.snap);
        $('#status').classList.toggle('dirty', !!S.dirty);
        $('#status-text').textContent = S.dirty ? t('Unsaved') : t('Saved');
        $('#undo').disabled = !S.canUndo; $('#redo').disabled = !S.canRedo;
        $('#veh-name').textContent = S.vehicle.label || S.vehicle.model || '';
        $('#veh-plate').textContent = S.vehicle.plate || '';
        // where it goes is chosen when saving, so a build can also be saved again
        // to the other place without a change
        $('#save').disabled = !(S.dirty || S.items.length > 0 || S.decals.length > 0);
    }

    function renderDock() {
        var chips = clear($('#preview-chips'));
        var mk = function (label, value, n, title) {
            return h('button', { class: 'chip sm' + (S.preview === value ? ' active' : ''), title: title || null, onclick: function () { S.preview = value; post('ec:preview', { stage: value }); renderDock(); } }, [n !== undefined ? h('span', { class: 'led' }) : null, h('span', { text: label })]);
        };
        chips.appendChild(mk(t('Off'), 0));
        // stage numbers stay short; the active one carries its name
        S.stages.forEach(function (st) { chips.appendChild(mk(S.preview === st.index ? st.index + '  ' + t(st.label) : String(st.index), st.index, st.index, t(st.label))); });
        chips.appendChild(mk(t('Own patterns'), -1));
        var sirens = clear($('#siren-chips'));
        var mks = function (label, value) {
            return h('button', { class: 'chip sm' + (S.siren === value ? ' active' : ''), onclick: function () { S.siren = value; post('ec:siren', { index: value }); renderDock(); } }, [h('span', { text: label })]);
        };
        sirens.appendChild(mks(t('Off'), 0));
        S.sirens.forEach(function (sn) { sirens.appendChild(mks(t(sn.label), sn.index)); });
        var keys = clear($('#softkeys'));
        [['LMB', 'Orbit'], ['RMB', 'Pan'], ['Wheel', 'Zoom'], ['W', 'Move'], ['E', 'Rotate'], ['← ↑ ↓ →', 'Fine move'], [', .', 'Turn'], ['F', 'Focus'], ['Del', 'Remove'], ['Ctrl+Z', 'Undo'], ['Esc', 'Close']].forEach(function (k) {
            keys.appendChild(h('span', {}, [h('kbd', { text: k[0] }), t(k[1])]));
        });
    }

    /* ── Kits ────────────────────────────────────────────────── */
    var adaptKits = true;
    function openKits() {
        openModal(function () {
            var list = h('div', { class: 'kit-list' });
            var renderList = function () {
                clear(list);
                if (!S.kits.length) list.appendChild(h('div', { class: 'empty' }, [h('div', { class: 'empty-tile' }, [icon('kits')]), t('No kits yet. Save the current build as one below.')]));
                S.kits.forEach(function (k) {
                    var previews = (k.items || []).slice(0, 6).map(function (ki) { var p = spec(ki.asset); return p ? h('img', { src: p.image, alt: '', title: p.name }) : null; });
                    var meta = [h('span', { text: tf('%s pieces', (k.items || []).length) })];
                    if (k.decals && k.decals.length) meta.push(h('span', { text: tf('%s stickers', k.decals.length) }));
                    if (k.builtin) meta.push(h('span', { text: t('Adapts to any vehicle') }));
                    else if (k.model) meta.push(h('span', { text: tf('Made on %s', k.model) }));
                    var actions = [h('button', { class: 'btn-soft', onclick: function () { applyKit(k); } }, [icon('check'), h('span', { text: t('Apply') })])];
                    if (!k.builtin) actions.push(h('button', { class: 'tool icon danger', 'data-tip': t('Delete kit'), onclick: function () {
                        confirmModal({ title: tf('Delete "%s"?', k.name), sub: t('The kit is removed for everyone on this server.'), actions: [{ id: 'cancel', label: t('Cancel'), key: 'ESC' }, { id: 'ok', label: t('Delete'), kind: 'btn-danger', key: 'ENTER' }], defaultId: 'ok', escapeId: 'cancel' }).then(function (r) { if (r === 'ok') { post('ec:kit:delete', { id: k.id }); openKits(); } });
                    } }, [icon('trash')]));
                    list.appendChild(h('div', { class: 'kit' }, [
                        h('div', { class: 'kit-ic' }, [icon('kits')]),
                        h('div', { class: 'kit-body' }, [
                            h('div', { class: 'kit-name' }, [k.name, h('span', { class: 'badge' + (k.builtin ? '' : ' neutral'), text: k.builtin ? t('Built-in') : t('Saved') })]),
                            h('div', { class: 'kit-meta' }, meta),
                            h('div', { class: 'kit-preview' }, previews),
                        ]),
                        h('div', { class: 'kit-actions' }, actions),
                    ]));
                });
            };
            renderList();
            var nameInput = h('input', { type: 'text', maxlength: 40, placeholder: t('Name for the current build'), spellcheck: 'false' });
            var saveBtn = h('button', { class: 'btn-soft', onclick: function () {
                var name = nameInput.value.trim();
                if (!name) { nameInput.focus(); return; }
                if (!S.items.length && !S.decals.length) { toast(t('There is nothing to save as a kit'), 'error'); return; }
                post('ec:kit:save', { name: name }); nameInput.value = '';
            } }, [icon('save'), h('span', { text: t('Save as kit') })]);
            nameInput.addEventListener('keydown', function (e) {
                if (e.key === 'Escape') return;   // let the modal handler close it
                if (e.key === 'Enter') saveBtn.click();
                e.stopPropagation();
            });
            var adaptSw = h('button', { class: 'switch' + (adaptKits ? ' on' : '') });
            adaptSw.addEventListener('click', function () { adaptKits = !adaptKits; adaptSw.classList.toggle('on', adaptKits); });
            var m = h('div', { class: 'modal' }, [
                h('div', { class: 'modal-head' }, [
                    h('div', {}, [h('div', { class: 'modal-title', text: t('Kits') }), h('div', { class: 'modal-sub', text: t('Complete sets to start from. Applying a kit replaces the pieces on the vehicle.') })]),
                    h('button', { class: 'tool icon', onclick: closeModal }, [icon('close')]),
                ]),
                h('div', { class: 'modal-body' }, [list, h('div', { class: 'kit-save' }, [nameInput, saveBtn])]),
                h('div', { class: 'modal-foot' }, [
                    h('div', { class: 'left' }, [adaptSw, h('span', { style: { 'font-size': '1.1rem', color: 'var(--text-2)' }, text: t('Scale saved positions to this vehicle') })]),
                    h('button', { class: 'btn-ghost', onclick: closeModal }, [h('span', { text: t('Close') }), h('kbd', { text: 'ESC' })]),
                ]),
            ]);
            m._escape = 'close';
            m._kits = renderList;
            return m;
        });
    }
    function applyKit(k) {
        var go = function () { post('ec:kit:apply', { id: k.id, adapt: adaptKits }); closeModal(); };
        if (S.items.length || S.decals.length) {
            confirmModal({ title: tf('Apply "%s"?', k.name), sub: t('The pieces currently on the vehicle are replaced. You can undo this.'), actions: [{ id: 'cancel', label: t('Cancel'), key: 'ESC' }, { id: 'ok', label: t('Apply kit'), kind: 'btn-primary', key: 'ENTER' }], defaultId: 'ok', escapeId: 'cancel' }).then(function (r) { if (r === 'ok') go(); else openKits(); });
        } else go();
    }

    /* ── Language popover ────────────────────────────────────── */
    var LANG_NAMES = { en: 'English', pt: 'Português', 'pt-br': 'Português (Brasil)', es: 'Español', fr: 'Français', de: 'Deutsch', it: 'Italiano', pl: 'Polski', ro: 'Română', tr: 'Türkçe' };
    function toggleLang() {
        var pop = $('#lang-pop');
        if (!pop.hidden) { pop.hidden = true; return; }
        clear(pop);
        var current = S.locale.own ? S.locale.code : 'auto';
        var row = function (code, label, sub) {
            return h('button', { class: 'pop-item' + (current === code ? ' active' : ''), onclick: function () { post('ec:lang', { code: code }); pop.hidden = true; } }, [h('span', { text: label }), h('span', { class: 'mono', text: sub })]);
        };
        pop.appendChild(row('auto', tf('Automatic (%s)', LANG_NAMES[S.locale.serverDefault] || S.locale.serverDefault), 'AUTO'));
        (S.locale.list || ['en']).forEach(function (code) { pop.appendChild(row(code, LANG_NAMES[code] || code, code.toUpperCase())); });
        // hang the list right under the globe button
        var bar = $('#topbar').getBoundingClientRect(), btn = $('#lang-btn').getBoundingClientRect();
        pop.style.right = Math.max(0, bar.right - btn.right - 1) + 'px';
        pop.hidden = false;
    }

    /* ── Viewport pointer ────────────────────────────────────── */
    function setupViewport() {
        var vp = $('#viewport');
        var down = null, acc = { dx: 0, dy: 0 }, raf = null, last = { x: 0.5, y: 0.5 };
        var norm = function (e) { return { x: e.clientX / window.innerWidth, y: e.clientY / window.innerHeight }; };
        var flush = function () {
            raf = null;
            post('ec:pointer', { t: 'move', x: last.x, y: last.y, dx: acc.dx, dy: acc.dy });
            acc.dx = 0; acc.dy = 0;
        };
        vp.addEventListener('contextmenu', function (e) { e.preventDefault(); });
        vp.addEventListener('mousedown', function (e) {
            e.preventDefault();
            var p = norm(e);
            down = e.button; last = p;
            post('ec:pointer', { t: 'down', b: e.button, x: p.x, y: p.y });
            vp.classList.toggle('orbit', e.button === 0);
            vp.classList.toggle('pan', e.button !== 0);
            if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
            var move = function (ev) {
                var q = norm(ev);
                acc.dx += q.x - last.x; acc.dy += q.y - last.y; last = q;
                if (!raf) raf = requestAnimationFrame(flush);
            };
            var up = function (ev) {
                document.removeEventListener('mousemove', move); document.removeEventListener('mouseup', up);
                if (raf) { cancelAnimationFrame(raf); flush(); }
                var q = norm(ev);
                post('ec:pointer', { t: 'up', b: ev.button, x: q.x, y: q.y });
                down = null; vp.classList.remove('orbit', 'pan');
            };
            document.addEventListener('mousemove', move); document.addEventListener('mouseup', up);
        });
        vp.addEventListener('mousemove', function (e) {
            if (down !== null) return;
            var p = norm(e);
            acc.dx += p.x - last.x; acc.dy += p.y - last.y; last = p;
            if (!raf) raf = requestAnimationFrame(flush);
        });
        vp.addEventListener('wheel', function (e) {
            e.preventDefault();
            var p = norm(e);
            post('ec:pointer', { t: 'wheel', d: e.deltaY > 0 ? 1 : -1, x: p.x, y: p.y });
        }, { passive: false });
    }

    /* ── Keyboard ────────────────────────────────────────────── */
    function setupKeys() {
        document.addEventListener('keydown', function (e) {
            if (!S.open) return;
            var tag = (e.target && e.target.tagName) || '';
            // a slider keeps the focus after a drag but is not typing: the editor
            // keys (arrows, W, E, Del) must still reach the editor, not the slider
            var slider = tag === 'INPUT' && e.target.type === 'range';
            if (slider) e.target.blur();
            var typing = (tag === 'INPUT' && !slider) || tag === 'TEXTAREA';
            if (S.modal) {
                var m = S.modal.firstChild;
                if (e.key === 'Escape') { e.preventDefault(); if (m && m._resolve) m._resolve(m._escape || 'cancel'); closeModal(); }
                if (e.key === 'Enter' && !typing && m && m._resolve && m._default) { e.preventDefault(); m._resolve(m._default); closeModal(); }
                return;
            }
            if (typing) { if (e.key === 'Escape') e.target.blur(); return; }
            // Space and Enter would click again the last button clicked
            if ((e.key === ' ' || e.key === 'Enter') && e.target && e.target.tagName === 'BUTTON') { e.preventDefault(); return; }
            var k = e.key.toLowerCase();
            // the selection is a piece or a sticker, never both: route to the right one
            var act = function (piece, decal) {
                if (S.selDecal) post('ec:decal:' + decal, { index: S.selDecal });
                else if (S.selected) post('ec:' + piece, { index: S.selected });
            };
            if (e.key === 'Escape') { e.preventDefault(); if (S.placing) cancelPlacing(); else requestClose(); return; }
            if ((e.ctrlKey || e.metaKey) && k === 'z') { e.preventDefault(); if (e.shiftKey) post('ec:redo'); else post('ec:undo'); return; }
            if ((e.ctrlKey || e.metaKey) && k === 'y') { e.preventDefault(); post('ec:redo'); return; }
            if ((e.ctrlKey || e.metaKey) && k === 's') { e.preventDefault(); save(); return; }
            if ((e.ctrlKey || e.metaKey) && k === 'd') { e.preventDefault(); act('duplicate', 'duplicate'); return; }
            if ((e.ctrlKey || e.metaKey) && k === 'm') { e.preventDefault(); act('mirror', 'mirror'); return; }
            // fine adjustment: arrows move 1 cm, PgUp/PgDn raise (a sticker: depth),
            // comma/period turn 1 degree. Shift x5, Alt x0.1.
            var NUDGE = { ArrowLeft: [-1, 0, 0, 0], ArrowRight: [1, 0, 0, 0], ArrowUp: [0, 1, 0, 0], ArrowDown: [0, -1, 0, 0], PageUp: [0, 0, 1, 0], PageDown: [0, 0, -1, 0], ',': [0, 0, 0, -1], '.': [0, 0, 0, 1] };
            if (NUDGE[e.key] && (S.selected || S.selDecal) && !e.ctrlKey && !e.metaKey) {
                e.preventDefault();
                var mult = e.shiftKey ? 5 : (e.altKey ? 0.1 : 1), nd = NUDGE[e.key];
                post('ec:nudge', { x: nd[0] * 0.01 * mult, y: nd[1] * 0.01 * mult, z: nd[2] * 0.01 * mult, r: nd[3] * mult });
                return;
            }
            if (e.ctrlKey || e.metaKey || e.altKey) return;
            if (k === 'w') setGizmo({ mode: 'move' });
            else if (k === 'e') setGizmo({ mode: 'rotate' });
            else if (k === 'q') setGizmo({ space: S.gizmo.space === 'local' ? 'vehicle' : 'local' });
            else if (k === 's') setGizmo({ snap: !S.gizmo.snap });
            else if (k === 'f') act('focus', 'focus');
            else if (k === 'k') openKits();
            else if (k === 'l') setTab(S.tab === 'livery' ? 'equipment' : 'livery');
            else if (e.key === 'Delete' || e.key === 'Backspace') act('remove', 'remove');
            else if (e.key === 'Home') post('ec:camera', { reset: true });
            else if (k === '/') { e.preventDefault(); setTab('equipment'); $('#search').focus(); }
        });
    }
    function setGizmo(patch) {
        Object.keys(patch).forEach(function (k) { S.gizmo[k] = patch[k]; });
        post('ec:gizmo', patch);
        renderTopbar();
    }

    /** Save: the place is chosen here, this plate or every vehicle of the model.
     *  closeAfter: the editor closes once the save is confirmed. */
    function save(closeAfter) {
        S.closeAfterSave = !!closeAfter;
        var sv = S.save || {};
        var model = S.vehicle.model || S.vehicle.label || '';
        var plate = S.vehicle.plate || '';
        var empty = !S.items.length && !S.decals.length;
        var canPlate = sv.canPlate !== false;
        // Enter picks where the build lives now (this plate for a new one)
        var preferred = !canPlate ? 'model' : (sv.from || 'plate');
        var cancel = function () { closeModal(); S.closeAfterSave = false; };
        var pick = function (scope) { closeModal(); sv.scope = scope; post('ec:save', { scope: scope }); };
        openModal(function () {
            var option = function (scope, iconName, title, desc, stored, disabled, warn) {
                return h('button', { class: 'save-opt' + (scope === preferred ? ' default' : ''), disabled: disabled ? 'disabled' : null, onclick: function () { if (!disabled) pick(scope); } }, [
                    h('span', { class: 'so-ic' }, [icon(iconName)]),
                    h('span', { class: 'so-body' }, [
                        h('span', { class: 'so-title' }, [h('span', { text: title }), stored ? h('span', { class: 'so-stored' }, [h('i'), h('span', { text: t('Saved here') })]) : null]),
                        h('span', { class: 'so-desc', text: desc }),
                        warn ? h('span', { class: 'so-warn' }, [icon('warn'), h('span', { text: warn })]) : null,
                    ]),
                    scope === preferred ? h('kbd', { text: 'ENTER' }) : null,
                ]);
            };
            var plateOpt = option('plate', 'plate', canPlate ? tf('This plate: %s', plate) : t('This plate'),
                !canPlate ? t('This vehicle has no plate')
                    : empty ? t('Removes the build of this plate. The build of its model, if there is one, comes back.')
                    : t('Only this vehicle. It comes back every time a vehicle spawns with this plate.'),
                sv.hasPlate, !canPlate, null);
            var modelOpt = option('model', 'car', tf('Every %s', model),
                empty ? tf('Removes the build of every %s. Vehicles with a build of their own plate keep theirs.', model)
                    : tf('Every %s on the server gets it now, and every one that spawns later comes with it. A vehicle with a build of its own plate keeps it.', model),
                sv.hasModel, false,
                (!empty && sv.hasPlate) ? tf('This vehicle has its own build (plate %s): it is removed so this vehicle follows the model.', plate) : null);
            var m = h('div', { class: 'modal narrow save-modal' }, [
                h('div', { class: 'modal-head' }, [
                    h('div', {}, [h('div', { class: 'modal-title', text: empty ? t('Remove the build') : t('Save the build') }), h('div', { class: 'modal-sub', text: t('Where is it saved?') })]),
                    h('button', { class: 'tool icon', onclick: cancel }, [icon('close')]),
                ]),
                h('div', { class: 'modal-body save-opts' }, [plateOpt, modelOpt]),
                h('div', { class: 'modal-foot' }, [h('button', { class: 'btn-ghost', onclick: cancel }, [h('span', { text: t('Cancel') }), h('kbd', { text: 'ESC' })])]),
            ]);
            // the keyboard handler of the modals: Enter = the suggested place, Esc = cancel
            m._resolve = function (id) { if (id === 'plate' || id === 'model') pick(id); else S.closeAfterSave = false; };
            m._default = preferred;
            m._escape = 'cancel';
            return m;
        });
    }
    function requestClose() {
        if (!S.dirty) { post('ec:close'); return; }
        confirmModal({
            title: t('Close without saving?'), sub: t('The changes on this vehicle are discarded and it goes back to the saved build.'),
            actions: [{ id: 'cancel', label: t('Keep editing'), key: 'ESC' }, { id: 'discard', label: t('Discard'), kind: 'btn-danger' }, { id: 'save', label: t('Save and close'), kind: 'btn-primary', key: 'ENTER' }],
            defaultId: 'save', escapeId: 'cancel',
        }).then(function (r) {
            if (r === 'discard') post('ec:close');
            else if (r === 'save') save(true);
        });
    }

    /* ── Messages from Lua ───────────────────────────────────── */
    var closeTimer = null;
    function openEditor(d) {
        if (closeTimer) { clearTimeout(closeTimer); closeTimer = null; }
        S.open = true;
        S.catalog = d.catalog || []; S.byId = {}; S.catalog.forEach(function (p) { S.byId[p.id] = p; });
        S.categories = d.categories || []; S.palette = d.palette || []; S.paletteById = {}; S.palette.forEach(function (p) { S.paletteById[p.id] = p; });
        S.modes = d.modes || []; S.stages = d.stages || []; S.sirens = d.sirens || []; S.kits = d.kits || [];
        S.items = d.items || []; S.selected = null; S.hovered = null; S.gizmo = d.gizmo || S.gizmo;
        S.decals = d.decals || []; S.selDecal = null; S.hoverDecal = null; S.placing = false;
        S.livery = d.livery || S.livery;
        S.vehicle = d.vehicle || {}; S.limits = d.limits || S.limits; S.keys = d.keys || {}; S.editor = d.editor || S.editor; S.persist = d.persist !== false;
        S.save = d.save || { scope: 'plate', hasPlate: false, hasModel: false, canPlate: true };
        // where the stored build lives now (a plate build wins over the model one)
        S.save.from = S.save.hasPlate ? 'plate' : (S.save.hasModel ? 'model' : null);
        S.dirty = false; S.canUndo = false; S.canRedo = false; S.preview = d.stage === undefined ? 1 : d.stage; S.siren = 0; S.closeAfterSave = false;
        if (d.locale) { S.locale = d.locale; S.dict = d.locale.dict || {}; }
        if (d.theme && window.ApexTheme) ApexTheme.init({ brand: d.theme.brand, bg: d.theme.bg, prefix: 'apxec' });
        if (!S.categories.some(function (c) { return c.id === S.category; })) S.category = S.categories.length ? S.categories[0].id : 'lighting';
        S.search = ''; $('#search').value = '';
        var app = $('#app');
        app.classList.remove('closing');
        app.hidden = false;
        translateStatic();
        renderRail(); renderCatalog(); renderInstalled(); renderInspector(true); renderTopbar(); renderDock();
        setTab(S.tab); renderPlacing();
        closeModal();
        $('#lang-pop').hidden = true;
    }
    function closeEditor() {
        if (!S.open) return;
        S.open = false;
        S.placing = false; renderPlacing();
        closeModal();
        var app = $('#app');
        app.classList.add('closing');
        closeTimer = setTimeout(function () { app.hidden = true; app.classList.remove('closing'); closeTimer = null; }, 240);
    }

    window.addEventListener('message', function (e) {
        var d = e.data || {};
        switch (d.action) {
            // an upload left behind by the last session never answers this one
            case 'open': uploading = null; openEditor(d); break;
            case 'close': closeEditor(); break;
            case 'items':
                S.items = d.items || []; S.selected = d.selected || null; S.dirty = !!d.dirty; S.canUndo = !!d.canUndo; S.canRedo = !!d.canRedo;
                S.decals = d.decals || []; S.selDecal = d.selDecal || null;
                // a slider drag sends items at the debounce rate: only rebuild the list when it changed
                if (listSignature() !== S.listSig) renderInstalled();
                renderInspector(false); renderTopbar();
                if (S.tab === 'livery') $('#liv-count').textContent = String(S.decals.length);
                break;
            case 'cursor':
                $('#viewport').classList.toggle('handle', !!d.handle); break;
            case 'select':
                S.selected = d.index || null; S.selDecal = d.decal || null;
                renderInstalled(); renderInspector(false);
                // bring the chosen row into view
                var row = S.selDecal ? $('#inst-list .row[data-decal="' + S.selDecal + '"]') : (S.selected ? $('#inst-list .row[data-index="' + S.selected + '"]') : null);
                if (row && row.scrollIntoView) row.scrollIntoView({ block: 'nearest' });
                break;
            case 'hover':
                S.hovered = d.index || null; S.hoverDecal = d.decal || null;
                $$('#inst-list .row').forEach(function (r) {
                    var on = r.dataset.decal ? Number(r.dataset.decal) === S.hoverDecal : Number(r.dataset.index) === S.hovered;
                    r.classList.toggle('hovered', on);
                });
                break;
            case 'dtransform':
                var dd = S.decals[d.index - 1];
                if (dd) { dd.pos = d.pos; dd.rot = d.rot; }
                if (S.selDecal === d.index && insp.decal === d.index && insp.fields.pos) {
                    insp.fields.pos.forEach(function (w, a) { w._input.value = fmt(d.pos[a], 3); });
                    insp.fields.rot.forEach(function (w, a) { w._input.value = fmt(d.rot[a], 1); });
                }
                break;
            case 'placing':
                S.placing = !!d.on; renderPlacing();
                break;
            case 'imageStored':
                onImageStored(d); break;
            case 'image':
                // an uploaded image the previews were waiting for
                if (typeof d.id === 'string' && typeof d.data === 'string') {
                    ApexLivery.images[d.id.toLowerCase()] = d.data;
                    if (S.open) { S.listSig = ''; renderInstalled(); if (S.selDecal) renderInspector(true); }
                }
                break;
            case 'transform':
                if (S.selected === d.index && insp.index === d.index && insp.fields.pos) {
                    var it = S.items[d.index - 1]; if (it) { it.pos = d.pos; it.rot = d.rot; }
                    insp.fields.pos.forEach(function (w, a) { w._input.value = fmt(d.pos[a], 3); });
                    insp.fields.rot.forEach(function (w, a) { w._input.value = fmt(d.rot[a], 1); });
                }
                break;
            case 'drag':
                S.dragging = !!d.active; $('#viewport').classList.toggle('drag', S.dragging);
                break;
            case 'kits':
                S.kits = d.kits || [];
                if (S.modal && S.modal.firstChild && S.modal.firstChild._kits) S.modal.firstChild._kits();
                break;
            case 'saved':
                if (d.ok && d.scope && S.save) {
                    S.save.hasPlate = !!d.hasPlate; S.save.hasModel = !!d.hasModel;
                    S.save.from = d.hasPlate ? 'plate' : (d.hasModel ? 'model' : null);
                }
                if (d.ok) { S.dirty = false; renderTopbar(); if (S.closeAfterSave) { S.closeAfterSave = false; post('ec:close'); } }
                else S.closeAfterSave = false;
                break;
            case 'busy':
                $('#busy').hidden = !d.on; break;
            case 'toast':
                toast(d.text, d.kind, d.duration); break;
            case 'locale':
                if (d.locale) { S.locale = d.locale; S.dict = d.locale.dict || {}; }
                if (S.open) { translateStatic(); renderRail(); renderCatalog(); renderInstalled(); renderInspector(true); renderTopbar(); renderDock(); if (S.tab === 'livery') renderLivery(); }
                break;
        }
    });

    /* ── Boot ────────────────────────────────────────────────── */
    function boot() {
        setupViewport();
        setupKeys();
        $('#search').addEventListener('input', function () { S.search = this.value; renderRail(); renderCatalog(); });
        $('#search').addEventListener('keydown', function (e) { if (e.key === 'Escape') { this.value = ''; S.search = ''; renderRail(); renderCatalog(); this.blur(); } e.stopPropagation(); });
        $$('#gizmo-mode .seg-btn').forEach(function (b) { b.addEventListener('click', function () { setGizmo({ mode: b.dataset.mode }); }); });
        $('#gizmo-space').addEventListener('click', function () { setGizmo({ space: S.gizmo.space === 'local' ? 'vehicle' : 'local' }); });
        $('#gizmo-snap').addEventListener('click', function () { setGizmo({ snap: !S.gizmo.snap }); });
        $('#cam-reset').addEventListener('click', function () { post('ec:camera', { reset: true }); });
        $('#undo').addEventListener('click', function () { post('ec:undo'); });
        $('#redo').addEventListener('click', function () { post('ec:redo'); });
        $('#open-kits').addEventListener('click', openKits);
        $('#lang-btn').addEventListener('click', toggleLang);
        // not save directly: the click event would be taken for "close after saving"
        $('#save').addEventListener('click', function () { save(false); });
        // an image pasted (Ctrl+V): a new image sticker, or the new image of the
        // image sticker that is selected. Text fields keep their normal paste.
        document.addEventListener('paste', function (e) {
            if (!S.open || S.modal) return;
            var tag = (e.target && e.target.tagName) || '';
            if (tag === 'INPUT' || tag === 'TEXTAREA') return;
            if (S.livery && S.livery.allowImages === false) return;
            var items = (e.clipboardData && e.clipboardData.items) || [];
            for (var i = 0; i < items.length; i++) {
                if (items[i].kind === 'file' && /^image\//.test(items[i].type)) {
                    e.preventDefault();
                    var sel = S.selDecal && S.decals[S.selDecal - 1];
                    var replaceIndex = sel && sel.kind === 'image' ? S.selDecal : null;
                    if (!replaceIndex && S.tab !== 'livery') setTab('livery');
                    uploadImage(items[i].getAsFile(), replaceIndex);
                    return;
                }
            }
        });
        $('#close').addEventListener('click', requestClose);
        $$('#left-tabs .tab').forEach(function (b) { b.addEventListener('click', function () { setTab(b.dataset.tab); }); });
        $('#placing-cancel').addEventListener('click', cancelPlacing);
        $('#clear-all').addEventListener('click', function () {
            if (!S.items.length && !S.decals.length) return;
            confirmModal({ title: t('Remove everything?'), sub: t('Every piece and sticker comes off in the editor. Save to make it permanent, or undo.'), actions: [{ id: 'cancel', label: t('Cancel'), key: 'ESC' }, { id: 'ok', label: t('Remove all'), kind: 'btn-danger', key: 'ENTER' }], defaultId: 'ok', escapeId: 'cancel' }).then(function (r) { if (r === 'ok') post('ec:clear'); });
        });
        document.addEventListener('mousedown', function (e) {
            var pop = $('#lang-pop');
            if (!pop.hidden && !pop.contains(e.target) && e.target !== $('#lang-btn') && !$('#lang-btn').contains(e.target)) pop.hidden = true;
        });
        // The in-vehicle panel and the toasts can show before the editor ever
        // opens: ask Lua for the dictionary as soon as the page is up.
        try {
            fetch('https://' + RES + '/ec:ready', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })
                .then(function (r) { return r.json(); })
                .then(function (d) { if (d && d.dict && !S.open) { S.locale = d; S.dict = d.dict; } })
                .catch(function () {});
        } catch (e) {}
        // A harness may pass ?dev=1 to open the page with a sample payload.
        if (/[?&]dev=1/.test(location.search) && window.__ecDevPayload) openEditor(window.__ecDevPayload);
    }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot); else boot();

    window.EC = { S: S, t: t, tf: tf, openEditor: openEditor, toast: toast, h: h, icon: icon, clear: clear };
})();

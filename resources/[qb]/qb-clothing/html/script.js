/* VBRP clothing menu. No libraries.
 *
 * Lua -> page messages (window "message", data.action):
 *   open          { mode, menus, currentClothing, maxValues, hasTracker, lang, price, maxOutfits, outfits, presets, models }
 *   updateMax     { maxValues }                     ranges changed (a new item changes the number of variants)
 *   setValues     { currentClothing, rebase }       the character changed outside the page (outfit worn, model changed)
 *   reloadMyOutfits { outfits }
 *   ResetValues   {}                                legacy name for setValues with rebase
 *   toggleChange  { allow }                         legacy, ignored
 *   close         {}
 *
 * Page -> Lua (fetch POST https://<resource>/<name>):
 *   updateSkin, camera, confirm, cancel, revertAll, saveOutfit, selectOutfit, renameOutfit, removeOutfit,
 *   setCurrentPed, TrackerError
 */
(function () {
    'use strict';

    var RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'qb-clothing';

    function post(name, data) {
        return fetch('https://' + RES + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {})
        }).then(function (r) { return r.json(); }).catch(function () { return null; });
    }

    /* ---------- what each mode shows ---------- */
    var MODE_SECTIONS = {
        creator: ['face', 'hair', 'tops', 'bottoms', 'shoes', 'props'],
        full: ['face', 'hair', 'tops', 'bottoms', 'shoes', 'props'],
        clothing: ['tops', 'bottoms', 'shoes', 'props', 'outfits'],
        barber: ['hair'],
        surgeon: ['face'],
        outfits: ['outfits'],
        wardrobe: ['outfits', 'tops', 'bottoms', 'shoes', 'props']
    };
    var MODE_TITLE = {
        creator: 'title_creator', full: 'title_creator', clothing: 'title_clothing', barber: 'title_barber',
        surgeon: 'title_surgeon', outfits: 'title_outfits', wardrobe: 'title_wardrobe'
    };
    var PARENT_MODES = ['creator', 'full'];

    var GROUPS = {
        tops: [{ cats: ['torso2', 't-shirt', 'arms', 'vest', 'decals'] }],
        bottoms: [{ cats: ['pants'] }],
        shoes: [{ cats: ['shoes'] }],
        props: [{ cats: ['hat', 'glass', 'mask', 'ear', 'watch', 'bracelet', 'bag', 'accessory'] }],
        hair: [{ cats: ['hair', 'eyebrows', 'beard', 'blush', 'lipstick', 'makeup'] }],
        face: [
            { id: 'parents', cats: ['model', 'face', 'face2', 'facemix'], onlyModes: PARENT_MODES },
            { id: 'eyes', cats: ['eye_color', 'eyebrown_high', 'eyebrown_forward', 'eye_opening'] },
            { id: 'nose', cats: ['nose_0', 'nose_1', 'nose_2', 'nose_3', 'nose_4', 'nose_5'] },
            { id: 'cheeks', cats: ['cheek_1', 'cheek_2', 'cheek_3'] },
            { id: 'mouth', cats: ['lips_thickness', 'jaw_bone_width', 'jaw_bone_back_lenght', 'chimp_bone_lowering', 'chimp_bone_lenght', 'chimp_bone_width', 'chimp_hole', 'neck_thikness'] },
            { id: 'skin', cats: ['moles', 'ageing'] }
        ]
    };

    var ITEM_LABEL = {
        variation: 'field.style', mask: 'field.style', prop: 'field.style', hair: 'field.style', overlay: 'field.style',
        face: 'field.shape', feature: 'field.amount', eye: 'field.color', moles: 'field.type', ageing: 'field.amount'
    };
    var TEX_LABEL = {
        variation: 'field.variant', mask: 'field.variant', prop: 'field.variant', hair: 'field.hair_color',
        overlay: 'field.color', face: 'field.skin_tone', moles: 'field.opacity'
    };
    // a new item has its own variants, so the variant goes back to the first one (the game side does the same)
    var RESETS_TEXTURE = { variation: true, mask: true, prop: true };
    var MAX_SWATCHES = 12;

    var ICON_L = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>';
    var ICON_R = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg>';

    /* ---------- state ---------- */
    var lang = {};
    var lim = {};            // category -> { kind, itemMin, itemMax, texMax }
    var cur = {};            // category -> { item, texture, shapeMix, skinMix }
    var base = {};           // what the character looked like when the menu opened
    var S = {
        open: false, mode: 'full', section: null, sections: [], price: 0, maxOutfits: 30, hasTracker: false,
        outfits: [], presets: [], models: null, outfitTab: 'mine', saving: false, camPreset: 0, dialog: null
    };
    var ctls = {};           // category -> control record of the section on screen
    var pending = new Map(); // updates waiting to be sent
    var flushTimer = null;
    var toastTimer = null;

    var $ = function (id) { return document.getElementById(id); };
    var el = {
        app: $('app'), stage: $('stage'), shopTitle: $('shopTitle'), railList: $('railList'), keyHint: $('keyHint'),
        sectionTitle: $('sectionTitle'), changeCount: $('changeCount'), priceTag: $('priceTag'), controls: $('controls'),
        btnRevert: $('btnRevert'), btnSaveOutfit: $('btnSaveOutfit'), btnCancel: $('btnCancel'), btnDone: $('btnDone'),
        camHint: $('camHint'), toast: $('toast'), modal: $('modal'), dlgTitle: $('dlgTitle'), dlgText: $('dlgText'),
        dlgField: $('dlgField'), dlgLabel: $('dlgLabel'), dlgInput: $('dlgInput'), dlgError: $('dlgError'),
        dlgCancel: $('dlgCancel'), dlgOk: $('dlgOk'), presets: $('camPresets')
    };
    var btnRevertSection = null;

    /* ---------- helpers ---------- */
    function t(key, subs) {
        var s = lang[key];
        if (s == null) s = key;
        if (subs) {
            Object.keys(subs).forEach(function (k) { s = s.split('%{' + k + '}').join(String(subs[k])); });
        }
        return s;
    }

    function h(tag, props) {
        var node = document.createElement(tag);
        if (props) {
            Object.keys(props).forEach(function (k) {
                var v = props[k];
                if (v == null || v === false) return;
                if (k === 'class') node.className = v;
                else if (k === 'text') node.textContent = v;
                else if (k === 'html') node.innerHTML = v; // only ever called with the constant icons above
                else if (k.indexOf('on') === 0) node.addEventListener(k.slice(2), v);
                else node.setAttribute(k, v === true ? '' : v);
            });
        }
        for (var i = 2; i < arguments.length; i++) {
            var kid = arguments[i];
            if (kid == null || kid === false) continue;
            node.append(kid.nodeType ? kid : document.createTextNode(String(kid)));
        }
        return node;
    }

    function clone(o) { return JSON.parse(JSON.stringify(o || {})); }
    function clamp(v, lo, hi) { return Math.min(hi, Math.max(lo, v)); }
    function money(n) { return '$' + Number(n).toLocaleString('en-US'); }
    function num(v) { v = Number(v); return isFinite(v) ? v : 0; }

    function toast(message, kind) {
        el.toast.textContent = message;
        el.toast.className = 'toast' + (kind === 'error' ? ' error' : '');
        el.toast.hidden = false;
        clearTimeout(toastTimer);
        toastTimer = setTimeout(function () { el.toast.hidden = true; }, 3800);
    }

    /* ---------- sending changes to the game ---------- */
    function queue(cat, type, value) {
        pending.set(cat + '|' + type, { clothingType: cat, type: type, articleNumber: value });
        if (!flushTimer) flushTimer = setTimeout(flush, 45);
    }

    function flush() {
        flushTimer = null;
        pending.forEach(function (payload) { post('updateSkin', payload); });
        pending.clear();
    }

    /* ---------- limits and values ---------- */
    function entry(cat) {
        if (!cur[cat]) cur[cat] = { item: 0, texture: 0, shapeMix: 0, skinMix: 0 };
        return cur[cat];
    }

    // the game's range, widened so a value that is already saved never falls outside the slider
    function itemRange(cat) {
        if (cat === 'model') return { min: 1, max: S.models ? S.models.names.length : 1 };
        var L = lim[cat];
        if (!L) return { min: 0, max: 0 };
        var v = entry(cat).item;
        return { min: Math.min(L.itemMin, v), max: Math.max(L.itemMax, v) };
    }

    function texRange(cat) {
        var L = lim[cat];
        if (!L || L.texMax == null) return null;
        return { min: 0, max: Math.max(L.texMax, entry(cat).texture) };
    }

    function diffCat(cat) {
        var a = cur[cat], b = base[cat];
        if (!a || !b) return false;
        return a.item !== b.item || a.texture !== b.texture ||
            Math.abs(num(a.shapeMix) - num(b.shapeMix)) > 0.0001 || Math.abs(num(a.skinMix) - num(b.skinMix)) > 0.0001;
    }

    function changedCats() {
        return Object.keys(base).filter(function (c) { return c !== 'model' && diffCat(c); });
    }

    function sectionCats(id) {
        var out = [];
        (GROUPS[id] || []).forEach(function (g) {
            if (g.onlyModes && g.onlyModes.indexOf(S.mode) === -1) return;
            g.cats.forEach(function (c) { out.push(c); });
        });
        return out;
    }

    function setItem(cat, value, dir) {
        if (S.hasTracker && cat === 'accessory') {
            post('TrackerError');
            refresh(cat);
            return;
        }
        var r = itemRange(cat);
        var v = clamp(Math.round(num(value)), r.min, r.max);
        // neck accessory 13 is skipped (the ankle monitor lives there)
        if (cat === 'accessory' && v === 13) v = dir < 0 ? 12 : Math.min(14, r.max);
        var e = entry(cat);

        if (cat === 'model') {
            if (v === e.item) { refresh(cat); return; }
            e.item = v;
            post('setCurrentPed', { ped: v });
            refresh(cat);
            return;
        }

        if (e.item === v) { refresh(cat); return; }
        e.item = v;
        if (RESETS_TEXTURE[lim[cat] && lim[cat].kind]) e.texture = 0;
        queue(cat, 'item', v);
        refresh(cat);
        updateChrome();
    }

    function setTexture(cat, value) {
        var r = texRange(cat);
        if (!r) return;
        var v = clamp(Math.round(num(value)), r.min, r.max);
        var e = entry(cat);
        if (e.texture === v) { refresh(cat); return; }
        e.texture = v;
        queue(cat, 'texture', v);
        refresh(cat);
        updateChrome();
    }

    function setMix(key, value) {
        var v = clamp(num(value), 0, 1);
        entry('facemix')[key] = v;
        queue('facemix', key, v);
        refresh('facemix');
        updateChrome();
    }

    /* ---------- control building ---------- */
    function stepperRow(opts) {
        var range = h('input', { type: 'range', class: 'slider', min: opts.min, max: opts.max, step: opts.step || 1, value: opts.value, 'aria-label': opts.label });
        var minus = h('button', { type: 'button', class: 'step', 'aria-label': t('decrease', { name: opts.label }), title: t('decrease', { name: opts.label }), html: ICON_L });
        var plus = h('button', { type: 'button', class: 'step', 'aria-label': t('increase', { name: opts.label }), title: t('increase', { name: opts.label }), html: ICON_R });
        var row = h('div', { class: 'stepper' }, minus, range, plus);
        var step = opts.btnStep || opts.step || 1;
        range.addEventListener('input', function () { opts.onChange(Number(range.value), Number(range.value) >= opts.getValue() ? 1 : -1); });
        minus.addEventListener('click', function () { opts.onChange(opts.getValue() - step, -1); });
        plus.addEventListener('click', function () { opts.onChange(opts.getValue() + step, 1); });
        return { row: row, range: range, minus: minus, plus: plus };
    }

    function buildControl(cat) {
        if (cat === 'facemix') return buildMix();
        if (cat === 'model') {
            if (!S.models || !S.models.names.length) return null;
        } else if (!lim[cat]) {
            return null; // this model has no such part
        }

        var kind = cat === 'model' ? 'model' : lim[cat].kind;
        var name = t('cat.' + cat);
        var root = h('div', { class: 'ctl', 'data-cat': cat });
        var valItem = h('output', { class: 'ctl-val' });
        var itemLabel = cat === 'model' ? t('field.model') : t(ITEM_LABEL[kind] || 'field.style');
        var item = stepperRow({
            min: 0, max: 1, value: 0, label: name,
            getValue: function () { return entry(cat).item; },
            onChange: function (v, dir) { setItem(cat, v, dir); }
        });
        root.append(h('div', { class: 'ctl-head' }, h('span', { class: 'ctl-name', text: name }), valItem), item.row);

        var rec = { cat: cat, kind: kind, root: root, valItem: valItem, item: item, itemLabel: itemLabel, tex: null };
        if (kind !== 'model' && lim[cat].texMax != null) {
            var texName = t(TEX_LABEL[kind] || 'field.variant');
            var valTex = h('output', { class: 'ctl-val' });
            var holder = h('div', { class: 'ctl-sub' }, h('div', { class: 'ctl-head' }, h('span', { class: 'ctl-name', text: texName }), valTex));
            rec.tex = { name: texName, val: valTex, holder: holder, mode: null, stepper: null, chips: null, count: -1 };
            root.append(holder);
        }
        if (S.hasTracker && cat === 'accessory') {
            root.classList.add('locked');
            root.append(h('p', { class: 'ctl-note', text: t('locked_tracker') }));
        }
        ctls[cat] = rec;
        refresh(cat);
        return root;
    }

    function buildMix() {
        var name = t('cat.facemix');
        var root = h('div', { class: 'ctl', 'data-cat': 'facemix' });
        root.append(h('div', { class: 'ctl-head' }, h('span', { class: 'ctl-name', text: name })));
        var rec = { cat: 'facemix', kind: 'mix', root: root, mix: {} };
        ['shapeMix', 'skinMix'].forEach(function (key) {
            var label = t(key === 'shapeMix' ? 'field.shape_mix' : 'field.skin_mix');
            var val = h('output', { class: 'ctl-val' });
            var row = stepperRow({
                min: 0, max: 1, step: 0.01, btnStep: 0.05, value: 0, label: label,
                getValue: function () { return num(entry('facemix')[key]); },
                onChange: function (v) { setMix(key, v); }
            });
            root.append(h('div', { class: 'ctl-sub' }, h('div', { class: 'ctl-head' }, h('span', { class: 'ctl-name', text: label }), val), row.row));
            rec.mix[key] = { val: val, row: row };
        });
        ctls.facemix = rec;
        refresh('facemix');
        return root;
    }

    function itemText(rec, v, r) {
        if (rec.kind === 'model') return S.models.names[v - 1] || String(v);
        if (rec.kind === 'feature') return (v > 0 ? '+' : '') + v;
        if (v < 0) return rec.kind === 'eye' ? t('default') : t('none');
        return t('range', { cur: v, max: r.max });
    }

    function refresh(cat) {
        var rec = ctls[cat];
        if (!rec) return;
        var locked = S.hasTracker && cat === 'accessory';

        if (rec.kind === 'mix') {
            var e = entry('facemix');
            Object.keys(rec.mix).forEach(function (key) {
                var m = rec.mix[key];
                var v = clamp(num(e[key]), 0, 1);
                m.row.range.value = v;
                m.row.minus.disabled = v <= 0;
                m.row.plus.disabled = v >= 1;
                m.val.textContent = Math.round(v * 100) + '%';
            });
            rec.root.classList.toggle('changed', diffCat('facemix'));
            return;
        }

        var r = itemRange(cat);
        var v = entry(cat).item;
        rec.item.range.min = r.min;
        rec.item.range.max = r.max;
        rec.item.range.value = v;
        rec.item.range.disabled = locked;
        rec.item.minus.disabled = locked || v <= r.min;
        rec.item.plus.disabled = locked || v >= r.max;
        rec.valItem.textContent = itemText(rec, v, r);
        rec.valItem.title = rec.itemLabel;

        if (rec.tex) refreshTexture(rec, locked);
        rec.root.classList.toggle('changed', diffCat(cat));
    }

    function refreshTexture(rec, locked) {
        var cat = rec.cat;
        var r = texRange(cat);
        var tex = rec.tex;
        var v = entry(cat).texture;
        if (!r || r.max < 1) {
            tex.holder.hidden = true; // one variant only: nothing to choose
            return;
        }
        tex.holder.hidden = false;
        var count = r.max + 1;
        var wantChips = count <= MAX_SWATCHES;

        if (tex.count !== count || (wantChips ? 'chips' : 'slider') !== tex.mode) {
            if (tex.stepper) { tex.stepper.row.remove(); tex.stepper = null; }
            if (tex.chips) { tex.chips.remove(); tex.chips = null; }
            tex.count = count;
            if (wantChips) {
                tex.mode = 'chips';
                tex.chips = h('div', { class: 'chips', role: 'group', 'aria-label': tex.name });
                for (var i = 0; i < count; i++) {
                    (function (index) {
                        tex.chips.append(h('button', {
                            type: 'button', class: 'swatch', text: String(index), 'data-i': index,
                            'aria-pressed': 'false', 'aria-label': tex.name + ' ' + index,
                            onclick: function () { setTexture(cat, index); }
                        }));
                    })(i);
                }
                tex.holder.append(tex.chips);
            } else {
                tex.mode = 'slider';
                tex.stepper = stepperRow({
                    min: 0, max: r.max, value: v, label: tex.name,
                    getValue: function () { return entry(cat).texture; },
                    onChange: function (val) { setTexture(cat, val); }
                });
                tex.holder.append(tex.stepper.row);
            }
        }

        if (tex.chips) {
            Array.prototype.forEach.call(tex.chips.children, function (b) {
                b.setAttribute('aria-pressed', Number(b.getAttribute('data-i')) === v ? 'true' : 'false');
                b.disabled = locked;
            });
        }
        if (tex.stepper) {
            tex.stepper.range.max = r.max;
            tex.stepper.range.value = v;
            tex.stepper.range.disabled = locked;
            tex.stepper.minus.disabled = locked || v <= 0;
            tex.stepper.plus.disabled = locked || v >= r.max;
        }
        var lbl = lim[cat] && lim[cat].kind === 'moles' ? v * 10 + '%' : t('range', { cur: v, max: r.max });
        tex.val.textContent = lbl;
    }

    function syncAll() {
        Object.keys(ctls).forEach(refresh);
        updateChrome();
    }

    /* ---------- sections ---------- */
    function buildRail() {
        el.railList.replaceChildren();
        S.sections.forEach(function (id) {
            var btn = h('button', {
                type: 'button', class: 'rail-btn', role: 'tab', id: 'tab-' + id, 'data-section': id,
                'aria-selected': 'false', tabindex: '-1', onclick: function () { selectSection(id); }
            }, h('span', { text: t('sec.' + id) }), h('span', { class: 'rail-dot', hidden: true, 'aria-hidden': 'true' }));
            el.railList.append(btn);
        });
    }

    function selectSection(id) {
        S.section = id;
        Array.prototype.forEach.call(el.railList.children, function (b) {
            var on = b.getAttribute('data-section') === id;
            b.setAttribute('aria-selected', on ? 'true' : 'false');
            b.tabIndex = on ? 0 : -1;
        });
        el.sectionTitle.textContent = t('sec.' + id);
        el.controls.setAttribute('aria-labelledby', 'tab-' + id);
        renderSection();
        el.controls.scrollTop = 0;
        updateChrome();
    }

    function renderSection() {
        ctls = {};
        el.controls.replaceChildren();
        if (S.section === 'outfits') { renderOutfits(); return; }

        var made = 0;
        (GROUPS[S.section] || []).forEach(function (g) {
            if (g.onlyModes && g.onlyModes.indexOf(S.mode) === -1) return;
            var nodes = [];
            g.cats.forEach(function (cat) {
                var node = buildControl(cat);
                if (node) nodes.push(node);
            });
            if (!nodes.length) return;
            if (g.id) el.controls.append(h('h2', { class: 'group-title', text: t('grp.' + g.id) }));
            nodes.forEach(function (n) { el.controls.append(n); });
            made += nodes.length;
        });
        if (!made) el.controls.append(h('p', { class: 'empty', text: t('no_options') }));
    }

    /* ---------- outfits ---------- */
    function renderOutfits() {
        var hasPresets = S.presets.length > 0 || S.mode === 'wardrobe';
        if (!hasPresets) S.outfitTab = 'mine';
        var box = el.controls;

        if (hasPresets) {
            var tabs = h('div', { class: 'tabs', role: 'tablist' });
            [['presets', t('presets')], ['mine', t('my_outfits')]].forEach(function (p) {
                tabs.append(h('button', {
                    type: 'button', class: 'tab', role: 'tab', 'aria-selected': S.outfitTab === p[0] ? 'true' : 'false', text: p[1],
                    onclick: function () { S.outfitTab = p[0]; renderOutfits(); updateChrome(); }
                }));
            });
            box.replaceChildren(tabs);
        } else {
            box.replaceChildren();
        }

        if (S.outfitTab === 'presets') {
            if (!S.presets.length) box.append(h('p', { class: 'empty', text: t('outfit_preset_empty') }));
            S.presets.forEach(function (p) {
                box.append(h('div', { class: 'outfit' },
                    h('span', { class: 'outfit-name', text: p.label || '' }),
                    h('button', { type: 'button', class: 'mini primary', text: t('outfit_wear'), onclick: function () { wear({ kind: 'preset', index: p.index }); } })));
            });
            return;
        }

        var atMax = S.outfits.length >= S.maxOutfits;
        box.append(h('div', { class: 'list-head' },
            h('span', { class: 'list-count', text: t('outfit_count', { n: S.outfits.length, max: S.maxOutfits }) }),
            h('button', {
                type: 'button', class: 'mini primary', text: t('outfit_save_current'), disabled: atMax ? true : null,
                title: atMax ? t('outfit_limit', { max: S.maxOutfits }) : null, onclick: askSaveOutfit
            })));
        if (!S.outfits.length) box.append(h('p', { class: 'empty', text: t('outfit_empty') }));
        S.outfits.forEach(function (o) {
            box.append(h('div', { class: 'outfit' },
                h('span', { class: 'outfit-name', text: o.name, title: o.name }),
                h('button', { type: 'button', class: 'mini primary', text: t('outfit_wear'), onclick: function () { wear({ kind: 'mine', outfitId: o.id }); } }),
                h('button', { type: 'button', class: 'mini', text: t('outfit_rename'), onclick: function () { askRename(o); } }),
                h('button', { type: 'button', class: 'mini danger', text: t('outfit_delete'), onclick: function () { askDelete(o); } })));
        });
    }

    function normOutfits(list) {
        if (!Array.isArray(list)) return [];
        return list.filter(function (o) { return o && typeof o.outfitId === 'string'; })
            .map(function (o) { return { id: o.outfitId, name: String(o.outfitname == null ? '' : o.outfitname) }; });
    }

    function wear(payload) {
        post('selectOutfit', payload);
    }

    function nameTaken(name, exceptId) {
        var low = name.toLowerCase();
        return S.outfits.some(function (o) { return o.id !== exceptId && o.name.toLowerCase() === low; });
    }

    function askSaveOutfit() {
        if (S.outfits.length >= S.maxOutfits) { toast(t('outfit_limit', { max: S.maxOutfits }), 'error'); return; }
        openDialog({
            title: t('outfit_name_save_title'), label: t('outfit_name'), placeholder: t('outfit_name_placeholder'), value: '',
            ok: t('save'), validate: function (v) {
                if (!v) return t('outfit_name_empty');
                if (nameTaken(v, null)) return t('outfit_name_taken');
                return null;
            }, onOk: function (v) {
                post('saveOutfit', { outfitName: v });
                S.outfitTab = 'mine';
            }
        });
    }

    function askRename(o) {
        openDialog({
            title: t('outfit_name_rename_title'), label: t('outfit_name'), value: o.name, ok: t('save'),
            validate: function (v) {
                if (!v) return t('outfit_name_empty');
                if (nameTaken(v, o.id)) return t('outfit_name_taken');
                return null;
            }, onOk: function (v) { post('renameOutfit', { outfitId: o.id, outfitName: v }); }
        });
    }

    function askDelete(o) {
        openDialog({
            title: t('outfit_delete_title'), text: t('outfit_delete_text', { name: o.name }), ok: t('outfit_delete'), danger: true,
            onOk: function () { post('removeOutfit', { outfitId: o.id }); }
        });
    }

    /* ---------- dialog ---------- */
    function openDialog(o) {
        S.dialog = { o: o, returnFocus: document.activeElement };
        el.dlgTitle.textContent = o.title || '';
        el.dlgText.textContent = o.text || '';
        el.dlgText.hidden = !o.text;
        el.dlgField.hidden = o.label == null;
        el.dlgLabel.textContent = o.label || '';
        el.dlgInput.value = o.value || '';
        el.dlgInput.placeholder = o.placeholder || '';
        el.dlgError.hidden = true;
        el.dlgOk.textContent = o.ok || t('ok');
        el.dlgOk.className = 'btn ' + (o.danger ? 'btn-danger' : 'btn-primary');
        el.dlgCancel.textContent = o.cancel || t('cancel');
        el.modal.hidden = false;
        (o.label != null ? el.dlgInput : el.dlgCancel).focus();
        if (o.label != null) el.dlgInput.select();
    }

    function closeDialog() {
        var d = S.dialog;
        S.dialog = null;
        el.modal.hidden = true;
        if (d && d.returnFocus && d.returnFocus.focus && document.body.contains(d.returnFocus)) d.returnFocus.focus();
    }

    function dialogOk() {
        var d = S.dialog;
        if (!d) return;
        var value = d.o.label != null ? el.dlgInput.value.trim() : null;
        if (d.o.validate) {
            var err = d.o.validate(value);
            if (err) { el.dlgError.textContent = err; el.dlgError.hidden = false; el.dlgInput.focus(); return; }
        }
        var fn = d.o.onOk;
        closeDialog();
        if (fn) fn(value);
    }

    el.dlgOk.addEventListener('click', dialogOk);
    el.dlgCancel.addEventListener('click', function () { var d = S.dialog; closeDialog(); if (d && d.o.onCancel) d.o.onCancel(); });
    el.dlgInput.addEventListener('input', function () { el.dlgError.hidden = true; });

    /* ---------- header / footer state ---------- */
    function updateChrome() {
        var changed = changedCats();
        var n = changed.length;
        el.changeCount.textContent = n === 0 ? t('changes_none') : (n === 1 ? t('changes_one') : t('changes_many', { n: n }));
        el.changeCount.title = t('changes_title');

        if (S.price > 0) {
            el.priceTag.hidden = false;
            el.priceTag.textContent = n > 0 ? t('price_total') + ' ' + money(S.price) : money(S.price);
            el.priceTag.title = t('price_idle');
        } else {
            el.priceTag.hidden = true;
        }

        el.btnRevert.disabled = n === 0 || S.saving;
        el.btnDone.disabled = S.saving;
        el.btnDone.textContent = S.saving ? t('saving') : (S.price > 0 && n > 0 ? t('pay', { price: S.price.toLocaleString('en-US') }) : t('done'));

        var sectionDirty = sectionCats(S.section).some(function (c) { return changed.indexOf(c) !== -1; });
        if (btnRevertSection) btnRevertSection.hidden = !(sectionDirty && S.section !== 'outfits');

        Array.prototype.forEach.call(el.railList.children, function (b) {
            var id = b.getAttribute('data-section');
            var dirty = id !== 'outfits' && sectionCats(id).some(function (c) { return changed.indexOf(c) !== -1; });
            b.lastChild.hidden = !dirty;
        });

        el.btnSaveOutfit.hidden = S.mode === 'creator' || S.mode === 'barber' || S.mode === 'surgeon';
        el.btnSaveOutfit.disabled = S.saving;
        el.btnCancel.hidden = S.mode === 'creator';
    }

    function revertSection() {
        sectionCats(S.section).forEach(function (cat) {
            var b = base[cat];
            if (!b || !cur[cat] || !diffCat(cat)) return;
            if (cat === 'facemix') {
                setMix('shapeMix', b.shapeMix);
                setMix('skinMix', b.skinMix);
                return;
            }
            setItem(cat, b.item, 0);
            if (lim[cat] && lim[cat].texMax != null) setTexture(cat, b.texture);
        });
        updateChrome();
    }

    function revertAll() {
        post('revertAll').then(function () { /* Lua answers with setValues */ });
    }

    /* ---------- finishing ---------- */
    function requestCancel() {
        if (S.dialog) { closeDialog(); return; }
        if (S.mode === 'creator' || S.saving) return;
        if (changedCats().length > 0) {
            openDialog({
                title: t('discard_title'), text: t('discard_text'), ok: t('discard'), cancel: t('keep_editing'), danger: true,
                onOk: function () { post('cancel'); }
            });
        } else {
            post('cancel');
        }
    }

    function requestDone() {
        if (S.saving) return;
        if (S.price > 0 && changedCats().length > 0) {
            openDialog({
                title: t('pay_title'), text: t('pay_text', { price: S.price.toLocaleString('en-US') }),
                ok: t('pay', { price: S.price.toLocaleString('en-US') }), onOk: doConfirm
            });
        } else {
            doConfirm();
        }
    }

    function doConfirm() {
        flush();
        S.saving = true;
        updateChrome();
        post('confirm').then(function (res) {
            S.saving = false;
            updateChrome();
            if (!res || res.ok) return; // on success Lua closes the menu
            toast(res.message || t('save_failed'), 'error');
        });
    }

    /* ---------- camera ---------- */
    function cam(action, value) { post('camera', { action: action, value: value }); }

    function setPreset(n) {
        S.camPreset = n;
        Array.prototype.forEach.call(el.presets.children, function (b) {
            b.setAttribute('aria-pressed', Number(b.getAttribute('data-preset')) === n ? 'true' : 'false');
        });
        cam('preset', n);
    }

    function holdRepeat(btn) {
        var timer = null;
        function fire() { cam(btn.getAttribute('data-cam'), Number(btn.getAttribute('data-value'))); }
        function stop() { clearInterval(timer); timer = null; }
        btn.addEventListener('pointerdown', function (e) { e.preventDefault(); fire(); stop(); timer = setInterval(fire, 70); });
        ['pointerup', 'pointerleave', 'pointercancel', 'blur'].forEach(function (ev) { btn.addEventListener(ev, stop); });
        btn.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); fire(); } });
    }

    var drag = null, dragSum = 0, dragRaf = 0;
    el.stage.addEventListener('pointerdown', function (e) {
        drag = { x: e.clientX };
        el.stage.setPointerCapture(e.pointerId);
        el.stage.classList.add('dragging');
    });
    el.stage.addEventListener('pointermove', function (e) {
        if (!drag) return;
        dragSum += (e.clientX - drag.x) * 0.35;
        drag.x = e.clientX;
        if (!dragRaf) {
            dragRaf = requestAnimationFrame(function () {
                dragRaf = 0;
                if (Math.abs(dragSum) > 0.05) { cam('rotate', dragSum); dragSum = 0; }
            });
        }
    });
    function endDrag() { drag = null; el.stage.classList.remove('dragging'); }
    el.stage.addEventListener('pointerup', endDrag);
    el.stage.addEventListener('pointercancel', endDrag);
    el.stage.addEventListener('wheel', function (e) {
        e.preventDefault();
        cam('zoom', e.deltaY > 0 ? 0.15 : -0.15);
    }, { passive: false });

    /* ---------- keyboard ---------- */
    function typing(e) {
        var tg = e.target;
        return tg && tg.tagName === 'INPUT' && tg.type === 'text';
    }

    document.addEventListener('keydown', function (e) {
        if (!S.open) return;

        if (e.key === 'Escape') { e.preventDefault(); requestCancel(); return; }

        if (S.dialog) {
            if (e.key === 'Enter' && e.target !== el.dlgCancel) { e.preventDefault(); dialogOk(); }
            else if (e.key === 'Tab') { // keep focus inside the dialog
                var f = [el.dlgInput, el.dlgCancel, el.dlgOk].filter(function (n) { return n.offsetParent !== null; });
                var i = f.indexOf(document.activeElement);
                if (e.shiftKey && i <= 0) { e.preventDefault(); f[f.length - 1].focus(); }
                else if (!e.shiftKey && i === f.length - 1) { e.preventDefault(); f[0].focus(); }
            }
            return;
        }
        if (typing(e) || e.ctrlKey || e.altKey || e.metaKey) return;

        var k = e.key.toLowerCase();
        if (k === 'a') { cam('rotate', -6); return; }
        if (k === 'd') { cam('rotate', 6); return; }
        if (k === 'w') { cam('zoom', -0.1); return; }
        if (k === 's') { cam('zoom', 0.1); return; }
        if (k >= '1' && k <= '5') { setPreset(Number(k) - 1); return; }

        // up/down move between controls (left/right stay with the slider)
        if ((e.key === 'ArrowUp' || e.key === 'ArrowDown') && e.target.matches && e.target.matches('input[type="range"]')) {
            e.preventDefault();
            var ranges = Array.prototype.slice.call(el.controls.querySelectorAll('input[type="range"]:not(:disabled)'));
            var at = ranges.indexOf(e.target);
            var next = ranges[at + (e.key === 'ArrowUp' ? -1 : 1)];
            if (next) { next.focus(); next.scrollIntoView({ block: 'nearest' }); }
        }
    });

    el.railList.addEventListener('keydown', function (e) {
        if (e.key !== 'ArrowUp' && e.key !== 'ArrowDown') return;
        e.preventDefault();
        var i = S.sections.indexOf(S.section);
        var n = S.sections[(i + (e.key === 'ArrowDown' ? 1 : -1) + S.sections.length) % S.sections.length];
        selectSection(n);
        $('tab-' + n).focus();
    });

    /* ---------- wiring ---------- */
    el.btnRevert.addEventListener('click', revertAll);
    el.btnSaveOutfit.addEventListener('click', askSaveOutfit);
    el.btnCancel.addEventListener('click', requestCancel);
    el.btnDone.addEventListener('click', requestDone);
    Array.prototype.forEach.call(document.querySelectorAll('.cam-btn'), holdRepeat);
    Array.prototype.forEach.call(el.presets.children, function (b) {
        b.addEventListener('click', function () { setPreset(Number(b.getAttribute('data-preset'))); });
    });

    /* ---------- messages from Lua ---------- */
    function applyText() {
        el.shopTitle.textContent = t(MODE_TITLE[S.mode] || 'title_clothing');
        el.keyHint.textContent = t('hint_keys');
        el.camHint.textContent = t('cam_drag');
        el.btnRevert.textContent = t('reset_all');
        el.btnRevert.title = t('reset_all_tip');
        el.btnSaveOutfit.textContent = t('save_outfit');
        el.btnCancel.textContent = t('cancel');
        [['camLeft', 'cam_left'], ['camRight', 'cam_right'], ['camIn', 'cam_in'], ['camOut', 'cam_out']].forEach(function (p) {
            $(p[0]).title = t(p[1]);
            $(p[0]).setAttribute('aria-label', t(p[1]));
        });
        $('camFull').textContent = t('cam_full');
        $('camHead').textContent = t('cam_head');
        $('camTorso').textContent = t('cam_torso');
        $('camLegs').textContent = t('cam_legs');
        $('camFeet').textContent = t('cam_feet');

        if (!btnRevertSection) {
            btnRevertSection = h('button', { type: 'button', class: 'mini', hidden: true, onclick: revertSection });
            el.changeCount.parentNode.append(btnRevertSection);
        }
        btnRevertSection.textContent = t('reset_cat');
        btnRevertSection.title = t('reset_cat_tip');
    }

    function open(d) {
        lang = d.lang || {};
        S.open = true;
        S.mode = MODE_SECTIONS[d.mode] ? d.mode : 'full';
        S.price = Math.max(0, Math.floor(num(d.price)));
        S.maxOutfits = Math.max(1, Math.floor(num(d.maxOutfits)) || 30);
        S.hasTracker = !!d.hasTracker;
        S.models = d.models && Array.isArray(d.models.names) ? d.models : null;
        S.outfits = normOutfits(d.outfits);
        S.presets = Array.isArray(d.presets) ? d.presets : [];
        S.outfitTab = S.mode === 'wardrobe' ? 'presets' : 'mine';
        S.saving = false;
        S.dialog = null;
        el.modal.hidden = true;
        el.toast.hidden = true;
        lim = d.maxValues || {};
        cur = clone(d.currentClothing);
        if (S.models) entry('model').item = Math.max(1, Math.floor(num(S.models.index)) || 1);
        base = clone(cur);
        pending.clear();

        S.sections = MODE_SECTIONS[S.mode].slice();
        applyText();
        buildRail();
        el.app.hidden = false;
        // restart the slide-in each time
        var shell = document.querySelector('.shell');
        shell.style.animation = 'none';
        void shell.offsetWidth;
        shell.style.animation = '';
        selectSection(S.sections[0]);
        setPreset(0);
        var first = el.railList.querySelector('[aria-selected="true"]');
        if (first) first.focus();
    }

    function closeUi() {
        S.open = false;
        S.saving = false;
        S.dialog = null;
        pending.clear();
        clearTimeout(flushTimer);
        flushTimer = null;
        el.modal.hidden = true;
        el.toast.hidden = true;
        el.app.hidden = true;
        ctls = {};
        el.controls.replaceChildren();
    }

    window.addEventListener('message', function (event) {
        var d = event.data;
        if (!d || typeof d.action !== 'string') return;
        switch (d.action) {
            case 'open':
                open(d);
                break;
            case 'close':
                closeUi();
                break;
            case 'updateMax':
                if (!S.open) return;
                lim = d.maxValues || lim;
                syncAll();
                break;
            case 'setValues':
            case 'ResetValues':
                if (!S.open) return;
                if (d.currentClothing) {
                    var model = cur.model;
                    cur = clone(d.currentClothing);
                    if (model) cur.model = model;
                    if (d.models && S.models) { S.models.index = d.models.index; entry('model').item = d.models.index; }
                    if (d.rebase || d.action === 'ResetValues') {
                        base = clone(cur);
                    }
                }
                syncAll();
                break;
            case 'reloadMyOutfits':
                S.outfits = normOutfits(d.outfits);
                if (S.open && S.section === 'outfits') renderOutfits();
                break;
            case 'toast':
                if (S.open) toast(String(d.message || ''), d.kind);
                break;
            default:
                break; // toggleChange and unknown messages
        }
    });
})();

/* ============================================================
   APEX MAPBUILDER v3, library.js
   Global `A.Library`: the prop drawer (#drawer).
   Catalog + atlas thumbnails, fuzzy search, category chips,
   favourites / recents / collections, paged infinite grid,
   image hover preview, eyedropper, and the pick-a-prop
   request flow used by scatter, array and prefab tools.

   BROWSING NEVER TOUCHES THE GAME ENGINE.
   The catalog is the shipped data (props.json, narrowed by Lua to
   IsModelValid archetypes that are not vehicles / peds / LODs and not
   KVP-blacklisted). The pictures are the sprite atlas that ships with
   the resource (atlas.json + img/atlas/aNN.jpg), pure CSS, zero
   natives. Hovering a card paints a BIG atlas cell in the drawer; it
   does not create an object. The atlas is also the quality signal: a
   model with a shipped photograph is a real, photographable archetype,
   which is what the "WITH PICTURE" filter (on by default) leans on now
   that nothing is spawn-tested at boot.

   The old in-world 3D hover preview still exists, but as an explicit
   opt-in: the "3D PREVIEW" switch in the drawer head, default OFF,
   remembered in localStorage, and only offered when the boot payload
   says the client-side feature is available. While it is ON the
   140 ms-debounced mb:library {op:'hover'} / {op:'hoverStop'} pair
   goes out exactly as before.

   Bus events emitted here are PUBLIC extension hooks, nothing in
   this layer has to subscribe for the drawer to work:
     library:ready · library:open · library:close · library:favs
     library:place · library:eyedropper · library:preview3d
   `library:pick` is the one contract event: tools.js listens to it
   as the second answer path of A.Library.request().
   ============================================================ */
(function (window, document) {
    'use strict';

    var A = window.A;
    if (!A) { return; }

    var PAGE = 90;              /* cards appended per infinite-scroll page */
    var HOVER_MS = 140;         /* dwell before the game spawns the 3D preview prop */
    var RECENT_CAP = 60;

    var LS_FAV = 'mb2_favs';
    var LS_RECENT = 'mb2_recent';
    var LS_COLL = 'mb2_collections';
    var LS_3D = 'mb2_lib_preview3d';      /* opt-in in-world preview */
    var LS_PIC = 'mb2_lib_withpic';       /* "with picture" filter */

    /* ==========================================================
       1. STATE
       ========================================================== */

    var props = [];                       /* authoritative model list */
    var propSet = Object.create(null);
    var atlas = null;                     /* {cw,ch,cols,rows,map:{model:[atlasIdx,cellIdx]}} */
    var imgEnabled = true;
    var loading = false;
    var loaded = false;

    var picMap = Object.create(null);     /* model -> true when the atlas has a cell */
    var picList = [];                     /* props, in catalog order, that have one */
    var withPic = true;                   /* "WITH PICTURE" filter, ON by default */

    var preview3d = false;                /* in-world hover preview, OFF by default */
    var previewAvail = false;             /* boot payload says the client supports it */

    var favs = Object.create(null);
    var recent = [];
    var collections = [];

    var isOpen = false;
    var mode = 'place';                   /* 'place' | 'pick' */
    var pending = null;                   /* {purpose, resolve, cb} */

    /* Custom props: the shared server list of streamed addon models, already
       validated by the Lua side against THIS client's game. Entries are
       {name, by, at, from, valid, why}; the valid ones are also inside
       `props` (Lua merged them into the catalog), the tab shows them all. */
    var customs = [];
    var customSet = Object.create(null);
    var scanResult = null;                /* last mb:custom scan answer */
    var scanBusy = false;
    var customEnabled = true;             /* Config.customProps.enabled, via boot */

    var tab = 'all';                      /* all | fav | recent | coll | custom */
    var activeColl = null;                /* collection id while browsing one */
    var cat = 'all';
    var query = '';
    var catsOpen = false;

    var list = [];                        /* current filtered result */
    var shown = 0;

    var hoverModel = null;
    var hoverTimer = null;
    var hoverSent = false;

    /* dom refs, built once */
    var elHead = null, elBody = null, elDrawer = null;
    var elCount = null, elPick = null, elPickTxt = null;
    var elInput = null, elClear = null, elTabs = null, elCats = null;
    var elGrid = null, elMore = null, elEmpty = null, elColl = null, elCollHead = null;
    var elCustom = null;
    var elFilters = null, elPicChip = null, elPicN = null, elTally = null, el3d = null, el3dS = null;
    var menu = null;

    /* ==========================================================
       2. PERSISTENCE
       ========================================================== */

    function loadPrefs() {
        /* Both browse switches are local taste, not map data, localStorage
           only, so nothing here can ever reach the game. */
        withPic = A.store.get(LS_PIC, true) !== false;
        preview3d = A.store.get(LS_3D, false) === true;

        var f = A.store.get(LS_FAV, []);
        if (Array.isArray(f)) { f.forEach(function (m) { favs[m] = true; }); }

        var r = A.store.get(LS_RECENT, []);
        recent = Array.isArray(r) ? r.filter(function (m) { return typeof m === 'string'; }).slice(0, RECENT_CAP) : [];

        var c = A.store.get(LS_COLL, []);
        collections = [];
        if (Array.isArray(c)) {
            c.forEach(function (s) {
                if (!s || typeof s.name !== 'string') { return; }
                collections.push({
                    id: s.id || A.uid('coll'),
                    name: s.name,
                    models: Array.isArray(s.models) ? s.models.slice() : []
                });
            });
        }
    }

    function saveFavs() {
        A.store.set(LS_FAV, Object.keys(favs).filter(function (m) { return favs[m]; }));
    }
    function saveRecent() { A.store.set(LS_RECENT, recent); }
    function saveColl() { A.store.set(LS_COLL, collections); }

    function pushRecent(model) {
        if (!model) { return; }
        var i = recent.indexOf(model);
        if (i >= 0) { recent.splice(i, 1); }
        recent.unshift(model);
        if (recent.length > RECENT_CAP) { recent.length = RECENT_CAP; }
        saveRecent();
        if (isOpen && tab === 'recent') { render(); }
    }

    function collById(id) {
        for (var i = 0; i < collections.length; i++) {
            if (collections[i].id === id) { return collections[i]; }
        }
        return null;
    }

    /* ==========================================================
       3. CATEGORISER
       v1's prefix heuristics, the ordering is load-bearing:
       whole structures win over furniture, generic interiors last.
       ========================================================== */

    var CATS = [
        ['build', 'Structures'], ['home', 'Interior'], ['veg', 'Nature'], ['bench', 'Seating'],
        ['table', 'Tables'], ['bed', 'Beds'], ['storage', 'Storage'], ['kitchen', 'Kitchen'],
        ['bath', 'Bathroom'], ['electro', 'Tech'], ['light', 'Lighting'], ['sign', 'Signage'],
        ['barrier', 'Barriers'], ['cone', 'Street'], ['box', 'Containers'], ['fence', 'Fences'],
        ['door', 'Doors'], ['wall', 'Walls'], ['food', 'Food'], ['money', 'Valuables'],
        ['weapon', 'Military'], ['sport', 'Sports'], ['tool', 'Tools'], ['industry', 'Industrial'],
        ['trash', 'Junk'], ['deco', 'Decor'], ['misc', 'Misc']
    ];

    var CAT_LABEL = Object.create(null);
    CATS.forEach(function (c) { CAT_LABEL[c[0]] = c[1]; });

    var catCache = Object.create(null);
    var catCount = Object.create(null);

    function catOf(n) {
        var hit = catCache[n];
        if (hit) { return hit; }
        hit = classify(n);
        catCache[n] = hit;
        return hit;
    }

    function classify(n) {
        if (/lf_house|(^|_)house[_0-9]|farmhouse|outhouse|boathouse|mansion|(^|_)shed[_0-9]?|garage(?!_wall|_plug|door)|(^|_)cabin|shack(?!_door|_window)|facade|building|_bldg|(^|_)barn|warehouse(?!troll|_shelf|trolley)|hangar|gazebo|conservat|portacabin|porta_cab|kiosk|watchtower|(^|_)hut[_0-9]/.test(n)) { return 'build'; }
        if (/veg|tree|bush|plant|flower|grass|palm|hedge|cactus|log_/.test(n)) { return 'veg'; }
        if (/bench|chair|seat|sofa|couch|stool/.test(n)) { return 'bench'; }
        if (/bed_|bed$|mattress|bunk|hammock/.test(n)) { return 'bed'; }
        if (/table|desk/.test(n)) { return 'table'; }
        if (/wardrobe|cabinet|drawer|shelf|shelving|locker|cupboard|bookcase|bookshelf|chest/.test(n)) { return 'storage'; }
        if (/fridge|freezer|oven|cooker|microwave|kettle|toaster|saucepan|kitchen|grill|bbq/.test(n)) { return 'kitchen'; }
        if (/bath|toilet|shower|urinal|soap|towel|basin|washer/.test(n)) { return 'bath'; }
        if (/(^|_)tv|telly|monitor|laptop|computer|console|phone|radio|speaker|camera|screen|keyboard|arcade|(^|_)mic|projector|headphone|router/.test(n)) { return 'electro'; }
        if (/light|lamp|neon|spot|chandelier|lantern|torch/.test(n)) { return 'light'; }
        if (/sign|billboard|poster|banner|hoarding/.test(n)) { return 'sign'; }
        if (/barrier|bollard|roadblock|barricade/.test(n)) { return 'barrier'; }
        if (/cone|road|street|traffic|parking|kerb|curb/.test(n)) { return 'cone'; }
        if (/box|crate|pallet|container|package|carton|sack/.test(n)) { return 'box'; }
        if (/fence|railing|chainlink|hh_rail/.test(n)) { return 'fence'; }
        if (/gate|door/.test(n)) { return 'door'; }
        if (/wall|window|roof|pillar|column|girder/.test(n)) { return 'wall'; }
        if (/food|burger|pizza|drink|bottle|cup|beer|wine|champ|donut|hotdog|taco|coffee|soda|snack|candy|fruit|orange|apple|banana|bread|cheese|meat|fish_|egg/.test(n)) { return 'food'; }
        if (/money|cash|gold|diamond|jewel|ingot|coke|meth|weed_|drug|bong|poker|chip/.test(n)) { return 'money'; }
        if (/gun|rifle|pistol|ammo|grenade|military|missile|bomb|army|bullet|holster/.test(n)) { return 'weapon'; }
        if (/gym|weight|dumbbell|barbell|golf|tennis|surf|skate|bmx|dart|basketball|football|soccer|boxing|yoga/.test(n)) { return 'sport'; }
        if (/tool|hammer|drill|wrench|spanner|(^|_)saw|ladder|screwdriver|shovel|rake|axe/.test(n)) { return 'tool'; }
        if (/pipe|machine|generator|engine|tank_|barrel|drum|valve|crane|winch|compressor|elecbox|transformer|vent_|pump/.test(n)) { return 'industry'; }
        if (/trash|rubbish|garbage|bin_|bin$|junk|litter|dump|skip_|debris/.test(n)) { return 'trash'; }
        if (/vase|picture|paint|rug_|carpet|ornament|statue|sculpture|candle|trophy|art_|frame|curtain|cushion|teddy|toy/.test(n)) { return 'deco'; }
        if (/apa_mp_h_|v_res_|p_res_|_apart|apartment|_home|hh_prop|domestic|v_ilev_/.test(n)) { return 'home'; }
        return 'misc';
    }

    /* One pass over the catalog: which models the atlas can photograph, then
       the per-category tallies over whatever universe the filter leaves. */
    function recount() {
        var i, m, ready = atlasReady();

        picMap = Object.create(null);
        picList = [];
        if (ready) {
            for (i = 0; i < props.length; i++) {
                m = props[i];
                if (atlasCell(m)) { picMap[m] = true; picList.push(m); }
            }
            /* Custom props never have an atlas cell, and hiding one behind
               the "with picture" filter seconds after the user registered it
               reads as "adding did not work". They ride the same exemption
               the curated tabs get: the user already vouched for them. */
            for (i = 0; i < customs.length; i++) {
                m = customs[i] && customs[i].name;
                if (m && propSet[m] && !picMap[m]) { picMap[m] = true; picList.push(m); }
            }
        }

        var uni = universe();
        catCount = Object.create(null);
        for (i = 0; i < uni.length; i++) {
            var c = catOf(uni[i]);
            catCount[c] = (catCount[c] || 0) + 1;
        }
    }

    /* ==========================================================
       4. THUMBNAIL ATLAS
       Every prop picture ships packed into img/atlas/aNN.jpg;
       atlas.json maps a model to [atlasIndex, cellIndex] and the
       cell is shown as a CSS background on a .pimg div.
       This is the ONLY picture source: no engine call, no network,
       no spawned entity, a card and its big hover preview are both
       just a background-position on a JPEG that already shipped.
       ========================================================== */

    function pad2(v) {
        var s = String(v);
        return s.length < 2 ? '0' + s : s;
    }

    function atlasReady() { return !!(imgEnabled && atlas && atlas.map); }

    function atlasCell(model) {
        if (!atlasReady()) { return null; }
        return atlas.map[model] || atlas.map[String(model).toLowerCase()] || null;
    }

    function hasPic(model) { return !!picMap[model]; }

    function atlasStyle(model) {
        var m = atlasCell(model);
        if (!m) { return null; }
        var cols = atlas.cols || 1, rows = atlas.rows || 1;
        var col = m[1] % cols, row = Math.floor(m[1] / cols);
        return {
            /* the atlas declares its own file type, the transparent WebP
               set says "webp", the legacy sky-background JPEGs say nothing */
            image: 'url("img/atlas/a' + pad2(m[0]) + '.' + (atlas.ext || 'jpg') + '")',
            size: (cols * 100) + '% ' + (rows * 100) + '%',
            pos: (cols > 1 ? (col / (cols - 1)) * 100 : 0) + '% ' + (rows > 1 ? (row / (rows - 1)) * 100 : 0) + '%'
        };
    }

    /* The filter is inert until the atlas is actually in hand, a failed or
       disabled atlas must never leave the user staring at an empty grid. */
    function picFilterOn() { return withPic && atlasReady() && picList.length > 0; }

    /* The catalog as the ALL tab sees it. Curated lists (favourites, recents,
       collections) deliberately bypass the filter: the user already vouched
       for those models, so a missing photograph must not hide them. */
    function universe() { return picFilterOn() ? picList : props; }

    function browsable() { return universe().length; }

    /* Two-letter tile for props the atlas does not cover. */
    function initialsOf(model) {
        var pretty = A.fmt.name(model).replace(/[^a-z0-9 ]/gi, '').trim();
        var src = pretty || String(model || '');
        var word = src.split(' ')[0] || src;
        return word.substr(0, 2).toUpperCase() || '??';
    }

    /* ==========================================================
       5. DATA LOADING
       ========================================================== */

    function ensureData() {
        if (loaded || loading) { return; }
        loading = true;

        fetch('props.json').then(function (r) { return r.json(); }).then(function (j) {
            if (!props.length) { setProps((j && j.props) || []); }
        }).catch(function () {
            /* the catalog push from Lua is authoritative anyway */
        }).then(function () {
            loading = false;
            loaded = true;
        });

        if (imgEnabled && !atlas) {
            fetch('atlas.json').then(function (r) { return r.json(); }).then(function (j) {
                atlas = j || null;
                /* the atlas landing changes what "with picture" means, the
                   counts, the chips and the grid all have to be redone */
                recount();
                paintTally();
                if (isOpen) { render(); }
            }).catch(function () { atlas = null; });
        }
    }

    function setProps(names) {
        props = Array.isArray(names) ? names.slice() : [];
        propSet = Object.create(null);
        for (var i = 0; i < props.length; i++) { propSet[props[i]] = true; }
        recount();
        paintTally();
        if (isOpen) { render(); }
    }

    /* ==========================================================
       6. FILTERING
       ========================================================== */

    function baseList() {
        var i, out;
        if (tab === 'fav') {
            out = [];
            for (i = 0; i < props.length; i++) { if (favs[props[i]]) { out.push(props[i]); } }
            return out;
        }
        if (tab === 'recent') {
            out = [];
            for (i = 0; i < recent.length; i++) { if (propSet[recent[i]]) { out.push(recent[i]); } }
            return out;
        }
        if (tab === 'coll') {
            var c = collById(activeColl);
            if (!c) { return []; }
            out = [];
            for (i = 0; i < c.models.length; i++) { if (propSet[c.models[i]]) { out.push(c.models[i]); } }
            return out;
        }
        return universe();
    }

    function compute() {
        var src = baseList(), out = [], i, n;

        if (cat !== 'all') {
            for (i = 0; i < src.length; i++) {
                if (catOf(src[i]) === cat) { out.push(src[i]); }
            }
            src = out;
        }

        if (!query) { return src; }

        var scored = [];
        for (i = 0; i < src.length; i++) {
            n = src[i];
            var s = A.fuzzy(query, n);
            if (s >= 0) { scored.push([n, s]); }
        }
        scored.sort(function (a, b) { return b[1] - a[1]; });
        out = [];
        for (i = 0; i < scored.length; i++) { out.push(scored[i][0]); }
        return out;
    }

    /* ==========================================================
       7. SHELL MARKUP (built once)
       ========================================================== */

    function build() {
        elDrawer = A.$('#drawer');
        elHead = A.$('#drawer-head');
        elBody = A.$('#drawer-body');
        if (!elDrawer || !elHead || !elBody) { return false; }

        A.clear(elHead);
        A.clear(elBody);

        /* ── head: title bar ─────────────────────────────── */
        var elTitle = A.el('span', { cls: 'dr-t u-mono', text: 'PROP LIBRARY' });
        elCount = A.el('span', { cls: 'dr-n u-mono', text: '0' });
        var xBtn = A.el('button', {
            cls: 'dr-x', attrs: { type: 'button', 'aria-label': 'Close library' },
            title: 'Close library', html: A.icon('x', 14),
            on: { click: function () { close(); } }
        });
        elHead.appendChild(A.el('div', { cls: 'dr-bar' }, [elTitle, elCount, xBtn]));

        /* ── head: pick-mode banner ──────────────────────── */
        elPickTxt = A.el('span', { cls: 'dr-pick-t u-mono', text: 'PICKING' });
        elPick = A.el('div', { cls: 'dr-pick u-hidden' }, [
            A.el('span', { cls: 'dr-pick-i', html: A.icon('crosshair', 13) }),
            elPickTxt,
            A.kbd('ESC'),
            A.el('button', {
                cls: 'dr-pick-x', attrs: { type: 'button' }, title: 'Cancel picking',
                html: A.icon('x', 12),
                on: { click: function () { cancelPick(); } }
            })
        ]);
        elHead.appendChild(elPick);

        /* ── head: search ────────────────────────────────── */
        elInput = A.el('input', {
            cls: 'dr-in u-mono',
            attrs: {
                type: 'text', spellcheck: 'false', autocomplete: 'off',
                placeholder: 'Search props', 'aria-label': 'Search props'
            }
        });
        elClear = A.el('button', {
            cls: 'dr-clear u-hidden', attrs: { type: 'button' }, title: 'Clear search',
            html: A.icon('x', 12),
            on: { click: function () { elInput.value = ''; query = ''; elClear.classList.add('u-hidden'); render(); elInput.focus(); } }
        });
        var runSearch = A.debounce(function () {
            query = elInput.value.trim().toLowerCase();
            elClear.classList.toggle('u-hidden', !query);
            render();
        }, 90);
        elInput.addEventListener('input', runSearch);
        elInput.addEventListener('keydown', onSearchKey);
        elHead.appendChild(A.el('div', { cls: 'dr-find' }, [
            A.el('span', { cls: 'dr-find-i', html: A.icon('search', 13) }),
            elInput, elClear
        ]));

        /* ── head: tabs ──────────────────────────────────── */
        elTabs = A.seg({
            cls: 'dr-tabs',
            value: tab,
            options: [
                { v: 'all', label: 'ALL', title: 'Every prop in the catalog' },
                { v: 'fav', label: 'FAVOURITES', title: 'Starred props' },
                { v: 'recent', label: 'RECENT', title: 'Recently placed props' },
                { v: 'coll', label: 'COLLECTIONS', title: 'Your named prop sets' }
            ].concat(customEnabled
                ? [{ v: 'custom', label: 'CUSTOM', title: 'Streamed addon props you registered' }]
                : []),
            onChange: function (v) {
                tab = v;
                if (v !== 'coll') { activeColl = null; }
                render();
            }
        });
        elHead.appendChild(elTabs);

        /* ── head: actions ───────────────────────────────── */
        elHead.appendChild(A.el('div', { cls: 'dr-acts' }, [
            A.btn({
                label: 'EYEDROPPER', icon: 'pipette', kind: 'ghost', cls: 'dr-eye',
                title: 'Point at any world prop to adopt its model',
                onClick: function () { eyedropper(); }
            }),
            A.btn({
                label: 'NEW SET', icon: 'plus', kind: 'quiet', cls: 'dr-newset',
                title: 'Create a collection',
                onClick: function () { newCollection(); }
            })
        ]));

        /* ── head: browse filters ────────────────────────── */
        buildFilters();

        /* ── head: category chips ────────────────────────── */
        elCats = A.el('div', { cls: 'dr-cats' });
        elHead.appendChild(elCats);

        /* ── body ────────────────────────────────────────── */
        elCollHead = A.el('div', { cls: 'coll-head u-hidden' });
        elColl = A.el('div', { cls: 'coll-list u-hidden' });
        elCustom = A.el('div', { cls: 'cst u-hidden' });
        elGrid = A.el('div', { cls: 'lib-grid' });
        elEmpty = A.el('div', { cls: 'lib-empty u-hidden' });
        elMore = A.el('div', { cls: 'lib-more u-mono' });
        elBody.appendChild(elCollHead);
        elBody.appendChild(elColl);
        elBody.appendChild(elCustom);
        elBody.appendChild(elGrid);
        elBody.appendChild(elEmpty);
        elBody.appendChild(elMore);

        elGrid.addEventListener('click', onGridClick);
        elGrid.addEventListener('mouseover', onGridOver);
        elGrid.addEventListener('mouseout', onGridOut);
        elGrid.addEventListener('focusin', onGridFocus);
        elGrid.addEventListener('focusout', onGridBlur);
        elGrid.addEventListener('keydown', onGridKey);
        elDrawer.addEventListener('scroll', onScroll, true);

        return true;
    }

    /* ── head: "WITH PICTURE" + "3D PREVIEW" ─────────────────
       Two switches that decide what browsing costs. The first is pure
       data (does the shipped atlas know this model?); the second is the
       only thing in the drawer that can still reach the engine, which is
       why it is off until someone asks for it. */

    function buildFilters() {
        elPicN = A.el('span', { cls: 'dr-filt-n', text: '0' });
        elPicChip = A.el('button', {
            cls: 'dr-filt u-mono',
            attrs: { type: 'button', role: 'switch', 'data-filt': 'pic' },
            on: { click: function () { setWithPic(!withPic); } }
        }, [
            A.el('span', { cls: 'dr-filt-i', html: A.icon('camera', 12) }),
            A.el('span', { cls: 'dr-filt-l', text: 'WITH PICTURE' }),
            elPicN
        ]);

        elFilters = A.el('div', { cls: 'dr-filters' }, [elPicChip]);

        /* The in-world preview button only exists when the client says the
           feature is there, no dead switch for a capability that is not
           compiled in. */
        if (previewAvail) {
            el3dS = A.el('span', { cls: 'dr-3d-s', text: 'OFF' });
            el3d = A.el('button', {
                cls: 'dr-3d u-mono',
                attrs: { type: 'button', role: 'switch' },
                on: { click: function () { setPreview3d(!preview3d); } }
            }, [
                A.el('span', { cls: 'dr-3d-i', html: A.icon('cube', 12) }),
                A.el('span', { cls: 'dr-3d-l', text: '3D PREVIEW' }),
                el3dS
            ]);
            elFilters.appendChild(el3d);
        }

        elTally = A.el('div', { cls: 'dr-tally u-mono', text: '' });
        elFilters.appendChild(elTally);
        elHead.appendChild(elFilters);
        paintFilters();
    }

    function paintFilters() {
        if (elPicChip) {
            var live = picFilterOn();
            var curated = (tab !== 'all');
            elPicChip.classList.toggle('on', withPic);
            /* honest state: the switch is remembered, but it does nothing on a
               curated tab or before the atlas is in hand */
            elPicChip.classList.toggle('na', withPic && (curated || !live));
            elPicChip.setAttribute('aria-checked', withPic ? 'true' : 'false');
            elPicChip.title = !atlasReady()
                ? 'Prop pictures are unavailable, the filter is inactive'
                : (curated
                    ? 'Favourites, recents and collections always show every prop'
                    : (withPic
                        ? 'Showing only props the shipped atlas has a photograph of, click to see the whole catalog'
                        : 'Showing the whole catalog, click to keep only props with a picture'));
            if (elPicN) { elPicN.textContent = A.fmt.int(picList.length); }
        }
        if (el3d) {
            el3d.classList.toggle('on', preview3d);
            el3d.setAttribute('aria-checked', preview3d ? 'true' : 'false');
            el3d.title = preview3d
                ? 'Hovering a card also spawns the real prop in front of the camera, click to stop'
                : 'Hover shows the shipped picture only. Click to also spawn the real prop in the world.';
            if (el3dS) { el3dS.textContent = preview3d ? 'ON' : 'OFF'; }
        }
        paintTally();
    }

    /* "8 412 of 12 788 props", the real numbers, never a rounded promise. */
    function paintTally() {
        var total = props.length;
        var pics = picList.length;
        if (elTally) {
            /* ⚠ A.tf, not string concatenation. These carry numbers, so the
               finished sentence can never be a dictionary key; the TEMPLATE is
               the key and the values are substituted after the lookup. Built
               with + they stayed English in every language. */
            var txt = '';
            if (!total) { txt = A.t('CATALOG LOADING'); }
            else if (picFilterOn() && tab === 'all') {
                txt = A.tf('%s OF %s PROPS', A.fmt.int(pics), A.fmt.int(total));
            } else if (atlasReady() && pics) {
                txt = A.tf('%s PROPS · %s WITH A PICTURE', A.fmt.int(total), A.fmt.int(pics));
            } else {
                txt = A.tf('%s PROPS', A.fmt.int(total));
            }
            elTally.textContent = txt;
        }
        if (elInput) {
            elInput.placeholder = A.tf('Search %s props', A.fmt.int(browsable()));
        }
    }

    function setWithPic(on) {
        withPic = !!on;
        A.store.set(LS_PIC, withPic);
        recount();
        if (isOpen) { render(); } else { paintFilters(); }
    }

    function onSearchKey(e) {
        if (e.key === 'Escape') {
            if (elInput.value) {
                elInput.value = ''; query = ''; elClear.classList.add('u-hidden'); render();
            } else if (pending) {
                cancelPick();
            } else {
                close();
            }
            e.preventDefault();
        } else if (e.key === 'Enter') {
            if (list.length) { choose(list[0]); }
            e.preventDefault();
        }
        e.stopPropagation();
    }

    /* ==========================================================
       8. RENDER
       ========================================================== */

    function render() {
        if (!elGrid) { return; }
        paintFilters();
        renderCats();

        var showCollIndex = (tab === 'coll' && !activeColl);
        var showCustom = (tab === 'custom');
        elCats.classList.toggle('u-hidden', showCollIndex || showCustom);
        if (elFilters) { elFilters.classList.toggle('u-hidden', showCollIndex || showCustom); }
        elCollHead.classList.toggle('u-hidden', tab !== 'coll');
        elColl.classList.toggle('u-hidden', !showCollIndex);
        if (elCustom) { elCustom.classList.toggle('u-hidden', !showCustom); }
        elGrid.classList.toggle('u-hidden', showCollIndex || showCustom);

        if (tab === 'coll') { renderCollHead(); }
        if (showCollIndex) {
            renderCollections();
            list = [];
            shown = 0;
            elMore.textContent = collections.length
                ? A.fmt.int(collections.length) + ' COLLECTION' + (collections.length === 1 ? '' : 'S')
                : '';
            elEmpty.classList.add('u-hidden');
            elCount.textContent = A.fmt.int(collections.length);
            return;
        }
        if (showCustom) {
            renderCustom();
            list = [];
            shown = 0;
            elMore.textContent = '';
            elEmpty.classList.add('u-hidden');
            elCount.textContent = A.fmt.int(customs.length);
            return;
        }

        list = compute();
        shown = 0;
        A.clear(elGrid);
        if (elBody) { elBody.scrollTop = 0; }
        appendPage();
        paintCount(list.length);
        renderEmpty();
    }

    function paintCount(n) {
        if (!elCount) { return; }
        var total = (tab === 'all') ? browsable() : props.length;
        elCount.textContent = (n === total || !total)
            ? A.fmt.int(n)
            : A.fmt.int(n) + ' / ' + A.fmt.int(total);
    }

    function renderEmpty() {
        var empty = list.length === 0;
        elEmpty.classList.toggle('u-hidden', !empty);
        if (!empty) { return; }
        A.clear(elEmpty);
        var msg = 'NO PROPS MATCH';
        var hint = 'Clear the search or pick another category.';
        var offer = picFilterOn() && tab === 'all';
        if (tab === 'fav' && !query && cat === 'all') {
            msg = 'NO FAVOURITES YET';
            hint = 'Star a prop from its card to keep it here.';
        } else if (tab === 'recent' && !query && cat === 'all') {
            msg = 'NOTHING PLACED YET';
            hint = 'Props you place show up here automatically.';
        } else if (tab === 'coll') {
            msg = 'THIS SET IS EMPTY';
            hint = 'Use a card menu to add props to this collection.';
        } else if (!props.length) {
            msg = 'CATALOG LOADING';
            hint = 'Reading the shipped prop list.';
            offer = false;
        }
        elEmpty.appendChild(A.el('div', { cls: 'lib-empty-t u-mono', text: msg }));
        elEmpty.appendChild(A.el('div', { cls: 'lib-empty-h', text: hint }));
        /* The commonest reason for an empty ALL grid is now the picture
           filter, so hand the user the way out instead of a dead end. */
        if (offer) {
            elEmpty.appendChild(A.btn({
                label: 'SHOW PROPS WITHOUT A PICTURE', icon: 'eye', kind: 'ghost',
                cls: 'lib-empty-b',
                onClick: function () { setWithPic(false); }
            }));
        }
    }

    /* ── category chips ──────────────────────────────────── */

    function renderCats() {
        A.clear(elCats);

        var avail = [];
        CATS.forEach(function (c) {
            if (catCount[c[0]]) { avail.push({ id: c[0], label: c[1], n: catCount[c[0]] }); }
        });
        avail.sort(function (a, b) { return b.n - a.n; });

        elCats.appendChild(catChip('all', 'All', (tab === 'all') ? browsable() : props.length));
        var limit = catsOpen ? avail.length : 9;
        var hidden = 0;
        avail.forEach(function (c, i) {
            if (i < limit || cat === c.id) { elCats.appendChild(catChip(c.id, c.label, c.n)); }
            else { hidden += 1; }
        });

        if (hidden > 0 || catsOpen) {
            var lab = catsOpen ? 'LESS' : '+' + hidden;
            elCats.appendChild(A.el('button', {
                cls: 'cat cat-more u-mono',
                attrs: { type: 'button' },
                title: catsOpen ? 'Show fewer categories' : 'Show all categories',
                html: A.icon(catsOpen ? 'chevron-up' : 'chevron-down', 11) + '<span>' + A.esc(lab) + '</span>',
                on: { click: function () { catsOpen = !catsOpen; renderCats(); } }
            }));
        }
    }

    function catChip(id, label, n) {
        return A.el('button', {
            cls: 'cat u-mono' + (cat === id ? ' active' : ''),
            attrs: { type: 'button', 'data-cat': id },
            title: label + ' · ' + A.fmt.int(n) + ' props',
            on: {
                click: function () {
                    cat = (cat === id && id !== 'all') ? 'all' : id;
                    render();
                }
            }
        }, [
            A.el('span', { cls: 'cat-l', text: label }),
            A.el('span', { cls: 'cat-n', text: A.fmt.int(n) })
        ]);
    }

    /* ── collections index ───────────────────────────────── */

    function renderCollHead() {
        A.clear(elCollHead);
        if (activeColl) {
            var c = collById(activeColl);
            elCollHead.appendChild(A.el('button', {
                cls: 'coll-back u-mono', attrs: { type: 'button' },
                html: A.icon('chevron-left', 12) + '<span>ALL SETS</span>',
                on: { click: function () { activeColl = null; render(); } }
            }));
            elCollHead.appendChild(A.el('span', {
                cls: 'coll-name u-mono', text: c ? c.name.toUpperCase() : ', '
            }));
        } else {
            elCollHead.appendChild(A.el('span', {
                cls: 'coll-name u-mono', text: 'NAMED PROP SETS'
            }));
            elCollHead.appendChild(A.btn({
                label: 'NEW', icon: 'plus', kind: 'quiet',
                onClick: function () { newCollection(); }
            }));
        }
    }

    function renderCollections() {
        A.clear(elColl);
        if (!collections.length) {
            elColl.appendChild(A.el('div', { cls: 'coll-none' }, [
                A.el('div', { cls: 'lib-empty-t u-mono', text: 'NO COLLECTIONS' }),
                A.el('div', { cls: 'lib-empty-h', text: 'Group the props you use together, a gas-station kit, a forest kit, and reach them in one click.' })
            ]));
            return;
        }
        collections.forEach(function (c) {
            var row = A.el('div', { cls: 'crow', attrs: { 'data-id': c.id } }, [
                A.el('span', { cls: 'crow-n', text: c.name }),
                A.el('span', { cls: 'crow-c u-mono', text: A.fmt.int(c.models.length) }),
                A.el('div', { cls: 'crow-a' }, [
                    iconBtn('gear', 'Rename collection', function (e) {
                        e.stopPropagation();
                        renameCollection(c.id);
                    }),
                    iconBtn('trash', 'Delete collection', function (e) {
                        e.stopPropagation();
                        deleteCollection(c.id);
                    })
                ])
            ]);
            row.addEventListener('click', function () { activeColl = c.id; render(); });
            elColl.appendChild(row);
        });
    }

    function iconBtn(icon, title, onClick) {
        return A.el('button', {
            cls: 'ibtn', attrs: { type: 'button', 'aria-label': title }, title: title,
            html: A.icon(icon, 13), on: { click: onClick }
        });
    }

    /* ── custom props tab ────────────────────────────────────
       Streamed addon models, registered by pasting names or by scanning
       another resource's stream/ folder. The list is SHARED (it lives on
       the server); validity is per client — an addon model only answers
       while the resource streaming it is started — so every row wears its
       own state instead of quietly disappearing. Valid entries are also
       inside `props` (Lua merged them into the catalog), which is what
       makes them ordinary, searchable, placeable props everywhere else. */

    function customAdd(names, from) {
        A.send('mb:custom', { op: 'add', names: names, from: from || null });
    }

    function renderCustom() {
        if (!elCustom) { return; }
        A.clear(elCustom);

        elCustom.appendChild(A.el('div', {
            cls: 'cst-intro',
            text: 'Props streamed by this server (addon .ydr / .yft models) are not in the shipped catalog. Register them here and they become normal, searchable, placeable props in every tab.'
        }));

        /* ── add by name ── */
        var box = A.el('textarea', {
            cls: 'cst-in u-mono',
            attrs: {
                rows: '3', spellcheck: 'false',
                /* attrs are not auto-translated the way text/title are */
                placeholder: A.t('model names, one per line or separated by commas')
            }
        });
        box.addEventListener('keydown', function (e) { e.stopPropagation(); });
        elCustom.appendChild(A.el('div', { cls: 'cst-sec' }, [
            A.el('div', { cls: 'cst-t u-mono', text: 'ADD BY NAME' }),
            box,
            A.el('div', { cls: 'cst-row-r' }, [
                A.btn({
                    label: 'ADD PROPS', icon: 'plus', kind: 'primary',
                    onClick: function () {
                        var names = box.value.split(/[\s,;]+/).filter(function (s) { return !!s; });
                        if (!names.length) { A.toast('Type at least one model name first', 'warn'); box.focus(); return; }
                        customAdd(names, null);
                        box.value = '';
                    }
                })
            ])
        ]));

        /* ── import from a resource ── */
        var resIn = A.el('input', {
            cls: 'cst-res u-mono',
            attrs: { type: 'text', spellcheck: 'false', placeholder: A.t('resource name, e.g. my_props') }
        });
        function doScan() {
            var r = resIn.value.trim();
            if (!r) { A.toast('Type the resource name to scan', 'warn'); resIn.focus(); return; }
            scanBusy = true;
            scanResult = null;
            A.send('mb:custom', { op: 'scan', resource: r });
            renderCustom();
        }
        resIn.addEventListener('keydown', function (e) {
            e.stopPropagation();
            if (e.key === 'Enter') { doScan(); }
        });
        var scanSec = A.el('div', { cls: 'cst-sec' }, [
            A.el('div', { cls: 'cst-t u-mono', text: 'IMPORT FROM A RESOURCE' }),
            A.el('div', { cls: 'cst-hint', text: 'Reads that resource\'s stream/ folder on the server; every .ydr / .yft filename is a model name. Only models that actually load on your game are offered.' }),
            A.el('div', { cls: 'cst-row' }, [
                resIn,
                A.btn({ label: 'SCAN', icon: 'search', kind: 'ghost', onClick: doScan })
            ])
        ]);

        if (scanBusy) {
            scanSec.appendChild(A.el('div', { cls: 'cst-scan u-mono', text: 'SCANNING…' }));
        } else if (scanResult) {
            var sr = scanResult;
            var out = A.el('div', { cls: 'cst-scan' });
            if (sr.error) {
                out.appendChild(A.el('div', { cls: 'cst-err', text: 'The scan failed:' }));
                out.appendChild(A.el('div', { cls: 'cst-err u-mono', text: String(sr.error), raw: true }));
            } else {
                var found = Array.isArray(sr.found) ? sr.found : [];
                out.appendChild(A.el('div', {
                    cls: 'cst-scan-t u-mono', raw: true,
                    text: A.tf('%s NEW · %s ALREADY KNOWN · %s NOT PLACEABLE',
                        A.fmt.int(found.length), A.fmt.int(sr.existing || 0), A.fmt.int(sr.invalid || 0))
                }));
                if (found.length) {
                    var chips = A.el('div', { cls: 'cst-chips' });
                    found.slice(0, 40).forEach(function (n) {
                        chips.appendChild(A.el('span', { cls: 'cst-chip u-mono', text: n, raw: true }));
                    });
                    if (found.length > 40) {
                        chips.appendChild(A.el('span', {
                            cls: 'cst-chip more u-mono', raw: true,
                            text: '+' + A.fmt.int(found.length - 40)
                        }));
                    }
                    out.appendChild(chips);
                    out.appendChild(A.el('div', { cls: 'cst-row-r' }, [
                        A.btn({
                            label: 'ADD THEM ALL', icon: 'plus', kind: 'primary',
                            onClick: function () {
                                customAdd(found, sr.resource);
                                scanResult = null;
                                renderCustom();
                            }
                        })
                    ]));
                } else {
                    out.appendChild(A.el('div', { cls: 'cst-hint', text: 'Nothing new to add from that resource.' }));
                }
            }
            scanSec.appendChild(out);
        }
        elCustom.appendChild(scanSec);

        /* ── the registered list ── */
        elCustom.appendChild(A.el('div', { cls: 'cst-list-h' }, [
            A.el('div', { cls: 'cst-t u-mono', raw: true, text: A.tf('REGISTERED · %s', A.fmt.int(customs.length)) }),
            A.btn({
                label: 'REFRESH', icon: 'refresh', kind: 'quiet',
                title: 'Re-check every entry against the game (after starting a stream resource)',
                onClick: function () { A.send('mb:custom', { op: 'list' }); }
            })
        ]));

        var listHost = A.el('div', { cls: 'cst-list' });
        if (!customs.length) {
            listHost.appendChild(A.el('div', { cls: 'cst-none' }, [
                A.el('div', { cls: 'lib-empty-t u-mono', text: 'NO CUSTOM PROPS YET' }),
                A.el('div', { cls: 'lib-empty-h', text: 'Paste model names above, or scan a resource that streams them.' })
            ]));
        }
        customs.forEach(function (e) {
            if (!e || !e.name) { return; }
            var ok = e.valid === true;

            var sub = A.el('div', { cls: 'cst-p-s' });
            if (!ok) {
                sub.appendChild(A.el('span', {
                    cls: 'cst-why',
                    text: e.why === 'not streamed'
                        ? 'NOT STREAMED — start the resource that provides it'
                        : 'NOT PLACEABLE ON THIS BUILD'
                }));
            }
            if (e.from && e.from !== 'manual') {
                sub.appendChild(A.el('span', { cls: 'cst-from u-mono', text: String(e.from), raw: true }));
            }

            var row = A.el('div', {
                cls: 'cst-prop' + (ok ? '' : ' off'),
                attrs: { 'data-model': e.name },
                title: ok ? 'Click to place this prop' : undefined
            }, [
                A.el('span', { cls: 'cst-dot' + (ok ? ' ok' : '') }),
                A.el('div', { cls: 'cst-p-main' }, [
                    A.el('div', { cls: 'cst-p-n u-mono', text: e.name, raw: true }),
                    sub
                ]),
                A.el('div', { cls: 'cst-p-a' }, [
                    iconBtn('copy', 'Copy model name', function (ev) {
                        ev.stopPropagation();
                        copyText(e.name);
                    }),
                    iconBtn('trash', 'Remove from the shared list', function (ev) {
                        ev.stopPropagation();
                        /* whole, static sentence: the NUI translates by exact
                           lookup, a name spliced into it would never match */
                        A.confirm('Remove custom prop', 'Remove it from the shared list for every builder? Objects already placed with it stay in the map.').then(function (yes) {
                            if (yes) { A.send('mb:custom', { op: 'remove', name: e.name }); }
                        });
                    })
                ])
            ]);
            if (ok) {
                row.addEventListener('click', function (ev) {
                    if (ev.target.closest && ev.target.closest('.ibtn')) { return; }
                    choose(e.name);
                });
            }
            listHost.appendChild(row);
        });
        elCustom.appendChild(listHost);
    }

    /* ── grid pages ──────────────────────────────────────── */

    function appendPage() {
        var end = Math.min(shown + PAGE, list.length);
        var frag = document.createDocumentFragment();
        for (var i = shown; i < end; i++) { frag.appendChild(cardEl(list[i], i)); }
        elGrid.appendChild(frag);
        shown = end;
        elMore.textContent = shown < list.length
            ? 'SHOWING ' + A.fmt.int(shown) + ' / ' + A.fmt.int(list.length) + '. SCROLL FOR MORE'
            : (list.length ? A.fmt.int(list.length) + ' PROP' + (list.length === 1 ? '' : 'S') : '');
    }

    /* Capture-phase, so it works whether #drawer-body or the grid is the
       element the stylesheet made scrollable. */
    function onScroll(e) {
        if (shown >= list.length) { return; }
        var host = e && e.target && e.target.scrollHeight ? e.target : elBody;
        if (!host || host.scrollHeight <= host.clientHeight) { return; }
        if (host.scrollTop + host.clientHeight > host.scrollHeight - 220) { appendPage(); }
    }

    function cardEl(model, index) {
        var ph = A.el('div', { cls: 'ph' });
        var as = atlasStyle(model);
        if (as) {
            ph.appendChild(A.el('div', {
                cls: 'pimg',
                style: {
                    'background-image': as.image,
                    'background-size': as.size,
                    'background-position': as.pos
                }
            }));
        } else {
            ph.classList.add('no-img');
            ph.appendChild(A.el('span', { cls: 'ph-l u-disp', text: initialsOf(model) }));
        }

        var star = A.el('button', {
            cls: 'fav' + (favs[model] ? ' on' : ''),
            attrs: { type: 'button', 'data-act': 'fav', 'aria-label': 'Favourite' },
            title: 'Favourite', html: A.icon('star', 12)
        });
        var more = A.el('button', {
            cls: 'pmenu',
            attrs: { type: 'button', 'data-act': 'menu', 'aria-label': 'Prop actions' },
            title: 'Prop actions', html: A.icon('more', 12)
        });

        return A.el('div', {
            cls: 'pcard',
            attrs: { tabindex: '0', role: 'button', 'data-model': model, 'data-i': index },
            title: model
        }, [ph, A.el('div', { cls: 'nm u-mono', text: model }), star, more]);
    }

    /* ==========================================================
       9. GRID INTERACTION
       ========================================================== */

    function cardOf(node) {
        return node && node.closest ? node.closest('.pcard') : null;
    }

    function onGridClick(e) {
        var card = cardOf(e.target);
        if (!card) { return; }
        var model = card.getAttribute('data-model');
        var act = e.target.closest ? e.target.closest('[data-act]') : null;
        if (act) {
            e.stopPropagation();
            var a = act.getAttribute('data-act');
            if (a === 'fav') { toggleFav(model, act); }
            else if (a === 'menu') { openMenu(model, act); }
            return;
        }
        choose(model);
    }

    function onGridKey(e) {
        var card = cardOf(e.target);
        if (!card) { return; }
        /* Only swallow the keys handled here, camera keys must keep flowing
           to the core key registry even while a card holds focus. */
        if (e.key === 'Enter' || e.key === ' ') {
            choose(card.getAttribute('data-model'));
            e.preventDefault();
            e.stopPropagation();
        }
    }

    function onGridOver(e) {
        var card = cardOf(e.target);
        if (!card) { return; }
        var model = card.getAttribute('data-model');
        if (model === hoverModel) { return; }
        beginHover(model);
    }

    function onGridOut(e) {
        var card = cardOf(e.target);
        if (!card) { return; }
        var to = e.relatedTarget;
        if (to && cardOf(to) === card) { return; }
        endHover();
    }

    /* Keyboard browsing gets the same panel, arrowing through the grid
       must not be a second-class citizen. */
    function onGridFocus(e) {
        var card = cardOf(e.target);
        if (!card) { return; }
        var model = card.getAttribute('data-model');
        if (model === hoverModel) { return; }
        beginHover(model);
    }

    function onGridBlur(e) {
        var to = e.relatedTarget;
        if (to && cardOf(to)) { return; }
        endHover();
    }

    /* HOVER IS AN IMAGE, NOT A SPAWN.
       The picture comes straight out of the shipped atlas, so the panel is
       up on the same frame the pointer lands. The engine is only involved
       when the user has explicitly switched the 3D preview on, and then
       with the original 140 ms dwell so a sweep across the grid still
       spawns nothing. */
    function beginHover(model) {
        endHover();
        hoverModel = model;
        armWorld(model);
    }

    function armWorld(model) {
        if (!preview3d || !previewAvail || !model) { return; }
        if (hoverTimer || hoverSent) { return; }
        hoverTimer = setTimeout(function () {
            hoverTimer = null;
            hoverSent = true;
            A.send('mb:library', { op: 'hover', model: model });
        }, HOVER_MS);
    }

    /* Always releases the world preview, even if the switch was flipped off
       while a prop was already standing in front of the camera. */
    function endHover() {
        if (hoverTimer) { clearTimeout(hoverTimer); hoverTimer = null; }
        hoverModel = null;
        if (hoverSent) {
            hoverSent = false;
            A.send('mb:library', { op: 'hoverStop' });
        }
    }

    function setPreview3d(on) {
        var next = !!on && previewAvail;
        if (next === preview3d) { paintFilters(); return; }
        preview3d = next;
        A.store.set(LS_3D, preview3d);
        paintFilters();

        if (!preview3d) {
            if (hoverTimer) { clearTimeout(hoverTimer); hoverTimer = null; }
            if (hoverSent) {
                hoverSent = false;
                A.send('mb:library', { op: 'hoverStop' });
            }
        } else {
            armWorld(hoverModel);
        }
        A.emit('library:preview3d', { on: preview3d });
    }

    function toggleFav(model, btn) {
        if (favs[model]) { delete favs[model]; } else { favs[model] = true; }
        saveFavs();
        if (btn) { btn.classList.toggle('on', !!favs[model]); }
        if (tab === 'fav') { render(); }
        A.emit('library:favs', { model: model, on: !!favs[model] });
    }

    /* Click semantics depend on the drawer mode. */
    function choose(model) {
        if (!model) { return; }
        endHover();
        if (mode === 'pick' && pending) {
            resolvePick(model);
            return;
        }
        pushRecent(model);
        A.send('mb:library', { op: 'place', model: model });
        A.emit('library:place', { model: model });
    }

    /* ==========================================================
       10. CARD MENU
       ========================================================== */

    function closeMenu() {
        if (menu && menu.parentNode) { menu.parentNode.removeChild(menu); }
        menu = null;
        document.removeEventListener('mousedown', onMenuOutside, true);
    }

    function onMenuOutside(e) {
        if (menu && menu.contains(e.target)) { return; }
        closeMenu();
    }

    function openMenu(model, anchor) {
        closeMenu();
        var items = [];

        items.push([mode === 'pick' ? 'USE THIS PROP' : 'PLACE', 'cube', function () { choose(model); }]);
        items.push([favs[model] ? 'UNFAVOURITE' : 'FAVOURITE', 'star', function () {
            var card = anchor.closest('.pcard');
            toggleFav(model, card ? A.$('.fav', card) : null);
        }]);
        items.push(['ADD TO COLLECTION', 'layers', function () { addToCollection(model); }]);
        /* A one-shot, deliberately-clicked spawn, the only in-world preview
           left when the 3D switch is off, and gone entirely when the client
           does not offer the feature. */
        if (previewAvail) {
            items.push(['PREVIEW IN WORLD', 'eye', function () {
                hoverSent = true;
                A.send('mb:library', { op: 'hover', model: model });
            }]);
        }
        items.push(['COPY MODEL NAME', 'copy', function () { copyText(model); }]);

        if (tab === 'coll' && activeColl) {
            items.push(['REMOVE FROM SET', 'minus', function () { removeFromCollection(activeColl, model); }]);
        }
        if (tab === 'recent') {
            items.push(['FORGET', 'trash', function () {
                var i = recent.indexOf(model);
                if (i >= 0) { recent.splice(i, 1); saveRecent(); render(); }
            }]);
        }

        /* Positioning must be inline, the menu is a floating layer whose
           coordinates only exist at runtime. Skin stays in CSS. */
        menu = A.el('div', { cls: 'lib-menu', attrs: { role: 'menu' } });
        menu.style.position = 'fixed';
        menu.style.zIndex = '70';
        items.forEach(function (it) {
            menu.appendChild(A.el('button', {
                cls: 'lib-menu-i u-mono',
                attrs: { type: 'button', role: 'menuitem' },
                html: A.icon(it[1], 12) + '<span>' + A.esc(it[0]) + '</span>',
                on: {
                    click: function (e) {
                        e.stopPropagation();
                        closeMenu();
                        it[2]();
                    }
                }
            }));
        });

        var host = A.$('#overlays') || document.body;
        host.appendChild(menu);

        var r = anchor.getBoundingClientRect();
        var mw = menu.offsetWidth || 176;
        var mh = menu.offsetHeight || 160;
        var x = Math.min(r.left, (window.innerWidth || 0) - mw - 8);
        var y = r.bottom + 4;
        if (y + mh > (window.innerHeight || 0) - 8) { y = Math.max(8, r.top - mh - 4); }
        menu.style.left = Math.max(8, x) + 'px';
        menu.style.top = y + 'px';

        setTimeout(function () {
            document.addEventListener('mousedown', onMenuOutside, true);
        }, 0);
    }

    /* execCommand is the only clipboard path CEF reliably allows. */
    function copyText(text) {
        var ok = false;
        var ta = A.el('textarea', { style: { position: 'fixed', top: '-1000px', opacity: '0' } });
        ta.value = text;
        document.body.appendChild(ta);
        try {
            ta.select();
            ok = document.execCommand('copy');
        } catch (e) { ok = false; }
        document.body.removeChild(ta);
        A.toast(ok ? 'Copied ' + text : 'Could not copy the model name', ok ? 'success' : 'error');
    }

    /* ==========================================================
       11. COLLECTIONS
       ========================================================== */

    function newCollection(withModel) {
        return A.prompt('New collection', 'e.g. Gas station kit').then(function (name) {
            if (!name) { return null; }
            var c = { id: A.uid('coll'), name: name, models: withModel ? [withModel] : [] };
            collections.push(c);
            saveColl();
            if (withModel) { A.toast('Added to ' + name, 'success'); }
            if (isOpen) { render(); }
            return c;
        });
    }

    function renameCollection(id) {
        var c = collById(id);
        if (!c) { return; }
        A.prompt('Rename collection', 'Collection name', c.name).then(function (name) {
            if (!name) { return; }
            c.name = name;
            saveColl();
            render();
        });
    }

    function deleteCollection(id) {
        var c = collById(id);
        if (!c) { return; }
        A.confirm('Delete collection', 'Remove "' + c.name + '" and its ' + c.models.length + ' entries? The props themselves stay in the catalog.').then(function (yes) {
            if (!yes) { return; }
            collections.splice(collections.indexOf(c), 1);
            if (activeColl === id) { activeColl = null; }
            saveColl();
            render();
        });
    }

    function addToCollection(model) {
        var body = A.el('div', { cls: 'coll-pick' });
        var m = A.modal({
            title: 'Add to collection',
            escValue: null,
            body: body,
            actions: [{ label: 'Close', kind: 'quiet', run: function (close) { close(null); } }]
        });
        if (!m.el) { return; }

        body.appendChild(A.el('div', { cls: 'coll-pick-m u-mono', text: model }));

        if (!collections.length) {
            body.appendChild(A.el('div', { cls: 'lib-empty-h', text: 'You have no collections yet, create the first one.' }));
        }
        collections.forEach(function (c) {
            var inSet = c.models.indexOf(model) >= 0;
            body.appendChild(A.btn({
                label: c.name + '  ·  ' + A.fmt.int(c.models.length),
                icon: inSet ? 'check' : 'plus',
                kind: inSet ? 'quiet' : 'ghost',
                cls: 'coll-pick-b',
                onClick: function () {
                    if (inSet) { removeFromCollection(c.id, model); }
                    else {
                        c.models.push(model);
                        saveColl();
                        A.toast('Added to ' + c.name, 'success');
                        if (isOpen) { render(); }
                    }
                    m.close(null);
                }
            }));
        });

        body.appendChild(A.btn({
            label: 'NEW COLLECTION', icon: 'plus', kind: 'primary', cls: 'coll-pick-new',
            onClick: function () { m.close(null); newCollection(model); }
        }));
    }

    function removeFromCollection(id, model) {
        var c = collById(id);
        if (!c) { return; }
        var i = c.models.indexOf(model);
        if (i < 0) { return; }
        c.models.splice(i, 1);
        saveColl();
        if (isOpen) { render(); }
    }

    /* ==========================================================
       12. PICK FLOW  +  EYEDROPPER
       ========================================================== */

    function setMode(next, purpose) {
        mode = next === 'pick' ? 'pick' : 'place';
        if (!elPick) { return; }
        elPick.classList.toggle('u-hidden', mode !== 'pick');
        if (elDrawer) { elDrawer.classList.toggle('picking', mode === 'pick'); }
        if (mode === 'pick') {
            elPickTxt.textContent = 'PICKING FOR: ' + String(purpose || 'A TOOL').toUpperCase();
        }
    }

    function onEscCapture(e) {
        if (e.key !== 'Escape' || !pending) { return; }
        if (A.modalOpen && A.modalOpen()) { return; }
        e.preventDefault();
        e.stopPropagation();
        cancelPick();
    }

    function settle(model) {
        var p = pending;
        pending = null;
        document.removeEventListener('keydown', onEscCapture, true);
        setMode('place');
        if (!p) { return; }
        if (typeof p.cb === 'function') {
            try { p.cb(model); } catch (err) { console.error('[mb2] library pick cb', err); }
        }
        p.resolve(model);
    }

    function resolvePick(model) {
        pushRecent(model);
        A.emit('library:pick', { model: model, purpose: pending ? pending.purpose : '' });
        settle(model);
        close();
    }

    function cancelPick() {
        settle(null);
        close();
    }

    function request(purpose, cb) {
        if (pending) { settle(null); }
        return new Promise(function (resolve) {
            pending = { purpose: purpose || 'a tool', resolve: resolve, cb: cb };
            document.addEventListener('keydown', onEscCapture, true);
            open('pick', purpose);
        });
    }

    function eyedropper() {
        endHover();
        A.send('mb:library', { op: 'eyedropper', mode: mode });
        /* Lua drives the world pointer from here and answers on the 'library'
           push. The drawer goes away but the pending pick STAYS armed, the
           handler below settles it with the adopted model, which is the only
           way the picked prop reaches the scatter palette or the place card.
           Releasing it here handed every caller a null. A real cancel still
           settles it: ESC (onEscCapture is still installed), a model-less
           reply, or close() from the editor shutting down. */
        setVisible(false);
        A.emit('library:eyedropper', { mode: mode });
    }

    /* ==========================================================
       13. OPEN / CLOSE
       ========================================================== */

    function setVisible(on) {
        isOpen = !!on;
        if (elDrawer) {
            elDrawer.classList.toggle('open', isOpen);
            elDrawer.setAttribute('aria-hidden', isOpen ? 'false' : 'true');
        }
        document.body.classList.toggle('drawer-open', isOpen);
        if (!isOpen) { endHover(); closeMenu(); }
        A.emit(isOpen ? 'library:open' : 'library:close', { mode: mode });
    }

    function open(m, purpose) {
        ensureData();
        setMode(m || 'place', purpose);
        setVisible(true);
        render();
        if (elInput) {
            elInput.focus();
            elInput.select();
        }
    }

    function close() {
        if (pending) { settle(null); }
        setMode('place');
        setVisible(false);
    }

    function toggle() {
        if (isOpen) { close(); } else { open('place'); }
    }

    /* ==========================================================
       14. LUA PUSHES
       ========================================================== */

    /* Reads an "is this feature on?" flag that Lua may ship as a bare
       boolean or as a table with enabled / available. Absent means NO:
       the in-world preview is opt-in, so silence never turns it on. */
    function flagOn(v) {
        if (v === true) { return true; }
        if (!v || typeof v !== 'object') { return false; }
        if (v.available !== undefined) { return v.available === true; }
        return v.enabled === true;
    }

    A.on('boot', function (d) {
        var cfg = (d && d.config) || {};
        var pi = cfg.propImages;
        if (pi && pi.enabled === false) {
            imgEnabled = false;
            recount();          /* no atlas → no picture filter, no picture counts */
        }

        /* `Config.worldPreview` is the contract; the older spellings are read
           too so a half-updated config never silently loses the switch. */
        previewAvail = flagOn(cfg.worldPreview) || flagOn(cfg.propPreview) || flagOn(cfg.preview3d);
        if (previewAvail) {
            /* This push can beat loadPrefs(), re-read the stored taste now
               that we know the switch is real. */
            preview3d = A.store.get(LS_3D, false) === true;
        } else if (preview3d) {
            /* Deliberately NOT persisted: the taste survives a server that is
               currently shipping the feature turned off. */
            preview3d = false;
            if (hoverTimer) { clearTimeout(hoverTimer); hoverTimer = null; }
            if (hoverSent) { hoverSent = false; A.send('mb:library', { op: 'hoverStop' }); }
        }

        /* The switch only exists when the client offers the feature, so a boot
           payload landing after build() has to add, or drop, it. */
        if (elFilters && previewAvail !== !!el3d) { rebuildFilters(); }
        paintFilters();

        /* Same idea for the CUSTOM tab: the tab strip was built before the
           boot payload said whether the feature exists, so a flip rebuilds
           the drawer chrome (state survives, exactly like shell:rebuilt). */
        var wantCustom = !(cfg.customProps && cfg.customProps.enabled === false);
        if (wantCustom !== customEnabled) {
            customEnabled = wantCustom;
            if (!customEnabled && tab === 'custom') { tab = 'all'; }
            if (elTabs) {
                var wasOpen = isOpen;
                if (build()) { setProps(props); setVisible(wasOpen); }
            }
        }

        ensureData();
    });

    /* The filters row is cheap and rebuilding it is the honest way to make a
       late boot payload appear, the row has no transient state of its own. */
    function rebuildFilters() {
        if (!elHead || !elFilters) { return; }
        var anchor = elFilters.nextSibling;
        elHead.removeChild(elFilters);
        elFilters = elPicChip = elPicN = elTally = el3d = el3dS = null;
        buildFilters();
        if (anchor) { elHead.insertBefore(elFilters, anchor); }
    }

    /* Authoritative catalog: every name is IsModelValid on THIS build. */
    A.on('catalog', function (d) {
        if (!d || !Array.isArray(d.names)) { return; }
        loaded = true;
        setProps(d.names);
    });

    /* A model was proven unspawnable, a genuine CreateObject refusal at
       placement time, or the opt-in sweep on a dev box. Drop its card, but
       only re-render when one is actually on screen so the scrollbar never
       jumps while the user is browsing. Nothing here is spawn-tested for the
       browser's benefit any more; this push is the exception, not the rule. */
    A.on('catalogInvalid', function (d) {
        var models = (d && d.models) || [];
        if (!models.length) { return; }
        var bad = Object.create(null), i, visible = false;
        for (i = 0; i < models.length; i++) { bad[models[i]] = true; }

        for (i = 0; i < shown && i < list.length; i++) {
            if (bad[list[i]]) { visible = true; break; }
        }

        var kept = [];
        for (i = 0; i < props.length; i++) {
            if (!bad[props[i]]) { kept.push(props[i]); }
        }
        if (kept.length === props.length) { return; }

        props = kept;
        propSet = Object.create(null);
        for (i = 0; i < props.length; i++) { propSet[props[i]] = true; }
        recount();
        paintTally();
        if (!isOpen) { return; }
        if (visible) { render(); } else { paintFilters(); paintCount(list.length); }
    });

    /* Custom props: the annotated shared list, already validated by the Lua
       side against THIS client's game. The valid entries are also inside the
       'catalog' push that travels with it, so the grid needs no extra work,
       only the CUSTOM tab and the picture-filter exemption re-paint. */
    A.on('customProps', function (d) {
        customs = (d && Array.isArray(d.list)) ? d.list : [];
        customSet = Object.create(null);
        customs.forEach(function (e) { if (e && e.name) { customSet[e.name] = e; } });
        recount();
        paintTally();
        if (!isOpen) { return; }
        if (tab === 'custom') { render(); } else { paintFilters(); }
    });

    A.on('customScan', function (d) {
        scanBusy = false;
        scanResult = d || { error: 'the scan returned nothing' };
        if (isOpen && tab === 'custom') { render(); }
    });

    /* The eyedropper answers here: nui.lua pushes {op:'eyedropper', model}
       once the player has pointed at a world prop. A push with no model is
       a miss or a cancel, it must release a pending pick, never hang it. */
    A.on('library', function (d) {
        if (!d) { return; }
        var op = d.op || 'picked';
        var model = d.model || null;
        if (op === 'picked' || op === 'adopt' || op === 'eyedropper') {
            if (!model) {
                if (pending) { settle(null); }
                return;
            }
            if (pending) { resolvePick(model); }
            else { pushRecent(model); }
        } else if (op === 'placed' && model) {
            pushRecent(model);
        }
    });

    /* Recents follow real placements, whichever tool made them. */
    A.on('tool', function (d) {
        if (!d || !d.data) { return; }
        if (d.data.placed && d.data.model) { pushRecent(d.data.model); }
    });

    A.on('close', function () { close(); });

    /* ==========================================================
       15. KEYS + COMMANDS
       ========================================================== */

    function registerBindings() {
        /* 'B' belongs to shell.js's `tool.place` bind, which already opens the
           drawer on the first press and toggles it on the second. Registering
           a second 'B' here only produced a dead row in the keymap editor. */
        A.commands.add({
            id: 'library.open', label: 'Prop library: open', group: 'Library',
            icon: 'cube', keys: 'B', bind: false,
            run: function () { open('place'); }
        });
        A.commands.add({
            id: 'library.eyedropper', label: 'Eyedropper: adopt a world prop', group: 'Library',
            icon: 'pipette',
            run: function () { if (!isOpen) { open('place'); } eyedropper(); }
        });
        A.commands.add({
            id: 'library.favourites', label: 'Prop library: favourites', group: 'Library',
            icon: 'star',
            run: function () { tab = 'fav'; cat = 'all'; open('place'); if (elTabs) { elTabs.setValue('fav', true); } }
        });
        A.commands.add({
            id: 'library.recent', label: 'Prop library: recent props', group: 'Library',
            icon: 'history',
            run: function () { tab = 'recent'; cat = 'all'; open('place'); if (elTabs) { elTabs.setValue('recent', true); } }
        });
        A.commands.add({
            id: 'library.collections', label: 'Prop library: collections', group: 'Library',
            icon: 'layers',
            run: function () { tab = 'coll'; activeColl = null; open('place'); if (elTabs) { elTabs.setValue('coll', true); } }
        });
        A.commands.add({
            id: 'library.newCollection', label: 'Prop library: new collection', group: 'Library',
            icon: 'plus',
            run: function () { newCollection(); }
        });
        A.commands.add({
            id: 'library.custom', label: 'Prop library: custom props', group: 'Library',
            icon: 'upload',
            when: function () { return customEnabled; },
            run: function () { tab = 'custom'; cat = 'all'; open('place'); if (elTabs) { elTabs.setValue('custom', true); } }
        });
        A.commands.add({
            id: 'library.withPictures', label: 'Prop library: only props with a picture', group: 'Library',
            icon: 'camera',
            run: function () {
                setWithPic(!withPic);
                A.toast(withPic
                    ? 'Showing ' + A.fmt.int(picList.length) + ' props with a picture'
                    : 'Showing all ' + A.fmt.int(props.length) + ' props', 'info');
            }
        });
        A.commands.add({
            id: 'library.preview3d', label: 'Prop library: in-world 3D preview', group: 'Library',
            icon: 'cube',
            when: function () { return previewAvail; },
            run: function () {
                setPreview3d(!preview3d);
                A.toast(preview3d
                    ? 'Hovering a prop now spawns it in the world'
                    : 'Hover previews are pictures only', preview3d ? 'warn' : 'info');
            }
        });
        A.commands.add({
            id: 'library.clearRecent', label: 'Prop library: clear recents', group: 'Library',
            icon: 'trash',
            run: function () {
                A.confirm('Clear recents', 'Forget the last ' + recent.length + ' props you placed?').then(function (yes) {
                    if (!yes) { return; }
                    recent = [];
                    saveRecent();
                    if (isOpen) { render(); }
                });
            }
        });
        A.commands.add({
            id: 'library.clearFavourites', label: 'Prop library: clear favourites', group: 'Library',
            icon: 'star',
            run: function () {
                A.confirm('Clear favourites', 'Unstar every favourite prop?').then(function (yes) {
                    if (!yes) { return; }
                    favs = Object.create(null);
                    saveFavs();
                    if (isOpen) { render(); }
                });
            }
        });
    }

    /* ==========================================================
       16. PUBLIC API
       ========================================================== */

    A.Library = {
        open: function (m, purpose) { open(m, purpose); },
        close: close,
        toggle: toggle,
        request: request,
        cancelPick: cancelPick,
        isOpen: function () { return isOpen; },
        /* True while a pick is armed, including the eyedropper's, which runs
           with the drawer hidden. ESC then belongs to the pick. */
        picking: function () { return !!pending; },
        mode: function () { return mode; },
        has: function (model) { return !!propSet[model]; },
        info: function (model) {
            if (!model) { return null; }
            var c = catOf(model);
            var sets = [];
            collections.forEach(function (s) {
                if (s.models.indexOf(model) >= 0) { sets.push(s.name); }
            });
            return {
                model: model,
                label: A.fmt.name(model),
                known: !!propSet[model],
                category: c,
                categoryLabel: CAT_LABEL[c] || 'Misc',
                favourite: !!favs[model],
                recent: recent.indexOf(model),
                image: !!atlasCell(model),
                collections: sets
            };
        },
        /* Browse switches, exposed so a panel or a test can read the truth
           instead of re-deriving it from localStorage. */
        hasPicture: hasPic,
        withPictures: function (on) {
            if (on !== undefined) { setWithPic(on); }
            return withPic;
        },
        pictureCount: function () { return picList.length; },
        preview3d: function (on) {
            if (on !== undefined) { setPreview3d(on); }
            return preview3d;
        },
        preview3dAvailable: function () { return previewAvail; },
        favourites: function () {
            return Object.keys(favs).filter(function (m) { return favs[m]; });
        },
        recents: function () { return recent.slice(); },
        collections: function () {
            return collections.map(function (c) {
                return { id: c.id, name: c.name, models: c.models.slice() };
            });
        },
        note: pushRecent,
        eyedropper: eyedropper,
        count: function () { return props.length; },
        /* The shared custom-prop list as last pushed by Lua, annotated with
           per-client validity. Read-only copy, the server owns the truth. */
        customs: function () {
            return customs.map(function (e) {
                return { name: e.name, from: e.from, by: e.by, valid: e.valid === true };
            });
        },
        init: function () { boot(); }
    };

    /* ==========================================================
       17. BOOT
       ========================================================== */

    var booted = false;

    /* app.js calls A.Library.init(); the core:ready hook below is the safety
       net for a boot where the router never ran. Either way this runs once. */
    function boot() {
        if (booted) { return; }
        booted = true;
        loadPrefs();
        if (!build()) { booted = false; return; }
        registerBindings();
        setVisible(false);
        setProps(props);
        A.emit('library:ready', null);
    }

    /* ⚠ THE LANGUAGE ARRIVES AFTER THIS DRAWER IS BUILT.
       shell.js builds on core:ready, so does this, and the boot payload (with
       the dictionary) only lands afterwards. Every caption here was resolved
       by A.el at build time, so there is nothing to "update", only to build
       again — which is exactly what shell.js does for its own chrome and then
       announces with `shell:rebuilt`. Without this listener the drawer kept
       whatever language it was born in, which is why a fully translated
       locale still showed "PROP LIBRARY", "FAVOURITES" and "WITH PICTURE" in
       English forever.
       Bindings are NOT re-registered: they are attached once and carry no
       translated text. The open state and the prop list survive. */
    A.on('shell:rebuilt', function () {
        if (!booted) { return; }
        var wasOpen = isOpen;
        if (!build()) { return; }
        setProps(props);
        setVisible(wasOpen);
    });

    if (A.ready) { boot(); } else { A.on('core:ready', boot); }

}(window, document));

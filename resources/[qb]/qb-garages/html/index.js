// VBRP garage showroom UI.
//   in : { action: 'VehicleList', garageLabel, garageType, resourceName, vehicles: [...] }
//        { action: 'close' }   the game closed the screen itself (player died ...): hide, post nothing back
//   out: POST https://<resource>/callback { action: ... }
//        nuiFocus, takeOutVehicle {data}, takeOutDepo {data}, trackVehicle {plate}            (same as before)
//        preview {model, plate} -> answers { stats: { topMph, speed, accel, brake, grip, seats } } (empty = no model)
//        clearPreview, rotate {delta}, zoom {delta}, view {name}, spin {on}, lights {on}, doors {on}
// The car is a real 3D preview drawn by the game behind this page, so the middle of the screen stays see-through.
(function () {
    "use strict";

    var TAG = "[garage] ";

    // brand.js builds the emblems; if it did not load the garage must still open (plain placeholders)
    if (!window.VBRPBrand) {
        console.warn(TAG + "brand.js missing, using plain placeholders");
        window.VBRPBrand = {
            slug: function (n) { return String(n || "x").toLowerCase().replace(/[^a-z0-9]+/g, "-"); },
            dataUri: function () { return "files/car.png"; },
        };
    }

    // ---------- settings ----------
    var KINDS = { depot: "Depot", house: "House garage", gang: "Gang garage", job: "Job garage", public: "Public garage" };
    var LABEL = { stored: "Stored", out: "Out", depot: "Depot", impound: "Impound" };
    var SORT_LABEL = { status: "Status", name: "Name", fuel: "Fuel", condition: "Condition" };
    var VIEWS = ["front", "quarter", "side", "rear"];
    var DEFAULT_TOGGLES = { spin: true, lights: false, doors: false };
    var LOG_KIND = { "store": ["Stored", "in"], "take out": ["Taken out", "out"], "take depot": ["Released from depot", "depot"] };
    var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    var ZOOM_STEP = 0.08;        // per wheel notch / zoom button press (> 0 = zoom in)
    var KEY_DEG = 10;            // arrow keys
    var BUTTON_DEG = 15;         // rotate buttons, one click
    var HOLD_DEG = 3;            // rotate buttons, held down (every 45ms)
    var DRAG_DEG_PER_REM = 5.5;  // drag sensitivity, scales with the screen (1rem = 16px at 1080p)
    var PREVIEW_TIMEOUT = 9000;  // stop the loading shimmer if the game never answers
    var SEARCH_DELAY = 260;      // wait for the typing to settle before swapping the car
    var BROWSE_DELAY = 140;      // arrow-key browsing: only preview the car the player stops on
    var STAR_SVG = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2.6l2.85 5.95 6.55.8-4.83 4.5 1.25 6.5L12 17.13l-5.82 3.22 1.25-6.5L2.6 9.35l6.55-.8z"/></svg>';

    var state = {
        open: false,
        resource: null,
        type: null,
        vehicles: [],
        filter: "all",
        query: "",
        sort: "status",
        selected: null,
        toggles: { spin: true, lights: false, doors: false },
        view: null,
    };
    var preview = { token: 0, loading: false, stats: null, failed: false };
    var timers = { preview: 0, guard: 0, holdDelay: 0, holdRepeat: 0 };
    var drag = { on: false, x: 0 };
    var queued = { rotate: 0, zoom: 0, raf: 0, timer: 0, last: 0 };
    var captionKey = null;
    var listVersion = 0;
    var lastRowClick = { plate: null, version: -1 };
    var ignoreRowClicksUntil = 0;
    var remPx = 16;
    var app, listEl, searchEl;

    // favourites live in this browser profile only (per player machine); plates are the key
    var FAV_KEY = "vbrp_garage_fav";
    var favs = {};
    try { favs = JSON.parse(localStorage.getItem(FAV_KEY) || "{}") || {}; } catch (e) { favs = {}; }
    function isFav(plate) { return !!favs[plate]; }
    function toggleFav(plate) {
        if (!plate) return;
        if (favs[plate]) delete favs[plate]; else favs[plate] = 1;
        try { localStorage.setItem(FAV_KEY, JSON.stringify(favs)); } catch (e) { /* storage unavailable: favourites last until closed */ }
        refreshList(0);
        safe(renderDetail);
    }

    var $ = function (id) { return document.getElementById(id); };

    function esc(s) {
        return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
            return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
        });
    }

    // every render step is fenced: one broken vehicle must never leave a half-drawn screen behind
    function safe(fn) {
        try { fn(); } catch (err) { console.error(TAG + (fn.name || "render") + " failed: " + (err && err.stack || err)); }
    }

    function now() { return window.performance && performance.now ? performance.now() : Date.now(); }
    function round(n, d) { var m = Math.pow(10, d); return Math.round(n * m) / m; }
    function money(n) { return "$" + (Number(n) || 0).toLocaleString("en-US"); }

    // POST to the game. Resolves with the parsed answer (or the raw text, or null when the request failed)
    function post(payload) {
        if (!state.resource) return Promise.resolve(null);
        var req;
        try {
            req = fetch("https://" + state.resource + "/callback", {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify(payload),
            });
        } catch (err) {
            console.warn(TAG + "could not send " + payload.action + ": " + err);
            return Promise.resolve(null);
        }
        return req
            .then(function (res) { return res.text(); })
            .then(function (text) { try { return JSON.parse(text); } catch (e) { return text; } })
            .catch(function (err) {
                console.warn(TAG + payload.action + " request failed: " + err);
                return null;
            });
    }

    // ---------- data ----------
    function pct(v, max) {
        var n = Number(v);
        if (!isFinite(n)) return 0;
        return Math.max(0, Math.min(100, Math.round((n / max) * 100)));
    }
    function levelColor(p) { return p >= 60 ? "var(--good)" : p >= 30 ? "var(--warn)" : "var(--bad)"; }

    // state 0 = out, 1 = stored, 2 = impound; a depot fee means the car is in the depot
    function statusOf(v) {
        if (v.state === 2) return "impound";
        if (v.depotPrice && v.depotPrice > 0) return "depot";
        return v.state === 0 ? "out" : "stored";
    }

    function normalize(v) {
        return {
            raw: v,
            model: String(v.vehicle || ""),
            label: String(v.vehicleLabel || v.vehicle || "Vehicle"),
            brand: String(v.brand || ""),
            plate: String(v.plate || ""),
            status: statusOf(v),
            fuel: pct(v.fuel, 100),
            engine: pct(v.engine, 1000),
            body: pct(v.body, 1000),
            depotPrice: Number(v.depotPrice) || 0,
            logs: Array.isArray(v.logs) ? v.logs : [],
        };
    }

    function visible() {
        var q = state.query.trim().toLowerCase();
        var rank = { stored: 0, out: 1, depot: 2, impound: 3 };
        var cond = function (v) { return Math.min(v.engine, v.body); };
        return state.vehicles
            .filter(function (v) {
                if (state.filter === "fav") { if (!isFav(v.plate)) return false; }
                else if (state.filter !== "all" && v.status !== state.filter) return false;
                return !q || v.label.toLowerCase().indexOf(q) >= 0 || v.plate.toLowerCase().indexOf(q) >= 0 || v.model.toLowerCase().indexOf(q) >= 0 || v.brand.toLowerCase().indexOf(q) >= 0;
            })
            .sort(function (a, b) {
                // favourites always come first, then the chosen order
                if (isFav(a.plate) !== isFav(b.plate)) return isFav(a.plate) ? -1 : 1;
                if (state.sort === "name") return a.label.localeCompare(b.label);
                if (state.sort === "fuel") return a.fuel - b.fuel || a.label.localeCompare(b.label);
                if (state.sort === "condition") return cond(a) - cond(b) || a.label.localeCompare(b.label);
                return rank[a.status] - rank[b.status] || a.label.localeCompare(b.label);
            });
    }

    function current() {
        for (var i = 0; i < state.vehicles.length; i++) if (state.vehicles[i].plate === state.selected) return state.vehicles[i];
        return null;
    }

    function actionFor(v) {
        // what the main button does for this vehicle in this garage
        if (state.type === "depot") {
            if (v.status === "impound") return { text: "Impounded", note: "This vehicle is impounded and cannot be collected here.", off: true };
            return { text: v.depotPrice > 0 ? "Pay " + money(v.depotPrice) + " & take out" : "Take out vehicle", note: v.depotPrice > 0 ? "The depot fee is charged to you when you take it out." : "", kind: "depot" };
        }
        if (v.status === "stored") return { text: "Take out vehicle", note: "", kind: "take" };
        if (v.status === "out") return { text: "Track on map", note: "This vehicle is out in the world. Track it to set a waypoint.", kind: "track", cyan: true };
        if (v.status === "depot") return { text: "In the depot", note: "This vehicle was sent to the depot" + (v.depotPrice ? " (" + money(v.depotPrice) + ")" : "") + ". Collect it there.", off: true };
        return { text: "Impounded", note: "This vehicle is impounded.", off: true };
    }

    function pillText(v) { return v.status === "depot" && state.type === "depot" ? money(v.depotPrice) : LABEL[v.status]; }

    function fmtTime(t) {
        var s = String(t || ""), m = /^(\d{4})-(\d{2})-(\d{2})-(\d{2}):(\d{2})/.exec(s);
        if (!m) return s.replace(/^(\d{4}-\d{2}-\d{2})-/, "$1 ");
        return (MONTHS[parseInt(m[2], 10) - 1] || m[2]) + " " + parseInt(m[3], 10) + ", " + m[1] + " · " + m[4] + ":" + m[5];
    }

    // the preview answer: { stats: { topMph, speed, accel, brake, grip, seats } }; empty stats (Lua sends [] for {}) = no model
    function parseStats(res) {
        var s = res && typeof res === "object" ? res.stats : null;
        if (!s || typeof s !== "object" || Array.isArray(s)) return null;
        var num = function (x) { x = Number(x); return x === x && isFinite(x) ? x : null; };
        var bar = function (x) { x = num(x); return x == null ? null : Math.max(0, Math.min(100, Math.round(x))); };
        var out = { topMph: num(s.topMph), speed: bar(s.speed), accel: bar(s.accel), brake: bar(s.brake), grip: bar(s.grip), seats: num(s.seats) };
        if (out.topMph == null && out.speed == null && out.accel == null && out.brake == null && out.grip == null) return null;
        return out;
    }

    // ---------- brand emblems ----------
    // logos/<slug>.svg (generated emblems, see brand.js). Set USE_PNG_LOGOS = true and add logos/<slug>.png to use official artwork.
    var USE_PNG_LOGOS = false;
    var logoCache = {}; // brand slug -> the first url that loaded, so a missing file is only tried once
    function brandOf(v) {
        var b = String(v.brand || "").trim();
        return b || String(v.label || "").split(/\s+/)[0] || "Vehicle";
    }
    function logoUrls(brand) {
        var s = VBRPBrand.slug(brand), list = [];
        if (USE_PNG_LOGOS) list.push("logos/" + s + ".png");
        list.push("logos/" + s + ".svg", VBRPBrand.dataUri(brand));
        return list;
    }
    function brandImg(brand, cls) {
        var img = document.createElement("img"), key = VBRPBrand.slug(brand);
        var urls = logoCache[key] ? [logoCache[key], VBRPBrand.dataUri(brand)] : logoUrls(brand), step = 0;
        img.alt = "";
        img.draggable = false;
        img.className = cls || "logo";
        img.addEventListener("load", function () { logoCache[key] = urls[step]; });
        img.addEventListener("error", function () { step++; if (step < urls.length) img.src = urls[step]; });
        img.src = urls[0];
        return img;
    }

    // ---------- left: header, counters, list ----------
    function renderCounts() {
        var c = { stored: 0, out: 0, depot: 0 };
        state.vehicles.forEach(function (v) { if (c[v.status] !== undefined) c[v.status]++; });
        $("cStored").textContent = c.stored;
        $("cOut").textContent = c.out;
        $("cDepot").textContent = c.depot;
    }

    function pillHtml(v) { return '<span class="pill ' + v.status + '">' + esc(pillText(v)) + "</span>"; }

    function rowFor(v) {
        var el = document.createElement("div");
        el.className = "row st-" + v.status + (state.selected === v.plate ? " sel" : "");
        el.setAttribute("data-plate", v.plate);

        var emb = document.createElement("div");
        emb.className = "emb";
        emb.appendChild(brandImg(brandOf(v), "logo"));
        el.appendChild(emb);

        var main = document.createElement("div");
        main.className = "rmain";
        main.innerHTML = '<span class="rname">' + esc(v.label) + '</span><span class="rmeta"><span class="plate sm">' + esc(v.plate) + "</span>" + pillHtml(v) + "</span>";
        el.appendChild(main);

        // fuel / engine / body at a glance
        var meter = document.createElement("div");
        meter.className = "meter";
        [["Fuel", v.fuel], ["Engine", v.engine], ["Body", v.body]].forEach(function (m) {
            var i = document.createElement("i");
            i.title = m[0] + " " + m[1] + "%";
            i.style.setProperty("--v", m[1] + "%");
            i.style.setProperty("--c", levelColor(m[1]));
            meter.appendChild(i);
        });
        el.appendChild(meter);

        var star = document.createElement("button");
        star.type = "button";
        star.className = "star" + (isFav(v.plate) ? " on" : "");
        star.setAttribute("aria-label", "Favourite");
        star.innerHTML = STAR_SVG;
        el.appendChild(star);
        return el;
    }

    function emptyList() {
        var box = document.createElement("div"), title, text, reset = true;
        box.className = "nothing";
        if (!state.vehicles.length) {
            reset = false;
            title = state.type === "depot" ? "Nothing in the depot" : "No vehicles here yet";
            text = state.type === "depot" ? "Your lost and impounded vehicles show up here." : "Vehicles you park here will show up in this list.";
        } else if (state.filter === "fav" && !state.query.trim()) {
            title = "No favourites yet";
            text = "Tap the star on a vehicle to pin it to the top of the list.";
        } else {
            title = "No vehicles match";
            text = "Try another filter or clear the search.";
        }
        box.innerHTML = '<img src="badge.png" alt="" draggable="false" /><b>' + esc(title) + "</b><span>" + esc(text) + "</span>" +
            (reset ? '<button type="button" class="ghost" data-reset="1">Show all vehicles</button>' : "");
        return box;
    }

    function renderList() {
        var list = visible(), total = state.vehicles.length;
        listVersion++;
        $("listCount").textContent = list.length === total ? String(total) : list.length + " of " + total;
        listEl.innerHTML = "";
        if (!list.length) {
            listEl.appendChild(emptyList());
            return;
        }
        var frag = document.createDocumentFragment();
        for (var i = 0; i < list.length; i++) frag.appendChild(rowFor(list[i]));
        listEl.appendChild(frag);
    }

    function findRow(plate) {
        var rows = listEl.querySelectorAll(".row");
        for (var i = 0; i < rows.length; i++) if (rows[i].getAttribute("data-plate") === plate) return rows[i];
        return null;
    }

    function markSelected() {
        var rows = listEl.querySelectorAll(".row");
        for (var i = 0; i < rows.length; i++) rows[i].classList.toggle("sel", rows[i].getAttribute("data-plate") === state.selected);
    }

    function scrollToSelected() {
        var el = state.selected && findRow(state.selected);
        if (el && el.scrollIntoView) el.scrollIntoView({ block: "nearest" });
    }

    // re-draw the list; if the selected car is filtered away, the first visible car takes the stage
    function refreshList(delay) {
        safe(renderList);
        var list = visible();
        for (var i = 0; i < list.length; i++) if (list[i].plate === state.selected) return;
        select(list.length ? list[0].plate : null, { delay: delay || 0 });
    }

    // ---------- right: details ----------
    function setBar(fillId, valId, p) {
        var fill = $(fillId), val = $(valId);
        fill.style.width = p + "%";
        fill.style.setProperty("--c", levelColor(p));
        val.textContent = p + "%";
        val.style.color = levelColor(p);
    }

    function renderLogs(v) {
        var box = $("logList"), n = v.logs.length;
        $("logCount").textContent = n ? n + (n === 1 ? " entry" : " entries") : "";
        box.innerHTML = "";
        box.scrollTop = 0;
        if (!n) {
            box.innerHTML = '<div class="nolog">Nothing recorded yet.</div>';
            return;
        }
        var frag = document.createDocumentFragment();
        v.logs.slice(0, 30).forEach(function (l) {
            l = l || {};
            var type = String(l.type || "Log"), kind = LOG_KIND[type.toLowerCase()] || [type, "other"];
            var where = l.garage && typeof l.garage === "object" ? l.garage.label : l.garage;
            var row = document.createElement("div");
            row.className = "log " + kind[1];
            row.innerHTML = '<i class="ldot"></i><div class="lmain"><div class="ltop"><b>' + esc(kind[0]) + "</b><time>" + esc(fmtTime(l.time)) + "</time></div>" +
                (where ? '<span class="lwhere">' + esc(where) + "</span>" : "") + "</div>";
            frag.appendChild(row);
        });
        box.appendChild(frag);
    }

    function renderDetail() {
        var v = current();
        $("dEmpty").hidden = !!v;
        $("detail").hidden = !v;
        if (!v) return;

        var brand = brandOf(v), logo = $("dLogo");
        if (logo.getAttribute("data-brand") !== brand || !logo.firstChild) {
            logo.innerHTML = "";
            logo.appendChild(brandImg(brand, "logo"));
            logo.setAttribute("data-brand", brand);
        }
        $("dBrand").textContent = brand;
        $("dName").textContent = v.label;
        $("dName").classList.toggle("long", v.label.length > 28);
        $("dPlate").textContent = v.plate;
        var pill = $("dStatus");
        pill.className = "pill " + v.status;
        pill.textContent = pillText(v);
        var fav = $("dFav");
        fav.classList.toggle("on", isFav(v.plate));
        fav.setAttribute("aria-pressed", isFav(v.plate) ? "true" : "false");

        setBar("bFuel", "vFuel", v.fuel);
        setBar("bEngine", "vEngine", v.engine);
        setBar("bBody", "vBody", v.body);

        var a = actionFor(v), note = $("dNote");
        note.className = "note" + (a.off ? " warn" : "");
        $("dNoteText").textContent = a.note || "";
        note.hidden = !a.note;

        var btn = $("action");
        $("actionText").textContent = a.text;
        btn.disabled = !!a.off;
        btn.className = "primary" + (a.cyan ? " cyan" : "");
        btn.setAttribute("data-kind", a.kind || "");

        renderLogs(v);
    }

    function setPerf(fillId, valId, p) {
        $(fillId).style.width = (p == null ? 0 : p) + "%";
        if (valId) $(valId).textContent = p == null ? "--" : String(p);
    }

    function renderPerf() {
        var sec = $("perf"), v = current(), s = preview.stats;
        var show = !!v && (preview.loading || !!s);
        sec.hidden = !show;
        if (!show) return;
        sec.classList.toggle("loading", preview.loading);
        $("perfState").hidden = !preview.loading;
        if (preview.loading) {
            $("pTop").textContent = "000";
            setPerf("pSpeed", null, null);
            setPerf("pAccel", "vAccel", null);
            setPerf("pBrake", "vBrake", null);
            setPerf("pGrip", "vGrip", null);
            $("pSeats").hidden = true;
            return;
        }
        $("pTop").textContent = s.topMph == null ? "--" : String(Math.round(s.topMph));
        setPerf("pSpeed", null, s.speed);
        setPerf("pAccel", "vAccel", s.accel);
        setPerf("pBrake", "vBrake", s.brake);
        setPerf("pGrip", "vGrip", s.grip);
        var seats = s.seats == null ? 0 : Math.round(s.seats);
        $("pSeats").hidden = !(seats > 0);
        $("pSeatsN").textContent = seats + (seats === 1 ? " seat" : " seats");
    }

    // ---------- centre stage ----------
    function clearCaption() {
        var box = $("caption");
        if (box) box.innerHTML = "";
        captionKey = null;
    }

    // the caption cross-fades: the old one fades out on top of the new one, then is removed
    function renderCaption() {
        var v = current(), box = $("caption"), key = v ? v.plate : null;
        if (key === captionKey) return;
        captionKey = key;
        var olds = box.querySelectorAll(".cap");
        for (var i = 0; i < olds.length; i++) {
            (function (el) {
                el.classList.remove("in");
                el.classList.add("out");
                setTimeout(function () { if (el.parentNode) el.parentNode.removeChild(el); }, 420);
            })(olds[i]);
        }
        if (!v) return;
        var cap = document.createElement("div");
        cap.className = "cap" + (v.label.length > 26 ? " long" : "");
        cap.appendChild(brandImg(brandOf(v), "cap-logo"));
        var text = document.createElement("div");
        text.className = "cap-text";
        text.innerHTML = '<div class="cap-top"><span class="cap-brand">' + esc(brandOf(v)) + '</span><span class="plate">' + esc(v.plate) + "</span></div>" +
            '<span class="cap-name">' + esc(v.label) + "</span>";
        cap.appendChild(text);
        box.appendChild(cap);
        void cap.offsetWidth; // start the fade from the hidden state
        cap.classList.add("in");
    }

    function renderStage() {
        var v = current(), pill = $("pstate");
        $("controls").classList.toggle("off", !v);
        if (v && preview.loading) {
            pill.className = "pstate show";
            $("pstateText").textContent = "Loading preview…";
        } else if (v && preview.failed) {
            pill.className = "pstate show warn";
            $("pstateText").textContent = "3D preview unavailable for this model";
        } else {
            pill.className = "pstate";
        }
    }

    function renderControls() {
        var tg = document.querySelectorAll("[data-toggle]");
        for (var i = 0; i < tg.length; i++) {
            var on = !!state.toggles[tg[i].getAttribute("data-toggle")];
            tg[i].classList.toggle("on", on);
            tg[i].setAttribute("aria-pressed", on ? "true" : "false");
        }
        var vb = document.querySelectorAll("[data-view]");
        for (var j = 0; j < vb.length; j++) vb[j].classList.toggle("on", vb[j].getAttribute("data-view") === state.view);
    }

    // ---------- preview ----------
    function finishPreview(stats) {
        clearTimeout(timers.guard);
        preview.loading = false;
        preview.stats = stats;
        preview.failed = !stats;
        safe(renderPerf);
        safe(renderStage);
    }

    // ask the game to show the selected car; only the answer for the car that is still selected is used
    function startPreview(delay) {
        clearTimeout(timers.preview);
        clearTimeout(timers.guard);
        var token = ++preview.token, v = current();
        preview.stats = null;
        preview.failed = false;
        preview.loading = !!v;
        safe(renderPerf);
        safe(renderStage);
        if (!v) {
            post({ action: "clearPreview" });
            return;
        }
        var plate = v.plate;
        var fire = function () {
            if (token !== preview.token || !state.open) return;
            post({ action: "preview", model: v.model, plate: plate }).then(function (res) {
                if (token !== preview.token || !state.open || state.selected !== plate) return; // a newer car took the stage
                var stats = parseStats(res);
                if (!stats) console.warn(TAG + "no preview for " + v.model + " (model missing or not streamed)");
                finishPreview(stats);
            });
            timers.guard = setTimeout(function () {
                if (token !== preview.token || !preview.loading) return;
                console.warn(TAG + "preview of " + v.model + " timed out");
                finishPreview(null);
            }, PREVIEW_TIMEOUT);
        };
        if (delay > 0) timers.preview = setTimeout(fire, delay); else fire();
    }

    function select(plate, opts) {
        opts = opts || {};
        plate = plate || null;
        var changed = plate !== state.selected;
        state.selected = plate;
        safe(markSelected);
        if (opts.scroll) scrollToSelected();
        if (!changed && !opts.force) return;
        safe(renderDetail);
        safe(renderCaption);
        startPreview(opts.delay || 0);
    }

    function step(delta) {
        var list = visible();
        if (!list.length) return;
        var i = -1;
        for (var k = 0; k < list.length; k++) if (list[k].plate === state.selected) i = k;
        var next = list[i < 0 ? 0 : Math.max(0, Math.min(list.length - 1, i + delta))];
        select(next.plate, { delay: BROWSE_DELAY, scroll: true });
    }

    // ---------- camera: rotate / zoom / views / toggles ----------
    // rotate / zoom are batched per animation frame (at most ~60 posts a second); the timeout is only a backup
    // in case the browser throttles animation frames, so a drag can never get lost
    function cancelCamera() {
        if (queued.raf) cancelAnimationFrame(queued.raf);
        clearTimeout(queued.timer);
        queued.raf = 0;
        queued.timer = 0;
    }
    function flushCamera() {
        cancelCamera();
        if (!state.open) { queued.rotate = 0; queued.zoom = 0; return; }
        var t = now();
        if (t - queued.last < 16) { scheduleCamera(); return; }
        queued.last = t;
        if (Math.abs(queued.rotate) >= 0.01) post({ action: "rotate", delta: round(queued.rotate, 2) });
        if (Math.abs(queued.zoom) >= 0.001) post({ action: "zoom", delta: round(queued.zoom, 3) });
        queued.rotate = 0;
        queued.zoom = 0;
    }
    function scheduleCamera() {
        if (queued.raf || queued.timer) return;
        queued.raf = requestAnimationFrame(flushCamera);
        queued.timer = setTimeout(flushCamera, 50);
    }

    // deg > 0 = turn as if the player dragged to the right
    function rotateBy(deg) {
        if (!state.open || !state.selected || !deg) return;
        queued.rotate += deg;
        if (state.view) { state.view = null; safe(renderControls); }
        scheduleCamera();
    }
    // delta > 0 = zoom in
    function zoomBy(delta) {
        if (!state.open || !state.selected || !delta) return;
        queued.zoom += delta;
        scheduleCamera();
    }

    function setView(name) {
        if (VIEWS.indexOf(name) < 0 || !state.open) return;
        state.view = name;
        state.toggles.spin = false; // the game stops the turntable by itself when a view is picked
        post({ action: "view", name: name });
        safe(renderControls);
    }
    function cycleView() { setView(VIEWS[(VIEWS.indexOf(state.view) + 1) % VIEWS.length]); }

    function toggle(name) {
        if (!state.open || !(name in state.toggles)) return;
        var on = !state.toggles[name];
        state.toggles[name] = on;
        if (name === "spin" && on) state.view = null;
        post({ action: name, on: on });
        safe(renderControls);
    }

    // rotate / zoom buttons: one step on press, then keep going while held
    function holdStop() {
        clearTimeout(timers.holdDelay);
        clearInterval(timers.holdRepeat);
        timers.holdDelay = 0;
        timers.holdRepeat = 0;
    }
    function holdStart(fn) {
        holdStop();
        fn(false);
        timers.holdDelay = setTimeout(function () {
            timers.holdRepeat = setInterval(function () {
                if (!state.open) { holdStop(); return; }
                fn(true);
            }, 45);
        }, 350);
    }
    function bindHold(el, fn) {
        el.addEventListener("mousedown", function (e) { if (e.button === 0) holdStart(fn); });
        el.addEventListener("mouseleave", holdStop);
    }

    function dragStart(e) {
        if (!state.open || e.button !== 0) return;
        e.preventDefault();
        if (document.activeElement === searchEl) searchEl.blur();
        openSort(false);
        drag.on = true;
        drag.x = e.clientX;
        document.body.classList.add("dragging");
    }
    function dragMove(e) {
        if (!drag.on) return;
        if (!(e.buttons & 1)) { dragEnd(); return; } // the button was released outside the window
        var dx = e.clientX - drag.x;
        drag.x = e.clientX;
        if (dx) rotateBy((dx / remPx) * DRAG_DEG_PER_REM);
    }
    function dragEnd() {
        if (!drag.on) return;
        drag.on = false;
        document.body.classList.remove("dragging");
    }

    function onWheel(e) {
        if (!state.open) return;
        e.preventDefault();
        if (!e.deltaY) return;
        var n = e.deltaMode === 1 ? e.deltaY / 3 : e.deltaMode === 2 ? e.deltaY : e.deltaY / 100;
        if (Math.abs(n) >= 0.5) n = Math.round(n); // one notch = one step, touchpads scroll smoothly
        n = Math.max(-3, Math.min(3, n));
        zoomBy(-n * ZOOM_STEP); // wheel up (deltaY < 0) zooms in
    }

    // ---------- filters / sort ----------
    function setFilter(f) {
        state.filter = f;
        var els = document.querySelectorAll("[data-filter]");
        for (var i = 0; i < els.length; i++) els[i].classList.toggle("active", els[i].getAttribute("data-filter") === f);
        refreshList(0);
    }

    function openSort(show) {
        var box = $("sortBox");
        if (!box) return;
        var open = show == null ? !box.classList.contains("open") : !!show;
        box.classList.toggle("open", open);
        $("sortMenu").hidden = !open;
    }

    function setSortUI(key) {
        $("sortLabel").textContent = SORT_LABEL[key] || key;
        var items = document.querySelectorAll("[data-sort]");
        for (var i = 0; i < items.length; i++) items[i].classList.toggle("on", items[i].getAttribute("data-sort") === key);
    }

    function setSort(key) {
        if (!SORT_LABEL[key]) return;
        state.sort = key;
        setSortUI(key);
        openSort(false);
        refreshList(0);
        scrollToSelected();
    }

    function setQuery(q, delay) {
        state.query = q;
        $("searchClear").hidden = !q;
        refreshList(delay);
    }

    function resetFilters() {
        searchEl.value = "";
        state.query = "";
        $("searchClear").hidden = true;
        setFilter("all");
    }

    // ---------- actions ----------
    function payload(v) {
        var r = v.raw;
        return {
            vehicle: r.vehicle,
            garage: r.garage,
            index: r.index,
            plate: r.plate,
            type: r.type,
            depotPrice: v.depotPrice,
            stats: { fuel: Number(r.fuel) || 0, engine: Number(r.engine) || 0, body: Number(r.body) || 0 },
        };
    }

    // stop everything that could still be running (timers, drags, pending answers) without telling the game
    function reset() {
        preview.token++;
        preview.loading = false;
        preview.stats = null;
        preview.failed = false;
        clearTimeout(timers.preview);
        clearTimeout(timers.guard);
        holdStop();
        dragEnd();
        cancelCamera();
        queued.rotate = 0;
        queued.zoom = 0;
        openSort(false);
        clearCaption();
        if (searchEl && document.activeElement === searchEl) searchEl.blur();
    }

    function hide() {
        state.open = false;
        reset();
        if (app) {
            app.hidden = true;
            app.classList.remove("enter");
        }
    }

    function close() {
        if (!state.open) return;
        hide();
        post({ action: "nuiFocus" });
    }

    function doAction() {
        var v = current();
        if (!v || !state.open) return;
        var a = actionFor(v);
        if (a.off) return;
        if (a.kind === "take") {
            post({ action: "takeOutVehicle", data: payload(v) });
            close();
        } else if (a.kind === "depot") {
            post({ action: "takeOutDepo", data: payload(v) });
            close();
        } else if (a.kind === "track") {
            post({ action: "trackVehicle", plate: v.plate });
            close();
        }
    }

    // ---------- open ----------
    function open(d) {
        reset();
        var list = d.vehicles;
        if (list && !Array.isArray(list) && typeof list === "object") list = Object.keys(list).map(function (k) { return list[k]; });
        state.resource = d.resourceName || state.resource;
        state.type = d.garageType;
        state.vehicles = (Array.isArray(list) ? list : []).filter(function (v) { return v && typeof v === "object"; }).map(normalize);
        state.filter = "all";
        state.query = "";
        state.sort = "status";
        state.selected = null;
        state.view = null;
        state.toggles = { spin: DEFAULT_TOGGLES.spin, lights: DEFAULT_TOGGLES.lights, doors: DEFAULT_TOGGLES.doors };
        state.open = true;

        searchEl.value = "";
        $("searchClear").hidden = true;
        var fl = document.querySelectorAll("[data-filter]");
        for (var i = 0; i < fl.length; i++) fl[i].classList.toggle("active", fl[i].getAttribute("data-filter") === "all");
        setSortUI("status");
        $("garageKind").textContent = KINDS[d.garageType] || "Garage";
        $("garageName").textContent = d.garageLabel || "Garage";
        $("garageName").classList.toggle("long", String(d.garageLabel || "").length > 22);
        listEl.scrollTop = 0;

        app.hidden = false;
        app.classList.remove("enter");
        void app.offsetWidth; // replay the entry animation
        app.classList.add("enter");
        remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;

        console.log(TAG + "opening " + (d.garageLabel || "garage") + " (" + state.type + ") with " + state.vehicles.length + " vehicles");
        [renderCounts, renderControls, renderList].forEach(safe);
        // the first car takes the stage straight away
        var first = visible()[0];
        select(first ? first.plate : null, { force: true });
    }

    // ---------- events ----------
    document.addEventListener("DOMContentLoaded", function () {
        app = $("app");
        listEl = $("list");
        searchEl = $("search");

        window.addEventListener("message", function (e) {
            var d = e.data || {};
            if (d.action === "VehicleList") {
                try { open(d); } catch (err) {
                    console.error(TAG + "could not open: " + (err && err.stack || err));
                    state.open = true; // Esc must still close whatever did render
                    app.hidden = false;
                }
            } else if (d.action === "close") {
                if (state.open) console.log(TAG + "closed by the game");
                hide();
            }
        });

        // buttons never keep the keyboard focus (Space / Enter are shortcuts here); clicking elsewhere leaves the search
        document.addEventListener("mousedown", function (e) {
            var t = e.target;
            if (!t || !t.closest) return;
            if (!t.closest("#sortBox")) openSort(false);
            var b = t.closest("button");
            if (b) {
                e.preventDefault();
                if (document.activeElement === searchEl && b.id !== "searchClear") searchEl.blur();
            }
        }, true);

        $("closeBtn").addEventListener("click", close);
        $("action").addEventListener("click", doAction);
        $("dFav").addEventListener("click", function () { if (state.selected) toggleFav(state.selected); });

        searchEl.addEventListener("input", function () { setQuery(searchEl.value, SEARCH_DELAY); });
        $("searchClear").addEventListener("click", function () {
            searchEl.value = "";
            setQuery("", 0);
            searchEl.focus();
        });

        var filters = document.querySelectorAll("[data-filter]");
        for (var i = 0; i < filters.length; i++) {
            (function (el) {
                el.addEventListener("click", function () {
                    var f = el.getAttribute("data-filter");
                    // the counters toggle: a second click shows everything again
                    setFilter(el.classList.contains("count") && state.filter === f ? "all" : f);
                });
            })(filters[i]);
        }

        $("sortBtn").addEventListener("click", function () { openSort(); });
        var sorts = document.querySelectorAll("[data-sort]");
        for (var s = 0; s < sorts.length; s++) {
            (function (el) { el.addEventListener("click", function () { setSort(el.getAttribute("data-sort")); }); })(sorts[s]);
        }

        listEl.addEventListener("click", function (e) {
            var t = e.target;
            if (t.closest("[data-reset]")) { resetFilters(); return; }
            var row = t.closest(".row");
            if (!row) return;
            var plate = row.getAttribute("data-plate");
            if (t.closest(".star")) {
                // the list re-sorts: ignore the second click of a double-click so it cannot hit another row
                ignoreRowClicksUntil = now() + 350;
                toggleFav(plate);
                return;
            }
            if (now() < ignoreRowClicksUntil) return;
            lastRowClick = { plate: plate, version: listVersion };
            select(plate);
        });
        // double-click = select + main action, only on the row that got both clicks
        listEl.addEventListener("dblclick", function (e) {
            var row = e.target.closest(".row");
            if (!row || e.target.closest(".star") || now() < ignoreRowClicksUntil) return;
            var plate = row.getAttribute("data-plate");
            if (lastRowClick.plate !== plate || lastRowClick.version !== listVersion) return;
            select(plate);
            doAction();
        });

        var views = document.querySelectorAll("[data-view]");
        for (var v = 0; v < views.length; v++) {
            (function (el) { el.addEventListener("click", function () { setView(el.getAttribute("data-view")); }); })(views[v]);
        }
        var toggles = document.querySelectorAll("[data-toggle]");
        for (var t = 0; t < toggles.length; t++) {
            (function (el) { el.addEventListener("click", function () { toggle(el.getAttribute("data-toggle")); }); })(toggles[t]);
        }

        bindHold($("rotL"), function (repeat) { rotateBy(repeat ? -HOLD_DEG : -BUTTON_DEG); });
        bindHold($("rotR"), function (repeat) { rotateBy(repeat ? HOLD_DEG : BUTTON_DEG); });
        bindHold($("zoomOut"), function (repeat) { zoomBy(repeat ? -ZOOM_STEP / 3 : -ZOOM_STEP); });
        bindHold($("zoomIn"), function (repeat) { zoomBy(repeat ? ZOOM_STEP / 3 : ZOOM_STEP); });

        // the stage: drag to turn the car, wheel to zoom (panels and controls sit above it and never start a drag)
        var dragEl = $("drag");
        dragEl.addEventListener("mousedown", dragStart);
        dragEl.addEventListener("wheel", onWheel, { passive: false });
        window.addEventListener("mousemove", dragMove);
        window.addEventListener("mouseup", function () { holdStop(); dragEnd(); });
        window.addEventListener("blur", function () { holdStop(); dragEnd(); });
        window.addEventListener("resize", function () { remPx = parseFloat(getComputedStyle(document.documentElement).fontSize) || 16; });

        document.addEventListener("keydown", function (e) {
            if (!state.open) return;
            var key = e.key;
            if (key === "Escape" || key === "Esc") {
                e.preventDefault();
                close();
                return;
            }
            if (document.activeElement === searchEl) {
                if (key === "Enter") { e.preventDefault(); searchEl.blur(); }
                return;
            }
            if (e.ctrlKey || e.altKey || e.metaKey) return;
            switch (key.length === 1 ? key.toLowerCase() : key) {
                case "ArrowUp": step(-1); break;
                case "ArrowDown": step(1); break;
                case "ArrowLeft": rotateBy(-KEY_DEG); break;
                case "ArrowRight": rotateBy(KEY_DEG); break;
                case "Enter": if (!e.repeat) doAction(); break;
                case " ": case "Spacebar": if (!e.repeat) toggle("spin"); break;
                case "l": if (!e.repeat) toggle("lights"); break;
                case "o": if (!e.repeat) toggle("doors"); break;
                case "v": if (!e.repeat) cycleView(); break;
                default: return;
            }
            e.preventDefault();
        });
    });
})();

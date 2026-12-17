// vbrp-placer HUD. The game sends { action: 'show' | 'hide' | 'hud' | 'result' | 'copy' }; the only thing sent back
// is 'copyClosed' when the copy box is closed.
(function () {
    "use strict";

    var $ = function (id) { return document.getElementById(id); };
    var app = $("app");
    var resultTimer = null;

    function esc(s) {
        return String(s == null ? "" : s).replace(/[&<>"]/g, function (c) {
            return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c];
        });
    }
    function num(n, d) { return Number(n).toFixed(d == null ? 2 : d); }

    var KIND = { point: "POINT", point4: "POINT + HEADING", box: "ZONE BOX", ped: "PED", vehicle: "VEHICLE", poly: "POLYGON", door: "DOOR" };

    function hud(d) {
        var e = d.entry || {};
        $("grp").textContent = e.group || "";
        $("label").textContent = e.label || "";
        $("kind").textContent = (KIND[e.kind] || e.kind || "") + (e.multi ? " (list)" : "");
        $("idx").textContent = (e.index || 0) + " / " + (e.total || 0);
        var st = $("state");
        st.textContent = e.saved ? "SAVED" : (e.placed ? "PLACED" + (e.multi || e.kind === "poly" ? " x" + e.placed : "") : "");
        $("where").textContent = e.where || "";
        $("hint").textContent = e.hint || "";
        $("savedCount").textContent = (d.saved || 0) + " saved";

        var c = d.cursor || {};
        $("pos").textContent = c.ok ? num(c.x) + ", " + num(c.y) + ", " + num(c.z) : "aim at a surface";
        $("head").textContent = num(c.h || 0, 1);

        var sz = d.size;
        $("sizeRow").hidden = !sz;
        $("sizeKeys").hidden = !(e.kind === "box" || e.kind === "poly");
        if (sz) {
            $("size").textContent = e.kind === "poly" ? "height " + num(sz.height) : "L " + num(sz.length) + "  W " + num(sz.width) + "  H " + num(sz.height);
        }
        $("hState").textContent = d.existing ? "existing: all" : "existing: selected only";

        var pend = $("pend");
        if (d.pending && d.pending.length) {
            pend.textContent = "Goes live when you leave (restarts: " + d.pending.join(", ") + ")";
            pend.hidden = false;
        } else {
            pend.hidden = true;
        }

        var html = "";
        (d.list || []).forEach(function (i) {
            html += '<div class="item' + (i.sel ? " sel" : "") + (i.done ? " saved" : (i.placed ? " placed" : "")) + '"><span class="mark">' +
                (i.done ? "&#10003;" : (i.placed ? "&bull;" : "")) + "</span>" + esc(i.label) + "</div>";
        });
        $("list").innerHTML = html;

        var t = $("toast");
        if (d.toast) { t.textContent = d.toast; t.hidden = false; } else { t.hidden = true; }
    }

    function result(d) {
        $("rLabel").textContent = d.label || "Saved";
        $("rWhere").textContent = d.where || "";
        $("rText").textContent = d.text || "";
        $("result").hidden = false;
        clearTimeout(resultTimer);
        resultTimer = setTimeout(function () { $("result").hidden = true; }, 22000);
    }

    function showCopy(text) {
        var ta = $("cText");
        ta.value = text || "";
        $("copy").hidden = false;
        ta.focus();
        ta.select();
        try { document.execCommand("copy"); } catch (e) { /* the player can press Ctrl+C */ }
    }

    function closeCopy() {
        if ($("copy").hidden) return;
        $("copy").hidden = true;
        fetch("https://" + GetParentResourceName() + "/copyClosed", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: "{}",
        }).catch(function () {});
    }

    function hide() {
        app.hidden = true;
        $("result").hidden = true;
        $("toast").hidden = true;
        $("copy").hidden = true;
        clearTimeout(resultTimer);
    }

    window.addEventListener("message", function (ev) {
        var d = ev.data || {};
        if (d.action === "show") app.hidden = false;
        else if (d.action === "hide") hide();
        else if (d.action === "hud") { app.hidden = false; hud(d); }
        else if (d.action === "result") result(d);
        else if (d.action === "copy") showCopy(d.text);
    });

    document.addEventListener("keydown", function (e) {
        if (e.key === "Escape") closeCopy();
    });
    $("cClose").addEventListener("click", closeCopy);
    $("cCopy").addEventListener("click", function () {
        var ta = $("cText");
        ta.focus();
        ta.select();
        try { document.execCommand("copy"); } catch (e) { /* ignore */ }
    });
})();

(function () {
    "use strict";

    // inline icons so nothing depends on a web font loading
    var ICONS = {
        building: '<svg viewBox="0 0 24 24"><path d="M4 21V3h11v6h5v12h-6v-4h-3v4H4zm3-15v2h2V6H7zm4 0v2h2V6h-2zM7 11v2h2v-2H7zm4 0v2h2v-2h-2zm5 0v2h2v-2h-2zM7 16v2h2v-2H7z"/></svg>',
        bike: '<svg viewBox="0 0 24 24"><path d="M5 11.5a4.5 4.5 0 1 0 0 9 4.5 4.5 0 0 0 0-9zm0 7.2a2.7 2.7 0 1 1 0-5.4 2.7 2.7 0 0 1 0 5.4zM19 11.5a4.5 4.5 0 1 0 0 9 4.5 4.5 0 0 0 0-9zm0 7.2a2.7 2.7 0 1 1 0-5.4 2.7 2.7 0 0 1 0 5.4zM15 3.5a1.9 1.9 0 1 0 0 3.8 1.9 1.9 0 0 0 0-3.8zM11.6 7.4l-3.1 3 2.4 2.4V18h2v-6.2l-1.9-1.9 1.6-1.5 1.6 2.2H18v-2h-2.3l-2-2.9-2.1-.7z"/></svg>',
        key: '<svg viewBox="0 0 24 24"><path d="M12.7 10A5.5 5.5 0 1 0 12 12.8l1.2 1.2H15v2h2v2h3v-3.2l-7.3-4.8zM7.5 9.5a1.5 1.5 0 1 1 0-3 1.5 1.5 0 0 1 0 3z"/></svg>',
        home: '<svg viewBox="0 0 24 24"><path d="M12 3l9 8h-3v9h-5v-6h-2v6H6v-9H3l9-8z"/></svg>',
        star: '<svg viewBox="0 0 24 24"><path d="M12 2l3 6.5 7 .9-5.2 4.8 1.4 7L12 17.8 5.8 21.2l1.4-7L2 9.4l7-.9L12 2z"/></svg>',
    };

    var root, cardsEl, titleEl, subEl, footEl;
    var state = { open: false, canCancel: true, count: 0 };

    function esc(s) {
        return String(s == null ? "" : s).replace(/[&<>"]/g, function (c) {
            return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c];
        });
    }

    function iconHtml(icon) {
        if (!icon) return ICONS.star;
        if (ICONS[icon]) return ICONS[icon];
        return '<i class="' + esc(icon) + '"></i>';
    }

    function post(name, body) {
        fetch("https://" + GetParentResourceName() + "/" + name, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify(body || {}),
        });
    }

    function pick(id) {
        if (!state.open) return;
        state.open = false;
        root.hidden = true;
        post("select", { id: id });
    }

    function cancel() {
        if (!state.open) return;
        if (!state.canCancel) {
            footEl.classList.remove("shake");
            void footEl.offsetWidth;
            footEl.classList.add("shake");
            return;
        }
        state.open = false;
        root.hidden = true;
        post("cancel");
    }

    function open(data) {
        titleEl.textContent = data.title || "Choose";
        subEl.textContent = data.subtitle || "";
        subEl.hidden = !data.subtitle;
        state.canCancel = data.canCancel !== false;

        var html = "";
        (data.options || []).forEach(function (o, i) {
            html +=
                '<div class="card" data-id="' + esc(o.id) + '" style="animation-delay:' + (80 + i * 70) + 'ms">' +
                (i < 9 ? '<span class="num">' + (i + 1) + "</span>" : "") +
                '<div class="ico">' + iconHtml(o.icon) + "</div>" +
                '<div class="label">' + esc(o.label) + "</div>" +
                '<div class="desc">' + esc(o.desc || "") + "</div>" +
                '<div class="tag">' + esc(o.tag || "") + "</div>" +
                '<div class="go">Select</div>' +
                "</div>";
        });
        cardsEl.innerHTML = html;
        state.count = (data.options || []).length;

        footEl.innerHTML = state.canCancel
            ? "<span><kbd>1-9</kbd> or click to choose</span><span><kbd>Esc</kbd> close</span>"
            : '<span><kbd>1-9</kbd> or click to choose</span><span class="need">Pick one to continue</span>';

        root.hidden = false;
        state.open = true;

        var cards = cardsEl.querySelectorAll(".card");
        for (var i = 0; i < cards.length; i++) {
            (function (card) {
                card.addEventListener("click", function () { pick(card.getAttribute("data-id")); });
            })(cards[i]);
        }
    }

    function close() {
        state.open = false;
        root.hidden = true;
        cardsEl.innerHTML = "";
    }

    document.addEventListener("DOMContentLoaded", function () {
        root = document.getElementById("picker");
        cardsEl = document.getElementById("cards");
        titleEl = document.getElementById("title");
        subEl = document.getElementById("subtitle");
        footEl = document.getElementById("foot");

        window.addEventListener("message", function (e) {
            var d = e.data || {};
            if (d.action === "open") open(d.data || {});
            else if (d.action === "close") close();
        });

        document.addEventListener("keydown", function (e) {
            if (!state.open) return;
            if (e.key === "Escape") {
                cancel();
                e.preventDefault();
            } else if (/^[1-9]$/.test(e.key)) {
                var card = cardsEl.querySelectorAll(".card")[parseInt(e.key, 10) - 1];
                if (card) pick(card.getAttribute("data-id"));
            }
        });
    });
})();

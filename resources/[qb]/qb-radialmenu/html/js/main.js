"use strict";

var QBRadialMenu = null;
var toggleConfig = false;
var keybindConfig = false;
$(document).ready(function () {
    window.addEventListener("message", function (event) {
        switch (event.data.action) {
            case "ui":
                toggleConfig = event.data.toggle;
                keybindConfig = event.data.keybind;
                if (event.data.radial) {
                    createMenu(event.data.items);
                    QBRadialMenu.open();
                } else if (QBRadialMenu) {
                    QBRadialMenu.close(true);
                }
                // one set of key handlers only (they used to pile up on every open)
                $(document).off(".vbrp");
                if (toggleConfig === false) {
                    $(document).on("keyup.vbrp", function (e) {
                        if (!QBRadialMenu || !keybindConfig) return;
                        if (e.key == keybindConfig || e.key === String(keybindConfig).toLowerCase()) {
                            QBRadialMenu.close();
                        }
                    });
                } else {
                    $(document).on("keydown.vbrp", function (e) {
                        if (QBRadialMenu && e.key === keybindConfig) QBRadialMenu.close();
                    });
                }
        }
    });
});function ensureDefs() {
    if (document.getElementById("vbrpDefs")) return;
    var NS = "http://www.w3.org/2000/svg";
    var svg = document.createElementNS(NS, "svg");
    svg.setAttribute("id", "vbrpDefs");
    svg.setAttribute("width", "0");
    svg.setAttribute("height", "0");
    svg.setAttribute("style", "position:absolute");
    svg.innerHTML =
        '<defs>' +
        '<linearGradient id="vbrpPink" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ff4f9e"/><stop offset="1" stop-color="#ff7ab8"/></linearGradient>' +
        '<linearGradient id="vbrpCyan" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2fd8ee"/><stop offset="1" stop-color="#7de8f5"/></linearGradient>' +
        '</defs>';
    document.body.appendChild(svg);
}

function createMenu(items) {
    ensureDefs();
    // every open used to add another menu holder on top of the old one
    if (QBRadialMenu && QBRadialMenu.holder) QBRadialMenu.holder.remove();
    QBRadialMenu = new RadialMenu({
        parent: document.body,
        size: 300,
        menuItems: items,
        onClick: function (item) {
            if (item.shouldClose) {
                QBRadialMenu.close(true);
            }

            if (item.items == null && item.shouldClose != null) {
                $.post(
                    "https://qb-radialmenu/selectItem",
                    JSON.stringify({
                        itemData: item,
                    })
                );
            }
        },
    });
    // the badge and the item name sit in the ring's hub now; only a small key hint sits under the ring
    var hint = document.createElement("div");
    hint.className = "hint-pill";
    hint.innerHTML = '<kbd>1-9</kbd> or scroll <span class="sep"></span> <kbd>Esc</kbd> close';
    QBRadialMenu.holder.appendChild(hint);

    // the hint lives outside the svg ring, so it must be hidden/shown by hand or it stays on screen after close
    var menu = QBRadialMenu;
    var setPills = function (on) {
        hint.style.display = on ? "" : "none";
    };
    setPills(false);
    var baseOpen = menu.open, baseClose = menu.close;
    menu.open = function () { setPills(true); return baseOpen.apply(menu, arguments); };
    menu.close = function () { setPills(false); return baseClose.apply(menu, arguments); };
}

// Close on escape pressed
$(document).on("keydown", function (e) {
    switch (e.key) {
        case "Escape":
            if (QBRadialMenu) QBRadialMenu.close();
            break;
    }
});

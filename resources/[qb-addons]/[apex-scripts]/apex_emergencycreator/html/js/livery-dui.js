/* ============================================================
   APEX EMERGENCY CREATOR, livery atlas (DUI page)
   The game samples this page as ONE texture. It is a grid of
   512 x 256 slots; Lua decides which sticker goes in which slot and
   sends the whole layout (again every few seconds, because a DUI can
   miss a message while it loads). Identical layouts are ignored.
   ============================================================ */
(function () {
    'use strict';
    var params = new URLSearchParams(location.search);
    var SIZE = parseInt(params.get('size'), 10) || 2048;
    var SW = 512, SH = 256, COLS = Math.max(1, Math.floor(SIZE / SW));
    var atlas = document.getElementById('atlas');
    atlas.style.width = SIZE + 'px';
    atlas.style.height = SIZE + 'px';
    var slots = {};

    function slotFor(i) {
        if (slots[i]) return slots[i];
        var el = document.createElement('div');
        el.className = 'slot';
        el.style.left = ((i % COLS) * SW) + 'px';
        el.style.top = (Math.floor(i / COLS) * SH) + 'px';
        el.style.width = SW + 'px';
        el.style.height = SH + 'px';
        var box = document.createElement('div');
        box.className = 'box';
        el.appendChild(box);
        atlas.appendChild(el);
        slots[i] = { el: el, box: box, key: null };
        return slots[i];
    }

    function draw(slot) {
        var bx = ApexLivery.boxFor(slot.aspect, SW, SH);
        slot.box.style.left = bx.x + 'px';
        slot.box.style.top = bx.y + 'px';
        slot.box._waiting = null;
        ApexLivery.render(slot.box, slot.spec, bx.w, bx.h);
    }

    function apply(list) {
        var keep = {};
        list.forEach(function (s) {
            keep[s.i] = true;
            var slot = slotFor(s.i);
            if (slot.key === s.key) return;
            slot.key = s.key;
            slot.spec = s.spec;
            slot.aspect = s.aspect;
            draw(slot);
        });
        Object.keys(slots).forEach(function (i) {
            if (!keep[i] && slots[i].key !== null) {
                slots[i].key = null;
                ApexLivery.render(slots[i].box, null, 0, 0);
            }
        });
    }

    // an uploaded image arrives on its own, once: the slots waiting for it draw now
    function image(id, data) {
        if (typeof id !== 'string' || typeof data !== 'string' || data.indexOf('data:image/') !== 0) return;
        id = id.toLowerCase();
        if (ApexLivery.images[id] === data) return;
        ApexLivery.images[id] = data;
        Object.keys(slots).forEach(function (i) {
            var slot = slots[i];
            if (slot.key !== null && slot.spec && ApexLivery.uploadId(slot.spec.url) === id) draw(slot);
        });
    }

    window.addEventListener('message', function (e) {
        var d = e.data;
        if (typeof d === 'string') { try { d = JSON.parse(d); } catch (x) { return; } }
        if (!d) return;
        if (d.type === 'layout') apply(d.slots || []);
        else if (d.type === 'image') image(d.id, d.data);
    });

    // text is fitted to its box; fit again once the web fonts have arrived
    if (document.fonts && document.fonts.addEventListener) {
        document.fonts.addEventListener('loadingdone', function () {
            Object.keys(slots).forEach(function (i) { var b = slots[i].box; if (b._fit) b._fit(); });
        });
    }
    window.__liveryApply = apply;   // harness hooks
    window.__liveryImage = image;
})();

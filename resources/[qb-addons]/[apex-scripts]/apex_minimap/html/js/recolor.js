/* ============================================================
   Apex Minimap Studio: recolor.js
   ------------------------------------------------------------
   Map colour replacement ("turn the sea teal, the land dark").

   ⚠️ TWIN OF tools/make_ytd.js > applyRecolor(). The editor shows
   the result of THIS function and the export bakes the result of
   THAT one, so the two must agree pixel for pixel. Change one,
   change the other: test-recolor.js runs both over the same data
   and fails on the first difference.

   A rule { from, to, tol, on } shifts every colour NEAR `from` by
   the vector (to − from): full weight in the core, fading to 0 at
   the edge of the tolerance. Shifting instead of painting over
   keeps texture and anti-aliasing: a half-grey road edge stays
   half-way, just in the new colour. Rules are measured against the
   ORIGINAL pixel and summed, so a rule never catches another
   rule's output.
   ============================================================ */
'use strict';

(function (root) {

    function parseHex(s) {
        const m = /^#?([0-9a-f]{6}|[0-9a-f]{3})$/i.exec(String(s || '').trim());
        if (!m) { return null; }
        let h = m[1];
        if (h.length === 3) { h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2]; }
        return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)];
    }

    function normalize(rules) {
        if (!Array.isArray(rules)) { return []; }
        const out = [];
        for (const r of rules) {
            if (!r || r.on === false) { continue; }
            const a = parseHex(r.from), b = parseHex(r.to);
            if (!a || !b) { continue; }
            const tol = Math.max(0, Math.min(100, +r.tol || 0));
            const R = 4 + tol * 2.2;
            out.push({ a, d: [b[0] - a[0], b[1] - a[1], b[2] - a[2]], R, core: R * 0.6 });
            if (out.length >= 12) { break; }
        }
        return out;
    }

    /** data = RGBA byte array (ImageData.data), n = pixel count */
    function apply(data, n, rules) {
        const rs = normalize(rules);
        if (!rs.length) { return false; }
        for (let i = 0; i < n; i++) {
            const p = i * 4;
            if (data[p + 3] === 0) { continue; }
            const r0 = data[p], g0 = data[p + 1], b0 = data[p + 2];
            let dr = 0, dg = 0, db = 0;
            for (let k = 0; k < rs.length; k++) {
                const q = rs[k];
                const er = r0 - q.a[0], eg = g0 - q.a[1], eb = b0 - q.a[2];
                const dist = Math.sqrt(er * er + eg * eg + eb * eb);
                if (dist >= q.R) { continue; }
                const w = dist <= q.core ? 1 : (q.R - dist) / (q.R - q.core);
                dr += q.d[0] * w; dg += q.d[1] * w; db += q.d[2] * w;
            }
            if (dr === 0 && dg === 0 && db === 0) { continue; }
            const nr = Math.round(r0 + dr), ng = Math.round(g0 + dg), nb = Math.round(b0 + db);
            data[p] = nr < 0 ? 0 : nr > 255 ? 255 : nr;
            data[p + 1] = ng < 0 ? 0 : ng > 255 ? 255 : ng;
            data[p + 2] = nb < 0 ? 0 : nb > 255 ? 255 : nb;
        }
        return true;
    }

    /** true when a list would change nothing (empty, all off, or invalid) */
    function isEmpty(rules) { return normalize(rules).length === 0; }

    /** Apply to a whole canvas in place (the editor's styled base). */
    function applyToCanvas(cv, rules) {
        if (isEmpty(rules) || !cv.width || !cv.height) { return false; }
        const ctx = cv.getContext('2d');
        const img = ctx.getImageData(0, 0, cv.width, cv.height);
        apply(img.data, cv.width * cv.height, rules);
        ctx.putImageData(img, 0, 0);
        return true;
    }

    const api = { apply, applyToCanvas, normalize, isEmpty, parseHex };
    if (typeof module === 'object' && module.exports) { module.exports = api; }
    else { root.ApexRecolor = api; }

})(typeof window !== 'undefined' ? window : this);

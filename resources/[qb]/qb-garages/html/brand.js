// VBRP brand emblems. Builds an SVG emblem for any car brand name: dark glass badge, gradient ring in the brand's
// colour and the brand's monogram + name. These are our own stylised emblems, NOT the manufacturers' official logos.
// Used by the garage UI (data-URI fallback) and by the generator that writes html/logos/<brand>.svg.
// To use an official logo instead, drop html/logos/<brand-slug>.png (the UI tries .png, then .svg, then this).
(function (root) {
    "use strict";

    // accent colours (from, to) for brands that have a well known colour; every other brand gets a colour from its name
    var PALETTE = {
        "abarth": ["#e10600", "#ff6a3d"], "alfa-romeo": ["#a50021", "#e8c26a"], "aston-martin": ["#0b6b4a", "#7ddbb0"],
        "audi": ["#c9ced6", "#ffffff"], "bentley": ["#0a5a3c", "#d4b86a"], "bmw": ["#1c69d4", "#7fb6ff"],
        "bugatti": ["#1d4ed8", "#e11d2e"], "cadillac": ["#b08d2f", "#f3dc8a"], "chevrolet": ["#c9a227", "#ffe27a"],
        "dodge": ["#d11f2f", "#ff7a59"], "ferrari": ["#d40000", "#ff4d3a"], "ford": ["#1d4a9c", "#6ea8ff"],
        "honda": ["#cc0000", "#ff6b6b"], "hyundai": ["#0d4ea8", "#6fb1ff"], "jaguar": ["#8a8f98", "#e5e7eb"],
        "jeep": ["#3f6b2a", "#9be072"], "koenigsegg": ["#e9e9ee", "#ffb703"], "lamborghini": ["#f5b800", "#ffe066"],
        "land-rover": ["#00613c", "#6fe3a8"], "lexus": ["#b8bcc4", "#ffffff"], "lotus": ["#1f7a3d", "#f5d90a"],
        "man": ["#c1121f", "#ff8d8d"], "maserati": ["#123b8c", "#7aa7ff"], "mazda": ["#7a8190", "#e6e9ef"],
        "mclaren": ["#ff8000", "#ffc266"], "mercedes-benz": ["#9aa3b0", "#ffffff"], "mercedes-amg": ["#9aa3b0", "#00d2be"],
        "mini": ["#c8102e", "#ffffff"], "mitsubishi": ["#d4001a", "#ff7a7a"], "nissan": ["#c3002f", "#ff8aa0"],
        "pagani": ["#b08a4a", "#f1d9a0"], "peugeot": ["#1b3a8c", "#7aa0ff"], "porsche": ["#b89a3e", "#f7e08a"],
        "renault": ["#f2c400", "#fff08a"], "rolls-royce": ["#7a1f3d", "#e7d3a0"], "scania": ["#1f4ea3", "#e11d2e"],
        "subaru": ["#0f4fa8", "#ffd43b"], "suzuki": ["#d0021b", "#8ab4ff"], "tesla": ["#e31937", "#ffffff"],
        "toyota": ["#d0021b", "#ff8a8a"], "volvo": ["#1f3f7a", "#8fb4ff"], "volkswagen": ["#0b3a82", "#6fa8ff"]
    };

    function slug(name) {
        return String(name == null ? "" : name).toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "") || "unknown";
    }

    function hash(s) {
        var h = 0;
        for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0;
        return h;
    }

    function colors(name) {
        var k = slug(name);
        if (PALETTE[k]) return PALETTE[k];
        var hue = hash(k) % 360;
        return ["hsl(" + hue + ",80%,52%)", "hsl(" + ((hue + 40) % 360) + ",90%,68%)"];
    }

    var MONO = { "mercedes-amg": "AMG", "mercedes-benz": "MB" };

    function monogram(name) {
        if (MONO[slug(name)]) return MONO[slug(name)];
        var words = String(name || "?").replace(/[^A-Za-z0-9 \-]/g, "").split(/[\s\-]+/).filter(Boolean);
        if (!words.length) return "?";
        if (words.length > 1) return (words[0][0] + words[1][0]).toUpperCase();
        var w = words[0];
        return (w.length <= 3 ? w : w[0]).toUpperCase();
    }

    function esc(s) {
        return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; });
    }

    // four outlines picked by name so brands look different from each other
    function shape(kind, attrs) {
        switch (kind) {
            case 1: return '<path d="M100 10 L176 34 V102 C176 142 142 172 100 190 C58 172 24 142 24 102 V34 Z" ' + attrs + "/>";
            case 2: return '<path d="M100 8 L172 50 V134 L100 192 L28 134 V50 Z" ' + attrs + "/>";
            case 3: return '<rect x="22" y="22" width="156" height="156" rx="46" ' + attrs + "/>";
            default: return '<circle cx="100" cy="100" r="86" ' + attrs + "/>";
        }
    }

    function svg(name) {
        var label = String(name || "Vehicle");
        var key = slug(label);
        var c = colors(label);
        var kind = hash(key) % 4;
        var mono = monogram(label);
        var monoSize = mono.length >= 3 ? 56 : mono.length === 2 ? 70 : 92;
        var nameText = label.toUpperCase();
        var nameSize = Math.max(7, Math.min(15, (92 / Math.max(5, nameText.length) - 1) / 0.62)); // keeps the name inside the outline
        var id = "b" + hash(key).toString(36);

        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200" width="200" height="200" role="img" aria-label="' + esc(label) + '">' +
            "<defs>" +
            '<linearGradient id="' + id + 'r" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + c[0] + '"/><stop offset="1" stop-color="' + c[1] + '"/></linearGradient>' +
            '<linearGradient id="' + id + 'f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1d2335"/><stop offset="1" stop-color="#0b0e17"/></linearGradient>' +
            '<radialGradient id="' + id + 'g" cx="50%" cy="38%" r="60%"><stop offset="0" stop-color="' + c[0] + '" stop-opacity=".35"/><stop offset="1" stop-color="' + c[0] + '" stop-opacity="0"/></radialGradient>' +
            "</defs>" +
            shape(kind, 'fill="url(#' + id + 'f)" stroke="url(#' + id + 'r)" stroke-width="7"') +
            shape(kind, 'fill="url(#' + id + 'g)" stroke="none"') +
            '<g transform="translate(100 100) scale(.82) translate(-100 -100)">' + shape(kind, 'fill="none" stroke="rgba(255,255,255,.16)" stroke-width="2"') + "</g>" +
            '<text x="100" y="' + (mono.length === 1 ? 118 : 112) + '" text-anchor="middle" font-family="Segoe UI,Arial,sans-serif" font-weight="800" font-size="' + monoSize + '" fill="url(#' + id + 'r)">' + esc(mono) + "</text>" +
            '<text x="100" y="152" text-anchor="middle" font-family="Segoe UI,Arial,sans-serif" font-weight="700" font-size="' + nameSize.toFixed(1) + '" letter-spacing="1" fill="#f4f6fb">' + esc(nameText) + "</text>" +
            '<circle cx="86" cy="168" r="2.6" fill="#ff4f9e"/><circle cx="100" cy="168" r="2.6" fill="#f4f6fb" fill-opacity=".7"/><circle cx="114" cy="168" r="2.6" fill="#2fd8ee"/>' +
            "</svg>";
    }

    function dataUri(name) {
        return "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg(name));
    }

    var api = { slug: slug, svg: svg, dataUri: dataUri, monogram: monogram, colors: colors, brands: Object.keys(PALETTE) };
    if (typeof module !== "undefined" && module.exports) module.exports = api;
    else root.VBRPBrand = api;
})(typeof window !== "undefined" ? window : this);

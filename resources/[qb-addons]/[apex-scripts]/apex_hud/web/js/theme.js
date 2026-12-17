// APEX HUD — theme engine. Derives the full token set from a tiny settings
// object (accent, canvas, glow, radius, opacity), per the Apex design system:
// brand ramp by HSL lightness, ink by real WCAG contrast, surfaces by fixed
// interpolation fractions. Every tint is precomputed rgba — the CEF build in
// FiveM renders color-mix() with var() as `initial`, so none of that here.
(function () {
  window.APX = window.APX || {};

  function hexToRgb(hex) {
    let h = (hex || '').replace('#', '').trim();
    if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
    const n = parseInt(h || '000000', 16);
    return { r: (n >> 16) & 255, g: (n >> 8) & 255, b: n & 255 };
  }
  function rgbToHex(r, g, b) {
    const c = (v) => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, '0');
    return '#' + c(r) + c(g) + c(b);
  }
  function rgbToHsl({ r, g, b }) {
    r /= 255; g /= 255; b /= 255;
    const max = Math.max(r, g, b), min = Math.min(r, g, b);
    let h = 0, s = 0;
    const l = (max + min) / 2;
    if (max !== min) {
      const d = max - min;
      s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
      if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
      else if (max === g) h = (b - r) / d + 2;
      else h = (r - g) / d + 4;
      h /= 6;
    }
    return { h, s, l };
  }
  function hslToRgb({ h, s, l }) {
    if (s === 0) { const v = l * 255; return { r: v, g: v, b: v }; }
    const q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    const p = 2 * l - q;
    const f = (t) => {
      if (t < 0) t += 1; if (t > 1) t -= 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    };
    return { r: f(h + 1 / 3) * 255, g: f(h) * 255, b: f(h - 1 / 3) * 255 };
  }
  function shiftL(hex, dl) {
    const hsl = rgbToHsl(hexToRgb(hex));
    hsl.l = Math.max(0, Math.min(1, hsl.l + dl));
    const { r, g, b } = hslToRgb(hsl);
    return rgbToHex(r, g, b);
  }
  function luminance(hex) {
    const { r, g, b } = hexToRgb(hex);
    const f = (v) => {
      v /= 255;
      return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
  }
  function inkFor(hex) {
    const L = luminance(hex);
    return (1.05 / (L + 0.05)) >= ((L + 0.05) / 0.05) ? '#FFFFFF' : '#09090A';
  }
  function alpha(hex, a) {
    const { r, g, b } = hexToRgb(hex);
    return 'rgba(' + Math.round(r) + ',' + Math.round(g) + ',' + Math.round(b) + ',' + a + ')';
  }
  function mix(hexA, hexB, t) {
    const a = hexToRgb(hexA), b = hexToRgb(hexB);
    return rgbToHex(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);
  }

  // pole = interpolation target for surfaces/text (white on dark canvases)
  function poleFor(canvas) {
    return luminance(canvas) < 0.35 ? '#FFFFFF' : '#0B0B0C';
  }

  function build(t) {
    const accent = t.accent || '#1F5EFF';
    const canvas = t.canvas || '#0A0A0B';
    const pole = poleFor(canvas);
    const glow = t.glow == null ? 1 : t.glow;
    const rad = t.radius == null ? 1 : t.radius;
    const op = t.opacity == null ? 0.94 : t.opacity;

    const sf = (f) => mix(canvas, pole, f);
    const tokens = {
      acc: accent,
      acc600: shiftL(accent, -0.09),
      acc400: shiftL(accent, 0.12),
      acc300: shiftL(accent, 0.20),
      accInk: inkFor(accent),
      accA06: alpha(accent, 0.06), accA10: alpha(accent, 0.10), accA12: alpha(accent, 0.12),
      accA15: alpha(accent, 0.15), accA22: alpha(accent, 0.22), accA28: alpha(accent, 0.28),
      accA40: alpha(accent, 0.40), accA55: alpha(accent, 0.55),
      sf0: canvas,
      sf1: sf(0.037), sf2: sf(0.066), sf3: sf(0.102), sf4: sf(0.131),
      ln1: sf(0.086), ln2: sf(0.131), ln3: sf(0.19),
      tx1: mix(pole, canvas, 0.04),
      tx2: mix(pole, canvas, 0.28),
      tx3: mix(pole, canvas, 0.45),
      tx4: mix(pole, canvas, 0.62),
      ok: '#34C77B', warn: '#E5A93C', err: '#E5564B', info: '#4E9CE5',
    };

    const vars = {
      '--acc': tokens.acc, '--acc-600': tokens.acc600, '--acc-400': tokens.acc400,
      '--acc-300': tokens.acc300, '--acc-ink': tokens.accInk,
      '--acc-a06': tokens.accA06, '--acc-a10': tokens.accA10, '--acc-a12': tokens.accA12,
      '--acc-a15': tokens.accA15, '--acc-a22': tokens.accA22, '--acc-a28': tokens.accA28,
      '--acc-a40': tokens.accA40, '--acc-a55': tokens.accA55,
      '--sf-0': alpha(tokens.sf0, Math.min(1, op + 0.02)),
      '--sf-1': alpha(tokens.sf1, op),
      '--sf-2': alpha(tokens.sf2, op),
      '--sf-3': alpha(tokens.sf3, Math.min(1, op + 0.03)),
      '--sf-4': alpha(tokens.sf4, Math.min(1, op + 0.04)),
      '--sf-2-solid': tokens.sf2, '--sf-3-solid': tokens.sf3,
      '--ln-1': alpha(pole, 0.075), '--ln-2': alpha(pole, 0.115), '--ln-3': alpha(pole, 0.19),
      '--tx-1': tokens.tx1, '--tx-2': tokens.tx2, '--tx-3': tokens.tx3, '--tx-4': tokens.tx4,
      '--ok': tokens.ok, '--warn': tokens.warn, '--err': tokens.err, '--info': tokens.info,
      '--ok-a12': alpha(tokens.ok, 0.12), '--warn-a12': alpha(tokens.warn, 0.12),
      '--err-a12': alpha(tokens.err, 0.12), '--err-a30': alpha(tokens.err, 0.30),
      '--r-xs': (3 * rad).toFixed(1) + 'px',
      '--r-sm': (5 * rad).toFixed(1) + 'px',
      '--r': (8 * rad).toFixed(1) + 'px',
      '--r-lg': (14 * rad).toFixed(1) + 'px',
      '--glow': '0 8px 28px -8px ' + alpha(accent, 0.55 * glow),
      '--glow-soft': '0 0 22px -4px ' + alpha(accent, 0.35 * glow),
      '--glow-dot': '0 0 10px ' + alpha(accent, 0.8 * glow),
      '--track': alpha(pole, 0.13),
      '--well': 'inset 0 1px 2px rgba(0,0,0,.4)',
      '--toplight': 'inset 0 1px 0 rgba(255,255,255,.06)',
      '--glass': 'rgba(255,255,255,.07)',
      '--shadow-sm': '0 2px 8px rgba(0,0,0,.4)',
      '--shadow-md': '0 8px 24px -6px rgba(0,0,0,.55), 0 2px 6px rgba(0,0,0,.35)',
      '--shadow-lg': '0 20px 50px -12px rgba(0,0,0,.65), 0 4px 12px rgba(0,0,0,.4)',
      '--shadow-xl': '0 44px 96px -20px rgba(0,0,0,.78), 0 8px 24px -8px rgba(0,0,0,.55)',
    };
    return { tokens: tokens, vars: vars };
  }

  function apply(themeSettings) {
    const { tokens, vars } = build(themeSettings);
    const root = document.documentElement;
    for (const k in vars) root.style.setProperty(k, vars[k]);
    APX.themeTokens = tokens;
    return tokens;
  }

  // Per-widget accent override: computes a local ramp and sets it on the node.
  function applyWidgetAccent(node, accentHex, glow) {
    if (!accentHex) {
      ['--acc', '--acc-600', '--acc-400', '--acc-300', '--acc-ink', '--acc-a06', '--acc-a10',
       '--acc-a12', '--acc-a15', '--acc-a22', '--acc-a28', '--acc-a40', '--acc-a55',
       '--glow', '--glow-soft', '--glow-dot'].forEach((v) => node.style.removeProperty(v));
      return;
    }
    const g = glow == null ? 1 : glow;
    node.style.setProperty('--acc', accentHex);
    node.style.setProperty('--acc-600', shiftL(accentHex, -0.09));
    node.style.setProperty('--acc-400', shiftL(accentHex, 0.12));
    node.style.setProperty('--acc-300', shiftL(accentHex, 0.20));
    node.style.setProperty('--acc-ink', inkFor(accentHex));
    node.style.setProperty('--acc-a06', alpha(accentHex, 0.06));
    node.style.setProperty('--acc-a10', alpha(accentHex, 0.10));
    node.style.setProperty('--acc-a12', alpha(accentHex, 0.12));
    node.style.setProperty('--acc-a15', alpha(accentHex, 0.15));
    node.style.setProperty('--acc-a22', alpha(accentHex, 0.22));
    node.style.setProperty('--acc-a28', alpha(accentHex, 0.28));
    node.style.setProperty('--acc-a40', alpha(accentHex, 0.40));
    node.style.setProperty('--acc-a55', alpha(accentHex, 0.55));
    node.style.setProperty('--glow', '0 8px 28px -8px ' + alpha(accentHex, 0.55 * g));
    node.style.setProperty('--glow-soft', '0 0 22px -4px ' + alpha(accentHex, 0.35 * g));
    node.style.setProperty('--glow-dot', '0 0 10px ' + alpha(accentHex, 0.8 * g));
  }

  APX.theme = { build, apply, applyWidgetAccent, alpha, shiftL, inkFor, mix, hexToRgb };
})();

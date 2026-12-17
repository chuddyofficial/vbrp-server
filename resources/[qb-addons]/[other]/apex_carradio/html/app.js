/* apex_carradio · Vaultline Drive NUI */
'use strict';

const RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'apex_carradio';
function post(name, data) {
  return fetch(`https://${RES}/${name}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data || {}),
  }).then(r => r.json()).catch(() => null);
}

const $ = id => document.getElementById(id);
const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
const esc = s => String(s == null ? '' : s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const pad2 = n => String(n).padStart(2, '0');
const fmtTime = s => `${Math.floor(s / 60)}:${pad2(Math.floor(s % 60))}`;
const initials = n => String(n || '?').split(' ').map(x => x[0]).join('').slice(0, 2).toUpperCase();
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

/* the icon tiles */
function shade(hex, pct) {
  const n = parseInt(hex.slice(1), 16);
  const r = clamp(((n >> 16) & 255) + pct, 0, 255);
  const g = clamp(((n >> 8) & 255) + pct, 0, 255);
  const b = clamp((n & 255) + pct, 0, 255);
  return `rgb(${r},${g},${b})`;
}
function hexToHsl(hex) {
  const n = parseInt(hex.slice(1), 16);
  const r = ((n >> 16) & 255) / 255, g = ((n >> 8) & 255) / 255, b = (n & 255) / 255;
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn;
  let h = 0;
  if (d) {
    if (mx === r) h = ((g - b) / d) % 6;
    else if (mx === g) h = (b - r) / d + 2;
    else h = (r - g) / d + 4;
    h *= 60; if (h < 0) h += 360;
  }
  const l = (mx + mn) / 2;
  const s = d ? d / (1 - Math.abs(2 * l - 1)) : 0;
  return [h, s * 100, l * 100];
}
/* ═══ TRANSLATION ══════════════════════════════════════════════════
   One function and one sweep, and between them they cover the whole
   interface.

   L(key, vars)  looks the key up in the driver's language, falls back
                 to English key-by-key (not file-by-file — a half
                 finished translation shows English for the parts it is
                 missing rather than blanks), and falls back to the KEY
                 itself if even English has not got it, which is loud
                 enough to notice in testing and harmless in the field.

   applyI18n()   walks the static markup once and fills in everything
                 carrying data-i18n / data-i18n-ph / data-i18n-title.

   ⚠ WHY THE SWEEP EXISTS AT ALL. Roughly half the strings in this unit
   are not built by JavaScript — they are typed into index.html, which
   is a fifteen-hundred-line document. Rewriting every one of them as a
   JS template would be a fortnight of work and would move the layout
   into the code for no benefit. The attribute is the cheap half of the
   job: mark the element, and it is translated on boot and on every
   language change, for every language, for ever.

   ⚠ AND IT RUNS BEFORE #app IS UNHIDDEN. The sweep is called from
   onOpen ahead of the reveal, in the same task, so no frame is ever
   painted with the English placeholders showing through. */
let LOC = 'en';
function L(key, vars) {
  const packs = window.CP_LOCALES || {};
  /* ⚠ AN EMPTY STRING IS AN ANSWER, NOT A MISS. This chain used to be
     `pack[key] || en[key] || key`, and '' is falsy — so every key that
     is deliberately blank fell through to printing its own name. The
     Calendar shipped with `'hint.calendar': ''` and its header read
     "HINT.CALENDAR" in every language. Presence is what decides the
     fallback now, not truthiness. */
  const pack = packs[LOC] || {}, en = packs.en || {};
  const s = pack[key] != null ? pack[key] : (en[key] != null ? en[key] : key);
  if (!vars) return s;
  return s.replace(/\{(\w+)\}/g, (m, k) => (vars[k] != null ? vars[k] : m));
}
/* every language the file actually ships, for the Settings picker */
function locales() {
  return Object.keys(window.CP_LOCALES || { en: 1 });
}
/* ⚠ A LANGUAGE IS NAMED IN ITSELF, never in the language you happen to
   be reading. A driver hunting for their own in a list they cannot read
   is looking for "Português", not for "Portuguese" — so this reaches
   into that pack rather than going through L(). */
function localeName(code) {
  const p = (window.CP_LOCALES || {})[code];
  return (p && p['lang.name']) || code;
}
function setLocale(code) {
  LOC = (window.CP_LOCALES && window.CP_LOCALES[code]) ? code : 'en';
  document.documentElement.lang = LOC;
}
/* the tag handed to toLocaleDateString & co, so "Thursday 18 September"
   is written by the browser in the driver's language. A pack can name
   its own with 'lang.tag'; a language nobody listed falls back to its
   two-letter code, which the browser understands on its own. */
const DATE_TAGS = { en: 'en-GB', pt: 'pt-PT', es: 'es-ES', fr: 'fr-FR', de: 'de-DE' };
function dateLocale() {
  const p = (window.CP_LOCALES || {})[LOC];
  return (p && p['lang.tag']) || DATE_TAGS[LOC] || LOC;
}
/* ═══ TWO KINDS OF KEY, ONE FUNCTION ═══════════════════════════════
   The first two hundred strings were given semantic keys ('nav.go').
   The other nine hundred are keyed by THEIR OWN ENGLISH TEXT:
   L('Open live video'). L() already falls back to the key when no
   pack has it, so an English-text key needs no entry in `en` at all —
   the key IS the English — and a language that has not translated it
   yet shows the English rather than a blank.

   N() marks a string that is DEFINED at load but DISPLAYED later (a
   top-level table of labels). It returns its argument untouched; it
   exists so the key can be found by the locale audit, and so nobody
   is tempted to call L() at load, where the language is not known
   yet and the answer would be frozen in English for the session. The
   place that prints the value calls L() on it. */
const N = s => s;

/* ═══ THE STATIC SWEEP ═════════════════════════════════════════════
   index.html carries a few hundred words of its own: headings, button
   labels, the key legend of the parking overlay. Tagging every one of
   them with data-i18n means a wrapper span wherever text sits next to
   an icon, and a span is a new flex child — it changes the layout it
   was only supposed to label.

   So the markup is left alone and read instead. This runs ONCE, here,
   before a single line of the app has touched the DOM: every text
   node and every placeholder/title that contains words is recorded
   with its English. applyI18n() then writes the driver's language
   into exactly those nodes.

   ⚠ A NODE THE APP HAS SINCE WRITTEN TO IS NO LONGER OURS. `last` is
   what the sweep itself wrote; if the node now says anything else, a
   render function owns it (and translates it itself), so the sweep
   lets go of it for good. Assigning textContent replaces the text
   node outright, which disconnects the old one — same outcome. */
const I18N_STATIC = (function () {
  const texts = [], attrs = [];
  if (!document.body || !document.createTreeWalker) return { texts, attrs };
  const WORDS = /[A-Za-z]{2}/;
  const skipped = n => {
    for (let p = n.parentNode; p && p !== document.body; p = p.parentNode) {
      const t = p.nodeName;
      if (t === 'SCRIPT' || t === 'STYLE' || t === 'TEMPLATE') return true;
      if (p.hasAttribute && p.hasAttribute('data-i18n')) return true;
    }
    return false;
  };
  const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  for (let n = w.nextNode(); n; n = w.nextNode()) {
    const raw = n.nodeValue;
    const key = raw.replace(/\s+/g, ' ').trim();
    if (key.length < 2 || !WORDS.test(key) || skipped(n)) continue;
    texts.push({ n, key, lead: raw.match(/^\s*/)[0], trail: raw.match(/\s*$/)[0], last: raw });
  }
  [['placeholder', 'data-i18n-ph'], ['title', 'data-i18n-title'], ['aria-label', null]].forEach(([a, own]) => {
    document.querySelectorAll('[' + a + ']').forEach(e => {
      const v = e.getAttribute(a);
      if (!v || !WORDS.test(v) || (own && e.hasAttribute(own))) return;
      attrs.push({ e, a, key: v, last: v });
    });
  });
  return { texts, attrs };
})();
function applyI18n() {
  document.querySelectorAll('[data-i18n]').forEach(n => {
    n.textContent = L(n.getAttribute('data-i18n'));
  });
  document.querySelectorAll('[data-i18n-ph]').forEach(n => {
    n.placeholder = L(n.getAttribute('data-i18n-ph'));
  });
  document.querySelectorAll('[data-i18n-title]').forEach(n => {
    n.title = L(n.getAttribute('data-i18n-title'));
  });
  I18N_STATIC.texts.forEach(t => {
    if (!t.n.isConnected || t.n.nodeValue !== t.last) return;
    const v = t.lead + L(t.key) + t.trail;
    if (v !== t.last) { t.n.nodeValue = v; t.last = v; }
  });
  I18N_STATIC.attrs.forEach(t => {
    if (!t.e.isConnected || t.e.getAttribute(t.a) !== t.last) return;
    const v = L(t.key);
    if (v !== t.last) { t.e.setAttribute(t.a, v); t.last = v; }
  });
}
/* ⚠ THE LANGUAGE HAS TO BE KNOWN BEFORE THE TABLET IS EVER OPENED. It
   used to arrive with the `open` payload and nowhere else — but the
   drive HUD, the incoming-call card and the assistant are all on
   screen with the tablet SHUT, and on a fresh session they came up in
   English for a driver whose unit is in German. So the page asks for
   it as soon as it has loaded. The client may not be listening yet on
   a cold start (the NUI can beat the Lua to it), hence the retries;
   once the tablet has been opened the answer is already known and a
   late reply must not undo a change the driver has just made. */
(function askLocale(tries) {
  post('locale').then(r => {
    if (r && typeof r.locale === 'string') {
      if (S.open || S.locale === r.locale) return;
      S.locale = r.locale;
      setLocale(r.locale);
      applyI18n();
    } else if (tries > 0) {
      setTimeout(() => askLocale(tries - 1), 2000);
    }
  });
})(5);
/* the app catalogue is data, so its names and hints are looked up at
   RENDER time rather than baked in — see APPS below, whose `name` and
   `hint` are now only the English fallbacks */
function appName(a) { return L('app.' + a.id); }
function appHint(a) { return L('hint.' + a.id); }

/* ── the fallback tile's wash ─────────────────────────────────────
   Only reached for an app with no drawn artwork in TILE_ART (a server
   that adds one of its own). Three stops rather than two: the middle
   one is what stops a saturated colour going muddy through its own
   midtones, which a straight light-to-dark blend does.

   `tr-<id>` is the rim — bright along the top edge, dark by the
   bottom. It predates the shared #icon-rim and is kept because it is
   tinted by the app's own hue; the drawn tiles use the shared one. */
function tileGrad(id, c) {
  const [h, s, l] = hexToHsl(c);
  const st = (dl, ds) =>
    `hsl(${Math.round(h)},${clamp(Math.round(s + (ds || 0)), 0, 100)}%,${clamp(Math.round(l + dl), 6, 94)}%)`;
  return (
    `<linearGradient id="tg-${id}" x1=".12" y1="0" x2=".88" y2="1">` +
      `<stop offset="0" stop-color="${st(13, -5)}"/>` +
      `<stop offset=".52" stop-color="${st(0, 2)}"/>` +
      `<stop offset="1" stop-color="${st(-13, 6)}"/>` +
    `</linearGradient>` +
    /* the rim: light along the top edge, gone by the bottom */
    `<linearGradient id="tr-${id}" x1="0" y1="0" x2="0" y2="1">` +
      `<stop offset="0" stop-color="#fff" stop-opacity=".42"/>` +
      `<stop offset=".45" stop-color="#fff" stop-opacity=".10"/>` +
      `<stop offset="1" stop-color="#000" stop-opacity=".16"/>` +
    `</linearGradient>`
  );
}

/* Glyph scale per icon. A few marks are drawn tighter or looser than
   the rest inside their 24-grid, so they are nudged here to make the
   OPTICAL size match across the grid — the alternative is redrawing
   six symbols to suit one context and breaking them everywhere else. */
const TILE_SCALE = { nav: 0.94, sos: 0.96, signal: 0.9, lib: 0.9, play: 0.9, heart: 0.98, globe: 0.96 };

/* ═══ THE ICONS ════════════════════════════════════════════════════
   ⚠ WHY THERE IS NOW ARTWORK PER APP AND NOT ONE GENERATOR.

   The old tileArt() was a single function: take the app's colour, make
   a gradient of it, stamp the 24-grid outline glyph on top in white at
   stroke-width 1.85. Twenty-four tiles, one recipe. It was tidy, and it
   is precisely why the grid did not look like a phone home screen — it
   looked like an ICON SET. Two things gave it away instantly:

     · EVERY GLYPH WAS AN OUTLINE. Look at a real home screen: the
       handset in Phone, the bubble in Messages, the note in Music are
       SOLID shapes. Hairline outlines at 76px read as a Material or
       Feather set, never as a phone icon.
     · EVERY TILE WAS THE SAME TILE. Phone icons are not one glyph
       treatment recoloured — Maps is a piece of map, Calendar is the
       date in red and black on white, Notes is a yellow band over
       ruled paper, Calculator is a keypad, Clock is a clock face.
       Recognition on a home screen comes from each icon being its own
       picture, and a colour swatch behind a common glyph cannot do it.

   So each app gets drawn artwork on a 96 grid, in the idiom of its
   real counterpart, and the shared parts of the treatment (vertical
   wash, top-lit rim, gloss) stay shared so the set still reads as one
   system. Three helpers cover the cases:

     tileSvg   the frame: wash, artwork, gloss, rim
     tGear     a generated cog, for Settings
     tText     a letterform — the parking P is a letter in the real
               thing, and drawing a letter as a shape always shows

   ⚠ NOTHING IN HERE REUSES THE UI SPRITE ANY MORE, and that is the
   point rather than an oversight. The sprite's glyphs are drawn to be
   STROKED at 1.7 on a 24 grid — they are hairline drawings, and their
   interiors are the holes in those drawings, not the bodies of the
   objects. Filling one gives a thin, wiry version of the mark (the
   handset was the clearest case); stroking one gives an outline glyph
   on a coloured wash, which IS the generated-looking set this replaced.
   Both were tried and both are gone. If a new app needs a tile, draw
   the artwork; do not reach into the sprite.

   ⚠ EVERYTHING DRAWN IN HERE MUST STATE ITS OWN fill AND stroke.
   `.tile-art` sets `fill:none; stroke:none` on the <svg> root and both
   properties INHERIT, so a shape that omits them is drawn perfectly and
   painted with nothing. That is not a hypothetical: it is invisible on
   screen and looks like the icon failed to load. */

/* ── a gear, GENERATED ────────────────────────────────────────────
   `n` teeth about the tile centre: a tip arc, a flank, a valley arc,
   a flank, repeated all the way round.

   ⚠ It is computed rather than drawn, and that is not laziness. A cog
   traced by eye is never quite symmetric and never quite centred, and
   at 76px "not quite" reads as a wheel that wobbles — the eye is
   extremely good at spotting rotational asymmetry and extremely bad at
   saying why something looks wrong. Every coordinate here comes off
   the same two radii and the same angular step, so it cannot drift.

   Sweep flag 1 is clockwise ON SCREEN because SVG's y axis points
   down, which is the same direction the angle runs — get that pair
   the wrong way round and every tooth turns inside out. */
function tGear(n, rTip, rRoot, tipDeg, flankDeg) {
  const step = 360 / n, half = (tipDeg || 15) / 2, flank = flankDeg || 3.5;
  const P = (r, a) => {
    const t = (a - 90) * Math.PI / 180;
    return (48 + r * Math.cos(t)).toFixed(2) + ' ' + (48 + r * Math.sin(t)).toFixed(2);
  };
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = i * step;
    d += (i ? 'L' : 'M') + P(rTip, a - half);
    d += `A${rTip} ${rTip} 0 0 1 ${P(rTip, a + half)}`;
    d += 'L' + P(rRoot, a + half + flank);
    d += `A${rRoot} ${rRoot} 0 0 1 ${P(rRoot, a + step - half - flank)}`;
  }
  return d + 'Z';
}
const T_FONT = 'Manrope, system-ui, sans-serif';
/* a text glyph — the honest answer for SOS and the parking P, which are
   letterforms in the real thing and look drawn-by-hand as outlines */
function tText(txt, size, y, weight, fill, tracking) {
  return `<text x="48" y="${y}" text-anchor="middle" font-family="${T_FONT}" ` +
    `font-size="${size}" font-weight="${weight || 800}" fill="${fill || '#fff'}" ` +
    `letter-spacing="${tracking || 0}" stroke="none">${txt}</text>`;
}

/* ── the artwork, one entry per app id ───────────────────────────
   `bg` is [top, bottom] of the vertical wash — phone gradients run down
   the tile, not across it, and getting that axis wrong is half of why
   a hand-made set looks off. `defs` is optional extra gradient markup
   for the few tiles whose mark needs its own.

   ⚠ THE GROUNDS ARE DELIBERATELY NOT ALL SATURATED, and this is the
   single biggest thing that separates a real home screen from a set of
   coloured swatches. Count them on any real phone: health, photos,
   reminders, files, a browser, a wallet, notes, a calendar, a shop,
   and a home app are all WHITE or near-white tiles with a coloured
   mark on them; a camera, a clock, a compass and a calculator are near
   BLACK. Barely half the screen is a saturated tile with a white glyph.
   A set where every tile is saturated reads as generated no matter how
   good the individual glyphs are, because the eye navigates a home
   screen by ground first and mark second.

   So the split here follows that: light grounds for Navigation,
   Wallet, Notes, Calendar, Diagnostics, Dispatch and Vehicle;
   dark for Cameras, Calculator, Trip and Compass; saturated for the
   rest. Nothing in here is an outline glyph on a wash any more. */
const TILE_ART = {
  /* ── Navigation ───────────────────────────────────────────────
     THE ROUTE, not a piece of map. A dog-leg with a kerb casing under
     it, the route line inside the road, and the position arrow at the
     head of it. A light tile.

     ⚠ THE THREE STROKES ARE THE SAME PATH THREE TIMES, widest first:
     casing, road, route. Drawing them as three different paths is how
     the route ends up a pixel off the centre of the road it runs in,
     and at 76px that reads as a misprint. */
  nav: {
    bg: ['#fbfcfe', '#e0e7f1'],
    art:
      '<g fill="none" stroke-linecap="round" stroke-linejoin="round">' +
        '<path d="M26 84V58h26V30" stroke="#a4aebf" stroke-width="19"/>' +
        '<path d="M26 84V58h26V30" stroke="#ffffff" stroke-width="12"/>' +
        '<path d="M26 84V58h26V30" stroke="#1f6bff" stroke-width="5" stroke-dasharray="11 8"/>' +
      '</g>' +
      '<path d="M52 12 65 41 52 34.5 39 41z" fill="#1f6bff" stroke="#fff" stroke-width="3.2" stroke-linejoin="round"/>',
  },
  /* ── Phone ────────────────────────────────────────────────────
     The handset, SOLID, hugging the corner the way every phone glyph
     since 2013 has. It used to be the sprite's outline path filled in,
     which works but comes out thin and wiry — the outline was drawn to
     be stroked at 1.7 on a 24 grid, so its interior is the hole in a
     hairline drawing rather than the body of a handset. Drawn as a
     silhouette it has the weight the real icon has. */
  phone: {
    bg: ['#6ceb7c', '#0fa337'],
    art:
      '<g transform="translate(17 17) scale(2.6)"><path fill="#fff" stroke="none" d="' +
      'M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.28-.28.68-.36 1.02-.25 1.12.37 2.33.57 3.57.57' +
      '.55 0 1 .45 1 1V20c0 .55-.45 1-1 1C10.61 21 3 13.39 3 4c0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1' +
      ' 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02z"/></g>',
  },
  /* ── Messages ─────────────────────────────────────────────────
     TWO bubbles, offset, because a conversation is two people: the one
     behind is the same white at 45% and reads as the other half of it.
     Rounded RECTANGLES, not ovals, and the tail is a straight wedge.

     ⚠ THE MARK FILLS THE TILE — 70 of the 96 units across. A bubble
     drawn at "glyph" scale with a comfortable inset all round is the
     single tell that gives away a hand-made set.

     The wedge's two upper points (40,70) and (52,72) are INSIDE the
     front bubble, which ends at y=72 — that is what makes the union
     seamless. Move the bubble without re-checking them and a notch
     opens at the join. */
  messages: {
    bg: ['#69a6ff', '#1f46d0'],
    art:
      '<rect x="13" y="19" width="56" height="40" rx="13" fill="#fff" fill-opacity=".45"/>' +
      '<path d="M40 70 33 85 53 72z" fill="#fff"/>' +
      '<rect x="29" y="33" width="55" height="39" rx="13" fill="#fff"/>',
  },
  /* ── Music ────────────────────────────────────────────────────
     ONE note with a flag, drawn as three solid pieces rather than a
     stroked path: a stem, a wedge for the flag, and a head tilted the
     way a real note head is. The ground runs lighter at the TOP LEFT,
     so the wash gets a second radial over it.

     ⚠ THE HEAD IS AN ELLIPSE, ROTATED, AND IT OVERLAPS THE STEM. A
     circle reads as a lollipop and an un-rotated ellipse reads as a
     typo; the tilt is most of what makes it read as a note at 76px. */
  music: {
    bg: ['#a472ff', '#4a1aa8'],
    defs: '<radialGradient id="mu-hi" cx=".26" cy=".08" r=".9">' +
          '<stop offset="0" stop-color="#c9a6ff" stop-opacity=".85"/>' +
          '<stop offset="1" stop-color="#c9a6ff" stop-opacity="0"/></radialGradient>',
    art:
      '<rect width="96" height="96" fill="url(#mu-hi)"/>' +
      '<rect x="43" y="27" width="6.8" height="42" rx="3.4" fill="#fff"/>' +
      '<path d="M47 25 72 18.5V32L47 38.5z" fill="#fff"/>' +
      '<ellipse cx="38" cy="68" rx="11" ry="9" fill="#fff" transform="rotate(-18 38 68)"/>',
  },
  /* ── Weather ──────────────────────────────────────────────────
     Sun BEHIND cloud. The ground runs from a daylight blue at the top
     to a deeper one at the bottom, which is what gives it depth. */
  weather: {
    bg: ['#5ab6fb', '#1257cf'],
    art:
      '<circle cx="35.5" cy="33" r="13.5" fill="#ffd34d"/>' +
      '<circle cx="35.5" cy="33" r="13.5" fill="none" stroke="#ffe9a3" stroke-width="2" opacity=".55"/>' +
      '<path d="M35.5 70h27.5a14 14 0 0 0 .7-28A18.7 18.7 0 0 0 28.7 45 14 14 0 0 0 35.5 70z" fill="#fff"/>',
  },
  /* ── Settings ─────────────────────────────────────────────────
     A real twelve-tooth cog, filling the tile the way the actual
     Settings icon does, with the bore punched through to a darker
     grey and a small hub inside it.

     The six-lobe `gearshape` it replaces was the right mark for a
     15px sprite glyph and the wrong one at 76px: six broad rounded
     lobes read as a flower once they are big enough to count. A cog
     has to have teeth you can see. */
  settings: {
    bg: ['#ccd1d8', '#70767f'],
    art:
      `<path d="${tGear(12, 35, 26.5)}" fill="#f2f2f7"/>` +
      '<circle cx="48" cy="48" r="14.5" fill="#848a93"/>' +
      '<circle cx="48" cy="48" r="14.5" fill="none" stroke="#dde1e7" stroke-width="1.5"/>' +
      '<circle cx="48" cy="48" r="5.2" fill="#f2f2f7"/>',
  },
  /* ── Wallet ───────────────────────────────────────────────────
     A DARK tile: one card, with a chip and a number line, standing in
     a pocket that cuts across its lower third. The pocket is what makes
     it read as a wallet rather than as a card on its own, and the card
     being a SINGLE white one is what stops it reading as a stack of
     coloured rectangles. */
  wallet: {
    bg: ['#3b4250', '#191d26'],
    defs: '<linearGradient id="wa-p" x1="0" y1="0" x2="0" y2="1">' +
          '<stop offset="0" stop-color="#6b7482"/><stop offset="1" stop-color="#48505e"/></linearGradient>',
    art:
      '<rect x="24" y="15" width="48" height="35" rx="6" fill="#ffffff"/>' +
      '<rect x="31" y="23" width="13" height="10" rx="2.6" fill="#ffc64d"/>' +
      '<rect x="31" y="39" width="33" height="3.4" rx="1.7" fill="#c2c9d4"/>' +
      '<rect x="14" y="44" width="68" height="37" rx="9" fill="url(#wa-p)"/>' +
      '<path d="M14 54h68v2H14z" fill="#3c434f"/>',
  },
  /* ── Calculator ───────────────────────────────────────────────
     Display and keypad on a near-black ground. The operator keys are
     three SEPARATE keys down the right, not one tall bar, and the wide
     key on the bottom row is what breaks the grid and makes it read as
     a keypad rather than as a waffle. */
  calc: {
    bg: ['#3f444b', '#1b1e23'],
    art:
      '<rect x="18" y="16" width="60" height="15" rx="5" fill="#23272d"/>' +
      '<rect x="61" y="21" width="12" height="5" rx="2.5" fill="#5b636e"/>' +
      '<g fill="#8e939c">' +
        '<rect x="18" y="37" width="16" height="12" rx="4"/><rect x="40" y="37" width="16" height="12" rx="4"/>' +
        '<rect x="18" y="53" width="16" height="12" rx="4"/><rect x="40" y="53" width="16" height="12" rx="4"/>' +
        '<rect x="18" y="69" width="38" height="12" rx="4"/>' +
      '</g>' +
      '<g fill="#2f8fff">' +
        '<rect x="62" y="37" width="16" height="12" rx="4"/>' +
        '<rect x="62" y="53" width="16" height="12" rx="4"/>' +
        '<rect x="62" y="69" width="16" height="12" rx="4"/>' +
      '</g>',
  },
  /* ── Notes ────────────────────────────────────────────────────
     A SHEET with a folded corner, not a ruled band: the fold is the
     one detail that says "a page" instead of "a rectangle", and the
     first ruled line is in the accent so the eye lands on it.

     The corner is drawn twice — once as the cut in the outline, once
     as the fold line over it — because a single path cannot describe
     both the missing triangle and the crease across it. */
  notes: {
    bg: ['#fdfdff', '#e2e7f0'],
    art:
      '<path d="M22 13h33l21 21v49H22z" fill="#ffffff" stroke="#c6cedc" stroke-width="2.4" stroke-linejoin="round"/>' +
      '<path d="M55 13v21h21" fill="none" stroke="#c6cedc" stroke-width="2.4" stroke-linejoin="round"/>' +
      '<path d="M32 49h32" fill="none" stroke="#2f6fed" stroke-width="4.2" stroke-linecap="round"/>' +
      '<g fill="none" stroke="#b7c0cf" stroke-width="4.2" stroke-linecap="round">' +
        '<path d="M32 61h32M32 73h20"/></g>',
  },
  /* ── Calendar ─────────────────────────────────────────────────
     The object, not the date: a full-bleed header band with two binder
     rings on it, and a month of days as dots with today filled in.

     ⚠ THE BAND IS FULL-BLEED and .tilebg clips it to the squircle, so
     it runs corner to corner instead of floating inside a margin. The
     rings sit ON the band and are drawn after it. */
  calendar: {
    bg: ['#ffffff', '#eaedf2'],
    art:
      '<rect x="0" y="0" width="96" height="24" fill="#2f6fed"/>' +
      '<g fill="#ffffff">' +
        '<rect x="26" y="6" width="5" height="12" rx="2.5"/>' +
        '<rect x="65" y="6" width="5" height="12" rx="2.5"/>' +
      '</g>' +
      '<g fill="#c3cad6">' +
        '<circle cx="24" cy="41" r="4.2"/><circle cx="40" cy="41" r="4.2"/>' +
        '<circle cx="56" cy="41" r="4.2"/><circle cx="72" cy="41" r="4.2"/>' +
        '<circle cx="24" cy="58" r="4.2"/><circle cx="56" cy="58" r="4.2"/>' +
        '<circle cx="72" cy="58" r="4.2"/>' +
        '<circle cx="24" cy="75" r="4.2"/><circle cx="40" cy="75" r="4.2"/>' +
        '<circle cx="56" cy="75" r="4.2"/><circle cx="72" cy="75" r="4.2"/>' +
      '</g>' +
      '<circle cx="40" cy="58" r="7.6" fill="#2f6fed"/>',
  },
  /* ── Store ────────────────────────────────────────────────────
     A shopping bag: the handle is a STROKE drawn first and the body is
     a solid drawn over it, so the handle's two ends disappear behind
     the bag instead of being drawn to stop exactly at its rim. The
     body tapers (85 wide at the mouth, 78 at the foot), which is the
     difference between a bag and a bucket. */
  store: {
    bg: ['#3fe0b0', '#0a8f74'],
    art:
      '<path d="M39 38V27a9 9 0 0 1 18 0v11" fill="none" stroke="#fff" stroke-width="4.8" stroke-linecap="round"/>' +
      '<path d="M27 32h42a2 2 0 0 1 2 2.1l-2.6 47A5 5 0 0 1 63.4 86H32.6a5 5 0 0 1-5-4.9l-2.6-47A2 2 0 0 1 27 32z" fill="#fff"/>' +
      '<path d="M28.6 43h38.8" fill="none" stroke="#0a8f74" stroke-opacity=".2" stroke-width="2.6"/>',
  },
  /* ── Browser ──────────────────────────────────────────────────
     A LIGHT tile: white face, a blue bezel ring with tick marks, and
     the two-tone needle. Not a blue tile with a white ring — that is
     the one detail everybody gets backwards. */
  /* ── Gas & Charge ─────────────────────────────────────────────
     A pump, solid white, with the hose arm off the right shoulder. */
  fuel: {
    bg: ['#b0ec46', '#48870b'],
    art:
      '<path d="M26 75V32a8 8 0 0 1 8-8h12a8 8 0 0 1 8 8v43z" fill="#fff"/>' +
      '<rect x="20" y="72" width="40" height="6" rx="3" fill="#fff"/>' +
      '<rect x="31" y="33" width="18" height="11" rx="3" fill="#5d9d17"/>' +
      '<path d="M58 38l7.5 7.5v17a5.2 5.2 0 0 0 9.8 2.6" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>',
  },
  /* ── Vehicle ──────────────────────────────────────────────────
     A LIGHT tile with a graphite car, so it does not read as a second
     Gas & Charge sitting next to it on the grid. */
  vehicle: {
    /* the reference's own car render, nose up, on a graphite studio tile —
       the same picture the Vehicle screen is built around, so the icon and
       the app are one thing. The image is 528×238 landscape and is turned
       90° about the tile centre, which puts the nose at the top. */
    /* a sheet of paper in BOTH themes (asked for): the white tile is what
       makes the accent car pop on a dark rail, and it reads as the same icon
       whatever the tablet is doing */
    bg: ['#f7f9fc', '#d6dde8'],
    cls: 'tv',
    /* the render is green; the tile wears the driver's ACCENT instead — a
       colour layer masked to the car's silhouette (alpha mask of the same
       image) and blended in `color` mode, exactly what the Vehicle screen
       does with the real paint. tileUniq renames the mask id per copy. */
    defs:
      '<mask id="vm-vehicle" maskUnits="userSpaceOnUse" x="0" y="0" width="96" height="96" style="mask-type:alpha">' +
        '<image href="img/car_hero.png" x="5" y="30.5" width="86" height="38.8" transform="rotate(90 48 49.9)" preserveAspectRatio="xMidYMid meet"/>' +
      '</mask>',
    art:
      '<ellipse class="tv-sh" cx="48" cy="50" rx="23" ry="42" fill="rgba(30,45,80,.22)"/>' +
      '<image href="img/car_hero.png" x="5" y="30.5" width="86" height="38.8" transform="rotate(90 48 49.9)" preserveAspectRatio="xMidYMid meet"/>' +
      '<rect width="96" height="96" fill="var(--accent)" mask="url(#vm-vehicle)" style="mix-blend-mode:color"/>',
  },
  /* ── A/C & Heat ───────────────────────────────────────────────
     Three rising airflow arrows, and the ramp they carry is the app:
     RED AT THE FOOT, BLUE AT THE TIP — hot cabin air drawn in at the
     bottom, cooled air delivered at the top, which is the one thing a
     climate control does. The snowflake it replaces could only ever
     say "cold", and half of this app is the heater.

     ⚠ gradientUnits="userSpaceOnUse". The default, objectBoundingBox,
     resolves the ramp against EACH ELEMENT'S OWN box — so the three
     arrowheads, being small boxes near the top, would each run the
     full blue-to-red inside themselves and come out looking like
     three separate little gradients instead of one ramp across the
     mark. In user space every piece samples the same 79→17 sweep, so
     the heads are red because they are AT THE TOP, which is the whole
     point of the drawing.

     The stems are stroked rather than filled: uniform width with
     round caps is what the reference mark has, and a filled outline
     of a wavy line is a great deal of path data for the same result. */
  climate: {
    bg: ['#fdfeff', '#e6ecf4'],
    defs:
      '<linearGradient id="cl-g" gradientUnits="userSpaceOnUse" x1="0" y1="76" x2="0" y2="18">' +
        '<stop offset="0" stop-color="#ff383c"/>' +
        '<stop offset=".5" stop-color="#db34f2"/>' +
        '<stop offset="1" stop-color="#0091ff"/>' +
      '</linearGradient>',
    art:
      /* the three stems, waving up the tile. They stop 2px INSIDE the
         head so the round cap is hidden behind it — a cap poking out
         of a triangle is a notch, and at 76px a notch is all you see. */
      '<g fill="none" stroke="url(#cl-g)" stroke-width="6.4" stroke-linecap="round">' +
        '<path d="M26 76c5-8-5-14 0-22s-5-14 0-22"/>' +
        '<path d="M48 76c5-8-5-14 0-22s-5-14 0-22"/>' +
        '<path d="M70 76c5-8-5-14 0-22s-5-14 0-22"/>' +
      '</g>' +
      /* …and the heads. stroke + linejoin round is what rounds the
         corners — a hand-written rounded triangle is three arcs and
         six control points for a shape 20px across. */
      '<g fill="url(#cl-g)" stroke="url(#cl-g)" stroke-width="3.4" stroke-linejoin="round">' +
        '<path d="M26 18 35.5 34h-19z"/>' +
        '<path d="M48 18 57.5 34h-19z"/>' +
        '<path d="M70 18 79.5 34h-19z"/>' +
      '</g>',
  },
  /* ── Cameras ──────────────────────────────────────────────────
     Graphite ground, white body, dark lens, and the little amber lamp
     the real Camera icon has at the top right. */
  cameras: {
    bg: ['#5b626d', '#2b3038'],
    art:
      '<path d="M14 39a7 7 0 0 1 7-7h9.5l3.4-6.3a3.4 3.4 0 0 1 3-1.8h18.2a3.4 3.4 0 0 1 3 1.8L61.5 32H75a7 7 0 0 1 7 7v25a7 7 0 0 1-7 7H21a7 7 0 0 1-7-7z" fill="#f2f4f7"/>' +
      '<circle cx="48" cy="51" r="13.5" fill="#3a3a3c"/>' +
      '<circle cx="48" cy="51" r="8.5" fill="#5f6772"/>' +
      '<circle cx="43.5" cy="47" r="3" fill="#aab2be"/>' +
      '<circle cx="72" cy="40.5" r="3.2" fill="#ffb340"/>',
  },
  /* ── Auto Park ────────────────────────────────────────────────
     A parking sign: the P is white on sign-blue, because that is what
     it is on every street in the world. */
  autopark: {
    bg: ['#3f9dff', '#0a53c4'],
    art: tText('P', 56, 69, 800),
  },
  /* ── Diagnostics ──────────────────────────────────────────────
     An instrument, on a LIGHT tile the way Health is white with a red
     heart — which also keeps it from colliding with Emergency, the one
     saturated red tile in the set.

     The dial is GRADED green → amber → red across its sweep, so the
     icon carries the reading as well as the shape: a needle sitting in
     the amber means something, a needle on a flat grey arc means only
     "gauge". Two details make it read as an instrument rather than as
     a pie chart — the dial is graded left to right in USER SPACE so
     the colour belongs to the ANGLE and not to the stroke's bounding
     box, and there are tick marks at the ends and the top. */
  diag: {
    bg: ['#ffffff', '#e4e8ee'],
    defs:
      '<linearGradient id="dg-g" gradientUnits="userSpaceOnUse" x1="20" y1="0" x2="76" y2="0">' +
        '<stop offset="0" stop-color="#2fc75e"/>' +
        '<stop offset=".52" stop-color="#ffb020"/>' +
        '<stop offset="1" stop-color="#ef3b30"/>' +
      '</linearGradient>',
    /* ⚠ THE DIAL PIVOT IS AT y=61, NOT AT THE TILE CENTRE, AND THAT IS
       WHAT CENTRES IT. A half-gauge is not symmetric about its pivot:
       everything is ABOVE the hub except the hub itself, so putting the
       pivot on the tile's centre line hangs the whole instrument off
       the bottom half and leaves a band of empty tile across the top.
       The ink runs from the top of the arc (pivot − radius − half the
       stroke) to the bottom of the hub, so the pivot has to sit as far
       BELOW centre as half that span is above it. 61 puts the mark's
       box at y 28.5…67.8 — centre 48.15, margins 28.5 and 28.2.
       Move the radius or the hub and this number moves with them. */
    art:
      '<path d="M20 61a28 28 0 1 1 56 0" fill="none" stroke="url(#dg-g)" stroke-width="9" stroke-linecap="round"/>' +
      '<g stroke="#a9b1bd" stroke-width="2.6" stroke-linecap="round">' +
        '<path d="M31 44l4.2 4.2M48 33.5v6M65 44l-4.2 4.2"/></g>' +
      '<path d="M48 61 64 40.5" fill="none" stroke="#2c2c2e" stroke-width="6" stroke-linecap="round"/>' +
      '<circle cx="48" cy="61" r="6.8" fill="#2c2c2e"/>' +
      '<circle cx="48" cy="61" r="2.7" fill="#ffffff"/>',
  },
  /* ── Emergency ────────────────────────────────────────────────
     The warning triangle. It beats the "SOS" lettering it replaces for
     a reason worth writing down: SOS is a WORD, so it has to be read,
     and at 76px on a moving screen a three-letter word is a smudge.
     The triangle is a SHAPE — it is the one mark every driver already
     knows without reading, off every dashboard and every road sign
     they have ever seen.

     ⚠ The corners are rounded by STROKING the triangle in its own
     fill with a round linejoin, not by drawing arcs. Three arcs and
     six control points on a shape this size is a lot of path data to
     get slightly wrong; a 11px round join gives a clean 5.5px radius
     and cannot be off-centre. The mark inside is punched in a flat
     red rather than the tile gradient — a gradient inside a 7px bar
     is invisible, and referencing the tile's own ramp would resolve
     it against the bar's box instead of the tile's. */
  sos: {
    bg: ['#ff6f62', '#b4161c'],
    art:
      '<path d="M48 23 76 72 20 72z" fill="#fff" stroke="#fff" stroke-width="11" stroke-linejoin="round"/>' +
      '<rect x="44.4" y="38" width="7.2" height="19" rx="3.6" fill="#c1202a"/>' +
      '<circle cx="48" cy="64" r="4.1" fill="#c1202a"/>',
  },
  /* ── Arcade ───────────────────────────────────────────────────
     A solid gamepad: body, d-pad, two buttons. */
  arcade: {
    bg: ['#9a9dff', '#3b30c4'],
    art:
      '<path d="M33 30h30a20 20 0 0 1 19.8 17.2l1.8 13.6A10.6 10.6 0 0 1 65 67.4L61 62H35l-4 5.4a10.6 10.6 0 0 1-18.6-6.6l1.8-13.6A20 20 0 0 1 33 30z" fill="#fff"/>' +
      '<g fill="#4b41d6">' +
        '<rect x="24.5" y="43.5" width="14" height="4.6" rx="2.3"/>' +
        '<rect x="29.2" y="38.8" width="4.6" height="14" rx="2.3"/>' +
        '<circle cx="62" cy="42.5" r="3.5"/><circle cx="69.5" cy="49.5" r="3.5"/>' +
      '</g>',
  },
  /* ── Dispatch ─────────────────────────────────────────────────
     A LIGHT tile with solid signal bars, in the manner of Measure and
     Reminders — white ground, coloured content. */
  jobs: {
    bg: ['#fbfdff', '#dee7f2'],
    art:
      '<g fill="#0091ff">' +
        '<rect x="18" y="59" width="12" height="17" rx="4"/>' +
        '<rect x="36" y="47" width="12" height="29" rx="4"/>' +
        '<rect x="54" y="34" width="12" height="42" rx="4"/>' +
      '</g>' +
      '<rect x="72" y="20" width="12" height="56" rx="4" fill="#c6d3e3"/>',
  },
  /* ── Trip computer ────────────────────────────────────────────
     A clock face, which is what a trip meter is. Black ground, white
     face, twelve ticks, and the orange second hand. */
  trip: {
    bg: ['#2c2c2e', '#08090c'],
    art:
      '<circle cx="48" cy="48" r="30" fill="#ffffff"/>' +
      '<g stroke="#2c2c2e" stroke-width="2.4" stroke-linecap="round">' +
        '<path d="M48 21v4M48 71v4M21 48h4M71 48h4"/></g>' +
      '<g stroke="#8e8e93" stroke-width="1.8" stroke-linecap="round">' +
        '<path d="M61.5 24.6l-2 3.5M34.5 71.4l2-3.5M71.4 61.5l-3.5-2M24.6 34.5l3.5 2M71.4 34.5l-3.5 2M24.6 61.5l3.5-2M61.5 71.4l-2-3.5M34.5 24.6l2 3.5"/></g>' +
      '<path d="M48 29v19" fill="none" stroke="#1c1c1e" stroke-width="4.4" stroke-linecap="round"/>' +
      '<path d="M48 48l13 7.5" fill="none" stroke="#1c1c1e" stroke-width="4.4" stroke-linecap="round"/>' +
      '<path d="M48 48 36 62" fill="none" stroke="#ff9230" stroke-width="2.6" stroke-linecap="round"/>' +
      '<circle cx="48" cy="48" r="3" fill="#ff9230"/>',
  },
  /* ── Compass ──────────────────────────────────────────────────
     Black bezel, the cardinal letters, and the two-tone needle with
     the red half pointing north. */
  compass: {
    bg: ['#4a525e', '#15191f'],
    art:
      '<circle cx="48" cy="48" r="31" fill="#1a1e25"/>' +
      '<circle cx="48" cy="48" r="31" fill="none" stroke="#78808d" stroke-width="1.6"/>' +
      '<circle cx="48" cy="48" r="24" fill="none" stroke="#5b636f" stroke-width="1.2" opacity=".8"/>' +
      tText('N', 11, 27, 800, '#e8ebf0') +
      '<text x="48" y="76" text-anchor="middle" font-family="Manrope, system-ui, sans-serif" font-size="11" font-weight="800" fill="#8e8e93" stroke="none">S</text>' +
      '<text x="26.5" y="52" text-anchor="middle" font-family="Manrope, system-ui, sans-serif" font-size="11" font-weight="800" fill="#8e8e93" stroke="none">W</text>' +
      '<text x="69.5" y="52" text-anchor="middle" font-family="Manrope, system-ui, sans-serif" font-size="11" font-weight="800" fill="#8e8e93" stroke="none">E</text>' +
      '<path d="M48 30 57 50 48 46.5 39 50z" fill="#ff383c"/>' +
      '<path d="M48 66 39 46.5 48 50 57 46.5z" fill="#eef1f5"/>' +
      '<path d="M48 13.5 52 20h-8z" fill="#ff383c"/>',
  },
};

/* the frame every tile shares: vertical wash, artwork, a whisper of
   light, and the rim.

   ⚠ THE GLOSS GOES UNDER NOTHING AND OVER EVERYTHING, AND IT IS TINY.
   Phones dropped the glass-button highlight in 2013 and never brought it
   back; what is left on a modern icon is a barely-there top-down lift
   and a seat at the bottom. Anything stronger fogs the artwork — it
   turns the yellow band on Notes to cream and the map to haze, which
   is precisely how a hand-made set announces itself. */
function tileSvg(id, t) {
  return `<svg class="tile-art" viewBox="0 0 96 96" aria-hidden="true">` +
    `<defs><linearGradient id="ig-${id}" x1="0" y1="0" x2="0" y2="1">` +
      /* t.cls names the two stops so a theme can recolour the tile from CSS
         (stop-color is a CSS property and beats the attribute) */
      `<stop offset="0" stop-color="${t.bg[0]}"${t.cls ? ` class="${t.cls}-a"` : ''}/>` +
      `<stop offset="1" stop-color="${t.bg[1]}"${t.cls ? ` class="${t.cls}-b"` : ''}/>` +
    `</linearGradient>${t.defs || ''}</defs>` +
    `<rect width="96" height="96" fill="url(#ig-${id})"/>` +
    (t.art || '') +
    `<rect width="96" height="96" fill="url(#icon-gloss)"/>` +
    `<rect x=".55" y=".55" width="94.9" height="94.9" rx="21.6" fill="none" ` +
    `stroke="url(#icon-rim)" stroke-width="1.1"/></svg>`;
}

/* ⚠ EVERY GRADIENT ID IN A TILE HAS TO BE UNIQUE PER COPY, AND THIS IS
   WHY THE STORE ICON WAS A BLANK WHITE SQUARE.

   The same app is drawn in several places at once — the apps grid, the
   rail, the Store list, the header of the app you are in — and each copy
   carried the SAME `id="ig-store"`. A duplicate id is not an error in
   HTML: `url(#ig-store)` simply resolves to the FIRST one in the
   document. That one lives in the apps GRID, and the grid is
   `display: none` while you are inside an app — a paint server with no
   render object cannot paint, so the header tile's background rect
   resolved to nothing and left a white square with a white glyph on it.

   Renaming only the ids the tile DEFINES keeps the references to the
   shared defs in index.html (#icon-gloss, #icon-rim, #f-tsh) and the icon
   symbols (`href="#i-car"`) working — those are looked up by name and
   must not be touched. */
let TILE_SEQ = 0;
function tileUniq(svg) {
  const own = [];
  svg.replace(/id="([^"]+)"/g, (m, k) => { if (own.indexOf(k) < 0) own.push(k); return m; });
  if (!own.length) return svg;
  const n = ++TILE_SEQ;
  own.forEach(k => {
    const q = k.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    svg = svg.replace(new RegExp('id="' + q + '"', 'g'), 'id="' + k + '-c' + n + '"')
             .replace(new RegExp('url\\(#' + q + '\\)', 'g'), 'url(#' + k + '-c' + n + ')');
  });
  return svg;
}

/* the fallback, for an app id with no drawn artwork — a server that adds
   its own app still gets a tile that belongs to the set */
function tileArt(a) { return tileUniq(tileArtRaw(a)); }
function tileArtRaw(a) {
  const t = TILE_ART[a.id];
  if (t) return tileSvg(a.id, t);
  const k = TILE_SCALE[a.icon] || 1;
  const size = 48 * k;
  const pos = (96 - size) / 2;
  return `<svg class="tile-art" viewBox="0 0 96 96" aria-hidden="true">` +
    `<defs>${tileGrad(a.id, a.color)}</defs>` +
    `<rect width="96" height="96" fill="url(#tg-${a.id})"/>` +
    `<rect width="96" height="96" fill="url(#icon-gloss)"/>` +
    /* ⚠ THE GLYPH SHADOW IS A SECOND COPY, NOT A FILTER. `filter:
       url(#f-tsh)` on a <use> is the obvious way to do this and it is
       not worth the risk here: a filter promotes each of the ~25 tiles
       on the app grid to its own composited surface, and FiveM's CEF
       has a long history of rendering filtered <use> content wrong.
       Two draws of a five-node path costs nothing and cannot break. */
    `<use href="#i-${a.icon}" x="${pos.toFixed(1)}" y="${(pos + 1.6).toFixed(1)}" ` +
    `width="${size.toFixed(1)}" height="${size.toFixed(1)}" ` +
    `stroke="rgba(0,0,0,.22)" stroke-width="2.2" fill="none"/>` +
    `<use href="#i-${a.icon}" x="${pos.toFixed(1)}" y="${pos.toFixed(1)}" ` +
    `width="${size.toFixed(1)}" height="${size.toFixed(1)}" ` +
    `stroke="#fff" stroke-width="2" fill="none"/>` +
    `<rect x=".55" y=".55" width="94.9" height="94.9" rx="21.6" fill="none" ` +
    `stroke="url(#tr-${a.id})" stroke-width="1.1"/></svg>`;
}

/* GTA standard paint indexes → approximate hex (cosmetic preview only) */
const GTA_COLORS = { 0:'#0d1116',1:'#1c1d21',2:'#32383d',3:'#454b4f',4:'#999da0',5:'#c2c4c6',6:'#979a97',7:'#637380',8:'#63625c',9:'#3c3f47',10:'#444e54',11:'#1d2129',12:'#13181f',13:'#26282a',27:'#c00e1a',28:'#da1918',29:'#b71e24',30:'#a51e23',31:'#7b1a22',32:'#8e1b1f',33:'#6f1818',34:'#49111d',35:'#b60f25',36:'#d44a17',38:'#f78616',41:'#ff9230',42:'#ffd600',49:'#132428',50:'#122e2b',52:'#155c2d',53:'#1b6770',54:'#66b81f',55:'#22383e',56:'#1d5a3f',57:'#2d423f',61:'#0f2ad1',62:'#0719a1',63:'#25387f',64:'#2446a8',65:'#4271e1',66:'#3b39e0',67:'#1f2852',68:'#253aa7',69:'#1c3551',70:'#4c5f81',71:'#58688e',72:'#74b5d8',73:'#ffd600',74:'#eacd5f',88:'#f9e600',89:'#f6c610',90:'#c98d10',91:'#dcb010',92:'#98d223',111:'#f6f7f8',112:'#ffffff',120:'#f8f8f8',131:'#fffff6',134:'#ffffff',135:'#ff94b8',136:'#e28cb3',137:'#f79ac1',145:'#621276',146:'#0b1421' };
function paintHex(p) {
  if (!p) return '#1c1c1e';
  if (p.custom) return '#' + [p.r, p.g, p.b].map(v => pad2((v || 0).toString(16))).join('');
  return GTA_COLORS[p.idx] || '#23272e';
}

/* ═══ THE DRIVER'S FACE ═══════════════════════════════════════════
   A portrait of the character, drawn from their real appearance.
   The client reads heritage, hair, facial hair, eye colour and
   glasses off the ped and posts them here; see the long note over
   CPFacePayload() in client/main.lua for why a real mugshot cannot
   be got into CEF and this is drawn instead.

   The palettes below approximate the character creator's own. They
   are approximations and are meant to be: what has to be right at
   24px is the BAND — dark hair vs blonde, pale vs deep skin — and
   being one shade out inside a band is invisible. Being in the wrong
   band is not, so the bands are what they were chosen for. */

/* GTA's 24 freemode heritage parents are shipped in a rough tonal
   order, so the index maps cleanly onto a tone ramp. Parents 0-20 are
   the male set, 21-44 the female set, 45 is the special one — both
   sets run light to dark in the same direction. */
const SKIN_RAMP = [
  '#f3d3bd', '#eec9b0', '#e8bfa4', '#e0b296', '#d7a488', '#cd957a',
  '#c2866c', '#b5775f', '#a76852', '#985a46', '#884d3b', '#774132',
  '#66362a', '#552c23', '#46231d',
];
function skinTone(f) {
  const ramp = i => SKIN_RAMP[clamp(Math.round((Number(i) || 0) % 45 / 44 * (SKIN_RAMP.length - 1)), 0, SKIN_RAMP.length - 1)];
  const a = ramp(f.skinA), b = ramp(f.skinB);
  const mix = clamp(Number(f.skinMix) || 0.5, 0, 1);
  const p = h => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
  const [r1, g1, b1] = p(a), [r2, g2, b2] = p(b);
  const c = (x, y) => Math.round(x + (y - x) * mix);
  return `rgb(${c(r1, r2)},${c(g1, g2)},${c(b1, b2)})`;
}

/* The hair palette. 0-15 are the natural blacks→blondes, 16-23 the
   reds, 24-28 the greys, and everything past that is a dye job. */
const HAIR_COLORS = [
  '#211d1a', '#2a2521', '#342c26', '#40352c', '#4d3f33', '#5b4a3a', '#6a5642', '#79624a',
  '#8a7053', '#9a7e5d', '#ab8d68', '#bd9d75', '#cfae84', '#dfc096', '#eed2ab', '#f7e3c6',
  '#7b2f18', '#8e3a1c', '#a24522', '#b5512a', '#c65f36', '#d47046', '#e08459', '#ea9a72',
  '#3b3b3d', '#5a5a5d', '#7d7d81', '#a3a3a7', '#cfcfd3',
  '#e8e4dc', '#f2eee6', '#1b1b1f', '#2b2340', '#3d2a5c', '#5c2f6e', '#7a3480',
  '#8c2f5a', '#a33357', '#b83a52', '#2f5c8c', '#347aa3', '#3aa3b8', '#3aa36c', '#6cb83a',
  '#b8a33a', '#b8763a', '#7a4a2a', '#4a3a2a', '#2a2a2a', '#3a3a3a', '#4a4a4a', '#5a5a5a',
  '#6a6a6a', '#7a7a7a', '#8a8a8a', '#9a9a9a', '#aaaaaa', '#bababa', '#cacaca', '#dadada',
  '#eaeaea', '#f5f5f5', '#ffffff', '#1a1a1a',
];
const hairColor = i => HAIR_COLORS[clamp(Number(i) || 0, 0, HAIR_COLORS.length - 1)] || HAIR_COLORS[0];

/* GTA's eight eye colours, in index order */
const EYE_COLORS = ['#5b7f9e', '#4a6e8f', '#7fa8b8', '#8fa87f', '#6e8f5b', '#8f7f5b', '#6e5b4a', '#4a3a2a'];

/* Hair is 70-odd drawables per sex with no metadata, so the style is
   bucketed by LENGTH — which is the only property that reads at this
   size anyway. Index 0 with no overlay is bald, and the female set is
   longer on average, hence the different thresholds. */
function hairShape(f) {
  const h = Number(f.hair);
  if (h <= 0) return 'bald';
  if (f.female) return h < 8 ? 'short' : h < 20 ? 'medium' : 'long';
  return h < 6 ? 'short' : h < 16 ? 'medium' : 'long';
}

/* the portrait itself: a 64-grid, flat, no gradients — it has to hold
   up at 24px in the topbar and at 96px on the call screen */
function faceSvg(f) {
  if (!f || f.generic) return null;
  const skin = skinTone(f);
  const hair = hairColor(f.hairCol);
  const shape = hairShape(f);
  const beard = f.beard != null && f.beard !== 255 && !f.female;
  const eye = EYE_COLORS[clamp(Number(f.eyes) || 0, 0, EYE_COLORS.length - 1)];
  const glasses = Number(f.glasses) >= 0;
  /* a shade of the skin for the neck and the jaw shadow */
  const shade = skin.replace('rgb(', 'rgba(').replace(')', ',.55)');

  const back = [
    /* long hair falls behind the head, so it is drawn first */
    shape === 'long'
      ? `<path d="M12 34c0-13 8-22 20-22s20 9 20 22v22c0 3-2 5-5 5h-30c-3 0-5-2-5-5z" fill="${hair}"/>`
      : '',
  ].join('');

  const front = [
    /* neck and shoulders */
    `<path d="M25 46h14v11c0 2 1 3 3 4l8 3c3 1 5 4 5 7v3H9v-3c0-3 2-6 5-7l8-3c2-1 3-2 3-4z" fill="${skin}"/>`,
    `<path d="M25 46h14v5c-3 3-11 3-14 0z" fill="${shade}"/>`,
    /* head */
    `<ellipse cx="32" cy="30" rx="15" ry="17" fill="${skin}"/>`,
    /* ears */
    `<circle cx="17.5" cy="31" r="3" fill="${skin}"/><circle cx="46.5" cy="31" r="3" fill="${skin}"/>`,
    /* brows — drawn from the hair colour, darkened by the same band */
    f.brows !== 255 ? `<path d="M24 25.5c1.6-1 4-1 5.6 0M34.4 25.5c1.6-1 4-1 5.6 0" stroke="${hair}" stroke-width="1.8" fill="none" stroke-linecap="round"/>` : '',
    /* eyes */
    `<circle cx="26.8" cy="30" r="2.1" fill="#fff"/><circle cx="37.2" cy="30" r="2.1" fill="#fff"/>`,
    `<circle cx="26.8" cy="30" r="1.15" fill="${eye}"/><circle cx="37.2" cy="30" r="1.15" fill="${eye}"/>`,
    /* mouth */
    `<path d="M28.5 38.5c1.6 1.4 5.4 1.4 7 0" stroke="${shade}" stroke-width="1.6" fill="none" stroke-linecap="round"/>`,
    /* beard */
    beard ? `<path d="M18 31c0 10 6 17 14 17s14-7 14-17c0 6-4 9-14 9s-14-3-14-9z" fill="${hair}" opacity=".9"/>` : '',
    /* the hair cap, by length */
    shape === 'bald' ? '' :
      shape === 'short'
        ? `<path d="M17 29c0-10 6-16 15-16s15 6 15 16c0-5-5-7-15-7s-15 2-15 7z" fill="${hair}"/>`
        : `<path d="M17 31c0-12 6-18 15-18s15 6 15 18c0-7-4-10-8-10-5 0-6 3-12 3-4 0-10 1-10 7z" fill="${hair}"/>`,
    glasses
      ? `<g stroke="#2c2c2e" stroke-width="1.5" fill="none" opacity=".85">` +
        `<circle cx="26.8" cy="30" r="4.4"/><circle cx="37.2" cy="30" r="4.4"/>` +
        `<path d="M31.2 30h1.6M22.4 29l-4 1M41.6 29l4 1"/></g>`
      : '',
  ].join('');

  return `<svg class="face" viewBox="0 0 64 64" aria-hidden="true">${back}${front}</svg>`;
}

/* Paint an avatar element: the portrait when we have one, the initials
   when we do not. Every avatar of the DRIVER goes through here — the
   contacts keep their initials, because we have no face for them. */
function paintMe(node) {
  const n = (typeof node === 'string') ? $(node) : node;
  if (!n) return;
  /* the photograph first: the game's own headshot of the ped, served
     through nui-img (the ox_inventory method). If it will not load, the
     drawn face and then the initials take over, in that order. */
  if (S.avatar) {
    n.classList.add('has-face', 'has-photo');
    const img = el('img', 'me-photo');
    img.alt = '';
    img.decoding = 'async';
    img.onerror = () => { S.avatar = null; n.classList.remove('has-photo'); paintMe(n); };
    img.src = S.avatar;
    n.innerHTML = '';
    n.appendChild(img);
    return;
  }
  n.classList.remove('has-photo');
  const svg = faceSvg(S.face);
  if (svg) {
    n.classList.add('has-face');
    n.innerHTML = svg;
  } else {
    n.classList.remove('has-face');
    n.textContent = initials(S.profile.name);
  }
}

/* ─── app catalogue ─────────────────────────────────────────────
   Core apps ship installed; opt:1 apps live in the Store and the
   driver decides which ones sit on the home screen. */
const APPS = [
  { id:'nav', name:'Navigation', icon:'nav', color:'#0088FF', hint:'GPS' },
  { id:'phone', name:'Phone', icon:'phone', color:'#34c759', hint:'LTE' },
  { id:'messages', name:'Messages', icon:'msg', color:'#34c759', hint:'Local' },
  { id:'music', name:'Music', icon:'music', color:'#ff375f', hint:'YouTube · Radio' },
  { id:'vehicle', name:'Vehicle', icon:'car', color:'#ff9230', hint:'Live' },
  { id:'climate', name:'A/C & Heat', icon:'climate', color:'#00c3d0', hint:'Dual zone' },
  { id:'cameras', name:'Cameras', icon:'cam', color:'#8e8e93', hint:'Sensors' },
  { id:'autopark', name:'Auto Park', icon:'park', color:'#00c8b3', hint:'Beta' },
  { id:'store', name:'Store', icon:'store', color:'#0088ff', hint:'Get apps' },
  { id:'diag', name:'Diagnostics', icon:'diag', color:'#ff4245', hint:'Systems' },
  { id:'sos', name:'Emergency', icon:'sos', color:'#ff383c', hint:'Dispatch' },
  { id:'settings', name:'Settings', icon:'set', color:'#8e8e93', hint:'v1.1.0' },
  { id:'weather', name:'Weather', icon:'weather', color:'#3cd3fe', hint:'Live', opt:1, cat:N('Weather'), size:'6 MB', rate:'4.8', rc:'12K', desc:N('Hyper-local forecast with road advisories.') },
  { id:'fuel', name:'Gas & Charge', icon:'fuel', color:'#00dac3', hint:'Nearby', opt:1, cat:N('Vehicle'), size:'9 MB', rate:'4.7', rc:'9.2K', desc:N('Find stations and prepay a full tank.') },
  { id:'wallet', name:'Wallet', icon:'wallet', color:'#34c759', hint:'Secure', opt:1, cat:N('Finance'), size:'11 MB', rate:'4.9', rc:'21K', desc:N('Balance, tolls and quick payments.') },
  { id:'calendar', name:'Calendar', icon:'cal', color:'#fb7185', hint:'', opt:1, cat:N('Productivity'), size:'7 MB', rate:'4.5', rc:'5.6K', desc:N('Your day at a glance.') },
  { id:'notes', name:'Notes', icon:'notes', color:'#ffd600', hint:'Synced', opt:1, cat:N('Productivity'), size:'5 MB', rate:'4.7', rc:'7.8K', desc:N('Quick notes that stay in the car.') },
  { id:'calc', name:'Calculator', icon:'calc', color:'#30343c', hint:'', opt:1, cat:N('Utilities'), size:'2 MB', rate:'4.9', rc:'31K', desc:N('Split the fare, tip the mechanic.') },
  { id:'arcade', name:'Arcade', icon:'game', color:'#6d7cff', hint:'Parked only', opt:1, cat:N('Games'), size:'34 MB', rate:'4.3', rc:'14K', desc:N('Snake, Tetris, 2048 and Breakout, with a best score kept for each.') },
  { id:'jobs', name:'Dispatch', icon:'signal', color:'#00c0e8', hint:'Job board', opt:1, cat:N('Work'), size:'8 MB', rate:'4.2', rc:'2.2K', desc:N('Contracts broadcast to units on shift.') },
  { id:'trip', name:'Trip Computer', icon:'clock', color:'#0d9488', hint:'Measured', opt:1, cat:N('Vehicle'), size:'4 MB', rate:'4.8', rc:'6.7K', desc:N('Distance, averages and running economy, from the car’s own odometer.') },
  { id:'compass', name:'Compass', icon:'nav', color:'#6155f5', hint:'Heading', opt:1, cat:N('Vehicle'), size:'3 MB', rate:'4.6', rc:'4.1K', desc:N('Heading, altitude and a live pitch-and-roll bubble.') },
];

/* ─── state ─────────────────────────────────────────────────── */
const S = {
  open: false, view: 'home', app: null, query: '',
  theme: 'dark', accent: '#0088FF', units: 'km/h', vol: 62, voice: true, voiceVol: 80, callouts: true,
  ui: true,                         // interaction ticks (Settings › Sound)
  uiScale: 1,                       // how big the unit sits on screen (fitUnit)
  locale: 'en',                     // interface language (see locales.js)
  tripZero: 0,                      // where the driver last zeroed Trip A
  dock: null,                       // the rail, as the driver arranged it (null = DOCK_DEFAULT)
  hudPos: 'tl',                     // where the drive HUD sits: tl | tr | bl | br
  alarm: true, alarmHorn: true,     // the car alarm (Settings › Vehicle)
  profile: { name: 'Driver', bank: 0 },
  veh: { label: 'Vehicle', plate: '—', has5: true, body: '—', convertible: false },
  features: { tuning: true, autopark: true, payments: true, driver: true },
  t: null,
  places: [], favs: [], fuelStations: [], contacts: [],
  radios: [], jobs: [], events: [], tollPrice: 12,
  // what is playing lives in MU; these are the bits the transport owns
  playing: false, elapsed: 0, seeking: false, source: 'library', stationIdx: -1,
  call: null, callSec: 0,
  avatar: null,                        // nui-img URL of the driver's headshot, when the game gave one
  threads: [], threadKey: null,        // the server's conversations, keyed by the other number
  notes: [], note: 0,
  cal: {},                          // dated calendar entries, keyed 'YYYY-MM-DD'
  calc: '0', calcPrev: null, calcOp: null,
  climate: { driver: 21, pass: 22, fan: 3, ac: true, sync: false, defrost: false, recirc: true, seatL: 1, seatR: 0 },
  setTab: 'display', camView: 'rear', navPpm: 0.66, homePpm: 0.76, navZoomPin: 0,
  sos: null, game: null, gameState: 'idle', gameTimer: null,
  parkStage: 0, parkPct: 0, spots: [],
  txs: [], neonPick: null, paintPick: null, susp: 50, stiff: 40, exhaust: 'sport',
  winPct: 0, assistant: false, installed: new Set(),
  // what the rail learns from: {id: {n, at}} and the last few opened
  use: {}, recent: [],
  // play order flags — read by the media engine as well as the music app
  shuffle: false, repeat: 'off',
};

/* ─── persistence (NUI localStorage) ────────────────────────── */
function loadLocal() {
  try { S.notes = JSON.parse(localStorage.getItem('cp_notes')) || null; } catch (e) { S.notes = null; }
  try { S.txs = JSON.parse(localStorage.getItem('cp_txs')) || []; } catch (e) { S.txs = []; }
  try { S.cal = JSON.parse(localStorage.getItem('cp_cal')) || {}; } catch (e) { S.cal = {}; }
  muLoad();                          // library, likes, playlists, queue, history
  try { S.installed = new Set(JSON.parse(localStorage.getItem('cp_installed')) || []); } catch (e) { S.installed = new Set(); }
  try {
    const u = JSON.parse(localStorage.getItem('cp_use')) || {};
    S.use = (u && typeof u.use === 'object') ? u.use : {};
    S.recent = Array.isArray(u.recent) ? u.recent : [];
  } catch (e) { S.use = {}; S.recent = []; }
  if (!S.notes || !S.notes.length) {
    S.notes = [
      { t: 'Plate numbers to check', b: 'VLT-2291 clean\nZZR-8800 flagged by dispatch\nMTO-0091 registration expires Friday' },
      { t: 'Shopping run', b: 'Repair kit x3\nNitrous refill\nNew tyres, rear only' },
      { t: 'Route notes', b: 'Avoid the tunnel after 22:00, it floods.\nBack road via Mill Lane saves 4 min.' },
    ];
  }
}
const saveNotes = () => localStorage.setItem('cp_notes', JSON.stringify(S.notes));
const saveTxs = () => localStorage.setItem('cp_txs', JSON.stringify(S.txs.slice(0, 12)));
const saveInstalled = () => localStorage.setItem('cp_installed', JSON.stringify([...S.installed]));
const saveUse = () => localStorage.setItem('cp_use', JSON.stringify({ use: S.use, recent: S.recent }));

/* ─── notifications ─────────────────────────────────────────────
   The unit has no toast of its own: everything is raised through the
   client, which posts it to ox_lib like the rest of the server. */
function say(msg, kind) {
  if (!msg) return;
  post('notify', { msg, kind: kind || 'inform' });
}

/* ═══ ONE LOADER, ONE EMPTY STATE ═════════════════════════════════
   There used to be three of these and they agreed on nothing: the
   Store's ring was 13px and accent-on-transparent, the Music app's
   was 22px and red-on-white-16%, and half the "still working" states
   were a line of text with no spinner at all. Worse, none of them was
   CENTRED in the box it filled — `.vm-loading` sat at a fixed 56px
   from the top of a body that is 500px tall, so a search in progress
   looked like a heading rather than a wait.

   So: one ring, one wait block, one empty block, and the wait block
   fills its container and centres on BOTH axes. Everything that waits
   uses these — there is no second way to draw a spinner.

   `sm` is the in-button size, `lg` the full-page one. */
function spinner(size) {
  return `<span class="ld-spin${size ? ' ld-' + size : ''}"></span>`;
}
/* the markup, for the many places that build a string rather than nodes */
function loadingHTML(text, inline) {
  return `<div class="ld${inline ? ' ld-inline' : ''}">${spinner()}` +
         `<span class="ld-txt">${esc(text || L('Loading…'))}</span></div>`;
}
function emptyHTML(title, text) {
  return `<div class="ld ld-empty"><span class="ld-title">${esc(title)}</span>` +
         (text ? `<span class="ld-txt">${esc(text)}</span>` : '') + `</div>`;
}
/* replace a container's contents with the wait block */
function setLoading(node, text, inline) {
  const n = (typeof node === 'string') ? $(node) : node;
  if (!n) return;
  n.innerHTML = loadingHTML(text, inline);
}
function setEmpty(node, title, text) {
  const n = (typeof node === 'string') ? $(node) : node;
  if (!n) return;
  n.innerHTML = emptyHTML(title, text);
}

/* ─── theme / accent / scale ────────────────────────────────── */
function applyTheme() {
  const unit = $('unit');
  unit.dataset.theme = S.theme;
  /* ⚠ AND ON THE ROOT. The corner island, the camera overlay and the parking
     ghost are drawn OUTSIDE .unit, so a `[data-theme]` rule scoped to the unit
     never reaches them — which is why VERA stayed black in light mode. */
  document.documentElement.dataset.theme = S.theme;
  /* a game on screen draws on its own canvas from a palette it captured when
     it started, and the theme button is on the rail — so it has to be told */
  /* the state palette follows the appearance (see SYS_L / SYS_D) */
  Object.assign(SYS, S.theme === 'light' ? SYS_L : SYS_D);
  if (typeof arThemeChanged === 'function') arThemeChanged();
  // ⚠ every accent tint is precomputed as plain rgba: CEF drops color-mix()
  // at computed-value time and the property paints TRANSPARENT in game —
  // that made the whole tablet invisible. Set on the unit AND the root so
  // screen-level overlays (VERA, cameras, ghost) resolve them too.
  const accent = (S.theme === 'dark' && DARK_TWIN_OF[String(S.accent).toUpperCase()]) || S.accent;
  const n = parseInt(accent.slice(1), 16);
  const r = (n >> 16) & 255, g = (n >> 8) & 255, b = n & 255;
  const t = a => `rgba(${r},${g},${b},${a})`;
  const mixc = (o, p) => `rgb(${Math.round(r + (o - r) * p)},${Math.round(g + (o - g) * p)},${Math.round(b + (o - b) * p)})`;
  [unit, document.documentElement].forEach(el => {
    const s = el.style;
    s.setProperty('--accent', accent);
    [5, 8, 12, 16, 22, 26, 28, 30, 38, 45, 55, 60].forEach(a => s.setProperty('--acc-' + a, t(a / 100)));
    s.setProperty('--acc-up', mixc(255, 0.08));
    s.setProperty('--acc-down', mixc(0, 0.28));
    /* ⚠ the accent as TEXT, and it has to know which way is up. VERA's state
       pill used to be a hardcoded #859BFF, so any other accent left one blue
       chip in the middle of the card. The raw accent is too dark to read at
       9px on a near-black panel — and lifting it towards white is exactly
       wrong on the light theme, where it has to go the other way. */
    s.setProperty('--acc-soft', S.theme === 'light' ? mixc(0, 0.30) : mixc(255, 0.55));
  });
  $('themeIcon').setAttribute('href', S.theme === 'dark' ? '#i-sun' : '#i-moon');
}
function persistSettings() {
  post('settings', {
    theme: S.theme, accent: S.accent, units: S.units, vol: S.vol,
    voice: S.voice, voiceVol: S.voiceVol, callouts: S.callouts, ui: S.ui,
    uiScale: S.uiScale, locale: S.locale,
    /* ⚠ the rail, the HUD corner and the alarm go through HERE and not
       localStorage. That is the whole point: KVP is per-character and
       survives a cache clear, so the sidebar a driver arranged is the
       sidebar they get back on any PC. */
    dock: Array.isArray(S.dock) ? S.dock : null,
    hudPos: S.hudPos, alarm: S.alarm, alarmHorn: S.alarmHorn,
  });
}
/* ─── the drive HUD's corner ─────────────────────────────────────
   The turn card that stays up with the tablet CLOSED was welded to the
   top-left, which is exactly where a lot of servers already put their
   own HUD. It is a data attribute now and every corner is a CSS rule —
   see the .hud block in style.css. */
/* The four corners. The VALUES here are only the English fallback and the
   set of valid keys — every user-facing read goes through L('hud.' + key),
   because this object is built when the script is parsed and the driver's
   language is not known until the unit opens. */
const HUD_POS = {
  tl: 'Top left', tr: 'Top right', bl: 'Bottom left', br: 'Bottom right',
};
/* the corner belongs to the STACK now, not to the turn card: the HUD and
   VERA's island queue inside it, so there is one corner to place */
function applyHudPos() {
  const c = $('corner');
  if (c) c.dataset.pos = HUD_POS[S.hudPos] ? S.hudPos : 'tl';
}

/* ─── fitting the unit to the window ─────────────────────────────
   ⚠ THE UNIT IS A FIXED 1280×720 SURFACE and everything inside it is
   laid out in px against that. It is not a responsive document and
   turning it into one would mean redrawing every screen — so what
   "responsive" means here is that the fixed surface is SCALED to fit
   whatever window it is given, edge to edge, at any aspect ratio.

   What was here divided by 1380×810 — i.e. it reserved 100px of margin
   on a 1280-wide design — so on a 1280×720 monitor (still the most
   common one on a FiveM server) the tablet came up at 0.89 and sat in
   a black frame with a hundred wasted pixels around it. And the cap of
   1.12 meant a 1440p screen got a tablet using two-thirds of its
   height for no reason.

   Now: fit the real 1280×720 box inside the real viewport, keep a
   proportional breathing margin instead of a fixed one, and let it
   scale up as far as the screen allows. The aspect ratio is preserved
   on both axes, so 21:9 and 16:10 both fill correctly.

   ⚠ AND IT IS NO LONGER EDGE TO EDGE. `pad` used to be 0.965, i.e. the
   tablet took 96.5% of the tight axis: on a 1080p screen it came up
   1853×1042 and there was no game left around it. A head unit is a
   thing you glance at WHILE DRIVING — it has to sit ON the screen, not
   BE the screen, or you cannot see the road you are steering down.

   UNIT_FIT is the share of the window the unit fills at the default
   size, and S.uiScale (Settings › Display › Screen size, 0.75–1.25)
   multiplies it, so a driver on a 4K panel and one on a laptop can each
   land somewhere comfortable. The product is still clamped by the
   viewport on BOTH axes, so no setting can push the unit off screen. */
const UNIT_W = 1280, UNIT_H = 720;
const UNIT_FIT = 0.80;          // 80% of the tight axis at scale 1.0
function fitUnit() {
  const u = clamp(Number(S.uiScale) || 1, 0.75, 1.25);
  const pad = clamp(UNIT_FIT * u, 0.45, 0.99);
  const scale = Math.min(
    (window.innerWidth * pad) / UNIT_W,
    (window.innerHeight * pad) / UNIT_H,
    2.2,                        // a sane ceiling for 4K/5K, not a design limit
  );
  const v = Math.max(0.35, scale).toFixed(4);
  $('unit').style.setProperty('--unit-scale', v);
  /* ⚠ AND ON THE ROOT. VERA's centred card is drawn OUTSIDE .unit and has to
     scale WITH the tablet, or on a 1440p screen a 560px card sits like a
     postage stamp in the middle of a tablet twice its size. */
  document.documentElement.style.setProperty('--unit-scale', v);
}
window.addEventListener('resize', fitUnit);

/* ─── view switching ────────────────────────────────────────── */
function setView(v) {
  if (v !== 'app' && S.view === 'app') post('sensorsWanted', { on: false });
  S.view = v;
  ['home', 'apps', 'app'].forEach(x => $('view-' + x).classList.toggle('on', x === v));
  /* the rail says where you are, and it says it from HERE — every route
     into a view ends up in this function, so marking it anywhere else is
     a mark that some path forgets to update (open() did: it rendered the
     rail before it set the view, so Home was never lit on a fresh open) */
  markDockCurrent();
}
function openApp(id) {
  // pure-action apps — no page at all, straight into the real thing.
  // Exception: while a manoeuvre is RUNNING, Auto Park opens the progress
  // page (the only place with the Cancel button).
  if (id === 'autopark' && S.parkStage < 2) {
    closeAssistant();
    post('parkManual');
    return;
  }
  if (id === 'cameras') {
    closeAssistant();
    post('camLive', { view: 'rear', overlay: true });
    return;
  }
  S.app = id;
  closeAssistant();
  setView('app');
  /* the proximity sensors cost raycasts on the client; it only runs them
     while a page that draws them is on screen */
  post('sensorsWanted', { on: id === 'cameras' });
  const a = APPS.find(x => x.id === id) || APPS[0];
  $('curName').textContent = appName(a);
  $('curHint').textContent = appHint(a);
  $('curTile').innerHTML = tileArt(a);
  document.querySelectorAll('.screen').forEach(s => s.classList.toggle('on', s.id === 's-' + id));
  const fn = SCREEN_RENDER[id];
  if (fn) fn();
  appUse(id);            // this is what teaches the rail
  renderDock();
}
const SCREEN_RENDER = {};

/* ═══ THE RAIL ════════════════════════════════════════════════════
   ⚠ IT NO LONGER LEARNS, AND THAT IS THE FIX.

   What was here ranked every app by a decaying use-count and drew the
   top four, then a RECENT strip of three under a divider. It was a
   nice idea and it was the wrong one for a thing you press while
   driving:

     · it MOVED. Open Weather twice and it displaced Vehicle; leave it
       a fortnight and the decay put Vehicle back. The one control
       surface you should be able to hit without looking was the only
       one whose contents changed under your hand.
     · it was NEVER THE SAME TWICE. Two players, two rails. Nothing to
       document, nothing to point at, no muscle memory to build.
     · it did not SURVIVE. The ranking lived in localStorage, which is
       per-PC and gone the day CEF's cache is cleared — so the rail a
       driver had trained was not the rail they got back.

   Now: a fixed list the driver owns. It ships with a sensible six,
   they change it in Settings › Sidebar, and it is saved through the
   SAME channel as the theme and the accent — KVP on the client — so
   it is identical on every open, on every character, on any PC.

   `use`/`recent` are still tracked: the home screen's Recent card
   reads them. They just do not move the rail any more. */
const DOCK_DEFAULT = ['nav', 'phone', 'music', 'vehicle', 'climate', 'settings'];
const DOCK_MAX = 7;         // what fits in a 720px rail beside the fixed buttons

function appUse(id) {
  if (!id || id === 'store') return;             // opening the Store is not a habit
  const u = S.use[id] || { n: 0, at: 0 };
  u.n += 1;
  u.at = Date.now();
  S.use[id] = u;
  S.recent = [id].concat((S.recent || []).filter(x => x !== id)).slice(0, 8);
  saveUse();
}

/* Rank by count, but halve it every fortnight of not being opened.
   Used by the home screen's Recent card — no longer by the rail. */
function appScore(id) {
  const u = S.use[id];
  if (!u) return 0;
  const days = (Date.now() - (u.at || 0)) / 86400000;
  return u.n * Math.pow(0.5, days / 14);
}

/* An app can only be in the rail if it exists AND is installed — an app
   uninstalled from the Store must not leave a hole (or a dead button)
   behind, and it has to come back in place when it is reinstalled. That
   is why the saved list is filtered at RENDER time and never trimmed on
   disk. */
function dockOk(id) {
  const a = APPS.find(x => x.id === id);
  return !!(a && isInstalled(a));
}
function dockIds() {
  const list = Array.isArray(S.dock) ? S.dock : DOCK_DEFAULT;
  const seen = new Set();
  return list.filter(id => dockOk(id) && !seen.has(id) && seen.add(id)).slice(0, DOCK_MAX);
}

function dockBtn(id, cls) {
  const a = APPS.find(x => x.id === id);
  if (!a) return null;
  const b = el('button', cls || null, `<span class="dock-art">${tileArt(a)}</span><span class="dot"></span>`);
  b.dataset.app = id;
  b.title = appName(a);
  dockDot(b, id);
  b.onclick = () => openApp(id);
  return b;
}
/* the dot is the only live state the rail carries: music playing. Keyed on
   the value it is already showing, so a tick that changed nothing does not
   write to the DOM at all. */
function dockDot(b, id) {
  const want = (id === 'music' && S.playing) ? '#fff' : '';
  if (b.dataset.dot === want) return;
  b.dataset.dot = want;
  b.querySelector('.dot').style.background = want || 'transparent';
}

/* ⚠ THIS REBUILDS ONLY WHAT CHANGED, AND THAT IS THE WHOLE BUG.
   It used to open with `dock.innerHTML = ''`. renderHome() runs off the
   250ms telemetry tick and ends in renderNowPlaying(), which calls this
   — so every quarter of a second the entire rail was DESTROYED and
   built again. The tile under the pointer was therefore a brand new
   element four times a second: :hover stopped matching the node that
   was animating, the replacement was created already-hovered, and its
   zoom started again from scale 1. Held still, that reads as an icon
   that zooms for ever, and NO CSS can fix it — the animating element
   keeps being thrown away.

   It is the same disease renderQuickToggles was cured of (see the long
   note over it), one function along. The rule for anything the tick can
   reach: build once, then write only what actually differs. */
function renderDock() {
  const dock = $('dock');
  if (!dock) return;
  const ids = dockIds();
  const same = dock.children.length === ids.length
    && ids.every((id, i) => dock.children[i].dataset.app === id);
  if (!same) {
    dock.innerHTML = '';
    ids.forEach(id => { const b = dockBtn(id); if (b) dock.appendChild(b); });
  } else {
    ids.forEach((id, i) => {
      const b = dock.children[i];
      dockDot(b, id);
      const title = appName(APPS.find(x => x.id === id) || { id });
      if (b.title !== title) b.title = title;      // the language can change under it
    });
  }
  /* the open app is marked in the rail. It never was, so with six
     near-identical tiles there was nothing to say which one you were in. */
  markDockCurrent();
}
function markDockCurrent() {
  const home = $('btnHome'), apps = $('btnApps');
  if (home) home.classList.toggle('on', S.view === 'home');
  if (apps) apps.classList.toggle('on', S.view === 'apps');
  const dock = $('dock');
  if (dock) {
    const ids = dockIds();
    Array.prototype.forEach.call(dock.children, (b, i) => b.classList.toggle('on', ids[i] === S.app && S.view === 'app'));
  }
  railMark();
}
/* the marker travels rather than blinking from one tile to the next — see
   the note over .rail-mark. Measured off the real button, so it lands right
   whatever size the tiles have shrunk to with a full rail. */
function railMark() {
  const bar = $('railMark');
  if (!bar) return;
  const cur = document.querySelector('.rail .rail-btn.on, .rail .dock button.on');
  if (!cur) { bar.style.opacity = '0'; return; }
  const h = Math.round(cur.offsetHeight * 0.4);
  bar.style.height = h + 'px';
  bar.style.transform = 'translateY(' + Math.round(cur.offsetTop + (cur.offsetHeight - h) / 2) + 'px)';
  bar.style.opacity = '1';
}
function unreadCount() { return (S.threads || []).reduce((n, th) => n + (th.unread || 0), 0); }
function isInstalled(a) { return !a.opt || S.installed.has(a.id); }
function renderAppsGrid() {
  const q = S.query.trim().toLowerCase();
  const base = APPS.filter(isInstalled);
  const list = q ? base.filter(a => appName(a).toLowerCase().includes(q)) : base;
  const g = $('appsGrid');
  g.innerHTML = '';
  /* ⚠ the icons only pop in when the GRID is what changed. Typing in the
     search box rebuilds this list on every keystroke, and a staggered
     entrance per letter is a page that will not sit still while you are
     trying to read it. */
  g.classList.toggle('stagger', !q);
  g.classList.toggle('pop', !q);
  const unread = unreadCount();
  list.forEach((a, i) => {
    const badge = (a.id === 'messages' && unread) ? `<span class="tile-badge">${unread}</span>` : '';
    const b = el('button', 'app-tile',
      `<span class="tilewrap"><span class="tilebg">${tileArt(a)}</span>${badge}</span><span class="tilename">${esc(appName(a))}</span>`);
    b.style.setProperty('--i', i);
    b.onclick = () => openApp(a.id);
    g.appendChild(b);
  });
  if (!list.length) g.appendChild(el('div', 'apps-empty', esc(L('ui.noResults', { q: S.query }))));
  const c = $('appsCount');
  if (c) c.textContent = q ? L('ui.ofTotal', { n: list.length, total: base.length }) : L('ui.installed', { n: base.length });
  renderHomeWidgets();
}
/* The bottom dock is gone — see the note in index.html. The left rail is
   the only global dock now, and it is ranked by what you actually open. */
function renderHomeDock() { /* removed */ }

/* ─── STORE ──────────────────────────────────────────────────
   Optional apps install to localStorage; the driver curates the
   home screen. Core apps never show here. */
/* GET and OPEN are the SAME button in two states, and it is a fixed width in
   both — that is the whole of "align GET with OPEN". A narrower GET than OPEN
   made every row's right edge zig-zag down the list. */
function storeBtn(a) {
  const inst = S.installed.has(a.id);
  const b = el('button', 'st-get' + (inst ? ' open' : ''), esc(inst ? L('OPEN') : L('GET')));
  b.onclick = e => {
    e.stopPropagation();
    if (S.installed.has(a.id)) { openApp(a.id); return; }
    if (b.dataset.busy) return;
    b.dataset.busy = '1';
    b.classList.add('busy');
    b.innerHTML = spinner('sm');
    setTimeout(() => {
      S.installed.add(a.id);
      saveInstalled();
      say(L('{name} installed', { name: appName(a) }), 'success');
      if (S.app === 'store') SCREEN_RENDER.store();
      renderAppsGrid();
    }, 620);
  };
  return b;
}

/* Uninstall. It used to be a bare ✕ floating to the RIGHT of OPEN, which read
   as "close" rather than "remove" and pushed OPEN out of line with GET. It is
   a labelled button now, and it sits to the LEFT of the primary one, where a
   destructive action belongs. */
function storeUninstallBtn(a) {
  const b = el('button', 'st-uninstall', esc(L('Uninstall')));
  b.title = L('Remove {name} from the home screen', { name: appName(a) });
  b.onclick = e => {
    e.stopPropagation();
    S.installed.delete(a.id);
    saveInstalled();
    if (S.app === a.id) { setView('home'); S.app = null; }
    say(L('{name} uninstalled', { name: appName(a) }), 'inform');
    if (S.app === 'store') SCREEN_RENDER.store();
    renderAppsGrid();
    renderDock();
  };
  return b;
}
SCREEN_RENDER.store = function renderStore() {
  const feats = APPS.filter(a => a.opt);
  const d = new Date();
  $('storeDay').textContent = d.toLocaleDateString(dateLocale(), { weekday: 'long', day: 'numeric', month: 'long' }).toUpperCase();
  paintMe('storeAva');
  const feat = feats.find(a => !S.installed.has(a.id)) || feats[0];
  const hero = $('storeHero');
  hero.style.background = `linear-gradient(135deg, ${shade(feat.color, 34)} 0%, ${shade(feat.color, -6)} 55%, ${shade(feat.color, -36)} 100%)`;
  hero.innerHTML =
    `<span class="st-heromid"><span class="st-tag">${esc(L(feat.cat || N('apps')).toUpperCase())} · ${esc(L('FEATURED'))}</span>` +
    `<span class="st-heroname">${esc(appName(feat))}</span><span class="st-herodesc">${esc(L(feat.desc))}</span>` +
    `<span class="st-herometa">★ ${esc(feat.rate)} · ${esc(L('{n} ratings', { n: feat.rc }))} · ${esc(feat.size)}</span><span class="st-herobtn"></span></span>` +
    `<span class="st-ic st-icL">${tileArt(feat)}</span>`;
  const heroBtns = hero.querySelector('.st-herobtn');
  if (S.installed.has(feat.id)) heroBtns.appendChild(storeUninstallBtn(feat));
  heroBtns.appendChild(storeBtn(feat));
  const wrap = $('storeList');
  wrap.innerHTML = '';
  feats.forEach(a => {
    const inst = S.installed.has(a.id);
    const row = el('div', 'st-row',
      `<span class="st-ic">${tileArt(a)}</span><span class="st-mid"><span class="st-name">${esc(appName(a))}</span>` +
      `<span class="st-desc">${esc(L(a.desc))}</span>` +
      `<span class="st-meta"><span class="st-star">★ ${esc(a.rate)}</span><span class="st-sub">${esc(a.rc)} · ${esc(L(a.cat))} · ${esc(a.size)}</span></span></span>`);
    const btns = el('span', 'st-btns');
    if (inst) btns.appendChild(storeUninstallBtn(a));   // LEFT of the primary button
    btns.appendChild(storeBtn(a));
    row.appendChild(btns);
    wrap.appendChild(row);
  });
  $('storeCount').textContent = L('{n} of {total} installed', { n: feats.filter(a => S.installed.has(a.id)).length, total: feats.length });
};

/* the home widgets — live mirrors of weather / audio / vehicle */
function skyGrad(w, hour) {
  const k = String(w || '').toLowerCase();
  const night = hour != null && (hour >= 20 || hour < 6);
  if (k.includes('thunder') || k.includes('storm')) return 'linear-gradient(180deg,#3a3a3c,#14181f)';
  if (k.includes('rain') || k.includes('drizzle')) return 'linear-gradient(180deg,#5a6b82,#25303f)';
  if (k.includes('fog') || k.includes('smog') || k.includes('mist')) return 'linear-gradient(180deg,#8a94a6,#4a5364)';
  if (k.includes('snow') || k.includes('blizzard')) return 'linear-gradient(180deg,#aebfd4,#5d7290)';
  if (k.includes('cloud') || k.includes('overcast')) return night ? 'linear-gradient(180deg,#2c3550,#131a2c)' : 'linear-gradient(180deg,#7d8ba1,#3d4a5c)';
  return night ? 'linear-gradient(180deg,#1e2f63,#0a1029)' : 'linear-gradient(180deg,#0091ff,#0070db)';
}
/* ⚠ CONTRAST. This used to paint the chip with the state colour at 17%
   alpha AND set the text to that same colour — amber text on amber
   wash, on a light widget. It was barely legible in dark and worse in
   light. A state chip is now SOLID with white text, and the neutral
   state is a solid slate, so both read at a glance in either theme. */
function wgChip(elm, txt, color) {
  elm.textContent = txt;
  elm.style.background = color || '#636366';
  elm.style.color = '#fff';
}
function renderHomeWidgets() {
  if (!$('wgTemp')) return;
  const t = S.t;
  if (t) {
    $('wgCity').textContent = t.district || t.street || 'Los Santos';
    $('wgTemp').textContent = t.temp + '°';
    $('wgCond').textContent = t.weather ? L(t.weather) : '—';
    $('wgHL').textContent = L('H:{hi}° L:{lo}°', { hi: t.temp + 2, lo: t.temp - 6 });
    $('wgWeather').style.background = skyGrad(t.weather, t.clockH);
    $('wgFuelFill').style.width = Math.round(t.fuel) + '%';
    $('wgFuelFill').style.background = fuelColor(t.fuel);
    $('wgFuelPct').textContent = Math.round(t.fuel) + '%';
    wgChip($('wgLock'), t.locked ? L('Locked') : L('Unlocked'), t.locked ? '#34c759' : null);
    wgChip($('wgEng'), t.engine ? L('Engine on') : L('Engine off'), t.engine ? '#ff9230' : null);
  }
  $('wgVehName').textContent = S.veh.label;
  $('wgPlate').textContent = S.veh.plate;
  if (S.source === 'radio' && S.stationIdx >= 0) {
    const st = S.radios[S.stationIdx];
    $('wgTitle').textContent = st ? st.n : L('Radio');
    $('wgArtist').textContent = L('Game Radio · LIVE');
    $('wgArt').style.background = 'linear-gradient(135deg,#00c0e8,#6d7cff)';
    $('wgFill').style.width = '100%';
  } else {
    const tr = currentTrack();
    const none = tr.t === '—';
    $('wgTitle').textContent = none ? L('home.nothingPlaying') : tr.t;
    $('wgArtist').textContent = none ? L('Tap to open Audio') : tr.a;
    $('wgArt').style.background = none ? '' : tr.art;
    $('wgFill').style.width = (tr.s ? clamp(S.elapsed / tr.s * 100, 0, 100) : 0) + '%';
  }
  $('wgPlayIcon').setAttribute('href', S.playing ? '#i-pause' : '#i-play');
}

/* ─── topbar + home (telemetry driven) ──────────────────────── */
function speedVal(kmh) {
  return Math.round(S.units === 'mph' ? kmh * 0.621371 : kmh);
}
function fuelColor(f) { return f < 15 ? '#ff4245' : f < 30 ? '#ff9230' : '#34c759'; }

/* ═══ THE STATUS PILL ═════════════════════════════════════════════
   Priority, highest first: a live call beats a turn, a turn beats
   what is playing, and the clock is what is left when nothing else
   is happening. Pressing it opens whatever it is currently showing,
   so it is a shortcut as well as a read-out. */
function renderIsland() {
  const isl = $('island');
  if (!isl) return;
  const t = S.t;
  const r = routeShown(t && t.route);
  const tr = (typeof currentTrack === 'function') ? currentTrack() : null;
  const hasTrack = !!(tr && tr.t && tr.t !== '—');

  let mode = 'clock', icon = '#i-clock', main = '', sub = '', art = '';

  if (S.call) {
    mode = 'call';
    icon = '#i-phone';
    main = S.call.name || S.call.number || L('Call');
    sub = S.call.state === 'active' ? L('{time} · in progress', { time: fmtTime(S.callSec) })
        : S.call.state === 'ringing' ? L('Incoming call') : L('Calling…');
  } else if (r && r.active) {
    mode = 'nav';
    const arrived = (r.air != null ? r.air : r.dist) < NAV_ARRIVE_M;
    const hasDir = DIRICON[r.dir] != null;
    const useJ = hasDir && r.dir >= 3 && r.jdist != null && r.jdist >= 0 && r.jdist < 4000;
    const [n, u] = hudDist(arrived ? 0 : (useJ ? r.jdist : r.dist));
    icon = arrived ? '#i-flag' : (hasDir ? DIRICON[r.dir] : '#i-turn-straight');
    main = arrived ? L('Arrived') : (n + ' ' + u);
    sub = arrived ? (r.label || '') : (r.next || r.label || '');
  } else if (hasTrack && S.source === 'library') {
    mode = 'music';
    icon = '#i-music';
    main = tr.t;
    sub = tr.a;
    art = tr.art;
  } else {
    main = t ? (pad2(t.clockH) + ':' + pad2(t.clockM)) : '--:--';
    sub = new Date().toLocaleDateString(dateLocale(), { weekday: 'short', day: 'numeric', month: 'short' });
  }

  /* ⚠ THE SWAP IS ANIMATED, THE TICK IS NOT. This runs four times a
     second; replaying the animation on every one of them would leave the
     island permanently twitching. It fires only when the island changes
     what it is ABOUT — a call arriving over a turn, a turn giving way to
     the clock — which is exactly when the reader needs telling. */
  const cls = 'island ' + mode + (mode === 'clock' ? '' : ' wide');
  if (isl.dataset.mode !== mode) {
    isl.dataset.mode = mode;
    isl.className = cls;          // strip .swap …
    void isl.offsetWidth;         // … force the reflow that lets it restart …
    isl.className = cls + ' swap';// … and play it once
  }
  $('islIcon').setAttribute('href', icon);
  $('islMain').textContent = main;
  $('islSub').textContent = sub;
  /* the cover art replaces the dot while music is the live thing */
  $('islLeft').style.background = (mode === 'music' && art) ? art : '';
  $('islIcon').style.display = (mode === 'music' && art) ? 'none' : '';
  const right = $('islRight');
  right.classList.toggle('on', mode === 'music');
  $('islEq').classList.toggle('paused', !S.playing);
}

/* ── the always-on turn strip ────────────────────────────────────
   Driven from the same route the island reads, but it is NOT the
   island: it never gives its slot up to a call or to a track, which
   is the entire reason it exists. Hidden the moment there is no
   route, so it costs nothing when nobody is navigating. */
function renderTurnStrip() {
  const box = $('tbTurn');
  if (!box) return;
  const r = routeShown(S.t && S.t.route);
  if (!r || !r.active) { box.classList.remove('on'); return; }
  const arrived = (r.air != null ? r.air : r.dist) < NAV_ARRIVE_M;
  const hasDir = DIRICON[r.dir] != null;
  /* the junction distance while there IS a junction, the destination
     distance when the road just runs on — same rule as everywhere else */
  const useJ = hasDir && r.dir >= 3 && r.jdist != null && r.jdist >= 0 && r.jdist < 4000;
  const [n, u] = hudDist(arrived ? 0 : (useJ ? r.jdist : r.dist));
  box.classList.add('on');
  box.classList.toggle('soon', !arrived && useJ && r.jdist < 120);
  $('tbTurnIc').setAttribute('href', arrived ? '#i-flag' : (hasDir ? DIRICON[r.dir] : '#i-turn-straight'));
  $('tbTurnDist').textContent = arrived ? L('Arrived') : (n + ' ' + u);
  $('tbTurnStreet').textContent = arrived ? (r.label || '') : (r.next || r.street || '');
}

function renderTopbar() {
  const t = S.t; if (!t) return;
  renderIsland();
  renderTurnStrip();
  $('hSpeed').textContent = speedVal(t.speed);
  $('hUnit').textContent = S.units.toUpperCase();
  $('hGear').textContent = t.gear;
  $('hFuelFill').style.width = Math.round(t.fuel) + '%';
  $('hFuelFill').style.background = fuelColor(t.fuel);
  $('hTemp').textContent = t.temp + '°';
}

/* ─── audio gate ─────────────────────────────────────────────
   CEF opens every page with the autoplay gate SHUT. An AudioContext
   built before the page has seen a real click stays `suspended`, and a
   suspended context still accepts connections and still reports the
   media element as playing — it simply never reaches the speakers.
   That single fact silenced two features at once: the library was
   routed through a WebAudio graph (progress bar ran, no sound) and the
   parking beeper was a bare oscillator (no sound at all).

   From here on everything audible goes through plain media elements,
   which CEF does allow, and WebAudio is only ever an optional garnish
   on top. Nothing you need to hear depends on it. */
const AU = { ctx: null, pending: new Set() };
function audioCtx() {
  try {
    if (!AU.ctx) {
      const C = window.AudioContext || window.webkitAudioContext;
      if (!C) return null;
      AU.ctx = new C();
    }
    if (AU.ctx.state === 'suspended') AU.ctx.resume().catch(() => {});
  } catch (e) { AU.ctx = null; }
  return AU.ctx;
}
/* true only when the graph is REALLY running: never hand audio to a
   context that could not be resumed, because there is no way back */
function audioGraphReady() { return !!(AU.ctx && AU.ctx.state === 'running'); }
/* anything the gate refuses is parked and retried on the next real input */
function playEl(e) {
  try {
    const p = e.play();
    if (p && typeof p.catch === 'function') {
      p.then(() => AU.pending.delete(e)).catch(() => AU.pending.add(e));
    }
  } catch (err) { AU.pending.add(e); }
}
function unlockAudio() {
  audioCtx();
  // a real gesture is the best moment to ask a YouTube embed again: it is the
  // one thing that can lift a gate the iframe never inherited from us
  if (typeof mediaUnlock === 'function') mediaUnlock();
  if (!AU.pending.size) return;
  AU.pending.forEach(e => {
    try {
      const p = e.play();
      if (p && typeof p.catch === 'function') p.then(() => AU.pending.delete(e)).catch(() => {});
    } catch (err) { /* still gated */ }
  });
}
['pointerdown', 'mousedown', 'keydown', 'touchstart'].forEach(ev =>
  document.addEventListener(ev, unlockAudio, { capture: true, passive: true }));

/* ⚠ THE PRESS TICK IS GONE, on request. Every button used to play a short
   synthesised tick through a delegated pointerdown listener (uiTap/uiTone),
   with an "Interaction sounds" switch in Settings. Removed outright: the
   listener, the tones and the switch. `S.ui` is still persisted and still
   gates the optional boot chime, nothing else. */


/* ─── GPS voice guidance ─────────────────────────────────────
   Speaks turn prompts from real bearing/distance. Runs from the
   telemetry tick while the tablet is open, and from slim 'nav'
   messages while it is closed. Music ducks while speaking. */
const voicePlayer = new Audio();
function vo(name) {
  if (!S.voice || S.voiceVol <= 0) return;
  try {
    voicePlayer.src = 'voice/' + name + '.mp3';
    voicePlayer.volume = clamp(S.voiceVol / 100, 0.05, 1);
    MEDIA.duck = 0.35;                                   // duck media while speaking
    applyAllVol();
    voicePlayer.onended = () => { MEDIA.duck = 1; applyAllVol(); };
    voicePlayer.onerror = () => { MEDIA.duck = 1; applyAllVol(); };
    playEl(voicePlayer);
  } catch (e) { /* ignore */ }
}
/* ── spoken turn-by-turn ─────────────────────────────────────
   The shipped clips in html/voice can only ever say "turn right". This
   speaks whole sentences — "In 200 metres, turn right onto Alta Street" —
   through the SAME neural voice and the same server-side clip cache VERA
   uses, so a phrase is synthesised once for the entire server and is
   instant from then on.

   It degrades instead of going quiet: no answer from the server within a
   couple of seconds (no internet, TTS down) and the matching shipped clip
   plays instead. Everything routes through a plain <audio> element and a
   data: URI, never WebAudio, because that is the path CEF's autoplay gate
   actually lets through. */
const NAVV = { clips: new Map(), order: [], pending: null, timer: null, speaking: false };
function navVoiceReady(id, b64) {
  if (!id || !b64) return;
  if (!NAVV.clips.has(id)) {
    NAVV.clips.set(id, 'data:audio/mpeg;base64,' + b64);
    NAVV.order.push(id);
    while (NAVV.order.length > 40) NAVV.clips.delete(NAVV.order.shift());
  }
}
function navPlayUri(uri) {
  try {
    voicePlayer.src = uri;
    voicePlayer.volume = clamp(S.voiceVol / 100, 0.05, 1);
    MEDIA.duck = 0.35;
    applyAllVol();
    NAVV.speaking = true;
    const done = () => {
      MEDIA.duck = 1;
      applyAllVol();
      NAVV.speaking = false;
      if (S.app === 'nav') renderNavVoiceBtn();
    };
    voicePlayer.onended = done;
    voicePlayer.onerror = done;
    playEl(voicePlayer);
    if (S.app === 'nav') renderNavVoiceBtn();
  } catch (e) { NAVV.speaking = false; }
}
/* ── say it ───────────────────────────────────────────────────────
   ⚠ WHY THIS USED TO LAG, AND IT WAS NOT THE SERVER

   Every prompt asked the server to synthesise a sentence and then sat
   on a 2 200 ms timer before falling back to a shipped clip. On a cache
   HIT that is instant — but the sentences carried a distance and a
   street name, so almost every one was unique and almost every one
   MISSED. The result: two seconds of silence, then a late "right",
   by which point the junction had gone past.

   Two changes fix it, and the second is the important one:

     · `urgent` prompts — the turn itself — NEVER wait. The shipped
       clip plays immediately from disk, and the synthesis is still
       requested so the phrase is cached for next time. Zero latency,
       always, whatever the server is doing.
     · the advance warning can afford to wait, but only a little: 700ms,
       not 2 200. You have ten-odd seconds there, and a beat of silence
       is fine; two seconds is not.

   Paired with fmtSpokenDist() bucketing distances into a handful of
   values, the phrases repeat, the cache starts hitting, and the full
   sentence becomes the normal case rather than the lucky one. */
function navSay(text, clip, urgent, alt) {
  if (!S.voice || S.voiceVol <= 0) return;
  const cached = NAVV.clips.get(text);
  if (cached) { navPlayUri(cached); return; }
  /* `alt` is a plainer wording of the same thing that navPrewarm() has
     already had synthesised. Saying "you have arrived at your destination"
     in the real voice, now, beats the exact street name arriving late — or,
     as it turned out, not arriving at all. */
  if (alt) {
    const spare = NAVV.clips.get(alt);
    if (spare) {
      navPlayUri(spare);
      post('navSay', { text: text });     // …and have the exact one for next time
      return;
    }
  }

  if (urgent) {
    if (clip) vo(clip);                 // local file, on the spot
    post('navSay', { text: text });     // …and cache it for the next one
    return;
  }

  if (NAVV.timer) clearTimeout(NAVV.timer);
  NAVV.pending = { text: text, clip: clip };
  post('navSay', { text: text });
  NAVV.timer = setTimeout(() => {
    NAVV.timer = null;
    const p = NAVV.pending;
    NAVV.pending = null;
    if (p && p.clip) vo(p.clip);
  }, 700);
}
/* the clip (or the failure) coming back from the server */
function navVoiceIn(clip) {
  if (!clip) return;
  const want = NAVV.pending;
  if (clip.b64 && clip.say) {
    navVoiceReady(clip.say, clip.b64);
  }
  if (!want || want.text !== clip.say) return;   // a later prompt already won
  if (NAVV.timer) { clearTimeout(NAVV.timer); NAVV.timer = null; }
  NAVV.pending = null;
  if (!S.voice || S.voiceVol <= 0) return;
  const uri = NAVV.clips.get(clip.say);
  if (uri) navPlayUri(uri);
  else if (want.clip) vo(want.clip);
}
/* warm the fixed phrases the moment a route starts, so the first real
   instruction does not wait on a synthesis round trip */
function navPrewarm() {
  /* arrival first, deliberately: it is the phrase whose absence turns the
     end of a journey into silence, and it is the one that has the whole
     trip to be ready */
  const base = ['You have arrived at your destination.',
                'Turn left.', 'Turn right.', 'Keep left.', 'Keep right.', 'Make a U-turn.'];
  /* the advance warnings too — with distances bucketed there are only a
     handful of them, and they are the phrases that used to miss */
  const d = S.units === 'mph' ? ['200 yards', '300 yards', '500 yards'] : ['200 metres', '300 metres', '500 metres'];
  d.forEach(x => { base.push('In ' + x + ', turn left.'); base.push('In ' + x + ', turn right.'); });
  /* and the two destination call-outs, in the exact wording navVoiceTick uses */
  [fmtSpokenDist(200), fmtSpokenDist(500)].forEach(x => {
    base.push('In ' + x + ', you will arrive at your destination.');
  });
  /* ⚠ SPREAD OUT, not fired in one burst. Twelve simultaneous synthesis
     requests is twelve simultaneous calls out to the TTS service, and the
     phrases are not needed for minutes — there is no hurry whatsoever.
     The one that is fired immediately is the arrival line, because that is
     the phrase whose absence is a silent end to the trip. */
  const want = base.filter(t => !NAVV.clips.has(t));
  clearTimeout(navPrewarm.t);
  const step = i => {
    if (i >= want.length) return;
    post('navSay', { text: want[i] });
    navPrewarm.t = setTimeout(() => step(i + 1), 300);
  };
  step(0);
}

/* ⚠ BUCKETED, not rounded to the nearest 50. Rounding produced a
   different sentence every fifty metres, so the synthesis cache almost
   never hit and every prompt paid the full round trip. A driver cannot
   act on "three hundred and fifty metres" any differently from "three
   hundred" — but the cache can tell the difference, and that difference
   was the delay. */
function fmtSpokenDist(m) {
  if (S.units === 'mph') {
    const yd = m * 1.09361;
    if (yd >= 800) return 'half a mile';
    if (yd >= 400) return '500 yards';
    if (yd >= 250) return '300 yards';
    return '200 yards';
  }
  if (m >= 800) return 'one kilometre';
  if (m >= 400) return '500 metres';
  if (m >= 250) return '300 metres';
  return '200 metres';
}
/* 6 and 7 are a FORK, not a junction — "keep left" is what the on-screen
   text has always said, and the voice saying "turn left" at a motorway
   split sends people across a hatched area. The clip stays 'left'/'right';
   only the spoken sentence gets the right verb. */
const TURN_WORD = { 3: 'turn left', 4: 'turn right', 6: 'keep left', 7: 'keep right', 8: 'make a U-turn' };
const TURN_CLIP = { 3: 'left', 4: 'right', 6: 'left', 7: 'right', 8: 'uturn' };
function renderNavVoiceBtn() {
  const b = $('navVoiceBtn');
  if (!b) return;
  b.classList.toggle('on', !!S.voice);
  b.classList.toggle('speaking', !!(S.voice && NAVV.speaking));
  $('navVoiceIcon').setAttribute('href', S.voice ? '#i-voice' : '#i-voiceoff');
  $('navVoiceLbl').textContent = S.voice ? L('nav.voiceOn') : L('nav.voiceOff');
}
function toggleNavVoice() {
  S.voice = !S.voice;
  if (!S.voice) {
    try { voicePlayer.pause(); } catch (e) { }
    NAVV.pending = null;
    if (NAVV.timer) { clearTimeout(NAVV.timer); NAVV.timer = null; }
    NAVV.speaking = false;
    MEDIA.duck = 1;
    applyAllVol();
  } else {
    navPrewarm();
  }
  persistSettings();
  renderNavVoiceBtn();
  if (S.app === 'settings') SCREEN_RENDER.settings();
  say(S.voice ? L('nav.voiceGuidanceOn') : L('nav.voiceGuidanceOff'));
}

const NV = {
  active: false, dir: 'straight', lastTurnAt: 0,
  said500: false, said200: false, arrived: false, label: null,
  junKey: null, warned: false, fired: false, lastJ: 99999,
  lastDist: 99999, lastAt: 0,  // how close we were when the route last existed, and when
  /* ── the anti-nag state ────────────────────────────────────────
     spokeAt   when the last turn prompt went out, whatever it was
     side      which way that prompt sent the driver: 'L' | 'R' | 'U'
     pendDir   a direction the GPS has started reporting but has not
     pendN     yet held for long enough to be believed */
  spokeAt: 0, side: null, pendDir: null, pendN: 0, dirOk: null,
};
/* ⚠ WHY SHE SAID "RIGHT" FOUR TIMES AT ONE SLIP ROAD.
   Three separate things stacked, and each one on its own is enough:

     1. GenerateDirectionsToCoord DOES NOT HOLD STILL on the approach to
        an exit. It reports 4 (turn right), then 7 (keep right), then 2
        (follow the road), then 4 again, tick after tick — the game is
        re-evaluating a junction whose geometry is ambiguous.
     2. The junction key was `dir + '|' + street`, so EVERY ONE of those
        flips looked like a brand-new junction: warned/fired reset, and
        the prompt fired again.
     3. TURN_CLIP maps both 4 and 7 to the same 'right' clip, so all of
        that came out as the identical word. The driver hears "right,
        right, right" and cannot tell whether it is one instruction
        being repeated or four junctions in a row.

   The three fixes below match the three causes:

     · DIR_SIDE collapses the enum to the side you actually turn, so a
       4↔7 flip is the SAME junction and cannot re-key.
     · a direction has to be reported on two consecutive ticks (500 ms)
       before it is acted on, so a single-tick spike says nothing.
     · nothing is spoken within NV_GAP of the last turn prompt. Junctions
       genuinely closer together than that get one instruction, which is
       what a human navigator would do too.

   Arrival is deliberately outside all of it: "you have arrived" must
   never be swallowed by a cooldown. */
const DIR_SIDE = { 3: 'L', 6: 'L', 4: 'R', 7: 'R', 8: 'U' };
const NV_GAP = 4200;      // ms between two ADVANCE WARNINGS
const NV_EXEC_GAP = 2000; // …and between two turn instructions (see below)
const NV_HOLD = 2;        // ticks a direction must persist before it is believed
const NAV_ARRIVE_M = 45;     // "you are there" radius
/* …and how close the route has to have been when it VANISHED for that to
   count as having arrived rather than as somebody clearing the waypoint */
const NAV_GONE_M = 140;
/* ⚠ THE LABEL IS NOT ALWAYS A PLACE, AND THE VOICE READ IT OUT ANYWAY.
   A pin dropped on the map arrived here as the literal words "Dropped pin",
   so the unit announced "starting route to dropped pin" and, twenty minutes
   later, "you have arrived at dropped pin". No navigator says that. The
   client resolves a real street name for a pin now; anything still generic
   becomes "your destination", which is the sentence a navigator uses when
   the place has no name worth saying. */
const DEST_GENERIC = /^(dropped\s*pin|pin|waypoint|marker|destination|null|none|-+|—)$/i;
function destPhrase(label) {
  const s = String(label == null ? '' : label).trim();
  return (!s || DEST_GENERIC.test(s)) ? 'your destination' : s;
}
/* the one line that actually says it, from wherever arrival is noticed */
function navSayArrived(label) {
  const d = destPhrase(label);
  navSay(d === 'your destination'
           ? 'You have arrived at your destination.'
           : 'You have arrived at ' + d + '.',
         'arrive', false, 'You have arrived at your destination.');
}
/* the driver pressed End. The route is about to go inactive and that is a
   cancellation, not an arrival — nothing may claim otherwise. */
function navEnded() {
  NV.arrived = true;
  NV.lastDist = 99999;
  ARRIVE.was = null;
  ARRIVE.card = null;
}
function navVoiceTick(r) {
  if (!r || !r.active) {
    /* ⚠ WHY SHE NEVER SAID "YOU HAVE ARRIVED".
       GTA takes the waypoint away BY ITSELF the moment you reach it, and it
       does so from further out than the 35 m this used to wait for. So the
       route did not shrink past the threshold and then announce — it simply
       stopped existing, one tick before, and this branch wiped the state and
       went quiet. The trip ended in silence every single time.
       A route that disappears while we were nearly on top of it HAS arrived;
       that is the only thing it can mean. */
    if (NV.active && !NV.arrived && NV.lastDist < NAV_GONE_M
        && Date.now() - NV.lastAt < ARRIVE_FRESH) navSayArrived(NV.label);
    NV.active = false; NV.dir = 'straight';
    NV.said500 = NV.said200 = NV.arrived = false; NV.label = null;
    NV.junKey = null; NV.warned = false; NV.fired = false; NV.lastJ = 99999;
    NV.lastDist = 99999; NV.lastAt = 0;
    NV.spokeAt = 0; NV.side = null; NV.pendDir = null; NV.pendN = 0; NV.dirOk = null;
    return;
  }
  if (NV.label !== r.label) {         // new destination → fresh announcements
    NV.label = r.label;
    NV.said500 = NV.said200 = NV.arrived = false;
    NV.junKey = null; NV.warned = false; NV.fired = false; NV.lastJ = 99999;
    NV.spokeAt = 0; NV.side = null; NV.pendDir = null; NV.pendN = 0; NV.dirOk = null;
  }
  NV.lastDist = (r.air != null ? r.air : r.dist);
  NV.lastAt = Date.now();
  if (!NV.active) {
    NV.active = true; NV.dir = 'straight';
    if (S.voice) {
      navPrewarm();
      /* the destination is known NOW and will not be needed for twenty
         minutes, so have it synthesised while there is all the time in the
         world for it. Arriving is not the moment to start waiting on a
         round trip — which is exactly what it used to do. */
      const d = destPhrase(r.label);
      if (d !== 'your destination') post('navSay', { text: 'You have arrived at ' + d + '.' });
    }
    navSay('Starting route to ' + destPhrase(r.label) + '.', 'start');
    return;
  }
  if (NV.arrived) return;
  // arrival is about actually BEING there, so it uses the straight line — the
  // road distance can wobble once you are off the road network
  if (NV.lastDist < NAV_ARRIVE_M) {
    NV.arrived = true;
    navSayArrived(r.label);
    return;
  }
  /* ── junction prompts ────────────────────────────────────────────
     ⚠ THE THRESHOLDS ARE TIME, NOT DISTANCE. They used to be fixed:
     warn between 60 and 300 m, speak the turn under 45 m. Forty-five
     metres is eight seconds at 20 km/h — nagging — and ONE POINT THREE
     SECONDS at 120, which is after you needed it. The same numbers
     cannot be right at both ends, so they are derived from how fast the
     car is actually going: the turn lands ~4.5 s out and the warning
     ~13 s out, clamped so it stays sane when stopped or flying.

     A junction is NEW when its direction or its street changes, or when
     the distance jumps back up because the last one went by — tracking
     only the distance made a slow crawl toward one junction look like a
     fresh one every time the GPS jittered. */
  const jd = (r.jdist != null && r.jdist >= 0) ? r.jdist : null;

  /* ── debounce the reported direction ────────────────────────────
     A direction has to come back on NV_HOLD consecutive ticks before
     anything is said about it. The one exception is the FIRST reading
     of a route — there is nothing to compare it against and waiting
     500ms to believe it would swallow a junction that is already on
     top of you. */
  const raw = (jd != null && TURN_WORD[r.dir]) ? r.dir : null;
  if (raw !== NV.pendDir) { NV.pendDir = raw; NV.pendN = 1; } else { NV.pendN++; }
  if (raw == null) NV.dirOk = null;
  else if (NV.pendN >= NV_HOLD || NV.dirOk == null) NV.dirOk = raw;

  const dir = NV.dirOk;
  const word = dir != null ? TURN_WORD[dir] : null;
  if (jd != null && word) {
    /* ⚠ KEYED ON THE SIDE, NOT ON THE ENUM. 4 (turn right) and 7 (keep
       right) are the same junction seen twice by a GPS that cannot make
       its mind up, and both speak the same clip — keying on the raw
       value made each flip a new junction to announce. The street name
       is normalised for the same reason: it blinks between the name and
       '' as the sample point crosses the junction. */
    const side = DIR_SIDE[dir] || 'S';
    const key = side + '|' + String(r.next || '').trim().toLowerCase();
    if (key !== NV.junKey || jd > NV.lastJ + 60) {
      NV.junKey = key;
      NV.warned = false;
      NV.fired = false;
    }
    NV.lastJ = jd;

    const mps = Math.max(4.2, ((S.t && S.t.speed) || r.speed || 0) / 3.6);
    const execAt = clamp(mps * 4.5, 18, 85);
    const warnAt = clamp(mps * 13, 95, 520);
    const onto = r.next ? (' onto ' + r.next) : '';
    const now = Date.now();
    const since = now - NV.spokeAt;
    /* ⚠ TWO FLOORS, NOT ONE, AND THE DIFFERENCE MATTERS.
       The advance warning is the chatty half — it is what repeats when
       the GPS dithers, and losing one costs nothing, so it waits the
       full NV_GAP. The instruction AT the junction is the one you steer
       on: two real turns can genuinely be four seconds apart (a left
       then an immediate right), and swallowing the second because the
       first was recent would be a worse bug than the one being fixed.
       It gets a floor just long enough not to talk over itself. */
    const quiet = since >= NV_GAP;
    const quietExec = since >= NV_EXEC_GAP;

    if (!NV.fired && jd <= execAt && quietExec) {
      NV.fired = true;
      NV.warned = true;
      NV.spokeAt = now;
      NV.side = side;
      /* urgent: the shipped clip goes out this instant, no round trip */
      navSay(word.charAt(0).toUpperCase() + word.slice(1) + '.', TURN_CLIP[dir], true);
      return;
    }
    /* ⚠ AND THE WARNING IS SUPPRESSED WHEN THE TURN ITSELF IS IMMINENT.
       Without this, a junction first seen from inside warnAt gets "in
       200 metres, turn right" and then, a second and a half later,
       "turn right" — the same word twice for one manoeuvre, which is
       exactly what it sounded like. */
    if (!NV.warned && jd <= warnAt && jd > execAt * 1.35 && quiet) {
      NV.warned = true;
      NV.spokeAt = now;
      NV.side = side;
      navSay('In ' + fmtSpokenDist(jd) + ', ' + word + onto + '.', TURN_CLIP[dir], false);
      return;
    }
  }
  /* the destination callouts. They are one-shot, but they can still land on
     top of a turn prompt — so if one is talking, the flag is NOT set and
     this simply tries again on the next tick a beat later. */
  if (S.callouts && Date.now() - NV.spokeAt >= 2600) {
    if (r.dist < 230 && !NV.said200) {
      NV.said200 = true; NV.said500 = true; NV.spokeAt = Date.now();
      navSay('In ' + fmtSpokenDist(200) + ', you will arrive at your destination.', 'd200');
      return;
    }
    if (r.dist < 560 && !NV.said500) {
      NV.said500 = true; NV.spokeAt = Date.now();
      navSay('In ' + fmtSpokenDist(500) + ', you will arrive at your destination.', 'd500');
      return;
    }
  }
  if (r.dir != null && r.jdist != null && r.jdist >= 0) return;
  // fallback: bearing-based prompts when the game GPS gives no junction data
  const b = r.bear || 0, a = Math.abs(b);
  const bdir = a <= 32 ? 'straight' : a >= 140 ? 'uturn' : (b < 0 ? 'left' : 'right');
  const nowMs = Date.now();
  /* the same floor as the junction prompts. This branch is a compass, not
     a route — left it unguarded and a car weaving down a curved road
     produced a running commentary. */
  if (bdir !== NV.dir && nowMs - NV.lastTurnAt > 5000 && nowMs - NV.spokeAt >= NV_GAP) {
    NV.dir = bdir; NV.lastTurnAt = nowMs; NV.spokeAt = nowMs;
    const txt = bdir === 'straight' ? 'Keep straight ahead'
              : bdir === 'uturn' ? 'Make a U-turn'
              : bdir === 'left' ? 'Turn left' : 'Turn right';
    navSay(txt + '.', bdir === 'straight' ? 'straight' : bdir);
  }
}

/* ── real GTA moving map (gtamap.xyz styleAtlas tiles) ───────
   World → tile pixels: px = (0.02072·X + 117.3)·2^z ; py = (−0.0205·Y + 172.8)·2^z
   North-up map centred on the car; the player arrow rotates with heading. */
const TILE_URL = (z, x, y) => `https://www.gtamap.xyz/mapStyles/styleAtlas/${z}/${x}/${y}.jpg`;
function tmProj(x, y, z) { const k = Math.pow(2, z); return [(0.02072 * x + 117.3) * k, (-0.0205 * y + 172.8) * k]; }
function tmInit(root, world, svg, pin, me) {
  return {
    root: $(root), world: $(world), svg: $(svg), pin: $(pin), me: $(me),
    tiles: new Map(), z: -1,
    ppm: 0,                 // pixels per metre, the one number that IS the zoom
    free: false,            // dragged off the car?
    cx: 0, cy: 0,           // …and to where, in world metres
    ccx: 0, ccy: 0,         // where it is centred RIGHT NOW, free or not
    drag: null, touched: 0,
  };
}
let TMH = null, TMN = null;

/* ── the zoom, as one continuous number ────────────────────────────
   Four fixed steps could not do the things a map is supposed to do —
   a scroll notch, a drag, a pinch. So everything now runs off ONE
   quantity: how many screen pixels a metre of Los Santos is worth.
   The tile pyramid level and the CSS scale are both DERIVED from it,
   which is what makes the zoom continuous while the tiles stay the
   sharpest set that still covers the view.

   ⚠ The projection is not square: x is 0.02072 px/m per tile unit and
   y is 0.0205. `ppm` is the x one; anything converting screen y back
   to metres has to use the ratio, which is what TM_YK is for. */
const TM_MIN_PPM = 0.075, TM_MAX_PPM = 2.20;
/* ⚠ z 3…5 only. Those are the pyramid levels the tile host actually
   serves; asking for z 2 gets a screenful of 404s, which reads on screen
   as the map having gone out rather than as a zoom limit. */
const TM_TILE_MIN = 3, TM_TILE_MAX = 5;
const TM_YK = 0.0205 / 0.02072;
function tmLevel(ppm) {
  let z = TM_TILE_MAX;
  while (z > TM_TILE_MIN && 0.02072 * Math.pow(2, z) > ppm * 1.6) z--;
  return { z: z, s: ppm / (0.02072 * Math.pow(2, z)) };
}
/* the four old steps, expressed in the new currency */
const NAV_PPM = [1.13, 0.66, 0.33, 0.17];
const HOME_PPM = 0.76;
/* the live zoom of one map, with the state value as the fallback for the
   first interaction — m.ppm is only real once a frame has been drawn */
function tmPpm(m) { return m.ppm || (m === TMN ? S.navPpm : S.homePpm); }

/* map-local pixel coordinates of a pointer event, undoing the unit's own
   CSS scale transform (fitUnit) on the way */
function tmPoint(m, e) {
  const rect = m.root.getBoundingClientRect();
  const us = rect.width / m.root.clientWidth || 1;
  return [(e.clientX - rect.left) / us, (e.clientY - rect.top) / us, us];
}
function tmToWorld(m, lx, ly) {
  const L = m.last;
  if (!L) return null;
  const k = Math.pow(2, L.z);
  const wpx = L.px + (lx - L.W / 2) / L.s;
  const wpy = L.py + (ly - L.H / 2) / L.s;
  return { x: (wpx / k - 117.3) / 0.02072, y: (172.8 - wpy / k) / 0.0205 };
}

function tmUpdate(m, ppm, wx, wy, heading, route) {
  if (!m || !m.root) return;
  const W = m.root.clientWidth, H = m.root.clientHeight;
  if (!W) return;
  ppm = clamp(ppm, TM_MIN_PPM, TM_MAX_PPM);
  const lv = tmLevel(ppm);
  const z = lv.z, s = lv.s;
  m.ppm = ppm;              // the CLAMPED one — the drag maths reads this back
  if (m.z !== z) {
    m.tiles.forEach(img => img.remove());
    m.tiles.clear();
    m.win = null;          // the tile window is meaningless at a new zoom
    m.z = z;
    const size = 256 * Math.pow(2, z);
    m.world.style.width = size + 'px';
    m.world.style.height = size + 'px';
    m.svg.setAttribute('viewBox', `0 0 ${size} ${size}`);
    m.svg.setAttribute('width', size);
    m.svg.setAttribute('height', size);
  }
  /* Free look: the map stays where it was dragged to and the CAR moves off
     the middle, rather than the world sliding out from under the finger. */
  const ccx = m.free ? m.cx : wx, ccy = m.free ? m.cy : wy;
  m.ccx = ccx; m.ccy = ccy;
  const [px, py] = tmProj(ccx, ccy, z);
  const [mx, my] = tmProj(wx, wy, z);
  m.last = { px, py, s, z, W, H, ppm: ppm };
  m.world.style.transform =
    `translate(${(W / 2).toFixed(1)}px,${(H / 2).toFixed(1)}px) scale(${s}) translate(${(-px).toFixed(1)}px,${(-py).toFixed(1)}px)`;
  m.me.style.transform = `translate(-50%,-50%) translate(${((mx - px) * s).toFixed(1)}px,${((my - py) * s).toFixed(1)}px) rotate(${-(heading || 0)}deg)`;

  /* ── tiles ────────────────────────────────────────────────────
     This runs four times a second per map. Walking the visible grid
     every time is a double loop and a Set allocation for a result
     that only changes when you cross a tile boundary — roughly once
     every few seconds at speed. So it is skipped unless the tile
     window actually moved, or the zoom did. */
  const hw = W / (2 * s), hh = H / (2 * s);
  const x0 = Math.max(0, Math.floor((px - hw) / 256) - 1), x1 = Math.floor((px + hw) / 256) + 1;
  const y0 = Math.max(0, Math.floor((py - hh) / 256) - 1), y1 = Math.floor((py + hh) / 256) + 1;
  const win = z + ':' + x0 + ',' + x1 + ',' + y0 + ',' + y1;
  if (m.win !== win) {
    m.win = win;
    const need = new Set();
    for (let tx = x0; tx <= x1; tx++) {
      for (let ty = y0; ty <= y1; ty++) {
        const key = tx + '_' + ty;
        need.add(key);
        if (!m.tiles.has(key)) {
          const img = document.createElement('img');
          /* async decode keeps a burst of new tiles off the paint path,
             which is what caused the stutter when crossing a tile row */
          img.decoding = 'async';
          img.loading = 'eager';
          img.src = TILE_URL(z, tx, ty);
          img.style.left = (tx * 256) + 'px';
          img.style.top = (ty * 256) + 'px';
          img.onerror = () => { img.style.display = 'none'; };
          m.world.insertBefore(img, m.svg);
          m.tiles.set(key, img);
        }
      }
    }
    /* evict as soon as there is a screenful of spare, not at 110 —
       every retained tile is a decoded bitmap sitting in memory */
    if (m.tiles.size > need.size + 40) {
      m.tiles.forEach((img, key) => { if (!need.has(key)) { img.remove(); m.tiles.delete(key); } });
    }
  }

  /* children are [line, dashes, chevrons] in both maps — same markup order */
  const p1 = m.svg.children[0], p2 = m.svg.children[1], p3 = m.svg.children[2];
  if (route && route.active && route.dest) {
    const pts = (route.poly && route.poly.length > 1) ? route.poly : [{ x: wx, y: wy }, route.dest];
    /* ⚠ CLEAN FIRST, THEN DRAW ROUNDED. The raw points come off a road-node
       walk, so they carry duplicates and one-vertex hairpins; drawn as
       straight `L` segments at `stroke-width: 9` those are the ragged
       spikes and hard mitres the route used to have. See tmClean/tmPath. */
    const proj = tmClean(pts.map(p => tmProj(p.x, p.y, z)), s);
    const d = tmPath(proj, s);
    p1.setAttribute('d', d);
    p2.setAttribute('d', d);
    if (p3) p3.setAttribute('d', tmArrows(proj, s));
    const [dx, dy] = tmProj(route.dest.x, route.dest.y, z);
    m.pin.classList.add('on');
    m.pin.style.left = dx + 'px';
    m.pin.style.top = dy + 'px';
    m.pin.style.transform = `translate(-50%,-50%) scale(${(1 / s).toFixed(2)})`;
  } else {
    p1.setAttribute('d', '');
    p2.setAttribute('d', '');
    if (p3) p3.setAttribute('d', '');
    m.pin.classList.remove('on');
  }
}

/* ═══ DRAWING THE ROUTE AS A ROUTE ════════════════════════════════
   The polyline arrives as points on real road nodes, and two things
   about it are hostile to being drawn at stroke-width 9:

     · CONSECUTIVE DUPLICATES and near-duplicates. A zero-length segment
       has no direction, so the join at it is undefined and the round
       linejoin paints a blob.
     · ONE-VERTEX HAIRPINS. The road graph snaps a probe to whichever
       node is nearest, and on a dual carriageway that is regularly the
       one on the OTHER side — so the line darts across the central
       reservation and straight back over a 20 m leg. On screen that is
       a spike sticking out of the road, and it was most of what made
       the drawn route look wrong.

   Then the corners: mitred `L` joins at every vertex give the line the
   look of a wire bent with pliers. Roads have turning radii, so the
   corners get one — the vertex is cut back along both legs and a
   quadratic through the original point rounds it off.

   Both radii are in SCREEN pixels divided by the world scale, so the
   line looks identical at every zoom rather than growing a metre-wide
   corner when you zoom out. */
const TM_CORNER = 15;          // screen px of corner radius
function tmClean(proj, s) {
  if (!proj || proj.length < 3) return proj || [];
  const minLen = 1.5 / s;      // below this it is the same point twice
  /* ⚠ CAPPED IN WORLD METRES. 26 screen px is a snap artefact at street
     zoom, but at the widest zoom 26 px is 150 m of road — and a real
     hairpin (the U-turn the route starts with, a switchback in the hills)
     over a leg that short was being deleted from the line. A snap artefact
     is a few metres long whatever the zoom. */
  const spikeLen = Math.min(26 / s, 12);
  const out = [proj[0]];
  for (let i = 1; i < proj.length - 1; i++) {
    const a = out[out.length - 1], b = proj[i], c = proj[i + 1];
    const abx = b[0] - a[0], aby = b[1] - a[1];
    const bcx = c[0] - b[0], bcy = c[1] - b[1];
    const ab = Math.sqrt(abx * abx + aby * aby);
    const bc = Math.sqrt(bcx * bcx + bcy * bcy);
    if (ab < minLen) continue;
    if (bc > 0 && bc < spikeLen) {
      /* cos of the turn: -1 is straight back the way we came */
      const cos = (abx * bcx + aby * bcy) / (ab * bc);
      if (cos < -0.86) continue;             // sharper than ~150°, over a short leg
    }
    out.push(b);
  }
  out.push(proj[proj.length - 1]);
  return out;
}
function tmPath(p, s) {
  if (!p || !p.length) return '';
  const xy = q => q[0].toFixed(1) + ' ' + q[1].toFixed(1);
  if (p.length < 3) return p.map((q, i) => (i ? 'L' : 'M') + xy(q)).join('');
  const r0 = TM_CORNER / s;
  let d = 'M' + xy(p[0]);
  for (let i = 1; i < p.length - 1; i++) {
    const a = p[i - 1], b = p[i], c = p[i + 1];
    const v1x = a[0] - b[0], v1y = a[1] - b[1];
    const v2x = c[0] - b[0], v2y = c[1] - b[1];
    const l1 = Math.sqrt(v1x * v1x + v1y * v1y) || 1;
    const l2 = Math.sqrt(v2x * v2x + v2y * v2y) || 1;
    /* never eat more than half a leg — two corners sharing one short
       segment would otherwise overlap and the line would fold back */
    const r = Math.min(r0, l1 * 0.5, l2 * 0.5);
    d += 'L' + (b[0] + v1x / l1 * r).toFixed(1) + ' ' + (b[1] + v1y / l1 * r).toFixed(1) +
         'Q' + xy(b) + ' ' +
         (b[0] + v2x / l2 * r).toFixed(1) + ' ' + (b[1] + v2y / l2 * r).toFixed(1);
  }
  return d + 'L' + xy(p[p.length - 1]);
}

/* ── direction chevrons along the route ───────────────────────────
   A line tells you the way; it does not tell you which END of it you
   are heading for. These do — little arrows laid along the polyline,
   pointing the way you drive.

   Walked by arc length rather than dropped on vertices: the road
   points come back unevenly spaced, so a marker per vertex would
   clump on the bends and vanish on the straights. `carry` is the
   leftover distance from the previous segment, which is what keeps
   the spacing even ACROSS a corner instead of restarting at it.

   Sizes are divided by the map scale so the arrows stay the same
   size on the glass at every zoom level. */
function tmArrows(proj, s) {
  if (!proj || proj.length < 2) return '';
  const step = 52 / s;                 // ~52 screen px apart
  /* ⚠ THE CHEVRON HAS TO FIT INSIDE THE LINE. It is drawn ±size·0.78 across
     the route, so at 7.5 it spanned 11.7 units on an 8-unit ribbon and the
     barbs hung over both edges onto the road. At 5 it spans 7.8 and sits
     inside the line with a hair of blue showing either side, which is what
     makes it read as part of the route rather than as litter on top of it. */
  const size = 5 / s;
  let d = '', carry = step * 0.55, n = 0;
  for (let i = 1; i < proj.length && n < 400; i++) {
    const x0 = proj[i - 1][0], y0 = proj[i - 1][1];
    const dx = proj[i][0] - x0, dy = proj[i][1] - y0;
    const len = Math.sqrt(dx * dx + dy * dy);
    if (len < 0.001) continue;
    const ux = dx / len, uy = dy / len;
    const px = -uy, py = ux;           // perpendicular, for the barbs
    let t = carry;
    while (t <= len && n < 400) {
      const cx = x0 + ux * t, cy = y0 + uy * t;
      const tipX = cx + ux * size, tipY = cy + uy * size;
      const bx = cx - ux * size * .7, by = cy - uy * size * .7;
      d += 'M' + (bx + px * size * .78).toFixed(1) + ' ' + (by + py * size * .78).toFixed(1) +
           'L' + tipX.toFixed(1) + ' ' + tipY.toFixed(1) +
           'L' + (bx - px * size * .78).toFixed(1) + ' ' + (by - py * size * .78).toFixed(1) + 'Z';
      t += step;
      n++;
    }
    carry = t - len;                    // spacing continues into the next segment
  }
  return d;
}

/* ═══ MAKING THE MAP A MAP ════════════════════════════════════════
   Scroll to zoom about the cursor, drag to look around, click to act on
   the place you clicked, and a Recentre button to hand it back to the
   car. It was a picture of a map before this: it moved, and that was
   the whole of what it did.

   Two details that are not optional:
     · .tm-world carries a .3s ease so the four-times-a-second telemetry
       tick glides instead of stepping. Under a finger that same ease is
       a third of a second of lag, so dragging switches it off and puts
       it back when the hand comes off.
     · a drag ENDS in a pointerup, and so does a click. Anything that
       moved more than a few pixels is a drag and must not also drop a
       pin where the finger happened to stop. */
const TM_DRAG_SLOP = 5;
function tmNow(m, on) {
  m.world.classList.toggle('tm-now', on);
  m.me.classList.toggle('tm-now', on);
}
function tmSettle(m) {
  clearTimeout(m.settleT);
  m.settleT = setTimeout(() => tmNow(m, false), 320);
}
/* put `world` back under the pixel it was under, at the new zoom */
function tmAnchor(m, world, lx, ly, ppm) {
  if (!world || !m.last) return;
  m.cx = world.x - (lx - m.last.W / 2) / ppm;
  m.cy = world.y + (ly - m.last.H / 2) / (ppm * TM_YK);
  m.free = true;
}
function tmRecentre(m) {
  m.free = false;
  m.touched = 0;
  tmPaint(m);
}
/* the map has been dragged off the car — offer it back, and while the car
   is actually moving take it back after a while, because nobody wants to
   go hunting for a button at 90 km/h */
function tmChrome(m, btn) {
  const b = $(btn);
  if (b) b.classList.toggle('on', !!m.free);
}
function tmDrift(m) {
  if (!m.free || !m.touched) return;
  const kmh = (S.t && S.t.speed) || 0;
  if (kmh > 5 && Date.now() - m.touched > 12000) m.free = false;
}
/* repaint one map right now, off the back of an interaction rather than
   waiting up to 250ms for the next telemetry tick */
function tmPaint(m) {
  const t = S.t;
  if (!t || !t.pos) return;
  /* ⚠ routeShown, not t.route. The arrival card keeps the line and the pin
     up for its few seconds; painting from the raw route instead would blank
     both the moment the map is touched, which is precisely the blink this
     was written to remove. */
  const r = routeShown(t.route);
  if (m === TMN) {
    tmUpdate(TMN, S.navPpm, t.pos.x, t.pos.y, t.heading, r);
    setNavPin(S.pin ? S.pin.x : null, S.pin ? S.pin.y : null);
    tmChrome(TMN, 'navRecentre');
  } else {
    tmUpdate(TMH, S.homePpm, t.pos.x, t.pos.y, t.heading, r);
    tmChrome(TMH, 'homeRecentre');
  }
}
function tmZoomTo(m, ppm, lx, ly) {
  /* While the map is still locked to the car, zoom about the CAR — that is
     what you want at the wheel, and anchoring on the cursor would quietly
     unlock the map every time you touched the wheel. Once it has been
     dragged away, the cursor is the right anchor and this follows it. */
  const before = (m.free && lx != null) ? tmToWorld(m, lx, ly) : null;
  const next = clamp(ppm, TM_MIN_PPM, TM_MAX_PPM);
  if (m === TMN) { S.navPpm = next; S.navZoomPin = Date.now(); } else S.homePpm = next;
  m.ppm = next;
  if (before) tmAnchor(m, before, lx, ly, next);
  m.touched = Date.now();
  tmPaint(m);
}
/* wire one map for wheel / drag / click. `onTap` gets the world point of a
   press that did NOT turn into a drag. */
function tmInteract(m, onTap) {
  const el = m.root;
  el.addEventListener('wheel', e => {
    e.preventDefault();
    /* one gesture at a time: a scroll mid-drag would re-anchor the map and
       then have the drag convert the rest of its pixels at the old scale */
    if (m.drag) return;
    const [lx, ly] = tmPoint(m, e);
    tmNow(m, true);
    /* per-pixel rather than per-notch: a mouse wheel sends ±100 and a
       trackpad sends single digits, and both should feel the same */
    tmZoomTo(m, tmPpm(m) * Math.pow(1.0022, -clamp(e.deltaY, -240, 240)), lx, ly);
    tmSettle(m);
  }, { passive: false });

  el.addEventListener('pointerdown', e => {
    if (e.button != null && e.button !== 0) return;
    if (!m.last) return;              // nothing drawn yet: nothing to drag
    /* the zoom is captured WITH the origin: a drag that spans an auto-zoom
       change must not convert its pixels at one scale and its origin at
       another, or the world jumps out from under the finger */
    m.drag = { id: e.pointerId, x: e.clientX, y: e.clientY, moved: 0,
               cx: m.ccx, cy: m.ccy, ppm: tmPpm(m) };
    m.touched = Date.now();
    try { el.setPointerCapture(e.pointerId); } catch (err) { }
  });
  el.addEventListener('pointermove', e => {
    const d = m.drag;
    if (!d || e.pointerId !== d.id) return;
    const dx = e.clientX - d.x, dy = e.clientY - d.y;
    d.moved = Math.max(d.moved, Math.abs(dx) + Math.abs(dy));
    if (d.moved < TM_DRAG_SLOP) return;
    const us = (m.root.getBoundingClientRect().width / m.root.clientWidth) || 1;
    const ppm = d.ppm;
    m.free = true;
    m.cx = d.cx - (dx / us) / ppm;
    m.cy = d.cy + (dy / us) / (ppm * TM_YK);
    m.touched = Date.now();
    el.classList.add('tm-grab');
    tmNow(m, true);
    tmPaint(m);
  });
  const release = (e, cancelled) => {
    const d = m.drag;
    if (!d || (e.pointerId != null && e.pointerId !== d.id)) return;
    m.drag = null;
    el.classList.remove('tm-grab');
    tmSettle(m);
    try { el.releasePointerCapture(e.pointerId); } catch (err) { }
    /* a CANCELLED press is not a tap. The OS stealing the pointer, or the
       window losing focus, would otherwise drop a pin wherever the cursor
       happened to be standing. */
    if (!cancelled && d.moved < TM_DRAG_SLOP && onTap) {
      const [lx, ly] = tmPoint(m, e);
      const w = tmToWorld(m, lx, ly);
      if (w) onTap(w, lx, ly);
    }
  };
  el.addEventListener('pointerup', e => release(e, false));
  el.addEventListener('pointercancel', e => release(e, true));
  el.addEventListener('contextmenu', e => e.preventDefault());
}

/* real directions from the game GPS (GenerateDirectionsToCoord enum) */
/* ⚠ A FUNCTION, NOT A TABLE. A const object literal is built once, when
   the script is parsed — long before the driver's language is known and
   never again after they change it, so a table here would print English
   turns for the whole session. Looked up per call instead. */
const DIRTXT = new Proxy({}, {
  /* ⚠ THE typeof GUARD IS NOT DEFENSIVE PADDING. A proxy is asked for
     SYMBOL keys by things you never wrote — Symbol.toPrimitive when the
     object is coerced to a string, Symbol.iterator when something tries
     to spread it, Symbol.toStringTag from console.log. And `symbol >= 1`
     does not return false, it THROWS a TypeError. Without this line the
     whole turn card dies the first time anything logs or stringifies
     this object, which is exactly the sort of crash that only shows up
     in somebody else's F8 console. */
  get: (_, k) => (typeof k === 'string' && +k >= 1 && +k <= 8) ? L('turn.' + k) : undefined,
  has: (_, k) => typeof k === 'string' && +k >= 1 && +k <= 8,
});
const DIRROT = { 1: 180, 2: 0, 3: -90, 4: 90, 5: 0, 6: -35, 7: 35, 8: 180 };
function fmtDist(mt) { return mt > 1500 ? (mt / 1000).toFixed(1) + ' km' : Math.round(mt) + ' m'; }

/* ═══ THE DRIVE HUD ═══════════════════════════════════════════════
   What stays on screen once the tablet is shut. Two things, because
   two things are worth a glance at speed: the next turn, and what is
   playing. Everything else is a reason to stop and open the unit.

   It is fed by the same route data the app uses, on the slim `nav`
   tick the client keeps sending while the unit is closed — so there
   is no second source of truth to drift out of step. */
/* ⚠ THE '#' IS NOT DECORATION — IT IS THE WHOLE REFERENCE, and its absence
   is why NO TURN ARROW EVER APPEARED ANYWHERE.

   Every consumer of this table does the same thing:
       node.setAttribute('href', DIRICON[r.dir])
   on a <use>. A <use href> is a URL, and a fragment reference needs the hash:
   `#i-turn-left` points at the symbol, `i-turn-left` points at a FILE called
   i-turn-left next to index.html, which does not exist. CEF resolves it,
   fails, and draws nothing — silently, because a broken <use> is not an
   error, it is an empty box.

   So the island, the drive HUD, the home map card and the Navigation turn
   card all fell back to blank the instant the game GPS reported a real
   direction, and only the hardcoded '#i-turn-straight' fallback (which DOES
   carry its hash) ever rendered. Four screens, one missing character.

   Keep the hash in the values. Every read site concatenates nothing. */
const DIRICON = {
  1: '#i-turn-u', 2: '#i-turn-straight', 3: '#i-turn-left', 4: '#i-turn-right',
  5: '#i-turn-straight', 6: '#i-turn-sleft', 7: '#i-turn-sright', 8: '#i-turn-u',
};
const HUD = { route: null, fuel: 1, seen: 0, arrivedAt: 0, doneKey: 0 };
const HUD_LINGER = 6000;      // ms the "Arrived" card stays before it clears

/* ── arrival, after the waypoint has already gone ─────────────────
   GTA deletes the waypoint BY ITSELF the instant you reach it, and from
   further out than any threshold worth waiting for. So `route.active`
   went false one tick before anything on screen could say "Arrived":
   the card did not finish, it simply vanished mid-trip, and that was
   the whole ending of every journey.

   This latches the last route for a few seconds when it ended with the
   destination right under the car. The distance it went out at is the
   test — a route cancelled from the other side of the map is a cancel,
   not an arrival, and must not claim to be one. */
const ARRIVE = { was: null, dist: 99999, card: null, at: 0, seenAt: 0 };
/* ⚠ and it has to be RECENT. The closed-tablet tick only runs while the
   driver is in a vehicle, so parking and walking the last stretch stops the
   route updates dead with the latch still armed. Getting into a car twenty
   minutes later then delivers one inactive tick and the unit cheerfully
   announces an arrival that happened before lunch. */
const ARRIVE_FRESH = 4000;
function navFeed(r) {
  if (r && r.active) {
    ARRIVE.was = r;
    ARRIVE.dist = (r.air != null ? r.air : r.dist);
    ARRIVE.seenAt = Date.now();
    ARRIVE.card = null;
    return;
  }
  if (ARRIVE.was && ARRIVE.dist < NAV_GONE_M && Date.now() - ARRIVE.seenAt < ARRIVE_FRESH) {
    ARRIVE.card = {
      active: true, done: true, air: 0, dist: 0, dir: 0, jdist: -1,
      label: ARRIVE.was.label, eta: ARRIVE.was.eta,
      /* keep the line and the pin for the few seconds the card is up: the
         map going blank under an "Arrived at X" card reads as a glitch */
      dest: ARRIVE.was.dest, poly: ARRIVE.was.poly,
    };
    ARRIVE.at = Date.now();
  }
  ARRIVE.was = null;
}
/* what the screens should draw: the live route, or the arrival still
   inside its few seconds */
function routeShown(r) {
  if (ARRIVE.card && Date.now() - ARRIVE.at >= HUD_LINGER) ARRIVE.card = null;
  if (r && r.active) return r;
  return ARRIVE.card || r;
}

/* distance in the driver's own units — metres or feet, and only
   rounded the way a sign would round it */
function hudDist(m) {
  if (S.units === 'mph') {
    const ft = m * 3.28084;
    if (ft < 1000) return [String(Math.round(ft / 10) * 10), 'ft'];
    return [(ft / 5280).toFixed(1), 'mi'];
  }
  if (m < 1000) return [String(m < 100 ? Math.round(m) : Math.round(m / 10) * 10), 'm'];
  return [(m / 1000).toFixed(1), 'km'];
}

function hudUpdate() {
  const box = $('hud');
  if (!box) return;
  /* ⚠ the now-playing pill left this card. It lives in VERA's island now —
     they share the corner, and two cards both captioning the same track was
     the duplication that came with stacking them. */
  veraPaintNp();
  const r = routeShown(HUD.route);
  const routing = !!(r && r.active);

  /* ── when the card is allowed on screen ──────────────────────────
     ⚠ THE HUD IS A NAVIGATION CARD. It used to show for `routing OR
     playing`, so the moment a trip ended the turn half went away and
     the now-playing pill kept the card pinned in the corner — music
     alone, over the game, for ever. Nothing was navigating and nothing
     would ever take it down.

     It now requires a ROUTE. The music pill is a passenger inside the
     card, not a reason for the card to exist: the island at the top of
     the tablet is where "what is playing" lives when you are not
     driving somewhere.

     And arrival clears it by itself. The waypoint does not always
     disappear when you reach it, so "Arrived" gets its few seconds and
     then the corner goes back to being the game. */
  const arrived = routing && (r.air != null ? r.air : r.dist) < NAV_ARRIVE_M;
  /* ⚠ THE ARRIVAL CARD NEEDS ITS OWN CLOCK. The linger below starts the
     moment you come within 45 m of the destination — which, while you are
     circling for a space, is minutes before the trip actually ends. By the
     time the waypoint dropped and the "Arrived" card existed, its six
     seconds had long since been spent hunting for a kerb, and the card the
     whole thing exists to show never appeared. Ending the trip restarts
     the clock, once, keyed on the arrival itself. */
  if (r && r.done) {
    if (HUD.doneKey !== ARRIVE.at) { HUD.doneKey = ARRIVE.at; HUD.arrivedAt = Date.now(); }
  } else if (arrived) {
    if (!HUD.arrivedAt) HUD.arrivedAt = Date.now();
  } else {
    HUD.arrivedAt = 0;
    HUD.doneKey = 0;
  }
  const spent = HUD.arrivedAt > 0 && (Date.now() - HUD.arrivedAt > HUD_LINGER);

  const ghost = $('ghostOv') && $('ghostOv').classList.contains('on');
  /* ⚠ `!S.assistant` used to be in here because VERA covered the whole
     screen. She is a card in the same stack now, so the turn card stays —
     hiding your next turn the moment you ask a question was never the
     behaviour anyone wanted, it was a workaround for an overlap. */
  /* ⚠ AND NOT ON FOOT. The `nav` tick stops the moment you leave the seat,
     so the last route stayed "active" here and the turn card sat in the
     corner over the pavement. Out of the car, nothing of the unit shows. */
  const want = !S.open && !S.camOverlay && !ghost && routing && !spent && S.inCar !== false;
  box.classList.toggle('on', want);
  if (!want) return;

  /* past this point the card IS showing and there IS a route — the turn
     half is never hidden any more, because a card with no turn in it is
     a card that should not be on screen at all */
  const hasDir = DIRICON[r.dir] != null;
  /* the junction distance is the one that matters on approach; the
     distance to the destination is what is left when there is no
     junction to report */
  const useJ = hasDir && r.dir >= 3 && r.jdist != null && r.jdist >= 0 && r.jdist < 4000;
  const [n, u] = hudDist(arrived ? 0 : (useJ ? r.jdist : r.dist));
  $('hudArrow').setAttribute('href', arrived ? '#i-flag' : (hasDir ? DIRICON[r.dir] : '#i-turn-straight'));
  $('hudDist').textContent = arrived ? '' : n;
  $('hudUnit').textContent = arrived ? L('Arrived') : u;
  $('hudStreet').textContent = arrived
    ? (r.label || L('Destination'))
    : (r.next || r.label || r.street || L('Continue'));

  /* the badge is a warning, not decoration — it earns its place only
     when the tank is actually low */
  const low = HUD.fuel != null && HUD.fuel < 20;
  $('hudBadge').classList.toggle('on', low);
  $('hudBadge').style.color = HUD.fuel < 10 ? '#ff6b6b' : '#ffc46b';
  $('hudBadge').style.borderColor = HUD.fuel < 10 ? '#ff6b6b' : '#ffc46b';

}
/* Two jobs: the music pill in the island changes without a route tick to
   carry it, and the arrival linger needs something to fire the hide even if
   the route data stops changing entirely. */
setInterval(() => { if (!S.open) hudUpdate(); else veraPaintNp(); }, 1000);
function turnText(rel) {
  const a = Math.abs(rel);
  if (a <= 30) return L('Continue straight');
  if (a >= 140) return L('Make a U-turn');
  return rel < 0 ? L('Turn left') : L('Turn right');
}
function renderHome() {
  const t = S.t; if (!t) return;
  const r = routeShown(t.route) || { active: false };
  if (r.done) {
    /* the trip is over — say so for its few seconds instead of snapping
       straight back to "No route" the instant the waypoint disappears */
    $('homeTurn').textContent = L('nav.arrived');
    $('homeStreet').textContent = r.label || L('nav.atDestination');
    $('homeTurnIc').setAttribute('href', '#i-flag');
    $('homeTurnIc').parentNode.style.transform = '';
    $('homeDist').textContent = '';
    $('homeEta').textContent = r.eta || '—';
    $('homeRDist').textContent = '0.0 km';
    $('homeDest').textContent = r.label || L('home.destination');
    $('homeEndRoute').style.display = 'none';
  } else if (r.active) {
    const hasDir = DIRTXT[r.dir] != null;
    const useJ = hasDir && r.dir >= 3 && r.jdist != null && r.jdist >= 0 && r.jdist < 5000;
    $('homeTurn').textContent = hasDir ? DIRTXT[r.dir] : turnText(r.bear || 0);
    $('homeStreet').textContent = r.next ? L('onto {street}', { street: r.next }) : (r.label ? L('towards {place}', { place: r.label }) : L('towards destination'));
    /* a REAL turn arrow, not a compass triangle spun by DIRROT. A rotated
       triangle cannot tell "keep left" from "turn left", and at a junction
       that is the only distinction that matters. */
    $('homeTurnIc').setAttribute('href', hasDir ? DIRICON[r.dir] : '#i-turn-straight');
    $('homeTurnIc').parentNode.style.transform = '';
    $('homeDist').textContent = fmtDist(useJ ? r.jdist : r.dist);
    $('homeEta').textContent = r.eta;
    $('homeRDist').textContent = (r.dist / 1000).toFixed(1) + ' km';
    $('homeDest').textContent = r.label || L('home.destination');
    $('homeEndRoute').style.display = '';
  } else {
    $('homeTurn').textContent = L('home.noRoute');
    $('homeStreet').textContent = L('home.openNav');
    $('homeTurnIc').setAttribute('href', '#i-nav');
    $('homeDist').textContent = '';
    $('homeEta').textContent = '—';
    $('homeRDist').textContent = '—';
    $('homeDest').textContent = L('home.noDestination');
    $('homeEndRoute').style.display = 'none';
  }
  tmDrift(TMH);
  if (t.pos) tmUpdate(TMH, S.homePpm, t.pos.x, t.pos.y, t.heading, r);
  tmChrome(TMH, 'homeRecentre');
  $('homeTemp').textContent = t.temp + '°';
  $('homeCond').textContent = L(t.weather) + ' · ' + (t.district || '—');
  $('homeCabin').textContent = S.climate.driver + '°';
  $('homeCabSub').textContent = L('home.fan', { n: S.climate.fan }) + ' · ' + (S.climate.ac ? L('home.acOn') : L('home.acOff'));
  renderQuickToggles();
  renderNowPlaying();
}

/* ═══ THE QUICK TOGGLES ════════════════════════════════════════════
   ⚠ THIS USED TO REBUILD ITSELF FOUR TIMES A SECOND, AND THAT IS THE
   FLICKER THE DRIVER SEES UNDER THE POINTER.

   renderHome() runs off the telemetry tick — 250ms — and this function
   opened with `wrap.innerHTML = ''`. Every 250ms the four buttons were
   DESTROYED and four new ones created in their place. The consequences
   are not subtle once you know to look for them:

     · the button under the cursor is deleted, so :hover stops matching;
       the replacement is created already-hovered, so its hover
       transition starts again from zero. Four restarts a second is a
       toggle that pulses for as long as you rest on it.
     · every inline style is re-applied to a brand-new node, so with the
       old `transition: all` the colours re-faded on every tick too.
     · a press landing in the gap between destroy and create is a press
       on a node with no onclick yet — the toggle silently does nothing.

   So the row is BUILT ONCE and afterwards only the parts that actually
   changed are written: the label text, the on/off colours, and only
   when they differ from what is already there. No node under the
   pointer is ever replaced, and a tick where nothing changed touches
   the DOM not at all. */
/* ⚠ ONE SYSTEM PALETTE, and nothing else, for STATE. A lit control
   says what it is by its colour — orange is the engine, green is the lock,
   yellow the lights, teal glass, purple the seat — and they are the same
   twelve values everywhere, which is what makes the unit read as a real
   dashboard rather than a web page about one. The brand accent stays for
   the brand; state is never the accent. */
/* ⚠ THERE IS ONE SET PER APPEARANCE, and that is the point: a system
   colour needs a light and a dark version, because the dark twin of a
   colour is not that colour dimmed. SYS is one
   object, mutated by applyTheme(), so every render that reads SYS.x at
   draw time gets the right appearance without knowing about themes. */
const SYS_L = {
  blue: '#0088FF', green: '#34C759', orange: '#FF8D28', yellow: '#FFCC00', red: '#FF383C',
  teal: '#00C3D0', purple: '#CB30E0', indigo: '#6155F5', pink: '#FF2D55', mint: '#00C8B3', cyan: '#00C0E8', gray: '#8E8E93',
};
const SYS_D = {
  blue: '#0091FF', green: '#30D158', orange: '#FF9230', yellow: '#FFD600', red: '#FF4245',
  teal: '#00D2E0', purple: '#DB34F2', indigo: '#6D7CFF', pink: '#FF375F', mint: '#00DAC3', cyan: '#3CD3FE', gray: '#8E8E93',
};
const SYS = Object.assign({}, SYS_D);
/* the accent the driver picked is stored as the LIGHT value; on the dark
   theme its dark twin is what gets painted, the way a phone does it */
const DARK_TWIN_OF = {};
Object.keys(SYS_L).forEach(k => { DARK_TWIN_OF[SYS_L[k]] = SYS_D[k]; });
const QT_ITEMS = [
  { key: 'lock',   icon: 'lock',  color: SYS.green,  act: () => post('lock') },
  { key: 'engine', icon: 'power', color: SYS.orange, act: () => post('engine') },
  { key: 'lights', icon: 'light', color: SYS.yellow, act: () => cycleLights() },
  { key: 'roof',   icon: 'car',   color: SYS.teal,   act: () => post('roof') },
];
function renderQuickToggles() {
  const t = S.t; if (!t) return;
  const wrap = $('quickToggles');
  if (!wrap) return;
  const state = {
    lock:   { label: t.locked ? L('qt.locked') : L('qt.unlocked'), on: !!t.locked },
    engine: { label: t.engine ? L('qt.engineOn') : L('qt.engineOff'), on: !!t.engine },
    lights: { label: L('qt.lights'), on: !!(t.lights || t.high) },
    roof:   { label: L('qt.roof'), on: false },
  };
  /* first call only: create the buttons and hang the handlers on them */
  if (wrap.dataset.built !== '1') {
    wrap.innerHTML = '';
    QT_ITEMS.forEach(it => {
      const b = el('button', 'qt-btn',
        `<svg width="20" height="20"><use href="#i-${it.icon}"/></svg><span></span>`);
      b.dataset.key = it.key;
      b.onclick = it.act;
      wrap.appendChild(b);
    });
    wrap.dataset.built = '1';
  }
  QT_ITEMS.forEach((it, i) => {
    const b = wrap.children[i];
    if (!b) return;
    const s = state[it.key];
    const lbl = b.lastElementChild;
    if (lbl && lbl.textContent !== s.label) lbl.textContent = s.label;
    /* the paint is keyed on the ON state, so an unchanged toggle is not
       written at all — which is what keeps the transition from restarting */
    const want = s.on ? '1' : '0';
    if (b.dataset.on === want) return;
    b.dataset.on = want;
    b.style.background = s.on ? it.color + '22' : '';
    b.style.borderColor = s.on ? it.color + '55' : '';
    b.style.color = s.on ? it.color : '';
  });
}

let lightsMode = 'auto';
function cycleLights() {
  lightsMode = lightsMode === 'off' ? 'auto' : lightsMode === 'auto' ? 'high' : 'off';
  post('lights', { mode: lightsMode });
}

function renderRecents() {
  const wrap = $('homeRecents');
  wrap.innerHTML = '';
  wrap.classList.add('stagger');       // built on open and on Back, never on the tick
  const rows = [];
  const hist = (PHONE.st && PHONE.st.history) || [];
  if (hist[0]) {
    const h = hist[0];
    const nm = displayName(h.p, h.n);
    rows.push({ n: nm, m: (h.d === 'in' ? L('Incoming call') : h.d === 'out' ? (h.ok ? L('Outgoing call') : L('No answer')) : L('Missed call')) + (h.s ? ' · ' + fmtTime(h.s) : ''),
      t: h.t || '', c: contactColor(h.p, nm), go: () => openApp('phone') });
  }
  (S.threads || []).slice().sort((a, b) => (b.at || 0) - (a.at || 0)).slice(0, hist[0] ? 2 : 3).forEach(th => {
    const last = th.m[th.m.length - 1];
    if (!last) return;
    rows.push({ n: threadName(th), m: (last.me ? L('You: {text}', { text: last.b }) : last.b), t: last.t || '', c: contactColor(th.p, th.n),
      go: () => { S.threadKey = th.p; PHONE.compose = false; openApp('messages'); } });
  });
  if (!rows.length) { wrap.appendChild(el('div', 'rec-empty', esc(L('No calls or messages yet')))); return; }
  rows.forEach((r, i) => {
    const b = el('button', 'rec-item',
      `<span class="rec-ava" style="background:${r.c}">${esc(initials(r.n))}</span><span class="rec-mid"><span>${esc(r.n)}</span><span>${esc(r.m)}</span></span><span class="rec-time mono">${esc(r.t)}</span>`);
    b.style.setProperty('--i', i);
    b.onclick = r.go;
    wrap.appendChild(b);
  });
}

/* ─── now playing, the media engine and the Music app ─────────
   All of it lives in html/music.js now, loaded straight after this
   file. What the rest of the unit calls into it for:

     currentTrack()  renderNowPlaying()  renderNowPlayingLite()
     togglePlay()    muAdvance()         muPaint() / renderMusic()
     applyAllVol()   applyMyVolume()     mediaUnlock()   MEDIA.duck
     muLoad()        muOnOpen()          muNui()         soundCheck()
     muCloseMenu()   muCloseDialog()

   Keeping it in here made the music impossible to reason about: the
   transport, three search engines, a URL resolver that could not work
   and the whole screen were interleaved across a thousand lines of
   this file. */

/* the call timer — the only second-by-second job left in here */
setInterval(() => {
  if (S.call && S.call.state === 'active') {
    S.callSec += 1;
    $('callTimer').textContent = fmtTime(S.callSec);
    $('cvSub').textContent = fmtTime(S.callSec);
    if (S.app !== 'phone') renderIsland();
  }
}, 1000);
/* ─── NAV screen ────────────────────────────────────────────── */
function navItem(p, tag) {
  const colors = ['#0088FF', '#ff9230', '#34c759', '#6d7cff'];
  const c = colors[p.i % colors.length];
  const dist = p.d > 1500 ? (p.d / 1000).toFixed(1) + ' km' : p.d + ' m';
  const b = el('button', 'nav-item',
    `<span class="nav-itemic" style="background:${c}22;color:${c}"><svg width="16" height="16"><use href="#i-nav"/></svg></span><span class="nav-mid"><span>${esc(p.n)}</span><span>${esc(p.a)} · ${dist}</span></span><span class="nav-tag">${esc(tag || p.t)}</span>`);
  b.onclick = () => { post('navPlace', { i: p.i }); };
  return b;
}
SCREEN_RENDER.nav = function renderNav() {
  renderNavVoiceBtn();
  const uf = $('navUserFavs');
  uf.innerHTML = '';
  (S.userFavs || []).forEach(f => {
    const dist = f.d > 1500 ? (f.d / 1000).toFixed(1) + ' km' : f.d + ' m';
    const b = el('button', 'nav-item',
      `<span class="nav-itemic brandtile"><svg width="16" height="16"><use href="#i-home"/></svg></span><span class="nav-mid"><span>${esc(f.n)}</span><span>${esc(f.a)} · ${dist}</span></span><button class="fav-x" title="${esc(L('Delete'))}">✕</button>`);
    b.onclick = () => post('navGoXY', { x: f.x, y: f.y, name: f.n });
    b.querySelector('.fav-x').onclick = (e) => {
      e.stopPropagation();
      post('favDel', { i: f.i }).then(list => { S.userFavs = list || []; SCREEN_RENDER.nav(); });
    };
    uf.appendChild(b);
  });
  const favsWrap = $('navFavs');
  favsWrap.innerHTML = '';
  S.favs.forEach(idx => {
    const p = S.places.find(x => x.i === idx);
    if (p) favsWrap.appendChild(navItem(p));
  });
  renderNavList();
  renderNavRoute();
};
function setNavPin(wx, wy) {
  S.pin = wx == null ? null : { x: wx, y: wy };
  $('navPinBar').classList.toggle('on', !!S.pin);
  const pinEl = $('navTempPin');
  if (S.pin && TMN && TMN.last) {
    const L = TMN.last;
    const [px, py] = tmProj(wx, wy, L.z);
    pinEl.style.left = px + 'px';
    pinEl.style.top = py + 'px';
    /* ⚠ counter the world scale, the way the destination pin always has.
       Missed here, and with a continuous zoom the dropped pin is now half
       its size at one end of the range and three times it at the other. */
    pinEl.style.transform =
      `translate(-50%,-50%) rotate(-45deg) scale(${(1 / L.s).toFixed(2)})`;
    pinEl.classList.add('on');
  } else {
    pinEl.classList.remove('on');
  }
}
function renderNavList() {
  const q = ($('navQuery').value || '').trim().toLowerCase();
  const wrap = $('navPlaces');
  wrap.innerHTML = '';
  $('navListLabel').textContent = q ? L('ui.search') : L('nav.nearbyPlaces');
  const list = S.places
    .filter(p => !q || p.n.toLowerCase().includes(q) || p.a.toLowerCase().includes(q) || p.t.toLowerCase().includes(q))
    .sort((a, b) => a.d - b.d);
  list.forEach(p => wrap.appendChild(navItem(p)));
  if (!list.length) wrap.appendChild(el('div', 'ga-empty', esc(L('No places match your search'))));
}
/* ── auto zoom ────────────────────────────────────────────────────
   A map at one fixed scale is wrong nearly all the time: crawling up
   to a junction you want the junction, and at 140 on the freeway you
   want to see the next two exits. So the level follows the SPEED,
   and pulls in when a turn is close.

   Any manual zoom — the buttons or the wheel — pins it for a minute, and
   panning the map off the car suspends it entirely: a map that overrides
   the thing you just did is worse than one that never moves at all. */
const NAV_PIN_MS = 60000;
function navAutoZoom(t, r) {
  /* ⚠ A MAP THAT IS BEING EXPLORED MUST NOT RE-SCALE ITSELF. Once it has
     been dragged off the car the driver is reading it, not driving by it,
     and crossing 55 km/h mid-drag would change the scale under the hand —
     which also moved the world out from under the finger, because the pan
     maths and the drag origin were then working in different units. */
  if (TMN && TMN.free) return S.navPpm;
  if (S.navZoomPin && Date.now() - S.navZoomPin < NAV_PIN_MS) return S.navPpm;
  const near = r && r.active && r.jdist != null && r.jdist >= 0 && r.jdist < 140;
  if (near) return NAV_PPM[0];              // closest level: read the junction
  const kmh = t.speed || 0;
  if (kmh > 95) return NAV_PPM[3];
  if (kmh > 55) return NAV_PPM[2];
  if (kmh > 18) return NAV_PPM[1];
  return NAV_PPM[0];
}

function renderNavRoute() {
  const t = S.t; if (!t) return;
  const r = routeShown(t.route) || { active: false };
  $('navRouteInfo').textContent = !r.active ? L('nav.noActiveRoute')
    : r.done ? L('nav.tripComplete')
    : `${(r.dist / 1000).toFixed(1)} km · ${r.eta} · ${DIRTXT[r.dir] || turnText(r.bear || 0)}`;

  /* the turn card */
  const card = $('navTurnCard');
  if (card) {
    card.classList.toggle('on', !!r.active);
    if (r.active) {
      const arrived = (r.air != null ? r.air : r.dist) < NAV_ARRIVE_M;
      const hasDir = DIRICON[r.dir] != null;
      const useJ = hasDir && r.dir >= 3 && r.jdist != null && r.jdist >= 0 && r.jdist < 4000;
      const [n, u] = hudDist(arrived ? 0 : (useJ ? r.jdist : r.dist));
      $('navTurnIc').setAttribute('href', arrived ? '#i-flag' : (hasDir ? DIRICON[r.dir] : '#i-turn-straight'));
      $('navTurnDist').textContent = arrived ? L('Arrived') : n;
      $('navTurnUnit').textContent = arrived ? '' : u;
      $('navTurnStreet').textContent = arrived
        ? (r.label || L('Destination'))
        : (r.next || r.street || r.label || L('Continue'));
      /* "then …" — the destination line, which is the only thing after
         the current junction the game will actually tell us */
      const then = $('navThen');
      if (!arrived && r.label) {
        then.style.display = '';
        then.innerHTML = '<svg width="15" height="15"><use href="#i-flag"/></svg><span>' +
          esc(r.label) + ' · ' + esc(r.eta || '') + '</span>';
      } else {
        then.style.display = 'none';
      }
    }
  }

  S.navPpm = navAutoZoom(t, r);
  tmDrift(TMN);
  if (t.pos) tmUpdate(TMN, S.navPpm, t.pos.x, t.pos.y, t.heading, r);
  tmChrome(TMN, 'navRecentre');
}

/* ═══ PHONE ═══════════════════════════════════════════════════════
   A real phone. The SERVER owns numbers, contacts, calls and messages
   (server/phone.lua); this is the screen. Calls ring and connect whether
   the tablet is open or shut: with it shut, the card at #callOv (outside
   #app, like VERA) shows the call and the two keybinds answer or decline.

   ⚠ S.call IS THE SERVER'S STATE, MIRRORED. Nothing in here starts a call
   on its own: startCall() asks, phoneCall() is what comes back, and the
   overlay, the island and the corner card are all painted from that one
   object. The old screen had a timer and a fake "connected" label; a
   call the other side never answered still counted up. */
const PHONE = { st: null, nearby: [], tab: 'recents', dial: '', compose: false, loading: false, keys: { answer: 'Y', decline: 'N' } };

/* the driver's own contacts first, the server's fixed ones after */
function allContacts() {
  const mine = ((PHONE.st && PHONE.st.contacts) || []).map(c => ({ n: c.n, p: c.p, c: c.c || '#0088FF', r: N('Contact'), mine: true }));
  const seen = new Set(mine.map(c => c.p));
  const fixed = (S.contacts || []).filter(c => c.p && !seen.has(c.p))
    .map(c => ({ n: c.n, p: c.p, c: c.c || '#0088FF', r: c.r || N('Contact'), job: c.job, fixed: true }));
  return mine.concat(fixed);
}
function contactFor(number) { return number ? (allContacts().find(c => c.p === number) || null) : null; }
function emergencyFor(number) { return ((PHONE.st && PHONE.st.emergency) || []).find(e => e.number === number) || null; }
function contactColor(number, name) {
  const c = contactFor(number);
  if (c) return c.c;
  const e = emergencyFor(number);
  if (e) return e.color;
  const pal = ['#0088FF', '#ff9230', '#ff375f', '#34c759', '#6d7cff', '#ff4245', '#00c0e8', '#00dac3'];
  let h = 0;
  for (const ch of String(number || name || '')) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
  return pal[h % pal.length];
}
function displayName(number, fallback) {
  const c = contactFor(number);
  if (c) return c.n;
  const e = emergencyFor(number);
  if (e) return e.label;
  return fallback || number || L('Unknown');
}
function threadName(th) { return displayName(th.p, th.n); }

function phoneLoad() {
  if (PHONE.loading) return;
  PHONE.loading = true;
  post('phState').then(st => { PHONE.loading = false; if (st) phoneSet(st); });
}
function phoneSet(st) {
  PHONE.st = st;
  if (st.keys) PHONE.keys = st.keys;
  S.threads = st.threads || [];
  const n = $('phMyNum');
  if (n) n.textContent = st.number || '—';
  phoneRepaint();
}
function phoneSync(m) {
  if (!PHONE.st) PHONE.st = { contacts: [], history: [], threads: [], emergency: [] };
  if (m.contacts) PHONE.st.contacts = m.contacts;
  if (m.history) PHONE.st.history = m.history;
  if (m.threads) { PHONE.st.threads = m.threads; S.threads = m.threads; }
  phoneRepaint();
}
function phoneRepaint() {
  if (S.app === 'phone') SCREEN_RENDER.phone();
  if (S.app === 'messages') SCREEN_RENDER.messages();
  if (S.view === 'home') renderRecents();
  if (S.view === 'apps') renderAppsGrid();
  post('phUnread', { n: unreadCount() });
}

/* ── phone sounds: the real ones, synthesised ─────────────────────
   DTMF pairs on the keypad (the two-tone chirp every phone makes), a
   RINGBACK while the other side rings (440 + 480 Hz, two seconds on,
   four off — the sound of "it is ringing over there"), a busy tone when
   the call cannot go through, the end-of-call beeps, and a marimba
   ringtone for an incoming call. All WebAudio: no files, one volume
   (the voice volume), and it works with the tablet shut. */
const DTMF = {
  '1': [697, 1209], '2': [697, 1336], '3': [697, 1477], '4': [770, 1209], '5': [770, 1336], '6': [770, 1477],
  '7': [852, 1209], '8': [852, 1336], '9': [852, 1477], '*': [941, 1209], '0': [941, 1336], '#': [941, 1477],
};
function phVol() { return clamp((S.voiceVol == null ? 80 : S.voiceVol) / 100, 0.05, 1); }
function tone(ac, freqs, at, dur, peak, type, decay) {
  const g = ac.createGain();
  g.connect(ac.destination);
  g.gain.setValueAtTime(0.0001, at);
  g.gain.exponentialRampToValueAtTime(peak, at + 0.012);
  if (decay) g.gain.exponentialRampToValueAtTime(0.0001, at + dur);
  else { g.gain.setValueAtTime(peak, at + dur - 0.02); g.gain.exponentialRampToValueAtTime(0.0001, at + dur); }
  freqs.forEach(f => {
    const o = ac.createOscillator();
    o.type = type || 'sine';
    o.frequency.value = f;
    o.connect(g);
    o.start(at);
    o.stop(at + dur + 0.02);
  });
}
function dtmf(k) {
  const p = DTMF[k], ac = audioCtx();
  if (!p || !ac) return;
  tone(ac, p, ac.currentTime, 0.11, 0.10 * phVol());
}
const RB = { timer: null };
function ringbackStart() {
  if (RB.timer) return;
  const play = () => { const ac = audioCtx(); if (ac) tone(ac, [440, 480], ac.currentTime, 1.9, 0.15 * phVol()); };
  play();
  RB.timer = setInterval(play, 6000);
}
function ringbackStop() { if (RB.timer) { clearInterval(RB.timer); RB.timer = null; } }
function busyTone() {
  const ac = audioCtx(); if (!ac) return;
  for (let i = 0; i < 3; i++) tone(ac, [480, 620], ac.currentTime + i * 0.5, 0.25, 0.13 * phVol());
}
function endTone() {
  const ac = audioCtx(); if (!ac) return;
  for (let i = 0; i < 3; i++) tone(ac, [425], ac.currentTime + i * 0.22, 0.12, 0.11 * phVol());
}
/* the incoming ringtone: a marimba phrase, repeated while it rings */
const RING = { timer: null };
function ringStart() {
  if (RING.timer) return;
  const NOTES = [[0, 659, 830], [0.16, 554, 659], [0.32, 440, 554], [0.56, 659, 830], [0.72, 554, 659], [0.88, 440, 554], [1.12, 493, 659], [1.28, 440, 554]];
  const play = () => {
    const ac = audioCtx();
    if (!ac) return;
    const v = 0.20 * phVol();
    NOTES.forEach(([t, a, b]) => tone(ac, [a, b], ac.currentTime + t, 0.34, v, 'triangle', true));
  };
  play();
  RING.timer = setInterval(play, 2600);
}
function ringStop() { if (RING.timer) { clearInterval(RING.timer); RING.timer = null; } }
function msgChime() {
  if (typeof beepOsc !== 'function') return;
  beepOsc(880, 0.16, 60);
  setTimeout(() => beepOsc(1175, 0.16, 90), 100);
}

/* ── calls ── */
function startCall(target) {
  if (S.call) { say(L('You are already on a call'), 'warning'); return; }
  if (!target || (!target.number && !target.src && !target.query && !target.emergency)) return;
  const name = target.name || target.emergency || target.number || L('Call');
  S.callSec = 0;
  callPaint({ state: 'dialling', name, number: target.number || '', outgoing: true, color: target.color, pending: true });
  post('phCall', { number: target.number, src: target.src, query: target.query, emergency: target.emergency }).then(res => {
    if (!res || !res.ok || res.bridged) {
      if (S.call && (S.call.pending || res && res.bridged)) { S.call = null; callPaint(null); }
      if (res && !res.ok && res.err !== 'busy_self') busyTone();
    }
  });
}
function answerCall() { if (S.call && S.call.state === 'ringing') post('phAnswer'); }
function endCall() { if (!S.call) return; post(S.call.state === 'ringing' && !S.call.outgoing ? 'phDecline' : 'phHangup'); }

/* what the server says the call is */
function phoneCall(m) {
  if (m.keys) PHONE.keys = m.keys;
  const c = m.c;
  if (!c) {
    const was = S.call;
    S.call = null;
    callPaint(null, m.ended, was);
    return;
  }
  if (!S.call || S.call.state !== 'active') S.callSec = 0;
  c.color = c.color || contactColor(c.number, c.name);
  S.call = c;
  callPaint(c);
}

function callPaint(c, ended, was) {
  const ov = $('callOverlay'), cv = $('callOv');
  if (!c) {
    S.call = null;
    ringStop();
    ringbackStop();
    /* what the ear expects: a busy tone when it did not go through, the
       three beeps when a conversation ends */
    if (was && ended) {
      const r = ended.reason || '';
      if (was.state === 'active' || (ended.duration || 0) > 0) endTone();
      else if (was.outgoing && (r === 'missed' || r === 'declined' || r === 'busy' || r === 'elsewhere')) busyTone();
    }
    if (ov) ov.className = 'call-overlay';
    if (cv) cv.className = 'call-ov';
    if (S.callMuted) {
      /* ⚠ lift the duck on the way out, unconditionally. Ending a muted call
         used to leave MEDIA.duck at 0 for the rest of the session. */
      S.callMuted = false;
      MEDIA.duck = 1;
      if (typeof applyAllVol === 'function') applyAllVol();
      $('callMute').classList.remove('on');
      $('callMuteIcon').setAttribute('href', '#i-mic');
    }
    renderIsland();
    return;
  }
  const name = c.name || c.number || L('Call');
  const color = c.color || contactColor(c.number, name);
  const K = PHONE.keys || { answer: 'Y', decline: 'N' };
  const sub = c.state === 'ringing' ? (c.emergency ? L('{service} · incoming call', { service: c.emergency }) : L('Incoming call'))
    : c.state === 'dialling' ? (c.ringing > 1 ? L('Calling · {n} units ringing', { n: c.ringing }) : L('Calling…'))
    : L('Connected');
  if (c.state === 'ringing' && !c.outgoing) ringStart(); else ringStop();
  if (c.state === 'dialling' && !c.pending) ringbackStart(); else ringbackStop();
  /* in the Phone app */
  if (ov) {
    $('callAva').textContent = initials(name);
    $('callAva').style.background = color;
    $('callName').textContent = name;
    $('callRole').textContent = c.number && c.number !== name ? sub + ' · ' + c.number : sub;
    if (c.state !== 'active') $('callTimer').textContent = c.state === 'ringing' ? L('Ringing') : '…';
    else $('callTimer').textContent = fmtTime(S.callSec);
    $('callKeys').textContent = c.state === 'ringing' ? L('{answer} answer · {decline} decline', { answer: K.answer, decline: K.decline }) : L('{key} hang up', { key: K.decline });
    ov.className = 'call-overlay on ' + c.state;
  }
  /* at screen level, for a shut tablet */
  if (cv) {
    $('cvAva').textContent = initials(name);
    $('cvAva').style.background = color;
    $('cvName').textContent = name;
    $('cvSub').textContent = c.state === 'active' ? fmtTime(S.callSec) : sub;
    $('cvKeys').innerHTML = c.state === 'ringing'
      ? L('{answer} answer · {decline} decline', { answer: '<b>' + esc(K.answer) + '</b>', decline: '<b>' + esc(K.decline) + '</b>' })
      : L('{key} hang up', { key: '<b>' + esc(K.decline) + '</b>' });
    $('cvAnswer').hidden = c.state !== 'ringing';
    /* only with the tablet shut AND a seat under the driver */
    cv.className = 'call-ov ' + c.state + ((S.open || S.inCar === false) ? '' : ' on');
  }
  /* with the tablet open, a ringing phone brings the Phone app up */
  if (S.open && c.state === 'ringing' && S.app !== 'phone') openApp('phone');
  renderIsland();
}

/* ── the screen ── */
function renderPhoneTabs() {
  const tabs = [['recents', L('Recents')], ['contacts', L('Contacts')], ['keypad', L('Keypad')]];
  const wrap = $('phoneTabs');
  wrap.innerHTML = '';
  tabs.forEach(([id, label]) => {
    const b = el('button', PHONE.tab === id ? 'on' : '', esc(label));
    b.onclick = () => { PHONE.tab = id; SCREEN_RENDER.phone(); };
    wrap.appendChild(b);
  });
  $('phoneRecents').classList.toggle('on', PHONE.tab === 'recents');
  $('phoneContacts').classList.toggle('on', PHONE.tab === 'contacts');
  $('phoneKeypad').classList.toggle('on', PHONE.tab === 'keypad');
}
function phItem(name, color, sub, right, missed) {
  return el('button', 'ph-item',
    '<span class="ph-ava" style="background:' + color + '">' + esc(initials(name)) + '</span>' +
    '<span class="ph-mid"><span class="n">' + esc(name) + '</span><span class="s' + (missed ? ' missed' : '') + '">' + sub + '</span></span>' +
    (right || ''));
}
SCREEN_RENDER.phone = function renderPhone() {
  renderPhoneTabs();
  const st = PHONE.st || { contacts: [], history: [], emergency: [] };
  $('phMyNum').textContent = st.number || '—';

  /* recents: the server's history */
  const rec = $('phoneRecents');
  rec.innerHTML = '';
  const hist = st.history || [];
  if (!hist.length) rec.appendChild(el('div', 'ph-empty', esc(st.number ? L('No calls yet. Your number is {number}.', { number: st.number }) : L('No calls yet.'))));
  hist.forEach(h => {
    const name = displayName(h.p, h.n);
    const dir = h.d === 'in' ? L('Incoming') : h.d === 'out' ? (h.ok ? L('Outgoing') : L('No answer')) : L('Missed');
    const b = phItem(name, contactColor(h.p, name), esc(dir) + (h.s ? ' · ' + fmtTime(h.s) : '') + (h.p && h.p !== name ? ' · <span class="mono">' + esc(h.p) + '</span>' : ''),
      '<span class="ph-time mono">' + esc(h.t || '') + '</span>', h.d === 'missed');
    b.onclick = () => startCall({ number: h.p, name });
    rec.appendChild(b);
  });

  /* contacts: mine (deletable), the fixed ones, the services */
  const con = $('phContactList');
  con.innerHTML = '';
  const list = allContacts();
  if (!list.length) con.appendChild(el('div', 'ph-empty', esc(L('No contacts yet. Add one above, or tap Nearby.'))));
  list.forEach(c => {
    const d = el('div', 'ph-item',
      '<span class="ph-ava" style="background:' + c.c + '">' + esc(initials(c.n)) + '</span>' +
      '<span class="ph-mid"><span class="n">' + esc(c.n) + '</span><span class="s"><span class="mono">' + esc(c.p) + '</span> · ' + esc(c.r === 'Contact' ? L('Contact') : c.r) + '</span></span>' +
      '<button class="ph-msgbtn" title="' + esc(L('Message')) + '"><svg width="16" height="16"><use href="#i-msg"/></svg></button>' +
      '<button class="ph-callbtn" title="' + esc(L('Call')) + '"><svg width="17" height="17"><use href="#i-phone"/></svg></button>' +
      (c.mine ? '<button class="ph-x" title="' + esc(L('Delete')) + '"><svg width="12" height="12"><use href="#i-x"/></svg></button>' : ''));
    d.querySelector('.ph-callbtn').onclick = () => startCall({ number: c.p, name: c.n, color: c.c });
    d.querySelector('.ph-msgbtn').onclick = () => { S.threadKey = c.p; PHONE.compose = false; openApp('messages'); msgEnsureThread(c.p, c.n); };
    const x = d.querySelector('.ph-x');
    if (x) x.onclick = () => post('phContactDel', { number: c.p }).then(res => { if (res && res.contacts) phoneSync(res); });
    con.appendChild(d);
  });
  (st.emergency || []).forEach(e => {
    const d = el('div', 'ph-item ph-emerg',
      '<span class="ph-ava" style="background:' + e.color + '"><svg width="17" height="17"><use href="#i-sos"/></svg></span>' +
      '<span class="ph-mid"><span class="n">' + esc(e.label) + '</span><span class="s"><span class="mono">' + esc(e.number) + '</span> · ' + esc(e.dispatch ? L('Emergency · dispatch') : L('Emergency')) + '</span></span>' +
      '<button class="ph-msgbtn" title="' + esc(L('Text dispatch')) + '"><svg width="16" height="16"><use href="#i-msg"/></svg></button>' +
      '<button class="ph-callbtn" title="' + esc(L('Call')) + '"><svg width="17" height="17"><use href="#i-phone"/></svg></button>');
    d.querySelector('.ph-callbtn').onclick = () => startCall({ number: e.number, name: e.label, color: e.color, emergency: e.label });
    d.querySelector('.ph-msgbtn').onclick = () => { S.threadKey = e.number; PHONE.compose = false; openApp('messages'); msgEnsureThread(e.number, e.label); };
    con.appendChild(d);
  });

  /* nearby players, fetched on demand */
  const near = $('phNear');
  near.innerHTML = '';
  PHONE.nearby.forEach(p => {
    const chip = el('button', 'ph-nearchip', '<b>' + esc(p.n) + '</b>' + (p.p ? '<span class="mono">' + esc(p.p) + '</span>' : ''));
    chip.onclick = () => {
      $('phAddName').value = p.n;
      $('phAddNum').value = p.p || '';
      if (!p.p) startCall({ src: p.src, name: p.n });
    };
    near.appendChild(chip);
  });

  /* keypad */
  const keys = $('keypadKeys');
  if (!keys.childElementCount) {
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#'].forEach(k => {
      const b = el('button', null, k);
      b.onclick = () => { dtmf(k); PHONE.dial = (PHONE.dial + k).slice(0, 16); $('dialNum').textContent = PHONE.dial; };
      keys.appendChild(b);
    });
  }
  $('dialNum').textContent = PHONE.dial || '\u00a0';
  const em = $('dialEmerg');
  em.innerHTML = '';
  (st.emergency || []).forEach(e => {
    const b = el('button', null, '<i style="background:' + e.color + '"></i>' + esc(e.label) + ' <span class="mono">' + esc(e.number) + '</span>');
    b.onclick = () => startCall({ number: e.number, name: e.label, color: e.color, emergency: e.label });
    em.appendChild(b);
  });
  if (S.call) callPaint(S.call);
};

/* ═══ MESSAGES ═══════════════════════════════════════════════════════
   Threads are the server's, keyed by the other side's number
   (S.threadKey). A new message is composed to a name or a number; the
   server resolves names the same way the assistant does. */
function msgEnsureThread(number, name) {
  if (!(S.threads || []).some(t => t.p === number)) {
    S.threads = (S.threads || []).concat([{ p: number, n: name || number, unread: 0, m: [], at: 0, local: true }]);
  }
  if (S.app === 'messages') SCREEN_RENDER.messages();
}
function msgTarget() {
  if (PHONE.compose) {
    const v = $('msgToInput').value.trim();
    if (!v) return null;
    return /^[\d\-+#*]+$/.test(v) ? { number: v } : { query: v };
  }
  const th = (S.threads || []).find(t => t.p === S.threadKey);
  return th ? { number: th.p } : null;
}
function sendText(body) {
  const target = msgTarget();
  if (!target) { say(L('Pick who it is for first'), 'warning'); $('msgToInput').focus(); return; }
  post('phMsg', Object.assign({ body }, target)).then(res => {
    if (!res || !res.ok) return;                 // the client said why
    PHONE.compose = false;
    if (res.number) S.threadKey = res.number;
    $('msgToInput').value = '';
    $('msgToList').classList.remove('on');
    /* the server's sync follows; until it lands the bubble is drawn here */
    const th = (S.threads || []).find(t => t.p === res.number);
    if (th) { th.m.push({ b: body, me: true, at: Date.now() / 1000, t: tripClock() || '' }); th.at = Date.now() / 1000; }
    else msgEnsureThread(res.number, res.name);
    if (S.app === 'messages') SCREEN_RENDER.messages();
  });
}
function sendDraft() {
  const v = $('msgDraft').value.trim();
  if (!v) return;
  $('msgDraft').value = '';
  sendText(v);
}
function msgToSuggest() {
  const q = $('msgToInput').value.trim().toLowerCase();
  const box = $('msgToList');
  box.innerHTML = '';
  if (!q) { box.classList.remove('on'); return; }
  const hits = allContacts().filter(c => c.n.toLowerCase().includes(q) || c.p.includes(q)).slice(0, 6);
  hits.forEach(c => {
    const b = el('button', null, '<span class="ph-ava" style="background:' + c.c + '">' + esc(initials(c.n)) + '</span><span class="n">' + esc(c.n) + '</span><span class="mono p">' + esc(c.p) + '</span>');
    b.onclick = () => { $('msgToInput').value = c.p; box.classList.remove('on'); $('msgDraft').focus(); };
    box.appendChild(b);
  });
  box.classList.toggle('on', hits.length > 0);
}
function phoneMsgIn(m) {
  if (!m) return;
  msgChime();
  const reading = S.open && S.app === 'messages' && S.threadKey === m.p && !PHONE.compose;
  if (S.open && !reading) say((m.n || m.p) + ': ' + m.b);
  /* the thread itself arrives with the sync right behind this */
}
SCREEN_RENDER.messages = function renderMessages() {
  const threads = (S.threads || []).slice().sort((a, b) => (b.at || 0) - (a.at || 0));
  const list = $('threadList');
  list.innerHTML = '';
  if (!PHONE.compose && !threads.some(t => t.p === S.threadKey)) S.threadKey = threads[0] ? threads[0].p : null;
  if (!threads.length) list.appendChild(el('div', 'msg-empty', esc(L('No conversations yet.')) + '<br>' + esc(L('Tap + to write one.'))));
  threads.forEach(th => {
    const last = th.m[th.m.length - 1];
    const name = threadName(th);
    const b = el('button', 'th-item' + (!PHONE.compose && th.p === S.threadKey ? ' on' : ''),
      '<span class="th-ava" style="background:' + contactColor(th.p, th.n) + '">' + (emergencyFor(th.p) ? '<svg width="15" height="15"><use href="#i-sos"/></svg>' : esc(initials(name))) + '</span>' +
      '<span class="th-mid"><span class="n">' + esc(name) + '</span><span class="l' + (th.unread ? ' unread' : '') + '">' + esc(last ? (last.me ? L('You: {text}', { text: last.b }) : last.b) : L('No messages yet')) + '</span></span>' +
      '<span class="th-right"><span class="th-time mono">' + esc(last ? last.t : '') + '</span>' + (th.unread ? '<span class="th-badge">' + th.unread + '</span>' : '') + '</span>');
    b.onclick = () => { S.threadKey = th.p; PHONE.compose = false; renderMessages(); };
    list.appendChild(b);
  });
  const th = PHONE.compose ? null : threads.find(t => t.p === S.threadKey);
  $('msgTo').classList.toggle('on', PHONE.compose);
  $('threadCall').hidden = PHONE.compose || !th || !!emergencyFor(th && th.p) && false;
  $('threadDel').hidden = PHONE.compose || !th;
  const body = $('threadMsgs');
  body.innerHTML = '';
  if (PHONE.compose) {
    $('threadName').textContent = L('New message');
    $('threadNum').textContent = '';
    $('threadDot').style.background = 'var(--accent)';
    body.appendChild(el('div', 'msg-hint', esc(L('Type a name or a number above, then your message.'))));
  } else if (th) {
    const name = threadName(th);
    $('threadName').textContent = name;
    $('threadNum').textContent = th.p !== name ? th.p : '';
    $('threadDot').style.background = contactColor(th.p, th.n);
    if (!th.m.length) body.appendChild(el('div', 'msg-hint', esc(L('Say hello.'))));
    th.m.forEach(x => body.appendChild(el('div', 'bubble ' + (x.me ? 'me' : 'them'), esc(x.b) + '<span class="bt">' + esc(x.t || '') + '</span>')));
    body.scrollTop = body.scrollHeight;
    if (th.unread) {
      th.unread = 0;
      post('phRead', { number: th.p });
      post('phUnread', { n: unreadCount() });
      renderMessages();
      return;
    }
  } else {
    $('threadName').textContent = '—';
    $('threadNum').textContent = '';
    body.appendChild(el('div', 'msg-hint', esc(L('Pick a conversation, or tap + to start one.'))));
  }
  const quick = $('quickReplies');
  quick.innerHTML = '';
  [L('On my way'), L('Give me 10'), L("Can't talk, driving"), L('Copy that'), L('Where are you?')].forEach(r => {
    const b = el('button', null, esc(r));
    b.onclick = () => sendText(r);
    quick.appendChild(b);
  });
};

/* ═══ VEHICLE ═══════════════════════════════════════════════════════
   The screen is the reference layout: the car's name and live speed,
   four readings down the side (fuel, condition, seats, colour), and
   the car itself in the middle with its controls ON it — see CAR
   CONTROLS below. The three.js studio that used to sit here is gone:
   it was a second, slower picture of the same six openings.

   ⚠ Runs on the tick. Every write compares first (see vtSync). */
SCREEN_RENDER.vehicle = function renderVehicle() {
  const t = S.t; if (!t) return;
  vtBuild();
  vtInfo(t);
  vtSync(t);
};

function vtInfo(t) {
  const w = (id, v) => { const n = $(id); v = String(v); if (n && n.textContent !== v) n.textContent = v; };
  const bar = (id, pct, col) => {
    const n = $(id); if (!n) return;
    const wd = pct + '%';
    if (n.style.width !== wd) n.style.width = wd;
    if (n.style.background !== col) n.style.background = col;
  };
  w('vehName', S.veh.label || '—');
  w('vehMeta', L(S.veh.body || '') + ' · ' + (S.veh.plate || ''));
  w('vehSpeed', speedVal(t.speed || 0));
  w('vehSpeedU', S.units === 'mph' ? 'mph' : 'km/h');

  const fuel = clamp(Math.round(t.fuel || 0), 0, 100);
  w('vehFuel', fuel + '%');
  bar('vehFuelBar', fuel, fuelColor(fuel));

  const eh = t.engineHealth != null ? t.engineHealth : 100;
  const bh = t.bodyHealth != null ? t.bodyHealth : 100;
  const cond = clamp(Math.round(Math.min(eh, bh)), 0, 100);
  w('vehCond', cond + '%');
  bar('vehCondBar', cond, cond < 35 ? SYS.red : cond < 65 ? SYS.orange : SYS.green);

  w('vehSeats', S.veh.seats || '—');

  const paint = paintHex(t.paint);
  const sw = $('vehColourSw');
  if (sw && sw.style.background !== paint) sw.style.background = paint;
  w('vehColour', (t.paint && t.paint.custom) ? L('veh.custom') : paint.toUpperCase());
}

/* ═══ CAR CONTROLS — the zone map and the rail ═══════════════════════
   The right-hand side of the Vehicle screen works like a key fob: you
   tap the thing ON the car — a door, a window, a light zone — instead
   of picking it from a list. A top-down drawing of the car carries one
   round button per zone; the picture itself follows the telemetry (a
   door swings, glass goes translucent, the underglow spills), so the
   screen shows what the car is doing rather than what was pressed.
   The rail beside it is the six one-tap toggles: engine, lock, lights,
   belt, all windows, driver seat.

   ⚠ THIS RENDERS ON THE TICK, FOUR TIMES A SECOND. vtBuild() creates
   every button exactly once; vtSync() writes only what changed, keyed
   on a dataset/class check, so no node under the pointer is ever
   replaced and no transition restarts. It is the same discipline as
   renderQuickToggles and the dock — the two places this unit learned
   the lesson the hard way.

   Taps are OPTIMISTIC, the way the reference did it: the button flips
   the moment you press it and the real state arrives on the next tick;
   if the car disagrees for more than a beat the button follows the car.
   Doors take a few frames to register as open, windows are the client's
   own bookkeeping — either way the picture settles within a tick. */
const VT = { tab: 'doors', built: false, pend: {}, last: {} };
/* positions are in the SVG's own viewBox (220 × 420), converted to % of
   the box so they stay on the car at any size */
const VT_SPOTS = {
  doors: [
    { k: 'fl', x: 231, y: 214, i: 'door', L: 'veh.fl' },
    { k: 'fr', x: 231, y: 24, i: 'door', L: 'veh.fr' },
    { k: 'rl', x: 336, y: 214, i: 'door', L: 'veh.rl', rear: 1 },
    { k: 'rr', x: 336, y: 24, i: 'door', L: 'veh.rr', rear: 1 },
    { k: 'hood', x: 22, y: 119, i: 'lid', L: 'veh.hood' },
    { k: 'trunk', x: 506, y: 119, i: 'lid', L: 'veh.trunk' },
  ],
  windows: [
    { k: 'fl', x: 236, y: 186, i: 'doorwin', L: 'veh.fl', n: 0 },
    { k: 'fr', x: 236, y: 52, i: 'doorwin', L: 'veh.fr', n: 1 },
    { k: 'rl', x: 342, y: 186, i: 'doorwin', L: 'veh.rl', n: 2, rear: 1 },
    { k: 'rr', x: 342, y: 52, i: 'doorwin', L: 'veh.rr', n: 3, rear: 1 },
  ],
  glow: [
    { k: 'front', x: 8, y: 119, i: 'light', L: 'veh.front' },
    { k: 'rear', x: 520, y: 119, i: 'light', L: 'veh.rear' },
    { k: 'left', x: 264, y: 236, i: 'light', L: 'veh.left' },
    { k: 'right', x: 264, y: 2, i: 'light', L: 'veh.right' },
  ],
};
/* state colours come from the system palette (orange, teal, green, yellow,
   purple) — the same family the quick toggles on Home use, so a lit
   control means the same thing on every screen */
const VT_TINT = { doors: SYS.orange, windows: SYS.teal };
const VT_SWATCHES = ['#0088FF', SYS.teal, SYS.green, SYS.orange, SYS.red, SYS.purple, '#ffffff'];
const VT_RAIL = [
  { key: 'engine',  icon: 'power',  color: SYS.orange, L: 'veh.engine',  act: () => post('engine') },
  { key: 'lock',    icon: 'lock',   color: SYS.green,  L: 'veh.lock',    act: () => post('lock') },
  { key: 'lights',  icon: 'light',  color: SYS.yellow, L: 'veh.lights',  act: () => cycleLights() },
  { key: 'belt',    icon: 'belt',   color: null,       L: 'veh.belt',    act: () => vtBeltTap() },
  { key: 'windows', icon: 'window', color: SYS.teal,   L: 'veh.windows', act: () => vtWindowsAll() },
  { key: 'seat',    icon: 'seat',   color: SYS.purple, L: 'veh.seat',    act: () => post('seat') },
];

function vtIsBike() { return S.veh && S.veh.body === 'Motorcycle'; }
function vtHasGlow() { return !(S.features && S.features.tuning === false); }
function vtHasBelt() { return !(S.features && S.features.seatbelt === false) && !vtIsBike(); }

/* the real state of one zone, off the last tick */
function vtState(t, z, k) {
  if (z === 'doors') return !!(t.doors && t.doors[k]);
  if (z === 'windows') return !!(t.windows && t.windows[k]);
  const zn = (t.neon && t.neon.zones) || {};
  return !!({ front: zn.f, rear: zn.b, left: zn.l, right: zn.r }[k]);
}
/* an optimistic flip: shown for up to 2.5 s (a trunk lid takes most of a
   second to swing past the open threshold), or until the car agrees */
function vtPend(id, on) { VT.pend[id] = { on, until: performance.now() + 2500 }; }
function vtShown(id, real) {
  const p = VT.pend[id];
  if (!p) return real;
  if (p.on === real || performance.now() > p.until) { delete VT.pend[id]; return real; }
  return p.on;
}
function vtNeonHex(t) {
  const n = t.neon || {};
  const hx = v => pad2(clamp(Math.round(v || 0), 0, 255).toString(16));
  const hex = '#' + hx(n.r) + hx(n.g) + hx(n.b);
  return hex === '#000000' ? null : hex;   // an uncoloured kit paints the accent instead
}

function vtSetTab(z) {
  if (z === 'glow' && !vtHasGlow()) z = 'doors';
  VT.tab = z;
  $('vehTabs').querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.z === z));
  const nm = $('vtTabName');
  if (nm) { nm.setAttribute('data-i18n', 'veh.' + z); nm.textContent = L('veh.' + z); }
  $('vtSpots').querySelectorAll('.vt-layer').forEach(l => { l.hidden = l.dataset.z !== z; });
  $('vtFoot').querySelectorAll('[data-z]').forEach(f => { f.hidden = f.dataset.z !== z; });
  if (S.t) vtSync(S.t);
}

function vtSpotTap(z, sp) {
  const t = S.t || {};
  /* the driver reacts to what is SHOWN (which may be the optimistic flip of
     a tap a moment ago), so the request is the opposite of that — never a
     blind toggle the car resolves from an angle mid-swing */
  const cur = z === 'glow' ? vtState(t, z, sp.k) : vtShown(z + ':' + sp.k, vtState(t, z, sp.k));
  if (z === 'doors') { vtPend(z + ':' + sp.k, !cur); post('door', { k: sp.k, open: !cur }); }
  else if (z === 'windows') { vtPend(z + ':' + sp.k, !cur); post('window', { i: sp.n, down: !cur }); }
  else { post('neonZone', { mode: sp.k }); }
  vtSync(t);
}
function vtBeltTap() {
  const t = S.t || {};
  vtPend('belt', !t.belt);
  post('belt');
  vtSync(t);
}
function vtWindowsAll() {
  const t = S.t || {}, w = t.windows || {};
  const anyDown = !!(w.fl || w.fr || w.rl || w.rr);
  ['fl', 'fr', 'rl', 'rr'].forEach(k => vtPend('windows:' + k, !anyDown));
  post('windows', { pct: anyDown ? 0 : 100 });
  vtSync(t);
}

function vtBuild() {
  if (VT.built) return;
  VT.built = true;

  const rail = $('vehRail');
  rail.innerHTML = '';
  VT_RAIL.forEach(it => {
    const b = el('button', 'rail-tile',
      `<svg width="20" height="20" class="st18"><use href="#i-${it.icon}"/></svg><span data-i18n="${it.L}">${esc(L(it.L))}</span>`);
    b.dataset.key = it.key;
    b.style.setProperty('--rt', it.color || 'var(--accent)');
    b.style.setProperty('--rt-bg', it.color ? it.color + '22' : 'var(--acc-22)');
    b.style.setProperty('--rt-rim', it.color ? it.color + '55' : 'var(--acc-55)');
    b.onclick = it.act;
    rail.appendChild(b);
  });

  const spots = $('vtSpots');
  spots.innerHTML = '';
  for (const z in VT_SPOTS) {
    const layer = el('div', 'vt-layer');
    layer.dataset.z = z;
    layer.hidden = true;
    if (VT_TINT[z]) {
      layer.style.setProperty('--sp', VT_TINT[z]);
      layer.style.setProperty('--sp-soft', VT_TINT[z] + '44');
    }
    VT_SPOTS[z].forEach(sp => {
      const b = el('button', 'vt-spot', `<svg width="16" height="16" class="st20"><use href="#i-${sp.i}"/></svg>`);
      b.dataset.k = sp.k;
      b.style.left = (sp.x / 528 * 100).toFixed(2) + '%';
      b.style.top = (sp.y / 238 * 100).toFixed(2) + '%';
      b.title = L(sp.L);
      b.setAttribute('data-i18n-title', sp.L);
      b.onclick = () => vtSpotTap(z, sp);
      layer.appendChild(b);
    });
    spots.appendChild(layer);
  }

  const foot = $('vtFoot');
  foot.innerHTML = '';
  const chip = (lbl, act, cls) => {
    const b = el('button', 'chip-btn' + (cls ? ' ' + cls : ''), `<span data-i18n="${lbl}">${esc(L(lbl))}</span>`);
    b.onclick = act;
    return b;
  };
  const fd = el('div'); fd.dataset.z = 'doors'; fd.hidden = true;
  fd.appendChild(chip('veh.openAll', () => post('doorsAll', { open: true })));
  fd.appendChild(chip('veh.closeAll', () => post('doorsAll', { open: false })));
  foot.appendChild(fd);
  const fw = el('div'); fw.dataset.z = 'windows'; fw.hidden = true;
  fw.appendChild(chip('veh.allDown', () => { ['fl', 'fr', 'rl', 'rr'].forEach(k => vtPend('windows:' + k, true)); post('windows', { pct: 100 }); }));
  fw.appendChild(chip('veh.allUp', () => { ['fl', 'fr', 'rl', 'rr'].forEach(k => vtPend('windows:' + k, false)); post('windows', { pct: 0 }); }));
  foot.appendChild(fw);
  const fg = el('div'); fg.dataset.z = 'glow'; fg.hidden = true;
  const gAll = chip('veh.glowAll', () => post('neonZone', { mode: 'all' })); gAll.dataset.m = 'all';
  const gParty = chip('veh.glowParty', () => post('neonZone', { mode: 'party' })); gParty.dataset.m = 'party';
  const gOff = chip('veh.glowOff', () => post('neonZone', { mode: 'off' })); gOff.dataset.m = 'off';
  fg.appendChild(gAll); fg.appendChild(gParty); fg.appendChild(gOff);
  const sw = el('div', 'vt-swatches');
  VT_SWATCHES.forEach(c => {
    const b = el('button', 'vt-sw');
    b.style.background = c;
    b.title = c;
    b.onclick = () => post('neon', { color: c });
    sw.appendChild(b);
  });
  fg.appendChild(sw);
  foot.appendChild(fg);

  $('vehTabs').querySelectorAll('button').forEach(b => { b.onclick = () => vtSetTab(b.dataset.z); });
  vtSetTab(VT.tab);
}

function vtSync(t) {
  const bike = vtIsBike();
  const setHidden = (n, h) => { if (n && n.hidden !== h) n.hidden = h; };
  setHidden($('vehTabs'), bike);
  setHidden($('vtStage'), bike);
  setHidden($('vtFoot'), bike);
  setHidden($('vtNone'), !bike);
  const glowTab = $('vehTabs').querySelector('[data-z="glow"]');
  setHidden(glowTab, !vtHasGlow());
  if (VT.tab === 'glow' && !vtHasGlow()) vtSetTab('doors');

  /* the picture: the real paint on the render, the beams, the neon spill */
  const box = $('vtBox');
  const paint = paintHex(t.paint);
  if (VT.last.paint !== paint) { box.style.setProperty('--vt-paint', paint); VT.last.paint = paint; }
  const neonHex = vtNeonHex(t) || '';
  if (VT.last.neon !== neonHex) {
    if (neonHex) box.style.setProperty('--vt-glow', neonHex); else box.style.removeProperty('--vt-glow');
    VT.last.neon = neonHex;
  }
  const lightsOn = !!(t.lights || t.high);
  $('vtBeams').classList.toggle('on', lightsOn);
  box.querySelectorAll('.vt-neonz').forEach(n => n.classList.toggle('on', vtState(t, 'glow', n.dataset.k)));
  const has5 = !!(S.veh && S.veh.has5);
  /* the openings over the photo follow the same optimistic state the badges do */
  const ov = $('vtOv');
  ov.querySelectorAll('.vto-door, .vto-cav, .vto-lid').forEach(n => {
    const k = n.dataset.k;
    n.classList.toggle('open', vtShown('doors:' + k, vtState(t, 'doors', k)));
    if (k === 'rl' || k === 'rr') n.classList.toggle('none', !has5);
  });
  ov.querySelectorAll('.vto-win').forEach(n => {
    const k = n.dataset.k;
    n.classList.toggle('down', vtShown('windows:' + k, vtState(t, 'windows', k)));
    if (k === 'rl' || k === 'rr') n.classList.toggle('none', !has5);
  });

  /* the spots */
  const glowLayer = $('vtSpots').querySelector('.vt-layer[data-z="glow"]');
  const glowCol = neonHex || 'var(--accent)';
  if (glowLayer && glowLayer.dataset.col !== glowCol) {
    glowLayer.dataset.col = glowCol;
    glowLayer.style.setProperty('--sp', glowCol);
    glowLayer.style.setProperty('--sp-soft', neonHex ? neonHex + '44' : 'var(--acc-26)');
  }
  $('vtSpots').querySelectorAll('.vt-layer').forEach(layer => {
    const z = layer.dataset.z;
    layer.querySelectorAll('.vt-spot').forEach(b => {
      const sp = VT_SPOTS[z].find(s => s.k === b.dataset.k);
      setHidden(b, !!(sp && sp.rear && !has5));
      const real = vtState(t, z, b.dataset.k);
      const on = z === 'glow' ? real : vtShown(z + ':' + b.dataset.k, real);
      const want = on ? '1' : '0';
      if (b.dataset.on !== want) { b.dataset.on = want; b.classList.toggle('on', on); }
    });
  });

  /* the underglow footer: All / Party / Off light up with the car */
  const zn = (t.neon && t.neon.zones) || {};
  const allOn = !!(zn.f && zn.b && zn.l && zn.r);
  const party = !!(t.neon && t.neon.party);
  $('vtFoot').querySelectorAll('[data-m]').forEach(b => {
    const on = b.dataset.m === 'party' ? party : b.dataset.m === 'all' ? (allOn && !party) : (!t.neon || !t.neon.on);
    const want = on ? '1' : '0';
    if (b.dataset.on !== want) { b.dataset.on = want; b.classList.toggle('on', on); }
  });

  /* the rail */
  const w = t.windows || {};
  const railState = {
    engine: !!t.engine,
    lock: !!t.locked,
    lights: lightsOn,
    belt: vtShown('belt', !!t.belt),
    windows: !!(w.fl || w.fr || w.rl || w.rr),
    seat: !!t.driver,
  };
  $('vehRail').querySelectorAll('.rail-tile').forEach(b => {
    const k = b.dataset.key;
    setHidden(b, k === 'belt' ? !vtHasBelt() : (k === 'windows' && bike));
    const on = !!railState[k];
    const want = on ? '1' : '0';
    if (b.dataset.on !== want) { b.dataset.on = want; b.classList.toggle('on', on); }
  });
}

/* ═══ TRIP COMPUTER ═══════════════════════════════════════════════
   TWO METERS, ONE SOURCE OF TRUTH FOR DISTANCE.

   Every distance in here is `odometer − zero`, and the odometer is the
   client's own per-plate KVP counter. Nothing integrates speed to get
   a distance: the tick only runs with the tablet open, so an integrated
   trip would quietly under-count every kilometre driven with the unit
   shut — which is most of them. A stored zero cannot: the car counts
   while nobody is watching and the meter reads the difference.

   Trip A and Trip B are the same mechanism with two zeros, exactly like
   the two meters in a real dash: A for the tank or the shift, B for the
   job you are on. Both are kept per PLATE in localStorage, so getting
   out of the car and back in does not lose them, and moving to another
   car starts that car's own pair rather than carrying yours over.

   Everything ELSE on the screen is integrated from the telemetry tick —
   averages, time moving, fuel, climb, harsh events — because no native
   answers "what was my average speed", and a number invented to fill a
   tile would be worse than an empty one. Those are time-weighted, not
   sample-counted: the tick is 250ms while the unit is open and stops
   when it is shut, so counting samples would make a fast drive with the
   tablet closed look like a slow one. The screen says so in the one
   place it matters (the moving/stopped split), rather than hiding it. */
const TANK_L = 65;                 // the tank the game's fuel PERCENTAGE is read against
const HARD_ACC = 3.6;              // m/s² — a launch worth counting
const HARD_BRK = -5.2;             // m/s² — a stop worth counting
const HARD_COOL = 1.6;             // s — one hard stop is one event, not six ticks of one

function tripMeter() {
  return {
    zero: null, at: null,          // odometer at the reset, and the clock it happened on
    sec: 0, moving: 0, sumV: 0, top: 0,
    dist: 0, fuelUsed: 0, refuels: 0, climb: 0, drop: 0,
    hardA: 0, hardB: 0, peakG: 0,
  };
}
const TRIP = {
  last: 0, plate: null, show: 'a', hist: [],
  lastV: null, lastFuel: null, lastAlt: null, coolA: 0, coolB: 0,
  a: tripMeter(), b: tripMeter(),
};
const TRIP_HIST = 240;             // 240 samples × 250ms = the last minute

function tripLoad(plate, odo) {
  TRIP.plate = plate;
  let saved = {};
  try { saved = (JSON.parse(localStorage.getItem('cp_trip')) || {})[plate] || {}; } catch (e) { saved = {}; }
  TRIP.a = tripMeter(); TRIP.b = tripMeter();
  /* first time in this car: the meters start HERE rather than at the
     car's lifetime total, which is what makes a fresh plate read 0.0 */
  TRIP.a.zero = isFinite(saved.az) ? Number(saved.az) : odo;
  TRIP.b.zero = isFinite(saved.bz) ? Number(saved.bz) : odo;
  TRIP.a.at = saved.aat || null;
  TRIP.b.at = saved.bat || null;
  TRIP.hist = []; TRIP.lastV = null; TRIP.lastFuel = null; TRIP.lastAlt = null;
  tripSave();
}
function tripSave() {
  let all = {};
  try { all = JSON.parse(localStorage.getItem('cp_trip')) || {}; } catch (e) { all = {}; }
  all[TRIP.plate || '—'] = { az: TRIP.a.zero, bz: TRIP.b.zero, aat: TRIP.a.at, bat: TRIP.b.at };
  try { localStorage.setItem('cp_trip', JSON.stringify(all)); } catch (e) { }
}
function tripClock() {
  const t = S.t;
  return t ? pad2(t.clockH || 0) + ':' + pad2(t.clockM || 0) : null;
}

function tripTick(t) {
  const now = performance.now();
  const dt = TRIP.last ? Math.min(2, (now - TRIP.last) / 1000) : 0;
  TRIP.last = now;

  const odo = Number(t.odo) || 0;
  const plate = S.veh.plate || '—';
  if (TRIP.plate !== plate) tripLoad(plate, odo);

  const v = Math.max(0, Number(t.speed) || 0);
  const fuel = Number(t.fuel);
  const alt = Number(t.alt);

  if (dt) {
    /* one hard stop is ONE event. Without the cooldown a four-second
       emergency brake counts as sixteen of them and the score is junk. */
    const acc = TRIP.lastV == null ? 0 : ((v - TRIP.lastV) / 3.6) / dt;   // m/s²
    TRIP.coolA = Math.max(0, TRIP.coolA - dt);
    TRIP.coolB = Math.max(0, TRIP.coolB - dt);
    const hitA = acc > HARD_ACC && !TRIP.coolA;
    const hitB = acc < HARD_BRK && !TRIP.coolB;
    if (hitA) TRIP.coolA = HARD_COOL;
    if (hitB) TRIP.coolB = HARD_COOL;
    const g = Math.abs(acc) / 9.81;

    /* fuel only ever goes DOWN by use. A rise is the pump, not negative
       consumption — the old screen subtracted one number from another
       and reported nonsense for the rest of the drive after a fill-up. */
    const dFuel = (TRIP.lastFuel == null || !isFinite(fuel)) ? 0 : TRIP.lastFuel - fuel;
    const dAlt = (TRIP.lastAlt == null || !isFinite(alt)) ? 0 : alt - TRIP.lastAlt;

    [TRIP.a, TRIP.b].forEach(m => {
      m.sec += dt;
      if (v > 1.5) { m.moving += dt; m.sumV += v * dt; }
      if (v > m.top) m.top = v;
      if (dFuel > 0 && dFuel < 8) m.fuelUsed += dFuel;
      else if (dFuel < -2) m.refuels++;
      if (Math.abs(dAlt) < 30) { if (dAlt > 0) m.climb += dAlt; else m.drop -= dAlt; }
      if (hitA) m.hardA++;
      if (hitB) m.hardB++;
      if (g > m.peakG && g < 4) m.peakG = g;      // 4g is a collision, not driving
    });

    TRIP.hist.push(v);
    if (TRIP.hist.length > TRIP_HIST) TRIP.hist.shift();
  }

  TRIP.lastV = v;
  if (isFinite(fuel)) TRIP.lastFuel = fuel;
  if (isFinite(alt)) TRIP.lastAlt = alt;
  [TRIP.a, TRIP.b].forEach(m => { m.dist = Math.max(0, odo - (m.zero == null ? odo : m.zero)); });
}

/* the driver's zero, not the car's. Resetting A also tells the client,
   because the HUD and the Diagnostics page read the client's own trip
   and two meters called "Trip A" that disagree is worse than one. */
function tripReset(which) {
  if (which !== 'a' && which !== 'b') return;
  const odo = Number(S.t && S.t.odo) || TRIP[which].zero || 0;
  TRIP[which] = tripMeter();
  TRIP[which].zero = odo;
  TRIP[which].at = tripClock();
  if (which === 'a') { post('tripReset'); S.tripZero = 0; }
  tripSave();
  say(which === 'a' ? L('diag.tripReset') : L('Trip B reset'), 'success');
  if (S.app === 'trip') SCREEN_RENDER.trip();
}

function fmtHM(sec) {
  const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60);
  return h + 'h ' + pad2(m) + 'm';
}
function fmtHMS(sec) {
  if (sec < 60) return Math.round(sec) + 's';
  if (sec < 3600) return Math.floor(sec / 60) + 'm ' + pad2(Math.floor(sec % 60)) + 's';
  return fmtHM(sec);
}

/* ── the speed trace ───────────────────────────────────────────────
   An area chart of the last minute, drawn from the samples and nothing
   else. `preserveAspectRatio="none"` stretches the box to whatever
   width the card is, which would also stretch the stroke — hence
   vector-effect on every stroked path in here. */
function tripTrace(hist, conv) {
  const svg = $('tripTrace');
  if (!svg) return { peak: 0, avg: 0 };
  const W = 600, H = 120, PAD = 6;
  const data = hist.slice(-TRIP_HIST);
  const peak = Math.max(30, ...data);
  const avg = data.length ? data.reduce((a, b) => a + b, 0) / data.length : 0;
  const y = v => H - PAD - (v / peak) * (H - PAD * 2);
  const x = i => data.length < 2 ? W : (i / (data.length - 1)) * W;

  if (data.length < 2) {
    svg.innerHTML = `<line x1="0" y1="${H - PAD}" x2="${W}" y2="${H - PAD}" stroke="var(--line)" stroke-width="1" vector-effect="non-scaling-stroke"/>`;
    return { peak: 0, avg: 0 };
  }
  let d = '';
  data.forEach((v, i) => { d += (i ? 'L' : 'M') + x(i).toFixed(1) + ' ' + y(v).toFixed(1) + ' '; });
  const area = 'M0 ' + H + ' L' + d.slice(1) + 'L' + W + ' ' + H + ' Z';
  const iPeak = data.indexOf(Math.max(...data));
  svg.innerHTML =
    `<defs><linearGradient id="tripFill" x1="0" y1="0" x2="0" y2="1">
       <stop offset="0" stop-color="var(--accent)" stop-opacity=".45"/>
       <stop offset="1" stop-color="var(--accent)" stop-opacity="0"/>
     </linearGradient></defs>` +
    `<path d="${area}" fill="url(#tripFill)" stroke="none"/>` +
    `<path d="${d}" fill="none" stroke="var(--accent)" stroke-width="2" stroke-linejoin="round" vector-effect="non-scaling-stroke"/>` +
    `<line x1="0" y1="${y(avg).toFixed(1)}" x2="${W}" y2="${y(avg).toFixed(1)}" stroke="var(--dim)" stroke-width="1" stroke-dasharray="4 4" vector-effect="non-scaling-stroke"/>` +
    `<circle cx="${x(iPeak).toFixed(1)}" cy="${y(data[iPeak]).toFixed(1)}" r="3" fill="var(--accent)" stroke="var(--panel-solid)" stroke-width="1.5" vector-effect="non-scaling-stroke"/>`;
  return { peak: Math.max(...data), avg };
}

SCREEN_RENDER.trip = function renderTrip() {
  const t = S.t; if (!t) return;
  const mph = S.units === 'mph';
  const conv = mph ? 0.621371 : 1;
  const du = mph ? 'mi' : 'km';
  const su = mph ? 'mph' : 'km/h';
  const m = TRIP[TRIP.show] || TRIP.a;

  Array.prototype.forEach.call($('tripTabs').children, b => b.classList.toggle('on', b.dataset.m === TRIP.show));

  /* runs on the tick: every write compares first, so a value that did not
     change is not a DOM mutation (see keepTiles below) */
  const w = (id, v) => { const n = $(id); if (n && n.textContent !== v) n.textContent = v; };
  const wd = (id, v) => { const n = $(id); if (n && n.style.width !== v) n.style.width = v; };
  w('tripDist', (m.dist * conv).toFixed(1));
  w('tripDistU', du);
  w('tripSince', m.at
    ? (TRIP.show === 'a' ? L('Since {time} · the tank or the shift', { time: m.at }) : L('Since {time} · this job', { time: m.at }))
    : L('Running since you first drove this plate'));
  w('tripOdo', t.odo != null ? Math.round(t.odo * conv).toLocaleString('en-US') + ' ' + du : '—');
  w('tripResetLbl', L('Reset Trip {which}', { which: TRIP.show.toUpperCase() }));

  /* moving vs stopped, as a bar rather than two numbers nobody compares */
  const stopped = Math.max(0, m.sec - m.moving);
  const total = Math.max(1, m.sec);
  wd('tripSplitMv', (m.moving / total * 100).toFixed(1) + '%');
  wd('tripSplitSt', (stopped / total * 100).toFixed(1) + '%');
  w('tripMoving', fmtHMS(m.moving));
  w('tripStopped', fmtHMS(stopped));

  /* the receipts for this meter: when it started, how much of it this
     unit actually watched, and what it saw — the numbers the tiles on
     the right are divided by, so nothing on the screen is unexplained */
  const facts = [
    [L('Zeroed at'), m.at || L('never')],
    [L('Watched'), m.sec > 1 ? fmtHMS(m.sec) : '—'],
    [L('Seen driving'), m.sumV > 0 ? ((m.sumV / 3600) * conv).toFixed(1) + ' ' + du : '—'],
    [L('Harsh events'), String(m.hardA + m.hardB)],
    [L('Strongest push'), m.peakG > 0.05 ? m.peakG.toFixed(2) + ' g' : '—'],
    [L('Fill-ups'), String(m.refuels)],
  ];
  keepRows($('tripFacts'), 'trip-fact', facts);

  const trace = tripTrace(TRIP.hist, conv);
  w('tripPeak', trace.peak > 0
    ? L('{peak} {unit} peak · {avg} avg', { peak: Math.round(trace.peak * conv), unit: su, avg: Math.round(trace.avg * conv) })
    : L('waiting for movement'));

  const avg = m.moving > 3 ? m.sumV / m.moving : 0;
  const avgAll = m.sec > 3 ? m.sumV / m.sec : 0;
  /* ⚠ TWO DISTANCES, AND THEY ARE NOT INTERCHANGEABLE. `m.dist` is the
     odometer's and counts every kilometre, watched or not. `distW` is
     what this unit actually SAW (Σ speed·dt) and is the only one that
     may be divided into a fuel figure or a time — the fuel was measured
     over the watched window too. Dividing tank litres by odometer km
     after a drive with the tablet shut reports an economy the car never
     had, which is exactly what the old screen did. */
  const distW = m.sumV / 3600;
  /* litres from a tank PERCENTAGE is an inference, and it is labelled as
     one everywhere it shows up: "≈", plus the tank it assumes. */
  const litres = m.fuelUsed / 100 * TANK_L;
  const per100 = (distW > 0.3 && litres > 0.15) ? clamp(litres / distW * 100, 0, 999) : null;
  const fuelL = isFinite(t.fuel) ? t.fuel / 100 * TANK_L : 0;
  const range = (per100 && per100 > 0.5 && fuelL > 0) ? (fuelL / per100 * 100) : null;
  const events = m.hardA + m.hardB;
  /* a score with its own receipts: the sub-line lists exactly what took
     the points off, so it is never a number the driver cannot argue with */
  const idleShare = m.sec > 60 ? stopped / m.sec : 0;
  const score = Math.round(clamp(100 - m.hardB * 3.5 - m.hardA * 2.5 - Math.max(0, idleShare - .35) * 40, 0, 100));

  const tiles = [
    [L('Average moving'), avg > 0 ? Math.round(avg * conv) + ' ' + su : '—', '#00c0e8',
      avgAll > 0 ? L('{n} {unit} including stops', { n: Math.round(avgAll * conv), unit: su }) : L('no distance yet')],
    [L('Top speed'), m.top > 0 ? Math.round(m.top * conv) + ' ' + su : '—', '#ff9230',
      m.peakG > 0.05 ? L('{g} g strongest push', { g: m.peakG.toFixed(2) }) : L('steady so far')],
    [L('Driving score'), events || m.sec > 60 ? String(score) : '—', score >= 85 ? '#34c759' : score >= 60 ? '#ff9230' : '#ff4245',
      events ? (m.hardB === 1 ? L('1 hard brake') : L('{n} hard brakes', { n: m.hardB })) + ' · ' + (m.hardA === 1 ? L('1 hard launch') : L('{n} hard launches', { n: m.hardA })) : L('no harsh events')],
    [L('Time moving'), fmtHMS(m.moving), '#6d7cff',
      m.sec > 0 ? L('{pct}% of the time watched', { pct: Math.round(m.moving / Math.max(1, m.sec) * 100) }) : '—'],
    [L('Fuel used'), m.fuelUsed > 0.4 ? m.fuelUsed.toFixed(0) + '%' : '—', '#00dac3',
      m.fuelUsed > 0.4 ? L('≈ {used} L of a {tank} L tank', { used: litres.toFixed(1), tank: TANK_L }) + (m.refuels ? ' · ' + (m.refuels > 1 ? L('{n} fill-ups', { n: m.refuels }) : L('1 fill-up')) : '') : L('nothing measurable yet')],
    [L('Consumption'), per100 ? '≈ ' + per100.toFixed(1) : '—', '#db34f2',
      per100 ? L('L per 100 km over {dist} {unit} watched', { dist: (distW * conv).toFixed(1), unit: du }) : L('measuring, drive 300 m')],
    [L('Range left'), range ? Math.round(range * conv) + ' ' + du : '—', '#00c3d0',
      range ? L('at this drive\'s consumption') : L('needs a consumption figure')],
    [L('Climbed'), m.climb > 5 ? Math.round(m.climb) + ' m' : '—', '#00c8b3',
      m.drop > 5 ? L('{n} m descended', { n: Math.round(m.drop) }) : L('flat so far')],
    [L('Distance'), (m.dist * conv).toFixed(1) + ' ' + du, '#0088ff',
      L('Trip {which} · from the car\'s odometer', { which: TRIP.show.toUpperCase() })],
  ];
  keepTiles($('tripStats'), 'trip-tile', 'trip-val', 'trip-tsub', tiles);
};

/* ── tick-safe tiles ─────────────────────────────────────────────────
   Trip and Compass run on the 250 ms tick, and EVERY direct child of a
   card carries the `rise` entrance animation (see .view.on in the CSS).
   Both screens used to throw their tiles away and build them again on
   each tick, so the entrance replayed four times a second: the numbers
   never stopped fading in and sliding up. The tiles are built ONCE per
   row count and after that only their text is written, and only when
   it changed, so nothing on either screen moves unless a value did. */
function keepTiles(wrap, tileCls, valCls, subCls, rows) {
  if (!wrap) return;
  if (wrap.childElementCount !== rows.length || wrap.dataset.tile !== tileCls) {
    wrap.innerHTML = '';
    wrap.dataset.tile = tileCls;
    rows.forEach(() => wrap.appendChild(el('div', 'card24 ' + tileCls,
      `<span class="label"></span><span class="${valCls}"></span>` + (subCls ? `<span class="${subCls}"></span>` : ''))));
  }
  rows.forEach((r, i) => {
    const n = wrap.children[i];
    const label = String(r[0]), val = String(r[1]), color = r[2] || '', sub = r[3] == null ? '' : String(r[3]);
    const a = n.children[0], b = n.children[1], c = n.children[2];
    if (a.textContent !== label) a.textContent = label;
    if (b.textContent !== val) b.textContent = val;
    if (n.dataset.c !== color) { n.dataset.c = color; b.style.color = color; }
    if (c) {
      if (c.textContent !== sub) c.textContent = sub;
      if (c.hidden !== !sub) c.hidden = !sub;
    }
  });
}
/* the same idea for a key/value list: `<span>key</span><b>value</b>` per row */
function keepRows(wrap, rowCls, rows) {
  if (!wrap) return;
  if (wrap.childElementCount !== rows.length) {
    wrap.innerHTML = '';
    rows.forEach(() => wrap.appendChild(el('div', rowCls, '<span></span><b class="mono"></b>')));
  }
  rows.forEach((r, i) => {
    const n = wrap.children[i];
    const k = String(r[0]), v = String(r[1]);
    if (n.children[0].textContent !== k) n.children[0].textContent = k;
    if (n.children[1].textContent !== v) n.children[1].textContent = v;
  });
}

/* ═══ COMPASS ═════════════════════════════════════════════════════
   GTA headings run anticlockwise from north; a compass rose runs
   clockwise. Getting that backwards gives you an instrument that is
   right exactly twice per turn, which is the worst kind of wrong. */
const CARDINALS = [N('N'), N('NE'), N('E'), N('SE'), N('S'), N('SW'), N('W'), N('NW')];
/* the rose's rotation is CONTINUOUS. The heading wraps at 360, and the
   ring has a transition on its transform: written as −359° one tick and
   −1° the next, it spun the whole way round in 160 ms every time the car
   crossed north. The angle is unwrapped so every step is the short way. */
const CMP = { rot: null };

SCREEN_RENDER.compass = function renderCompass() {
  const t = S.t; if (!t) return;
  const w = (id, v) => { const n = $(id); if (n && n.textContent !== v) n.textContent = v; };
  const head = ((Number(t.heading) || 0) % 360 + 360) % 360;
  const bearing = (360 - head) % 360;        // clockwise-from-north
  let rot = -bearing;
  if (CMP.rot != null) {
    let d = rot - CMP.rot;
    while (d > 180) d -= 360;
    while (d < -180) d += 360;
    rot = CMP.rot + d;
  }
  CMP.rot = rot;
  const ring = $('cmpRing');
  const tf = 'rotate(' + rot.toFixed(1) + 'deg)';
  if (ring.style.transform !== tf) ring.style.transform = tf;
  const card = CARDINALS[Math.round(bearing / 45) % 8];
  w('cmpDeg', Math.round(bearing) % 360 + '°');
  w('cmpCard', L(card));

  const pitch = Number(t.pitch) || 0, roll = Number(t.roll) || 0;
  w('cmpPitch', (pitch > 0 ? '+' : '') + pitch.toFixed(1) + '°');
  w('cmpRoll', (roll > 0 ? '+' : '') + roll.toFixed(1) + '°');
  const hz = $('cmpHorizon');
  const ht = 'rotate(' + clamp(-roll, -45, 45).toFixed(1) + 'deg) translateY(' + clamp(pitch * 1.6, -34, 34).toFixed(1) + 'px)';
  if (hz.style.transform !== ht) hz.style.transform = ht;
  hz.classList.toggle('warn', Math.abs(roll) > 28);

  const mph = S.units === 'mph';
  keepTiles($('cmpTiles'), 'cmp-tile', 'cmp-val', null, [
    [L('Altitude'), (mph ? Math.round((t.alt || 0) * 3.28084) + ' ft' : Math.round(t.alt || 0) + ' m'), '#00c3d0'],
    [L('Heading'), L(card) + ' · ' + Math.round(bearing) % 360 + '°', '#6155f5'],
    [L('District'), t.district || '—', '#ff9230'],
    [L('Street'), t.street || '—', '#8e8e93'],
  ]);
};

/* the rose ticks are static: built once, then only rotated */
function compassInit() {
  const ring = $('cmpRing');
  if (!ring || ring.childElementCount) return;
  /* rotate about the element's own centre, then push it out along the
     rotated axis — the rose is 300px, so 140 lands the marks just
     inside the rim. The label's second rotation cancels the first so
     the letters stay upright as the rose turns. */
  for (let d = 0; d < 360; d += 5) {
    const tick = el('i', d % 45 === 0 ? 'maj' : (d % 15 === 0 ? 'mid' : ''));
    tick.style.transform = 'rotate(' + d + 'deg) translateY(-140px)';
    ring.appendChild(tick);
  }
  CARDINALS.forEach((c, i) => {
    const s = el('span', i % 2 ? 'sub' : '', c);
    s.setAttribute('data-i18n', c);
    s.style.transform = 'rotate(' + (i * 45) + 'deg) translateY(-112px) rotate(' + (-i * 45) + 'deg)';
    ring.appendChild(s);
  });
}

/* ─── CLIMATE ───────────────────────────────────────────────── */
function saveClimate() { post('climate', S.climate); }
SCREEN_RENDER.climate = function renderClimate() {
  const C = S.climate;
  $('dTemp').textContent = C.driver + '°';
  $('pTemp').textContent = C.pass + '°';
  $('fanVal').textContent = C.fan;
  const fb = $('fanBars');
  fb.innerHTML = '';
  for (let n = 1; n <= 6; n++) {
    const b = el('button', n <= C.fan ? 'on' : '');
    b.onclick = () => { C.fan = n; saveClimate(); renderClimate2(); };
    fb.appendChild(b);
  }
  const toggles = [['ac', L('A/C')], ['sync', L('Sync zones')], ['recirc', L('Recirculate')], ['defrost', L('Defrost')]];
  const tw = $('climToggles');
  tw.innerHTML = '';
  toggles.forEach(([k, label]) => {
    const b = el('button', C[k] ? 'on' : '', esc(label));
    b.onclick = () => { C[k] = !C[k]; saveClimate(); renderClimate2(); };
    tw.appendChild(b);
  });
  const seatRow = (elBars, sub, lvl) => {
    $(sub).textContent = [L('Heating Off'), L('Heating Low'), L('Heating Medium'), L('Heating High')][lvl];
    const w = $(elBars);
    w.innerHTML = '';
    for (let n = 1; n <= 3; n++) w.appendChild(el('span', n <= lvl ? 'on' : ''));
  };
  seatRow('seatLbars', 'seatLsub', C.seatL);
  seatRow('seatRbars', 'seatRsub', C.seatR);
};
function renderClimate2() { SCREEN_RENDER.climate(); renderHome(); }

/* ─── CAMERAS ───────────────────────────────────────────────── */
const CAM_VIEWS = [['front', N('Front')], ['rear', N('Rear')], ['left', N('Left')], ['right', N('Right')], ['top', N('360° Top')]];
SCREEN_RENDER.cameras = function renderCameras() {
  const wrap = $('camTabs');
  wrap.innerHTML = '';
  CAM_VIEWS.forEach(([id, label]) => {
    const b = el('button', S.camView === id ? 'on' : '', esc(L(label)));
    b.onclick = () => { S.camView = id; renderCameras(); };
    wrap.appendChild(b);
  });
  $('camLabel').textContent = S.camView === 'top' ? L('360° Composite') : L({ front: N('Front camera'), rear: N('Rear camera'), left: N('Left camera'), right: N('Right camera') }[S.camView] || (S.camView[0].toUpperCase() + S.camView.slice(1) + ' camera'));
  renderCamerasTick();
};
/* ── parking-sensor beeper ───────────────────────────────────
   The old beeper was a WebAudio oscillator, which is exactly the thing
   CEF keeps suspended (see the audio gate) — that is why the reversing
   camera never made a sound. The tones are now rendered ONCE into small
   PCM WAVs and played through ordinary media elements, the same path
   the navigation voice already uses successfully.

   Cadence follows a real parking sensor: a slow single tone at the edge
   of range, tightening as you close in, and one continuous tone in the
   last 30 cm. Three pitches so you can hear which zone you are in
   without looking at the screen. */
const BEEP_RATE  = 24000;   // Hz — plenty for a sine, keeps the URI small
const BEEP_RANGE = 2.6;     // m — beyond this the sensors stay quiet
const BEEP_SOLID = 0.32;    // m — below this it stops pulsing

function beepWav(freq, ms, attackMs, releaseMs) {
  const n = Math.round(BEEP_RATE * ms / 1000);
  const bytes = new Uint8Array(44 + n * 2);
  const dv = new DataView(bytes.buffer);
  const tag = (o, s) => { for (let i = 0; i < s.length; i++) bytes[o + i] = s.charCodeAt(i); };
  tag(0, 'RIFF'); dv.setUint32(4, 36 + n * 2, true); tag(8, 'WAVEfmt ');
  dv.setUint32(16, 16, true);                 // PCM chunk size
  dv.setUint16(20, 1, true); dv.setUint16(22, 1, true);        // PCM, mono
  dv.setUint32(24, BEEP_RATE, true); dv.setUint32(28, BEEP_RATE * 2, true);
  dv.setUint16(32, 2, true); dv.setUint16(34, 16, true);       // block align, bits
  tag(36, 'data'); dv.setUint32(40, n * 2, true);
  const aN = Math.max(1, Math.round(BEEP_RATE * attackMs / 1000));
  const rN = Math.max(1, Math.round(BEEP_RATE * releaseMs / 1000));
  for (let i = 0; i < n; i++) {
    let env = 1;
    if (i < aN) env = i / aN;                       // no click on attack
    else if (i > n - rN) env = (n - i) / rN;        // and none on release
    const t = i / BEEP_RATE;
    // a touch of second harmonic: a bare sine reads as a hum through a
    // laptop speaker, the overtone is what makes it read as an ALARM
    const s = Math.sin(2 * Math.PI * freq * t) * 0.82
            + Math.sin(4 * Math.PI * freq * t) * 0.18;
    dv.setInt16(44 + i * 2, clamp(s * env, -1, 1) * 30000, true);
  }
  let bin = '';
  for (let i = 0; i < bytes.length; i += 4096) {
    bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 4096));
  }
  return 'data:audio/wav;base64,' + btoa(bin);
}

const BEEP_HZ = { far: 760, near: 980, stop: 1240 };
const BEEP = { src: null, pool: [], i: 0, solid: null, broken: false };
function beepInit() {
  if (BEEP.src) return;
  BEEP.src = {
    far:  beepWav(BEEP_HZ.far, 70, 3, 26),    // > 1.6 m — a calm single note
    near: beepWav(BEEP_HZ.near, 62, 3, 22),   // 0.8 – 1.6 m
    stop: beepWav(BEEP_HZ.stop, 55, 2, 16),   // < 0.8 m — sharp
  };
  for (let i = 0; i < 4; i++) {
    const e = new Audio();
    // if this build of CEF will not take a data: URI, stop trying and fall
    // back to the oscillator — a parking alarm may not fail quietly twice
    e.addEventListener('error', () => { BEEP.broken = true; });
    BEEP.pool.push(e);                                       // overlap headroom
  }
  BEEP.solid = new Audio();
  BEEP.solid.addEventListener('error', () => { BEEP.broken = true; });
  // 250 ms at 1240 Hz is exactly 310 cycles, so the loop point lands on a
  // zero crossing and the continuous tone does not tick once a loop
  BEEP.solid.src = beepWav(BEEP_HZ.stop, 250, 1, 1);
  BEEP.solid.loop = true;
}
/* last-resort beeper: only used if the media elements were refused */
function beepOsc(freq, vol, ms) {
  const ctx = audioCtx();
  if (!ctx || !audioGraphReady()) return;
  try {
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.frequency.value = freq;
    o.connect(g); g.connect(ctx.destination);
    const t = ctx.currentTime;
    g.gain.setValueAtTime(clamp(vol, 0.001, 1), t);
    g.gain.exponentialRampToValueAtTime(0.001, t + ms / 1000);
    o.start(t); o.stop(t + ms / 1000 + 0.02);
  } catch (e) { /* nothing left to try */ }
}
function beepPulse(kind, vol) {
  beepInit();
  if (BEEP.broken) return beepOsc(BEEP_HZ[kind], vol, 70);
  const e = BEEP.pool[BEEP.i++ % BEEP.pool.length];
  try {
    if (e.dataset.kind !== kind) { e.dataset.kind = kind; e.src = BEEP.src[kind]; }
    e.currentTime = 0;
    e.volume = clamp(vol, 0, 1);
    playEl(e);
  } catch (err) { /* ignore */ }
}
function beepSolidOn(vol) {
  beepInit();
  // the oscillator fallback cannot hold a tone across ticks, so it pulses
  // fast instead — still unmistakably "stop". Rate-limited, or the 30 ms
  // loop would stack eighty overlapping oscillators a second.
  if (BEEP.broken) {
    const now = performance.now();
    if (now < (BEEP.oscNext || 0)) return;
    BEEP.oscNext = now + 80;
    return beepOsc(BEEP_HZ.stop, vol, 90);
  }
  try {
    BEEP.solid.volume = clamp(vol, 0, 1);
    if (BEEP.solid.paused) playEl(BEEP.solid);
  } catch (e) { /* ignore */ }
}
function beepSolidOff() {
  if (!BEEP.solid || BEEP.solid.paused) return;
  try { BEEP.solid.pause(); BEEP.solid.currentTime = 0; } catch (e) { }
  AU.pending.delete(BEEP.solid);
}

let camMinD = 99, beepNext = 0;
setInterval(() => {
  const live = S.open && (S.camOverlay || S.app === 'cameras') && !!S.t;
  const d = camMinD;
  if (!live || !(d <= BEEP_RANGE)) { beepSolidOff(); return; }
  // a proximity alarm is not music: turning the stereo down must not mute it
  const vol = clamp(0.4 + (S.vol / 100) * 0.35, 0, 1);
  if (d <= BEEP_SOLID) { beepSolidOn(vol); return; }
  beepSolidOff();
  const now = performance.now();
  if (now < beepNext) return;
  beepPulse(d < 0.8 ? 'stop' : d < 1.6 ? 'near' : 'far', vol);
  // ~1 Hz at the edge of range, ~12 Hz just before it goes solid
  beepNext = now + clamp(80 + (d - BEEP_SOLID) * 420, 80, 1000);
}, 30);
function renderCamerasTick() {
  const t = S.t; if (!t || S.app !== 'cameras') return;
  const sen = t.sensors || {};
  $('camMeta').textContent = `${pad2(t.clockH)}:${pad2(t.clockM)} · ${speedVal(t.speed)} ${S.units} · ${t.gear}`;
  const steer = clamp((t.steer || 0) / 40 * 100, -100, 100);
  $('camSteer').value = steer;
  $('guideL').setAttribute('d', `M250 400 Q${250 + steer * 0.55} 300 ${300 + steer * 0.95} 196`);
  $('guideR').setAttribute('d', `M450 400 Q${450 + steer * 0.55} 300 ${400 + steer * 0.95} 196`);
  const map = { front: sen.front, rear: sen.rear, left: sen.left, right: sen.right };
  const near = S.camView === 'top'
    ? Math.min(sen.front ?? 5, sen.rear ?? 5, sen.left ?? 5, sen.right ?? 5)
    : (map[S.camView] ?? 5);
  const nv = $('camNearest');
  nv.textContent = near >= 4.95 ? '> 5.0 m' : near.toFixed(1) + ' m';
  nv.classList.toggle('close', near < 1.2);

  const rows = [[L('Front'), sen.front], [L('Rear'), sen.rear], [L('Left'), sen.left], [L('Right'), sen.right]];
  const list = $('sensorsList');
  list.innerHTML = '';
  let minD = 5;
  rows.forEach(([p, dv]) => {
    const dvv = dv == null ? 5 : dv;
    minD = Math.min(minD, dvv);
    const c = dvv < 1 ? '#ff4245' : dvv < 2 ? '#ff9230' : '#34c759';
    const w = clamp(dvv / 4 * 100, 4, 100);
    list.appendChild(el('div', 'sensor-row',
      `<div class="hd"><span>${esc(p)}</span><span class="mono" style="color:${c}">${dvv >= 4.95 ? '—' : dvv.toFixed(1) + ' m'}</span></div><div class="bar"><div style="width:${w}%;background:${c}"></div></div>`));
  });
  const alert = $('proxAlert');
  if (minD < 1.0) {
    alert.className = 'cam-alert warn';
    alert.textContent = L('Obstacle at {d} m. Brake assist armed.', { d: minD.toFixed(1) });
  } else {
    alert.className = 'cam-alert';
    alert.textContent = L('All clear. No obstacles within range.');
  }
  camMinD = near;   // beep follows the SELECTED camera (rear view = rear sensor)
}

/* fullscreen reversing overlay.
   Nothing here is guessed: the client projects real ground points through the
   live camera and sends them as normalised screen coords (0…1000 on both
   axes, message 'cg' at ~30 Hz). We only join the dots. That is why the
   0.5 / 1.0 / 2.0 m arcs now actually sit at 0.5 / 1.0 / 2.0 m, the rails
   follow the arc the car will really sweep, and the red profile traces the
   obstacle the bumper sensors are seeing — a low wall included. */
let ovGuideAt = 0, ovLabelEls = null;

function ovLabels() {
  if (ovLabelEls) return ovLabelEls;
  const host = $('ovLabels');
  ovLabelEls = ['near', 'mid', 'far'].map(k => {
    const s = el('span', 'ov-lb ' + k, '');
    s.style.display = 'none';
    host.appendChild(s);
    return s;
  });
  return ovLabelEls;
}
function toPts(a) {
  const p = [];
  if (!Array.isArray(a)) return p;
  for (let i = 0; i + 1 < a.length; i += 2) p.push([a[i], a[i + 1]]);
  return p;
}
/* rail samples arrive as x, y, distance-in-metres triples so the colour
   of every segment is the real distance it covers, not a guess from
   where it happens to sit on screen */
function toPts3(a) {
  const p = [];
  if (!Array.isArray(a)) return p;
  for (let i = 0; i + 2 < a.length; i += 3) p.push([a[i], a[i + 1], a[i + 2]]);
  return p;
}
/* midpoint quadratics: turns the sampled points into one clean curve */
function smooth(pts) {
  if (pts.length < 2) return '';
  let d = `M${pts[0][0]} ${pts[0][1]}`;
  for (let i = 1; i < pts.length - 1; i++) {
    const mx = (pts[i][0] + pts[i + 1][0]) / 2, my = (pts[i][1] + pts[i + 1][1]) / 2;
    d += ` Q${pts[i][0]} ${pts[i][1]} ${mx} ${my}`;
  }
  const e = pts[pts.length - 1];
  return d + ` L${e[0]} ${e[1]}`;
}
const smoothBody = pts => smooth(pts).replace(/^M/, 'L');

/* the client reports 4.0 m as "nothing in reach" — the probes do not look
   further, so anything above that is a clear road, not a measurement */
const SENSOR_CLEAR = 4.0;
function setOvDist(d) {
  camMinD = d;
  const c = d < 1 ? '#ff4245' : d < 2 ? '#ff9230' : '#34c759';
  $('ovDist').textContent = d >= SENSOR_CLEAR - 0.05 ? L('clear') : d.toFixed(1) + ' m';
  $('ovDist').style.color = c;
  $('ovBarFill').style.width = clamp(d / 3 * 100, 4, 100) + '%';
  $('ovBarFill').style.background = c;
}
const GUIDE_IDS = [
  'ovLsh', 'ovRsh', 'ovL0', 'ovL1', 'ovL2', 'ovR0', 'ovR1', 'ovR2',
  'ovFill', 'ovB0', 'ovB1', 'ovB2',
];
function clearGuides() {
  GUIDE_IDS.forEach(id => { const n = $(id); if (n) n.setAttribute('d', ''); });
  ovLabels().forEach(s => { s.style.display = 'none'; });
  const ob = $('ovObsLb'); if (ob) ob.style.display = 'none';
}

/* Rails are drawn in three zones, exactly like a factory reversing
   camera: red for the first 0.6 m behind the bumper, amber to 1.5 m,
   green beyond. The split is on the MEASURED distance carried by each
   sample, so it stays honest when the camera is looking down a slope or
   the rails curve away under steering.
   The boundary sample belongs to both runs, otherwise the colours would
   be separated by a one-segment gap. */
function railZones(pts) {
  const out = ['', '', ''];
  if (pts.length < 2) return out;
  const zone = d => (d <= 0.6 ? 0 : d <= 1.5 ? 1 : 2);
  let cur = zone(pts[0][2]), run = [pts[0]];
  for (let i = 1; i < pts.length; i++) {
    const z = zone(pts[i][2]);
    run.push(pts[i]);
    if (z !== cur) { out[cur] += ' ' + smooth(run); run = [pts[i]]; cur = z; }
  }
  if (run.length >= 2) out[cur] += ' ' + smooth(run);
  return out;
}

function drawGuides(m) {
  ovGuideAt = performance.now();
  const L = toPts3(m.r1), R = toPts3(m.r2);
  // a dark stroke under the coloured one: without it the guides vanish
  // against pale tarmac and disappear completely against snow or sand
  $('ovLsh').setAttribute('d', smooth(L));
  $('ovRsh').setAttribute('d', smooth(R));
  const lz = railZones(L), rz = railZones(R);
  for (let i = 0; i < 3; i++) {
    $('ovL' + i).setAttribute('d', lz[i]);
    $('ovR' + i).setAttribute('d', rz[i]);
  }
  $('ovFill').setAttribute('d',
    (L.length > 1 && R.length > 1) ? `${smooth(L)} ${smoothBody(R.slice().reverse())} Z` : '');

  const ids = ['ovB0', 'ovB1', 'ovB2'];
  ids.forEach(id => $(id).setAttribute('d', ''));
  const labs = ovLabels();
  labs.forEach(s => { s.style.display = 'none'; });
  (Array.isArray(m.b) ? m.b : []).forEach(band => {
    const i = band.m <= 0.6 ? 0 : band.m <= 1.4 ? 1 : 2;
    const pts = toPts(band.p);
    if (pts.length < 2) return;
    $(ids[i]).setAttribute('d', smooth(pts));
    // a rear-facing camera is not mirrored, so the car's LEFT lands on the
    // right of the frame: hang the chip off whichever end is leftmost
    const e = pts[pts.length - 1];
    const anchor = pts[0][0] <= e[0] ? pts[0] : e;
    const s = labs[i];
    s.textContent = band.m.toFixed(1);
    s.style.left = (anchor[0] / 10) + '%';
    s.style.top = (anchor[1] / 10) + '%';
    s.style.display = '';
  });

  /* The measured obstacle, traced flat on the ground where the bumper
     sensors say it stands — one run per unbroken stretch of columns, so
     a gap in the wall stays a gap. The old version extruded a solid red
     wall and blacked out half the frame; a line on the ground says the
     same thing and leaves the view clear. */
  const lb = $('ovObsLb');
  const obs = m.ob;
  const runs = (obs && Array.isArray(obs.s) ? obs.s : []).map(toPts).filter(p => p.length >= 2);
  if (runs.length) {
    const hot = obs.m < 0.6;
    if (lb) {
      // hang the read-out off the nearest point of the whole profile —
      // that is the one the driver is about to touch
      let anchor = null;
      runs.forEach(p => p.forEach(q => { if (!anchor || q[1] > anchor[1]) anchor = q; }));
      lb.textContent = obs.m.toFixed(2) + ' m';
      lb.style.color = hot ? '#ff8a8a' : '#ffc46b';
      lb.style.left = (anchor[0] / 10) + '%';
      lb.style.top = (anchor[1] / 10) + '%';
      lb.style.display = '';
    }
  } else if (lb) {
    lb.style.display = 'none';
  }

  if (typeof m.d === 'number') setOvDist(m.d);
  if (typeof m.st === 'number') $('ovSteerDot').style.left = (50 - m.st * 44) + '%';
}
function updateCamOv(t) {
  $('ovMeta').textContent = `${speedVal(t.speed)} ${S.units} · ${t.gear}`;
  $('ovGear').textContent = t.gear;
  // 'cg' carries a far fresher distance (30 Hz vs 4 Hz); telemetry is only
  // the fallback for views that get no projected guides at all
  if (performance.now() - ovGuideAt < 400) return;
  clearGuides();
  const sen = t.sensors || {};
  const rearView = S.camOvView === 'rear' || !S.camOvView;
  const raw = rearView ? sen.rear : sen.front;
  setOvDist(raw == null ? 5 : raw);
  $('ovSteerDot').style.left = (50 - clamp((t.steer || 0) / 40, -1, 1) * 44) + '%';
}

/* ─── AUTOPARK ──────────────────────────────────────────────── */
function renderPark() {
  $('apScan').classList.toggle('on', S.parkStage === 0);
  $('apManual').classList.toggle('on', S.parkStage === 0 && S.features.autopark && S.features.driver);
  $('apSpots').classList.toggle('on', S.parkStage === 1);
  $('apRun').classList.toggle('on', S.parkStage >= 2);
  $('apStatus').textContent = [L('Ready to scan'), L('{n} space(s) found', { n: S.spots.length }), L('Manoeuvring…'), L('✓ Parked. Handbrake on.')][S.parkStage] || '';
  $('apRunLbl').textContent = S.parkStage === 3 ? L('✓ Parking complete. Handbrake applied.') : L('Manoeuvre in progress');
  $('apCancel').textContent = S.parkStage === 3 ? L('Done') : L('Cancel and take over');
  $('apRunFill').style.width = S.parkPct + '%';
  $('apCar').classList.toggle('parked', S.parkStage === 3);
  if (!S.features.autopark || !S.features.driver) {
    $('apScan').disabled = true;
    $('apScan').textContent = S.features.driver ? L('Autopark disabled') : L('Driver only');
  }
}
SCREEN_RENDER.autopark = renderPark;

/* ─── DIAGNOSTICS ───────────────────────────────────────────── */
SCREEN_RENDER.diag = function renderDiag() {
  const t = S.t; if (!t) return;
  const gauges = [
    [L('Fuel'), Math.round(t.fuel), t.fuel < 20 ? '#ff4245' : '#34c759'],
    [L('Engine'), clamp(t.engineHealth, 0, 100), t.engineHealth < 40 ? '#ff4245' : t.engineHealth < 70 ? '#ff9230' : '#34c759'],
    [L('Tank'), clamp(t.tankHealth, 0, 100), t.tankHealth < 50 ? '#ff9230' : '#34c759'],
    [L('Body'), clamp(t.bodyHealth, 0, 100), t.bodyHealth < 40 ? '#ff4245' : t.bodyHealth < 70 ? '#ff9230' : '#34c759'],
    [L('Tyres'), t.tyres, t.tyres < 84 ? '#ff4245' : '#34c759'],
    [L('Clean'), clamp(100 - t.dirt, 0, 100), t.dirt > 60 ? '#ff9230' : '#34c759'],
  ];
  const gw = $('dgGauges');
  gw.innerHTML = '';
  gauges.forEach(([n, v, c]) => {
    gw.appendChild(el('div', 'dg-gauge',
      `<span class="n">${esc(n)}</span><span class="v mono" style="color:${c}">${v}%</span><span class="bar"><span style="width:${v}%;background:${c}"></span></span>`));
  });
  const stat = (v, worn, dmg) => v < 40 ? [dmg, '#ff4245'] : v < 75 ? [worn, '#ff9230'] : [L('Intact'), '#34c759'];
  const parts = [
    [L('Engine block'), ...stat(t.engineHealth, L('Running rough'), L('Damaged'))],
    [L('Bodywork'), ...stat(t.bodyHealth, L('Scuffed'), L('Dented'))],
    [L('Fuel tank'), ...stat(t.tankHealth, L('Worn'), L('Leaking'))],
    [L('Tyres'), t.tyres < 100 ? L('Burst tyre') : L('Intact'), t.tyres < 100 ? '#ff4245' : '#34c759'],
    [L('Windshield'), ...stat(t.bodyHealth + 10, L('Chipped'), L('Cracked'))],
    [L('Transmission'), ...stat(t.engineHealth + 10, L('Worn'), L('Slipping'))],
  ];
  const pw = $('dgParts');
  pw.innerHTML = '';
  parts.forEach(([n, v, c]) => {
    pw.appendChild(el('div', 'dg-part',
      `<span class="led" style="background:${c}"></span><span class="n">${esc(n)}</span><span class="v" style="color:${c}">${esc(v)}</span>`));
  });
  renderOdometer(Number(t.odo) || 0);
  $('dgOdoPlate').textContent = L('diag.totalFor', { plate: S.veh.plate || '—' });
  /* ⚠ THE SAME Trip A AS THE TRIP COMPUTER, not a second one that looks
     like it. This used to be the client's session trip minus a zero of
     its own, so resetting here left the Trip Computer's A untouched and
     the unit showed two different "Trip A" figures at the same time. */
  const tripKm = Math.max(0, TRIP.a.dist);
  const du = S.units === 'mph' ? 'mi' : 'km';
  $('dgTrip').textContent = (S.units === 'mph' ? tripKm * 0.621371 : tripKm).toFixed(1) + ' ' + du;
  $('dgAvg').textContent = (8.4 + (100 - clamp(t.engineHealth, 0, 100)) / 18).toFixed(1) + ' L/100km';
  $('dgSpeed').textContent = speedVal(t.speed) + ' ' + S.units;
};

/* ═══ THE ODOMETER ═════════════════════════════════════════════════
   Cluster digits, one cell each, leading zeros greyed the way a real
   instrument shows them. The client keeps the count per PLATE in KVP
   (see the odometer thread in client/main.lua), so this is how far
   THIS car has been driven and not a session counter.

   ⚠ IT UPDATES IN PLACE. renderDiag() runs off the 250ms telemetry
   tick, and rebuilding seven nodes four times a second is the same
   flicker the quick toggles had — worse here, because a digit that is
   destroyed and recreated cannot be read while it is happening. The
   cells are built once and only a digit whose VALUE changed is
   written, which at 50 km/h is the last one, twice a second. */
function renderOdometer(km) {
  const wrap = $('dgOdo');
  if (!wrap) return;
  const mi = S.units === 'mph';
  const val = Math.max(0, mi ? km * 0.621371 : km);
  const whole = Math.floor(val);
  /* six whole digits is 999,999 km — more than any car on any server
     will ever see, and it keeps the cell count fixed so the row never
     changes width as the number grows */
  const digits = String(Math.min(whole, 999999)).padStart(6, '0').split('');
  const cells = digits.concat([String(Math.floor((val - whole) * 10))]);

  if (wrap.childElementCount !== cells.length) {
    wrap.innerHTML = '';
    cells.forEach((c, i) => {
      /* the tenths cell is the odd one out on a real cluster: white on
         dark rather than dark on light, and it carries the point */
      wrap.appendChild(el('span', i === cells.length - 1 ? 'odo-d odo-dec' : 'odo-d', c));
    });
  }
  Array.prototype.forEach.call(wrap.children, (n, i) => {
    if (n.textContent !== cells[i]) n.textContent = cells[i];
    /* dim the leading zeros, but never the last whole digit — "000000"
       has to read as zero, not as an empty instrument */
    const lead = i < 5 && cells.slice(0, i + 1).every(c => c === '0');
    n.classList.toggle('lead', lead);
  });
  const u = $('dgOdoUnit');
  if (u) u.textContent = mi ? L('MILES') : 'KM';
}

/* ─── TUNING ────────────────────────────────────────────────── */
const NEON_COLORS = ['#0088FF', '#ff375f', '#34c759', '#ff9230', '#db34f2', '#00c3d0'];
const PAINT_COLORS = ['#1c1c1e', '#e5e7eb', '#7f1d1d', '#14532d', '#1e3a8a', '#ff9230'];
SCREEN_RENDER.tuning = function renderTuning() {
  $('suspVal').textContent = S.susp + '%';
  $('stiffVal').textContent = S.stiff + '%';
  $('suspSlider').value = S.susp;
  $('stiffSlider').value = S.stiff;
  const exh = $('exhaustBtns');
  exh.innerHTML = '';
  [['stock', L('Stock')], ['sport', L('Sport')], ['race', L('Race')]].forEach(([id, label]) => {
    const b = el('button', S.exhaust === id ? 'on' : '', esc(label));
    b.onclick = () => { S.exhaust = id; post('exhaust', { id }); renderTuning(); };
    exh.appendChild(b);
  });
  const ns = $('neonSwatches');
  ns.innerHTML = '';
  NEON_COLORS.forEach(c => {
    const b = el('button', S.neonPick === c ? 'on' : '');
    b.style.background = c;
    b.onclick = () => { S.neonPick = c; post('neon', { color: c }); renderTuning(); };
    ns.appendChild(b);
  });
  const off = el('button', S.neonPick === 'off' ? 'on' : '');
  off.style.background = 'var(--sunk)';
  off.title = L('Off');
  off.onclick = () => { S.neonPick = 'off'; post('neon', { color: 'off' }); renderTuning(); };
  ns.appendChild(off);
  const ps = $('paintSwatches');
  ps.innerHTML = '';
  PAINT_COLORS.forEach(c => {
    const b = el('button', S.paintPick === c ? 'on' : '');
    b.style.background = c;
    b.onclick = () => { S.paintPick = c; post('paint', { color: c }); renderTuning(); };
    ps.appendChild(b);
  });
  const prev = $('tuCarPrev');
  prev.style.background = S.paintPick || paintHex(S.t && S.t.paint);
  const glow = S.neonPick && S.neonPick !== 'off' ? S.neonPick : (S.t && S.t.neon && S.t.neon.on ? `rgb(${S.t.neon.r},${S.t.neon.g},${S.t.neon.b})` : null);
  prev.style.boxShadow = glow ? `0 0 60px 10px ${glow}88` : 'none';
};

/* ⚠ GARAGE AND DASHCAM ARE GONE, ON PURPOSE.
   Garage duplicated whatever garage resource the server already runs, and
   read a `player_vehicles` table this resource has no business owning.
   Dashcam recorded nothing — it logged body damage into a fake clip list
   with a made-up duration and a "storage used" bar computed from the count.
   Both are removed end to end: registry entry, screen, renderer, NUI
   message, client callbacks and the collision-logging thread. */

/* ─── WEATHER ───────────────────────────────────────────────── */
/* ═══ WEATHER ═════════════════════════════════════════════════════
   ⚠ THREE THINGS WERE WRONG AND ALL OF THEM SHOWED.
   1. It ran on the tick and rebuilt both cards four times a second, and
      every child of a card carries the `rise` entrance — so the bars and
      the rows never stopped fading in. Now it only rebuilds when the
      HOUR, the temperature or the weather changes (WX.key).
   2. The bars were scaled on an absolute rule, (temp + 8) × 4 px, capped
      at 130: anything above 24° was a full-height slab, so on a warm day
      eight identical blocks stood in a row. They are scaled against the
      eight-hour range now, so the shape of the day is visible.
   3. The five-day list used the PC's weekday and a fixed 8° spread, so
      every row had the same little bar. It runs on the GAME date, with a
      forecast seeded from it (stable across opens, different across
      days), drawn on one shared scale like a real weather app. */
const WX = { key: '' };
const WX_WIND = { Clear: 8, Sunny: 8, Cloud: 12, Cloudy: 12, Overcast: 14, Fog: 5, Rain: 22, Storm: 38, Snow: 16 };
function wxSeed(n) { let x = (n * 9301 + 49297) % 233280; return () => { x = (x * 9301 + 49297) % 233280; return x / 233280; }; }
function wxIcon(cond, h) {
  const c = String(cond || '').toLowerCase();
  if (c.includes('rain') || c.includes('storm') || c.includes('snow')) return '#i-weather';
  if (h != null && (h < 6 || h >= 20)) return '#i-moon';
  if (c.includes('cloud') || c.includes('overcast') || c.includes('fog')) return '#i-weather';
  return '#i-sun';
}
SCREEN_RENDER.weather = function renderWeather() {
  const t = S.t; if (!t) return;
  const cond = t.weather || 'Clear';
  const temp = Math.round(Number(t.temp) || 0);
  const wind = WX_WIND[cond] || 10;
  const feels = temp + (wind >= 20 ? -2 : 1);
  const w = (id, v) => { const n = $(id); if (n && n.textContent !== v) n.textContent = v; };
  w('weTemp', temp + '°');
  w('weCond', L(cond));
  w('weSub', L('{district} · feels like {feels}° · wind {wind} km/h', { district: t.district || '—', feels, wind }));
  const c = cond.toLowerCase();
  w('weAdvisory', c.includes('rain') || c.includes('storm') ? L('Wet roads. Grip advisory in effect for highway routes.')
    : c.includes('fog') ? L('Low visibility. Keep your distance and dip the lights.')
    : c.includes('snow') ? L('Snow on the roads. Expect reduced grip everywhere.')
    : L('No weather advisories for your routes right now'));

  const key = [t.clockH, temp, cond, t.year, t.month, t.day, LOC].join('|');
  if (WX.key === key) return;
  WX.key = key;

  /* the next eight hours: a day curve anchored on the temperature NOW,
     so the first bar continues from the big number instead of jumping */
  const h0 = Number(t.clockH) || 0;
  const curve = h => Math.sin((h - 14) / 24 * Math.PI * 2) * 4.5;
  const hours = [];
  for (let i = 0; i < 8; i++) {
    const h = (h0 + 1 + i) % 24;
    hours.push({ h, v: Math.round(temp + curve(h) - curve(h0)) });
  }
  const lo = Math.min(...hours.map(x => x.v)), hi = Math.max(...hours.map(x => x.v));
  const span = Math.max(4, hi - lo);
  const hw = $('weHourly');
  hw.innerHTML = '';
  hours.forEach(x => {
    const px = Math.round(26 + (x.v - lo) / span * 84);
    hw.appendChild(el('div', 'we-hour',
      `<span class="v mono">${x.v}°</span><svg class="ic" width="16" height="16"><use href="${wxIcon(cond, x.h)}"/></svg>` +
      `<span class="bar" style="height:${px}px"></span><span class="t mono">${pad2(x.h)}:00</span>`));
  });

  /* five days on the game calendar. Today is the real weather; the rest
     is a forecast seeded from the date so it is stable while you look
     at it and different tomorrow. One shared scale for all the ranges. */
  const DOW = [L('Sun'), L('Mon'), L('Tue'), L('Wed'), L('Thu'), L('Fri'), L('Sat')];
  const y = t.year != null ? t.year : new Date().getFullYear();
  const m = t.month != null ? t.month : new Date().getMonth();
  const d = t.day != null ? t.day : new Date().getDate();
  const base = new Date(y, m, d);
  const CONDS = ['Clear', 'Clear', 'Cloud', 'Cloud', 'Rain', 'Clear', 'Fog', 'Storm'];
  const days = [];
  for (let i = 0; i < 5; i++) {
    const day = new Date(base.getTime() + i * 86400000);
    const rnd = wxSeed(day.getFullYear() * 400 + day.getMonth() * 31 + day.getDate());
    const drift = Math.round((rnd() - 0.5) * 10);
    const dhi = i === 0 ? Math.max(temp, temp + 2) : temp + drift + 2;
    const dlo = dhi - (6 + Math.round(rnd() * 5));
    days.push({ n: i === 0 ? L('Today') : DOW[day.getDay()], c: i === 0 ? cond : CONDS[Math.floor(rnd() * CONDS.length)], hi: dhi, lo: dlo });
  }
  const wlo = Math.min(...days.map(x => x.lo)), whi = Math.max(...days.map(x => x.hi));
  const wspan = Math.max(6, whi - wlo);
  const dw = $('weDaily');
  dw.innerHTML = '';
  days.forEach(x => {
    const left = Math.round((x.lo - wlo) / wspan * 100), width = Math.max(6, Math.round((x.hi - x.lo) / wspan * 100));
    dw.appendChild(el('div', 'we-day',
      `<span class="d">${esc(x.n)}</span><svg class="ic" width="16" height="16"><use href="${wxIcon(x.c, 12)}"/></svg><span class="c">${esc(L(x.c))}</span>` +
      `<span class="lo mono">${x.lo}°</span><span class="track"><i style="left:${left}%;width:${width}%"></i></span><span class="hi mono">${x.hi}°</span>`));
  });
};

/* ═══ CALENDAR ════════════════════════════════════════════════════
   ⚠ FIVE THINGS WERE WRONG WITH IT AND FOUR OF THEM WERE INVISIBLE.

   1. THE WRONG DATE ENTIRELY. The grid was built from `new Date()` —
      the player's own PC clock — while every other clock in the unit
      (the topbar, the status pill, the weather) runs on the GAME
      clock. A driver could be looking at midnight in Los Santos and
      a calendar sitting on a Tuesday afternoon in March. The client
      now sends day/month/year on the telemetry tick and this reads
      that; the PC clock is only the fallback for the first frame,
      before any tick has arrived.

   2. THE DOTS WERE A LIE. `const dotDays = [7, 12, 18, 25, …]` —
      hardcoded. The 7th, 12th, 18th and 25th of every month, for
      ever, on every server, had an event dot under them, and no real
      entry ever put one anywhere else.

   3. THE LAST DAYS OF SOME MONTHS DID NOT EXIST. The grid was 35
      cells. A 31-day month starting on a Saturday needs offset 5 +
      31 = 36, so the 31st was simply not drawn. It is 42 cells now
      (6 rows), which is the only count no month can overflow.

   4. THE RIGHT-HAND PANE SAID "Today" AND MEANT "always". It listed
      Config.Events, which carry a time and no date, so the same four
      lines showed under every day of every month.

   5. NOTHING COULD BE ADDED. It was a picture of a calendar.

   Now: Config.Events is treated as what it actually is — a DAILY
   agenda, the recurring shape of the character's day — and it is
   labelled as such. Anything the driver types is a real dated entry,
   kept per-character next to the notes. Days are selectable, dots
   count real entries, and the month can be paged. */
const CA_MONTHS = [N('January'), N('February'), N('March'), N('April'), N('May'), N('June'),
                   N('July'), N('August'), N('September'), N('October'), N('November'), N('December')];
const CA_DOW = [N('Sun'), N('Mon'), N('Tue'), N('Wed'), N('Thu'), N('Fri'), N('Sat')];
const CA_REPEATS = [['', N('Once')], ['daily', N('Every day')], ['weekdays', N('Weekdays')], ['weekly', N('Every week')]];
const CA_REMIND = [[-1, N('No reminder')], [0, N('At the time')], [5, N('5 min before')], [15, N('15 min before')], [30, N('30 min before')]];
const CA_COLORS = ['#0088FF', '#34c759', '#ff9230', '#ff4245', '#db34f2', '#00c3d0'];
/* {y,m} shown · 'YYYY-MM-DD' selected · the entry being edited, if any */
const CA = { view: null, sel: null, edit: null, draft: null };

const caKey = (y, m, d) => `${y}-${pad2(m + 1)}-${pad2(d)}`;
const caParts = key => { const p = String(key).split('-').map(Number); return { y: p[0], m: p[1] - 1, d: p[2] }; };
/* weekday maths only — Date is never asked what day it is, because the
   answer that matters is Los Santos's and it comes down the tick */
const caDow = key => { const p = caParts(key); return new Date(p.y, p.m, p.d).getDay(); };
/* the in-game date, with the real one only as a first-frame fallback */
function caToday() {
  const t = S.t;
  if (t && t.day != null && t.month != null && t.year != null) {
    return { y: t.year, m: t.month, d: t.day };
  }
  const n = new Date();
  return { y: n.getFullYear(), m: n.getMonth(), d: n.getDate() };
}
const caTodayKey = () => { const t = caToday(); return caKey(t.y, t.m, t.d); };
const saveCal = () => { try { localStorage.setItem('cp_cal', JSON.stringify(S.cal || {})); } catch (e) { } };
/* every stored entry gets an id, so an edit can find the one row it
   means rather than matching on object identity through a re-render */
let caSeq = 0;
const caId = () => 'e' + (Date.now().toString(36)) + (++caSeq).toString(36);

/* ⚠ A REPEATING ENTRY IS STORED ONCE, ON THE DAY IT STARTS, and
   PROJECTED onto every later day it falls on. Writing a copy into all
   365 days would be the other way to do it and it is the wrong one: an
   edit would then have to find and rewrite 365 rows, and "every day"
   would quietly stop being true at the end of the year. */
function caOccursOn(startKey, e, key) {
  if (startKey === key) return true;
  if (!e.rep) return false;
  if (key < startKey) return false;                       // ISO dates compare as strings
  if (e.rep === 'daily') return true;
  if (e.rep === 'weekdays') { const d = caDow(key); return d >= 1 && d <= 5; }
  if (e.rep === 'weekly') return caDow(key) === caDow(startKey);
  return false;
}
/* entries for one day = the recurring config agenda + everything written
   that lands on it, each carrying where it is really stored */
function caEntries(key) {
  const out = [];
  Object.keys(S.cal || {}).forEach(k => {
    (S.cal[k] || []).forEach(e => {
      if (caOccursOn(k, e, key)) out.push(Object.assign({}, e, { key: k, own: true, moved: k !== key }));
    });
  });
  const daily = (S.events || []).map(e => ({ t: e.t, n: e.n, w: e.w, c: e.c, daily: true }));
  return daily.concat(out).sort((a, b) => String(a.t).localeCompare(String(b.t)));
}
/* the next few days that actually have something on them */
function caUpcoming(fromKey, days, max) {
  const p = caParts(fromKey);
  const now = S.t ? pad2(S.t.clockH || 0) + ':' + pad2(S.t.clockM || 0) : '00:00';
  const out = [];
  for (let i = 0; i < days && out.length < max; i++) {
    const d = new Date(p.y, p.m, p.d + i);
    const key = caKey(d.getFullYear(), d.getMonth(), d.getDate());
    caEntries(key).forEach(e => {
      if (out.length >= max) return;
      if (i === 0 && e.t <= now) return;                  // today's past is not "coming up"
      out.push(Object.assign({}, e, { on: key, inDays: i }));
    });
  }
  return out;
}

/* ═══ REMINDERS ═══════════════════════════════════════════════════
   A calendar that never speaks is a picture of a calendar. This one
   watches the GAME clock — the same clock the entries are written
   against — and raises the entry through the unit's ordinary notify
   pipeline when it comes due.

   ⚠ IT RUNS OFF BOTH TICKS. The full telemetry tick only exists while
   the tablet is OPEN, which is exactly when a driver does not need to
   be told; the closed-tablet tick now carries the clock too (see the
   `nav` branch in client/main.lua), so a reminder still arrives while
   you are driving with the unit shut, which is the whole point.

   Fired reminders are remembered per day + entry + lead, so a minute
   that lasts several ticks raises one notification and not twenty. */
const CA_RING = { day: null, fired: {} };
function caReminderTick(y, m, d, hh, mm) {
  if (!isFinite(y) || !isFinite(hh)) return;
  const key = caKey(y, m, d);
  if (CA_RING.day !== key) { CA_RING.day = key; CA_RING.fired = {}; }
  const nowMin = hh * 60 + mm;
  caEntries(key).forEach((e, i) => {
    const lead = e.rem == null ? -1 : Number(e.rem);
    if (lead < 0) return;                                  // off, and off by default for the agenda
    const t = String(e.t || '').split(':');
    const at = Number(t[0]) * 60 + Number(t[1] || 0);
    if (!isFinite(at)) return;
    const due = at - lead;
    /* only forwards, and only within a minute of the moment: a driver
       who gets in at 14:30 is not owed every reminder since midnight */
    if (nowMin < due || nowMin > due + 1) return;
    const id = (e.id || e.n + i) + '@' + lead;
    if (CA_RING.fired[id]) return;
    CA_RING.fired[id] = true;
    say(lead > 0 ? L('{name} in {n} min · {time}', { name: e.n, n: lead, time: e.t }) : L('{name} · now', { name: e.n }), 'inform');
  });
}

/* a saved place whose name matches what the driver typed in "where" —
   this is what turns an entry into something the car can act on */
function caPlace(where) {
  const w = String(where || '').trim().toLowerCase();
  if (w.length < 3) return null;
  const hit = (S.places || []).find(p => String(p.n || '').toLowerCase() === w)
    || (S.places || []).find(p => String(p.n || '').toLowerCase().indexOf(w) === 0);
  return hit || null;
}

SCREEN_RENDER.calendar = function renderCalendar() {
  const today = caToday();
  const todayKey = caTodayKey();
  if (!CA.view) CA.view = { y: today.y, m: today.m };
  if (!CA.sel) CA.sel = todayKey;

  const { y, m } = CA.view;
  $('caMonth').textContent = L(CA_MONTHS[m]);
  $('caYear').textContent = y;

  /* Monday-first, to match the M T W T F S S header that was already there */
  const offset = (new Date(y, m, 1).getDay() + 6) % 7;
  const dim = new Date(y, m + 1, 0).getDate();
  const wrap = $('caDays');
  wrap.innerHTML = '';

  for (let i = 0; i < 42; i++) {
    const day = i - offset + 1;
    const ok = day > 0 && day <= dim;
    const key = ok ? caKey(y, m, day) : null;
    const isToday = ok && key === todayKey;
    const isSel = ok && key === CA.sel;
    /* the cell shows what is ON that day — the driver's own entries and
       the repeats that land there. The config agenda is on every day, so
       putting it in here would fill all 42 cells and say nothing. */
    const list = ok ? caEntries(key).filter(e => !e.daily) : [];
    const chips = list.slice(0, 2).map(e =>
      `<span class="ca-chip"><i style="background:${esc(e.c || 'var(--accent)')}"></i>` +
      `<b>${esc(e.t)}</b><span class="nm">${esc(e.n)}</span></span>`).join('');
    const more = list.length > 2 ? `<span class="ca-more">+${list.length - 2}</span>` : '';
    const cell = el('button', 'ca-day' + (isToday ? ' today' : '') + (isSel ? ' sel' : '') + (ok ? '' : ' blank'),
      `<span class="n">${ok ? day : ''}</span><span class="ca-chips">${chips}${more}</span>`);
    if (ok) cell.onclick = () => { CA.sel = key; caCloseForm(); };
    else cell.disabled = true;
    wrap.appendChild(cell);
  }

  /* ── the day pane ── */
  const sel = caParts(CA.sel);
  const selIsToday = CA.sel === todayKey;
  const dayVars = { dow: selIsToday ? L('Today') : L(CA_DOW[caDow(CA.sel)]), d: sel.d, month: L(CA_MONTHS[sel.m]), y: sel.y };
  $('caDayLabel').textContent = sel.y === today.y ? L('{dow} · {d} {month}', dayVars) : L('{dow} · {d} {month} {y}', dayVars);

  const list = caEntries(CA.sel);
  const mine = list.filter(e => !e.daily);
  $('caDayCount').textContent = mine.length ? (mine.length === 1 ? L('1 entry') : L('{n} entries', { n: mine.length })) : '';

  const ew = $('caEvents');
  ew.innerHTML = '';
  if (!list.length) {
    ew.innerHTML = emptyHTML(L('Nothing on'), L('Add an entry and it stays on this unit, with a reminder if you want one.'));
  }
  list.forEach(e => {
    const place = caPlace(e.w);
    const meta = [];
    if (e.w) meta.push(e.w);
    if (e.daily) meta.push(L('Every day'));
    else if (e.rep) meta.push(L((CA_REPEATS.find(r => r[0] === e.rep) || [, ''])[1]));
    if (!e.daily && e.rem >= 0) meta.push(e.rem > 0 ? L('reminds {n} min before', { n: e.rem }) : L('reminds on time'));
    const row = el('div', 'ca-ev' + (e.daily ? ' daily' : ''),
      `<span class="stripe" style="background:${esc(e.c || 'var(--accent)')}"></span>` +
      `<span class="mid"><span class="t mono">${esc(e.t)}</span><span class="n">${esc(e.n)}</span>` +
      `<span class="w">${esc(meta.join(' · '))}</span></span>`);
    if (place) {
      const go = el('button', 'ca-evgo', '<svg width="14" height="14" class="st20"><use href="#i-nav"/></svg>');
      go.title = L('Route to {name}', { name: place.n });
      go.onclick = ev => { ev.stopPropagation(); post('navPlace', { i: place.i }); say(L('Routing to {name}', { name: place.n }), 'success'); };
      row.appendChild(go);
    }
    if (!e.daily) {
      row.classList.add('edit');
      row.title = L('Edit');
      row.onclick = () => caOpenForm(e);
    }
    ew.appendChild(row);
  });

  /* ── what is coming, so the app answers the question you opened it for ── */
  const up = caUpcoming(todayKey, 14, 5);
  const uw = $('caUp');
  uw.innerHTML = '';
  if (!up.length) {
    uw.appendChild(el('div', 'ca-upempty', esc(L('Nothing in the next two weeks.'))));
  }
  up.forEach(e => {
    const p = caParts(e.on);
    const when = e.inDays === 0 ? L('Today') : e.inDays === 1 ? L('Tomorrow') : L('{dow} {d}', { dow: L(CA_DOW[caDow(e.on)]), d: p.d });
    const r = el('button', 'ca-uprow',
      `<span class="dot" style="background:${esc(e.c || 'var(--accent)')}"></span>` +
      `<span class="w">${esc(when)}</span><span class="t mono">${esc(e.t)}</span>` +
      `<span class="n">${esc(e.n)}</span>`);
    r.onclick = () => { CA.sel = e.on; CA.view = { y: p.y, m: p.m }; caCloseForm(); };
    uw.appendChild(r);
  });

  caRenderForm();
};

/* ── the entry sheet ───────────────────────────────────────────────
   It takes over the day pane rather than living under it: a car UI
   with a permanent six-control form is a form you scroll past to read
   your own day. Nothing is shown until you ask to write something. */
function caOpenForm(e) {
  CA.edit = e && e.own ? { key: e.key, id: e.id } : null;
  CA.draft = e && e.own
    ? { t: e.t, n: e.n, w: e.w || '', c: e.c || S.accent, rep: e.rep || '', rem: e.rem == null ? -1 : Number(e.rem) }
    : { t: '', n: '', w: '', c: S.accent, rep: '', rem: 0 };
  $('caForm').classList.remove('hidden');
  $('caEvents').classList.add('hidden');
  $('caNew').classList.add('hidden');
  $('caUpCard').classList.add('hidden');
  /* ⚠ THE TEXT FIELDS ARE FILLED ONCE, HERE, AND NEVER BY THE REDRAW.
     caRenderForm runs every time a Repeat/Remind/Colour pill is pressed;
     if it also wrote the inputs it would write the DRAFT back over them,
     and picking a colour after typing would silently empty the name and
     the time. The pills own the draft, the inputs own themselves, and
     `oninput` keeps the draft honest for the redraws in between. */
  caFillForm();
  caRenderForm();
  $('caName').focus();
}
function caFillForm() {
  const d = CA.draft;
  if (!d) return;
  $('caTime').value = d.t;
  $('caName').value = d.n;
  $('caWhere').value = d.w;
}
function caCloseForm() {
  CA.edit = null; CA.draft = null;
  $('caForm').classList.add('hidden');
  $('caEvents').classList.remove('hidden');
  $('caNew').classList.remove('hidden');
  $('caUpCard').classList.remove('hidden');
  SCREEN_RENDER.calendar();
}
function caRenderForm() {
  const d = CA.draft;
  if (!d) return;
  const pills = (host, opts, cur, set) => {
    const h = $(host);
    h.innerHTML = '';
    opts.forEach(([v, label]) => {
      const b = el('button', 'ca-pill' + (String(v) === String(cur) ? ' on' : ''), esc(L(label)));
      b.onclick = () => { set(v); caRenderForm(); };
      h.appendChild(b);
    });
  };
  pills('caRep', CA_REPEATS, d.rep, v => d.rep = v);
  pills('caRem', CA_REMIND, d.rem, v => d.rem = Number(v));
  const cw = $('caCols');
  cw.innerHTML = '';
  CA_COLORS.forEach(c => {
    const b = el('button', 'ca-swatch' + (c.toLowerCase() === String(d.c).toLowerCase() ? ' on' : ''));
    b.style.background = c;
    b.onclick = () => { d.c = c; caRenderForm(); };
    cw.appendChild(b);
  });
  $('caDelete').classList.toggle('hidden', !CA.edit);
  /* the sheet says what it is in the pane's own header rather than
     carrying a second one: the day is already written directly above it,
     and two headings stacked is how a 380px column runs out of room */
  const from = CA.edit && CA.edit.key !== CA.sel ? caParts(CA.edit.key) : null;
  $('caDayCount').textContent = CA.edit
    ? (from ? L('Series from {d} {month}', { d: from.d, month: L(CA_MONTHS[from.m]).slice(0, 3) }) : L('Editing entry'))
    : L('New entry');
}
function caSaveEntry() {
  const d = CA.draft;
  if (!d) return;
  const time = caParseTime($('caTime').value);
  const name = ($('caName').value || '').trim();
  const where = ($('caWhere').value || '').trim();
  if (!name) { say(L('Give the entry a name'), 'error'); $('caName').focus(); return; }
  if (!time) { say(L('Time should look like 09:00'), 'error'); $('caTime').focus(); return; }
  if (!S.cal) S.cal = {};
  if (CA.edit) {
    /* editing an occurrence edits the series it came from — that is the
       only reading of "every day" that stays true tomorrow */
    const arr = S.cal[CA.edit.key] || [];
    const row = arr.find(x => x.id === CA.edit.id);
    if (row) Object.assign(row, { t: time, n: name, w: where, c: d.c, rep: d.rep, rem: d.rem });
  } else {
    if (!S.cal[CA.sel]) S.cal[CA.sel] = [];
    S.cal[CA.sel].push({ id: caId(), t: time, n: name, w: where, c: d.c, rep: d.rep, rem: d.rem });
  }
  saveCal();
  say(CA.edit ? L('Entry updated') : L('Added to {date}', { date: CA.sel }), 'success');
  caCloseForm();
}
function caDeleteEntry() {
  if (!CA.edit) return;
  const k = CA.edit.key;
  S.cal[k] = (S.cal[k] || []).filter(x => x.id !== CA.edit.id);
  if (!S.cal[k].length) delete S.cal[k];
  saveCal();
  say(L('Entry removed'), 'success');
  caCloseForm();
}

/* HH:MM, forgivingly: "9" → 09:00, "930" → 09:30, "0930" → 09:30,
   "9:5" → 09:05, "9h30" → 09:30.

   ⚠ ONE PATTERN CANNOT DO THIS, which is why it used to be wrong about
   the very example in its own comment. `^(\d{1,2})\D?(\d{0,2})$` is
   greedy: "930" was read as 93 hours and 0 minutes, failed the h > 23
   test and came back null, so typing a time the way everybody types it
   was rejected with "Time should look like 09:00". The digit-run forms
   are separated out and each one is unambiguous. */
function caParseTime(raw) {
  const s = String(raw || '').trim();
  if (!s) return null;
  let h, mi;
  const sep = s.match(/^(\d{1,2})\s*[:.,hH ]\s*(\d{1,2})$/);
  if (sep) { h = Number(sep[1]); mi = Number(sep[2]); }
  else if (/^\d{1,2}$/.test(s)) { h = Number(s); mi = 0; }
  else if (/^\d{3}$/.test(s)) { h = Number(s.slice(0, 1)); mi = Number(s.slice(1)); }
  else if (/^\d{4}$/.test(s)) { h = Number(s.slice(0, 2)); mi = Number(s.slice(2)); }
  else return null;
  if (!isFinite(h) || !isFinite(mi) || h > 23 || mi > 59) return null;
  return pad2(h) + ':' + pad2(mi);
}
function caShift(by) {
  const v = CA.view || { y: caToday().y, m: caToday().m };
  const d = new Date(v.y, v.m + by, 1);
  CA.view = { y: d.getFullYear(), m: d.getMonth() };
  SCREEN_RENDER.calendar();
}

SCREEN_RENDER.notes = function renderNotes() {
  const wrap = $('notesList');
  wrap.innerHTML = '';
  S.notes.forEach((n, i) => {
    const b = el('button', 'no-item' + (i === S.note ? ' on' : ''),
      `<span class="t">${esc(n.t || L('Untitled'))}</span><span class="b">${esc((n.b || '').split('\n')[0])}</span>`);
    b.onclick = () => { S.note = i; renderNotes(); };
    wrap.appendChild(b);
  });
  const n = S.notes[S.note];
  $('noteTitle').value = n ? n.t : '';
  $('noteBody').value = n ? n.b : '';
};

/* ─── CALCULATOR ────────────────────────────────────────────── */
const CALC_KEYS = ['C', '±', '%', '÷', '7', '8', '9', '×', '4', '5', '6', '−', '1', '2', '3', '+', '0', '.', '='];
function calcPress(k) {
  const n = parseFloat(S.calc) || 0;
  if (k === 'C') { S.calc = '0'; S.calcPrev = null; S.calcOp = null; }
  else if (k === '±') S.calc = String(n * -1);
  else if (k === '%') S.calc = String(n / 100);
  else if ('+−×÷'.includes(k)) { S.calcPrev = n; S.calcOp = k; S.calc = '0'; }
  else if (k === '=') {
    if (S.calcOp != null) {
      const a = S.calcPrev;
      const r = S.calcOp === '+' ? a + n : S.calcOp === '−' ? a - n : S.calcOp === '×' ? a * n : (n === 0 ? 0 : a / n);
      S.calc = String(Math.round(r * 1e6) / 1e6);
      S.calcPrev = null; S.calcOp = null;
    }
  } else if (k === '.') { if (!S.calc.includes('.')) S.calc += '.'; }
  else S.calc = S.calc === '0' ? k : S.calc + k;
  $('calcDisplay').textContent = S.calc;
}
SCREEN_RENDER.calc = function renderCalc() {
  $('calcDisplay').textContent = S.calc;
  const wrap = $('calcKeys');
  if (wrap.childElementCount) return;
  CALC_KEYS.forEach(k => {
    const cls = k === '=' ? 'eq' : '+−×÷'.includes(k) ? 'op' : k === '0' ? 'zero' : '';
    const b = el('button', cls, k);
    b.onclick = () => calcPress(k);
    wrap.appendChild(b);
  });
};

/* ─── WALLET ────────────────────────────────────────────────── */
function money(n) { return (n < 0 ? '-' : '+') + '$' + Math.abs(n).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
function addTx(name, amount, color) {
  const t = S.t;
  S.txs.unshift({ n: name, a: amount, t: t ? pad2(t.clockH) + ':' + pad2(t.clockM) : '--:--', c: color });
  saveTxs();
}
SCREEN_RENDER.wallet = function renderWallet() {
  $('waBalance').textContent = '$' + (S.profile.bank || 0).toLocaleString('en-US', { minimumFractionDigits: 2 });
  const t = S.t;
  const missing = t ? Math.max(0, 100 - t.fuel) : 0;
  const est = Math.ceil(missing * 1.6);
  $('waPayFuel').textContent = missing < 2 ? L('Tank is full') : L('Prepay a full tank, about {price}', { price: '$' + est });
  $('waPayFuel').disabled = missing < 2 || !S.features.payments;
  $('waPayToll').textContent = L('Pay toll, {price}', { price: '$' + Number(S.tollPrice).toFixed(2) });
  const wrap = $('waTxList');
  wrap.innerHTML = '';
  if (!S.txs.length) { wrap.appendChild(el('div', 'wa-empty', esc(L('No card activity yet')))); return; }
  S.txs.forEach(x => {
    wrap.appendChild(el('div', 'wa-tx',
      `<span class="wa-txic" style="background:${x.c}22"></span><span class="wa-txmid"><span class="n">${esc(L(x.n))}</span><span class="t">${esc(x.t)}</span></span><span class="wa-amt${x.a > 0 ? ' pos' : ''}">${money(x.a)}</span>`));
  });
};
function doPayFuel() {
  post('payFuel').then(res => {
    if (res && res.ok) {
      S.profile.bank = res.balance;
      addTx(res.label || N('Fuel'), -res.amount, '#ff9230');
    }
    if (S.app === 'wallet') SCREEN_RENDER.wallet();
    if (S.app === 'fuel') SCREEN_RENDER.fuel();
  });
}

/* ─── SOS ───────────────────────────────────────────────────── */
const SOS_SERVICES = [
  { n: N('Police'), d: N('Law enforcement dispatch'), c: '#0088FF' },
  { n: N('Ambulance'), d: N('Medical emergency'), c: '#ff4245' },
  { n: N('Fire'), d: N('Fire and rescue'), c: '#ff9230' },
  { n: N('Mechanic'), d: N('Roadside assistance'), c: '#ff9230' },
];
SCREEN_RENDER.sos = function renderSos() {
  const wrap = $('sosGrid');
  if (!wrap.childElementCount) {
    SOS_SERVICES.forEach(x => {
      const b = el('button', 'so-card',
        `<span class="so-ic" style="background:${x.c}22;color:${x.c}"><svg width="21" height="21"><use href="#i-sos"/></svg></span><span class="n">${esc(L(x.n))}</span><span class="d">${esc(L(x.d))}</span>`);
      b.onclick = () => { S.sos = x.n; post('sos', { service: x.n }); renderSos(); };
      wrap.appendChild(b);
    });
  }
  $('sosActive').classList.toggle('on', !!S.sos);
  if (S.sos) $('sosActiveTxt').textContent = L('{service} dispatched. Units notified.', { service: L(S.sos) });
  const t = S.t;
  $('sosLoc').textContent = t ? (t.street || '—') + ' · ' + (t.district || '') : '—';
  $('sosVeh').textContent = S.veh.label + ' · ' + S.veh.plate;
};

/* ─── ARCADE ──────────────────────────────
   Snake, Tetris, 2048 and Breakout live in html/arcade.js, which owns
   startGame / stopGame / renderArcadeTick / SCREEN_RENDER.arcade. The
   four demos that used to be here (reaction pad, memory, Simon, a
   breakout) are gone — see the header of that file. */

/* ─── FUEL ──────────────────────────────────────────────────── */
SCREEN_RENDER.fuel = function renderFuel() {
  post('getFuel').then(list => { if (list) { S.fuelStations = list; renderFuelList(); } });
  renderFuelList();
  renderFuelSide();
};
function renderFuelList() {
  const wrap = $('fuelList');
  wrap.innerHTML = '';
  S.fuelStations.forEach(x => {
    const dist = x.d > 1500 ? (x.d / 1000).toFixed(1) + ' km' : x.d + ' m';
    const b = el('button', 'fu-item',
      `<span class="fu-ic" style="background:${x.c}22;color:${x.c}"><svg width="21" height="21"><use href="#i-fuel"/></svg></span><span class="fu-mid"><span class="n">${esc(x.n)}</span><span class="t">${esc(x.t)}</span></span><span class="fu-r"><span class="p">${esc(x.p)}</span><span class="d">${dist} · ${esc(L('Route'))}</span></span>`);
    b.onclick = () => post('navFuel', { i: x.i });
    wrap.appendChild(b);
  });
}
function renderFuelSide() {
  const t = S.t; if (!t) return;
  const range = Math.round(t.fuel * 6.4);
  $('fuRange').textContent = range + ' km';
  $('fuFill').style.width = Math.round(t.fuel) + '%';
  $('fuFill').style.background = fuelColor(t.fuel);
  const cheapest = S.fuelStations[0];
  $('fuNote').textContent = L('Tank at {pct}%.', { pct: Math.round(t.fuel) }) + ' ' + (cheapest ? L('Nearest station is {name} ({dist}).', { name: cheapest.n, dist: cheapest.d > 1500 ? (cheapest.d / 1000).toFixed(1) + ' km' : cheapest.d + ' m' }) : '');
  const missing = Math.max(0, 100 - t.fuel);
  $('fuPay').textContent = missing < 2 ? L('Tank is full') : L('Prepay a full tank, about {price}', { price: '$' + Math.ceil(missing * 1.6) });
  $('fuPay').disabled = missing < 2 || !S.features.payments;
}

/* ─── JOBS ──────────────────────────────────────────────────── */
SCREEN_RENDER.jobs = function renderJobs() {
  const wrap = $('jobsList');
  wrap.innerHTML = '';
  S.jobs.forEach(j => {
    const d = el('div', 'jo-item',
      `<span class="jo-ic" style="background:${j.c}22;color:${j.c}"><svg width="21" height="21"><use href="#i-signal"/></svg></span><span class="jo-mid"><span class="n">${esc(j.n)}</span><span class="d">${esc(j.d)} · ${esc(j.r)}</span></span><span class="jo-pay">${esc(j.pay)}</span><button class="jo-accept">${esc(L('Accept'))}</button>`);
    d.querySelector('.jo-accept').onclick = () => post('jobAccept', { i: j.i });
    wrap.appendChild(d);
  });
  $('joNote').textContent = L('Dispatch broadcasts to every unit on shift. Accepting locks the contract to {plate} for 20 minutes.', { plate: S.veh.plate });
};

/* ─── SETTINGS ──────────────────────────────────────────────── */
/* the system colours, light values (applyTheme paints the dark twin
   on the dark theme): blue, indigo, purple, pink, red, orange, green, teal */
const ACCENTS = ['#0088FF', '#6155F5', '#CB30E0', '#FF2D55', '#FF383C', '#FF8D28', '#34C759', '#00C3D0'];
/* ═══ SETTINGS › SIDEBAR ══════════════════════════════════════════
   Two lists. The top one is the rail, in order, each row with an
   up/down pair and a remove; the bottom one is everything installed
   that is not in it yet. Both are also drag-and-drop, because
   reordering six things with arrows is tedious and dragging is what
   anyone will try first.

   ⚠ THE PICKER ONLY EVER OFFERS INSTALLED APPS. Putting an
   uninstalled one in the rail would draw a tile that opens a screen
   the driver has removed. dockIds() filters again at render time
   anyway, but offering it at all would be a lie. */
function renderDockEditor() {
  const list = $('setDockList'), pool = $('setDockPool');
  if (!list || !pool) return;
  const ids = dockIds();

  const commit = next => {
    S.dock = next.filter((id, i) => next.indexOf(id) === i).slice(0, DOCK_MAX);
    persistSettings();
    renderDock();
    renderDockEditor();
  };

  list.innerHTML = '';
  if (!ids.length) {
    list.appendChild(el('div', 'se-dockempty', esc(L('The sidebar is empty. Add an app below, or restore the defaults.'))));
  }
  ids.forEach((id, i) => {
    const a = APPS.find(x => x.id === id);
    const row = el('div', 'se-dockrow',
      `<span class="se-dockic">${tileArt(a)}</span><span class="se-dockname">${esc(appName(a))}</span>` +
      `<span class="se-dockpos mono">${i + 1}</span>`);
    row.draggable = true;
    row.dataset.id = id;

    const up = el('button', 'se-dockbtn', '<svg width="15" height="15"><use href="#i-up"/></svg>');
    up.title = L('Move up');
    up.disabled = i === 0;
    up.onclick = () => { const n = ids.slice(); n.splice(i - 1, 0, n.splice(i, 1)[0]); commit(n); };

    const dn = el('button', 'se-dockbtn', '<svg width="15" height="15"><use href="#i-down"/></svg>');
    dn.title = L('Move down');
    dn.disabled = i === ids.length - 1;
    dn.onclick = () => { const n = ids.slice(); n.splice(i + 1, 0, n.splice(i, 1)[0]); commit(n); };

    const rm = el('button', 'se-dockbtn danger', '<svg width="15" height="15" class="st22"><use href="#i-x"/></svg>');
    rm.title = L('Remove from the sidebar');
    rm.onclick = () => commit(ids.filter(x => x !== id));

    row.append(up, dn, rm);

    row.addEventListener('dragstart', e => {
      DRAG.id = id;
      row.classList.add('dragging');
      /* CEF will not start a drag without payload on the transfer */
      try { e.dataTransfer.setData('text/plain', id); e.dataTransfer.effectAllowed = 'move'; } catch (err) {}
    });
    row.addEventListener('dragend', () => { row.classList.remove('dragging'); DRAG.id = null; });
    row.addEventListener('dragover', e => { e.preventDefault(); row.classList.add('dragover'); });
    row.addEventListener('dragleave', () => row.classList.remove('dragover'));
    row.addEventListener('drop', e => {
      e.preventDefault();
      row.classList.remove('dragover');
      const from = DRAG.id;
      if (!from || from === id) return;
      const n = ids.filter(x => x !== from);
      n.splice(n.indexOf(id), 0, from);
      commit(n);
    });
    list.appendChild(row);
  });

  pool.innerHTML = '';
  const rest = APPS.filter(a => isInstalled(a) && ids.indexOf(a.id) < 0);
  if (!rest.length) {
    pool.appendChild(el('div', 'se-dockempty', esc(L('Every installed app is already in the sidebar.'))));
  }
  rest.forEach(a => {
    const b = el('button', 'se-dockchip',
      `<span class="se-dockic">${tileArt(a)}</span><span>${esc(appName(a))}</span>`);
    const full = ids.length >= DOCK_MAX;
    b.disabled = full;
    b.title = full ? L('The sidebar holds {n} apps. Remove one first.', { n: DOCK_MAX }) : L('Add to the sidebar');
    b.onclick = () => commit(ids.concat([a.id]));
    pool.appendChild(b);
  });

  $('setDockCount').textContent = L('{n} of {max} slots used', { n: ids.length, max: DOCK_MAX });
}
const DRAG = { id: null };

SCREEN_RENDER.settings = function renderSettings() {
  const tabs = [['display', 'Display'], ['audio', 'Audio'], ['sidebar', 'Sidebar'], ['vehicle', 'Vehicle'], ['about', 'About']];
  const wrap = $('setTabs');
  wrap.innerHTML = '';
  tabs.forEach(([id, label]) => {
    const b = el('button', S.setTab === id ? 'on' : '', esc(L('set.' + id)));
    b.onclick = () => { S.setTab = id; renderSettings(); };
    wrap.appendChild(b);
  });
  $('setDisplay').classList.toggle('on', S.setTab === 'display');
  $('setAudio').classList.toggle('on', S.setTab === 'audio');
  $('setSidebar').classList.toggle('on', S.setTab === 'sidebar');
  $('setVehicle').classList.toggle('on', S.setTab === 'vehicle');
  $('setAbout').classList.toggle('on', S.setTab === 'about');

  /* the HUD corner picker — four quadrants of a little screen, which
     says where it goes without a word of label */
  const hp = $('setHudPos');
  hp.innerHTML = '';
  Object.keys(HUD_POS).forEach(k => {
    const b = el('button', 'se-corner' + (S.hudPos === k ? ' on' : ''), `<i class="c-${k}"></i>`);
    b.title = L('hud.' + k);
    b.onclick = () => {
      S.hudPos = k;
      applyHudPos();
      persistSettings();
      renderSettings();
      say(L('set.hudMoved', { corner: L('hud.' + k) }));
    };
    hp.appendChild(b);
  });

  if (S.setTab === 'sidebar') renderDockEditor();
  $('setAlarmBtn').textContent = S.alarm ? L('On') : L('Off');
  $('setAlarmHornBtn').textContent = S.alarmHorn ? L('On') : L('Off');
  $('setAlarmHornBtn').disabled = !S.alarm;

  const sw = $('accentSwatches');
  sw.innerHTML = '';
  ACCENTS.forEach(c => {
    const b = el('button', S.accent === c ? 'on' : '');
    b.style.background = c;
    b.onclick = () => { S.accent = c; applyTheme(); persistSettings(); renderSettings(); say(L('set.accentUpdated'), 'success'); };
    sw.appendChild(b);
  });
  $('setUnitsBtn').textContent = S.units;
  /* the language picker — one pill per language the file actually ships,
     named in its OWN language, which is the only labelling a driver
     hunting for their own can use */
  const lt = $('setLangTabs');
  if (lt) {
    lt.innerHTML = '';
    locales().forEach(code => {
      const b = el('button', S.locale === code ? 'on' : '', esc(localeName(code)));
      b.onclick = () => {
        if (S.locale === code) return;
        S.locale = code;
        setLocale(code);
        persistSettings();
        /* everything on screen at once: the static markup, the rail (app
           names live in the tooltips), the grid, the home screen and the
           settings page that is being looked at */
        applyI18n();
        renderDock();
        renderAppsGrid();
        renderRecents();
        renderHome();
        renderTopbar();
        SCREEN_RENDER.settings();
        say(L('set.languageChanged'), 'success');
      };
      lt.appendChild(b);
    });
  }
  $('setScale').value = Math.round(S.uiScale * 100);
  $('setScaleVal').textContent = Math.round(S.uiScale * 100) + '%';
  $('setVoiceBtn').textContent = S.voice ? L('On') : L('Off');
  $('setVoiceVol').value = S.voiceVol;
  $('setVoiceVolVal').textContent = S.voiceVol;
  $('setCalloutsBtn').textContent = S.callouts ? L('On') : L('Off');
  $('setVol').value = S.vol;
  $('setVolVal').textContent = S.vol;
  $('setVehInfo').textContent = S.veh.label + ' · ' + S.veh.plate;
  $('setDriverInfo').textContent = L('{name} · seat and mirror memory 2', { name: S.profile.name });
  $('setBuild').textContent = L('Build {version} · Resource {resource} · {name}', { version: '1.0.0', resource: 'apex_carradio', name: S.profile.name });
};

/* ─── VERA · voice assistant (mic → STT → LLM → neural TTS) ───
   Same pipeline as apex_ainpcs: MediaRecorder(webm/opus) uploads to the
   server, the reply comes back as base64 mp3 which we decode once and
   keep in an LRU so a repeated sentence never travels twice. */
/* ═══ THE MICROPHONE ══════════════════════════════════════════════
   Seven things were wrong with the capture path. Most of them showed
   up as "VERA is stupid", because a speech model given bad audio
   answers a question nobody asked:

   1. THE STREAM WAS NEVER RELEASED. getUserMedia ran once and the
      MediaStream was kept in VERA.stream for the lifetime of the
      page. The tracks stayed live, which means the microphone stayed
      OPEN — Windows' mic indicator on, other apps seeing the device
      in use — from the first press until the player quit the server.
      It is released on a timer after the assistant closes now, and
      re-acquired on the next press.

   2. LENGTH WAS CHECKED IN BYTES. `blob.size < 1200` was standing in
      for "did they actually say something", and it is not the same
      question: at 32 kbps a 300 ms accidental brush of the key is
      about 1.2 KB and sailed through. Whisper does not return nothing
      for a 300 ms clip of engine noise — it HALLUCINATES, confidently,
      usually "Thank you." or "Bye." That is the single biggest source
      of the assistant answering something that was never said. There
      is a real duration floor now, and a level gate under it.

   3. NOTHING STOPPED A STUCK KEY. No maximum length; the recorder ran
      until the key came up, and then shipped however many megabytes
      it had. There is a hard 20-second auto-stop.

   4. THE LEVEL METER READ THE WRONG THING. getByteFrequencyData
      averaged over ALL bins — and for speech nearly every bin above
      ~4 kHz is silent, so the average sat near zero and the waveform
      barely moved however loudly you spoke. It is time-domain RMS
      now, which is what loudness actually is.

   5. fftSize WAS 128 → 64 bins for 18 bars. Every third bar was
      reading the same bin as its neighbour. 1024 now, with the
      analyser's own smoothing doing the work an ad-hoc wobble term
      used to fake.

   6. NO AUTO GAIN. echoCancellation and noiseSuppression were on but
      autoGainControl was not, so a quiet speaker stayed quiet all the
      way to Whisper.

   7. FAILURES WERE ONE MESSAGE. Every getUserMedia rejection said
      "Microphone blocked", including "there is no microphone" and
      "the device is in use", which sends the player to the wrong
      settings page. */
/* ═══ TWO WAYS TO TALK ═════════════════════════════════════════════
   'hold' is the push-to-talk key: the client sends `listen` on key down
   and `stop` on key up, and the key-up is what ends the take.

   'tap' is the mic button and the orb. There is no key-up, so a tap take
   has to END ITSELF: it watches the level and closes once real speech
   has been followed by a run of quiet (veraTailCheck). Clicking again
   ends it immediately, for anyone who does not want to wait.

   ⚠ AND A TAP SESSION DOES NOT CLOSE ON THE REPLY. Push-to-talk is one
   question at a time — your hand is on the key. A driver who clicked
   is looking at the card, and having it vanish under the cursor the
   moment VERA stops speaking makes a second question cost two clicks
   and a re-open. Tap goes to 'ready' instead and closes on a timer. */
const VERA = {
  ctx: null, stream: null, rec: null, chunks: [], analyser: null, srcNode: null,
  cache: new Map(), pending: new Map(), src: null, raf: 0, level: 0,
  startedAt: 0, peak: 0, maxTimer: 0, releaseTimer: 0, td: null, fd: null,
  mode: 'hold', spoke: false, quietSince: 0, idleTimer: 0, focused: false,
};
/* under 350ms is a fumbled key, not a sentence */
const MIC_MIN_MS = 350;
const MIC_MAX_MS = 20000;
/* RMS below this for the WHOLE take means the mic heard room tone.
   0.012 is roughly -38 dBFS: quiet speech clears it comfortably, an
   idling engine through a headset mic does not. */
const MIC_SILENCE = 0.012;
/* how long the mic stays open after the assistant closes. Long enough
   that a burst of consecutive questions does not re-prompt for the
   device every time; short enough that it is not "always on". */
const MIC_RELEASE_MS = 45000;
/* tap-to-talk only: how much quiet AFTER real speech ends the take. Long
   enough to survive the gap between "play" and the song title somebody is
   still trying to remember, short enough that nobody wonders if it heard. */
const MIC_TAIL_MS = 1500;
/* what counts as speech rather than room tone for that check — comfortably
   above the silence gate so a fan or an idling engine never re-arms it */
const MIC_SPEAK = MIC_SILENCE * 1.8;
/* a tap session sits 'ready' for another question for this long */
const VERA_IDLE_MS = 10000;

function veraCtx() {
  try {
    if (!VERA.ctx) VERA.ctx = new (window.AudioContext || window.webkitAudioContext)();
    if (VERA.ctx.state === 'suspended') VERA.ctx.resume();
  } catch (e) {}
  return VERA.ctx;
}

/* Close the device. Everything that holds a reference has to be undone
   or the tracks stay live: the analyser graph, the source node and the
   tracks themselves. */
function veraRelease() {
  clearTimeout(VERA.releaseTimer);
  VERA.releaseTimer = 0;
  if (VERA.rec && VERA.rec.state === 'recording') return;   // never mid-take
  try { if (VERA.srcNode) VERA.srcNode.disconnect(); } catch (e) {}
  try { if (VERA.analyser) VERA.analyser.disconnect(); } catch (e) {}
  if (VERA.stream) {
    try { VERA.stream.getTracks().forEach(t => t.stop()); } catch (e) {}
  }
  VERA.stream = null; VERA.analyser = null; VERA.srcNode = null;
  VERA.td = null; VERA.fd = null;
}
function veraReleaseSoon() {
  clearTimeout(VERA.releaseTimer);
  VERA.releaseTimer = setTimeout(veraRelease, MIC_RELEASE_MS);
}

async function veraMic() {
  clearTimeout(VERA.releaseTimer);
  VERA.releaseTimer = 0;
  /* a stream whose track has ended is worse than no stream: it hands
     back a recorder that produces an empty blob and no error */
  if (VERA.stream && VERA.stream.getAudioTracks().some(t => t.readyState === 'live')) return VERA.stream;
  VERA.stream = null;
  try {
    VERA.stream = await navigator.mediaDevices.getUserMedia({
      audio: {
        echoCancellation: true,
        noiseSuppression: true,
        autoGainControl: true,          // was missing — quiet speakers stayed quiet
        channelCount: 1,
        sampleRate: 48000,
      },
    });
  } catch (e) {
    /* say which failure it is. "Blocked" sent people to the wrong place
       when the real answer was "there is no microphone plugged in". */
    const n = (e && e.name) || '';
    veraState('error',
      n === 'NotAllowedError' || n === 'SecurityError'
        ? L('Microphone blocked. Allow it in the FiveM settings, then try again.')
      : n === 'NotFoundError' || n === 'OverconstrainedError'
        ? L('No microphone found. Check your Windows input device.')
      : n === 'NotReadableError'
        ? L('The microphone is in use by another application')
        : L('The microphone could not be opened'));
    return null;
  }
  const ctx = veraCtx();
  if (ctx) {
    VERA.srcNode = ctx.createMediaStreamSource(VERA.stream);
    VERA.analyser = ctx.createAnalyser();
    /* 1024 gives 512 bins — enough that each of the 18 bars owns its
       own slice of the speech band instead of sharing one */
    VERA.analyser.fftSize = 1024;
    VERA.analyser.smoothingTimeConstant = 0.72;
    VERA.td = new Uint8Array(VERA.analyser.fftSize);
    VERA.fd = new Uint8Array(VERA.analyser.frequencyBinCount);
    VERA.srcNode.connect(VERA.analyser);   // analyser only — never routed to output
  }
  return VERA.stream;
}

/* RMS of the time-domain window, 0..1. This is loudness; the spectrum
   average the old code used is not, and for speech it is close to zero. */
function veraRms() {
  if (!VERA.analyser || !VERA.td) return 0;
  VERA.analyser.getByteTimeDomainData(VERA.td);
  let sum = 0;
  for (let i = 0; i < VERA.td.length; i++) {
    const v = (VERA.td[i] - 128) / 128;
    sum += v * v;
  }
  return Math.sqrt(sum / VERA.td.length);
}

function veraLevelLoop() {
  const bars = $('waveBars');
  if (!bars) return;
  const tick = () => {
    if (!S.assistant) { VERA.raf = 0; return; }
    const kids = bars.children;
    const n = kids.length;
    if (!VERA.analyser) {
      /* no device yet — a slow idle breath rather than a frozen bar */
      const t = performance.now() / 520;
      for (let i = 0; i < n; i++) {
        const v = 0.10 + 0.06 * (1 + Math.sin(t + i * 0.5));
        kids[i].style.transform = `scaleY(${v.toFixed(3)})`;
      }
      VERA.raf = requestAnimationFrame(tick);
      return;
    }
    const rms = veraRms();
    if (VERA.rec && VERA.rec.state === 'recording') {
      VERA.peak = Math.max(VERA.peak, rms);
      if (VERA.mode === 'tap') veraTailCheck(rms);
    }
    /* × 6 puts normal speech near full scale without clipping a shout */
    VERA.level = clamp(rms * 6, 0.03, 1);
    /* hand the level to CSS — one custom property, no per-frame layout */
    const orb = $('veraOrb');
    if (orb) orb.style.setProperty('--lv', VERA.level.toFixed(3));
    VERA.analyser.getByteFrequencyData(VERA.fd);
    /* the speech band is the bottom ~5 kHz of a 24 kHz spectrum, so the
       bars sample the first fifth of the bins rather than spreading
       across a range that is silent by definition */
    const span = Math.floor(VERA.fd.length * 0.2);
    for (let i = 0; i < n; i++) {
      const band = VERA.fd[Math.floor((i / n) * span)] / 255;
      const env = Math.sin((i + 0.5) / n * Math.PI);      // tallest in the middle
      const v = clamp((0.08 + band * 1.15) * env * (0.4 + VERA.level), 0.05, 1);
      kids[i].style.transform = `scaleY(${v.toFixed(3)})`;
    }
    VERA.raf = requestAnimationFrame(tick);
  };
  if (!VERA.raf) VERA.raf = requestAnimationFrame(tick);
}

/* The end of a tap take. Nothing here fires until the driver has actually
   said something: quiet BEFORE the first word is somebody drawing breath,
   and cutting them off there is how you get a clip Whisper hallucinates
   over. Once they have spoken, MIC_TAIL_MS of quiet means they stopped. */
function veraTailCheck(rms) {
  const now = performance.now();
  if (rms >= MIC_SPEAK) { VERA.spoke = true; VERA.quietSince = 0; return; }
  if (!VERA.spoke) return;
  if (!VERA.quietSince) { VERA.quietSince = now; return; }
  if (now - VERA.quietSince >= MIC_TAIL_MS) VERA.rec.stop();
}

async function veraStart(mode) {
  VERA.mode = mode === 'tap' ? 'tap' : 'hold';
  clearTimeout(VERA.idleTimer);
  /* the overlay comes up FIRST, before the device prompt: on the first
     ever press getUserMedia can take a second, and a key that appears
     to do nothing gets pressed again */
  openAssistant();
  /* ⚠ ONLY A TAP SESSION TAKES THE MOUSE. Push-to-talk is a key: grabbing
     focus for it would throw a cursor on screen every time the driver holds
     the button, which is not what a hold-to-talk key is for. */
  veraFocus(VERA.mode === 'tap');
  veraState('listen');
  veraLevelLoop();

  const stream = await veraMic();
  if (!stream) return;
  if (VERA.rec && VERA.rec.state === 'recording') return;
  /* the key may have been released while the device was opening */
  if (!S.assistant) { veraReleaseSoon(); return; }

  VERA.chunks = [];
  VERA.peak = 0;
  VERA.spoke = false;
  VERA.quietSince = 0;
  VERA.startedAt = performance.now();
  try {
    VERA.rec = new MediaRecorder(stream, { mimeType: 'audio/webm;codecs=opus', audioBitsPerSecond: 48000 });
  } catch (e) { veraState('error', L('This build cannot record audio (no webm/opus encoder)')); return; }

  VERA.rec.ondataavailable = e => { if (e.data && e.data.size) VERA.chunks.push(e.data); };
  VERA.rec.onerror = () => veraState('error', L('Recording failed'));
  VERA.rec.onstop = () => {
    clearTimeout(VERA.maxTimer);
    const ms = performance.now() - VERA.startedAt;
    const blob = new Blob(VERA.chunks, { type: 'audio/webm' });
    veraReleaseSoon();

    /* ⚠ THE TWO GATES. Whisper does not decline to transcribe silence;
       it invents a plausible sentence for it. Everything short or quiet
       has to be stopped HERE, because once it is on the wire the reply
       is already wrong. */
    if (ms < MIC_MIN_MS) {
      veraState('error', VERA.mode === 'tap'
        ? L('That was too quick. Click the orb, then speak.')
        : L('Hold the key down while you speak'));
      return;
    }
    if (VERA.peak < MIC_SILENCE) {
      veraState('error', L("I didn't hear anything. Check your microphone input."));
      return;
    }
    if (blob.size < 900) {
      veraState('error', L('Nothing was recorded'));
      return;
    }
    veraState('think');
    const fr = new FileReader();
    fr.onerror = () => veraState('error', L('Could not read the recording'));
    fr.onload = () => post('aiAudio', { b64: String(fr.result).split(',')[1] || '', now: veraNowPlaying(), bank: S.profile && S.profile.bank });
    fr.readAsDataURL(blob);
  };

  VERA.rec.start(250);
  /* a stuck key must not record until the heat death of the server */
  clearTimeout(VERA.maxTimer);
  VERA.maxTimer = setTimeout(() => {
    if (VERA.rec && VERA.rec.state === 'recording') {
      say(L('That is as long as VERA listens for'), 'inform');
      VERA.rec.stop();
    }
  }, MIC_MAX_MS);
}

function veraStop() {
  clearTimeout(VERA.maxTimer);
  if (VERA.rec && VERA.rec.state === 'recording') {
    /* ⚠ 'think' is set in onstop, not here. Setting it now and then
       finding the take was 200ms of nothing left the card saying
       "Thinking" over an error that had already replaced it. */
    VERA.rec.stop();
  } else {
    veraReleaseSoon();
  }
}

/* CLICK TO TALK — the mic button in the rail and the orb both land here.
   Recording → send what we have. Anything else → start a new take. */
function veraToggleTalk() {
  clearTimeout(VERA.idleTimer);
  if (VERA.rec && VERA.rec.state === 'recording') { VERA.rec.stop(); return; }
  veraStart('tap');
}

/* ⚠ WITH THE TABLET SHUT NOTHING ON THIS PAGE CAN BE CLICKED. VERA is drawn
   at screen level so she works with the unit closed — which is also exactly
   when the page has no NUI focus, and an orb you cannot click is a picture.
   The client grabs focus for the overlay with keep-input ON so the car still
   steers, and leaves it alone when the tablet already owns it. */
function veraFocus(on) {
  const want = !!on;
  if (VERA.focused === want) return;
  VERA.focused = want;
  post('veraFocus', { on: want });
}

/* a tap session waits for the next question, then lets itself out */
function veraIdleClose() {
  clearTimeout(VERA.idleTimer);
  VERA.idleTimer = setTimeout(() => {
    if (S.assistant && !(VERA.rec && VERA.rec.state === 'recording')) closeAssistant();
  }, VERA_IDLE_MS);
}

/* Write a line and let it ARRIVE. The two text rows are never recreated, so a
   CSS entrance keyframe on them would play exactly once in the life of the
   page; restarting it here is what makes each new line slide in instead of
   blinking. Skipped when the text has not actually changed, so a repeated
   state does not re-animate. */
function veraLine(node, text) {
  const t = text || '';
  if (node.textContent === t) return;
  node.textContent = t;
  node.style.animation = 'none';
  void node.offsetWidth;                 // forced reflow — once per line, not per frame
  node.style.animation = '';
}

function veraState(state, text) {
  const H = $('aHeard'), R = $('aReply'), ov = $('veraOv'), tag = $('veraStateTxt');
  const hint = $('veraHint'), chips = $('aChips');
  if (state !== 'idle') ov.dataset.state = state === 'heard' ? 'think' : state;
  if (state !== 'ready') clearTimeout(VERA.idleTimer);
  if (state === 'listen') {
    veraLine(H, L('Listening…')); veraLine(R, '');
    tag.textContent = L('Listening');
    hint.textContent = VERA.mode === 'tap'
      ? L('Speak. It stops on its own, or click the orb.')
      : L('Release the key when you are done');
    chips.style.display = '';
  } else if (state === 'ready') {
    /* between questions: still up, still armed, not recording. Her last
       answer STAYS on the card — clearing it here left the driver looking
       at an empty box a second after she finished speaking. */
    if (text) veraLine(R, text);
    tag.textContent = L('Ready'); hint.textContent = L('Click the orb to talk');
    chips.style.display = '';
    veraIdleClose();
  } else if (state === 'think') {
    veraLine(H, H.textContent && H.textContent !== L('Listening…') ? H.textContent : L('Thinking…'));
    veraLine(R, '');
    tag.textContent = L('Thinking'); hint.textContent = L('Working on it');
    chips.style.display = 'none';
  } else if (state === 'heard') {
    veraLine(H, '“' + (text || '') + '”'); veraLine(R, '');
    tag.textContent = L('Thinking'); hint.textContent = L('Working on it');
    chips.style.display = 'none';
  } else if (state === 'reply') {
    veraLine(R, text || '');
    tag.textContent = L('Speaking'); hint.textContent = '';
    chips.style.display = 'none';
  } else if (state === 'error') {
    veraLine(H, '');
    veraLine(R, text || L('Something went wrong'));
    tag.textContent = L('Error'); hint.textContent = '';
    chips.style.display = 'none';
    /* ⚠ a tap session must NOT close on an error. "Hold the key down" or
       "I didn't hear anything" are things you fix by trying again, and
       shutting the card puts a re-open between the driver and the retry. */
    setTimeout(() => {
      if (!S.assistant) return;
      if (VERA.mode === 'tap') veraState('ready'); else closeAssistant();
    }, 2800);
  } else if (state === 'idle') { closeAssistant(); }
}
function b64bytes(b64) {
  const bin = atob(b64);
  const arr = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
  return arr;
}
function veraCachePut(id, buf) {
  VERA.cache.set(id, buf);
  while (VERA.cache.size > 40) VERA.cache.delete(VERA.cache.keys().next().value);
}
function veraPlay(buf) {
  const ctx = veraCtx();
  if (!ctx) return;
  try { if (VERA.src) VERA.src.stop(); } catch (e) {}
  const s = ctx.createBufferSource();
  s.buffer = buf;
  const g = ctx.createGain();
  g.gain.value = clamp(S.voiceVol / 100, 0.05, 1);
  s.connect(g); g.connect(ctx.destination);
  MEDIA.duck = 0.35;
  s.onended = () => { MEDIA.duck = 1; setTimeout(veraDone, 400); };
  VERA.src = s;
  s.start();
}
/* she finished speaking. Push-to-talk is done — the driver's hand is on the
   key and they will press it again. A tap session stays up and armed. */
function veraDone() {
  if (!S.assistant) return;
  if (VERA.mode === 'tap') veraState('ready'); else closeAssistant();
}
function veraVoice(clip) {
  if (!clip) return;
  openAssistant();
  if (clip.say) veraState('reply', clip.say);
  if (clip.noAudio) { setTimeout(veraDone, 2600); return; }
  const id = clip.id;
  if (!id) return;
  if (clip.b64) {
    const ctx = veraCtx();
    if (!ctx) return;
    ctx.decodeAudioData(b64bytes(clip.b64).buffer, buf => {
      veraCachePut(id, buf);
      if (!clip.silentRefill) veraPlay(buf);
    }, () => { setTimeout(veraDone, 2400); });
    return;
  }
  const hit = VERA.cache.get(id);
  if (hit) veraPlay(hit);
  else post('aiVoiceMiss', { id });     // we evicted it — ask for the bytes again
}

/* ═══ "PLAY <ANYTHING>" ════════════════════════════════════════════
   ⚠ THIS USED TO SEARCH ONLY WHAT WAS ALREADY DOWNLOADED. The query went
   through MU.lib + MU.likes + MU.recents and nothing else, so asking for
   a song the driver had never played before found nothing, fell through
   to "resume whatever was on" — and VERA had already SAID "Playing
   Copines", which is the worst possible failure: she claims she did it.

   The Music app is a full YouTube Music client. Anything it can find by
   typing, it can find by voice, so the ladder is:

     1. a playlist the driver made, by name  ("play my night drive")
     2. a track already in the catalogue     (instant, no round trip)
     3. mxSearch — the same call the search box makes
     4. mxBrowse, if the best match was an album/artist card and not a
        track ("play the Random Access Memories album")

   Only when all four come back empty does she say she could not find it. */
function veraMusicQuery(q) {
  return String(q || '')
    .toLowerCase()
    .replace(/^\s*(please\s+|se\s+faz\s+favor\s+)?(play|put\s+on|toca|toque|p[oõ]e|poe|coloca|mete|meter)\s+/, '')
    .replace(/^(me\s+|some\s+|a\s+|an\s+|the\s+|uma\s+|um\s+)?(song|track|music|m[uú]sica|tune)\s+(called\s+|named\s+|chamada\s+)?/, '')
    .replace(/\s+(on|em|no|na)\s+(youtube|youtube\s*music|spotify|the\s+radio)\s*$/, '')
    .replace(/^\s*(for\s+me|para\s+mim)\s+/, '')
    .replace(/\s*[.!?,]+\s*$/, '')
    .trim();
}

/* Best match already in the catalogue. Scored rather than first-hit: with
   "copines" in the query, an exact title beats a track by an artist whose
   name happens to contain it. */
function veraMusicLocal(q) {
  let best = null, score = 0;
  MU.songs.forEach((s, id) => {
    const t = String(s.t || '').toLowerCase();
    const a = String(s.a || '').toLowerCase();
    let sc = 0;
    if (t === q) sc = 100;
    else if ((t + ' ' + a) === q || (a + ' ' + t) === q) sc = 95;
    else if (t.indexOf(q) === 0) sc = 80;
    else if (t.includes(q)) sc = 66;
    else if ((t + ' ' + a).includes(q)) sc = 52;
    else if (a === q) sc = 45;
    else if (a.includes(q)) sc = 30;
    /* a track the driver actually keeps wins a tie against a search
       result that happened to be cached from somebody's browsing */
    if (sc && MU.lib.indexOf(id) >= 0) sc += 6;
    if (sc && MU.likes.indexOf(id) >= 0) sc += 4;
    if (sc > score) { score = sc; best = id; }
  });
  return score >= 45 ? best : null;
}

function veraMusicPlay(rawQ) {
  const q = veraMusicQuery(rawQ);
  if (!q) {
    /* bare "play some music" — resume, or start the library */
    if (S.playing && S.source === 'library') return;
    if (MU.now) return muPlayId(MU.now);
    return muPlayHome();
  }

  /* ⚠ the two local passes are SKIPPED for a very short query. "us", "no",
     a stray syllable Whisper produced — those match half the catalogue by
     substring and would play something arbitrary instead of searching. */
  if (q.length >= 3) {
    const pls = MU.playlists || [];
    const pl = pls.find(p => String(p.name).toLowerCase() === q)
            || pls.find(p => String(p.name).toLowerCase().includes(q));
    if (pl && pl.tracks.length) {
      return muStart(pl.tracks, { k: 'pl', label: pl.name, id: pl.id });
    }
    const hit = veraMusicLocal(q);
    if (hit) return muStart([hit], { k: 'lib', label: L('Your library'), id: null }, hit);
  }

  MU.status = L('Looking for “{q}”…', { q });
  muPaint();
  post('mxSearch', { q: q }).then(res => {
    MU.status = '';
    const items = [];
    if (res && res.top) items.push(res.top);
    ((res && res.shelves) || []).forEach(sh => (sh.items || []).forEach(it => items.push(it)));

    const ids = items.filter(it => it && it.vid && it.id)
      .map(it => { const s = muPut(it); return s && s.id; })
      .filter(Boolean);
    if (ids.length) {
      const first = muSong(ids[0]);
      if (first) say(L('Playing {title}', { title: first.t }), 'success');
      /* the rest of the results become the running order, so the car keeps
         going after the one song she was asked for */
      return muStart(ids.slice(0, 30), { k: 'search', label: L('Voice · {q}', { q }), id: null }, ids[0]);
    }

    const card = items.find(it => it && !it.vid && it.id && it.kind);
    if (card) return veraMusicCard(card);

    say(L('I could not find “{q}”', { q }), 'warning');
    muPaint();
  });
}

/* the best match was an album, a playlist or an artist — open it and play it */
function veraMusicCard(card) {
  post('mxBrowse', { id: card.id, kind: card.kind }).then(res => {
    const ids = ((res && res.tracks) || [])
      .map(t => { const s = muPut(t); return s && s.id; })
      .filter(Boolean);
    if (!ids.length) { say(L('I could not open that one'), 'warning'); MU.status = ''; muPaint(); return; }
    say(L('Playing {title}', { title: (res && res.t) || card.t }), 'success');
    muStart(ids, { k: 'page', label: (res && res.t) || card.t, id: card.id }, ids[0]);
  });
}

/* actions VERA performs that live on the NUI side */
function veraDo(m) {
  const d = m.do_;
  if (d === 'musicPlay') return veraMusicPlay(m.q);
  if (d === 'musicAdd') {
    /* "save this one" — the track that is on, or one she was asked to find */
    if (m.q) {
      const q = veraMusicQuery(m.q);
      const hit = q && veraMusicLocal(q);
      if (hit) return muLibAdd(hit);
      if (q) {
        return post('mxSearch', { q: q }).then(res => {
          const top = [(res && res.top)].concat(((res && res.shelves) || [])
            .reduce((all, sh) => all.concat(sh.items || []), []))
            .find(it => it && it.vid && it.id);
          if (!top) { say(L('I could not find “{q}”', { q }), 'warning'); return; }
          const s = muPut(top);
          if (s) muLibAdd(s.id);
        });
      }
    }
    if (!MU.now) { say(L('Nothing is playing'), 'inform'); return; }
    return muLibAdd(MU.now);
  }
  if (d === 'musicLike') {
    if (!MU.now) { say(L('Nothing is playing'), 'inform'); return; }
    if (!muLiked(MU.now)) muToggleLike(MU.now);
    return;
  }
  if (d === 'musicPause') { if (S.playing) muPauseResume(); return; }
  if (d === 'musicNext') return muAdvance(1, false);
  if (d === 'musicPrev') return muPrev();
  if (d === 'volume') {
    let v = m.v;
    if (v === 'up') v = clamp(S.vol + 20, 0, 100);
    else if (v === 'down') v = clamp(S.vol - 20, 0, 100);
    else v = clamp(Number(v) || S.vol, 0, 100);
    S.vol = Math.round(v);
    $('muVol').value = S.vol; $('muVolVal').textContent = S.vol;
    $('setVol').value = S.vol; $('setVolVal').textContent = S.vol;
    $('muVolIcon').setAttribute('href', S.vol > 0 ? '#i-voice' : '#i-voiceoff');
    applyMyVolume();
    persistSettings(); post('mxVol', { vol: S.vol });
    return;
  }
  // the game's own radio replaces the head unit rather than playing over it
  if (d === 'radioOn') { muStopMine(); S.source = 'radio'; S.playing = true; renderNowPlaying(); muPaint(); return; }
  if (d === 'radioOff') { S.source = 'library'; S.stationIdx = -1; S.playing = false; renderNowPlaying(); muPaint(); return; }
  if (d === 'climate') { S.climate = m.c || S.climate; if (S.app === 'climate') SCREEN_RENDER.climate(); renderHome(); return; }
  if (d === 'camera') { post('camLive', { view: m.v || 'rear', overlay: true }); return; }
  if (d === 'autopark') { post('parkManual'); return; }
  if (d === 'openApp') { if (m.app) openApp(m.app); return; }
  if (d === 'payFuel') return doPayFuel();
  if (d === 'call') { if (S.open) openApp('phone'); return; }
  if (d === 'messageSent') {
    if (m.number) { S.threadKey = m.number; PHONE.compose = false; }
    if (S.app === 'messages') SCREEN_RENDER.messages();
    return;
  }
}

/* ─── ASSISTANT ─────────────────────────────────────────────── */
function buildWave() {
  const wrap = $('waveBars');
  wrap.innerHTML = '';
  for (let i = 0; i < 18; i++) wrap.appendChild(el('span'));
}
/* typed shortcuts — they go through the SAME brain as speech */
const VERA_CHIPS = [
  N('Take me home'), N('Find the nearest fuel'), N('Play some music'), N('Read my messages'), N('Tell me a joke'),
  N('Turn the radio off'), N('Set the cabin to 20 degrees'), N('Open the trunk'),
  N('How is the car doing?'), N('Park the car'),
];
/* ═══ THE ISLAND ═══════════════════════════════════════════════════
   VERA is a corner module, stacked under the turn card, with two sizes:

     · at rest  — a now-playing pill, up whenever the stereo is on
     · talking  — the same card, grown, with the orb, the question and
                  the answer

   ⚠ SHE IS NO LONGER INSIDE #app. That is the fix for two bugs at once:
   opening her used to unhide #app, which brought the WHOLE HEAD UNIT back
   on screen behind her for a driver who had closed it (the `unit-gone`
   dance that used to be here), and the old centred card covered the road
   in the middle of the windscreen. Out here she costs #app nothing and
   the tablet's own visibility is none of her business.

   The corner is the one the driver picked for the drive HUD — they are
   one stack now, so there is only one corner to choose. */
const ISLAND = { mode: 'island', music: true, dim: true, hasKey: true, key: 'LMENU' };

/* ⚠ THE MODE IS NOT A SETTING, IT IS A SITUATION. With the tablet SHUT she is
   a corner island, because the middle of the windscreen is the road. With the
   tablet OPEN there is already a screen the driver is looking at, and she
   belongs in the middle of THAT — the corner is off to the side of a thing
   that has the driver's whole attention.
   Config.AI.Island = false pins her centred in both cases. */
function veraMode() {
  if (ISLAND.mode === 'center') return 'center';
  return S.open ? 'center' : 'island';
}
function veraIsIsland() { return veraMode() === 'island'; }

/* the server owner's Config.AI block. Arrives twice — once shortly after the
   resource starts (so the island is right even for a player who never opens
   the tablet) and again with every `open`. */
function veraApplyCfg(ai) {
  if (!ai) return;
  ISLAND.mode = ai.island === false ? 'center' : 'island';
  ISLAND.music = ai.islandMusic !== false;
  ISLAND.dim = ai.dim !== false;
  ISLAND.hasKey = ai.hasKey !== false;
  ISLAND.key = ai.key || 'LMENU';
  if (ai.name) S.aiName = ai.name;
  const nm = $('veraName');
  if (nm) nm.textContent = S.aiName || 'Vera';
  veraPaintNp();
}

/* the pill's content and whether it is there at all */
function veraPaintNp() {
  const ov = $('veraOv');
  if (!ov) return;
  /* ⚠ currentTrack() ALWAYS ANSWERS FROM THE LIBRARY, whatever the stereo is
     actually doing — so on the game radio it hands back the last streamed
     song and the pill would caption the wrong thing. The two sources are
     read separately. */
  const radio = S.source === 'radio' && S.stationIdx >= 0;
  const st = radio ? S.radios[S.stationIdx] : null;
  const tr = (!radio && typeof currentTrack === 'function') ? currentTrack() : null;
  const title = radio ? (st ? st.n : L('Radio')) : (tr && tr.t !== '—' ? tr.t : '');
  const sub = radio ? L('Car radio') : (tr && tr.a !== '—' ? tr.a : '');
  const art = radio ? 'linear-gradient(135deg,#00c0e8,#6d7cff)' : (tr ? tr.art : '');

  /* ⚠ the pill is for the tablet being SHUT. With the unit open the driver
     is looking at the player itself, and a second copy of the same track
     floating in the corner of the windscreen is noise. */
  const show = ISLAND.music && veraIsIsland() && !!title && !S.open && S.inCar !== false;
  ov.classList.toggle('np', show);
  if (show) {
    $('veraNpTitle').textContent = title;
    $('veraNpSub').textContent = sub;
    $('veraNpArt').style.background = art;
    $('veraNpBars').classList.toggle('paused', !S.playing);
  }
  veraIslandShow();
}

/* one place decides whether the island is on screen at all */
function veraIslandShow() {
  const ov = $('veraOv');
  if (!ov) return;
  /* the mode can flip under her — opening the tablet mid-question moves her
     from the corner to the middle of it — so it is written every time */
  ov.dataset.mode = veraMode();
  const ghost = $('ghostOv') && $('ghostOv').classList.contains('on');
  const blocked = S.camOverlay || ghost || S.inCar === false;
  const want = !blocked && (S.assistant || (veraIsIsland() && ov.classList.contains('np')));
  ov.classList.toggle('on', want);
  ov.classList.toggle('talking', !!S.assistant);
  /* blur the head unit behind her — see .vera-dim. Only while she is
     actually talking, and only if the tablet is up to be blurred. */
  $('app').classList.toggle('vera-dim', !!(ISLAND.dim && S.assistant && S.open));
}

function openAssistant() {
  if (S.assistant) return;
  S.assistant = true;
  /* ⚠ NOTHING HERE TOUCHES #app ANY MORE. She is drawn outside it, so her
     visibility and the tablet's are unrelated — and the line that used to
     un-hide #app to show her put the whole head unit back on screen behind
     her for a driver who had closed it. */
  veraIslandShow();
  $('veraName').textContent = S.aiName || 'Vera';
  const chips = $('aChips');
  if (!chips.childElementCount) {
    VERA_CHIPS.forEach(t => {
      const b = el('button', null, esc(L(t))); b.setAttribute('data-i18n', t);
      b.onclick = () => {
        /* a typed shortcut is a tap session too — it must not close the
           card the second she stops talking */
        VERA.mode = 'tap';
        veraState('heard', L(t));
        veraState('think');
        post('aiText', { text: t, now: veraNowPlaying(), bank: S.profile && S.profile.bank });
      };
      chips.appendChild(b);
    });
  }
  veraLevelLoop();
}
function closeAssistant() {
  S.assistant = false;
  clearTimeout(VERA.idleTimer);
  /* the card does not necessarily go away — with the tablet shut and music
     on it falls back to the now-playing pill, which is the island's resting
     state. veraPaintNp → veraIslandShow decides; there is one place. */
  veraPaintNp();
  veraFocus(false);
  /* the level loop stops on its own (it checks S.assistant), but the
     DEVICE does not — schedule the release, or the mic light stays on */
  veraReleaseSoon();
}

/* What the stereo is doing, sent up with every question. The CLIENT builds
   the rest of VERA's context, but it cannot see the NUI's player — so
   "what is this song" and "add this to my songs" had nothing to work with. */
function veraNowPlaying() {
  try {
    if (S.source === 'radio' && S.stationIdx >= 0) {
      const st = S.radios[S.stationIdx];
      return st ? st.n + ' (car radio)' : '';
    }
    if (typeof MU === 'undefined' || !MU.now) return '';
    const s = muSong(MU.now);
    if (!s) return '';
    return (S.playing ? '' : 'paused: ') + s.t + (s.a ? ' by ' + s.a : '');
  } catch (e) { return ''; }
}

/* ─── static event wiring ───────────────────────────────────── */
function wire() {
  $('btnHome').onclick = () => { setView('home'); S.app = null; markDockCurrent(); };
  $('btnApps').onclick = () => { setView('apps'); S.app = null; S.query = ''; $('appsQuery').value = ''; renderAppsGrid(); markDockCurrent(); };
  $('btnBack').onclick = () => { setView('home'); S.app = null; renderHome(); renderRecents(); markDockCurrent(); };
  $('btnTheme').onclick = () => {
    S.theme = S.theme === 'dark' ? 'light' : 'dark';
    applyTheme();
    persistSettings();
    renderAppsGrid();
    renderHome();
    /* ⚠ CSS cannot reach everything. A screen that writes a colour from
       JS — an inline style on a chip, a <canvas> it paints itself — keeps
       whatever it was given until it is asked again, so the theme switch
       left those bits inverted until you navigated away and back.
       Music is the one exception: it is pure CSS and re-rendering it
       would put a search request back on the wire for a colour change. */
    if (S.app && S.app !== 'music' && SCREEN_RENDER[S.app]) SCREEN_RENDER[S.app]();
  };
  /* the mic button and the orb are the SAME control: click to talk, click
     again to send. Opening the card without arming the mic was the old
     behaviour and it left people clicking a button that did nothing. */
  $('btnAssistant').onclick = veraToggleTalk;
  $('veraOrb').onclick = veraToggleTalk;
  $('veraClose').onclick = closeAssistant;
  /* the drive HUD can be on screen before the unit is ever opened, so its
     corner has to be applied at wire time and not only in onOpen */
  applyHudPos();
  $('appsQuery').oninput = e => { S.query = e.target.value; renderAppsGrid(); };
  $('wgWeather').onclick = () => openApp('weather');
  $('wgMusic').onclick = () => openApp('music');
  $('wgVeh').onclick = () => openApp('vehicle');
  $('wgPlay').onclick = e => { e.stopPropagation(); togglePlay(); };

  $('homeTurnBtn').onclick = () => openApp('nav');
  $('homeEndRoute').onclick = () => { navEnded(); post('endRoute'); vo('ended'); };
  $('homeWeather').onclick = () => openApp('weather');
  $('homeClimate').onclick = () => openApp('climate');
  $('homePhoneLink').onclick = () => openApp('phone');
  $('npPlay').onclick = togglePlay;
  $('npNext').onclick = () => muAdvance(1, false);

  /* one button, and it resets the meter you are LOOKING at — a Reset
     that always hit A while B was on screen would be a trap */
  $('tripReset').onclick = () => tripReset(TRIP.show);
  $('tripTabs').onclick = e => {
    const b = e.target.closest('button[data-m]');
    if (!b || b.dataset.m === TRIP.show) return;
    TRIP.show = b.dataset.m;
    SCREEN_RENDER.trip();
  };
  compassInit();

  $('navQuery').oninput = renderNavList;

  /* ⚠ The maps are built HERE, not in onOpen. Everything below binds
     listeners to them, and wire() runs on DOMContentLoaded — long before the
     first open message — so building them there left every one of these
     handlers bound to nothing at all. */
  if (!TMH) {
    TMH = tmInit('homeMap', 'homeMapWorld', 'homeRouteSvg', 'homeDestPin', 'homeMe');
    TMN = tmInit('navMap', 'navMapWorld', 'navRouteSvg', 'navDestPin', 'navMe');
  }

  /* a manual zoom pins the level for a minute; renderNavRoute reads the pin
     BEFORE it would otherwise auto-zoom, so the press is not undone on the
     next telemetry tick a quarter of a second later */
  $('navZoomIn').onclick = () => tmZoomTo(TMN, S.navPpm * 1.55);
  $('navZoomOut').onclick = () => tmZoomTo(TMN, S.navPpm / 1.55);
  $('navRecentre').onclick = () => tmRecentre(TMN);

  /* tap the map to drop a pin → route to it or save it as a place;
     drag to look around it; scroll to zoom into it */
  tmInteract(TMN, w => setNavPin(w.x, w.y));

  /* ── the home map is a map too ─────────────────────────────────────
     It is the first thing on screen and it was the one thing on screen
     you could not touch. A tap on it now takes you into Navigation with
     that spot already pinned, so "go there" is two presses from the home
     screen instead of a trip through the app grid and a search box. */
  $('homeRecentre').onclick = e => { e.stopPropagation(); tmRecentre(TMH); };
  $('homeZoomIn').onclick = e => { e.stopPropagation(); tmZoomTo(TMH, S.homePpm * 1.55); };
  $('homeZoomOut').onclick = e => { e.stopPropagation(); tmZoomTo(TMH, S.homePpm / 1.55); };
  tmInteract(TMH, w => {
    /* ⚠ the centre is set BEFORE openApp, so the nav map's first paint is
       already on the tapped spot. Painting the car first and correcting
       afterwards makes the map visibly slide across on the way in. */
    TMN.cx = w.x; TMN.cy = w.y; TMN.free = true; TMN.touched = Date.now();
    tmNow(TMN, true);
    openApp('nav');
    setNavPin(w.x, w.y);
    tmPaint(TMN);
    tmSettle(TMN);
    say(L('Pin dropped. Press Go to route there.'));
  });
  /* no name: the client resolves the street the pin landed on, which is what
     the voice reads out */
  $('pinGo').onclick = () => { if (S.pin) { post('navGoXY', { x: S.pin.x, y: S.pin.y }); setNavPin(null); } };
  $('pinSave').onclick = () => {
    if (!S.pin) return;
    const name = ($('favName').value || '').trim() || 'Saved place';
    post('favAdd', { x: S.pin.x, y: S.pin.y, name }).then(list => {
      S.userFavs = list || [];
      $('favName').value = '';
      setNavPin(null);
      SCREEN_RENDER.nav();
    });
  };
  $('pinClear').onclick = () => setNavPin(null);
  $('favSaveHere').onclick = () => {
    if (!S.t || !S.t.pos) return;
    const name = ($('favName').value || '').trim() || 'Home';
    post('favAdd', { x: S.t.pos.x, y: S.t.pos.y, name }).then(list => {
      S.userFavs = list || [];
      $('favName').value = '';
      SCREEN_RENDER.nav();
    });
  };
  $('dialCall').onclick = () => { if (PHONE.dial) startCall({ number: PHONE.dial }); };
  $('dialDel').onclick = () => { PHONE.dial = PHONE.dial.slice(0, -1); $('dialNum').textContent = PHONE.dial || '\u00a0'; };
  $('dialMsg').onclick = () => { if (!PHONE.dial) return; S.threadKey = PHONE.dial; PHONE.compose = false; openApp('messages'); msgEnsureThread(PHONE.dial); };
  $('callEndBtn').onclick = endCall;
  $('callAnswerBtn').onclick = answerCall;
  $('cvAnswer').onclick = answerCall;
  $('cvEnd').onclick = endCall;
  $('phAddBtn').onclick = () => {
    const n = $('phAddName').value.trim(), p = $('phAddNum').value.trim();
    if (!n || !p) { say(L('A name and a number, please'), 'warning'); return; }
    post('phContact', { n, p }).then(res => {
      if (res && res.ok) { $('phAddName').value = ''; $('phAddNum').value = ''; phoneSync(res); say(L('{name} saved', { name: n }), 'success'); }
      else say(L('That number does not look right'), 'warning');
    });
  };
  $('phNearBtn').onclick = () => post('phNearby').then(list => {
    PHONE.nearby = Array.isArray(list) ? list : [];
    if (!PHONE.nearby.length) say(L('Nobody within 25 metres'));
    if (S.app === 'phone') SCREEN_RENDER.phone();
  });
  $('msgNew').onclick = () => { PHONE.compose = true; SCREEN_RENDER.messages(); $('msgToInput').focus(); };
  $('msgToInput').addEventListener('input', msgToSuggest);
  $('msgToInput').addEventListener('keydown', e => { if (e.key === 'Enter') $('msgDraft').focus(); });
  $('threadCall').onclick = () => {
    const th = (S.threads || []).find(t => t.p === S.threadKey);
    if (th) startCall({ number: th.p, name: threadName(th), emergency: emergencyFor(th.p) ? emergencyFor(th.p).label : undefined });
  };
  $('threadDel').onclick = () => {
    const th = (S.threads || []).find(t => t.p === S.threadKey);
    if (!th) return;
    post('phThreadDel', { number: th.p }).then(res => { S.threads = (S.threads || []).filter(t => t.p !== th.p); if (res && res.threads) S.threads = res.threads; S.threadKey = null; SCREEN_RENDER.messages(); });
  };
  /* mute ducks the head unit's own audio for the call; the microphone is
     the voice script's, and the voice script's alone */
  $('callMute').onclick = () => {
    S.callMuted = !S.callMuted;
    $('callMute').classList.toggle('on', S.callMuted);
    $('callMuteIcon').setAttribute('href', S.callMuted ? '#i-voiceoff' : '#i-mic');
    MEDIA.duck = S.callMuted ? 0 : 1;
    if (typeof applyAllVol === 'function') applyAllVol();
    say(S.callMuted ? L('Call muted') : L('Call unmuted'));
  };
  $('msgSend').onclick = sendDraft;
  $('msgDraft').addEventListener('keydown', e => { if (e.key === 'Enter') sendDraft(); });


  /* the engine / lock / lights tiles, the door list, the window slider and
     the open-all chips over the 3D stage are gone: the rail and the zone
     map (vtBuild) replaced them */

  $('dTempUp').onclick = () => { S.climate.driver = Math.min(30, S.climate.driver + 1); if (S.climate.sync) S.climate.pass = S.climate.driver; saveClimate(); renderClimate2(); };
  $('dTempDown').onclick = () => { S.climate.driver = Math.max(15, S.climate.driver - 1); if (S.climate.sync) S.climate.pass = S.climate.driver; saveClimate(); renderClimate2(); };
  $('pTempUp').onclick = () => { S.climate.pass = Math.min(30, S.climate.pass + 1); saveClimate(); renderClimate2(); };
  $('pTempDown').onclick = () => { S.climate.pass = Math.max(15, S.climate.pass - 1); saveClimate(); renderClimate2(); };
  $('seatL').onclick = () => { S.climate.seatL = (S.climate.seatL + 1) % 4; saveClimate(); SCREEN_RENDER.climate(); };
  $('seatR').onclick = () => { S.climate.seatR = (S.climate.seatR + 1) % 4; saveClimate(); SCREEN_RENDER.climate(); };

  $('apScan').onclick = () => {
    post('parkScan').then(spots => {
      S.spots = spots || [];
      if (S.spots.length) {
        S.parkStage = 1;
        const wrap = $('apSpots');
        wrap.innerHTML = '';
        S.spots.forEach(sp => {
          const b = el('button', 'ap-spot',
            `<span class="ap-spotic"><svg width="18" height="18"><use href="#i-park"/></svg></span><span><span class="n">${esc(sp.n)}</span><span class="d">${esc(sp.d)}</span></span>`);
          b.onclick = () => { S.parkStage = 2; S.parkPct = 0; post('parkStart', sp); renderPark(); };
          wrap.appendChild(b);
        });
      }
      renderPark();
    });
  };
  $('apManual').onclick = () => post('parkManual');
  $('apCancel').onclick = () => {
    const finished = S.parkStage === 3;
    S.parkStage = 0; S.parkPct = 0; S.spots = [];
    if (!finished) post('parkCancel');   // "Done" after success just resets the panel
    renderPark();
  };

  $('dgMech').onclick = () => post('requestMech');
  /* Trip A is a meter the driver owns, and there is exactly ONE of it —
     this zeroes the same meter the Trip Computer shows. The odometer
     above it is the one that must never be reset. */
  $('dgTripReset').onclick = () => {
    tripReset('a');
    if (S.app === 'diag') SCREEN_RENDER.diag();
  };
  $('suspSlider').oninput = e => { S.susp = Number(e.target.value); $('suspVal').textContent = S.susp + '%'; };
  $('suspSlider').onchange = () => post('susp', { v: S.susp });
  $('stiffSlider').oninput = e => { S.stiff = Number(e.target.value); $('stiffVal').textContent = S.stiff + '%'; };
  $('stiffSlider').onchange = () => post('stiff', { v: S.stiff });

  $('camLiveBtn').onclick = () => post('camLive', { view: S.camView, overlay: S.camView === 'rear' });

  /* pause keep-input while typing so W/A/S/D stops driving the car */
  document.addEventListener('focusin', e => { if (e.target.matches('input,textarea')) post('typing', { on: true }); });
  document.addEventListener('focusout', e => { if (e.target.matches('input,textarea')) post('typing', { on: false }); });

  $('caPrev').onclick = () => caShift(-1);
  $('caNext').onclick = () => caShift(1);
  $('caToday').onclick = () => {
    const t = caToday();
    CA.view = { y: t.y, m: t.m };
    CA.sel = caKey(t.y, t.m, t.d);
    caCloseForm();
  };
  $('caNew').onclick = () => caOpenForm(null);
  $('caSave').onclick = caSaveEntry;
  $('caCancel').onclick = caCloseForm;
  $('caDelete').onclick = caDeleteEntry;
  [['caTime', 't'], ['caName', 'n'], ['caWhere', 'w']].forEach(([id, k]) => {
    $(id).oninput = e => { if (CA.draft) CA.draft[k] = e.target.value; };
    $(id).addEventListener('keydown', e => {
      if (e.key === 'Enter') { e.target.blur(); caSaveEntry(); }
      if (e.key === 'Escape') { e.target.blur(); caCloseForm(); }
    });
  });

  $('noteTitle').oninput = e => { const n = S.notes[S.note]; if (n) { n.t = e.target.value; saveNotes(); } };
  $('noteBody').oninput = e => { const n = S.notes[S.note]; if (n) { n.b = e.target.value; saveNotes(); } };
  $('noteTitle').onchange = SCREEN_RENDER.notes;
  $('noteNew').onclick = () => { S.notes.unshift({ t: 'New note', b: '' }); S.note = 0; saveNotes(); SCREEN_RENDER.notes(); };
  $('noteDel').onclick = () => { S.notes.splice(S.note, 1); S.note = 0; saveNotes(); SCREEN_RENDER.notes(); };

  $('waPayFuel').onclick = doPayFuel;
  $('fuPay').onclick = doPayFuel;
  $('waPayToll').onclick = () => {
    post('payToll').then(res => {
      if (res && res.ok) { S.profile.bank = res.balance; addTx(N('Toll gate'), -res.amount, '#8e8e93'); }
      if (S.app === 'wallet') SCREEN_RENDER.wallet();
    });
  };

  $('sosCancel').onclick = () => { S.sos = null; post('sosCancel'); SCREEN_RENDER.sos(); };
  $('sosShare').onclick = () => post('shareLocation');
  $('sosTelemetry').onclick = () => say(L('Vehicle telemetry sent to responders'));

  $('gameClose').onclick = () => { stopGame(); $('gameOverlay').classList.remove('on'); S.game = null; };

  $('setThemeBtn').onclick = () => $('btnTheme').onclick();
  $('setUnitsBtn').onclick = () => { S.units = S.units === 'km/h' ? 'mph' : 'km/h'; persistSettings(); SCREEN_RENDER.settings(); renderTopbar(); say(L('set.unitsChanged')); };
  /* live while dragging, saved when the handle is let go — writing KVP on
     every input event of a range slider is fifty writes per drag */
  $('setScale').oninput = e => {
    S.uiScale = clamp(Number(e.target.value) / 100, 0.75, 1.25);
    $('setScaleVal').textContent = Math.round(S.uiScale * 100) + '%';
    fitUnit();
  };
  $('setScale').onchange = () => persistSettings();
  // the Settings switch and the button on the map are the same switch
  $('setVoiceBtn').onclick = () => { toggleNavVoice(); SCREEN_RENDER.settings(); };
  $('navVoiceBtn').onclick = toggleNavVoice;
  $('setVol').oninput = e => {
    S.vol = Number(e.target.value);
    $('setVolVal').textContent = S.vol;
    $('muVol').value = S.vol;
    $('muVolVal').textContent = S.vol;
    applyMyVolume();
  };
  $('setVol').onchange = () => { persistSettings(); post('mxVol', { vol: S.vol }); };
  $('setVoiceVol').oninput = e => { S.voiceVol = Number(e.target.value); $('setVoiceVolVal').textContent = S.voiceVol; };
  $('setVoiceVol').onchange = () => { persistSettings(); vo('start'); };
  // the test speaks a real instruction, so you hear the actual guidance voice
  $('setVoiceTest').onclick = () => navSay('Turn right onto the main road.', 'right');
  $('setCalloutsBtn').onclick = () => { S.callouts = !S.callouts; persistSettings(); SCREEN_RENDER.settings(); say(S.callouts ? L('Distance callouts on') : L('Distance callouts off')); };
  $('setDockReset').onclick = () => {
    S.dock = DOCK_DEFAULT.slice();
    persistSettings();
    renderDock();
    renderDockEditor();
    say(L('Sidebar restored to defaults'), 'success');
  };
  $('setAlarmBtn').onclick = () => {
    S.alarm = !S.alarm;
    persistSettings();
    SCREEN_RENDER.settings();
    say(S.alarm ? L('Car alarm armed when locked') : L('Car alarm off'));
  };
  $('setAlarmHornBtn').onclick = () => {
    S.alarmHorn = !S.alarmHorn;
    persistSettings();
    SCREEN_RENDER.settings();
    say(S.alarmHorn ? L('Alarm horn on') : L('Alarm horn off. Lights only.'));
  };
  $('setAlarmTest').onclick = () => post('alarmTest');

  /* the island opens whatever it is currently showing */
  $('island').onclick = () => {
    if (S.call) { openApp('phone'); return; }
    const r = routeShown(S.t && S.t.route);
    if (r && r.active) { openApp('nav'); return; }
    if (MU && MU.now) { openApp('music'); return; }
    setView('home');
    S.app = null;
  };

  document.addEventListener('keydown', e => {
    if (e.key === 'Escape') {
      if (S.assistant) return closeAssistant();
      if (S.call) return endCall();
      post('close');
    }
  });
}

/* ═══ STARTUP SEQUENCE ═════════════════════════════════════════════
   The unit powering up. The client decides WHEN — it sets `boot` on the
   open payload for the first open of an engine session and on nothing
   else — so all of this has to work out is how long and how loud.

   The chime is a FILE, not an oscillator, and for exactly the reason set
   out at the audio gate further up: CEF will play a media element and
   will not reliably play a WebAudio graph it never let out of
   `suspended`. The parking beeper learned that the hard way.

   Everything visual is declarative — see the .boot block in style.css.
   Script only supplies --boot-dur and the status line, so the sequence
   keeps running on the compositor through the busiest moment the
   resource has (opening the unit builds every screen it owns). */
const BOOT = { t: [], duck: false, wired: false, broken: false, synth: null, said: null };

/* ⚠ THE PROGRESS BAR AND THE STATUS LINES ARE GONE.
   They reported on work that was already finished: everything the unit
   draws is built synchronously inside onOpen(), which runs BEFORE the
   first frame of this sequence. "System check · Vehicle link · Loading
   profile" was three and a half seconds of fiction on every key cycle.
   What is left is a hand-off — see the .boot block in style.css. */
const BOOT_MIN = 350, BOOT_MAX = 2000, BOOT_DEFAULT = 700;
const BOOT_CHIME_MS = 2900;                // the clip's own length, tail included

function bootUnduck() {
  if (!BOOT.duck) return;
  BOOT.duck = false;
  if (typeof MEDIA !== 'undefined') {
    MEDIA.duck = 1;
    if (typeof applyAllVol === 'function') applyAllVol();
  }
}

/* one line in the F8 console beats an hour of guessing. Silence has three
   completely different causes down here and they need different answers. */
function bootReport(msg) {
  if (BOOT.said === msg) return;
  BOOT.said = msg;
  post('bootAudio', { msg: msg });
}

/* The chime, built from scratch, for when the shipped clip does not arrive.
   Same trick the parking beeper uses — a data: URI through a media element —
   which is the one audio path this CEF has never refused. Mono at 32 kHz:
   a fallback wants to be small and certain, not wide. */
function bootChimeWav() {
  const RATE = 32000, DUR = 2.6, n = Math.round(RATE * DUR);
  const buf = new Float32Array(n);
  // an ascending G major arpeggio that lands on the fourth note and holds
  const NOTES = [[392.000, 0.000, 0.58, 0.52], [493.883, 0.125, 0.60, 0.54],
                 [587.330, 0.250, 0.64, 0.57], [783.991, 0.410, 1.40, 0.85]];
  for (let m = 0; m < NOTES.length; m++) {
    const f = NOTES[m][0], t0 = NOTES[m][1], tau = NOTES[m][2], amp = NOTES[m][3];
    const s0 = Math.round(t0 * RATE);
    for (let i = s0; i < n; i++) {
      const t = (i - s0) / RATE;
      let env = Math.exp(-t / tau);
      if (env < 1e-4) break;
      if (t < 0.012) env *= 0.5 - 0.5 * Math.cos(Math.PI * t / 0.012);   // no click
      buf[i] += amp * env * 0.5 * (Math.sin(2 * Math.PI * f * t) * 0.72
                                 + Math.sin(4 * Math.PI * f * t) * 0.20
                                 + Math.sin(6.01 * Math.PI * f * t) * 0.08);
    }
  }
  // the pad underneath is what makes it read "system", not "notification"
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    buf[i] += (1 - Math.exp(-t / 0.20)) * Math.exp(-Math.max(0, t - 0.85) / 0.65)
            * (Math.sin(2 * Math.PI * 97.999 * t) * 0.15
             + Math.sin(2 * Math.PI * 195.998 * t) * 0.06);
  }
  // three taps of space. Walked backwards so each tap reads the DRY signal —
  // forwards it would feed back on itself and ring.
  const TAPS = [[37, 0.34], [71, 0.22], [113, 0.14]];
  for (let k = 0; k < TAPS.length; k++) {
    const d = Math.round(TAPS[k][0] * RATE / 1000), g = TAPS[k][1];
    for (let i = n - 1; i >= d; i--) buf[i] += buf[i - d] * g;
  }
  let peak = 0;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(buf[i]));
  const gain = peak > 0 ? 0.88 / peak : 1;
  const fo = Math.round(0.12 * RATE);

  const bytes = new Uint8Array(44 + n * 2);
  const dv = new DataView(bytes.buffer);
  const tag = (o, s) => { for (let i = 0; i < s.length; i++) bytes[o + i] = s.charCodeAt(i); };
  tag(0, 'RIFF'); dv.setUint32(4, 36 + n * 2, true); tag(8, 'WAVEfmt ');
  dv.setUint32(16, 16, true); dv.setUint16(20, 1, true); dv.setUint16(22, 1, true);
  dv.setUint32(24, RATE, true); dv.setUint32(28, RATE * 2, true);
  dv.setUint16(32, 2, true); dv.setUint16(34, 16, true);
  tag(36, 'data'); dv.setUint32(40, n * 2, true);
  for (let i = 0; i < n; i++) {
    let v = buf[i] * gain;
    if (i > n - fo) v *= (n - i) / fo;
    dv.setInt16(44 + i * 2, clamp(v, -1, 1) * 32000, true);
  }
  let bin = '';
  for (let i = 0; i < bytes.length; i += 4096) {
    bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 4096));
  }
  return 'data:audio/wav;base64,' + btoa(bin);
}

function bootChimeFallback(why) {
  if (BOOT.broken) return;
  BOOT.broken = true;
  bootReport(why + ' — synthesising the chime instead');
  try {
    BOOT.synth = BOOT.synth || bootChimeWav();
    const e = $('bootChime');
    if (e) { e.src = BOOT.synth; e.load(); }
  } catch (err) { bootReport('could not synthesise a chime either: ' + err); }
}

function bootAudioInit() {
  if (BOOT.wired) return;
  BOOT.wired = true;
  const e = $('bootChime');
  if (!e) return;
  e.addEventListener('error', () => bootChimeFallback('sfx/startup.wav would not load'));
  // it may already have failed while we were not listening
  if (e.error) bootChimeFallback('sfx/startup.wav would not load');
}

function bootChime() {
  /* one switch covers it: somebody who turned interface sounds off does
     not want a fanfare every time they turn the key either */
  if (!S.ui) return;
  const e = $('bootChime');
  if (!e) return;
  try {
    /* ⚠ currentTime on an element that has not loaded metadata yet is the
       one line in here that can throw, and it used to sit at the top of a
       try block whose catch swallowed everything after it — including the
       play() call. Seek only when there is something to seek. */
    if (e.readyState > 0) e.currentTime = 0;
    e.volume = clamp((S.vol == null ? 62 : S.vol) / 100, 0.15, 1);
    if (typeof MEDIA !== 'undefined') {
      BOOT.duck = true;
      MEDIA.duck = 0.32;
      if (typeof applyAllVol === 'function') applyAllVol();
    }
    /* ⚠ lift the duck on a TIMER, never on `ended`. A clip the autoplay
       gate refuses is parked in AU.pending and fires no event at all —
       hang the restore on it and the stereo stays half-volume for the
       rest of the drive. */
    BOOT.t.push(setTimeout(bootUnduck, BOOT_CHIME_MS));
    playEl(e);
    /* and say so if nothing came of it. Three causes, one answer each:
       the clip is missing (handled above), the gate refused it, or the
       samples left for a Windows device the player is not listening to
       — which is what /carradiosound is for. */
    BOOT.t.push(setTimeout(() => {
      if (AU.pending.has(e)) {
        bootReport('the chime was refused by the audio gate — click once anywhere on the unit and it will play from then on');
      } else if (e.paused) {
        bootChimeFallback('the chime would not start');
      }
    }, 900));
  } catch (err) {
    bootReport('the chime threw: ' + err);
  }
}

function bootStop() {
  BOOT.t.forEach(clearTimeout);
  BOOT.t = [];
  const el = $('boot');
  if (el) el.classList.remove('on', 'off');
  const chime = $('bootChime');
  if (chime) {
    try { chime.pause(); if (chime.readyState > 0) chime.currentTime = 0; } catch (e) { /* never started */ }
    AU.pending.delete(chime);        // and do not let the gate replay it on the next click
  }
  bootUnduck();
}

function bootRun(o) {
  const el = $('boot');
  if (!el) return;
  bootStop();                        // two boots must never overlap
  void el.offsetWidth;               // …and the display:none between them has to be REAL,
                                     // or a restart is folded away and nothing replays

  /* An old Config.Boot.Duration of 3450 is honoured only up to BOOT_MAX.
     The point of the rewrite is that nobody sits through a splash, and a
     server that has never touched the config should not have to. */
  const ms = clamp(+((o && o.ms) || 0) || BOOT_DEFAULT, BOOT_MIN, BOOT_MAX);
  el.style.setProperty('--boot-dur', ms + 'ms');

  /* Config.Boot.Logo swaps the drawn mark for a server's own image.
     ⚠ setAttribute, not `.hidden`: that is an HTMLElement property, and
     assigning it on an SVG element sets a plain JS field and hides
     nothing — the drawn mark would sit under the picture. */
  const svgMark = $('bootMarkSvg'), imgMark = $('bootMarkImg'), logo = (o && o.logo) || '';
  if (logo) {
    imgMark.src = logo;
    imgMark.removeAttribute('hidden'); svgMark.setAttribute('hidden', '');
  } else {
    imgMark.setAttribute('hidden', ''); svgMark.removeAttribute('hidden');
  }

  el.classList.add('on');            // back into the render tree = every animation from zero

  /* the chime is unchanged and deliberately OUTLASTS the visual: it keeps
     ringing over the home screen, which is what a real car does. The duck
     still lifts on its own timer, never on `ended`. */
  if (!o || o.sound !== false) {
    bootAudioInit();
    BOOT.t.push(setTimeout(bootChime, 60));
  }

  BOOT.t.push(setTimeout(() => {
    el.classList.add('off');
    BOOT.t.push(setTimeout(() => el.classList.remove('on', 'off'), 340));
  }, ms));
}

/* ─── NUI message handling ──────────────────────────────────── */
window.addEventListener('message', ev => {
  const m = ev.data || {};
  if (m.a === 'open') return onOpen(m);
  if (m.a === 'close') return onClose();
  if (m.a === 'unitOff') return onUnitOff(m);
  if (m.a === 'hide') { S.camOverlay = false; clearGuides(); $('camOv').classList.remove('on'); $('ghostOv').classList.remove('on'); $('app').classList.add('hidden'); return; }
  if (m.a === 'show') {
    S.camOverlay = false;
    camMinD = 99;
    beepSolidOff();
    clearGuides();
    $('camOv').classList.remove('on');
    $('ghostOv').classList.remove('on');
    $('unit').classList.remove('unit-gone');
    $('app').classList.remove('hidden');
    return;
  }
  if (m.a === 'ghostUi') {
    S.parkStage = 0;                 // fresh manoeuvre — stage 3 must not stick
    S.parkPct = 0;
    $('unit').classList.add('unit-gone');
    $('ghostOv').classList.add('on');
    $('app').classList.remove('hidden');
    return;
  }
  if (m.a === 'cg') return drawGuides(m);
  if (m.a === 'overlayCam') {
    S.camOverlay = true;
    clearGuides();
    camMinD = 99;              // never open on the last session's alarm
    beepNext = 0;
    S.camOvView = m.view || 'rear';
    $('camOv').dataset.view = S.camOvView;
    $('ovTitle').textContent = S.camOvView === 'rear' ? L('Rear camera') : S.camOvView === 'dash' ? L('Dash camera') : S.camOvView === 'front' ? L('Front camera') : S.camOvView === 'left' ? L('Left camera') : S.camOvView === 'right' ? L('Right camera') : S.camOvView === 'top' ? L('Top camera') : L(S.camOvView[0].toUpperCase() + S.camOvView.slice(1) + ' camera');
    $('ovDistTag').textContent = S.camOvView === 'rear' ? L('REAR') : L('FRONT');
    $('unit').classList.add('unit-gone');
    $('camOv').classList.add('on');
    $('app').classList.remove('hidden');
    return;
  }
  /* the slim tick the client keeps sending while the tablet is shut:
     it drives the spoken guidance AND the drive HUD */
  if (m.a === 'nav') {
    /* the theme arrives on this tick too (see the Lua): before the first
       open nothing else has told the page which one the driver uses, and
       the drive HUD lives outside the unit, keyed on the root's data-theme */
    if (m.theme && (m.theme === 'light' || m.theme === 'dark') && document.documentElement.dataset.theme !== m.theme) {
      document.documentElement.dataset.theme = m.theme;
      if (!S.open) S.theme = m.theme;
    }
    /* and the accent, for the arrow disc: before the first open only the
       stylesheet's default brand blue is on the root */
    if (!S.open && typeof m.accent === 'string' && /^#[0-9a-f]{6}$/i.test(m.accent)
        && document.documentElement.style.getPropertyValue('--accent') !== m.accent) {
      document.documentElement.style.setProperty('--accent', m.accent);
    }
    HUD.route = m.r || null;
    if (m.fuel != null) HUD.fuel = m.fuel;
    /* the prompt timing needs speed; with the unit shut this tick is the
       only place it arrives, so hand it to navVoiceTick on the route */
    if (m.r && m.speed != null) m.r.speed = m.speed;
    navFeed(m.r);
    /* ⚠ the VOICE gate belongs on the talking, not on the tracking. The
       arrival latch has to see the route end whether or not she is going
       to say so, or muting the guidance also loses the "Arrived" card. */
    navVoiceTick(m.r);
    /* ⚠ AND THE CALENDAR. This is the only tick that exists with the
       tablet shut, which is exactly when a reminder has to arrive — an
       entry you are told about only once you happen to open the unit is
       not a reminder. The clock rides this message for that reason. */
    if (m.ch != null) caReminderTick(m.cy, m.cmo, m.cd, m.ch, m.cm);
    hudUpdate();
    return;
  }
  if (m.a === 'ai') {
    if (m.s === 'listen') { veraStart('hold'); return; }
    if (m.s === 'stop') { veraStop(); return; }
    /* /vera — no key held, so it is a tap session */
    if (m.s === 'wake') { veraToggleTalk(); return; }
    if (m.s === 'thinking') { openAssistant(); veraState('think'); return; }
    if (m.s === 'heard') { openAssistant(); veraState('heard', m.text); return; }
    if (m.s === 'error') { openAssistant(); veraState('error', m.text); return; }
    return;
  }
  /* ⚠ THE CORNER BELONGS TO THE CAR. Out of the seat, VERA and the
     now-playing pill come down — the stereo keeps playing (it is the car's,
     not the screen's) but a head unit floating over the pavement is not a
     head unit. The client edge-triggers these; see the watchdog in main.lua. */
  if (m.a === 'onFoot') {
    S.inCar = false;
    /* ⚠ EVERYTHING GOES. The tablet is already shut by the client; this
       takes the corner (turn card + island), the call card and any overlay
       with it. The root attribute is a CSS kill-switch (see style.css) so
       nothing drawn at screen level can outlive the seat, whatever its own
       show/hide logic says. A call in progress carries on (voice and the
       Y/N keys still work); only its card hides. */
    document.documentElement.dataset.onfoot = '1';
    closeAssistant();
    veraPaintNp();
    hudUpdate();
    if (S.call) callPaint(S.call);
    return;
  }
  if (m.a === 'inCar') {
    S.inCar = true;
    delete document.documentElement.dataset.onfoot;
    veraPaintNp();
    hudUpdate();
    if (S.call) callPaint(S.call);
    return;
  }
  if (m.a === 'aiCfg') return veraApplyCfg(m.ai);
  if (m.a === 'aiVoice') return veraVoice(m.clip);
  if (m.a === 'navVoice') return navVoiceIn(m.clip);
  if (m.a === 'soundCheck') return soundCheck();
  if (m.a === 'avatar') {
    S.avatar = m.url || null;
    paintMe('hInitials');
    if ($('storeAva')) paintMe('storeAva');
    return;
  }
  if (m.a === 'phone') { if (m.state) phoneSet(m.state); return; }
  if (m.a === 'phoneCall') return phoneCall(m);
  if (m.a === 'phoneMsg') return phoneMsgIn(m.m);
  if (m.a === 'phoneSync') return phoneSync(m);
  if (m.a === 'aiDo') return veraDo(m);
  // mplay / mstop / mvol / mseek / mtick — the shared vehicle stereo
  if (typeof muNui === 'function' && muNui(m)) return;
  if (m.a === 't') return onTick(m.t);
  if (m.a === 'profile') {
    S.profile = m.p || S.profile;
    if (m.face) S.face = m.face;
    $('hPlayer').textContent = S.profile.name;
    paintMe('hInitials');
    if (S.app === 'store') SCREEN_RENDER.store();
    if (S.app === 'wallet') SCREEN_RENDER.wallet();
    if (S.app === 'settings') SCREEN_RENDER.settings();
    return;
  }
  if (m.a === 'parkPct') {
    S.parkPct = m.pct || 0;
    if (S.parkPct > 0 && S.parkStage < 2) S.parkStage = 2;   // manual placement flow
    if (m.done && S.parkStage !== 3) { S.parkStage = 3; vo('parked'); }
    if (m.fail) { S.parkStage = 0; S.spots = []; }
    if (S.app === 'autopark') renderPark();
    return;
  }
});

function onOpen(m) {
  S.open = true;
  audioCtx();        // the unit was opened by a keypress — try the gate now
  unlockAudio();
  beepInit();        // render the beeper tones before the first one is due
  // defensive: never start a session with a stale overlay covering the unit
  S.camOverlay = false;
  beepSolidOff();
  clearGuides();
  $('camOv').classList.remove('on');
  $('ghostOv').classList.remove('on');
  $('unit').classList.remove('unit-gone');
  loadLocal();                       // BEFORE the tracks merge below
  const st = m.settings || {};
  S.theme = st.theme || 'dark';
  S.accent = st.accent || '#0088FF';
  S.units = st.units || 'km/h';
  S.vol = st.vol != null ? st.vol : 62;
  S.voice = st.voice !== false;
  S.voiceVol = st.voiceVol != null ? st.voiceVol : 80;
  S.callouts = st.callouts !== false;
  S.ui = st.ui !== false;
  S.uiScale = clamp(Number(st.uiScale) || 1, 0.75, 1.25);
  /* ⚠ THE LANGUAGE IS SET BEFORE ANYTHING IS RENDERED. Every render
     function below calls L(), so the locale has to be live before the
     first of them runs — otherwise the unit paints itself in English
     and only corrects on the next tick, which is a visible flicker of
     the wrong language on every single open. */
  S.locale = st.locale || 'en';
  setLocale(S.locale);
  applyI18n();
  /* Lua hands JSON back as an object with 1-based keys when the array was
     empty, so insist on a real array before trusting it. An empty rail IS
     a valid choice, which is why the test is Array.isArray and not length. */
  S.dock = Array.isArray(st.dock) ? st.dock.filter(x => typeof x === 'string') : null;
  S.hudPos = HUD_POS[st.hudPos] ? st.hudPos : 'tl';
  S.alarm = st.alarm !== false;
  S.alarmHorn = st.alarmHorn !== false;
  applyHudPos();
  S.veh = m.veh || S.veh;
  /* Trip A belongs to a session in one car — a different plate is a
     different trip, so the driver's zero does not follow them across */
  if (!S.tripPlate || S.tripPlate !== S.veh.plate) { S.tripZero = 0; S.tripPlate = S.veh.plate; }
  S.face = m.face || S.face || null;
  S.climate = m.climate || S.climate;
  S.places = m.places || [];
  S.favs = m.favs || [];
  S.userFavs = m.userFavs || [];
  S.pin = null;
  S.fuelStations = m.fuelStations || [];
  S.contacts = m.contacts || [];
  phoneLoad();
  if (S.call) callPaint(S.call);
  // the shipped tracks join the library the driver already built, and the
  // Music app learns which search engines this server offers (muLoad ran
  // inside loadLocal above, so renames are already in place). The line under
  // the app title names the engines that are actually switched on.
  const mApp = APPS.find(x => x.id === 'music');
  const mHint = muOnOpen(m);
  if (mApp) mApp.hint = mHint;
  S.radios = m.radios || [];
  S.jobs = m.jobs || [];
  S.events = m.events || [];
  S.features = m.features || S.features;
  S.tollPrice = m.tollPrice || 12;
  S.aiName = m.aiName || 'Vera';
  /* the unit only opens from a seat, so this is the cheapest possible resync
     of the on-foot latch — one that does not depend on the watchdog's edge */
  S.inCar = true;
  veraApplyCfg(m.ai);

  if (!TMH) {
    TMH = tmInit('homeMap', 'homeMapWorld', 'homeRouteSvg', 'homeDestPin', 'homeMe');
    TMN = tmInit('navMap', 'navMapWorld', 'navRouteSvg', 'navDestPin', 'navMe');
  }
  applyTheme();
  fitUnit();
  buildWave();
  renderDock();
  renderAppsGrid();
  renderRecents();

  $('hVehName').textContent = S.veh.label;
  $('hPlate').textContent = S.veh.plate;
  paintMe('hInitials');
  renderIsland();
  $('muVol').value = S.vol;
  $('muVolVal').textContent = S.vol;

  setView('home');
  S.app = null;
  /* ⚠ ARMED BEFORE #app IS UNHIDDEN, and in the same task, so no frame
     is painted between the two: the driver must never catch a glimpse of
     the home screen ahead of the boot that is supposed to be revealing
     it. The else branch matters just as much — an open that is NOT a
     boot has to clear whatever the last one left behind. */
  if (m.boot) bootRun(m.boot); else bootStop();
  $('app').classList.remove('hidden');
  /* ⚠ and take the drive HUD DOWN. It is drawn outside #app and above it,
     and the client stops sending the tick that would otherwise refresh it
     the moment the tablet opens — so without this the turn card stayed
     painted over the top-left of the unit for the whole session. onClose
     has always had the matching call; open never did. */
  hudUpdate();
}

function onClose() {
  S.open = false;
  /* a call does not end because the screen went off: the corner card
     takes it over (callPaint reads S.open) */
  if (S.call) callPaint(S.call);
  bootStop();              // shutting the unit mid-boot takes the chime with it
  // a close arriving mid-overlay must not brick the next session
  S.camOverlay = false;
  beepSolidOff();          // a continuous alarm must never outlive the view
  clearGuides();
  $('camOv').classList.remove('on');
  $('ghostOv').classList.remove('on');
  $('unit').classList.remove('unit-gone');
  // music keeps playing — the car stereo doesn't stop when you pocket the tablet
  // …but its floating bits must not survive to reappear on the next open
  muCloseDialog();
  muCloseMenu();
  $('callOverlay').classList.remove('on');
  closeAssistant();
  stopGame();
  $('gameOverlay').classList.remove('on');
  $('app').classList.add('hidden');
  hudUpdate();             // the drive HUD takes over the moment the unit shuts
}

/* ═══ THE CAR IS A WRECK ═══════════════════════════════════════════
   The counterpart of CPWreck() on the client. onClose() is deliberately
   NOT enough here: it is the "you pocketed the tablet" path and it
   leaves the music running on purpose, because the car stereo does not
   stop when you put the screen away. A destroyed car is the opposite
   case — nothing about that vehicle is allowed to still be making a
   noise, and the reason the report exists is that the track kept
   playing over the fire.

   So this takes down every sound the page owns, one by one, and then
   wipes the state that would otherwise redraw a HUD, speak a turn or
   resume a track for a car that is not there any more.

   Every step is wrapped: this arrives at the worst possible moment (a
   screen mid-render, a stream mid-load, the assistant listening) and a
   throw in the middle would leave the rest of the sounds playing, which
   is the exact failure it is here to prevent. */
function onUnitOff(m) {
  /* 1 · the stereo, and anything else the media engine is rendering */
  try { if (typeof muKillAll === 'function') muKillAll(); } catch (e) { }
  /* 2 · the spoken guidance, mid-sentence if need be */
  try { voicePlayer.pause(); voicePlayer.currentTime = 0; } catch (e) { }
  NAVV.pending = null;
  if (NAVV.timer) { clearTimeout(NAVV.timer); NAVV.timer = null; }
  NAVV.speaking = false;
  /* 3 · the parking beeper, which is its own audio element */
  try { beepSolidOff(); } catch (e) { }
  camMinD = 99;
  /* 4 · the boot chime, if the unit was still starting up when it died */
  try { bootStop(); } catch (e) { }
  /* 5 · the assistant */
  try { closeAssistant(); } catch (e) { }
  try { veraStop(); } catch (e) { }

  /* the route state, so nothing redraws a turn for a car that is gone */
  HUD.route = null;
  ARRIVE.was = null; ARRIVE.card = null;
  NV.active = false; NV.arrived = true; NV.lastDist = 99999;
  NV.spokeAt = 0; NV.junKey = null; NV.pendDir = null; NV.dirOk = null;
  S.t = null;

  /* and finally the screen itself */
  onClose();
  const hud = $('hud');
  if (hud) hud.classList.remove('on');
  /* nothing about a wrecked car is still playing, so the island goes too */
  const ov = $('veraOv');
  if (ov) ov.classList.remove('on', 'np', 'talking');
}

function onTick(t) {
  S.t = t;
  navFeed(t.route);
  navVoiceTick(t.route);
  /* keep the HUD's copy fresh while the unit is open, so shutting it
     shows the right turn immediately instead of up to 600ms of stale */
  HUD.route = t.route || null;
  HUD.fuel = t.fuel;
  /* the calendar speaks off the same clock its entries are written
     against — before the camera early-return, because a reminder is
     not less due while you are looking at the reversing camera */
  caReminderTick(t.year, t.month, t.day, t.clockH, t.clockM);
  if (S.camOverlay) { updateCamOv(t); return; }
  renderTopbar();
  if (S.view === 'home') renderHome();
  if (S.view === 'apps') renderHomeWidgets();
  tripTick(t);              // integrates whether or not the app is open
  if (S.app === 'vehicle') SCREEN_RENDER.vehicle();
  if (S.app === 'trip') SCREEN_RENDER.trip();
  if (S.app === 'compass') SCREEN_RENDER.compass();
  if (S.app === 'cameras') renderCamerasTick();
  if (S.app === 'diag') SCREEN_RENDER.diag();
  if (S.app === 'weather') SCREEN_RENDER.weather();
  if (S.app === 'fuel') renderFuelSide();
  if (S.app === 'nav') renderNavRoute();
  if (S.app === 'sos') { $('sosLoc').textContent = (t.street || '—') + ' · ' + (t.district || ''); }
  if (S.app === 'arcade') renderArcadeTick();
}

document.addEventListener('DOMContentLoaded', () => {
  wire();
  fitUnit();
});

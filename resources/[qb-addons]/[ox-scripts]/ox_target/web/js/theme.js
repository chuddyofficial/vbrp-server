// ─────────────────────────────────────────────────────────────
//  Shared theming: indicator markup + config → CSS variables.
//  Used by the live targeting layer (main.js) and the Target
//  Studio (studio.js) so the preview is always pixel-identical.
// ─────────────────────────────────────────────────────────────

// The "eye" (default) is a hand-drawn stroke eye — no crosshair.
export const RETICLES = {
  eye: `<svg viewBox="0 0 64 64" class="r-eyesvg">
    <path class="e-lid e-lid-top" d="M6 32 C 16 13.5, 48 13.5, 58 32" />
    <path class="e-lid e-lid-bot" d="M6 32 C 16 50.5, 48 50.5, 58 32" />
    <circle class="e-iris" cx="32" cy="32" r="10" />
    <circle class="e-pupil" cx="32" cy="32" r="4.2" />
    <circle class="e-glint" cx="35.5" cy="28.5" r="1.7" />
  </svg>`,
  iris: `<svg viewBox="0 0 64 64" class="r-eyesvg">
    <circle class="e-ring-out" cx="32" cy="32" r="13" />
    <circle class="e-ring-dash" cx="32" cy="32" r="7.5" />
    <circle class="e-pupil" cx="32" cy="32" r="3" />
  </svg>`,
  dot: `<span class="r-dot r-dot-lg"></span>`,
  ring: `<span class="r-ring"></span><span class="r-dot"></span>`,
  diamond: `<span class="r-diamond"></span><span class="r-dot"></span>`,
  reticle: `<span class="r-ring"></span><span class="r-tick r-tick-t"></span><span class="r-tick r-tick-r"></span><span class="r-tick r-tick-b"></span><span class="r-tick r-tick-l"></span><span class="r-dot"></span>`,
  crosshair: `<span class="r-line r-line-t"></span><span class="r-line r-line-r"></span><span class="r-line r-line-b"></span><span class="r-line r-line-l"></span><span class="r-dot"></span>`,
};

export const EYE_STYLES = Object.keys(RETICLES);

export const FONTS = {
  Inter: "'Inter', sans-serif",
  Rajdhani: "'Rajdhani', sans-serif",
  Oswald: "'Oswald', sans-serif",
  Nunito: "'Nunito', sans-serif",
};

export function hexToRgb(hex) {
  if (typeof hex !== "string") return null;
  let h = hex.replace("#", "").trim();
  if (h.length === 3) h = h.split("").map((c) => c + c).join("");
  if (h.length < 6) return null;
  const n = parseInt(h.slice(0, 6), 16);
  if (Number.isNaN(n)) return null;
  return `${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}`;
}

export function reticleMarkup(style) {
  const key = RETICLES[style] ? style : "eye";
  return `<span class="reticle">${RETICLES[key]}</span>`;
}

// Renders the indicator into every `.eye` element on the page (the fixed
// in-game one and, when the Studio is open, the preview clone).
export function renderEye(style) {
  const key = RETICLES[style] ? style : "eye";
  document.querySelectorAll(".eye").forEach((el) => {
    el.dataset.style = key;
    el.innerHTML = reticleMarkup(key);
  });
}

const root = document.documentElement;

function setVar(name, value) {
  if (value !== undefined && value !== null && value !== "") root.style.setProperty(name, value);
}

// Applies a config object (theme/eye/animation) as live CSS variables.
// `sound` is handled by the caller (audio.js) — this module is DOM-only.
export function applyConfig(cfg) {
  if (!cfg) return;

  const t = cfg.theme;
  if (t) {
    setVar("--accent", t.accent);
    setVar("--accent-dark", t.accentDark);
    setVar("--surface", t.surface);
    setVar("--surface-raised", t.surfaceRaised);
    setVar("--border", t.border);
    setVar("--text", t.text);
    setVar("--text-muted", t.textMuted);
    setVar("--icon-color", t.iconColor || t.accent);
    if (t.panelOpacity !== undefined) setVar("--panel-opacity", t.panelOpacity);
    if (t.radius !== undefined) setVar("--radius", `${t.radius}px`);
    if (t.width !== undefined) setVar("--card-width", `${t.width}px`);
    setVar("--font", FONTS[t.font] || t.font);

    const accentRgb = hexToRgb(t.accent);
    if (accentRgb) setVar("--accent-rgb", accentRgb);
    const surfRgb = hexToRgb(t.surface);
    if (surfRgb) setVar("--surface-rgb", surfRgb);
    const raisedRgb = hexToRgb(t.surfaceRaised);
    if (raisedRgb) setVar("--surface-raised-rgb", raisedRgb);
  }

  const e = cfg.eye;
  if (e) {
    if (e.size !== undefined) setVar("--eye-size", `${e.size}px`);
    setVar("--eye-color", e.color);
    setVar("--eye-hover", e.hoverColor || (t && t.accent));

    document.querySelectorAll(".eye").forEach((el) => {
      el.dataset.pulse = e.pulse ? "1" : "0";
      el.dataset.spin = e.spin ? "1" : "0";
    });
    renderEye(e.style);
  }

  const a = cfg.animation;
  if (a) {
    if (a.preset) document.body.dataset.anim = a.preset;
    if (a.hover) document.body.dataset.hover = a.hover;
    document.body.dataset.stagger = a.stagger ? "1" : "0";
    if (a.speed !== undefined) setVar("--anim-speed", a.speed);
  }
}

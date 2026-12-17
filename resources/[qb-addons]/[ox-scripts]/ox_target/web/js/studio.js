// ─────────────────────────────────────────────────────────────
//  Target Studio (/oxtarget)
//  Full visual customization of ox_target: template gallery,
//  theme, indicator, animations and sounds — with a live preview.
//  Product chrome uses fixed Apex tokens; only the preview follows
//  the draft. Saving syncs server-side to every player.
// ─────────────────────────────────────────────────────────────
import { fetchNui } from "./fetchNui.js";
import { applyConfig, reticleMarkup, FONTS } from "./theme.js";
import { setSoundConfig, playHover, playSelect } from "./audio.js";

const rootEl = document.getElementById("studio-root");
const clone = (o) => JSON.parse(JSON.stringify(o));

let L = {};
let saved = null;
let draft = null;
let targetsCount = 0;
let currentTab = "templates";
let ui = null; // { overlay, pane, dirtyBadge, saveBtn, pvScene, pvEye, pvOptions, resetBtn }
let resetArmed = null;

const t = (key, fallback) => L[key] || fallback;

// ── Templates ────────────────────────────────────────────────────────────────
const TEMPLATES = [
  {
    id: "apex",
    name: "Apex",
    tag: "Assinatura do servidor",
    theme: { accent: "#1F5EFF", accentDark: "#0048F0", surface: "#0A0A0B", surfaceRaised: "#1A1A1B", border: "#26262A", text: "#F4F4F5", textMuted: "#A8A8AD", iconColor: "#5C7AFF", panelOpacity: 0.94, radius: 10, width: 220, font: "Inter" },
    eye: { style: "eye", size: 34, color: "#C6C6CC", hoverColor: "#1F5EFF", pulse: true, spin: false },
    animation: { preset: "glide", speed: 1, stagger: true, hover: "glow" },
  },
  {
    id: "tarkov",
    name: "Tarkov",
    tag: "Dourado do inventário",
    theme: { accent: "#B89150", accentDark: "#7D6230", surface: "#15130C", surfaceRaised: "#26241A", border: "#2E2A1C", text: "#D2C6A6", textMuted: "#9C9176", iconColor: "#B89150", panelOpacity: 0.9, radius: 8, width: 215, font: "Rajdhani" },
    eye: { style: "eye", size: 32, color: "#9C9176", hoverColor: "#B89150", pulse: true, spin: false },
    animation: { preset: "slide", speed: 1, stagger: true, hover: "slide" },
  },
  {
    id: "ghost",
    name: "Ghost",
    tag: "Minimal monocromático",
    theme: { accent: "#E8E8EC", accentDark: "#ABABB3", surface: "#0B0B0D", surfaceRaised: "#161618", border: "#242428", text: "#F2F2F4", textMuted: "#8E8E96", iconColor: "#E8E8EC", panelOpacity: 0.88, radius: 6, width: 200, font: "Inter" },
    eye: { style: "iris", size: 30, color: "#9A9AA2", hoverColor: "#FFFFFF", pulse: false, spin: false },
    animation: { preset: "fade", speed: 0.9, stagger: false, hover: "fill" },
  },
  {
    id: "neon",
    name: "Neon",
    tag: "Ciano cyber",
    theme: { accent: "#22D3EE", accentDark: "#0891B2", surface: "#060B10", surfaceRaised: "#0D1620", border: "#14283A", text: "#E6FAFF", textMuted: "#7FA3B5", iconColor: "#22D3EE", panelOpacity: 0.92, radius: 12, width: 225, font: "Rajdhani" },
    eye: { style: "iris", size: 34, color: "#7FA3B5", hoverColor: "#22D3EE", pulse: true, spin: true },
    animation: { preset: "pop", speed: 1.1, stagger: true, hover: "glow" },
  },
  {
    id: "crimson",
    name: "Crimson",
    tag: "Vermelho agressivo",
    theme: { accent: "#EF4444", accentDark: "#B91C1C", surface: "#100A0A", surfaceRaised: "#1C1212", border: "#2E1A1A", text: "#F8ECEC", textMuted: "#B08D8D", iconColor: "#F87171", panelOpacity: 0.93, radius: 10, width: 220, font: "Oswald" },
    eye: { style: "eye", size: 34, color: "#B08D8D", hoverColor: "#EF4444", pulse: true, spin: false },
    animation: { preset: "slide", speed: 1, stagger: true, hover: "slide" },
  },
  {
    id: "emerald",
    name: "Emerald",
    tag: "Verde limpo",
    theme: { accent: "#34C77B", accentDark: "#1E9E5C", surface: "#090D0B", surfaceRaised: "#121B16", border: "#1B2E24", text: "#ECF7F1", textMuted: "#8FAF9F", iconColor: "#4ADE80", panelOpacity: 0.93, radius: 10, width: 220, font: "Inter" },
    eye: { style: "eye", size: 34, color: "#8FAF9F", hoverColor: "#34C77B", pulse: true, spin: false },
    animation: { preset: "glide", speed: 1, stagger: true, hover: "glow" },
  },
  {
    id: "royal",
    name: "Royal",
    tag: "Roxo premium",
    theme: { accent: "#8B5CF6", accentDark: "#6D28D9", surface: "#0C0A12", surfaceRaised: "#17131F", border: "#251D33", text: "#F2EDFB", textMuted: "#A79BC4", iconColor: "#A78BFA", panelOpacity: 0.93, radius: 12, width: 222, font: "Nunito" },
    eye: { style: "iris", size: 34, color: "#A79BC4", hoverColor: "#8B5CF6", pulse: true, spin: false },
    animation: { preset: "rise", speed: 1, stagger: true, hover: "lift" },
  },
  {
    id: "amber",
    name: "Amber",
    tag: "Laranja quente",
    theme: { accent: "#F59E0B", accentDark: "#C77708", surface: "#0F0C08", surfaceRaised: "#1D1710", border: "#2E2418", text: "#F8F1E7", textMuted: "#B3A48C", iconColor: "#FBBF24", panelOpacity: 0.93, radius: 8, width: 218, font: "Oswald" },
    eye: { style: "eye", size: 34, color: "#B3A48C", hoverColor: "#F59E0B", pulse: true, spin: false },
    animation: { preset: "pop", speed: 1, stagger: true, hover: "glow" },
  },
];

// ── Tiny DOM helpers ─────────────────────────────────────────────────────────
function el(tag, cls, html) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (html !== undefined) n.innerHTML = html;
  return n;
}

function getPath(obj, path) {
  return path.split(".").reduce((o, k) => (o ? o[k] : undefined), obj);
}

function setPath(obj, path, value) {
  const keys = path.split(".");
  const last = keys.pop();
  keys.reduce((o, k) => o[k], obj)[last] = value;
}

function hexA(hex, a) {
  let h = String(hex).replace("#", "");
  if (h.length === 3) h = h.split("").map((c) => c + c).join("");
  const n = parseInt(h.slice(0, 6), 16);
  return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${a})`;
}

// ── Draft lifecycle ──────────────────────────────────────────────────────────
function isDirty() {
  return JSON.stringify(draft) !== JSON.stringify(saved);
}

function refreshDirty() {
  const dirty = isDirty();
  ui.dirtyBadge.classList.toggle("on", dirty);
  ui.saveBtn.disabled = !dirty;
}

function applyDraft(rebuildOptions) {
  applyConfig(draft);
  setSoundConfig(draft.sound);
  if (rebuildOptions) buildPreviewOptions();
  refreshDirty();
}

// ── Preview ──────────────────────────────────────────────────────────────────
function previewMocks() {
  return [
    { icon: "fa-solid fa-door-open", label: t("preview_opt1", "Abrir porta") },
    { icon: "fa-solid fa-comment", label: t("preview_opt2", "Falar") },
    { icon: "fa-solid fa-magnifying-glass", label: t("preview_opt3", "Revistar") },
  ];
}

function buildPreviewOptions() {
  ui.pvOptions.innerHTML = "";
  previewMocks().forEach((m, i) => {
    const card = el("div", "option-container");
    card.style.setProperty("--i", i);
    card.innerHTML = `<span class="option-chip"><i class="fa-fw ${m.icon} option-icon"></i></span><p class="option-label">${m.label}</p><i class="fa-solid fa-chevron-right option-chevron"></i>`;
    card.addEventListener("mouseenter", playHover);
    card.addEventListener("click", playSelect);
    ui.pvOptions.appendChild(card);
  });
}

function setPreviewState(sim) {
  ui.pvScene.dataset.state = sim ? "hover" : "idle";
  ui.pvEye.classList.toggle("eye-hover", sim);
  if (sim) buildPreviewOptions();
}

// ── Field factories ──────────────────────────────────────────────────────────
function colorField(label, path) {
  const fld = el("div", "fld");
  fld.appendChild(el("span", "fld-label", label));

  const box = el("div", "color-box");
  const swatch = el("label", "swatch");
  const input = document.createElement("input");
  input.type = "color";
  const chip = el("span", "swatch-chip");
  swatch.append(input, chip);

  const hex = document.createElement("input");
  hex.type = "text";
  hex.className = "hex-input";
  hex.maxLength = 7;
  hex.spellcheck = false;

  const current = String(getPath(draft, path) || "#ffffff");
  input.value = current;
  hex.value = current.toLowerCase();
  chip.style.background = current;

  const commit = (val) => {
    setPath(draft, path, val);
    chip.style.background = val;
    applyDraft(false);
  };

  input.addEventListener("input", () => {
    hex.value = input.value.toLowerCase();
    commit(input.value);
  });

  hex.addEventListener("input", () => {
    let v = hex.value.trim();
    if (v && v[0] !== "#") v = "#" + v;
    if (/^#[0-9a-fA-F]{6}$/.test(v)) {
      input.value = v;
      commit(v);
    }
  });

  box.append(swatch, hex);
  fld.appendChild(box);
  return fld;
}

function sliderField(label, path, min, max, opts) {
  const { unit = "", scale = 1, decimals = 0, rebuild = false } = opts || {};
  const fld = el("div", "fld");
  const row = el("div", "fld-row");
  row.appendChild(el("span", "fld-label", label));
  const val = el("span", "fld-val");
  row.appendChild(val);
  fld.appendChild(row);

  const rng = document.createElement("input");
  rng.type = "range";
  rng.className = "rng";
  rng.min = min;
  rng.max = max;
  rng.step = decimals ? "0.01" : "1";

  const current = (Number(getPath(draft, path)) || 0) * scale;
  rng.value = current;

  const paint = () => {
    const pct = ((rng.value - min) / (max - min)) * 100;
    rng.style.setProperty("--val", pct + "%");
    val.textContent = Math.round(rng.value) + unit;
  };
  paint();

  rng.addEventListener("input", () => {
    paint();
    setPath(draft, path, parseFloat((rng.value / scale).toFixed(3)));
    applyDraft(rebuild);
  });

  fld.appendChild(rng);
  return fld;
}

function switchRow(label, path, onChange) {
  const row = el("label", "sw-row");
  row.appendChild(el("span", "", label));
  const sw = el("span", "sw");
  const input = document.createElement("input");
  input.type = "checkbox";
  input.checked = !!getPath(draft, path);
  sw.append(input, el("i", ""));
  row.appendChild(sw);

  input.addEventListener("change", () => {
    setPath(draft, path, input.checked);
    applyDraft(false);
    if (onChange) onChange(input.checked);
  });
  return row;
}

function segField(label, path, options, rebuild) {
  const fld = el("div", "fld");
  if (label) fld.appendChild(el("span", "fld-label", label));
  const seg = el("div", "seg");

  const paint = () => {
    seg.querySelectorAll("button").forEach((b) => b.classList.toggle("active", b.dataset.v === String(getPath(draft, path))));
  };

  options.forEach((o) => {
    const b = el("button", "", o.label);
    b.type = "button";
    b.dataset.v = o.value;
    b.addEventListener("click", () => {
      setPath(draft, path, o.value);
      paint();
      applyDraft(rebuild);
    });
    seg.appendChild(b);
  });

  fld.appendChild(seg);
  paint();
  return fld;
}

function selectField(label, path, options) {
  const fld = el("div", "fld");
  fld.appendChild(el("span", "fld-label", label));
  const sel = document.createElement("select");
  sel.className = "st-select";
  options.forEach((o) => {
    const opt = document.createElement("option");
    opt.value = o.value;
    opt.textContent = o.label;
    sel.appendChild(opt);
  });
  sel.value = String(getPath(draft, path));
  sel.addEventListener("change", () => {
    setPath(draft, path, sel.value);
    applyDraft(false);
  });
  fld.appendChild(sel);
  return fld;
}

function section(title) {
  const sec = el("div", "st-sec");
  sec.appendChild(el("div", "st-sec-title", title));
  return sec;
}

// ── Panes ────────────────────────────────────────────────────────────────────
function buildTemplatesPane(pane) {
  const sec = section(t("tab_templates", "Templates"));
  const grid = el("div", "tpl-grid");

  TEMPLATES.forEach((tpl) => {
    const card = el("button", "tpl-card");
    card.type = "button";
    card.style.setProperty("--tpl-accent", tpl.theme.accent);
    if (draft.theme.accent.toLowerCase() === tpl.theme.accent.toLowerCase()) card.classList.add("active");

    const scene = el("div", "tpl-scene");
    scene.style.background = `radial-gradient(130% 110% at 82% 0%, ${hexA(tpl.theme.accent, 0.18)} 0%, transparent 58%), linear-gradient(180deg, ${tpl.theme.surfaceRaised}, ${tpl.theme.surface})`;

    const glyph = el("span", "mini-eye", reticleMarkup(tpl.eye.style));
    glyph.style.setProperty("--eye-color", tpl.theme.accent);

    const bars = el("div", "tpl-bars");
    for (let i = 0; i < 2; i++) {
      const bar = el("div", "tpl-bar" + (i === 1 ? " b2" : ""));
      bar.style.background = hexA(tpl.theme.surfaceRaised, 0.95);
      bar.style.border = `1px solid ${tpl.theme.border}`;
      bar.style.borderLeft = `3px solid ${tpl.theme.accent}`;
      bars.appendChild(bar);
    }

    scene.append(glyph, bars);

    const meta = el("div", "tpl-meta");
    const names = el("div", "", `<span class="tpl-name">${tpl.name}</span><span class="tpl-tag">${tpl.tag}</span>`);
    const dots = el("div", "tpl-dots");
    [tpl.theme.accent, tpl.theme.surfaceRaised, tpl.theme.text].forEach((c) => {
      const d = el("i", "");
      d.style.background = c;
      dots.appendChild(d);
    });
    meta.append(names, dots);

    card.append(el("span", "tpl-check", '<i class="fa-solid fa-check"></i>'), scene, meta);

    card.addEventListener("click", () => {
      draft.theme = clone(tpl.theme);
      draft.eye = clone(tpl.eye);
      draft.animation = clone(tpl.animation);
      applyDraft(true);
      buildPane("templates");
      playSelect();
    });

    grid.appendChild(card);
  });

  sec.appendChild(grid);
  pane.appendChild(sec);

  const note = el("div", "st-note", `<i class="fa-solid fa-circle-info"></i><span>${t("templates_hint", "Um template aplica tema, indicador e animações de uma vez. Podes afinar tudo nos outros separadores antes de guardar.")}</span>`);
  pane.appendChild(note);
}

function buildThemePane(pane) {
  const brand = section(t("sec_brand", "Marca"));
  const g1 = el("div", "st-grid st-grid-3");
  g1.append(
    colorField(t("field_accent", "Cor de destaque"), "theme.accent"),
    colorField(t("field_accent_dark", "Destaque (escuro)"), "theme.accentDark"),
    colorField(t("field_icon", "Cor do ícone"), "theme.iconColor")
  );
  brand.appendChild(g1);
  pane.appendChild(brand);

  const surf = section(t("sec_surfaces", "Superfícies"));
  const g2 = el("div", "st-grid st-grid-3");
  g2.append(
    colorField(t("field_surface", "Fundo"), "theme.surface"),
    colorField(t("field_surface_raised", "Fundo elevado"), "theme.surfaceRaised"),
    colorField(t("field_border", "Contorno"), "theme.border")
  );
  surf.appendChild(g2);
  pane.appendChild(surf);

  const txt = section(t("sec_text", "Texto"));
  const g3 = el("div", "st-grid st-grid-3");
  g3.append(
    colorField(t("field_text", "Texto"), "theme.text"),
    colorField(t("field_text_muted", "Texto secundário"), "theme.textMuted")
  );
  txt.appendChild(g3);
  pane.appendChild(txt);

  const cards = section(t("sec_cards", "Cartões de opção"));
  const g4 = el("div", "st-grid");
  g4.append(
    sliderField(t("field_opacity", "Opacidade (%)"), "theme.panelOpacity", 20, 100, { unit: "%", scale: 100 }),
    sliderField(t("field_radius", "Cantos (px)"), "theme.radius", 0, 24, { unit: "px" }),
    sliderField(t("field_width", "Largura (px)"), "theme.width", 150, 320, { unit: "px" }),
    selectField(t("field_font", "Fonte"), "theme.font", Object.keys(FONTS).map((f) => ({ value: f, label: f })))
  );
  cards.appendChild(g4);
  pane.appendChild(cards);
}

function buildEyePane(pane) {
  const styles = [
    { v: "eye", l: t("style_eye", "Eye") },
    { v: "iris", l: t("style_iris", "Íris") },
    { v: "dot", l: t("style_dot", "Ponto") },
    { v: "ring", l: t("style_ring", "Anel") },
    { v: "diamond", l: t("style_diamond", "Diamante") },
    { v: "reticle", l: t("style_reticle", "Retículo") },
    { v: "crosshair", l: t("style_crosshair", "Mira") },
  ];

  const stySec = section(t("sec_style", "Estilo do indicador"));
  const grid = el("div", "pick-grid");
  styles.forEach((s) => {
    const card = el("button", "pick-card" + (draft.eye.style === s.v ? " active" : ""));
    card.type = "button";
    card.append(el("span", "mini-eye", reticleMarkup(s.v)), el("span", "", s.l));
    card.addEventListener("click", () => {
      draft.eye.style = s.v;
      applyDraft(false);
      buildPane("eye");
      playHover();
    });
    grid.appendChild(card);
  });
  stySec.appendChild(grid);
  pane.appendChild(stySec);

  const colSec = section(t("sec_colors_size", "Cores e tamanho"));
  const g = el("div", "st-grid");
  g.append(
    colorField(t("field_color_idle", "Cor inativa"), "eye.color"),
    colorField(t("field_color_hover", "Cor ativa"), "eye.hoverColor"),
    sliderField(t("field_size", "Tamanho (px)"), "eye.size", 16, 60, { unit: "px" })
  );
  colSec.appendChild(g);
  pane.appendChild(colSec);

  const behSec = section(t("sec_behaviour", "Comportamento"));
  const g2 = el("div", "st-grid");
  g2.append(
    switchRow(t("field_pulse", "Pulsar no alvo"), "eye.pulse"),
    switchRow(t("field_spin", "Rotação"), "eye.spin")
  );
  behSec.appendChild(g2);
  pane.appendChild(behSec);
}

function buildAnimPane(pane) {
  const presets = [
    { v: "glide", l: t("anim_glide", "Glide"), i: "fa-wind" },
    { v: "slide", l: t("anim_slide", "Slide"), i: "fa-arrow-right-long" },
    { v: "fade", l: t("anim_fade", "Fade"), i: "fa-circle-half-stroke" },
    { v: "pop", l: t("anim_pop", "Pop"), i: "fa-expand" },
    { v: "flip", l: t("anim_flip", "Flip"), i: "fa-rotate" },
    { v: "rise", l: t("anim_rise", "Rise"), i: "fa-arrow-up-long" },
    { v: "none", l: t("anim_none", "Nenhuma"), i: "fa-ban" },
  ];

  const entSec = section(t("sec_entrance", "Animação de entrada"));
  const grid = el("div", "pick-grid");
  presets.forEach((p) => {
    const card = el("button", "pick-card" + (draft.animation.preset === p.v ? " active" : ""));
    card.type = "button";
    card.append(el("i", `fa-solid ${p.i} pick-anim-glyph`), el("span", "", p.l));
    card.addEventListener("click", () => {
      draft.animation.preset = p.v;
      applyDraft(true);
      buildPane("anim");
    });
    grid.appendChild(card);
  });
  entSec.appendChild(grid);
  pane.appendChild(entSec);

  const fxSec = section(t("sec_hover", "Efeito de hover"));
  fxSec.appendChild(
    segField(null, "animation.hover", [
      { value: "glow", label: t("hover_glow", "Brilho") },
      { value: "lift", label: t("hover_lift", "Elevar") },
      { value: "fill", label: t("hover_fill", "Preencher") },
      { value: "slide", label: t("hover_slide", "Deslizar") },
    ], false)
  );
  pane.appendChild(fxSec);

  const timSec = section(t("sec_timing", "Ritmo"));
  const g = el("div", "st-grid");
  g.append(
    sliderField(t("field_speed", "Velocidade (%)"), "animation.speed", 50, 200, { unit: "%", scale: 100, rebuild: true }),
    switchRow(t("field_stagger", "Entrada escalonada"), "animation.stagger", () => buildPreviewOptions())
  );
  timSec.appendChild(g);
  pane.appendChild(timSec);
}

function buildSoundPane(pane) {
  const sec = section(t("tab_sound", "Som"));
  const g = el("div", "st-grid");
  g.append(
    switchRow(t("field_sound_on", "Sons ativados"), "sound.enabled"),
    switchRow(t("field_sound_hover", "Som de hover"), "sound.hover"),
    switchRow(t("field_sound_select", "Som de seleção"), "sound.select"),
    sliderField(t("field_volume", "Volume (%)"), "sound.volume", 0, 100, { unit: "%", scale: 100 })
  );
  sec.appendChild(g);
  pane.appendChild(sec);

  const testSec = section(t("sec_test", "Testar"));
  const row = el("div", "st-grid");
  const b1 = el("button", "st-btn st-btn-ghost", `<i class="fa-solid fa-arrow-pointer"></i> ${t("sound_test_hover", "Testar hover")}`);
  b1.type = "button";
  b1.addEventListener("click", playHover);
  const b2 = el("button", "st-btn st-btn-ghost", `<i class="fa-solid fa-hand-pointer"></i> ${t("sound_test_select", "Testar seleção")}`);
  b2.type = "button";
  b2.addEventListener("click", playSelect);
  row.append(b1, b2);
  testSec.appendChild(row);
  pane.appendChild(testSec);
}

function buildTargetsPane(pane) {
  const sec = section(t("tab_targets", "Targets"));

  const create = el("button", "act-card");
  create.type = "button";
  create.innerHTML = `<span class="act-ico"><i class="fa-solid fa-location-crosshairs"></i></span><span><span class="act-title">${t("menu_create", "Criar target aqui")}</span><span class="act-desc">${t("menu_create_desc", "Adiciona um ponto de interação na tua posição")}</span></span><i class="fa-solid fa-chevron-right act-arrow"></i>`;
  create.addEventListener("click", () => {
    closeStudio(false);
    fetchNui("studioCreateTarget", {}).catch(() => {});
  });

  const manage = el("button", "act-card");
  manage.type = "button";
  const manageDesc = t("menu_manage_desc", "%s target(s) personalizado(s)").replace("%s", targetsCount);
  manage.innerHTML = `<span class="act-ico"><i class="fa-solid fa-list"></i></span><span><span class="act-title">${t("menu_manage", "Gerir targets")}</span><span class="act-desc">${manageDesc}</span></span><i class="fa-solid fa-chevron-right act-arrow"></i>`;
  manage.addEventListener("click", () => {
    closeStudio(false);
    fetchNui("studioManageTargets", {}).catch(() => {});
  });

  sec.append(create, manage);
  pane.appendChild(sec);

  pane.appendChild(
    el("div", "st-note", `<i class="fa-solid fa-shield-halved"></i><span>${t("targets_note", "Targets com jobs são apenas um filtro visual no cliente. Ações de servidor devem validar sempre o job no handler do evento.")}</span>`)
  );
}

const PANES = {
  templates: buildTemplatesPane,
  theme: buildThemePane,
  eye: buildEyePane,
  anim: buildAnimPane,
  sound: buildSoundPane,
  targets: buildTargetsPane,
};

function buildPane(tab) {
  currentTab = tab;
  ui.pane.innerHTML = "";
  PANES[tab](ui.pane);
  ui.overlay.querySelectorAll(".st-nav").forEach((n) => n.classList.toggle("active", n.dataset.tab === tab));
}

// ── Save / reset / close ─────────────────────────────────────────────────────
function saveDraft() {
  if (!isDirty()) return;
  fetchNui("studioSave", draft).catch(() => {});
  saved = clone(draft);
  refreshDirty();

  ui.saveBtn.classList.add("saved-ok");
  ui.saveBtn.disabled = false;
  const original = ui.saveBtn.innerHTML;
  ui.saveBtn.innerHTML = `<i class="fa-solid fa-check"></i> ${t("saved_short", "Guardado")}`;
  setTimeout(() => {
    ui.saveBtn.classList.remove("saved-ok");
    ui.saveBtn.innerHTML = original;
    refreshDirty();
  }, 1400);
}

function resetDefaults() {
  if (resetArmed) {
    clearTimeout(resetArmed);
    resetArmed = null;
    fetchNui("studioReset", {})
      .then((res) => {
        if (res && res.theme) {
          const fresh = { theme: res.theme, eye: res.eye, animation: res.animation, sound: res.sound };
          saved = clone(fresh);
          draft = clone(fresh);
          applyDraft(true);
          buildPane(currentTab);
        }
      })
      .catch(() => {});
    ui.resetBtn.innerHTML = `<i class="fa-solid fa-rotate-left"></i> ${t("reset_short", "Repor")}`;
    return;
  }

  ui.resetBtn.innerHTML = `<i class="fa-solid fa-triangle-exclamation"></i> ${t("reset_confirm_short", "Confirmar?")}`;
  resetArmed = setTimeout(() => {
    resetArmed = null;
    ui.resetBtn.innerHTML = `<i class="fa-solid fa-rotate-left"></i> ${t("reset_short", "Repor")}`;
  }, 2600);
}

function onKeydown(e) {
  if (e.key === "Escape") closeStudio(true);
}

export function closeStudio(notifyClient) {
  if (!ui) return;
  document.removeEventListener("keydown", onKeydown);

  // Revert any unsaved live-preview variables to the last saved state.
  applyConfig(saved);
  setSoundConfig(saved.sound);

  ui.overlay.remove();
  ui = null;

  if (notifyClient) fetchNui("studioClose", {}).catch(() => {});
}

// ── Open ─────────────────────────────────────────────────────────────────────
export function openStudio(data) {
  if (ui) closeStudio(false);

  L = data.locale || {};
  targetsCount = data.targets || 0;

  const s = data.settings || {};
  saved = clone({ theme: s.theme || {}, eye: s.eye || {}, animation: s.animation || {}, sound: s.sound || {} });
  draft = clone(saved);

  const overlay = el("div", "studio-overlay");
  const win = el("div", "studio");

  // Header
  const header = el("div", "st-header");
  const logo = el("div", "st-logo", `<svg viewBox="0 0 64 64" fill="none"><path d="M6 32 C 16 13.5, 48 13.5, 58 32" stroke="#fff" stroke-width="5" stroke-linecap="round"/><path d="M6 32 C 16 50.5, 48 50.5, 58 32" stroke="#fff" stroke-width="5" stroke-linecap="round"/><circle cx="32" cy="32" r="7.5" fill="#fff"/></svg>`);
  const titles = el("div", "st-titles", `<span class="st-title">TARGET STUDIO</span><span class="st-sub">${t("studio_subtitle", "Personalização do ox_target · sincroniza para todos os jogadores")}</span>`);
  const spacer = el("div", "st-header-spacer");
  const dirtyBadge = el("span", "st-dirty", `<i class="fa-solid fa-circle"></i>${t("unsaved", "Por guardar")}`);
  const kbd = el("span", "st-kbd", "ESC");
  const closeBtn = el("button", "st-close", '<i class="fa-solid fa-xmark"></i>');
  closeBtn.type = "button";
  closeBtn.addEventListener("click", () => closeStudio(true));
  header.append(logo, titles, spacer, dirtyBadge, kbd, closeBtn);

  // Body: rail + pane + preview
  const body = el("div", "st-body");

  const rail = el("div", "st-rail");
  const tabs = [
    { id: "templates", icon: "fa-swatchbook", label: t("tab_templates", "Templates") },
    { id: "theme", icon: "fa-palette", label: t("tab_theme", "Tema") },
    { id: "eye", icon: "fa-eye", label: t("tab_eye", "Indicador") },
    { id: "anim", icon: "fa-wand-magic-sparkles", label: t("tab_anim", "Animações") },
    { id: "sound", icon: "fa-volume-high", label: t("tab_sound", "Som") },
    { id: "targets", icon: "fa-location-dot", label: t("tab_targets", "Targets") },
  ];
  tabs.forEach((tb) => {
    const b = el("button", "st-nav", `<i class="fa-solid ${tb.icon}"></i><span>${tb.label}</span>`);
    b.type = "button";
    b.dataset.tab = tb.id;
    b.addEventListener("click", () => buildPane(tb.id));
    rail.appendChild(b);
  });
  rail.appendChild(el("div", "st-rail-foot", "APEX · ox_target<br>Record Server"));

  const pane = el("div", "st-pane");

  const preview = el("div", "st-preview");
  const pvHead = el("div", "pv-head");
  pvHead.appendChild(el("span", "", t("preview", "Pré-visualização")));
  const pvToggle = el("label", "pv-toggle");
  pvToggle.appendChild(el("span", "", t("preview_sim", "Simular alvo")));
  const pvSw = el("span", "sw");
  const pvInput = document.createElement("input");
  pvInput.type = "checkbox";
  pvInput.checked = true;
  pvSw.append(pvInput, el("i", ""));
  pvToggle.appendChild(pvSw);
  pvHead.appendChild(pvToggle);

  const pvScene = el("div", "pv-scene");
  pvScene.dataset.state = "hover";
  const pvEye = el("div", "eye eye-hover");
  pvEye.id = "pv-eye";
  const pvOptions = el("div", "pv-options");
  pvScene.append(pvEye, pvOptions);

  const pvFoot = el("div", "pv-foot", t("preview_hint", "A pré-visualização usa exatamente o mesmo render do jogo."));

  preview.append(pvHead, pvScene, pvFoot);
  pvInput.addEventListener("change", () => setPreviewState(pvInput.checked));

  body.append(rail, pane, preview);

  // Footer
  const footer = el("div", "st-footer");
  const resetBtn = el("button", "st-btn st-btn-danger", `<i class="fa-solid fa-rotate-left"></i> ${t("reset_short", "Repor")}`);
  resetBtn.type = "button";
  resetBtn.addEventListener("click", resetDefaults);
  const fSpacer = el("div", "st-footer-spacer");
  const cancelBtn = el("button", "st-btn st-btn-ghost", t("close", "Fechar"));
  cancelBtn.type = "button";
  cancelBtn.addEventListener("click", () => closeStudio(true));
  const saveBtn = el("button", "st-btn st-btn-primary", `<i class="fa-solid fa-floppy-disk"></i> ${t("save", "Guardar")}`);
  saveBtn.type = "button";
  saveBtn.addEventListener("click", saveDraft);
  footer.append(resetBtn, fSpacer, cancelBtn, saveBtn);

  win.append(header, body, footer);
  overlay.appendChild(win);
  rootEl.innerHTML = "";
  rootEl.appendChild(overlay);

  ui = { overlay, pane, dirtyBadge, saveBtn, resetBtn, pvScene, pvEye, pvOptions };

  applyDraft(true);
  buildPane("templates");
  document.addEventListener("keydown", onKeydown);
}

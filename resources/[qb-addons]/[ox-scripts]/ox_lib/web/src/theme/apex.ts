/*
  Apex theme engine — ox_lib
  --------------------------
  Paleta canónica (apex_bossmenu / apex_banking): brand #1F5EFF sobre neutros
  sem matiz. Um settings pequeno resolve-se num mapa de CSS custom properties
  aplicado no <html> — os componentes leem var(--apx-*), por isso mudar o tema
  NÃO re-injeta estilos nem re-renderiza nada: é instantâneo e sem "shake".

  Regras herdadas do design system (Desktop/apex_ui_design_system.md):
  - rampa do brand por HSL (só luminosidade), tinta sobre o acento por
    contraste WCAG real, superfícies por fracções fixas a partir do canvas;
  - NUNCA backdrop-filter (no CEF do FiveM compõe a caixa a preto opaco);
  - azul = estado, hover = neutro; sombras em duas camadas + luz interior.
*/

export type NotifyPosition =
  | 'top-right'
  | 'top'
  | 'top-left'
  | 'center-right'
  | 'center-left'
  | 'bottom-right'
  | 'bottom'
  | 'bottom-left';

/* Variantes ESTRUTURAIS por componente — o cliente escolhe o estilo de
   cada UI nas settings, não só as cores. */
export type NotifyStyle = 'ticket' | 'seam' | 'compact' | 'flood';
export type ProgressStyle = 'blades' | 'classic' | 'slim' | 'pips';
export type CircleStyle = 'ticks' | 'solid' | 'thin';
export type TextUIStyle = 'keycap' | 'minimal' | 'accent';

export const NOTIFY_STYLES: NotifyStyle[] = ['ticket', 'seam', 'compact', 'flood'];
export const PROGRESS_STYLES: ProgressStyle[] = ['blades', 'classic', 'slim', 'pips'];
export const CIRCLE_STYLES: CircleStyle[] = ['ticks', 'solid', 'thin'];
export const TEXTUI_STYLES: TextUIStyle[] = ['keycap', 'minimal', 'accent'];

export interface ThemeSettings {
  accent: string;
  bg: string;
  text: string;
  radius: number;
  alpha: number;
  glow: number;
  motion: boolean;
  /* Integra com as KVPs nativas do ox_lib (settings.lua) */
  notifyPosition: NotifyPosition;
  notifyAudio: boolean;
  /* Estilos por componente */
  notifyStyle: NotifyStyle;
  progressStyle: ProgressStyle;
  circleStyle: CircleStyle;
  textUIStyle: TextUIStyle;
}

export const DEFAULT_SETTINGS: ThemeSettings = {
  accent: '#1F5EFF',
  bg: '#0A0A0B',
  text: '#F4F4F5',
  radius: 8,
  alpha: 1,
  glow: 1,
  motion: true,
  notifyPosition: 'top-right',
  notifyAudio: false,
  notifyStyle: 'ticket',
  progressStyle: 'blades',
  circleStyle: 'ticks',
  textUIStyle: 'keycap',
};

export const PRESETS: { id: string; label: string; accent: string; bg: string }[] = [
  { id: 'apex', label: 'Apex', accent: '#1F5EFF', bg: '#0A0A0B' },
  { id: 'azure', label: 'Azure', accent: '#4E9CE5', bg: '#0A0A0B' },
  { id: 'ice', label: 'Ice', accent: '#7DD3FC', bg: '#08090B' },
  { id: 'teal', label: 'Teal', accent: '#22D3EE', bg: '#090A0B' },
  { id: 'mint', label: 'Mint', accent: '#2DD4A7', bg: '#090A0A' },
  { id: 'emerald', label: 'Emerald', accent: '#34C77B', bg: '#0A0A0B' },
  { id: 'volt', label: 'Volt', accent: '#C8FF00', bg: '#0A0A0A' },
  { id: 'amber', label: 'Amber', accent: '#E5A93C', bg: '#0B0A09' },
  { id: 'sunset', label: 'Sunset', accent: '#FF7A45', bg: '#0B0908' },
  { id: 'crimson', label: 'Crimson', accent: '#E5564B', bg: '#0B0A0A' },
  { id: 'rose', label: 'Rose', accent: '#F4718B', bg: '#0B0A0A' },
  { id: 'magenta', label: 'Magenta', accent: '#E5468F', bg: '#0B0A0B' },
  { id: 'violet', label: 'Violet', accent: '#A66DF0', bg: '#0A0A0B' },
  { id: 'indigo', label: 'Indigo', accent: '#7C86FF', bg: '#09090B' },
  { id: 'mono', label: 'Mono', accent: '#F4F4F5', bg: '#0A0A0B' },
];

type RGB = [number, number, number];

const hexToRgbArr = (hex: string): RGB => {
  const clean = (hex || '').replace('#', '');
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean;
  return [
    parseInt(full.substring(0, 2), 16) || 0,
    parseInt(full.substring(2, 4), 16) || 0,
    parseInt(full.substring(4, 6), 16) || 0,
  ];
};

const triplet = (rgb: RGB) => rgb.join(', ');

const mix = (a: RGB, b: RGB, t: number): RGB => [
  Math.round(a[0] + (b[0] - a[0]) * t),
  Math.round(a[1] + (b[1] - a[1]) * t),
  Math.round(a[2] + (b[2] - a[2]) * t),
];

/* Rampa do brand em HSL — mexer só na luminosidade preserva o matiz */
const rgbToHsl = (rgb: RGB): [number, number, number] => {
  const r = rgb[0] / 255;
  const g = rgb[1] / 255;
  const b = rgb[2] / 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const l = (max + min) / 2;
  const d = max - min;
  if (d === 0) return [0, 0, l];
  const s = d / (1 - Math.abs(2 * l - 1));
  let h: number;
  if (max === r) h = ((g - b) / d) % 6;
  else if (max === g) h = (b - r) / d + 2;
  else h = (r - g) / d + 4;
  h *= 60;
  if (h < 0) h += 360;
  return [h, s, l];
};

const hslToRgb = (h: number, s: number, l: number): RGB => {
  const c = (1 - Math.abs(2 * l - 1)) * s;
  const x = c * (1 - Math.abs(((h / 60) % 2) - 1));
  const m = l - c / 2;
  let rgb: RGB;
  if (h < 60) rgb = [c, x, 0];
  else if (h < 120) rgb = [x, c, 0];
  else if (h < 180) rgb = [0, c, x];
  else if (h < 240) rgb = [0, x, c];
  else if (h < 300) rgb = [x, 0, c];
  else rgb = [c, 0, x];
  return [Math.round((rgb[0] + m) * 255), Math.round((rgb[1] + m) * 255), Math.round((rgb[2] + m) * 255)];
};

const shiftLightness = (rgb: RGB, delta: number): RGB => {
  const [h, s, l] = rgbToHsl(rgb);
  return hslToRgb(h, s, Math.min(1, Math.max(0, l + delta)));
};

/* Luminância WCAG — a tinta sobre o acento decide-se por contraste real */
const channel = (c: number) => {
  const v = c / 255;
  return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
};

const luminance = (rgb: RGB) => 0.2126 * channel(rgb[0]) + 0.7152 * channel(rgb[1]) + 0.0722 * channel(rgb[2]);

const inkOn = (rgb: RGB): RGB => {
  const l = luminance(rgb);
  return 1.05 / (l + 0.05) >= (l + 0.05) / 0.05 ? [255, 255, 255] : [9, 9, 10];
};

export const contrastRatio = (a: string, b: string): number => {
  const la = luminance(hexToRgbArr(a));
  const lb = luminance(hexToRgbArr(b));
  return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
};

export const contrastGrade = (ratio: number): 'AAA' | 'AA' | 'LOW' => (ratio >= 7 ? 'AAA' : ratio >= 4.5 ? 'AA' : 'LOW');

export const inkOnHex = (hex: string): string =>
  `#${inkOn(hexToRgbArr(hex)).map((v) => v.toString(16).padStart(2, '0')).join('')}`;

const isHex = (v: string) => /^#[0-9a-fA-F]{6}$/.test(v || '');

const clamp = (v: number, min: number, max: number, fb: number) =>
  Number.isNaN(Number(v)) ? fb : Math.min(max, Math.max(min, Number(v)));

const POSITIONS: NotifyPosition[] = [
  'top-right', 'top', 'top-left', 'center-right', 'center-left', 'bottom-right', 'bottom', 'bottom-left',
];

export const sanitize = (partial?: Partial<ThemeSettings> | null): ThemeSettings => {
  const s = { ...DEFAULT_SETTINGS, ...(partial || {}) };
  if (!isHex(s.accent)) s.accent = DEFAULT_SETTINGS.accent;
  if (!isHex(s.bg)) s.bg = DEFAULT_SETTINGS.bg;
  if (!isHex(s.text)) s.text = DEFAULT_SETTINGS.text;
  s.radius = Math.round(clamp(s.radius, 0, 16, DEFAULT_SETTINGS.radius));
  s.alpha = clamp(s.alpha, 0.6, 1, DEFAULT_SETTINGS.alpha);
  s.glow = clamp(s.glow, 0, 1, DEFAULT_SETTINGS.glow);
  s.motion = s.motion !== false;
  s.notifyPosition = POSITIONS.includes(s.notifyPosition) ? s.notifyPosition : DEFAULT_SETTINGS.notifyPosition;
  s.notifyAudio = s.notifyAudio === true;
  s.notifyStyle = NOTIFY_STYLES.includes(s.notifyStyle) ? s.notifyStyle : DEFAULT_SETTINGS.notifyStyle;
  s.progressStyle = PROGRESS_STYLES.includes(s.progressStyle) ? s.progressStyle : DEFAULT_SETTINGS.progressStyle;
  s.circleStyle = CIRCLE_STYLES.includes(s.circleStyle) ? s.circleStyle : DEFAULT_SETTINGS.circleStyle;
  s.textUIStyle = TEXTUI_STYLES.includes(s.textUIStyle) ? s.textUIStyle : DEFAULT_SETTINGS.textUIStyle;
  return s;
};

/* Fracções de superfície medidas na paleta Apex a partir de #0A0A0B */
export const resolveVars = (partial?: Partial<ThemeSettings> | null): Record<string, string> => {
  const s = sanitize(partial);
  const accent = hexToRgbArr(s.accent);
  const bg = hexToRgbArr(s.bg);
  const text = hexToRgbArr(s.text);
  const pole: RGB = luminance(bg) > 0.5 ? [0, 0, 0] : [255, 255, 255];
  const step = (t: number) => triplet(mix(bg, pole, t));

  return {
    '--apx-accent': triplet(accent),
    '--apx-accent-hover': triplet(shiftLightness(accent, -0.09)),
    '--apx-accent-bright': triplet(shiftLightness(accent, 0.12)),
    '--apx-accent-soft': triplet(shiftLightness(accent, 0.2)),
    '--apx-accent-deep': triplet(shiftLightness(accent, -0.18)),
    '--apx-ink': triplet(inkOn(accent)),

    '--apx-bg': triplet(bg),
    '--apx-s1': step(0.037),
    '--apx-s2': step(0.066),
    '--apx-s3': step(0.102),
    '--apx-s4': step(0.131),
    '--apx-line-1': step(0.086),
    '--apx-line-2': step(0.131),
    '--apx-line-3': step(0.19),

    '--apx-text-1': triplet(text),
    '--apx-text-2': triplet(mix(text, bg, 0.28)),
    '--apx-text-3': triplet(mix(text, bg, 0.45)),
    '--apx-text-4': triplet(mix(text, bg, 0.62)),

    '--apx-radius-sm': `${Math.max(2, s.radius - 3)}px`,
    '--apx-radius': `${s.radius}px`,
    '--apx-radius-lg': `${s.radius + 6}px`,
    '--apx-alpha': `${s.alpha}`,

    '--apx-glow': s.glow > 0 ? `0 8px 28px -8px rgba(${triplet(accent)}, ${(0.55 * s.glow).toFixed(3)})` : '0 0 0 rgba(0,0,0,0)',
    '--apx-glow-soft': s.glow > 0 ? `0 0 22px -4px rgba(${triplet(accent)}, ${(0.35 * s.glow).toFixed(3)})` : '0 0 0 rgba(0,0,0,0)',
  };
};

/*
  Store das settings ativas — as VARIANTES são estruturais (JSX diferente),
  por isso os componentes subscrevem-nas via hook; as cores continuam a ser
  só CSS vars e não re-renderizam nada.
*/
let activeSettings: ThemeSettings = { ...DEFAULT_SETTINGS };
const styleListeners = new Set<(s: ThemeSettings) => void>();

export const getSettings = (): ThemeSettings => activeSettings;

export const subscribeSettings = (fn: (s: ThemeSettings) => void): (() => void) => {
  styleListeners.add(fn);
  return () => styleListeners.delete(fn);
};

/* Aplica o tema no <html>. Cores = vars; variantes = notificar subscritores. */
export const applyTheme = (partial?: Partial<ThemeSettings> | null): ThemeSettings => {
  const s = sanitize(partial);
  const vars = resolveVars(s);
  const root = document.documentElement;
  for (const [k, v] of Object.entries(vars)) root.style.setProperty(k, v);
  document.body.classList.toggle('apx-reduced', !s.motion);

  const structuralChanged =
    s.notifyStyle !== activeSettings.notifyStyle ||
    s.progressStyle !== activeSettings.progressStyle ||
    s.circleStyle !== activeSettings.circleStyle ||
    s.textUIStyle !== activeSettings.textUIStyle;
  activeSettings = s;
  if (structuralChanged) styleListeners.forEach((fn) => fn(s));
  return s;
};

/* Cores semânticas fixas (a paleta Apex) — expostas para os componentes */
export const SEMANTIC = {
  info: '78, 156, 229',
  success: '52, 199, 123',
  warning: '229, 169, 60',
  error: '229, 86, 75',
} as const;

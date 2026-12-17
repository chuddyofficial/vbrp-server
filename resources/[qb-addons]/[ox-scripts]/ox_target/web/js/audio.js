// ─────────────────────────────────────────────────────────────
//  Tiny synthesised UI sounds — no audio assets needed.
//  Subtle hover "tick" and a slightly richer "select" blip, themed to feel
//  mechanical/clean like the rest of the kit. All driven by config.sound.
// ─────────────────────────────────────────────────────────────
let ctx = null;
let settings = { enabled: true, hover: true, select: true, volume: 0.25 };

function ensureCtx() {
  if (!settings.enabled) return null;
  if (!ctx) {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;
    ctx = new AC();
  }
  if (ctx.state === "suspended") ctx.resume().catch(() => {});
  return ctx;
}

export function setSoundConfig(cfg) {
  if (!cfg) return;
  settings = { ...settings, ...cfg };
}

// A short shaped beep. type/freq/duration tuned per cue.
function blip({ freq = 440, dur = 0.05, type = "sine", gain = 1, slide = 0 }) {
  // Web Audio's exponential ramp cannot target 0, so bail when the volume
  // rounds to silence (e.g. an admin set volume to 0 but left sounds on).
  const peak = Math.max(0, Math.min(1, settings.volume)) * gain;
  if (peak < 0.0002) return;

  const ac = ensureCtx();
  if (!ac) return;

  const now = ac.currentTime;
  const osc = ac.createOscillator();
  const env = ac.createGain();

  osc.type = type;
  osc.frequency.setValueAtTime(freq, now);
  if (slide) osc.frequency.exponentialRampToValueAtTime(Math.max(1, freq + slide), now + dur);

  env.gain.setValueAtTime(0.0001, now);
  env.gain.exponentialRampToValueAtTime(peak, now + 0.006);
  env.gain.exponentialRampToValueAtTime(0.0001, now + dur);

  osc.connect(env).connect(ac.destination);
  osc.start(now);
  osc.stop(now + dur + 0.02);
}

export function playHover() {
  if (!settings.enabled || !settings.hover) return;
  blip({ freq: 540, dur: 0.045, type: "triangle", gain: 0.5, slide: 60 });
}

export function playSelect() {
  if (!settings.enabled || !settings.select) return;
  blip({ freq: 660, dur: 0.06, type: "square", gain: 0.5, slide: 220 });
  blip({ freq: 990, dur: 0.05, type: "sine", gain: 0.35, slide: 120 });
}

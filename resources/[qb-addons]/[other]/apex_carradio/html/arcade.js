/* ═══════════════════════════════════════════════════════════════════════════
   apex_carradio · ARCADE

   The four toys that used to live here — a reaction pad, a memory grid, a
   Simon clone and a breakout — were demos of an idea rather than games: no
   score worth chasing, nothing to get better at, and each one written
   against a different set of assumptions. They are gone.

   What replaced them are four games people already know how to play, built
   properly: Snake, Tetris, 2048 and Breakout. "Properly" means the parts
   that are usually skipped — a 7-bag randomiser and wall kicks in Tetris,
   DAS/ARR on held keys, a ghost piece, hold; real merge animation in 2048;
   a ball that takes its angle from where it hit the paddle; speed that
   ramps with the score. Every one keeps a best score, on this unit.

   ── THREE THINGS THAT ARE NOT OBVIOUS ──────────────────────────────────

   1 · THE KEYBOARD BELONGS TO THE CAR UNTIL A GAME ASKS FOR IT.
       The unit runs with SetNuiFocusKeepInput(true) so you can drive with
       it open — which means W and the arrows reach the VEHICLE. A game
       that reads those keys without saying anything would have the player
       driving off while they play. Starting a game posts `typing:{on:true}`
       (the same callback a text field uses; the client turns keep-input
       off) and stopping one posts `{on:false}`. Every exit path goes
       through arStop, including closing the tablet, so the car can never
       be left with the keyboard disowned.

   2 · THE CANVAS IS SIZED IN THREE COORDINATE SYSTEMS AND ALL THREE MATTER.
       Games are drawn in fixed GAME units so the code never thinks about
       screen size. The element is then laid out in CSS px inside the play
       area — `clientWidth`, never getBoundingClientRect, because the whole
       unit carries a `transform: scale()` and the rect is already
       multiplied by it. The backing store is finally multiplied by that
       unit scale AND the device ratio, or a 1440p screen renders a soft,
       upscaled picture of a 640px canvas.

   3 · ONE LOOP, ONE OWNER. arStop() is idempotent and always runs before
       anything starts: it cancels the frame, drops every listener the game
       added, and hands the keyboard back. A game that leaks a listener in
       this unit keeps playing behind the app you opened next.
   ═══════════════════════════════════════════════════════════════════════ */

const AR = {
  raf: 0, def: null, api: null, cv: null, ctx: null,
  W: 0, H: 0, keys: null, off: [], best: {}, paused: false, typing: false,
};

/* ── best scores, per unit ─────────────────────────────────────────────── */
function arBestLoad() {
  try { AR.best = JSON.parse(localStorage.getItem('cp_arcade')) || {}; } catch (e) { AR.best = {}; }
  if (!AR.best || typeof AR.best !== 'object') AR.best = {};
}
function arBest(id) { return Number(AR.best[id]) || 0; }
/* returns true when it is a new record, so the game can say so */
function arSubmit(id, score) {
  arBestLoad();
  if (score <= arBest(id)) return false;
  AR.best[id] = Math.round(score);
  try { localStorage.setItem('cp_arcade', JSON.stringify(AR.best)); } catch (e) { }
  return true;
}

/* ── the palette the games draw with ───────────────────────────────────────
   ⚠ ONE OBJECT, MUTATED IN PLACE, AND THAT IS DELIBERATE. Every game grabs
   `pal` once into a closure and draws from it for as long as it runs — and
   the theme button lives on the rail, so it can be pressed mid-game. If this
   returned a fresh object the running game would keep drawing the old one,
   in the wrong theme, until it was restarted. Re-filling the same object
   means arThemeChanged() below can recolour a game in flight.

   The games are drawn on their OWN ground, not on the unit's glass, so the
   colours here are literal rather than var() lookups: a canvas cannot
   sample the wallpaper the way a panel can. */
function arPal() {
  const u = document.querySelector('.unit');
  const cs = u ? getComputedStyle(u) : null;
  const v = (k, d) => { const s = cs ? cs.getPropertyValue(k).trim() : ''; return s || d; };
  const light = !!(u && u.dataset.theme === 'light');
  const p = AR.pal || (AR.pal = {});
  p.light = light;
  p.acc = v('--accent', '#0088FF');
  p.ink = light ? '#12141a' : '#ffffff';
  p.dim = light ? 'rgba(18,20,26,.62)' : 'rgba(246,247,250,.58)';
  p.faint = light ? 'rgba(18,20,26,.28)' : 'rgba(246,247,250,.20)';
  p.line = light ? 'rgba(18,20,26,.16)' : 'rgba(255,255,255,.12)';
  p.ground = light ? '#eceff5' : '#2c2c2e';
  p.panel = light ? 'rgba(18,20,26,.055)' : 'rgba(255,255,255,.05)';
  p.well = light ? 'rgba(18,20,26,.05)' : 'rgba(255,255,255,.04)';
  p.grid = light ? 'rgba(18,20,26,.045)' : 'rgba(255,255,255,.035)';
  p.gloss = light ? 'rgba(255,255,255,.5)' : 'rgba(255,255,255,.22)';
  p.scrim = light ? 'rgba(236,239,245,.82)' : 'rgba(20,22,27,.80)';
  return p;
}
/* the rail's theme button can be pressed with a game on screen: recolour the
   palette in place, repaint the cached static layer, ask for a frame */
function arThemeChanged() {
  if (!AR.ctx) return;
  arPal();
  if (AR.back) { try { AR.back.paint(); } catch (e) { } }
  AR.dirty = true;
}
function arRound(ctx, x, y, w, h, r) {
  const k = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + k, y);
  ctx.arcTo(x + w, y, x + w, y + h, k);
  ctx.arcTo(x + w, y + h, x, y + h, k);
  ctx.arcTo(x, y + h, x, y, k);
  ctx.arcTo(x, y, x + w, y, k);
  ctx.closePath();
}
function arText(ctx, s, x, y, size, weight, color, align) {
  ctx.font = (weight || 700) + ' ' + size + 'px Manrope, system-ui, sans-serif';
  ctx.fillStyle = color;
  ctx.textAlign = align || 'left';
  ctx.textBaseline = 'middle';
  ctx.fillText(s, x, y);
}

/* ── the canvas ────────────────────────────────────────────────────────── */
function arCanvas(gw, gh) {
  const area = $('gameArea');
  area.innerHTML = '';
  const cv = document.createElement('canvas');
  cv.className = 'ar-cv';
  area.appendChild(cv);
  /* clientWidth, NOT getBoundingClientRect: the unit is transform-scaled and
     the rect would already carry that multiplier (see the header note) */
  const aw = Math.max(120, area.clientWidth), ah = Math.max(120, area.clientHeight);
  const fit = Math.min(aw / gw, ah / gh);
  const unit = Number(getComputedStyle(document.documentElement).getPropertyValue('--unit-scale')) ||
               Number(getComputedStyle(document.querySelector('.unit')).getPropertyValue('--unit-scale')) || 1;
  /* ⚠ CAPPED AT 2, NOT 3. The third multiplier buys nothing anybody can see
     on a moving game and costs 2.25× the fill rate of the second — and this
     canvas is repainted continuously inside a CEF surface that is already
     compositing the whole head unit. */
  const q = Math.min(2, fit * (window.devicePixelRatio || 1) * unit);
  cv.style.width = (gw * fit) + 'px';
  cv.style.height = (gh * fit) + 'px';
  cv.width = Math.round(gw * q);
  cv.height = Math.round(gh * q);
  const ctx = cv.getContext('2d');
  ctx.setTransform(q, 0, 0, q, 0, 0);
  AR.cv = cv; AR.ctx = ctx; AR.W = gw; AR.H = gh; AR.q = q; AR.back = null;
  return ctx;
}

/* ── the static half of a board, painted once ──────────────────────────────
   ⚠ THIS IS THE STUTTER, AND IT WAS IN EVERY GAME. Snake repainted a
   600-cell chequerboard, Tetris its 28 well lines, 2048 its sixteen empty
   wells — sixty times a second, for geometry that had not changed since the
   game started. Each board's fixed part is now drawn once into an offscreen
   canvas at the same backing scale, and a frame blits it with ONE drawImage.
   What is left to draw live is only what actually moves. */
function arBack(paint) {
  const cv = document.createElement('canvas');
  cv.width = AR.cv.width;
  cv.height = AR.cv.height;
  const c = cv.getContext('2d');
  const back = {
    cv: cv,
    paint: () => {
      c.setTransform(AR.q, 0, 0, AR.q, 0, 0);
      c.clearRect(0, 0, AR.W, AR.H);
      paint(c);
    },
  };
  back.paint();
  AR.back = back;
  return back;
}
/* one blit, in game units — the context already carries the backing scale */
function arDrawBack(c) {
  if (AR.back) c.drawImage(AR.back.cv, 0, 0, AR.W, AR.H);
}

/* ── input ─────────────────────────────────────────────────────────────── */
function arOn(target, type, fn, opts) {
  target.addEventListener(type, fn, opts);
  AR.off.push(() => target.removeEventListener(type, fn, opts));
}
const AR_HOLD = { ArrowLeft: 1, ArrowRight: 1, ArrowDown: 1, KeyA: 1, KeyD: 1, KeyS: 1 };
function arKeyboard(onPress) {
  AR.keys = Object.create(null);
  arOn(window, 'keydown', e => {
    if (e.repeat) { e.preventDefault(); return; }          // DAS is the game's job, not the OS's
    AR.keys[e.code] = performance.now();
    if (onPress) onPress(e.code, e);
    if (e.code.indexOf('Arrow') === 0 || e.code === 'Space') e.preventDefault();
  });
  arOn(window, 'keyup', e => { delete AR.keys[e.code]; });
  /* the car must not read these while a game does */
  if (!AR.typing) { AR.typing = true; post('typing', { on: true }); }
}
function arHeld(code) { return AR.keys && AR.keys[code] != null; }
/* held-key repeat with the delay/rate a player expects (DAS/ARR) */
function arRepeat(code, state, das, arr, fn) {
  if (!arHeld(code)) { state[code] = 0; return; }
  const t = performance.now(), since = t - AR.keys[code];
  if (!state[code]) { state[code] = t; fn(); return; }
  if (since < das) return;
  if (t - state[code] >= arr) { state[code] = t; fn(); }
}
/* a swipe, so every game is playable without touching the keyboard */
function arSwipe(el, fn) {
  let sx = 0, sy = 0, down = false;
  arOn(el, 'pointerdown', e => { down = true; sx = e.clientX; sy = e.clientY; });
  arOn(el, 'pointerup', e => {
    if (!down) return;
    down = false;
    const dx = e.clientX - sx, dy = e.clientY - sy;
    if (Math.abs(dx) < 12 && Math.abs(dy) < 12) { fn(null); return; }   // a tap
    fn(Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 'R' : 'L') : (dy > 0 ? 'D' : 'U'));
  });
}

/* ── the loop ──────────────────────────────────────────────────────────────
   ⚠ THE SIMULATION AND THE PICTURE RUN AT DIFFERENT RATES, AND THEY SHOULD.
   `step` is called every animation frame, so physics and held-key repeat
   stay as smooth as the display. `draw` is capped: a board game changes a
   few times a second and repainting it sixty times is sixty times the cost
   for the same picture. Snake, Tetris and 2048 ask for 30; Breakout, whose
   ball really does move every frame, asks for the full rate.

   The frame is REQUESTED FIRST. Asking at the end means an exception in
   step or draw kills the loop and the game freezes with no way back; asking
   first means a game that throws still runs, and the console says why. */
function arLoop(step, draw, opts) {
  opts = opts || {};
  const minDt = 1000 / (opts.fps || 60) - 1.5;   // slack, or a 30 fps cap lands on every third frame
  let last = performance.now(), acc = 1e9;
  const frame = () => {
    AR.raf = requestAnimationFrame(frame);
    const now = performance.now();
    /* clamped: a tab that was throttled must not fast-forward the game */
    const dt = Math.min(50, now - last);
    last = now;
    if (!AR.paused) { try { step(dt, now); } catch (e) { console.error('[arcade]', e); } }
    acc += dt;
    if (acc < minDt) return;
    acc = 0;
    try { draw(AR.ctx, now); } catch (e) { console.error('[arcade]', e); }
  };
  AR.raf = requestAnimationFrame(frame);
}

function arStop() {
  if (AR.raf) cancelAnimationFrame(AR.raf);
  AR.raf = 0;
  AR.off.forEach(f => { try { f(); } catch (e) { } });
  AR.off = [];
  AR.keys = null; AR.api = null; AR.def = null; AR.paused = false;
  /* drop the cached board with the game: it holds a canvas the size of the
     play area, and the next game's is a different size anyway */
  AR.back = null; AR.ctx = null; AR.cv = null;
  if (AR.typing) { AR.typing = false; post('typing', { on: false }); }
}
/* the name the rest of the unit already calls */
function stopGame() { arStop(); }

/* the shared game-over / paused card, drawn over whatever the game left */
function arCard(ctx, title, lines, pal) {
  const W = AR.W, H = AR.H;
  ctx.fillStyle = pal.scrim;
  ctx.fillRect(0, 0, W, H);
  const w = Math.min(360, W - 60), h = 44 + lines.length * 26 + 46;
  const x = (W - w) / 2, y = (H - h) / 2;
  ctx.fillStyle = pal.light ? 'rgba(255,255,255,.9)' : 'rgba(255,255,255,.06)';
  arRound(ctx, x, y, w, h, 22); ctx.fill();
  ctx.strokeStyle = pal.line; ctx.lineWidth = 1;
  arRound(ctx, x + .5, y + .5, w - 1, h - 1, 22); ctx.stroke();
  arText(ctx, title, W / 2, y + 34, 22, 800, pal.ink, 'center');
  lines.forEach((l, i) => arText(ctx, l, W / 2, y + 70 + i * 26, 13.5, 650, pal.dim, 'center'));
  arText(ctx, AR.hint, W / 2, y + h - 24, 12, 700, pal.acc, 'center');
}

/* ═══ 1 · SNAKE ═══════════════════════════════════════════════════════════
   Walls kill. The step interval shortens with every apple, which is the
   only difficulty curve the game needs and the reason it stays tense.
   A turn is QUEUED rather than applied: at speed you press up-then-left
   inside one step, and a game that overwrites the direction twice before
   moving turns the snake back into itself and kills you for playing well. */
const SNAKE = { cols: 30, rows: 20, cell: 22 };
function gSnake() {
  const pal = arPal();
  /* canvas text, resolved ONCE per game start: the draw path never calls L() */
  const T = {
    steer: L('Arrows or WASD to steer'), swipe: L('Swipe works too'),
    over: L('Game over'), score: L('Score {n}'), best: L('Best {n}'),
  };
  const W = SNAKE.cols * SNAKE.cell, H = SNAKE.rows * SNAKE.cell;
  const ctx = arCanvas(W, H);
  let body, dir, queue, food, score, interval, acc, dead, started, blink;

  const spawnFood = () => {
    for (let i = 0; i < 400; i++) {
      const f = { x: (Math.random() * SNAKE.cols) | 0, y: (Math.random() * SNAKE.rows) | 0 };
      if (!body.some(s => s.x === f.x && s.y === f.y)) return f;
    }
    return { x: 0, y: 0 };
  };
  const reset = () => {
    body = [{ x: 8, y: 10 }, { x: 7, y: 10 }, { x: 6, y: 10 }];
    dir = { x: 1, y: 0 }; queue = []; score = 0; interval = 132; acc = 0;
    dead = false; started = false; blink = 0;
    food = spawnFood();
    arScoreLine();
  };
  function arScoreLine() {
    $('gameScore').textContent = L('Score {score} · Best {best}', { score, best: arBest('snake') });
  }
  const turn = d => {
    const last = queue.length ? queue[queue.length - 1] : dir;
    if (d.x === -last.x && d.y === -last.y) return;      // no 180s
    if (d.x === last.x && d.y === last.y) return;
    if (queue.length < 2) queue.push(d);
    started = true;
  };
  const press = code => {
    if (code === 'ArrowUp' || code === 'KeyW') turn({ x: 0, y: -1 });
    else if (code === 'ArrowDown' || code === 'KeyS') turn({ x: 0, y: 1 });
    else if (code === 'ArrowLeft' || code === 'KeyA') turn({ x: -1, y: 0 });
    else if (code === 'ArrowRight' || code === 'KeyD') turn({ x: 1, y: 0 });
    else if (code === 'Space') { if (dead) reset(); else started = true; }
  };
  reset();
  arKeyboard(press);
  arSwipe(AR.cv, d => {
    if (dead) { reset(); return; }
    if (d === 'U') turn({ x: 0, y: -1 });
    else if (d === 'D') turn({ x: 0, y: 1 });
    else if (d === 'L') turn({ x: -1, y: 0 });
    else if (d === 'R') turn({ x: 1, y: 0 });
    else started = true;
  });

  const step = dt => {
    if (dead || !started) return;
    acc += dt;
    while (acc >= interval) {
      acc -= interval;
      if (queue.length) dir = queue.shift();
      const head = { x: body[0].x + dir.x, y: body[0].y + dir.y };
      if (head.x < 0 || head.y < 0 || head.x >= SNAKE.cols || head.y >= SNAKE.rows ||
          body.some((s, i) => i < body.length - 1 && s.x === head.x && s.y === head.y)) {
        dead = true;
        if (arSubmit('snake', score)) say(L('New {game} record: {score}', { game: 'Snake', score }), 'success');
        arScoreLine();
        return;
      }
      body.unshift(head);
      if (head.x === food.x && head.y === food.y) {
        score += 10;
        interval = Math.max(62, interval - 3);
        food = spawnFood();
        blink = 220;
        arScoreLine();
      } else body.pop();
    }
    if (blink > 0) blink -= dt;
  };

  /* the ground and its quiet chequer never change: painted once (see arBack),
     blitted in one call per frame instead of 300 fillRects */
  arBack(b => {
    const S = SNAKE.cell;
    b.fillStyle = pal.ground; b.fillRect(0, 0, W, H);
    b.fillStyle = pal.grid;
    for (let x = 0; x < SNAKE.cols; x++) for (let y = 0; y < SNAKE.rows; y++) {
      if ((x + y) % 2) b.fillRect(x * S, y * S, S, S);
    }
  });

  const draw = (c, now) => {
    const S = SNAKE.cell;
    arDrawBack(c);
    // food
    const pulse = 1 + Math.sin(now / 160) * 0.06;
    const fx = food.x * S + S / 2, fy = food.y * S + S / 2;
    c.fillStyle = '#ff375f';
    c.beginPath(); c.arc(fx, fy, (S * 0.32) * pulse, 0, 7); c.fill();
    c.fillStyle = 'rgba(255,255,255,.55)';
    c.beginPath(); c.arc(fx - S * .09, fy - S * .1, S * .07, 0, 7); c.fill();
    /* ⚠ THE BODY IS ONE STROKED PATH, NOT A ROW OF SQUARES. Drawn cell by
       cell it reads as a dotted line — every segment has its own rounded
       corners and the gaps between them are what the eye follows. A
       polyline through the segment centres with round joins is a snake:
       it turns corners properly and the tail tapers by drawing the same
       path twice at two widths. */
    const pts = body.map(s => [s.x * S + S / 2, s.y * S + S / 2]);
    c.lineJoin = 'round'; c.lineCap = 'round';
    const path = () => {
      c.beginPath();
      pts.forEach((p, i) => i ? c.lineTo(p[0], p[1]) : c.moveTo(p[0], p[1]));
      if (pts.length === 1) c.lineTo(pts[0][0] + .01, pts[0][1]);
    };
    c.globalAlpha = .30; c.strokeStyle = pal.acc; c.lineWidth = S * .86; path(); c.stroke();
    c.globalAlpha = 1; c.lineWidth = S * .62; path(); c.stroke();
    c.globalAlpha = .30; c.strokeStyle = '#ffffff'; c.lineWidth = S * .18;
    c.beginPath();
    pts.forEach((p, i) => i ? c.lineTo(p[0], p[1] - S * .13) : c.moveTo(p[0], p[1] - S * .13));
    if (pts.length > 1) c.stroke();
    c.globalAlpha = 1;
    /* the head sits a touch prouder than the rest.
       ⚠ NOT shadowBlur. A canvas shadow is a full-surface blur pass, and on
       a board this size it cost more than every other operation in the frame
       put together. A faint larger rounded rect under the head reads as the
       same glow for the price of one extra fill. */
    c.globalAlpha = .22; c.fillStyle = pal.acc;
    arRound(c, body[0].x * S - 1, body[0].y * S - 1, S + 2, S + 2, 11); c.fill();
    c.globalAlpha = 1; c.fillStyle = pal.acc;
    arRound(c, body[0].x * S + 2.4, body[0].y * S + 2.4, S - 4.8, S - 4.8, 8); c.fill();
    // eyes, so the head has a front
    const h = body[0];
    c.fillStyle = '#fff';
    const ex = h.x * S + S / 2 + dir.x * 3.5, ey = h.y * S + S / 2 + dir.y * 3.5;
    const ox = dir.x ? 0 : 3.5, oy = dir.y ? 0 : 3.5;
    c.beginPath(); c.arc(ex - ox, ey - oy, 2, 0, 7); c.fill();
    c.beginPath(); c.arc(ex + ox, ey + oy, 2, 0, 7); c.fill();

    if (!started && !dead) arCard(c, 'Snake', [T.steer, T.swipe], pal);
    else if (dead) arCard(c, T.over, [T.score.replace('{n}', score), T.best.replace('{n}', arBest('snake'))], pal);
  };
  arLoop(step, draw, { fps: 30 });
  arOn(AR.cv, 'click', () => { if (dead) reset(); });
}

/* ═══ 2 · TETRIS ══════════════════════════════════════════════════════════
   The parts that are usually missing and that everybody feels:
     · a 7-BAG randomiser, not rand()%7 — four S pieces in a row is not
       difficulty, it is a broken shuffle;
     · SRS wall kicks, so a piece rotates out of a wall instead of refusing;
     · a ghost, DAS/ARR on held keys, hold, and a hard drop;
     · lock delay, so a piece landing next to a gap can still be slid in.  */
const T_COLS = 10, T_ROWS = 20, T_CELL = 24;
const T_SHAPES = {
  I: [[0, 1], [1, 1], [2, 1], [3, 1]], J: [[0, 0], [0, 1], [1, 1], [2, 1]],
  L: [[2, 0], [0, 1], [1, 1], [2, 1]], O: [[1, 0], [2, 0], [1, 1], [2, 1]],
  S: [[1, 0], [2, 0], [0, 1], [1, 1]], T: [[1, 0], [0, 1], [1, 1], [2, 1]],
  Z: [[0, 0], [1, 0], [1, 1], [2, 1]],
};
const T_COLOR = { I: '#00c3d0', J: '#3b82f6', L: '#ff9230', O: '#ffd600', S: '#34c759', T: '#db34f2', Z: '#ff4245' };
/* SRS kicks: [from][to] offsets tried in order. JLSTZ share a table, I has
   its own, O never needs one. */
const T_KICK = [[0, 0], [-1, 0], [1, 0], [0, -1], [-1, -1], [1, -1], [0, 2], [-1, 2], [1, 2]];
const T_KICK_I = [[0, 0], [-2, 0], [1, 0], [-1, 0], [2, 0], [0, -1], [0, 1], [0, -2], [0, 2]];

function gTetris() {
  const pal = arPal();
  /* canvas text, resolved ONCE per game start: the draw path never calls L() */
  const T = {
    next: L('NEXT'), then: L('THEN'), hold: L('HOLD'), scoreCap: L('SCORE'),
    keys1: L('← → move · ↑ rotate'), keys2: L('space drop · C hold'),
    lvl: L('LEVEL {level} · {lines} lines'), bestCap: L('BEST {n}'),
    help1: L('← → move · ↑ or X rotate'), help2: L('Space hard drop · C hold'),
    over: L('Game over'), overLine: L('Score {score} · {lines} lines'), best: L('Best {n}'),
    paused: L('Paused'), resume: L('P to resume'),
  };
  const BW = T_COLS * T_CELL, BH = T_ROWS * T_CELL;
  const PAD = 16, PANEL = 176;
  const W = PAD * 3 + BW + PANEL, H = BH + PAD * 2;
  const ctx = arCanvas(W, H);
  const BX = PAD, BY = PAD;

  let grid, bag, piece, hold, canHold, next, score, lines, level, dead, started;
  let gravity, fall, lockT, clearing, rep;

  const newBag = () => {
    const k = Object.keys(T_SHAPES);
    for (let i = k.length - 1; i > 0; i--) { const j = (Math.random() * (i + 1)) | 0; const t = k[i]; k[i] = k[j]; k[j] = t; }
    return k;
  };
  const pull = () => { if (bag.length < 4) bag = bag.concat(newBag()); return bag.shift(); };
  const mk = type => ({ type, cells: T_SHAPES[type].map(c => c.slice()), x: 3, y: -1, rot: 0 });
  const cellsOf = p => p.cells.map(([x, y]) => [p.x + x, p.y + y]);
  const fits = (p, dx, dy, cells) => (cells || p.cells).every(([x, y]) => {
    const nx = p.x + x + (dx || 0), ny = p.y + y + (dy || 0);
    return nx >= 0 && nx < T_COLS && ny < T_ROWS && (ny < 0 || !grid[ny][nx]);
  });
  const rotate = cw => {
    if (piece.type === 'O') return;
    /* rotate about the piece's own 3×3 (4×4 for I) box, then try the kicks */
    const n = piece.type === 'I' ? 4 : 3;
    const cells = piece.cells.map(([x, y]) => cw ? [n - 1 - y, x] : [y, n - 1 - x]);
    const table = piece.type === 'I' ? T_KICK_I : T_KICK;
    for (let i = 0; i < table.length; i++) {
      const [kx, ky] = table[i];
      if (fits({ x: piece.x + kx, y: piece.y + ky, cells }, 0, 0, cells)) {
        piece.cells = cells; piece.x += kx; piece.y += ky; piece.rot = (piece.rot + (cw ? 1 : 3)) % 4;
        lockT = 0;
        return;
      }
    }
  };
  const spawn = t => {
    piece = mk(t || pull());
    canHold = true;
    if (!fits(piece, 0, 0)) {
      dead = true;
      if (arSubmit('tetris', score)) say(L('New {game} record: {score}', { game: 'Tetris', score }), 'success');
    }
  };
  const line = () => {
    let n = 0;
    for (let y = T_ROWS - 1; y >= 0; y--) {
      if (grid[y].every(v => v)) {
        grid.splice(y, 1); grid.unshift(new Array(T_COLS).fill(null));
        n++; y++;
      }
    }
    if (!n) return;
    lines += n; score += [0, 100, 300, 500, 800][n] * level;
    const lv = Math.floor(lines / 10) + 1;
    if (lv !== level) { level = lv; gravity = Math.max(70, 800 * Math.pow(0.82, level - 1)); }
    clearing = 130;
    hud();
  };
  const lock = () => {
    cellsOf(piece).forEach(([x, y]) => { if (y >= 0) grid[y][x] = piece.type; });
    line();
    spawn();
    fall = 0; lockT = 0;
  };
  const drop = () => {
    let d = 0;
    while (fits(piece, 0, d + 1)) d++;
    piece.y += d; score += d * 2; lock(); hud();
  };
  const swap = () => {
    if (!canHold) return;
    const t = piece.type;
    if (hold) { spawn(hold); } else { spawn(); }
    hold = t; canHold = false;
  };
  function hud() { $('gameScore').textContent = L('Score {score} · Lv {level} · Best {best}', { score, level, best: arBest('tetris') }); }
  const reset = () => {
    grid = Array.from({ length: T_ROWS }, () => new Array(T_COLS).fill(null));
    bag = newBag(); hold = null; canHold = true; next = null;
    score = 0; lines = 0; level = 1; dead = false; started = false;
    gravity = 800; fall = 0; lockT = 0; clearing = 0; rep = {};
    spawn(); hud();
  };
  reset();

  arKeyboard(code => {
    if (dead) { if (code === 'Space' || code === 'Enter') reset(); return; }
    started = true;
    if (code === 'ArrowUp' || code === 'KeyX') rotate(true);
    else if (code === 'KeyZ' || code === 'ControlLeft') rotate(false);
    else if (code === 'Space') drop();
    else if (code === 'KeyC' || code === 'ShiftLeft') swap();
    else if (code === 'KeyP') AR.paused = !AR.paused;
  });
  arSwipe(AR.cv, d => {
    if (dead) { reset(); return; }
    started = true;
    if (d === 'L' && fits(piece, -1, 0)) piece.x--;
    else if (d === 'R' && fits(piece, 1, 0)) piece.x++;
    else if (d === 'D') drop();
    else rotate(true);
  });

  const step = dt => {
    if (dead || !started) return;
    if (clearing > 0) { clearing -= dt; return; }
    // held keys: move on press, then repeat after DAS at ARR
    arRepeat('ArrowLeft', rep, 170, 45, () => { if (fits(piece, -1, 0)) { piece.x--; lockT = 0; } });
    arRepeat('KeyA', rep, 170, 45, () => { if (fits(piece, -1, 0)) { piece.x--; lockT = 0; } });
    arRepeat('ArrowRight', rep, 170, 45, () => { if (fits(piece, 1, 0)) { piece.x++; lockT = 0; } });
    arRepeat('KeyD', rep, 170, 45, () => { if (fits(piece, 1, 0)) { piece.x++; lockT = 0; } });
    const soft = arHeld('ArrowDown') || arHeld('KeyS');
    fall += dt * (soft ? 12 : 1);
    if (fall >= gravity) {
      fall = 0;
      if (fits(piece, 0, 1)) { piece.y++; if (soft) score++; }
      else lockT += gravity;
    }
    /* lock delay: a piece that has landed still gets half a second of
       sliding, which is what makes tucking into an overhang possible */
    if (!fits(piece, 0, 1)) { lockT += dt; if (lockT > 500) lock(); } else lockT = 0;
  };

  const cell = (c, x, y, type, alpha) => {
    const col = T_COLOR[type] || pal.acc;
    c.globalAlpha = alpha == null ? 1 : alpha;
    c.fillStyle = col;
    arRound(c, x + 1, y + 1, T_CELL - 2, T_CELL - 2, 5); c.fill();
    c.fillStyle = pal.gloss;
    arRound(c, x + 3, y + 3, T_CELL - 6, (T_CELL - 6) * .42, 3); c.fill();
    c.globalAlpha = 1;
  };

  /* ── the fixed furniture: ground, well, grid, the three panel boxes and
     the key hints. None of it changes while the game runs, so it is painted
     once into the offscreen board and blitted per frame (see arBack). The
     grid alone was 28 separate stroked paths every single frame. */
  const px = BX + BW + PAD * 2;
  const BOXES = [[T.next, BY + 14, 74], [T.then, BY + 118, 60], [T.hold, BY + 210, 74]];
  arBack(b => {
    b.fillStyle = pal.ground; b.fillRect(0, 0, W, H);
    b.fillStyle = pal.well;
    arRound(b, BX - 6, BY - 6, BW + 12, BH + 12, 14); b.fill();
    b.strokeStyle = pal.line; b.lineWidth = 1; b.globalAlpha = .35;
    b.beginPath();
    for (let x = 1; x < T_COLS; x++) { b.moveTo(BX + x * T_CELL, BY); b.lineTo(BX + x * T_CELL, BY + BH); }
    for (let y = 1; y < T_ROWS; y++) { b.moveTo(BX, BY + y * T_CELL); b.lineTo(BX + BW, BY + y * T_CELL); }
    b.stroke();                                   // ONE path for the whole grid
    b.globalAlpha = 1;
    BOXES.forEach(([label, y, h]) => {
      arText(b, label, px, y - 12, 10.5, 750, pal.dim);
      b.fillStyle = pal.panel;
      arRound(b, px, y, PANEL, h, 14); b.fill();
    });
    arText(b, T.scoreCap, px, BY + 306, 10.5, 750, pal.dim);
    arText(b, T.keys1, px, BY + BH - 42, 10.5, 620, pal.faint);
    arText(b, T.keys2, px, BY + BH - 24, 10.5, 620, pal.faint);
  });

  const draw = c => {
    arDrawBack(c);
    // settled blocks
    for (let y = 0; y < T_ROWS; y++) for (let x = 0; x < T_COLS; x++) {
      if (grid[y][x]) cell(c, BX + x * T_CELL, BY + y * T_CELL, grid[y][x]);
    }
    if (piece && !dead) {
      // ghost
      let d = 0; while (fits(piece, 0, d + 1)) d++;
      cellsOf(piece).forEach(([x, y]) => { if (y + d >= 0) cell(c, BX + x * T_CELL, BY + (y + d) * T_CELL, piece.type, .18); });
      cellsOf(piece).forEach(([x, y]) => { if (y >= 0) cell(c, BX + x * T_CELL, BY + y * T_CELL, piece.type); });
    }
    // panel: only the pieces and the numbers, the boxes are in the backdrop
    const mini = (type, cx, cy) => {
      if (!type) return;
      const cells = T_SHAPES[type];
      const w = Math.max(...cells.map(p => p[0])) + 1, hgt = Math.max(...cells.map(p => p[1])) + 1;
      const s = 15;
      cells.forEach(([x, y]) => {
        c.fillStyle = T_COLOR[type];
        arRound(c, cx - w * s / 2 + x * s + 1, cy - hgt * s / 2 + y * s + 1, s - 2, s - 2, 3); c.fill();
      });
    };
    mini(bag[0], px + PANEL / 2, BY + 14 + 37);
    mini(bag[1], px + PANEL / 2, BY + 118 + 30);
    mini(hold, px + PANEL / 2, BY + 210 + 37);
    arText(c, String(score), px, BY + 328, 24, 800, pal.ink);
    arText(c, T.lvl.replace('{level}', level).replace('{lines}', lines), px, BY + 354, 11.5, 650, pal.dim);
    arText(c, T.bestCap.replace('{n}', arBest('tetris')), px, BY + 376, 11.5, 650, pal.dim);

    if (!started && !dead) arCard(c, 'Tetris', [T.help1, T.help2], pal);
    else if (dead) arCard(c, T.over, [T.overLine.replace('{score}', score).replace('{lines}', lines), T.best.replace('{n}', arBest('tetris'))], pal);
    else if (AR.paused) arCard(c, T.paused, [T.resume], pal);
  };
  arLoop(step, draw, { fps: 30 });
  arOn(AR.cv, 'click', () => { if (dead) reset(); else started = true; });
}

/* ═══ 3 · 2048 ═══════════════════════════════════════════════════════════
   The whole feel of this game is in the animation: a board that snaps
   between states is unreadable, because you cannot see WHICH tile merged
   into which. Every tile therefore keeps where it came from and is drawn
   interpolated; merges pop, spawns grow. */
function g2048() {
  const pal = arPal();
  /* canvas text, resolved ONCE per game start: the draw path never calls L() */
  const T = { score: L('Score {n}'), best: L('Best {n}'), stuck: L('No moves left') };
  const N = 4, GAP = 12, CS = 96;
  const BOARD = N * CS + (N + 1) * GAP;
  const W = BOARD, H = BOARD + 64;
  const ctx = arCanvas(W, H);
  /* ⚠ 2 AND 4 FLIP WITH THE THEME. Every other tile is a saturated colour
     that carries white text on any ground, but the two lowest are neutrals:
     on a light board the dark-slate versions read as holes rather than as
     tiles, which is exactly backwards for the two you see most. */
  const COL = pal.light ? {
    2: ['#dfe4ee', '#2c2c2e'], 4: ['#cbd3e2', '#2c2c2e'], 8: ['#0088ff', '#fff'],
    16: ['#0088ff', '#fff'], 32: ['#6d7cff', '#fff'], 64: ['#db34f2', '#fff'],
    128: ['#ff9230', '#231a05'], 256: ['#ff9230', '#fff'], 512: ['#ff4245', '#fff'],
    1024: ['#16a34a', '#fff'], 2048: ['#0891b2', '#fff'],
  } : {
    2: ['#3a4152', '#f2f2f7'], 4: ['#46506a', '#f2f2f7'], 8: ['#0088ff', '#fff'],
    16: ['#0088ff', '#fff'], 32: ['#6d7cff', '#fff'], 64: ['#db34f2', '#fff'],
    128: ['#ff9230', '#231a05'], 256: ['#ff9230', '#fff'], 512: ['#ff4245', '#fff'],
    1024: ['#34c759', '#06240f'], 2048: ['#00c3d0', '#04222a'],
  };
  let cells, score, over, won, anim, moved;

  const at = (r, c) => cells[r * N + c];
  const put = (r, c, v) => { cells[r * N + c] = v; };
  const empties = () => { const o = []; for (let i = 0; i < N * N; i++) if (!cells[i]) o.push(i); return o; };
  const addTile = () => {
    const e = empties();
    if (!e.length) return;
    const i = e[(Math.random() * e.length) | 0];
    cells[i] = { v: Math.random() < 0.9 ? 2 : 4, r: (i / N) | 0, c: i % N, fr: (i / N) | 0, fc: i % N, born: performance.now(), pop: 0 };
  };
  const reset = () => {
    cells = new Array(N * N).fill(null);
    score = 0; over = false; won = false; anim = 0;
    addTile(); addTile(); hud();
  };
  function hud() { $('gameScore').textContent = L('Score {score} · Best {best}', { score, best: arBest('2048') }); }

  /* one axis, one direction, done by collapsing each line — the classic
     trap is merging a tile twice in a single move (4·4·8 → 16), so a tile
     that has just merged is frozen for the rest of the move */
  const slide = dir => {
    const next = new Array(N * N).fill(null);
    moved = false;
    const rev = dir === 'R' || dir === 'D';
    for (let a = 0; a < N; a++) {
      const line = [];
      for (let b = 0; b < N; b++) {
        const r = (dir === 'L' || dir === 'R') ? a : b;
        const c = (dir === 'L' || dir === 'R') ? b : a;
        const t = at(r, c);
        if (t) line.push(t);
      }
      if (rev) line.reverse();
      const out = [];
      for (let i = 0; i < line.length; i++) {
        const t = line[i];
        if (out.length && !out[out.length - 1].justMerged && out[out.length - 1].v === t.v) {
          const p = out[out.length - 1];
          p.v *= 2; p.justMerged = true; p.pop = 1;
          score += p.v;
          if (p.v === 2048 && !won) { won = true; say(L('2048! Keep going.'), 'success'); }
          t.gone = p;
          moved = true;
        } else out.push(t);
      }
      if (rev) out.reverse();
      for (let b = 0; b < N; b++) {
        const r = (dir === 'L' || dir === 'R') ? a : b;
        const c = (dir === 'L' || dir === 'R') ? b : a;
        /* packed against the wall the move was towards: left/up fill from
           index 0, right/down fill so the LAST tile lands on the last cell */
        const chosen = rev ? out[out.length - N + b] : out[b];
        if (chosen) {
          if (chosen.r !== r || chosen.c !== c) moved = true;
          chosen.fr = chosen.r; chosen.fc = chosen.c;
          chosen.r = r; chosen.c = c;
          next[r * N + c] = chosen;
        }
      }
    }
    return next;
  };
  const canMove = () => {
    if (empties().length) return true;
    for (let r = 0; r < N; r++) for (let c = 0; c < N; c++) {
      const v = at(r, c).v;
      if (c + 1 < N && at(r, c + 1).v === v) return true;
      if (r + 1 < N && at(r + 1, c).v === v) return true;
    }
    return false;
  };
  const move = dir => {
    if (over || anim > 0) return;
    const before = cells.map(t => t ? t.v + ':' + t.r + ',' + t.c : '-').join('|');
    cells.forEach(t => { if (t) { t.justMerged = false; t.fr = t.r; t.fc = t.c; } });
    const next = slide(dir);
    const after = next.map(t => t ? t.v + ':' + t.r + ',' + t.c : '-').join('|');
    if (before === after && !moved) return;
    cells = next;
    anim = 110;
    setTimeout(() => {
      addTile(); hud();
      if (!canMove()) {
        over = true;
        if (arSubmit('2048', score)) say(L('New {game} record: {score}', { game: '2048', score }), 'success');
        hud();
      }
    }, 110);
  };
  reset();
  arKeyboard(code => {
    if (over) { if (code === 'Space' || code === 'Enter') reset(); return; }
    if (code === 'ArrowLeft' || code === 'KeyA') move('L');
    else if (code === 'ArrowRight' || code === 'KeyD') move('R');
    else if (code === 'ArrowUp' || code === 'KeyW') move('U');
    else if (code === 'ArrowDown' || code === 'KeyS') move('D');
  });
  arSwipe(AR.cv, d => {
    if (over) { reset(); return; }
    if (d) move(d);
  });

  const step = dt => { if (anim > 0) anim = Math.max(0, anim - dt); cells.forEach(t => { if (t && t.pop > 0) t.pop = Math.max(0, t.pop - dt / 130); }); };
  /* board, wells and the title: seventeen rounded rects that never move, so
     they are painted once and blitted (see arBack) */
  const oy = 56;
  arBack(b => {
    b.fillStyle = pal.ground; b.fillRect(0, 0, W, H);
    arText(b, '2048', 4, 22, 22, 800, pal.ink);
    b.fillStyle = pal.panel;
    arRound(b, 0, oy, BOARD, BOARD, 18); b.fill();
    b.fillStyle = pal.well;
    for (let r = 0; r < N; r++) for (let cc = 0; cc < N; cc++) {
      arRound(b, GAP + cc * (CS + GAP), oy + GAP + r * (CS + GAP), CS, CS, 12); b.fill();
    }
  });

  const draw = c => {
    arDrawBack(c);
    arText(c, T.score.replace('{n}', score), W - 4, 16, 12.5, 700, pal.dim, 'right');
    arText(c, T.best.replace('{n}', arBest('2048')), W - 4, 34, 11.5, 650, pal.faint, 'right');
    const k = anim > 0 ? 1 - anim / 110 : 1;
    const ease = 1 - Math.pow(1 - k, 3);
    cells.forEach(t => {
      if (!t) return;
      const r = t.fr + (t.r - t.fr) * ease, cc = t.fc + (t.c - t.fc) * ease;
      const grow = Math.min(1, (performance.now() - (t.born || 0)) / 120);
      const s = (t.pop > 0 ? 1 + t.pop * 0.10 : 1) * (t.born ? (0.6 + grow * 0.4) : 1);
      const x = GAP + cc * (CS + GAP), y = oy + GAP + r * (CS + GAP);
      const w = CS * s, h = CS * s;
      const [bg, fg] = COL[t.v] || ['#00c0e8', '#fff'];
      c.fillStyle = bg;
      arRound(c, x + (CS - w) / 2, y + (CS - h) / 2, w, h, 12); c.fill();
      const size = t.v > 999 ? 26 : t.v > 99 ? 32 : 38;
      arText(c, String(t.v), x + CS / 2, y + CS / 2 + 1, size, 800, fg, 'center');
    });
    if (over) arCard(c, T.stuck, [T.score.replace('{n}', score), T.best.replace('{n}', arBest('2048'))], pal);
  };
  arLoop(step, draw, { fps: 30 });
  arOn(AR.cv, 'click', () => { if (over) reset(); });
}

/* ═══ 4 · BREAKOUT ═══════════════════════════════════════════════════════
   The paddle is the mouse — no key input at all, so it is the one game
   that works while the keyboard still belongs to the car. The ball takes
   its angle from WHERE on the paddle it lands, which is the whole skill
   of the game; a ball that only mirrors its Y is a coin toss.            */
function gBreakout() {
  const pal = arPal();
  /* canvas text, resolved ONCE per game start: the draw path never calls L() */
  const T = {
    lvl: L('LEVEL {n}'), serve: L('Move the mouse · click to serve'),
    over: L('Game over'), win: L('You cleared all nine levels'), score: L('Score {n}'), best: L('Best {n}'),
  };
  const W = 680, H = 460;
  const ctx = arCanvas(W, H);
  const ROWS = 6, COLS = 12, BW = 48, BH = 18, BGAP = 6, TOP = 56;
  const COLOURS = ['#ff4245', '#ff9230', '#ffd600', '#34c759', '#00c3d0', '#db34f2'];
  let bricks, ball, paddle, lives, score, level, state, particles;

  const build = () => {
    bricks = [];
    const offX = (W - (COLS * BW + (COLS - 1) * BGAP)) / 2;
    for (let r = 0; r < ROWS; r++) for (let c = 0; c < COLS; c++) {
      /* from level 3 the top two rows need two hits — the board gets
         harder without getting bigger, which keeps every level readable */
      const hp = (level >= 3 && r < 2) ? 2 : 1;
      bricks.push({ x: offX + c * (BW + BGAP), y: TOP + r * (BH + BGAP), hp, c: COLOURS[r % COLOURS.length] });
    }
  };
  const launch = () => {
    const sp = 5.4 + level * 0.5;
    ball = { x: paddle.x, y: H - 60, vx: sp * (Math.random() < .5 ? -.5 : .5), vy: -sp, r: 7 };
  };
  const reset = (full) => {
    if (full) { score = 0; lives = 3; level = 1; }
    paddle = { x: W / 2, w: 108, h: 12 };
    particles = [];
    build(); launch();
    if (AR.back) AR.back.paint();      // a fresh wall on the cached board
    state = 'ready';
    hud();
  };
  function hud() { $('gameScore').textContent = L('Score {score} · Lv {level} · {lives} · Best {best}', { score, level, lives: '♥'.repeat(Math.max(0, lives)), best: arBest('breakout') }); }
  reset(true);

  arOn(AR.cv, 'pointermove', e => {
    const b = AR.cv.getBoundingClientRect();
    paddle.x = clamp((e.clientX - b.left) / b.width * W, paddle.w / 2, W - paddle.w / 2);
    if (state === 'ready') ball.x = paddle.x;
  });
  arOn(AR.cv, 'click', () => {
    if (state === 'ready') state = 'play';
    else if (state === 'over' || state === 'win') reset(state === 'over');
  });
  arKeyboard(code => {
    if (code !== 'Space') return;
    if (state === 'ready') state = 'play';
    else if (state === 'over' || state === 'win') reset(state === 'over');
  });

  const step = dt => {
    const f = Math.min(2.2, dt / 16.67);
    if (state === 'ready') { ball.x = paddle.x; return; }
    if (state !== 'play') return;
    ball.x += ball.vx * f; ball.y += ball.vy * f;
    if (ball.x < ball.r) { ball.x = ball.r; ball.vx = Math.abs(ball.vx); }
    if (ball.x > W - ball.r) { ball.x = W - ball.r; ball.vx = -Math.abs(ball.vx); }
    if (ball.y < ball.r + 28) { ball.y = ball.r + 28; ball.vy = Math.abs(ball.vy); }
    // paddle
    const py = H - 34;
    if (ball.vy > 0 && ball.y + ball.r >= py && ball.y - ball.r <= py + paddle.h &&
        ball.x > paddle.x - paddle.w / 2 - 4 && ball.x < paddle.x + paddle.w / 2 + 4) {
      const hit = clamp((ball.x - paddle.x) / (paddle.w / 2), -1, 1);
      const sp = Math.min(11, Math.hypot(ball.vx, ball.vy) * 1.012);
      const ang = hit * 1.05;                       // ±60°, never a flat return
      ball.vx = Math.sin(ang) * sp;
      ball.vy = -Math.abs(Math.cos(ang) * sp);
      ball.y = py - ball.r;
    }
    // bricks
    for (let i = 0; i < bricks.length; i++) {
      const b = bricks[i];
      if (ball.x + ball.r < b.x || ball.x - ball.r > b.x + BW ||
          ball.y + ball.r < b.y || ball.y - ball.r > b.y + BH) continue;
      /* bounce off the face the ball actually came through, or a corner
         hit sends it straight back into the brick it just broke */
      const ox = Math.min(ball.x + ball.r - b.x, b.x + BW - (ball.x - ball.r));
      const oy = Math.min(ball.y + ball.r - b.y, b.y + BH - (ball.y - ball.r));
      if (ox < oy) ball.vx = -ball.vx; else ball.vy = -ball.vy;
      b.hp--;
      score += 10 * level;
      for (let p = 0; p < 7; p++) particles.push({ x: ball.x, y: ball.y, vx: (Math.random() - .5) * 4, vy: (Math.random() - .5) * 4, life: 1, c: b.c });
      if (b.hp <= 0) bricks.splice(i, 1);
      rebuild();                 // the wall changed: repaint the cached board
      hud();
      break;
    }
    if (!bricks.length) {
      level++; score += 100;
      if (level > 9) { state = 'win'; if (arSubmit('breakout', score)) say(L('New {game} record: {score}', { game: 'Breakout', score }), 'success'); }
      else { build(); launch(); rebuild(); state = 'ready'; }
      hud();
    }
    if (ball.y > H + 20) {
      lives--;
      if (lives <= 0) {
        state = 'over';
        if (arSubmit('breakout', score)) say(L('New {game} record: {score}', { game: 'Breakout', score }), 'success');
      } else { launch(); state = 'ready'; }
      hud();
    }
    particles.forEach(p => { p.x += p.vx * f; p.y += p.vy * f; p.vy += .12 * f; p.life -= .035 * f; });
    particles = particles.filter(p => p.life > 0);
  };

  /* ⚠ THE WALL IS PART OF THE BACKDROP, AND IT ONLY REPAINTS WHEN IT BREAKS.
     Seventy-two bricks at three fills each, sixty times a second, for a wall
     that changes perhaps twice a second. It lives in the offscreen board with
     the ground and the header; `rebuild()` repaints it, and the two places
     the wall can change (a brick lost, a level built) call it. */
  const rebuild = () => {
    if (!AR.back) return;
    AR.back.paint();
  };
  arBack(c => {
    c.fillStyle = pal.ground; c.fillRect(0, 0, W, H);
    c.strokeStyle = pal.line; c.lineWidth = 1;
    c.beginPath(); c.moveTo(0, 28.5); c.lineTo(W, 28.5); c.stroke();
    arText(c, 'BREAKOUT', 10, 15, 11, 800, pal.faint);
    (bricks || []).forEach(b => {
      c.fillStyle = b.c;
      c.globalAlpha = b.hp > 1 ? 1 : .82;
      arRound(c, b.x, b.y, BW, BH, 5); c.fill();
      c.globalAlpha = 1;
      c.fillStyle = 'rgba(255,255,255,.25)';
      arRound(c, b.x + 3, b.y + 3, BW - 6, 5, 2.5); c.fill();
      if (b.hp > 1) { c.fillStyle = 'rgba(0,0,0,.28)'; arRound(c, b.x + BW / 2 - 4, b.y + BH / 2 - 2, 8, 4, 2); c.fill(); }
    });
  });
  const draw = c => {
    arDrawBack(c);
    arText(c, T.lvl.replace('{n}', level), W / 2, 15, 11, 750, pal.dim, 'center');
    arText(c, '♥'.repeat(Math.max(0, lives)), W - 10, 15, 12, 700, '#ff4245', 'right');
    particles.forEach(p => { c.globalAlpha = Math.max(0, p.life); c.fillStyle = p.c; c.fillRect(p.x - 2, p.y - 2, 4, 4); });
    c.globalAlpha = 1;
    const py = H - 34;
    /* ⚠ NO shadowBlur ON A 60 fps LOOP. Two blurred sources per frame was
       two full-surface Gaussian passes; a faint oversized copy underneath
       reads as the same glow and is one ordinary fill. */
    c.globalAlpha = .25; c.fillStyle = pal.acc;
    arRound(c, paddle.x - paddle.w / 2 - 3, py - 3, paddle.w + 6, paddle.h + 6, 9); c.fill();
    c.globalAlpha = 1; c.fillStyle = pal.acc;
    arRound(c, paddle.x - paddle.w / 2, py, paddle.w, paddle.h, 6); c.fill();
    c.globalAlpha = .28; c.fillStyle = pal.light ? pal.ink : '#fff';
    c.beginPath(); c.arc(ball.x, ball.y, ball.r * 2.1, 0, 7); c.fill();
    c.globalAlpha = 1; c.fillStyle = pal.light ? pal.ink : '#fff';
    c.beginPath(); c.arc(ball.x, ball.y, ball.r, 0, 7); c.fill();
    if (state === 'ready') arText(c, T.serve, W / 2, H - 66, 13, 700, pal.dim, 'center');
    if (state === 'over') arCard(c, T.over, [T.score.replace('{n}', score), T.best.replace('{n}', arBest('breakout'))], pal);
    if (state === 'win') arCard(c, T.win, [T.score.replace('{n}', score), T.best.replace('{n}', arBest('breakout'))], pal);
  };
  arLoop(step, draw);
}

/* ═══ the library ═════════════════════════════════════════════════════════ */
const AR_GAMES = [
  {
    id: 'snake', n: 'Snake', d: N('Eat, grow, do not bite yourself.'), c: '#34c759', run: gSnake,
    art: '<rect x="6" y="26" width="10" height="10" rx="3"/><rect x="18" y="26" width="10" height="10" rx="3"/>' +
         '<rect x="30" y="26" width="10" height="10" rx="3"/><rect x="30" y="14" width="10" height="10" rx="3"/>' +
         '<circle cx="46" cy="10" r="5"/>',
  },
  {
    id: 'tetris', n: 'Tetris', d: N('Seven-bag, wall kicks, hold.'), c: '#db34f2', run: gTetris,
    art: '<rect x="6" y="6" width="13" height="13" rx="3"/><rect x="21" y="6" width="13" height="13" rx="3"/>' +
         '<rect x="21" y="21" width="13" height="13" rx="3"/><rect x="36" y="21" width="13" height="13" rx="3"/>',
  },
  {
    id: '2048', n: '2048', d: N('Slide, merge, keep the board alive.'), c: '#ff9230', run: g2048,
    art: '<rect x="5" y="5" width="18" height="18" rx="5"/><rect x="27" y="5" width="18" height="18" rx="5"/>' +
         '<rect x="5" y="27" width="18" height="18" rx="5"/><rect x="27" y="27" width="18" height="18" rx="5" opacity=".45"/>',
  },
  {
    id: 'breakout', n: 'Breakout', d: N('Mouse only. The paddle is your hand.'), c: '#00c3d0', run: gBreakout,
    art: '<rect x="4" y="6" width="14" height="7" rx="2"/><rect x="20" y="6" width="14" height="7" rx="2"/>' +
         '<rect x="36" y="6" width="14" height="7" rx="2"/><rect x="12" y="17" width="14" height="7" rx="2"/>' +
         '<rect x="28" y="17" width="14" height="7" rx="2"/><circle cx="27" cy="34" r="4"/>' +
         '<rect x="14" y="42" width="26" height="6" rx="3"/>',
  },
];

SCREEN_RENDER.arcade = function renderArcade() {
  arBestLoad();
  const wrap = $('gamesGrid');
  wrap.innerHTML = '';
  wrap.classList.add('stagger');
  AR_GAMES.forEach((g, i) => {
    const best = arBest(g.id);
    const b = el('button', 'ar-card',
      /* ⚠ fill as a STYLE, not an attribute: this sheet sets
         `svg { fill:none; stroke:currentColor }` globally for the icon set,
         and a CSS declaration beats a presentation attribute — as an
         attribute these tiles came out as white outlines. */
      `<span class="ar-art" style="background:${g.c}22">` +
      `<svg viewBox="0 0 54 54" width="34" height="34" style="fill:${g.c};stroke:none">${g.art}</svg></span>` +
      /* the same shape again, huge and faint in the corner: a card the
         height of the panel is mostly empty otherwise, and an empty card
         reads as a card that has not finished loading */
      `<span class="ar-ghost"><svg viewBox="0 0 54 54" width="210" height="210" style="fill:${g.c};stroke:none">${g.art}</svg></span>` +
      `<span class="n">${esc(g.n)}</span><span class="d">${esc(L(g.d))}</span>` +
      `<span class="ar-best">${best ? esc(L('Best {n}', { n: best.toLocaleString('en-US') })) : esc(L('Not played yet'))}</span>`);
    b.style.setProperty('--i', i);
    b.onclick = () => startGame(g);
    wrap.appendChild(b);
  });
  renderArcadeTick();
};

function renderArcadeTick() {
  if (S.app !== 'arcade') return;
  const moving = !!(S.t && S.t.speed > 5);
  $('arcadeLock').classList.toggle('on', moving);
  /* ⚠ and it CLOSES a game that is already running. The lock used to be a
     banner on the library only, so a driver could start a game parked and
     keep playing at 90 km/h with the keyboard taken off the car. */
  if (moving && AR.def) { arStop(); $('gameOverlay').classList.remove('on'); S.game = null; say(L('Game closed. The vehicle is moving.'), 'warning'); }
}

function startGame(g) {
  if (S.t && S.t.speed > 5) { say(L('Park the vehicle to play'), 'warning'); return; }
  arStop();
  arBestLoad();
  AR.def = g;
  AR.hint = L('Click or press Space');   // arCard's footer, resolved once per game — never in the draw path
  S.game = g.n;
  $('gameName').textContent = g.n;
  $('gameScore').textContent = '';
  $('gameOverlay').classList.add('on');
  /* the overlay animates in; build the canvas AFTER the layout settles or
     it measures the play area mid-transition and comes out the wrong size */
  requestAnimationFrame(() => {
    if (AR.def !== g) return;
    try { g.run(); } catch (e) { console.error('[arcade] ' + g.id, e); say(L('That game failed to start'), 'error'); }
  });
}

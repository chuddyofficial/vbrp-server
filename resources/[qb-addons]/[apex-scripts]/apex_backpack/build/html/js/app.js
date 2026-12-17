/* ====================================================
   Apex Backpack — NUI bridge  (OPEN SOURCE)
   Lua -> NUI : window 'message' { action, payload }
   NUI -> Lua : fetch https://<resource>/<callback>
   ==================================================== */
(() => {
  'use strict';

  const RES = (typeof GetParentResourceName === 'function')
    ? GetParentResourceName() : 'apex_backpack';

  const $  = (sel) => document.querySelector(sel);

  // ---- elements ----
  const overlay  = $('#overlay');
  const cardPin  = $('#card-pin');
  const cardFp   = $('#card-fp');
  const pinTitle = $('#pin-title');
  const pinSub   = $('#pin-sub');
  const pinHint  = $('#pin-hint');
  const pinDots  = $('#pin-dots');
  const pinBadge = $('#pin-badge');
  const fpTitle  = $('#fp-title');
  const fpSub    = $('#fp-sub');
  const fpStatus = $('#fp-status');
  const fpScanner= $('#fp-scanner');
  const fpFill   = $('#fp-fill');
  const fpPrintFill = $('#fp-print-fill');

  // ---- localisable strings (overridable via bootstrap) ----
  const L = {
    pin_enter:    'Enter PIN',
    pin_set:      'Set a PIN',
    pin_confirm:  'Confirm PIN',
    pin_mismatch: "PINs didn't match — try again",
    pin_wrong:    'Wrong PIN',
    pin_attempts: '{n} attempts left',
    pin_locked:   'Too many attempts',
    cancel_hint:  'Press ESC to cancel',
    fp_scan:      'Biometric Scan',
    fp_enroll:    'Register Fingerprint',
    fp_scanning:  'Scanning…',
    fp_granted:   'Access granted',
    fp_registered:'Fingerprint registered',
    fp_denied:    'Access denied',
    fp_place:     'Place your finger to scan',
  };

  // ---- state ----
  let active = null;            // 'pin' | 'fp' | null
  let pin = {};                 // pin screen state
  let timers = [];

  const post = (name, data = {}) =>
    fetch(`https://${RES}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(data),
    }).then((r) => r.json()).catch(() => ({}));

  const after = (ms, fn) => { const t = setTimeout(fn, ms); timers.push(t); return t; };
  const clearTimers = () => { timers.forEach(clearTimeout); timers = []; };

  /* ---------------- Theme ---------------- */
  function hexToRgb(hex) {
    if (!hex) return null;
    const m = String(hex).trim().replace('#', '');
    const h = m.length === 3 ? m.split('').map((c) => c + c).join('') : m;
    const n = parseInt(h, 16);
    if (Number.isNaN(n) || h.length !== 6) return null;
    return `${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}`;
  }

  function setVar(name, val) {
    if (val) document.documentElement.style.setProperty(name, val);
  }

  function applyTheme(t) {
    if (!t) return;
    setVar('--brand', t.brand);
    setVar('--brand-dark', t.brandDark);
    setVar('--bg', t.bg);
    setVar('--bg-card', t.bgCard);
    setVar('--bg-raised', t.bgRaised);
    setVar('--bg-sidebar', t.bgSidebar);
    setVar('--border', t.border);
    setVar('--border-hi', t.borderHi);
    setVar('--text', t.text);
    setVar('--text-sub', t.textSub);
    setVar('--success', t.success);
    setVar('--warning', t.warning);
    setVar('--error', t.error);
    setVar('--info', t.info);
    setVar('--brand-rgb', hexToRgb(t.brand));
    setVar('--success-rgb', hexToRgb(t.success));
    setVar('--error-rgb', hexToRgb(t.error));
  }

  function applyLocale(loc) {
    if (!loc) return;
    for (const k in L) if (loc[k] != null) L[k] = loc[k];
  }

  /* ---------------- Open / close ---------------- */
  function show(card) {
    overlay.hidden = false;
    cardPin.hidden = card !== cardPin;
    cardFp.hidden  = card !== cardFp;
    // re-trigger entry animation
    card.classList.remove('shake');
    void card.offsetWidth;
  }

  function closeAll() {
    clearTimers();
    active = null;
    overlay.hidden = true;
    cardPin.hidden = true;
    cardFp.hidden = true;
    pinBadge.classList.remove('ok', 'bad');
    fpScanner.classList.remove('scanning', 'ok', 'bad');
    fpStatus.classList.remove('ok', 'bad');
    fpFill.classList.remove('ok', 'bad');
    fpFill.style.transition = 'none';
    fpFill.style.width = '0%';
    fpPrintFill.style.transition = 'none';
    fpPrintFill.style.clipPath = 'inset(100% 0 0 0)';
  }

  function cancel() {
    post('ui_close', { reason: 'cancel' });
    closeAll();
  }

  /* ---------------- PIN screen ---------------- */
  function renderDots() {
    pinDots.innerHTML = '';
    for (let i = 0; i < pin.length; i++) {
      const d = document.createElement('span');
      d.className = 'dot' + (i < pin.buffer.length ? ' filled' : '');
      pinDots.appendChild(d);
    }
  }

  function openPinEnter(p) {
    active = 'pin';
    pin = {
      mode: 'enter',
      length: p.length || 4,
      buffer: '',
      attemptsLeft: p.attempts || 3,
    };
    pinBadge.classList.remove('ok', 'bad');
    pinTitle.textContent = L.pin_enter;
    pinSub.textContent = p.label || 'Backpack';
    pinHint.textContent = L.cancel_hint;
    renderDots();
    show(cardPin);
  }

  function openPinSet(p) {
    active = 'pin';
    pin = {
      mode: 'set',
      stage: 'first',
      length: p.length || 4,
      buffer: '',
      first: null,
    };
    pinBadge.classList.remove('ok', 'bad');
    pinTitle.textContent = L.pin_set;
    pinSub.textContent = p.label || 'Backpack';
    pinHint.textContent = L.cancel_hint;
    renderDots();
    show(cardPin);
  }

  function pinError(msg) {
    cardPin.classList.remove('shake');
    void cardPin.offsetWidth;
    cardPin.classList.add('shake');
    pinHint.textContent = msg;
    pin.buffer = '';
    renderDots();
  }

  async function pinComplete() {
    if (pin.mode === 'set') {
      if (pin.stage === 'first') {
        pin.first = pin.buffer;
        pin.buffer = '';
        pin.stage = 'confirm';
        pinTitle.textContent = L.pin_confirm;
        pinHint.textContent = L.cancel_hint;
        renderDots();
        return;
      }
      // confirm stage
      if (pin.buffer !== pin.first) {
        pin.stage = 'first';
        pin.first = null;
        pinTitle.textContent = L.pin_set;
        pinError(L.pin_mismatch);
        return;
      }
      const res = await post('pin_set_submit', { pin: pin.buffer });
      if (res && res.ok) {
        pinBadge.classList.add('ok');
        after(600, closeAll);
      } else {
        pin.stage = 'first';
        pin.first = null;
        pinTitle.textContent = L.pin_set;
        pinError(res && res.message ? res.message : L.pin_wrong);
      }
      return;
    }

    // enter mode
    const res = await post('pin_enter_submit', { pin: pin.buffer });
    if (res && res.ok) {
      pinBadge.classList.add('ok');
      after(450, closeAll);
      return;
    }
    pin.attemptsLeft -= 1;
    if (pin.attemptsLeft <= 0) {
      pinBadge.classList.add('bad');
      pinError(L.pin_locked);
      post('ui_close', { reason: 'attempts' });
      after(900, closeAll);
    } else {
      pinError(`${L.pin_wrong} — ${L.pin_attempts.replace('{n}', pin.attemptsLeft)}`);
    }
  }

  function pinKey(k) {
    if (active !== 'pin') return;
    if (k === 'cancel') return cancel();
    if (k === 'del') { pin.buffer = pin.buffer.slice(0, -1); return renderDots(); }
    if (!/^[0-9]$/.test(k)) return;
    if (pin.buffer.length >= pin.length) return;
    pin.buffer += k;
    renderDots();
    if (pin.buffer.length >= pin.length) after(120, pinComplete);
  }

  /* ---------------- Fingerprint screen ---------------- */
  function openFp(p) {
    active = 'fp';
    const enroll = p.mode === 'enroll';
    const scanMs = p.scanMs || 2600;
    fpScanner.classList.remove('ok', 'bad');
    fpStatus.classList.remove('ok', 'bad');
    fpFill.classList.remove('ok', 'bad');
    fpTitle.textContent = enroll ? L.fp_enroll : L.fp_scan;
    fpSub.textContent = p.label || 'Backpack';
    fpStatus.textContent = L.fp_scanning;
    show(cardFp);

    // start scan animation
    fpScanner.classList.add('scanning');
    fpFill.style.transition = 'none';
    fpFill.style.width = '0%';
    void fpFill.offsetWidth;
    fpFill.style.transition = `width ${scanMs}ms linear`;
    requestAnimationFrame(() => { fpFill.style.width = '100%'; });

    // reveal the fingerprint ridges from the bottom up over the same duration
    fpPrintFill.style.transition = 'none';
    fpPrintFill.style.clipPath = 'inset(100% 0 0 0)';
    void fpPrintFill.offsetWidth;
    fpPrintFill.style.transition = `clip-path ${scanMs}ms linear`;
    requestAnimationFrame(() => { fpPrintFill.style.clipPath = 'inset(0% 0 0 0)'; });

    after(scanMs + 60, async () => {
      const res = await post('fp_submit', { mode: p.mode || 'verify' });
      fpScanner.classList.remove('scanning');
      const ok = !!(res && res.ok);
      fpScanner.classList.add(ok ? 'ok' : 'bad');
      fpStatus.classList.add(ok ? 'ok' : 'bad');
      fpFill.classList.add(ok ? 'ok' : 'bad');
      fpStatus.textContent = ok
        ? (enroll ? L.fp_registered : L.fp_granted)
        : L.fp_denied;
      if (!ok) { cardFp.classList.remove('shake'); void cardFp.offsetWidth; cardFp.classList.add('shake'); }
      after(ok ? 650 : 1100, closeAll);
    });
  }

  /* ---------------- Input wiring ---------------- */
  document.querySelectorAll('.pad .key').forEach((btn) => {
    btn.addEventListener('click', () => {
      btn.classList.add('flash');
      setTimeout(() => btn.classList.remove('flash'), 130);
      pinKey(btn.dataset.k);
    });
  });

  window.addEventListener('keydown', (e) => {
    if (overlay.hidden) return;
    if (e.key === 'Escape') return cancel();
    if (active === 'pin') {
      if (/^[0-9]$/.test(e.key)) pinKey(e.key);
      else if (e.key === 'Backspace') pinKey('del');
      else if (e.key === 'Enter' && pin.buffer.length === pin.length) pinComplete();
    }
  });

  /* ---------------- Lua -> NUI ---------------- */
  window.addEventListener('message', (e) => {
    const msg = e.data || {};
    const p = msg.payload || {};
    switch (msg.action) {
      case 'bootstrap':     applyTheme(p.theme); applyLocale(p.locale); break;
      case 'pin_enter_open':openPinEnter(p); break;
      case 'pin_set_open':  openPinSet(p); break;
      case 'fp_open':       openFp(p); break;
      case 'close':         closeAll(); break;
    }
  });
})();

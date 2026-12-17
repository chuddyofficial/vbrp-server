/* ════════════════════════════════════════════════════════════
   APEX WEAPON LAB · hud.js
   The ballistics debug HUD (independent of the studio window)
   and the muzzle ring pulse. Lives as long as the stats stream
   flows; hides itself two seconds after the stream stops.
   ════════════════════════════════════════════════════════════ */

'use strict';

const Hud = { lastStats: null, hideTimer: null };
window.Hud = Hud;

function hudDrawPattern(pts) {
    const canvas = document.getElementById('hud-pattern');
    const ctx = canvas.getContext('2d');
    const W = canvas.width, H = canvas.height;
    ctx.clearRect(0, 0, W, H);

    ctx.strokeStyle = 'rgba(244,244,245,.10)';
    ctx.lineWidth = 1;
    ctx.beginPath(); ctx.moveTo(W / 2, 0); ctx.lineTo(W / 2, H); ctx.stroke();
    ctx.beginPath(); ctx.moveTo(0, H - 12); ctx.lineTo(W, H - 12); ctx.stroke();

    if (!pts || !pts.length) return;

    let maxX = 0.4, maxY = 0.4;
    for (const p of pts) {
        if (!p) continue;
        maxX = Math.max(maxX, Math.abs(p.x));
        maxY = Math.max(maxY, Math.abs(p.y));
    }
    const pad = 12;
    const sx = (W / 2 - pad) / maxX;
    const sy = (H - pad * 2) / maxY;

    ctx.strokeStyle = '#1F5EFF';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.moveTo(W / 2, H - pad);
    for (const p of pts) {
        if (!p) continue;
        ctx.lineTo(W / 2 + p.x * sx, H - pad - p.y * sy);
    }
    ctx.stroke();

    let i = 0;
    for (const p of pts) {
        if (!p) continue;
        i++;
        ctx.fillStyle = (i === pts.length) ? '#F4F4F5' : '#5C7AFF';
        ctx.beginPath();
        ctx.arc(W / 2 + p.x * sx, H - pad - p.y * sy, 2.2, 0, Math.PI * 2);
        ctx.fill();
    }
}

App.on('rangeStats', (s) => {
    Hud.lastStats = {
        rpm: s.rpm, dps: s.dps, stk: s.lastKill ? s.lastKill.stk : null,
        ttk: s.lastKill ? s.lastKill.ttk : null, hs: s.hs,
    };

    const hud = document.getElementById('apex-hud');
    hud.hidden = false;
    clearTimeout(Hud.hideTimer);
    Hud.hideTimer = setTimeout(() => { hud.hidden = true; }, 2200);

    document.getElementById('hud-rpm').textContent = s.rpm || 0;
    document.getElementById('hud-dps').textContent = s.dps || 0;
    document.getElementById('hud-avg').textContent = s.avgHit || 0;
    document.getElementById('hud-acc').textContent = (s.accuracy || 0) + '%';
    document.getElementById('hud-hs').textContent = (s.hs || 0) + '%';
    document.getElementById('hud-shots').textContent = s.shots || 0;

    const killEl = document.getElementById('hud-kill');
    if (s.lastKill) {
        killEl.hidden = false;
        killEl.textContent = App.Lf('hud_lastkill', 'LAST KILL · {n} shot(s) · {t}s TTK',
            { n: s.lastKill.stk, t: (s.lastKill.ttk / 1000).toFixed(2) });
    } else {
        killEl.hidden = true;
    }

    if (App.weapon) {
        document.getElementById('hud-weapon').textContent =
            App.weapon.name.replace('WEAPON_', '').toLowerCase();
    }

    hudDrawPattern(s.pattern);
});

/* muzzle ring pulse: retrigger the CSS animation per shot */
App.on('muzzleRing', () => {
    const wrap = document.getElementById('muzzle-ring');
    wrap.hidden = false;
    const ring = wrap.firstElementChild;
    ring.classList.remove('pop');
    void ring.offsetWidth;       // restart the animation
    ring.classList.add('pop');
});

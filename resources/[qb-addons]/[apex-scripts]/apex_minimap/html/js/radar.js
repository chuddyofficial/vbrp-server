/* ============================================================
   Apex Minimap Studio: radar.js
   ------------------------------------------------------------
   Radar preview: a small GTA-style radar window over the canvas
   that shows the map the way a player meets it. A few hundred
   metres around them, with the player arrow in the middle.

   It replaces the old in-game live preview. It needs no game, no
   runtime textures and no restart, and it is the question that
   matters while designing: "is this label readable at radar size,
   does this zone colour survive being that small?"

   It follows the mouse over the map; the pin button freezes it on
   the spot it is showing. Size, shape (square or round) and zoom
   are remembered per player.
   ============================================================ */
'use strict';

(function () {

    const W = 264, H = 172;             // CSS px of the radar window
    const ZOOMS = [200, 300, 450, 650, 900, 1300, 1800];   // metres across

    let host = null, cv = null, ctx = null;
    let queued = false;
    let centre = null;                  // atlas point being shown
    const t = (k, f) => App.t(k, f);

    function prefs() {
        const p = App.prefs().radar || {};
        return {
            on: !!p.on,
            zoom: ZOOMS.indexOf(p.zoom) >= 0 ? p.zoom : 650,
            shape: p.shape === 'round' ? 'round' : 'square',
            follow: p.follow !== false,
            pin: (p.pin && isFinite(p.pin.x) && isFinite(p.pin.y)) ? p.pin : null,
        };
    }
    function savePrefs(patch) {
        App.setPref('radar', Object.assign(prefs(), patch));
    }

    function build() {
        if (host) { return; }
        const wrap = document.getElementById('canvas-wrap');
        if (!wrap) { return; }
        host = document.createElement('div');
        host.id = 'radar-preview';
        host.hidden = true;
        host.innerHTML = `
            <div class="rp-head">
                <i class="fa-solid fa-satellite-dish"></i>
                <span class="rp-title">${t('radar_title', 'Radar preview')}</span>
                <span class="rp-spacer"></span>
                <button class="btn-icon sm" data-rp="out" data-tip="${t('radar_out', 'Show more')}"><i class="fa-solid fa-minus"></i></button>
                <button class="btn-icon sm" data-rp="in" data-tip="${t('radar_in', 'Show less')}"><i class="fa-solid fa-plus"></i></button>
                <button class="btn-icon sm" data-rp="shape" data-tip="${t('radar_shape', 'Square / round radar')}"><i class="fa-regular fa-circle"></i></button>
                <button class="btn-icon sm" data-rp="pin" data-tip="${t('radar_pin', 'Freeze on this spot / follow the mouse')}"><i class="fa-solid fa-thumbtack"></i></button>
                <button class="btn-icon sm" data-rp="close" data-tip="${t('tip_close', 'Close')}"><i class="fa-solid fa-xmark"></i></button>
            </div>
            <div class="rp-screen"><canvas></canvas><span class="rp-hint"></span></div>`;
        wrap.appendChild(host);
        cv = host.querySelector('canvas');
        ctx = cv.getContext('2d');

        host.addEventListener('mousedown', (e) => e.stopPropagation());   // not a canvas click
        host.addEventListener('wheel', (e) => {
            e.preventDefault(); e.stopPropagation();
            step(e.deltaY < 0 ? +1 : -1);
        }, { passive: false });
        host.querySelectorAll('[data-rp]').forEach(b => b.addEventListener('click', () => {
            const a = b.dataset.rp;
            if (a === 'in') { step(+1); }
            else if (a === 'out') { step(-1); }
            else if (a === 'shape') { savePrefs({ shape: prefs().shape === 'round' ? 'square' : 'round' }); sync(); }
            else if (a === 'pin') {
                const p = prefs();
                if (p.follow) { savePrefs({ follow: false, pin: centre ? { x: centre.x, y: centre.y } : null }); }
                else { savePrefs({ follow: true }); }
                sync();
            }
            else if (a === 'close') { setOn(false); }
        }));
    }

    function step(dir) {
        const i = ZOOMS.indexOf(prefs().zoom);
        const j = Math.max(0, Math.min(ZOOMS.length - 1, i - dir));
        savePrefs({ zoom: ZOOMS[j] });
        sync();
    }

    function sync() {
        if (!host) { return; }
        const p = prefs();
        host.classList.toggle('round', p.shape === 'round');
        host.classList.toggle('pinned', !p.follow);
        host.querySelector('[data-rp=pin]').classList.toggle('active', !p.follow);
        const btn = document.getElementById('btn-radar');
        if (btn) { btn.classList.toggle('active', p.on); }
        request();
    }

    function setOn(v) {
        build();
        savePrefs({ on: !!v });
        if (host) { host.hidden = !v; }
        sync();
    }

    function request() {
        if (queued || !host || host.hidden) { return; }
        queued = true;
        requestAnimationFrame(() => { queued = false; render(); });
    }

    function render() {
        if (!host || host.hidden || !window.Editor) { return; }
        const p = prefs();
        const k = window.devicePixelRatio || 1;
        const w = Math.round(W * k), h = Math.round(H * k);
        if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; }
        const d = Editor.dims();
        const wb = App.state.config.worldBounds || { left: -4137.4, right: 4860.5 };

        if (!p.follow && p.pin) { centre = p.pin; }
        if (!centre) { centre = { x: d.AW / 2, y: d.AH / 2 }; }

        // metres across -> atlas pixels across -> canvas pixels per atlas pixel
        const atlasAcross = p.zoom * d.AW / (wb.right - wb.left);
        const scale = w / atlasAcross;
        Editor.renderRegion(ctx, centre.x, centre.y, scale, w, h);
        // outside the atlas: GTA's dark radar sea, behind the map
        ctx.save();
        ctx.globalCompositeOperation = 'destination-over';
        ctx.fillStyle = '#0B1016';
        ctx.fillRect(0, 0, w, h);
        ctx.restore();

        // the player: GTA's white arrow with a dark rim, in the middle
        ctx.save();
        ctx.translate(w / 2, h / 2);
        const s = 7 * k;
        ctx.beginPath();
        ctx.moveTo(0, -s * 1.3);
        ctx.lineTo(s, s);
        ctx.lineTo(0, s * 0.45);
        ctx.lineTo(-s, s);
        ctx.closePath();
        ctx.fillStyle = '#FFFFFF';
        ctx.lineWidth = 2 * k;
        ctx.strokeStyle = 'rgba(0,0,0,.7)';
        ctx.stroke();
        ctx.fill();
        ctx.restore();

        const hint = host.querySelector('.rp-hint');
        const w2 = Editor.pixelToWorld(centre.x, centre.y);
        hint.textContent = `${p.zoom} m   ` + (p.follow ? '' : t('radar_pinned', 'Pinned') + '   ') + `${Math.round(w2.x)}, ${Math.round(w2.y)}`;
    }

    function bind() {
        build();
        const btn = document.getElementById('btn-radar');
        if (btn) { btn.addEventListener('click', () => setOn(!prefs().on)); }
        Editor.onEvent('cursor', (pt) => {
            if (!prefs().follow) { return; }
            const d = Editor.dims();
            if (pt && pt.x >= 0 && pt.y >= 0 && pt.x < d.AW && pt.y < d.AH) {
                centre = { x: pt.x, y: pt.y };
                request();
            }
        });
        // anything that changes what the map looks like
        ['layers', 'objectlive', 'restyled', 'postals', 'map', 'history'].forEach(ev => Editor.onEvent(ev, request));
        const p = prefs();
        if (host) { host.hidden = !p.on; }
        sync();
    }

    document.addEventListener('apex:studio-ready', bind);
    window.ApexRadar = { setOn, request };
})();

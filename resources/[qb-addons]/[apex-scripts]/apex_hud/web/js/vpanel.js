// APEX HUD — vehicle control panel (doors, windows, seats, toggles).
(function () {
  window.APX = window.APX || {};
  const icon = (n) => APX.icon(n);
  const L = (k, f) => APX.L(k, f);

  const doorOrder = [
    { id: 'frontLeft', lkey: 'vc_fl' }, { id: 'frontRight', lkey: 'vc_fr' },
    { id: 'rearLeft', lkey: 'vc_rl' }, { id: 'rearRight', lkey: 'vc_rr' },
    { id: 'hood', lkey: 'vc_hood' }, { id: 'trunk', lkey: 'vc_trunk' },
  ];
  const winOrder = [
    { id: 'frontLeft', lkey: 'vc_fl' }, { id: 'frontRight', lkey: 'vc_fr' },
    { id: 'rearLeft', lkey: 'vc_rl' }, { id: 'rearRight', lkey: 'vc_rr' },
  ];

  APX.vpanel = {
    el: null,
    visible: false,
    data: null,

    ensure() {
      if (this.el) return this.el;
      this.el = document.createElement('div');
      this.el.id = 'vpanel';
      this.el.hidden = true;
      document.body.appendChild(this.el);
      return this.el;
    },

    toggle(d) {
      this.ensure();
      this.visible = !!(d && d.visible);
      if (this.visible) {
        this.data = d.vehicleData || {};
        this.build();
        this.el.hidden = false;
        this.restorePos();
        void this.el.offsetWidth;
        this.el.classList.add('open');
      } else {
        this.el.classList.remove('open');
        this.el.hidden = true;
      }
    },

    // panel position: draggable by its header, remembered per player
    restorePos() {
      const k = window.innerHeight / 1080;
      let pos = null;
      try { pos = JSON.parse(localStorage.getItem('apex_hud:vpanel') || 'null'); } catch (e) {}
      const h = this.el.offsetHeight || 400;
      let x = pos && pos.x != null ? pos.x : 24;
      let y = pos && pos.y != null ? pos.y : (1080 - h / k) / 2;
      x = Math.max(0, Math.min(1920 - 260, x));
      y = Math.max(0, Math.min(1080 - 120, y));
      this.el.style.left = (x * k) + 'px';
      this.el.style.top = (y * k) + 'px';
    },
    savePos() {
      const k = window.innerHeight / 1080;
      const r = this.el.getBoundingClientRect();
      try {
        localStorage.setItem('apex_hud:vpanel', JSON.stringify({
          x: Math.round(r.left / k), y: Math.round(r.top / k),
        }));
      } catch (e) {}
    },
    bindDrag(head) {
      head.addEventListener('pointerdown', (e) => {
        if (e.target.closest('.vp-esc')) return;
        e.preventDefault();
        const startX = e.clientX, startY = e.clientY;
        const r = this.el.getBoundingClientRect();
        const move = (ev) => {
          const nl = Math.max(0, Math.min(window.innerWidth - r.width, r.left + (ev.clientX - startX)));
          const nt = Math.max(0, Math.min(window.innerHeight - 80, r.top + (ev.clientY - startY)));
          this.el.style.left = nl + 'px';
          this.el.style.top = nt + 'px';
        };
        const up = () => {
          document.removeEventListener('pointermove', move);
          document.removeEventListener('pointerup', up);
          this.savePos();
        };
        document.addEventListener('pointermove', move);
        document.addEventListener('pointerup', up);
      });
    },

    tile(action, index, iconName, label, state, disabled) {
      return '<button class="vp-tile' + (state ? ' on' : '') + (disabled ? ' dis' : '') + '"' +
        ' data-action="' + action + '"' + (index != null ? ' data-index="' + index + '"' : '') + '>' +
        '<span class="vp-ic">' + icon(iconName) + '</span>' +
        '<span class="vp-lb">' + label + '</span>' +
        '<i class="vp-dot"></i></button>';
    },

    build() {
      const d = this.data || {};
      let html = '<div class="vp-card">' +
        '<div class="vp-head"><span class="vp-grip">' + icon('move') + '</span>' +
        '<span class="vp-eyebrow">' + L('vc_title', 'VEHICLE') + '</span>' +
        '<span class="vp-esc mono">ESC</span></div>';

      // main toggles
      html += '<div class="vp-grid">';
      html += this.tile('engine', null, 'power', L('vc_engine', 'Engine'), d.engineRunning);
      html += this.tile('lock', null, d.locked ? 'lock' : 'unlock', L('vc_lock', 'Locks'), d.locked);
      if (d.hasHeadlights !== false) html += this.tile('headlights', null, 'beamLow', L('vc_headlights', 'Lights'), d.headlights);
      // only offered when a kit is fitted (Lua decides); state = currently lit
      if (d.hasNeon) html += this.tile('neon', null, 'neon', L('vc_neon', 'Neon'), !!d.neonOn);
      if (d.hasCruiseControl) html += this.tile('cruise', null, 'gauge', L('vc_cruise', 'Cruise'), d.cruise);
      if (d.hasIndicators !== false) {
        const ind = d.indicators || {};
        html += this.tile('indicatorLeft', null, 'arrowL', L('vc_left', 'Left'), ind.left);
        html += this.tile('indicatorRight', null, 'arrowR', L('vc_right', 'Right'), ind.right);
        html += this.tile('hazard', null, 'hazard', L('vc_hazard', 'Hazard'), ind.hazard);
      }
      html += '</div>';

      // doors
      const doors = d.doors || {};
      const doorTiles = doorOrder.filter((x) => doors[x.id] && doors[x.id].exists);
      if (doorTiles.length) {
        html += '<div class="vp-eyebrow vp-sec">' + L('vc_doors', 'Doors') + '</div><div class="vp-grid">';
        for (const t of doorTiles) {
          html += this.tile('door', doors[t.id].index, 'door', L(t.lkey, t.id), doors[t.id].open);
        }
        html += '</div>';
      }

      // windows
      const wins = d.windows || {};
      const winTiles = winOrder.filter((x) => wins[x.id] && wins[x.id].exists);
      if (winTiles.length) {
        html += '<div class="vp-eyebrow vp-sec">' + L('vc_windows', 'Windows') + '</div><div class="vp-grid">';
        for (const t of winTiles) {
          html += this.tile('window', wins[t.id].index, 'window', L(t.lkey, t.id), wins[t.id].down);
        }
        html += '</div>';
      }

      // seats
      const seats = d.maxSeats || 0;
      if (seats > 1) {
        html += '<div class="vp-eyebrow vp-sec">' + L('vc_seats', 'Seats') + '</div><div class="vp-grid">';
        for (let i = 0; i < Math.min(seats, 8); i++) {
          const label = i === 0 ? L('vc_driver', 'Driver') : (L('vc_seat', 'Seat') + ' ' + (i + 1));
          html += this.tile('seat', i, 'seat', label, false);
        }
        html += '</div>';
      }

      html += '</div>';
      this.el.innerHTML = html;
      this.bindDrag(this.el.querySelector('.vp-head'));

      this.el.querySelectorAll('.vp-tile').forEach((btn) => {
        btn.addEventListener('click', () => {
          const action = btn.dataset.action;
          const index = btn.dataset.index != null ? parseInt(btn.dataset.index, 10) : undefined;
          APX.playSfx('uiTap');
          APX.nui('vehicleAction', { action, index }).then((res) => {
            if (res && res.success) {
              if (action === 'lock') {
                btn.classList.toggle('on', !!res.state);
                btn.querySelector('.vp-ic').innerHTML = icon(res.state ? 'lock' : 'unlock');
              } else if (res.state !== undefined) {
                btn.classList.toggle('on', !!res.state);
              }
              if (action === 'indicatorLeft' || action === 'indicatorRight' || action === 'hazard') {
                // exclusive group
                this.refreshState();
              }
            }
          });
        });
      });
    },

    refreshState() {
      APX.nui('getVehicleState').then((d) => {
        if (this.visible && d) { this.data = d; this.build(); }
      });
    },
  };

  window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && APX.vpanel.visible) {
      APX.vpanel.toggle({ visible: false });
      APX.nui('closeVehiclePanel');
    }
  });
})();

// VBRP HUD skin driver. Pure additive layer next to vbrp.js: it does not touch
// the NUI <-> Lua contract, it only reads the same window messages.
//  - html.skin-vbrp   : on unless Config.HudStyle = 'classic' (message `hudStyle`,
//                       sent from client/cl_bridge.lua; ?style=classic in a browser)
//  - .full on a vital : value is full, so the pill steps back (CSS)
//  - .vs-up / .vs-down: cash / bank flash green / red when the amount changes
// Only changed values touch the DOM.
(function () {
  window.APX = window.APX || {};
  const root = document.documentElement;
  const FULL_AT = { health: 98, armour: 98, hunger: 95, thirst: 95, stamina: 98, oxygen: 98 };

  function setStyle(s) {
    root.classList.toggle('skin-vbrp', s !== 'classic');
  }
  let q = null;
  try { q = new URLSearchParams(location.search).get('style'); } catch (e) {}
  setStyle(q || 'vbrp');

  const lastFull = {};
  const lastMoney = {};

  function flash(el, cls) {
    el.classList.remove('vs-up', 'vs-down');
    void el.offsetWidth;
    el.classList.add(cls);
  }

  window.addEventListener('message', (ev) => {
    const m = ev.data || {};
    const d = m.data || {};
    if (m.action === 'hudStyle') { setStyle(d.style); return; }

    if (m.action === 'status') {
      const st = APX.widgets && APX.widgets.status;
      if (!st || !st.refs || !st.refs.items) return;
      const vals = { health: d.hp, armour: d.armour, hunger: d.hunger, thirst: d.thirst, stamina: d.stamina, oxygen: d.oxygen };
      for (const id in FULL_AT) {
        const r = st.refs.items[id];
        if (!r || vals[id] == null) continue;
        const full = vals[id] >= FULL_AT[id];
        // the item element is rebuilt on re-render: compare against the node too
        if (lastFull[id] === full && r.el._vsFull === full) continue;
        lastFull[id] = full;
        r.el._vsFull = full;
        r.el.classList.toggle('full', full);
      }
    } else if (m.action === 'identity') {
      const idn = APX.widgets && APX.widgets.identity;
      const refs = idn && idn.refs && idn.refs.vals;
      if (!refs) return;
      ['cash', 'bank'].forEach((k) => {
        if (d[k] == null) return;
        const prev = lastMoney[k];
        lastMoney[k] = d[k];
        if (prev === undefined || prev === d[k]) return;
        const r = refs[k];
        if (r && r.el) flash(r.el, d[k] > prev ? 'vs-up' : 'vs-down');
      });
    }
  });
})();

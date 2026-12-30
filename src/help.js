/* What the mode rules autoCable, technician and detail do. Replaces three of the game's functions and keeps the originals. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state;
  const quietly = (n) => { while (n-- > 0) DC.unmark(); }; // help is part of the player's own action, so one undo takes it all back

  /* ---------- easy: a mounted machine is ready at once, and so is anything that was waiting for it ---------- */
  DC.wireAll = () => {
    let n = 0;
    for (const d of [...S().devices].sort((a, b) => !!DC.kind(b).passes - !!DC.kind(a).passes)) {
      if (!d.rack || !DC.inlets(d).length) continue;
      const r = DC.act.cableUp(d.id); if (r.ok) { n += r.count; for (const c of DC.cablesOf(d.id)) c.tidy = true; }
      if (!d.on && !d.broken && DC.powered(d) && DC.act.power(d.id, true).ok) n++;
    }
    quietly(n); return n;
  };
  const mount = DC.act.mount;
  DC.act.mount = (id, ...rest) => { const r = mount(id, ...rest); if (r.ok && DC.rules.autoCable) DC.wireAll(); return r; };

  /* ---------- realistic: a technician cables a whole machine at once, for a price per cable ---------- */
  DC.act.technician = (id) => {
    const d = DC.device(id), n = d ? DC.wants(d).length : 0, price = DC.rules.money ? DC.rules.technician : 0; if (!n) return { ok: false, why: 'Everything is already connected.' };
    let done = 0, why = '';
    for (const ref of DC.wants(d)) {
      const to = DC.findPort(ref); if (!to) { why = 'No matching port is free.'; continue; } if (price && S().cash < price + 30) { why = 'You are out of money.'; break; }
      const r = DC.act.connect(ref, to); if (!r.ok) { why = r.why; continue; } if (done++) quietly(1); r.cable.tidy = true; S().cash -= price; S().ledger.bought += price;
    }
    if (done) DC.changed('technician'); return done ? { ok: true, count: done, why } : { ok: false, why };
  };

  /* ---------- realistic: what this rack does if one feed goes away ---------- */
  DC.withoutFeed = (rackId, side) => {
    let watts = 0; const dark = [];
    for (const d of DC.inRack(rackId)) { const w = DC.draw(d); if (!w) continue; const left = DC.inlets(d).filter((i) => i.from && DC.live(i.from) && DC.owner(i.from).side !== side); if (left.length) watts += w; else dark.push(d); }
    return { watts, dark, trips: watts > DC.rules.breakerWatts };
  };

  if (typeof document === 'undefined') return;
  DC.on('ready', () => {
    const panel = DC.panelFor;
    DC.panelFor = (id) => {
      const p = panel(id), d = id && DC.device(id); if (!p || !d) return p; const rules = DC.rules;
      if (rules.detail === false && DC.view.name !== 'network' && !d.floor) { // the network's own cards are where you set things, so they stay whole
        p.node = null; p.facts = d.rack ? null : p.facts; }
      const i = p.buttons ? p.buttons.findIndex((b) => b.dataset && b.dataset.act === 'cable') : -1;
      if (i >= 0 && rules.technician) {
        const n = DC.wants(d).length, cost = rules.money ? `, ${DC.euro(n * rules.technician)}` : '';
        p.buttons[i] = DC.button(`Let a technician cable it${cost}`, () => { const r = DC.act.technician(id); DC.say(r.ok && !r.why ? `${r.count} cable${r.count > 1 ? 's' : ''} connected.` : r.why); }, { id: 'technician' });
      }
      return p;
    };
    DC.addPanelPart((id) => {
      if (!DC.rules.detail || !DC.rack(id) || !DC.inRack(id).some((d) => DC.draw(d))) return null;
      return DC.el('dl', {}, ['A', 'B'].flatMap((s) => { const f = DC.withoutFeed(id, s), bad = f.trips || f.dark.length; return [DC.el('dt', {}, `If feed ${s} fails`), DC.el('dd', { class: bad ? 'warn' : 'good' }, f.trips ? 'the other breaker trips' : f.dark.length ? `${f.dark.length} go${f.dark.length === 1 ? 'es' : ''} dark` : 'all stay on')]; }));
    });
  });
})(typeof window !== 'undefined' ? window : globalThis);

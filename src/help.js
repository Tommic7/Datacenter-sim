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

  /* ---------- realistic: a technician runs one cable every half hour, and charges for it ---------- */
  const HALF_HOUR = 0.5; let jobs = [];
  DC.persist('technician', { save: () => jobs, load: (j) => { jobs = Array.isArray(j) ? j : []; } });
  DC.technicianFor = (id) => jobs.some((j) => j.id === id);
  DC.act.technician = (id) => {
    const d = DC.device(id), n = d ? DC.wants(d).length : 0; if (!n) return { ok: false, why: 'Everything is already connected.' };
    if (DC.technicianFor(id)) return { ok: false, why: 'A technician is already working on it.' };
    jobs.push({ id, left: HALF_HOUR }); DC.changed('technician'); return { ok: true, count: n };
  };
  DC.on('tick', ({ hours }) => {
    const j = jobs[0]; if (!j || (j.left -= hours) > 0) return; const d = DC.device(j.id), price = DC.rules.money ? DC.rules.technician : 0; let why = '';
    const stop = () => { jobs.shift(); DC.changed('technician'); if (why) DC.emit('technician', { device: d, why }); };
    if (!d || !d.rack) return stop();
    for (const ref of DC.wants(d)) {
      const to = DC.findPort(ref); if (!to) { why = 'no matching port is free'; continue; }
      if (S().cash < price + 30 && DC.rules.money) { why = 'you are out of money'; break; }
      const r = DC.act.connect(ref, to); quietly(r.ok ? 1 : 0); if (!r.ok) { why = r.why; continue; }
      r.cable.tidy = true; S().cash -= price; S().ledger.bought += price; j.left = HALF_HOUR; if (!DC.wants(d).length) { why = ''; stop(); DC.emit('technician', { device: d }); } return;
    }
    stop();
  });

  /* ---------- realistic: what this rack does if one feed goes away ---------- */
  DC.withoutFeed = (rackId, side) => {
    let watts = 0; const dark = [];
    for (const d of DC.inRack(rackId)) { const w = DC.draw(d); if (!w) continue; const left = DC.inlets(d).filter((i) => i.from && DC.live(i.from) && DC.owner(i.from).side !== side); if (left.length) watts += w; else dark.push(d); }
    return { watts, dark, trips: watts > DC.rules.breakerWatts };
  };

  if (typeof document === 'undefined') return;
  DC.on('ready', () => {
    DC.on('technician', ({ device, why }) => { if (device) DC.say(why ? `The technician stopped at ${device.name}: ${why}.` : `${device.name} is cabled.`); });
    const panel = DC.panelFor;
    DC.panelFor = (id) => {
      const p = panel(id), d = id && DC.device(id); if (!p || !d) return p; const rules = DC.rules;
      if (rules.detail === false && DC.view.name !== 'network' && !d.floor) { // the network's own cards are where you set things, so they stay whole
        p.node = null; p.facts = d.rack ? null : p.facts; }
      const i = p.buttons ? p.buttons.findIndex((b) => b.dataset && b.dataset.act === 'cable') : -1;
      if (i >= 0 && rules.technician) {
        const n = DC.wants(d).length, busy = DC.technicianFor(id), cost = rules.money ? `, ${DC.euro(n * rules.technician)}` : '';
        p.buttons[i] = DC.button(busy ? 'Technician at work' : `Send a technician${cost}`, () => { const r = DC.act.technician(id); DC.say(r.ok ? (S().speed ? 'A technician is on it, half an hour per cable.' : 'A technician will start when the clock runs.') : r.why); }, { id: 'technician', disabled: busy });
      }
      return p;
    };
    DC.addPanelPart((id) => {
      if (!DC.rules.detail || !DC.rack(id) || !DC.inRack(id).some((d) => DC.draw(d))) return null;
      return DC.el('dl', {}, ['A', 'B'].flatMap((s) => { const f = DC.withoutFeed(id, s), bad = f.trips || f.dark.length; return [DC.el('dt', {}, `If feed ${s} fails`), DC.el('dd', { class: bad ? 'warn' : 'good' }, f.trips ? 'the other breaker trips' : f.dark.length ? `${f.dark.length} go${f.dark.length === 1 ? 'es' : ''} dark` : 'all stay on')]; }));
    });
  });
})(typeof window !== 'undefined' ? window : globalThis);

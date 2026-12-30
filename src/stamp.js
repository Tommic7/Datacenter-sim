/* Rack templates: keep a finished rack as a pattern and build it again, machines, cords, colours and all.
     DC.act.saveTemplate(rackId, name)  dropTemplate(id)  stampRack(id, x, y, facing)      DC.templates() -> [{ id, name, units, devices, cables, paint }]
     DC.stampCost(template) -> euro      DC.stampLock(template) -> why it can't be built yet, or ''
   Cables that leave the rack are not part of it: a copy needs its own way out. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state, no = (why) => ({ ok: false, why }), text = (v, n) => String(v || '').replace(/\s+/g, ' ').trim().slice(0, n);
  let list = [];
  const known = (k) => (Object.hasOwn(DC.catalog, k) ? DC.catalog[k] : DC.madeKind ? DC.madeKind(k) : null);
  /* a template can come from a save, so check that it still makes sense */
  function vet(t) {
    if (!t || !DC.RACK.units.includes(t.units) || !Array.isArray(t.devices) || !Array.isArray(t.cables)) return null; const taken = [], devices = [];
    for (const d of t.devices) { const k = known(d.kind); if (!k || k.fixed || !Number.isInteger(d.slot) || d.slot < 0 || d.slot + k.u > t.units) return null; for (let i = 0; i < k.u; i++) { if (taken[d.slot + i]) return null; taken[d.slot + i] = 1; } devices.push({ kind: d.kind, slot: d.slot, name: text(d.name, 28), on: !!d.on, ...DC.look.clean(d) }); }
    const type = (r) => { const [i, p] = String(r).split(':'), k = i === 'A' || i === 'B' ? DC.catalog.strip : devices[+i] && DC.catalog[devices[+i].kind], q = k && k.ports.find((x) => x.id === p); return q ? q.type : null; }, used = new Set(), cables = [];
    for (const c of t.cables) { if (!DC.cableFor(type(c.a), type(c.b)) || used.has(c.a) || used.has(c.b)) return null; used.add(c.a); used.add(c.b); cables.push({ a: String(c.a), b: String(c.b), ...(c.tidy ? { tidy: true } : {}), ...DC.look.clean(c) }); }
    return { id: String(t.id), name: text(t.name, 28) || 'Rack', units: t.units, devices, cables, ...DC.look.clean(t) };
  }
  DC.persist('templates', { save: () => list, load(d) { list = (Array.isArray(d) ? d : []).map(vet).filter(Boolean); } });
  DC.templates = () => list;
  DC.act.saveTemplate = (rackId, name) => {
    const r = DC.rack(rackId), n = text(name, 28); if (!r) return no('That rack is gone.'); if (!n) return no('Give the template a name first.');
    const all = DC.inRack(rackId).filter((d) => !DC.kind(d).fixed).sort((a, b) => a.slot - b.slot); if (!all.length) return no('This rack is still empty.'); if (list.some((t) => t.name.toLowerCase() === n.toLowerCase())) return no('You already have a template with that name.');
    const at = new Map(all.map((d, i) => [d.id, String(i)])); for (const s of ['A', 'B']) { const q = DC.strip(rackId, s); if (q) at.set(q.id, s); }
    const end = (ref) => { const [d, p] = ref.split(':'); return at.has(d) ? `${at.get(d)}:${p}` : null; };
    const cables = S().cables.map((c) => ({ ...DC.look.clean(c), tidy: !!c.tidy, a: end(c.a), b: end(c.b) })).filter((c) => c.a && c.b);
    DC.mark(); const t = vet({ id: DC.id('t'), name: n, units: r.units, paint: r.paint, devices: all.map((d) => ({ ...DC.look.clean(d), kind: d.kind, slot: d.slot, on: d.on, name: d.name })), cables }); list = [...list, t]; DC.changed('design'); return { ok: true, template: t };
  };
  DC.act.dropTemplate = (id) => { if (!list.some((t) => t.id === id)) return no('That template is already gone.'); DC.mark(); list = list.filter((t) => t.id !== id); DC.changed('design'); return { ok: true }; };
  const rackPrice = (u) => DC.RACK.price * (u > 24 ? 1.6 : 1);
  DC.stampCost = (t) => Math.round(rackPrice(t.units) + t.devices.reduce((n, d) => n + known(d.kind).price, 0) + t.cables.reduce((n, c) => { const type = (r) => { const [i, p] = r.split(':'); return (i === 'A' || i === 'B' ? DC.catalog.strip : known(t.devices[+i].kind)).ports.find((x) => x.id === p).type; }; return n + DC.CABLE[DC.cableFor(type(c.a), type(c.b))].price; }, 0));
  DC.stampLock = (t) => { for (const d of t.devices) { const k = known(d.kind); if (DC.unlocked && !DC.unlocked('kind:' + d.kind)) return DC.lockReason('kind:' + d.kind) || `You can’t buy the ${k.name} yet.`; const shut = k.spec && root.BUILD ? root.BUILD.locked(k.spec) : []; if (shut.length) return DC.lockReason(shut[0]) || 'It holds a part you can’t buy yet.'; } return ''; };
  /* "Web 1" in the original becomes "Web 2", or whatever number is free */
  const nextName = (name) => { const m = /^(.*?)(?: (\d+))?$/.exec(name), base = m[1], all = new Set(S().devices.map((d) => d.name)); if (!all.has(name)) return name; let n = 2; while (all.has(`${base} ${n}`)) n++; return `${base} ${n}`; };
  DC.act.stampRack = (id, x, y, facing) => {
    const t = list.find((q) => q.id === id); if (!t) return no('That template is gone.'); const shut = DC.stampLock(t); if (shut) return no(shut); if (!DC.floorFree(x, y)) return no('A rack does not fit there.');
    const cost = DC.stampCost(t); if (DC.rules.money && S().cash < cost) return no(`That costs ${DC.euro(cost)}, and you have ${DC.euro(S().cash)}.`);
    DC.mark(); if (DC.rules.money) { S().cash -= cost; S().ledger.bought += cost; DC.emit('spent', { price: cost, what: t.name }); }
    const r = DC.place.rack(x, y, facing, t.units); if (t.paint) r.paint = t.paint;
    const made = t.devices.map((d) => { const { kind, slot, name, on, ...looks } = d; return DC.place.device(kind, { rack: r.id, slot, name: nextName(name), on, ...looks }); });
    const ref = (e) => { const [i, p] = e.split(':'); return `${i === 'A' || i === 'B' ? DC.strip(r.id, i).id : made[+i].id}:${p}`; };
    for (const c of t.cables) { const { a, b, ...looks } = c, p = ref(a), q = ref(b); S().cables.push({ id: DC.id('c'), type: DC.cableFor(DC.port(p).type, DC.port(q).type), a: p, b: q, ...looks }); }
    DC.changed('rack'); return { ok: true, rack: r, cost };
  };
  if (typeof module !== 'undefined') module.exports = { vet };
})(typeof window !== 'undefined' ? window : globalThis);

/* The player's actions, and the questions the rest of the game asks about the state.
   Every action returns { ok: true, ... } or { ok: false, why: 'plain sentence' }. */
(function (root) {
  'use strict';
  const DC = root.DC, no = (why) => ({ ok: false, why }), yes = (more) => ({ ok: true, ...more });
  const S = () => DC.state;

  /* ---------- lookups ---------- */
  DC.rack = (id) => S().racks.find((r) => r.id === id);
  DC.device = (id) => S().devices.find((d) => d.id === id);
  DC.cable = (id) => S().cables.find((c) => c.id === id);
  DC.kind = (d) => DC.catalog[d.kind];
  DC.port = (ref) => { const [dev, id] = ref.split(':'), d = DC.device(dev); return d ? DC.kind(d).ports.find((p) => p.id === id) : null; };
  DC.owner = (ref) => DC.device(ref.split(':')[0]);
  DC.cableAt = (ref) => S().cables.find((c) => c.a === ref || c.b === ref);
  DC.other = (c, ref) => (c.a === ref ? c.b : c.a);
  DC.cablesOf = (devId) => S().cables.filter((c) => c.a.startsWith(devId + ':') || c.b.startsWith(devId + ':'));
  DC.inRack = (rackId) => S().devices.filter((d) => d.rack === rackId && !DC.kind(d).vertical);
  DC.loose = () => S().devices.filter((d) => !d.rack && !d.floor);
  DC.strip = (rackId, side) => S().devices.find((d) => d.rack === rackId && d.kind === 'strip' && d.side === side);
  DC.unlit = (c) => (c && c.type === 'fibre' && c.dirt >= 0.5 ? `Hardly any light gets through the fibre between ${(DC.owner(c.a) || {}).name} and ${(DC.owner(c.b) || {}).name}.` : ''); // dirt 0 to 1 on a fibre's ends; what is wrong, or ''
  DC.portName = (ref) => { const d = DC.owner(ref), p = DC.port(ref); return d && p ? `${d.name}, ${p.label}` : 'nothing'; };

  /* ---------- space in a rack; slot 0 is the top ---------- */
  DC.fits = (rackId, slot, u, ignore) => {
    const r = DC.rack(rackId); if (!r || slot < 0 || slot + u > r.units) return false;
    return DC.inRack(rackId).every((d) => d.id === ignore || d.slot + DC.kind(d).u <= slot || d.slot >= slot + u);
  };
  DC.freeSlot = (rackId, u) => { const r = DC.rack(rackId); if (r) for (let s = 0; s + u <= r.units; s++) if (DC.fits(rackId, s, u)) return s; return -1; };

  /* ---------- placing things, with no cost check, for modes, sandbox and tests ---------- */
  const LETTER = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  DC.place = {
    device(kind, where = {}) {
      const k = DC.catalog[kind], n = S().devices.filter((d) => d.kind === kind).length + 1;
      const d = { id: DC.id('d'), kind, name: where.name || `${k.name} ${n}`, rack: null, slot: 0, on: false, ...where };
      S().devices.push(d); DC.changed('device'); return d;
    },
    rack(x, y, facing = 'down', units = 24) {
      const r = { id: DC.id('r'), name: 'Rack ' + LETTER[S().racks.length % LETTER.length], x, y, facing, units };
      S().racks.push(r);
      for (const side of ['A', 'B']) DC.place.device('strip', { rack: r.id, side, name: `${r.name} strip ${side}`, on: true });
      DC.changed('rack'); return r;
    },
    remove(id) {
      const d = DC.device(id);
      if (d) { S().cables = S().cables.filter((c) => !DC.cablesOf(id).includes(c)); S().devices = S().devices.filter((x) => x !== d); }
      else { for (const x of S().devices.filter((q) => q.rack === id)) DC.place.remove(x.id); S().racks = S().racks.filter((r) => r.id !== id); }
      DC.changed('remove');
    },
  };

  /* ---------- floor: racks stand on whole or half tiles, in metres from the top-left corner ---------- */
  DC.rackBox = (r) => ({ x: r.x, y: r.y, w: DC.RACK.w, h: DC.RACK.d });
  const blocked = []; // other files can reserve floor, for example for a cooling unit
  DC.reserveFloor = (box) => { blocked.push(box); return box; };
  DC.reserved = () => blocked;
  DC.floorFree = (x, y, ignore) => {
    const R = DC.ROOM, b = { x, y, w: DC.RACK.w, h: DC.RACK.d };
    if (x < -1e-6 || y < -1e-6 || x + b.w > R.w + 1e-6 || y + b.h > R.h + 1e-6) return false;
    const hit = (o) => b.x < o.x + o.w - 0.01 && b.x + b.w > o.x + 0.01 && b.y < o.y + o.h - 0.01 && b.y + b.h > o.y + 0.01;
    return !blocked.some(hit) && !S().racks.some((r) => r.id !== ignore && hit(DC.rackBox(r)));
  };

  /* ---------- power: which outlets are live. The plant file may replace DC.live and DC.loads ---------- */
  DC.live = (ref) => { const d = DC.owner(ref); return !!d && d.kind === 'strip' && S().feeds[d.side].up && !d.tripped; };
  DC.inlets = (d) => DC.kind(d).ports.filter((p) => p.type === 'c14').map((p) => { const ref = `${d.id}:${p.id}`, c = DC.cableAt(ref); return { ref, from: c ? DC.other(c, ref) : null }; });
  DC.powered = (d) => { const inl = DC.inlets(d); return !inl.length || inl.some((i) => i.from && DC.live(i.from)); };
  DC.running = (d) => !!d.rack && d.on && !d.broken && DC.powered(d);
  DC.busy = () => 0.55; // share of full load a running machine works at; may be replaced
  DC.draw = (d) => { const k = DC.kind(d); return DC.running(d) ? k.idle + (k.max - k.idle) * DC.busy(d) : 0; };
  DC.loads = () => { // watts per strip
    const out = {};
    for (const d of S().devices) { const w = DC.draw(d); if (!w) continue; const src = DC.inlets(d).filter((i) => i.from && DC.live(i.from)); for (const i of src) { const id = i.from.split(':')[0]; out[id] = (out[id] || 0) + w / src.length; } }
    return out;
  };
  DC.totalWatts = () => S().devices.reduce((n, d) => n + DC.draw(d), 0);
  DC.redundant = (d) => new Set(DC.inlets(d).filter((i) => i.from && DC.live(i.from)).map((i) => DC.owner(i.from).side)).size > 1;

  /* ---------- network: what can reach the carrier. The network file may replace DC.online ---------- */
  let seen = null, seenAt = -1;
  const reach = () => {
    if (seenAt === DC.revision && seen) return seen;
    seen = new Set(); seenAt = DC.revision;
    const todo = S().devices.filter((d) => DC.kind(d).source === 'network' && d.rack);
    todo.forEach((d) => seen.add(d.id));
    while (todo.length) {
      const d = todo.pop(), k = DC.kind(d);
      if (k.source !== 'network' && !(k.passes === 'network' && DC.running(d))) continue;
      for (const c of DC.cablesOf(d.id)) if (c.type !== 'power') { const o = DC.owner(c.a.startsWith(d.id + ':') ? c.b : c.a); if (o && !seen.has(o.id)) { seen.add(o.id); todo.push(o); } }
    }
    return seen;
  };
  DC.online = (d) => DC.running(d) && reach().has(d.id);
  DC.forgetReach = () => { seen = null; };

  /* ---------- what a machine needs next, as one short sentence ---------- */
  DC.needs = (d) => {
    const k = DC.kind(d); if (!d.rack) return 'Put it in a rack';
    const inl = DC.inlets(d); if (!inl.length) return '';
    if (d.broken) return 'Needs a repair';
    if (!inl.some((i) => i.from)) return 'Needs a power cord';
    if (!DC.powered(d)) return 'Its power strip is off';
    if (!d.on) return 'Ready to switch on';
    if (!DC.online(d)) return k.passes === 'network' ? 'Needs a fibre to the carrier panel' : 'Needs a network cable to a switch that is online';
    if (inl.length > 1 && !DC.redundant(d)) return 'Works, but one feed failing would stop it';
    return '';
  };

  /* ---------- player actions ---------- */
  const pay = (price, what) => {
    if (!DC.rules.money || !price) return true;
    if (S().cash < price) return false;
    S().cash -= price; S().ledger.bought += price; DC.emit('spent', { price, what }); return true;
  };
  const poor = (price) => no(`That costs ${DC.euro(price)}, and you have ${DC.euro(S().cash)}.`);
  const act = DC.act = {
    order(kind) {
      const k = DC.catalog[kind]; if (!k || !k.shop) return no('That is not for sale.');
      if (DC.rules.money && S().cash < k.price) return poor(k.price);
      DC.mark(); pay(k.price, k.name); S().orders.push({ id: DC.id('o'), kind, hours: DC.rules.delivery }); DC.changed('order');
      if (!DC.rules.delivery) deliver(0); return yes();
    },
    buyRack(x, y, facing, units = 24) {
      if (!DC.floorFree(x, y)) return no('A rack does not fit there.');
      const price = DC.RACK.price * (units > 24 ? 1.6 : 1); if (DC.rules.money && S().cash < price) return poor(price);
      DC.mark(); pay(price, 'Rack'); return yes({ rack: DC.place.rack(x, y, facing, units) });
    },
    moveRack(id, x, y, facing) {
      const r = DC.rack(id); if (!DC.floorFree(x, y, id)) return no('A rack does not fit there.');
      if (S().devices.some((d) => d.rack === id && DC.kind(d).max && DC.running(d))) return no('Switch off everything in the rack before you roll it.');
      DC.mark(); Object.assign(r, { x, y, facing }); DC.changed('rack'); return yes();
    },
    mount(id, rackId, slot) {
      const d = DC.device(id), u = DC.kind(d).u;
      if (slot == null) slot = DC.freeSlot(rackId, u);
      if (slot < 0) return no('This rack has no free space that is tall enough.');
      if (!DC.fits(rackId, slot, u, id)) return no('Something is already there.');
      if (d.rack === rackId && d.slot === slot) return yes();
      if (d.rack && DC.cablesOf(id).length) return no('Unplug its cables first.');
      DC.mark(); d.rack = rackId; d.slot = slot; delete d.at; DC.changed('mount'); return yes({ slot });
    },
    unmount(id, at) {
      const d = DC.device(id); if (DC.kind(d).fixed) return no('This belongs to the room and stays where it is.');
      if (!d.rack) { d.at = at; return yes(); }
      if (DC.cablesOf(id).length) return no('Unplug its cables first.');
      DC.mark(); d.rack = null; d.on = false; if (at) d.at = at; DC.changed('mount'); return yes();
    },
    sell(id) {
      const d = DC.device(id), k = DC.kind(d); if (k.fixed) return no('This belongs to the room and stays where it is.');
      if (d.rack) return no('Take it out of the rack first.');
      DC.mark(); if (DC.rules.money) S().cash += k.price * 0.5; DC.place.remove(id); return yes();
    },
    connect(a, b) {
      const p = DC.port(a), q = DC.port(b); if (!p || !q || a === b) return no('Pick two ports.');
      const type = DC.cableFor(p.type, q.type); if (!type) return no(`A ${DC.PORT[p.type].name} and a ${DC.PORT[q.type].name} do not fit the same cable.`);
      if (a.split(':')[0] === b.split(':')[0]) return no('That would connect the machine to itself.');
      if (DC.cableAt(a) || DC.cableAt(b)) return no('That port is already in use.');
      const price = DC.CABLE[type].price; if (DC.rules.money && S().cash < price) return poor(price);
      DC.mark(); pay(price, DC.CABLE[type].name); const c = { id: DC.id('c'), type, a, b }; S().cables.push(c); DC.changed('cable'); DC.emit('connected', c); return yes({ cable: c });
    },
    unplug(id) { const c = DC.cable(id); if (!c) return no('That cable is already gone.'); DC.mark(); S().cables = S().cables.filter((x) => x !== c); DC.changed('cable'); DC.emit('unplugged', c); return yes(); },
    clean(id) { const c = DC.cable(id); if (!c || c.type !== 'fibre') return no('Only fibre ends need cleaning.'); if (!c.dirt) return no('Both ends are spotless.'); DC.mark(); delete c.dirt; DC.changed('cable'); return yes(); },
    tidy(rackId, on = true) { DC.mark(); for (const c of S().cables) { const o = DC.owner(c.a), q = DC.owner(c.b); if (o.rack === rackId || q.rack === rackId) c.tidy = on; } DC.changed('cable'); return yes(); },
    power(id, on) {
      const d = DC.device(id); if (on && !DC.powered(d)) return no(DC.inlets(d).some((i) => i.from) ? 'Its power strip is off.' : 'It has no power cord yet.');
      DC.mark(); d.on = on; DC.changed('power'); return yes();
    },
    reset(id) { const d = DC.device(id); DC.mark(); d.tripped = false; DC.changed('power'); return yes(); },
    vent(x, y) { DC.mark(); const k = `${x},${y}`; if (S().vents[k]) delete S().vents[k]; else S().vents[k] = 1; DC.changed('floor'); return yes({ open: !!S().vents[k] }); },
    accept(id) { const o = S().offers.find((x) => x.id === id); if (!o) return no('That offer has gone.'); DC.mark(); S().offers = S().offers.filter((x) => x !== o); S().contracts.push({ ...o, down: 0, since: S().hours }); DC.changed('contract'); return yes(); },
    decline(id) { DC.mark(); S().offers = S().offers.filter((x) => x.id !== id); DC.changed('contract'); return yes(); },
  };

  /* ---------- find the port a careful technician would pick ---------- */
  DC.findPort = (ref) => {
    const d = DC.owner(ref), p = DC.port(ref); if (!d || !d.rack) return null;
    const free = (x) => DC.kind(x).ports.map((q) => `${x.id}:${q.id}`).filter((r) => !DC.cableAt(r) && DC.cableFor(p.type, DC.port(r).type));
    const dist = (x) => (x.rack === d.rack ? Math.abs((x.slot || 0) - d.slot) : 1000);
    const all = S().devices.filter((x) => x.rack && x.id !== d.id).sort((m, n) => dist(m) - dist(n));
    if (p.type === 'c14') {
      const used = DC.inlets(d).filter((i) => i.from).map((i) => DC.owner(i.from).side), want = used.includes('A') ? 'B' : used.includes('B') ? 'A' : p.id === 'psu2' ? 'B' : 'A';
      const st = all.filter((x) => x.kind === 'strip' && x.rack === d.rack).sort((m) => (m.side === want ? -1 : 1));
      const near = (x) => free(x).sort((m, n) => Math.abs(DC.port(m).y + 60 - d.slot * DC.U) - Math.abs(DC.port(n).y + 60 - d.slot * DC.U));
      for (const x of st) { const f = near(x); if (f.length) return f[0]; } return null;
    }
    const good = p.type === 'c13' ? all.filter((x) => DC.inlets(x).length) : DC.kind(d).passes === 'network' && p.type === 'rj45' ? all.filter((x) => !DC.kind(x).passes) : [...all.filter((x) => DC.kind(x).source), ...all.filter((x) => DC.kind(x).passes)];
    for (const x of good) { if (DC.cablesOf(d.id).some((c) => DC.owner(c.a) === x || DC.owner(c.b) === x) && p.type !== 'rj45') continue; const f = free(x); if (f.length) return f[0]; }
    return null;
  };
  /* everything one machine needs: both power cords and one network cable */
  DC.wants = (d) => {
    const out = DC.inlets(d).filter((i) => !i.from).map((i) => i.ref), k = DC.kind(d), net = k.ports.filter((p) => (k.passes ? p.type === 'sfp' : p.id.startsWith('eth')));
    if (net.length && !net.some((p) => DC.cableAt(`${d.id}:${p.id}`))) out.push(`${d.id}:${net[0].id}`);
    return out;
  };
  act.cableUp = (id) => {
    const d = DC.device(id); let n = 0, why = 'Everything is already connected.';
    for (const ref of DC.wants(d)) { const to = DC.findPort(ref); if (!to) { why = DC.port(ref).type === 'c14' ? 'No power outlet is free in this rack.' : DC.port(ref).type === 'sfp' ? 'No carrier line is free.' : 'Add a switch first, there is no free network port.'; continue; } const r = act.connect(ref, to); if (r.ok) n++; else why = r.why; }
    return n ? yes({ count: n }) : no(why);
  };

  /* ---------- deliveries, customers and money ---------- */
  function deliver(hours) {
    const here = S().orders.filter((o) => (o.hours -= hours) <= 0); if (!here.length) return;
    S().orders = S().orders.filter((o) => o.hours > 0);
    for (const o of here) { const d = DC.place.device(o.kind); DC.emit('delivered', d); }
  }
  const WHO = [['A bakery’s web shop', 4, 0, 0], ['The village school', 6, 0, 0], ['A podcast archive', 0, 80, 0], ['A dentist’s booking system', 4, 20, 1], ['A wedding photographer', 0, 60, 0], ['A bus timetable app', 8, 0, 1], ['A small game studio', 16, 40, 0], ['The town library', 4, 100, 0], ['A weather station network', 8, 60, 1], ['A ticket seller', 24, 0, 1], ['A regional hospital', 24, 160, 1], ['A film editor', 8, 240, 0]];
  const offer = (n) => {
    const [who, compute, storage, both] = WHO[n % WHO.length];
    return { id: DC.id('k'), who, compute, storage, both: !!both, pays: Math.round((compute * 105 + storage * 5.5) * (both ? 1.35 : 1) / 10) * 10, left: 240 };
  };
  DC.capacity = () => {
    const have = { compute: 0, storage: 0, bothCompute: 0, bothStorage: 0 };
    for (const d of S().devices) { const g = DC.kind(d).gives; if (!(g.compute || g.storage) || !DC.online(d)) continue; have.compute += g.compute || 0; have.storage += g.storage || 0; if (DC.redundant(d)) { have.bothCompute += g.compute || 0; have.bothStorage += g.storage || 0; } }
    return have;
  };
  DC.serve = () => { // customers who need two feeds go first, then the longest-standing
    const h = DC.capacity(), out = {};
    for (const c of [...S().contracts].sort((a, b) => b.both - a.both)) {
      const ok = c.compute <= (c.both ? h.bothCompute : h.compute) && c.storage <= (c.both ? h.bothStorage : h.storage); out[c.id] = ok;
      if (ok) { h.compute -= c.compute; h.storage -= c.storage; h.bothCompute = Math.min(h.bothCompute - (c.both ? c.compute : 0), h.compute); h.bothStorage = Math.min(h.bothStorage - (c.both ? c.storage : 0), h.storage); }
    }
    return out;
  };
  const MONTH = DC.MONTH = 720;
  DC.monthly = () => { const ok = DC.serve(), pay = S().contracts.reduce((n, c) => n + (ok[c.id] ? c.pays * DC.rules.income : 0), 0); return { income: pay, energy: DC.totalWatts() / 1000 * MONTH * DC.rules.energyPrice }; };

  DC.on('tick', ({ hours }) => {
    const s = S(); s.hours += hours; deliver(hours);
    if (DC.rules.instantTrip) for (const [id, w] of Object.entries(DC.loads())) if (w > DC.rules.breakerWatts) { DC.device(id).tripped = true; DC.changed('power'); DC.emit('tripped', DC.device(id)); }
    if (DC.rules.money) { const m = DC.monthly(), i = m.income * hours / MONTH, e = m.energy * hours / MONTH; s.cash += i - e; s.ledger.income += i; s.ledger.energy += e; }
    if (!DC.rules.customers) return;
    const ok = DC.serve();
    for (const c of [...s.contracts]) {
      if (ok[c.id]) { c.served = true; c.down = 0; } else if (c.served) { c.down += hours; if (c.down > DC.rules.graceHours) { s.contracts = s.contracts.filter((x) => x !== c); DC.changed('contract'); DC.emit('left', c); } }
    }
    const before = s.offers.length; s.offers = s.offers.filter((o) => (o.left -= hours) > 0); if (before !== s.offers.length) DC.changed('contract');
    if ((s.offerIn -= hours) <= 0 && s.offers.length < 3) { s.offerIn = DC.rules.offerEvery; const busy = new Set([...s.offers, ...s.contracts].map((o) => o.who)); s.offerN = s.offerN || 0; for (let i = 0; i < WHO.length; i++) { const o = offer(s.offerN++); if (!busy.has(o.who)) { s.offers.push(o); DC.changed('contract'); DC.emit('offer', o); break; } } }
  });

  /* ---------- the first morning ---------- */
  DC.seed = () => {
    const r = DC.place.rack(3, 2.1, 'down', 24);
    DC.place.device('carrier', { rack: r.id, slot: 0, name: 'Carrier panel', on: true });
    DC.place.device('switch', { name: 'Switch 1' }); DC.place.device('compute', { name: 'Compute server 1' });
    S().vents = { '5,6': 1, '6,6': 1 };
    if (DC.rules.customers) S().offers.push(offer(0)), S().offerN = 1, S().offerIn = DC.rules.offerEvery;
  };
})(typeof window !== 'undefined' ? window : globalThis);

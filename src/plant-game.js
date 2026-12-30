/* Connects PLANT (power, air, wear) to the game: describes the room to it, runs it on the clock, keeps it in the save,
   and answers the game's questions about power from it. No drawing, so Node can test it. */
(function (root) {
  'use strict';
  const DC = root.DC, PLANT = root.PLANT, S = () => DC.state, base = { powered: DC.powered, running: DC.running, needs: DC.needs, online: DC.online, undo: DC.undo };
  const COOLERS = [{ id: 'c1', x: 0, y: 0.3 }, { id: 'c2', x: 6.5, y: 0.3 }], SIZE = { w: 0.7, h: 1.4 }; // on the floor, in metres
  const PARTS = { compute: { disk: 8, fan: 6, dimm: 8, psu: 2, raid: 'raid5' }, storage: { disk: 12, fan: 4, dimm: 4, psu: 2, raid: 'raid6' }, gpu: { disk: 2, fan: 6, dimm: 8, psu: 2, raid: 'raid1' }, switch: { disk: 0, fan: 2, dimm: 0, psu: 1 } };
  const PRICE = { disk: 180, fan: 35, psu: 210, dimm: 140 };
  const PLANT_PRICE = { generator: 6500, battery: [0, 0, 1800, 4200] }; // GUESS: a generator, and batteries of size 2 and 3 for one feed. A sold generator brings back half

  DC.addKind('gpu', {
    name: 'GPU server', about: 'Four graphics processors for heavy maths. Fast and well paid, but it draws as much power as four normal servers.',
    u: 2, price: 11800, idle: 260, max: 1450, kg: 34, gives: { compute: 40 }, drives: 2,
    ports: [
      { id: 'psu1', type: 'c14', x: 34, y: 56, label: 'power supply 1' }, { id: 'psu2', type: 'c14', x: 112, y: 56, label: 'power supply 2' },
      { id: 'mgmt', type: 'rj45', x: 186, y: 69, label: 'management port' }, { id: 'eth1', type: 'rj45', x: 232, y: 69, label: 'network port 1' }, { id: 'eth2', type: 'rj45', x: 250, y: 69, label: 'network port 2' },
    ],
  });

  let st = PLANT.create(1), undoing = false, last = '';
  const G = DC.plant = { get st() { return st; }, room, alerts, act, cost, plantPrice: PLANT_PRICE, coolers: COOLERS, size: SIZE, price: PRICE, parts: (d) => PARTS[d.kind] || DC.kind(d).parts || { disk: DC.kind(d).drives || 0, fan: 2, dimm: 0, psu: DC.inlets(d).length } };

  // ---------- what the room looks like to the plant
  const front = (r) => (r.facing === 'down' ? { x: r.x, y: r.y + DC.RACK.d, w: DC.RACK.w, h: 0.9 } : { x: r.x, y: r.y - 0.9, w: DC.RACK.w, h: 0.9 });
  const overlap = (a, b) => Math.max(0, Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x)) * Math.max(0, Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y));
  function room() {
    const T = DC.ROOM.tile, racks = S().racks, share = racks.map(() => 0);
    for (const k in S().vents) { // a vent feeds the racks whose front it lies in, split by how much of it they cover
      const [x, y] = k.split(',').map(Number), t = { x: x * T, y: y * T, w: T, h: T }, hit = racks.map((r) => overlap(front(r), t)), sum = hit.reduce((a, b) => a + b, 0); if (sum > 0.02) hit.forEach((h, i) => { share[i] += h / sum; });
    }
    return {
      setpoint: DC.rules.setpoint || 22, coolers: COOLERS.map((c) => ({ id: c.id, x: c.x + SIZE.w / 2, y: c.y + SIZE.h / 2 })),
      racks: racks.map((r, i) => {
        const up = r.facing === 'up', all = DC.inRack(r.id), used = all.reduce((n, d) => n + DC.kind(d).u, 0), f = front(r);
        const breath = racks.reduce((n, o) => { if (o === r) return n; const b = { x: o.x, w: DC.RACK.w, y: o.facing === 'down' ? o.y - 0.6 : o.y + DC.RACK.d, h: 0.6 }; return n + overlap(f, b) / (DC.RACK.w * 0.6) * 0.2; }, 0); // the back of another rack blows into this front
        const lit = all.filter((d) => DC.kind(d).max && d.on), gapsBelow = lit.length ? r.units - used : 0;
        return { id: r.id, name: r.name, x: r.x + DC.RACK.w / 2, y: r.y + (up ? 0 : DC.RACK.d), units: r.units, openU: Math.max(0, gapsBelow * 0.5), groups: 1, amps: DC.rules.breakerWatts / PLANT.VOLTS, tiles: Math.round(share[i] * 1e6) / 1e6, breath: Math.min(0.4, breath), // half: brushes and side panels stop some of it
          gear: all.filter((d) => DC.inlets(d).length).map((d) => ({ id: d.id, name: d.name, first: { switch: 0, storage: 1 }[d.kind] ?? 2, u: r.units - d.slot, h: DC.kind(d).u, watts: DC.kind(d).idle + (DC.kind(d).max - DC.kind(d).idle) * DC.busy(d), raid: G.parts(d).raid, parts: G.parts(d), cords: DC.inlets(d).map((i) => { const o = i.from && DC.owner(i.from); return o && o.kind === 'strip' ? { side: o.side, group: 0 } : null; }) })) };
      }),
    };
  }

  // ---------- the clock, the save and undo
  const calm = () => { if (DC.rules.instantTrip) DC.rules.instantTrip = false; }; calm(); DC.on('rules', calm);
  DC.on('tick', ({ seconds }) => {
    const rm = room(); for (const d of S().devices) { const u = st.units[d.id]; if (u) u.on = d.on; }
    const events = PLANT.step(st, rm, seconds, DC.rules); mirror(); for (const e of events) DC.emit('plant', e); // { type, target, kind, slot }
    for (const e of events) if (e.type === 'breaker-tripped') { const [r, s] = e.target.split('/'); const d = DC.strip(r, s); d.surge = !!e.surge; DC.emit('tripped', d); }
    const now = S().devices.map((d) => (st.units[d.id] ? st.units[d.id].state[0] + st.units[d.id].array[0] : '-')).join('') + S().feeds.A.up + S().feeds.B.up; if (now !== last || events.length) { last = now; DC.changed('plant'); }
  });
  /* The rest of the game reads feeds and strips from its own state, so keep those the same as ours. */
  function mirror() {
    for (const s of ['A', 'B']) S().feeds[s].up = st.feeds[s].on;
    for (const d of S().devices) if (d.kind === 'strip') { const R = st.racks[d.rack], off = !!R && !R.feeds[d.side].g[0].on; if (off !== !!d.tripped) d.tripped = off; }
  }
  DC.persist('plant', { save: () => st, load(d) { if (undoing) return; st = d && d.v === 1 ? d : PLANT.create((Date.now() & 0xffff) + 1, S().racks.length ? 'full' : DC.rules.startPlant); // an old save without a plant has racks already 
    last = ''; for (const id in st.units) if (!DC.device(id)) PLANT.forget(st, id); for (const id in st.racks) if (!DC.rack(id)) PLANT.forget(st, id); } });
  DC.undo = () => { const spent = S().ledger.plant || 0; undoing = true; try { return base.undo(); } finally { undoing = false; const l = S().ledger; S().cash -= spent - (l.plant || 0); l.bought += spent - (l.plant || 0); l.plant = spent; mirror(); } }; // taking back a move does not mend a broken disk

  // ---------- the game's questions
  const unit = (d) => (d ? st.units[d.id] : null), good = (p) => !p || p.s === 'ok' || p.s === 'warn';
  DC.powered = (d) => { const inl = DC.inlets(d), u = unit(d); return !inl.length || inl.some((i, n) => i.from && DC.live(i.from) && good(u && u.parts.psu[n])); };
  DC.redundant = (d) => new Set(DC.inlets(d).filter((i, n) => i.from && DC.live(i.from) && good(unit(d) && unit(d).parts.psu[n])).map((i) => DC.owner(i.from).side)).size > 1;
  DC.running = (d) => base.running(d) && (!DC.inlets(d).length || (!!unit(d) && unit(d).state === 'on'));
  DC.draw = (d) => (d.rack && unit(d) ? unit(d).kw * 1000 : 0);
  DC.loads = () => { const out = {}; for (const d of S().devices) if (d.kind === 'strip' && st.racks[d.rack]) out[d.id] = st.racks[d.rack].feeds[d.side].kw * 1000; return out; };
  const cooling = () => { const n = COOLERS.filter((c) => st.coolers[c.id] && st.coolers[c.id].run).length; return n ? n * 90 + st.kw * 1000 / 3.5 : 0; }; // fans, plus a compressor that moves 3.5 W of heat per watt
  DC.coolingWatts = cooling; DC.totalWatts = () => S().devices.reduce((n, d) => n + DC.draw(d), 0) + cooling();
  DC.roomTemp = () => { const r = S().racks.map((x) => st.racks[x.id]).filter(Boolean); return r.length ? r.reduce((n, x) => n + (x.bottom + x.top) / 2, 0) / r.length : st.cold ?? 22; };
  const SAY = { boot: 'Starting up', wait: 'Waiting its turn to start', hot: 'Shut down by heat', halt: 'Has no working memory', lost: 'Lost its data. Open the lid to fix it', restore: 'Restoring its backup' };
  DC.needs = (d) => {
    const u = unit(d); if (d.rack && d.on && DC.inlets(d).length && base.powered(d)) { if (!DC.powered(d)) return 'Needs a new power supply'; const say = SAY[u ? u.state : 'boot'] || (u.state === 'on' ? '' : 'Starting up'); if (say) return say; }
    return base.needs(d);
  };

  /* puts back the full power room, whatever the mode started with */
  DC.place.powerRoom = () => { const f = PLANT.create(1); st.gens = f.gens; st.feeds = f.feeds; mirror(); DC.changed('plant'); };

  // ---------- actions
  G.sync = () => { mirror(); DC.changed('plant'); for (const e of st.q.splice(0)) DC.emit('plant', e); };
  /* what an action costs; below zero is money back */
  function cost(a) { const f = a.do === 'buy-battery' && st.feeds[a.target]; return a.do === 'buy-generator' ? PLANT_PRICE.generator : a.do === 'sell-generator' ? -PLANT_PRICE.generator / 2 : f ? PLANT_PRICE.battery[f.size + 1] || 0 : 0; }
  const poor = (price) => `That costs ${DC.euro(price)}, and you have ${DC.euro(S().cash)}.`;
  const pay = (price) => { if (!DC.rules.money || !price) return; const l = S().ledger; S().cash -= price; l.bought += price; l.plant = (l.plant || 0) + price; }; // the plant is outside undo, so what it cost is too
  function act(a) { const price = cost(a); if (DC.rules.money && price > 0 && S().cash < price) return { ok: false, why: poor(price) }; const r = PLANT.act(st, room(), a); if (r.ok) { pay(price); G.sync(); } return r.ok ? r : { ok: false, why: PLANT.WHY[r.why] }; }
  DC.act.reset = (id) => { const d = DC.device(id); return act({ do: 'reset-breaker', target: `${d.rack}/${d.side}/0` }); };
  DC.act.orderPart = (kind, count = 1) => {
    const price = PRICE[kind] * count, s = S(); if (!price) return { ok: false, why: 'That is not for sale.' };
    if (DC.rules.money) { if (s.cash < price) return { ok: false, why: poor(price) }; pay(price); }
    return act({ do: 'order', kind, count, wait: DC.rules.delivery / DC.rules.hoursPerSecond });
  };

  // ---------- names a player would recognise, for alerts, sandbox and tutorial
  function nameOf(kind, id) {
    if (kind === 'machine') return (DC.device(id) || {}).name || id; if (kind === 'cooler') return `Air handler ${COOLERS.findIndex((c) => c.id === id) + 1}`; if (kind === 'feed') return `Feed ${id}`; if (kind === 'generator') return `Generator ${+id + 1}`;
    if (kind === 'breaker') { const [r, s] = id.split('/'); return `${(DC.rack(r) || {}).name || r}, breaker ${s}`; } return kind === 'grid' ? 'The grid' : 'The whole room';
  }
  const kindOf = (a) => (DC.device(a.target) ? 'machine' : COOLERS.some((c) => c.id === a.target) ? 'cooler' : /\//.test(a.target) ? 'breaker' : DC.rack(a.target) ? 'rack' : a.target === 'grid' || a.target === 'room' ? a.target : /^(gen|fuel)/.test(a.id) ? 'generator' : 'feed');
  /* A machine its owner is still cabling up is not an emergency, so leave out "no power" for one without cords. */
  function alerts() { return PLANT.alerts(st, room()).map((a) => { const kind = kindOf(a); return { ...a, on: kind, name: kind === 'rack' ? DC.rack(a.target).name : nameOf(kind, a.target) }; }).filter((a) => !(a.title === 'No power' && (!DC.device(a.target).on || !DC.inlets(DC.device(a.target)).some((i) => i.from)))); }
  DC.plantTargets = (kind) => PLANT.targets(st, room(), kind).map((id) => ({ id, name: nameOf(kind, id) }));
  DC.plantFaults = () => PLANT.faults.list.map((f) => ({ id: f.id, name: f.name, group: f.group, target: f.target,
    start(id, severity = 1) { const ok = f.start(st, room(), id, severity); mirror(); DC.changed('plant'); return ok; }, stop(id) { f.stop(st, room(), id); mirror(); DC.changed('plant'); }, over: (id) => !f.active(st, id) }));
  if (typeof module !== 'undefined') module.exports = G;
})(typeof window !== 'undefined' ? window : globalThis);

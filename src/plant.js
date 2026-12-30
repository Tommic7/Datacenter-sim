/* PLANT: everything that keeps the machines alive, and everything that breaks. Power, air, wear and repair.
   No drawing and no page access. The state is plain JSON, so it goes straight into a save.

   const st = PLANT.create(seed)
   const events = PLANT.step(st, room, seconds, tune)     every frame; runs its own fixed tick inside
   PLANT.unit(st, id)  PLANT.rack(st, id)  PLANT.alerts(st, room)  PLANT.forecast(st, room, rackId)
   PLANT.act(st, room, { do: 'pull', target, kind, slot }) -> { ok, why }
   PLANT.faults.list, PLANT.targets(st, room, kind)

   room is a read-only description the game passes in:
   { setpoint, feedKw, coolers: [{ id, x, y }],            x and y in metres
     racks: [{ id, x, y, units, openU, contained,          openU: gaps without a blanking panel
       groups, amps, tiles, breath,                        breakers per strip (6), their size (16); vent tiles in front (any); share of a neighbour's exhaust (0)
       gear: [{ id, u, h, watts, cords: [{ side: 'A', group: 0 }], raid, parts: { disk, fan, psu, dimm } }] }] }
   Cord n belongs to power supply n; null is a supply without a cord. Numbers marked GUESS are chosen for play, not taken from life. */
const PLANT = (() => {
  // ------------------------------------------------------------------ rules: pure arithmetic
  const VOLTS = 230, PF = .97;       // one phase to neutral; power factor of a modern server supply
  const BRANCH = 16, PHASE = 32;     // amps: each breaker on the strip, each phase of its feed
  const SPEED = 5;                   // GUESS: slow things (heat, batteries, booting) run five times faster than life
  const YEAR = 800;                  // GUESS: seconds of play in which parts age a year
  const amps = (kw) => kw * 1000 / (VOLTS * PF);
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const ease = (v, to, tau, dt) => v + (to - v) * (1 - Math.exp(-dt / tau));

  /* A thermal breaker is a strip of metal that bends as it warms. Small overloads take a while, big ones do not.
     h is its heat, 1 = steady at rated current. It holds 1.13 x forever and always opens before 1.45 x. */
  const HOLD = 1.13 * 1.13 + .02, TAU = 22, MAGNETIC = 7, LATCH = .6;
  const INRUSH = 20, TURN = 1;       // GUESS: amps each cord takes for an instant when its machine starts, so six at once open a 16 A breaker; seconds between machines that start one by one
  function breaker(h, i, rated, dt) {
    const x = i / rated; if (x >= MAGNETIC) return { h: HOLD, trip: true };
    const n = h + (x * x - h) * (1 - Math.exp(-dt / TAU)); return { h: n, trip: n > HOLD };
  }
  /* seconds until it opens at this load, or Infinity */
  function tripIn(h, i, rated) { const x = i / rated, e = x * x; if (x >= MAGNETIC || h > HOLD) return 0; return e <= HOLD ? Infinity : TAU * Math.log((e - h) / (e - HOLD)); }

  /* loads: [{ kw, cords: [{ side, group }] }]. A machine splits its draw evenly over live cords.
     Groups 0 to 5 sit on phases L1 L2 L3 L1 L2 L3. dead(side, group) says if an outlet group is off. */
  function flow(loads, dead = () => false) {
    const side = () => ({ kw: 0, g: [0, 0, 0, 0, 0, 0], p: [0, 0, 0] }), out = { A: side(), B: side(), dark: [] };
    loads.forEach((l, i) => {
      const live = l.cords.filter((c) => !dead(c.side, c.group)); if (!live.length) { out.dark.push(i); return; }
      for (const c of live) { const kw = l.kw / live.length, s = out[c.side]; s.kw += kw; s.g[c.group] += amps(kw); s.p[c.group % 3] += amps(kw); }
    });
    return out;
  }
  /* What the surviving feed would carry if the other one went away. */
  function failover(loads, rated = BRANCH) {
    let branch = 0, phase = 0, where = null, lost = 0;
    for (const down of ['A', 'B']) {
      const s = down === 'A' ? 'B' : 'A', f = flow(loads, (side) => side === down); lost = Math.max(lost, f.dark.length);
      f[s].g.forEach((a, g) => { if (a > branch) { branch = a; where = { side: s, group: g }; } }); phase = Math.max(phase, ...f[s].p);
    }
    return { branch, phase, where, lost, ok: branch <= rated && phase <= PHASE && !lost };
  }

  /* Air. A machine needs a set volume of cold air per watt. When the floor supplies less, or gaps let the
     exhaust round to the front, the inlets breathe their own hot air. */
  const DT = 13;                     // degrees a server adds to its air
  const TILE = 4500;                 // GUESS: m3/h that supply = 1 stands for in air()
  const need = (kw) => kw * 1000 * 3600 / (1206 * DT);
  function air(kw, openU, supply, cold, seal = 1, breath = 0) { // -> steady inlet at the bottom and top of the rack
    const n = need(kw), short = n ? Math.max(0, 1 - TILE * supply / n) : 0, leak = kw ? openU * .012 * seal + breath : 0, r = Math.min(.75, short + leak);
    const mix = cold + r / (1 - r) * DT; return { bottom: cold + (mix - cold) * .55, top: mix + kw * .03, r, need: n, have: TILE * supply };
  }
  /* Fans follow the cube law, so hot inlets cost power before they cost work. */
  const fans = (t) => 1 + .12 * Math.pow(clamp((t - 25) / 12, 0, 1), 3);
  const health = (t, was) => t > 45 || (was === 'off' && t > 32) ? 'off' : t > 36 ? 'slow' : 'ok';
  /* The minutes after the grid goes, for a caller that wants only this. stuck: no generator started. */
  const BATTERY = 300;
  function outage(o, dt) {
    const on = o.t >= 10 && !o.stuck; if (!(o.stuck && o.t >= 20)) o.t += dt;
    if (on) o.batt = Math.min(BATTERY, o.batt + dt * 2); else o.batt = Math.max(0, o.batt - dt * SPEED);
    o.dead = !on && o.batt <= 0; return o;
  }
  const supplied = (o) => !o || !o.dead;
  const nines = (up, all) => { if (!all) return '100%'; const p = up / all * 100; return p >= 100 ? '100%' : (Math.floor(p * 1000) / 1000).toFixed(p > 99 ? 3 : 1) + '%'; };

  // ------------------------------------------------------------------ settings and state
  /* What a mode may change. faultRate 0 stops random breakdowns; faults started on purpose always work.
     outages: grid failures per hour of play. autoRepair: false, or seconds until a technician has fixed it. */
  const TUNE = { speed: SPEED, boot: 60, faultRate: 1, breakers: true, heat: true, throttle: true, batteryMinutes: 5, outages: 1, genFail: 0, maxFaults: Infinity, spares: true, autoRepair: false, warnEarly: false };
  const SIDES = ['A', 'B'], KINDS = ['disk', 'fan', 'psu', 'dimm'];
  const NAME = { disk: 'disk', fan: 'fan', psu: 'power supply', dimm: 'memory stick' };
  const AFR = { disk: .014, fan: .008, psu: .01, dimm: .005 };   // chance to fail in a year at 25 degrees, about what large fleets report
  const WARN = { disk: .7, fan: .8, psu: .2, dimm: .8 };         // GUESS: how often it complains before it dies
  const TOLERATES = { none: 0, raid0: 0, raid1: 1, raid5: 1, raid6: 2, raid10: 1 };
  const VENT = 900;                                              // m3/h through one vent tile
  const COOL_AIR = 7500, COOL_KW = 30;                           // one air handler: m3/h, and heat it can remove
  const ROOM_HEAT = 250;                                         // GUESS: kJ to warm the room one degree, per rack
  const TICK = .1;

  /* What a player can own. A battery of `kw` keeps that load up for `batteryMinutes`; a lighter load lasts longer. GUESS: all sizes are for play. */
  const BATTERIES = [{ name: 'Small', kw: .6 }, { name: 'Medium', kw: 1.8 }, { name: 'Large', kw: 4.5 }], GEN_KW = 8;
  const ask = (st) => (st.want || 0) * 1.29 + .2; // kW the machines that are switched on want, with the cooling that goes with them
  /* plant 'bare': no generators and the smallest batteries. Otherwise two generators and batteries that fit any room, which are not for sale. */
  function create(seed = 1, plant = 'full') {
    const own = plant === 'bare', feed = () => ({ ...feed0(), ...(own ? { size: 1 } : {}) }), gen = () => ({ ...gen0(), ...(own ? { state: 'none' } : {}) });
    return {
      v: 1, rng: seed >>> 0, acc: 0, n: 0, time: 0, q: [], cold: null, heatwave: 0, free: false, early: false, trips: true,
      grid: { up: true, left: 0 }, bus: true, kw: 0,
      feeds: { A: feed(), B: feed() }, gens: [gen(), gen()],
      coolers: {}, racks: {}, units: {}, spares: { disk: 4, fan: 4, psu: 2, dimm: 4 }, orders: [], tray: [], tag: 1, fixT: 0,
    };
  }
  const feed0 = () => ({ batt: 1, health: 1, bad: false, flat: false, on: true, kw: 0, left: 0 });
  const gen0 = () => ({ state: 'idle', t: 0, fuel: 1, bad: false });
  const cooler = () => ({ off: false, fan: false, comp: false, clog: 0, run: 1, wait: 0, flow: COOL_AIR, kw: COOL_KW });
  const strip = () => ({ on: true, kw: 0, g: Array.from({ length: 6 }, () => ({ h: 0, on: true, a: 0 })), p: Array.from({ length: 3 }, () => ({ h: 0, a: 0 })) });
  function rand(st) { // mulberry32, kept in the save so a loaded game continues the same way
    st.rng = (st.rng + 0x6D2B79F5) >>> 0; let t = st.rng; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
  const say = (st, type, target, more) => st.q.push({ type, target, ...more });

  function unitFor(st, g) {
    let u = st.units[g.id];
    if (!u) {
      const parts = {}; for (const k of KINDS) parts[k] = Array.from({ length: (g.parts && g.parts[k]) || (k === 'psu' ? g.cords.length : 0) }, () => ({ s: 'ok', w: 0, t: 0 }));
      u = st.units[g.id] = { on: true, state: 'dark', p: false, boot: 0, restore: 0, rebuild: 0, heat: 'ok', temp: 22, kw: 0, work: 0, n: 0, fixT: 0, lost: false, array: 'none', tol: 0, parts };
    }
    u.tol = g.raid in TOLERATES ? TOLERATES[g.raid] : u.parts.disk.length > 1 ? 1 : 0; return u;
  }
  const rackFor = (st, r) => st.racks[r.id] || (st.racks[r.id] = { feeds: { A: strip(), B: strip() }, bottom: st.cold, top: st.cold, air: 0, need: 0, kw: 0 });
  const coolerFor = (st, c) => st.coolers[c.id] || (st.coolers[c.id] = cooler());
  const works = (p) => p.s === 'ok' || p.s === 'warn';
  const live = (u, g) => g.cords.filter((c, i) => c && (!u.parts.psu[i] || works(u.parts.psu[i])));
  function arrayOf(u) {
    const d = u.parts.disk; if (!d.length) return u.array = 'none';
    if (u.lost || d.filter((p) => !works(p)).length > u.tol) return u.array = 'lost';
    return u.array = d.some((p) => p.s === 'new') ? 'rebuilding' : d.some((p) => !works(p)) ? 'degraded' : 'ok';
  }
  const gearOf = (room, id) => { for (const r of room.racks) for (const g of r.gear) if (g.id === id) return g; return null; };
  const eachGear = (room, f) => { for (const r of room.racks) for (const g of r.gear) f(g, r); };

  // ------------------------------------------------------------------ the tick
  function step(st, room, dt, tune) {
    const T = { ...TUNE, ...tune }; if (T.maxFaults == null) T.maxFaults = Infinity;
    st.free = !T.spares; st.early = !!T.warnEarly; st.trips = T.breakers; st.acc += dt; const h = dt > 5 ? .5 : TICK;
    while (st.acc >= h - 1e-9) { st.acc -= h; tick(st, room, h, T); }
    return st.q.splice(0);
  }
  function tick(st, room, dt, T) {
    st.n++; st.time += dt; if (st.cold == null) st.cold = room.setpoint ?? 22;
    source(st, room, dt, T); machines(st, room, dt, T); cooling(st, room, dt, T); wear(st, room, dt, T);
    for (const o of st.orders) o.left -= dt;
    for (const o of st.orders.filter((x) => x.left <= 0)) { st.spares[o.kind] += o.count; say(st, 'delivered', o.kind, { count: o.count }); }
    st.orders = st.orders.filter((x) => x.left > 0);
    if (T.autoRepair !== false && T.autoRepair != null) technician(st, room, dt, T.autoRepair === true ? 30 : T.autoRepair);
  }

  /* Grid, generators and the two battery-backed feeds. */
  function source(st, room, dt, T) {
    const g = st.grid;
    if (g.up && T.outages > 0 && rand(st) < T.outages * dt / 3600) loseGrid(st, 40 + rand(st) * 120);
    if (!g.up && g.left > 0 && (g.left -= dt) <= 0) gridBack(st);
    for (const [i, e] of st.gens.entries()) {
      const id = String(i); e.t += dt;
      if (g.up) { if (e.state === 'on' || e.state === 'crank' || (e.state === 'stuck' && !e.bad)) { e.state = 'idle'; e.t = 0; } continue; }
      if (e.state === 'idle' && e.fuel > 0) { e.state = 'crank'; e.t = 0; e.hand = false; }
      else if (e.state === 'crank' && e.t >= 9) {
        e.t = 0; if (e.bad || (!e.hand && T.genFail > 0 && rand(st) < T.genFail)) { e.state = 'stuck'; say(st, 'generator-stuck', id); } else { e.state = 'on'; say(st, 'generator-on', id); }
      } else if (e.state === 'on') { e.fuel = Math.max(0, e.fuel - dt * T.speed / 7200); if (!e.fuel) { e.state = 'idle'; say(st, 'generator-empty', id); } }
    }
    const lit = st.gens.filter((e) => e.state === 'on'), carry = lit.reduce((n, e) => n + (e.kw || Infinity), 0), load = ask(st);
    st.bus = g.up || lit.length > 0; st.over = !g.up && lit.length > 0 && load > carry ? 1 - carry / load : 0; // the share the generators cannot carry comes out of the batteries
    const cap = room.feedKw || Math.max(12, room.racks.length * 8);
    for (const s of SIDES) {
      const f = st.feeds[s]; f.kw = 0; for (const r of room.racks) if (st.racks[r.id]) f.kw += st.racks[r.id].feeds[s].kw;
      const lasts = (ref) => T.batteryMinutes * 60 / T.speed * Math.pow(ref / Math.max(f.kw, ref * .02), 1.15), life = f.health * lasts(f.size ? BATTERIES[f.size - 1].kw : cap); // a lighter load gets more out of a battery
      f.left = f.batt * life; f.next = f.size && f.size < BATTERIES.length ? lasts(BATTERIES[f.size].kw) : 0;
      if (st.bus && !st.over) { f.batt = Math.min(1, f.batt + dt * T.speed / 1200); f.flat = false; }
      else if (!f.bad && f.batt > 0) { f.batt = Math.max(0, f.batt - dt / life * (st.over || 1)); if (!f.batt) { f.flat = true; say(st, 'battery-empty', s); } }
      f.on = !f.bad && ((st.bus && !st.over) || f.batt > 0);
    }
  }
  function loseGrid(st, secs) { if (st.grid.up) { st.grid.up = false; say(st, 'grid-lost', 'grid'); } st.grid.left = secs; }
  function gridBack(st) { if (!st.grid.up) { st.grid.up = true; st.grid.left = 0; say(st, 'grid-back', 'grid'); } }

  /* What each machine does, what it draws, and what that does to the breakers in its rack. */
  function machines(st, room, dt, T) {
    st.kw = st.want = 0;
    for (const r of room.racks) {
      const R = rackFor(st, r), dead = (s, g) => !st.feeds[s].on || !R.feeds[s].on || !R.feeds[s].g[g].on, loads = [], surge = { A: {}, B: {} }; R.kw = 0; let next = null; R.turn = Math.max(0, (R.turn || 0) - dt);
      if (R.seq && !R.turn) for (const g of r.gear) { const u = st.units[g.id]; if (u && u.state === 'wait' && (!next || (g.first ?? 9) < (next.first ?? 9))) next = g; }
      for (const g of r.gear) {
        const known = !!st.units[g.id], u = unitFor(st, g), cords = live(u, g), was = u.state; if (u.n !== st.n - 1) u.p = false; u.n = st.n;
        const ram = u.parts.dimm, good = ram.filter(works).length, fanDead = u.parts.fan.length ? u.parts.fan.filter((p) => !works(p)).length / u.parts.fan.length : 0;
        const inlet = R.bottom + (R.top - R.bottom) * clamp(g.u / (r.units || 42), 0, 1);
        u.temp = ease(u.temp, inlet + (T.heat ? 26 * Math.pow(fanDead, 1.5) : 0), 3, dt);
        const heat = T.throttle && T.heat ? health(u.temp, u.heat) : 'ok';
        if (heat !== u.heat) { if (heat === 'slow' && u.heat === 'ok') say(st, 'machine-hot', g.id); if (heat === 'off') say(st, 'machine-overheated', g.id); u.heat = heat; }
        if (arrayOf(u) === 'lost' && !u.lost) { u.lost = true; u.rebuild = 0; say(st, 'data-lost', g.id); }
        if (u.on && cords.some((c) => R.feeds[c.side].on && R.feeds[c.side].g[c.group].on)) st.want += g.watts / 1000;
        const fed = cords.some((c) => !dead(c.side, c.group)), able = fed && u.on && heat !== 'off' && !(ram.length && !good);
        const wait = R.seq && able && !u.p && known && next !== g, p = able && !wait;
        if (p && !u.p) { u.boot = T.boot / T.speed; if (known) { R.turn = TURN; for (const c of cords) if (!dead(c.side, c.group)) surge[c.side][c.group] = (surge[c.side][c.group] || 0) + INRUSH; } } if (p && u.boot > 0) u.boot -= dt; u.p = p;
        u.state = !u.on ? 'off' : !fed ? 'dark' : heat === 'off' ? 'hot' : wait ? 'wait' : !p ? 'halt' : u.boot > 0 ? 'boot' : u.lost ? 'lost' : u.restore > 0 ? 'restore' : 'on';
        if (u.state !== was) { if (u.state === 'dark' && was !== 'dark') say(st, 'machine-dark', g.id); if (was === 'boot' && u.state === 'on') say(st, 'machine-up', g.id); }
        if (u.state === 'restore' && (u.restore -= dt) <= 0) say(st, 'restored', g.id);
        if (u.array === 'rebuilding' && p && (u.rebuild += dt) >= 300 / T.speed) {
          u.rebuild = 0; const d = u.parts.disk.find((x) => x.s === 'new'); d.s = 'ok'; if (arrayOf(u) === 'ok') say(st, 'rebuilt', g.id);
        }
        const load = u.state === 'boot' ? 1.25 : heat === 'slow' ? .6 : u.state === 'lost' ? .5 : 1;
        u.work = u.state === 'on' ? (heat === 'slow' ? .6 : 1) * (ram.length ? good / ram.length : 1) : 0;
        u.kw = p ? g.watts / 1000 * load * fans(u.temp) : 0; R.kw += u.kw; if (p) loads.push({ kw: u.kw, cords });
      }
      const f = flow(loads, dead); st.kw += R.kw;
      for (const s of SIDES) {
        const F = R.feeds[s]; F.kw = f[s].kw;
        F.g.forEach((b, i) => { b.a = f[s].g[i]; const x = breaker(b.h, b.a, r.amps || BRANCH, dt); b.h = Math.min(x.h, HOLD); if (b.on && T.breakers) { if ((surge[s][i] || 0) >= MAGNETIC * (r.amps || BRANCH)) trip(st, r.id, s, i, true); else if (x.trip) trip(st, r.id, s, i); } });
        F.p.forEach((b, i) => { b.a = f[s].p[i]; const x = breaker(b.h, b.a, PHASE, dt); b.h = Math.min(x.h, HOLD); if (x.trip && F.on && T.breakers) trip(st, r.id, s, 'main'); });
      }
    }
  }
  /* how many machines on one breaker may start together */
  const together = (rated = BRANCH) => Math.ceil(MAGNETIC * rated / INRUSH) - 1;
  function trip(st, rack, side, group, surge = false) {
    const F = st.racks[rack].feeds[side], b = group === 'main' ? F : F.g[group]; if (!b.on) return; b.on = false; b.surge = surge; say(st, 'breaker-tripped', `${rack}/${side}/${group}`, { surge });
  }

  /* Air handlers push cold air under the floor. Near racks take the most; half of what a rack cannot use moves on. */
  function cooling(st, room, dt, T) {
    const set = room.setpoint ?? 22; let cap = 0; const got = room.racks.map(() => 0), want = room.racks.map((r) => need(st.racks[r.id].kw));
    for (const c of room.coolers) {
      const C = coolerFor(st, c), powered = st.bus && !C.off;
      if (!powered) { C.run = 0; C.wait = 60 / T.speed; } else if (C.wait > 0) C.wait -= dt; else C.run = 1; // the compressor rests before it restarts
      C.flow = C.run && !C.fan ? COOL_AIR * (1 - .55 * C.clog) : 0; C.kw = C.flow && !C.comp ? COOL_KW * (1 - .3 * C.clog) * (1 - .4 * st.heatwave) : 0; cap += C.kw;
      const w = room.racks.map((r, i) => want[i] / (1 + ((r.x - c.x) ** 2 + (r.y - c.y) ** 2) / 36)), sum = w.reduce((a, b) => a + b, 0); if (sum) w.forEach((x, i) => { got[i] += C.flow * x / sum; });
    }
    const C0 = room.coolers.some((c) => st.coolers[c.id].flow > 0); let spare = 0, short = 0; got.forEach((g, i) => { if (g > want[i]) spare += (g - want[i]) / 2; else short += want[i] - g; });
    got.forEach((g, i) => { if (g > want[i]) got[i] -= (g - want[i]) / 2; else if (short) got[i] += (want[i] - g) * Math.min(1, spare / short); });
    room.racks.forEach((r, i) => { if (r.tiles != null) got[i] = Math.min(got[i], r.tiles * VENT); }); // cold air only comes up through a vent tile
    const mass = ROOM_HEAT * Math.max(1, room.racks.length);
    if (!T.heat) st.cold = set;
    else if (st.cold < set) st.cold = Math.min(set, st.cold + (st.kw / mass * T.speed + .02) * dt);
    else st.cold = clamp(st.cold + (st.kw - cap) / mass * T.speed * dt, set, 60);
    room.racks.forEach((r, i) => {
      const R = st.racks[r.id]; R.need = want[i]; R.air = got[i];
      const a = T.heat ? air(R.kw, r.openU || 0, Math.max(got[i], want[i] * (C0 ? .62 : .45)) / TILE, st.cold, r.contained ? .25 : 1, r.breath || 0) : { bottom: set, top: set };
      R.bottom = ease(R.bottom, a.bottom, 240 / T.speed, dt); R.top = ease(R.top, a.top, 240 / T.speed, dt);
    });
  }

  /* Wear. Every ten degrees doubles the odds, age adds to them, and a rebuild works the other disks hard. */
  function wear(st, room, dt, T) {
    const rate = T.faultRate * dt / YEAR; let budget = T.maxFaults === Infinity || !rate ? Infinity : T.maxFaults - openFaults(st, room);
    eachGear(room, (g) => {
      const u = st.units[g.id]; if (!u.p) return; let sum = 0; const warm = Math.pow(2, (u.temp - 25) / 10), odds = [];
      for (const kind of KINDS) u.parts[kind].forEach((p, slot) => {
        if (p.s === 'warn') { if ((p.t -= dt) <= 0) kill(st, g.id, u, kind, slot); return; }
        if (p.s !== 'ok' || !rate) return; p.w += rate;
        const o = AFR[kind] * warm * (1 + p.w * p.w * .1) * (kind === 'disk' && u.array === 'rebuilding' ? 4 : 1); sum += o; odds.push([sum, kind, slot]);
      });
      if (!rate || budget <= 0 || rand(st) >= sum * rate) return;
      budget--; const pick = rand(st) * sum, [, kind, slot] = odds.find((o) => o[0] >= pick) || odds[odds.length - 1];
      if (T.warnEarly || rand(st) < WARN[kind]) warn(st, g.id, u, kind, slot, 60 + rand(st) * 120); else kill(st, g.id, u, kind, slot);
    });
    if (!rate) return;
    for (const c of room.coolers) {
      const C = st.coolers[c.id]; if (!C.run) continue; const was = C.clog; C.clog = Math.min(1, C.clog + rate / 2.5); if (was < .5 && C.clog >= .5) say(st, 'filter-clogged', c.id);
      if (budget > 0 && !C.fan && !C.comp && rand(st) < .2 * rate) { budget--; breakCooler(st, c.id, rand(st) < .6 ? 'fan' : 'comp'); }
    }
  }
  function warn(st, id, u, kind, slot, secs) { const p = u.parts[kind][slot]; p.s = 'warn'; p.t = secs; say(st, 'part-warning', id, { kind, slot }); }
  function kill(st, id, u, kind, slot) {
    const p = u.parts[kind][slot]; p.s = 'dead'; p.t = 0; say(st, 'part-dead', id, { kind, slot }); arrayOf(u);
    if (kind === 'dimm') u.p = false; // an uncorrectable memory error crashes the machine; it comes back with less
  }
  function breakCooler(st, id, what) { const C = st.coolers[id]; if (C[what]) return; C[what] = true; say(st, 'cooler-failed', id, { kind: what }); }
  function openFaults(st, room) {
    let n = 0; eachGear(room, (g) => { const u = st.units[g.id]; if (u) for (const k of KINDS) for (const p of u.parts[k]) if (p.s === 'warn' || p.s === 'dead') n++; });
    for (const c of room.coolers) { const C = st.coolers[c.id]; if (C) n += C.fan + C.comp; }
    for (const s of SIDES) n += st.feeds[s].bad + (st.feeds[s].health < .5); return n + st.gens.filter((e) => e.bad).length;
  }

  /* Easy mode's helper: repairs whatever has been broken for long enough. */
  function technician(st, room, dt, after) {
    eachGear(room, (g) => {
      const u = st.units[g.id], bad = []; for (const k of KINDS) u.parts[k].forEach((p) => { if (p.s === 'dead' || p.s === 'warn') bad.push([k, p]); });
      if (!bad.length && !u.lost) { u.fixT = 0; return; } if ((u.fixT += dt) < after) return; u.fixT = 0;
      for (const [k, p] of bad) { p.s = k === 'disk' && p.s === 'dead' ? 'new' : 'ok'; p.w = 0; p.t = 0; }
      if (u.lost && u.parts.disk.every((p) => p.s !== 'empty')) startRestore(u); arrayOf(u); say(st, 'repaired', g.id, { by: 'technician' });
    });
    const jobs = []; for (const c of room.coolers) { const C = st.coolers[c.id]; if (C.fan || C.comp || C.clog > .5) jobs.push(() => { C.fan = C.comp = false; C.clog = 0; }); }
    for (const e of st.gens) if (e.bad || e.state === 'stuck') jobs.push(() => fixGen(e));
    for (const s of SIDES) { const f = st.feeds[s]; if (f.bad || f.health < .5) jobs.push(() => { f.bad = false; f.health = 1; }); }
    for (const r of room.racks) for (const s of SIDES) { const F = st.racks[r.id].feeds[s]; for (const b of [F, ...F.g]) if (!b.on) jobs.push(() => { b.on = true; }); }
    if (!jobs.length) st.fixT = 0; else if ((st.fixT += dt) >= after) { st.fixT = 0; jobs.forEach((j) => j()); say(st, 'repaired', 'room', { by: 'technician' }); }
  }
  const fixGen = (e) => { e.bad = false; if (e.state === 'stuck') { e.state = 'idle'; e.t = 0; } };
  function startRestore(u) { u.lost = false; u.restore = 60; for (const p of u.parts.disk) if (p.s === 'new') p.s = 'ok'; }

  // ------------------------------------------------------------------ what the player's hands can do
  /* Why PLANT.act said no, in words for the player. */
  const WHY = { running: 'Switch it off first.', hot: 'Still hot. Give it a moment to cool.', 'no-spare': 'No spares left. Order some.', full: 'There is already a part in there.', empty: 'That slot is empty.', 'wrong-kind': 'That part does not fit here.', disks: 'Fit all the disks first.', 'not-lost': 'Its data is fine.', broken: 'It needs a new starter first.', fuel: 'The tank is empty.', grid: 'Not needed while the grid is up.', fine: 'Nothing is wrong with it.', 'in-use': 'The batteries are carrying the room. Wait for power.', biggest: 'These are the biggest there are.', carrying: 'It is carrying the room. Wait for the grid.', fixed: 'It came with the building.', on: 'It is already on.', off: 'It is already off.', missing: 'It is not there any more.', unknown: 'That cannot be done.' };
  const no = (why) => ({ ok: false, why }), yes = (more) => ({ ok: true, ...more });
  const DO = {
    power(st, room, a) {
      const C = st.coolers[a.target], u = st.units[a.target]; if (C) { C.off = !a.on; if (C.off) { C.run = 0; C.flow = C.kw = 0; } } else if (u) u.on = !!a.on; else return no('missing'); return yes();
    },
    /* Disks, fans and power supplies come out while running. Memory does not. */
    pull(st, room, a) {
      const u = st.units[a.target], p = u && u.parts[a.kind] && u.parts[a.kind][a.slot]; if (!p) return no('missing'); if (p.s === 'empty') return no('empty');
      if (a.kind === 'dimm' && u.on && u.state !== 'dark') return no('running');
      const part = { id: st.tag++, kind: a.kind, s: p.s === 'new' ? 'ok' : p.s, w: p.w, t: p.t, from: a.target }; st.tray.push(part);
      p.s = 'empty'; p.w = p.t = 0; if (a.kind === 'disk') u.rebuild = 0; arrayOf(u); say(st, 'part-pulled', a.target, { kind: a.kind, slot: a.slot }); return yes({ part: part.id });
    },
    /* part: the tray id of a pulled part. Without it, a new spare is used. */
    insert(st, room, a) {
      const u = st.units[a.target], p = u && u.parts[a.kind] && u.parts[a.kind][a.slot]; if (!p) return no('missing'); if (p.s !== 'empty') return no('full');
      if (a.kind === 'dimm' && u.on && u.state !== 'dark') return no('running'); let part = { s: 'ok', w: 0, t: 0 };
      if (a.part != null) { const i = st.tray.findIndex((x) => x.id === a.part); if (i < 0) return no('missing'); if (st.tray[i].kind !== a.kind) return no('wrong-kind'); part = st.tray.splice(i, 1)[0]; }
      else if (!st.free) { if (!(st.spares[a.kind] > 0)) return no('no-spare'); st.spares[a.kind]--; }
      p.s = a.kind === 'disk' && part.s !== 'dead' ? 'new' : part.s; p.w = part.w; p.t = part.t; arrayOf(u);
      say(st, a.part == null ? 'repaired' : 'part-fitted', a.target, { kind: a.kind, slot: a.slot }); return yes();
    },
    restore(st, room, a) {
      const u = st.units[a.target]; if (!u) return no('missing'); if (!u.lost) return no('not-lost'); if (u.parts.disk.some((p) => p.s === 'empty' || p.s === 'dead')) return no('disks');
      startRestore(u); arrayOf(u); return yes();
    },
    /* One press, for easy mode: everything wrong with a machine or an air handler, using spares. */
    fix(st, room, a) {
      const C = st.coolers[a.target], u = st.units[a.target]; if (C) { if (!C.fan && !C.comp && C.clog < .1) return no('fine'); C.fan = C.comp = false; C.clog = 0; C.off = false; say(st, 'repaired', a.target, { kind: 'cooler' }); return yes(); } if (!u) return no('missing');
      let left = 0, done = 0; for (const k of KINDS) u.parts[k].forEach((p, slot) => { if (works(p) && p.s !== 'warn' || p.s === 'new') return; if (!st.free) { if (!(st.spares[k] > 0)) { left++; return; } st.spares[k]--; } p.s = k === 'disk' ? 'new' : 'ok'; p.w = p.t = 0; done++; say(st, 'repaired', a.target, { kind: k, slot }); });
      if (u.lost && !u.parts.disk.some((p) => p.s === 'empty' || p.s === 'dead')) { startRestore(u); done++; } arrayOf(u); return done ? yes({ left }) : no(left ? 'no-spare' : 'fine');
    },
    'reset-breaker'(st, room, a) {
      const [r, s, g] = String(a.target).split('/'), F = st.racks[r] && st.racks[r].feeds[s], b = F && (g === 'main' ? F : F.g[g]); if (!b) return no('missing'); if (b.on) return no('on');
      if ((g === 'main' ? Math.max(...F.p.map((x) => x.h)) : b.h) > LATCH) return no('hot'); b.on = true; say(st, 'breaker-reset', a.target); return yes();
    },
    /* Let a rack start its machines one by one when power returns, network first. */
    sequence(st, room, a) { const R = st.racks[a.target]; if (!R) return no('missing'); R.seq = !!a.on; return yes(); },
    'open-breaker'(st, room, a) {
      const [r, s, g] = String(a.target).split('/'), F = st.racks[r] && st.racks[r].feeds[s], b = F && (g === 'main' ? F : F.g[g]); if (!b) return no('missing'); if (!b.on) return no('off');
      b.on = false; b.surge = false; say(st, 'breaker-opened', a.target); return yes();
    },
    'start-generator'(st, room, a) {
      const e = st.gens[a.target]; if (!e) return no('missing'); if (e.state === 'on' || e.state === 'crank') return no('on'); if (e.bad) return no('broken'); if (!e.fuel) return no('fuel'); if (st.grid.up) return no('grid'); if (e.state === 'none') return no('missing');
      e.state = 'crank'; e.t = 0; e.hand = true; return yes();
    },
    'repair-generator'(st, room, a) { const e = st.gens[a.target]; if (!e) return no('missing'); if (!e.bad) return no('fine'); fixGen(e); say(st, 'repaired', a.target, { kind: 'generator' }); return yes(); },
    'buy-generator'(st, room, a) { const e = st.gens[a.target]; if (!e) return no('missing'); if (e.state !== 'none') return no('full'); Object.assign(e, gen0(), { kw: GEN_KW }); say(st, 'bought', a.target, { kind: 'generator' }); return yes(); },
    'sell-generator'(st, room, a) { const e = st.gens[a.target]; if (!e || e.state === 'none') return no('missing'); if (!e.kw) return no('fixed'); if (!st.grid.up) return no('carrying'); Object.assign(e, gen0(), { state: 'none' }); delete e.kw; say(st, 'sold', a.target, { kind: 'generator' }); return yes(); },
    /* the next size up, fitted and charged */
    'buy-battery'(st, room, a) { const f = st.feeds[a.target]; if (!f) return no('missing'); if (!f.size || f.size >= BATTERIES.length) return no('biggest'); if (!st.bus || st.over) return no('in-use'); f.size++; f.batt = f.health = 1; f.flat = false; say(st, 'bought', a.target, { kind: 'battery' }); return yes(); },
    refuel(st, room, a) { const e = st.gens[a.target]; if (!e || e.state === 'none') return no('missing'); e.fuel = 1; return yes(); },
    'repair-ups'(st, room, a) { const f = st.feeds[a.target]; if (!f) return no('missing'); if (!f.bad) return no('fine'); f.bad = false; say(st, 'repaired', a.target, { kind: 'ups' }); return yes(); },
    'replace-battery'(st, room, a) { const f = st.feeds[a.target]; if (!f) return no('missing'); if (!st.bus) return no('in-use'); f.health = 1; f.batt = .5; say(st, 'repaired', a.target, { kind: 'battery' }); return yes(); },
    'clean-filter'(st, room, a) { const C = st.coolers[a.target]; if (!C) return no('missing'); if (C.run) return no('running'); C.clog = 0; say(st, 'repaired', a.target, { kind: 'filter' }); return yes(); },
    'repair-cooler'(st, room, a) { const C = st.coolers[a.target]; if (!C) return no('missing'); if (!C.fan && !C.comp) return no('fine'); if (C.run) return no('running'); C.fan = C.comp = false; say(st, 'repaired', a.target, { kind: 'cooler' }); return yes(); },
    order(st, room, a) { if (!(a.kind in st.spares)) return no('missing'); st.orders.push({ kind: a.kind, count: a.count || 1, left: a.wait ?? 45 }); return yes(); },
    scrap(st, room, a) { const n = st.tray.length; st.tray = st.tray.filter((x) => x.id !== a.part); return n === st.tray.length ? no('missing') : yes(); },
  };
  const act = (st, room, a) => (Object.hasOwn(DO, a.do) ? DO[a.do](st, room, a) : no('unknown'));
  /* Call when a machine is sold or thrown away. One that only moves keeps its parts and its faults. */
  const forget = (st, id) => { delete st.units[id]; delete st.racks[id]; delete st.coolers[id]; };

  // ------------------------------------------------------------------ faults on purpose, for sandbox and tutorial
  /* start(state, room, target, severity 0-1, slot), stop(state, room, target), active(state, target). Low severity on a part only makes it complain. */
  const partFault = (kind, name) => ({
    id: kind, name, group: 'hardware', target: 'machine', kind,
    start(st, room, id, sev = 1, slot) {
      const u = st.units[id]; if (!u) return false; const i = slot != null ? slot : u.parts[kind].findIndex(works); if (!u.parts[kind][i] || !works(u.parts[kind][i])) return false;
      if (sev < .5) warn(st, id, u, kind, i, 60 + 120 * (1 - sev)); else kill(st, id, u, kind, i); return true;
    },
    active: (st, id) => !!st.units[id] && st.units[id].parts[kind].some((p) => p.s === 'dead' || p.s === 'warn'),
    stop(st, room, id) { const u = st.units[id]; if (!u) return; for (const p of u.parts[kind]) if (p.s === 'dead' || p.s === 'warn') { p.s = 'ok'; p.t = 0; } if (kind === 'disk' && u.lost && u.parts.disk.every(works)) u.lost = false; arrayOf(u); },
  });
  const set = (id, name, group, target, on, off, is) => ({ id, name, group, target, active: (st, t) => !!is(st, t), start: (st, room, t, sev = 1) => on(st, t, sev) !== false, stop: (st, room, t) => { off(st, t); } });
  const at = (f) => (st, t, sev) => { const [r, s, g] = String(t).split('/'), F = st.racks[r] && st.racks[r].feeds[s]; return F ? f(st, F, r, s, g, sev) : false; };
  const on = (pick, f) => (st, t, sev) => { const o = pick(st)[t]; return o ? f(o, st, t, sev) : false; };
  const list = [
    set('grid', 'Grid power cut', 'power', 'grid', (st, t, sev) => loseGrid(st, sev < 1 ? 30 + sev * 300 : 0), gridBack, (st) => !st.grid.up),
    set('generator', 'Generator will not start', 'power', 'generator', on((s) => s.gens, (e) => { if (e.state === 'none') return false; e.bad = true; if (e.state === 'on') e.state = 'stuck'; }), on((s) => s.gens, fixGen), (st, t) => st.gens[t] && st.gens[t].bad),
    set('ups', 'Battery unit fails', 'power', 'feed', on((s) => s.feeds, (f, st, t) => { f.bad = true; say(st, 'ups-failed', t); }), on((s) => s.feeds, (f) => { f.bad = false; }), (st, t) => st.feeds[t] && st.feeds[t].bad),
    set('battery', 'Worn-out batteries', 'power', 'feed', on((s) => s.feeds, (f, st, t, sev) => { f.health = 1 - .9 * Math.max(.6, sev); }), on((s) => s.feeds, (f) => { f.health = 1; }), (st, t) => st.feeds[t] && st.feeds[t].health < .5),
    set('breaker', 'Breaker trips', 'power', 'breaker', at((st, F, r, s, g) => trip(st, r, s, g === 'main' ? g : +g)), at((st, F, r, s, g) => { (g === 'main' ? F : F.g[g]).on = true; }), at((st, F, r, s, g) => !(g === 'main' ? F : F.g[g]).on)),
    set('cooler-fan', 'Air handler fan stops', 'cooling', 'cooler', (st, t) => (st.coolers[t] ? breakCooler(st, t, 'fan') : false), on((s) => s.coolers, (C) => { C.fan = false; }), (st, t) => st.coolers[t] && st.coolers[t].fan),
    set('cooler-compressor', 'Air handler blows warm', 'cooling', 'cooler', (st, t) => (st.coolers[t] ? breakCooler(st, t, 'comp') : false), on((s) => s.coolers, (C) => { C.comp = false; }), (st, t) => st.coolers[t] && st.coolers[t].comp),
    set('filter', 'Clogged filter', 'cooling', 'cooler', on((s) => s.coolers, (C, st, t, sev) => { C.clog = .5 + .5 * sev; say(st, 'filter-clogged', t); }), on((s) => s.coolers, (C) => { C.clog = 0; }), (st, t) => st.coolers[t] && st.coolers[t].clog >= .5),
    set('heatwave', 'Heatwave outside', 'cooling', 'room', (st, t, sev) => { st.heatwave = Math.max(.1, sev); say(st, 'heatwave', 'room'); }, (st) => { st.heatwave = 0; }, (st) => st.heatwave > 0),
    partFault('disk', 'Disk fails'), partFault('fan', 'Server fan fails'), partFault('psu', 'Power supply fails'), partFault('dimm', 'Memory error'),
  ];
  function targets(st, room, kind) {
    if (kind === 'machine') { const out = []; eachGear(room, (g) => { if (st.units[g.id]) out.push(g.id); }); return out; }
    if (kind === 'cooler') return room.coolers.map((c) => c.id); if (kind === 'feed') return [...SIDES]; if (kind === 'generator') return st.gens.map((e, i) => String(i)).filter((i) => st.gens[i].state !== 'none');
    if (kind === 'breaker') return room.racks.flatMap((r) => SIDES.flatMap((s) => [...Array(r.groups || 6).keys(), ...(r.groups === 1 ? [] : ['main'])].map((g) => `${r.id}/${s}/${g}`)));
    return kind === 'grid' ? ['grid'] : kind === 'room' ? ['room'] : [];
  }

  // ------------------------------------------------------------------ what the player is told
  /* level 1: machines are down or about to be. 2: something has lost its backup. 3: worth knowing. */
  function alerts(st, room) {
    const out = [], add = (level, id, target, title, fix, more) => out.push({ id, level, target, title, fix, ...more }), c = (s) => s[0].toUpperCase() + s.slice(1);
    if (!st.grid.up) {
      const none = st.gens.every((e) => e.state === 'none');
      if (st.over) add(1, 'grid', 'grid', 'Too much for the generators', `The batteries are filling the gap. ${st.gens.some((e) => e.state === 'none') ? 'Buy a second generator or switch' : 'Switch'} machines off.`, { seconds: Math.min(...SIDES.map((s) => st.feeds[s].left / st.over)) });
      else if (st.bus) add(2, 'grid', 'grid', 'Running on generators', 'The grid is out. Keep an eye on the fuel.');
      else add(1, 'grid', 'grid', 'Running on batteries', none ? 'The grid is out, and there is no generator to take over.' : 'The grid is out. Get a generator running before they are empty.', { seconds: Math.min(...SIDES.map((s) => st.feeds[s].left)) });
    }
    st.gens.forEach((e, i) => {
      if (e.bad) add(st.bus ? 2 : 1, 'gen' + i, String(i), `Generator ${i + 1} is broken`, 'Fit a new starter.'); else if (e.state === 'stuck') add(st.bus ? 2 : 1, 'gen' + i, String(i), `Generator ${i + 1} did not start`, 'Start it by hand.');
      if (e.state !== 'none' && e.fuel < .25) add(2, 'fuel' + i, String(i), `Generator ${i + 1} is low on fuel`, 'Refill the tank.');
    });
    for (const s of SIDES) {
      const f = st.feeds[s]; if (f.bad) add(2, 'ups' + s, s, `Feed ${s} is down`, 'Replace the failed power module.'); if (f.health < .5) add(3, 'batt' + s, s, `Feed ${s} batteries are worn out`, 'Replace them while the grid is up.');
    }
    for (const k of room.coolers) {
      const C = st.coolers[k.id]; if (!C) continue; const many = room.coolers.some((o) => o !== k && st.coolers[o.id] && st.coolers[o.id].kw > 0);
      if (C.fan) add(many ? 2 : 1, 'fan' + k.id, k.id, 'Air handler fan stopped', 'Switch the unit off, then replace the belt.'); if (C.comp) add(many ? 2 : 1, 'comp' + k.id, k.id, 'Air handler is blowing warm air', 'Switch the unit off, then repair the compressor.');
      if (C.clog >= .5) add(3, 'clog' + k.id, k.id, 'Air filter is clogged', 'Switch the unit off, then clean the filter.'); if (C.off) add(3, 'off' + k.id, k.id, 'Air handler is switched off', 'Switch it back on when you are done.');
    }
    if (st.heatwave) add(3, 'heatwave', 'room', 'Heatwave outside', 'The air handlers can remove less heat until it passes.');
    for (const r of room.racks) {
      const R = st.racks[r.id], name = (s, i) => (r.groups === 1 ? s : s + (i + 1)); if (!R) continue;
      for (const s of SIDES) { const F = R.feeds[s]; if (!F.on) add(1, `${r.id}/${s}/main`, `${r.id}/${s}/main`, `Main breaker ${s} is off`, 'Move some load away, let it cool, then reset it.', { rack: r.id }); F.g.forEach((b, i) => { if (!b.on) add(b.surge ? 1 : 2, `${r.id}/${s}/${i}`, `${r.id}/${s}/${i}`, b.surge ? `Breaker ${name(s, i)} tripped on a start-up surge` : `Breaker ${name(s, i)} is off`, b.surge && !R.seq ? 'Too many machines started at once. Set the rack to start them one by one, then reset the breaker.' : b.surge ? 'Reset it. The machines will start one by one.' : r.groups === 1 ? 'Take some load off this strip, let it cool, then reset it.' : 'Move a plug to another outlet group, let it cool, then reset it.', { rack: r.id, surge: !!b.surge }); }); }
      if (st.early) {
        if (st.trips) for (const s of SIDES) R.feeds[s].g.forEach((b, i) => { const left = tripIn(b.h, b.a, r.amps || BRANCH); if (b.on && left < 120) add(2, `near-${r.id}/${s}/${i}`, `${r.id}/${s}/${i}`, `Breaker ${name(s, i)} is about to open`, r.groups === 1 ? 'Take some load off this strip.' : 'Move a plug to another outlet group.', { rack: r.id, seconds: left }); });
        if (R.top > 30) add(2, 'warm-' + r.id, r.id, 'The top of this rack is getting warm', 'Fill the gaps and check the air handlers.', { rack: r.id });
      }
      for (const g of r.gear) {
        const u = st.units[g.id]; if (!u) continue; const m = (level, id, title, fix, more) => add(level, g.id + id, g.id, title, fix, { rack: r.id, ...more });
        if (u.state === 'dark') m(1, 'dark', 'No power', 'Check its cords, its power supplies and the breaker.'); if (u.state === 'hot') m(1, 'hot', 'Shut down by heat', 'Cool the front of the rack. It starts again by itself.');
        if (u.state === 'halt') m(1, 'halt', 'Will not start', 'It has no working memory. Fit some.');
        if (u.heat === 'slow') m(2, 'slow', 'Slowed down by heat', 'Fill the gaps in the rack and check the air handlers.'); if (u.lost) m(1, 'lost', 'Data lost', 'Replace the disks, then restore the backup.');
        if (u.array === 'rebuilding') m(3, 'rebuild', 'Rebuilding a disk', 'Leave the other disks alone until it is done.');
        for (const k of KINDS) u.parts[k].forEach((p, slot) => {
          if (p.s === 'dead') m(2, k + slot, `${c(NAME[k])} ${slot + 1} failed`, k === 'dimm' ? 'Switch the machine off, then swap it.' : 'Pull it out and fit a spare. The machine can stay on.', { kind: k, slot });
          else if (p.s === 'warn') m(3, k + slot, `${c(NAME[k])} ${slot + 1} is wearing out`, 'Swap it before it fails.', { kind: k, slot });
          else if (p.s === 'empty') m(k === 'disk' ? 2 : 3, k + slot, `${c(NAME[k])} slot ${slot + 1} is empty`, 'Fit a spare.', { kind: k, slot });
        });
      }
    }
    return out.sort((a, b) => a.level - b.level);
  }
  /* What this rack does if either feed goes away. single: machines that would go dark. seconds: until the breaker opens. */
  function forecast(st, room, rackId) {
    const r = room.racks.find((x) => x.id === rackId); if (!r) return null; const loads = [], single = [];
    for (const g of r.gear) { const u = unitFor(st, g); if (!u.on) continue; const cords = live(u, g); loads.push({ kw: g.watts / 1000 * fans(u.temp), cords }); if (new Set(cords.map((c) => c.side)).size < 2) single.push(g.id); }
    const f = failover(loads, r.amps); return { ...f, single, seconds: Math.min(tripIn(0, f.branch, r.amps || BRANCH), tripIn(0, f.phase, PHASE)) };
  }

  return { VOLTS, BRANCH, PHASE, SPEED, BATTERY, TILE, COOL_AIR, COOL_KW, amps, breaker, tripIn, together, flow, failover, need, air, ease, fans, health, outage, supplied, nines,
    BATTERIES, GEN_KW, ask, TUNE, KINDS, NAME, WHY, create, step, act, forget, alerts, forecast, openFaults, targets, gearOf, unit: (st, id) => st.units[id] || null, rack: (st, id) => st.racks[id] || null, faults: { list, get: (id) => list.find((f) => f.id === id) } };
})();
if (typeof module !== 'undefined') module.exports = PLANT;
if (typeof window !== 'undefined') window.PLANT = PLANT;

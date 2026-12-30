const test = require('node:test'), ok = require('node:assert'), P = require('../src/plant.js');
const QUIET = { faultRate: 0, outages: 0 };
/* one rack of dual-corded servers and two air handlers, unless told otherwise */
const server = (id, u, extra) => ({ id, u, h: 1, watts: 450, cords: [{ side: 'A', group: u % 6 }, { side: 'B', group: u % 6 }], parts: { disk: 8, fan: 6, psu: 2, dimm: 8 }, raid: 'raid5', ...extra });
const makeRoom = (n = 10, extra = {}) => ({
  racks: [{ id: 'r1', x: 0, y: 0, units: 42, openU: 0, gear: Array.from({ length: n }, (_, i) => server('s' + i, i + 1, extra)) }],
  coolers: [{ id: 'c1', x: -3, y: 0 }, { id: 'c2', x: 3, y: 0 }],
});
const run = (st, room, secs, tune = QUIET, dt = .25) => { const ev = []; for (let t = 0; t < secs - 1e-9; t += dt) ev.push(...P.step(st, room, dt, tune)); return ev; };
const start = (room, secs = 60) => { const st = P.create(7); run(st, room, secs); return st; };
const types = (ev) => ev.map((e) => e.type);
const fault = (id) => P.faults.list.find((f) => f.id === id);

test('a healthy room stays up and quiet', () => {
  const room = makeRoom(), st = P.create(7); run(st, room, 60); const ev = run(st, room, 300);
  ok.deepEqual(types(ev), []);
  for (const g of room.racks[0].gear) ok.equal(P.unit(st, g.id).state, 'on');
  ok.deepEqual(P.alerts(st, room), []);
});

test('the state survives a save as plain JSON', () => {
  const room = makeRoom(), a = start(room), b = JSON.parse(JSON.stringify(a)), t = { faultRate: 40, outages: 5 };
  ok.deepEqual(run(a, room, 60, t), run(b, room, 60, t)); ok.deepEqual(a, b);
});

// ---- power path
test('losing the grid is carried by batteries until a generator takes over', () => {
  const room = makeRoom(), st = start(room); fault('grid').start(st, room); const ev = run(st, room, 30);
  ok.ok(types(ev).includes('grid-lost') && types(ev).includes('generator-on'), types(ev).join());
  ok.equal(P.unit(st, 's0').state, 'on'); ok.ok(st.gens.some((g) => g.state === 'on'));
  fault('grid').stop(st, room); ok.ok(types(run(st, room, 30)).includes('grid-back'));
  ok.ok(st.gens.every((g) => g.state !== 'on'));
});
test('with no generator the batteries run flat and the machines go dark', () => {
  const room = makeRoom(), st = start(room); st.gens.forEach((g, i) => fault('generator').start(st, room, String(i)));
  fault('grid').start(st, room); run(st, room, 20); ok.equal(P.unit(st, 's0').state, 'on');
  const ev = run(st, room, 1200, { ...QUIET, heat: false }); ok.ok(types(ev).includes('battery-empty')); ok.equal(P.unit(st, 's0').state, 'dark');
});
test('a lighter load makes the batteries last longer', () => {
  const life = (n) => { const room = makeRoom(n), st = start(room); st.gens.forEach((g, i) => fault('generator').start(st, room, String(i))); fault('grid').start(st, room);
    let t = 0; while (t < 4000 && !st.feeds.A.flat) { P.step(st, room, .5, { ...QUIET, heat: false }); t += .5; } return t; };
  ok.ok(life(4) > life(12) * 2);
});
test('one feed failing moves its load to the other', () => {
  const room = makeRoom(), st = start(room); const before = P.rack(st, 'r1').feeds.B.kw;
  fault('ups').start(st, room, 'A'); run(st, room, 5);
  const after = P.rack(st, 'r1').feeds; ok.equal(after.A.kw, 0); ok.ok(after.B.kw > before * 1.9); ok.equal(P.unit(st, 's0').state, 'on');
});
test('an overloaded outlet group trips, and will not reset until it cools', () => {
  const room = makeRoom(6); room.racks[0].gear.forEach((g) => { g.watts = 800; g.cords = [{ side: 'A', group: 0 }]; });
  const st = P.create(7), ev = []; while (st.time < 60 && !types(ev).includes('breaker-tripped')) ev.push(...run(st, room, 1)); const e = ev.find((x) => x.type === 'breaker-tripped');
  ok.ok(e); ok.equal(e.target, 'r1/A/0'); ok.equal(P.unit(st, 's0').state, 'dark');
  const hot = P.act(st, room, { do: 'reset-breaker', target: 'r1/A/0' }); ok.equal(hot.ok, false); ok.equal(hot.why, 'hot');
  run(st, room, 60); ok.equal(P.act(st, room, { do: 'reset-breaker', target: 'r1/A/0' }).ok, true);
});
test('easy mode never trips a breaker', () => {
  const room = makeRoom(6); room.racks[0].gear.forEach((g) => { g.watts = 800; g.cords = [{ side: 'A', group: 0 }]; });
  ok.ok(!types(run(P.create(7), room, 90, { ...QUIET, breakers: false })).includes('breaker-tripped'));
});
test('a dark machine boots by itself when power returns', () => {
  const room = makeRoom(3, { cords: [{ side: 'A', group: 0 }] }), st = start(room);
  fault('breaker').start(st, room, 'r1/A/0'); run(st, room, 30); ok.equal(P.unit(st, 's0').state, 'dark');
  ok.ok(P.act(st, room, { do: 'reset-breaker', target: 'r1/A/0' }).ok); run(st, room, 1); ok.equal(P.unit(st, 's0').state, 'boot');
  run(st, room, 40); ok.equal(P.unit(st, 's0').state, 'on');
});

// ---- cooling
test('open rack units let hot air round to the front', () => {
  const shut = makeRoom(20), open = makeRoom(20); open.racks[0].openU = 20; const a = start(shut, 200), b = start(open, 200);
  ok.ok(P.rack(b, 'r1').top > P.rack(a, 'r1').top + 2); ok.ok(P.rack(a, 'r1').top < 24);
});
test('containment removes most of that leak', () => {
  const a = makeRoom(20), b = makeRoom(20); a.racks[0].openU = b.racks[0].openU = 20; b.racks[0].contained = true;
  ok.ok(P.rack(start(b, 200), 'r1').top < P.rack(start(a, 200), 'r1').top - 1);
});
test('losing all cooling slows machines down, then shuts them off', () => {
  const room = makeRoom(20), st = start(room, 100); for (const c of ['c1', 'c2']) fault('cooler-fan').start(st, room, c);
  const seen = types(run(st, room, 900)); ok.ok(seen.includes('machine-hot')); ok.ok(seen.includes('machine-overheated'));
  ok.ok(seen.indexOf('machine-hot') < seen.indexOf('machine-overheated'));
});
test('one of two air handlers is enough for a small room', () => {
  const room = makeRoom(10), st = start(room, 100); fault('cooler-compressor').start(st, room, 'c1'); run(st, room, 600);
  ok.ok(P.rack(st, 'r1').top < 27, P.rack(st, 'r1').top); ok.equal(P.unit(st, 's0').state, 'on');
});
test('the nearer rack gets more of a cooler that cannot feed both', () => {
  const room = makeRoom(40); room.racks.push({ ...makeRoom(40).racks[0], id: 'r2', x: 12, gear: makeRoom(40).racks[0].gear.map((g) => ({ ...g, id: 'z' + g.id })) });
  room.coolers = [{ id: 'c1', x: -2, y: 0 }]; const st = start(room, 100); ok.ok(P.rack(st, 'r1').air > P.rack(st, 'r2').air * 1.3);
});
test('air handlers stop with the grid, because batteries do not feed them', () => {
  const room = makeRoom(), st = start(room); fault('grid').start(st, room); run(st, room, 5); ok.equal(st.coolers.c1.run, 0);
  run(st, room, 60); ok.equal(st.coolers.c1.run, 1);
});
test('a clogged filter cuts airflow, and cleaning it needs the unit off', () => {
  const room = makeRoom(), st = start(room); fault('filter').start(st, room, 'c1', 1); run(st, room, 1); ok.ok(st.coolers.c1.flow < 5000);
  ok.equal(P.act(st, room, { do: 'clean-filter', target: 'c1' }).why, 'running');
  P.act(st, room, { do: 'power', target: 'c1', on: false }); ok.ok(P.act(st, room, { do: 'clean-filter', target: 'c1' }).ok);
  P.act(st, room, { do: 'power', target: 'c1', on: true }); run(st, room, 30); ok.ok(st.coolers.c1.flow > 7000);
});

// ---- parts
const swap = (st, room, id, kind, i) => { const a = P.act(st, room, { do: 'pull', target: id, kind, slot: i }); ok.ok(a.ok, a.why); const b = P.act(st, room, { do: 'insert', target: id, kind, slot: i }); ok.ok(b.ok, b.why); };
test('one dead disk degrades the array, and a new one rebuilds it', () => {
  const room = makeRoom(), st = start(room); fault('disk').start(st, room, 's0'); const i = P.unit(st, 's0').parts.disk.findIndex((d) => d.s === 'dead'); ok.ok(i >= 0);
  ok.equal(P.unit(st, 's0').array, 'degraded'); swap(st, room, 's0', 'disk', i); ok.equal(P.unit(st, 's0').array, 'rebuilding');
  ok.ok(types(run(st, room, 200)).includes('rebuilt')); ok.equal(P.unit(st, 's0').array, 'ok');
});
test('pulling a second disk from raid5 loses the data, and a restore brings it back', () => {
  const room = makeRoom(), st = start(room); P.act(st, room, { do: 'pull', target: 's0', kind: 'disk', slot: 0 }); ok.equal(P.unit(st, 's0').state, 'on');
  P.act(st, room, { do: 'pull', target: 's0', kind: 'disk', slot: 1 }); ok.ok(types(run(st, room, 1)).includes('data-lost')); ok.equal(P.unit(st, 's0').state, 'lost');
  ok.equal(P.act(st, room, { do: 'restore', target: 's0' }).why, 'disks');
  for (const slot of [0, 1]) P.act(st, room, { do: 'insert', target: 's0', kind: 'disk', slot });
  ok.ok(P.act(st, room, { do: 'restore', target: 's0' }).ok); run(st, room, 200); ok.equal(P.unit(st, 's0').state, 'on');
});
test('raid6 survives two dead disks', () => {
  const room = makeRoom(2, { raid: 'raid6' }), st = start(room); for (const slot of [0, 1]) P.act(st, room, { do: 'pull', target: 's0', kind: 'disk', slot }); run(st, room, 2);
  ok.equal(P.unit(st, 's0').state, 'on');
});
test('a dead power supply puts everything on the other cord', () => {
  const room = makeRoom(1), st = start(room); fault('psu').start(st, room, 's0'); run(st, room, 1); const f = P.rack(st, 'r1').feeds;
  ok.ok((f.A.kw === 0) !== (f.B.kw === 0)); ok.equal(P.unit(st, 's0').state, 'on');
  const i = P.unit(st, 's0').parts.psu.findIndex((p) => p.s === 'dead'); swap(st, room, 's0', 'psu', i); run(st, room, 1); ok.ok(P.rack(st, 'r1').feeds.A.kw > 0 && P.rack(st, 'r1').feeds.B.kw > 0);
});
test('memory can only be swapped with the machine off', () => {
  const room = makeRoom(1), st = start(room); ok.equal(P.act(st, room, { do: 'pull', target: 's0', kind: 'dimm', slot: 0 }).why, 'running');
  P.act(st, room, { do: 'power', target: 's0', on: false }); run(st, room, 1); ok.equal(P.unit(st, 's0').state, 'off'); swap(st, room, 's0', 'dimm', 0);
});
test('dead fans make a machine hotter', () => {
  const room = makeRoom(2), st = start(room); for (let i = 0; i < 3; i++) fault('fan').start(st, room, 's0'); run(st, room, 5);
  ok.ok(P.unit(st, 's0').temp > P.unit(st, 's1').temp + 5);
});
test('a pulled part goes to the tray and the same one can go back', () => {
  const room = makeRoom(1), st = start(room); P.act(st, room, { do: 'pull', target: 's0', kind: 'fan', slot: 2 }); ok.equal(st.tray.length, 1); const id = st.tray[0].id, spare = st.spares.fan;
  ok.ok(P.act(st, room, { do: 'insert', target: 's0', kind: 'fan', slot: 2, part: id }).ok); ok.equal(st.tray.length, 0); ok.equal(st.spares.fan, spare);
  ok.equal(P.act(st, room, { do: 'insert', target: 's0', kind: 'fan', slot: 2 }).why, 'full');
});
test('spares run out', () => {
  const room = makeRoom(1), st = start(room); st.spares.disk = 0; P.act(st, room, { do: 'pull', target: 's0', kind: 'disk', slot: 0 });
  ok.equal(P.act(st, room, { do: 'insert', target: 's0', kind: 'disk', slot: 0 }).why, 'no-spare');
  ok.ok(P.act(st, room, { do: 'order', kind: 'disk', count: 2 }).ok); run(st, room, 60); ok.equal(st.spares.disk, 2);
});

// ---- random wear
test('parts fail more often when hot, and never at rate 0', () => {
  const count = (tune, warm) => { const room = makeRoom(20), st = P.create(7); room.setpoint = warm; run(st, room, 60); return types(run(st, room, 400, { throttle: false, breakers: false, outages: 0, ...tune }, .5)).filter((t) => /-(dead|failed)$/.test(t)).length; };
  const cool = count({ faultRate: 6 }, 20), hot = count({ faultRate: 6 }, 34); ok.ok(cool > 5, cool); ok.ok(hot > cool * 1.4, `${hot} ${cool}`); ok.equal(count({ faultRate: 0 }, 34), 0);
});
test('with early warning, parts always complain before they die', () => {
  const room = makeRoom(20), st = start(room, 10), warned = new Set(); let died = 0;
  for (const e of run(st, room, 1500, { faultRate: 4, outages: 0, warnEarly: true }, .5)) { const k = [e.target, e.kind, e.slot].join(); if (e.type === 'part-warning') warned.add(k); if (e.type === 'part-dead') { died++; ok.ok(warned.has(k), k); } }
  ok.ok(died > 3, died);
});
test('auto repair fixes parts without the player', () => {
  const room = makeRoom(2), st = start(room); fault('disk').start(st, room, 's0'); run(st, room, 300, { ...QUIET, autoRepair: 20 }); ok.equal(P.unit(st, 's0').array, 'ok');
});

// ---- what other threads build on
test('every fault can be started and stopped, and shows up as an alert', () => {
  for (const f of P.faults.list) {
    const room = makeRoom(3), st = start(room), id = P.targets(st, room, f.target)[0]; ok.equal(f.active(st, id), false, f.id); f.start(st, room, id, 1); run(st, room, 2); ok.equal(f.active(st, id), true, f.id);
    const a = P.alerts(st, room); ok.ok(a.length, f.id); for (const x of a) ok.ok(x.id && x.title && x.fix && [1, 2, 3].includes(x.level), f.id);
    f.stop(st, room, id); ok.equal(f.active(st, id), false, f.id); run(st, room, 200); ok.deepEqual(P.alerts(st, room), [], f.id);
  }
});
test('failover forecast names the breaker that would trip', () => {
  const room = makeRoom(12); room.racks[0].gear.forEach((g) => g.cords.forEach((c) => { c.group = 0; })); const st = start(room, 5), f = P.forecast(st, room, 'r1');
  ok.equal(f.ok, false); ok.equal(f.where.group, 0); ok.ok(P.forecast(start(makeRoom(6)), makeRoom(6), 'r1').ok);
});
test('machines added or removed while running do not break anything', () => {
  const room = makeRoom(3), st = start(room); room.racks[0].gear.pop(); room.racks.push({ id: 'r9', x: 2, y: 0, units: 42, openU: 42, gear: [] }); room.racks[0].gear.push({ id: 'sw', u: 40, h: 1, watts: 60, cords: [{ side: 'A', group: 1 }] });
  run(st, room, 60); ok.equal(P.unit(st, 'sw').state, 'on'); ok.equal(P.rack(st, 'r9').feeds.A.kw, 0); P.step(P.create(1), { racks: [], coolers: [] }, 1, {});
});
test('one long step ends where many short ones do', () => {
  const a = makeRoom(), x = start(a), y = JSON.parse(JSON.stringify(x)); fault('cooler-fan').start(x, a, 'c1'); fault('cooler-fan').start(y, a, 'c1');
  P.step(x, a, 60, QUIET); run(y, a, 60); ok.ok(Math.abs(P.rack(x, 'r1').top - P.rack(y, 'r1').top) < .5);
});

// ---- asked for by the modes thread
test('a fault can be aimed at one slot', () => {
  const room = makeRoom(2), st = start(room); fault('disk').start(st, room, 's1', 1, 5); ok.equal(P.unit(st, 's1').parts.disk[5].s, 'dead');
});
test('genFail 1 means no generator starts, and a hand start gets one going', () => {
  const room = makeRoom(), st = start(room); fault('grid').start(st, room); const ev = run(st, room, 30, { ...QUIET, genFail: 1 });
  ok.ok(types(ev).includes('generator-stuck')); ok.ok(st.gens.every((g) => g.state === 'stuck'));
  ok.ok(P.act(st, room, { do: 'start-generator', target: '0' }).ok); run(st, room, 20, { ...QUIET, genFail: 1 }); ok.equal(st.gens[0].state, 'on');
});
test('maxFaults caps how much is broken at once', () => {
  const room = makeRoom(20), st = start(room, 10); let most = 0;
  for (let t = 0; t < 2000; t++) { P.step(st, room, .5, { faultRate: 20, outages: 0, maxFaults: 2 }); most = Math.max(most, P.openFaults(st, room)); } ok.equal(most, 2);
});
test('spares false never runs out', () => {
  const room = makeRoom(1), st = start(room), t = { ...QUIET, spares: false }; st.spares.disk = 0; run(st, room, 1, t);
  P.act(st, room, { do: 'pull', target: 's0', kind: 'disk', slot: 0 }); ok.ok(P.act(st, room, { do: 'insert', target: 's0', kind: 'disk', slot: 0 }).ok);
});
test('throttle false keeps machines running in any heat', () => {
  const room = makeRoom(20), st = start(room); for (const c of ['c1', 'c2']) fault('cooler-fan').start(st, room, c); const ev = types(run(st, room, 900, { ...QUIET, throttle: false }));
  ok.ok(P.rack(st, 'r1').top > 40); ok.ok(!ev.includes('machine-overheated')); ok.equal(P.unit(st, 's0').state, 'on');
});
test('early warning names a breaker before it opens and a rack before it slows down', () => {
  const room = makeRoom(6); room.racks[0].gear.forEach((g) => { g.watts = 700; g.cords = [{ side: 'A', group: 0 }]; }); room.setpoint = 33;
  const look = (tune) => { const st = P.create(7); run(st, room, 15, { ...QUIET, ...tune }); return [st, P.alerts(st, room)]; };
  const [st, a] = look({ warnEarly: true }); ok.equal(st.racks.r1.feeds.A.g[0].on, true); const b = a.find((x) => x.id === 'near-r1/A/0'); ok.ok(b && b.seconds > 0); ok.ok(a.some((x) => x.id === 'warm-r1'));
  ok.ok(!look({})[1].some((x) => /^(near|warm)-/.test(x.id))); ok.ok(!look({ warnEarly: true, breakers: false })[1].some((x) => /^near-/.test(x.id)));
});
test('a breaker can be opened by hand', () => { const room = makeRoom(2), st = start(room); ok.ok(P.act(st, room, { do: 'open-breaker', target: 'r1/A/1' }).ok); run(st, room, 1); ok.equal(P.rack(st, 'r1').feeds.A.g[1].a, 0); ok.equal(P.unit(st, 's0').state, 'on'); ok.equal(P.act(st, room, { do: 'open-breaker', target: 'r1/A/1' }).why, 'off'); });
test('a rack without a vent tile in front runs warmer, and so does one behind another', () => {
  const top = (extra) => { const room = makeRoom(12); Object.assign(room.racks[0], extra); return P.rack(start(room, 200), 'r1').top; };
  ok.ok(top({ tiles: 2 }) < 24); ok.ok(top({ tiles: 0 }) > 27 && top({ tiles: 0 }) < 36, top({ tiles: 0 })); ok.ok(top({ tiles: 2, breath: .2 }) > top({ tiles: 2 }) + 2);
});
test('a power supply without a cord does nothing', () => { const room = makeRoom(1, { cords: [null, { side: 'B', group: 0 }] }), st = start(room); ok.equal(P.rack(st, 'r1').feeds.A.kw, 0); ok.equal(P.unit(st, 's0').state, 'on'); ok.deepEqual(P.forecast(st, room, 'r1').single, ['s0']); });
test('a strip with one breaker is named after its feed', () => { const room = makeRoom(2); room.racks[0].groups = 1; for (const g of room.racks[0].gear) g.cords.forEach((c) => { c.group = 0; }); const st = start(room); ok.deepEqual(P.targets(st, room, 'breaker'), ['r1/A/0', 'r1/B/0']); fault('breaker').start(st, room, 'r1/A/0'); ok.equal(P.alerts(st, room)[0].title, 'Breaker A is off'); });
test('a rack can have smaller breakers', () => { const trips = (amps) => { const room = makeRoom(6, { cords: [{ side: 'A', group: 0 }] }); room.racks[0].amps = amps; const st = start(room, 100); return [st.racks.r1.feeds.A.g[0].on, P.forecast(st, room, 'r1').ok]; }; ok.equal(trips(16)[0], true); ok.equal(trips(10)[0], false); });
test('fix mends a whole machine or air handler at once, as far as the spares go', () => {
  const room = makeRoom(2), st = start(room); for (const k of ['disk', 'disk', 'dimm', 'fan']) fault(k).start(st, room, 's0'); run(st, room, 1); ok.equal(P.unit(st, 's0').array, 'lost');
  ok.ok(P.act(st, room, { do: 'fix', target: 's0' }).ok); run(st, room, 200); ok.equal(P.unit(st, 's0').state, 'on'); ok.deepEqual(P.alerts(st, room), []); ok.equal(st.spares.disk, 2); ok.equal(P.act(st, room, { do: 'fix', target: 's0' }).why, 'fine');
  st.spares.disk = 0; fault('disk').start(st, room, 's1'); ok.equal(P.act(st, room, { do: 'fix', target: 's1' }).why, 'no-spare');
  fault('cooler-fan').start(st, room, 'c1'); fault('filter').start(st, room, 'c1'); ok.ok(P.act(st, room, { do: 'fix', target: 'c1' }).ok); run(st, room, 30); ok.ok(st.coolers.c1.flow > 7000);
});

test('a mode can make machines start sooner', () => {
  const upAfter = (tune) => { const room = makeRoom(1), st = P.create(7); for (let t = 0; t < 60; t += .25) { P.step(st, room, .25, { ...QUIET, ...tune }); if (P.unit(st, 's0').state === 'on') return t; } };
  ok.ok(Math.abs(upAfter({}) - 12) < 1, 'twelve seconds as it stands'); ok.ok(upAfter({ boot: 5 }) <= 1.5);
});

// ---- starting up again after everything went dark
const strip = (n, extra) => ({ racks: [{ id: 'r1', x: 0, y: 0, units: 42, openU: 0, groups: 1, gear: Array.from({ length: n }, (_, i) => ({ ...server('s' + i, i + 1), watts: 200, cords: [{ side: 'A', group: 0 }, { side: 'B', group: 0 }], ...extra })) }], coolers: [{ id: 'c1', x: -3, y: 0 }, { id: 'c2', x: 3, y: 0 }] });
const blackout = (st, room) => { for (const s of ['A', 'B']) st.feeds[s].bad = true; run(st, room, 2); ok.equal(P.unit(st, 's0').state, 'dark'); for (const s of ['A', 'B']) st.feeds[s].bad = false; };
const breakers = (st) => ['A', 'B'].map((s) => st.racks.r1.feeds[s].g[0]);
const allOn = (st, room) => room.racks[0].gear.every((g) => P.unit(st, g.id).state === 'on');

test('a full rack that starts all at once trips its breakers on the surge, and says so', () => {
  const room = strip(10), st = start(room); ok.ok(allOn(st, room), 'putting a rack together is not a restart'); blackout(st, room);
  const ev = run(st, room, 5).filter((e) => e.type === 'breaker-tripped'); ok.equal(ev.length, 2); ok.equal(ev[0].surge, true); ok.equal(P.unit(st, 's0').state, 'dark');
  const a = P.alerts(st, room)[0]; ok.equal(a.surge, true, 'the cause comes before the machines it stopped'); ok.match(a.fix, /one by one/);
  for (const s of ['A', 'B']) ok.ok(P.act(st, room, { do: 'reset-breaker', target: `r1/${s}/0` }).ok); run(st, room, 2); ok.ok(breakers(st).every((b) => !b.on), 'resetting alone does not help');
});
test('a few machines can start together', () => { ok.equal(P.together(16), 5); ok.equal(P.together(10), 3); const room = strip(5), st = start(room); blackout(st, room); run(st, room, 30); ok.ok(allOn(st, room)); });
test('a rack that starts one by one comes back by itself, network first', () => {
  const room = strip(10); room.racks[0].gear[9].first = 0; const st = start(room); ok.ok(P.act(st, room, { do: 'sequence', target: 'r1', on: true }).ok); blackout(st, room); run(st, room, 1);
  ok.equal(P.unit(st, 's9').state, 'boot'); ok.equal(P.unit(st, 's5').state, 'wait'); const ev = run(st, room, 40); ok.ok(!types(ev).includes('breaker-tripped')); ok.ok(allOn(st, room));
});
test('starting one by one also rescues a rack that already tripped', () => {
  const room = strip(10), st = start(room); blackout(st, room); run(st, room, 5); P.act(st, room, { do: 'sequence', target: 'r1', on: true });
  for (const s of ['A', 'B']) ok.ok(P.act(st, room, { do: 'reset-breaker', target: `r1/${s}/0` }).ok); run(st, room, 40); ok.ok(allOn(st, room)); ok.deepEqual(P.alerts(st, room), []);
});
test('no surge trips when a mode turns breakers off', () => { const room = strip(10), st = start(room); blackout(st, room); run(st, room, 30, { ...QUIET, breakers: false }); ok.ok(allOn(st, room)); });

// ---- a room that starts without backup power
const bare = (n, secs = 30) => { const room = strip(n), st = P.create(7, 'bare'); run(st, room, secs); return { room, st }; };
const lasts = (st, room, secs, tune = QUIET) => { fault('grid').start(st, room); for (let t = 0; t < secs; t += .5) { run(st, room, .5, tune); if (P.unit(st, 's0').state !== 'on') return t; } return Infinity; };
test('a bare room has no generators, and a small one lives a minute on its batteries', () => {
  const { room, st } = bare(4); ok.deepEqual(P.targets(st, room, 'generator'), []); ok.equal(fault('generator').start(st, room, '0'), false); ok.equal(P.act(st, room, { do: 'refuel', target: '0' }).ok, false);
  const t = lasts(st, room, 300); ok.ok(t >= 60 && t < 200, `${t}`); ok.ok(st.gens.every((g) => g.state === 'none')); ok.match(P.alerts(st, room).find((a) => a.id === 'grid').fix, /no generator/i);
});
test('bigger batteries last longer, and there are two sizes to grow into', () => {
  const time = (size) => { const { room, st } = bare(10); for (let i = 1; i < size; i++) for (const s of ['A', 'B']) ok.ok(P.act(st, room, { do: 'buy-battery', target: s }).ok); run(st, room, 1); const said = st.feeds.A.left, t = lasts(st, room, 900, { ...QUIET, heat: false }); /* hot machines slow down and draw less, which stretches a battery */ ok.ok(Math.abs(t - said) < said * .15 + 2, `the card said ${said}, it was ${t}`); return t; };
  const [a, b, c] = [1, 2, 3].map(time); ok.ok(a < 60, `${a}`); ok.ok(b > a * 2 && c > b * 2, `${a} ${b} ${c}`); const { room, st } = bare(1); for (let i = 0; i < 2; i++) P.act(st, room, { do: 'buy-battery', target: 'A' }); ok.equal(P.act(st, room, { do: 'buy-battery', target: 'A' }).why, 'biggest');
});
test('a bought generator takes over, and can be sold when it is not needed', () => {
  const { room, st } = bare(8); ok.ok(P.act(st, room, { do: 'buy-generator', target: '0' }).ok); ok.equal(P.act(st, room, { do: 'buy-generator', target: '0' }).ok, false); ok.equal(lasts(st, room, 200), Infinity);
  ok.equal(P.act(st, room, { do: 'sell-generator', target: '0' }).why, 'carrying'); fault('grid').stop(st, room); run(st, room, 1); ok.ok(P.act(st, room, { do: 'sell-generator', target: '0' }).ok); ok.equal(st.gens[0].state, 'none');
});
test('a big room is too much for one generator, and fine on two', () => {
  const go = (gens) => { const { room, st } = bare(1); room.racks[0].gear = strip(10, { watts: 1000 }).racks[0].gear; room.racks[0].amps = 99; run(st, room, 30); for (let i = 0; i < gens; i++) P.act(st, room, { do: 'buy-generator', target: String(i) }); for (const s of ['A', 'B']) for (let i = 0; i < 2; i++) P.act(st, room, { do: 'buy-battery', target: s }); return { room, st, t: lasts(st, room, 400) }; };
  const one = go(1); ok.ok(one.t < 400, 'the batteries fill the gap until they are empty'); ok.ok(P.alerts(one.st, one.room).some((a) => /too much/i.test(a.title)));
  for (let i = 0; i < 100; i++) { run(one.st, one.room, .5); ok.equal(one.st.feeds.A.on, false, 'it does not flicker'); }
  P.act(one.st, one.room, { do: 'buy-generator', target: '1' }); run(one.st, one.room, 12); ok.equal(one.st.feeds.A.on, true, 'a second one saves it'); ok.equal(go(2).t, Infinity);
});
test('a room from before keeps what it had', () => { const room = makeRoom(), st = JSON.parse(JSON.stringify(start(room))); ok.equal(P.targets(st, room, 'generator').length, 2); ok.equal(P.act(st, room, { do: 'buy-battery', target: 'A' }).why, 'biggest'); ok.equal(P.act(st, room, { do: 'sell-generator', target: '0' }).why, 'fixed'); });

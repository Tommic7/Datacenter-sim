const test = require('node:test'), assert = require('node:assert'), fs = require('fs'), path = require('path');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js');
const plant = fs.existsSync(path.join(__dirname, '../src/plant-game.js')); if (plant) { globalThis.PLANT = require('../src/plant.js'); require('../src/plant-game.js'); }
const S = require('../src/sound.js'), needsPlant = { skip: plant ? false : 'needs power, cooling and breakdowns' };
const run = (s) => { for (let i = 0; i < s * 10; i++) DC.step(0.1); };
const start = () => { DC.setRules({ customers: false, faultRate: 0, outages: 0 }); DC.newGame(); const r = DC.state.racks[0], find = (k) => DC.state.devices.find((d) => d.kind === k), sw = find('switch'), sv = find('compute'); for (const d of [sw, sv]) { DC.act.mount(d.id, r.id); DC.act.cableUp(d.id); DC.act.power(d.id, true); } run(plant ? 40 : 6); return { r, sw, sv }; };
const heard = (type, id) => S.mix().filter((s) => s.type === type && (!id || s.id === id)), fault = (name, target, sev = 1, slot) => PLANT.faults.get(name).start(DC.plant.st, DC.plant.room(), target, sev, slot);

test('every raw sound is clean: no gaps, no clipping, no click where a loop closes', () => {
  for (const [name, make] of Object.entries({ ...S.LOOPS, ...S.SHOTS })) {
    const x = make(); let peak = 0, jump = 0; for (let i = 1; i < x.length; i++) { assert.ok(Number.isFinite(x[i]), name); peak = Math.max(peak, Math.abs(x[i])); jump = Math.max(jump, Math.abs(x[i] - x[i - 1])); }
    assert.ok(peak > 0.1 && peak <= 1, `${name} ${peak}`); if (S.LOOPS[name]) assert.ok(Math.abs(x[0] - x[x.length - 1]) <= jump * 1.01, name); else assert.ok(Math.abs(x[x.length - 1]) < 0.02, name);
  }
});
test('running machines hum, and cutting both feeds leaves silence', () => {
  const { sv } = start(); assert.equal(heard('fan', sv.id).length, 1); assert.deepEqual(S.mix().filter((s) => s.odd), []);
  if (plant) { fault('grid', 'grid', 1); for (const f of ['A', 'B']) DC.plant.st.feeds[f].batt = 0; for (const g of DC.plant.st.gens) g.bad = true; } else for (const f of ['A', 'B']) DC.state.feeds[f].up = false;
  run(12); assert.deepEqual(S.mix(), [], 'nothing at all');
});
test('switching a machine off lets its fans run down', () => { const { sv } = start(); const v = S.speed[sv.id]; assert.ok(v > 0.3 && v < 0.7, `${v}`); DC.act.power(sv.id, false); run(0.4); assert.ok(S.speed[sv.id] < v && S.speed[sv.id] > 0); run(5); assert.equal(heard('fan', sv.id).length, 0); });
test('a full room stays within a few voices', () => { const { r } = start(); for (let i = 5; i < 23; i++) { const d = DC.place.device('compute', { rack: r.id, slot: i }); S.speed[d.id] = 0.5; } assert.ok(S.mix().length <= 23); assert.equal(S.mix().filter((s) => s.type === 'fan').length, 9); });

test('fans speed up with heat, and get louder and higher', needsPlant, () => { const { sv, r } = start(), a = heard('fan', sv.id)[0]; const R = DC.plant.st.racks[r.id]; for (let i = 0; i < 200; i++) { R.bottom = R.top = 34; DC.step(0.1); } const b = heard('fan', sv.id)[0]; assert.ok(b.rate > a.rate * 1.4 && b.g > a.g * 2, `${a.rate} ${b.rate} ${a.g} ${b.g}`); assert.ok(DC.running(sv)); });
test('fans run flat out while a machine starts', needsPlant, () => { const { sv } = start(); DC.act.power(sv.id, false); run(5); DC.act.power(sv.id, true); run(5); assert.ok(S.speed[sv.id] > 0.95); assert.match(S.words(sv.id).join(), /starts/); run(30); assert.ok(S.speed[sv.id] < 0.7); });
test('a worn fan rattles, louder towards the end, and stops when it dies', needsPlant, () => {
  const { sv, r } = start(); fault('fan', sv.id, 0.1, 2); run(1); const a = heard('rattle', sv.id)[0]; assert.ok(a && a.odd); assert.deepEqual(S.words(sv.id), ['a rattling fan']); assert.deepEqual(S.words(r.id), ['a rattling fan'], 'the rack says so too');
  DC.plant.st.units[sv.id].parts.fan[2].t = 5; assert.ok(heard('rattle', sv.id)[0].g > a.g * 1.2); run(8); assert.equal(heard('rattle').length, 0); assert.ok(heard('fan', sv.id)[0].v > 0.55, 'the others work harder');
});
test('each kind of failing part has its own sound', needsPlant, () => { const { sv } = start(); fault('disk', sv.id, 0.1); fault('psu', sv.id, 0.1); run(0.5); assert.equal(heard('click', sv.id).length, 1); assert.equal(heard('whine', sv.id).length, 1); DC.act.power(sv.id, false); run(0.5); assert.equal(S.mix().filter((s) => s.id === sv.id && s.odd).length, 0, 'not while it is off'); });
test('air handlers: a dead fan leaves the hum, a dead compressor leaves the air', needsPlant, () => { start(); assert.equal(heard('air').length, 2); fault('cooler-fan', 'c1'); fault('cooler-compressor', 'c2'); run(0.5); assert.deepEqual(heard('air').map((s) => s.id), ['c2']); assert.deepEqual(heard('compressor').map((s) => s.id), ['c1']); fault('filter', 'c2', 1); run(0.5); assert.equal(heard('whistle', 'c2').length, 1); });
test('a power cut: the air stops, the batteries beep, a generator cranks and then runs', needsPlant, () => { start(); fault('grid', 'grid', 1); run(1); assert.equal(heard('air').length, 0); assert.equal(heard('battery').length, 2); assert.equal(heard('crank').length, 2); assert.ok(heard('fan').length); run(12); assert.equal(heard('battery').length, 0); assert.ok(heard('diesel').length); });
test('an overloaded breaker buzzes before it opens', needsPlant, () => { const { r } = start(), strip = DC.strip(r.id, 'A'), b = DC.plant.st.racks[r.id].feeds.A.g[0]; assert.equal(heard('buzz').length, 0); b.a = 24; b.h = 1; assert.equal(heard('buzz', strip.id).length, 1); });

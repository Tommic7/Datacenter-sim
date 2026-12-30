const test = require('node:test'), assert = require('node:assert');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js'); require('../src/rhythm.js'); globalThis.PLANT = require('../src/plant.js'); const G = require('../src/plant-game.js'); const A = require('../src/auto.js');
const run = (seconds) => { for (let i = 0; i < seconds * 10; i++) DC.step(0.1); };
/* one rack, a switch and n servers, all running, with customers on the first ones */
function room(n = 4, customers = [{ who: 'The town library', compute: 8, storage: 0 }], rules = {}) {
  DC.unlocked = undefined; DC.setRules({ faultRate: 0, outages: 0, offerEvery: 1e9, money: false, ...rules }); DC.newGame(); const r = DC.state.racks[0], ds = [];
  const put = (d, slot) => { if (d.rack == null) assert.ok(DC.act.mount(d.id, r.id, slot).ok); DC.act.cableUp(d.id); assert.ok(DC.act.power(d.id, true).ok); return d; };
  const sw = put(DC.state.devices.find((d) => d.kind === 'switch')); ds.push(put(DC.state.devices.find((d) => d.kind === 'compute')));
  while (ds.length < n) { const s = DC.freeSlot(r.id, 1), d = DC.place.device('compute', { rack: r.id, slot: s }); put(d); ds.push(d); run(3); }
  DC.state.offers = []; DC.state.contracts = customers.map((c, i) => ({ id: 'k9' + i, both: false, pays: 100, down: 0, since: 0, served: true, left: 240, ...c })); DC.changed('contract'); run(20); DC.forget();
  for (const d of ds) assert.ok(DC.online(d), d.name + ' ' + DC.needs(d)); return { r, sw, ds };
}
const grid = (up) => { const s = G.st; if (up) { s.grid.up = true; s.grid.left = 0; return; } s.grid.up = false; s.grid.left = 1e9; for (const g of s.gens) { g.bad = true; g.state = 'stuck'; } };
const on = (ds) => ds.map((d) => (DC.device(d.id).on ? 1 : 0)).join(''); // undo makes new objects, so look them up
const rule = (k, t, a, at, more = {}) => { const q = A.add({ when: { k, t, v: more.v }, act: { k: a, t: at }, back: more.back }); assert.ok(q.ok, q.why); return q.rule; };

test('it says what it does in one plain sentence', () => {
  const { r, ds } = room(2); assert.equal(A.tell(rule('grid', '', 'off', 'spare')), 'When the grid fails, switch off every machine no customer uses.');
  assert.equal(A.tell(rule('heat', r.id, 'airOn', 'c2')), `When the air in ${r.name} passes 27°C, switch on air handler 2.`); assert.equal(A.tell(rule('cust', 'k90', 'light', r.id)), `When the town library goes offline, blink the light on ${r.name}.`);
  assert.equal(A.tell(rule('feed', 'A', 'off', ds.map((d) => d.id))), `When feed A goes dead, switch off ${ds[0].name} and ${ds[1].name}.`);
});
test('a power cut switches off only what nobody uses, and brings it back one at a time', () => {
  const { ds } = room(4); assert.equal(A.spare().length, 3); rule('grid', '', 'off', 'spare'); grid(false); run(3);
  assert.equal(ds.filter((d) => d.on).length, 1); assert.ok(DC.serve().k90, 'the customer stays online'); assert.match(A.log[0].text, /^Switched off/);
  grid(true); run(5); const mid = ds.filter((d) => d.on).length; assert.ok(mid > 1 && mid < 4, 'not all together ' + mid); run(8); assert.equal(on(ds), '1111');
});
test('it saves a customer: with the rule the batteries outlast the cut, without it they do not', () => {
  const last = (withRule) => { room(8, undefined, { batteryMinutes: 0.4 }); G.st.feeds.A.batt = G.st.feeds.B.batt = 1; if (withRule) rule('grid', '', 'off', 'spare'); grid(false); let t = 0; while (DC.serve().k90 && t < 3000) { run(1); t++; } return t; };
  const without = last(false), withIt = last(true); assert.ok(without < 3000 && withIt > without * 1.5, `${without} s without, ${withIt} s with`);
});
test('nobody is spare while a customer waits for more servers', () => { room(2, [{ who: 'A', compute: 900, storage: 0 }]); assert.equal(A.spare().length, 0); });
test('a warm rack turns on the second air handler, and turns it off again when it is cool', () => {
  const { r } = room(1); G.act({ do: 'power', target: 'c2', on: false }); rule('heat', r.id, 'airOn', 'c2'); run(3); assert.ok(G.st.coolers.c2.off);
  const real = G.st.racks[r.id]; let top = 30; Object.defineProperty(real, 'top', { get: () => top, set() {}, configurable: true, enumerable: true }); run(3); assert.ok(!G.st.coolers.c2.off); top = 26; run(8); assert.ok(!G.st.coolers.c2.off, 'not until it is well below'); top = 22; run(8); assert.ok(G.st.coolers.c2.off);
});
test('two rules that undo each other settle down', () => {
  const { ds } = room(2); let flips = 0, was = true; rule('down', ds[0].id, 'off', [ds[1].id]); rule('grid', '', 'off', [ds[0].id]);
  for (let i = 0; i < 120; i++) { if (i % 8 === 0) grid(i % 16 !== 0); run(1); if (ds[0].on !== was) { was = ds[0].on; flips++; } } assert.ok(flips <= 8, 'flipped ' + flips);
});
test('shed load only comes back when the strip has room for it', () => {
  const { r, ds } = room(6); let pct = 90; const F = G.st.racks[r.id].feeds.A; F.g.forEach((b) => Object.defineProperty(b, 'a', { get: () => pct * 0.16, set() {}, configurable: true, enumerable: true }));
  const q = rule('load', `${r.id}/A`, 'off', ds.slice(3).map((d) => d.id), { v: 80 }); run(3); assert.equal(on(ds), '111000'); pct = 74; run(20); assert.equal(on(ds), '111000', 'it would pass the limit again'); assert.ok(Object.values(q.watts).every((w) => w > 0)); pct = 50; run(20); assert.equal(on(ds), '111111');
});
test('a customer going offline blinks the rack light until somebody looks', () => {
  const { r, ds } = room(1); rule('cust', 'any', 'light', r.id, { back: false }); assert.ok(!A.lit(r.id)); DC.act.power(ds[0].id, false); run(3); assert.ok(A.lit(r.id)); A.seen(r.id); assert.ok(A.lit(r.id), 'still going on'); DC.act.power(ds[0].id, true); run(30); assert.ok(A.lit(r.id)); A.seen(r.id); assert.ok(!A.lit(r.id));
});
test('starting up is not going offline', () => { const { ds } = room(1); DC.act.power(ds[0].id, false); rule('down', ds[0].id, 'pause', ''); run(5); DC.act.power(ds[0].id, true); run(30); assert.equal(DC.state.speed, 1); DC.state.cables = DC.state.cables.filter((c) => c.type !== 'copper'); DC.changed('cable'); for (let i = 0; i < 30; i++) DC.step(0.1); assert.equal(DC.state.speed, 0); });
test('undo takes back your move, not what a rule did since', () => {
  const { ds } = room(3); const q = rule('grid', '', 'off', 'spare'); DC.act.vent(1, 1); grid(false); run(3); assert.equal(on(ds), '100'); DC.undo(); assert.equal(on(ds), '100'); assert.ok(A.list[0].hot); DC.act.vent(1, 1); grid(true); run(12); assert.equal(on(ds), '111'); DC.undo(); assert.equal(on(ds), '111', 'and not back to the blackout');
  assert.equal(A.list.length, 1); A.remove(q.id); assert.equal(A.list.length, 0); DC.undo(); assert.equal(A.list.length, 1);
});
test('switching a rule off in the middle gives its machines back', () => { const { ds } = room(3); const q = rule('grid', '', 'off', 'spare'); grid(false); run(3); assert.equal(on(ds), '100'); A.toggle(q.id, false); run(8); assert.equal(on(ds), '111'); });
test('two rules on one machine: it returns when both are over', () => {
  const { ds } = room(2); rule('grid', '', 'off', [ds[1].id]); rule('heat', DC.state.racks[0].id, 'off', [ds[1].id], { v: 45 }); const b = A.list[1]; grid(false); run(3); b.hot = true; b.took = []; const bad = A.WHEN.heat.clear; A.WHEN.heat.clear = () => false; grid(true); run(10); assert.equal(ds[1].on, false); A.WHEN.heat.clear = bad; run(10); assert.equal(ds[1].on, true);
});
test('a save keeps rules, and a mid-cut save still brings machines back', () => { const { ds } = room(3); rule('grid', '', 'off', 'spare'); grid(false); run(3); const s = DC.serialise(); DC.newGame(); assert.equal(A.list.length, 0); DC.restore(s); assert.equal(A.list.length, 1); grid(true); run(12); assert.equal(DC.state.devices.filter((d) => d.kind === 'compute' && d.on).length, 3); });
test('nonsense from a file is left out', () => {
  room(1); const s = DC.serialise(), good = { id: 1, on: true, when: { k: 'grid', t: '' }, act: { k: 'pause', t: '' } }; s.ext.auto = { list: [null, 3, { ...good, when: { k: 'constructor', t: '' } }, { ...good, act: { k: 'light', t: '<b>' } }, { ...good, when: { k: 'heat', t: 'r1', v: 1e9 } }, good, { ...good, id: 7, when: { k: 'down', t: 'd999' } }], log: 'x', queue: {}, next: 'a' };
  DC.restore(s); assert.equal(A.list.length, 2); assert.equal(A.list[0].when.v, 45); assert.ok(A.missing(A.list[1])); run(5); assert.equal(A.add(good).rule.id, 8);
});
test('a rule needs the lock to be open', () => { room(1); DC.unlocked = () => false; DC.lockReason = () => 'First cover the building with Wi-Fi.'; assert.equal(A.open(), false); assert.equal(A.add({ when: { k: 'grid' }, act: { k: 'pause' } }).why, 'First cover the building with Wi-Fi.'); DC.rules.locks = false; assert.ok(A.open()); DC.unlocked = undefined; delete DC.lockReason; });

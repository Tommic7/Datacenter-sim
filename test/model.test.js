const test = require('node:test'), assert = require('node:assert');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js');
const start = (rules = {}) => { DC.setRules(rules); DC.newGame(); return DC.state.racks[0]; };
const find = (kind) => DC.state.devices.find((d) => d.kind === kind);
const run = (seconds) => { for (let i = 0; i < seconds * 10; i++) DC.step(0.1); };
const ready = () => { const r = start(), sw = find('switch'), sv = find('compute'); for (const d of [sw, sv]) { assert.ok(DC.act.mount(d.id, r.id).ok); assert.ok(DC.act.cableUp(d.id).ok); assert.ok(DC.act.power(d.id, true).ok); } return { r, sw, sv }; };

test('a first server can be racked, cabled, switched on and rented out', () => {
  const { sv } = ready(); assert.ok(DC.online(sv)); assert.ok(DC.redundant(sv)); assert.equal(DC.needs(sv), '');
  assert.ok(DC.act.accept(DC.state.offers[0].id).ok); const cash = DC.state.cash; run(30); assert.ok(DC.state.cash > cash, 'earns more than its electricity costs');
});
test('machines never overlap in a rack and ports take one cable', () => {
  const { r, sw, sv } = ready(); assert.equal(DC.fits(r.id, sw.slot, 1), false); assert.equal(DC.fits(r.id, 23, 2), false);
  assert.equal(DC.act.connect(`${sv.id}:eth1`, `${sw.id}:p9`).ok, false); assert.equal(DC.act.connect(`${sv.id}:eth2`, `${sw.id}:psu1`).ok, false);
  assert.equal(DC.act.unmount(sv.id).ok, false, 'cables first');
});
test('losing one feed keeps a doubly fed server up and stops the single-cord switch', () => {
  const { sw, sv } = ready(); DC.state.feeds.A.up = false; DC.changed(); assert.ok(DC.running(sv)); assert.equal(DC.redundant(sv), false); assert.equal(DC.running(sw), false); assert.equal(DC.online(sv), false);
});
test('a strip trips above its breaker', () => {
  const { r } = ready(); DC.rules.breakerWatts = 100; run(0.2); assert.ok(DC.strip(r.id, 'A').tripped); assert.ok(DC.act.reset(DC.strip(r.id, 'A').id).ok);
});
test('undo, save and restore bring back the same state', () => {
  const { sv } = ready(), was = DC.serialise(); DC.act.unplug(DC.cablesOf(sv.id)[0].id); assert.equal(DC.state.cables.length, was.cables.length - 1); DC.undo(); assert.deepEqual(DC.state.cables, was.cables);
  let mine = { n: 7 }; DC.persist('x', { save: () => mine, load: (d) => { mine = d || { n: 0 }; } }); const snap = DC.serialise(); mine = { n: 1 }; DC.restore(snap); assert.equal(mine.n, 7);
});
test('orders arrive after the delivery time, and money can be switched off', () => {
  start({ money: false, delivery: 6 }); const n = DC.state.devices.length; assert.ok(DC.act.order('storage').ok); assert.equal(DC.state.cash, DC.rules.startCash); run(5); assert.equal(DC.state.devices.length, n); run(2); assert.equal(DC.state.devices.length, n + 1);
});
test('customers leave after a long outage, not a short one', () => {
  const { sv } = ready(); DC.act.accept(DC.state.offers[0].id); run(1); DC.act.power(sv.id, false); run(116); assert.equal(DC.state.contracts.length, 1); run(6); assert.equal(DC.state.contracts.length, 0);
});
test('racks need free floor and cannot roll while running', () => {
  const { r } = ready(); assert.equal(DC.act.buyRack(r.x, r.y, 'down').ok, false); assert.ok(DC.act.buyRack(0.6, 3, 'up').ok); assert.equal(DC.act.moveRack(r.id, 5, 0, 'down').ok, false);
});
test('a save that cannot be read is kept beside the new game', () => {
  const kept = {}, was = Object.getOwnPropertyDescriptor(globalThis, 'localStorage');
  Object.defineProperty(globalThis, 'localStorage', { configurable: true, value: { getItem: (k) => kept[k] ?? null, setItem: (k, v) => { kept[k] = v; } } });
  try { const key = 'coldaisle.' + DC.slot; kept[key] = '{bad'; assert.equal(DC.load(), false); DC.newGame(); assert.equal(kept[key + '.unreadable'], '{bad'); assert.ok(DC.load(), 'the new game reads back'); } finally { DC.unreadable = false; if (was) Object.defineProperty(globalThis, 'localStorage', was); else delete globalThis.localStorage; }
});

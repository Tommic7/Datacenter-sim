const test = require('node:test'), assert = require('node:assert');
const store = { 'coldaisle.mode': 'sandbox' }; globalThis.localStorage = { getItem: (k) => store[k] || null, setItem: (k, v) => { store[k] = v; } };
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js');
const MODE = require('../src/modes.js'); require('../src/help.js');
const find = (kind) => DC.state.devices.find((d) => d.kind === kind), rack = () => DC.state.racks[0];
const run = (seconds) => { for (let i = 0; i < seconds * 10; i++) DC.step(0.1); };

test('a mode added later is restored, and only overrides what it names', () => {
  assert.equal(MODE.chosen, false); MODE.add('sandbox', { n: 'Sandbox', d: '', rules: { faultRate: 0 } });
  assert.equal(MODE.id, 'sandbox'); assert.equal(DC.slot, 'sandbox'); assert.equal(DC.rules.faultRate, 0); assert.equal(DC.rules.breakers, true);
});
test('each mode keeps its own datacenter', () => {
  MODE.set('easy'); const cash = DC.state.cash; DC.act.order('blank'); const spent = DC.state.cash; assert.ok(spent < cash);
  MODE.set('real'); assert.equal(DC.state.cash, MODE.rulesOf('real').startCash); assert.equal(DC.state.orders.length, 0);
  MODE.set('easy'); assert.equal(DC.state.cash, spent); assert.equal(DC.state.orders.length, 1);
});
test('modes enter, exit and tweak without leaking', () => {
  const log = []; Object.assign(MODE.LIST.sandbox, { enter: (g) => log.push(g === DC ? 'in' : '?'), exit: () => log.push('out') });
  MODE.set('sandbox'); MODE.tweak(MODE.rulesOf('easy')); assert.equal(DC.rules.autoCable, true); MODE.set('real'); assert.deepEqual(log, ['in', 'out']); assert.equal(DC.rules.autoCable, false);
});
test('easy: fitting two machines in any order brings both online, and one undo takes one back', () => {
  MODE.set('easy'); DC.newGame(); const sv = find('compute'), sw = find('switch');
  assert.ok(DC.act.mount(sv.id, rack().id).ok); assert.equal(DC.online(sv), false); assert.ok(DC.act.mount(sw.id, rack().id).ok);
  assert.ok(DC.online(sw)); assert.ok(DC.online(sv)); assert.ok(DC.redundant(sv));
  DC.undo(); assert.equal(find('switch').rack, null); assert.equal(find('compute').rack, rack().id); DC.undo(); assert.equal(find('compute').rack, null); assert.equal(DC.state.cables.length, 0);
});
test('realistic: nothing cables itself; a technician does it cable by cable and is paid', () => {
  MODE.set('real'); DC.newGame(); DC.setRules({ ...MODE.rules, customers: false }); const sw = find('switch'), sv = find('compute');
  for (const d of [sw, sv]) DC.act.mount(d.id, rack().id); assert.equal(DC.state.cables.length, 0);
  const cash = DC.state.cash; assert.deepEqual(DC.act.technician(sw.id), { ok: true, count: 2 }); assert.equal(DC.act.technician(sw.id).ok, false); assert.ok(DC.act.technician(sv.id).ok);
  run(.7); assert.equal(DC.state.cables.length, 1); run(6); assert.equal(DC.wants(sw).length + DC.wants(sv).length, 0); assert.equal(DC.technicianFor(sv.id), false); assert.ok(cash - DC.state.cash > 5 * 30);
});
test('realistic: a full rack warns that one feed cannot carry it, and then it trips', () => {
  MODE.set('real'); DC.newGame(); DC.setRules({ ...MODE.rules, money: false, customers: false }); const all = [find('switch'), find('compute')];
  for (let i = 0; i < 9; i++) all.push(DC.place.device('compute')); assert.equal(DC.withoutFeed(rack().id, 'A').trips, false);
  for (const d of all) { DC.act.mount(d.id, rack().id); DC.act.cableUp(d.id); DC.act.power(d.id, true); }
  const f = DC.withoutFeed(rack().id, 'A'); assert.ok(f.trips); assert.equal(f.dark.length, 1, 'the switch has one cord'); run(1); assert.ok(!DC.strip(rack().id, 'B').tripped);
  DC.state.feeds.A.up = false; DC.changed(); run(1); assert.ok(DC.strip(rack().id, 'B').tripped);
});

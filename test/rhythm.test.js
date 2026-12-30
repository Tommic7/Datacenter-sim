const test = require('node:test'), assert = require('node:assert');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js'); require('../src/rhythm.js');
const R = DC.rhythm;
const room = (n, rules = {}) => { DC.setRules(rules); DC.newGame(); const r = DC.state.racks[0]; for (let i = 1; i < n; i++) DC.place.device('compute', {}); for (const d of DC.loose()) assert.ok(DC.act.mount(d.id, r.id).ok); for (const d of DC.inRack(r.id)) if (DC.kind(d).max) { DC.act.cableUp(d.id); DC.act.power(d.id, true); } return DC.state.devices.filter((d) => d.kind === 'compute'); };
const sign = (who, compute) => { const c = { id: DC.id('k'), who, compute, storage: 0, both: false, pays: 100, down: 0 }; DC.state.contracts.push(c); DC.changed('contract'); return c; };
test('a bakery is busy before breakfast and a school when lessons start', () => {
  DC.setRules({}); DC.newGame(); assert.equal(R.clock(), 8); assert.equal(R.peak('A bakery’s web shop'), 6); assert.equal(R.peak('The village school'), 8.5); assert.equal(R.peak('A weather station network'), null);
  assert.ok(R.level('A bakery’s web shop', 22) > 3 * R.level('A bakery’s web shop', 4)); assert.equal(R.level('Somebody new'), 0.55);
});
test('a game studio is quiet until launch day', () => { const at = (day) => R.level('A small game studio', day * 24 + 10); assert.ok(at(1) < 0.6); assert.ok(at(5) > 0.9); });
test('a machine works as hard as its customers, and an empty one idles', () => {
  const [a, b] = room(2); assert.ok(DC.busy(a) < 0.1); sign('The village school', 8); assert.ok(DC.busy(a) > 0.8); assert.ok(DC.busy(b) < 0.1); const morning = DC.draw(a); DC.state.hours = 16; assert.ok(DC.draw(a) < morning / 2, 'asleep at midnight');
});
test('the rule rhythm: false brings back the fixed load', () => { const [a] = room(1, { rhythm: false }); assert.equal(DC.busy(a), 0.55); });
test('moving a customer apart flattens the peak of the first machine', () => {
  const [a, b] = room(2); sign('The village school', 4); const bus = sign('A bus timetable app', 4); const both = DC.busy(a); const r = DC.act.moveCustomer(bus.id); assert.ok(r.ok); assert.equal(r.to.id, b.id); assert.ok(DC.busy(a) < both * 0.7); assert.ok(DC.undo()); assert.ok(Math.abs(DC.busy(DC.device(a.id)) - both) < 0.01, 'undo moves them back');
});
test('moving onto a full machine swaps the two customers', () => { room(2); sign('The village school', 8); const c = sign('A bus timetable app', 8); const [x, y] = DC.state.contracts, was = [x, y].map((q) => R.allot().of[q.id][0]); assert.ok(DC.act.moveCustomer(c.id).ok); assert.deepEqual([x, y].map((q) => R.allot().of[q.id][0]), was.reverse()); });
test('tomorrow looks like the curve', () => { room(1); sign('The village school', 8); const d = R.day(); assert.equal(d.length, 49); assert.equal(d.indexOf(Math.max(...d)), 17); });

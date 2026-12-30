const test = require('node:test'), assert = require('node:assert');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js'); globalThis.PLANT = require('../src/plant.js'); const G = require('../src/plant-game.js');
const QUIET = { faultRate: 0, outages: 0, customers: false };
const run = (seconds) => { for (let i = 0; i < seconds * 10; i++) DC.step(0.1); };
const start = (rules = {}) => { DC.setRules({ ...QUIET, ...rules }); DC.newGame(); const r = DC.state.racks[0], find = (kind) => DC.state.devices.find((d) => d.kind === kind), sw = find('switch'), sv = find('compute'); for (const d of [sw, sv]) { assert.ok(DC.act.mount(d.id, r.id).ok); assert.ok(DC.act.cableUp(d.id).ok); assert.ok(DC.act.power(d.id, true).ok); } return { r, sw, sv }; };
const unit = (d) => PLANT.unit(G.st, d.id);

test('a machine boots before it is online, and then draws from both strips', () => {
  const { r, sv } = start(); run(2); assert.equal(DC.running(sv), false); assert.equal(DC.needs(sv), 'Starting up'); run(20); assert.ok(DC.online(sv)); assert.equal(DC.needs(sv), '');
  const l = DC.loads(); assert.ok(l[DC.strip(r.id, 'A').id] > 60 && l[DC.strip(r.id, 'B').id] > 60); assert.ok(DC.draw(sv) > 150 && DC.draw(sv) < 400); assert.ok(DC.totalWatts() > DC.draw(sv), 'cooling costs power too');
});
test('the first server still earns money with cooling to pay for', () => { start({ customers: true }); assert.ok(DC.act.accept(DC.state.offers[0].id).ok); run(20); const cash = DC.state.cash; run(60); assert.ok(DC.state.cash > cash); });
test('a dead power supply leaves one feed, and the card says so', () => { const { r, sv } = start(); run(20); PLANT.faults.get('psu').start(G.st, G.room(), sv.id, 1, 0); run(1); assert.ok(DC.online(sv)); assert.equal(DC.redundant(sv), false); assert.ok(!DC.loads()[DC.strip(r.id, 'A').id] || DC.loads()[DC.strip(r.id, 'A').id] < 80); });
test('an overloaded strip opens after a while, not at once, and a hot one will not close', () => {
  const { r } = start(); DC.busy = () => 1; for (let i = 0; i < 4; i++) { const d = DC.place.device('gpu', { rack: r.id, slot: 4 + i * 2 }); assert.ok(DC.act.cableUp(d.id).count >= 2); DC.act.power(d.id, true); } const strip = DC.strip(r.id, 'A'); let trips = 0; const off = DC.on('tripped', () => trips++); run(40); assert.equal(trips, 0, 'both feeds carry it together'); PLANT.faults.get('ups').start(G.st, G.room(), 'B'); run(1); assert.equal(!!strip.tripped, false); let t = 0; while (!DC.strip(r.id, 'A').tripped && t++ < 60) run(1);
  assert.ok(t < 60 && trips >= 1, `${t} ${trips}`); const id = DC.strip(r.id, 'A').id, now = DC.act.reset(id); assert.equal(now.ok, false); assert.match(now.why, /hot/i); assert.ok(DC.device(id).tripped); run(40); assert.ok(DC.act.reset(id).ok); assert.ok(!DC.device(id).tripped); DC.busy = () => 0.55; off();
});
test('undo does not mend what broke, and saving keeps it', () => {
  const { sv } = start(); run(20); DC.act.vent(1, 1); PLANT.faults.get('disk').start(G.st, G.room(), sv.id, 1, 3); DC.undo(); assert.equal(unit(sv).parts.disk[3].s, 'dead');
  const saved = DC.serialise(); DC.newGame(); assert.notEqual((unit(sv) || { parts: { disk: [] } }).parts.disk[3]?.s, 'dead'); DC.restore(saved); assert.equal(unit(sv).parts.disk[3].s, 'dead');
});
test('a save from before power and cooling existed still loads', () => { start(); const s = DC.serialise(); delete s.ext.plant; DC.restore(s); run(20); assert.ok(DC.online(DC.state.devices.find((d) => d.kind === 'compute'))); });
test('vent tiles in front of the rack decide how much cold air it gets', () => { const { r } = start(); assert.equal(G.room().racks[0].tiles, 2); DC.state.vents = {}; assert.equal(G.room().racks[0].tiles, 0); r.facing = 'up'; DC.state.vents = { '5,2': 1 }; assert.ok(G.room().racks[0].tiles > 0); });
test('a rack in front of another one’s exhaust breathes some of it', () => { const { r } = start(); r.facing = 'up'; const o = DC.place.rack(3, 0.6, 'up'); assert.ok(G.room().racks.find((x) => x.id === r.id).breath > 0); assert.equal(G.room().racks.find((x) => x.id === o.id).breath, 0); });
test('both feeds down stops everything, and it comes back by itself', () => { const { sv } = start(); run(20); for (const s of ['A', 'B']) PLANT.faults.get('ups').start(G.st, G.room(), s); run(1); assert.equal(DC.state.feeds.A.up, false); assert.equal(DC.running(sv), false); assert.match(DC.needs(sv), /strip|power/i); for (const s of ['A', 'B']) PLANT.faults.get('ups').stop(G.st, G.room(), s); run(20); assert.ok(DC.online(sv)); });
test('sandbox gets named targets and bound faults', () => {
  const { sv } = start(); run(20); const f = DC.plantFaults().find((x) => x.id === 'disk'), t = DC.plantTargets('machine').find((x) => x.id === sv.id); assert.equal(t.name, sv.name); f.start(t.id, 1); assert.equal(f.over(t.id), false); f.stop(t.id); assert.equal(f.over(t.id), true);
  for (const x of DC.plantFaults()) for (const q of DC.plantTargets(x.target)) assert.ok(q.id && q.name && !/undefined|\//.test(q.name), q.name); assert.ok(DC.roomTemp() > 15 && DC.roomTemp() < 30);
});
test('spare parts cost money and take time', () => { start(); const cash = DC.state.cash, n = G.st.spares.disk; assert.ok(DC.act.orderPart('disk').ok); assert.ok(DC.state.cash < cash); assert.equal(G.st.spares.disk, n); run(DC.rules.delivery + 1); assert.equal(G.st.spares.disk, n + 1); DC.state.cash = 0; assert.equal(DC.act.orderPart('psu').ok, false); });
test('the most urgent alert points at something the game can show', () => { const { sv } = start(); run(20); PLANT.faults.get('disk').start(G.st, G.room(), sv.id, 1, 2); const a = G.alerts()[0]; assert.equal(a.target, sv.id); assert.equal(a.name, sv.name); });
test('the breaker size comes from the rules', () => { start({ breakerWatts: 2300 }); assert.equal(G.room().racks[0].amps, 10); });
test('a bare start: generators and batteries are bought, sold for half, and undo does not hand the money back', () => {
  const { sv } = start({ startPlant: 'bare', startCash: 30000 }); run(5); assert.deepEqual(DC.plantTargets('generator'), []); const cash = () => DC.state.cash, c0 = cash(), price = G.cost({ do: 'buy-generator', target: '0' }); assert.ok(price > 1000 && price < 10000);
  DC.act.vent(1, 1); assert.ok(G.act({ do: 'buy-generator', target: '0' }).ok); assert.equal(Math.round(c0 - cash()), price); DC.undo(); assert.equal(Math.round(c0 - cash()), price); assert.equal(G.st.gens[0].state, 'idle');
  assert.ok(G.act({ do: 'sell-generator', target: '0' }).ok); assert.equal(Math.round(c0 - cash()), price / 2); DC.state.cash = 10; const r = G.act({ do: 'buy-battery', target: 'A' }); assert.equal(r.ok, false); assert.match(r.why, /costs €/); assert.equal(G.st.feeds.A.size, 1); assert.ok(sv);
  const old = DC.serialise(); delete old.ext.plant; DC.restore(old); assert.equal(DC.plantTargets('generator').length, 2, 'a save from before keeps its generators');
});
test('the full power room can be put back in a bare game', () => { start({ startPlant: 'bare' }); DC.place.powerRoom(); assert.equal(DC.plantTargets('generator').length, 2); assert.equal(G.cost({ do: 'buy-battery', target: 'A' }), 0); run(5); assert.equal(DC.state.feeds.A.up, true); });

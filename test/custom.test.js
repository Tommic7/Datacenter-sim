const test = require('node:test'), assert = require('node:assert');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js'); require('../src/rhythm.js'); require('../src/look.js');
globalThis.PLANT = require('../src/plant.js'); const G = require('../src/plant-game.js'), BUILD = globalThis.BUILD = require('../src/build.js'); require('../src/space.js'); require('../src/stamp.js'); const OWN = require('../src/ownrules.js');
const start = (rules = {}) => { DC.setRules({ outages: 0, faultRate: 0, ...rules }); DC.newGame(); return DC.state.racks[0].id; }, S = () => DC.state;
const run = (s) => { for (let i = 0; i < s * 10; i++) DC.emit('tick', { seconds: 0.1, hours: 0.1 }); };
const again = () => DC.restore(JSON.parse(JSON.stringify(DC.serialise())));

test('every recipe survives being written as a name', () => {
  for (const box of ['1u', '2u', '4u']) for (const cpu of [4, 8, 16, 32]) for (const cards of [0, 3, 7]) for (const disks of [1, 6, 24]) for (const safe of [0, 5, 6]) for (const disk of ['flash', 'big', 'nvme']) { const s = BUILD.fix({ box, cpu, cpus: 2, cards, disks, safe, disk, fans: 3, psus: 1 }); assert.deepEqual(BUILD.spec(BUILD.name(s)), s); assert.ok(BUILD.sheet(s).storage > 0); assert.ok(BUILD.bays(s) >= s.disks); }
  for (const bad of ['own-9u-c8x1-flash2-r5-f6-p2-g0', 'own-1u-c8x1-flash99-r5-f6-p2-g0', 'own-1u-c7x1-flash2-r5-f6-p2-g0', '__proto__', '']) assert.equal(BUILD.spec(bad), null);
});
test('a design can be bought, fitted and run, and comes back from a save', () => {
  const r = start({ delivery: 0, startCash: 60000 }), a = DC.act.saveDesign('Little one', { cpu: 4, disks: 1, safe: 0, psus: 1, fans: 4 }); assert.ok(a.ok, a.why); assert.equal(DC.catalog[a.kind].shop, true);
  assert.ok(DC.act.order(a.kind).ok); const d = S().devices.at(-1); assert.equal(d.name, 'Little one 1'); for (const x of [S().devices.find((q) => q.kind === 'switch'), d]) { assert.ok(DC.act.mount(x.id, r).ok); assert.ok(DC.act.cableUp(x.id).ok); assert.ok(DC.act.power(x.id, true).ok); } run(40); assert.ok(DC.online(d)); assert.equal(DC.redundant(d), false);
  assert.equal(G.st.units[d.id].parts.disk.length, 1); delete DC.catalog[a.kind]; again(); assert.ok(DC.catalog[a.kind], 'made again from its name'); assert.equal(DC.designs()[0].name, 'Little one'); assert.equal(DC.catalog[a.kind].name, 'Little one');
  assert.equal(DC.act.saveDesign('little ONE', { cpu: 8 }).ok, false); assert.ok(DC.act.dropDesign(a.kind).ok); assert.equal(DC.catalog[a.kind].shop, false); assert.ok(DC.kind(DC.device(d.id)));
});
test('locked parts stay locked, in designs, refits and templates', () => {
  const r = start({ delivery: 0, startCash: 90000 }), was = [DC.unlocked, DC.lockReason]; DC.act.saveDesign('Big', { cpu: 16 }); const k = DC.designs()[0].kind; DC.act.order(k); const d = S().devices.at(-1); DC.act.mount(d.id, r); DC.act.saveTemplate(r, 'Mine');
  DC.unlocked = (id) => id !== 'part:cpu-16'; DC.lockReason = () => 'Not yet.'; try {
    assert.equal(DC.act.saveDesign('Other', { cpu: 16, cpus: 2 }).why, 'Not yet.'); assert.equal(DC.act.stampRack(DC.templates()[0].id, 0.9, 3.9, 'down').why, 'Not yet.'); assert.ok(DC.act.refit(d.id, { ...DC.kind(d).spec, disks: 4 }).ok, 'a part it already has is fine');
  } finally { [DC.unlocked, DC.lockReason] = was; }
});
test('a refit costs the difference, keeps good parts and undoes cleanly', () => {
  const r = start({ delivery: 0, startCash: 60000 }), d = S().devices.find((x) => x.kind === 'compute'); DC.act.mount(d.id, r); DC.act.cableUp(d.id); DC.act.power(d.id, true); run(30); const cash = S().cash, had = BUILD.specOf(d);
  assert.equal(DC.act.refit(d.id, { ...had, cpus: 2 }).why, 'Switch it off first.'); DC.act.power(d.id, false); run(1); G.st.units[d.id].parts.fan[2].s = 'dead';
  const q = DC.act.refit(d.id, { ...had, cpus: 2, fans: 5 }); assert.ok(q.ok, q.why); assert.ok(Math.abs(S().cash - (cash - q.cost)) < 5); assert.equal(DC.kind(d).gives.compute, 16); assert.ok(G.st.units[d.id].parts.fan.every((p) => p.s === 'ok') && G.st.units[d.id].parts.fan.length === 5, 'the dead fan is the one that went');
  assert.match(DC.act.refit(d.id, { ...DC.kind(d).spec, psus: 1 }).why, /Unplug/); DC.undo(); const b = DC.device(d.id); assert.equal(b.kind, 'compute'); assert.equal(G.st.units[d.id].parts.fan.length, 6);
});
test('paint, names and labels last, and nonsense is refused', () => {
  const r = start(), d = S().devices.find((x) => x.kind === 'switch').id; assert.ok(DC.act.paint(r, '#2F62B5').ok); assert.equal(DC.look.rack(DC.rack(r)), '#2f62b5'); assert.equal(DC.act.paint(r, 'red').ok, false); assert.ok(DC.act.paint(d, '#4aa3ff', 'light').ok); assert.equal(DC.act.paint(r, '#4aa3ff', 'light').ok, false);
  DC.act.paint('tile:3,2', '#d5e0d6'); DC.act.paint('wall', '#e6dfd2'); DC.act.rename(r, '  The   clinic '); assert.equal(DC.strip(r, 'A').name, 'The clinic strip A'); DC.act.mount(d, r); DC.act.cableUp(d); const c = S().cables[0].id; DC.act.label(c, 'Do not pull, ever, please'); again();
  assert.equal(DC.look.tile('3,2'), '#d5e0d6'); assert.equal(DC.look.room().wall, '#e6dfd2'); assert.equal(DC.rack(r).name, 'The clinic'); assert.equal(DC.cable(c).tag, 'Do not pull, ever,'); DC.act.paint('floor', '#e8ebf0'); assert.equal(DC.look.tile('3,2'), null, 'a new floor covers the tiles'); DC.act.paint('floor', null); assert.equal(DC.look.room().floor, null);
});
test('a template builds the same rack again, cables and all', () => {
  const r = start({ delivery: 0, startCash: 60000 }); for (const d of [...DC.loose()]) { DC.act.mount(d.id, r); DC.act.cableUp(d.id); DC.act.power(d.id, true); } DC.act.paint(r, '#2f6b4f'); const t = DC.act.saveTemplate(r, 'Pair').template; assert.equal(t.devices.length, 2); assert.equal(t.cables.length, 4, 'the fibre to the carrier panel is not in it');
  const cash = S().cash, q = DC.act.stampRack(t.id, 0.9, 3.9, 'down'); assert.ok(q.ok, q.why); assert.equal(Math.round(cash - S().cash), q.cost); assert.equal(DC.look.rack(q.rack), '#2f6b4f'); const made = DC.inRack(q.rack.id); assert.equal(made.length, 2); assert.ok(made.every((d) => DC.powered(d))); const names = S().devices.map((d) => d.name); assert.equal(new Set(names).size, names.length, 'no two names alike');
  again(); assert.equal(DC.templates().length, 1); DC.undo(); assert.equal(S().racks.length, 1);
});
test('the room grows and shrinks, and nothing is left inside a wall', () => {
  const r = start({ startCash: 60000 }), c = DC.space.coolers.find((x) => x.x > 6).id; let q = DC.act.resizeRoom(9.6, 6.6); assert.ok(q.ok, q.why); assert.ok(q.cost > 0); assert.ok(Math.abs(DC.ROOM.w - 9.6) < 1e-6); assert.ok(Math.abs(G.coolers.find((x) => x.id === c).x - 8.9) < 1e-6, 'the wall takes its air handler along');
  assert.ok(DC.floorFree(8, 5.2)); DC.act.moveRack(r, 8, 5.2, 'down'); assert.match(DC.act.resizeRoom(7.2, 5.4).why, /rack/); again(); assert.ok(Math.abs(DC.ROOM.w - 9.6) < 1e-6); DC.act.moveRack(r, 3, 2.1, 'down'); assert.ok(DC.act.resizeRoom(7.2, 5.4).ok); S().cash = 100; assert.match(DC.act.resizeRoom(99, 5.4).why, /costs/); DC.newGame(); assert.ok(Math.abs(DC.ROOM.w - 7.2) < 1e-6);
});
test('air handlers are bought, moved and sold, and the room can be kept cooler', () => {
  start({ startCash: 60000, startCoolers: 1 }); assert.equal(G.coolers.length, 1); const at = DC.space.coolerSpot(), b = DC.act.buyCooler(at.x, at.y); assert.ok(b.ok, b.why); run(5); assert.ok(G.st.coolers[b.id]); assert.equal(DC.act.moveCooler(b.id, 0, 3).why, 'Switch it off before you move it.'); G.act({ do: 'power', target: b.id, on: false }); assert.ok(DC.act.moveCooler(b.id, 0, 3).ok); assert.ok(DC.act.sellCooler(b.id).ok); assert.equal(G.coolers.length, 1);
  DC.act.coolTo(26); assert.equal(G.room().setpoint, 26); DC.act.coolTo(5); assert.equal(G.room().setpoint, 18); start(); assert.equal(G.coolers.length, 2);
});
test('own rules sit on top of a mode and stay with their save', () => {
  start({ breakerWatts: 2300 }); assert.ok(OWN.set('breakerWatts', 7360)); assert.equal(DC.rules.breakerWatts, 7360); assert.equal(OWN.set('breakerWatts', 5), false); DC.setRules({ breakerWatts: 3680 }); assert.equal(DC.rules.breakerWatts, 7360, 'a change of mode rules keeps it'); again(); assert.equal(DC.rules.breakerWatts, 7360);
  DC.newGame(); assert.equal(DC.rules.breakerWatts, 7360, 'so does starting over'); OWN.set('breakerWatts', 3680); assert.equal(OWN.count, 0, 'the usual value is no change'); OWN.set('money', false); const home = DC.slot; DC.slot = 'other'; DC.newGame(); assert.equal(DC.rules.money, true, 'another save has its own'); DC.slot = home; OWN.reset();
});

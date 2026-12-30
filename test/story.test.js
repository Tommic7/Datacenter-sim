const test = require('node:test'), assert = require('node:assert');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js'); globalThis.PLANT = require('../src/plant.js'); require('../src/network.js'); const G = require('../src/plant-game.js'), story = require('../src/story.js'), RESCUE = require('../src/rescue.js');
const run = (s) => { for (let i = 0; i < s * 10; i++) DC.step(0.1); }, fault = (id) => DC.plantFaults().find((f) => f.id === id), ok = (r) => { assert.ok(r.ok, r.why); return r; };
const base = (rules = {}, servers = 1) => {
  DC.setRules({ money: false, faultRate: 0, outages: 0, maxFaults: 0, graceHours: 1e9, offerEvery: 1e9, ...rules }); DC.newGame(); const r = DC.state.racks[0], find = (k) => DC.state.devices.filter((d) => d.kind === k); while (find('compute').length < servers) DC.place.device('compute');
  for (const d of [...find('switch'), ...find('compute')]) { ok(DC.act.mount(d.id, r.id)); ok(DC.act.cableUp(d.id)); ok(DC.act.power(d.id, true)); } DC.state.offers = []; run(20); return { r, sw: find('switch')[0], sv: find('compute') };
};
const rent = (who, compute, both) => { DC.state.contracts.push({ id: DC.id('k'), who, compute, storage: 0, both: !!both, pays: 0, left: 0, down: 0 }); run(0.5); };
const told = (n = 0) => { const c = story.chains()[n]; assert.ok(c, 'there is a story'); assert.ok(c.steps.length <= 5); if (process.env.TELL) console.error(c.hurt, c.steps.map((x) => `${x.text} +${x.after.toFixed(1)}`), c.tip); return c.steps.map((s) => s.text); };

test('nothing to tell while all is well, or when you switch something off yourself', () => { const { sv } = base({}, 2); assert.equal(story.any, false); ok(DC.act.power(sv[1].id, false)); run(1); assert.equal(story.any, false); });
test('switching off a server that a customer needs is an outage, and says who did it', () => { const { sv } = base(); rent('The dentist', 8); ok(DC.act.power(sv[0].id, false)); run(1); assert.deepEqual(told(), ['Compute server 1 was switched off.', 'The dentist went offline.']); ok(DC.act.power(sv[0].id, true)); run(20); assert.equal(story.on, false); assert.ok(story.chains()[0].over); assert.ok(story.chains()[0].seconds > 5); });
test('a power cut is followed back to the grid through generators and batteries', () => {
  base({ batteryMinutes: 0.02, heat: false }); rent('The school', 8); for (const g of ['0', '1']) fault('generator').start(g); fault('grid').start('grid', 1); for (let i = 0; i < 900 && !story.on; i++) run(1);
  const t = told(); assert.equal(t[0], 'The grid failed.'); assert.equal(t[1], '2 generators did not start.'); assert.match(t[2], /batteries ran out/); assert.match(t[3], /went dark/); assert.equal(t[4], 'The school went offline.');
});
test('losing one feed overloads the other: the chain starts at the feed, not at the breaker', () => {
  const { r } = base({ breakerWatts: 2300 }); DC.busy = () => 1; for (let i = 0; i < 2; i++) { const d = DC.place.device('gpu', { rack: r.id, slot: 6 + i * 2 }); ok(DC.act.cableUp(d.id)); DC.act.power(d.id, true); } run(20); rent('A game studio', 80); assert.equal(story.any, false);
  fault('ups').start('B'); run(40); const t = told(); DC.busy = () => 0.55; assert.match(t[0], /battery unit on feed B failed/); assert.match(t[1], /Breaker A in Rack A opened. It carried 1\d A and is made for 10/); assert.match(t[2], /went dark/); assert.equal(t.at(-1), 'A game studio went offline.');
});
test('two faults at once: the one that did it is named, the other is left out', () => {
  const { sv } = base({}, 2); rent('The library', 16); fault('fan').start(sv[1].id, 1); run(3); // harmless: five other fans
  for (const s of [0, 1]) { PLANT.faults.get('psu').start(G.st, G.room(), sv[0].id, 1, s); run(4); }
  const t = told(); assert.equal(t[0], '2 power supplies failed.'); assert.ok(!t.join().match(/fan/i), t.join(' ')); assert.equal(t.at(-1), 'The library went offline.'); assert.equal(story.chains().length, 1);
});
test('two separate outages give two chains, each with its own first cause', () => {
  const { sv } = base({}, 2); for (const s of [0, 1, 2]) PLANT.faults.get('disk').start(G.st, G.room(), sv[0].id, 1, s); run(2); const c = DC.cableAt(sv[1].id + ':eth1'); DC.net.cfg.fault = { hurt: [sv[0].id], kind: 'cable' }; ok(DC.act.unplug(c.id)); run(1); DC.net.cfg.fault = null;
  const all = story.chains(); assert.equal(all.length, 2); assert.match(told(0)[0], /disks failed/); assert.match(told(1)[0], /cable between .* was pulled out/); assert.match(told(1)[1], /Compute server 2 lost the network/);
});
test('an earlier loss counts only if it used up the backup', () => {
  const { sv } = base({}, 3); rent('The baker', 16); PLANT.faults.get('disk').start(G.st, G.room(), sv[0].id, 1, 0); PLANT.faults.get('disk').start(G.st, G.room(), sv[0].id, 1, 1); run(2); assert.match(told()[0], /disks failed/); // a spare covers for it
  ok(DC.act.power(sv[1].id, false)); run(1); const t = told(); assert.match(t[0], /disks failed/); assert.match(t[1], /lost its data/); assert.match(t[2], /was switched off/); assert.equal(t[3], 'The baker went offline.');
});
test('a dead switch explains the servers behind it', () => { const { sw, r } = base(); rent('The bakery', 8); PLANT.faults.get('breaker').start(G.st, G.room(), `${r.id}/A/0`, 1); run(2); assert.deepEqual(told(), ['Breaker A in Rack A opened.', `${sw.name} went dark.`, 'Compute server 1 lost the network.', 'The bakery went offline.']); });
test('heat is followed back to the air handlers', () => { base(); rent('The archive', 8); for (const c of ['c1', 'c2']) fault('cooler-fan').start(c, 1); for (let i = 0; i < 3000 && !story.on; i++) run(1); const t = told(); assert.match(t[0], /2 air handlers broke down/); assert.match(t[1], /overheated/); });
test('a customer who needs two feeds is lost when one goes', () => { base(); rent('The hospital', 8, true); fault('ups').start('B'); run(1); const t = told(); assert.match(t[0], /feed B failed/); assert.match(t[1], /left on one feed/); assert.equal(t[2], 'The hospital went offline.'); });
test('dust on a fibre cuts the light, and cleaning or replacing it brings it back', () => {
  const { sw, sv } = base(); rent('The clinic', 8); const c = DC.cablesOf(sw.id).find((x) => x.type === 'fibre'); assert.equal(DC.act.clean(c.id).ok, false); c.dirt = 1; DC.changed('cable'); run(1); assert.equal(DC.online(sv[0]), false); assert.equal(DC.net.ping(sv[0].id).why.code, 'nolight'); assert.match(told()[0], /light/); assert.match(DC.needs(sw), /no light/); ok(DC.act.clean(c.id)); run(1); assert.ok(DC.online(sv[0])); assert.equal(story.on, false);
});
test('the story survives saving, and undo does not rewrite it', () => { const { sv } = base(); rent('The dentist', 8); const c = DC.cableAt(sv[0].id + ':eth1'); ok(DC.act.unplug(c.id)); run(1); const t = told(), s = DC.serialise(); DC.newGame(); assert.equal(story.any, false); DC.restore(s); assert.deepEqual(told(), t); run(1); assert.ok(story.on); });
test('undoing the mistake ends the outage and keeps the story', () => { const { sv } = base(); rent('The dentist', 8); ok(DC.act.unplug(DC.cableAt(sv[0].id + ':eth1').id)); run(1); const t = told(); assert.ok(DC.undo()); run(1); assert.equal(story.on, false); assert.deepEqual(told(), t); });

for (const m of RESCUE.LIST) {
  test(`rescue "${m.n}" starts broken, stays broken, and its own fix solves it`, () => {
    const g = RESCUE.build(m.id); assert.equal(g.done(g.at), false); run(30); assert.equal(g.done(g.at), false); assert.equal(story.on, !m.quiet, 'somebody is offline, unless it is a quiet one'); assert.ok(g.say(g.at) && g.hint(g.at) && g.spot(g.at)); if (!m.quiet) { assert.ok(told().length >= 2); assert.equal(RESCUE.like(story.chains()[0]), m, told().join(' ')); } for (let i = 0; i < 150 && !g.done(g.at); i++) { g.fix(g.at); run(1); } assert.ok(g.done(g.at), g.say(g.at)); assert.equal(story.on, false); run(120); assert.ok(g.done(g.at), 'and it lasts');
  });
}
test('the breaker rescue is not solved by a reset alone', () => { const g = RESCUE.build('breaker'); assert.match(told()[0], /plugged into strip A/); ok(DC.act.reset(g.at.strip)); let won = false; for (let i = 0; i < 40; i++) { run(1); won = won || g.done(g.at); } assert.equal(won, false); assert.ok(DC.device(g.at.strip).tripped, 'it opened again'); });
test('moving two plugs also solves it', () => { const g = RESCUE.build('breaker'); for (const id of g.at.servers.slice(2)) { const c = DC.cableAt(id + ':psu1'); ok(DC.act.unplug(c.id)); ok(DC.act.connect(id + ':psu1', `${DC.strip(g.at.rack, 'B').id}:o${2 + g.at.servers.indexOf(id)}`)); } ok(DC.act.reset(g.at.strip)); run(30); assert.ok(g.done(g.at)); });
test('servers waiting on both strips: the hints lead past the start-up surge', () => {
  const g = RESCUE.build('breaker'), { at } = g, B = DC.strip(at.rack, 'B').id; for (const id of at.servers) ok(DC.act.cableUp(id)); for (let i = 0; i < 60 && !DC.device(B).tripped; i++) run(1); run(30);
  if (!DC.device(B).tripped) { DC.act.reset(at.strip); PLANT.faults.get('breaker').start(G.st, G.room(), `${at.rack}/B/0`, 1); run(2); } assert.ok(!at.servers.some((id) => DC.powered(DC.device(id))), 'all four are dark');
  DC.selected = null; assert.match(g.hint(at), /one by one/); assert.deepEqual(g.spot(at), { open: at.rack, button: 'sequence' }); ok(G.act({ do: 'sequence', target: at.rack, on: true }));
  for (let i = 0; i < 40 && !g.done(at); i++) { const s = g.spot(at); assert.ok(!s.open); if (s.id) DC.selected = s.id; else { assert.equal(s.button, 'reset'); DC.act.reset(DC.selected); } run(2); } DC.selected = null; assert.ok(g.done(at), g.say(at)); run(60); assert.ok(g.done(at));
});
test('a breaker opened by too many machines starting together says so', () => {
  const { r } = base({ breakerWatts: 2300 }); const list = [0, 1, 2, 3].map((i) => DC.place.device('compute', { rack: r.id, slot: 10 + i })); for (const d of list) { ok(DC.act.connect(`${d.id}:psu1`, `${DC.strip(r.id, 'A').id}:o${5 + i(d)}`)); } function i(d) { return list.indexOf(d); }
  run(1); rent('The bakery', 8); const sv = DC.state.devices.find((d) => d.kind === 'compute' && DC.online(d)); ok(DC.act.unplug(DC.cableAt(sv.id + ':psu2').id)); DC.story.look(); for (const d of list) d.on = true; run(2);
  assert.ok(told().includes('Breaker A in Rack A opened. Too many machines started at once.')); assert.match(story.chains()[0].tip, /one by one/);
});
test('the hotel: fuel alone ends in a surge, one by one brings it back', () => {
  const g = RESCUE.build('blackout'), { at } = g; assert.deepEqual(g.spot(at), { power: 'gen/1', then: 'button/Refuel' }); assert.equal(told()[0], 'The grid failed.'); ok(G.act({ do: 'refuel', target: '1' })); run(15); assert.ok(G.st.bus); for (const s of ['A', 'B']) assert.ok(DC.strip(at.rack, s).surge && DC.strip(at.rack, s).tripped); assert.match(g.say(at), /same instant/);
  ok(DC.act.reset(DC.strip(at.rack, 'A').id)); run(2); assert.ok(DC.strip(at.rack, 'A').tripped, 'just resetting does not help'); assert.equal(g.spot(at).button, 'sequence'); ok(G.act({ do: 'sequence', target: at.rack, on: true })); assert.equal(g.spot(at).button, 'reset-rack'); for (const s of ['A', 'B']) ok(DC.act.reset(DC.strip(at.rack, s).id)); run(30); assert.ok(g.done(at), g.say(at));
});
test('the hotel: the other generator works too, and thinking ahead saves the surge', () => { const g = RESCUE.build('blackout'); ok(G.act({ do: 'sequence', target: g.at.rack, on: true })); ok(G.act({ do: 'repair-generator', target: '0' })); run(40); assert.ok(g.done(g.at)); });
test('the observatory: a vent in front or a place beside the other rack both work, a vent beside it does not', () => {
  let g = RESCUE.build('heat'); assert.match(told()[0], /no vent tile in front/); ok(DC.act.vent(9, 2)); run(60); assert.equal(g.done(g.at), false); const [x, y] = g.spot(g.at).room.slice(5).split(',').map(Number); ok(DC.act.vent(x, y)); run(60); assert.ok(g.done(g.at), g.say(g.at)); run(200); assert.ok(g.done(g.at), 'and it lasts');
  g = RESCUE.build('heat'); for (const id of g.at.need) if (DC.device(id).on) ok(DC.act.power(id, false)); run(1); const r = DC.rack(g.at.rack); ok(DC.act.moveRack(r.id, r.x + 0.8, 2.4, 'down')); for (const id of g.at.need) { ok(DC.act.power(id, true)); run(1); } run(60); assert.ok(g.done(g.at), g.say(g.at));
});
test('the photos: pulling the worn disk first loses them, the right order saves them', () => {
  let g = RESCUE.build('disk'); const swap = (slot) => { const a = { target: g.at.server, kind: 'disk', slot }; ok(G.act({ do: 'pull', ...a })); ok(G.act({ do: 'insert', ...a })); }; assert.equal(g.over(g.at), ''); swap(9); run(1); assert.match(g.over(g.at), /gone/); run(100); assert.equal(g.done(g.at), false);
  g = RESCUE.build('disk'); swap(2); swap(7); assert.match(g.hint(g.at), /Leave disk 10 alone/); run(21); swap(9); run(60); assert.equal(g.over(g.at), ''); assert.ok(g.done(g.at), g.say(g.at));
  g = RESCUE.build('disk'); swap(2); swap(7); swap(9); run(1); assert.match(g.over(g.at), /gone/, 'too hasty');
});
test('the notary: moving either side works, and a typed-in address needs a second step', () => {
  const port = (id) => { const c = DC.cableAt(id + ':eth1'); return c.a.startsWith(id) ? c.b : c.a; }; let g = RESCUE.build('neighbours'), { at } = g; ok(DC.net.setPort(port(at.mine[0]), at.net)); run(1); assert.equal(g.done(at), false); assert.ok(DC.online(DC.device(at.mine[0]))); ok(DC.net.setPort(port(at.mine[1]), at.net)); run(1); assert.equal(g.done(at), false); assert.equal(g.spot(at).net, at.mine[1]); assert.match(g.say(at), /offline now/); ok(DC.net.setHost(at.mine[1], { mode: 'dhcp' })); run(1); assert.ok(g.done(at), g.say(at));
  g = RESCUE.build('neighbours'); at = g.at; for (const id of at.theirs) ok(DC.net.setPort(port(id), at.net)); ok(DC.net.setHost(at.theirs[1], { mode: 'dhcp' })); run(1); assert.ok(g.done(at), g.say(at));
});
test('solved rescues are remembered with their best time', () => { assert.deepEqual(RESCUE.solved(), []); RESCUE.keep('disk', 50); RESCUE.keep('disk', 70); RESCUE.keep('fibre', null); assert.deepEqual(RESCUE.solved(), ['fibre', 'disk']); assert.deepEqual(RESCUE.best(), { disk: 50, fibre: 0 }); });
test('a new fibre solves the clinic, and automatic addresses solve the library', () => {
  let g = RESCUE.build('fibre'); ok(DC.act.unplug(g.at.cable)); run(1); assert.ok(g.say(g.at)); ok(DC.act.cableUp(g.at.sw)); run(1); assert.ok(g.done(g.at)); g = RESCUE.build('address'); ok(DC.net.setHost(g.at.server, { mode: 'dhcp' })); run(1); assert.ok(g.done(g.at));
});

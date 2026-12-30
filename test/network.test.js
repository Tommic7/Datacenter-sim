const test = require('node:test'), assert = require('node:assert');
const DC = require('../src/core.js'); require('../src/catalog.js'); require('../src/model.js'); require('../src/network.js');
const N = DC.net, act = DC.act, ok = (r) => { assert.ok(r.ok, r.why); return r; };
const on = (kind) => { const d = DC.place.device(kind); if (DC.catalog[kind].standing) { ok(act.cableUp(d.id)); return d; } ok(act.mount(d.id, DC.state.racks[0].id)); ok(act.cableUp(d.id)); ok(act.power(d.id, true)); return d; };
const base = () => { DC.setRules({ money: false, customers: false }); DC.newGame(); for (const d of [...DC.state.devices]) if (['switch', 'compute'].includes(d.kind)) DC.place.remove(d.id); return { sw: on('switch'), a: on('compute') }; };
const full = () => { const b = base(); b.b = on('compute'); b.poe = on('poe'); b.r = on('router'); b.ap = on('ap'); return b; };
const why = (from, to) => { const r = N.ping(from, to); assert.equal(r.ok, false); return r.why.code; };

test('the first server works straight away on the carrier’s own network', () => { const { a, sw } = base(); assert.ok(N.managed()); assert.ok(DC.online(a)); assert.ok(DC.online(sw)); assert.equal(DC.needs(a), ''); assert.match(N.now().addr.get(a.id).ip, /^10\.0\.10\./); });
test('cabling a router moves the switches behind it and nothing goes down', () => {
  const { a, b, r, poe, sw } = full(); assert.equal(N.charge(), r); assert.equal(N.managed(), false); for (const d of [a, b, r, poe, sw]) assert.ok(DC.online(d), d.name + ': ' + DC.needs(d)); assert.ok(N.ping(a.id, b.id).ok);
});
test('an access point needs a PoE switch, and Wi-Fi devices get Wi-Fi addresses', () => {
  const { ap } = full(); assert.ok(DC.running(ap)); assert.ok(DC.online(ap)); N.move(ap.id, 9.5, 2.5); assert.equal(N.air('w1').ap, ap.id); assert.match(N.now().addr.get('w1').ip, /^10\.0\.30\./); assert.ok(N.ping('w1').ok);
  const b = base(), lone = DC.place.device('ap'); assert.equal(act.cableUp(lone.id).ok, false); ok(act.connect(lone.id + ':eth1', b.sw.id + ':p20')); assert.equal(DC.running(lone), false); assert.match(DC.needs(lone), /no power/);
});
test('Wi-Fi fades with distance and walls', () => { const { ap } = full(); N.setAp(ap.id, { pw: 5 }); N.move(ap.id, 9.5, 2.5); const near = N.air('w1').rssi; N.move('w1', 9.7, 10); const far = N.air('w1'); assert.ok(!far || far.rssi < near - 15); });
test('wrong settings break one machine, say why, and undo brings it back', () => {
  const { a, b } = full(), s = N.suggest(a.id); ok(N.setHost(a.id, { mode: 'static', ...s })); assert.ok(DC.online(a));
  ok(N.setHost(a.id, { mode: 'static', ...s, gw: '10.0.10.99' })); assert.equal(why(a.id, 'internet'), 'gwwrong'); assert.equal(DC.online(a), false); assert.ok(DC.online(b)); assert.equal(DC.needs(a), 'Its gateway is wrong'); assert.ok(DC.undo()); assert.ok(DC.online(a));
  assert.equal(N.setHost(a.id, { mode: 'static', ip: '10.0.10.255', prefix: 24, gw: '' }).ok, false);
});
test('a port in the wrong network and overlapping ranges are caught', () => {
  const { a } = full(), s = N.suggest(a.id); N.setHost(a.id, { mode: 'static', ...s }); const c = DC.cableAt(a.id + ':eth1'); N.setPort(DC.other(c, a.id + ':eth1'), 20); assert.equal(why(a.id, 'internet'), 'vlan'); assert.equal(N.setNet(20, { ip: '10.0.10.200' }).ok, false);
});
test('settings survive saving', () => { const { a } = full(); N.setHost(a.id, { mode: 'static', ip: '10.0.10.40', prefix: 24, gw: '10.0.10.1' }); DC.traffic.put(a.id, { name: 'note', bytes: 'hello' }); const s = DC.serialise(); DC.newGame(); DC.restore(s); assert.equal(N.now().addr.get(a.id).ip, '10.0.10.40'); assert.equal(N.text(DC.traffic.has(a.id)[0].bytes), 'hello'); });
test('a message crosses the game’s own cables', () => { const { a, b } = full(); DC.traffic.send({ from: a.id, to: b.id, name: 'hi', bytes: 'Are you there?' }); for (let i = 0; i < 80; i++) DC.step(0.1); assert.equal(N.text(DC.traffic.has(b.id)[0].bytes), 'Are you there?'); });
test('every way of breaking the network really breaks it and can be put back', () => {
  let s = 7; const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647, seen = new Set();
  for (let i = 0; i < 60; i++) { const { ap } = full(); N.move(ap.id, 9.5, 2.5); const r = ok(N.breakIt(rnd)); seen.add(r.fault.tell); assert.ok(r.fault.hurt.length); for (const id of r.fault.hurt) assert.ok(N.ping(id).why.text); const hurt = r.fault.hurt; ok(N.mend()); for (const id of hurt) assert.ok(N.ping(id).ok, r.fault.tell); }
  assert.ok(seen.size >= 7, [...seen].join('; '));
});
test('a jammer on the same channel costs Wi-Fi its signal', () => { const { ap } = full(); N.move(ap.id, 9.5, 2.5); N.setAp(ap.id, { band: 2, ch: 6 }); const before = N.air('w1').snr; DC.ether.add({ id: 'test-jam', x: 9.7, y: 2.4, mhz: 2437, width: 20, pw: 10 }); for (let i = 0; i < 5; i++) DC.step(0.1); const after = N.air('w1'); DC.ether.remove('test-jam'); assert.ok(!after || after.snr < before - 10); });
test('people in the building are listed for the Lab', () => { full(); const l = DC.netDevices(); assert.ok(l.some((d) => d.id === 'w1')); assert.ok(l.every((d) => Number.isFinite(d.x))); assert.ok(DC.radioWalls().length > 10); });
test('a second cable between switches is harmless with loop protection and floods without it', () => {
  const { a, sw, poe } = full(), c = ok(act.connect(sw.id + ':p20', poe.id + ':p15')).cable; assert.ok(DC.online(a)); assert.ok(N.now().standby(c.id)); N.setGuard(false); assert.equal(why(a.id, 'internet'), 'storm'); assert.equal(DC.online(sw), false); assert.match(DC.needs(sw), /ring of cables/); ok(act.unplug(c.id)); assert.ok(DC.online(a)); assert.equal(DC.needs(sw), '');
});
test('the ring can be a practice fault, and pulling the cable counts as fixing it', () => {
  let s = 3; const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647; for (let i = 0; i < 200; i++) { full(); const { fault: f } = ok(N.breakIt(rnd)); if (f.kind !== 'loop') continue; ok(act.unplug(DC.cableAt(f.to.a).id)); for (let k = 0; k < 6; k++) DC.step(0.1); assert.equal(N.cfg.fault, null); return; } assert.fail('never came up');
});

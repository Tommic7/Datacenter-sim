const test = require('node:test'), ok = require('node:assert'), P = require('../src/plant.js'); globalThis.PLANT = P; const S = require('../src/service.js');
const setup = (w = 1000, h = 800) => {
  const gear = { id: 's0', u: 5, h: 1, watts: 450, raid: 'raid5', cords: [{ side: 'A', group: 0 }, { side: 'B', group: 0 }], parts: { disk: 8, fan: 6, psu: 2, dimm: 8 } };
  const room = { racks: [{ id: 'r1', x: 0, y: 0, units: 42, openU: 0, gear: [gear] }], coolers: [{ id: 'c1', x: 1, y: 0 }] }, st = P.create(5);
  for (let i = 0; i < 60; i++) P.step(st, room, 1, { faultRate: 0, outages: 0 }); const did = [];
  const s = S.create({ st, room, id: 's0', did: (a, r) => did.push([a.do, r.ok, r.why]) }); s.layout(w, h); return { s, st, room, did, u: P.unit(st, 's0') };
};
const mid = (r) => [r.x + r.w / 2, r.y + r.h / 2];
const drag = (s, a, b) => { s.down(...a); for (let i = 1; i <= 20; i++) { s.move(a[0] + (b[0] - a[0]) * i / 20, a[1] + (b[1] - a[1]) * i / 20); s.update(.03); } s.up(...b); for (let i = 0; i < 40; i++) s.update(.03); };

for (const [name, w, h] of [['desktop', 1200, 760], ['phone', 390, 700], ['phone on its side', 760, 340]]) {
  test(`everything fits on a ${name}`, () => { const { s } = setup(w, h); for (const [kind, n] of [['disk', 8], ['fan', 6], ['psu', 2], ['dimm', 8]]) for (let i = 0; i < n; i++) { const r = s.rect(kind, i); ok.ok(r.x >= 0 && r.y >= 0 && r.x + r.w <= w && r.y + r.h <= h, `${kind}${i}`); } for (const k of P.KINDS) { const r = s.rect('spare', k); ok.ok(r.x >= 0 && r.x + r.w <= w && r.y + r.h <= h && Math.min(r.w, r.h) >= 40, `${k} ${r.w} ${r.h}`); } });
  test(`a disk is swapped by dragging on a ${name}`, () => {
    const { s, u, st, did } = setup(w, h); P.faults.get('disk').start(st, null, 's0', 1, 3); drag(s, mid(s.rect('disk', 3)), mid(s.rect('bin'))); ok.equal(u.parts.disk[3].s, 'empty', did.join());
    ok.equal(st.tray.length, 0); drag(s, mid(s.rect('spare', 'disk')), mid(s.rect('disk', 3))); ok.equal(u.parts.disk[3].s, 'new'); ok.equal(st.spares.disk, 3);
  });
}
test('a small tug does not pull a part out', () => { const { s, u } = setup(), [x, y] = mid(s.rect('disk', 0)); drag(s, [x, y], [x, y + 6]); ok.equal(u.parts.disk[0].s, 'ok'); });
test('memory stays put while the machine runs, and says why', () => { const { s, u, did } = setup(); drag(s, mid(s.rect('dimm', 0)), mid(s.rect('bin'))); ok.equal(u.parts.dimm[0].s, 'ok'); ok.deepEqual(did[0], ['pull', false, 'running']); });
test('a part dropped nowhere waits on the bench and can go back', () => {
  const { s, u, st } = setup(), home = mid(s.rect('fan', 2)); drag(s, home, [home[0], home[1] - 200]); ok.equal(st.tray.length, 1); ok.equal(u.parts.fan[2].s, 'empty');
  drag(s, mid(s.rect('tray', st.tray[0].id)), home); ok.equal(u.parts.fan[2].s, 'ok'); ok.equal(st.tray.length, 0); ok.equal(st.spares.fan, 4);
});
test('a spare dropped on the wrong or a full slot goes back to its box', () => { const { s, st, u } = setup(); drag(s, mid(s.rect('spare', 'fan')), mid(s.rect('disk', 1))); drag(s, mid(s.rect('spare', 'disk')), mid(s.rect('disk', 1))); ok.equal(st.spares.fan, 4); ok.equal(st.spares.disk, 4); ok.equal(u.parts.disk[1].s, 'ok'); });
test('one press swaps a part, for easy mode and keyboards', () => { const { s, st, u } = setup(); P.faults.get('fan').start(st, null, 's0', 1, 1); ok.ok(s.swap('fan', 1).ok); ok.equal(u.parts.fan[1].s, 'ok'); ok.equal(st.tray.length, 0); ok.equal(s.swap('dimm', 0).why, 'running'); ok.equal(u.parts.dimm[0].s, 'ok'); });
test('one press never pulls a part when there is no spare for it', () => { const { s, st, u } = setup(); st.spares.disk = 0; ok.equal(s.swap('disk', 0).why, 'no-spare'); ok.equal(u.parts.disk[0].s, 'ok'); });
test('the power button switches the machine', () => { const { s, st, room } = setup(), b = mid(s.rect('power')); s.down(...b); s.up(...b); P.step(st, room, 1, { faultRate: 0 }); ok.equal(P.unit(st, 's0').state, 'off'); });
test('fans spin down slowly instead of stopping dead', () => { const { s, u, st } = setup(); for (let i = 0; i < 60; i++) s.update(.05); const v = s.spin(0); ok.ok(v > 5); P.faults.get('fan').start(st, null, 's0', 1, 0); s.update(.05); ok.ok(s.spin(0) > v * .5); for (let i = 0; i < 200; i++) s.update(.05); ok.ok(s.spin(0) < .1); });

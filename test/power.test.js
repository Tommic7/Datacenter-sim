const test = require('node:test'), ok = require('node:assert'), P = require('../src/plant.js'); globalThis.PLANT = P; const S = require('../src/power.js');
const setup = (w = 1200, h = 760, coolers = 2, racks = 1) => {
  const gear = (r) => Array.from({ length: 6 }, (_, i) => ({ id: `${r}s${i}`, u: i + 1, h: 1, watts: 450, cords: [{ side: 'A', group: i }, { side: 'B', group: i }] }));
  const room = { racks: Array.from({ length: racks }, (_, i) => ({ id: 'r' + i, name: 'Rack ' + (i + 1), x: i, y: 0, units: 42, openU: 0, gear: gear('r' + i) })), coolers: Array.from({ length: coolers }, (_, i) => ({ id: 'c' + i, x: i, y: 0 })) }, st = P.create(5), run = (n) => { for (let i = 0; i < n * 4; i++) { P.step(st, room, .25, { faultRate: 0, outages: 0 }); s.update(.25); } }, did = [];
  const s = S.create({ st, room, did: (a, r) => did.push([a.do, r.ok, r.why]) }); s.layout(w, h); run(60); return { s, st, room, run, did };
};
const tap = (s, r) => { const x = r.x + r.w / 2, y = r.y + r.h / 2; s.down(x, y); s.up(x, y); };
const press = (s, text) => { const b = s.buttons().find((x) => x.label === text); ok.ok(b, `no "${text}" in ${s.buttons().map((x) => x.label)}`); tap(s, b); };
for (const [name, w, h] of [['desktop', 1200, 760], ['phone', 390, 700], ['small phone', 320, 560], ['phone on its side', 760, 340]]) for (const n of [1, 2, 4]) test(`everything fits a finger on a ${name} with ${n} air handlers`, () => {
  const { s } = setup(w, h, n), seen = []; const check = (r, label) => { ok.ok(r.x >= 0 && r.y >= 0 && r.x + r.w <= w + .01 && r.y + r.h <= h + .01, `${label} ${JSON.stringify(r)}`); ok.ok(r.w >= 34 && r.h >= 40, `${label} small ${r.w} ${r.h}`); for (const [l, q] of seen) ok.ok(r.x >= q.x + q.w - .01 || q.x >= r.x + r.w - .01 || r.y >= q.y + q.h - .01 || q.y >= r.y + r.h - .01, `${label} covers ${l}`); seen.push([label, r]); };
  for (const id of s.nodes()) check(s.rect(id), id); for (const side of ['A', 'B']) for (const g of [0, 1, 2, 3, 4, 5, 'main']) check(s.rect(`breaker/${side}/${g}`), side + g);
});
test('a stopped air handler is repaired by switching it off, fixing it and switching it on', () => {
  const { s, st, run, room } = setup(); P.faults.get('cooler-fan').start(st, room, 'c0'); run(1); tap(s, s.rect('cooler/c0')); press(s, 'Switch off'); run(1); press(s, 'Replace belt'); press(s, 'Switch on'); run(30); ok.ok(st.coolers.c0.flow > 7000); ok.deepEqual(P.alerts(st, room), []);
});
test('a stuck generator is started by hand', () => { const { s, st, room, run } = setup(); P.faults.get('grid').start(st, room); for (let i = 0; i < 60; i++) P.step(st, room, .5, { faultRate: 0, outages: 0, genFail: 1 }); tap(s, s.rect('gen/0')); press(s, 'Start by hand'); run(15); ok.equal(st.gens[0].state, 'on'); });
test('tapping a breaker opens it, and a hot one springs back', () => {
  const { s, st, run, did } = setup(); tap(s, s.rect('breaker/A/2')); ok.equal(st.racks.r0.feeds.A.g[2].on, false); ok.ok(s.lever('A', 2) > .9); run(2); ok.ok(s.lever('A', 2) < .05);
  tap(s, s.rect('breaker/A/2')); ok.equal(st.racks.r0.feeds.A.g[2].on, true); tap(s, s.rect('breaker/A/2')); st.racks.r0.feeds.A.g[2].h = 1.2; tap(s, s.rect('breaker/A/2')); ok.deepEqual(did.at(-1), ['reset-breaker', false, 'hot']);
});
test('the breaker panel follows the chosen rack', () => { const { s, st } = setup(1200, 760, 2, 3); tap(s, s.rect('next')); ok.equal(s.rack, 'r1'); tap(s, s.rect('breaker/B/0')); ok.equal(st.racks.r1.feeds.B.g[0].on, false); s.rack = 'gone'; s.update(.1); ok.equal(s.rack, 'r0'); });
test('an empty room draws no breakers and does not fail', () => { const { s } = setup(390, 700, 0, 0); s.update(.1); ok.equal(s.rack, null); ok.equal(s.rect('breaker/A/0'), null); s.down(200, 600); s.up(200, 600); });

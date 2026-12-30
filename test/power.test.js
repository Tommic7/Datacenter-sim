const test = require('node:test'), ok = require('node:assert'), P = require('../src/plant.js'); globalThis.PLANT = P; const S = require('../src/power.js');
const setup = (w = 1200, h = 760, coolers = 2, racks = 1) => {
  const gear = (r) => Array.from({ length: 6 }, (_, i) => ({ id: `${r}s${i}`, u: i + 1, h: 1, watts: 450, cords: [{ side: 'A', group: 0 }, { side: 'B', group: 0 }] }));
  const room = { racks: Array.from({ length: racks }, (_, i) => ({ id: 'r' + i, name: 'Rack ' + (i + 1), x: i, y: 0, units: 42, openU: 0, groups: 1, gear: gear('r' + i) })), coolers: Array.from({ length: coolers }, (_, i) => ({ id: 'c' + i, x: i, y: 0 })) }, st = P.create(5), run = (n) => { for (let i = 0; i < n * 4; i++) { P.step(st, room, .25, { faultRate: 0, outages: 0 }); s.update(.25); } }, did = [];
  const s = S.create({ st, room, did: (a, r) => did.push([a.do, r.ok, r.why]) }); s.layout(w, h); run(60); return { s, st, room, run, did };
};
const tap = (s, r) => { const x = r.x + r.w / 2, y = r.y + r.h / 2; s.down(x, y); s.up(x, y); };
const press = (s, text) => { const b = s.buttons().find((x) => x.label === text); ok.ok(b, `no "${text}" in ${s.buttons().map((x) => x.label)}`); tap(s, b); };
for (const [name, w, h] of [['desktop', 1200, 760], ['phone', 390, 700], ['small phone', 320, 560], ['phone on its side', 760, 340]]) for (const n of [1, 2, 4]) test(`everything fits a finger on a ${name} with ${n} air handlers`, () => {
  const { s } = setup(w, h, n, 9), seen = []; const check = (r, label) => { ok.ok(r.x >= 0 && r.y >= 0 && r.x + r.w <= w + .01 && r.y + r.h <= h + .01, `${label} ${JSON.stringify(r)}`); ok.ok(r.w >= 34 && r.h >= 40, `${label} small ${r.w} ${r.h}`); for (const [l, q] of seen) ok.ok(r.x >= q.x + q.w - .01 || q.x >= r.x + r.w - .01 || r.y >= q.y + q.h - .01 || q.y >= r.y + r.h - .01, `${label} covers ${l}`); seen.push([label, r]); };
  for (const id of s.nodes()) check(s.rect(id), id); const shown = s.shown(); ok.ok(shown.length >= 4); for (const side of ['A', 'B']) for (const r of shown) check(s.rect(`breaker/${r}/${side}`), side + r); check(s.rect('prev'), 'prev'); check(s.rect('next'), 'next');
});
test('a stopped air handler is repaired by switching it off, fixing it and switching it on', () => {
  const { s, st, run, room } = setup(); P.faults.get('cooler-fan').start(st, room, 'c0'); run(1); tap(s, s.rect('cooler/c0')); press(s, 'Switch off'); run(1); press(s, 'Replace belt'); press(s, 'Switch on'); run(30); ok.ok(st.coolers.c0.flow > 7000); ok.deepEqual(P.alerts(st, room), []);
});
test('a stuck generator is started by hand', () => { const { s, st, room, run } = setup(); P.faults.get('grid').start(st, room); for (let i = 0; i < 60; i++) P.step(st, room, .5, { faultRate: 0, outages: 0, genFail: 1 }); tap(s, s.rect('gen/0')); press(s, 'Start by hand'); run(15); ok.equal(st.gens[0].state, 'on'); });
test('tapping a breaker opens it, and a hot one springs back', () => {
  const { s, st, run, did } = setup(), F = () => st.racks.r0.feeds.A.g[0]; tap(s, s.rect('breaker/r0/A')); ok.equal(F().on, false); ok.ok(s.lever('r0', 'A') > .9); run(2); ok.ok(s.lever('r0', 'A') < .05);
  tap(s, s.rect('breaker/r0/A')); ok.equal(F().on, true); tap(s, s.rect('breaker/r0/A')); F().h = 1.2; tap(s, s.rect('breaker/r0/A')); ok.deepEqual(did.at(-1), ['reset-breaker', false, 'hot']);
});
test('many racks are spread over pages, and a removed rack does not leave an empty page', () => {
  const { s, st, room } = setup(390, 700, 2, 9), first = s.shown(); tap(s, s.rect('next')); const second = s.shown(); ok.ok(second.length && !second.some((r) => first.includes(r))); tap(s, s.rect(`breaker/${second[0]}/B`)); ok.equal(st.racks[second[0]].feeds.B.g[0].on, false);
  room.racks.length = 2; s.update(.1); ok.deepEqual(s.shown(), ['r0', 'r1']); ok.equal(s.rect('next'), null);
});
test('an empty room draws no breakers and does not fail', () => { const { s } = setup(390, 700, 0, 0); s.update(.1); ok.deepEqual(s.shown(), []); ok.equal(s.rect('breaker/r0/A'), null); s.down(200, 600); s.up(200, 600); });
test('an empty place offers a generator, and a feed offers bigger batteries', () => {
  for (const [w, h] of [[1200, 760], [390, 700], [320, 560], [760, 340]]) {
    const { room, run } = setup(), st = P.create(3, 'bare'), paid = [], s = S.create({ st, room, price: (a) => ({ 'buy-generator': '€6,500', 'buy-battery': '€2,400', 'sell-generator': '€3,250' })[a.do], act: (a) => { paid.push(a.do); return P.act(st, room, a); } }); s.layout(w, h); for (let i = 0; i < 20; i++) P.step(st, room, .5, { faultRate: 0, outages: 0 });
    tap(s, s.rect('gen/0')); press(s, 'Buy for €6,500'); ok.equal(st.gens[0].state, 'idle'); press(s, 'Sell for €3,250'); ok.equal(st.gens[0].state, 'none'); tap(s, s.rect('feed/A')); ok.match(s.about('feed/A').text, /\d+ (seconds|min)/); press(s, 'Bigger batteries, €2,400'); ok.equal(st.feeds.A.size, 2); ok.deepEqual(paid, ['buy-generator', 'sell-generator', 'buy-battery']);
    for (const b of s.buttons()) ok.ok(b.x + b.w <= w && b.y + b.h <= h, `${b.label} on ${w}`); ok.ok(run);
  }
});

const test = require('node:test'), assert = require('node:assert/strict');
const { createHistory, createEvents, createShelf, encode, decode, verdict, seeded } = require('../src/sandbox.js').core;

function room(n = 4) { // a pretend datacenter: machines, one feed
  const g = { up: {}, feed: true, calls: [] }; for (let i = 0; i < n; i++) g.up['m' + i] = true;
  g.faults = [
    { id: 'feed', name: 'Feed fails', start() { g.feed = false; }, stop() { g.feed = true; } },
    { id: 'dead', name: 'Machine dies', target: 'machine', start(t, s) { g.up[t] = false; g.calls.push([t, s]); }, stop(t) { if (t in g.up) g.up[t] = true; }, over: (t) => g.up[t] },
    { id: 'blip', name: 'Instant', start() { g.up.m0 = false; } },
  ];
  g.io = { faults: () => g.faults, targets: () => Object.keys(g.up).map((id) => ({ id, name: id })), status: () => ({ up: g.feed ? Object.values(g.up).filter(Boolean).length : 0, total: Object.keys(g.up).length }), start: (f, t, s) => f.start(t, s), stop: (f, t) => f.stop(t) };
  g.ev = createEvents(g.io, seeded(1)); g.run = (s, dt = .5) => { for (let i = 0; i < s; i += dt) g.ev.tick(dt); }; return g;
}

test('undo and redo walk through layouts and ignore non-changes', () => {
  let s = { a: 1 }; const h = createHistory(() => s, (x) => { s = x; });
  assert.equal(h.commit('nothing'), false); s = { a: 2 }; h.commit('two'); s = { a: 3 }; h.commit('three');
  assert.equal(h.undo(), 'three'); assert.deepEqual(s, { a: 2 }); assert.equal(h.undo(), 'two'); assert.deepEqual(s, { a: 1 }); assert.equal(h.undo(), null);
  assert.equal(h.redo(), 'two'); assert.deepEqual(s, { a: 2 }); s = { a: 9 }; h.commit('nine'); assert.equal(h.canRedo, false); h.undo(); assert.deepEqual(s, { a: 2 });
});
test('undo history is capped', () => { let s = 0; const h = createHistory(() => s, (x) => { s = x; }, 3); for (s = 1; s < 10; s++) h.commit('x'); s = 9; let n = 0; while (h.undo() != null) n++; assert.equal(n, 3); });
test('an event runs for its time, then reports what it did', () => {
  const g = room(); g.ev.fire({ id: 'feed', lasts: 10 }); assert.equal(g.feed, false); g.run(9); assert.equal(g.feed, false); g.run(8);
  assert.equal(g.feed, true); const r = g.ev.report; assert.equal(r.hit, 4); assert.ok(Math.abs(r.down - 10) < 1, r.down); assert.equal(g.ev.incident, null);
});
test('a delayed event waits and can be cancelled', () => {
  const g = room(); const k = g.ev.fire({ id: 'feed', delay: 5 }); g.run(4); assert.equal(g.feed, true); g.ev.stop(k); g.run(5); assert.equal(g.feed, true);
});
test('time standing still changes nothing', () => { const g = room(); g.ev.fire({ id: 'feed', delay: 1 }); for (let i = 0; i < 99; i++) g.ev.tick(0); assert.equal(g.feed, true); });
test('the same event cannot start twice on one target, and random picks a free one', () => {
  const g = room(2); assert.ok(g.ev.fire({ id: 'feed' })); assert.equal(g.ev.fire({ id: 'feed' }), null);
  assert.ok(g.ev.fire({ id: 'dead' })); assert.ok(g.ev.fire({ id: 'dead' })); assert.equal(g.ev.fire({ id: 'dead' }), null); assert.notEqual(g.calls[0][0], g.calls[1][0]);
});
test('a repair by the player ends the event', () => { const g = room(); g.ev.fire({ id: 'dead', target: 'm1' }); g.run(5); g.up.m1 = true; g.run(5); assert.equal(g.ev.active.length, 0); assert.equal(g.ev.report.hit, 1); });
test('removing the broken machine ends the event', () => { const g = room(); g.ev.fire({ id: 'dead', target: 'm1' }); g.run(2); delete g.up.m1; g.run(5); assert.equal(g.ev.active.length, 0); assert.ok(g.ev.report); });
test('an instant event stays open until things recover', () => { const g = room(); g.ev.fire({ id: 'blip' }); g.run(20); assert.equal(g.ev.report, null); g.up.m0 = true; g.run(5); assert.equal(g.ev.report.hit, 1); });
test('replay repeats targets and timing and compares', () => {
  const g = room(); g.ev.fire({ id: 'dead', target: 'm2', severity: 3, lasts: 6 }); g.ev.fire({ id: 'feed', delay: 3, lasts: 6 }); g.run(20); const first = g.ev.report; assert.equal(first.steps.length, 2);
  g.ev.replay(); g.run(25); const second = g.ev.report; assert.deepEqual(g.calls, [['m2', 3], ['m2', 3]]); assert.equal(second.steps.length, 2); assert.ok(Math.abs(second.lost - first.lost) < 4); assert.equal(second.before.hit, first.hit);
  g.faults[0].start = () => {}; g.ev.replay(); g.run(25); assert.match(verdict(g.ev.report).than, /Better/);
});
test('surprises start on their own, never crowd, and stop when switched off', () => {
  const g = room(20); g.faults.pop(); g.ev.setSurprise(true, 10); let most = 0, any = 0; for (let i = 0; i < 2000; i++) { g.ev.tick(.5); most = Math.max(most, g.ev.active.length); any += g.ev.active.length; }
  assert.ok(any > 0); assert.ok(most <= 3); g.ev.setSurprise(false); g.run(200); assert.equal(g.ev.active.length, 0);
});
test('clear undoes every active event', () => { const g = room(); g.ev.fire({ id: 'feed' }); g.ev.fire({ id: 'dead' }); g.ev.clear(); assert.equal(g.io.status().up, 4); assert.equal(g.ev.report, null); });
test('layout codes survive the trip and bad ones are refused', async () => {
  const l = { racks: Array.from({ length: 300 }, (_, i) => ({ i, name: 'Räck ' + i })) }, c = await encode('Mine', l); assert.deepEqual(await decode(` ${c.slice(0, 30)}\n${c.slice(30)} `), { name: 'Mine', layout: l });
  await assert.rejects(decode('hello'), /not a layout code/); await assert.rejects(decode(c.slice(0, -20)), /damaged/);
  await assert.rejects(decode(await encode('bomb', { x: 'a'.repeat(3e6) })), /damaged/);
});
test('the shelf keeps one of each name and reports a full disk', () => {
  const d = {}, s = createShelf({ getItem: (k) => d[k] ?? null, setItem: (k, v) => { d[k] = v; } }); s.save('A', { v: 1 }, 1); s.save('B', {}, 2); s.save('A', { v: 2 }, 3);
  assert.deepEqual(s.list().map((x) => x.name), ['A', 'B']); assert.equal(s.get('A').layout.v, 2); s.remove('A'); assert.equal(s.list().length, 1);
  assert.equal(createShelf({ getItem: () => null, setItem() { throw new Error('full'); } }).save('A', {}), null);
});

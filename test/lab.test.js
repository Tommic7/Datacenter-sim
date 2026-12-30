const test = require('node:test'), eq = require('node:assert/strict'), Lab = require('../src/lab.js'), { Ether } = require('../src/radio.js'), { Traffic } = require('../src/traffic.js'), { NET } = require('../src/net.js');
const seeded = (a = 7) => () => { a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
const make = (o = {}) => Lab.create({ rnd: seeded(), ether: new Ether({ rnd: seeded(3) }), ...o });
const chain = (L, ...list) => { const g = list.map(([k, p, x = 1, y = 1]) => L.add(k, x, y, p)); for (let i = 1; i < g.length; i++) L.wire(g[i - 1].id, g[i].id); return g; };
const shown = (g) => (g.s.show ? Lab.read(g.s.show) : null);
/* pushes text through some gadgets and returns what comes out */
const through = (s, ...list) => { const L = make(), g = chain(L, ['note', { text: s }], ...list, ['screen']); L.act(g[0]); L.tick(20); return shown(g[g.length - 1]); };

test('every gadget has a name, a group and working defaults', () => { for (const [id, k] of Object.entries(Lab.KINDS)) { eq.ok(k.n && k.g && k.d, id); eq.ok(!k.i || k.take, id); const L = make({ traffic: new Traffic({ net: () => null }), host: { actions: () => [] } }), g = L.add(id, 1, 1); if (k.i) k.take(L, g, Lab.text('5'), 'x'); L.tick(1); } });
test('any gadget that sends can feed any gadget that takes, with any bytes', () => {
  let n = 0; const wild = [Lab.text(''), Lab.text('go 12'), { type: 'picture', bytes: Uint8Array.from({ length: 72 }, (_, i) => i * 7) }, { type: 'tune', bytes: new Uint8Array(16) }];
  for (const [a, ka] of Object.entries(Lab.KINDS)) for (const [b, kb] of Object.entries(Lab.KINDS)) { if (!ka.o || !kb.i) continue; const L = make({ host: { machines: () => [], sensors: () => [], actions: () => [] }, traffic: new Traffic({ net: () => ({ ping: () => null }) }) }), p = L.add(a, 1, 1), q = L.add(b, 2, 2); eq.ok(L.wire(p.id, q.id)); wild.forEach((m) => L.emit(p, m)); L.tick(3); n++; }
  eq.ok(n > 500, 'pairs: ' + n);
});
test('ciphers undo themselves and hide the message', () => { eq.notEqual(through('hello', ['cipher', { key: 'k' }]), 'hello'); eq.equal(through('hello', ['cipher', { key: 'k1' }], ['cipher', { key: 'k1' }]), 'hello'); eq.notEqual(through('hello', ['cipher', { key: 'k1' }], ['cipher', { key: 'k2' }]), 'hello'); eq.equal(through('xyz ABC', ['shift', { by: 3 }]), 'abc DEF'); eq.equal(through('abc', ['shift', { by: 3 }], ['shift', { by: -3 }]), 'abc'); });
test('morse goes both ways', () => { eq.equal(through('SOS 1', ['morse']), '... --- ... / .----'); eq.equal(through('Hi rack 7', ['morse'], ['morse', { back: 1 }]), 'HI RACK 7'); });
test('maths, words, counting and rules', () => { eq.equal(through('temp 21.5', ['maths', { op: '*', by: 2 }], ['join', { a: 'x', b: '' }]), 'x43'); eq.equal(through('31', ['only', { op: '>', v: '30' }]), '31'); eq.equal(through('29', ['only', { op: '>', v: '30' }]), null); eq.equal(through('no number', ['only', { op: '<', v: '30' }]), null); eq.equal(through('abc', ['flip']), 'cba'); });
test('checksum notices one flipped bit', () => { eq.equal(through('ok', ['seal'], ['seal', { back: 1 }]), 'ok'); eq.equal(through('ok', ['seal'], ['flip'], ['seal', { back: 1 }]), null); });
test('three copies survive damage to one of them', () => { const L = make(), g = chain(L, ['guard', { back: 1 }], ['screen']); L.emit({ id: 'none', s: {} }, Lab.text('')); Lab.KINDS.guard.take(L, g[0], Lab.text('rackrXckrack')); L.tick(2); eq.equal(shown(g[1]), 'rack'); });

const radio = (d, o = {}) => { const L = make(), n = L.add('note', 1, 1, { text: o.text || 'the quick brown fox jumps over the lazy dog' }), t = L.add('tx', 1, 1, { band: 2450, pw: 0, ...o.tx }), r = L.add('rx', 1 + d, 1, { band: 2450, ...o.rx }), s = L.add('screen', 1 + d, 2); L.wire(n.id, t.id); L.wire(r.id, s.id); if (o.also) o.also(L); L.act(n); L.tick(8); return { L, r, s, n, out: shown(s) }; };
test('radio carries text cleanly up close', () => { const x = radio(3); eq.equal(x.out, 'the quick brown fox jumps over the lazy dog'); eq.equal(x.r.s.heard.flips, 0); });
test('a jammer garbles or silences it, and walls weaken it', () => { const x = radio(6, { also: (L) => L.add('jam', 8, 1, { band: 2450, pw: 0 }) }); eq.notEqual(x.out, 'the quick brown fox jumps over the lazy dog'); eq.ok(x.r.s.heard.jammed); const w = radio(6, { also: (L) => L.add('wall', 4, 1, { mat: 'conc' }) }); eq.ok(w.r.s.heard.rssi < radio(6).r.s.heard.rssi - 10); });
test('a receiver on another channel hears nothing', () => { eq.equal(radio(2, { rx: { ch: 3 } }).out, null); });
test('every Wi-Fi channel can be jammed from the Lab', () => {
  for (const [band, lab, list] of [[2, 2450, [1, 6, 11]], [5, 5500, [36, 52, 100, 149]]]) for (const n of list) { const mhz = band === 2 ? 2407 + 5 * n : 5030 + 5 * n, width = band === 2 ? 20 : 80, hit = [1, 2, 3, 4, 5, 6, 7, 8].filter((ch) => { const L = make(); L.add('jam', 1, 1, { band: lab, ch }); return L.ether.power(2, 1, { mhz, width }) > 0; }); eq.ok(hit.length, 'channel ' + n); }
});
test('two senders at once collide', () => { const x = radio(5, { also: (L) => { const n = L.add('button', 7, 1), t = L.add('tx', 7, 1, { band: 2450, pw: 0 }); L.wire(n.id, t.id); L.act(n); } }); eq.ok(x.r.s.heard.jammed); });
test('the sender is only on the air while it sends', () => { const x = radio(3); eq.equal([...x.L.ether.list.values()].filter((e) => e.on).length, 0); });

test('a file crosses the real network, a tap copies it, and delivery is reported', () => {
  const w = { nodes: [['sw', 'switch', 10], ['s1', 'host'], ['s2', 'host']].map(([id, kind, vlan]) => ({ id, kind, vlan, name: id, up: true })), links: [{ id: 'c1', a: 's1:n1', b: 'sw:1' }, { id: 'c2', a: 's2:n1', b: 'sw:2' }], ifaces: ['s1', 's2'].map((s) => ({ id: s, node: s, name: s, ports: [s + ':n1'] })), cfg: { nets: [{ id: 10, name: 'N', ip: '10.0.10.1', prefix: 24, dhcp: false }], port: {}, host: { s1: { mode: 'static', ip: '10.0.10.21', prefix: 24, gw: '' }, s2: { mode: 'static', ip: '10.0.10.22', prefix: 24, gw: '' } } } };
  const net = NET.build(w), traffic = new Traffic({ net: () => net, rnd: seeded() }), L = make({ traffic, host: { machines: () => [{ id: 's1' }, { id: 's2' }] } });
  const [n, s, o] = chain(L, ['note', { text: 'real bytes' }], ['send', { from: 's1', to: 's2' }], ['screen']), [, a] = chain(L, ['tap', { at: 'sw' }], ['screen']), [, b] = chain(L, ['inbox', { at: 's2' }], ['screen']);
  L.act(n); for (let i = 0; i < 300; i++) { traffic.step(1 / 30); L.tick(1 / 30); } eq.equal(shown(o), 'delivered'); eq.equal(shown(a), 'real bytes'); eq.equal(shown(b), 'real bytes'); eq.equal(s.s.jobs.length, 0);
});
test('sensors feed rules and rules work the room', () => { let t = 20, hits = []; const L = make({ host: { sensors: () => [{ id: 't', name: 'Temp', read: () => t }], actions: () => [{ id: 'fan', name: 'Fan', run: (x) => { hits.push(x); } }] } }); chain(L, ['sensor'], ['only', { op: '>', v: '30' }], ['act']); L.tick(5); eq.deepEqual(hits, []); t = 34.26; L.tick(5); eq.deepEqual(hits, ['34.3']); });
test('a robot stays in the room, bumps, and carries what rides on it', () => { const L = make(), r = L.add('robot', 5, 5, { v: 5 }), c = L.add('rx', 5.2, 5); L.settle(c); eq.equal(c.on, r.id); L.add('wall', 9, 6, { len: 20 }); for (let i = 0; i < 3000; i++) { L.tick(1 / 30); eq.ok(r.x >= 0 && r.x <= 9.01 && r.y >= 0 && r.y <= 12, `${r.x},${r.y}`); } eq.ok(r.s.hit > 0); eq.ok(Math.abs(c.x - r.x - .2) < 1e-6); });
test('both, turns and limiter', () => {
  const L = make(), a = L.add('button', 1, 1), b = L.add('button', 1, 1), k = L.add('both', 1, 1), s = L.add('screen', 1, 1); L.wire(a.id, k.id); L.wire(b.id, k.id); L.wire(k.id, s.id); L.act(a); L.act(a); L.tick(2); eq.equal(shown(s), null); L.act(b); L.tick(2); eq.equal(shown(s), 'go');
  const M = make(), n = M.add('button', 1, 1), t = M.add('turns', 1, 1), p = M.add('count', 1, 1), q = M.add('count', 1, 1); M.wire(n.id, t.id); M.wire(t.id, p.id); M.wire(t.id, q.id); for (let i = 0; i < 6; i++) M.act(n); M.tick(3); eq.deepEqual([p.s.n, q.s.n], [3, 3]);
});
test('a loop keeps going without running away', () => { const L = make(), a = L.add('join', 1, 1, { b: '' }), b = L.add('join', 2, 1, { b: '' }), c = L.add('join', 3, 1, { b: '' }); for (const x of [a, b, c]) for (const y of [a, b, c]) L.wire(x.id, y.id); L.emit(a, Lab.text('x')); L.tick(60); eq.ok(L.flying.length <= 250); eq.ok(L.flying.length > 0); });
test('saving and loading keeps everything; junk is dropped', () => {
  const L = make(); for (const e of Lab.EXAMPLES) if (L.has(e.need)) Lab.example(L, e.id); const s = JSON.parse(JSON.stringify(L.snapshot())), M = make(); M.restore(s); eq.deepEqual(JSON.parse(JSON.stringify(M.snapshot())), s); eq.ok(!s.things.some((t) => M.get(t.id) == null)); const id = M.add('lamp', 1, 1).id; eq.ok(!s.things.some((t) => t.id === id));
  const J = make(); for (const bad of [null, 5, {}, { things: 'x', wires: 3 }, { things: [null, { id: 'g1', kind: 'constructor' }, { id: 'g2', kind: 'note', x: 'NaN', y: 1e99, p: { text: { a: 1 } } }, { id: '<b>', kind: 'lamp' }, { id: 'g3', kind: 'clock', p: { every: -5 } }], wires: [['g2', 'g9'], 'q', ['g3', 'g2']] }]) J.restore(bad); eq.equal(J.all().length, 2); eq.equal(J.get('g3').p.every, 1); eq.equal(J.wires.length, 1); J.tick(5);
});
test('removing a gadget takes its wires and its radio with it', () => { const L = make(), [a, j] = chain(L, ['button'], ['jam']); eq.equal(L.ether.list.size, 1); L.remove(j.id); eq.equal(L.wires.length, 0); eq.equal(L.ether.list.size, 0); L.act(a); L.tick(1); });
const bitsOff = (m, want) => { const a = Lab.text(want).bytes; let n = Math.abs(m.bytes.length - a.length) * 8; a.forEach((v, i) => { for (let d = v ^ (m.bytes[i] || 0); d; d >>= 1) n += d & 1; }); return n; };
test('the drawing example is clean where it starts and ruined beside the microwave', () => {
  const L = make(), [d, , r] = Lab.example(L, 'picture'), send = () => { L.act(d); L.tick(6); return r.s.heard; }; eq.ok(send().ber < .002, 'start'); L.move(r, 16, 4.2); const b = send(); eq.ok(b.jammed && b.ber > .1, 'end ' + b.ber);
});
test('the jammer example is damaged, and voting repairs most of it', () => {
  let raw = 0, fixed = 0; for (let i = 0; i < 12; i++) { const L = make({ ether: new Ether({ rnd: seeded(i + 50) }) }), g = Lab.example(L, 'jam'), s = 'Hello from the lab'; L.act(g[0]); L.tick(8); raw += g[3].s.heard.flips / 3; fixed += bitsOff(g[5].s.show, s); } eq.ok(raw / 12 > 1, 'raw ' + raw / 12); eq.ok(fixed < raw / 4, `raw ${raw} fixed ${fixed}`);
});

test('a file on four disks survives losing any one, and not two', () => {
  const R = Lab.RAID, pic = { type: 'picture', bytes: Lab.unhex(Lab.KINDS.draw.p[0].d) }, fresh = (m = pic) => R.store(R.load(''), m), same = (a, m = pic) => eq.deepEqual([...R.open(a).bytes], [...m.bytes]);
  for (const m of [pic, Lab.text(''), Lab.text('x'), Lab.text('A longer message, over many stripes. '.repeat(9))]) { same(fresh(m), m); eq.equal(R.wrong(fresh(m)), 0); for (let d = 0; d < 4; d++) { const a = fresh(m); a.disks[d] = null; same(a, m); eq.equal(R.open(a).lost, 0); a.disks[d] = new Uint8Array(0); let n = 0; while (R.rebuild(a)) { n++; same(a, m); } eq.equal(n, R.stripes(a)); eq.deepEqual(R.save(a), R.save(fresh(m))); } }
  for (let d = 0; d < 4; d++) for (let e = d + 1; e < 4; e++) { const a = fresh(); a.disks[d] = a.disks[e] = null; const r = R.open(a); eq.ok(r.lost > 0 && r.lost < 24); a.disks[d] = new Uint8Array(0); eq.equal(R.rebuild(a), false); }
});
test('one flipped bit on a disk changes one dot, and the parity notices', () => {
  const R = Lab.RAID, pic = { type: 'picture', bytes: new Uint8Array(72) }, dots = (b) => b.reduce((n, v) => n + v.toString(2).replace(/0/g, '').length, 0);
  for (let s = 0; s < 8; s++) for (let d = 0; d < 4; d++) { const a = R.store(R.load(''), pic); R.flip(a, d, s * 3 + 1, 5); eq.equal(dots(R.open(a).bytes), R.parity(s) === d ? 0 : 1); eq.equal(R.wrong(a), 1); }
});
test('the disk gadget passes on what the disks hold, rebuilds, and is saved', () => {
  const L = make(), [n, a, o] = chain(L, ['note', { text: 'keep this safe' }], ['array'], ['screen']); L.act(n); L.tick(3); eq.equal(shown(o), 'keep this safe'); L.pull(a, 1); L.tick(2); eq.equal(shown(o), 'keep this safe'); L.pull(a, 1); const M = make(); M.restore(JSON.parse(JSON.stringify(L.snapshot()))); L.tick(20); eq.equal(a.s.say, 'All four disks agree'); M.tick(20); eq.equal(M.all()[1].p.disks, a.p.disks);
  L.pull(a, 0); L.pull(a, 2); L.tick(2); eq.notEqual(shown(o), 'keep this safe'); for (const bad of ['', 'x/9999999/zz', 'text/50/ffff/x/x/' + 'ab'.repeat(9999), null, {}]) { L.set(a, 'disks', bad); L.act(a); L.tick(2); }
});

const test = require('node:test'), eq = require('node:assert/strict'), { NET } = require('../src/net.js'), { WIFI, Ether } = require('../src/radio.js'), { Traffic, crc32, toBytes, toText } = require('../src/traffic.js');
const nets = () => [{ id: 10, name: 'Servers', ip: '10.0.10.1', prefix: 24, dhcp: false }, { id: 20, name: 'Management', ip: '10.0.20.1', prefix: 24, dhcp: true }, { id: 30, name: 'Wi-Fi', ip: '10.0.30.1', prefix: 24, dhcp: true }];
const st = (ip, prefix = 24, gw = '10.0.10.1') => ({ mode: 'static', ip, prefix, gw });
function world() {
  const n = (id, kind, vlan) => ({ id, kind, vlan, name: id, up: true });
  return {
    nodes: [n('rt', 'router', 20), n('l1', 'switch', 10), n('m1', 'switch', 20), n('pp', 'patch'), n('s1', 'host'), n('s2', 'host'), n('W1', 'ap'), n('ph', 'client')],
    links: [['c1', 'l1:q1', 'rt:q1'], ['c2', 'm1:r48', 'rt:g1'], ['c3', 'rt:q4', 'pp:l1'], ['c4', 's1:n1', 'l1:s1'], ['c5', 's2:n1', 'l1:s2'], ['c6', 's1:bmc', 'm1:r1'], ['c7', 'W1:eth', 'm1:r2']].map(([id, a, b]) => ({ id, a, b })),
    ifaces: [{ id: 's1', node: 's1', name: 's1', ports: ['s1:n1'] }, { id: 's2', node: 's2', name: 's2', ports: ['s2:n1'] }, { id: 's1/bmc', node: 's1', name: 's1 BMC', ports: ['s1:bmc'], dhcp: true }, { id: 'ph', node: 'ph', name: 'phone', air: { ap: 'W1', snr: 30, rate: 200 }, dhcp: true }],
    cfg: { nets: nets(), port: {}, host: { s1: st('10.0.10.21'), s2: st('10.0.10.22') } },
  };
}
const ping = (w, a, b) => NET.build(w).ping(a, b), code = (w, a, b) => { const r = ping(w, a, b); return r.ok ? 'ok' : r.why.code; };
const link = (w, id) => w.links.find((l) => l.id === id), node = (w, id) => w.nodes.find((n) => n.id === id);
const cases = {
  'same network': ['ok', () => {}], 'across networks': ['ok', () => {}, 's1', 'ph'], 'phone to server': ['ok', () => {}, 'ph', 's1'], 'internet': ['ok', () => {}, 'ph', 'internet'], 'router': ['ok', () => {}, 's1', 'router'], 'remote management': ['ok', () => {}, 'ph', 's1/bmc'],
  'no address': ['noaddr', (w) => { delete w.cfg.host.s1; }], 'target has no address': ['noaddr', (w) => { delete w.cfg.host.s2; }],
  'duplicate': ['dup', (w) => { w.cfg.host.s2 = st('10.0.10.21'); }, 's1', 'router'], 'duplicate of the gateway': ['dup', (w) => { w.cfg.host.s2 = st('10.0.10.1'); }, 's1', 'internet'],
  'no gateway': ['nogw', (w) => { w.cfg.host.s1 = st('10.0.10.21', 24, ''); }, 's1', 'internet'], 'gateway outside': ['gwoutside', (w) => { w.cfg.host.s1 = st('10.0.10.21', 24, '10.0.20.1'); }, 's1', 'internet'], 'gateway wrong': ['gwwrong', (w) => { w.cfg.host.s1 = st('10.0.10.21', 24, '10.0.10.9'); }, 's1', 'internet'],
  'mask too wide': ['mask', (w) => { w.cfg.host.s1 = st('10.0.10.21', 16); }, 's1', 'ph'], 'mask too narrow': ['gwoutside', (w) => { w.cfg.host.s1 = st('10.0.10.21', 30); }, 's1', 'internet'], 'broadcast address': ['badip', (w) => { w.cfg.host.s1 = st('10.0.10.255'); }],
  'wrong vlan': ['vlan', (w) => { w.cfg.port['l1:s2'] = 20; }], 'wrong vlan from afar': ['vlan', (w) => { w.cfg.port['l1:s2'] = 20; }, 'ph', 's2'], 'host on trunk': ['trunk', (w) => { w.cfg.port['l1:s1'] = 'trunk'; }], 'uplink on one vlan': ['uplink', (w) => { w.cfg.port['m1:r48'] = 20; }, 'ph', 's1'],
  'unknown subnet': ['nonet', (w) => { w.cfg.host.s2 = st('192.168.5.5', 24, '192.168.5.1'); }], 'unplugged': ['unplugged', (w) => { link(w, 'c4').out = 1; }], 'no cable': ['nocable', (w) => { w.links = w.links.filter((l) => l.id !== 'c5'); }],
  'server off': ['off', (w) => { node(w, 's2').up = false; }], 'switch off': ['swoff', (w) => { node(w, 'l1').up = false; }], 'router off': ['off', (w) => { node(w, 'rt').up = false; }, 's1', 'internet'], 'no router': ['norouter', (w) => { w.nodes.shift(); w.links = w.links.filter((l) => ![l.a, l.b].some((r) => r.startsWith('rt'))); }, 's1', 'internet'],
  'switch not joined to router': ['path', (w) => { w.links = w.links.filter((l) => l.id !== 'c1'); }, 's1', 'internet'], 'no way out': ['nowan', (w) => { w.links = w.links.filter((l) => l.id !== 'c3'); }, 's1', 'internet'],
  'dhcp off': ['nolease', (w) => { w.cfg.nets[2].dhcp = false; }, 'ph', 's1'], 'no signal': ['nosignal', (w) => { w.ifaces[3].air = null; }, 'ph', 's1'], 'access point unplugged': ['apwire', (w) => { w.links = w.links.filter((l) => l.id !== 'c7'); }, 'ph', 's1'],
  'same network survives a dead router': ['ok', (w) => { node(w, 'rt').up = false; }],
};
for (const [name, [want, edit, a = 's1', b = 's2']] of Object.entries(cases)) test(name, () => { const w = world(); edit(w); eq.equal(code(w, a, b), want); });
test('a broken reply path is blamed on the far end', () => { const w = world(); w.cfg.host.s1 = st('10.0.10.21', 24, ''); const r = ping(w, 'ph', 's1'); eq.equal(r.ok, false); eq.equal(r.reply, true); eq.equal(r.why.code, 'nogw'); });
test('a second switch link does not loop', () => { const w = world(); w.nodes.push({ id: 'l2', kind: 'switch', vlan: 10, name: 'l2', up: true }); w.links.push({ id: 'x1', a: 'l1:q2', b: 'l2:q1' }, { id: 'x2', a: 'l2:q2', b: 'rt:q2' }); eq.equal(code(w, 's1', 'ph'), 'ok'); link(w, 'c1').out = 1; eq.equal(code(w, 's1', 'ph'), 'ok'); });
test('path lists every hop in order', () => { eq.deepEqual(ping(world(), 'ph', 's1').path.map((p) => p.node), ['ph', 'W1', 'm1', 'rt', 'l1', 's1']); eq.deepEqual(ping(world(), 's1', 'internet').path.map((p) => p.node), ['s1', 'l1', 'rt', 'pp', 'internet']); });
test('a dirty fibre loses packets but still connects', () => { const w = world(); link(w, 'c3').bad = 1; const r = ping(w, 's1', 'internet'); eq.ok(r.ok && r.loss > .1); });
test('automatic addresses are unique and inside the network', () => { const n = NET.build(world()), a = n.addr.get('s1/bmc'), b = n.addr.get('ph'); eq.equal(a.ip, '10.0.20.100'); eq.equal(b.ip, '10.0.30.100'); });
test('address arithmetic', () => { eq.equal(NET.fmt(NET.netOf(NET.parse('10.0.10.77'), 26)), '10.0.10.64'); eq.equal(NET.parse('10.0.300.1'), null); eq.deepEqual(NET.cidr('10.0.10.1/24'), { ip: '10.0.10.1', prefix: 24 }); eq.equal(NET.cidr('10.0.10.1'), null); eq.ok(NET.badHost('10.0.10.0', 24)); eq.equal(NET.badHost('10.0.10.5', 24), null); });
test('signal falls with distance and walls, faster at 5 GHz', () => {
  const ap = { id: 'W1', x: 0, y: 0, pw: 17, band: 5, ch: 36 }, wall = [[5, -9, 5, 9, 'conc']];
  eq.ok(WIFI.rssi(ap, 2, 0, []) > WIFI.rssi(ap, 4, 0, [])); eq.equal(Math.round(WIFI.rssi(ap, 10, 0, []) - WIFI.rssi(ap, 10, 0, wall)), 23); eq.equal(Math.round(WIFI.rssi(ap, 4, 0, []) - WIFI.rssi(ap, 4, 0, wall)), 0);
  eq.ok(WIFI.rssi({ ...ap, band: 2 }, 10, 0, wall) > WIFI.rssi(ap, 10, 0, wall) + 10); eq.ok(Math.abs(WIFI.path(2, 1) - 40.2) < .1);
});
test('sharing a channel halves the speed', () => { const a = { id: 'W1', x: 0, y: 0, pw: 17, band: 5, ch: 36 }, b = { ...a, id: 'W2', x: 8 }, c = { x: 2, y: 0 }; const one = WIFI.join(c, [a, { ...b, ch: 52 }], []), two = WIFI.join(c, [a, b], []); eq.equal(two.rate, one.rate / 2); eq.equal(WIFI.join({ x: 900, y: 0 }, [a], []), null); eq.equal(WIFI.join({ x: 1, y: 0, only2: 1 }, [a], []), null); });

const seeded = (s = 7) => () => { s = (s * 16807) % 2147483647; return s / 2147483647; };
const mail = (w, on) => { let net = NET.build(w); const t = new Traffic({ net: () => net, rnd: seeded(), on }); return { t, again() { net = NET.build(w); }, run(s = 60) { for (let k = 0; k < s * 30 && t.jobs.length; k++) t.step(1 / 30); } }; };
test('a message arrives as the same bytes', () => { const m = mail(world()), j = m.t.send({ from: 'ph', to: 's1', name: 'hi.txt', bytes: 'Hallo wereld \u{1F44B}' }); m.run(); eq.equal(j.state, 'done'); eq.equal(toText(m.t.has('s1')[0].bytes), 'Hallo wereld \u{1F44B}'); eq.equal(m.t.has('s1')[0].from, 'ph'); });
test('a big file survives a dirty cable by sending again', () => { const w = world(); link(w, 'c5').bad = 1; const m = mail(w), b = Uint8Array.from({ length: 90000 }, (_, i) => (i * 31 + (i >> 8)) & 255), j = m.t.send({ from: 's1', to: 's2', name: 'a.bin', type: 'file', bytes: b }); m.run(120); eq.equal(j.state, 'done'); eq.ok(j.lost > 0); eq.equal(crc32(m.t.has('s2')[0].bytes), crc32(b)); });
test('pulling a cable stalls a transfer and plugging it back resumes it', () => { const w = world(), seen = [], m = mail(w, (e) => seen.push(e)), j = m.t.send({ from: 's1', to: 's2', bytes: new Uint8Array(40000) }); m.run(1); link(w, 'c5').out = 1; m.again(); m.run(2); eq.equal(j.state, 'stalled'); eq.equal(j.why.code, 'unplugged'); link(w, 'c5').out = 0; m.again(); m.run(); eq.equal(j.state, 'done'); eq.ok(seen.includes('stall') && seen.includes('resume')); });
test('a transfer gives up in the end and says why', () => { const w = world(); link(w, 'c5').out = 1; const m = mail(w), j = m.t.send({ from: 's1', to: 's2', bytes: 'x' }); m.run(); eq.equal(j.state, 'failed'); eq.equal(j.why.code, 'unplugged'); eq.equal(m.t.has('s2').length, 0); });
test('asking a server for a file brings it back', () => { const m = mail(world()); m.t.put('s1', { name: 'page', bytes: 'hello' }); m.t.ask('ph', 's1', 'page'); m.run(); eq.equal(toText(m.t.has('ph')[0].bytes), 'hello'); m.t.ask('ph', 's1', 'nope'); m.run(); eq.match(toText(m.t.has('ph')[1].bytes), /404/); });
test('an empty message still arrives', () => { const m = mail(world()), j = m.t.send({ from: 's1', to: 's2' }); m.run(); eq.equal(j.state, 'done'); });
test('checksum matches the standard one', () => eq.equal(crc32(toBytes('123456789')), 0xcbf43926));
test('radio: near is clean, far is garbled, off is silent', () => { const e = new Ether({ rnd: seeded() }); e.add({ id: 'a', x: 0, y: 0, mhz: 868, width: .125, pw: 0 }); const msg = toBytes('open the door please, it is cold out here'); const near = e.send('a', 5, 0, msg), far = e.send('a', 60000, 0, msg); eq.equal(toText(near.bytes), toText(msg)); eq.ok(far.flips > 10); e.list.get('a').on = false; eq.equal(e.send('a', 5, 0, msg), null); });
test('radio: each modulation reads its own symbols back', () => { const e = new Ether({ rnd: seeded() }); e.add({ id: 'a', x: 0, y: 0 }); const all = Uint8Array.from({ length: 256 }, (_, i) => i); for (const mod of ['bpsk', 'qpsk', 'qam16']) eq.equal(e.send('a', 3, 0, all, { mod }).flips, 0); });
test('radio: measured errors match theory for BPSK', () => { const e = new Ether({ rnd: seeded(99) }); e.add({ id: 'a', x: 0, y: 0 }); const h = e.hear('a', 1, 0).snr; e.list.get('a').pw -= h - 4; const r = e.send('a', 1, 0, new Uint8Array(40000).fill(170), { mod: 'bpsk' }); eq.ok(Math.abs(r.ber - .0125) < .0015, String(r.ber)); });
test('a jammer on the same frequency hurts, on another it does not', () => { const e = new Ether(); e.add({ id: 'a', x: 0, y: 0, mhz: 868, width: .125, pw: 0 }); const clean = e.hear('a', 5, 0).snr; e.add({ id: 'j', x: 6, y: 0, mhz: 433, width: 1, pw: 20 }); eq.equal(e.hear('a', 5, 0).snr, clean); e.list.get('j').mhz = 868; eq.ok(e.hear('a', 5, 0).snr < clean - 30); eq.ok(e.hear('a', 5, 0).jammed); });
test('a microwave oven slows 2.4 GHz Wi-Fi and leaves 5 GHz alone', () => { const e = new Ether(), a = { id: 'W1', x: 0, y: 0, pw: 17, band: 2, ch: 6 }, c = { x: 6, y: 0 }, was = WIFI.join(c, [a], [], e).rate, b = { ...a, band: 5, ch: 36 }, w5 = WIFI.join(c, [b], [], e).rate; e.add({ id: 'oven', x: 8, y: 0, mhz: 2450, width: 60, pw: 0 }); const now = WIFI.join(c, [a], [], e); eq.ok(!now || now.rate < was); eq.equal(WIFI.join(c, [b], [], e).rate, w5); });
const ring = (guard) => { const w = world(); w.links.push({ id: 'x', a: 'l1:q2', b: 'm1:r47' }); w.cfg.guard = guard; return w; };
test('loop protection holds one cable of a ring back and uses it when another fails', () => {
  const w = ring(true); let n = NET.build(w); eq.ok(n.standby('x')); eq.equal(n.standby('c1'), false); eq.equal(n.storm.on, false); eq.ok(n.ping('s1', 'ph').ok);
  w.links = w.links.filter((l) => l.id !== 'c2'); n = NET.build(w); eq.equal(n.standby('x'), false); eq.ok(n.ping('s1', 'ph').ok); eq.ok(n.ping('s1', 'ph').path.some((p) => p.link === 'x'));
});
test('without it a ring floods everything, and pulling any one cable cures it', () => {
  const w = ring(false), n = NET.build(w); eq.ok(n.storm.on); for (const [a, b] of [['s1', 's2'], ['s1', 'ph'], ['ph', 'internet'], ['s1', 'router']]) eq.equal(n.ping(a, b).why.code, 'storm');
  for (const id of ['x', 'c1', 'c2']) { const v = ring(false); v.links = v.links.filter((l) => l.id !== id); const m = NET.build(v); eq.equal(m.storm.on, false); eq.ok(m.ping('s1', 'ph').ok, id); } eq.equal(NET.build({ ...world(), cfg: { ...world().cfg, guard: false } }).storm.on, false);
});
test('a ring only exists where both cables carry the same network', () => { const w = ring(false); w.cfg.port = { 'l1:q2': 20, 'm1:r47': 20 }; w.links = w.links.filter((l) => l.id !== 'c1'); eq.equal(NET.build(w).storm.on, false); });
test('two cables straight between the same switches are a ring too', () => { const w = world(); w.links.push({ id: 'x', a: 'l1:q2', b: 'rt:q2' }); eq.ok(NET.build(w).standby('x')); w.cfg.guard = false; eq.ok(NET.build(w).storm.on); });
test('the journey in words shows a wrong gateway before anybody opens the settings', () => {
  const w = world(); w.cfg.host.s1 = st('10.0.10.21', 24, '10.0.10.9'); const n = NET.build(w), t = n.tell({ from: 's1', to: 'internet', ...n.ping('s1', 'internet') }); eq.match(t[0].text, /gateway, 10\.0\.10\.9/); eq.equal(t[1].node, 'l1'); eq.match(t[1].text, /who has 10\.0\.10\.9/); eq.equal(t[1].why.code, 'gwwrong');
});
test('every journey has a line for each stop, and failures end with the reason', () => {
  for (const [name, [want, f, a = 's1', b = 's2']] of Object.entries(cases)) { const w = world(); f(w); const n = NET.build(w), r = n.ping(a, b), t = n.tell({ from: a, to: b, ...r }); eq.ok(t.length, name); for (const s of t) eq.doesNotMatch(s.text, /undefined|null|NaN/, name); eq.equal(r.ok ? undefined : t[t.length - 1].why.code, r.ok ? undefined : want, name); const back = [...(r.path || [])].reverse().map((p, i, all) => ({ node: p.node, link: i ? all[i - 1].link : null })); if (r.ok && b === 'internet') for (const s of n.tell({ from: b, to: a, path: back })) eq.doesNotMatch(s.text, /undefined|null|NaN/, name); }
});

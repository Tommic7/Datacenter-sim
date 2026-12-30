/* The network inside the game: turns racks, cables and settings into the world net.js reasons about, owns the one
   shared Ether and Traffic, and adds the router, the PoE switch and access points. No drawing, so Node can test it.
   Other files use DC.net, DC.ether, DC.traffic, DC.radioWalls() and DC.netDevices(). */
(function (root) {
  'use strict';
  const DC = root.DC, R = DC.ROOM;
  const L = typeof NET !== 'undefined' ? { NET, WIFI, Ether, Traffic, toText, toBytes } : { ...require('./net.js'), ...require('./radio.js'), ...require('./traffic.js') };
  const copy = (x) => JSON.parse(JSON.stringify(x));

  /* ---------- things to own ---------- */
  const row = (n, prefix, type, x, y, pitch, label) => Array.from({ length: n }, (_, i) => ({ id: prefix + (i + 1), type, x: x + i * pitch, y, label: `${label} ${i + 1}` }));
  const two = (n, prefix, type, x, pitch, label) => Array.from({ length: n }, (_, i) => ({ id: prefix + (i + 1), type, x: x + (i >> 1) * pitch + (i >> 3) * 6, y: 8 + (i % 2) * 16, label: `${label} ${i + 1}`, flip: i % 2 === 0 }));
  const cord = (id, x, label) => ({ id, type: 'c14', x, y: 12, label });
  DC.addKind('router', {
    name: 'Router', about: 'Joins separate networks and hands out addresses. It goes between the carrier panel and your switches.', u: 1, price: 2100, idle: 60, max: 95, kg: 6, passes: 'network',
    ports: [cord('psu1', 34, 'power supply 1'), cord('psu2', 112, 'power supply 2'), { id: 'wan', type: 'sfp', x: 186, y: 17, label: 'outside line' }, { id: 'wan2', type: 'sfp', x: 205, y: 17, label: 'second outside line' }, ...row(4, 'lan', 'sfp', 232, 17, 20, 'fibre port'), ...row(4, 'cu', 'rj45', 326, 16, 17, 'copper port')],
  });
  DC.addKind('line2', {
    name: 'Second line', about: 'Another company’s fibre, which comes into the building on the other side. With both lines in your router, one can be cut and nobody notices.', u: 1, price: 2600, kg: 2, source: 'network', needsRouter: true,
    ports: row(2, 'line', 'lc', 60, 17, 34, 'line'),
  });
  DC.addKind('poe', {
    name: 'PoE switch', about: 'Sixteen copper ports that also carry power, for access points and other things without a power cord. Its ports start in the Management network.', u: 1, price: 780, idle: 32, max: 48, kg: 4, passes: 'network', poe: 124,
    ports: [cord('psu1', 34, 'power inlet'), ...two(16, 'p', 'rj45', 92, 17, 'PoE port'), ...two(4, 'up', 'sfp', 326, 18, 'fibre port')],
  });
  DC.addKind('ap', {
    name: 'Access point', about: 'Hangs on the ceiling and turns one network cable into Wi-Fi. A PoE switch powers it through that cable.', u: 2, price: 240, idle: 9, max: 15.4, kg: 0.7, w: 482.6, h: 88.9, standing: 'ap',
    ports: [{ id: 'eth1', type: 'rj45', x: 234, y: 60, label: 'network port' }],
  });

  /* ---------- the storey around the room, in metres. A made-up plan: walls are centre lines, doors are gaps ---------- */
  const PLAN = DC.plan = {
    x: 0, y: 0, w: 12.4, h: 11.6,
    rooms: [['', 0, 0, 7.2, 5.4], ['Office', 7.4, 0, 5, 5.4], ['Corridor', 0, 5.6, 12.4, 1.4], ['Stock room', 0, 7.2, 3.6, 4.4], ['Workshop', 3.8, 7.2, 3.8, 4.4], ['Lounge', 7.8, 7.2, 4.6, 4.4]],
    walls: [
      [-0.1, -0.1, 12.5, -0.1, 'conc'], [12.5, -0.1, 12.5, 11.7, 'conc'], [12.5, 11.7, -0.1, 11.7, 'conc'], [-0.1, 11.7, -0.1, -0.1, 'conc'],
      [7.3, -0.1, 7.3, 5.5, 'brick'], [-0.1, 5.5, R.door.x, 5.5, 'brick'], [R.door.x + R.door.w, 5.5, 7.3, 5.5, 'brick'],
      [7.3, 5.5, 10.9, 5.5, 'glass'], [11.9, 5.5, 12.5, 5.5, 'glass'],
      [-0.1, 7.1, 1.2, 7.1, 'conc'], [2.2, 7.1, 3.7, 7.1, 'conc'], [3.7, 7.1, 5.6, 7.1, 'dry'], [6.6, 7.1, 7.7, 7.1, 'dry'], [7.7, 7.1, 9.4, 7.1, 'glass'], [10.6, 7.1, 12.5, 7.1, 'glass'],
      [3.7, 7.1, 3.7, 11.7, 'conc'], [7.7, 7.1, 7.7, 11.7, 'dry'],
    ],
    doors: [[R.door.x, 5.5, R.door.w, -1], [10.9, 5.5, 1, -1], [1.2, 7.1, 1, 1], [5.6, 7.1, 1, 1], [9.4, 7.1, 1.2, 1]],
  };
  const rackWalls = () => DC.state.racks.flatMap((r) => { const { w, h } = DC.rackBox(r); return [[r.x + w / 2, r.y, r.x + w / 2, r.y + h, 'rack'], [r.x, r.y + h / 2, r.x + w, r.y + h / 2, 'rack']]; });
  const extraWalls = []; // functions returning more walls, for example ones the player builds in the Lab

  /* ---------- settings, kept in the save ---------- */
  const NETS = [{ id: 10, name: 'Servers', ip: '10.0.10.1', prefix: 24, dhcp: true }, { id: 20, name: 'Management', ip: '10.0.20.1', prefix: 24, dhcp: true }, { id: 30, name: 'Wi-Fi', ip: '10.0.30.1', prefix: 24, dhcp: true }];
  const PEOPLE = [{ id: 'w1', kind: 'laptop', name: 'Laptop', x: 9.7, y: 2.3 }, { id: 'w2', kind: 'phone', name: 'Phone', x: 10.9, y: 9.7 }, { id: 'w3', kind: 'tablet', name: 'Tablet', x: 5.2, y: 9.9 }, { id: 'w4', kind: 'sensor', name: 'Door sensor', x: 6.95, y: 6, only2: true }];
  const fresh = () => ({ nets: copy(NETS), port: {}, host: {}, ap: {}, clients: copy(PEOPLE), fault: null, guard: true, lan: {}, cut: {}, leases: {} });
  let cfg = fresh(), version = 0;
  const bump = () => { version++; };

  /* ---------- shared radio and data ---------- */
  const ether = DC.ether = new L.Ether({ walls: PLAN.walls });
  const traffic = DC.traffic = new L.Traffic({ net: () => now(), on: (event, job, packet) => DC.emit('data', { event, job, packet }) });
  DC.radioWalls = () => ether.walls;
  DC.addRadioWalls = (fn) => { extraWalls.push(fn); };

  const b64 = (b) => { let s = ''; for (const v of b) s += String.fromCharCode(v); return btoa(s); }, unb64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
  const saveFiles = () => { let room = 150000; const out = []; for (const [id, list] of traffic.files) for (const f of [...list].reverse()) if ((room -= f.bytes.length) > 0) out.unshift([id, { ...f, bytes: b64(f.bytes) }]); return out; };
  DC.persist('net', {
    save: () => ({ ...cfg, files: saveFiles() }),
    load(d) { const { files = [], ...rest } = d || {}; cfg = { ...fresh(), ...rest }; traffic.jobs = []; traffic.files = new Map(); for (const [id, f] of files) traffic.put(id, { ...f, bytes: unb64(f.bytes) }); bump(); },
  });
  const undo = DC.undo; DC.undo = () => { const had = traffic.files, { fault, cut, leases } = cfg, ok = undo(); if (ok) { traffic.files = had; Object.assign(cfg, { cut, leases }); if (!fault) cfg.fault = null; } return ok; }; // undoing a cable does not unsend a message

  /* ---------- access points ---------- */
  const isAp = (d) => !!d && d.kind === 'ap';
  const apSet = (id) => ({ band: 5, ch: 36, pw: 17, ...cfg.ap[id] });
  const SPOTS = [[5.95, 4.6], [9.9, 1.2], [5.7, 8.6], [10.2, 8.6], [1.8, 8.6], [2.2, 6.3], [11.3, 6.3], [1.5, 1.5]];
  const settle = () => { for (const d of DC.state.devices) if (isAp(d) && !d.floor) { const p = SPOTS.find(([x, y]) => !DC.state.devices.some((q) => q.floor && Math.hypot(q.floor.x - x, q.floor.y - y) < 0.8)) || [3 + Math.random() * 6, 6.3]; d.floor = { x: p[0], y: p[1] }; d.rack = null; d.on = true; cfg.ap[d.id] = { band: 5, ch: L.WIFI.BAND[5].ch[(DC.state.devices.filter(isAp).length - 1) % 4], pw: 17, ...cfg.ap[d.id] }; } };
  const far = (d, port) => { const ref = `${d.id}:${port}`, c = DC.cableAt(ref); return c ? DC.owner(DC.other(c, ref)) : null; };
  const running = DC.running, needs = DC.needs, draw = DC.draw, findPort = DC.findPort, cableUp = DC.act.cableUp;
  const poeLoad = (sw) => DC.cablesOf(sw.id).filter((c) => isAp(DC.owner(c.a)) || isAp(DC.owner(c.b))).length;
  DC.running = (d) => { if (!isAp(d)) return running(d); const s = far(d, 'eth1'); return !!s && !!DC.kind(s).poe && !!d.on && !d.broken && running(s); };
  DC.draw = (d) => (isAp(d) ? 0 : draw(d) + (DC.kind(d).poe && DC.running(d) ? poeLoad(d) * DC.catalog.ap.max : 0)); // the PoE switch pays for what it feeds

  /* ---------- the world net.js sees ---------- */
  let built = null, builtAt = '', air = new Map(), airKey = '', charge = null;
  const racked = (kind) => DC.state.devices.filter((d) => d.rack && d.kind === kind);
  const isLine = (d) => DC.kind(d).source === 'network', lines = () => DC.state.devices.filter((d) => d.rack && isLine(d));
  const linked = (d) => DC.cablesOf(d.id).filter((c) => c.type !== 'power').map((c) => DC.owner(c.a.startsWith(d.id + ':') ? c.b : c.a));
  /* Who routes: your own router if it is cabled to the carrier or nothing else is. Otherwise the carrier's box serves one plain network. */
  function inCharge() {
    const panel = racked('carrier')[0], own = racked('router'), up = own.filter((d) => linked(d).some(isLine));
    if (up.length) return up.find((d) => DC.running(d)) || up[0];
    if (own.length && !(panel && linked(panel).length)) return own.find((d) => DC.running(d)) || own[0];
    return panel || own[0] || null;
  }
  const hears = () => { // which access point each Wi-Fi device joins
    const aps = DC.state.devices.filter((d) => isAp(d) && DC.running(d)).map((d) => ({ id: d.id, ...d.floor, ...apSet(d.id) })), out = new Map();
    for (const c of cfg.clients) out.set(c.id, L.WIFI.join(c, aps, ether.walls, ether)); return out;
  };
  const keyOf = (m) => [...m].map(([id, a]) => (a ? `${id}${a.ap}${Math.round(a.rssi)}/${Math.round(a.rate)}/${Math.round(a.snr)}` : id)).join();
  const managed = () => !!charge && charge.kind === 'carrier';
  const nets = () => (managed() ? cfg.nets.filter((n) => n.id === 10) : cfg.nets);
  function world() {
    const S = DC.state, nodes = [], links = [], ifaces = []; charge = inCharge(); const one = managed();
    ether.walls = [...PLAN.walls, ...rackWalls(), ...extraWalls.flatMap((f) => f() || [])]; air = hears(); airKey = keyOf(air);
    for (const d of S.devices) {
      if (!d.rack && !d.floor) continue; const k = DC.kind(d), up = k.fixed ? true : DC.running(d);
      if (d.kind === 'carrier') nodes.push({ id: d.id, kind: d === charge ? 'router' : 'patch', name: d.name, up, wan: d === charge, vlan: 10, cut: !!cfg.cut[d.id] });
      else if (isLine(d)) nodes.push({ id: d.id, kind: 'patch', name: d.name, up: true, cut: !!cfg.cut[d.id], street: 'wan:' + d.id });
      else if (d.kind === 'router') nodes.push({ id: d.id, kind: 'router', name: d.name, up, vlan: 10, spare: lines().some((x) => !cfg.cut[x.id] && !linked(d).includes(x)) });
      else if (k.passes === 'network') nodes.push({ id: d.id, kind: 'switch', name: d.name, up, vlan: one || !k.poe ? 10 : 20 });
      else if (isAp(d)) nodes.push({ id: d.id, kind: 'ap', name: d.name, up, vlan: one ? 10 : 30 });
      else if (k.ports.some((p) => p.type === 'rj45')) {
        nodes.push({ id: d.id, kind: 'host', name: d.name, up }); const ref = (p) => `${d.id}:${p.id}`;
        ifaces.push({ id: d.id, node: d.id, name: d.name, dhcp: !DC.rules.manualAddresses, vlan: one || !cfg.nets.some((v) => v.id === cfg.lan[d.id]) ? 0 : cfg.lan[d.id], ports: k.ports.filter((p) => p.type === 'rj45' && p.id !== 'mgmt').map(ref) });
        if (k.ports.some((p) => p.id === 'mgmt')) ifaces.push({ id: d.id + '.m', node: d.id, name: d.name + ' management', dhcp: true, ports: [d.id + ':mgmt'] });
      }
    }
    for (const c of cfg.clients) { nodes.push({ id: c.id, kind: 'client', name: c.name, up: true }); ifaces.push({ id: c.id, node: c.id, name: c.name, dhcp: true, ports: [], air: air.get(c.id) }); }
    for (const n of nodes) { const d = !n.up && DC.device(n.id); if (d) n.down = () => { const t = DC.needs(d); return t === 'Ready to switch on' ? 'Switch it on.' : t === 'Starting up' ? 'It is still starting up. Give it a moment.' : t ? t + '.' : ''; }; }
    const known = new Set(nodes.map((n) => n.id)); for (const c of S.cables) if (c.type !== 'power' && known.has(c.a.split(':')[0]) && known.has(c.b.split(':')[0])) links.push({ id: c.id, a: c.a, b: c.b, out: c.out, bad: c.bad, dark: DC.unlit(c), mbps: c.type === 'fibre' ? 10000 : 1000 });
    return { nodes, links, ifaces, router: charge && charge.id, cfg: { nets: nets(), port: cfg.port, host: cfg.host, guard: cfg.guard }, leases: cfg.leases, label: (r) => (DC.port(r) || {}).label };
  }
  const now = () => { const k = DC.revision + ' ' + version; if (!built || k !== builtAt) { builtAt = k; results.clear(); reachAt.clear(); built = L.NET.build(world()); cfg.leases = built.leases; } return built; };
  const results = new Map(), reachAt = new Map();
  const ping = (from, to = 'internet') => { const n = now(), k = from + '>' + to; if (!results.has(k)) results.set(k, n.ping(from, to)); return results.get(k); };

  /* Power and radio can change without anybody saying so, so look four times a second. */
  let stamp = '', wait = 0;
  DC.on('frame', (dt) => {
    traffic.step((DC.settings.calm ? dt * 1.5 : dt) * DC.net.pace); if ((wait -= dt) > 0) return; wait = 0.25;
    const s = DC.state.devices.map((d) => (DC.running(d) ? 1 : 0)).join('') + DC.state.racks.map((r) => `${r.x},${r.y}`).join() + extraWalls.map((f) => JSON.stringify(f() || [])).join(); if (s !== stamp) { stamp = s; bump(); }
    if ((ether.list.size || airKey) && built) { const m = hears(); if (keyOf(m) !== airKey) bump(); }
    checkFault();
  });
  DC.on('change', settle); DC.on('restore', () => { settle(); bump(); });

  /* ---------- the questions the rest of the game asks ---------- */
  const swUp = (d) => { // a switch counts as online when any network gets from it to the router, and the router has a line out
    const n = now(); if (!n.router || !n.router.up || !n.wan() || n.storm.nodes.has(d.id)) return false; if (d.id === n.router.id) return true;
    const seen = new Set([d.id]), todo = [d.id]; while (todo.length) { const id = todo.pop(); for (const r of n.portsOf(id)) { const l = n.linkAt(r), p = n.peer(r).split(':')[0]; if (!n.live(l) || seen.has(p)) continue; if (p === n.router.id) return true; const q = n.node.get(p); if (q && q.kind === 'switch') { seen.add(p); todo.push(p); } } } return false;
  };
  DC.online = (d) => {
    if (isLine(d)) return !!d.rack && !cfg.cut[d.id]; if (!DC.running(d)) return false; const k = DC.kind(d); now();
    if (!reachAt.has(d.id)) reachAt.set(d.id, isAp(d) ? swUp(far(d, 'eth1')) : k.passes ? swUp(d) : !!(ping(d.id) || {}).ok); return reachAt.get(d.id);
  };
  const SHORT = { nolight: 'A fibre on its way out gets no light', swoff: 'Its switch is not running', apwire: 'Its access point has no cable', trunk: 'Its switch port is set for switches only', uplink: 'The cable to the router leaves its network out', path: 'Its switch has no way out yet', norouter: 'There is no router', off: 'The router is not running', noaddr: 'Needs an address', nolease: 'Nobody gave it an address', badip: 'Its address cannot be used', dup: 'Another machine has the same address', nogw: 'Needs a gateway address', gwoutside: 'Its gateway is wrong', gwwrong: 'Its gateway is wrong', mask: 'Its network size is wrong', vlan: 'Its switch port is in the wrong network', linecut: 'The line in the street is cut', nowan: 'The router has no line to the carrier', noroute: 'Its switch port is in a network nobody serves', unplugged: 'Its network cable is loose', storm: 'A ring of cables is flooding the network' };
  const cutOff = () => { const n = now(); return !!n.router && !n.wan() && lines().some((x) => cfg.cut[x.id] && (x === charge || linked(charge).includes(x))); }; // nothing gets out, and a digger is to blame
  DC.needs = (d) => {
    if (isAp(d)) { const s = far(d, 'eth1'); if (!s) return DC.state.devices.some((x) => x.rack && DC.kind(x).poe) ? 'Needs a cable to a PoE switch' : 'Needs a PoE switch in the rack to power it'; if (!DC.kind(s).poe) return 'That switch gives no power. Use a PoE switch'; if (!d.on) return 'Ready to switch on'; if (!DC.running(d)) return 'Its switch has no power'; return DC.online(d) ? '' : 'Its switch has no way out yet'; }
    if (isLine(d)) { if (!d.rack) return 'Put it in a rack'; if (cfg.cut[d.id]) return 'The line in the street is cut'; if (d.kind === 'line2' && !linked(d).some((o) => o.kind === 'router')) return racked('router').length ? 'Needs a fibre to your router' : 'Needs a router in the rack, to choose between the lines'; return ''; }
    if (DC.running(d) && now().storm.nodes.has(d.id)) return SHORT.storm; const was = needs(d); if (!was.startsWith('Needs a network cable') && !was.startsWith('Needs a fibre')) return was;
    if (DC.kind(d).passes && DC.cablesOf(d.id).some(DC.unlit)) return 'One of its fibres gets no light';
    if (DC.kind(d).passes && cutOff() && (d === charge || linked(d).includes(charge))) return SHORT.linecut;
    if (d.kind === 'router') return now().router && now().router.id !== d.id ? 'Works, but another box is routing' : 'Needs a fibre to the carrier panel';
    if (DC.kind(d).passes) return charge && charge.kind === 'router' ? `Needs a cable to ${charge.name}` : was;
    const r = ping(d.id); return (r && !r.ok && SHORT[r.why.code]) || was;
  };

  /* ---------- cabling a careful technician would do ---------- */
  const freeOf = (d, test) => DC.kind(d).ports.filter((p) => test(p) && !DC.cableAt(`${d.id}:${p.id}`)).map((p) => `${d.id}:${p.id}`)[0];
  DC.findPort = (ref) => {
    const d = DC.owner(ref), p = DC.port(ref);
    if (isAp(d)) { for (const s of racked('poe')) { const f = freeOf(s, (q) => q.type === 'rj45'); if (f && (poeLoad(s) + 1) * DC.catalog.ap.max <= DC.kind(s).poe) return f; } return null; }
    if (d && d.rack && DC.kind(d).passes && d.kind !== 'router' && p.type === 'sfp') { const r = racked('router').sort((m) => (m.rack === d.rack ? -1 : 1)); for (const x of r) { const f = freeOf(x, (q) => q.type === 'sfp' && !/^wan/.test(q.id)); if (f) return f; } }
    if (d && d.kind === 'router' && !/^wan/.test(p.id) && p.type === 'sfp') { for (const s of [...racked('switch'), ...racked('poe')]) { const f = !linked(s).some((o) => o.id === d.id) && freeOf(s, (q) => q.type === 'sfp'); if (f) return f; } return null; }
    const lineFor = (r, list) => { for (const x of list) { const f = !linked(r).includes(x) && freeOf(x, (q) => q.type === 'lc'); if (f) return f; } return null; };
    if (d && d.kind === 'router' && /^wan/.test(p.id)) return lineFor(d, lines().sort((a, b) => (a.kind === 'carrier') === (b.kind === 'carrier') ? 0 : (a.kind === 'carrier') === (p.id === 'wan') ? -1 : 1));
    if (d && d.kind === 'line2') { for (const r of racked('router')) { const f = !linked(r).includes(d) && (['wan2', 'wan'].map((x) => `${r.id}:${x}`).find((x) => !DC.cableAt(x)) || freeOf(r, (q) => q.type === 'sfp')); if (f) return f; } return null; }
    if (d && d.rack && DC.kind(d).passes && p.type === 'sfp') { const f = findPort(ref); return f && DC.owner(f).kind === 'line2' ? lineFor(d, racked('carrier')) : f; } // a switch can't choose between two lines
    if (d && d.rack && !DC.kind(d).passes && /^eth/.test(p.id)) { // the second cable of a machine goes to a switch that doesn't have the first
      const mine = DC.kind(d).ports.filter((q) => /^eth/.test(q.id) && q.id !== p.id).map((q) => far(d, q.id)).filter(Boolean), near = (x) => (x.rack === d.rack ? 0 : 1000) + Math.abs(x.slot - d.slot);
      if (mine.length) for (const s of [...racked('switch'), ...racked('poe')].filter((x) => !mine.includes(x)).sort((a, b) => DC.running(b) - DC.running(a) || (a.kind === 'poe') - (b.kind === 'poe') || near(a) - near(b))) { const f = freeOf(s, (q) => q.type === 'rj45'); if (f) return f; }
    }
    const to = findPort(ref), o = to && DC.owner(to); if (o && !DC.kind(d).passes && p.type === 'rj45' && o.kind !== 'switch') for (const s of racked('switch')) { const f = DC.running(s) && freeOf(s, (q) => q.type === 'rj45'); if (f) return f; } // keep powered ports for things that need them
    return to;
  };
  /* where a second network cable could go: a free port on the machine, and one on a switch it isn't on yet. Null when there is none */
  const secondCable = (d) => { if (!d || !d.rack || DC.kind(d).passes) return null; const eth = DC.kind(d).ports.filter((p) => /^eth/.test(p.id)), used = eth.filter((p) => far(d, p.id)); if (eth.length < 2 || used.length !== 1) return null; const from = `${d.id}:${eth.find((p) => !used.includes(p)).id}`, to = DC.findPort(from); return to && DC.owner(to) !== far(d, used[0].id) ? { from, to } : null; };
  DC.act.cableUp = (id, o = {}) => {
    if (o.second) { const s = secondCable(DC.device(id)); return s ? { ...DC.act.connect(s.from, s.to), count: 1 } : { ok: false, why: 'It needs a free network port, and a second switch with a free port.' }; }
    const d = DC.device(id); if (d.kind === 'line2') { const to = DC.findPort(id + ':line1'); return to ? { ...DC.act.connect(id + ':line1', to), count: 1 } : { ok: false, why: racked('router').length ? 'It is already connected.' : 'Mount a router first. It chooses between the lines.' }; } if (isAp(d)) { const to = DC.findPort(id + ':eth1'); return to ? { ...DC.act.connect(id + ':eth1', to), count: 1 } : { ok: false, why: racked('poe').length ? 'No PoE port is free.' : 'Mount a PoE switch in the rack first. It powers the access point.' }; }
    if (d.kind !== 'router') return cableUp(id);
    let n = 0, moved = 0; const r = DC.wants(d).length ? cableUp(id) : { ok: true, count: 0 }; if (r.ok) n += r.count;
    for (const x of racked('line2')) if (!linked(x).length) { const to = DC.findPort(x.id + ':line1'); if (to && DC.owner(to) === d && DC.act.connect(x.id + ':line1', to).ok) n++; }
    for (const s of [...racked('switch'), ...racked('poe')]) { // switches that went straight to the carrier now go through the router
      if (linked(s).some((o) => o.kind === 'router')) continue; const c = DC.cablesOf(s.id).find((x) => DC.owner(x.a).kind === 'carrier' || DC.owner(x.b).kind === 'carrier'); const mine = c && (DC.owner(c.a) === s ? c.a : c.b); if (c) DC.act.unplug(c.id);
      const from = mine || (linked(s).length ? null : freeOf(s, (q) => q.type === 'sfp')), to = from && freeOf(d, (q) => q.type === 'sfp' && !/^wan/.test(q.id)); if (to && DC.act.connect(from, to).ok) { n++; if (c) moved++; }
    }
    return n ? { ok: true, count: n, moved } : r.ok ? { ok: false, why: 'Everything is already connected.' } : r;
  };
  const wants = DC.wants; DC.wants = (d) => { const out = wants(d); if (d.kind === 'line2') return d.rack && !linked(d).length && racked('router').length ? [d.id + ':line1'] : []; if (d.kind === 'router' && !out.length && d.rack && [...racked('switch'), ...racked('poe')].some((s) => linked(s).some((o) => o.kind === 'carrier') || !linked(s).some((o) => DC.kind(o).passes)) && freeOf(d, (q) => q.type === 'sfp' && !/^wan/.test(q.id))) out.push(freeOf(d, (q) => q.type === 'sfp' && !/^wan/.test(q.id))); return out; };

  /* ---------- what a player can set ---------- */
  const set = (what, fn) => { DC.mark(); fn(); bump(); DC.changed('network'); return { ok: true, what }; }, no = (why) => ({ ok: false, why });
  const N = L.NET;
  const setHost = (id, h) => { if (h.mode === 'static') { const bad = N.badHost(h.ip, h.prefix) || (h.gw && N.parse(h.gw) == null ? 'The gateway has to be an address too, like 10.0.10.1.' : null); if (bad) return no(bad); h = { mode: 'static', ip: N.fmt(N.parse(h.ip)), prefix: +h.prefix, gw: h.gw ? N.fmt(N.parse(h.gw)) : '' }; } else h = { mode: h.mode }; return set('host', () => { cfg.host[id] = h; }); };
  const setPort = (ref, mode) => set('port', () => { if (mode == null || mode === 'auto') delete cfg.port[ref]; else cfg.port[ref] = mode === 'trunk' ? 'trunk' : +mode; });
  const setNet = (id, p) => {
    const v = cfg.nets.find((n) => n.id === id), w = { ...v, ...p }, bad = N.badHost(w.ip, w.prefix); if (bad) return no(bad);
    const hit = cfg.nets.find((n) => n.id !== id && (N.inNet(N.parse(n.ip), N.parse(w.ip), Math.min(n.prefix, w.prefix)))); if (hit) return no(`That overlaps the ${hit.name} network, ${N.fmt(N.netOf(N.parse(hit.ip), hit.prefix))}/${hit.prefix}. Every network needs its own range.`);
    return set('net', () => Object.assign(v, w));
  };
  const MOST = 20, named = (s) => String(s || '').replace(/\s+/g, ' ').trim().slice(0, 28), twin = (s, but) => cfg.nets.find((n) => n.id !== but && n.name.toLowerCase() === s.toLowerCase());
  const addNet = (name) => {
    name = named(name); if (cfg.nets.length >= MOST) return no(`${MOST} networks is the most this router can handle.`); if (name && twin(name)) return no(`There is already a network called ${twin(name).name}.`);
    for (let id = 10; id <= 250; id += 10) { const ip = `10.0.${id}.1`; if (cfg.nets.some((n) => n.id === id || N.inNet(N.parse(n.ip), N.parse(ip), Math.min(n.prefix, 24)))) continue; for (const k in cfg.lan) if (cfg.lan[k] === id) delete cfg.lan[k]; return { ...set('net', () => cfg.nets.push({ id, name: name || 'Network ' + id, ip, prefix: 24, dhcp: true })), id }; }
    return no('Your networks already use every range. Make one of them smaller first.');
  };
  const renameNet = (id, name) => { name = named(name); if (!name) return no('Give it a name.'); if (twin(name, id)) return no(`There is already a network called ${twin(name, id).name}.`); return set('net', () => { cfg.nets.find((n) => n.id === id).name = name; }); };
  /* Which network a machine lives in. Its switch ports follow, on whatever switch it is plugged into, and so does a fixed address. */
  const lan = (id) => { const n = now(), i = n.iface(id); return (i && n.vlanOf(i)) || (cfg.nets.some((v) => v.id === cfg.lan[id]) ? cfg.lan[id] : null); };
  const setLan = (id, to) => {
    const n = now(), i = n.iface(id), v = cfg.nets.find((x) => x.id === +to); if (!i || i.air !== undefined || /\.m$/.test(id)) return no('Only a machine in a rack can move to another network.'); if (managed()) return no('The carrier’s box runs one network for everybody. Connect your own router to make more.'); if (!v) return no('That network is gone.');
    return set('lan', () => { cfg.lan[id] = v.id; for (const r of i.ports) { const p = n.linkAt(r) && n.peer(r); if (p) delete cfg.port[p]; } const h = cfg.host[id]; if (h && h.mode === 'static' && !N.inNet(N.parse(h.ip), N.parse(v.ip), v.prefix)) { const ip = spare(v); if (ip) cfg.host[id] = { mode: 'static', ip, prefix: v.prefix, gw: v.ip }; } });
  };
  const spare = (v) => { const used = new Set([...now().addr.values()].map((x) => x.ip)), base = N.netOf(N.parse(v.ip), v.prefix), size = 2 ** (32 - v.prefix); for (let o = size > 200 ? 11 : 1; o < Math.min(250, size - 1); o++) { const ip = N.fmt(base + o); if (!used.has(ip) && ip !== v.ip) return ip; } return ''; };
  /* { vlan, switches: the running switches it is plugged into } for a machine */
  const link = (id) => { const n = now(), i = n.iface(id), up = (i && i.ports ? i.ports : []).filter((r) => n.live(n.linkAt(r))).map((r) => n.node.get(n.peer(r).split(':')[0])).filter((x) => x.kind === 'switch').map((x) => x.id); return { vlan: i ? n.vlanOf(i) : null, switches: [...new Set(up)] }; };
  const dropNet = (id) => (cfg.nets.length < 2 || id === 10 ? no('The Servers network has to stay.') : set('net', () => { cfg.nets = cfg.nets.filter((n) => n.id !== id); for (const r in cfg.port) if (cfg.port[r] === id) delete cfg.port[r]; for (const k in cfg.lan) if (cfg.lan[k] === id) delete cfg.lan[k]; }));
  const setGuard = (on) => set('guard', () => { cfg.guard = !!on; });
  const setAp = (id, p) => set('ap', () => { const a = { ...apSet(id), ...p }; if (!L.WIFI.BAND[a.band].ch.includes(a.ch)) a.ch = L.WIFI.BAND[a.band].ch[0]; cfg.ap[id] = a; });
  /* a free, sensible fixed address for a device, to start the form with */
  const suggest = (id) => { const n = now(), a = n.addr.get(id) || {}; if (a.from === 'static') return { ip: a.ip, prefix: a.prefix, gw: a.gw }; const i = n.iface(id), v = i && n.net(n.vlanOf(i)) || nets()[0]; if (a.from === 'dhcp') return { ip: a.ip, prefix: a.prefix, gw: a.gw }; return { ip: spare(v), prefix: v.prefix, gw: v.ip }; };

  /* where things are on the plan, in metres. A machine is where its rack is */
  const place = (id) => { const c = cfg.clients.find((x) => x.id === id); if (c) return { x: c.x, y: c.y }; const d = DC.device(id); if (!d) return null; if (d.floor) return { ...d.floor }; const r = DC.rack(d.rack); return r ? { x: r.x + DC.RACK.w / 2, y: r.y + DC.RACK.d / 2 } : null; };
  DC.netDevices = () => [...now().node.values()].filter((n) => n.kind === 'host' || n.kind === 'client').map((n) => ({ id: n.id, name: n.name, ...place(n.id) }));
  const move = (id, x, y) => { const c = cfg.clients.find((q) => q.id === id), d = DC.device(id); x = Math.max(0.15, Math.min(PLAN.w - 0.15, x)); y = Math.max(0.15, Math.min(PLAN.h - 0.15, y)); if (c) Object.assign(c, { x, y }); else if (d && d.floor) d.floor = { x, y }; bump(); };
  const metres = (id) => { const c = DC.cableAt(id + ':eth1'); if (!c) return 0; const a = place(id), b = place(DC.owner(DC.other(c, id + ':eth1')).id); return Math.abs(a.x - b.x) + Math.abs(a.y - b.y) + 5; }; // along the ceiling, plus the drop into the rack

  /* ---------- break something, then find it ---------- */
  const online = () => now().iface && [...now().node.values()].filter((n) => (n.kind === 'host' || n.kind === 'client') && (ping(n.id) || {}).ok).map((n) => n.id);
  function breakIt(rnd = Math.random) {
    const n = now(), good = online(); if (cfg.fault) return no('One fault at a time. Fix this one first.'); if (!good.length) return no('Nothing reaches the internet yet. Build something that works first, then break it.');
    const hosts = good.filter((id) => n.node.get(id).kind === 'host'), was = (o, k) => (o[k] === undefined ? null : copy(o[k])), ideas = [];
    for (const id of hosts) {
      const a = n.addr.get(id), s = { mode: 'static', ip: a.ip, prefix: a.prefix, gw: a.gw }, p = a.ip.split('.'), put = (tell, h) => ideas.push({ kind: 'host', id, was: was(cfg.host, id), to: { ...s, ...h }, tell });
      put('Somebody typed the wrong gateway', { gw: [...p.slice(0, 3), 254].join('.') }); put('Somebody forgot the gateway', { gw: '' }); put('Somebody copied an address from another network', { ip: `10.0.77.${p[3]}` });
      const twin = hosts.find((x) => x !== id && n.addr.get(x).prefix === a.prefix && N.inNet(N.parse(n.addr.get(x).ip), N.parse(a.ip), a.prefix)); if (twin) put('Two machines were given the same address', { ip: n.addr.get(twin).ip });
      if (+p[3] > 8) put('Somebody typed a network size that is far too small', { prefix: 30 });
      const ref = n.iface(id).ports.find((r) => n.linkAt(r)); if (ref && !managed()) ideas.push({ kind: 'port', id: n.peer(ref), was: was(cfg.port, n.peer(ref)), to: n.mode(n.peer(ref)) === 20 ? 30 : 20, tell: 'A switch port was moved to another network' });
    }
    for (const l of DC.state.cables.filter((c) => c.type !== 'power' && !DC.kind(DC.owner(c.a)).fixed && !DC.kind(DC.owner(c.b)).fixed)) { ideas.push({ kind: 'cable', id: l.id, was: copy(l), to: null, tell: 'Somebody pulled a cable' }); const refs = [l.a, l.b].filter((r) => DC.kind(DC.owner(r)).passes); if (refs.length === 2 && !managed()) ideas.push({ kind: 'port', id: refs[0], was: was(cfg.port, refs[0]), to: 20, tell: 'The cable between two boxes stopped carrying every network' }); const ap = [l.a, l.b].find((r) => isAp(DC.owner(r))); if (ap) ideas.push({ kind: 'port', id: DC.other(l, ap), was: was(cfg.port, DC.other(l, ap)), to: 'trunk', tell: 'An access point’s switch port was set for switches only' }); }
    const boxes = DC.state.devices.filter((d) => d.rack && ['switch', 'poe', 'router'].includes(d.kind) && DC.running(d)); // a second cable between two boxes that already have one
    for (const a of boxes) for (const b of linked(a)) if (a.id < b.id && boxes.includes(b)) { const p = freeOf(a, (q) => q.type === 'rj45'), q = freeOf(b, (x) => x.type === 'rj45'); if (p && q) ideas.push({ kind: 'loop', id: p, was: { guard: cfg.guard }, to: { guard: false, a: p, b: q }, tell: 'Somebody ran a second cable between two boxes while loop protection was off' }); }
    for (const c of DC.state.cables) if (c.type === 'fibre' && !c.dirt) ideas.push({ kind: 'dirt', id: c.id, was: 0, to: 1, tell: 'Dust got onto the end of a fibre' });
    for (const v of nets()) ideas.push({ kind: 'net', id: v.id, was: copy(v), to: { ...v, dhcp: false }, tell: 'Automatic addresses were switched off' });
    for (const d of DC.state.devices.filter((x) => isAp(x) && DC.running(x))) ideas.push({ kind: 'ap', id: d.id, was: apSet(d.id), to: { ...apSet(d.id), pw: 0 }, tell: 'An access point’s power was turned right down' });
    DC.mark(); const back = DC.unmark, kinds = [...new Set(ideas.map((i) => i.kind))].sort(() => rnd() - 0.5);
    for (const k of [...kinds, ...kinds, ...kinds]) { const pool = ideas.filter((i) => i.kind === k && !i.tried), f = pool[Math.floor(rnd() * pool.length)]; if (!f) continue; f.tried = 1; apply(f, f.to); const hurt = good.filter((id) => !(ping(id) || {}).ok); if (hurt.length) { delete f.tried; cfg.fault = { ...f, hurt, hints: 0 }; DC.changed('fault'); return { ok: true, fault: cfg.fault }; } apply(f, f.was); }
    back(); return no('This network shrugged off everything. Impressive.');
  }
  function apply(f, v) {
    const s = { host: cfg.host, port: cfg.port, ap: cfg.ap }[f.kind]; if (s) { if (v == null) delete s[f.id]; else s[f.id] = copy(v); }
    else if (f.kind === 'loop') { cfg.guard = v.guard; const c = DC.cableAt(f.to.a); if (v.a) { if (!c && !DC.cableAt(v.b)) DC.state.cables.push({ id: DC.id('c'), type: 'copper', a: v.a, b: v.b }); } else if (c && [c.a, c.b].includes(f.to.b)) DC.state.cables = DC.state.cables.filter((x) => x !== c); DC.changed('cable'); }
    else if (f.kind === 'dirt') { const c = DC.cable(f.id); if (c) { if (v) c.dirt = v; else delete c.dirt; DC.changed('cable'); } }
    else if (f.kind === 'net') Object.assign(cfg.nets.find((n) => n.id === f.id) || {}, v);
    else if (v) { if (!DC.cableAt(v.a) && !DC.cableAt(v.b)) { DC.state.cables.push(copy(v)); DC.changed('cable'); } } else { const c = DC.cable(f.id); if (c) { DC.state.cables = DC.state.cables.filter((x) => x !== c); DC.changed('cable'); DC.emit('unplugged', c); } }
    bump();
  }
  const mend = () => { const f = cfg.fault; if (!f) return no('Nothing is broken.'); DC.mark(); apply(f, f.was); cfg.fault = null; DC.changed('fault'); return { ok: true, tell: f.tell }; };
  function checkFault() { const f = cfg.fault; if (!f || !f.hurt.every((id) => !now().iface(id) || (ping(id) || {}).ok)) return; cfg.fault = null; DC.changed('fault'); DC.emit('mended', f); }

  /* ---------- a digger in the street ---------- */
  const cutLine = (id) => { const d = DC.device(id); if (!d || !isLine(d) || cfg.cut[id]) return false; cfg.cut[id] = DC.rules.lineHours || 24; bump(); DC.changed('line'); DC.emit('line', { id, cut: true }); return true; };
  const mendLine = (id) => { if (!cfg.cut[id]) return; delete cfg.cut[id]; bump(); DC.changed('line'); if (DC.device(id)) DC.emit('line', { id, cut: false }); };
  DC.on('tick', ({ hours }) => { for (const id in cfg.cut) if ((cfg.cut[id] -= hours) <= 0 || !DC.device(id)) mendLine(id); });

  DC.net = {
    cutLine, mendLine, cutOff, lines: () => lines().map((d) => ({ id: d.id, name: d.name, cut: !!cfg.cut[d.id], hours: cfg.cut[d.id] || 0, used: (now().wan() || {}).node === d.id })), lan, setLan, link, renameNet, secondCable,
    NET: N, WIFI: L.WIFI, plan: PLAN, now, ping, place, move, metres, setHost, setPort, setNet, addNet, dropNet, setAp, setGuard, pace: 1, suggest, breakIt, mend, bump, far, swUp,
    ap: apSet, isAp, aps: () => DC.state.devices.filter((d) => isAp(d) && d.floor), air: (id) => { now(); return air.get(id) || null; }, managed: () => { now(); return managed(); }, nets: () => { now(); return nets(); }, get cfg() { return cfg; },
    charge: () => { now(); return charge; }, text: L.toText,
  };
  if (typeof module !== 'undefined') module.exports = DC;
})(typeof window !== 'undefined' ? window : globalThis);

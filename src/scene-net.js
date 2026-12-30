/* The Network scene, drawn two ways: a map of who is cabled to whom, and the floor plan with its radio waves.
   Rules live in network.js, cards and forms in net-ui.js. */
(function () {
  'use strict';
  const DC = window.DC, N = DC.net, P = DC.paint, pal = DC.pal, view = DC.view, PLAN = N.plan, WIFI = N.WIFI;

  /* ---------- how the new gear looks ---------- */
  const U = DC.U, W = DC.W, art = DC.art;
  const ports = (c, k) => { for (const p of k.ports) { c.save(); c.translate(p.x, p.y); art.port(c, p); c.restore(); } };
  const chassis = (c, tint) => { P.rect(c, 'enamel', 0, 0.5, W, U - 1, { radius: 1.5, raise: 1.4, tint }); for (const x of [0, W - 16]) { P.rect(c, 'steel', x, 0.5, 16, U - 1, { radius: 1, raise: 1 }); for (const y of [7.5, U - 7.5]) { c.fillStyle = pal.steelDark; c.beginPath(); c.arc(x + 8, y, 2.3, 0, 7); c.fill(); } } };
  const vents = (c, x, y, w, h) => { c.fillStyle = pal.hole; c.beginPath(); for (let a = x; a < x + w - 3; a += 6.5) c.roundRect(a, y, 3.4, h, 1.7); c.fill(); };
  art.router = {
    front(c) { chassis(c, '#2b444c'); vents(c, 28, 10, 150, 24); vents(c, 316, 10, 140, 24); P.rect(c, 'glass', 196, 8, 104, 28, { radius: 3, tint: '#0c1f25', raise: -1 }); },
    rear(c, k) { chassis(c, '#2b444c'); P.rect(c, 'plastic', 181, 8, 43, 28, { radius: 2, tint: pal.carrier }); P.rect(c, 'plastic', 227, 8, 86, 28, { radius: 2, tint: '#1c3138' }); vents(c, 408, 10, 46, 24); ports(c, k); },
    lights(c, d, face, t) { const on = DC.running(d); if (face === 'front') { DC.text(c, on ? (DC.online(d) ? 'ROUTING' : 'NO LINE') : '', 248, 22.5, 13, { align: 'center', weight: 700, fill: DC.online(d) ? '#9df3cf' : '#ffb27a' }); } else { art.lamp(c, 72, 22, 1.6, on ? pal.live : pal.off); art.links(c, d, t, on); } },
  };
  art.line2 = {
    front(c) { chassis(c, '#3f5a63'); P.rect(c, 'plastic', 28, 12, 120, 20, { radius: 2, tint: pal.carrier }); DC.text(c, 'Second line', 88, 22.8, 13, { align: 'center', weight: 700, fill: '#14343c' }); vents(c, 170, 14, 280, 16); },
    rear(c, k) { chassis(c, '#3f5a63'); P.rect(c, 'enamel', 150, 11, 290, 23, { radius: 2, tint: '#f4f7f6' }); DC.text(c, 'Second company, lines 1 and 2', 295, 23, 12, { align: 'center', fill: '#14343c', weight: 600 }); ports(c, k); },
    lights(c, d, face, t) { if (face === 'rear') art.links(c, d, t, DC.online(d)); },
  };
  art.poe = {
    front(c) { chassis(c, pal.steelDark); P.rect(c, 'plastic', 28, 6, 26, U - 12, { radius: 2, tint: '#e0a928' }); vents(c, 66, 10, 385, 24); },
    rear(c, k) { chassis(c, pal.steelDark); P.rect(c, 'plastic', 88, 4, 146, 3, { radius: 1.5, tint: '#e0a928' }); P.rect(c, 'plastic', 320, 4, 82, U - 8, { radius: 1.4, tint: '#2b444c' }); vents(c, 246, 10, 66, 24); vents(c, 412, 10, 44, 24); ports(c, k); },
    lights(c, d, face, t) { const on = DC.running(d); art.lamp(c, face === 'front' ? 41 : 72, 22, 1.7, on ? pal.live : pal.off); if (face !== 'front') art.links(c, d, t, on); },
  };
  const puck = (c, x, y, r, on) => { P.shadow(c, x - r, y - r, r * 2, r * 2, { height: r * 0.35, radius: r }); P.rect(c, 'plastic', x - r, y - r, r * 2, r * 2, { radius: r, tint: '#f7fafa', raise: r * 0.08 }); c.strokeStyle = '#c4d1d1'; c.lineWidth = r * 0.07; c.beginPath(); c.arc(x, y, r * 0.66, 0, 7); c.stroke(); c.fillStyle = on ? pal.live : pal.off; c.beginPath(); c.arc(x, y, r * 0.15, 0, 7); c.fill(); };
  art.ap = { front(c, k) { const h = k.u * U; P.rect(c, 'floor', 0, 0, W, h, { radius: 3, tint: '#cfdcdb' }); puck(c, W / 2, h / 2, 36, true); }, lights() {} };

  const ICON = { // small drawings, one unit across
    laptop(c) { P.rect(c, 'plastic', -0.5, -0.38, 1, 0.66, { radius: 0.06, tint: '#33505a' }); P.rect(c, 'glass', -0.44, -0.32, 0.88, 0.52, { radius: 0.03, tint: '#a9d4e2' }); P.rect(c, 'steel', -0.6, 0.28, 1.2, 0.12, { radius: 0.05, tint: '#8fa3a6' }); },
    phone(c) { P.rect(c, 'plastic', -0.27, -0.5, 0.54, 1, { radius: 0.1, tint: '#33505a' }); P.rect(c, 'glass', -0.22, -0.4, 0.44, 0.78, { radius: 0.03, tint: '#a9d4e2' }); },
    tablet(c) { P.rect(c, 'plastic', -0.4, -0.5, 0.8, 1, { radius: 0.08, tint: '#33505a' }); P.rect(c, 'glass', -0.33, -0.42, 0.66, 0.84, { radius: 0.03, tint: '#a9d4e2' }); },
    sensor(c) { P.rect(c, 'plastic', -0.36, -0.36, 0.72, 0.72, { radius: 0.2, tint: '#33505a' }); c.fillStyle = pal.brass; c.beginPath(); c.arc(0, 0, 0.13, 0, 7); c.fill(); },
  };
  N.icon = (c, kind, x, y, size) => { c.save(); c.translate(x, y); c.scale(size, size); (ICON[kind] || ICON.phone)(c); c.restore(); };
  N.puck = puck;
  const COL = { 10: '#4d7fc0', 20: '#2f9d74', 30: '#d99a1c', 40: '#a5307d', 50: '#d2650f', 60: '#7a62c9', 70: '#15899c', 80: '#8a6b3d', 90: '#c4476a' };
  N.colour = (v) => (v === 'trunk' ? pal.ink : COL[v] || (v ? `hsl(${Math.round(v * 13.75) % 360} 48% 44%)` : pal.soft));
  const WAVE = { 5: [58, 116, 214], 2: [214, 140, 12], x: [205, 62, 24] };

  const S = N.scene = { label: 'Network', icon: 'M12 3v6M6 15v-3h12v3M12 9v3M9.5 3h5v4h-5zM3.5 15h5v5h-5zM15.5 15h5v5h-5z', mode: 'map', zoom: { min: 0.6, max: 7 } };

  /* ================= the map ================= */
  const BW = 156, BH = 66, GX = 26, GY = 46; let map = { nodes: new Map(), edges: new Map(), box: { x: 0, y: 0, w: 600, h: 500 } }, mapKey = '';
  function layout() {
    const n = N.now(), phone = view.phone, nodes = new Map(), edges = new Map(), kids = new Map(), done = new Set(), extra = [];
    const top = DC.state.devices.find((d) => d.rack && d.kind === 'carrier'), root = top ? top.id : n.router && n.router.id;
    const link = (id) => n.portsOf(id).map((r) => ({ l: n.linkAt(r), o: n.peer(r).split(':')[0] })).sort((a, b) => (n.live(b.l) ? 1 : 0) - (n.live(a.l) ? 1 : 0));
    const spread = (start) => { const todo = [start]; done.add(start); while (todo.length) { const id = todo.shift(), mine = []; kids.set(id, mine); for (const { l, o } of link(id)) { if (!n.node.has(o)) continue; if (done.has(o)) { extra.push(l); continue; } done.add(o); mine.push({ id: o, link: l.id }); todo.push(o); } if (n.node.get(id).kind === 'ap') for (const c of N.cfg.clients) { const a = N.air(c.id); if (a && a.ap === id && !done.has(c.id)) { done.add(c.id); mine.push({ id: c.id, link: 'air:' + c.id }); kids.set(c.id, []); } } } };
    const second = root ? DC.state.devices.filter((d) => d.rack && d.kind === 'line2' && d.id !== root && n.node.has(d.id)).map((d) => d.id) : []; for (const id of second) { done.add(id); kids.set(id, []); }
    if (root) spread(root);
    const loose = []; for (const x of [...n.node.values()].sort((a, b) => link(b.id).length - link(a.id).length)) if (!done.has(x.id)) { spread(x.id); loose.push(x.id); }
    /* children without children sit in a grid, the others get their own column (or, on a phone, their own rows) */
    const put = (id, x, y) => { nodes.set(id, { id, x, y, w: BW, h: BH }); }, size = (id) => {
      const ch = kids.get(id) || [], leaf = ch.filter((k) => !(kids.get(k.id) || []).length), sub = ch.filter((k) => (kids.get(k.id) || []).length).map((k) => ({ ...k, s: size(k.id) })), cols = phone ? Math.min(2, leaf.length) : leaf.length <= 4 ? leaf.length : Math.min(6, Math.ceil(Math.sqrt(leaf.length * 1.6))), rows = cols ? Math.ceil(leaf.length / cols) : 0;
      const gw = cols ? cols * (BW + GX) - GX : 0, gh = rows * (BH + GY); let w, h; if (phone) { w = Math.max(BW, gw, ...sub.map((k) => k.s.w)); h = BH + GY + gh + sub.reduce((t, k) => t + k.s.h, 0); } else { w = Math.max(BW, gw + sub.reduce((t, k) => t + k.s.w + GX, 0) - (gw ? 0 : GX)); h = BH + GY + Math.max(gh, ...sub.map((k) => k.s.h), 0); }
      return { ch, leaf, sub, cols, gw, gh, w, h };
    };
    const set = (id, s, x, y) => {
      put(id, x + (s.w - BW) / 2, y); const y1 = y + BH + GY; let sx = x + (phone || s.sub.length ? 0 : (s.w - s.gw) / 2); const gx = phone ? x + (s.w - s.gw) / 2 : sx;
      s.leaf.forEach((k, i) => { put(k.id, gx + (i % s.cols) * (BW + GX), y1 + Math.floor(i / s.cols) * (BH + GY)); }); let at = phone ? y1 + s.gh : gx + (s.gw ? s.gw + GX : 0);
      if (!phone && s.sub.length && !s.gw && s.sub.length === 1) at = x + (s.w - s.sub[0].s.w) / 2;
      for (const k of s.sub) { if (phone) { set(k.id, k.s, x + (s.w - k.s.w) / 2, at); at += k.s.h; } else { set(k.id, k.s, at, y1); at += k.s.w + GX; } }
      [...s.leaf, ...s.sub].forEach((k, i) => edges.set(k.link, { id: k.link, a: id, b: k.id, i, of: s.ch.length, first: Math.abs(nodes.get(k.id).y - y1) < 1, gut: phone && s.sub.some((q) => q.id === k.id) ? x - 16 - i * 5 : null }));
    };
    let bottom = 0, wide = BW; const row = phone ? BW * 2 + GX : (BW + GX) * Math.min(4, loose.length) - GX; if (root) { const s = size(root); set(root, s, Math.max(0, (loose.length ? row - s.w : 0) / 2), BH + GY); wide = Math.max(s.w, row); bottom = BH + GY + s.h; const r = nodes.get(root); put('internet', r.x, 0); if (n.wan() || top) edges.set('wan', { id: 'wan', a: 'internet', b: root, i: 0, of: 1 + second.length, first: true });
      second.forEach((id, k) => { put(id, r.x + (k + 1 - second.length / 2) * (BW + GX), r.y); edges.set('wan:' + id, { id: 'wan:' + id, a: 'internet', b: id, i: k + 1, of: 1 + second.length, first: true }); }); r.x -= second.length / 2 * (BW + GX);
      for (const l of extra) { const line = second.find((id) => [l.a, l.b].some((x) => x.startsWith(id + ':'))); if (!line) continue; const to = (l.a.startsWith(line + ':') ? l.b : l.a).split(':')[0], q = nodes.get(to); if (!q || Math.abs(q.y - r.y - BH - GY) > 1) continue; edges.set(l.id, { id: l.id, a: line, b: to, i: 0, of: 1, first: true, bo: 14 }); for (const e of edges.values()) if (e.a === root && e.b === to) e.bo = -14; } }
    if (loose.length) { const y0 = bottom + 34; let x = 0, y = y0, hi = 0; const max = phone ? BW * 2 + GX : Math.max(wide, (BW + GX) * 4 - GX); for (const id of loose) { const s = size(id); if (x && x + s.w > max + 1) { x = 0; y += hi; hi = 0; } set(id, s, x, y); x += s.w + GX; hi = Math.max(hi, s.h); } map.apart = { y: y0 - 26, n: loose.length }; } else map.apart = null;
    for (const l of extra) if (!edges.has(l.id)) edges.set(l.id, { id: l.id, a: l.a.split(':')[0], b: l.b.split(':')[0], extra: 1 });
    for (const e of edges.values()) e.pts = route(e, nodes);
    const all = [...nodes.values()], x0 = Math.min(0, ...all.map((q) => q.x)), x1 = Math.max(BW, ...all.map((q) => q.x + BW)), y1 = Math.max(BH, ...all.map((q) => q.y + BH)); const was = map.nodes; map.nodes = nodes; map.edges = edges; map.box = { x: x0 - (phone ? 28 : 100), y: -14, w: x1 - x0 + (phone ? 52 : 124), h: y1 + 34 };
    for (const q of all) { const o = was.get(q.id); q.sx = new DC.Spring(o ? o.sx.x : q.x, 130, 20); q.sy = new DC.Spring(o ? o.sy.x : q.y, 130, 20); q.sx.to = q.x; q.sy.to = q.y; }
  }
  function route(e, nodes) { // right angles: down from the parent, along a lane, into the child
    const a = nodes.get(e.a), b = nodes.get(e.b); if (!a || !b) return []; if (e.extra && (view.phone || Math.abs(a.x - b.x) < BW)) { const x = Math.max(...[...nodes.values()].filter((q) => q.y > Math.min(a.y, b.y) - BH && q.y < Math.max(a.y, b.y) + BH).map((q) => q.x + BW)) + 11, ya = a.y + BH / 2 + 8, yb = b.y + BH / 2 - 8; return [[a.x + BW, ya], [x, ya], [x, yb], [b.x + BW, yb]]; } if (e.extra) { const y = Math.min(a.y, b.y) - 14; return [[a.x + a.w - 24, a.y], [a.x + a.w - 24, y], [b.x + b.w - 24, y], [b.x + b.w - 24, b.y]]; }
    const off = (e.i - (e.of - 1) / 2) * Math.min(9, 100 / e.of), sx = a.x + a.w / 2 + off, sy = a.y + a.h, bx = b.x + b.w / 2 + (e.bo || 0), lane = sy + 9 + ((bx < sx ? e.i : e.of - 1 - e.i) % 6) * 5;
    if (Math.abs(bx - sx) < 1.5) return [[bx, sy], [bx, b.y]]; if (e.first) return [[sx, sy], [sx, lane], [bx, lane], [bx, b.y]];
    const gx = e.gut != null ? e.gut : b.x - 6 - (e.i % 4) * 4; return [[sx, sy], [sx, lane], [gx, lane], [gx, b.y + b.h / 2], [b.x, b.y + b.h / 2]];
  }
  const trace = (c, pts) => { c.beginPath(); c.moveTo(...pts[0]); for (let i = 1; i < pts.length - 1; i++) { const [p, q, r] = [pts[i - 1], pts[i], pts[i + 1]], m = Math.min(9, Math.hypot(q[0] - p[0], q[1] - p[1]) / 2, Math.hypot(r[0] - q[0], r[1] - q[1]) / 2); c.arcTo(q[0], q[1], r[0], r[1], m); } c.lineTo(...pts[pts.length - 1]); };
  const along = (pts, t) => { let len = 0; const seg = []; for (let i = 1; i < pts.length; i++) { const d = Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]); seg.push(d); len += d; } let d = t * len; for (let i = 0; i < seg.length; i++) { if (d <= seg[i] || i === seg.length - 1) { const f = seg[i] ? Math.min(1, d / seg[i]) : 0; return { x: pts[i][0] + (pts[i + 1][0] - pts[i][0]) * f, y: pts[i][1] + (pts[i + 1][1] - pts[i][1]) * f }; } d -= seg[i]; } return { x: pts[0][0], y: pts[0][1] }; };
  /* where something is while crossing one hop, on whichever drawing is showing */
  const between = (from, to, link, t) => {
    if (S.mode === 'radio') { const a = N.place(from), b = N.place(to); if (!a || !b || Math.hypot(a.x - b.x, a.y - b.y) < 0.05) return null; return String(link).startsWith('air:') ? { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t } : along([[a.x, a.y], [a.x, b.y], [b.x, b.y]], t); }
    const e = map.edges.get(link); return e && e.pts.length ? along(e.pts, e.a === from ? t : 1 - t) : null;
  };

  /* ---------- tests: a packet out and back ---------- */
  let probe = null, small = [], nextSmall = 0;
  S.test = (from, to) => { const r = N.ping(from, to); if (!r) return null; probe = { from, to, r, path: r.path || [], leg: 0, k: 0, back: false, over: (r.path || []).length < 2, age: 0 }; DC.emit('tested', probe); return r; };
  S.clearTest = () => { probe = null; };
  Object.defineProperty(S, 'probe', { get: () => probe });
  function stepProbe(dt) {
    if (!probe) return; if (probe.over) { probe.age += dt; return; } probe.k += dt / (DC.settings.calm ? 0.01 : 0.24); if (probe.k < 1) return; probe.k = 0; probe.leg++;
    if (probe.leg < probe.path.length - 1) return; if (!probe.back && (probe.r.ok || probe.r.reply)) { probe.back = true; probe.leg = 0; probe.path = probe.r.ok ? [...probe.r.path].reverse().map((p, i, a) => ({ node: p.node, link: i ? a[i - 1].link : null })) : [probe.path[probe.path.length - 1]]; if (probe.path.length < 2) probe.over = true; return; } probe.over = true; DC.emit('probe-over', probe);
  }
  function life(dt) { // everyday traffic, so a working network looks alive
    if (DC.settings.calm) { small = []; return; } if ((nextSmall -= dt) < 0) { nextSmall = 0.35 + Math.random() * 0.5; const n = N.now(), all = [...n.node.values()].filter((x) => (x.kind === 'host' || x.kind === 'client')), x = !ride && all[Math.floor(Math.random() * all.length)], r = x && N.ping(x.id); if (r && r.ok && small.length < 14 && r.path.length > 1) { const inn = Math.random() < 0.6, p = inn ? [...r.path].reverse().map((q, i, a) => ({ node: q.node, link: i ? a[i - 1].link : null })) : r.path; small.push({ path: p, leg: 0, k: 0, from: inn ? 'internet' : x.id, to: inn ? x.id : 'internet', r }); } }
    for (const s of small) { s.k += dt / 0.42; if (s.k >= 1) { s.k = 0; s.leg++; } } small = small.filter((s) => s.leg < s.path.length - 1);
  }
  /* ---------- riding along with one packet: it waits at every stop until you have read the line ---------- */
  let ride = null; Object.defineProperty(S, 'ride', { get: () => ride });
  const dots = () => [...small.map((s) => ({ s, path: s.path, leg: s.leg, k: s.k, from: s.from, to: s.to, r: s.r })), ...DC.traffic.packets.map((p) => ({ path: p.path, leg: p.leg, k: p.k, from: p.job.from, to: p.job.to, r: { ok: true } }))];
  const packetAt = (p) => { let best = null, bd = Math.max(10, p.reach * 0.7); for (const d of dots()) { const a = d.path[d.leg], b = d.path[d.leg + 1], q = b && between(a.node, b.node, b.link, d.k), m = q ? Math.hypot(q.x - p.x, q.y - p.y) : 1e9; if (m < bd) { bd = m; best = d; } } return best; };
  S.follow = (d) => { // d: { from, to, path, why, reply } as ping returns it, and leg and k when it is already on its way
    const stops = N.now().tell(d); if (!stops.length) return; S.endRide(true); S.show('map'); DC.select(null); probe = null; if (d.s) small = small.filter((x) => x !== d.s);
    const going = d.k != null && stops[d.leg + 1]; ride = { from: d.from, to: d.to, stops, i: going ? d.leg + 1 : 0, k: going ? d.k : 1, speed: DC.state.speed, tested: !!d.tested }; DC.state.speed = 0; N.pace = 0.06; document.body.classList.add('riding'); aim(); DC.emit('ride', ride);
  };
  S.endRide = (quiet) => { if (!ride) return; const { from, speed, tested } = ride; ride = null; N.pace = 1; if (!DC.state.speed) DC.state.speed = speed; document.body.classList.remove('riding'); DC.emit('ride', null); if (quiet) return; if (tested) DC.select(from); if (DC.selected !== from || !compact()) DC.fit(); };
  S.rideTo = (i) => { if (!ride) return; if (ride.k < 1) ride.k = 1; else { const on = i > ride.i; ride.i = Math.max(0, Math.min(ride.stops.length - 1, i)); ride.k = on && !DC.settings.calm ? 0 : 1; } aim(); DC.emit('ride', ride); };
  const ridePos = () => { const b = ride.stops[ride.i], a = ride.stops[ride.i - 1], q = map.nodes.get(b.node), rest = q && { x: q.x + BW / 2, y: q.y }; return ride.k < 1 && a ? between(a.node, b.node, b.link, ride.k) || rest : rest; };
  const aim = () => { const p = ridePos(); if (!p) return; const [w, h] = view.phone ? [350, 250] : DC.sideways() ? [330, 200] : [760, 460]; DC.fit({ x: p.x - w / 2, y: p.y - h * 0.45, w, h }, false, 4); };
  function stepRide(dt) { if (!ride || ride.k >= 1) return; ride.k = Math.min(1, ride.k + dt / 0.9); aim(); if (ride.k === 1) DC.emit('ride', ride); }
  function drawRide(c) {
    const p = ride && ridePos(); if (!p) return; const bad = ride.k === 1 && ride.stops[ride.i].why, w = 30, h = 21; c.save(); c.translate(p.x, p.y); P.shadow(c, -w / 2, -h / 2, w, h, { height: 4, radius: 4 }); P.rect(c, 'plastic', -w / 2, -h / 2, w, h, { radius: 4, tint: bad ? pal.feedB : pal.violet });
    c.strokeStyle = '#fff'; c.lineWidth = 2; c.lineCap = c.lineJoin = 'round'; c.beginPath(); if (bad) { c.moveTo(-5, -5); c.lineTo(5, 5); c.moveTo(5, -5); c.lineTo(-5, 5); } else { c.moveTo(-10, -5.5); c.lineTo(0, 2); c.lineTo(10, -5.5); } c.stroke(); c.restore();
  }
  /* a storm multiplies without end, so it is drawn from the clock and never simulated packet by packet */
  let stormAt = null;
  function drawStorm(c, n) {
    if (!n.storm.on) { stormAt = null; return; } if (stormAt == null) stormAt = view.time; const age = view.time - stormAt, t = DC.settings.calm ? 0 : view.time, each = Math.floor(160 / Math.max(1, n.storm.links.size)); c.fillStyle = pal.feedB;
    for (const e of map.edges.values()) { if (!n.storm.links.has(e.id) || !e.pts.length) continue; let len = 0; for (let i = 1; i < e.pts.length; i++) len += Math.hypot(e.pts[i][0] - e.pts[i - 1][0], e.pts[i][1] - e.pts[i - 1][1]); const m = Math.min(each, Math.ceil(len / 11), Math.ceil(2 ** Math.min(6, 1 + age * 1.4))); for (let i = 0; i < m; i++) { const f = (i * 0.618 + t * (0.9 + (i % 3) * 0.25) * 90 / Math.max(60, len)) % 1, p = along(e.pts, i % 2 ? f : 1 - f); c.beginPath(); c.arc(p.x + (i % 3 - 1) * 3, p.y + (i % 5 - 2) * 1.4, 2.7, 0, 7); c.fill(); } }
  }
  const disc = (c, u) => (p, r, fill) => { c.fillStyle = fill; c.beginPath(); c.arc(p.x, p.y, r * u, 0, 7); c.fill(); };
  function drawPackets(c, u) {
    const dot = disc(c, u);
    for (const s of small) { const a = s.path[s.leg], b = s.path[s.leg + 1], p = between(a.node, b.node, b.link, s.k); if (p) { c.globalAlpha = 0.55; dot(p, 2.6, pal.ink); c.globalAlpha = 1; } }
    for (const q of DC.traffic.packets) { const a = q.path[q.leg], b = q.path[q.leg + 1], p = b && between(a.node, b.node, b.link, q.k); if (p) { P.rect(c, 'plastic', p.x - 7 * u, p.y - 5 * u, 14 * u, 10 * u, { radius: 2 * u, tint: pal.violet }); c.strokeStyle = '#fff'; c.lineWidth = 1.2 * u; c.beginPath(); c.moveTo(p.x - 5 * u, p.y - 3 * u); c.lineTo(p.x, p.y + 1 * u); c.lineTo(p.x + 5 * u, p.y - 3 * u); c.stroke(); } }
    if (probe && !probe.over) { const a = probe.path[probe.leg], b = probe.path[probe.leg + 1], p = b && between(a.node, b.node, b.link, probe.k); if (p) { c.globalAlpha = 0.3; dot(p, 13, pal.violet); c.globalAlpha = 1; dot(p, 6.5, pal.violet); } }
  }
  function drawStop(c, u) { // where a failed test got stuck
    const end = probe && probe.over && !probe.r.ok && probe.r.path && probe.r.path[probe.r.path.length - 1]; if (end) { const q = S.mode === 'radio' ? N.place(end.node) : map.nodes.get(end.node); if (q) { const x = S.mode === 'radio' ? q.x : q.x + BW - 4, y = S.mode === 'radio' ? q.y - 0.32 : q.y + 4; cross(c, x, y, u); } }
  }
  const cross = (c, x, y, u) => { const r = 11 * u; disc(c, u)({ x, y }, 11, pal.feedB); c.strokeStyle = '#fff'; c.lineWidth = 2.6 * u; c.lineCap = 'round'; c.beginPath(); c.moveTo(x - r * 0.4, y - r * 0.4); c.lineTo(x + r * 0.4, y + r * 0.4); c.moveTo(x + r * 0.4, y - r * 0.4); c.lineTo(x - r * 0.4, y + r * 0.4); c.stroke(); };
  const lit = () => new Set(ride ? ride.stops.slice(1, ride.i + 1).map((p) => p.link) : probe && probe.r.path ? probe.r.path.map((p) => p.link).filter(Boolean) : []);

  function drawMap(c) {
    const n = N.now(), on = lit(), sel = DC.selected, way = n.wan();
    const cuts = []; if (map.apart) { c.strokeStyle = pal.line; c.lineWidth = 1.5; c.beginPath(); c.moveTo(map.box.x, map.apart.y); c.lineTo(map.box.x + map.box.w, map.apart.y); c.stroke(); DC.text(c, 'Not connected', map.box.x + 6, map.apart.y + 13, 12.5, { fill: pal.soft, weight: 600 }); }
    for (const e of [...map.edges.values()].sort((a, b) => on.has(a.id) - on.has(b.id))) {
      if (!e.pts.length) continue; const l = DC.cable(e.id), real = l && n.linkAt(l.a), street = /^wan/.test(e.id), up = street ? !!n.node.get(e.b) && !n.node.get(e.b).cut : String(e.id).startsWith('air:') ? true : real && n.live(real), v = real ? n.vlanLinks(real) : null, air = String(e.id).startsWith('air:'), line = street || (l && [l.a, l.b].some((r) => DC.kind(DC.owner(r)).source === 'network'));
      const idle = (l && n.standby(e.id)) || (line && up && way && (street ? way.out !== e.id : way.link && way.link !== e.id && [l.a, l.b].some((r) => r.startsWith(n.router.id + ':')))), col = !up ? pal.feedB : idle ? pal.steel : line ? pal.carrier : air ? N.colour(n.vlanOf(n.iface(e.id.slice(4)))) : N.colour(v), w = idle ? 3 : v === 'trunk' || line ? 5.5 : 3.2; c.save(); c.lineCap = 'round'; c.lineJoin = 'round';
      if (sel === e.id || on.has(e.id)) { trace(c, e.pts); c.strokeStyle = on.has(e.id) && probe && !probe.r.ok ? pal.feedB : pal.violet; c.globalAlpha = 0.28; c.lineWidth = w + 9; c.stroke(); c.globalAlpha = 1; }
      trace(c, e.pts); if (!up || idle) c.setLineDash([7, 7]); else if (air) c.setLineDash([1, 7]); c.strokeStyle = col; c.lineWidth = air ? 4 : w; c.stroke(); if (v === 'trunk' && up && !line && !idle) { trace(c, e.pts); c.strokeStyle = pal.ground; c.lineWidth = 1.6; c.stroke(); } c.restore(); if (street && !up) cuts.push(along(e.pts, 0.5));
    }
    drawPackets(c, 1); drawStorm(c, n); for (const p of cuts) cross(c, p.x, p.y, 1);
    for (const q of map.nodes.values()) { c.save(); c.translate(q.sx.x, q.sy.x); drawNode(c, q, n); c.restore(); }
    drawStop(c, 1); drawRide(c);
    if (S.line) { const a = map.nodes.get(S.line.from), hit = S.line.to && map.nodes.get(S.line.to); c.strokeStyle = pal.violet; c.lineWidth = 3; c.setLineDash([2, 7]); c.lineCap = 'round'; c.beginPath(); c.moveTo(a.x + BW / 2, a.y + BH / 2); c.lineTo(hit ? hit.x + BW / 2 : S.line.x, hit ? hit.y + BH / 2 : S.line.y); c.stroke(); c.setLineDash([]); if (hit) { c.beginPath(); c.roundRect(hit.x - 4, hit.y - 4, BW + 8, BH + 8, 14); c.stroke(); } }
  }
  const health = (id, n) => { const x = n.node.get(id); if (id === 'internet') return n.wan() ? 1 : 0; if (x.kind === 'host' || x.kind === 'client') return (N.ping(id) || {}).ok ? 1 : 0; const d = DC.device(id); return x.cut ? 0 : x.up ? (DC.online(d) ? 1 : 0.5) : 0; };
  const clip = (c, s, w) => { if (c.measureText(s).width <= w) return s; while (s.length > 2 && c.measureText(s + '…').width > w) s = s.slice(0, -1); return s + '…'; };
  function drawNode(c, q, n) {
    const x = n.node.get(q.id), d = DC.device(q.id), net = q.id === 'internet'; if (!x && !net) return; P.shadow(c, 0, 0, BW, BH, { height: 5, radius: 11 }); c.fillStyle = pal.panel; c.beginPath(); c.roundRect(0, 0, BW, BH, 11); c.fill();
    if (DC.selected === q.id || (ride && ride.k === 1 && ride.stops[ride.i].node === q.id)) { c.strokeStyle = pal.violet; c.lineWidth = 3; c.beginPath(); c.roundRect(-1, -1, BW + 2, BH + 2, 12); c.stroke(); }
    const h = health(q.id, n), good = h === 1; let name = net ? 'Internet' : x.name, sub = '', left = 14;
    if (net) { c.strokeStyle = pal.carrier; c.lineWidth = 2; const gx = BW - 26, gy = BH / 2; c.beginPath(); c.arc(gx, gy, 13, 0, 7); c.moveTo(gx - 13, gy); c.lineTo(gx + 13, gy); c.stroke(); c.beginPath(); c.ellipse(gx, gy, 5.5, 13, 0, 0, 7); c.stroke(); sub = good ? 'Line is up' : N.cutOff() ? 'Line is cut' : 'Nothing connected'; }
    else if (x.kind === 'client') { const k = N.cfg.clients.find((o) => o.id === q.id); if (k) N.icon(c, k.kind, 24, BH / 2, 30); left = 44; const a = n.addr.get(q.id); sub = N.air(q.id) ? a.ip || 'No address' : 'No signal'; }
    else if (x.kind === 'ap') { N.puck(c, 23, BH / 2, 15, x.up); left = 44; const s = N.ap(q.id); sub = x.up ? `${s.band === 5 ? '5' : '2.4'} GHz, ch ${s.ch}` : 'No power'; }
    else { const s = (BW - 20) / DC.W, k = DC.kind(d); c.save(); c.translate(10, 9); c.scale(s, s); c.beginPath(); c.rect(0, 0, DC.W, U); c.clip(); DC.drawMachine(c, d, 'front', { s: view.s * s, dpr: view.dpr, time: view.time }); c.restore(); if (x.kind === 'host') { const a = n.addr.get(q.id); sub = !x.up ? 'Off' : a && a.ip ? a.ip : 'No address'; } else sub = !x.up ? 'Off' : x.cut ? 'Line is cut' : x.kind === 'router' ? (d.kind === 'carrier' ? 'Runs one simple network' : `Joins ${N.nets().length} networks`) : x.kind === 'patch' ? (d.kind === 'line2' && (n.wan() || {}).node !== d.id ? (n.portsOf(d.id).length ? 'On standby' : 'Not connected') : 'Line to the street') : `${n.portsOf(q.id).length} of ${k.ports.filter((p) => p.type !== 'c14').length} ports used`; }
    const tall = d && x.kind !== 'ap', y1 = tall ? 34 : BH / 2 - 9, w = BW - left - (net ? 44 : 8); c.font = '600 13.5px "Familjen Grotesk", Arial, sans-serif'; DC.text(c, clip(c, name, w - 14), left + 13, y1, 13.5, { weight: 600 }); c.fillStyle = good ? '#1f9d6a' : h ? pal.warn : pal.feedB; c.beginPath(); c.arc(left + 4, y1, 4, 0, 7); c.fill(); if (!good) { c.fillStyle = pal.panel; c.fillRect(left + 1.6, y1 - 0.9, 4.8, 1.8); }
    c.font = '500 12px "Familjen Grotesk", Arial, sans-serif'; DC.text(c, clip(c, sub, w), left, y1 + 18, 12, { fill: pal.soft });
    const j = DC.traffic.jobs.find((o) => o.to === q.id); if (j) { c.fillStyle = pal.line; c.fillRect(left, BH - 6, w, 3); c.fillStyle = pal.violet; c.fillRect(left, BH - 6, w * DC.traffic.progress(j), 3); }
  }

  /* ================= the floor plan and its waves ================= */
  const PX = 18, GW = Math.ceil(PLAN.w * PX), GH = Math.ceil(PLAN.h * PX), LUT = Float32Array.from({ length: 1024 }, (_, i) => Math.cos(i / 1024 * 2 * Math.PI)); const sheet = document.createElement('canvas'); sheet.width = GW; sheet.height = GH; const sc = sheet.getContext('2d'), img = sc.createImageData(GW, GH); const fields = new Map(); let waveAt = 0, coverKey = '', share = 0;
  S.cover = false; const compact = () => view.phone || DC.sideways();
  const field = (id, key, level, x, y, len) => { // what one transmitter does to every spot on the plan, worked out once per change
    const f = fields.get(id); if (f && f.key === key) return f; const amp = new Float32Array(GW * GH), ph = new Float32Array(GW * GH), dbm = new Float32Array(GW * GH);
    for (let j = 0, i = 0; j < GH; j++) for (let k = 0; k < GW; k++, i++) { const px = (k + 0.5) / PX, py = (j + 0.5) / PX, p = level(px, py); dbm[i] = p; const a = Math.max(0, Math.min(1, (p + 82) / 46)); amp[i] = a * a * (3 - 2 * a) * 0.95; ph[i] = Math.hypot(px - x, py - y) / len * 1024; }
    const out = { key, amp, ph, dbm }; fields.set(id, out); return out;
  };
  function transmitters() {
    const walls = DC.radioWalls(), wk = walls.length + JSON.stringify(walls.slice(-40)), list = [];
    for (const d of N.aps()) { if (!DC.running(d)) continue; const a = { ...d.floor, ...N.ap(d.id) }; list.push({ id: d.id, set: a.band + '/' + a.ch, col: WAVE[a.band], wifi: 1, f: field(d.id, `${a.x.toFixed(2)},${a.y.toFixed(2)},${a.pw},${a.band}${wk}`, (x, y) => WIFI.rssi(a, x, y, walls), a.x, a.y, a.band === 5 ? 0.42 : 0.78) }); }
    let n = 0; for (const e of DC.ether.list.values()) if (e.on && n++ < 4) list.push({ id: e.id, set: e.id, col: WAVE.x, f: field(e.id, `${e.x.toFixed(2)},${e.y.toFixed(2)},${e.pw},${e.mhz}${wk}`, (x, y) => DC.ether.level(e, x, y), e.x, e.y, Math.max(0.3, Math.min(1.2, 1500 / e.mhz))) });
    for (const id of fields.keys()) if (!list.some((t) => t.id === id)) fields.delete(id); return list;
  }
  function paintWaves() {
    const list = transmitters(), D = img.data, t = DC.settings.calm ? 0 : view.time * 1500, groups = {}; for (const x of list) (groups[x.set] = groups[x.set] || []).push(x); const gs = Object.values(groups);
    for (let i = 0, o = 0; i < GW * GH; i++, o += 4) {
      let r = 0, g = 0, b = 0, a = 0; for (const q of gs) { let v = 0, m = 0; for (const x of q) { const am = x.f.amp[i]; if (am < 0.004) continue; m += am; v += am * LUT[(x.f.ph[i] - t) & 1023]; } if (!m) continue; const crest = v > 0 ? v * v / m : 0, w = Math.min(0.8, m * 0.13 + crest * 0.62), col = q[0].col; r += col[0] * w; g += col[1] * w; b += col[2] * w; a += w; } // equal channels add up like real waves, so they show interference
      if (a) { D[o] = r / a; D[o + 1] = g / a; D[o + 2] = b / a; D[o + 3] = Math.min(0.85, a) * 255; } else D[o + 3] = 0;
    }
    sc.putImageData(img, 0, 0);
  }
  const STEP = [[-55, [31, 122, 140]], [-67, [84, 170, 160]], [-75, [224, 190, 92]], [WIFI.JOIN, [226, 140, 72]]];
  function paintCover() {
    const list = transmitters().filter((t) => t.wifi), D = img.data; let good = 0; for (let i = 0, o = 0; i < GW * GH; i++, o += 4) { let p = -200; for (const t of list) if (t.f.dbm[i] > p) p = t.f.dbm[i]; if (p > -67) good++; const s = STEP.find(([l]) => p > l); if (s) { D[o] = s[1][0]; D[o + 1] = s[1][1]; D[o + 2] = s[1][2]; D[o + 3] = 175; } else D[o + 3] = 0; } share = good / (GW * GH); sc.putImageData(img, 0, 0);
  }
  S.share = () => { const list = transmitters().filter((t) => t.wifi); let good = 0; for (let i = 0; i < GW * GH; i += 3) if (list.some((t) => t.f.dbm[i] > -67)) good++; return good * 3 / (GW * GH); };

  const FURN = [['desk', 8, 1.1, 1.5, 0.7], ['desk', 8, 3.4, 1.5, 0.7], ['desk', 10.3, 1.1, 1.5, 0.7], ['desk', 10.3, 3.4, 1.5, 0.7], ['shelf', 0.3, 8.3, 0.5, 2.9], ['shelf', 2.8, 8.3, 0.5, 2.9], ['shelf', 1.5, 9.2, 0.5, 2], ['desk', 4.1, 10.7, 3.2, 0.6], ['shelf', 4, 7.7, 0.5, 2], ['sofa', 8.2, 10.4, 2, 0.8], ['sofa', 11.3, 8.2, 0.8, 1.9], ['round', 9.8, 9, 0.9, 0.9]];
  function drawPlan(c) {
    const px = 1 / view.s; P.shadow(c, -0.2, -0.2, PLAN.w + 0.4, PLAN.h + 0.4, { height: 0.2, radius: 0.05 }); P.rect(c, 'floor', -0.2, -0.2, PLAN.w + 0.4, PLAN.h + 0.4, { radius: 0.05 });
    c.strokeStyle = pal.line; c.lineWidth = 0.012; for (const [k, x, y, w, h] of FURN) { c.beginPath(); if (k === 'round') c.arc(x + w / 2, y + h / 2, w / 2, 0, 7); else c.roundRect(x, y, w, h, k === 'sofa' ? 0.2 : 0.04); c.fillStyle = pal.ground; c.globalAlpha = 0.6; c.fill(); c.globalAlpha = 1; c.stroke(); }
    if (S.cover) { const k = [...fields.values()].map((f) => f.key).join() + N.aps().map((d) => DC.running(d)).join(); if (k !== coverKey || waveAt) { transmitters(); paintCover(); coverKey = [...fields.values()].map((f) => f.key).join() + N.aps().map((d) => DC.running(d)).join(); waveAt = 0; } } else if (view.time - waveAt > 0.03) { paintWaves(); waveAt = view.time; }
    c.save(); c.beginPath(); c.rect(-0.1, -0.1, PLAN.w + 0.2, PLAN.h + 0.2); c.clip(); c.imageSmoothingEnabled = !S.cover; c.imageSmoothingQuality = 'high'; c.drawImage(sheet, 0, 0, PLAN.w, PLAN.h); c.restore();
    const TH = { conc: [0.2, pal.wall], brick: [0.2, DC.night() ? '#a8674f' : '#a4583d'], dry: [0.12, pal.steel], glass: [0.07, '#5bb0c9'], rack: [0, ''] }; c.lineCap = 'butt';
    for (const [x0, y0, x1, y1, k] of DC.radioWalls()) { const [w, col] = TH[k] || TH.dry; if (!w) continue; const h = y0 === y1, e = w / 2 * (x1 + y1 > x0 + y0 ? 1 : -1); c.strokeStyle = col; c.lineWidth = w; c.beginPath(); c.moveTo(x0 - (h ? e : 0), y0 - (h ? 0 : e)); c.lineTo(x1 + (h ? e : 0), y1 + (h ? 0 : e)); c.stroke(); }
    c.lineWidth = 0.02; c.strokeStyle = pal.soft; for (const [x, y, w, dir] of PLAN.doors) { c.beginPath(); c.moveTo(x, y); c.lineTo(x, y + dir * w); c.arc(x, y, w, dir * Math.PI / 2, 0, dir > 0); c.stroke(); }
    if (view.s > 17) for (const [name, x, y] of PLAN.rooms) if (name) DC.text(c, name, x + 0.22, y + 0.34, Math.max(0.24, 11 / view.s), { weight: 600, fill: pal.ink });
    for (const d of N.aps()) { const s = N.far(d, 'eth1'), b = s && N.place(s.id); if (!b) continue; const a = d.floor; c.strokeStyle = pal.ink; c.globalAlpha = DC.selected === d.id ? 0.9 : 0.3; c.lineWidth = 0.03; c.setLineDash([0.09, 0.07]); c.beginPath(); c.moveTo(a.x, a.y); c.lineTo(a.x, b.y); c.lineTo(b.x, b.y); c.stroke(); c.setLineDash([]); c.globalAlpha = 1; }
    for (const r of DC.state.racks) { const b = DC.rackBox(r); P.rect(c, 'enamel', b.x, b.y, b.w, b.h, { radius: 0.04, tint: pal.frame, raise: 0.02 }); DC.text(c, r.name, b.x + b.w / 2, b.y + b.h / 2, 0.17, { align: 'center', weight: 600, fill: '#eaf4f2' }); }
    const sel = N.cfg.clients.find((q) => q.id === DC.selected), air = sel && N.air(sel.id); if (air) drawBeam(c, sel, { ...N.place(air.ap), ...N.ap(air.ap) });
    drawPackets(c, 1.2 * px); drawStop(c, 1.2 * px);
    for (const d of N.aps()) { const { x, y } = d.floor; if (DC.selected === d.id) ring(c, x, y, 0.32); puck(c, x, y, 0.2, DC.running(d)); if (!compact() || view.s > 45) tag(c, d.name, x, y + Math.max(0.4, 24 / view.s), DC.running(d) ? null : 'off'); }
    for (const q of N.cfg.clients) { const a = N.air(q.id); if (DC.selected === q.id) ring(c, q.x, q.y, 0.32); const z = Math.max(0.36, 19 / view.s); N.icon(c, q.kind, q.x, q.y, z); c.save(); c.translate(q.x + z * 0.68, q.y - z * 0.25); c.scale(z / 0.36, z / 0.36); bars(c, 0, 0, a); c.restore(); if (!compact() || DC.selected === q.id || view.s > 45) tag(c, q.name, q.x, q.y + Math.max(0.4, 24 / view.s)); }
  }
  const ring = (c, x, y, r) => { c.strokeStyle = pal.violet; c.lineWidth = 0.05; c.beginPath(); c.arc(x, y, r, 0, 7); c.stroke(); };
  const tag = (c, s, x, y, note) => { const q = Math.max(0.17, 11.5 / view.s); c.font = `600 ${q}px "Familjen Grotesk", Arial, sans-serif`; const t = note ? `${s}, ${note}` : s, w = c.measureText(t).width + q; c.globalAlpha = 0.86; c.fillStyle = pal.panel; c.beginPath(); c.roundRect(x - w / 2, y - q * 0.75, w, q * 1.5, q * 0.5); c.fill(); c.globalAlpha = 1; DC.text(c, t, x, y + q * 0.06, q, { align: 'center', weight: 600, fill: note ? pal.feedB : pal.ink }); };
  const strength = (a) => (!a ? 0 : a.rssi > -55 ? 4 : a.rssi > -67 ? 3 : a.rssi > -75 ? 2 : 1); N.strength = strength;
  const bars = (c, x, y, a) => { const n = strength(a); for (let i = 0; i < 4; i++) { c.fillStyle = i < n ? pal.ink : pal.steel; c.globalAlpha = i < n ? 1 : 0.6; c.fillRect(x + i * 0.065, y - 0.05 - i * 0.045, 0.045, 0.05 + i * 0.045); } c.globalAlpha = 1; if (!n) { c.strokeStyle = pal.feedB; c.lineWidth = 0.035; c.beginPath(); c.moveTo(x, y - 0.19); c.lineTo(x + 0.24, y); c.stroke(); } };
  function drawBeam(c, q, ap) { // the straight line to the access point, with what each wall takes away
    c.strokeStyle = pal.violet; c.lineWidth = 0.045; c.beginPath(); c.moveTo(ap.x, ap.y); c.lineTo(q.x, q.y); c.stroke(); let n = 0;
    for (const w of WIFI.through(ap, q.x, q.y, DC.radioWalls())) { const [x0, y0, x1, y1, k] = w, rx = q.x - ap.x, ry = q.y - ap.y, t = x0 === x1 ? (x0 - ap.x) / rx : (y0 - ap.y) / ry, x = ap.x + rx * t, y = ap.y + ry * t; const s = `−${WIFI.WALL[k][ap.band]} dB`, z = Math.max(0.17, 12 / view.s); c.font = `700 ${z}px "Familjen Grotesk", Arial, sans-serif`; const wd = c.measureText(s).width + z * 0.8, up = (n++ % 2 ? 1 : -1) * z * 0.3; c.fillStyle = pal.violet; c.beginPath(); c.roundRect(x - wd / 2, y + up - z * 0.75, wd, z * 1.5, z * 0.5); c.fill(); DC.text(c, s, x, y + up + z * 0.06, z, { align: 'center', weight: 700, fill: '#fff' }); }
  }

  /* ================= the scene ================= */
  const nodeAt = (p, m = 0) => [...map.nodes.values()].find((q) => p.x > q.x - m && p.x < q.x + q.w + m && p.y > q.y - m && p.y < q.y + q.h + m);
  const thingAt = (p) => { const r = Math.max(0.3, p.reach * 0.9); let best = null, bd = r; for (const q of [...N.cfg.clients.map((x) => ({ id: x.id, x: x.x, y: x.y })), ...N.aps().map((d) => ({ id: d.id, ...d.floor }))]) { const d = Math.hypot(p.x - q.x, p.y - q.y); if (d < bd) { bd = d; best = q; } } return best; };
  const dist = (p, pts) => { let b = 1e9; for (let i = 1; i < pts.length; i++) { const [ax, ay] = pts[i - 1], [bx, by] = pts[i], dx = bx - ax, dy = by - ay, t = Math.max(0, Math.min(1, ((p.x - ax) * dx + (p.y - ay) * dy) / (dx * dx + dy * dy || 1))); b = Math.min(b, Math.hypot(p.x - ax - dx * t, p.y - ay - dy * t)); } return b; };
  const canTest = (id) => { const x = N.now().node.get(id); return x && (x.kind === 'host' || x.kind === 'client'); };
  Object.assign(S, {
    show(mode) { if (S.mode === mode) return; S.mode = mode; S.zoom = mode === 'map' ? { min: 0.6, max: 7 } : { min: 0.7, max: 7 }; if (view.name === 'network') { DC.fit(null, true); DC.emit('net-mode', mode); } },
    enter(o) { if (o.mode) S.mode = o.mode; sync(); DC.emit('net-mode', S.mode); }, leave() { S.line = null; probe = null; S.endRide(true); },
    home() { if (S.mode === 'radio') return { x: -0.5, y: -0.5, w: PLAN.w + 1, h: PLAN.h + 1 }; sync(); const b = map.box, w = Math.max(b.w, view.phone ? 370 : 980); if (view.phone) return { x: b.x - (w - b.w) / 2, y: b.y, w, h: b.h < w * 1.9 ? Math.max(b.h + 24, 420) : w * 1.5 }; if (DC.sideways()) { const q = map.nodes.get('internet'), cx = q ? q.x + BW / 2 : b.x + b.w / 2; return { x: cx - 220, y: b.y, w: 440, h: 215 }; } const h = Math.max(b.h, 560); return { x: b.x - (w - b.w) / 2, y: b.y - (h - b.h) / 2, w, h }; },
    limits() { return S.mode === 'radio' ? { x: 0, y: 0, w: PLAN.w, h: PLAN.h } : map.box; },
    draw(c) { if (S.mode === 'radio') drawPlan(c); else drawMap(c); },
    frame(dt) { sync(); stepProbe(dt); stepRide(dt); life(dt * N.pace); for (const q of map.nodes.values()) { q.sx.step(dt); q.sy.step(dt); } },
    rect(id) { if (S.mode === 'radio') { const p = N.place(id); return p && { x: p.x - 0.4, y: p.y - 0.4, w: 0.8, h: 0.8 }; } const q = map.nodes.get(id); if (q) return q; const e = map.edges.get(id); if (!e || !e.pts.length) return null; const xs = e.pts.map((p) => p[0]), ys = e.pts.map((p) => p[1]); return { x: Math.min(...xs) - 10, y: Math.min(...ys) - 10, w: Math.max(...xs) - Math.min(...xs) + 20, h: Math.max(...ys) - Math.min(...ys) + 20 }; },
    tap(p) {
      if (S.mode === 'radio') { const t = thingAt(p); if (t) { DC.select(t.id); return; } const r = DC.state.racks.find((q) => p.x > q.x && p.x < q.x + DC.RACK.w && p.y > q.y && p.y < q.y + DC.RACK.d); DC.select(r ? r.id : null); return; }
      if (ride) return S.endRide(); const hit = !nodeAt(p) && packetAt(p); if (hit) return S.follow(hit); const q = nodeAt(p, 4); if (q) { if (probe && probe.from !== q.id) probe = null; DC.select(q.id); return; } let best = null, bd = Math.max(8, p.reach); for (const e of map.edges.values()) if (DC.cable(e.id)) { const d = dist(p, e.pts); if (d < bd) { bd = d; best = e.id; } } probe = null; DC.select(best);
    },
    dbl(p) { const q = S.mode === 'map' && nodeAt(p); if (!q || !DC.device(q.id) || !DC.device(q.id).rack) return false; DC.focus(q.id); return true; },
    hover(p) { return S.mode === 'radio' ? (thingAt(p) ? 'move' : 'grab') : nodeAt(p) || packetAt(p) ? 'pointer' : 'grab'; },
    grab(p) {
      if (S.mode === 'radio') { const t = thingAt(p); if (!t) return null; const off = { x: p.x - t.x, y: p.y - t.y }; return { start() { DC.mark(); DC.select(t.id); }, move(q) { N.move(t.id, q.x - off.x, q.y - off.y); }, up() { DC.changed('network'); } }; }
      const q = !ride && nodeAt(p); if (!q || !canTest(q.id) || (p.touch && DC.selected !== q.id)) return null; // drag from one machine to another to test the way between them
      return { start() { DC.select(q.id); S.line = { from: q.id, x: p.x, y: p.y }; }, move(m) { const t = nodeAt(m, 6); S.line = { from: q.id, x: m.x, y: m.y, to: t && t.id !== q.id && (t.id === 'internet' || canTest(t.id) || t.id === (N.now().router || {}).id) ? t.id : null }; }, up(m, stop) { const l = S.line; S.line = null; if (!stop && l.to) N.askTest(l.from, N.now().router && l.to === N.now().router.id ? 'router' : l.to); } };
    },
  });
  function sync() { const n = N.now(), k = view.phone + ' ' + [...n.node.values()].map((x) => x.id + x.name).join() + '|' + DC.state.cables.map((c) => c.id).join() + '|' + N.cfg.clients.map((c) => (N.air(c.id) || {}).ap).join() + (n.router || {}).id; if (k === mapKey) return; const fresh = !mapKey; mapKey = k; layout(); if (!fresh && view.name === 'network' && S.mode === 'map' && view.framed && !view.framed.box) DC.fit(); }
  DC.addScene('network', S);

  /* access points and people also show in the Room */
  DC.addLayer('room', (c) => { const R = DC.ROOM, inside = (p) => p.x > -0.1 && p.y > -0.1 && p.x < R.w + 0.1 && p.y < R.h + 0.1; for (const d of N.aps()) if (inside(d.floor)) { if (DC.selected === d.id) ring(c, d.floor.x, d.floor.y, 0.26); puck(c, d.floor.x, d.floor.y, 0.17, DC.running(d)); } for (const q of N.cfg.clients) if (inside(q)) N.icon(c, q.kind, q.x, q.y, 0.3); });
  const room = DC.scenes.room, tap = room.tap; room.tap = (p) => { const d = !room.placing && N.aps().find((q) => Math.hypot(q.floor.x - p.x, q.floor.y - p.y) < Math.max(0.2, p.reach * 0.6)); if (d) DC.select(d.id); else tap(p); };
  const focus = DC.focus; DC.focus = (id) => { const d = DC.device(id); if ((d && d.floor) || N.cfg.clients.some((q) => q.id === id)) { S.show('radio'); DC.go('network', { mode: 'radio' }); DC.fit(); DC.select(id); return; } focus(id); };
})();

/* One rack up close, front or rear, in millimetres. Gear falls, stacks and slides into the rails; cables hang. */
(function () {
  'use strict';
  const DC = window.DC, U = DC.U, W = DC.W, P = DC.paint, pal = DC.pal, view = DC.view;
  const SIDE = 138, FLOORX = 700, STRIP = { A: -114, B: W + 68, y: 60 };
  let rackId = null, face = 'rear', flip = new DC.Spring(1, 120, 17), pile = null, ropes = {}, falling = [], slide = {}, drag = null, armed = null, tug = null;
  const rack = () => DC.rack(rackId) || DC.state.racks[0], H = () => rack().units * U, floor = () => H() + 78, deck = () => floor() - 92; // loose gear rests on a trolley
  const scene = {
    label: 'Rack',
    enter(o) { if (o.rack && o.rack !== rackId) { rackId = o.rack; reset(); } if (!rackId || !DC.rack(rackId)) { rackId = (DC.state.racks[0] || {}).id; reset(); } if (o.face) scene.turn(o.face, true); },
    leave() { armed = null; },
    home() { return view.phone ? { x: -SIDE - 14, y: -72, w: W + SIDE * 2 + 28, h: H() + 170 } : { x: -SIDE - 40, y: -80, w: W + SIDE * 2 + (DC.loose().length ? 720 : 80), h: H() + 190 }; },
    limits() { return { x: -SIDE, y: -40, w: FLOORX + 560, h: H() + 120 }; },
    zoom: { min: 0.7, max: 16 },
  };
  Object.defineProperties(scene, { rack: { get: () => rackId }, face: { get: () => face }, armed: { get: () => armed } });
  scene.turn = (to, quick) => { to = to || (face === 'rear' ? 'front' : 'rear'); if (to === face) return; face = to; armed = null; flip.x = quick ? 1 : -1; flip.to = 1; flip.v = 0; DC.emit('turn', face); };
  scene.arm = (ref) => { armed = ref; DC.emit('select', DC.selected); };

  /* ---------- the pile of gear beside the rack ---------- */
  function reset() { tug = null; ropes = {}; falling = []; pile = null; armed = null; }
  let count = 0; function syncPile() {
    if (count !== DC.loose().length && !view.held) { count = DC.loose().length; if (view.framed && !view.framed.box) DC.fit(); } // make room for gear on the floor, or take it back
    if (!pile || pile.floor !== deck()) { pile = new DC.Pile(deck(), FLOORX - 40, FLOORX + 560); }
    const loose = DC.loose(), ids = new Set(loose.map((d) => d.id));
    for (const b of [...pile.boxes]) if (!ids.has(b.id)) pile.remove(b.id);
    for (const d of loose) if (!pile.get(d.id)) { const h = DC.kind(d).u * U; const top = Math.min(deck(), ...pile.boxes.filter((b) => b.x < FLOORX + W && b.x + b.w > FLOORX).map((b) => b.y)); const at = d.at || { x: FLOORX + DC.hash(+d.id.slice(1)) * 60, y: Math.min(top - h - 260, deck() - 500) }; pile.add(d.id, at.x, Math.min(at.y, deck() - h), W, h); }
  }
  DC.on('restore', reset);
  DC.on('unplugged', (c) => { const r = ropes[c.id]; if (r) { if (!drag) { r.sleep = 0; r.b = null; falling.push({ rope: r, colour: colourOf(c), d: DC.CABLE[c.type].d, life: 1.1 }); } delete ropes[c.id]; } });

  /* ---------- places ---------- */
  const originOf = (d) => (d.kind === 'strip' ? { x: STRIP[d.side], y: STRIP.y } : d.rack ? { x: 0, y: d.slot * U } : (() => { const b = pile && pile.get(d.id); return b ? { x: b.x, y: b.y } : { x: 0, y: 0 }; })());
  const portAt = (ref) => { const d = DC.owner(ref), p = DC.port(ref); if (!d || d.rack !== rackId) return null; const o = originOf(d), s = DC.PORT[p.type]; return { x: o.x + p.x + s.w / 2, y: o.y + p.y + s.h / 2 }; };
  const EXIT = { x: W + 32, y: -58 }; // where cables leave for another rack or the floor
  scene.portAt = portAt;
  const here = () => DC.state.devices.filter((d) => d.rack === rackId);
  const colourOf = (c) => { try { return DC.wireColour(c); } catch { return pal.copper; } };
  const free = (ref) => !DC.cableAt(ref);
  const nearestPort = (p, reach, ok) => { let best = null, bd = reach; for (const d of here()) for (const q of DC.kind(d).ports) { const ref = `${d.id}:${q.id}`; if (ok && !ok(ref, q)) continue; const at = portAt(ref), s = DC.PORT[q.type], dd = Math.max(0, Math.abs(p.x - at.x) - s.w / 2, Math.abs(p.y - at.y) - s.h / 2) + Math.hypot(p.x - at.x, p.y - at.y) * 0.05; if (dd < bd) { bd = dd; best = ref; } } return best; };
  const fitsWith = (from) => (ref, q) => ref !== from && ref.split(':')[0] !== from.split(':')[0] && free(ref) && !!DC.cableFor(DC.port(from).type, q.type);
  const deviceAt = (p) => { const m = 4; for (const b of pile ? pile.boxes : []) if (p.x > b.x - m && p.x < b.x + b.w + m && p.y > b.y - m && p.y < b.y + b.h + m) return DC.device(b.id); return here().find((d) => { const o = originOf(d), k = DC.kind(d); if (k.vertical && face === 'front') return false; return p.x > o.x && p.x < o.x + (k.w || W) && p.y > o.y && p.y < o.y + (k.h || k.u * U); }); };
  scene.rect = (id) => { if (id && id.includes(':')) { const a = portAt(id); return a && { x: a.x - 10, y: a.y - 10, w: 20, h: 20 }; } const d = DC.device(id); if (!d) return id === rackId ? { x: -SIDE, y: -60, w: W + SIDE * 2, h: H() + 120 } : null; const o = originOf(d), k = DC.kind(d); return { x: o.x, y: o.y, w: k.w || W, h: k.h || k.u * U }; };

  /* ---------- cables ---------- */
  function tidyPath(c, cable, a, b) { // out along the machine's lower edge, down the side channel, and in again
    const n = DC.hash(+cable.id.slice(1)), right = a.x + b.x > W ? 1 : cable.type === 'power' ? 0 : 1, cx = right ? W + 14 + n * 38 : -14 - n * 38, drop = (p) => (p.x < -50 || p.x > W + 50 ? p.y : (Math.floor(p.y / U) + 1) * U - 3 + n * 2), ya = drop(a), yb = drop(b), r = 9;
    c.beginPath(); c.moveTo(a.x, a.y); if (ya !== a.y) c.arcTo(a.x, ya, cx, ya, Math.min(r, Math.abs(ya - a.y))); c.arcTo(cx, ya, cx, yb, Math.min(r, Math.abs(yb - ya) / 2)); c.arcTo(cx, yb, b.x, yb, Math.min(r, Math.abs(yb - ya) / 2)); if (yb !== b.y) c.arcTo(b.x, yb, b.x, b.y, Math.min(r, Math.abs(yb - b.y))); c.lineTo(b.x, b.y);
  }
  const jacket = (c, d, colour, trace, light) => { trace(c); c.lineCap = c.lineJoin = 'round'; c.strokeStyle = 'rgba(18,22,32,.3)'; c.lineWidth = d + 1.8; c.stroke(); P.cable(c, trace, d, colour, { light }); };
  const visible = () => DC.state.cables.filter((k) => DC.owner(k.a) && DC.owner(k.b) && (portAt(k.a) || portAt(k.b)));
  const dimmed = () => { const d = DC.selected && DC.device(DC.selected); return d && d.rack === rackId && d.kind !== 'strip' ? d.id + ':' : null; };
  const faded = (k, dim) => dim && !k.a.startsWith(dim) && !k.b.startsWith(dim);
  function drawPlugs(c) { const dim = dimmed(); for (const k of visible()) for (const ref of [k.a, k.b]) { const at = portAt(ref); if (!at) continue; const p = DC.port(ref), s = DC.PORT[p.type]; c.save(); if (faded(k, dim)) c.globalAlpha = 0.28; c.translate(at.x - s.w / 2, at.y - s.h / 2); DC.art.plug(c, p, colourOf(k)); c.restore(); } }
  function drawCables(c) {
    const list = visible(), sel = DC.selected, dim = dimmed();
    for (const k of list) {
      const a = portAt(k.a) || EXIT, b = portAt(k.b) || EXIT, colour = colourOf(k), d = DC.CABLE[k.type].d; c.save(); if (faded(k, dim)) c.globalAlpha = 0.28;
      if (sel === k.id) { path(c, k, a, b); c.strokeStyle = pal.ink; c.lineWidth = d + 6; c.lineCap = 'round'; c.stroke(); } jacket(c, d, colour, (q) => path(q, k, a, b), P.lightAt((a.x + b.x) / 2, (a.y + b.y) / 2)); c.restore();
    }
    for (const f of falling) { c.save(); c.globalAlpha = Math.min(1, f.life * 2); jacket(c, f.d, f.colour, (q) => f.rope.path(q), P.lightAt(f.rope.p[0].x, f.rope.p[0].y)); c.restore(); }
    if (drag && drag.rope) { const colour = drag.to ? DC.wireColour({ type: DC.cableFor(DC.port(drag.from).type, DC.port(drag.to).type), a: drag.from, b: drag.to }) : pal.violet; jacket(c, drag.d, colour, (q) => drag.rope.path(q), P.lightAt(drag.rope.p[0].x, drag.rope.p[0].y)); }
  }
  function path(c, k, a, b) { if (k.tidy) tidyPath(c, k, a, b); else { if (!ropes[k.id]) ropes[k.id] = new DC.Rope(a.x, a.y, b.x, b.y, 1.08, k.type === 'power' ? 60 : 44); ropes[k.id].path(c); } }

  /* ---------- drawing ---------- */
  const look = (name, of) => (DC.look && DC.look[name] && DC.look[name](of)) || null;
  function drawFrame(c) {
    const h = H(), x0 = -SIDE, w = W + SIDE * 2, r = rack(), { shade, bright } = DC.art.kit, tint = look('rack', r) || pal.frame, pale = bright(tint) > 0.5, inner = shade(tint, pale ? -0.12 : 0.07), n = r.units;
    P.shadow(c, x0 + 6, h + 40, w - 12, 34, { height: 18 }); for (const x of [x0 + 40, x0 + w - 78]) { c.fillStyle = '#20242d'; c.beginPath(); c.arc(x + 19, h + 65, 13, 0, 7); c.fill(); c.fillStyle = '#8a919f'; c.beginPath(); c.arc(x + 19, h + 65, 4.5, 0, 7); c.fill(); } // castors
    P.shadow(c, x0, -56, w, h + 112, { height: 20 }); P.rect(c, 'enamel', x0, -56, w, h + 112, { radius: 12, tint, raise: 2 }); P.rect(c, 'hole', x0 + 16, -14, w - 32, h + 28, { radius: 5, tint: pal.deep, raise: -2 });
    c.fillStyle = 'rgba(210,220,245,.045)'; for (let i = 0; i < n; i += 2) c.fillRect(0, i * U, W, U); // every other unit a shade lighter, so slots can be counted
    for (const x of [-22, W + 2]) { P.rect(c, 'steel', x, -10, 20, h + 20, { radius: 2, tint: '#6d7483', raise: 0.7 }); if (view.s > 0.55) { c.fillStyle = pal.hole; c.beginPath(); for (let i = 0; i < n * 3; i++) c.roundRect(x + 6.5, i * (U / 3) + 4, 7, 6.6, 1); c.fill(); } }
    if (face === 'front') for (const x of [x0 + 16, W + 24]) P.rect(c, 'enamel', x, -14, SIDE - 40, h + 28, { radius: 3, tint: inner, raise: 0.8 });
    DC.text(c, r.name, x0 + 24, -34, 22, { fill: pale ? '#232733' : '#f4f5f8', weight: 600 }); DC.text(c, face, x0 + w - 24, -34, 17, { align: 'right', fill: pale ? '#4d5564' : '#b9c0ce' });
    if (view.s > 0.5) for (let i = 0; i < n; i += view.s > 1 ? 1 : 2) DC.text(c, String(n - i), -29, i * U + U / 2, 9, { align: 'right', fill: face === 'front' && pale ? '#4d5564' : 'rgba(225,230,242,.6)' });
  }
  const still = (d) => !slide[d.id] && !(drag && drag.box && drag.id === d.id), shown = () => here().filter((d) => !(DC.kind(d).vertical && face === 'front'));
  function drawBody(c, r) { // the rack, everything resting in it and the plugs, under the room light
    drawFrame(c); for (const d of shown()) if (still(d)) { const o = originOf(d); c.save(); c.translate(o.x, o.y); DC.drawMachine(c, d, face, view, 'body'); c.restore(); }
    if (face === 'rear') drawPlugs(c);
    const h = H(), x = -SIDE, w = W + SIDE * 2; c.beginPath(); c.roundRect(x, -56, w, h + 112, 12); c.clip(); P.light(c, r);
  }
  const bodyKey = () => JSON.stringify([rackId, rack().name, rack().units, look('rack', rack()), here().map((d) => (DC.look && DC.look.key ? DC.look.key(d) : 0)), face, dimmed(), shown().filter(still).map((d) => [d.id, d.slot]), face === 'rear' ? visible().map((k) => [k.id, k.a, k.b, colourOf(k)]) : 0, DC.light('rack')]);
  scene.backdrop = (c) => {
    const f = floor(), paint = look('room') || {}, wall = paint.wall || pal.ground, ground = paint.floor || pal.floor, { shade } = DC.art.kit;
    DC.still(c, 'wall', JSON.stringify([f, wall, ground, DC.light('rack')]), { x: -9000, y: -9000, w: 20000, h: 20000 }, (q, r) => {
      P.rect(q, 'wall', -9000, -9000, 20000, 9000 + f, { tint: wall }); P.rect(q, 'floor', -9000, f, 20000, 6000, { tint: ground }); q.fillStyle = shade(wall, DC.night() ? 0.1 : -0.16); q.fillRect(-9000, f - 46, 20000, 46); q.fillStyle = shade(wall, -0.3); q.fillRect(-9000, f - 3, 20000, 3); // skirting board
      q.strokeStyle = DC.night() ? 'rgba(200,212,240,.09)' : 'rgba(70,82,110,.14)'; q.lineWidth = 2.5; q.beginPath(); for (let x = Math.floor((r.x - 200) / 600) * 600; x < r.x + r.w + 600; x += 600) { const mid = W / 2; q.moveTo(x + 58, f); q.lineTo(mid + (x + 58 - mid) * 1.55, f + 330); } for (const y of [150, 330]) { q.moveTo(-9000, f + y); q.lineTo(11000, f + y); } q.stroke(); P.light(q, r); // raised floor tiles
    });
    drawAround(c);
  };

  /* ---------- what stands around the rack: the racks next to it, or else the air handler and the power board. All can be tapped ---------- */
  const STEP = W + SIDE * 2 + 64, seen = (x, w) => x + w > view.x && x < view.x + view.w / view.s;
  const beside = () => {
    const all = DC.state.racks, i = all.indexOf(rack()), busy = DC.loose().length || (drag && drag.box), out = []; if (i > 0) out.push({ rack: all[i - 1], x: -STEP, w: W + SIDE * 2 }); else out.push({ cooler: true, x: -1010, w: 700 });
    if (busy || !all[i + 1]) out.push({ board: true, x: busy ? 740 : 800, w: 420 }); else out.push({ rack: all[i + 1], x: STEP, w: W + SIDE * 2 }); return out.map((o) => (o.rack ? { ...o, x: o.x - SIDE } : o)).filter((o) => seen(o.x, o.w));
  };
  const as = (id, fn) => { const was = rackId; rackId = id; try { fn(); } finally { rackId = was; } };
  const veil = (c, x, y, w, h) => { c.globalAlpha = DC.night() ? 0.5 : 0.34; c.fillStyle = (look('room') || {}).wall || pal.ground; c.beginPath(); c.roundRect(x, y, w, h, 12); c.fill(); c.globalAlpha = 1; };
  function drawAround(c) {
    const f = floor();
    for (const o of beside()) {
      if (o.rack) {
        const h = o.rack.units * U, dy = f - h - 78, dx = o.x + SIDE; let key; as(o.rack.id, () => { key = bodyKey(); });
        DC.still(c, 'beside' + (o.x < 0 ? 0 : 1), key + f, { x: o.x - 30, y: dy - 90, w: o.w + 60, h: h + 190 }, (q) => as(o.rack.id, () => { q.translate(dx, dy); drawFrame(q); for (const d of shown()) { const p = originOf(d); q.save(); q.translate(p.x, p.y); DC.drawMachine(q, d, face, view, 'body'); q.restore(); } if (face === 'rear') { drawPlugs(q); for (const k of visible()) { const a = portAt(k.a) || EXIT, b = portAt(k.b) || EXIT; jacket(q, DC.CABLE[k.type].d, colourOf(k), (g) => tidyPath(g, k, a, b)); } } veil(q, -SIDE, -56, o.w, h + 112); }));
        as(o.rack.id, () => { c.save(); c.globalAlpha = 0.75; c.translate(dx, dy); for (const d of shown()) { const p = originOf(d); c.save(); c.translate(p.x, p.y); DC.drawMachine(c, d, face, view, 'lights'); c.restore(); } c.restore(); });
      } else if (o.cooler) drawCooler(c, o.x, f, o.w); else drawBoard(c, o.x, o.w);
    }
  }
  const cooler = () => { const g = DC.plant; const c = g && g.coolers && g.coolers[0]; return c ? { id: c.id, ...(g.st.coolers[c.id] || {}) } : null; };
  function drawCooler(c, x, f, w) {
    const k = cooler(); if (!k) return; const h = 1040, y = f - h, bad = k.off || k.fan || k.comp, { vents, lamp } = DC.art.kit; P.shadow(c, x, y, w, h, { height: 18 }); P.rect(c, 'enamel', x, y, w, h, { radius: 14, tint: pal.face, raise: 2 });
    vents(c, x + 50, y + 50, w - 100, 190, 26); P.rect(c, 'glass', x + w - 316, y + 290, 190, 74, { radius: 8, tint: '#171a21', raise: -1 }); const t = DC.roomTemp ? DC.roomTemp() : null; DC.text(c, t == null ? '' : `${Math.round(t)}°C`, x + w - 221, y + 330, 42, { align: 'center', weight: 600, fill: bad ? '#ffb27a' : '#a9efd0' });
    lamp(c, x + w - 66, y + 327, 9, bad ? pal.warn : k.run ? pal.live : pal.off); c.fillStyle = 'rgba(60,70,95,.22)'; c.fillRect(x + 24, y + 420, w - 48, 3); c.fillRect(x + w / 2 - 1.5, y + 420, 3, h - 460); DC.text(c, 'Air handler 1', x + w - 50, y + 470, 30, { align: 'right', weight: 600, fill: DC.night() ? '#232733' : pal.soft }); P.rect(c, 'plastic', x + w / 2 - 40, y + 640, 14, 120, { radius: 7, tint: '#6d7483' }); P.rect(c, 'plastic', x + w / 2 + 26, y + 640, 14, 120, { radius: 7, tint: '#6d7483' }); veil(c, x, y, w, h);
  }
  function drawBoard(c, x, w) {
    const y = 60, h = 236, loads = DC.loads(); P.shadow(c, x, y, w, h, { height: 10 }); P.rect(c, 'enamel', x, y, w, h, { radius: 10, tint: pal.face, raise: 1.4 });
    ['A', 'B'].forEach((s, i) => { const X = x + 22 + i * 193, up = DC.state.feeds[s].up, sum = DC.state.devices.filter((d) => d.kind === 'strip' && d.side === s).reduce((n, d) => n + (loads[d.id] || 0), 0); P.rect(c, 'plastic', X, y + 22, 183, h - 44, { radius: 8, tint: DC.night() ? '#a4aab8' : '#f7f8fa', raise: 0.8 }); c.fillStyle = up ? pal['feed' + s] : pal.off; c.beginPath(); c.roundRect(X, y + 22, 183, 12, [8, 8, 0, 0]); c.fill(); DC.text(c, `Feed ${s}`, X + 18, y + 66, 25, { weight: 600, fill: '#232733' }); P.rect(c, 'glass', X + 18, y + 92, 147, 58, { radius: 7, tint: '#171a21', raise: -0.8 }); DC.text(c, up ? DC.watts(sum) : 'off', X + 91, y + 123, 29, { align: 'center', weight: 600, fill: up ? '#a9efd0' : '#ffb27a' }); P.rect(c, 'plastic', X + 68, up ? y + 172 : y + 206, 46, 34, { radius: 7, tint: up ? '#4a505d' : pal.warn, raise: 1 }); });
  }
  const aroundAt = (p) => beside().find((o) => p.x > o.x && p.x < o.x + o.w && (o.board ? p.y > 60 && p.y < 296 : p.y < floor() && p.y > floor() - (o.cooler ? 1040 : o.rack.units * U + 134)));
  function goAround(o) {
    if (o.board) return DC.go('power'); if (o.cooler) { const k = cooler(); DC.go('room', { stay: true }); DC.fit(); return DC.select(k && k.id); }
    const s = o.x < 0 ? -1 : 1; DC.select(null); DC.go('rack', { rack: o.rack.id, stay: true }); view.x -= s * STEP; DC.fit(); // walk along to it
  }
  function drawDevice(c, d) { // the live half: lights, and the whole machine while it slides
    const o = originOf(d), k = DC.kind(d), s = slide[d.id]; c.save(); c.translate(o.x, o.y);
    if (s) { const z = 1 + s.x * 0.05; c.translate(W / 2, (k.u * U) / 2); c.scale(z, z); c.translate(-W / 2, -(k.u * U) / 2 - s.x * 10); P.shadow(c, 0, 0, W, k.u * U, { height: s.x * 26 }); }
    if (s) { DC.drawMachine(c, d, face, view, 'body'); P.lit(c, 0, 0.5, k.w || W, (k.h || k.u * U) - 1, o.x, o.y); } DC.drawMachine(c, d, face, view, 'lights'); if (k.vertical) P.lit(c, 0, 0, k.w, 90, o.x, o.y); c.restore();
    if (d.id === DC.selected) { c.strokeStyle = pal.violet; c.lineWidth = 3 / view.s; c.beginPath(); c.roundRect(o.x - 3 / view.s, o.y - 3 / view.s, (k.w || W) + 6 / view.s, (k.h || k.u * U) + 6 / view.s, 5 / view.s); c.stroke(); }
  }
  scene.draw = (c) => {
    c.save(); const turn = Math.max(0.03, Math.abs(flip.x)); if (turn < 0.999) { c.translate(W / 2, 0); c.scale(turn, 1); c.translate(-W / 2, 0); }
    DC.still(c, 'rack', bodyKey(), { x: -SIDE - 40, y: -96, w: W + SIDE * 2 + 80, h: H() + 260 }, drawBody); for (const d of shown()) if (!(drag && drag.box && drag.id === d.id)) drawDevice(c, d);
    if (face === 'rear') { drawCables(c); drawTug(c); drawHints(c); } c.restore();
    if (drag && drag.box && drag.slot >= 0) { const u = DC.kind(DC.device(drag.id)).u; c.fillStyle = pal.violet; c.globalAlpha = 0.22; c.beginPath(); c.roundRect(0, drag.slot * U, W, u * U, 3); c.fill(); c.globalAlpha = 1; c.strokeStyle = pal.violet; c.lineWidth = 2.5 / view.s; c.stroke(); }
    if (pile && pile.boxes.length) drawTrolley(c); for (const b of pile ? pile.boxes : []) { const d = DC.device(b.id); if (!d) continue; c.save(); c.translate(b.x, b.y); P.shadow(c, 0, 0, b.w, b.h, { height: b.held ? 24 : 5 }); DC.drawMachine(c, d, 'front', view, 'body'); P.lit(c, 0, 0.5, b.w, b.h - 1, b.x, b.y); DC.drawMachine(c, d, 'front', view, 'lights'); c.restore(); if (b.id === DC.selected) { c.strokeStyle = pal.violet; c.lineWidth = 3 / view.s; c.beginPath(); c.roundRect(b.x - 2, b.y - 2, b.w + 4, b.h + 4, 4); c.stroke(); } }
  };
  function drawTrolley(c) { const x = FLOORX - 46, w = 612, y = deck(), f = floor(); P.shadow(c, x + 20, f - 14, w - 40, 12, { height: 14 }); for (const q of [x + 52, x + w - 52]) { c.fillStyle = '#20242d'; c.beginPath(); c.arc(q, f - 27, 27, 0, 7); c.fill(); c.fillStyle = '#8a919f'; c.beginPath(); c.arc(q, f - 27, 10, 0, 7); c.fill(); } P.rect(c, 'enamel', x + 24, y + 12, w - 48, 26, { radius: 4, tint: '#2f62b5', raise: 1 }); P.rect(c, 'rubber', x, y, w, 15, { radius: 5, tint: '#4a505d', raise: 1 }); c.strokeStyle = '#2f62b5'; c.lineWidth = 13; c.lineCap = c.lineJoin = 'round'; c.beginPath(); c.moveTo(x + w - 14, y - 4); c.lineTo(x + w + 26, y - 330); c.lineTo(x + w + 2, y - 352); c.stroke(); }
  function drawHints(c) { // ports the cable in your hand, or the port you tapped, would fit
    const from = drag && drag.rope ? drag.from : armed; if (!from || !DC.owner(from)) return; const ok = fitsWith(from), r = 3 / view.s, pulse = DC.settings.calm ? 1 : 0.7 + 0.3 * Math.sin(view.time * 5);
    c.strokeStyle = pal.violet; c.lineWidth = Math.max(1.4, 2 / view.s);
    for (const d of here()) for (const p of DC.kind(d).ports) { const ref = `${d.id}:${p.id}`; if (ref !== from && !ok(ref, p)) continue; const at = portAt(ref), s = DC.PORT[p.type]; c.globalAlpha = ref === from || (drag && drag.to === ref) ? 1 : 0.65 * pulse; c.beginPath(); c.roundRect(at.x - s.w / 2 - r, at.y - s.h / 2 - r, s.w + r * 2, s.h + r * 2, r); c.stroke(); if (ref === from || (drag && drag.to === ref)) { c.globalAlpha = 0.3; c.fillStyle = pal.violet; c.fill(); } } c.globalAlpha = 1;
    const name = drag && drag.to ? DC.portName(drag.to) : null; if (name) { const at = portAt(drag.to), q = 13 / view.s; c.font = `600 ${q}px "Familjen Grotesk", Arial, sans-serif`; const w = c.measureText(name).width + q * 1.4, x = Math.max(view.x + q, Math.min(view.x + view.w / view.s - w - q, at.x - w / 2)), y = at.y - q * 5; c.fillStyle = pal.ink; c.beginPath(); c.roundRect(x, y, w, q * 2, q * 0.5); c.fill(); DC.text(c, name, x + q * 0.7, y + q * 1.05, q, { fill: pal.floor, weight: 600 }); }
  }

  /* ---------- time ---------- */
  scene.frame = (dt) => {
    if (!DC.rack(rackId)) { rackId = (DC.state.racks[0] || {}).id; if (!rackId) return; reset(); } syncPile(); flip.step(dt); pile.step(dt);
    for (const id in slide) if (!slide[id].step(dt)) delete slide[id];
    const alive = new Set(); for (const k of visible()) { alive.add(k.id); if (k.tidy) { delete ropes[k.id]; continue; } const r = ropes[k.id], a = portAt(k.a) || EXIT, b = portAt(k.b) || EXIT; if (r) { r.ends(a.x, a.y, b.x, b.y); r.step(dt); } } for (const id in ropes) if (!alive.has(id)) delete ropes[id];
    if (tug) tug.t += dt; if (drag && drag.rope) drag.rope.step(dt); for (const f of falling) { f.rope.step(dt, true); f.life -= dt; } falling = falling.filter((f) => f.life > 0);
  };

  /* ---------- hands ---------- */
  function cableInHand(from, p, moved) { const a = portAt(from) || EXIT, type = DC.port(from).type; const d = type === 'c13' || type === 'c14' ? 8 : type === 'rj45' ? 5.6 : 3.2; drag = { from, to: null, d, rope: new DC.Rope(a.x, a.y, p.x, p.y, 1.05, 40), moved };
    return drag; }
  scene.grab = (p) => {
    if (face === 'rear' && (!p.touch || view.s > 0.62)) {
      const ref = nearestPort(p, p.touch ? 13 / view.s : 5 / view.s), k = !ref && cableUnder(p);
      if (ref) return takeOut(ref); if (k) return tugCable(k, p);
    }
    return grabGear(p);
  };
  function takeOut(ref) { // the plug in this port, or a new cable from it
    const c = DC.cableAt(ref); let from = ref;
    return {
      start(q) { armed = null; if (c) { from = DC.other(c, ref); const old = ropes[c.id]; drag = { hold: 1 }; DC.act.unplug(c.id); cableInHand(from, q); if (old && !c.tidy) { old.sleep = 0; if (c.a === ref) { old.p.reverse(); } old.a = null; drag.rope = old; } } else cableInHand(from, q); },
      move(q) { const at = portAt(from) || EXIT; drag.to = nearestPort(q, (q.touch ? 26 : 16) / view.s, fitsWith(from)); const t = drag.to ? portAt(drag.to) : q; drag.rope.relength(Math.max(drag.rope.length(), Math.hypot(t.x - at.x, t.y - at.y) * 1.06 + 20)); drag.rope.ends(at.x, at.y, t.x, t.y); },
      up(q, stop) { const { to, rope, d } = drag; drag = null; if (to && !stop) { const r = DC.act.connect(from, to); if (r.ok) { ropes[r.cable.id] = rope; const a = portAt(from) || EXIT, b = portAt(to); rope.relength(Math.max(Math.hypot(a.x - b.x, a.y - b.y) * 1.08 + 44, Math.min(rope.length(), Math.hypot(a.x - b.x, a.y - b.y) * 1.15 + 80))); DC.emit('plug', to); return; } DC.say(r.why); } rope.b = null; rope.sleep = 0; falling.push({ rope, colour: pal.violet, d, life: 0.9 }); },
    };
  }
  function grabGear(p) {
    const d = deviceAt(p); if (!d || DC.kind(d).fixed) return null;
    if (d.rack && ((p.touch && DC.selected !== d.id) || DC.cablesOf(d.id).length)) return null;
    const o = originOf(d), k = DC.kind(d), off = { x: p.x - o.x, y: p.y - o.y }; let vx = 0, vy = 0, last = p, box;
    const slotFor = () => { if (box.x > W * 0.55 || box.x < -W * 0.55) return -1; const want = Math.round(box.y / U); for (let i = 0; i < 4; i++) for (const s of [want + i, want - i]) if (DC.fits(rackId, s, k.u, d.id)) return s; return -1; };
    return {
      start() { box = pile.get(d.id) || pile.add(d.id, o.x, o.y, W, k.u * U); box.held = true; drag = { id: d.id, box, slot: -1 }; DC.select(d.id); },
      move(q) { box.x = q.x - off.x; box.y = Math.min(q.y - off.y, deck() - box.h); vx = vx * 0.6 + (q.x - last.x) * 24; vy = vy * 0.6 + (q.y - last.y) * 24; last = q; drag.slot = slotFor(); },
      up(q, stop) {
        const slot = drag.slot; drag = null; box.held = false; box.vx = Math.max(-2600, Math.min(2600, vx)); box.vy = Math.max(-2600, Math.min(2600, vy));
        if (slot >= 0 && !stop) { const r = DC.act.mount(d.id, rackId, slot); if (r.ok) { pile.remove(d.id); slideIn(d.id); return; } DC.say(r.why); }
        if (d.rack && !stop) { const r = DC.act.unmount(d.id, { x: box.x, y: box.y }); if (!r.ok) { DC.say(r.why); pile.remove(d.id); } } else if (d.rack) pile.remove(d.id);
        if (box.x < FLOORX - 40) box.vx = Math.max(box.vx, 900);
      },
    };
  }
  /* A gentle pull on a hanging cable makes the plugs at its ends twitch, which finds one cable in a bundle. A hard pull takes the nearer plug out. */
  function cableUnder(p) { const reach = (p.touch ? 9 : 6) / view.s, near = visible().filter((k) => !k.tidy && ropes[k.id]).map((k) => [ropes[k.id].near(p.x, p.y), k]).sort((a, b) => a[0] - b[0])[0]; return near && near[0] < reach ? near[1] : null; }
  function tugCable(k, p) {
    const rope = ropes[k.id], i = rope.index(p.x, p.y), touch = p.touch; let hand = null;
    return {
      start(q) { armed = null; tug = { id: k.id, pull: 0, at: [i / rope.n, 1 - i / rope.n], t: 0 }; rope.hold(i, q.x, q.y); },
      move(q) {
        if (hand) return hand.move(q); if (!tug || !DC.state.cables.includes(k)) return;
        const ends = [k.a, k.b].map((r) => portAt(r) || EXIT), room = [i, rope.n - i].map((n) => n * rope.link * 0.995); let { x, y } = q, over = 0;
        ends.forEach((e, n) => { over = Math.max(over, Math.hypot(q.x - e.x, q.y - e.y) - room[n]); });
        for (let n = 0; n < 12; n++) ends.forEach((e, m) => { const d = Math.hypot(x - e.x, y - e.y); if (d > room[m]) { x = e.x + ((x - e.x) * room[m]) / d; y = e.y + ((y - e.y) * room[m]) / d; } });
        rope.hold(i, x, y); tug.pull = Math.min(1, Math.max(0.35 * Math.min(1, Math.hypot(q.x - p.x, q.y - p.y) / 25), over / 60));
        if (over < 110 || touch || !DC.rules.tugOut) return; // a finger that meant to move the view should not cause an outage
        const near = i < rope.n / 2 ? k.a : k.b, out = portAt(near) ? near : DC.other(k, near); if (!portAt(out)) return;
        const name = DC.portName(out), was = DC.running(DC.owner(out)); rope.hold(null); tug = null; hand = takeOut(out); hand.start(q); hand.move(q); DC.say(`Pulled out of ${name}.${was && !DC.running(DC.owner(out)) ? ' That machine is off now.' : ''}`);
      },
      up(q, stop) { if (hand) return hand.up(q, stop); rope.hold(null); tug = null; },
    };
  }
  function drawTug(c) {
    const k = tug && DC.state.cables.find((x) => x.id === tug.id); if (!k) return; const a = portAt(k.a) || EXIT, b = portAt(k.b) || EXIT, colour = colourOf(k), d = DC.CABLE[k.type].d;
    path(c, k, a, b); c.strokeStyle = pal.floor; c.lineWidth = d + 5 / Math.max(0.6, view.s); c.lineCap = 'round'; c.stroke(); jacket(c, d, colour, (q) => path(q, k, a, b));
    [k.a, k.b].forEach((ref, n) => {
      const at = portAt(ref) || EXIT, late = tug.t - tug.at[n] * 0.35; if (late < 0 || !tug.pull) return; // the pull takes a moment to travel along
      const kick = DC.settings.calm ? 0 : Math.sin(late * 34) * Math.exp(-((late * 1.4) % 1) * 3) * tug.pull * 3.4, r = 9 + (DC.settings.calm ? 3 : ((late * 1.4) % 1) * 16) * tug.pull;
      if (portAt(ref)) { const q = DC.port(ref), s = DC.PORT[q.type]; c.save(); c.translate(at.x - s.w / 2 + kick, at.y - s.h / 2 + Math.abs(kick) * 0.6); DC.art.plug(c, q, colour); c.restore(); }
      const wide = Math.max(r, 11 / view.s + (r - 9) / view.s); c.globalAlpha = DC.settings.calm ? 1 : 1 - 0.7 * ((late * 1.4) % 1); for (const [col, lw] of [[pal.violet, 6], [pal.floor, 2.5]]) { c.strokeStyle = col; c.lineWidth = lw / view.s; c.beginPath(); c.arc(at.x, at.y, wide, 0, 7); c.stroke(); } c.globalAlpha = 1;
    });
  }
  const slideIn = (id) => { const s = new DC.Spring(1, 210, 19); s.to = 0; slide[id] = s; };
  DC.on('change', (why) => { if (why === 'mount') for (const d of here()) if (pile && pile.get(d.id)) { pile.remove(d.id); slideIn(d.id); } });
  scene.tap = (p) => {
    if (face === 'rear' && (!p.touch || view.s > 0.62)) {
      const ref = nearestPort(p, p.touch ? 13 / view.s : 4 / view.s, armed ? (r, q) => fitsWith(armed)(r, q) || r === armed : null);
      if (ref) { if (armed && ref !== armed) { const r = DC.act.connect(armed, ref); if (r.ok) DC.emit('plug', ref); else DC.say(r.why); armed = null; } else if (armed) armed = null; else { const c = DC.cableAt(ref); if (c) { DC.select(c.id); return; } armed = ref; } DC.selected = null; DC.select(ref.split(':')[0]); return; }
      const near = visible().filter((k) => !k.tidy && ropes[k.id] && !(DC.selected && DC.device(DC.selected))).map((k) => [ropes[k.id].near(p.x, p.y), k]).sort((a, b) => a[0] - b[0])[0]; if (near && near[0] < 7 / view.s) { DC.select(near[1].id); return; }
    }
    armed = null; const d = deviceAt(p), o = !d && aroundAt(p); if (o) return goAround(o); DC.select(d ? d.id : null); if (d && d.rack && view.phone && view.s < 0.62) DC.fit(scene.rect(d.id), false, 10);
  };
  scene.dbl = (p) => { const d = deviceAt(p); if (!d) return false; DC.fit(scene.rect(d.id), false, 30); return true; };
  scene.hover = (p) => (face === 'rear' && nearestPort(p, 5 / view.s) ? 'crosshair' : face === 'rear' && cableUnder(p) ? 'move' : deviceAt(p) || aroundAt(p) ? 'pointer' : 'grab');
  DC.addScene('rack', scene);
})();

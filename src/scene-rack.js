/* One rack up close, front or rear, in millimetres. Gear falls, stacks and slides into the rails; cables hang. */
(function () {
  'use strict';
  const DC = window.DC, U = DC.U, W = DC.W, P = DC.paint, pal = DC.pal, view = DC.view;
  const SIDE = 138, FLOORX = 700, STRIP = { A: -114, B: W + 68, y: 60 };
  let rackId = null, face = 'rear', flip = new DC.Spring(1, 120, 17), pile = null, ropes = {}, falling = [], slide = {}, drag = null, armed = null, tug = null;
  const rack = () => DC.rack(rackId) || DC.state.racks[0], H = () => rack().units * U, floor = () => H() + 78;
  const scene = {
    label: 'Rack',
    enter(o) { if (o.rack && o.rack !== rackId) { rackId = o.rack; reset(); } if (!rackId || !DC.rack(rackId)) { rackId = (DC.state.racks[0] || {}).id; reset(); } if (o.face) scene.turn(o.face, true); },
    leave() { armed = null; },
    home() { return view.phone ? { x: -SIDE - 14, y: -72, w: W + SIDE * 2 + 28, h: H() + 170 } : { x: -SIDE - 40, y: -80, w: W + SIDE * 2 + (DC.loose().length ? 700 : 80), h: H() + 190 }; },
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
    if (!pile || pile.floor !== floor()) { pile = new DC.Pile(floor(), FLOORX - 40, FLOORX + 760); }
    const loose = DC.loose(), ids = new Set(loose.map((d) => d.id));
    for (const b of [...pile.boxes]) if (!ids.has(b.id)) pile.remove(b.id);
    for (const d of loose) if (!pile.get(d.id)) { const h = DC.kind(d).u * U; const top = Math.min(floor(), ...pile.boxes.filter((b) => b.x < FLOORX + W && b.x + b.w > FLOORX).map((b) => b.y)); const at = d.at || { x: FLOORX + DC.hash(+d.id.slice(1)) * 60, y: Math.min(top - h - 260, floor() - 500) }; pile.add(d.id, at.x, Math.min(at.y, floor() - h), W, h); }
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
  const jacket = (c, d, colour, trace, light) => { trace(c); c.lineCap = c.lineJoin = 'round'; c.strokeStyle = 'rgba(5,24,30,.34)'; c.lineWidth = d + 1.8; c.stroke(); P.cable(c, trace, d, colour, { light }); };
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
  function drawFrame(c) {
    const h = H(), x0 = -SIDE, w = W + SIDE * 2;
    P.shadow(c, x0, -56, w, h + 116, { height: 26, radius: 8 });
    P.rect(c, 'enamel', x0, -56, w, h + 112, { radius: 8, tint: DC.look.rack(rack()) || pal.frame, raise: 3 }); P.rect(c, 'hole', x0 + 16, -14, w - 32, h + 28, { radius: 3, tint: pal.deep, raise: -4 });
    c.fillStyle = 'rgba(190,220,220,.07)'; for (let i = 0; i <= rack().units; i++) c.fillRect(0, i * U - 0.6, W, 1.2);
    for (const x of [-22, W + 2]) { P.rect(c, 'steel', x, -10, 20, h + 20, { tint: pal.steelDark, raise: 1 }); if (view.s > 0.55) { c.fillStyle = pal.hole; for (let i = 0; i < rack().units * 3; i++) c.fillRect(x + 6, i * (U / 3) + 4, 8, 7); } }
    if (face === 'front') for (const x of [x0 + 16, W + 24]) { P.rect(c, 'enamel', x, -14, SIDE - 40, h + 28, { tint: pal.steelDark, raise: 1 }); }
    for (const x of [x0 + 34, x0 + w - 74]) P.rect(c, 'rubber', x, h + 56, 40, 22, { radius: 3, tint: '#16292f' });
    const own = DC.look.rack(rack()), ink = own ? DC.look.on(own) : '#dcebea'; DC.text(c, `${rack().name}, ${face}`, x0 + 20, -35, 20, { fill: ink, weight: 600 }); if (DC.look.sign) DC.look.sign(c, x0 + w - 20, -35, 30, ink);
    if (view.s > 0.5) for (let i = 0; i < rack().units; i += view.s > 1 ? 1 : 2) DC.text(c, String(rack().units - i), -27, i * U + U / 2, 9, { align: 'right', fill: 'rgba(215,232,230,.6)' });
  }
  const still = (d) => !slide[d.id] && !(drag && drag.box && drag.id === d.id), shown = () => here().filter((d) => !(DC.kind(d).vertical && face === 'front'));
  function drawBody(c, r) { // the rack, everything resting in it and the plugs, under the room light
    drawFrame(c); for (const d of shown()) if (still(d)) { const o = originOf(d); c.save(); c.translate(o.x, o.y); DC.drawMachine(c, d, face, view, 'body'); c.restore(); }
    if (face === 'rear') drawPlugs(c);
    const h = H(), x = -SIDE, w = W + SIDE * 2; c.beginPath(); c.roundRect(x, -56, w, h + 112, 8); for (const f of [x + 34, x + w - 74]) c.rect(f, h + 56, 40, 22); c.clip(); P.light(c, r);
  }
  const bodyKey = () => JSON.stringify([rackId, rack().name, rack().units, face, dimmed(), shown().filter(still).map((d) => [d.id, d.slot]), face === 'rear' ? visible().map((k) => [k.id, k.a, k.b, colourOf(k)]) : 0, DC.light('rack')]);
  scene.backdrop = (c) => {
    const f = floor(); DC.still(c, 'wall', JSON.stringify([f, DC.light('rack')]), { x: -9000, y: -9000, w: 20000, h: 20000 }, (q, r) => { q.fillStyle = pal.ground; q.fillRect(r.x, r.y, r.w, r.h); P.rect(q, 'floor', -9000, f, 20000, 6000); q.fillStyle = pal.line; q.fillRect(-9000, f, 20000, 3); P.light(q, r); });
  };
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
    for (const b of pile ? pile.boxes : []) { const d = DC.device(b.id); if (!d) continue; c.save(); c.translate(b.x, b.y); P.shadow(c, 0, 0, b.w, b.h, { height: b.held ? 24 : 5 }); DC.drawMachine(c, d, 'front', view, 'body'); P.lit(c, 0, 0.5, b.w, b.h - 1, b.x, b.y); DC.drawMachine(c, d, 'front', view, 'lights'); c.restore(); if (b.id === DC.selected) { c.strokeStyle = pal.violet; c.lineWidth = 3 / view.s; c.beginPath(); c.roundRect(b.x - 2, b.y - 2, b.w + 4, b.h + 4, 4); c.stroke(); } }
  };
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
      move(q) { box.x = q.x - off.x; box.y = Math.min(q.y - off.y, floor() - box.h); vx = vx * 0.6 + (q.x - last.x) * 24; vy = vy * 0.6 + (q.y - last.y) * 24; last = q; drag.slot = slotFor(); },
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
    armed = null; const d = deviceAt(p); DC.select(d ? d.id : null); if (d && d.rack && view.phone && view.s < 0.62) DC.fit(scene.rect(d.id), false, 10);
  };
  /* what the paint tool would colour here */
  scene.hit = (p) => {
    if (face === 'rear') { const ref = nearestPort(p, (p.touch ? 10 : 4) / view.s), c = (ref && DC.cableAt(ref)) || cableUnder(p); if (c) return c.id; }
    const d = deviceAt(p); return d && !DC.kind(d).vertical ? d.id : p.x > -SIDE && p.x < W + SIDE && p.y > -56 && p.y < H() + 56 ? rackId : null;
  };
  scene.dbl = (p) => { const d = deviceAt(p); if (!d) return false; DC.fit(scene.rect(d.id), false, 30); return true; };
  scene.hover = (p) => (face === 'rear' && nearestPort(p, 5 / view.s) ? 'crosshair' : face === 'rear' && cableUnder(p) ? 'move' : deviceAt(p) ? 'pointer' : 'grab');
  DC.addScene('rack', scene);
})();

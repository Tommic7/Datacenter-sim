/* The room from above, in metres. The origin is the inside corner at the top left. Drawn like a floor plan. */
(function () {
  'use strict';
  const DC = window.DC, P = DC.paint, pal = DC.pal, view = DC.view, R = DC.ROOM, T = R.tile, K = DC.RACK;
  let ghost = null; const roll = {};
  /* fixtures on the walls: { id, name, about, x, y, w, h, draw(c) }. Other files can add their own. */
  const fixtures = DC.fixtures = [];
  DC.addFixture = (f) => { fixtures.push(f); if (f.solid) DC.reserveFloor({ x: f.x, y: f.y, w: f.w, h: f.h }); return f; };
  DC.addFixture({ id: 'mains', name: 'Power distribution board', about: 'Two separate feeds, A and B, enter here. Every rack gets a strip on each, so one feed can fail without taking a machine with two power supplies down.', x: 0.9, y: -0.2, w: 1.2, h: 0.2, draw(c) { for (const [i, f] of ['A', 'B'].entries()) { P.rect(c, 'enamel', this.x + i * 0.62, -0.2, 0.58, 0.2, { radius: 0.02, tint: '#e8efee', raise: 0.02 }); c.fillStyle = DC.state.feeds[f].up ? (f === 'A' ? pal.feedA : pal.feedB) : pal.off; c.fillRect(this.x + i * 0.62, -0.05, 0.58, 0.05); DC.text(c, f, this.x + 0.29 + i * 0.62, -0.125, 0.12, { align: 'center', weight: 700, fill: '#14343c' }); } } });
  DC.addFixture({ id: 'entry', name: 'Carrier entrance', about: 'The fibre from the street comes in here and runs to the carrier panel at the top of your first rack.', x: 2.6, y: -0.2, w: 0.5, h: 0.2, draw(c) { P.rect(c, 'enamel', 2.6, -0.2, 0.5, 0.2, { radius: 0.02, tint: '#e8efee', raise: 0.02 }); c.fillStyle = pal.carrier; c.fillRect(2.6, -0.05, 0.5, 0.05); } });

  const box = (r) => { const m = roll[r.id]; return m ? { x: m.x.x, y: m.y.x, w: K.w, h: K.d } : DC.rackBox(r); };
  const fixtureAt = (p, m = 0.08) => fixtures.find((f) => p.x > f.x - m && p.x < f.x + f.w + m && p.y > f.y - m && p.y < f.y + f.h + m);
  const rackAt = (p) => DC.state.racks.find((r) => { const b = box(r); return p.x > b.x && p.x < b.x + b.w && p.y > b.y && p.y < b.y + b.h; });
  const tileAt = (p) => (p.x < 0 || p.y < 0 || p.x >= R.w || p.y >= R.h ? null : { x: Math.floor(p.x / T), y: Math.floor(p.y / T) });
  const scene = {
    label: 'Room', metres: true, zoom: { min: 0.7, max: 8 },
    home: () => ({ x: -0.45, y: -0.45, w: R.w + 0.9, h: R.h + 0.9 }), limits: () => ({ x: 0, y: 0, w: R.w, h: R.h }),
    rect(id) { const r = DC.rack(id); if (r) return box(r); const f = fixtures.find((q) => q.id === id); if (f) return f; if (id && id.startsWith('tile:')) { const [x, y] = id.slice(5).split(','); return { x: x * T, y: y * T, w: T, h: T }; } return null; },
    leave() { ghost = null; },
  };
  Object.defineProperty(scene, 'placing', { get: () => ghost });

  /* choose a spot: DC.placeRack({ units }) to buy, DC.placeRack({ id }) to move */
  DC.placeRack = (o) => {
    const r = o.id && DC.rack(o.id); ghost = { ...o, facing: r ? r.facing : 'down', x: 0, y: 0 };
    let best = null; for (let y = 0; y + K.d <= R.h + 1e-6; y += T / 2) for (let x = 0; x + K.w <= R.w + 1e-6; x += T / 6) if (DC.floorFree(x, y, o.id)) { const near = DC.state.racks.filter((q) => q.id !== o.id)[0], d = near ? Math.abs(x - near.x - K.w) + Math.abs(y - near.y) * 2 : 0; if (!best || d < best.d - 1e-6) best = { x, y, d }; }
    if (r) { ghost.x = r.x; ghost.y = r.y; } else if (best) { ghost.x = best.x; ghost.y = best.y; } DC.go('room', { stay: true }); DC.fit(); DC.select(null); DC.emit('placing');
  };
  scene.turnGhost = () => { ghost.facing = ghost.facing === 'down' ? 'up' : 'down'; };
  scene.cancel = () => { ghost = null; DC.emit('placing'); };
  scene.confirm = () => { const g = ghost, r = g.id ? DC.act.moveRack(g.id, g.x, g.y, g.facing) : DC.act.buyRack(g.x, g.y, g.facing, g.units); if (!r.ok) { DC.say(r.why); return; } ghost = null; DC.emit('placing'); DC.select(g.id || r.rack.id); };
  const setGhost = (p, off) => { const q = T / 6; ghost.x = Math.max(0, Math.min(R.w - K.w, Math.round((p.x - off.x) / q) * q)); ghost.y = Math.max(0, Math.min(R.h - K.d, Math.round((p.y - off.y) / q) * q)); };

  /* ---------- drawing ---------- */
  function drawRack(c, r, b, o = {}) {
    P.shadow(c, b.x, b.y, b.w, b.h, { height: 0.09, radius: 0.04 }); P.rect(c, 'enamel', b.x, b.y, b.w, b.h, { radius: 0.035, tint: DC.look.rack(r) || pal.frame, raise: 0.02 });
    const down = r.facing === 'down', fy = down ? b.y + b.h - 0.07 : b.y; c.fillStyle = pal.steel; c.beginPath(); c.roundRect(b.x + 0.03, fy + 0.015, b.w - 0.06, 0.04, 0.01); c.fill();
    P.rect(c, 'enamel', b.x + 0.1, b.y + 0.16, b.w - 0.2, b.h - 0.32, { radius: 0.02, tint: DC.look.rack(r) || pal.steelDark, raise: 0.012 }); const ink = DC.look.rack(r) ? DC.look.on(DC.look.rack(r)) : '#eaf4f2', pale = ink === DC.look.on('#ffffff');
    const by = down ? b.y + 0.19 : b.y + b.h - 0.31; c.fillStyle = pal.hole; c.beginPath(); c.roundRect(b.x + 0.16, by, b.w - 0.32, 0.12, 0.05); c.fill();
    DC.text(c, r.name, b.x + b.w / 2, b.y + b.h / 2 + 0.02, 0.135, { align: 'center', weight: 600, fill: ink });
    if (!o.ghost) { const all = DC.inRack(r.id).filter((d) => DC.kind(d).max), on = all.filter((d) => DC.running(d)).length; if (all.length) DC.text(c, `${on} of ${all.length} on`, b.x + b.w / 2, b.y + b.h / 2 + 0.2, 0.1, { align: 'center', fill: on === all.length ? (pale ? '#0b5a3a' : '#8fe8c0') : pale ? '#8a3a00' : '#ffc48a' }); }
  }
  function drawFloor(c, r) {
    c.fillStyle = pal.ground; c.fillRect(r.x, r.y, r.w, r.h); const w = 0.2; P.shadow(c, -w, -w, R.w + w * 2, R.h + w * 2, { height: 0.18, radius: 0.05 }); const own = DC.look.room(); P.rect(c, 'wall', -w, -w, R.w + w * 2, R.h + w * 2, { radius: 0.04, ...(own.wall ? { tint: own.wall } : {}) }); P.rect(c, 'floor', 0, 0, R.w, R.h, own.floor ? { tint: own.floor } : {});
    const tiles = DC.look.all.tiles || {}; for (const k in tiles) { const [x, y] = k.split(',').map(Number), q = DC.look.tile(k); if (q && (x + 1) * T < R.w + 0.01 && (y + 1) * T < R.h + 0.01) P.rect(c, 'floor', x * T, y * T, T, T, { tint: q }); }
    c.strokeStyle = pal.line; c.lineWidth = 0.008; c.beginPath(); for (let x = T; x < R.w - 0.01; x += T) { c.moveTo(x, 0); c.lineTo(x, R.h); } for (let y = T; y < R.h - 0.01; y += T) { c.moveTo(0, y); c.lineTo(R.w, y); } c.stroke();
    for (const k in DC.state.vents) { const [x, y] = k.split(',').map(Number); P.rect(c, 'steel', x * T + 0.02, y * T + 0.02, T - 0.04, T - 0.04, { radius: 0.02, tint: DC.look.tile(k) || own.floor || (DC.night() ? '#2a4d59' : '#c5d6d7'), raise: 0.01 }); c.fillStyle = pal.soft; c.beginPath(); for (let i = 0; i < 8; i++) for (let j = 0; j < 3; j++) c.roundRect(x * T + 0.07 + j * 0.16, y * T + 0.075 + i * 0.058, 0.135, 0.022, 0.011); c.fill(); }
    const D = R.door; c.fillStyle = pal.floor; c.fillRect(D.x, R.h - 0.001, D.w, w + 0.002); c.strokeStyle = pal.soft; c.lineWidth = 0.012; c.beginPath(); c.arc(D.x, R.h + w, D.w, 0, -Math.PI / 2, true); c.stroke(); c.lineWidth = 0.04; c.strokeStyle = pal.wall; c.beginPath(); c.moveTo(D.x, R.h + w); c.lineTo(D.x, R.h + w - D.w); c.stroke();
    P.light(c, r);
  }
  scene.backdrop = (c) => DC.still(c, 'floor', JSON.stringify([DC.state.vents, R.w, R.h, DC.light('room')]), { x: -999, y: -999, w: 1999, h: 1999 }, drawFloor);
  scene.draw = (c) => {
    for (const f of fixtures) { f.draw(c, view); P.lit(c, f.x, f.y, f.w, f.h); }
    if (DC.selected && DC.selected.startsWith('tile:')) { const b = scene.rect(DC.selected); c.strokeStyle = pal.violet; c.lineWidth = 0.025; c.strokeRect(b.x, b.y, b.w, b.h); }
    for (const r of DC.state.racks) { if (ghost && ghost.id === r.id) continue; const b = box(r); drawRack(c, r, b); P.lit(c, b.x, b.y, b.w, b.h); if (DC.selected === r.id) { c.strokeStyle = pal.violet; c.lineWidth = 0.03; c.beginPath(); c.roundRect(b.x - 0.04, b.y - 0.04, b.w + 0.08, b.h + 0.08, 0.06); c.stroke(); } }
    if (ghost) { const ok = DC.floorFree(ghost.x, ghost.y, ghost.id); c.save(); c.globalAlpha = 0.85; drawRack(c, { ...ghost, name: ghost.id ? DC.rack(ghost.id).name : 'New rack' }, { x: ghost.x, y: ghost.y, w: K.w, h: K.d }, { ghost: true }); c.restore(); c.strokeStyle = ok ? pal.violet : pal.feedB; c.lineWidth = 0.04; c.beginPath(); c.roundRect(ghost.x - 0.05, ghost.y - 0.05, K.w + 0.1, K.d + 0.1, 0.07); c.stroke(); const y = ghost.facing === 'down' ? ghost.y + K.d + 0.18 : ghost.y - 0.18; DC.text(c, 'front', ghost.x + K.w / 2, y, 0.14, { align: 'center', weight: 600, fill: pal.violet }); }
  };
  scene.frame = (dt) => { for (const r of DC.state.racks) { let m = roll[r.id]; if (!m) { m = roll[r.id] = { x: new DC.Spring(r.x, 90, 15), y: new DC.Spring(r.y, 90, 15) }; } m.x.to = r.x; m.y.to = r.y; m.x.step(dt); m.y.step(dt); } };

  scene.grab = (p) => { if (!ghost) return null; const inside = p.x > ghost.x - 0.2 && p.x < ghost.x + K.w + 0.2 && p.y > ghost.y - 0.2 && p.y < ghost.y + K.d + 0.2; if (!inside) return null; const off = { x: p.x - ghost.x, y: p.y - ghost.y }; return { move(q) { if (ghost) setGhost(q, off); }, up() {} }; };
  scene.tap = (p) => { if (ghost) { setGhost(p, { x: K.w / 2, y: K.d / 2 }); return; } const r = rackAt(p), f = !r && fixtureAt(p), t = !r && !f && tileAt(p); DC.select(r ? r.id : f ? f.id : t ? `tile:${t.x},${t.y}` : null); };
  /* what the paint tool would colour here */
  scene.hit = (p) => { const r = rackAt(p); if (r) return r.id; const f = fixtureAt(p, 0); if (f) return f.cooler ? f.id : null; const t = tileAt(p); return t ? `tile:${t.x},${t.y}` : p.x > -0.3 && p.y > -0.3 && p.x < R.w + 0.3 && p.y < R.h + 0.3 ? 'wall' : null; };
  scene.dbl = (p) => { const r = !ghost && rackAt(p); if (!r) return false; DC.go('rack', { rack: r.id }); return true; };
  scene.hover = (p) => (ghost ? 'move' : rackAt(p) || fixtureAt(p) || tileAt(p) ? 'pointer' : 'grab');
  DC.addScene('room', scene);
})();

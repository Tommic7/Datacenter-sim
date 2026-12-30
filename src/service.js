/* SERVICE: one server with its lid off, seen from above. Pull parts out of it and push spares in.
   All rules live in PLANT; this file only turns a finger into PLANT.act calls, and draws. Canvas 2D, no page access.

   const s = SERVICE.create({ st, room, id, did(action, result), palette, paint, still })
   s.layout(w, h)  s.update(seconds)  s.draw(ctx)  s.down(x, y)  s.move(x, y)  s.up(x, y)     all in CSS pixels
   s.rect('disk', 3) 'spare','disk'  'tray',partId  'bin'  'power'     where something is on screen, for the tutorial
   s.swap(kind, slot)     one-press repair, for easy mode and keyboards
   s.pick                 { kind, slot } last tapped, or null

   Real servers colour the parts you may touch: orange comes out while running, blue needs the power off first. */
const SERVICE = (() => {
  const W = 440, H = 720, KINDS = PLANT.KINDS, TAU = Math.PI * 2; // chassis in mm: rear at y = 0, front at y = H
  const COLORS = { A: '#157f93', B: '#d2650f', floor: '#e6eaea', steel: '#c9d0d2', edge: '#7f8b90', board: '#24554c', trace: '#33695f', slot: '#17332f', part: '#3a454a', partHi: '#58666c', chip: '#aeb8bb', ink: '#1c282c', soft: '#5d6b70', panel: '#f5f7f7', hot: '#dd6b35', cold: '#2f70b7', ok: '#2f9566', warn: '#d99a1c', bad: '#c93a35', airCold: '#7fb4d8', airWarm: '#ead9a8', airHot: '#e88b5a' };
  const SIZE = { disk: [46, 158], fan: [62, 56], psu: [78, 188], dimm: [13, 150] }, AXIS = { disk: [0, 1], fan: [0, 0], psu: [0, -1], dimm: [0, 0] };
  const LABEL = { disk: 'Disks', fan: 'Fans', psu: 'Power', dimm: 'Memory' };
  const cl = (v, a, b) => Math.max(a, Math.min(b, v));
  const inside = (r, x, y, pad = 0) => x >= r.x - pad && y >= r.y - pad && x <= r.x + r.w + pad && y <= r.y + r.h + pad;
  const mix = (a, b, t) => { const p = (c, i) => parseInt(c.slice(1 + i * 2, 3 + i * 2), 16); return `rgb(${[0, 1, 2].map((i) => Math.round(p(a, i) + (p(b, i) - p(a, i)) * t)).join()})`; };

  /* Where slot i of n sits, in mm: centre and size. */
  function place(kind, i, n) {
    const [w, h] = SIZE[kind];
    if (kind === 'disk') { const step = Math.min(54, 424 / n); return { x: W / 2 + (i - (n - 1) / 2) * step, y: 612, w: Math.min(w, step - 6), h }; }
    if (kind === 'fan') { const step = Math.min(70, 424 / n); return { x: W / 2 + (i - (n - 1) / 2) * step, y: 484, w: Math.min(w, step - 6), h }; }
    if (kind === 'psu') return { x: W - 54 - i * 90, y: 108, w, h };
    const half = Math.max(1, Math.ceil(n / 4)), bank = Math.floor(i / half), k = i % half, gap = Math.min(23, 48 / half); // banks sit left and right of each processor
    return { x: [36, 180, 260, 404][bank % 4] + (k - (half - 1) / 2) * gap, y: 328, w: Math.min(w, gap - 5), h };
  }

  function create(o) {
    const { st, room, id } = o, did = o.did || (() => {}), C = { ...COLORS, ...o.palette }, u = () => PLANT.unit(st, id), gear = () => PLANT.gearOf(room, id);
    let w = 0, h = 0, k = 1, ox = 0, oy = 0, turned = false, cells = {}, held = null, fly = [], shake = null, t = 0, noteT = 0;
    const spin = [], angle = [], air = Array.from({ length: 72 }, (_, i) => ({ lane: (i % 18 + .5) / 18, y: (i * 137) % H }));
    const paint = o.paint || ((ctx, name, x, y, ww, hh, q = {}) => { ctx.fillStyle = q.tint || C[name] || C.steel; round(ctx, x, y, ww, hh, q.radius || 0); ctx.fill(); });

    // ------------------------------------------------------------ layout. On wide screens the chassis lies on its side, front to the left.
    function layout(nw, nh) {
      w = nw; h = nh; const side = w >= h, pad = Math.min(24, Math.min(w, h) * .04), shelf = side ? cl(w * .2, 164, 230) : 172;
      const aw = side ? w - shelf - pad * 3 : w - pad * 2, ah = side ? h - pad * 2 : h - shelf - pad * 3, MW = W + 16, MH = H + 60; // room for the cords behind it
      const up = Math.min(aw / MW, ah / MH), over = Math.min(aw / MH, ah / MW); turned = over > up; k = Math.max(up, over);
      ox = pad + (aw - (turned ? MH : MW) * k) / 2 + (turned ? 0 : 8 * k); oy = pad + (ah - (turned ? MW : MH) * k) / 2 + (turned ? 8 * k : 44 * k); if (turned) ox += 16 * k;
      cells = {}; const x0 = side ? w - shelf - pad : pad, y0 = side ? pad : h - shelf - pad, g = 8;
      if (side) {
        const cw = (shelf - g) / 2, ch = cl(h * .15, 56, 96); KINDS.forEach((n, i) => { cells[n] = { x: x0 + (i % 2) * (cw + g), y: y0 + (i >> 1) * (ch + g), w: cw, h: ch }; });
        const by = y0 + 2 * (ch + g), bh = cl(h * .12, 48, 76); cells.bin = { x: x0, y: h - pad - bh, w: shelf, h: bh }; cells.bench = { x: x0, y: by, w: shelf, h: h - pad - bh - g - by };
      } else {
        const cw = (w - pad * 2 - g * 4) / 5, ch = 84; [...KINDS, 'bin'].forEach((n, i) => { cells[n] = { x: x0 + i * (cw + g), y: y0, w: cw, h: ch }; }); cells.bench = { x: x0, y: y0 + ch + g, w: w - pad * 2, h: shelf - ch - g };
      }
    }
    const toScreen = (x, y) => (turned ? [ox + (H - y) * k, oy + x * k] : [ox + x * k, oy + y * k]);
    const box = (p) => { const [x, y] = toScreen(p.x, p.y), a = (turned ? p.h : p.w) * k, b = (turned ? p.w : p.h) * k; return { x: x - a / 2, y: y - b / 2, w: a, h: b }; };
    const slots = (kind) => u().parts[kind].map((p, i, all) => place(kind, i, all.length));
    const shown = () => st.tray.slice(-4);
    function rect(kind, a) {
      if (kind === 'spare') return cells[a]; if (kind === 'bin') return cells.bin; if (kind === 'power') { const r = box({ x: 418, y: 706, w: 22, h: 22 }), g = Math.max(0, 44 - r.w) / 2; return { x: r.x - g, y: r.y - g, w: r.w + 2 * g, h: r.h + 2 * g }; }
      if (kind === 'tray') { const i = shown().findIndex((p) => p.id === a), b = cells.bench; if (i < 0) return null; const n = 4, down = b.h > b.w, s = (down ? b.h : b.w) / n; return down ? { x: b.x, y: b.y + i * s, w: b.w, h: s } : { x: b.x + i * s, y: b.y, w: s, h: b.h }; }
      const s = slots(kind)[a]; return s ? box(s) : null;
    }
    /* Memory sticks are thinner than a finger, so take the nearest slot rather than an exact hit. */
    function slotAt(x, y, only, slop = 14) {
      let best = null, d = Infinity;
      for (const kind of only ? [only] : KINDS) slots(kind).forEach((s, slot) => { const r = box(s); if (!inside(r, x, y, slop)) return; const e = Math.hypot(Math.max(r.x - x, 0, x - r.x - r.w), Math.max(r.y - y, 0, y - r.y - r.h)) * 100 + Math.hypot(r.x + r.w / 2 - x, r.y + r.h / 2 - y); if (e < d) { d = e; best = { kind, slot }; } });
      return best;
    }

    // ------------------------------------------------------------ hands
    const act = (a) => { const r = PLANT.act(st, room, a); tell(a, r); return r; }, tell = (a, r) => { api.note = r.ok ? '' : PLANT.WHY[r.why]; noteT = 2.6; did(a, r); };
    const grab = (kind, part, x, y, from) => ({ kind, part, x, y, px: x, py: y, vx: 0, vy: 0, a: 0, va: 0, from, s: 'ok' });
    const api = {
      recolor: (p) => { Object.assign(C, p); }, colour: (n) => C[n],
      /* would a drag from here move something? */
      grabs(x, y) { const on = slotAt(x, y); return !!on && u().parts[on.kind][on.slot].s !== 'empty' || KINDS.some((n) => inside(cells[n], x, y)) || shown().some((p) => inside(rect('tray', p.id), x, y)); },
      pick: null, note: '', layout, rect, update, draw, spin: (i) => spin[i] || 0, get held() { return held; },
      down(x, y) {
        const b = rect('power'), on = slotAt(x, y, null, 4); if (!on && inside(b, x, y)) { held = { button: true }; return true; }
        for (const kind of KINDS) if (inside(cells[kind], x, y)) { if (!u().parts[kind].length) return true; if (!st.free && !(st.spares[kind] > 0)) { tell({ do: 'insert', kind }, { ok: false, why: 'no-spare' }); shake = { cell: kind, t: .3 }; return true; } held = grab(kind, null, x, y, cells[kind]); return true; }
        for (const p of shown()) if (inside(rect('tray', p.id), x, y)) { held = grab(p.kind, p.id, x, y, rect('tray', p.id)); held.s = p.s; return true; }
        const hit = slotAt(x, y); api.pick = hit; if (hit && u().parts[hit.kind][hit.slot].s !== 'empty') { held = { ...grab(hit.kind, null, x, y), latch: hit, x0: x, y0: y, pull: 0 }; return true; } return !!hit;
      },
      move(x, y) {
        if (!held || held.button) return; held.px = x; held.py = y;
        if (held.latch && !held.stuck) {
          const [ax, ay] = AXIS[held.kind], sx = turned ? -ay : ax, sy = turned ? ax : ay, dx = x - held.x0, dy = y - held.y0, far = Math.hypot(dx, dy); held.pull = ax || ay ? Math.max(0, dx * sx + dy * sy) : far;
          if (far > 26) { // the latch gives way
            const { kind, slot } = held.latch, part = u().parts[kind][slot].s, r = act({ do: 'pull', target: id, kind, slot });
            if (r.ok) { const q = rect(kind, slot); held = { ...grab(kind, r.part, q.x + q.w / 2, q.y + q.h / 2), px: x, py: y, s: part === 'new' ? 'ok' : part }; api.pick = null; } else { held.stuck = true; shake = { kind, slot, t: .35 }; }
          }
        }
      },
      up(x, y) {
        const g = held; held = null; if (!g) return; if (g.button) { if (inside(rect('power'), x, y)) act({ do: 'power', target: id, on: !u().on }); return; } if (g.latch) return;
        const to = slotAt(x, y, g.kind, 22);
        if (to && act({ do: 'insert', target: id, kind: g.kind, slot: to.slot, ...(g.part != null ? { part: g.part } : {}) }).ok) { land(g, rect(g.kind, to.slot), to); return; }
        if (g.part != null && inside(cells.bin, x, y)) { act({ do: 'scrap', part: g.part }); land(g, cells.bin); return; }
        land(g, g.part != null ? rect('tray', g.part) || cells.bench : g.from);
      },
      cancel() { if (held && !held.button && !held.latch) land(held, held.part != null ? cells.bench : held.from); held = null; },
      /* Check for a spare and the power first, so a press never leaves a hole behind. */
      swap(kind, slot) {
        const p = u().parts[kind] && u().parts[kind][slot]; if (!p) return { ok: false, why: 'missing' }; if (!st.free && !(st.spares[kind] > 0)) return { ok: false, why: 'no-spare' };
        if (p.s !== 'empty') { const a = act({ do: 'pull', target: id, kind, slot }); if (!a.ok) return a; act({ do: 'scrap', part: a.part }); } return act({ do: 'insert', target: id, kind, slot });
      },
    };
    const land = (g, r, slot) => fly.push({ ...g, to: [r.x + r.w / 2, r.y + r.h / 2], slot, t: .35 });

    // ------------------------------------------------------------ motion
    function spring(b, tx, ty, dt) { // a loose grip: the part lags behind the finger and swings
      const n = Math.max(1, Math.ceil(dt / .008)), q = Math.min(dt, .1) / n;
      for (let i = 0; i < n; i++) { const fx = (tx - b.x) * 420 - b.vx * 30; b.vx += fx * q; b.vy += ((ty - b.y) * 420 - b.vy * 30) * q; b.x += b.vx * q; b.y += b.vy * q; b.va += (-b.a * 160 - b.va * 11 - fx * .0035) * q; b.a = cl(b.a + b.va * q, -.5, .5); }
    }
    function update(dt) {
      t += dt; if ((noteT -= dt) <= 0) api.note = ''; const U = u(); if (!U) return; const run = U.p, want = run ? 9 + 13 * cl((U.temp - 22) / 16, 0, 1) : 0, down = U.parts.fan.filter((p) => p.s !== 'ok' && p.s !== 'warn').length;
      U.parts.fan.forEach((p, i) => { const ok = p.s === 'ok' || p.s === 'warn', to = ok ? want * (1 + down * .12) : 0; spin[i] = p.s === 'empty' ? 0 : (spin[i] || 0) + (to - (spin[i] || 0)) * (1 - Math.exp(-dt / (to ? .8 : 1.6))); angle[i] = ((angle[i] || 0) + spin[i] * dt) % TAU; });
      if (!o.still) for (const a of air) { const n = U.parts.fan.length || 1, v = (spin[Math.min(n - 1, Math.floor(a.lane * n))] || 0) / 14; a.v = v; a.y -= v * 190 * dt; if (a.y < 0) a.y += H; }
      if (held && !held.button && !held.latch) spring(held, held.px, held.py, dt); for (const f of fly) { spring(f, f.to[0], f.to[1], dt); f.t -= dt; } fly = fly.filter((f) => f.t > 0); if (shake && (shake.t -= dt) <= 0) shake = null;
    }

    // ------------------------------------------------------------ drawing
    function round(ctx, x, y, ww, hh, r) { ctx.beginPath(); ctx.roundRect(x, y, ww, hh, Math.min(r, ww / 2, hh / 2)); }
    /* Every part is drawn around its own centre in mm, front end towards +y. */
    function drawPart(ctx, kind, pw, ph, s, q = {}) {
      const x = -pw / 2, y = -ph / 2, grip = kind === 'dimm' ? C.cold : C.hot, lamp = s === 'dead' ? C.bad : s === 'warn' ? C.warn : C.ok;
      if (kind === 'disk') {
        paint(ctx, 'part', x, y, pw, ph, { radius: 4 }); paint(ctx, 'partHi', x + 4, y + 6, pw - 8, ph - 52, { radius: 3 }); paint(ctx, 'part', x + 3, y + ph - 40, pw - 6, 37, { radius: 3 }); paint(ctx, 'hot', x + pw * .2, y + ph - 15, pw * .6, 8, { radius: 4, tint: grip });
        ctx.fillStyle = q.off ? C.slot : lamp; ctx.globalAlpha = q.blink ? .35 : 1; ctx.beginPath(); ctx.arc(0, y + ph - 28, 4.5, 0, TAU); ctx.fill(); ctx.globalAlpha = 1;
      } else if (kind === 'fan') {
        paint(ctx, 'part', x, y, pw, ph, { radius: 7 }); const r = Math.min(pw, ph) / 2 - 5; ctx.fillStyle = C.slot; ctx.beginPath(); ctx.arc(0, 0, r, 0, TAU); ctx.fill();
        const v = q.spin || 0; if (v > 6) { ctx.fillStyle = C.partHi; ctx.globalAlpha = Math.min(.5, v / 30); ctx.beginPath(); ctx.arc(0, 0, r - 1, 0, TAU); ctx.fill(); ctx.globalAlpha = 1; } // blades blur together
        ctx.save(); ctx.rotate(q.angle || 0); ctx.fillStyle = C.partHi; ctx.globalAlpha = v > 6 ? .55 : 1; for (let i = 0; i < 7; i++) { ctx.rotate(TAU / 7); ctx.beginPath(); ctx.moveTo(r * .3, -r * .12); ctx.quadraticCurveTo(r * .75, -r * .42, r * .95, -r * .08); ctx.quadraticCurveTo(r * .65, r * .02, r * .3, r * .16); ctx.fill(); } ctx.restore();
        ctx.globalAlpha = 1; ctx.fillStyle = grip; ctx.beginPath(); ctx.arc(0, 0, r * .3, 0, TAU); ctx.fill();
      } else if (kind === 'psu') {
        paint(ctx, 'chip', x, y, pw, ph, { radius: 4 }); ctx.fillStyle = C.edge; for (let i = 0; i < 6; i++) for (let j = 0; j < 4; j++) { ctx.beginPath(); ctx.arc(x + 15 + j * (pw - 30) / 3, y + ph - 66 + i * 11, 2.6, 0, TAU); ctx.fill(); }
        paint(ctx, 'part', x + 8, y + 8, pw - 16, 40, { radius: 4 }); paint(ctx, 'hot', x + pw - 26, y + 16, 9, 24, { radius: 4, tint: grip }); ctx.fillStyle = q.off ? C.slot : lamp; ctx.beginPath(); ctx.arc(x + 22, y + 28, 5, 0, TAU); ctx.fill();
      } else {
        paint(ctx, 'trace', x, y, pw, ph, { radius: 2, tint: '#3f8a6d' }); ctx.fillStyle = C.ink; const n = 6; for (let i = 0; i < n; i++) ctx.fillRect(x + pw * .2, y + 14 + i * (ph - 28) / n, pw * .6, (ph - 28) / n - 5); ctx.fillStyle = grip; ctx.fillRect(x, y, pw, 8); ctx.fillRect(x, y + ph - 8, pw, 8);
      }
    }
    function mark(ctx, x, y, s) { // a shape as well as a colour
      const r = 9; ctx.fillStyle = s === 'dead' ? C.bad : C.warn; ctx.strokeStyle = C.panel; ctx.lineWidth = 2; ctx.beginPath(); if (s === 'dead') ctx.arc(x, y, r, 0, TAU); else { ctx.moveTo(x, y - r - 1); ctx.lineTo(x + r + 1, y + r - 1); ctx.lineTo(x - r - 1, y + r - 1); ctx.closePath(); } ctx.fill(); ctx.stroke();
      ctx.fillStyle = '#fff'; ctx.fillRect(x - 1.2, y - 4, 2.4, 5.5); ctx.fillRect(x - 1.2, y + 3, 2.4, 2.4);
    }
    const slotPaint = (ctx, s) => paint(ctx, 'slot', s.x - s.w / 2 - 2, s.y - s.h / 2 - 2, s.w + 4, s.h + 4, { radius: 5, raise: -2 });
    function draw(ctx) {
      const U = u(), G = gear(); ctx.fillStyle = C.floor; ctx.fillRect(0, 0, w, h); if (!U || !G) return;
      ctx.save(); if (turned) { ctx.translate(ox + H * k, oy); ctx.rotate(Math.PI / 2); } else ctx.translate(ox, oy); ctx.scale(k, k);
      // cords behind the machine, coloured while they carry power
      U.parts.psu.forEach((p, i, all) => { const s = place('psu', i, all.length), c = G.cords[i]; if (!c) return; const R = Object.values(room.racks).find((r) => r.gear.includes(G)), F = PLANT.rack(st, R.id), on = st.feeds[c.side].on && F && F.feeds[c.side].on && F.feeds[c.side].g[c.group].on; ctx.strokeStyle = on ? C[c.side] : C.edge; ctx.globalAlpha = on ? 1 : .5; ctx.lineWidth = 9; ctx.lineCap = 'round'; ctx.beginPath(); ctx.moveTo(s.x - 6, 6); ctx.bezierCurveTo(s.x - 6, -14, s.x - 6, -20, s.x - 6, -34); ctx.stroke(); ctx.globalAlpha = 1; });
      paint(ctx, 'steel', 0, 0, W, H, { radius: 8, raise: 4 }); ctx.strokeStyle = C.edge; ctx.lineWidth = 2; round(ctx, 0, 0, W, H, 8); ctx.stroke();
      paint(ctx, 'board', 10, 214, W - 20, 232, { radius: 4 }); paint(ctx, 'board', 10, 14, 220, 192, { radius: 4 });
      ctx.strokeStyle = C.trace; ctx.lineWidth = 2; for (let i = 0; i < 7; i++) { ctx.beginPath(); ctx.moveTo(24 + i * 9, 22); ctx.lineTo(24 + i * 9, 96 + i * 7); ctx.lineTo(118, 190 - i * 2); ctx.stroke(); }
      paint(ctx, 'chip', 118, 40, 92, 18, { radius: 2 }); paint(ctx, 'chip', 118, 74, 92, 18, { radius: 2 }); paint(ctx, 'part', 136, 124, 54, 54, { radius: 3 });
      for (const cx of [108, 332]) { paint(ctx, 'chip', cx - 46, 262, 92, 132, { radius: 3 }); ctx.fillStyle = C.edge; for (let i = 0; i < 10; i++) ctx.fillRect(cx - 41 + i * 9, 268, 2.5, 120); }
      if (!o.still) { ctx.lineCap = 'round'; ctx.lineWidth = 3; for (const a of air) { const v = a.v || 0; if (v < .15 || a.y > H - 36) continue; const x = 14 + a.lane * (W - 28), y = a.y, heat = cl((420 - y) / 200, 0, 1); ctx.strokeStyle = heat < .5 ? mix(C.airCold, C.airWarm, heat * 2) : mix(C.airWarm, C.airHot, heat * 2 - 1); ctx.globalAlpha = .55 * Math.min(1, y / 60, (H - 34 - y) / 60, v); ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x, y + 14 + 20 * v); ctx.stroke(); } ctx.globalAlpha = 1; }
      const marks = [];
      for (const kind of KINDS) U.parts[kind].forEach((p, i, all) => {
        const s = place(kind, i, all.length); slotPaint(ctx, s); if (p.s === 'empty' || fly.some((f) => f.slot && f.kind === kind && f.slot.slot === i)) return; const mine = held && held.latch && held.latch.kind === kind && held.latch.slot === i, [ax, ay] = AXIS[kind];
        ctx.save(); let dx = 0, dy = 0; if (mine) { const g = Math.min(16, held.pull / k * .5); dx = ax * g; dy = ay * g; } if (shake && shake.kind === kind && shake.slot === i) dx += Math.sin(shake.t * 60) * 5 * shake.t / .35;
        ctx.translate(s.x + dx, s.y + dy); if (mine && !ax && !ay) { const z = 1 + Math.min(.08, held.pull * .003); ctx.scale(z, z); }
        const fed = kind === 'psu' && G.cords[i] ? st.feeds[G.cords[i].side].on : U.p; drawPart(ctx, kind, s.w, s.h, p.s, { off: !fed && p.s !== 'dead', spin: spin[i], angle: angle[i], blink: kind === 'disk' && (p.s === 'new' ? Math.sin(t * 9) > 0 : U.work && Math.sin(t * 13 + i * 2.1) * Math.sin(t * 5.3 + i) > .5) });
        if (api.pick && api.pick.kind === kind && api.pick.slot === i) { ctx.strokeStyle = C.ink; ctx.lineWidth = 3; round(ctx, -s.w / 2 - 3, -s.h / 2 - 3, s.w + 6, s.h + 6, 6); ctx.stroke(); } ctx.restore();
        if (p.s === 'dead' || p.s === 'warn') marks.push([toScreen(s.x, s.y - (kind === 'disk' ? 30 : 0)), p.s]);
      });
      if (held && !held.button && !held.latch) U.parts[held.kind].forEach((p, i, all) => { if (p.s !== 'empty') return; const s = place(held.kind, i, all.length); ctx.strokeStyle = C.ok; ctx.lineWidth = 4; ctx.setLineDash([9, 7]); round(ctx, s.x - s.w / 2 - 4, s.y - s.h / 2 - 4, s.w + 8, s.h + 8, 7); ctx.stroke(); ctx.setLineDash([]); });
      ctx.fillStyle = C.edge; ctx.fillRect(0, 698, W, 3); ctx.fillStyle = C.panel; ctx.beginPath(); ctx.arc(418, 710, 7.5, 0, TAU); ctx.fill(); ctx.strokeStyle = U.state === 'on' ? C.ok : U.state === 'boot' || U.state === 'restore' ? C.warn : U.on ? C.bad : C.soft; ctx.lineWidth = 3.5; ctx.beginPath(); ctx.arc(418, 710, 7.5, 0, TAU); ctx.stroke();
      ctx.restore(); for (const [[x, y], s] of marks) mark(ctx, x, y, s);
      shelf(ctx); for (const b of [...fly, ...(held && !held.button && !held.latch ? [held] : [])]) loose(ctx, b);
      if (api.note && !o.quiet) { ctx.font = `600 13px ${o.font || 'system-ui, sans-serif'}`; ctx.textAlign = 'center'; const n = ctx.measureText(api.note).width + 28, x = (w - (w >= h ? w - cells.bench.x : 0)) / 2; ctx.fillStyle = C.ink; round(ctx, x - n / 2, 10, n, 32, 16); ctx.fill(); ctx.fillStyle = C.panel; ctx.fillText(api.note, x, 31); }
    }
    function loose(ctx, b) { const [pw, ph] = SIZE[b.kind], lift = b === held ? 10 : 4; ctx.save(); ctx.translate(b.x, b.y); ctx.rotate(b.a + (turned ? Math.PI / 2 : 0)); const z = k * (b === held ? 1.06 : 1); ctx.scale(z, z); ctx.shadowColor = 'rgba(20,32,36,.35)'; ctx.shadowBlur = lift * 2; ctx.shadowOffsetY = lift; ctx.fillStyle = C.part; round(ctx, -pw / 2, -ph / 2, pw, ph, 4); ctx.fill(); ctx.shadowColor = 'transparent'; drawPart(ctx, b.kind, pw, ph, b.s, { off: true }); ctx.restore(); }
    function icon(ctx, r, kind, s, bottom) { const [pw, ph] = SIZE[kind], lie = ph > pw * 1.4, bw = lie ? ph : pw, bh = lie ? pw : ph, z = Math.min((r.w - 20) / bw, (r.h - 16 - bottom) / bh, .5); ctx.save(); ctx.translate(r.x + r.w / 2, r.y + (r.h - bottom) / 2 + 1); if (lie) ctx.rotate(-Math.PI / 2); ctx.scale(z, z); drawPart(ctx, kind, pw, ph, s, { off: true }); ctx.restore(); }
    function shelf(ctx) {
      ctx.textAlign = 'center'; ctx.textBaseline = 'alphabetic'; const font = (size, bold) => `${bold ? 600 : 400} ${size}px ${o.font || 'system-ui, sans-serif'}`;
      for (const kind of KINDS) {
        const r = cells[kind], n = st.free ? null : st.spares[kind], none = n === 0 || !u().parts[kind].length, j = shake && shake.cell === kind ? Math.sin(shake.t * 60) * 4 : 0; ctx.save(); ctx.translate(j, 0); ctx.globalAlpha = none ? .45 : 1; ctx.fillStyle = C.panel; round(ctx, r.x, r.y, r.w, r.h, 10); ctx.fill(); icon(ctx, r, kind, 'ok', 22);
        ctx.fillStyle = C.ink; ctx.font = font(12.5, true); ctx.fillText(LABEL[kind] + (n == null || r.w < 60 ? '' : ` ${n}`), r.x + r.w / 2, r.y + r.h - 9); ctx.restore();
      }
      const over = held && held.part != null && inside(cells.bin, held.px, held.py), b = cells.bin; ctx.strokeStyle = over ? C.bad : C.edge; ctx.lineWidth = over ? 2.5 : 1.5; ctx.setLineDash([5, 5]); round(ctx, b.x + 1, b.y + 1, b.w - 2, b.h - 2, 10); ctx.stroke(); ctx.setLineDash([]); ctx.fillStyle = over ? C.bad : C.soft; ctx.font = font(12.5, true); ctx.fillText('Discard', b.x + b.w / 2, b.y + b.h / 2 + 4);
      const list = shown(); for (const p of list) { if (held && held.part === p.id || fly.some((f) => f.part === p.id)) continue; const r = rect('tray', p.id); icon(ctx, r, p.kind, p.s, 0); if (p.s === 'dead' || p.s === 'warn') mark(ctx, r.x + r.w - 16, r.y + 16, p.s); }
      if (!list.length && !held) { const q = cells.bench; ctx.fillStyle = C.soft; ctx.font = font(12.5); if (q.h > 30) ctx.fillText('Pulled parts land here', q.x + q.w / 2, q.y + q.h / 2 + 4); }
      if (st.tray.length > 4) { const q = cells.bench; ctx.fillStyle = C.soft; ctx.font = font(12); ctx.textAlign = 'right'; ctx.fillText(`+${st.tray.length - 4}`, q.x + q.w - 4, q.y + 12); }
    }
    return api;
  }
  return { create, COLORS, LABEL };
})();
if (typeof module !== 'undefined') module.exports = SERVICE;

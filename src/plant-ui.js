/* Everything you see of power, cooling and breakdowns: the power room, the opened server, the airflow view,
   the air handlers on the floor, warnings on machines, and what the details card says about them. Rules are in PLANT. */
(function () {
  'use strict';
  const DC = window.DC, G = DC.plant, view = DC.view, pal = DC.pal, P = DC.paint, TAU = Math.PI * 2, PART = PLANT.NAME, cap = (s) => s[0].toUpperCase() + s.slice(1), low = (s) => s[0].toLowerCase() + s.slice(1);
  const rm = {}; let age = 9; const fresh = () => { Object.assign(rm, G.room()); age = 0; }; fresh(); // one room description, shared by both scenes
  DC.on('change', fresh); DC.on('restore', fresh); DC.on('frame', (dt) => { if ((age += dt) > 0.25) fresh(); });

  // ------------------------------------------------------------ two scenes that lay themselves out in screen pixels
  const colours = () => ({ floor: pal.ground, panel: pal.panel, edge: DC.night() ? '#66828a' : '#7f9396', soft: pal.soft, ink: pal.ink, idle: pal.line, bus: DC.night() ? '#8da9ad' : '#2f4a52', A: pal.feedA, B: pal.feedB, steel: DC.night() ? '#8fa5a9' : '#c6d1d2', chip: DC.night() ? '#92a6aa' : '#afbfc0', part: '#2f454d', partHi: '#4d6770', slot: '#0f2a31', board: '#1f5a55', trace: '#2f6f68' });
  const MATERIAL = { steel: 'steel', chip: 'steel', board: 'enamel', trace: 'enamel', slot: 'hole' };
  const look = { font: '"Familjen Grotesk", "Helvetica Neue", Arial, sans-serif', quiet: true, get still() { return !!DC.settings.calm; } };
  const options = (more) => ({ font: look.font, quiet: true, get still() { return look.still; }, st: G.st, room: rm, palette: colours(), ...more });
  function hosted(name, get, more) {
    let w = 0, h = 0, made = null;
    const lay = () => { const s = get(), i = view.inset, left = more.left ? more.left() : 0, nw = Math.max(260, view.w - i.l - i.r - 28 - left), nh = Math.max(more.tall || 240, view.h - i.t - i.b - 28); if (s && (nw !== w || nh !== h || made !== s)) { w = nw; h = nh; made = s; s.layout(w, h); } return { x: -left, y: 0, w: (w || 260) + left, h: h || 240 }; };
    DC.addScene(name, { zoom: { min: more.tall ? .7 : 1, max: 3 }, home: lay, limits: () => { const b = lay(); return view.s > 1.03 ? b : { x: b.x + b.w / 2, y: b.h / 2, w: 0, h: 0 }; }, draw(c) { const s = get(); if (s) s.draw(c); }, frame(dt) { const s = get(); if (s) { if (made !== s) lay(); s.update(dt); } }, tap(p) { const s = get(); if (s) { s.down(p.x, p.y); s.up(p.x, p.y); DC.refreshTools(); } }, ...more });
  }
  const after = (a, r) => { if (!r.ok) DC.say(PLANT.WHY[r.why]); G.sync(); };

  let power = null; const newPower = () => { power = POWER.create(options({ did: after })); };
  hosted('power', () => power, { label: 'Power', tall: 350 /* shorter than this it is drawn smaller instead */, icon: 'M13 3 5 14h6l-1 7 8-11h-6z', rect: (id) => (power ? power.rect(id) : null), badge: () => G.alerts().filter((a) => a.level < 3 && ['grid', 'generator', 'feed', 'breaker'].includes(a.on)).length, hover: () => 'pointer' });

  let server = null, opened = null;
  DC.openLid = (id, pick) => {
    const d = DC.device(id); if (!d || !d.rack) return; opened = id; DC.select(null);
    server = SERVICE.create(options({ id, paint: (c, n, x, y, w, h, q) => P.rect(c, MATERIAL[n] || 'plastic', x, y, w, h, { ...q, raise: q.raise != null ? q.raise : Math.min(w, h) > 12 ? 1.6 : 0, tint: q.tint || server.colour(n) }),
      did(a, r) { if (a.do === 'power') { const q = DC.act.power(id, a.on); if (!q.ok) DC.say(q.why); G.sync(); return; } after(a, r); if (r.why === 'no-spare') DC.openSheet('parts'); } }));
    server.pick = pick || null; DC.go('service', {}); DC.refreshTools();
  };
  // left: the tools stand on that side of a wide screen
  hosted('service', () => server, {
    label: 'Opened server', dock: false, left: () => (view.phone ? 0 : 128), parent: 'rack', rect: (id) => { if (!server) return null; const [k, n] = id.split('/'); return server.rect(k, k === 'spare' ? n : +n); }, // 'disk/3', 'spare/fan', 'bin', 'power'
    enter() { if (!server || !DC.device(opened)) setTimeout(() => DC.go('rack', {})); }, leave() { if (server) server.cancel(); },
    grab(p) { if (!server || !server.grabs(p.x, p.y)) return null; const { x, y } = p; return { start() { server.down(x, y); }, move(q) { server.move(q.x, q.y); }, up(q, stop) { if (stop) server.cancel(); else server.up(q.x, q.y); DC.refreshTools(); } }; },
    hover: (p) => (server && server.grabs(p.x, p.y) ? 'grab' : ''),
  });
  DC.on('frame', () => { if (view.name === 'service' && !(DC.device(opened) || {}).rack) DC.go('rack', {}); });
  DC.on('restore', () => { newPower(); if (server && view.name === 'service' && (DC.device(opened) || {}).rack) DC.openLid(opened); });
  DC.on('palette', () => { for (const s of [power, server]) if (s) s.recolor(colours()); }); newPower();

  const inService = (ok) => (server && view.name === 'service' && ok() ? ['service'] : []);
  DC.addTool({ id: 'lid', label: 'Close the lid', icon: 'M6 6l12 12M18 6 6 18', scenes: ['service'], word: () => 'Close the lid', run: () => { const d = DC.device(opened); DC.go('rack', { rack: d.rack }); DC.select(opened); } });
  DC.addTool({ id: 'swap', label: 'Swap the selected part', icon: 'M4 8h13l-3-3M20 16H7l3 3', get scenes() { return inService(() => server.pick); }, word: () => `Swap ${PART[server.pick.kind]} ${server.pick.slot + 1}`, run() { const q = server.pick, r = server.swap(q.kind, q.slot); if (r.ok) DC.say(`${cap(PART[q.kind])} ${q.slot + 1} swapped.`); } });
  DC.addTool({ id: 'backup', label: 'Restore the backup', icon: 'M4 12a8 8 0 1 0 3-6.2M4 4v5h5M12 8v5l3 2', get scenes() { return inService(() => (PLANT.unit(G.st, opened) || {}).lost); }, word: () => 'Restore backup', run() { const r = G.act({ do: 'restore', target: opened }); DC.say(r.ok ? 'Restoring the backup. This takes a while.' : r.why); } });
  DC.addTool({ id: 'spares', label: 'Order spare parts', icon: 'M4 8l8-4 8 4v9l-8 4-8-4zM4 8l8 4 8-4M12 12v9', scenes: ['service'], word: () => 'Order spares', run: () => DC.openSheet('parts') });

  const ABOUT = { disk: 'Holds data. Comes out while the server runs.', fan: 'Pulls cold air through a server. Comes out while it runs.', psu: 'Turns mains power into what the server needs. Comes out while it runs.', dimm: 'Swap it with the server switched off.' };
  DC.addSheet('parts', { label: 'Spare parts', dock: false, render(b) {
    const S = G.st; b.append(DC.el('ul', { class: 'deals' }, PLANT.KINDS.map((k) => { const due = S.orders.filter((o) => o.kind === k).reduce((n, o) => n + o.count, 0); return DC.el('li', {}, DC.el('strong', {}, cap(PART[k])), DC.el('span', {}, ABOUT[k]), DC.el('small', {}, `${S.free ? 'Plenty' : S.spares[k]} in stock${due ? `, ${due} on the way` : ''}`), DC.el('div', {}, DC.button(DC.rules.money ? `Order one for ${DC.euro(G.price[k])}` : 'Order one', () => { const r = DC.act.orderPart(k); DC.say(r.ok ? `${cap(PART[k])} ordered.` : r.why); DC.redrawSheet(); }, { id: 'part-' + k }))); })));
  } });

  // ------------------------------------------------------------ the air handlers, standing in the room
  const turn = {};
  const stand = (c0) => ({ id: c0.id, name: `Air handler ${c0.id.slice(1)}`, about: 'Takes in warm air at the top, cools it and pushes it under the raised floor. It comes up again through the vent tiles.', x: c0.x, y: c0.y, w: G.size.w, h: G.size.h,
    facts() { const C = G.st.coolers[c0.id]; return C && [['State', C.off ? 'switched off' : C.fan ? 'fan stopped' : C.comp ? 'blowing warm air' : C.run ? 'running' : 'starting', C.off || C.fan || C.comp], ['Airflow', `${(Math.round(C.flow / 100) * 100).toLocaleString('en-GB')} m³ an hour`], ['Filter', `${Math.round(C.clog * 100)}% clogged`, C.clog >= 0.5]]; },
    buttons() { const C = G.st.coolers[c0.id]; if (C && DC.rules.oneStep && (C.fan || C.comp || C.clog >= 0.1)) return [DC.button('Fix it', () => fix(c0.id), { main: true, id: 'fix' })]; return C ? power.about('cooler/' + c0.id).acts.map((a, i) => DC.button(a.label, () => { const r = G.act(a.act); if (!r.ok) DC.say(r.why); }, { main: !i, id: a.act.do })) : []; },
    draw(c) {
      const C = G.st.coolers[c0.id] || { run: 0, flow: 0, clog: 0 }, { x, y, w, h } = this, cx = x + w / 2, bad = C.off || C.fan || C.comp; P.shadow(c, x, y, w, h, { height: 0.1, radius: 0.04 }); P.rect(c, 'enamel', x, y, w, h, { radius: 0.035, tint: DC.look.thing(c0.id) || pal.face, raise: 0.02 });
      P.rect(c, 'hole', x + 0.09, y + 0.1, w - 0.18, 0.4, { radius: 0.03, tint: pal.steelDark, raise: -0.01 }); c.fillStyle = pal.steel; for (let i = 0; i < 11; i++) c.fillRect(x + 0.115 + i * 0.045, y + 0.12, 0.016, 0.36); DC.dust.draw(c, c0.id, C.clog, x + 0.09, y + 0.1, w - 0.18, 0.4);
      c.fillStyle = pal.steelDark; c.beginPath(); c.arc(cx, y + 0.84, 0.26, 0, TAU); c.fill(); c.save(); c.translate(cx, y + 0.84); c.rotate(turn[c0.id] ? turn[c0.id].a : 0); c.fillStyle = C.run && !bad ? '#7cc3d6' : pal.steel; for (let i = 0; i < 5; i++) { c.rotate(TAU / 5); c.beginPath(); c.moveTo(0.05, -0.03); c.quadraticCurveTo(0.15, -0.13, 0.23, -0.03); c.quadraticCurveTo(0.14, 0.01, 0.05, 0.05); c.fill(); } c.restore();
      c.fillStyle = bad ? pal.warn : C.run ? pal.live : pal.off; c.beginPath(); c.arc(x + w - 0.1, y + h - 0.09, 0.03, 0, TAU); c.fill(); DC.text(c, `Air ${c0.id.slice(1)}`, x + 0.09, y + h - 0.09, 0.12, { weight: 600, fill: DC.look.thing(c0.id) ? DC.look.on(DC.look.thing(c0.id)) : '#14343c' });
      if (DC.selected === c0.id) { c.strokeStyle = pal.violet; c.lineWidth = 0.03; c.beginPath(); c.roundRect(x - 0.04, y - 0.04, w + 0.08, h + 0.08, 0.06); c.stroke(); }
    } });
  /* they can be bought, moved and sold: src/space.js. 'stand' lets other files add to the new ones */
  function standAll() { const old = DC.fixtures.filter((f) => !f.cooler), now = G.coolers.map((c) => ({ ...stand(c), cooler: true })); DC.fixtures.splice(0, DC.fixtures.length, ...old, ...now); DC.emit('stand', now); }
  DC.on('space', standAll); standAll();
  DC.on('frame', (dt) => { for (const c of G.coolers) { const C = G.st.coolers[c.id], v = turn[c.id] || (turn[c.id] = { v: 0, a: 0 }), to = C && !DC.settings.calm ? C.flow / 7500 * 8 : 0; v.v += (to - v.v) * (1 - Math.exp(-dt / 1.5)); v.a = (v.a + v.v * dt) % TAU; } });
  const mains = DC.fixtures.find((f) => f.id === 'mains'); if (mains) mains.buttons = () => [DC.button('See the power room', () => DC.go('power', {}), { main: true })];

  // ------------------------------------------------------------ airflow over the floor plan, off until asked for
  const air = AIR.create(), sheet = document.createElement('canvas'), LEVELS = [22, 25, 28, 31, 34, 37, 40], RAMP = [[18, 47, 124, 173], [23, 112, 178, 205], [27, 232, 226, 200], [32, 240, 178, 112], [40, 219, 96, 40]]; let showAir = false, setAge = 9, lines = [], lineAge = 9; const dots = Array.from({ length: 34 }, () => ({ life: 0, trail: [] }));
  const heat = (t) => { let i = 0; while (i < RAMP.length - 2 && t > RAMP[i + 1][0]) i++; const a = RAMP[i], b = RAMP[i + 1], f = Math.max(0, Math.min(1, (t - a[0]) / (b[0] - a[0]))); return [1, 2, 3].map((k) => a[k] + (b[k] - a[k]) * f); };
  function describe() {
    const st = G.st, on = G.coolers.filter((c) => st.coolers[c.id] && st.coolers[c.id].flow > 0), T = DC.ROOM.tile;
    air.set({ w: DC.ROOM.w, h: DC.ROOM.h, cold: st.cold ?? 22, vents: on.length ? Object.keys(DC.state.vents).map((k) => { const [x, y] = k.split(',').map(Number); return { x: (x + 0.5) * T, y: (y + 0.5) * T }; }) : [], returns: on.map((c) => ({ x: c.x + G.size.w / 2, y: c.y + 0.3, q: 1 })),
      inlets: DC.state.racks.map((r) => ({ x: r.x + 0.4, y: r.facing === 'down' ? r.y + 1.3 : r.y - 0.1, q: pull(r) })), exhausts: DC.state.racks.map((r) => ({ x: r.x + 0.4, y: r.facing === 'down' ? r.y - 0.12 : r.y + 1.32, q: pull(r), t: ((st.racks[r.id] || {}).top || 22) + 13 })) });
  }
  const pull = (r) => { const R = G.st.racks[r.id]; return R && R.kw > 0.01 ? 0.25 + Math.min(1.5, R.kw / 4) : 0; };
  function moveDots(dt) {
    const from = [...Object.keys(DC.state.vents).map((k) => k.split(',').map((n) => (+n + 0.5) * DC.ROOM.tile)), ...DC.state.racks.filter((r) => pull(r)).map((r) => [r.x + 0.4, r.facing === 'down' ? r.y - 0.15 : r.y + 1.35])];
    for (const d of dots) {
      if ((d.life -= dt) <= 0) { if (!from.length) { d.trail.length = 0; continue; } const [x, y] = from[Math.floor(Math.random() * from.length)]; d.x = x + (Math.random() - 0.5) * 0.5; d.y = y + (Math.random() - 0.5) * 0.4; d.life = 2 + Math.random() * 4; d.trail = []; }
      const [u, v] = air.flow(d.x, d.y); d.x += u * dt * 1.6; d.y += v * dt * 1.6; d.trail.push(d.x, d.y); if (d.trail.length > 36) d.trail.splice(0, 2); if (d.x < 0.02 || d.y < 0.02 || d.x > DC.ROOM.w - 0.02 || d.y > DC.ROOM.h - 0.02 || Math.hypot(u, v) < 0.004) d.life = 0;
    }
  }
  DC.on('frame', (dt) => { if (!showAir || view.name !== 'room') return; if ((setAge += dt) > 0.5) { setAge = 0; describe(); } air.step(dt * (DC.state.speed ? 1.6 : 0)); if (!DC.settings.calm && DC.state.speed) moveDots(dt); if ((lineAge += dt) > 0.12) { lineAge = 0; lines = LEVELS.map((l) => [l, air.contour(l)]); wash(); } });
  function wash() { if (sheet.width !== air.nx) { sheet.width = air.nx; sheet.height = air.ny; } const g = sheet.getContext('2d'), im = g.createImageData(air.nx, air.ny); air.t.forEach((t, i) => { const [r, q, b] = heat(t); im.data[i * 4] = r; im.data[i * 4 + 1] = q; im.data[i * 4 + 2] = b; im.data[i * 4 + 3] = 255; }); g.putImageData(im, 0, 0); }
  DC.addLayer('room', (c) => {
    if (!showAir || !air.nx) return; const R = DC.ROOM; c.save(); c.beginPath(); c.rect(0, 0, R.w, R.h); for (const r of DC.state.racks) c.rect(r.x, r.y, DC.RACK.w, DC.RACK.d); for (const k of G.coolers) c.rect(k.x, k.y, G.size.w, G.size.h); c.clip('evenodd'); // leave the equipment itself uncoloured
    c.globalAlpha = 0.5; c.imageSmoothingEnabled = true; c.drawImage(sheet, 0, 0, R.w, R.h); c.globalAlpha = 0.9; c.lineCap = 'round'; for (const [l, seg] of lines) { const [r, q, b] = heat(l + (l < 28 ? -3 : 5)); c.strokeStyle = `rgb(${r * 0.82 | 0},${q * 0.82 | 0},${b * 0.82 | 0})`; c.lineWidth = 1.3 / view.s; c.beginPath(); for (let i = 0; i < seg.length; i += 4) { c.moveTo(seg[i], seg[i + 1]); c.lineTo(seg[i + 2], seg[i + 3]); } c.stroke(); }
    c.strokeStyle = DC.night() ? '#e3efed' : '#ffffff'; c.lineWidth = 2.2 / view.s; c.lineJoin = 'round'; for (const d of dots) { const t = d.trail; if (t.length < 6) continue; c.globalAlpha = 0.75 * Math.min(1, d.life); c.beginPath(); c.moveTo(t[0], t[1]); for (let i = 2; i < t.length; i += 2) c.lineTo(t[i], t[i + 1]); c.stroke(); } c.restore();
    for (const r of DC.state.racks) { const S = G.st.racks[r.id]; if (!S || !S.kw) continue; const down = r.facing === 'down', y = down ? r.y + DC.RACK.d + 0.13 : r.y - 0.13; c.fillStyle = pal.panel; c.beginPath(); c.roundRect(r.x + 0.16, y - 0.1, 0.48, 0.2, 0.1); c.fill(); DC.text(c, `${Math.round(S.top)}°C`, r.x + 0.4, y + 0.005, 0.13, { align: 'center', weight: 600, fill: S.top > 30 ? '#c2501a' : pal.ink }); }
  });
  DC.addTool({ id: 'air', label: 'Show airflow and heat', icon: 'M3 8h11a3 3 0 1 0-3-3M3 12h16a3 3 0 1 1-3 3M3 16h8a2.5 2.5 0 1 1-2.5 2.5', scenes: ['room'], word: () => (showAir ? 'Hide airflow' : 'Airflow'), pressed: () => showAir, run: () => { showAir = !showAir; if (showAir) { describe(); if (!air.warm) { for (let i = 0; i < 300; i++) air.step(0.1); air.warm = true; } lineAge = setAge = 9; } } });

  // ------------------------------------------------------------ warnings on the machines themselves
  let list = [], listAge = 9; const alarms = () => list; DC.on('frame', (dt) => { if ((listAge += dt) > 0.3) { listAge = 0; list = G.alerts(); } }); DC.on('restore', () => { listAge = 9; });
  DC.addLayer('rack', (c) => {
    const seen = new Set(); for (const a of alarms()) {
      if (a.on !== 'machine' || seen.has(a.target)) continue; seen.add(a.target); const d = DC.device(a.target); if (!d || d.rack !== DC.scenes.rack.rack) continue; const b = DC.scenes.rack.rect(d.id); if (!b) continue; const r = Math.min(b.h * 0.42, Math.max(8, 9 / view.s)), x = b.x + b.w - 16 - r * 1.6, y = b.y + b.h / 2;
      c.fillStyle = a.level === 1 ? '#c93a35' : a.level === 2 ? pal.warn : pal.panel; c.strokeStyle = a.level === 3 ? pal.warn : '#fff'; c.lineWidth = r * 0.16; c.beginPath(); if (a.level === 1) c.arc(x, y, r, 0, TAU); else { c.moveTo(x, y - r); c.lineTo(x + r * 1.05, y + r * 0.8); c.lineTo(x - r * 1.05, y + r * 0.8); c.closePath(); } c.fill(); c.stroke(); c.fillStyle = a.level === 3 ? '#8a4a08' : '#fff'; c.fillRect(x - r * 0.11, y - r * 0.42, r * 0.22, r * 0.62); c.fillRect(x - r * 0.11, y + r * 0.36, r * 0.22, r * 0.22);
    }
  });

  // ------------------------------------------------------------ details card
  const card = DC.panelFor;
  DC.panelFor = (id) => {
    const p = card(id); if (!p || !id) return p; const r = DC.rack(id), d = DC.device(id), S = r && G.st.racks[id];
    if (S && p.facts) {
      const rr = rm.racks.find((x) => x.id === id), f = rr && PLANT.forecast(G.st, rm, id); p.facts.push(['Air at the front', `${Math.round(S.bottom)}°C low, ${Math.round(S.top)}°C high`, S.top > 30]); if (rr && !rr.tiles) p.facts.push(['Vent tiles in front', 'none', true]); if (rr && rr.breath > 0.05) p.facts.push(['Exhaust from another rack', 'blows into the front', true]);
      if (DC.rules.breakers !== false && (S.seq || DC.inRack(id).filter((x) => x.on && DC.kind(x).max).length > PLANT.together(rr && rr.amps))) { // only where it can matter
        const shut = ['A', 'B'].filter((s) => S.feeds[s].g[0].surge && !S.feeds[s].g[0].on); p.facts.push(['When power returns', S.seq ? 'one by one' : 'all start at once', !!shut.length && !S.seq]);
        if (S.seq && shut.length) p.buttons.unshift(DC.button('Reset the breakers', () => { for (const s of shut) { const r = G.act({ do: 'reset-breaker', target: `${id}/${s}/0` }); if (!r.ok) DC.say(r.why); } DC.refresh(); }, { main: true, id: 'reset-rack' }));
        if (shut.length) for (const b of p.buttons) if (b.dataset.act !== 'reset-rack') b.classList.remove('main');
        p.buttons[shut.length && !S.seq ? 'unshift' : 'push'](DC.button(S.seq ? 'Start all at once' : 'Start one by one', () => { G.act({ do: 'sequence', target: id, on: !S.seq }); DC.refresh(); }, { main: !!shut.length && !S.seq, id: 'sequence' }));
      }
      if (f && S.kw > 0 && !DC.withoutFeed) p.facts.push(['If one feed fails', f.single.length ? `${f.single.length === 1 ? (DC.device(f.single[0]) || {}).name : f.single.length + ' machines'} would stop` : Number.isFinite(f.seconds) ? `breaker ${f.where.side} opens in ${Math.max(1, Math.round(f.seconds))} seconds` : 'nothing stops', !!f.single.length || Number.isFinite(f.seconds)]);
    }
    const u = d && PLANT.unit(G.st, id); if (u && d.rack && DC.kind(d).max) {
      const all = alarms().filter((a) => a.target === id && a.title !== 'No power'); if (u.kw > 0) p.facts.push(['Air going in', `${Math.round(u.temp)}°C`, u.temp > 32]);
      if (DC.rules.oneStep && all.some((a) => a.kind || a.title === 'Data lost')) p.buttons.unshift(DC.button('Fix it', () => fix(id), { main: true, id: 'fix' }));
      p.buttons.splice(Math.min(1, p.buttons.length), 0, DC.button('Open the lid', () => DC.openLid(id, first(all)), { main: !!all.length && !DC.rules.oneStep, id: 'lid' }));
    }
    return p;
  };
  const fix = (id) => { const r = G.act({ do: 'fix', target: id }); DC.say(!r.ok ? r.why : r.left ? `${r.left} part${r.left > 1 ? 's' : ''} still to do. Order spares first.` : 'Fixed.'); if (r.why === PLANT.WHY['no-spare'] || r.left) DC.openSheet('parts'); };
  DC.addPanelPart((id) => { const all = alarms().filter((a) => a.on === 'machine' && a.target === id && a.title !== 'No power').slice(0, 4); return all.length ? DC.el('ul', { class: 'ports' }, all.map((a) => DC.el('li', {}, DC.el('i', { style: `background:${a.level === 1 ? '#c93a35' : pal.warn}` }), DC.el('span', {}, a.title, DC.el('small', {}, DC.rules.oneStep && a.kind ? null : a.fix))))) : null; });
  const first = (all) => { const a = all.find((x) => x.kind); return a ? { kind: a.kind, slot: a.slot } : null; };

  // ------------------------------------------------------------ the one-line hint and short messages
  const hint = DC.hint, named = (a) => (a.on === 'machine' || a.on === 'breaker' ? `${a.on === 'breaker' ? (DC.rack(a.rack) || {}).name : a.name}: ${low(a.title)}.` : a.on === 'rack' ? `${a.name} is getting warm at the top.` : `${a.title}.`);
  DC.showAlert = (a) => {
    if (a.surge) { DC.focus(a.rack); return; }
    if (a.on === 'machine') { if (a.kind || a.id.endsWith('lost') || a.id.endsWith('halt')) DC.openLid(a.target, first([a])); else DC.focus(a.target); return; }
    if (a.on === 'cooler') { DC.go('room', {}); DC.select(a.target); return; } if (a.on === 'rack') { DC.focus(a.target); return; } if (a.on === 'room') { DC.go('room', {}); return; }
    DC.go('power', {}); power.pick = a.on === 'grid' ? 'grid' : a.on === 'generator' ? 'gen/' + a.target : a.on === 'feed' ? 'feed/' + a.target : null;
  };
  DC.hint = () => {
    const a = alarms().find((x) => x.level < 3 && !(view.name === 'service' && x.target === opened)); if (!a) return view.name === 'service' ? null : hint(); const there = (a.on === 'cooler' && DC.selected === a.target) || (view.name === 'power' && ['grid', 'generator', 'feed', 'breaker'].includes(a.on));
    return { text: named(a), label: there ? null : 'Show it', run: () => DC.showAlert(a) };
  };
  const who = (id) => (DC.device(id) || {}).name || 'A machine';
  const TELL = { 'grid-lost': () => 'Power cut. The batteries are carrying the room.', 'generator-on': (e) => (e.target === '0' || G.st.gens[0].state !== 'on' ? 'A generator is running and has taken over.' : null), 'grid-back': () => 'Grid power is back.', 'battery-empty': (e) => `The batteries on feed ${e.target} are empty.`, 'generator-stuck': (e) => `Generator ${+e.target + 1} did not start.`, 'data-lost': (e) => `${who(e.target)} lost its data.`, 'machine-overheated': (e) => `${who(e.target)} shut itself down, it got too hot.`, rebuilt: (e) => `${who(e.target)} has rebuilt its disks.`, restored: (e) => `${who(e.target)} has its data back.`, delivered: (e) => `Spare part delivered: ${PART[e.target]}.`, 'part-dead': (e) => (view.name === 'service' && e.target === opened ? `${cap(PART[e.kind])} ${e.slot + 1} failed.` : null) };
  DC.on('plant', (e) => { const f = TELL[e.type], s = f && f(e); if (s) DC.say(s); if (e.type === 'delivered') DC.redrawSheet(); });

  // ------------------------------------------------------------ how the GPU server looks
  const box = DC.driveBox; DC.driveBox = (kind, i) => (kind === 'gpu' ? { x: 24, y: 7 + i * 38, w: 74, h: 36 } : box(kind, i));
  DC.art.gpu = { rear: (c, k) => DC.art.storage.rear(c, k), lights(c, d, face, t) { DC.art.storage.lights(c, d, face, t); if (face !== 'front' || !DC.running(d)) return; for (let i = 0; i < 4; i++) { c.globalAlpha = 0.65 + 0.35 * Math.sin(t * 1.7 + i * 1.3); c.fillStyle = pal.live; c.beginPath(); c.roundRect(118 + i * 82, 76.5, 62, 2.4, 1.2); c.fill(); } c.globalAlpha = 1; },
    front(c, k) { const h = k.u * DC.U; P.rect(c, 'enamel', 0, 0.5, DC.W, h - 1, { radius: 1.5, raise: 1.4, tint: pal.steelDark }); for (const x of [0, DC.W - 16]) P.rect(c, 'steel', x, 0.5, 16, h - 1, { radius: 1, raise: 1 }); for (let i = 0; i < k.drives; i++) { const b = DC.driveBox('gpu', i); P.rect(c, 'plastic', b.x, b.y, b.w, b.h, { radius: 1.6, tint: '#33505a', raise: 1.2 }); P.rect(c, 'plastic', b.x + 4, b.y + 4, 10, b.h - 8, { radius: 2, tint: '#5f7d85', raise: 0.8 }); }
      for (let i = 0; i < 4; i++) { const x = 110 + i * 82; P.rect(c, 'plastic', x, 7, 78, h - 14, { radius: 4, tint: '#22383f', raise: 1.2 }); c.fillStyle = pal.hole; c.beginPath(); for (let j = 0; j < 9; j++) c.roundRect(x + 8 + j * 7.2, 14, 3.8, 54, 1.9); c.fill(); } P.rect(c, 'plastic', DC.W - 12.5, h / 2 - 5, 9, 10, { radius: 4.5, tint: '#e8efee', raise: 1 }); } };
})();

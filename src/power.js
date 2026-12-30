/* POWER: the power room. Grid and generators on one end, racks on the other, batteries and air handlers in between,
   with every rack's two breakers below. All rules live in PLANT. Canvas 2D, no page access; same calls as SERVICE.

   const s = POWER.create({ st, room, did(action, result), palette, still, quiet })
   price(action) gives the words for what it costs, act(action) carries it out; without them all is free
   s.layout(w, h)  s.update(seconds)  s.draw(ctx)  s.down(x, y)  s.up(x, y)
   s.rect('button/0' | 'grid' | 'gen/0' | 'feed/A' | 'cooler/c1' | 'racks' | 'breaker/r1/A' | 'next' | 'prev')
   s.shown()     racks on this page of breakers       s.pick     the selected device, or null       s.buttons()     what can be done to it */
const POWER = (() => {
  const COLORS = { floor: '#e6eaea', panel: '#f5f7f7', steel: '#c9d0d2', edge: '#7f8b90', part: '#3a454a', slot: '#17332f', ink: '#1c282c', soft: '#5d6b70', idle: '#b3bdc0', bus: '#3a454a', A: '#2f70b7', B: '#8d5a9e', ok: '#2f9566', warn: '#d99a1c', bad: '#c93a35', air: '#7fb4d8', dust: '#a58a5e' };
  const SIDES = ['A', 'B'], TAU = Math.PI * 2, cl = (v, a, b) => Math.max(a, Math.min(b, v));
  const inside = (r, x, y) => r && x >= r.x && y >= r.y && x <= r.x + r.w && y <= r.y + r.h;
  const span = (s) => (s >= 5400 ? `${Math.round(s / 3600)} hours` : s >= 600 ? `${Math.round(s / 60)} minutes` : s >= 60 ? `${Math.floor(Math.round(s) / 60)} min ${Math.round(s) % 60} s` : `${Math.max(0, Math.round(s))} seconds`);
  const kw = (v) => (v >= 100 ? Math.round(v) : v.toFixed(1)) + ' kW';

  function create(o) {
    const { st, room } = o, C = { ...COLORS, ...o.palette }, did = o.did || (() => {}), font = (size, bold) => `${bold ? 600 : 400} ${size}px ${o.font || 'system-ui, sans-serif'}`;
    let w = 0, h = 0, flat = true, R = {}, panel = {}, bus = null, press = null, noteT = 0, alarm = {}, scan = 0, t = 0; const lev = {}, spin = {}, run = {}; let page = 0;
    const fitN = () => Math.max(1, Math.min(8, Math.floor((panel.w - 20) / 62))), pages = () => Math.max(1, Math.ceil(room.racks.length / fitN())), onPage = () => (w ? room.racks.slice(page * fitN(), (page + 1) * fitN()) : []);

    // ------------------------------------------------------------ layout
    function layout(nw, nh) {
      w = nw; h = nh; R = {}; const pad = Math.min(20, w * .032), g = Math.min(16, w * .025), low = h < 480 && w > h, ph = cl(h * .34, 196, 250);
      panel = low ? { x: w - pad - 316, y: pad, w: 316, h: h - pad * 2 } : { x: pad, y: h - pad - ph, w: w - pad * 2, h: ph }; if (!low && panel.w > 760) { panel.x += (panel.w - 760) / 2; panel.w = 760; }
      const D = { x: pad, y: pad, w: (low ? panel.x : w) - pad * 2 + (low ? pad - g : 0), h: (low ? h - pad : panel.y - g) - pad }; flat = D.w >= D.h * .95;
      if (flat && D.w > 1000) { D.x += (D.w - 1000) / 2; D.w = 1000; }
      // a and b run along and across the current, so one plan serves both ways round
      const L = flat ? D.w : D.h, B = flat ? D.h : D.w, put = (id, a, b, la, lb) => { R[id] = flat ? { x: D.x + a, y: D.y + b, w: la, h: lb } : { x: D.x + b, y: D.y + a, w: lb, h: la }; };
      const src = L * (flat ? .22 : .29), at = src + L * .06, rest = L - at - L * .03, n = room.coolers.length, sb = (B - g * 2) / 3; ['grid', 'gen/0', 'gen/1'].forEach((id, i) => put(id, 0, i * (sb + g), src, sb));
      bus = { a: at, b0: Math.min(sb, (((n ? (flat ? .62 : .52) * B - g / 2 : B) - g) / 2)) / 2, b1: B - sb / 2, D }; const x = at + L * .03 , top = n ? (flat ? .62 : .52) * B - g / 2 : B, fb = (top - g) / 2, fl = rest * .5 - g; SIDES.forEach((s, i) => put('feed/' + s, x, i * (fb + g), fl, fb)); put('racks', x + rest * .5 + g / 2, 0, rest * .5 - g / 2, top);
      if (n) { const area = B - top - g, cols = flat ? n > 6 ? Math.ceil(n / 2) : n : (n < 4 ? n : Math.ceil(n / 2)), rows = Math.ceil(n / cols), a = (rest - g * (cols - 1)) / cols, b = (area - g * (rows - 1)) / rows; room.coolers.forEach((c, i) => put('cooler/' + c.id, x + (i % cols) * (a + g), top + g + Math.floor(i / cols) * (b + g), a, b)); }
            R.prev = { x: panel.x + panel.w - 88, y: panel.y, w: 44, h: 42 }; R.next = { x: panel.x + panel.w - 44, y: panel.y, w: 44, h: 42 };
    }
    const nodes = () => ['grid', 'gen/0', 'gen/1', 'feed/A', 'feed/B', 'racks', ...room.coolers.map((c) => 'cooler/' + c.id)];
    const rect = (id) => {
      if (id.startsWith('button/')) return buttons()[id.slice(7)] || null;
      if ((id === 'next' || id === 'prev') && pages() < 2) return null; if (!id.startsWith('breaker/')) return R[id] || null;
      const [, rack, s] = id.split('/'), i = onPage().findIndex((r) => r.id === rack); if (i < 0) return null; const cw = Math.min(104, (panel.w - 20) / fitN()), rh = (panel.h - 68) / 2; return { x: panel.x + 20 + i * cw, y: panel.y + 62 + (s === 'B' ? rh + 6 : 0), w: cw - 4, h: rh };
    };

    // ------------------------------------------------------------ what a device is, says and lets you do
    function about(id) {
      const [kind, key] = id.split('/'), a = alarm[id]; let name = '', text = '', acts = [];
      if (kind === 'grid') { name = 'Grid'; text = st.grid.up ? `Supplying ${kw(st.kw)} to the machines.` : 'No power is coming in from the street.'; }
      else if (kind === 'gen') { const e = st.gens[key], price = (d) => (o.price && o.price({ do: d, target: key })) || ''; name = `Generator ${+key + 1}`; if (e.state === 'none') return { name: 'Room for a generator', text: `It takes over when the grid fails, and carries ${PLANT.GEN_KW} kW. This room asks for ${kw(PLANT.ask(st))}.`, acts: [{ label: price('buy-generator') ? `Buy for ${price('buy-generator')}` : 'Place a generator', act: { do: 'buy-generator', target: key } }] }; text = `${{ idle: 'Ready', crank: 'Starting', on: 'Running', stuck: 'Did not start' }[e.state]}. The tank is ${Math.round(e.fuel * 100)}% full.${e.kw ? ` It carries ${e.kw} kW.` : ''}`; if (e.bad) acts.push(['Fit new starter', 'repair-generator']); else if (!st.grid.up && (e.state === 'stuck' || e.state === 'idle')) acts.push(['Start by hand', 'start-generator']); if (e.fuel < .9) acts.push(['Refuel', 'refuel']); if (e.kw && st.grid.up) acts.push([price('sell-generator') ? `Sell for ${price('sell-generator')}` : 'Take it away', 'sell-generator']); }
      else if (kind === 'feed') { const f = st.feeds[key]; name = `Feed ${key}`; text = `Batteries ${Math.round(f.batt * 100)}% charged, enough for ${span(f.left)} at this load.${f.next ? ` The next size lasts ${span(f.next)}.` : ''}`; if (f.bad) acts.push(['Replace power module', 'repair-ups']); if (f.health < .9) acts.push(['Replace batteries', 'replace-battery']); if (f.next && st.bus) { const p = o.price && o.price({ do: 'buy-battery', target: key }); acts.push([p ? `Bigger batteries, ${p}` : 'Bigger batteries', 'buy-battery']); } }
      else if (kind === 'cooler') { const c = st.coolers[key]; name = `Air handler ${room.coolers.findIndex((x) => x.id === key) + 1}`; if (!c) return { name, text: '', acts }; text = c.off ? 'Switched off, safe to open.' : c.run ? `Moving ${Math.round(c.flow / 100) * 100} m³ of air an hour. The filter is ${Math.round(c.clog * 100)}% clogged.` : 'Waiting for the compressor to settle before it starts.'; acts.push(c.off ? ['Switch on', 'power', { on: true }] : ['Switch off', 'power', { on: false }]); if (c.fan) acts.push(['Replace belt', 'repair-cooler']); else if (c.comp) acts.push(['Repair compressor', 'repair-cooler']); if (c.clog > .1) acts.push(['Clean filter', 'clean-filter']); }
      if (a) text = `${a.title}. ${a.fix}`; return { name, text, acts: acts.map(([label, act, more]) => ({ label, act: { do: act, target: key, ...more } })) };
    }
    function buttons() {
      if (!api.pick) return []; const out = []; let x = panel.x, y = panel.y + 92; const acts = about(api.pick).acts;
      for (const b of acts) { const bw = Math.min(panel.w, b.label.length * 7.6 + 32); if (x > panel.x && x + bw > panel.x + panel.w) { x = panel.x; y += 50; } out.push({ ...b, x, y, w: bw, h: 44 }); x += bw + 8; } return out;
    }
    const act = (a) => { const r = o.act ? o.act(a) : PLANT.act(st, room, a); api.note = r.ok ? '' : PLANT.WHY[r.why] || r.why; noteT = 2.6; did(a, r); scan = 0; return r; };
    const lever = (r, s) => { const k = `${r}/${s}`; return lev[k] || (lev[k] = { x: isOn(r, s) ? 1 : 0, v: 0 }); };
    const isOn = (r, s) => { const F = st.racks[r] && st.racks[r].feeds[s]; return !F || F.g[0].on; };
    const api = {
      recolor: (p) => { Object.assign(C, p); },
      shown: () => onPage().map((r) => r.id), pick: null, note: '', layout, update, draw, rect, nodes, buttons, about, lever: (r, s) => lever(r, s).x,
      down(x, y) { press = hit(x, y); return !!press; }, move() {}, cancel() { press = null; },
      up(x, y) {
        const p = press; press = null; if (!p || hit(x, y) !== p) return;
        if (p.startsWith('button/')) { const b = buttons().find((q) => 'button/' + q.label === p); if (b) act(b.act); return; } if (p === 'close') { api.pick = null; return; }
        if (p === 'next' || p === 'prev') { page = (page + (p === 'next' ? 1 : pages() - 1)) % pages(); return; }
        if (p.startsWith('breaker/')) { const [, r0, s] = p.split('/'), on = isOn(r0, s), l = lever(r0, s), r = act({ do: on ? 'open-breaker' : 'reset-breaker', target: `${r0}/${s}/0` }); if (!r.ok) l.v = 16; return; }
        api.pick = p === 'racks' || api.pick === p ? null : p;
      },
    };
    function hit(x, y) {
      if (api.pick) { const b = buttons().find((q) => inside(q, x, y)); if (b) return 'button/' + b.label; if (inside(R.next, x, y)) return 'close'; }
      else { for (const r of onPage()) for (const s of SIDES) if (inside(rect(`breaker/${r.id}/${s}`), x, y)) return `breaker/${r.id}/${s}`; for (const p of ['prev', 'next']) if (inside(rect(p), x, y)) return p; }
      return nodes().find((id) => inside(R[id], x, y)) || null;
    }

    // ------------------------------------------------------------ motion
    let shape = '';
    function update(dt) {
      t += dt; if ((noteT -= dt) <= 0) api.note = ''; if (w && page >= pages()) page = pages() - 1;
      const now = room.coolers.map((c) => c.id).join(); if (now !== shape) { shape = now; if (w) layout(w, h); if (api.pick && !nodes().includes(api.pick)) api.pick = null; }
      if ((scan -= dt) <= 0) { scan = .25; alarm = {}; for (const a of PLANT.alerts(st, room)) { const id = a.target === 'grid' ? 'grid' : /^(gen|fuel)\d/.test(a.id) ? 'gen/' + a.target : /^(ups|batt)[AB]$/.test(a.id) ? 'feed/' + a.target : st.coolers[a.target] ? 'cooler/' + a.target : null; if (id && !alarm[id]) alarm[id] = a; } }
      for (const r of onPage()) for (const s of SIDES) { const l = lever(r.id, s), to = isOn(r.id, s) ? 1 : 0, n = Math.max(1, Math.ceil(Math.min(dt, .5) / .008)), q = Math.min(dt, .5) / n; for (let i = 0; i < n; i++) { l.v += ((to - l.x) * 900 - l.v * 34) * q; l.x += l.v * q; if (l.x > 1.06) { l.x = 1.06; l.v *= -.3; } if (l.x < -.06) { l.x = -.06; l.v *= -.3; } } } // a sprung lever that knocks against its stops
      for (const c of room.coolers) { const v = spin[c.id] || (spin[c.id] = { v: 0, a: 0 }), S = st.coolers[c.id], to = S && S.flow ? S.flow / 7500 * 9 : 0; v.v += (to - v.v) * (1 - Math.exp(-dt / 1.6)); v.a = (v.a + v.v * dt) % TAU; }
    }

    // ------------------------------------------------------------ drawing
    const round = (ctx, x, y, a, b, r) => { ctx.beginPath(); ctx.roundRect(x, y, a, b, Math.min(r, a / 2, b / 2)); };
    const P = (a, b) => (flat ? [bus.D.x + a, bus.D.y + b] : [bus.D.x + b, bus.D.y + a]);
    const along = (r) => (flat ? [r.x - bus.D.x, r.y - bus.D.y, r.w, r.h] : [r.y - bus.D.y, r.x - bus.D.x, r.h, r.w]);
    /* A cable with charge moving along it, as fast as the load asks. */
    function wire(ctx, key, pts, load, live, color) {
      ctx.lineJoin = ctx.lineCap = 'round'; ctx.strokeStyle = live ? color : C.idle; ctx.lineWidth = live ? 3 : 2; ctx.beginPath(); pts.forEach((p, i) => (i ? ctx.lineTo(...p) : ctx.moveTo(...p))); ctx.stroke(); if (!live || !(load > .01)) return;
      const q = run[key] || (run[key] = { t, d: 0 }); q.d = (q.d + (t - q.t) * (14 + 18 * Math.sqrt(load)) * (o.still ? 0 : 1)) % 26; q.t = t; ctx.strokeStyle = C.panel; ctx.lineWidth = 2.6; ctx.setLineDash([.1, 25.9]); ctx.lineDashOffset = -q.d; ctx.stroke(); ctx.setLineDash([]);
    }
    function draw(ctx) {
      ctx.fillStyle = C.floor; ctx.fillRect(0, 0, w, h); if (!w) return; wires(ctx); for (const id of nodes()) node(ctx, id); if (api.pick) detail(ctx); else breakers(ctx);
      if (api.note && !o.quiet) { ctx.font = font(13, true); ctx.textAlign = 'center'; const n = ctx.measureText(api.note).width + 28; ctx.fillStyle = C.ink; round(ctx, (w - n) / 2, 10, n, 32, 16); ctx.fill(); ctx.fillStyle = C.panel; ctx.fillText(api.note, w / 2, 31); }
    }
    function wires(ctx) {
      const mid = (id) => { const [a, b, la, lb] = along(R[id]); return { a, b: b + lb / 2, end: a + la }; }, cool = room.coolers.reduce((s, c) => s + (st.coolers[c.id] && st.coolers[c.id].run ? 9 : 0), 0), total = (st.bus ? st.kw : 0) + cool;
      for (const id of ['grid', 'gen/0', 'gen/1']) { if (id !== 'grid' && st.gens[id.slice(4)].state === 'none') continue; const m = mid(id), on = id === 'grid' ? st.grid.up : st.gens[id.slice(4)].state === 'on', share = on ? total / (id === 'grid' ? 1 : st.gens.filter((e) => e.state === 'on').length) : 0; wire(ctx, id, [P(m.end, m.b), P(bus.a, m.b)], share, on, C.bus); }
      for (const s of SIDES) { const m = mid('feed/' + s), F = st.feeds[s]; wire(ctx, 'in' + s, [P(bus.a, m.b), P(m.a, m.b)], F.kw, st.bus && !F.bad, C.bus); const r = mid('racks'); wire(ctx, 'out' + s, [P(m.end, m.b), P(r.a, m.b)], F.kw, F.on, C[s]); }
      const G = {}; for (const c of room.coolers) { const [a, b, la, lb] = along(R['cooler/' + c.id]), row = Math.round(b); (G[row] = G[row] || []).push({ c, a, b, la, lb }); }
      for (const row of Object.values(G)) { const y = row[0].b - Math.min(8, w * .012), last = row[row.length - 1], on = st.bus; wire(ctx, 'cool' + row[0].c.id, [P(bus.a, y), P(last.a + last.la / 2, y)], on ? cool : 0, on, C.bus); }
      ctx.strokeStyle = st.bus ? C.bus : C.idle; ctx.lineWidth = 7; ctx.lineCap = 'round'; const [x0, y0] = P(bus.a, bus.b0), [x1, y1] = P(bus.a, bus.b1); ctx.beginPath(); ctx.moveTo(x0, y0); ctx.lineTo(x1, y1); ctx.stroke();
    }
    function node(ctx, id) {
      const r = R[id], [kind, key] = id.split('/'), a = alarm[id], tall = r.h >= 84, name = kind === 'racks' ? 'Racks' : about(id).name;
      if (kind === 'gen' && st.gens[key].state === 'none') { // an empty place, waiting to be filled
        ctx.strokeStyle = api.pick === id ? C.ink : C.edge; ctx.lineWidth = api.pick === id ? 2.5 : 1.6; ctx.setLineDash([6, 5]); round(ctx, r.x + 1, r.y + 1, r.w - 2, r.h - 2, 12); ctx.stroke(); ctx.setLineDash([]); const x = r.x + r.w / 2, y = r.y + r.h / 2 - 10; ctx.fillStyle = C.soft; ctx.textAlign = 'center'; ctx.textBaseline = 'alphabetic'; ctx.font = font(12.5, true); if (r.h < 58) { ctx.fillText(r.w < 100 ? '+ Gen' : '+ Generator', x, r.y + r.h / 2 + 4, r.w - 8); return; } ctx.lineWidth = 2.4; ctx.lineCap = 'round'; ctx.beginPath(); ctx.moveTo(x - 8, y); ctx.lineTo(x + 8, y); ctx.moveTo(x, y - 8); ctx.lineTo(x, y + 8); ctx.stroke();
        ctx.fillText('Generator', x, y + 28, r.w - 10); return;
      }
      ctx.fillStyle = C.panel; round(ctx, r.x, r.y, r.w, r.h, 12); ctx.fill();
      if (api.pick === id) { ctx.strokeStyle = C.ink; ctx.lineWidth = 2.5; ctx.stroke(); }
      const label = tall || r.w < 110, size = Math.min(label ? r.h - 34 : r.h - 14, label ? r.w - 16 : r.w - 84, 96); ctx.save(); ctx.translate(label ? r.x + r.w / 2 : r.x + 12 + size / 2, label ? r.y + (r.h - 22) / 2 : r.y + r.h / 2); ctx.scale(size / 100, size / 100); icon(ctx, kind, key); ctx.restore();
      ctx.fillStyle = C.ink; ctx.textBaseline = 'alphabetic'; ctx.font = font(12.5, true); const short = { grid: 'Grid', gen: `Gen ${+key + 1}`, feed: `Feed ${key}`, cooler: `Air ${room.coolers.findIndex((c) => c.id === key) + 1}`, racks: 'Racks' }[kind], value = kind === 'racks' ? kw(st.kw) : kind === 'feed' ? Math.round(st.feeds[key].batt * 100) + '%' : '';
      let text = r.w > 150 || !label ? name : short; if (label) { ctx.textAlign = 'center'; if (value && r.w > 92) text += `  ${value}`; ctx.fillText(text, r.x + r.w / 2, r.y + r.h - 9); } else { ctx.textAlign = 'left'; const left = r.x + size + 20; if (r.w - size - 24 < ctx.measureText(text).width) text = short; ctx.fillText(text, left, r.y + r.h / 2 + (value ? -2 : 4)); if (value) { ctx.fillStyle = C.soft; ctx.font = font(12); ctx.fillText(value, left, r.y + r.h / 2 + 14); } }
      if (a) mark(ctx, r.x + r.w - 15, r.y + 15, a.level);
    }
    function mark(ctx, x, y, level) { const r = 8; ctx.fillStyle = level === 1 ? C.bad : C.warn; ctx.beginPath(); if (level === 1) ctx.arc(x, y, r, 0, TAU); else { ctx.moveTo(x, y - r - 1); ctx.lineTo(x + r + 1, y + r - 1); ctx.lineTo(x - r - 1, y + r - 1); ctx.closePath(); } ctx.fill(); ctx.fillStyle = '#fff'; ctx.fillRect(x - 1.1, y - 4, 2.2, 5.4); ctx.fillRect(x - 1.1, y + 2.8, 2.2, 2.2); }
    /* Icons fill a 100 x 100 box around the origin. */
    function icon(ctx, kind, key) {
      ctx.lineJoin = ctx.lineCap = 'round';
      if (kind === 'grid') { ctx.strokeStyle = st.grid.up ? C.part : C.idle; ctx.lineWidth = 4; ctx.beginPath(); for (const s of [-1, 1]) { ctx.moveTo(s * 26, 46); ctx.lineTo(s * 7, -20); ctx.lineTo(0, -46); ctx.moveTo(s * 7, -20); ctx.lineTo(s * 36, -12); ctx.moveTo(s * 9, -12); ctx.lineTo(s * 36, -12); ctx.lineTo(s * 36, -3); ctx.moveTo(s * 12, -2); ctx.lineTo(-s * 17, 16); ctx.lineTo(s * 24, 40); } ctx.moveTo(-28, 0); ctx.stroke(); }
      if (kind === 'gen') { const e = st.gens[key], on = e.state === 'on', s = o.still ? 0 : on ? 1 : e.state === 'crank' ? 2.4 : 0; ctx.translate(Math.sin(t * 71) * s * .6, Math.sin(t * 83) * s); ctx.fillStyle = C.steel; round(ctx, -46, -20, 92, 52, 6); ctx.fill(); ctx.fillStyle = C.part; ctx.fillRect(-36, 32, 14, 8); ctx.fillRect(22, 32, 14, 8); ctx.fillRect(24, -38, 8, 18); for (let i = 0; i < 5; i++) ctx.fillRect(-38 + i * 8, -10, 3.5, 32); ctx.fillStyle = C.slot; round(ctx, 8, -8, 30, 10, 3); ctx.fill(); ctx.fillStyle = e.fuel < .25 ? C.bad : C.ok; round(ctx, 9.5, -6.5, Math.max(4, 27 * e.fuel), 7, 2); ctx.fill(); ctx.fillStyle = on ? C.ok : e.bad || e.state === 'stuck' ? C.bad : C.edge; ctx.beginPath(); ctx.arc(14, 16, 5, 0, TAU); ctx.fill(); if (on && !o.still) for (let i = 0; i < 3; i++) { const p = (t * .7 + i / 3) % 1; ctx.globalAlpha = .28 * (1 - p); ctx.fillStyle = C.edge; ctx.beginPath(); ctx.arc(28 + p * 12, -40 - p * 16, 3 + p * 7, 0, TAU); ctx.fill(); } ctx.globalAlpha = 1; }
      if (kind === 'feed') { const f = st.feeds[key], n = [5, 2, 3, 5][f.size || 0]; ctx.fillStyle = C.part; ctx.fillRect(-10, -48, 20, 8); round(ctx, -27, -42, 54, 88, 8); ctx.fill(); for (let i = 0; i < n; i++) { const fill = cl(f.batt * n - i, 0, 1), y = 30 - i * 16; ctx.fillStyle = C.slot; ctx.fillRect(-19, y - 4, 38, 11); ctx.fillStyle = f.bad ? C.bad : f.batt < .25 ? C.bad : C[key]; ctx.globalAlpha = f.health < .5 ? .5 : 1; ctx.fillRect(-19, y - 4, 38 * fill, 11); ctx.globalAlpha = 1; } }
      if (kind === 'cooler') { const c = st.coolers[key], v = spin[key] || { a: 0, v: 0 }; if (!c) return; ctx.fillStyle = C.steel; round(ctx, -34, -48, 68, 96, 6); ctx.fill(); ctx.fillStyle = C.part; ctx.beginPath(); ctx.arc(0, 16, 25, 0, TAU); ctx.fill(); ctx.save(); ctx.translate(0, 16); ctx.rotate(v.a); ctx.fillStyle = c.comp ? C.warn : c.run ? C.air : C.edge; for (let i = 0; i < 5; i++) { ctx.rotate(TAU / 5); ctx.beginPath(); ctx.moveTo(5, -3); ctx.quadraticCurveTo(15, -13, 22, -3); ctx.quadraticCurveTo(14, 1, 5, 5); ctx.fill(); } ctx.restore(); for (let i = 0; i < 9; i++) { ctx.fillStyle = C.edge; ctx.fillRect(-26 + i * 6, -40, 2.5, 22); } ctx.globalAlpha = c.clog * .9; ctx.fillStyle = C.dust; ctx.fillRect(-28, -40, 56, 22); ctx.globalAlpha = 1; }
      if (kind === 'racks') { let up = 0, all = 0; for (const r of room.racks) for (const g of r.gear) { const u = PLANT.unit(st, g.id); all++; if (u && u.state === 'on') up++; } ctx.fillStyle = C.part; round(ctx, -30, -48, 60, 96, 5); ctx.fill(); for (let i = 0; i < 9; i++) { const y = -41 + i * 9.3; ctx.fillStyle = C.edge; ctx.globalAlpha = .55; ctx.fillRect(-24, y, 48, 6.6); ctx.globalAlpha = 1; ctx.fillStyle = all && i < Math.ceil(up / all * 9) ? C.ok : C.slot; ctx.fillRect(15, y + 1.8, 6, 3); } }
    }
    function wrap(ctx, text, x, y, width, lh, max) { let line = '', n = 0; for (const word of text.split(' ')) { if (line && ctx.measureText(line + ' ' + word).width > width) { ctx.fillText(line, x, y + n * lh); line = word; if (++n >= max) return; } else line = line ? line + ' ' + word : word; } ctx.fillText(line, x, y + n * lh); }
    function detail(ctx) {
      const d = about(api.pick), p = panel; ctx.textAlign = 'left'; ctx.fillStyle = C.ink; ctx.font = font(17, true); ctx.fillText(d.name, p.x, p.y + 26); ctx.fillStyle = C.soft; ctx.font = font(14); wrap(ctx, d.text, p.x, p.y + 54, p.w, 20, 2);
      const r = R.next, x = r.x + r.w / 2, y = r.y + r.h / 2; ctx.strokeStyle = C.soft; ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(x - 6, y - 6); ctx.lineTo(x + 6, y + 6); ctx.moveTo(x + 6, y - 6); ctx.lineTo(x - 6, y + 6); ctx.stroke();
      buttons().forEach((b, i) => { ctx.fillStyle = i ? C.panel : C.ink; round(ctx, b.x, b.y, b.w, b.h, 10); ctx.fill(); ctx.fillStyle = i ? C.ink : C.panel; ctx.textAlign = 'center'; ctx.font = font(13.5, true); ctx.fillText(b.label, b.x + b.w / 2, b.y + 27); });
    }
    function breakers(ctx) {
      const p = panel, list = onPage(); ctx.textAlign = 'left'; ctx.fillStyle = C.ink; ctx.font = font(15, true); if (!list.length) { ctx.fillStyle = C.soft; ctx.font = font(14); ctx.fillText('Breakers show up here once there is a rack.', p.x, p.y + 28); return; }
      ctx.fillText('Rack breakers', p.x, p.y + 27); if (pages() > 1) for (const [n, s] of [['prev', -1], ['next', 1]]) { const q = R[n], x = q.x + q.w / 2, y = q.y + q.h / 2; ctx.strokeStyle = C.ink; ctx.lineWidth = 2.2; ctx.beginPath(); ctx.moveTo(x - 3 * s, y - 6); ctx.lineTo(x + 4 * s, y); ctx.lineTo(x - 3 * s, y + 6); ctx.stroke(); }
      for (const s of SIDES) { const b = rect(`breaker/${list[0].id}/${s}`); ctx.fillStyle = C[s]; ctx.font = font(14, true); ctx.textAlign = 'left'; ctx.fillText(s, p.x, b.y + b.h / 2 + 5); }
      for (const r of list) { const S = st.racks[r.id], q = rect(`breaker/${r.id}/A`); ctx.fillStyle = C.soft; ctx.font = font(12, true); ctx.textAlign = 'center'; ctx.fillText(r.name || r.id, q.x + q.w / 2, q.y - 7, q.w); if (S) for (const s of SIDES) one(ctx, rect(`breaker/${r.id}/${s}`), r.id, s, S.feeds[s].g[0], r.amps); }
    }
    function one(ctx, q, r, s, b, amps) {
      const on = b.on, a = b.a, top = amps || PLANT.BRANCH, x = q.x + q.w / 2, lh = Math.min(q.h - 28, 60), y = q.y + 4, L = cl(lever(r, s).x, 0, 1), tw = 20;
      ctx.fillStyle = C.panel; round(ctx, q.x, q.y, q.w, q.h, 8); ctx.fill(); ctx.fillStyle = C.part; round(ctx, x - tw / 2, y + 3, tw, lh, 5); ctx.fill(); const kh = lh * .46, ky = y + 5 + (lh - kh - 4) * (1 - L); ctx.fillStyle = on ? C[s] : C.bad; round(ctx, x - tw / 2 + 2.5, ky, tw - 5, kh, 3.5); ctx.fill(); ctx.fillStyle = 'rgba(255,255,255,.55)'; ctx.fillRect(x - 4, ky + kh * .32, 8, 1.6); ctx.fillRect(x - 4, ky + kh * .58, 8, 1.6);
      const n = cl(a / top, 0, 1), bx = x + tw / 2 + 5; ctx.fillStyle = C.steel; round(ctx, bx, y + 3, 4, lh, 2); ctx.fill(); if (n > .02) { ctx.fillStyle = b.h > 1 ? C.bad : a > top * .8 ? C.warn : C.ok; round(ctx, bx, y + 3 + lh * (1 - n), 4, lh * n, 2); ctx.fill(); }
      ctx.textAlign = 'center'; ctx.font = font(12, true); ctx.fillStyle = on && a <= top ? C.ink : C.bad; ctx.fillText(on ? `${a < 9.95 ? a.toFixed(1) : Math.round(a)} A` : 'Off', x, q.y + q.h - 7);
    }
    return api;
  }
  return { create, COLORS };
})();
if (typeof module !== 'undefined') module.exports = POWER;

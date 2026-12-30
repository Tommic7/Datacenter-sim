/* The canvas: scenes, camera, pointer input, and the paint helpers every physical surface goes through. Canvas 2D. */
(function () {
  'use strict';
  const DC = window.DC;

  /* ---------- palette: neutral greys and pale paint. Colour is kept for things that mean something: cables, feeds, latches, lights ---------- */
  const DAY = { ground: '#dfe4ec', floor: '#f1f3f6', line: '#d3d8e1', ink: '#232733', soft: '#5b6272', wall: '#8792a6', steel: '#b4bac5', steelDark: '#4a505d', frame: '#3a404c', deep: '#232730', face: '#e6e8ec', panel: '#ffffff' };
  const NIGHT = { ground: '#1d212b', floor: '#2a2f3b', line: '#3b4150', ink: '#eceef4', soft: '#a9b0c0', wall: '#5d6679', steel: '#8e95a3', steelDark: '#444a57', frame: '#3d4351', deep: '#171a21', face: '#b9bec9', panel: '#2a2f3b' };
  const BOTH = { violet: '#a8327e', feedA: '#1b87a0', feedB: '#d2650f', copper: '#4577c9', carrier: '#e0a928', live: '#3ccf8a', warn: '#ff9b2f', off: '#5e6573', brass: '#d9b45c', hole: '#14171d' };
  const pal = DC.pal = {};
  DC.night = () => (DC.settings.night == null ? matchMedia('(prefers-color-scheme: dark)').matches : DC.settings.night);
  const repaint = () => { Object.assign(pal, BOTH, DC.night() ? NIGHT : DAY); document.documentElement.dataset.night = DC.night() ? '1' : ''; DC.emit('palette'); };
  DC.wireColour = (c) => (c.type === 'power' ? ((DC.owner(c.a).side || DC.owner(c.b).side) === 'B' ? pal.feedB : pal.feedA) : c.type === 'copper' ? pal.copper : [c.a, c.b].some((r) => DC.port(r).type === 'lc') ? pal.carrier : pal.violet);

  /* ---------- paint: a materials file can replace these three to add texture, shading and roughness ----------
     materials in use: steel, enamel, plastic, rubber, glass, brass, floor, wall, hole */
  DC.paint = {
    rect(c, material, x, y, w, h, o = {}) {
      c.beginPath(); if (o.radius) c.roundRect(x, y, w, h, o.radius); else c.rect(x, y, w, h);
      c.fillStyle = o.tint || pal[material] || pal.steel; c.fill();
      if (!o.raise || !DC.settings.shading) return;
      const e = Math.min(h * 0.12, Math.abs(o.raise)); c.save(); c.clip(); // a lit top edge and a shaded lower one
      c.fillStyle = o.raise > 0 ? 'rgba(255,255,255,.28)' : 'rgba(0,0,0,.35)'; c.fillRect(x, y, w, e);
      c.fillStyle = o.raise > 0 ? 'rgba(20,24,34,.3)' : 'rgba(255,255,255,.14)'; c.fillRect(x, y + h - e, w, e); c.restore();
    },
    path(c, material, path, bounds, o = {}) { c.fillStyle = o.tint || pal[material] || pal.steel; c.fill(path); },
    shadow(c, x, y, w, h, o = {}) {
      if (!DC.settings.shading) return; const s = o.height || 6;
      c.save(); c.globalAlpha *= 0.22; c.fillStyle = '#10131c'; c.beginPath(); c.roundRect(x + s * 0.2, y + s * 0.6, w, h, o.radius || 2); c.fill(); c.globalAlpha *= 0.5; c.beginPath(); c.roundRect(x - s * 0.3, y + s * 0.2, w + s, h + s * 1.1, (o.radius || 2) + s * 0.5); c.fill(); c.restore();
    },
  };
  DC.text = (c, s, x, y, size, o = {}) => { c.font = `${o.weight || 500} ${size}px "Familjen Grotesk", "Helvetica Neue", Arial, sans-serif`; c.textAlign = o.align || 'left'; c.textBaseline = 'middle'; c.fillStyle = o.fill || pal.ink; c.fillText(s, x, y); };

  /* ---------- scenes ---------- */
  const scenes = DC.scenes = {}, layers = [];
  const view = DC.view = { name: null, x: 0, y: 0, s: 1, w: 0, h: 0, dpr: 1, inset: { t: 0, r: 0, b: 0, l: 0 }, time: 0, pointer: null, held: null, phone: false };
  let canvas, c, glide = null;
  /* scene: { label, home() -> {x,y,w,h}, limits(), draw(c, view), frame(dt), tap(p), grab(p) -> { move(p), up(p) }, hover(p), rect(id) } */
  DC.addScene = (name, scene) => { scene.name = name; scene.zoom = scene.zoom || { min: 0.6, max: 14 }; scenes[name] = scene; DC.emit('scenes'); };
  /* draw something over (or under) another scene: DC.addLayer('room', (c, view) => {...}, { under: true }) */
  DC.addLayer = (scene, draw, o = {}) => { const l = { scene, draw, ...o }; layers.push(l); return () => layers.splice(layers.indexOf(l), 1); };

  DC.sideways = () => window.innerHeight <= 480 && window.innerWidth > window.innerHeight; // a phone held sideways, same test as css/game.css
  DC.phoneSize = () => window.innerWidth < 760 && !DC.sideways();
  const area = () => { const i = view.inset; return { x: i.l, y: i.t, w: Math.max(60, view.w - i.l - i.r), h: Math.max(60, view.h - i.t - i.b) }; };
  const camFor = (box, pad = 14) => { const a = area(); pad = Math.min(pad, a.w / 4, a.h / 4); const s = Math.min((a.w - pad * 2) / box.w, (a.h - pad * 2) / box.h); return { s, x: box.x + box.w / 2 - (a.x + a.w / 2) / s, y: box.y + box.h / 2 - (a.y + a.h / 2) / s }; };
  const home = () => camFor(scenes[view.name].home());
  DC.fit = (box, quick, pad) => { view.framed = { box, pad }; const to = box ? camFor(box, pad) : home(); if (quick || DC.settings.calm) { Object.assign(view, to); glide = null; } else glide = to; view.atHome = !box; };
  DC.go = (name, o = {}) => {
    if (!scenes[name]) return; const same = view.name === name; if (!same && scenes[view.name] && scenes[view.name].leave) scenes[view.name].leave();
    view.name = name; if (scenes[name].enter) scenes[name].enter(o); if (!same || !o.stay) DC.fit(null, !same); DC.emit('scene', name);
  };
  /* where an object is on screen, in CSS pixels: for hints and pointers from the tutorial */
  DC.screenRect = (id) => { const b = scenes[view.name].rect && scenes[view.name].rect(id); return b ? { x: (b.x - view.x) * view.s, y: (b.y - view.y) * view.s, w: b.w * view.s, h: b.h * view.s } : null; };
  /* go to whatever scene shows an object and frame it */
  DC.focus = (id) => { const d = DC.device(id); if (d && d.rack) { DC.go('rack', { rack: d.rack, stay: true }); } else if (d) DC.go('rack', { stay: true }); else if (DC.rack(id)) { DC.go('room', { stay: true }); } DC.select(id); const b = scenes[view.name].rect(id); if (b) DC.fit(b, false, view.phone || DC.sideways() ? 12 : 60); };

  /* ---------- stills: what doesn't move is painted once and copied to the screen each frame ----------
     DC.still(c, name, key, box, draw) paints draw(c, region) into a canvas of its own, a little larger than the view.
     It is painted again when the key changes or the view leaves it. While zooming, the old picture is stretched. */
  const stills = {}; let paintings = 0, movedAt = -1; const was = { x: 0, y: 0, s: 0 };
  DC.clearStills = () => { paintings++; };
  DC.still = (c, name, key, box, draw) => {
    const w = view.w / view.s, h = view.h / view.s, part = (m) => { const x = Math.max(box.x, view.x - w * m), y = Math.max(box.y, view.y - h * m); return { x, y, w: Math.min(box.x + box.w, view.x + w * (1 + m)) - x, h: Math.min(box.y + box.h, view.y + h * (1 + m)) - y }; };
    const need = part(0); if (need.w <= 0 || need.h <= 0) return;
    const k = view.s * view.dpr, e = 1 / k, full = `${key}|${paintings}|${view.dpr}`; let q = stills[name];
    const covers = q && need.x >= q.x - e && need.y >= q.y - e && need.x + need.w <= q.x + q.w + e && need.y + need.h <= q.y + q.h + e, ratio = q ? k / q.k : 0;
    if (!covers || q.key !== full || (ratio !== 1 && (view.time - movedAt > 0.15 || ratio > 1.4 || ratio < 0.7))) {
      const r = part(0.12), el = q ? q.el : document.createElement('canvas'), pw = Math.ceil(r.w * k), ph = Math.ceil(r.h * k); if (el.width !== pw || el.height !== ph) { el.width = pw; el.height = ph; }
      el.world = true; q = stills[name] = { key: full, k, el, x: r.x, y: r.y, w: pw / k, h: ph / k }; const g = el.getContext('2d'); g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, pw, ph); g.setTransform(k, 0, 0, k, -q.x * k, -q.y * k); g.save(); draw(g, q); g.restore();
    }
    const t = c.getTransform();
    if (Math.abs(q.k / k - 1) < 1e-5 && Math.abs(t.a / k - 1) < 1e-5) { c.save(); c.imageSmoothingEnabled = false; c.setTransform(1, 0, 0, 1, Math.round(q.x * k + t.e), Math.round(q.y * k + t.f)); c.drawImage(q.el, 0, 0); c.restore(); } else c.drawImage(q.el, q.x, q.y, q.w, q.h);
  };

  /* ---------- selection ---------- */
  DC.selected = null;
  DC.select = (id) => { if (DC.selected === id) return; DC.selected = id; DC.emit('select', id); };

  /* ---------- pointer ---------- */
  const touches = new Map(); let pan = null, pinch = null, vel = { x: 0, y: 0 };
  const at = (e) => { const r = canvas.getBoundingClientRect(), sx = e.clientX - r.left, sy = e.clientY - r.top; return { sx, sy, x: view.x + sx / view.s, y: view.y + sy / view.s, touch: e.pointerType !== 'mouse', reach: (e.pointerType === 'mouse' ? 9 : 24) / view.s }; };
  const clampZoom = (s) => { const h = home().s, z = scenes[view.name].zoom; return Math.max(h * z.min, Math.min(h * z.max, s)); };
  const zoomAt = (sx, sy, f) => { const s = clampZoom(view.s * f), wx = view.x + sx / view.s, wy = view.y + sy / view.s; view.s = s; view.x = wx - sx / s; view.y = wy - sy / s; glide = null; view.atHome = false; view.framed = null; };
  DC.zoom = (f) => { const a = area(); zoomAt(a.x + a.w / 2, a.y + a.h / 2, f); };
  const keepIn = () => { const l = scenes[view.name].limits ? scenes[view.name].limits() : scenes[view.name].home(), a = area(), cx = view.x + (a.x + a.w / 2) / view.s, cy = view.y + (a.y + a.h / 2) / view.s; view.x += Math.max(l.x, Math.min(l.x + l.w, cx)) - cx; view.y += Math.max(l.y, Math.min(l.y + l.h, cy)) - cy; };

  function listen() {
    canvas.addEventListener('pointerdown', (e) => {
      if (e.button) return; canvas.setPointerCapture(e.pointerId); const p = at(e); touches.set(e.pointerId, p); vel = { x: 0, y: 0 };
      if (touches.size === 2) { if (view.held) { view.held.up(p, true); view.held = null; } pan = null; const [m, n] = [...touches.values()]; pinch = { d: Math.hypot(m.sx - n.sx, m.sy - n.sy), x: (m.sx + n.sx) / 2, y: (m.sy + n.sy) / 2 }; return; }
      const sc = scenes[view.name], held = sc.grab && sc.grab(p); pan = { p, moved: false, held }; if (!held) glide = null;
    });
    canvas.addEventListener('pointermove', (e) => {
      const p = at(e); view.pointer = p; if (!touches.has(e.pointerId)) { const sc = scenes[view.name]; if (sc.hover) canvas.style.cursor = sc.hover(p) || ''; return; }
      const was = touches.get(e.pointerId); touches.set(e.pointerId, p);
      if (pinch && touches.size === 2) { const [m, n] = [...touches.values()], d = Math.hypot(m.sx - n.sx, m.sy - n.sy), x = (m.sx + n.sx) / 2, y = (m.sy + n.sy) / 2; view.x -= (x - pinch.x) / view.s; view.y -= (y - pinch.y) / view.s; zoomAt(x, y, d / pinch.d); keepIn(); pinch = { d, x, y }; return; }
      if (!pan) return; if (!pan.moved && Math.hypot(p.sx - pan.p.sx, p.sy - pan.p.sy) < (p.touch ? 9 : 4)) return;
      if (!pan.moved) { pan.moved = true; if (pan.held) { view.held = pan.held; if (view.held.start) view.held.start(p); } }
      if (view.held) { view.held.move(p); return; }
      const dx = p.sx - was.sx, dy = p.sy - was.sy; view.x -= dx / view.s; view.y -= dy / view.s; vel = { x: dx, y: dy }; view.atHome = false; view.framed = null; keepIn();
    });
    const end = (e) => {
      if (!touches.has(e.pointerId)) return; const p = at(e); touches.delete(e.pointerId);
      if (pinch) { if (touches.size < 2) { pinch = null; pan = null; } return; }
      if (!pan) return; const { moved } = pan, stop = e.type === 'pointercancel'; pan = null;
      if (view.held) { const h = view.held; view.held = null; h.up(p, stop); } else if (!moved && !stop) { vel = { x: 0, y: 0 }; scenes[view.name].tap(p); }
      if (p.touch) view.pointer = null;
    };
    canvas.addEventListener('pointerup', end); canvas.addEventListener('pointercancel', end); canvas.addEventListener('pointerleave', () => { if (!touches.size) view.pointer = null; });
    canvas.addEventListener('wheel', (e) => { e.preventDefault(); const p = at(e); zoomAt(p.sx, p.sy, Math.exp(-e.deltaY * (e.ctrlKey ? 0.01 : 0.0016))); keepIn(); }, { passive: false });
    canvas.addEventListener('dblclick', (e) => { const p = at(e); if (scenes[view.name].dbl && scenes[view.name].dbl(p)) return; zoomAt(p.sx, p.sy, 1.8); });
    canvas.addEventListener('keydown', (e) => { const k = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key]; if (k) { view.x += k[0] * 60 / view.s; view.y += k[1] * 60 / view.s; keepIn(); e.preventDefault(); } else if (e.key === '+' || e.key === '=') DC.zoom(1.25); else if (e.key === '-') DC.zoom(0.8); else if (e.key === '0') DC.fit(); });
  }
  /* near an edge while holding something: slide the view so the hand can keep going */
  function edgePan(dt) { if (!view.held || !view.pointer) return; const p = view.pointer, a = area(), m = 34; const dx = p.sx < a.x + m ? -1 : p.sx > a.x + a.w - m ? 1 : 0, dy = p.sy < a.y + m ? -1 : p.sy > a.y + a.h - m ? 1 : 0; if (!dx && !dy) return; view.x += dx * 340 * dt / view.s; view.y += dy * 340 * dt / view.s; keepIn(); p.x = view.x + p.sx / view.s; p.y = view.y + p.sy / view.s; view.held.move(p); }

  function resize() { const r = canvas.getBoundingClientRect(); if (!r.width) return; view.dpr = Math.min(3, window.devicePixelRatio || 1); view.w = r.width; view.h = r.height; view.phone = DC.phoneSize(); canvas.width = Math.round(r.width * view.dpr); canvas.height = Math.round(r.height * view.dpr); DC.emit('resize'); if (view.name && view.framed) DC.fit(view.framed.box, true, view.framed.pad); }
  /* the interface tells the camera which edges it covers */
  DC.setInset = (i) => { const o = view.inset; if (view.held) return; /* never move the floor under a hand */
    if (['t', 'r', 'b', 'l'].every((k) => Math.abs(o[k] - i[k]) < 2)) return; view.inset = i; if (view.name && view.framed) DC.fit(view.framed.box, false, view.framed.pad); };

  let last = 0;
  function loop(now) {
    requestAnimationFrame(loop); const dt = Math.min(0.05, (now - last) / 1000 || 0.016); last = now; view.time += dt;
    DC.step(dt); const sc = scenes[view.name]; if (!sc) return; if (sc.frame) sc.frame(dt); edgePan(dt);
    if (glide) { const k = 1 - Math.exp(-dt * 11), a = area(), mx = a.x + a.w / 2, my = a.y + a.h / 2, cx = view.x + mx / view.s, cy = view.y + my / view.s, gx = glide.x + mx / glide.s, gy = glide.y + my / glide.s; view.s *= Math.pow(glide.s / view.s, k); view.x = cx + (gx - cx) * k - mx / view.s; view.y = cy + (gy - cy) * k - my / view.s; if (Math.abs(glide.s / view.s - 1) < 0.002 && Math.hypot(gx - cx, gy - cy) * view.s < 0.5) { Object.assign(view, glide); glide = null; } }
    else if (!touches.size && Math.hypot(vel.x, vel.y) > 0.3 && !DC.settings.calm) { view.x -= vel.x / view.s; view.y -= vel.y / view.s; vel.x *= 0.92; vel.y *= 0.92; keepIn(); }
    const k = view.s * view.dpr; c.setTransform(1, 0, 0, 1, 0, 0); c.fillStyle = pal.ground; c.fillRect(0, 0, canvas.width, canvas.height); c.setTransform(k, 0, 0, k, -view.x * k, -view.y * k);
    if (view.x !== was.x || view.y !== was.y || view.s !== was.s) { movedAt = view.time; was.x = view.x; was.y = view.y; was.s = view.s; }
    if (sc.backdrop) { c.save(); sc.backdrop(c, view); c.restore(); }
    const mine = layers.filter((l) => l.scene === view.name);
    for (const l of mine) if (l.under) { c.save(); l.draw(c, view); c.restore(); }
    c.save(); sc.draw(c, view); c.restore();
    for (const l of mine) if (!l.under) { c.save(); l.draw(c, view); c.restore(); }
  }
  DC.startView = (el) => {
    canvas = el; c = el.getContext('2d'); repaint(); DC.on('settings', repaint); matchMedia('(prefers-color-scheme: dark)').addEventListener('change', repaint);
    listen(); new ResizeObserver(resize).observe(el); resize(); requestAnimationFrame(loop);
  };
})();

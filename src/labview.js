/* Draws the Lab and turns touches into gadgets, wires and settings. The rules are in lab.js.
   It draws onto any canvas the game gives it, so it can sit on top of the game's own floor plan:
   view() returns { s: pixels per metre, x, y: where the room's top left corner is }. */
const LabView = (() => {
  const TAU = Math.PI * 2, clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  /* one 24 x 24 line drawing per gadget */
  const ICON = {
    button: 'M5 18h14M7 18v-4h10v4M9 14v-3h6v3M12 4v4M10 6l2 2 2-2', note: 'M6 4h12v12l-4 4H6zM9 9h6M9 13h4', draw: 'M4 20l1-5L16 4l4 4L9 19zM14 6l4 4', melody: 'M9 18V6l10-2v12M9 18a2.5 2 0 1 1-5 0 2.5 2 0 0 1 5 0zM19 16a2.5 2 0 1 1-5 0 2.5 2 0 0 1 5 0z',
    clock: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 8v4l3 2', dice: 'M5 5h14v14H5zM9 9h.01M15 9h.01M12 12h.01M9 15h.01M15 15h.01', sensor: 'M10 14V5a2 2 0 0 1 4 0v9a4 4 0 1 1-4 0zM12 9v8', near: 'M4 19h16M7 15h10M8 11a5 5 0 0 1 8 0M10 7a7 7 0 0 1 4 0', meter: 'M4 17a8 8 0 1 1 16 0M12 17l4-6M4 17h2M18 17h2M12 9v1',
    cipher: 'M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3M12 15v2', shift: 'M4 17l4-10 4 10M5.500 14h5M15 9h5l-2-2M20 15h-5l2 2', morse: 'M4 9h.01M8 9h5M17 9h.01M4 15h5M13 15h.01M17 15h4', flip: 'M20 8H6l3-3M4 16h14l-3 3', join: 'M4 12h9M8.500 7.500v9M17 7v10M20 7v10', maths: 'M5 8h6M8 5v6M14 8h6M5 14l6 6M11 14l-6 6M14 16h6M14 19h6', count: 'M6 5v14M10 5v14M14 5v14M18 5v14M4 16L20 8', cast: 'M4 8h11M12 5l3 3-3 3M20 16H9M12 13l-3 3 3 3', guard: 'M12 3l7 3v5c0 5-3 8-7 10-4-2-7-5-7-10V6zM9 12l2 2 4-4', seal: 'M5 12l4 4L19 6M5 20h14',
    only: 'M4 5h16l-6 8v6l-4-2v-4z', wait: 'M7 4h10M7 20h10M8 4c0 5 8 6 8 16M16 4c0 5-8 6-8 16', limit: 'M4 12h6M14 12h6M10 6v12M14 6v12', both: 'M4 7h5l4 5-4 5H4M13 12h7', turns: 'M4 12h5l4-6h6M9 12l4 6h6M17 4l2 2-2 2M17 16l2 2-2 2', luck: 'M4 12h4M16 12h4M10 9a2 2 0 1 1 3 2c-1 .5-1 1-1 2M12 16h.01',
    tx: 'M12 11v9M9 20h6M8.500 11.500a5 5 0 0 1 0-7M15.500 11.500a5 5 0 0 0 0-7M5.500 14a9 9 0 0 1 0-12M18.500 14a9 9 0 0 0 0-12M12 8h.01', rx: 'M5 10h14v9H5zM8 10l8-6M9 14.500h.01M13 13h3M13 16h3', jam: 'M4 12l2-6 2 12 2-9 2 7 2-11 2 13 2-8 2 4', oven: 'M3 6h18v12H3zM6 9h9v6H6zM18 9v.01M18 12v.01', wall: 'M4 6h16v12H4zM4 12h16M12 6v6M8 12v6M16 12v6',
    send: 'M4 12L20 4l-5 16-4-6zM11 14l9-10', ask: 'M12 4v10M8 10l4 4 4-4M5 19h14', save: 'M5 5h11l3 3v11H5zM8 5v5h7V5M8 19v-5h8v5', inbox: 'M4 13l3-8h10l3 8v6H4zM4 13h5l1 2h4l1-2h5', tap: 'M3 12h18M12 12v4M12 20a2 2 0 1 0 0-4 2 2 0 0 0 0 4M7 9l-3 3 3 3M17 9l3 3-3 3',
    screen: 'M4 5h16v11H4zM9 20h6M12 16v4', lamp: 'M9 17h6M10 20h4M8.500 14a5.500 5.500 0 1 1 7 0L15 17H9z', speaker: 'M5 9h4l5-4v14l-5-4H5zM17 9a4 4 0 0 1 0 6', act: 'M13 3L5 14h6l-1 7 9-12h-6z', robot: 'M5 9h14v9H5zM12 9V5M12 4h.01M9 13h.01M15 13h.01M7 18v2M17 18v2',
  };
  const paths = {}, glyph = (k) => paths[k] || (paths[k] = new Path2D(ICON[k]));
  const PENTA = [0, 2, 4, 7, 9], pitch = (b) => { const n = b % 16; return n ? 261.63 * 2 ** ((PENTA[(n - 1) % 5] + 12 * Math.floor((n - 1) / 5)) / 12) : 0; };
  const show = (s) => s.replace(/[\u0000-\u0009\u000b-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2066-\u2069]/g, '·');

  let audio = null;
  function play(bytes) {
    try { audio = audio || new AudioContext(); if (audio.state === 'suspended') audio.resume(); } catch (e) { return; }
    let t = audio.currentTime + .02; const out = audio.createGain(); out.gain.value = .12; out.connect(audio.destination);
    for (const b of bytes.subarray(0, 32)) { const f = pitch(b); if (f) { const o = audio.createOscillator(), g = audio.createGain(); o.type = 'triangle'; o.frequency.value = f; g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(1, t + .01); g.gain.exponentialRampToValueAtTime(.01, t + .17); o.connect(g).connect(out); o.start(t); o.stop(t + .18); } t += .14; }
  }

  /* a picture as black dots, drawn at x, y, w pixels wide */
  function picture(c, bytes, x, y, w, ink) { const n = Math.ceil(bytes.length / 3), d = w / Lab.PIC; c.fillStyle = ink; for (let r = 0; r < Math.min(n, 72); r++) for (let i = 0; i < 24; i++) if ((bytes[r * 3 + (i >> 3)] || 0) & (128 >> (i & 7))) c.fillRect(x + i * d, y + r * d, d + .3, d + .3); return n * d; }

  /* onselect(sel): sel is { g } or { w } or null. onchange(words): the player changed the setup. */
  function create({ lab, view, onselect = () => {}, onchange = () => {}, say = () => {} }) {
    const col = { ink: '#15181a', paper: '#fff', soft: '#eef1f1', dim: '#566066', accent: '#ffd84d', bad: '#d6452b', line: '#d5dbdb' };
    let sel = null, drag = null, joining = null, radio = true, field = null, fieldKey = '', fieldAt = 0;
    const V = () => view(), px = (g, v) => [v.x + g.x * v.s, v.y + g.y * v.s], size = (v) => clamp(v.s * 1.5, 40, 60);
    const carried = (g) => g.on && lab.get(g.on), at = (g, v) => { const [x, y] = px(g, v); return carried(g) ? [x, y - size(v) * .75] : [x, y]; };
    const dot = (g, v) => { const [x, y] = at(g, v); return [x + size(v) / 2 + 7, y]; };
    const kind = (g) => Lab.KINDS[g.kind];
    const ends = (w, v) => { const a = lab.get(w.a), b = lab.get(w.b); if (!a || !b) return null; const [x1, y1] = dot(a, v), [x, y] = at(b, v); return [x1, y1, x - size(v) / 2, y]; };
    /* wires sag like loose cable */
    const curve = ([x1, y1, x2, y2]) => { const d = Math.hypot(x2 - x1, y2 - y1), out = Math.min(90, 14 + d * .3), sag = Math.min(26, d * .08); return [x1, y1, x1 + out, y1 + sag, x2 - out, y2 + sag, x2, y2]; };
    const along = (c, t) => { const u = 1 - t, a = u * u * u, b = 3 * u * u * t, d = 3 * u * t * t, e = t * t * t; return [a * c[0] + b * c[2] + d * c[4] + e * c[6], a * c[1] + b * c[3] + d * c[5] + e * c[7]]; };

    function hit(x, y, v = V()) {
      const r = size(v) / 2, all = lab.all().slice().reverse().sort((a, b) => (b.on ? 1 : 0) - (a.on ? 1 : 0));
      for (const g of all) if (g.kind !== 'wall') { const [gx, gy] = at(g, v); if (Math.abs(x - gx) <= r && Math.abs(y - gy) <= r) return { g }; }
      let best = null, bd = 24; for (const g of all) if (kind(g).o) { const [dx, dy] = dot(g, v), d = Math.hypot(x - dx, y - dy); if (d < bd) { bd = d; best = g; } } if (best) return { g: best, out: true };
      for (const w of lab.wires) { const e = ends(w, v); if (!e) continue; const c = curve(e); for (let t = 0; t <= 1; t += .04) { const [cx, cy] = along(c, t); if (Math.hypot(cx - x, cy - y) < 13) return { w }; } }
      for (const g of all) if (g.kind === 'wall') { const [x1, y1, x2, y2] = lab.wallOf(g).map((q, i) => (i > 3 ? q : q * v.s + (i % 2 ? v.y : v.x))), L2 = (x2 - x1) ** 2 + (y2 - y1) ** 2, t = clamp(((x - x1) * (x2 - x1) + (y - y1) * (y2 - y1)) / L2, 0, 1); if (Math.hypot(x1 + t * (x2 - x1) - x, y1 + t * (y2 - y1) - y) < 16) return { g }; }
      return null;
    }
    const select = (s) => { sel = s; onselect(s); };
    const A = {
      col, hit, select, get sel() { return sel; }, get radio() { return radio; }, set radio(v) { radio = v; }, get dragging() { return !!drag; },
      /* after a layout was swapped, keep looking at the same gadget if it still exists */
      refresh() { if (!sel) return; const g = sel.g && lab.get(sel.g.id), w = sel.w && lab.wires.find((x) => x.id === sel.w.id); if (g) sel = { g }; else if (w) sel = { w }; else select(null); },
      /* Each returns true when the Lab used the touch, so the game knows not to pan. */
      down(x, y) { const h = hit(x, y); if (!h) { drag = null; return false; } const v = V(); drag = { ...h, x, y, sx: x, sy: y, moved: false }; if (h.g && !h.out) { const [gx, gy] = px(h.g, v); drag.dx = gx - x; drag.dy = gy - y; } return true; },
      move(x, y) { if (!drag) return false; drag.x = x; drag.y = y; if (!drag.moved && Math.hypot(x - drag.sx, y - drag.sy) < 7) return true; drag.moved = true; if (drag.g && !drag.out) { const v = V(); lab.move(drag.g, (x + drag.dx - v.x) / v.s, (y + drag.dy - v.y) / v.s); drag.g.on = null; } return true; },
      up() {
        const d = drag; drag = null; if (!d) return false; if (!d.moved && joining) { if (d.g && A.join(joining.g, d.g)) { const j = joining; joining = null; j.done(); } return true; } if (!d.moved) { select(d.w ? { w: d.w } : { g: d.g }); return true; }
        if (d.out) { const h = hit(d.x, d.y); if (h && h.g) A.join(d.g, h.g); return true; }
        if (d.g) { const r = lab.settle(d.g); if (r) say(`${kind(d.g).n} now rides on the robot`); onchange(`move ${kind(d.g).n.toLowerCase()}`); } return true;
      },
      cancel() { drag = null; },
      /* The next gadget tapped gets a wire from g. Pass null to stop waiting. */
      connect(g, done) { joining = g ? { g, done } : null; },
      get joining() { return !!joining; },
      join(a, b) { if (a === b) return false; if (!kind(b).i) { say(`${kind(b).n} doesn’t take messages`); return false; } const w = lab.wire(a.id, b.id); if (w) onchange('add a wire'); return !!w; },
      /* Puts a new gadget near the middle of what is on screen, in the first free spot. */
      place(kindId, w, h) {
        const v = V(), cx = (w / 2 - v.x) / v.s, cy = (h / 2 - v.y) / v.s, gap = (size(v) + 26) / v.s, r = lab.room(); let x = cx, y = cy;
        for (let i = 0; i < 60; i++) { const a = i * 2.4, d = gap * .75 * Math.sqrt(i); x = clamp(cx + Math.cos(a) * d, .5, r.w - .5); y = clamp(cy + Math.sin(a) * d, .5, r.h - .5); if (!lab.all().some((g) => Math.hypot(g.x - x, g.y - y) < gap)) break; }
        const g = lab.add(kindId, x, y); onchange(`add ${kind(g).n.toLowerCase()}`); select({ g }); return g;
      },
      draw(c, time) {
        const v = V(), S = size(v), room = lab.room(); c.save(); c.lineCap = 'round'; c.lineJoin = 'round'; if (radio && lab.ether) waves(c, v, room, time);
        for (const g of lab.all()) if (g.kind === 'wall') { const [x1, y1, x2, y2] = lab.wallOf(g); c.strokeStyle = sel && sel.g === g ? col.accent : { glass: '#8fb7c4', dry: '#b9b6ae', brick: '#a8614a', conc: '#5d6468' }[g.p.mat]; c.lineWidth = Math.max(6, v.s * .22); c.lineCap = 'butt'; line(c, v.x + x1 * v.s, v.y + y1 * v.s, v.x + x2 * v.s, v.y + y2 * v.s); c.lineCap = 'round'; }
        for (const w of lab.wires) { const e = ends(w, v); if (!e) continue; const q = curve(e), on = sel && sel.w && sel.w.id === w.id; c.beginPath(); c.moveTo(q[0], q[1]); c.bezierCurveTo(q[2], q[3], q[4], q[5], q[6], q[7]); c.lineWidth = on ? 5 : 3; c.strokeStyle = on ? col.accent : col.ink; c.globalAlpha = on ? 1 : .55; c.stroke(); c.globalAlpha = 1; }
        if (drag && drag.out && drag.moved) { const [x, y] = dot(drag.g, v), q = curve([x, y, drag.x, drag.y]); c.beginPath(); c.moveTo(q[0], q[1]); c.bezierCurveTo(q[2], q[3], q[4], q[5], q[6], q[7]); c.lineWidth = 3; c.strokeStyle = col.ink; c.setLineDash([2, 7]); c.stroke(); c.setLineDash([]); }
        for (const g of lab.all()) if (g.kind !== 'wall' && !carried(g)) gadget(c, g, v, S); for (const g of lab.all()) if (carried(g)) gadget(c, g, v, S);
        for (const f of lab.flying) { const e = ends(f.wire, v); if (e) pill(c, f.m, ...along(curve(e), f.k)); }
        c.restore();
      },
    };
    function gadget(c, g, v, S) {
      const [x, y] = at(g, v), on = sel && sel.g === g, k = kind(g), lit = g.s.lit, new_ = lab.time - (g.s.blink ?? -9) < .25;
      c.save(); c.shadowColor = '#0003'; c.shadowBlur = 10; c.shadowOffsetY = 3; c.fillStyle = lit || new_ ? col.accent : col.paper; box(c, x - S / 2, y - S / 2, S, S, 11); c.fill(); c.restore();
      if (on) { c.strokeStyle = col.ink; c.lineWidth = 3; box(c, x - S / 2, y - S / 2, S, S, 11); c.stroke(); }
      if (g.kind === 'screen' && g.s.show && g.s.show.type === 'picture') { c.save(); box(c, x - S / 2 + 5, y - S / 2 + 5, S - 10, S - 10, 5); c.clip(); picture(c, g.s.show.bytes, x - S / 2 + 5, y - S / 2 + 5, S - 10, col.ink); c.restore(); }
      else { const q = S * .56 / 24; c.save(); c.translate(x - 12 * q, y - 12 * q); if (g.kind === 'robot') { c.translate(12, 12); c.scale(q, q); c.translate(-12 / q, -12 / q); } else c.scale(q, q); c.strokeStyle = lit || new_ ? '#15181a' : col.ink; c.lineWidth = 1.9 / Math.max(.8, q * .8); c.stroke(glyph(g.kind)); c.restore(); }
      if (g.kind === 'robot') { const a = g.a || 0, r = S / 2 + 9; c.fillStyle = col.ink; c.beginPath(); c.moveTo(x + Math.cos(a) * (r + 6), y + Math.sin(a) * (r + 6)); c.lineTo(x + Math.cos(a + .2) * (r - 3), y + Math.sin(a + .2) * (r - 3)); c.lineTo(x + Math.cos(a - .2) * (r - 3), y + Math.sin(a - .2) * (r - 3)); c.fill(); }
      if (k.o && (on || !carried(g))) { const [dx, dy] = dot(g, v); c.beginPath(); c.arc(dx, dy, on ? 7 : 5, 0, TAU); c.fillStyle = on ? col.accent : col.paper; c.fill(); c.lineWidth = 2; c.strokeStyle = col.ink; c.stroke(); }
      if (carried(g)) return; c.textAlign = 'center'; c.textBaseline = 'top'; c.font = '600 13px system-ui,sans-serif'; const words = g.kind === 'screen' && g.s.show && g.s.show.type === 'text' ? show(Lab.read(g.s.show)).replace(/\s+/g, ' ').slice(0, 26) : v.s > 26 || on ? k.n : ''; if (!words) return; const w = c.measureText(words).width + 10; c.globalAlpha = .8; c.fillStyle = col.paper; box(c, x - w / 2, y + S / 2 + 4, w, 18, 5); c.fill(); c.globalAlpha = 1; c.fillStyle = col.ink; c.fillText(words, x, y + S / 2 + 7);
    }
    function pill(c, m, x, y) {
      c.save(); c.shadowColor = '#0003'; c.shadowBlur = 6; c.fillStyle = col.accent; if (m.type === 'picture') { box(c, x - 14, y - 14, 28, 28, 6); c.fill(); c.restore(); c.save(); box(c, x - 12, y - 12, 24, 24, 3); c.clip(); picture(c, m.bytes, x - 12, y - 12, 24, '#15181a'); c.restore(); return; }
      const t = m.type === 'tune' ? '♪♪' : show(new TextDecoder().decode(m.bytes.subarray(0, 40))).slice(0, 9) || '(empty)'; c.font = '600 12px system-ui,sans-serif'; const w = c.measureText(t).width + 14; box(c, x - w / 2, y - 11, w, 22, 11); c.fill(); c.restore(); c.fillStyle = '#15181a'; c.textAlign = 'center'; c.textBaseline = 'middle'; c.font = '600 12px system-ui,sans-serif'; c.fillText(t, x, y + .5);
    }
    /* Radio you can see: how strong it is everywhere, and rings that dim with distance and behind walls. */
    const bright = (dbm) => clamp((dbm + 95) / 65, 0, 1), mine = (e) => String(e.id).startsWith('lab-') && lab.get(e.id.slice(4)), noise = (e) => { const g = mine(e); return !!g && (g.kind === 'jam' || g.kind === 'oven'); };
    function waves(c, v, room, time) {
      const E = lab.ether, g = sel && sel.g, live = [...E.list.values()].filter((e) => e.on || (g && e.id === 'lab-' + g.id));
      const key = live.map((e) => `${e.id},${e.x.toFixed(1)},${e.y.toFixed(1)},${e.pw},${e.mhz}`).join() + E.walls.length + E.walls.flat().join();
      if (key !== fieldKey && time - fieldAt > .08) {
        fieldKey = key; fieldAt = time; const W = Math.ceil(room.w * 3), H = Math.ceil(room.h * 3); field = field || document.createElement('canvas'); field.width = W; field.height = H; const f = field.getContext('2d'), im = f.createImageData(W, H);
        for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) { let best = -999, bad = false; for (const e of live) { const l = E.level(e, (i + .5) / 3, (j + .5) / 3); if (l > best) { best = l; bad = noise(e); } } const o = (j * W + i) * 4, a = bright(best); im.data[o] = bad ? 214 : 38; im.data[o + 1] = bad ? 69 : 132; im.data[o + 2] = bad ? 43 : 190; im.data[o + 3] = a * a * 105; } f.putImageData(im, 0, 0);
      }
      if (field && live.length) { c.imageSmoothingEnabled = true; c.drawImage(field, v.x, v.y, room.w * v.s, room.h * v.s); }
      c.save(); c.beginPath(); c.rect(v.x, v.y, room.w * v.s, room.h * v.s); c.clip(); const N = 36, far = Math.hypot(room.w, room.h) * .7;
      for (const e of live.filter((q) => q.on).slice(0, 8)) for (let k = 0; k < 4; k++) { const r = ((time * .28 + k / 4) % 1) * far; c.strokeStyle = noise(e) ? col.bad : '#2684be'; c.lineWidth = 2; for (let i = 0; i < N; i++) { const a = i / N * TAU, m = a + TAU / N / 2, al = bright(E.level(e, e.x + Math.cos(m) * r, e.y + Math.sin(m) * r)) * (1 - r / far); if (al < .03) continue; c.globalAlpha = al; c.beginPath(); c.arc(v.x + e.x * v.s, v.y + e.y * v.s, r * v.s, a, a + TAU / N); c.stroke(); } } c.restore();
    }
    return A;
  }
  const line = (c, a, b, d, e) => { c.beginPath(); c.moveTo(a, b); c.lineTo(d, e); c.stroke(); }, box = (c, x, y, w, h, r) => { c.beginPath(); c.roundRect(x, y, w, h, r); };

  /* ---------- settings panel ---------- */
  const group = (h, label, kids) => h('div', { class: 'sb-choice', role: 'group', 'aria-label': label }, h('span', null, label), kids);
  function canvasOf(h, w, ht, label) { const c = h('canvas', { width: w * 2, height: ht * 2, class: 'sb-canvas', role: 'img', 'aria-label': label }); c.style.aspectRatio = `${w}/${ht}`; c.getContext('2d').scale(2, 2); return c; }
  /* What a message holds, as itself and as bytes. */
  function peek(h, m, raw, ontoggle) {
    if (!m) return null; let body;
    if (m.type === 'picture') { const n = Math.max(1, Math.ceil(m.bytes.length / 3)), H = Math.min(72, n) * 4; body = canvasOf(h, 96, H, 'Picture'); picture(body.getContext('2d'), m.bytes, 0, 0, 96, '#15181a'); body.classList.add('pic'); }
    else if (m.type === 'tune') { body = canvasOf(h, 260, 60, 'Tune'); const c = body.getContext('2d'), n = Math.min(48, m.bytes.length); c.fillStyle = '#15181a'; for (let i = 0; i < n; i++) { const p = m.bytes[i] % 16; if (p) c.fillRect(i * 260 / n, 58 - p * 3.6, 260 / n - 1.5, 4); } }
    else body = h('p', { class: 'sb-msg' }, show(Lab.read(m)).slice(0, 400) || '(empty)');
    return h('div', { class: 'sb-peek' }, body, raw && h('code', null, Lab.hex(m.bytes.subarray(0, 96)).replace(/(..)/g, '$1 ') + (m.bytes.length > 96 ? '…' : '')), h('button', { type: 'button', class: 'sb-link', onclick: ontoggle }, raw ? 'Hide bytes' : `Show ${m.bytes.length} bytes`));
  }
  function stars(h, r) { // every symbol the receiver heard, where noise pushed it
    const k = 150, c = canvasOf(h, k, k, 'Each dot is one received symbol'), x = c.getContext('2d'); x.strokeStyle = '#0002'; line(x, k / 2, 0, k / 2, k); line(x, 0, k / 2, k, k / 2); for (const [i, q, ok] of r.dots) { x.fillStyle = ok ? '#15181a' : '#d6452b'; x.beginPath(); x.arc(k / 2 + clamp(i, -1.9, 1.9) * k / 4, k / 2 - clamp(q, -1.9, 1.9) * k / 4, 2, 0, TAU); x.fill(); } c.classList.add('pic'); return c;
  }
  /* paint by dragging over a grid of cols x rows; get/set work on cells */
  function paintable(h, cols, rows, w, label, get, set, done) {
    const c = canvasOf(h, w, Math.round(w * rows / cols), label), x = c.getContext('2d'), d = w / cols, draw = () => { x.clearRect(0, 0, 999, 999); for (let i = 0; i < cols; i++) for (let j = 0; j < rows; j++) { x.fillStyle = get(i, j) ? '#15181a' : (i + j) % 2 ? '#0000000a' : '#00000005'; x.fillRect(i * d, j * d, d, d); } }; let ink = null;
    const at = (e) => { const r = c.getBoundingClientRect(), i = Math.floor((e.clientX - r.left) / r.width * cols), j = Math.floor((e.clientY - r.top) / r.height * rows); if (i < 0 || j < 0 || i >= cols || j >= rows) return; if (ink == null) ink = !get(i, j); set(i, j, ink); draw(); };
    c.classList.add('paint'); c.onpointerdown = (e) => { c.setPointerCapture(e.pointerId); at(e); }; c.onpointermove = (e) => { if (ink != null) at(e); }; c.onpointerup = c.onpointercancel = () => { if (ink != null) { ink = null; done(); } }; draw(); c.redraw = draw; return c;
  }
  function editor(h, lab, g, q, change) {
    const set = (v) => { lab.set(g, q.k, v); change(); }, pickFrom = (list) => { const s = h('select', { 'aria-label': q.n, onchange: (e) => set(e.target.value) }, list.length ? null : h('option', { value: '' }, 'None yet'), list.map((o) => h('option', { value: o.id, selected: o.id === g.p[q.k] }, o.name || o.id))); return s; };
    if (q.t === 'choice') { const seg = h('div', { class: 'sb-seg' + (q.o.length > 3 ? ' many' : '') }); const fill = () => seg.replaceChildren(...q.o.map(([v, n]) => h('button', { type: 'button', 'aria-pressed': String(g.p[q.k] === v), onclick() { set(v); fill(); } }, n))); fill(); return group(h, q.n, seg); }
    if (q.t === 'number') { const out = h('output', null, ''), put = (v) => { set(v); out.textContent = `${g.p[q.k]}${q.u ? ' ' + q.u : ''}`; }; const b = (n, label, d) => h('button', { type: 'button', 'aria-label': label, onclick: () => put(g.p[q.k] + d) }, n); out.textContent = `${g.p[q.k]}${q.u ? ' ' + q.u : ''}`; const s = q.max - q.min <= 60 ? 1 : 10; if (s > 1) return group(h, q.n + (q.u ? ` (${q.u})` : ''), h('input', { type: 'number', min: q.min, max: q.max, value: g.p[q.k], 'aria-label': q.n, onchange(e) { set(e.target.value); e.target.value = g.p[q.k]; } })); return group(h, q.n, h('div', { class: 'sb-step' }, b('−', `Less: ${q.n}`, -1), out, b('+', `More: ${q.n}`, 1))); }
    if (q.t === 'text') { const t = h(q.long ? 'textarea' : 'input', { 'aria-label': q.n, rows: q.long && 3, type: q.long ? null : 'text', maxlength: q.long ? 4000 : 80, oninput: (e) => lab.set(g, q.k, e.target.value), onchange: change }); t.value = g.p[q.k]; return group(h, q.n, t); }
    if (q.t === 'picture') { const b = Lab.unhex(g.p[q.k]), save = () => set(Lab.hex(b)), c = paintable(h, 24, 24, 240, 'Drawing. Drag to paint', (i, j) => b[j * 3 + (i >> 3)] & (128 >> (i & 7)), (i, j, on) => { const m = 128 >> (i & 7); if (on) b[j * 3 + (i >> 3)] |= m; else b[j * 3 + (i >> 3)] &= ~m; }, save); return group(h, q.n, [c, h('button', { type: 'button', class: 'sb-link', onclick() { b.fill(0); c.redraw(); save(); } }, 'Clear')]); }
    if (q.t === 'tune') { const b = Lab.unhex(g.p[q.k]), save = () => set(Lab.hex(b)); return group(h, q.n, [paintable(h, 16, 10, 288, 'Notes. Drag to paint', (i, j) => b[i] === 10 - j, (i, j, on) => { b[i] = on ? 10 - j : 0; }, save), h('button', { type: 'button', class: 'sb-link', onclick: () => play(b) }, 'Listen')]); }
    const l = { machine: lab.host.machines, sensor: lab.host.sensors, action: lab.host.actions }[q.t]; return group(h, q.n, pickFrom(l ? l() : []));
  }
  /* Settings for the selected gadget or wire. Returns the nodes and a function that refreshes the moving parts. */
  function panel(h, lab, lv, { change, close, connect }) {
    const s = lv.sel, back = h('button', { type: 'button', class: 'sb-link sb-back', onclick: close }, '‹ All gadgets'); let raw = false, last = null;
    if (s.w) { const a = lab.get(s.w.a), b = lab.get(s.w.b), live = h('div'), up = (force) => { const w = lab.wires.find((x) => x.id === s.w.id), m = w && w.last; if (m === last && !force) return; last = m; live.replaceChildren(...[m ? peek(h, m, raw, () => { raw = !raw; up(true); }) : h('p', { class: 'sb-hint' }, 'Nothing has passed yet.')]); }; up(true); return { nodes: [back, h('h2', null, `${Lab.KINDS[a.kind].n} to ${Lab.KINDS[b.kind].n.toLowerCase()}`), live, h('button', { type: 'button', class: 'sb-btn', onclick() { lab.cut(s.w.id); lv.select(null); change('cut a wire'); } }, 'Cut this wire')], up }; }
    const g = s.g, k = Lab.KINDS[g.kind], live = h('div', { class: 'sb-live-box' }); let was = '';
    const up = (force) => {
      const r = g.s.heard, m = g.kind === 'screen' ? g.s.show : g.s.last || g.s.got, key = `${g.s.say}|${r ? r.at : ''}`; if (!force && key === was && m === last) return; was = key; last = m;
      live.replaceChildren(...[g.s.say && h('p', { class: 'sb-hint', role: 'status' }, g.s.say), r && h('div', { class: 'sb-heard' }, stars(h, r), h('p', null, h('b', null, `${Math.round(r.rssi)} dBm`), `Signal is ${Math.abs(Math.round(r.snr))} dB ${r.snr < 0 ? 'below' : 'above'} the noise.`, h('span', null, 'Each dot is a piece of the message. Red ones were misread.'))), m && peek(h, m, raw, () => { raw = !raw; up(true); })].filter(Boolean));
    }; up(true);
    const from = lab.wires.filter((w) => w.a === g.id).length;
    return { up, nodes: [back, h('h2', null, k.n), h('p', { class: 'sb-hint' }, k.d), k.act && h('button', { type: 'button', class: 'sb-btn go wide', onclick() { lab.act(g); up(true); } }, k.act[0]), live, h('div', { class: 'sb-opts' }, k.p.map((q) => editor(h, lab, g, q, () => change(`change ${k.n.toLowerCase()}`)))),
      h('div', { class: 'sb-do end' }, k.o && h('button', { type: 'button', class: 'sb-btn', onclick: () => connect(g) }, from ? 'Add a wire' : 'Connect'), h('button', { type: 'button', class: 'sb-btn', onclick() { const n = lab.add(g.kind, g.x + 1.2, g.y + 1.2, { ...g.p }); change(`copy ${k.n.toLowerCase()}`); lv.select({ g: n }); } }, 'Copy'), h('button', { type: 'button', class: 'sb-btn', onclick() { lab.remove(g.id); lv.select(null); change(`remove ${k.n.toLowerCase()}`); } }, 'Remove'))].filter(Boolean) };
  }

  /* ---------- a floor of its own, for when the game has no floor plan to share ---------- */
  function mount(parent, lab, lvOpts) {
    const c = document.createElement('canvas'); c.className = 'lab-floor'; c.setAttribute('aria-label', 'Lab floor plan'); parent.append(c); const x = c.getContext('2d'), v = { s: 30, x: 0, y: 0 }, pts = new Map(); let W = 0, H = 0, inset = { r: 0, b: 0 }, own = false, raf = 0, t0 = performance.now(), pinch = null, moved = 0;
    const lv = create({ lab, view: () => v, ...lvOpts }), css = getComputedStyle(parent); for (const k of ['ink', 'paper', 'soft', 'dim', 'accent']) { const q = css.getPropertyValue('--sb-' + k).trim(); if (q) lv.col[k] = q; }
    function fit() { const r = lab.room(), top = 72, w = W - inset.r, h = H - inset.b - top; v.s = clamp(Math.min((w - 32) / r.w, (h - 16) / r.h), 14, 90); v.x = Math.max(16, (w - r.w * v.s) / 2); v.y = top + Math.max(0, (h - r.h * v.s) / 2); }
    function hold() { const r = lab.room(), w = W - inset.r, h = H - inset.b, m = 80; v.x = clamp(v.x, m - r.w * v.s, w - m); v.y = clamp(v.y, m - r.h * v.s, h - m); }
    function resize() { const d = Math.min(2, devicePixelRatio || 1), b = c.getBoundingClientRect(); if (!b.width) return; const first = !W; W = b.width; H = b.height; c.width = W * d; c.height = H * d; x.setTransform(d, 0, 0, d, 0, 0); if (first || !own) fit(); else hold(); }
    /* once the player has moved the view it stays theirs; it only shifts to keep the selected gadget in sight */
    function clear() { if (!own) return fit(); hold(); const g = lv.sel && lv.sel.g; if (!g) return; const x = v.x + g.x * v.s, y = v.y + g.y * v.s, m = 46; v.x += clamp(x, m, W - inset.r - m) - x; v.y += clamp(y, 72 + m, H - inset.b - m) - y; }
    function zoom(f, px, py) { const s = clamp(v.s * f, 10, 140), k = s / v.s; v.x = px - (px - v.x) * k; v.y = py - (py - v.y) * k; v.s = s; own = true; hold(); }
    const at = (e) => { const b = c.getBoundingClientRect(); return [e.clientX - b.left, e.clientY - b.top]; };
    c.onpointerdown = (e) => { const p = at(e); c.setPointerCapture(e.pointerId); pts.set(e.pointerId, p); moved = 0; if (pts.size === 1) lv.down(...p); else { lv.cancel(); const [a, b] = [...pts.values()]; pinch = Math.hypot(a[0] - b[0], a[1] - b[1]); moved = 99; } };
    c.onpointermove = (e) => { const o = pts.get(e.pointerId); if (!o) return; const p = at(e); pts.set(e.pointerId, p); if (pts.size === 2) { const [a, b] = [...pts.values()], d = Math.hypot(a[0] - b[0], a[1] - b[1]); v.x += (p[0] - o[0]) / 2; v.y += (p[1] - o[1]) / 2; if (pinch) zoom(d / pinch, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2); pinch = d; return; } if (lv.move(...p)) return; moved += Math.hypot(p[0] - o[0], p[1] - o[1]); if (moved < 7) return; own = true; v.x += p[0] - o[0]; v.y += p[1] - o[1]; hold(); };
    c.onpointerup = (e) => { if (!pts.delete(e.pointerId)) return; pinch = null; if (!lv.up() && moved < 7 && !lv.joining) lv.select(null); }; c.onpointercancel = (e) => { pts.delete(e.pointerId); lv.cancel(); pinch = null; };
    c.onwheel = (e) => { e.preventDefault(); const p = at(e); zoom(Math.exp(-e.deltaY * .0015), ...p); };
    const ro = new ResizeObserver(resize); ro.observe(c); resize();
    function frame(now) { raf = requestAnimationFrame(frame); if (c.hidden || !W) return; const r = lab.room(), k = lv.col; x.fillStyle = k.soft; x.fillRect(0, 0, W, H); x.fillStyle = k.paper; x.fillRect(v.x, v.y, r.w * v.s, r.h * v.s); x.fillStyle = '#0000000f'; for (let i = 1; i < r.w; i++) for (let j = 1; j < r.h; j++) x.fillRect(v.x + i * v.s - 1, v.y + j * v.s - 1, 2, 2);
      for (const m of lab.host.machines ? lab.host.machines() : []) if (Number.isFinite(m.x)) { x.fillStyle = '#00000014'; box(x, v.x + (m.x - .5) * v.s, v.y + (m.y - .5) * v.s, v.s, v.s, 4); x.fill(); }
      x.lineCap = 'butt'; for (const [a, b, d, e, q] of lab.host.walls ? lab.host.walls() : []) { x.strokeStyle = q === 'glass' ? '#8fb7c4' : '#8c9498'; x.lineWidth = Math.max(4, v.s * .18); line(x, v.x + a * v.s, v.y + b * v.s, v.x + d * v.s, v.y + e * v.s); } lv.draw(x, (now - t0) / 1000); }
    raf = requestAnimationFrame(frame);
    return { lv, canvas: c, fit() { own = false; fit(); }, view: v, get w() { return W - inset.r; }, get h() { return H - inset.b; }, inset(r, b) { inset = { r, b }; clear(); }, show(on) { c.hidden = !on; if (on) { resize(); } }, destroy() { cancelAnimationFrame(raf); ro.disconnect(); c.remove(); } };
  }
  return { create, mount, panel, peek, play, ICON };
})();
if (typeof module !== 'undefined') module.exports = LabView;

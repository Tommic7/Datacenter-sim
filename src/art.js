/* How equipment looks, in millimetres. Faces are drawn once per zoom level and kept; lights are drawn live on top. */
(function () {
  'use strict';
  const DC = window.DC, U = DC.U, W = DC.W, P = DC.paint, pal = DC.pal;
  const hash = DC.hash = (n) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
  const art = DC.art = {}; // art[kind] = { front(c, k), rear(c, k), lights(c, d, face, t) }

  const slots = (c, x, y, w, h, n) => { P.rect(c, 'hole', x, y, w, h, { radius: 1.4, raise: -0.8 }); c.fillStyle = pal.steelDark; for (let i = 1; i < n; i++) c.fillRect(x + (w * i) / n - 0.55, y + 0.8, 1.1, h - 1.6); };
  const grille = (c, x, y, w, h, pitch = 4.2) => { // round holes in offset rows
    P.rect(c, 'hole', x, y, w, h, { radius: 1.2, tint: pal.steelDark }); c.fillStyle = pal.hole; c.beginPath(); let r = 0;
    for (let b = y + pitch * 0.6; b < y + h - pitch * 0.4; b += pitch * 0.87, r++) for (let a = x + pitch * (r % 2 ? 1.05 : 0.6); a < x + w - pitch * 0.4; a += pitch) { c.moveTo(a + pitch * 0.33, b); c.arc(a, b, pitch * 0.33, 0, 7); } c.fill();
  };
  const screw = (c, x, y) => { P.rect(c, 'steel', x - 2.6, y - 2.6, 5.2, 5.2, { radius: 2.6, tint: '#dde6e5', raise: 0.6 }); c.strokeStyle = pal.steelDark; c.lineWidth = 0.7; c.beginPath(); c.moveTo(x - 1.5, y - 1); c.lineTo(x + 1.5, y + 1); c.stroke(); };
  const ears = (c, h) => { for (const x of [0, W - 16]) { P.rect(c, 'steel', x, 0.5, 16, h - 1, { radius: 1, raise: 1 }); screw(c, x + 8, 7.5); screw(c, x + 8, h - 7.5); } };
  const body = (c, h, tint) => { P.rect(c, 'enamel', 0, 0.5, W, h - 1, { radius: 1.5, raise: 1.4, tint: art.skin || tint || pal.face }); ears(c, h); };

  art.port = (c, p) => { // empty connector, top-left at 0,0
    const { w, h } = DC.PORT[p.type];
    if (p.type === 'c14' || p.type === 'c13') {
      P.rect(c, 'plastic', 0, 0, w, h, { radius: 1.6, tint: p.type === 'c13' ? '#58747b' : '#1a2a2f', raise: 0.7 }); c.beginPath(); c.moveTo(6, 2.4); c.lineTo(w - 6, 2.4); c.lineTo(w - 2.4, 6); c.lineTo(w - 2.4, h - 2.4); c.lineTo(2.4, h - 2.4); c.lineTo(2.4, 6); c.closePath(); c.fillStyle = p.type === 'c14' ? pal.hole : '#2c4249'; c.fill();
      c.fillStyle = p.type === 'c14' ? '#dfe7e6' : pal.hole; for (const [x, y] of [[-6.6, 0.5], [4.8, 0.5], [-0.9, -4.4]]) c.fillRect(w / 2 + x, h / 2 + y, 1.8, 5);
    } else if (p.type === 'rj45') {
      P.rect(c, 'steel', 0, 0, w, h, { radius: 0.8, tint: '#b4c2c3', raise: 0.6 }); c.save(); if (p.flip) { c.translate(0, h); c.scale(1, -1); }
      c.beginPath(); c.moveTo(1.4, 2); c.lineTo(w - 1.4, 2); c.lineTo(w - 1.4, 8.4); c.lineTo(w - 4, 8.4); c.lineTo(w - 4, 10.4); c.lineTo(4, 10.4); c.lineTo(4, 8.4); c.lineTo(1.4, 8.4); c.closePath(); c.fillStyle = pal.hole; c.fill();
      c.fillStyle = pal.brass; for (let i = 0; i < 8; i++) c.fillRect(2.6 + i * 1.08, 2, 0.5, 2.8); c.restore();
    } else if (p.type === 'sfp') { P.rect(c, 'steel', 0, 0, w, h, { radius: 0.6, tint: '#c4d0d0', raise: 0.6 }); P.rect(c, 'hole', 1.2, 1.4, w - 2.4, h - 2.8, { radius: 0.4 }); c.fillStyle = pal.brass; for (let i = 0; i < 7; i++) c.fillRect(2.7 + i * 1.3, h - 3.2, 0.6, 1.2); }
    else { P.rect(c, 'plastic', 0, 0, w, h, { radius: 0.8, tint: pal.carrier, raise: 0.6 }); for (const x of [1.4, 7.4]) { P.rect(c, 'hole', x, 2.2, 5.2, 6.6, { radius: 0.5 }); c.fillStyle = '#f2f5f4'; c.beginPath(); c.arc(x + 2.6, 5.5, 1.3, 0, 7); c.fill(); } }
  };
  art.plug = (c, p, colour) => { // the connector body on an occupied port
    const { w, h } = DC.PORT[p.type];
    if (p.type === 'c14' || p.type === 'c13') { P.shadow(c, 2, 1.6, w - 4, h - 2.4, { height: 3, radius: 3 }); P.rect(c, 'rubber', 2, 1.6, w - 4, h - 2.8, { radius: 3, tint: '#22353b', raise: 1.2 }); P.rect(c, 'rubber', w / 2 - 5, h * 0.32, 10, h * 0.56, { radius: 2.4, tint: colour }); }
    else if (p.type === 'rj45') { P.rect(c, 'plastic', 1.5, 1.8, w - 3, h - 3, { radius: 1, tint: '#d5e2e4', raise: 0.6 }); P.rect(c, 'rubber', 3, 3.4, w - 6, h - 5, { radius: 1.4, tint: colour }); }
    else { P.rect(c, 'plastic', 1.2, 1, w - 2.4, h - 2, { radius: 0.8, tint: '#eef3f3', raise: 0.6 }); for (const x of [2.4, 7.6]) P.rect(c, 'rubber', x, 2.2, 4, h - 4.2, { radius: 0.8, tint: colour }); }
  };
  Object.assign(art, { grille, body }); // for machines drawn in other files
  const live = (d) => DC.look.light(d) || pal.live;
  const ports = art.ports = (c, k) => { for (const p of k.ports) { c.save(); c.translate(p.x, p.y); art.port(c, p); c.restore(); } };
  const lamp = art.lamp = (c, x, y, r, colour) => { c.fillStyle = colour; c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); if (colour !== pal.off) { c.save(); c.globalAlpha *= 0.28; c.beginPath(); c.arc(x, y, r * 2.4, 0, 7); c.fill(); c.restore(); } };
  const flicker = (seed, t, rate = 9) => hash(Math.floor(t * rate) + seed * 17) > 0.42;

  /* ---------- machines ---------- */
  const DRIVE = { compute: { n: 8, cols: 8, x: 92, w: 37, h: 34, y: 5 }, storage: { n: 12, cols: 4, x: 24, w: 98, h: 26.5, y: 4 } };
  DC.driveBox = (kind, i) => { const g = DRIVE[kind]; return { x: g.x + (i % g.cols) * (g.w + 2), y: g.y + Math.floor(i / g.cols) * (g.h + 1.2), w: g.w, h: g.h }; };
  const bay = (c, b, tall) => {
    P.rect(c, 'plastic', b.x, b.y, b.w, b.h, { radius: 1.6, tint: '#33505a', raise: 1.2 });
    if (tall) { P.rect(c, 'plastic', b.x + 3, b.y + 3, b.w - 6, 7, { radius: 2, tint: '#5f7d85', raise: 0.8 }); grille(c, b.x + 4, b.y + 13, b.w - 8, b.h - 20, 3.6); } else { P.rect(c, 'plastic', b.x + 3, b.y + 3, 12, b.h - 6, { radius: 2, tint: '#5f7d85', raise: 0.8 }); grille(c, b.x + 19, b.y + 4, b.w - 34, b.h - 8, 4); }
  };
  const server = (big) => ({
    front(c, k) {
      const h = k.u * U; body(c, h); if (!big) { grille(c, 24, 7, 58, h - 14, 4.6); grille(c, 408, 7, 38, h - 14, 4.6); } else grille(c, 426, 6, 32, h - 12, 4.6);
      for (let i = 0; i < k.drives; i++) bay(c, DC.driveBox(k.kind, i), !big); P.rect(c, 'plastic', W - 12.5, h / 2 - 5, 9, 10, { radius: 4.5, tint: '#e8efee', raise: 1 });
    },
    rear(c, k) {
      const h = k.u * U, y = h - U; body(c, h, pal.steel); for (const x of [22, 100]) { P.rect(c, 'steel', x, y + 3, 74, U - 6, { radius: 1.4, tint: '#b9c7c8', raise: 1 }); grille(c, x + 43, y + 7, 26, U - 14, 3.8); P.rect(c, 'plastic', x + 14, y + 36.5, 24, 3.6, { radius: 1.6, tint: pal.violet }); }
      grille(c, 180, y + 5, 100, 15, 3.8); for (const x of [288, 376]) { P.rect(c, 'steel', x, y + 4, 84, U - 8, { radius: 1, tint: '#a9b9ba', raise: 0.8 }); grille(c, x + 5, y + 9, 68, U - 18, 4.2); }
      if (big) { for (let i = 0; i < 4; i++) { P.rect(c, 'steel', 24 + i * 110, 4, 105, U - 8, { radius: 1.4, tint: '#a9b9ba', raise: 0.8 }); grille(c, 29 + i * 110, 8, 95, U - 16, 4.4); } } ports(c, k);
    },
    lights(c, d, face, t) {
      const k = DC.kind(d), on = DC.running(d), h = k.u * U;
      if (face === 'front') { lamp(c, W - 8, h / 2, 1.8, on ? live(d) : d.rack && DC.powered(d) && DC.inlets(d).length ? pal.warn : pal.off); for (let i = 0; i < k.drives; i++) { const b = DC.driveBox(k.kind, i); lamp(c, b.x + b.w - 5, b.y + b.h - 4.4, 1.2, on && flicker(i + d.id.length * 7 + d.slot * 3, t) ? live(d) : pal.off); } }
      else { DC.inlets(d).forEach((n, i) => lamp(c, (i ? 112 : 34) - 6, h - U + 10, 1.5, n.from && DC.live(n.from) ? pal.live : pal.off)); links(c, d, t, on); }
    },
  });
  const links = (c, d, t, on) => { DC.kind(d).ports.forEach((p, i) => { if (p.type === 'c14' || p.type === 'c13') return; const cable = DC.cableAt(`${d.id}:${p.id}`); if (!cable) return; const o = DC.owner(DC.other(cable, `${d.id}:${p.id}`)), up = on && o && !DC.unlit(cable) && (DC.running(o) || DC.kind(o).fixed); const s = DC.PORT[p.type]; lamp(c, p.x + s.w / 2, p.flip ? p.y - 2 : p.y + s.h + 1.8, 0.95, up ? (flicker(i + 3, t, 12) ? pal.live : '#1d6b4c') : pal.warn); }); };
  art.links = links;
  art.compute = server(false); art.storage = server(true);
  art.switch = {
    front(c, k) { body(c, U, pal.steelDark); for (let i = 0; i < 4; i++) { P.rect(c, 'plastic', 60 + i * 92, 5, 86, U - 10, { radius: 3, tint: '#2b444c', raise: 1 }); grille(c, 66 + i * 92, 9, 74, U - 18, 5.4); } },
    rear(c, k) { body(c, U, pal.steelDark); grille(c, 408, 8, 48, U - 16, 4.6); P.rect(c, 'plastic', 320, 4, 82, U - 8, { radius: 1.4, tint: '#2b444c' }); ports(c, k); },
    lights(c, d, face, t) { const on = DC.running(d); if (face === 'front') lamp(c, 40, U / 2, 1.8, on ? live(d) : pal.off); else { lamp(c, 72, 22, 1.6, on ? live(d) : pal.off); links(c, d, t, on); } },
  };
  art.carrier = {
    front(c) { body(c, U); slots(c, 60, 15, 360, 14, 40); },
    rear(c, k) { body(c, U); P.rect(c, 'enamel', 210, 11, 236, 23, { radius: 2, tint: '#f4f7f6' }); DC.text(c, 'Carrier fibre, lines 1 to 4', 328, 23, 12, { align: 'center', fill: '#14343c', weight: 600 }); ports(c, k); },
    lights(c, d, face, t) { if (face === 'rear') links(c, d, t, true); },
  };
  art.blank = { front(c) { P.rect(c, 'enamel', 0, 0.5, W, U - 1, { radius: 1.5, raise: 1.2, tint: art.skin }); for (const x of [8, W - 8]) { screw(c, x, 7.5); screw(c, x, U - 7.5); } }, rear(c) { P.rect(c, 'steel', 0, 0.5, W, U - 1, { radius: 1, tint: pal.steelDark }); }, lights() {} };
  art.strip = {
    front() {}, rear(c, k) { P.rect(c, 'enamel', 0, 0, k.w, k.h, { radius: 4, tint: '#2f4c55', raise: 2 }); P.rect(c, 'glass', 9, 18, k.w - 18, 26, { radius: 2, tint: '#0c1f25', raise: -1 }); P.rect(c, 'plastic', 14, 52, k.w - 28, 22, { radius: 2, tint: '#0c1f25', raise: -1 }); ports(c, k); },
    lights(c, d) {
      const up = DC.state.feeds[d.side].up && !d.tripped, w = DC.loads()[d.id] || 0; c.fillStyle = d.side === 'A' ? pal.feedA : pal.feedB; c.beginPath(); c.roundRect(0, 0, 46, 10, [4, 4, 0, 0]); c.fill(); DC.text(c, 'Feed ' + d.side, 23, 5.4, 7.5, { align: 'center', fill: '#fff', weight: 700 });
      DC.text(c, up ? (w / 230).toFixed(1) + ' A' : 'off', 23, 31.5, 11, { align: 'center', fill: up ? '#9df3cf' : '#ffb27a', weight: 600 }); P.rect(c, 'plastic', 17, d.tripped ? 63 : 54, 12, 9, { radius: 1.5, tint: d.tripped ? pal.warn : '#dfe9e8', raise: 1 }); lamp(c, 23, 84, 1.8, up ? pal.live : pal.off);
    },
  };

  /* ---------- sprites ---------- */
  let sprites = {}; const clear = () => { sprites = {}; DC.clearStills(); }; if (document.fonts) document.fonts.addEventListener('loadingdone', clear); DC.on('palette', clear); DC.on('settings', clear); DC.clearSprites = clear;
  /* part: 'body' for the parts that never change, 'lights' for those that do, or nothing for both */
  DC.drawMachine = (c, d, face, view, part) => {
    if (part === 'lights') { if (art[d.kind].lights) art[d.kind].lights(c, d, face, view.time); return; }
    const k = DC.kind(d), a = art[d.kind], w = k.w || W, h = k.h || k.u * U, want = view.s * view.dpr, r = Math.min(8, Math.pow(2, Math.ceil(Math.log2(want) * 2) / 2)), key = `${d.kind} ${face} ${r} ${DC.look.key(d)}`;
    if (!sprites[key]) { const el = document.createElement('canvas'); el.width = Math.ceil(w * r); el.height = Math.ceil(h * r); const q = el.getContext('2d'); q.scale(el.width / w, el.height / h); art.skin = DC.look.face(d); (a[face] || a.front)(q, k); art.skin = null; sprites[key] = el; if (Object.keys(sprites).length > 60) { const el2 = sprites[key]; sprites = { [key]: el2 }; } }
    c.drawImage(sprites[key], 0, 0, w, h); if (a.lights && !part) a.lights(c, d, face, view.time);
  };
})();

/* How equipment looks, in millimetres. Faces are drawn once per zoom level and kept; lights are drawn live on top. */
(function () {
  'use strict';
  const DC = window.DC, U = DC.U, W = DC.W, P = DC.paint, pal = DC.pal, view = DC.view;
  const hash = DC.hash = (n) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
  const art = DC.art = {}; // art[kind] = { front(c, k), rear(c, k), lights(c, d, face, t) }

  /* ---------- shared parts: other files that draw machines should use these too (DC.art.kit) ---------- */
  const shade = (hex, k) => { const n = parseInt(hex.slice(1), 16), t = k < 0 ? 0 : 255, a = Math.abs(k); return '#' + [n >> 16, (n >> 8) & 255, n & 255].map((v) => Math.round(v + (t - v) * a).toString(16).padStart(2, '0')).join(''); };
  const bright = (hex) => { const n = parseInt(hex.slice(1), 16); return ((n >> 16) * 0.3 + ((n >> 8) & 255) * 0.59 + (n & 255) * 0.11) / 255; };
  const BAY = '#3b414d', DARK = '#434956';
  /* what the player painted: DC.look comes from the customising file and may be missing */
  const look = (name, thing) => (DC.look && DC.look[name] && DC.look[name](thing)) || null;
  const healthy = (d) => look('light', d) || pal.live;
  const vents = (c, x, y, w, h, pitch = 7) => { // upright slots with round ends
    const n = Math.max(1, Math.floor(w / pitch)), gap = (w - n * pitch) / 2, wide = pitch * 0.5; c.fillStyle = pal.hole; c.globalAlpha = 0.86; c.beginPath(); for (let i = 0; i < n; i++) c.roundRect(x + gap + i * pitch + (pitch - wide) / 2, y, wide, h, wide / 2); c.fill(); c.globalAlpha = 1;
  };
  const screw = (c, x, y, face) => { c.fillStyle = shade(face, bright(face) > 0.45 ? -0.22 : 0.3); c.beginPath(); c.arc(x, y, 2.5, 0, 7); c.fill(); c.fillStyle = shade(face, -0.62); c.beginPath(); for (let i = 0; i < 6; i++) c.lineTo(x + Math.cos(i * 1.0472) * 1.25, y + Math.sin(i * 1.0472) * 1.25); c.fill(); };
  /* a plate with its two mounting ears folded from the same sheet */
  const body = (c, h, tint) => {
    tint = tint || pal.face; P.rect(c, 'enamel', 0, 0.6, W, h - 1.2, { radius: 2, raise: 1, tint });
    c.fillStyle = shade(tint, -0.2); c.globalAlpha = 0.7; c.fillRect(16, 2, 0.8, h - 4); c.fillRect(W - 16.8, 2, 0.8, h - 4); c.globalAlpha = 1; for (const x of [8, W - 8]) { screw(c, x, 8, tint); screw(c, x, h - 8, tint); }
  };
  const inset = (c, x, y, w, h, tint) => P.rect(c, 'plastic', x, y, w, h, { radius: 2.4, tint, raise: 0.7 });
  const plate = (d, own) => look('face', d) || own || pal.face;
  /* the name on a strip of label tape, once it is large enough to read */
  const tag = (c, d, x, y, w, h = 9) => {
    const s = c.getTransform().a / (view.dpr || 1); if (!d.name || s < 0.95) return; c.fillStyle = '#fbfbf8'; c.beginPath(); c.roundRect(x, y, w, h, 1.2); c.fill();
    c.font = `600 ${h * 0.66}px "Familjen Grotesk", Arial, sans-serif`; let t = d.name; while (t.length > 3 && c.measureText(t).width > w - 4) t = t.slice(0, -1); if (t !== d.name) t = t.slice(0, -1).trim() + '…'; DC.text(c, t, x + w / 2, y + h * 0.54, h * 0.66, { align: 'center', weight: 600, fill: '#2b2f38' });
  };

  art.port = (c, p) => { // empty connector, top-left at 0,0
    const { w, h } = DC.PORT[p.type];
    if (p.type === 'c14' || p.type === 'c13') {
      P.rect(c, 'plastic', 0, 0, w, h, { radius: 1.6, tint: p.type === 'c13' ? '#626877' : '#20232b', raise: 0.7 }); c.beginPath(); c.moveTo(6, 2.4); c.lineTo(w - 6, 2.4); c.lineTo(w - 2.4, 6); c.lineTo(w - 2.4, h - 2.4); c.lineTo(2.4, h - 2.4); c.lineTo(2.4, 6); c.closePath(); c.fillStyle = p.type === 'c14' ? pal.hole : '#343944'; c.fill();
      c.fillStyle = p.type === 'c14' ? '#e8e9ec' : pal.hole; for (const [x, y] of [[-6.6, 0.5], [4.8, 0.5], [-0.9, -4.4]]) c.fillRect(w / 2 + x, h / 2 + y, 1.8, 5);
    } else if (p.type === 'rj45') {
      P.rect(c, 'steel', 0, 0, w, h, { radius: 0.8, tint: '#bdbfc6', raise: 0.6 }); c.save(); if (p.flip) { c.translate(0, h); c.scale(1, -1); }
      c.beginPath(); c.moveTo(1.4, 2); c.lineTo(w - 1.4, 2); c.lineTo(w - 1.4, 8.4); c.lineTo(w - 4, 8.4); c.lineTo(w - 4, 10.4); c.lineTo(4, 10.4); c.lineTo(4, 8.4); c.lineTo(1.4, 8.4); c.closePath(); c.fillStyle = pal.hole; c.fill();
      c.fillStyle = pal.brass; for (let i = 0; i < 8; i++) c.fillRect(2.6 + i * 1.08, 2, 0.5, 2.8); c.restore();
    } else if (p.type === 'sfp') { P.rect(c, 'steel', 0, 0, w, h, { radius: 0.6, tint: '#cdcfd4', raise: 0.6 }); P.rect(c, 'hole', 1.2, 1.4, w - 2.4, h - 2.8, { radius: 0.4 }); c.fillStyle = pal.brass; for (let i = 0; i < 7; i++) c.fillRect(2.7 + i * 1.3, h - 3.2, 0.6, 1.2); }
    else { P.rect(c, 'plastic', 0, 0, w, h, { radius: 0.8, tint: pal.carrier, raise: 0.6 }); for (const x of [1.4, 7.4]) { P.rect(c, 'hole', x, 2.2, 5.2, 6.6, { radius: 0.5 }); c.fillStyle = '#fafbfb'; c.beginPath(); c.arc(x + 2.6, 5.5, 1.3, 0, 7); c.fill(); } }
  };
  art.plug = (c, p, colour) => { // the connector body on an occupied port
    const { w, h } = DC.PORT[p.type];
    if (p.type === 'c14' || p.type === 'c13') { P.shadow(c, 2, 1.6, w - 4, h - 2.4, { height: 3, radius: 3 }); P.rect(c, 'rubber', 2, 1.6, w - 4, h - 2.8, { radius: 3, tint: '#292d36', raise: 1.2 }); P.rect(c, 'rubber', w / 2 - 5, h * 0.32, 10, h * 0.56, { radius: 2.4, tint: colour }); }
    else if (p.type === 'rj45') { P.rect(c, 'plastic', 1.5, 1.8, w - 3, h - 3, { radius: 1, tint: '#e0e2e6', raise: 0.6 }); P.rect(c, 'rubber', 3, 3.4, w - 6, h - 5, { radius: 1.4, tint: colour }); }
    else { P.rect(c, 'plastic', 1.2, 1, w - 2.4, h - 2, { radius: 0.8, tint: '#f7f7f8', raise: 0.6 }); for (const x of [2.4, 7.6]) P.rect(c, 'rubber', x, 2.2, 4, h - 4.2, { radius: 0.8, tint: colour }); }
  };
  const ports = (c, k) => { for (const p of k.ports) { c.save(); c.translate(p.x, p.y); art.port(c, p); c.restore(); } };
  const glows = {}; const glow = (colour) => { if (glows[colour]) return glows[colour]; const el = document.createElement('canvas'); el.width = el.height = 48; const g = el.getContext('2d'), r = g.createRadialGradient(24, 24, 0, 24, 24, 24), n = parseInt(colour.slice(1), 16), at = (a) => `rgba(${n >> 16},${(n >> 8) & 255},${n & 255},${a})`; r.addColorStop(0, at(0.55)); r.addColorStop(0.4, at(0.2)); r.addColorStop(1, at(0)); g.fillStyle = r; g.fillRect(0, 0, 48, 48); return (glows[colour] = el); };
  /* level 0..1 dims a lamp without switching it off */
  const lamp = art.lamp = (c, x, y, r, colour, level = 1) => {
    if (colour === pal.off) { c.fillStyle = colour; c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); return; }
    if (level < 1) { c.fillStyle = shade(colour, -0.6); c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); } const a = c.globalAlpha; c.globalAlpha = a * level; if (colour[0] === '#') c.drawImage(glow(colour), x - r * 4, y - r * 4, r * 8, r * 8); c.fillStyle = colour; c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); c.globalAlpha = a;
  };
  /* Activity: a lamp that rests lit and dips softly, more often the harder the machine works. */
  const beat = (seed, t, load = 0.5) => { if (DC.settings.calm) return 1; const s = t * 3.2 + hash(seed) * 9, n = Math.floor(s), f = s - n; return hash(n + seed * 17.3) < 0.15 + load * 0.55 ? 1 - 0.75 * Math.sin(Math.PI * f) ** 2 : 1; };
  const busy = (d) => { try { return Math.max(0, Math.min(1, DC.busy(d) || 0)); } catch { return 0.4; } };

  /* ---------- machines ---------- */
  /* Where drives sit, worked out from the machine's own numbers, so a machine a player designed gets a proper face too.
     Low machines carry them upright in one row, taller ones lie them down in rows of three to a unit and a half. */
  DC.driveBox = (kind, i) => {
    const k = typeof kind === 'string' ? DC.catalog[kind] : kind, n = Math.max(1, k.drives || 1);
    if (k.u === 1) { const gap = 2.4, w = Math.min(44, (344 - gap * (n - 1)) / n); return { x: 94 + i * (w + gap), y: 5.5, w, h: 33.5 }; }
    const rows = Math.max(1, Math.floor((k.u * U - 7) / 27)), cols = Math.max(4, Math.ceil(n / rows)), w = 374 / cols - 2, h = (k.u * U - 8) / rows - 1.4; return { x: 23 + (i % cols) * (w + 2), y: 4.7 + Math.floor(i / cols) * (h + 1.4), w, h };
  };
  const LATCH = { compute: '#4b86e6', storage: '#e3a52f', gpu: '#45b37d' }; // the part you squeeze to take a drive out, one colour for each sort of machine
  const bay = (c, b, latch) => {
    P.rect(c, 'plastic', b.x, b.y, b.w, b.h, { radius: 2.2, tint: BAY, raise: 0.7 }); c.fillStyle = latch; c.beginPath();
    if (b.h > b.w) c.roundRect(b.x + 3, b.y + 3, b.w - 6, 4, 2); else c.roundRect(b.x + 3.2, b.y + 4, 4, b.h - 8, 2); c.fill();
    if (b.h > b.w) vents(c, b.x + 4, b.y + 11, b.w - 8, b.h - 19, 6); else if (b.h > b.w * 0.6) vents(c, b.x + 11, b.y + 7, b.w - 16, b.h - 17, 6); else vents(c, b.x + 13, b.y + 6, b.w - 27, b.h - 12, 7);
  };
  const boxOf = (k) => (i) => DC.driveBox(DC.catalog[k.kind] ? k.kind : k, i);
  const server = (big) => ({
    front(c, k, d) {
      const h = k.u * U, tint = plate(d), at = boxOf(k); body(c, h, tint); const latch = LATCH[k.kind] || LATCH[big ? 'storage' : 'compute'];
      if (k.u === 1) { vents(c, 24, 22, 62, 14); const last = at(Math.max(0, (k.drives || 1) - 1)); if (last.x + last.w < 404) vents(c, last.x + last.w + 8, 9, 452 - last.x - last.w - 6, h - 18); }
      for (let i = 0; i < (k.drives || 0); i++) bay(c, at(i), latch); if (k.u > 1) vents(c, 400, 10, 60, h - 32);
    },
    rear(c, k, d) {
      const h = k.u * U, y = h - U, tint = shade(plate(d), -0.12); body(c, h, tint);
      for (const x of [22, 100]) { P.rect(c, 'steel', x, y + 3.5, 74, U - 7, { radius: 2, tint: '#c6cad2', raise: 0.7 }); vents(c, x + 45, y + 8, 25, U - 16); c.fillStyle = LATCH.compute; c.beginPath(); c.roundRect(x + 14, y + 36, 24, 3.2, 1.6); c.fill(); }
      vents(c, 182, y + 7, 92, 12); for (const x of [288, 376]) { P.rect(c, 'steel', x, y + 4.5, 84, U - 9, { radius: 2, tint: '#c6cad2', raise: 0.6 }); vents(c, x + 6, y + 10, 72, U - 20); }
      for (let r = 0; r < k.u - 1; r++) for (let i = 0; i < 4; i++) { P.rect(c, 'steel', 24 + i * 110, 4.5 + r * U, 105, U - 9, { radius: 2, tint: '#c6cad2', raise: 0.6 }); vents(c, 30 + i * 110, 10 + r * U, 93, U - 20); } ports(c, k);
    },
    lights(c, d, face, t) {
      const k = DC.kind(d), on = DC.running(d), h = k.u * U, at = boxOf(k), load = on ? busy(d) : 0, green = healthy(d);
      if (face === 'front') {
        lamp(c, W - 8, h / 2, 2.1, on ? green : d.rack && DC.powered(d) && DC.inlets(d).length ? pal.warn : pal.off); for (let i = 0; i < (k.drives || 0); i++) { const b = at(i); lamp(c, b.x + b.w - 5, b.y + b.h - 4.6, 1.25, on ? green : pal.off, on ? beat(i + d.id.length * 7 + d.slot * 3, t, load) : 1); }
        if (k.u === 1) tag(c, d, 24, 8, 62); else tag(c, d, 399, h - 16, 62);
      } else { DC.inlets(d).forEach((n, i) => lamp(c, (i ? 112 : 34) - 6, h - U + 10, 1.5, n.from && DC.live(n.from) ? green : pal.off)); links(c, d, t, on); }
    },
  });
  const links = (c, d, t, on) => { const load = busy(d); DC.kind(d).ports.forEach((p, i) => { if (p.type === 'c14' || p.type === 'c13') return; const cable = DC.cableAt(`${d.id}:${p.id}`); if (!cable) return; const o = DC.owner(DC.other(cable, `${d.id}:${p.id}`)), up = on && o && !DC.unlit(cable) && (DC.running(o) || DC.kind(o).fixed); const s = DC.PORT[p.type]; lamp(c, p.x + s.w / 2, p.flip ? p.y - 2 : p.y + s.h + 1.8, 0.95, up ? healthy(d) : pal.warn, up ? beat(i + 3, t, 0.4 + load * 0.6) : 1); }); };
  art.links = links;
  art.compute = server(false); art.storage = server(true);
  art.switch = {
    front(c, k, d) { body(c, U, plate(d, DARK)); vents(c, 118, 12, 330, U - 24, 8); },
    rear(c, k, d) { body(c, U, plate(d, DARK)); inset(c, 87, 4.5, 215, U - 9, '#353b46'); inset(c, 320, 4.5, 82, U - 9, '#353b46'); vents(c, 412, 11, 46, U - 22); ports(c, k); },
    lights(c, d, face, t) { const on = DC.running(d); if (face === 'front') { lamp(c, W - 8, U / 2, 2.1, on ? healthy(d) : pal.off); tag(c, d, 26, 17, 62, 10); } else { lamp(c, 72, 22, 1.6, on ? healthy(d) : pal.off); links(c, d, t, on); } },
  };
  art.carrier = {
    front(c, k, d) { body(c, U, plate(d)); c.fillStyle = pal.carrier; c.beginPath(); c.roundRect(60, 14, 4, 16, 2); c.fill(); DC.text(c, 'Carrier fibre', 72, 23, 13, { fill: bright(plate(d)) > 0.45 ? '#232733' : '#f1f3f6', weight: 600 }); },
    rear(c, k, d) { body(c, U, plate(d)); DC.text(c, 'Carrier fibre, lines 1 to 4', 214, 23, 13, { fill: bright(plate(d)) > 0.45 ? '#232733' : '#f1f3f6', weight: 600 }); ports(c, k); },
    lights(c, d, face, t) { if (face === 'rear') links(c, d, t, true); },
  };
  art.blank = { front(c, k, d) { const t = plate(d); P.rect(c, 'enamel', 0, 0.6, W, U - 1.2, { radius: 2, raise: 0.8, tint: t }); for (const x of [8, W - 8]) { screw(c, x, 8, t); screw(c, x, U - 8, t); } }, rear(c, k, d) { P.rect(c, 'steel', 0, 0.6, W, U - 1.2, { radius: 2, tint: shade(plate(d), -0.35) }); }, lights() {} };
  art.strip = {
    front() {}, rear(c, k) { P.rect(c, 'enamel', 0, 0, k.w, k.h, { radius: 6, tint: '#4f5663', raise: 1.2 }); P.rect(c, 'glass', 7, 17, k.w - 14, 26, { radius: 3, tint: '#171a21', raise: -0.6 }); P.rect(c, 'plastic', 14, 52, k.w - 28, 22, { radius: 3, tint: '#171a21', raise: -0.6 }); ports(c, k); },
    lights(c, d) {
      const up = DC.state.feeds[d.side].up && !d.tripped, w = DC.loads()[d.id] || 0; c.fillStyle = d.side === 'A' ? pal.feedA : pal.feedB; c.beginPath(); c.roundRect(0, 0, 46, 11, [6, 6, 0, 0]); c.fill(); DC.text(c, 'Feed ' + d.side, 23, 6, 8, { align: 'center', fill: '#fff', weight: 700 });
      DC.text(c, up ? (w / 230).toFixed(1) + ' A' : 'off', 23, 30.5, 11, { align: 'center', fill: up ? '#a9efd0' : '#ffb27a', weight: 600 }); P.rect(c, 'plastic', 17, d.tripped ? 63 : 54, 12, 9, { radius: 2, tint: d.tripped ? pal.warn : '#eceef2', raise: 0.7 }); lamp(c, 23, 84, 1.8, up ? pal.live : pal.off);
    },
  };
  art.kit = { body, vents, inset, screw, shade, bright, plate, tag, healthy, lamp, beat, busy, ports, bay, LATCH, DARK };

  /* ---------- sprites ---------- */
  let sprites = {}; const clear = () => { sprites = {}; DC.clearStills(); }; if (document.fonts) document.fonts.addEventListener('loadingdone', clear); DC.on('palette', clear); DC.on('settings', clear); DC.clearSprites = clear;
  /* part: 'body' for the parts that never change, 'lights' for those that do, or nothing for both */
  DC.drawMachine = (c, d, face, view, part) => {
    if (part === 'lights') { if (art[d.kind].lights) art[d.kind].lights(c, d, face, view.time); return; }
    const k = DC.kind(d), a = art[d.kind], w = k.w || W, h = k.h || k.u * U, want = view.s * view.dpr, r = Math.min(8, Math.pow(2, Math.ceil(Math.log2(want) * 2) / 2)), key = `${d.kind} ${face} ${r} ${DC.look && DC.look.key ? DC.look.key(d) : ''}`;
    if (!sprites[key]) { const el = document.createElement('canvas'); el.width = Math.ceil(w * r); el.height = Math.ceil(h * r); const q = el.getContext('2d'); q.scale(el.width / w, el.height / h); (a[face] || a.front)(q, k, d); sprites[key] = el; if (Object.keys(sprites).length > 60) { const el2 = sprites[key]; sprites = { [key]: el2 }; } }
    c.drawImage(sprites[key], 0, 0, w, h); if (a.lights && !part) a.lights(c, d, face, view.time);
  };
})();

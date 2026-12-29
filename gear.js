/* Rack hardware, drawn in millimetres. 1U = 44.45 mm, panel = 482.6 mm.
   S is the current scale in device pixels per mm and gates fine detail. */
const U = 44.45, PW = 482.6;
let S = 1;               // px per mm of the pass being drawn
let LEDS = [], FANS = []; // collected during a static pass, animated afterwards
let OX = 0, OY = 0;      // origin of the device being drawn, for LEDS and FANS

const hash = (n) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const lin = (c, x0, y0, x1, y1, ...st) => {
  const g = c.createLinearGradient(x0, y0, x1, y1);
  st.forEach((s, i) => g.addColorStop(i / (st.length - 1), s));
  return g;
};
const rr = (c, x, y, w, h, r, f) => { c.beginPath(); c.roundRect(x, y, w, h, r); if (f) { c.fillStyle = f; c.fill(); } };
const box = (c, x, y, w, h, f) => { c.fillStyle = f; c.fillRect(x, y, w, h); };
const txt = (c, s, x, y, size, f, align = 'left', wt = 600) => {
  if (size * S < 3.2) return;
  c.font = `${wt} ${size}px "Barlow Semi Condensed",Barlow,Arial,sans-serif`;
  c.textAlign = align; c.textBaseline = 'middle'; c.fillStyle = f; c.fillText(s, x, y);
};

/* ---------- procedural materials ---------- */
const mk = (w, h) => { const k = document.createElement('canvas'); k.width = w; k.height = h; return k; };
const brushed = (() => {
  const k = mk(256, 256), c = k.getContext('2d'), d = c.createImageData(256, 256);
  for (let y = 0; y < 256; y++) {
    let v = 0; const row = (hash(y) - .5) * 26;
    for (let x = 0; x < 256; x++) {
      v = v * .9 + (Math.random() - .5) * 16;
      const n = row + v + (Math.random() - .5) * 16, i = (y * 256 + x) * 4;
      d.data[i] = d.data[i + 1] = d.data[i + 2] = n > 0 ? 255 : 0; d.data[i + 3] = Math.min(60, Math.abs(n));
    }
  }
  c.putImageData(d, 0, 0); return k;
})();
const powder = (() => {
  const k = mk(256, 256), c = k.getContext('2d'), d = c.createImageData(256, 256);
  for (let i = 0; i < d.data.length; i += 4) {
    const n = Math.random() - .5; d.data[i] = d.data[i + 1] = d.data[i + 2] = n > 0 ? 255 : 0; d.data[i + 3] = Math.abs(n) * 50;
  }
  c.putImageData(d, 0, 0); return k;
})();
const texture = (c, img, x, y, w, h, mm = 60, a = 1) => {
  const p = c.createPattern(img, 'repeat'); p.setTransform(new DOMMatrix().scale(mm / 256));
  c.globalAlpha *= a; c.fillStyle = p; c.fillRect(x, y, w, h); c.globalAlpha /= a;
};
const hexCache = {};
/* perforated steel: hexagonal holes with a lit lower lip, tiled at a resolution near the current zoom */
function mesh(c, x, y, w, h, pitch = 5, steel = '#3b3e41', hole = '#070809') {
  const r = Math.min(32, Math.max(2, 2 ** Math.round(Math.log2(S * 1.2)))), key = [r, pitch, steel, hole].join();
  let t = hexCache[key];
  if (!t) {
    const tw = Math.max(4, Math.round(pitch * r)), th = Math.max(6, Math.round(pitch * 1.732 * r));
    t = hexCache[key] = mk(tw, th); const k = t.getContext('2d');
    k.fillStyle = steel; k.fillRect(0, 0, tw, th);
    const hx = (cx, cy, rad, f) => { k.beginPath(); for (let i = 0; i < 6; i++) k.lineTo(cx + rad * Math.sin(i * Math.PI / 3), cy + rad * Math.cos(i * Math.PI / 3)); k.closePath(); k.fillStyle = f; k.fill(); };
    const R = tw * .5;
    for (const [cx, cy] of [[0, 0], [tw, 0], [0, th], [tw, th], [tw / 2, th / 2]]) {
      hx(cx, cy + tw * .045, R, 'rgba(255,255,255,.22)'); hx(cx, cy, R * .95, hole);
    }
  }
  const p = c.createPattern(t, 'repeat'); p.setTransform(new DOMMatrix().translate(x, y).scale(pitch / t.width, pitch * 1.732 / t.height));
  c.fillStyle = p; c.fillRect(x, y, w, h);
  c.fillStyle = lin(c, 0, y, 0, y + h, 'rgba(0,0,0,.45)', 'rgba(0,0,0,0)', 'rgba(255,255,255,.05)'); c.fillRect(x, y, w, h);
}
function plate(c, x, y, w, h, a = '#4a4d50', b = '#2b2d30', r = .8) {
  c.save(); rr(c, x, y, w, h, r); c.clip();
  box(c, x, y, w, h, lin(c, 0, y, 0, y + h, a, b));
  if (S > .5) texture(c, brushed, x, y, w, h, 90, .55);
  box(c, x, y, w, Math.min(.7, h * .1), 'rgba(255,255,255,.35)');
  box(c, x, y + h - .8, w, .8, 'rgba(0,0,0,.55)');
  c.restore();
}
const well = (c, x, y, w, h, r = .6) => { // recess with a shadowed top and lit bottom lip
  rr(c, x - .4, y - .4, w + .8, h + 1.1, r, 'rgba(255,255,255,.2)');
  rr(c, x, y, w, h, r, lin(c, 0, y, 0, y + h, '#020303', '#15181a'));
};
function screw(c, x, y, r = 2.6) {
  if (S * r < 1.2) { c.beginPath(); c.arc(x, y, r, 0, 7); c.fillStyle = '#8f9496'; c.fill(); return; }
  c.beginPath(); c.arc(x + .3, y + .6, r * 1.12, 0, 7); c.fillStyle = 'rgba(0,0,0,.5)'; c.fill();
  c.beginPath(); c.arc(x, y, r, 0, 7); c.fillStyle = lin(c, x - r, y - r, x + r, y + r, '#f1f3f3', '#9da2a4', '#5b6063'); c.fill();
  c.save(); c.translate(x, y); c.rotate(hash(x * 3 + y) * 3); c.strokeStyle = '#1d2022'; c.lineWidth = r * .32; c.lineCap = 'round';
  c.beginPath(); c.moveTo(-r * .55, 0); c.lineTo(r * .55, 0); c.moveTo(0, -r * .55); c.lineTo(0, r * .55); c.stroke(); c.restore();
}
function led(c, x, y, w, h, col, mode = 'on') {
  rr(c, x - .25, y - .25, w + .5, h + .5, .3, '#0a0b0c');
  rr(c, x, y, w, h, .25, '#2c3332');
  if (mode !== 'off') LEDS.push({ x: OX + x, y: OY + y, w, h, col, mode, sd: hash(LEDS.length + OX + OY * 3.1) * 100 });
}
const GRN = '#4dff88', AMB = '#ffa21f', BLU = '#4ab4ff', WHT = '#e8f4ff';

/* ---------- connectors ---------- */
function rj45(c, x, y, up, st) { // 14 x 12.4
  rr(c, x, y, 13.6, 12.4, .5, lin(c, 0, y, 0, y + 12.4, '#d3d6d7', '#83898c'));
  c.save(); if (up) { c.translate(0, 2 * y + 12.4); c.scale(1, -1); }
  c.beginPath(); // jack opening with the latch step
  c.moveTo(x + 1.2, y + 3.4); c.lineTo(x + 12.4, y + 3.4); c.lineTo(x + 12.4, y + 9.4); c.lineTo(x + 9.8, y + 9.4); c.lineTo(x + 9.8, y + 10.7);
  c.lineTo(x + 8.6, y + 10.7); c.lineTo(x + 8.6, y + 11.8); c.lineTo(x + 5, y + 11.8); c.lineTo(x + 5, y + 10.7); c.lineTo(x + 3.8, y + 10.7); c.lineTo(x + 3.8, y + 9.4); c.lineTo(x + 1.2, y + 9.4);
  c.closePath(); c.fillStyle = lin(c, 0, y + 3, 0, y + 12, '#050505', '#202325'); c.fill();
  if (S > 2.2) for (let i = 0; i < 8; i++) box(c, x + 2.45 + i * 1.12, y + 3.5, .55, 3.6, lin(c, 0, y + 3.5, 0, y + 7, '#fff0b0', '#c9962e', '#5d4210'));
  c.restore();
  const ly = up ? y + 10.3 : y + .8;
  led(c, x + 1.3, ly, 2.8, 1.4, GRN, st ? 'on' : 'off'); led(c, x + 9.5, ly, 2.8, 1.4, st === 'bad' ? AMB : GRN, st ? (st === 'bad' ? 'amb' : 'act') : 'off');
}
function cage(c, x, y, w, h, used) { // SFP or QSFP cage
  rr(c, x, y, w, h, .5, lin(c, 0, y, 0, y + h, '#cfd3d4', '#7a8083'));
  if (S > 2) for (let i = 1; i < w / 2.2; i++) { box(c, x + i * 2.1, y, .25, 1.1, '#5a6063'); box(c, x + i * 2.1, y + h - 1, .25, 1, '#4b5053'); }
  well(c, x + 1, y + 1.1, w - 2, h - 2.2, .3);
  if (S > 2 && !used) { box(c, x + 2.2, y + h * .52, w - 4.4, .8, '#2f6b43'); for (let i = 0; i < w / 1.3 - 3; i++) box(c, x + 2.6 + i * 1.15, y + h * .52, .5, .8, '#d5a33c'); }
}
function lc(c, x, y) { // LC duplex adapter 14 x 11
  rr(c, x, y, 14, 11, .7, lin(c, 0, y, 0, y + 11, '#3f8fdc', '#1c5a9c'));
  for (const i of [0, 1]) {
    well(c, x + 1.1 + i * 6.2, y + 2.2, 5.5, 6.8, .4);
    c.beginPath(); c.arc(x + 3.85 + i * 6.2, y + 5.7, 1.5, 0, 7); c.fillStyle = '#e9ecec'; c.fill();
    c.beginPath(); c.arc(x + 3.85 + i * 6.2, y + 5.7, .62, 0, 7); c.fillStyle = '#555'; c.fill();
  }
}
function iec(c, x, y, big, outlet) { // C14/C20 inlets (blades) and C13/C19 outlets (slots). 28x20 or 33x24
  const w = big ? 33 : 28, h = big ? 24 : 20;
  rr(c, x, y, w, h, 1.6, lin(c, 0, y, 0, y + h, '#34373a', '#15171a'));
  c.beginPath(); const m = 2.2, k = big ? 1.5 : 4.5;
  c.moveTo(x + m + k, y + m); c.lineTo(x + w - m - k, y + m); c.lineTo(x + w - m, y + m + k); c.lineTo(x + w - m, y + h - m); c.lineTo(x + m, y + h - m); c.lineTo(x + m, y + m + k); c.closePath();
  c.fillStyle = outlet ? lin(c, 0, y, 0, y + h, '#26292b', '#3a3d40') : '#050606'; c.fill();
  c.strokeStyle = 'rgba(255,255,255,.18)'; c.lineWidth = .4; c.stroke();
  const cx = x + w / 2, cy = y + h / 2, f = outlet ? '#030303' : lin(c, 0, y, 0, y + h, '#fdfdfb', '#8a8d8e');
  const s = big ? [[-8, 1.5, 6, 2], [2, 1.5, 6, 2], [-3, -5.5, 6, 2]] : [[-7.8, 0, 2, 5], [5.8, 0, 2, 5], [-1, -4, 2, 5]];
  for (const [a, b, ww, hh] of s) { box(c, cx + a, cy + b, ww, hh, f); }
}
function usb(c, x, y) { rr(c, x, y, 13.4, 5.8, .5, '#b9bec0'); box(c, x + .8, y + .8, 11.8, 4.2, '#0a0a0b'); box(c, x + 1.6, y + 2.9, 10.2, 1.5, '#2d6fd0'); if (S > 3) for (let i = 0; i < 4; i++) box(c, x + 2.6 + i * 2.4, y + 3.2, 1, .8, '#d8ad4c'); }
function vga(c, x, y) {
  rr(c, x, y, 30, 12.2, 1, '#b4babc');
  c.beginPath(); c.moveTo(x + 6.6, y + 1.6); c.lineTo(x + 23.4, y + 1.6); c.lineTo(x + 22, y + 10.6); c.lineTo(x + 8, y + 10.6); c.closePath(); c.fillStyle = '#2459b8'; c.fill();
  if (S > 2) for (let r = 0; r < 3; r++) for (let i = 0; i < 5; i++) { c.beginPath(); c.arc(x + 9.6 + i * 2.6 + (r === 1 ? -.7 : .3), y + 3.6 + r * 2.5, .55, 0, 7); c.fillStyle = '#081633'; c.fill(); }
  for (const i of [3, 27]) { c.beginPath(); c.arc(x + i, y + 6.1, 1.9, 0, 7); c.fillStyle = '#767d80'; c.fill(); c.beginPath(); c.arc(x + i, y + 6.1, 1, 0, 7); c.fillStyle = '#191b1c'; c.fill(); }
}
function fan(c, x, y, r) {
  c.beginPath(); c.arc(x, y, r, 0, 7); c.fillStyle = '#050607'; c.fill();
  FANS.push({ x: OX + x, y: OY + y, r });
}
/* finger guard and hub sit over the moving blades */
function fanGuard(c, x, y, r) {
  c.lineWidth = r * .035; c.strokeStyle = '#9aa0a3';
  for (const k of [.42, .62, .82, .99]) { c.beginPath(); c.arc(x, y, r * k, 0, 7); c.stroke(); }
  c.beginPath(); for (let i = 0; i < 4; i++) { const a = i * Math.PI / 2 + .785; c.moveTo(x + Math.cos(a) * r * .25, y + Math.sin(a) * r * .25); c.lineTo(x + Math.cos(a) * r, y + Math.sin(a) * r); } c.stroke();
  c.beginPath(); c.arc(x, y, r * .24, 0, 7); c.fillStyle = lin(c, x, y - r * .3, x, y + r * .3, '#c9cdce', '#5c6164'); c.fill();
}
function fanBlades(c, x, y, r, a) {
  c.save(); c.translate(x, y); c.rotate(a);
  for (let i = 0; i < 7; i++) {
    c.rotate(Math.PI * 2 / 7); c.beginPath(); c.moveTo(r * .2, 0); c.quadraticCurveTo(r * .55, -r * .42, r * .95, -r * .2);
    c.quadraticCurveTo(r * .85, r * .12, r * .2, r * .12); c.closePath(); c.fillStyle = i % 2 ? '#43484b' : '#363a3d'; c.fill();
  }
  c.restore();
}

/* ---------- plugs, drawn on top of an occupied port ---------- */
const CABLE = {
  c14: { d: 7.5, a: '#2d6fd6', b: '#d2372f', name: 'C13 power cord' }, c20: { d: 10, a: '#2d6fd6', b: '#d2372f', name: 'C19 power cord' },
  sfp: { d: 3.6, a: '#2fc4c0', name: '25G active optical cable' }, rj45: { d: 5, a: '#7d56b8', name: 'Cat6A patch cord' }, fibre: { d: 2.4, a: '#ffc918', name: 'single-mode LC fibre' },
};
function plug(c, p, col) {
  const { x, y, w, h, t } = p;
  c.save(); c.shadowColor = 'rgba(0,0,0,.6)'; c.shadowBlur = Math.min(10, 2 * S); c.shadowOffsetY = 1.2 * S;
  if (t === 'c14' || t === 'c13' || t === 'c20' || t === 'c19') {
    rr(c, x + 2, y + 1.5, w - 4, h - 2, 2.4, lin(c, 0, y, 0, y + h, '#4a4d50', '#17191b')); c.shadowColor = 'transparent';
    rr(c, x + w / 2 - 6, y + h * .3, 12, h * .55, 2, lin(c, x + w / 2 - 6, 0, x + w / 2 + 6, 0, '#26282a', '#55595c', '#1a1c1d'));
    if (S > 1) for (let i = 0; i < 4; i++) box(c, x + w / 2 - 5, y + h * .4 + i * 2, 10, .7, 'rgba(0,0,0,.5)');
    rr(c, x + 3.4, y + 2.6, 5, 2.6, .5, col);
  } else if (t === 'rj45') {
    rr(c, x + 1.6, y + 2.2, 10.4, 8.2, .8, lin(c, 0, y, 0, y + 11, '#cfe0e6cc', '#7e949ccc')); c.shadowColor = 'transparent';
    rr(c, x + 3, y + 3.4, 7.6, 7, 1.4, col); rr(c, x + 5, y + 2.6, 3.6, 4, .5, 'rgba(255,255,255,.45)');
  } else if (t === 'sfp') {
    rr(c, x + 1.3, y + 1.4, w - 2.6, h - 2.8, .5, lin(c, 0, y, 0, y + h, '#e2e5e6', '#8d9497')); c.shadowColor = 'transparent';
    rr(c, x + 3, y + 2.6, w - 6, h - 5, .8, '#1a1c1e'); rr(c, x + 4.4, y + 3.4, w - 8.8, h - 6.4, .6, col);
  } else if (t === 'qsfp' || t === 'lc') {
    if (t === 'qsfp') rr(c, x + 1.2, y + 1.3, w - 2.4, h - 2.6, .5, lin(c, 0, y, 0, y + h, '#e6e8e8', '#959b9d'));
    const k = x + w / 2; c.shadowColor = 'transparent';
    for (const i of [-5.4, .4]) { rr(c, k + i, y + 2, 5, h - 3.4, .6, lin(c, 0, y, 0, y + h, '#4fa3ef', '#1b5fa8')); box(c, k + i + 1.6, y + 1.2, 1.8, 3, '#bfe0ff'); }
  }
  c.restore();
}

/* ---------- catalogue ---------- */
const KIND = {
  leaf: { n: '25G leaf switch', h: 1, w: 450, d: '48 SFP28 ports for servers, 8 QSFP28 uplinks. Mounted with its ports facing the hot aisle, so airflow runs from the power supplies out through the ports.' },
  mgmt: { n: 'Management switch', h: 1, w: 90, d: '48 copper ports. It reaches every server’s BMC, so you can power-cycle a dead machine from home.' },
  patch: { n: 'Fibre patch panel', h: 1, w: 0, d: '24 LC duplex adapters. Trunks to the meet-me room land behind it, so nobody touches the permanent cabling.' },
  brush: { n: 'Brush cable manager', h: 1, w: 0, d: 'Passes cables front to back while the bristles hold the cold air in.' },
  srv1: { n: '1U compute server', h: 1, w: 450, d: 'Two CPUs, ten 2.5-inch NVMe drives, two power supplies. Either supply can carry the whole machine.' },
  flash: { n: '2U flash server', h: 2, w: 700, d: '24 NVMe drives across the front, all hot-swappable.' },
  disk: { n: '2U disk server', h: 2, w: 450, d: 'Twelve 3.5-inch hard drives for cheap bulk storage.' },
  gpu: { n: '8U GPU server', h: 8, w: 10200, d: 'Eight accelerators and six 3.3 kW supplies. One of these draws more than twenty 1U servers. Its 400G fabric ports go to a separate switch row, so they keep their dust caps here.' },
  blank: { n: 'Blanking panel', h: 1, w: 0, d: 'A sheet of steel. It stops hot exhaust looping back to the inlets through the gap, which makes it the cheapest cooling upgrade there is.' },
};
const portCache = {};
function ports(k) { // rear-face ports, relative to the device's top-left corner
  if (portCache[k]) return portCache[k];
  const a = [], add = (id, t, x, y, label, o = {}) => { const z = { rj45: [13.6, 12.4], sfp: [14, 10.4], qsfp: [19, 10.4], lc: [14, 11], c14: [28, 20], c20: [33, 24], osfp: [23.5, 14] }[t]; a.push({ id, t, x, y, w: z[0], h: z[1], label, ...o }); };
  const pass = () => { add('pA', 'c14', -34, 11, 'power inlet A', { pass: 1 }); add('pB', 'c14', PW + 6, 11, 'power inlet B', { pass: 1 }); };
  if (k === 'leaf') {
    for (let i = 0; i < 48; i++) add('s' + (i + 1), 'sfp', 24 + (i >> 1) * 14.6 + (i >> 4) * 3, 9.5 + (i % 2) * 14, 'port ' + (i + 1), { up: i % 2 === 0 });
    for (let i = 0; i < 8; i++) add('q' + (i + 1), 'qsfp', 383 + (i >> 1) * 19.6, 9.5 + (i % 2) * 14, 'uplink ' + (i + 49)); pass();
  } else if (k === 'mgmt') {
    for (let i = 0; i < 48; i++) add('r' + (i + 1), 'rj45', 24 + (i >> 1) * 14 + (i >> 4) * 4, 8.5 + (i % 2) * 14, 'port ' + (i + 1), { up: i % 2 === 0 });
    for (let i = 0; i < 4; i++) add('s' + (i + 1), 'sfp', 392 + (i >> 1) * 17, 10 + (i % 2) * 13, 'uplink ' + (i + 49)); pass();
  } else if (k === 'patch') for (let i = 0; i < 24; i++) add('l' + (i + 1), 'lc', 28 + i * 17.4 + (i / 6 | 0) * 4, 17, 'fibre pair ' + (i + 1));
  else if (k === 'srv1' || k === 'flash' || k === 'disk') {
    const y = k === 'srv1' ? 0 : U;
    add('p1', 'c14', 51, y + 12, 'power supply 1'); add('p2', 'c14', 404, y + 12, 'power supply 2');
    add('bmc', 'rj45', 94, y + 25, 'BMC'); add('n1', 'sfp', 164, y + 26.5, 'NIC port 1'); add('n2', 'sfp', 180, y + 26.5, 'NIC port 2');
  } else if (k === 'gpu') {
    for (let i = 0; i < 6; i++) add('p' + (i + 1), 'c20', 42 + i * 72, 305, 'power supply ' + (i + 1));
    add('bmc', 'rj45', 34, 237, 'BMC'); add('n1', 'sfp', 54, 238, 'NIC port 1'); add('n2', 'sfp', 72, 238, 'NIC port 2');
    for (let i = 0; i < 8; i++) add('o' + (i + 1), 'osfp', 218 + i * 28, 236, '400G fabric ' + (i + 1));
  }
  return portCache[k] = a;
}
function drives(k) {
  const a = [];
  if (k === 'srv1') for (let i = 0; i < 10; i++) a.push({ x: 28 + (i % 5) * 80, y: 3.2 + (i / 5 | 0) * 19.2, w: 78.5, h: 18 });
  if (k === 'flash') for (let i = 0; i < 24; i++) a.push({ x: 27 + i * 17.3, y: 4, w: 16.4, h: 80, v: 1 });
  if (k === 'disk') for (let i = 0; i < 12; i++) a.push({ x: 27 + (i % 4) * 104, y: 3.5 + (i / 4 | 0) * 27.3, w: 102, h: 26, l: 1 });
  if (k === 'gpu') for (let i = 0; i < 8; i++) a.push({ x: 300 + i * 18, y: 14, w: 17, h: 78, v: 1 });
  return a;
}
const psuBox = (k, n) => k === 'gpu' ? { x: 24 + (n - 1) * 72.6, y: 270, w: 71, h: 80 } : { x: n === 1 ? 23 : 390, y: (k === 'srv1' ? 0 : U) + 2.5, w: 68, h: 38.5 };

function drive(c, d, st) {
  const { x, y, w, h } = d;
  rr(c, x, y, w, h, .8, '#050606');
  if (st.out >= 1) { // empty bay: rails and backplane connector
    box(c, x + 1, y + 1, w - 2, h - 2, lin(c, 0, y, 0, y + h, '#000', '#111416')); const v = d.v;
    box(c, x + (v ? w * .35 : w * .7), y + (v ? h * .55 : h * .35), v ? w * .3 : w * .2, v ? h * .3 : h * .3, '#26442f'); return;
  }
  c.save();
  if (st.out > 0) { const k = 1 + st.out * .16; c.translate(x + w / 2, y + h / 2); c.scale(k, k); c.translate(-x - w / 2, -y - h / 2 + st.out * 5); c.globalAlpha = 1 - Math.max(0, st.out - .7) * 3.3; c.shadowColor = '#000c'; c.shadowBlur = 14 * S * st.out; c.shadowOffsetY = 8 * S * st.out; }
  rr(c, x + .4, y + .4, w - .8, h - .8, .8, d.v ? lin(c, x, 0, x + w, 0, '#3c4043', '#5a5f62', '#2a2d2f') : lin(c, 0, y, 0, y + h, '#5c6164', '#2c2f31')); c.shadowColor = 'transparent';
  if (d.v) {
    mesh(c, x + 2, y + 18, w - 4, h - 34, 2.8, '#6b7073'); rr(c, x + 2, y + 2.4, w - 4, 13, 1, lin(c, 0, y, 0, y + 16, '#7e8487', '#43484b'));
    rr(c, x + w / 2 - 3.2, y + 5, 6.4, 7, 1, '#23272a'); txt(c, 'NVMe', x + w / 2, y + h - 12.5, 3.2, '#cfd4d6', 'center');
    led(c, x + 3.2, y + h - 7, 3, 2, GRN, 'on'); led(c, x + w - 6.2, y + h - 7, 3, 2, st.bad ? AMB : GRN, st.bad ? 'amb' : st.fix ? 'fast' : 'act');
  } else {
    mesh(c, x + 15, y + 2.4, w - 34, h - 4.8, 2.8, '#6b7073'); rr(c, x + 2, y + 2, 11, h - 4, 1, lin(c, x, 0, x + 12, 0, '#83898c', '#474c4f'));
    rr(c, x + 4, y + h / 2 - 3, 7, 6, 1, '#23272a');
    txt(c, d.l ? '20 TB' : '7.6 TB', x + w - 10, y + h * .3, d.l ? 4 : 3.4, '#cfd4d6', 'center');
    led(c, x + w - 15, y + h * .66, 3.2, 2, GRN, 'on'); led(c, x + w - 9, y + h * .66, 3.2, 2, st.bad ? AMB : GRN, st.bad ? 'amb' : st.fix ? 'fast' : 'act');
  }
  c.strokeStyle = 'rgba(255,255,255,.16)'; c.lineWidth = .4; rr(c, x + .6, y + .6, w - 1.2, h - 1.2, .8); c.stroke();
  c.restore();
}
function psu(c, b, st, big, n) {
  const { x, y, w, h } = b;
  rr(c, x, y, w, h, .8, '#030404');
  if (st.out >= 1) { box(c, x + 2, y + 2, w - 4, h - 4, lin(c, 0, y, 0, y + h, '#000', '#14171a')); box(c, x + w * .3, y + h * .4, w * .4, h * .2, '#8a6a22'); return; }
  c.save(); if (st.out > 0) { const k = 1 + st.out * .14; c.translate(x + w / 2, y + h / 2); c.scale(k, k); c.translate(-x - w / 2, -y - h / 2 + st.out * 6); c.globalAlpha = 1 - Math.max(0, st.out - .7) * 3.3; }
  plate(c, x + .6, y + .6, w - 1.2, h - 1.2, '#a5abad', '#6b7174');
  if (big) { mesh(c, x + 3, y + 3, w - 6, 26, 3.6, '#868c8f'); rr(c, x + 5, y + 66, w - 22, 7, 2, '#d8571f'); txt(c, '3.3 kW', x + w - 14, y + 34, 4.5, '#1b1d1e', 'center'); led(c, x + w - 11, y + 68, 3.4, 2.4, st.bad ? AMB : GRN, st.bad ? 'amb' : 'on'); }
  else {
    const L = n === 1; mesh(c, L ? x + 3 : x + 44, y + 3, 21, h - 6, 3.2, '#868c8f'); rr(c, L ? x + 28 : x + 14, y + h - 6.2, 26, 4.2, 1.4, '#d8571f');
    led(c, L ? x + 60 : x + 5, y + 4.4, 3, 2.2, st.bad ? AMB : GRN, st.bad ? 'amb' : 'on'); txt(c, '1100 W', L ? x + 42 : x + 27, y + 5.4, 3.6, '#1b1d1e', 'center');
  }
  c.restore();
}
function ears(c, h, a = '#3c3f42', b = '#232527') {
  for (const x of [0, PW - 20]) { plate(c, x, .4, 20, h * U - .8, a, b); for (let i = 0; i < h; i++) if (h < 3 || i % 3 === 0 || i === h - 1) { screw(c, x + (x ? 11 : 9), i * U + 7); screw(c, x + (x ? 11 : 9), i * U + U - 7); } }
}
function slot(c, x, y, w, h) { plate(c, x, y, w, h, '#b4b9bb', '#7c8285', .4); mesh(c, x + 5, y + 3, w - 14, h - 6, 3.2, '#959b9e'); screw(c, x + w - 4.5, y + h / 2, 1.9); }

function drawFront(c, d) {
  const k = d.k, H = KIND[k].h * U, st = d.st || {};
  if (S < .16) { box(c, 0, .5, PW, H - 1, k === 'blank' ? '#26282a' : '#3a3e41'); if (KIND[k].w) for (let i = 0; i < 6; i++) box(c, 60 + i * 60, H * .4, 26, H * .2, '#16181a'); }
  if (k === 'blank') { plate(c, 0, .4, PW, H - .8, '#36393c', '#222426'); if (S > .5) texture(c, powder, 0, .4, PW, H - .8, 50, .8); for (const x of [9, PW - 9]) { screw(c, x, 7); screw(c, x, H - 7); } return; }
  if (k === 'brush') {
    plate(c, 0, .4, PW, H - .8, '#3d4043', '#26282b'); well(c, 32, 9, PW - 64, 26, 3);
    if (S > .4) for (let i = 0; i < 400; i++) { const x = 34 + i * 1.035, u = hash(i) * 2; c.strokeStyle = i % 3 ? '#1c1e20' : '#4b4f52'; c.lineWidth = .7; c.beginPath(); c.moveTo(x, 9.4); c.lineTo(x + u - 1, 22 + u); c.moveTo(x, 34.6); c.lineTo(x - u + 1, 21 + u); c.stroke(); }
    for (const x of [9, PW - 9]) { screw(c, x, 7); screw(c, x, H - 7); } return;
  }
  if (k === 'patch') { plate(c, 0, .4, PW, H - .8, '#43474a', '#292c2e'); rr(c, 40, 10, PW - 80, 24, 1.5, '#e9eae6'); txt(c, 'Fibre trunk to meet-me room, 24 pairs, OS2', PW / 2, 22, 9, '#17191a', 'center'); for (const x of [9, PW - 9]) { screw(c, x, 7); screw(c, x, H - 7); } return; }
  if (k === 'leaf' || k === 'mgmt') { // intake side: supplies, fan modules, management
    plate(c, 20, .6, PW - 40, H - 1.2, '#8b9194', '#565b5e'); ears(c, 1);
    for (const [i, x] of [[1, 24], [2, 390]]) { plate(c, x, 2.4, 66, 38.5, '#a5abad', '#6d7376'); iec(c, x + 34, 11); plug(c, { x: x + 34, y: 11, w: 28, h: 20, t: 'c14' }, i === 1 ? CABLE.c14.a : CABLE.c14.b); mesh(c, x + 3, 5, 26, 30, 3.2, '#868c8f'); led(c, x + 58, 4.6, 3, 2.2, GRN, 'on'); }
    for (let i = 0; i < 5; i++) { plate(c, 94 + i * 44, 2.4, 42.5, 38.5, '#33373a', '#1d2022'); fan(c, 115 + i * 44, 21.5, 16.5); led(c, 130 + i * 44, 4.6, 2.6, 2, GRN, 'on'); }
    rj45(c, 320, 6, 0, 'on'); rj45(c, 320, 24, 0, 0); usb(c, 340, 9); txt(c, 'MGMT', 327, 21, 3.2, '#111', 'center'); txt(c, d.name, 370, 24, 6, '#0d0e0f', 'center', 700); return;
  }
  if (k === 'gpu') {
    plate(c, 20, .6, PW - 40, H - 1.2, '#4b4f52', '#1c1e20'); ears(c, 8);
    mesh(c, 26, 8, 268, 90, 6.5, '#50555a'); rr(c, 296, 10, 152, 86, 2, '#101213');
    // sculpted intake
    c.save(); rr(c, 26, 104, PW - 52, 222, 5); c.clip(); mesh(c, 26, 104, PW - 52, 222, 8, '#5a6064');
    for (let i = 0; i < 9; i++) { const x = 40 + i * 50.4; c.beginPath(); c.moveTo(x - 9, 104); c.lineTo(x + 9, 104); c.lineTo(x + 3.5, 215); c.lineTo(x + 9, 326); c.lineTo(x - 9, 326); c.lineTo(x - 3.5, 215); c.closePath(); c.fillStyle = lin(c, x - 9, 0, x + 9, 0, '#8d9396', '#c9cdce', '#4b5053'); c.fill(); }
    c.fillStyle = lin(c, 0, 104, 0, 326, 'rgba(0,0,0,.55)', 'rgba(0,0,0,0)', 'rgba(0,0,0,.45)'); c.fillRect(26, 104, PW - 52, 222); c.restore();
    rr(c, 170, 200, 142, 30, 3, lin(c, 0, 200, 0, 230, '#26292b', '#0f1112')); txt(c, '8 × accelerator', 241, 215.5, 13, '#dfe3e4', 'center', 500);
    box(c, 26, 332, PW - 52, 1.2, '#0008'); mesh(c, 26, 335, PW - 52, 14, 4, '#50555a'); txt(c, d.name, 34, 104 - 12, 7, '#eee', 'left', 700);
    led(c, 30, 12, 3, 3, GRN, 'on'); led(c, 36, 12, 3, 3, BLU, 'on');
  } else {
    box(c, 20, .6, PW - 40, H - 1.2, '#101213'); ears(c, KIND[k].h, '#4d5154', '#2a2d2f');
    if (k === 'srv1') { const x = 429; mesh(c, x, 3, 30, 37, 3.2, '#55595c'); usb(c, x + 6, 30); } else { mesh(c, 443, 4, 17, H - 8, 3.2, '#55595c'); }
    c.beginPath(); c.arc(PW - 10, H / 2, 4, 0, 7); c.fillStyle = lin(c, 0, H / 2 - 4, 0, H / 2 + 4, '#8b9194', '#474c4f'); c.fill(); led(c, PW - 11, H / 2 - 1, 2, 2, GRN, 'on');
    led(c, 8, H / 2 - 3, 3.4, 6, d.bad ? AMB : BLU, d.bad ? 'amb' : 'on');
  }
  drives(k).forEach((b, i) => { if (S < .3) { box(c, b.x + .7, b.y + .7, b.w - 1.4, b.h - 1.4, '#474b4e'); LEDS.push({ x: OX + b.x + b.w * .7, y: OY + b.y + b.h * .7, w: 4, h: 4, col: GRN, mode: 'act', sd: hash(i + OY) * 100 }); } else drive(c, b, st['d' + i] || {}); });
  if (k !== 'gpu') { rr(c, 21, H - 4.2, 40, 4, .4, '#eceae3'); txt(c, d.name, 41, H - 2.1, 3.6, '#111', 'center', 700); }
}

function drawRear(c, d, used) { // used: portId -> cable or undefined
  const k = d.k, H = KIND[k].h * U, st = d.st || {};
  if (k === 'blank') { box(c, 0, 0, PW, H, '#0b0c0d'); plate(c, 0, 1, 20, H - 2, '#2a2c2e', '#1a1c1d'); plate(c, PW - 20, 1, 20, H - 2, '#2a2c2e', '#1a1c1d'); plate(c, 20, 3, PW - 40, H - 6, '#1e2022', '#121415'); return; }
  if (k === 'brush') { drawFront(c, d); return; }
  if (k === 'patch') { plate(c, 0, .4, PW, H - .8, '#4a4e51', '#2b2e30'); for (const x of [9, PW - 9]) { screw(c, x, 7); screw(c, x, H - 7); } rr(c, 27, 4, PW - 54, 7, .6, '#eceae3'); }
  else if (k === 'leaf' || k === 'mgmt') {
    ears(c, 1, '#33363a', '#1f2123'); plate(c, 20, .6, PW - 40, H - 1.2, k === 'leaf' ? '#25282b' : '#3f4548', k === 'leaf' ? '#121416' : '#25292b');
    mesh(c, 22, 2, PW - 44, 5.4, 2.6, '#4a4f52'); mesh(c, 22, 37.6, PW - 44, 4.4, 2.6, '#4a4f52'); txt(c, d.name, k === 'leaf' ? 420 : 445, 35.6, 3.6, '#e4e7e8', 'center', 700);
  } else if (k === 'gpu') {
    ears(c, 8, '#33363a', '#1f2123'); plate(c, 20, .6, PW - 40, H - 1.2, '#9ea4a7', '#6a7073');
    for (let i = 0; i < 10; i++) { const x = 66 + (i % 5) * 87.6, y = 58 + (i / 5 | 0) * 104; plate(c, x - 42, y - 50, 84, 100, '#4a4f52', '#26292b'); fan(c, x, y, 38); led(c, x + 32, y - 45, 4, 3, GRN, 'on'); rr(c, x - 12, y + 42, 24, 5, 2, '#d8571f'); }
    plate(c, 24, 220, PW - 48, 44, '#33373a', '#1b1e20'); usb(c, 94, 236); usb(c, 94, 246); vga(c, 114, 238); txt(c, '400G fabric, capped', 330, 257, 5, '#cfd4d6', 'center'); txt(c, d.name, 176, 243, 7, '#fff', 'center', 700);
    for (let i = 1; i <= 6; i++) psu(c, psuBox(k, i), st['p' + i] || {}, 1, i);
  } else {
    ears(c, KIND[k].h, '#33363a', '#1f2123'); plate(c, 20, .6, PW - 40, H - 1.2, '#a9aeb1', '#73797c');
    const y = k === 'srv1' ? 0 : U;
    if (y) { mesh(c, 24, 4, 64, 36, 3.2, '#92989b'); for (let i = 0; i < 3; i++) for (const j of [0, 1]) slot(c, 92 + i * 99, 3 + j * 19.5, 97, 18.5); mesh(c, 393, 4, 64, 36, 3.2, '#92989b'); }
    mesh(c, 93, y + 3, 106, 18, 3.2, '#92989b'); usb(c, 111, y + 25); usb(c, 111, y + 32.4); vga(c, 128, y + 25.4); slot(c, 204, y + 3, 90, 37.5); slot(c, 297, y + 3, 90, 37.5);
    txt(c, 'BMC', 100.8, y + 23.4, 2.8, '#17191a', 'center'); txt(c, '25G', 179, y + 24.4, 2.8, '#17191a', 'center'); rr(c, 318, y + 17, 48, 8, .6, '#eceae3'); txt(c, d.name, 342, y + 21.1, 6.4, '#111', 'center', 700);
    psu(c, psuBox(k, 1), st.p1 || {}, 0, 1); psu(c, psuBox(k, 2), st.p2 || {}, 0, 2);
  }
  for (const p of ports(k)) {
    const u = used && used[p.id], bad = u && u.bad;
    if (S < .22) { box(c, p.x + 1, p.y + 1, p.w - 2, p.h - 2, '#0a0b0c'); continue; }
    if (p.pass) { rr(c, p.x - 2, p.y - 2, p.w + 4, p.h + 4, 3, '#0b0c0d'); iec(c, p.x, p.y); continue; }
    if (p.t === 'rj45') rj45(c, p.x, p.y, p.up, u ? (bad ? 'bad' : 'on') : 0);
    else if (p.t === 'sfp' || p.t === 'qsfp') {
      cage(c, p.x, p.y, p.w, p.h, u);
      if (k === 'leaf' || k === 'mgmt') led(c, p.x + p.w / 2 - 1.4, p.y + (p.y < 20 ? -1.4 : p.h + .4), 2.8, 1, bad ? AMB : GRN, u ? (bad ? 'amb' : 'act') : 'off'); else led(c, p.x + p.w / 2 - 1, p.y + p.h + .5, 2, 1, GRN, u ? 'act' : 'off');
    } else if (p.t === 'osfp') { cage(c, p.x, p.y, p.w, p.h, 1); rr(c, p.x + 2, p.y + 2, p.w - 4, p.h - 4, 1.4, lin(c, 0, p.y, 0, p.y + p.h, '#404447', '#1c1e20')); }
    else if (p.t === 'lc') { lc(c, p.x, p.y); txt(c, p.id.slice(1), p.x + 7, 7.6, 5, '#111', 'center'); led(c, p.x + 6, 31, 2, 2, GRN, 'off'); }
    else if (p.t === 'c14' && (st[p.id] || {}).out !== 1) { if (!(st[p.id] || {}).out) iec(c, p.x, p.y); }
    else if (p.t === 'c20' && !(st[p.id] || {}).out) iec(c, p.x, p.y, 1);
  }
}

/* zero-U power strip, 56 mm wide, 1840 mm tall */
const pduPorts = (() => { const a = []; let y = 84, n = 1; for (let g = 0; g < 6; g++) { for (let i = 0; i < 6; i++, y += 40) a.push({ id: 'o' + n, t: 'c13', x: 14, y, w: 28, h: 20, label: 'outlet ' + n++ }); a.push({ id: 'o' + n, t: 'c19', x: 11.5, y, w: 33, h: 24, label: 'outlet ' + n++ + ' (C19)' }); y += 50; } return a; })();
function drawPdu(c, side) {
  const col = side === 'A' ? CABLE.c14.a : CABLE.c14.b;
  c.save(); c.shadowColor = '#000a'; c.shadowBlur = 8 * S; rr(c, 0, 0, 56, 1860, 2, '#1b1d1f'); c.restore();
  box(c, 0, 0, 56, 1860, lin(c, 0, 0, 56, 0, '#1a1c1e', '#4a4e51', '#303336', '#151718')); if (S > .5) texture(c, powder, 0, 0, 56, 1860, 60, .6);
  box(c, 0, 0, 56, 9, col); txt(c, 'FEED ' + side, 28, 4.8, 7, '#fff', 'center', 700);
  rr(c, 8, 16, 40, 44, 2, '#060708'); rr(c, 10, 18, 36, 28, 1, '#0d2230');
  pduPorts.forEach((p, i) => { if (i % 7 === 0) { box(c, 3, p.y - 7, 50, .6, '#777'); txt(c, 'L' + (1 + (i / 7 | 0) % 3), 6.5, p.y + 10, 6, '#cfd3d5', 'center'); } if (S < .22) box(c, p.x, p.y, p.w, p.h, '#0a0b0c'); else iec(c, p.x, p.y, p.t === 'c19', 1); led(c, 47, p.y + 8, 2.4, 2.4, GRN, 'on'); });
}

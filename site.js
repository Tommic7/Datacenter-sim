/* The building in cross-section, drawn in metres. Ground level is y = 0, up is negative. */
const SITE = { x0: -3, x1: 71, y0: -30, y1: 7 };
const B = { x: 15, w: 36, f: 5.6 }; // building left edge, width, storey height
const PARTS = { // hit areas and explanations
  pylon: { s: 3, r: [-2, -19, 5, 19], n: 'Utility connection', d: 'Two separate high-voltage lines, ideally from two different substations. Getting this connection is often the longest wait of the whole project.' },
  trafo: { s: 3, r: [4.6, -6, 8.6, 6], n: 'Main transformers', d: 'They step the grid voltage down to medium voltage. The finned radiators shed heat from the oil. A yearly oil sample shows a failing winding months ahead.' },
  gear: { s: 3, r: [15.6, -4.6, 9.4, 4.6], n: 'Switchgear', d: 'The breakers that choose between grid and generators. The A and B line-ups are kept apart so a fault in one cannot take out the other.' },
  ups: { s: 4, r: [25.6, -4.6, 9.4, 4.6], n: 'UPS modules', d: 'They clean the power and switch to battery with no gap that a server would notice.' },
  batt: { s: 4, r: [35.4, -4.6, 5.4, 4.6], n: 'Battery room', d: 'About five minutes of lithium-ion storage at full load. The generators need roughly ten seconds, so the rest is margin.' },
  plant: { s: 5, r: [41.2, -4.6, 9.4, 4.6], n: 'Pump room', d: 'Pumps push chilled water around a closed loop to the hall. Blue pipes supply, red pipes return.' },
  chill: { s: 5, r: [16, -21, 34, 4], n: 'Rooftop chillers', d: 'They throw the building’s heat outdoors. On cold days, free cooling lets the fans do the job with the compressors off.' },
  gens: { s: 4, r: [53, -7, 15, 7], n: 'Diesel generators', d: 'Each sits on its own fuel tank, usually sized for 24 to 48 hours. They run warm all year so they can take load within about ten seconds.' },
  crah1: { s: 5, r: [15.6, -10.8, 3, 4.4], n: 'Air handler 1', d: 'Pulls hot air from the ceiling, blows it across a chilled coil and pushes it under the raised floor.' },
  crah2: { s: 5, r: [47.4, -10.8, 3, 4.4], n: 'Air handler 2', d: 'One of these can fail with the room still in range, provided the others have headroom.' },
  hall: { s: 7, r: [18.8, -10.8, 28.4, 4.4], n: 'Data hall 1', d: 'Racks stand in rows on a raised floor. Cold air comes up in front, hot air leaves from behind.' },
  hall2: { s: 7, r: [31.6, -16.4, 19, 5], n: 'Data hall 2', d: 'Fitted out later, once hall 1 fills. Building in phases avoids paying to power and cool empty floor.' },
  noc: { s: 9, r: [15.6, -16.4, 9, 5], n: 'Operations room', d: 'Staffed around the clock. Every breaker, pump, door and temperature sensor reports here.' },
  mmr: { s: 6, r: [25, -16.4, 6.2, 5], n: 'Meet-me room', d: 'Where carriers’ fibres meet yours. A large site keeps two, fed from opposite sides of the building.' },
};
const mbox = (c, x, y, w, h, a, b, r = .06) => { c.fillStyle = lin(c, x, 0, x + w, 0, a, a, b); c.beginPath(); c.roundRect(x, y, w, h, r); c.fill(); c.fillStyle = 'rgba(255,255,255,.4)'; c.fillRect(x + .03, y, w - .06, .05); c.fillStyle = 'rgba(0,0,0,.25)'; c.fillRect(x, y + h - .06, w, .06); };
const shade = (c, x, w, y = 0) => { c.fillStyle = lin(c, 0, y, 0, y + .35, 'rgba(0,0,0,.5)', 'rgba(0,0,0,0)'); c.beginPath(); c.ellipse(x + w / 2, y + .05, w * .54, .28, 0, 0, 7); c.fill(); };
const pipe = (c, pts, w, col) => { for (const [ww, f] of [[w, '#0006'], [w * .86, col], [w * .25, 'rgba(255,255,255,.45)']]) { c.strokeStyle = f; c.lineWidth = ww; c.lineJoin = 'round'; c.beginPath(); pts.forEach((p, i) => i ? c.lineTo(p[0], p[1] - (ww < w * .3 ? w * .2 : 0)) : c.moveTo(p[0], p[1] - (ww < w * .3 ? w * .2 : 0))); c.stroke(); } };
const stxt = (c, s, x, y, z, f, al = 'center') => { if (z * S < 5) return; c.save(); c.translate(x, y); c.scale(z / 20, z / 20); c.font = '600 20px "Barlow Semi Condensed",Arial,sans-serif'; c.textAlign = al; c.textBaseline = 'middle'; c.fillStyle = f; c.fillText(s, 0, 0); c.restore(); };
const sled = (c, x, y, w, h, col, mode = 'on') => { c.fillStyle = '#10181a'; c.fillRect(x, y, w, h); if (mode !== 'off') LEDS.push({ x, y, w, h, col, mode, sd: x * 3 + y }); };
const louvre = (c, x, y, w, h, n) => { c.fillStyle = '#22282b'; c.fillRect(x, y, w, h); for (let i = 0; i < n; i++) { c.fillStyle = lin(c, 0, y + i * h / n, 0, y + (i + 1) * h / n, '#aab2b5', '#4c5356'); c.fillRect(x, y + i * h / n, w, h / n * .7); } };

let skyCache;
function sky(c) {
  if (!skyCache) { // painted once: sunset gradient with layered soft cloud
    skyCache = mk(1480, 640); const k = skyCache.getContext('2d');
    k.fillStyle = lin(k, 0, 0, 0, 640, '#3f6687', '#7d9db0', '#d9c3a8', '#f3c48d'); k.fillRect(0, 0, 1480, 640);
    let g = k.createRadialGradient(1120, 610, 10, 1120, 610, 620); g.addColorStop(0, 'rgba(255,238,196,.95)'); g.addColorStop(.12, 'rgba(255,214,150,.55)'); g.addColorStop(1, 'rgba(255,190,120,0)'); k.fillStyle = g; k.fillRect(0, 0, 1480, 640);
    for (let i = 0; i < 26; i++) {
      const cx = hash(i) * 1600 - 60, cy = 60 + hash(i + 50) * 400, w = 90 + hash(i + 9) * 240;
      for (let j = 0; j < 26; j++) {
        const x = cx + (hash(i * 31 + j) - .5) * w * 2, y = cy + (hash(i * 17 + j) - .5) * 22, r = 14 + hash(j + i * 7) * 42;
        g = k.createRadialGradient(x, y, 0, x, y, r); const warm = cy > 260; g.addColorStop(0, warm ? 'rgba(255,221,184,.17)' : 'rgba(240,240,240,.13)'); g.addColorStop(1, 'rgba(255,230,200,0)');
        k.save(); k.translate(0, y * .62); k.scale(1, .38); k.fillStyle = g; k.fillRect(x - r, y - r, r * 2, r * 2); k.restore();
      }
    }
  }
  c.fillStyle = '#3f6687'; c.fillRect(-300, -300, 700, 268); c.drawImage(skyCache, -40, -44, 148, 44.5);
  c.drawImage(skyCache, 0, 0, 1, 640, -300, -44, 261, 44.5); c.drawImage(skyCache, 1479, 0, 1, 640, 107, -44, 300, 44.5);
  for (const [l, col, amp] of [[1, '#a9a392', 2.6], [2, '#7d8272', 1.7], [3, '#4f5a4b', 1.3]]) {
    c.fillStyle = col; c.beginPath(); c.moveTo(-300, 0);
    for (let x = -300; x < 400; x += l === 3 ? .45 : 1.5) c.lineTo(x, -(3.4 - l * .7) - amp * (.5 + .3 * Math.sin(x * .11 * l) + .2 * Math.sin(x * .31 + l)) - (l === 3 ? hash(x) * .7 : 0));
    c.lineTo(400, 0); c.fill();
  }
}
function ground(c, a) {
  c.fillStyle = lin(c, 0, 0, 0, 24, '#5d5143', '#40352c', '#2b2521', '#1d1917'); c.fillRect(-300, 0, 700, 300);
  for (let i = 0; i < 900; i++) { const x = -30 + hash(i) * 130, y = .7 + hash(i + 900) * 22; c.fillStyle = ['#7b6c5a', '#3a312a', '#8d8171', '#584b3e'][i % 4]; c.beginPath(); c.ellipse(x, y, .06 + hash(i + 3) * .24, .05 + hash(i + 4) * .13, hash(i) * 3, 0, 7); c.fill(); }
  c.strokeStyle = 'rgba(0,0,0,.18)'; c.lineWidth = .07; for (const y of [2.6, 4.7]) { c.beginPath(); for (let x = -100; x < 200; x += 2) c.lineTo(x, y + Math.sin(x * .3) * .22); c.stroke(); }
  c.fillStyle = lin(c, 0, -.1, 0, .5, '#8b8f7a', '#5c6148'); c.fillRect(-300, -.08, 700, .35);
  if (a > 0) { c.globalAlpha = a; c.fillStyle = lin(c, 0, -.12, 0, .4, '#9a9c9b', '#5e6162'); c.fillRect(3.5, -.1, 66, .42); c.globalAlpha = 1; }
}
function foundation(c) {
  for (let i = 0; i < 9; i++) { c.fillStyle = lin(c, B.x + i * 4.35, 0, B.x + i * 4.35 + .9, 0, '#a5a7a4', '#6d706e'); c.fillRect(B.x + .3 + i * 4.35, .9, .8, 5.4); }
  c.fillStyle = lin(c, 0, 0, 0, 1, '#b9bbb8', '#7d807e'); c.fillRect(B.x - .6, 0, B.w + 1.2, 1);
  for (let i = 0; i < 90; i++) { c.fillStyle = '#6b4a37'; c.beginPath(); c.arc(B.x - .3 + i * .41, .8, .04, 0, 7); c.fill(); }
  // concrete-encased duct banks
  for (const [x0, x1, y] of [[3, 16, 1.5], [49.5, 60, 1.5]]) { c.fillStyle = '#8f918e'; c.fillRect(x0, y, x1 - x0, 1.05); for (const [j, col] of [[0, '#c23a2f'], [1, '#2f69c2'], [2, '#d9d9d2']]) { c.fillStyle = lin(c, 0, y + .12 + j * .3, 0, y + .34 + j * .3, '#fff', col, '#222'); c.fillRect(x0, y + .12 + j * .3, x1 - x0, .22); } }
}
function excavator(c, x) {
  c.save(); c.translate(x, 0); shade(c, -.2, 4.6);
  rr(c, 0, -1, 4, .95, .47, '#24272a'); for (let i = 0; i < 6; i++) { c.beginPath(); c.arc(.5 + i * .6, -.5, .24, 0, 7); c.fillStyle = '#6b7073'; c.fill(); }
  mbox(c, .2, -2.4, 3.6, 1.3, '#f3b61f', '#b37b09', .2); mbox(c, .5, -3.8, 1.5, 1.6, '#f3b61f', '#b37b09', .15); rr(c, .7, -3.6, 1.1, 1.1, .1, lin(c, .7, -3.6, 1.8, -2.5, '#cfe0e6', '#4a5d66'));
  c.lineJoin = 'round'; c.lineCap = 'round'; for (const [w, f] of [[.52, '#7a5405'], [.4, '#f3b61f']]) { c.strokeStyle = f; c.lineWidth = w; c.beginPath(); c.moveTo(.6, -2.2); c.lineTo(-1.6, -5.2); c.lineTo(-3.6, -2.4); c.stroke(); }
  c.fillStyle = '#4b4f52'; c.beginPath(); c.moveTo(-4.3, -2.6); c.lineTo(-3.2, -2.5); c.lineTo(-2.9, -1.4); c.quadraticCurveTo(-3.8, -.8, -4.4, -1.5); c.fill(); c.restore();
}
function crane(c, x) {
  c.strokeStyle = '#d9a514'; c.lineWidth = .1; const h = 27; c.beginPath(); for (const i of [0, 1.1]) { c.moveTo(x + i, 0); c.lineTo(x + i, -h); }
  for (let y = 0; y < h; y += 1.1) { c.moveTo(x, -y); c.lineTo(x + 1.1, -y - 1.1); c.moveTo(x + 1.1, -y); c.lineTo(x, -y - 1.1); }
  c.moveTo(x - 7, -h); c.lineTo(x + 32, -h); c.moveTo(x - 7, -h); c.lineTo(x + .5, -h - 3); c.lineTo(x + 32, -h); c.moveTo(x, -h - 1); c.lineTo(x + 28, -h - 1);
  for (let i = -6; i < 28; i += 1) { c.moveTo(x + i, -h); c.lineTo(x + i + .5, -h - 1); c.lineTo(x + i + 1, -h); } c.stroke();
  c.fillStyle = '#7e8385'; c.fillRect(x - 7, -h, 2.6, 1.6); mbox(c, x + 1.2, -h + .2, 1.2, 1.5, '#eceeec', '#9da3a5'); c.strokeStyle = '#222'; c.lineWidth = .05; c.beginPath(); c.moveTo(x + 20, -h); c.lineTo(x + 20, -20.4); c.stroke();
  c.strokeStyle = '#9a4b32'; c.lineWidth = .4; c.beginPath(); c.moveTo(x + 17, -20); c.lineTo(x + 23, -20); c.stroke();
}
function shell(c) {
  const X = B.x, W = B.w, F = B.f;
  c.save(); c.shadowColor = 'rgba(30,20,10,.5)'; c.shadowBlur = 1.4 * S; c.shadowOffsetX = -.7 * S; c.fillStyle = '#ccc'; c.fillRect(X, -F * 3, W, F * 3); c.restore();
  const rooms = [[0, 0, 10.4, '#c9ccc9'], [0, 10.4, 9.7, '#d3d5d2'], [0, 20.1, 5.9, '#c6cbca'], [0, 26, 10, '#bfc6c7'], [1, 0, 36, '#dfe3e3'], [2, 0, 9.8, '#474f55'], [2, 9.8, 6.6, '#cdd1d0'], [2, 16.4, 19.6, '#c4c8c8']];
  for (const [f, x, w, col] of rooms) {
    const y = -(f + 1) * F; c.fillStyle = col; c.fillRect(X + x, y, w, F);
    if (S > 6) texture(c, powder, X + x, y, w, F, 4, .5);
    for (let i = 0; i < w / 4.5 - .4; i++) { // luminaires with a pool of light
      const lx = X + x + 2.2 + i * 4.5; if (lx > X + x + w - 1) continue; const g = c.createRadialGradient(lx, y + .7, .1, lx, y + .7, 3.8); g.addColorStop(0, 'rgba(255,255,248,.75)'); g.addColorStop(1, 'rgba(255,255,248,0)'); c.fillStyle = g; c.fillRect(Math.max(X + x, lx - 3.8), y + .3, Math.min(7.6, X + x + w - lx + 3.8), F - .6); c.fillStyle = '#fffef4'; c.fillRect(lx - .75, y + .52, 1.5, .09);
    }
    c.fillStyle = lin(c, 0, y + .3, 0, y + 1.1, 'rgba(0,0,0,.3)', 'rgba(0,0,0,0)'); c.fillRect(X + x, y + .3, w, .8);
    c.fillStyle = lin(c, 0, y + F - .9, 0, y + F, 'rgba(0,0,0,0)', 'rgba(0,0,0,.22)'); c.fillRect(X + x, y + F - .9, w, .9);
    c.fillStyle = lin(c, X + x, 0, X + x + .3, 0, '#8b908f', '#dadcd9', '#777b7a'); c.fillRect(X + x - .12, y, .24, F);
  }
  for (let f = 0; f <= 3; f++) { c.fillStyle = lin(c, 0, -f * F - .3, 0, -f * F + .3, '#d2d4d0', '#8b8e8b'); c.fillRect(X - .5, -f * F - .02, W + 1, .36); }
  for (const x of [X - .5, X + W]) { c.fillStyle = lin(c, x, 0, x + .5, 0, '#f0ede6', '#8f9290'); c.fillRect(x, -F * 3 - 1, .5, F * 3 + 1); if (S > 5) for (let i = 1; i < 12; i++) { c.fillStyle = 'rgba(0,0,0,.25)'; c.fillRect(x, -i * 1.5, .5, .04); } }
}
function utility(c) {
  // lattice pylon
  c.strokeStyle = '#7a8285'; c.lineWidth = .11; c.beginPath(); const px = .6, top = -18;
  c.moveTo(px - 1.7, 0); c.lineTo(px - .4, top + 6); c.lineTo(px - .4, top); c.lineTo(px, top - 1); c.lineTo(px + .4, top); c.lineTo(px + .4, top + 6); c.lineTo(px + 1.7, 0);
  for (let i = 0; i < 9; i++) { const a = i / 9, b = (i + 1) / 9, wa = 1.7 - 1.3 * a, wb = 1.7 - 1.3 * b, ya = -12 * a, yb = -12 * b; c.moveTo(px - wa, ya); c.lineTo(px + wb, yb); c.lineTo(px - wb, yb); c.lineTo(px + wa, ya); }
  for (const y of [-12, -14.4, -16.8]) { c.moveTo(px - 2.7, y); c.lineTo(px, y - .9); c.lineTo(px + 2.7, y); c.closePath(); } c.stroke();
  c.lineWidth = .055; c.strokeStyle = '#34393b'; for (const y of [-12, -14.4, -16.8]) for (const s of [-1, 1]) {
    c.beginPath(); c.moveTo(px + 2.7 * s, y + .9); if (s < 0) c.quadraticCurveTo(-22, y + 3.5, -60, y - 1); else c.quadraticCurveTo(5.5, y * .5, 6.2 + (y + 16.8) * .35, -5.6); c.stroke();
    for (let i = 0; i < 6; i++) { c.fillStyle = i % 2 ? '#6b4637' : '#9b6a54'; c.fillRect(px + 2.7 * s - .12, y + i * .15, .24, .11); }
  }
  for (const x of [4.9, 9.1]) {
    shade(c, x, 3.6); mbox(c, x, -.35, 3.6, .35, '#b7b9b5', '#7d807d', 0); mbox(c, x + .5, -3.1, 2.6, 2.75, '#7f918f', '#4a5a59', .1);
    for (let i = 0; i < 9; i++) { c.fillStyle = lin(c, x + .62 + i * .27, 0, x + .82 + i * .27, 0, '#a5b5b3', '#3c4a49'); c.fillRect(x + .62 + i * .27, -2.8, .19, 2.05); }
    mbox(c, x + .2, -3.95, 1.9, .5, '#8fa19f', '#4d5d5c', .25); c.fillStyle = '#586766'; c.fillRect(x + 1.6, -3.6, .2, .6);
    for (let i = 0; i < 3; i++) { const bx = x + 1.1 + i * .72; for (let j = 0; j < 9; j++) { c.fillStyle = lin(c, bx - .16, 0, bx + .16, 0, '#c88c70', '#6c3c2a'); c.beginPath(); c.ellipse(bx, -3.2 - j * .2, j % 2 ? .11 : .17, .07, 0, 0, 7); c.fill(); } c.fillStyle = '#c9ccc9'; c.fillRect(bx - .05, -5.4, .1, .5); }
    rr(c, x + 1.45, -1.8, .7, .5, .05, '#f3c51c'); stxt(c, '11 kV', x + 1.8, -1.54, .22, '#111');
  }
  c.strokeStyle = 'rgba(70,76,78,.75)'; c.lineWidth = .035; c.beginPath(); for (let x = 3.7; x < 13.7; x += .28) { c.moveTo(x, 0); c.lineTo(x + 1.7, -1.7); c.moveTo(x + 1.7, 0); c.lineTo(x, -1.7); } c.save(); c.beginPath(); c.rect(3.7, -1.7, 10, 1.7); c.clip(); c.beginPath(); for (let x = 1.7; x < 14; x += .3) { c.moveTo(x, 0); c.lineTo(x + 1.7, -1.7); c.moveTo(x + 1.7, 0); c.lineTo(x, -1.7); } c.stroke(); c.restore();
  // switchgear
  for (let i = 0; i < 9; i++) { const x = 15.9 + i * .98 + (i > 4 ? .3 : 0), col = i < 5 ? '#2d6fd6' : '#d2372f'; mbox(c, x, -3.3, .95, 3.0, '#dadcd8', '#a2a6a3', .02); c.fillStyle = col; c.fillRect(x, -3.3, .95, .12); rr(c, x + .16, -2.95, .63, .45, .03, '#1b2326'); for (const [j, k] of [[0, GRN], [1, AMB]]) { sled(c, x + .25 + j * .2, -2.32, .09, .09, k, j ? 'off' : 'on'); } mbox(c, x + .14, -1.95, .67, .7, '#8b918f', '#666c6a', .02); c.fillStyle = '#c33a2a'; c.fillRect(x + .4, -1.75, .16, .3); mbox(c, x + .14, -1.1, .67, .65, '#8b918f', '#666c6a', .02); }
  stxt(c, 'Switchgear A', 18.2, -3.9, .56, '#24303a'); stxt(c, 'Switchgear B', 23, -3.9, .56, '#24303a');
}
const nUps = () => Math.min(8, PLAN.ups), nGen = () => Math.min(6, PLAN.gens), nCh = () => Math.min(8, PLAN.chillers);
function backup(c) {
  const n = nUps(), w = Math.min(1.5, 9 / n); for (let i = 0; i < n; i++) { const x = 25.7 + i * w; mbox(c, x, -3.05, w - .08, 2.75, '#3d4246', '#1b1e20', .03); rr(c, x + w * .28, -2.7, w * .42, .34, .02, '#0d3a4a'); LEDS.push({ x: x + w * .33, y: -2.64, w: w * .3, h: .06, col: BLU, mode: 'on', sd: i }); louvre(c, x + w * .14, -2, w * .68, 1.35, 9); sled(c, x + w * .14, -2.55, .08, .08, GRN, 'on'); }
  stxt(c, n + ' UPS modules', 30.2, -3.9, .56, '#24303a');
  for (let i = 0; i < 6; i++) { const x = 35.6 + i * .86; mbox(c, x, -3.05, .82, 2.75, '#e4e6e2', '#a5aaa8', .02); for (let j = 0; j < 9; j++) { c.fillStyle = '#3b4144'; c.fillRect(x + .08, -2.92 + j * .28, .66, .21); sled(c, x + .62, -2.85 + j * .28, .06, .06, GRN, 'on'); c.fillStyle = '#e0912a'; c.fillRect(x + .13, -2.85 + j * .28, .09, .07); } }
  stxt(c, 'Batteries', 38, -3.9, .56, '#24303a');
  const g = nGen(); stxt(c, g + (g > 1 ? ' generators' : ' generator'), 60, -7.2 - g * .95, .56, '#24303a'); for (let i = g - 1; i >= 0; i--) {
    const x = 53.6 + i * 1.1, y = -i * .95, k = 1 - i * .035; c.save(); c.translate(x, y); c.scale(k, k); shade(c, 0, 11);
    mbox(c, 0, -1, 11, 1, '#4c5254', '#2b2f31', .04); mbox(c, .1, -4.3, 10.8, 3.35, i % 2 ? '#dddcd2' : '#ecebe2', '#a9a89d', .05);
    louvre(c, .5, -3.8, 2.3, 2.5, 13); for (let j = 0; j < 3; j++) { mbox(c, 3.2 + j * 1.75, -3.9, 1.6, 2.8, '#e2e1d6', '#bdbcb0', .03); c.fillStyle = '#444'; c.fillRect(4.55 + j * 1.75, -2.6, .08, .4); } louvre(c, 8.7, -3.8, 1.8, 2.5, 13);
    c.fillStyle = lin(c, 6.6, 0, 7.1, 0, '#d0d3d3', '#5f6567'); c.fillRect(6.6, -6.1, .45, 1.9); c.fillRect(6.6, -6.3, .9, .4); mbox(c, 5.3, -5, 2.6, .7, '#a7adae', '#666c6e', .3);
    rr(c, 3.9, -1.95, 1.7, .5, .04, '#f3c51c'); stxt(c, 'Gen ' + (i + 1), 4.75, -1.68, .32, '#111'); sled(c, 3.5, -3.6, .1, .1, GRN, 'on'); if (i) { c.fillStyle = 'rgba(214,190,160,.12)'; c.fillRect(0, -4.3, 11, 4.3); } c.restore();
  }
}
function cooling(c) {
  const n = nCh(), w = 34 / Math.max(n, 5); const R = -B.f * 3;
  for (let i = 0; i < n; i++) {
    const x = 16 + i * w, q = w - .5; for (const k of [.4, q - .7]) { c.fillStyle = '#555c5e'; c.fillRect(x + k, R - .5, .3, .5); }
    mbox(c, x, R - 2.7, q, 2.25, '#d5d9d8', '#8f9698', .05);
    const m = Math.max(2, Math.floor(q / 1.25)); for (let j = 0; j < m; j++) { const a = x + .15 + j * (q - .3) / m, b = (q - .3) / m - .1; c.save(); c.beginPath(); c.moveTo(a, R - 2.5); c.lineTo(a + b, R - 2.5); c.lineTo(a + b * .62, R - .7); c.lineTo(a + b * .38, R - .7); c.closePath(); c.fillStyle = '#39454a'; c.fill(); c.clip(); c.strokeStyle = 'rgba(210,222,226,.4)'; c.lineWidth = .03; c.beginPath(); for (let t = 0; t < b; t += .09) { c.moveTo(a + t, R - 2.6); c.lineTo(a + t, R); } c.stroke(); c.restore(); mbox(c, a + .05, R - 3.15, b - .1, .46, '#6f787b', '#3a4144', .05); c.fillStyle = '#1d2224'; c.fillRect(a + .12, R - 3.2, b - .24, .08); }
    sled(c, x + q - .25, R - 1.4, .1, .1, GRN, 'on');
  }
  pipe(c, [[17, R + .75], [50.2, R + .75], [50.2, -2.4]], .3, '#3d8fd6'); pipe(c, [[17, R + 1.15], [49.7, R + 1.15], [49.7, -1.9]], .3, '#d0523f');
  for (let i = 0; i < 4; i++) { const x = 41.8 + i * 1.9; pipe(c, [[x + .5, -.9], [x + .5, -2.4], [50.2, -2.4]], .24, '#3d8fd6'); shade(c, x - .1, 1.6, -.3); mbox(c, x - .1, -.55, 1.6, .25, '#8a8f8e', '#565b5a', 0); mbox(c, x + .55, -1.2, .95, .62, '#2f6fae', '#173c63', .12); for (let j = 0; j < 6; j++) { c.fillStyle = 'rgba(0,0,0,.3)'; c.fillRect(x + .68 + j * .12, -1.18, .04, .58); } c.beginPath(); c.arc(x + .3, -.9, .38, 0, 7); c.fillStyle = lin(c, x, -1.3, x + .5, -.5, '#7fb2df', '#1f4f7f'); c.fill(); c.strokeStyle = '#18395a'; c.lineWidth = .05; c.stroke(); }
  pipe(c, [[41.5, -1.9], [49.7, -1.9]], .22, '#d0523f'); stxt(c, 'Chilled-water pumps', 45.6, -3.9, .56, '#24303a');
  for (const x of [15.75, 47.75]) { mbox(c, x, -10.2, 2.7, 4.2 - .1, '#e8eae7', '#a9afae', .04); louvre(c, x + .25, -10.05, 2.2, .8, 6); rr(c, x + .9, -8.9, .9, .6, .04, '#16343f'); sled(c, x + .35, -8.7, .13, .13, FAULT.crah && x > 40 ? AMB : GRN, FAULT.crah && x > 40 ? 'amb' : 'on'); for (const k of [.72, 1.98]) { c.beginPath(); c.arc(x + k, -7.3, .52, 0, 7); c.fillStyle = '#0b0d0e'; c.fill(); FANS.push({ x: x + k, y: -7.3, r: .5, stop: FAULT.crah && x > 40 }); } }
}
function fibre(c) {
  const F = -2 * B.f; for (let i = 0; i < 6; i++) { const x = 25.2 + i * .98; mbox(c, x, F - 2.5, .92, 2.2, '#23272a', '#111315', .02); for (let j = 0; j < 9; j++) { c.fillStyle = '#d8dad6'; c.fillRect(x + .1, F - 2.36 + j * .22, .72, .13); if (S > 10) for (let k = 0; k < 8; k++) { c.fillStyle = k % 2 ? '#2f7fd0' : '#ffc918'; c.fillRect(x + .13 + k * .085, F - 2.33 + j * .22, .05, .07); } } }
  c.fillStyle = lin(c, 0, F - 3.4, 0, F - 3.1, '#ffd84d', '#d29d00'); c.fillRect(24.9, F - 3.4, 6.2, .3); for (let i = 0; i < 6; i++) { c.strokeStyle = '#ffc918'; c.lineWidth = .08; c.beginPath(); c.moveTo(25.6 + i * .98, F - 3.1); c.lineTo(25.6 + i * .98, F - 2.5); c.stroke(); }
  stxt(c, 'Meet-me room', 28.1, F - 4, .56, '#24303a');
  pipe(c, [[-60, 3.2], [24.96, 3.2], [24.96, F - 3.25]], .13, '#ffc918'); pipe(c, [[130, 3.7], [51.2, 3.7], [51.2, F - 3.6], [31, F - 3.6], [31, F - 3.25]], .13, '#ffc918'); pipe(c, [[28, F - 3.25], [28, F - .1], [28, -9.6]], .13, '#ffc918');
  for (const x of [-1.5, 63]) { mbox(c, x, -.05, 1.6, 3.9, '#9b9e9b', '#6b6e6b', .03); c.fillStyle = '#3b3f41'; c.fillRect(x + .15, .15, 1.3, 3.5); c.strokeStyle = '#ffc918'; c.lineWidth = .1; c.beginPath(); c.arc(x + .8, 2.6, .45, 0, 7); c.stroke(); c.fillStyle = '#55595b'; c.fillRect(x + .2, -.14, 1.2, .1); }
}
let rackSprite;
function hall(c, a) {
  const y0 = -B.f - .34; // slab
  for (const [X, W, y, full] of [[18.8, 28.6, y0, 1], [31.8, 18.6, y0 - B.f, 0]]) {
    c.fillStyle = '#5e6567'; c.fillRect(X, y - .75, W, .75); c.fillStyle = 'rgba(0,0,0,.35)'; c.fillRect(X, y - .7, W, .3);
    for (let i = 0; i <= W / .6; i++) { c.fillStyle = '#aeb4b4'; c.fillRect(X + i * .6 - .03, y - .7, .06, .7); } c.fillStyle = lin(c, 0, y - .82, 0, y - .7, '#f4f5f2', '#8f9593'); c.fillRect(X, y - .82, W, .13);
    if (S > 6) for (let i = 0; i < W / .6 - 1; i += 2) { c.fillStyle = '#4c5355'; for (let j = 0; j < 7; j++) c.fillRect(X + i * .6 + .06 + j * .07, y - .8, .035, .08); }
    c.strokeStyle = '#6d7476'; c.lineWidth = .04; for (let i = 0; i < W / 3; i++) { c.beginPath(); c.moveTo(X + 1 + i * 3, y - 5.2); c.lineTo(X + 1 + i * 3, y - 3.3); c.stroke(); }
    for (const [j, col] of [[0, '#2d6fd6'], [1, '#d2372f']]) { c.fillStyle = lin(c, 0, y - 3.5 - j * .22, 0, y - 3.33 - j * .22, '#e6e9e9', col); c.fillRect(X, y - 3.5 - j * .22, W, .16); for (let i = 0; i < W / 1.6; i++) { c.fillStyle = '#26292b'; c.fillRect(X + .4 + i * 1.6 + j * .5, y - 3.4 - j * .22, .22, .22); } }
    c.fillStyle = lin(c, 0, y - 4.35, 0, y - 4.08, '#ffd84d', '#cf9a00'); c.fillRect(X, y - 4.35, W, .27); c.fillStyle = '#8d9395'; c.fillRect(X, y - 4.0, W, .06); for (let i = 0; i < W / .4; i++) c.fillRect(X + i * .4, y - 4.0, .04, .22); c.fillStyle = '#5b4a8a'; c.fillRect(X, y - 3.92, W, .1);
    const n = full ? 33 : 20; for (let i = 0; i < n; i++) {
      const x = X + .5 + i * .84 + (i / 11 | 0) * .1; if (!full && i > 7) { c.setLineDash([.1, .1]); c.strokeStyle = 'rgba(60,70,74,.55)'; c.lineWidth = .025; c.strokeRect(x, y - 2.84, .8, 2.02); c.setLineDash([]); continue; }
      const dy = Math.max(0, 1 - Math.max(0, a * 2.2 - i / n * 1.2)) * -1.2; if (a < 1 && a * 2.2 < i / n * 1.2) continue;
      if (rackSprite) c.drawImage(rackSprite, x, y - 2.84 + dy, .81, 2.02); c.strokeStyle = '#6a7073'; c.lineWidth = .02; c.strokeRect(x, y - 2.84 + dy, .81, 2.02);
      if (dy > -.1) for (let j = 0; j < 7; j++) LEDS.push({ x: x + .16 + hash(i * 9 + j) * .5, y: y - 2.7 + hash(i * 5 + j * 3) * 1.7, w: .035, h: .025, col: hash(i + j * 11) > .85 ? BLU : GRN, mode: 'act', sd: i * 7 + j });
    }
  }
  stxt(c, 'Data hall 1', 33, y0 - 3.1, .42, '#24303a'); stxt(c, 'Data hall 2, first phase', 44.6, y0 - B.f - 3.1, .42, '#24303a');
}
function person(c, x, y, col, sit) { c.fillStyle = '#c99a78'; c.beginPath(); c.arc(x, y - (sit ? 1.35 : 1.62), .13, 0, 7); c.fill(); c.fillStyle = '#2b2320'; c.beginPath(); c.arc(x - .01, y - (sit ? 1.4 : 1.67), .13, 3, 6.4); c.fill(); rr(c, x - .2, y - (sit ? 1.2 : 1.47), .4, .68, .13, col); c.fillStyle = '#27303a'; if (sit) c.fillRect(x - .18, y - .6, .5, .18); else { c.fillRect(x - .16, y - .82, .14, .82); c.fillRect(x + .03, y - .82, .14, .82); } }
function noc(c) {
  const y = -2 * B.f; for (let i = 0; i < 4; i++) { const x = 15.9 + i * 2.2; rr(c, x, y - 4.2, 2.1, 1.35, .04, '#0b0f11'); rr(c, x + .06, y - 4.14, 1.98, 1.23, .02, lin(c, x, y - 4.1, x + 2, y - 3, '#173a4d', '#0e2430')); c.strokeStyle = ['#7be0a0', '#ffd25a', '#79c4ff', '#7be0a0'][i]; c.lineWidth = .035; c.beginPath(); for (let k = 0; k <= 20; k++) c.lineTo(x + .2 + k * .085, y - 3.35 - hash(k + i * 40) * .5); c.stroke(); for (let k = 0; k < 6; k++) { c.fillStyle = i % 2 ? '#79c4ff' : '#7be0a0'; c.fillRect(x + .2 + k * .28, y - 3.05, .18, .07); } }
  for (let i = 0; i < 3; i++) { const x = 16.9 + i * 2.9; person(c, x + .4, y - .02, ['#6e8ea6', '#a65a4a', '#5a7a62'][i], 1); mbox(c, x - .6, y - .82, 2, .1, '#c2a27c', '#8e6f4e', .02); c.fillStyle = '#222'; c.fillRect(x - .5, y - .74, .07, .72); c.fillRect(x + 1.2, y - .74, .07, .72); for (const k of [.05, .75]) { rr(c, x + k - .25, y - 1.4, .62, .42, .03, '#15191b'); c.fillRect(x + k + .03, y - 1, .06, .18); } }
  person(c, 33, -B.f - 1.16, '#ffc918'); person(c, 14.4, -.05, '#e8622a'); c.fillStyle = '#fff'; c.beginPath(); c.arc(14.4, -1.74, .16, 3.1, 6.3); c.fill();
}
function loadbanks(c) { for (let i = 0; i < 5; i++) { const x = 21 + i * 5.2, y = -B.f - 1.16; shade(c, x, 1.5, y); mbox(c, x, y - 1.5, 1.5, 1.4, '#f0762a', '#a3440c', .05); louvre(c, x + .14, y - 1.35, 1.2, .8, 7); LEDS.push({ x: x + .2, y: y - 1.25, w: 1.08, h: .6, col: '#ff5a1c', mode: 'on', sd: i }); c.fillStyle = '#222'; for (const k of [.25, 1.25]) { c.beginPath(); c.arc(x + k, y - .05, .1, 0, 7); c.fill(); } stxt(c, '100 kW', x + .75, y - .3, .24, '#fff'); } }

function drawSite(c, prog) {
  const a = (n) => Math.max(0, Math.min(1, prog - n + 1)), part = (n, f) => { const k = a(n); if (k <= 0) return; c.save(); c.globalAlpha = Math.min(1, k * 1.6); c.translate(0, -3 * (1 - k) * (1 - k)); f(k); c.restore(); };
  sky(c); ground(c, a(1));
  part(1, () => foundation(c)); if (prog < 2.6 && a(2) > 0) { c.globalAlpha = Math.min(1, (2.6 - prog) * 2); crane(c, 11.4); c.globalAlpha = 1; }
  part(2, () => shell(c)); part(6, () => fibre(c)); part(7, (k) => hall(c, k)); part(5, () => cooling(c)); part(3, () => utility(c)); part(4, () => backup(c));
  const k8 = a(8) * (1 - a(9)); if (k8 > 0) { c.globalAlpha = k8; loadbanks(c); c.globalAlpha = 1; } part(9, () => noc(c));
  if (prog > .2 && prog < 1.8) { c.globalAlpha = Math.min(1, (1.8 - prog) * 3); excavator(c, 56); excavator(c, 9); c.globalAlpha = 1; }
}
/* moving flows, in the order: path, colour, width, step from which it exists */
const F1 = -B.f, FLOWS = {
  power: [[[[1, -6], [6.5, -3], [6.5, 1.75], [16.4, 1.75], [16.4, -1.6], [25.8, -1.6]], '#5aa2ff', 3], [[[11, -3], [11, 2.05], [21.4, 2.05], [21.4, -1.2], [25.8, -1.2]], '#ff6a5e', 3], [[[25.8, -1.6], [35, -1.6], [35.15, -9.35], [19, -9.35]], '#5aa2ff', 7], [[[25.8, -1.2], [35.2, -1.2], [35.3, -9.56], [47, -9.56]], '#ff6a5e', 7]],
  gen: [[[[58, -1.4], [58, 1.75], [50, 1.75], [50, .5], [20, .5], [20, -1.6], [25.8, -1.6]], '#ffb020', 4]],
  cool: [[[[17, -16.05], [50.2, -16.05], [50.2, -2.4], [43, -2.4]], '#4fb7ff', 5], [[[42, -1.9], [49.7, -1.9], [49.7, -15.65], [17, -15.65]], '#ff7a5c', 5], [[[17.1, F1 - .7], [28, F1 - .75], [28, F1 - 1.4]], '#4fb7ff', 7], [[[17.1, F1 - .6], [23, F1 - .65], [23, F1 - 1.4]], '#4fb7ff', 7], [[[48.8, F1 - .7], [38, F1 - .75], [38, F1 - 1.4]], '#4fb7ff', 7], [[[48.8, F1 - .6], [43.5, F1 - .65], [43.5, F1 - 1.4]], '#4fb7ff', 7], [[[30, F1 - 3.3], [30, F1 - 4.95], [17.1, F1 - 4.95], [17.1, F1 - 4.4]], '#ff7a5c', 7], [[[36, F1 - 3.3], [36, F1 - 4.95], [49, F1 - 4.95], [49, F1 - 4.4]], '#ff7a5c', 7]],
  net: [[[[-20, 3.2], [24.96, 3.2], [24.96, -14.45], [28, -14.45], [28, -10.1], [47, -10.1]], '#ffe066', 6], [[[90, 3.7], [51.2, 3.7], [51.2, -14.8], [31, -14.8], [31, -14.45], [28, -14.45], [28, -10.1], [19, -10.1]], '#ffe066', 6]],
};

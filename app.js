/* State, camera, input, simulation and the side panel. Drawing lives in gear.js and site.js. */
{
const $ = (i) => document.getElementById(i), cv = $('cv'), ctx = cv.getContext('2d'), panel = $('panel');
const calm = matchMedia('(prefers-reduced-motion:reduce)').matches;
const EX = 158.7, TOP = 66, RX = 1000, MAXKW = 17.7, KEY = 'dc-build-1';

/* ---------- state ---------- */
const plan0 = { mw: 2, kw: 17, red: 'n1', cool: 'free' };
let tab = 'build', step = 9, prog = 9, plan = plan0, devs = [], cables = [], n = 1, undo = [];
let scene = 'rack', sel = null, placing = null, wire = null, hover = null, lights = true, showCables = true;
let flow = { power: false, cool: true, net: false }, tickets = [], closed = 0, fixTime = 0, auto = true, nextFault = 40, load = .82, heat = 0, tid = 1;
window.FAULT = {}; window.PLAN = {};

function calcPlan() {
  const p = plan, pue = { std: 1.5, free: 1.3, liquid: 1.15 }[p.cool], fac = p.mw * pue, r = (x) => p.red === '2n' ? x * 2 : p.red === 'n1' ? x + 1 : x;
  PLAN = { pue, fac, gens: r(Math.ceil(fac / 3)), ups: r(Math.ceil(p.mw / 1.5)), chillers: r(Math.ceil(p.mw * 1.1 / 2)), racks: Math.ceil(p.mw * 1000 / p.kw), cost: p.mw * ({ n: 9, n1: 11, '2n': 14 }[p.red] + (p.cool === 'liquid' ? 1 : 0)), gwh: p.mw * .7 * pue * 8.76 };
}
const dev = (id) => devs.find((d) => d.id === id), devY = (d) => TOP + (42 - (d.u + KIND[d.k].h - 1)) * U;
const free = (u, h, skip) => u >= 1 && u + h - 1 <= 42 && !devs.some((d) => d !== skip && u < d.u + KIND[d.k].h && d.u < u + h);
const portOf = (ref) => { const [a, b] = ref.split(':'); if (a === 'A' || a === 'B') { const p = pduPorts.find((q) => q.id === b); return { ...p, x: RX + (a === 'A' ? 26 : 718) + p.x, y: 68 + p.y, side: a }; } const d = dev(a), p = ports(d.k).find((q) => q.id === b); return { ...p, x: RX + EX + p.x, y: devY(d) + p.y, d }; };
const cableAt = (ref) => cables.find((c) => c.a === ref || c.b === ref);
const refName = (ref) => { const [a] = ref.split(':'), p = portOf(ref); return (p.side ? 'Feed ' + a : dev(a).name) + ', ' + p.label; };
const MATE = { rj45: ['rj45'], sfp: ['sfp'], qsfp: ['lc', 'qsfp'], lc: ['qsfp'], c14: ['c13'], c13: ['c14'], c20: ['c19'], c19: ['c20'], osfp: [] };
const TN = { rj45: 'RJ45 copper', sfp: 'SFP28 25G', qsfp: 'QSFP28 100G', lc: 'LC duplex fibre', c14: 'C14 power inlet', c13: 'C13 power outlet', c20: 'C20 power inlet', c19: 'C19 power outlet', osfp: 'OSFP 400G' };
const cableType = (t) => ({ c13: 'c14', c19: 'c20', lc: 'fibre', qsfp: 'fibre' }[t] || t);
const PRE = { leaf: 'leaf', mgmt: 'mgmt', patch: 'patch', brush: 'brush', srv1: 'srv', flash: 'flash', disk: 'disk', gpu: 'gpu', blank: 'blank' };
function add(k, u) { let i = 1; while (devs.some((d) => d.name === PRE[k] + '-' + String(i).padStart(2, '0'))) i++; const d = { id: 'd' + n++, k, u, name: PRE[k] + '-' + String(i).padStart(2, '0'), st: {} }; devs.push(d); return d; }
function join(a, b) { const t = cableType(portOf(a).t); cables.push({ id: 'c' + n++, a, b, t }); }
function firstFree(owner, t, y) { const l = (owner === 'A' || owner === 'B' ? pduPorts : ports(dev(owner).k)).filter((p) => p.t === t && !cableAt(owner + ':' + p.id)); if (y != null) l.sort((p, q) => Math.abs(68 + p.y - y) - Math.abs(68 + q.y - y)); return l[0] && owner + ':' + l[0].id; }
function autoCable(d) {
  let made = 0; const go = (id, owners, t) => { const a = d.id + ':' + id; if (cableAt(a)) return; for (const o of owners) { const b = o && firstFree(o, t, t[0] === 'c' ? portOf(a).y : null); if (b) { join(a, b); made++; return; } } };
  const of = (k) => devs.filter((x) => x.k === k).map((x) => x.id), L = of('leaf'), M = of('mgmt'), P = of('patch');
  for (const p of ports(d.k)) {
    if (p.t === 'c14' || p.t === 'c20') { const odd = p.pass ? p.id === 'pA' : +p.id.slice(1) % 2; go(p.id, [odd ? 'A' : 'B'], p.t === 'c14' ? 'c13' : 'c19'); }
    if (p.id === 'bmc') go(p.id, M, 'rj45');
    if (p.id === 'n1') go(p.id, [L[0]], 'sfp'); if (p.id === 'n2') go(p.id, [L[1] || L[0]], 'sfp');
    if (d.k === 'leaf' && (p.id === 'q1' || p.id === 'q2')) go(p.id, P, 'lc');
  }
  return made;
}
function starter() {
  devs = []; cables = []; n = 1;
  for (const [k, u] of [['patch', 42], ['brush', 41], ['leaf', 40], ['leaf', 39], ['brush', 38], ['mgmt', 37]]) add(k, u);
  for (let u = 35; u > 27; u--) add('srv1', u); add('flash', 26); add('flash', 24); add('disk', 22); add('disk', 20); for (const u of [18, 17, 16, 15, 14, 13, 12, 11, 10, 9]) add('blank', u); add('gpu', 1);
  devs.forEach(autoCable);
}
const snap = () => JSON.stringify({ devs: devs.map(({ st, ...d }) => d), cables: cables.map(({ bad, out, ...c }) => c), n });
const change = () => { undo.push(snap()); if (undo.length > 60) undo.shift(); };
function restore(s) { const o = JSON.parse(s); const old = devs; devs = o.devs.map((d) => ({ ...d, st: (old.find((x) => x.id === d.id) || {}).st || {}, bad: (old.find((x) => x.id === d.id) || {}).bad })); const oc = cables; cables = o.cables.map((c) => ({ ...c, bad: (oc.find((x) => x.id === c.id) || {}).bad })); n = o.n; }
function save() { try { localStorage.setItem(KEY, JSON.stringify({ rack: snap(), plan, step, tab })); } catch (e) { /* private mode: the page works without it */ } }

/* ---------- power, heat ---------- */
function feeds() {
  const out = { A: 0, B: 0, up: 0, all: 0, dark: [], single: [], capped: 0 };
  for (const d of devs) {
    const w = KIND[d.k].w; if (!w) continue; out.all++;
    const live = ports(d.k).filter((p) => (p.t === 'c14' || p.t === 'c20')).map((p) => { const ref = d.id + ':' + p.id, c = cableAt(ref); const s = d.st[p.id]; return c && !(s && (s.bad || s.out)) ? (c.a === ref ? c.b : c.a)[0] : null; }).filter((x) => x === 'A' || x === 'B');
    if (!live.length) { out.dark.push(d); continue; } out.up++;
    if (new Set(live).size < 2) out.single.push(d); for (const f of live) out[f] += w * (d.k === 'gpu' || tab !== 'run' ? 1 : 1) * loadNow() / live.length / 1000;
  }
  out.kw = out.A + out.B; const used = devs.reduce((s, d) => s + KIND[d.k].h, 0); out.used = used; out.open = 42 - used;
  out.inlet = 21 + out.open * .22 + Math.max(0, out.kw - MAXKW) * .9 + heat; return out;
}
const loadNow = () => tab === 'run' ? load : 1;

/* ---------- camera ---------- */
let W = 10, H = 10, dpr = 1, cam = { x: 0, y: 0, s: 1 }, goal = null, dirty = true, stat = mk(2, 2), statCam = null, cost = 0, lastStatic = 0;
function frameRect(x, y, w, h, pad = [.04, .04, .1, .04], now) { // pad: top right bottom left, as fractions
  const aw = W * (1 - pad[1] - pad[3]), ah = H * (1 - pad[0] - pad[2]), s = Math.min(aw / w, ah / h);
  const g = { x: x + w / 2 - (W * pad[3] + aw / 2) / s, y: y + h / 2 - (H * pad[0] + ah / 2) / s, s }; if (now || calm) { cam = g; goal = null; dirty = true; } else goal = g;
}
const VIEW = {
  site: () => frameRect(-2, -25, 71, 30), front: () => frameRect(-30, -30, 860, 2100), rear: () => frameRect(RX - 30, -30, 860, 2100),
  both: () => frameRect(-60, -60, 1920, 2180), ports: () => { const d = devs.find((x) => x.k === 'leaf') || devs[0]; const y = d ? devY(d) : TOP; frameRect(RX + EX + 10, y - 40, W < 600 ? 170 : 300, 190); },
};
let view = 'both';
function setView(v) { view = v; const s = v === 'site' ? 'site' : 'rack'; if (s !== scene) { scene = s; stat.width = 2; statCam = null; if (v === 'site') { cam = { x: 10, y: -20, s: 30 }; } else { frameRect(-900, -400, 3600, 2700, undefined, true); } dirty = true; } VIEW[v](); bars(); }
const STEPVIEW = { 1: [4, -7, 60, 14], 2: [8, -30, 50, 32], 3: [-3, -20, 30, 24], 4: [14, -18, 56, 21], 5: [14, -22, 40, 24], 6: [-3, -18, 60, 24], 7: [14, -13, 38, 9], 8: [14, -13, 38, 9], 9: [-2, -25, 71, 30] };
const px = () => cam.s * dpr;

/* ---------- rack scene ---------- */
function room(c) {
  const X0 = cam.x - 50, X1 = cam.x + W / cam.s + 50; c.fillStyle = lin(c, 0, -900, 0, 2000, '#7d8588', '#c9cecd', '#aeb5b5'); c.fillRect(X0, cam.y - 50, X1 - X0, 2050 - cam.y);
  for (let x = Math.floor(X0 / 1200) * 1200; x < X1; x += 1200) { box(c, x + 900, -900, 3, 2900, 'rgba(0,0,0,.18)'); box(c, x + 903, -900, 2, 2900, 'rgba(255,255,255,.3)'); }
  // overhead: luminaire, ladder rack, yellow fibre raceway
  for (let x = Math.floor(X0 / 1000) * 1000; x < X1; x += 1000) { rr(c, x + 60, -560, 840, 20, 6, '#fffef2'); const g = c.createRadialGradient(x + 480, -530, 20, x + 480, -530, 900); g.addColorStop(0, 'rgba(255,255,240,.5)'); g.addColorStop(1, 'rgba(255,255,240,0)'); c.fillStyle = g; c.fillRect(x - 420, -560, 1800, 1000); }
  box(c, X0, -200, X1 - X0, 16, lin(c, 0, -200, 0, -184, '#e1e4e4', '#6c7274')); for (let x = Math.floor(X0 / 150) * 150; x < X1; x += 150) box(c, x, -230, 10, 40, '#7b8183');
  for (let i = 0; i < 9; i++) box(c, X0, -214 + i * 1.6, X1 - X0, 5.4, lin(c, 0, -214 + i * 1.6, 0, -208 + i * 1.6, ['#9d7cd0', '#8a8f91', '#5a3f8d'][i % 3], '#2c2140'));
  box(c, X0, -350, X1 - X0, 74, lin(c, 0, -350, 0, -276, '#ffe37a', '#ffc918', '#c89200')); box(c, X0, -350, X1 - X0, 4, '#fff3'); for (let x = Math.floor(X0 / 600) * 600; x < X1; x += 600) { box(c, x, -354, 26, 82, '#d8a300'); screw(c, x + 13, -338, 5); screw(c, x + 13, -288, 5); box(c, x + 10, -700, 6, 346, '#8d9395'); }
  // floor
  box(c, X0, 2000, X1 - X0, 3000, lin(c, 0, 2000, 0, 2900, '#878e8f', '#c9cdcb', '#dcdedb')); c.strokeStyle = 'rgba(0,0,0,.22)'; c.lineWidth = 2.4; c.beginPath();
  for (let i = -30; i < 34; i++) { c.moveTo(900 + i * 300, 2000); c.lineTo(900 + i * 1500, 3800); } for (const y of [2055, 2140, 2270, 2470, 2790, 3300]) { c.moveTo(X0, y); c.lineTo(X1, y); } c.stroke();
}
function frame(c, X, rear) {
  c.save(); c.shadowColor = 'rgba(0,0,0,.55)'; c.shadowBlur = 50 * S; c.shadowOffsetX = -14 * S; c.shadowOffsetY = 8 * S; box(c, X, 0, 800, 2000, '#111'); c.restore();
  box(c, X, 0, 800, 2000, lin(c, X, 0, X + 800, 0, '#3a3d40', '#1c1e20', '#17191a', '#1c1e20', '#303336')); if (S > .4) texture(c, powder, X, 0, 800, 2000, 60, .8);
  plate(c, X, 0, 800, 44, '#4a4d50', '#1f2123', 3); rr(c, X + 330, 10, 140, 24, 2, '#eceae3'); txt(c, rear ? 'A07 rear, hot aisle' : 'A07 front, cold aisle', X + 400, 22.5, 14, '#111', 'center', 700);
  box(c, X + 22, 46, 756, 1908, lin(c, X, 0, X + 800, 0, '#0a0b0c', '#131517', '#0a0b0c')); box(c, X + 22, 46, 756, 40, lin(c, 0, 46, 0, 86, '#000', '#0000'));
  plate(c, X, 1948, 800, 34, '#3b3e41', '#17191a', 2); for (const x of [60, 700]) { rr(c, X + x, 1980, 40, 20, 3, '#0c0d0e'); }
  if (!rear) for (const x of [26, 666]) { plate(c, X + x, 50, 108, 1896, '#2a2d2f', '#212426'); mesh(c, X + x + 14, 70, 80, 1856, 6, '#33373a'); }
  // depth of the empty cabinet: rear rails and the far door
  mesh(c, X + 200, 60, 400, 1880, 7, '#1c1f21', '#08090a'); box(c, X + 200, 50, 400, 1900, lin(c, X + 200, 0, X + 600, 0, 'rgba(0,0,0,.85)', 'rgba(0,0,0,.25)', 'rgba(0,0,0,.85)'));
  for (const x of [EX - 1, EX + PW - 19]) {
    box(c, X + x, 50, 20, 1896, lin(c, X + x, 0, X + x + 20, 0, '#6b7073', '#3a3e41')); if (S < .3) continue;
    for (let u = 0; u < 42; u++) { const y = TOP + u * U; if (y + U < cam.y || y > cam.y + H / cam.s) continue; for (const k of [6.3, 22.2, 38.1]) { box(c, X + x + 5, y + k - 4.7, 9.5, 9.5, '#050606'); box(c, X + x + 5, y + k + 4.4, 9.5, .5, '#9aa0a3'); } }
  }
  if (S > .25) for (let u = 0; u < 42; u++) { const y = TOP + u * U + 22; txt(c, 42 - u, X + EX - 10, y, 11, '#c9cdcf', 'center'); txt(c, 42 - u, X + EX + PW + 10, y, 11, '#c9cdcf', 'center'); if (S > .4) { box(c, X + EX - 18, y + 22, 15, .7, '#777'); box(c, X + EX + PW + 3, y + 22, 15, .7, '#777'); } }
}
const usedOf = (d) => { const o = {}; for (const c of cables) for (const r of [c.a, c.b]) { const [a, b] = r.split(':'); if (a === d.id) o[b] = c; } return o; };
function rackDevs(c, X, rear, slide) {
  const ordered = [...devs].sort((a, b) => a.u - b.u);
  for (const d of ordered) {
    const y = devY(d), h = KIND[d.k].h * U; if (y > cam.y + H / cam.s + 20 || y + h < cam.y - 20) if (slide !== 1) continue;
    c.save(); OX = X + EX; OY = y; const k = d.in == null ? 1 : d.in; if (k < 1) { c.globalAlpha = Math.min(1, k * 2); const z = 1 + (1 - k) * .16; c.translate(OX + PW / 2, y + h / 2 + (1 - k) * 30); c.scale(z, z); c.translate(-PW / 2, -h / 2); c.shadowColor = '#000a'; c.shadowBlur = 40 * S * (1 - k); } else c.translate(OX, y);
    if (rear) drawRear(c, d, usedOf(d)); else drawFront(c, d); c.restore();
  }
  OX = OY = 0;
}
function route(q) {
  const a = portOf(q.a), b = portOf(q.b), i = +q.id.slice(1), h1 = hash(i), h2 = hash(i + 77), ax = a.x + a.w / 2, bx = b.x + b.w / 2, ay = a.y + a.h * .62, by = b.y + b.h * .62;
  const power = q.t === 'c14' || q.t === 'c20', pdu = b.side || a.side; let left = power ? pdu === 'A' : (dev(q.a.split(':')[0]).k === 'patch' || q.t === 'fibre') ? h1 < .5 : portOf(q.a).id !== 'n2';
  const lane = RX + (power ? (left ? 88 + h1 * 13 : 698 + h1 * 13) : left ? 108 + h1 * 26 : 666 + h1 * 26);
  if (portOf(q.a).pass || portOf(q.b).pass) { const s = a.pass ? a : b, o = a.pass ? b : a; return [[s.x + s.w / 2, s.y + s.h * .6], [s.x + s.w / 2, s.y + 26 + h2 * 5], [lane, s.y + 26 + h2 * 5], [lane, o.y + o.h * .7], [o.x + o.w / 2, o.y + o.h * .5]]; }
  const da = (power ? 9 : 5) + h2 * 5, db = (power ? 2 : 5) + h1 * 6; return [[ax, ay], [ax, ay + da], [lane, ay + da + h1 * 4], [lane, by + db], [bx, by + db], [bx, by]];
}
function strand(c, pts, d, col, a = 1) {
  const path = () => { c.beginPath(); c.moveTo(...pts[0]); for (let i = 1; i < pts.length - 1; i++) { const [x0, y0] = pts[i - 1], [x, y] = pts[i], [x1, y1] = pts[i + 1], r = Math.min(d * 3.2, Math.hypot(x - x0, y - y0) * .5, Math.hypot(x1 - x, y1 - y) * .5); c.arcTo(x, y, x1, y1, Math.max(.01, r)); } c.lineTo(...pts[pts.length - 1]); };
  c.lineCap = 'round'; c.lineJoin = 'round'; c.globalAlpha = a;
  c.save(); c.translate(1.4, 3.2); c.strokeStyle = 'rgba(0,0,0,.28)'; c.lineWidth = d * 1.5; path(); c.stroke(); c.restore();
  c.strokeStyle = '#0b0c0d'; c.lineWidth = d; path(); c.stroke(); c.strokeStyle = col; c.lineWidth = d * .84; path(); c.stroke();
  if (S > .5) { c.save(); c.translate(d * .12, d * .2); c.strokeStyle = 'rgba(0,0,0,.28)'; c.lineWidth = d * .42; path(); c.stroke(); c.restore(); c.save(); c.translate(-d * .14, -d * .18); c.strokeStyle = 'rgba(255,255,255,.5)'; c.lineWidth = d * .16; path(); c.stroke(); c.restore(); }
  c.globalAlpha = 1;
}
const cableCol = (q) => { const C = CABLE[q.t]; return (q.t === 'c14' || q.t === 'c20') && [q.a, q.b].some((r) => r[0] === 'B') ? C.b : C.a; };
function drawRackScene(c) {
  room(c);
  for (const X of [-1660, -830, 1830, 2660]) { box(c, X, 0, 800, 2000, '#17191a'); plate(c, X, 0, 800, 2000, '#36393c', '#191b1d', 4); mesh(c, X + 40, 50, 720, 1890, 9, '#2d3033'); box(c, X + 40, 50, 720, 1890, lin(c, X, 0, X + 800, 0, 'rgba(255,255,255,.12)', 'rgba(0,0,0,.2)', 'rgba(255,255,255,.05)')); rr(c, X + 745, 950, 18, 150, 5, '#aeb4b6'); led(c, X + 751, 970, 6, 6, GRN, 'on'); }
  // structural column between the two views
  box(c, 812, 0, 176, 2000, lin(c, 812, 0, 988, 0, '#8b9192', '#d9dcda', '#9ba1a1')); rr(c, 840, 700, 120, 158, 4, '#fff'); rr(c, 846, 706, 108, 34, 2, '#ffc918'); txt(c, 'Row A', 900, 724, 22, '#111', 'center', 700); txt(c, 'Rack A07', 900, 768, 20, '#111', 'center', 700); txt(c, 'Same rack, seen', 900, 800, 14, '#333', 'center', 500); txt(c, 'from both sides', 900, 818, 14, '#333', 'center', 500);
  // patch bundles dropping in from the tray
  for (let i = 0; i < 10; i++) { const x = RX + 112 + i * 4.5; strand(c, [[x - 60 + i * 8, -205], [x, -90 + i * 3], [x, 60]], 5, ['#7d56b8', '#2fc4c0'][i % 2]); } for (let i = 0; i < 4; i++) strand(c, [[RX + 640 + i * 9, -290], [RX + 676 + i * 4, -120], [RX + 676 + i * 4, 60]], 3, '#ffc918');
  if (cam.x < 850) { frame(c, 0, 0); rackDevs(c, 0, 0); }
  if (cam.x + W / cam.s > 950) {
    frame(c, RX, 1); rackDevs(c, RX, 1);
    for (const [s, x] of [['A', 26], ['B', 718]]) { c.save(); c.translate(RX + x, 68); OX = RX + x; OY = 68; drawPdu(c, s); c.restore(); } OX = OY = 0;
    const al = showCables ? 1 : .13, ord = { c20: 0, c14: 1, rj45: 2, sfp: 3, fibre: 4 }; const list = cables.filter((q) => !q.out && ![q.a, q.b].some((r) => { const p = portOf(r); return p.d && (p.d.st[p.id] || {}).out > 0; })).sort((a, b) => ord[a.t] - ord[b.t]);
    for (const q of list) strand(c, route(q), CABLE[q.t].d, cableCol(q), al);
    if (showCables && S > .25) for (const x of [106, 664]) for (let y = 260; y < 1900; y += 310) { rr(c, RX + x, y, 32, 13, 3, lin(c, 0, y, 0, y + 13, '#3a3d40', '#0d0e0f')); }
    for (const q of list) for (const r of [q.a, q.b]) { const p = portOf(r); if (S < .3) continue; c.globalAlpha = showCables ? 1 : .5; plug(c, p, cableCol(q)); c.globalAlpha = 1; }
  }
  // polished-floor reflection of whatever was just drawn above the floor line
  const fy = (2000 - cam.y) * px(); if (fy > 0 && fy < stat.height) { const h = Math.min(fy, stat.height - fy, 420 * px()); if (h > 2) { c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = .2; c.translate(0, fy * 2); c.scale(1, -1); c.drawImage(stat, 0, fy - h, stat.width, h, 0, fy - h, stat.width, h); c.restore(); c.fillStyle = lin(c, 0, 2000, 0, 2380, 'rgba(0,0,0,.45)', 'rgba(200,204,202,.0)'); c.fillRect(cam.x, 2000, W / cam.s, 380); } }
}
function makeSprite() { // the visitor's own rack, reused for every rack in the hall
  const keep = [S, LEDS, FANS, cam, W, H]; const k = mk(216, 540), c = k.getContext('2d'); S = .27; LEDS = []; FANS = []; cam = { x: 0, y: 0, s: 1 }; W = 9999; H = 9999; c.scale(.27, .27); frame(c, 0, 0); rackDevs(c, 0, 0, 1); rackSprite = k;[S, LEDS, FANS, cam, W, H] = keep;
}

/* ---------- render ---------- */
const glows = {}; const glow = (col) => { if (glows[col]) return glows[col]; const k = mk(64, 64), c = k.getContext('2d'), g = c.createRadialGradient(32, 32, 0, 32, 32, 32); g.addColorStop(0, col); g.addColorStop(.25, col + '88'); g.addColorStop(1, col + '00'); c.fillStyle = g; c.fillRect(0, 0, 64, 64); return glows[col] = k; };
function renderStatic() {
  const t = performance.now(); if (stat.width !== cv.width || stat.height !== cv.height) { stat.width = cv.width; stat.height = cv.height; }
  const c = stat.getContext('2d'); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = 1; S = px(); LEDS = []; FANS = []; OX = OY = 0; c.setTransform(S, 0, 0, S, -cam.x * S, -cam.y * S);
  if (scene === 'site') drawSite(c, prog); else drawRackScene(c);
  statCam = { ...cam }; dirty = false; cost = performance.now() - t; lastStatic = performance.now();
}
const lit = (l, t) => { const s = l.sd; if (l.mode === 'on') return 1; if (l.mode === 'amb') return Math.sin(t * 7) > 0 ? 1 : .15; if (l.mode === 'fast') return Math.sin(t * 22 + s) > 0 ? 1 : .1; if (calm) return 1; return hash(Math.floor(t * (6 + s % 7)) + s) > .38 ? 1 : .12; };
let mouse = null;
function draw(t) {
  const moved = !statCam || statCam.x !== cam.x || statCam.y !== cam.y || statCam.s !== cam.s, now = performance.now();
  if (dirty || (moved && (cost < 18 || now - lastStatic > 110 + cost * 2))) renderStatic();
  const c = ctx; S = px(); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = 1; c.globalCompositeOperation = 'source-over'; c.fillStyle = '#5a6265'; c.fillRect(0, 0, cv.width, cv.height);
  const k = cam.s / statCam.s; c.drawImage(stat, (statCam.x - cam.x) * S, (statCam.y - cam.y) * S, stat.width * k, stat.height * k);
  c.setTransform(S, 0, 0, S, -cam.x * S, -cam.y * S); const x0 = cam.x, x1 = cam.x + W / cam.s, y0 = cam.y, y1 = cam.y + H / cam.s;
  for (const f of FANS) { if (f.x + f.r < x0 || f.x - f.r > x1 || f.y + f.r < y0 || f.y - f.r > y1 || f.r * S < 2) continue; fanBlades(c, f.x, f.y, f.r, calm || f.stop ? .4 : t * 9 + f.x); if (!f.stop && !calm) { c.globalAlpha = .35; fanBlades(c, f.x, f.y, f.r, t * 9 + f.x + .3); c.globalAlpha = 1; } fanGuard(c, f.x, f.y, f.r); }
  if (scene === 'site') { chillerFans(c, t); flows(c, t); }
  const dark = scene === 'rack' ? !lights : false; if (dark) { c.fillStyle = 'rgba(3,6,11,.7)'; c.fillRect(x0, y0, x1 - x0, y1 - y0); }
  if (scene === 'rack') pduScreens(c);
  const gs = dark ? 15 : 4.5; c.globalCompositeOperation = 'lighter';
  for (const l of LEDS) { if (l.x > x1 || l.x + l.w < x0 || l.y > y1 || l.y + l.h < y0) continue; const a = lit(l, t); if (a < .05) continue; const cx = l.x + l.w / 2, cy = l.y + l.h / 2, r = Math.max(l.w, l.h) * gs; c.globalAlpha = a * (dark ? .6 : .3); c.drawImage(glow(l.col), cx - r / 2, cy - r / 2, r, r); }
  c.globalCompositeOperation = 'source-over';
  for (const l of LEDS) { if (l.x > x1 || l.x + l.w < x0 || l.y > y1 || l.y + l.h < y0) continue; c.globalAlpha = lit(l, t); c.fillStyle = l.col; c.fillRect(l.x, l.y, l.w, l.h); if (l.w * S > 5) { c.fillStyle = 'rgba(255,255,255,.65)'; c.fillRect(l.x + l.w * .25, l.y + l.h * .2, l.w * .5, l.h * .35); } }
  c.globalAlpha = 1; marks(c, t);
}
function chillerFans(c, t) { if (prog < 5) return; const n = Math.min(8, PLAN.chillers), w = 34 / Math.max(n, 5), q = w - .5, m = Math.max(2, Math.floor(q / 1.25)); for (let i = 0; i < n; i++) for (let j = 0; j < m; j++) { const a = 16 + i * w + .15 + (j + .5) * (q - .3) / m, r = ((q - .3) / m - .3) / 2, k = calm ? .8 : Math.abs(Math.cos(t * 8 + j)); c.fillStyle = '#aab2b4'; c.fillRect(a - r * k, -B.f * 3 - 3.08, r * 2 * k, .07); } }
function line(c, pts, col, w, t, sp = 3) { c.lineJoin = 'round'; c.lineCap = 'round'; c.beginPath(); pts.forEach((p, i) => i ? c.lineTo(...p) : c.moveTo(...p)); c.strokeStyle = 'rgba(10,14,18,.55)'; c.lineWidth = w * 2.1; c.setLineDash([]); c.stroke(); c.strokeStyle = col; c.lineWidth = w; c.setLineDash([.55, .6]); c.lineDashOffset = calm ? 0 : -t * sp; c.stroke(); c.setLineDash([]); }
function flows(c, t) {
  const o = FAULT.outage, onGen = o && o.t >= 10, draw = (k) => FLOWS[k].forEach((f, i) => { if (prog < f[2]) return; if (k === 'power' && o && i < 2) return; line(c, f[0], f[1], .13, t); });
  if (flow.cool) draw('cool'); if (flow.net) draw('net'); if (flow.power || o) draw('power'); if (onGen) {
    draw('gen'); const g = Math.min(6, PLAN.gens); for (let i = 0; i < g; i++) for (let j = 0; j < 14; j++) { const a = (t * .35 + j / 14 + i * .3) % 1, x = 53.6 + i * 1.1 + 7.4 + a * 5 + Math.sin(j * 7 + t) * .3, y = -i * .95 - 6.3 - a * 9; c.globalAlpha = (1 - a) * .16; c.fillStyle = '#2c2a28'; c.beginPath(); c.arc(x, y, .3 + a * 1.9, 0, 7); c.fill(); } c.globalAlpha = 1; }
  if (o && o.t < 10) { c.fillStyle = `rgba(8,12,18,${.42 + .1 * Math.sin(t * 3)})`; c.fillRect(15, -16.8, 36, 5.4); }
}
let F = null;
function pduScreens(c) { if (!F || S < .35) return; for (const [s, x] of [['A', 26], ['B', 718]]) { const X = RX + x + 28; txt(c, F[s].toFixed(1) + ' kW', X, 95, 9.5, '#7fd6ff', 'center', 700); txt(c, (F[s] * 1000 / 690).toFixed(1) + ' A', X, 106, 7, '#d8f2ff', 'center'); } }
const outline = (c, x, y, w, h, col = '#ffc918') => { c.lineWidth = 3.4 / cam.s; c.strokeStyle = '#000a'; c.strokeRect(x, y, w, h); c.lineWidth = 2 / cam.s; c.strokeStyle = col; c.strokeRect(x, y, w, h); };
function marks(c, t) {
  if (scene === 'site') { const h = (sel && sel.part) || (hover && hover.part); if (h && prog >= PARTS[h].s) outline(c, ...PARTS[h].r); return; }
  for (const k of tickets) { if (Math.sin(t * 5) < -.2 && !calm) continue; const r = faultRect(k); if (r) outline(c, r[0] - 2, r[1] - 2, r[2] + 4, r[3] + 4, '#ff9f1a'); }
  if (sel && sel.dev && dev(sel.dev)) { const d = dev(sel.dev), h = KIND[d.k].h * U; for (const X of [0, RX]) outline(c, X + EX, devY(d), PW, h); }
  if (sel && sel.port) { const p = portOf(sel.port); outline(c, p.x - 1, p.y - 1, p.w + 2, p.h + 2); const q = cableAt(sel.port); if (q) { const pts = route(q); c.beginPath(); c.lineJoin = 'round'; pts.forEach((v, i) => i ? c.lineTo(...v) : c.moveTo(...v)); c.strokeStyle = '#fff'; c.lineWidth = Math.max(1.5, 3 / cam.s); c.setLineDash([12, 9]); c.lineDashOffset = -t * 40; c.stroke(); c.setLineDash([]); const o = portOf(q.a === sel.port ? q.b : q.a); outline(c, o.x - 1, o.y - 1, o.w + 2, o.h + 2); } }
  if (hover && hover.port && !placing) { const p = portOf(hover.port); outline(c, p.x - 1, p.y - 1, p.w + 2, p.h + 2, '#fff'); }
  if (wire) { const p = portOf(wire), a = [p.x + p.w / 2, p.y + p.h / 2]; outline(c, p.x - 1, p.y - 1, p.w + 2, p.h + 2); if (mouse) { const b = toWorld(mouse.x, mouse.y); strand(c, [a, [a[0], a[1] + 20], [b[0], Math.max(a[1], b[1]) + 40], b], CABLE[cableType(p.t)].d, CABLE[cableType(p.t)].a); } }
  if (placing) { const h = KIND[placing].h; for (let u = 1; u <= 42; u++) if (free(u, 1)) for (const X of [0, RX]) { c.fillStyle = 'rgba(255,201,24,.2)'; c.fillRect(X + EX + 21, TOP + (42 - u) * U + 2, PW - 42, U - 4); }
    if (hover && hover.u) { const u = slotFor(hover.u, h), ok = u != null; const uu = ok ? u : Math.min(hover.u, 43 - h); for (const X of [0, RX]) { c.fillStyle = ok ? 'rgba(255,201,24,.55)' : 'rgba(220,40,30,.5)'; c.fillRect(X + EX, TOP + (42 - uu - h + 1) * U, PW, h * U); } } }
}
const slotFor = (u, h) => { for (let k = 0; k < h; k++) if (free(u - k, h)) return u - k; return null; };

/* ---------- picking ---------- */
const toWorld = (x, y) => [cam.x + x / cam.s, cam.y + y / cam.s];
function pick(mx, my) {
  const [x, y] = toWorld(mx, my), inr = (r, m = 0) => x >= r.x - m && x <= r.x + r.w + m && y >= r.y - m && y <= r.y + r.h + m;
  if (scene === 'site') { for (const [k, p] of Object.entries(PARTS)) if (prog >= p.s && inr({ x: p.r[0], y: p.r[1], w: p.r[2], h: p.r[3] })) return { part: k }; return null; }
  const rear = x > 900, X = rear ? RX : 0, m = 4 / cam.s;
  if (rear) for (const [s, o] of [['A', 26], ['B', 718]]) if (x > RX + o && x < RX + o + 56) { const p = pduPorts.find((q) => inr({ x: RX + o + q.x, y: 68 + q.y, w: q.w, h: q.h }, m)); return p ? { port: s + ':' + p.id } : { pdu: s }; }
  if (x < X - 5 || x > X + 805) return null; const u = 42 - Math.floor((y - TOP) / U), d = devs.find((q) => u >= q.u && u < q.u + KIND[q.k].h);
  if (!d) return u >= 1 && u <= 42 && x > X + EX && x < X + EX + PW ? { u } : null;
  const lx = x - X - EX, ly = y - devY(d), has = (r, g = 0) => lx >= r.x - g && lx <= r.x + r.w + g && ly >= r.y - g && ly <= r.y + r.h + g, o = { dev: d.id, u };
  if (rear) { for (const p of ports(d.k)) if ((p.t === 'c14' || p.t === 'c20') && !p.pass) { const i = +p.id.slice(1), s = d.st[p.id]; if (s && (s.bad || s.out) && has(psuBox(d.k, i))) return { ...o, psu: p.id }; } const p = ports(d.k).find((q) => has(q, Math.min(m, 1.5))); if (p && p.w * cam.s > 5) return { ...o, port: d.id + ':' + p.id }; }
  else { const i = drives(d.k).findIndex((r) => has(r)); if (i >= 0 && cam.s > .25) return { ...o, bay: i }; }
  return x > X + EX - 40 && x < X + EX + PW + 40 ? o : null;
}
function tipText(h) {
  if (h.part) return `<b>${PARTS[h.part].n}</b>`; if (h.pdu) return `<b>Power strip, feed ${h.pdu}</b>${F ? F[h.pdu].toFixed(1) + ' kW now' : ''}`;
  if (placing) return h.u ? `<b>${KIND[placing].n}</b>${slotFor(h.u, KIND[placing].h) != null ? 'Click to mount at U' + slotFor(h.u, KIND[placing].h) : 'Does not fit here'}` : '';
  if (h.port) { const q = cableAt(h.port), p = portOf(h.port); return `<b>${refName(h.port)}</b>${TN[p.t]}<br>${q ? 'to ' + refName(q.a === h.port ? q.b : q.a) : p.t === 'osfp' ? 'Dust cap fitted' : 'Empty'}`; }
  if (h.bay != null) { const s = dev(h.dev).st['d' + h.bay] || {}; return `<b>${dev(h.dev).name}, drive bay ${h.bay}</b>${s.out ? 'Empty, waiting for a spare' : s.bad ? 'Failure predicted' : s.fix ? 'Rebuilding' : 'Healthy'}`; }
  if (h.psu) return `<b>${dev(h.dev).name}, supply ${h.psu.slice(1)}</b>${dev(h.dev).st[h.psu].out ? 'Empty bay' : 'Failed'}`;
  if (h.dev) return `<b>${dev(h.dev).name}</b>${KIND[dev(h.dev).k].n}`; if (h.u) return `<b>U${h.u} is open</b>Hot air can leak through`; return '';
}

/* ---------- actions ---------- */
let toastT; function toast(s, bad) { const e = $('toast'); e.textContent = s; e.className = 'on' + (bad ? ' bad' : ''); clearTimeout(toastT); toastT = setTimeout(() => e.className = bad ? 'bad' : '', 3600); }
const anims = []; function anim(o, k, a, b, ms, done) { o[k] = a; anims.push({ o, k, a, b, t: 0, ms: calm ? 1 : ms, done }); }
function touched() { dirty = true; F = feeds(); makeSprite(); save(); render(); }
function connect(a, b) {
  const p = portOf(a), q = portOf(b); wire = null; if (a === b) return render();
  if (a.split(':')[0] === b.split(':')[0]) { toast('That would plug the device into itself.', 1); return render(); }
  if (!MATE[p.t].includes(q.t)) { toast(`${TN[p.t]} doesn’t mate with ${TN[q.t]}. ${p.t === 'osfp' || q.t === 'osfp' ? 'The 400G fabric is wired in its own row.' : 'Look for ' + MATE[p.t].map((t) => TN[t]).join(' or ') + '.'}`, 1); return render(); }
  change(); join(a, b); sel = { port: a }; toast(`${CABLE[cableType(p.t)].name[0].toUpperCase() + CABLE[cableType(p.t)].name.slice(1)} connected.`); clunk(); touched();
}
function tap(h) {
  if (!h) { sel = null; wire = null; return render(); }
  if (placing) { if (!h.u) return; const u = slotFor(h.u, KIND[placing].h); if (u == null) return toast('Something is already mounted there.', 1); mount(placing, u); return; }
  if (h.part) { sel = h; const k = tickets.find((q) => q.type === 'crah'); if (k && h.part === 'crah2') return act(k.id); return render(1); }
  const tk = tickets.find((k) => k.dev === h.dev && ((k.type === 'drive' && k.bay === h.bay) || (k.type === 'psu' && (k.p === h.psu || h.port === k.dev + ':' + k.p)))) || (h.port && tickets.find((k) => k.type === 'link' && cableAt(h.port) && cableAt(h.port).id === k.cable));
  if (tk) return act(tk.id);
  if (h.port) { if (wire) return cableAt(h.port) ? toast('That port is taken.', 1) : connect(wire, h.port); if (cableAt(h.port)) { sel = { port: h.port, dev: null }; return render(1); } if (portOf(h.port).t === 'osfp') return toast('The 400G fabric is wired in its own row, so these stay capped.'); wire = h.port; sel = null; return render(1); }
  if (h.bay != null && tickets.some((k) => k.type === 'drive' && k.dev === h.dev)) return toast(`Bay ${h.bay} is healthy. Pulling the wrong drive now could lose the array. Find the amber light.`, 1);
  sel = h.dev ? { dev: h.dev } : null; if (h.u && !h.dev) toast(`U${h.u} is open. Pick something from the equipment list to fill it.`); render(1);
}
function mount(k, u) { change(); const d = add(k, u); anim(d, 'in', 0, 1, 420, () => { delete d.in; clunk(); }); sel = { dev: d.id }; if (!KIND[k].w || !free(1, 1)) placing = k === 'blank' && devs.reduce((s, q) => s + KIND[q.k].h, 0) < 42 ? k : null; else placing = null; touched(); }
function remove(id) { change(); const lost = tickets.filter((k) => k.dev === id || (k.cable && cables.some((c) => c.id === k.cable && (c.a.startsWith(id + ':') || c.b.startsWith(id + ':'))))); tickets = tickets.filter((k) => !lost.includes(k)); devs = devs.filter((d) => d.id !== id); cables = cables.filter((c) => !c.a.startsWith(id + ':') && !c.b.startsWith(id + ':')); sel = null; touched(); }

/* ---------- faults ---------- */
const FT = {
  drive: { t: (k) => `Drive failing in ${dev(k.dev).name}`, w: (k) => `Bay ${k.bay} reports growing read errors. The array still has a full copy of the data, so swap it with the server running.`, s: ['Pull the drive', 'Insert the spare'] },
  psu: { t: (k) => `Power supply dead in ${dev(k.dev).name}`, w: () => 'The other feed is carrying the whole machine. It stays up, with nothing left in reserve.', s: ['Unplug and pull it', 'Fit the spare'] },
  link: { t: () => 'Errors on a switch uplink', w: (k) => { const q = cables.find((c) => c.id === k.cable); return `${refName(q.a)} is dropping packets. The usual cause is a speck of dust on the fibre end face.`; }, s: ['Unplug the connector', 'Clean the end face', 'Reseat it'] },
  crah: { t: () => 'Fan failure in air handler 2', w: () => 'The hall is warming. Rack inlets should stay between 18 and 27 °C.', s: ['Speed up air handler 1', 'Replace the fan motor'] },
  outage: { t: () => 'Grid power lost', w: () => { const t = FAULT.outage.t; return t < 3 ? 'The batteries took over at once. The controls are waiting to see if the grid returns.' : t < 10 ? 'Generators are cranking and coming up to speed. The batteries still hold the load.' : t < 26 ? 'Generators are carrying the building and the batteries are recharging. The grid is still out.' : 'The grid is back and stable. Move the load over when you’re ready.'; }, s: ['Transfer back to the grid'] },
};
function raise(type) {
  if (type !== 'outage' && tickets.some((k) => k.type === type) || (type === 'outage' && FAULT.outage)) return toast('That fault is already open.');
  const any = (l) => l[Math.random() * l.length | 0], k = { id: tid++, type, stage: 0, t: 0 };
  if (type === 'drive') { const d = any(devs.filter((q) => drives(q.k).length)); if (!d) return toast('Mount a server first.', 1); k.dev = d.id; k.bay = Math.random() * drives(d.k).length | 0; d.st['d' + k.bay] = { bad: 1 }; d.bad = 1; }
  if (type === 'psu') { const d = any(devs.filter((q) => q.k !== 'gpu' && drives(q.k).length)); if (!d) return toast('Mount a server first.', 1); k.dev = d.id; k.p = any(['p1', 'p2']); d.st[k.p] = { bad: 1 }; d.bad = 1; }
  if (type === 'link') { const q = any(cables.filter((c) => c.t === 'fibre')); if (!q) return toast('Connect a switch uplink to the patch panel first.', 1); k.cable = q.id; q.bad = 1; }
  if (type === 'crah') FAULT.crah = 1; if (type === 'outage') FAULT.outage = { t: 0 };
  tickets.unshift(k); beep(); toast(FT[type].t(k), 1); touched();
}
function show(k) { if (k.type === 'crah') { setView('site'); sel = null; frameRect(38, -13, 16, 9); } else if (k.type === 'outage') { sel = null; setView('site'); } else { const r = faultRect(k); setView(k.type === 'drive' ? 'front' : 'rear'); const z = k.type === 'drive' ? 220 : 150; frameRect(r[0] + r[2] / 2 - z / 2, r[1] + r[3] / 2 - z * .35, z, z * .7); } render(); }
function faultRect(k) {
  if (k.type === 'drive') { const d = dev(k.dev), r = drives(d.k)[k.bay]; return [EX + r.x, devY(d) + r.y, r.w, r.h]; }
  if (k.type === 'psu') { const d = dev(k.dev), r = psuBox(d.k, +k.p[1]); return [RX + EX + r.x, devY(d) + r.y, r.w, r.h]; }
  if (k.type === 'link') { const q = cables.find((c) => c.id === k.cable), p = portOf(portOf(q.a).t === 'qsfp' ? q.a : q.b); return [p.x, p.y, p.w, p.h]; } return null;
}
function close(k, msg) { tickets = tickets.filter((q) => q !== k); closed++; fixTime += k.t; if (k.dev && !tickets.some((q) => q.dev === k.dev)) dev(k.dev).bad = 0; toast(msg); clunk(); touched(); }
function act(id) {
  const k = tickets.find((q) => q.id === id); if (!k || k.busy) return; const done = () => { k.busy = 0; k.stage++; touched(); };
  if (k.type === 'drive' || k.type === 'psu') {
    const d = dev(k.dev), key = k.type === 'drive' ? 'd' + k.bay : k.p, s = d.st[key]; k.busy = 1; clunk(); if (k.stage === 0) anim(s, 'out', 0, 1, 520, done);
    else { s.bad = 0; anim(s, 'out', 1, 0, 480, () => { if (k.type === 'drive') { d.st[key] = { fix: 1 }; setTimeout(() => { if (d.st[key]) delete d.st[key].fix; dirty = true; }, 9000); close(k, 'Spare accepted. The array is rebuilding onto it.'); } else { delete d.st[key]; close(k, 'Both supplies are sharing the load again.'); } }); }
  } else if (k.type === 'link') { if (k.stage < 2) { toast(['Laser off, connector out. Never look into a live fibre.', 'One click of the cleaning pen, then inspect it under the scope.'][k.stage]); cables.find((c) => c.id === k.cable).out = 1; done(); } else { const q = cables.find((c) => c.id === k.cable); q.bad = 0; q.out = 0; close(k, 'Link is up and the error counter is flat.'); } }
  else if (k.type === 'crah') { if (!k.stage) { k.held = 1; toast('Air handler 1 is covering the hall.'); done(); } else { FAULT.crah = 0; close(k, 'Air handler 2 is moving air again.'); } }
  else if (FAULT.outage.t >= 26) { FAULT.outage = null; close(k, 'Back on the grid. The servers never noticed.'); } else toast('Wait until the grid is stable.', 1);
}

/* ---------- sound, only when asked ---------- */
let ac, hum; function sound() { if (hum) { ac.close(); ac = hum = null; return bars(); } try { ac = new AudioContext(); const b = ac.createBuffer(1, ac.sampleRate * 3, ac.sampleRate), d = b.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1; const s = ac.createBufferSource(); s.buffer = b; s.loop = true; const f = ac.createBiquadFilter(); f.type = 'bandpass'; f.frequency.value = 420; f.Q.value = .5; const g = ac.createGain(); g.gain.value = .06; s.connect(f).connect(g).connect(ac.destination); s.start(); for (const [hz, v] of [[100, .02], [233, .008], [466, .004]]) { const o = ac.createOscillator(), q = ac.createGain(); o.frequency.value = hz; q.gain.value = v; o.connect(q).connect(ac.destination); o.start(); } hum = s; } catch (e) { toast('This browser blocked audio.', 1); } bars(); }
function tone(hz, ms, v, type) { if (!ac) return; const o = ac.createOscillator(), g = ac.createGain(), t = ac.currentTime; o.type = type; o.frequency.value = hz; g.gain.setValueAtTime(v, t); g.gain.exponentialRampToValueAtTime(.0001, t + ms / 1000); o.connect(g).connect(ac.destination); o.start(); o.stop(t + ms / 1000); }
const clunk = () => { tone(110, 90, .3, 'square'); tone(1900, 25, .08, 'square'); }, beep = () => { tone(1040, 260, .08, 'square'); };

/* ---------- panel ---------- */
const STEPS = [
  ['Groundworks', 0, 4, 'Dig, pour, bury', 'The site is chosen for power, fibre and a low chance of flooding. Piles carry a floor built for racks that can weigh over a tonne each. Power and fibre ducts go in the ground now, encased in concrete, because digging them in later is slow and costly.', ['Soil and flood survey signed off', 'Spare ducts laid, since nobody ever has too many', 'Two fibre entrances on opposite sides']],
  ['Shell', 3, 7, 'Raise the shell', 'A concrete and steel frame with few windows and thick floors. Heavy electrical gear sits at ground level, data halls above it, heat rejection on the roof.', ['Roof rated for the chillers’ full wet weight', 'Doors and lifts wide enough for a loaded rack', 'Walls sealed so the halls hold air pressure']],
  ['Grid power', 1, 15, 'Connect the grid', 'High voltage arrives on two paths, A and B, that never share a transformer, a switchboard or a cable route. Order the transformers and switchgear early: they often take longer to arrive than the building takes to raise.', ['A and B kept physically separate', 'Protection relays tested by current injection', 'Transformer oil sampled for a baseline']],
  ['Backup power', 8, 7, 'Survive a blackout', 'Batteries cover the gap for minutes while diesel generators start. The spare units you picked in the sizing below appear here.', ['Generators at rated speed in about 10 seconds', 'Fuel for 24 to 48 hours, with a refill contract', 'Fire detection and gas venting in the battery room']],
  ['Cooling', 9, 7, 'Move the heat out', 'Nearly every watt a server draws becomes heat. Air handlers push cold air under the floor, chilled water carries the heat to the roof, and the chillers release it outdoors.', ['Pipes flushed and pressure-tested', 'Leak detection under the raised floor', 'One chiller can stop with the hall still in range']],
  ['Fibre', 10, 5, 'Bring in the network', 'Carriers’ fibres enter from two sides and meet in one locked room, then run in the yellow raceway to each hall. Yellow is the usual colour for single-mode fibre.', ['Every strand tested with a light meter and an OTDR', 'No shared manhole between the two routes', 'Bends kept wider than ten times the cable diameter']],
  ['Hall fit-out', 13, 5, 'Fit out the hall', 'Raised floor, busway, cable trays, then racks bolted and earthed in rows. Cold air rises in front of the racks and hot air is caught behind them, so the two never mix.', ['Every rack bonded to earth', 'Perforated tiles only in the cold aisle', 'Labels at both ends of every cable']],
  ['Commissioning', 17, 4, 'Try to break it', 'Before any server moves in, orange load banks turn full power into heat while the team fails things on purpose: a breaker, a chiller, then the grid itself. This is the integrated systems test.', ['Factory tests, then installation checks, then start-up', 'Each system tested alone', 'All systems tested together under full load']],
  ['Live', 21, 3, 'Open the doors', 'Racks fill in phases and the operations room is staffed around the clock. The building will run for decades and see several generations of servers.', ['Written procedure for every routine job', 'Spares on the shelf', 'First generator test in the calendar']],
];
const SCHED = [['Every shift', 'Walk the halls. Look for amber lights, listen for odd fans, feel for warm spots, check for leaks.'], ['Weekly', 'Review alarms and capacity. Check fuel level and generator heaters.'], ['Monthly', 'Run each generator under load. Check air filters and restock spares.'], ['Quarterly', 'Service the UPS. Test leak and smoke detection. Audit who has access.'], ['Yearly', 'Thermal-scan the switchgear, sample transformer oil, clean the coils, and rehearse a full blackout.'], ['3 to 5 years', 'Refresh servers. Replace lead-acid batteries. Wipe or shred retired drives.'], ['10 to 15 years', 'Replace lithium-ion batteries and UPS modules, one at a time, with the site live.']];
const meter = (id, l, v, k, hot) => `<div class="meter${hot ? ' hot' : ''}" id="${id}"><span>${l}<b>${v}</b></span><i><u style="width:${Math.min(100, k * 100).toFixed(1)}%"></u></i></div>`;
const partCard = () => { if (!sel || !sel.part) return ''; const p = PARTS[sel.part]; return `<div class="card"><h3>${p.n}</h3><p>${p.d}</p>${sel.part.startsWith('hall') ? '<button class="btn go" data-a="torack">Walk up to a rack</button>' : ''}</div>`; };
function buildPanel() {
  const s = STEPS[step - 1], o = (v, cur, l) => `<option value="${v}"${v == cur ? ' selected' : ''}>${l}</option>`;
  return `${partCard()}<h2>${s[3]}</h2><p>${s[4]}</p><ul>${s[5].map((x) => `<li>${x}</li>`).join('')}</ul>
<div class="row"><button class="btn" data-a="prev" ${step < 2 ? 'disabled' : ''}>Previous</button><button class="btn go" data-a="${step < 9 ? 'next' : 'torack'}">${step < 9 ? 'Build the next stage' : 'Fit a rack'}</button>${step === 9 ? '<button class="btn" data-a="restart">Start from bare ground</button>' : ''}</div>
<h3>Two years, start to finish</h3><div class="gantt">${STEPS.map((q, i) => `<button data-step="${i + 1}" class="${i < step ? 'done' : ''}" ${i + 1 === step ? 'aria-current="step"' : ''}>${q[0]}<i style="margin-left:${q[1] / 24 * 100}%;width:${q[2] / 24 * 100}%"></i></button>`).join('')}</div><p class="m">Typical for a few megawatts. A new grid connection alone can take years.</p>
<h3>Size it</h3><label for="mw">Server load <output id="mwo">${plan.mw} MW</output></label><input id="mw" type="range" min="0.5" max="6" step="0.5" value="${plan.mw}">
<label for="red">Spare equipment</label><select id="red">${o('n', plan.red, 'None (N)')}${o('n1', plan.red, 'One spare of each (N+1)')}${o('2n', plan.red, 'Two full systems (2N)')}</select>
<label for="kw">Power per rack</label><select id="kw">${o(8, plan.kw, '8 kW, ordinary servers')}${o(17, plan.kw, '17 kW, dense servers')}${o(40, plan.kw, '40 kW, GPU servers')}${o(120, plan.kw, '120 kW, liquid-cooled GPUs')}</select>
<label for="cool">Cooling</label><select id="cool">${o('std', plan.cool, 'Chillers all year')}${o('free', plan.cool, 'Chillers with free cooling')}${o('liquid', plan.cool, 'Liquid to the chip')}</select>
<div id="sizes">${sizes()}</div><p class="m">Rules of thumb for a first sketch, not a quote. ${plan.kw >= 40 && plan.cool !== 'liquid' ? '<b>Racks this dense need liquid cooling. Air alone struggles beyond about 40 kW.</b>' : ''}</p>`;
}
const sizes = () => `<dl>${[['Racks', PLAN.racks], ['Generators, 3 MW', PLAN.gens], ['UPS modules, 1.5 MW', PLAN.ups], ['Chillers, 2 MW', PLAN.chillers], ['Drawn from the grid', PLAN.fac.toFixed(1) + ' MW'], ['PUE', PLAN.pue.toFixed(2)], ['Energy a year', PLAN.gwh.toFixed(0) + ' GWh'], ['Build cost, about', '$' + PLAN.cost.toFixed(0) + 'M']].map(([a, b]) => `<div><dt>${a}</dt><dd>${b}</dd></div>`).join('')}</dl>`;
function rackMeters() { const f = F; return meter('m1', 'Total draw', `${f.kw.toFixed(1)} of ${MAXKW} kW`, f.kw / MAXKW, f.kw > MAXKW) + meter('m2', 'Inlet air', f.inlet.toFixed(1) + ' °C', (f.inlet - 15) / 20, f.inlet > 27) + meter('m3', 'Space', `${f.used} of 42U`, f.used / 42); }
function checks() {
  const f = F, up = devs.filter((d) => d.k === 'leaf' && !cables.some((c) => c.t === 'fibre' && (c.a.startsWith(d.id + ':') || c.b.startsWith(d.id + ':')))), nm = (l) => l.slice(0, 3).map((d) => d.name).join(', ') + (l.length > 3 ? ` and ${l.length - 3} more` : ''), srv = devs.filter((d) => drives(d.k).length), one = srv.filter((d) => !cableAt(d.id + ':n1') || !cableAt(d.id + ':n2')), nb = srv.filter((d) => !cableAt(d.id + ':bmc'));
  return [[f.kw <= MAXKW, 'One feed can carry the whole rack', `Too much power: if one feed fails, the other trips. Remove ${(f.kw - MAXKW).toFixed(1)} kW.`], [!f.dark.length, 'Everything has power', 'No power: ' + nm(f.dark)], [!f.single.length, 'Everything is on both feeds', 'On one feed only: ' + nm(f.single)], [!one.length, 'Every server has two network links', 'Missing a network link: ' + nm(one)], [!nb.length, 'Every server can be managed remotely', 'BMC not connected: ' + nm(nb)], [!up.length, 'Switches have an uplink', 'No uplink: ' + nm(up)], [!f.open, 'No open gaps', `${f.open} open U. Fit blanking panels.`]].map(([ok, a, b]) => `<li class="${ok ? 'ok' : ''}">${ok ? a : b}</li>`).join('');
}
function rackPanel() {
  let c = ''; if (wire) c = `<div class="card"><h3>Cable from ${refName(wire)}</h3><p>${TN[portOf(wire).t]}. Click a matching ${MATE[portOf(wire).t].map((t) => TN[t]).join(' or ')} port.</p><button class="btn" data-a="nowire">Put the cable back</button></div>`;
  else if (placing) c = `<div class="card"><h3>Mounting: ${KIND[placing].n}</h3><p>Click a yellow gap in the rack. It needs ${KIND[placing].h}U.</p><div class="row"><button class="btn go" data-a="mountauto">Use the first gap</button><button class="btn" data-a="noplace">Cancel</button></div></div>`;
  else if (sel && sel.port && cableAt(sel.port)) { const q = cableAt(sel.port); c = `<div class="card"><h3>${CABLE[q.t].name[0].toUpperCase() + CABLE[q.t].name.slice(1)}</h3><p>${refName(q.a)}<br>to ${refName(q.b)}</p><button class="btn" data-a="unplug">Unplug</button></div>`; }
  else if (sel && sel.dev && dev(sel.dev)) { const d = dev(sel.dev), K = KIND[d.k], p = ports(d.k).filter((x) => x.t !== 'osfp'); c = `<div class="card"><h3>${d.name}</h3><p>${K.d}</p><p class="m">U${d.u}${K.h > 1 ? ' to U' + (d.u + K.h - 1) : ''}. ${K.w ? (K.w / 1000).toFixed(K.w < 1000 ? 2 : 1) + ' kW. ' : ''}${p.length ? p.filter((x) => cableAt(d.id + ':' + x.id)).length + ' of ' + p.length + ' ports in use.' : ''}</p><div class="row">${K.w ? '<button class="btn go" data-a="autocable">Cable it</button>' : ''}<button class="btn" data-a="up" aria-label="Move up one unit">Up</button><button class="btn" data-a="down" aria-label="Move down one unit">Down</button><button class="btn" data-a="remove">Remove</button></div></div>`; }
  return `<h2>Fit the rack</h2><p>Click a port to start a cable, then click where it goes. Zoom in: everything is drawn to scale, down to the pins.</p>${c}<div id="live">${rackMeters()}</div>
<h3>Equipment</h3><div class="cat">${Object.entries(KIND).map(([k, v]) => `<button data-kind="${k}" aria-pressed="${placing === k}">${v.n}<small>${v.h}U${v.w ? ', ' + (v.w / 1000).toFixed(v.w < 1000 ? 2 : 1) + ' kW' : ''}</small></button>`).join('')}</div>
<div class="row"><button class="btn" data-a="undo" ${undo.length ? '' : 'disabled'}>Undo</button><button class="btn" data-a="cableall">Cable everything</button><button class="btn" data-a="empty">Empty rack</button><button class="btn" data-a="reset">Starter rack</button></div>
<h3>Ready for service?</h3><ul class="check" id="checks">${checks()}</ul>
<h3>What plugs into what</h3><div class="sched">${[['C13, C19', 'Power. Blue cords are feed A and red are feed B, so one glance shows if a server has both.'], ['RJ45', 'Copper, up to 100 m. Used here for remote management. Bend no tighter than four cable diameters.'], ['SFP28', '25 Gb/s for each server link. Pull the tab to release it, never the cable.'], ['QSFP28', '100 Gb/s switch uplinks, four lanes of 25.'], ['LC duplex', 'Two fibres, one to send and one to receive. Clean them every time before plugging in.']].map(([a, b]) => `<div><b>${a}</b>${b}</div>`).join('')}</div>`;
}
function runLive() { const f = F, o = FAULT.outage; return meter('r1', 'Running on', o ? (o.t < 10 ? 'Batteries, ' + Math.max(0, 300 - o.t | 0) + ' s left' : 'Generators') : 'The grid', o ? (o.t < 10 ? 1 - o.t / 300 : 1) : 1, o && o.t < 10) + meter('r2', 'Machines up', `${f.up} of ${f.all}`, f.all ? f.up / f.all : 0, f.up < f.all) + rackMeters().replace(/<div class="meter[^>]*id="m3".*$/s, ''); }
function runPanel() {
  return `${partCard()}<h2>Keep it running</h2><p>Parts fail every week in a big site. Good design means nobody outside notices while you fix them.</p><div id="live">${runLive()}</div>
<h3>${tickets.length ? 'Open tickets' : 'No open tickets'}</h3>${tickets.map((k) => `<div class="ticket"><h3>${FT[k.type].t(k)}</h3><p id="w${k.id}">${FT[k.type].w(k)}</p><div class="row"><button class="btn" data-show="${k.id}">Show me</button><button class="btn go" data-act="${k.id}" ${k.type === 'outage' && FAULT.outage.t < 26 ? 'disabled' : ''}>${FT[k.type].s[k.stage] || 'Working'}</button></div></div>`).join('') || '<p>All lights are green. Cause some trouble below, or wait for it.</p>'}
<h3>Cause trouble</h3><div class="cat">${[['drive', 'Fail a drive'], ['psu', 'Kill a power supply'], ['link', 'Dirty a fibre'], ['crah', 'Stop an air handler'], ['outage', 'Cut the grid']].map(([k, l]) => `<button data-fault="${k}">${l}</button>`).join('')}<button data-a="auto" aria-pressed="${auto}">Random faults ${auto ? 'on' : 'off'}</button></div>
<p class="m" style="margin-top:12px">${closed ? `${closed} ticket${closed > 1 ? 's' : ''} closed, ${Math.round(fixTime / closed)} seconds each on average.` : 'You can also fix things by clicking the part itself.'}</p>
<h3>The maintenance calendar</h3><div class="sched">${SCHED.map(([a, b]) => `<div><b>${a}</b>${b}</div>`).join('')}</div>`;
}
let lastTab; function render(top) {
  const act = document.activeElement, id = act && panel.contains(act) && (act.id || [...act.attributes].filter((a) => a.name.startsWith('data-')).map((a) => `[${a.name}="${a.value}"]`)[0]), y = panel.scrollTop;
  panel.innerHTML = tab === 'build' ? buildPanel() : tab === 'rack' ? rackPanel() : runPanel(); panel.scrollTop = top || lastTab !== tab ? 0 : y; lastTab = tab;
  if (id) { const e = id[0] === '[' ? panel.querySelector(id) : $(id); if (e) e.focus({ preventScroll: true }); }
  document.querySelectorAll('nav button').forEach((b) => b.dataset.tab === tab ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current')); $('badge').hidden = !tickets.length; $('badge').textContent = tickets.length; bars();
}
let barKey; function bars() {
  const b = (a, l, p) => `<button data-v="${a}"${p == null ? '' : ` aria-pressed="${!!p}"`}>${l}</button>`; let h = '', g = '';
  if (tab !== 'build') h += b('site', 'Building', scene === 'site') + b('both', 'Both sides', view === 'both' && scene === 'rack') + b('front', 'Front', view === 'front' && scene === 'rack') + b('rear', 'Rear', view === 'rear' && scene === 'rack') + b('ports', 'Ports', view === 'ports' && scene === 'rack');
  if (scene === 'site') h += b('f-power', 'Power', flow.power) + b('f-cool', 'Cooling', flow.cool) + b('f-net', 'Network', flow.net); else h += b('lights', 'Lights', lights) + b('cables', 'Cables', showCables);
  h += b('sound', 'Sound', hum); g = `<button data-v="out" aria-label="Zoom out">−</button><button data-v="in" aria-label="Zoom in">+</button>`; if (barKey === h) return; barKey = h; $('views').innerHTML = h; $('tools').innerHTML = g;
}
function setTab(t) { tab = t; sel = wire = placing = null; F = feeds(); prog = t === 'build' ? step : 9; dirty = true; if (t === 'build') { setView('site'); frameRect(...STEPVIEW[step]); } else if (t === 'rack' || scene === 'site') setView(W < 640 ? 'rear' : 'both'); render(1); save(); }
function goStep(s) { step = Math.max(1, Math.min(9, s)); if (prog < step - 1) prog = step - 1; if (prog > step) prog = step; if (calm) prog = step; sel = null; frameRect(...STEPVIEW[step]); dirty = true; render(1); save(); }

/* ---------- events ---------- */
document.querySelector('nav').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) setTab(b.dataset.tab); });
$('stage').addEventListener('click', (e) => { const b = e.target.closest('[data-v]'); if (!b) return; const v = b.dataset.v; if (VIEW[v]) setView(v); else if (v === 'in' || v === 'out') zoom(v === 'in' ? 1.6 : 1 / 1.6, W / 2, H / 2, 1); else if (v === 'lights') lights = !lights; else if (v === 'cables') { showCables = !showCables; dirty = true; } else if (v === 'sound') sound(); else if (v.startsWith('f-')) flow[v.slice(2)] = !flow[v.slice(2)]; const k = b.dataset.v; bars(); const nb = $('stage').querySelector(`[data-v="${k}"]`); if (nb) nb.focus(); });
panel.addEventListener('click', (e) => {
  const b = e.target.closest('button'); if (!b) return; const D = b.dataset, a = D.a;
  if (D.step) return goStep(+D.step); if (D.kind) { placing = placing === D.kind ? null : D.kind; wire = null; sel = null; if (scene === 'site') setView('front'); return render(1); }
  if (D.fault) return raise(D.fault); if (D.show) return show(tickets.find((k) => k.id === +D.show)); if (D.act) return act(+D.act);
  if (a === 'restart') { prog = 0; goStep(1); } if (a === 'prev') goStep(step - 1); if (a === 'next') goStep(step + 1); if (a === 'torack') setTab('rack'); if (a === 'nowire') { wire = null; render(); } if (a === 'noplace') { placing = null; render(); }
  if (a === 'mountauto') { const h = KIND[placing].h; let u = 42; while (u > 0 && !free(u - h + 1, h)) u--; if (u <= 0) toast(`No gap of ${h}U left. Remove something first.`, 1); else mount(placing, u - h + 1); }
  if (a === 'unplug') { change(); const q = cableAt(sel.port); tickets = tickets.filter((k) => k.cable !== q.id); cables = cables.filter((c) => c !== q); sel = null; touched(); }
  if (a === 'remove') remove(sel.dev); if (a === 'autocable') { change(); const m = autoCable(dev(sel.dev)); toast(m ? `${m} cable${m > 1 ? 's' : ''} connected.` : 'Nothing left to connect. It may need a switch or free outlets.'); touched(); }
  if (a === 'up' || a === 'down') { const d = dev(sel.dev), s = a === 'up' ? 1 : -1, h = KIND[d.k].h; let u = d.u + s; while (u >= 1 && u + h - 1 <= 42 && !free(u, h, d)) u += s; if (u < 1 || u + h - 1 > 42) toast('No gap that way.', 1); else { change(); d.u = u; touched(); } }
  if (a === 'cableall') { change(); const m = devs.reduce((s, d) => s + autoCable(d), 0); toast(m ? m + ' cables connected.' : 'Everything is already connected.'); touched(); }
  if (a === 'empty' || a === 'reset') { change(); tickets = tickets.filter((k) => !k.dev && !k.cable); if (a === 'empty') { devs = []; cables = []; } else starter(); sel = wire = placing = null; touched(); toast(a === 'empty' ? 'Rack emptied. Undo brings it back.' : 'Starter rack mounted.'); }
  if (a === 'undo' && undo.length) { tickets = tickets.filter((k) => !k.dev && !k.cable); restore(undo.pop()); devs.forEach((d) => { d.st = {}; d.bad = 0; }); cables.forEach((c) => { c.bad = 0; }); sel = wire = null; touched(); }
  if (a === 'auto') { auto = !auto; render(); }
});
panel.addEventListener('input', (e) => { const t = e.target; if (t.id === 'mw') { plan = { ...plan, mw: +t.value }; $('mwo').textContent = t.value + ' MW'; } else if (['red', 'cool', 'kw'].includes(t.id)) plan = { ...plan, [t.id]: t.id === 'kw' ? +t.value : t.value }; else return; calcPlan(); dirty = true; save(); $('sizes').innerHTML = sizes(); if (t.id !== 'mw') render(); });
function zoom(k, mx, my, smooth) { const c = smooth && goal ? goal : cam, lo = scene === 'site' ? Math.min(6, W / 90) : Math.min(.12, W / 5000), hi = scene === 'site' ? 260 : 26, s = Math.max(lo, Math.min(hi, c.s * k)), x = c.x + mx / c.s, y = c.y + my / c.s, g = { x: x - mx / s, y: y - my / s, s }; if (smooth && !calm) goal = g; else { cam = g; goal = null; } view = ''; bars(); }
const P = new Map(); let moved = 0, pinch = 0;
const at = (e) => { const r = cv.getBoundingClientRect(); return { x: e.clientX - r.left, y: e.clientY - r.top }; };
cv.addEventListener('pointerdown', (e) => { cv.setPointerCapture(e.pointerId); P.set(e.pointerId, at(e)); moved = P.size > 1 ? 99 : 0; pinch = 0; mouse = at(e); });
cv.addEventListener('pointermove', (e) => {
  const p = at(e); mouse = p; const o = P.get(e.pointerId);
  if (o) { if (P.size === 1) { moved += Math.abs(p.x - o.x) + Math.abs(p.y - o.y); if (moved > 6) { goal = null; cam = { ...cam, x: cam.x - (p.x - o.x) / cam.s, y: cam.y - (p.y - o.y) / cam.s }; cv.classList.add('drag'); $('tip').hidden = true; } else return; } P.set(e.pointerId, p); if (P.size === 2) { const [a, b] = [...P.values()], d = Math.hypot(a.x - b.x, a.y - b.y); if (pinch) zoom(d / pinch, (a.x + b.x) / 2, (a.y + b.y) / 2); pinch = d; } return; }
  hover = pick(p.x, p.y); cv.classList.toggle('hit', !!hover); const s = hover && tipText(hover), T = $('tip'); T.hidden = !s; if (s) { T.innerHTML = s; T.style.left = Math.min(p.x + 16, W - T.offsetWidth - 8) + 'px'; T.style.top = (p.y + 24 + T.offsetHeight > H ? p.y - T.offsetHeight - 12 : p.y + 20) + 'px'; }
});
const up = (e) => { if (!P.has(e.pointerId)) return; P.delete(e.pointerId); cv.classList.remove('drag'); pinch = 0; if (e.type === 'pointerup' && moved <= 6) { const p = at(e); hover = pick(p.x, p.y); tap(hover); if (e.pointerType !== 'mouse') hover = null; } };
cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up); cv.addEventListener('pointerleave', () => { hover = null; $('tip').hidden = true; });
cv.addEventListener('wheel', (e) => { e.preventDefault(); const p = at(e); goal = null; zoom(Math.exp(-Math.max(-120, Math.min(120, e.deltaY * (e.deltaMode ? 16 : 1))) * .0022 * (e.ctrlKey ? 3 : 1)), p.x, p.y); }, { passive: false });
cv.addEventListener('keydown', (e) => { const d = 70 / cam.s, m = { ArrowLeft: [-d, 0], ArrowRight: [d, 0], ArrowUp: [0, -d], ArrowDown: [0, d] }[e.key]; if (m) { e.preventDefault(); goal = null; cam = { ...cam, x: cam.x + m[0], y: cam.y + m[1] }; } if (e.key === '+' || e.key === '=') zoom(1.4, W / 2, H / 2, 1); if (e.key === '-') zoom(1 / 1.4, W / 2, H / 2, 1); });
addEventListener('keydown', (e) => { if (e.key === 'Escape' && (wire || placing || sel)) { wire = placing = sel = null; render(); } if ((e.ctrlKey || e.metaKey) && e.key === 'z' && tab === 'rack' && undo.length) { e.preventDefault(); const b = panel.querySelector('[data-a=undo]'); if (b) b.click(); } });

/* ---------- loop ---------- */
let last = 0, slow = 0, sigO = '';
function tick(ms) {
  const dt = Math.min(.1, (ms - last) / 1000 || 0), t = ms / 1000; last = ms;
  if (goal) { const k = 1 - Math.exp(-dt * 6), f = Math.exp(Math.log(goal.s / cam.s) * k), cx = W / 2, cy = H / 2, gx = goal.x + cx / goal.s, gy = goal.y + cy / goal.s, x = cam.x + cx / cam.s, y = cam.y + cy / cam.s, s = cam.s * f; cam = { x: x + (gx - x) * k - cx / s, y: y + (gy - y) * k - cy / s, s }; if (Math.abs(Math.log(goal.s / cam.s)) < .002 && Math.hypot(gx - x, gy - y) * cam.s < .5) { cam = goal; goal = null; } }
  if (tab === 'build' && prog !== step) { prog = Math.min(step, prog + dt * .8); dirty = true; }
  for (let i = anims.length; i--;) { const a = anims[i]; a.t += dt * 1000; const k = Math.min(1, a.t / a.ms), e = 1 - (1 - k) * (1 - k); a.o[a.k] = a.a + (a.b - a.a) * e; dirty = true; if (k === 1) { anims.splice(i, 1); if (a.done) a.done(); } }
  const crah = tickets.find((k) => k.type === 'crah'), target = crah ? (crah.held ? 1.5 : 9) : 0; heat += Math.max(-dt * .8, Math.min(dt * .25, target - heat)); if (FAULT.outage) FAULT.outage.t += dt; for (const k of tickets) k.t += dt;
  if (tab === 'run' && auto && !document.hidden) { nextFault -= dt; if (nextFault < 0) { nextFault = 35 + Math.random() * 40; if (tickets.length < 2) raise(['drive', 'psu', 'link', 'crah', 'drive', 'psu', 'outage'][Math.random() * 7 | 0]); } }
  slow += dt; if (slow > .5) { slow = 0; load = .86 + .08 * Math.sin(t / 19) + .04 * Math.sin(t / 5); F = feeds(); const l = $('live'); if (l && tab === 'run') l.innerHTML = runLive(); else if (l && heat > .05) l.innerHTML = rackMeters(); const o = tickets.find((k) => k.type === 'outage'), sg = o ? [3, 10, 26].filter((v) => FAULT.outage.t >= v).length : ''; if (sg !== sigO) { sigO = sg; if (tab === 'run') render(); } }
  draw(t); requestAnimationFrame(tick);
}
const fit = () => { const r = $('stage').getBoundingClientRect(), first = W === 10, ow = W, oh = H; W = r.width; H = r.height; dpr = Math.min(2, devicePixelRatio || 1); cv.width = Math.round(W * dpr); cv.height = Math.round(H * dpr); dirty = true; if (!first && (ow !== W || oh !== H) && VIEW[view]) { if (tab === 'build') frameRect(...STEPVIEW[step], undefined, true); else VIEW[view](); } };
const ro = new ResizeObserver(fit);

/* ---------- start ---------- */
try { const o = JSON.parse(localStorage.getItem(KEY) || 'null'); if (o) { restore(o.rack); plan = { ...plan0, ...o.plan }; step = prog = o.step || 9; tab = o.tab || 'build'; } else { starter(); } } catch (e) { starter(); }
calcPlan(); fit(); F = feeds(); makeSprite(); setTab(tab); if (goal) { cam = goal; goal = null; } ro.observe($('stage')); requestAnimationFrame(tick); if (document.fonts) document.fonts.ready.then(() => { dirty = true; makeSprite(); });
document.fonts && document.fonts.load('600 16px "Barlow Semi Condensed"').then(() => { dirty = true; }, () => {});
window.__dc = { get s() { return { cam, W, H, cost, devs, cables, tickets, F, prog }; }, setView, raise, tap, frameRect, set lights(v) { lights = v; } };
}

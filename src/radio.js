/* Radio. WIFI is Wi-Fi: who hears which access point, and how fast. Ether is everything else that transmits:
   beacons, walkie-talkies, microwave ovens, jammers. It carries real bytes as real symbols with real noise.
   Received power = transmit power + antenna gain - path loss - walls.
   Path loss is the free-space loss at one metre plus 10 n log10(distance), with n = 2.2 indoors.
   Wall losses are typical survey figures, not measurements of a real building. */
const WIFI = (() => {
  const WALL = { glass: { n: 'glass', 2: 2, 5: 3 }, dry: { n: 'plasterboard', 2: 3, 5: 4 }, brick: { n: 'brick', 2: 7, 5: 12 }, conc: { n: 'concrete', 2: 13, 5: 23 }, rack: { n: 'a rack', 2: 9, 5: 13 } };
  const BAND = { 2: { n: '2.4 GHz', mhz: 2437, ch: [1, 6, 11], width: 20, floor: -95 }, 5: { n: '5 GHz', mhz: 5500, ch: [36, 52, 100, 149], width: 80, floor: -89 } };
  const JOIN = -80, GAIN = 3;
  // signal-to-noise needed for each 802.11ax rate, and the rate in Mb/s for two streams in 20 MHz; 80 MHz carries 4.19 times as much
  const RATE = [[4, 17.2], [7, 34.4], [10, 51.6], [13, 68.8], [17, 103.2], [21, 137.6], [23, 154.9], [25, 172.1], [30, 206.5], [32, 229.4], [35, 258.1], [38, 286.8]];
  const cross = (ax, ay, bx, by, cx, cy, dx, dy) => { const r1 = bx - ax, r2 = by - ay, s1 = dx - cx, s2 = dy - cy, d = r1 * s2 - r2 * s1; if (Math.abs(d) < 1e-12) return false; const t = ((cx - ax) * s2 - (cy - ay) * s1) / d, u = ((cx - ax) * r2 - (cy - ay) * r1) / d; return t > 0 && t < 1 && u >= 0 && u <= 1; };
  const through = (a, x, y, walls) => walls.filter((w) => cross(a.x, a.y, x, y, w[0], w[1], w[2], w[3]));
  const path = (band, d) => 20 * Math.log10(BAND[band].mhz) - 27.55 + 22 * Math.log10(Math.max(.5, d));
  function rssi(ap, x, y, walls) { let p = ap.pw + GAIN - path(ap.band, Math.hypot(x - ap.x, y - ap.y)); for (const w of walls) if (cross(ap.x, ap.y, x, y, w[0], w[1], w[2], w[3])) p -= WALL[w[4]][ap.band]; return p; }
  /* aps must already be the powered ones. ether, if given, adds everything else that is transmitting. */
  /* the exact slice of spectrum a Wi-Fi channel uses */
  const slice = (a) => ({ mhz: a.band === 2 ? 2407 + 5 * a.ch : 5000 + 5 * a.ch + (a.band === 5 ? 30 : 0), width: BAND[a.band].width });
  /* which access point a device joins */
  function join(c, aps, walls, ether) {
    const heard = aps.filter((a) => a.band === 2 || !c.only2).map((a) => ({ a, p: rssi(a, c.x, c.y, walls) })).sort((p, q) => (q.p + (q.a.band === 5 && q.p > -70 ? 8 : 0)) - (p.p + (p.a.band === 5 && p.p > -70 ? 8 : 0)));
    const b = heard[0]; if (!b || b.p < JOIN) return null; const noise = 10 ** (BAND[b.a.band].floor / 10) + (ether ? ether.power(c.x, c.y, slice(b.a)) : 0), snr = b.p - 10 * Math.log10(noise); if (snr < 2) return null;
    const share = heard.filter((h) => h !== b && h.a.band === b.a.band && h.a.ch === b.a.ch && h.p > -82).length; let rate = 0; for (const [s, r] of RATE) if (snr >= s) rate = r;
    rate = (rate || 8.6) * (b.a.band === 5 ? 4.19 : 1) / (1 + share); return { ap: b.a.id, rssi: b.p, snr, rate, share };
  }
  const word = (p) => p > -55 ? 'excellent' : p > -67 ? 'good' : p > -75 ? 'fair' : p > JOIN ? 'weak' : 'none';
  return { WALL, BAND, JOIN, rssi, join, through, path, word, slice };
})();

/* ---------- anything that transmits ----------
   An emitter is { id, x, y, mhz, width, pw } with pw in dBm, plus on: false to silence it.
   The sandbox can add, move and remove them; Wi-Fi feels the interference through WIFI.join. */
const MOD = { bpsk: { n: 'BPSK', bits: 1 }, qpsk: { n: 'QPSK', bits: 2 }, qam16: { n: '16-QAM', bits: 4 } };
class Ether {
  constructor({ walls = [], rnd = Math.random } = {}) { this.walls = walls; this.rnd = rnd; this.list = new Map(); }
  add(e) { const q = { mhz: 446, width: .0125, pw: 20, on: true, ...e }; this.list.set(q.id, q); return q; }
  remove(id) { this.list.delete(id); }
  /* what a wall costs at any frequency, from its 2.4 and 5 GHz figures */
  static wall(kind, mhz) { const w = WIFI.WALL[kind], k = Math.log(w[5] / w[2]) / Math.log(5500 / 2437); return w[2] * (mhz / 2437) ** Math.min(k, 1.2); }
  /* dBm arriving at x, y */
  level(e, x, y) { const d = Math.max(.5, Math.hypot(x - e.x, y - e.y)); let p = e.pw - (20 * Math.log10(e.mhz) - 27.55 + 22 * Math.log10(d)); for (const w of WIFI.through(e, x, y, this.walls)) p -= Ether.wall(w[4], e.mhz); return p; }
  /* total milliwatts falling inside a slice of spectrum, leaving out one emitter */
  power(x, y, { mhz, width }, skip) {
    let mw = 0; for (const e of this.list.values()) { if (!e.on || e.id === skip) continue; const lap = Math.min(mhz + width / 2, e.mhz + e.width / 2) - Math.max(mhz - width / 2, e.mhz - e.width / 2); if (lap > 0) mw += 10 ** (this.level(e, x, y) / 10) * Math.min(1, lap / e.width); } return mw;
  }
  /* how well x, y hears an emitter: thermal noise in its bandwidth, a 6 dB receiver, and everyone else on the frequency */
  hear(id, x, y) { const e = this.list.get(id); if (!e || !e.on) return null; const floor = 10 ** ((-174 + 10 * Math.log10(e.width * 1e6) + 6) / 10), other = this.power(x, y, e, id), rssi = this.level(e, x, y); return { rssi, snr: rssi - 10 * Math.log10(floor + other), jammed: other > floor }; }
  /* the strongest signals at a spot, for a spectrum display */
  scan(x, y) { return [...this.list.values()].filter((e) => e.on).map((e) => ({ id: e.id, mhz: e.mhz, width: e.width, rssi: this.level(e, x, y) })).sort((a, b) => b.rssi - a.rssi); }
  gauss() { const u = 1 - this.rnd(), v = this.rnd(); return Math.sqrt(-2 * Math.log(u)) * Math.cos(6.283185 * v); }
  /* Send bytes from an emitter to x, y. Each group of bits becomes a point, noise moves the point, and the receiver
     reads the nearest one. Nothing is scripted: a weak or jammed signal garbles the message by itself. */
  send(id, x, y, bytes, { mod = 'qpsk', show = 256 } = {}) {
    const h = this.hear(id, x, y), n = bytes.length, out = new Uint8Array(n), dots = []; if (!h) return null; const sd = Math.sqrt(10 ** (-h.snr / 10) / 2), b = MOD[mod].bits; let flips = 0;
    const L4 = [-3, -1, 3, 1], q10 = Math.sqrt(10), near = (v) => (v < -2 ? 0 : v < 0 ? 1 : v < 2 ? 3 : 2);
    for (let i = 0; i < n; i++) for (let s = 8 - b; s >= 0; s -= b) {
      const g = (bytes[i] >> s) & ((1 << b) - 1); let I, Q = 0, r; if (b === 1) I = g ? 1 : -1; else if (b === 2) { I = (g & 2 ? 1 : -1) * Math.SQRT1_2; Q = (g & 1 ? 1 : -1) * Math.SQRT1_2; } else { I = L4[g >> 2] / q10; Q = L4[g & 3] / q10; }
      I += this.gauss() * sd; Q += this.gauss() * sd; if (b === 1) r = I > 0 ? 1 : 0; else if (b === 2) r = (I > 0 ? 2 : 0) | (Q > 0 ? 1 : 0); else r = (near(I * q10) << 2) | near(Q * q10);
      out[i] |= r << s; for (let d = r ^ g; d; d >>= 1) flips += d & 1; if (dots.length < show) dots.push([I, Q, r === g]);
    }
    return { ...h, bytes: out, flips, ok: flips === 0, ber: n ? flips / (n * 8) : 0, dots };
  }
}
if (typeof module !== 'undefined') module.exports = { WIFI, Ether, MOD };

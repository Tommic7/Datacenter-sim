/* Dust on an air handler's filter. The simulation says how much there is; this only knows where it lies.
   clog = depth x the mean of the map, so what is drawn always adds up to the simulation's number. No page access. */
(function (root) {
  'use strict';
  const COLS = 26, ROWS = 20;
  class Dust {
    constructor() { this.map = new Float32Array(COLS * ROWS).fill(1); this.version = 0; }
    get left() { let n = 0; for (const v of this.map) n += v; return n / this.map.length; }
    /* rub from a to b, in 0..1 across the filter, with a hand of radius r (a share of its width) */
    wipe(ax, ay, bx, by, r, aspect = 1) {
      const dx = bx - ax, dy = (by - ay) * aspect, l = dx * dx + dy * dy || 1e-9; let took = 0;
      for (let j = 0; j < ROWS; j++) for (let i = 0; i < COLS; i++) {
        const x = (i + 0.5) / COLS - ax, y = ((j + 0.5) / ROWS - ay) * aspect, t = Math.max(0, Math.min(1, (x * dx + y * dy) / l)), d = Math.hypot(x - dx * t, y - dy * t) / r;
        if (d >= 1) continue; const k = j * COLS + i, v = this.map[k] * (d < 0.6 ? 0 : (d - 0.6) / 0.4); took += this.map[k] - v; this.map[k] = v;
      }
      if (took) this.version++; return took / this.map.length;
    }
    settle() { this.map.fill(1); this.version++; }
  }
  Object.assign(Dust, { COLS, ROWS }); root.Dust = Dust;
  if (typeof module !== 'undefined') module.exports = Dust;
  if (!root.DC || typeof document === 'undefined') return;

  const maps = {}, pics = {}, noise = root.DC.noise, W = 208, H = 160; // the grain is finer than the map
  const of = (id) => maps[id] || (maps[id] = new Dust());
  function picture(id) {
    const m = of(id); let p = pics[id]; if (p && p.version === m.version) return p.el; if (!p) { p = pics[id] = { el: document.createElement('canvas') }; p.el.width = W; p.el.height = H; } p.version = m.version;
    const g = p.el.getContext('2d'), im = g.createImageData(W, H), at = (i, j) => m.map[Math.max(0, Math.min(ROWS - 1, j)) * COLS + Math.max(0, Math.min(COLS - 1, i))];
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const u = (x + 0.5) / W * COLS - 0.5, v = (y + 0.5) / H * ROWS - 0.5, i = Math.floor(u), j = Math.floor(v), a = u - i, b = v - j, o = (y * W + x) * 4;
      const lies = (at(i, j) * (1 - a) + at(i + 1, j) * a) * (1 - b) + (at(i, j + 1) * (1 - a) + at(i + 1, j + 1) * a) * b, n = noise(x / W, y / H, 5, 4, 5) * 0.35 + noise(x / W, y / H, 60, 6, 6) * 0.25 + noise(x / W, y / H, 104, 80, 7) * 0.4, l = 1 + n * 0.12;
      im.data[o] = 172 * l; im.data[o + 1] = 163 * l; im.data[o + 2] = 146 * l; im.data[o + 3] = 255 * Math.max(0, Math.min(1, lies * (0.93 + n * 0.16)));
    }
    g.putImageData(im, 0, 0); return p.el;
  }
  root.DC.dust = { of, draw(c, id, clog, x, y, w, h) { const left = of(id).left; if (clog < 0.02 || left < 0.01) return; c.save(); c.globalAlpha *= Math.min(0.94, (clog / left) * 0.95 + 0.05); c.beginPath(); c.roundRect(x, y, w, h, w * 0.058); c.clip(); c.drawImage(picture(id), x, y, w, h); c.restore(); } };
})(typeof window !== 'undefined' ? window : globalThis);

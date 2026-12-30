/* AIR: the air in the room seen from above, on a small grid. Vents push it out, racks draw it in at the front and blow it out
   hot at the back, air handlers take it away. Only for looking at: PLANT decides how warm each machine gets. No drawing here.
   const a = AIR.create(); a.set({ w, h, cold, vents: [{x,y}], inlets: [{x,y,q}], exhausts: [{x,y,q,t}], returns: [{x,y,q}] }); a.step(dt) */
const AIR = (() => {
  const CELL = .15;
  function create() {
    let nx = 0, ny = 0, W = null, vx, vy, next, src = []; const cl = (v, a, b) => Math.max(a, Math.min(b, v));
    const a = { t: new Float32Array(0), nx: 0, ny: 0, cell: CELL, set, step, at, flow, mean, contour };
    function set(world) {
      W = world; const X = Math.round(W.w / CELL), Y = Math.round(W.h / CELL); if (X !== nx || Y !== ny) { nx = a.nx = X; ny = a.ny = Y; a.t = new Float32Array(X * Y).fill(W.cold + 2); next = new Float32Array(X * Y); vx = new Float32Array(X * Y); vy = new Float32Array(X * Y); }
      // each opening pushes or pulls evenly in all directions; the walls turn the flow back
      const all = [...W.vents.map((v) => [v.x, v.y, .8]), ...W.exhausts.map((e) => [e.x, e.y, e.q]), ...W.inlets.map((e) => [e.x, e.y, -e.q]), ...W.returns.map((e) => [e.x, e.y, -e.q * 1.6])];
      for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
        const x = (i + .5) * CELL, y = (j + .5) * CELL; let u = 0, v = 0; for (const [sx, sy, q] of all) { const dx = x - sx, dy = y - sy, d = dx * dx + dy * dy + .12; u += q * dx / d; v += q * dy / d; }
        const k = i + j * nx, wall = (p, n) => Math.min(1, (p + .5) / 2.5, (n - p - .5) / 2.5); vx[k] = cl(u * .16, -.7, .7) * wall(i, nx); vy[k] = cl(v * .16, -.7, .7) * wall(j, ny);
      }
      src = []; const spot = (x, y, r, t, rate) => { for (let j = Math.max(0, Math.floor((y - r) / CELL)); j < Math.min(ny, (y + r) / CELL); j++) for (let i = Math.max(0, Math.floor((x - r) / CELL)); i < Math.min(nx, (x + r) / CELL); i++) src.push([i + j * nx, t, rate]); };
      for (const v of W.vents) spot(v.x, v.y, .3, W.cold - 1, 6); for (const e of W.exhausts) if (e.q > .02) spot(e.x, e.y, .28, e.t, 1.2 + 4 * Math.min(1, e.q));
    }
    const sample = (f, gx, gy) => { const x = cl(gx, 0, nx - 1.001), y = cl(gy, 0, ny - 1.001), i = Math.floor(x), j = Math.floor(y), u = x - i, v = y - j, k = i + j * nx; return (f[k] * (1 - u) + f[k + 1] * u) * (1 - v) + (f[k + nx] * (1 - u) + f[k + nx + 1] * u) * v; };
    function step(dt) {
      if (!W) return; dt = Math.min(dt, .1); const t = a.t, amb = W.cold + 2.5, loss = 1 - Math.exp(-dt * (W.returns.length ? .09 : .16)), mixd = Math.min(.2, dt * 1.6);
      for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) { // look back along the wind to see what arrives here
        const k = i + j * nx, c = sample(t, i - vx[k] * dt / CELL, j - vy[k] * dt / CELL), l = t[i ? k - 1 : k], r = t[i < nx - 1 ? k + 1 : k], u = t[j ? k - nx : k], d = t[j < ny - 1 ? k + nx : k]; const m = c + mixd * ((l + r + u + d) / 4 - c); next[k] = m + (amb - m) * loss;
      }
      for (const [k, to, rate] of src) next[k] += (to - next[k]) * (1 - Math.exp(-dt * rate)); a.t = next; next = t;
    }
    function at(x, y) { return sample(a.t, x / CELL - .5, y / CELL - .5); }
    function flow(x, y) { return [sample(vx, x / CELL - .5, y / CELL - .5), sample(vy, x / CELL - .5, y / CELL - .5)]; }
    function mean() { let s = 0; for (const v of a.t) s += v; return s / a.t.length; }
    /* line pieces [x1, y1, x2, y2, ...] in metres where the temperature crosses a level */
    function contour(level) {
      const out = [], t = a.t, P = (i) => (i + .5) * CELL;
      for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) {
        const k = i + j * nx, p = t[k] - level, q = t[k + 1] - level, r = t[k + nx + 1] - level, s = t[k + nx] - level, n = (p > 0) + (q > 0) + (r > 0) + (s > 0); if (!n || n === 4) continue; const c = [];
        if ((p > 0) !== (q > 0)) c.push(P(i + p / (p - q)), P(j)); if ((q > 0) !== (r > 0)) c.push(P(i + 1), P(j + q / (q - r))); if ((s > 0) !== (r > 0)) c.push(P(i + s / (s - r)), P(j + 1)); if ((p > 0) !== (s > 0)) c.push(P(i), P(j + p / (p - s)));
        for (let z = 0; z + 3 < c.length; z += 4) out.push(c[z], c[z + 1], c[z + 2], c[z + 3]);
      }
      return out;
    }
    return a;
  }
  return { create };
})();
if (typeof module !== 'undefined') module.exports = AIR;

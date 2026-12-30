/* Light physics: springs for things that settle, ropes for cables, and boxes that fall and stack. Units are millimetres and seconds. */
(function (root) {
  'use strict';
  const DC = root.DC;
  const calm = () => DC.settings.calm;

  /* a damped spring; snap at once when the player prefers less motion */
  DC.Spring = class {
    constructor(x, stiffness = 170, damping = 22) { this.x = this.to = x; this.v = 0; this.k = stiffness; this.d = damping; }
    set(x) { this.x = this.to = x; this.v = 0; }
    step(dt) {
      if (calm()) { this.set(this.to); return false; }
      for (let i = 0; i < 4; i++) { const h = dt / 4; this.v += ((this.to - this.x) * this.k - this.v * this.d) * h; this.x += this.v * h; }
      const still = Math.abs(this.to - this.x) < 1e-3 && Math.abs(this.v) < 1e-2; if (still) this.set(this.to); return !still;
    }
  };

  /* a cable: points joined by links of fixed length, pulled down by gravity, held at one or both ends */
  DC.Rope = class {
    constructor(ax, ay, bx, by, slack = 1.16, extra = 70) {
      const len = Math.hypot(bx - ax, by - ay) * slack + extra; this.n = Math.max(8, Math.min(26, Math.round(len / 36))); this.link = len / this.n; this.sleep = 0;
      this.p = Array.from({ length: this.n + 1 }, (_, i) => { const t = i / this.n, sag = Math.sin(Math.PI * t) * len * 0.18, x = ax + (bx - ax) * t, y = ay + (by - ay) * t + sag; return { x, y, px: x, py: y }; });
      this.a = { x: ax, y: ay }; this.b = { x: bx, y: by }; for (let i = 0; i < 40; i++) this.step(1 / 60, true);
      this.sleep = 0;
    }
    /* a hand on point i; stretch() says how far it pulls beyond what the cable allows, towards each end */
    hold(i, x, y) { this.h = i == null ? null : { i, x, y }; this.sleep = 0; }
    index(x, y) { let best = 1, bd = 1e9; for (let i = 1; i < this.n; i++) { const d = Math.hypot(this.p[i].x - x, this.p[i].y - y); if (d < bd) { bd = d; best = i; } } return best; }
    ends(ax, ay, bx, by) {
      const moved = (e, x, y) => !e || Math.abs(e.x - x) + Math.abs(e.y - y) > 0.05;
      if (moved(this.a, ax, ay) || (bx == null ? this.b : moved(this.b, bx, by))) this.sleep = 0;
      this.a = ax == null ? null : { x: ax, y: ay }; this.b = bx == null ? null : { x: bx, y: by };
    }
    length() { return this.link * this.n; }
    relength(len) { this.link = len / this.n; this.sleep = 0; }
    step(dt, force) {
      if (this.sleep > 40 && !force) return false;
      const P = this.p, h = Math.min(dt, 1 / 40), g = 5200 * h * h; let moved = 0;
      for (const q of P) { const vx = (q.x - q.px) * 0.965, vy = (q.y - q.py) * 0.965; q.px = q.x; q.py = q.y; q.x += vx; q.y += vy + g; }
      for (let k = 0; k < 14; k++) {
        if (this.a) { P[0].x = this.a.x; P[0].y = this.a.y; } if (this.b) { P[this.n].x = this.b.x; P[this.n].y = this.b.y; } if (this.h) { P[this.h.i].x = this.h.x; P[this.h.i].y = this.h.y; }
        for (let i = 0; i < this.n; i++) { const p = P[i], q = P[i + 1], dx = q.x - p.x, dy = q.y - p.y, d = Math.hypot(dx, dy) || 1, f = (d - this.link) / d / 2; p.x += dx * f; p.y += dy * f; q.x -= dx * f; q.y -= dy * f; }
      }
      if (this.a) { P[0].x = this.a.x; P[0].y = this.a.y; } if (this.b) { P[this.n].x = this.b.x; P[this.n].y = this.b.y; }
      for (const q of P) moved = Math.max(moved, Math.abs(q.x - q.px) + Math.abs(q.y - q.py));
      this.sleep = moved < 0.12 ? this.sleep + 1 : 0; return true;
    }
    path(c) { const P = this.p; c.beginPath(); c.moveTo(P[0].x, P[0].y); for (let i = 1; i < this.n; i++) c.quadraticCurveTo(P[i].x, P[i].y, (P[i].x + P[i + 1].x) / 2, (P[i].y + P[i + 1].y) / 2); c.lineTo(P[this.n].x, P[this.n].y); }
    near(x, y) { let best = 1e9; for (let i = 0; i < this.n; i++) { const a = this.p[i], b = this.p[i + 1], dx = b.x - a.x, dy = b.y - a.y, t = Math.max(0, Math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / (dx * dx + dy * dy || 1))); best = Math.min(best, Math.hypot(x - a.x - dx * t, y - a.y - dy * t)); } return best; }
  };

  /* boxes that fall, bounce a little, slide with friction and rest on each other */
  DC.Pile = class {
    constructor(floor, left, right) { this.floor = floor; this.left = left; this.right = right; this.boxes = []; }
    get(id) { return this.boxes.find((b) => b.id === id); }
    add(id, x, y, w, h) { const b = { id, x, y, w, h, vx: 0, vy: 0, held: false }; this.boxes.push(b); return b; }
    remove(id) { this.boxes = this.boxes.filter((b) => b.id !== id); }
    step(dt) {
      let busy = false; const h = Math.min(dt, 1 / 30) / 2;
      for (let s = 0; s < 2; s++) {
        for (const b of this.boxes) if (!b.held) { b.vy += 6200 * h; b.vx *= 1 - 1.2 * h; b.x += b.vx * h; b.y += b.vy * h; b.rest = false; }
        for (let k = 0; k < 4; k++) {
          for (const b of this.boxes) {
            if (b.held) continue;
            if (b.y + b.h > this.floor) { b.y = this.floor - b.h; this.land(b, h); }
            if (b.x < this.left) { b.x = this.left; b.vx = Math.abs(b.vx) * 0.3; } if (b.x + b.w > this.right) { b.x = this.right - b.w; b.vx = -Math.abs(b.vx) * 0.3; }
          }
          for (let i = 0; i < this.boxes.length; i++) for (let j = i + 1; j < this.boxes.length; j++) {
            const a = this.boxes[i], b = this.boxes[j]; if (a.held || b.held) continue;
            const ox = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x), oy = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y); if (ox <= 0 || oy <= 0) continue;
            const up = a.y + a.h / 2 < b.y + b.h / 2 ? a : b, low = up === a ? b : a;
            if (ox < oy) { const d = a.x < b.x ? -1 : 1; a.x += d * ox / 2; b.x -= d * ox / 2; const v = (a.vx + b.vx) / 2; a.vx = b.vx = v; } else { up.y -= oy; this.land(up, h, low); }
          }
        }
        for (const b of this.boxes) if (!b.held && (Math.abs(b.vy) > 60 || Math.abs(b.vx) > 4)) busy = true;
      }
      return busy;
    }
    land(b, h) { if (b.vy > 420 && !b.rest) { DC.emit('thud', { id: b.id, speed: b.vy }); b.vy *= -0.18; } else if (b.vy > 0) b.vy = 0; b.vx *= Math.max(0, 1 - 9 * h); b.rest = true; }
  };
})(typeof window !== 'undefined' ? window : globalThis);

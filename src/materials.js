/* Materials: textures, shading and surface roughness, each with its own switch. Canvas 2D.
   Everything is a white or black overlay on the caller's own colour, so with all three
   switches off a part is exactly the flat colour it was given. */
(function (root) {
'use strict';

const TAU = Math.PI * 2;
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };

// ---------------------------------------------------------------- noise
// All noise repeats at u = 1 and v = 1, so baked tiles have no seams.

function hash(x, y, seed) {
  let h = Math.imul(x, 374761393) ^ Math.imul(y, 668265263) ^ Math.imul(seed + 1, 1274126177);
  h = Math.imul(h ^ (h >>> 13), 1103515245);
  h = Math.imul(h ^ (h >>> 16), 2246822519);
  return ((h ^ (h >>> 15)) >>> 0) / 4294967296;
}

/** Smooth noise in -1..1, with fx by fy cells per tile. */
function noise(u, v, fx, fy, seed = 0) {
  const x = u * fx, y = v * fy;
  const x0 = Math.floor(x), y0 = Math.floor(y);
  const tx = x - x0, ty = y - y0;
  const sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty);
  const wrap = (n, f) => ((n % f) + f) % f;
  const xa = wrap(x0, fx), xb = wrap(x0 + 1, fx), ya = wrap(y0, fy), yb = wrap(y0 + 1, fy);
  const a = hash(xa, ya, seed), b = hash(xb, ya, seed), c = hash(xa, yb, seed), d = hash(xb, yb, seed);
  return ((a + (b - a) * sx) * (1 - sy) + (c + (d - c) * sx) * sy) * 2 - 1;
}

/** Layered noise: each octave is twice as fine and half as strong. */
function fbm(u, v, fx, fy, octaves, seed = 0) {
  let sum = 0, amp = 1, total = 0;
  for (let i = 0; i < octaves; i++) {
    sum += amp * noise(u, v, fx << i, fy << i, seed + i * 17);
    total += amp;
    amp *= 0.5;
  }
  return sum / total;
}

/** Nearest scattered point: distance, gap to the second nearest, and a random id. */
function cells(u, v, f, seed = 0) {
  const x = u * f, y = v * f, cx = Math.floor(x), cy = Math.floor(y);
  let d1 = 9, d2 = 9, id = 0;
  for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
    const gx = cx + i, gy = cy + j;
    const wx = ((gx % f) + f) % f, wy = ((gy % f) + f) % f;
    const d = Math.hypot(gx + hash(wx, wy, seed) - x, gy + hash(wx, wy, seed + 1) - y);
    if (d < d1) { d2 = d1; d1 = d; id = hash(wx, wy, seed + 2); } else if (d < d2) d2 = d;
  }
  return { d: d1, gap: d2 - d1, id };
}

/** Staggered round holes: 1 inside a hole, 0 on the metal. */
function holes(u, v, nx, ny, r) {
  let best = 9;
  const y = v * ny, row = Math.floor(y);
  for (let j = -1; j <= 1; j++) {
    const ry = row + j, off = ((ry % 2) + 2) % 2 ? 0.5 : 0;
    const x = u * nx - off - 0.5;
    const dx = x - Math.round(x), dy = (y - ry - 0.5) * (nx / ny);
    best = Math.min(best, Math.hypot(dx, dy));
  }
  return 1 - smooth(r - 0.05, r + 0.05, best);
}

// ---------------------------------------------------------------- materials
// mm:     real width of one repeating tile
// rough:  0 is a mirror, 1 is fully matt
// metal:  true gives a strong highlight, false a faint one
// tex:    surface pattern; texAmount is its typical strength
// height: surface relief, lit from above; bump is its typical strength
// flat:   a floor or wall, which gets no highlight of its own unless it is raised
// raw:    tex is an exact amount (used for holes) and is not rebalanced

const MATERIALS = {
  hole: { mm: 100, rough: 0.9, metal: false, flat: true },
  steel: { mm: 160, rough: 0.32, metal: true, texAmount: 0.02, bump: 0.034,
    tex: (u, v) => fbm(u, v, 2, 48, 2, 3),
    height: (u, v) => noise(u, v, 3, 128, 1) + 0.6 * noise(u, v, 9, 256, 2) },
  powdercoat: { mm: 60, rough: 0.62, metal: false, texAmount: 0.007, bump: 0.02,
    tex: (u, v) => fbm(u, v, 5, 5, 3, 11),
    height: (u, v) => noise(u, v, 90, 90, 12) + 0.35 * noise(u, v, 40, 40, 13) },
  aluminium: { mm: 120, rough: 0.42, metal: true, texAmount: 0.02, bump: 0.03,
    tex: (u, v) => fbm(u, v, 3, 64, 2, 21),
    height: (u, v) => noise(u, v, 256, 256, 22) + 0.3 * noise(u, v, 12, 256, 23) },
  galvanised: { mm: 220, rough: 0.45, metal: true, texAmount: 0.05, bump: 0.02,
    tex: (u, v) => { const c = cells(u, v, 11, 31); return c.id * 2 - 1 + 0.25 * noise(u, v, 64, 64, 32); },
    height: (u, v) => smooth(0, 0.12, cells(u, v, 11, 31).gap) + 0.2 * noise(u, v, 90, 90, 33) },
  plastic: { mm: 70, rough: 0.55, metal: false, texAmount: 0.01, bump: 0.03,
    tex: (u, v) => fbm(u, v, 6, 6, 2, 41),
    height: (u, v) => noise(u, v, 96, 96, 42) + 0.5 * noise(u, v, 40, 40, 43) },
  gloss: { mm: 200, rough: 0.14, metal: false, texAmount: 0.006, bump: 0.004,
    tex: (u, v) => fbm(u, v, 3, 3, 3, 51),
    height: (u, v) => fbm(u, v, 6, 6, 2, 52) },
  rubber: { mm: 60, rough: 0.85, metal: false, texAmount: 0.022, bump: 0.045,
    tex: (u, v) => fbm(u, v, 8, 8, 3, 61),
    height: (u, v) => noise(u, v, 110, 110, 62) },
  glass: { mm: 400, rough: 0.05, metal: false, texAmount: 0.005, bump: 0,
    tex: (u, v) => fbm(u, v, 2, 4, 3, 71) },
  copper: { mm: 80, rough: 0.28, metal: true, texAmount: 0.05, bump: 0.025,
    tex: (u, v) => fbm(u, v, 4, 6, 4, 81),
    height: (u, v) => noise(u, v, 4, 128, 82) },
  brass: { mm: 60, rough: 0.2, metal: true, texAmount: 0.015, bump: 0.015,
    tex: (u, v) => fbm(u, v, 5, 5, 2, 91),
    height: (u, v) => noise(u, v, 80, 80, 92) },
  mesh: { mm: 48, rough: 0.6, metal: false, raw: true, bump: 0.05,
    tex: (u, v) => -0.62 * holes(u, v, 8, 8, 0.34),
    height: (u, v) => -holes(u, v, 8, 8, 0.36) },
  honeycomb: { mm: 40, rough: 0.5, metal: true, raw: true, bump: 0.06,
    tex: (u, v) => -0.68 * holes(u, v, 6, 6, 0.42),
    height: (u, v) => -holes(u, v, 6, 6, 0.44) },
  floor: { mm: 300, flat: true, rough: 0.5, metal: false, texAmount: 0.014, bump: 0.012,
    tex: (u, v) => { const c = cells(u, v, 48, 101); return (c.d < 0.16 + 0.2 * c.id ? (c.id > 0.5 ? 1.6 : -1.8) : 0) + 0.15 * fbm(u, v, 5, 5, 3, 102); },
    height: (u, v) => noise(u, v, 128, 128, 103) },
  floorvent: { mm: 200, rough: 0.5, metal: false, raw: true, bump: 0.05,
    tex: (u, v) => -0.7 * holes(u, v, 8, 8, 0.27),
    height: (u, v) => -holes(u, v, 8, 8, 0.3) },
  concrete: { mm: 480, flat: true, rough: 0.92, metal: false, texAmount: 0.026, bump: 0.03,
    tex: (u, v) => 0.6 * fbm(u, v, 4, 4, 6, 111) + 0.5 * noise(u, v, 128, 128, 114) - pits(u, v),
    height: (u, v) => 0.7 * noise(u, v, 128, 128, 113) + 0.4 * noise(u, v, 50, 50, 115) - 2 * pits(u, v) },
  plaster: { mm: 320, flat: true, rough: 0.9, metal: false, texAmount: 0.005, bump: 0.013,
    tex: (u, v) => fbm(u, v, 12, 12, 3, 121),
    height: (u, v) => noise(u, v, 80, 80, 122) + 0.6 * noise(u, v, 160, 160, 123) },
  ceiling: { mm: 300, rough: 0.95, metal: false, texAmount: 0.045, bump: 0.02,
    tex: (u, v) => { const c = cells(u, v, 34, 131); return c.id < 0.6 && c.d < 0.1 + c.id * 0.3 ? -2 : 0.15; },
    height: (u, v) => noise(u, v, 128, 128, 132) },
  pcb: { mm: 60, rough: 0.38, metal: false, texAmount: 0.075, bump: 0.03,
    tex: traces, height: traces },
  cardboard: { mm: 180, rough: 0.95, metal: false, texAmount: 0.035, bump: 0.035,
    tex: (u, v) => fbm(u, v, 24, 6, 4, 151) + 0.35 * Math.sin(v * TAU * 32),
    height: (u, v) => Math.sin(v * TAU * 32) + fbm(u, v, 60, 60, 2, 152) },
};

// Small air holes, on only some of the scattered points.
function pits(u, v) {
  const c = cells(u, v, 30, 112);
  return c.id > 0.72 ? smooth(0.05 + 0.2 * (c.id - 0.72), 0.02, c.d) * 2 : 0;
}

// Circuit board: short runs of copper track under the green coat, with round vias.
function traces(u, v) {
  const n = 32, row = Math.floor(v * n), run = Math.floor(u * 8);
  const on = hash(run, row, 141) > 0.45;
  const line = on ? smooth(0.3, 0.15, Math.abs(v * n - row - 0.5)) : 0;
  const c = cells(u, v, 14, 142);
  return Math.max(line, c.id > 0.45 ? smooth(0.17, 0.09, c.d) * 1.5 : 0);
}

// ---------------------------------------------------------------- lighting maths

/** GGX highlight, relative to its peak: how bright a surface is when its
 *  mirror direction is `angle` radians away from the light. */
function highlight(angle, rough) {
  const a = Math.max(0.03, rough * rough), a2 = a * a, c = Math.cos(angle);
  const k = c * c * (a2 - 1) + 1;
  return (a2 / k) ** 2;
}

/** How strong the highlight is at its brightest point. */
function sheen(rough, metal) {
  return metal ? 0.34 * (1 - 0.65 * rough) : 0.03 + 0.15 * (1 - rough) ** 1.5;
}

/** Brightness change down a part, as [position 0..1, amount -1..1] pairs.
 *  Holds the ceiling light's highlight, the falloff below it, and the edges. */
function shadeStops({ rough, metal, raise = 0, edge = 0 }) {
  const stops = [];
  const peak = sheen(rough, metal);
  const face = t => peak * highlight((t - 0.2) * 1.1, rough) + 0.03 - 0.11 * t;
  const e = clamp(edge, 0, 0.45);
  const from = raise ? e : 0, to = raise ? 1 - e : 1;
  if (raise > 0 && e > 0) stops.push([0, face(0) + 0.2], [e * 0.98, face(e) + 0.12]);
  if (raise < 0) stops.push([0, -0.5]);
  const steps = 10;
  for (let i = 0; i <= steps; i++) {
    const t = from + (to - from) * (i / steps);
    // A recess lies in shadow under its top lip and catches little highlight.
    stops.push([t, raise < 0 ? face(t) * 0.35 - 0.2 * (1 - i / steps) : face(t)]);
  }
  if (raise > 0 && e > 0) stops.push([1 - e * 0.98, face(1) - 0.12], [1, face(1) - 0.24]);
  if (raise < 0 && e > 0) stops.push([1, 0.12]);
  return stops;
}

const ink = a => (a >= 0 ? `rgba(255,255,255,${Math.min(a, 1).toFixed(4)})` : `rgba(0,0,0,${Math.min(-a, 1).toFixed(4)})`);

/** Adds stops to a gradient, passing through clear where light meets dark. */
function addStops(gradient, stops) {
  let prev = null;
  for (const [t, a] of stops) {
    if (prev && prev[1] * a < 0) {
      const z = clamp(prev[0] + (t - prev[0]) * (prev[1] / (prev[1] - a)), 0, 1);
      gradient.addColorStop(z, ink(prev[1] > 0 ? 0 : -1e-9));
      gradient.addColorStop(z, ink(a > 0 ? 0 : -1e-9));
    }
    gradient.addColorStop(clamp(t, 0, 1), ink(a));
    prev = [t, a];
  }
  return gradient;
}

// ---------------------------------------------------------------- baking

function balance(values, target) {
  let mean = 0;
  for (const v of values) mean += v;
  mean /= values.length;
  let sq = 0;
  for (const v of values) sq += (v - mean) ** 2;
  const k = target / (Math.sqrt(sq / values.length) || 1);
  for (let i = 0; i < values.length; i++) values[i] = clamp((values[i] - mean) * k, -target * 3.5, target * 3.5);
  return values;
}

/** One tile as brightness changes in -1..1. */
function bakeTile(name, { textures, roughness, size }) {
  const m = MATERIALS[name];
  const out = new Float32Array(size * size);
  if (textures && m.tex) {
    const t = new Float32Array(size * size);
    for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) t[y * size + x] = m.tex((x + 0.5) / size, (y + 0.5) / size);
    if (!m.raw) balance(t, m.texAmount);
    for (let i = 0; i < out.length; i++) out[i] += t[i];
  }
  if (roughness && m.height && m.bump) {
    const h = new Float32Array(size * size), r = new Float32Array(size * size);
    for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) h[y * size + x] = m.height((x + 0.5) / size, (y + 0.5) / size);
    // Slopes that face the light, up and slightly left, are brighter.
    for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
      const dy = h[((y + 1) % size) * size + x] - h[((y + size - 1) % size) * size + x];
      const dx = h[y * size + ((x + 1) % size)] - h[y * size + ((x + size - 1) % size)];
      r[y * size + x] = dy * 0.92 + dx * 0.38;
    }
    balance(r, m.bump);
    for (let i = 0; i < out.length; i++) out[i] += r[i];
  }
  return out;
}

/** Which half-size step of a tile suits its size on screen; -1 means too small to see. */
function mipFor(size, onScreen, levels) {
  if (!(onScreen >= 10)) return -1;
  return clamp(Math.round(Math.log2(size / onScreen)), 0, levels - 1);
}

// Inverse-square falloff, eased to zero at the edge of a light's reach (d = 1).
const falloff = d => (d >= 1 ? 0 : (1 - d * d) ** 2 / (1 + 5 * d * d));

/** A #rrggbb colour under a light of [r, g, b] in 0..1. */
function under(hex, light) {
  const n = parseInt(hex.slice(1), 16);
  return `rgb(${[n >> 16, (n >> 8) & 255, n & 255].map((v, i) => Math.round(v * light[i])).join(',')})`;
}

const defaultCanvas = (w, h) => {
  if (typeof document !== 'undefined') return Object.assign(document.createElement('canvas'), { width: w, height: h });
  return new OffscreenCanvas(w, h);
};

function guessQuality() {
  if (typeof navigator === 'undefined') return 'high';
  const small = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches;
  return small || (navigator.hardwareConcurrency || 8) <= 4 ? 'low' : 'high';
}

// ---------------------------------------------------------------- public

/**
 * @param {object} o
 * @param {object} [o.settings]   { textures, shading, roughness, quality: 'auto' | 'high' | 'low' }
 * @param {function} [o.onChange] called when new tiles are ready: redraw anything you cached
 */
function createMaterials({ settings = {}, onChange = () => {}, canvas = defaultCanvas, schedule } = {}) {
  const state = { textures: true, shading: true, roughness: true, quality: 'auto', ...settings };
  const later = schedule || (fn => setTimeout(fn, 0));
  const tiles = new Map(), waiting = new Set(), gradients = new Map(), glows = new Map();
  let scale = 1, unitsPerMm = 1, running = false, shadowSprite = null, lightBuffer = null;

  const low = () => (state.quality === 'auto' ? guessQuality() : state.quality) === 'low';
  let isLow = low();

  function makeTile(key) {
    const [name, flags, sizeText] = key.split('|');
    const size = +sizeText;
    const values = bakeTile(name, { textures: flags[0] === '1', roughness: flags[1] === '1', size });
    const c = canvas(size, size), g = c.getContext('2d');
    const img = g.createImageData(size, size);
    for (let i = 0; i < values.length; i++) {
      const v = values[i];
      const tone = v > 0 ? 255 : 0;
      img.data[i * 4] = img.data[i * 4 + 1] = img.data[i * 4 + 2] = tone;
      // Scattered rounding keeps faint textures from turning into bands.
      img.data[i * 4 + 3] = clamp(Math.floor(Math.abs(v) * 255 + hash(i, 7, 5)), 0, 255);
    }
    g.putImageData(img, 0, 0);
    const mips = [];
    let src = c;
    for (let s = size; s >= 16; s >>= 1) {
      let level = src;
      if (s !== size) {
        level = canvas(s, s);
        const lg = level.getContext('2d');
        lg.imageSmoothingEnabled = true;
        lg.drawImage(src, 0, 0, s, s);
      }
      const pattern = g.createPattern(level, 'repeat');
      mips.push({ pattern, size: s, seed: null });
      src = level;
    }
    return { size, mips };
  }

  function work() {
    running = false;
    const key = waiting.values().next().value;
    if (key === undefined) return;
    waiting.delete(key);
    if (!tiles.has(key)) tiles.set(key, makeTile(key));
    if (waiting.size) { running = true; later(work); } else onChange();
  }

  const keyFor = name => `${name}|${+state.textures}${+state.roughness}|${isLow ? 128 : 256}`;

  function tileFor(name) {
    const key = keyFor(name), tile = tiles.get(key);
    if (!tile && !waiting.has(key)) {
      waiting.add(key);
      if (!running) { running = true; later(work); }
    }
    return tile;
  }

  function patternFor(name, seed) {
    if (!state.textures && !state.roughness) return null;
    if (!MATERIALS[name].tex) return null;
    const span = MATERIALS[name].mm * unitsPerMm;
    if (span * scale < 10) return null;
    const tile = tileFor(name);
    if (!tile) return null;
    const mip = tile.mips[mipFor(tile.size, span * scale, tile.mips.length)];
    const stamp = `${seed}|${span}`;
    if (mip.seed !== stamp) {
      const k = span / mip.size;
      const ox = seed ? hash(seed, 1, 9) * span : 0, oy = seed ? hash(seed, 2, 9) * span : 0;
      mip.pattern.setTransform({ a: k, b: 0, c: 0, d: k, e: ox, f: oy });
      mip.seed = stamp;
    }
    return mip.pattern;
  }

  function gradientFor(ctx, name, h, raise, y = 0) {
    const m = MATERIALS[name];
    const hh = +h.toPrecision(3);
    const key = `${name}|${hh}|${raise}|${+state.roughness}|${y}`;
    let g = gradients.get(key);
    if (!g) {
      if (gradients.size > 600) gradients.clear();
      const stops = shadeStops({ rough: state.roughness ? m.rough : 0.55, metal: m.metal, raise, edge: Math.min(0.14, Math.abs(raise) / hh) });
      g = addStops(ctx.createLinearGradient(0, y, 0, y + hh), stops);
      gradients.set(key, g);
    }
    return g;
  }

  // Lays colour, texture and light over the current shape, whose top is at y.
  function paint(ctx, name, y, h, opts, fill) {
    const m = MATERIALS[name];
    if (!m) throw new Error(`Unknown material "${name}"`);
    if (opts.color) { ctx.fillStyle = opts.color; fill(); }
    const pattern = patternFor(name, opts.seed | 0);
    if (pattern) {
      // Little light reaches the back of a recess, so its texture is fainter.
      const old = ctx.globalAlpha;
      if (opts.raise < 0) ctx.globalAlpha = old * 0.4;
      ctx.fillStyle = pattern;
      fill();
      ctx.globalAlpha = old;
    }
    if (state.shading && h > 0 && (opts.raise || !m.flat)) { ctx.fillStyle = gradientFor(ctx, name, h, opts.raise || 0, y); fill(); }
  }

  const mat = {
    names: Object.keys(MATERIALS),
    get settings() { return { ...state }; },

    /** Flip switches: mat.set({ textures: false }). */
    set(next) {
      for (const k of ['textures', 'shading', 'roughness']) if (k in next) state[k] = !!next[k];
      if ('quality' in next) state.quality = next.quality;
      isLow = low();
      return mat.settings;
    },

    /** Before painting: device pixels per world unit, and world units per millimetre. */
    begin(pixelsPerUnit, perMm = 1) { scale = pixelsPerUnit; unitsPerMm = perMm; },

    /** Starts baking these in the background. */
    warm(names) { if (state.textures || state.roughness) names.forEach(tileFor); },

    /** Bakes these materials now, so they are ready before the first frame. */
    preload(names = mat.names) {
      if (!state.textures && !state.roughness) return;
      for (const n of names) {
        const key = keyFor(n);
        waiting.delete(key);
        if (!tiles.has(key)) tiles.set(key, makeTile(key));
      }
    },

    /** A rectangle. opts: color, radius, raise (above 0 stands out, below 0 is a recess), seed. */
    rect(ctx, name, x, y, w, h, opts = {}) {
      ctx.translate(x, y); // keeps the texture fixed to the part when it moves
      ctx.beginPath();
      if (opts.radius) ctx.roundRect(0, 0, w, h, opts.radius); else ctx.rect(0, 0, w, h);
      paint(ctx, name, 0, h, opts, () => ctx.fill());
      ctx.translate(-x, -y);
    },

    /** Any Path2D, with its bounds { x, y, w, h }. */
    path(ctx, name, path, bounds, opts = {}) {
      paint(ctx, name, bounds.y, bounds.h, opts, () => ctx.fill(path, opts.rule || 'nonzero'));
    },

    /** A round cable. trace(ctx) begins and lays its centre line, and is called once per layer. */
    cable(ctx, trace, width, hex, { rough = 0.6, light = [1, 1, 1] } = {}) {
      const color = under(hex, light), round = state.shading && width * scale > 2.5;
      ctx.save();
      ctx.lineCap = ctx.lineJoin = 'round';
      const stroke = (style, w, up) => {
        ctx.save();
        ctx.translate(-width * up * 0.6, -width * up);
        trace(ctx);
        ctx.restore();
        ctx.strokeStyle = style;
        ctx.lineWidth = w;
        ctx.stroke();
      };
      stroke(round ? under(hex, light.map(v => v * 0.78)) : color, width, 0);
      if (round) {
        const r = state.roughness ? rough : 0.55;
        stroke(color, width * 0.74, 0.08);
        // One wide and one narrow stroke read as a soft round highlight. Thin cables only show one.
        stroke(ink(0.08 + 0.12 * (1 - r)), width * (0.24 + 0.24 * r), 0.18);
        if (width * scale > 7) stroke(ink(0.04 + 0.4 * (1 - r) ** 1.5), width * (0.08 + 0.12 * r), 0.18);
      }
      ctx.restore();
    },

    /** Soft shadow under a part. Draw it before the part. Higher parts cast wider, fainter shadows. */
    shadow(ctx, x, y, w, h, { height = 6, strength = 0.4 } = {}) {
      if (!state.shading || w <= 0 || h <= 0) return;
      if (!shadowSprite) shadowSprite = makeShadow(canvas);
      const blur = height * 1.2, drop = height * 0.7;
      const inset = Math.min(blur, w / 2, h / 2);
      const X = [x - blur, x + inset, x + w - inset, x + w + blur];
      const Y = [y - blur + drop, y + inset + drop, y + h - inset + drop, y + h + blur + drop];
      const S = [0, 31, 33, 64];
      const old = ctx.globalAlpha;
      ctx.globalAlpha = old * strength / (1 + (height * scale) / 90);
      for (let j = 0; j < 3; j++) for (let i = 0; i < 3; i++) {
        const dw = X[i + 1] - X[i], dh = Y[j + 1] - Y[j];
        if (dw > 0 && dh > 0) ctx.drawImage(shadowSprite, S[i], S[j], S[i + 1] - S[i], S[j + 1] - S[j], X[i], Y[j], dw, dh);
      }
      ctx.globalAlpha = old;
    },

    /** The room light at one point, as [r, g, b] in 0..1. */
    lightAt(x, y, lights = [], { ambient = [232, 236, 240] } = {}) {
      if (!state.shading) return [1, 1, 1];
      const dark = ambient.map(v => 1 - v / 255);
      for (const l of lights) {
        const f = falloff(Math.hypot(x - l.x, y - l.y) / l.radius) * clamp(l.power ?? 1, 0, 1);
        if (f > 0) (l.color || [255, 255, 255]).forEach((v, i) => { dark[i] *= 1 - f * v / 255; });
      }
      return dark.map(v => 1 - v);
    },

    /** Room light over the finished scene. Draw it last, before the interface.
     *  view: the visible world rectangle { x, y, w, h }.
     *  lights: [{ x, y, radius, color: [r, g, b] 0..255, power: 0..1, glow: 0..1 }] */
    light(ctx, view, lights = [], { ambient = [232, 236, 240] } = {}) {
      if (!state.shading) return;
      const longest = isLow ? 96 : 192, k = longest / Math.max(view.w, view.h);
      const bw = Math.max(1, Math.round(view.w * k)), bh = Math.max(1, Math.round(view.h * k));
      if (!lightBuffer || lightBuffer.width !== bw || lightBuffer.height !== bh) lightBuffer = canvas(bw, bh);
      const g = lightBuffer.getContext('2d');
      g.globalCompositeOperation = 'source-over';
      g.globalAlpha = 1;
      g.fillStyle = `rgb(${ambient.join(',')})`;
      g.fillRect(0, 0, bw, bh);
      // Overlapping lights approach white without clipping, so their hue stays even.
      g.globalCompositeOperation = 'screen';
      const seen = lights.filter(l => l.x + l.radius > view.x && l.x - l.radius < view.x + view.w &&
        l.y + l.radius > view.y && l.y - l.radius < view.y + view.h);
      for (const l of seen) {
        g.globalAlpha = clamp(l.power ?? 1, 0, 1);
        g.drawImage(glowFor(l.color), (l.x - l.radius - view.x) * k, (l.y - l.radius - view.y) * k, l.radius * 2 * k, l.radius * 2 * k);
      }
      ctx.save();
      ctx.imageSmoothingEnabled = true;
      ctx.globalCompositeOperation = 'multiply';
      ctx.drawImage(lightBuffer, view.x, view.y, view.w, view.h);
      ctx.globalCompositeOperation = 'lighter';
      for (const l of seen) if (l.glow) {
        ctx.globalAlpha = clamp(l.glow, 0, 1);
        ctx.drawImage(glowFor(l.color), l.x - l.radius, l.y - l.radius, l.radius * 2, l.radius * 2);
      }
      ctx.restore();
    },
  };

  function glowFor(color = [255, 255, 255]) {
    const key = color.join(',');
    let s = glows.get(key);
    if (!s) {
      if (glows.size > 64) glows.clear();
      const size = 128, c = size / 2;
      s = canvas(size, size);
      const g = s.getContext('2d'), grad = g.createRadialGradient(c, c, 0, c, c, c);
      // The sprite is opaque and fades to black, because faint see-through colours lose their hue.
      for (let i = 0; i <= 16; i++) {
        const d = i / 16, f = falloff(d);
        grad.addColorStop(d, `rgb(${color.map(v => Math.round(v * f)).join(',')})`);
      }
      g.fillStyle = grad;
      g.fillRect(0, 0, size, size);
      glows.set(key, s);
    }
    return s;
  }

  return mat;
}

function makeShadow(canvas) {
  const c = canvas(64, 64), g = c.getContext('2d'), img = g.createImageData(64, 64);
  const ramp = i => smooth(0, 31, Math.min(i, 63 - i));
  for (let y = 0; y < 64; y++) for (let x = 0; x < 64; x++) img.data[(y * 64 + x) * 4 + 3] = Math.round(255 * ramp(x) * ramp(y));
  g.putImageData(img, 0, 0);
  return c;
}

// ---------------------------------------------------------------- the game

const api = { MATERIALS, noise, fbm, cells, highlight, sheen, shadeStops, bakeTile, mipFor, under, createMaterials };
if (typeof module !== 'undefined') module.exports = api;
const DC = root.DC;
if (!DC || !DC.paint) return;

const { pal, view } = DC;
DC.noise = noise;
const ALIAS = { enamel: 'powdercoat', wall: 'plaster' };
const mat = DC.materials = createMaterials({ onChange: () => DC.clearSprites() });

// Machine sprites and shop pictures are drawn in millimetres on canvases of their own.
// On the stage and in stills, a scene with metres: true is in metres.
function ready(c) {
  const onStage = c.canvas.id === 'stage' || c.canvas.world, scene = DC.scenes[view.name];
  mat.begin(onStage ? view.s * view.dpr : c.getTransform().a, onStage && scene && scene.metres ? 0.001 : 1);
}
const colour = (name, o) => ({ ...o, color: o.tint || pal[name] || pal.steel });

// Other files hold on to DC.paint, so change what is in it and never replace it.
Object.assign(DC.paint, {
  rect(c, name, x, y, w, h, o = {}) { ready(c); mat.rect(c, ALIAS[name] || name, x, y, w, h, colour(name, o)); },
  path(c, name, path, bounds, o = {}) { ready(c); mat.path(c, ALIAS[name] || name, path, bounds, colour(name, o)); },
  shadow(c, x, y, w, h, o = {}) { ready(c); mat.shadow(c, x, y, w, h, o); },
  cable(c, trace, width, tint, o) { ready(c); mat.cable(c, trace, width, tint, o); },
  // Light over a still, which covers the region { x, y, w, h }.
  light(c, region) { const l = DC.light(view.name); if (l) { ready(c); mat.light(c, region, l.lights, l); } },
  // Light over one moving part. Small enough that one brightness does for all of it.
  lit(c, x, y, w, h, wx = x, wy = y) {
    if (!DC.settings.shading) return;
    c.save();
    c.globalCompositeOperation = 'multiply';
    c.fillStyle = under('#ffffff', DC.paint.lightAt(wx + w / 2, wy + h / 2));
    c.fillRect(x, y, w, h);
    c.restore();
  },
  lightAt(x, y) { const l = DC.light(view.name); return l ? mat.lightAt(x, y, l.lights, l) : [1, 1, 1]; },
});

/* The light in a scene. Replace DC.light to change it, for a blackout say:
   return { ambient: [r, g, b], lights: [{ x, y, radius, color, power, glow }] } in the scene's own units. */
DC.light = (name) => {
  const ambient = DC.night() ? [228, 234, 242] : [222, 229, 232], color = [255, 250, 240];
  if (name === 'rack') return { ambient, lights: [{ x: DC.W / 2, y: -500, radius: 2600, color, power: 1 }] };
  if (name === 'room') { const { w, h } = DC.ROOM; return { ambient, lights: [0.25, 0.75].map((k) => ({ x: w * k, y: h / 2, radius: Math.max(w, h) * 0.6, color, power: 0.9 })) }; }
  return null;
};
const NAMES = ['textures', 'shading', 'roughness'];
const sync = () => {
  const now = mat.settings;
  if (NAMES.every((n) => now[n] === !!DC.settings[n])) return;
  mat.set(Object.fromEntries(NAMES.map((n) => [n, DC.settings[n]])));
  warm();
};
const warm = () => mat.warm(['steel', 'powdercoat', 'plastic', 'rubber', 'glass', 'brass', 'floor', 'plaster']);
DC.on('settings', sync);
DC.on('ready', () => {
  sync();
  warm();
  DC.addSetting({ name: 'textures', label: 'Textures', about: 'Brushed metal, painted steel, moulded plastic' });
  DC.addSetting({ name: 'roughness', label: 'Roughness', about: 'Fine grain that catches the light, and matt or shiny surfaces' });
});
})(typeof window !== 'undefined' ? window : globalThis);

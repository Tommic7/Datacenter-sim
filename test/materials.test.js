const test = require('node:test'), assert = require('node:assert/strict');
const { MATERIALS, bakeTile, createMaterials, fbm, cells, highlight, mipFor, noise, sheen, shadeStops, under } = require('../src/materials.js');

// A stand-in canvas that records every fill.
function fakeCanvas(w = 1, h = 1) {
  const log = [];
  const ctx = {
    log, fillStyle: null, globalAlpha: 1,
    fillRect: (...a) => log.push(['fill', ctx.fillStyle, ...a]),
    fill: () => log.push(['fill', ctx.fillStyle]),
    stroke: () => log.push(['stroke', ctx.strokeStyle]),
    drawImage: (...a) => log.push(['image', ...a.slice(1)]),
    createImageData: (a, b) => ({ data: new Uint8ClampedArray(a * b * 4) }),
    createPattern: () => ({ kind: 'pattern', setTransform() {} }),
    createLinearGradient: () => ({ kind: 'gradient', stops: [], addColorStop(t, c) { this.stops.push([t, c]); } }),
    createRadialGradient: () => ({ addColorStop() {} }),
  };
  for (const n of ['putImageData', 'translate', 'save', 'restore', 'beginPath', 'rect', 'roundRect']) ctx[n] = () => {};
  return { width: w, height: h, getContext: () => ctx };
}
const kinds = ctx => ctx.log.map(l => l[1].kind || l[1]);
const make = settings => createMaterials({ settings: { quality: 'high', ...settings }, canvas: fakeCanvas, schedule() {} });

test('noise repeats without a seam', () => {
  for (const v of [0.13, 0.5, 0.91]) {
    assert.ok(Math.abs(noise(0, v, 7, 5, 1) - noise(1, v, 7, 5, 1)) < 1e-9);
    assert.ok(Math.abs(fbm(v, 0, 3, 3, 4) - fbm(v, 1, 3, 3, 4)) < 1e-9);
    assert.ok(Math.abs(cells(0, v, 9).d - cells(1, v, 9).d) < 1e-9);
  }
});

test('every material bakes to finite values and keeps its overall brightness', () => {
  for (const [name, m] of Object.entries(MATERIALS)) {
    const t = bakeTile(name, { textures: true, roughness: true, size: 64 });
    assert.ok(t.every(v => Number.isFinite(v) && Math.abs(v) <= 1), name);
    if (!m.raw) assert.ok(Math.abs(t.reduce((a, b) => a + b, 0) / t.length) < 0.01, name);
  }
});

test('textures and roughness bake separately', () => {
  const none = bakeTile('steel', { textures: false, roughness: false, size: 32 });
  assert.ok(none.every(v => v === 0));
  const a = bakeTile('steel', { textures: true, roughness: false, size: 32 });
  const b = bakeTile('steel', { textures: false, roughness: true, size: 32 });
  assert.notDeepEqual(a, b);
});

test('all switches off gives only the flat colour', () => {
  const ctx = fakeCanvas().getContext();
  const mat = make({ textures: false, shading: false, roughness: false });
  mat.rect(ctx, 'steel', 0, 0, 100, 40, { color: '#123456', raise: 2 });
  mat.shadow(ctx, 0, 0, 100, 40);
  mat.light(ctx, { x: 0, y: 0, w: 100, h: 100 }, [{ x: 5, y: 5, radius: 9, color: [255, 0, 0], glow: 1 }]);
  assert.deepEqual(kinds(ctx), ['#123456']);
});

test('each switch adds its own layer', () => {
  const run = s => { const ctx = fakeCanvas().getContext(), m = make({ textures: false, shading: false, roughness: false, ...s }); m.preload(['steel']); m.rect(ctx, 'steel', 0, 0, 100, 40, { color: '#fff' }); return kinds(ctx); };
  assert.deepEqual(run({ textures: true }), ['#fff', 'pattern']);
  assert.deepEqual(run({ roughness: true }), ['#fff', 'pattern']);
  assert.deepEqual(run({ shading: true }), ['#fff', 'gradient']);
  assert.deepEqual(run({ textures: true, roughness: true, shading: true }), ['#fff', 'pattern', 'gradient']);
});

test('a part draws at once while its texture is still baking', () => {
  const jobs = []; let redraws = 0;
  const mat = createMaterials({ settings: { quality: 'high', shading: false }, canvas: fakeCanvas, schedule: f => jobs.push(f), onChange: () => redraws++ });
  const ctx = fakeCanvas().getContext();
  mat.rect(ctx, 'plastic', 0, 0, 10, 10, { color: '#fff' });
  assert.deepEqual(kinds(ctx), ['#fff']);
  assert.equal(jobs.length, 1);
  jobs.shift()();
  assert.equal(redraws, 1);
  mat.rect(ctx, 'plastic', 0, 0, 10, 10, { color: '#fff' });
  assert.deepEqual(kinds(ctx), ['#fff', '#fff', 'pattern']);
});

test('rougher surfaces have wider, fainter highlights', () => {
  assert.ok(highlight(0.3, 0.9) > highlight(0.3, 0.3));
  assert.ok(Math.abs(highlight(0, 0.4) - 1) < 1e-9);
  assert.ok(sheen(0.2, true) > sheen(0.9, true));
  assert.ok(sheen(0.4, true) > sheen(0.4, false));
});

test('shading stops run in order, for raised, flat and recessed parts', () => {
  for (const raise of [-3, 0, 3]) for (const edge of [0.01, 0.2, 2]) {
    const s = shadeStops({ rough: 0.5, metal: true, raise, edge });
    for (let i = 1; i < s.length; i++) assert.ok(s[i][0] >= s[i - 1][0] - 1e-9, `${raise} ${edge}`);
    assert.ok(s[0][0] >= 0 && s.at(-1)[0] <= 1);
  }
});

test('small tiles use smaller copies, and tiny ones none', () => {
  assert.equal(mipFor(256, 512, 5), 0);
  assert.equal(mipFor(256, 64, 5), 2);
  assert.equal(mipFor(256, 12, 5), 4);
  assert.equal(mipFor(256, 5, 5), -1);
});

test('an unknown material is an error that names it', () => {
  assert.throws(() => make().rect(fakeCanvas().getContext(), 'cheese', 0, 0, 1, 1), /cheese/);
});

test('light at a point fades with distance and never dims below the room light', () => {
  const mat = make(), lamp = [{ x: 0, y: 0, radius: 100, color: [255, 255, 255], power: 1 }], room = { ambient: [51, 51, 51] };
  const at = x => mat.lightAt(x, 0, lamp, room)[0];
  assert.ok(Math.abs(at(0) - 1) < 1e-9 && at(20) > at(60) && Math.abs(at(200) - 0.2) < 1e-9);
  assert.deepEqual(make({ shading: false }).lightAt(0, 0, lamp, room), [1, 1, 1]);
  assert.equal(under('#ff8000', [0.5, 0.5, 0.5]), 'rgb(128,64,0)');
});

const test = require('node:test'), assert = require('node:assert');
const Dust = require('../src/dust.js');
test('a wipe clears a strip and leaves the rest', () => {
  const d = new Dust(), took = d.wipe(0, 0.5, 1, 0.5, 0.2, 0.77);
  assert.ok(took > 0.2 && took < 0.7); assert.ok(Math.abs(d.left + took - 1) < 1e-5); assert.equal(d.map[10 * Dust.COLS + 12], 0); assert.equal(d.map[0], 1);
});
test('a few strokes clean the whole filter, and wiping clean metal takes nothing', () => {
  const d = new Dust(); for (let y = 0.05; y < 1; y += 0.18) d.wipe(0, y, 1, y, 0.16, 0.77);
  assert.ok(d.left < 0.12, String(d.left)); const v = d.version; d.map.fill(0); assert.equal(d.wipe(0, 0.5, 1, 0.5, 0.2), 0); assert.equal(d.version, v); d.settle(); assert.equal(d.left, 1);
});

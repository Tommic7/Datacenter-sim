/* Puts the lights out, and wipes a filter clean, with a mouse and with touch. Needs Playwright: node test/play-dark.js [folder for screenshots] */
const { chromium } = require('playwright'), path = require('path'), assert = require('assert');
const out = process.argv[2], url = 'file://' + path.resolve(__dirname, '../index.html');
async function play(b, name, o) {
  const errors = [], p = await (await b.newContext(o)).newPage(); p.on('pageerror', (e) => errors.push(e.message)); await p.goto(url); await p.evaluate(() => localStorage.setItem('coldaisle.mode', 'real')); await p.reload(); await p.waitForTimeout(700);
  const wait = (ms) => p.waitForTimeout(ms), shot = async (n) => { if (out) await p.screenshot({ path: `${out}/${name}-${n}.png` }); }, cdp = o.hasTouch && await p.context().newCDPSession(p);
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y]) => ({ x, y, id: 0 })) });
  const stroke = async (pts) => { if (cdp) await touch('touchStart', [pts[0]]); else { await p.mouse.move(...pts[0]); await p.mouse.down(); } for (let i = 1; i < pts.length; i++) for (let k = 1; k <= 6; k++) { const q = [0, 1].map((n) => pts[i - 1][n] + (pts[i][n] - pts[i - 1][n]) * k / 6); if (cdp) await touch('touchMove', [q]); else await p.mouse.move(...q); } if (cdp) await touch('touchEnd', []); else await p.mouse.up(); };
  await p.evaluate(() => { DC.setRules({ money: false, faultRate: 0, outages: 0, offerEvery: 1e6 }); const r = DC.state.racks[0]; for (const k of ['switch', 'compute']) { const d = DC.state.devices.find((q) => q.kind === k); DC.act.mount(d.id, r.id); DC.act.cableUp(d.id); DC.act.power(d.id, true); } for (const [k, s] of [['compute', 4], ['storage', 5], ['compute', 7], ['compute', 8]]) { const d = DC.place.device(k, { rack: r.id, slot: s }); DC.act.cableUp(d.id); DC.act.power(d.id, true); } DC.setRules({ boot: 1 }); DC.go('rack', { rack: r.id }); DC.fit(null, true); }); await wait(2500);

  await shot('lit'); const tint = () => p.evaluate(() => { const cv = document.querySelector('#stage'), q = cv.getContext('2d').getImageData(2, cv.height * 0.3 | 0, 1, 1).data; return q[0] + q[1] + q[2]; }), before = await tint();
  await p.evaluate(() => { const s = DC.plant.st; s.grid.up = false; s.grid.left = 1e9; for (const g of s.gens) { g.bad = true; g.state = 'stuck'; } }); await wait(900);
  assert.ok(await p.evaluate(() => DC.blackout.dark) > 0.95, 'the lights are out'); assert.ok(await tint() < before * 0.45, 'and it looks dark'); assert.ok(await p.evaluate(() => DC.plant.st.feeds.A.on), 'machines run on battery');
  const a = await p.evaluate(() => { const r = DC.screenRect(DC.state.devices.find((d) => d.kind === 'storage').id); return [r.x + r.w * 0.6, r.y + r.h]; }); if (cdp) { await touch('touchStart', [a]); await touch('touchEnd', []); await p.evaluate(() => DC.select(null)); } else await p.mouse.move(...a); await wait(500); await shot('dark-rack');
  await p.evaluate(() => { DC.set('shading', false); }); await wait(300); await shot('dark-flat'); await p.evaluate(() => { DC.set('shading', true); DC.go('room', {}); }); await wait(700); await shot('dark-room');
  await p.evaluate(() => { DC.plant.st.grid.up = true; }); await wait(1800); assert.equal(await p.evaluate(() => DC.blackout.dark), 0, 'the lights come back');

  const id = await p.evaluate(() => { const c = DC.plant.coolers[0].id; Object.assign(DC.plant.st.coolers[c], { clog: 0.8, run: 1, wait: 0 }); DC.select(c); return c; }); await wait(300); const clog = () => p.evaluate((q) => DC.plant.st.coolers[q].clog, id);
  await (cdp ? p.tap('[data-act=wipe]') : p.click('[data-act=wipe]')); await wait(1100); await shot('dust');
  let spot; const find = async () => { spot = await p.evaluate((q) => { const f = DC.screenRect(q), k = f.w / 0.7; return { x: f.x + 0.09 * k, y: f.y + 0.1 * k, w: 0.52 * k, h: 0.4 * k }; }, id); }, at = (u, v) => [spot.x + spot.w * u, spot.y + spot.h * v];
  await find(); await stroke([at(0.1, 0.3), at(0.9, 0.3)]); const kept = await clog(); assert.ok(kept >= 0.8, `a running fan keeps its dust (${kept})`);
  await p.evaluate((q) => DC.plant.act({ do: 'power', target: q, on: false }), id); await wait(900); await find(); const seen = { ...spot };
  await stroke([at(0.05, 0.2), at(0.7, 0.2), at(0.7, 0.5)]); const half = await clog(); assert.ok(half > 0.2 && half < 0.75, `part of it is gone (${half})`); await wait(200); assert.ok((await p.textContent('#card')).includes(`${Math.round(half * 100)}% clogged`), 'the card agrees'); await shot('dust-half');
  await find(); assert.ok(Math.abs(spot.x - seen.x) + Math.abs(spot.y - seen.y) < 2, 'the view holds still while wiping'); const zig = []; for (let v = 0.04; v <= 1; v += 0.12) zig.push(at(zig.length % 4 < 2 ? 0.02 : 0.98, v), at(zig.length % 4 < 2 ? 0.98 : 0.02, v)); await stroke(zig); await wait(200); assert.ok(await clog() < 0.02, `clean (${await clog()})`); await shot('dust-clean');
  assert.deepEqual(errors, [], name); await p.close();
}
(async () => {
  const b = await chromium.launch(); await Promise.all([play(b, 'desk', { viewport: { width: 1280, height: 800 } }), play(b, 'phone', { viewport: { width: 390, height: 780 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 })]);
  await b.close(); console.log('Lights out and back, and a filter wiped clean, on desktop and phone.');
})().catch((e) => { console.error(e.message); process.exit(1); });

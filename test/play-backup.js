/* Buys backup power in a bare room by tapping, then lives through a power cut. Needs Playwright: node test/play-backup.js [folder for screenshots] */
const { chromium } = require('playwright'), path = require('path'), assert = require('assert');
const out = process.argv[2], url = 'file://' + path.resolve(__dirname, '../index.html');
async function play(b, name, o) {
  const errors = [], p = await (await b.newContext(o)).newPage(); p.setDefaultTimeout(8000); p.on('pageerror', (e) => errors.push(e.message)); await p.goto(url); await p.evaluate(() => localStorage.setItem('coldaisle.mode', 'real')); await p.reload(); await p.waitForTimeout(500);
  const wait = (ms) => p.waitForTimeout(ms), shot = (n) => (out ? p.screenshot({ path: `${out}/${name}-${n}.png` }) : null), st = (f) => p.evaluate(f), tap = async (id) => { const r = await p.evaluate((q) => { const z = DC.screenRect(q); return [z.x + z.w / 2, z.y + z.h / 2]; }, id); await (o.hasTouch ? p.touchscreen.tap(...r) : p.mouse.click(...r)); await wait(350); };
  await st(() => { DC.setRules({ ...DC.rules, startPlant: 'bare', startCash: 24000, faultRate: 0, outages: 0, genFail: 0, offerEvery: 1e6 }); DC.newGame(); const s = DC.state, r = s.racks[0]; for (const k of ['switch', 'compute']) { const d = s.devices.find((x) => x.kind === k); DC.act.mount(d.id, r.id); DC.act.cableUp(d.id); DC.act.power(d.id, true); } for (let i = 0; i < 200; i++) DC.step(0.1); });
  await p.click('[data-dock=power]'); await wait(700); await shot('bare'); const cash = await st(() => DC.state.cash);
  await tap('gen/0'); await shot('place'); assert.equal(await st(() => DC.plant.st.gens[0].state), 'none', 'a look costs nothing'); await tap('button/0'); assert.equal(await st(() => DC.plant.st.gens[0].state), 'idle'); assert.ok(await st(() => DC.state.cash) < cash - 1000); await shot('bought');
  await tap('feed/A'); await shot('feed'); await tap('button/0'); assert.equal(await st(() => DC.plant.st.feeds.A.size), 2); await shot('bigger'); await tap('feed/A');
  await st(() => { DC.plantFaults().find((f) => f.id === 'grid').start('grid', 1); for (let i = 0; i < 700; i++) DC.step(0.1); }); await wait(400); await shot('cut'); assert.equal(await st(() => DC.state.devices.filter((d) => DC.inlets(d).length && d.rack && !DC.running(d)).length), 0, 'a minute without the grid'); assert.equal(await st(() => DC.plant.st.gens[0].state), 'on');
  await st(() => DC.plantFaults().find((f) => f.id === 'grid').stop('grid')); await st(() => DC.save()); await p.reload(); await wait(500); assert.deepEqual(await st(() => [DC.plant.st.gens.map((g) => g.state !== 'none'), DC.plant.st.feeds.A.size]), [[true, false], 2], 'and it is still there after a reload');
  assert.deepEqual(errors, []); console.log(`${name}: backup power works.`);
}
(async () => {
  const b = await chromium.launch(), phone = { hasTouch: true, isMobile: true, deviceScaleFactor: 2 };
  const done = await Promise.allSettled([play(b, 'desk', { viewport: { width: 1360, height: 800 } }), play(b, 'phone', { viewport: { width: 390, height: 780 }, ...phone }), play(b, 'small', { viewport: { width: 320, height: 568 }, ...phone }), play(b, 'side', { viewport: { width: 780, height: 360 }, ...phone })]);
  await b.close(); const bad = done.filter((d) => d.status === 'rejected'); for (const x of bad) console.error(x.reason.message.slice(0, 500), (x.reason.stack.match(/play-backup.js:\d+:\d+/g) || []).join(' ')); process.exit(bad.length ? 1 : 0);
})();

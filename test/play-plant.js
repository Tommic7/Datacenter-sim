/* Breaks things and mends them with a mouse and with touch. Needs Playwright: node test/play-plant.js [folder for screenshots] */
const { chromium } = require('playwright'), path = require('path'), assert = require('assert');
const out = process.argv[2], url = 'file://' + path.resolve(__dirname, '../index.html');
const mid = (r) => [r.x + r.w / 2, r.y + r.h / 2];
async function play(b, name, o, night) {
  const errors = [], p = await (await b.newContext(o)).newPage(); p.on('pageerror', (e) => errors.push(e.message)); await p.goto(url); await p.evaluate(() => localStorage.setItem('coldaisle.mode', 'real')); await p.reload(); /* past the mode picker. Not with addInitScript: on file:// that makes Chromium drop the storage on reload */ await p.waitForTimeout(500);
  const shot = async (n) => { if (out) await p.screenshot({ path: `${out}/${name}-${n}.png` }); }, press = (sel) => (o.hasTouch ? p.tap(sel) : p.click(sel)), wait = (ms) => p.waitForTimeout(ms), at = async (id) => mid(await p.evaluate((q) => DC.screenRect(q), id));
  const cdp = o.hasTouch && await p.context().newCDPSession(p), touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y]) => ({ x, y, id: 0 })) });
  const drag = async (a, z) => { if (cdp) await touch('touchStart', [a]); else { await p.mouse.move(...a); await p.mouse.down(); } for (let i = 1; i <= 12; i++) { const q = [a[0] + (z[0] - a[0]) * i / 12, a[1] + (z[1] - a[1]) * i / 12]; if (cdp) await touch('touchMove', [q]); else await p.mouse.move(...q); await wait(16); } if (cdp) await touch('touchEnd', []); else await p.mouse.up(); await wait(400); };
  const tapAt = async (q) => { if (cdp) { await touch('touchStart', [q]); await touch('touchEnd', []); } else await p.mouse.click(...q); await wait(150); };
  // a room with three racks of running machines
  const id = await p.evaluate((n) => {
    DC.set('night', n); DC.setRules({ faultRate: 0, outages: 0, offerEvery: 1e6 }); const r = DC.state.racks[0], s = DC.state; const sw = s.devices.find((d) => d.kind === 'switch'), one = s.devices.find((d) => d.kind === 'compute'); DC.act.mount(sw.id, r.id); DC.act.mount(one.id, r.id); s.cash = 9e4;
    const fill = (rack, kinds) => kinds.forEach(([k, slot]) => DC.place.device(k, { rack: rack.id, slot })); fill(r, [['storage', 5], ['gpu', 8], ['gpu', 11], ['gpu', 14]]); const r2 = DC.place.rack(3.9, 2.1, 'down', 24), r3 = DC.place.rack(2.1, 2.1, 'down', 24); for (const x of [r2, r3]) fill(x, [['compute', 1], ['compute', 2], ['compute', 3], ['storage', 5]]); s.vents['4,6'] = 1; s.vents['7,6'] = 1;
    for (const d of s.devices.filter((x) => DC.inlets(x).length)) { DC.act.cableUp(d.id); DC.act.power(d.id, true); } for (let i = 0; i < 300; i++) DC.step(0.1); return { server: one.id, rack: r.id };
  }, !!night);
  assert.equal(await p.evaluate(() => DC.state.devices.filter((d) => DC.inlets(d).length && !DC.running(d)).length), 0, 'everything runs');
  // a disk fails: the hint leads to the opened server, and a drag takes it out and another puts a new one in
  await p.evaluate((q) => PLANT.faults.get('disk').start(DC.plant.st, DC.plant.room(), q, 1, 3), id.server); await p.waitForTimeout(900); await shot('hint'); await press('#hint button'); await wait(900); await shot('lid'); assert.equal(await p.evaluate(() => DC.view.name), 'service');
  await drag(await at('disk/3'), await at('bin/0')); const s = () => p.evaluate((q) => PLANT.unit(DC.plant.st, q).parts.disk[3].s, id.server); assert.equal(await s(), 'empty', 'dragged out'); await drag(await at('spare/disk'), await at('disk/3')); assert.equal(await s(), 'new', 'dragged in'); await shot('rebuild');
  // memory needs the power off, and the game says so; then a press swaps a part
  await drag(await at('dimm/1'), await at('bin/0')); assert.match(await p.textContent('#say'), /Switch it off first/); await tapAt(await at('fan/2')); await press('[data-tool=swap]'); assert.match(await p.textContent('#say'), /swapped/i); await press('[data-tool=spares]'); await wait(300); await shot('spares'); await press('[data-act=part-psu]'); await press('#sheet .x');
  await press('[data-tool=lid]'); await wait(800); await shot('card'); assert.equal(await p.evaluate(() => DC.view.name), 'rack');
  // power cut, then a breaker by hand
  await p.evaluate(() => PLANT.faults.get('grid').start(DC.plant.st, DC.plant.room())); await wait(500); await p.evaluate(() => DC.select(null)); await press('[data-dock=power]'); await wait(900); await shot('blackout'); await p.waitForFunction(() => DC.plant.st.gens.some((g) => g.state === 'on'), null, { timeout: 15000 }); await wait(500); await shot('generators');
  await p.evaluate(() => PLANT.faults.get('grid').stop(DC.plant.st, DC.plant.room())); await tapAt(await at(`breaker/${id.rack}/A`)); assert.equal(await p.evaluate((r) => !!DC.strip(r, 'A').tripped, id.rack), true, 'breaker opened by hand'); await wait(500); await shot('breaker'); await p.evaluate((r) => { DC.plant.st.racks[r].feeds.A.g[0].h = 0.2; }, id.rack); await tapAt(await at(`breaker/${id.rack}/A`)); assert.equal(await p.evaluate((r) => !!DC.strip(r, 'A').tripped, id.rack), false, 'and closed');
  // an air handler stops
  await p.evaluate(() => PLANT.faults.get('cooler-fan').start(DC.plant.st, DC.plant.room(), 'c1')); await wait(700); await press('#hint button'); await wait(900); await press('[data-act=power]'); await wait(200); await press('[data-act=repair-cooler]'); await wait(200); await shot('cooler'); await press('[data-act=power]'); assert.equal(await p.evaluate(() => DC.plant.st.coolers.c1.fan || DC.plant.st.coolers.c1.off), false); await p.evaluate(() => { for (let i = 0; i < 900; i++) DC.step(0.1); });
  // easy mode mends a machine with one press
  await p.evaluate((q) => { DC.setRules({ ...DC.rules, oneStep: true }); PLANT.faults.get('fan').start(DC.plant.st, DC.plant.room(), q); DC.focus(q); }, id.server); await wait(1100); await p.evaluate(() => DC.refresh()); await wait(100); await shot('easy'); await press('[data-act=fix]'); assert.equal(await p.evaluate((q) => PLANT.unit(DC.plant.st, q).parts.fan.every((f) => f.s === 'ok'), id.server), true, 'fixed'); await p.evaluate(() => DC.go('room', {}));
  await p.evaluate(() => DC.select(null)); await press('[data-tool=air]'); await wait(2500); await shot('air'); await p.evaluate((r) => DC.select(r), id.rack); await wait(600); await shot('rack-card');
  assert.ok(await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth), 'nothing sticks out sideways'); const ms = await p.evaluate(() => { const t = performance.now(); for (let i = 0; i < 60; i++) DC.step(0.016); return (performance.now() - t) / 60; });
  await p.evaluate(() => { DC.save(); }); await p.reload(); await wait(500); assert.equal(await p.evaluate((q) => PLANT.unit(DC.plant.st, q).parts.fan[2].s, id.server), 'ok', 'survives a reload'); assert.deepEqual(errors, [], name); console.log(`${name}: fine, ${ms.toFixed(1)} ms of rules a frame`);
}
(async () => {
  const b = await chromium.launch(), phone = { hasTouch: true, isMobile: true, deviceScaleFactor: 2 };
  const done = await Promise.allSettled([play(b, 'desk', { viewport: { width: 1360, height: 800 } }), play(b, 'phone', { viewport: { width: 390, height: 780 }, ...phone }), play(b, 'side', { viewport: { width: 780, height: 360 }, ...phone }, true)]);
  await b.close(); const bad = done.filter((d) => d.status === 'rejected'); for (const x of bad) console.error(x.reason.message.slice(0, 700), (x.reason.stack.match(/play-plant.js:\d+:\d+/g) || []).join(' ')); process.exit(bad.length ? 1 : 0);
})();

/* Does the whole tutorial by hand on a desktop, a phone and a small phone, then tries both modes.
   Needs Playwright: node test/play-tutorial.js [folder for screenshots] [only sizes starting with this] */
const { chromium } = require('playwright'), path = require('path'), assert = require('assert');
const out = process.argv[2], url = 'file://' + path.resolve(__dirname, '../index.html');
const SIZES = { desk: { viewport: { width: 1360, height: 800 } }, phone: { viewport: { width: 375, height: 667 }, hasTouch: true, isMobile: true }, small: { viewport: { width: 320, height: 568 }, hasTouch: true, isMobile: true } };
for (const [w, h] of [[780, 360], [667, 375], [568, 320]]) SIZES['side' + w] = { viewport: { width: w, height: h }, hasTouch: true, isMobile: true };
async function play(b, name, size) {
  const p = await (await b.newContext(size)).newPage(), errors = [], { width, height } = size.viewport; p.setDefaultTimeout(5000); p.on('pageerror', (e) => errors.push(e.message));
  const shot = (n) => (out ? p.screenshot({ path: `${out}/${name}-${n}.png` }) : null), tap = (x, y) => (size.hasTouch ? p.touchscreen.tap(x, y) : p.mouse.click(x, y));
  const drag = async (a, z) => { await p.mouse.move(...a); await p.mouse.down(); await p.mouse.move((a[0] + z[0]) / 2, (a[1] + z[1]) / 2, { steps: 6 }); await p.mouse.move(...z, { steps: 6 }); await p.mouse.up(); };
  await p.goto(url); await p.waitForTimeout(700); assert.ok(await p.isVisible('#pick'), 'a new player is asked how to play'); await shot('pick'); await p.click('#pick [data-act=tutorial]'); await p.waitForTimeout(600);
  const settled = () => p.waitForFunction(() => { // the view glides to the next target, slowly on a busy computer
    const e = document.querySelector('.coach-hit') || document.querySelector('.coach-ring:not([hidden])'), v = DC.view, q = e && e.getBoundingClientRect(), now = [COACH.i, v.x, v.y, v.s, q && q.x, q && q.y].map((n) => Math.round(n * 10)).join(), same = window.lastLook === now; window.lastLook = now;
    return same && (!q || (q.x + q.width / 2 > 0 && q.x + q.width / 2 < innerWidth && q.y + q.height / 2 > 0 && q.y + q.height / 2 < innerHeight)); }, null, { polling: 200, timeout: 20000 });
  const seen = {};
  for (let n = 0; n < 45; n++) { // press whatever the tutorial points at
    await settled();
    const s = await p.evaluate(() => {
      if (!COACH.on) return null; const h = document.querySelector('.coach-hit'), r = document.querySelector('.coach-ring'), e = h || (r.hidden ? null : r), q = e && e.getBoundingClientRect(), mid = (id) => { const z = DC.screenRect(id); return [z.x + z.w / 2, z.y + z.h / 2]; };
      const failed = document.querySelector('#coach b').textContent.startsWith('Feed A'), sw = DC.state.devices.find((d) => d.kind === 'switch'), B = DC.state.devices.find((d) => d.side === 'B'), from = failed && DC.inlets(sw)[0].from, onA = from && DC.owner(from).side === 'A';
      return { i: COACH.i, last: COACH.i === COACH.count - 1, at: q && [q.x + q.width / 2, q.y + q.height / 2], drag: onA && innerWidth > 1000 ? [mid(from), mid(DC.kind(B).ports.map((x) => `${B.id}:${x.id}`).find((x) => !DC.cableAt(x)))] : null };
    });
    assert.ok(s, 'the tutorial does not end by itself'); if (!seen[s.i]) await shot('step' + String(s.i).padStart(2, '0')); seen[s.i] = (seen[s.i] || 0) + 1; assert.ok(seen[s.i] < 7, `${name}: stuck at step ${s.i}, ${JSON.stringify(s)}`);
    if (s.last) { await p.click('[data-act=coach-next]'); break; } if (s.i === 0) { if (size.hasTouch) await p.click('[data-act=coach-help]'); else await drag([width * 0.75, height * 0.4], [width * 0.75 - 60, height * 0.4 + 30]); } else if (s.drag) await drag(...s.drag); else if (s.at) await tap(...s.at); else await p.waitForFunction((i) => COACH.i !== i || document.querySelector('.coach-hit') || !document.querySelector('.coach-ring').hidden, s.i, { timeout: 30000 }); // nothing to press while a machine starts
    await p.waitForTimeout(650);
  }
  await p.waitForTimeout(300); assert.ok(await p.isVisible('#pick'), 'the picker comes back at the end');
  await p.click('[data-mode=easy]'); await p.waitForTimeout(500); assert.equal(await p.evaluate(() => DC.state.cables.length), 0, 'the tutorial left the real game alone');
  const fit = () => p.evaluate(() => { for (const k of ['switch', 'compute']) DC.act.mount(DC.state.devices.find((d) => d.kind === k).id, DC.state.racks[0].id); });
  const online = () => p.evaluate(() => DC.online(DC.state.devices.find((d) => d.kind === 'compute')));
  await fit(); await p.waitForFunction(() => DC.online(DC.state.devices.find((d) => d.kind === 'compute')), null, { timeout: 30000 }); await p.waitForTimeout(500); // easy: fitting is enough
  await shot('easy');
  await p.evaluate(() => MODE.pick()); await p.click('[data-mode=real]'); await p.waitForTimeout(400); await fit(); assert.equal(await online(), false); assert.equal(await p.evaluate(() => DC.state.cables.length), 0, 'realistic: still needs cables');
  await p.evaluate(() => DC.focus(DC.state.devices.find((d) => d.kind === 'compute').id)); await p.waitForTimeout(500); await p.click('[data-act=technician]'); await p.waitForTimeout(2300); assert.equal(await p.evaluate(() => DC.state.cables.length), 3, 'the technician ran three cables'); await shot('real');
  await p.reload(); await p.waitForTimeout(600); assert.equal(await p.isVisible('#pick'), false); assert.equal(await p.evaluate(() => MODE.id + DC.state.cables.length), 'real3', 'mode and save survive a reload');
  assert.deepEqual(errors, []); console.log(`${name}: tutorial and both modes work.`);
}
(async () => { const b = await chromium.launch(), only = process.argv[3], all = Object.entries(SIZES).filter(([n]) => !only || n.startsWith(only)); for (let i = 0; i < all.length; i += 3) await Promise.all(all.slice(i, i + 3).map(([n, s]) => play(b, n, s))); await b.close(); })().catch((e) => { console.error(e.message); process.exit(1); });

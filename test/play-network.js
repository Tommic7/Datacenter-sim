/* Builds a network, breaks it and fixes it, all through the page. Needs Playwright: node test/play-network.js [folder for screenshots] */
const { chromium } = require('playwright'), path = require('path'), assert = require('assert');
const out = process.argv[2], url = 'file://' + path.resolve(__dirname, '../index.html');
const play = async (b, name, o) => {
  const errors = [], p = await (await b.newContext(o)).newPage(); p.on('pageerror', (e) => errors.push(e.message)); await p.goto(url); await p.evaluate(() => { localStorage['coldaisle.mode'] = 'real'; }); await p.reload(); // skip the question about modes. Not an init script: on an emulated phone that empties the storage on reload
  await p.waitForTimeout(600);
  const rest = (n = 350) => p.waitForTimeout(n), shot = async (n) => out && p.screenshot({ path: `${out}/${name}-${n}.png` }), dev = (kind, n = 0) => p.evaluate(([k, i]) => DC.state.devices.filter((d) => d.kind === k)[i].id, [kind, n]);
  const mid = (id) => p.evaluate((q) => { const r = DC.screenRect(q); return [r.x + r.w / 2, r.y + r.h / 2]; }, id), tap = async (id) => { const a = await mid(id); if (o.hasTouch) await p.touchscreen.tap(...a); else await p.mouse.click(...a); await rest(500); };
  const cable = (id) => p.evaluate((i) => DC.act.cableUp(i), id); // some modes have no button for this
  const fit = async () => { // then let the clock run until everything has started
    let id; while ((id = await p.evaluate(() => { const d = DC.loose()[0]; if (d) DC.focus(d.id); return d && d.id; }))) { await rest(500); await p.click('[data-act=mount]'); await rest(); await cable(id); await rest(); await p.evaluate((i) => { if (!DC.device(i).on) DC.act.power(i, true); }, id); }
    await p.click('[data-speed="8"]'); await p.waitForFunction(() => DC.state.devices.every((d) => !DC.kind(d).max || d.floor || DC.running(d))); await p.click('[data-speed="0"]');
  };
  const reaches = (id, to = 'internet') => p.evaluate(([a, z]) => DC.net.ping(a, z).ok, [id, to]), verdict = () => p.textContent('.verdict');

  /* build */
  await fit(); const a = await dev('compute'); assert.ok(await reaches(a), 'the first server is online without any settings');
  await p.click('[data-dock=shop]'); for (const k of ['router', 'poe', 'ap', 'compute']) await p.click(`[data-act=order-${k}]`); await p.keyboard.press('Escape'); await p.click('[data-speed="8"]'); await p.waitForFunction(() => !DC.state.orders.length); await p.click('[data-speed="0"]'); await fit();
  await p.click('[data-dock=network]'); await rest(700); await p.click('[data-tool=net-plan]'); await rest(500); const ap = await dev('ap'); await tap(ap); await cable(ap); await rest(700); await shot('waves');
  for (const id of [a, await dev('compute', 1), 'w1', 'w2', 'w3']) assert.ok(await reaches(id), id + ' is online'); assert.equal(await reaches('w4'), false, 'the door sensor only speaks 2.4 GHz');
  await p.click('button:has-text("2.4 GHz")'); await rest(); assert.ok(await reaches('w4'), 'and joins once the access point does too');
  if (!o.hasTouch) { const m = await mid(ap); await p.mouse.move(...m); await p.mouse.down(); await p.mouse.move(m[0] - 60, m[1] - 90, { steps: 6 }); await p.mouse.up(); assert.ok(await p.evaluate((i) => DC.device(i).floor.x < 5.5, ap), 'access points can be dragged'); await p.click('[data-tool=net-cover]'); await rest(); await shot('coverage'); await p.click('[data-tool=net-cover]'); }
  await p.evaluate(() => DC.select(null)); await rest(); await p.click('[data-tool=net-map]'); await rest(700); await shot('map');

  /* break an address by hand, read why, and fix it */
  await p.evaluate((i) => DC.select(i), a); await rest(600); await p.click('summary:has-text("Address")'); await p.click('button:has-text("Fixed")'); await rest(); await p.fill('[data-f$=gw]', '10.0.10.200'); await p.click('[data-act=save-address]'); await rest();
  assert.equal(await reaches(a), false); await p.click('[data-act=test]'); await rest(1500); assert.match(await verdict(), /Nothing answers at .*gateway/); await shot('broken');
  await p.click('[data-act=follow]'); await rest(500); assert.match(await p.textContent('#card'), /gateway, 10\.0\.10\.200/); await p.click('[data-act=ride-next]'); await rest(1400); assert.match(await p.textContent('#card'), /who has 10\.0\.10\.200[^]*This is where it ends/); await shot('ride'); await p.click('[data-act=ride-fix]'); await rest(600); assert.equal(await p.evaluate(() => DC.net.scene.ride), null);
  await p.fill('[data-f$=gw]', '10.0.10.1'); await p.click('[data-act=save-address]'); await rest(); await p.click('[data-act=test]'); await rest(); assert.match(await verdict(), /Reached the internet/);

  /* a pulled cable */
  await p.evaluate(() => DC.select(null)); const poe = await dev('poe'); await p.evaluate((i) => DC.select(i), poe); await rest(600); await p.click('.netports li:has-text("Router 1") .x'); await rest(); assert.equal(await reaches('w1'), false); await cable(poe); await rest(); assert.ok(await reaches('w1'));

  /* a ring of cables: harmless with loop protection, a flood without */
  await p.evaluate(() => DC.select(null)); await rest(); const sw = await dev('switch'), extra = await p.evaluate(([x, y]) => DC.act.connect(x + ':p20', y + ':p15').cable.id, [sw, poe]); assert.ok(await reaches(a)); await p.click('[data-tool=net-nets]'); await p.click('label:has-text("Loop protection")'); await p.keyboard.press('Escape'); await rest(1500); assert.equal(await reaches(a), false); await shot('storm');
  await p.click('#hint button'); await rest(600); await p.click('button:has-text("Unplug")'); await rest(); assert.equal(await p.evaluate((i) => !!DC.cable(i), extra), false); assert.ok(await reaches(a)); await p.evaluate(() => DC.net.setGuard(true));

  /* a network of its own, a second cable, and a digger in the street */
  await p.click('[data-dock=shop]'); for (const k of ['switch', 'line2']) await p.click(`[data-act=order-${k}]`); await p.keyboard.press('Escape'); await p.click('[data-speed="8"]'); await p.waitForFunction(() => !DC.state.orders.length); await p.click('[data-speed="0"]'); await fit(); await p.click('[data-dock=network]'); await rest(500);
  await p.evaluate((i) => DC.select(i), a); await rest(600); await p.selectOption('[aria-label="Lives in network"]', 'new'); await p.fill('[data-f$=lan]', 'Bakery'); await p.click('[data-act=make-net]'); await rest(); assert.ok(await p.evaluate((i) => DC.net.link(i).vlan > 30, a)); assert.ok(await reaches(a));
  await p.click('[data-act=second]'); await rest(); assert.equal(await p.evaluate((i) => DC.net.link(i).switches.length, a), 2); await p.evaluate((i) => DC.act.power(i, false), sw); await rest(); assert.ok(await reaches(a), 'a dead switch does no harm'); await p.evaluate((i) => DC.act.power(i, true), sw);
  await p.evaluate(() => { DC.select(null); DC.plantFaults().find((f) => f.id === 'line').start(DC.plantTargets('line')[0].id); }); await rest(700); assert.ok(await reaches(a), 'the second line takes over'); await shot('digger'); await p.evaluate(() => DC.plantFaults().find((f) => f.id === 'line').start(DC.plantTargets('line')[1].id)); await rest(); assert.equal(await reaches(a), false); assert.match(await p.textContent('#hint'), /digger/); await p.click('[data-speed="8"]'); await p.waitForFunction(() => !DC.net.lines().some((l) => l.cut) && DC.state.devices.every((d) => !DC.kind(d).max || d.floor || DC.running(d))); await p.click('[data-speed="0"]'); assert.ok(await reaches(a));

  /* a real message */
  await p.evaluate((i) => DC.select(i), a); await rest(600); await p.click('summary:has-text("Send a message")'); await p.selectOption('select[aria-label="Send to"]', 'w1'); await p.fill('textarea', 'Lights are on 💡'); await p.click('[data-act=send]'); await p.waitForFunction(() => DC.traffic.has('w1').length); assert.equal(await p.evaluate(() => DC.net.text(DC.traffic.has('w1')[0].bytes)), 'Lights are on 💡');

  /* practice faults, and saving */
  await p.evaluate(() => DC.select(null)); await rest(); await p.click('[data-tool=net-check]'); await p.click('[data-act=break]'); await rest(500); assert.ok(await p.evaluate(() => DC.net.cfg.fault)); await p.click('#hint button'); await rest(); await p.click('button:has-text("Put everything back")'); await rest(); assert.ok(await reaches(a)); assert.ok(await reaches('w1')); await p.keyboard.press('Escape');
  await p.evaluate(() => DC.save()); await p.reload(); await rest(700); assert.ok(await reaches('w1'), 'still works after a reload'); assert.equal(await p.evaluate(() => document.documentElement.scrollWidth - innerWidth), 0);
  assert.deepEqual(errors, []);
};
(async () => {
  const b = await chromium.launch(); try { await Promise.all([play(b, 'desk', { viewport: { width: 1360, height: 860 } }), play(b, 'phone', { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true }), play(b, 'small', { viewport: { width: 360, height: 640 }, hasTouch: true, isMobile: true })]); console.log('Built, broke and fixed a network on desktop and phones.'); } finally { await b.close(); }
})().catch((e) => { console.error(e); process.exit(1); });

/* Plays the first morning with a real mouse and with touch. Needs Playwright: node test/play.js [folder for screenshots] */
const { chromium } = require('playwright'), path = require('path'), assert = require('assert');
const out = process.argv[2], url = 'file://' + path.resolve(__dirname, '../index.html');
(async () => {
  const b = await chromium.launch(), errors = [];
  const open = async (o) => { const p = await (await b.newContext(o)).newPage(); p.on('pageerror', (e) => errors.push(e.message)); await p.goto(url); await p.evaluate(() => localStorage.setItem('coldaisle.mode', 'real')); await p.reload(); await p.evaluate(() => DC.setRules({})); /* past the mode picker, with the plain rules */ await p.waitForTimeout(1500); return p; };
  const mid = (p, id) => p.evaluate((q) => { const r = DC.screenRect(q); return [r.x + r.w / 2, r.y + r.h / 2]; }, id);
  const ids = (p) => p.evaluate(() => Object.fromEntries(DC.state.devices.map((d) => [d.kind + (d.side || ''), d.id])));
  const shot = async (p, n) => out && p.screenshot({ path: `${out}/${n}.png` });
  const drag = async (p, a, z) => { await p.mouse.move(...a); await p.mouse.down(); await p.mouse.move((a[0] + z[0]) / 2, (a[1] + z[1]) / 2, { steps: 8 }); await p.mouse.move(...z, { steps: 8 }); await p.waitForTimeout(60); await p.mouse.up(); await p.waitForTimeout(500); };

  const up = (p, id) => p.waitForFunction((q) => DC.online(DC.device(q)), id, { timeout: 30000 }); // machines take a moment to boot

  { // desktop, everything by hand
    const p = await open({ viewport: { width: 1360, height: 800 } }), d = await ids(p);
    const slot = (s) => p.evaluate((n) => { const r = DC.screenRect(DC.state.racks[0].id), v = DC.view; return [(DC.W / 2 - v.x) * v.s, ((n + 0.5) * DC.U - v.y) * v.s]; }, s);
    await drag(p, await mid(p, d.switch), await slot(1)); await p.evaluate(() => { DC.select(null); DC.fit(); }); await p.waitForTimeout(700); await drag(p, await mid(p, d.compute), await slot(2));
    assert.deepEqual(await p.evaluate(() => DC.inRack(DC.state.racks[0].id).map((x) => x.slot).sort()), [0, 1, 2], 'both machines dragged into the rack');
    await p.evaluate(() => { DC.select(null); DC.fit({ x: -130, y: -20, w: 760, h: 420 }); }); await p.waitForTimeout(900);
    for (const [x, y] of [[`${d.switch}:psu1`, `${d.stripA}:o1`], [`${d.compute}:psu1`, `${d.stripA}:o2`], [`${d.stripB}:o1`, `${d.compute}:psu2`], [`${d.switch}:up1`, `${d.carrier}:line1`], [`${d.compute}:eth1`, `${d.switch}:p1`]]) await drag(p, await mid(p, x), await mid(p, y));
    assert.equal(await p.evaluate(() => DC.state.cables.length), 5, 'five cables dragged'); await shot(p, 'desk-cabled');
    const a = await mid(p, `${d.compute}:eth1`); await drag(p, a, [a[0] + 60, a[1] + 130]); assert.equal(await p.evaluate(() => DC.state.cables.length), 4, 'a pulled plug comes out'); await p.keyboard.press('Control+z'); assert.equal(await p.evaluate(() => DC.state.cables.length), 5, 'undo puts it back');
    for (const k of ['switch', 'compute']) { await p.evaluate((q) => DC.focus(q), d[k]); await p.waitForTimeout(700); await p.click('[data-act=power]'); }
    await up(p, d.compute); assert.ok(await p.evaluate((q) => DC.online(DC.device(q)), d.compute), 'online'); await p.click('[data-dock=customers]'); await p.click('[data-act=accept]'); await shot(p, 'desk-customer');
    const cash = await p.evaluate(() => DC.state.cash); await p.waitForTimeout(1500); assert.ok(await p.evaluate(() => DC.state.cash) > cash, 'money comes in');
    await p.click('[data-dock=shop]'); await p.click('[data-act=rack-24]'); await p.waitForTimeout(700); await shot(p, 'desk-place'); await p.click('[data-act=confirm]'); assert.equal(await p.evaluate(() => DC.state.racks.length), 2, 'second rack placed');
    await p.click('[data-act=open]'); await p.click('[data-dock=shop]'); await p.click('[data-act=order-storage]'); await p.keyboard.press('Escape'); await p.waitForTimeout(8000); await p.evaluate(() => { const s = DC.loose()[0]; DC.focus(s.id); }); await p.waitForTimeout(400); await p.click('[data-act=mount]'); await p.waitForTimeout(500); await p.click('[data-act=cable]'); await p.waitForTimeout(900); await shot(p, 'desk-second');
    await p.evaluate(() => { DC.select(null); DC.go('rack', { rack: DC.state.racks[0].id }); DC.fit(); }); await p.click('[data-tool=tidy]'); await p.waitForTimeout(700); await shot(p, 'desk-tidy'); await p.click('[data-tool=flip]'); await p.waitForTimeout(900); await shot(p, 'desk-front');
    const was = await p.evaluate(() => { DC.save(); return DC.state.cables.length; }); await p.reload(); await p.waitForTimeout(800); assert.equal(await p.evaluate(() => DC.state.cables.length), was, 'survives a reload');
    await p.evaluate(() => DC.set('night', true)); await p.waitForTimeout(400); await shot(p, 'desk-night');
  }
  { // phone, buttons and touch
    const p = await open({ viewport: { width: 390, height: 780 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 }), d = await ids(p), cdp = await p.context().newCDPSession(p);
    for (const k of ['switch', 'compute']) { await p.tap('#hint button'); await p.waitForTimeout(900); await p.tap('[data-act=mount]'); await p.waitForTimeout(900); if (k === 'switch') { await p.tap('[data-act=cable]'); await p.waitForTimeout(300); await p.tap('[data-act=power]'); await p.waitForTimeout(300); await p.evaluate(() => DC.select(null)); await p.waitForTimeout(300); } }
    const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y], id) => ({ x, y, id })) });
    const swipe = async (a, z) => { await touch('touchStart', [a]); for (let i = 1; i <= 12; i++) { await touch('touchMove', [[a[0] + (z[0] - a[0]) * i / 12, a[1] + (z[1] - a[1]) * i / 12]]); await p.waitForTimeout(16); } await touch('touchEnd', []); await p.waitForTimeout(500); };
    await swipe(await mid(p, `${d.compute}:eth1`), await mid(p, `${d.switch}:p5`)); assert.equal(await p.evaluate((q) => (DC.cableAt(q) || {}).b, `${d.compute}:eth1`), `${d.switch}:p5`, 'cable dragged by finger'); await shot(p, 'phone-cable');
    await p.tap('[data-act=cable]'); await p.waitForTimeout(300); await p.tap('[data-act=power]'); await up(p, d.compute); assert.ok(await p.evaluate((q) => DC.online(DC.device(q)), d.compute), 'online on the phone');
    const s0 = await p.evaluate(() => DC.view.s); await touch('touchStart', [[150, 250], [240, 250]]); for (let i = 1; i < 10; i++) await touch('touchMove', [[150 + i * 5, 250], [240 - i * 3, 250]]); await touch('touchEnd', []); assert.ok(await p.evaluate(() => DC.view.s) < s0, 'pinch zooms out');
    await p.tap('[data-dock=customers]'); await p.waitForTimeout(300); await shot(p, 'phone-customers'); await p.tap('[data-act=accept]'); await p.waitForTimeout(200);
    const wide = await p.evaluate(() => document.documentElement.scrollWidth); assert.ok(wide <= 390, 'nothing sticks out sideways');
  }
  await b.close(); assert.deepEqual(errors, []); console.log('Played the first morning on desktop and phone.');
})().catch((e) => { console.error(e.message); process.exit(1); });

/* Plays sandbox mode in Chromium: events, layouts, the Lab, undo and reload, at three screen sizes. Run: node test/play-sandbox.js */
const { chromium } = require('playwright'), PAGE = 'file://' + require('path').join(__dirname, '../index.html');
let bad = 0; const ok = (c, m) => { if (!c) { bad++; console.log('FAIL', m); } else n++; }; let n = 0;
(async () => { const b = await chromium.launch(); await Promise.all([['desk', { viewport: { width: 1280, height: 760 } }], ['phone', { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true }], ['small', { viewport: { width: 340, height: 600 }, hasTouch: true, isMobile: true, colorScheme: 'dark' }]].map(async ([d, o]) => { try {
  const c = await b.newContext(o), p = await c.newPage(); p.setDefaultTimeout(4000); p.on('pageerror', e => ok(0, d + ' ERR ' + e.stack.slice(0, 300))); await p.goto(PAGE);
  const J = (f, a) => p.evaluate(`(${f})(${JSON.stringify(a ?? null)})`), act = (x) => p.click(`[data-act="${x}"]`), dock = (x) => p.click(`[data-dock="${x}"]`), w = (t) => p.waitForTimeout(t);
  ok(!await p.isVisible('[data-dock=sandbox]'), d + ' hidden in normal mode');
  const picker = await J('()=>typeof MODE!=="undefined"'); if (picker) { await w(200); await p.click('[data-mode=sandbox]'); } else { await p.click('[aria-label=Settings]'); await act('sandbox'); } await w(500); ok(await J('()=>DC.sandbox.on&&DC.state.cables.length>8'), d + ' starts with running rack');
  const online = () => J('()=>DC.state.devices.filter(x=>DC.kind(x).max&&DC.online(x)).length'); ok(await online() === 5, d + ' all online ' + await online());
  // events
  await dock('sandbox'); await w(200); await act('event-feed'); await p.selectOption('.sand-opts select', 'A'); await p.click('text="15 s"'); await w(100); await act('trigger'); await w(200); ok(!await J('()=>DC.state.feeds.A.up'), d + ' feed down');
  await J('()=>{DC.state.speed=8}'); await w(3200); ok(await J('()=>DC.state.feeds.A.up'), d + ' feed back'); await dock('sandbox'); await w(100); ok(/went down|Nothing went down/.test(await p.textContent('#sheet')), d + ' report');
  await act('tab-rules'); await act('tab-layouts'); await p.fill('[aria-label="Layout name"]', 'Mine'); await p.click('text="Save"'); await w(100);
  await p.click('.sand-row:has-text("Three busy racks")'); await w(500); ok(await J('()=>DC.state.racks.length===3'), d + ' three racks'); ok(await online() >= 27, d + ' busy online ' + await online()); await J('()=>{DC.state.speed=3}'); await w(500);
  await p.click('#undo'); await w(100); ok(await J('()=>DC.state.racks.length===1'), d + ' undo layout');
  const code = await J('async()=>SandboxCore.encode("X",DC.serialise())'); await dock('sandbox'); await p.fill('[aria-label="Layout code"]', code); await p.click('text="Open"'); await w(300); ok(await online() === 5, d + ' code round trip');
  const evil = await J('async()=>{const s=DC.serialise();s.devices[0].kind="constructor";return SandboxCore.encode("X",s)}'); await dock('sandbox'); await p.fill('[aria-label="Layout code"]', evil); await p.click('text="Open"'); await w(200); ok(/doesn’t fit/.test(await p.textContent('#say')), d + ' evil refused'); await J('()=>DC.openSheet(null)');
  // lab
  await J('()=>{DC.state.speed=1}'); await dock('lab'); await w(700); await p.click('[data-tool=gadget]'); await w(200); await act('gadget-note'); await w(400);
  await J('()=>DC.select(null)'); await w(200); await p.click('[data-tool=gadget]'); await act('gadget-screen'); await J('()=>DC.select(null)'); await w(500);
  const at = (i) => J('(i)=>{const g=DC.lab.all()[i],v=DC.view;return [(g.x-v.x)*v.s,(g.y-v.y)*v.s]}', i), tap = (q) => o.hasTouch ? p.touchscreen.tap(...q) : p.mouse.click(...q);
  await tap(await at(0)); await w(400); ok(await p.isVisible('#card h2:text-is("Note")'), d + ' tap selects'); await act('lab-connect'); await w(500); await tap(await at(1)); await w(200); ok(await J('()=>DC.lab.wires.length===1'), d + ' connect');
  await p.fill('#card textarea', 'typed <b>'); await act('lab-act'); await w(900); ok(await J('()=>Lab.read(DC.lab.all()[1].s.show||Lab.text(""))==="typed <b>"'), d + ' message');
  await J('()=>DC.select(null)'); await w(500); const a = await at(1), was = await J('()=>DC.lab.all()[1].y'); await p.mouse.move(...a); await p.mouse.down(); await p.mouse.move(a[0], a[1] + 50, { steps: 6 }); await p.mouse.up(); const now = await J('()=>DC.lab.all()[1].y'); ok(now > was + .2, d + ' drag'); await p.click('#undo'); await w(60); ok(Math.abs(await J('()=>DC.lab.all()[1].y') - was) < .02, d + ' undo drag'); await p.click('#undo'); await w(50); await p.click('#undo'); await w(50); ok(await J('()=>DC.lab.wires.length===0&&DC.lab.all().length===2'), d + ' undo wire');
  await p.click('[data-tool=gadget]'); await act('try-picture'); await w(500); await act('lab-act'); await w(1300); await J('()=>{const L=DC.lab,r=L.all()[2];L.move(r,5.3,1.9);L.act(L.all()[0])}'); await w(2400); await J('()=>DC.labView.select({g:DC.lab.all()[2]})'); await w(500);
  await p.click('[aria-label=Close]'); await p.click('[data-tool=gadget]'); await act('try-robot'); await w(1200); await J('()=>DC.select(null)'); await w(600);
  await p.reload(); await w(500); ok(await J('()=>DC.sandbox.on&&DC.lab.all().length===6&&DC.state.feeds.A.up'), d + ' survives reload'); await dock('lab'); await w(300);
  const fps = await p.evaluate(() => new Promise(r => { let n = 0, t = performance.now(); (function f() { n++; performance.now() - t < 800 ? requestAnimationFrame(f) : r(n / .8); })(); }));
  ok(await J('()=>document.documentElement.scrollWidth<=innerWidth'), d + ' no sideways scroll');
  await p.click('[aria-label=Settings]'); if (picker) { await act('mode'); await p.click('[data-mode=real]'); } else await act('sandbox'); await w(300); ok(await J('()=>!DC.sandbox.on&&DC.rules.money&&!DC.scenes.lab&&DC.lab.all().length===0&&DC.state.cables.length===0'), d + ' leave restores normal game'); console.log(d, 'done, fps', Math.round(fps));
 } catch (e) { ok(0, d + ' ' + e.message.slice(0, 400)); } })); console.log(n, 'ok'); await b.close(); process.exit(bad ? 1 : 0); })();

/* The room itself: how big it is, which air handlers stand where, and how cold it is kept. Rules only; src/space-ui.js has the controls.
     DC.space -> { w, h, set, coolers }      DC.act.resizeRoom(w, h)  buyCooler(x, y)  moveCooler(id, x, y)  sellCooler(id)  coolTo(degrees)
   Emits 'space' after any change, also when a save is opened. 'walls' ({ dx, dy }) goes out first when a wall really moves. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state, R = DC.ROOM, G = DC.plant, T = R.tile, SIZE = G.size, no = (why) => ({ ok: false, why }), near = (a, b) => Math.abs(a - b) < 1e-6;
  const BASE = { w: R.w, h: R.h }, MAX = { w: 14.4, h: 9 }, HOME = G.coolers.map((c) => ({ ...c }));
  const PRICE = { metre: 450, cooler: 6500 }, SET = { min: 18, max: 30, at: 22 }; // GUESS: euro per square metre, and per air handler
  let sp = null;
  const fresh = () => ({ w: BASE.w, h: BASE.h, set: SET.at, coolers: HOME.slice(0, DC.rules.startCoolers ?? 2).map((c) => ({ ...c })) });
  let kept = []; // the floor under the air handlers, where no rack fits
  const apply = () => { R.w = sp.w; R.h = sp.h; G.coolers.splice(0, G.coolers.length, ...sp.coolers); const all = DC.reserved(), rest = all.filter((b) => !kept.includes(b)); all.splice(0, all.length, ...rest); kept = sp.coolers.map((c) => DC.reserveFloor({ x: c.x, y: c.y, w: SIZE.w, h: SIZE.h })); DC.emit('space'); };
  const num = (v, a, b, d) => (Number.isFinite(v) ? Math.max(a, Math.min(b, v)) : d);
  DC.persist('space', { save: () => sp, load(d) {
    sp = fresh(); if (d && typeof d === 'object') { sp.w = num(d.w, BASE.w, MAX.w, BASE.w); sp.h = num(d.h, BASE.h, MAX.h, BASE.h); sp.set = num(d.set, SET.min, SET.max, SET.at); if (Array.isArray(d.coolers)) sp.coolers = d.coolers.slice(0, 12).filter((c) => c && /^c\d{1,3}$/.test(c.id)).map((c) => ({ id: c.id, x: num(c.x, 0, sp.w - SIZE.w, 0), y: num(c.y, 0, sp.h - SIZE.h, 0) })); }
    else if (S().hours > 0 || S().racks.length) sp.coolers = HOME.map((c) => ({ ...c })); // a save from before rooms could change
    apply();
  } });
  sp = fresh(); apply();
  DC.space = { BASE, MAX, PRICE, SET, get w() { return sp.w; }, get h() { return sp.h; }, get set() { return sp.set; }, get coolers() { return sp.coolers; } };
  const pay = (price) => { if (!DC.rules.money || !price) return true; if (price > 0 && S().cash < price) return false; S().cash -= price; if (price > 0) S().ledger.bought += price; return true; };
  const poor = (price) => no(`That costs ${DC.euro(price)}, and you have ${DC.euro(S().cash)}.`);

  /* ---------- where an air handler can stand ---------- */
  const hit = (a, b) => a.x < b.x + b.w - 0.01 && a.x + a.w > b.x + 0.01 && a.y < b.y + b.h - 0.01 && a.y + a.h > b.y + 0.01;
  DC.space.coolerFits = (x, y, ignore) => { const b = { x, y, w: SIZE.w, h: SIZE.h }; if (x < -1e-6 || y < -1e-6 || x + b.w > sp.w + 1e-6 || y + b.h > sp.h + 1e-6) return false; return !sp.coolers.some((c) => c.id !== ignore && hit(b, { x: c.x, y: c.y, w: SIZE.w, h: SIZE.h })) && !S().racks.some((r) => hit(b, DC.rackBox(r))); };
  DC.space.coolerSpot = () => { let best = null; for (let y = 0; y <= sp.h - SIZE.h + 1e-6; y += 0.1) for (const x of [0, sp.w - SIZE.w]) if (DC.space.coolerFits(x, y)) { const d = Math.min(9, ...sp.coolers.map((c) => Math.hypot(c.x - x, c.y - y))); if (!best || d > best.d + 1e-6) best = { x, y, d }; } if (best) return best; for (let y = 0; y <= sp.h - SIZE.h; y += 0.1) for (let x = 0; x <= sp.w - SIZE.w; x += 0.1) if (DC.space.coolerFits(x, y)) return { x, y }; return null; };
  DC.act.buyCooler = (x, y) => {
    if (!DC.space.coolerFits(x, y)) return no('An air handler does not fit there.'); if (DC.rules.money && S().cash < PRICE.cooler) return poor(PRICE.cooler); if (sp.coolers.length >= 12) return no('Twelve air handlers is as many as the floor can feed.');
    DC.mark(); pay(PRICE.cooler); let n = 1; while (sp.coolers.some((c) => c.id === 'c' + n)) n++; const c = { id: 'c' + n, x, y }; root.PLANT.forget(G.st, c.id); sp.coolers = [...sp.coolers, c]; apply(); DC.changed('space'); return { ok: true, id: c.id };
  };
  DC.act.moveCooler = (id, x, y) => {
    const c = sp.coolers.find((q) => q.id === id); if (!c) return no('That air handler is gone.'); if (!DC.space.coolerFits(x, y, id)) return no('An air handler does not fit there.'); const C = G.st.coolers[id]; if (C && !C.off && DC.rules.heat !== false && DC.rules.money) return no('Switch it off before you move it.');
    DC.mark(); sp.coolers = sp.coolers.map((q) => (q === c ? { ...c, x, y } : q)); apply(); DC.changed('space'); return { ok: true };
  };
  DC.act.sellCooler = (id) => { if (!sp.coolers.some((q) => q.id === id)) return no('That air handler is gone.'); DC.mark(); if (DC.rules.money) S().cash += PRICE.cooler / 2; sp.coolers = sp.coolers.filter((q) => q.id !== id); root.PLANT.forget(G.st, id); apply(); DC.changed('space'); return { ok: true }; };
  DC.act.coolTo = (t) => { const v = Math.round(num(t, SET.min, SET.max, SET.at)); if (v === sp.set) return { ok: true }; DC.mark(); sp.set = v; DC.changed('space'); return { ok: true }; };

  /* ---------- walls: the right and the bottom one can move, a tile at a time ---------- */
  DC.space.wallCost = (w, h) => { const m = w * h - sp.w * sp.h; return Math.round(m > 0 ? m * PRICE.metre : m * PRICE.metre / 2); };
  DC.act.resizeRoom = (w, h) => {
    w = Math.round(num(w, BASE.w, MAX.w, sp.w) / T) * T; h = Math.round(num(h, BASE.h, MAX.h, sp.h) / T) * T; if (near(w, sp.w) && near(h, sp.h)) return { ok: true }; const grows = w > sp.w + 1e-6 || h > sp.h + 1e-6;
    if (grows && DC.unlocked && !DC.unlocked('room:extend')) return no(DC.lockReason('room:extend') || 'You can’t extend the room yet.');
    const right = (o) => near(o.x + SIZE.w, sp.w), coolers = sp.coolers.map((c) => (right(c) && !near(w, sp.w) && !S().racks.some((r) => hit({ x: w - SIZE.w, y: c.y, w: SIZE.w, h: SIZE.h }, DC.rackBox(r))) ? { ...c, x: w - SIZE.w } : c)); // one that stands against the wall stays against it
    if (S().racks.some((r) => r.x + DC.RACK.w > w + 1e-6 || r.y + DC.RACK.d > h + 1e-6)) return no('A rack stands in the way. Roll it aside first.'); if (coolers.some((c) => c.x + SIZE.w > w + 1e-6 || c.y + SIZE.h > h + 1e-6)) return no('An air handler stands in the way. Move it first.');
    const cost = DC.space.wallCost(w, h); if (DC.rules.money && cost > 0 && S().cash < cost) return poor(cost);
    DC.mark(); pay(cost); const dx = w - sp.w, dy = h - sp.h; sp = { ...sp, w, h, coolers }; for (const k in S().vents) { const [x, y] = k.split(',').map(Number); if ((x + 1) * T > w + 0.01 || (y + 1) * T > h + 0.01) delete S().vents[k]; }
    R.w = w; R.h = h; DC.emit('walls', { dx, dy }); apply(); DC.changed('space'); return { ok: true, cost };
  };
  if (typeof module !== 'undefined') module.exports = DC.space;
})(typeof window !== 'undefined' ? window : globalThis);

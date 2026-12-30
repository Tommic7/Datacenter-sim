/* Customers are not busy all day. Each has a 24-hour curve, runs on particular machines, and those machines draw power to match.
   Switch off with the rule rhythm: false, which puts the fixed load back. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state, IDLE = 0.06;
  // [quiet level, then peaks: hour, hours wide, height]
  const CURVE = {
    'A bakery’s web shop': [0.08, [6, 2.2, 0.92], [16, 1.6, 0.35]], 'The village school': [0.05, [8.5, 1.3, 0.95], [13, 2, 0.6]], 'A podcast archive': [0.2, [7.5, 1.6, 0.7], [18, 2, 0.8]],
    'A dentist’s booking system': [0.1, [10, 3, 0.8], [15, 2.5, 0.6]], 'A wedding photographer': [0.1, [21, 2.4, 0.9]], 'A bus timetable app': [0.12, [7.8, 1.5, 0.88], [17.3, 1.8, 0.85]],
    'A small game studio': [0.1, [20, 3, 0.4]], 'The town library': [0.08, [15, 3.5, 0.75]], 'A weather station network': [0.55], 'A ticket seller': [0.12, [10, 0.9, 0.88], [20, 2.5, 0.35]],
    'A regional hospital': [0.6, [11, 4, 0.35]], 'A film editor': [0.12, [0, 5, 0.85]],
  };
  const clock = (h = S().hours) => (((h + 8) % 24) + 24) % 24; // a new game starts at eight in the morning
  const launch = (who, h) => who === 'A small game studio' && Math.floor((h + 8) / 24) % 7 === 5; // quiet until launch day
  function level(who, h = S().hours) {
    const c = CURVE[who]; if (!c) return 0.55; const t = clock(h); let v = c[0];
    for (const [at, wide, high] of c.slice(1)) { const d = Math.min(Math.abs(t - at), 24 - Math.abs(t - at)); v += high * Math.exp(-(d * d) / (2 * wide * wide)); }
    if (launch(who, h)) v += 0.7 * Math.exp(-(((t - 18) / 4) ** 2)); return Math.min(1, v);
  }
  const peak = (who) => { let best = 0, at = 0; for (let t = 0; t < 24; t += 0.5) { const v = level(who, t - 8); if (v > best + 1e-6) { best = v; at = t; } } return CURVE[who] && CURVE[who].length > 1 ? at : null; };

  /* who runs where: the machine the player picked if it has room, then the first that does */
  let placed = null, asked = 0, busyWith = false;
  function allot() {
    if (placed && Math.abs(S().hours - asked) < 0.5) return placed; if (busyWith) return placed || { on: {}, of: {} };
    busyWith = true; try {
      const ok = DC.serve(), room = {}, on = {}, of = {}, list = S().devices.filter((d) => { const g = DC.kind(d).gives; return (g.compute || g.storage) && DC.online(d); });
      for (const d of list) { const g = DC.kind(d).gives; room[d.id] = { compute: g.compute || 0, storage: g.storage || 0 }; on[d.id] = []; }
      for (const c of [...S().contracts].sort((a, b) => b.both - a.both || !!b.home - !!a.home)) {
        if (!ok[c.id]) continue; of[c.id] = [];
        for (const what of ['compute', 'storage']) { let left = c[what]; if (!left) continue; const fit = list.filter((d) => room[d.id][what] > 0 && (!c.both || DC.redundant(d))).sort((a, b) => (b.id === c.home) - (a.id === c.home)); for (const d of fit) { const n = Math.min(left, room[d.id][what]); room[d.id][what] -= n; left -= n; on[d.id].push({ c, what, n }); if (!of[c.id].includes(d.id)) of[c.id].push(d.id); if (!left) break; } }
      }
      placed = { on, of }; asked = S().hours; return placed;
    } finally { busyWith = false; }
  }
  const forget = () => { placed = null; }; for (const e of ['change', 'restore', 'rules']) DC.on(e, forget);
  const work = (d, h) => { const g = DC.kind(d).gives, on = allot().on[d.id] || []; let v = 0; for (const x of on) v += (x.n / g[x.what]) * level(x.c.who, h); return IDLE + (1 - IDLE) * Math.min(1, v); };
  const applies = (d) => DC.rules.rhythm && DC.rules.customers && (DC.kind(d).gives.compute || DC.kind(d).gives.storage);
  const plain = DC.busy; DC.busy = (d) => (applies(d) ? work(d) : plain(d));

  DC.rhythm = {
    clock, level, peak, allot, on: () => !!(DC.rules.rhythm && DC.rules.customers),
    time: (t) => `${String(Math.floor(t)).padStart(2, '0')}:${String(Math.floor((t % 1) * 60)).padStart(2, '0')}`,
    /* watts of the whole room at each half hour of the coming day, as things stand */
    day() { const run = S().devices.filter((d) => DC.running(d)); return Array.from({ length: 49 }, (_, i) => { const h = i / 2 - 8 + 24 * Math.floor((S().hours + 8) / 24); return run.reduce((n, d) => { const k = DC.kind(d); return n + k.idle + (k.max - k.idle) * (applies(d) ? work(d, h) : DC.busy(d)); }, 0); }); },
  };
  /* move a customer to the next machine that could take them */
  DC.act.moveCustomer = (id) => {
    const c = S().contracts.find((x) => x.id === id), of = c && allot().of[id]; if (!of || !of.length) return { ok: false, why: 'They need to be online first.' };
    const what = c.compute ? 'compute' : 'storage', all = S().devices.filter((d) => DC.kind(d).gives[what] && DC.online(d) && (!c.both || DC.redundant(d))); if (all.length < 2) return { ok: false, why: c.both ? 'No other machine on both feeds.' : 'There is no other machine for them.' };
    const was = c.home, from = of[0], start = all.findIndex((d) => d.id === from); DC.mark();
    for (let i = 1; i < all.length; i++) { const d = all[(start + i) % all.length]; c.home = d.id; forget(); if (allot().of[id][0] === d.id) { DC.changed('contract'); return { ok: true, to: d }; } }
    c.home = was; forget(); return { ok: false, why: 'The other machines are full.' };
  };
})(typeof window !== 'undefined' ? window : globalThis);

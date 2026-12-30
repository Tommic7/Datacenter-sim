/* Customers are not busy all day. Each has a 24-hour curve, runs on particular machines, and those machines draw power to match.
   Switch off with the rule rhythm: false, which puts the fixed load back. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state, IDLE = 0.06;
  const curveOf = (who) => { const c = root.CLIENTS && root.CLIENTS.named(who); return c && c.curve; }; // clients.js
  const clock = (h = S().hours) => (((h + 8) % 24) + 24) % 24; // a new game starts at eight in the morning
  const launch = (who, h) => who === 'A small game studio' && Math.floor((h + 8) / 24) % 7 === 5; // quiet until launch day
  function level(who, h = S().hours) {
    const c = curveOf(who); if (!c) return 0.55; const t = clock(h); let v = c[0];
    for (const [at, wide, high] of c.slice(1)) { const d = Math.min(Math.abs(t - at), 24 - Math.abs(t - at)); v += high * Math.exp(-(d * d) / (2 * wide * wide)); }
    if (launch(who, h)) v += 0.7 * Math.exp(-(((t - 18) / 4) ** 2)); return Math.min(1, v);
  }
  const peak = (who) => { let best = 0, at = 0; for (let t = 0; t < 24; t += 0.5) { const v = level(who, t - 8); if (v > best + 1e-6) { best = v; at = t; } } return (curveOf(who) || []).length > 1 ? at : null; };

  const allot = () => DC.pack(); // who runs where is worked out in deals.js
  const work = (d, h) => { const g = DC.kind(d).gives, on = allot().on[d.id] || [], v = { compute: 0, storage: 0, gpu: 0 }; for (const x of on) v[x.what] += (x.n / g[x.what]) * level(x.c.who, h); const w = g.gpu ? 0.8 * v.gpu + 0.2 * v.compute : Math.max(v.compute, v.storage); return IDLE + (1 - IDLE) * Math.min(1, w); };
  const applies = (d) => DC.rules.rhythm && DC.rules.customers && (DC.kind(d).gives.compute || DC.kind(d).gives.storage || DC.kind(d).gives.gpu);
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
    const what = c.compute ? 'compute' : 'storage', all = S().devices.filter((d) => DC.kind(d).gives[what] && DC.online(d) && (!c.both || DC.redundant(d)) && (allot().on[d.id] || of.includes(d.id)) && (DC.vlanOf(d) === DC.vlanOf(DC.device(of[0])))); if (all.length < 2) return { ok: false, why: c.both ? 'No other machine on both feeds.' : 'There is no other machine for them.' };
    const was = c.home, from = of[0], start = all.findIndex((d) => d.id === from); DC.mark();
    for (let i = 1; i < all.length; i++) { const d = all[(start + i) % all.length]; c.home = d.id; DC.forgetPack(); if ((allot().of[id] || [])[0] === d.id) { DC.changed('contract'); return { ok: true, to: d }; } }
    c.home = was; DC.forgetPack(); return { ok: false, why: 'The other machines are full.' };
  };
})(typeof window !== 'undefined' ? window : globalThis);

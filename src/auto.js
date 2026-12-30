/* Rules the player makes: when something happens in the room, do something about it. No drawing, so Node can test it.
   A rule is plain data: { id, on, when: { k, t, v }, act: { k, t }, back }. k picks an entry of WHEN or ACT below, t names
   the thing in the room, v is the limit. back puts everything the way it was once it is over.
   DC.auto.add(rule), .edit(id, rule), .remove(id), .toggle(id, on), .list, .log, .tell(rule), .open(), .why() */
(function (root) {
  'use strict';
  const DC = root.DC, G = DC.plant, S = () => DC.state, SIDES = ['A', 'B'], P = () => G.st;
  const FIRE = 1, CLEAR = 4; // seconds something has to last before a rule acts, and before it puts things back
  const FLAPS = 3, WINDOW = 120; // a rule that acted this often in this many seconds waits before it lets go again
  const STAGGER = 2, MOST = 40; // seconds between machines it switches back on, so that they do not trip a breaker together
  let M = blank(), undoing = false, late = 0;
  function blank() { return { list: [], log: [], next: 1, t: 0, queue: [], wait: 0, flips: {} }; }

  /* ---------- names ---------- */
  const low = (s) => s.replace(/^(A|An|The|Any|Every|Air|Feed|Generator)\b/, (x) => x.toLowerCase()), cap = (s) => s[0].toUpperCase() + s.slice(1);
  const dev = (id) => (DC.device(id) || {}).name || 'a machine that is gone', rack = (id) => (DC.rack(id) || {}).name || 'a rack that is gone', air = (id) => `air handler ${G.coolers.findIndex((c) => c.id === id) + 1}`, deal = (id) => S().contracts.find((c) => c.id === id);
  const names = (list) => (list.length < 2 ? list.join('') : `${list.slice(0, -1).join(', ')} and ${list[list.length - 1]}`);
  const some = (ids) => (ids.length > 3 ? `${ids.length} machines` : names(ids.map(dev)));
  const machines = () => S().devices.filter((d) => d.rack && DC.kind(d).max), cooler = (id) => P().coolers[id];

  /* ---------- what a rule can watch ----------
     all() lists its targets, bad/clear say whether it is happening or safely over, max/min/step belong to v. */
  const percent = (t) => { const [r, s] = t.split('/'), F = (P().racks[r] || { feeds: {} }).feeds[s]; return F ? Math.max(...F.g.map((b) => b.a || 0)) / (DC.rules.breakerWatts / 230) * 100 : 0; };
  const lost = (c) => !!c && !!c.served && !DC.serve()[c.id];
  const WHEN = {
    grid: { group: 'Power', all: () => [''], text: () => 'the grid fails', bad: () => !P().grid.up },
    feed: { group: 'Power', all: () => SIDES, text: (w) => `feed ${w.t} goes dead`, there: (t) => SIDES.includes(t), bad: (w) => !P().feeds[w.t].on },
    batt: { group: 'Power', all: () => SIDES, v: 60, min: 10, max: 95, step: 5, unit: '%', text: (w) => `the batteries on feed ${w.t} fall below ${w.v}%`, there: (t) => SIDES.includes(t), bad: (w) => !P().bus && P().feeds[w.t].batt * 100 < w.v, clear: () => !!P().bus },
    load: { group: 'Racks', all: () => S().racks.flatMap((r) => SIDES.map((s) => `${r.id}/${s}`)), v: 85, min: 30, max: 110, step: 5, unit: '%', text: (w) => { const [r, s] = w.t.split('/'); return `strip ${s} in ${rack(r)} passes ${w.v}% of its breaker`; }, there: (t) => !!DC.rack(t.split('/')[0]) && SIDES.includes(t.split('/')[1]), bad: (w) => percent(w.t) > w.v,
      clear: (w, r) => { const [id] = w.t.split('/'), both = SIDES.every((s) => P().feeds[s].on), back = (r.took || []).filter((d) => (DC.device(d) || {}).rack === id).reduce((n, d) => n + ((r.watts || {})[d] || 0), 0); return percent(w.t) + back / (both ? 2 : 1) / DC.rules.breakerWatts * 100 < w.v - 5; } }, // only when there is room for what it switched off
    heat: { group: 'Racks', all: () => S().racks.map((r) => r.id), v: 27, min: 20, max: 45, step: 1, unit: '°C', text: (w) => `the air in ${rack(w.t)} passes ${w.v}°C`, there: (t) => !!DC.rack(t), bad: (w) => (P().racks[w.t] || {}).top > w.v, clear: (w) => (P().racks[w.t] || { top: 0 }).top < w.v - 2 },
    cool: { group: 'Cooling', all: () => G.coolers.map((c) => c.id), text: (w) => `${air(w.t)} stops cooling`, there: (t) => !!cooler(t) || G.coolers.some((c) => c.id === t), bad: (w) => { const C = cooler(w.t); return !!C && !!(C.off || C.fan || C.comp); } },
    down: { group: 'Machines', all: () => machines().map((d) => d.id), text: (w) => `${dev(w.t)} goes offline`, there: (t) => !!DC.device(t), bad: (w, r) => { const d = DC.device(w.t); if (!d.on) return (r.up = false); if (DC.online(d)) { r.up = true; return false; } return !!r.up; } }, // starting up for the first time is not a failure
    cust: { group: 'Customers', all: () => ['any', ...S().contracts.map((c) => c.id)], text: (w) => `${w.t === 'any' ? 'any customer' : low((deal(w.t) || { who: 'a customer who left' }).who)} goes offline`, there: (t) => t === 'any' || !!deal(t), bad: (w) => (w.t === 'any' ? S().contracts.some(lost) : lost(deal(w.t))) },
  };

  /* ---------- what a rule can do ----------
     run() acts and remembers in rule.took what it changed; back() returns that. t may be a list of machines, or "spare". */
  /* Machines nobody would miss: no customer runs on them, and nobody who is waiting could use them. */
  function spare() {
    const on = DC.rhythm ? DC.rhythm.allot().on : {}, ok = DC.serve(), want = S().contracts.filter((c) => !ok[c.id]);
    return machines().filter((d) => { const g = DC.kind(d).gives || {}; return (g.compute || g.storage) && (d.on || M.queue.includes(d.id)) && !(on[d.id] || []).length && !want.some((c) => (c.compute && g.compute) || (c.storage && g.storage)); });
  }
  const picked = (a) => (a.t === 'spare' ? spare() : [].concat(a.t).map((id) => DC.device(id)).filter((d) => d && d.rack));
  const others = (r, k) => M.list.filter((x) => x !== r && x.on && x.hot && x.act.k === k);
  const flip = (ids, on) => { for (const id of ids) { const d = DC.device(id); if (d) { d.on = on; M.flips[id] = (M.flips[id] || 0) + 1; } } if (ids.length) DC.changed('power'); };
  const later = (ids) => { for (const id of ids) if (!M.queue.includes(id)) M.queue.push(id); };
  const many = (a) => (a.t === 'spare' ? 'every machine no customer uses' : [].concat(a.t).length ? some([].concat(a.t)) : 'the machines you pick');
  const have = (t) => t === 'spare' || [].concat(t).some((id) => DC.device(id));
  const air2 = (on) => ({ group: 'Cooling', all: () => G.coolers.map((c) => c.id), there: (t) => G.coolers.some((c) => c.id === t), text: (a) => `switch ${on ? 'on' : 'off'} ${air(a.t)}`, back: 1,
    run(r) { const C = cooler(r.act.t); r.took = C && !!C.off === on ? [r.act.t] : []; if (r.took.length) G.act({ do: 'power', target: r.act.t, on }); return r.took.length ? `switched ${on ? 'on' : 'off'} ${air(r.act.t)}` : ''; },
    undo(r) { if (r.took.length && !others(r, r.act.k).some((x) => x.act.t === r.act.t && (x.took = r.took))) { G.act({ do: 'power', target: r.act.t, on: !on }); return `switched ${air(r.act.t)} back ${on ? 'off' : 'on'}`; } return ''; } });
  const ACT = {
    off: { group: 'Machines', list: true, there: have, text: (a) => `switch off ${many(a)}`, back: 1,
      run(r) { const ds = picked(r.act).filter((d) => d.on || M.queue.includes(d.id)), ids = ds.map((d) => d.id); r.watts = Object.fromEntries(ds.map((d) => [d.id, Math.round(DC.draw(d))])); M.queue = M.queue.filter((id) => !ids.includes(id)); r.took = ids; flip(ids, false); return ids.length ? `switched off ${some(ids)}` : ''; },
      undo(r) { const ids = r.took.filter((id) => { const o = others(r, 'off').find((x) => x.act.t === 'spare' || [].concat(x.act.t).includes(id)); if (o && !o.took.includes(id)) { o.took.push(id); (o.watts = o.watts || {})[id] = (r.watts || {})[id]; } const d = DC.device(id); return !o && d && !d.on; }); later(ids); return ids.length ? `switched ${some(ids)} back on` : ''; } },
    on: { group: 'Machines', list: true, there: have, text: (a) => `switch on ${many(a)}`, back: 1,
      run(r) { r.took = picked(r.act).filter((d) => !d.on).map((d) => d.id); later(r.took); return r.took.length ? `switched on ${some(r.took)}` : ''; },
      undo(r) { M.queue = M.queue.filter((id) => !r.took.includes(id)); const ids = r.took.filter((id) => (DC.device(id) || {}).on); flip(ids, false); return ids.length ? `switched ${some(ids)} back off` : ''; } },
    airOn: air2(true), airOff: air2(false),
    light: { group: 'Tell me', all: () => S().racks.map((r) => r.id), there: (t) => !!DC.rack(t), text: (a) => `blink the light on ${rack(a.t)}`, back: 2, run(r) { r.lit = true; return `lit the light on ${rack(r.act.t)}`; }, undo(r) { r.lit = false; return ''; } },
    pause: { group: 'Tell me', all: () => [''], text: () => 'stop the clock and tell me', run() { S().speed = 0; return 'stopped the clock'; } },
  };

  /* ---------- the rules themselves ---------- */
  const tell = (r) => `When ${WHEN[r.when.k].text(r.when)}, ${ACT[r.act.k].text(r.act)}.`;
  const missing = (r) => !((WHEN[r.when.k].there || (() => true))(r.when.t) && (ACT[r.act.k].there || (() => true))(r.act.t));
  const note = (r, text) => { if (!text) return; M.log.unshift({ h: S().hours, id: r.id, text: cap(text), why: WHEN[r.when.k].text(r.when) }); M.log.length = Math.min(M.log.length, 12); DC.emit('auto', { rule: r, text: cap(text) }); };
  /* Saves and layout codes can hold anything, so keep only what makes sense. */
  const NAME = /^[a-z]{0,6}\d{0,9}(\/[AB])?$|^[AB]$/i, idOk = (t) => typeof t === 'string' && NAME.test(t);
  function clean(q) {
    if (!q || !q.when || !q.act || !Object.hasOwn(WHEN, q.when.k) || !Object.hasOwn(ACT, q.act.k)) return null; const w = WHEN[q.when.k], a = ACT[q.act.k], list = (x) => (Array.isArray(x) ? x : []).filter(idOk).slice(0, 200);
    if (!idOk(q.when.t || '') || (q.when.k === 'load' && !/\//.test(q.when.t))) return null; const t = a.list ? (q.act.t === 'spare' && q.act.k === 'off' ? 'spare' : list(q.act.t)) : idOk(q.act.t || '') ? q.act.t || '' : null; if (t == null) return null;
    const v = w.v ? Math.max(w.min, Math.min(w.max, Number.isFinite(q.when.v) ? q.when.v : w.v)) : undefined;
    return { id: 0, on: q.on !== false, when: { k: q.when.k, t: q.when.t || '', ...(v ? { v } : {}) }, act: { k: q.act.k, t }, back: q.back !== false, hot: false, held: 0, took: [], acts: [] };
  }
  const find = (id) => M.list.find((r) => r.id === id);
  function release(r, quiet) { const a = ACT[r.act.k]; if (r.hot && r.back && a.undo) { const text = a.undo(r); if (!quiet) note(r, text); } r.hot = false; r.held = 0; r.took = []; }
  const drop = (r) => { release(r, true); r.lit = false; r.acts = []; };
  const no = (why) => ({ ok: false, why });
  const A = DC.auto = {
    WHEN, ACT, tell, missing, spare, picked, clean, get list() { return M.list; }, get log() { return M.log; },
    /* open: may the player make rules yet. Another file decides; without it they are open. */
    open: () => DC.rules.locks === false || !!(DC.sandbox && DC.sandbox.on) || !DC.unlocked || !!DC.unlocked('rules'),
    why: () => (A.open() ? '' : (DC.lockReason && DC.lockReason('rules')) || 'Not open yet.'),
    add(q) { if (!A.open()) return no(A.why()); const r = clean(q); if (!r) return no('That rule is not complete.'); if (ACT[r.act.k].list && r.act.t !== 'spare' && !r.act.t.length) return no('Pick at least one machine.'); if (M.list.length >= MOST) return no(`${MOST} rules is the most.`); DC.mark(); r.id = M.next++; M.list.push(r); DC.changed('auto'); return { ok: true, rule: r }; },
    edit(id, q) { const old = find(id), r = clean(q); if (!old || !r) return no('That rule is not complete.'); if (ACT[r.act.k].list && r.act.t !== 'spare' && !r.act.t.length) return no('Pick at least one machine.'); DC.mark(); drop(old); r.id = id; M.list[M.list.indexOf(old)] = r; DC.changed('auto'); return { ok: true, rule: r }; },
    remove(id) { const r = find(id); if (!r) return no('That rule is gone.'); DC.mark(); drop(r); M.list = M.list.filter((x) => x !== r); DC.changed('auto'); return { ok: true }; },
    toggle(id, on) { const r = find(id); if (!r) return no('That rule is gone.'); DC.mark(); drop(r); r.on = on; DC.changed('auto'); return { ok: true }; },
    /* rules that watch this thing or act on it */
    about: (id) => M.list.filter((r) => { const has = (t) => [].concat(t).some((x) => x === id || x.split('/')[0] === id), d = DC.device(id); return has(r.when.t) || has(r.act.t) || (d && d.kind === 'strip' && r.when.t === `${d.rack}/${d.side}`); }),
    lit: (rackId) => M.list.some((r) => r.lit && r.act.t === rackId), holds: (id) => M.list.some((r) => r.hot && r.act.k === 'off' && r.took.includes(id)),
    seen(rackId) { for (const r of M.list) if (r.lit && !r.hot && r.act.t === rackId) r.lit = false; },
    step,
  };

  /* ---------- running them ---------- */
  function step(dt) {
    M.t += dt; M.wait -= dt;
    if (M.queue.length && M.wait <= 0) { const id = M.queue.shift(), d = DC.device(id); if (d && d.rack && !d.on) { flip([id], true); M.wait = STAGGER; } }
    for (const r of M.list) {
      if (!r.on || missing(r)) { if (r.hot) drop(r); continue; } const w = WHEN[r.when.k], a = ACT[r.act.k];
      if (!r.hot) { r.held = w.bad(r.when, r) ? r.held + dt : 0; if (r.held < FIRE) continue; r.hot = true; r.held = 0; r.acts = r.acts.filter((t) => M.t - t < WINDOW).concat(M.t); note(r, a.run(r)); continue; }
      const over = w.clear ? w.clear(r.when, r) : !w.bad(r.when, r); r.held = over ? r.held + dt : 0;
      if (r.held >= CLEAR && (r.acts.length < FLAPS || M.t - r.acts[0] >= WINDOW)) release(r);
    }
  }
  DC.on('tick', ({ seconds }) => { if (!M.list.length && !M.queue.length) return; if ((late += seconds) < 0.25) return; const dt = late; late = 0; step(dt); });
  DC.persist('auto', { save: () => ({ ...M, log: M.log.slice(0, 12) }), load(d) {
    const was = M, num = (v) => (Number.isFinite(v) ? v : 0), ids = (v) => (Array.isArray(v) ? v : []).filter(idOk); M = blank(); if (!d) return; const used = new Set();
    M.list = (Array.isArray(d.list) ? d.list : []).slice(0, MOST).map((q) => { const r = clean(q); if (!r || !Number.isInteger(q.id) || used.has(q.id)) return null; used.add(q.id); const live = undoing && was.list.find((x) => x.id === q.id && x.on === r.on && JSON.stringify([x.when, x.act, x.back]) === JSON.stringify([r.when, r.act, r.back])); if (live) return live; if (undoing) return Object.assign(r, { id: q.id });
      return Object.assign(r, { id: q.id, hot: !!q.hot, took: ids(q.took), lit: !!q.lit, up: !!q.up, acts: (Array.isArray(q.acts) ? q.acts : []).filter(Number.isFinite), watts: Object.fromEntries(Object.entries(q.watts || {}).filter(([k, v]) => idOk(k) && Number.isFinite(v))) }); }).filter(Boolean);
    M.next = Math.max(num(d.next), 1, ...M.list.map((r) => r.id + 1)); for (const [k, v] of Object.entries(d.flips || {})) if (idOk(k) && Number.isFinite(v)) M.flips[k] = v; const from = undoing ? was : d; M.t = num(from.t); M.queue = ids(from.queue); M.log = (Array.isArray(from.log) ? from.log : []).slice(0, 12).filter((x) => x && Number.isFinite(x.h)).map((x) => ({ h: x.h, id: num(x.id), text: String(x.text).slice(0, 200), why: String(x.why).slice(0, 200) }));
  } });
  /* Taking back a move does not take back what the rules did in the meantime. */
  const undo = DC.undo; DC.undo = () => {
    const now = M.flips, on = Object.fromEntries(S().devices.map((d) => [d.id, d.on])); undoing = true;
    try { const did = undo(); if (did) { for (const id in now) if (now[id] !== M.flips[id] && id in on && DC.device(id)) DC.device(id).on = on[id]; M.flips = now; } return did; } finally { undoing = false; }
  };
  if (typeof module !== 'undefined') module.exports = A;
})(typeof window !== 'undefined' ? window : globalThis);

/* What went wrong: remembers why things stopped and turns an outage into a short chain of causes.
   Causes come from how the room is wired, not from what happened to come first: a machine is dark because of the
   strips behind its own cords, a breaker opened because of what the other feed stopped carrying, and so on back to
   something that has no cause. Two faults at once give two chains. No drawing, so Node can test it.
   DC.story.chains() -> [{ steps: [{ text, after, at }], hurt, seconds, over, tip }], worst first
   DC.on('outage', ...) when one starts, DC.on('outage-over', ...) when everything is back. */
(function (root) {
  'use strict';
  const DC = root.DC, G = DC.plant, S = () => DC.state, MOST = 5, JUST = 3; // steps shown at most; seconds that count as "just now"
  const blank = () => ({ t: 0, n: 0, marks: {}, pulled: [], up: {}, half: {}, served: {}, downs: {}, cur: null, last: null });
  let M = blank(), amps = {}, undoing = false;

  /* ---------- one thing that happened ----------
     who + verb make the line; steps with the same m melt together ("4 machines went dark"). own: the player did it. */
  const node = (key, m, who, verb, at, because = [], more) => { const seen = because.filter(Boolean); return (M.marks[key] = { key, m, who, verb: [].concat(verb), at, because: seen, t: M.t, n: ++M.n, ...more }); };
  const get = (key, make) => M.marks[key] || make();
  const line = (list) => { const a = list[0], [one, many] = a.verb, names = [...new Set(list.map((x) => x.who))]; return names.length < 2 ? `${a.who} ${one}` : `${names.length === 2 && !a.group ? names.join(' and ') : `${names.length} ${a.group || 'machines'}`} ${many || one}`; };
  const earliest = (list) => list.filter(Boolean).sort((a, b) => a.t - b.t || a.n - b.n)[0] || null;
  function family(list) { const seen = new Map(), todo = [...list]; while (todo.length) { const x = todo.pop(); if (seen.has(x.n)) continue; seen.set(x.n, x); todo.push(...x.because); } return [...seen.values()].sort((a, b) => a.t - b.t || a.n - b.n); }
  const start = (x) => family([x]).find((y) => !y.because.length), byHand = (x) => family([x]).filter((y) => !y.because.length).every((y) => y.own);

  /* ---------- names ---------- */
  const name = (id) => (DC.device(id) || M.up[id] || {}).name || 'A machine', rackName = (id) => (DC.rack(id) || {}).name || 'the rack', PART = { disk: 'Disk', fan: 'Fan', psu: 'Power supply', dimm: 'Memory stick' };
  const cooler = (id) => `Air handler ${G.coolers.findIndex((c) => c.id === id) + 1}`;

  /* ---------- causes in the power room, the air and the parts ---------- */
  const grid = () => get('grid', () => node('grid', 'grid', 'The grid', 'failed', { on: 'grid' }));
  const gen = (i, verb = 'did not start') => node('gen' + i, 'gen', `Generator ${+i + 1}`, verb, { on: 'generator', id: String(i) }, [grid()], { group: 'generators' });
  const noGen = () => { const g = G.st.gens.map((e, i) => (e.state === 'on' ? null : e.bad || e.state === 'stuck' || !e.fuel ? get('gen' + i, () => gen(i, e.fuel ? undefined : 'ran out of fuel')) : null)).filter(Boolean); return g.length ? g : [grid()]; };
  const batt = (s) => node('batt' + s, 'batt', `The batteries on feed ${s}`, 'ran out', { on: 'feed', id: s }, noGen(), { group: 'sets of batteries' });
  const ups = (s) => node('ups' + s, 'ups', `The battery unit on feed ${s}`, 'failed', { on: 'feed', id: s }, [], { group: 'battery units' });
  const feedWhy = (s) => { const f = G.st.feeds[s]; return f.on ? null : f.bad ? get('ups' + s, () => ups(s)) : get('batt' + s, () => batt(s)); };
  const open = (r, s) => { const F = (G.st.racks[r] || { feeds: {} }).feeds[s]; return !!F && !(F.on && F.g.every((b) => b.on)); };
  const breaker = (r, s, because = [], more = '') => node(`brk${r}/${s}`, `brk${r}`, `Breaker ${s} in ${rackName(r)}`, 'opened' + more, { on: 'strip', id: (DC.strip(r, s) || {}).id }, because);
  const stripWhy = (r, s) => earliest([feedWhy(s), open(r, s) ? get(`brk${r}/${s}`, () => breaker(r, s)) : null]);
  const part = (id, kind, slot, verb) => node(`part${id}/${kind}/${slot}`, `part${id}/${kind}`, `${PART[kind]} ${slot + 1} in ${name(id)}`, verb, { on: 'machine', id, kind, slot }, [], { group: kind === 'psu' ? 'power supplies' : kind === 'dimm' ? 'memory sticks' : kind + 's', own: verb === 'was taken out' });
  const broken = (d, kind) => { const u = G.st.units[d.id]; return (u ? u.parts[kind] : []).map((p, i) => (p.s === 'dead' || p.s === 'empty' ? get(`part${d.id}/${kind}/${i}`, () => part(d.id, kind, i, p.s === 'dead' ? 'failed' : 'was taken out')) : null)); };

  /* A breaker opens because it carried too much. Why it did: the other feed stopped helping, or something was added. */
  function overload(r, s) {
    const had = amps[`${r}/${s}`] || 0, rated = DC.rules.breakerWatts / 230, o = s === 'A' ? 'B' : 'A'; if (!(had > rated * 1.1)) return breaker(r, s);
    let why = stripWhy(r, o); const all = DC.inRack(r);
    if (!why) { const lame = all.filter((d) => G.st.units[d.id]).map((d) => [d, DC.inlets(d).map((q, i) => (q.from && DC.owner(q.from).side === o ? broken(d, 'psu')[i] : null)).find(Boolean)]).filter((x) => x[1]), extra = lame.reduce((n, [d]) => n + G.st.units[d.id].kw * 1000 / 230 / 2, 0); if (lame.length && had - extra <= rated * 1.13) why = earliest(lame.map((x) => x[1])); }
    if (!why && M.added && M.added.strip === `${r}/${s}` && M.t - M.added.t < 120 && DC.device(M.added.id)) why = M.added.node = M.added.node || Object.assign(node('added', 'added', name(M.added.id), `was plugged into strip ${s}`, { on: 'machine', id: M.added.id }, [], { own: true }), { t: M.added.t });
    return breaker(r, s, [why], `. It carried ${Math.round(had)} A and is made for ${Math.round(rated)}`);
  }
  function heatWhy(d) {
    const st = G.st, R = st.racks[d.rack] || {}, u = st.units[d.id], fans = broken(d, 'fan'), dead = fans.filter(Boolean), out = [];
    if (dead.length && 26 * Math.pow(dead.length / fans.length, 1.5) > 4) out.push(...dead);
    if (out.length && u && u.temp - 26 * Math.pow(dead.length / fans.length, 1.5) < 30) return out; // its own fans explain it
    for (const c of G.coolers) { const C = st.coolers[c.id]; if (!C) continue; const at = { on: 'cooler', id: c.id }; if (C.off) out.push(get('off' + c.id, () => node('off' + c.id, 'cool', cooler(c.id), ['was switched off', 'were switched off'], at, [], { own: true }))); else if (C.fan || C.comp) out.push(get('cool' + c.id, () => node('cool' + c.id, 'cool', cooler(c.id), 'broke down', at, [], { group: 'air handlers' }))); else if (!st.bus) out.push(get('still' + c.id, () => node('still' + c.id, 'still', cooler(c.id), 'stopped without power', at, noGen(), { group: 'air handlers' }))); else if (C.clog >= 0.5) out.push(get('clog' + c.id, () => node('clog' + c.id, 'clog', `The filter of ${cooler(c.id).toLowerCase()}`, 'clogged up', at))); }
    if (st.heatwave) out.push(get('wave', () => node('wave', 'wave', 'A heatwave', 'made cooling harder', { on: 'room' })));
    const rm = G.room().racks.find((r) => r.id === d.rack); if (rm && !rm.tiles) out.push(get('tile' + d.rack, () => node('tile' + d.rack, 'tile', rackName(d.rack), 'had no vent tile in front of it', { on: 'rack', id: d.rack })));
    const list = [...new Set(out.filter(Boolean))]; return list.length ? list : [get('warm' + d.rack, () => node('warm' + d.rack, 'warm', `The air in ${rackName(d.rack)}`, `reached ${Math.round(R.top || 0)} degrees`, { on: 'rack', id: d.rack }))];
  }

  /* ---------- causes in the network ---------- */
  const ends = (c) => [c.a, c.b].map((r) => DC.owner(r)).filter(Boolean);
  function netWhy(d) {
    const seen = new Set([d.id]), todo = [d], stopped = []; // walk outwards over everything that still passes traffic on
    while (todo.length) { const x = todo.pop(); for (const c of DC.cablesOf(x.id)) if (c.type !== 'power') { const o = ends(c).find((q) => q.id !== x.id); if (!o || seen.has(o.id) || !DC.kind(o).passes) continue; seen.add(o.id); if (DC.running(o)) todo.push(o); else if (M.up[o.id]) stopped.push(o); } }
    if (stopped.length) return stopped.map((o) => downOf(o));
    const gone = M.pulled.filter((p) => p.type !== 'power' && M.t - p.t < JUST && p.ids.some((id) => seen.has(id)) && !DC.cableAt(p.a) && !DC.cableAt(p.b)); if (gone.length) return gone.map((p) => pull(p));
    if (!DC.net) return []; const probe = [...seen].find((id) => DC.net.now().iface(id)) || d.id, r = DC.net.ping(probe) || linkWhy(seen); if (!r || r.ok) return [];
    const y = r.why, at = y.at || {}, id = at.link || (at.port || at.iface || at.node || d.id).split(/[:.]/)[0];
    return [get(`net${y.code}${id}`, () => node(`net${y.code}${id}`, 'net', y.text.replace(/\.$/, ''), '', at.link ? { on: 'cable', id: at.link } : { on: 'network', at }, [], { own: y.code !== 'nolight' && !DC.net.cfg.fault }))];
  }
  /* a switch has no address of its own to test with, so look at its cables */
  const linkWhy = (seen) => { for (const c of S().cables) if (DC.unlit(c) && ends(c).some((o) => seen.has(o.id))) return { ok: false, why: { code: 'nolight', text: DC.unlit(c), at: { link: c.id } } }; return null; };
  const pull = (p) => p.node || (p.node = Object.assign(node('pull' + p.id, 'pull', p.who, 'was pulled out', { on: 'machine', id: p.at }, [], { own: !(DC.net && DC.net.cfg.fault) }), { t: p.t }));

  /* ---------- why one machine stopped ---------- */
  function downOf(d) {
    if (M.downs[d.id]) return M.downs[d.id];
    const u = G.st.units[d.id], at = { on: 'machine', id: d.id }, make = (m, verb, because, more) => (M.downs[d.id] = node('down' + d.id, m, d.name, verb, at, because, more)), inl = DC.inlets(d);
    if (!d.rack && !d.floor) return make('out', ['was taken out', 'were taken out'], [], { own: true });
    if (!d.on) return DC.auto && DC.auto.holds(d.id) ? make('rule', ['was switched off by your rule', 'were switched off by your rules'], [], { own: true }) : make('off', ['was switched off', 'were switched off'], [], { own: true });
    if (inl.length && !DC.powered(d)) return make('dark', 'went dark', inl.map((i, n) => (!i.from ? M.pulled.filter((p) => p.a === i.ref || p.b === i.ref).slice(-1).map(pull)[0] : stripWhy(DC.owner(i.from).rack, DC.owner(i.from).side) || broken(d, 'psu')[n])));
    if (u && u.heat === 'off') return make('hot', 'overheated and shut down', heatWhy(d));
    if (u && u.lost) return make('lost', 'lost its data', broken(d, 'disk'));
    if (u && u.state !== 'on') { const ram = broken(d, 'dimm').filter(Boolean); if (ram.length) return make('ram', 'crashed', ram); const just = Object.values(M.marks).filter((x) => /^(brk|ups|batt)/.test(x.key) && M.t - x.t < JUST); return make('blip', 'lost power for a moment', just); }
    return make('cut', 'lost the network', netWhy(d));
  }
  /* what took away the second feed of a machine that is still running */
  const halfOf = (d) => (M.half[d.id] && M.half[d.id].key ? M.half[d.id] : (M.half[d.id] = node('half' + d.id, 'half', d.name, ['was left on one feed', 'were left on one feed'], { on: 'machine', id: d.id }, DC.inlets(d).map((i, n) => (!i.from ? M.pulled.filter((p) => p.a === i.ref || p.b === i.ref).slice(-1).map(pull)[0] : stripWhy(DC.owner(i.from).rack, DC.owner(i.from).side) || broken(d, 'psu')[n])))));

  /* ---------- which stopped machines a customer really needed ----------
     The last one to stop always counts. An earlier one counts if having it back now would have been enough. */
  function customerWhy(c) {
    const off = Object.entries(M.downs).filter(([id]) => M.up[id]).map(([id, x]) => [x, M.up[id].gives]), half = c.both ? Object.entries(M.half).filter(([id, x]) => x.key && !M.downs[id]).map(([id, x]) => [x, M.up[id].gives, 1]) : [];
    const all = [...off, ...half].filter(([, g]) => (c.compute && g.compute) || (c.storage && g.storage)).sort((a, b) => a[0].n - b[0].n); if (!all.length) return [];
    const real = DC.capacity, back = ([, g, h]) => { DC.capacity = () => { const k = real(); if (!h) { k.compute += g.compute || 0; k.storage += g.storage || 0; } k.bothCompute += g.compute || 0; k.bothStorage += g.storage || 0; return k; }; try { return DC.serve()[c.id]; } finally { DC.capacity = real; } };
    const end = all.pop(); return [...all.filter((x) => end[0].t - x[0].t < 0.5 || back(x)).map((x) => x[0]), end[0]];
  }

  /* ---------- watching ---------- */
  const drop = (re) => { for (const k in M.marks) if (re.test(k)) delete M.marks[k]; };
  function look() {
    const now = {}, fresh = [], hurt = [], list = S().devices.filter((d) => DC.kind(d).max);
    for (const d of list) now[d.id] = DC.online(d);
    for (const d of list.sort((a, b) => !!DC.kind(b).passes - !!DC.kind(a).passes)) {
      if (now[d.id]) { M.up[d.id] = { name: d.name, gives: DC.kind(d).gives }; delete M.downs[d.id]; const two = DC.redundant(d); if (two) M.half[d.id] = true; else if (M.half[d.id] === true) halfOf(d); }
      else if (M.up[d.id] && !M.downs[d.id]) fresh.push(downOf(d));
    }
    for (const id in M.up) if (!DC.device(id)) { if (!M.downs[id]) node('gone' + id, 'gone', M.up[id].name, ['was removed', 'were removed'], { on: 'room' }, [], { own: true }); delete M.up[id]; delete M.downs[id]; delete M.half[id]; }
    if (!M.cur && !fresh.length) drop(/^(net|warm|tile|off|still)/); // these have no event of their own that would date them again
    const ok = DC.serve(), ids = new Set(); for (const c of S().contracts) { ids.add(c.id); if (ok[c.id]) M.served[c.id] = 1; else if (M.served[c.id] === 1) { M.served[c.id] = 2; let why = customerWhy(c); if (!why.length) why = [Object.values(M.marks).find((x) => x.m === 'gone' && M.t - x.t < JUST) || node('much', 'much', 'More was promised', 'than the machines can deliver', { on: 'customers' }, [], { own: true })]; hurt.push(node('cust' + c.id, 'cust', c.who, 'went offline', { on: 'customers' }, why, { group: 'customers' })); } }
    for (const id in M.served) if (!ids.has(id)) delete M.served[id];
    const real = fresh.filter((x) => !byHand(x)); // switching something off yourself is not an outage, unless a customer notices
    if (real.length || hurt.length) { const began = !M.cur; if (began) M.cur = { t: M.t, downs: [], hurt: [], left: [] }; M.cur.downs.push(...real); M.cur.hurt.push(...hurt); if (began) DC.emit('outage', M.cur); }
    if (M.cur && !M.cur.downs.some((x) => { const d = DC.device(x.at.id); return d && M.downs[d.id] && d.on && (d.rack || d.floor); }) && !Object.values(M.served).includes(2)) { M.last = { ...M.cur, end: M.t }; M.cur = null; const k = Object.values(M.marks).sort((a, b) => b.n - a.n).slice(0, 60); M.marks = Object.fromEntries(k.map((x) => [x.key, x])); DC.emit('outage-over', M.last); }
  }

  /* ---------- telling ---------- */
  const TIPS = [[/started at once/, 'Let a rack start its machines one by one. The switch for it is on the rack’s card.'], [/^brk/, 'Load each strip to less than half of its breaker. Then one strip can carry everything when the other goes.'], [/^(gen|batt|grid)/, 'Batteries only buy time. Check the generators and their fuel before you need them.'], [/^ups/, 'A cord to each feed keeps a machine running when one battery unit fails.'], [/^part.*disk/, 'Swap a failed disk straight away. The next one takes the data with it.'], [/^part.*fan/, 'A rattling fan is a warning. Swap it before it stops.'], [/^part/, 'Keep spare parts in stock, and two working power supplies in every machine.'], [/^(cool|still|off|clog|warm|tile|wave)/, 'Keep one more air handler than you need, and a vent tile in front of every rack.'], [/^netnolight/, 'Clean a fibre before you plug it in. A speck of dust is wider than the glass that carries the light.'], [/^net/, 'Test a machine right after you change its settings.'], [/^pull/, 'Tidy and label cables, so nobody pulls the wrong one.']];
  function chains(o = M.cur || M.last) {
    if (!o) return []; const groups = new Map(), of = (x) => { const s = start(x); if (!groups.has(s.n)) groups.set(s.n, { downs: [], hurt: [] }); return groups.get(s.n); };
    for (const x of o.hurt) of(x).hurt.push(x); for (const x of o.downs) of(x).downs.push(x);
    const told = new Set([...groups.values()].filter((g) => g.hurt.length).flatMap((g) => family(g.hurt).map((x) => x.n)));
    const list = [...groups.values()].filter((g) => g.hurt.length || g.downs.some((x) => !told.has(x.n))).sort((a, b) => b.hurt.length - a.hurt.length || b.downs.length - a.downs.length || (a.downs[0] || a.hurt[0]).n - (b.downs[0] || b.hurt[0]).n);
    return list.map((g) => {
      const lines = []; for (const x of family([...g.hurt, ...g.downs])) { const same = lines.find((l) => l[0].m === x.m); if (same) same.push(x); else lines.push([x]); }
      while (lines.length > MOST) { const i = lines.findIndex((l, k) => k && l[0].m === 'half'); lines.splice(i > 0 ? i : lines.length - 2, 1); }
      const steps = lines.map((l, i) => ({ text: line(l).trim() + '.', after: i ? l[0].t - lines[i - 1][0].t : 0, at: l[0].at, key: l[0].key }));
      const names = [...new Set(g.hurt.map((x) => x.who))], tip = [steps.find((x) => /^brk/.test(x.key)), ...steps].filter(Boolean).map((x) => TIPS.find(([re]) => re.test(`${x.key} ${x.text}`))).find(Boolean);
      return { steps, hurt: names, left: names.filter((w) => o.left.includes(w)), seconds: (o.end == null ? M.t : o.end) - o.t, over: o.end != null, tip: tip ? tip[1] : '' };
    });
  }

  /* ---------- listening ---------- */
  const HEAR = {
    'grid-lost': () => { drop(/^(grid|gen|batt|still)/); grid(); }, 'generator-stuck': (e) => gen(e.target), 'generator-empty': (e) => gen(e.target, 'ran out of fuel'), 'battery-empty': (e) => batt(e.target), 'ups-failed': (e) => ups(e.target),
    'breaker-tripped': (e) => { const [r, s] = e.target.split('/'); if (e.surge) breaker(r, s, [], '. Too many machines started at once'); else overload(r, s); }, 'breaker-opened': (e) => { const [r, s] = e.target.split('/'); breaker(r, s, [], ' by hand').own = true; },
    'part-dead': (e) => part(e.target, e.kind, e.slot, 'failed'), 'part-pulled': (e) => { const k = `part${e.target}/${e.kind}/${e.slot}`, was = M.marks[k]; if (!was || was.own || !M.cur) part(e.target, e.kind, e.slot, 'was taken out'); }, // taking out a dead part is the repair, not the cause
    repaired: (e) => { if (e.kind) delete M.marks[`part${e.target}/${e.kind}/${e.slot}`]; },
    'cooler-failed': (e) => node('cool' + e.target, 'cool', cooler(e.target), 'broke down', { on: 'cooler', id: e.target }, [], { group: 'air handlers' }), 'filter-clogged': (e) => node('clog' + e.target, 'clog', `The filter of ${cooler(e.target).toLowerCase()}`, 'clogged up', { on: 'cooler', id: e.target }), heatwave: () => node('wave', 'wave', 'A heatwave', 'made cooling harder', { on: 'room' }),
  };
  DC.on('plant', (e) => { if (HEAR[e.type]) HEAR[e.type](e); });
  DC.on('unplugged', (c) => { const [p, q] = ends(c), m = p && p.kind !== 'strip' ? p : q; if (!m) return; M.pulled.push({ id: c.id, type: c.type, a: c.a, b: c.b, t: M.t, ids: [c.a, c.b].map((r) => r.split(':')[0]), at: m.id, who: c.type === 'power' ? `A power cord of ${m.name}` : `The cable between ${p ? p.name : 'nothing'} and ${q ? q.name : 'nothing'}` }); if (M.pulled.length > 16) M.pulled.shift(); });
  DC.on('connected', (c) => { if (c.type !== 'power') return; const [p, q] = ends(c), st = p.kind === 'strip' ? p : q, d = st === p ? q : p; M.added = { strip: `${st.rack}/${st.side}`, id: d.id, t: M.t }; });
  DC.on('left', (c) => { if (M.cur) M.cur.left.push(c.who); else if (M.last) M.last.left.push(c.who); });
  let stamp = '', wait = 0; DC.on('tick', ({ seconds }) => { M.t += seconds; for (const r in G.st.racks) for (const s of ['A', 'B']) amps[`${r}/${s}`] = Math.max(...G.st.racks[r].feeds[s].g.map((b) => b.a)); });
  const check = () => { stamp = DC.revision; wait = 0.25; look(); };
  DC.on('frame', (dt) => { if ((wait -= dt) <= 0 || stamp !== DC.revision) check(); });
  DC.persist('story', { save: () => M, load(d) { if (undoing) return; M = { ...blank(), ...d }; amps = {}; stamp = ''; } });
  const undo = DC.undo; DC.undo = () => { undoing = true; try { return undo(); } finally { undoing = false; } }; // taking back a move does not change what happened

  DC.story = { chains, look: check, get on() { return !!M.cur; }, get any() { return !!(M.cur || M.last); }, forget() { M.last = null; } };
  if (typeof module !== 'undefined') module.exports = DC.story;
})(typeof window !== 'undefined' ? window : globalThis);

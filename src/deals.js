/* Deals: what customers need, who can run where, and signing, growing and leaving. No drawing, so Node can test it.
   A machine can be sold more than once, as long as the busy hours of its customers fit under its cores at every half hour.
   DC.pack(change) -> { ok: { contract: bool }, why: { contract: sentence }, on: { device: [{ c, what, n }] }, of: { contract: [device ids] }, free: { device: { compute: [48], storage, gpu } } }
     change.add: extra contracts to try, change.swap: { contract id: other wishes }, change.alive: device ids to treat as working
   NEED.add(id, { name, promise, more, proof, host(d), why, site(c), whole }) adds a need:
     name: on a deal. promise: when the player offers it unasked. more: share added to the price. proof: what allows offering it.
     host: may this machine carry them? why: said when none may. site: a need of the whole building, returns '' or what is wrong. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state, HALF = 48, DAY = 24, no = (why) => ({ ok: false, why }), yes = (more) => ({ ok: true, ...more });
  const clients = () => root.CLIENTS;
  const RATE = { compute: 58, storage: 5, gpu: 460, room: 260 }, FEE = 6; // GUESS: euro a month for each, and how many months the whole fee is

  /* ---------- needs ---------- */
  const LIST = {}, NEED = root.NEED = { LIST, add(id, n) { LIST[id] = { id, more: 0, ...n }; }, get: (id) => LIST[id] };
  const PRIVATE = (v) => v != null && v !== 10 && v !== 20 && v !== 30; // the first three networks belong to the room
  const wasIn = {}; // the network a machine was last seen in, for asking what would help if it came back
  const vlan = (d) => { if (!DC.net) return 10; const n = DC.net.now(), i = n.iface(d.id), v = i && n.vlanOf(i); if (v == null) return wasIn[d.id] || 10; return (wasIn[d.id] = v); };
  const switches = (d) => { if (DC.net && DC.net.link) return DC.net.link(d.id).switches.filter((id) => DC.online(DC.device(id))); return [...new Set(DC.cablesOf(d.id).filter((c) => c.type !== 'power').map((c) => DC.owner(c.a.startsWith(d.id + ':') ? c.b : c.a)))].filter((o) => o && DC.kind(o).passes && DC.kind(o).source == null && DC.online(o)).map((o) => o.id); };
  const heat = (d) => { const u = DC.plant && DC.plant.st.units[d.id]; return u ? u.temp : 22; };
  const COOL = DC.COOL = 27; // degrees of the air going in, the top of what makers recommend
  NEED.add('feeds', { name: 'both feeds', promise: 'Stay online if a feed fails', more: 0.25, proof: 'feed', host: (d) => DC.redundant(d), why: 'Needs a server with a cord to each feed.' });
  NEED.add('own', { name: 'a network of their own', promise: 'Give them their own network', more: 0.5, proof: 'private', whole: true, why: 'Needs a server in a network nobody else is in.' });
  NEED.add('switches', { name: 'two switches', promise: 'Stay online if a switch dies', more: 0.25, proof: 'switch', host: (d) => switches(d).length > 1, why: 'Needs a server cabled to two switches.' });
  NEED.add('copies', { name: 'every file on two servers', promise: 'Keep every file twice', more: 0.4, proof: 'disk', fits: (c) => c.storage > 0, why: 'Needs a second storage server for the other copy.' });
  NEED.add('cool', { name: `air under ${COOL} °C`, promise: `Keep their air under ${COOL} °C`, more: 0.2, proof: 'cool', host: (d) => heat(d) <= COOL + 0.5, why: 'The air going into every free server is too warm.' });
  const needsOf = (c) => [...(c.need || (c.both ? ['feeds'] : [])), ...(c.extra || [])];
  const roomWhy = (c) => { if (!c.rooms || !c.rooms.length || !DC.net) return ''; const off = c.rooms.filter((id) => !(DC.net.ping(id) || {}).ok).map((id) => DC.net.cfg.clients.find((x) => x.id === id)).filter(Boolean); return off.length ? `No Wi-Fi yet for ${off.map((x) => 'the ' + x.name.toLowerCase()).join(' and ')} in ${c.rooms.length > 1 ? 'the building' : 'the office'}.` : ''; };

  /* ---------- how busy, at each half hour. The busiest day of the week counts ---------- */
  const shapes = {}; const flat = new Array(HALF).fill(1);
  const shape = (c) => { if (!DC.rhythm || !DC.rhythm.on()) return flat; const cl = clients().named(c.who); if (!cl || !cl.curve) return flat; if (!shapes[c.who]) shapes[c.who] = Array.from({ length: HALF }, (_, i) => { let v = 0; for (let d = 0; d < 7; d++) v = Math.max(v, DC.rhythm.level(c.who, i / 2 - 8 + 24 * d)); return v; }); return shapes[c.who]; };
  const hour = (i) => `${String(Math.floor(i / 2) % 24).padStart(2, '0')}:${i % 2 ? '30' : '00'}`;

  /* ---------- who runs where ---------- */
  let kept = null, keptKey = '', last = {};
  const works = (d) => { const g = DC.kind(d).gives; return !!(g.compute || g.storage || g.gpu); };
  function pack(change) {
    const devs = S().devices.filter(works), alive = new Set(change && change.alive), on = devs.filter((d) => alive.has(d.id) || DC.online(d));
    const facts = on.map((d) => ({ d, id: d.id, g: DC.kind(d).gives, net: vlan(d), two: alive.has(d.id) || DC.redundant(d) }));
    const key = change ? '' : `${DC.revision}|${facts.map((f) => f.id + f.net + f.two + (heat(f.d) > COOL + 0.5)).join()}|${DC.rules.rhythm}${DC.rules.customers}|${S().contracts.map((c) => c.id + (c.home || '') + roomWhy(c).length).join()}`;
    if (!change && kept && key === keptKey) return kept;
    const out = { ok: {}, why: {}, on: {}, of: {}, free: {} }, taken = {}; // taken: whose private network it is
    for (const f of facts) { out.on[f.id] = []; out.free[f.id] = { compute: new Array(HALF).fill(f.g.compute || 0), storage: f.g.storage || 0, gpu: f.g.gpu || 0 }; }
    const all = [...S().contracts, ...((change && change.add) || [])].map((c, i) => ({ c, i, w: (change && change.swap && change.swap[c.id]) || c }));
    all.sort((a, b) => needsOf(b.w).includes('feeds') - needsOf(a.w).includes('feeds') || !!b.c.home - !!a.c.home || a.i - b.i);
    const holds = new Map(); for (const id in last) for (const x of last[id]) holds.set(x, id); // a private network stays with whoever had it
    for (const { c, w } of all) {
      const need = needsOf(w), own = need.includes('own'), p = shape(c), used = [], was = last[c.id] || []; let why = roomWhy(w);
      const put = (f, what, n) => { if (what === 'compute') for (let t = 0; t < HALF; t++) out.free[f.id].compute[t] -= n * p[t]; else out.free[f.id][what] -= n; used.push({ f, what, n }); };
      const room = (f, what) => { if (what !== 'compute') return Math.floor(out.free[f.id][what] + 1e-6); let n = Infinity; for (let t = 0; t < HALF; t++) if (p[t] > 0.001) n = Math.min(n, out.free[f.id].compute[t] / p[t]); return Math.floor(n + 1e-6); };
      const tryIn = (list, blame) => { // one attempt with these machines; returns what is missing, or ''
        for (const what of ['compute', 'storage', 'gpu']) {
          if (!w[what]) continue; const seen = new Set();
          for (let k = need.includes('copies') && what === 'storage' ? 2 : 1; k > 0; k--) {
            let left = w[what], cand = list.filter((f) => f.g[what] && !seen.has(f.id)).map((f) => ({ f, n: room(f, what) })).filter((x) => x.n > 0);
            cand.sort((a, b) => (b.f.id === c.home) - (a.f.id === c.home) || was.includes(b.f.id) - was.includes(a.f.id) || (b.n >= left) - (a.n >= left));
            const pick = []; for (const x of cand) { const n = Math.min(left, x.n); pick.push([x.f, n]); left -= n; if (left <= 0) break; }
            if (left > 0) {
              if (seen.size) return LIST.copies.why; if (blame) return blame;
              if (what === 'compute') { const t = p === flat || Math.min(...p) > 0.5 ? null : p.indexOf(Math.max(...p)); return `Short of ${left} core${left > 1 ? 's' : ''}${t == null ? '' : ` around ${hour(t)}`}.`; }
              return what === 'storage' ? `Short of ${left} TB of storage.` : `Short of ${left} graphics card${left > 1 ? 's' : ''}.`;
            }
            for (const [f, n] of pick) { put(f, what, n); seen.add(f.id); }
          }
        }
        return '';
      };
      const back = () => { for (const { f, what, n } of used.splice(0)) if (what === 'compute') for (let t = 0; t < HALF; t++) out.free[f.id].compute[t] += n * p[t]; else out.free[f.id][what] += n; };
      if (!why && (w.compute || w.storage || w.gpu)) {
        let list = facts; if (!list.length) why = 'No server is online yet.';
        for (const id of need) { const q = LIST[id]; if (why || !q || !q.host) continue; list = list.filter((f) => (id === 'feeds' ? f.two : q.host(f.d))); if (!list.length) why = q.why; }
        if (!why && own) {
          const nets = [...new Set(list.map((f) => f.net).filter(PRIVATE))].filter((v) => !taken[v] && !(holds.has('net' + v) && holds.get('net' + v) !== c.id && S().contracts.some((x) => x.id === holds.get('net' + v)))).sort((a, b) => was.includes('net' + b) - was.includes('net' + a)); why = DC.net && DC.net.managed() ? 'Needs a network of their own. Fit a router first.' : LIST.own.why;
          for (const v of nets) { const got = tryIn(list.filter((f) => f.net === v)); if (!got) { taken[v] = c.id; why = ''; break; } why = got; back(); }
        } else if (!why) why = tryIn(list.filter((f) => !PRIVATE(f.net)), list.some((f) => !PRIVATE(f.net)) ? '' : 'Every server that would do is in somebody’s own network.');
      }
      if (why) back(); out.ok[c.id] = !why; if (why) { out.why[c.id] = why; continue; }
      out.of[c.id] = [...new Set(used.map((x) => x.f.id))]; for (const { f, what, n } of used) out.on[f.id].push({ c, what, n });
      if (own) out.of[c.id].net = used[0] && used[0].f.net;
    }
    if (!change) { kept = out; keptKey = key; for (const id in out.of) last[id] = [...out.of[id], ...(out.of[id].net ? ['net' + out.of[id].net] : [])]; for (const id in last) if (!S().contracts.some((c) => c.id === id)) delete last[id]; }
    return out;
  }
  DC.pack = pack; DC.forgetPack = () => { kept = null; };
  DC.on('restore', () => { kept = null; last = {}; });

  DC.capacity = () => {
    const have = { compute: 0, storage: 0, gpu: 0, bothCompute: 0, bothStorage: 0 };
    for (const d of S().devices) { if (!works(d) || !DC.online(d)) continue; const g = DC.kind(d).gives; have.compute += g.compute || 0; have.storage += g.storage || 0; have.gpu += g.gpu || 0; if (DC.redundant(d)) { have.bothCompute += g.compute || 0; have.bothStorage += g.storage || 0; } }
    return have;
  };
  DC.serve = () => pack().ok;
  DC.needsOf = needsOf; DC.vlanOf = vlan; DC.switchesOf = switches;

  /* ---------- what a deal is worth ---------- */
  const ten = (n) => Math.round(n / 10) * 10;
  const price = (w, extra = []) => { const base = (w.compute || 0) * RATE.compute + (w.storage || 0) * RATE.storage + (w.gpu || 0) * RATE.gpu + (w.rooms || []).length * RATE.room; return ten(base * [...(w.need || []), ...extra].reduce((n, id) => n + (LIST[id] || {}).more, 1)); };
  DC.dealPrice = (o, extra = o.extra) => { const pays = price(o, extra); return { pays, fee: pays * FEE, now: ten(pays * FEE / 2) }; };

  /* ---------- the career: what was proved and how far each customer has come ---------- */
  const blank = () => ({ proofs: {}, stage: {}, later: [], rescued: [], signed: 0, lost: 0 });
  let K = blank(), undoing = false;
  DC.career = { get state() { return K; }, proved: (id) => id in K.proofs, prove(id) { if (id in K.proofs) return false; K.proofs[id] = S().hours; K.later = []; DC.changed('proof'); refill(); return true; }, rescued(id) { if (!K.rescued.includes(id)) { K.rescued.push(id); refill(); DC.changed('contract'); } }, refill: () => refill() };
  DC.persist('career', { save: () => K, load(d) { if (undoing) return; K = { ...blank(), ...d }; } });
  { const undo = DC.undo; DC.undo = () => { undoing = true; const { contracts, offers } = JSON.parse(JSON.stringify(S())); try { const ok = undo(); if (ok) { const old = S().contracts; for (const c of contracts) { const o = old.find((x) => x.id === c.id); if (o && o.home) c.home = o.home; else delete c.home; } S().contracts = contracts; S().offers = offers; kept = null; DC.changed('contract'); } return ok; } finally { undoing = false; } }; } // a signature cannot be undone, and neither can what customers have seen

  /* ---------- offers: always there, never on a clock ---------- */
  const SHOWN = 4;
  const wishFor = (cl) => { const i = K.stage[cl.id] || 0, w = cl.wishes[i]; if (!w) return null; if ((w.after || []).some((p) => !(p in K.proofs)) || (w.rescued && !K.rescued.includes(w.rescued))) return null; const mine = S().contracts.find((c) => c.client === cl.id); return (i && !mine) || (mine && (mine.wish || !mine.live)) ? (i && !mine ? { i: 0, w: { ...w, back: true } } : null) : { i, w }; };
  function refill() {
    const s = S(); if (!DC.rules.customers || DC.rules.offers === false) return; const had = s.offers.map((o) => o.client);
    s.offers = s.offers.filter((o) => { const cl = clients().get(o.client); return cl && wishFor(cl); });
    let list = clients().LIST.filter((cl) => !s.offers.some((o) => o.client === cl.id) && wishFor(cl)); const fresh = list.filter((cl) => !K.later.includes(cl.id)); if (!fresh.length && !s.offers.length && !s.contracts.some((c) => !c.live || c.wish)) K.later = []; list = [...fresh, ...K.later.map(clients().get).filter((cl) => cl && list.includes(cl))];
    if (K.later.length && s.offers.length + fresh.length < 1) list = list.slice(0, SHOWN);
    for (const cl of list) { if (s.offers.length >= SHOWN) break; const { w } = wishFor(cl), grows = s.contracts.some((c) => c.client === cl.id), o = { id: DC.id('k'), client: cl.id, who: cl.who, say: w.say, compute: w.compute || 0, storage: w.storage || 0, gpu: w.gpu || 0, rooms: w.rooms || [], need: w.need || [], both: (w.need || []).includes('feeds'), extra: [], grows, days: 8 + 2 * (w.need || []).length + Math.ceil((w.compute || 0) / 8) + (w.rooms ? 4 : 0) }; Object.assign(o, DC.dealPrice(o)); s.offers.push(o); if (!had.includes(cl.id) && s.hours > 0) DC.emit('offer', o); }
  }
  const extrasFor = (o) => Object.values(LIST).filter((n) => n.proof in K.proofs && !o.need.includes(n.id) && !(n.fits && !n.fits(o)) && (o.compute || o.storage || o.gpu));
  DC.extrasFor = extrasFor;
  /* try an offer against the room as it is now */
  const asWish = (o) => ({ compute: o.compute, storage: o.storage, gpu: o.gpu, rooms: o.rooms, need: o.need, extra: o.extra, both: o.both });
  DC.tryOffer = (o) => { const mine = o.grows && S().contracts.find((c) => c.client === o.client), before = pack().ok, r = mine ? pack({ swap: { [mine.id]: asWish(o) } }) : pack({ add: [o] }), id = mine ? mine.id : o.id, hurt = S().contracts.filter((c) => c.id !== id && before[c.id] && !r.ok[c.id]); return !r.ok[id] ? { ok: false, why: r.why[id] } : hurt.length ? { ok: false, why: `There would be no room left for ${hurt[0].who}.` } : { ok: true }; };
  /* the same question for something already signed */
  DC.tryWish = (c) => (c.wish ? DC.tryOffer({ ...c.wish, client: c.client, grows: true }) : { ok: !!pack().ok[c.id], why: pack().why[c.id] });

  const act = DC.act, pay = (n, what) => { if (!DC.rules.money) return; n *= DC.rules.income; S().cash += n; S().ledger.income += n; DC.emit('paid', { sum: n, what }); };
  act.promise = (id, need) => { const o = S().offers.find((x) => x.id === id); if (!o || !extrasFor(o).some((n) => n.id === need)) return no('You have not proved that yet.'); o.extra = o.extra.includes(need) ? o.extra.filter((x) => x !== need) : [...o.extra, need]; Object.assign(o, DC.dealPrice(o)); DC.changed('contract'); return yes(); };
  act.accept = (id) => {
    const s = S(), o = s.offers.find((x) => x.id === id); if (!o) return no('That offer has gone.'); s.offers = s.offers.filter((x) => x !== o); K.signed++;
    const due = s.hours + (o.days || 10) * DAY * (DC.rules.deadline ?? 1), mine = o.grows && s.contracts.find((c) => c.client === o.client), left = Number.isFinite(due) ? due : null; let c;
    if (mine) { mine.wish = { ...asWish(o), say: o.say, pays: o.pays, fee: o.fee, now: o.now, due: left }; c = mine; } else { const { grows, days, left: gone, ...rest } = o; c = { ...rest, due: left, down: 0, since: s.hours, up: 0, all: 0 }; s.contracts.push(c); }
    if (o.now) pay(o.now, o.who); refill(); DC.changed('contract'); return yes({ contract: c });
  };
  act.decline = (id) => { const o = S().offers.find((x) => x.id === id); if (!o) return no('That offer has gone.'); S().offers = S().offers.filter((x) => x !== o); if (o.client) K.later = [...K.later.filter((x) => x !== o.client), o.client]; refill(); DC.changed('contract'); return yes(); };
  /* let a customer go, for a player who wants the machines back */
  act.release = (id) => { const c = S().contracts.find((x) => x.id === id); if (!c) return no('They have already gone.'); if (c.wish) { refund(c.wish); delete c.wish; DC.changed('contract'); return yes(); } if (!c.live) refund(c); S().contracts = S().contracts.filter((x) => x !== c); if (c.client) K.later.push(c.client); refill(); DC.changed('contract'); return yes(); };
  const refund = (w) => { if (DC.rules.money && w.now) { const n = w.now * DC.rules.income; S().cash -= n; S().ledger.income -= n; } };

  /* a network of their own on the first empty server that is big enough, for players who want it done for them */
  act.giveNet = (id) => {
    const c = S().contracts.find((x) => x.id === id), w = c && (c.wish || c); if (!w) return no('They have already gone.'); const N = DC.net; if (!N || N.managed()) return no('Fit a router first. It joins separate networks.');
    const p = pack(), mine = (p.of[id] || []).map(DC.device), hosts = S().devices.filter((d) => works(d) && DC.online(d) && (mine.includes(d) || !p.on[d.id].length) && (!PRIVATE(vlan(d)) || mine.includes(d)) && (!needsOf(w).includes('feeds') || DC.redundant(d)));
    const left = { compute: w.compute || 0, storage: (w.storage || 0), gpu: w.gpu || 0 }, use = []; let second = needsOf(w).includes('copies');
    const take = () => { for (const what of ['compute', 'gpu', 'storage']) for (const d of hosts) { if (left[what] <= 0) break; const g = DC.kind(d).gives; if (!g[what] || use.includes(d)) continue; use.push(d); for (const k in left) left[k] -= g[k] || 0; } }; take(); if (second && left.storage <= 0) { left.storage = w.storage; take(); }
    if (Object.values(left).some((n) => n > 0)) return no(left.compute > 0 ? `They need ${left.compute} more cores on servers that nobody else uses.` : left.storage > 0 ? `They need ${left.storage} TB more on storage servers that nobody else uses.` : 'They need graphics servers that nobody else uses.');
    let v = (mine.map(vlan).find(PRIVATE)); if (!v) { const name = c.who.replace(/^(A|The) /, '').replace(/^./, (x) => x.toUpperCase()), r = N.addNet(name); if (!r.ok) return r; v = Math.max(...N.cfg.nets.map((n) => n.id)); }
    for (const d of use) for (const cb of DC.cablesOf(d.id)) if (cb.type !== 'power') { const far = cb.a.startsWith(d.id + ':') ? cb.b : cb.a, near = far === cb.a ? cb.b : cb.a; if (!near.endsWith(':mgmt')) N.setPort(far, v); }
    kept = null; DC.changed('network'); return yes({ net: v, machines: use });
  };

  /* ---------- the clock: income, dates and patience ---------- */
  DC.on('tick', ({ hours }) => {
    const s = S(); if (!DC.rules.customers) return; const p = pack(); let moved = false;
    const live = (c, w) => { pay((w.fee || 0) - (w.now || 0), c.who); if (c.client) K.stage[c.client] = (K.stage[c.client] || 0) + 1; K.later = []; moved = true; DC.emit('live', { c, wish: w }); };
    for (const c of [...s.contracts]) {
      c.all = (c.all || 0) + hours; if (p.ok[c.id]) { c.up = (c.up || 0) + hours; c.served = true; c.down = 0; if (!c.live) { c.live = true; c.up = c.all = 0; if (c.fee) live(c, c); } }
      else if (c.served) { c.down += hours; if (c.down > DC.rules.graceHours) { s.contracts = s.contracts.filter((x) => x !== c); K.lost++; if (c.client) K.later.push(c.client); moved = true; DC.emit('left', c); continue; } }
      if (!c.live && c.due != null && s.hours > c.due) { refund(c); s.contracts = s.contracts.filter((x) => x !== c); if (c.client) K.later.push(c.client); moved = true; DC.emit('expired', c); continue; }
      if (c.wish) {
        const w = c.wish; if (w.tried !== DC.revision || w.warm !== Math.floor(s.hours)) { w.tried = DC.revision; w.warm = Math.floor(s.hours); if (DC.tryWish(c).ok) { delete c.wish; delete w.tried; delete w.warm; Object.assign(c, asWish(w), { say: w.say, pays: w.pays, fee: w.fee, now: w.now }); kept = null; live(c, w); continue; } }
        if (w.due != null && s.hours > w.due) { refund(w); delete c.wish; if (c.client) K.later.push(c.client); moved = true; DC.emit('expired', { ...c, grew: true }); }
      }
    }
    if (moved) { refill(); DC.changed('contract'); }
  });
  /* saves and tests from before deals: customers without a client are matched by name */
  DC.on('restore', () => { for (const c of S().contracts) { if (!c.client) { const cl = clients().named(c.who); if (cl && c.served) { c.client = cl.id; c.live = true; if (!K.stage[cl.id]) K.stage[cl.id] = 1; } } if (c.live == null && c.served) c.live = true; } S().offers = S().offers.filter((o) => o.client); refill(); });

  /* ---------- what is open ---------- */
  const LOCK = { 'part:cpu-16': 'feed', 'kind:poe': 'private', 'kind:ap': 'private', 'part:nvme': 'disk', 'chassis:4u': 'disk', 'part:cpu-32': 'switch', 'kind:gpu': 'cool', 'part:gpu': 'cool', rules: 'wifi', 'room:extend': 'grid' };
  DC.LOCK = LOCK;
  DC.unlocked = (id) => !DC.rules.locks || !LOCK[id] || LOCK[id] in K.proofs;
  DC.lockReason = (id) => { const p = root.PROOF && root.PROOF.get(LOCK[id]); return p ? `Opens once “${p.name}” is on your record.` : ''; };
  { const order = act.order; act.order = (kind) => (DC.unlocked('kind:' + kind) ? order(kind) : no(DC.lockReason('kind:' + kind))); }
  if (typeof module !== 'undefined') module.exports = DC;
})(typeof window !== 'undefined' ? window : globalThis);

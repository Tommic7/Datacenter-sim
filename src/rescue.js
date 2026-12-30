/* Five-minute rescues: small datacenters that are already broken, each with one goal. The breakage is played out by the
   same simulation as the rest of the game, so nothing about it is faked and any real repair counts. No drawing, so Node can test it.
   A new one is one entry in LIST: { id, n: name, d: one line, goal, back: line when solved, lesson, stop: ids of machines it cannot do without,
     build() -> { ... } kept as `at`, done(at), say(at) one line on how it stands, hint(at), spot(at) what to point at: { id, top: only this many mm of it }, { button } on the card, { open: rack, button } on that rack's card, or { net: a machine on the map },
     fix(at) one attempt at the whole repair, tried again until it is done } */
const RESCUE = (function (root) {
  'use strict';
  const DC = root.DC, G = DC.plant, S = () => DC.state;
  const rules = () => ({ ...(typeof MODE === 'undefined' ? {} : { detail: MODE.rules.detail }), delivery: 24, income: 0, energyPrice: 0, startCash: 400, graceHours: Infinity, offerEvery: 1e9, breakerWatts: 2300, speed: 5, boot: 60, breakers: true, heat: true, throttle: true, outages: 0, genFail: 0, faultRate: 0, maxFaults: 0, spares: true, autoRepair: false, warnEarly: false, autoCable: false, technician: 0, oneStep: false, rhythm: false, tugOut: false, money: true, customers: true, time: true });

  /* ---------- setting the scene ---------- */
  const must = (r) => { if (!r.ok) throw new Error(r.why); return r; }, rack = () => S().racks[0];
  const free = (side, d) => { const st = DC.strip(rack().id, side), y = d.slot * DC.U; return DC.kind(st).ports.map((p) => `${st.id}:${p.id}`).filter((r) => !DC.cableAt(r)).sort((a, b) => Math.abs(DC.port(a).y + 60 - y) - Math.abs(DC.port(b).y + 60 - y))[0]; };
  const cord = (d, n, side) => must(DC.act.connect(`${d.id}:psu${n}`, free(side, d))), wire = (a, b) => must(DC.act.connect(a, b)).cable;
  const put = (kind, name, slot, sides) => { const d = DC.place.device(kind, { name, rack: rack().id, slot }); sides.forEach((s, i) => cord(d, i + 1, s)); d.on = true; return d; };
  const run = (seconds) => { for (let i = 0; i < seconds * 10; i++) { DC.emit('tick', { seconds: 0.1, hours: 0.1 }); if (i % 5 === 0) DC.story.look(); } DC.story.look(); };
  const rent = (who, compute, both) => S().contracts.push({ id: DC.id('k'), who, compute, storage: 0, both: !!both, pays: 0, left: 0, down: 0, since: 0 });
  const online = (list) => list.every((d) => DC.device(d) && DC.online(DC.device(d))), dev = (id) => DC.device(id);
  const ownFix = (id) => { const c = DC.cable(id); if (c && c.dirt) DC.act.clean(id); };

  const LIST = [
    {
      id: 'fibre', n: 'A clinic without its bookings', d: 'Every machine is running, but nobody can reach them.', goal: 'Get the clinic back online', back: 'The clinic is back online', lesson: 'A machine can run perfectly and still be cut off. The small lights beside the ports show which cable is dead.',
      build() {
        const sw = put('switch', 'Switch', 2, ['A']), book = put('compute', 'Booking server', 4, ['A', 'B']), files = put('compute', 'Records server', 6, ['A', 'B']);
        const f = wire(`${sw.id}:up1`, `${S().devices.find((d) => d.kind === 'carrier').id}:line1`); wire(`${book.id}:eth1`, `${sw.id}:p1`); wire(`${files.id}:eth1`, `${sw.id}:p3`); rent('The village clinic', 16, true); run(20);
        f.dirt = 1; DC.changed('cable'); run(1); return { sw: sw.id, servers: [book.id, files.id], need: [sw.id, book.id, files.id], cable: f.id, port: `${sw.id}:up1` };
      },
      done: (at) => online([at.sw, ...at.servers]),
      say: (at) => (DC.unlit(DC.cable(at.cable)) ? 'All machines have power, yet the clinic cannot reach its bookings. Find out where the line stops.' : !DC.cable(at.cable) && !DC.online(dev(at.sw)) ? 'The switch has no line to the carrier panel now. Run a new fibre.' : 'That did something. Wait until every machine is online.'),
      hint: (at) => (DC.selected === at.cable ? 'Its light is far too weak. Dust on the end of a fibre does that. Clean the connectors.' : 'The light beside this fibre is amber, so no signal arrives. Tap the fibre to look closer.'),
      spot: (at) => (DC.cable(at.cable) ? (DC.selected === at.cable ? { button: 'clean' } : { id: at.port }) : { id: at.port }),
      fix(at) { ownFix(at.cable); if (!DC.cable(at.cable) && !DC.cableAt(at.port)) DC.act.cableUp(at.sw); for (const id of at.need) { const d = dev(id); if (DC.wants(d).length) DC.act.cableUp(id); if (!d.on) DC.act.power(id, true); } },
    },
    {
      id: 'breaker', n: 'A film studio in the dark', d: 'Four render servers stopped at once, the night before a premiere.', goal: 'Keep all four render servers running', back: 'The film studio is rendering again', lesson: 'Resetting a breaker does not cure what opened it. Spread the load over both strips first.',
      build() {
        const sw = put('switch', 'Switch', 2, ['B']); wire(`${sw.id}:up1`, `${S().devices.find((d) => d.kind === 'carrier').id}:line1`); DC.setRules({ ...rules(), breakers: false });
        const gpus = [0, 1, 2, 3].map((i) => { const d = put('gpu', `Render server ${i + 1}`, 4 + i * 3, ['A']); wire(`${d.id}:eth1`, `${sw.id}:p${i * 2 + 1}`); return d; });
        rent('A film studio', 160); run(16); DC.setRules(rules()); for (let i = 0; i < 60 && !DC.strip(rack().id, 'A').tripped; i++) run(1); run(22); // cool enough to reset, so the quick fix works for a few seconds
        return { strip: DC.strip(rack().id, 'A').id, rack: rack().id, sw: sw.id, servers: gpus.map((d) => d.id), need: [sw.id, ...gpus.map((d) => d.id)] };
      },
      /* running, and neither strip on its way to opening again */
      done: (at) => online(at.servers) && ['A', 'B'].every((s) => PLANT.tripIn(0, load(at, s), amps()) === Infinity),
      say(at) {
        const off = ['A', 'B'].filter((s) => DC.strip(at.rack, s).tripped), hot = ['A', 'B'].find((s) => load(at, s) > amps() * 1.1), cords = planned(at), much = ['A', 'B'].find((s) => cords[s] > amps() * 1.1);
        return jam(at) ? 'Too many servers wait on one breaker. If they all start at once, it opens again.' : hot ? `Strip ${hot} carries ${Math.round(load(at, hot))} A. Its breaker is made for ${Math.round(amps())}, so it will open again soon.` : off.length && !much ? `The load is spread now. Reset breaker ${off[0]} on its strip.` : off.length ? `Breaker ${off.join(' and ')} opened. Find out why before you switch it back on.` : at.servers.every((id) => DC.powered(dev(id))) ? 'All four have power. Wait until they have started.' : 'Some render servers still have no power.';
      },
      hint(at) { return bare(at) ? 'Tap its power inlet, then an orange outlet on strip B.' : planned(at).A > amps() * 1.1 ? 'All of them hang on strip A, and strip B is almost empty. Unplug this one from A.' : jam(at) ? 'Starting takes a short surge of power. Let this rack start its servers one by one, then reset the breaker.' : 'Now tap the switch at the top of strip A and reset its breaker. If it is still hot, wait a moment.'; },
      spot(at) {
        const d = bare(at), hand = DC.scenes && DC.scenes.rack.armed; if (d) return hand && DC.owner(hand).id === d.id ? { id: free('B', d) } : { id: d.id + ':psu1' };
        if (planned(at).A > amps() * 1.1) { const x = at.servers.map(dev).reverse().find((q) => DC.inlets(q).some((k) => k.from && DC.owner(k.from).id === at.strip)), c = x && DC.cableAt(x.id + ':psu1'); return c && DC.selected === c.id ? { button: 'unplug' } : { id: x ? x.id + ':psu1' : at.strip }; }
        if (jam(at)) return { open: at.rack, button: 'sequence' };
        const shut = ['A', 'B'].map((s) => DC.strip(at.rack, s)).filter((s) => s.tripped).map((s) => s.id), to = shut.includes(DC.selected) || !shut.length ? DC.selected : shut[0]; return shut.length && DC.selected === to ? { button: 'reset' } : { id: to && shut.length ? to : at.strip, top: 90 };
      },
      fix(at) {
        G.act({ do: 'sequence', target: at.rack, on: true }); // or all four start in the same instant and open it again
        for (const id of [at.sw, ...at.servers]) { const d = dev(id); if (DC.wants(d).length) DC.act.cableUp(id); if (!d.on) d.on = true; } // the second supply of each goes to strip B
        for (const s of ['A', 'B']) { const st = DC.strip(at.rack, s); if (st.tripped) DC.act.reset(st.id); }
      },
    },
    {
      id: 'address', n: 'A library with half a catalogue', d: 'One of two servers has been unreachable since last night’s maintenance.', goal: 'Get the library back online', back: 'The library is back online', lesson: 'A machine only talks directly to addresses in its own network. One wrong digit puts it, and its way out, somewhere else.',
      build() {
        const r = put('router', 'Router', 2, ['A', 'B']), sw = put('switch', 'Switch', 4, ['A']), web = put('compute', 'Website server', 6, ['A', 'B']), cat = put('compute', 'Catalogue server', 8, ['A', 'B']);
        wire(`${r.id}:wan`, `${S().devices.find((d) => d.kind === 'carrier').id}:line1`); wire(`${sw.id}:up1`, `${r.id}:lan1`); wire(`${web.id}:eth1`, `${sw.id}:p1`); wire(`${cat.id}:eth1`, `${sw.id}:p3`);
        must(DC.net.setHost(web.id, { mode: 'static', ip: '10.0.10.20', prefix: 24, gw: '10.0.10.1' })); must(DC.net.setHost(cat.id, { mode: 'static', ip: '10.0.10.21', prefix: 24, gw: '10.0.10.1' })); rent('The town library', 16, true); run(20);
        must(DC.net.setHost(cat.id, { mode: 'static', ip: '10.0.1.21', prefix: 24, gw: '10.0.10.1' })); run(1); return { server: cat.id, servers: [web.id, cat.id], sw: sw.id, need: [r.id, sw.id, web.id, cat.id] };
      },
      done: (at) => online(at.servers),
      say: (at) => { const r = DC.net.ping(at.server); return DC.running(dev(at.server)) && r && !r.ok ? 'The website server works, the catalogue server does not. Compare the two.' : 'Wait until both servers are online.'; },
      hint: (at) => (DC.view && DC.view.name === 'network' ? 'Every server here has an address that starts with 10.0.10. Correct it under Address and save.' : 'Open the Network screen and look at the catalogue server.'),
      spot: (at) => ({ net: at.server }),
      fix(at) { DC.net.setHost(at.server, { mode: 'static', ip: '10.0.10.21', prefix: 24, gw: '10.0.10.1' }); for (const id of at.need) { const d = dev(id); if (DC.wants(d).length) DC.act.cableUp(id); if (!d.on) DC.act.power(id, true); } },
    },
  ];
  const amps = () => DC.rules.breakerWatts / 230, load = (at, s) => { const R = G.st.racks[at.rack]; return R ? R.feeds[s].g[0].a : 0; };
  const bare = (at) => at.servers.map(dev).reverse().find((d) => !DC.inlets(d).some((i) => i.from)); // a server somebody just unplugged
  /* more servers waiting behind an open breaker than can start in the same instant */
  const jam = (at) => { const R = G.st.racks[at.rack], most = planned(at); return !!R && !R.seq && !bare(at) && Math.max(most.A, most.B) <= amps() * 1.1 && ['A', 'B'].some((s) => DC.strip(at.rack, s).tripped && at.servers.map(dev).filter((d) => d.on && !DC.powered(d) && DC.inlets(d).some((i) => i.from && DC.owner(i.from).side === s)).length > PLANT.together(amps())); };
  /* amps each strip would carry with everything on, from the cords as they are now */
  const planned = (at) => { const out = { A: 0, B: 0 }; for (const id of at.need) { const d = dev(id), k = DC.kind(d), from = DC.inlets(d).filter((i) => i.from).map((i) => DC.owner(i.from).side); for (const s of from) out[s] += (k.idle + (k.max - k.idle) * DC.busy(d)) / 230 / from.length; } return out; };

  /* Build one in the current save slot. The caller has already put the player's own game away. */
  function build(id) {
    const m = LIST.find((x) => x.id === id); DC.setRules(rules()); DC.newGame(); for (const d of DC.loose()) DC.place.remove(d.id); Object.assign(S(), { offers: [], offerIn: 1e9 });
    const at = m.build(); for (const c of S().cables) c.tidy = true; S().cash = DC.rules.startCash; S().hours = 9; DC.changed('new'); DC.forget(); return { ...m, at };
  }
  const whole = (m) => m.at.need.every((id) => DC.device(id) && DC.device(id).rack);
  return { LIST, build, whole, run, planned };
})(typeof window !== 'undefined' ? window : globalThis);
if (typeof module !== 'undefined') module.exports = RESCUE;

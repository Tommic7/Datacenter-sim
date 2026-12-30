/* Five-minute rescues: small datacenters that are already broken, each with one goal. The breakage is played out by the
   same simulation as the rest of the game, so nothing about it is faked and any real repair counts. No drawing, so Node can test it.
   A new one is one entry in LIST: { id, n: name, d: one line, goal, back: line when solved, lesson, stop: ids of machines it cannot do without,
     teaches: what a step of "What went wrong" looks like when this rescue practises it, home: scene it starts in (rack), rules: what differs from rules() below,
     quiet: nobody is offline when it starts, build() -> { ... } kept as `at`, done(at), over(at) a line when it can no longer be won,
     say(at) one line on how it stands, hint(at), spot(at) what to point at: { id, top: only this many mm of it } in the rack, { room | power | service: id in that scene },
       { net: a machine on the map, el: a control on its card }, then: a second place in that scene once the first was tapped, each with an optional { button } to press once it is selected, or { open: rack, button } on that rack's card,
     fix(at) one attempt at the whole repair, tried again until it is done } */
const RESCUE = (function (root) {
  'use strict';
  const DC = root.DC, G = DC.plant, S = () => DC.state;
  const rules = () => ({ ...(typeof MODE === 'undefined' ? {} : { detail: MODE.rules.detail }), delivery: 24, income: 0, energyPrice: 0, startCash: 400, graceHours: Infinity, offerEvery: 1e9, breakerWatts: 2300, speed: 5, boot: 60, breakers: true, heat: true, throttle: true, outages: 0, genFail: 0, faultRate: 0, maxFaults: 0, spares: true, autoRepair: false, warnEarly: false, autoCable: false, technician: 0, oneStep: false, rhythm: false, tugOut: false, money: true, customers: true, time: true });

  /* ---------- setting the scene ---------- */
  const must = (r) => { if (!r.ok) throw new Error(r.why); return r; }, rack = () => S().racks[0];
  const free = (side, d) => { const st = DC.strip(d.rack, side), y = d.slot * DC.U; return DC.kind(st).ports.map((p) => `${st.id}:${p.id}`).filter((r) => !DC.cableAt(r)).sort((a, b) => Math.abs(DC.port(a).y + 60 - y) - Math.abs(DC.port(b).y + 60 - y))[0]; };
  const cord = (d, n, side) => must(DC.act.connect(`${d.id}:psu${n}`, free(side, d))), wire = (a, b) => must(DC.act.connect(a, b)).cable;
  const put = (kind, name, slot, sides, r = rack()) => { const d = DC.place.device(kind, { name, rack: r.id, slot }); sides.forEach((s, i) => cord(d, i + 1, s)); d.on = true; return d; };
  const run = (seconds) => { for (let i = 0; i < seconds * 10; i++) { DC.emit('tick', { seconds: 0.1, hours: 0.1 }); if (i % 5 === 0) DC.story.look(); } DC.story.look(); };
  const rent = (who, compute, both) => S().contracts.push({ id: DC.id('k'), who, compute, storage: 0, both: !!both, pays: 0, left: 0, down: 0, since: 0 });
  const online = (list) => list.every((d) => DC.device(d) && DC.online(DC.device(d))), dev = (id) => DC.device(id);
  const ownFix = (id) => { const c = DC.cable(id); if (c && c.dirt) DC.act.clean(id); };

  const LIST = [
    {
      id: 'fibre', teaches: /^netnolight/, n: 'A clinic without its bookings', d: 'Every machine is running, but nobody can reach them.', goal: 'Get the clinic back online', back: 'The clinic is back online', lesson: 'A machine can run perfectly and still be cut off. The small lights beside the ports show which cable is dead.',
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
      id: 'breaker', teaches: /^brk(?!.*started at once)/, n: 'A film studio in the dark', d: 'Four render servers stopped at once, the night before a premiere.', goal: 'Keep all four render servers running', back: 'The film studio is rendering again', lesson: 'Resetting a breaker does not cure what opened it. Spread the load over both strips first.',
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
      id: 'address', teaches: /^net(?!nolight|unplugged|storm|swoff)/, n: 'A library with half a catalogue', d: 'One of two servers has been unreachable since last night’s maintenance.', goal: 'Get the library back online', back: 'The library is back online', lesson: 'A machine only talks directly to addresses in its own network. One wrong digit puts it, and its way out, somewhere else.',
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
    {
      id: 'blackout', teaches: /started at once|^(grid|gen|batt)/, n: 'A hotel in the dark', d: 'The street has had no power for hours, and now the batteries are flat too.', goal: 'Get the hotel running again', back: 'The hotel has its lights and its bookings back', lesson: 'After a long power cut, do not let everything wake at once. Bring power back first, then the machines, one by one.',
      build() {
        const sw = put('switch', 'Switch', 2, ['A']); wire(`${sw.id}:up1`, `${S().devices.find((d) => d.kind === 'carrier').id}:line1`);
        const list = ['Front desk', 'Bookings', 'Door locks', 'Kitchen', 'Guest Wi-Fi'].map((n, i) => { const d = put('compute', n, 4 + i * 2, ['A', 'B']); wire(`${d.id}:eth1`, `${sw.id}:p${i * 2 + 1}`); return d; });
        rent('The harbour hotel', 40); run(20); const st = G.st, fault = (id, t) => PLANT.faults.get(id).start(st, G.room(), t, 1); fault('grid', 'grid'); fault('generator', '0'); st.gens[1].fuel = 0; run(4); for (const s of ['A', 'B']) st.feeds[s].batt = 0.001; run(8);
        return { rack: rack().id, sw: sw.id, servers: list.map((d) => d.id), need: [sw.id, ...list.map((d) => d.id)] };
      },
      done: (at) => G.st.bus && online(at.need),
      say(at) {
        const st = G.st, turning = st.gens.some((e) => e.state === 'crank'), shut = shutOf(at);
        return !st.bus ? (turning ? 'A generator is cranking. Give it a few seconds.' : 'The grid is out, the batteries are flat and both generators stand still. Start in the power room.')
          : shut.length ? (shut.some((s) => s.surge) ? `There is power, but breaker${shut.length > 1 ? 's' : ''} ${shut.map((s) => s.side).join(' and ')} opened. Everything tried to start in the same instant.` : 'There is power, but a breaker in the rack is open.') : 'There is power. Wait until every machine has started.';
      },
      hint: (at) => (!G.st.bus ? (G.st.gens.some((e) => e.state === 'crank') ? 'It needs about ten seconds to come up to speed.' : 'Generator 2 only needs fuel. Tap it and refuel it.') : jam(at) ? 'Starting takes a short surge of power. Let this rack start its machines one by one.' : shutOf(at).length ? 'Now reset the breakers. The switch goes first, then one server after another.' : 'One after another they come back. Nothing left to do.'),
      spot: (at) => (!G.st.bus ? (G.st.gens.some((e) => e.state === 'crank') ? null : { power: 'gen/1', then: 'button/Refuel' }) : jam(at) ? { open: at.rack, button: 'sequence' } : !shutOf(at).length ? null : G.st.racks[at.rack].seq && shutOf(at).every((s) => s.surge) ? { open: at.rack, button: 'reset-rack' } : { id: shutOf(at)[0].id, top: 90, button: 'main' }),
      fix(at) { G.act({ do: 'sequence', target: at.rack, on: true }); if (!G.st.gens[1].fuel) G.act({ do: 'refuel', target: '1' }); if (!G.st.bus) return; for (const s of shutOf(at)) DC.act.reset(s.id); for (const id of at.need) { const d = dev(id); if (DC.wants(d).length) DC.act.cableUp(id); d.on = true; } },
    },
    {
      id: 'heat', teaches: /^(tile|warm|cool|still|off|clog|wave)/, home: 'room', rules: { speed: 15, breakerWatts: 3680 }, n: 'An observatory that keeps nodding off', d: 'Its servers switch themselves off, come back, and switch off again. All night long.', goal: 'Keep all four servers awake', back: 'The observatory sees the stars again', lesson: 'Servers breathe in at the front and out at the back. Every rack needs a vent in front, or it lives on its neighbour’s hot air.',
      build() {
        const r = rack(), sw = put('switch', 'Switch', 20, ['A']); const two = DC.place.rack(3, 2.4, 'down', 24); r.y = 0.3; wire(`${sw.id}:up1`, `${S().devices.find((d) => d.kind === 'carrier').id}:line1`); // a second row in front of the first, and it got all the vents
        const list = ['Telescope', 'Star map', 'Weather', 'Archive'].map((n, i) => { const d = put('compute', n, 4 + i * 2, ['A', 'B']); wire(`${d.id}:eth1`, `${sw.id}:p${i * 2 + 1}`); return d; });
        ['Dome motor', 'Camera'].forEach((n, i) => { const d = put('compute', n, 4 + i * 2, ['A', 'B'], two); wire(`${d.id}:eth1`, `${sw.id}:p${i * 2 + 9}`); list.push(d); });
        rent('The observatory', 48); DC.setRules({ ...DC.rules, heat: false }); run(8); DC.setRules({ ...DC.rules, heat: true }); for (let i = 0; i < 90 && !DC.story.on; i++) run(1); run(1);
        return { rack: r.id, servers: list.slice(0, 4).map((d) => d.id), need: [sw.id, ...list.map((d) => d.id)] };
      },
      done: (at) => online(at.need) && settles(at) <= 32,
      say(at) {
        const R = G.st.racks[at.rack], hot = at.servers.filter((id) => (PLANT.unit(G.st, id) || {}).state === 'hot').length;
        const down = at.need.map(dev).find((d) => !d.on || !DC.powered(d)); return down ? `${down.name} is ${down.on ? 'without power' : 'switched off'}. The observatory needs all of them.` : settles(at) <= 32 ? 'Cold air reaches the servers now. Wait until they have cooled down and started.' : hot ? `${hot === 1 ? 'One server' : NUMBER[hot]} shut down at ${Math.round(R.top)} degrees. The other rack is fine, so why not this one?` : `The top of ${DC.rack(at.rack).name} is at ${Math.round(R.top)} degrees and rising.`;
      },
      hint: (at) => (settles(at) <= 32 ? 'That was it. Speed the clock up if you like.' : DC.selected === `tile:${coldSpot(at)}` ? 'The servers breathe in here. Fit a vent tile, so cold air comes up on this side.' : 'Rack A gets no cold air. All it can breathe is what comes out of the back of Rack B. Tap the floor in front of it.'),
      spot: (at) => (settles(at) <= 32 ? null : { room: `tile:${coldSpot(at)}`, button: 'main' }),
      fix(at) { if (settles(at) > 32) { const [x, y] = coldSpot(at).split(',').map(Number); if (!S().vents[`${x},${y}`]) DC.act.vent(x, y); } for (const id of at.need) { const d = dev(id); if (DC.wants(d).length) DC.act.cableUp(id); d.on = true; } },
    },
    {
      id: 'disk', teaches: /^(part.*disk|lost)/, quiet: true, rules: { speed: 15 }, n: 'Thirty years of wildlife photos', d: 'Two disks are dead and a third sounds wrong. There is no copy anywhere else.', goal: 'Save the photos and mend every disk', back: 'Every photo is still there', lesson: 'A server with two dead disks has nothing left to lose. Swap the dead ones, wait until a new disk is filled, and only then touch the worn one.',
      build() {
        const sw = put('switch', 'Switch', 2, ['A']), box = put('storage', 'Photo archive', 5, ['A', 'B']); wire(`${sw.id}:up1`, `${S().devices.find((d) => d.kind === 'carrier').id}:line1`); wire(`${box.id}:eth1`, `${sw.id}:p1`); S().contracts.push({ id: DC.id('k'), who: 'A wildlife photographer', compute: 0, storage: 120, both: false, pays: 0, left: 0, down: 0, since: 0 }); run(8);
        const p = G.st.units[box.id].parts.disk; for (const i of [2, 7]) PLANT.faults.get('disk').start(G.st, G.room(), box.id, 1, i); Object.assign(p[9], { s: 'warn', t: 1e9 }); G.st.spares.disk = 3; run(1); return { server: box.id, servers: [box.id], need: [sw.id, box.id] }; // it holds for as long as you need: waiting is right here
      },
      over: (at) => (disks(at).lost ? 'That was one disk too many, and the photos are gone.' : ''),
      done: (at) => !disks(at).lost && disks(at).all.every((p) => p.s === 'ok') && online(at.servers),
      say(at) {
        const { dead, fresh, worn } = disks(at), gone = dead.length + fresh.length;
        return gone >= 2 && dead.length ? 'This server survives two lost disks, and two are lost. A third would take everything with it.' : dead.length ? 'There is room for one mistake again. Fill the empty places.' : fresh.length >= 2 ? 'The new disks are being filled from the others. Until one is done, nothing else may go.' : worn.length ? 'One new disk is filled, so you can spare one again. The worn disk is still in there.' : 'All disks are good. Wait until the last one is filled.';
      },
      hint(at) { const { dead, fresh, worn, next } = disks(at), u = G.st.units[at.server]; return next < 0 ? (worn.length ? `Leave disk ${worn[0] + 1} alone for now. Wait until a new disk is filled, ${Math.max(1, Math.round((300 / DC.rules.speed - u.rebuild)))} seconds to go.` : 'Just let it finish.') : view() !== 'service' ? 'Tap the photo archive and open its lid.' : disks(at).all[next].s === 'empty' ? `Push a spare disk into place ${next + 1}.` : `${dead.length ? `Disk ${next + 1} is dead` : `Now disk ${next + 1} can go`}. Tap it, then press Swap. Or pull it out and push a spare in.`; },
      spot(at) { const { next } = disks(at); return view() !== 'service' ? { id: at.server, button: 'lid' } : next < 0 ? null : { service: 'disk/' + next }; },
      fix(at) { const { next } = disks(at), a = { target: at.server, kind: 'disk', slot: next }; for (const id of at.need) { const d = dev(id); if (DC.wants(d).length) DC.act.cableUp(id); d.on = true; } if (next < 0) return; if (disks(at).all[next].s !== 'empty') G.act({ do: 'pull', ...a }); if (!(G.st.spares.disk > 0)) G.st.spares.disk = 1; G.act({ do: 'insert', ...a }); },
    },
    {
      id: 'neighbours', teaches: /^$/, quiet: true, home: 'network', n: 'A notary with curious neighbours', d: 'Somebody at the gym opened a stranger’s will. All of them share one network.', goal: 'Get the notary a network without neighbours', back: 'The notary’s papers are private again', lesson: 'Machines in one network can all knock on each other’s door. Give each customer its own, and remember that an address belongs to one network.',
      build() {
        const r = put('router', 'Router', 2, ['A', 'B']), sw = put('switch', 'Switch', 4, ['A']), names = ['Wills', 'Gym', 'Deeds', 'Hair salon'], list = names.map((n, i) => put('compute', n, 6 + i * 2, ['A', 'B']));
        wire(`${r.id}:wan`, `${S().devices.find((d) => d.kind === 'carrier').id}:line1`); wire(`${sw.id}:up1`, `${r.id}:lan1`); list.forEach((d, i) => wire(`${d.id}:eth1`, `${sw.id}:p${i * 2 + 1}`)); must(DC.net.addNet('Private'));
        for (const i of [2, 3]) must(DC.net.setHost(list[i].id, { mode: 'static', ip: `10.0.10.${29 + i}`, prefix: 24, gw: '10.0.10.1' })); // typed in by hand once: moving these takes one step more
        rent('The notary', 16); rent('The gym', 8); rent('The hair salon', 8); run(20); const [a, b, c, d] = list.map((x) => x.id); return { sw: sw.id, mine: [a, c], theirs: [b, d], servers: list.map((x) => x.id), net: DC.net.cfg.nets.at(-1).id, need: [r.id, sw.id, ...list.map((x) => x.id)] };
      },
      done: (at) => online(at.servers) && !shared(at).length,
      say(at) {
        const off = at.servers.find((id) => !DC.online(dev(id))), near = shared(at);
        return off ? `${dev(off).name} is offline now: ${DC.needs(dev(off)).toLowerCase()}.` : near.length ? `${near.map((id) => dev(id).name).join(' and ')} can still be found by the notary’s neighbours. Everybody has to stay online.` : 'Nobody else is left in there.';
      },
      hint(at) { const off = at.servers.find((id) => DC.running(dev(id)) && !DC.online(dev(id))), next = shared(at)[0]; return off ? `${dev(off).name} still has an address from its old network. Open Address and choose Automatic.` : next ? `Each port of the switch belongs to a network. Put ${dev(next).name} in Private.` : 'Done. Everybody is online and the notary is alone.'; },
      spot(at) { const off = at.servers.find((id) => DC.running(dev(id)) && !DC.online(dev(id))), next = shared(at)[0]; return off ? { net: off, el: '#card .seg button' } : next ? { net: at.sw, el: `#card select[aria-label="Network for ${DC.port(portOf(next)).label}"]` } : null; },
      fix(at) { for (const id of at.need) { const d = dev(id); if (DC.wants(d).length) DC.act.cableUp(id); if (!d.on) DC.act.power(id, true); } for (const id of at.mine) if (portOf(id)) { if (DC.net.cfg.nets.some((n) => n.id === at.net)) DC.net.setPort(portOf(id), at.net); DC.net.setHost(id, { mode: 'dhcp' }); } for (const id of at.theirs) if (portOf(id)) { DC.net.setPort(portOf(id), 10); DC.net.setHost(id, { mode: 'dhcp' }); } },
    },
  ];
  const NUMBER = ['No server', 'One server', 'Two servers', 'Three servers', 'All four servers'], view = () => (DC.view ? DC.view.name : '');
  const shutOf = (at) => ['A', 'B'].map((s) => DC.strip(at.rack, s)).filter((s) => s.tripped);
  /* how warm the top of the rack ends up with everything running, from where the vents and the front are now */
  const settles = (at) => { const r = G.room().racks.find((x) => x.id === at.rack); if (!r) return 99; const kw = r.gear.reduce((n, g) => n + g.watts, 0) / 1000, want = PLANT.need(kw), cold = Object.values(G.st.coolers).some((c) => c.flow > 0); return PLANT.air(kw, r.openU, Math.max(cold ? Math.min(want, r.tiles * 900) : 0, want * (cold ? 0.62 : 0.45)) / PLANT.TILE, G.st.cold, 1, r.breath).top; };
  /* the floor tile right in front of the rack, on the side where its servers breathe in */
  const coldSpot = (at) => { const r = DC.rack(at.rack), T = DC.ROOM.tile; return `${Math.floor((r.x + DC.RACK.w / 2 + 0.05) / T)},${Math.max(0, Math.min(8, Math.floor((r.facing === 'down' ? r.y + DC.RACK.d + 0.45 : r.y - 0.45) / T)))}`; };
  const disks = (at) => { const u = G.st.units[at.server] || { parts: { disk: [] } }, all = u.parts.disk, of = (...s) => all.map((p, i) => i).filter((i) => s.includes(all[i].s)), dead = of('empty', 'dead').sort((a, b) => (all[b].s === 'empty') - (all[a].s === 'empty')), fresh = of('new'), worn = of('warn'); return { lost: !!u.lost, all, dead, fresh, worn, next: dead.length ? dead[0] : worn.length && fresh.length < 2 ? worn[0] : -1 }; };
  const portOf = (id) => { const c = DC.cableAt(id + ':eth1') || DC.cableAt(id + ':eth2'); return c ? (c.a.startsWith(id + ':') ? c.b : c.a) : null; }; // the switch port at the other end
  const netOf = (id) => { const n = DC.net.now(), i = n.iface(id); return i ? n.vlanOf(i) : null; };
  const shared = (at) => { const theirs = at.theirs.map(netOf).filter((v) => v != null); return at.mine.filter((id) => theirs.includes(netOf(id))); }; // the notary's servers that a neighbour can still find
  const amps = () => DC.rules.breakerWatts / 230, load = (at, s) => { const R = G.st.racks[at.rack]; return R ? R.feeds[s].g[0].a : 0; };
  const bare = (at) => at.servers.map(dev).reverse().find((d) => !DC.inlets(d).some((i) => i.from)); // a server somebody just unplugged
  /* more servers waiting behind an open breaker than can start in the same instant */
  const jam = (at) => { const R = G.st.racks[at.rack], most = planned(at); return !!R && !R.seq && !bare(at) && Math.max(most.A, most.B) <= amps() * 1.1 && ['A', 'B'].some((s) => DC.strip(at.rack, s).tripped && at.servers.map(dev).filter((d) => d.on && !DC.powered(d) && DC.inlets(d).some((i) => i.from && DC.owner(i.from).side === s)).length > PLANT.together(amps())); };
  /* amps each strip would carry with everything on, from the cords as they are now */
  const planned = (at) => { const out = { A: 0, B: 0 }; for (const id of at.need) { const d = dev(id), k = DC.kind(d), from = DC.inlets(d).filter((i) => i.from).map((i) => DC.owner(i.from).side); for (const s of from) out[s] += (k.idle + (k.max - k.idle) * DC.busy(d)) / 230 / from.length; } return out; };

  /* Build one in the current save slot. The caller has already put the player's own game away. */
  function build(id) {
    const m = LIST.find((x) => x.id === id); at0(m); DC.newGame(); for (const d of DC.loose()) DC.place.remove(d.id); Object.assign(S(), { offers: [], offerIn: 1e9 });
    const at = m.build(); for (const c of S().cables) c.tidy = true; S().cash = DC.rules.startCash; S().hours = 9; DC.changed('new'); DC.forget(); return { ...m, at };
  }
  const at0 = (m) => DC.setRules({ ...rules(), ...m.rules });
  /* What has been solved, with the best time in seconds, or 0 when it was solved with help. Kept outside the saves, so every mode shares it. */
  const KEY = 'coldaisle.rescues'; let mine = {};
  const best = () => { try { return JSON.parse(root.localStorage.getItem(KEY) || '{}'); } catch { return mine; } };
  const keep = (id, s) => { const all = best(), was = all[id]; all[id] = s == null ? was || 0 : was ? Math.min(was, s) : s; mine = all; try { root.localStorage.setItem(KEY, JSON.stringify(all)); } catch { /* private window */ } };
  const solved = () => LIST.map((m) => m.id).filter((id) => id in best());
  /* the rescue that practises what a chain of causes was about, or null */
  const like = (chain) => { for (const s of chain ? chain.steps : []) { const m = LIST.find((x) => x.teaches.test(`${s.key} ${s.text}`)); if (m) return m; } return null; };
  const whole = (m) => m.at.need.every((id) => DC.device(id) && DC.device(id).rack);
  return { LIST, build, whole, run, planned, best, keep, solved, like };
})(typeof window !== 'undefined' ? window : globalThis);
if (typeof module !== 'undefined') module.exports = RESCUE;

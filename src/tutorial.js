/* The tutorial: a small datacenter of its own, so the player's real one is never touched. */
(function () {
  'use strict';
  const DC = window.DC, view = DC.view, U = DC.U, phone = () => view.phone || DC.sideways(), scene = () => DC.scenes.rack;
  const RULES = { ...MODE.rulesOf('real'), delivery: 2, startCash: 24000, graceHours: Infinity, offerEvery: 1e9, breakerWatts: 3680, boot: 15, rhythm: false, outages: 0, faultRate: 0, maxFaults: 0, breakers: false, technician: 0 };
  let running = false;

  /* with plant.js in the game a feed fails through its battery unit, because the plant decides which feeds are up */
  const feedA = (up) => { const f = DC.plantFaults && DC.plantFaults().find((x) => x.id === 'ups'); if (f) f[up ? 'stop' : 'start']('A'); else { DC.state.feeds.A.up = up; DC.changed('power'); } };

  /* the two machines; if one was sold along the way, another turns up */
  const machine = (kind, name) => DC.state.devices.find((d) => d.kind === kind) || DC.place.device(kind, { name });
  const sw = () => machine('switch', 'Switch 1'), srv = () => machine('compute', 'Compute server 1');
  const rack = () => DC.state.racks[0].id, strip = (s) => DC.strip(rack(), s);
  const cords = (d) => DC.inlets(d).filter((i) => i.from), sides = (d) => cords(d).map((i) => DC.owner(i.from).side);
  const wired = (d) => DC.cablesOf(d.id).some((c) => c.type !== 'power');

  /* "Do it for me": also puts back anything an earlier step needs */
  const fit = (d) => { if (!d.rack) DC.act.mount(d.id, rack()); };
  const outlet = (side, d) => { const st = strip(side), want = d.slot * U + 20; return DC.kind(st).ports.map((p) => `${st.id}:${p.id}`).filter((r) => !DC.cableAt(r)).sort((a, b) => Math.abs(DC.port(a).y + 60 - want) - Math.abs(DC.port(b).y + 60 - want))[0]; };
  const freeInlet = (d) => (DC.inlets(d).find((i) => !i.from) || {}).ref;
  const plug = (d, side) => { fit(d); if (freeInlet(d) && !sides(d).includes(side)) DC.act.connect(freeInlet(d), outlet(side, d)); };
  const net = (d) => { fit(d); const ref = DC.wants(d).find((r) => DC.port(r).type !== 'c14'); if (ref) { const to = DC.findPort(ref); if (to) DC.act.connect(ref, to); } };
  const on = (d) => { if (!d.on) DC.act.power(d.id, true); if (!DC.state.speed) DC.state.speed = 1; }; // a paused machine never finishes starting

  /* bring the ports of one cable into view, from behind. A phone is too narrow for both ends of a long one, so it
     shows the first end, and moves to the other once the cable is in hand */
  const around = (refs) => { const b = refs.map((r) => scene().rect(r)).filter(Boolean); if (!b.length) return null; const x = Math.min(...b.map((q) => q.x)), y = Math.min(...b.map((q) => q.y)), X = Math.max(...b.map((q) => q.x + q.w)), Y = Math.max(...b.map((q) => q.y + q.h)); return { x: x - 24, y: y - 30, w: X - x + 48, h: Y - y + 60 }; };
  let close = false; // showing one end only
  const near = (ref) => { const q = scene().rect(ref); close = true; if (q) DC.fit({ x: q.x + q.w / 2 - 130, y: q.y + q.h / 2 - 70, w: 260, h: 140 }); };
  const tooWide = (box) => { const i = view.inset; return phone() && Math.min((view.w - i.l - i.r) / (box.w + 28), (view.h - i.t - i.b) / (box.h + 28)) < 0.75; };
  const frame = (...refs) => {
    const s = scene(); DC.openSheet(null); DC.go('rack', { rack: rack(), stay: true }); if (s.face !== 'rear') s.turn('rear'); if (phone()) DC.select(null);
    refs = refs.filter(Boolean); close = false; const box = around(refs); if (!box) DC.fit(); else if (tooWide(box)) near(refs[0]); else DC.fit(box);
  };
  /* point at the first end of a cable, then at the other once it is in hand */
  let aim = null;
  const next = (a, b) => () => {
    const from = a(), armed = scene().armed; if (view.name !== 'rack' || !from) return null;
    const to = b(), held = !!armed && armed.split(':')[0] === from.split(':')[0], ref = held ? to : from;
    if (ref !== aim) { aim = ref; const box = to && around([from, to]); if (box && (close || tooWide(box))) near(ref); } return ref;
  };
  const look = (d) => { DC.openSheet(null); if (phone() || d.rack) DC.focus(d.id); else { DC.go('rack', { rack: rack() }); DC.select(d.id); DC.fit(); } };
  const lift = (get, t, p) => ({ t, p: () => (phone() ? `${p} Press Fit in ${DC.rack(rack()).name}.` : `${p} Drag it into a free space in the rack, or press Fit in ${DC.rack(rack()).name}.`), at: () => (view.name === 'rack' && DC.selected !== get().id ? get().id : null), el: () => (DC.selected === get().id ? '#card [data-act=mount]' : null), go: () => look(get()), done: () => !!get().rack, help: () => fit(get()) });
  const cord = (get, side, t, p) => { const a = () => freeInlet(get()), b = () => outlet(side, get()); return { t, p, clear: true, at: next(a, b), go: () => frame(a(), b()), done: () => (side === 'A' ? cords(get()).length > 0 : new Set(sides(get())).size > 1), help: () => plug(get(), side) }; };
  const wire = (get, t, p) => { const a = () => DC.wants(get()).find((r) => DC.port(r).type !== 'c14'), b = () => a() && DC.findPort(a()); return { t, p, clear: true, at: next(a, b), go: () => frame(a(), b()), done: () => wired(get()), help: () => net(get()) }; };
  const start = (get, t, p) => ({ t, p: () => (get().on ? 'It checks itself first. This takes a few seconds.' : p), el: () => (!get().on && DC.selected === get().id ? '#card [data-act=power]' : null), at: () => (get().on || DC.selected === get().id ? null : get().id), go: () => { DC.focus(get().id); if (!phone()) DC.fit(); }, done: () => DC.online(get()), help: () => { plug(get(), 'A'); net(get()); on(get()); } });
  let moved = 0;

  const STEPS = () => [
    { t: 'Look around', p: () => (phone() ? 'This is the back of your first rack. Drag an empty spot to move, and pinch to zoom.' : 'This is the back of your first rack. Drag an empty spot to move, and scroll to zoom.'), enter: () => { moved = 0; MODE.home(); }, done: () => moved && !view.framed, help: () => { view.framed = null; DC.zoom(1.3); moved = 1; } },
    lift(sw, 'Fit the switch', 'A switch joins your machines into one network.'),
    cord(sw, 'A', 'Give it power', 'Tap its power inlet, then a blue outlet on strip A. You can also drag from one to the other.'),
    wire(sw, 'Connect it to the internet', 'Tap a fibre port on the switch, then a line on the carrier panel at the top.'),
    start(sw, 'Switch it on', 'Lights mean it is running.'),
    lift(srv, 'Fit the server', 'This is the machine that customers rent.'),
    cord(srv, 'A', 'First power cord', 'Tap the first power supply, then a blue outlet on strip A.'),
    cord(srv, 'B', 'Second power cord', 'Tap the other supply, then an orange outlet on strip B. If one feed fails, the other carries on.'),
    wire(srv, 'Join the network', 'Tap network port 1, then any free port on the switch.'),
    start(srv, 'Start the server', 'It will be online a moment later.'),
    { t: 'Take your first customer', p: 'Open Customers and accept the offer. They pay as long as the server stays online.', el: () => (document.querySelector('#sheet:not([hidden]) [data-act=accept]') ? '#sheet [data-act=accept]' : '#dock [data-dock=customers]'), go: () => DC.openSheet('customers'), done: () => DC.state.contracts.length > 0, help: () => { const o = DC.state.offers[0]; if (o) DC.act.accept(o.id); DC.openSheet(null); } },
    { t: 'Feed A has failed', clear: () => !cords(sw()).length, enter: () => { aim = null; DC.openSheet(null); feedA(false); },
      p: () => (!cords(sw()).length ? 'Now tap the switch’s power inlet, then an orange outlet on strip B.' : sides(sw())[0] === 'B' ? 'The switch has power again and is starting up.' : phone() ? 'The server lives on through feed B. The switch has one cord and went dark. Tap its power plug, then Unplug.' : 'The server lives on through feed B, but the switch has one cord and went dark. Drag its plug from the blue strip to an orange outlet.'),
      el: () => { const c = DC.cableAt(`${sw().id}:psu1`); return c && sides(sw())[0] === 'A' && DC.selected === c.id ? '#card footer .main' : null; },
      at: () => { if (view.name !== 'rack' || sides(sw())[0] === 'B') return null; const c = cords(sw())[0]; return c ? (phone() ? c.ref : c.from) : next(() => freeInlet(sw()), () => outlet('B', sw()))(); },
      go: () => { const c = cords(sw())[0]; frame(`${sw().id}:psu1`, c && !phone() ? c.from : null, outlet('B', sw())); },
      done: () => DC.online(sw()) && DC.online(srv()), help: () => { const c = DC.cableAt(`${sw().id}:psu1`); if (c && DC.owner(DC.other(c, `${sw().id}:psu1`)).side === 'A') DC.act.unplug(c.id); plug(sw(), 'B'); net(sw()); on(sw()); plug(srv(), 'B'); net(srv()); on(srv()); } },
    { t: 'Order another server', p: 'Everyone is back online, and feed A is repaired. Open the Shop and order a compute server.', enter: () => { feedA(true); }, el: () => (document.querySelector('#sheet:not([hidden]) [data-act=order-compute]') ? '#sheet [data-act=order-compute]' : '#dock [data-dock=shop]'), go: () => DC.openSheet('shop'), done: () => DC.state.orders.length > 0 || DC.state.devices.filter((d) => d.kind === 'compute').length > 1, help: () => { DC.act.order('compute'); DC.openSheet(null); } },
    { t: 'That is the whole job', p: 'Fit it, power it from both feeds, connect it, and keep it online. Now pick how you want to play.', enter: () => { DC.openSheet(null); DC.go('rack', { rack: rack() }); DC.select(null); DC.fit(); }, b: 'Choose a mode' },
  ];

  const play = () => {
    if (running) COACH.stop(); if (MODE.chosen) MODE.end(); DC.save(); running = true; moved = 0; DC.setRules(RULES); DC.slot = 'tutorial'; DC.newGame(); COACH.start(STEPS(), leave);
  };
  function leave(finished) { running = false; MODE.apply(); DC.slot = MODE.id; if (!DC.load()) DC.newGame(); MODE.home(); if (MODE.chosen) MODE.begin(); MODE.pick(finished); }
  DC.on('frame', () => { if (!running) return; if (!view.framed) moved = 1; for (const o of DC.state.offers) o.left = 240; }); // offers wait for slow readers
  MODE.ontutorial = play; DC.tutorial = { play, get on() { return running; } };
})();

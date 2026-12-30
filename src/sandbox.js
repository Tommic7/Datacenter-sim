/* Sandbox mode in the game: rules you can switch, events on purpose, saved layouts, quick building, and the Lab.
   The logic is in sandbox-core.js and lab.js. Everything here plugs in through the hooks in README.md. */
(function () {
  'use strict';
  const DC = window.DC, el = DC.el, button = DC.button, pal = DC.pal, view = DC.view, C = SandboxCore;
  const FLAG = 'coldaisle.sandbox', store = (() => { try { return window.localStorage; } catch { return { getItem: () => null, setItem() { throw new Error('no storage'); }, removeItem() {} }; } })();
  const FREE = { money: false, customers: false, delivery: 0, breakers: true, work: 55, hours: 1, boot: true, heat: true, wear: false };
  let on = false, rules = { ...FREE }, off = [];
  const S = () => DC.state;

  /* ---------- rules the player can change ---------- */
  const busy = DC.busy; DC.busy = (d) => (on ? rules.work / 100 : busy(d));
  /* boot, heat, faultRate and the rest are read by plant.js */
  function applyRules() { if (on) DC.setRules({ ...(typeof MODE === 'undefined' ? {} : MODE.rules), startCoolers: 2, money: rules.money, customers: rules.customers, delivery: rules.delivery, hoursPerSecond: rules.hours, ...(rules.breakers ? {} : { breakerWatts: 1e9 }), breakers: rules.breakers, heat: rules.heat, boot: rules.boot ? 60 : 0, faultRate: rules.wear ? 1 : 0, outages: 0, genFail: 0, spares: false }); DC.changed('rules'); }
  const setRule = (k, v) => { rules[k] = v; applyRules(); };

  /* ---------- events ---------- */
  const machines = () => S().devices.filter((d) => d.rack && DC.kind(d).max);
  const named = (l) => l.map((d) => ({ id: d.id, name: DC.rack(d.rack) && !d.name.startsWith(DC.rack(d.rack).name) ? `${d.name}, ${DC.rack(d.rack).name}` : d.name }));
  const feedDown = new Set(), broke = new Set();
  const OWN = [
    { id: 'feed', name: 'A power feed fails', group: 'power', note: 'Machines with cords on both feeds keep going, if their switch does', target: 'own-feed', start(t) { feedDown.add(t); S().feeds[t].up = false; DC.changed('power'); }, stop(t) { feedDown.delete(t); S().feeds[t].up = true; DC.changed('power'); } },
    { id: 'blackout', name: 'Blackout', group: 'power', note: 'Both feeds at once', start() { for (const t of ['A', 'B']) S().feeds[t].up = false; feedDown.add('all'); DC.changed('power'); }, stop() { feedDown.delete('all'); for (const t of ['A', 'B']) S().feeds[t].up = !feedDown.has(t); DC.changed('power'); } },
    { id: 'trip', name: 'A breaker trips', group: 'power', note: 'Lasts until you reset the strip', target: 'own-strip', start(t) { DC.device(t).tripped = true; DC.changed('power'); }, stop(t) { const d = DC.device(t); if (d) d.tripped = false; DC.changed('power'); }, over: (t) => !(DC.device(t) || {}).tripped },
    { id: 'broken', name: 'A machine breaks', group: 'hardware', note: 'It stops, whatever its power does', target: 'own-machine', start(t) { broke.add(t); DC.device(t).broken = true; DC.changed('device'); }, stop(t) { broke.delete(t); const d = DC.device(t); if (d) delete d.broken; DC.changed('device'); } },
  ];
  /* one-off: the cable really comes out, and stays out until someone plugs it back in */
  const LOOSE = { id: 'cable', name: 'A cable comes loose', group: 'hardware', note: 'Plug it back in yourself', target: 'own-cable', start(t) { const c = DC.cable(t); if (!c) return false; S().cables = S().cables.filter((x) => x !== c); DC.changed('cable'); DC.emit('unplugged', c); return true; } };
  /* Other files bring their own: DC.plantFaults() and DC.plantTargets(kind), with severity from 0 to 1. */
  const NOTE = { // in words a player can act on
    grid: 'Batteries carry the room until the generators run', generator: 'You notice only when the grid is down too', ups: 'Everything on that feed goes dark', battery: 'Harmless, until the grid goes down', breaker: 'Reset it in the rack', 'cooler-fan': 'No air moves until it is fixed', 'cooler-compressor': 'Air moves, but it isn’t cold', filter: 'Less cold air gets through',
    heatwave: 'The air handlers have to work harder', disk: 'A server can lose one and keep its data', fan: 'The server runs hotter', psu: 'The other cord takes over, if there is one', dimm: 'The server may stop',
  }, GRADED = new Set(['grid', 'battery', 'filter', 'heatwave', 'disk', 'fan', 'psu', 'dimm']); // the rest are simply on or off
  const plant = () => (DC.plantFaults ? DC.plantFaults().map((f) => ({ note: NOTE[f.id], ...f, severity: GRADED.has(f.id), start: (t, s) => f.start(t, s / 3) })) : null);
  const faults = () => [...(plant() || OWN), LOOSE];
  const targets = (k) => (k === 'own-feed' ? ['A', 'B'].map((id) => ({ id, name: `Feed ${id}` })) : k === 'own-strip' ? named(S().devices.filter((d) => d.kind === 'strip')) : k === 'own-machine' ? named(machines()) : k === 'own-cable' ? S().cables.map((c) => ({ id: c.id, name: `${DC.portName(c.a)} to ${DC.portName(c.b)}` })) : DC.plantTargets ? DC.plantTargets(k) : []);
  const ev = C.createEvents({ faults, targets, status: () => ({ up: machines().filter((d) => DC.online(d)).length, total: machines().length }), start: (f, t, s) => f.start(t, s), stop: (f, t) => f.stop(t) });
  /* A layout opens with its machines already running, and an undo can turn one machine into another with the same number. */
  function settle() {
    const P = DC.plant; if (!P || typeof PLANT === 'undefined') return; const st = P.st;
    for (const d of S().devices) { const u = st.units[d.id]; if (u && ['disk', 'fan', 'dimm', 'psu'].some((k) => u.parts[k].length !== (P.parts(d)[k] || (k === 'psu' ? DC.inlets(d).length : 0)))) PLANT.forget(st, d.id); }
    PLANT.step(st, P.room(), .2, { ...DC.rules, boot: 0, faultRate: 0, outages: 0 }); for (const d of S().devices) { const u = st.units[d.id]; if (u && !d.on) { u.on = false; u.state = 'off'; } } P.sync();
  }
  /* Undo and loading bring back an older state, which knows nothing about what is happening now. */
  const resync = () => { if (DC.plantFaults) return settle(); for (const t of ['A', 'B']) S().feeds[t].up = !feedDown.has(t) && !feedDown.has('all'); for (const d of S().devices) if (broke.has(d.id)) d.broken = true; else delete d.broken; };

  /* ---------- the Lab ---------- */
  DC.ether = DC.ether || new Ether();
  const wantsOn = (t, was) => (/\boff\b/i.test(t) ? false : /\bon\b/i.test(t) ? true : !was);
  const netted = () => (DC.netDevices ? DC.netDevices() : []).map((n) => { const d = DC.device(n.id); return d && d.rack ? { ...n, name: named([d])[0].name } : n; });
  const lab = DC.lab = Lab.create({
    ether: DC.ether, traffic: DC.traffic || null, on(e, g, m) { if (e === 'sound' && on) LabView.play(m.bytes); },
    host: {
      room: () => ({ w: DC.ROOM.w, h: DC.ROOM.h }), walls: () => (DC.radioWalls ? DC.radioWalls() : []), sharedWalls: !!DC.addRadioWalls, machines: netted,
      points: () => [...netted(), ...(DC.net ? [...DC.net.now().node.values()].filter((n) => n.kind === 'switch' || n.kind === 'router').map((n) => ({ id: n.id, name: n.name })) : [])],
      sensors: () => [
        { id: 'watts', name: 'Power being used, in watts', read: () => Math.round(DC.totalWatts()) }, { id: 'online', name: 'Machines online', read: () => machines().filter((d) => DC.online(d)).length },
        DC.roomTemp && { id: 'temp', name: 'Room temperature', read: () => DC.roomTemp() }, { id: 'events', name: 'Events happening', read: () => ev.active.length }, { id: 'hour', name: 'Hour of the day', read: () => Math.floor(S().hours % 24) },
        ...['A', 'B'].map((f) => ({ id: 'feed' + f, name: `Feed ${f}`, read: () => (S().feeds[f].up ? 'up' : 'down') })), ...named(machines()).map((m) => ({ id: 'is-' + m.id, name: m.name, read: () => (DC.device(m.id) ? (DC.online(DC.device(m.id)) ? 'online' : 'offline') : null) })),
      ].filter(Boolean),
      actions: () => [
        ...named(machines()).map((m) => ({ id: 'sw-' + m.id, name: `Switch ${m.name}`, run(t) { const d = DC.device(m.id); d.on = wantsOn(t, d.on); DC.changed('power'); return d.on ? 'Switched on' : 'Switched off'; } })),
        ...faults().flatMap((f) => [{ id: 'start:' + f.id, name: `Start: ${f.name}`, run: () => (ev.fire({ id: f.id }) == null ? 'Nothing left for it to hit' : 'Started') }, f.stop && { id: 'stop:' + f.id, name: `Stop: ${f.name}`, run() { const l = ev.active.filter((a) => a.id === f.id); l.forEach((a) => ev.stop(a.key)); return l.length ? 'Stopped' : 'It wasn’t happening'; } }].filter(Boolean)),
      ],
    },
  });
  if (DC.addRadioWalls) DC.addRadioWalls(lab.built); // the network puts them on the air with its own walls
  lab.running = () => S().speed > 0;
  DC.persist('lab', { save: () => lab.snapshot(), load(o) { lab.restore(o); } });
  DC.persist('sandbox', { save: () => rules, load(o) { const q = o && typeof o === 'object' ? o : {}, n = (v, a, b, d) => (Number.isFinite(v) ? Math.max(a, Math.min(b, v)) : d); rules = { money: !!q.money, customers: !!q.customers, breakers: q.breakers !== false, boot: q.boot !== false, heat: q.heat !== false, wear: !!q.wear, delivery: n(q.delivery, 0, 72, 0), work: n(q.work, 0, 100, FREE.work), hours: n(q.hours, .1, 24, 1) }; } });

  const px = () => ({ s: view.s, x: -view.x * view.s, y: -view.y * view.s }), id = (s) => (s ? 'lab:' + (s.g || s.w).id : null);
  let card = null, waves = true;
  const lv = DC.labView = LabView.create({ lab, view: px, say: DC.say, before: () => DC.mark(), onchange: () => DC.changed('lab'), onselect(s) { card = null; DC.select(id(s)); DC.refresh(); } });
  const edit = (fn, quiet) => { DC.mark(); fn(); if (!quiet) DC.changed('lab'); };
  const scene = {
    label: 'Lab', dock: false, parent: 'sandbox', icon: 'M9 3h6M10 3v6L5 18a2 2 0 0 0 2 3h10a2 2 0 0 0 2-3l-5-9V3M8 15h8', zoom: { min: .7, max: 8 }, home: () => DC.scenes.room.home(), limits: () => DC.scenes.room.limits(),
    leave() { lv.connect(null); lv.select(null); },
    metres: true, backdrop: (c, v) => DC.scenes.room.backdrop && DC.scenes.room.backdrop(c, v), // the room's floor, once it is drawn apart from its contents
    draw(c, v) {
      c.save(); DC.scenes.room.draw(c, v); c.restore(); c.fillStyle = pal.floor; c.globalAlpha = .55; c.fillRect(0, 0, DC.ROOM.w, DC.ROOM.h); c.globalAlpha = 1;
      c.setTransform(v.dpr, 0, 0, v.dpr, 0, 0); lv.radio = waves; lv.draw(c, DC.settings.calm ? 1 : v.time);
    },
    grab(p) { if (!lv.down(p.sx, p.sy)) return null; return { move: (q) => lv.move(q.sx, q.sy), up: (q, stop) => (stop ? lv.cancel() : lv.up()) }; },
    tap(p) { if (lv.down(p.sx, p.sy)) lv.up(); else if (!lv.joining) lv.select(null); },
    hover: (p) => { const h = lv.hit(p.sx, p.sy); return h ? (h.out ? 'crosshair' : 'pointer') : 'grab'; },
    rect(q) { const g = q && q.startsWith('lab:') && lab.get(q.slice(4)); return g ? { x: g.x - .4, y: g.y - .4, w: .8, h: .8 } : null; },
  };
  /* a tap that lands while wiring picks the far end, and then the first gadget is shown again */
  function connect(g) { DC.select(null); DC.refresh(); DC.say('Tap the gadget it should send to.'); lv.connect(g, () => { DC.say('Connected.'); lv.select({ g }); }); }
  const base = DC.panelFor;
  DC.panelFor = (q) => {
    if (view.name === 'lab') {
      if (!q || !lv.sel) return null; if (!card) card = LabView.panel({ el, button }, lab, lv, { edit, connect, say: DC.say });
      const f = document.activeElement; if (f && card.node.contains(f)) queueMicrotask(() => f.focus({ preventScroll: true })); return card; // same nodes, so typing goes on
    }
    const p = base(q); if (!on || !p || !q) return p; const r = DC.rack(q), d = DC.device(q);
    if (r) p.buttons.push(button('Fill it', () => fill(r)), button('Remove', () => { DC.mark(); DC.place.remove(q); DC.select(null); }, { quiet: true, id: 'remove-rack' }));
    else if (d && d.rack && !DC.kind(d).fixed && DC.kind(d).max) p.buttons.push(button('Copy', () => { const n = copy(d); if (n) DC.focus(n.id); }));
    return p;
  };

  /* ---------- quick building ---------- */
  /* runs several actions as a single undo step */
  function asOne(fn) { DC.mark(); const mark = DC.mark; DC.mark = () => {}; try { return fn(); } finally { DC.mark = mark; } }
  function ready(kind, rackId) { const slot = DC.freeSlot(rackId, DC.catalog[kind].u); if (slot < 0) return null; const d = DC.place.device(kind, { rack: rackId, slot }); DC.act.cableUp(d.id); if (DC.powered(d)) d.on = true; DC.changed('power'); return d; }
  function copy(d) { const n = asOne(() => ready(d.kind, d.rack)); if (!n) { DC.undo(); DC.say('This rack has no free space that is tall enough.'); } return n; }
  function stock(rackId, count = 99) { const has = (k) => DC.inRack(rackId).some((d) => DC.kind(d)[k]); if (!has('passes')) ready('switch', rackId); let n = 0; const free = () => DC.strip(rackId, 'A') && DC.kind(DC.strip(rackId, 'A')).ports.some((p) => !DC.cableAt(`${DC.strip(rackId, 'A').id}:${p.id}`)); while (n < count && free() && ready('compute', rackId)) n++; return n; }
  function fill(r) { const n = asOne(() => stock(r.id)); if (!n) DC.undo(); DC.say(n ? `Added ${n} server${n === 1 ? '' : 's'}, cabled and switched on.` : 'This rack has no free outlets or space left.'); }

  /* Layouts to start from. Each is built once with the game's own actions, then opened like a saved one. */
  const hall = (racks, each) => () => { for (let i = 0; i < racks; i++) { const r = DC.place.rack(1.8 + (i % 4) * .8, i < 4 ? 1.8 : 3.6, i < 4 ? 'down' : 'up', 24); if (!i) DC.place.device('carrier', { rack: r.id, slot: 0, name: 'Carrier panel', on: true }); stock(r.id, each); } S().vents = { '4,5': 1, '5,5': 1, '6,5': 1 }; };
  const START = [{ name: 'One rack, running', note: 'A switch and four servers', build: hall(1, 4) }, { name: 'Three busy racks', note: 'Eight servers each', build: hall(3, 8) }, { name: 'An empty room', note: 'Only the carrier’s rack', build: hall(1, 0) }];
  function build(t) { const was = DC.serialise(), ext = was.ext; asOne(() => { DC.restore(DC.fresh()); t.build(); }); DC.unmark(); const made = DC.serialise(); DC.restore(was); return { ...made, hours: was.hours, ext: { ...ext, lab: undefined, net: undefined, plant: undefined, space: undefined } }; }

  /* Layout codes come from other people, so nothing in one is taken on trust. */
  function vet(o) {
    const bad = () => { throw new Error('That layout doesn’t fit this version of the game.'); }, num = (v) => (Number.isFinite(v) ? v : bad()), str = (v) => String(v).slice(0, 60), ref = (v, p) => (typeof v === 'string' && new RegExp(`^${p}\\d{1,9}$`).test(v) ? v : bad());
    if (!o || o.v !== DC.VERSION || !['racks', 'devices', 'cables'].every((k) => Array.isArray(o[k]) && o[k].length < 3000)) bad();
    const s = { ...DC.fresh(), hours: Math.max(0, num(o.hours)), cash: num(o.cash), speed: 1, vents: {} }, ids = new Set(), once = (i) => { if (ids.has(i)) bad(); ids.add(i); return i; }, used = new Set();
    s.racks = o.racks.map((r) => ({ id: once(ref(r.id, 'r')), name: str(r.name), x: num(r.x), y: num(r.y), facing: r.facing === 'up' ? 'up' : 'down', units: DC.RACK.units.includes(r.units) ? r.units : bad(), ...DC.look.clean(r) }));
    s.devices = o.devices.map((d) => { if (!(Object.hasOwn(DC.catalog, d.kind) || DC.madeKind(d.kind)) || (d.rack != null && !ids.has(d.rack))) bad(); const q = { id: once(ref(d.id, 'd')), kind: d.kind, name: str(d.name), rack: d.rack ?? null, slot: num(d.slot || 0), on: !!d.on, ...DC.look.clean(d) }; if (d.kind === 'strip') { q.side = d.side === 'B' ? 'B' : 'A'; if (!q.rack) bad(); } if (d.floor) q.floor = { x: num(d.floor.x), y: num(d.floor.y) }; return q; });
    for (const r of s.racks) if (!['A', 'B'].every((k) => s.devices.some((d) => d.rack === r.id && d.kind === 'strip' && d.side === k))) bad();
    const port = (v) => { const [i, p, x] = String(v).split(':'), d = s.devices.find((q) => q.id === i); if (x != null || !d || used.has(v)) bad(); used.add(v); return DC.catalog[d.kind].ports.find((q) => q.id === p) || bad(); };
    s.cables = o.cables.map((c) => { const type = DC.cableFor(port(c.a).type, port(c.b).type) || bad(); return { id: once(ref(c.id, 'c')), type, a: c.a, b: c.b, ...(c.tidy ? { tidy: true } : {}), ...DC.look.clean(c) }; });
    if (o.look && typeof o.look === 'object') s.look = DC.look.vet(o.look);
    for (const k in o.vents || {}) if (/^\d{1,2},\d{1,2}$/.test(k)) s.vents[k] = 1;
    s.next = Math.max(num(o.next || 1), ...[...ids].map((i) => +i.slice(1) + 1)); return { ...s, ext: { ...DC.serialise().ext, plant: undefined, space: (o.ext || {}).space, net: vetNet((o.ext || {}).net, ids), lab: (o.ext || {}).lab, sandbox: (o.ext || {}).sandbox } };
  }
  /* Network settings, kept only where they make sense. Files that machines hold stay private to the game they were in. */
  function vetNet(o, ids) {
    if (!o || typeof o !== 'object') return undefined; const obj = (v) => (v && typeof v === 'object' ? v : {}), ip = (v) => (/^(\d{1,3}\.){3}\d{1,3}$/.test(v) && v.split('.').every((n) => n < 256) ? v : ''), int = (v, a, b, d) => (Number.isInteger(v) && v >= a && v <= b ? v : d);
    const mine = (k) => ids.has(k.split(/[:.]/)[0]) || /^w\d{1,3}$/.test(k), pick = (v, fn) => Object.fromEntries(Object.entries(obj(v)).filter(([k, x]) => mine(k) && x != null).map(([k, x]) => [k, fn(x)]));
    const seen = new Set(), nets = (Array.isArray(o.nets) ? o.nets : []).slice(0, 9).map(obj).filter((n) => int(n.id, 1, 90, 0) && ip(n.ip) && !seen.has(n.id) && seen.add(n.id)).map((n) => ({ id: n.id, name: String(n.name).slice(0, 30), ip: n.ip, prefix: int(n.prefix, 8, 30, 24), dhcp: !!n.dhcp })); if (!seen.has(10)) return undefined;
    const clients = (Array.isArray(o.clients) ? o.clients : []).slice(0, 40).map(obj).filter((c) => /^w\d{1,3}$/.test(c.id) && ['laptop', 'phone', 'tablet', 'sensor'].includes(c.kind) && Number.isFinite(c.x) && Number.isFinite(c.y) && !seen.has(c.id) && seen.add(c.id)).map((c) => ({ id: c.id, kind: c.kind, name: String(c.name).slice(0, 30), x: c.x, y: c.y, ...(c.only2 ? { only2: true } : {}) }));
    return { nets, clients, port: pick(o.port, (v) => (v === 'trunk' ? v : seen.has(v) ? v : 10)), host: pick(o.host, (v) => (obj(v).mode === 'static' && ip(v.ip) ? { mode: 'static', ip: v.ip, prefix: int(v.prefix, 1, 32, 24), gw: ip(v.gw) } : { mode: 'dhcp' })), ap: pick(o.ap, (v) => { const band = obj(v).band === 2 ? 2 : 5, ok = band === 2 ? [1, 6, 11] : [36, 52, 100, 149]; return { band, ch: ok.includes(v.ch) ? v.ch : ok[0], pw: int(v.pw, 0, 30, 17) }; }) };
  }
  /* Opens a layout. Undo brings the old one back. */
  function openLayout(name, data) {
    let s; try { s = vet(JSON.parse(JSON.stringify(data))); } catch (e) { DC.say(e.message); return false; } const was = DC.serialise();
    ev.clear(); DC.mark(); try { DC.restore(s); } catch { DC.unmark(); DC.restore(was); DC.say(`${name} could not be opened.`); return false; }
    applyRules(); DC.openSheet(null); DC.select(null); DC.go(view.name === 'rack' && S().racks.length ? 'rack' : view.name === 'lab' ? 'lab' : 'room', { rack: (S().racks[0] || {}).id }); DC.fit(); DC.say(`${name}. Undo brings the last one back.`); return true;
  }
  const shelf = C.createShelf(store);

  /* ---------- the Sandbox sheet ---------- */
  let tab = 'events', openFault = null; const opts = { target: '', severity: 2, delay: 0, lasts: 0 };
  const seg = (label, list, get, set) => el('div', { class: 'lab-field', role: 'group', 'aria-label': label }, el('span', {}, label), el('div', { class: 'lab-seg' }, list.map(([v, n]) => el('button', { 'aria-pressed': String(get() === v), onclick() { set(v); DC.redrawSheet(); } }, n))));
  const slide = (label, min, max, step, get, set, say) => { const o = el('output', {}, say(get())), i = el('input', { type: 'range', min, max, step, 'aria-label': label, oninput() { set(+i.value); o.textContent = say(+i.value); } }); i.value = get(); return el('label', { class: 'sand-slide' }, el('span', {}, label), o, i); };
  const wait = (a) => (a.wait ? `Starts in ${C.span(a.at - ev.time)}` : [a.target && a.target.name, a.ends ? `${C.span(a.ends - ev.time)} left` : `for ${C.span(ev.time - a.at)}`].filter(Boolean).join(', '));
  function events(b) {
    const r = ev.report, list = faults(), live = [...ev.active, ...ev.queue.map((q) => ({ ...q, wait: true, target: null, name: (list.find((f) => f.id === q.id) || {}).name }))];
    if (r) { const v = C.verdict(r); b.append(el('div', { class: 'sand-report' }, el('h3', {}, v.head), el('p', {}, `${v.body} ${v.than}`), el('div', { class: 'sand-do' }, button('Run it again', () => { ev.replay(); DC.openSheet(null); DC.say('Same events, same timing.'); }, { main: true, id: 'replay' }), button('Clear', () => { ev.dismiss(); DC.redrawSheet(); }, { quiet: true })), el('small', {}, 'Change your setup, then run the same events again to see if it holds up better.'))); }
    if (live.length) b.append(el('h3', {}, 'Happening now'), el('ul', { class: 'sand-list' }, live.map((a) => el('li', { class: 'sand-live' }, el('span', {}, a.name || a.id, el('small', { 'data-key': a.key }, wait(a))), button(a.wait ? 'Cancel' : 'Stop', () => { ev.stop(a.key); DC.redrawSheet(); })))));
    const groups = new Map(); for (const f of list) groups.set(f.group, [...(groups.get(f.group) || []), f]);
    for (const [g, l] of groups) b.append(el('h3', {}, g[0].toUpperCase() + g.slice(1)), el('ul', { class: 'sand-list' }, l.map((f) => {
      const open = openFault === f.id, all = open && f.target ? targets(f.target) : [], pick = all.length && el('select', { 'aria-label': 'Where', onchange() { opts.target = pick.value; } }, el('option', { value: '' }, 'Surprise me'), all.map((t) => el('option', { value: t.id, selected: t.id === opts.target }, t.name)));
      return el('li', {}, el('button', { class: 'sand-row', 'aria-expanded': String(open), 'data-act': 'event-' + f.id, onclick() { openFault = open ? null : f.id; opts.target = ''; DC.redrawSheet(); } }, f.name, f.note ? el('small', {}, f.note) : null), open ? el('div', { class: 'sand-opts' },
        pick ? el('div', { class: 'lab-field' }, el('span', {}, 'Where'), pick) : null, f.severity ? seg('How bad', [[1, 'Mild'], [2, 'Bad'], [3, 'Severe']], () => opts.severity, (v) => { opts.severity = v; }) : null, seg('When', [[0, 'Now'], [10, 'In 10 s'], [60, 'In 1 min']], () => opts.delay, (v) => { opts.delay = v; }), f.stop ? seg('For how long', [[0, 'No limit'], [15, '15 s'], [60, '1 min']], () => opts.lasts, (v) => { opts.lasts = v; }) : null,
        button('Trigger', () => { const k = ev.fire({ id: f.id, target: opts.target || undefined, severity: opts.severity, delay: opts.delay, lasts: opts.lasts }); if (k == null) { DC.say(f.target ? 'There is nothing left for this to hit.' : 'That is already happening.'); return; } openFault = null; DC.openSheet(null); DC.say(opts.delay ? `${f.name} in ${C.span(opts.delay)}.` : S().speed ? `${f.name}.` : `${f.name}. Time is paused.`); }, { main: true, id: 'trigger' })) : null);
    })));
    b.append(el('h3', {}, 'Surprises'), DC.toggle('Let things break by themselves', null, () => ev.surprise.on, (v) => { ev.setSurprise(v); DC.redrawSheet(); }));
    if (ev.surprise.on) b.append(slide('How often', 0, 100, 1, () => Math.round(100 - Math.log(ev.surprise.every / 10) / Math.log(30) * 100), (v) => ev.setSurprise(true, 10 * 30 ** (1 - v / 100)), () => `about every ${C.span(ev.surprise.every)}`));
  }
  function rulesTab(b) {
    b.append(DC.toggle('Money', 'Pay for gear and electricity', () => rules.money, (v) => setRule('money', v)), DC.toggle('Customers', 'People ask to rent your servers', () => rules.customers, (v) => setRule('customers', v)), DC.toggle('Waiting for deliveries', 'Six hours from order to arrival', () => rules.delivery > 0, (v) => setRule('delivery', v ? 6 : 0)), DC.toggle('Breakers trip', 'Overloaded power strips switch off', () => rules.breakers, (v) => setRule('breakers', v)),
      ...(DC.plantFaults ? [DC.toggle('Machines take time to start', null, () => rules.boot, (v) => { setRule('boot', v); if (!v) for (const u of Object.values(DC.plant.st.units)) u.boot = 0; }), DC.toggle('Heat', 'Hot machines slow down, then shut down', () => rules.heat, (v) => setRule('heat', v)), DC.toggle('Parts wear out', 'Disks, fans and power supplies fail with age', () => rules.wear, (v) => setRule('wear', v))] : []),
      slide('How hard machines work', 0, 100, 5, () => rules.work, (v) => setRule('work', v), (v) => `${v}%`), slide('Game hours per second', 1, 24, 1, () => rules.hours, (v) => setRule('hours', v), (v) => String(v)));
  }
  function layouts(b) {
    const name = el('input', { type: 'text', maxlength: 40, placeholder: 'Name this layout', 'aria-label': 'Layout name' }), code = el('textarea', { rows: 2, placeholder: 'Paste a layout code', 'aria-label': 'Layout code', spellcheck: 'false' }), saved = shelf.list();
    const row = (n, about, go, del) => el('li', { class: 'sand-live' }, el('button', { class: 'sand-row', onclick: go }, n, about ? el('small', {}, about) : null), del ? (() => { const d = button('Delete', () => { if (!d.dataset.sure) { d.dataset.sure = 1; d.textContent = 'Sure?'; } else { shelf.remove(n); DC.redrawSheet(); } }, { quiet: true }); return d; })() : null);
    b.append(el('form', { class: 'sand-line', onsubmit(e) { e.preventDefault(); const n = shelf.save(name.value, DC.serialise(), Date.now()); DC.say(n ? `Saved ${n}.` : 'There is no space left to save. Delete an old layout first.'); if (n) DC.redrawSheet(); } }, name, el('button', { class: 'btn main' }, 'Save')));
    if (saved.length) b.append(el('h3', {}, 'Saved'), el('ul', { class: 'sand-list' }, saved.map((s) => row(s.name, new Date(s.when).toLocaleDateString(), () => openLayout(s.name, s.layout), true))));
    b.append(el('h3', {}, 'Start from'), el('ul', { class: 'sand-list' }, START.map((t) => row(t.name, t.note, () => openLayout(t.name, build(t))))));
    b.append(el('h3', {}, 'Share'), el('div', {}, button('Copy layout code', async () => { const c = await C.encode(name.value.trim() || 'Shared layout', DC.serialise()); try { await navigator.clipboard.writeText(c); DC.say('Code copied. Paste it to a friend.'); } catch { code.value = c; code.select(); DC.say('Copy the code from the box.'); } }, { id: 'share' })),
      el('form', { class: 'sand-line', async onsubmit(e) { e.preventDefault(); try { const o = await C.decode(code.value); openLayout(o.name, o.layout); } catch (x) { DC.say(x.message); } } }, code, el('button', { class: 'btn' }, 'Open')));
  }
  const TABS = { events: ['Events', events], rules: ['Rules', rulesTab], layouts: ['Layouts', layouts] };
  let sheetBody = null, seen = 0;
  const sheet = { label: 'Sandbox', icon: 'M4 20h16M6 20l2-9h8l2 9M12 11V6M12 6h5l-1.500 2L17 10h-5', badge: () => ev.active.length, render(b) { sheetBody = b; seen = ev.version; if (view.name !== 'lab') b.append(el('button', { class: 'sand-row kit sand-lab', 'data-act': 'open-lab', onclick() { DC.openSheet(null); DC.select(null); DC.go('lab'); } }, DC.icon(scene.icon), el('span', {}, 'Open the Lab', el('small', {}, 'Gadgets, radio and messages')))); b.append(el('div', { class: 'lab-seg', role: 'group', 'aria-label': 'Sandbox' }, Object.entries(TABS).map(([k, [n]]) => el('button', { 'aria-pressed': String(k === tab), 'data-act': 'tab-' + k, onclick() { tab = k; DC.redrawSheet(); } }, n)))); TABS[tab][1](b); } };

  /* ---------- the gadget box ---------- */
  function placeGadget(k) { DC.openSheet(null); const i = view.inset; lv.place(k, i.l + (view.w - i.l - i.r) / 2, i.t + (view.h - i.t - i.b) / 2); }
  const kit = { label: 'Gadgets', dock: false, render(b) {
    const row = (icon, name, note, act, go) => el('li', {}, el('button', { class: 'sand-row kit', 'data-act': act, onclick: go }, DC.icon(icon), el('span', {}, name, el('small', {}, note)))), groups = new Map(); for (const k of lab.kinds()) groups.set(k.group, [...(groups.get(k.group) || []), k]);
    b.append(el('p', {}, 'Put gadgets on the floor, then drag from the dot on one to another. Text, pictures and tunes travel along the wires and through the air.'), el('h3', {}, 'Try one'), el('ul', { class: 'sand-list two' }, Lab.EXAMPLES.filter((e) => lab.has(e.need)).map((e) => row(scene.icon, e.name, e.note, 'try-' + e.id, () => { edit(() => { lab.clear(); Lab.example(lab, e.id); }); DC.openSheet(null); DC.fit(); const first = lab.all().find((g) => Lab.KINDS[g.kind].act); if (first) lv.select({ g: first }); }))));
    for (const [g, l] of groups) b.append(el('h3', {}, g), el('ul', { class: 'sand-list two' }, l.map((k) => row(LabView.ICON[k.id], k.name, k.note, 'gadget-' + k.id, () => placeGadget(k.id)))));
  } };

  /* ---------- on and off ---------- */
  function tones() { Object.assign(LabView.col, { ink: pal.ink, paper: pal.panel, soft: DC.night() ? '#244650' : '#eef3f1', dim: pal.soft, accent: DC.night() ? '#e37abf' : pal.violet, on: DC.night() ? '#2b0a20' : '#ffffff', bad: pal.feedB, wave: pal.feedA }); card = null; DC.refresh(); }
  let added = false;
  function enter() {
    if (on) return; on = true; document.body.classList.add('sandbox'); if (!added) { added = true; DC.addSheet('kit', kit); DC.addSheet('sandbox', sheet); DC.addTool({ id: 'gadget', label: 'Add a gadget', icon: 'M12 5v14M5 12h14', scenes: ['lab'], word: () => 'Add a gadget', run: () => DC.openSheet('kit') }); DC.addTool({ id: 'waves', label: 'Show radio waves', icon: 'M12 12h.01M8.500 15.500a5 5 0 0 1 0-7M15.500 15.500a5 5 0 0 0 0-7M5.500 18.500a9 9 0 0 1 0-13M18.500 18.500a9 9 0 0 0 0-13', scenes: ['lab'], pressed: () => waves, run: () => { waves = !waves; } }); }
    DC.addScene('lab', scene); applyRules(); tones();
    off = [DC.on('tick', ({ seconds }) => { const had = ev.report; ev.tick(seconds); lab.tick(seconds); if (ev.report && !had) { const v = C.verdict(ev.report); DC.say(`${v.head}. ${v.body}`); } }),
      DC.on('restore', () => { resync(); lv.refresh(); card = null; applyRules(); }), DC.on('palette', tones), DC.on('select', (q) => { if (view.name === 'lab' && !q && lv.sel) lv.select(null); }),
      DC.on('frame', () => { lab.plug({ ether: DC.ether, traffic: DC.traffic || null }); if (card && view.name === 'lab') card.up(); if (sheetBody && sheetBody.isConnected && tab === 'events') { if (seen !== ev.version) DC.redrawSheet(); else for (const n of sheetBody.querySelectorAll('[data-key]')) { const k = +n.dataset.key, a = ev.active.find((x) => x.key === k), q = !a && ev.queue.find((x) => x.key === k); if (a || q) n.textContent = wait(a || { ...q, wait: true, target: null }); } } })];
    if (!S().hours && !S().cables.length) { DC.restore(build(START[0])); DC.forget(); }
    DC.go('room'); DC.fit(null, true);
  }
  function exit() { if (!on) return; ev.setSurprise(false); ev.clear(); DC.openSheet(null); lv.connect(null); if (view.name === 'lab') DC.go('room'); on = false; document.body.classList.remove('sandbox'); off.forEach((f) => f()); delete DC.scenes.lab; DC.emit('scenes'); DC.select(null); DC.setRules({}); DC.changed('rules'); }
  DC.sandbox = { enter, exit, events: ev, get on() { return on; } };

  /* The mode picker owns the choice when it is there; until then Settings has a button. */
  if (typeof MODE !== 'undefined') MODE.add('sandbox', { n: 'Sandbox', d: 'Build anything. No money, no clock, break things on purpose.', rules: { money: false, time: false, faultRate: 0, outages: false }, enter, exit });
  else {
    const go = (v) => { if (v) { DC.useSlot('sandbox'); enter(); } else { exit(); DC.useSlot('main'); DC.go(S().racks.length ? 'rack' : 'room', {}); DC.fit(null, true); } try { if (v) store.setItem(FLAG, '1'); else store.removeItem(FLAG); } catch { /* private window */ } DC.openSheet(null); };
    DC.addSetting({ render: () => el('div', { class: 'sand-mode' }, el('span', {}, 'Sandbox', el('small', {}, on ? 'Your own datacenter is waiting where you left it' : 'Build anything for free, break it on purpose, and play in the Lab')), button(on ? 'Leave' : 'Open', () => go(!on), { main: !on, id: 'sandbox' })) });
    DC.on('ready', () => { let was = null; try { was = store.getItem(FLAG); } catch { /* private window */ } if (was) { DC.useSlot('sandbox'); enter(); } });
  }
})();

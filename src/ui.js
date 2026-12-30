/* The interface around the canvas: status line, dock, details card, sheets. Plain DOM, flat on purpose. */
(function () {
  'use strict';
  const DC = window.DC, view = DC.view, $ = (s) => document.querySelector(s);
  const el = DC.el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); for (const [k, v] of Object.entries(props)) { if (k === 'class') n.className = v; else if (k.startsWith('on')) n[k] = v; else if (v === true) n.setAttribute(k, ''); else if (v !== false && v != null) n.setAttribute(k, v); } n.append(...kids.flat().filter((x) => x != null && x !== false)); return n; };
  const ICON = {
    room: 'M3 4h18v16H3zM3 14h7M14 20v-6h7', rack: 'M5 3h14v18H5zM5 9h14M5 15h14M8 6h3M8 12h3M8 18h3', shop: 'M4 8h16l-1.5 12h-13zM8.5 8a3.5 3.5 0 0 1 7 0', customers: 'M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM2.5 20c0-4 3-6 6.5-6s6.5 2 6.5 6M16 4.5a3.5 3.5 0 0 1 0 6.3M18 14.4c2.2.8 3.5 2.7 3.5 5.6',
    pen: 'M4 20l1-4L16.5 4.5l3 3L8 19zM14 7l3 3', settings: 'M4 7h9M17 7h3M4 17h3M11 17h9M15 4.5v5M9 14.5v5', undo: 'M8 5 4 9l4 4M4 9h10a6 6 0 0 1 0 12h-3', close: 'M6 6l12 12M18 6 6 18', tool: 'M12 4v16M4 12h16', plus: 'M12 5v14M5 12h14', minus: 'M5 12h14', fit: 'M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5',
  };
  DC.icons = ICON;
  const icon = DC.icon = (name) => { const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('aria-hidden', 'true'); const p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); p.setAttribute('d', ICON[name] || name); s.append(p); return s; };
  const button = (label, run, o = {}) => el('button', { class: 'btn' + (o.main ? ' main' : '') + (o.quiet ? ' quiet' : ''), disabled: !!o.disabled, onclick: run, 'data-act': o.id }, label);
  DC.button = button;

  /* ---------- short messages ---------- */
  let sayT; DC.say = (text) => { const t = $('#say'); t.textContent = text; t.classList.add('on'); clearTimeout(sayT); sayT = setTimeout(() => t.classList.remove('on'), 2600 + text.length * 35); };
  const did = (r, text) => { if (!r.ok) DC.say(r.why); else if (text) DC.say(text); return r.ok; };

  /* ---------- what other files can add ---------- */
  const sheets = {}, parts = [], tools = [], settings = []; let open = null, dockOrder = ['room', 'rack', 'shop', 'customers'];
  DC.addSheet = (name, s) => { sheets[name] = s; ICON[name] = s.icon || ICON[name] || ICON.tool; if (s.dock !== false && !dockOrder.includes(name)) dockOrder.push(name); drawDock(); }; // { label, icon, render(body), badge() }
  const sheetParts = {}; DC.addSheetPart = (name, fn) => (sheetParts[name] = sheetParts[name] || []).push(fn); // fn() -> a DOM node to add at the end of a sheet, or null
  DC.addPanelPart = (fn) => parts.push(fn); // fn(selectedId) -> a DOM node to append to the details card, or null
  DC.addTool = (t) => { tools.push(t); ICON[t.id] = t.icon || ICON[t.id] || ICON.tool; drawTools(); return () => { tools.splice(tools.indexOf(t), 1); drawTools(); }; }; // { id, label, icon, run(), pressed(), scenes: ['room'] }
  DC.addSetting = (s) => settings.push(s); // { name, label, about } for a switch kept in DC.settings, or { render() -> node }
  DC.openSheet = (name) => { open = name && sheets[name] ? name : null; drawSheet(); drawDock(); };
  DC.refresh = () => { shown = ''; };

  /* ---------- dock and tools ---------- */
  function drawDock() {
    const d = $('#dock'); if (!d) return; d.replaceChildren(...dockOrder.filter((n) => DC.scenes[n] || sheets[n]).concat(Object.keys(DC.scenes).filter((n) => !dockOrder.includes(n) && DC.scenes[n].dock !== false)).map((n) => { const sc = DC.scenes[n], sh = sheets[n], on = open === n || (!open && (view.name === n || (DC.scenes[view.name] || {}).parent === n)), badge = (sh || sc).badge && (sh || sc).badge(); return el('button', { 'aria-pressed': String(on), 'data-dock': n, onclick: () => { if (sh) DC.openSheet(open === n ? null : n); else { const same = view.name === n; DC.openSheet(null); DC.select(null); DC.go(n); if (same) DC.fit(); } } }, icon(sc && sc.icon ? sc.icon : n), el('span', {}, (sh || sc).label), badge ? el('b', {}, String(badge)) : null); }));
  }
  function drawTools() {
    const t = $('#tools'); if (!t) return; const list = tools.filter((x) => !x.scenes || x.scenes.includes(view.name));
    t.hidden = !list.length; t.replaceChildren(...list.map((x) => el('button', { 'data-tool': x.id, title: x.label, 'aria-label': x.label, 'aria-pressed': x.pressed ? String(!!x.pressed()) : null, onclick: () => { x.run(); drawTools(); } }, icon(x.id), x.word ? el('span', {}, x.word()) : null)));
  }
  DC.refreshTools = drawTools;

  /* ---------- status line ---------- */
  const SPEEDS = [[0, 'Pause'], [1, '1×'], [3, '3×'], [8, '8×']];
  function drawStatus() {
    const s = DC.state, day = Math.floor((s.hours + (R() ? 8 : 0)) / 24), m = Math.floor(day / 30) + 1; $('#cash').textContent = DC.rules.money ? DC.euro(s.cash) : 'Free build'; $('#cash').classList.toggle('low', DC.rules.money && s.cash < 0);
    $('#date').textContent = `Month ${m}, day ${(day % 30) + 1}`; for (const b of $('#speed').children) b.setAttribute('aria-pressed', String(+b.dataset.speed === s.speed));
  }

  /* ---------- when customers are busy ---------- */
  const R = () => DC.rhythm && DC.rhythm.on() && DC.rhythm;
  function curve(values, max, o = {}) { // a day from midnight to midnight, with a line at the present
    const w = o.w || 132, h = o.h || 30, n = values.length - 1, y = (v) => (h - 1 - (v / max) * (h - 4)).toFixed(1), pts = values.map((v, i) => `${((i / n) * w).toFixed(1)},${y(v)}`).join(' '), x = (DC.rhythm.clock() / 24) * w, b = el('div', { class: 'curve', role: 'img', 'aria-label': o.label });
    b.innerHTML = `<svg viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" style="height:${h}px"><polygon points="0,${h} ${pts} ${w},${h}"/><polyline points="${pts}"/><line x1="${x}" x2="${x}" y1="0" y2="${h}"/></svg>`; return b;
  }
  const busiest = (who) => { const at = DC.rhythm.peak(who); return at == null ? 'Busy all day' : `Busiest around ${DC.rhythm.time(at)}`; };
  const levels = (who) => Array.from({ length: 49 }, (_, i) => DC.rhythm.level(who, i / 2 - 8 + 24 * Math.floor((DC.state.hours + 8) / 24)));
  const whoCurve = (who) => (R() ? el('div', { class: 'habit' }, curve(levels(who), 1, { label: busiest(who) }), el('small', {}, busiest(who))) : null);
  function today() { const r = R(); if (!r || !DC.state.contracts.length) return null; const d = r.day(), top = Math.max(...d); return el('div', { class: 'today' }, el('h3', {}, 'Power through the day'), curve(d, top, { w: 600, h: 64, label: `Peak ${DC.watts(top)}` }), el('p', {}, `It is ${r.time(Math.floor(r.clock()))}. The peak is ${DC.watts(top)}, around ${r.time(d.indexOf(top) / 2 % 24)}.`)); }

  /* ---------- the one-line hint; the tutorial may replace DC.hint ---------- */
  DC.hint = () => {
    const s = DC.state, loose = DC.loose()[0], here = view.name === 'rack';
    if (loose) return { text: `${loose.name} is waiting on the floor.`, label: 'Show it', run: () => DC.focus(loose.id) };
    const d = s.devices.find((x) => DC.kind(x).max && DC.needs(x) && !DC.needs(x).startsWith('Works')); if (d) return { text: `${d.name}: ${DC.needs(d).toLowerCase()}.`, label: DC.selected === d.id && here ? null : 'Show it', run: () => DC.focus(d.id) };
    if (s.offers.length && !s.contracts.length) return { text: 'Your first server is online. Someone wants to rent it.', label: 'See offers', run: () => DC.openSheet('customers') };
    return null;
  };
  let hintKey = ''; function drawHint() { const h = !open && !(DC.scenes.room.placing) && DC.hint(), k = h ? h.text + h.label : ''; if (k === hintKey) return; hintKey = k; const n = $('#hint'); n.hidden = !h; if (h) n.replaceChildren(el('span', {}, h.text), h.label ? el('button', { onclick: h.run }, h.label) : ''); }

  /* ---------- details card ---------- */
  const facts = (list) => el('dl', {}, list.filter(Boolean).map(([k, v, warn]) => [el('dt', {}, k), el('dd', { class: warn ? 'warn' : '' }, v)]).flat());
  function portList(d) {
    const k = DC.kind(d), wired = k.ports.filter((p) => k.ports.length <= 8 || DC.cableAt(`${d.id}:${p.id}`)); if (!d.rack || !wired.length) return null;
    return el('ul', { class: 'ports' }, wired.map((p) => { const ref = `${d.id}:${p.id}`, c = DC.cableAt(ref); return el('li', {}, el('i', { style: `background:${c ? DC.wireColour(c) : 'transparent'}` }), el('span', {}, p.label[0].toUpperCase() + p.label.slice(1), el('small', {}, c ? DC.portName(DC.other(c, ref)) : 'empty')), c ? el('button', { onclick: () => did(DC.act.unplug(c.id)), 'aria-label': `Unplug ${p.label}` }, 'Unplug') : el('button', { 'aria-label': `Connect ${p.label}`, onclick: () => { const to = DC.findPort(ref); if (!to) { DC.say(p.type === 'c14' ? 'No power outlet is free in this rack.' : 'No matching port is free. A switch would add some.'); return; } did(DC.act.connect(ref, to), `Connected to ${DC.portName(to)}.`); } }, 'Connect')); }));
  }
  function panelFor(id) {
    const room = DC.scenes.room, rs = DC.scenes.rack; if (view.name === 'room' && room.placing) { const g = room.placing; return { title: g.id ? 'Roll the rack' : 'Place the new rack', text: 'Drag it, or tap a spot on the floor. Cold air enters at the front, so point the front at your vent tiles.', buttons: [button(g.id ? 'Roll it here' : `Place it for ${DC.rules.money ? DC.euro(DC.RACK.price * (g.units > 24 ? 1.6 : 1)) : 'free'}`, () => { room.confirm(); DC.refresh(); }, { main: true, id: 'confirm' }), button('Turn around', () => room.turnGhost(), { id: 'turn' }), button('Cancel', () => { room.cancel(); DC.refresh(); }, { quiet: true })] }; }
    if (!id) return null;
    const c = DC.cable(id); if (c) return { title: DC.CABLE[c.type].name.replace(/^./, (x) => x.toUpperCase()), facts: [['From', DC.portName(c.a)], ['To', DC.portName(c.b)], c.type === 'fibre' && ['Light', DC.unlit(c) ? 'far too weak' : 'good', !!DC.unlit(c)]], buttons: [c.dirt ? button('Clean the connectors', () => did(DC.act.clean(id), 'Both ends are clean.'), { main: true, id: 'clean' }) : null, button('Unplug', () => { did(DC.act.unplug(id)); DC.select(null); }, { main: !c.dirt })].filter(Boolean) };
    const r = DC.rack(id); if (r) {
      const all = DC.inRack(id), used = all.reduce((n, d) => n + DC.kind(d).u, 0), loads = DC.loads();
      return { title: r.name, facts: [['Space', `${r.units - used} of ${r.units} units free`], ...['A', 'B'].map((s) => { const st = DC.strip(id, s); return [`Feed ${s}`, st.tripped ? 'breaker tripped' : DC.watts(loads[st.id] || 0), st.tripped]; })], buttons: [button('Open the rack', () => DC.go('rack', { rack: id }), { main: true, id: 'open' }), button('Move', () => { DC.placeRack({ id }); DC.refresh(); })] };
    }
    if (id.startsWith('tile:')) { const [x, y] = id.slice(5).split(',').map(Number), v = DC.state.vents[`${x},${y}`]; return { title: v ? 'Vent tile' : 'Solid floor tile', text: v ? 'Cold air from under the raised floor rises here. Keep these in front of racks.' : 'Swap it for a vent tile to bring cold air up at this spot.', buttons: [button(v ? 'Put a solid tile back' : 'Fit a vent tile', () => DC.act.vent(x, y), { main: true })] }; }
    const f = DC.fixtures.find((q) => q.id === id); if (f) return { title: f.name, text: f.about, facts: f.facts && f.facts(), buttons: f.buttons ? f.buttons() : [] };
    const d = DC.device(id); if (!d) return null; const k = DC.kind(d), B = [];
    if (k.vertical) { if (d.tripped) B.push(button('Reset the breaker', () => did(DC.act.reset(id)), { main: true })); return { title: d.name, text: k.about, facts: [['Load', `${DC.watts(DC.loads()[id] || 0)} of ${DC.watts(DC.rules.breakerWatts)}`], ['Breaker', d.tripped ? 'tripped' : 'closed', d.tripped]], buttons: B }; }
    if (!d.rack) { B.push(button(`Fit in ${(DC.rack(rs.rack) || {}).name || 'the rack'}`, () => { if (did(DC.act.mount(id, rs.rack))) DC.focus(id); }, { main: true, id: 'mount' })); B.push(button(DC.rules.money ? `Sell for ${DC.euro(k.price * 0.5)}` : 'Remove', () => { if (did(DC.act.sell(id))) DC.select(null); }, { quiet: true })); return { title: d.name, text: `${k.about} Lift it into any free space, or let it be fitted for you.`, facts: [['Height', `${k.u}U`], ['Weight', `${k.kg} kg`]], buttons: B }; }
    const wants = DC.wants(d); if (wants.length) B.push(button('Cable it up', () => { const q = DC.act.cableUp(id); did(q, q.ok ? `${q.count} cable${q.count > 1 ? 's' : ''} connected.` : ''); }, { main: true, id: 'cable' }));
    if (k.max) B.push(button(d.on ? 'Switch off' : 'Switch on', () => did(DC.act.power(id, !d.on)), { main: !wants.length && !d.on, id: 'power' }));
    if (!k.fixed) B.push(button('Take out', () => { if (did(DC.act.unmount(id))) DC.fit(); }, { quiet: true }));
    const need = DC.needs(d), full = need.startsWith('Works'); return { title: d.name, status: !DC.inlets(d).length ? null : { text: need || (k.passes ? 'Online' : 'Online, on both feeds'), good: !need || full }, text: k.max ? null : k.about, facts: [k.max && ['Drawing', DC.watts(DC.draw(d))], R() && (k.gives.compute || k.gives.storage) && DC.running(d) && ['Working at', `${Math.round(DC.busy(d) * 100)}%`], R() && (DC.rhythm.allot().on[id] || []).length && ['Runs', [...new Set(DC.rhythm.allot().on[id].map((x) => x.c.who))].join(', ')]], node: portList(d), buttons: B };
  }
  DC.panelFor = panelFor;
  let naming = null; const typing = () => { const a = document.activeElement; return a && $('#card').contains(a) && a.matches('input[type=text],input[type=color]'); };
  const nameBox = (id, name) => { const i = el('input', { type: 'text', maxlength: 28, value: name, 'aria-label': 'Name', enterkeyhint: 'done' }), end = (keep) => { if (naming !== id) return; naming = null; if (keep && i.value.trim()) did(DC.act.rename(id, i.value)); i.blur(); DC.refresh(); }; i.onkeydown = (e) => { if (e.key === 'Escape') end(false); }; i.onblur = () => end(true); return el('form', { class: 'naming', onsubmit(e) { e.preventDefault(); end(true); } }, i); };
  let shown = '', shownFor = null; function drawPanel() {
    const id = DC.selected, stamp = `${id} ${DC.revision} ${view.name} ${!!DC.scenes.room.placing} ${!!open}`; if (stamp === shown || (typing() && shownFor === id)) return; shown = stamp; shownFor = id; if (naming !== id) naming = null;
    const box = $('#card'), was = box.querySelector('.ports') && box.querySelector('.ports').scrollTop, focus = document.activeElement && box.contains(document.activeElement) ? [...box.querySelectorAll('button')].indexOf(document.activeElement) : -1, p = open ? null : DC.panelFor(id); box.hidden = !p; document.body.classList.toggle('carded', !!p); if (!p) { inset(); return; }
    const extra = id ? parts.map((fn) => fn(id)).filter(Boolean) : [];
    box.replaceChildren(el('header', {}, naming && naming === id ? nameBox(id, p.title) : el('h2', {}, p.title), id && naming !== id && DC.look.canName(id) ? el('button', { class: 'x pen', 'aria-label': 'Rename', title: 'Rename', 'data-act': 'rename', onclick: () => { naming = id; DC.refresh(); } }, icon('pen')) : '', id ? el('button', { class: 'x', 'aria-label': 'Close', onclick: () => DC.select(null) }, icon('close')) : ''), el('div', { class: 'body' }, p.status ? el('p', { class: 'status' + (p.status.good ? ' good' : '') }, p.status.text) : null, p.text ? el('p', {}, p.text) : null, p.facts && p.facts.filter(Boolean).length ? facts(p.facts) : null, p.node || null, ...extra), p.buttons && p.buttons.length ? el('footer', {}, p.buttons) : '');
    const nb = box.querySelector('.naming input'); if (nb) { nb.focus(); nb.select(); }
    if (was) { const l = box.querySelector('.ports'); if (l) l.scrollTop = was; } if (focus >= 0) { const b = box.querySelectorAll('button')[focus]; if (b) b.focus({ preventScroll: true }); } inset();
  }
  function inset() { const phone = DC.phoneSize(), card = $('#card'), H = window.innerHeight, dock = $('#dock').getBoundingClientRect(), top = $('#top').getBoundingClientRect(), hint = $('#hint'); const tl = $('#tools').getBoundingClientRect(), b = card.hidden ? H - (tl.height ? tl.top - 4 : dock.top) : H - card.getBoundingClientRect().top; if (DC.sideways()) { const low = [hint, $('#tools')].map((e) => e.getBoundingClientRect()).filter((q) => q.height).map((q) => q.top); return DC.setInset({ t: top.bottom + 6, l: dock.right + 6, r: card.hidden ? 0 : window.innerWidth - card.getBoundingClientRect().left + 6, b: H - Math.min(H, ...low) + 4 }); } DC.setInset(phone ? { t: (hint.hidden ? top.bottom : hint.getBoundingClientRect().bottom) + 4, r: 0, b: b + 4, l: 0 } : { t: top.bottom + 8, l: 0, r: card.hidden ? 0 : card.offsetWidth + 20, b: H - dock.top + 8 }); }

  /* ---------- sheets ---------- */
  function drawSheet() { const s = $('#sheet'); s.hidden = !open; if (!open) return; const sh = sheets[open], body = el('div', { class: 'body' }); s.replaceChildren(el('header', {}, el('h2', {}, sh.title || sh.label), el('button', { class: 'x', 'aria-label': 'Close', onclick: () => DC.openSheet(null) }, icon('close'))), body); sh.render(body); for (const f of sheetParts[open] || []) { const n = f(); if (n) body.append(n); } }
  DC.redrawSheet = () => { if (open) { const b = $('#sheet .body'), y = b ? b.scrollTop : 0; drawSheet(); $('#sheet .body').scrollTop = y; } };
  const thumb = (kind) => { const k = DC.catalog[kind], cv = el('canvas', { class: 'thumb', width: 560, height: Math.ceil((560 * k.u * DC.U) / DC.W) }), c = cv.getContext('2d'); c.scale(560 / DC.W, 560 / DC.W); DC.art[kind] && DC.art[kind].front(c, k); return cv; };
  DC.addSheet('shop', { label: 'Shop', render(b) {
    const cost = (n) => (DC.rules.money ? DC.euro(n) : 'Free'), wait = DC.rules.delivery ? `Deliveries take ${DC.rules.delivery} ${DC.rules.delivery === 1 ? 'hour' : 'hours'} and arrive beside the rack.` : 'Orders arrive at once, beside the rack.';
    b.append(el('p', {}, wait), el('ul', { class: 'goods' }, Object.values(DC.catalog).filter((k) => k.shop).map((k) => { const n = DC.state.orders.filter((o) => o.kind === k.kind).length; return el('li', {}, DC.art[k.kind] ? thumb(k.kind) : null, el('h3', {}, k.name), el('p', {}, k.about), el('div', { class: 'buy' }, el('span', {}, `${cost(k.price)}${n ? `, ${n} on the way` : ''}`), button('Order', () => { if (did(DC.act.order(k.kind), `${k.name} ordered.`)) DC.redrawSheet(); }, { main: true, id: 'order-' + k.kind }))); }),
      DC.RACK.units.map((u) => el('li', {}, el('h3', {}, `${u}U rack`), el('p', {}, u > 24 ? 'Full height, for when floor space runs out. Comes with two power strips.' : 'Half height and easy to reach. Comes with two power strips.'), el('div', { class: 'buy' }, el('span', {}, cost(DC.RACK.price * (u > 24 ? 1.6 : 1))), button('Choose a spot', () => { DC.openSheet(null); DC.placeRack({ units: u }); DC.refresh(); }, { main: true, id: 'rack-' + u })))))); } });
  DC.addSheet('customers', { label: 'Customers', badge: () => DC.state.offers.length, render(b) {
    const s = DC.state, h = DC.capacity(), ok = DC.serve(), want = s.contracts.reduce((n, c) => ({ compute: n.compute + c.compute, storage: n.storage + c.storage }), { compute: 0, storage: 0 }), m = DC.monthly();
    const ask = (o) => [o.compute && `${o.compute} cores`, o.storage && `${o.storage} TB`, o.both && 'on both feeds'].filter(Boolean).join(', ');
    b.append(facts([['Cores rented', `${want.compute} of ${h.compute}`, want.compute > h.compute], ['Storage rented', `${want.storage} of ${h.storage} TB`, want.storage > h.storage], ['Income', `${DC.euro(m.income)} a month`], ['Electricity', `${DC.euro(m.energy)} a month`]])); const now = today(); if (now) b.append(now);
    b.append(el('h3', {}, 'Offers'), s.offers.length ? el('ul', { class: 'deals' }, s.offers.map((o) => { const enough = o.compute <= (o.both ? h.bothCompute : h.compute) - (want.compute) && o.storage <= (o.both ? h.bothStorage : h.storage) - want.storage; return el('li', {}, el('strong', {}, o.who), el('span', {}, `${ask(o)}, ${DC.euro(o.pays)} a month`), whoCurve(o.who), enough ? null : el('small', {}, 'You need more online capacity first, or they will wait.'), el('div', {}, button('Accept', () => { did(DC.act.accept(o.id), `${o.who} signed.`); DC.redrawSheet(); }, { main: enough, id: 'accept' }), button('Decline', () => { DC.act.decline(o.id); DC.redrawSheet(); }, { quiet: true }))); })) : el('p', {}, DC.rules.customers ? 'Nobody is asking right now. New offers come every few days.' : 'There are no customers in this mode.'));
    if (s.contracts.length) b.append(el('h3', {}, 'Signed'), el('ul', { class: 'deals' }, s.contracts.map((c) => el('li', {}, el('strong', {}, c.who), el('span', {}, `${ask(c)}, ${DC.euro(c.pays)} a month`), whoCurve(c.who), el('small', { class: ok[c.id] ? 'good' : 'warn' }, ok[c.id] ? 'Online and paying' : c.served ? isFinite(DC.rules.graceHours) ? `Offline. They will leave if this lasts ${DC.rules.graceHours === 24 ? 'a day' : DC.rules.graceHours % 24 ? DC.rules.graceHours + ' hours' : DC.rules.graceHours / 24 + ' days'}.` : 'Offline, so not paying. They will wait for you.' : 'Waiting for you to bring enough servers online'), R() && ok[c.id] ? el('div', { class: 'home' }, el('small', {}, `Runs on ${(DC.rhythm.allot().of[c.id] || []).map((x) => DC.device(x).name).join(' and ')}`), button('Move', () => { const q = DC.act.moveCustomer(c.id); did(q, q.ok ? `Moved to ${q.to.name}.` : ''); DC.redrawSheet(); }, { quiet: true })) : null))));
  } });
  const toggle = (label, about, get, set) => el('label', { class: 'switch' }, el('span', {}, label, about ? el('small', {}, about) : null), (() => { const i = el('input', { type: 'checkbox', role: 'switch', onchange: () => set(i.checked) }); i.checked = get(); return i; })());
  DC.toggle = toggle;
  DC.addSheet('settings', { label: 'Settings', dock: false, render(b) {
    b.append(toggle('Night colours', null, DC.night, (v) => DC.set('night', v)), toggle('Shading', 'Shadows and lit edges on equipment', () => DC.settings.shading, (v) => DC.set('shading', v)), toggle('Less motion', 'Things settle at once instead of swinging', () => !!DC.settings.calm, (v) => DC.set('calm', v)));
    for (const s of settings) b.append(s.render ? s.render() : toggle(s.label, s.about, () => !!DC.settings[s.name], (v) => DC.set(s.name, v)));
    let sure = false; const nb = button('Start a new game', () => { if (!sure) { sure = true; nb.textContent = 'Erase this game and start over'; return; } DC.newGame(); DC.openSheet(null); DC.select(null); DC.go('rack', { rack: DC.state.racks[0].id }); DC.fit(); }); b.append(el('div', { class: 'foot' }, nb));
  } });

  /* ---------- start ---------- */
  const lost = () => { if (DC.unreadable) { DC.unreadable = false; DC.say('Your saved game could not be opened, so this is a new one. A copy of the old save is kept.'); } };
  DC.on('ready', lost); DC.on('restore', () => setTimeout(lost)); 
  DC.startUI = () => {
    $('#speed').append(...SPEEDS.map(([s, l]) => el('button', { 'data-speed': s, 'aria-label': s ? `Speed ${l}` : 'Pause', onclick: () => { DC.state.speed = s; } }, l)));
    $('#menu').append(el('button', { id: 'undo', 'aria-label': 'Undo', title: 'Undo', onclick: () => { if (DC.undo()) DC.say('Undone.'); } }, icon('undo')), el('button', { 'aria-label': 'Settings', title: 'Settings', onclick: () => DC.openSheet(open === 'settings' ? null : 'settings') }, icon('settings')));
    DC.addTool({ id: 'flip', label: 'Turn the rack around', icon: 'M4 12a8 8 0 0 1 14-5.3L20 9M20 4v5h-5M20 12a8 8 0 0 1-14 5.3L4 15M4 20v-5h5', scenes: ['rack'], word: () => (DC.scenes.rack.face === 'rear' ? 'See front' : 'See rear'), run: () => DC.scenes.rack.turn() });
    DC.addTool({ id: 'tidy', label: 'Tidy the cables', icon: 'M7 3v12a4 4 0 0 0 8 0V9a3 3 0 0 1 6 0v12M4 8h6M4 12h6', scenes: ['rack'], word: () => 'Tidy cables', run: () => { const r = DC.scenes.rack.rack, loose = DC.state.cables.some((c) => !c.tidy && (DC.owner(c.a).rack === r || DC.owner(c.b).rack === r)); DC.act.tidy(r, loose); DC.say(loose ? 'Cables tied into the side channels.' : 'Ties cut. The cables hang loose again.'); } });
    DC.addTool({ id: 'fit', label: 'Show everything', run: () => DC.fit() });
    $('#speed').firstChild.replaceChildren(icon('M9 6v12M15 6v12')); const later = () => { drawDock(); drawTools(); }; for (const e of ['scene', 'scenes', 'change', 'turn', 'restore', 'placing']) DC.on(e, later);
    DC.on('change', () => { if (open === 'customers') DC.redrawSheet(); }); DC.on('settings', () => { if (open !== 'settings') DC.redrawSheet(); });
    DC.on('delivered', (d) => DC.say(`${d.name} has arrived.`)); DC.on('tripped', (d) => DC.say(d.surge ? `${d.name} tripped. Too many machines started at once.` : `${d.name} tripped its breaker. Move some load, then reset it.`)); DC.on('left', (c) => DC.say(`${c.who} left after being offline too long.`)); DC.on('offer', (o) => DC.say(`${o.who} would like to rent space.`));
    window.addEventListener('keydown', (e) => { if (e.target.matches('input,textarea,select')) return; if (e.key === 'Escape') { if (open) DC.openSheet(null); else if (DC.scenes.room.placing) { DC.scenes.room.cancel(); DC.refresh(); } else DC.select(null); } else if ((e.ctrlKey || e.metaKey) && e.key === 'z') { if (DC.undo()) DC.say('Undone.'); e.preventDefault(); } else if (e.key === 'f' && view.name === 'rack') DC.scenes.rack.turn(); });
    window.addEventListener('resize', () => setTimeout(inset, 30)); let n = 0, day = ''; DC.on('frame', () => { drawPanel(); if (n++ % 6 === 0) { drawStatus(); drawHint(); $('#undo').disabled = !DC.canUndo(); const k = Math.floor(DC.state.hours / 24) + ' ' + (DC.selected || ''); if (k !== day) { day = k; DC.refresh(); } if (n % 30 === 1) inset(); } });
    drawDock(); drawTools(); drawStatus(); drawHint(); inset();
  };
})();

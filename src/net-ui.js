/* Cards, forms and sheets for the network: addresses, ports, tests, messages, Wi-Fi settings, and finding faults. */
(function () {
  'use strict';
  const DC = window.DC, N = DC.net, S = N.scene, el = DC.el, button = DC.button, view = DC.view, WIFI = N.WIFI;
  const word = (id) => (id === 'internet' ? 'the internet' : id === 'router' ? (N.now().router || { name: 'the router' }).name : (N.now().iface(id) || N.now().node.get(id) || { name: 'it' }).name);
  const cap = (s) => s.replace(/^./, (x) => x.toUpperCase()), did = (r, good) => { if (!r.ok) DC.say(r.why); else if (good) DC.say(good); return r.ok; };
  const draft = {}, D = (id) => (draft[id] = draft[id] || { to: 'internet', text: '' }), openPart = {}; let focused = null;
  const netName = (v) => (v === 'trunk' ? 'All networks' : (N.cfg.nets.find((n) => n.id === v) || { name: 'Network ' + v }).name), dot = (v) => el('i', { class: 'dot', style: `background:${N.colour(v)}` });

  /* ---------- small form parts ---------- */
  const field = (label, input) => el('label', { class: 'field' }, el('span', {}, label), input);
  const pick = (list, value, on, label) => { const s = el('select', { 'aria-label': label, onchange: () => on(s.value) }, list.map(([v, t]) => el('option', { value: v, selected: String(v) === String(value) }, t))); return s; };
  const input = (key, value, on, o = {}) => { const i = el('input', { type: o.type || 'text', 'data-f': key, inputmode: o.mode, spellcheck: 'false', autocomplete: 'off', maxlength: o.max || 40, placeholder: o.hint, 'aria-label': o.label, oninput: () => on(i.value) }); i.value = value; return i; };
  const seg = (list, value, on, label) => el('div', { class: 'seg', role: 'group', 'aria-label': label }, list.map(([v, t]) => el('button', { type: 'button', 'aria-pressed': String(v === value), onclick: () => on(v) }, t)));
  const fold = (id, key, title, note, make) => { const k = id + key, d = el('details', { open: !!openPart[k] }, el('summary', {}, el('span', {}, title), note ? el('small', {}, note) : null)); d.append(...[make()].flat().filter(Boolean)); d.ontoggle = () => { openPart[k] = d.open; }; return d; };
  document.addEventListener('focusin', (e) => { const f = e.target.dataset && e.target.dataset.f; if (f) focused = f; else if (e.target !== document.body) focused = null; });
  const keep = (n) => { const a = document.activeElement, f = a && a.dataset && a.dataset.f; if (f) { const s = a.selectionStart, t = a.selectionEnd; queueMicrotask(() => { const x = n.querySelector(`[data-f="${f}"]`); if (x) { x.focus({ preventScroll: true }); try { x.setSelectionRange(s, t); } catch { /* selects and files have no caret */ } } }); } return n; };

  /* ---------- going to where a problem is ---------- */
  N.show = (at = {}) => {
    if (at.net) return DC.openSheet('networks'); DC.openSheet(null); const id = at.link || (at.port && at.port.split(':')[0]) || (at.iface && at.iface.replace(/\.m$/, '')) || at.node; if (!id) return DC.openSheet('check');
    if (at.port) openPart[at.port.split(':')[0] + 'ports'] = true; if (at.iface) openPart[at.iface + 'address'] = true; const radio = N.isAp(DC.device(id)) || N.cfg.clients.some((c) => c.id === id && !N.air(id)); if (radio) S.show('radio'); else S.show('map'); if (view.name !== 'network') DC.go('network', { mode: S.mode }); DC.select(id); DC.refresh(); setTimeout(() => { const d = document.querySelector('#card .net details[open]'); if (at.iface && d) d.scrollIntoView({ block: 'nearest', behavior: DC.settings.calm ? 'auto' : 'smooth' }); }, 120);
  };
  const tried = {}; N.askTest = (from, to) => { D(from).to = to; tried[from] = to; if (view.name !== 'network') DC.go('network'); S.test(from, to); DC.select(from); DC.refresh(); setTimeout(() => { const v = document.querySelector('#card .verdict'); if (v) v.scrollIntoView({ block: 'nearest', behavior: DC.settings.calm ? 'auto' : 'smooth' }); }, 120); };

  function verdict(from, to) {
    const r = N.ping(from, to), go = r && el('button', { class: 'link', 'data-act': 'follow', onclick: () => S.follow({ from, to, ...r, tested: true }) }, 'Follow the message'); if (!r) return null; if (r.ok) return el('div', { class: 'verdict good', role: 'status' }, el('strong', {}, `Reached ${word(to)}`), el('span', {}, `${r.ms < 1 ? r.ms.toFixed(2) : r.ms.toFixed(1)} ms there and back, over ${r.path.length - 1} hop${r.path.length === 2 ? '' : 's'}${r.loss > 0.02 ? `. About ${Math.round(r.loss * 100)}% gets lost on the way` : ''}`), go);
    return el('div', { class: 'verdict', role: 'status' }, el('strong', {}, `Can’t reach ${word(to)}`), el('span', {}, r.why.text), r.why.fix ? el('span', { class: 'fix' }, r.why.fix) : null, r.why.at && Object.values(r.why.at).some(Boolean) ? el('button', { class: 'link', onclick: () => N.show(r.why.at) }, 'Show me') : null, go);
  }
  const targets = (id) => { const n = N.now(); return [['internet', 'Internet'], ...(n.router ? [['router', n.router.name]] : []), ...[...n.node.values()].filter((x) => x.id !== id && (x.kind === 'host' || x.kind === 'client')).map((x) => [x.id, x.name])]; };
  const tester = (id) => { const d = D(id); if (!targets(id).some(([v]) => v === d.to)) d.to = 'internet'; return el('div', {}, el('div', { class: 'pair' }, field('Can it reach', pick(targets(id), d.to, (v) => { d.to = v; delete tried[id]; S.clearTest(); DC.refresh(); }, 'Can it reach')), button('Test', () => N.askTest(id, d.to), { main: true, id: 'test' })), tried[id] ? verdict(id, tried[id]) : null); };

  /* ---------- addresses ---------- */
  function address(id) {
    const n = N.now(), a = n.addr.get(id) || {}, host = N.cfg.host[id], f = (draft[id + 'a'] = draft[id + 'a'] || { mode: a.from === 'static' ? 'static' : host && host.mode === 'none' ? 'none' : a.from === 'none' ? 'none' : 'dhcp', ...N.suggest(id) }), stat = f.mode === 'static';
    const again = (p) => { Object.assign(f, p); f.err = ''; DC.refresh(); }, save = () => { const r = N.setHost(id, f.mode === 'static' ? { mode: 'static', ip: f.ip, prefix: +f.prefix, gw: f.gw } : { mode: 'dhcp' }); if (r.ok) { delete draft[id + 'a']; DC.say('Address saved.'); } else f.err = r.why; DC.refresh(); };
    const sizes = [30, 29, 28, 27, 26, 25, 24, 23, 22, 20, 16, 8].map((p) => [p, `/${p}, ${(2 ** (32 - p) - 2).toLocaleString('en-GB')} addresses`]);
    return [seg([['dhcp', 'Automatic'], ['static', 'Fixed']], f.mode, (v) => { if (v === 'dhcp') { again({ mode: v }); save(); } else again({ mode: v, ...N.suggest(id) }); }, 'How it gets an address'),
      stat ? field('Address', input(id + 'ip', f.ip, (v) => { f.ip = v; }, { mode: 'decimal', max: 15 })) : null, stat ? field('Network size', pick(sizes, f.prefix, (v) => { f.prefix = +v; }, 'Network size')) : null, stat ? field('Gateway', input(id + 'gw', f.gw, (v) => { f.gw = v; }, { mode: 'decimal', max: 15, hint: 'none' })) : null,
      f.err ? el('p', { class: 'warn', role: 'alert' }, f.err) : null, stat ? el('div', { class: 'pair' }, button('Save address', save, { main: true, id: 'save-address' })) : el('p', {}, 'It asks the router for a free address whenever it connects.')];
  }

  /* ---------- real messages and files ---------- */
  const mine = new Set(); const size = (n) => (n < 1000 ? `${n} bytes` : n < 1e6 ? `${(n / 1000).toFixed(1)} kB` : `${(n / 1e6).toFixed(1)} MB`);
  const post = (from, to, f) => { if (to === 'internet' || to === 'router') return DC.say('Pick one of your own devices to send to.'); mine.add(DC.traffic.send({ from, to, ...f }).id); };
  const urls = new Map(), url = (f) => { if (!urls.has(f)) urls.set(f, URL.createObjectURL(new Blob([f.bytes], { type: /^image\/(png|jpeg|gif|webp)$/.test(f.mime || f.type) ? f.mime || f.type : 'application/octet-stream' }))); return urls.get(f); };
  function sender(id) {
    const d = D(id), list = targets(id).filter(([v]) => v !== 'internet' && v !== 'router'); if (!list.length) return el('p', {}, 'There is nobody to send to yet.'); if (!list.some(([v]) => v === d.peer)) d.peer = list[0][0];
    const file = el('input', { type: 'file', hidden: true, onchange: async () => { const f = file.files[0]; if (!f) return; if (f.size > 2e6) return DC.say('Files up to 2 MB, please.'); post(id, d.peer, { name: f.name, type: f.type || 'file', bytes: new Uint8Array(await f.arrayBuffer()) }); } });
    const go = () => { if (!d.text.trim()) return DC.say('Type something first.'); post(id, d.peer, { name: 'Message', type: 'text', bytes: d.text }); d.text = ''; DC.refresh(); };
    return [field('To', pick(list, d.peer, (v) => { d.peer = v; }, 'Send to')), field('Message', (() => { const t = el('textarea', { rows: 2, 'data-f': id + 'msg', maxlength: 4000, oninput: () => { d.text = t.value; } }); t.value = d.text; return t; })()), el('div', { class: 'pair' }, button('Send', go, { main: true, id: 'send' }), button('Send a file', () => file.click(), { id: 'send-file' }), file)];
  }
  function inbox(id) {
    const list = DC.traffic.has(id); if (!list.length) return null; const who = (f) => (f.from && N.now().node.get(f.from) ? ` from ${word(f.from)}` : '');
    return fold(id, 'inbox', 'Received', String(list.length), () => el('ul', { class: 'inbox' }, [...list].reverse().map((f) => el('li', {}, el('small', {}, `${f.name}${who(f)}, ${size(f.bytes.length)}`), /^image\/(png|jpeg|gif|webp)$/.test(f.type) ? el('img', { src: url(f), alt: f.name }) : f.type === 'text' || /^text\//.test(f.type) ? el('p', { class: 'words' }, N.text(f.bytes.subarray(0, 1500))) : f.type === 'file' || /\//.test(f.type) ? el('a', { href: url(f), download: f.name }, 'Save it') : null))));
  }
  let msgs = 0; DC.on('data', ({ event, job }) => {
    if (event === 'done' && !job.want) { const l = DC.traffic.has(job.to), f = l[l.length - 1]; if (f && f.name === 'Message') { f.name = 'Message ' + ++msgs; } if (mine.has(job.id)) { DC.say(`${word(job.to)} got it, ${size(job.data.length)}, every byte intact${job.lost ? ` after resending ${job.lost}` : ''}.`); openPart[job.to + 'inbox'] = true; } DC.refresh(); }
    if (mine.has(job.id) && event === 'stall') DC.say(`Stuck on the way. ${job.why.text}`); if (mine.has(job.id) && event === 'resume') DC.say('The way is clear again, carrying on.'); if (mine.has(job.id) && event === 'fail') DC.say(`It didn’t arrive. ${job.why.text}`);
  });

  /* ---------- cards ---------- */
  const facts = (list) => el('dl', {}, list.filter(Boolean).map(([k, v, w]) => [el('dt', {}, k), el('dd', { class: w ? 'warn' : '' }, v)]).flat());
  /* the network a machine lives in, and the switches it hangs on */
  const isHost = (id) => (N.now().node.get(id) || {}).kind === 'host';
  function home(id) {
    if (!isHost(id)) return null; const d = D(id), on = N.link(id).switches, spare = N.secondCable(DC.device(id)), out = [];
    if (!N.managed()) {
      const go = () => { const r = N.addNet(d.name); if (!did(r)) return; N.setLan(id, r.id); d.naming = false; d.name = ''; DC.say(`${word(id)} now has a network of its own.`); DC.refresh(); };
      out.push(field('Lives in network', pick([...N.cfg.nets.map((v) => [v.id, v.name]), ['new', 'A new network…']], d.naming ? 'new' : N.lan(id) || 10, (v) => { d.naming = v === 'new'; if (!d.naming) did(N.setLan(id, v), `${word(id)} moved to ${netName(+v)}.`); DC.refresh(); if (d.naming) { const i = document.querySelector('#card [data-f$=lan]'); if (i) i.focus(); } }, 'Lives in network')));
      if (d.naming) { const i = input(id + 'lan', d.name || '', (v) => { d.name = v; }, { max: 28, hint: 'A name, like the customer’s', label: 'Name of the new network' }); i.onkeydown = (e) => { if (e.key === 'Enter') go(); }; out.push(el('div', { class: 'pair' }, field('Name', i), button('Make it', go, { main: true, id: 'make-net' }))); }
    }
    if (on.length > 1) out.push(facts([['Plugged into', on.map(word).join(' and ')]])); if (spare) out.push(el('button', { class: 'link', 'data-act': 'second', onclick: () => did(DC.act.cableUp(id, { second: true }), `${word(id)} is now plugged into ${DC.owner(spare.to).name} too, so either switch can fail.`) }, 'Add a second network cable'));
    return out.length ? el('div', { class: 'net' }, out) : null;
  }
  const addrFact = (id) => { const n = N.now(), a = n.addr.get(id) || {}, i = n.iface(id), v = i && n.vlanOf(i); return [['Address', a.ip ? `${a.ip}/${a.prefix}` : 'none', a.from === 'self' || !a.ip], a.gw ? ['Gateway', a.gw] : null, v && (N.managed() || !isHost(id)) ? ['Network', el('span', {}, dot(v), netName(v))] : null]; };
  const parts = (id) => { const a = N.now().addr.get(id) || {}; return el('div', { class: 'net' }, facts(addrFact(id)), home(id), tester(id), fold(id, 'address', 'Address', a.from === 'static' ? 'Fixed' : a.from === 'dhcp' ? 'Automatic' : a.from === 'self' ? 'Made up by itself' : 'Not set', () => address(id)), fold(id, 'send', 'Send a message or file', '', () => sender(id)), inbox(id)); };
  function portRows(d) {
    const n = N.now(), one = N.managed(), k = DC.kind(d), rows = k.ports.filter((p) => p.type !== 'c14' && p.type !== 'c13' && DC.cableAt(`${d.id}:${p.id}`)); if (!rows.length) return el('p', {}, 'Nothing is plugged in yet.');
    return el('ul', { class: 'ports netports' }, rows.map((p) => { const ref = `${d.id}:${p.id}`, c = DC.cableAt(ref), far = DC.other(c, ref), o = DC.owner(far), m = n.mode(ref), set = N.cfg.port[ref]; const plain = one || DC.kind(o).source || !k.passes;
      return el('li', {}, el('i', { style: `background:${k.source || DC.kind(o).source ? DC.pal.carrier : N.colour(m)}` }), el('span', {}, o.name, el('small', {}, cap(p.label))), plain ? null : pick([['auto', `${netName(n.auto(ref))} (auto)`], ...N.cfg.nets.map((v) => [v.id, v.name]), ['trunk', 'All networks']], set == null ? 'auto' : set, (v) => did(N.setPort(ref, v)), `Network for ${p.label}`), el('button', { class: 'x', 'aria-label': `Unplug ${p.label}`, title: 'Unplug', onclick: () => did(DC.act.unplug(c.id), 'Unplugged.') }, DC.icon('close'))); }));
  }
  const cableBtn = (id) => button(DC.device(id).kind === 'router' ? 'Connect the router' : 'Cable it up', () => { const r = DC.act.cableUp(id); did(r, r.ok ? (r.moved ? 'Your switches now go through the router.' : `${r.count} cable${r.count === 1 ? '' : 's'} connected.`) : ''); }, { main: true, id: 'cable' });
  const goto = (label, mode) => button(label, () => { const id = DC.selected; S.show(mode); if (view.name !== 'network') DC.go('network', { mode }); DC.select(id); });
  function person(q) {
    const a = N.air(q.id), r = N.ping(q.id); const node = el('div', { class: 'net' }, facts([['Signal', a ? `${WIFI.word(a.rssi)}, ${Math.round(a.rssi)} dBm` : 'too weak to join', !a], a && ['Joined', word(a.ap)], a && ['Speed', `${Math.round(a.rate)} Mb/s`, a.rate < 30], a && a.share ? ['Shares its channel with', `${a.share} more`, true] : null])); node.append(...parts(q.id).childNodes);
    return { title: q.name, status: { text: r.ok ? 'Online over Wi-Fi' : r.why.text, good: r.ok }, node: keep(node), buttons: S.mode === 'radio' ? [] : [goto('See it on the floor plan', 'radio')] };
  }
  function accessPoint(d) {
    const s = N.ap(d.id), need = DC.needs(d), here = N.cfg.clients.filter((q) => (N.air(q.id) || {}).ap === d.id), m = N.metres(d.id), mw = 10 ** (s.pw / 10), k = d.id + 'pw';
    const slide = el('input', { type: 'range', min: 0, max: 23, step: 1, value: s.pw, 'data-f': k, 'aria-label': 'Power', oninput: () => { N.cfg.ap[d.id] = { ...N.ap(d.id), pw: +slide.value }; N.bump(); out.textContent = watts(+slide.value); }, onchange: () => { const to = +slide.value; N.cfg.ap[d.id].pw = s.pw; N.setAp(d.id, { pw: to }); } }), watts = (p) => `${10 ** (p / 10) < 10 ? (10 ** (p / 10)).toFixed(1) : Math.round(10 ** (p / 10))} mW`, out = el('b', {}, watts(s.pw));
    const twin = N.aps().find((o) => o.id !== d.id && DC.running(o) && N.ap(o.id).band === s.band && N.ap(o.id).ch === s.ch);
    const node = el('div', { class: 'net' }, facts([['Connected', here.length ? here.map((q) => q.name).join(', ') : 'nobody'], m ? ['Cable to the rack', `${Math.round(m)} m`] : null]), field('Band', seg([[2, '2.4 GHz'], [5, '5 GHz']], s.band, (v) => did(N.setAp(d.id, { band: v })), 'Band')), field('Channel', seg(WIFI.BAND[s.band].ch.map((c) => [c, String(c)]), s.ch, (v) => did(N.setAp(d.id, { ch: v })), 'Channel')), twin ? el('p', { class: 'warn' }, `${twin.name} uses the same channel, so they take turns and both get slower.`) : null, el('label', { class: 'field' }, el('span', {}, 'Power ', out), slide), el('p', {}, s.band === 5 ? '5 GHz is fast, but walls soak it up.' : '2.4 GHz reaches further through walls, but it is slow and crowded.'));
    const c = DC.cableAt(d.id + ':eth1'); return { title: d.name, status: { text: need || 'On the air', good: !need }, node: keep(node), buttons: [!c ? cableBtn(d.id) : null, view.name === 'network' && S.mode === 'radio' ? null : goto('See its signal', 'radio'), c ? button('Unplug', () => did(DC.act.unplug(c.id)), { quiet: true }) : button(DC.rules.money ? `Sell for ${DC.euro(DC.kind(d).price * 0.5)}` : 'Remove', () => { DC.act.sell(d.id); DC.select(null); }, { quiet: true })].filter(Boolean) };
  }
  const base = DC.panelFor; DC.panelFor = (id) => { const p = card(id); return p && { ...p, facts: p.facts || [], buttons: p.buttons || [] }; }; // later files add to both lists
  const rideCard = () => {
    const r = S.ride, moving = r.k < 1, s = r.stops[moving ? r.i - 1 : r.i], at = moving ? r.i : r.i + 1, last = !moving && r.i === r.stops.length - 1, y = !moving && s.why, fixable = y && y.at && Object.values(y.at).some(Boolean), end = (o = {}) => button('Done', () => S.endRide(), { id: 'ride-end', ...o });
    return { title: s.node === 'internet' ? 'Internet' : word(s.node), node: el('div', { class: 'net ride', 'aria-live': 'polite' }, el('div', { class: 'steps', role: 'img', 'aria-label': `Stop ${at} of ${r.stops.length}` }, r.stops.map((_, i) => el('i', { class: i < at ? 'on' : '' }))), el('p', {}, s.text), y ? el('div', { class: 'verdict' }, el('strong', {}, 'This is where it ends'), el('span', {}, y.text), y.fix ? el('span', { class: 'fix' }, y.fix) : null) : null),
      buttons: last ? [fixable ? button('Show me', () => { S.endRide(true); N.show(y.at); }, { main: true, id: 'ride-fix' }) : null, end({ main: !fixable }), r.stops.length > 1 ? button('Back', () => S.rideTo(r.i - 1), { quiet: true }) : null].filter(Boolean) : [button('Next', () => S.rideTo(r.i + 1), { main: true, id: 'ride-next' }), end({ quiet: true }), r.i > 0 && !moving ? button('Back', () => S.rideTo(r.i - 1), { quiet: true }) : null].filter(Boolean) };
  };
  DC.on('ride', () => DC.refresh()); for (const e of ['change', 'restore']) DC.on(e, () => S.endRide(true)); DC.on('select', (id) => { if (id) S.endRide(true); });
  const card = (id) => {
    if (S.ride && !id && view.name === 'network') return rideCard();
    const here = view.name === 'network'; if (id && (here || DC.scenes.room !== DC.scenes[view.name] || !DC.scenes.room.placing)) {
      const q = N.cfg.clients.find((c) => c.id === id); if (q) return person(q); const d = DC.device(id); if (N.isAp(d)) return accessPoint(d);
      if (here && id === 'internet') return { title: 'Internet', text: N.now().wan() ? 'Everything outside your building. Traffic for it leaves through the carrier panel.' : 'Nothing reaches it yet. Run a fibre from a switch or router to the carrier panel.' };
      if (here && d && d.rack) {
        const n = N.now(), x = n.node.get(id); if (x && x.kind === 'host') { const need = DC.needs(d), up = !!(N.ping(id) || {}).ok, b = []; if (DC.wants(d).length) b.push(cableBtn(id)); if (!d.on || !DC.running(d)) b.push(button(d.on ? 'Switch off' : 'Switch on', () => did(DC.act.power(id, !d.on)), { main: !DC.wants(d).length && !d.on, id: 'power' })); b.push(button('Open in the rack', () => DC.focus(id))); return { title: d.name, status: { text: up ? 'Online' : need || 'Offline', good: up }, node: keep(parts(id)), buttons: b }; }
        if (x) { const need = DC.needs(d); return { title: d.name, status: DC.kind(d).fixed ? null : { text: need || 'Online', good: !need }, text: N.cfg.cut[id] ? `A digger cut this line. The carrier expects to mend it in about ${Math.max(1, Math.round(N.cfg.cut[id]))} hours.` : d.kind === 'line2' ? ((N.now().wan() || {}).node === id ? 'Everything goes over this line right now.' : 'Takes over at once when the other line fails.') : d.kind === 'carrier' ? (N.managed() ? 'The carrier’s own box runs one simple network for you. Add a router when you want separate networks, for example for Wi-Fi.' : 'Your router takes over from here.') : null, node: keep(el('div', { class: 'net' }, portRows(d))), buttons: [DC.wants(d).length ? cableBtn(id) : null, d.kind === 'router' ? button('Networks', () => DC.openSheet('networks')) : null, DC.kind(d).max && !DC.running(d) ? button('Switch on', () => did(DC.act.power(id, true)), { id: 'power' }) : null, button('Open in the rack', () => DC.focus(id))].filter(Boolean) }; }
      }
      const c = here && DC.cable(id); if (c && c.type !== 'power') { const n = N.now(), l = n.linkAt(c.a), v = l && n.vlanLinks(l), p = base(id); const idle = n.standby(id); return { ...p, text: idle ? 'Loop protection keeps this cable on standby, because the other way round already works. If that one fails, this takes over.' : n.storm.links.has(id) ? 'Flooded with copies of the same few messages.' : p.text, facts: [...p.facts, v && !N.managed() ? ['Carries', v === 'trunk' ? 'all networks' : netName(v)] : null, ['Speed', c.type === 'fibre' ? '10 Gb/s' : '1 Gb/s']] }; }
    }
    return base(id);
  };
  /* on a machine's own card in the rack, say what the network thinks */
  DC.addPanelPart((id) => { if (view.name !== 'rack') return null; const d = DC.device(id); if (!d || !d.rack || !DC.running(d) || !N.now().iface(id)) return null; const r = N.ping(id), a = N.now().addr.get(id) || {}; return el('div', { class: 'net' }, facts([['Address', a.ip || 'none', !r.ok]]), r.ok || !DC.cablesOf(id).some((c) => c.type !== 'power') ? null : el('p', {}, `${r.why.text} ${r.why.fix}`), home(id), el('button', { class: 'link', onclick: () => { S.show('map'); DC.go('network'); DC.select(id); } }, 'See it on the network')); });

  /* ---------- sheets ---------- */
  const nameBox = (v) => { const i = input('name' + v.id, v.name, () => {}, { max: 28, label: `Name of ${v.name}` }); i.className = 'name'; i.onchange = () => { did(i.value.trim() === v.name ? { ok: true } : N.renameNet(v.id, i.value)); DC.redrawSheet(); }; return i; };
  const living = (v) => { const n = N.now(), l = [...n.node.values()].filter((x) => x.kind === 'host' && N.link(x.id).vlan === v.id).map((x) => x.name); return l.length ? el('p', {}, `${l.slice(0, 3).join(', ')}${l.length > 3 ? ` and ${l.length - 3} more` : ''} ${l.length > 1 ? 'live' : 'lives'} here.`) : null; };
  const guard = () => DC.toggle('Loop protection', 'When cables form a ring, keeps one on standby. Without it, messages go round forever and drown the network', () => N.cfg.guard !== false, (on) => { N.setGuard(on); DC.say(on ? 'Loop protection is on.' : 'Loop protection is off.'); DC.redrawSheet(); });
  DC.addSheet('networks', { label: 'Networks', dock: false, render(b) {
    if (N.managed() || !N.charge()) { b.append(el('p', {}, 'The carrier’s box runs one simple network for you, 10.0.10.1 with automatic addresses. Put a router in the rack to split things up, for example so visitors on the Wi-Fi can’t disturb the servers.'), button('Go to the shop', () => DC.openSheet('shop'), { main: true }), guard()); return; }
    b.append(el('p', {}, 'The router has one address in each network and passes traffic between them.'), el('ul', { class: 'netlist' }, N.cfg.nets.map((v) => { const k = 'n' + v.id, f = (draft[k] = draft[k] || { t: `${v.ip}/${v.prefix}` }), used = [...N.now().addr.values()].filter((a) => a.net === v.id).length;
      const save = () => { const c = N.NET.cidr(f.t); f.err = !c ? 'Write it like 10.0.10.1/24. The part after the slash is the size, 8 to 30.' : ''; if (c) { if (c.ip === v.ip && c.prefix === v.prefix) { delete draft[k]; } else { const r = N.setNet(v.id, c); if (r.ok) { delete draft[k]; DC.say(`${v.name} saved.`); } else f.err = r.why; } } DC.redrawSheet(); };
      const inp = input(k, f.t, (t) => { f.t = t; }, { max: 18, label: `Router address in ${v.name}` }); inp.onchange = save;
      return el('li', {}, el('h3', {}, dot(v.id), nameBox(v), v.id === 10 ? null : el('button', { class: 'link', onclick: () => { if (did(N.dropNet(v.id))) DC.redrawSheet(); } }, 'Remove')), living(v), field('Router address and size', inp), f.err ? el('p', { class: 'warn', role: 'alert' }, f.err) : null, DC.toggle('Automatic addresses', v.dhcp ? `${used} handed out` : 'Off. Every device here needs a fixed address', () => v.dhcp, (on) => { did(N.setNet(v.id, { dhcp: on })); DC.redrawSheet(); })); })), button('Add a network', () => { const r = N.addNet(); if (did(r)) { DC.redrawSheet(); const i = document.querySelector(`[data-f=name${r.id}]`); if (i) { i.focus(); i.select(); } } }), guard());
  } });
  DC.addSheet('check', { label: 'Check', title: 'Is it working?', dock: false, render(b) {
    const n = N.now(), f = N.cfg.fault, all = [...n.node.values()].filter((x) => (x.kind === 'host' && x.up) || x.kind === 'client'), bad = all.filter((x) => !(N.ping(x.id) || {}).ok);
    if (f) b.append(el('div', { class: 'verdict' }, el('strong', {}, 'Something was broken on purpose'), el('span', {}, `${f.hurt.length === 1 ? `${word(f.hurt[0])} lost` : `${f.hurt.length} devices lost`} the internet. Test connections on the map until you find out why.`), f.hints ? el('span', { class: 'fix' }, f.tell + '.') : null, el('div', { class: 'pair' }, f.hints ? null : button('Give me a hint', () => { f.hints = 1; DC.redrawSheet(); }), button('Put everything back', () => { const r = N.mend(); did(r, r.ok ? `${r.tell}. It is back to how it was.` : ''); DC.redrawSheet(); }, { quiet: true }))));
    b.append(el('p', {}, all.length ? `${all.length - bad.length} of ${all.length} devices can reach the internet.` : 'Nothing is running yet.'), el('ul', { class: 'ports checks' }, [...bad, ...all.filter((x) => !bad.includes(x))].map((x) => { const r = N.ping(x.id); return el('li', {}, el('i', { class: r.ok ? 'up' : 'down' }), el('span', {}, x.name, el('small', {}, f && !r.ok && f.hurt.includes(x.id) ? 'Can’t reach the internet' : r.ok ? (n.addr.get(x.id) || {}).ip : r.why.text)), el('button', { onclick: () => { DC.openSheet(null); if (x.kind === 'client' && !N.air(x.id)) S.show('radio'); else S.show('map'); if (r.ok) { if (view.name !== 'network') DC.go('network'); DC.select(x.id); } else N.askTest(x.id, 'internet'); }, 'aria-label': `Look at ${x.name}` }, 'Look')); })));
    if (!f) b.append(el('div', { class: 'foot' }, el('h3', {}, 'Practise finding faults'), el('p', {}, 'Something small goes wrong somewhere in your network: a pulled cable, a mistyped address, a port in the wrong network. Find it and fix it.'), button('Break something', () => { const r = N.breakIt(); if (did(r)) { DC.openSheet(null); S.show('map'); if (view.name !== 'network') DC.go('network'); DC.select(null); } }, { id: 'break' })));
  } });
  DC.on('change', () => { for (const [k, d] of Object.entries(draft)) if (/a$/.test(k) && d.mode !== 'static') delete draft[k]; if (!document.querySelector('#sheet').hidden && document.querySelector('#sheet .checks')) DC.redrawSheet(); });
  DC.on('restore', () => { for (const k in draft) delete draft[k]; for (const k in tried) delete tried[k]; S.clearTest(); });
  DC.on('line', ({ id, cut }) => { const l = N.lines(), use = l.find((x) => x.used); if (cut) { if (use) DC.say(`A digger cut a line in the street. Everything now goes over ${use.name}.`); } else DC.say(`${word(id)} is mended.`); });
  DC.on('mended', (f) => { DC.say(`Fixed! ${f.tell}.`); });
  DC.on('select', (id) => { if (S.probe && S.probe.from !== id) S.clearTest(); for (const k in tried) if (k !== id) delete tried[k]; });

  /* a pulled network cable that hurts somebody is worth a line at the top */
  let hint = DC.hint; const mineHint = () => { const f = N.cfg.fault, on = view.name === 'network'; if (f) return { text: `Something broke. ${f.hurt.length === 1 ? `${word(f.hurt[0])} is` : `${f.hurt.length} devices are`} offline.`, label: on ? 'Check' : 'Look', run: () => (on ? DC.openSheet('check') : DC.go('network')) }; if (N.cutOff()) return { text: 'A digger cut the line in the street. Nothing gets in or out.', label: on ? null : 'Look', run: () => DC.go('network') }; const s = N.now().storm; if (s.on) return { text: 'A ring of cables is flooding the network.', label: 'Look', run: () => N.show({ link: s.ring.id }) }; return null; };
  DC.on('connected', (c) => { const n = N.now(); if (n.rings.length && !n.storm.on && c.type !== 'power' && [c.a, c.b].every((r) => DC.kind(DC.owner(r)).passes)) DC.say('That makes a ring, so loop protection keeps one cable on standby.'); });
  DC.on('ready', () => { hint = DC.hint; DC.hint = () => { const h = mineHint() || hint(); return h && { ...h, text: h.text.replace(/\bpoe\b/g, 'PoE').replace(/\bwi-fi\b/g, 'Wi-Fi') }; }; });
  /* a phone has room for the card or the whole map, so frame the part you tapped */
  DC.on('select', (id) => { if (S.ride || !(view.phone || DC.sideways()) || view.name !== 'network' || S.mode !== 'map') return; const r = id && S.rect(id); if (r) DC.fit({ x: r.x + r.w / 2 - 180, y: r.y + r.h / 2 - 120, w: 360, h: 200 }, false, 4); else DC.fit(); });

  /* ---------- tools ---------- */
  let off = []; const tools = () => {
    for (const f of off) f(); const T = [];
    if (S.mode === 'map') T.push({ id: 'net-plan', label: 'Show the Wi-Fi on the floor plan', icon: 'M12 19h.01M8.5 15.5a5 5 0 0 1 7 0M5 12a10 10 0 0 1 14 0M2 8.5a15 15 0 0 1 20 0', word: () => 'Wi-Fi', run: () => { DC.select(null); S.show('radio'); } });
    else T.push({ id: 'net-map', label: 'Show the network map', icon: S.icon, word: () => 'Map', run: () => { DC.select(null); S.show('map'); } }, { id: 'net-cover', label: 'Show how strong the signal is everywhere', icon: 'M4 4h16v16H4zM4 12h16M12 4v16', word: () => 'Coverage', pressed: () => S.cover, run: () => { S.cover = !S.cover; if (S.cover) DC.say(`Good signal on ${Math.round(S.share() * 100)}% of the floor.`); legend(); } });
    if (S.mode === 'map') T.push({ id: 'net-nets', label: 'Networks and addresses', icon: 'M5 5h6v6H5zM13 13h6v6h-6zM8 11v5h5', word: () => 'Networks', run: () => DC.openSheet('networks') });
    T.push({ id: 'net-check', label: 'Is it working?', icon: 'M4 12l5 5L20 6', word: () => 'Check', run: () => DC.openSheet('check') }); off = T.map((t) => DC.addTool({ ...t, scenes: ['network'] })); legend();
  };
  const key = el('div', { id: 'legend', hidden: true }); document.body.append(key);
  const legend = () => { const on = view.name === 'network' && S.mode === 'radio'; key.hidden = !on; key.replaceChildren(...(S.cover ? [['#1f7a8c', 'Excellent'], ['#54aaa0', 'Good'], ['#e0be5c', 'Fair'], ['#e28c48', 'Weak']] : [['rgb(58,116,214)', '5 GHz'], ['rgb(214,140,12)', '2.4 GHz'], ...(DC.ether.list.size ? [['rgb(205,62,24)', 'Other radio']] : [])]).map(([c, t]) => el('span', {}, el('i', { style: `background:${c}` }), t))); };
  DC.on('net-mode', () => { tools(); DC.refresh(); }); DC.on('scene', legend); DC.on('ready', tools);
  DC.on('delivered', (d) => { if (N.isAp(d)) DC.say(`${d.name} is on the ceiling. Drag it anywhere on the Wi-Fi plan.`); });
})();

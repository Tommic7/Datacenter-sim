/* Sandbox mode: free building, control of time, and breaking things on purpose.

   Nothing here knows how the game stores a rack. The game hands over a small `host` object and the sandbox
   talks to that and to nothing else (docs/sandbox.md lists it). The top half is plain logic that runs in
   node (node --test test/); the page is only touched from Sandbox.enter(). */
const Sandbox = (() => {
  /* ---------- undo ---------- */
  /* Holds whole layouts as text. Layouts are small, and whole copies can't drift out of step with the game. */
  function createHistory(read, write, limit = 80) {
    let past = [], future = [], now = JSON.stringify(read());
    const go = (from, to) => {
      if (!from.length) return null;
      const e = from.pop(), back = { was: now, label: e.label };
      write(JSON.parse(e.was)); to.push(back); now = e.was; return e.label;
    };
    return {
      /* call after any change; does nothing when the layout is the same as before */
      commit(label) {
        const s = JSON.stringify(read()); if (s === now) return false;
        past.push({ was: now, label }); if (past.length > limit) past.shift();
        future = []; now = s; return true;
      },
      undo: () => go(past, future), redo: () => go(future, past),
      reset() { past = []; future = []; now = JSON.stringify(read()); },
      get canUndo() { return past.length > 0; }, get canRedo() { return future.length > 0; },
      get next() { return past.length ? past[past.length - 1].label : null; },
    };
  }

  /* ---------- events ---------- */
  /* Repeatable random numbers, so a test can replay the same bad luck (mulberry32). */
  const seeded = (a) => () => { a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
  const SETTLE = 3;       // seconds everything must stay healthy before an incident counts as over
  const CROWD = 3;        // surprise events never pile up beyond this many at once

  /* Starts, times and stops events, and measures what they did. All times are game seconds.
     io: { faults(), targets(kind), status() -> { up, total }, start(fault, targetId, severity), stop(fault, targetId) } */
  function createEvents(io, rng = Math.random) {
    let t = 0, uid = 0, queue = [], active = [], incident = null, report = null, compare = null, version = 0;
    const surprise = { on: false, every: 120, next: 0 };
    const fault = (id) => io.faults().find((f) => f.id === id);
    const gap = () => Math.max(5, -Math.log(1 - rng()) * surprise.every);
    const health = () => { const s = io.status() || {}; return { up: s.up || 0, total: s.total || 0 }; };

    function resolve(f, wanted) { // -> a target, null when the event needs none, undefined when nothing fits
      if (!f.target) return null;
      const all = io.targets(f.target) || [], same = wanted != null && all.find((x) => x.id === wanted);
      if (same) return same;
      const free = all.filter((x) => !active.some((a) => a.id === f.id && a.target && a.target.id === x.id));
      return free.length ? free[Math.min(free.length - 1, Math.floor(rng() * free.length))] : undefined;
    }
    function begin(q) {
      const f = fault(q.id); if (!f) return false;
      const target = resolve(f, q.target); if (target === undefined) return false;
      if (active.some((a) => a.id === f.id && (a.target ? a.target.id : null) === (target ? target.id : null))) return false;
      const h = health(); if (io.start(f, target ? target.id : null, q.severity) === false) return false; // the game refused: already broken
      if (!incident) { incident = { at: t, base: h.up, worst: h.up, down: 0, lost: 0, okFor: 0, steps: [], before: compare }; compare = null; report = null; }
      const step = { id: f.id, target: target ? target.id : null, severity: q.severity, at: t - incident.at };
      incident.steps.push(step); incident.okFor = 0;
      if (f.stop) active.push({ key: q.key, id: f.id, name: f.name, target, severity: q.severity, at: t, ends: q.lasts ? t + q.lasts : null, step });
      version++; return true;
    }
    function end(a, repaired) {
      active = active.filter((x) => x !== a); version++;
      const f = fault(a.id); if (!repaired) { a.step.lasts = Math.max(.1, t - a.at); if (f) io.stop(f, a.target ? a.target.id : null); }
    }
    function measure(dt) {
      if (!incident) return;
      const h = health(), want = Math.min(incident.base, h.total), short = Math.max(0, want - h.up);
      incident.worst = Math.min(incident.worst, h.up);
      if (short) { incident.down += dt; incident.lost += short * dt; }
      incident.okFor = short || active.length || queue.some((q) => q.part) ? 0 : incident.okFor + dt;
      if (incident.okFor < SETTLE) return;
      report = { base: incident.base, worst: incident.worst, hit: incident.base - incident.worst, down: incident.down, lost: incident.lost, lasted: Math.max(0, t - incident.at - incident.okFor), steps: incident.steps, before: incident.before };
      incident = null; version++;
    }
    const E = {
      surprise,
      /* { id, target?, severity?, delay?, lasts? } -> a key, or null when it could not start */
      fire(o) {
        const q = { key: ++uid, id: o.id, target: o.target, severity: o.severity || 2, lasts: o.lasts || 0, part: !!o.part, at: t + (o.delay || 0) };
        if (!(o.delay > 0)) return begin(q) ? q.key : null;
        if (!fault(o.id)) return null; queue.push(q); queue.sort((a, b) => a.at - b.at); version++; return q.key;
      },
      stop(key) {
        const a = active.find((x) => x.key === key); if (a) return end(a);
        const n = queue.length; queue = queue.filter((q) => q.key !== key); if (queue.length !== n) version++;
      },
      stopAll() { queue = []; [...active].forEach((a) => end(a)); version++; },
      /* Drops everything without a report: used when another layout is opened. */
      clear() { E.stopAll(); incident = null; report = null; compare = null; },
      dismiss() { report = null; version++; },
      setSurprise(on, every) { if (every) surprise.every = every; surprise.on = on; surprise.next = t + gap(); version++; },
      /* Runs the last incident again, same targets and timing, against whatever is built now. */
      replay() {
        if (!report) return false; const r = report; E.stopAll(); incident = null;
        report = null; compare = { hit: r.hit, down: r.down, lost: r.lost, base: r.base };
        r.steps.forEach((s) => E.fire({ id: s.id, target: s.target, severity: s.severity, lasts: s.lasts, delay: s.at, part: true }));
        version++; return true;
      },
      tick(dt) {
        if (!(dt > 0)) return; t += dt;
        while (queue.length && queue[0].at <= t) { begin(queue.shift()); version++; }
        for (const a of [...active]) {
          const f = fault(a.id), gone = a.target && !(io.targets(f ? f.target : null) || []).some((x) => x.id === a.target.id);
          if (gone || (f && f.over && f.over(a.target ? a.target.id : null))) end(a, true); // fixed or removed by the player
          else if (a.ends != null && a.ends <= t) end(a);
        }
        if (surprise.on && t >= surprise.next) {
          surprise.next = t + gap(); const all = io.faults();
          if (all.length && active.length < CROWD) { const f = all[Math.min(all.length - 1, Math.floor(rng() * all.length))]; begin({ key: ++uid, id: f.id, severity: 1 + Math.floor(rng() * 3), lasts: f.stop ? 30 + rng() * 90 : 0 }); }
        }
        measure(dt);
      },
      get time() { return t; }, get active() { return active; }, get queue() { return queue; }, get report() { return report; }, get incident() { return incident; }, get version() { return version; },
    };
    return E;
  }

  /* ---------- saved layouts ---------- */
  const TAG = 'DC1.', MAX = 2e6;
  const b64 = (u8) => { let s = ''; for (let i = 0; i < u8.length; i += 8192) s += String.fromCharCode(...u8.subarray(i, i + 8192)); return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); };
  const unb64 = (s) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
  async function squeeze(data, stream, cap = Infinity) {
    const r = new Blob([data]).stream().pipeThrough(stream).getReader(), parts = []; let n = 0;
    for (;;) { const { done, value } = await r.read(); if (done) break; n += value.length; if (n > cap) { r.cancel(); throw new Error('too big'); } parts.push(value); }
    const out = new Uint8Array(n); let i = 0; for (const p of parts) { out.set(p, i); i += p.length; } return out;
  }
  /* A layout as a short piece of text that can be pasted to a friend. */
  async function encode(name, layout) { return TAG + b64(await squeeze(JSON.stringify({ name, layout }), new CompressionStream('deflate-raw'))); }
  async function decode(text) {
    const s = String(text).replace(/\s+/g, '');
    if (!s.startsWith(TAG)) throw new Error('That is not a layout code. It should start with ' + TAG);
    try {
      const o = JSON.parse(new TextDecoder().decode(await squeeze(unb64(s.slice(TAG.length)), new DecompressionStream('deflate-raw'), MAX)));
      if (!o || typeof o.layout !== 'object' || !o.layout) throw 0;
      return { name: String(o.name || 'Shared layout').slice(0, 40), layout: o.layout };
    } catch (e) { throw new Error('That code is damaged or incomplete. Copy it again and paste all of it.'); }
  }
  function createShelf(store, key = 'dc-sandbox-layouts') {
    const read = () => { try { const a = JSON.parse(store.getItem(key)); return Array.isArray(a) ? a : []; } catch (e) { return []; } };
    const write = (a) => { try { store.setItem(key, JSON.stringify(a)); return true; } catch (e) { return false; } };
    return {
      list: read, get: (name) => read().find((x) => x.name === name),
      save(name, layout, when) { name = String(name).trim().slice(0, 40) || 'Untitled'; return write([{ name, layout, when }, ...read().filter((x) => x.name !== name)]) ? name : null; },
      remove: (name) => write(read().filter((x) => x.name !== name)),
    };
  }

  /* ---------- wording ---------- */
  const span = (s) => { s = Math.round(s); return s < 60 ? `${s} s` : s < 3600 ? `${Math.floor(s / 60)} min${s % 60 ? ` ${s % 60} s` : ''}` : `${Math.floor(s / 3600)} h ${Math.floor(s % 3600 / 60)} min`; };
  const machines = (n) => `${n} machine${n === 1 ? '' : 's'}`;
  function verdict(r) {
    const head = r.hit <= 0 ? 'Nothing went down' : `${machines(r.hit)} went down`;
    const body = r.hit <= 0 ? `All ${machines(r.base)} kept running.` : r.down < 1 ? 'It was back within a second.' : `It took ${span(r.down)} to get back to normal.`;
    let than = '';
    if (r.before) { const d = r.lost - r.before.lost; than = Math.abs(d) < 1 ? 'Same as last time.' : d < 0 ? `Better than last time (${machines(r.before.hit)}, ${span(r.before.down)}).` : `Worse than last time (${machines(r.before.hit)}, ${span(r.before.down)}).`; }
    return { head, body, than };
  }

  /* ================= the page ================= */
  const SPEEDS = [1, 2, 4, 8];
  const ICON = {
    undo: 'M9 14 4 9l5-5M4 9h10a6 6 0 0 1 0 12h-3', redo: 'm15 14 5-5-5-5M20 9H10a6 6 0 0 0 0 12h3',
    pause: 'M8 5v14M16 5v14', play: 'M7 4.5v15l12-7.5z', close: 'M6 6l12 12M18 6 6 18',
  };
  let host = null, hist, ev, shelf, el = {}, tab = null, open = null, speed = 1, paused = false, seen = -1, slow = 0, note = 0, armed = null, lab = null, floor = null, side = null, beat = 0;
  const opts = { target: undefined, severity: 2, delay: 0, lasts: 0 };

  function h(tag, props, ...kids) {
    const n = document.createElement(tag);
    for (const [k, v] of Object.entries(props || {})) { if (v == null || v === false) continue; if (k.startsWith('on')) n[k] = v; else if (k === 'class') n.className = v; else n.setAttribute(k, v === true ? '' : v); }
    n.append(...kids.flat().filter((x) => x != null && x !== false)); return n;
  }
  const icon = (d) => { const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('aria-hidden', 'true'); p.setAttribute('d', d); s.append(p); return s; };
  const tool = (name, d, fn) => { const b = h('button', { type: 'button', class: 'sb-tool', 'aria-label': name, title: name, onclick: fn }); if (d) b.append(icon(d)); return b; };

  function say(text) { el.say.textContent = text; el.say.classList.add('on'); clearTimeout(note); note = setTimeout(() => el.say.classList.remove('on'), 3200); }
  function applySpeed() {
    host.setSpeed(paused ? 0 : speed); el.pause.replaceChildren(icon(paused ? ICON.play : ICON.pause));
    el.pause.setAttribute('aria-label', paused ? 'Resume time' : 'Pause time'); el.pause.title = paused ? 'Resume time' : 'Pause time'; el.pause.setAttribute('aria-pressed', paused);
    el.speed.textContent = `${speed}×`; el.speed.setAttribute('aria-label', `Speed ${speed} times. Change speed`);
  }
  function drawUndo() { el.undo.disabled = !hist.canUndo; el.redo.disabled = !hist.canRedo; }
  function step(which) { const l = hist[which](); if (l == null) return; drawUndo(); say(`${which === 'undo' ? 'Undid' : 'Redid'}: ${l}`); }

  /* A strip that replaces the sheet while the player taps something in the scene. */
  function arm(text, cancel) { shut(); armed = cancel; el.strip.replaceChildren(h('span', null, text), h('button', { type: 'button', class: 'sb-btn', onclick: disarm }, 'Done')); el.strip.hidden = false; el.dock.hidden = true; }
  function disarm() { if (!armed) return; const c = armed; armed = null; el.strip.hidden = true; el.dock.hidden = false; c(); }

  /* What the player can undo, save and share: the game's layout plus the Lab. */
  const readAll = () => ({ game: host.layout(), lab: lab ? lab.snapshot() : null });
  function writeAll(o) { host.setLayout(o.game); if (lab) { lab.restore(o.lab); if (floor) floor.lv.refresh(); } }
  const noted = (label) => { if (hist.commit(label)) drawUndo(); };

  /* ---------- sheet ---------- */
  const TABS = {
    lab: { n: 'Lab', show: () => lab, draw: drawLab },
    build: { n: 'Build', show: () => host.catalogue, draw: drawBuild }, break: { n: 'Break', show: () => host.faults, draw: drawBreak },
    room: { n: 'Rules', show: () => host.rules || host.world, draw: drawRoom }, layouts: { n: 'Layouts', show: () => true, draw: drawLayouts },
  };
  function show(name) {
    tab = name || tab || Object.keys(TABS).find((k) => TABS[k].show()); el.sheet.hidden = false; el.open.setAttribute('aria-expanded', 'true');
    el.tabs.replaceChildren(...Object.entries(TABS).filter(([, v]) => v.show()).map(([k, v]) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(k === tab), onclick: () => show(k) }, v.n)));
    el.body.scrollTop = 0; stage(tab === 'lab'); paint();
  }
  function shut() { el.sheet.hidden = true; el.open.setAttribute('aria-expanded', 'false'); room4(); }

  /* ---------- the Lab ---------- */
  /* Shows or hides the floor plan. The game can share its own with host.floor, otherwise the Lab brings one. */
  function stage(on) {
    if (!lab || (!on && !floor)) return;
    if (!floor) { const o = { onselect(s) { if (s) show('lab'); else if (tab === 'lab' && !el.sheet.hidden) paint(); }, onchange: noted, say }; floor = host.floor ? host.floor(o) : LabView.mount(el.root, lab, o); el.leave.hidden = false; }
    if (floor.on !== on) { floor.on = on; floor.show(on); el.leave.hidden = !on; el.root.classList.toggle('in-lab', on); } room4();
  }
  /* keeps the floor plan clear of the sheet */
  function room4() { if (!floor || !floor.on || !floor.inset) return; const phone = matchMedia('(max-width:760px)').matches, up = !el.sheet.hidden, k = `${up}${phone}${innerWidth}`; if (floor.k === k) return; floor.k = k; floor.inset(up && !phone ? 356 : 0, up && phone ? el.sheet.offsetHeight : 80); }
  function drawLab() {
    side = null; const lv = floor && floor.lv;
    if (lv && lv.sel) { side = LabView.panel(h, lab, lv, { change: (l) => { noted(l); }, close() { lv.select(null); }, connect(g) { arm('Tap the gadget it should send to', () => { lv.connect(null); show('lab'); }); lv.connect(g, () => { lv.select({ g }); disarm(); }); } }); return side.nodes; }
    const out = []; if (!lab.all().length) out.push(h('p', { class: 'sb-intro' }, 'Place gadgets, then drag from the dot on one to another to wire them up. Real bytes travel along the wires and through the air.'));
    const tries = Lab.EXAMPLES.filter((e) => lab.has(e.need)); out.push(title('Try one'), h('div', { class: 'sb-list' }, tries.map((e) => h('button', { type: 'button', class: 'sb-row', onclick() { lab.clear(); Lab.example(lab, e.id); noted(`open ${e.name}`); floor.fit && floor.fit(); say(`${e.name}. Undo brings your own setup back.`); const first = lab.all().find((g) => Lab.KINDS[g.kind].act); if (first) floor.lv.select({ g: first }); } }, h('b', null, e.name), h('span', null, e.note)))));
    for (const [g, list] of group(lab.kinds())) out.push(title(g), h('div', { class: 'sb-list' }, list.map((k) => h('button', { type: 'button', class: 'sb-row sb-kit', onclick() { floor.lv.place(k.id, floor.w, floor.h); } }, icon(LabView.ICON[k.id]), h('b', null, k.name), h('span', null, k.note)))));
    return out;
  }
  function paint() { seen = ev.version; el.body.replaceChildren(...TABS[tab].draw().filter(Boolean)); }
  const group = (list) => { const m = new Map(); for (const x of list) { const g = x.group || 'Other'; m.has(g) ? m.get(g).push(x) : m.set(g, [x]); } return m; };
  const title = (t) => h('h3', null, t[0].toUpperCase() + t.slice(1));

  function drawBuild() {
    const out = [host.erase && h('button', { type: 'button', class: 'sb-row', onclick() { arm('Tap anything to remove it', () => host.erase(false)); host.erase(true); } }, h('b', null, 'Remove things'))];
    for (const [g, items] of group(host.catalogue())) out.push(title(g), h('div', { class: 'sb-list' }, items.map((i) => h('button', { type: 'button', class: 'sb-row', onclick() { arm(`Tap where to put it: ${i.name}`, () => host.arm(null)); host.arm(i.id); } }, h('b', null, i.name), i.note && h('span', null, i.note)))));
    return out;
  }

  const choice = (label, key, list) => h('div', { class: 'sb-choice', role: 'group', 'aria-label': label }, h('span', null, label), h('div', { class: 'sb-seg' }, list.map(([v, n]) => h('button', { type: 'button', 'aria-pressed': String(opts[key] === v), onclick() { opts[key] = v; paint(); } }, n))));
  function drawBreak() {
    const out = [], r = ev.report;
    if (r) { const v = verdict(r); out.push(h('section', { class: 'sb-report' }, h('b', null, v.head), h('p', null, v.body, v.than ? ` ${v.than}` : ''), h('div', { class: 'sb-do' }, h('button', { type: 'button', class: 'sb-btn go', onclick() { ev.replay(); paint(); } }, 'Run it again'), h('button', { type: 'button', class: 'sb-btn', onclick() { ev.dismiss(); paint(); } }, 'Clear')), h('p', { class: 'sb-hint' }, 'Change your setup, then run the same events again to see if it holds up better.'))); }
    const live = [...ev.active, ...ev.queue.map((q) => ({ ...q, wait: true, name: (host.faults().find((f) => f.id === q.id) || {}).name }))];
    if (live.length) out.push(title('Happening now'), h('div', { class: 'sb-list' }, live.map((a) => h('div', { class: 'sb-row sb-live' }, h('b', null, a.name || a.id), h('span', { 'data-key': a.key }, clock(a)), h('button', { type: 'button', class: 'sb-btn', onclick() { ev.stop(a.key); paint(); } }, a.wait ? 'Cancel' : 'Stop')))));
    for (const [g, list] of group(host.faults())) out.push(title(g), h('div', { class: 'sb-list' }, list.map((f) => {
      const on = open === f.id, head = h('button', { type: 'button', class: 'sb-row', 'aria-expanded': String(on), onclick() { open = on ? null : f.id; opts.target = undefined; paint(); } }, h('b', null, f.name), f.note && h('span', null, f.note));
      if (!on) return head;
      const at = opts.target && (host.targets(f.target) || []).find((x) => x.id === opts.target);
      return h('div', { class: 'sb-open' }, head, h('div', { class: 'sb-opts' },
        f.target && h('div', { class: 'sb-choice', role: 'group', 'aria-label': 'Where' }, h('span', null, 'Where'), h('div', { class: 'sb-seg' }, h('button', { type: 'button', 'aria-pressed': String(!at), onclick() { opts.target = undefined; paint(); } }, 'Random'), h('button', { type: 'button', 'aria-pressed': String(!!at), onclick: () => aim(f) }, at ? at.name : 'Choose'))),
        f.severity && choice('How bad', 'severity', [[1, 'Mild'], [2, 'Bad'], [3, 'Severe']]),
        choice('When', 'delay', [[0, 'Now'], [30, 'In 30 s'], [120, 'In 2 min']]), f.stop && choice('Lasts', 'lasts', [[0, 'No limit'], [60, '1 min'], [300, '5 min']]),
        h('button', { type: 'button', class: 'sb-btn go', onclick() { if (ev.fire({ id: f.id, target: opts.target, severity: opts.severity, delay: opts.delay, lasts: opts.lasts }) == null) say(f.target ? 'There is nothing left for this to hit' : 'That is already happening'); else { if (!opts.delay) say(paused ? `${f.name}. Time is paused, so press play to watch it.` : f.name); open = null; } paint(); } }, 'Trigger')));
    })));
    out.push(title('Surprises'), toggle('Let things break by themselves', ev.surprise.on, (v) => { ev.setSurprise(v); paint(); }), ev.surprise.on && h('label', { class: 'sb-slide' }, h('span', null, 'Rarely'), h('input', { type: 'range', min: 0, max: 100, value: Math.round(100 - (Math.log(ev.surprise.every / 15) / Math.log(40)) * 100), 'aria-label': 'How often things break', oninput(e) { ev.setSurprise(true, 15 * 40 ** (1 - e.target.value / 100)); seen = ev.version; } }), h('span', null, 'Constantly')));
    return out;
  }
  function clock(a) { const where = a.target && a.target.name ? `${a.target.name} · ` : ''; return a.wait ? `starts in ${span(a.at - ev.time)}` : where + (a.ends ? `${span(a.ends - ev.time)} left` : span(ev.time - a.at)); }
  function aim(f) { arm(`Tap what it should hit: ${f.name}`, () => { host.pick(null); show('break'); }); host.pick(f.target, (id) => { opts.target = id; disarm(); }); }

  const toggle = (name, on, fn, about) => h('button', { type: 'button', role: 'switch', 'aria-checked': String(!!on), class: 'sb-row sb-switch', onclick: () => fn(!on) }, h('b', null, name), about && h('span', null, about), h('i', { 'aria-hidden': 'true' }));
  function drawRoom() {
    const out = [];
    if (host.world) for (const w of host.world()) { const show = (v) => `${v}${w.unit || ''}`, o = h('output', null, show(w.get())); out.push(h('label', { class: 'sb-dial' }, h('b', null, w.name), o, h('input', { type: 'range', min: w.min, max: w.max, step: w.step || 1, value: w.get(), oninput(e) { w.set(+e.target.value); o.textContent = show(+e.target.value); } }))); }
    if (host.rules) out.push(h('div', { class: 'sb-list' }, host.rules().map((r) => toggle(r.name, r.get(), (v) => { r.set(v); paint(); }, r.note))));
    return out;
  }

  /* Swaps the whole layout; if the game can't read it, the old one comes back. */
  function load(name, layout) {
    const old = JSON.stringify(readAll()); ev.clear();
    try { writeAll(JSON.parse(JSON.stringify(layout))); } catch (e) { writeAll(JSON.parse(old)); say(`${name} could not be opened`); return false; }
    hist.commit(`open ${name}`); drawUndo(); say(`Opened ${name}`); return true;
  }
  function drawLayouts() {
    const saved = shelf.list(), name = h('input', { type: 'text', maxlength: 40, placeholder: 'Name this layout', 'aria-label': 'Layout name' }), code = h('textarea', { rows: 2, placeholder: 'Paste a layout code', 'aria-label': 'Layout code', spellcheck: 'false' });
    const row = (n, about, go, del) => h('div', { class: 'sb-row sb-saved' }, h('button', { type: 'button', onclick: go }, h('b', null, n), about && h('span', null, about)), del && h('button', { type: 'button', class: 'sb-btn', 'aria-label': `Delete ${n}`, onclick(e) { const b = e.currentTarget; if (b.dataset.sure) { shelf.remove(n); paint(); } else { b.dataset.sure = 1; b.textContent = 'Sure?'; } } }, 'Delete'));
    const out = [h('form', { class: 'sb-line', onsubmit(e) { e.preventDefault(); const n = shelf.save(name.value, readAll(), Date.now()); say(n ? `Saved ${n}` : 'There is no space left to save. Delete an old layout first.'); if (n) paint(); } }, name, h('button', { type: 'submit', class: 'sb-btn go' }, 'Save'))];
    if (saved.length) out.push(title('Saved'), h('div', { class: 'sb-list' }, saved.map((s) => row(s.name, s.when && new Date(s.when).toLocaleDateString(), () => load(s.name, s.layout), true))));
    if (host.templates) out.push(title('Start from'), h('div', { class: 'sb-list' }, host.templates().map((t) => row(t.name, t.note, () => load(t.name, { game: t.layout, lab: null })))));
    out.push(title('Share'), h('button', { type: 'button', class: 'sb-btn', async onclick() { const c = await encode(name.value.trim() || 'Shared layout', readAll()); try { await navigator.clipboard.writeText(c); say('Code copied. Paste it to a friend.'); } catch (e) { code.value = c; code.select(); say('Copy the code from the box'); } } }, 'Copy layout code'),
      h('form', { class: 'sb-line', async onsubmit(e) { e.preventDefault(); try { const o = await decode(code.value); load(o.name, o.layout); } catch (x) { say(x.message); } } }, code, h('button', { type: 'submit', class: 'sb-btn' }, 'Open')));
    return out;
  }

  /* ---------- keys, in and out ---------- */
  function keys(e) {
    if (e.target.closest && e.target.closest('input,textarea,select,dialog')) return; const k = e.key.toLowerCase();
    if ((e.ctrlKey || e.metaKey) && (k === 'z' || k === 'y')) { e.preventDefault(); step(k === 'y' || e.shiftKey ? 'redo' : 'undo'); }
    else if (e.ctrlKey || e.metaKey || e.altKey) return;
    else if (k === ' ' && !(e.target.closest && e.target.closest('button,a'))) { e.preventDefault(); paused = !paused; applySpeed(); }
    else if (k === 'escape') { if (armed) disarm(); else if (!el.sheet.hidden) { shut(); el.open.focus(); } }
  }
  const S = {
    /* Turns sandbox on. parent: where the dock and sheet go (default: the page). */
    enter(game, parent) {
      if (host) S.exit(); host = game; lab = game.lab || null; floor = null; side = null; if (lab) { const was = lab.on; lab.on = (e, g, m) => { if (e === 'sound') LabView.play(m.bytes); if (was) was(e, g, m); }; } paused = false; speed = 1; tab = null; open = null; armed = null; seen = -1;
      hist = createHistory(readAll, writeAll);
      ev = createEvents({ faults: () => (host.faults ? host.faults() : []), targets: (k) => (host.targets ? host.targets(k) : []), status: () => host.status(), start: (f, t, s) => f.start(t, s), stop: (f, t) => f.stop(t) });
      let store = null; try { store = window.localStorage; } catch (e) { /* private mode */ } shelf = createShelf(store || { getItem: () => null, setItem() { throw 0; } });
      el = { undo: tool('Undo', ICON.undo, () => step('undo')), redo: tool('Redo', ICON.redo, () => step('redo')), pause: tool('Pause time', null, () => { paused = !paused; applySpeed(); }), speed: tool('Speed', null, () => { speed = SPEEDS[(SPEEDS.indexOf(speed) + 1) % SPEEDS.length]; paused = false; applySpeed(); }), leave: h('button', { type: 'button', class: 'sb-leave', hidden: true, onclick() { shut(); floor.lv.select(null); tab = null; stage(false); } }, 'Leave the Lab'), open: h('button', { type: 'button', class: 'sb-main', 'aria-expanded': 'false', onclick: () => (el.sheet.hidden ? show() : shut()) }, 'Sandbox') };
      el.dock = h('div', { class: 'sb-dock', role: 'toolbar', 'aria-label': 'Sandbox' }, el.undo, el.redo, el.pause, el.speed, el.open);
      el.tabs = h('div', { class: 'sb-tabs', role: 'tablist' }); el.body = h('div', { class: 'sb-body' });
      el.sheet = h('aside', { class: 'sb-sheet', 'aria-label': 'Sandbox tools', hidden: true }, h('div', { class: 'sb-head' }, el.tabs, tool('Close', ICON.close, () => { shut(); el.open.focus(); })), el.body);
      el.strip = h('div', { class: 'sb-strip', hidden: true }); el.say = h('div', { class: 'sb-say', role: 'status' });
      el.root = h('div', { class: 'sandbox' }, el.leave, el.sheet, el.strip, el.dock, el.say); (parent || document.body).append(el.root);
      document.addEventListener('keydown', keys); applySpeed(); drawUndo();
    },
    exit() { if (!host) return; if (armed) { host.arm && host.arm(null); host.pick && host.pick(null); host.erase && host.erase(false); armed = null; } ev.clear(); if (floor) { floor.show(false); if (floor.destroy) floor.destroy(); } host.setSpeed(1); document.removeEventListener('keydown', keys); clearTimeout(note); el.root.remove(); host = null; },
    /* The game calls this after the player changes something, with a few words saying what. */
    changed(label) { if (host && hist.commit(label)) drawUndo(); },
    /* The game calls this every frame with the game seconds that passed (0 while paused). */
    tick(dt) {
      if (!host) return; const had = ev.report; ev.tick(dt); if (lab) lab.tick(dt); if (side && !el.sheet.hidden && tab === 'lab' && performance.now() - beat > 150) { beat = performance.now(); side.up(); }
      if (ev.report && !had) { const v = verdict(ev.report); say(`${v.head}. ${v.body}`); }
      if (el.sheet.hidden || tab !== 'break') return;
      if (seen !== ev.version) { paint(); return; } if ((slow += dt) < .25) return; slow = 0;
      for (const n of el.body.querySelectorAll('[data-key]')) { const a = ev.active.find((x) => x.key === +n.dataset.key) || (ev.queue.find((x) => x.key === +n.dataset.key)); if (a) n.textContent = clock(ev.active.includes(a) ? a : { ...a, wait: true }); }
    },
    /* Every event as something a Lab gadget can do. The game adds these to the actions it gives the Lab. */
    actions: () => (host && host.faults ? host.faults().flatMap((f) => [{ id: 'start:' + f.id, name: `Start: ${f.name}`, run: () => (ev.fire({ id: f.id }) == null ? 'Already happening' : f.name) }, f.stop && { id: 'stop:' + f.id, name: `Stop: ${f.name}`, run() { [...ev.active].filter((a) => a.id === f.id).forEach((a) => ev.stop(a.key)); } }].filter(Boolean)) : []),
    /* Where the Lab's floor plan sits on screen, and a way to select a gadget from outside. */
    view: () => (floor ? floor.view : null), look(g) { if (floor) floor.lv.select({ g }); },
    get on() { return !!host; }, core: { createHistory, createEvents, createShelf, encode, decode, verdict, span, seeded },
  };
  return S;
})();
if (typeof module !== 'undefined') module.exports = Sandbox;

/* The player's rules on screen: on the card of whatever a rule watches, one list of all of them, and the lamp on a rack.
   What a rule does is in auto.js. */
(function () {
  'use strict';
  const DC = window.DC, A = DC.auto, G = DC.plant, view = DC.view, pal = DC.pal, { el, button } = DC, S = () => DC.state;
  const cap = (s) => s[0].toUpperCase() + s.slice(1), key = (o) => `${o.k}:${Array.isArray(o.t) ? 'list' : o.t}`;
  let draft = null, stamp = ''; // draft: the rule being made or changed, { id?, when, act, back }

  /* ---------- making one ---------- */
  function start(id) { // from the card of something: watch that, and offer what usually helps
    const r = DC.rack(id), d = DC.device(id), c = G.coolers.find((x) => x.id === id), other = G.coolers.find((x) => x.id !== id), rack = r || (d && DC.rack(d.rack)) || S().racks[0];
    const when = r ? { k: 'heat', t: id } : c ? { k: 'cool', t: id } : d && d.kind === 'strip' ? { k: 'load', t: `${d.rack}/${d.side}` } : d ? { k: 'down', t: id } : { k: 'grid', t: '' };
    const act = c && other ? { k: 'airOn', t: other.id } : d && d.kind !== 'strip' && rack ? { k: 'light', t: rack.id } : { k: 'off', t: 'spare' };
    draft = { when: { ...when, v: A.WHEN[when.k].v }, act, back: true };
  }
  function open(id) { if (A.open()) start(id); else draft = null; DC.openSheet('rules'); }
  const edit = (r) => { draft = JSON.parse(JSON.stringify({ id: r.id, when: r.when, act: r.act, back: r.back })); DC.openSheet('rules'); };

  /* a select with every choice in groups, each written as the end of the sentence */
  function choice(name, table, now, pick) {
    const groups = {}, put = (k, t, text) => { const v = key({ k, t }), g = groups[table[k].group] = groups[table[k].group] || el('optgroup', { label: table[k].group }); g.append(el('option', { value: v, selected: v === key(now) }, cap(text))); };
    for (const k in table) { const q = table[k]; if (q.list) { if (k === 'off') put(k, 'spare', 'switch off machines no customer uses'); put(k, [], `switch ${k} machines you pick`); } else for (const t of q.all()) put(k, t, q.text({ k, t, v: '…' }).replace(/ (falls?|pass(es)?|below) .*?….*$/, (x) => x.replace(/ ….*$/, ' a limit'))); }
    if (![...Object.values(groups)].some((g) => [...g.children].some((o) => o.value === key(now)))) Object.values(groups)[0].prepend(el('option', { value: key(now), selected: true }, cap(table[now.k].text(now)))); // what it named is gone
    const s = el('select', { 'aria-label': name, 'data-act': `rule-${name.toLowerCase()}`, onchange: () => { const i = s.value.indexOf(':'), k = s.value.slice(0, i), t = s.value.slice(i + 1); pick(k, t === 'list' ? [] : t); redraw(`rule-${name.toLowerCase()}`); } }, Object.values(groups)); return s;
  }
  const redraw = (focus) => { DC.redrawSheet(); const n = focus && document.querySelector(`#sheet [data-act="${focus}"]`); if (n) n.focus({ preventScroll: true }); };
  function limit() {
    const w = A.WHEN[draft.when.k]; if (!w.v) return null; const set = (by, id) => () => { draft.when.v = Math.max(w.min, Math.min(w.max, draft.when.v + by)); redraw(id); };
    const now = draft.when.k === 'heat' && G.st.racks[draft.when.t] ? `Now ${Math.round(G.st.racks[draft.when.t].top)}°C` : draft.when.k === 'batt' ? `Now ${Math.round(G.st.feeds[draft.when.t].batt * 100)}%` : null;
    return el('div', { class: 'rule-limit' }, el('span', {}, 'Limit', now ? el('small', {}, now) : null), el('button', { class: 'btn', 'aria-label': 'Lower', 'data-act': 'rule-less', onclick: set(-w.step, 'rule-less') }, '−'), el('output', {}, `${draft.when.v}${w.unit === '%' ? '%' : ' ' + w.unit}`), el('button', { class: 'btn', 'aria-label': 'Higher', 'data-act': 'rule-more', onclick: set(w.step, 'rule-more') }, '+'));
  }
  function pickList() {
    if (!Array.isArray(draft.act.t)) return null; const on = DC.rhythm ? DC.rhythm.allot().on : {}, users = (d) => [...new Set((on[d.id] || []).map((x) => x.c.who))].join(', ');
    return el('div', { class: 'rule-picks' }, S().racks.map((r) => { const ds = DC.inRack(r.id).filter((d) => DC.kind(d).max); return ds.length ? el('div', { role: 'group', 'aria-label': r.name }, S().racks.length > 1 ? el('small', {}, r.name) : null, ds.map((d) => el('button', { 'aria-pressed': String(draft.act.t.includes(d.id)), 'data-pick': d.id, onclick: (e) => { const t = draft.act.t, i = t.indexOf(d.id); if (i < 0) t.push(d.id); else t.splice(i, 1); DC.redrawSheet(); const b = document.querySelector(`#sheet [data-pick="${d.id}"]`); if (b && e.detail === 0) b.focus({ preventScroll: true }); } }, d.name, el('small', {}, DC.kind(d).passes ? 'Everything behind it goes offline too' : users(d) || 'No customer on it')))) : null; }));
  }
  /* what it would mean right now, in real numbers */
  function preview() {
    if (draft.act.k !== 'off') return null; const ds = A.picked(draft.act).filter((d) => d.on), w = ds.reduce((n, d) => n + DC.draw(d), 0); if (Array.isArray(draft.act.t) && !draft.act.t.length) return null;
    if (!ds.length) return el('p', {}, draft.act.t === 'spare' ? 'Right now every machine has a customer, so this would do nothing yet.' : 'Those machines are off right now.');
    const st = G.st, floor = Math.max(12, S().racks.length * 8) * 0.02, kw = ['A', 'B'].reduce((n, s) => n + st.feeds[s].kw, 0), longer = Math.pow(Math.max(kw, floor * 2) / Math.max(kw - w / 1000, floor * 2), 1.15) - 1;
    const lost = Array.isArray(draft.act.t) ? [...new Set(ds.flatMap((d) => ((DC.rhythm ? DC.rhythm.allot().on : {})[d.id] || []).map((x) => x.c.who)))] : [];
    return el('p', { class: 'rule-now' }, `Right now that is ${ds.length > 3 ? `${ds.length} machines` : ds.map((d) => d.name).join(', ')}, ${DC.watts(w)} together.${longer > 0.04 ? ` In a power cut the batteries would last ${longer >= 1 ? `${(longer + 1).toFixed(1)} times as long` : `${Math.round(longer * 100)}% longer`}.` : ''}`, lost.length ? el('span', { class: 'warn' }, ` ${lost.join(' and ')} may go offline.`) : null);
  }
  function maker(b) {
    const back = A.ACT[draft.act.k].back;
    b.append(el('div', { class: 'rule-make' }, el('label', { class: 'rule-pick' }, el('span', {}, 'When'), choice('When', A.WHEN, draft.when, (k, t) => { const v = A.WHEN[k].v; draft.when = { k, t, v: k === draft.when.k ? draft.when.v : v }; })), limit(),
      el('label', { class: 'rule-pick' }, el('span', {}, 'Then'), choice('Then', A.ACT, draft.act, (k, t) => { draft.act = { k, t }; })), pickList(),
      back ? DC.toggle(back === 2 ? 'Stop when it is over' : 'Put it back when it is over', back === 2 ? 'Otherwise it blinks until you look at the rack' : draft.act.k === 'off' ? 'Machines start one at a time, so no breaker trips' : null, () => draft.back, (v) => { draft.back = v; }) : null, preview()),
    el('div', { class: 'rule-do' }, button('Save the rule', () => { const r = draft.id ? A.edit(draft.id, { ...draft, on: true }) : A.add(draft); if (!r.ok) return DC.say(r.why); draft = null; DC.redrawSheet(); }, { main: true, id: 'rule-save' }), button('Cancel', () => { draft = null; DC.redrawSheet(); }, { quiet: true, id: 'rule-cancel' }), draft.id ? button('Delete', () => { A.remove(draft.id); draft = null; DC.redrawSheet(); DC.say('Rule deleted. Undo brings it back.'); }, { quiet: true, id: 'rule-delete' }) : null));
  }

  /* ---------- the list ---------- */
  const time = (h) => { const t = (((h + 8) % 24) + 24) % 24; return `Day ${Math.floor((h + 8) / 24) % 30 + 1}, ${String(Math.floor(t)).padStart(2, '0')}:${String(Math.floor((t % 1) * 60)).padStart(2, '0')}`; };
  const state = (r) => (!r.on ? 'Off' : A.missing(r) ? 'What it names is no longer here. Change or delete it.' : r.hot ? 'Happening now' : 'Watching');
  DC.addSheet('rules', { label: 'Rules', title: 'Your rules', dock: false, render(b) {
    stamp = mark(); if (!A.open()) { draft = null; if (!A.list.length) return b.append(el('p', {}, 'Rules let the room look after itself: something happens, and the room does what you decided.'), el('p', { class: 'rule-lock' }, A.why())); }
    if (draft) return maker(b);
    if (!A.list.length) b.append(el('p', {}, 'Decide once what should happen, and the room does it when you are not looking. A good first one: when the grid fails, switch off the machines no customer uses, so the batteries last longer.'));
    else b.append(el('ul', { class: 'rules' }, A.list.map((r) => { const row = DC.toggle('', null, () => r.on, (v) => { A.toggle(r.id, v); DC.redrawSheet(); }); row.querySelector('input').setAttribute('aria-label', A.tell(r)); return el('li', {}, el('button', { 'data-rule': r.id, onclick: () => edit(r) }, A.tell(r), el('small', { class: r.on && (r.hot || A.missing(r)) ? 'warn' : '' }, state(r))), row); })));
    b.append(el('div', {}, button(A.list.length ? 'Add another' : 'Make a rule', () => { start(''); DC.redrawSheet(); }, { main: !A.list.length, id: 'rule-new' })));
    if (A.log.length) b.append(el('h3', {}, 'What they did'), el('ul', { class: 'rule-log' }, A.log.slice(0, 5).map((x) => el('li', {}, el('small', {}, time(x.h)), `${x.text}.`))));
  } });
  const mark = () => JSON.stringify([A.open(), A.list.map((r) => [r.id, r.on, r.hot, A.missing(r)]), A.log.length && A.log[0].h]);
  DC.on('frame', () => { const s = document.querySelector('#sheet'); if (!draft && !s.hidden && s.querySelector('.rules,.rule-lock,[data-act=rule-new]') && mark() !== stamp) DC.redrawSheet(); });
  DC.on('restore', () => { draft = null; });
  DC.on('auto', ({ text }) => DC.say(`Your rule: ${text[0].toLowerCase()}${text.slice(1)}.`));

  /* ---------- where players find it ---------- */
  const fits = (id) => id === 'mains' || !!DC.rack(id) || G.coolers.some((c) => c.id === id) || (DC.device(id) && DC.device(id).rack && (DC.kind(DC.device(id)).max || DC.device(id).kind === 'strip'));
  DC.addPanelPart((id) => {
    if (!fits(id) || (!A.open() && id !== 'mains')) return null; const list = id === 'mains' ? A.list.filter((r) => ['grid', 'feed', 'batt'].includes(r.when.k)) : A.about(id);
    return el('div', { class: 'rule-card' }, list.slice(0, 3).map((r) => el('button', { 'data-rule': r.id, onclick: () => edit(r) }, A.tell(r), r.on ? null : el('small', {}, 'Off'))), el('button', { class: 'rule-add', 'data-act': 'add-rule', onclick: () => open(id) }, 'Add a rule'), A.list.length ? el('button', { class: 'rule-add', 'data-act': 'all-rules', onclick: () => { draft = null; DC.openSheet('rules'); } }, 'All rules') : null);
  });
  DC.addTool({ id: 'rules', label: 'Your rules', icon: 'M4 6h7a5 5 0 0 1 5 5v7M12.5 14.5 16 18l3.5-3.5M4 18h5', scenes: ['power'], word: () => 'Rules', run: () => { draft = null; DC.openSheet('rules'); } });
  DC.ruleSheet = open;

  /* ---------- the lamp on a rack: fitted as soon as a rule uses it ---------- */
  let t = 0; DC.on('frame', (dt) => { t += dt; const r = view.name === 'rack' ? DC.scenes.rack.rack : DC.selected; if (r && A.lit(r)) A.seen(r); });
  const lamp = (c, x, y, r, on) => {
    const glow = on ? (DC.settings.calm ? 1 : 0.35 + 0.65 * Math.max(0, Math.sin(t * 5))) : 0; if (glow) { c.save(); c.globalAlpha = glow * 0.5; const g = c.createRadialGradient(x, y, r * 0.5, x, y, r * 4); g.addColorStop(0, '#ffb347'); g.addColorStop(1, 'rgba(255,179,71,0)'); c.fillStyle = g; c.fillRect(x - r * 4, y - r * 4, r * 8, r * 8); c.restore(); }
    c.fillStyle = pal.steelDark; c.beginPath(); c.arc(x, y, r * 1.25, 0, 7); c.fill(); c.fillStyle = '#7a4a12'; c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); if (glow) { c.globalAlpha = glow; c.fillStyle = '#ffc163'; c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); c.globalAlpha = 1; }
  };
  const fitted = (id) => A.list.some((r) => r.act.k === 'light' && r.act.t === id);
  DC.addLayer('room', (c) => { for (const r of S().racks) if (fitted(r.id)) lamp(c, r.x + DC.RACK.w - 0.11, r.y + (r.facing === 'down' ? 0.09 : DC.RACK.d - 0.09), 0.045, A.lit(r.id)); });
  DC.addLayer('rack', (c) => { const id = DC.scenes.rack.rack; if (fitted(id)) lamp(c, DC.W + 20, -35, 9, A.lit(id)); });
})();

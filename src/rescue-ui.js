/* Playing a rescue: the list, the strip at the top, the pointer and the best times. Rules are in rescue.js, the strip is COACH. */
(function () {
  'use strict';
  const DC = window.DC, view = DC.view, { el, button } = DC, KEY = 'coldaisle.rescues';
  let game = null, building = false, clock = 0, helped = false, asked = 0, aim = '', again = 0, gone = 0;
  const read = () => { try { return JSON.parse(localStorage.getItem(KEY) || '{}'); } catch { return {}; } };
  const keep = (id, s) => { const all = read(), was = all[id]; all[id] = s == null ? was || 0 : was ? Math.min(was, s) : s; try { localStorage.setItem(KEY, JSON.stringify(all)); } catch { /* private window */ } }; // 0: solved with help
  const time = (s) => { s = Math.max(1, Math.round(s)); return s < 60 ? `${s} s` : `${Math.floor(s / 60)} min${s % 60 ? ` ${s % 60} s` : ''}`; };
  const small = () => view.phone || DC.sideways(), rack = () => DC.scenes.rack;

  /* ---------- pointing ---------- */
  const spot = () => (game && asked > 1 && RESCUE.whole(game) ? game.spot(game.at) : null);
  function lead() { // bring what the hint is about into view
    const s = spot(); DC.openSheet(null); if (!s) { DC.select(null); DC.go('rack', { rack: DC.state.racks[0].id }); if (rack().face !== 'rear') rack().turn('rear'); return DC.fit(); }
    if (s.net) { return DC.net.show({ iface: s.net }); }
    if (s.open) return DC.select(s.open); if (!s.id) return; DC.go('rack', { rack: DC.state.racks[0].id, stay: true }); if (rack().face !== 'rear') rack().turn('rear'); DC.select(null); const q = area(s); if (q) DC.fit(small() ? { x: q.x + q.w / 2 - 130, y: q.y + q.h / 2 - 70, w: 260, h: 140 } : { x: q.x + q.w / 2 - 330, y: q.y + q.h / 2 - 180, w: 660, h: 360 });
  }
  const area = (s) => { const q = rack().rect(s.id); return q && s.top ? { ...q, h: s.top } : q; }, onScreen = (q) => q && { x: (q.x - view.x) * view.s, y: (q.y - view.y) * view.s, w: q.w * view.s, h: q.h * view.s };
  const button4 = (s) => (s && (s.button === 'clean' || s.open) ? `#card [data-act=${s.button}]` : s && s.button ? '#card footer .main' : null);
  const quiet = () => document.querySelector('#say').classList.remove('on');
  const lost = 'A machine this rescue needs is gone. Press Undo, or let it be set up again.';

  /* ---------- the two steps: repair it, then see what it was ---------- */
  const steps = () => [
    { t: game.goal, leave: 'Leave', show: 'Give me a hint', enter: () => { asked = 0; }, go: () => { asked++; if (asked > 1) lead(); else { view.name !== 'rack' ? DC.go('rack', { rack: DC.state.racks[0].id }) : null; rack().turn('rear'); DC.fit(); } },
      p: () => (!RESCUE.whole(game) ? lost : asked > 1 ? game.hint(game.at) : game.say(game.at)), el: () => button4(spot()), at: () => { const s = spot(); return !s || s.button ? null : s.net ? (view.name === 'network' && DC.selected !== s.net ? s.net : null) : view.name === 'rack' && rack().face === 'rear' ? onScreen(area(s)) : null; },
      done: () => RESCUE.whole(game) && game.done(game.at), help: () => { helped = true; if (!RESCUE.whole(game)) return play(game.id); if (!DC.state.speed) DC.state.speed = 1; again = 0.01; asked = 1; DC.select(null); DC.fit(); DC.say('Leave it to me. The machines may need a moment to start.'); } },
    { t: () => `${game.back}${helped ? '' : `, in ${time(clock)}`}`, p: () => game.lesson, enter: () => { keep(game.id, helped ? null : clock); DC.select(null); quiet(); DC.story.look(); DC.tellStory(); }, b: 'Finish' },
  ];

  function play(id) {
    if (!game) { if (COACH.on) COACH.stop(); if (MODE.chosen) MODE.end(); DC.save(); } const inside = !!game; game = null; if (inside) COACH.stop();
    DC.openSheet(null); DC.select(null); building = true; DC.slot = 'rescue'; try { game = RESCUE.build(id); } finally { building = false; } clock = again = 0; helped = false; quiet(); DC.save(); COACH.start(steps(), leave, 'Rescue');
  }
  function leave() { if (!game) return; game = null; MODE.apply(); DC.slot = MODE.id; if (!DC.load()) DC.newGame(); MODE.home(); if (MODE.chosen) MODE.begin(); DC.openSheet('rescues'); }
  DC.on('restore', () => { if (!game || building) return; if (DC.slot !== 'rescue') { game = null; COACH.stop(); } else if (!DC.device(game.at.need[0])) { const { id } = game; setTimeout(() => { if (game) play(id); }); } }); // another mode was opened, or "Start a new game" was pressed
  DC.on('frame', (dt) => {
    if (!game || COACH.i !== 0) return; clock += dt; if (again && (again -= dt) <= 0) { again = 1; if (RESCUE.whole(game)) game.fix(game.at); } // a hot breaker needs a few tries
    const s = spot(), k = s ? s.id || s.open || '' : ''; gone = s && s.open && !DC.selected ? gone + dt : 0; if (gone > 4) { gone = 0; lead(); } // a rack's card can't be tapped open from here
    if (k && k !== aim && !view.held) { const first = !aim; aim = k; if (!first) lead(); } else if (!s) aim = '';
  });
  DC.on('ready', () => { const hint = DC.hint; DC.hint = () => (game ? null : hint()); }); // the strip has the word

  /* ---------- where to find them ---------- */
  const NUM = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six'];
  DC.addSheet('rescues', { label: 'Rescues', title: 'Five-minute rescues', dock: false, render(b) {
    const best = read(); b.append(el('p', {}, 'Small datacenters that are already broken. Your own waits, and nothing happens to it while you are away.'), el('ul', { class: 'deals' }, RESCUE.LIST.map((m) => el('li', { class: 'call' }, el('div', {}, el('strong', {}, m.n), el('span', {}, m.d), m.id in best ? el('small', { class: 'good' }, best[m.id] ? `Solved, best time ${time(best[m.id])}` : 'Solved with help') : null), button(m.id in best ? 'Again' : 'Help out', () => play(m.id), { main: !(m.id in best), id: 'rescue-' + m.id })))));
  } });
  DC.addSheetPart('customers', () => { if (COACH.on || !DC.rules.customers) return null; const best = read(), n = RESCUE.LIST.filter((m) => !(m.id in best)).length; return el('div', { class: 'foot' }, el('h3', {}, 'Calls for help'), el('p', {}, n ? `${NUM[n] || n} other datacenter${n > 1 ? 's are' : ' is'} down, and nobody there knows why.` : 'You solved every call. Can you do it faster?'), button('Five-minute rescues', () => DC.openSheet('rescues'), { id: 'rescues' })); });
  DC.rescue = { play, get on() { return !!game; }, get game() { return game; } };
})();

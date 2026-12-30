/* Playing a rescue: the list, the strip at the top, the pointer and the best times. Rules are in rescue.js, the strip is COACH. */
(function () {
  'use strict';
  const DC = window.DC, view = DC.view, { el, button } = DC, { best, keep } = RESCUE;
  let game = null, building = false, clock = 0, helped = false, asked = 0, aim = '', again = 0, gone = 0;
  const time = (s) => { s = Math.max(1, Math.round(s)); return s < 60 ? `${s} s` : `${Math.floor(s / 60)} min${s % 60 ? ` ${s % 60} s` : ''}`; };
  const small = () => view.phone || DC.sideways(), rack = () => DC.scenes.rack;

  /* ---------- pointing ---------- */
  const spot = () => (game && asked > 1 && RESCUE.whole(game) ? game.spot(game.at) : null);
  const TILE = (id) => id.startsWith('tile:');
  function lead() { // bring what the hint is about into view
    const s = spot(); DC.openSheet(null); if (!s) return; // nothing to do but wait
    if (s.net) return DC.net.show({ iface: s.net }); if (s.open) return DC.select(s.open); if (s.service) return DC.go('service', {}); if (s.power) { DC.select(null); return DC.go('power', {}); }
    if (s.room) { DC.go('room', { stay: true }); DC.select(null); const q = DC.scenes.room.rect(s.room), a = TILE(s.room) && small() ? 1.6 : 2.4; if (q) DC.fit({ x: q.x + q.w / 2 - a / 2, y: q.y + q.h / 2 - a / 2, w: a, h: a }); return; }
    DC.go('rack', { rack: DC.state.racks[0].id, stay: true }); if (rack().face !== 'rear') rack().turn('rear'); DC.select(null); const q = area(s); if (q) DC.fit(small() ? { x: q.x + q.w / 2 - 130, y: q.y + q.h / 2 - 70, w: 260, h: 140 } : { x: q.x + q.w / 2 - 330, y: q.y + q.h / 2 - 180, w: 660, h: 360 });
  }
  const area = (s) => { const q = rack().rect(s.id); return q && s.top ? { ...q, h: s.top } : q; }, onScreen = (q) => q && { x: (q.x - view.x) * view.s, y: (q.y - view.y) * view.s, w: q.w * view.s, h: q.h * view.s };
  /* the control to press on the card, once what the hint is about is selected */
  const swap = (s) => { const b = document.querySelector('[data-tool=swap]'); return b && b.textContent.trim().endsWith(` ${+s.service.split('/')[1] + 1}`) ? '[data-tool=swap]' : null; };
  const press = (s) => { if (s && s.service) return swap(s); if (!s || (s.id && DC.selected !== s.id) || (s.room && DC.selected !== s.room) || (s.net && (DC.selected !== s.net || !s.el))) return null; return s.el || (!s.button ? null : ['clean', 'lid'].includes(s.button) || s.open ? `#card [data-act=${s.button}]` : '#card footer .main'); };
  const where = (s) => { // the place to tap on the drawing
    if (!s || press(s)) return null; const at = (name, id) => (view.name === name ? onScreen(DC.scenes[name].rect(id)) : null);
    return s.net ? (view.name === 'network' && DC.selected !== s.net ? s.net : null) : s.room ? at('room', s.room) : s.power ? (s.then && at('power', s.then)) || at('power', s.power) : s.service ? at('service', s.service) : s.id && view.name === 'rack' && rack().face === 'rear' ? onScreen(area(s)) : null;
  };
  const quiet = () => document.querySelector('#say').classList.remove('on');
  const lost = () => (!RESCUE.whole(game) ? 'A machine this rescue needs is gone. Press Undo, or start over.' : (game.over && game.over(game.at)) || '');
  const home = () => { const h = game.home || 'rack'; DC.go(h, h === 'rack' ? { rack: DC.state.racks[0].id } : {}); if (h === 'rack' && rack().face !== 'rear') rack().turn('rear'); DC.fit(); };

  /* ---------- the two steps: repair it, then see what it was ---------- */
  const steps = () => [
    { t: game.goal, leave: 'Leave', show: 'Give me a hint', enter: () => { asked = 0; }, go: () => { asked++; if (asked > 1) lead(); else home(); },
      instead: () => (lost() ? { label: 'Start over', run: () => play(game.id) } : null), p: () => lost() || (asked > 1 ? game.hint(game.at) : game.say(game.at)), el: () => press(spot()), at: () => where(spot()),
      done: () => !lost() && game.done(game.at), help: () => { helped = true; if (!DC.state.speed) DC.state.speed = 1; again = 0.01; asked = 1; DC.select(null); if (view.name === 'service') home(); else DC.fit(); DC.say('Leave it to me. The machines may need a moment to start.'); } },
    { t: () => `${game.back}${helped ? '' : `, in ${time(clock)}`}`, p: () => game.lesson, enter: () => { keep(game.id, helped ? null : clock); solved = game.id; DC.select(null); quiet(); DC.story.look(); if (DC.story.any) DC.tellStory(); else DC.openSheet(null); }, b: 'Finish' },
  ];

  function play(id) {
    if (!game) { if (COACH.on) COACH.stop(); if (MODE.chosen) MODE.end(); DC.save(); } const inside = !!game; game = null; if (inside) COACH.stop();
    DC.openSheet(null); DC.select(null); building = true; DC.slot = 'rescue'; try { game = RESCUE.build(id); } finally { building = false; } clock = again = 0; helped = false; quiet(); DC.save(); COACH.start(steps(), leave, 'Rescue');
  }
  let solved = null;
  function leave() { if (!game) return; game = null; const id = solved; solved = null; MODE.apply(); DC.slot = MODE.id; if (!DC.load()) DC.newGame(); MODE.home(); if (MODE.chosen) MODE.begin(); if (id) DC.emit('rescued', { id }); DC.openSheet('rescues'); } // told once the player's own game is back, so a listener changes the right one
  DC.on('restore', () => { if (!game || building) return; if (DC.slot !== 'rescue') { game = null; COACH.stop(); } else if (!DC.device(game.at.need[0])) { const { id } = game; setTimeout(() => { if (game) play(id); }); } }); // another mode was opened, or "Start a new game" was pressed
  DC.on('frame', (dt) => {
    if (!game || COACH.i !== 0) return; clock += dt; if (again && (again -= dt) <= 0) { again = 1; if (!lost()) game.fix(game.at); } // a hot breaker needs a few tries
    const s = spot(), k = s ? s.id || s.open || s.room || s.power || s.service || s.net || '' : ''; gone = s && s.open && !DC.selected ? gone + dt : 0; if (gone > 4) { gone = 0; lead(); } // a rack's card can't be tapped open from here
    if (k && k !== aim && !view.held) { const first = !aim; aim = k; if (!first) lead(); } else if (!s) aim = '';
  });
  DC.on('ready', () => { const hint = DC.hint; DC.hint = () => (game ? null : hint()); }); // the strip has the word

  /* ---------- where to find them ---------- */
  const NUM = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine'];
  DC.addSheet('rescues', { label: 'Rescues', title: 'Five-minute rescues', dock: false, render(b) {
    const done = best(); b.append(el('p', {}, 'Small datacenters in trouble, each with one thing to put right. Your own waits, and nothing happens to it while you are away.'), el('ul', { class: 'deals' }, RESCUE.LIST.map((m) => el('li', { class: 'call' }, el('div', {}, el('strong', {}, m.n), el('span', {}, m.d), m.id in done ? el('small', { class: 'good' }, done[m.id] ? `Solved, best time ${time(done[m.id])}` : 'Solved with help') : null), button(m.id in done ? 'Again' : 'Help out', () => play(m.id), { main: !(m.id in done), id: 'rescue-' + m.id })))));
  } });
  DC.addSheetPart('customers', () => { if (COACH.on || !DC.rules.customers) return null; const done = best(), n = RESCUE.LIST.filter((m) => !(m.id in done)).length; return el('div', { class: 'foot' }, el('h3', {}, 'Calls for help'), el('p', {}, n ? `${NUM[n] || n} other datacenter${n > 1 ? 's are' : ' is'} in trouble, and nobody there knows why.` : 'You solved every call. Can you do it faster?'), button('Five-minute rescues', () => DC.openSheet('rescues'), { id: 'rescues' })); });
  DC.rescue = { play, get on() { return !!game; }, get game() { return game; } };
})();

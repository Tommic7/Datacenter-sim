/* The "What went wrong" card. It is offered in the line at the top once an outage is over, and never opens by itself. */
(function () {
  'use strict';
  const DC = window.DC, view = DC.view, { el, button } = DC; let which = 0, offer = 0, visiting = false; // offer: seconds the line at the top stays

  const span = (s) => { s = Math.round(s); const m = Math.floor(s / 60), r = s % 60; return m ? `${m} min${r ? ` ${r} s` : ''}` : `${s} s`; };
  const after = (s, i) => (!i ? 'Where it started' : s < 1.5 ? 'Straight away' : `${span(s)} later`);
  const who = (l) => (l.length > 2 ? `${l.length} customers were` : l.length ? `${l.join(' and ')} ${l.length > 1 ? 'were' : 'was'}` : 'Part of the room was'), cap = (s) => s[0].toUpperCase() + s.slice(1);

  /* bring the machine behind a step into view */
  function show(at) {
    DC.openSheet(null); visiting = true; offer = 90; const id = at.id;
    if (at.on === 'customers') return DC.openSheet('customers'); if (at.on === 'network') return DC.net.show(at.at); if (at.on === 'room') return DC.go('room', {});
    if (at.on === 'cable') { const c = DC.cable(id); if (!c) return DC.go('network', {}); return DC.net.show({ link: id }); }
    if (['cooler', 'feed', 'generator', 'grid'].includes(at.on)) return DC.showAlert({ on: at.on, target: id, id: '' });
    if (DC.device(id) || DC.rack(id)) return DC.focus(id); DC.say('That machine is no longer here.');
  }

  DC.addSheet('story', { label: 'What went wrong', dock: false, render(b) {
    const all = DC.story.chains(), c = all[which] || all[0]; if (!c) return b.append(el('p', {}, 'Nothing has gone wrong yet.'));
    b.append(el('p', {}, `${cap(who(c.hurt))} offline ${c.over ? `for ${span(c.seconds)}` : 'and still ' + (c.hurt.length === 1 || !c.hurt.length ? 'is' : 'are')}.${c.left.length ? ` ${c.left.join(' and ')} left because of it.` : ''}`),
      el('ol', { class: 'chain' }, c.steps.map((s, i) => el('li', {}, el('button', { onclick: () => show(s.at), 'data-step': i }, el('small', {}, after(s.after, i)), s.text)))), c.tip ? el('p', { class: 'tip' }, el('b', {}, 'Next time. '), c.tip) : null);
    const like = !DC.rescue.on && DC.rules.customers && RESCUE.like(c); if (like && !RESCUE.solved().includes(like.id)) b.append(el('p', { class: 'like' }, `${like.n} has the same trouble. `, button('Practise there', () => DC.rescue.play(like.id), { id: 'practise' })));
    if (all.length > 1) b.append(el('div', {}, button('Something else broke too', () => { which = (all.indexOf(c) + 1) % all.length; DC.redrawSheet(); }, { id: 'other-story' })));
  } });
  DC.tellStory = () => { which = 0; visiting = false; offer = 0; DC.openSheet('story'); };

  DC.on('outage-over', () => { offer = 60; visiting = false; }); DC.on('outage', () => { offer = 0; visiting = false; which = 0; }); DC.on('restore', () => { if (!DC.story.any) offer = 0; });
  DC.on('frame', (dt) => { if (offer > 0 && document.querySelector('#sheet').hidden) offer -= dt; });
  DC.on('ready', () => { const hint = DC.hint; DC.hint = () => { const h = hint(); if (COACH.on || offer <= 0 || !DC.story.any || (h && !visiting && (DC.story.on || DC.net.cfg.fault || DC.net.now().storm.on))) return h; /* a new fault goes before an old story */ return visiting ? { text: 'Looking at what went wrong.', label: 'Back to the list', run: () => DC.openSheet('story') } : { text: 'Everything is back online.', label: 'What went wrong?', run: DC.tellStory }; }; });
  /* and it can be read again later, or while it is still going on */
  DC.addSheetPart('customers', () => { const c = !COACH.on && DC.story.chains()[0]; return c ? el('div', { class: 'foot' }, el('h3', {}, c.over ? 'The last outage' : 'An outage'), el('p', {}, c.steps[0].text), button('What went wrong', DC.tellStory, { id: 'story' })) : null; });
})();

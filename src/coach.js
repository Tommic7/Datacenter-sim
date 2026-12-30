/* Runs a list of steps in a strip at the top. It never blocks input: the player does the real thing, and a step
   ends when its done() says so.
   step: { t: title, p: one line, el: () => selector to pulse, at: () => id or rectangle on screen, go: () => bring it into view,
           done: () => bool, help: () => do it for the player, enter: () => once at the start, b: button text when there is no done,
           instead: () => { label, run } or null, a button to show in place of the help,
           show, leave: other words for 'Show me' and 'Skip' }
   go runs when the step starts and again when the player asks to be shown. */
const COACH = (function () {
  'use strict';
  const DC = window.DC, val = (v) => (typeof v === 'function' ? v() : v);
  let steps = null, i = 0, bar, ring, hit = null, end, shown = false, held = 0;
  let swapped = false;
  function draw() {
    const s = steps[i], { el, button } = DC, other = val(s.instead); swapped = !!other; const ask = other ? button(other.label, other.run, { id: 'coach-help' }) : !s.help ? null : button(shown || !s.go ? 'Do it for me' : s.show || 'Show me', () => { if (shown || !s.go) s.help(); else { shown = true; s.go(); draw(); } }, { id: 'coach-help' });
    bar.replaceChildren(el('div', { 'aria-live': 'polite' }, el('b', {}, val(s.t)), el('p', {}, val(s.p))), el('div', { class: 'do' }, s.done ? ask : button(s.b || 'Next', () => step(i + 1), { main: true, id: 'coach-next' }), i < steps.length - 1 ? button(s.leave || 'Skip', () => stop(false), { quiet: true, id: 'coach-skip' }) : null), el('i', { style: `--at:${(i / (steps.length - 1)) * 100}%`, role: 'progressbar', 'aria-label': 'Progress', 'aria-valuenow': i, 'aria-valuemin': 0, 'aria-valuemax': steps.length - 1 }));
    for (const b of bar.querySelectorAll('button')) b.classList.remove('btn');
  }
  function mark() {
    const s = steps[i], sel = val(s.el), e = sel ? document.querySelector(sel) : null;
    if (hit !== e) { if (hit) hit.classList.remove('coach-hit'); hit = e; if (e) { e.classList.add('coach-hit'); e.scrollIntoView({ block: 'nearest', inline: 'nearest' }); } }
    let r = e ? null : val(s.at); if (typeof r === 'string') r = DC.screenRect(r); ring.hidden = !r;
    if (r) { const m = r.w < 30 ? 7 : 4; Object.assign(ring.style, { left: r.x - m + 'px', top: r.y - m + 'px', width: r.w + m * 2 + 'px', height: r.h + m * 2 + 'px' }); }
  }
  function step(n) { i = n; shown = false; held = 0; if (i >= steps.length) return stop(true); const s = steps[i]; if (s.enter) s.enter(); draw(); if (s.go) s.go(); DC.refresh(); mark(); document.body.style.setProperty('--coach', bar.getBoundingClientRect().bottom + 'px'); }
  DC.on('frame', (dt) => { if (!steps) return; const s = steps[i]; if (s.done && s.done()) { if ((held += dt) > .35) step(i + 1); } else held = 0; if (steps) { const p = bar.querySelector('p'), t = val(steps[i].p); if (p.textContent !== t) p.textContent = t; if (!!val(steps[i].instead) !== swapped) draw(); mark(); } });
  function start(list, done, label = 'Tutorial') {
    if (steps) stop(false); steps = list; end = done; bar = DC.el('section', { id: 'coach', 'aria-label': label }); ring = DC.el('div', { class: 'coach-ring', hidden: true });
    document.querySelector('#stage').after(ring); document.querySelector('#top').after(bar); document.body.classList.add('coaching'); step(0);
  }
  function stop(finished) { if (hit) hit.classList.remove('coach-hit'); hit = null; bar.remove(); ring.remove(); steps = null; document.body.classList.remove('coaching'); if (end) end(finished); }
  const inset = DC.setInset; DC.setInset = (o) => inset(steps ? { ...o, t: Math.max(o.t, bar.getBoundingClientRect().bottom + 8) } : o); // keep the drawing clear of the strip
  const hint = DC.hint; DC.hint = () => (steps ? null : hint());
  const panel = () => { const p = DC.panelFor; DC.panelFor = (id) => (steps && val(steps[i].clear) && (DC.view.phone || DC.sideways()) ? null : p(id)); }; DC.on('ready', panel); // on a phone the card would cover the ports
  return { start, stop: () => steps && stop(false), get on() { return !!steps; }, get i() { return i; }, get count() { return steps ? steps.length : 0; } };
})();

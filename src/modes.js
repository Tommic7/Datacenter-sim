/* Which rules the game plays by, and the dialog that picks them. Each mode has its own save.
   The game reads the numbers from DC.rules and never checks a mode by name, so a new mode is one call:
   MODE.add('id', { n: name, d: one line, rules, enter(DC), exit() }) in a file loaded after this one. */
const MODE = (function (root) {
  'use strict';
  const DC = root.DC, KEY = 'coldaisle.mode';
  /* realistic values; other modes override some of them. Anything core.js has a rule for can be set here too */
  const BASE = {
    // money and customers (core.js)
    delivery: 0,         // hours. Nobody enjoys waiting for a van
    startCash: 18000,    // GUESS
    graceHours: 120,     // GUESS: how long a customer puts up with being offline
    locks: true,         // some gear opens once something is on your record, see proofs.js
    deadline: 1,         // multiplies the days agreed for a job
    breakerWatts: 2300,  // a 10 A strip, common in small rooms
    // the simulation (plant.js)
    speed: 5,            // GUESS: heat, batteries and booting run this many times faster than life
    boot: 25,            // seconds a machine takes to start, divided by speed
    breakers: true, heat: true, throttle: true, batteryMinutes: 5,
    outages: 1,          // grid failures per hour of play
    genFail: .15,        // GUESS: chance that one generator does not start in a blackout
    faultRate: 1, maxFaults: 3, spares: true, autoRepair: false, warnEarly: false,
    // cables and customers (the foundation)
    tugOut: true,        // a hard pull on a hanging cable takes its plug out
    rhythm: true,        // customers are busier at some hours
    // the interface
    autoCable: false,    // a mounted machine is cabled and switched on at once
    technician: 30,      // euro per cable, 0 = cabling help is free
    oneStep: false,      // a repair takes one press
    detail: true,        // show watts, port lists and what a feed failure would do
    money: true, customers: true, time: true,
  };
  const LIST = {
    easy: { n: 'Easy', d: 'Machines cable themselves and switch on. Breakers never trip, and customers never leave.', rules: { deadline: Infinity, boot: 5, tugOut: false, startCash: 40000, graceHours: Infinity, breakerWatts: Infinity, breakers: false, throttle: false, batteryMinutes: 15, outages: 0, genFail: 0, faultRate: .4, maxFaults: 1, spares: false, warnEarly: true, autoCable: true, technician: 0, oneStep: true, detail: false } },
    real: { n: 'Realistic', d: 'Overload a strip and its breaker opens. Work has to be ready on the agreed day. Run every cable yourself, or pay a technician.', rules: {} },
  };
  const store = (v) => { try { if (v) root.localStorage.setItem(KEY, v); return root.localStorage.getItem(KEY); } catch { return null; } };
  let id = LIST[store()] ? store() : null, dlg;
  const M = {
    LIST, ontutorial: null,
    get id() { return id || 'easy'; }, get chosen() { return !!id; },
    get rules() { return M.rulesOf(M.id); },
    rulesOf(k) { return { ...BASE, ...LIST[k].rules }; },                       // a fresh plain object each time
    tweak(o) { const m = LIST[M.id]; m.rules = { ...m.rules, ...o }; apply(); }, // change the current mode's rules while playing
    add(k, def) { LIST[k] = { rules: {}, ...def }; if (!id && store() === k) id = k; if (id === k) { DC.slot = k; apply(); } },
    begin() { const m = LIST[M.id]; if (m.enter) m.enter(DC); },
    end() { const m = LIST[M.id]; if (m.exit) m.exit(); },
    /* load a mode's own datacenter */
    open(k) { DC.save(); if (k) { id = k; store(k); } apply(); DC.slot = M.id; if (!DC.load()) DC.newGame(); home(); M.begin(); },
    set(k) { if (k === id) return; if (id) M.end(); M.open(k); },
    pick,
  };
  const apply = () => DC.setRules(M.rules);
  const home = () => { if (!DC.go) return; DC.openSheet(null); DC.select(null); DC.go(DC.state.racks.length ? 'rack' : 'room', {}); DC.fit(null, true); DC.refresh(); DC.refreshTools(); };
  M.home = home; M.apply = apply;

  function pick(taught = false) {
    const { el, button } = DC, first = !id;
    if (!dlg) { dlg = el('dialog', { id: 'pick', 'aria-labelledby': 'pickh' }); document.body.append(dlg); dlg.addEventListener('cancel', (e) => { if (!id) e.preventDefault(); }); dlg.addEventListener('click', (e) => { if (e.target === dlg && id) dlg.close(); }); }
    const teach = button(taught ? 'Play the tutorial again' : first ? 'Show me how first' : 'Play the tutorial', () => { dlg.close(); if (M.ontutorial) M.ontutorial(); }, { main: !taught, quiet: taught, id: 'tutorial' });
    dlg.replaceChildren(el('div', { class: 'in' }, el('h2', { id: 'pickh', tabindex: '-1', autofocus: true }, first ? 'How do you want to play?' : 'Change mode'), el('p', {}, first ? 'You can switch at any time.' : 'Each mode keeps its own datacenter, so nothing is lost when you switch.'),
      el('div', { class: 'opts' }, Object.entries(LIST).map(([k, v]) => el('button', { class: 'opt', 'data-mode': k, 'aria-pressed': first ? null : String(k === id), onclick: () => { dlg.close(); M.set(k); } }, el('b', {}, v.n), el('span', {}, v.d)))),
      el('div', { class: 'row' }, teach, first ? null : button('Close', () => dlg.close(), { quiet: true }))));
    if (!dlg.open) dlg.showModal();
  }

  apply(); DC.slot = M.id; // main.js loads this slot
  DC.on('ready', () => {
    DC.addSetting({ render: () => DC.el('div', { class: 'modeset' }, DC.el('span', {}, `${LIST[M.id].n} mode`), DC.button('Change mode', () => { DC.openSheet(null); pick(); }, { id: 'mode' }), DC.button('Tutorial', () => { DC.openSheet(null); if (M.ontutorial) M.ontutorial(); }, { id: 'tutorial' })) });
    M.begin(); if (!id) pick();
  });
  return M;
})(typeof window !== 'undefined' ? window : globalThis);
if (typeof module !== 'undefined') module.exports = MODE;

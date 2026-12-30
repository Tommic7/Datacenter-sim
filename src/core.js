/* Core: one global (DC), events, rules, the game state, saving and the clock.
   No drawing and no page access, so Node can load it for tests. */
(function (root) {
  'use strict';
  const DC = root.DC = {};

  /* ---------- events ---------- */
  const heard = {};
  DC.on = (name, fn) => { (heard[name] = heard[name] || []).push(fn); return () => { heard[name] = heard[name].filter((f) => f !== fn); }; };
  DC.emit = (name, data) => { for (const fn of heard[name] || []) fn(data); };

  /* ---------- rules: every number a mode may want to change ---------- */
  const BASE = {
    money: true,        // false: nothing costs anything
    customers: true,    // false: no offers and no contracts
    delivery: 0,        // game hours between order and arrival, 0 for at once
    hoursPerSecond: 1,  // game hours per real second at speed 1
    energyPrice: 0.28,  // euro per kWh
    income: 1,          // multiplies what customers pay
    startCash: 24000,
    offers: true,       // false: nobody new asks for anything
    locks: false,       // true: some gear and rules open only after something is proved, see proofs.js
    deadline: 1,        // multiplies the days agreed for a job, Infinity for no date
    graceHours: 120,    // how long a customer accepts being offline before leaving
    rhythm: true,       // customers are busier at some hours than others; false: machines work at a fixed 55%
    tugOut: true,       // pulling hard on a cable takes its plug out; false: it only tightens
    breakerWatts: 3680, // one 16 A strip at 230 V
    instantTrip: true,  // breakers open the moment they are overloaded; the plant switches this off, its breakers have to warm up
  };
  DC.rules = { ...BASE };
  DC.setRules = (changes) => { DC.rules = { ...BASE, ...changes }; DC.emit('rules', DC.rules); };

  /* ---------- state ---------- */
  DC.VERSION = 1;
  DC.fresh = () => ({
    v: DC.VERSION, next: 1, hours: 0, cash: DC.rules.startCash, speed: 1,
    racks: [], devices: [], cables: [], orders: [], contracts: [], offers: [], vents: {},
    feeds: { A: { up: true }, B: { up: true } }, ledger: { income: 0, energy: 0, bought: 0 },
  });
  DC.state = DC.fresh();
  DC.id = (prefix) => prefix + DC.state.next++;

  /* ---------- other files keep their own data in the save through this ---------- */
  const extras = {};
  DC.persist = (key, handlers) => { extras[key] = handlers; }; // { save() -> plain object, load(object or undefined) }

  DC.serialise = () => {
    const ext = {};
    for (const k in extras) ext[k] = extras[k].save();
    return JSON.parse(JSON.stringify({ ...DC.state, ext }));
  };
  DC.restore = (data) => {
    const { ext = {}, ...rest } = JSON.parse(JSON.stringify(data));
    if (rest.v !== DC.VERSION) throw new Error('This save was made by a different version of the game.');
    DC.state = { ...DC.fresh(), ...rest };
    for (const k in extras) extras[k].load(ext[k]);
    DC.changed('restore');
    DC.emit('restore');
  };

  /* ---------- undo: call DC.mark() before a player action ---------- */
  const past = [];
  DC.mark = () => { past.push(DC.serialise()); if (past.length > 40) past.shift(); };
  DC.unmark = () => past.pop();
  DC.canUndo = () => past.length > 0;
  DC.undo = () => {
    const was = past.pop(); if (!was) return false;
    const { hours, ledger } = DC.state; DC.restore(was);
    // the clock never runs backwards, and money earned since then stays earned
    const s = DC.state; s.cash += (ledger.income - s.ledger.income) - (ledger.energy - s.ledger.energy);
    s.ledger.income = ledger.income; s.ledger.energy = ledger.energy; s.hours = hours; return true;
  };
  DC.forget = () => { past.length = 0; };

  /* ---------- storage ---------- */
  DC.slot = 'main';
  const key = () => 'coldaisle.' + DC.slot;
  const store = () => { try { return root.localStorage; } catch { return null; } };
  DC.save = () => { try { store().setItem(key(), JSON.stringify(DC.serialise())); return true; } catch { return false; } };
  DC.load = () => {
    let raw = null;
    try { raw = store().getItem(key()); if (!raw) return false; DC.restore(JSON.parse(raw)); DC.forget(); return true; } catch {
      if (raw) { DC.unreadable = true; try { store().setItem(key() + '.unreadable', raw); } catch { /* full or private */ } } // the caller starts a new game over this save, so keep a copy
      return false;
    }
  };
  DC.useSlot = (name) => { DC.save(); DC.slot = name; if (!DC.load()) DC.newGame(); };
  DC.newGame = () => {
    DC.state = DC.fresh(); for (const k in extras) extras[k].load(undefined);
    DC.forget(); DC.seed(); DC.changed('new'); DC.emit('restore'); DC.save();
  };

  /* ---------- settings live outside the save, they belong to the player ---------- */
  DC.settings = { textures: true, shading: true, roughness: true, night: null, calm: null };
  DC.set = (name, value) => { DC.settings[name] = value; try { store().setItem('coldaisle.settings', JSON.stringify(DC.settings)); } catch { /* private window */ } DC.emit('settings', name); };
  DC.loadSettings = () => { try { Object.assign(DC.settings, JSON.parse(store().getItem('coldaisle.settings') || '{}')); } catch { /* keep defaults */ } };

  /* ---------- change tracking and the clock ---------- */
  DC.revision = 0;
  let dirty = false, sinceSave = 0;
  DC.changed = (why) => { DC.revision++; dirty = true; DC.emit('change', why); };

  /* seconds = real time since the last call. Listeners of 'frame' always run, 'tick' only while the clock does. */
  DC.step = (seconds) => {
    const dt = Math.min(0.1, seconds), speed = DC.state.speed;
    if (speed > 0) DC.emit('tick', { seconds: dt * speed, hours: dt * speed * DC.rules.hoursPerSecond });
    DC.emit('frame', dt);
    sinceSave += dt; if (sinceSave > 10 || (dirty && sinceSave > 1.5)) { sinceSave = 0; dirty = false; DC.save(); }
  };

  DC.euro = (n, sign) => (n < 0 ? '−' : sign && n > 0 ? '+' : '') + '€' + Math.abs(Math.round(n)).toLocaleString('en-GB');
  DC.watts = (w) => (w >= 1000 ? (w / 1000).toFixed(1) + ' kW' : Math.round(w) + ' W');
  if (typeof module !== 'undefined') module.exports = DC;
})(typeof window !== 'undefined' ? window : globalThis);

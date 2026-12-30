/* The player's own rules: single numbers of DC.rules changed on top of whatever mode is being played, kept per save.
     OWN.set(key, value)  OWN.reset(key)  OWN.reset()  OWN.has(key)  OWN.LIST      Read DC.rules as always; nothing else needs to know. */
const OWN = (function (root) {
  'use strict';
  const DC = root.DC, NEVER = 1e9, yes = (n, about) => ({ n, about, flag: true });
  const pick = (n, about, options) => ({ n, about, options }); // options: [[value, words], ...]
  const LIST = [
    ['Money and customers', {
      money: yes('Money', 'Off: everything is free.'), income: pick('Customers pay', '', [[0.5, 'half'], [1, 'as usual'], [1.5, 'half as much again'], [2, 'double'], [4, 'four times']]), energyPrice: pick('Electricity per kWh', '', [[0, 'free'], [0.14, '€0.14'], [0.28, '€0.28'], [0.56, '€0.56'], [1.12, '€1.12']]),
      customers: yes('Customers', 'Off: nobody asks for anything.'), graceHours: pick('A customer who is offline leaves after', '', [[12, '12 hours'], [24, 'a day'], [72, '3 days'], [168, 'a week'], [NEVER, 'never']]), deadline: pick('Time to finish what you agreed', '', [[0.5, 'half'], [1, 'as usual'], [2, 'double'], [NEVER, 'no limit']]),
      rhythm: yes('Busy and quiet hours', 'Off: machines work evenly all day.'), locks: yes('Earn better parts', 'Off: the whole shop is open.'),
    }],
    ['Power', {
      breakers: yes('Breakers can open', 'Off: a strip carries any load.'), breakerWatts: pick('Each power strip carries', '', [[2300, '10 A'], [3680, '16 A'], [7360, '32 A'], [NEVER, 'any load']]), outages: pick('Power cuts', '', [[0, 'never'], [0.5, 'rarely'], [1, 'sometimes'], [3, 'often']]), batteryMinutes: pick('Batteries last at full load', '', [[2, '2 minutes'], [5, '5 minutes'], [15, '15 minutes'], [60, 'an hour']]), genFail: pick('A generator refuses to start', '', [[0, 'never'], [0.15, '1 in 7 times'], [0.5, 'half the time']]),
    }],
    ['Heat and wear', {
      heat: yes('Heat', 'Off: the air never warms up.'), throttle: yes('Hot machines slow down', 'And switch off when it gets too hot.'), faultRate: pick('Parts wear out', '', [[0, 'never'], [0.4, 'slowly'], [1, 'as usual'], [3, 'fast']]), warnEarly: yes('Warn me before things fail', ''), spares: yes('Repairs use spare parts', 'Off: you always have one in hand.'),
    }],
    ['Help', { autoCable: yes('Machines cable themselves', 'When you fit one in a rack.'), oneStep: yes('Repair with one press', ''), tugOut: yes('A hard pull takes a plug out', '') , detail: yes('Show the details', 'Watts, port lists and what a failure would do.') }],
    ['Time', { hoursPerSecond: pick('One second at normal speed is', '', [[0.25, '15 minutes'], [0.5, 'half an hour'], [1, 'an hour'], [2, '2 hours']]), boot: pick('Machines start', '', [[0, 'at once'], [15, 'quickly'], [60, 'as usual'], [180, 'slowly']]) }],
  ];
  const spec = {}; for (const [, group] of LIST) Object.assign(spec, group);
  const good = (k, v) => Object.hasOwn(spec, k) && (spec[k].flag ? typeof v === 'boolean' : spec[k].options.some(([x]) => x === v));
  let mine = {}, base = { ...DC.rules }, slot = DC.slot;
  const plain = DC.setRules, apply = () => plain({ ...base, ...Object.fromEntries(Object.entries(mine).map(([k, v]) => [k, v === NEVER ? Infinity : v])) });
  DC.setRules = (changes) => { base = { ...changes }; apply(); };
  const load = (d) => { const next = Object.fromEntries(Object.entries(d && typeof d === 'object' ? d : {}).filter(([k, v]) => good(k, v))), same = JSON.stringify(next) === JSON.stringify(mine); mine = next; slot = DC.slot; if (!same) apply(); };
  let keep = null; DC.persist('ownrules', { save: () => mine, load: (d) => load(keep || d) });
  const start = DC.newGame; DC.newGame = () => { keep = slot === DC.slot ? mine : {}; if (slot !== DC.slot) load({}); try { start(); } finally { keep = null; } }; // starting over keeps your rules; another mode's first game doesn't inherit them
  const now = (k) => { const v = DC.rules[k]; return v === Infinity ? NEVER : v; };
  const O = {
    LIST: LIST.map(([n, g]) => [n, Object.entries(g).map(([k, v]) => ({ k, ...v }))]), get mine() { return { ...mine }; }, now, has: (k) => Object.hasOwn(mine, k), get count() { return Object.keys(mine).length; },
    /* a rule nobody has built yet, or one this mode does not use, is not offered */
    offered: (k) => DC.rules[k] !== undefined,
    set(k, v) { if (!good(k, v)) return false; DC.mark(); mine = { ...mine }; delete mine[k]; apply(); if (now(k) !== v) mine[k] = v; apply(); DC.changed('rules'); return true; },
    reset(k) { DC.mark(); if (k) { mine = { ...mine }; delete mine[k]; } else mine = {}; apply(); DC.changed('rules'); },
  };
  return O;
})(typeof window !== 'undefined' ? window : globalThis);
if (typeof module !== 'undefined') module.exports = OWN;

/* Servers the player designs. A design is a short recipe, and its kind name spells it out, for example
   'own-2u-c8x1-big12-r6-f4-p2-g0'. DC.madeKind(name) turns that into an ordinary entry in DC.catalog, so the rest of the
   game sees a machine like any other, with own: true. No drawing here; src/build-ui.js has the workbench.
     BUILD.spec(name) <-> BUILD.name(spec)    BUILD.fix(spec) -> the nearest one that can be built    BUILD.sheet(spec) -> price, cores, watts...
     DC.act.saveDesign(name, spec)  dropDesign(kind)  refit(deviceId, spec)     DC.designs() -> [{ kind, name }]
   Parts that can be locked ask DC.unlocked('part:cpu-16') and so on. Watts and prices are GUESSES, set beside the stock machines. */
const BUILD = (function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state;
  const CASE = {
    '1u': { n: '1U, thin', u: 1, price: 800, idle: 45, kg: 11, bays: 8, cards: 0, fans: 8, disks: ['flash', 'nvme'] },
    '2u': { n: '2U, big disks or cards', u: 2, price: 1300, idle: 60, kg: 17, bays: 12, cards: 3, fans: 6, disks: ['big', 'nvme'] },
    '4u': { n: '4U, a lot of both', u: 4, price: 2400, idle: 90, kg: 29, bays: 24, cards: 7, fans: 8, disks: ['big', 'nvme'], lock: 'chassis:4u' },
  };
  const CPU = {
    4: { n: '4 cores, frugal', cores: 4, price: 450, idle: 14, max: 50 }, 8: { n: '8 cores', cores: 8, price: 1100, idle: 30, max: 190 },
    16: { n: '16 cores', cores: 16, price: 2100, idle: 45, max: 260, lock: 'part:cpu-16' }, 32: { n: '32 cores', cores: 32, price: 4400, idle: 70, max: 340, lock: 'part:cpu-32' },
  };
  const DISK = {
    flash: { n: 'Flash', tb: 4, price: 180, idle: 2, max: 5 }, big: { n: 'Hard disks', tb: 16, price: 180, idle: 6, max: 9 },
    nvme: { n: 'Fast flash', tb: 8, price: 420, idle: 5, max: 12, rebuild: 4, lock: 'part:nvme' },
  };
  const SAFE = { 0: { n: 'None', raid: 'raid0', need: 1 }, 5: { n: 'One disk', raid: 'raid5', need: 2 }, 6: { n: 'Two disks', raid: 'raid6', need: 4 } }, LOSE = { 0: 0, 5: 1, 6: 2 };
  const CARD = { price: 2300, idle: 40, max: 300, kg: 1.2, bays: 3, lock: 'part:gpu' }, STICK = { price: 140, watts: 3, cores: 4 }, FAN = { price: 35, idle: 2, max: 14 }, PSU = { price: 210 };
  const FIRST = { box: '1u', cpu: 8, cpus: 1, disk: 'flash', disks: 2, safe: 5, fans: 6, psus: 2, cards: 0 };

  if (!DC.unlocked) DC.unlocked = () => true; if (!DC.lockReason) DC.lockReason = () => '';
  const lim = (v, a, b) => Math.max(a, Math.min(b, Math.round(Number.isFinite(+v) ? +v : a)));
  const bays = (s) => CASE[s.box].bays - s.cards * CARD.bays;
  function fix(o) {
    const s = { ...FIRST, ...o }; if (!Object.hasOwn(CASE, s.box)) s.box = FIRST.box; if (!Object.hasOwn(CPU, s.cpu)) s.cpu = FIRST.cpu; if (!Object.hasOwn(SAFE, s.safe)) s.safe = 0; const c = CASE[s.box];
    s.cpu = +s.cpu; s.safe = +s.safe; s.cpus = lim(s.cpus, 1, 2); s.cards = lim(s.cards, 0, c.cards); if (!c.disks.includes(s.disk)) s.disk = c.disks[0]; s.disks = lim(s.disks, 1, bays(s)); if (s.disks < SAFE[s.safe].need) s.safe = s.disks >= 2 && s.safe ? 5 : 0;
    s.fans = lim(s.fans, 2, c.fans); s.psus = lim(s.psus, 1, 2); return s;
  }
  const name = (s) => `own-${s.box}-c${s.cpu}x${s.cpus}-${s.disk}${s.disks}-r${s.safe}-f${s.fans}-p${s.psus}-g${s.cards}`;
  function spec(k) { const m = /^own-(\du)-c(\d+)x(\d)-([a-z]+)(\d+)-r(\d)-f(\d)-p(\d)-g(\d)$/.exec(k || ''); if (!m) return null; const s = fix({ box: m[1], cpu: +m[2], cpus: +m[3], disk: m[4], disks: +m[5], safe: +m[6], fans: +m[7], psus: +m[8], cards: +m[9] }); return name(s) === k ? s : null; }
  const sticks = (s) => Math.max(2, Math.ceil((CPU[s.cpu].cores * s.cpus) / STICK.cores));
  function sheet(s) {
    const c = CASE[s.box], p = CPU[s.cpu], d = DISK[s.disk], ram = sticks(s);
    return {
      cores: p.cores * s.cpus, storage: (s.disks - LOSE[s.safe]) * d.tb, gpu: s.cards, sticks: ram,
      price: c.price + p.price * s.cpus + STICK.price * ram + d.price * s.disks + FAN.price * s.fans + PSU.price * s.psus + CARD.price * s.cards,
      idle: Math.round(c.idle + p.idle * s.cpus + STICK.watts * ram + d.idle * s.disks + FAN.idle * s.fans + CARD.idle * s.cards), max: Math.round(c.idle + p.max * s.cpus + STICK.watts * ram + d.max * s.disks + FAN.max * s.fans + CARD.max * s.cards),
      kg: Math.round(c.kg + s.disks * (s.disk === 'big' ? 0.7 : 0.1) + s.cards * CARD.kg + s.psus), hotter: Math.round(26 * Math.pow(1 / s.fans, 1.5)), // degrees a machine gains when one of its fans dies, the plant's own rule
    };
  }
  /* parts in this design the player may not buy yet, except those already in the machine */
  const locked = (s, had) => [CASE[s.box].lock, CPU[s.cpu].lock, DISK[s.disk].lock, s.cards ? CARD.lock : null].filter((id) => id && !DC.unlocked(id) && !(had && [CASE[had.box].lock, CPU[had.cpu].lock, DISK[had.disk].lock, had.cards >= s.cards ? CARD.lock : null].includes(id)));

  /* ---------- a recipe becomes a kind ---------- */
  DC.madeKind = (k) => {
    if (Object.hasOwn(DC.catalog, k)) return DC.catalog[k]; const s = spec(k); if (!s) return null; const q = sheet(s), u = CASE[s.box].u, y = (u - 1) * DC.U;
    return DC.addKind(k, {
      name: 'Custom server', about: about(s), own: true, spec: s, shop: false, u, price: q.price, idle: q.idle, max: q.max, kg: q.kg, drives: s.disks, cards: s.cards,
      gives: { ...(q.cores ? { compute: q.cores } : {}), storage: q.storage, ...(q.gpu ? { gpu: q.gpu } : {}) },
      parts: { disk: s.disks, fan: s.fans, dimm: q.sticks, psu: s.psus, raid: SAFE[s.safe].raid, rebuild: DISK[s.disk].rebuild || 1 },
      ports: [...[34, 112].slice(0, s.psus).map((x, i) => ({ id: 'psu' + (i + 1), type: 'c14', x, y: y + 12, label: s.psus > 1 ? `power supply ${i + 1}` : 'power supply' })), { id: 'mgmt', type: 'rj45', x: 186, y: y + 25, label: 'management port' }, { id: 'eth1', type: 'rj45', x: 232, y: y + 25, label: 'network port 1' }, { id: 'eth2', type: 'rj45', x: 250, y: y + 25, label: 'network port 2' }],
    });
  };
  function about(s) {
    const q = sheet(s), safe = !LOSE[s.safe] ? 'Losing a disk loses its data.' : `Survives losing ${s.safe === 6 ? 'two disks' : 'a disk'}.`;
    return `${q.cores} cores${s.cards ? `, ${s.cards} graphics card${s.cards > 1 ? 's' : ''}` : ''} and ${q.storage} TB. ${safe}${s.psus < 2 ? ' One power supply, so it stops when that feed does.' : ''}`;
  }

  /* ---------- designs in the save ---------- */
  let list = []; DC.designs = () => list;
  const show = () => { for (const k of Object.values(DC.catalog)) if (k.own) { const d = list.find((x) => x.kind === k.kind); k.shop = !!d; k.name = d ? d.name : 'Custom server'; } };
  const prepare = () => { for (const o of [...S().devices, ...S().orders, ...list]) if (String(o.kind).startsWith('own-')) DC.madeKind(o.kind); show(); };
  DC.persist('designs', { save: () => list, load(d) { list = (Array.isArray(d) ? d : []).filter((x) => x && spec(x.kind)).map((x) => ({ kind: x.kind, name: String(x.name).slice(0, 28) })); prepare(); } });
  const no = (why) => ({ ok: false, why });
  DC.act.saveDesign = (title, o) => {
    const s = fix(o), kind = name(s), n = String(title || '').replace(/\s+/g, ' ').trim().slice(0, 28); if (!n) return no('Give your design a name first.');
    const shut = locked(s); if (shut.length) return no(DC.lockReason(shut[0]) || 'You can’t buy that part yet.'); const same = list.find((x) => x.name.toLowerCase() === n.toLowerCase() && x.kind !== kind); if (same) return no('You already have a design with that name.');
    DC.mark(); DC.madeKind(kind); const old = list.find((x) => x.kind === kind); if (old) old.name = n; else list = [...list, { kind, name: n }]; show(); DC.changed('design'); return { ok: true, kind };
  };
  DC.act.dropDesign = (kind) => { if (!list.some((x) => x.kind === kind)) return no('That design is already gone.'); DC.mark(); list = list.filter((x) => x.kind !== kind); show(); DC.changed('design'); return { ok: true }; }; // machines built from it stay as they are

  /* ---------- change the parts of a machine you own ---------- */
  const STOCK = { compute: { box: '1u', cpu: 8, cpus: 1, disk: 'flash', disks: 8, safe: 5, fans: 6, psus: 2, cards: 0 }, storage: { box: '2u', cpu: 4, cpus: 1, disk: 'big', disks: 12, safe: 6, fans: 4, psus: 2, cards: 0 } };
  const specOf = (d) => DC.kind(d).spec || STOCK[d.kind] || null;
  const refitCost = (d, o) => { const diff = sheet(fix(o)).price - DC.kind(d).price; return Math.round(diff > 0 ? diff : diff * 0.5); }; // parts you take out sell for half, like everything else
  DC.act.refit = (id, o) => {
    const d = DC.device(id), had = d && specOf(d); if (!had) return no('Only servers can be refitted.'); const s = fix({ ...o, box: had.box }), kind = name(s), k = DC.kind(d); if (kind === d.kind) return { ok: true, cost: 0 };
    const shut = locked(s, had); if (shut.length) return no(DC.lockReason(shut[0]) || 'You can’t buy that part yet.');
    if (d.on) return no('Switch it off first.'); if (s.psus < 2 && DC.cableAt(`${id}:psu2`)) return no('Unplug power supply 2 before you take it out.');
    const cost = refitCost(d, s); if (DC.rules.money && cost > 0 && S().cash < cost) return no(`That costs ${DC.euro(cost)}, and you have ${DC.euro(S().cash)}.`);
    DC.mark(); if (DC.rules.money) { S().cash -= cost; if (cost > 0) S().ledger.bought += cost; } const fresh = DC.madeKind(kind), swapped = k.own ? had.disk !== s.disk || had.safe !== s.safe : true; d.kind = kind; show();
    DC.emit('refit', { device: d, parts: fresh.parts, disks: swapped }); DC.changed('device'); return { ok: true, cost };
  };

  return { CASE, CPU, DISK, SAFE, CARD, FIRST, fix, name, spec, sheet, about, locked, bays, specOf, refitCost, prepare };
})(typeof window !== 'undefined' ? window : globalThis);
if (typeof module !== 'undefined') module.exports = BUILD;

/* What you can own. Sizes and port positions are in millimetres, seen from the rear, from the machine's top-left corner. */
(function (root) {
  'use strict';
  const DC = root.DC;
  DC.U = 44.45; DC.W = 482.6; // one rack unit, and the width of a 19-inch panel

  DC.PORT = { // size in mm, and what a player calls it
    c14: { w: 27, h: 20, name: 'power inlet' }, c13: { w: 27, h: 20, name: 'power outlet' },
    rj45: { w: 13.4, h: 12, name: 'copper port' }, sfp: { w: 14, h: 10.5, name: 'fibre port' }, lc: { w: 14, h: 11, name: 'carrier fibre' },
  };
  DC.CABLE = {
    power: { d: 8, name: 'power cord', price: 6, ends: [['c13', 'c14']] },
    copper: { d: 5.6, name: 'copper patch cord', price: 9, ends: [['rj45', 'rj45']] },
    fibre: { d: 3.2, name: 'fibre patch cord', price: 28, ends: [['sfp', 'sfp'], ['sfp', 'lc']] },
  };
  DC.cableFor = (a, b) => Object.keys(DC.CABLE).find((k) => DC.CABLE[k].ends.some(([p, q]) => (p === a && q === b) || (p === b && q === a))) || null;

  const row = (n, prefix, type, x, y, pitch, label) => Array.from({ length: n }, (_, i) => ({ id: prefix + (i + 1), type, x: x + i * pitch, y, label: `${label} ${i + 1}` }));
  const twoRows = (n, prefix, type, x, pitch, label) => Array.from({ length: n }, (_, i) => ({ id: prefix + (i + 1), type, x: x + (i >> 1) * pitch + (i >> 3) * 6, y: 8 + (i % 2) * 16, label: `${label} ${i + 1}`, flip: i % 2 === 0 }));

  const K = DC.catalog = {};
  /* add(kind, { name, about, u, price, idle, max, kg, ports, shop, passes, gives, art }) */
  DC.addKind = (kind, spec) => { K[kind] = { kind, u: 1, price: 0, idle: 0, max: 0, kg: 5, ports: [], shop: true, gives: {}, ...spec }; return K[kind]; };

  DC.addKind('compute', {
    name: 'Compute server', about: 'Runs customers’ software. Two power supplies, so it can survive losing one feed.',
    u: 1, price: 3200, idle: 110, max: 360, kg: 17, gives: { compute: 8 }, drives: 8,
    ports: [
      { id: 'psu1', type: 'c14', x: 34, y: 12, label: 'power supply 1' }, { id: 'psu2', type: 'c14', x: 112, y: 12, label: 'power supply 2' },
      { id: 'mgmt', type: 'rj45', x: 186, y: 25, label: 'management port' }, ...row(2, 'eth', 'rj45', 232, 25, 18, 'network port'),
    ],
  });
  DC.addKind('storage', {
    name: 'Storage server', about: 'Twelve large drives for files, backups and video.',
    u: 2, price: 5400, idle: 170, max: 320, kg: 31, gives: { storage: 160 }, drives: 12,
    ports: [
      { id: 'psu1', type: 'c14', x: 34, y: 56, label: 'power supply 1' }, { id: 'psu2', type: 'c14', x: 112, y: 56, label: 'power supply 2' },
      { id: 'mgmt', type: 'rj45', x: 186, y: 69, label: 'management port' }, ...row(2, 'eth', 'rj45', 232, 69, 18, 'network port'),
    ],
  });
  DC.addKind('switch', {
    name: '24-port switch', about: 'Joins machines into one network. Copper to the servers, fibre to the carrier or another switch.',
    u: 1, price: 1450, idle: 45, max: 70, kg: 4, passes: 'network',
    ports: [{ id: 'psu1', type: 'c14', x: 34, y: 12, label: 'power inlet' }, ...twoRows(24, 'p', 'rj45', 92, 16.4, 'port'), ...twoRows(4, 'up', 'sfp', 326, 18, 'fibre port')],
  });
  DC.addKind('carrier', {
    name: 'Carrier panel', about: 'Where the internet enters the room. Four fibre pairs, no power needed.',
    u: 1, price: 0, kg: 2, shop: false, fixed: true, source: 'network', ports: row(4, 'line', 'lc', 60, 17, 34, 'line'),
  });
  DC.addKind('blank', { name: 'Blanking panel', about: 'Covers an empty space so hot air cannot loop back to the front.', u: 1, price: 18, kg: 0.6 });
  DC.addKind('strip', { // the vertical power strips that come with every rack
    name: 'Power strip', about: 'Ten outlets on one 16 A breaker.', u: 0, shop: false, fixed: true, vertical: true, w: 46, h: 860,
    ports: Array.from({ length: 10 }, (_, i) => ({ id: 'o' + (i + 1), type: 'c13', x: 9.5, y: 92 + i * 74, label: `outlet ${i + 1}` })),
  });

  DC.RACK = { price: 1350, units: [24, 42], w: 0.8, d: 1.2 }; // metres on the floor
  DC.ROOM = { w: 7.2, h: 5.4, tile: 0.6, door: { wall: 'bottom', x: 5.4, w: 1.2 } }; // inside walls, metres
})(typeof window !== 'undefined' ? window : globalThis);

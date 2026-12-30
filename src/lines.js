/* Puts the digger in the street on the list of faults, next to the ones for power and cooling. The line itself is in network.js. */
(function (root) {
  'use strict';
  const DC = root.DC, faults = DC.plantFaults, targets = DC.plantTargets;
  const DIGGER = { id: 'line', name: 'Digger cuts an outside line', group: 'network', target: 'line', start: (id) => DC.net.cutLine(id), stop: (id) => DC.net.mendLine(id), over: (id) => !DC.net.cfg.cut[id] };
  DC.plantFaults = () => [...faults(), DIGGER];
  DC.plantTargets = (kind) => (kind === 'line' ? DC.net.lines().map(({ id, name }) => ({ id, name })) : targets(kind));
})(typeof window !== 'undefined' ? window : globalThis);

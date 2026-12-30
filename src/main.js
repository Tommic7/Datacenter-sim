/* Starts the game. Add new files to index.html before this one. */
(function () {
  'use strict';
  const DC = window.DC; DC.loadSettings(); if (DC.settings.calm == null) DC.settings.calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (!DC.load()) { DC.newGame(); }
  DC.view.phone = window.innerWidth < 760; DC.startView(document.querySelector('#stage')); DC.startUI();
  DC.go(DC.state.racks.length ? 'rack' : 'room', {}); DC.fit(null, true); DC.emit('ready');
  addEventListener('pagehide', DC.save); document.addEventListener('visibilitychange', () => { if (document.hidden) DC.save(); });
})();

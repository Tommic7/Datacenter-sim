/* Wiping an air handler's filter clean with a finger, in the room. */
(function () {
  'use strict';
  const DC = window.DC, G = DC.plant, view = DC.view, room = DC.scenes.room, bits = [];
  const state = (id) => G.st.coolers[id], box = (f) => ({ x: f.x + 0.09, y: f.y + 0.1, w: f.w - 0.18, h: 0.4 });
  let fixtures = [];
  /* near enough to wipe, or the finger covers the whole filter */
  const close = (f) => box(f).w * view.s > 110;
  const why = (id) => { const C = state(id); return C.run && !DC.rules.oneStep ? 'Switch the air handler off first, or the fan pulls the dust in.' : ''; };
  DC.on('restore', () => { for (const k of G.coolers) DC.dust.of(k.id).settle(); });

  function done(id) { const C = state(id), r = G.act(C.run ? { do: 'fix', target: id } : { do: 'clean-filter', target: id }); DC.dust.of(id).settle(); DC.say(r.ok ? 'The filter is clean.' : r.why); }
  const grab = room.grab;
  room.grab = (p) => {
    const f = !room.placing && fixtures.find((q) => { const b = box(q), m = 0.03; return p.x > b.x - m && p.x < b.x + b.w + m && p.y > b.y - m && p.y < b.y + b.h + m; });
    if (!f || !close(f) || !state(f.id) || state(f.id).clog < 0.1) return grab(p);
    const b = box(f), m = DC.dust.of(f.id), stop = why(f.id), hand = Math.max(0.13, (p.touch ? 20 : 15) / (b.w * view.s)); let last = p, over = false, told = 0;
    return {
      start() { if (stop) DC.say(stop); },
      move(q) {
        const C = state(f.id); if (stop || over || !C) return; const was = m.left, took = m.wipe((last.x - b.x) / b.w, (last.y - b.y) / b.h, (q.x - b.x) / b.w, (q.y - b.y) / b.h, hand, b.h / b.w); last = q; if (!took) return;
        if (!DC.settings.calm) for (let i = 0; i < 3 && bits.length < 60; i++) bits.push({ x: q.x + (Math.random() - 0.5) * 0.06, y: q.y, vx: (Math.random() - 0.5) * 0.25, vy: 0.05 + Math.random() * 0.2, life: 0.8 });
        if (m.left < 0.12) { over = true; done(f.id); } else { C.clog *= m.left / was; if (view.time - told > 0.25) { told = view.time; DC.changed('dust'); } } // the air gets easier to pull with every stroke
      },
      up() { if (!stop && !over) DC.changed('dust'); },
    };
  };
  DC.on('frame', (dt) => { for (let i = bits.length - 1; i >= 0; i--) { const d = bits[i]; d.life -= dt; d.vy += dt * 0.5; d.x += d.vx * dt; d.y += d.vy * dt; if (d.life <= 0) bits.splice(i, 1); } });
  DC.addLayer('room', (c) => { if (!bits.length) return; c.save(); c.fillStyle = '#b09e80'; for (const d of bits) { c.globalAlpha = Math.min(1, d.life * 1.6) * 0.8; c.fillRect(d.x, d.y, 0.012, 0.012); } c.restore(); });

  const each = (list) => { fixtures = list; for (const f of list) {
    const buttons = f.buttons;
    f.buttons = function () {
      const list = buttons.call(this), C = state(f.id); if (!C || C.clog < 0.1) return list; // always there, so the card and the view keep still while you wipe
      list.push(DC.button('Wipe the filter', () => { const b = box(f); DC.fit({ x: b.x - 0.08, y: b.y - 0.34, w: b.w + 0.16, h: b.h + 0.42 }); DC.say(why(f.id) || 'Rub the dust off with your finger or the mouse.'); }, { id: 'wipe' })); return list;
    };
  } };
  DC.on('stand', each); each(DC.fixtures.filter((f) => f.cooler));
})();

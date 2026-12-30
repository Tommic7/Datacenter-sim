/* When the room has no power the lights go out. Lamps still shine, and the pointer or last touch is a flashlight.
   The dark is laid over the finished picture, so nothing underneath has to be painted again. */
(function () {
  'use strict';
  const DC = window.DC, view = DC.view, pal = DC.pal, G = DC.plant;
  const NIGHT = [5, 11, 20], beam = { x: 0, y: 0, on: false };
  let level = 0, back = 9; // how dark it is, 0..1, and seconds since the power came back
  const deep = () => (DC.settings.shading ? 0.84 : 0.3); // with shading off the room only dims
  DC.blackout = { get dark() { return level; }, beam };

  DC.on('frame', (dt) => {
    const out = !G.st.bus;
    if (out) { back = 0; level += (1 - level) * (1 - Math.exp(-dt * 14)); } else if (level) {
      back += dt; // tubes catch, drop out once, and stay on
      level = DC.settings.calm ? Math.max(0, 1 - back * 1.5) : back < 0.12 ? 0.35 : back < 0.3 ? 0.9 : back < 0.9 ? 0.4 * (1 - (back - 0.3) / 0.6) : 0;
    }
    const p = view.pointer; if (p) { const k = beam.on ? 1 - Math.exp(-dt * 16) : 1; beam.x += (p.sx - beam.x) * k; beam.y += (p.sy - beam.y) * k; beam.on = true; } // it stays where the finger left it
  });

  let spot = null, spotAlpha = -1;
  function circle(a) { // the dark with a soft hole in it: a hot centre, a wide spill
    const n = 256; if (!spot) { spot = document.createElement('canvas'); spot.width = spot.height = n; } if (a === spotAlpha) return spot; spotAlpha = a;
    const g = spot.getContext('2d'), h = n / 2, r = g.createRadialGradient(h, h, 0, h, h, h - 1); g.clearRect(0, 0, n, n);
    for (let i = 0; i <= 20; i++) { const d = i / 20, t = Math.max(0, Math.min(1, (d - 0.16) / 0.84)), k = t * t * (3 - 2 * t); r.addColorStop(d, `rgba(${NIGHT},${(a * (0.06 + 0.94 * k)).toFixed(3)})`); }
    g.fillStyle = r; g.fillRect(0, 0, n, n); return spot;
  }
  function darken(c) { // flat dark around the beam, which is cheap, and the picture of the beam only where it falls
    const a = Math.round(level * deep() * 100) / 100, W = c.canvas.width, H = c.canvas.height, q = view.dpr; if (a <= 0) return;
    c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.fillStyle = `rgba(${NIGHT},${a})`;
    if (!beam.on) { beam.x = view.w / 2; beam.y = view.h * 0.42; }
    const r = Math.round(Math.max(130, Math.min(230, Math.min(view.w, view.h) * 0.34)) * q), x = Math.round(beam.x * q) - r, y = Math.round(beam.y * q) - r, s = r * 2, y0 = Math.max(0, y), y1 = Math.min(H, y + s);
    c.fillRect(0, 0, W, y0); c.fillRect(0, y1, W, H - y1); if (y1 > y0) { c.fillRect(0, y0, x, y1 - y0); c.fillRect(x + s, y0, W - x - s, y1 - y0); }
    c.drawImage(circle(a), x, y, s, s); c.restore();
  }
  const halo = (c, x, y, r, colour, a) => { c.save(); c.globalAlpha = a * level; c.globalCompositeOperation = 'lighter'; const g = c.createRadialGradient(x, y, 0, x, y, r); g.addColorStop(0, colour); g.addColorStop(1, 'rgba(0,0,0,0)'); c.fillStyle = g; c.fillRect(x - r, y - r, r * 2, r * 2); c.restore(); };

  DC.addLayer('rack', (c) => {
    if (level < 0.02) return; darken(c); const sc = DC.scenes.rack; c.save(); c.globalAlpha = Math.min(1, level * 1.4);
    for (const d of DC.state.devices) {
      if (d.rack !== sc.rack) continue; const k = DC.kind(d), b = sc.rect(d.id); if (!b || (k.vertical && sc.face === 'front')) continue;
      c.save(); c.translate(b.x, b.y); if (d.kind === 'strip') { c.beginPath(); c.rect(9, 18, b.w - 18, 26); c.rect(18, 79, 10, 10); c.clip(); } // only its display and lamp give light
      DC.drawMachine(c, d, sc.face, view, 'lights'); c.restore();
    }
    c.restore();
  });
  DC.addLayer('room', (c) => {
    if (level < 0.02) return; darken(c); const R = DC.ROOM;
    for (const r of DC.state.racks) { const n = DC.inRack(r.id).filter((d) => DC.running(d)).length; if (n) halo(c, r.x + DC.RACK.w / 2, r.facing === 'down' ? r.y + DC.RACK.d : r.y, 0.35 + Math.min(0.5, n * 0.05), pal.live, 0.55); }
    const x = R.door.x + R.door.w / 2, y = R.h + 0.1; halo(c, x, y, 0.8, '#1fae62', 0.5); c.save(); c.globalAlpha = level; c.fillStyle = '#128a4a'; c.beginPath(); c.roundRect(x - 0.24, y - 0.09, 0.48, 0.18, 0.03); c.fill(); DC.text(c, 'Exit', x, y + 0.005, 0.13, { align: 'center', weight: 700, fill: '#eafff3' }); c.restore(); // it has its own battery
  });
})();

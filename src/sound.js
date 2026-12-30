/* Sound you can diagnose by. Everything heard comes from what the machines are doing, and nothing is a recording.
   Three parts: LOOPS makes the raw sounds as plain numbers, mix() decides what is heard from the state of the game,
   and player() feeds that to Web Audio. The first two need no page, so Node can test them.
   It reads DC.plant when power and cooling are there, and works without it. It never changes the game. */
(function (root) {
  'use strict';
  const DC = root.DC, TAU = Math.PI * 2, RATE = 24000, clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
  const st = () => (DC.plant ? DC.plant.st : null);
  for (const [k, v] of Object.entries({ sound: true, volume: 0.6, showSound: true })) if (DC.settings[k] == null) DC.settings[k] = v;

  // ------------------------------------------------------------ raw sounds
  /* Every loop closes on itself: tones fit a whole number of times, and filters go round once before they are kept. */
  function noise(n, seed) { let s = seed; const o = new Float32Array(n); for (let i = 0; i < n; i++) { s = (s * 1664525 + 1013904223) >>> 0; o[i] = s / 2147483648 - 1; } return o; }
  function band(x, type, f, q = 0.7) {
    const w = TAU * f / RATE, c = Math.cos(w), al = Math.sin(w) / (2 * q), a0 = 1 + al, b = type === 'low' ? [(1 - c) / 2, 1 - c, (1 - c) / 2] : type === 'high' ? [(1 + c) / 2, -1 - c, (1 + c) / 2] : [al, 0, -al];
    const y = new Float32Array(x.length); let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    for (let turn = 0; turn < 2; turn++) for (let i = 0; i < x.length; i++) { const v = (b[0] * x[i] + b[1] * x1 + b[2] * x2 + 2 * c * y1 - (1 - al) * y2) / a0; x2 = x1; x1 = x[i]; y2 = y1; y1 = v; y[i] = v; }
    return y;
  }
  const whole = (f, n) => Math.max(1, Math.round(f * n / RATE)) * TAU / n; // radians a sample, for a tone that fits the loop
  const tones = (n, list) => { const o = new Float32Array(n); list.forEach(([f, a], j) => { const w = whole(f, n); for (let i = 0; i < n; i++) o[i] += a * Math.sin(w * i + j * 1.7); }); return o; };
  const sum = (...parts) => { const o = new Float32Array(parts[0][1].length); for (const [g, x] of parts) for (let i = 0; i < o.length; i++) o[i] += g * x[i]; return o; };
  const level = (x, rms) => { let e = 0, p = 0; for (const v of x) { e += v * v; p = Math.max(p, Math.abs(v)); } const k = Math.min(rms / Math.sqrt(e / x.length || 1), 0.95 / (p || 1)); return x.map((v) => v * k); };
  /* a knock that rings: at seconds, frequencies, how fast it dies. wrap: the tail runs on at the start of the loop */
  function knock(o, at, amp, freqs, die, wrap = true) { const s = Math.round(at * RATE), n = Math.round(die * 6 * RATE); for (let i = 0; i < n; i++) { const k = s + i; if (k >= o.length && !wrap) break; let v = 0; freqs.forEach((f, j) => { v += Math.sin(TAU * f * i / RATE) / (j + 1); }); o[k % o.length] += amp * v * Math.exp(-i / RATE / die); } }
  const beeps = (secs, times, len, f) => { const o = new Float32Array(secs * RATE); for (const t of times) for (let i = 0; i < len * RATE; i++) o[Math.round(t * RATE) + i] = (Math.sin(TAU * f * i / RATE) + 0.25 * Math.sin(TAU * f * 3 * i / RATE)) * Math.min(1, i / 120, (len * RATE - i) / 240); return level(o, 1).map((v) => v * 0.5); };

  const S4 = RATE * 4;
  const LOOPS = {
    // a server fan at full speed. Playing it slower lowers the pitch and the rush of air together, as a real one does
    fan: () => level(sum([1, band(noise(S4, 7), 'band', 1100, 0.6)], [0.3, band(noise(S4, 8), 'low', 420)], [1, tones(S4, [[833, 0.1], [838, 0.05], [1666, 0.05], [2499, 0.02], [166, 0.05]])]), 0.2),
    // a worn bearing: loose metal, uneven, swelling and fading as the cage comes round
    rattle() { const o = new Float32Array(S4), r = noise(400, 3); for (let i = 0, t = 0; t < 4; i++) { const swell = 0.35 + 0.65 * Math.pow(Math.sin(Math.PI * t * 1.5), 2); knock(o, t, swell * (0.5 + 0.5 * Math.abs(r[i])), [1900 + 260 * r[i + 90], 3150, 4700], 0.006); t += 0.052 + 0.02 * r[i + 180]; } return level(sum([1, o], [0.12, band(noise(S4, 5), 'band', 2600, 3)]), 0.2); },
    // the arm of a dying disk, trying again and again
    click() { const o = new Float32Array(S4); for (const t of [0.1, 0.32, 0.54, 1.5, 1.72, 1.94, 2.16, 3.2, 3.42]) { knock(o, t, 1, [1250, 2900], 0.007); knock(o, t + 0.045, 0.55, [950, 2300], 0.009); } return level(o, 1).map((v) => v * 0.8); },
    // a power supply about to go: a thin whine that wavers and crackles
    whine() { const o = tones(S4, [[3400, 0.5], [3407, 0.4], [6800, 0.1]]), r = noise(300, 9), w = whole(0.75, S4); for (let i = 0; i < S4; i++) o[i] *= 0.65 + 0.35 * Math.sin(w * i); for (let i = 0; i < 26; i++) knock(o, 2 * (r[i] + 1), 0.8 * Math.abs(r[i + 60]), [5200, 7300], 0.0015); return level(o, 0.14); },
    air: () => level(sum([1, band(noise(S4, 21), 'low', 260)], [0.35, band(noise(S4, 22), 'band', 620, 0.6)], [1, tones(S4, [[47, 0.05], [94, 0.04]])]), 0.2),
    compressor() { const o = tones(S4, [[50, 0.5], [100, 1], [150, 0.4], [200, 0.45], [300, 0.25], [400, 0.12]]), w = whole(12.5, S4); for (let i = 0; i < S4; i++) o[i] *= 0.8 + 0.2 * Math.sin(w * i); return level(o, 0.2); },
    whistle: () => level(sum([1, band(noise(S4, 31), 'band', 1500, 14)], [0.5, band(noise(S4, 32), 'band', 1900, 18)]), 0.2), // air squeezed through a clogged filter
    // a breaker close to opening: the metal in it hums at twice the mains
    buzz: () => level(sum([1, tones(S4, [[100, 0.6], [200, 0.6], [300, 0.5], [500, 0.4], [700, 0.3], [900, 0.2], [1300, 0.12]])], [0.25, band(noise(S4, 41), 'band', 1800, 1)]), 0.2),
    crank() { const o = new Float32Array(S4); const w = whole(2.5, S4), a = whole(140, S4), b = whole(286, S4); for (let i = 0; i < S4; i++) { const pull = 0.5 + 0.5 * Math.sin(w * i); o[i] = (0.4 + 0.6 * pull) * (Math.sin(a * i + 2.2 * Math.sin(w * i)) + 0.6 * Math.sin(b * i + 4 * Math.sin(w * i))); } return level(sum([1, o], [0.5, band(noise(S4, 51), 'band', 700, 1)]), 0.2); },
    diesel() { const o = new Float32Array(S4), r = noise(8, 6); for (let i = 0; i < 200; i++) knock(o, i / 50, 0.8 + 0.3 * r[i % 8], [72, 118, 240], 0.011); return level(sum([1, o], [0.35, band(noise(S4, 61), 'low', 500)]), 0.2); },
    battery: () => beeps(3, [0.2], 0.16, 2300), low: () => beeps(1, [0.05, 0.3, 0.55], 0.12, 2300), failed: () => beeps(8, [0.2], 0.9, 1750),
  };
  const short = (secs, f) => () => { const o = new Float32Array(Math.round(secs * RATE)); f(o); const n = o.length; for (let i = 0; i < 200; i++) o[n - 1 - i] *= i / 200; return level(o, 1).map((v) => v * 0.8); };
  const puff = (o, at, len, amp, f, seed) => { const x = band(noise(o.length, seed), 'band', f, 0.8), s = at * RATE; for (let i = 0; i < len * RATE && s + i < o.length; i++) o[Math.round(s + i)] += amp * x[Math.round(s + i)] * Math.sin(Math.PI * i / (len * RATE)); };
  const SHOTS = {
    plug: short(0.12, (o) => { knock(o, 0.004, 0.5, [2100, 3800], 0.004, false); knock(o, 0.035, 1, [1500, 2700], 0.006, false); }),
    unplug: short(0.12, (o) => { knock(o, 0.004, 1, [1100, 2400], 0.006, false); puff(o, 0.01, 0.06, 0.6, 1800, 4); }),
    breaker: short(0.35, (o) => { knock(o, 0.004, 1, [320, 1150, 2600], 0.016, false); knock(o, 0.03, 0.6, [180, 900], 0.03, false); }),
    contactor: short(0.7, (o) => { knock(o, 0.004, 1, [88, 175, 640], 0.05, false); knock(o, 0.07, 0.7, [120, 420, 1500], 0.03, false); }),
    thud: short(0.4, (o) => { knock(o, 0.003, 1, [68, 130, 310], 0.045, false); puff(o, 0, 0.09, 0.5, 700, 12); }),
    slide: short(0.45, (o) => { puff(o, 0, 0.36, 1, 1500, 13); knock(o, 0.35, 1.2, [420, 1700], 0.012, false); }),
    belt: short(1.6, (o) => { let ph = 0; for (let i = 0; i < 1.1 * RATE; i++) { const t = i / RATE; ph += TAU * (1900 - 900 * t + 130 * Math.sin(TAU * 23 * t)) / RATE; o[i] = 0.5 * Math.sin(ph) * Math.min(1, t * 12) * (1.1 - t); } knock(o, 1.12, 1, [160, 420], 0.05, false); }),
    ready: short(0.14, (o) => { for (let i = 0; i < 0.1 * RATE; i++) o[i] = Math.sin(TAU * 1050 * i / RATE) * Math.min(1, i / 100, (0.1 * RATE - i) / 300); }),
  };

  // ------------------------------------------------------------ where the ear is
  const POWER = { x: 1.5, y: -0.1 }, YARD = { x: 1.5, y: -5 }; let opened = null;
  /* Your ear is where you look. Zooming in brings it closer, and a selected machine gets all the attention.
     Gives {g, pan, cut}: loudness, left to right, and the highest pitch that gets through what is in between. */
  function hear(src) {
    const v = DC.view, near = { g: 1, pan: 0, cut: 11000 }; if (!v || !v.name) return near;
    const i = v.inset, w = Math.max(60, v.w - i.l - i.r) / v.s, h = Math.max(60, v.h - i.t - i.b) / v.s, cx = v.x + i.l / v.s + w / 2, cy = v.y + i.t / v.s + h / 2;
    const from = (dx, dy, high, span) => { const up = Math.max(0.5, high), d = Math.hypot(dx, dy, up); return { g: clamp(1.7 / (0.7 + d), 0.12, 1.3), pan: clamp(dx / span, -1, 1) * 0.75, cut: clamp(16000 / (0.6 + d * 0.5), 1500, 11000) }; };
    const out = (() => {
      if (src.yard) return v.name === 'power' ? { ...near, pan: 0.2 } : { g: 0.3, pan: 0, cut: 420 };
      if (v.name === 'room') return from(src.x - cx, src.y - cy, h * 0.4, w / 2);
      if (v.name === 'rack') {
        const r = DC.rack(DC.scenes.rack.rack); if (r && src.rack === r.id) return src.mm == null ? near : from(0, (src.mm - cy) / 700, h / 1000 * 0.75, 1);
        const a = r ? from(src.x - r.x - 0.4, src.y - r.y - 0.6, 2, 4) : near; return { g: a.g * 0.6, pan: a.pan, cut: 1300 };
      }
      if (v.name === 'service') { if (src.id !== opened) return { g: 0.12, pan: 0, cut: 700 }; const b = src.part && DC.screenRect(src.part); return { g: 1.3, pan: b ? clamp((b.x + b.w / 2) / v.w * 2 - 1, -1, 1) * 0.8 : 0, cut: 11000 }; }
      if (v.name === 'power' && src.power) return near;
      return { g: 0.25, pan: 0, cut: 800 };
    })();
    if (src.power) { out.g = Math.max(out.g, 0.5); out.cut = Math.max(out.cut, 6000); } // alarms are made to get through
    const pick = DC.selected, m = pick && DC.device(pick); if (m && m.rack && DC.kind(m).max && v.name === 'rack') out.g *= src.id === pick ? 1.5 : 0.35;
    return out;
  }

  // ------------------------------------------------------------ what is making which noise
  const speed = {}; // how fast each machine's fans turn right now, 0 to 1
  const SIZE = { switch: 0.45, gpu: 1.5, storage: 1.1 }, okay = (p) => p.s === 'ok' || p.s === 'warn';
  function wanted(d) { // the speed the fans are told to run at
    if (!DC.inlets(d).length) return 0; const P = st(), u = P && P.units[d.id]; if (P ? !u || !u.p : !DC.running(d)) return 0;
    const fans = u ? u.parts.fan : [], bad = fans.filter((p) => !okay(p)).length / (fans.length || 1); if (bad === 1) return 0; if (u && u.state === 'boot') return 1;
    return clamp(0.42 + 0.5 * clamp(((u ? u.temp : 22) - 22) / 14) + 0.1 * clamp(DC.busy(d) || 0) + bad, 0, 1); // the others work harder for a dead one
  }
  function spin(dt) { const seen = new Set(); for (const d of DC.state.devices) { if (!d.rack) continue; seen.add(d.id); const to = wanted(d), v = speed[d.id] || 0; speed[d.id] = Math.abs(to - v) < 0.002 ? to : v + (to - v) * (1 - Math.exp(-dt / (to > v ? 0.9 : 0.5))); } for (const id in speed) if (!seen.has(id)) delete speed[id]; }

  const ODD = { rattle: 'a rattling fan', click: 'a clicking disk', whine: 'a whining power supply', buzz: 'a buzzing breaker', whistle: 'air whistling through a dirty filter', failed: 'one long beep' };
  const NEAREST = 8;
  /* The whole mix: [{key, type, g, pan, cut, rate, odd, id, rack}]. type is a loop above. odd is set on noises that mean trouble. */
  function mix(ear = hear) {
    const out = [], P = st(), add = (type, src, g, rate, more) => { const e = ear(src); out.push({ key: `${type}/${src.id}/${src.slot || 0}`, type, g: g * e.g, pan: e.pan, cut: e.cut, rate, id: src.id, rack: src.rack, ...more }); };
    const odd = (type, src, g, rate = 1) => add(type, src, g, rate, { odd: ODD[type] });
    for (const d of DC.state.devices) {
      const r = d.rack && DC.rack(d.rack), k = DC.kind(d); if (!r) continue; const src = { id: d.id, rack: d.rack, x: r.x + 0.4, y: r.y + 0.6, mm: (d.slot + k.u / 2) * DC.U }, v = speed[d.id] || 0, u = P && P.units[d.id], n = +d.id.replace(/\D/g, '') || 1;
      if (v > 0.03) { add('fan', src, 0.42 * (SIZE[d.kind] || 1) * Math.pow(v, 2.3), v * (1 + 0.012 * Math.sin(n * 2.4)), { v }); } // no two run at quite the same speed, so together they beat
      if (u && u.p) for (const [kind, type, g] of [['fan', 'rattle', 0.5], ['disk', 'click', 0.5], ['psu', 'whine', 0.2]]) u.parts[kind].forEach((p, slot) => { if (p.s === 'warn') odd(type, { ...src, slot, part: `${kind}/${slot}` }, g * (0.55 + 0.45 * clamp(1 - p.t / 150)), type === 'rattle' ? 0.6 + 0.6 * v : 1); }); // louder as the end comes closer
      if (k.vertical && P && P.racks[r.id] && DC.rules.breakers !== false) { const F = P.racks[r.id].feeds[d.side], b = F.g[0], left = b.on && b.a > 0 ? root.PLANT.tripIn(b.h, b.a, DC.rules.breakerWatts / root.PLANT.VOLTS) : Infinity; if (left < 90) odd('buzz', { ...src, mm: null }, 0.16 + 0.24 * (1 - left / 90)); }
    }
    if (P) {
      for (const c of DC.plant.coolers) {
        const C = P.coolers[c.id]; if (!C || !C.run) continue; const src = { id: c.id, x: c.x + 0.35, y: c.y + 0.7 }, f = clamp(C.flow / 7500);
        if (f > 0) add('air', src, 0.5 * Math.sqrt(f), 0.85 + 0.15 * f); if (!C.comp) add('compressor', src, C.fan ? 0.3 : 0.2, C.fan ? 1.08 : 1); if (f > 0 && C.clog >= 0.5) odd('whistle', src, 0.12 + 0.16 * C.clog);
      }
      const any = DC.state.devices.some((d) => d.rack && DC.inlets(d).some((i) => i.from));
      for (const s of ['A', 'B']) { const f = P.feeds[s], src = { id: 'feed' + s, power: true, slot: s, ...POWER }, note = s === 'A' ? 1 : 0.89; if (f.bad) odd('failed', src, 0.12, note); else if (!P.bus && f.on && any) add(f.batt < 0.25 ? 'low' : 'battery', src, 0.22, note); }
      P.gens.forEach((e, i) => { const src = { id: 'gen' + i, yard: true }; if (e.state === 'crank') add('crank', src, 0.35, 1 + i * 0.06); if (e.state === 'on') add('diesel', src, 0.6, 1 + i * 0.02); });
    }
    // the nearest few fans each get a voice of their own; all the others become one bed
    const fans = out.filter((s) => s.type === 'fan').sort((a, b) => b.g - a.g), rest = fans.slice(NEAREST);
    if (rest.length) { const e = rest.reduce((n, s) => n + s.g * s.g, 0), avg = (q) => rest.reduce((n, s) => n + s[q] * s.g * s.g, 0) / (e || 1); out.push({ key: 'fan/rest/0', type: 'fan', g: Math.sqrt(e), pan: avg('pan'), cut: avg('cut'), rate: avg('rate'), id: 'rest', v: avg('v') }); }
    const far = new Set(rest), loud = out.filter((s) => s.type !== 'fan').sort((a, b) => b.g - a.g).slice(0, 14); return [...out.filter((s) => s.type === 'fan' && !far.has(s)), ...loud];
  }
  /* The same in words, for the details card: what stands out about a machine, a rack or an air handler. */
  function words(id) {
    const all = mix(() => ({ g: 1, pan: 0, cut: 11000 })), list = [...new Set(all.filter((s) => s.odd && (s.id === id || s.rack === id)).map((s) => s.odd))], v = speed[id], d = DC.device(id), u = d && st() && st().units[id];
    if (v > 0.85) list.push(u && u.state === 'boot' ? 'fans at full speed while it starts' : 'fans racing'); if (u && u.p && !(v > 0.03)) list.push('no fans at all');
    const C = st() && st().coolers[id]; if (C && C.run && C.fan) list.push('a hum, but no rush of air'); if (C && C.run && C.comp) list.push('a rush of air, but no hum'); return list;
  }

  // ------------------------------------------------------------ playing it
  const BUF = new Map(); function buffer(ctx, name) { const k = name; let b = BUF.get(k); if (!b) { const x = (LOOPS[name] || SHOTS[name])(); b = ctx.createBuffer(1, x.length, RATE); b.copyToChannel(x, 0); BUF.set(k, b); } return b; }
  /* Works on any audio context, so a test can record it. t is the time on that context's clock. */
  function player(ctx, to = ctx.destination) {
    const master = ctx.createGain(), squash = ctx.createDynamicsCompressor(), voices = new Map(); master.gain.value = 0; squash.threshold.value = -14; squash.ratio.value = 5; master.connect(squash); squash.connect(to);
    const chain = (s) => { const src = ctx.createBufferSource(), low = ctx.createBiquadFilter(), g = ctx.createGain(), pan = ctx.createStereoPanner(); src.buffer = buffer(ctx, s.type); low.type = 'lowpass'; low.Q.value = 0.3; src.connect(low); low.connect(g); g.connect(pan); pan.connect(master); src.playbackRate.value = s.rate || 1; low.frequency.value = s.cut || 11000; pan.pan.value = s.pan || 0; return { src, low, g, pan }; };
    return {
      voices, volume(v, t = ctx.currentTime, slow = 0.08) { master.gain.setTargetAtTime(v * v * 2.2, t, slow); },
      set(list, t = ctx.currentTime) {
        const now = new Set(); for (const s of list) {
          if (s.g < 0.0015) continue; now.add(s.key); let v = voices.get(s.key);
          if (!v) { v = chain(s); v.g.gain.value = 0; v.src.loop = true; v.src.start(t, /battery|low|failed/.test(s.type) ? 0 : Math.random() * 3); voices.set(s.key, v); }
          v.g.gain.setTargetAtTime(s.g, t, 0.07); v.low.frequency.setTargetAtTime(s.cut, t, 0.1); v.pan.pan.setTargetAtTime(s.pan, t, 0.1); v.src.playbackRate.setTargetAtTime(s.rate, t, 0.07);
        }
        for (const [k, v] of voices) if (!now.has(k)) { v.g.gain.setTargetAtTime(0, t, 0.05); v.src.stop(t + 0.4); v.src.onended = () => v.pan.disconnect(); voices.delete(k); }
      },
      shot(type, e, g = 1, t = ctx.currentTime) { const v = chain({ type, cut: e.cut, pan: e.pan, rate: 0.96 + Math.random() * 0.08 }); v.g.gain.value = g * e.g; v.src.start(t); v.src.onended = () => v.pan.disconnect(); },
    };
  }
  DC.sound = { LOOPS, SHOTS, RATE, speed, mix, words, player, spin, hear };
  DC.on('frame', spin);
  if (typeof module !== 'undefined') module.exports = DC.sound;
  if (typeof document === 'undefined') return;

  // ------------------------------------------------------------ in the page
  let ctx = null, out = null, age = 1; const Ctx = root.AudioContext || root.webkitAudioContext, live = () => !!ctx && ctx.state === 'running' && DC.settings.sound;
  const loudness = () => (DC.settings.sound ? clamp(+DC.settings.volume || 0) * (DC.state.speed ? 1 : 0.5) : 0); // softer while the clock stands still
  /* Browsers allow sound only after a tap or a key, and phones stop it again after a call. So every touch checks. */
  function wake() {
    if (!Ctx || !DC.settings.sound || document.hidden) return; if (!ctx) { try { ctx = new Ctx(); out = player(ctx); } catch { ctx = null; return; } }
    if (ctx.state !== 'running') ctx.resume().catch(() => {});
  }
  for (const e of ['pointerup', 'touchend', 'keydown', 'click']) root.addEventListener(e, wake, { capture: true, passive: true });
  document.addEventListener('visibilitychange', () => { if (!ctx) return; if (document.hidden) ctx.suspend(); else wake(); });
  DC.on('settings', (n) => { if (n !== 'sound' || !ctx) return; if (DC.settings.sound) wake(); else { out.volume(0); setTimeout(() => { if (!DC.settings.sound) ctx.suspend(); }, 500); } });
  DC.on('frame', (dt) => { if ((age += dt) < 0.066) return; age = 0; if (!live()) return; out.volume(loudness()); out.set(mix()); });

  // short noises, from what just happened
  const last = {}, place = (id) => { const d = DC.device(id), r = DC.rack(id) || (d && DC.rack(d.rack)), c = DC.plant && DC.plant.coolers.find((q) => q.id === id); return c ? { id, x: c.x + 0.35, y: c.y + 0.7 } : r ? { id, rack: r.id, x: r.x + 0.4, y: r.y + 0.6, mm: d && !DC.kind(d).vertical && d.slot != null ? (d.slot + DC.kind(d).u / 2) * DC.U : null } : null; };
  const shot = (type, src, g) => { const now = root.performance.now(); if (!live() || now - (last[type] || -99) < 50) return; last[type] = now; out.shot(type, src ? hear(src) : { g: 1, pan: 0, cut: 11000 }, g); };
  DC.on('connected', (c) => shot('plug', null, 0.3)); DC.on('unplugged', () => shot('unplug', null, 0.3));
  DC.on('thud', (e) => shot('thud', null, clamp(e.speed / 2600, 0.15, 0.8))); DC.on('change', (why) => { if (why === 'mount') shot('slide', null, 0.3); });
  DC.on('tripped', (d) => shot('breaker', place(d.id), 0.8));
  const ON = { 'breaker-reset': ['breaker', 0.6], 'breaker-opened': ['breaker', 0.6], 'grid-lost': ['contactor', 0.8], 'grid-back': ['contactor', 0.7], 'generator-on': ['contactor', 0.6], 'part-pulled': ['unplug', 0.4], 'part-fitted': ['slide', 0.35], repaired: ['slide', 0.35], 'machine-up': ['ready', 0.12] };
  DC.on('plant', (e) => { if (e.type === 'cooler-failed' && e.kind === 'fan') { shot('belt', place(e.target), 0.4); return; } const s = ON[e.type]; if (s) shot(s[0], /^(grid|gen)/.test(e.type) ? null : place(String(e.target).split('/')[0]), s[1]); });

  // whatever you can hear, you can also see
  let marks = [], markAge = 1; DC.on('frame', (dt) => { if ((markAge += dt) < 0.25) return; markAge = 0; marks = DC.settings.showSound ? mix(() => ({ g: 1, pan: 0, cut: 11000 })).filter((s) => s.odd) : []; });
  function waves(c, x, y, r) { // three arcs, spreading from a small dot
    const t = DC.settings.calm ? 0.5 : (DC.view.time * 1.1) % 1, line = r * 0.17; c.save(); c.lineCap = 'round'; c.strokeStyle = c.fillStyle = DC.pal.warn; c.beginPath(); c.arc(x, y, r * 0.16, 0, TAU); c.fill();
    for (let i = 1; i <= 3; i++) { c.globalAlpha = DC.settings.calm ? 0.9 : 0.35 + 0.65 * Math.pow(Math.max(0, Math.cos((t - i / 3.5) * Math.PI)), 2); c.lineWidth = line; for (const side of [0, Math.PI]) { c.beginPath(); c.arc(x, y, r * (0.14 + i * 0.27), side - 0.7, side + 0.7); c.stroke(); } } c.restore();
  }
  const badge = (c, x, y, r) => { c.save(); c.fillStyle = DC.pal.panel; c.beginPath(); c.roundRect(x - r * 1.25, y - r * 0.95, r * 2.5, r * 1.9, r * 0.95); c.fill(); c.restore(); waves(c, x, y, r); };
  DC.on('ready', () => { // the interface loads after this file, so join it once everything is there
    DC.addLayer('rack', (c, view) => { const seen = new Set(), here = DC.scenes.rack; for (const s of marks) { if (s.rack !== here.rack || seen.has(s.id)) continue; const d = DC.device(s.id), b = d && here.rect(s.id); if (!b || (DC.kind(d).vertical && here.face === 'front')) continue; seen.add(s.id); const r = Math.max(9, 9 / view.s); if (DC.kind(d).vertical) badge(c, b.x + b.w / 2, b.y - r * 1.2, r); else badge(c, b.x + b.w - 16 - r * 5, b.y + b.h / 2, Math.min(r, b.h * 0.48)); } });
    DC.addLayer('room', (c, view) => { const seen = new Set(); for (const s of marks) { const id = s.rack || s.id; if (seen.has(id)) continue; seen.add(id); const mains = /^feed/.test(id) ? 'mains' : id, b = DC.scenes.room.rect(mains); if (b) badge(c, b.x + b.w / 2, s.rack ? b.y + 0.3 : b.y + b.h - 0.32 * Math.min(1, b.h), Math.max(0.11, 9 / view.s)); } });
    DC.addPanelPart((id) => { const w = DC.settings.showSound ? words(id) : []; return w.length ? DC.el('p', { class: 'heard' }, `You hear ${w.length > 1 ? w.slice(0, -1).join(', ') + ' and ' : ''}${w[w.length - 1]}.`) : null; });

    // settings, and M to silence everything
    const flip = () => { DC.set('sound', !DC.settings.sound); DC.say(DC.settings.sound ? 'Sound on.' : 'Sound off.'); };
    root.addEventListener('keydown', (e) => { if (e.key.toLowerCase() === 'm' && !e.ctrlKey && !e.metaKey && !e.altKey && !e.repeat && !e.target.matches('input:not([type=checkbox],[type=range]),textarea,select')) { flip(); wake(); } });
    const lid = DC.openLid; if (lid) DC.openLid = (id, pick) => { opened = id; return lid(id, pick); }; // which server is open
    DC.addSetting({ name: 'sound', label: 'Sound', about: 'Listen to the machines. Zoom in or select one to hear it better' });
    DC.addSetting({ render: () => { const i = DC.el('input', { type: 'range', min: 0, max: 100, value: Math.round(DC.settings.volume * 100), 'aria-label': 'Volume', oninput: () => { DC.settings.volume = i.value / 100; }, onchange: () => DC.set('volume', i.value / 100) }); return DC.el('label', { class: 'switch slide' }, DC.el('span', {}, 'Volume'), i); } });
    DC.addSetting({ name: 'showSound', label: 'Show sounds', about: 'Small waves where something sounds wrong' });
  });
})(typeof window !== 'undefined' ? window : globalThis);

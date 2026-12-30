/* The Lab: small gadgets on the sandbox floor, joined by wires that carry real bytes.

   There are no scripted combinations. A gadget only knows how to take a message and how to send one, and every
   message has the same shape, { type: 'text' | 'picture' | 'tune', bytes }. So anything can feed anything: a
   picture can be scrambled, sent over a jammed radio, repaired by majority vote and played as a tune.
   Radio goes through the shared Ether (radio.js) and files through the shared Traffic (traffic.js).
   No page access, so node can test it. */
const Lab = (() => {
  const enc = new TextEncoder(), dec = new TextDecoder();
  const text = (s) => ({ type: 'text', bytes: enc.encode(String(s)) }), read = (m) => dec.decode(m.bytes);
  const num = (m) => { const x = /-?\d+(?:[.,]\d+)?/.exec(read(m)); return x ? parseFloat(x[0].replace(',', '.')) : NaN; };
  const hex = (b) => Array.from(b, (v) => v.toString(16).padStart(2, '0')).join(''), unhex = (s) => new Uint8Array((String(s).match(/[0-9a-f]{2}/gi) || []).map((v) => parseInt(v, 16)));
  const like = (m, bytes) => ({ type: m.type, bytes });
  const tidy = (v) => String(Math.round(v * 100) / 100);
  const crc = (b) => { let c = -1; for (const v of b) { c ^= v; for (let k = 0; k < 8; k++) c = c & 1 ? (c >>> 1) ^ 0xedb88320 : c >>> 1; } c = ~c; return [c >>> 24 & 255, c >>> 16 & 255, c >>> 8 & 255, c & 255]; };
  const MORSE = Object.fromEntries('A.- B-... C-.-. D-.. E. F..-. G--. H.... I.. J.--- K-.- L.-.. M-- N-. O--- P.--. Q--.- R.-. S... T- U..- V...- W.-- X-..- Y-.-- Z--.. 0----- 1.---- 2..--- 3...-- 4....- 5..... 6-.... 7--... 8---.. 9----. ?..--.. !-.-.--'.split(' ').map((x) => [x[0], x.slice(1)]));
  const UNMORSE = Object.fromEntries(Object.entries(MORSE).map(([a, b]) => [b, a]));

  const PIC = 24;               // drawings are 24 dots wide, one bit each, so three bytes a row
  const SMILE = (() => { const b = new Uint8Array(72), dot = (x, y) => { b[y * 3 + (x >> 3)] |= 128 >> (x & 7); }; for (let a = 0; a < 200; a++) dot(Math.round(11.5 + 9.9 * Math.cos(a / 31.8)), Math.round(11.5 + 9.9 * Math.sin(a / 31.8))); for (let a = 0; a < 60; a++) dot(Math.round(11.5 + 6 * Math.cos(.3 + a / 24)), Math.round(12 + 6 * Math.sin(.3 + a / 24))); for (const x of [8, 15]) for (const y of [8, 9]) { dot(x, y); } return hex(b); })();

  const BANDS = { 433: { n: '433 MHz', mhz: 433.5, w: .025 }, 868: { n: '868 MHz', mhz: 868.3, w: .125 }, 2450: { n: '2.4 GHz', mhz: 2412, w: 2, step: 8 }, 5500: { n: '5 GHz', mhz: 5190, w: 20, step: 85 } }; // the eight channels reach across every Wi-Fi channel
  const tune = (p) => { const b = BANDS[p.band]; return { mhz: b.mhz + (p.ch - 1) * (b.step || b.w), width: b.w }; };
  const RADIO = [{ k: 'band', n: 'Frequency', t: 'choice', d: 433, o: Object.entries(BANDS).map(([v, b]) => [+v, b.n]) }, { k: 'ch', n: 'Channel', t: 'number', d: 1, min: 1, max: 8 }];
  const POWER = { k: 'pw', n: 'Power', t: 'choice', d: 10, o: [[0, '1 mW'], [10, '10 mW'], [20, '100 mW'], [30, '1 W']] };
  const pick = (k, n, d, o) => ({ k, n, t: 'choice', d, o }), number = (k, n, d, min, max, u) => ({ k, n, t: 'number', d, min, max, u }), words = (k, n, d) => ({ k, n, t: 'text', d });

  /* Four disks with rotating parity. A stripe is three data blocks and their XOR, three bytes each. A disk is the bytes
     on it, or null when pulled. A blank one is simply short, and rebuilding makes it longer. Nothing else is remembered,
     so what you read back is always worked out from what is on the disks. */
  const RAID = (() => {
    const N = 4, B = 3, D = B * (N - 1), MAX = 4000, parity = (s) => N - 1 - s % N, stripes = (a) => Math.ceil(a.len / D), others = (d) => [0, 1, 2, 3].filter((x) => x !== d);
    const block = (a, d, s) => (a.disks[d] && a.disks[d].length >= (s + 1) * B ? a.disks[d].subarray(s * B, (s + 1) * B) : null);
    const xor = (list) => (list.every(Boolean) ? list.reduce((o, b) => o.map((v, i) => v ^ b[i]), new Uint8Array(B)) : null);
    const save = (a) => [a.type, a.len, ...a.disks.map((d) => (d ? hex(d) : 'x'))].join('/');
    function load(s) {
      const [type, len, ...d] = String(s).split('/'), a = { type: ['text', 'picture', 'tune'].includes(type) ? type : 'text', len: /^\d{1,4}$/.test(len) ? Math.min(MAX, +len) : 0 }, most = stripes(a) * B;
      a.disks = others(-1).map((i) => { if (d[i] === 'x') return null; const b = unhex(/^[0-9a-f]*$/i.test(d[i] || '') ? d[i] || '' : ''); return b.slice(0, Math.min(most, Math.floor(b.length / B) * B)); }); return a;
    }
    function store(a, m) { // pulled disks stay out, so their share is not written
      const src = m.bytes.subarray(0, MAX); a.type = m.type; a.len = src.length; const n = stripes(a), full = others(-1).map(() => new Uint8Array(n * B));
      for (let s = 0; s < n; s++) { const p = parity(s); others(p).forEach((d, i) => { for (let k = 0; k < B; k++) full[p][s * B + k] ^= full[d][s * B + k] = src[s * D + i * B + k] || 0; }); }
      a.disks = a.disks.map((d, i) => d && full[i]); return a;
    }
    function open(a) { // -> { bytes, worked: blocks worked out from the other disks, lost: blocks nobody can tell }
      const out = new Uint8Array(stripes(a) * D); let worked = 0, lost = 0;
      for (let s = 0; s < stripes(a); s++) others(parity(s)).forEach((d, i) => { const at = s * D + i * B; if (at >= a.len) return; let b = block(a, d, s); if (!b) { b = xor(others(d).map((x) => block(a, x, s))); if (b) worked++; else lost++; } if (b) out.set(b, at); });
      return { bytes: out.slice(0, a.len), worked, lost };
    }
    const wrong = (a) => { let n = 0; for (let s = 0; s < stripes(a); s++) { const x = xor(others(-1).map((d) => block(a, d, s))); if (x && x.some(Boolean)) n++; } return n; }; // stripes that no longer add up
    const short = (a) => a.disks.findIndex((d) => d && d.length < stripes(a) * B);
    function rebuild(a) { const d = short(a); if (d < 0) return false; const s = a.disks[d].length / B, b = xor(others(d).map((x) => block(a, x, s))); if (!b) return false; a.disks[d] = Uint8Array.from([...a.disks[d], ...b]); return true; }
    function flip(a, d, byte, bit) { if (!a.disks[d] || byte >= a.disks[d].length) return false; a.disks[d][byte] ^= 128 >> bit; return true; }
    function say(a) {
      const out = a.disks.filter((d) => !d).length, r = open(a), bad = wrong(a), w = short(a), can = w >= 0 && others(w).every((d) => block(a, d, a.disks[w].length / B));
      if (!a.len) return out ? `Empty, and ${out} of 4 disks pulled` : 'Empty. Send it something to keep';
      if (r.lost) return `${r.lost} of ${Math.ceil(a.len / B)} blocks are gone. One disk can be worked out, two can’t`;
      if (can) return `Rebuilding disk ${w + 1}, ${Math.floor(a.disks[w].length / B / stripes(a) * 100)}%`;
      if (out) return 'One disk missing. Its part is worked out from the other three';
      return bad ? `${bad} stripe${bad > 1 ? 's don’t' : ' doesn’t'} add up. Something changed on a disk` : 'All four disks agree';
    }
    return { N, B, load, save, store, open, block, parity, stripes, rebuild, flip, wrong, short, say };
  })();
  const disks = (L, g, fn) => { const a = RAID.load(g.p.disks), ok = fn(a); if (ok === false) return false; g.p.disks = RAID.save(a); L.say(g, RAID.say(a)); L.emit(g, { type: a.type, bytes: RAID.open(a).bytes }); return true; };

  /* Every gadget. i / o: takes / sends messages. act: what tapping its button does. L is the lab, g the gadget:
     g.p are its settings (saved), g.s is what it is doing right now (not saved). */
  const KINDS = {
    /* --- make --- */
    button: { n: 'Button', g: 'Make', d: 'Sends a word when you press it', o: 1, i: 1, p: [words('text', 'Word', 'go')], act: ['Press', (L, g) => L.emit(g, text(g.p.text))], take: (L, g) => L.emit(g, text(g.p.text)) },
    note: { n: 'Note', g: 'Make', d: 'Sends anything you type', o: 1, i: 1, p: [{ ...words('text', 'Message', 'Hello from the lab'), long: 1 }], act: ['Send', (L, g) => L.emit(g, text(g.p.text))], take: (L, g) => L.emit(g, text(g.p.text)) },
    draw: { n: 'Drawing', g: 'Make', d: 'Sends a small picture you draw', o: 1, i: 1, p: [{ k: 'pic', n: 'Picture', t: 'picture', d: SMILE }], act: ['Send', (L, g) => L.emit(g, { type: 'picture', bytes: unhex(g.p.pic) })], take: (L, g) => L.emit(g, { type: 'picture', bytes: unhex(g.p.pic) }) },
    melody: { n: 'Melody', g: 'Make', d: 'Sends a tune of sixteen notes', o: 1, i: 1, p: [{ k: 'notes', n: 'Notes', t: 'tune', d: '01030506080605030100050803010000' }], act: ['Send', (L, g) => L.emit(g, { type: 'tune', bytes: unhex(g.p.notes) })], take: (L, g) => L.emit(g, { type: 'tune', bytes: unhex(g.p.notes) }) },
    clock: { n: 'Clock', g: 'Make', d: 'Ticks again and again', o: 1, p: [number('every', 'Every', 5, 1, 600, 's')], tick(L, g, dt) { g.s.c = (g.s.c || 0) + dt; if (g.s.c >= g.p.every) { g.s.c %= g.p.every; g.s.n = (g.s.n || 0) + 1; L.emit(g, text('tick')); } } },
    dice: { n: 'Dice', g: 'Make', d: 'Sends a random number', o: 1, i: 1, p: [number('max', 'Highest', 6, 2, 1000)], act: ['Roll', (L, g) => KINDS.dice.take(L, g)], take: (L, g) => L.emit(g, text(1 + Math.floor(L.rnd() * g.p.max))) },
    /* --- sense --- */
    sensor: { n: 'Sensor', g: 'Sense', d: 'Reads a real value from the room', o: 1, i: 1, need: 'sensors', p: [{ k: 'what', n: 'Reads', t: 'sensor', d: '' }, pick('every', 'Sends', 0, [[0, 'On change'], [2, 'Every 2 s'], [30, 'Every 30 s']])], take(L, g) { const v = L.sense(g.p.what); if (v != null) L.emit(g, text(v)); }, tick(L, g, dt) { g.s.c = (g.s.c || 0) + dt; if (g.s.c < (g.p.every || .5)) return; g.s.c = 0; const v = L.sense(g.p.what); if (v == null || (!g.p.every && v === g.s.v)) return; g.s.v = v; L.emit(g, text(v)); } },
    near: { n: 'Doorbell mat', g: 'Sense', d: 'Notices a robot coming close', o: 1, p: [number('r', 'Within', 2, 1, 10, 'm')], tick(L, g) { const is = L.all().some((x) => x.kind === 'robot' && Math.hypot(x.x - g.x, x.y - g.y) <= g.p.r); if (g.s.is != null && is !== g.s.is) L.emit(g, text(is ? 'near' : 'far')); g.s.is = is; } },
    meter: { n: 'Radio meter', g: 'Sense', d: 'Measures how loud a frequency is', o: 1, need: 'ether', p: [...RADIO], tick(L, g, dt) { g.s.c = (g.s.c || 0) + dt; if (g.s.c < 1) return; g.s.c = 0; const mw = L.ether.power(g.x, g.y, tune(g.p)); L.emit(g, text(mw > 0 ? Math.max(-120, Math.round(10 * Math.log10(mw))) : -120)); } },
    /* --- change --- */
    cipher: { n: 'Secret code', g: 'Change', d: 'Scrambles with a key. The same key unscrambles', o: 1, i: 1, p: [words('key', 'Key', 'rack42')], take(L, g, m) { const k = enc.encode(g.p.key || '\0'); L.emit(g, like(m, m.bytes.map((v, i) => v ^ k[i % k.length]))); } },
    shift: { n: 'Letter shift', g: 'Change', d: 'Moves every letter along the alphabet', o: 1, i: 1, p: [number('by', 'Shift by', 3, -25, 25)], take: (L, g, m) => L.emit(g, like(m, m.bytes.map((v) => { const b = v >= 65 && v <= 90 ? 65 : v >= 97 && v <= 122 ? 97 : 0; return b ? (v - b + g.p.by + 26) % 26 + b : v; }))) },
    morse: { n: 'Morse code', g: 'Change', d: 'Turns text into dots and dashes, or back', o: 1, i: 1, p: [pick('back', 'Direction', 0, [[0, 'To Morse'], [1, 'From Morse']])], take(L, g, m) { const s = read(m); L.emit(g, text(g.p.back ? s.trim().split(/\s+/).map((c) => (c === '/' ? ' ' : UNMORSE[c] || '?')).join('') : s.toUpperCase().split('').map((c) => (c === ' ' ? '/' : MORSE[c] || '')).filter(Boolean).join(' '))); } },
    flip: { n: 'Reverse', g: 'Change', d: 'Turns the bytes back to front', o: 1, i: 1, p: [], take: (L, g, m) => L.emit(g, like(m, Uint8Array.from(m.bytes).reverse())) },
    join: { n: 'Add words', g: 'Change', d: 'Puts words before and after', o: 1, i: 1, p: [words('a', 'Before', ''), words('b', 'After', '!')], take: (L, g, m) => L.emit(g, text(g.p.a + read(m) + g.p.b)) },
    maths: { n: 'Maths', g: 'Change', d: 'Does a sum with the number it gets', o: 1, i: 1, p: [pick('op', 'Sum', '+', [['+', '+'], ['-', '−'], ['*', '×'], ['/', '÷']]), number('by', 'With', 1, -9999, 9999)], take(L, g, m) { const v = num(m), b = g.p.by; if (Number.isNaN(v)) return L.say(g, 'No number in that'); const r = g.p.op === '+' ? v + b : g.p.op === '-' ? v - b : g.p.op === '*' ? v * b : v / b; if (Number.isFinite(r)) L.emit(g, text(tidy(r))); else L.say(g, 'Can’t divide by zero'); } },
    count: { n: 'Counter', g: 'Change', d: 'Counts what comes in', o: 1, i: 1, p: [number('to', 'Start again after', 10, 1, 9999)], act: ['Reset', (L, g) => { g.s.n = 0; }], take(L, g) { g.s.n = (g.s.n || 0) % g.p.to + 1; L.emit(g, text(g.s.n)); } },
    cast: { n: 'Read as', g: 'Change', d: 'Treats the same bytes as text, a picture or a tune', o: 1, i: 1, p: [pick('to', 'Read as', 'tune', [['text', 'Text'], ['picture', 'Picture'], ['tune', 'Tune']])], take: (L, g, m) => L.emit(g, { type: g.p.to, bytes: m.bytes }) },
    guard: { n: 'Error repair', g: 'Change', d: 'Sends three copies, then lets them vote', o: 1, i: 1, p: [pick('back', 'Job', 0, [[0, 'Copy three times'], [1, 'Vote and repair']])], take(L, g, m) { const b = m.bytes; if (!g.p.back) { const o = new Uint8Array(b.length * 3); for (let i = 0; i < 3; i++) o.set(b, i * b.length); return L.emit(g, like(m, o)); } const n = Math.floor(b.length / 3), o = new Uint8Array(n); let fixed = 0; for (let i = 0; i < n; i++) { const x = b[i], y = b[i + n], z = b[i + 2 * n]; o[i] = (x & y) | (y & z) | (x & z); if (x !== y || y !== z) fixed++; } L.say(g, fixed ? `Repaired ${fixed} of ${n} bytes` : 'All copies agree'); L.emit(g, like(m, o)); } },
    seal: { n: 'Checksum', g: 'Change', d: 'Notices when even one bit has changed', o: 1, i: 1, p: [pick('back', 'Job', 0, [[0, 'Seal'], [1, 'Check']])], take(L, g, m) { const b = m.bytes; if (!g.p.back) return L.emit(g, like(m, Uint8Array.from([...b, ...crc(b)]))); const n = b.length - 4, ok = n >= 0 && crc(b.subarray(0, n)).every((v, i) => v === b[n + i]); L.say(g, ok ? 'Intact' : 'Damaged, thrown away'); if (ok) L.emit(g, like(m, b.slice(0, n))); } },
    /* --- decide --- */
    only: { n: 'Only if', g: 'Decide', d: 'Lets some messages through', o: 1, i: 1, p: [pick('op', 'Passes if it', 'has', [['has', 'Contains'], ['not', 'Lacks'], ['>', 'Is above'], ['<', 'Is below']]), words('v', 'Compared with', 'go')], take(L, g, m) { const s = read(m), v = num(m), w = parseFloat(g.p.v), ok = g.p.op === 'has' ? s.includes(g.p.v) : g.p.op === 'not' ? !s.includes(g.p.v) : g.p.op === '>' ? v > w : v < w; L.say(g, ok ? 'Passed' : 'Blocked'); if (ok) L.emit(g, m); } },
    wait: { n: 'Delay', g: 'Decide', d: 'Holds a message for a while', o: 1, i: 1, p: [number('s', 'Wait', 3, 1, 600, 's')], take(L, g, m) { (g.s.q = g.s.q || []).push({ m, t: g.p.s }); if (g.s.q.length > 50) g.s.q.shift(); }, tick(L, g, dt) { for (const x of g.s.q || []) x.t -= dt; while (g.s.q && g.s.q.length && g.s.q[0].t <= 0) L.emit(g, g.s.q.shift().m); } },
    limit: { n: 'Limiter', g: 'Decide', d: 'Lets one through, then rests', o: 1, i: 1, p: [number('s', 'Rest for', 5, 1, 600, 's')], take(L, g, m) { if (L.time - (g.s.at ?? -1e9) < g.p.s) return L.say(g, 'Resting'); g.s.at = L.time; L.emit(g, m); } },
    both: { n: 'Both', g: 'Decide', d: 'Passes only when two inputs arrive together', o: 1, i: 1, p: [number('s', 'Within', 3, 1, 60, 's')], take(L, g, m, from) { const seen = g.s.seen = g.s.seen || new Map(); seen.set(from, L.time); if ([...seen].some(([f, t]) => f !== from && L.time - t <= g.p.s)) { seen.clear(); L.emit(g, m); } } },
    turns: { n: 'Take turns', g: 'Decide', d: 'Sends each message down the next wire', o: 1, i: 1, p: [], take(L, g, m) { const w = L.wires.filter((x) => x.a === g.id); if (w.length) L.emit(g, m, w[(g.s.n = ((g.s.n ?? -1) + 1)) % w.length]); } },
    luck: { n: 'Chance', g: 'Decide', d: 'Loses some messages at random', o: 1, i: 1, p: [number('pc', 'Lets through', 50, 0, 100, '%')], take(L, g, m) { if (L.rnd() * 100 < g.p.pc) L.emit(g, m); else L.say(g, 'Lost'); } },
    /* --- keep --- */
    array: { n: 'Disk array', g: 'Keep', d: 'Spreads a message over four disks, so one can fail', o: 1, i: 1, p: [{ k: 'disks', n: 'On the disks', t: 'disks', d: 'text/0////' }], act: ['Read', (L, g) => disks(L, g, () => {})], take: (L, g, m) => disks(L, g, (a) => { RAID.store(a, m); }),
      tick(L, g, dt) { if (g.s.seen === g.p.disks) return; g.s.c = (g.s.c || 0) + dt; if (g.s.c < .4) return; g.s.c = 0; const a = RAID.load(g.p.disks); let moved = false; for (let i = Math.max(1, Math.ceil(RAID.stripes(a) / 20)); i > 0 && RAID.rebuild(a); i--) moved = true; if (moved) g.p.disks = RAID.save(a); else g.s.seen = g.p.disks; L.say(g, RAID.say(a)); } },
    /* --- radio --- */
    tx: { n: 'Radio sender', g: 'Radio', d: 'Puts messages on the air', i: 1, need: 'ether', p: [...RADIO, POWER, pick('mod', 'Speed', 'qpsk', [['bpsk', 'Careful'], ['qpsk', 'Normal'], ['qam16', 'Fast']])], radio: (g) => ({ ...tune(g.p), pw: g.p.pw, on: !!g.s.air }), take(L, g, m) { g.s.q = g.s.q || []; if (g.s.q.length < 8) g.s.q.push(m); else L.say(g, 'Too much to send'); }, tick: airtime },
    rx: { n: 'Radio receiver', g: 'Radio', d: 'Picks up a frequency, noise and all', o: 1, need: 'ether', p: [...RADIO] },
    jam: { n: 'Jammer', g: 'Radio', d: 'Drowns out a frequency. A message switches it', i: 1, need: 'ether', p: [...RADIO, POWER, pick('on', 'Now', 1, [[1, 'On'], [0, 'Off']])], radio: (g) => ({ ...tune(g.p), width: tune(g.p).width * 3, pw: g.p.pw, on: !!g.p.on }), act: ['Switch', (L, g) => L.flick(g)], take: (L, g) => L.flick(g) },
    oven: { n: 'Microwave oven', g: 'Radio', d: 'Leaks on 2.4 GHz, right on top of Wi-Fi', i: 1, need: 'ether', p: [pick('on', 'Now', 1, [[1, 'Cooking'], [0, 'Off']])], radio: (g) => ({ mhz: 2450, width: 80, pw: 20, on: !!g.p.on }), act: ['Switch', (L, g) => L.flick(g)], take: (L, g) => L.flick(g) },
    wall: { n: 'Wall', g: 'Radio', d: 'Blocks radio. Concrete blocks the most', p: [pick('mat', 'Made of', 'brick', [['glass', 'Glass'], ['dry', 'Plaster'], ['brick', 'Brick'], ['conc', 'Concrete']]), number('len', 'Length', 4, 1, 20, 'm'), pick('dir', 'Direction', 'v', [['v', 'Upright'], ['h', 'Across']])] },
    /* --- network --- */
    send: { n: 'Send to machine', g: 'Network', d: 'Sends a real file along your cables', i: 1, o: 1, need: 'traffic', p: [{ k: 'from', n: 'From', t: 'machine', d: '' }, { k: 'to', n: 'To', t: 'machine', d: '' }, words('name', 'File name', 'message')], take(L, g, m) { if (!g.p.from || !g.p.to) return L.say(g, 'Choose two machines first'); if ((g.s.jobs = g.s.jobs || []).length > 20) return L.say(g, 'Too much to send'); g.s.jobs.push(L.traffic.send({ from: g.p.from, to: g.p.to, name: g.p.name || 'message', type: m.type, bytes: m.bytes })); }, tick: jobs },
    ask: { n: 'Fetch a file', g: 'Network', d: 'Asks another machine for a file by name', i: 1, o: 1, need: 'traffic', p: [{ k: 'from', n: 'Asks', t: 'machine', d: '' }, { k: 'to', n: 'Has the file', t: 'machine', d: '' }, words('name', 'File name', 'message')], act: ['Fetch', (L, g) => KINDS.ask.take(L, g)], take(L, g) { if (!g.p.from || !g.p.to) return L.say(g, 'Choose two machines first'); if ((g.s.jobs = g.s.jobs || []).length < 20) g.s.jobs.push(L.traffic.ask(g.p.from, g.p.to, g.p.name)); }, tick: jobs },
    save: { n: 'Save on machine', g: 'Network', d: 'Stores a message as a file', i: 1, need: 'traffic', p: [{ k: 'at', n: 'Machine', t: 'machine', d: '' }, words('name', 'File name', 'message')], take(L, g, m) { if (!g.p.at) return L.say(g, 'Choose a machine first'); L.traffic.put(g.p.at, { name: g.p.name || 'message', type: m.type, bytes: m.bytes }); L.say(g, `Saved ${m.bytes.length} bytes`); } },
    inbox: { n: 'File arrived', g: 'Network', d: 'Passes on every file a machine receives', o: 1, need: 'traffic', p: [{ k: 'at', n: 'Machine', t: 'machine', d: '' }], tick(L, g) { const l = g.p.at ? L.traffic.has(g.p.at) : [], first = g.s.at !== g.p.at; if (first) { g.s.at = g.p.at; g.s.old = new WeakSet(); } for (const f of l) if (!g.s.old.has(f)) { g.s.old.add(f); if (!first) L.emit(g, { type: KIND_OK.has(f.type) ? f.type : 'text', bytes: f.bytes }); } } },
    tap: { n: 'Packet tap', g: 'Network', d: 'Copies packets as they pass a machine or switch', o: 1, need: 'traffic', p: [{ k: 'at', n: 'Listens at', t: 'point', d: '' }], tick(L, g) { const now = new Set(); for (const p of L.traffic.packets) { if (!p.path[p.leg] || p.path[p.leg].node !== g.p.at) continue; const k = `${p.job.id}/${p.seq}/${p.leg}`; now.add(k); if (!(g.s.now && g.s.now.has(k))) L.emit(g, { type: KIND_OK.has(p.job.type) ? p.job.type : 'text', bytes: p.job.data.slice(p.seq * p.job.size, (p.seq + 1) * p.job.size) }); } g.s.now = now; } },
    /* --- show and do --- */
    screen: { n: 'Screen', g: 'Show and do', d: 'Shows whatever arrives', i: 1, o: 1, p: [], take(L, g, m) { g.s.show = m; L.emit(g, m); } },
    lamp: { n: 'Lamp', g: 'Show and do', d: 'Lights up for each message', i: 1, p: [pick('mode', 'A message', 'flash', [['flash', 'Flashes it'], ['flip', 'Switches it']])], take(L, g) { if (g.p.mode === 'flip') g.s.lit = !g.s.lit; else { g.s.lit = true; g.s.off = 1; } }, tick(L, g, dt) { if (g.s.off > 0 && (g.s.off -= dt) <= 0 && g.p.mode === 'flash') g.s.lit = false; } },
    speaker: { n: 'Speaker', g: 'Show and do', d: 'Plays the bytes as notes', i: 1, p: [], take(L, g, m) { g.s.play = 1; L.on('sound', g, m); }, tick(L, g, dt) { if (g.s.play > 0) g.s.play -= dt; } },
    act: { n: 'Do something', g: 'Show and do', d: 'Works the room: power, faults, cooling', i: 1, need: 'actions', p: [{ k: 'what', n: 'Does', t: 'action', d: '' }], act: ['Do it', (L, g) => KINDS.act.take(L, g, text('go'))], take(L, g, m) { const a = L.host.actions().find((x) => x.id === g.p.what); if (!a) return L.say(g, 'Choose what to do first'); const r = a.run(read(m)); L.say(g, typeof r === 'string' ? r : 'Done'); } },
    robot: { n: 'Robot', g: 'Show and do', d: 'Drives around. Drop a gadget on it to carry it', i: 1, o: 1, p: [pick('go', 'Now', 1, [[1, 'Driving'], [0, 'Parked']]), number('v', 'Speed', 1, 1, 5, 'm/s')], act: ['Turn', (L, g) => { g.a = (g.a || 0) + Math.PI / 4; }], take(L, g, m) { const s = read(m).toLowerCase(); if (s.includes('left')) g.a = (g.a || 0) - Math.PI / 4; else if (s.includes('right')) g.a = (g.a || 0) + Math.PI / 4; else if (s.includes('stop')) g.p.go = 0; else if (s.includes('back')) g.a = (g.a || 0) + Math.PI; else if (/go|drive/.test(s)) g.p.go = 1; else L.say(g, 'Knows: go, stop, left, right, back'); }, tick: drive },
  };
  const KIND_OK = new Set(['text', 'picture', 'tune']);

  /* A message on the air. Receivers judge it halfway through, so two senders talking at once collide. */
  function airtime(L, g, dt) {
    let a = g.s.air;
    if (!a) { if (!g.s.q || !g.s.q.length) return; const m = g.s.q.shift(), bits = { bpsk: 1, qpsk: 2, qam16: 4 }[g.p.mod], real = m.bytes.length * 8 / (tune(g.p).width * 1e6 * bits); a = g.s.air = { m, t: 0, real, long: Math.min(3, Math.max(.8, real)) }; L.sync(g); return; }
    a.t += dt;
    if (!a.heard && a.t >= a.long / 2) {
      a.heard = true; const mine = tune(g.p); let n = 0;
      for (const r of L.all()) {
        if (r.kind !== 'rx') continue; const t = tune(r.p); if (Math.abs(t.mhz - mine.mhz) >= mine.width / 2 || r.p.band !== g.p.band) continue;
        const h = L.ether.send('lab-' + g.id, r.x, r.y, a.m.bytes, { mod: g.p.mod }); if (!h) continue;
        r.s.heard = { from: g.id, rssi: h.rssi, snr: h.snr, jammed: h.jammed, ber: h.ber, flips: h.flips, dots: h.dots, at: L.time };
        if (h.snr < -6) { L.say(r, h.jammed ? 'Only noise: something else is on this frequency' : 'Too faint to make out'); continue; } // below this it is just hiss
        n++; L.say(r, h.ok ? 'Received perfectly' : `${h.flips} bits arrived wrong`); L.emit(r, like(a.m, h.bytes));
      }
      L.say(g, n ? `Heard by ${n}` : 'Nobody heard it');
    }
    if (a.t >= a.long) { g.s.air = null; L.sync(g); }
  }
  function jobs(L, g) {
    for (const j of [...g.s.jobs || []]) {
      if (j.state === 'sending') { L.say(g, `Sending, ${Math.round(L.traffic.progress(j) * 100)}%`); continue; } if (j.state === 'stalled') { L.say(g, `Stuck. ${j.why ? j.why.text : ''}`); continue; }
      g.s.jobs.splice(g.s.jobs.indexOf(j), 1); const ok = j.state === 'done'; L.say(g, ok ? 'Delivered' : `Failed. ${j.why ? j.why.text : ''}`); L.emit(g, text(ok ? 'delivered' : 'failed: ' + (j.why ? j.why.text : 'unknown')));
    }
  }
  function drive(L, g, dt) {
    if (!g.p.go) return; const a = g.a || 0, d = g.p.v * dt, nx = g.x + Math.cos(a) * d, ny = g.y + Math.sin(a) * d, R = .35;
    if (L.blocked(g.x, g.y, nx + Math.cos(a) * R, ny + Math.sin(a) * R)) { g.a = a + Math.PI * (.6 + L.rnd() * .8); if (L.time - (g.s.hit ?? -9) > .5) { g.s.hit = L.time; L.emit(g, text('bump')); } return; }
    for (const r of L.all()) if (r.on === g.id) { r.x += nx - g.x; r.y += ny - g.y; L.sync(r); } g.x = nx; g.y = ny;
  }

  const TRAVEL = .5;            // seconds a message takes along a wire, long enough to watch
  const BUSY = 250;             // messages moving at once before new ones are dropped, so a loop can't freeze the page
  /* host: { room() -> { w, h }, walls() -> Ether walls, sharedWalls: the game puts built() on the Ether and walls() has them already, points() -> machines plus switches, machines() -> [{ id, name, x, y }], sensors() -> [{ id, name, unit, read() }],
     actions() -> [{ id, name, run(text) }] }. ether and traffic are the game's shared ones; either may be missing, or come later with plug(). */
  function create({ host = {}, ether = null, traffic = null, rnd = Math.random, on = () => {} } = {}) {
    const things = new Map(); let uid = 1, wires = [], flying = [];
    const L = {
      host, ether, traffic, rnd, on, time: 0, overload: false,
      get wires() { return wires; }, get flying() { return flying; }, all: () => [...things.values()], get: (id) => things.get(id),
      has: (need) => !need || (need === 'ether' ? !!L.ether : need === 'traffic' ? !!L.traffic : typeof host[need] === 'function'),
      kinds: () => Object.entries(KINDS).filter(([, k]) => L.has(k.need)).map(([id, k]) => ({ id, name: k.n, group: k.g, note: k.d })),
      room: () => (host.room ? host.room() : { w: 20, h: 12 }), built: () => L.all().filter((g) => g.kind === 'wall').map(L.wallOf), walls: () => [...(host.walls ? host.walls() : []), ...(host.sharedWalls ? [] : L.built())],
      rewall() { if (L.ether && !host.sharedWalls) L.ether.walls = L.walls(); },
      wallOf: (g) => { const n = g.p.len / 2; return g.p.dir === 'h' ? [g.x - n, g.y, g.x + n, g.y, g.p.mat] : [g.x, g.y - n, g.x, g.y + n, g.p.mat]; },
      sense(id) { const s = host.sensors && host.sensors().find((x) => x.id === id); if (!s) return null; const v = s.read(); return v == null ? null : typeof v === 'number' ? tidy(Math.round(v * 10) / 10) : String(v); },
      say(g, t) { g.s.say = t; g.s.sayAt = L.time; },
      flick(g) { g.p.on = g.p.on ? 0 : 1; L.sync(g); },
      /* keeps the shared Ether in step with a gadget */
      sync(g) { if (!L.ether) return; const k = KINDS[g.kind]; if (k.radio) L.ether.add({ id: 'lab-' + g.id, x: g.x, y: g.y, ...k.radio(g) }); if (g.kind === 'wall') L.rewall(); },
      /* The game's Ether or Traffic may arrive late or be replaced. */
      plug({ ether, traffic }) { if (traffic !== undefined) L.traffic = traffic; if (!ether || ether === L.ether) return; if (L.ether) for (const g of L.all()) L.ether.remove('lab-' + g.id); L.ether = ether; L.rewall(); L.all().forEach(L.sync); },
      options: (t) => { const l = { machine: host.machines, point: host.points || host.machines, sensor: host.sensors, action: host.actions }[t]; return l ? l() : []; },
      blocked(ax, ay, bx, by) { const r = L.room(); if (bx < 0 || by < 0 || bx > r.w || by > r.h) return true; const side = (px, py, qx, qy, x, y) => Math.sign((qx - px) * (y - py) - (qy - py) * (x - px)); return L.walls().some(([x1, y1, x2, y2]) => side(ax, ay, bx, by, x1, y1) !== side(ax, ay, bx, by, x2, y2) && side(x1, y1, x2, y2, ax, ay) !== side(x1, y1, x2, y2, bx, by)); },
      add(kind, x, y, props = {}, id) {
        const k = KINDS[kind]; if (!k) return null; const g = { id: id || 'g' + uid++, kind, x, y, a: 0, on: null, p: {}, s: {} };
        for (const q of k.p) { let d = q.d; if (d === '' && q.t !== 'text') { const o = L.options(q.t); d = o.length ? o[q.k === 'to' && o.length > 1 ? 1 : 0].id : ''; } g.p[q.k] = clean(q, props[q.k] ?? d, d); }
        things.set(g.id, g); L.sync(g); return g;
      },
      set(g, key, v) { const q = KINDS[g.kind].p.find((x) => x.k === key); if (!q) return; g.p[key] = clean(q, v, g.p[key]); L.sync(g); },
      move(g, x, y) { const r = L.room(), nx = Math.max(0, Math.min(r.w, x)), ny = Math.max(0, Math.min(r.h, y)); for (const o of L.all()) if (o.on === g.id) { o.x += nx - g.x; o.y += ny - g.y; L.sync(o); } g.x = nx; g.y = ny; L.sync(g); },
      /* called when the player lets go: onto a robot means riding on it */
      settle(g) { const r = g.kind !== 'robot' && g.kind !== 'wall' && L.all().find((x) => x.kind === 'robot' && Math.hypot(x.x - g.x, x.y - g.y) < 1); g.on = r ? r.id : null; return r || null; },
      remove(id) { const g = things.get(id); if (!g) return; if (L.ether) L.ether.remove('lab-' + id); things.delete(id); wires = wires.filter((w) => w.a !== id && w.b !== id); flying = flying.filter((f) => wires.includes(f.wire)); for (const o of things.values()) if (o.on === id) o.on = null; if (g.kind === 'wall') L.rewall(); },
      wire(a, b) { const p = things.get(a), q = things.get(b); if (!p || !q || a === b || !KINDS[p.kind].o || !KINDS[q.kind].i || wires.some((w) => w.a === a && w.b === b)) return null; const w = { id: `${a}>${b}`, a, b, last: null }; wires.push(w); return w; },
      cut(id) { wires = wires.filter((w) => w.id !== id); flying = flying.filter((f) => f.wire.id !== id); },
      emit(g, m, only) { g.s.last = m; g.s.blink = L.time; for (const w of only ? [only] : wires.filter((x) => x.a === g.id)) { if (flying.length >= BUSY) { L.overload = true; return; } flying.push({ wire: w, m, k: 0 }); } },
      pull(g, d) { return disks(L, g, (a) => { a.disks[d] = a.disks[d] ? null : new Uint8Array(0); }); }, // or fit a blank one
      flipBit(g, d, byte, bit) { return disks(L, g, (a) => RAID.flip(a, d, byte, bit)); },
      act(g) { const a = KINDS[g.kind].act; if (a && L.has(KINDS[g.kind].need)) a[1](L, g); },
      tick(dt) {
        while (dt > 1e-9) {
          const d = Math.min(.1, dt); dt -= d; L.time += d; if (flying.length < BUSY / 2) L.overload = false;
          const here = []; for (const f of flying) { f.k += d / TRAVEL; if (f.k >= 1) here.push(f); } if (here.length) flying = flying.filter((f) => f.k < 1);
          for (const f of here) { const g = things.get(f.wire.b); if (!g) continue; f.wire.last = f.m; g.s.got = f.m; g.s.blink = L.time; if (L.has(KINDS[g.kind].need)) KINDS[g.kind].take(L, g, f.m, f.wire.a); }
          for (const g of [...things.values()]) { const k = KINDS[g.kind]; if (k.tick && L.has(k.need)) k.tick(L, g, d); }
        }
      },
      snapshot: () => ({ things: L.all().map((g) => ({ id: g.id, kind: g.kind, x: Math.round(g.x * 100) / 100, y: Math.round(g.y * 100) / 100, a: Math.round((g.a || 0) * 100) / 100, on: g.on, p: { ...g.p } })), wires: wires.map((w) => [w.a, w.b]) }),
      /* Accepts anything, since layouts can come from a pasted code: unknown gadgets and bad values are dropped. */
      restore(o) {
        L.clear(); const r = L.room(), n = (v, hi) => Math.max(0, Math.min(hi, Number.isFinite(+v) ? +v : 0));
        for (const t of (o && Array.isArray(o.things) ? o.things : []).slice(0, 400)) { if (!t || !Object.hasOwn(KINDS, t.kind) || !/^g\d{1,9}$/.test(t.id) || things.has(t.id)) continue; const g = L.add(t.kind, n(t.x, r.w), n(t.y, r.h), t.p && typeof t.p === 'object' ? t.p : {}, t.id); g.a = Number.isFinite(+t.a) ? +t.a : 0; g.on = typeof t.on === 'string' ? t.on : null; uid = Math.max(uid, +t.id.slice(1) + 1); }
        for (const g of things.values()) if (g.on && !(things.get(g.on) && things.get(g.on).kind === 'robot')) g.on = null;
        for (const w of (o && Array.isArray(o.wires) ? o.wires : []).slice(0, 2000)) if (Array.isArray(w)) L.wire(w[0], w[1]);
      },
      clear() { for (const id of [...things.keys()]) L.remove(id); wires = []; flying = []; L.rewall(); },
    };
    return L;
  }
  function clean(q, v, d) {
    if (q.t === 'number') { v = Math.round(+v); return Number.isFinite(v) ? Math.max(q.min, Math.min(q.max, v)) : d; }
    if (q.t === 'choice') { const o = q.o.find((x) => String(x[0]) === String(v)); return o ? o[0] : q.d; }
    if (q.t === 'picture' || q.t === 'tune') { const n = q.t === 'picture' ? 144 : 32; return String(v).replace(/[^0-9a-f]/gi, '').slice(0, n).padEnd(n, '0'); }
    if (q.t === 'disks') return RAID.save(RAID.load(v));
    return String(v ?? '').slice(0, q.long ? 4000 : 80);
  }

  /* Ready-made setups. [kind, x, y, settings], then wires by position in the list. Positions are parts of the room. */
  const EXAMPLES = [
    { id: 'picture', name: 'Send a drawing by radio', note: 'Drag the receiver towards the microwave and watch the picture fall apart', things: [['draw', .08, .35], ['tx', .22, .35, { band: 2450 }], ['rx', .42, .35, { band: 2450 }], ['screen', .42, .75], ['oven', .9, .35]], wires: [[0, 1], [2, 3]] },
    { id: 'jam', name: 'Beat a jammer', note: 'One screen shows the damage, the other the repair', things: [['note', .08, .2], ['guard', .25, .2], ['tx', .42, .2], ['rx', .42, .5], ['guard', .6, .5, { back: 1 }], ['screen', .78, .5], ['screen', .42, .82], ['jam', .93, .2, { pw: 20 }]], wires: [[0, 1], [1, 2], [3, 4], [4, 5], [3, 6]] },
    { id: 'secret', name: 'Pass a secret', note: 'Change one key and the message turns to nonsense', things: [['note', .1, .4, { text: 'Meet me at rack 7' }], ['cipher', .3, .4], ['screen', .5, .2], ['cipher', .7, .4], ['screen', .9, .4]], wires: [[0, 1], [1, 2], [1, 3], [3, 4]] },
    { id: 'disks', name: 'Keep a picture on four disks', note: 'Pull one and it still opens. Pull two and parts go missing', things: [['draw', .15, .4], ['array', .45, .4], ['screen', .78, .4]], wires: [[0, 1], [1, 2]] },
    { id: 'robot', name: 'Drive a robot by radio', note: 'It carries its own receiver', things: [['button', .1, .2, { text: 'left' }], ['button', .1, .5, { text: 'right' }], ['button', .1, .8, { text: 'stop go' }], ['tx', .3, .5, { pw: 20 }], ['robot', .65, .5], ['rx', .65, .5]], wires: [[0, 3], [1, 3], [2, 3], [5, 4]], ride: [[5, 4]] },
    { id: 'remix', name: 'Hear what a picture sounds like', note: 'The same bytes, played as notes', things: [['draw', .15, .4], ['cast', .4, .4], ['speaker', .65, .3], ['screen', .65, .65]], wires: [[0, 1], [1, 2], [0, 3]] },
    { id: 'heat', name: 'Sound an alarm when it gets hot', note: 'A sensor, a rule and a lamp', need: 'sensors', things: [['sensor', .12, .4], ['only', .34, .4, { op: '>', v: '30' }], ['limit', .54, .4], ['lamp', .76, .25], ['speaker', .76, .6]], wires: [[0, 1], [1, 2], [2, 3], [2, 4]] },
    { id: 'spy', name: 'Listen in on the network', note: 'Then add a secret code so the tap learns nothing', need: 'traffic', things: [['note', .1, .35], ['send', .32, .35], ['tap', .32, .72], ['screen', .55, .72], ['inbox', .65, .35], ['screen', .87, .35]], wires: [[0, 1], [2, 3], [4, 5]], after: (L, g) => { g[2].p.at = g[1].p.from; g[4].p.at = g[1].p.to; } },
  ];
  function example(L, id) {
    const e = EXAMPLES.find((x) => x.id === id), r = L.room(); if (!e) return []; const g = e.things.map(([k, x, y, p]) => L.add(k, x * r.w, y * r.h, p));
    e.wires.forEach(([a, b]) => L.wire(g[a].id, g[b].id)); (e.ride || []).forEach(([a, b]) => { g[a].on = g[b].id; }); if (e.after) e.after(L, g); return g;
  }
  return { create, KINDS, EXAMPLES, example, RAID, tune, read, text, hex, unhex, PIC };
})();
if (typeof module !== 'undefined') module.exports = Lab;

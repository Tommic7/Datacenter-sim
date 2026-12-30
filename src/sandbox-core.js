/* The parts of sandbox mode that need no page: events on purpose, what they did, and saved layouts.
   Node can test all of it. sandbox.js connects it to the game. */
const SandboxCore = (() => {
  /* ---------- events ---------- */
  /* Repeatable random numbers, so a test can replay the same bad luck (mulberry32). */
  const seeded = (a) => () => { a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
  const SETTLE = 3;       // seconds everything must stay healthy before an incident counts as over
  const CROWD = 3;        // surprise events never pile up beyond this many at once

  /* Starts, times and stops events, and measures what they did. All times are game seconds.
     io: { faults(), targets(kind), status() -> { up, total }, start(fault, targetId, severity), stop(fault, targetId) } */
  function createEvents(io, rng = Math.random) {
    let t = 0, uid = 0, queue = [], active = [], incident = null, report = null, compare = null, version = 0;
    const surprise = { on: false, every: 120, next: 0 };
    const fault = (id) => io.faults().find((f) => f.id === id);
    const gap = () => Math.max(5, -Math.log(1 - rng()) * surprise.every);
    const health = () => { const s = io.status() || {}; return { up: s.up || 0, total: s.total || 0 }; };

    function resolve(f, wanted) { // -> a target, null when the event needs none, undefined when nothing fits
      if (!f.target) return null;
      const all = io.targets(f.target) || [], same = wanted != null && all.find((x) => x.id === wanted);
      if (same) return same;
      const free = all.filter((x) => !active.some((a) => a.id === f.id && a.target && a.target.id === x.id));
      return free.length ? free[Math.min(free.length - 1, Math.floor(rng() * free.length))] : undefined;
    }
    function begin(q) {
      const f = fault(q.id); if (!f) return false;
      const target = resolve(f, q.target); if (target === undefined) return false;
      if (active.some((a) => a.id === f.id && (a.target ? a.target.id : null) === (target ? target.id : null))) return false;
      const h = health(); if (io.start(f, target ? target.id : null, q.severity) === false) return false; // the game refused: already broken
      if (!incident) { incident = { at: t, base: h.up, worst: h.up, down: 0, lost: 0, okFor: 0, steps: [], before: compare }; compare = null; report = null; }
      const step = { id: f.id, target: target ? target.id : null, severity: q.severity, at: t - incident.at };
      incident.steps.push(step); incident.okFor = 0;
      if (f.stop) active.push({ key: q.key, id: f.id, name: f.name, target, severity: q.severity, at: t, ends: q.lasts ? t + q.lasts : null, step });
      version++; return true;
    }
    function end(a, repaired) {
      active = active.filter((x) => x !== a); version++;
      const f = fault(a.id); if (!repaired) { a.step.lasts = Math.max(.1, t - a.at); if (f) io.stop(f, a.target ? a.target.id : null); }
    }
    function measure(dt) {
      if (!incident) return;
      const h = health(), want = Math.min(incident.base, h.total), short = Math.max(0, want - h.up);
      incident.worst = Math.min(incident.worst, h.up);
      if (short) { incident.down += dt; incident.lost += short * dt; }
      incident.okFor = short || active.length || queue.some((q) => q.part) ? 0 : incident.okFor + dt;
      if (incident.okFor < SETTLE) return;
      report = { base: incident.base, worst: incident.worst, hit: incident.base - incident.worst, down: incident.down, lost: incident.lost, lasted: Math.max(0, t - incident.at - incident.okFor), steps: incident.steps, before: incident.before };
      incident = null; version++;
    }
    const E = {
      surprise,
      /* { id, target?, severity?, delay?, lasts? } -> a key, or null when it could not start */
      fire(o) {
        const q = { key: ++uid, id: o.id, target: o.target, severity: o.severity || 2, lasts: o.lasts || 0, part: !!o.part, at: t + (o.delay || 0) };
        if (!(o.delay > 0)) return begin(q) ? q.key : null;
        if (!fault(o.id)) return null; queue.push(q); queue.sort((a, b) => a.at - b.at); version++; return q.key;
      },
      stop(key) {
        const a = active.find((x) => x.key === key); if (a) return end(a);
        const n = queue.length; queue = queue.filter((q) => q.key !== key); if (queue.length !== n) version++;
      },
      stopAll() { queue = []; [...active].forEach((a) => end(a)); version++; },
      /* Drops everything without a report: used when another layout is opened. */
      clear() { E.stopAll(); incident = null; report = null; compare = null; },
      dismiss() { report = null; version++; },
      setSurprise(on, every) { if (every) surprise.every = every; surprise.on = on; surprise.next = t + gap(); version++; },
      /* Runs the last incident again, same targets and timing, against whatever is built now. */
      replay() {
        if (!report) return false; const r = report; E.stopAll(); incident = null;
        report = null; compare = { hit: r.hit, down: r.down, lost: r.lost, base: r.base };
        r.steps.forEach((s) => E.fire({ id: s.id, target: s.target, severity: s.severity, lasts: s.lasts, delay: s.at, part: true }));
        version++; return true;
      },
      tick(dt) {
        if (!(dt > 0)) return; t += dt;
        while (queue.length && queue[0].at <= t) { begin(queue.shift()); version++; }
        for (const a of [...active]) {
          const f = fault(a.id), gone = a.target && !(io.targets(f ? f.target : null) || []).some((x) => x.id === a.target.id);
          if (gone || (f && f.over && f.over(a.target ? a.target.id : null))) end(a, true); // fixed or removed by the player
          else if (a.ends != null && a.ends <= t) end(a);
        }
        if (surprise.on && t >= surprise.next) {
          surprise.next = t + gap(); const all = io.faults();
          if (all.length && active.length < CROWD) { const f = all[Math.min(all.length - 1, Math.floor(rng() * all.length))]; begin({ key: ++uid, id: f.id, severity: 1 + Math.floor(rng() * 3), lasts: f.stop ? 30 + rng() * 90 : 0 }); }
        }
        measure(dt);
      },
      get time() { return t; }, get active() { return active; }, get queue() { return queue; }, get report() { return report; }, get incident() { return incident; }, get version() { return version; },
    };
    return E;
  }

  /* ---------- saved layouts ---------- */
  const TAG = 'DC1.', MAX = 2e6;
  const b64 = (u8) => { let s = ''; for (let i = 0; i < u8.length; i += 8192) s += String.fromCharCode(...u8.subarray(i, i + 8192)); return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); };
  const unb64 = (s) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
  async function squeeze(data, stream, cap = Infinity) {
    const r = new Blob([data]).stream().pipeThrough(stream).getReader(), parts = []; let n = 0;
    for (;;) { const { done, value } = await r.read(); if (done) break; n += value.length; if (n > cap) { r.cancel(); throw new Error('too big'); } parts.push(value); }
    const out = new Uint8Array(n); let i = 0; for (const p of parts) { out.set(p, i); i += p.length; } return out;
  }
  /* A layout as a short piece of text that can be pasted to a friend. */
  async function encode(name, layout) { return TAG + b64(await squeeze(JSON.stringify({ name, layout }), new CompressionStream('deflate-raw'))); }
  async function decode(text) {
    const s = String(text).replace(/\s+/g, '');
    if (!s.startsWith(TAG)) throw new Error('That is not a layout code. It should start with ' + TAG);
    try {
      const o = JSON.parse(new TextDecoder().decode(await squeeze(unb64(s.slice(TAG.length)), new DecompressionStream('deflate-raw'), MAX)));
      if (!o || typeof o.layout !== 'object' || !o.layout) throw 0;
      return { name: String(o.name || 'Shared layout').slice(0, 40), layout: o.layout };
    } catch (e) { throw new Error('That code is damaged or incomplete. Copy it again and paste all of it.'); }
  }
  function createShelf(store, key = 'coldaisle.layouts') {
    const read = () => { try { const a = JSON.parse(store.getItem(key)); return Array.isArray(a) ? a : []; } catch (e) { return []; } };
    const write = (a) => { try { store.setItem(key, JSON.stringify(a)); return true; } catch (e) { return false; } };
    return {
      list: read, get: (name) => read().find((x) => x.name === name),
      save(name, layout, when) { name = String(name).trim().slice(0, 40) || 'Untitled'; return write([{ name, layout, when }, ...read().filter((x) => x.name !== name)]) ? name : null; },
      remove: (name) => write(read().filter((x) => x.name !== name)),
    };
  }

  /* ---------- wording ---------- */
  const span = (s) => { s = Math.round(s); return s < 60 ? `${s} s` : s < 3600 ? `${Math.floor(s / 60)} min${s % 60 ? ` ${s % 60} s` : ''}` : `${Math.floor(s / 3600)} h ${Math.floor(s % 3600 / 60)} min`; };
  const machines = (n) => `${n} machine${n === 1 ? '' : 's'}`;
  function verdict(r) {
    const head = r.hit <= 0 ? 'Nothing went down' : `${machines(r.hit)} went down`;
    const body = r.hit <= 0 ? `All ${machines(r.base)} kept running.` : r.down < 1 ? 'It was back within a second.' : `It took ${span(r.down)} to get back to normal.`;
    let than = '';
    if (r.before) { const d = r.lost - r.before.lost; than = Math.abs(d) < 1 ? 'Same as last time.' : d < 0 ? `Better than last time (${machines(r.before.hit)}, ${span(r.before.down)}).` : `Worse than last time (${machines(r.before.hit)}, ${span(r.before.down)}).`; }
    return { head, body, than };
  }
  return { createEvents, createShelf, encode, decode, verdict, span, seeded };
})();
if (typeof module !== 'undefined') module.exports = SandboxCore;

/* The record: things the player proves by doing them to their own room while customers watch. No drawing, so Node can test it.
   PROOF.add({ id, name, does, opens: one line on what it brings, watch: customers needed, seconds,
     ready() -> '' or what is still missing, steps: [{ at: seconds, say, run(run) }], check(run) -> '' or what went wrong,
     done(run) -> true to finish early, stop(run) puts everything back, built: () => bool })
   A proof with built is not a test: it goes on the record as soon as it is true.
   DC.act.prove(id) starts one, DC.act.stopProof() calls it off. DC.on('proof', ({ id, ok, why, hurt })) reports the end. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state, LIST = [], no = (why) => ({ ok: false, why }), yes = (more) => ({ ok: true, ...more });
  const PROOF = root.PROOF = { LIST, add(p) { LIST.push({ watch: 0, seconds: 0, steps: [], ...p }); }, get: (id) => LIST.find((p) => p.id === id), now: null };
  const fault = (id) => DC.plantFaults().find((f) => f.id === id), start = (run, id, target, sev = 1) => { if (fault(id).start(target, sev) !== false) run.on.push([id, target]); }, stop = (run, id, target) => { fault(id).stop(target); run.on = run.on.filter(([a, b]) => a !== id || b !== target); };
  const served = () => { const ok = DC.serve(); return S().contracts.filter((c) => ok[c.id]); }, online = () => served().length;
  const hosts = (what) => S().devices.filter((d) => DC.kind(d).gives[what] && DC.online(d));
  const busySwitch = () => { const n = {}; for (const d of S().devices) if (DC.online(d) && !DC.kind(d).passes) for (const id of DC.switchesOf(d)) n[id] = (n[id] || 0) + 1; return Object.keys(n).sort((a, b) => n[b] - n[a])[0]; };
  const kill = (run, id) => { const d = DC.device(id); if (!d) return; d.on = false; run.off.push(id); DC.changed('power'); }, wake = (run) => { for (const id of run.off.splice(0)) { const d = DC.device(id); if (d) d.on = true; } DC.changed('power'); };
  const cooler = () => DC.plant.coolers.map((c) => c.id).filter((id) => { const C = DC.plant.st.coolers[id]; return C && C.run && !C.fan && !C.comp; })[0];
  const kw = () => DC.plant.st.kw;

  PROOF.add({ id: 'feed', name: 'A feed can fail', does: 'Cut feed A, then feed B. Everybody has to stay online.', opens: '16-core processors, and customers who cannot be down', watch: 3, seconds: 26, steps: [
    { at: 0, say: 'Feed A is cut.', run: (r) => start(r, 'ups', 'A') }, { at: 11, say: 'Feed A is back.', run: (r) => stop(r, 'ups', 'A') }, { at: 15, say: 'Feed B is cut.', run: (r) => start(r, 'ups', 'B') }] });
  PROOF.add({ id: 'private', name: 'Nobody can look in', does: 'Bring a customer online in a network of their own.', opens: 'PoE switches, access points, and customers with secrets', built: () => served().some((c) => DC.needsOf(c).includes('own')) });
  PROOF.add({ id: 'disk', name: 'A disk can die', does: 'Lose a disk in every storage server. Swap each one and let it rebuild, without losing a file.', opens: 'fast disks, taller cases, and customers who want every file twice', watch: 4, seconds: Infinity, ready: () => (hosts('storage').length < 2 ? 'Needs two storage servers online.' : ''), steps: [
    { at: 0, say: 'One disk has died in every storage server. Swap them.', run(r) { r.hosts = hosts('storage').map((d) => d.id); r.hosts.forEach((id, i) => fault('disk').start(id, 1)); } }], done: (r) => r.t > 1 && r.hosts.every((id) => { const u = DC.plant.st.units[id]; return !u || u.array === 'ok'; }), check: (r) => (r.hosts || []).some((id) => (DC.plant.st.units[id] || {}).lost) ? 'A server lost its data.' : '' });
  PROOF.add({ id: 'switch', name: 'A switch can die', does: 'Switch off the busiest switch. Everybody has to stay online.', opens: '32-core processors, and customers who end up in the papers', watch: 5, seconds: 15, steps: [{ at: 0, run(r) { const id = busySwitch(); kill(r, id); r.told = `${(DC.device(id) || {}).name} is off.`; } }] });
  PROOF.add({ id: 'cool', name: 'It stays cool', does: 'A heatwave outside, and one air handler stops. No server may breathe air above 32 °C.', opens: 'graphics servers, and customers who run them flat out', watch: 6, seconds: 60, ready: () => (kw() < 1.5 ? `Needs servers drawing 1.5 kW together, or it proves nothing. Yours draw ${kw().toFixed(1)}.` : ''), steps: [
    { at: 0, say: 'A heatwave, and one air handler has stopped.', run(r) { start(r, 'heatwave', 'room'); const c = cooler(); if (c) start(r, 'cooler-fan', c); } }], check() { const d = S().devices.find((x) => DC.kind(x).gives.compute + (DC.kind(x).gives.storage || 0) && DC.running(x) && (DC.plant.st.units[x.id] || {}).temp > 32); return d ? `${d.name} was breathing air above 32 °C.` : ''; } });
  PROOF.add({ id: 'wifi', name: 'Wi-Fi where it is needed', does: 'Bring somebody online over your Wi-Fi in more than one room.', opens: 'sensors that act by themselves', built: () => served().some((c) => (c.rooms || []).length > 1) || new Set(served().flatMap((c) => c.rooms || [])).size > 1 });
  PROOF.add({ id: 'grid', name: 'The town goes dark', does: 'A minute without power from the grid. Batteries and generators have to carry everybody.', opens: 'a bigger room, and the most careful customers', watch: 7, seconds: 60, steps: [{ at: 0, say: 'The grid is gone.', run: (r) => start(r, 'grid', 'grid') }] });
  PROOF.add({ id: 'restart', name: 'Back from nothing', does: 'Everything loses power for a moment. Get everybody back online within two minutes, by hand if you must.', opens: 'the bank’s last wish, and the long night', watch: 7, seconds: 120, down: true, steps: [
    { at: 0, say: 'Both feeds are out.', run(r) { start(r, 'ups', 'A'); start(r, 'ups', 'B'); } }, { at: 4, say: 'Power is back. Get everybody online again.', run(r) { stop(r, 'ups', 'A'); stop(r, 'ups', 'B'); } }], done: (r) => r.t > 6 && back(r) });
  PROOF.add({ id: 'night', name: 'The long night', does: 'A feed fails, a switch dies, and then the grid goes in a heatwave. Nobody may notice.', opens: 'the end of the story, and as much building as you like', watch: 10, seconds: 100, ready: () => { const left = LIST.filter((p) => p.id !== 'night' && !DC.career.proved(p.id)).length; return left ? `Needs the rest of your record first. ${left} to go.` : ''; }, steps: [
    { at: 0, say: 'Feed A is cut.', run: (r) => start(r, 'ups', 'A') }, { at: 14, say: 'Feed A is back.', run: (r) => stop(r, 'ups', 'A') }, { at: 18, run(r) { const id = busySwitch(); kill(r, id); r.told = `${(DC.device(id) || {}).name} is off.`; } }, { at: 32, say: 'The switch is back.', run: wake }, { at: 40, say: 'The grid is gone, and it is hot outside.', run(r) { start(r, 'heatwave', 'room'); start(r, 'grid', 'grid'); } }] });

  const back = (r) => { const ok = DC.serve(); return r.who.every((id) => ok[id] || !S().contracts.some((c) => c.id === id)); };
  PROOF.missing = (p) => { if (p.built) return ''; const more = p.ready ? p.ready() : ''; if (more) return more; const n = online(); return n < p.watch ? `Needs ${p.watch} customers online to watch. You have ${n}.` : ''; };

  DC.act.prove = (id) => {
    const p = PROOF.get(id); if (!p || p.built) return no('That one goes on your record by itself.'); if (PROOF.now) return no('One at a time.'); const why = PROOF.missing(p); if (why) return no(why);
    if (DC.story && DC.story.on) return no('Something is still down. Mend that first.'); if (DC.plant.alerts().some((a) => a.on === 'grid')) return no('The grid is already out.');
    S().speed = 1; PROOF.now = { id, t: 0, n: 0, on: [], off: [], who: served().map((c) => c.id), bad: 0, told: '' }; DC.emit('proving', PROOF.now); DC.refresh && DC.refresh(); return yes();
  };
  const clear = (r) => { for (const [f, target] of r.on.splice(0)) fault(f).stop(target); wake(r); };
  function end(ok, why = '', hurt = []) { const r = PROOF.now, p = PROOF.get(r.id); PROOF.now = null; clear(r); DC.changed('proof'); const first = ok && DC.career.prove(r.id); DC.emit('proof', { id: r.id, ok, why, hurt, first, name: p.name }); }
  DC.act.stopProof = () => { if (!PROOF.now) return no('Nothing is going on.'); end(false, 'You called it off.'); return yes(); };

  DC.on('tick', ({ seconds }) => {
    const r = PROOF.now;
    if (!r) { if (DC.rules.customers && DC.rules.locks) for (const p of LIST) if (p.built && !DC.career.proved(p.id) && p.built()) { DC.career.prove(p.id); DC.emit('proof', { id: p.id, ok: true, first: true, name: p.name, hurt: [], why: '' }); } return; }
    const p = PROOF.get(r.id); for (; r.n < p.steps.length && p.steps[r.n].at <= r.t; r.n++) { p.steps[r.n].run(r); if (p.steps[r.n].say) r.told = p.steps[r.n].say; } r.t += seconds;
    const wrong = p.check && p.check(r); if (wrong) return end(false, wrong);
    if (!p.down) { const ok = DC.serve(), out = S().contracts.filter((c) => r.who.includes(c.id) && !ok[c.id]); r.bad = out.length ? r.bad + seconds : 0; if (r.bad > 0.8) return end(false, `${out[0].who} went offline${out.length > 1 ? `, and ${out.length - 1} more` : ''}.`, out.map((c) => c.who)); } // a blink is allowed
    if (p.done ? p.done(r) : r.t >= p.seconds) return end(true); if (p.done && r.t >= p.seconds) return end(false, 'It took too long.');
  });
  DC.persist('proof', { save: () => null, load() { PROOF.now = null; } }); // leaving in the middle calls it off
  if (typeof module !== 'undefined') module.exports = PROOF;
})(typeof window !== 'undefined' ? window : globalThis);

/* Real data on the network. A message or file is cut into packets, each packet travels the route net.js works out,
   lost ones are sent again, and the far end puts the original bytes back together and checks them. */
const crc32 = (() => { const T = new Uint32Array(256).map((_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; }); return (b) => { let c = 0xffffffff; for (let i = 0; i < b.length; i++) c = T[(c ^ b[i]) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; }; })();
const toBytes = (s) => (typeof s === 'string' ? new TextEncoder().encode(s) : s instanceof Uint8Array ? s : new Uint8Array(s)), toText = (b) => new TextDecoder().decode(b);

class Traffic {
  /* net: () => the current NET.build(...) result. hop: seconds a packet takes to cross one hop on screen.
     on(event, job, packet) hears: start, lost, stall, resume, done, fail. */
  constructor({ net, rnd = Math.random, hop = .28, on = () => {} }) { Object.assign(this, { net, rnd, hop, on }); this.jobs = []; this.files = new Map(); this.n = 1; }
  /* what a device holds: { name, type, bytes, from } */
  has(id) { return this.files.get(id) || []; }
  put(id, f) { const l = this.has(id).filter((x) => x.name !== f.name); l.push({ type: 'text', ...f, bytes: toBytes(f.bytes) }); this.files.set(id, l); return l[l.length - 1]; }
  drop(id, name) { this.files.set(id, this.has(id).filter((x) => x.name !== name)); }
  /* job: from, to, name, type, bytes (text or bytes). want: ask the far end for a file instead of giving it one */
  send({ from, to, name = 'message', type = 'text', bytes = '', want = null }) {
    const data = toBytes(want ? 'GET ' + want : bytes), size = Math.max(1400, Math.ceil(data.length / 48)), total = Math.max(1, Math.ceil(data.length / size));
    const j = { id: this.n++, from, to, name, type, want, data, size, total, state: 'sending', why: null, got: new Uint8Array(data.length), have: new Set(), queue: [...Array(total).keys()], tries: new Map(), air: [], gap: 0, wait: 0, t: 0, lost: 0, real: 0 };
    this.jobs.push(j); this.on('start', j); return j;
  }
  ask(from, to, name) { return this.send({ from, to, want: name, name: 'request for ' + name }); }
  get packets() { return this.jobs.flatMap((j) => j.air.map((p) => ({ ...p, job: j }))); } // each has path, leg (hops done) and k (0 to 1 along this hop)
  progress(j) { return j.have.size / j.total; }
  end(j, state, why) { j.state = state; j.why = why || null; j.air = []; this.jobs = this.jobs.filter((x) => x !== j); }
  step(dt) {
    const net = this.net(); for (const j of [...this.jobs]) {
      j.t += dt; j.gap -= dt;
      for (const p of [...j.air]) {
        p.k += dt / this.hop; const link = p.path[p.leg + 1].link, h = net.hop(link);
        // a hop that went down loses what was on it; a dirty or weak one loses some
        if (!h.keep || (p.k >= 1 && this.rnd() >= h.keep)) { j.air.splice(j.air.indexOf(p), 1); j.lost++; j.tries.set(p.seq, (j.tries.get(p.seq) || 0) + 1); j.queue.push(p.seq); this.on('lost', j, p); continue; }
        if (p.k < 1) continue; p.k = 0; p.leg++; if (p.leg < p.path.length - 1) continue;
        j.air.splice(j.air.indexOf(p), 1); const at = p.seq * j.size; j.got.set(j.data.subarray(at, at + j.size), at); j.have.add(p.seq);
      }
      if (j.have.size === j.total) { this.finish(j); continue; }
      if (j.gap > 0 || j.air.length >= 6 || !j.queue.length) continue; const r = net.ping(j.from, j.to);
      if (!r || !r.ok) { if (j.state !== 'stalled') { j.state = 'stalled'; j.why = r ? r.why : { code: 'gone', text: 'That device is no longer there.', fix: '', at: {} }; this.on('stall', j); } j.wait += dt; if (j.wait > 30 || !r) { this.end(j, 'failed', j.why); this.on('fail', j); } continue; }
      if (j.state === 'stalled') { j.state = 'sending'; j.why = null; j.wait = 0; this.on('resume', j); }
      const seq = j.queue.shift(); if ((j.tries.get(seq) || 0) > 15) { this.end(j, 'failed', { code: 'lossy', text: 'Too many packets were lost, so it gave up.', fix: 'Look for a dirty connector or a weak signal on the way.', at: {} }); this.on('fail', j); continue; }
      const path = r.path; if (path.length < 2) { j.got.set(j.data); for (let i = 0; i < j.total; i++) j.have.add(i); this.finish(j); continue; }
      j.slow = Math.min(...path.slice(1).map((p) => net.hop(p.link).mbps)); j.gap = this.hop * .45; j.air.push({ seq, path, leg: 0, k: 0 });
    }
  }
  finish(j) {
    j.sum = crc32(j.got); const ok = j.sum === crc32(j.data), r = this.net().ping(j.from, j.to); j.real = (r && r.ok ? r.ms : 0) + (j.data.length * 8) / ((j.slow || 1000) * 1000); // milliseconds it would really take
    this.end(j, ok ? 'done' : 'failed', ok ? null : { code: 'damaged', text: 'It arrived damaged.', fix: 'Send it again.', at: {} }); if (!ok) return this.on('fail', j);
    if (j.want) { const f = this.has(j.to).find((x) => x.name === j.want); this.on('done', j); if (f) this.send({ from: j.to, to: j.from, name: f.name, type: f.type, bytes: f.bytes }); else this.send({ from: j.to, to: j.from, name: 'answer', bytes: `404: there is no file called ${j.want} here.` }); return; }
    this.put(j.to, { name: j.name, type: j.type, bytes: j.got, from: j.from }); this.on('done', j);
  }
}
if (typeof module !== 'undefined') module.exports = { Traffic, crc32, toBytes, toText };

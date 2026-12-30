/* Colours, names and labels the player chooses. Everything here is free, and none of it changes how anything works.
   A colour is '#rrggbb', or missing for the game's own. Drawing code asks:
     DC.look.rack(rack)  .face(device)  .light(device)  .thing(id)  .room() -> { wall, floor }  .tile('x,y')     each a colour or null
     DC.look.key(device)   what a stored picture of this machine depends on
     DC.look.on(colour)    ink that reads well on it
   Kept on the things themselves: rack.paint, device.paint, device.glow, cable.paint, cable.tag. The rest is in DC.state.look. */
(function (root) {
  'use strict';
  const DC = root.DC, S = () => DC.state, HEX = /^#[0-9a-f]{6}$/i, ok = (v) => (typeof v === 'string' && HEX.test(v) ? v.toLowerCase() : null);
  const mine = () => S().look || {}, edit = () => { const l = S().look || (S().look = {}); return l; };
  const PAINTS = [['Graphite', '#2f333b'], ['Navy', '#27364f'], ['White', '#e6e8ec'], ['Silver', '#c3c8cf'], ['Blue', '#2f62b5'], ['Sky', '#8fb7e0'], ['Forest', '#2f6b4f'], ['Mint', '#a9d4bd'], ['Mustard', '#dca83a'], ['Brick', '#b4483a'], ['Plum', '#6b3f73'], ['Sand', '#d8cdb8']];
  const PALE = [['Chalk', '#e8ebf0'], ['Powder blue', '#d3deec'], ['Sage', '#d5e0d6'], ['Sand', '#e6dfd2'], ['Blush', '#ead9d6'], ['Slate', '#59616e']];
  const LIGHTS = [['Green', '#35d08a'], ['Blue', '#4aa3ff'], ['White', '#f1f5ff'], ['Pink', '#ff7ac8'], ['Violet', '#a98bff']]; // no orange or red: those mean trouble
  const shine = (hex) => { const n = parseInt(hex.slice(1), 16); return ((n >> 16) * 0.299 + ((n >> 8) & 255) * 0.587 + (n & 255) * 0.114) / 255; };
  const L = DC.look = {
    PAINTS, PALE, LIGHTS, ok, edit, get all() { return mine(); },
    rack: (r) => (r && ok(r.paint)) || null, face: (d) => (d && ok(d.paint)) || null, light: (d) => (d && ok(d.glow)) || null, thing: (id) => ok((mine().things || {})[id]),
    room: () => ({ wall: ok(mine().wall), floor: ok(mine().floor) }), tile: (at) => ok((mine().tiles || {})[at]),
    key: (d) => `${L.face(d) || ''}${L.light(d) || ''}`, on: (hex) => (shine(hex) > 0.55 ? '#1d2229' : '#f2f5f8'),
    /* only what is safe to take from a save or a shared code */
    clean: (o) => { const q = {}; if (ok(o.paint)) q.paint = ok(o.paint); if (ok(o.glow)) q.glow = ok(o.glow); if (typeof o.tag === 'string' && o.tag.trim()) q.tag = o.tag.trim().slice(0, 18); return q; },
  };
  /* the room's part of the look, from a shared layout */
  L.vet = (o) => { const map = (m) => Object.fromEntries(Object.entries(m && typeof m === 'object' ? m : {}).filter(([k, v]) => /^(\d{1,2},\d{1,2}|c\d{1,3})$/.test(k) && ok(v)).slice(0, 600)), c = o.company || {}, q = { tiles: map(o.tiles), things: map(o.things), company: { name: String(c.name || '').slice(0, 28), logo: /^\d{144}$/.test(c.logo) ? c.logo : '' } }; for (const k of ['wall', 'floor']) if (ok(o[k])) q[k] = ok(o[k]); return q; };
  const put = (o, k, v) => { if (v) o[k] = v; else delete o[k]; };

  /* what a colour lands on: a device, rack, cable or fixture id, 'tile:x,y', 'floor' or 'wall'. part: 'light' colours a machine's status light instead. */
  function lay(id, colour, part) {
    const d = DC.device(id), r = DC.rack(id), c = DC.cable(id);
    if (part === 'light') { if (!d || !DC.kind(d).max) return false; put(d, 'glow', colour); return true; }
    if (d) { if (DC.kind(d).vertical) return false; put(d, 'paint', colour); return true; } if (r) { put(r, 'paint', colour); return true; } if (c) { put(c, 'paint', colour); return true; }
    if (id === 'wall') { put(edit(), 'wall', colour); return true; } if (id === 'floor') { const l = edit(); put(l, 'floor', colour); delete l.tiles; return true; }
    if (/^tile:\d+,\d+$/.test(id)) { const l = edit(); l.tiles = l.tiles || {}; put(l.tiles, id.slice(5), colour); return true; }
    const l = edit(); l.things = l.things || {}; put(l.things, id, colour); return true;
  }
  /* everything of the same sort: all racks, all machines of one kind, all cables of one type (and feed), the whole floor */
  L.alike = (id) => {
    const d = DC.device(id), c = DC.cable(id), side = (k) => (DC.owner(k.a).side || DC.owner(k.b).side || ''); if (d) return S().devices.filter((x) => x.kind === d.kind).map((x) => x.id);
    if (DC.rack(id)) return S().racks.map((r) => r.id); if (c) return S().cables.filter((k) => k.type === c.type && side(k) === side(c)).map((k) => k.id); return id.startsWith('tile:') ? ['floor'] : [id];
  };
  L.colour = (id, part) => { const d = DC.device(id); if (part === 'light') return L.light(d); const o = d || DC.rack(id) || DC.cable(id); return o ? ok(o.paint) : id === 'wall' || id === 'floor' ? L.room()[id] : id.startsWith('tile:') ? L.tile(id.slice(5)) : L.thing(id); };
  DC.act.paint = (ids, colour, part, o = {}) => {
    const to = colour ? ok(colour) : null; if (colour && !to) return { ok: false, why: 'That is not a colour.' };
    ids = [].concat(ids).filter((id) => L.colour(id, part) !== to || id === 'floor'); if (!ids.length) return { ok: true, count: 0 };
    if (!o.more) DC.mark(); const n = ids.filter((id) => lay(id, to, part)).length; if (!n) { if (!o.more) DC.unmark(); return { ok: false, why: part === 'light' ? 'That has no status light.' : 'That can’t be painted.' }; } DC.changed('paint'); return { ok: true, count: n };
  };

  /* ---------- names, and labels tied to both ends of a cable ---------- */
  const tidy = (s, n) => String(s || '').replace(/\s+/g, ' ').trim().slice(0, n);
  L.canName = (id) => { const d = DC.device(id); return !!DC.rack(id) || (!!d && !DC.kind(d).vertical); };
  DC.act.rename = (id, name) => {
    const o = DC.rack(id) || DC.device(id), n = tidy(name, 28); if (!o || !n) return { ok: false, why: 'Give it a name first.' }; if (n === o.name) return { ok: true };
    DC.mark(); if (DC.rack(id)) for (const s of ['A', 'B']) { const q = DC.strip(id, s); if (q) q.name = `${n} strip ${s}`; } o.name = n; DC.changed('name'); return { ok: true };
  };
  DC.act.label = (id, text) => { const c = DC.cable(id), t = tidy(text, 18); if (!c) return { ok: false, why: 'That cable is already gone.' }; if (t === (c.tag || '')) return { ok: true }; DC.mark(); put(c, 'tag', t); DC.changed('name'); return { ok: true }; };

  /* ---------- the company ---------- */
  const SIZE = L.LOGO = 12, INKS = L.INKS = ['', '#2f333b', '#f4f6f8', '#2f62b5', '#8fb7e0', '#2f6b4f', '#a9d4bd', '#dca83a', '#b4483a', '#6b3f73'];
  L.company = () => ({ name: '', ...mine().company, logo: /^\d{144}$/.test((mine().company || {}).logo) ? mine().company.logo : '' });
  DC.act.company = ({ name, logo }) => { const was = L.company(), next = { name: name == null ? was.name : tidy(name, 28), logo: logo == null ? was.logo : /^\d{144}$/.test(logo) && /[1-9]/.test(logo) ? logo : '' }; if (next.name === was.name && next.logo === was.logo) return { ok: true }; DC.mark(); edit().company = next; DC.changed('paint'); return { ok: true }; };
  /* draws the logo in a square; returns false when there is none */
  L.drawLogo = (c, x, y, size) => { const s = L.company().logo; if (!s) return false; const q = size / SIZE; for (let i = 0; i < SIZE * SIZE; i++) if (s[i] !== '0') { c.fillStyle = INKS[+s[i]]; c.fillRect(x + (i % SIZE) * q, y + Math.floor(i / SIZE) * q, q * 1.02, q * 1.02); } return true; };

  if (DC.wireColour) { const plain = DC.wireColour; DC.wireColour = (c) => ok(c.paint) || plain(c); }
  if (DC.clearStills) DC.on('change', (why) => { if (why === 'paint' || why === 'name' || why === 'restore') DC.clearStills(); });
  if (typeof module !== 'undefined') module.exports = L;
})(typeof window !== 'undefined' ? window : globalThis);

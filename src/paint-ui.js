/* The paint tool, labels on cables, and the company's name and logo. What a colour does is in src/look.js. */
(function () {
  'use strict';
  const DC = window.DC, el = DC.el, view = DC.view, pal = DC.pal, L = DC.look, button = DC.button;

  /* ---------- the brush: pick a colour, then tap or drag over things ---------- */
  let on = false, colour = '#2f62b5', glow = '#4aa3ff', part = '', alike = false;
  const lights = () => part === 'light' && view.name === 'rack', now = () => (lights() ? glow : colour);
  const set = (v) => { if (lights()) glow = v; else colour = v; DC.refresh(); };
  const stop = () => { if (!on) return; on = false; DC.refresh(); DC.refreshTools(); };
  DC.painting = () => on;
  function swatches() {
    const list = lights() ? L.LIGHTS : view.name === 'room' ? [...L.PAINTS, ...L.PALE] : L.PAINTS, own = now() && !list.some(([, c]) => c === now());
    const pick = el('input', { type: 'color', value: now() || '#2f62b5', 'aria-label': 'Any other colour', oninput: () => { if (lights()) glow = pick.value; else colour = pick.value; pick.parentNode.style.background = pick.value; }, onchange: () => { pick.blur(); set(pick.value); } });
    return el('div', { class: 'swatches', role: 'group', 'aria-label': 'Colour' },
      el('button', { class: 'none', 'aria-label': 'Original colour', title: 'Original colour', 'aria-pressed': String(!now()), onclick: () => set(null) }),
      list.map(([n, c]) => el('button', { style: `background:${c}`, 'aria-label': n, title: n, 'aria-pressed': String(now() === c), onclick: () => set(c) })),
      el('label', { class: 'any' + (own ? ' picked' : ''), title: 'Any other colour', style: own ? `background:${now()}` : null }, pick));
  }
  const seg = (list, get, put) => el('div', { class: 'seg', role: 'group' }, list.map(([v, n]) => el('button', { 'aria-pressed': String(get() === v), onclick: () => { put(v); DC.refresh(); } }, n)));
  const card = DC.panelFor;
  DC.panelFor = (id) => (!on ? card(id) : {
    title: 'Paint', text: view.name === 'room' ? 'Tap or drag over racks, air handlers, floor tiles and walls.' : lights() ? 'Tap or drag over machines to give them this light.' : 'Tap or drag over the rack, its machines and its cables.',
    node: el('div', { class: 'paintbox' }, view.name === 'rack' ? seg([['', 'Surface'], ['light', 'Lights']], () => part, (v) => { part = v; }) : null, swatches(), DC.toggle('Everything alike', view.name === 'room' ? 'All racks, or the whole floor' : 'Every machine or cable of the same kind', () => alike, (v) => { alike = v; })),
    buttons: [button('Done', stop, { main: true, id: 'paint-done' })],
  });
  DC.addTool({ id: 'paint', label: 'Paint', icon: 'M5 3h12v6H5zM17 6h3v6h-8v3M10.5 15h3v6h-3z', scenes: ['room', 'rack'], word: () => 'Paint', pressed: () => on, run() { if (on) return stop(); if (DC.scenes.room.placing) DC.scenes.room.cancel(); DC.emit('busy', 'paint'); DC.select(null); on = true; DC.refresh(); } });
  const sort = (id) => (id.startsWith('tile:') ? 'tile' : DC.device(id) ? 'machine' : DC.cable(id) ? 'cable' : DC.rack(id) ? 'rack' : id);
  const lay = (id, more) => DC.act.paint(alike ? L.alike(id) : [id], now(), lights() ? 'light' : undefined, { more });
  for (const name of ['room', 'rack']) {
    const sc = DC.scenes[name], { tap, grab, hover, dbl } = sc;
    sc.tap = (p) => { if (!on) return tap(p); const id = sc.hit(p), r = id && lay(id); if (r && !r.ok) DC.say(r.why); };
    sc.grab = (p) => {
      if (!on) return grab(p); const first = sc.hit(p); if (!first) return null; const kind = sort(first); let more = false;
      const go = (id) => { if (!id || sort(id) !== kind) return; const r = lay(id, more); if (r.count) more = true; }; // one stroke is one undo, and stays on the sort of thing it began with
      return { start() { go(first); }, move(q) { go(sc.hit(q)); }, up() {} };
    };
    sc.hover = (p) => (on ? (sc.hit(p) ? 'crosshair' : 'grab') : hover(p)); sc.dbl = (p) => on || dbl(p);
  }
  DC.on('scene', (n) => { if (!DC.scenes[n].hit) stop(); else if (on) DC.refresh(); }); DC.on('select', (id) => { if (id) stop(); }); DC.on('placing', () => { if (DC.scenes.room.placing) stop(); }); DC.on('busy', (who) => { if (who !== 'paint') stop(); });
  window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !e.target.matches('input,textarea,select')) stop(); });

  /* ---------- labels: a small flag by both plugs ---------- */
  DC.addPanelPart((id) => {
    const c = DC.cable(id); if (!c) return null; const i = el('input', { type: 'text', maxlength: 18, value: c.tag || '', placeholder: 'No label', enterkeyhint: 'done' }); i.onchange = () => DC.act.label(id, i.value);
    return el('form', { class: 'field', onsubmit: (e) => { e.preventDefault(); i.blur(); } }, el('label', {}, el('span', {}, 'Label'), i));
  });
  DC.addLayer('rack', (c) => {
    const rack = DC.scenes.rack; if (rack.face !== 'rear' || view.s < 0.5) return; const size = 7.5;
    for (const k of DC.state.cables) if (k.tag) for (const ref of [k.a, k.b]) {
      const at = rack.portAt(ref); if (!at) continue; const s = DC.PORT[DC.port(ref).type], y = at.y + s.h / 2 + 3; c.font = `600 ${size}px "Familjen Grotesk", Arial, sans-serif`; const w = c.measureText(k.tag).width + 7;
      c.fillStyle = '#f7f8f9'; c.beginPath(); c.roundRect(at.x - w / 2, y, w, size + 4, 1.5); c.fill(); c.strokeStyle = DC.wireColour(k); c.lineWidth = 1; c.stroke(); DC.text(c, k.tag, at.x, y + size / 2 + 2.3, size, { align: 'center', weight: 600, fill: '#1d2229' });
    }
  });

  /* ---------- the company ---------- */
  /* name and logo on a rack's header, right-aligned at x */
  L.sign = (c, x, y, size, ink) => { const q = L.company(); if (L.drawLogo(c, x - size, y - size / 2, size)) x -= size + 8; if (q.name) DC.text(c, q.name, x, y, 17, { align: 'right', fill: ink, weight: 600 }); };
  DC.addFixture({ id: 'sign', name: 'Company sign', about: 'Your name and logo hang beside the door and on top of every rack.', x: 3.3, get y() { return DC.ROOM.h + 0.01; }, w: 1.9, h: 0.18,
    buttons: () => [button('Change the sign', () => DC.openSheet('company'), { main: true, id: 'company' })],
    draw(c) {
      const q = L.company(), { x, y, w, h } = this; DC.paint.rect(c, 'enamel', x, y, w, h, { radius: 0.03, tint: '#f4f6f7', raise: 0.012 }); const logo = L.drawLogo(c, x + 0.05, y + 0.02, 0.14);
      DC.text(c, q.name || (logo ? '' : 'Your company'), x + (logo ? 0.26 : 0.08), y + h / 2 + 0.005, 0.11, { weight: 600, fill: q.name ? '#1d2229' : '#7d868c' });
      if (DC.selected === 'sign') { c.strokeStyle = pal.violet; c.lineWidth = 0.02; c.strokeRect(x - 0.02, y - 0.02, w + 0.04, h + 0.04); }
    } });
  let ink = 3;
  DC.addSheet('company', { label: 'Your company', dock: false, render(b) {
    const q = L.company(), N = L.LOGO, cells = (q.logo || '0'.repeat(N * N)).split('').map(Number), name = el('input', { type: 'text', maxlength: 28, value: q.name, placeholder: 'Give it a name', enterkeyhint: 'done' }); name.onchange = () => DC.act.company({ name: name.value });
    const cv = el('canvas', { width: N * 28, height: N * 28, tabindex: 0, role: 'img', 'aria-label': 'Logo, 12 by 12 squares. Arrow keys move, space paints.' }), g = cv.getContext('2d'); let at = 0, keys = false, down = false, dirty = false;
    const draw = () => { g.clearRect(0, 0, cv.width, cv.height); cells.forEach((v, i) => { g.fillStyle = v ? L.INKS[v] : (i + Math.floor(i / N)) % 2 ? '#e9edf0' : '#f6f8f9'; g.fillRect((i % N) * 28, Math.floor(i / N) * 28, 28, 28); }); if (keys) { g.strokeStyle = pal.violet; g.lineWidth = 3; g.strokeRect((at % N) * 28 + 1.5, Math.floor(at / N) * 28 + 1.5, 25, 25); } };
    const save = () => { if (dirty) { dirty = false; DC.act.company({ logo: cells.join('') }); } }, dot = (i) => { if (cells[i] !== ink) { cells[i] = ink; dirty = true; draw(); } };
    const under = (e) => { const r = cv.getBoundingClientRect(), x = Math.floor(((e.clientX - r.left) / r.width) * N), y = Math.floor(((e.clientY - r.top) / r.height) * N); return x < 0 || y < 0 || x >= N || y >= N ? -1 : y * N + x; };
    cv.onpointerdown = (e) => { down = true; keys = false; cv.setPointerCapture(e.pointerId); const i = under(e); if (i >= 0) dot(i); }; cv.onpointermove = (e) => { const i = down ? under(e) : -1; if (i >= 0) dot(i); }; cv.onpointerup = cv.onpointercancel = () => { down = false; save(); };
    cv.onkeydown = (e) => { const m = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -N, ArrowDown: N }[e.key]; if (m) { keys = true; at = Math.max(0, Math.min(N * N - 1, at + m)); draw(); e.preventDefault(); } else if (e.key === ' ') { keys = true; dot(at); save(); draw(); e.preventDefault(); } };
    const inks = el('div', { class: 'swatches', role: 'group', 'aria-label': 'Ink' }), names = ['Rubber', 'Graphite', 'White', 'Blue', 'Sky', 'Forest', 'Mint', 'Mustard', 'Brick', 'Plum'];
    const pens = () => inks.replaceChildren(...L.INKS.map((c, i) => el('button', { class: c ? '' : 'none', style: c ? `background:${c}` : null, 'aria-label': names[i], title: names[i], 'aria-pressed': String(ink === i), onclick: () => { ink = i; pens(); } }))); pens(); draw();
    b.append(el('label', { class: 'field' }, el('span', {}, 'Name'), name), el('h3', {}, 'Logo'), el('div', { class: 'logo' }, cv, el('div', {}, inks, button('Clear', () => { cells.fill(0); dirty = true; draw(); save(); }, { quiet: true }))));
  } });
  DC.addSetting({ render: () => el('div', { class: 'modeset' }, el('span', {}, 'Company name and logo'), button('Change', () => DC.openSheet('company'), { id: 'company' })) });
})();

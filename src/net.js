/* Network rules: Ethernet with VLANs, IPv4, automatic addresses and routing.
   No drawing and no page access, so Node can test them. radio.js holds the wireless half, traffic.js moves real data. */
const NET = (() => {
  /* ---------- IPv4 ---------- */
  const parse = (s) => { const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(String(s || '').trim()); if (!m) return null; const p = m.slice(1).map(Number); return p.some((v) => v > 255) ? null : ((p[0] << 24) | (p[1] << 16) | (p[2] << 8) | p[3]) >>> 0; };
  const fmt = (n) => [24, 16, 8, 0].map((b) => (n >>> b) & 255).join('.');
  const mask = (p) => p <= 0 ? 0 : (0xffffffff << (32 - p)) >>> 0;
  const netOf = (n, p) => (n & mask(p)) >>> 0, castOf = (n, p) => (netOf(n, p) | ~mask(p)) >>> 0;
  const inNet = (ip, base, p) => netOf(ip, p) === netOf(base, p);
  const cidr = (s) => { const [a, b] = String(s || '').trim().split('/'), ip = parse(a), p = /^\d{1,2}$/.test(b || '') ? +b : NaN; return ip == null || !(p >= 8 && p <= 30) ? null : { ip: fmt(ip), prefix: p }; };
  const cap = (s) => s.replace(/^./, (x) => x.toUpperCase());
  /* what is wrong with this address for a device, or null */
  const badHost = (s, p) => {
    const n = parse(s); if (n == null) return 'An address is four numbers from 0 to 255 with dots between, like 10.0.10.21.';
    if ((n >>> 24) === 127 || (n >>> 24) >= 224 || (n >>> 24) === 0) return 'That range is reserved. Private networks use 10.x, 172.16 to 172.31, or 192.168.x.';
    if (n === netOf(n, p)) return `${fmt(n)} is the name of the network itself. Use a higher number.`;
    if (n === castOf(n, p)) return `${fmt(n)} is the broadcast address, which reaches everyone at once. Use a lower number.`;
    return null;
  };

  /* ---------- world ----------
     nodes  { id, kind: switch|router|host|ap|patch, name, up, vlan: the network its ports start in, wan: a router that is itself the outside line,
              cut: the line in the street is broken, street: the id of a patch's own way to the internet,
              down: () => what to do about it when it is not running }
     links  { id, a: 'node:port', b, out, bad, dark: a sentence when no light gets through }
     ifaces { id, node, name, ports: [refs], vlan: the network its switch ports follow } and, for Wi-Fi devices, air: { ap, snr, rate } or null
     cfg    { nets: [{ id, name, ip, prefix, dhcp }], port: { ref: vlan|'trunk' }, host: { iface: { mode, ip, prefix, gw } }, guard: false turns loop protection off }
     leases { iface: address handed out earlier }, kept for a device while it is away. The result is in leases
     label  optional (ref) => what a port is called */
  const INTERNET = 'internet';
  function build(w) {
    const node = new Map(w.nodes.map((n) => [n.id, n])), at = new Map(), nOf = (ref) => node.get(ref.slice(0, ref.indexOf(':')));
    for (const l of w.links) { at.set(l.a, l); at.set(l.b, l); }
    const peer = (ref) => { const l = at.get(ref); return l && (l.a === ref ? l.b : l.a); };
    const net = (id) => w.cfg.nets.find((v) => v.id === id), router = w.nodes.find((n) => n.id === w.router) || w.nodes.find((n) => n.kind === 'router' && n.up) || w.nodes.find((n) => n.kind === 'router');
    const bridge = (n) => n && (n.kind === 'switch' || n.kind === 'router');
    const live = (l) => l && !l.out && !l.dark && [l.a, l.b].every((r) => { const n = nOf(r); return n && n.up; });
    function auto(ref) { const p = peer(ref), q = p && nOf(p); if (bridge(q)) return 'trunk'; if (q && q.kind === 'ap') return q.vlan || 30; const i = p && ifOn.get(p); if (i && i.vlan) return i.vlan; return nOf(ref).vlan || 10; }
    const mode = (ref) => { const n = nOf(ref); if (!bridge(n)) return 'plain'; return w.cfg.port[ref] || auto(ref); };
    /* Send one frame out of a port. Returns the VLAN it is in on the far side, or null if it is dropped. */
    function cross(ref, vlan) {
      const l = at.get(ref); if (!live(l)) return null; const far = peer(ref), m = mode(ref), q = mode(far);
      let tag; if (m === 'plain') tag = null; else if (m === 'trunk') tag = vlan; else if (m === vlan) tag = null; else return null;
      if (q === 'plain') return tag == null ? 'plain' : null;
      if (q === 'trunk') return tag == null ? null : tag;
      return tag == null ? q : null;
    }
    const portsOf = new Map(); for (const l of w.links) for (const r of [l.a, l.b]) { const id = r.slice(0, r.indexOf(':')); if (!portsOf.has(id)) portsOf.set(id, []); portsOf.get(id).push(r); }
    const ifOn = new Map(); for (const i of w.ifaces) for (const r of i.ports || []) ifOn.set(r, i);
    /* Loops. Switches copy a broadcast out of every other port and nothing in the frame counts hops, so a ring of cables
       keeps it going forever. Grow a tree from the router over every bridge and network: cables left over close a ring.
       Loop protection holds those back. Without it, everything the ring touches floods. */
    const rings = [], held = new Set(), storm = { on: false, links: new Set(), nodes: new Set(), ring: null }, hold = (l, a, b) => l.id + '>' + (a < b ? a + '>' + b : b + '>' + a);
    (() => {
      const vlans = new Set([10, ...w.cfg.nets.map((v) => v.id), ...w.nodes.map((n) => n.vlan).filter(Boolean), ...Object.values(w.cfg.port).filter((v) => typeof v === 'number')]), next = new Map(), add = (a, b, l) => { if (!next.has(a)) next.set(a, []); next.get(a).push({ to: b, l }); };
      for (const l of w.links) if (live(l) && bridge(nOf(l.a)) && bridge(nOf(l.b))) for (const v of vlans) { const q = cross(l.a, v); if (typeof q !== 'number') continue; const a = nOf(l.a).id + '|' + v, b = nOf(l.b).id + '|' + q; add(a, b, l); if (a !== b) add(b, a, l); }
      const seen = new Set(), used = new Set(), wet = new Set(), first = router ? router.id + '|' : '|';
      for (const s of [...next.keys()].sort((a, b) => b.startsWith(first) - a.startsWith(first))) {
        if (seen.has(s)) continue; const all = [s]; let ring = null; seen.add(s);
        for (let i = 0; i < all.length; i++) for (const { to, l } of [...next.get(all[i])].sort((a, b) => (b.l.mbps || 0) - (a.l.mbps || 0))) { const k = hold(l, all[i], to); if (used.has(k)) continue; used.add(k); if (!seen.has(to)) { seen.add(to); all.push(to); continue; } ring = ring || l; rings.push(l.id); if (w.cfg.guard !== false) held.add(k); }
        if (ring && w.cfg.guard === false) { storm.on = true; storm.ring = storm.ring || ring; for (const k of all) wet.add(k); }
      }
      for (const k of wet) { const cut = k.lastIndexOf('|'), id = k.slice(0, cut), v = +k.slice(cut + 1); storm.nodes.add(id); for (const r of portsOf.get(id) || []) if (cross(r, v) != null) storm.links.add(at.get(r).id); }
    })();
    /* a cable that carries nothing for now, because another way already does the job */
    const standby = (id) => { const l = w.links.find((x) => x.id === id); if (!l || !held.size) return false; const mine = [...held].filter((k) => k.startsWith(id + '>')).length; let all = 0; for (const v of new Set([10, ...w.cfg.nets.map((n) => n.id)])) if (cross(l.a, v) != null) all++; return mine > 0 && mine >= all; };
    /* Everything one broadcast reaches. Keys are 'node|vlan' or 'if:id', values say how we got there. */
    function flood(start) {
      const seen = new Map(), q = [], put = (k, prev, link, node) => { if (!seen.has(k)) { seen.set(k, { prev, link, node }); q.push(k); } };
      const enter = (ref, vlan, prev, link) => { const n = nOf(ref); if (bridge(n) || n.kind === 'ap') put(n.id + '|' + vlan, prev, link, n.id); else if (ifOn.has(ref)) put('if:' + ifOn.get(ref).id, prev, link, n.id); };
      put(start.iface ? 'if:' + start.iface.id : start.node + '|' + start.vlan, null, null, start.iface ? start.iface.node : start.node);
      while (q.length) {
        const k = q.shift();
        if (k.startsWith('if:')) { // devices never forward, so only the starting one sends
          if (seen.get(k).prev) continue; const i = start.iface;
          for (const r of i.ports || []) { const v = cross(r, 'plain'); if (v != null) enter(peer(r), v, k, at.get(r).id); }
          if (i.air && node.get(i.air.ap) && node.get(i.air.ap).up) put(i.air.ap + '|plain', k, 'air:' + i.id, i.air.ap); continue;
        }
        const cut = k.lastIndexOf('|'), id = k.slice(0, cut), raw = k.slice(cut + 1), vlan = raw === 'plain' ? raw : +raw, n = node.get(id);
        for (const r of portsOf.get(id) || []) { const v = cross(r, vlan), l = at.get(r); if (v != null && !(held.size && held.has(hold(l, k, peer(r).slice(0, peer(r).indexOf(':')) + '|' + v)))) enter(peer(r), v, k, l.id); }
        if (n.kind === 'ap') for (const i of w.ifaces) if (i.air && i.air.ap === id) put('if:' + i.id, k, 'air:' + i.id, i.node);
      }
      return seen;
    }
    const cache = new Map(), reach = (s) => { const k = s.iface ? s.iface.id : s.node + '|' + s.vlan; if (!cache.has(k)) cache.set(k, flood(s)); return cache.get(k); };
    const walk = (seen, key) => { const out = []; for (let k = key; k; k = seen.get(k).prev) out.unshift({ node: seen.get(k).node, link: seen.get(k).link }); return out; };
    const wan = () => { if (!router || !router.up) return null; if (router.wan) return router.cut ? null : { node: router.id, out: 'wan' }; for (const r of portsOf.get(router.id) || []) { const p = nOf(peer(r)); if (p && p.kind === 'patch' && !p.cut && live(at.get(r))) return { link: at.get(r).id, node: p.id, out: p.street || 'wan' }; } return null; };

    /* ---------- addresses ---------- */
    const addr = new Map(), servedBy = (i) => { if (!router || !router.up) return null; const s = reach({ iface: i }); return w.cfg.nets.find((v) => s.has(router.id + '|' + v.id)) || null; };
    const taken = new Set(); const conf = (i) => w.cfg.host[i.id] || { mode: i.dhcp ? 'dhcp' : 'none' };
    for (const v of w.cfg.nets) taken.add(parse(v.ip));
    for (const i of w.ifaces) { const h = conf(i); if (h.mode === 'static') { addr.set(i.id, { ip: h.ip, prefix: h.prefix, gw: h.gw, from: 'static' }); taken.add(parse(h.ip)); } else if (h.mode === 'none') addr.set(i.id, { from: 'none' }); }
    const leases = {}, kept = new Map(); for (const i of w.ifaces) { const n = conf(i).mode === 'dhcp' && parse((w.leases || {})[i.id]); if (n && !kept.has(n)) { kept.set(n, i.id); leases[i.id] = fmt(n); } }
    for (const i of w.ifaces) {
      if (conf(i).mode !== 'dhcp') continue; const v = servedBy(i); let ip = null;
      if (v && v.dhcp) { const base = netOf(parse(v.ip), v.prefix), size = 2 ** (32 - v.prefix); const old = parse(leases[i.id]), free = (n) => !taken.has(n) && (!kept.has(n) || kept.get(n) === i.id); if (old && inNet(old, base, v.prefix) && old > base + 1 && old < base + size - 1 && !taken.has(old)) ip = old; for (const ok of [free, (n) => !taken.has(n)]) for (let o = size > 200 ? 100 : 2; ip == null && o < size - 1; o++) if (ok(base + o)) ip = base + o; }
      if (ip != null) { taken.add(ip); if (kept.has(ip) && kept.get(ip) !== i.id) delete leases[kept.get(ip)]; leases[i.id] = fmt(ip); addr.set(i.id, { ip: fmt(ip), prefix: v.prefix, gw: v.ip, from: 'dhcp', net: v.id }); }
      else { let h = 7; for (const ch of i.id) h = (h * 31 + ch.charCodeAt(0)) % 64000; addr.set(i.id, { ip: `169.254.${1 + (h >> 8)}.${1 + h % 250}`, prefix: 16, gw: '', from: 'self', why: !v ? 'cut' : v.dhcp ? 'full' : 'off', net: v && v.id }); }
    }
    const iface = (id) => w.ifaces.find((i) => i.id === id);
    /* which VLAN a device's port drops it into, found from the first live cable */
    function vlanOf(i) {
      if (i.air) { const r = (portsOf.get(i.air.ap) || [])[0]; if (!r || !live(at.get(r))) return null; const m = mode(peer(r)); return typeof m === 'number' ? m : null; }
      for (const r of i.ports || []) if (live(at.get(r))) { const m = mode(peer(r)); if (typeof m === 'number') return m; } return null;
    }

    /* ---------- why something fails ---------- */
    const nm = (i) => i.name, why = (code, text, fix, at) => ({ code, text, fix, at }), dim = (l) => why('nolight', l.dark, 'Clean its connectors, or run a new fibre.', { link: l.id });
    const off = (n, code) => { const tip = n.down && n.down(); return tip ? why(code, `${n.name} isn’t running.`, tip, { node: n.id }) : why(code, `${n.name} has no power.`, 'Check its power cords in the rack.', { node: n.id }); };
    function wiring(i) { // problems between a device and its first switch
      const n = node.get(i.node); if (n && !n.up) return off(n, 'off');
      if ('air' in i) {
        if (!i.air) return why('nosignal', `${nm(i)} can’t hear any access point well enough to join.`, 'Move an access point closer, raise its power, or add another one.', { iface: i.id });
        const ap = node.get(i.air.ap), r = (portsOf.get(ap.id) || [])[0]; if (!r) return why('apwire', `${nm(i)} is on ${ap.name}, but ${ap.name} isn’t plugged into a switch.`, `Run a cable from ${ap.name} to a copper switch port.`, { node: ap.id });
        const m = mode(peer(r)); if (m === 'trunk') return why('trunk', `The switch port for ${ap.name} is set to carry all networks, and the access point only understands one.`, 'Put that switch port in the Wi-Fi network.', { port: peer(r) });
        return null;
      }
      const rs = (i.ports || []).filter((r) => at.get(r)); if (!rs.length) return why('nocable', `${nm(i)} has no network cable.`, 'Run a cable from its network port to a switch.', { node: i.node });
      if (rs.every((r) => at.get(r).out)) return why('unplugged', `The network cable on ${nm(i)} is unplugged.`, 'Seat the connector again.', { link: at.get(rs[0]).id });
      if (rs.every((r) => at.get(r).out || at.get(r).dark)) return dim(at.get(rs.find((r) => at.get(r).dark)));
      const ok = rs.filter((r) => live(at.get(r))); if (!ok.length) { const s = nOf(peer(rs[0])); return off(s, 'swoff'); }
      if (!ok.some((r) => typeof mode(peer(r)) === 'number' || mode(peer(r)) === 'plain')) return why('trunk', `The switch port for ${nm(i)} is set to carry all networks. That is for cables between switches.`, 'Put the port in one network.', { port: peer(ok[0]) });
      return null;
    }
    const netName = (v) => { const n = net(v); return n ? n.name : 'network ' + v; };
    function backbone(i, v) { // the device is wired, but its VLAN does not get as far as the router
      const seen = reach({ iface: i }); if (router && !net(v) && seen.has(router.id + '|' + v)) return why('noroute', `${router.name} doesn’t serve the network that ${nm(i)}’s port is in.`, router.wan ? 'Put the port back in the Servers network, or add your own router for more networks.' : 'Put the port in one of your networks.', { port: (i.ports || []).filter((r) => at.get(r)).map(peer)[0], iface: i.id });
      const sw = [...seen.values()].map((s) => node.get(s.node)).filter((n) => n && n.kind === 'switch');
      for (const s of sw) for (const r of portsOf.get(s.id) || []) { const q = nOf(peer(r)); if (!bridge(q)) continue; if (live(at.get(r)) && [r, peer(r)].some((x) => mode(x) !== 'trunk')) return why('uplink', `The cable between ${s.name} and ${q.name} doesn’t carry the ${netName(v)} network.`, 'Set both ends of that cable to carry all networks.', { port: mode(r) !== 'trunk' ? r : peer(r) }); if (at.get(r).dark) return dim(at.get(r)); if (at.get(r).out) return why('unplugged', `The cable between ${s.name} and ${q.name} is unplugged.`, 'Seat the connector again.', { link: at.get(r).id }); }
      const s = sw[0]; return why('path', `${s ? s.name : nm(i)} has no cable to ${router ? router.name : 'the router'}.`, `Run a cable from ${s ? s.name : 'it'} to ${router ? router.name : 'the router'}.`, { node: s ? s.id : i.node });
    }
    const noRouter = () => !router ? why('norouter', 'There is no router in the rack, so separate networks can’t reach each other.', 'Mount a router and connect it to the switches.', {}) : off(router, 'off');

    /* One direction, one packet. */
    function send(from, dstIp, target) {
      const a = addr.get(from.id), w0 = wiring(from); if (w0) return { why: w0, path: [{ node: from.node }] };
      const fail = (y, path) => ({ why: y, path: path || [{ node: from.node }] });
      if (a.from === 'none') return fail(why('noaddr', `${nm(from)} has no address yet.`, 'Give it a fixed address, or set it to automatic.', { iface: from.id }));
      const seen = reach({ iface: from }), v = vlanOf(from);
      if (a.from === 'self') {
        if (a.why === 'cut') return fail(!router || !router.up ? noRouter() : backbone(from, v));
        return fail(why('nolease', `${nm(from)} asked for an address and nobody answered, so it made one up: ${a.ip}.`, a.why === 'off' ? `Turn on automatic addresses for the ${netName(a.net)} network, or give it a fixed one.` : `The ${netName(a.net)} network has no free addresses. Make it larger.`, { net: a.net }));
      }
      const own = parse(a.ip), dst = parse(dstIp), gw = parse(a.gw), bad = badHost(a.ip, a.prefix); if (bad) return fail(why('badip', `${nm(from)} has an address it can’t use. ${bad}`, 'Change its address.', { iface: from.id }));
      const owners = (ip, s) => { const o = w.ifaces.filter((i) => s.has('if:' + i.id) && parse((addr.get(i.id) || {}).ip) === ip).map((i) => ({ key: 'if:' + i.id, name: nm(i), iface: i })); if (router && router.up) for (const n of w.cfg.nets) if (parse(n.ip) === ip && s.has(router.id + '|' + n.id)) o.push({ key: router.id + '|' + n.id, name: router.name, vlan: n.id }); return o; };
      const mine = owners(own, seen); if (mine.length > 1) { const o = mine.find((m) => m.iface !== from); return fail(why('dup', `${nm(from)} and ${o.name} both use ${a.ip}. Replies go to whichever answered last.`, 'Give one of them a different address.', { iface: from.id })); }
      const inside = inNet(dst, own, a.prefix), hop = inside ? dst : gw;
      if (!inside && !a.gw) return fail(why('nogw', `${dstIp} is on another network, and ${nm(from)} has no gateway to send it through.`, `Set its gateway${v && net(v) ? ' to ' + net(v).ip : ''}.`, { iface: from.id }));
      if (!inside && (gw == null || !inNet(gw, own, a.prefix))) return fail(why('gwoutside', `The gateway ${a.gw} isn’t inside ${nm(from)}’s own network, ${fmt(netOf(own, a.prefix))}/${a.prefix}.`, `Set the gateway to the router’s address on the same network${v && net(v) ? ', ' + net(v).ip : ''}. If that is already right, check the address and its size.`, { iface: from.id }));
      const got = owners(hop, seen);
      if (got.length > 1) return fail(why('dup', `${got[0].name} and ${got[1].name} both use ${fmt(hop)}.`, 'Give one of them a different address.', { iface: (got.find((g) => g.iface) || {}).iface.id }));
      if (inside) {
        if (got.length) return { ok: 1, path: walk(seen, got[0].key) };
        if (target) {
          const t = wiring(target); if (t) return fail(t); const tv = vlanOf(target);
          if (v != null && tv != null && tv !== v) { const same = net(v) && inNet(own, parse(net(v).ip), net(v).prefix) && inNet(dst, parse(net(v).ip), net(v).prefix);
            if (same) { const r = (target.ports || []).find((x) => live(at.get(x))); return fail(why('vlan', `${nm(target)} has a ${netName(v)} address, but its switch port is in ${netName(tv)}.`, `Move that port to ${netName(v)}, or give ${nm(target)} a ${netName(tv)} address.`, { port: r && peer(r), iface: target.id })); }
            if (net(v) && inNet(own, parse(net(v).ip), net(v).prefix) && a.prefix < net(v).prefix) return fail(why('mask', `${nm(from)} uses /${a.prefix}, so it thinks ${dstIp} is next door and never asks the router.`, `Set its size to /${net(v).prefix}, like the rest of ${netName(v)}.`, { iface: from.id }));
            const r = (from.ports || []).find((x) => live(at.get(x))); return fail(why('vlan', `${nm(from)} is plugged into the ${netName(v)} network, but its address belongs somewhere else.`, `Move its switch port, or give it a ${netName(v)} address.`, { port: r && peer(r), iface: from.id }));
          }
          if (tv === v && v != null) return fail(backbone(router && seen.has(router.id + '|' + v) ? target : from, v));
        }
        return fail(why('noanswer', `Nobody on ${nm(from)}’s network answers to ${dstIp}.`, 'Check the address.', { iface: from.id }));
      }
      if (!router || !router.up) return fail(noRouter());
      const hopNet = got.length && got[0].vlan;
      if (!hopNet) {
        if (got.length) return fail(why('gwwrong', `${nm(from)}’s gateway ${a.gw} is ${got[0].name}, which isn’t a router.`, `Set the gateway to ${net(v) ? net(v).ip : 'the router'}.`, { iface: from.id }));
        if (v != null && !seen.has(router.id + '|' + v)) return fail(backbone(from, v));
        const home = w.cfg.nets.find((n) => parse(n.ip) === gw);
        if (home && home.id !== v) { const r = (from.ports || []).find((x) => live(at.get(x))); return fail(why('vlan', `${nm(from)} has a ${home.name} address, but its switch port is in ${netName(v)}.`, `Move that port to ${home.name}, or give it a ${netName(v)} address.`, { port: r && peer(r), iface: from.id })); }
        return fail(why('gwwrong', `Nothing answers at ${nm(from)}’s gateway, ${a.gw}.`, `Set the gateway to ${net(v) ? net(v).ip : 'the router'}.`, { iface: from.id }));
      }
      const first = walk(seen, got[0].key), out = route(dst, dstIp, target); out.path = first.concat((out.path || []).slice(1)); return out;
    }
    function route(dst, dstIp, target) { // from the router onwards
      const start = [{ node: router.id }];
      if (target === INTERNET) { const x = wan(); if (x) return { ok: 1, path: [...start, ...(x.link ? [{ node: x.node, link: x.link }] : []), { node: INTERNET, link: x.out }] }; if (router.cut || (portsOf.get(router.id) || []).some((r) => (nOf(peer(r)) || {}).cut && live(at.get(r)))) return { why: why('linecut', 'The line in the street is cut, so nothing gets in or out.', router.spare ? 'Connect the router to your second outside line too.' : 'The carrier is mending it. A second outside line would have taken over.', { node: router.id }), path: start }; const l = (portsOf.get(router.id) || []).filter((r) => (nOf(peer(r)) || {}).kind === 'patch').map((r) => at.get(r)).find((q) => q.dark); if (l) return { why: dim(l), path: start }; return { why: why('nowan', `${router.name} has no line to the outside.`, 'Run a fibre from the router to the carrier panel.', { node: router.id }), path: start }; }
      if (w.cfg.nets.some((n) => parse(n.ip) === dst)) return { ok: 1, path: start };
      const n = [...w.cfg.nets].sort((p, q) => q.prefix - p.prefix).find((x) => inNet(dst, parse(x.ip), x.prefix));
      if (!n) return { why: why('nonet', `${router.name} doesn’t know any network that contains ${dstIp}.`, target ? `Give ${nm(target)} an address inside one of your networks.` : 'Check the address.', target ? { iface: target.id } : {}), path: start };
      const seen = reach({ node: router.id, vlan: n.id }), o = w.ifaces.filter((i) => seen.has('if:' + i.id) && parse((addr.get(i.id) || {}).ip) === dst);
      if (o.length > 1) return { why: why('dup', `${nm(o[0])} and ${nm(o[1])} both use ${dstIp}. Replies go to whichever answered last.`, 'Give one of them a different address.', { iface: o[1].id }), path: start };
      if (o.length) return { ok: 1, path: walk(seen, 'if:' + o[0].id) };
      if (target) { const t = wiring(target); if (t) return { why: t, path: start }; const tv = vlanOf(target); if (tv != null && tv !== n.id) { const r = (target.ports || []).find((x) => live(at.get(x))); return { why: why('vlan', `${nm(target)} has a ${n.name} address, but its switch port is in ${netName(tv)}.`, `Move that port to ${n.name}, or give ${nm(target)} a ${netName(tv)} address.`, { port: r && peer(r), iface: target.id }), path: start }; } return { why: backbone(target, n.id), path: start }; }
      return { why: why('noanswer', `Nobody answers at ${dstIp}.`, 'Check the address.', {}), path: start };
    }
    /* One hop: delay in ms, chance a frame survives, and speed in Mb/s. keep is 0 when the hop is down. */
    function hop(link) {
      if (String(link).startsWith('wan')) { const x = wan(); return { ms: 9, keep: x && x.out === link ? 1 : 0, mbps: 10000 }; }
      if (String(link).startsWith('air:')) { const i = iface(link.slice(4)), a = i && i.air, ap = a && node.get(a.ap); return a && ap && ap.up ? { ms: 1.5 + 60 / Math.max(6, a.rate), keep: a.snr < 6 ? .6 : a.snr < 12 ? .9 : 1, mbps: a.rate } : { ms: 0, keep: 0, mbps: 0 }; }
      const l = w.links.find((x) => x.id === link); return { ms: .06, keep: !live(l) ? 0 : storm.links.has(link) ? .02 : l.bad ? .82 : 1, mbps: (l && l.mbps) || 1000 };
    }
    /* There and back. to is an iface id, 'router' or 'internet'. */
    const flooded = () => { const l = storm.ring, a = nOf(l.a).name, b = nOf(l.b).name; return why('storm', a === b ? `A cable runs from ${a} straight back into it. Messages meant for everyone go round forever and multiply, so nothing else gets through.` : `${a} and ${b} are part of a ring of cables. Messages meant for everyone go round it forever and multiply, so nothing else gets through.`, 'Pull one cable out of the ring, or turn on loop protection.', { link: l.id }); };
    const drowned = (path) => { const i = path.findIndex((p) => (p.link && storm.links.has(p.link)) || storm.nodes.has(p.node)); return i < 0 ? null : { ok: false, why: flooded(), path: path.slice(0, i + 1) }; };
    function ping(fromId, toId) {
      const from = iface(fromId); if (!from) return null; let out, back = null, target = null;
      if (storm.on && toId !== fromId && !wiring(from)) { const seen = reach({ iface: from }), k = [...seen.keys()].find((x) => storm.nodes.has(seen.get(x).node) && storm.links.has(seen.get(x).link)); if (k) return drowned(walk(seen, k)); }
      if (toId === INTERNET) out = send(from, '198.51.100.7', INTERNET);
      else if (toId === 'router') { const v = net(vlanOf(from)) || w.cfg.nets[0]; out = send(from, v.ip, null); }
      else {
        target = iface(toId); if (!target) return null; const t = addr.get(toId);
        if (target === from) return { ok: true, path: [{ node: from.node }], ms: .05, loss: 0 };
        if (t.from === 'none' || t.from === 'self') { const y = wiring(from) || wiring(target); out = { why: y || (addr.get(from.id).from === 'none' ? send(from, '10.255.255.1', null).why : send(target, '10.255.255.1', null).why), path: [{ node: from.node }] }; }
        else { out = send(from, t.ip, target); if (out.ok) { back = send(target, addr.get(from.id).ip, from); if (!back.ok) return { ok: false, reply: true, why: { ...back.why, text: `The message reached ${nm(target)}, but the answer never came back. ${back.why.text}` }, path: out.path }; } }
      }
      if (!out.ok) return { ok: false, why: out.why, path: out.path || [] };
      if (storm.on) { const d = drowned(out.path); if (d) return d; }
      let ms = .1, keep = 1; for (const p of out.path) if (p.link) { const h = hop(p.link); ms += h.ms; keep *= h.keep; }
      return { ok: true, path: out.path, ms, loss: 1 - keep };
    }
    /* The same journey in words, one line per stop: [{ node, link, text, why }]. from and to are iface ids, 'internet' or 'router'. */
    function tell({ from, to, path, why: bad, reply }) {
      const a = iface(from), b = iface(to), A = (a && addr.get(from)) || {}, B = (b && addr.get(to)) || {}, stops = [], last = path.length - 1, end = to === INTERNET ? 'the internet' : to === 'router' ? router.name : b ? nm(b) : 'it';
      const hopOf = (i) => path.slice(i + 1).find((p) => { const n = node.get(p.node); return !n || !['switch', 'ap'].includes(n.kind); }), called = (p) => (!p ? end : p.node === INTERNET ? 'the internet' : node.get(p.node).name), v = a && vlanOf(a), home = v != null && net(v);
      const lost = b && (!B.ip || B.from === 'self'), dest = to === INTERNET ? null : to === 'router' ? (net(v) || w.cfg.nets[0]).ip : B.ip, usable = A.ip && A.from !== 'self' && !badHost(A.ip, A.prefix), local = usable && dest && inNet(parse(dest), parse(A.ip), A.prefix), port = (i) => { const l = w.links.find((x) => x.id === path[i + 1].link), r = l && [l.a, l.b].find((x) => nOf(x).id === path[i].node), t = r && w.label && w.label(r); return t ? `, on ${t}` : ''; };
      const start = () => {
        if (!a) return `Someone on the internet wants something from ${end}. The message arrives over the street line.`;
        if (!usable) return `${nm(a)} wants to reach ${end}.`;
        const me = `${nm(a)} is ${A.ip}, on the network ${fmt(netOf(parse(A.ip), A.prefix))}/${A.prefix}.`; if (lost) return `${me} ${cap(end)} has no working address, so there is nowhere to send this.`; if (local) return `${me} ${cap(end)} is ${dest}, on that same network, so it needs no router.`;
        return `${me} ${dest ? `${cap(end)} is ${dest}, somewhere else` : 'The internet is somewhere else'}, ${A.gw ? `so the message goes to its gateway, ${A.gw}.` : 'and it has no gateway to hand the message to.'}`;
      };
      path.forEach((p, i) => {
        const n = node.get(p.node); let t; if (i === 0) t = start();
        else if (bad && i === last) t = bad.code === 'storm' ? `${n.name} is swamped. The same few messages race round and round.` : reply ? `The message arrived. Now ${called(p)} tries to answer.` : `The message gets as far as ${called(p)}.`;
        else if (i === last) t = to === INTERNET ? 'It is out of the building and on the internet. The answer comes back the same way.' : to === 'router' ? `${router.name} sees its own address on it and answers.` : `${end} sees its own address, ${B.ip}, and opens the message.`;
        else if (p.node === INTERNET) t = 'It is out on the internet.';
        else if (n.kind === 'ap') t = String(p.link).startsWith('air:') ? `${n.name} catches it from the air and puts it on its cable.` : `${n.name} sends it out by radio for ${called(path[i + 1])}.`;
        else if (n.kind === 'switch') t = `${n.name} doesn’t read addresses. It only remembers which port leads to ${called(hopOf(i))}${port(i)}.`;
        else if (n.kind === 'patch') t = !a && i < 3 ? `${n.name} joins the street line to your own cables.` : `${n.name} joins your cables to the line in the street.`;
        else if (to === INTERNET) t = `${n.name} knows no network of yours for this, so it uses the line outside. It swaps the private address ${A.ip} for its public one.`;
        else { const x = b && net(vlanOf(b)); t = `${n.name} reads the address, ${dest}. That belongs to ${x ? `the ${x.name} network` : 'one of your networks'}, so it sends it that way.`; }
        const l = p.link && hop(p.link); if (l && l.keep < 1 && l.keep > .1) t += ` About ${Math.round((1 - l.keep) * 100)}% of messages get lost on the way here.`; stops.push({ node: p.node, link: p.link, text: t });
      });
      /* Before sending anything a machine asks out loud who has the next address. Show that question reaching the switch when nobody answers it. */
      if (bad && last === 0 && a && !lost && !wiring(a) && A.from !== 'none' && !badHost(A.ip, A.prefix) && !['nogw', 'gwoutside'].includes(bad.code)) {
        const seen = reach({ iface: a }), k = [...seen.keys()].find((x) => { const n = node.get(seen.get(x).node); return n && bridge(n); }), ask = A.from === 'self' ? 'can give it an address' : `has ${local ? dest : A.gw}`;
        if (k) for (const p of walk(seen, k).slice(1)) { const n = node.get(p.node); stops.push({ node: p.node, link: p.link, text: n.kind === 'ap' ? `${n.name} passes the question on: who ${ask}?` : `${cap(nm(a))} first has to ask who ${ask}. ${n.name} copies that question to every port in ${home ? `the ${home.name} network` : 'its network'}.` }); }
      }
      if (bad && stops.length) stops[stops.length - 1].why = bad; return stops;
    }
    const vlanLinks = (l) => { const a = mode(l.a), b = mode(l.b); return a === 'trunk' || b === 'trunk' ? 'trunk' : typeof a === 'number' ? a : typeof b === 'number' ? b : null; };
    return { node, router, addr, ping, hop, mode, auto, vlanOf, vlanLinks, wiring, live, peer, linkAt: (r) => at.get(r), portsOf: (id) => portsOf.get(id) || [], wan, iface, net, storm, rings, standby, tell, leases };
  }
  return { parse, fmt, mask, netOf, castOf, inNet, cidr, badHost, build, INTERNET };
})();

if (typeof module !== 'undefined') module.exports = { NET };

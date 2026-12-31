class_name Net extends RefCounted
## Network rules: Ethernet with VLANs, IPv4, automatic addresses, routing, and firewalls that sit in a cable.
## Knows nothing about the game, so tests can build any network by hand. rules/parts/network.gd turns racks and
## cables into the world below. rules/wifi.gd holds the wireless half, rules/parts/traffic.gd moves real data.
##
## A port is a "node:port" text, or any other text when `owner` { ref: node id } says whose it is.
##
## world = {
##   nodes  [{ id, kind: switch|router|host|client|ap|patch|firewall, name, up,
##             vlan: the network its ports start in, wan: a router that is itself the outside line,
##             cut: the line in the street is broken, flood: it is full of rubbish, spare: another line is waiting,
##             pairs: [[ref of in, ref of out]], wrong: [in ports whose two cables are swapped], checks: Mb/s }]
##   links  [{ id, a: "node:port", b, bad, mbps, dark: a sentence when no light gets through, out: a plug is loose }]
##   ifaces [{ id, node, name, dhcp, ports: [refs], vlan: the network its switch ports follow }]
##          and for Wi-Fi devices air: { ap, snr, rate }, or {} when it hears nothing
##   nets [{ id, name, ip, prefix, dhcp }], port { ref: vlan or TRUNK }, host { iface: { mode, ip, prefix, gw } }
##   guard: false turns loop protection off,  router: id,  leases { iface: address handed out earlier }
##   down: Callable(node id) -> what to do about it when it is not running,  label: Callable(ref) -> what a port is called
## }

const TRUNK := -1 ## a port that carries every network, for cables between switches
const PLAIN := 0 ## a machine that knows nothing of VLANs, or a frame without a tag
const DROP := -2 ## the frame stops here
const INTERNET := "internet"
const ROUTER := "router"

# ---------- IPv4 ----------

## "10.0.10.1" as a number, or -1.
static func parse(s: String) -> int:
	var p := s.strip_edges().split(".")
	if p.size() != 4: return -1
	var out := 0
	for t in p:
		if t.length() < 1 or t.length() > 3 or not t.is_valid_int() or t[0] in ["-", "+"] or t.to_int() > 255: return -1
		out = (out << 8) | t.to_int()
	return out
static func fmt(n: int) -> String: return "%d.%d.%d.%d" % [(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255]
static func mask(p: int) -> int: return 0 if p <= 0 else (0xffffffff << (32 - p)) & 0xffffffff
static func net_of(n: int, p: int) -> int: return n & mask(p)
static func cast_of(n: int, p: int) -> int: return net_of(n, p) | (~mask(p) & 0xffffffff)
static func in_net(ip: int, base: int, p: int) -> bool: return net_of(ip, p) == net_of(base, p)
## "10.0.10.1/24" as { ip, prefix }, or {}.
static func cidr(s: String) -> Dictionary:
	var p := s.strip_edges().split("/")
	if p.size() != 2 or parse(p[0]) < 0 or not p[1].is_valid_int() or p[1].to_int() < 8 or p[1].to_int() > 30: return {}
	return { ip = fmt(parse(p[0])), prefix = p[1].to_int() }
## What is wrong with this address for a machine, or "".
static func bad_host(s: String, p: int) -> String:
	var n := parse(s)
	if n < 0: return "An address is four numbers from 0 to 255 with dots between, like 10.0.10.21."
	if (n >> 24) in [0, 127] or (n >> 24) >= 224: return "That range is reserved. Private networks use 10.x, 172.16 to 172.31, or 192.168.x."
	if n == net_of(n, p): return "%s is the name of the network itself. Use a higher number." % fmt(n)
	if n == cast_of(n, p): return "%s is the broadcast address, which reaches everyone at once. Use a lower number." % fmt(n)
	return ""

static func cap(s: String) -> String: return s.left(1).to_upper() + s.substr(1)
## Which box a port belongs to. A port block has an id of its own, so the world can say so in `owner`.
func node_id(ref: String) -> String: return _w.owner[ref] if _w.has("owner") and _w.owner.has(ref) else ref.get_slice(":", 0)
static func because(code: String, text: String, fix: String, at := {}) -> Dictionary: return { code = code, text = text, fix = fix, at = at }
## Lowest score first. Equal ones keep their order, which Array.sort_custom does not promise.
static func ordered(list: Array, score: Callable) -> Array:
	var rows := []
	for i in list.size(): rows.append([score.call(list[i]), i, list[i]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return rows.map(func(r: Array) -> Variant: return r[2])

# ---------- what is worked out ----------

var node := {} ## id -> node
var nets: Array = []
var router := {} ## the box that joins the networks, or {}
var links: Array = [] ## a cable, or a row of cables with firewalls in between, is one link here
var ifaces := {} ## id -> iface
var addr := {} ## iface -> { ip, prefix, gw, from: static|dhcp|self|none, why, net }
var leases := {}
var rings: Array = [] ## cables that close a ring
var _ends := {} ## cable -> its two ports
var storm := { on = false, links = {}, nodes = {}, ring = {} }

var _w: Dictionary
var _at := {} # port -> link
var _by_id := {} # cable -> link
var _ports_of := {} # node -> its ports that have a cable
var _iface_at := {} # port -> iface
var _held := {} # hops that loop protection keeps quiet
var _net := {} # id -> net
var _by_ip := {} # address -> [ifaces]
var _on_ap := {} # access point -> [ifaces]
var _reach := {}

func _init(world: Dictionary) -> void:
	_w = world
	for n: Dictionary in world.nodes: node[n.id] = n
	nets = world.nets
	for v: Dictionary in nets: _net[v.id] = v
	for i: Dictionary in world.ifaces:
		ifaces[i.id] = i
		for r: String in i.get("ports", []): _iface_at[r] = i
		if i.get("air"): _on_ap.get_or_add(i.air.ap, []).append(i)
	router = _find_router()
	_join_links()
	for l: Dictionary in links:
		for r: String in [l.a, l.b]:
			_at[r] = l
			_ports_of.get_or_add(node_id(r), []).append(r)
		for c: String in l.cables: _by_id[c] = l
	_find_rings()
	_hand_out()

func _find_router() -> Dictionary:
	if node.has(_w.get("router", "")): return node[_w.router]
	var all: Array = node.values().filter(func(n: Dictionary) -> bool: return n.kind == "router")
	for n: Dictionary in all: if n.up: return n
	return all[0] if all else {}

## A firewall is part of the cable: line to IN and OUT to router become one link, which remembers what it is made of.
func _join_links() -> void:
	var by := {}
	for l: Dictionary in _w.links:
		_ends[l.id] = [l.a, l.b]
		by[l.a] = l
		by[l.b] = l
	var wall := func(ref: String) -> bool: return node[node_id(ref)].kind == "firewall"
	var used := {}
	for first: Dictionary in _w.links:
		if used.has(first.id) or (wall.call(first.a) and wall.call(first.b)): continue
		var start: String = first.b if wall.call(first.a) else first.a
		var out := { id = first.id, a = start, b = "", cables = {}, row = [], out = false, why = {}, mbps = INF }
		var l := first
		var from := start
		while true:
			used[l.id] = true
			var to: String = l.b if l.a == from else l.a
			out.b = to
			out.cables[l.id] = { bad = l.get("bad", false), mbps = l.get("mbps", 1000) }
			out.mbps = minf(out.mbps, l.get("mbps", 1000))
			if l.get("out", false): out.out = true
			if l.get("dark", "") and not out.why: out.why = because("nolight", l.dark, "Clean its connectors, or run a new fibre.", { link = l.id })
			if not wall.call(to): break
			var f: Dictionary = node[node_id(to)]
			var pair: Array = []
			for p: Array in f.pairs: if to in p: pair = p
			var side := "" if not pair else String(pair[1] if pair[0] == to else pair[0])
			var next: Dictionary = by.get(side, {})
			if not out.why: out.why = _wall_why(f, pair, to, side, next)
			if not next or used.has(next.id): break
			out.mbps = minf(out.mbps, f.get("checks", INF))
			out.row.append({ node = f.id, before = l.id, after = next.id })
			from = side
			l = next
		links.append(out)

func _wall_why(f: Dictionary, pair: Array, here: String, side: String, next: Dictionary) -> Dictionary:
	if not pair: return because("fwhalf", "%s has no partner for that port." % f.name, "Use one of its IN and OUT pairs.", { node = f.id })
	if not f.up: return off(f, "fwoff", "%s isn’t running, so it lets nothing through." % f.name)
	if not next:
		return because("fwhalf", "The signal goes into %s and nothing comes out, because %s has no cable." % [f.name, _label(side)],
			"Run a cable from there to your router or switch." if side == pair[1] else "Plug the cable from the street in there.", { node = f.id, port = side })
	if pair[0] in f.get("wrong", []): return because("fwbackwards", "The street cable is in %s of %s, so it lets nothing through." % [_label(pair[1]), f.name], "Swap the two cables.", { node = f.id, port = here })
	return {}

func _label(ref: String) -> String:
	var t: String = _w.label.call(ref) if _w.has("label") else ""
	return t if t else ref.get_slice(":", 1)

# ---------- cables and ports ----------

func at(ref: String) -> Dictionary: return _at.get(ref, {})
func link(cable: String) -> Dictionary: return _by_id.get(cable, {})
func ports_of(id: String) -> Array: return _ports_of.get(id, [])
func iface(id: String) -> Dictionary: return ifaces.get(id, {})
func net(id: int) -> Dictionary: return _net.get(id, {})
func peer(ref: String) -> String:
	var l := at(ref)
	return "" if not l else l.b if l.a == ref else l.a
func _of(ref: String) -> Dictionary: return node.get(node_id(ref), {})
func bridge(n: Dictionary) -> bool: return not n.is_empty() and (n.kind == "switch" or n.kind == "router")
func live(l: Dictionary) -> bool: return not l.is_empty() and not l.out and not l.why and _of(l.a).up and _of(l.b).up
func up(n: Dictionary) -> bool: return not n.is_empty() and n.up

## What a port does when nobody set it: carry everything to another switch, or follow the machine behind it.
func auto(ref: String) -> int:
	var p := peer(ref)
	if p:
		var q := _of(p)
		if bridge(q): return TRUNK
		if q.kind == "ap": return q.vlan if q.get("vlan", 0) else 30
		if _iface_at.get(p, {}).get("vlan", 0): return _iface_at[p].vlan
	var v: int = _of(ref).get("vlan", 0)
	return v if v else 10
func mode(ref: String) -> int:
	if not bridge(_of(ref)): return PLAIN
	return _w.get("port", {}).get(ref, 0) if _w.get("port", {}).get(ref, 0) else auto(ref)

## Send one frame out of a port. Returns the network it is in on the far side, or DROP.
func cross(ref: String, vlan: int) -> int:
	if not live(at(ref)): return DROP
	return _tagged(mode(ref), mode(peer(ref)), vlan)
static func _tagged(m: int, q: int, vlan: int) -> int:
	var tag := 0
	if m == TRUNK: tag = vlan
	elif m != PLAIN and m != vlan: return DROP
	if q == PLAIN: return PLAIN if tag == 0 else DROP
	if q == TRUNK: return tag if tag else DROP
	return DROP if tag else q

# ---------- rings ----------

## Switches copy a broadcast out of every other port and nothing in the frame counts hops, so a ring of cables keeps
## it going forever. Grow a tree from the router over every bridge and network: cables left over close a ring.
## Loop protection holds those back. Without it, everything the ring touches floods.
func _find_rings() -> void:
	var vlans := { 10: true }
	for v: Dictionary in nets: vlans[v.id] = true
	for n: Dictionary in node.values(): if n.get("vlan", 0): vlans[n.vlan] = true
	for v: int in _w.get("port", {}).values(): if v > 0: vlans[v] = true
	var next := {}
	for l: Dictionary in links:
		if not live(l) or not bridge(_of(l.a)) or not bridge(_of(l.b)): continue
		var m := mode(l.a)
		var o := mode(l.b)
		for v: int in vlans:
			var q := _tagged(m, o, v)
			if q <= 0: continue
			var a := _key(node_id(l.a), v)
			var b := _key(node_id(l.b), q)
			next.get_or_add(a, []).append([b, l])
			if a != b: next.get_or_add(b, []).append([a, l])
	var guard: bool = _w.get("guard", true)
	var home: String = router.id if router else ""
	var seen := {}
	var used := {}
	var wet := {}
	for s: String in ordered(next.keys(), func(k: String) -> int: return 0 if home and k.begins_with(home + "|") else 1):
		if seen.has(s): continue
		seen[s] = true
		var all := [s]
		var ring := {}
		var i := 0
		while i < all.size():
			for step: Array in ordered(next[all[i]], func(x: Array) -> float: return -x[1].mbps):
				var k := _hop_key(step[1].id, all[i], step[0])
				if used.has(k): continue
				used[k] = true
				if not seen.has(step[0]):
					seen[step[0]] = true
					all.append(step[0])
					continue
				if not ring: ring = step[1]
				rings.append(step[1].id)
				if guard: _held[k] = true
			i += 1
		if ring and not guard:
			storm.on = true
			if not storm.ring: storm.ring = ring
			for k: String in all: wet[k] = true
	for k: String in wet:
		var id := k.get_slice("|", 0)
		storm.nodes[id] = true
		for r: String in ports_of(id):
			if cross(r, k.get_slice("|", 1).to_int()) == DROP: continue
			for c: String in at(r).cables: storm.links[c] = true
			for f: Dictionary in at(r).row: storm.nodes[f.node] = true

static func _key(id: String, vlan: int) -> String: return "%s|%d" % [id, vlan]
static func _hop_key(cable: String, a: String, b: String) -> String: return "%s>%s>%s" % ([cable, a, b] if a < b else [cable, b, a])

## A cable that carries nothing for now, because another way already does the job.
func standby(cable: String) -> bool:
	var l := link(cable)
	if not l or not _held: return false
	var mine := 0
	for k: String in _held: if k.begins_with(l.id + ">"): mine += 1
	var all := 0
	var vlans := { 10: true }
	for v: Dictionary in nets: vlans[v.id] = true
	for v: int in vlans: if cross(l.a, v) != DROP: all += 1
	return mine > 0 and mine >= all

# ---------- who hears a broadcast ----------

## Everything one broadcast reaches. Keys are "node|vlan" or "if:id", values say how it got there: [key before, cable, node].
func _flood(start: String, from: Dictionary) -> Dictionary:
	var seen := { start: ["", "", from.node if from else start.get_slice("|", 0)] }
	var todo := [start]
	var i := 0
	while i < todo.size():
		var k: String = todo[i]
		i += 1
		if k.begins_with("if:"): # machines never forward, so only the one that starts sends
			if i > 1: continue
			for r: String in from.get("ports", []):
				var v := cross(r, PLAIN)
				if v != DROP: _enter(seen, todo, peer(r), v, k, at(r).id)
			if from.get("air") and up(node.get(from.air.ap, {})): _put(seen, todo, _key(from.air.ap, PLAIN), k, "air:" + from.id, from.air.ap)
			continue
		var id := k.get_slice("|", 0)
		var vlan := k.get_slice("|", 1).to_int()
		for r: String in ports_of(id):
			var v := cross(r, vlan)
			if v == DROP: continue
			var l := at(r)
			if _held and _held.has(_hop_key(l.id, k, _key(node_id(peer(r)), v))): continue
			_enter(seen, todo, peer(r), v, k, l.id)
		if node[id].kind == "ap": for d: Dictionary in _on_ap.get(id, []): _put(seen, todo, "if:" + d.id, k, "air:" + d.id, d.node)
	return seen
func _enter(seen: Dictionary, todo: Array, ref: String, vlan: int, prev: String, cable: String) -> void:
	var n := _of(ref)
	if bridge(n) or n.kind == "ap": _put(seen, todo, _key(n.id, vlan), prev, cable, n.id)
	elif _iface_at.has(ref): _put(seen, todo, "if:" + _iface_at[ref].id, prev, cable, n.id)
func _put(seen: Dictionary, todo: Array, k: String, prev: String, cable: String, id: String) -> void:
	if seen.has(k): return
	seen[k] = [prev, cable, id]
	todo.append(k)

func _heard(i: Dictionary) -> Dictionary: return _cached("if:" + i.id, i)
func _heard_from(id: String, vlan: int) -> Dictionary: return _cached(_key(id, vlan), {})
func _cached(k: String, i: Dictionary) -> Dictionary:
	if not _reach.has(k): _reach[k] = _flood(k, i)
	return _reach[k]
func _walk(seen: Dictionary, key: String) -> Array:
	var out := []
	var k := key
	while k:
		out.push_front({ node = seen[k][2], link = seen[k][1] })
		k = seen[k][0]
	return out
func _at_router(seen: Dictionary, v: int) -> bool: return not router.is_empty() and seen.has(_key(router.id, v))

## The way out of the building: {} when there is none.
func wan() -> Dictionary:
	if not up(router): return {}
	if router.get("wan", false): return {} if router.get("cut", false) else { node = router.id, out = "wan:" + router.id, link = "" }
	var full := {} # a flooded line is the last choice
	for r: String in _outside():
		var n := _of(peer(r))
		if n.get("cut", false) or not live(at(r)): continue
		var out := { link = at(r).id, node = n.id, out = "wan:" + n.id }
		if not n.get("flood", false): return out
		if not full: full = out
	return full
func _outside() -> Array: return ports_of(router.id).filter(func(r: String) -> bool: return _of(peer(r)).kind == "patch")

# ---------- addresses ----------

func _conf(i: Dictionary) -> Dictionary: return _w.get("host", {}).get(i.id, { mode = "dhcp" if i.get("dhcp", false) else "none" })
func _hand_out() -> void:
	var taken := {}
	var kept := {}
	var old: Dictionary = _w.get("leases", {})
	for v: Dictionary in nets: taken[parse(v.ip)] = true
	for i: Dictionary in ifaces.values():
		var h := _conf(i)
		if h.mode == "static":
			addr[i.id] = { ip = h.ip, prefix = h.prefix, gw = h.gw, from = "static" }
			taken[parse(h.ip)] = true
		elif h.mode == "none": addr[i.id] = { ip = "", prefix = 0, gw = "", from = "none" }
		elif old.has(i.id):
			var n := parse(old[i.id])
			if n >= 0 and not kept.has(n):
				kept[n] = i.id
				leases[i.id] = fmt(n)
	for i: Dictionary in ifaces.values():
		if addr.has(i.id): continue
		var v := _served_by(i)
		var ip := _pick(i.id, v, taken, kept) if v and v.dhcp else -1
		if ip >= 0:
			taken[ip] = true
			if kept.has(ip) and kept[ip] != i.id: leases.erase(kept[ip])
			leases[i.id] = fmt(ip)
			addr[i.id] = { ip = fmt(ip), prefix = v.prefix, gw = v.ip, from = "dhcp", net = v.id }
			continue
		var h := 7
		for ch in String(i.id): h = (h * 31 + ch.unicode_at(0)) % 64000
		addr[i.id] = { ip = "169.254.%d.%d" % [1 + (h >> 8), 1 + h % 250], prefix = 16, gw = "", from = "self", why = "cut" if not v else "full" if v.dhcp else "off", net = v.get("id", 0) }
	for id: String in addr: if addr[id].ip: _by_ip.get_or_add(parse(addr[id].ip), []).append(ifaces[id])
func _served_by(i: Dictionary) -> Dictionary:
	if not up(router): return {}
	var s := _heard(i)
	for v: Dictionary in nets: if s.has(_key(router.id, v.id)): return v
	return {}
func _pick(id: String, v: Dictionary, taken: Dictionary, kept: Dictionary) -> int:
	var base := net_of(parse(v.ip), v.prefix)
	var size := 1 << (32 - int(v.prefix))
	var old := parse(leases.get(id, ""))
	if old > base + 1 and old < base + size - 1 and not taken.has(old): return old
	for fussy in [true, false]: # first an address nobody ever had, then one of a machine that is away
		for o in range(100 if size > 200 else 2, size - 1):
			var n := base + o
			if not taken.has(n) and (not fussy or not kept.has(n) or kept[n] == id): return n
	return -1

## The network a machine's switch port drops it into, found from its first working cable. 0 when there is none.
func vlan_of(i: Dictionary) -> int:
	if i.has("air"):
		if not i.air or not ports_of(i.air.ap) or not live(at(ports_of(i.air.ap)[0])): return 0
		return maxi(0, mode(peer(ports_of(i.air.ap)[0])))
	for r: String in i.get("ports", []): if live(at(r)) and mode(peer(r)) > 0: return mode(peer(r))
	return 0
func net_name(v: int) -> String: return net(v).name if net(v) else "network %d" % v
func _in(ip: int, v: Dictionary) -> bool: return in_net(ip, parse(v.ip), v.prefix)

# ---------- why something fails ----------

func off(n: Dictionary, code: String, text := "") -> Dictionary:
	var tip: String = _w.down.call(n.id) if _w.has("down") else ""
	if tip: return because(code, text if text else "%s isn’t running." % n.name, tip, { node = n.id })
	return because(code, text if text else "%s has no power." % n.name, "Check its power cords in the rack.", { node = n.id })
func _no_router() -> Dictionary:
	if not router: return because("norouter", "There is no router in the rack, so separate networks can’t reach each other.", "Mount a router and connect it to the switches.")
	return off(router, "off")

## Trouble between a machine and its first switch, or {}.
func wiring(i: Dictionary) -> Dictionary:
	var n: Dictionary = node.get(i.node, {})
	if n and not n.up: return off(n, "off")
	if i.has("air"):
		if not i.air: return because("nosignal", "%s can’t hear any access point well enough to join." % i.name, "Move an access point closer, raise its power, or add another one.", { iface = i.id })
		var ap: Dictionary = node[i.air.ap]
		if not ports_of(ap.id): return because("apwire", "%s is on %s, but %s isn’t plugged into a switch." % [i.name, ap.name, ap.name], "Run a cable from %s to a copper switch port." % ap.name, { node = ap.id })
		var r := peer(ports_of(ap.id)[0])
		if mode(r) == TRUNK: return because("trunk", "The switch port for %s is set to carry all networks, and the access point only understands one." % ap.name, "Put that switch port in the Wi-Fi network.", { port = r })
		return {}
	var rs: Array = i.get("ports", []).filter(func(r: String) -> bool: return _at.has(r))
	if not rs: return because("nocable", "%s has no network cable." % i.name, "Run a cable from its network port to a switch.", { node = i.node })
	if rs.all(func(r: String) -> bool: return at(r).out): return because("unplugged", "The network cable on %s is unplugged." % i.name, "Seat the connector again.", { link = at(rs[0]).id })
	if rs.all(func(r: String) -> bool: return at(r).out or at(r).why): for r: String in rs: if at(r).why: return at(r).why
	var good := rs.filter(func(r: String) -> bool: return live(at(r)))
	if not good: return off(_of(peer(rs[0])), "swoff")
	if good.all(func(r: String) -> bool: return mode(peer(r)) == TRUNK): return because("trunk", "The switch port for %s is set to carry all networks. That is for cables between switches." % i.name, "Put the port in one network.", { port = peer(good[0]) })
	return {}

## The machine is wired, but its network does not get as far as the router.
func _backbone(i: Dictionary, v: int) -> Dictionary:
	var seen := _heard(i)
	var plug := ""
	for r: String in i.get("ports", []): if not plug and _at.has(r): plug = peer(r)
	if router and not net(v) and _at_router(seen, v):
		return because("noroute", "%s doesn’t serve the network that %s’s port is in." % [router.name, i.name], "Put the port back in the Servers network, or add your own router for more networks." if router.get("wan", false) else "Put the port in one of your networks.", { port = plug, iface = i.id })
	var sw := {}
	for s: Array in seen.values(): if node.get(s[2], {}).get("kind", "") == "switch": sw[s[2]] = node[s[2]]
	for s: Dictionary in sw.values():
		for r: String in ports_of(s.id):
			var l := at(r)
			var q := _of(peer(r))
			if l.why and (bridge(q) or l.why.code.begins_with("fw")): return l.why
			if not bridge(q): continue
			if live(l): for x: String in [r, peer(r)]: if mode(x) != TRUNK: return because("uplink", "The cable between %s and %s doesn’t carry the %s network." % [s.name, q.name, net_name(v)], "Set both ends of that cable to carry all networks.", { port = x })
			if l.out: return because("unplugged", "The cable between %s and %s is unplugged." % [s.name, q.name], "Seat the connector again.", { link = l.id })
	var s: Dictionary = sw.values()[0] if sw else {}
	var goal: String = router.name if router else "the router"
	return because("path", "%s has no cable to %s." % [s.name if s else i.name, goal], "Run a cable from %s to %s." % [s.name if s else "it", goal], { node = s.id if s else i.node })

# ---------- sending ----------

func _fail(why: Dictionary, path: Array) -> Dictionary: return { ok = false, why = why, path = path }

## Everybody who answers to an address among those who heard: [{ key, name, iface or vlan }].
func _owners(ip: int, seen: Dictionary) -> Array:
	var out := []
	for i: Dictionary in _by_ip.get(ip, []): if seen.has("if:" + i.id): out.append({ key = "if:" + i.id, name = i.name, iface = i.id, vlan = 0 })
	if up(router): for n: Dictionary in nets: if parse(n.ip) == ip and seen.has(_key(router.id, n.id)): out.append({ key = _key(router.id, n.id), name = router.name, iface = "", vlan = n.id })
	return out
func _switch_port(i: Dictionary) -> String:
	for r: String in i.get("ports", []): if live(at(r)): return peer(r)
	return ""

## One direction, one packet.
func _send(from: Dictionary, dst_ip: String, target := {}, out_there := false) -> Dictionary:
	var here := [{ node = from.node, link = "" }]
	var a: Dictionary = addr[from.id]
	var w0 := wiring(from)
	if w0: return _fail(w0, here)
	if a.from == "none": return _fail(because("noaddr", "%s has no address yet." % from.name, "Give it a fixed address, or set it to automatic.", { iface = from.id }), here)
	var seen := _heard(from)
	var v := vlan_of(from)
	if a.from == "self":
		if a.why == "cut": return _fail(_no_router() if not up(router) else _backbone(from, v), here)
		return _fail(because("nolease", "%s asked for an address and nobody answered, so it made one up: %s." % [from.name, a.ip],
			"Turn on automatic addresses for the %s network, or give it a fixed one." % net_name(a.net) if a.why == "off" else "The %s network has no free addresses. Make it larger." % net_name(a.net), { net = a.net }), here)
	var own := parse(a.ip)
	var dst := parse(dst_ip)
	var gw := parse(a.gw)
	var bad := bad_host(a.ip, a.prefix)
	if bad: return _fail(because("badip", "%s has an address it can’t use. %s" % [from.name, bad], "Change its address.", { iface = from.id }), here)
	for m: Dictionary in _owners(own, seen):
		if m.iface != from.id: return _fail(because("dup", "%s and %s both use %s. Replies go to whichever answered last." % [from.name, m.name, a.ip], "Give one of them a different address.", { iface = from.id }), here)
	var inside := in_net(dst, own, a.prefix)
	var hop_ip := dst if inside else gw
	var mine := net(v)
	if not inside and not a.gw: return _fail(because("nogw", "%s is on another network, and %s has no gateway to send it through." % [dst_ip, from.name], "Set its gateway%s." % (" to " + mine.ip if mine else ""), { iface = from.id }), here)
	if not inside and (gw < 0 or not in_net(gw, own, a.prefix)):
		return _fail(because("gwoutside", "The gateway %s isn’t inside %s’s own network, %s/%d." % [a.gw, from.name, fmt(net_of(own, a.prefix)), a.prefix],
			"Set the gateway to the router’s address on the same network%s. If that is already right, check the address and its size." % (", " + mine.ip if mine else ""), { iface = from.id }), here)
	var got := _owners(hop_ip, seen)
	if got.size() > 1: return _fail(because("dup", "%s and %s both use %s." % [got[0].name, got[1].name, fmt(hop_ip)], "Give one of them a different address.", { iface = got[0].iface if got[0].iface else got[1].iface }), here)
	if inside:
		if got: return { ok = true, why = {}, path = _walk(seen, got[0].key) }
		if target:
			var t := wiring(target)
			if t: return _fail(t, here)
			var tv := vlan_of(target)
			if v and tv and tv != v:
				if mine and _in(own, mine) and _in(dst, mine):
					return _fail(because("vlan", "%s has a %s address, but its switch port is in %s." % [target.name, net_name(v), net_name(tv)], "Move that port to %s, or give %s a %s address." % [net_name(v), target.name, net_name(tv)], { port = _switch_port(target), iface = target.id }), here)
				if mine and _in(own, mine) and a.prefix < mine.prefix:
					return _fail(because("mask", "%s uses /%d, so it thinks %s is next door and never asks the router." % [from.name, a.prefix, dst_ip], "Set its size to /%d, like the rest of %s." % [mine.prefix, net_name(v)], { iface = from.id }), here)
				return _fail(because("vlan", "%s is plugged into the %s network, but its address belongs somewhere else." % [from.name, net_name(v)], "Move its switch port, or give it a %s address." % net_name(v), { port = _switch_port(from), iface = from.id }), here)
			if v and tv == v: return _fail(_backbone(target if _at_router(seen, v) else from, v), here)
		return _fail(because("noanswer", "Nobody on %s’s network answers to %s." % [from.name, dst_ip], "Check the address.", { iface = from.id }), here)
	if not up(router): return _fail(_no_router(), here)
	if not got or not got[0].vlan:
		var right: String = mine.ip if mine else "the router"
		if got: return _fail(because("gwwrong", "%s’s gateway %s is %s, which isn’t a router." % [from.name, a.gw, got[0].name], "Set the gateway to %s." % right, { iface = from.id }), here)
		if v and not _at_router(seen, v): return _fail(_backbone(from, v), here)
		for home: Dictionary in nets: if parse(home.ip) == gw and home.id != v:
			return _fail(because("vlan", "%s has a %s address, but its switch port is in %s." % [from.name, home.name, net_name(v)], "Move that port to %s, or give it a %s address." % [home.name, net_name(v)], { port = _switch_port(from), iface = from.id }), here)
		return _fail(because("gwwrong", "Nothing answers at %s’s gateway, %s." % [from.name, a.gw], "Set the gateway to %s." % right, { iface = from.id }), here)
	var out := _route(dst, dst_ip, target, out_there)
	out.path = _walk(seen, got[0].key) + out.path.slice(1)
	return out

## From the router onwards.
func _route(dst: int, dst_ip: String, target: Dictionary, out_there: bool) -> Dictionary:
	var here := [{ node = router.id, link = "" }]
	if out_there:
		var x := wan()
		if x: return { ok = true, why = {}, path = here + ([{ node = x.node, link = x.link }] if x.link else []) + [{ node = INTERNET, link = x.out }] }
		if router.get("cut", false) or (not router.get("wan", false) and _outside().any(func(r: String) -> bool: return _of(peer(r)).get("cut", false) and live(at(r)))):
			return _fail(because("linecut", "The line in the street is cut, so nothing gets in or out.", "Connect the router to your second outside line too." if router.get("spare", false) else "The carrier is mending it. A second outside line would have taken over.", { node = router.id }), here)
		for r: String in ports_of(router.id): if at(r).why and _of(peer(r)).kind in ["patch", "firewall"]: return _fail(at(r).why, here)
		return _fail(because("nowan", "%s has no line to the outside." % router.name, "Run a fibre from the router to the carrier panel.", { node = router.id }), here)
	var best := {}
	for n: Dictionary in nets:
		if parse(n.ip) == dst: return { ok = true, why = {}, path = here }
		if _in(dst, n) and (not best or n.prefix > best.prefix): best = n
	if not best: return _fail(because("nonet", "%s doesn’t know any network that contains %s." % [router.name, dst_ip], "Give %s an address inside one of your networks." % target.name if target else "Check the address.", { iface = target.id } if target else {}), here)
	var seen := _heard_from(router.id, best.id)
	var o: Array = _by_ip.get(dst, []).filter(func(i: Dictionary) -> bool: return seen.has("if:" + i.id))
	if o.size() > 1: return _fail(because("dup", "%s and %s both use %s. Replies go to whichever answered last." % [o[0].name, o[1].name, dst_ip], "Give one of them a different address.", { iface = o[1].id }), here)
	if o: return { ok = true, why = {}, path = _walk(seen, "if:" + o[0].id) }
	if target:
		var t := wiring(target)
		if t: return _fail(t, here)
		var tv := vlan_of(target)
		if tv and tv != best.id: return _fail(because("vlan", "%s has a %s address, but its switch port is in %s." % [target.name, best.name, net_name(tv)], "Move that port to %s, or give %s a %s address." % [best.name, target.name, net_name(tv)], { port = _switch_port(target), iface = target.id }), here)
		return _fail(_backbone(target, best.id), here)
	return _fail(because("noanswer", "Nobody answers at %s." % dst_ip, "Check the address."), here)

## One hop: delay in ms, chance that a frame survives, and speed in Mb/s. keep is 0 when the hop is down.
func hop(cable: String) -> Dictionary:
	if cable.begins_with("wan"):
		if node.get(cable.substr(4), {}).get("flood", false): return { ms = 400.0, keep = 0.75 if wan().get("out", "") == cable else 0.0, mbps = 20.0 }
		return { ms = 9.0, keep = 1.0 if wan().get("out", "") == cable else 0.0, mbps = 10000.0 }
	if cable.begins_with("air:"):
		var a: Dictionary = iface(cable.substr(4)).get("air", {})
		if not a or not up(node.get(a.ap, {})): return { ms = 0.0, keep = 0.0, mbps = 0.0 }
		return { ms = 1.5 + 60.0 / maxf(6.0, a.rate), keep = 0.6 if a.snr < 6 else 0.9 if a.snr < 12 else 1.0, mbps = float(a.rate) }
	var l := link(cable)
	if not live(l): return { ms = 0.06, keep = 0.0, mbps = 1000.0 }
	return { ms = 0.06, keep = 0.02 if storm.links.has(cable) else 0.82 if l.cables[cable].bad else 1.0, mbps = minf(l.cables[cable].mbps, l.mbps) }

func _flooded() -> Dictionary:
	var a: String = _of(storm.ring.a).name
	var b: String = _of(storm.ring.b).name
	var text := "%s and %s are part of a ring of cables. Messages meant for everyone go round it forever and multiply, so nothing else gets through." % [a, b]
	if a == b: text = "A cable runs from %s straight back into it. Messages meant for everyone go round forever and multiply, so nothing else gets through." % a
	return because("storm", text, "Pull one cable out of the ring, or turn on loop protection.", { link = storm.ring.id })
func _drowned(path: Array) -> Dictionary:
	for i in path.size(): if storm.links.has(path[i].link) or storm.nodes.has(path[i].node): return { ok = false, reply = false, why = _flooded(), path = path.slice(0, i + 1), ms = 0.0, loss = 1.0 }
	return {}

## There and back. `to` is an iface, ROUTER or INTERNET.
## { ok, path: [{ node, link }], ms, loss } or { ok = false, why: { code, text, fix, at }, path, reply: only the answer got lost }
func ping(from_id: String, to_id: String) -> Dictionary:
	var from := iface(from_id)
	if not from: return _gone()
	if storm.on and to_id != from_id and not wiring(from):
		var seen := _heard(from)
		for k: String in seen: if storm.nodes.has(seen[k][2]) and storm.links.has(seen[k][1]): return _drowned(_open(_walk(seen, k)))
	var out: Dictionary
	if to_id == INTERNET: out = _send(from, "198.51.100.7", {}, true)
	elif to_id == ROUTER: out = _send(from, (net(vlan_of(from)) if net(vlan_of(from)) else nets[0]).ip)
	else:
		var target := iface(to_id)
		if not target: return _gone()
		if to_id == from_id: return { ok = true, why = {}, reply = false, path = [{ node = from.node, link = "" }], ms = 0.05, loss = 0.0 }
		if addr[to_id].from in ["none", "self"]:
			var y := wiring(from)
			if not y: y = wiring(target)
			if not y: y = _send(from if addr[from_id].from == "none" else target, "10.255.255.1").why
			out = _fail(y, [{ node = from.node, link = "" }])
		else:
			out = _send(from, addr[to_id].ip, target)
			if out.ok:
				var back := _send(target, addr[from_id].ip, from)
				if not back.ok:
					var y: Dictionary = back.why.duplicate()
					y.text = "The message reached %s, but the answer never came back. %s" % [target.name, y.text]
					return { ok = false, reply = true, why = y, path = _open(out.path), ms = 0.0, loss = 1.0 }
	var path := _open(out.path)
	if out.ok:
		var no := _refused(path, from_id, to_id)
		if no: return no
	if not out.ok: return { ok = false, reply = false, why = out.why, path = path, ms = 0.0, loss = 1.0 }
	if storm.on:
		var d := _drowned(path)
		if d: return d
	var ms := 0.1
	var keep := 1.0
	for p: Dictionary in path:
		if not p.link: continue
		var h := hop(p.link)
		ms += h.ms
		keep *= h.keep
	return { ok = true, why = {}, reply = false, path = path, ms = ms, loss = 1.0 - keep }
func _gone() -> Dictionary: return { ok = false, reply = false, why = because("gone", "That device is no longer there.", ""), path = [], ms = 0.0, loss = 1.0 }

## Does an own rule of this firewall stop visitors to (way "in") or messages from (way "out") this machine? The first that fits counts.
func refuses(wall: String, way: String, id: String) -> bool:
	for r: Dictionary in node.get(wall, {}).get("rules", []):
		if r.way == way and (r.who == "" or r.who == id or r.who == "net:%d" % vlan_of(iface(id))): return not r.let
	return false
func _refused(path: Array, from_id: String, to_id: String) -> Dictionary: # what comes in at IN is a visitor, the other way goes out
	for i in range(1, path.size()):
		var n: Dictionary = node.get(path[i].node, {})
		if n.get("kind", "") != "firewall" or not n.get("rules"): continue
		var l := hop_cable(path[i].link)
		var in_: bool = n.pairs.any(func(p: Array) -> bool: return p[0] in l)
		if refuses(n.id, "in" if in_ else "out", to_id if in_ else from_id):
			var who: String = iface(to_id if in_ else from_id).get("name", "it")
			return { ok = false, reply = false, path = path.slice(0, i + 1), ms = 0.0, loss = 1.0,
				why = because("ownrule", "%s stops it. Your own rule there lets no visitors in to %s." % [n.name, who] if in_ else "%s stops it. Your own rule there keeps %s inside." % [n.name, who], "Change that rule if you did not mean this.", { node = n.id }) }
	return {}
## The two ports of a cable, also of one between a firewall and something else.
func hop_cable(id: String) -> Array: return _ends.get(id, [])

## Put the firewalls back into a path: one step for each box and cable.
func _open(path: Array) -> Array:
	var out := []
	for i in path.size():
		var p: Dictionary = path[i]
		var l := link(p.link)
		if not l or not l.row: out.append(p); continue
		if node_id(l.a) == path[i - 1].node:
			for f: Dictionary in l.row: out.append({ node = f.node, link = f.before })
			out.append({ node = p.node, link = l.row[-1].after })
		else:
			for j in range(l.row.size() - 1, -1, -1): out.append({ node = l.row[j].node, link = l.row[j].after })
			out.append({ node = p.node, link = l.row[0].before })
	return out

# ---------- the same journey in words ----------

## One line per stop: [{ node, link, text, why }]. `trip` is what ping gave. from and to are ifaces, INTERNET or ROUTER.
func tell(from: String, to: String, trip: Dictionary) -> Array:
	var path: Array = trip.path
	var bad: Dictionary = trip.get("why", {})
	var a := iface(from)
	var b := iface(to)
	var mine: Dictionary = addr.get(from, { ip = "", from = "none", prefix = 0, gw = "" })
	var yours: Dictionary = addr.get(to, { ip = "", from = "none", prefix = 0, gw = "" })
	var goal: String = "the internet" if to == INTERNET else router.get("name", "the router") if to == ROUTER else b.get("name", "it")
	var v := vlan_of(a) if a else 0
	var lost: bool = not b.is_empty() and yours.from in ["none", "self"]
	var dest: String = "" if to == INTERNET else (net(v) if net(v) else nets[0]).ip if to == ROUTER else yours.ip
	var usable: bool = mine.from in ["static", "dhcp"] and not bad_host(mine.ip, mine.prefix)
	var local: bool = usable and dest != "" and in_net(parse(dest), parse(mine.ip), mine.prefix)
	var stops := []
	var last := path.size() - 1
	for i in path.size():
		var p: Dictionary = path[i]
		var n: Dictionary = node.get(p.node, {})
		var t := ""
		if i == 0: t = _tell_start(a, mine, goal, dest, usable, lost, local)
		elif bad and i == last:
			if bad.code == "storm": t = "%s is swamped. The same few messages race round and round." % n.name
			elif trip.get("reply", false): t = "The message arrived. Now %s tries to answer." % _called(p, goal)
			else: t = "The message gets as far as %s." % _called(p, goal)
		elif i == last:
			if to == INTERNET: t = "It is out of the building and on the internet. The answer comes back the same way."
			elif to == ROUTER: t = "%s sees its own address on it and answers." % router.name
			else: t = "%s sees its own address, %s, and opens the message." % [goal, yours.ip]
		elif p.node == INTERNET: t = "It is out on the internet."
		else: match n.kind:
			"ap": t = "%s catches it from the air and puts it on its cable." % n.name if p.link.begins_with("air:") else "%s sends it out by radio for %s." % [n.name, _called(path[i + 1], goal)]
			"switch":
				var next := {}
				for q: Dictionary in path.slice(i + 1): if not next and node.get(q.node, {}).get("kind", "") not in ["switch", "ap", "firewall"]: next = q
				t = "%s doesn’t read addresses. It only remembers which port leads to %s%s." % [n.name, _called(next, goal), _on_port(p.node, path[i + 1].link)]
			"firewall": t = "%s looks inside. %s" % [n.name, "Your own machine sent this, so it goes on, and the answer may come back." if a else "This one was asked for, so it goes on."]
			"patch": t = "%s joins the street line to your own cables." % n.name if not a and i < 3 else "%s joins your cables to the line in the street." % n.name
			_:
				if to == INTERNET: t = "%s knows no network of yours for this, so it uses the line outside. It swaps the private address %s for its public one." % [n.name, mine.ip]
				else:
					var x := net(vlan_of(b)) if b else {}
					t = "%s reads the address, %s. That belongs to %s, so it sends it that way." % [n.name, dest, "the %s network" % x.name if x else "one of your networks"]
		if p.link:
			var keep: float = hop(p.link).keep
			if keep < 1.0 and keep > 0.1: t += " About %d%% of messages get lost on the way here." % roundi((1.0 - keep) * 100)
		stops.append({ node = p.node, link = p.link, text = t, why = {} })
	# Before sending anything a machine asks out loud who has the next address. Show that question reaching the switch when nobody answers it.
	if bad and last == 0 and a and not lost and not wiring(a) and mine.from != "none" and not bad_host(mine.ip, mine.prefix) and bad.code not in ["nogw", "gwoutside"]:
		var seen := _heard(a)
		var ask: String = "can give it an address" if mine.from == "self" else "has " + (dest if local else mine.gw)
		for k: String in seen:
			if not bridge(node.get(seen[k][2], {})): continue
			for p: Dictionary in _open(_walk(seen, k)).slice(1):
				var n: Dictionary = node[p.node]
				var t := "%s passes the question on: who %s?" % [n.name, ask]
				if bridge(n): t = "%s first has to ask who %s. %s copies that question to every port in %s." % [cap(a.name), ask, n.name, "the %s network" % net(v).name if net(v) else "its network"]
				stops.append({ node = p.node, link = p.link, text = t, why = {} })
			break
	if bad and stops: stops[-1].why = bad
	return stops

func _called(p: Dictionary, goal: String) -> String:
	if not p: return goal
	return "the internet" if p.node == INTERNET else node[p.node].name
func _on_port(id: String, cable: String) -> String:
	var l := link(cable)
	if not l or not _w.has("label"): return ""
	var t: String = _w.label.call(l.a if node_id(l.a) == id else l.b)
	return ", on " + t if t else ""
func _tell_start(a: Dictionary, mine: Dictionary, goal: String, dest: String, usable: bool, lost: bool, local: bool) -> String:
	if not a: return "Someone on the internet wants something from %s. The message arrives over the street line." % goal
	if not usable: return "%s wants to reach %s." % [a.name, goal]
	var me := "%s is %s, on the network %s/%d." % [a.name, mine.ip, fmt(net_of(parse(mine.ip), mine.prefix)), mine.prefix]
	if lost: return "%s %s has no working address, so there is nowhere to send this." % [me, cap(goal)]
	if local: return "%s %s is %s, on that same network, so it needs no router." % [me, cap(goal), dest]
	return "%s %s, %s" % [me, "%s is %s, somewhere else" % [cap(goal), dest] if dest else "The internet is somewhere else", "so the message goes to its gateway, %s." % mine.gw if mine.gw else "and it has no gateway to hand the message to."]

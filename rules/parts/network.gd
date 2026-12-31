class_name NetworkPart extends Part
## The network inside the game: turns racks, cables and settings into the world rules/net.gd reasons about, answers what
## is online and why not, and keeps the player's settings. Also: which machines are open to the street.
##   patching.gd  which port a careful technician would pick
##   wireless.gd  access points, people with phones, radio
##   firewall.gd  the boxes, and hackers.gd who they keep out
## Without a router of the player's own, the carrier's box runs one simple network, so a first server just works.

const NETS := [
	{ id = 10, name = "Servers", ip = "10.0.10.1", prefix = 24, dhcp = true },
	{ id = 20, name = "Management", ip = "10.0.20.1", prefix = 24, dhcp = true },
	{ id = 30, name = "Wi-Fi", ip = "10.0.30.1", prefix = 24, dhcp = true },
]
const MOST := 20 ## networks one router can handle
const ATTACKS := ["breakin", "flood", "clever"]

## The short reason on a machine that is not online.
const SHORT := {
	nolight = "A fibre on its way out gets no light", swoff = "Its switch is not running", apwire = "Its access point has no cable", trunk = "Its switch port is set for switches only",
	uplink = "The cable to the router leaves its network out", path = "Its switch has no way out yet", norouter = "There is no router", off = "The router is not running",
	noaddr = "Needs an address", nolease = "Nobody gave it an address", badip = "Its address cannot be used", dup = "Another machine has the same address", nogw = "Needs a gateway address",
	gwoutside = "Its gateway is wrong", gwwrong = "Its gateway is wrong", mask = "Its network size is wrong", vlan = "Its switch port is in the wrong network", linecut = "The line in the street is cut",
	nowan = "The router has no line to the carrier", noroute = "Its switch port is in a network nobody serves", unplugged = "Its network cable is loose", storm = "A ring of cables is flooding the network",
	fwoff = "A firewall on the way is not running", fwhalf = "A firewall on the way misses a cable", fwbackwards = "The cables of a firewall are swapped", portoff = "A port on the way is switched off",
}

var _seen := -1

func order() -> int: return 20

func rules() -> Dictionary:
	return {
		manual_addresses = false, ## true: a new machine has no address until the player gives it one
		line_hours = 24.0, ## how long the carrier needs to mend a line in the street
	}

func fresh() -> Dictionary:
	return {
		online = {}, been = {}, ## who is online, and who ever was
		nets = NETS.duplicate(true),
		port = {}, ## switch port -> the network it is in, or Net.TRUNK. Without an entry it decides for itself
		host = {}, ## machine -> { mode: "dhcp" }, or { mode: "static", ip, prefix, gw }. "d3.m" is the management port of d3
		lan = {}, ## machine -> the network it lives in. Its switch ports follow
		guard = true, ## loop protection
		cut = {}, ## outside line -> hours until it is mended
		leases = {}, ## addresses handed out, kept while a machine is away
	}

func kinds() -> Dictionary:
	var cord := func(id: String, x: float, label: String) -> Dictionary: return { id = id, type = "c14", x = x, y = 12.0, label = label }
	return {
		router = {
			name = "Router", about = "Joins separate networks and hands out addresses. It goes between the outside line and your switches.",
			sort = "network", price = 2100, idle = 60.0, max = 95.0, kg = 6.0, passes = "network", routes = true,
			ports = [cord.call("psu1", 34.0, "power supply 1"), cord.call("psu2", 112.0, "power supply 2"), { id = "wan", type = "sfp", x = 186.0, y = 17.0, label = "outside line" }, { id = "wan2", type = "sfp", x = 205.0, y = 17.0, label = "second outside line" }]
				+ Catalog.row(4, "lan", "sfp", 232, 17, 20, "fibre port") + Catalog.row(4, "cu", "rj45", 326, 16, 17, "copper port"),
		},
		line2 = {
			name = "Second line", about = "Another company’s fibre, which comes into the building on the other side. With both lines in your router, one can be cut and nobody notices.",
			price = 2600, kg = 2.0, source = "network", needs_router = true, ports = Catalog.row(2, "line", "lc", 60, 17, 34, "line"),
		},
		poe = {
			name = "PoE switch", about = "Sixteen copper ports that also carry power, for access points and other things without a power cord. Its ports start in the Management network.",
			sort = "network", lock = "kind:poe", price = 780, idle = 32.0, max = 48.0, kg = 4.0, passes = "network", feeds = 124.0, starts_in = 20,
			ports = [cord.call("psu1", 34.0, "power inlet")] + Catalog.two_rows(16, "p", "rj45", 92, 17, "PoE port") + Catalog.two_rows(4, "up", "sfp", 326, 18, "fibre port"),
		},
	}

func begin() -> void:
	game.faults.add("line", _cut, _mend)
	var story := game.part("story")
	if story: story.explain("network", _story)

func loaded() -> void:
	_seen = -1
	var good := func(v: Variant) -> bool: return v is Dictionary and v.get("id") is int and v.id > 0 and v.get("name") is String and v.get("ip") is String and v.get("prefix") is int and v.prefix >= 8 and v.prefix <= 30 and v.get("dhcp") is bool and Net.bad_host(v.ip, v.prefix) == ""
	data.nets = data.nets.filter(good).slice(0, MOST)
	if not data.nets.any(func(v: Dictionary) -> bool: return v.id == 10): data.nets = NETS.duplicate(true)
	for k in data.host.keys():
		var h: Variant = data.host[k]
		if not (k is String and h is Dictionary and (h.get("mode") in ["dhcp", "none"] or (h.get("mode") == "static" and h.get("ip") is String and h.get("prefix") is int and h.get("gw") is String))): data.host.erase(k)
	for d: Dictionary in [data.port, data.lan]: for k in d.keys(): if not (k is String and d[k] is int): d.erase(k)
	for k in data.cut.keys(): if not (k is String and data.cut[k] is float and is_finite(data.cut[k])): data.cut.erase(k)
	for k in data.leases.keys(): if not (k is String and data.leases[k] is String): data.leases.erase(k)

## Taking back a cable does not mend the street, and nobody forgets their address.
func undone(was: Dictionary) -> void:
	for k in ["cut", "leases", "online", "been"]: data[k] = was[k]
	_keep_faults("line", data.cut.keys())

## The list of faults went back in time with the undo: put ours right.
func _keep_faults(name: String, targets: Array) -> void:
	var active: Dictionary = game.faults.data.active
	for k: String in active.keys(): if active[k].name == name and active[k].target not in targets: active.erase(k)
	for t: String in targets: active.get_or_add("%s %s" % [name, t], { name = name, target = t, since = game.state.hours })

## Tells everyone when a machine goes on or off line: "online" { device, first } and "offline" { device }.
func tick(hours: float, _seconds: float) -> void:
	for id: String in data.cut.keys():
		data.cut[id] -= hours
		if data.cut[id] <= 0.0 or not game.device(id): game.faults.stop("line", id)
	if game.revision == _seen: return
	_seen = game.revision
	data.leases = net().leases
	var now := {}
	for d: Dictionary in game.devices(): if not game.gear.is_strip(d) and online(d): now[d.id] = true
	var was: Dictionary = data.online
	data.online = now
	for id: String in was: if not now.has(id): game.happened.emit("offline", { device = id })
	for id: String in now:
		if was.has(id): continue
		var first: bool = not data.been.has(id)
		data.been[id] = true
		game.happened.emit("online", { device = id, first = first })

# ---------- finding things ----------

static func carries(p: Dictionary) -> bool: return p.type not in ["c13", "c14", "c19", "c20"] and p.get("role", "") != "power" ## a port for signals
static func manages(p: Dictionary) -> bool: return p.id == "mgmt" or p.get("role", "") == "manage"
## The network ports of a machine as refs, without its management port.
func ports(d: Dictionary) -> Array: return game.kind(d).ports.filter(func(p: Dictionary) -> bool: return carries(p) and not manages(p)).map(func(p: Dictionary) -> String: return game.gear.ref_of(d, p))
func manage_port(d: Dictionary) -> String:
	for p: Dictionary in game.kind(d).ports: if carries(p) and manages(p): return game.gear.ref_of(d, p)
	return ""
func is_line(d: Dictionary) -> bool: return game.kind(d).source == "network"
func is_wall(d: Dictionary) -> bool: return game.kind(d).passes == "pairs"
func routes(d: Dictionary) -> bool: return game.kind(d).get("routes", false)
func is_wan(ref: String) -> bool: return ref.get_slice(":", 1).begins_with("wan")
func placed(d: Dictionary) -> bool: return d.rack != "" or d.has("floor")
func racked(test: Callable) -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return d.rack != "" and test.call(d))
## The outside lines: [{ id, name, cut, hours, used }]
func lines() -> Array:
	var used: String = net().wan().get("node", "")
	return racked(is_line).map(func(d: Dictionary) -> Dictionary: return { id = d.id, name = d.name, cut = data.cut.has(d.id), hours = data.cut.get(d.id, 0.0), used = d.id == used })
## The pairs of a firewall as refs: [[in, out], …]
func pairs(d: Dictionary) -> Array:
	return game.remember("pairs " + d.id, func() -> Array:
		var by := game.gear.ports_of(d)
		return game.kind(d).pairs.map(func(p: Array) -> Array: return [game.gear.ref_of(d, by[p[0]]), game.gear.ref_of(d, by[p[1]])]))
func _partner(d: Dictionary, ref: String) -> String:
	for p: Array in pairs(d): if ref in p: return p[1] if p[0] == ref else p[0]
	return ""
## The port at the other end of a cable, looking straight through firewalls. "" when it ends nowhere.
func beyond(ref: String) -> String:
	var to := game.gear.far_end(ref)
	for i in 50:
		if not to or not is_wall(game.gear.owner(to)): return to
		var side := _partner(game.gear.owner(to), to)
		to = game.gear.far_end(side) if side else ""
	return ""
## The machines a machine is cabled to, looking straight through firewalls.
func linked(d: Dictionary) -> Array:
	var out := []
	for ref: String in ports(d):
		var to := beyond(ref)
		if to and game.gear.owner(to) not in out: out.append(game.gear.owner(to))
	return out

# ---------- the world rules/net.gd sees ----------

func net() -> Net: return game.remember("net", func() -> Net: return Net.new(_world()))

## Who routes: your own router if it is cabled to an outside line or nothing else is. Otherwise the carrier's box.
func charge() -> Dictionary:
	return game.remember("charge", func() -> Dictionary:
		var own := racked(routes)
		var up := own.filter(func(d: Dictionary) -> bool: return linked(d).any(is_line))
		var panels := racked(func(d: Dictionary) -> bool: return is_line(d) and not game.kind(d).get("needs_router", false))
		var list: Array = up if up else own if own and not panels.any(func(p: Dictionary) -> bool: return not linked(p).is_empty()) else panels if panels else own
		for d: Dictionary in list: if game.power.running(d): return d
		return list[0] if list else {})
## Does the carrier's box run one plain network for everybody?
func managed() -> bool: return not charge().is_empty() and is_line(charge())
func nets() -> Array: return data.nets.filter(func(v: Dictionary) -> bool: return v.id == 10) if managed() else data.nets
func network(id: int) -> Dictionary:
	for v: Dictionary in data.nets: if v.id == id: return v
	return {}

func _world() -> Dictionary:
	var boss := charge()
	var one := managed()
	var nodes := []
	var ifaces := []
	var owner := {}
	var air: Dictionary = _air()
	var wrong := _swapped()
	for d: Dictionary in game.devices():
		if game.gear.is_strip(d) or not placed(d): continue
		var k := game.kind(d)
		var up: bool = game.power.running(d) or k.fixed
		var n := { id = d.id, name = d.name, up = up, kind = "", vlan = 0 }
		var mine := ports(d)
		if is_line(d):
			var routing: bool = d.id == boss.get("id", "")
			n.merge({ kind = "router" if routing else "patch", up = true, wan = routing, vlan = 10, cut = data.cut.has(d.id), flood = _flooded(d.id) }, true)
		elif is_wall(d): n.merge({ kind = "firewall", pairs = pairs(d), wrong = wrong, checks = k.get("checks", 1.0) * 1000.0, rules = game.part("firewall").rules_of(d.id) }, true)
		elif k.passes == "network":
			n.kind = "router" if routes(d) else "switch"
			n.vlan = 10 if one else k.get("starts_in", 10)
			if routes(d): n.spare = racked(is_line).any(func(x: Dictionary) -> bool: return not data.cut.has(x.id) and x not in linked(d))
		elif k.get("radio", false): n.merge({ kind = "ap", vlan = 10 if one else 30 }, true)
		elif mine or manage_port(d):
			n.kind = "host"
			var lan: int = data.lan.get(d.id, 0)
			if mine: ifaces.append({ id = d.id, node = d.id, name = d.name, dhcp = not game.rules.manual_addresses, vlan = 0 if one or not network(lan) else lan, ports = mine })
			var m := manage_port(d)
			if m:
				ifaces.append({ id = d.id + ".m", node = d.id, name = d.name + " management", dhcp = true, ports = [m] })
				mine = mine + [m]
		else: continue
		for ref: String in mine: owner[ref] = d.id
		nodes.append(n)
	for id: String in air:
		var c: Dictionary = game.part("wireless").data.clients[id]
		nodes.append({ id = id, kind = "client", name = c.name, up = true, vlan = 0 })
		ifaces.append({ id = id, node = id, name = c.name, dhcp = true, ports = [], air = air[id] })
	var links := []
	for c: Dictionary in game.cables(): if owner.has(c.a) and owner.has(c.b):
		links.append({ id = c.id, a = c.a, b = c.b, dark = dark(c), bad = c.spec.get("dirt", 0) > 0, mbps = _speed(c) })
	var port: Dictionary = data.port.duplicate()
	for ref: String in owner: # a port in a block keeps its own setting
		var v: Variant = game.gear.port(ref).get("network", 0)
		if v is int and v != 0: port[ref] = v
	for ref: String in port.keys(): if port[ref] != Net.TRUNK and not network(port[ref]): port.erase(ref)
	return { nodes = nodes, links = links, ifaces = ifaces, owner = owner, router = boss.get("id", ""), nets = nets(), port = port, host = data.host, guard = data.guard, leases = data.leases, down = _tip, label = _label }

func _air() -> Dictionary: return game.part("wireless").air() if game.part("wireless") else {}
func _flooded(line: String) -> bool: return game.part("hackers") != null and game.part("hackers").flooded(line)
## Mb/s: the slowest of the cable and the ports at its ends.
func _speed(c: Dictionary) -> float:
	var out := minf(game.wiring.rating(c).speed, game.wiring.wire_speed(c)) * 1000.0
	for ref: String in [c.a, c.b]:
		var s: Variant = game.gear.port(ref).get("speed", 0.0)
		if (s is float or s is int) and s > 0: out = minf(out, s * 1000.0)
	return out
func _label(ref: String) -> String: return game.gear.port(ref).get("label", "")
func _tip(id: String) -> String:
	var t := needs(game.device(id)) if game.device(id) else ""
	match t:
		"": return ""
		"Ready to switch on": return "Switch it on."
		"Starting up": return "It is still starting up. Give it a moment."
	return t + "."

## Why no signal gets through this cable, or "".
func dark(c: Dictionary) -> String:
	if c.spec.get("dirt", 0) >= 2: return "The fibre between %s and %s gets no light. Its end is dirty." % [game.gear.owner(c.a).name, game.gear.owner(c.b).name]
	for ref: String in [c.a, c.b]: if game.gear.port(ref).get("on") == false: return "%s of %s is switched off." % [Net.cap(_label(ref)), game.gear.owner(ref).name]
	if game.wiring.wire_speed(c) == 0.0: return "The wires of the cable between %s and %s are in the wrong order." % [game.gear.owner(c.a).name, game.gear.owner(c.b).name]
	return ""

# ---------- the questions the rest of the game asks ----------

## There and back: { ok, path: [{ node, link }], ms, loss }, or { ok = false, why: { code, text, fix, at }, path }.
## From a machine, "d3.m" for its management port, or somebody with a phone. To another one, Net.ROUTER or Net.INTERNET.
func ping(from: String, to := Net.INTERNET) -> Dictionary:
	return game.remember("ping %s>%s" % [from, to], func() -> Dictionary: return net().ping(from, to))
## Can somebody outside reach this machine, or does an own rule keep visitors away? For customers and websites.
func visitors(id: String) -> bool:
	var r := ping(id)
	return r.ok and not r.path.any(func(p: Dictionary) -> bool: return net().node.get(p.node, {}).get("kind", "") == "firewall" and net().refuses(p.node, "in", id))
## The journey in words, one line for each stop: [{ node, link, text, why }]
func tell(from: String, to := Net.INTERNET) -> Array: return net().tell(from, to, ping(from, to))
func address(id: String) -> Dictionary: return net().addr.get(id, {})

## Can customers use this machine now? For boxes that hand traffic on: do they reach the outside?
func online(d: Dictionary) -> bool:
	if is_line(d): return d.rack != "" and not data.cut.has(d.id)
	if not game.power.running(d): return false
	return game.remember("online " + d.id, func() -> bool:
		if is_wall(d): return range(pairs(d).size()).any(func(i: int) -> bool: return pair_state(d, i).light == "green") and pairs(d).any(func(p: Array) -> bool: return net().wan() and [beyond(p[0]), beyond(p[1])].any(func(r: String) -> bool: return r != "" and (is_line(game.gear.owner(r)) or _out(game.gear.owner(r)))))
		if game.kind(d).get("radio", false): return fed(d) and _out(_plug(d))
		return _out(d) if game.kind(d).passes else ping(d.id).ok)

## Does any network get from this box to the router, and out from there?
func _out(d: Dictionary) -> bool:
	var n := net()
	if not Net_up(n) or n.storm.nodes.has(d.id) or not game.power.running(d): return false
	var seen := { d.id: true }
	var todo := [d.id]
	while todo:
		var id: String = todo.pop_back()
		if id == n.router.id: return true
		for r: String in n.ports_of(id):
			var p := n.node_id(n.peer(r))
			if n.live(n.at(r)) and not seen.has(p) and n.bridge(n.node.get(p, {})):
				seen[p] = true
				todo.append(p)
	return false
static func Net_up(n: Net) -> bool: return n.up(n.router) and not n.wan().is_empty()

## Every machine that reaches the internet, id -> the ids on the way there, the outside line first.
func reach() -> Dictionary:
	return game.remember("reach", func() -> Dictionary:
		var out := {}
		for d: Dictionary in game.devices():
			if game.gear.is_strip(d) or not online(d): continue
			out[d.id] = []
			if game.kind(d).passes or is_line(d) or not net().iface(d.id): continue
			for p: Dictionary in ping(d.id).path.slice(1): if p.node != Net.INTERNET: out[d.id].push_front(p.node)
		return out)
## The switches between this machine and the carrier.
func switches_of(d: Dictionary) -> Array: return reach().get(d.id, []).filter(func(id: String) -> bool: return game.kind(game.device(id)).passes == "network")
## { vlan, switches }: the network a machine is in, and the running switches it is plugged straight into.
func link(id: String) -> Dictionary:
	var n := net()
	var i := n.iface(id)
	var on := []
	for r: String in i.get("ports", []):
		var s := n.node_id(n.peer(r)) if n.at(r) else ""
		if s and n.live(n.at(r)) and n.node[s].kind == "switch" and s not in on: on.append(s)
	return { vlan = n.vlan_of(i) if i else 0, switches = on }

## The ports, as refs, where traffic that comes in at `port` (the port's id) leaves again.
func exits(d: Dictionary, port: String) -> Array:
	if not game.kind(d).passes or not game.power.running(d): return []
	var ref := game.gear.ref_of(d, game.gear.ports_of(d).get(port, { id = port }))
	if is_wall(d): return [_partner(d, ref)] if _partner(d, ref) and not _swapped_at(d, ref) else []
	return ports(d).filter(func(r: String) -> bool: return r != ref)

## Is a cable out of the building cut, and is that why nothing gets out?
func cut_off() -> bool:
	var n := net()
	return not n.router.is_empty() and n.wan().is_empty() and racked(is_line).any(func(x: Dictionary) -> bool: return data.cut.has(x.id) and (x.id == n.router.id or x in linked(charge())))

## What this machine needs next, in one short sentence, or "".
func needs(d: Dictionary) -> String:
	var k := game.kind(d)
	if k.get("radio", false): return _radio_needs(d)
	if not d.rack: return "Put it in a rack"
	if is_line(d):
		if data.cut.has(d.id): return SHORT.linecut
		if k.get("needs_router", false) and not linked(d).any(routes): return "Needs a fibre to your router" if racked(routes) else "Needs a router in the rack, to choose between the lines"
		return ""
	var inl := game.power.inlets(d)
	if not inl: return ""
	var corded := inl.any(func(i: Dictionary) -> bool: return i.from != "")
	match game.power.condition(d):
		"broken": return "Needs a repair"
		"dark": return "Its power strip is off" if corded else "Needs a power cord"
		"starting": return "Starting up"
		"off":
			if k.get("lacks", ""): return k.lacks.trim_suffix(".")
			if not corded: return "Needs a power cord"
			return "Ready to switch on" if game.power.powered(d) else "Its power strip is off"
	if is_wall(d):
		var off := ""
		for i in pairs(d).size():
			var s := pair_state(d, i)
			if s.light == "amber": return s.short
			if s.light == "off" and s.half: off = s.short
		if off: return off
		if not online(d): return "Works, but the line it checks is dead" if pairs(d).any(func(p: Array) -> bool: return game.gear.far_end(p[0]) != "") else "Needs the cable from the street in an IN port"
	elif not online(d):
		if net().storm.nodes.has(d.id): return SHORT.storm
		if k.passes: return _box_needs(d)
		var r := ping(d.id)
		return SHORT.get(r.why.get("code", ""), "Needs a network cable to a switch that is online")
	if inl.size() > 1 and not game.power.on_both_feeds(d): return "Works, but one feed failing would stop it"
	return ""
func _box_needs(d: Dictionary) -> String:
	for r: String in ports(d):
		var why: Dictionary = net().at(r).get("why", {})
		if why: return "One of its fibres gets no light" if why.code == "nolight" else SHORT.get(why.code, "")
	var boss := charge()
	if cut_off() and (d.id == boss.get("id") or boss in linked(d)): return SHORT.linecut
	if routes(d) and boss.get("id", d.id) != d.id: return "Works, but another box is routing"
	if not routes(d) and boss and routes(boss): return "Needs a cable to %s" % boss.name
	return "Needs a fibre to the carrier panel"

# ---------- things that get power through their network cable ----------

func _plug(d: Dictionary) -> Dictionary: ## the box at the other end of a machine's first network cable
	for r: String in ports(d): if game.gear.far_end(r): return game.gear.owner(game.gear.far_end(r))
	return {}
func fed(d: Dictionary) -> bool:
	var s := _plug(d)
	return not s.is_empty() and game.kind(s).get("feeds", 0.0) > 0.0 and game.power.running(s)
## Watts a switch hands out through its ports.
func given(d: Dictionary) -> float:
	if not game.kind(d).get("feeds", 0.0): return 0.0
	var out := 0.0
	for c: Dictionary in game.gear.cables_of(d.id):
		for o: Dictionary in [game.gear.owner(c.a), game.gear.owner(c.b)]: if game.kind(o).get("by_cable", false): out += game.kind(o).max
	return out
func _radio_needs(d: Dictionary) -> String:
	if not d.has("floor"): return "Hang it on the ceiling"
	var s := _plug(d)
	if not s: return "Needs a cable to a PoE switch" if racked(func(x: Dictionary) -> bool: return game.kind(x).get("feeds", 0.0) > 0) else "Needs a PoE switch in the rack to power it"
	if not game.kind(s).get("feeds", 0.0): return "That switch gives no power. Use a PoE switch"
	if d.broken: return "Needs a repair"
	if not d.on: return "Ready to switch on"
	if not game.power.running(d): return "Its switch has no power"
	return "" if online(d) else "Its switch has no way out yet"

# ---------- what the player can set ----------

func set_host(id: String, h: Dictionary) -> Dictionary:
	if not net().iface(id): return Game.no("That machine is not in a rack.")
	if h.mode == "static":
		var bad := Net.bad_host(h.ip, h.prefix)
		if not bad and h.gw and Net.parse(h.gw) < 0: bad = "The gateway has to be an address too, like 10.0.10.1."
		if bad: return Game.no(bad)
		h = { mode = "static", ip = Net.fmt(Net.parse(h.ip)), prefix = int(h.prefix), gw = Net.fmt(Net.parse(h.gw)) if h.gw else "" }
	else: h = { mode = "dhcp" }
	game.mark()
	data.host[id] = h
	game.touch("network")
	return Game.yes()

## Put a switch port in a network, make it carry all of them (Net.TRUNK), or let it decide for itself again (0).
func set_port(ref: String, to: int) -> Dictionary:
	var d := game.gear.owner(ref)
	if not d or game.kind(d).passes != "network": return Game.no("Only the port of a switch or router can be put in a network.")
	if to != 0 and to != Net.TRUNK and not network(to): return Game.no("That network is gone.")
	if game.gear.port(ref).has("block"): return game.part("bench").set_port(ref, "network", to if to else null)
	game.mark()
	if to: data.port[ref] = to
	else: data.port.erase(ref)
	game.touch("network")
	return Game.yes()
func _free_port(ref: String) -> void: # without a step of undo of its own
	data.port.erase(ref)
	if game.gear.port(ref).get("network", 0) and game.gear.port(ref).has("block"): game.part("bench").get_part(game.gear.port(ref).block).ports.get(ref.get_slice(":", 1), {}).erase("network")

## Change a network: { ip, prefix, dhcp }.
func set_net(id: int, change: Dictionary) -> Dictionary:
	var v := network(id)
	if not v: return Game.no("That network is gone.")
	var w := v.merged(change, true)
	var bad := "A network can have a size from 8 to 30." if w.prefix < 8 or w.prefix > 30 else Net.bad_host(w.ip, w.prefix)
	if bad: return Game.no(bad)
	for n: Dictionary in data.nets: if n.id != id and Net.in_net(Net.parse(n.ip), Net.parse(w.ip), mini(n.prefix, w.prefix)):
		return Game.no("That overlaps the %s network, %s/%d. Every network needs its own range." % [n.name, Net.fmt(Net.net_of(Net.parse(n.ip), n.prefix)), n.prefix])
	game.mark()
	for k in ["ip", "prefix", "dhcp"]: v[k] = w[k]
	game.touch("network")
	return Game.yes()

static func _clean(name: String) -> String: return " ".join(name.split(" ", false)).left(28).strip_edges()
func _twin(name: String, but := 0) -> String:
	for v: Dictionary in data.nets: if v.id != but and v.name.to_lower() == name.to_lower(): return v.name
	return ""
func add_net(name := "") -> Dictionary:
	name = _clean(name)
	if data.nets.size() >= MOST: return Game.no("%d networks is the most this router can handle." % MOST)
	if name and _twin(name): return Game.no("There is already a network called %s." % _twin(name))
	for id in range(10, 251, 10):
		var ip := "10.0.%d.1" % id
		if data.nets.any(func(n: Dictionary) -> bool: return n.id == id or Net.in_net(Net.parse(n.ip), Net.parse(ip), mini(n.prefix, 24))): continue
		game.mark()
		for k: String in data.lan.keys(): if data.lan[k] == id: data.lan.erase(k)
		data.nets.append({ id = id, name = name if name else "Network %d" % id, ip = ip, prefix = 24, dhcp = true })
		game.touch("network")
		return Game.yes({ id = id })
	return Game.no("Your networks already use every range. Make one of them smaller first.")
func rename_net(id: int, name: String) -> Dictionary:
	name = _clean(name)
	if not network(id): return Game.no("That network is gone.")
	if not name: return Game.no("Give it a name.")
	if _twin(name, id): return Game.no("There is already a network called %s." % _twin(name, id))
	game.mark()
	network(id).name = name
	game.touch("network")
	return Game.yes()
func drop_net(id: int) -> Dictionary:
	if id == 10: return Game.no("The Servers network has to stay.")
	if not network(id): return Game.no("That network is gone.")
	game.mark()
	data.nets = data.nets.filter(func(n: Dictionary) -> bool: return n.id != id)
	for r: String in data.port.keys(): if data.port[r] == id: data.port.erase(r)
	for k: String in data.lan.keys(): if data.lan[k] == id: data.lan.erase(k)
	game.touch("network")
	return Game.yes()

## The network a machine lives in, also while its cable is out.
func lan(id: String) -> int:
	var i := net().iface(id)
	var v := net().vlan_of(i) if i else 0
	return v if v else data.lan.get(id, 0) if network(data.lan.get(id, 0)) else 0
## Move a machine to another network. Its switch ports follow, on whatever switch it is plugged into, and so does a fixed address.
func set_lan(id: String, to: int) -> Dictionary:
	var i := net().iface(id)
	var v := network(to)
	if not i or i.has("air") or id.ends_with(".m"): return Game.no("Only a machine in a rack can move to another network.")
	if managed(): return Game.no("The carrier’s box runs one network for everybody. Connect your own router to make more.")
	if not v: return Game.no("That network is gone.")
	var h: Dictionary = data.host.get(id, {})
	var ip := spare(v) if h.get("mode") == "static" and not Net.in_net(Net.parse(h.ip), Net.parse(v.ip), v.prefix) else ""
	game.mark()
	data.lan[id] = to
	for r: String in i.ports: if game.gear.far_end(r): _free_port(game.gear.far_end(r))
	if ip: data.host[id] = { mode = "static", ip = ip, prefix = v.prefix, gw = v.ip }
	game.touch("network")
	return Game.yes()
## An address in this network that nobody uses.
func spare(v: Dictionary) -> String:
	var used := {}
	for a: Dictionary in net().addr.values(): used[a.ip] = true
	var base := Net.net_of(Net.parse(v.ip), v.prefix)
	var size := 1 << (32 - int(v.prefix))
	for o in range(11 if size > 200 else 1, mini(250, size - 1)):
		var ip := Net.fmt(base + o)
		if not used.has(ip) and ip != v.ip: return ip
	return ""
## A sensible fixed address for a machine, to start the form with.
func suggest(id: String) -> Dictionary:
	var a := address(id)
	if a.get("from") in ["static", "dhcp"]: return { ip = a.ip, prefix = a.prefix, gw = a.gw }
	var v := network(lan(id))
	if not v: v = nets()[0]
	return { ip = spare(v), prefix = v.prefix, gw = v.ip }
func set_guard(on: bool) -> Dictionary:
	game.mark()
	data.guard = on
	game.touch("network")
	return Game.yes()

## Dust on the end of a fibre: 0 clean, 1 loses some messages, 2 lets no light through.
func set_dirt(cable: String, much: int) -> void:
	if not game.cable(cable): return
	if much: game.cable(cable).spec.dirt = much
	else: game.cable(cable).spec.erase("dirt")
	game.touch("cable")

# ---------- a digger in the street: game.faults.start("line", id) ----------

func _cut(id: String) -> void: if game.device(id): data.cut[id] = game.rules.line_hours
func _mend(id: String) -> void: data.cut.erase(id)

# ---------- firewalls: what is behind one, and what is not ----------

## In ports whose two cables are swapped. The street has to come in at IN, so compare how far each side is from it.
func _swapped() -> Array:
	return game.remember("swapped", func() -> Array:
		if not game.devices().any(is_wall): return []
		var far := {}
		var seen := {}
		var todo := [] # [port it leaves from, steps]
		for d: Dictionary in racked(is_line): for r: String in ports(d): todo.append([r, 0])
		var i := 0
		while i < todo.size():
			var to := game.gear.far_end(todo[i][0])
			var steps: int = todo[i][1] + 1
			i += 1
			if not to or far.has(to): continue
			far[to] = steps
			var d := game.gear.owner(to)
			if is_wall(d): for p: Array in pairs(d): if p[0] == to: todo.append([p[1], steps])
			if game.kind(d).passes == "network" and not seen.has(d.id):
				seen[d.id] = true
				for r: String in ports(d): if r != to: todo.append([r, steps])
		var out := []
		for d: Dictionary in game.devices(): if is_wall(d): for p: Array in pairs(d):
			if far.has(p[1]) and game.gear.far_end(p[0]) and far[p[1]] < far.get(p[0], 1 << 30): out.append(p[0])
		return out)
func _swapped_at(d: Dictionary, ref: String) -> bool: return pairs(d).any(func(p: Array) -> bool: return ref in p and p[0] in _swapped())

## The light above a pair: { light: off|green|amber|red, text, short, half: one cable is there and the other is not }.
func pair_state(d: Dictionary, i: int) -> Dictionary:
	var p: Array = pairs(d)[i]
	var a := game.gear.far_end(p[0]) != ""
	var b := game.gear.far_end(p[1]) != ""
	var say := func(light: String, text: String, short := "") -> Dictionary: return { light = light, text = text, short = short, half = a != b }
	if d.broken: return say.call("red", "This box is broken. Nothing passes.", "Needs a repair")
	if not game.power.running(d): return say.call("off", "The box is not running, so nothing passes.")
	if not a and not b: return say.call("off", "Nothing is plugged in.")
	if not b: return say.call("off", "Run a cable from %s to your router or switch." % _label(p[1]), "Needs a cable from %s to your router or switch" % _label(p[1]))
	if not a: return say.call("off", "Plug the cable from the street into %s." % _label(p[0]), "Needs the cable from the street in %s" % _label(p[0]))
	if p[0] in _swapped(): return say.call("amber", "The street cable is in %s. Swap the two cables." % _label(p[1]), "The street cable is in %s. Swap the two cables" % _label(p[1]))
	for r: String in p: if dark(game.gear.cable_at(r)): return say.call("amber", dark(game.gear.cable_at(r)), "One of its fibres gets no light")
	return say.call("green", "Everything that comes through here is checked.")
## Put the two cables of a pair the right way round.
func swap_pair(id: String, i: int) -> Dictionary:
	var d := game.device(id)
	if not d or not is_wall(d) or i < 0 or i >= pairs(d).size(): return Game.no("That is not a firewall.")
	var p: Array = pairs(d)[i]
	var a := game.gear.cable_at(p[0])
	var b := game.gear.cable_at(p[1])
	if not a and not b: return Game.no("Nothing is plugged in there.")
	game.mark()
	for c: Array in [[a, p[0], p[1]], [b, p[1], p[0]]]:
		if not c[0]: continue
		if c[0].a == c[1]: c[0].a = c[2]
		else: c[0].b = c[2]
	game.touch("cable")
	return Game.yes()

## What a firewall keeps out, now. Nothing gets past one that is off, broken or backwards either: it lets nothing through.
func _stops(d: Dictionary, ref: String, attack: String) -> bool:
	return attack in game.part("firewall").knows(d) or not game.power.running(d) or _swapped_at(d, ref)

## Follow every working cable from an outside line, through switches and routers, and stop at each firewall that
## knows this attack. Whatever is reached is open to it. { machine: true }
## With `only`, just the way to that machine: a firewall with an own rule against its visitors is shut too.
func _open_to(line: String, attack: String, only := "") -> Dictionary:
	var out := {}
	if data.cut.has(line): return out
	var seen := { line: true }
	var todo := ports(game.device(line))
	while todo:
		var from: String = todo.pop_back()
		var c := game.gear.cable_at(from)
		if not c or dark(c): continue
		var to := game.gear.other(c, from)
		var d := game.gear.owner(to)
		if is_wall(d):
			if not _stops(d, to, attack) and not seen.has(to) and not (only and net().refuses(d.id, "in", only)):
				seen[to] = true
				todo.append(_partner(d, to))
			continue
		if seen.has(d.id): continue
		seen[d.id] = true
		if game.kind(d).passes == "network":
			if game.power.running(d): for r: String in ports(d): todo.append(r)
		elif not is_line(d): out[d.id] = true
	if not only and game.devices().any(func(d: Dictionary) -> bool: return is_wall(d) and game.part("firewall").rules_of(d.id) != []):
		for id: String in out.keys(): if not _open_to(line, attack, id).has(id): out.erase(id)
	return out

## For each outside line: { line, name, stops: [attacks that reach nothing], open: { attack: [machines] },
## gap: { attack: { cable, text, fix, at } } }, where gap names the cable that lets it in.
func exposure() -> Array:
	return game.remember("exposure", func() -> Array:
		return racked(is_line).map(func(d: Dictionary) -> Dictionary:
			var out := { line = d.id, name = d.name, stops = [], open = {}, gap = {} }
			for attack: String in ATTACKS:
				var reached := _open_to(d.id, attack)
				if reached.is_empty(): out.stops.append(attack); continue
				out.open[attack] = reached.keys()
				out.gap[attack] = _gap(d, attack)
			return out))
func _gap(line: Dictionary, attack: String) -> Dictionary:
	var beside := false # is there a good firewall on this line that this cable goes around?
	var open := {}
	var weak := {}
	for r: String in ports(line):
		var c := game.gear.cable_at(r)
		if not c or dark(c): continue
		var d := game.gear.owner(game.gear.other(c, r))
		if is_wall(d) and _stops(d, game.gear.other(c, r), attack): beside = true
		elif not open:
			open = c
			weak = d if is_wall(d) else {}
	if not open: return {}
	var what: String = { breakin = "break-ins", flood = "floods", clever = "clever attacks" }[attack]
	var box: String = game.part("firewall").cheapest(attack).get("name", "firewall").to_lower() if game.part("firewall") else "firewall"
	var text := "%s goes into your network unchecked." % line.name
	var fix := "Put a %s in that cable." % box
	if weak: text = "%s goes through %s, which doesn’t know %s." % [line.name, weak.name, what]; fix = "Use a %s there." % box
	if weak and attack in game.kind(weak).get("stops", []): text = "%s goes through %s, whose software is too old to know %s." % [line.name, weak.name, what]; fix = "Update it."
	elif beside: text = "A cable goes around the firewall on %s." % line.name; fix = "Take that cable out, or lead it through a firewall too."
	return { cable = open.id, text = text, fix = fix, at = { link = open.id } }

## For one machine: { all: is every way in from outside behind a firewall, stops: [attacks that cannot reach it] }
func guarded(id: String) -> Dictionary:
	var stops := ATTACKS.filter(func(attack: String) -> bool: return exposure().all(func(l: Dictionary) -> bool: return id not in l.open.get(attack, [])))
	return { all = "breakin" in stops, stops = stops }

# ---------- for "What went wrong" ----------

## Troubles the wiring cannot show: a wrong address, a line in the street, a ring, a firewall.
func _story(d: Dictionary) -> Array:
	var why: Dictionary = {}
	if game.kind(d).passes or game.kind(d).get("radio", false):
		if net().storm.nodes.has(d.id): why = net()._flooded()
		elif cut_off(): why = { code = "linecut", at = { node = charge().id } }
		else: return []
	elif net().iface(d.id): why = ping(d.id).why
	var story := game.part("story")
	var code: String = why.get("code", "")
	if code == "linecut":
		for l: Dictionary in lines(): if l.cut: return [story.known("line " + l.id, func() -> int: return story.note("line " + l.id, "line", "A digger", "cut %s in the street" % l.name, { at = { on = "machine", id = l.id }, tip = "A second outside line in your router takes over by itself." }))]
	if code not in ["storm", "fwhalf", "fwbackwards", "noaddr", "nolease", "badip", "dup", "nogw", "gwoutside", "gwwrong", "mask", "vlan", "uplink", "trunk", "noroute"]: return []
	return [story.note("net %s %s" % [code, d.id], "net " + code, why.text.trim_suffix("."), "", { at = { on = "machine", id = d.id }, own = true, tip = why.fix })]

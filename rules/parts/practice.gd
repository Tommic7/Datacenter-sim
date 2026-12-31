class_name PracticePart extends Part
## Break something in the network, then find it. The game picks a mistake that really stops somebody, and knows how to put it back.
##   game.part("practice").start()  ->  { ok, fault: { tell, hurt: [who lost the internet] } }
## happened "mended" { tell } when everybody is back, however the player did it.

var _seen := -1

func order() -> int: return 95
func fresh() -> Dictionary: return { fault = {} } ## { kind, id, was, to, tell, hurt }
func loaded() -> void: if not (data.fault.get("kind") is String and data.fault.get("hurt") is Array and data.fault.get("tell") is String): data.fault = {}
func undone(was: Dictionary) -> void: if not was.fault: data.fault = {} # solved is solved

func _reaching() -> Array:
	var n := game.network.net()
	return n.ifaces.keys().filter(func(id: String) -> bool: return not id.ends_with(".m") and game.network.ping(id).ok)

func start(chance: RandomNumberGenerator = null) -> Dictionary:
	if not chance:
		chance = RandomNumberGenerator.new()
		chance.randomize()
	if data.fault: return Game.no("One fault at a time. Fix this one first.")
	var good := _reaching()
	if not good: return Game.no("Nothing reaches the internet yet. Build something that works first, then break it.")
	var by := {}
	for f: Dictionary in _ideas(good): by.get_or_add(f.kind, []).append(f)
	game.mark()
	while by: # first a sort of mistake, then one of that sort, so that rare sorts come up as often
		var kind: String = by.keys()[chance.randi() % by.size()]
		var f: Dictionary = by[kind].pop_at(chance.randi() % by[kind].size())
		if not by[kind]: by.erase(kind)
		_apply(f, f.to)
		f.hurt = good.filter(func(id: String) -> bool: return not game.network.ping(id).ok)
		if f.hurt:
			data.fault = f
			game.touch("fault")
			return Game.yes({ fault = f })
		_apply(f, f.was)
	game.unmark()
	return Game.no("This network shrugged off everything. Impressive.")

func _ideas(good: Array) -> Array:
	var net := game.network
	var n := net.net()
	var one := net.managed()
	var out := []
	var hosts := good.filter(func(id: String) -> bool: return n.node[n.iface(id).node].kind == "host")
	for id: String in hosts:
		var a: Dictionary = n.addr[id]
		var was: Variant = net.data.host.get(id)
		var p: PackedStringArray = a.ip.split(".")
		var put := func(tell: String, change: Dictionary) -> void: out.append({ kind = "host", id = id, was = was, to = { mode = "static", ip = a.ip, prefix = a.prefix, gw = a.gw }.merged(change, true), tell = tell })
		put.call("Somebody typed the wrong gateway", { gw = "%s.%s.%s.254" % [p[0], p[1], p[2]] })
		put.call("Somebody forgot the gateway", { gw = "" })
		put.call("Somebody copied an address from another network", { ip = "10.0.77." + p[3] })
		if p[3].to_int() > 8: put.call("Somebody typed a network size that is far too small", { prefix = 30 })
		for o: String in hosts: if o != id and n.addr[o].prefix == a.prefix and Net.in_net(Net.parse(n.addr[o].ip), Net.parse(a.ip), a.prefix):
			put.call("Two machines were given the same address", { ip = n.addr[o].ip })
			break
		if one: continue
		for r: String in n.iface(id).ports: if n.at(r) and not game.gear.port(n.peer(r)).get("network", 0):
			out.append({ kind = "port", id = n.peer(r), was = net.data.port.get(n.peer(r), 0), to = 30 if n.mode(n.peer(r)) == 20 else 20, tell = "A switch port was moved to another network" })
			break
	for c: Dictionary in game.cables():
		if c.type == "power": continue
		if c.type == "fibre" and not c.spec.get("dirt", 0): out.append({ kind = "dirt", id = c.id, was = 0, to = 2, tell = "Dust got onto the end of a fibre" })
		var a := game.gear.owner(c.a)
		var b := game.gear.owner(c.b)
		if game.kind(a).fixed or game.kind(b).fixed: continue
		out.append({ kind = "cable", id = c.id, was = c.duplicate(true), to = null, tell = "Somebody pulled a cable" })
		if not one and game.kind(a).passes == "network" and game.kind(b).passes == "network": out.append({ kind = "port", id = c.a, was = net.data.port.get(c.a, 0), to = 20, tell = "The cable between two boxes stopped carrying every network" })
		for r: String in [c.a, c.b]: if game.kind(game.gear.owner(r)).get("radio", false): out.append({ kind = "port", id = game.gear.other(c, r), was = net.data.port.get(game.gear.other(c, r), 0), to = Net.TRUNK, tell = "An access point’s switch port was set for switches only" })
	for d: Dictionary in game.devices():
		if net.is_wall(d) and d.rack: for i in net.pairs(d).size(): if net.pair_state(d, i).light == "green": out.append({ kind = "swap", id = d.id, was = i, to = i, tell = "Somebody swapped the two cables of a firewall" })
		if game.kind(d).get("radio", false) and game.power.running(d): out.append({ kind = "ap", id = d.id, was = game.part("wireless").settings(d.id), to = game.part("wireless").settings(d.id).merged({ pw = 0.0 }, true), tell = "An access point’s power was turned right down" })
		if game.kind(d).passes != "network" or not game.power.running(d): continue
		for b: Dictionary in net.linked(d): # a second cable between two boxes that already have one
			if b.id <= d.id or game.kind(b).passes != "network" or not game.power.running(b): continue
			var p: String = game.part("patching")._open(d, game.part("patching")._copper)
			var q: String = game.part("patching")._open(b, game.part("patching")._copper)
			if p and q: out.append({ kind = "loop", id = p, was = { guard = net.data.guard }, to = { guard = false, a = p, b = q }, tell = "Somebody ran a second cable between two boxes while loop protection was off" })
	for v: Dictionary in net.nets(): if v.dhcp: out.append({ kind = "net", id = v.id, was = true, to = false, tell = "Automatic addresses were switched off" })
	return out

func _apply(f: Dictionary, v: Variant) -> void:
	var set_in := func(d: Dictionary) -> void:
		if v: d[f.id] = v.duplicate() if v is Dictionary else v
		else: d.erase(f.id)
	match f.kind:
		"host": set_in.call(game.network.data.host)
		"port": set_in.call(game.network.data.port)
		"ap": if game.device(f.id): game.device(f.id).radio = v.duplicate()
		"dirt": game.network.set_dirt(f.id, v)
		"net": if game.network.network(f.id): game.network.network(f.id).dhcp = v
		"cable":
			if not v: game.state.cables.erase(f.id)
			elif game.gear.port(v.a) and game.gear.port(v.b) and not game.gear.cable_at(v.a) and not game.gear.cable_at(v.b): game.state.cables[f.id] = v.duplicate(true)
		"swap":
			if not game.device(f.id): return
			var p: Array = game.network.pairs(game.device(f.id))[v]
			var a := game.gear.cable_at(p[0])
			var b := game.gear.cable_at(p[1])
			for c: Array in [[a, p[0], p[1]], [b, p[1], p[0]]]: if c[0]: c[0]["a" if c[0].a == c[1] else "b"] = c[2]
		"loop":
			game.network.data.guard = v.guard
			var c := game.gear.cable_at(f.to.a)
			if v.has("a"): if not c and not game.gear.cable_at(v.b): game.gear.join(v.a, v.b)
			elif c and f.to.b in [c.a, c.b]: game.state.cables.erase(c.id)
	game.touch("cable")

## Give up: put it back, and say what it was.
func mend() -> Dictionary:
	if not data.fault: return Game.no("Nothing is broken.")
	var f: Dictionary = data.fault
	game.mark()
	if f.kind != "swap" or game.network.pair_state(game.device(f.id), f.was).light == "amber": _apply(f, f.was)
	data.fault = {}
	game.touch("fault")
	return Game.yes({ tell = f.tell })

func tick(_hours: float, _seconds: float) -> void:
	if not data.fault or game.revision == _seen: return
	_seen = game.revision
	for id: String in data.fault.hurt: if game.network.net().iface(id) and not game.network.ping(id).ok: return
	var f: Dictionary = data.fault
	data.fault = {}
	game.touch("fault")
	game.happened.emit("mended", { tell = f.tell })

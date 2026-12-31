class_name PatchingPart extends Part
## Which network port a careful technician would pick, and the cabling that comes with a router, a second line, an
## access point or a firewall. gear.gd asks this for everything that is not a power cord.

func _open(d: Dictionary, test: Callable) -> String: ## the first free network port that passes the test
	for p: Dictionary in game.kind(d).ports:
		var ref := game.gear.ref_of(d, p)
		if NetworkPart.carries(p) and not NetworkPart.manages(p) and not game.gear.cable_at(ref) and test.call(p, ref): return ref
	return ""
func _sfp(p: Dictionary, _ref: String) -> bool: return p.type == "sfp"
func _inside(p: Dictionary, ref: String) -> bool: return p.type == "sfp" and not game.network.is_wan(ref)
func _copper(p: Dictionary, _ref: String) -> bool: return p.type == "rj45"
func _lc(p: Dictionary, _ref: String) -> bool: return p.type == "lc"

func _plain(d: Dictionary) -> bool: return game.kind(d).passes == "network" and not game.network.routes(d)
func _powers(d: Dictionary) -> bool: return game.kind(d).get("feeds", 0.0) > 0.0
func _near(list: Array, d: Dictionary) -> Array: return Net.ordered(list, func(x: Dictionary) -> int: return absi(x.slot - d.slot) if x.rack == d.rack else 1000 + absi(x.slot - d.slot))
## Switches in the order to use them: near first, and those that hand out power last, to keep their ports for things that need it.
func _switches(d: Dictionary) -> Array: return Net.ordered(_near(game.network.racked(_plain), d), func(x: Dictionary) -> int: return 1 if _powers(x) else 0)
func _line_for(d: Dictionary, lines: Array) -> String:
	for x: Dictionary in lines:
		if x in game.network.linked(d): continue
		var f := _open(x, _lc)
		if f: return f
	return ""
func _panels() -> Array: return game.network.racked(func(x: Dictionary) -> bool: return game.network.is_line(x) and not game.kind(x).get("needs_router", false))
func _seconds() -> Array: return game.network.racked(func(x: Dictionary) -> bool: return game.network.is_line(x) and game.kind(x).get("needs_router", false))

func best_port(ref: String) -> String:
	var net := game.network
	var d := game.gear.owner(ref)
	var p := game.gear.port(ref)
	if net.is_line(d):
		if not game.kind(d).get("needs_router", false): for s: Dictionary in _near(net.racked(net.routes), d) + _switches(d):
			if d not in net.linked(s) and _open(s, _sfp): return _open(s, _sfp)
		for r: Dictionary in net.racked(net.routes):
			if d in net.linked(r): continue
			for f: String in [_open(r, func(q: Dictionary, x: String) -> bool: return q.id == "wan2"), _open(r, _sfp)]: if f: return f
		return ""
	if net.is_wall(d):
		for pair: Array in net.pairs(d):
			if ref == pair[0]: return _line_for(d, net.racked(net.is_line))
			if ref == pair[1]: for x: Dictionary in _near(net.racked(net.routes), d) + _switches(d): if _open(x, _sfp): return _open(x, _sfp)
		return ""
	if game.kind(d).get("by_cable", false):
		for s: Dictionary in net.racked(_powers): if _open(s, _copper) and net.given(s) + game.kind(d).max <= game.kind(s).feeds: return _open(s, _copper)
		return ""
	if game.kind(d).passes and p.type == "sfp":
		if net.is_wan(ref): return _line_for(d, _seconds() + _panels() if p.id == "wan2" else _panels() + _seconds())
		if net.routes(d):
			for s: Dictionary in _switches(d): if d not in net.linked(s) and _open(s, _sfp): return _open(s, _sfp)
			return ""
		for r: Dictionary in _near(net.racked(net.routes), d): if _open(r, _inside): return _open(r, _inside)
		var line := _line_for(d, _panels()) # a switch cannot choose between two lines, so never the second
		if line: return line
		for s: Dictionary in _switches(d): if s.id != d.id and d not in net.linked(s) and _open(s, _sfp): return _open(s, _sfp)
		return ""
	if game.kind(d).passes: # a copper port of a switch looks for a machine that has no network yet
		if _powers(d) and net.given(d) + 15.4 <= game.kind(d).feeds: for x: Dictionary in game.part("wireless").aps(): if _open(x, _copper): return _open(x, _copper)
		for x: Dictionary in _near(net.racked(func(o: Dictionary) -> bool: return not game.kind(o).passes and net.linked(o).is_empty()), d): if _open(x, _copper): return _open(x, _copper)
		return ""
	var mine := net.linked(d)
	var all := _switches(d).filter(func(s: Dictionary) -> bool: return s not in mine) # a second cable goes to a switch that does not have the first
	if not mine: all += net.racked(net.routes)
	for on in [true, false]: for s: Dictionary in all: if game.power.running(s) == on and _open(s, _copper): return _open(s, _copper)
	return ""

## Network ports this machine still needs a cable in.
func wants(d: Dictionary) -> Array:
	var net := game.network
	if not net.placed(d): return []
	if net.is_line(d): return [net.ports(d)[0]] if game.kind(d).get("needs_router", false) and not net.linked(d) and net.racked(net.routes) else []
	if net.is_wall(d):
		for p: Array in net.pairs(d):
			var a := game.gear.far_end(p[0]) != ""
			if a != (game.gear.far_end(p[1]) != ""): return [p[1] if a else p[0]]
		return [] if net.pairs(d).any(func(p: Array) -> bool: return game.gear.far_end(p[0]) != "") else net.pairs(d)[0].duplicate()
	if net.routes(d):
		var out := []
		if not net.linked(d).any(net.is_line):
			if not _at_wall(d): out.append(_open(d, func(_p: Dictionary, r: String) -> bool: return net.is_wan(r)))
		elif _stray(d) and _open(d, _inside): out.append(_open(d, _inside))
		return out.filter(func(r: String) -> bool: return r != "")
	var list := net.ports(d)
	if game.kind(d).passes: # a switch wants a way out, whatever hangs on it
		if net.linked(d).any(func(o: Dictionary) -> bool: return game.kind(o).passes != "" or net.is_line(o)) or _at_wall(d): return []
		list = list.filter(func(r: String) -> bool: return game.gear.port(r).type == "sfp" and game.gear.far_end(r) == "")
	elif list.any(func(r: String) -> bool: return game.gear.far_end(r) != ""): return []
	return list.slice(0, 1)
## On a firewall whose other side is still empty. A cable past it would open a way in, so the firewall must be finished first.
func _at_wall(d: Dictionary) -> bool: return game.network.ports(d).any(func(r: String) -> bool: return game.gear.far_end(r) != "" and game.network.is_wall(game.gear.owner(game.gear.far_end(r))))
## Switches that are not behind this router yet: straight on an outside line, or on nothing.
func _stray(d: Dictionary) -> Array:
	return _switches(d).filter(func(s: Dictionary) -> bool:
		var l := game.network.linked(s)
		return not l.any(game.network.routes) and (l.any(game.network.is_line) or not l.any(func(o: Dictionary) -> bool: return game.kind(o).passes != "")))

func _run(a: String, b: String) -> bool:
	if not a or not b: return false
	var made := game.wiring.plan(a, b)
	if made.why or game.money.cannot(made.price): return false
	game.money.pay(made.price, "Cables")
	game.gear.join(a, b, made.more)
	return true
func _pull(c: Dictionary) -> void:
	game.state.cables.erase(c.id)
	game.touch("cable")
func _can_pay(cables: int) -> bool: return game.money.cannot(cables * Catalog.CABLE.fibre.price) == ""

## Cabling that means moving other cables. cable_up in gear.gd calls this first, inside the same undo. How many cables it hung.
func special(id: String) -> int:
	var net := game.network
	var d := game.device(id)
	var n := 0
	if net.routes(d) and d.rack:
		for s: Dictionary in _stray(d): # what went straight to the outside now goes through the router
			var from := ""
			for r: String in net.ports(s): if net.beyond(r) and net.is_line(game.gear.owner(net.beyond(r))): from = r
			var c := game.gear.cable_at(from)
			var up := game.gear.far_end(from) if c else "" # the line itself, or the firewall in front of it
			var wan := _open(d, func(_p: Dictionary, r: String) -> bool: return net.is_wan(r)) if not net.linked(d).any(net.is_line) else ""
			if not from: from = _open(s, _sfp)
			var to := _open(d, _inside)
			if not from or not to or not _can_pay(2): continue
			if c: _pull(c)
			if up and wan and _run(up, wan): n += 1
			if _run(from, to): n += 1
		for x: Dictionary in _seconds(): if not net.linked(x) and _run(net.ports(x)[0], _open(d, func(_p: Dictionary, r: String) -> bool: return net.is_wan(r))): n += 1
	elif net.is_wall(d) and d.rack: n = _splice(d)
	elif d.has("floor") and not net._plug(d) and _run(net.ports(d)[0], best_port(net.ports(d)[0])): n = 1
	return n
## Put a firewall in every outside cable that nothing checks yet, as far as it has pairs.
func _splice(d: Dictionary) -> int:
	var net := game.network
	var n := 0
	for p: Array in net.pairs(d):
		if game.gear.cable_at(p[0]) or game.gear.cable_at(p[1]): continue
		for line: Dictionary in net.racked(net.is_line):
			var done := false
			for r: String in net.ports(line):
				var to := game.gear.far_end(r)
				if not to or net.is_wall(game.gear.owner(to)) or not Catalog.cable_for("sfp", game.gear.port(to).type) or not _can_pay(2): continue
				_pull(game.gear.cable_at(r))
				if _run(r, p[0]): n += 1
				if _run(p[1], to): n += 1
				done = true
				break
			if done: break
	return n

## A cable straight from one machine to another: { ok, from, to }, or why not. With an access point on the wrong thing also { ap }.
func between(a: String, b: String) -> Dictionary:
	var net := game.network
	var d := game.device(a)
	var e := game.device(b)
	if not d or not e: return Game.no("Only machines take a cable.")
	for x: Array in [[d, e], [e, d]]:
		if not game.kind(x[0]).get("by_cable", false) or _powers(x[1]): continue
		var why: String = "%s gives no power through its ports. An access point needs a PoE switch." % x[1].name if game.kind(x[1]).passes else "%s and %s both go to a switch, not to each other. The access point needs a PoE switch, which also powers it." % [x[0].name, x[1].name]
		return Game.no(why).merged({ ap = x[0].id })
	var picks := _free(d, e)
	var found := false
	for p: String in picks: for q: String in _free(e, d):
		found = true
		if Catalog.cable_for(game.gear.port(p).type, game.gear.port(q).type): return Game.yes({ from = p, to = q })
	return Game.no("No cable fits both of these. One has copper ports free, the other fibre." if found else "%s has no free network port." % (e.name if picks else d.name))
## The free ports of d, the best ones for a cable to e first.
func _free(d: Dictionary, e: Dictionary) -> Array:
	var net := game.network
	var free := net.ports(d).filter(func(r: String) -> bool: return not game.gear.cable_at(r))
	var street := net.is_line(e) or (net.is_wall(e) and net.linked(e).any(net.is_line))
	return Net.ordered(free, func(r: String) -> int:
		if net.is_wall(d):
			var out: bool = net.pairs(d).any(func(p: Array) -> bool: return p[1] == r)
			var half := game.gear.far_end(net._partner(d, r)) != ""
			return (0 if out != net.is_line(e) else 2) + (0 if half else 1)
		return 0 if net.is_wan(r) == street else 1)

## Where a second network cable could go: { from, to }, or {} when there is no free port or no other switch.
func second(id: String) -> Dictionary:
	var net := game.network
	var d := game.device(id)
	if not d or not d.rack or game.kind(d).passes or net.is_line(d) or net.linked(d).size() != 1: return {}
	var from := _open(d, _copper)
	var to := best_port(from) if from else ""
	return { from = from, to = to } if to else {}
func add_second(id: String) -> Dictionary:
	var s := second(id)
	return game.gear.connect_ports(s.from, s.to) if s else Game.no("It needs a free network port, and a second switch with a free port.")

## A firewall in the rack that does nothing yet and could stand beside this one, or {}. It takes a way out of its own:
## a second cable from the same line, through it, to the second outside port of the router.
func stand_in(id: String) -> Dictionary:
	var net := game.network
	var d := game.device(id)
	if not d or not net.is_wall(d) or not net.online(d): return {}
	for x: Dictionary in _near(net.racked(net.is_wall), d):
		if x.id == id or not net.pairs(x).any(_empty) or net.linked(x).any(net.is_line): continue
		if _ways(d): return x
	return {}
func _empty(p: Array) -> bool: return not game.gear.cable_at(p[0]) and not game.gear.cable_at(p[1])
func _ways(d: Dictionary) -> Array: ## [free port of its line, free outside port of its router], or []
	var net := game.network
	for p: Array in net.pairs(d):
		var line := game.gear.owner(net.beyond(p[0]))
		var r := game.gear.owner(net.beyond(p[1]))
		if not line or not r or not net.is_line(line) or not net.routes(r): continue
		var a := _open(line, _lc)
		var b := _open(r, func(_p: Dictionary, x: String) -> bool: return net.is_wan(x))
		if a and b: return [a, b]
	return []
func add_stand_in(id: String) -> Dictionary:
	var x := stand_in(id)
	if not x: return Game.no("Put a second firewall in the rack first. The line and your router each need one more free port.")
	if not _can_pay(2): return Game.no("There is not enough money for the two cables.")
	var ways := _ways(game.device(id))
	var p: Array = game.network.pairs(x).filter(_empty)[0]
	game.mark("stand in")
	var done := _run(ways[0], p[0]) and _run(p[1], ways[1])
	game.gear.cable_up(x.id)
	game.end_group()
	return Game.yes() if done else Game.no("The cables did not fit.")

extends CardPart
## What a machine, a person on Wi-Fi, an outside line or a firewall has to do with the network, and what you can change about it.

var _open := "" ## which part is unfolded: "address d3"
var _draft := {}

func order() -> int: return 40
func title(id: String) -> String:
	if id == Net.INTERNET: return "Internet"
	return game.part("wireless").data.clients[id].name if game.part("wireless").data.clients.has(id) else ""

func fill(into: VBoxContainer, id: String) -> void:
	if ":" in id:
		_port(into, id)
		return
	if id == Net.INTERNET: _internet(into); return
	var d := game.device(id)
	if game.part("wireless").data.clients.has(id): _person(into, id)
	elif not d or not game.network.placed(d): return
	elif game.network.is_line(d): _street(into, d)
	elif game.network.is_wall(d): _wall(into, d)
	elif game.kind(d).get("radio", false): _access_point(into, d)
	elif game.network.routes(d): into.add_child(Kit.button("Networks and addresses", func() -> void: App.open_sheet("networks"), "Tint"))
	elif game.network.net().iface(id): _host(into, d)

func _heading(into: VBoxContainer, text: String) -> void: into.add_child(Kit.label(text, 15, 600, true))
func _unfold(what: String) -> void:
	_open = "" if _open == what else what
	_draft = {}
	App.selected_changed.emit()

## Does it reach the internet, and if not, why and what to do.
func _reach(into: VBoxContainer, id: String) -> void:
	var r := game.network.ping(id)
	if r.ok: into.add_child(Kit.fact("To the internet", "%d ms" % roundi(r.ms) if r.loss < 0.02 else "%d ms, loses %d%%" % [roundi(r.ms), roundi(r.loss * 100)], Look.c.good_ink if r.loss < 0.02 else Look.c.warn_ink))
	else:
		into.add_child(Kit.words("%s %s" % [r.why.text, r.why.fix], false))
		var at: String = r.why.at.get("link", r.why.at.get("node", ""))
		if at.begins_with("wan:"): at = at.substr(4)
		if at and at != id and App.exists(at): into.add_child(Kit.button("Show it", func() -> void: App.show_thing(at), "Tint"))
	into.add_child(Kit.button("Follow a message", func() -> void: App.stage.views.network.follow(id), "", "letter"))

# ---------- servers ----------

func _host(into: VBoxContainer, d: Dictionary) -> void:
	var net := game.network
	if game.part("hackers").borrowed(d.id):
		into.add_child(Kit.words("Somebody else uses this machine, so it is slow for you. Starting it clean throws them out.", false))
		into.add_child(Kit.button("Start it clean", func() -> void: App.did(game.part("hackers").clean(d.id), "They are out."), "Main"))
	if not game.power.running(d) or not net.linked(d): return
	var a := net.address(d.id)
	into.add_child(Kit.fact("Address", a.ip if a.get("ip", "") else "None"))
	_reach(into, d.id)
	if net.exposure() and net.ping(d.id).ok: into.add_child(Kit.fact("Behind a firewall", "Yes" if net.guarded(d.id).all else "No", Look.c.good_ink if net.guarded(d.id).all else Look.c.warn_ink))
	if net.ping(d.id).ok and not net.visitors(d.id): into.add_child(Kit.fact("Visitors", "Kept out by your own rule"))
	var acts := [Kit.button("Change address", _unfold.bind("address " + d.id), "Main" if _open == "address " + d.id else "")]
	if not net.managed(): acts.append(Kit.button("Change network", _unfold.bind("lan " + d.id), "Main" if _open == "lan " + d.id else ""))
	if game.part("patching").second(d.id): acts.append(Kit.button("Add a second cable", func() -> void: App.did(game.part("patching").add_second(d.id), "Now one switch may fail.")))
	into.add_child(Kit.flow(acts))
	if _open == "address " + d.id: _address(into, d.id)
	elif _open == "lan " + d.id and not net.managed():
		into.add_child(Kit.words("The network this machine lives in. Machines in different networks only meet at the router."))
		into.add_child(_nets(net.lan(d.id), func(v: int) -> void: App.did(net.set_lan(d.id, v))))

func _nets(now: int, run: Callable, extra := []) -> Control:
	var options: Array = extra + game.network.nets().map(func(v: Dictionary) -> Array: return [v.id, v.name])
	return Kit.choice(options, now, run)

func _address(into: VBoxContainer, id: String) -> void:
	var fixed: bool = _draft.get("fixed", game.network.data.host.get(id, {}).get("mode") == "static")
	into.add_child(Kit.choice([[false, "Automatic"], [true, "I set it myself"]], fixed, func(v: bool) -> void:
		_draft.fixed = v
		if not v: App.did(game.network.set_host(id, { mode = "dhcp" }))
		App.selected_changed.emit()))
	if not fixed: into.add_child(Kit.words("The router hands out a free address by itself.")); return
	var from := game.network.suggest(id)
	for f: Array in [["ip", "Address"], ["prefix", "Network size"], ["gw", "Gateway"]]:
		var e := Kit.field(str(_draft.get(f[0], from[f[0]])), f[1], func(_t: String) -> void: _save(id))
		e.text_changed.connect(func(t: String) -> void: _draft[f[0]] = t)
		var l := Kit.label(f[1], 16, 450, true)
		l.custom_minimum_size.x = 104
		into.add_child(Kit.row([l, e]))
	into.add_child(Kit.words("Size 24 means that machines with the same first three numbers find each other directly. Everything else goes to the gateway, the router’s own address."))
	into.add_child(Kit.button("Use this address", func() -> void: _save(id), "Main"))
func _save(id: String) -> void:
	var from := game.network.suggest(id)
	var h := { mode = "static", ip = str(_draft.get("ip", from.ip)).strip_edges(), prefix = str(_draft.get("prefix", from.prefix)).to_int(), gw = str(_draft.get("gw", from.gw)).strip_edges() }
	if App.did(game.network.set_host(id, h), "Saved."): _draft = {}

func _port(into: VBoxContainer, ref: String) -> void:
	var net := game.network
	var d := game.gear.owner(ref)
	if not d or game.kind(d).passes != "network" or net.managed() or not NetworkPart.carries(game.gear.port(ref)) or net.is_wan(ref): return
	var now: int = game.gear.port(ref).get("network", 0) if game.gear.port(ref).get("network", 0) else net.data.port.get(ref, 0)
	_heading(into, "Network on this port")
	into.add_child(_nets(now, func(v: int) -> void: App.did(net.set_port(ref, v)), [[0, "Automatic"], [Net.TRUNK, "All of them"]]))
	if now == Net.TRUNK: into.add_child(Kit.words("For a cable to another switch or a router. A server doesn’t understand it."))

# ---------- the street ----------

func _internet(into: VBoxContainer) -> void:
	var lines := game.network.exposure()
	if not lines: into.add_child(Kit.words("No line comes in yet.")); return
	for l: Dictionary in lines:
		if "breakin" in l.stops: into.add_child(Kit.fact(l.name, "Checked", Look.c.good_ink)); continue
		into.add_child(Kit.fact(l.name, "Open", Look.c.warn_ink))
		var g: Dictionary = l.gap.breakin
		into.add_child(Kit.words("%s %s" % [g.get("text", ""), g.get("fix", "")]))
		if g.get("cable", ""): into.add_child(Kit.button("Show that cable", func() -> void: App.show_thing(g.cable), "Tint"))
	if lines.any(func(l: Dictionary) -> bool: return "breakin" not in l.stops): into.add_child(Kit.button("See firewalls in the shop", func() -> void: App.open_sheet("shop")))

func _street(into: VBoxContainer, d: Dictionary) -> void:
	var net := game.network
	if net.data.cut.has(d.id): into.add_child(Kit.words("A digger cut this line in the street. The carrier mends it in %d hours." % ceili(net.data.cut[d.id]), false)); return
	if game.part("hackers").flooded(d.id):
		into.add_child(Kit.words("Somebody pours rubbish into this line, so everybody on it is slow. Hang up and dial again to lose them.", false))
		into.add_child(Kit.button("Dial again", func() -> void: App.did(game.part("hackers").restart_line(d.id), "The line is clean."), "Main"))
	for l: Dictionary in net.lines(): if l.id == d.id: into.add_child(Kit.fact("This line", "Used now" if l.used else "Ready to take over"))
	for l: Dictionary in net.exposure(): if l.line == d.id: into.add_child(Kit.fact("Firewall", "Checks it" if "breakin" in l.stops else "None", Look.c.good_ink if "breakin" in l.stops else Look.c.warn_ink))

const WORDS := { breakin = "break-ins", flood = "floods", clever = "clever attacks" }
func _wall(into: VBoxContainer, d: Dictionary) -> void:
	var net := game.network
	var k := game.kind(d)
	var box: FirewallPart = game.part("firewall")
	var knows := box.knows(d)
	into.add_child(Kit.fact("Stops", ", ".join(knows.map(func(a: String) -> String: return WORDS[a])) if knows else "Nothing now", Look.c.ink if knows else Look.c.warn_ink))
	if box.missed(d): into.add_child(Kit.words("Its software is too old to know %s." % " and ".join(box.missed(d).map(func(a: String) -> String: return WORDS[a])), false))
	into.add_child(Kit.fact("Checks", "%d Gb/s" % k.get("checks", 1.0)))
	for i in net.pairs(d).size():
		var s := net.pair_state(d, i)
		var word: String = { green = "Checking", amber = "Wrong", red = "Broken", off = "Not in use" if not s.half else "Half connected" }[s.light]
		into.add_child(Kit.fact("Line %d" % (i + 1), word, Look.c.good_ink if s.light == "green" else Look.c.warn_ink if s.light != "off" or s.half else Look.c.soft))
		if s.light != "green" and (s.half or s.light == "amber"): into.add_child(Kit.words(s.text, false))
		if s.light == "amber": into.add_child(Kit.button("Swap the two cables", func() -> void: App.did(net.swap_pair(d.id, i)), "Main"))
	_wall_more(into, d, box)
	if box.wear(d.id) > 0.05 or box.on_last_half(d.id) or d.broken:
		into.add_child(Kit.fact("Worn", "Runs on its last half" if box.on_last_half(d.id) else "%d%%, by warm air" % roundi(box.wear(d.id) * 100), Look.c.warn_ink if box.wear(d.id) > 0.7 or box.on_last_half(d.id) else Look.c.ink))
		into.add_child(Kit.button("Put new parts in for %s" % MoneyPart.euro(box.service_price(d.id)) if game.rules.money else "Put new parts in", func() -> void: App.did(box.service(d.id), "As good as new."), "Main" if d.broken else ""))

func _wall_more(into: VBoxContainer, d: Dictionary, box: FirewallPart) -> void:
	var n: int = box.data.count.get(d.id, 0)
	into.add_child(Kit.button("What it stopped: %s" % (str(n) if n else "nothing yet"), func() -> void: App.open_sheet("firewall"), "Tint"))
	var mine: int = box.own(d.id).list.size()
	into.add_child(Kit.button("Your own rules: %s" % ("none" if not mine else "off" if not box.own(d.id).on else str(mine)), _unfold.bind("rules " + d.id), "Main" if _open == "rules " + d.id else ""))
	if _open == "rules " + d.id: _rules(into, d.id, box)
	if game.rules.firewall_updates == "hand":
		var days := floori(box.age(d))
		into.add_child(Kit.fact("Software", "New" if days < 1 else "%d %s old" % [days, "day" if days == 1 else "days"], Look.c.warn_ink if box.missed(d) or box.days_left(d) < 14 else Look.c.ink))
		if days >= 1 and game.power.running(d): into.add_child(Kit.button("Update it", func() -> void: App.did(box.update(d.id), "It starts again with new software."), "Main" if box.missed(d) else ""))
		into.add_child(Kit.toggle("Update every month by itself", box.data.auto.has(d.id), func(on: bool) -> void: box.set_auto(d.id, on)))
	var second: Dictionary = game.part("patching").stand_in(d.id)
	if second: into.add_child(Kit.button("Let %s stand in when this one stops" % second.name, func() -> void: App.did(game.part("patching").add_stand_in(d.id), "Two ways out now. Each firewall checks one.")))

## Each rule in words with a cross, and one line to make a new one.
func _rules(into: VBoxContainer, id: String, box: FirewallPart) -> void:
	var o := box.own(id)
	into.add_child(Kit.words("Without rules it lets everything good through. The first rule that fits counts."))
	if o.list: into.add_child(Kit.toggle("Use these rules", o.on, func(on: bool) -> void: App.did(box.set_own(id, on))))
	for i: int in o.list.size():
		var l := Kit.stretch(Kit.words(box.say(o.list[i]), false))
		into.add_child(Kit.row([l, Kit.button("Remove", func() -> void: App.did(box.drop_rule(id, i)))]))
	_heading(into, "New rule")
	var what: String = _draft.get("what", "in no")
	into.add_child(Kit.choice([["in no", "No visitors"], ["in yes", "Visitors welcome"], ["out no", "Stay inside"], ["out yes", "May go outside"]], what, func(v: String) -> void: _draft.what = v; App.selected_changed.emit()))
	var who: String = _draft.get("who", "")
	var options := [["", "Everybody"]]
	if not game.network.managed(): options += game.network.nets().map(func(v: Dictionary) -> Array: return ["net:%d" % v.id, v.name])
	for d: Dictionary in game.devices(): if not game.gear.is_strip(d) and d.rack and not game.kind(d).passes and game.network.net().iface(d.id): options.append([d.id, d.name])
	into.add_child(Kit.choice(options, who, func(v: String) -> void: _draft.who = v; App.selected_changed.emit()))
	into.add_child(Kit.button("Add this rule", func() -> void:
		if App.did(box.add_rule(id, who, what.get_slice(" ", 0), what.ends_with("yes"))): _draft = {}
		App.selected_changed.emit(), "Main"))

# ---------- Wi-Fi ----------

func _access_point(into: VBoxContainer, d: Dictionary) -> void:
	var w: WirelessPart = game.part("wireless")
	var n := w.next_step(d.id)
	var near_: bool = game.devices().any(func(x: Dictionary) -> bool: return x.rack != "" and game.kind(x).get("feeds", 0.0) > 0)
	var plugged: bool = game.gear.far_end(game.network.ports(d)[0]) != "" and n.step not in ["buy", "move"]
	var ready: bool = near_ and n.step in ["", "plug"]
	into.add_child(NetChain.new([
		{ art = "ap", name = "Access point", done = true, on = game.power.running(d) }, { art = "poe", name = "PoE switch", done = plugged }, { art = "compute", name = "Your servers", done = ready }]))
	if n.text: into.add_child(Kit.words(n.text, false))
	if n.button: into.add_child(Kit.button(n.button, func() -> void: App.did(w.do_step(d.id)), "Main"))
	if App.view != "wifi": into.add_child(Kit.button("Show it on the floor plan", func() -> void: App.go("wifi"); App.show_thing(d.id), "", "wifi"))
	var away := Kit.button("Unplug it", func() -> void: App.did(game.gear.unplug_all(d.id))) if game.gear.cables_of(d.id) else Kit.button("Sell for %s" % MoneyPart.euro(game.kind(d).price / 2) if game.rules.money else "Throw away", func() -> void: App.did(game.gear.sell(d.id)))
	if not game.power.running(d): into.add_child(away); return
	var s := w.settings(d.id)
	var here: Array = w.air().keys().filter(func(c: String) -> bool: return w.air()[c].get("ap", "") == d.id)
	into.add_child(Kit.fact("On this Wi-Fi", "Nobody" if not here else ", ".join(here.map(func(c: String) -> String: return w.data.clients[c].name))))
	_heading(into, "Band")
	into.add_child(Kit.choice([[5, "5 GHz, fast"], [2, "2.4 GHz, far"]], s.band, func(v: int) -> void: w.tune(d.id, { band = v, ch = Wifi.BAND[v].ch[0] })))
	_heading(into, "Channel")
	into.add_child(Kit.choice(Wifi.BAND[s.band].ch.map(func(c: int) -> Array: return [c, str(c)]), s.ch, func(v: int) -> void: w.tune(d.id, { ch = v })))
	_heading(into, "Power")
	into.add_child(Kit.choice([[5.0, "Low"], [11.0, "Middle"], [17.0, "High"], [23.0, "Highest"]], s.pw, func(v: float) -> void: w.tune(d.id, { pw = v })))
	var twins := w.aps().filter(func(o: Dictionary) -> bool: return o.id != d.id and game.power.running(o) and w.place(o.id).get("room") == w.place(d.id).get("room") and w.settings(o.id).band == s.band and w.settings(o.id).ch == s.ch)
	if twins: into.add_child(Kit.words("%s uses the same channel, so they take turns and both are slower." % twins[0].name))
	into.add_child(away)

func _person(into: VBoxContainer, id: String) -> void:
	var a: Dictionary = game.part("wireless").air().get(id, {})
	if not a:
		into.add_child(Kit.words("Hears no Wi-Fi here. Move it closer to an access point, or hang one nearby." if game.part("wireless").aps() else "There is no Wi-Fi yet. Buy an access point in the shop.", false))
		return
	into.add_child(Kit.fact("On", game.device(a.ap).name))
	into.add_child(Kit.fact("Signal", "%s (%d dBm)" % [Wifi.word(a.rssi).capitalize(), roundi(a.rssi)]))
	into.add_child(Kit.fact("Speed", "%d Mb/s" % roundi(a.rate)))
	_reach(into, id)

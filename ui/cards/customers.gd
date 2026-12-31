extends CardPart
## On a server: who runs there, and what happens to them if it stops.
func order() -> int: return 20

func fill(into: VBoxContainer, id: String) -> void:
	var d := game.device(id)
	if not d or not game.rules.customers or not d.rack or not game.kind(d).gives: return
	var c: CustomersPart = game.part("customers")
	var on: Array = c.now().on.get(id, [])
	if not on:
		if game.network.online(d): into.add_child(Kit.words("No customer runs here yet."))
		return
	if c.gives(d, "cores") and on.any(func(x: Dictionary) -> bool: return x.what == "cores"): into.add_child(DayChart.make(c.day_of(d), PackedFloat32Array(), c.gives(d, "cores")))
	for x: Dictionary in on:
		var name: String = Clients.who(x.client).name
		into.add_child(Kit.fact(name, CustomersPart.cores(x.n) if x.what == "cores" else "%d TB" % x.n))
	var lost := c.lost_without(id)
	if lost: into.add_child(Kit.words("If this stops, %s offline." % ("one customer goes" if lost.size() == 1 else "%d customers go" % lost.size())))
	else: into.add_child(Kit.words("If this stops, the others take over."))

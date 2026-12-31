extends CardPart
func order() -> int: return 10
func title(id: String) -> String: return game.device(id).get("name", "")

func fill(into: VBoxContainer, id: String) -> void:
	var d := game.device(id)
	if not d: return
	if d.has("floor"): return # an access point hangs on a ceiling: see network.gd
	var k := game.kind(d)
	if game.gear.is_strip(d):
		var s: float = game.power.loads().get(id, 0.0)
		into.add_child(Kit.fact("Carries", "%s of %s" % [PowerPart.text(s), PowerPart.text(game.power.limit(d))]))
		if game.power.tripped(id): into.add_child(Kit.button("Switch the breaker on again", func() -> void: App.did(game.power.reset(id)), "Main"))
		return
	var state := game.power.condition(d)
	var needs := game.network.needs(d)
	if game.power.inlets(d):
		var word: String = { off = "Off", starting = "Starting up", running = "Online" if game.network.online(d) else "Running", dark = "No power", broken = "Broken" }[state]
		into.add_child(Kit.fact("State", word, Look.c.good_ink if state == "running" else Look.c.warn_ink if state in ["dark", "broken"] else Look.c.ink))
		if state == "running": into.add_child(Kit.fact("Uses", PowerPart.text(game.power.watts(d))))
	else: into.add_child(Kit.words(k.about))
	if needs and state != "starting": into.add_child(Kit.words(needs + ".", false))
	var acts: Array = []
	var wants := game.gear.wants(d) if d.rack else []
	if not d.rack:
		var rack: String = App.stage.views.rack.rack().get("id", "")
		acts.append(Kit.button("Put it in the rack", func() -> void: App.did(game.gear.mount(id, rack)), "Main"))
		if not k.fixed: acts.append(Kit.button("Sell for %s" % MoneyPart.euro(game.bench.machine_worth(d)) if game.rules.money else "Throw away", func() -> void: App.did(game.gear.sell(id))))
	else:
		if wants: acts.append(Kit.button("Connect its cables", func() -> void: App.did(game.gear.cable_up(id)), "Main"))
		if game.power.inlets(d):
			if d.on: acts.append(Kit.button("Switch off", func() -> void: App.did(game.power.switch_on(id, false))))
			elif game.power.powered(d): acts.append(Kit.button("Switch on", func() -> void: App.did(game.power.switch_on(id, true)), "" if wants else "Main"))
		if not k.fixed:
			if game.gear.cables_of(id).is_empty(): acts.append(Kit.button("Take it out", func() -> void: App.did(game.gear.unmount(id))))
			else: acts.append(Kit.button("Unplug all", func() -> void: App.did(game.gear.unplug_all(id))))
	if acts: into.add_child(Kit.flow(acts))

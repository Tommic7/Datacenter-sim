extends CardPart
func order() -> int: return 10
func title(id: String) -> String: return game.room.cooler(id).get("name", "")

func fill(into: VBoxContainer, id: String) -> void:
	if not game.room.cooler(id): return
	var s := game.air.cooler(id)
	var on := game.air.cooler_runs(id)
	into.add_child(Kit.fact("State", "Off" if s.off else "Fan stopped" if s.fan else "Blows warm air" if s.comp else "Cooling" if on else "Waiting to start", Look.c.warn_ink if s.fan or s.comp else Look.c.good_ink if on else Look.c.ink))
	if on: into.add_child(Kit.live("Can take away", func() -> String: return PowerPart.text(game.air.cooler_kw(id) * 1000)))
	if s.clog > 0.02: into.add_child(Kit.fact("Filter", "%d%% full" % roundi(s.clog * 100)))
	var acts := []
	if s.off:
		if s.fan or s.comp: acts.append(Kit.button("Repair it", func() -> void: App.did(game.air.repair(id)), "Main"))
		if s.clog > 0.02: acts.append(Kit.button("Fit a new filter", func() -> void: App.did(game.air.clean(id)), "" if acts else "Main"))
	elif s.fan or s.comp or s.clog >= 0.5: into.add_child(Kit.words("Switch it off before you open it."))
	acts.append(Kit.button("Switch on" if s.off else "Switch off", func() -> void: App.did(game.air.switch_cooler(id, s.off)), "" if acts or not s.off else "Main"))
	into.add_child(Kit.flow(acts))

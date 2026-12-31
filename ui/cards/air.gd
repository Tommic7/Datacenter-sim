extends CardPart
## How a rack breathes, and an air outlet on its own.
func order() -> int: return 20
func title(id: String) -> String: return "Air outlet" if ":vent" in id else ""

func fill(into: VBoxContainer, id: String) -> void:
	if ":vent" in id:
		into.add_child(Kit.words("Blows cold air down in front of a rack. Drag it to where it is needed."))
		var v := id.get_slice(":vent", 1)
		into.add_child(Kit.button("Take it away", func() -> void:
			App.select("")
			game.room.set_vent(Vector2i(v.get_slice(",", 0).to_int(), v.get_slice(",", 1).to_int()), false, id.get_slice(":", 0))))
		return
	var r := game.rack(id)
	if not r: return
	if game.water.is_bath(id): into.add_child(Kit.live("Liquid", func() -> String: return "%d°C" % roundi(game.water.fluid(id))))
	else: into.add_child(Kit.live("Air in front", func() -> String:
		var a := game.air.rack(id)
		return "%d°C" % roundi(a.top) if roundi(a.top) == roundi(a.bottom) else "%d to %d°C" % [roundi(a.bottom), roundi(a.top)]))
	for a: Dictionary in game.alerts.about(id): if a.target == id: into.add_child(Kit.words("%s. %s" % [a.title, a.fix], false))
	if game.power.rack_watts(id) <= 0.0: return
	var f := game.power.forecast(id)
	if game.room.room_of(id).feeds.size() > 1: into.add_child(Kit.words("Survives losing one feed." if f.holds and not f.single else "%s would go dark if one feed goes off." % (game.device(f.single[0]).name if f.single.size() == 1 else "%d machines" % f.single.size()) if f.single else "If one feed goes off, the other breaker opens."))
	var acts := []
	if not game.water.is_bath(id) and game.air.tiles(id) * game.rules.vent_air < game.air.need(game.power.rack_watts(id)) and game.air.outlet_spot(id).x >= 0: acts.append(Kit.button("Hang an air outlet", func() -> void: App.did(game.air.add_outlet(id))))
	if game.rules.surge_amps > 0.0:
		var one: bool = game.power.data.order.has(id)
		acts.append(Kit.toggle("Start one by one", one, func(on: bool) -> void: App.did(game.power.one_by_one(id, on))))
	if acts: into.add_child(Kit.flow(acts))

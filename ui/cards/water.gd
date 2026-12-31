extends CardPart
## A cooling unit, and what water does for a rack.
func order() -> int: return 25
func title(id: String) -> String: return game.water.unit(id).get("name", "")

func fill(into: VBoxContainer, id: String) -> void:
	if game.water.unit(id): _unit(into, id)
	elif game.rack(id): _rack(into, id)

func _price(text: String, euro: float) -> String: return "%s for %s" % [text, MoneyPart.euro(euro)] if game.rules.money else text

func _unit(into: VBoxContainer, id: String) -> void:
	var w := game.water
	var u := w.unit(id)
	into.add_child(Kit.words("Pumps cool water to your racks and baths."))
	into.add_child(Kit.live("Water", func() -> String: return "%d°C" % roundi(w.degrees(u.place))))
	into.add_child(Kit.live("Takes away", func() -> String: return "%s of %s" % [PowerPart.text(w.heat(u.place) if w.flows(u.place) else 0.0), PowerPart.text(w.capacity(u.place) * 1000)]))
	into.add_child(Kit.choice(WaterPart.TARGETS, w.target(u.place), func(to: float) -> void: App.did(w.set_target(u.place, to))))
	into.add_child(Kit.words("Costs a lot to cool, and cools air best." if w.target(u.place) < 22 else "Cheap to cool, and still cools air." if w.target(u.place) < 32 else "Cools itself outside for almost nothing. It no longer cools air, and homes pay more for it."))
	into.add_child(Kit.flow([
		Kit.button("Switch on" if u.off else "Switch off", func() -> void: App.did(w.switch_unit(id, u.off)), "Main" if u.off else ""),
		Kit.button("Sell for %s" % MoneyPart.euro(game.rules.unit_price / 2) if game.rules.money else "Take it away", func() -> void: App.did(w.sell_unit(id)))]))

func _rack(into: VBoxContainer, id: String) -> void:
	var w := game.water
	var place: String = game.rack(id).room
	if not w.units_in(place) and not w.data.hoses.has(id): return # nothing to say before there is water here
	if w.data.hoses.has(id): into.add_child(Kit.live("Goes into water", func() -> String: return PowerPart.text(w.takes(id)) if game.rack(id) else ""))
	if w.is_bath(id): return
	var acts := []
	if not w.data.hoses.has(id): acts.append(Kit.button(_price("Connect water hoses", game.rules.hose_price), func() -> void: App.did(w.add_hoses(id))))
	else:
		if not w.data.doors.has(id): acts.append(Kit.button(_price("Hang a cooling door", game.rules.door_price), func() -> void: App.did(w.add_door(id))))
		acts.append(Kit.button("Take the hoses off", func() -> void: App.did(w.remove_hoses(id))))
	into.add_child(Kit.flow(acts))

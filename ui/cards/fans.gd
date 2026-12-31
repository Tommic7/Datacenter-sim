extends CardPart
## How the fans of a machine answer to warmth.
const READY := [["Quiet", [0.25, 0.32, 0.7, 1.0]], ["As built", AirPart.CURVE], ["Cool", [0.6, 0.72, 1.0, 1.0]]]
static var open := false

func order() -> int: return 30

func fill(into: VBoxContainer, id: String) -> void:
	var d := game.device(id)
	if not d or not d.rack or game.gear.is_strip(d) or game.water.in_bath(d) or game.hardware.places(d, "fan").is_empty(): return
	into.add_child(Kit.button("Hide the fan curve" if open else "Fan curve", func() -> void: open = not open; again(), "", "fan"))
	if not open: return
	var c := game.air.curve(id)
	var chart := FanCurve.new(c, func() -> Array: return [game.air.inlet(game.device(id))] if game.device(id) else [])
	chart.picked.connect(func(to: Array) -> void: App.did(game.air.set_curve([id], to)))
	into.add_child(chart)
	into.add_child(Kit.live("Its fans turn at", func() -> String: return "%d%%" % roundi(game.air.fan_speed(game.device(id)) * 100) if game.device(id) else ""))
	var more := game.air.strain(d)
	if more > 2.0: into.add_child(Kit.words("That is slow for this air. It runs %d degrees warmer inside." % roundi(more), false))
	into.add_child(Kit.choice(READY.map(func(r: Array) -> Array: return [r[1], r[0]]), c, func(to: Array) -> void: App.did(game.air.set_curve([id], to))))
	var others := game.devices().filter(func(o: Dictionary) -> bool: return o.id != id and o.kind == d.kind and o.rack and not game.water.in_bath(o) and game.air.curve(o.id) != c)
	if others: into.add_child(Kit.button("The same for %s" % ("one more like it" if others.size() == 1 else "%d more like it" % others.size()), func() -> void: App.did(game.air.set_curve(others.map(func(o: Dictionary) -> String: return o.id), c)), "Tint"))

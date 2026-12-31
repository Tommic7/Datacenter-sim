extends CardPart
## What every outlet of a power strip gives, measured one by one.
func order() -> int: return 20

func fill(into: VBoxContainer, id: String) -> void:
	var d := game.device(id)
	if not d or not game.gear.is_strip(d): return
	var t := game.power.trips_in(d)
	if t < INF: into.add_child(Kit.live("Its breaker opens in", func() -> String:
		var left := game.power.trips_in(game.device(id)) if game.device(id) else INF
		return "%d s" % ceili(left) if left < INF else "not at this load"))
	for q: Dictionary in game.kind(d).ports:
		var ref := GearPart.ref_of(d, q)
		var far := game.gear.far_end(ref)
		if not far: continue
		var m := game.gear.owner(far)
		var name: String = m.get("name", "")
		into.add_child(Kit.live("%s, %s" % [q.label, name] if q.get("label") else name, func() -> String: return PowerPart.text(game.power.outlet_watts(ref))))

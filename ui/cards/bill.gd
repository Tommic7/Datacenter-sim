extends CardPart
## On the switchboard: what the electricity costs, hour by hour, and the way outside.
func order() -> int: return 30

func fill(into: VBoxContainer, id: String) -> void:
	if not game.room.data.rooms.has(id): return
	var g := game.green
	into.add_child(Kit.live("Price of a kWh now", func() -> String: return "€%.2f" % g.price()))
	if g.made(id) > 0 or g.today("made") > 0: into.add_child(Kit.live("You make now", func() -> String: return PowerPart.text(g.made(id) * 1000)))
	var line := Kit.words(_sum())
	if g.hours():
		var chart := BillChart.new(g.hours().duplicate(true))
		chart.picked.connect(func(h: Dictionary) -> void:
			line.text = "%d:00. Used %.1f kWh%s, %s €%.2f." % [h.hour, h.used, ", made %.1f" % h.made if h.made > 0 else "", "earned" if h.cost < 0 else "cost", absf(h.cost)] if h else _sum())
		into.add_child(chart)
		into.add_child(line)
	into.add_child(Kit.button("Go outside", func() -> void: App.go("outside", { room = id }), "Tint", "sun"))

func _sum() -> String:
	var cost := game.green.today("cost")
	var n := game.green.hours().size()
	return "%s €%.2f in the last %s." % ["Earned" if cost < 0 else "Cost", absf(cost), "day" if n >= GreenPart.DAY else "hour" if n < 2 else "%d hours" % n]

extends CardPart
## Following one message through the network, a stop at a time.

func order() -> int: return 10
func title(id: String) -> String: return "Follow a message" if id == "message" else ""

func fill(into: VBoxContainer, id: String) -> void:
	if id != "message": return
	var view: NetworkView = App.stage.views.network
	var r := view.ride
	if not r or not r.stops: return
	if r.asking:
		into.add_child(Kit.words("Tap the machine it should go to.", false))
		into.add_child(Kit.button("Never mind", func() -> void: view.follow(r.from, r.to)))
		return
	var stop: Dictionary = r.stops[r.i]
	var last: bool = r.i == r.stops.size() - 1
	into.add_child(Kit.label("Stop %d of %d" % [r.i + 1, r.stops.size()], 15, 600, true))
	if r.k < 1.0: into.add_child(Kit.words("On its way…", false))
	else:
		into.add_child(Kit.words(stop.text, false))
		if stop.why:
			var why := Kit.words("%s %s" % [stop.why.text, stop.why.fix], false)
			why.add_theme_color_override("font_color", Look.c.warn_ink)
			into.add_child(why)
	var acts := []
	if r.i > 0: acts.append(Kit.button("Back", func() -> void: view.step(-1)))
	if not last or r.k < 1.0: acts.append(Kit.button("Next", func() -> void: view.step(1), "Main"))
	else:
		acts.append(Kit.button("Done", func() -> void: App.select(r.from), "Main"))
		if stop.why:
			var at: String = stop.why.at.get("link", stop.why.at.get("node", ""))
			if App.exists(at): acts.append(Kit.button("Show the problem", func() -> void: App.show_thing(at)))
	acts.append(Kit.button("Send it somewhere else", view.ask_where) if r.i == 0 or last else null)
	into.add_child(Kit.flow(acts.filter(func(b: Variant) -> bool: return b != null)))

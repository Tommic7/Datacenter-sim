extends CardPart
## The card beside a processor up close, see views/socket.
func order() -> int: return 5
func title(id: String) -> String: return "Paste" if id == "paste/" else ""

func fill(into: VBoxContainer, id: String) -> void:
	if id != "paste/": return
	var v: SocketView = App.stage.views.socket
	var d := game.device(v.machine)
	if not d or not v.chip(): return
	if v.state == "done":
		var s: Dictionary = v.chip().get("paste", {})
		var heat: Dictionary = game.inside.look(d.parts, game.kind(d).u, 24.0, 1.0, { flow = FrontPart.lets_through(game.front.now(d)), dust = SalvagePart.dust(d) }).chips.get(v.place, {})
		var bad: bool = InsidePart.shorted(v.chip())
		into.add_child(Kit.label(InsidePart.verdict(s), 17, 600))
		if bad: into.add_child(Kit.words("Liquid metal conducts electricity. The machine will not start like this. Lift the cooler and wipe it off.", false))
		into.add_child(Kit.fact("Covers", "%d%%" % roundi(s.get("cover", 1.0) * 100)))
		if heat: into.add_child(Kit.fact("At full work", "%d °C" % roundi(heat.degrees), Look.c.warn_ink if heat.pace < 0.99 else Look.c.ink))
		into.add_child(Kit.flow([Kit.button("Done", v.back, "Main" if not bad else ""), Kit.button("Lift the cooler", v.lift, "Main" if bad else "")]))
		return
	if v.state == "down": into.add_child(Kit.words("The cooler goes down and the paste spreads.")); return
	var much := v.amount()
	into.add_child(Kit.words("Wipe the old paste off first." if v.wiping else "Squeeze some on with a tap or a stroke. The cooler spreads it when it comes down. The middle gets the hottest."))
	into.add_child(Kit.choice([[false, "Squeeze"], [true, "Wipe"]], v.wiping, func(on: bool) -> void: v.wiping = on; again()))
	if much > 0.0: into.add_child(Kit.button("Wipe it all off", v.clear))
	if not v.wiping:
		into.add_child(Kit.fact("On the chip", "Nothing" if much < 0.02 else "%d%% of a full layer" % roundi(much * 100), Look.c.warn_ink if much > 1.5 else Look.c.ink))
		for p: String in InsidePart.PASTES:
			var s: Dictionary = InsidePart.PASTES[p]
			var why := game.lock_reason(s.lock) if s.lock else ""
			var b := Kit.button("In hand" if p == v.paste else "Free" if not s.price else MoneyPart.euro(s.price) if game.rules.money else "Take", func() -> void: v.paste = p; v.clear(), "Main" if p == v.paste else "Tint")
			b.name = "Use " + s.name
			b.disabled = why != ""
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(s.name, 16, 600), Kit.words(why if why else s.about)], 0)), b], 12))
	into.add_child(Kit.flow([Kit.button("Press the cooler down", v.press_down, "Main"), Kit.button("Back", v.back)]))

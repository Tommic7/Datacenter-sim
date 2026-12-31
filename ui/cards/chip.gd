extends CardPart
func order() -> int: return 5
func view() -> ChipView: return App.stage.views.chip
func title(id: String) -> String: return "Your own chip" if id == "chip/" else ""
func fill(into: VBoxContainer, id: String) -> void:
	if id != "chip/": return
	var v := view()
	var chips: ChipsPart = game.part("chips")
	var r := v.report()
	var kinds := Kit.flow([], 6)
	for b: String in ChipsPart.BLOCKS:
		var one := Swatches.swatch(ChipView.INK[b], ChipsPart.BLOCKS[b].name, v.block == b, func() -> void: v.block = b; App.selected_changed.emit())
		one.text = ChipsPart.BLOCKS[b].name
		for s: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]: one.add_theme_color_override(s, Look.ink_on(Color(ChipView.INK[b])))
		kinds.add_child(one)
	into.add_child(kinds)
	into.add_child(Kit.words(ChipsPart.BLOCKS[v.block].about))
	into.add_child(Kit.fact("Cores", str(r.cores)))
	into.add_child(Kit.fact("Speed of one core", "%d%%" % roundi(r.speed * 100)))
	if r.graphics: into.add_child(Kit.fact("Graphics", str(r.graphics)))
	if r.encryption: into.add_child(Kit.fact("Encryption", "Yes"))
	into.add_child(Kit.fact("Uses at most", PowerPart.text(r.max), Look.c.warn_ink if r.max > ChipsPart.SOCKET else Look.c.ink))
	into.add_child(Kit.fact("Price of one", MoneyPart.euro(r.price)))
	into.add_child(Kit.fact("Come out of the factory good", "%d%%" % roundi(r.good * 100)))
	if r.slowed < 0.995: into.add_child(Kit.words("Glowing blocks are too hot. The whole chip runs at %d%% to save them." % roundi(r.slowed * 100), false))
	if r.fed < 0.995: into.add_child(Kit.words("Its cores wait for memory. One cache block feeds four blocks of cores.", false))
	if r.why: into.add_child(Kit.words(r.why, false))
	into.add_child(Kit.column([Kit.label("Size", 15, 600, true), Kit.choice(range(ChipsPart.SMALLEST, ChipsPart.LARGEST + 1).map(func(n: int) -> Array: return [n, str(n)]), v.side, func(n: int) -> void: v.set_side(n))], 6))
	var name := Kit.field(v.chip_name, "Name of your chip", func(t: String) -> void: v.chip_name = t.strip_edges())
	name.text_changed.connect(func(t: String) -> void: v.chip_name = t.strip_edges())
	into.add_child(name)
	var make := Kit.button("Make it for %s" % MoneyPart.euro(game.part("chips").fee()) if game.rules.money else "Make it", func() -> void:
		if App.did(chips.make(v.chip_name, v.side, v.cells), "%s is ready for your machines." % v.chip_name): App.go("bench"), "Main")
	make.disabled = r.why != ""
	into.add_child(Kit.flow([make, Kit.button("Back to the workbench", func() -> void: App.go("bench"))]))

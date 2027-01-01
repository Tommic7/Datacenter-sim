extends CardPart
## Another sort or length for a cable, its label, and keeping it as a preset.
static var shown := false
const USES := { "network": "network cables", "uplink": "fibres", "manage": "management cables" }

func order() -> int: return 40
func fill(into: VBoxContainer, id: String) -> void:
	var c := game.cable(id)
	if not c: return
	var w := game.wiring
	into.add_child(Kit.fact("Sort", w.rating(c).name))
	into.add_child(Kit.fact("Length", _metres(w.length_of(c)) + ("" if c.spec.get("length") else ", automatic")))
	if w.wire_speed(c) < INF: into.add_child(Kit.words("Its wires are in the wrong order, so it is %s." % ("dead" if w.wire_speed(c) == 0 else "slow"), false))
	into.add_child(Kit.field(c.label, "Label on both ends", func(t: String) -> void: App.did(game.looks.label(id, t))))
	into.add_child(Kit.toggle("Choose another cable", shown, func(on: bool) -> void: shown = on; App.selected_changed.emit()))
	into.add_child(Kit.button("Look inside", func() -> void: App.stage.go("cord", { cable = id, fit = true })))
	if not shown: return
	into.add_child(Kit.button("Design your own cable", func() -> void: App.stage.go("cord", { make = true, fit = true })))
	var sorts := w.sorts_for(c.a, c.b)
	if sorts.size() > 1:
		into.add_child(Kit.choice(sorts.map(func(s: String) -> Array: return [s, WiringPart.SORTS[s].name]), w.sort_of(c), func(s: String) -> void: App.did(w.change(id, { sort = s }))))
		into.add_child(Kit.words(w.rating(c).about))
	var metres := w.need(c.a, c.b)
	var lengths := [[0.0, "Automatic"]] + w.lengths(w.sort_of(c), metres).filter(func(l: float) -> bool: return l <= w.rating(c).reach).slice(0, 6).map(func(l: float) -> Array: return [l, _metres(l)])
	into.add_child(Kit.choice(lengths, c.spec.get("length", 0.0), func(l: float) -> void: App.did(w.change(id, { length = l }))))
	into.add_child(Kit.words("A new cable costs %s." % MoneyPart.euro(w.price_of(c))))
	var use := w.use_of(c.a, c.b)
	var words: String = USES.get(use, "cords on " + use)
	into.add_child(Kit.button("New %s like this one" % words, func() -> void: _follow(c, use, words)))
	if w.data.uses.has(use): into.add_child(Kit.button("New %s as usual again" % words, func() -> void: App.did(w.drop_preset(w.data.uses[use]), "Back to the usual cable.")))

func _follow(c: Dictionary, use: String, words: String) -> void:
	var choice := { paint = c.paint }
	for f: String in ["sort", "length", "stripe", "plug_a", "plug_b"]: if c.spec.has(f): choice[f] = c.spec[f]
	if game.wiring.data.uses.has(use): game.wiring.drop_preset(game.wiring.data.uses[use])
	var r := game.wiring.save_preset(words.capitalize(), c.type, choice)
	if App.did(r): App.did(game.wiring.follow(use, r.preset), "From now on, new %s look like this one." % words)

static func _metres(l: float) -> String: return "%s m" % (str(l) if l < 1 else str(int(l)))

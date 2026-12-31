extends Sheet
## What you have proved, what you can learn, and where you can move to.

const PAGES := [["proofs", "Proofs"], ["research", "Research"], ["places", "Places"]]
const BRANCHES := { machines = "Machines", power = "Power", network = "Network", cooling = "Cooling", automation = "Automation" }
var page := "proofs"

func title() -> String: return "Progress"
func icon() -> String: return "progress"
func order() -> int: return 40
func badge() -> int: return game.part("research").data.picks
func in_dock() -> bool: return game.rules.customers

func fill(into: VBoxContainer) -> void:
	into.add_child(Kit.choice(PAGES, page, func(p: String) -> void: page = p; App.sheet_changed.emit()))
	call("_" + page, into)

func _proofs(into: VBoxContainer) -> void:
	var r: RecordPart = game.part("record")
	if r.running():
		into.add_child(Kit.words("Running now: %s" % r.tests[r.running()].name, false))
		into.add_child(Kit.button("Stop the test", r.stop, "Main"))
		return
	into.add_child(Kit.words("Break something on purpose, while customers watch. What works goes on your record, and you may promise it to anybody."))
	if r.data.last and not r.data.last.passed:
		var l := Kit.words("Last time: " + r.data.last.why, false)
		l.add_theme_color_override("font_color", Look.c.warn_ink)
		into.add_child(l)
	for t: String in r.tests:
		var why := r.cannot(t)
		var about: Array = [Kit.label(r.tests[t].name, 17, 600), Kit.words(why if why and not r.passed(t) else r.tests[t].about)]
		if r.passed(t):
			var done := Kit.label("Proved on day %d" % (int(r.data.proofs[t]) / 24 + 1), 15, 600)
			done.add_theme_color_override("font_color", Look.c.good_ink)
			about.append(done)
		var go := Kit.button("Again" if r.passed(t) else "Try it", func() -> void: _try(t), "" if r.passed(t) else "Tint")
		go.name = "Try " + r.tests[t].name
		go.disabled = why != ""
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		into.add_child(Kit.row([Kit.stretch(Kit.column(about, 2)), go], 14))

## The sheet closes, so the player sees it happen.
func _try(t: String) -> void:
	var r: RecordPart = game.part("record")
	var hit: Array = r.tests[t].steps.call()
	if not App.did(r.start(t), "Test: %s" % r.tests[t].name): return
	if r.running() and hit and game.device(hit[0][1]): App.show_thing(hit[0][1])
	elif r.running(): App.close_sheet()

func _research(into: VBoxContainer) -> void:
	var r: ResearchPart = game.part("research")
	var n: int = r.data.picks
	into.add_child(Kit.words("You can learn %s." % ("one thing" if n == 1 else "%d things" % n) if n else "Do something for the first time, and you can learn one thing here: prove something, keep a new promise, let a customer grow or move into a new place.", false))
	for branch: String in ResearchPart.TREE:
		var items := r.shown(branch)
		if not items: continue
		into.add_child(Kit.label(BRANCHES[branch], 17, 650))
		var known := items.filter(func(i: Array) -> bool: return r.data.known.has(i[0]))
		var next := items.filter(func(i: Array) -> bool: return not r.data.known.has(i[0]))
		if known: into.add_child(Kit.row([_tick(), Kit.stretch(Kit.words(", ".join(known.map(func(i: Array) -> String: return i[1]))))], 8))
		if not next: continue
		var b := Kit.button("Learn", func() -> void: App.did(r.learn(next[0][0]), "You learned: %s." % next[0][1]), "Tint")
		b.name = "Learn " + next[0][1]
		b.disabled = r.cannot(next[0][0]) != ""
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(next[0][1], 16, 600), Kit.words(next[0][2])], 0)), b], 14))
		if next.size() > 1: into.add_child(Kit.words("Then: %s%s" % [", ".join(next.slice(1, 3).map(func(i: Array) -> String: return i[1])), " and %d more" % (next.size() - 3) if next.size() > 3 else ""]))

func _tick() -> TextureRect:
	var t := TextureRect.new()
	t.texture = Icons.picture("check")
	t.modulate = Look.c.good_ink
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(20, 22)
	t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return t

func _places(into: VBoxContainer) -> void:
	var p: PlacesPart = game.part("places")
	into.add_child(Kit.label("Yours", 17, 650))
	for r: Dictionary in game.room.rooms():
		var racks := game.room.racks_in(r.id)
		var go := Kit.button("Go there", func() -> void:
			App.close_sheet()
			App.go("room", { room = r.id }))
		go.name = "Go to " + r.name
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(r.name, 16, 600), Kit.words("%d %s. Rent %s a month." % [racks.size(), "rack" if racks.size() == 1 else "racks", MoneyPart.euro(PlacesPart.OFFER.get(r.sort, { rent = 0 }).rent * game.rules.rent)])], 0)), go], 14))
	into.add_child(Kit.label("For rent", 17, 650))
	into.add_child(Kit.words("You keep what you have. Any order is fine."))
	for sort: String in PlacesPart.OFFER:
		if sort == "closet": continue
		var o: Dictionary = PlacesPart.OFFER[sort]
		var b := Kit.button(MoneyPart.euro(o.price) if game.rules.money else "Take", func() -> void:
			var got := p.open(sort)
			if App.did(got, "The %s is yours." % RoomPart.PLACES[sort].name.to_lower()): App.close_sheet(); App.go("room", { room = got.room }), "Tint")
		b.name = "Rent " + RoomPart.PLACES[sort].name
		b.disabled = p.cannot(sort) != ""
		b.custom_minimum_size.x = 92
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(RoomPart.PLACES[sort].name, 16, 600), Kit.words("%s Rent %s a month." % [o.about, MoneyPart.euro(o.rent * game.rules.rent)])], 0)), b], 14))

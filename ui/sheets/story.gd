extends Sheet
## What went wrong: the chain of causes from rules/parts/story.gd. It never opens by itself. App offers it once
## everything is back, and the card of a machine that is down leads here too.

func title() -> String: return "What went wrong"
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	var chains: Array = game.part("story").chains()
	if not chains:
		into.add_child(Kit.words("Everything is fine, and nothing went down lately."))
		return
	into.add_child(Kit.words(_whom(chains)))
	for i in chains.size():
		if i: into.add_child(Kit.label("Something else, apart from that", 17, 600))
		var steps: Array = chains[i].steps
		var list := Kit.column([], 0)
		for n in steps.size(): list.add_child(_step(steps[n], n, steps.size()))
		into.add_child(list)
		if chains[i].tip:
			var field := PanelContainer.new()
			field.theme_type_variation = "Field"
			field.add_child(Kit.column([Kit.label("Next time", 15, 600, true), Kit.words(chains[i].tip, false)], 2))
			into.add_child(field)

func _whom(chains: Array) -> String:
	var hurt := []
	var left := []
	for c: Dictionary in chains:
		hurt.append_array(c.hurt)
		left.append_array(c.left)
	var who := "Something was" if not hurt else str(hurt[0]) + " was" if hurt.size() == 1 else "%s and %s were" % hurt if hurt.size() == 2 else "%d customers were" % hurt.size()
	var said := "It is still going on." if not chains[0].over else "%s offline for %s." % [who, _time(chains[0].seconds)]
	return said + (" %s left." % " and ".join(left) if left else "")

static func _time(s: float) -> String:
	if s < 90: return "a moment" if s < 1.5 else "%d seconds" % roundi(s)
	return "%d minutes" % roundi(s / 60)

## One line of the chain. Tapping it leads to the thing it is about.
func _step(s: Dictionary, n: int, of: int) -> Control:
	var rail := Control.new()
	rail.custom_minimum_size.x = 22
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.draw.connect(func() -> void:
		var pen := Pen.new(rail)
		var at := Vector2(11, 22)
		if n > 0: pen.line(Vector2(11, 0), at, Look.c.line, 2)
		if n < of - 1: pen.line(at, Vector2(11, rail.size.y), Look.c.line, 2)
		pen.circle(at, 6, Look.c.warn if n == 0 else Look.c.soft))
	var to := _target(s.at)
	var text: String = s.text
	var b := Kit.button(text, func() -> void: if to.is_valid(): to.call(), "Bare")
	b.name = "Step %d" % (n + 1)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if to.is_valid():
		b.tooltip_text = "Show it"
		b.icon = Icons.picture("M9 6l6 6-6 6")
		b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_theme_constant_override("icon_max_width", 18)
	else: b.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.focus_mode = Control.FOCUS_NONE
	var line := Kit.column([b], 0)
	if s.after >= 1.5:
		var later := Kit.label("%s later" % _time(s.after), 14, 450, true)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 14)
		m.add_child(later)
		line.add_child(m)
		line.move_child(m, 0)
	return Kit.row([rail, Kit.stretch(line)], 2)

func _target(at: Dictionary) -> Callable:
	var id: String = str(at.get("id", ""))
	if at.get("on") == "feed":
		for d: Dictionary in game.devices(): if d.kind == "strip" and game.power.feed_of(d) == id: return App.show_thing.bind(d.id)
	return App.show_thing.bind(id) if id and App.exists(id) else Callable()

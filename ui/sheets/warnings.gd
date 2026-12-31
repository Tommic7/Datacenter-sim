extends Sheet
## Everything that wants attention, worst first. It is not in the dock: a button beside the money opens it when there is something.
func title() -> String: return "Needs attention"
func icon() -> String: return "alert"
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	var all := game.alerts.list()
	if not all: into.add_child(Kit.words("Everything is fine."))
	for a: Dictionary in all.slice(0, 40):
		var name := Kit.label(a.title, 17, 600)
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if a.level == 1: name.add_theme_color_override("font_color", Look.c.warn_ink)
		var words := Kit.stretch(Kit.column([name, Kit.words(a.fix)], 2))
		if a.target and App.exists(a.target):
			var show := Kit.button("Show", func() -> void: App.show_thing(a.target), "Tint")
			show.name = "Show " + a.id.validate_node_name()
			show.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			into.add_child(Kit.row([words, show], 12))
		else: into.add_child(words)
	if all.size() > 40: into.add_child(Kit.words("And %d more." % (all.size() - 40)))

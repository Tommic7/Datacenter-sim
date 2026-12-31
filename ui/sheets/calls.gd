extends Sheet
## People who ask for help. Everything in here is optional, and nobody minds waiting.
func title() -> String: return "Calls"
func icon() -> String: return "M5 5h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-7l-5 4v-4H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zM8 11h.01M12 11h.01M16 11h.01"
func order() -> int: return 60

func fill(into: VBoxContainer) -> void:
	var part: RecoverPart = game.part("recover")
	into.add_child(Kit.words("People who need help. Nobody is in a hurry."))
	for j: Dictionary in part.waiting(): _call(into, j, "Go on" if part.data.jobs.has(j.id) else "Help", j.says)
	var done := part.finished()
	if done:
		into.add_child(Kit.label("Saved", 15, 600, true))
		for j: Dictionary in done: _call(into, j, "Look", j.thanks)

func _call(into: VBoxContainer, j: Dictionary, word: String, says: String) -> void:
	var b := Kit.button(word, func() -> void: App.go("recover", { job = j.id, fit = true }); App.select("lost-file"), "Tint")
	b.name = "%s %s" % [word, j.id]
	b.custom_minimum_size.x = 84
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var name := Kit.words("%s, %s" % [j.who, j.what], false)
	name.add_theme_font_override("font", Pen.weight(600))
	into.add_child(Kit.row([Kit.stretch(Kit.column([name, Kit.words(says)], 2)), b], 14))

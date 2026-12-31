extends Sheet
## On a phone: what did not fit in the dock.
func title() -> String: return "More"
func in_dock() -> bool: return false
func fill(into: VBoxContainer) -> void:
	for i: Dictionary in App.shell.dock_items().slice(Shell.MOST - 1):
		var b := Kit.button(i.title + ("  %d" % i.badge if i.get("badge", 0) else ""), func() -> void: App.close_sheet(); App.shell.open(i), "", i.icon)
		b.name = "Dock " + i.title
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 52
		into.add_child(b)

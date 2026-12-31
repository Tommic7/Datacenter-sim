extends Sheet
func title() -> String: return "Keyboard shortcuts"
func in_dock() -> bool: return false
func fill(into: VBoxContainer) -> void:
	for k in Keys.all(): if k.name: into.add_child(Kit.fact(k.text, k.name))
	into.add_child(Kit.fact("Open what is in the bar below", "1 to %d" % mini(9, App.shell.dock_items().size())))

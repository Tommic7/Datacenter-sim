extends CardPart
func order() -> int: return 92
func fill(into: VBoxContainer, id: String) -> void:
	if not game.rack(id) or not game.gear.in_rack(id).any(func(d: Dictionary) -> bool: return not game.kind(d).fixed): return
	var name := Kit.field("", "Name for a copy in the shop", func(t: String) -> void: _save(id, t))
	into.add_child(Kit.column([Kit.label("Keep this rack as a template", 15, 600, true), Kit.row([name, Kit.button("Keep", func() -> void: _save(id, name.text), "Tint")])], 6))
func _save(id: String, name: String) -> void:
	var t: TemplatesPart = game.part("templates")
	App.did(t.save(id, name), "%s is in the shop now." % name.strip_edges())

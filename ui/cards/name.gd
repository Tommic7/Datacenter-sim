extends CardPart
## The name of a rack or a machine, changed on the card itself.
func order() -> int: return 90
func fill(into: VBoxContainer, id: String) -> void:
	var thing: Dictionary = game.device(id) if game.device(id) else game.rack(id)
	if not thing or (game.device(id) and (game.gear.is_strip(thing) or game.kind(thing).fixed)): return
	into.add_child(Kit.field(thing.name, "Name", func(t: String) -> void: game.gear.rename(id, t)))

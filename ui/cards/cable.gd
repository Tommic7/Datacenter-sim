extends CardPart
func order() -> int: return 10
func title(id: String) -> String: return Catalog.CABLE[game.cable(id).type].name if game.cable(id) else ""

func fill(into: VBoxContainer, id: String) -> void:
	var c := game.cable(id)
	if not c: return
	for ref: String in [c.a, c.b]: into.add_child(Kit.words(game.gear.port_name(ref), false))
	into.add_child(Kit.button("Unplug", func() -> void: App.did(game.gear.unplug(id)); App.select("")))

extends CardPart
func order() -> int: return 10
func title(id: String) -> String: return game.gear.port_name(id) if ":" in id and game.gear.port(id) else ""

func fill(into: VBoxContainer, id: String) -> void:
	if not ":" in id or not game.gear.port(id): return
	into.add_child(Kit.words("Drag from here, or tap a ringed port, to hang a cable."))
	var to := game.gear.best_port(id)
	if to: into.add_child(Kit.button("Connect to %s" % game.gear.port_name(to), func() -> void: App.stage.views.rack.join(id, to), "Main"))

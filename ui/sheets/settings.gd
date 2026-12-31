extends Sheet
func title() -> String: return "Settings"
func icon() -> String: return "settings"
func order() -> int: return 1000
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	_part(into, "Look", Kit.choice(Look.LOOKS.keys().map(func(l: String) -> Array: return [l, Look.LOOKS[l].name]), Player.get_set("look"), _to("look")))
	_part(into, "Light", Kit.choice([["auto", "Follow the device"], ["day", "Day"], ["night", "Night"]], Player.get_set("night"), _to("night")))
	_part(into, "Drawing", Kit.flow([Kit.toggle("Shading", Player.get_set("shading"), _to("shading")), Kit.toggle("Less movement", Player.get_set("calm"), _to("calm"))]))
	_part(into, "Size of text and buttons", Kit.choice([[0.9, "Small"], [1.0, "Normal"], [1.15, "Large"], [1.3, "Larger"]], Player.get_set("text"), _to("text")))
	var modes := Modes.LIST.keys().map(func(m: String) -> Array: return [m, Modes.LIST[m].name])
	_part(into, "How you play", Kit.choice(modes, game.state.mode, func(m: String) -> void: game.set_mode(m)))
	into.add_child(Kit.words(Modes.LIST[game.state.mode].about))
	into.add_child(Kit.flow([Kit.button("Change single rules", func() -> void: App.open_sheet("own_rules")), Kit.button("Your company", func() -> void: App.open_sheet("company"))]))
	into.add_child(Kit.button("Start a new game", func() -> void: App.open_sheet("new_game")))

func _to(name: String) -> Callable: return func(v: Variant) -> void: Player.change(name, v)
func _part(into: VBoxContainer, name: String, c: Control) -> void: into.add_child(Kit.column([Kit.label(name, 15, 600, true), c], 6))

extends Sheet
func title() -> String: return "Settings"
func icon() -> String: return "settings"
func order() -> int: return 1000
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	_part(into, "Look", LookPicker.new())
	_part(into, "Drawing", Kit.flow([Kit.toggle("Shading", Player.get_set("shading"), _to("shading")), Kit.toggle("Textures", Player.get_set("textures"), _to("textures")), Kit.toggle("Roughness", Player.get_set("roughness"), _to("roughness")), Kit.toggle("Less movement", Player.get_set("calm"), _to("calm"))]))
	_part(into, "Size of text and buttons", Kit.choice([[0.9, "Small"], [1.0, "Normal"], [1.15, "Large"], [1.3, "Larger"], [1.55, "Largest"]], Player.get_set("text"), _to("text")))
	_part(into, "Sound", Kit.choice([[0.0, "Off"], [0.45, "Quiet"], [0.7, "Normal"], [1.0, "Loud"]], Player.get_set("sound"), _to("sound")))
	if Player.get_set("sound"): into.add_child(Kit.flow([Kit.toggle("Machines", Player.get_set("hear_machines"), _to("hear_machines")), Kit.toggle("Cooling", Player.get_set("hear_rooms"), _to("hear_rooms")), Kit.toggle("Clicks and switches", Player.get_set("hear_hands"), _to("hear_hands"))]))
	var comfort := [Kit.toggle("Wait while I do something else", Player.get_set("wait"), _to("wait"))]
	if OS.has_feature("mobile"): comfort.append(Kit.toggle("Vibration", Player.get_set("buzz"), _to("buzz")))
	else: comfort.append(Kit.button("Keyboard shortcuts", func() -> void: App.open_sheet("keys")))
	_part(into, "Comfort", Kit.flow(comfort))
	if game.state.mode == "sandbox": into.add_child(Kit.words("You are in the sandbox. Nothing here changes your own game."))
	else: into.add_child(Kit.button("Try things on a copy of my game", preload("res://ui/sheets/sandbox.gd").enter))
	var modes := Modes.LIST.keys().filter(func(m: String) -> bool: return (m == "sandbox") == (game.state.mode == "sandbox")).map(func(m: String) -> Array: return [m, Modes.LIST[m].name])
	_part(into, "How you play", Kit.choice(modes, game.state.mode, func(m: String) -> void: game.set_mode(m)))
	into.add_child(Kit.words(Modes.LIST[game.state.mode].about))
	into.add_child(Kit.flow([Kit.button("Change single rules", func() -> void: App.open_sheet("own_rules")), Kit.button("Your company", func() -> void: App.open_sheet("company"))]))
	into.add_child(Kit.button("Start a new game", func() -> void: App.open_sheet("new_game")))

func _to(name: String) -> Callable: return func(v: Variant) -> void: Player.change(name, v)
func _part(into: VBoxContainer, name: String, c: Control) -> void: into.add_child(Kit.column([Kit.label(name, 15, 600, true), c], 6))

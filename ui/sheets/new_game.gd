extends Sheet
func title() -> String: return "Start a new game"
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	into.add_child(Kit.words("This replaces the game you have now. Only the sandbox leaves it alone.", false))
	for m: String in Modes.LIST:
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(Modes.LIST[m].name, 17, 600), Kit.words(Modes.LIST[m].about)], 2)), Kit.button("Start", func() -> void: _start(m), "Tint")], 14))
	into.add_child(Kit.button("Keep my game", App.close_sheet))

func _start(mode: String) -> void:
	App.close_sheet()
	if mode == "sandbox": App.save(); App.slot = SandboxPart.SLOT if App.slot else "" # in its own place, so the game you had stays
	game.start(mode)
	App.save()
	App.go("rack", { fit = true })

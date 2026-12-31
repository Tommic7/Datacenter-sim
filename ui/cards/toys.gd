extends CardPart
## The card of water, a magnet or a loose robot in the sandbox.
var wild: WildPart:
	get: return game.part("wild")
func order() -> int: return 10
func _sort(id: String) -> String:
	for what: String in WildPart.THINGS: if wild.data[what].has(id): return what
	return ""
func title(id: String) -> String: return { puddles = "Water", magnets = "Magnet", loose = "Loose robot" }.get(_sort(id), "")
func fill(into: VBoxContainer, id: String) -> void:
	var what := _sort(id)
	if not what: return
	into.add_child(Kit.words({
		puddles = "It throws the breakers of any rack it touches. Open a floor tile and it runs away.",
		magnets = "It spoils disks nearby. At twice the distance it is eight times weaker.",
		loose = "It pulls plugs and presses buttons until you catch it." }[what]))
	into.add_child(Kit.button({ puddles = "Mop it up", magnets = "Take it away", loose = "Catch it" }[what], func() -> void: wild.clear(id); App.select(""), "Main"))

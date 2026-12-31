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
	if game.rack(id) and wild.on(): _rack(into, id); return
	var what := _sort(id)
	if not what: return
	into.add_child(Kit.words({
		puddles = "It throws the breakers of any rack it touches. Open a floor tile and it runs away.",
		magnets = "It spoils disks nearby. At twice the distance it is eight times weaker.",
		loose = "It pulls plugs and presses buttons until you catch it." }[what]))
	into.add_child(Kit.button({ puddles = "Mop it up", magnets = "Take it away", loose = "Catch it" }[what], func() -> void: wild.clear(id); App.select(""), "Main"))

## A rack in the sandbox can go over.
func _rack(into: VBoxContainer, id: String) -> void:
	if wild.fallen(id):
		into.add_child(Kit.words("It lies on the floor. Its cables came out and its strips switched themselves off."))
		into.add_child(Kit.button("Stand it up again", func() -> void: wild.lift(id), "Main"))
		return
	var w := wild.weight(id)
	into.add_child(Kit.fact("Weight", "%d kg, middle at %d cm" % [w.kg, w.middle * 100]))
	into.add_child(Kit.button("Push it over", func() -> void:
		var room: String = game.rack(id).room
		if App.did(wild.push(id)): App.select(""); App.go("room", { room = room })))

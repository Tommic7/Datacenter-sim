extends CardPart
## Paint for anything that can have it. Free, and one press can do everything of the same sort.
static var alike := false
static var part := "paint" # of a cable: the jacket, a second colour, or a plug
static var shown := false

func order() -> int: return 95
func fill(into: VBoxContainer, id: String) -> void:
	var c := game.cable(id)
	var d := game.device(id)
	if d and (game.gear.is_strip(d) or game.kind(d).fixed): return
	if ":" in id and not game.bench.get_part(id.get_slice(":", 0)): return
	if not (c or d or game.rack(id) or game.room.cooler(id) or (":" in id and game.gear.port(id))): return
	into.add_child(Kit.toggle("Colour", shown, func(on: bool) -> void: shown = on; App.selected_changed.emit()))
	if not shown: return
	if c: into.add_child(Kit.choice([["paint", "Cable"], ["stripe", "Second colour"], ["plug_a", "First plug"], ["plug_b", "Other plug"]], part, func(p: String) -> void: part = p; App.selected_changed.emit()))
	var now: String = c.spec.get(part, "") if c and part != "paint" else game.looks.paint_of(id)
	into.add_child(Swatches.pick(now, func(colour: String) -> void: _paint(id, colour), "None" if c and part == "stripe" else "Original"))
	into.add_child(Kit.toggle("Everything alike" if not c else "All cables for the same use", alike, func(on: bool) -> void: alike = on; App.selected_changed.emit()))

func _paint(id: String, colour: String) -> void:
	var ids := game.looks.alike(id) if alike else [id]
	game.end_group()
	if game.cable(id) and part != "paint": for c: String in ids: App.did(game.looks.trim(c, part, colour))
	else: App.did(game.looks.paint(ids, colour))
	game.end_group()

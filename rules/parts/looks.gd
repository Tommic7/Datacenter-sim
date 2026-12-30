class_name LooksPart extends Part
## Paint, labels and the company's name and logo. All of it is free, never locked, and changes nothing about how things work.
## A colour is "#rrggbb". "" means unpainted: the thing then follows the look the player has switched on.
## What can be painted: a machine, rack, air handler or cable by its id, and a port by its ref.

const LOGO := 12 ## dots along one side
const INKS := ["", "#2f333b", "#f4f6f8", "#2f62b5", "#8fb7e0", "#2f6b4f", "#a9d4bd", "#dca83a", "#b4483a", "#6b3f73"] ## what the numbers in a logo stand for

func order() -> int: return 3
func fresh() -> Dictionary: return { company = "", logo = "" } ## logo: 144 digits, row by row, or ""

static func good(colour: Variant) -> bool: return colour is String and colour.length() == 7 and colour.begins_with("#") and colour.is_valid_html_color()

func _thing(id: String) -> Dictionary:
	for found: Dictionary in [game.device(id), game.rack(id), game.cable(id), game.room.cooler(id)]: if found: return found
	return {}
func paint_of(id: String) -> String: return game.gear.port(id).get("paint", "") if id.contains(":") else _thing(id).get("paint", "")

## Paint one or more things. One stroke of the brush is one undo: call game.end_group() when the finger lifts.
func paint(ids: Array, colour: String) -> Dictionary:
	if colour and not good(colour): return Game.no("That is not a colour.")
	var can := ids.filter(func(id: String) -> bool: return not (game.bench.get_part(id.get_slice(":", 0)) if id.contains(":") else _thing(id)).is_empty())
	if not can: return Game.no("That cannot be painted.")
	can = can.filter(func(id: String) -> bool: return paint_of(id) != colour)
	if not can: return Game.yes({ count = 0 })
	game.mark("paint")
	for id: String in can:
		if not id.contains(":"): _thing(id).paint = colour; continue
		var part := game.bench.get_part(id.get_slice(":", 0))
		var n := id.get_slice(":", 1)
		if colour: part.ports.get_or_add(n, {}).paint = colour
		else:
			part.ports[n].erase("paint")
			if not part.ports[n]: part.ports.erase(n)
	game.touch("paint")
	return Game.yes({ count = can.size() })

## Everything of the same sort: all racks, all machines of one kind, all cables with the same use, all ports of one block.
func alike(id: String) -> Array:
	var ids := func(list: Array) -> Array: return list.map(func(x: Dictionary) -> String: return x.id)
	if id.contains(":"):
		var d := game.gear.owner(id)
		return game.gear.refs(d).filter(func(r: String) -> bool: return r.get_slice(":", 0) == id.get_slice(":", 0)) if d else []
	var c := game.cable(id)
	if c: return ids.call(game.cables().filter(func(x: Dictionary) -> bool: return game.wiring.use_of(x.a, x.b) == game.wiring.use_of(c.a, c.b)))
	if game.device(id): return ids.call(game.devices().filter(func(x: Dictionary) -> bool: return x.kind == game.device(id).kind))
	if game.rack(id): return ids.call(game.racks())
	return ids.call(game.room.rooms().reduce(func(all: Array, r: Dictionary) -> Array: return all + r.coolers.values(), [])) if game.room.cooler(id) else []

## Stripe and plug colours of a cable. part: stripe, plug_a, plug_b.
func trim(cable: String, part: String, colour: String) -> Dictionary:
	var c := game.cable(cable)
	if not c or part not in ["stripe", "plug_a", "plug_b"]: return Game.no("That cannot be painted.")
	if colour and not good(colour): return Game.no("That is not a colour.")
	game.mark("paint")
	if colour: c.spec[part] = colour
	else: c.spec.erase(part)
	game.touch("paint")
	return Game.yes()

## The same words on a flag at both ends.
func label(cable: String, text: String) -> Dictionary:
	var c := game.cable(cable)
	if not c: return Game.no("That cable is already gone.")
	text = WiringPart.clean_label(text)
	if text == c.label: return Game.yes()
	game.mark()
	c.label = text
	game.touch("name")
	return Game.yes()

func set_company(name: String, logo: String) -> Dictionary:
	if logo and not _drawn(logo): return Game.no("That is not a logo.")
	name = name.strip_edges().left(28)
	if logo.count("0") == logo.length(): logo = ""
	if name == data.company and logo == data.logo: return Game.yes()
	game.mark()
	data.company = name
	data.logo = logo
	game.touch("paint")
	return Game.yes()
static func _drawn(logo: String) -> bool: return logo.length() == LOGO * LOGO and Array(logo.split("")).all(func(ch: String) -> bool: return ch in "0123456789")

func loaded() -> void:
	data.company = data.company.left(28)
	if data.logo and not _drawn(data.logo): data.logo = ""
	for t: Dictionary in game.devices() + game.racks() + game.cables(): if t.paint and not good(t.paint): t.paint = ""
	for c: Dictionary in game.cables(): c.label = c.label.left(18)

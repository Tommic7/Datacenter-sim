class_name ChipsPart extends Part
## The player's own processors: a square of silicon filled with blocks. A finished design is a sort of part like any other,
## so the workbench, the shelf and designs need to know nothing about it.
##   a chip   { id, name, side, cells, shop }. `cells` is side x side letters, row by row, see BLOCKS.
## What the design has to weigh: a bigger square costs much more, because more of them come out of the factory broken;
## busy blocks side by side get hot and slow the whole chip down; cores without enough cache wait; and the socket carries only so much power.
## All numbers are guesses, shaped after real ones.

const BLOCKS := {
	"." = { name = "Empty", about = "Lets the blocks beside it cool.", watts = 0.0 },
	"F" = { name = "Fast core", about = "One core that answers quickly.", watts = 18.0, cores = 1, speed = 1.6 },
	"s" = { name = "Two small cores", about = "Two slower cores in the place of one fast one.", watts = 14.0, cores = 2, speed = 0.8 },
	"c" = { name = "Cache", about = "Keeps up to four blocks of cores fed.", watts = 2.0 },
	"g" = { name = "Graphics", about = "Four of these do the work of one small graphics card.", watts = 30.0, graphics = 0.25 },
	"e" = { name = "Encryption", about = "One is enough. Saves you the security chip.", watts = 3.0 },
}
const SMALLEST := 3
const LARGEST := 9
const MM := 3.0 ## one block
const SOCKET := 350.0 ## watts a socket can carry
const COOL := 36.0 ## a block hotter than this slows the chip down
const FEE := 40000.0 ## for the first batch, whatever the size

func order() -> int: return 4
func rules() -> Dictionary: return { chip_price = 1.0 } ## multiplies the fee for the first batch
func fee() -> float: return FEE * game.rules.chip_price
func fresh() -> Dictionary: return { made = {} }

## Everything there is to know about a design, before it is paid for: also when it cannot be made, see `why`.
func look_at(side: int, cells: String) -> Dictionary:
	var out := { why = "", cores = 0, speed = 0.0, graphics = 0.0, encryption = 0, idle = 0.0, max = 0.0, price = 0, good = 1.0, heat = [], slowed = 1.0, fed = 1.0 }
	if side < SMALLEST or side > LARGEST or cells.length() != side * side or not Array(cells.split("")).all(func(ch: String) -> bool: return BLOCKS.has(ch)): out.why = "That is not a chip."; return out
	var busy := 0
	var total := 0.0
	var hottest := 0.0
	for i in cells.length():
		var b: Dictionary = BLOCKS[cells[i]]
		out.max += b.watts
		if b.has("cores"): out.cores += b.cores; total += b.cores * b.speed; busy += 1
		out.graphics += b.get("graphics", 0.0)
		if cells[i] == "e": out.encryption = 1
		var beside := 0.0
		if i % side > 0: beside += BLOCKS[cells[i - 1]].watts
		if i % side < side - 1: beside += BLOCKS[cells[i + 1]].watts
		if i >= side: beside += BLOCKS[cells[i - side]].watts
		if i < cells.length() - side: beside += BLOCKS[cells[i + side]].watts
		out.heat.append(b.watts + beside / 2.0) # half of what the neighbours make comes over
		hottest = maxf(hottest, out.heat[i])
	out.slowed = minf(1.0, COOL / hottest) if hottest > 0 else 1.0
	out.fed = 0.6 + 0.4 * minf(1.0, cells.count("c") * 4.0 / busy) if busy else 1.0
	if out.cores: out.speed = snappedf(total / out.cores * out.slowed * out.fed, 0.01)
	out.graphics = snappedf(out.graphics * out.slowed, 0.01)
	out.idle = 6.0 + out.max * 0.15
	var area := pow(side * MM, 2) # of one chip, in mm2
	out.good = exp(-0.25 * area / 100.0) # share of the chips without a speck of dust in them
	out.price = roundi((100.0 + 90000.0 / (60000.0 / area) / out.good) / 10.0) * 10
	if not out.cores: out.why = "It needs at least one core."
	elif out.max > SOCKET: out.why = "It would draw %d W, and a socket carries %d W." % [out.max, SOCKET]
	return out

func _sort(c: Dictionary) -> Dictionary:
	var k := look_at(c.side, c.cells)
	return { goes = "cpu", name = c.name, about = "Your own design.", price = k.price, idle = k.idle, max = k.max, kg = 0.0, lock = "", ports = [],
		cores = k.cores, speed = k.speed, graphics = k.graphics, encryption = k.encryption, own = c.id, shop = c.shop }

## The sorts of part in a state. Asked by the workbench, also for a save that is only being opened.
func sorts_in(state: Dictionary) -> Dictionary:
	var out := {}
	var made: Variant = state.parts.get("chips", {}).get("made")
	if made is Dictionary: for id: Variant in made.keys():
		var c: Variant = made[id]
		if not (id is String and id.begins_with("chip") and c is Dictionary and c.get("name") is String and c.get("side") is int and c.get("cells") is String and look_at(c.side, c.cells).why == ""): made.erase(id); continue
		c.id = id
		c.name = c.name.left(28)
		c.shop = c.get("shop") != false
		out[id] = _sort(c)
	return out

func make(name: String, side: int, cells: String) -> Dictionary:
	name = name.strip_edges().left(28)
	var why := game.lock_reason("tool:chip")
	if not why and not name: why = "Give your chip a name first."
	if not why: why = look_at(side, cells).why
	if not why and game.bench.sorts.values().any(func(s: Dictionary) -> bool: return s.name.to_lower() == name.to_lower()): why = "There is already a part with that name."
	if not why: why = game.money.cannot(fee())
	if why: return Game.no(why)
	game.mark()
	game.money.pay(fee(), name)
	var id := game.new_id("chip")
	data.made[id] = { id = id, name = name, side = side, cells = cells, shop = true }
	game.bench.learn(game.state)
	game.touch("chip")
	game.happened.emit("chip_made", { chip = id })
	return Game.yes({ chip = id })

## Chips that are in use somewhere stay as they are, only the shop stops selling them.
func drop(id: String) -> Dictionary:
	if not data.made.has(id): return Game.no("That chip is already gone.")
	game.mark()
	data.made[id].shop = false
	var rest := game.state.duplicate()
	rest.parts = game.state.parts.duplicate()
	rest.parts.erase("chips")
	if not _mentions(rest, id): data.made.erase(id)
	game.bench.learn(game.state)
	game.touch("chip")
	return Game.yes()
static func _mentions(thing: Variant, id: String) -> bool:
	if thing is Dictionary: return thing.values().any(func(v: Variant) -> bool: return _mentions(v, id))
	if thing is Array: return thing.any(func(v: Variant) -> bool: return _mentions(v, id))
	return thing is String and thing == id

func loaded() -> void: game.bench.learn(game.state)
func undone(_was: Dictionary) -> void: game.bench.learn(game.state)

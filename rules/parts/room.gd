class_name RoomPart extends Part
## The room: its size, the racks and where they stand. Metres from the top-left inside corner, seen from above.

const RACK := Vector2(0.8, 1.2)
const TILE := 0.6
const RACK_PRICE := 1350
const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ"

func order() -> int: return 0

func rules() -> Dictionary: return { room_w = 7.2, room_h = 5.4, air_handlers = 1 } ## how a new game starts

func fresh() -> Dictionary:
	return {
		w = 7.2, h = 5.4, target = 22.0,
		door = { wall = "bottom", x = 5.4, w = 1.2 },
		coolers = {}, ## id -> { id, name, x, y, w, h }
		vents = {}, ## "column,row" of an open floor tile -> true
		paint = {}, ## wall, floor -> colour text
	}

func seed_game() -> void:
	data.w = game.rules.room_w
	data.h = game.rules.room_h
	for i: int in game.rules.air_handlers: add_cooler(Vector2(0.15 + i * 1.8, 0.15))
	data.vents = { "5,6": true, "6,6": true }
	add_rack(Vector2(3.0, 2.1))

func loaded() -> void:
	data.w = clampf(data.w, 3.6, 24.0)
	data.h = clampf(data.h, 3.6, 24.0)
	for id in data.coolers.keys():
		if not data.coolers[id] is Dictionary: data.coolers.erase(id); continue
		data.coolers[id] = Game.fill(data.coolers[id], { id = id, name = "Air handler", x = 0.0, y = 0.0, w = 1.6, h = 0.8 })

func size() -> Vector2: return Vector2(data.w, data.h)
func box(r: Dictionary) -> Rect2: return Rect2(r.x, r.y, RACK.x, RACK.y)
func cooler_box(c: Dictionary) -> Rect2: return Rect2(c.x, c.y, c.w, c.h)

## Put things in without asking what they cost, for modes, the sandbox and tests.
func add_rack(at: Vector2, facing := "down", units := 24) -> Dictionary:
	var r := { id = game.new_id("r"), name = "", x = at.x, y = at.y, facing = facing, units = units, paint = "" }
	var used := game.racks().map(func(o: Dictionary) -> String: return o.name)
	for i in 1000:
		r.name = "Rack " + LETTERS[i % LETTERS.length()] + (str(i / LETTERS.length() + 1) if i >= LETTERS.length() else "")
		if r.name not in used: break
	game.state.racks[r.id] = r
	for side in ["A", "B"]: game.gear.add("strip", { rack = r.id, side = side, name = "%s strip %s" % [r.name, side], on = true })
	game.touch("rack")
	return r

func add_cooler(at: Vector2) -> Dictionary:
	var c := { id = game.new_id("a"), name = "Air handler %d" % (data.coolers.size() + 1), x = at.x, y = at.y, w = 1.6, h = 0.8, paint = "" }
	data.coolers[c.id] = c
	game.touch("floor")
	return c

## Is this piece of floor free? `ignore` is the id of the thing being moved.
func is_free(b: Rect2, ignore := "") -> bool:
	if not Rect2(Vector2.ZERO, size()).grow(0.001).encloses(b): return false
	var mine := b.grow(-0.01)
	for r: Dictionary in game.racks(): if r.id != ignore and mine.intersects(box(r)): return false
	for c: Dictionary in data.coolers.values(): if c.id != ignore and mine.intersects(cooler_box(c)): return false
	return true

## The nearest half tile, kept inside the walls.
func snap(at: Vector2, what := RACK) -> Vector2:
	return Vector2(snappedf(clampf(at.x, 0, data.w - what.x), 0.1), snappedf(clampf(at.y, 0, data.h - what.y), 0.3))

## The first place a rack fits, in rows with room to walk. Vector2(-1, -1) when the room is full.
func free_spot() -> Vector2:
	for r: Dictionary in game.racks(): # beside a rack that is there already
		for x in [r.x + RACK.x, r.x - RACK.x]: if is_free(Rect2(Vector2(x, r.y), RACK)): return Vector2(x, r.y)
	var y := 0.9
	while y + RACK.y <= data.h:
		var x := 1.2
		while x + RACK.x <= data.w:
			if is_free(Rect2(Vector2(x, y), RACK)): return Vector2(x, y)
			x += 0.2
		y += 0.3
	return Vector2(-1, -1)

# ---------- what the player does ----------

func rack_price(units := 24) -> int: return int(RACK_PRICE * (1.6 if units > 24 else 1.0))

func buy_rack(at: Vector2, facing := "down", units := 24) -> Dictionary:
	if not is_free(Rect2(at, RACK)): return Game.no("A rack does not fit there.")
	var why := game.money.cannot(rack_price(units))
	if why: return Game.no(why)
	game.mark()
	game.money.pay(rack_price(units), "Rack")
	return Game.yes({ rack = add_rack(at, facing, units).id })

func move_rack(id: String, at: Vector2, facing := "") -> Dictionary:
	var r := game.rack(id)
	if not is_free(Rect2(at, RACK), id): return Game.no("A rack does not fit there.")
	if game.gear.in_rack(id).any(game.power.running): return Game.no("Switch off everything in the rack before you roll it.")
	game.mark("move " + id)
	r.x = at.x
	r.y = at.y
	if facing: r.facing = facing
	game.touch("rack")
	return Game.yes()

func sell_rack(id: String) -> Dictionary:
	if not game.gear.in_rack(id).is_empty(): return Game.no("Empty the rack first.")
	var units: int = game.rack(id).units
	game.mark()
	for d: Dictionary in game.devices(): if d.rack == id: game.gear.remove(d.id)
	game.state.racks.erase(id)
	game.money.refund(rack_price(units) / 2)
	game.touch("rack")
	return Game.yes()

func set_vent(tile: Vector2i, open: bool) -> void:
	game.mark("vents")
	var key := "%d,%d" % [tile.x, tile.y]
	if open: data.vents[key] = true
	else: data.vents.erase(key)
	game.touch("floor")

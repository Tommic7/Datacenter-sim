class_name RoomPart extends Part
## The places the player has, each with its own size, feeds and air handlers, and the racks that stand in them.
## Metres from a room's top-left inside corner, seen from above. A rack knows its room: rack.room.

const RACK := Vector2(0.8, 1.2)
const TILE := 0.6
const RACK_PRICE := { 8: 450, 24: 1350, 42: 2160 } ## rack units -> euro
const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ"

## Sorts of place. The rule `place` says which one a new game starts in. Its price and rent are in PlacesPart.
## amps: what one power strip may carry. handlers: how many air handlers, each of `kw` and `air` (none: the usual ones).
const PLACES := {
	closet = { name = "Closet", w = 2.4, h = 2.1, feeds = ["A"], amps = 10.0, handlers = 0, units = 8, rack_at = Vector2(0.8, 0.3), vents = [] },
	garage = { name = "Garage", w = 4.2, h = 3.9, feeds = ["A"], amps = 16.0, handlers = 1, kw = 6.0, air = 2700.0, units = 24, rack_at = Vector2(1.2, 1.5), vents = ["2,5", "3,5", "4,5"] },
	room = { name = "Office basement", w = 7.2, h = 5.4, feeds = ["A", "B"], amps = 16.0, handlers = 1, units = 24, rack_at = Vector2(3.0, 2.1), vents = ["5,6", "6,6"] },
	factory = { name = "Old factory", w = 15.0, h = 10.2, feeds = ["A", "B"], amps = 32.0, handlers = 3, units = 42, rack_at = Vector2(3.0, 2.1), vents = ["5,6", "6,6", "7,6", "8,6"] },
	tower = { name = "Skyscraper floor", w = 10.8, h = 9.0, feeds = ["A", "B"], amps = 32.0, handlers = 3, units = 42, rack_at = Vector2(3.0, 2.1), vents = ["5,6", "6,6", "7,6", "8,6"] },
}

func order() -> int: return 0

func rules() -> Dictionary: return { place = "closet" }

func fresh() -> Dictionary: return { rooms = {} } ## id -> a room, see add_room

func seed_game() -> void:
	var sort: String = game.rules.place if PLACES.has(game.rules.place) else "room"
	var r := add_room(sort)
	add_rack(PLACES[sort].rack_at, "down", PLACES[sort].units, r.id)

func loaded() -> void:
	for id in data.rooms.keys():
		if not id is String or not data.rooms[id] is Dictionary: data.rooms.erase(id); continue
		var r := Game.fill(data.rooms[id], _blank(id, data.rooms[id].sort if PLACES.has(data.rooms[id].get("sort")) else "room"))
		data.rooms[id] = r
		r.w = clampf(r.w, 1.8, 60.0)
		r.h = clampf(r.h, 1.8, 60.0)
		r.feeds = r.feeds.filter(func(f: Variant) -> bool: return f is String and f.length() < 9)
		for c in r.coolers.keys():
			if r.coolers[c] is Dictionary: r.coolers[c] = Game.fill(r.coolers[c], { id = c, name = "Air handler", x = 0.0, y = 0.0, w = 1.6, h = 0.8, paint = "" })
			else: r.coolers.erase(c)
	for k: Dictionary in game.racks(): if not data.rooms.has(k.room): k.room = data.rooms.keys()[0] if data.rooms else add_room("room").id

func _blank(id: String, sort: String) -> Dictionary:
	var p: Dictionary = PLACES[sort]
	return {
		id = id, name = p.name, sort = sort, w = p.w, h = p.h, target = 22.0,
		feeds = p.feeds.duplicate(), ## the power lines that come in
		amps = p.amps, ## what one power strip may carry
		door = { wall = "bottom", x = p.w - 1.8, w = 1.2 },
		coolers = {}, ## id -> { id, name, x, y, w, h, paint }
		vents = {}, ## "column,row" of an open floor tile -> true
		paint = {}, ## wall, floor -> colour text
	}

func add_room(sort: String) -> Dictionary:
	var r := _blank(game.new_id("p"), sort)
	data.rooms[r.id] = r
	for v: String in PLACES[sort].vents: r.vents[v] = true
	for i: int in PLACES[sort].handlers: add_cooler(Vector2(0.15 + i * 1.8, 0.15), r.id).merge({ kw = PLACES[sort].kw, air = PLACES[sort].air } if PLACES[sort].has("kw") else {})
	game.touch("room")
	return r

func rooms() -> Array: return data.rooms.values()
## A room by id. Without one: the first.
func get_room(id := "") -> Dictionary: return data.rooms.get(id, {}) if id else (data.rooms.values()[0] if data.rooms else {})
func room_of(rack: String) -> Dictionary: return get_room(game.rack(rack).room) if game.rack(rack) else {}
func racks_in(id: String) -> Array: return game.racks().filter(func(r: Dictionary) -> bool: return r.room == id)
func size(id := "") -> Vector2: return Vector2(get_room(id).w, get_room(id).h)
func box(r: Dictionary) -> Rect2: return Rect2(r.x, r.y, RACK.x, RACK.y)
func cooler_box(c: Dictionary) -> Rect2: return Rect2(c.x, c.y, c.w, c.h)
func cooler(id: String) -> Dictionary:
	for r: Dictionary in rooms(): if r.coolers.has(id): return r.coolers[id]
	return {}

## Put things in without asking what they cost, for modes, the sandbox and tests.
func add_rack(at: Vector2, facing := "down", units := 24, room := "") -> Dictionary:
	var place := get_room(room)
	var r := { id = game.new_id("r"), name = "", room = place.id, x = at.x, y = at.y, facing = facing, units = units, paint = "" }
	var used := game.racks().map(func(o: Dictionary) -> String: return o.name)
	for i in 1000:
		r.name = "Rack " + LETTERS[i % LETTERS.length()] + (str(i / LETTERS.length() + 1) if i >= LETTERS.length() else "")
		if r.name not in used: break
	game.state.racks[r.id] = r
	for side: String in place.feeds: game.gear.add("strip" if units >= 20 else "strip_short", { rack = r.id, side = side, name = "%s strip %s" % [r.name, side], on = true })
	game.touch("rack")
	return r

func add_cooler(at: Vector2, room := "") -> Dictionary:
	var place := get_room(room)
	var c := { id = game.new_id("a"), name = "Air handler %d" % (place.coolers.size() + 1), x = at.x, y = at.y, w = 1.6, h = 0.8, paint = "" }
	place.coolers[c.id] = c
	game.touch("floor")
	return c

## Is this piece of floor free? `ignore` is the id of the thing being moved.
func is_free(b: Rect2, ignore := "", room := "") -> bool:
	var place := get_room(room)
	if not Rect2(0, 0, place.w, place.h).grow(0.001).encloses(b): return false
	var mine := b.grow(-0.01)
	for r: Dictionary in racks_in(place.id): if r.id != ignore and mine.intersects(box(r)): return false
	for c: Dictionary in place.coolers.values(): if c.id != ignore and mine.intersects(cooler_box(c)): return false
	return true

## The nearest half tile, kept inside the walls.
func snap(at: Vector2, what := RACK, room := "") -> Vector2:
	var s := size(room)
	return Vector2(snappedf(clampf(at.x, 0, s.x - what.x), 0.1), snappedf(clampf(at.y, 0, s.y - what.y), 0.3))

## The first place a rack fits, in rows with room to walk. Vector2(-1, -1) when the room is full.
func free_spot(room := "") -> Vector2:
	var s := size(room)
	for r: Dictionary in racks_in(get_room(room).id): # beside a rack that is there already
		for x in [r.x + RACK.x, r.x - RACK.x]: if is_free(Rect2(Vector2(x, r.y), RACK), "", room): return Vector2(x, r.y)
	var y := 0.9
	while y + RACK.y <= s.y:
		var x := 1.2
		while x + RACK.x <= s.x:
			if is_free(Rect2(Vector2(x, y), RACK), "", room): return Vector2(x, y)
			x += 0.2
		y += 0.3
	return Vector2(-1, -1)

# ---------- what the player does ----------

func rack_price(units := 24) -> int: return RACK_PRICE.get(units, 1350)

func buy_rack(at: Vector2, facing := "down", units := 24, room := "") -> Dictionary:
	if not is_free(Rect2(at, RACK), "", room): return Game.no("A rack does not fit there.")
	var why := game.money.cannot(rack_price(units))
	if why: return Game.no(why)
	game.mark()
	game.money.pay(rack_price(units), "Rack")
	return Game.yes({ rack = add_rack(at, facing, units, room).id })

func move_rack(id: String, at: Vector2, facing := "") -> Dictionary:
	var r := game.rack(id)
	if not is_free(Rect2(at, RACK), id, r.room): return Game.no("A rack does not fit there.")
	if game.gear.in_rack(id).any(game.power.running): return Game.no("Switch off everything in the rack before you roll it.")
	var was := Vector2(r.x, r.y)
	r.x = at.x
	r.y = at.y
	if game.wiring.too_short(): r.x = was.x; r.y = was.y; return Game.no("One of its cables is too short for that.")
	r.x = was.x
	r.y = was.y
	game.mark()
	r.x = at.x
	r.y = at.y
	if facing: r.facing = facing
	game.touch("rack")
	return Game.yes()

func move_cooler(id: String, at: Vector2) -> Dictionary:
	var c := cooler(id)
	for r: Dictionary in rooms(): if r.coolers.has(id) and not is_free(Rect2(at, Vector2(c.w, c.h)), id, r.id): return Game.no("It does not fit there.")
	game.mark()
	c.x = at.x
	c.y = at.y
	game.touch("room")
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

func set_vent(tile: Vector2i, open: bool, room := "") -> void:
	game.mark("vents")
	var key := "%d,%d" % [tile.x, tile.y]
	if open: get_room(room).vents[key] = true
	else: get_room(room).vents.erase(key)
	game.touch("floor")

class_name WaterPart extends Part
## Cooling with water. A cooling unit pumps water round a place. Hoses bring it to a rack, where it can cool chips (see
## inside.gd), a door behind the rack that cools the air it blows out, or a bath: a rack on its back, full of a liquid
## that carries no current, with the machines lying in it.
## Warm water is cheap to cool and worth more to the homes. Cold water also cools air.

const UNIT := Vector2(0.8, 0.9) ## metres of floor
const BATH_PRICE := { 8: 2600, 24: 6400, 42: 9800 } ## rack units -> euro
const TARGETS := [[18.0, "Cold, 18°C"], [25.0, "Mild, 25°C"], [38.0, "Warm, 38°C"]]

func order() -> int: return 14

func rules() -> Dictionary:
	return {
		water_kw = 60.0, ## heat one unit takes away
		water_mass = 150.0, ## kJ that warm the water in a place by a degree
		door_kw = 22.0, ## heat a cooling door takes out of the air
		bath_mass = 10.0, ## kJ that warm the liquid of one rack unit of bath by a degree
		bath_slow = 55.0, bath_stop = 65.0, bath_again = 50.0, ## degrees of the liquid. The same as slow_at, stop_at and again_at for air
		unit_price = 5200, hose_price = 380, door_price = 1900,
	}

func fresh() -> Dictionary:
	return {
		units = {}, ## id -> { id, name, place, x, y, off, paint }
		hoses = {}, ## racks with water
		doors = {}, ## racks with a cooling door
		baths = {}, ## racks that are a bath
		targets = {}, ## place -> degrees the player wants
		loops = {}, ## place -> degrees of the water
		fluid = {}, ## bath -> degrees of the liquid
	}

func begin() -> void:
	var noise := game.part("noise")
	if noise: noise.source("water", func() -> Array: return data.units.values().filter(runs).map(func(u: Dictionary) -> Dictionary: return { sort = "compressor", id = u.id, room = u.place, level = 0.25 }))

func loaded() -> void:
	for u in data.units.keys():
		if not (u is String and data.units[u] is Dictionary): data.units.erase(u); continue
		var x := Game.fill(data.units[u], { id = u, name = "Cooling unit", place = "", x = 0.0, y = 0.0, off = false, paint = "" })
		x.id = u
		if game.room.data.rooms.has(x.place) and is_finite(x.x) and is_finite(x.y): data.units[u] = x
		else: data.units.erase(u)
	for list: String in ["hoses", "doors", "baths"]: for k in data[list].keys(): if not (k is String and game.rack(k)): data[list].erase(k)
	for list: String in ["targets", "loops", "fluid"]: for k in data[list].keys():
		if k is String and (data[list][k] is float or data[list][k] is int) and is_finite(data[list][k]): data[list][k] = clampf(data[list][k], 5.0, AirPart.MOST)
		else: data[list].erase(k)

## Undo takes back what was bought or moved. The water stays as warm as it is.
func undone(was: Dictionary) -> void: for k: String in ["loops", "fluid"]: data[k] = was[k]

# ---------- questions ----------

func unit(id: String) -> Dictionary: return data.units.get(id, {})
func units_in(place: String) -> Array: return data.units.values().filter(func(u: Dictionary) -> bool: return u.place == place)
static func box(u: Dictionary) -> Rect2: return Rect2(u.x, u.y, UNIT.x, UNIT.y)
func runs(u: Dictionary) -> bool: return not u.off and game.supply.bus(u.place)
## Does water go round here?
func flows(place: String) -> bool: return data.units and units_in(place).any(runs)
func target(place: String) -> float: return data.targets.get(place, 25.0)
## Degrees of the water in this place.
func degrees(place: String) -> float: return data.loops.get(place, minf(target(place), game.air.room(place)) if units_in(place) else game.air.room(place))
func is_bath(rack: String) -> bool: return data.baths.has(rack)
func in_bath(d: Dictionary) -> bool: return data.baths.has(d.get("rack", ""))
## Degrees of the liquid in a bath.
func fluid(rack: String) -> float: return data.fluid.get(rack, game.air.room(game.rack(rack).get("room", "")))
## The water a machine can use for its chips.
func supply(d: Dictionary) -> Dictionary:
	var rack: String = d.get("rack", "")
	var place: String = game.rack(rack).get("room", "")
	return { degrees = degrees(place), on = data.hoses.has(rack) and flows(place) }

## Watts that never reach the air of this rack, because water or liquid takes them where they are made.
func inside(rack: String) -> float:
	if is_bath(rack): return game.power.rack_watts(rack)
	var part := game.part("inside")
	if not data.hoses.has(rack) or part == null or not part.has_method("to_water") or not flows(game.rack(rack).room): return 0.0
	return game.gear.in_rack(rack).reduce(func(n: float, d: Dictionary) -> float: return n + part.to_water(d), 0.0)
## The share of its warm air a cooling door cools again, 0 to 1. Warm water cannot cool air.
func door(rack: String) -> float:
	if not data.doors.has(rack): return 0.0
	var place: String = game.rack(rack).room
	if not flows(place): return 0.0
	var kw := maxf(0.001, (game.power.rack_watts(rack) - inside(rack)) / 1000.0)
	return minf(0.9, game.rules.door_kw / kw) * clampf((game.air.room(place) + AirPart.RISE - degrees(place)) / 10.0, 0.0, 1.0)
## Watts this rack gives to water or liquid.
func takes(rack: String) -> float:
	var n := inside(rack)
	return n + (game.power.rack_watts(rack) - n) * door(rack)
## Heat that goes into the water of a place, in watts.
func heat(place: String) -> float: return game.room.racks_in(place).reduce(func(n: float, r: Dictionary) -> float: return n + takes(r.id), 0.0)
## The same as a share of everything the racks give off, 0 to 1.
func share(place: String) -> float:
	if not data.units and not data.baths: return 0.0
	var all: float = game.room.racks_in(place).reduce(func(n: float, r: Dictionary) -> float: return n + game.power.rack_watts(r.id), 0.0)
	return clampf(heat(place) / all, 0.0, 1.0) if all > 0.0 else 0.0
## Watts it takes to cool one watt of heat out of the water. Water warmer than it is outside cools by itself.
func effort(place: String) -> float: return 0.04 + 0.02 * maxf(0.0, game.air.outside(place) + 4.0 - target(place))
## Kilowatts the units of a place can take away together.
func capacity(place: String) -> float: return units_in(place).filter(runs).size() * float(game.rules.water_kw)

## Why this may not lie in liquid, or "".
func why_not_in(rack: String, sorts: Array) -> String: return "Hard disks spin, and cannot do that in liquid. Use flash disks." if is_bath(rack) and "big" in sorts else ""

# ---------- the clock ----------

func tick(_hours: float, _seconds: float) -> void:
	if not each_second() or not (data.units or data.baths): return
	var speed: float = game.rules.physics_speed
	for r: Dictionary in game.room.rooms():
		var wet := flows(r.id)
		var air := game.air.room(r.id)
		var warm := degrees(r.id)
		var kw := 0.0
		for k: Dictionary in game.room.racks_in(r.id):
			var w := game.power.rack_watts(k.id) / 1000.0
			if is_bath(k.id): # the liquid first, and through it the water
				var mass: float = k.units * game.rules.bath_mass
				var now := fluid(k.id)
				var out: float = maxf(0.0, now - warm) * 1.6 if wet else 0.0
				kw += out
				data.fluid[k.id] = clampf(now + (w - out - 0.03 * (now - air)) / mass * speed, -30.0, AirPart.MOST) if game.rules.heat else target(r.id)
			elif wet: kw += takes(k.id) / 1000.0
		if not units_in(r.id): data.loops.erase(r.id); continue
		if not game.rules.heat: data.loops[r.id] = target(r.id); continue
		warm += (kw - 0.03 * (warm - air)) / game.rules.water_mass * speed
		if wet and warm > target(r.id): warm = maxf(target(r.id), warm - capacity(r.id) / game.rules.water_mass * speed)
		data.loops[r.id] = clampf(warm, -30.0, AirPart.MOST)

# ---------- what the player does ----------

func bath_price(units := 24) -> int: return int(BATH_PRICE.get(units, 6400))
## What a rack's water is worth on top of the rack itself.
func worth(rack: String) -> int:
	if is_bath(rack): return bath_price(game.rack(rack).units) - game.room.rack_price(game.rack(rack).units)
	return (int(game.rules.hose_price) if data.hoses.has(rack) else 0) + (int(game.rules.door_price) if data.doors.has(rack) else 0)

func _spot(place: String) -> Vector2: ## along the walls first
	var s := game.room.size(place)
	for y: float in [0.15, s.y - UNIT.y - 0.15]:
		var x := s.x - UNIT.x - 0.1
		while x >= 0.1:
			if game.room.is_free(Rect2(Vector2(x, y), UNIT), "", place): return Vector2(x, y)
			x -= 0.1
	return game.room.free_spot(place)
func _cannot(what: String, price: float) -> String:
	var why := game.lock_reason("water:" + what)
	return why if why else game.money.cannot(price)

func buy_unit(place: String) -> Dictionary:
	var at := _spot(place)
	var why := "There is no floor left for a cooling unit." if at.x < 0 else _cannot("unit", game.rules.unit_price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(game.rules.unit_price, "Cooling unit")
	var u := { id = game.new_id("w"), name = "Cooling unit %d" % (units_in(place).size() + 1), place = place, x = at.x, y = at.y, off = false, paint = "" }
	data.units[u.id] = u
	game.touch("water")
	return Game.yes({ unit = u.id })
func sell_unit(id: String) -> Dictionary:
	if not unit(id): return Game.no("That is already gone.")
	var u := unit(id)
	if units_in(u.place).size() == 1 and game.room.racks_in(u.place).any(func(r: Dictionary) -> bool: return data.hoses.has(r.id)): return Game.no("Its water still goes to a rack. Take the hoses off first.")
	game.mark()
	data.units.erase(id)
	game.money.refund(game.rules.unit_price / 2)
	game.touch("water")
	return Game.yes()
func move_unit(id: String, at: Vector2) -> Dictionary:
	var u := unit(id)
	if not game.room.is_free(Rect2(at, UNIT), id, u.place): return Game.no("It does not fit there.")
	game.mark()
	u.x = at.x
	u.y = at.y
	game.touch("room")
	return Game.yes()
func switch_unit(id: String, on: bool) -> Dictionary:
	if not unit(id): return Game.no("That is already gone.")
	game.mark()
	unit(id).off = not on
	game.touch("water")
	return Game.yes()
func set_target(place: String, to: float) -> Dictionary:
	game.mark()
	data.targets[place] = clampf(to, 15.0, 45.0)
	game.touch("water")
	return Game.yes()

func add_hoses(rack: String) -> Dictionary: return _fit(rack, "hoses", game.rules.hose_price, "Water hoses", "Buy a cooling unit first." if not units_in(game.rack(rack).room) else "")
func add_door(rack: String) -> Dictionary: return _fit(rack, "doors", game.rules.door_price, "Cooling door", "Connect water hoses first." if not data.hoses.has(rack) else "A bath has no use for a door." if is_bath(rack) else "")
func _fit(rack: String, list: String, price: float, what: String, why: String) -> Dictionary:
	if data[list].has(rack): return Game.no("It has that already.")
	if not why: why = _cannot(list, price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(price, what)
	data[list][rack] = true
	game.touch("water")
	return Game.yes()
## Take the hoses off again, and the door with them.
func remove_hoses(rack: String) -> Dictionary:
	if is_bath(rack): return Game.no("A bath cannot do without its water.")
	game.mark()
	game.money.refund(worth(rack) / 2)
	data.hoses.erase(rack)
	data.doors.erase(rack)
	game.touch("water")
	return Game.yes()

func buy_bath(at: Vector2, place: String) -> Dictionary:
	var units: int = RoomPart.PLACES.get(game.room.get_room(place).sort, RoomPart.PLACES.room).units
	var why := "Buy a cooling unit first." if not units_in(place) else "It does not fit there." if not game.room.is_free(Rect2(at, RoomPart.RACK), "", place) else _cannot("bath", bath_price(units))
	if why: return Game.no(why)
	game.mark()
	game.money.pay(bath_price(units), "Liquid bath")
	var r := game.room.add_rack(at, "down", units, place)
	data.baths[r.id] = true
	data.hoses[r.id] = true
	data.fluid[r.id] = game.air.room(place)
	var used := game.racks().map(func(o: Dictionary) -> String: return o.name)
	for i in range(1, 1000): if "Bath %d" % i not in used: r.name = "Bath %d" % i; break
	for d: Dictionary in game.devices(): if d.rack == r.id and game.gear.is_strip(d): d.name = "%s strip %s" % [r.name, d.side]
	game.touch("water")
	return Game.yes({ rack = r.id })

# ---------- what the player is told ----------

func alerts() -> Array:
	var out := []
	if not data.units and not data.baths: return out
	for r: Dictionary in game.room.rooms():
		var wet := game.room.racks_in(r.id).filter(func(k: Dictionary) -> bool: return data.hoses.has(k.id))
		if not wet: continue
		var all := units_in(r.id)
		if not flows(r.id):
			var off := all.filter(func(u: Dictionary) -> bool: return u.off)
			out.append(AlertsPart.say("still " + r.id, 1 if wet.any(func(k: Dictionary) -> bool: return is_bath(k.id) and game.power.rack_watts(k.id) > 0.0) else 2, off[0].id if off else all[0].id if all else wet[0].id,
				"The water in %s stands still" % r.name, "Switch the cooling unit on." if off else "Buy a cooling unit." if not all else "The cooling unit has no power.", { place = r.id }))
		elif degrees(r.id) > target(r.id) + 6.0 and heat(r.id) / 1000.0 > capacity(r.id) * 0.9:
			out.append(AlertsPart.say("loop " + r.id, 2, all[0].id, "The water in %s is %d degrees" % [r.name, roundi(degrees(r.id))], "It gets more heat than it can lose. Add a cooling unit.", { place = r.id }))
	return out

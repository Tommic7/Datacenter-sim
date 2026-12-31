class_name WildPart extends Part
## Wild ways to break things, for the sandbox only: bent gravity, a shaken room, spilled water, a strong magnet, a loose robot,
## racks that fall over.
##
## None of it is a scripted scene. Each only does what it would do to a cable, a strip or a disk that happens to be there,
## through the same actions as everything else. So what follows from it is up to the room.

const GRIP := { power = 4.0, data = 6.0 } ## times normal gravity a plug holds. A network plug has a clip
const DEEP := 0.003 ## metres of water on a flat floor
const SPREADS := 0.35 ## metres a second
const DRAINS := 0.25 ## share of the puddle an open floor tile takes in a second
const THINGS := ["puddles", "magnets", "loose"]
const DRIES := 6.0 ## game hours
const ROBOT := 0.8 ## metres a second
const FALLS := 0.7 ## seconds a rack takes to fall
const EMPTY := 125.0 ## kg, a rack without machines
const SIDES := { "left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN }

var chance := RandomNumberGenerator.new()
var _wait := 0.0

func order() -> int: return 88
func rules() -> Dictionary: return { gravity = 1.0 } ## 1 is the Earth's
## fallen: rack -> { way, t }: which way it fell, and seconds since.
## puddles: { id, room, x, y, r, most, left }. magnets: { id, room, x, y, pull }. loose: { id, room, x, y, rack, left, say }.
func fresh() -> Dictionary: return { puddles = {}, magnets = {}, loose = {}, rain = false, fallen = {} }

func begin() -> void: game.part("sandbox").law("gravity", "Gravity", 0.0, 10.0, 0.5)

## The roof leaks: drops fall all over, puddles grow and run together, and open floor tiles are the only way out.
func let_rain(yes: bool) -> Dictionary:
	if not on(): return Game.no("That works in the sandbox only.")
	game.mark()
	data.rain = yes
	game.touch("wild")
	return Game.yes()

func find(id: String) -> Dictionary: ## a puddle, magnet or loose robot, or {}
	for what: String in THINGS: if data[what].has(id): return data[what][id]
	return {}

func on() -> bool: return game.state.mode == "sandbox"

# ---------- questions ----------

## How hard gravity pulls on this cable's plugs, 1 or more means they come out. A tidy cable rests on the rack.
func strain(c: Dictionary) -> float:
	var weight := 0.7 + 0.6 * (hash(c.id) % 100) / 100.0 # one hangs a bit heavier than another
	var power: bool = game.gear.port(c.a).get("type", "") in ["c13", "c14"]
	return game.rules.gravity * weight * (0.4 if c.tidy else 1.0) / (GRIP.power if power else GRIP.data)

func wet(b: Rect2, room: String) -> bool:
	return data.puddles.values().any(func(p: Dictionary) -> bool:
		var at := Vector2(p.x, p.y)
		return p.room == room and at.distance_to(at.clamp(b.position, b.end)) < p.r)

## How strong the magnets are here. 1 is right beside one of normal strength. It fades with the cube of the distance.
func magnet(at: Vector2, room: String) -> float:
	var n := 0.0
	for m: Dictionary in data.magnets.values(): if m.room == room: n += m.pull / pow(maxf(1.0, at.distance_to(Vector2(m.x, m.y)) / 0.3), 3.0)
	return n

## How tall a rack is, what it weighs, and where its middle is: { high, kg, middle } in metres and kg. Heavy machines at the
## top make it easy to tip.
func weight(rack: String) -> Dictionary:
	var high: float = game.rack(rack).units * 0.04445 + 0.15
	var kg := EMPTY
	var at := EMPTY * high / 2
	for d: Dictionary in game.gear.in_rack(rack):
		kg += game.kind(d).kg
		at += game.kind(d).kg * (high - 0.1 - (d.slot + game.kind(d).u / 2.0) * 0.04445)
	return { high = high, kg = kg, middle = at / kg }
## How hard it must be shaken sideways to go over, as a share of the Earth's gravity.
func steady(rack: String) -> float: return RoomPart.RACK.x / 2 / weight(rack).middle * game.rules.gravity
func fallen(rack: String) -> bool: return data.fallen.has(rack)
## The floor a rack covers when it lies on this side, in metres.
func lying(r: Dictionary, way: String) -> Rect2:
	var b := game.room.box(r)
	var high: float = weight(r.id).high
	match way:
		"left": return Rect2(b.position.x - high, b.position.y, high, b.size.y)
		"right": return Rect2(b.end.x, b.position.y, high, b.size.y)
		"up": return Rect2(b.position.x, b.position.y - high, b.size.x, high)
	return Rect2(b.position.x, b.end.y, b.size.x, high)
## The ways it has room to fall, the easiest first: a rack is narrower than it is deep.
func ways(rack: String) -> Array:
	var r := game.rack(rack)
	if not r or fallen(rack): return []
	var floor_ := Rect2(Vector2.ZERO, game.room.size(r.room)).grow(0.05)
	return SIDES.keys().filter(func(w: String) -> bool: return floor_.encloses(lying(r, w)) and not game.room.racks_in(r.room).any(func(o: Dictionary) -> bool: return o.id != rack and game.room.box(o).grow(0.12).intersects(Rect2(game.room.box(r).get_center(), Vector2.ZERO).expand(game.room.box(r).get_center() + SIDES[w] * (0.62 if SIDES[w].x else 0.7)))))

# ---------- what the player does ----------

## Push a rack over. What it lands on may go over too.
func push(rack: String, way := "") -> Dictionary:
	if not on(): return Game.no("That works in the sandbox only.")
	if fallen(rack): return Game.no("It lies down already.")
	if game.rules.gravity <= 0: return Game.no("Without gravity nothing falls.")
	var can := ways(rack)
	if not can or (way and way not in can): return Game.no("It has no room to fall.")
	game.mark()
	_topple(rack, way if way else can[0])
	return Game.yes()
func _topple(rack: String, way: String) -> void:
	data.fallen[rack] = { way = way, t = 0.0 }
	game.touch("wild")
	game.happened.emit("rack_falls", { rack = rack, way = way })
func lift(rack: String) -> void:
	if not fallen(rack): return
	game.mark()
	data.fallen.erase(rack)
	game.touch("rack")

func _lie(seconds: float) -> void:
	for id: String in data.fallen.keys():
		var r := game.rack(id)
		if not r: data.fallen.erase(id); continue
		var f: Dictionary = data.fallen[id]
		var was: float = f.t
		f.t = minf(f.t + seconds, 60.0)
		if was < FALLS and f.t >= FALLS: _land(r, f)
## The blow pulls out whatever cable leaves the rack, breaks some parts, and takes the next rack along.
func _land(r: Dictionary, f: Dictionary) -> void:
	var hurt := 0
	game.act_as("fall", func() -> void:
		for c: Dictionary in game.cables().duplicate():
			var ends := [game.gear.owner(c.a), game.gear.owner(c.b)].map(func(d: Dictionary) -> String: return d.get("rack", ""))
			if r.id in ends and (ends[0] != ends[1] or chance.randf() < 0.3): game.gear.unplug(c.id))
	for d: Dictionary in game.gear.in_rack(r.id):
		for place: String in game.hardware.places(d, "disk"):
			if chance.randf() < 0.35: game.hardware.kill(d.id, place); hurt += 1
	var under := lying(r, f.way)
	for o: Dictionary in game.room.racks_in(r.room):
		if o.id == r.id or fallen(o.id) or not game.room.box(o).intersects(under): continue
		if f.way in ways(o.id): _topple(o.id, f.way)
	_short()
	game.happened.emit("rack_fell", { rack = r.id, way = f.way, parts = hurt })

## Everything shakes for a moment. 0 to 1. One undo puts it all back.
func shake(strength: float) -> Dictionary:
	if not on(): return Game.no("That works in the sandbox only.")
	strength = clampf(strength, 0.0, 1.0)
	game.mark()
	var fell := 0
	var was := game.who
	game.who = "shake" # so this is one step to undo, and no robot learns from it
	for c: Dictionary in game.cables().duplicate():
		if chance.randf() < strength * (0.12 if c.tidy else 0.6): game.gear.unplug(c.id); fell += 1
	for r: Dictionary in game.racks():
		if not fallen(r.id) and strength * 0.9 > steady(r.id) and ways(r.id): _topple(r.id, ways(r.id)[0]); continue # top-heavy ones go over
		var to := Vector2(r.x, r.y) + Vector2(chance.randf_range(-0.3, 0.3), chance.randf_range(-0.3, 0.3)) * strength
		if game.room.is_free(Rect2(to, RoomPart.RACK), r.id, r.room): r.x = to.x; r.y = to.y
	game.who = was
	game.touch("rack")
	game.happened.emit("wild", { by = "shake", cables = fell })
	return Game.yes({ cables = fell })

func pour(at: Vector2, litres := 10.0, room := "") -> Dictionary:
	return _put("puddles", at, room, { r = 0.1, most = sqrt(clampf(litres, 0.5, 200.0) / 1000.0 / DEEP / PI), left = DRIES })
func drop_magnet(at: Vector2, pull := 1.0, room := "") -> Dictionary: return _put("magnets", at, room, { pull = clampf(pull, 0.1, 10.0) })
func let_loose(at: Vector2, room := "") -> Dictionary: return _put("loose", at, room, { rack = "", left = 0.0, say = "" })
func _put(what: String, at: Vector2, room: String, more: Dictionary) -> Dictionary:
	if not on(): return Game.no("That works in the sandbox only.")
	var place := game.room.get_room(room)
	if not place or not at.is_finite(): return Game.no("There is no floor there.")
	game.mark()
	at = at.clamp(Vector2.ZERO, game.room.size(place.id))
	var id := game.new_id("w")
	data[what][id] = { id = id, room = place.id, x = at.x, y = at.y }.merged(more)
	game.touch("wild")
	return Game.yes({ id = id })

func move(id: String, at: Vector2) -> void: ## drag any of them. Call game.end_group() when the finger lifts
	for what: String in THINGS:
		var t: Dictionary = data[what].get(id, {})
		if not t or not at.is_finite(): continue
		game.mark("wild " + id)
		at = at.clamp(Vector2.ZERO, game.room.size(t.room))
		t.x = at.x
		t.y = at.y
		game.touch("wild")
func clear(id: String) -> void: ## mop it up, pick it up, or catch it
	game.mark()
	for what: String in THINGS: data[what].erase(id)
	game.touch("wild")

# ---------- at work ----------

func tick(hours: float, seconds: float) -> void:
	if not on(): return
	for p: Dictionary in data.puddles.values(): _flow(p, hours, seconds)
	for r: Dictionary in data.loose.values(): _roam(r, seconds)
	if data.fallen: _lie(seconds)
	_wait -= seconds
	if _wait > 0.0: return
	_wait = 0.4 # one thing at a time, so you see them go one after another
	if game.rules.gravity > 1.0: _fall()
	if data.rain: _drip()
	if data.puddles or data.fallen: _short()
	if data.magnets: _wipe()

func _fall() -> void:
	var worst: Dictionary = {}
	var most := 1.0
	for c: Dictionary in game.cables():
		var s := strain(c)
		if s > most: most = s; worst = c
	if not worst: return
	game.act_as("gravity", game.gear.unplug.bind(worst.id))
	game.happened.emit("wild", { by = "gravity", cable = worst.id })

func _flow(p: Dictionary, hours: float, seconds: float) -> void:
	p.left -= hours
	for v: String in game.room.get_room(p.room).get("vents", {}): # an open tile lets it run away under the floor
		var tile := (Vector2(v.get_slice(",", 0).to_float(), v.get_slice(",", 1).to_float()) + Vector2(0.5, 0.5)) * RoomPart.TILE
		if tile.distance_to(Vector2(p.x, p.y)) < p.r: p.most *= 1.0 - minf(1.0, DRAINS * seconds)
	p.r = minf(p.r + SPREADS * seconds, p.most)
	if p.left > 0.0 and p.most > 0.08: return
	data.puddles.erase(p.id)
	game.touch("wild")

func _drip() -> void:
	for room: Dictionary in game.room.rooms():
		var at := Vector2(chance.randf() * room.w, chance.randf() * room.h)
		var here: Array = data.puddles.values().filter(func(p: Dictionary) -> bool: return p.room == room.id)
		var into: Dictionary = {}
		for p: Dictionary in here:
			var gap: float = at.distance_to(Vector2(p.x, p.y)) - p.r
			if gap < 0.2 or (here.size() >= 12 and (not into or p.r < into.r)): into = p
		if into: into.most = minf(sqrt(into.most * into.most + 0.0025 / DEEP / PI), 12.0); into.left = DRIES
		else:
			var id := game.new_id("w")
			data.puddles[id] = { id = id, room = room.id, x = at.x, y = at.y, r = 0.05, most = 0.5, left = DRIES }
			game.touch("wild")

func _short() -> void: # water at the foot of a rack throws the breaker of its strips, as long as it is there
	for r: Dictionary in game.racks():
		var by := "fall" if fallen(r.id) and data.fallen[r.id].t >= FALLS else "water" if wet(game.room.box(r), r.room) else ""
		if not by: continue
		for side: String in game.room.get_room(r.room).feeds:
			var s := game.gear.strip(r.id, side)
			if not s or game.power.tripped(s.id) or not game.power.feed_up(game.power.feed_of(s)): continue
			game.act_as(by, func() -> void: game.power.data.tripped[s.id] = true; game.touch("power"))
			game.happened.emit("tripped", { device = s.id, by = by })

func _wipe() -> void: # turns over bits on the Lab's disks, and ruins real ones
	for r: Dictionary in game.racks():
		if chance.randf() > magnet(game.room.box(r).get_center(), r.room) * 0.15: continue
		var full := game.gear.in_rack(r.id).filter(func(d: Dictionary) -> bool: return game.hardware.places(d, "disk").any(func(q: String) -> bool: return not d.parts[q].broken))
		if not full: continue
		var d: Dictionary = full[chance.randi() % full.size()]
		var good := game.hardware.places(d, "disk").filter(func(q: String) -> bool: return not d.parts[q].broken)
		game.hardware.kill(d.id, good[chance.randi() % good.size()])
	var lab: LabPart = game.part("lab")
	for g: Dictionary in lab.data.things.values():
		if g.kind != "array" or chance.randf() > magnet(Vector2(g.x, g.y), g.room): continue
		var a := Disks.from_text(g.p.disks)
		var d := chance.randi() % Disks.N
		if a.disks[d]: a.flip(d, chance.randi() % a.disks[d].size(), chance.randi() % 8)
		g.p.disks = a.to_text()

func _roam(r: Dictionary, seconds: float) -> void:
	var racks := game.room.racks_in(r.room)
	if not racks: r.say = "Nothing to play with"; return
	var k := game.rack(r.rack)
	if not k or k.room != r.room:
		r.rack = racks[chance.randi() % racks.size()].id
		r.left = 3.0
		return
	var to := game.room.box(k).get_center() + Vector2(0, RoomPart.RACK.y / 2.0 + 0.3)
	var at := Vector2(r.x, r.y).move_toward(to, ROBOT * seconds)
	r.x = at.x
	r.y = at.y
	r.say = "Heading for " + k.name
	if at.distance_to(to) > 0.05: return
	r.say = "Poking around in " + k.name
	r.left -= seconds
	if r.left > 0.0: return
	r.rack = ""
	var here := game.gear.in_rack(k.id)
	if not here: return
	var d: Dictionary = here[chance.randi() % here.size()]
	var wires := game.gear.cables_of(d.id)
	if wires and chance.randf() < 0.7: game.act_as("loose robot", game.gear.unplug.bind(wires[chance.randi() % wires.size()].id))
	elif game.kind(d).max > 0: game.act_as("loose robot", game.power.switch_on.bind(d.id, not d.on))
	game.happened.emit("wild", { by = "loose robot", device = d.id })

# ---------- undo and saves ----------

func undone(was: Dictionary) -> void:
	# water keeps flowing and the robot stays where it got to
	for what: String in ["puddles", "loose"]:
		for id: String in data[what]: if was[what].has(id): data[what][id] = was[what][id]

func loaded() -> void:
	for id in data.fallen.keys():
		var f: Variant = data.fallen[id]
		if not id is String or not game.rack(id) or not f is Dictionary or not f.get("way") in SIDES.keys() or not f.get("t") is float or not is_finite(f.t): data.fallen.erase(id)
	var blank := { puddles = { r = 0.1, most = 1.0, left = 1.0 }, magnets = { pull = 1.0 }, loose = { rack = "", left = 0.0, say = "" } }
	for what: String in blank:
		for id in data[what].keys():
			if not id is String or not data[what][id] is Dictionary or data[what].size() > 200: data[what].erase(id); continue
			var t := Game.fill(data[what][id], { id = id, room = "", x = 0.0, y = 0.0 }.merged(blank[what]))
			t.id = id
			for k: String in t: if t[k] is float: t[k] = clampf(t[k], 0.0, 100.0) if is_finite(t[k]) else 0.0
			data[what][id] = t
			if not game.room.get_room(t.room): data[what].erase(id)

class_name NoisePart extends Part
## What everything sounds like right now, and what the player can learn from it. This file plays nothing: sound/ears.gd does.
## Any part can add a sort of noise and say where it comes from, in its begin():
##   var noise: NoisePart = game.part("noise")
##   noise.sort("pump", { files = ["pump"], quiet = -24.0, loud = -12.0 })
##   noise.source("pumps", func() -> Array: return [{ sort = "pump", id = "a1", level = 0.6 }])
## A source with the same name replaces the old one.

## files: loops in sound/files, one is picked by the id. quiet and loud: dB at level 0 and 1. dull and bright: Hz that still come through.
## slow and fast: pitch. tell: what the card says, and only trouble has it. alarm: always clear, and rests after three rounds.
const SORT := { files = [], over = "", under = 0.0, quiet = -20.0, loud = -10.0, dull = 20000.0, bright = 20000.0, slow = 1.0, fast = 1.0, tell = "", alarm = false, starts = "", bus = "Machines" }
const WEARS := { fan = "fan_worn", disk = "disk_failing", psu = "supply_failing" }
const WORN := 0.7 ## from this wear on a part can be heard

var sorts: Dictionary = {}
var _sources: Dictionary = {}

func order() -> int: return 90

func begin() -> void:
	sort("fan", { files = ["fan_air_1", "fan_air_2", "fan_air_3", "fan_air_4"], over = "fan_tone_", under = -14.0, quiet = -24.0, loud = -7.0, dull = 1800.0, bright = 15000.0, slow = 0.82, fast = 1.16 })
	sort("fan_worn", { files = ["fan_worn"], quiet = -19.0, loud = -11.0, tell = "You hear a fan rattle. It is wearing out." })
	sort("disk_failing", { files = ["disk_failing"], quiet = -2.0, loud = 6.0, tell = "You hear a disk click. It is wearing out." })
	sort("supply_failing", { files = ["supply_failing"], quiet = -2.0, loud = 6.0, tell = "You hear a power supply crackle. It is wearing out." })
	sort("breaker_hot", { files = ["breaker_hot"], quiet = -16.0, loud = -8.0, tell = "You hear its breaker hum. It carries almost all it can." })
	sort("handler_air", { files = ["handler_air_1", "handler_air_2"], quiet = -24.0, loud = -16.0, bus = "Rooms" })
	sort("compressor", { files = ["compressor_1", "compressor_2"], quiet = -24.0, loud = -18.0, bus = "Rooms" })
	sort("room", { files = ["room"], quiet = -18.0, loud = -14.0, bus = "Rooms" })
	# these wait for the parts that make them: call source() for them
	sort("filter_clogged", { files = ["filter_clogged"], quiet = -14.0, loud = -6.0, bus = "Rooms", tell = "You hear air whistle. Its filter is full of dust." })
	sort("battery", { files = ["battery"], quiet = 0.0, loud = 0.0, alarm = true, tell = "You hear it beep. It runs on batteries." })
	sort("battery_low", { files = ["battery_low"], quiet = 0.0, loud = 0.0, alarm = true, tell = "You hear it beep fast. The batteries are nearly empty." })
	sort("generator", { files = ["generator"], quiet = -14.0, loud = -10.0, bus = "Rooms", starts = "starter" })
	source("machines", _machines)
	source("strips", _strips)
	source("rooms", _rooms)

func sort(name: String, spec: Dictionary) -> void: sorts[name] = SORT.merged(spec, true)
func source(name: String, list: Callable) -> void: _sources[name] = list

## All there is to hear: [{ sort, id, level, room, rack, size }]. level is 0 to 1. size is dB on top, for more or fewer fans.
func now() -> Array:
	var out := []
	for s: Callable in _sources.values():
		for n: Dictionary in s.call(): if sorts.has(n.get("sort")): out.append(_placed(n))
	return out

## What a thing would tell you if you listened to it, as sentences. Nothing when it sounds as it should.
func about(id: String) -> Array:
	var out := []
	for n: Dictionary in trouble(): if n.id == id and sorts[n.sort].tell not in out: out.append(sorts[n.sort].tell)
	return out
func trouble() -> Array: return now().filter(func(n: Dictionary) -> bool: return sorts[n.sort].tell != "")

func _placed(n: Dictionary) -> Dictionary:
	var out := { room = "", rack = "", size = 0.0, level = 1.0 }.merged(n, true)
	out.level = clampf(out.level, 0.0, 1.0)
	if not out.rack: out.rack = game.device(out.id).get("rack", "")
	if not out.room: out.room = game.room.room_of(out.rack).get("id", "") if out.rack else out.id if game.room.get_room(out.id) else ""
	return out

# ---------- what is there now ----------

## How fast a machine's fans turn, 0 to 1. Work and warm air speed them up, and at the start they run flat out for a moment.
func fans(d: Dictionary) -> float:
	match game.power.condition(d):
		"starting": return 1.0
		"running":
			if game.water.in_bath(d): return 0.0 # nothing blows under liquid
			var k := game.kind(d)
			var work: float = clampf((game.power.watts(d) - k.idle) / maxf(1.0, k.max - k.idle), 0.0, 1.0)
			var all := _parts(d).fan as Array
			var dead := 0
			for p: Dictionary in all: if p.broken: dead += 1
			return game.air.against_factory(d) * clampf(0.2 + 0.4 * work + 0.4 * clampf((game.air.inlet(d) - 22.0) / 14.0, 0.0, 1.0) + (0.5 * dead / all.size() if dead else 0.0), 0.0, 1.0)
	return 0.0

## The parts of a machine that can be heard: { fan = [part, …], disk, psu }. Looked up once after each change, the wear is read live.
func _parts(d: Dictionary) -> Dictionary:
	return game.remember("noise " + d.id, func() -> Dictionary:
		var out := { fan = [], disk = [], psu = [] }
		for p: Dictionary in d.get("parts", {}).values():
			var goes: String = game.bench.sorts.get(p.sort, {}).get("goes", "")
			if out.has(goes): out[goes].append(p)
		return out)

func _machines() -> Array:
	var out := []
	var blowing: Array = game.remember("noise machines", func() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return d.rack and not game.gear.is_strip(d) and not game.power.inlets(d).is_empty()))
	for d: Dictionary in blowing:
		var turn := fans(d)
		if turn <= 0.0: continue
		var room: String = game.rack(d.rack).get("room", "")
		var parts := _parts(d)
		var good := 0
		for p: Dictionary in parts.fan: if not p.broken: good += 1
		if parts.fan.is_empty(): good = 2 # a switch has small ones of its own
		if good: out.append({ sort = "fan", id = d.id, level = turn, size = 10.0 * log(good / 6.0) / log(10.0), room = room, rack = d.rack })
		for goes: String in WEARS: # worn memory makes no sound, as in real life
			var worst := 0.0
			for p: Dictionary in parts[goes]: if not p.broken: worst = maxf(worst, p.wear)
			if worst >= WORN: out.append({ sort = WEARS[goes], id = d.id, level = (worst - WORN) / (1.0 - WORN), room = room, rack = d.rack })
	return out

func _strips() -> Array:
	var out := []
	var loads := game.power.loads()
	for id: String in loads:
		var share: float = loads[id] / maxf(1.0, game.power.limit(game.device(id)))
		if share > 0.9: out.append({ sort = "breaker_hot", id = id, level = clampf((share - 0.9) * 10.0, 0.0, 1.0) })
	return out

func _rooms() -> Array:
	var out := []
	for r: Dictionary in game.room.rooms():
		if not game.power.feeds().any(func(f: String) -> bool: return f.begins_with(r.id + ":") and game.power.feed_up(f)): continue
		out.append({ sort = "room", id = r.id, level = 0.5 })
		if r.coolers.is_empty(): continue
		var watts := 0.0
		for k: Dictionary in game.room.racks_in(r.id): for d: Dictionary in game.gear.in_rack(k.id): watts += game.power.watts(d) # what goes in as power comes out as heat
		var work := clampf(watts / (r.coolers.size() * 8000.0), 0.0, 1.0)
		for c: String in r.coolers:
			out.append({ sort = "handler_air", id = c, room = r.id, level = 0.3 + 0.7 * work })
			if watts > 100.0: out.append({ sort = "compressor", id = c, room = r.id, level = work }) # nothing to cool: it rests
	return out

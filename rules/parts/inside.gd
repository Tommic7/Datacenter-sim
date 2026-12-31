class_name InsidePart extends Part
## The heat inside a machine: how warm each processor and graphics card gets, and what carries that heat away.
## Watts go through the paste into the cooler, and from there into air or water. Every step costs degrees for each watt:
##   chip = air + 8 + watts x (paste + cooler)                       with a cooler that stands in the air
##   chip = air + water's watts x radiator + watts x (paste + block)  with water
## A chip that reaches `chip_slow` slows itself down until it stays there. It never breaks from that.
## A place without a cooler has the plain one that came with the chip, so nobody has to do any of this.
##
##   part.paste   on a processor, only when the player put it on by hand: { sort, cover, thick, spill, map }. See press().

const PASTES := { ## r: degrees for each watt when it is spread well
	"grey" = { name = "Grey paste", about = "Hard to get wrong.", price = 0, r = 0.020, colour = "paste_grey", lock = "" },
	"silver" = { name = "Silver paste", about = "Carries heat better.", price = 8, r = 0.012, colour = "paste_silver", lock = "" },
	"metal" = { name = "Liquid metal", about = "The best there is. It conducts electricity, so none may run over the edge.", price = 24, r = 0.004, colour = "paste_metal", lock = "part:paste-metal" },
}
const PLAIN := { 1: 0.19, 2: 0.16, 4: 0.14 } ## the plain cooler, by the height of the case. A tall case has room for more metal
const CARD := 0.15 ## the cooler that is part of a graphics card
const PASSING := 8.0 ## degrees the air warms on its way past the disks, at full work
const DRY := 1.1 ## a water block without water
const FAN_LEAST := 0.3 ## the slowest fans turn
const FAN_POWER := 11.0 ## watts between a slow and a fast fan
const N := 20 ## the lid of a processor is N by N small squares, to spread paste on

var _at := {} # machine -> { cpu1 = degrees }
var _pace := {} # machine -> { cpu1 = 0.2 to 1 }, only of those that slow down
var _still := {} # machine -> [what decided its heat, look()], so that a machine in which nothing changes costs nothing
var _saved := {} # machine -> watts it draws less than its parts say

func order() -> int: return 16
func rules() -> Dictionary: return { chip_heat = true, chip_slow = 95.0 } ## chip_heat false: chips stay cool whatever is on them
func choices() -> Dictionary: return { chip_heat = { group = "Heat", name = "Chips can get too hot", about = "Off: any cooler will do." } }
func begin() -> void:
	game.restored.connect(func() -> void: _at = {}; _pace = {}; _saved = {}; _still = {})
	game.happened.connect(_on)

# ---------- questions ----------

## Degrees of a processor or card now, or the air around it when the machine is off.
func chip(d: Dictionary, place: String) -> float: return _at.get(d.id, {}).get(place, game.air.temp(d))
## The hottest chip: { place, degrees } or {}.
func hottest(d: Dictionary) -> Dictionary:
	var out := {}
	for place: String in _at.get(d.id, {}): if not out or _at[d.id][place] > out.degrees: out = { place = place, degrees = _at[d.id][place] }
	return out
## Which chips slow themselves down: place -> 0.2 to 1.
func slowed(d: Dictionary) -> Dictionary: return _pace.get(d.id, {})
## How much of its work a machine still does with its chips at that speed.
func pace(d: Dictionary) -> float:
	if not _pace.has(d.id): return 1.0
	var sum := 0.0
	var all := 0.0
	for place: String in d.get("parts", {}): if BenchPart.goes(place) in ["cpu", "card"] and not d.parts[place].broken:
		var w := _full(d.parts[place])
		all += w
		sum += w * _pace[d.id].get(place, 1.0)
	return sum / all if all > 0.0 else 1.0
## Watts it draws less than its parts say: chips that slow down, and fans that may turn slower thanks to better coolers.
func saved(d: Dictionary) -> float: return _saved.get(d.id, 0.0)
## Watts that leave through the water of the rack instead of into the room.
func to_water(d: Dictionary) -> float:
	if not _outside_water(d): return 0.0
	return look(d.parts, _u(d), game.air.temp(d), game.power.busy(d), _more(d)).water_watts if game.power.running(d) else 0.0

static func cooler_of(chip_place: String) -> String: return ("cool%d" if BenchPart.goes(chip_place) == "cpu" else "cardcool%d") % BenchPart.number(chip_place)
static func chip_under(cooler: String) -> String: return ("cpu%d" if BenchPart.goes(cooler) == "cool" else "card%d") % BenchPart.number(cooler)
func _u(d: Dictionary) -> int: return BenchPart.CASES[game.catalog.kind(d.kind).build.case].u
func _full(p: Dictionary) -> float: return game.bench.sort(p.sort).max * pow(1.0 + p.tune * BenchPart.STEP, 3)
func is_wet(p: Dictionary) -> bool: return game.bench.sort(p.sort).has("wet") if p else false

## Everything about the heat in a case, for a machine that runs or a plan on paper. `parts`: place -> part.
## more: { flow, dust, supply }: share of the air that gets through, dust on the coolers, and water from outside { degrees }.
##   -> { chips = { cpu1 = { degrees, wants, watts, pace } }, water, water_watts, wet, fans, dry }
func look(parts: Dictionary, u: int, air: float, load: float, more := {}) -> Dictionary:
	var out := { chips = {}, water = air, water_watts = 0.0, wet = false, dry = false, fans = 1.0 }
	var around := air + PASSING * load
	var stuffy: float = pow(clampf(more.get("flow", 1.0), 0.1, 1.0), -0.6) * (1.0 + 0.5 * more.get("dust", 0.0))
	var plain: float = PLAIN[u]
	var chips := {}
	for place: String in parts:
		var p: Dictionary = parts[place]
		if BenchPart.goes(place) not in ["cpu", "card"] or p.broken: continue
		var on: Dictionary = parts.get(cooler_of(place), {})
		var s: Dictionary = game.bench.sort(on.sort) if on else {}
		var idle: float = game.bench.sort(p.sort).idle
		chips[place] = { idle = idle, watts = lerpf(idle, _full(p), load), wet = s.get("wet", 0.0), paste = paste_r(p) if place.begins_with("cpu") else 0.0,
			dry = plain * s.get("holds", 1.0) if place.begins_with("cpu") else CARD }
		if s.has("wet"): out.wet = true; out.water_watts += chips[place].watts
	var loop: Dictionary = parts.get("loop1", {})
	var works: bool = loop and not loop.broken
	if works: out.water = air + out.water_watts * game.bench.sort(loop.sort).radiator * stuffy
	elif more.get("supply"): out.water = more.supply.degrees + out.water_watts * 0.01
	else: out.dry = out.wet
	var slow: float = game.rules.chip_slow
	var worst := FAN_LEAST
	for place: String in chips:
		var c: Dictionary = chips[place]
		var r: float = c.paste + (c.wet if c.wet else c.dry * stuffy)
		if c.wet and out.dry: r = DRY
		var from: float = around if not c.wet or out.dry else out.water
		var wants: float = from + c.watts * r
		var at: float = clampf((slow - from) / r / c.watts, 0.2, 1.0) if wants > slow and c.watts > 0.0 else 1.0
		out.chips[place] = { degrees = minf(wants, maxf(slow, from + c.watts * 0.2 * r)), wants = wants, watts = c.watts, pace = at }
		var usual: float = CARD if place.begins_with("card") else plain + 0.02
		worst = maxf(worst, (wants - air) / maxf(1.0, PASSING * load + c.watts * usual)) # against the plain cooler on a good day
	if chips: out.fans = clampf(worst, FAN_LEAST, 1.0)
	return out

func _more(d: Dictionary) -> Dictionary:
	var out := { flow = FrontPart.lets_through(game.front.now(d)), dust = SalvagePart.dust(d) }
	var water := game.part("water")
	if water and water.has_method("in_bath") and water.call("in_bath", d): out.flow = 1.0 # liquid reaches every chip, without a fan
	elif game.air.has_method("airflow"): out.flow *= game.air.call("airflow", d)
	var outside := _outside_water(d)
	if outside: out.supply = outside
	return out
## Water from the rack, when that exists and this machine hangs on it: { degrees, on }.
func _outside_water(d: Dictionary) -> Dictionary:
	var water := game.part("water")
	if not water or not water.has_method("supply") or not d.has("parts"): return {}
	var s: Dictionary = water.call("supply", d)
	return s if s.get("on", false) else {}

## What the player should know about the heat of this build at full work, before they switch it on.
func worries(build: Dictionary, parts: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if not game.rules.chip_heat: return out
	var l := look(parts, BenchPart.CASES[build.case].u, 24.0, 1.0, { flow = FrontPart.lets_through(build.get("front", {})) })
	if l.dry: out.append("Its water block has no pump, so the chip under it gets hot at once.")
	for place: String in l.chips: if l.chips[place].pace < 0.99 and not l.dry:
		out.append("%s gets too hot at full work and slows down to %d%%." % [name_of(place, parts), roundi(l.chips[place].pace * 100)])
	if parts.has("loop1") and not l.wet: out.append("The pump runs, but no chip has a water block.")
	return out
func name_of(place: String, parts := {}) -> String:
	var g := BenchPart.goes(place)
	var many := parts.keys().filter(func(p: String) -> bool: return BenchPart.goes(p) == g).size() != 1
	return ({ cpu = "Processor", card = "Graphics card" }[g] if not many else { cpu = "Processor %d", card = "Graphics card %d" }[g] % BenchPart.number(place))

# ---------- the clock ----------

func tick(_hours: float, _seconds: float) -> void:
	if not each_second(): return
	var new_pace := {}
	var told := []
	var heat: bool = game.rules.chip_heat
	for d: Dictionary in game.devices():
		if not d.has("parts") or d.has("floor"): continue
		var was: Dictionary = _at.get(d.id, {})
		if not game.power.running(d):
			if was: # it cools down
				for place: String in was: was[place] = AirPart._ease(was[place], game.air.temp(d), 25.0, 1.0)
				if was.values().all(func(t: float) -> bool: return t < game.air.temp(d) + 1.0): _at.erase(d.id)
			_saved.erase(d.id)
			continue
		var load := game.power.busy(d)
		var decides := [game.revision, snappedf(game.air.temp(d), 0.5), snappedf(load, 0.01), _more(d)]
		var last: Array = _still.get(d.id, [[], {}])
		var l: Dictionary = last[1]
		if last[0] != decides:
			l = look(d.parts, _u(d), decides[1], decides[2], decides[3])
			l.less = game.hardware.places(d, "fan").size() * FAN_POWER * load * (1.0 - l.fans)
			_still[d.id] = [decides, l]
		if not l.chips: continue
		var now := {}
		var less: float = l.less
		for place: String in l.chips:
			var c: Dictionary = l.chips[place]
			now[place] = AirPart._ease(was.get(place, game.air.temp(d)), c.degrees, 5.0, 1.0)
			if c.pace >= 0.99 or not heat: continue
			var before: float = _pace.get(d.id, {}).get(place, 1.0)
			if before == 1.0 and now[place] < game.rules.chip_slow - 2.0: continue # still warming up
			new_pace.get_or_add(d.id, {})[place] = before if absf(before - c.pace) < 0.03 else c.pace
			less += c.watts * (1.0 - new_pace[d.id][place])
			if before == 1.0: told.append([d.id, place])
		_at[d.id] = now
		if absf(_saved.get(d.id, 0.0) - less) > 2.0: _saved[d.id] = less; game.power._built = -1
	for m: String in _at.keys() + _saved.keys(): if not game.device(m): _at.erase(m); _saved.erase(m); _still.erase(m)
	if new_pace == _pace: return
	_pace = new_pace
	game.touch("heat")
	for t: Array in told: game.happened.emit("chip_hot", { device = t[0], place = t[1] })

func alerts() -> Array:
	var out := []
	for m: String in _pace:
		var d := game.device(m)
		if not d or not d.on: continue
		var place: String = _pace[m].keys()[0]
		var p: Dictionary = d.parts[place]
		var on: Dictionary = d.parts.get(cooler_of(place), {})
		var loop: Dictionary = d.parts.get("loop1", {})
		var fix := "Give it a better cooler on the workbench."
		if is_wet(on): fix = "Its pump stopped. Fit a new one." if loop.get("broken", false) else "Fit a pump and radiator, or a stronger one." if loop else "Its water block has no pump. Fit one."
		elif p.get("paste") and p.paste.cover < 0.7: fix = "The paste does not cover it. Wipe it off and spread it again."
		elif SalvagePart.dust(d) > 0.4: fix = "It is full of dust. Brush it out."
		elif FrontPart.lets_through(game.front.now(d)) < 0.99: fix = "Its front cover lets too little air in."
		elif p.tune > 0: fix = "Let it run calmer, or give it a better cooler."
		out.append(AlertsPart.say("chip " + m, 3, m, "%s of %s is too hot and slows down" % [name_of(place, d.parts), d.name], fix, { rack = d.rack, place = game.rack(d.rack).get("room", ""), part = place }))
	return out

# ---------- coolers and paste follow the chip ----------

func _on(what: String, info: Dictionary) -> void:
	if what not in ["part_in", "part_out"]: return
	var d := game.device(info.device)
	var g := BenchPart.goes(info.place)
	if g in ["cpu", "cool"]: # whoever lifts a cooler or a chip puts new paste under it. By hand is a choice, see spread()
		for p: Dictionary in [game.bench.get_part(info.part), d.get("parts", {}).get("cpu%d" % BenchPart.number(info.place), {})]: if p.has("paste"): p.erase("paste"); game.touch("parts")
	if what == "part_out" and g in ["cpu", "card"] and d and not d.parts.has(info.place): # nothing left to stand on
		var on := cooler_of(info.place)
		if not d.parts.has(on): return
		var c: Dictionary = d.parts[on]
		d.parts.erase(on)
		game.bench.data.shelf[c.id] = c
		game.touch("parts")

## Degrees the paste costs for each watt.
static func paste_r(p: Dictionary) -> float:
	var s: Dictionary = p.get("paste", {})
	if not s: return 0.020
	if not s.sort: return 0.25 # bare metal on metal, with air in between
	return minf(0.25, PASTES[s.sort].r / pow(maxf(s.cover, 0.2), 2.2) + 0.02 * s.thick)
static func shorted(p: Dictionary) -> bool: return p.has("paste") and p.paste.sort == "metal" and p.paste.spill > 0.02
static func good_paste(s: Variant) -> bool:
	if not s is Dictionary or not s.get("sort") is String or not (s.sort == "" or PASTES.has(s.sort)) or not s.get("map") is String or s.map.length() != N * N: return false
	for f: String in ["cover", "thick", "spill"]: if not s.get(f) is float or not (s[f] >= 0.0 and s[f] <= 1.0): return false
	return true

const GAP := 0.10 ## mm of paste left under a cooler that is pressed down
## What the paste does when the cooler comes down: whatever stands higher than the gap is pushed to the squares beside it,
## and over the edge. `h` is N x N heights in mm. Call it a few times a frame until it gives true. `over` gets what ran off.
static func press(h: PackedFloat32Array, over: PackedFloat32Array, gap := GAP) -> bool:
	var next := h.duplicate()
	var moved := 0.0
	for y in N: for x in N:
		var i := y * N + x
		var more := h[i] - gap
		if more <= 0.002: continue
		var give := more * 0.2
		moved += more
		next[i] -= give * 4
		if x > 0: next[i - 1] += give
		else: over[0] += give
		if x < N - 1: next[i + 1] += give
		else: over[0] += give
		if y > 0: next[i - N] += give
		else: over[0] += give
		if y < N - 1: next[i + N] += give
		else: over[0] += give
	for i in N * N: h[i] = next[i]
	return moved < 0.4
## What a pressed layer is worth. The middle counts most, because the hot part of a chip sits there.
static func judge(sort: String, h: PackedFloat32Array, over: float) -> Dictionary:
	var got := 0.0
	var all := 0.0
	var sum := 0.0
	var map := ""
	for i in N * N:
		var weight := 1.0 + 2.0 * maxf(0.0, 1.0 - Vector2(i % N - (N - 1) / 2.0, i / N - (N - 1) / 2.0).length() / (N * 0.45))
		all += weight
		got += weight * clampf(h[i] / (GAP * 0.5), 0.0, 1.0)
		sum += h[i]
		map += str(clampi(roundi(h[i] / GAP * 5.0), 0, 9))
	return { sort = sort if sum > 0.0 else "", cover = snappedf(got / all, 0.01), thick = snappedf(clampf(sum / (N * N) / GAP - 1.0, 0.0, 1.0), 0.01), spill = snappedf(clampf(over / (N * N * GAP), 0.0, 1.0), 0.01), map = map }

func why_not_open(machine: String, place: String) -> String:
	var d := game.device(machine)
	if not d or not d.get("parts", {}).has(place) or BenchPart.goes(place) != "cpu": return "There is no processor there."
	return "Switch it off first." if d.on else ""
## The cooler goes down on what the player put there. `paste` comes from judge().
func spread(machine: String, place: String, paste: Dictionary) -> Dictionary:
	var why := why_not_open(machine, place)
	if why: return Game.no(why)
	if not good_paste(paste): return Game.no("That is not paste.")
	if paste.sort:
		why = game.lock_reason(PASTES[paste.sort].lock) if PASTES[paste.sort].lock else ""
		if not why: why = game.money.cannot(PASTES[paste.sort].price)
		if why: return Game.no(why)
	game.mark()
	if paste.sort: game.money.pay(PASTES[paste.sort].price, PASTES[paste.sort].name)
	game.device(machine).parts[place].paste = paste
	game.touch("parts")
	game.happened.emit("pasted", { device = machine, place = place, cover = paste.cover })
	return Game.yes()
## Wiped, with a thin even layer of the same paste, or of grey: what everybody gets who does not do it by hand.
func spread_for_me(machine: String, place: String) -> Dictionary:
	var why := why_not_open(machine, place)
	if why: return Game.no(why)
	if not game.device(machine).parts[place].has("paste"): return Game.yes()
	game.mark()
	game.device(machine).parts[place].erase("paste")
	game.touch("parts")
	return Game.yes()

## In words, for a card.
static func verdict(s: Dictionary) -> String:
	if not s: return "A thin even layer"
	if not s.sort: return "No paste at all"
	if s.sort == "metal" and s.spill > 0.02: return "It ran over the edge"
	if s.cover < 0.5: return "Covers too little"
	if s.cover < 0.8: return "Misses the edges"
	return "A bit too much" if s.thick > 0.35 or s.spill > 0.2 else "Spread well"

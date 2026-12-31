class_name BenchPart extends Part
## What machines are built from: a case, and parts in the named places of that case. Also the shelf for parts that are in no machine.
##
##   d.parts     place -> part, such as "cpu1", "disk3", "bay2". The same for ready-made machines and the player's own.
##   a part      { id = "x12", sort = "cpu-8", wear = 0.0, broken = false, ports = {}, tune = 0 }
##   a build     { case = "1u", guard = 1, parts = { cpu1 = "cpu-8", … } }, the recipe of a kind. `guard`: disks that may die without losing data.
##               A part from an old machine that nobody tested yet also has unsure = true: the player must not be told that it is broken.
##               It can also have tune = { cpu1 = 2 }: processors and graphics cards run from -3 (frugal) to 3 (fast), and `front`, see front.gd.
##   coolers     cool1 sits on cpu1, cardcool1 on card1. Without one, a chip has the plain cooler that came with it. See inside.gd.
##
## Ports in a bay belong to the block in it, so a cable end is written "x12:1" and moves along with the block.
## The settings of a port (name, network, speed…) are kept on the block too, in part.ports["1"]. The case's own ports are "d3:psu1" and "d3:mgmt".
## Prices, watts and weights are guesses.

const CASES := {
	"1u" = { name = "1U, thin", u = 1, price = 520, idle = 21.0, max = 21.0, kg = 14.2, places = { cpu = 2, mem = 8, disk = 8, fan = 8, psu = 2, card = 0, ctl = 1, sec = 1, bay = 3, cool = 2, loop = 1, screen = 1 }, disks = ["flash", "nvme"], lock = "" },
	"2u" = { name = "2U, big disks or graphics cards", u = 2, price = 980, idle = 47.0, max = 66.0, kg = 20.6, places = { cpu = 2, mem = 12, disk = 12, fan = 6, psu = 2, card = 3, ctl = 1, sec = 1, bay = 5, cool = 2, cardcool = 3, loop = 1, screen = 1 }, disks = ["big", "nvme"], lock = "" },
	"4u" = { name = "4U, a lot of everything", u = 4, price = 1900, idle = 70.0, max = 90.0, kg = 32.0, places = { cpu = 2, mem = 16, disk = 24, fan = 8, psu = 2, card = 7, ctl = 1, sec = 1, bay = 8, cool = 2, cardcool = 7, loop = 1, screen = 1 }, disks = ["big", "nvme"], lock = "chassis:4u" },
	"switch" = { name = "Switch", u = 1, price = 390, idle = 18.0, max = 22.0, kg = 3.0, places = { psu = 2, bay = 8 }, disks = [], lock = "tool:switch", passes = "network" },
}

## goes: the sort of place it fits. A block's ports: [type, x, y, label, speed in Gb/s], in mm from the corner of a 40 mm wide bay.
const SORTS := {
	"cpu-4" = { goes = "cpu", name = "4 frugal cores", about = "Enough for a storage server.", price = 320, idle = 14.0, max = 50.0, cores = 4, speed = 0.9 },
	"cpu-8" = { goes = "cpu", name = "8 cores", about = "The usual choice.", price = 620, idle = 30.0, max = 175.0, cores = 8, speed = 1.0 },
	"cpu-8f" = { goes = "cpu", name = "8 fast cores", about = "Quick answers. Hot for what it does.", price = 1150, idle = 40.0, max = 260.0, cores = 8, speed = 1.6 },
	"cpu-16" = { goes = "cpu", name = "16 cores", about = "Twice the work for less than twice the power.", price = 1500, idle = 45.0, max = 260.0, cores = 16, speed = 0.95, lock = "part:cpu-16" },
	"cpu-32" = { goes = "cpu", name = "32 small cores", about = "Many jobs at once, each a bit slower.", price = 3300, idle = 70.0, max = 340.0, cores = 32, speed = 0.8, lock = "part:cpu-32" },
	"mem-s" = { goes = "mem", name = "Memory stick", about = "Enough for 4 cores.", price = 90, idle = 3.0, max = 5.0, feeds = 4 },
	"mem-l" = { goes = "mem", name = "Large memory stick", about = "Enough for 16 cores.", price = 420, idle = 4.0, max = 7.0, feeds = 16 },
	"flash" = { goes = "disk", name = "Flash disk", about = "Small and quick.", price = 160, idle = 2.0, max = 5.0, kg = 0.1, tb = 4, rebuild = 2.0 },
	"big" = { goes = "disk", name = "Hard disk", about = "A lot of space for little money. Slow to rebuild.", price = 280, idle = 6.0, max = 9.0, kg = 0.7, tb = 16, rebuild = 1.0 },
	"nvme" = { goes = "disk", name = "Fast flash disk", about = "Rebuilds four times as fast as a hard disk.", price = 390, idle = 5.0, max = 12.0, kg = 0.1, tb = 8, rebuild = 4.0, lock = "part:nvme" },
	"fan" = { goes = "fan", name = "Fan", about = "More fans, and losing one matters less.", price = 20, idle = 3.0, max = 14.0 },
	"psu" = { goes = "psu", name = "Power supply", about = "With two, one feed can fail.", price = 160, idle = 5.0, max = 8.0, kg = 1.0 },
	"card-s" = { goes = "card", name = "Small graphics card", about = "Pictures and light maths.", price = 900, idle = 15.0, max = 120.0, kg = 0.6, graphics = 1, lock = "part:gpu" },
	"card-l" = { goes = "card", name = "Large graphics card", about = "Does four times the work of the small one, and gets very hot.", price = 2800, idle = 40.0, max = 350.0, kg = 1.4, graphics = 4, lock = "part:gpu" },
	"ctl" = { goes = "ctl", name = "Disk controller", about = "Joins the disks into one.", price = 100, idle = 5.0, max = 8.0, rebuild = 1.0 },
	"ctl-b" = { goes = "ctl", name = "Disk controller with battery", about = "Rebuilds twice as fast.", price = 480, idle = 8.0, max = 14.0, rebuild = 2.0 },
	"sec" = { goes = "sec", name = "Security chip", about = "For customers who want encrypted disks.", price = 140, idle = 1.0, max = 2.0, encryption = 1, lock = "part:sec" },
	"cu-2" = { goes = "bay", name = "2 copper ports", about = "Takes any copper cable.", price = 60, idle = 4.0, max = 6.0, ports = [["rj45", 3, 25, "port 1", 1.0], ["rj45", 21, 25, "port 2", 1.0]] },
	"cu-4" = { goes = "bay", name = "4 copper ports", about = "Takes any copper cable.", price = 100, idle = 3.0, max = 5.0, ports = [["rj45", 3, 8, "port 1", 1.0], ["rj45", 3, 24, "port 2", 1.0], ["rj45", 21, 8, "port 3", 1.0], ["rj45", 21, 24, "port 4", 1.0]] },
	"cu-4x" = { goes = "bay", name = "4 fast copper ports", about = "Ten times as fast, and warmer.", price = 340, idle = 8.0, max = 16.0, ports = [["rj45", 3, 8, "port 1", 10.0], ["rj45", 3, 24, "port 2", 10.0], ["rj45", 21, 8, "port 3", 10.0], ["rj45", 21, 24, "port 4", 10.0]] },
	"sfp-2" = { goes = "bay", name = "2 fibre ports", about = "For fibre to the carrier or another switch.", price = 150, idle = 2.0, max = 5.0, ports = [["sfp", 3, 17, "fibre port 1", 10.0], ["sfp", 21, 17, "fibre port 2", 10.0]] },
	"inlet" = { goes = "bay", name = "Extra power inlet", about = "One more cord, for a third outlet to lean on.", price = 190, idle = 5.0, max = 8.0, kg = 1.0, ports = [["c14", 6, 12, "extra power inlet", 0.0]] },
	"cool-copper" = { goes = "cool", name = "Copper cooler with heat pipes", about = "Takes heat away faster than the plain one, so the fans can turn slower.", price = 90, kg = 0.6, holds = 0.72 },
	"cool-tower" = { goes = "cool", name = "Tall cooler with its own fan", about = "The best without water. Too tall for a thin case.", price = 150, idle = 1.0, max = 6.0, kg = 0.9, holds = 0.55, least_u = 2 },
	"cool-water" = { goes = "cool", name = "Water block", about = "Water carries the heat off. It needs a pump and radiator in the same case.", price = 130, kg = 0.4, wet = 0.045, lock = "part:cool-water" },
	"card-water" = { goes = "cardcool", name = "Water block for a graphics card", about = "Replaces the fans of the card. It needs a pump and radiator in the same case.", price = 190, kg = 0.7, wet = 0.04, lock = "part:cool-water" },
	"loop-s" = { goes = "loop", name = "Pump and radiator", about = "Fills itself. Sits in front and takes the place of three disks.", price = 320, idle = 5.0, max = 12.0, kg = 1.6, radiator = 0.05, lock = "part:cool-water" },
	"loop-l" = { goes = "loop", name = "Strong pump and thick radiator", about = "For graphics cards. Takes the place of three disks too.", price = 620, idle = 9.0, max = 24.0, kg = 2.9, radiator = 0.024, least_u = 2, lock = "part:cool-water" },
	"screen" = { goes = "screen", name = "Small screen", about = "Shows what you choose on the front: its name, heat, power or your own words.", price = 45, idle = 1.0, max = 2.0, kg = 0.1 },
	"plate" = { goes = "bay", name = "Cover plate", about = "Keeps air from leaking out.", price = 4, idle = 0.0, max = 0.0 },
}

var sorts: Dictionary = {} ## all of them, with those other parts of the game added and the player's own chips
var _base: Dictionary = {} # without the player's own
var _built: Dictionary = {} # machine id -> { sum, key }, so that only machines that changed are added up again

func order() -> int: return -1

func fresh() -> Dictionary: return { shelf = {} } ## part id -> part

func kinds() -> Dictionary:
	return { gpu = { name = "Graphics server", about = "Three large graphics cards. Well paid work, but it draws as much power as three normal servers.", sort = "server", latch = "gpu", lock = "kind:gpu",
		build = recipe("2u", { cpu = "cpu-16", mem = ["mem-s", 4], disk = ["nvme", 2], fan = ["fan", 6], psu = ["psu", 2], card = ["card-l", 3], ctl = "ctl", bay = "cu-2" }, 1) } }

## A build in short: { fan = ["fan", 6], cpu = "cpu-8" } puts six fans in fan1 to fan6 and one processor in cpu1.
static func recipe(case: String, what: Dictionary, guard := 0) -> Dictionary:
	var out := {}
	for goes: String in what:
		var list: Array = [what[goes]] if what[goes] is String else what[goes]
		var at := 1
		for i in list.size():
			if list[i] is String: for n in (list[i + 1] if i + 1 < list.size() and list[i + 1] is int else 1): out["%s%d" % [goes, at]] = list[i]; at += 1
	return { case = case, guard = guard, parts = out }

func begin() -> void:
	_base.clear()
	var blank := { goes = "", name = "", about = "", price = 0, idle = 0.0, max = 0.0, kg = 0.0, lock = "", ports = [] }
	for more: Dictionary in [SORTS] + game.parts.values().map(func(p: Part) -> Dictionary: return p.part_sorts()):
		for s: String in more: _base[s] = blank.merged(more[s], true)
	learn(game.state)
	for k: Dictionary in game.catalog.all(): if k.build: _finish(k)

## Know the player's own chips in this state. Called when one is made, and when a save is opened or undone.
func learn(state: Dictionary) -> void:
	sorts = _base.duplicate()
	var chips := game.part("chips") as ChipsPart
	if chips: sorts.merge(chips.sorts_in(state), true)
	_built.clear()

func sort(id: String) -> Dictionary: return sorts.get(id, {})
func for_sale(goes := "") -> Array: return sorts.keys().filter(func(s: String) -> bool: return sorts[s].get("shop", true) and (goes == "" or sorts[s].goes == goes))

# ---------- adding up what a machine is ----------

## "disk12" -> "disk"
static func goes(place: String) -> String: return place.rstrip("0123456789")
static func number(place: String) -> int: return place.trim_prefix(goes(place)).to_int()

## Everything the parts decide, laid over the plain kind. `parts` is place -> part.
func sum(build: Dictionary, parts: Dictionary) -> Dictionary:
	var case: Dictionary = CASES[build.case]
	var out := { u = case.u, price = case.price, idle = case.idle, max = case.max, kg = case.kg, passes = case.get("passes", ""), pairs = [], ports = [], drives = 0, parts = {}, lacks = "" }
	var cores := 0
	var fed := 0
	var speed := INF
	var disks: Array = []
	var dead := 0
	var graphics: Variant = 0
	var locked := 0
	var rebuild := 0.0
	for place: String in parts:
		var p: Dictionary = parts[place]
		var s: Dictionary = sorts[p.sort]
		out.price += s.price
		out.kg += s.kg
		out.parts.get_or_add(s.goes, []).append(p)
		if s.goes == "disk":
			disks.append(s)
			if p.broken: dead += 1
		if p.broken and s.goes != "bay": continue
		var fast: float = 1.0 + p.tune * STEP
		out.idle += s.idle
		out.max += s.max if not p.tune else s.max * pow(fast, 3) # a little faster takes a lot more power
		if s.get("graphics"): graphics += s.graphics if not p.tune else snappedf(s.graphics * fast, 0.01)
		if s.get("encryption"): locked = s.encryption
		match s.goes:
			"cpu": cores += s.cores; speed = minf(speed, s.speed * fast)
			"mem": fed += s.feeds
			"ctl": rebuild = s.rebuild
	var foot: float = (case.u - 1) * Catalog.U
	var server: bool = out.passes == ""
	for i in case.places.psu: if parts.has("psu%d" % (i + 1)):
		out.ports.append({ id = "psu%d" % (i + 1), type = "c14", x = 34.0 + i * 78 if server else 24.0 + i * 34, y = foot + 12, label = "power supply %d" % (i + 1), role = "power" })
	if server: out.ports.append({ id = "mgmt", type = "rj45", x = 186.0, y = foot + 25, label = "management port", role = "manage", speed = 1.0 })
	for n in range(1, case.places.bay + 1):
		var p: Dictionary = parts.get("bay%d" % n, {})
		if not p: continue
		var at := bay_at(build.case, n)
		var first: int = out.ports.filter(func(q: Dictionary) -> bool: return q.role in ["net", "power"]).size()
		var i := 0
		for q: Array in sorts[p.sort].ports:
			i += 1
			var port := { id = "bay%d.%d" % [n, i], ref = "%s:%d" % [p.id, i], type = q[0], x = at.x + q[1], y = at.y + q[2], label = q[3], speed = q[4], role = "power" if q[0] in ["c14", "c20"] else "net", block = p.id, broken = p.broken }
			if port.type == "rj45" and q[2] < 12: port.flip = true
			port.merge(p.ports.get(str(i), {}), true)
			out.ports.append(port)
		for pair: Array in sorts[p.sort].get("pairs", []): out.pairs.append(["bay%d.%d" % [n, pair[0]], "bay%d.%d" % [n, pair[1]]])
	var counts := {} # number them as a player would count: port 1 to 24, fibre port 1 to 4
	for q: Dictionary in out.ports: if q.role == "net":
		var word: String = q.label.rstrip("0123456789 ")
		if not word in ["port", "fibre port"]: continue
		counts[word] = counts.get(word, 0) + 1
		q.label = "%s %d" % [("network port" if server else "port") if word == "port" else word, counts[word]]
	if server:
		out.drives = disks.size()
		out.disk_places = case.places.disk ## how many the front has room for, full or empty
		out.cores = cores
		out.rebuild = 0.0 if disks.is_empty() else rebuild * disks.reduce(func(n: float, s: Dictionary) -> float: return minf(n, s.rebuild), INF)
		var gives := { compute = mini(cores, fed) }
		if cores: gives.speed = snappedf(speed, 0.01)
		var smallest: int = 0 if disks.is_empty() else disks.reduce(func(n: int, s: Dictionary) -> int: return mini(n, s.tb), 1_000_000)
		gives.storage = 0 if dead > build.guard or not rebuild else maxi(0, disks.size() - build.guard) * smallest
		if graphics: gives.graphics = graphics
		if locked: gives.encryption = locked
		out.gives = gives
		out.lacks = "It has no processor." if not cores else "It has no memory." if not fed else ""
	for place: String in parts: if goes(place) == "cpu" and InsidePart.shorted(parts[place]): out.lacks = "Liquid metal touches the contacts of processor %d. Wipe it off." % number(place)
	if not parts.keys().any(func(p: String) -> bool: return p.begins_with("psu") and not parts[p].broken): out.lacks = "It has no power supply."
	return out

## Corner of a bay at the rear, in mm.
static func bay_at(case: String, n: int) -> Vector2:
	if case == "switch": return Vector2(112 + (n - 1) * 43, 0)
	var foot: float = (CASES[case].u - 1) * Catalog.U
	if n <= 3: return Vector2(212 + (n - 1) * 84 + 22, foot)
	return Vector2((298 + (n - 4) * 84 if case == "2u" else 44 + (n - 4) * 84) + 22, foot - Catalog.U)

## The kind with everything filled in, for the shop.
func _finish(k: Dictionary) -> void:
	var parts := {}
	for place: String in k.build.parts: parts[place] = _part(k.build.parts[place], "x0", k.build.get("tune", {}).get(place, 0))
	k.merge(sum(k.build, parts), true)
	k.parts = {}
	for q: Dictionary in k.ports: for f: String in ["ref", "block"]: q.erase(f)

func _part(s: String, id: String, tuned := 0) -> Dictionary: return { id = id, sort = s, wear = 0.0, broken = false, ports = {}, tune = tuned }

## game.kind asks this for a machine with parts.
func kind_of(d: Dictionary, base: Dictionary) -> Dictionary:
	var key := hash([d.parts, base.build.case, _guard(d, base), d.get("old", {}).get("caps", [])])
	var was: Dictionary = _built.get(d.id, {})
	if was.get("key") != key:
		was = { key = key, sum = sum({ case = base.build.case, guard = _guard(d, base) }, d.parts) }
		if d.get("old", {}).get("caps", []): was.sum.lacks = "Its main board is dead."
		_built[d.id] = was
	return base.merged(was.sum, true)
func _guard(d: Dictionary, base: Dictionary) -> int: return d.get("guard", base.build.guard)

## The build a machine has now, to show on the workbench or to order again.
func build_of(d: Dictionary) -> Dictionary:
	var base := game.catalog.kind(d.kind)
	var out := {}
	var tuned := {}
	for place: String in d.get("parts", {}):
		out[place] = d.parts[place].sort
		if d.parts[place].tune: tuned[place] = d.parts[place].tune
	if not base.build: return {}
	var build := { case = base.build.case, guard = _guard(d, base), parts = out, tune = tuned }
	var front := FrontPart.of(d, base)
	return build.merged({ front = front }) if front else build

# ---------- finding parts ----------

## The machine this part is in, or {}.
func home(part: String) -> Dictionary:
	var at: Dictionary = game.remember("parts by id", func() -> Dictionary: return _homes(game.state.devices))
	return game.device(at[part][0]) if at.has(part) else {}
func place_of(part: String) -> String:
	var at: Dictionary = game.remember("parts by id", func() -> Dictionary: return _homes(game.state.devices))
	return at[part][1] if at.has(part) else ""
func get_part(id: String) -> Dictionary:
	var d := home(id)
	return d.parts[place_of(id)] if d else data.shelf.get(id, {})
static func _homes(devices: Dictionary) -> Dictionary:
	var out := {}
	for d: Dictionary in devices.values(): for place: String in d.get("parts", {}): out[d.parts[place].id] = [d.id, place]
	return out

## Fresh parts for a machine of this kind. gear.add calls this.
func parts_for(k: Dictionary) -> Dictionary:
	var out := {}
	for place: String in k.build.get("parts", {}): out[place] = _part(k.build.parts[place], game.new_id("x"), k.build.get("tune", {}).get(place, 0))
	return out

# ---------- what fits ----------

## Why this cannot go there, or "". `have` is place -> sort of everything else in the case.
func misfit(case: String, place: String, s: String, have: Dictionary) -> String:
	if not sorts.has(s): return "There is no such part."
	var c: Dictionary = CASES[case]
	var g := goes(place)
	if g != sorts[s].goes: return "A %s does not go there." % sorts[s].name.to_lower()
	if number(place) < 1 or number(place) > c.places.get(g, 0): return "This case has no place for %s." % { cpu = "another processor", mem = "more memory", disk = "more disks", fan = "more fans", psu = "another power supply", card = "graphics cards" if not c.places.get("card", 0) else "another graphics card", cardcool = "graphics cards", loop = "a radiator" if not c.places.get("loop", 0) else "a second radiator", bay = "more ports" }.get(g, "that")
	if c.u < sorts[s].get("least_u", 1): return "It is too tall for this case."
	if g == "disk" and s not in c.disks: return "This case takes %s." % " or ".join(c.disks.map(func(x: String) -> String: return sorts[x].name.to_lower() + "s"))
	if g in ["disk", "card", "loop"]: # a card and a radiator sit where three disks would be, counted from the other end
		var disks := number(place) if g == "disk" else 0
		var cards := number(place) if g == "card" else 0
		var loops := 1 if g == "loop" or have.keys().any(func(p: String) -> bool: return goes(p) == "loop") else 0
		for p: String in have:
			if goes(p) == "disk": disks = maxi(disks, number(p))
			elif goes(p) == "card": cards = maxi(cards, number(p))
		if disks + (cards + loops) * 3 > c.places.disk: return "A graphics card takes the place of three disks. Take some disks out first." if g == "card" else "The radiator takes the place of three disks. Take disks or cards out first." if g == "loop" else "A graphics card or radiator takes up that place."
	return ""

## Why this build cannot exist, or "".
func wrong(build: Dictionary) -> String:
	if not CASES.has(build.get("case")) or not build.get("parts") is Dictionary or not build.get("guard") is int: return "That is not a machine."
	for place: Variant in build.parts:
		if not (place is String or place is StringName) or not build.parts[place] is String or place != "%s%d" % [goes(place), number(place)]: return "That is not a machine."
		var why := misfit(build.case, place, build.parts[place], build.parts)
		if why: return why
	var tuned: Variant = build.get("tune", {})
	if not tuned is Dictionary: return "That is not a machine."
	for place: Variant in tuned: if not build.parts.has(place) or not can_tune(build.parts[place]) or not tuned[place] is int or absi(tuned[place]) > TUNES: return "That cannot be tuned like that."
	var disks: int = build.parts.keys().filter(func(p: String) -> bool: return goes(p) == "disk").size()
	if build.guard < 0 or build.guard > 2 or (build.guard and disks < build.guard + 1): return "It needs more disks to survive losing %s." % ("two" if build.guard == 2 else "one")
	return FrontPart.wrong(build.get("front", {}))

## The first thing in this build the player may not use yet, as a sentence, or "".
func locked(build: Dictionary, had := {}) -> String:
	var why := game.lock_reason(CASES[build.case].lock) if CASES[build.case].lock and had.is_empty() else ""
	for place: String in build.parts:
		var s: String = build.parts[place]
		if not why and sorts[s].lock and s not in had.get("parts", {}).values(): why = game.lock_reason(sorts[s].lock)
	if not why and build.get("tune", {}) != had.get("tune", {}): why = game.lock_reason("tool:tune")
	return why

# ---------- what the player does ----------

const TUNES := 3
const STEP := 0.07 ## how much faster one step of tuning is
func can_tune(s: String) -> bool: return sorts[s].goes in ["cpu", "card"]
## From -3, frugal, to 3, fast. Can be done while the machine runs, and costs nothing but power.
func tune(machine: String, place: String, level: int) -> Dictionary:
	var p: Dictionary = game.device(machine).get("parts", {}).get(place, {})
	if not p or not can_tune(p.sort): return Game.no("That cannot be tuned.")
	level = clampi(level, -TUNES, TUNES)
	var why := game.lock_reason("tool:tune")
	if why: return Game.no(why)
	if level == p.tune: return Game.yes()
	game.mark("tune %s %s" % [machine, place])
	p.tune = level
	game.touch("tune")
	return Game.yes()

func buy_part(s: String) -> Dictionary:
	if s not in for_sale(): return Game.no("That is not for sale.")
	var why := game.lock_reason(sorts[s].lock) if sorts[s].lock else ""
	if not why: why = game.money.cannot(sorts[s].price)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(sorts[s].price, sorts[s].name)
	var p := _part(s, game.new_id("x"))
	data.shelf[p.id] = p
	game.touch("shelf")
	return Game.yes({ part = p.id })

## A used part is worth less, and a broken one next to nothing.
func worth(p: Dictionary) -> int: return roundi(sorts[p.sort].price * (0.05 if p.broken else 0.5 * (1.0 - 0.8 * p.wear)))

func machine_worth(d: Dictionary) -> int:
	var k := game.kind(d)
	if not d.has("parts") or not k.build: return k.price / 2
	if d.has("old"): return game.part("salvage").worth(d)
	return d.parts.values().reduce(func(n: int, p: Dictionary) -> int: return n + worth(p), CASES[k.build.case].price / 2)

func sell_part(id: String) -> Dictionary:
	if not data.shelf.has(id): return Game.no("Take it out of the machine first." if home(id) else "That is already gone.")
	game.mark()
	game.money.refund(worth(data.shelf[id]))
	data.shelf.erase(id)
	game.touch("shelf")
	return Game.yes()

## Disks, fans and one of two power supplies come out while the machine runs. The rest needs it switched off.
func _in_the_way(d: Dictionary, place: String) -> String:
	if not d.get("parts"): return "This has no parts you can change."
	var p: Dictionary = d.parts.get(place, {})
	if d.on and not game.rules.hot_swap: return "Switch it off first. You do not know yet how to do this while it runs."
	if d.on and goes(place) not in ["disk", "fan", "psu"]: return "Switch it off first."
	if d.on and goes(place) == "psu" and p and not d.parts.keys().any(func(o: String) -> bool: return o != place and goes(o) == "psu" and not d.parts[o].broken): return "Switch it off first, this is its only working power supply."
	if goes(place) == "psu" and game.gear.cable_at("%s:%s" % [d.id, place]): return "Unplug its power cord first."
	return ""

func take(machine: String, place: String) -> Dictionary:
	var d := game.device(machine)
	if not d or not d.get("parts", {}).has(place): return Game.no("There is nothing there.")
	var p: Dictionary = d.parts[place]
	var why := _in_the_way(d, place)
	if not why and _plugged(p): why = "Unplug its cables first."
	if why: return Game.no(why)
	game.mark()
	d.parts.erase(place)
	data.shelf[p.id] = p
	game.touch("parts")
	game.happened.emit("part_out", { device = machine, place = place, part = p.id })
	return Game.yes({ part = p.id })

## Fit a part from the shelf, or move it from another place or machine. A block of ports keeps its settings and its cables.
func put(id: String, machine: String, place: String) -> Dictionary:
	var d := game.device(machine)
	var p := get_part(id)
	if not d or not p: return Game.no("That is already gone.")
	if not game.catalog.kind(d.kind).build: return Game.no("This has no parts you can change.")
	var from := home(id)
	var was := place_of(id)
	if from and from.id == machine and was == place: return Game.yes()
	if d.parts.has(place): return Game.no("There is already a part there.")
	var have := build_of(d)
	if from and from.id == machine: have.parts.erase(was)
	var why := misfit(have.case, place, p.sort, have.parts)
	if not why: why = _in_the_way(d, place)
	if not why and from: why = _in_the_way(from, was)
	if why: return Game.no(why)
	if from and from.id != machine: for c: Dictionary in _cables(p):
		for ref: String in [c.a, c.b]: if game.gear.owner(ref).get("id") == machine: return Game.no("One of its cables goes to that machine. Unplug it first.")
	if from and sorts[p.sort].ports and _cables(p): # try it, to see if the cables still reach
		from.parts.erase(was)
		d.parts[place] = p
		game.touch("parts")
		var short := game.wiring.too_short()
		d.parts.erase(place)
		from.parts[was] = p
		game.touch("parts")
		if short: return Game.no("One of its cables is too short for that.")
	game.mark()
	if from: from.parts.erase(was)
	else: data.shelf.erase(id)
	d.parts[place] = p
	game.touch("parts")
	game.happened.emit("part_in", { device = machine, place = place, part = id })
	return Game.yes()

## Like put, but whatever is there makes way: it goes where the new part came from when it fits there, and else on the shelf.
func swap(id: String, machine: String, place: String) -> Dictionary:
	var d := game.device(machine)
	var p := get_part(id)
	var old: Dictionary = d.get("parts", {}).get(place, {}) if d else {}
	if not p or not old: return put(id, machine, place)
	var from := home(id)
	var was := place_of(id)
	if old.id == id: return Game.yes()
	var have := build_of(d)
	have.parts.erase(place)
	if from and from.id == machine: have.parts.erase(was)
	var why := misfit(have.case, place, p.sort, have.parts)
	if not why: why = _in_the_way(d, place)
	if not why and from: why = _in_the_way(from, was)
	if not why and (_plugged(p) or _plugged(old)): why = "Unplug its cables first."
	if why: return Game.no(why)
	game.mark()
	var back := false
	if from:
		from.parts.erase(was)
		var rest := build_of(from)
		back = misfit(rest.case, was, old.sort, rest.parts) == ""
		if back: from.parts[was] = old
	else: data.shelf.erase(id)
	if not back: data.shelf[old.id] = old
	d.parts[place] = p
	game.touch("parts")
	if from: game.happened.emit("part_out", { device = from.id, place = was, part = id })
	game.happened.emit("part_in", { device = machine, place = place, part = id })
	return Game.yes({ out = old.id })

func _cables(p: Dictionary) -> Array: return game.cables().filter(func(c: Dictionary) -> bool: return c.a.get_slice(":", 0) == p.id or c.b.get_slice(":", 0) == p.id)
func _plugged(p: Dictionary) -> bool: return not sorts[p.sort].ports.is_empty() and not _cables(p).is_empty()

## Put this sort of part in a place, in one go and one undo: the best one on the shelf, or else a new one.
## What was there goes on the shelf. Gives { cost }.
func fit(machine: String, place: String, s: String) -> Dictionary:
	var d := game.device(machine)
	if not d or not game.catalog.kind(d.kind).build: return Game.no("This has no parts you can change.")
	var old: Dictionary = d.parts.get(place, {})
	var have := build_of(d)
	have.parts.erase(place)
	var why := misfit(have.case, place, s, have.parts)
	if not why: why = _in_the_way(d, place)
	if not why and old and _plugged(old): why = "Unplug its cables first."
	if why: return Game.no(why)
	var spare := _best_first().filter(func(p: Dictionary) -> bool: return p.sort == s and not p.broken and not p.get("unsure"))
	if not spare:
		why = "That is not for sale." if s not in for_sale() else game.lock_reason(sorts[s].lock) if sorts[s].lock else ""
		if not why: why = game.money.cannot(sorts[s].price)
		if why: return Game.no(why)
	game.mark()
	if not spare: game.money.pay(sorts[s].price, sorts[s].name)
	var p: Dictionary = spare[0] if spare else _part(s, game.new_id("x"))
	data.shelf.erase(p.id)
	if old: data.shelf[old.id] = old
	d.parts[place] = p
	game.touch("parts")
	if old: game.happened.emit("part_out", { device = machine, place = place, part = old.id })
	game.happened.emit("part_in", { device = machine, place = place, part = p.id })
	return Game.yes({ cost = 0 if spare else sorts[s].price })

## What a player should know before they build it, worst first.
func worries(k: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if k.lacks: out.append(k.lacks)
	if k.sort != "network":
		if k.gives.compute < k.cores: out.append("There is memory for %d of its %d cores." % [k.gives.compute, k.cores])
		if k.drives and not k.rebuild: out.append("Its disks need a disk controller.")
		elif k.drives and not k.build.guard: out.append("Losing one disk loses the data.")
	if not k.ports.any(func(p: Dictionary) -> bool: return p.role == "net"): out.append("It has no network port.")
	if not k.lacks and k.ports.filter(func(p: Dictionary) -> bool: return p.role == "power").size() == 1: out.append("It has one power cord, so it stops when that feed does.")
	return out

## Settings of one port in a block: name, paint, network, speed, on, or anything else. null puts a setting back.
func set_port(ref: String, name: String, value: Variant) -> Dictionary:
	var p := get_part(ref.get_slice(":", 0))
	var n := ref.get_slice(":", 1)
	if not p or n.to_int() < 1 or n.to_int() > sorts[p.sort].ports.size(): return Game.no("That port cannot be changed.")
	if name in FIXED: return Game.no("That is part of the hardware.")
	game.mark("port " + ref + name)
	if value == null: p.ports.get(n, {}).erase(name)
	else: p.ports.get_or_add(n, {})[name] = value
	if p.ports.get(n) == {}: p.ports.erase(n)
	game.touch("port")
	return Game.yes()
const FIXED := ["id", "ref", "type", "x", "y", "block", "role", "flip", "broken"] ## what a port setting may never change

# ---------- designs and refits ----------

## Save a build under a name. It is then for sale like any machine. Gives { kind }.
func design(name: String, build: Dictionary) -> Dictionary:
	name = name.strip_edges().left(40)
	if not name: return Game.no("Give your design a name first.")
	var why := wrong(build)
	if not why: why = locked(build)
	if not why and game.catalog.all().any(func(k: Dictionary) -> bool: return k.shop and k.name.to_lower() == name.to_lower()): why = "There is already a machine with that name."
	if why: return Game.no(why)
	game.mark()
	var id := game.catalog.design(_shape(name, build))
	if not id: game.unmark(); return Game.no("That cannot be built.")
	game.touch("design")
	return Game.yes({ kind = id })

func _shape(name: String, build: Dictionary) -> Dictionary:
	var k := Catalog.BLANK.duplicate(true)
	k.merge({ name = name, sort = "network" if CASES[build.case].get("passes") else "server", build = build.duplicate(true) }, true)
	_finish(k)
	k.latch = "gpu" if k.gives.get("graphics") else "storage" if k.gives.get("storage", 0) >= 80 else "compute"
	k.about = describe(k)
	return k

## One plain sentence or two about what it does and what it survives.
func describe(k: Dictionary) -> String:
	var out: Array[String] = []
	if k.sort == "network": out.append("%d ports." % k.ports.filter(func(p: Dictionary) -> bool: return p.role == "net").size())
	else:
		out.append("%d cores and %d TB." % [k.gives.compute, k.gives.storage])
		if k.drives: out.append("Survives losing %s." % ("two disks" if k.build.guard == 2 else "a disk") if k.build.guard else "Losing a disk loses its data.")
	if k.ports.filter(func(p: Dictionary) -> bool: return p.role == "power").size() < 2: out.append("One power cord, so it stops when that feed does.")
	return " ".join(out)

## Machines built from it stay as they are.
func drop_design(id: String) -> Dictionary:
	if not game.state.kinds.has(id): return Game.no("That design is already gone.")
	game.mark()
	if game.devices().any(func(d: Dictionary) -> bool: return d.kind == id) or game.part("templates").uses(id): game.state.kinds[id].shop = false
	else: game.state.kinds.erase(id)
	game.touch("design")
	return Game.yes()

## What it takes to turn a machine into this build: { ok, why, cost, buy, back }. Parts on the shelf are used first.
func quote(machine: String, build: Dictionary) -> Dictionary:
	var d := game.device(machine)
	if not d or not game.catalog.kind(d.kind).build: return Game.no("This has no parts you can change.")
	var had := build_of(d)
	var why := "The case itself cannot be swapped." if build.get("case") != had.case else wrong(build)
	if not why: why = locked(build, had)
	if why: return Game.no(why)
	var spare := {}
	for p: Dictionary in _best_first(): if not p.broken and not p.get("unsure"): spare.get_or_add(p.sort, []).append(p.id)
	var buy: Array[String] = []
	var use := {} # place -> id of a part on the shelf
	var back: Array[String] = []
	for place: String in had.parts: if build.parts.get(place) != had.parts[place]: back.append(place)
	for place: String in build.parts:
		if had.parts.get(place) == build.parts[place]: continue
		if spare.get(build.parts[place]): use[place] = spare[build.parts[place]].pop_front()
		else: buy.append(place)
	return Game.yes({ cost = buy.reduce(func(n: int, p: String) -> int: return n + sorts[build.parts[p]].price, 0), buy = buy, use = use, back = back })
func _best_first() -> Array:
	var all: Array = data.shelf.values()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.wear < b.wear)
	return all

## Change a machine into this build in one go. What comes out goes on the shelf.
func refit(machine: String, build: Dictionary) -> Dictionary:
	var q := quote(machine, build)
	if not q.ok: return q
	var d := game.device(machine)
	var guard_now: int = build_of(d).guard
	if q.buy.is_empty() and q.back.is_empty() and q.use.is_empty() and build.guard == guard_now and build.get("tune", {}) == build_of(d).tune and build.get("front", {}) == build_of(d).get("front", {}): return q
	if d.on: return Game.no("Switch it off first.")
	for place: String in q.back:
		if goes(place) == "psu" and not build.parts.has(place) and game.gear.cable_at("%s:%s" % [d.id, place]): return Game.no("Unplug power supply %d first." % number(place))
		if _plugged(d.parts[place]): return Game.no("Unplug the cables of the ports you take out first.")
	var why := game.money.cannot(q.cost)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(q.cost, "Parts")
	for place: String in q.back:
		data.shelf[d.parts[place].id] = d.parts[place]
		d.parts.erase(place)
	for place: String in q.use:
		d.parts[place] = data.shelf[q.use[place]]
		data.shelf.erase(q.use[place])
	for place: String in q.buy: d.parts[place] = _part(build.parts[place], game.new_id("x"))
	d.guard = build.guard
	for place: String in d.parts: d.parts[place].tune = build.get("tune", {}).get(place, 0)
	if build.has("front"): d.front = build.front.duplicate()
	game.touch("parts")
	game.happened.emit("refit", { device = machine })
	return q

# ---------- opening a save ----------

## Called by gear.checked before anything asks what a machine is. Parts that cannot be there are left out.
func clean(s: Dictionary) -> void:
	var seen := {}
	for id in s.kinds.keys(): # designs are added up again, so a save cannot claim more than its parts give
		var k: Dictionary = s.kinds[id]
		if k.build: k.merge(_shape(k.name, k.build).merged({ shop = k.shop }, true), true); k.kind = id
	for d: Variant in s.devices.values():
		if not d is Dictionary: continue
		var base: Dictionary = s.kinds.get(d.get("kind"), game.catalog._own.get(d.get("kind"), {}))
		if not base or not base.build: d.erase("parts"); d.erase("guard"); continue
		if not d.get("parts") is Dictionary: # from before machines had parts
			d.parts = {}
			for place: String in base.build.parts:
				d.parts[place] = _part(base.build.parts[place], "x%d" % s.next)
				s.next += 1
		var have := {}
		for place in d.parts.keys():
			var p := _good(d.parts[place], seen)
			if not p or not (place is String or place is StringName) or place != "%s%d" % [goes(place), number(place)] or misfit(base.build.case, place, p.sort, have): d.parts.erase(place); continue
			d.parts[place] = p
			have[place] = p.sort
		if d.has("guard") and wrong({ case = base.build.case, guard = d.guard, parts = have }): d.erase("guard")
	if not s.parts.has("bench"): return
	var shelf: Dictionary = s.parts.bench.shelf
	for id in shelf.keys():
		var p := _good(shelf[id], seen)
		if p and p.id == id: shelf[id] = p
		else: shelf.erase(id)

## Are these settings for ports that this block has?
func good_settings(s: String, ports: Dictionary) -> bool:
	return ports.keys().all(func(n: Variant) -> bool: return n is String and ports[n] is Dictionary and n.to_int() >= 1 and n.to_int() <= sorts[s].ports.size() and not FIXED.any(func(f: String) -> bool: return ports[n].has(f)))

func _good(raw: Variant, seen: Dictionary) -> Dictionary:
	if not raw is Dictionary or not raw.get("sort") is String or not sorts.has(raw.sort): return {}
	var p := Game.fill(raw, _part(raw.sort, ""))
	if not p.id.begins_with("x") or p.id.contains(":") or seen.has(p.id): return {}
	seen[p.id] = true
	p.wear = clampf(p.wear, 0.0, 1.0) if is_finite(p.wear) else 0.0
	p.tune = clampi(p.tune, -TUNES, TUNES) if can_tune(p.sort) else 0
	if p.has("unsure") and not p.unsure is bool: p.erase("unsure")
	if p.has("paste") and (sorts[p.sort].goes != "cpu" or not InsidePart.good_paste(p.paste)): p.erase("paste")
	for n in p.ports.keys():
		if not (n is String or n is StringName) or not p.ports[n] is Dictionary or n.to_int() < 1 or n.to_int() > sorts[p.sort].ports.size(): p.ports.erase(n); continue
		for f in FIXED: p.ports[n].erase(f)
	return p

class_name FrontPart extends Part
## The front of a server, for looks and for reading: a cover over the disks, handles, the latch that opens it, and what its
## small screen shows. All of it is free. Only the screen itself is a part, see "screen" in bench.gd.
##   d.front or build.front  { cover, holes, paint, handle, latch, trim, show, words, ink }. A field that is not there is as it came.
## A design keeps its front, so copies look the same.

const COVERS := { ## open: the share that lets air through
	"" = { name = "None", open = 1.0 },
	"slots" = { name = "Slots", open = 0.5 },
	"mesh" = { name = "Mesh", open = 0.6 },
	"honey" = { name = "Honeycomb", open = 0.65 },
	"waves" = { name = "Waves", open = 0.45 },
	"own" = { name = "My own holes", open = 0.0 }, # counted, see lets_through
}
const HANDLES := { "" = "As it came", "bar" = "Bars", "loop" = "Bows", "grip" = "Grips", "none" = "None" }
const LATCHES := { "" = "Push button", "lever" = "Lever", "slide" = "Slider", "key" = "Key" }
const SHOWS := { "name" = "Name", "heat" = "Hottest chip", "watts" = "Power", "work" = "Work, as a line", "address" = "Network address", "words" = "My own words" }
const ACROSS := 44 ## own holes: 44 across, and 4 for each unit of height
const DOWN := 4
const ENOUGH := 0.35 ## a cover this open costs no cooling

func order() -> int: return 3

static func of(d: Dictionary, base: Dictionary) -> Dictionary: return d.get("front", base.build.get("front", {})) if base.get("build") else {}
## How this machine's front is now.
func now(d: Dictionary) -> Dictionary: return of(d, game.catalog.kind(d.kind))

## 1 when enough air gets in, less when the cover is too closed.
static func lets_through(front: Dictionary) -> float: return clampf(open_share(front) / ENOUGH, 0.1, 1.0)
static func open_share(front: Dictionary) -> float:
	if front.get("cover", "") != "own": return COVERS[front.get("cover", "")].open
	var holes: String = front.get("holes", "")
	return float(holes.count("1")) / holes.length() * 0.8 if holes else 0.0 # a round hole fills most of its square

static func wrong(front: Variant) -> String:
	if not front is Dictionary: return "That is not a front."
	for f: Variant in front:
		if f not in ["cover", "holes", "paint", "handle", "latch", "trim", "show", "words", "ink"] or not front[f] is String: return "That is not a front."
	if not COVERS.has(front.get("cover", "")) or not HANDLES.has(front.get("handle", "")) or not LATCHES.has(front.get("latch", "")) or not SHOWS.has(front.get("show", "name")): return "That is not a front."
	for f: String in ["paint", "trim", "ink"]: if front.get(f) and not LooksPart.good(front[f]): return "That is not a colour."
	var holes: String = front.get("holes", "")
	if holes.length() > ACROSS * DOWN * 4 or holes.count("1") + holes.count("0") != holes.length(): return "That is not a pattern."
	return "That is too long for the screen." if front.get("words", "").length() > 60 else ""

## One choice for one machine, or for every machine of the same kind. "" puts it back as it came.
func set_front(machine: String, field: String, value: String, alike := false) -> Dictionary:
	var d := game.device(machine)
	if not d or game.catalog.kind(d.kind).build.is_empty(): return Game.no("Its front cannot be changed.")
	var next := changed(now(d), field, value, game.kind(d).u)
	var why := wrong(next)
	if why: return Game.no(why)
	game.mark("front %s %s" % [machine, field])
	for o: Dictionary in game.devices() if alike else [d]: if o.kind == d.kind: o.front = changed(now(o), field, value, game.kind(o).u)
	game.touch("paint")
	return Game.yes()
static func changed(front: Dictionary, field: String, value: String, u: int) -> Dictionary:
	var next := front.duplicate()
	if value: next[field] = value
	else: next.erase(field)
	if next.get("cover") == "own" and next.get("holes", "").length() != ACROSS * DOWN * u: next.holes = first_holes(u)
	return next
## Something to start from: a round field of holes, dense in the middle.
static func first_holes(u: int) -> String:
	var out := ""
	for y in DOWN * u: for x in ACROSS: out += "1" if (x + y) % 2 == 0 or absf(x - ACROSS / 2.0 + 0.5) < 8 + y % 2 else "0"
	return out

## Put the front of one machine on another.
func copy(from: String, to: String) -> Dictionary:
	var a := game.device(from)
	var b := game.device(to)
	if not a or not b: return Game.no("That is already gone.")
	return give(now(a), to)
func give(front: Dictionary, to: String) -> Dictionary:
	var d := game.device(to)
	if not d or game.catalog.kind(d.kind).build.is_empty(): return Game.no("Its front cannot be changed.")
	game.mark()
	d.front = front.duplicate()
	if front.get("cover") == "own" and front.holes.length() != ACROSS * DOWN * game.kind(d).u: d.front.holes = first_holes(game.kind(d).u)
	game.touch("paint")
	return Game.yes()

## What stands on the small screen: { text, small, line }. line: 0 to 1, how much of the bar is filled, or -1.
func says(d: Dictionary) -> Dictionary:
	var f := now(d)
	var on := game.power.running(d) if d.get("rack") else false
	match f.get("show", "name"):
		"words": return { text = f.get("words", "") if f.get("words") else "Hello", small = "", line = -1.0 }
		"heat":
			var h := game.inside.hottest(d) if on else {}
			return { text = "%d°C" % roundi(h.degrees), small = game.inside.name_of(h.place, d.parts), line = clampf((h.degrees - 20.0) / (game.rules.chip_slow - 20.0), 0.0, 1.0) } if h else { text = "– °C", small = "Hottest chip", line = 0.0 }
		"watts": return { text = PowerPart.text(game.power.watts(d) if on else 0.0), small = "Power", line = clampf(game.power.watts(d) / maxf(1.0, game.kind(d).max), 0.0, 1.0) if on else 0.0 }
		"work": return { text = "%d%%" % roundi(game.power.busy(d) * game.power.work(d) * 100) if on else "0%", small = "Work", line = game.power.busy(d) * game.power.work(d) if on else 0.0 }
		"address":
			var a: Dictionary = game.network.address(d.id) if on else {}
			return { text = a.get("ip", "") if a.get("ip") else "No address", small = "", line = -1.0 }
	return { text = d.name, small = "", line = -1.0 }

func loaded() -> void:
	for d: Dictionary in game.devices(): if d.has("front") and (wrong(d.front) or game.catalog.kind(d.kind).build.is_empty()): d.erase("front")

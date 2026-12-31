class_name AlertsPart extends Part
## What the player should know now, in plain words. Every part tells its own in alerts():
##   { id, level, target, title, fix }, and if it helps: place, rack, seconds (time left), slot, sort
## level 1: machines are down or about to be. 2: something has lost its backup. 3: worth knowing.

func order() -> int: return 95

## Worst first.
func list() -> Array:
	var out := [[], [], []]
	for p: Part in game.parts.values(): for a: Dictionary in p.alerts(): out[clampi(a.level, 1, 3) - 1].append(a)
	return out[0] + out[1] + out[2]
## The ones about this rack or machine.
func about(ref: String) -> Array: return list().filter(func(a: Dictionary) -> bool: return a.target == ref or a.get("rack", "") == ref)

static func say(id: String, level: int, target: String, title: String, fix: String, more := {}) -> Dictionary:
	return { id = id, level = level, target = target, title = title, fix = fix }.merged(more, true)

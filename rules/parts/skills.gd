class_name SkillsPart extends Part
## What the player is good at. One skill for every place they have, and they may swap them at any time.

## skill -> { name, about, change(rules): the rules it changes }
const LIST := {
	cables = { name = "Cable expert", about = "Cables cost nothing, and loose ones no longer block the air.", change = { cable_price = 0.0, cable_leak = 0.0 } },
	cooling = { name = "Cooling expert", about = "Machines take 4 degrees more before they slow down or stop, and cooling asks a third less power.", add = { slow_at = 4.0, stop_at = 4.0, again_at = 4.0 }, times = { cooling_power = 0.67 } },
	network = { name = "Network expert", about = "Firewalls last four times as long, and a cut line in the street is mended in three hours.", change = { line_hours = 3.0 }, times = { firewall_life = 4.0 } },
	chips = { name = "Chip designer", about = "The first batch of your own chip costs a quarter.", times = { chip_price = 0.25 } },
	deals = { name = "Dealmaker", about = "Two more offers to choose from, and everybody pays up to 10% more.", add = { offers_shown = 2, goodwill = 0.1 } },
	energy = { name = "Energy saver", about = "A better contract: electricity costs a quarter less.", times = { energy_price = 0.75 } },
}

func order() -> int: return 90
func fresh() -> Dictionary: return { chosen = [] }
func loaded() -> void:
	var good: Array = []
	for s: Variant in data.chosen: if s is String and LIST.has(s) and s not in good: good.append(s)
	data.chosen = good

func room_for() -> int: return mini(game.room.rooms().size(), LIST.size()) ## how many skills fit now
func has(skill: String) -> bool: return skill in data.chosen

func choose(skill: String, on: bool) -> Dictionary:
	if not LIST.has(skill): return Game.no("There is no such skill.")
	if on == has(skill): return Game.yes()
	if on and data.chosen.size() >= room_for(): return Game.no("Let go of another skill first. Each new place gives room for one more.")
	game.mark()
	if on: data.chosen.append(skill)
	else: data.chosen.erase(skill)
	game.bend_again()
	if on: game.part("customers").refill()
	return Game.yes()

func bends(now: Dictionary) -> Dictionary:
	var out := {}
	for s: Variant in data.chosen:
		if not s is String or not LIST.has(s): continue
		var x: Dictionary = LIST[s]
		out.merge(x.get("change", {}), true)
		for k: String in x.get("add", {}): if now.has(k): out[k] = now[k] + x.add[k]
		for k: String in x.get("times", {}): if now.has(k): out[k] = now[k] * x.times[k]
	return out

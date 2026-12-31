class_name OwnRulesPart extends Part
## Which rules the player can change one by one, in words. A part offers its own rules in choices(), see rules/part.gd.
## The changes themselves are kept by Game.set_rule, on top of the mode.

const LIST := {
	money = { group = "Money", name = "Money", about = "Off: everything is free." },
	income = { group = "Money", name = "Customers pay", options = [[0.5, "half"], [1.0, "as usual"], [1.5, "one and a half times"], [2.0, "double"], [4.0, "four times"]] },
	energy_price = { group = "Money", name = "Electricity costs", options = [[0.0, "nothing"], [0.14, "half"], [0.28, "as usual"], [0.56, "double"], [1.12, "four times"]] },
	locks = { group = "Money", name = "Earn better parts", about = "Off: everything can be used from the start." },
	instant_trip = { group = "Power", name = "Breakers open at once", about = "Off: they give you a moment." },
	start_seconds = { group = "Power", name = "Machines start", options = [[0.0, "at once"], [5.0, "as usual"], [20.0, "slowly"]] },
	tug_out = { group = "Handling", name = "A hard pull takes a plug out", about = "" },
	hours_per_second = { group = "Time", name = "One second at normal speed is", options = [[0.25, "15 minutes"], [0.5, "half an hour"], [1.0, "an hour"], [2.0, "2 hours"]] },
}

## [{ rule, group, name, about, options, now, usual, mine }]. A rule without options is a switch.
func offered() -> Array:
	var all := LIST.duplicate(true)
	for p: Part in game.parts.values(): all.merge(p.choices(), true)
	var plain := {}
	for p: Part in game.parts.values(): plain.merge(p.rules(), true)
	plain.merge(Game.BASE_RULES)
	plain.merge(Modes.LIST[game.state.mode].rules, true)
	var out := []
	for r: String in all: if game.rules.has(r):
		out.append({ about = "", options = [] }.merged(all[r], true).merged({ rule = r, now = game.rules[r], usual = plain[r], mine = game.state.own_rules.has(r) }, true))
	return out

func choose(rule: String, value: Variant) -> Dictionary:
	for o: Dictionary in offered(): if o.rule == rule:
		if not (o.options.any(func(x: Array) -> bool: return typeof(x[0]) == typeof(value) and x[0] == value) if o.options else value is bool) and value != o.usual: return Game.no("That is not one of the choices.")
		game.mark()
		game.set_rule(rule, null if value == o.usual else value)
		return Game.yes()
	return Game.no("There is no such rule.")
func reset() -> void:
	game.mark()
	for r: String in game.state.own_rules.keys(): game.set_rule(r, null)

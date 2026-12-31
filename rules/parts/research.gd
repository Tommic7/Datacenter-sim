class_name ResearchPart extends Part
## The research tree. Doing something for the first time gives one pick, and a pick opens one item.
## No points and no waiting. An item only shows when something in the game uses it: a machine with that
## `lock`, or a part that called uses().

## branch -> items in order. Each: [id, name, what it gives you]
const TREE := {
	machines = [
		["part:cpu-16", "Sixteen cores", "Servers with twice the cores in the same space."],
		["chassis:4u", "Tall cases", "Room for many more disks and cards."],
		["part:nvme", "Fast disks", "Smaller, but far quicker."],
		["part:cpu-32", "Thirty-two cores", "The most cores one processor can have."],
		["part:gpu", "Graphics cards", "For film, forecasts and learning machines."],
		["part:sec", "Security chip", "Encrypts disks without slowing them down."],
		["tool:tune", "Tuning", "Run a chip slow and cool, or fast and hot."],
		["tool:chip", "Your own chip", "Design it block by block."],
	],
	power = [
		["kind:switch-2", "Switch with two cords", "Keeps working when one feed fails."],
		["battery:2", "Bigger battery", "More time without the grid."],
		["battery:3", "Biggest battery", "A whole evening without the grid."],
		["generator", "Generators", "Hours without the grid."],
		["green:sun", "Solar panels", "Free power while the sun shines."],
		["green:wind", "Wind turbine", "Free power when it blows."],
		["green:water", "Water power", "A little power, day and night."],
		["green:store", "Power store", "Keep what you make for the night."],
		["green:homes", "Heat for homes", "Neighbours pay for your warm air."],
	],
	network = [
		["kind:poe", "Switch that feeds gadgets", "Power and network in one cable."],
		["kind:ap", "Access points", "Wi-Fi for people and sensors."],
		["kind:firewall-2", "Better firewall", "Also stops floods."],
		["kind:fibre", "Fibre of your own", "Join two buildings."],
		["kind:firewall-3", "Best firewall", "Stops everything, and survives a dead part."],
		["tool:switch", "Your own switch", "Choose every port."],
	],
	cooling = [
		["kind:cooler-2", "Second air handler", "Cooling that survives a dead fan."],
		["kind:aisle", "Aisle doors", "Keeps hot and cold air apart."],
		["kind:freecool", "Outside air", "Free cooling on cold days."],
		["part:cool-water", "Water cooling", "For the hottest servers."],
		["part:paste-metal", "Liquid metal paste", "Takes heat out of a chip faster than anything else."],
	],
	automation = [
		["tool:template", "Rack templates", "Place a finished rack again in one go."],
		["sensors", "Sensors", "See and measure from anywhere."],
		["rules", "Rules", "When this happens, do that."],
		["robot:patch", "Patch robot", "Plugs in cables as you showed it."],
		["robot:repair", "Repair robot", "Swaps parts as you showed it."],
	],
}

var _used := { "battery:2": true, "battery:3": true, "generator": true, "rules": true, "robot:patch": true, "tool:chip": true, "tool:tune": true } # ids that something other than a machine or a part asks for

func order() -> int: return 80
func fresh() -> Dictionary: return { known = {}, picks = 0, firsts = {} } ## firsts: what already gave a pick

func begin() -> void: game.happened.connect(_on)
func undone(was: Dictionary) -> void: for k in was: data[k] = was[k]

## A part that locks something without a machine in the shop says so here, in begin().
func uses(item: String) -> void: _used[item] = true

func _on(what: String, info: Dictionary) -> void:
	match what:
		"moved_in": first("place " + info.sort, "You moved into a new place: %s." % RoomPart.PLACES[info.sort].name.to_lower())
		"rival_bought": first("bought " + info.rival, "You bought %s." % info.name)
		"rescued_machine": first("old machine", "You made an old machine work again.")
		"test_over": if info.first: first("proof " + info.test, "You proved it: %s." % game.part("record").tests[info.test].name.to_lower())
		"live":
			if info.n > 0: first("stage %s %d" % [info.client, info.n], "%s grew with you." % Clients.who(info.client).name)
			for need: String in info.needs: first("need " + need, "First customer with: %s." % Clients.NEEDS[need].name.to_lower())

## Something was done for the first time. Gives a pick, once for each key.
func first(key: String, about: String) -> void:
	if data.firsts.has(key): return
	data.firsts[key] = game.state.hours
	data.picks += 1
	game.touch("research")
	game.happened.emit("pick", { about = about })

func item(id: String) -> Array:
	for branch: String in TREE: for i: Array in TREE[branch]: if i[0] == id: return i
	return []

## The items of a branch that mean something in this game.
func shown(branch: String) -> Array:
	return TREE[branch].filter(func(i: Array) -> bool: return _used.has(i[0]) or (i[0].begins_with("green:") and game.part("green") != null) or game.bench.sorts.values().any(func(s: Dictionary) -> bool: return s.lock == i[0]) or BenchPart.CASES.values().any(func(c: Dictionary) -> bool: return c.lock == i[0]) or game.catalog.all().any(func(k: Dictionary) -> bool: return k.lock == i[0]))

## Why this item cannot be opened now, or "".
func cannot(id: String) -> String:
	if data.known.has(id): return "You already know this."
	for branch: String in TREE:
		var list: Array = shown(branch)
		for n: int in list.size(): if list[n][0] == id:
			if n > 0 and not data.known.has(list[n - 1][0]): return "First learn: %s." % list[n - 1][1].to_lower()
			return "" if data.picks > 0 else "Do something new first: prove a thing, or finish a harder job."
	return "There is nothing to learn there."

func learn(id: String) -> Dictionary:
	var why := cannot(id)
	if why: return Game.no(why)
	data.picks -= 1
	data.known[id] = game.state.hours
	game.touch("research")
	game.happened.emit("learned", { item = id })
	return Game.yes()

func lock_reason(what: String) -> String:
	if data.known.has(what) or not item(what): return ""
	return "Learn “%s” in the research tree first." % item(what)[1]

class_name HackersPart extends Part
## Who tries the door. Easy to keep out, and never by luck: a line that goes through the right firewall is safe.
##   - They only come when something new goes online. Never by a clock. Whoever knows about that calls stir().
##   - The first visit of each kind does no harm. It says which cable is open and which box would stop it.
##   - Harm comes only if the line is still open, and the player could have bought that box since.
##   - One trouble at a time. They never steal, and never delete anything.
## Rule `hackers`: "off", "warn" (they only ever warn) or "on".
## happened: "hackers_warn" and "hackers_in" { attack, line, text, fix, gap, targets }, "hackers_gone" { attack }

const NAMES := { breakin = "A break-in", flood = "A flood", clever = "A clever attack" }

func order() -> int: return 30
func rules() -> Dictionary: return { hackers = "on" }

func fresh() -> Dictionary:
	return {
		known = {}, ## kinds of attack that may come at all, because the game has got that far
		warned = {}, ## attack -> the most money the player had since the warning
		borrowed = {}, ## machine -> the attack that got in: it works for somebody else
		flooded = {}, ## outside line -> true: full of rubbish
	}

func begin() -> void:
	game.faults.add("hack:borrow", func(id: String) -> void: if game.device(id): data.borrowed[id] = data.borrowed.get(id, "breakin"), func(id: String) -> void: data.borrowed.erase(id))
	game.faults.add("hack:flood", func(id: String) -> void: if game.device(id): data.flooded[id] = true, func(id: String) -> void: data.flooded.erase(id))
	var auto: AutoPart = game.part("auto")
	auto.sense("hacked", { group = "Network", text = func(_t: String, _v: float) -> String: return "somebody unwanted gets in", bad = func(_t: String, _v: float, _l: Dictionary) -> bool: return trouble() })
	auto.deed("clean", { group = "Network", text = func(_t: Variant) -> String: return "start those machines clean",
		run = func(_r: Dictionary, _l: Dictionary) -> String:
			var n: int = data.borrowed.size() + data.flooded.size()
			for id: String in data.borrowed.keys(): clean(id)
			for id: String in data.flooded.keys(): restart_line(id)
			return "threw somebody out" if n else "" })
	game.happened.connect(func(what: String, info: Dictionary) -> void: # a new line out is something new
		if what == "online" and info.first and game.network.is_line(game.device(info.device)): stir())

func loaded() -> void:
	for d: Dictionary in [data.known, data.warned, data.borrowed, data.flooded]: for k in d.keys(): if not k is String: d.erase(k)
	for k: String in data.warned.keys(): if not (data.warned[k] is float and k in NetworkPart.ATTACKS): data.warned.erase(k)
	for k: String in data.borrowed.keys(): if data.borrowed[k] not in NetworkPart.ATTACKS: data.borrowed.erase(k)
## Undo gives back cables and money, but nobody forgets a visit.
func undone(was: Dictionary) -> void:
	for k: String in was: data[k] = was[k]
	game.network._keep_faults("hack:borrow", data.borrowed.keys())
	game.network._keep_faults("hack:flood", data.flooded.keys())

func borrowed(id: String) -> bool: return data.borrowed.has(id)
func flooded(line: String) -> bool: return data.flooded.has(line)
func trouble() -> bool: return not data.borrowed.is_empty() or not data.flooded.is_empty()
## How much of its speed a machine has left for customers, 0 to 1.
func speed_left(id: String) -> float: return 0.5 if borrowed(id) else 1.0

func tick(_hours: float, _seconds: float) -> void:
	for a: String in data.warned: data.warned[a] = maxf(data.warned[a], game.money.data.cash)
	for id: String in data.borrowed.keys(): if not game.device(id): _over("hack:borrow", id)
	for id: String in data.flooded.keys(): if not game.device(id): _over("hack:flood", id)

## Something new went online: a customer, a line, a website. `kinds` are attacks that may come from now on.
## Returns "" when nobody came, or what happened: "warn" or "in".
func stir(kinds := []) -> String:
	for a: String in kinds: if a in NetworkPart.ATTACKS: data.known[a] = true
	if game.rules.hackers not in ["warn", "on"] or trouble(): return ""
	for a: String in NetworkPart.ATTACKS:
		if not data.known.has(a): continue
		for l: Dictionary in game.network.exposure(): if a in l.stops: game.part("firewall").held(a, l.line)
		for l: Dictionary in game.network.exposure():
			if a in l.stops: continue
			if not data.warned.has(a):
				if not _box(a): continue # nobody comes before the box that stops them can be bought
				data.warned[a] = game.money.data.cash
				_tell("hackers_warn", a, l, [])
				return "warn"
			if game.rules.hackers == "on" and _could_have(a):
				_attack(a, l)
				return "in"
	return ""

func _box(attack: String) -> Dictionary: ## the cheapest box that stops it, if the player may buy one
	var list := game.catalog.for_sale().filter(func(k: Dictionary) -> bool: return k.passes == "pairs" and attack in k.get("stops", []) and (k.lock == "" or game.unlocked(k.lock)))
	return list.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return b if not a or b.price < a.price else a, {})
func _could_have(attack: String) -> bool:
	if game.devices().any(func(d: Dictionary) -> bool: return game.network.is_wall(d) and attack in game.kind(d).get("stops", [])): return true
	var box := _box(attack)
	return not box.is_empty() and (not game.rules.money or data.warned[attack] >= box.price)

func _attack(attack: String, l: Dictionary) -> void:
	var targets := []
	if attack == "flood":
		targets = [l.line]
		game.faults.start("hack:flood", l.line)
	else:
		var open: Array = l.open[attack].filter(func(id: String) -> bool: return game.power.running(game.device(id)))
		targets = open.slice(0, 1 if attack == "breakin" else 3)
		for id: String in targets:
			data.borrowed[id] = attack
			game.faults.start("hack:borrow", id)
	if targets: _tell("hackers_in", attack, l, targets)

func _tell(event: String, attack: String, l: Dictionary, targets: Array) -> void:
	var gap: Dictionary = l.gap.get(attack, {})
	var text := ""
	if event == "hackers_warn": text = { breakin = "Somebody tried the door on %s. It is open.", flood = "Somebody sent a little flood of rubbish over %s, to see what happens. Nothing held it back.", clever = "Somebody hid a trick inside a normal message on %s. Nothing noticed it." }[attack] % l.name
	elif attack == "flood": text = "%s is full of rubbish. Everybody on it is slow." % l.name
	else: text = "Somebody got in over %s, and %s for them now." % [l.name, "%s works" % game.device(targets[0]).name if targets.size() == 1 else "%d machines work" % targets.size()]
	game.happened.emit(event, { attack = attack, line = l.line, text = text, fix = gap.get("fix", ""), gap = gap, targets = targets })

func _over(fault: String, id: String) -> void:
	game.faults.stop(fault, id)
	if fault == "hack:borrow": data.borrowed.erase(id)
	else: data.flooded.erase(id)
	if not trouble(): game.happened.emit("hackers_gone", { attack = "flood" if fault == "hack:flood" else "breakin" })

## "Start clean": throw them out of a machine. It is away for as long as a restart.
func clean(id: String) -> Dictionary:
	if not borrowed(id): return Game.no("Nobody else is using this machine.")
	var d := game.device(id)
	_over("hack:borrow", id)
	if game.power.running(d) and game.rules.start_seconds > 0: game.power.data.starting[id] = game.rules.start_seconds
	game.touch("power")
	return Game.yes()
## Hang up and dial again: the rubbish loses its way.
func restart_line(id: String) -> Dictionary:
	if not flooded(id): return Game.no("This line is not flooded.")
	_over("hack:flood", id)
	game.touch("network")
	return Game.yes()

## The friendly tester, for the proof "Nobody gets in". Tries every outside line, and changes nothing.
## { ok, lines: [{ line, name, ok, text, fix }] }
func test(attack := "breakin") -> Dictionary:
	var out := []
	for l: Dictionary in game.network.exposure():
		var fine: bool = attack in l.stops
		out.append({ line = l.line, name = l.name, ok = fine, text = "%s: the door is shut." % l.name if fine else "%s: I could reach %d of your machines. %s" % [l.name, l.open[attack].size(), l.gap[attack].get("text", "")], fix = "" if fine else l.gap[attack].get("fix", "") })
	return { ok = not out.is_empty() and out.all(func(x: Dictionary) -> bool: return x.ok), lines = out }

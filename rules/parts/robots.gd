class_name RobotsPart extends Part
## Robots that take over work you have done yourself. A robot does exactly what the player could do, through the same
## actions, only slower. It never does a job the player has not done by hand at least once.
##
## A patch robot runs on a rail up the back of one rack. Any part can teach robots more with job().

const PRICE := 1800

var jobs: Dictionary = {} # name -> what a robot can do, see job()

func order() -> int: return 85 # before the player's rules, which can send them

func rules() -> Dictionary:
	return {
		robot_speed = 3.0, ## rack units it drives in one second
		robot_pace = 6.0, ## seconds for one plug or part
	}

## robots: id -> { id, sort, rack, slot, left, say }. known: jobs done by hand. line: jobs waiting, oldest first.
func fresh() -> Dictionary: return { robots = {}, known = {}, line = [], done = 0 }

func begin() -> void:
	job("plug", { called = "Plug in cables", sort = "patch", learn = "connected",
		text = func(d: Dictionary) -> String: return "plug in %s" % AutoPart.low(d.name),
		steps = func(d: Dictionary) -> int: return game.gear.wants(d).size(),
		step = _plug_one, hurts = func(_d: Dictionary) -> bool: return false })
	job("unplug", { called = "Unplug a machine", sort = "patch", learn = "unplugged",
		text = func(d: Dictionary) -> String: return "unplug %s" % AutoPart.low(d.name),
		steps = func(d: Dictionary) -> int: return game.gear.cables_of(d.id).size(),
		step = func(d: Dictionary) -> Dictionary: return game.gear.unplug(game.gear.cables_of(d.id)[0].id),
		hurts = func(d: Dictionary) -> bool: return game.power.running(d) })
	game.happened.connect(_learn)
	var auto: AutoPart = game.part("auto")
	if auto: auto.deed("robot plug", { group = "Robots", all = func() -> Array: return auto.machines().map(func(d: Dictionary) -> String: return d.id), there = func(t: String) -> bool: return not game.device(t).is_empty(),
		text = func(t: Variant) -> String: return "let the robot plug in " + auto.device_name(t),
		run = func(r: Dictionary, _l: Dictionary) -> String: return "sent the robot to " + auto.device_name(r.act.t) if send("plug", r.act.t).ok else "" })

## Something a robot can do to a machine.
##   called        its name in a list
##   sort          which robot: "patch" on a rack's rail, "repair" on the floor
##   learn         the event of game.happened that says the player did this by hand
##   text(d)       the end of "The robot is going to …"
##   steps(d)      how many plugs or parts are left to do. 0 when it is finished
##   step(d) -> { ok, why }   does one of them
##   hurts(d)      would a machine that works now stop? Then the player is asked first
func job(name: String, j: Dictionary) -> void: jobs[name] = j

func _learn(what: String, _info: Dictionary) -> void:
	if game.who != "player": return
	for name: String in jobs:
		if jobs[name].learn != what or data.known.has(name): continue
		data.known[name] = true
		if data.robots: game.happened.emit("robot_learned", { job = name })

# ---------- questions ----------

func on_rack(rack: String) -> Dictionary:
	for r: Dictionary in data.robots.values(): if r.rack == rack: return r
	return {}
func knows(name: String) -> bool: return data.known.has(name)
## The job this robot has in hand, or {}.
func doing(robot: String) -> Dictionary:
	for j: Dictionary in data.line: if j.robot == robot: return j
	return {}
## Why the robot cannot do this now, in one sentence, or "".
func cannot(name: String, device: String) -> String:
	var d := game.device(device)
	if not jobs.has(name) or not d or not d.rack: return "It has to be in a rack first."
	if not knows(name): return "Do this once by hand first. The robot learns by watching you."
	if not on_rack(d.rack): return "This rack has no robot yet."
	if jobs[name].steps.call(d) == 0: return "There is nothing left to do here."
	if data.line.any(func(j: Dictionary) -> bool: return j.job == name and j.device == device): return "It is already going to do that."
	return ""
## What to offer on a machine's card: [{ job, called, why }].
func offers(device: String) -> Array:
	var d := game.device(device)
	if not d or not on_rack(d.rack): return []
	return jobs.keys().filter(func(n: String) -> bool: return jobs[n].steps.call(d) > 0).map(func(n: String) -> Dictionary: return { job = n, called = jobs[n].called, why = cannot(n, device) })
## Would sending it stop something that works? Then ask the player before send().
func hurts(name: String, device: String) -> bool: return jobs[name].hurts.call(game.device(device))

# ---------- what the player does ----------

func buy(rack: String) -> Dictionary:
	var why := game.lock_reason("robot:patch")
	if not why and not game.rack(rack): why = "That rack is gone."
	if not why and on_rack(rack): why = "This rack already has one."
	if not why: why = game.money.cannot(PRICE)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(PRICE, "Patch robot")
	var id := game.new_id("b")
	data.robots[id] = { id = id, sort = "patch", rack = rack, slot = 0.0, left = 0.0, say = "" }
	game.touch("robot")
	return Game.yes({ robot = id })

func sell(robot: String) -> Dictionary:
	if not data.robots.has(robot): return Game.no("That robot is gone.")
	game.mark()
	data.robots.erase(robot)
	data.line = data.line.filter(func(j: Dictionary) -> bool: return j.robot != robot)
	game.money.refund(PRICE / 2.0)
	game.touch("robot")
	return Game.yes()

## Put a job at the end of the line. A job that would stop a working machine needs sure = true.
func send(name: String, device: String, sure := false) -> Dictionary:
	var why := cannot(name, device)
	if why: return Game.no(why)
	if not sure and hurts(name, device): return Game.no("%s would stop. Are you sure?" % game.device(device).name).merged({ ask = true })
	var robot: String = on_rack(game.device(device).rack).id
	data.line.append({ job = name, device = device, robot = robot, sure = sure })
	game.touch("robot")
	return Game.yes()

func call_off(robot: String) -> void: ## forget what it is doing now
	data.line.erase(doing(robot))
	if data.robots.has(robot): data.robots[robot].left = 0.0; data.robots[robot].say = ""
	game.touch("robot")

# ---------- at work ----------

func tick(_hours: float, seconds: float) -> void:
	for r: Dictionary in data.robots.values():
		var j := doing(r.id)
		if j: _work(r, j, seconds)

func _work(r: Dictionary, j: Dictionary, seconds: float) -> void:
	var d := game.device(j.device)
	if not d or d.rack != r.rack or not jobs.has(j.job): return _finish(r, j, "The machine has moved, so it stopped.")
	if not ["A", "B"].any(func(s: String) -> bool: return not game.gear.strip(r.rack, s).is_empty() and _live(game.gear.strip(r.rack, s))): return _wait(r, "Waiting for power")
	var w: Dictionary = jobs[j.job]
	if w.steps.call(d) == 0: return _finish(r, j, "")
	if not j.sure and w.hurts.call(d): return _finish(r, j, "%s works now, so it did not touch it." % d.name) # that changed on the way
	var to := float(d.slot)
	if not is_equal_approx(r.slot, to):
		r.slot = move_toward(r.slot, to, game.rules.robot_speed * seconds)
		r.left = game.rules.robot_pace
		return _wait(r, "On its way to " + AutoPart.low(d.name))
	_wait(r, "Going to " + w.text.call(d) if r.left <= 0.0 else "Busy: " + w.text.call(d))
	r.left -= seconds
	if r.left > 0.0: return
	r.left = game.rules.robot_pace
	var did: Dictionary = game.act_as("robot", w.step.bind(d))
	if not did.ok: _finish(r, j, did.why)
	elif w.steps.call(game.device(j.device)) == 0: _finish(r, j, "")

func _live(strip: Dictionary) -> bool: return game.power.live("%s:%s" % [strip.id, game.kind(strip).ports[0].id])
func _wait(r: Dictionary, say: String) -> void:
	if r.say == say: return
	r.say = say
	game.touch("robot")
func _finish(r: Dictionary, j: Dictionary, trouble: String) -> void:
	data.line.erase(j)
	r.left = 0.0
	r.say = trouble
	if not trouble: data.done += 1
	game.touch("robot")
	game.happened.emit("robot_stuck" if trouble else "robot_done", { robot = r.id, job = j.job, device = j.device, why = trouble })

func _plug_one(d: Dictionary) -> Dictionary:
	var why := "Every port it could use is taken."
	for ref: String in game.gear.wants(d):
		var to := game.gear.best_port(ref)
		if not to: continue
		var did := game.gear.connect_ports(ref, to)
		if did.ok: return did
		why = did.why
	return Game.no(why)

# ---------- undo and saves ----------

func undone(was: Dictionary) -> void: # what a robot learned and did stays
	data.known = was.known
	data.done = was.done
	data.line = was.line.filter(func(j: Dictionary) -> bool: return data.robots.has(j.robot))
	for id: String in data.robots: if was.robots.has(id): data.robots[id] = was.robots[id]

func loaded() -> void:
	for id in data.robots.keys():
		if not id is String or not data.robots[id] is Dictionary: data.robots.erase(id); continue
		var r := Game.fill(data.robots[id], { id = id, sort = "patch", rack = "", slot = 0.0, left = 0.0, say = "" })
		r.id = id
		r.slot = clampf(r.slot, 0.0, 60.0) if is_finite(r.slot) else 0.0
		r.left = clampf(r.left, 0.0, 600.0) if is_finite(r.left) else 0.0
		data.robots[id] = r
		if not game.rack(r.rack): data.robots.erase(id)
	for n in data.known.keys(): if not jobs.has(n): data.known.erase(n)
	data.line = data.line.filter(func(j: Variant) -> bool: return j is Dictionary and j.get("job") is String and jobs.has(j.job) and j.get("device") is String and j.get("robot") is String and data.robots.has(j.robot) and j.get("sure") is bool)

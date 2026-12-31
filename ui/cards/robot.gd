extends CardPart
## Robots: buying them on a rack's card, sending them from a machine's card, and a card of their own to make them yours.
## It also draws them on their rails.
const RAIL := -52.0 ## mm, between the left strip and the rails
var robots: RobotsPart:
	get: return game.part("robots")
var _at: Dictionary = {} # robot -> where it is drawn, a little behind the rules so it glides

func order() -> int: return 40
func title(id: String) -> String: return robots.called(robots.robot(id)) if robots.robot(id) else ""
func _init() -> void:
	App.stage.views.rack.add_layer(_draw, 3, true)
	App.stage.views.rack.more.append({ pick = _pick, place = _place, bring = _bring })
	App.game.happened.connect(_tell)

func _tell(what: String, info: Dictionary) -> void:
	if what == "robot_learned": App.say("Your robot saw how you did that. It can now do this itself: %s." % robots.jobs[info.job].called.to_lower())
	if what == "robot_stuck": App.say("Robot: " + info.why, "Show it", App.show_thing.bind(info.device))

func fill(into: VBoxContainer, id: String) -> void:
	if game.rack(id): _of_rack(into, id)
	elif robots.robot(id): _of_robot(into, robots.robot(id))
	elif game.device(id): _of_machine(into, id)

func _of_rack(into: VBoxContainer, id: String) -> void:
	for sort: String in RobotsPart.SORTS:
		var kind: Dictionary = RobotsPart.SORTS[sort]
		var r := robots.on_rack(id, sort)
		if r: into.add_child(Kit.pick("%s: %s" % [robots.called(r), "busy" if robots.doing(r.id) else "resting"], App.show_thing.bind(r.id)))
		elif game.unlocked("robot:" + sort): into.add_child(Kit.button("Add a %s%s" % [kind.name.to_lower(), " for " + MoneyPart.euro(kind.price) if game.rules.money else ""], func() -> void:
			var did := robots.buy(id, sort)
			if App.did(did, kind.about + ". It learns a job when you do it once by hand."): App.show_thing(did.robot)))

func _of_robot(into: VBoxContainer, r: Dictionary) -> void:
	if r.say: into.add_child(Kit.words(r.say + ("" if r.say.ends_with(".") else "."), false))
	var mine := robots.jobs.keys().filter(func(n: String) -> bool: return robots.jobs[n].sort == r.sort)
	var known := mine.filter(robots.knows).map(func(n: String) -> String: return robots.jobs[n].called.to_lower())
	into.add_child(Kit.words("It can %s. Pick a machine to send it there, or make a rule for it." % AutoPart.listed(known) if known else "It knows nothing yet. Do a job once by hand, and it learns by watching: %s." % AutoPart.listed(mine.map(func(n: String) -> String: return robots.jobs[n].called.to_lower()))))
	if robots.doing(r.id): into.add_child(Kit.button("Call it off", robots.call_off.bind(r.id)))
	into.add_child(Kit.field(r.name, "Give it a name", func(t: String) -> void: robots.dress(r.id, { name = t })))
	into.add_child(_part("Colour", Swatches.pick(r.paint, func(c: String) -> void: robots.dress(r.id, { paint = c }))))
	into.add_child(_part("Eyes", Kit.choice([["round", "Round"], ["sleepy", "Sleepy"], ["happy", "Happy"], ["visor", "Visor"]], r.eyes, func(v: String) -> void: robots.dress(r.id, { eyes = v }))))
	into.add_child(_part("On its head", Kit.choice([["none", "Nothing"], ["antenna", "Antenna"], ["propeller", "Propeller"], ["bow", "Bow"]], r.top, func(v: String) -> void: robots.dress(r.id, { top = v }))))
	into.add_child(Kit.button("Sell the robot" if game.rules.money else "Take the robot away", func() -> void: App.select(""); App.did(robots.sell(r.id))))
func _part(name: String, c: Control) -> VBoxContainer: return Kit.column([Kit.label(name, 15, 600, true), c], 6)

func _of_machine(into: VBoxContainer, id: String) -> void:
	var offers := robots.offers(id)
	var can := offers.filter(func(o: Dictionary) -> bool: return not o.why)
	for o: Dictionary in can:
		into.add_child(Kit.button("Robot: " + o.called.to_lower(), func() -> void:
			var did := robots.send(o.job, id)
			if did.ok: App.go("rack", { rack = game.device(id).rack, face = RobotsPart.SORTS[robots.jobs[o.job].sort].face })
			elif did.get("ask"): App.say(did.why, "Do it", func() -> void: App.did(robots.send(o.job, id, true)))
			else: App.did(did), "Tint"))
	if offers and not can: into.add_child(Kit.words("Robot: " + offers[0].why))

# ---------- on the rail ----------

func _here() -> Dictionary: ## the robot on the side that is in view
	var view: RackView = App.stage.views.rack
	return robots.on_rack(view.rack_id, "patch" if view.seen == "rear" else "repair")
func _y(r: Dictionary) -> float: return r.slot * Catalog.U + Catalog.U / 2
func _pick(p: Vector2) -> String:
	var r := _here()
	return r.id if r and _box(r).has_point(p) else ""
func _box(r: Dictionary) -> Rect2: return Rect2(RAIL - 19, _y(r) - 23, 38, 46)
func _place(id: String) -> Rect2:
	var r := robots.robot(id)
	return _box(r).grow(4) if r and r.rack == App.stage.views.rack.rack_id else Rect2()
func _bring(id: String) -> bool:
	var r := robots.robot(id)
	if not r: return false
	App.stage.views.rack.enter({ rack = r.rack, face = RobotsPart.SORTS[r.sort].face })
	return true

func _draw(p: Pen) -> void:
	var view: RackView = App.stage.views.rack
	var r := _here()
	if not r: return
	RobotArt.rail(p, RAIL, view.height())
	var to := _y(r)
	var y := lerpf(_at.get(r.id, to), to, 0.25)
	_at[r.id] = y
	var busy := robots.doing(r.id)
	var pace: float = game.rules.robot_pace
	var working: bool = busy and r.left > 0 and absf(y - to) < 2 and r.left < pace
	var reach := 0.5 - 0.5 * cos((pace - r.left) / pace * TAU) if working else 0.0
	if reach > 0:
		var hand := Vector2(RAIL + 34 + reach * 176, y - 1)
		if r.sort == "repair" and r.left < pace * 0.55 + 1 and r.left > 1: RobotArt.disk(p, hand + Vector2(16, 0))
		RobotArt.arm(p, Vector2(RAIL + 12, y), hand, 4.5 if fmod(r.left, 1.2) < 0.5 else 7.5, r.paint)
	RobotArt.body(p, Vector2(RAIL, y), r, "work" if working else "busy" if busy else "rest", 1.0 if reach > 0 else 0.0, Time.get_ticks_msec() * 0.001)
	if App.selected == r.id: p.outline(_box(r).grow(3), Look.c.accent, 3 * p.px, 14)

extends CardPart
## The patch robot: buying it on a rack's card, and sending it from a machine's card. It also draws it on its rail.
const RAIL := -52.0 ## mm, between the left strip and the rails
var robots: RobotsPart:
	get: return game.part("robots")
var _at: Dictionary = {} # robot -> where it is drawn, a little behind the rules so it glides

func order() -> int: return 40
func _init() -> void:
	App.stage.views.rack.add_layer(_draw, 3, true)
	App.game.happened.connect(_tell)

func _tell(what: String, info: Dictionary) -> void:
	if what == "robot_learned": App.say("Your robot saw how you did that. It can now do this itself: %s." % robots.jobs[info.job].called.to_lower())
	if what == "robot_stuck": App.say("Robot: " + info.why, "Show it", App.show_thing.bind(info.device))

func fill(into: VBoxContainer, id: String) -> void:
	if game.rack(id): _of_rack(into, id)
	elif game.device(id): _of_machine(into, id)

func _of_rack(into: VBoxContainer, id: String) -> void:
	var r := robots.on_rack(id)
	if not r:
		if game.unlocked("robot:patch"): into.add_child(Kit.button("Add a patch robot%s" % (" for " + MoneyPart.euro(RobotsPart.PRICE) if game.rules.money else ""), func() -> void:
			if App.did(robots.buy(id), "It learns a job when you do it once by hand."): App.go("rack", { rack = id, face = "rear" })))
		return
	into.add_child(Kit.fact("Patch robot", "Busy" if robots.doing(r.id) else "Resting"))
	if r.say: into.add_child(Kit.words(r.say + ("" if r.say.ends_with(".") else "."), false))
	var known := robots.jobs.keys().filter(robots.knows).map(func(n: String) -> String: return robots.jobs[n].called.to_lower())
	into.add_child(Kit.words("It can %s. Pick a machine to send it there." % AutoPart.listed(known) if known else "It knows nothing yet. Do a job once by hand, and it learns by watching."))
	var acts := []
	if robots.doing(r.id): acts.append(Kit.button("Call it off", robots.call_off.bind(r.id)))
	acts.append(Kit.button("Sell the robot" if game.rules.money else "Take the robot away", func() -> void: App.did(robots.sell(r.id))))
	into.add_child(Kit.flow(acts))

func _of_machine(into: VBoxContainer, id: String) -> void:
	var offers := robots.offers(id)
	var can := offers.filter(func(o: Dictionary) -> bool: return not o.why)
	for o: Dictionary in can:
		into.add_child(Kit.button("Robot: " + o.called.to_lower(), func() -> void:
			var did := robots.send(o.job, id)
			if did.ok: App.go("rack", { rack = game.device(id).rack, face = "rear" })
			elif did.get("ask"): App.say(did.why, "Do it", func() -> void: App.did(robots.send(o.job, id, true)))
			else: App.did(did), "Tint"))
	if offers and not can: into.add_child(Kit.words("Robot: " + offers[0].why))

func _draw(p: Pen) -> void:
	var view: RackView = App.stage.views.rack
	var r := robots.on_rack(view.rack_id)
	if not r or view.face != "rear": return
	p.rect(&"steel", Rect2(RAIL - 5, -8, 10, view.height() + 16), Look.shade(Look.c.metal, -0.35), 3, 0.7)
	p.rect(&"hole", Rect2(RAIL - 1.5, -4, 3, view.height() + 8), Look.c.hole, 1.5)
	for end: float in [-3.0, view.height() + 1]: p.rect(&"steel", Rect2(RAIL - 9, end - 4, 18, 9), Look.c.dark_face, 3, 0.8)
	var to: float = r.slot * Catalog.U + Catalog.U / 2
	var y := lerpf(_at.get(r.id, to), to, 0.25)
	_at[r.id] = y
	var busy := robots.doing(r.id)
	var working: bool = busy and r.left > 0 and absf(y - to) < 2 and r.left < game.rules.robot_pace
	var reach := 0.0
	if working: reach = 0.5 - 0.5 * cos((game.rules.robot_pace - r.left) / game.rules.robot_pace * TAU)
	if reach > 0: # the arm: shoulder, elbow, wrist and two soft fingers, over to the plugs
		var from := Vector2(RAIL + 12, y)
		var hand := Vector2(RAIL + 34 + reach * 176, y - 1)
		var bend := sqrt(maxf(0.0, 112.0 * 112.0 - pow((hand.x - from.x) / 2, 2))) * 0.55
		var elbow := Vector2((from.x + hand.x) / 2, y - bend)
		for part: Array in [[from, elbow, 13.0], [elbow, hand, 10.0]]:
			p.path(PackedVector2Array([part[0] + Vector2(0, 5), part[1] + Vector2(0, 5)]), Color(Look.c.shadow, 0.28), part[2] + 2)
			p.path(PackedVector2Array([part[0], part[1]]), Look.shade(Look.c.face, -0.32), part[2] + 1.6)
			p.path(PackedVector2Array([part[0], part[1]]), Look.c.face, part[2])
			p.path(PackedVector2Array([part[0] + Vector2(0, -part[2] * 0.24), part[1] + Vector2(0, -part[2] * 0.24)]), Color(1, 1, 1, 0.4), part[2] * 0.18)
		var grip := 4.5 if fmod(r.left, 1.2) < 0.5 else 7.5
		for side: float in [-1.0, 1.0]:
			var finger := PackedVector2Array([hand, hand + Vector2(7, side * (grip + 2.5)), hand + Vector2(18, side * grip)])
			p.path(finger, Look.c.dark_face, 4.6)
			p.circle(finger[2], 2.9, Look.c.accent)
		for joint: Vector2 in [elbow, hand]:
			p.circle(joint, 8.2, Look.c.dark_face)
			p.circle(joint, 4.6, Look.c.metal)
			p.circle(joint, 1.6, Look.c.dark_face)
	p.rect(&"enamel", Rect2(RAIL - 17, y - 21, 34, 42), Look.c.face, 9, 1.2, 7)
	p.rect(&"glass", Rect2(RAIL - 11, y - 14, 22, 13), Look.c.deep, 5)
	var eye := Vector2(2.5 if reach > 0 else 0.0, 0)
	for x: float in [-4.5, 4.5]: p.circle(Vector2(RAIL + x, y - 7.5) + eye, 2.1, Look.c.live if busy else Look.c.soft)
	p.lamp(Vector2(RAIL, y + 9), 2.6, Look.c.live if working else Look.c.warn if busy else Look.c.off)

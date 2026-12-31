class_name RobotArt
## A robot on its rail: a soft square head with a screen for a face, and an arm with an elbow. All in mm.

static func rail(p: Pen, x: float, high: float) -> void:
	p.rect(&"steel", Rect2(x - 5, -8, 10, high + 16), Look.shade(Look.c.metal, -0.35), 3, 0.7)
	p.rect(&"hole", Rect2(x - 1.5, -4, 3, high + 8), Look.c.hole, 1.5)
	for end: float in [-3.0, high + 1]: p.rect(&"steel", Rect2(x - 9, end - 4, 18, 9), Look.c.dark_face, 3, 0.8)

## r: the robot. reach: 0 to 1. mood: "rest", "busy" or "work". t: seconds, for what moves by itself.
static func body(p: Pen, at: Vector2, r: Dictionary, mood: String, look_to: float, t: float) -> void:
	var skin := Color(r.paint) if r.get("paint") else Look.c.face as Color
	_top(p, at + Vector2(0, -21), r.get("top", "none"), mood, t)
	p.rect(&"enamel", Rect2(at - Vector2(17, 21), Vector2(34, 42)), skin, 11, 1.2, 7)
	p.rect(&"glass", Rect2(at + Vector2(-13, -16), Vector2(26, 17)), Look.c.deep, 6.5)
	var on: Color = Look.c.live if mood != "rest" else Look.shade(Look.c.live, -0.35)
	var blink := fmod(t + at.x, 4.2) < 0.13
	var mid := at + Vector2(look_to * 2.5, -7.5)
	match r.get("eyes", "round"):
		"visor":
			var sweep := sin(t * 2.4) * 5.5 if mood != "rest" else 0.0
			p.rect(&"glass", Rect2(mid - Vector2(9.5, 1.7), Vector2(19, 3.4)), Color(on, 0.28), 1.7)
			p.rect(&"glass", Rect2(mid + Vector2(sweep - 3.5, -1.7), Vector2(7, 3.4)), on, 1.7)
		"happy": for x: float in [-5.0, 5.0]: p.to.draw_arc(mid + Vector2(x, 1.6), 2.9, PI * 1.08, PI * 1.92, 14, on, 1.5, true)
		"sleepy":
			for x: float in [-5.0, 5.0]:
				if mood == "rest" or blink: p.to.draw_arc(mid + Vector2(x, -0.8), 2.6, PI * 0.1, PI * 0.9, 14, on, 1.3, true)
				else:
					p.circle(mid + Vector2(x, 0.4), 2.3, on)
					p.rect(&"glass", Rect2(mid + Vector2(x - 3, -3.4), Vector2(6, 3)), Look.c.deep)
		_:
			for x: float in [-5.0, 5.0]:
				if blink: p.path(PackedVector2Array([mid + Vector2(x - 2.2, 0), mid + Vector2(x + 2.2, 0)]), on, 1.3)
				else:
					p.circle(mid + Vector2(x, 0), 2.6, on)
					p.circle(mid + Vector2(x + 0.8, -0.9), 0.8, Color(1, 1, 1, 0.75))
	p.lamp(at + Vector2(0, 11), 2.6, Look.c.live if mood == "work" else Look.c.warn if mood == "busy" else Look.c.off)

static func _top(p: Pen, at: Vector2, top: String, mood: String, t: float) -> void:
	match top:
		"antenna":
			var lean := sin(t * 3.0) * (1.6 if mood != "rest" else 0.5)
			p.path(PackedVector2Array([at + Vector2(0, 2), at + Vector2(lean * 0.4, -6), at + Vector2(lean, -12)]), Look.c.metal, 1.5)
			p.lamp(at + Vector2(lean, -13), 2.5, Look.c.accent, 0.7 if mood != "rest" else 0.0)
		"propeller":
			p.rect(&"steel", Rect2(at + Vector2(-1.2, -7), Vector2(2.4, 9)), Look.c.metal, 1)
			var wide := 12.0 if mood == "rest" else 12.0 * absf(cos(t * 17.0)) + 1.5
			for side: float in [-1.0, 1.0]:
				var blade := PackedVector2Array()
				for i in 17: var a := i / 16.0 * TAU; blade.append(at + Vector2(side * wide * (0.5 + 0.5 * cos(a)), -7.5 + 1.9 * sin(a)))
				p.shape(blade, Look.c.accent)
			p.circle(at + Vector2(0, -7.5), 1.9, Look.c.warn)
		"bow":
			for side: float in [-1.0, 1.0]:
				var loop := PackedVector2Array()
				for i in 25:
					var a := i / 24.0 * PI
					loop.append(at + Vector2(side * 10.5 * sin(a), -2.4 + cos(a) * 4.8 * sin(a) * 1.3))
				p.shape(loop, Look.c.accent)
				p.path(PackedVector2Array([at + Vector2(side * 2, -2.4), at + Vector2(side * 6.5, -2.6)]), Look.shade(Look.c.accent, -0.3), 0.7)
			p.circle(at + Vector2(0, -2.4), 2.5, Look.shade(Look.c.accent, -0.18))

## Shoulder, elbow, wrist and two soft fingers. bend: how far the elbow stands up.
static func arm(p: Pen, from: Vector2, hand: Vector2, grip: float, paint := "") -> void:
	var skin := Color(paint) if paint else Look.c.face as Color
	var bend := sqrt(maxf(0.0, 112.0 * 112.0 - pow((hand.x - from.x) / 2, 2))) * 0.55
	var elbow := Vector2((from.x + hand.x) / 2, from.y - bend)
	for part: Array in [[from, elbow, 13.0], [elbow, hand, 10.0]]:
		p.path(PackedVector2Array([part[0] + Vector2(0, 5), part[1] + Vector2(0, 5)]), Color(Look.c.shadow, 0.28), part[2] + 2)
		p.path(PackedVector2Array([part[0], part[1]]), Look.shade(skin, -0.32), part[2] + 1.6)
		p.path(PackedVector2Array([part[0], part[1]]), skin, part[2])
		p.path(PackedVector2Array([part[0] + Vector2(0, -part[2] * 0.24), part[1] + Vector2(0, -part[2] * 0.24)]), Color(1, 1, 1, 0.4), part[2] * 0.18)
	for side: float in [-1.0, 1.0]:
		var finger := PackedVector2Array([hand, hand + Vector2(7, side * (grip + 2.5)), hand + Vector2(18, side * grip)])
		p.path(finger, Look.c.dark_face, 4.6)
		p.circle(finger[2], 2.9, Look.c.accent)
	for joint: Vector2 in [elbow, hand]:
		p.circle(joint, 8.2, Look.c.dark_face)
		p.circle(joint, 4.6, Look.c.metal)
		p.circle(joint, 1.6, Look.c.dark_face)

## A disk in its tray, held at its right edge.
static func disk(p: Pen, at: Vector2) -> void:
	p.rect(&"steel", Rect2(at + Vector2(-4, -11), Vector2(44, 22)), Look.c.metal, 3, 0.9, 5)
	p.rect(&"enamel", Rect2(at + Vector2(1, -7), Vector2(26, 14)), Look.c.face, 2)
	p.lamp(at + Vector2(34, 0), 1.8, Look.c.live)

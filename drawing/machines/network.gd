extends MachineArt
## Switches, firewalls and other network gear: a dark face. A switch has one light in front for every port at the back.
## A firewall is a wall: everything has to pass through it.

## Where the light for network port i sits in front: pairs above each other, in groups of eight.
static func eye(i: int, n: int) -> Vector2:
	var step := minf(19, 318.0 / maxi(1, ceili(n / 2.0)))
	return Vector2(124 + (i >> 1) * step + (i >> 3) * step * 0.35, 17.2 + (i % 2) * 10)
static func net_ports(k: Dictionary) -> Array: return k.ports.filter(func(q: Dictionary) -> bool: return not q.type in ["c13", "c14"])

func front(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	var h: float = k.u * U
	plate(p, h, face_of(d, Look.c.dark_face))
	button(p, Vector2(W - 8, h / 2), face_of(d, Look.c.dark_face))
	if k.passes == "pairs":
		for r in int((h - 14) / 10): for i in 16:
			var x := maxf(112, 112 + i * 22.0 - (11 if r % 2 else 0))
			var end := minf(112 + i * 22.0 - (11 if r % 2 else 0) + 20, 450)
			if end - x > 3: p.rect(&"plastic", Rect2(x, 8 + r * 10, end - x, 7.8), Look.shade(Look.c.bay, 0.1 + 0.05 * ((i * 5 + r * 3) % 3)), 1.4)
		return
	p.rect(&"plastic", Rect2(108, 8, 344, h - 16), Look.c.bay, 3, -0.6)
	var n := net_ports(k).size()
	if p.px < 2: for i in n: p.circle(eye(i, n), 1.7, Look.c.off)

func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	plate(p, k.u * U, face_of(d, Look.c.dark_face))
	var end := bays(p, d, k).reduce(func(x: float, r: Rect2) -> float: return maxf(x, r.end.x), 90.0) as float
	if end < 430: p.vents(Rect2(end + 8, 11, 456 - end, k.u * U - 22))
	ports(p, k)

func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, face: String, t: float) -> void:
	var state := g.power.condition(d)
	var main: Color = light_of(d) if state in ["running", "starting"] else Look.c.warn if state in ["dark", "broken"] else Look.c.off
	var level := 0.5 + 0.5 * sin(t * 6) if state == "starting" else 1.0
	if face == "front":
		p.lamp(Vector2(W - 8, k.u * U / 2), 2.3, main, level)
		if k.passes != "pairs":
			var all := net_ports(k)
			for i in all.size():
				var up := link(g, d, k, all[i])
				if up: p.lamp(eye(i, all.size()), 1.7, light_of(d) if up == "up" else Look.c.warn, beat(i + 3, t, 0.4 + g.power.busy(d) * 0.6) if up == "up" else 1.0)
		tape(p, d, Rect2(22, k.u * U / 2 - 7, 78, 14))
	else:
		p.lamp(Vector2(98, 22), 1.6, main, level)
		link_lights(p, g, d, k, t)

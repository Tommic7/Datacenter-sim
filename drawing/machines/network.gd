extends MachineArt
## Switches, firewalls and other network gear: a dark face.

func front(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	plate(p, k.u * U, face_of(d, Look.c.dark_face))
	p.vents(Rect2(118, 12, 330, k.u * U - 24), 8)
	button(p, Vector2(W - 8, k.u * U / 2), face_of(d, Look.c.dark_face))

func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	plate(p, k.u * U, face_of(d, Look.c.dark_face))
	var end := 80.0
	for type: String in ["rj45", "sfp", "lc"]: # a dark inset around each block of ports
		var all := Rect2()
		for q: Dictionary in k.ports: if q.type == type:
			var r := Rect2(Vector2(q.x, q.y), Catalog.PORT[type].size)
			all = r if all.size == Vector2.ZERO else all.merge(r)
		if all.size != Vector2.ZERO:
			inset(p, all.grow_individual(5, 3.5, 5, 3.5), Color("#353b46"))
			end = maxf(end, all.end.x)
	if end < 430: p.vents(Rect2(end + 16, 11, 452 - end, k.u * U - 22))
	ports(p, k)

func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, face: String, t: float) -> void:
	var state := g.power.condition(d)
	var main: Color = light_of(d) if state in ["running", "starting"] else Look.c.warn if state in ["dark", "broken"] else Look.c.off
	var level := 0.5 + 0.5 * sin(t * 6) if state == "starting" else 1.0
	if face == "front":
		p.lamp(Vector2(W - 8, k.u * U / 2), 2.1, main, level)
		tape(p, d, Rect2(26, 17, 78, 10))
	else:
		p.lamp(Vector2(72, 22), 1.6, main, level)
		link_lights(p, g, d, k, t)

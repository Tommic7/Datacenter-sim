extends MachineArt

func front(p: Pen, _g: Game, d: Dictionary, _k: Dictionary) -> void:
	plate(p, U, face_of(d))
	p.rect(&"plastic", Rect2(60, 14, 4, 16), Look.c.carrier, 2)
	p.text("Carrier fibre", Vector2(72, 22), 13, Look.ink_on(face_of(d)), -1, 600)
func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	plate(p, U, face_of(d))
	p.text("Carrier fibre, lines 1 to 4", Vector2(214, 22), 13, Look.ink_on(face_of(d)), -1, 600)
	ports(p, k)
func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, face: String, t: float) -> void: if face == "rear": link_lights(p, g, d, k, t)

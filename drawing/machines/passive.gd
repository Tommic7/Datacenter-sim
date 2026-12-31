extends MachineArt
## Anything without power: a plain plate with whatever ports it has.

func front(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void: plate(p, k.u * U, face_of(d))
func rear(p: Pen, _g: Game, d: Dictionary, k: Dictionary) -> void:
	p.rect(&"steel", Rect2(0, 0.6, W, k.u * U - 1.2), Look.shade(face_of(d), -0.35), 2)
	ports(p, k)
func lights(p: Pen, g: Game, d: Dictionary, k: Dictionary, face: String, t: float) -> void: if face == "rear": link_lights(p, g, d, k, t)

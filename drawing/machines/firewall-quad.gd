extends FirewallArt
## Holdfast: a steel shutter that is rolled down, with a handle.

func _shield(p: Pen, r: Rect2, _colour: Color) -> void:
	var steel: Color = Look.c.metal
	inset(p, r, Look.shade(steel, -0.55))
	var n := 5
	var high := (r.size.y - 3) / n
	for i in n: p.rect(&"metal", Rect2(r.position.x + 2, r.position.y + 1.5 + i * high, r.size.x - 4, high - 0.7), Look.shade(steel, -0.06 * (i % 2)), 1.6, 0.7)
	p.rect(&"plastic", Rect2(r.get_center().x - 16, r.end.y - high - 1.2, 32, 4.4), Look.c.dark_face, 2.2, 0.6)

extends FirewallArt
## Nightwatch: a row of narrow gate bars behind a dark window, with a crescent.

func _shield(p: Pen, r: Rect2, _colour: Color) -> void:
	inset(p, r, Color("#1d2740"))
	var x := r.position.x + 36
	while x < r.end.x - 5:
		p.rect(&"metal", Rect2(x, r.position.y + 2, 2.6, r.size.y - 4), Color("#7f8fb5"), 1.3, 0.6)
		x += 8.5
	for y: float in [0.28, 0.72]: p.rect(&"metal", Rect2(r.position.x + 32, r.position.y + r.size.y * y - 1, r.size.x - 36, 2), Color("#93a2c4"), 1, 0.5)
	var c := Vector2(r.position.x + 17, r.get_center().y)
	var rad := minf(r.size.y * 0.36, 9)
	var moon := PackedVector2Array() # the outer edge there, the inner edge back
	for i in 25: moon.append(c + Vector2.from_angle(lerpf(-2.2, 2.2, i / 24.0) + PI) * rad)
	var tip := moon[0]
	var end := moon[24]
	var mid := (tip + end) / 2
	for i in range(1, 24): moon.append(end.lerp(tip, i / 24.0) + (c + Vector2(-rad * 0.35, 0) - mid) * sin(PI * i / 24.0))
	p.to.draw_colored_polygon(moon, Color("#e8ddb0"))

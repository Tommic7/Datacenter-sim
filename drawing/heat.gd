class_name HeatLayer
## The heat view: air you can see, over the racks and over the room. One switch for both.

static var on := false

static func tool() -> Dictionary:
	return { id = "heat", label = "Hide heat" if on else "Show heat", icon = "heat", run = func() -> void:
		on = not on
		App.stage.now.redraw()
		App.view_changed.emit() }

static func tag(p: Pen, at: Vector2, degrees: float, size: float) -> void: ## a small label with a temperature
	var text := "%d°" % roundi(degrees)
	var w := Pen.width(text, size, 650) + size
	p.rect(&"plastic", Rect2(at - Vector2(w / 2, size * 0.8), Vector2(w, size * 1.6)), Look.heat(degrees), size * 0.6)
	p.text(text, at, size, Look.ink_on(Look.heat(degrees)), 0, 650)

## Soft strokes that move along a line, like smoke in a wind tunnel. `seed` keeps lines from marching in step.
static func stream(p: Pen, pts: PackedVector2Array, from: Color, to: Color, width: float, t: float, seed: float, strength := 0.85, trail := 0.24) -> void:
	var length := 0.0
	for i in range(1, pts.size()): length += pts[i].distance_to(pts[i - 1])
	var n := maxi(1, int(length / (width * 26)))
	for k in n:
		var u := fposmod(t + (k + MachineArt.dice(seed)) / n, 1.0)
		var line := PackedVector2Array()
		var colours := PackedColorArray()
		for s in 12:
			var w := u - trail * (1 - s / 11.0)
			if w < 0 or w > 1: continue
			line.append(along(pts, w))
			colours.append(Color(from.lerp(to, w), strength * (s / 11.0) * sin(PI * w)))
		if line.size() > 1: p.to.draw_polyline_colors(line, colours, width, true)

static func along(pts: PackedVector2Array, t: float) -> Vector2:
	var f := t * (pts.size() - 1)
	var i := mini(int(f), pts.size() - 2)
	return pts[i].lerp(pts[i + 1], f - i)
static func curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 15: out.append(a.bezier_interpolate(b, c, d, i / 14.0))
	return out

# ---------- a rack up close ----------

static func over_rack(p: Pen, v: RackView) -> void:
	if not on or not v.rack(): return
	var g := v.game
	var wet := g.water.is_bath(v.rack_id)
	var air := g.air.rack(v.rack_id) if not wet else { bottom = g.water.fluid(v.rack_id), top = g.water.fluid(v.rack_id) }
	var rear := v.face == "rear"
	var U := Catalog.U
	var W := Catalog.W
	var n := v.units()
	var taken := {}
	for d: Dictionary in v.here():
		var working := g.power.watts(d) > 0.0
		var t := g.air.temp(d) + (AirPart.RISE if rear and working and not wet else 0.0)
		var box := v.box_of(d)
		for u: int in g.kind(d).u: taken[d.slot + u] = true
		p.rect(&"glass", box, Color(Look.heat(t), 0.62 if working else 0.3), 2)
		if working: tag(p, Vector2(W / 2, box.get_center().y), t, clampf(13 * p.px, 13, 24))
	for u in n: # the air in the open spaces
		if taken.has(u): continue
		var t: float = lerpf(air.bottom, air.top, 1.0 - float(u) / n)
		p.rect(&"glass", Rect2(0, u * U, W, U), Color(Look.heat(t), 0.34))
	if rear or wet: return
	for d: Dictionary in v.here(): # warm air that comes back to the front through the nearest gap
		if g.power.watts(d) <= 0.0: continue
		for side: int in [-1, 1]:
			var gap: int = d.slot - 1 if side < 0 else d.slot + int(g.kind(d).u)
			if gap < 0 or gap >= n or taken.has(gap): continue
			for i in 2:
				var x := W * (0.2 + i * 0.52)
				var y := (gap + 0.5) * U
				var to := v.box_of(d).get_center().y
				stream(p, curve(Vector2(x, y + side * U * 0.4), Vector2(x + 46, y + side * U), Vector2(x + 60, to), Vector2(x + 14, to)), Look.shade(Look.heat(g.air.temp(d) + AirPart.RISE), 0.3), Look.shade(Look.heat(g.air.temp(d)), 0.4), 6, v.time * 0.35, d.slot * 7 + i, 0.95, 0.5)

# ---------- a room from above ----------

static var _picture: ImageTexture
static var _made := -1.0

static func over_room(p: Pen, v: RoomView, time: float) -> void:
	if not on or not v.room(): return
	var r := v.room()
	var g := v.game
	var M := RoomView.M
	if _picture == null or absf(time - _made) > 0.7: _picture = _paint(g, r); _made = time
	p.to.draw_texture_rect(_picture, Rect2(0, 0, r.w * M, r.h * M), false)
	for k: Dictionary in g.room.racks_in(r.id):
		if g.power.rack_watts(k.id) <= 0.0 or g.water.is_bath(k.id): continue
		var rise := AirPart.RISE * (1.0 - g.water.door(k.id))
		var box := g.room.box(k)
		var up: bool = k.facing == "up"
		var way := -1.0 if up else 1.0
		var air := g.air.rack(k.id)
		var t: float = (air.bottom + air.top) / 2
		var front := Vector2(box.get_center().x, box.position.y if up else box.end.y) * M
		var back := Vector2(front.x, (box.end.y if up else box.position.y) * M)
		var cold := Look.shade(Look.heat(g.air.room(r.id)), -0.15)
		var warm := Look.shade(Look.heat(t + rise), -0.1)
		var fed := false
		for vent: String in r.vents: # from every outlet in front of it
			var at := Vector2(vent.get_slice(",", 0).to_float() + 0.5, vent.get_slice(",", 1).to_float() + 0.5) * RoomPart.TILE * M
			if not AirPart.front(k).grow(0.1).has_point(at / M): continue
			fed = true
			for i in 4:
				var a := at + Vector2(-180 + i * 120, way * 60)
				var b := front + Vector2(-210 + i * 140, 0)
				stream(p, curve(a, a + Vector2(0, -way * 120), b + Vector2(0, way * 160), b), cold, Look.shade(Look.heat(t), -0.15), 20, time * 0.55, i * 3.1 + at.x)
		if not fed: # it has to draw from the room
			for i in 4:
				var b := front + Vector2(-210 + i * 140, 0)
				stream(p, curve(b + Vector2((i - 1.5) * 260, way * 700), b + Vector2((i - 1.5) * 160, way * 400), b + Vector2(0, way * 200), b), cold, Look.shade(Look.heat(t), -0.15), 20, time * 0.45, i * 3.1)
		var home := back + Vector2(0, -way * 900) # and out at the back, to the nearest air handler
		var near := INF
		for c: Dictionary in r.coolers.values():
			var cb := g.room.cooler_box(c)
			var q := Vector2(cb.get_center().x, cb.end.y) * M
			if g.air.cooler_flow(c.id) > 0.0 and q.distance_to(back) < near: near = q.distance_to(back); home = q
		for i in 4:
			var a := back + Vector2(-210 + i * 140, 0)
			stream(p, curve(a, a + Vector2(0, -way * 420), home + Vector2(-300 + i * 200, 420), home + Vector2(-300 + i * 200, 40)), warm, warm, 20, time * 0.4, i * 5.3 + back.x)
		var leak := g.air.leak(k)
		if leak > 0.05: # what comes round the side again
			for side: float in [-1.0, 1.0]:
				var a := back + Vector2(side * 200, -way * 40)
				var b := front + Vector2(side * 200, way * 40)
				stream(p, curve(a, a + Vector2(side * 420, -way * 260), b + Vector2(side * 420, way * 260), b), warm, Look.shade(Look.heat(t), -0.1), 20, time * 0.5, back.x + side, clampf(leak * 4, 0.3, 0.9))
		tag(p, front + Vector2(0, way * 130), t, clampf(13 * p.px, 90, 150))

static func _paint(g: Game, r: Dictionary) -> ImageTexture:
	var step := 0.15
	var w := ceili(r.w / step)
	var h := ceili(r.h / step)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var base := g.air.room(r.id)
	var spots := [] # [middle, degrees above the room, width]
	for k: Dictionary in g.room.racks_in(r.id):
		if g.power.rack_watts(k.id) <= 0.0 or g.water.is_bath(k.id): continue
		var rise := AirPart.RISE * (1.0 - g.water.door(k.id))
		var air := g.air.rack(k.id)
		var t: float = (air.bottom + air.top) / 2 - base
		spots.append([AirPart.front(k).get_center(), t, 0.5])
		spots.append([g.room.box(k).get_center(), t + AirPart.RISE * 0.6, 0.5])
		spots.append([AirPart.back(k).get_center(), t + rise, 0.65])
	for vent: String in r.vents:
		if r.coolers.keys().any(func(c: String) -> bool: return g.air.cooler_flow(c) > 0.0): spots.append([Vector2(vent.get_slice(",", 0).to_float() + 0.5, vent.get_slice(",", 1).to_float() + 0.5) * RoomPart.TILE, -4.0, 0.45])
	for y in h: for x in w:
		var at := Vector2(x + 0.5, y + 0.5) * step
		var t := base
		for s: Array in spots: t += s[1] * exp(-at.distance_squared_to(s[0]) / (s[2] * s[2] * 1.6))
		img.set_pixel(x, y, Color(Look.heat(t), clampf(absf(t - 23.5) * 0.09, 0.12, 0.62)))
	return ImageTexture.create_from_image(img)

class_name Pen extends RefCounted
## Draws on a node, in millimetres. Everything goes through here, so edges stay smooth at any zoom, and
## textures and shading can be added or switched off in one place.
## `stuff` says what a part is made of: enamel, steel, plastic, rubber, glass, wall, floor, hole.

static var font: FontFile
static var fonts: Dictionary = {}
static var glow: Texture2D
static var _boxes: Dictionary = {}
static var _rings: Dictionary = {} # size and radius -> points, triangles, edge

var to: CanvasItem
var px := 1.0 ## millimetres in one screen pixel
var shading := true
var _at := Transform2D.IDENTITY
var _stack: Array[Transform2D] = []

func _init(node: CanvasItem, mm_per_pixel := 1.0) -> void:
	to = node
	px = mm_per_pixel
	shading = Player.get_set("shading")

# ---------- where ----------

## Everything until pop() is drawn from this point.
func push(at: Vector2, scale := Vector2.ONE, angle := 0.0) -> void:
	_stack.append(_at)
	_at = _at * Transform2D(angle, scale, 0, at)
	to.draw_set_transform_matrix(_at)
func pop() -> void:
	_at = _stack.pop_back()
	to.draw_set_transform_matrix(_at)

# ---------- shapes ----------

## Godot softens the edge of lines and circles over about one unit. These draw with a pixel as the unit, so an edge is
## equally crisp from far away and up close.
func _fine() -> void: to.draw_set_transform_matrix(_at * Transform2D(0, Vector2(px, px), 0, Vector2.ZERO))
func _coarse() -> void: to.draw_set_transform_matrix(_at)
func arc(at: Vector2, r: float, from: float, end: float, colour: Color, width: float) -> void:
	_fine()
	to.draw_arc(at / px, r / px, from, end, clampi(int(sqrt(r / px) * absf(end - from) * 1.6), 6, 90), colour, maxf(width / px, 1), true)
	_coarse()

## A box with round corners. raise > 0 is a solid part that stands out, < 0 a recess, 0 a flat mark.
## shadow is how far it hangs above what is behind it.
func rect(stuff: StringName, r: Rect2, colour: Color, radius := 0.0, raise := 0.0, shadow := 0.0) -> void:
	if raise != 0: radius *= Look.k.corner
	radius = minf(radius, minf(r.size.x, r.size.y) / 2)
	if shadow > 0 and shading and Look.k.shadow > 0: _box(r.grow(-shadow * 0.2), Color(Look.c.shadow, 0.0), radius, shadow, Vector2(0, shadow * 0.35))
	var small := minf(r.size.x, r.size.y) / px < 5 # too small to see how it is shaded
	if raise != 0 and shading and Look.k.shade > 0 and not small and colour.a > 0: _solid(r, colour, radius, clampf(raise, -1, 1) * Look.k.shade)
	else: _box(r, colour, radius)
	if raise != 0 and Look.k.outline > 0 and not small: outline(r, Look.c.outline, maxf(Look.k.outline, px), radius)

## One soft light from above: a little lighter at the top, a little darker below, and a thin lit edge.
func _solid(r: Rect2, colour: Color, radius: float, s: float) -> void:
	var steps := _steps(radius)
	var key := Vector4(r.size.x, r.size.y, radius, steps)
	if not _rings.has(key):
		if _rings.size() > 2000: _rings.clear()
		var pts := _ring(Rect2(Vector2.ZERO, r.size), radius, steps)
		var fan := PackedInt32Array()
		for i in range(1, pts.size() - 1): fan.append_array([0, i, i + 1])
		var edge := pts.duplicate()
		edge.append(pts[0])
		_rings[key] = [pts, fan, edge]
	var top := colour.lightened(0.16 * s) if s > 0 else colour.darkened(-0.5 * s)
	var low := colour.darkened(0.16 * s) if s > 0 else colour.lightened(-0.06 * s)
	var cols := PackedColorArray()
	for v: Vector2 in _rings[key][0]: cols.append(top.lerp(low, v.y / r.size.y))
	to.draw_set_transform_matrix(_at * Transform2D(0, r.position))
	RenderingServer.canvas_item_add_triangle_array(to.get_canvas_item(), _rings[key][1], _rings[key][0], cols)
	cols.append(cols[0])
	to.draw_set_transform_matrix(_at * Transform2D(0, Vector2(px, px), 0, r.position))
	to.draw_polyline_colors(Transform2D(0, Vector2.ONE / px, 0, Vector2.ZERO) * (_rings[key][2] as PackedVector2Array), cols, 1, true) # polygons have hard edges in the renderer phones use
	if s > 0 and r.size.y / px > 12: to.draw_line(Vector2(radius / px, 0.5), Vector2((r.size.x - radius) / px, 0.5), Color(1, 1, 1, 0.4 * s), 1)
	to.draw_set_transform_matrix(_at)

## Points in a quarter circle: enough that no corner shows.
func _steps(radius: float) -> int: return clampi(int(sqrt(radius / px) * 1.7), 3, 32)
static func _ring(r: Rect2, radius: float, steps := 6) -> PackedVector2Array:
	if radius < 0.05: return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	radius = minf(radius, minf(r.size.x, r.size.y) / 2 - 0.01) # never two points in one spot
	var pts := PackedVector2Array()
	for i in 4:
		var mid := r.position + Vector2(radius if i in [0, 3] else r.size.x - radius, radius if i < 2 else r.size.y - radius)
		for s in steps + 1: pts.append(mid + Vector2.from_angle(PI + i * PI / 2 + s * PI / 2 / steps) * radius)
	return pts

func _box(r: Rect2, colour: Color, radius: float, shadow := 0.0, offset := Vector2.ZERO) -> void:
	if r.size.x <= 0 or r.size.y <= 0: return
	if radius <= 0 and shadow <= 0:
		to.draw_rect(r, colour)
		return
	# Godot rounds corners to whole units, so a small box is drawn eight times too large and scaled down
	var k := 8.0 if r.size.x < 1500 and shadow <= 0 else 1.0
	var key := [colour, int(radius * k), shadow, snappedf(px, 0.02), k, Look.now if shadow > 0 else ""]
	var b: StyleBoxFlat = _boxes.get(key)
	if b == null:
		if _boxes.size() > 3000: _boxes.clear()
		b = StyleBoxFlat.new()
		b.bg_color = colour
		b.set_corner_radius_all(int(radius * k))
		b.corner_detail = clampi(int(sqrt(radius / px) * 1.7) + 1, 2, 20)
		b.anti_aliasing = true
		b.anti_aliasing_size = maxf(px * k, 0.01)
		if shadow > 0:
			b.draw_center = false
			b.shadow_color = Color(Look.c.shadow, Look.k.shadow)
			b.shadow_size = int(shadow)
			b.shadow_offset = offset
		_boxes[key] = b
	if k == 1.0: to.draw_style_box(b, r)
	else:
		to.draw_set_transform_matrix(_at * Transform2D(0, Vector2.ONE / k, 0, r.position))
		to.draw_style_box(b, Rect2(Vector2.ZERO, r.size * k))
		to.draw_set_transform_matrix(_at)

func outline(r: Rect2, colour: Color, width: float, radius := 0.0) -> void:
	var pts := _ring(r, radius, _steps(radius))
	pts.append(pts[0])
	_polyline(pts, colour, width)

func _polyline(pts: PackedVector2Array, colour: Color, width: float) -> void:
	_fine()
	to.draw_polyline(Transform2D(0, Vector2.ONE / px, 0, Vector2.ZERO) * pts, colour, maxf(width / px, 0.5), true)
	_coarse()

func circle(at: Vector2, r: float, colour: Color) -> void:
	_fine()
	to.draw_circle(at / px, r / px, colour, true, -1.0, r / px > 0.7)
	_coarse()
## Never thinner than a pixel: a finer line gets paler instead, so grids do not break up when small.
func line(a: Vector2, b: Vector2, colour: Color, width: float) -> void:
	_fine()
	to.draw_line(a / px, b / px, Color(colour, colour.a * minf(1, width / px)), maxf(width / px, 1), true)
	_coarse()
func path(pts: PackedVector2Array, colour: Color, width: float, round_ends := true) -> void:
	if pts.size() > 1:
		_polyline(pts, colour, width)
		if not round_ends: return
		circle(pts[0], width / 2, colour)
		circle(pts[-1], width / 2, colour)
func shape(pts: PackedVector2Array, colour: Color) -> void:
	to.draw_colored_polygon(pts, colour)
	if colour.a < 1: return # its edge would show as a second line
	var edge := pts.duplicate()
	edge.append(pts[0])
	_polyline(edge, colour, px) # without this its edge is jagged
## The same with a colour for every corner.
func blend(pts: PackedVector2Array, colours: PackedColorArray) -> void:
	to.draw_polygon(pts, colours)
	var edge := pts.duplicate()
	var cols := colours.duplicate()
	edge.append(pts[0])
	cols.append(cols[0])
	_fine()
	to.draw_polyline_colors(Transform2D(0, Vector2.ONE / px, 0, Vector2.ZERO) * edge, cols, 1, true)
	_coarse()

## Where air goes in: slots, fine lines or round holes, as the look wants them.
func vents(r: Rect2, pitch := 7.0, colour := Look.c.vent as Color) -> void:
	if Look.k.vent == "dot": pitch *= 1.7
	var n := maxi(1, int(r.size.x / pitch))
	var gap := (r.size.x - n * pitch) / 2
	var rows := maxi(1, int(r.size.y / pitch))
	for i in n:
		var x := r.position.x + gap + (i + 0.5) * pitch
		match Look.k.vent:
			"line": line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(colour, 0.65), 0.9 * pitch / 7)
			"dot": for j in rows: circle(Vector2(x, r.position.y + (j + 0.5) * r.size.y / rows), minf(pitch * 0.3, r.size.y / rows * 0.4), Color(colour, 0.86))
			_:
				if shading and px < 0.5: _box(Rect2(x - pitch * 0.25, r.position.y + 0.5, pitch * 0.5, r.size.y), Color(1, 1, 1, 0.22), pitch * 0.25) # the lower rim catches light
				_box(Rect2(x - pitch * 0.25, r.position.y, pitch * 0.5, r.size.y), Color(colour, 0.86), pitch * 0.25)

## A small light. level 0 to 1 dims it without putting it out.
func lamp(at: Vector2, r: float, colour: Color, level := 1.0) -> void:
	if colour == Look.c.off: circle(at, r, colour); return
	if shading and Look.k.glow > 0: light(at, r * (2.5 + 3.5 * Look.k.glow), Color(colour, level * (0.55 + 0.45 * Look.k.glow)))
	circle(at, r, Look.shade(colour, -0.6 * (1 - level)))

## Light that falls on whatever is there, fading out at r.
func light(at: Vector2, r: float, colour: Color) -> void:
	if glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.55))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.4, Color(1, 1, 1, 0.2))
		glow = GradientTexture2D.new()
		glow.gradient = g
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5, 0.5)
		glow.fill_to = Vector2(1, 0.5)
	to.draw_texture_rect(glow, Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2), false, colour)

## A cable or cord, d thick.
func cable(pts: PackedVector2Array, d: float, colour: Color, round_ends := true) -> void:
	d *= Look.k.cable
	if Look.k.outline > 0: path(pts, colour, maxf(d, px), round_ends); return # a drawing shows a cable as one line
	path(pts, Color(Look.shade(colour, -0.45), colour.a), d + minf(1.6, maxf(d * 0.12, 3 * px)), round_ends)
	path(pts, colour, d, round_ends)
	if shading and px < 1.2 and Look.k.shade > 0:
		var up := PackedVector2Array()
		for q in pts: up.append(q - (Vector2(d, d) * 0.16 if round_ends else Vector2(0, d * 0.2)))
		_polyline(up, Color(Look.shade(colour, 0.35), colour.a * (0.3 + 0.8 * Look.k.shade)), d * 0.28)

# ---------- text ----------

static func weight(w: int) -> Font:
	if not fonts.has(w):
		if font == null:
			font = load("res://fonts/familjen-grotesk-latin-wght-normal.woff2").duplicate()
			font.multichannel_signed_distance_field = true
			font.msdf_pixel_range = 12
			font.msdf_size = 64
		var v := FontVariation.new()
		v.base_font = font
		v.variation_opentype = { "wght": w }
		fonts[w] = v
	return fonts[w]

static func width(text: String, size: float, w := 500) -> float: return weight(w).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x * size / 64.0

## `at` is the middle of the line's height. align: -1 left, 0 middle, 1 right. `room` shortens text that is too long.
func text(t: String, at: Vector2, size: float, colour: Color, align := -1, w := 500, room := 0.0) -> void:
	if size / px < 6: return # too small to read
	if room > 0:
		while t.length() > 2 and width(t, size, w) > room: t = t.left(-2).strip_edges() + "…"
	var x := at.x - width(t, size, w) * (align + 1) / 2.0
	to.draw_set_transform_matrix(_at * Transform2D(0, Vector2.ONE * size / 64.0, 0, Vector2(x, at.y + size * 0.33)))
	to.draw_string(weight(w), Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, colour)
	to.draw_set_transform_matrix(_at)

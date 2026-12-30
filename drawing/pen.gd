class_name Pen extends RefCounted
## Draws on a node, in millimetres. Everything goes through here, so edges stay smooth at any zoom, and
## textures and shading can be added or switched off in one place.
## `stuff` says what a part is made of: enamel, steel, plastic, rubber, glass, wall, floor, hole.

static var font: FontFile
static var fonts: Dictionary = {}
static var glow: Texture2D
static var _boxes: Dictionary = {}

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

## A flat box with round corners. raise > 0 stands out, < 0 is sunken. shadow is how far it hangs above what is behind it.
func rect(stuff: StringName, r: Rect2, colour: Color, radius := 0.0, raise := 0.0, shadow := 0.0) -> void:
	if shadow > 0 and shading: _box(r.grow(-shadow * 0.2), Color(Look.c.shadow, 0.0), radius, shadow, Vector2(0, shadow * 0.35))
	if raise != 0 and shading and minf(r.size.x, r.size.y) > absf(raise) * 4:
		var e := minf(absf(raise), 2.0) * 0.6
		var up := Look.shade(colour, 0.22)
		var down := Look.shade(colour, -0.3)
		_box(r, down if raise > 0 else up, radius)
		_box(Rect2(r.position, r.size - Vector2(0, e)), up if raise > 0 else down, radius)
		_box(Rect2(r.position + Vector2(0, e), r.size - Vector2(0, e * 2)), colour, maxf(0, radius - e * 0.3))
	else: _box(r, colour, radius)

func _box(r: Rect2, colour: Color, radius: float, shadow := 0.0, offset := Vector2.ZERO) -> void:
	if r.size.x <= 0 or r.size.y <= 0: return
	if radius <= 0 and shadow <= 0:
		to.draw_rect(r, colour)
		return
	# Godot rounds corners to whole units, so a small box is drawn eight times too large and scaled down
	var k := 8.0 if r.size.x < 1500 and shadow <= 0 else 1.0
	var key := [colour, int(radius * k), shadow, snappedf(px, 0.02), k]
	var b: StyleBoxFlat = _boxes.get(key)
	if b == null:
		if _boxes.size() > 3000: _boxes.clear()
		b = StyleBoxFlat.new()
		b.bg_color = colour
		b.set_corner_radius_all(int(radius * k))
		b.corner_detail = clampi(int(radius / px / 2) + 2, 2, 10)
		b.anti_aliasing = true
		b.anti_aliasing_size = maxf(px * k, 0.01)
		if shadow > 0:
			b.draw_center = false
			b.shadow_color = Color(Look.c.shadow, 0.3)
			b.shadow_size = int(shadow)
			b.shadow_offset = offset
		_boxes[key] = b
	if k == 1.0: to.draw_style_box(b, r)
	else:
		to.draw_set_transform_matrix(_at * Transform2D(0, Vector2.ONE / k, 0, r.position))
		to.draw_style_box(b, Rect2(Vector2.ZERO, r.size * k))
		to.draw_set_transform_matrix(_at)

func outline(r: Rect2, colour: Color, width: float, radius := 0.0) -> void:
	var pts := PackedVector2Array()
	radius = minf(radius, minf(r.size.x, r.size.y) / 2)
	for i in 4:
		var mid := r.position + Vector2(radius if i in [0, 3] else r.size.x - radius, radius if i < 2 else r.size.y - radius)
		for s in 7: pts.append(mid + Vector2.from_angle(PI + i * PI / 2 + s * PI / 12) * radius)
	pts.append(pts[0])
	to.draw_polyline(pts, colour, width, true)

func circle(at: Vector2, r: float, colour: Color) -> void: to.draw_circle(at, r, colour, true, -1.0, true)
## Never thinner than a pixel: a finer line gets paler instead, so grids do not break up when small.
func line(a: Vector2, b: Vector2, colour: Color, width: float) -> void: to.draw_line(a, b, Color(colour, colour.a * minf(1, width / px)), maxf(width, px), true)
func path(pts: PackedVector2Array, colour: Color, width: float) -> void:
	if pts.size() > 1:
		to.draw_polyline(pts, colour, width, true)
		circle(pts[0], width / 2, colour)
		circle(pts[-1], width / 2, colour)
func shape(pts: PackedVector2Array, colour: Color) -> void: to.draw_colored_polygon(pts, colour)

## Upright slots with round ends.
func vents(r: Rect2, pitch := 7.0, colour := Look.c.hole as Color) -> void:
	var n := maxi(1, int(r.size.x / pitch))
	var gap := (r.size.x - n * pitch) / 2
	for i in n: _box(Rect2(r.position.x + gap + i * pitch + pitch * 0.25, r.position.y, pitch * 0.5, r.size.y), Color(colour, 0.86), pitch * 0.25)

## A small light. level 0 to 1 dims it without putting it out.
func lamp(at: Vector2, r: float, colour: Color, level := 1.0) -> void:
	if colour == Look.c.off: circle(at, r, colour); return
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
	if shading: to.draw_texture_rect(glow, Rect2(at - Vector2.ONE * r * 4, Vector2.ONE * r * 8), false, Color(colour, level))
	circle(at, r, Look.shade(colour, -0.6 * (1 - level)))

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
	if size / px < 3.5: return # too small to read
	if room > 0:
		while t.length() > 2 and width(t, size, w) > room: t = t.left(-2).strip_edges() + "…"
	var x := at.x - width(t, size, w) * (align + 1) / 2.0
	to.draw_set_transform_matrix(_at * Transform2D(0, Vector2.ONE * size / 64.0, 0, Vector2(x, at.y + size * 0.33)))
	to.draw_string(weight(w), Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, colour)
	to.draw_set_transform_matrix(_at)

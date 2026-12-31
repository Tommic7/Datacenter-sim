class_name LogoField extends Control
## The logo, large enough to draw on. One stroke is one undo.
var logo: String
var ink := 1
var run: Callable
const N := LooksPart.LOGO

func _init(now := "", colour := 1, done := Callable()) -> void:
	logo = now if now else "0".repeat(N * N)
	ink = colour
	run = done
	name = "Logo"
	custom_minimum_size = Vector2(264, 264)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = CURSOR_CROSS
func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouse and (e is InputEventMouseButton or e.button_mask & MOUSE_BUTTON_MASK_LEFT)): return
	accept_event()
	if e is InputEventMouseButton and e.button_index != MOUSE_BUTTON_LEFT: return
	var from: Vector2 = e.position - (e.relative if e is InputEventMouseMotion else Vector2.ZERO)
	for i in 9: # no gaps in a quick stroke
		var at := (from.lerp(e.position, i / 8.0) / size * N).floor()
		if at.x >= 0 and at.y >= 0 and at.x < N and at.y < N: logo[int(at.y) * N + int(at.x)] = str(ink)
	queue_redraw()
	if e is InputEventMouseButton and not e.pressed: run.call(logo)
func _draw() -> void:
	draw_style_box(Kit.box(Look.c.sunken, 10), Rect2(Vector2.ZERO, size))
	var s := size.x / N
	LogoArt.draw(Pen.new(self), logo, Rect2(Vector2.ZERO, size))
	for i in range(1, N): for l: PackedVector2Array in [PackedVector2Array([Vector2(i * s, 0), Vector2(i * s, size.y)]), PackedVector2Array([Vector2(0, i * s), Vector2(size.x, i * s)])]: draw_line(l[0], l[1], Color(Look.c.ink, 0.1), 1)

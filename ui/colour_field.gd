class_name ColourField extends Control
## A field of colours to slide a finger over. Left to right the hue with greys at the end, top to bottom from light to dark.
const GREY := 0.94 ## from here on to the right: greys
static var _all: ImageTexture
var run: Callable
var _at := Vector2(-1, -1) # 0 to 1

func _init(now := "", done := Callable()) -> void:
	run = done
	custom_minimum_size = Vector2(200, 150)
	name = "Colours"
	mouse_default_cursor_shape = CURSOR_CROSS
	if now:
		var c := Color(now)
		var best := INF
		for y in 24: for x in 48:
			var o := colour(Vector2(x / 47.0, y / 23.0))
			var gap := absf(o.r - c.r) + absf(o.g - c.g) + absf(o.b - c.b)
			if gap < best: best = gap; _at = Vector2(x / 47.0, y / 23.0)
static func colour(at: Vector2) -> Color:
	if at.x > GREY: return Color.from_hsv(0, 0, 1.0 - at.y * 0.93)
	return Color.from_hsv(at.x / GREY, clampf(0.12 + at.y * 1.5, 0, 0.88), 0.98 if at.y < 0.5 else 0.98 - (at.y - 0.5) * 1.6)
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse and (e is InputEventMouseButton or e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_at = (e.position / size).clamp(Vector2.ZERO, Vector2.ONE)
		queue_redraw()
		accept_event()
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT: run.call("#" + colour(_at).to_html(false))
func _draw() -> void:
	if _all == null:
		var img := Image.create(256, 96, false, Image.FORMAT_RGB8)
		for y in 96: for x in 256: img.set_pixel(x, y, colour(Vector2(x / 255.0, y / 95.0)))
		_all = ImageTexture.create_from_image(img)
	texture_filter = TEXTURE_FILTER_LINEAR
	draw_texture_rect(_all, Rect2(Vector2.ZERO, size), false)
	if _at.x < 0: return
	draw_circle(_at * size, 11, Color.WHITE, true, -1, true)
	draw_circle(_at * size, 8.5, colour(_at), true, -1, true)

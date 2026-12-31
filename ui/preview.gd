class_name Preview extends Button
## A small picture of anything ThingArt knows. Tap it to see the thing up close.
##   into.add_child(Preview.new("part/cpu-8"))
## `side` is a way to look at it, and `most` the largest height in pixels.

var look := ""
var side := ""
var most := 120.0

func _init(what: String, tallest := 120.0, from := "front") -> void:
	look = what
	most = tallest
	side = from
	name = ("Look at " + ThingArt.title(what)).validate_node_name()
	tooltip_text = "Look closer"
	theme_type_variation = "Bare"
	size_flags_horizontal = SIZE_EXPAND_FILL
	texture_repeat = TEXTURE_REPEAT_ENABLED
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size.y = 44
	resized.connect(_fit)
	pressed.connect(func() -> void: App.look_at(look))

func _fit() -> void:
	var z := ThingArt.size(look, side)
	custom_minimum_size.y = maxf(44, minf(most, (size.x - 12) * z.y / z.x + 14))
	queue_redraw()

func _draw() -> void:
	var z := ThingArt.size(look, side)
	var k := minf((size.x - 12) / z.x, (size.y - 12) / z.y)
	if k <= 0: return
	var p := Pen.new(self, 1 / k)
	p.push(size / 2 - z * k / 2, Vector2(k, k))
	ThingArt.draw(p, look, side)
	p.pop()

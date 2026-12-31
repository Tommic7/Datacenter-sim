class_name Layer extends Node2D
## One sheet of drawing inside a view. `paint` is called with a Pen whenever it must be drawn again.
## Nothing is redrawn while nothing changes: call queue_redraw() when it does, or set `always` for things that move.

var paint: Callable
var always := false
var view: View

func _init(work := Callable(), moving := false) -> void:
	paint = work
	always = moving
	texture_repeat = TEXTURE_REPEAT_ENABLED
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _process(_d: float) -> void: if always and is_visible_in_tree(): queue_redraw()
func _draw() -> void: if paint.is_valid() and view: paint.call(Pen.new(self, 1.0 / maxf(view.zoom, 0.001)))

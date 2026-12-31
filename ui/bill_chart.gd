class_name BillChart extends Control
## The last day of electricity, hour by hour. Bars above the line cost money, bars below it earn some.
## The thin line is the price of a kWh. Touch an hour to read it.

var hours: Array = []
var now := 0.0
var _on := -1
signal picked(hour: Dictionary)

func _init(list: Array) -> void:
	hours = list
	custom_minimum_size = Vector2(200, 128)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS

func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouseMotion or e is InputEventMouseButton): return
	var i := clampi(int(e.position.x / size.x * GreenPart.DAY), 0, GreenPart.DAY - 1)
	if i == _on: return
	_on = i
	queue_redraw()
	var at := i - (GreenPart.DAY - hours.size())
	picked.emit(hours[at] if at >= 0 else {})

func _draw() -> void:
	var p := Pen.new(self)
	var step := size.x / GreenPart.DAY
	var low := 0.0
	var high := 0.05
	for h: Dictionary in hours: low = minf(low, h.cost); high = maxf(high, h.cost)
	var top := 6.0
	var bottom := size.y - 20
	var y := func(v: float) -> float: return remap(v, low, high, bottom, top)
	p.line(Vector2(0, y.call(0.0)), Vector2(size.x, y.call(0.0)), Look.c.line, 1.5)
	for i in GreenPart.DAY:
		var at := i - (GreenPart.DAY - hours.size())
		if at < 0: continue
		var h: Dictionary = hours[at]
		var a: float = y.call(0.0)
		var b: float = y.call(h.cost)
		var colour: Color = Look.c.good_ink if h.cost < 0 else Look.c.accent
		p.rect(&"plastic", Rect2(i * step + 1.5, minf(a, b), step - 3, maxf(1.5, absf(a - b))), Color(colour, 1.0 if i == _on or i == GreenPart.DAY - 1 else 0.6), 3)
		if h.hour % 6 == 0: p.text("%d:00" % h.hour, Vector2((i + 0.5) * step, size.y - 7), 12, Look.c.soft, 0 if i > 1 and i < 22 else -1 if i <= 1 else 1)

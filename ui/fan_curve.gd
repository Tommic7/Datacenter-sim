class_name FanCurve extends Control
## How fast fans turn at every temperature. Drag a point up or down.

var points: Array
var now: Callable ## gives [degrees, speed] of this moment
var _on := -1
signal picked(points: Array)

func _init(curve: Array, at: Callable) -> void:
	points = curve.duplicate()
	now = at
	name = "Fan curve"
	custom_minimum_size = Vector2(220, 168)
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_VSIZE
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	t.timeout.connect(queue_redraw)
	add_child(t)

func _area() -> Rect2: return Rect2(20, 12, size.x - 40, size.y - 40)
func spot(i: int) -> Vector2: return _to(AirPart.CURVE_AT[i], points[i])
func _to(degrees: float, speed: float) -> Vector2:
	var a := _area()
	return Vector2(remap(degrees, AirPart.CURVE_AT[0], AirPart.CURVE_AT[-1], a.position.x, a.end.x), remap(speed, 0.0, 1.0, a.end.y, a.position.y))

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_on = 0
			for i in points.size(): if absf(spot(i).x - e.position.x) < absf(spot(_on).x - e.position.x): _on = i
			_move(e.position.y)
		elif _on >= 0:
			_on = -1
			picked.emit(points)
		accept_event()
	elif e is InputEventMouseMotion and _on >= 0:
		_move(e.position.y)
		accept_event()
	elif e is InputEventScreenDrag: accept_event() # the list under it stays where it is
func _move(y: float) -> void:
	var a := _area()
	points[_on] = snappedf(clampf(remap(y, a.end.y, a.position.y, 0.0, 1.0), 0.1, 1.0), 0.01)
	queue_redraw()

func _draw() -> void:
	var p := Pen.new(self)
	var a := _area()
	for v: float in [0.0, 0.5, 1.0]: p.line(Vector2(a.position.x, _to(20, v).y), Vector2(a.end.x, _to(20, v).y), Look.c.line, 1)
	var line := PackedVector2Array()
	for i in points.size(): line.append(spot(i))
	var under := line.duplicate()
	under.append(a.end)
	under.append(Vector2(a.position.x, a.end.y))
	p.shape(under, Color(Look.c.accent, 0.1))
	p.to.draw_polyline(line, Look.c.accent, 3, true)
	var at: Array = now.call()
	if at:
		var q := _to(clampf(at[0], AirPart.CURVE_AT[0], AirPart.CURVE_AT[-1]), AirPart.on_curve(points, at[0]))
		p.line(Vector2(q.x, a.end.y), q, Color(Look.c.ink, 0.5), 1.5)
		p.circle(q, 4.5, Look.c.ink)
	for i in points.size():
		p.circle(spot(i), 11 if i == _on else 9, Look.c.accent)
		p.circle(spot(i), 7 if i == _on else 5.5, Look.c.panel)
		p.text("%d°" % AirPart.CURVE_AT[i], Vector2(spot(i).x, size.y - 10), 13, Look.c.soft, 0)
	if _on >= 0: p.text("%d%%" % roundi(points[_on] * 100), spot(_on) + Vector2(0, -21 if spot(_on).y > 34 else 24), 14, Look.c.ink, 0, 650)

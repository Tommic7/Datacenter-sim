class_name DayChart extends Control
## Cores in use through one day. `under` is what runs already, `mine` comes on top of it, `most` is what there is.

const HIGH := 118.0
const FOOT := 20.0

var under := PackedFloat32Array()
var mine := PackedFloat32Array()
var most := 0.0

static func make(under_now: PackedFloat32Array, on_top: PackedFloat32Array, cores: float) -> DayChart:
	var c := DayChart.new()
	c.under = under_now
	c.mine = on_top
	c.most = cores
	c.custom_minimum_size = Vector2(120, HIGH)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.mouse_filter = MOUSE_FILTER_PASS
	return c

func _draw() -> void:
	var pen := Pen.new(self)
	var top := maxf(most, 1.0)
	for i in 48: top = maxf(top, _at(under, i) + _at(mine, i))
	top *= 1.12
	var high := size.y - FOOT
	var spot := func(i: int, v: float) -> Vector2: return Vector2(size.x * i / 48.0, high - v / top * high)
	pen.rect(&"flat", Rect2(0, 0, size.x, high), Look.c.sunken, 8)
	var low := PackedVector2Array()
	var up := PackedVector2Array()
	for i in 49:
		low.append(spot.call(i, _at(under, i % 48)))
		up.append(spot.call(i, _at(under, i % 48) + _at(mine, i % 48)))
	if under: _area(low, PackedVector2Array([Vector2(size.x, high), Vector2(0, high)]), Look.c.copper, 0.35)
	if mine:
		var back := low.duplicate()
		back.reverse()
		_area(up, back, Look.c.accent, 0.55)
	if most > 0:
		var y: float = spot.call(0, most).y
		for i in int(size.x / 9) + 1: pen.line(Vector2(i * 9, y), Vector2(minf(i * 9 + 5, size.x), y), Look.c.soft, 1.5)
		pen.text("%d cores" % most, Vector2(size.x - 6, y - 8 if y > 18 else y + 10), 13, Look.c.soft, 1, 600)
	var now := size.x * fposmod(App.game.state.hours, 24.0) / 24.0
	pen.line(Vector2(now, 2), Vector2(now, high - 2), Look.c.ink, 1.5)
	for h: int in [0, 6, 12, 18, 24]: pen.text("%02d:00" % (h % 24), Vector2(size.x * h / 24.0, size.y - FOOT / 2 + 2), 13, Look.c.soft, -1 if h == 0 else 1 if h == 24 else 0)

static func _at(a: PackedFloat32Array, i: int) -> float: return a[i] if i < a.size() else 0.0
func _area(edge: PackedVector2Array, back: PackedVector2Array, colour: Color, strength: float) -> void:
	var all := edge.duplicate()
	all.append_array(back)
	draw_colored_polygon(all, Color(colour, strength))
	draw_polyline(edge, colour, 2.0, true)

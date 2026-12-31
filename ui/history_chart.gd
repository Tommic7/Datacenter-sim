class_name HistoryChart extends Control
## One number through time, from the start of the game until now.

var series := ""
var points: Array = []

static func make(of: String, values: Array) -> HistoryChart:
	var c := HistoryChart.new()
	c.series = of
	c.points = values if values.size() > 1 else values + values
	c.custom_minimum_size = Vector2(120, 130)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	return c

func _draw() -> void:
	var pen := Pen.new(self)
	var foot := 20.0
	var high := size.y - foot
	var top: float = maxf(points.max() * 1.12, 1.0)
	var low: float = minf(points.min() * 1.12, 0.0)
	var line := PackedVector2Array()
	for i in points.size(): line.append(Vector2(size.x * i / (points.size() - 1), high - (points[i] - low) / (top - low) * high))
	pen.rect(&"flat", Rect2(0, 0, size.x, high), Look.c.sunken, 8)
	var zero := high + low / (top - low) * high
	for i in line.size() - 1: # slices, because a line that crosses zero cannot be one shape
		var a := line[i]
		var b := line[i + 1]
		if b.x - a.x > 0.01 and minf(absf(a.y - zero), absf(b.y - zero)) > 0.5 and (a.y < zero) == (b.y < zero): draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, zero), Vector2(a.x, zero)]), Color(Look.c.accent, 0.18))
	draw_polyline(line, Look.c.accent, 2.5, true)
	pen.circle(line[-1] - Vector2(3, 0), 4, Look.c.accent)
	pen.text("At most " + StatsPart.write(series, points.max()), Vector2(size.x / 2, size.y - foot / 2 + 2), 13, Look.c.soft, 0)
	pen.text("Day 1", Vector2(0, size.y - foot / 2 + 2), 13, Look.c.soft)
	pen.text("Now", Vector2(size.x, size.y - foot / 2 + 2), 13, Look.c.soft, 1)

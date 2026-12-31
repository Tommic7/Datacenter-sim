class_name RivalRoom extends Control
## A look into the hall of a rival from above. Its racks are really as many as they have.

var racks := 1
var strong: Array = []

static func make(who: Dictionary, n: int) -> RivalRoom:
	var c := RivalRoom.new()
	c.racks = n
	c.strong = who.strong
	c.custom_minimum_size = Vector2(120, 104)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	return c

func _draw() -> void:
	var pen := Pen.new(self)
	pen.rect(&"floor", Rect2(Vector2.ZERO, size), Look.c.room_wall, 8)
	var floor := Rect2(5, 5, size.x - 10, size.y - 10)
	pen.rect(&"floor", floor, Look.c.room_floor, 4)
	var per := ceili(racks / 2.0) if racks > 6 else racks
	var rows := ceili(float(racks) / per)
	var w := minf(26.0, (floor.size.x - 76) / per)
	for i in racks:
		var row := i / per
		var at := Vector2(floor.position.x + 14 + (i % per) * w, floor.position.y + 10 + row * 42 + (18 if rows == 1 else 0))
		pen.rect(&"steel", Rect2(at, Vector2(w - 1.5, 34)), Look.c.frame, 2, 1, 5)
		pen.lamp(at + Vector2(w / 2, 30), 1.6, Look.c.live)
	var coolers := 2 if "cool" in strong else 1
	for i in coolers:
		var r := Rect2(floor.end.x - 44, floor.position.y + 8 + i * 42, 36, 30)
		pen.rect(&"enamel", r, Look.c.face, 3, 1, 4)
		pen.vents(r.grow(-7), 4.0)

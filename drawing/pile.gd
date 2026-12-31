class_name Pile extends RefCounted
## Boxes that fall, bounce a little, slide with friction and rest on each other. In mm.

signal thud(id: String, speed: float)

var floor_y := 0.0
var left := 0.0
var right := 1000.0
var boxes: Dictionary = {} ## id -> { id, box: Rect2, v: Vector2, held, rest }

func add(id: String, box: Rect2) -> void: boxes[id] = { id = id, box = box, v = Vector2.ZERO, held = false, rest = false }

## Returns true while something moves.
func step(dt: float) -> bool:
	var busy := false
	var h := minf(dt, 1 / 30.0) / 2
	var all := boxes.values()
	for s in 2:
		for b: Dictionary in all: if not b.held:
			b.v = Vector2(b.v.x * (1 - 1.2 * h), b.v.y + 6200 * h)
			b.box.position += b.v * h
			b.rest = false
		for k in 4:
			for b: Dictionary in all:
				if b.held: continue
				if b.box.end.y > floor_y: b.box.position.y = floor_y - b.box.size.y; _land(b, h)
				if b.box.position.x < left: b.box.position.x = left; b.v.x = absf(b.v.x) * 0.3
				if b.box.end.x > right: b.box.position.x = right - b.box.size.x; b.v.x = -absf(b.v.x) * 0.3
			for i in all.size(): for j in range(i + 1, all.size()):
				var a: Dictionary = all[i]
				var b: Dictionary = all[j]
				if a.held or b.held: continue
				var over: Rect2 = a.box.intersection(b.box)
				if over.size.x <= 0 or over.size.y <= 0: continue
				if over.size.x < over.size.y:
					var d := -1.0 if a.box.position.x < b.box.position.x else 1.0
					a.box.position.x += d * over.size.x / 2
					b.box.position.x -= d * over.size.x / 2
					a.v.x = (a.v.x + b.v.x) / 2
					b.v.x = a.v.x
				else:
					var up := a if a.box.get_center().y < b.box.get_center().y else b
					up.box.position.y -= over.size.y
					_land(up, h)
		for b: Dictionary in all: if not b.held and (absf(b.v.y) > 60 or absf(b.v.x) > 4): busy = true
	return busy

func _land(b: Dictionary, h: float) -> void:
	if b.v.y > 420 and not b.rest:
		thud.emit(b.id, b.v.y)
		b.v.y *= -Look.k.bounce
	elif b.v.y > 0: b.v.y = 0.0
	b.v.x *= maxf(0, 1 - 9 * h)
	b.rest = true

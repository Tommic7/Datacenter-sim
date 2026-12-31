extends Play
## Every sort of port and plug, from the front and cut open, and a few cables cut through.

## A few that no factory makes.
func _own() -> Array:
	var out := []
	var shapes: Array = PlugsPart.SHAPES.keys()
	for i in PlugsPart.LOCKS.size():
		var shape: Dictionary = PlugsPart.SHAPES[shapes[i % shapes.size()]]
		var def := { name = "Own", points = PlugsPart._points(shape.points) if shape.has("points") else PlugsPart.ring(shape.sides), round = shape.round, w = shape.get("w", 16.0), h = shape.get("h", 13.0), pins = [], thick = 1.0, metal = ["gold", "silver", "copper"][i % 3], lock = PlugsPart.LOCKS.keys()[i], features = [["light"], ["shield"], ["light", "shield"]][i % 3], shell = ["#a8327a", "#2c8b83", "#3a404c", "#e08a2e"][i % 4], inside = "#14171d" }
		PlugsPart.arrange(def, [["power", "data", "data", "data", "data"], ["glass", "glass", "power"], ["water", "water", "data", "data", "data"], ["radio", "data", "data"]][i % 4])
		out.append(def)
	return out

func run() -> void:
	var top := CanvasLayer.new()
	top.layer = 50
	tree.root.add_child(top)
	var all: Array = PlugsPart.KNOWN.values() + _own()
	for look: String in ["daylight", "after_hours", "blueprint"]:
		Look.use(look)
		for page in ceili(all.size() / 6.0):
			var c := Control.new()
			c.set_anchors_preset(Control.PRESET_FULL_RECT)
			c.draw.connect(func() -> void:
				c.draw_rect(Rect2(Vector2.ZERO, c.size), Look.c.wall)
				for i in 6: if page * 6 + i < all.size():
					var def: Dictionary = all[page * 6 + i]
					var row := Rect2(0, i / 2 * c.size.y / 3, c.size.x / 2, c.size.y / 3)
					row.position.x = (i % 2) * c.size.x / 2
					var k := minf(5.0, row.size.y / (def.h + 22))
					var p := Pen.new(c, 1 / k)
					p.push(row.position + Vector2(row.size.x * 0.11, row.size.y * 0.27), Vector2(k, k) * 0.8)
					PlugArt.front(p, def, Vector2.ZERO, false)
					PlugArt.front(p, def, Vector2(0, def.h + 14), true)
					p.pop()
					var inn: float = [0.0, 1.0][(i + i / 2) % 2]
					p.push(row.position + Vector2(row.size.x * 0.6, row.size.y * 0.46), Vector2(k, k))
					PlugArt.cut_port(p, def, inn, inn == 1)
					p.push(Vector2(3 if inn == 0 else -PlugArt.DEPTH * inn, 0))
					PlugArt.cut_plug(p, def, false, Look.c.accent, inn)
					PlugArt.cable(p, PackedVector2Array(range(24).map(func(q: int) -> Vector2: return Vector2(PlugArt.TAIL + q * 2, q * q * 0.03))), PlugArt.cable_d(def), Look.c.accent, [{}, { sleeve = "braided" }, { sleeve = "metal" }, { clear = true, wires = 6 }, { stripe = "#ffffff" }, {}][i])
					p.pop()
					p.pop())
			top.add_child(c)
			await shot("plug-%s-%d" % [look, page])
			c.queue_free()
			ok(true, "drawn")
		var c := Control.new()
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.draw.connect(func() -> void:
			c.draw_rect(Rect2(Vector2.ZERO, c.size), Look.c.wall)
			var p := Pen.new(c, 1)
			var sorts := [{ wires = 8, twist = 1.0 }, { wires = 8, twist = 1.0, shields = 2, filling = "foam" }, { wires = 0, fibres = 12, strength = true }, { wires = 3, twist = 0.0, wire = 1.2, filling = "foam" }, { wires = 8, twist = 0.0, flat = true }, { wires = 10, fibres = 4, hoses = 2, shields = 1, strength = true, twist = 1.0 }]
			for i in 6: PlugArt.cut_cable(p, sorts[i], Rect2(Vector2(i % 3, i / 3) * c.size / Vector2(3, 2), c.size / Vector2(3, 2)).grow(-30)))
		top.add_child(c)
		await shot("cable-" + look)
		c.queue_free()
	top.queue_free()
	Look.use("daylight")

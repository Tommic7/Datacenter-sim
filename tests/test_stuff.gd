extends Test

func test_grain_cancels_out() -> void:
	for sort: String in ["speckle", "brushed", "plaster", "cloud"]:
		var i := Stuff.grain_image(sort)
		var sum := 0.0
		var most := 0.0
		var edge := 0.0
		var inside := 0.0
		for y in Stuff.N:
			var row: Array[float] = []
			for x in Stuff.N:
				var c := i.get_pixel(x, y)
				row.append(c.a if c.r > 0.5 else -c.a)
				sum += row[-1]
				most = maxf(most, c.a)
			edge += absf(row[0] - row[-1])
			for x in range(1, 9): inside += absf(row[x * 16] - row[x * 16 - 1]) / 8
		ok(absf(sum / Stuff.N / Stuff.N) < 0.02, sort + " makes a part neither lighter nor darker")
		ok(most > 0.4, sort + " can be seen")
		ok(edge < inside * 1.6, sort + " has no seam where it repeats: %.1f and %.1f" % [edge, inside])

func test_every_stuff_is_complete() -> void:
	for s: StringName in Stuff.SORTS: same(Stuff.SORTS[s].keys(), Stuff.SORTS[&"enamel"].keys(), s)

func test_looks_use_stuff_that_exists() -> void:
	for look: String in Look.LOOKS:
		var made: Dictionary = Look.LOOKS[look].k.get("made", {})
		for s: StringName in made: ok(Stuff.SORTS.has(s) and Stuff.SORTS.has(made[s]), look + " " + s)

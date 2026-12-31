extends Test
## What is heard, and from where. Nothing is played.

func ear(g: Game, more := {}) -> Dictionary:
	return { room = g.room.get_room().id, rack = g.racks()[0].id, selected = "", at = func(_id: String) -> Variant: return Vector2.ZERO }.merged(more, true)
func voices(g: Game, more := {}) -> Array: return SoundMix.mix(g.part("noise").now(), g.part("noise").sorts, ear(g, more))
func find(all: Array, key: String) -> Dictionary:
	for v: Dictionary in all: if v.key.begins_with(key): return v
	return {}
func level(g: Game, sort: String) -> float:
	for n: Dictionary in g.part("noise").now(): if n.sort == sort: return n.level
	return -1.0

func test_every_file_is_there_and_named() -> void:
	var noise: NoisePart = new_game().part("noise")
	for s: String in noise.sorts:
		var spec: Dictionary = noise.sorts[s]
		ok(spec.files, s + " has a file")
		for i in spec.files.size():
			ok(ResourceLoader.exists("res://sound/files/%s.ogg" % spec.files[i]), "%s exists" % spec.files[i])
			if spec.over: ok(ResourceLoader.exists("res://sound/files/%s%d.ogg" % [spec.over, i + 1]), "%s%d exists" % [spec.over, i + 1])
	var hands := ["plug_data", "plug_power", "unplug", "slide_in", "slide_out", "part_in", "part_out", "button", "breaker", "set_down"]
	for s: String in hands + hands.map(func(h: String) -> String: return "toy_" + h) + ["contactor", "starter", "lid"]:
		for i in 4: ok(ResourceLoader.exists("res://sound/files/%s_%d.ogg" % [s, i + 1]), "%s_%d exists" % [s, i + 1])

func test_fans_follow_the_work() -> void:
	var g := working()
	var d := first(g, "compute")
	var noise: NoisePart = g.part("noise")
	g.rules.busy = 0.0
	g.touch("power")
	var idle := noise.fans(d)
	var quiet := find(voices(g), "fan " + d.id)
	g.rules.busy = 1.0
	g.touch("power")
	var busy := noise.fans(d)
	var loud := find(voices(g), "fan " + d.id)
	ok(busy > idle + 0.3, "a busy server blows harder")
	ok(loud.db > quiet.db + 5 and loud.cut > quiet.cut and loud.rate > quiet.rate, "louder, brighter and higher")
	ok(loud.over_db - loud.db > quiet.over_db - quiet.db, "the hum comes forward under load")
	g.room.get_room().target = 34.0
	g.run_seconds(120) # a room takes its time to warm up
	ok(noise.fans(d) > busy, "warm air makes it work harder still")

func test_no_power_is_silence() -> void:
	var g := working()
	ok(voices(g).size() > 3, "a running room can be heard")
	for f: String in ["grid"] + g.power.feeds(): g.faults.start("grid" if f == "grid" else "feed", "" if f == "grid" else f) # the grid, and the batteries with it
	same(voices(g).size(), 0, "voices without power")
	g.faults.stop("grid")
	for f: String in g.power.feeds(): g.faults.stop("feed", f)
	ok(voices(g).size() > 3, "and it comes back")

func test_off_is_quiet_and_starting_is_loud() -> void:
	var g := working()
	var d := first(g, "compute")
	g.power.switch_on(d.id, false)
	ok(not find(voices(g), "fan " + d.id), "off makes no sound")
	g.power.switch_on(d.id, true)
	same(g.part("noise").fans(d), 1.0, "fans at the start")

func test_worn_parts_can_be_heard() -> void:
	var g := working()
	var d := first(g, "compute")
	same(g.part("noise").about(d.id), [], "nothing to hear on a good server")
	d.parts.fan2.wear = 0.8
	ok("fan rattle" in g.part("noise").about(d.id)[0], "the card says so")
	var early := level(g, "fan_worn")
	d.parts.fan2.wear = 1.0
	ok(level(g, "fan_worn") > early, "louder towards the end")
	d.parts.fan2.broken = true
	same(g.part("noise").about(d.id), [], "a broken fan is silent")
	var with_five: float = g.part("noise").fans(d)
	d.parts.fan2.broken = false
	ok(with_five > g.part("noise").fans(d), "and the others make up for it")
	for p: String in d.parts: if p.begins_with("mem"): d.parts[p].wear = 1.0
	d.parts.fan2.wear = 0.0
	same(g.part("noise").about(d.id), [], "memory never makes a sound")

func test_a_full_breaker_hums() -> void:
	var g := working()
	same(level(g, "breaker_hot"), -1.0, "an easy load")
	var loads := g.power.loads()
	var s: String = loads.keys()[0]
	g.room.room_of(g.racks()[0].id).amps = loads[s] / 0.95 / PowerPart.VOLTS
	g.touch("power")
	ok(level(g, "breaker_hot") > 0.3, "it hums before it trips")

func test_where_the_player_looks() -> void:
	var g := working()
	var d := first(g, "compute")
	var here := find(voices(g), "fan " + d.id)
	var left := find(voices(g, { at = func(_id: String) -> Variant: return Vector2(-0.9, 0) }), "fan " + d.id)
	ok(left.pan < -0.3, "left on the screen is left in the ear")
	var rack: String = "fan " + d.rack # from further away a rack is one sound
	ok(find(voices(g, { rack = "" }), rack).db < here.db, "softer from above")
	ok(find(voices(g, { rack = "r99" }), rack).cut < here.cut, "duller beside another rack")
	ok(find(voices(g, { selected = d.id }), "fan " + d.id).db > here.db, "the selected machine comes forward")
	ok(find(voices(g, { room = "p99", rack = "" }), rack).db < here.db - 15, "hardly heard in another place")

func test_a_hall_does_not_need_a_voice_for_every_machine() -> void:
	var g := new_game()
	var noise: NoisePart = g.part("noise")
	var many := []
	for i in 300: many.append({ sort = "fan", id = "d%d" % i, level = 0.5, size = 0.0, room = "", rack = "" })
	var got := SoundMix.mix(many, noise.sorts, ear(g))
	same(got.size(), SoundMix.OWN + 1, "voices")
	near(got[-1].db - got[0].db, 10.0 * log(292.0) / log(10.0), "the bed is as loud as all of them", 0.1)
	many.append({ sort = "fan_worn", id = "d7", level = 0.0, size = 0.0, room = "", rack = "" })
	ok(find(SoundMix.mix(many, noise.sorts, ear(g)), "fan_worn"), "trouble always keeps its voice")

func test_another_part_can_add_a_noise() -> void:
	var g := new_game()
	var noise: NoisePart = g.part("noise")
	noise.source("batteries", func() -> Array: return [{ sort = "battery", id = g.gear.strip(g.racks()[0].id, "A").id }])
	var v := find(voices(g, { rack = "r99" }), "battery")
	ok(v.alarm and v.cut == 20000.0, "an alarm stays clear from anywhere")
	noise.source("batteries", func() -> Array: return [{ sort = "nonsense", id = "x" }])
	ok(not find(voices(g), "battery"), "the new source takes its place, and an unknown sort is left out")

func test_hands() -> void:
	var g := new_game()
	var heard := []
	g.happened.connect(func(what: String, info: Dictionary) -> void:
		var s := SoundMix.shot(g, what, info)
		if s: heard.append(s.sound))
	var id: String = first(g, "compute").id
	g.gear.mount(id, g.racks()[0].id)
	g.gear.cable_up(id)
	g.power.switch_on(id, true)
	same(heard[0], "slide_in", "first")
	ok("plug_power" in heard and "button" in heard, "cords and the button")
	g.gear.unplug_all(id)
	same(heard[-1], "unplug", "last")
	ok(SoundMix.pitch_of(30.0) < SoundMix.pitch_of(5.0), "heavy things sound lower")

func test_bytes_become_notes() -> void:
	var n := SoundMix.notes("Hi".to_utf8_buffer())
	ok(n.get_length() > 0.3 and n.get_length() < 1.0, "two short notes")
	ok(SoundMix.notes(PackedByteArray()).get_length() < 0.5, "nothing is fine too")
	ok(SoundMix.notes("x".repeat(20000).to_utf8_buffer()).get_length() < 4.0, "a long message is cut short")

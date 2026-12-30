extends Test

var g: Game
var lab: LabPart

func open(game: Game = null) -> LabPart:
	g = game if game else Game.new().start("sandbox")
	lab = g.part("lab")
	lab.chance.seed = 7
	return lab
func put(kind: String, p := {}) -> String:
	var r := lab.add(kind, Vector2(1, 1), p)
	ok(r.ok, "%s can be placed" % kind)
	return r.thing
func chain(list: Array) -> Array: ## [[kind, settings]…] joined in a row
	var ids := list.map(func(x: Array) -> String: return put(x[0], x[1] if x.size() > 1 else {}))
	for i in range(1, ids.size()): lab.wire(ids[i - 1], ids[i])
	return ids
func shown(id: String) -> Variant:
	var m: Variant = lab.now(lab.thing(id)).get("show")
	return Bits.read(m) if m else null
## Text through some gadgets: what comes out at the end.
func through(text: String, list: Array) -> Variant:
	open()
	var ids := chain([["note", { text = text }]] + list + [["screen"]])
	lab.act(ids[0])
	g.run_seconds(12)
	return shown(ids[-1])

func test_every_gadget_is_complete() -> void:
	open()
	for k: String in lab.gadgets:
		var d: Dictionary = lab.gadgets[k]
		ok(d.name and d.group and d.about, k + " has its words")
		same(d.takes, d.has("take"), k + " takes")
		ok(not put(k).is_empty(), k)
	g.run_seconds(3)

func test_anything_can_feed_anything() -> void:
	open()
	var tune := PackedByteArray()
	for i in 72: tune.append(i * 7 & 255)
	var wild := [Bits.text(""), Bits.text("go 12"), { type = "picture", bytes = tune }, { type = "tune", bytes = PackedByteArray([0, 0, 255, 200]) }]
	var n := 0
	for a: String in lab.gadgets: for b: String in lab.gadgets:
		if not lab.gadgets[a].sends or not lab.gadgets[b].takes or b == "act": continue
		lab.data.things.clear()
		lab.data.wires.clear()
		var p := lab._make(a, Vector2.ONE, {})
		var q := lab._make(b, Vector2.ONE, {})
		ok(lab.wire(p.id, q.id).ok, "%s to %s" % [a, b])
		for m: Dictionary in wild: lab.emit(p, m)
		g.run_seconds(1)
		ok(lab.now(q).has("got"), "%s got something from %s" % [b, a])
		n += 1
	ok(n > 400, "%d pairs" % n)

func test_codes() -> void:
	ok(through("hello", [["cipher", { key = "k" }]]) != "hello", "hidden")
	same(through("hello", [["cipher", { key = "k1" }], ["cipher", { key = "k1" }]]), "hello", "the same key")
	ok(through("hello", [["cipher", { key = "k1" }], ["cipher", { key = "k2" }]]) != "hello", "another key")
	same(through("xyz ABC", [["shift", { by = 3 }]]), "abc DEF", "shift")
	same(through("SOS 1", [["morse"]]), "... --- ... / .----", "to Morse")
	same(through("Hi rack 7", [["morse"], ["morse", { back = 1 }]]), "HI RACK 7", "and back")
	same(through("Café 🧊", [["flip"], ["flip"]]), "Café 🧊", "letters of any sort")

func test_sums_and_choices() -> void:
	same(through("temp 21.5", [["maths", { op = "*", by = 2 }], ["join", { a = "x", b = "" }]]), "x43", "times two")
	same(through("5", [["maths", { op = "/", by = 0 }]]), null, "no dividing by zero")
	same(through("31", [["only", { op = ">", v = "30" }]]), "31", "above")
	same(through("29", [["only", { op = ">", v = "30" }]]), null, "not above")
	same(through("no number", [["only", { op = "<", v = "30" }]]), null, "nothing to compare")

func test_a_checksum_notices_one_bit() -> void:
	same(through("ok", [["seal"], ["seal", { back = 1 }]]), "ok", "intact")
	same(Bits.crc("123456789".to_utf8_buffer()).hex_encode(), "cbf43926", "the same sum as everywhere else")
	var b := "ok".to_utf8_buffer()
	b.append_array(Bits.crc(b))
	open()
	var ids := chain([["seal", { back = 1 }], ["screen"]])
	for bit in b.size() * 8:
		var c := b.duplicate()
		c[bit >> 3] ^= 1 << (bit & 7)
		lab.gadgets.seal.take.call(lab.thing(ids[0]), { type = "text", bytes = c }, "")
	same(lab.flying.size(), 0, "every one of them")

func test_tweezers_change_one_message() -> void:
	open()
	var n := put("note", { text = "rack 7" })
	var plain := put("screen")
	var sealed := chain([["seal"], ["seal", { back = 1 }], ["screen"]])
	lab.wire(n, plain)
	lab.wire(n, sealed[0])
	lab.act(n)
	lab.tweeze(lab.flying[0], 5, 56)
	lab.tweeze(lab.flying[0], 99, 0)
	g.run_seconds(3)
	same([shown(plain), shown(sealed[2])], ["rack 8", "rack 7"], "only the one that was touched")
	lab.act(n)
	g.run_seconds(0.8)
	for f in lab.flying: lab.tweeze(f, 0, 0)
	g.run_seconds(3)
	same(lab.now(lab.thing(sealed[1])).say, "Damaged, thrown away", "the checksum catches it")

func test_three_copies_repair_damage() -> void:
	open()
	var ids := lab.example("repair")
	var face := Bits.face().hex_decode()
	var bad := 0
	var good := 0
	for i in 10:
		lab.act(ids[0])
		g.run_seconds(4)
		good += Bits.bits_off(face, lab.now(lab.thing(ids[4])).show.bytes)
		bad += Bits.bits_off(face, lab.now(lab.thing(ids[6])).show.bytes)
	ok(bad > 100 and good * 3 < bad, "damage %d, after repair %d" % [bad, good])

func test_squeezing() -> void:
	var noise := PackedByteArray()
	lab = open()
	for i in 700: noise.append(lab.chance.randi() & 255)
	for b: PackedByteArray in ["".to_utf8_buffer(), "a".to_utf8_buffer(), "tick ".repeat(300).to_utf8_buffer(), Bits.face().hex_decode(), noise]:
		var r := Bits.unsqueeze(Bits.squeeze(b))
		ok(r.ok and r.bytes == b, "back as it was, %d bytes" % b.size())
	ok(Bits.squeeze("tick ".repeat(300).to_utf8_buffer()).size() < 60, "repeats shrink")
	ok(Bits.squeeze(noise).size() > 700, "noise does not")
	var long := PackedByteArray()
	for i in LabPart.LONGEST: long.append(lab.chance.randi() & 255)
	var from := Time.get_ticks_msec()
	Bits.squeeze(long)
	ok(Time.get_ticks_msec() - from < 200, "a long one is quick, %d ms" % (Time.get_ticks_msec() - from))
	for i in 200: Bits.unsqueeze(noise.slice(i, i * 3))
	var ids := lab.example("order")
	lab.act(ids[0])
	g.run_seconds(4)
	ok(lab.now(lab.thing(ids[3])).show.bytes.size() < lab.now(lab.thing(ids[6])).show.bytes.size(), "squeeze first, then scramble")

func test_timing() -> void:
	open()
	var a := put("button")
	var b := put("button")
	var ids := chain([["both"], ["screen"]])
	lab.wire(a, ids[0])
	lab.wire(b, ids[0])
	lab.act(a)
	lab.act(a)
	g.run_seconds(2)
	same(shown(ids[1]), null, "twice from one side does not count")
	lab.act(b)
	g.run_seconds(2)
	same(shown(ids[1]), "go", "both")
	var t := put("turns")
	var p := put("count")
	var q := put("count")
	for w in [[a, t], [t, p], [t, q]]: lab.wire(w[0], w[1])
	for i in 6: lab.act(a)
	g.run_seconds(3)
	same([lab.now(lab.thing(p)).n, lab.now(lab.thing(q)).n], [3, 3], "in turns")
	var right := chain([["clock", { every = 1 }], ["count", { to = 9999 }]])
	var fast := chain([["clock", { every = 1, drift = 10 }], ["count", { to = 9999 }]])
	g.run_seconds(100)
	ok(lab.now(lab.thing(fast[1])).n - lab.now(lab.thing(right[1])).n in [9, 10, 11], "clocks drift apart")

func test_a_loop_does_not_run_away() -> void:
	open()
	var ids := range(3).map(func(_i: int) -> String: return put("join", { b = "" }))
	for a: String in ids: for b: String in ids: lab.wire(a, b)
	lab.emit(lab.thing(ids[0]), Bits.text("x"))
	g.run_seconds(30)
	ok(lab.flying.size() > 0 and lab.flying.size() <= LabPart.BUSY and lab.full, "busy, not frozen")

func test_four_disks() -> void:
	for m: Dictionary in [Bits.text(""), Bits.text("x"), { type = "picture", bytes = Bits.face().hex_decode() }, Bits.text("A longer message over many stripes. ".repeat(9))]:
		var a := Disks.new()
		a.store(m)
		same(a.open().bytes, m.bytes, "reads back")
		same(a.wrong(), 0, "adds up")
		for d in 4:
			var c := Disks.from_text(a.to_text())
			c.swap(d)
			same(c.open().bytes, m.bytes, "without disk %d" % d)
			c.swap(d)
			while c.rebuild(): pass
			same(c.to_text(), a.to_text(), "rebuilt disk %d" % d)
	var b := Disks.new()
	b.store(Bits.text("Twelve bytes and a few more"))
	b.swap(0)
	b.swap(2)
	ok(b.open().lost > 0, "two at once is too many")
	b.swap(0)
	ok(not b.rebuild(), "and cannot be rebuilt")

func test_the_disk_array_in_the_lab() -> void:
	open()
	var ids := chain([["note", { text = "keep this safe" }], ["array"], ["screen"]])
	lab.act(ids[0])
	g.run_seconds(3)
	same(shown(ids[2]), "keep this safe", "stored")
	lab.swap_disk(ids[1], 1)
	g.run_seconds(2)
	same(shown(ids[2]), "keep this safe", "one disk out")
	lab.swap_disk(ids[1], 1)
	g.run_seconds(8)
	same(lab.now(lab.thing(ids[1])).say, "All four disks agree", "rebuilt by itself")
	lab.flip_bit(ids[1], 0, 1, 5)
	g.run_seconds(2)
	ok(lab.now(lab.thing(ids[1])).say.contains("add up"), "one flipped bit is noticed")
	for bad: Variant in ["", "x/9999999/zz", "text/50/ffff/x/x/" + "ab".repeat(9999), "tune/-5/0x12", null, {}]:
		lab.change(ids[1], "disks", bad)
		lab.act(ids[1])
		g.run_seconds(1)

func test_it_reads_and_works_the_real_room() -> void:
	var w := working()
	w.set_mode("sandbox")
	open(w)
	var s: String = first(g, "compute").id
	var ids := lab.example("watch")
	g.run_seconds(3)
	ok(not lab.now(lab.thing(ids[2])).get("lit", false), "no alarm")
	g.faults.start("feed", "p1:A")
	g.run_seconds(2)
	ok(lab.now(lab.thing(ids[2])).lit, "the lamp")
	var a := chain([["button", { text = "off" }], ["act", { what = "switch " + s }]])
	lab.act(a[0])
	g.run_seconds(1)
	ok(not g.device(s).on, "switched off")
	same(lab.do_in_room("feed p1:A", "on"), "Feed on", "feed")
	ok(g.power.feed_up("p1:A"), "back")
	same(lab.do_in_room("", "go"), "Choose what to do first", "nothing chosen")
	g.set_mode("easy")
	ok(lab.do_in_room("switch " + s, "on").contains("sandbox"), "not in a normal game")
	ok(not g.device(s).on, "still off")

func test_undo_and_saves() -> void:
	open()
	for e: String in LabPart.EXAMPLES: ok(lab.example(e).size() > 2, e)
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(h.to_text(), g.to_text(), "the same state")
	var n: int = lab.data.things.size()
	lab.example("disks")
	g.undo()
	same(lab.data.things.size(), n, "one undo for a whole setup")
	lab.remove(lab.data.things.keys()[0])
	ok(lab.data.wires.values().all(func(w: Dictionary) -> bool: return lab.thing(w.a) and lab.thing(w.b)), "wires go along")
	g.run_seconds(2)
	lab.data.things = { "g1": { kind = "constructor" }, "g2": { kind = "note", x = "a", y = 1.0e99, p = { text = {} } }, "g3": { kind = "clock", p = { every = -5, drift = "x" } }, "g4": 5, "g5": { kind = "draw", p = { pic = "<b>zz12" } } }
	lab.data.wires = { "a": { a = "g2", b = "g9" }, "b": 4, "c": { a = "g3", b = "g2" }, "d": { a = "g2", b = "g3" } }
	same(h.from_text(g.to_text()), "", "opens")
	var l: LabPart = h.part("lab")
	same([l.data.things.keys(), l.data.wires.keys()], [["g2", "g3", "g5"], ["g3>g2"]], "only what makes sense")
	same([l.thing("g3").p.every, l.thing("g2").y, l.thing("g5").p.pic.length()], [1, 0.0, 144], "limits")
	h.run_seconds(3)

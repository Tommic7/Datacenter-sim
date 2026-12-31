extends NetTest

var g: Game
var lab: LabPart

func open() -> void:
	g = Game.new().start("sandbox")
	lab = g.part("lab")
	lab.chance.seed = 7
	lab.radio.air("").chance.seed = 7
func put(kind: String, x: float, y: float, p := {}) -> String: return lab.add(kind, Vector2(x, y), p).thing
func got(id: String) -> String: return Bits.read(lab.now(lab.thing(id)).get("last", Bits.text("")))
func pair(tx := {}, rx := {}, text := "Meet me at rack seven, and bring the long blue cable") -> Array:
	open()
	var a := [put("note", 1, 1, { text = text }), put("tx", 2, 1, tx), put("rx", 5, 1, rx)]
	lab.wire(a[0], a[1])
	return a
func say(a: Array) -> String:
	lab.act(a[0])
	g.run_seconds(5)
	return got(a[2])

func test_a_message_through_the_air() -> void:
	var a := pair()
	same(say(a), "Meet me at rack seven, and bring the long blue cable", "it arrives")
	a = pair({}, { ch = 2 })
	same(say(a), "", "nothing on another channel")
	a = pair({ pw = -60, band = 5500 })
	ok(say(a) != "Meet me at rack seven, and bring the long blue cable", "too weak to read")
	a = pair({ band = 0, mhz = 1234, khz = 50 }, { band = 0, mhz = 1234, khz = 50 })
	ok(say(a) != "", "a frequency of your own")

func test_a_jammer_and_hopping_past_it() -> void:
	var a := pair()
	put("jam", 5, 2, { pw = 30 })
	ok(say(a) == "", "drowned out")
	ok("else" in lab.now(lab.thing(a[2])).say, "and it says so")
	var bits_wrong := func(key: String, other: String) -> int:
		var b := pair({ hop = key }, { hop = other })
		put("jam", 5, 2, { pw = 30 })
		say(b)
		var h: Dictionary = lab.now(lab.thing(b[2])).get("heard", {})
		return h.flips if h else 999
	var with_key: int = bits_wrong.call("fox", "fox")
	ok(with_key < 150, "most pieces dodge it: %d bits wrong" % with_key)
	ok(bits_wrong.call("fox", "cat") > with_key, "the wrong key hears mostly hiss")

func test_aim() -> void:
	near(Ether.gain(12, 0), 22.6, "a dish is strong ahead", 0.1)
	ok(Ether.gain(12, 60) < -10, "and weak beside")
	near(Ether.off_aim(90, Vector2.ZERO, Vector2.RIGHT), 0, "90 degrees is to the right", 0.01)
	near(Ether.off_aim(0, Vector2.ZERO, Vector2.UP), 0, "0 is up", 0.01)
	var right := pair({ pw = -60, band = 5500, beam = 12, aim = 90 }, { band = 5500, beam = 12, aim = 270 })
	same(say(right), "Meet me at rack seven, and bring the long blue cable", "a weak signal, well aimed")
	var wrong := pair({ pw = -60, band = 5500, beam = 12, aim = 0 }, { band = 5500, beam = 12, aim = 270 })
	ok(say(wrong) != "Meet me at rack seven, and bring the long blue cable", "aimed at the wall")

func test_walls_and_wifi() -> void:
	open()
	var w: WirelessPart = g.part("wireless")
	var room: String = g.room.get_room().id
	var before := w.walls(room).size()
	var id := put("wall", 3, 3, { mat = "conc" })
	same(w.walls(room).size(), before + 1, "Wi-Fi meets the wall too")
	var oven := put("oven", 3, 3)
	same(lab.radio.air(room).list.size(), 1, "the oven is on the air")
	lab.act(oven)
	ok(not lab.radio.air(room).list["lab " + oven].on, "switched off")
	lab.remove(oven)
	lab.remove(id)
	same(lab.radio.air(room).list.size(), 0, "gone from the air")
	same(w.walls(room).size(), before, "wall gone")

func test_a_scanner_tunes_the_receiver() -> void:
	open()
	var ids := lab.example("spy")
	g.run_seconds(14)
	same(lab.thing(ids[3]).p.ch, 6, "it found the channel")
	same(got(ids[4]), "tick", "and hears it")

func test_satellites() -> void:
	open()
	var ids := lab.example("space")
	lab.act(ids[0])
	g.run_seconds(3)
	same(got(ids[2]), "", "the second dish still looks at nothing")
	lab.change(ids[2], "aim", 180)
	lab.act(ids[0])
	g.run_seconds(3)
	same(got(ids[2]), "Hello from space", "now it hears")
	g.part("wild").let_rain(true)
	lab.change(ids[2], "aim", 181)
	lab.act(ids[0])
	g.run_seconds(3)
	ok(lab.now(lab.thing(ids[2])).heard.flips > 0, "rain garbles it")

func test_files_over_real_cables() -> void:
	var f := full()
	lab = f.g.part("lab")
	f.g.state.mode = "sandbox"
	var note: String = lab.add("note", Vector2.ONE, { text = "Are you there?" }).thing
	var send: String = lab.add("send", Vector2.ONE, { from = f.a.id, to = f.b.id }).thing
	var inbox: String = lab.add("inbox", Vector2.ONE, { at = f.b.id }).thing
	var ask: String = lab.add("ask", Vector2.ONE, { from = f.a.id, to = f.b.id }).thing
	lab.wire(note, send)
	lab.act(note)
	f.g.run_seconds(6)
	same(got(inbox), "Are you there?", "it came over the cables")
	same(got(send), "delivered", "and the sender knows")
	lab.act(ask)
	f.g.run_seconds(8)
	same(got(ask), "Are you there?", "fetched back by name")

func test_all_setups_run() -> void:
	open()
	for e: String in lab.EXAMPLES:
		var ids := lab.example(e, "", true)
		same(ids.size(), lab.EXAMPLES[e].things.size(), e)
		for id: String in ids: if lab.gadgets[lab.thing(id).kind].has("act") and lab.thing(id).kind != "jam": lab.act(id)
		g.run_seconds(4)
	lab.clear()
	g.run_seconds(1)

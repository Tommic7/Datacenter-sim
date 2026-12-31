class_name Gadgets
## The gadgets of the Lab that need nothing but bytes. No combination of them is scripted: a gadget knows only how to take a
## message and how to send one. Gadgets for radio and the network are added by lab.gadget() from other parts.

static func choice(k: String, name: String, usual: Variant, list: Array) -> Dictionary: return { k = k, name = name, sort = "choice", usual = usual, list = list } ## list: [[value, label]]
static func number(k: String, name: String, usual: int, least: int, most: int, unit := "") -> Dictionary: return { k = k, name = name, sort = "number", usual = usual, least = least, most = most, unit = unit }
static func words(k: String, name: String, usual: String, longest := 80) -> Dictionary: return { k = k, name = name, sort = "words", usual = usual, longest = longest }

static func add_to(lab: LabPart) -> void:
	var both := { takes = true, sends = true }
	var put := func(id: String, name: String, group: String, about: String, more: Dictionary, settings: Array, does: Dictionary) -> void:
		lab.gadget(id, { name = name, group = group, about = about, settings = settings }.merged(more).merged(does))
	# A gadget is { id, kind, x, y, p }: p holds its settings. n is what it is doing now, not saved.
	var send_text := func(g: Dictionary) -> void: lab.emit(g, Bits.text(g.p.text))
	var send_hex := func(type: String, k: String) -> Callable: return func(g: Dictionary) -> void: lab.emit(g, { type = type, bytes = g.p[k].hex_decode() })
	var on_message := func(act: Callable) -> Callable: return func(g: Dictionary, _m: Dictionary, _from: String) -> void: act.call(g)

	put.call("button", "Button", "Make", "Sends a word when you press it", both, [words("text", "Word", "go")], { act = ["Press", send_text], take = on_message.call(send_text) })
	put.call("note", "Note", "Make", "Sends anything you type", both, [words("text", "Message", "Hello from the lab", 4000)], { act = ["Send", send_text], take = on_message.call(send_text) })
	var draw: Callable = send_hex.call("picture", "pic")
	put.call("draw", "Drawing", "Make", "Sends a small picture you draw", both, [{ k = "pic", name = "Picture", sort = "hex", usual = Bits.face(), digits = 144 }], { act = ["Send", draw], take = on_message.call(draw) })
	var tune: Callable = send_hex.call("tune", "notes")
	put.call("melody", "Melody", "Make", "Sends a tune of sixteen notes", both, [{ k = "notes", name = "Notes", sort = "hex", usual = "01030506080605030100050803010000", digits = 32 }], { act = ["Send", tune], take = on_message.call(tune) })
	put.call("clock", "Clock", "Make", "Ticks again and again. Two clocks never quite agree", { sends = true }, [number("every", "Every", 5, 1, 600, "s"), number("drift", "Runs fast by", 0, -20, 20, "%")], {
		tick = func(g: Dictionary, s: float) -> void:
			var n: Dictionary = lab.now(g)
			n.t = n.get("t", 0.0) + s * (1.0 + g.p.drift / 100.0)
			if n.t < g.p.every: return
			n.t -= g.p.every
			lab.emit(g, Bits.text("tick")) })
	var roll := func(g: Dictionary) -> void: lab.emit(g, Bits.text(lab.chance.randi_range(1, g.p.most)))
	put.call("dice", "Dice", "Make", "Sends a random number", both, [number("most", "Highest", 6, 2, 1000)], { act = ["Roll", roll], take = on_message.call(roll) })

	put.call("cipher", "Secret code", "Change", "Scrambles with a key. The same key unscrambles", both, [words("key", "Key", "rack42")], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.emit(g, Bits.like(m, Bits.scramble(m.bytes, g.p.key))) })
	put.call("shift", "Letter shift", "Change", "Moves every letter along the alphabet", both, [number("by", "Shift by", 3, -25, 25)], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.emit(g, Bits.like(m, Bits.shift(m.bytes, g.p.by))) })
	put.call("morse", "Morse code", "Change", "Turns text into dots and dashes, or back", both, [choice("back", "Direction", 0, [[0, "To Morse"], [1, "From Morse"]])], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.emit(g, Bits.text(Bits.from_morse(Bits.read(m)) if g.p.back else Bits.to_morse(Bits.read(m)))) })
	put.call("flip", "Reverse", "Change", "Turns the bytes back to front", both, [], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: var b: PackedByteArray = m.bytes.duplicate(); b.reverse(); lab.emit(g, Bits.like(m, b)) })
	put.call("join", "Add words", "Change", "Puts words before and after", both, [words("a", "Before", ""), words("b", "After", "!")], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.emit(g, Bits.text(g.p.a + Bits.read(m).left(LabPart.LONGEST) + g.p.b)) })
	put.call("maths", "Maths", "Change", "Does a sum with the number it gets", both, [choice("op", "Sum", "+", [["+", "+"], ["-", "−"], ["*", "×"], ["/", "÷"]]), number("by", "With", 1, -9999, 9999)], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			var v := Bits.number(m)
			if is_nan(v): return lab.say(g, "No number in that")
			if g.p.op == "/" and g.p.by == 0: return lab.say(g, "Can’t divide by zero")
			lab.emit(g, Bits.text(Bits.tidy(v + g.p.by if g.p.op == "+" else v - g.p.by if g.p.op == "-" else v * g.p.by if g.p.op == "*" else v / g.p.by))) })
	put.call("count", "Counter", "Change", "Counts what comes in", both, [number("to", "Start again after", 10, 1, 9999)], {
		act = ["Reset", func(g: Dictionary) -> void: lab.now(g).n = 0],
		take = func(g: Dictionary, _m: Dictionary, _f: String) -> void: var n: Dictionary = lab.now(g); n.n = n.get("n", 0) % g.p.to + 1; lab.emit(g, Bits.text(n.n)) })
	put.call("cast", "Read as", "Change", "Treats the same bytes as text, a picture or a tune", both, [choice("to", "Read as", "tune", [["text", "Text"], ["picture", "Picture"], ["tune", "Tune"]])], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.emit(g, { type = g.p.to, bytes = m.bytes }) })
	put.call("squeeze", "Squeezer", "Change", "Makes a message shorter, if it repeats itself", both, [choice("back", "Job", 0, [[0, "Squeeze"], [1, "Unfold"]])], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			var r := Bits.unsqueeze(m.bytes) if g.p.back else { bytes = Bits.squeeze(m.bytes), ok = true }
			lab.say(g, "%d bytes became %d" % [m.bytes.size(), r.bytes.size()] if r.ok else "This was not squeezed, or it is damaged")
			lab.emit(g, Bits.like(m, r.bytes)) })
	put.call("guard", "Error repair", "Change", "Sends three copies, then lets them vote", both, [choice("back", "Job", 0, [[0, "Copy three times"], [1, "Vote and repair"]])], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			if not g.p.back: return lab.emit(g, Bits.like(m, Bits.thrice(m.bytes)))
			var r := Bits.vote(m.bytes)
			lab.say(g, "Repaired %d of %d bytes" % [r.fixed, r.bytes.size()] if r.fixed else "All copies agree")
			lab.emit(g, Bits.like(m, r.bytes)) })
	put.call("seal", "Checksum", "Change", "Notices when even one bit has changed", both, [choice("back", "Job", 0, [[0, "Seal"], [1, "Check"]])], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			var b: PackedByteArray = m.bytes
			if not g.p.back: return lab.emit(g, Bits.like(m, b + Bits.crc(b)))
			var n := b.size() - 4
			var fine := n >= 0 and Bits.crc(b.slice(0, n)) == b.slice(n)
			lab.say(g, "Intact" if fine else "Damaged, thrown away")
			if fine: lab.emit(g, Bits.like(m, b.slice(0, n))) })
	put.call("bad", "Bad cable", "Change", "Turns over some bits on the way", both, [number("per", "Bits hit in a thousand", 10, 0, 500)], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			var b: PackedByteArray = m.bytes.duplicate()
			var hit := 0
			for i in b.size(): for k in 8: if lab.chance.randf() * 1000.0 < g.p.per: b[i] ^= 1 << k; hit += 1
			lab.say(g, "%d of %d bits arrived wrong" % [hit, b.size() * 8])
			lab.emit(g, Bits.like(m, b)) })

	put.call("only", "Only if", "Decide", "Lets some messages through", both, [choice("op", "Passes if it", "has", [["has", "Contains"], ["not", "Lacks"], [">", "Is above"], ["<", "Is below"]]), words("v", "Compared with", "go")], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			var v := Bits.number(m)
			var w := Bits.number(Bits.text(g.p.v))
			var fine: bool = Bits.read(m).contains(g.p.v) if g.p.op == "has" else not Bits.read(m).contains(g.p.v) if g.p.op == "not" else v > w if g.p.op == ">" else v < w
			lab.say(g, "Passed" if fine else "Blocked")
			if fine: lab.emit(g, m) })
	put.call("wait", "Delay", "Decide", "Holds a message for a while", both, [number("s", "Wait", 3, 1, 600, "s")], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: var q: Array = lab.now(g).get_or_add("q", []); q.append([m, lab.clock + g.p.s]); if q.size() > 50: q.pop_front(),
		tick = func(g: Dictionary, _s: float) -> void: var q: Array = lab.now(g).get("q", []); while q and q[0][1] <= lab.clock: lab.emit(g, q.pop_front()[0]) })
	put.call("limit", "Limiter", "Decide", "Lets one through, then rests", both, [number("s", "Rest for", 5, 1, 600, "s")], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			if lab.clock < lab.now(g).get("until", 0.0): return lab.say(g, "Resting")
			lab.now(g).until = lab.clock + g.p.s
			lab.emit(g, m) })
	put.call("both", "Both", "Decide", "Passes only when two inputs arrive together", both, [number("s", "Within", 3, 1, 60, "s")], {
		take = func(g: Dictionary, m: Dictionary, from: String) -> void:
			var seen: Dictionary = lab.now(g).get_or_add("seen", {})
			seen[from] = lab.clock
			if seen.keys().any(func(f: String) -> bool: return f != from and lab.clock - seen[f] <= g.p.s): seen.clear(); lab.emit(g, m) })
	put.call("turns", "Take turns", "Decide", "Sends each message down the next wire", both, [], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			var w := lab.wires_from(g.id)
			if not w: return
			var n: Dictionary = lab.now(g)
			n.n = (n.get("n", -1) + 1) % w.size()
			lab.emit(g, m, w[n.n].id) })
	put.call("luck", "Chance", "Decide", "Loses some messages at random", both, [number("pc", "Lets through", 50, 0, 100, "%")], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: if lab.chance.randf() * 100.0 < g.p.pc: lab.emit(g, m) else: lab.say(g, "Lost") })

	put.call("array", "Disk array", "Keep", "Spreads a message over four disks, so one can fail", both, [{ k = "disks", name = "On the disks", sort = "disks", usual = "text/0////" }], {
		act = ["Read", func(g: Dictionary) -> void: lab.on_disks(g, func(_a: Disks) -> void: pass)],
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.on_disks(g, func(a: Disks) -> void: a.store(m)),
		tick = func(g: Dictionary, s: float) -> void:
			var n: Dictionary = lab.now(g)
			if n.get("full", "") == g.p.disks: return
			n.t = n.get("t", 0.0) + s
			if n.t < 0.4: return
			n.t = 0.0
			var a := Disks.from_text(g.p.disks)
			var moved := false
			for i in maxi(1, ceili(a.stripes() / 20.0)): moved = a.rebuild() or moved
			if moved: g.p.disks = a.to_text()
			else: n.full = g.p.disks
			lab.say(g, a.say()) })

	put.call("screen", "Screen", "Show and do", "Shows whatever arrives", both, [], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.now(g).show = m; lab.emit(g, m) })
	put.call("lamp", "Lamp", "Show and do", "Lights up for each message", { takes = true }, [choice("mode", "A message", "flash", [["flash", "Flashes it"], ["flip", "Switches it"]])], {
		take = func(g: Dictionary, _m: Dictionary, _f: String) -> void: var n: Dictionary = lab.now(g); n.lit = not n.get("lit", false) if g.p.mode == "flip" else true; n.off = lab.clock + 1.0,
		tick = func(g: Dictionary, _s: float) -> void: if g.p.mode == "flash" and lab.now(g).get("off", INF) <= lab.clock: lab.now(g).lit = false })
	put.call("speaker", "Speaker", "Show and do", "Plays the bytes as notes", { takes = true }, [], {
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.game.happened.emit("lab_sound", { gadget = g.id, bytes = m.bytes }) })
	put.call("sensor", "Sensor", "Sense", "Reads a real value from the room", both, [{ k = "what", name = "Reads", sort = "sensor", usual = "" }, choice("every", "Sends", 0, [[0, "On change"], [2, "Every 2 s"], [30, "Every 30 s"]])], {
		take = func(g: Dictionary, _m: Dictionary, _f: String) -> void: var v := lab.measure(g.p.what); if v: lab.emit(g, Bits.text(v)),
		tick = func(g: Dictionary, s: float) -> void:
			var n: Dictionary = lab.now(g)
			n.t = n.get("t", 0.0) + s
			if n.t < (g.p.every if g.p.every else 0.5): return
			n.t = 0.0
			var v := lab.measure(g.p.what)
			if not v or (not g.p.every and v == n.get("v", "")): return
			n.v = v
			lab.emit(g, Bits.text(v)) })
	var do_it := func(g: Dictionary, m: Dictionary, _f: String) -> void: lab.say(g, lab.do_in_room(g.p.what, Bits.read(m)))
	put.call("act", "Do something", "Show and do", "Works the room: machines and faults", { takes = true }, [{ k = "what", name = "Does", sort = "action", usual = "" }], { act = ["Do it", func(g: Dictionary) -> void: do_it.call(g, Bits.text("go"), "")], take = do_it })

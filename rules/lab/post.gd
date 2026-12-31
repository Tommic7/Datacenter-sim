class_name LabPost
## Lab gadgets that use the real machines: files travel over the player's own cables, packet by packet.

static func add_to(lab: LabPart) -> void:
	var mail: Traffic = lab.game.part("traffic").mail
	var at := func(k: String, name: String, nth := 0) -> Dictionary: return { k = k, name = name, sort = "machine", usual = "", nth = nth }
	var file := Gadgets.words("name", "File name", "message", 40)
	var wait_for := func(g: Dictionary, _s: float) -> void:
		var jobs: Array = lab.now(g).get("jobs", [])
		for j: Dictionary in jobs.duplicate():
			match j.state:
				"sending": lab.say(g, "Sending, %d%%" % roundi(mail.progress(j) * 100))
				"stalled": lab.say(g, "Stuck. " + j.why.get("text", ""))
				_:
					jobs.erase(j)
					lab.say(g, "Delivered" if j.state == "done" else "Failed. " + j.why.get("text", ""))
					if g.kind == "send" or j.state != "done": lab.emit(g, Bits.text("delivered" if j.state == "done" else "failed"))
	var begin := func(g: Dictionary, run: Callable) -> void:
		var jobs: Array = lab.now(g).get_or_add("jobs", [])
		if not lab.game.device(g.p.from) or not lab.game.device(g.p.to): return lab.say(g, "Choose two machines first")
		if g.p.from == g.p.to: return lab.say(g, "Choose two different machines")
		if jobs.size() > 20: return lab.say(g, "Too much to send")
		var j: Dictionary = run.call()
		if j: jobs.append(j)
	var fetch := func(g: Dictionary) -> void: begin.call(g, func() -> Dictionary: lab.now(g).asked = true; return mail.ask(g.p.from, g.p.to, g.p.name))

	lab.gadget("send", { name = "Send to machine", group = "Network", about = "Sends a real file along your cables", takes = true, sends = true, settings = [at.call("from", "From"), at.call("to", "To", 1), file], tick = wait_for,
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void: begin.call(g, func() -> Dictionary: return mail.send(g.p.from, g.p.to, m.bytes, g.p.name if g.p.name else "message", m.type)) })
	lab.gadget("ask", { name = "Fetch a file", group = "Network", about = "Asks another machine for a file by name", takes = true, sends = true, settings = [at.call("from", "Asks"), at.call("to", "Has the file", 1), file], tick = wait_for,
		act = ["Fetch", fetch], take = func(g: Dictionary, _m: Dictionary, _f: String) -> void: fetch.call(g) })
	lab.gadget("save", { name = "Save on machine", group = "Network", about = "Stores a message as a file", takes = true, settings = [at.call("at", "Machine"), file],
		take = func(g: Dictionary, m: Dictionary, _f: String) -> void:
			if not lab.game.device(g.p.at): return lab.say(g, "Choose a machine first")
			mail.put(g.p.at, g.p.name if g.p.name else "message", m.bytes, m.type)
			lab.say(g, "Saved %d bytes" % m.bytes.size()) })
	lab.gadget("inbox", { name = "File arrived", group = "Network", about = "Passes on every file a machine receives", sends = true, settings = [at.call("at", "Machine", 1)] })
	mail.told.connect(func(event: String, j: Dictionary, _p: Dictionary) -> void:
		if event != "done" or j.want: return
		for g: Dictionary in lab.data.things.values():
			var mine: bool = g.kind == "inbox" and g.p.at == j.to or g.kind == "ask" and lab.now(g).get("asked") and g.p.from == j.to and g.p.to == j.from
			var f := mail.find(j.to, j.name) if mine else {}
			lab.now(g).asked = false
			if f: lab.emit(g, { type = f.type if f.type in ["text", "picture", "tune"] else "text", bytes = f.bytes }))
	lab.gadget("tap", { name = "Packet tap", group = "Network", about = "Copies packets as they pass a machine or switch", sends = true, settings = [{ k = "at", name = "Listens at", sort = "machine", usual = "" }],
		tick = func(g: Dictionary, _s: float) -> void:
			var n := lab.now(g)
			var seen := {}
			for j: Dictionary in mail.jobs: for p: Dictionary in j.air:
				if p.leg >= p.path.size() or p.path[p.leg].node != g.p.at: continue
				var key := "%s/%s/%s" % [j.id, p.seq, p.leg]
				seen[key] = true
				if n.get("seen", {}).has(key): continue
				lab.emit(g, { type = "text", bytes = j.data.slice(p.seq * j.size, (p.seq + 1) * j.size) })
			n.seen = seen })

extends Test

func part(g: Game) -> RecoverPart: return g.part("recover")
func jobs() -> Array: return RecoverJobs.LIST.map(func(x: Dictionary) -> String: return x.id)
func clean(r: RecoverPart, j: String) -> void:
	for d in 4: for s: Array in r.job(j).disks[d].get("dust", []): for i in 20: r.wipe(j, d, Vector2(s[0], s[1]))
func boards(r: RecoverPart, j: String) -> void: for d in 4: if r.bench(j).disks[d].board == "burnt": ok(r.fit(j, d, r.model(j, d)).ok, "the right board is there")
func read_all(r: RecoverPart, j: String) -> void: for d in 4: r.read(j, d)
func put_right(r: RecoverPart, j: String) -> void:
	for p in 4: r.swap(j, p, r.bench(j).places.find(p))
func drop_old(r: RecoverPart, j: String) -> void: for d in 4: if r.job(j).disks[d].get("old", false): r.leave_out(j, d, true)

func test_every_job_can_be_done_and_needs_every_step() -> void:
	var r := part(new_game())
	var steps := { clean = clean, boards = boards, read = read_all, right = put_right, old = drop_old }
	for j: String in jobs():
		ok(not r.file(j).whole, j + " starts broken")
		for skip: String in ["", "clean", "boards", "read", "right", "old"]:
			r.again(j)
			var x := r.job(j)
			var needed: bool = { "": false, "clean": x.disks.any(func(d: Dictionary) -> bool: return d.has("dust")), "boards": x.disks.any(func(d: Dictionary) -> bool: return d.has("board")), "read": true, "right": x.has("at"), "old": x.has("other") }[skip]
			for s: String in steps: if s != skip: steps[s].call(r, j)
			same(r.file(j).whole, not needed, "%s without '%s'" % [j, skip])

func test_following_the_hints_solves_everything() -> void:
	var r := part(new_game())
	for j: String in jobs():
		for i in 30:
			var h := r.hint(j)
			if "give it back" in h: break
			if "board with" in h: boards(r, j)
			elif "dust" in h: clean(r, j)
			elif "not been read" in h: read_all(r, j)
			elif "years before" in h: drop_old(r, j)
			elif "another order" in h: put_right(r, j)
		ok(r.give_back(j).ok, j + " by the hints")

func test_a_missing_disk_is_worked_out_from_the_others() -> void:
	var r := part(new_game())
	same(r.file("wedding").blocks.count(""), 36, "nothing read, nothing there")
	r.read("wedding", 0)
	r.read("wedding", 2)
	same(r.file("wedding").blocks.count("worked"), 0, "two disks are not enough")
	r.read("wedding", 3)
	var f := r.file("wedding")
	same([f.blocks.count("read"), f.blocks.count("worked"), f.blocks.count("")], [27, 9, 0], "three are")
	same(r.pixels("wedding"), LostPictures.bytes("wedding"), "to the last pixel")
	ok(not r.read("wedding", 1).ok, "the dead one stays dead")

func test_dust_stops_the_arm_and_never_does_harm() -> void:
	var r := part(new_game())
	var got := r.read("bread", 0)
	ok(got.ok and got.rings != RecoverPart.ALL and "dust" in got.said, "reads up to the dust")
	ok(not r.wipe("bread", 0, Vector2(-0.6, -0.6)), "wiping beside it does nothing")
	clean(r, "bread")
	read_all(r, "bread")
	same(r.bench("bread").disks[0].read, RecoverPart.ALL, "all of it")
	same(r.words("bread").strip_edges(), r.job("bread").file, "the recipe")

func test_the_wrong_board_is_refused_and_breaks_nothing() -> void:
	var r := part(new_game())
	ok("rev B" in r.fit("boat", 2, "HX-40 rev B").why, "says what does not match")
	ok(not r.fit("boat", 1, "HX-40 rev C").ok, "no board helps a stuck motor")
	ok(not r.read("boat", 2).ok, "silent")
	ok(r.fit("boat", 2, "HX-40 rev C").ok and r.read("boat", 2).ok, "the right one works")

func test_an_old_disk_does_not_add_up() -> void:
	var r := part(new_game())
	read_all(r, "robot")
	same(r.odd("robot"), 12, "every ring")
	ok(not r.file("robot").whole, "it shows something, but not the drawing")
	r.leave_out("robot", 0, true)
	ok(not r.file("robot").whole, "leaving out a good one makes it no better")
	r.leave_out("robot", 0, false)
	r.leave_out("robot", 2, true)
	ok(r.file("robot").whole, "without the old one it is whole")
	ok(r.year("robot", 2) < r.year("robot", 0), "and its date gives it away")
	read_all(r, "letter")
	same(r.odd("letter"), 0, "the wrong order still adds up")

func test_giving_back_pays_once_and_tells_others() -> void:
	var g := new_game()
	var r := part(g)
	var heard := []
	g.happened.connect(func(what: String, i: Dictionary) -> void: if what == "recovered": heard.append(i.name))
	ok(not r.give_back("wedding").ok, "not yet")
	read_all(r, "wedding")
	var cash: float = g.money.data.cash
	ok(r.give_back("wedding").ok, "given back")
	same(g.money.data.cash, cash + 180, "paid")
	ok(not r.give_back("wedding").ok, "only once")
	same(heard, ["Rosa"], "told once")
	same(r.waiting().map(func(x: Dictionary) -> String: return x.id), ["bread", "boat", "letter"], "the next one comes")
	g.gear.buy("blank")
	r.read("bread", 1)
	g.undo()
	ok(r.done("wedding") and r.bench("bread").disks[1].read, "undo leaves this work alone")

func test_saved_halfway_and_damaged_saves() -> void:
	var g := new_game()
	var r := part(g)
	r.read("boat", 0)
	r.swap("boat", 0, 3)
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "opens")
	same(part(h).bench("boat"), r.bench("boat"), "as it was left")
	for hurt: Callable in [
		func(d: Dictionary) -> void: d.jobs.boat.places = [0, 0, 1, 2],
		func(d: Dictionary) -> void: d.jobs.boat.disks = [1],
		func(d: Dictionary) -> void: d.jobs.boat.disks[0].dust = [[NAN, 1.0, 1.0, 1.0]],
		func(d: Dictionary) -> void: d.jobs = { boat = 4, nonsense = {} },
	]:
		var s := g.state.duplicate(true)
		hurt.call(s.parts.recover)
		s.parts.recover.done = ["nonsense", 4, "bread"]
		same(h.from_text(JSON.stringify(JSON.from_native(s))), "", "opens all the same")
		same(part(h).data.done, ["bread"], "real jobs only")
		same(part(h).bench("boat").places, [0, 1, 2, 3], "the job starts afresh")

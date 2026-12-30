extends Test

const HERE := "test-real"

func boxed(own := {}) -> Game:
	var g := working(own)
	g.set_mode("sandbox")
	return g
func box(g: Game) -> SandboxPart: return g.part("sandbox")

func test_a_copy_never_touches_the_real_save() -> void:
	var real := working()
	real.gear.rename(first(real, "compute").id, "Anna")
	Store.write(real, HERE)
	var before := FileAccess.get_file_as_bytes(Store.path(HERE))
	var g := Game.new()
	same(box(g).open_copy(HERE), "", "opens")
	same(first(g, "compute").name, "Anna", "the same machines")
	ok(box(g).on() and g.unlocked("rules") and not g.rules.money, "free and unlocked")
	same(box(g).data.copy_of, HERE, "it knows where it came from")
	g.gear.remove(first(g, "compute").id)
	g.faults.start("grid")
	g.run_hours(60)
	Store.write(g, SandboxPart.SLOT + "-test")
	same(FileAccess.get_file_as_bytes(Store.path(HERE)), before, "not one byte changed")
	Store.remove(HERE)
	Store.remove(SandboxPart.SLOT + "-test")
	ok(box(g).open_copy("test-nothing") != "", "a save that is not there")

func test_rewind_takes_back_everything() -> void:
	var g := boxed()
	g.run_seconds(12)
	var hours: float = g.state.hours
	g.faults.start("feed", "p1:A")
	g.gear.remove(first(g, "switch").id)
	g.run_seconds(4)
	ok(box(g).rewind(5.0), "goes back")
	ok(g.state.hours < hours + 4.0, "the clock too")
	ok(not first(g, "switch").is_empty(), "the switch is back")
	ok(not g.faults.on("feed", "p1:A"), "before the fault")
	g.run_seconds(1)
	ok(g.network.online(first(g, "compute")), "and it runs on")
	g.gear.rename(first(g, "switch").id, "Anna")
	g.undo()
	ok(box(g).can_rewind() > 0.0, "an undo keeps the moments")
	while box(g).rewind(): pass
	same(box(g).can_rewind(), 0.0, "as far as it goes")

func test_no_rewind_in_the_real_game() -> void:
	var g := working()
	g.run_seconds(30)
	ok(not box(g).rewind(), "refused")
	ok(not box(g).bend("busy", 1.0).ok, "and no bending")

func test_a_minute_back_at_most() -> void:
	var g := boxed()
	g.run_seconds(200)
	near(box(g).can_rewind(), 62.0, "about a minute", 3.0)
	box(g).rewind(60.0)
	near(box(g).can_rewind(), 0.0, "all the way", 5.0)

func test_bent_laws() -> void:
	var g := boxed()
	var w := g.power.total()
	box(g).bend("busy", 9.0)
	same(g.rules.busy, 1.0, "as far as the slider goes")
	ok(g.power.total() > w, "machines work harder")
	box(g).bend("busy", 0.9)
	g.undo()
	same(g.rules.busy, 0.55, "one slide is one undo")
	box(g).bend("busy", 0.0)
	box(g).straighten()
	same(g.rules.busy, 0.55, "back to normal")
	ok(not box(g).bend("start_cash", 5.0).ok, "only laws")

func test_a_layout_as_text() -> void:
	var g := boxed()
	g.gear.rename(first(g, "switch").id, "Køler 🧊")
	var code := box(g).to_code()
	ok(code.length() < 20000, "short enough to send: %d" % code.length())
	var h := Game.new()
	same(box(h).from_code(" " + code.insert(50, "\r\n") + "\n"), "", "opens")
	same(first(h, "switch").name, "Køler 🧊", "the same room")
	ok(box(h).on(), "in the sandbox")
	var was := h.to_text()
	for bad in ["", "hello", "DE1.", "DE1.AAAA", "DE1.H4sIAAAAAAAAAwAAAAAAAAAAAA==", code.substr(0, 90), SandboxPart.CODE + Marshalls.raw_to_base64("{\"v\":1}".to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))]:
		ok(box(h).from_code(bad) != "", "refuses " + bad.left(12))
	same(h.to_text(), was, "and leaves the room alone")

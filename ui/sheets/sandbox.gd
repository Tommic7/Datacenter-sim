extends Sheet
## The sandbox: time, laws of nature, ways to break things, and layouts as text. Only in the dock while you play there.
const TOYS := preload("res://ui/toys.gd")
var box: SandboxPart:
	get: return game.part("sandbox")
var wild: WildPart:
	get: return game.part("wild")

func title() -> String: return "Sandbox"
func icon() -> String: return "sandbox"
func order() -> int: return 5
func in_dock() -> bool: return game.state.mode == "sandbox"
func _init() -> void: for v: String in ["room", "lab"]: TOYS.add_to(App.stage.views[v])

## Play on in a copy of the game that is open. The game itself stays as it is.
static func enter() -> void:
	App.save()
	var was := App.slot
	App.slot = "" # nothing is written until the copy is open
	var g := App.game
	var copy := ""
	if was: copy = g.part("sandbox").open_copy(was)
	else: g.state.parts.sandbox.copy_of = "game"; g.state.own_rules = {}; g.set_mode("sandbox")
	App.slot = was if copy else SandboxPart.SLOT if was else ""
	App.close_sheet()
	App.say(copy if copy else "This is a copy. Break anything you like: your own game is safe.")

static func leave() -> void:
	App.save()
	App.close_sheet()
	App.select("")
	App.open_slot("main")
	App.go("rack", { fit = true })
	App.say("Back in your own game.")

func fill(into: VBoxContainer) -> void:
	into.add_child(Kit.words("A copy of your own game. The real one is safe." if box.data.copy_of else "Everything is free here, and nothing can go really wrong."))
	if App.slot != "main": into.add_child(Kit.button("Back to my own game" if Store.exists("main") else "Start my own game", leave))
	_time(into)
	_break(into)
	_laws(into)
	into.add_child(_part("Share", Kit.flow([
		Kit.button("Copy this as a code", func() -> void: DisplayServer.clipboard_set(box.to_code()); App.say("The code is copied. Paste it to a friend.")),
		Kit.button("Open a copied code", func() -> void:
			var why := box.from_code(DisplayServer.clipboard_get())
			App.say(why if why else "Opened."))])))

func _part(name: String, c: Control) -> VBoxContainer: return Kit.column([Kit.label(name, 15, 600, true), c], 6)

func _time(into: VBoxContainer) -> void:
	var back := [5.0, 20.0, 60.0].map(func(s: float) -> Button:
		return Kit.button("%d s back" % s, func() -> void: if not box.rewind(s): App.say("There is nothing to go back to yet.")))
	back.append(Kit.button("One step", func() -> void: game.state.speed = 0.0; game.tick(); App.stage.now.redraw()))
	into.add_child(_part("Time", Kit.flow(back)))

func _break(into: VBoxContainer) -> void:
	var acts := [
		Kit.button("Shake the room", func() -> void:
			var r := wild.shake(0.6)
			App.did(r, "%d cable%s fell out." % [r.get("cables", 0), "" if r.get("cables") == 1 else "s"])),
		Kit.button("Pour water", _place.bind(func(at: Vector2, room: String) -> Dictionary: return wild.pour(at, 12.0, room), "Drag the water where you want it.")),
		Kit.toggle("Rain", wild.data.rain, func(yes: bool) -> void: App.did(wild.let_rain(yes)); _to_room()),
		Kit.button("Drop a magnet", _place.bind(func(at: Vector2, room: String) -> Dictionary: return wild.drop_magnet(at, 1.0, room), "Drag it near something with disks.")),
		Kit.button("Let a robot loose", _place.bind(func(at: Vector2, room: String) -> Dictionary: return wild.let_loose(at, room), "Tap it when you want to catch it.")),
		Kit.toggle("Everything at full load", game.rules.busy >= 1.0, func(yes: bool) -> void:
			if yes: box.bend("busy", 1.0)
			else: game.mark(); game.set_rule("busy", null)),
	]
	for f: String in game.power.feeds():
		acts.append(Kit.toggle("Cut %s" % game.part("auto").feed_name(f), game.faults.on("feed", f), func(yes: bool) -> void: game.mark(); (game.faults.start if yes else game.faults.stop).call("feed", f)))
	into.add_child(_part("Break things", Kit.flow(acts)))

func _to_room() -> void: if App.view != "room": App.go("room")
func _place(make: Callable, tip: String) -> void:
	var view: RoomView = App.stage.views.room
	var room := view.room()
	var at := Vector2(room.w * 0.5, room.h * 0.8)
	if App.view == "room": at = App.stage.to_mm(App.stage.free.get_center()) / 1000.0
	if App.did(make.call(at, room.id), tip): App.close_sheet(); _to_room()

func _laws(into: VBoxContainer) -> void:
	var kids := []
	for r: String in box.laws:
		var l: Dictionary = box.laws[r]
		kids.append(Kit.slider(l.label, game.rules[r], l.least, l.most, l.step, func(v: float) -> String: return "%s%s" % [String.num(v, 2), " g" if r == "gravity" else ""], func(v: float) -> void: App.did(box.bend(r, v))))
	if box.bent(): kids.append(Kit.button("Everything back to normal", box.straighten))
	into.add_child(_part("Laws of nature", Kit.column(kids, 10)))

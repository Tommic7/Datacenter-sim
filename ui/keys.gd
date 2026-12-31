class_name Keys
## Every keyboard shortcut in one list, so the game and the page that explains them never disagree.
## Another part adds one with Keys.add(KEY_G, "G", "Open the network", run). A letter works with any keyboard layout.

static var list: Array[Dictionary] = []

static func add(code: Key, name: String, text: String, run: Callable, ctrl := false) -> void:
	if not list: _own()
	list.append({ code = code, name = name, text = text, run = run, ctrl = ctrl })

static func all() -> Array[Dictionary]:
	if not list: _own()
	return list

static func pressed(e: InputEvent) -> bool:
	if not e is InputEventKey or not e.pressed: return false
	for k in all():
		if k.code != e.keycode or k.ctrl != e.is_command_or_control_pressed(): continue
		if e.echo and not k.get("again", false): return true
		k.run.call()
		return true
	if e.keycode >= KEY_1 and e.keycode <= KEY_9 and not e.is_command_or_control_pressed() and not e.echo:
		var items: Array = App.shell.dock_items()
		if e.keycode - KEY_1 < items.size(): App.shell.open(items[e.keycode - KEY_1]); return true
	return false

static func _own() -> void:
	var to := func(code: Key, name: String, text: String, run: Callable, more := {}) -> void: list.append({ code = code, name = name, text = text, run = run, ctrl = false }.merged(more, true))
	to.call(KEY_SPACE, "Space", "Stop or start time", func() -> void: speed(0.0 if App.game.state.speed > 0 else 1.0))
	to.call(KEY_PERIOD, ".", "Faster", func() -> void: speed(_other_speed(1)))
	to.call(KEY_COMMA, ",", "Slower", func() -> void: speed(_other_speed(-1)))
	to.call(KEY_Z, "Ctrl Z", "Undo", func() -> void: App.game.undo(), { ctrl = true, again = true })
	to.call(KEY_ESCAPE, "Esc", "Close what is open", func() -> void: App.close_sheet(); App.select(""))
	to.call(KEY_R, "R", "Front or rear of the rack", func() -> void: if App.view == "rack": App.stage.now.turn())
	to.call(KEY_TAB, "Tab", "The next rack", _next_rack)
	to.call(KEY_O, "O", "Switch the chosen machine on or off", func() -> void:
		var d := App.game.device(App.selected)
		if d and not App.game.gear.is_strip(d): App.did(App.game.power.switch_on(d.id, not d.on)))
	to.call(KEY_C, "C", "Connect its cables", func() -> void: if App.game.device(App.selected): App.did(App.game.gear.cable_up(App.selected)))
	to.call(KEY_B, "B", "Open the chosen machine on the workbench", func() -> void: if App.view == "rack" and App.game.kind(App.game.device(App.selected)).get("build"): App.stage.go("bench", { machine = App.selected }))
	to.call(KEY_L, "L", "Open or close its front cover", func() -> void:
		var d := App.game.device(App.stage.now.machine if App.view == "bench" else App.selected)
		if d and FrontArt.has_cover(App.game.front.now(d)): FrontArt.toggle(d.id))
	to.call(KEY_DELETE, "Delete", "Unplug the chosen cable, or all cables of a machine", _unplug)
	to.call(KEY_F, "F", "Show everything", func() -> void: App.stage.fit())
	to.call(KEY_EQUAL, "+", "Closer", func() -> void: App.stage.step_zoom(1.25), { again = true })
	to.call(KEY_MINUS, "-", "Further away", func() -> void: App.stage.step_zoom(0.8), { again = true })
	for a: Array in [[KEY_LEFT, Vector2.LEFT], [KEY_RIGHT, Vector2.RIGHT], [KEY_UP, Vector2.UP], [KEY_DOWN, Vector2.DOWN]]:
		to.call(a[0], "Arrows" if a[0] == KEY_LEFT else "", "Look around", func() -> void: App.stage.step(a[1]), { again = true })
	to.call(KEY_M, "M", "Sound on or off", func() -> void:
		Player.change("sound", 0.0 if Player.get_set("sound") else 0.7)
		App.say("Sound on" if Player.get_set("sound") else "Sound off"))
	to.call(KEY_F11, "F11", "Full screen", func() -> void: var w := App.get_window(); w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN)
	to.call(KEY_F1, "F1", "This list", func() -> void: App.open_sheet("" if App.sheet == "keys" else "keys"))

static func speed(s: float) -> void:
	App.game.state.speed = s
	App.shell._show_speed()

static func _other_speed(way: int) -> float:
	var all: Array = SandboxPart.SPEEDS if App.game.state.mode == "sandbox" else [0.0, 1.0, 3.0, 8.0]
	return all[clampi(all.find(float(App.game.state.speed)) + way, 0, all.size() - 1)]

static func _next_rack() -> void:
	var racks := App.game.racks()
	if racks.size() < 2 or App.view != "rack": return
	var view: RackView = App.stage.now
	view.go_to(racks[(racks.find(view.rack()) + 1) % racks.size()].id)

static func _unplug() -> void:
	if App.game.cable(App.selected): App.did(App.game.gear.unplug(App.selected)); App.select("")
	elif App.game.device(App.selected) and App.game.gear.cables_of(App.selected): App.did(App.game.gear.unplug_all(App.selected))

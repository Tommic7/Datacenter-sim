extends Sheet
## The player's rules: the list, and one page to make or change a rule. What a rule does is in rules/parts/auto.gd.

static var draft: Dictionary = {} ## the rule being made: { id, on, when, also, act, then, back }, or {}
static var choosing := "" ## while a list is open, what it is for: "when", "also 0", "act" or "then 0"
static var _group := ""
const WAITS := [0.0, 5.0, 10.0, 20.0, 30.0, 60.0, 120.0, 300.0, 600.0, 1800.0, 3600.0]

func title() -> String: return "Rules" if not draft else "Change a rule" if draft.get("id") else "Make a rule"
func icon() -> String: return "rules"
func order() -> int: return 60
var auto: AutoPart:
	get: return game.part("auto")

func _init() -> void:
	App.sheet_changed.connect(func() -> void: if App.sheet != "rules": draft = {}; choosing = "")
	App.game.restored.connect(func() -> void: if draft.get("id") and not auto.get_rule(draft.id): draft = {}; choosing = "")
	App.game.happened.connect(func(what: String, info: Dictionary) -> void:
		if what == "rule": App.say("Your rule %s." % (info.text[0].to_lower() + info.text.substr(1)), "Show", func() -> void: App.open_sheet("rules")))
	App.stage.views.rack.add_layer(_lamp_on_rack, 3, true)
	App.stage.views.room.add_layer(_lamps_in_room, 3, true)

## Open the page with a rule about this thing half made.
static func about(id: String) -> void:
	var g := App.game
	var d := g.device(id)
	var auto: AutoPart = g.part("auto")
	var k := "feed"
	var t := id
	if g.rack(id): k = "heat"
	elif d: k = "load" if g.gear.is_strip(d) else "down"
	else: t = g.power.feeds()[0] if g.power.feeds() else ""
	var act := { k = "light", t = d.rack } if k == "down" else { k = "off", t = AutoPart.SPARE }
	App.open_sheet("rules")
	draft = { when = { k = k, t = t, v = auto.senses[k].limit[0] if auto.senses[k].has("limit") else 0.0 }, also = [], act = act, then = [], back = true }
	App.selected_changed.emit()
static func edit(id: String) -> void:
	App.open_sheet("rules")
	draft = App.game.part("auto").get_rule(id).duplicate(true)
	App.selected_changed.emit()

func fill(into: VBoxContainer) -> void:
	var why := game.lock_reason("rules")
	if draft and not why:
		if choosing: _choose(into)
		else: _make(into)
		return
	if not auto.list():
		into.add_child(Kit.words("Decide once what should happen, and the room does it when you are not looking. For example: when a feed goes dead, switch off the machines nobody uses."))
	if why: into.add_child(Kit.words(why, false))
	for r: Dictionary in auto.list():
		var state := "Off" if not r.on else "What it names is gone. Change or delete it." if auto.missing(r) else "Happening now" if auto.happening(r.id) else "Watching"
		var on := Kit.button("On" if r.on else "Off", func() -> void: App.did(auto.turn(r.id, not r.on)), "Tint" if r.on else "")
		on.name = "Turn " + r.id
		on.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.pick(auto.tell(r), edit.bind(r.id)), Kit.label(state, 14, 500, true)], 2)), on]))
	if not why: into.add_child(Kit.button("Make a rule" if not auto.list() else "Make another", about.bind(""), "Main"))
	if auto.data.log:
		into.add_child(Kit.label("What they did", 15, 600, true))
		for x: Dictionary in auto.data.log.slice(0, 5):
			into.add_child(Kit.column([Kit.words(x.text + ".", false), Kit.label("Day %d, because %s" % [int(x.hours) / 24 + 1, x.why], 14, 450, true)], 0))
			(into.get_child(-1).get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _make(into: VBoxContainer) -> void:
	_when(into, "When", "when")
	for n in draft.also.size(): _when(into, "And", "also %d" % n)
	if draft.also.size() < AutoPart.ALSO: into.add_child(Kit.button("Only if something else is so too", func() -> void: draft.also.append(draft.when.duplicate()); _open("also %d" % (draft.also.size() - 1))))
	_then(into, "Then", "act")
	for n in draft.then.size(): _then(into, "After that", "then %d" % n)
	if draft.then.size() < AutoPart.STEPS: into.add_child(Kit.button("Add a step", func() -> void: draft.then.append({ after = 10.0, act = draft.act.duplicate(true) }); _open("then %d" % (draft.then.size() - 1))))
	var acts_all: Array = [draft.act] + draft.then.map(func(t: Dictionary) -> Dictionary: return t.act)
	if acts_all.any(func(a: Dictionary) -> bool: return auto.deeds[a.k].has("back")):
		into.add_child(Kit.toggle(auto.deeds[draft.act.k].get("back", "Put it back when it is over") if not draft.then else "Put everything back when it is over", draft.back, func(on: bool) -> void: draft.back = on; again()))
	var acts := [Kit.button("Save the rule", _save, "Main"), Kit.button("Cancel", _close)]
	if draft.get("id"): acts.append(Kit.button("Delete", func() -> void: auto.remove(draft.id); _close(); App.say("The rule is gone.", "Undo", game.undo)))
	into.add_child(Kit.flow(acts))

## The condition or deed that `choosing` or a line on the page is about.
func _slot(what: String) -> Dictionary:
	var n := int(what.get_slice(" ", 1))
	match what.get_slice(" ", 0):
		"also": return draft.also[n]
		"then": return draft.then[n].act
	return draft[what]
func _with_cross(c: Control, what: String) -> Control: # later lines can go again
	if not " " in what: return c
	var n := int(what.get_slice(" ", 1))
	var cross := Kit.button("", func() -> void: draft[what.get_slice(" ", 0)].remove_at(n); again(), "", "close")
	cross.name = "Remove " + what
	return Kit.row([Kit.stretch(c), cross], 6)

func _when(into: VBoxContainer, head: String, what: String) -> void:
	var w := _slot(what)
	var s: Dictionary = auto.senses[w.k]
	into.add_child(_part(head, _with_cross(Kit.pick(AutoPart.cap(auto.say_when(w)), _open.bind(what)), what)))
	if not s.has("limit"): return
	var unit: String = s.limit[4]
	var row := Kit.stepper("Limit", "%d%s" % [w.v, unit], func(by: int) -> void: w.v = clampf(w.v + by * s.limit[3], s.limit[1], s.limit[2]); again())
	into.add_child(row)
	if s.has("now"): into.add_child(Kit.words("Now it is %d%s." % [s.now.call(w.t), unit]))

func _then(into: VBoxContainer, head: String, what: String) -> void:
	var a := _slot(what)
	into.add_child(_part(head, _with_cross(Kit.pick(AutoPart.cap(auto.say_act(a)), _open.bind(what)), what)))
	if " " in what:
		var step: Dictionary = draft.then[int(what.get_slice(" ", 1))]
		into.add_child(Kit.stepper("Wait first", AutoPart.seconds(step.after), func(by: int) -> void:
			var at := WAITS.find(step.after) if step.after in WAITS else WAITS.bsearch(step.after)
			step.after = WAITS[clampi(at + by, 0, WAITS.size() - 1)]
			again()))
	if a.t is Array: into.add_child(_machines(a))
	if a.k == "off":
		var w := auto.saves(a.t)
		var n := auto.picked(a.t).size()
		if n: into.add_child(Kit.words("Right now that is %d machine%s and %s." % [n, "" if n == 1 else "s", PowerPart.text(w)]))
		elif a.t is String: into.add_child(Kit.words("Right now no machine is spare, so it would do nothing yet."))

func _part(name: String, c: Control) -> VBoxContainer: return Kit.column([Kit.label(name, 15, 600, true), c], 6)
func _open(what: String) -> void:
	choosing = what
	_group = (auto.senses if what.begins_with("when") or what.begins_with("also") else auto.deeds)[_slot(what).k].group
	again()
func _close() -> void:
	draft = {}
	choosing = ""
	again()
func _save() -> void:
	if App.did(auto.change(draft.id, draft) if draft.get("id") else auto.add(draft)): _close()

func _machines(a: Dictionary) -> HFlowContainer:
	return Kit.flow(auto.machines().map(func(d: Dictionary) -> Button:
		return Kit.toggle(d.name, d.id in a.t, func(on: bool) -> void:
			if on: a.t.append(d.id)
			else: a.t.erase(d.id)
			again())), 6)

## Every choice as the end of the sentence, one group at a time.
func _choose(into: VBoxContainer) -> void:
	var when := choosing.begins_with("when") or choosing.begins_with("also")
	var table: Dictionary = auto.senses if when else auto.deeds
	var groups := []
	for k: String in table: if table[k].group not in groups: groups.append(table[k].group)
	into.add_child(Kit.button("Back", func() -> void: choosing = ""; again(), "", "back"))
	into.add_child(Kit.choice(groups.map(func(g: String) -> Array: return [g, g]), _group, func(g: String) -> void: _group = g; again()))
	var now := _slot(choosing)
	for k: String in table:
		var q: Dictionary = table[k]
		if q.group != _group: continue
		var things: Array = q.all.call() if q.has("all") else [""]
		if q.get("many", false): things = ([AutoPart.SPARE] if q.get("spare", false) else []) + [now.t if now.t is Array else []]
		for t: Variant in things:
			var v: float = now.v if when and now.k == k else q.limit[0] if q.has("limit") else 0.0
			var text := AutoPart.cap(q.text.call(t, v) if when else q.text.call(t if t else [] if q.get("many", false) else t))
			into.add_child(Kit.pick(text, func() -> void:
				now.merge({ k = k, t = t.duplicate() if t is Array else t }, true)
				if when: now.v = v
				choosing = ""
				again(), "Tint" if now.k == k and typeof(now.t) == typeof(t) and now.t == t else ""))

# ---------- the light on a rack ----------

func _fitted(rack: String) -> bool: return auto.has_light(rack)
func _level(rack: String) -> float: return 0.0 if not auto.lit(rack) else 1.0 if Player.get_set("calm") else 0.35 + 0.65 * maxf(0.0, sin(Time.get_ticks_msec() * 0.005))
func _lamp(p: Pen, at: Vector2, r: float, rack: String) -> void:
	var on := _level(rack)
	p.circle(at, r * 1.35, Look.c.deep)
	p.lamp(at, r, Look.c.warn if on > 0 else Look.c.off, on)
func _lamp_on_rack(p: Pen) -> void:
	var id: String = App.stage.views.rack.rack().get("id", "")
	if not id or not _fitted(id): return
	_lamp(p, Vector2(Catalog.W / 2, -34), 9, id)
	if auto.lit(id): auto.seen(id)
func _lamps_in_room(p: Pen) -> void:
	for r: Dictionary in game.room.racks_in(App.stage.views.room.room().get("id", "")): if _fitted(r.id): _lamp(p, Vector2(r.x + RoomPart.RACK.x - 0.13, r.y + 0.13) * 1000, 40, r.id)

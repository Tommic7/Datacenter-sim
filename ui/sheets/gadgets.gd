extends Sheet
## What can be put on the floor of the Lab, and ready-made setups to start from.
var _group := "Ready-made"
var lab: LabPart:
	get: return game.part("lab")
func title() -> String: return "Add to the Lab"
func icon() -> String: return "plus"
func in_dock() -> bool: return false
func _init() -> void: App.sheet_changed.connect(func() -> void: if App.sheet != "gadgets": App.stage.remove_meta("lab_joins") if App.stage.has_meta("lab_joins") else null)

func fill(into: VBoxContainer) -> void:
	var joins: Dictionary = App.stage.get_meta("lab_joins", {})
	var groups := [] if joins else ["Ready-made"]
	for k: String in lab.gadgets: if lab.gadgets[k].group not in groups and (not joins or lab.gadgets[k].takes): groups.append(lab.gadgets[k].group)
	if _group not in groups: _group = groups[0]
	if joins and not joins.has("seen"): joins.seen = true; _group = "Show and do" # most wires end there
	into.add_child(Kit.choice(groups.map(func(g: String) -> Array: return [g, g]), _group, func(g: String) -> void: _group = g; again()))
	if _group == "Ready-made":
		for e: String in lab.EXAMPLES: _row(into, lab.EXAMPLES[e].name, lab.EXAMPLES[e].about, _example.bind(e))
		if lab.data.things: into.add_child(Kit.button("Clear the Lab", func() -> void: lab.clear(); App.say("The Lab is empty.", "Undo", game.undo)))
		return
	for k: String in lab.gadgets:
		var g: Dictionary = lab.gadgets[k]
		if g.group == _group and (not joins or g.takes): _row(into, g.name, g.about, _add.bind(k))

func _row(into: VBoxContainer, name: String, about: String, run: Callable) -> void:
	var b := Kit.button("Add", run, "Tint")
	b.name = "Add " + name.validate_node_name()
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(name, 17, 600), Kit.words(about)], 2)), b], 14))

func _add(kind: String) -> void:
	var view: LabView = App.stage.views.lab
	var joins: Dictionary = App.stage.get_meta("lab_joins", {})
	var did := lab.add(kind, joins.at if joins else view.free_place(), {}, view.room().get("id", ""))
	if not App.did(did): return
	if joins: lab.wire(joins.a, did.thing)
	App.close_sheet()
	App.select(did.thing)

func _example(e: String) -> void:
	var view: LabView = App.stage.views.lab
	if lab.data.things: App.say("The old setup made room.", "Undo", game.undo)
	var ids := lab.example(e, view.room().get("id", ""), true)
	App.close_sheet()
	App.stage.fit()
	for id: String in ids: if lab.gadgets[lab.thing(id).kind].has("act"): lab.act(id); return

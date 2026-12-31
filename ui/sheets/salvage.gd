extends Sheet
## Old machines that do not work: to buy, to mend, to sell or to keep.
func title() -> String: return "Old machines"
func icon() -> String: return "M4 7h16v10H4zM4 12h7l1.5-2 2 4 1.5-2h4M7 17v2M17 17v2"
func order() -> int: return 55

func fill(into: VBoxContainer) -> void:
	var s: SalvagePart = game.part("salvage")
	var mine := s.waiting()
	if mine:
		into.add_child(Kit.label("Yours to mend", 17, 650))
		for d: Dictionary in mine: into.add_child(Kit.column([Preview.new(d.id, 70), Kit.row([Kit.stretch(Kit.label(d.name, 16, 600)), _to_bench(d.id, mine)], 12)], 2))
	var why := game.lock_reason("salvage")
	into.add_child(Kit.label("For sale", 17, 650))
	into.add_child(Kit.words(why if why else "Broken, and cheap for that reason. Two of the same model can always be made into one that works." if s.offers().size() > 1 else "Broken, and cheap for that reason."))
	for i: int in s.data.pile.size():
		var o: Dictionary = s.data.pile[i]
		if o.get("gone", false): continue
		var buy := Kit.button(MoneyPart.euro(o.price) if game.rules.money else "Take", func() -> void: _buy(i), "Tint")
		buy.name = "Buy old %d" % (i + 1)
		buy.disabled = why != "" or game.money.cannot(o.price) != ""
		buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		buy.custom_minimum_size.x = 84
		into.add_child(Kit.column([Preview.new("old/%d" % i, 70), Kit.row([Kit.stretch(Kit.column([Kit.label(o.name, 16, 600), Kit.words(s.symptom(o))], 0)), buy], 12)], 2))
	into.add_child(Kit.button("Look for others", func() -> void: App.did(s.next_pile())))
	if s.data.sold: into.add_child(Kit.fact("%d sold, in all" % s.data.sold, "%s %s" % [MoneyPart.euro(absi(s.data.profit)), "earned" if s.data.profit >= 0 else "lost"]))
	if s.data.kept:
		into.add_child(Kit.label("Your collection", 17, 650))
		for id: String in s.data.kept:
			var back := Kit.button("Use it", func() -> void: if App.did(s.take_back(id), "It is on the trolley."): App.go("rack"))
			into.add_child(Kit.column([Preview.new("kept/" + id, 70), Kit.row([Kit.stretch(Kit.label(s.data.kept[id].name, 16, 600)), back], 12)], 2))

func _buy(i: int) -> void:
	var r: Dictionary = game.part("salvage").buy(i)
	if App.did(r): App.say("It is on the trolley.", "To the workbench", func() -> void: App.stage.go("bench", { machine = r.device, fit = true }))

## Two of the same model go on the workbench together.
func _to_bench(id: String, mine: Array) -> Button:
	var twin: Array = mine.filter(func(d: Dictionary) -> bool: return d.id != id and d.old.model == game.device(id).old.model)
	var b := Kit.button("Mend", func() -> void:
		App.close_sheet()
		App.stage.go("bench", { machine = id, beside = twin[0].id if twin else "", fit = true }), "Main")
	b.name = "Mend " + game.device(id).name
	return b

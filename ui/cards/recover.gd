extends CardPart
## The cards in the view where lost data is recovered: one for the file, one for each disk.
func order() -> int: return 5
func part() -> RecoverPart: return game.part("recover")
func view() -> RecoverView: return App.stage.views.recover

func title(id: String) -> String:
	if id == "lost-file": return "%s, %s" % [part().job(view().job).who, part().job(view().job).what]
	return "The disk in place %d" % (view().place(id.right(1).to_int()) + 1) if id.begins_with("lost-disk") else ""

func fill(into: VBoxContainer, id: String) -> void:
	if id == "lost-file": _file(into, view().job)
	elif id.begins_with("lost-disk"): _disk(into, view().job, id.right(1).to_int())

func _file(into: VBoxContainer, j: String) -> void:
	var x := part().job(j)
	if part().done(j):
		into.add_child(Kit.words("“%s”" % x.thanks, false))
		return
	into.add_child(Kit.words("“%s”" % x.says, false))
	var f := part().file(j)
	var here: int = RecoverPart.BLOCKS - f.blocks.count("")
	if here: into.add_child(Kit.fact("On the screen", "%d of %d pieces" % [here, RecoverPart.BLOCKS]))
	if f.blocks.count("worked"): into.add_child(Kit.fact("Worked out from the other disks", str(f.blocks.count("worked"))))
	if part().odd(j): into.add_child(Kit.words("The disks do not agree with each other.", false))
	if f.whole: into.add_child(Kit.button("Give it back", func() -> void:
		var r := part().give_back(j)
		App.did(r, "%s paid you %s." % [x.who, MoneyPart.euro(x.pay)] if game.rules.money else ""), "Main"))
	else:
		var more := range(4).any(func(d: int) -> bool: return _to_read(j, d))
		if more: into.add_child(Kit.button("Read the disks", view().read_all, "Main"))
		into.add_child(Kit.button("What could I try?", func() -> void: App.say(part().hint(j))))

## Is there anything on this disk that reading now would give?
func _to_read(j: String, d: int) -> bool: return not part().stuck(j, d) and part().bench(j).disks[d].read != RecoverPart.ALL & ~part().scratched(j, d) & ~part().dusty(j, d)

func _disk(into: VBoxContainer, j: String, d: int) -> void:
	var b: Dictionary = part().bench(j).disks[d]
	into.add_child(Kit.fact("Model", part().model(j, d)))
	var stuck := part().stuck(j, d)
	if stuck:
		into.add_child(Kit.words(stuck, false))
		return
	if b.read: # a disk tells its date only when it has been read
		into.add_child(Kit.fact("Last written", str(part().year(j, d))))
		into.add_child(Kit.fact("Read", "%d of %d rings" % [range(RecoverPart.ROWS).filter(func(r: int) -> bool: return b.read >> r & 1).size(), RecoverPart.ROWS]))
	if part().dusty(j, d): into.add_child(Kit.words("Dust on the plate stops the arm. Wipe it away with your finger.", false))
	elif part().scratched(j, d): into.add_child(Kit.words("Some rings are scratched. They can only come from the other disks."))
	if part().done(j): return
	var acts := []
	if _to_read(j, d): acts.append(Kit.button("Read it", func() -> void: view().read(d), "Main"))
	if b.read: acts.append(Kit.button("Use it again" if b.out else "Leave it out", func() -> void: part().leave_out(j, d, not b.out)))
	if acts: into.add_child(Kit.flow(acts))

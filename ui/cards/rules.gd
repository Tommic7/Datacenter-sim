extends CardPart
## The rules about whatever is selected.
const RULES := preload("res://ui/sheets/rules.gd")
func order() -> int: return 80

func fill(into: VBoxContainer, id: String) -> void:
	var auto: AutoPart = game.part("auto")
	var d := game.device(id)
	if not game.rack(id) and not (d and d.rack and (game.gear.is_strip(d) or game.kind(d).max > 0)): return
	if d and auto.holds(id): into.add_child(Kit.words("One of your rules keeps this switched off for now.", false))
	for r: Dictionary in auto.about(id): into.add_child(Kit.pick(auto.tell(r), RULES.edit.bind(r.id)))
	if game.unlocked("rules"): into.add_child(Kit.button("Make a rule for this", RULES.about.bind(id)))

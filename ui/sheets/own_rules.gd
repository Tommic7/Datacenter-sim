extends Sheet
func title() -> String: return "Your own rules"
func in_dock() -> bool: return false
func fill(into: VBoxContainer) -> void:
	var own: OwnRulesPart = game.part("ownrules")
	into.add_child(Kit.words("They sit on top of %s and belong to this game." % Modes.LIST[game.state.mode].name))
	var group := ""
	var all := own.offered()
	var groups := all.map(func(r: Dictionary) -> String: return r.group)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return groups.find(a.group) < groups.find(b.group))
	for r: Dictionary in all:
		if r.group != group:
			group = r.group
			into.add_child(Kit.label(group, 19, 650))
		var set := func(v: Variant) -> void: App.did(own.choose(r.rule, v))
		if r.options: into.add_child(Kit.column([Kit.label(r.name, 16, 550), Kit.choice(r.options, r.now, set)], 6))
		else: into.add_child(Kit.toggle(r.name, r.now, set))
		if r.about: into.add_child(Kit.words(r.about))
	if game.state.own_rules: into.add_child(Kit.button("All as usual again", func() -> void: own.reset()))

extends CardPart
## The card beside a close-up, and the way to it from the card of a machine.
func order() -> int: return 60
func title(id: String) -> String: return ThingArt.title(id.trim_prefix("look/")) if id.begins_with("look/") else ""

func fill(into: VBoxContainer, id: String) -> void:
	if not id.begins_with("look/"):
		if game.device(id) and not game.gear.is_strip(game.device(id)): into.add_child(Kit.button("Look closer", func() -> void: App.look_at(id), "", "look"))
		return
	var view: CloseupView = App.stage.views.closeup
	var look := id.trim_prefix("look/")
	var ways := ThingArt.sides(look)
	if ways.size() > 1: into.add_child(Kit.choice(ways, view.side, view.turn_to))
	var k := ThingArt.kind(look)
	var s := ThingArt.sort(look)
	var about: String = k.get("about", s.get("about", ""))
	if about: into.add_child(Kit.words(about))
	if view.side == "parts": into.add_child(Kit.words("Tap a part to look at it."))
	var acts := [Kit.button("Back to %s" % view.before() if view.before() else "Back", view.back, "", "back")]
	if k and not ThingArt.device(look) and k.shop and not k.fixed:
		var buy := Kit.button("Buy for %s" % MoneyPart.euro(k.price) if game.rules.money else "Take it", func() -> void:
			if App.did(game.gear.buy(k.kind), "%s is on the trolley." % k.name): App.go("rack"), "Main")
		var why := game.lock_reason(k.lock) if k.lock else ""
		buy.disabled = why != "" or game.money.cannot(k.price) != ""
		if why: into.add_child(Kit.words(why))
		acts.append(buy)
	into.add_child(Kit.flow(acts))
	for f: Array in _facts(look, k, s): into.add_child(Kit.fact(f[0], f[1]))

func _facts(look: String, k: Dictionary, s: Dictionary) -> Array:
	var out := []
	if k:
		out.append(["Height", "%d unit%s" % [k.u, "" if k.u == 1 else "s"]])
		out.append(["Weight", "%s kg" % str(snappedf(k.kg, 0.1))])
		if k.max: out.append(["Power", "%s to %s" % [PowerPart.text(k.idle), PowerPart.text(k.max)]])
		if k.gives.get("compute"): out.append(["Cores", str(k.gives.compute)])
		if k.gives.get("storage"): out.append(["Storage", "%d TB" % k.gives.storage])
		if k.gives.get("graphics"): out.append(["Graphics", str(k.gives.graphics)])
		return out
	if s:
		if s.get("cores"): out.append(["Cores", str(s.cores)]); out.append(["Speed", str(s.speed)])
		if s.get("feeds"): out.append(["Enough for", "%d cores" % s.feeds])
		if s.get("tb"): out.append(["Storage", "%d TB" % s.tb])
		if s.get("graphics"): out.append(["Graphics", str(s.graphics)])
		if s.max: out.append(["Power", "%s to %s" % [PowerPart.text(s.idle), PowerPart.text(s.max)]])
		if game.rules.money: out.append(["Price", MoneyPart.euro(s.price)])
	return out

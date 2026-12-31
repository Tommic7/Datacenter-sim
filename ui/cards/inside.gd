extends CardPart
## How warm the chips of a running server are.
func order() -> int: return 12
func fill(into: VBoxContainer, id: String) -> void:
	var d := game.device(id)
	if not d.get("parts") or not game.power.running(d): return
	var hot := game.inside.hottest(d)
	if not hot: return
	var slow := game.inside.slowed(d)
	into.add_child(Kit.fact("Hottest chip", "%d °C" % roundi(hot.degrees), Look.c.warn_ink if slow else Look.c.ink))
	if slow: into.add_child(Kit.words("It is too hot, so it works at %d%%. A better cooler on the workbench helps." % roundi(game.inside.pace(d) * 100), false))

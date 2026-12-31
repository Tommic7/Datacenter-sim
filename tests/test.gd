class_name Test extends RefCounted
## What a test file extends.

var wrong: Array[String] = []
var checks := 0

func ok(fine: Variant, what: String) -> void:
	checks += 1
	if not fine: wrong.append(what)
func same(got: Variant, wanted: Variant, what: String) -> void:
	ok(typeof(got) == typeof(wanted) and got == wanted, "%s: got %s, wanted %s" % [what, got, wanted])
func near(got: float, wanted: float, what: String, by := 0.01) -> void:
	ok(absf(got - wanted) <= by, "%s: got %s, wanted %s" % [what, got, wanted])

## A new game in a server room with one rack and the first machines. Nothing is locked and nobody calls, unless `own` says so.
const PLAIN := { place = "room", start_cash = 24000.0, locks = false, customers = false }
func new_game(own := {}) -> Game: return Game.new().start("realistic", true, PLAIN.merged(own, true))
## The first machine of a kind.
func first(g: Game, kind: String) -> Dictionary:
	for d: Dictionary in g.devices(): if d.kind == kind: return d
	return {}
## Everything mounted, cabled and switched on.
func working(own := {}) -> Game:
	var g := new_game(own)
	for kind in ["switch", "compute"]:
		var id: String = first(g, kind).id
		g.gear.mount(id, g.racks()[0].id)
		g.gear.cable_up(id)
		g.power.switch_on(id, true)
	g.run_seconds(6)
	return g

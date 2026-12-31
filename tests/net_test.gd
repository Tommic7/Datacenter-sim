class_name NetTest extends Test
## Helpers for tests about the network.

func yes(r: Dictionary, what := "") -> Dictionary:
	ok(r.ok, "%s: %s" % [what if what else "should work", r.why])
	return r
func add(g: Game, kind: String) -> Dictionary: ## mounted, cabled and running
	var d := g.gear.add(kind)
	if kind == "ap": g.part("wireless").hang(d.id)
	else: yes(g.gear.mount(d.id, g.racks()[0].id), kind + " mounts")
	yes(g.gear.cable_up(d.id), kind + " cables up")
	if kind not in ["ap", "line2"]:
		yes(g.power.switch_on(d.id, true), kind + " starts")
		g.run_seconds(6)
	return d
func base(own := {}) -> Array: ## [game, switch, server]
	var g := working({ money = false, locks = false, place = "room" }.merged(own, true))
	_g = g
	g.room.get_room().amps = 60.0
	return [g, first(g, "switch"), first(g, "compute")]
func full(own := {}) -> Dictionary:
	var b := base(own)
	var g: Game = b[0]
	return { g = g, net = g.network, sw = b[1], a = b[2], b = add(g, "compute"), poe = add(g, "poe"), r = add(g, "router"), ap = add(g, "ap") }
func why(g: Game, from: String, to := "internet") -> String:
	var r := g.network.ping(from, to)
	return "ok" if r.ok else r.why.code
func plug(g: Game, ref: String) -> String: return g.gear.owner(g.gear.far_end(ref)).get("id", "")
## A port by its place on the front: p3 the third copper one, up1 the first for fibre, eth1 the first of a server.
var _g: Game
func at(d: Dictionary, name: String) -> String:
	var type := "sfp" if name.begins_with("up") else "rj45"
	return _g.network.ports(d).filter(func(r: String) -> bool: return _g.gear.port(r).type == type)[name.to_int() - 1]

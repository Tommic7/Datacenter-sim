extends SceneTree
func _initialize() -> void:
	var g := Game.new().start("realistic", true, { place = "closet", start_cash = 9500.0 })
	for k in ["compute","storage","firewall-1","compute"]:
		var got := g.gear.buy(k); print(k, got)
		print(g.gear.mount(got.device, g.racks()[0].id)); g.gear.cable_up(got.device); g.power.switch_on(got.device, true); g.run_seconds(10)
		for d: Dictionary in g.devices(): print("   ", d.name, " on ", d.on, " ", g.power.condition(d), " psu ", g.gear.refs(d,"power").map(func(r): return g.gear.far_end(r)))
	quit()

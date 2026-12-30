extends Test
func test_table() -> void:
	ok(true,"")
	for place in ["closet","room"]:
		for n in ([1,2,3,4,5,6] if place=="closet" else [1,4,8,12,16,20]):
			var g := new_game({place=place, money=false})
			var r: String = g.racks()[0].id
			for d in g.gear.loose(): g.gear.remove(d.id)
			for i in n:
				var d := g.gear.add("compute", {rack=r, slot=i+1, on=true})
				g.gear.cable_up(d.id)
			g.run_seconds(1200)
			var run := g.devices().filter(func(d): return d.kind=="compute" and g.power.running(d)).size()
			print(place," ",n," W ",roundi(g.power.total())," room %.1f"%g.air.room()," bottom %.1f top %.1f"%[g.air.rack(r).bottom,g.air.rack(r).top]," running ",run," trips ",g.power.data.tripped.size()," forecast ",g.power.forecast(r).seconds, g.alerts.list().map(func(a): return a.title).slice(0,3))

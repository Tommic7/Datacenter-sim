extends Test

func wet_room(n := 6, own := {}) -> Game:
	var g := working({ money = false }.merged(own))
	for i in n:
		var d := g.gear.add("compute", { rack = g.racks()[0].id, slot = 3 + i, on = true })
		g.gear.cable_up(d.id)
	return g

func place(g: Game) -> String: return g.room.rooms()[0].id

func test_a_cooling_door_takes_heat_out_of_the_room() -> void:
	var g := wet_room()
	var r: String = g.racks()[0].id
	ok(not g.water.add_hoses(r).ok, "hoses need a cooling unit first")
	ok(g.water.buy_unit(place(g)).ok, "a cooling unit")
	same(g.water.units_in(place(g)).size(), 1, "it stands in the room")
	ok(not g.water.add_door(r).ok, "a door needs hoses first")
	ok(g.water.add_hoses(r).ok, "hoses")
	near(g.water.takes(r), 0.0, "hoses alone take nothing from the air")
	ok(g.water.add_door(r).ok, "a door")
	g.run_seconds(120)
	ok(g.water.takes(r) > g.power.rack_watts(r) * 0.6, "most of the heat goes into the water: %.0f of %.0f" % [g.water.takes(r), g.power.rack_watts(r)])
	near(g.water.degrees(place(g)), 25.0, "the unit keeps up", 1.0)

func test_a_door_cools_a_room_without_air_handler() -> void:
	var dry := wet_room(5)
	dry.room.rooms()[0].coolers.clear()
	dry.touch("room")
	dry.run_seconds(900)
	var g := wet_room(5)
	g.room.rooms()[0].coolers.clear()
	g.water.buy_unit(place(g))
	g.water.add_hoses(g.racks()[0].id)
	g.water.add_door(g.racks()[0].id)
	g.run_seconds(900)
	ok(g.air.room() < dry.air.room() - 3.0, "%.1f, dry %.1f" % [g.air.room(), dry.air.room()])

func test_warm_water_costs_less_and_does_not_cool_air() -> void:
	var g := wet_room()
	g.water.buy_unit(place(g))
	var r: String = g.racks()[0].id
	g.water.add_hoses(r)
	g.water.add_door(r)
	g.water.set_target(place(g), 18.0)
	g.run_seconds(400)
	var cold := g.supply.cooling(place(g))
	near(g.water.degrees(place(g)), 18.0, "cold water", 1.0)
	g.water.set_target(place(g), 25.0)
	g.run_seconds(400)
	ok(g.supply.cooling(place(g)) < cold - 0.05, "milder water costs less to cool")
	g.water.set_target(place(g), 38.0)
	g.run_seconds(1500)
	ok(g.water.takes(r) < g.power.rack_watts(r) * 0.3, "warm water takes nothing from the air")

func test_water_that_stands_still_does_nothing() -> void:
	var g := wet_room()
	g.water.buy_unit(place(g))
	var r: String = g.racks()[0].id
	g.water.add_hoses(r)
	g.water.add_door(r)
	var u: String = g.water.units_in(place(g))[0].id
	ok(g.water.supply(first(g, "compute")).on, "water flows")
	g.water.switch_unit(u, false)
	ok(not g.water.supply(first(g, "compute")).on, "switched off")
	near(g.water.takes(r), 0.0, "takes nothing")
	ok(g.alerts.list().any(func(a: Dictionary) -> bool: return a.id.begins_with("still")), "and it is told")

func bath(g: Game, n := 6) -> String:
	g.water.buy_unit(place(g))
	var at := g.room.free_spot()
	var r := g.water.buy_bath(at, place(g))
	ok(r.ok, "a bath: " + r.why)
	for i in n:
		var d := g.gear.add("compute", { rack = r.rack, slot = 2 + i, on = true })
		g.gear.cable_up(d.id)
	return r.rack

func test_machines_in_a_bath_are_silent_and_leave_the_air_alone() -> void:
	var g := working({ money = false })
	var b := bath(g)
	g.run_seconds(900)
	var d: Dictionary = g.gear.in_rack(b).filter(func(x: Dictionary) -> bool: return x.kind == "compute")[0]
	ok(g.power.running(d), "it works under liquid")
	near(g.water.takes(b), g.power.rack_watts(b), "all its heat goes into the liquid", 0.5)
	near((g.part("noise") as NoisePart).fans(d), 0.0, "no fans")
	ok(g.air.temp(d) > 25.0 and g.air.temp(d) < 45.0, "at %.1f degrees" % g.air.temp(d))
	ok(g.air.fans(d.id) < 1.0, "it uses a little less")

func test_a_bath_without_water_warms_slowly_and_comes_back() -> void:
	var g := working({ money = false })
	var b := bath(g, 10)
	g.run_seconds(200)
	var was := g.water.fluid(b)
	g.water.switch_unit(g.water.units_in(place(g))[0].id, false)
	g.run_seconds(60)
	ok(g.water.fluid(b) > was + 0.2 and g.water.fluid(b) < was + 15, "the liquid buys time: %.1f, was %.1f" % [g.water.fluid(b), was])
	var d: Dictionary = g.gear.in_rack(b).filter(func(x: Dictionary) -> bool: return x.kind == "compute")[0]
	for i in 100:
		if g.power.trouble(d) == "heat": break
		g.run_seconds(60)
	same(g.power.trouble(d), "heat", "in the end it is too hot")
	ok(g.water.fluid(b) > 60, "the liquid is hot")
	g.water.switch_unit(g.water.units_in(place(g))[0].id, true)
	g.run_seconds(1500)
	ok(g.power.running(d), "and it starts again by itself")

func test_spinning_disks_stay_dry() -> void:
	var g := working({ money = false })
	var b := bath(g, 0)
	var kind := ""
	for k: Dictionary in g.catalog.all(): if k.build and "big" in k.build.parts.values(): kind = k.kind
	var d := g.gear.add(kind, {})
	ok(not g.gear.mount(d.id, b).ok, "%s has hard disks" % kind)
	ok(g.gear.mount(g.gear.add("compute", {}).id, b).ok, "flash disks may")

func test_undo_and_save_keep_the_water() -> void:
	var g := wet_room()
	g.water.buy_unit(place(g))
	var r: String = g.racks()[0].id
	g.water.add_hoses(r)
	g.water.add_door(r)
	g.run_seconds(200)
	var t := g.water.degrees(place(g))
	g.undo()
	ok(not g.water.data.doors.has(r) and g.water.data.hoses.has(r), "the door is gone, the hoses stay")
	near(g.water.degrees(place(g)), t, "the water is as warm as it was")
	var h := Game.new()
	same(h.from_text(g.to_text()), "", "reads its save")
	ok(h.water.data.hoses.has(r) and h.water.units_in(place(h)).size() == 1, "kept")

func test_a_unit_takes_floor() -> void:
	var g := wet_room(0)
	g.water.buy_unit(place(g))
	var u: Dictionary = g.water.units_in(place(g))[0]
	ok(not g.room.is_free(g.water.box(u)), "nothing else fits there")
	var spot := g.room.free_spot()
	ok(g.water.move_unit(u.id, spot).ok, "it can move")
	near(u.x, spot.x, "moved")
	ok(g.water.sell_unit(u.id).ok, "and be sold")
	ok(g.room.is_free(Rect2(spot, Vector2(0.8, 1.2))), "the floor is free again")

func test_homes_pay_more_for_warm_water() -> void:
	var g := wet_room()
	g.green.place(place(g)).homes = 1
	var dry := g.green.heat_worth(place(g))
	g.water.buy_unit(place(g))
	var b := g.water.buy_bath(g.room.free_spot(), place(g))
	ok(b.ok, "bath")
	for i in 5: g.gear.cable_up(g.gear.add("compute", { rack = b.rack, slot = i, on = true }).id)
	g.water.set_target(place(g), 38.0)
	g.run_seconds(1500)
	ok(g.green.heat_worth(place(g)) > dry + 0.1, "%.2f, was %.2f" % [g.green.heat_worth(place(g)), dry])

# ---------- fan curves ----------

func test_the_factory_curve_changes_nothing() -> void:
	var g := wet_room(2)
	g.run_seconds(200)
	var d := first(g, "compute")
	near(g.air.temp(d), g.air.inlet(d), "as warm as its air", 0.3)
	near(g.air.fans(d.id), 1.0, "and no extra power", 0.02)

func test_slow_fans_are_quiet_and_warm() -> void:
	var g := wet_room(2)
	g.run_seconds(100)
	var d := first(g, "compute")
	var noise: NoisePart = g.part("noise")
	var loud := noise.fans(d)
	ok(g.air.set_curve([d.id], [0.15, 0.15, 0.15, 0.15]).ok, "nearly off")
	g.run_seconds(100)
	ok(noise.fans(d) < loud, "quieter")
	ok(g.air.temp(d) > g.air.inlet(d) + 5, "and warm: %.1f" % g.air.temp(d))
	g.air.set_curve([d.id], [1.0, 1.0, 1.0, 1.0])
	g.run_seconds(100)
	ok(g.air.temp(d) < g.air.inlet(d), "full speed is cooler")
	ok(g.air.fans(d.id) > 1.08, "but costs power")
	near(g.air.airflow(d), 1.0, "all the air it can move")
	g.undo()
	near(g.air.curve(d.id)[0], 0.15, "undo goes back one step")
	ok(not g.air.set_curve([d.id], [2.0, 0.0]).ok, "nonsense is refused")

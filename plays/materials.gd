extends Play
## Pictures of the materials: every look, up close, and with each switch off.

func set_all(on: bool) -> void:
	for s: String in ["shading", "textures", "roughness"]: Player.change(s, on)

func colours(r: Rect2i) -> Dictionary:
	await RenderingServer.frame_post_draw
	var i := tree.root.get_texture().get_image()
	var out := {}
	for y in r.size.y: for x in r.size.x: out[i.get_pixel(r.position.x + x, r.position.y + y)] = true
	return out

func close_up(kind: String) -> void:
	var v := App.stage.now
	var d: Dictionary = App.game.devices().filter(func(d: Dictionary) -> bool: return d.kind == kind)[0]
	var r := v.place_of(d.id)
	App.stage.look_at_box(Rect2(r.position, Vector2(210, 100)), false)

func run() -> void:
	var g := App.game
	g.money.data.cash = 90000.0
	var slot := 3
	for kind: String in ["compute", "storage", "gpu", "ups"]:
		if not g.catalog.kinds.has(kind) if "kinds" in g.catalog else false: continue
		var got: Dictionary = g.gear.buy(kind)
		if got.get("device"): g.gear.mount(got.device if got.device is String else got.device.id, g.racks()[0].id)
	for d: Dictionary in g.gear.loose(): g.gear.mount(d.id, g.racks()[0].id)
	g.touch("test")
	await wait(1.2)
	for look: String in Look.LOOKS:
		Player.change("look", look)
		App.stage.now.turn("front", true)
		App.stage.fit(false)
		await wait(0.3)
		await shot("m-%s" % look)
		App.stage.now.turn("rear", true)
		close_up("compute")
		await wait(0.2)
		await shot("m-%s-close" % look)
		if look in ["metal", "cosy"]:
			App.go("room")
			await wait(0.4)
			await shot("m-%s-room" % look)
			App.go("rack")
			await wait(0.3)
	Player.change("look", "daylight")
	for side: String in ["front", "rear"]:
		App.stage.now.turn(side, true)
		close_up("compute")
		await wait(0.3)
		await shot("m-close-" + side)
		for s: String in ["shading", "textures", "roughness"]:
			Player.change(s, false)
			await wait(0.2)
			await shot("m-close-%s-no-%s" % [side, s])
			Player.change(s, true)
		set_all(false)
		await wait(0.2)
		await shot("m-close-%s-flat" % side)
		set_all(true)
	# all three off is the plain colour, exactly
	Player.change("look", "daylight")
	set_all(false)
	App.stage.fit(false)
	await wait(0.2)
	var tall := tree.root.size.y > tree.root.size.x
	var spot := App.stage.to_screen(Vector2(Catalog.W / 2, -56)) - Vector2(0, 26) if tall else App.stage.to_screen(Vector2(Catalog.W + 300, 300)) # a bit of bare wall
	var flat := await colours(Rect2i(Vector2i(spot), Vector2i(24, 10)))
	ok(flat.size() == 1 and flat.keys()[0].to_html() == Look.c.wall.to_html(), "all off is flat")
	Player.change("textures", true)
	await wait(0.2)
	ok((await colours(Rect2i(Vector2i(spot), Vector2i(24, 10)))).size() > 1, "textures show")
	set_all(true)
	for on: bool in [false, true]:
		Player.change("textures", on)
		Player.change("roughness", on)
		await wait(0.2)
		var from := Time.get_ticks_usec()
		for i in 60:
			App.stage.now.redraw()
			await RenderingServer.frame_post_draw
		print("drawn again every frame, materials %s: %.1f ms" % ["on" if on else "off", (Time.get_ticks_usec() - from) / 60000.0])
	App.go("room")
	await wait(0.5)
	await shot("m-room")

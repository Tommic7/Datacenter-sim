extends Play
## Look at things up close from the shop and from a machine's card, then every part and its insides in a few looks.

func run() -> void:
	var g := App.game
	var view: CloseupView = App.stage.views.closeup
	await press("Dock Shop")
	await wait(0.3)
	await shot("look-shop")
	await press("Look at Compute server")
	await wait(0.4)
	ok(App.view == "closeup" and view.look == "kind/compute", "the shop opens a close-up")
	await shot("look-front")
	await press("Rear")
	await wait(0.8)
	await shot("look-rear")
	await press("Its parts")
	await wait(0.8)
	await shot("look-parts")
	var first: Dictionary = ThingArt.laid_out(view.look, view._table())[0]
	await tap(App.stage.to_screen(first.box.get_center()))
	ok(view.look == "part/" + first.sort, "tapping a part goes to it")
	await wait(0.4)
	await press("Opened")
	await wait(0.8)
	await tap(App.stage.to_screen(view._size() / 2))
	ok(view._speed > 0, "a tap sets its fan turning")
	await shot("look-part")
	await press("Back to Compute server")
	ok(view.look == "kind/compute" and view.side == "parts", "back to its parts")
	await press("Back")
	await wait(0.2)
	ok(App.view == "rack" and App.sheet == "shop", "and back to the shop")
	App.close_sheet()
	var d: String = g.gear.loose()[1].id
	App.look_at(d)
	await wait(0.4)
	ok(App.selected == "look/" + d, "your own machine too")
	App.select("")
	await wait(0.4)
	ok(App.view == "rack" and App.selected == d, "closing the card brings you back to it")
	if touch: return
	await _all(g)

func _all(g: Game) -> void:
	var top := CanvasLayer.new()
	top.layer = 50
	tree.root.add_child(top)
	var all := []
	for id: String in BenchPart.SORTS:
		var s := g.bench.sort(id).merged({ id = id })
		for side: Array in PartArt.sides(s): all.append([s, side[0]])
	for look: String in ["daylight", "metal", "blueprint", "toy_box"]:
		Look.use(look)
		for page in ceili(all.size() / 9.0):
			var c := Control.new()
			c.set_anchors_preset(Control.PRESET_FULL_RECT)
			c.draw.connect(func() -> void:
				c.draw_rect(Rect2(Vector2.ZERO, c.size), Look.c.wall)
				for i in 9: if page * 9 + i < all.size():
					var s: Dictionary = all[page * 9 + i][0]
					var cell := Rect2(Vector2(i % 3, i / 3) * c.size / 3, c.size / 3).grow(-24)
					PartArt.draw(Pen.new(c, 1), s, cell, { sort = s.id }, all[page * 9 + i][1], 0.4))
			top.add_child(c)
			await shot("part-%s-%d" % [look, page])
			c.queue_free()
			ok(true, "drawn")
	top.queue_free()
	Look.use("daylight")

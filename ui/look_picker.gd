class_name LookPicker extends VBoxContainer
## A small picture of every look, drawn by the same code as the game. Tap one to switch.

func _init() -> void:
	add_theme_constant_override("separation", 8)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for id: String in Look.LOOKS: grid.add_child(_card(id))
	add_child(grid)
	add_child(Kit.toggle("Follow light and dark of this device", Player.get_set("look") == "auto", func(on: bool) -> void: Player.change("look", "auto" if on else Look.now)))

func _card(id: String) -> Button:
	var b := Button.new()
	b.name = Look.LOOKS[id].name.validate_node_name()
	b.pressed.connect(func() -> void: Player.change("look", id))
	b.tooltip_text = Look.LOOKS[id].about
	b.custom_minimum_size = Vector2(120, 104)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	var picture := _sheet(b, 6, -30)
	picture.clip_contents = true
	picture.draw.connect(func() -> void: _draw_look(picture, id))
	var edge := _sheet(b, 0, 0)
	edge.draw.connect(func() -> void:
		var p := Pen.new(edge, 1)
		p.text(Look.LOOKS[id].name, Vector2(10, edge.size.y - 15), 15, Look.c.ink, -1, 600)
		if id == Look.now: p.outline(Rect2(Vector2.ONE * 1.5, edge.size - Vector2.ONE * 3), Look.c.accent, 3, 12 * clampf(Look.k.corner, 0.35, 1.35)))
	return b

func _sheet(on: Control, gap: float, foot: float) -> Control:
	var c := Control.new()
	c.set_anchors_preset(PRESET_FULL_RECT)
	c.offset_left = gap
	c.offset_top = gap
	c.offset_right = -gap
	c.offset_bottom = foot
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.texture_repeat = TEXTURE_REPEAT_ENABLED # as in a Layer
	on.add_child(c)
	return c

func _draw_look(on: Control, id: String) -> void:
	var was := Look.now
	Look.use(id)
	var s := on.size.x / 330.0
	var p := Pen.new(on, 1 / s)
	on.draw_rect(Rect2(Vector2.ZERO, on.size), Look.c.wall)
	p.push(Vector2.ZERO, Vector2(s, s))
	p.rect(&"enamel", Rect2(30, 22, 460, 500), Look.c.frame, 12, 2, 14)
	p.rect(&"hole", Rect2(52, 44, 460, 500), Look.c.deep, 5, -2)
	var y := 52.0
	for kind: String in ["switch", "compute", "storage"]:
		var k := App.game.catalog.kind(kind)
		p.push(Vector2(74, y))
		MachineArt.of(k).front(p, App.game, {}, k)
		p.pop()
		y += k.u * Catalog.U
	var cord := PackedVector2Array()
	for i in 21: cord.append(Vector2(-12, 40).bezier_interpolate(Vector2(6, 190), Vector2(66, 220), Vector2(62, 78), i / 20.0))
	p.cable(cord, 9, Look.c.feed_b)
	p.pop()
	Look.use(was)

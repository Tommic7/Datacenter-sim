class_name Swatches
## Choosing a colour: the paints, any other colour, or none. run gets "#rrggbb" or "".
static var open := false

static func pick(now: String, run: Callable, none := "Original") -> Control:
	var kids: Array = [Kit.button(none, func() -> void: run.call(""), "" if now else "Main")]
	for name: String in Look.PAINTS: kids.append(swatch(Look.PAINTS[name], name, now == Look.PAINTS[name], func() -> void: run.call(Look.PAINTS[name])))
	kids.append(Kit.toggle("Any colour", open, func(on: bool) -> void: open = on; App.selected_changed.emit()))
	var out := Kit.column([Kit.flow(kids, 6)], 8)
	if open: out.add_child(ColourField.new(now, run))
	return out

static func swatch(colour: String, name: String, on: bool, run: Callable) -> Button:
	var b := Kit.button(name, run)
	b.text = ""
	b.name = name.validate_node_name()
	b.tooltip_text = name
	for s: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := Kit.box(Look.shade(Color(colour), 0.0 if s == "normal" else 0.12))
		box.set_border_width_all(4 if on else 1)
		box.border_color = Look.c.accent if on else Look.c.line
		b.add_theme_stylebox_override(s, box)
	return b

class_name Kit
## The parts every card and sheet is built from. Use these, so all of the interface looks and behaves alike.

static func box(colour: Color, radius := 12, pad := Vector2(14, 10), shadow := false) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = colour
	b.set_corner_radius_all(roundi(radius * clampf(Look.k.corner, 0.35, 1.35)))
	b.corner_detail = 10
	b.content_margin_left = pad.x
	b.content_margin_right = pad.x
	b.content_margin_top = pad.y
	b.content_margin_bottom = pad.y
	if shadow and Look.k.outline > 0:
		b.set_border_width_all(1)
		b.border_color = Color(Look.c.outline, 0.7)
	if shadow and Look.k.shadow > 0:
		b.shadow_color = Color(Look.c.shadow, Look.k.shadow / 2)
		b.shadow_size = 12
		b.shadow_offset = Vector2(0, 3)
	return b

static func theme() -> Theme:
	var t := Theme.new()
	var c := Look.c
	t.default_font = Pen.weight(500)
	t.default_font_size = 16
	t.set_color("font_color", "Label", c.ink)
	for kind: String in ["Button", "CheckButton"]:
		for s: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]: t.set_color(s, kind, c.ink)
		t.set_color("font_disabled_color", kind, Color(c.soft, 0.6))
		t.set_color("icon_disabled_color", kind, Color(c.soft, 0.5))
	var ring := box(Color.TRANSPARENT, 12, Vector2.ZERO)
	ring.draw_center = false
	ring.set_border_width_all(2)
	ring.border_color = c.accent
	_button(t, "Button", c.sunken, c.ink, ring)
	for v: Array in [["Main", c.accent, c.on_accent], ["Tint", c.tint, c.accent], ["Bare", Color(c.panel, 0), c.ink]]:
		t.set_type_variation(v[0], "Button")
		_button(t, v[0], v[1], v[2], ring)
	t.set_stylebox("panel", "PanelContainer", box(c.panel, 18, Vector2(18, 16), true))
	t.set_type_variation("Pill", "PanelContainer")
	t.set_stylebox("panel", "Pill", box(c.panel, 22, Vector2(5, 5), true))
	t.set_type_variation("Field", "PanelContainer")
	t.set_stylebox("panel", "Field", box(c.sunken, 12, Vector2(14, 12)))
	t.set_stylebox("normal", "LineEdit", box(c.sunken, 12))
	t.set_stylebox("focus", "LineEdit", ring)
	t.set_color("font_color", "LineEdit", c.ink)
	t.set_color("caret_color", "LineEdit", c.accent)
	t.set_color("font_placeholder_color", "LineEdit", c.soft)
	t.set_color("selection_color", "LineEdit", Color(c.accent, 0.3))
	for part: String in ["scroll", "scroll_focus"]: t.set_stylebox(part, "VScrollBar", StyleBoxEmpty.new())
	for part: String in ["grabber", "grabber_highlight", "grabber_pressed"]: t.set_stylebox(part, "VScrollBar", box(c.line, 3, Vector2(3, 3)))
	t.set_stylebox("slider", "HSlider", box(c.sunken, 4, Vector2(4, 4)))
	t.set_stylebox("grabber_area", "HSlider", box(c.accent, 4, Vector2(4, 4)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(c.accent, 4, Vector2(4, 4)))
	return t

static func _button(t: Theme, type: String, back: Color, ink: Color, ring: StyleBox) -> void:
	t.set_stylebox("normal", type, box(back))
	var over := back if back.a > 0 else Color(Look.c.sunken, 1)
	t.set_stylebox("hover", type, box(Look.shade(over, 0.08 if Look.night else -0.04)))
	t.set_stylebox("pressed", type, box(Look.shade(over, 0.14 if Look.night else -0.09)))
	t.set_stylebox("hover_pressed", type, box(Look.shade(over, 0.14 if Look.night else -0.09)))
	t.set_stylebox("disabled", type, box(Color(back, back.a * 0.5)))
	t.set_stylebox("focus", type, ring)
	for s: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]: t.set_color(s, type, ink)
	t.set_constant("h_separation", type, 9)

## style: "" quiet, "Main" the one solid button, "Tint" for repeated ones, "Bare" without a back.
static func button(text: String, run: Callable, style := "", icon := "") -> Button:
	var b := Button.new()
	b.text = text
	b.name = (text if text else icon).validate_node_name()
	if style: b.theme_type_variation = style
	if icon:
		b.icon = Icons.picture(icon)
		b.add_theme_constant_override("icon_max_width", 22)
		if not text: b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(44, 44)
	b.pressed.connect(run)
	return b

static func label(text: String, size := 16, weight := 500, soft := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_font_override("font", Pen.weight(weight))
	if soft: l.add_theme_color_override("font_color", Look.c.soft)
	return l
## Text that wraps.
static func words(text: String, soft := true) -> Label:
	var l := label(text, 16, 450, soft)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 60
	return l

static func row(kids: Array, gap := 8) -> HBoxContainer: return _fill(HBoxContainer.new(), kids, gap)
static func column(kids: Array, gap := 8) -> VBoxContainer: return _fill(VBoxContainer.new(), kids, gap)
static func flow(kids: Array, gap := 8) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", gap)
	f.add_theme_constant_override("v_separation", gap)
	for k: Control in kids: f.add_child(k)
	return f
static func _fill(b: BoxContainer, kids: Array, gap: int) -> BoxContainer:
	b.add_theme_constant_override("separation", gap)
	for k: Control in kids: b.add_child(k)
	return b
static func stretch(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

## A line with a word on the left and its value on the right.
static func fact(what: String, value: String, colour := Look.c.ink as Color) -> HBoxContainer:
	var v := label(value, 16, 600)
	v.add_theme_color_override("font_color", colour)
	return row([stretch(label(what, 16, 450, true)), v])

## A setting that is on or off.
static func toggle(text: String, on: bool, run: Callable) -> Button:
	var b := button(text, func() -> void: run.call(not on), "Tint" if on else "", "check" if on else "")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b

## One choice out of a few, as a row of buttons. options: [[value, "Name"], …]
static func choice(options: Array, now: Variant, run: Callable) -> HFlowContainer:
	return flow(options.map(func(o: Array) -> Button: return button(o[1], func() -> void: run.call(o[0]), "Main" if o[0] == now else "")), 6)

## A long choice, written out: left, and on more lines when it must.
static func pick(text: String, run: Callable, style := "") -> Button:
	var b := button(text, run, style)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

## A number with a button on either side. run(-1) or run(1).
static func stepper(what: String, value: String, run: Callable) -> HBoxContainer:
	var less := button("−", run.bind(-1))
	var more := button("+", run.bind(1))
	less.name = ("Less " + what).validate_node_name()
	more.name = ("More " + what).validate_node_name()
	var v := label(value, 16, 600)
	v.custom_minimum_size.x = 62
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return row([stretch(label(what, 16, 450, true)), less, v, more], 4)

## A slider. show(value) writes the number beside its name while it moves, run(value) comes once, when it is let go.
static func slider(what: String, value: float, least: float, most: float, step: float, show: Callable, run: Callable) -> VBoxContainer:
	var s := HSlider.new()
	s.name = what.validate_node_name()
	s.min_value = least
	s.max_value = most
	s.step = step
	s.value = value
	s.custom_minimum_size.y = 36
	var head := fact(what, show.call(value))
	var held := [false]
	s.drag_started.connect(func() -> void: held[0] = true)
	s.drag_ended.connect(func(_c: bool) -> void: held[0] = false; run.call(s.value))
	s.value_changed.connect(func(v: float) -> void:
		(head.get_child(1) as Label).text = show.call(v)
		if not held[0]: run.call(v))
	return column([head, s], 0)

## Asks for a line of text on the spot.
static func field(value: String, hint: String, done: Callable) -> LineEdit:
	var e := LineEdit.new()
	e.text = value
	e.placeholder_text = hint
	e.max_length = 40
	e.custom_minimum_size.y = 44
	e.select_all_on_focus = true
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.text_submitted.connect(func(t: String) -> void: done.call(t))
	return e

## A number to step up and down, or to type.
static func number(name: String, now: float, by: float, least: float, most: float, run: Callable) -> Control:
	var put := func(x: float) -> void: run.call(snappedf(clampf(x, least, most), 0.01))
	var text := str(int(now)) if now == roundf(now) else str(snappedf(now, 0.01))
	var typed := field(text, "", func(t: String) -> void: if t.replace(",", ".").is_valid_float(): put.call(t.replace(",", ".").to_float()))
	typed.custom_minimum_size.x = 62
	typed.size_flags_horizontal = Control.SIZE_SHRINK_END
	typed.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var less := button("−", func() -> void: put.call(now - by))
	less.name = "Less " + name
	var more := button("+", func() -> void: put.call(now + by))
	more.name = "More " + name
	return row([stretch(label(name, 16)), less, typed, more], 6)

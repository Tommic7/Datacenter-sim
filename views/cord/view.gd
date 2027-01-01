class_name CordView extends View
## A cable up close: cut through on one side, peeled open on the other, and the workplace where the player puts one together.
##   { cable = id }              the cable the player has, whatever sort it is
##   { make = true, recipe }     the drawing board for an own one, see rules/parts/cords.gd
## part: "wires", "glass", "cores", "between", "shield", "sleeve", "extras" or "hands". Ids: "cord/", "layer/shield"

const LONG := 30.0 ## mm of cable beside the cut
const BY_HAND := { "o" = "#e8842c", "g" = "#3f9b5f", "b" = "#3f74c9", "n" = "#8a5a3a" }
const SLOT := 1.55 ## mm between the wires in the hand

var recipe: Dictionary = CordsPart.blank() ## what is being made
var part := "wires"
var cable := "" ## the cable on show, or ""
var peel := 0.6 ## how far the sleeve is pulled back, 0 to 1
var _peeling := false
var _past: Array = []
var _back: Layer
var _cut: Layer
var _live: Layer
var _time := 0.0
# putting one together
var stage := "" ## "strip", "order", "polish", "press", "again" or "done"
var end := 0 ## which end is in the hand
var orders := ["", ""] ## the wires in each plug, pin by pin
var clean := [0.0, 0.0]
var _off := 0.0 ## how far the piece of sleeve is pulled off, in mm
var _press := 0.0 ## how far the plug is pushed on and pressed, 0 to 1
var _wire := -1 ## the wire in the hand, by its place
var _hand := Vector2.ZERO
var _from := Vector2.ZERO
var _lamps := 0.0

func in_dock() -> bool: return false
func title() -> String: return "Cable"
func order() -> int: return 46
func _ready() -> void:
	_back = add_layer(_draw_back, -10)
	_cut = add_layer(_draw_cut, 0)
	_live = add_layer(_draw_live, 5)
	game.changed.connect(func(_w: String) -> void: if visible: _look_again())
func _look_again() -> void:
	if cable and not game.cable(cable): cable = ""; App.go("rack")
	redraw()

func enter(where: Dictionary) -> void:
	if where.has("cable"):
		cable = where.cable
		if part == "hands": part = "wires"
	elif where.get("make", false):
		cable = ""
		if where.get("recipe"):
			_remember()
			recipe = CordsPart.clean(where.recipe)
		if part == "hands": part = "wires"
	(func() -> void: if visible and not App.sheet: App.select("cord/")).call_deferred()
	redraw()

func making() -> bool: return cable == ""
## The recipe on show. A cable that only follows its plugs has as many wires as they have contacts.
func shown() -> Dictionary:
	if making(): return recipe
	return of(game.cable(cable))
func of(c: Dictionary) -> Dictionary:
	if not c: return CordsPart.blank()
	var out := CordsPart.recipe_of(game.wiring.sort_of(c))
	if not out:
		var d := PlugsPart.def_of(game.gear.port(c.a).type if PlugsPart.is_own(game.gear.port(c.a).type) else game.gear.port(c.b).type)
		var n: int = d.pins.filter(func(q: Dictionary) -> bool: return q.job == ("data" if c.type == "copper" else "glass")).size()
		out = CordsPart.blank()
		out.name = game.wiring.rating(c).name
		out.wires = n if c.type == "copper" else 0
		out.fibres = n if c.type == "fibre" else 0
		out.shields = 2 if "shield" in d.features else 0
		out.strength = c.type == "fibre"
	return out
func colour() -> Color:
	if not making(): return Look.cable(game, game.cable(cable))
	var type := type_of(recipe)
	return Color.from_string(recipe.paint, { copper = Look.c.copper, fibre = Look.c.fibre }.get(type, Look.c.feed_a))
static func type_of(r: Dictionary) -> String: return "copper" if r.wires > 1 else "fibre" if r.fibres > 1 else "power"
func plug_def() -> Dictionary:
	if not making(): return PlugsPart.def_of(game.gear.port(game.cable(cable).a).type)
	return PlugsPart.KNOWN[{ copper = "rj45", fibre = "lc" }.get(type_of(recipe), "c13")]
func plug_colour() -> Color:
	var c := game.cable(cable)
	return Look.paint({ paint = c.spec.get("plug_a", "") if c else recipe.plug }, colour())
func inside() -> bool: return part in ["wires", "glass", "cores", "between", "shield"]

func size() -> float: return maxf(3.0, CordsPart.report(shown()).d)
func tall() -> bool: return App.shell != null and App.shell.shape == "tall"
## Where the cut and the peeled piece lie.
func cut_box() -> Rect2: return Rect2(-7, -19, 14, 14) if tall() else Rect2(-24, -8, 16, 16)
func side_box() -> Rect2: return Rect2(-15, 0, LONG, 9) if tall() else Rect2(0, -5, LONG, 10)
func home() -> Rect2:
	if part == "hands" and stage in ["press", "again", "done"]: return Rect2(-27, -14, 42, 24) if tall() else Rect2(-32, -13, 60, 26)
	if part == "hands": return Rect2(-11, -10, 34, 20) if tall() else Rect2(-16, -10, 46, 20)
	if not inside(): return Rect2(-3, -15, 58, 32) if tall() else Rect2(-6, -17, 84, 34)
	return cut_box().merge(side_box()).grow(2)
func bounds() -> Rect2: return home().grow(30)
func zooms() -> Vector2: return Vector2(1.5, 120)
func place_of(id: String) -> Rect2:
	match id:
		"edge": return Rect2(_edge_x(), side_box().get_center().y, 0, 0).grow(0.5)
		"off": return Rect2(-_off - 4.0, 0, 0, 0).grow(0.5)
		"plug": return Rect2(_plug_x() + 20, 0, 0, 0).grow(0.5)
		"tip": return Rect2(0, 0, 0, 0).grow(0.5)
	if id.begins_with("wire/"): return Rect2(0.6, _slot_y(id.get_slice("/", 1).to_int()), 0, 0).grow(0.3)
	if id.begins_with("layer/"): return cut_box()
	return home()

func go_part(to: String) -> void:
	part = to
	if to == "shield" or to == "between": peel = maxf(peel, 0.8) # so what is being chosen can be seen
	elif inside(): peel = maxf(peel, 0.5)
	App.select("cord/")
	redraw()
	App.stage.fit()
	App.selected_changed.emit()

# ---------- changing the recipe ----------

func _remember() -> void:
	_past.append(recipe.duplicate(true))
	if _past.size() > 80: _past.pop_front()
func edit(work: Callable) -> void:
	_remember()
	work.call()
	redraw()
	App.selected_changed.emit()
func back() -> void:
	if not _past: return
	recipe = _past.pop_back()
	redraw()
	App.selected_changed.emit()
func tools() -> Array: return [{ id = "back", label = "Undo a change", icon = "undo", run = back }] if making() and part != "hands" else []

# ---------- hands ----------

func pick(p: Vector2, _reach: float) -> String:
	if not inside(): return "cord/"
	var layer := _layer_at(p)
	return "layer/" + layer if layer else "cord/"
## Which layer of the cut is under the finger.
func _layer_at(p: Vector2) -> String:
	var r := shown()
	var z := PlugArt.cut_size(r)
	var box := cut_box()
	if not box.has_point(p): return ""
	var k: float = minf(box.size.x / z.half.x, box.size.y / z.half.y) / 2
	var at: Vector2 = (p - box.get_center()) / k
	var gap: float = minf(z.half.x - absf(at.x), z.half.y - absf(at.y)) if r.flat else z.half.x - at.length()
	if gap < 0: return ""
	if gap < 0.55: return "sleeve"
	if gap < z.skin: return "shield"
	for o: Dictionary in _strands(r): if o.at.distance_to(at) < o.r: return { fibre = "glass" }.get(o.sort, "cores" if o.get("mm", 0.0) == r.core and not o.pair and o.i < r.cores else "wires")
	return "between"
func _strands(r: Dictionary) -> Array:
	var out := PlugArt._things(r)
	PlugArt._pack(out, r.flat)
	return out

func tap(p: Vector2, reach: float) -> void:
	var id := pick(p, reach)
	if id.begins_with("layer/") and id != "layer/" + part: go_part(id.get_slice("/", 1)); return
	App.select("cord/")

func grab(p: Vector2, reach: float) -> bool:
	_from = p
	_hand = p
	if part == "hands":
		match stage:
			"strip": return absf(p.y) < size() / 2 + 2 + reach and p.x < 3
			"order":
				_wire = -1
				for i in 8: if absf(_slot_y(i) - p.y) < SLOT * 0.6 and p.x > -4 and p.x < 9: _wire = i
				return _wire >= 0
			"polish": return p.length() < 9
			"press": return p.x < 16
		return false
	if inside() and side_box().grow(2).has_point(p): _peeling = true; return true
	return false
func drag(p: Vector2) -> void:
	var by := p - _hand
	_hand = p
	if _peeling: peel = clampf(peel + by.x / (LONG * 0.7), 0.0, 1.0); _live.queue_redraw(); return
	match stage:
		"strip":
			_off = clampf(_off - by.x * (0.45 if _off < 1.2 else 1.0), 0, 20) # it sticks at first, then slides
		"order":
			if _wire < 0: return
			var to := clampi(roundi((p.y - _slot_y(0)) / SLOT), 0, 7)
			if to != _wire: # the others make room
				var list: Array = orders[end].split("")
				var w: String = list.pop_at(_wire)
				list.insert(to, w)
				orders[end] = "".join(list)
				_wire = to
				App.felt.emit("tick", "", 0.3)
		"polish": clean[end] = minf(1.0, clean[end] + by.length() / 90.0)
		"press": _press = clampf(_press + by.x / 15.0, 0, 1)
	_live.queue_redraw()
func drop(_p: Vector2) -> void:
	_peeling = false
	_wire = -1
	if part != "hands": return
	match stage:
		"strip": if _off > 6: _go("order" if ordering() else "polish" if job().type == "fibre" else "press"); App.felt.emit("tick", "", 0.6)
		"press":
			if _press > 0.96: _pressed()
			else: _press = 0.0
	App.selected_changed.emit()
	_live.queue_redraw()

# ---------- putting one together ----------

## The cable the one in the hand will replace.
func job() -> Dictionary: return game.cable(cable)
## Only ordinary network plugs have eight wires to sort.
func ordering() -> bool:
	var c := job()
	return c and c.type == "copper" and shown().wires == 8 and [c.a, c.b].all(func(ref: String) -> bool: return game.gear.port(ref).type == "rj45")
func start_hands() -> void:
	end = 0
	clean = [0.0, 0.0]
	orders = ["", ""]
	part = "hands"
	_begin_end()
	App.stage.fit()
func _begin_end() -> void:
	_off = 0.0
	_press = 0.0
	var mixed := range(8)
	mixed.shuffle()
	orders[end] = "".join(mixed.map(func(i: int) -> String: return str(i))) if ordering() else ""
	_go("strip")
func _go(to: String) -> void:
	stage = to
	if to == "done": _lamps = 0.0
	redraw()
	App.stage.fit()
	App.selected_changed.emit()
## Do this step the easy way.
func skip() -> void:
	match stage:
		"strip": _off = 8.0; _go("order" if ordering() else "polish" if job().type == "fibre" else "press")
		"order": orders[end] = WiringPart.ORDERS.T568B; _go("press")
		"polish": clean[end] = 1.0; _go("press")
		"press": _pressed()
func next() -> void: if stage in ["order", "polish"]: _go("press")
func _pressed() -> void:
	_press = 1.0
	App.felt.emit("thud", "", 0.7)
	if OS.has_feature("mobile"): Input.vibrate_handheld(25)
	_go("again" if end == 0 else "done")
func other_end(same: bool) -> void:
	end = 1
	if same:
		orders[1] = orders[0]
		clean[1] = clean[0]
		_go("done")
	else: _begin_end()
func work() -> Dictionary:
	if ordering(): return { wires = orders.duplicate() }
	return { clean = minf(clean[0], clean[1]) } if job().type == "fibre" else {}
## Which of the eight wires come through right, for the lamps of the tester.
func good_pins() -> Array: return range(8).map(func(i: int) -> bool: return orders[0][i] == orders[1][i])

func _process(dt: float) -> void:
	_time += dt
	if part == "hands" and stage == "done" and _lamps < 9: _lamps += dt * 5; _live.queue_redraw()
	elif not inside() and part != "hands" and not Player.get_set("calm"): _live.queue_redraw()

# ---------- drawing ----------

func _slot_y(i: int) -> float: return (i - 3.5) * SLOT
func _plug_x() -> float: return -40.0 + 17.0 * _press
func _edge_x() -> float: return side_box().position.x + 2 + peel * LONG * 0.7

func _draw_back(p: Pen) -> void:
	p.rect(&"wall", bounds().grow(400), Look.shade(Look.c.wall, -0.04))
	if inside(): for b: Rect2 in [cut_box().grow(1.2)]: p.rect(&"plastic", b, Look.c.panel, 1.5, 0, 0.6)

func _draw_cut(p: Pen) -> void:
	if not inside(): return
	PlugArt.cut_cable(p, shown(), cut_box(), colour())

func _draw_live(p: Pen) -> void:
	if part == "hands": _draw_hands(p); return
	if inside(): _draw_peeled(p); return
	# the finished cable with its plug
	var r := shown()
	var def := plug_def()
	var d := PlugArt.cable_d(def)
	var line := _run(Vector2(PlugArt.TAIL - 1, 0))
	if CordsPart.has(r, "light") and p.shading: for i in range(0, line.size(), 4): p.light(line[i], d * 1.3, Color(Look.c.live, 0.32 if Player.get_set("calm") else 0.22 + 0.16 * sin(_time * 3 - i * 0.12)))
	if r.coil:
		PlugArt.cable(p, line.slice(0, 22), d, colour(), r)
		PlugArt.coiled(p, line.slice(20), d * 0.8, colour(), r)
	else: PlugArt.cable(p, line, minf(d, size() * (0.55 if r.flat else 1.0)), colour(), r)
	if r.text and not r.coil: _print(p, r.text, line, d)
	PlugArt.cut_plug(p, def, false, plug_colour(), 0.0)
	if CordsPart.has(r, "screen"): _screen(p, r, def)

## How the cable hangs from its plug.
func _run(from: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 121:
		var t := i / 120.0
		var x := t * 46
		out.append(from + Vector2(x, 9 * sin(t * PI * 0.8) * t * 1.4))
	return out
func _print(p: Pen, text: String, line: PackedVector2Array, d: float) -> void:
	var h := d * 0.5
	var at := 14.0
	var gone := 0.0
	var ink := Color(Look.ink_on(colour()), 0.85)
	for ch in text: # letter by letter along the cable
		var w := Pen.width(ch, h, 600) + h * 0.08
		while gone < at and line.size() > 2:
			gone += line[0].distance_to(line[1])
			line = line.slice(1)
		if line.size() < 3: return
		p.push(line[0], Vector2.ONE, (line[2] - line[0]).angle())
		p.text(ch, Vector2.ZERO, h, ink, 0, 600)
		p.pop()
		at += w
func _screen(p: Pen, r: Dictionary, def: Dictionary) -> void:
	var box := Rect2(17.2, -def.h / 2 - 5.4, 13, 5)
	p.rect(&"plastic", box.grow(0.5), Look.c.jack, 0.7, 0.5, 0.3)
	p.rect(&"plastic", box, Look.c.hole, 0.4)
	p.text(reading(r), box.get_center(), 2.7, Look.c.live, 0, 600)
func reading(r: Dictionary) -> String:
	var c := game.cable(cable)
	if c: return "%.1f A" % game.cords.amps_in(c) if c.type == "power" else PlugsPart.speed_text(game.wiring.rating(c).speed)
	var me := CordsPart.report(r)
	return PlugsPart.speed_text(me.copper + me.glass) if me.copper or me.glass else "%s A" % me.amps

## A piece of cable with every layer cut back a little further than the one below.
func _draw_peeled(p: Pen) -> void:
	var r := shown()
	var box := side_box()
	var d: float = minf(size(), 9.0)
	var half := d / 2 * (0.5 if r.flat else 1.0)
	var y := box.get_center().y
	var from := box.position.x
	var end_x := box.end.x + 1
	var edge := _edge_x()
	var step := 3.6 * minf(1, peel * 2.5)
	var strands := _strands(r)
	var z := PlugArt.cut_size(r)
	var k: float = half * 0.8 / maxf(0.1, z.half.y - z.skin - 0.5)
	# the wires, those at the back first
	strands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.x > b.at.x)
	var wires_end: float = edge - step * (r.shields + (1 if r.filling != "air" else 0)) + 1
	if r.strength: for i in 26:
		var pts := PackedVector2Array()
		for q in 12:
			var x := lerpf(from - 0.4, wires_end + 1.5, q / 11.0)
			pts.append(Vector2(x, y + (MachineArt.dice(i) - 0.5) * half * 1.7 + sin(q * 0.8 + i) * 0.25 + (from + 4 - x) * (MachineArt.dice(i + 40) - 0.5) * 0.35 * float(x < from + 4)))
		p.path(pts, Look.shade(Look.c.brass, 0.2 - 0.3 * MachineArt.dice(i + 9)), 0.13)
	for o: Dictionary in strands: if o.sort != "wire" or not o.pair: _strand_side(p, o, from, wires_end, y + o.at.y * k, 0.0)
	var pairs := {}
	for o: Dictionary in strands: if o.sort == "wire" and o.pair: pairs.get_or_add(o.i / 2, []).append(o)
	for n: int in pairs: _pair_side(p, pairs[n], from, wires_end, y, k, r.twist)
	# then what lies around them
	var x: float = edge - step * r.shields
	if r.filling != "air": p.path(PackedVector2Array([Vector2(x - step + half * 0.3, y), Vector2(end_x, y)]), { foam = Look.shade(Look.c.clear, -0.06), gel = Color(Look.c.brass.lerp(Look.c.clear, 0.55), 0.75) }[r.filling], half * 1.66, false)
	for s in r.shields:
		var from_x: float = edge - step * (s + 1) + half * 0.2
		from_x = edge - step * (r.shields - s)
		_shield_side(p, s, from_x, end_x, y, half * (0.9 + 0.03 * s))
	_sleeve_side(p, r, edge, end_x, y, half)

func _strand_side(p: Pen, o: Dictionary, a: float, b: float, y: float, _twist: float) -> void:
	var c := PlugArt.wire(o.i) if o.sort != "wire" else Look.shade(PlugArt.wire(o.i), -0.05)
	var w: float = o.r * 2
	p.path(PackedVector2Array([Vector2(a + 2.2, y), Vector2(b, y)]), c, w)
	p.path(PackedVector2Array([Vector2(a + 2.2, y - w * 0.2), Vector2(b, y - w * 0.2)]), Color(Look.shade(c, 0.35), 0.6), w * 0.22)
	if o.sort == "fibre":
		p.path(PackedVector2Array([Vector2(a + 0.8, y), Vector2(a + 2.2, y)]), Look.c.clear, w * 0.5)
		p.path(PackedVector2Array([Vector2(a, y), Vector2(a + 2, y)]), Look.c.fibre, w * 0.18)
	else: p.path(PackedVector2Array([Vector2(a, y), Vector2(a + 2.2, y)]), Look.shade(Look.c.feed_b, -0.05), w * 0.55)
## Two wires around each other. What is in front is drawn last.
func _pair_side(p: Pen, two: Array, a: float, b: float, y: float, k: float, twist: float) -> void:
	var mid: float = y + two.reduce(func(s: float, o: Dictionary) -> float: return s + o.at.y, 0.0) / two.size() * k
	var w: float = two[0].r * 2
	var turns := 0.25 + twist * 1.7
	var n := 90
	for side in [0, 1]: for i in two.size():
		var o: Dictionary = two[i]
		var second: bool = o.i % 2 == 1
		var c := PlugArt.wire(o.i / 2)
		var back := PackedVector2Array()
		for q in n + 1:
			var x := lerpf(a + 1.6, b, q / float(n))
			var turn: float = (x - a) * turns + i * PI
			var front := cos(turn) > 0
			if front == (side == 1): back.append(Vector2(x, mid + sin(turn) * w * 0.52))
			if (front != (side == 1) or q == n) and back.size() > 1:
				p.path(back, Look.c.clear if second else c, w)
				if second: p.path(back, c, w * 0.28)
				else: p.path(back, Color(Look.shade(c, 0.35), 0.5), w * 0.2)
				back = PackedVector2Array()
			elif front != (side == 1): back = PackedVector2Array()
		if side == 0: p.path(PackedVector2Array([Vector2(a, mid + sin(i * PI + 0.3) * w * 0.52), Vector2(a + 1.7, mid + sin(1.6 * turns + i * PI) * w * 0.52)]), Look.shade(Look.c.feed_b, -0.05), w * 0.5)
func _shield_side(p: Pen, s: int, a: float, b: float, y: float, half: float) -> void:
	var foil := s % 2 == 0
	var c: Color = Look.c.solder if foil else Look.c.feed_b.lerp(Look.c.brass, 0.4)
	p.rect(&"steel", Rect2(a, y - half, b - a, half * 2), c, 0.15, 0.8)
	var x := a
	while x < b:
		if foil: # a ribbon of foil wound around, with creases that catch the light
			p.line(Vector2(x, y + half), Vector2(minf(b, x + half * 0.7), y - half), Look.shade(c, -0.18), 0.12)
			p.line(Vector2(x + 0.25, y + half), Vector2(minf(b, x + 0.25 + half * 0.7), y - half), Color(1, 1, 1, 0.35), 0.08)
			x += 1.7
		else:
			p.line(Vector2(x, y + half), Vector2(minf(b, x + half * 1.6), y - half), Look.shade(c, 0.3), 0.14)
			p.line(Vector2(x, y - half), Vector2(minf(b, x + half * 1.6), y + half), Look.shade(c, -0.3), 0.14)
			x += 0.42
func _sleeve_side(p: Pen, r: Dictionary, a: float, b: float, y: float, half: float) -> void:
	var line := PackedVector2Array()
	for i in 41: line.append(Vector2(lerpf(a + half * 0.2, b + half * 2, i / 40.0), y))
	PlugArt.cable(p, line, half * 2, colour(), r.merged({ cut = true }))
	# the cut edge of the sleeve: a ring you look into
	var rim := PackedVector2Array()
	for i in 33: rim.append(Vector2(a + half * 0.2, y) + Vector2(cos(TAU * i / 32) * half * 0.22, sin(TAU * i / 32) * half))
	p.path(rim, Look.shade(Look.c.solder if r.sleeve == "metal" else colour(), -0.25), 0.3)
	p.circle(Vector2(a + half * 0.2 + 2.2, y), 0.75, Color(Look.c.panel, 0.9)) # something to hold
	for i in [-1, 0, 1]: p.line(Vector2(a + half * 0.2 + 2.2 + i * 0.28, y - 0.35), Vector2(a + half * 0.2 + 2.2 + i * 0.28, y + 0.35), Look.c.soft, 0.1)
	if r.text: p.text(r.text, Vector2(a + half * 0.2 + 4, y), half * 0.8, Color(Look.ink_on(colour()), 0.85), -1, 600)

# ---------- drawing the work ----------

func _hue(i: int) -> Color: return Color(BY_HAND[WiringPart.PAIR[i]])
func _pale(i: int) -> bool: return i in [0, 2, 5, 6] ## white with a stripe

func _draw_hands(p: Pen) -> void:
	if not job(): return
	var r := shown()
	var d := minf(size(), 8.0)
	var c := colour()
	r = r.merged({ cut = true })
	var body := PackedVector2Array([Vector2(9, 0), Vector2(70, 0)])
	match stage:
		"strip":
			_loose_ends(p, r, d)
			PlugArt.cable(p, body, d, c, r)
			var x := -_off
			PlugArt.cable(p, PackedVector2Array([Vector2(x - 6.5, 0), Vector2(x + 9 - minf(_off, 0.3), 0)]), d, c, r)
			p.line(Vector2(9, -d / 2 - 0.4), Vector2(9, d / 2 + 0.4), Look.shade(c, -0.5), 0.25)
			_arrow(p, Vector2(-3 - _off, -d / 2 - 2.6), Vector2.LEFT)
		"order":
			for i in 8: if i != _wire: _lead(p, i, _slot_y(i), d)
			if _wire >= 0: _lead(p, _wire, clampf(_hand.y, _slot_y(0) - 1, _slot_y(7) + 1), d)
			PlugArt.cable(p, body, d, c, r)
			for i in 8: p.text(str(i + 1), Vector2(-3.2, _slot_y(i)), 1.1, Look.c.soft, 0, 600)
		"polish": _microscope(p)
		_:
			if stage in ["press", "again", "done"] and end_shown_pressed(): _press = 1.0
			var def := plug_def()
			d = minf(d, PlugArt.cable_d(def))
			if ordering(): for i in 8: _lead(p, i, _slot_y(i) * 0.5, d)
			else: _loose_ends(p, r, d)
			PlugArt.cable(p, body, d, c, r)
			p.push(Vector2(_plug_x(), 0))
			PlugArt.cut_plug(p, def, false, plug_colour(), 0.0)
			p.pop()
			if stage == "press": _arrow(p, Vector2(_plug_x() + 24, -def.h / 2 - 4), Vector2.RIGHT)
			if stage == "done" and ordering(): _tester(p)
func end_shown_pressed() -> bool: return stage != "press"

func _loose_ends(p: Pen, r: Dictionary, d: float) -> void: # what comes out when the sleeve slides off
	var s := _strands(r)
	var n := s.size()
	for i in mini(n, 12):
		var o: Dictionary = s[i]
		var c := _hue(o.i % 8) if o.sort == "wire" and o.pair else PlugArt.wire(o.i)
		var y := (i - (mini(n, 12) - 1) / 2.0) * d * 0.8 / maxi(1, mini(n, 12))
		var pts := PackedVector2Array()
		for q in 14: pts.append(Vector2(lerpf(0.5, 9.5, q / 13.0), y + sin(q * 0.9 + i) * 0.12))
		p.path(pts, Look.c.clear if o.pair and _pale(o.i % 8) else c, maxf(0.3, d * 0.75 / maxi(3, mini(n, 12))))
		if o.pair and _pale(o.i % 8): p.path(pts, c, maxf(0.1, d * 0.2 / maxi(3, mini(n, 12))))
func _lead(p: Pen, i: int, y: float, d: float) -> void: ## one wire on its way to its pin
	var w: int = orders[end][i].to_int()
	var pts := PackedVector2Array()
	var root := (i - 3.5) * d * 0.09
	for q in 25:
		var t := q / 24.0
		pts.append(Vector2(lerpf(0, 10, t), lerpf(y, root, smoothstep(0.35, 1.0, t))))
	p.path(PackedVector2Array([Vector2(-1.4, y), Vector2(0.2, y)]), Look.shade(Look.c.feed_b, -0.05), 0.5)
	p.path(pts, Look.c.clear if _pale(w) else _hue(w), 1.05)
	if _pale(w): p.path(pts, _hue(w), 0.32)
	else: p.path(Transform2D(0, Vector2(0, -0.22)) * pts, Color(Look.shade(_hue(w), 0.4), 0.55), 0.2)

func _microscope(p: Pen) -> void: ## the end of the glass, very close
	p.circle(Vector2.ZERO, 8.6, Look.c.jack)
	p.circle(Vector2.ZERO, 8.0, Look.shade(Look.c.clear, -0.05))
	p.circle(Vector2.ZERO, 4.6, Look.shade(Look.c.clear, -0.16))
	p.circle(Vector2.ZERO, 1.2, Look.c.fibre.lerp(Look.c.clear, 0.25))
	if clean[end] > 0.9 and p.shading: p.light(Vector2.ZERO, 3.2, Color(Look.c.fibre, 0.8))
	var left := roundi((1.0 - clean[end]) * 46)
	for i in left:
		var at := Vector2.from_angle(i * 2.4) * sqrt(MachineArt.dice(i + 3)) * (5.4 if i % 5 == 0 else 7.4)
		if i % 5 == 0: p.line(at, at + Vector2.from_angle(MachineArt.dice(i) * TAU) * 2.4, Color(Look.c.deep, 0.5), 0.12)
		else: p.circle(at, 0.18 + 0.3 * MachineArt.dice(i + 70), Color(Look.c.deep, 0.7))
	p.arc(Vector2.ZERO, 9.4, -PI / 2, -PI / 2 + TAU * maxf(0.001, clean[end]), Look.c.good_ink if clean[end] > 0.9 else Look.c.accent, 0.5)

func _tester(p: Pen) -> void:
	var good := good_pins()
	var at := Vector2(-20.0, -10.4)
	p.rect(&"plastic", Rect2(at - Vector2(1.6, 1.4), Vector2(17.4, 3.6)), Look.c.jack, 0.8, 0.6, 0.6)
	for i in 8:
		p.lamp(at + Vector2(i * 2.05, 0), 0.55, Look.c.live if good[i] else Look.c.warn, 1.0 if _lamps > i else 0.0)
		p.text(str(i + 1), at + Vector2(i * 2.05, 1.4), 0.9, Look.c.panel, 0, 600)

func _arrow(p: Pen, at: Vector2, way: Vector2) -> void:
	var on := at + way * (sin(_time * 4) * 0.4)
	p.line(on - way * 2, on + way * 2, Look.c.accent, 0.35)
	for s in [-1, 1]: p.line(on + way * 2, on + way * 0.9 + way.orthogonal() * s * 0.9, Look.c.accent, 0.35)

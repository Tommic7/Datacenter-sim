class_name CloseupView extends View
## One thing on a table, as close as you like: a machine, a part, a rack. See ThingArt for how things are named.
## Turn it round, open it, spin its fans, and go on to the parts inside. Closing its card brings you back to where you were.

var look := ""
var side := "front"
var _trail: Array = [] ## what we looked at before this, [look, side]
var _from := "rack"
var _sheet := "" ## the list we came from
var _coming := false
var _flip := Spring.new(1, 6)
var _angle := 0.0
var _speed := 0.0
var _time := 0.0
var _turning: Node2D
var _mat: Layer
var _still: Layer
var _lights: Layer

func title() -> String: return "Close-up"
func icon() -> String: return "look"
func in_dock() -> bool: return false

func _ready() -> void:
	_mat = add_layer(_draw_mat, -10)
	_turning = Node2D.new()
	add_child(_turning)
	_still = add_layer(_draw_still, 0, false, _turning)
	_lights = add_layer(_draw_lights, 1, true, _turning)
	App.view_changed.connect(func() -> void: if App.view != name: _from = App.view)
	App.selected_changed.connect(func() -> void: if visible and not _coming and App.selected == "": _done.call_deferred())
	game.changed.connect(func(_w: String) -> void:
		if not visible: return
		if ThingArt.title(look) == "": _done() # it was sold, or undone
		else: redraw())

func enter(where: Dictionary) -> void:
	_coming = true
	if where.has("look"):
		_trail = []
		_sheet = where.get("sheet", "")
		_show(where.look, where.get("side", ""))
	_select.call_deferred()
func leave() -> void: _speed = 0.0

func _select() -> void:
	App.select("look/" + look)
	_coming = false

func _done() -> void:
	if App.view != name: return
	var back := _sheet if App.sheet == "" else ""
	_trail = []
	App.go(_from)
	if back: App.open_sheet(back)
	elif App.sheet == "" and ThingArt.device(look): App.show_thing(look)

func _show(what: String, from := "") -> void:
	look = what
	side = from if from else ThingArt.sides(what)[0][0]
	_flip.jump(1)
	redraw()

# ---------- what the card and a finger can do ----------

func turn_to(to: String) -> void:
	if to == side: return
	side = to
	_flip.x = -1.0
	_flip.v = 0.0
	_flip.goal = 1.0
	App.felt.emit("grab", look, 0.4)
	redraw()
	App.stage.fit()
	App.selected_changed.emit() # the card has to show which side is up

func further(to: String) -> void:
	_trail.append([look, side])
	_go(to, "")
func back() -> void:
	if _trail: var was: Array = _trail.pop_back(); _go(was[0], was[1])
	else: _done()
func before() -> String: return ThingArt.title(_trail[-1][0]) if _trail else ""
func _go(to: String, from: String) -> void:
	_show(to, from)
	App.stage.fit(false)
	App.select("look/" + look)

func _part_at(p: Vector2) -> String:
	if side == "parts": for o: Dictionary in ThingArt.laid_out(look, _table()): if o.room.has_point(p): return o.sort
	return ""
func pick(p: Vector2, _reach: float) -> String: return _part_at(p)
func tap(p: Vector2, _reach: float) -> void:
	var on := _part_at(p)
	if on: further("part/" + on)
	elif _turns() and Rect2(Vector2.ZERO, _size()).has_point(p):
		_speed = minf(_speed + 9, 26)
		App.felt.emit("tick", look, 0.5)

## Something in it can be set moving with a tap.
func _turns() -> bool:
	var s := ThingArt.sort(look)
	return s.get("goes") == "fan" or (s.get("goes") == "card" and side != "open") or (side == "open" and (s.get("goes") == "psu" or look == "part/big"))

# ---------- size and drawing ----------

func _table() -> Vector2: return (App.stage.free.size if App.stage else Vector2(900, 600)) * 0.86
func resized() -> void: if side == "parts": redraw()
func _size() -> Vector2: return ThingArt.size(look, side, _table())
func home() -> Rect2:
	var z := _size()
	var edge := maxf(z.x, z.y) * (0.03 if side == "parts" else 0.09) + 4
	return Rect2(Vector2.ZERO, z).grow_individual(edge, edge, edge, edge * 1.5)
func bounds() -> Rect2: return Rect2(Vector2.ZERO, _size())
func zooms() -> Vector2: return Vector2(0.1, 80)

func _process(dt: float) -> void:
	_time += dt
	if _flip.step(dt) or _turning.scale.x != 1:
		var s := clampf(absf(_flip.x), 0.02, 1.04)
		_turning.scale = Vector2(s, 1)
		_turning.position = Vector2(_size().x / 2 * (1 - s), 0)
	if _speed > 0.05:
		_angle += _speed * dt
		_speed *= exp(-dt * 0.9)
		_still.queue_redraw()

func _draw_mat(p: Pen) -> void:
	p.to.draw_rect(Rect2(-9000, -9000, 20000, 20000), Look.c.wall)
	if Look.k.pool > 0 and p.shading: p.light(_size() / 2, maxf(_size().x, _size().y) * 1.3, Color(Look.c.lamp, 0.35 * Look.k.pool))
	if look == "" or side == "parts": return
	# a ruler, because everything here is drawn at its real size
	var z := _size()
	var edge := maxf(z.x, z.y) * 0.09 + 4
	var y := z.y + edge * 0.85
	var step := 1.0 if z.x < 45 else 5.0 if z.x < 300 else 50.0
	p.line(Vector2(0, y), Vector2(z.x, y), Look.c.soft, p.px)
	var n := int(z.x / step)
	for i in n + 1: p.line(Vector2(i * step, y), Vector2(i * step, y - (9 if i % (10 if step == 1 else 2) == 0 else 5) * p.px), Look.c.soft, p.px)
	p.line(Vector2(z.x, y), Vector2(z.x, y - 9 * p.px), Look.c.soft, p.px)
	p.text("%s cm" % str(snappedf(z.x / 10, 0.1)), Vector2(z.x / 2, y + 13 * p.px), 14 * p.px, Look.c.soft, 0, 500)

func _draw_still(p: Pen) -> void: if look: ThingArt.draw(p, look, side, _angle, _table())
func _draw_lights(p: Pen) -> void:
	var d := ThingArt.device(look)
	if d and side in ["front", "rear"]: MachineArt.of(game.kind(d)).lights(p, game, d, game.kind(d), side, _time)

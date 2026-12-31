class_name SocketView extends View
## One processor up close, with its cooler off: wipe the old paste away, squeeze new paste on, and press the cooler down.
## The paste is real in the rules: where it lands, how thick, and what runs over the edge decide how warm the chip gets.

const CHIP := Rect2(0, 0, 228, 174) ## the processor, three times its real size
const N := InsidePart.N
const FULL := N * N * InsidePart.GAP ## paste for one even layer
const DAB := 9.0 ## what a tap squeezes out

var machine := ""
var place := "cpu1"
var paste := "grey"
var wiping := false
var h := PackedFloat32Array() ## heights in mm, N by N
var over := PackedFloat32Array([0.0])
var state := "open" ## open, down (the cooler presses) or done
var _drop := Spring.new(1, 9) # the cooler: 1 far above, 0 on the chip
var _wait := 0.0
var _at := Vector2.INF # where the tube or the cloth is
var _out := 0.0 # how hard the tube is squeezed now
var _top: Sprite2D
var _picture: Image
var _texture: ImageTexture
var _still: Layer
var _hand: Layer

func in_dock() -> bool: return false
func title() -> String: return "Processor"

func _ready() -> void:
	h.resize(N * N)
	_still = add_layer(_draw_still, 0)
	_picture = Image.create_empty(N, N, false, Image.FORMAT_RF)
	_texture = ImageTexture.create_from_image(_picture)
	_top = Sprite2D.new()
	_top.centered = false
	_top.texture = _texture
	_top.position = lid().position
	_top.scale = lid().size / N
	_top.z_index = 1
	_top.material = ShaderMaterial.new()
	_top.material.shader = load("res://views/socket/paste.gdshader")
	_top.material.set_shader_parameter("heights", _texture)
	add_child(_top)
	_hand = add_layer(_draw_hand, 5, true)
	game.changed.connect(func(_w: String) -> void: if visible: _check())

func lid() -> Rect2: return Rect2(15, 12, 198, 150)
func home() -> Rect2: return CHIP.grow_individual(56, 40, 56, 40)
func bounds() -> Rect2: return home().grow(60)
func zooms() -> Vector2: return Vector2(0.6, 12)
func pick(_p: Vector2, _reach: float) -> String: return "paste/"
func place_of(id: String) -> Rect2: return lid() if id == "paste/" else Rect2()
func chip() -> Dictionary: return game.device(machine).get("parts", {}).get(place, {})

func enter(where: Dictionary) -> void:
	if where.has("machine"):
		machine = where.machine
		place = where.get("place", "cpu1")
		var now: Dictionary = chip().get("paste", {})
		if now.get("sort"): paste = now.sort
		for i in N * N: h[i] = InsidePart.GAP * 0.9 if not now else now.map[i].to_int() / 5.0 * InsidePart.GAP
		if now and not now.sort: h.fill(0.0)
		over[0] = 0.0
		state = "open"
		wiping = h.count(0.0) < N * N
		_drop.jump(1)
	_check()
	_show()
	(func() -> void: if visible: App.select("paste/")).call_deferred()
func leave() -> void: _at = Vector2.INF
func _check() -> void: if App.view == name and not chip(): App.go.call_deferred("bench")
func back() -> void: App.stage.go("bench", { machine = machine, fit = true })

func amount() -> float:
	var sum := 0.0
	for x in h: sum += x
	return sum / FULL

# ---------- what a hand does ----------

func _cell(p: Vector2) -> Vector2: return (p - lid().position) / lid().size * N
func _add(p: Vector2, much: float) -> void:
	var c := _cell(p)
	var weights := []
	var all := 0.0
	for y in range(floori(c.y) - 2, floori(c.y) + 3): for x in range(floori(c.x) - 2, floori(c.x) + 3):
		var w := exp(-(Vector2(x + 0.5, y + 0.5) - c).length_squared() / 1.5)
		all += w
		if x >= 0 and y >= 0 and x < N and y < N: weights.append([y * N + x, w])
	for w: Array in weights: h[w[0]] = minf(h[w[0]] + much * w[1] / all, 2.5)
func _wipe(p: Vector2) -> void:
	var c := _cell(p)
	for y in N: for x in N: if Vector2(x + 0.5, y + 0.5).distance_to(c) < 3.6: h[y * N + x] = 0.0

func tap(p: Vector2, _reach: float) -> void:
	App.select("paste/")
	if state != "open": return
	_at = p
	if wiping: _wipe(p)
	elif _fine(): _add(p, DAB); _out = 1.0
	_show()
func grab(p: Vector2, _reach: float) -> bool:
	if state != "open" or not CHIP.grow(20).has_point(p): return false
	if not wiping and not _fine(): return false
	_at = p
	drag(p)
	return true
func drag(p: Vector2) -> void:
	var was := _at
	var n := maxi(1, ceili(was.distance_to(p) / 5))
	for i in n:
		var q := was.lerp(p, (i + 1.0) / n)
		if wiping: _wipe(q)
		else: _add(q, 0.95 * was.distance_to(p) / n / lid().size.x * N)
	_out = clampf(was.distance_to(p) / 4, 0, 1)
	_at = p
	_show()
func drop(_p: Vector2) -> void: App.selected_changed.emit()
func _fine() -> bool:
	var s: Dictionary = InsidePart.PASTES[paste]
	var why := game.lock_reason(s.lock) if s.lock else ""
	if not why: why = game.money.cannot(s.price)
	if why: App.say(why)
	return why == ""

func clear() -> void:
	h.fill(0.0)
	over[0] = 0.0
	wiping = false
	_show()
	App.selected_changed.emit()
func press_down() -> void:
	state = "down"
	_at = Vector2.INF
	_wait = 0.0
	_drop.goal = 0.0
	App.selected_changed.emit()
func lift() -> void:
	state = "open"
	_drop.goal = 1.0
	App.selected_changed.emit()

func _process(dt: float) -> void:
	_drop.step(dt)
	_out *= exp(-dt * 8)
	if state != "down" or _drop.x > 0.08: return
	var flat := false
	for i in 4: flat = InsidePart.press(h, over) or flat
	_show()
	_wait += dt
	if not flat and _wait < 4.0: return
	state = "done"
	App.felt.emit("thud", machine, 0.5)
	App.did(game.inside.spread(machine, place, InsidePart.judge(paste, h, over[0])))
	App.selected_changed.emit()

func _show() -> void:
	for i in N * N: _picture.set_pixel(i % N, i / N, Color(h[i], 0, 0))
	_texture.update(_picture)
	redraw()

# ---------- drawing ----------

func _draw_still(p: Pen) -> void:
	p.rect(&"floor", bounds().grow(4000), Look.c.board)
	for i in 60: # the board around it
		var a := Vector2(MachineArt.dice(i) * 700 - 236, MachineArt.dice(i + 0.5) * 560 - 193)
		if CHIP.grow(34).has_point(a): continue
		var way := Vector2.RIGHT if i % 2 else Vector2.DOWN
		var line := PackedVector2Array([a, a + way * 60, a + way * 80 + way.orthogonal() * 20, a + way * 150 + way.orthogonal() * 20])
		if range(4).any(func(q: int) -> bool: return CHIP.grow(30).has_point(line[q])): continue
		p.to.draw_polyline(line, Look.c.trace, 2.4, true)
		p.circle(a, 3.4, Look.c.brass)
		p.circle(a, 1.4, Look.c.deep)
	var frame := CHIP.grow(26)
	p.rect(&"plastic", frame, Look.c.chip, 10, 1.4, 10)
	p.rect(&"steel", CHIP.grow(15), Look.shade(Look.c.solder, -0.25), 9, 1, 4)
	for at: Vector2 in [Vector2(12, 12), Vector2(frame.size.x - 12, 12), Vector2(12, frame.size.y - 12), frame.size - Vector2(12, 12)]:
		p.circle(frame.position + at, 8, Look.shade(Look.c.solder, -0.3))
		p.circle(frame.position + at, 4.6, Look.c.deep)
	p.rect(&"hole", CHIP.grow(4), Look.c.deep, 4, -1)
	if not chip(): return
	PartArt.draw(p, game.bench.sort(chip().sort), CHIP, { sort = chip().sort })
	if over[0] > 0.4: # what ran over the edge sits in a bead around the lid
		var bead := clampf(over[0] / FULL * 26, 0.8, 9)
		p.outline(lid().grow(bead * 0.4), Look.shade(Look.c[InsidePart.PASTES[paste].colour], -0.18), bead, 7)
	_top.material.set_shader_parameter("colour", Look.c[InsidePart.PASTES[paste].colour])
	_top.material.set_shader_parameter("shine", 0.75 if paste == "metal" else 0.32)

func _draw_hand(p: Pen) -> void:
	if state != "open" or _drop.x < 0.98: # the cooler, seen through while it presses, so you can watch the paste spread
		var on: Dictionary = game.device(machine).get("parts", {}).get(InsidePart.cooler_of(place), {})
		var s: Dictionary = game.bench.sort(on.sort).merged({ id = on.sort }) if on else { goes = "cool", id = "", name = "" }
		var up := _drop.x
		var box := CHIP.grow_individual(27, 26, 27, 26)
		box = Rect2(box.get_center() - box.size * (0.5 + 0.22 * up), box.size * (1 + 0.44 * up))
		box.position.y -= 130 * up
		var see := clampf(1 - up * 1.02, 0, 1) * (0.34 if state != "done" else 0.34)
		_ghost(p, s, box, see)
		return
	if not _at.is_finite(): return
	if wiping: # a folded cloth
		p.push(_at, Vector2.ONE, -0.2)
		p.rect(&"plastic", Rect2(-34, -26, 68, 52), Look.c.tape, 9, 0.7, 8)
		for i in 5: p.line(Vector2(-26, -16 + i * 8), Vector2(26, -14 + i * 8), Color(Look.c.shadow, 0.09), 1.6)
		p.pop()
		return
	var colour: Color = Look.c[InsidePart.PASTES[paste].colour]
	p.push(_at, Vector2.ONE, 0.62) # the tube, held like a pen
	p.shape(PackedVector2Array([Vector2(-2.6, -4), Vector2(2.6, -4), Vector2(6, -26), Vector2(-6, -26)]), Look.c.clear)
	p.circle(Vector2(0, -3), 2.8, colour)
	p.rect(&"plastic", Rect2(-15, -112, 30, 86), Look.c.clear, 7, 1, 8)
	p.rect(&"plastic", Rect2(-11, -80 + 8 * _out, 22, 50 - 8 * _out), colour, 4)
	p.rect(&"plastic", Rect2(-12, -86 + 8 * _out, 24, 8), Look.c.chip, 2, 0.8)
	p.rect(&"plastic", Rect2(-4, -146 + 8 * _out, 8, 62), Look.c.dark_face, 2, 0.8)
	p.rect(&"plastic", Rect2(-14, -152 + 8 * _out, 28, 9), Look.c.dark_face, 4, 1, 3)
	p.rect(&"plastic", Rect2(-22, -113, 44, 6), Look.c.clear, 3, 0.8)
	p.pop()

## The outline of the cooler: its plate, four screws, and what stands on it.
func _ghost(p: Pen, s: Dictionary, r: Rect2, see: float) -> void:
	if see <= 0.01: return
	var tone := Color(Look.c.pipe if s.has("wet") else Look.c.solder, see)
	p.rect(&"glass", r, Color(tone, see * 0.55), 10)
	p.outline(r, Color(Look.c.silk, minf(1, see * 2.4)), 2, 10)
	for i in 15: p.line(Vector2(r.position.x + r.size.x * (0.14 + i * 0.0515), r.position.y + 10), Vector2(r.position.x + r.size.x * (0.14 + i * 0.0515), r.end.y - 10), Color(tone, see), 3)
	for at: Vector2 in [Vector2(14, 14), Vector2(r.size.x - 14, 14), Vector2(14, r.size.y - 14), r.size - Vector2(14, 14)]:
		p.circle(r.position + at, 7.5, Color(Look.c.solder, minf(1, see * 2.6)))
		p.push(r.position + at, Vector2.ONE, _drop.x * 9)
		for a: float in [0.0, PI / 2]: p.line(Vector2.from_angle(a) * -4, Vector2.from_angle(a) * 4, Color(Look.c.deep, minf(1, see * 2.6)), 1.8)
		p.pop()

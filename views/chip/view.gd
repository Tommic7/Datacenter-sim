class_name ChipView extends View
## Drawing your own processor: paint blocks on a square of silicon. A block that gets too hot glows.
const CELL := 40.0
const INK := { "." = "#3b4252", "F" = "#4b86e6", "s" = "#8fb7e0", "c" = "#d8b45a", "g" = "#45b37d", "e" = "#b07cc6" }

var side := 5
var cells := "FcFcFcsssc.cccccssscFcFcF"
var chip_name := ""
var block := "F"
var _still: Layer
var _past: Array = [] # squares and sizes before each stroke

func in_dock() -> bool: return false
func title() -> String: return "Chip"
func order() -> int: return 40
func _ready() -> void:
	add_layer(_draw_back, -10)
	_still = add_layer(_draw_still, 0)
func enter(_where: Dictionary) -> void:
	(func() -> void: if visible and not App.sheet: App.select("chip/")).call_deferred()
	redraw()
func home() -> Rect2: return Rect2(-24, -24, side * CELL + 48, side * CELL + 48)
func bounds() -> Rect2: return home().grow(100)
func zooms() -> Vector2: return Vector2(0.4, 6)
func report() -> Dictionary: return game.part("chips").look_at(side, cells)
func pick(_p: Vector2, _reach: float) -> String: return "chip/"
func place_of(id: String) -> Rect2: return Rect2(Vector2(id.to_int() % side, id.to_int() / side) * CELL, Vector2.ONE * CELL) if id.is_valid_int() else Rect2()

func set_side(n: int) -> void:
	_remember()
	var next := ""
	for y in n: for x in n: next += cells[y * side + x] if x < side and y < side else "."
	side = n
	cells = next
	_shown()
	App.stage.fit()
func _put(p: Vector2) -> void:
	var at := (p / CELL).floor()
	if at.x < 0 or at.y < 0 or at.x >= side or at.y >= side: return
	cells[int(at.y) * side + int(at.x)] = block
	_still.queue_redraw()
func _shown() -> void:
	redraw()
	App.selected_changed.emit()
func _remember() -> void:
	_past.append([side, cells])
	if _past.size() > 60: _past.pop_front()
func back() -> void:
	if not _past: return
	var was: Array = _past.pop_back()
	side = was[0]
	cells = was[1]
	_shown()
	App.stage.fit()

func tap(p: Vector2, _reach: float) -> void:
	App.select("chip/")
	if not Rect2(0, 0, side * CELL, side * CELL).has_point(p): return
	_remember()
	_put(p)
	_shown()
func grab(p: Vector2, _reach: float) -> bool:
	if not Rect2(0, 0, side * CELL, side * CELL).has_point(p): return false
	_remember()
	_put(p)
	_last = p
	return true
var _last := Vector2.ZERO
func drag(p: Vector2) -> void:
	for i in 6: _put(_last.lerp(p, (i + 1) / 6.0))
	_last = p
func drop(_p: Vector2) -> void: _shown()
func tools() -> Array: return [{ id = "back", label = "Undo a stroke", icon = "undo", run = back }]

func _draw_back(p: Pen) -> void:
	p.rect(&"floor", bounds().grow(4000), Look.shade(Look.c.floor, 0.02 if Look.night else -0.03))
	p.rect(&"plastic", home(), Color("#2f6b4f"), 10, 1.5, 12)
	p.rect(&"steel", home().grow(-14), Color("#20242d"), 4)
func _draw_still(p: Pen) -> void:
	var heat: Array = report().heat
	for i in cells.length():
		var r := Rect2(Vector2(i % side, i / side) * CELL, Vector2.ONE * CELL).grow(-1.2)
		var colour := Color(INK[cells[i]])
		p.rect(&"plastic", r, colour, 3, 0.8)
		var dark := Color(Look.shade(colour, -0.3), 0.8)
		match cells[i]: # a small drawing, so nobody has to go by colour alone
			"F": p.rect(&"plastic", r.grow(-9), dark, 3)
			"s": for x: float in [6.0, 21.0]: p.rect(&"plastic", Rect2(r.position + Vector2(x, 10), Vector2(11, 18)), dark, 2)
			"c": for y in 4: p.rect(&"plastic", Rect2(r.position + Vector2(6, 6 + y * 7), Vector2(26, 4)), dark, 1)
			"g": for x in 3: for y in 3: p.rect(&"plastic", Rect2(r.position + Vector2(6 + x * 9, 6 + y * 9), Vector2(7, 7)), dark, 1)
			"e": p.circle(r.get_center(), 9, dark)
		var over: float = heat[i] / ChipsPart.COOL if heat else 0.0
		if over > 1.0: p.rect(&"glass", r, Color(Look.c.warn, clampf((over - 1.0) * 1.1 + 0.25, 0, 0.8)), 3)

class_name Stage extends Node2D
## Holds the views, moves the camera and turns mouse and touch into taps, drags, pans and pinches.

var views: Dictionary = {}
var now: View
var free := Rect2(0, 0, 1280, 800) ## the part of the screen no panel covers
var brush := Callable() ## while set, a tap or a stroke calls brush(id) for whatever it touches, and nothing is selected or moved
var _fingers: Dictionary = {} # index -> screen position
var _start := Vector2.ZERO
var _moved := false
var _grabbed := false
var _pressed := false
var _pinch := 0.0
var _goal_at := Vector2.ZERO
var _goal_zoom := 1.0
var _gliding := false
var _drawn_zoom := 0.0

func _ready() -> void:
	App.stage = self
	for dir in ResourceLoader.list_directory("res://views"):
		var file := "res://views/" + dir.trim_suffix("/") + "/view.gd"
		if not dir.ends_with("/") or not ResourceLoader.exists(file): continue
		var v: View = load(file).new()
		v.name = dir.trim_suffix("/")
		v.visible = false
		v.set_process(false)
		views[String(v.name)] = v
		add_child(v)
	get_viewport().size_changed.connect(_refit)
	Player.setting_changed.connect(func(_n: String) -> void: if now: now.redraw())
	App.game.restored.connect(func() -> void: if now: now.enter({}); now.redraw())

func order() -> Array:
	var out := views.values()
	out.sort_custom(func(a: View, b: View) -> bool: return a.order() < b.order())
	return out

func go(name: String, where := {}) -> void:
	if not views.has(name): return
	if now and now != views[name]:
		_let_go()
		now.leave()
		now.visible = false
		now.set_process(false)
	var fresh: bool = now != views[name]
	now = views[name]
	App.view = name
	now.visible = true
	now.set_process(true)
	now.enter(where)
	if fresh or where.get("fit", false): fit(false)
	if fresh: App.select("")
	App.view_changed.emit()

# ---------- camera ----------

func set_free(r: Rect2) -> void:
	if r == free: return
	free = r
	if now: now.resized()
	_refit()
func _refit() -> void: if now and now.framed: fit(true)

func fit(glide := true) -> void:
	look_at_box(now.home(), glide)
	now.framed = true

func look_at_box(r: Rect2, glide := true, most := INF) -> void:
	var z := minf(minf(free.size.x / r.size.x, free.size.y / r.size.y), most)
	_goal_zoom = clampf(z, now.zooms().x, now.zooms().y)
	_goal_at = r.get_center()
	now.framed = false
	_gliding = glide and not Player.get_set("calm")
	if not _gliding: now.zoom = _goal_zoom; now.at = _goal_at
	_place()

func show_thing(id: String) -> void:
	for v: View in [now] + order():
		if v and v.bring(id):
			if v != now: go(v.name); v.bring(id)
			var r := v.place_of(id)
			if r.size != Vector2.ZERO:
				var seen := Rect2(to_mm(free.position), free.size / now.zoom)
				if not seen.encloses(r) or r.size.x * now.zoom < 60: look_at_box(r.grow(maxf(r.size.x, r.size.y) * 0.4 + 60), true, maxf(now.zoom, 1.2 if v.name == "rack" else 0.0) if ":" in id or r.size.x < 100 else INF)
			return

func to_mm(screen: Vector2) -> Vector2: return (screen - free.get_center()) / now.zoom + now.at
func to_screen(mm: Vector2) -> Vector2: return (mm - now.at) * now.zoom + free.get_center()

func _place() -> void:
	now.position = free.get_center() - now.at * now.zoom
	now.scale = Vector2.ONE * now.zoom
	if absf(now.zoom - _drawn_zoom) > _drawn_zoom * 0.2: _drawn_zoom = now.zoom; now.redraw() # edges and small text follow the zoom

func _zoom_at(screen: Vector2, by: float) -> void:
	var under := to_mm(screen)
	now.zoom = clampf(now.zoom * by, now.zooms().x, now.zooms().y)
	now.at = under - (screen - free.get_center()) / now.zoom
	_moved_by_hand()

func step_zoom(by: float) -> void: _zoom_at(free.get_center(), by)
## A push with the arrow keys.
func step(way: Vector2) -> void:
	now.at += way * 60 / now.zoom
	_moved_by_hand()

func _moved_by_hand() -> void:
	var b := now.bounds()
	now.at = now.at.clamp(b.position, b.end)
	now.framed = false
	_gliding = false
	_place()

func _process(dt: float) -> void:
	if not now or not _gliding: return
	var t := 1 - exp(-dt * Look.k.camera)
	now.zoom = exp(lerpf(log(now.zoom), log(_goal_zoom), t))
	now.at = now.at.lerp(_goal_at, t)
	if absf(now.zoom / _goal_zoom - 1) < 0.002 and now.at.distance_to(_goal_at) * now.zoom < 0.4: now.zoom = _goal_zoom; now.at = _goal_at; _gliding = false
	_place()

# ---------- mouse and fingers ----------

func _reach(touch: bool) -> float: return (22.0 if touch else 5.0) / now.zoom

func _unhandled_input(e: InputEvent) -> void:
	if not now: return
	if e is InputEventScreenTouch:
		if e.pressed: _down(e.index, e.position, true)
		else: _up(e.index, e.position, true, e.canceled)
	elif e is InputEventScreenDrag: _move(e.index, e.position, true)
	elif e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION: return # a finger, already handled above
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if e.pressed: _zoom_at(e.position, pow(1.13 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.13, e.factor if e.factor else 1.0))
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: _down(-1, e.position, false)
			else: _up(-1, e.position, false, false)
		elif e.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			if e.pressed: _down(-2, e.position, false)
			else: _fingers.erase(-2)
	elif e is InputEventMouseMotion:
		if _fingers.is_empty(): now.hover(to_mm(e.position), _reach(false))
		else: _move(_fingers.keys()[0], e.position, false)
	elif e is InputEventMagnifyGesture: _zoom_at(e.position, e.factor)
	elif e is InputEventPanGesture:
		now.at += e.delta * 12 / now.zoom
		_moved_by_hand()

func _down(i: int, p: Vector2, _touch: bool) -> void:
	_fingers[i] = p
	if _fingers.size() == 1:
		_start = p
		_moved = i == -2 # the right and middle button only pan
		_grabbed = false
		_pressed = true
	else: # a second finger: whatever was held is put back, and this is a pinch
		if _grabbed and not brush.is_valid(): now.cancel()
		_grabbed = false
		_moved = true
		_pinch = _spread()

func _spread() -> float: return maxf(20, _fingers.values()[0].distance_to(_fingers.values()[1]))

func _move(i: int, p: Vector2, touch: bool) -> void:
	if not _fingers.has(i): return
	var was: Vector2 = _fingers[i]
	if _fingers.size() >= 2:
		var mid: Vector2 = (_fingers.values()[0] + _fingers.values()[1]) / 2
		_fingers[i] = p
		var next: Vector2 = (_fingers.values()[0] + _fingers.values()[1]) / 2
		now.at -= (next - mid) / now.zoom
		_zoom_at(next, _spread() / _pinch)
		_pinch = _spread()
		return
	_fingers[i] = p
	if not _moved:
		if p.distance_to(_start) < (9.0 if touch else 4.0): return
		_moved = true
		if brush.is_valid():
			_grabbed = _brush(_start, touch)
			if _grabbed: _brush_to = _start
		else: _grabbed = now.grab(to_mm(_start), _reach(touch))
		was = _start
	if _grabbed and brush.is_valid():
		for n in 8: _brush(_brush_to.lerp(p, (n + 1) / 8.0), touch)
		_brush_to = p
		return
	if _grabbed: now.drag(to_mm(p))
	else:
		now.at -= (p - was) / now.zoom
		_moved_by_hand()

func _up(i: int, p: Vector2, touch: bool, cancelled: bool) -> void:
	if not _fingers.has(i): return
	_fingers.erase(i)
	if not _fingers.is_empty(): return
	if brush.is_valid():
		if not _moved and _pressed and not cancelled: _brush(p, touch)
		App.game.end_group()
	elif _grabbed:
		if cancelled: now.cancel()
		else: now.drop(to_mm(p))
	elif not _moved and _pressed and not cancelled: now.tap(to_mm(p), _reach(touch))
	_grabbed = false
	_pressed = false

var _brush_to := Vector2.ZERO
func _brush(p: Vector2, touch: bool) -> bool:
	var id := now.pick(to_mm(p), _reach(touch))
	return id != "" and brush.call(id)

func _let_go() -> void:
	if _grabbed and not brush.is_valid(): now.cancel()
	_grabbed = false
	_fingers.clear()

func _notification(what: int) -> void: if what == NOTIFICATION_APPLICATION_FOCUS_OUT and now: _let_go()

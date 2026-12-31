class_name RackDoor extends RefCounted
## The door in front of a rack: a frame with fine holes, so the machines breathe and their lights shine through.
## Take it by its edge and swing it, or tap it. It is never in the way: reaching for a machine behind it opens it.

const X := -124.0 ## where it hangs
const WIDE := Catalog.W + 248.0
const OPEN := 1.75 ## radians: just past a right angle, so it stands clear of the rack
const EDGE := 44.0 ## the part your hand takes

var view: RackView
var _swings: Dictionary = {} # rack id -> Spring, 0 shut, OPEN open
var _pulled := false

static var _mesh: ImageTexture

func _init(of: RackView) -> void: view = of

func swing() -> Spring:
	if not _swings.has(view.rack_id): _swings[view.rack_id] = Spring.new(0, 30)
	return _swings[view.rack_id]
func is_open() -> bool: return swing().goal > 0
func open(yes := true) -> void:
	if is_open() == yes: return
	swing().goal = OPEN if yes else 0.0
	App.felt.emit("lid", view.rack_id, 0.6 if yes else 1.0)
	App.view_changed.emit() # the button beside the view changes its word
func box() -> Rect2: return Rect2(X, -18, WIDE, view.height() + 46)

## Is a hand here on the door itself, and not on what is behind it?
func under(p: Vector2, reach: float) -> bool:
	if view.face != "front": return false
	var b := box()
	if p.y < b.position.y or p.y > b.end.y: return false
	var far := X + WIDE * cos(swing().x)
	if swing().x < 1.2: return p.x > far - maxf(EDGE, reach) and p.x < far + minf(reach, 12)
	return p.x > minf(far, X) - reach * 0.5 and p.x < X + 10

## A hand reaches for something in the rack.
func make_way(p: Vector2) -> void: if view.face == "front" and not is_open() and box().has_point(p): open()

func grab(p: Vector2, reach: float) -> bool:
	_pulled = under(p, reach)
	return _pulled
func held() -> bool: return _pulled
func drag(p: Vector2) -> void:
	var s := swing()
	s.jump(clampf(acos(clampf((p.x - X) / WIDE, cos(OPEN), 1)), 0, OPEN))
	s.goal = s.x
func drop() -> void:
	_pulled = false
	var s := swing()
	var yes := s.x > OPEN * 0.4
	s.goal = OPEN if yes else 0.0
	App.felt.emit("lid", view.rack_id, 0.6)
	App.view_changed.emit()

func step(dt: float) -> bool:
	var s := swing()
	if _pulled: return true
	var moves := s.step(dt)
	if s.x < 0: s.x = 0; s.v = absf(s.v) * 0.2 # it meets the frame
	return moves

func draw(p: Pen) -> void: if view.seen == "front": paint(p, view.units(), Look.paint(view.rack(), Look.c.frame), swing().x)

# ---------- drawing ----------

static func _holes() -> ImageTexture:
	if _mesh: return _mesh
	var size := Vector2i(24, 42) # two rows of round holes, 6 mm apart, four pixels to a hole's radius
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y: for x in size.x:
		var near := INF
		for hy in range(-1, 4): for hx in range(-1, 3):
			near = minf(near, Vector2(x + 0.5, y + 0.5).distance_to(Vector2(hx * 24.0 + (12.0 if hy % 2 else 0.0), hy * 21.0)))
		img.set_pixel(x, y, Color(1, 1, 1, clampf(near - 9.2, 0, 1)))
	img.generate_mipmaps()
	_mesh = ImageTexture.create_from_image(img)
	return _mesh

## `angle` is how far it has swung open, in radians.
static func paint(p: Pen, units: int, colour: Color, angle := 0.0) -> void:
	var h := units * Catalog.U + 46
	var c := cos(angle)
	var frame := Look.shade(colour, 0.05 - 0.1 * sin(angle))
	if angle > 0.02 and angle < 1.5 and p.shading and Look.k.shadow > 0: # its shadow falls into the rack
		p.rect(&"hole", Rect2(X, -18, WIDE * minf(1, c + 0.12), h), Color(Look.c.shadow, 0.22 * sin(angle)))
	if absf(c) > 0.03:
		p.push(Vector2(X, -18), Vector2(c, 1))
		var glass := Rect2(30, 30, WIDE - 74, h - 60)
		var mesh := Look.shade(colour, -0.1 if Look.bright(colour) else 0.12)
		p.push(glass.position, Vector2(0.25, 0.25))
		p.to.draw_texture_rect(_holes(), Rect2(Vector2.ZERO, glass.size * 4), true, Color(mesh, 0.9 if Look.k.outline == 0 else 0.4))
		p.pop()
		# four sides around it, and a stiff bar halfway
		p.rect(&"enamel", Rect2(0, 0, 30, h), frame, 5, 0.8, 4)
		p.rect(&"enamel", Rect2(WIDE - 44, 0, 44, h), frame, 5, 0.8, 4)
		p.rect(&"enamel", Rect2(26, 0, WIDE - 66, 30), frame, 1, 0.8)
		p.rect(&"enamel", Rect2(26, h - 30, WIDE - 66, 30), frame, 1, 0.8)
		if c > 0: # the handle folds into its dish, with a lock above it
			var at := Vector2(WIDE - 22, h * 0.45)
			p.rect(&"plastic", Rect2(at - Vector2(13, 62), Vector2(26, 124)), Look.shade(frame, -0.3), 11, -0.8)
			p.rect(&"steel", Rect2(at - Vector2(7, 38), Vector2(14, 92)), Look.c.rail, 6, 1, 3)
			p.circle(at - Vector2(0, 50), 6, Look.c.solder)
			p.rect(&"hole", Rect2(at - Vector2(1.2, 54), Vector2(2.4, 8)), Look.c.hole, 1)
		else: for y: float in [h * 0.12, h * 0.45, h * 0.88]: p.rect(&"steel", Rect2(WIDE - 34, y, 16, 34), Look.c.rail, 2, 0.8) # the bolts, on its inner side
		p.pop()
	# hinges, and the thickness of the door once it stands open
	if angle > 0.25: p.rect(&"enamel", Rect2(X + WIDE * c - (0.0 if c < 0 else 10.0), -18, 10 * sin(angle), h), Look.shade(frame, 0.12), 2, 0.6)
	for y: float in [0.1, 0.5, 0.9]: p.rect(&"steel", Rect2(X - 5, h * y - 38, 10, 40), Look.c.rail, 4, 0.9)

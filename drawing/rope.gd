class_name Rope extends RefCounted
## A cable: points joined by links of fixed length, pulled down by gravity and held at one or both ends. In mm.

var p := PackedVector2Array()
var was := PackedVector2Array()
var link: float
var n: int
var a: Variant ## where the first end is held, or null when it hangs free
var b: Variant
var held := -1 ## the point a hand has hold of
var hand := Vector2.ZERO
var _still := 0

func _init(from: Vector2, to: Vector2, slack := 1.08, extra := 50.0) -> void:
	var length := from.distance_to(to) * slack + extra
	n = clampi(roundi(length / 36), 8, 30)
	link = length / n
	for i in n + 1:
		var t := float(i) / n
		p.append(from.lerp(to, t) + Vector2(0, sin(PI * t) * length * 0.18))
	was = p.duplicate()
	a = from
	b = to
	for i in 40: step(1 / 60.0, true)
	_still = 0

func ends(from: Variant, to: Variant) -> void:
	if from != a or to != b: _still = 0
	a = from
	b = to
func wake() -> void: _still = 0
func grab(i: int, at: Vector2) -> void:
	held = i
	hand = at
	_still = 0
func let_go() -> void: held = -1; _still = 0

## How far the hand pulls beyond what the cable allows, towards whichever end is tightest. Points to that end.
func stretch() -> Dictionary:
	if held < 0: return { by = 0.0, first = true }
	var one := hand.distance_to(a) - held * link if a != null else 0.0
	var two := hand.distance_to(b) - (n - held) * link if b != null else 0.0
	return { by = maxf(one, two), first = one > two }

func step(dt: float, force := false) -> bool:
	if _still > 40 and not force: return false
	var h := minf(dt, 1 / 40.0)
	var g := Vector2(0, 5200 * h * h)
	for i in n + 1:
		var v := (p[i] - was[i]) * 0.965
		was[i] = p[i]
		p[i] += v + g
	for k in 14:
		_pin()
		for i in n:
			var d := p[i + 1] - p[i]
			var l := maxf(d.length(), 0.001)
			d *= (l - link) / l / 2
			p[i] += d
			p[i + 1] -= d
	_pin()
	var moved := 0.0
	for i in n + 1: moved = maxf(moved, p[i].distance_to(was[i]))
	_still = _still + 1 if moved < 0.1 else 0
	return true

func _pin() -> void:
	if a != null: p[0] = a
	if b != null: p[n] = b
	if held >= 0: p[held] = hand

## A smooth line through the points.
func curve() -> PackedVector2Array:
	var out := PackedVector2Array([p[0]])
	for i in range(1, n):
		var from := (p[i - 1] + p[i]) / 2 if i > 1 else p[0]
		var to := (p[i] + p[i + 1]) / 2 if i < n - 1 else p[n]
		for s in range(1, 5):
			var t := s / 4.0
			out.append(from.lerp(p[i], t).lerp(p[i].lerp(to, t), t))
	return out

func nearest(at: Vector2) -> int:
	var best := 1
	for i in range(1, n): if p[i].distance_squared_to(at) < p[best].distance_squared_to(at): best = i
	return best

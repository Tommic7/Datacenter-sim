class_name Spring extends RefCounted
## A value that settles. The look gives it its character, the weight of the thing its speed: a switch darts, a battery takes its time.
## Takes the same path at any frame rate. Snaps at once when the player prefers less movement.

var x := 0.0
var goal := 0.0
var v := 0.0
var kilos := 10.0

func _init(at := 0.0, weight := 10.0) -> void:
	x = at
	goal = at
	kilos = weight

func jump(to: float) -> void:
	x = to
	goal = to
	v = 0.0

## Returns true while it still moves.
func step(dt: float) -> bool:
	if Player.get_set("calm"): jump(goal); return false
	var w: float = TAU * Look.k.hz * clampf(pow(10.0 / maxf(kilos, 1), 0.25), 0.55, 1.4)
	var z: float = Look.k.damp
	var d := x - goal
	if z >= 1:
		var b := v + w * d
		x = goal + (d + b * dt) * exp(-w * dt)
		v = (v - w * b * dt) * exp(-w * dt)
	else:
		var f := w * sqrt(1 - z * z)
		var b := (v + z * w * d) / f
		var e := exp(-z * w * dt)
		x = goal + e * (d * cos(f * dt) + b * sin(f * dt))
		v = e * (v * cos(f * dt) - (d * f + z * w * b) * sin(f * dt))
	if absf(goal - x) < 0.001 and absf(v) < 0.02: jump(goal); return false
	return true

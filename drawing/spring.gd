class_name Spring extends RefCounted
## A value that settles softly. Snaps at once when the player prefers less motion.

var x := 0.0
var goal := 0.0
var v := 0.0
var stiffness: float
var damping: float

func _init(at := 0.0, k := 170.0, d := 22.0) -> void:
	x = at
	goal = at
	stiffness = k
	damping = d

func jump(to: float) -> void:
	x = to
	goal = to
	v = 0.0

## Returns true while it still moves.
func step(dt: float) -> bool:
	if Player.get_set("calm"): jump(goal); return false
	for i in 4:
		v += ((goal - x) * stiffness - v * damping) * dt / 4
		x += v * dt / 4
	if absf(goal - x) < 0.001 and absf(v) < 0.01: jump(goal); return false
	return true

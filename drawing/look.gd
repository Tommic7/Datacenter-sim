class_name Look
## Every colour in the game. Drawing and interface both read Look.c, so switching the look changes all of it at once.
## The player's own paint always wins over these. To add a look, add an entry to LOOKS: only the colours that differ.

const DAY := {
	wall = "#dfe4ec", floor = "#f1f3f6", line = "#d3d8e1", ink = "#232733", soft = "#565d6d",
	panel = "#ffffff", sunken = "#f0f2f6", accent = "#a8327e", on_accent = "#ffffff", tint = "#f6e6f0",
	room_wall = "#8792a6", room_floor = "#f1f3f6", frame = "#3a404c", deep = "#232730", face = "#e6e8ec",
	feed_a = "#1b87a0", feed_b = "#d2650f", copper = "#4577c9", carrier = "#e0a928", fibre = "#a8327e",
	live = "#3ccf8a", warn = "#ff9b2f", off = "#5e6573", warn_ink = "#a04c00", good_ink = "#17704a",
	dark_face = "#434956", bay = "#3b414d", rail = "#6d7483", trolley = "#2f62b5", metal = "#c6cad2", hole = "#14171d", brass = "#d8b45a",
	latch_compute = "#4b86e6", latch_storage = "#e3a52f", latch_gpu = "#45b37d", shadow = "#121620",
	cold = "#4a9fdc", mild_air = "#d5e6ea", mild = "#f2bd45", hot = "#e0523c", cabinet = "#eceef1", engine = "#4d6b5a",
}
const NIGHT := {
	wall = "#1d212b", floor = "#2a2f3b", line = "#3b4150", ink = "#eceef4", soft = "#aab1c1",
	panel = "#2a2f3b", sunken = "#363c4a", accent = "#ee8fcb", on_accent = "#2a1522", tint = "#463145",
	room_wall = "#5d6679", room_floor = "#2a2f3b", frame = "#3d4351", deep = "#171a21", face = "#b9bec9",
	warn_ink = "#ffb87a", good_ink = "#7fe0b3",
}
const LOOKS := {
	clean = { name = "Clean", day = {}, night = {} },
	blueprint = {
		name = "Blueprint",
		day = { wall = "#dce8f7", floor = "#e9f1fb", line = "#b7cbe6", room_floor = "#e9f1fb", room_wall = "#3e6bb0", frame = "#2c4a7c", deep = "#1b2f52", face = "#f4f8fe", dark_face = "#3b5a8f", bay = "#2c4a7c", rail = "#6f8fc2", accent = "#1f5fbf", tint = "#dce9fb" },
		night = { wall = "#0f2342", floor = "#17305a", line = "#2f4f86", panel = "#17305a", sunken = "#21406f", room_floor = "#17305a", room_wall = "#7fa6e0", frame = "#24437a", deep = "#0b1a33", face = "#a9c2e8", accent = "#8fc0ff", on_accent = "#0f2342", tint = "#264a80" },
	},
}

const PAINTS := { Graphite = "#2f333b", Navy = "#27364f", White = "#e6e8ec", Silver = "#c3c8cf", Blue = "#2f62b5", Sky = "#8fb7e0", Forest = "#2f6b4f", Mint = "#a9d4bd", Mustard = "#dca83a", Brick = "#b4483a", Plum = "#6b3f73", Sand = "#d8cdb8" }

static var c: Dictionary = {} ## name -> Color
static var night := false

static func use(look: String, at_night: bool) -> void:
	night = at_night
	var set: Dictionary = LOOKS.get(look, LOOKS.clean)
	var from := DAY.merged(set.day, true)
	if at_night: from = from.merged(NIGHT, true).merged(set.night, true)
	for k in from: c[k] = Color(from[k])

## The player's paint on a thing, or the colour it has by itself.
static func paint(thing: Dictionary, own: Color) -> Color: return Color.from_string(thing.get("paint", ""), own) if thing.get("paint") else own
## Air of this many degrees: blue is cold, pale is comfortable, yellow is warm, red is too hot.
static func heat(degrees: float) -> Color:
	var stops := [[17.0, c.cold], [24.0, c.mild_air], [31.0, c.mild], [41.0, c.hot]]
	for i in range(1, stops.size()):
		if degrees < stops[i][0]: return (stops[i - 1][1] as Color).lerp(stops[i][1], clampf(inverse_lerp(stops[i - 1][0], stops[i][0], degrees), 0, 1))
	return c.hot
static func bright(x: Color) -> bool: return x.get_luminance() > 0.3
## Dark text on a light part, light text on a dark one.
static func ink_on(x: Color) -> Color: return Color("#232733") if bright(x) else Color("#f1f3f6")
static func shade(x: Color, by: float) -> Color: return x.lerp(Color.BLACK if by < 0 else Color.WHITE, absf(by))

## A cable's colour says what it carries.
static func cable(game: Game, k: Dictionary) -> Color:
	var own: Color
	match k.type:
		"power":
			var side := "A"
			for ref: String in [k.a, k.b]: if game.gear.owner(ref).get("side"): side = game.gear.owner(ref).side
			own = c.feed_b if side == "B" else c.feed_a
		"fibre": own = c.carrier if [k.a, k.b].any(func(r: String) -> bool: return game.kind(game.gear.owner(r)).source != "") else c.fibre
		_: own = c.copper
	return paint(k, own)

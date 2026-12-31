class_name Look
## Every colour, corner and strength in the game. Look.c holds the colours, Look.k how things are drawn and how they move.
## Drawing and interface read only these, so switching the look changes all of it at once. The player's own paint always wins.
## A look is one entry in LOOKS: only what differs from the first one. It never changes the rules, or where things are.

const LOOKS := {
	daylight = { name = "Daylight", about = "Calm, light and close to the real thing.",
		c = {
			# the room
			wall = "#dfe4ec", floor = "#f1f3f6", line = "#d3d8e1", skirting = "#bcc3d0", room_wall = "#8792a6", room_floor = "#f1f3f6", grid = "#00000000",
			# the interface
			ink = "#232733", soft = "#565d6d", panel = "#ffffff", sunken = "#f0f2f6", accent = "#a8327e", on_accent = "#ffffff", tint = "#f6e6f0", warn_ink = "#a04c00", good_ink = "#17704a",
			# racks and the trolley
			frame = "#3a404c", deep = "#232730", rail = "#6d7483", castor = "#20242d", hub = "#8a919f", trolley = "#2f62b5", deck = "#4a505d",
			# machines
			face = "#e6e8ec", dark_face = "#434956", bay = "#3b414d", metal = "#c6cad2", vent = "#14171d", strip = "#4f5663", screen = "#171a21", screen_ink = "#a9efd0", tape = "#fbfbf8", tape_ink = "#2b2f38",
			latch_compute = "#4b86e6", latch_storage = "#e3a52f", latch_gpu = "#45b37d",
			# ports and plugs
			hole = "#14171d", socket = "#20232b", outlet = "#626877", pin = "#e8e9ec", jack = "#bdbfc6", brass = "#d8b45a", rubber = "#292d36", clear = "#e0e2e6",
			# what it means. These keep their hue in every look
			feed_a = "#1b87a0", feed_b = "#d2650f", copper = "#4577c9", carrier = "#e0a928", fibre = "#a8327e", live = "#3ccf8a", warn = "#ff9b2f", off = "#5e6573",
			cold = "#4a9fdc", mild_air = "#d5e6ea", mild = "#f2bd45", hot = "#e0523c", ## air
			engine = "#4d6b5a", ## a generator
			sky = "#bcd9ee", sky_low = "#eef3f3", dusk = "#f0a878", night_sky = "#1c2740", hill = "#a9c3ae", grass = "#8fb08f", stream = "#7fb4cf", brick = "#d9d3c8", roof = "#5b6270", panel_glass = "#26406b", sun = "#ffd873", moon = "#e8edf6", window = "#ffd58a", ## outside
			shadow = "#121620", outline = "#000000", lamp = "#8ca8f2", ## lamp: the light of the pool
		},
		k = {
			corner = 1.0, ## how round: 1 is as drawn
			outline = 0.0, ## width of the line around solid parts, in mm
			shade = 0.5, shadow = 0.26, grain = 0.25, sheen = 0.3, glow = 0.45, pool = 0.0, ## strengths, 0 to 1. pool: a lamp above the rack in a dark room
			vent = "slot", ## slot, line or dot
			cable = 1.0, ## how thick
			hz = 2.6, damp = 1.0, camera = 11.0, bounce = 0.08, ## movement: springs per second; damp 1 stops dead, less swings past
		} },
	after_hours = { name = "After hours", about = "The lights are off and the machines glow.",
		c = {
			wall = "#232838", floor = "#2b3142", line = "#353c4d", skirting = "#343b4f", room_wall = "#5d6679", room_floor = "#2b3142",
			ink = "#eceef4", soft = "#b3bacb", panel = "#30374a", sunken = "#414a62", accent = "#ee8fcb", on_accent = "#2f0b22", tint = "#513a55", warn_ink = "#ffb87a", good_ink = "#7fe0b3",
			frame = "#343a49", deep = "#10131a", rail = "#545c6e", castor = "#0d0f15", hub = "#545c6e", trolley = "#31549a", deck = "#3a4152",
			face = "#5b6376", dark_face = "#2f3644", bay = "#232935", metal = "#525a6d", vent = "#0b0d12", strip = "#3a4152", screen = "#0b0d12", screen_ink = "#7ff0c0", tape = "#c9cdd8", tape_ink = "#1b1f2b",
			latch_compute = "#4f8cf0", latch_storage = "#e8ab38", latch_gpu = "#4bc78b",
			hole = "#0b0d12", socket = "#141821", outlet = "#4d5567", pin = "#aeb4c2", jack = "#868d9d", clear = "#aeb4c2",
			feed_a = "#2aa3bf", feed_b = "#e87a22", copper = "#5b8ee6", carrier = "#ecb53a", fibre = "#d160a8", live = "#4df0a2", warn = "#ffa63f", off = "#3c4354", shadow = "#000000",
		},
		k = { shade = 0.35, shadow = 0.42, grain = 0.15, sheen = 0.2, glow = 1.0, pool = 0.6, hz = 2.2, camera = 9.5 } },
	metal = { name = "Real metal", about = "Brushed aluminium, black powder coat and a concrete floor.",
		c = {
			wall = "#c3c7cb", floor = "#a3a7ab", line = "#8f9397", skirting = "#7c8085", room_wall = "#6f747a", room_floor = "#b4b8bb",
			ink = "#1d2024", soft = "#484d53", panel = "#f0f1f2", sunken = "#dcdfe2", accent = "#1c5a92", tint = "#d5e2ee", warn_ink = "#8a4100", good_ink = "#12593a",
			frame = "#26282c", deep = "#131417", rail = "#9a9ea4", castor = "#17181b", hub = "#a5a9ae", trolley = "#8d9298", deck = "#3a3d42",
			face = "#c6c9cd", dark_face = "#33363b", bay = "#2a2c30", metal = "#b3b7bc", vent = "#0d0e10", strip = "#2f3237", screen = "#0f1214", screen_ink = "#8ce8c4",
			latch_compute = "#3a6fc4", latch_storage = "#c98f22", latch_gpu = "#3a9a6a", jack = "#c9ccd1", shadow = "#000000",
			feed_a = "#15788f", feed_b = "#c25a0a", copper = "#3c69b5", fibre = "#962c70",
		},
		k = { shade = 0.85, shadow = 0.38, grain = 0.7, sheen = 0.8, glow = 0.55, hz = 2.3 } },
	cosy = { name = "Warm and cosy", about = "A lamp, green walls and a wooden floor.",
		c = {
			wall = "#40574c", floor = "#8a6544", line = "#74533a", skirting = "#e0d3bb", room_wall = "#6d8478", room_floor = "#a47c56",
			ink = "#f7efe0", soft = "#cdc6b4", panel = "#2f3f38", sunken = "#40544a", accent = "#f4bd6a", on_accent = "#33220a", tint = "#4d5136", warn_ink = "#ffc08a", good_ink = "#9fe0b6",
			frame = "#5d4030", deep = "#241a16", rail = "#a98a62", castor = "#241a16", hub = "#c9a87c", trolley = "#a5562f", deck = "#4a3428",
			face = "#e9ddc6", dark_face = "#5b5048", bay = "#463c36", metal = "#d3c3a6", vent = "#2a201b", strip = "#5b5048", screen = "#241a16", screen_ink = "#ffcf86", tape = "#fdf6e6", tape_ink = "#3a2b20",
			latch_compute = "#6f9fc0", latch_storage = "#e0a23f", latch_gpu = "#7bb285", hole = "#1c1411", socket = "#2f2621", outlet = "#8a7663", jack = "#d8cbb2", rubber = "#33291f",
			feed_a = "#3a9aa8", feed_b = "#dd7a34", copper = "#6d93cf", carrier = "#ecb53a", fibre = "#c4619b", live = "#7fdc9a", off = "#75695d", shadow = "#1a100a", lamp = "#ffc071",
		},
		k = { corner = 1.3, shade = 0.45, shadow = 0.34, grain = 0.35, sheen = 0.25, glow = 0.7, pool = 0.9, hz = 2.1, camera = 9.5 } },
	blueprint = { name = "Blueprint", about = "A technical drawing you can build in.",
		c = {
			wall = "#1f4a86", floor = "#1b4279", line = "#3a67a6", skirting = "#1f4a86", room_wall = "#2b5ca6", room_floor = "#1b4279", grid = "#2b5794",
			ink = "#f2f7ff", soft = "#b9d0ee", panel = "#17386a", sunken = "#22508f", accent = "#ffd166", on_accent = "#17305a", tint = "#34557f", warn_ink = "#ffc489", good_ink = "#8ff0c0",
			frame = "#24539a", deep = "#193f76", rail = "#2b5ca6", castor = "#193f76", hub = "#9cc4ff", trolley = "#24539a", deck = "#24539a",
			face = "#2a5ba4", dark_face = "#214d8f", bay = "#1c4580", metal = "#2d60ab", vent = "#bcd4f4", strip = "#214d8f", screen = "#143362", screen_ink = "#ffffff", tape = "#f2f7ff", tape_ink = "#17386a",
			latch_compute = "#9cc4ff", latch_storage = "#ffd166", latch_gpu = "#8ff0c0",
			hole = "#12305c", socket = "#173a6d", outlet = "#2d60ab", pin = "#d5e5fb", jack = "#4a7cc4", brass = "#d5e5fb", rubber = "#173a6d", clear = "#9cc4ff",
			sky = "#1f4a86", sky_low = "#2b5ca6", dusk = "#34557f", night_sky = "#12305c", hill = "#24539a", grass = "#1b4279", stream = "#5fd9f0", brick = "#2a5ba4", roof = "#214d8f", panel_glass = "#12305c", engine = "#2a5ba4", mild_air = "#4a7cc4",
			feed_a = "#5fd9f0", feed_b = "#ffa45c", copper = "#9cc4ff", carrier = "#ffd166", fibre = "#ff9bd6", live = "#8ff0c0", warn = "#ffb25c", off = "#6f95c9", outline = "#d5e5fb",
		},
		k = { corner = 0.35, outline = 1.1, shade = 0.0, shadow = 0.0, grain = 0.0, sheen = 0.0, glow = 0.0, vent = "line", cable = 0.7, hz = 3.4, camera = 15.0, bounce = 0.0 } },
	retro = { name = "Retro 1990s", about = "Beige boxes, square corners and a teal wall.",
		c = {
			wall = "#6fa3a0", floor = "#b7b3a6", line = "#9d998b", skirting = "#54504a", room_wall = "#7d7869", room_floor = "#c6c2b4",
			ink = "#16181d", soft = "#2a2d36", panel = "#d3d1ca", sunken = "#bfbdb5", accent = "#1d2f86", tint = "#b9c0dc", warn_ink = "#7a2f00", good_ink = "#0c4a27",
			frame = "#c9c1a9", deep = "#33312b", rail = "#8f8a7b", castor = "#2c2a26", hub = "#a39d8b", trolley = "#7d7869", deck = "#4c4a43",
			face = "#e0d9c3", dark_face = "#a49d88", bay = "#cbc3ab", metal = "#c5bda5", vent = "#3a3730", strip = "#a49d88", screen = "#1c2a1f", screen_ink = "#8dff9a", tape = "#ffffff", tape_ink = "#16181d",
			latch_compute = "#6c86b8", latch_storage = "#b08a3e", latch_gpu = "#5b9674", outlet = "#8a8472",
			feed_a = "#1f7f86", feed_b = "#c0562a", copper = "#5a5f9e", carrier = "#d8a52a", fibre = "#a0417f", live = "#35d64a", warn = "#ff8a1f", off = "#6d6758",
		},
		k = { corner = 0.25, shade = 0.75, shadow = 0.3, grain = 0.5, sheen = 0.15, glow = 0.35, cable = 1.1, hz = 2.6 } },
	contrast = { name = "High contrast", about = "Black, white and yellow, with a line around everything.",
		c = {
			wall = "#000000", floor = "#0d0d0d", line = "#5a5a5a", skirting = "#000000", room_wall = "#3a3a3a", room_floor = "#0d0d0d",
			ink = "#ffffff", soft = "#d6d6d6", panel = "#000000", sunken = "#262626", accent = "#ffe100", on_accent = "#000000", tint = "#3b3500", warn_ink = "#ffb05c", good_ink = "#5dffa8",
			frame = "#1c1c1c", deep = "#000000", rail = "#4a4a4a", castor = "#000000", hub = "#ffffff", trolley = "#1c1c1c", deck = "#1c1c1c",
			face = "#2b2b2b", dark_face = "#141414", bay = "#000000", metal = "#3a3a3a", vent = "#cfcfcf", strip = "#1c1c1c", screen = "#000000", screen_ink = "#ffffff", tape = "#ffffff", tape_ink = "#000000",
			latch_compute = "#6fb1ff", latch_storage = "#ffe100", latch_gpu = "#5dffa8", hole = "#000000", socket = "#000000", outlet = "#3a3a3a", pin = "#ffffff", jack = "#8a8a8a", brass = "#ffe100", rubber = "#000000", clear = "#ffffff",
			sky = "#000000", sky_low = "#0d0d0d", dusk = "#262626", night_sky = "#000000", hill = "#1c1c1c", grass = "#0d0d0d", stream = "#3fe0ff", brick = "#2b2b2b", roof = "#141414", panel_glass = "#000000", engine = "#2b2b2b", mild_air = "#5a5a5a",
			feed_a = "#3fe0ff", feed_b = "#ff8c1a", copper = "#6fb1ff", carrier = "#ffe100", fibre = "#ff7ad1", live = "#5dffa8", warn = "#ff8c1a", off = "#808080", outline = "#ffffff",
		},
		k = { corner = 0.6, outline = 1.3, shade = 0.0, shadow = 0.0, grain = 0.0, sheen = 0.0, glow = 0.0, vent = "line", cable = 1.0, hz = 3.0, camera = 14.0, bounce = 0.0 } },
	toy_box = { name = "Toy box", about = "Chunky, bright and a little bouncy.",
		c = {
			wall = "#bfe0ee", floor = "#f7e6c4", line = "#ecd4a6", skirting = "#ffffff", room_wall = "#e8604c", room_floor = "#f7e6c4",
			ink = "#2b2f55", soft = "#50557a", panel = "#fffaf0", sunken = "#f3ead8", accent = "#c4283f", tint = "#fdeaea", warn_ink = "#96470a", good_ink = "#1b6b48",
			frame = "#e8604c", deep = "#4a2f4a", rail = "#f3b13e", castor = "#2b2f55", hub = "#f3b13e", trolley = "#3f9e7c", deck = "#2b2f55",
			face = "#fff4df", dark_face = "#4f6fc4", bay = "#3c4a85", metal = "#ffd98a", vent = "#2b2f55", strip = "#4f6fc4", screen = "#2b2f55", screen_ink = "#a6f5c9", tape = "#ffffff", tape_ink = "#2b2f55",
			latch_compute = "#57b6f2", latch_storage = "#ffc23d", latch_gpu = "#5fcf8e",
			hole = "#23264a", socket = "#2b2f55", outlet = "#8d9be0", pin = "#ffd98a", jack = "#fff4df", rubber = "#2b2f55", clear = "#ffffff",
			feed_a = "#1f9fb8", feed_b = "#f07a26", copper = "#4c7ff0", carrier = "#ffc23d", fibre = "#d655a6", live = "#4fdc8c", off = "#8d90b5", shadow = "#2b2f55",
		},
		k = { corner = 2.6, shade = 0.16, shadow = 0.2, grain = 0.0, sheen = 0.1, glow = 0.25, vent = "dot", cable = 1.45, hz = 2.8, damp = 0.55, camera = 12.0, bounce = 0.35 } },
}

const PAINTS := { Graphite = "#2f333b", Navy = "#27364f", White = "#e6e8ec", Silver = "#c3c8cf", Blue = "#2f62b5", Sky = "#8fb7e0", Forest = "#2f6b4f", Mint = "#a9d4bd", Mustard = "#dca83a", Brick = "#b4483a", Plum = "#6b3f73", Sand = "#d8cdb8" }

static var c: Dictionary = {} ## name -> Color
static var k: Dictionary = {} ## name -> number or word, see the first look
static var night := false ## is this a dark look?
static var now := ""

static func use(look: String) -> void:
	if not LOOKS.has(look): look = "daylight"
	now = look
	k = LOOKS.daylight.k.merged(LOOKS[look].k, true)
	var from: Dictionary = LOOKS.daylight.c.merged(LOOKS[look].c, true)
	for name: String in from: c[name] = Color(from[name])
	night = not bright(c.panel)

## The player's paint on a thing, or the colour it has by itself.
static func paint(thing: Dictionary, own: Color) -> Color: return Color.from_string(thing.get("paint", ""), own) if thing.get("paint") else own
## Air of this many degrees: blue is cold, pale is comfortable, yellow is warm, red is too hot.
static func heat(degrees: float) -> Color:
	var stops := [[17.0, c.cold], [24.0, c.mild_air], [31.0, c.mild], [41.0, c.hot]]
	for i in range(1, stops.size()):
		if degrees < stops[i][0]: return (stops[i - 1][1] as Color).lerp(stops[i][1], clampf(inverse_lerp(stops[i - 1][0], stops[i][0], degrees), 0, 1))
	return c.hot
static func net(id: int) -> Color: return Color.from_ok_hsl(fposmod(0.62 + id * 0.0619, 1.0), 0.62, 0.68 if night else 0.52) ## the dot of a network
static func bright(x: Color) -> bool: return x.srgb_to_linear().get_luminance() > 0.19
## Dark text on a light part, light text on a dark one.
static func ink_on(x: Color) -> Color: return Color("#1d2027") if x.srgb_to_linear().get_luminance() > 0.19 else Color("#f6f7f9")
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

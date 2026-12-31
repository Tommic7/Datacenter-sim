class_name Stuff
## What parts are made of: a faint grain and a soft sheen, laid over a colour that is already there.
## Textures (grain) and roughness (sheen) are two switches in the settings. A look says how strong they are:
## Look.k.grain and Look.k.sheen, 0 to 1. Felt, not seen: you should not be able to point at it.
## Look.k.made changes what something is made of: { floor = "wood" }.

## For each stuff: grain strength, the size of one picture in mm, and what sort of grain. Then the sheen:
## strength, how rough it is (0 a sharp light, 1 a wide soft one), how uneven, and how strong the upright
## bands of light are that brushed metal shows across its brushing.
## Not in the list means perfectly flat, like a hole.
const SORTS := {
	&"enamel": { grain = 0.12, size = Vector2(48, 48), sort = "speckle", sheen = 0.2, rough = 0.6, uneven = 0.05, bands = 0.0 }, # powder coat
	&"face": { grain = 0.12, size = Vector2(48, 48), sort = "speckle", sheen = 0.2, rough = 0.6, uneven = 0.05, bands = 0.0 }, # the front or rear plate of a machine
	&"steel": { grain = 0.16, size = Vector2(190, 34), sort = "brushed", sheen = 0.38, rough = 0.35, uneven = 0.1, bands = 0.2 },
	&"plastic": { grain = 0.08, size = Vector2(34, 34), sort = "speckle", sheen = 0.13, rough = 0.85, uneven = 0.0, bands = 0.0 },
	&"rubber": { grain = 0.18, size = Vector2(40, 40), sort = "speckle", sheen = 0.06, rough = 1.0, uneven = 0.0, bands = 0.0 },
	&"glass": { grain = 0.0, size = Vector2(100, 100), sort = "", sheen = 0.32, rough = 0.12, uneven = 0.0, bands = 0.0 },
	&"wall": { grain = 0.1, size = Vector2(420, 420), sort = "plaster", sheen = 0.0, rough = 1.0, uneven = 0.0, bands = 0.0 },
	&"floor": { grain = 0.11, size = Vector2(360, 360), sort = "plaster", sheen = 0.0, rough = 1.0, uneven = 0.0, bands = 0.0 },
	# only by way of Look.k.made
	&"wood": { grain = 0.3, size = Vector2(2600, 700), sort = "brushed", sheen = 0.0, rough = 1.0, uneven = 0.0, bands = 0.0 },
	&"concrete": { grain = 0.06, size = Vector2(1000, 1000), sort = "cloud", sheen = 0.0, rough = 1.0, uneven = 0.0, bands = 0.0 },
}
const N := 256 ## a grain picture is N x N
const SHEEN := Vector2i(128, 64)
const SHEEN_WIDE := 420.0 ## mm before the unevenness of a sheen repeats

static var _made: Dictionary = {}

## Lays the stuff over a box that was just filled with `colour`. Pen.rect does this for every part.
static func over(p: Pen, stuff: StringName, r: Rect2, colour: Color, radius := 0.0) -> void:
	stuff = Look.k.made.get(stuff, stuff)
	var s: Dictionary = SORTS.get(stuff, {})
	if s.is_empty() or colour.a < 0.99: return
	var small := minf(r.size.x, r.size.y)
	if small < 5 or small < p.px * 8: return # too small to show anything
	if p.grain and s.grain > 0 and Look.k.grain > 0:
		# once a dot is much finer than a pixel the picture averages out to nothing, so do not draw it at all
		if p.px < s.size.y / N * 6: _lay(p, _grain(s.sort), r, radius, Rect2(r.position / s.size, r.size / s.size), s.grain * Look.k.grain)
	if p.sheen and s.sheen > 0 and Look.k.sheen > 0:
		var edge := 0.5 / SHEEN.y # keeps the top from mixing with the bottom
		_lay(p, _sheen(stuff), r, radius, Rect2(r.position.x / SHEEN_WIDE, edge, r.size.x / SHEEN_WIDE, 1 - edge * 2), s.sheen * Look.k.sheen)

## `from` is the piece of the picture to use, where 1 is the whole picture. It repeats.
static func _lay(p: Pen, picture: Texture2D, r: Rect2, radius: float, from: Rect2, strength: float) -> void:
	radius = minf(radius, minf(r.size.x, r.size.y) / 2)
	var tint := Color(1, 1, 1, strength)
	if radius * 0.3 < p.px * 0.75: # corners too small to see: a plain box, which is much quicker
		var size := Vector2(picture.get_size())
		p.to.draw_texture_rect_region(picture, r, Rect2(from.position * size, from.size * size), tint, false, false)
		return
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 4:
		var mid := r.position + Vector2(radius if i in [0, 3] else r.size.x - radius, radius if i < 2 else r.size.y - radius)
		for n in 7:
			var at := mid + Vector2.from_angle(PI + i * PI / 2 + n * PI / 12) * radius
			points.append(at)
			uvs.append(from.position + (at - r.position) / r.size * from.size)
	p.to.draw_colored_polygon(points, tint, uvs, picture)

# ---------- the pictures, made once when first needed ----------

static func _noise(w: int, h: int, often: float, octaves: int, stretch := 1) -> Image:
	var f := FastNoiseLite.new()
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.frequency = often
	f.fractal_octaves = octaves
	f.seed = 7
	var i := f.get_seamless_image(maxi(w / stretch, 8), h, false, false, 0.25, false)
	i.convert(Image.FORMAT_L8)
	if stretch == 1: return i
	# stretched with a copy on either side, or the edges would no longer meet
	var part := i.get_size()
	var three := Image.create_empty(part.x * 3, h, false, Image.FORMAT_L8)
	for n in 3: three.blit_rect(i, Rect2i(Vector2i.ZERO, part), Vector2i(part.x * n, 0))
	three.resize(w * 3, h, Image.INTERPOLATE_CUBIC)
	return three.get_region(Rect2i(w, 0, w, h))

static func _grain(sort: String) -> Texture2D:
	if not _made.has(sort): _made[sort] = ImageTexture.create_from_image(grain_image(sort))
	return _made[sort]

## Darker and lighter dots that cancel out: white or black, as thick as they differ from the middle.
static func grain_image(sort: String) -> Image:
	var from: Image
	match sort:
		"brushed": from = _noise(N, N, 0.36, 2, 8)
		"plaster": from = _noise(N, N, 0.42, 2)
		"cloud": from = _noise(N, N, 0.12, 5)
		_: from = _noise(N, N, 0.3, 2)
	var bytes := from.get_data()
	var sum := 0.0
	for b in bytes: sum += b
	var middle := sum / bytes.size()
	var spread := 0.0
	for b in bytes: spread += absf(b - middle)
	var gain := 255.0 * 0.4 / maxf(spread / bytes.size(), 1.0) # the usual dot is 0.4 thick, whatever the noise was
	# The smaller copies are made from the greys, not from the dots, or a far wall would turn into a grey veil
	var all := PackedByteArray()
	var n := N
	while true:
		bytes = from.get_data()
		var out := PackedByteArray()
		out.resize(n * n * 4)
		for i in n * n:
			var v := (bytes[i] - middle) * gain
			var ink := 255 if v > 0 else 0
			out[i * 4] = ink
			out[i * 4 + 1] = ink
			out[i * 4 + 2] = ink
			out[i * 4 + 3] = mini(255, int(absf(v)))
		all.append_array(out)
		if n == 1: break
		n /= 2
		from.resize(n, n, Image.INTERPOLATE_BILINEAR)
	return Image.create_from_data(N, N, true, Image.FORMAT_RGBA8, all)

## One light from above on a box, from its top to its bottom: a bright band and a little shade below.
## A rough stuff spreads the band out and makes it weaker, a smooth one keeps it narrow.
static func _sheen(stuff: StringName) -> Texture2D:
	if _made.has(stuff): return _made[stuff]
	var s: Dictionary = SORTS[stuff]
	var uneven := _noise(SHEEN.x, SHEEN.y, 0.05, 3).get_data()
	var wide := lerpf(0.05, 0.42, s.rough)
	var out := PackedByteArray()
	out.resize(SHEEN.x * SHEEN.y * 4)
	for y in SHEEN.y:
		var t := (y + 0.5) / SHEEN.y
		var light := exp(-pow((t - 0.2) / wide, 2)) * lerpf(1.0, 0.6, s.rough) - 0.55 * smoothstep(0.45, 1.0, t)
		for x in SHEEN.x:
			var i := y * SHEEN.x + x
			var turn := TAU * x / SHEEN.x
			var v: float = light * (1 + s.uneven * (uneven[i] - 128) / 64.0) + s.bands * (0.6 * sin(turn * 2) + 0.4 * sin(turn * 5 + 1.3))
			var ink := 255 if v > 0 else 0
			for c in 3: out[i * 4 + c] = ink
			out[i * 4 + 3] = clampi(int(absf(v) * 255), 0, 255)
	_made[stuff] = ImageTexture.create_from_image(Image.create_from_data(SHEEN.x, SHEEN.y, false, Image.FORMAT_RGBA8, out))
	return _made[stuff]

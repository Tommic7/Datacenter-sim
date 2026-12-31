class_name DiskArt
## An opened hard disk, the screen beside it, and loose circuit boards, for the view where lost data is recovered.
## Metal has soft light and fine edges that lines and boxes can't give, so these are drawn once as a picture and kept.

const SIZE := Vector2(102, 147) ## a real 3.5 inch disk, in mm
const HUB := Vector2(51, 51) ## the middle of the plate
const R := 45.0 ## radius of the plate
const PIVOT := Vector2(84, 113) ## what the arm turns around
const ARM := 62.0
const BOARD := Rect2(8, 106, 52, 33) ## where the circuit board shows
const LOOSE := Vector2(104, 66) ## a board on the tray

static var _made: Dictionary = {}

static func _picture(key: String, size: Vector2, svg: String) -> Texture2D:
	if not _made.has(key):
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s" viewBox="0 0 %s %s">%s</svg>' % [size.x, size.y, size.x, size.y, svg], 5.0)
		img.generate_mipmaps()
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]

const CASE := '''<defs><linearGradient id="c" x2="1" y2="1"><stop offset="0" stop-color="#d9dde3"/><stop offset=".5" stop-color="#b3b9c3"/><stop offset="1" stop-color="#8d949f"/></linearGradient>
<linearGradient id="p" x2="1" y2="1"><stop offset="0" stop-color="#6d7480"/><stop offset="1" stop-color="#9aa1ac"/></linearGradient>
<linearGradient id="d" x2="1" y2="1"><stop offset="0" stop-color="#f7f8fa"/><stop offset=".3" stop-color="#b9bec8"/><stop offset=".52" stop-color="#eef0f4"/><stop offset=".72" stop-color="#a5abb7"/><stop offset="1" stop-color="#dfe2e8"/></linearGradient>
<radialGradient id="e"><stop offset="0" stop-color="#000" stop-opacity="0"/><stop offset=".93" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#20242c" stop-opacity=".5"/></radialGradient>
<linearGradient id="h" x2="1" y2="1"><stop offset="0" stop-color="#eceef2"/><stop offset="1" stop-color="#7f8794"/></linearGradient></defs>
<rect width="102" height="147" rx="5" fill="#737a86"/><rect x=".6" y=".5" width="100.800" height="145.400" rx="4.600" fill="url(#c)"/>
<path fill="none" stroke="#fff" stroke-opacity=".7" stroke-width=".7" d="M1.500 142V6q0-4.500 4.500-4.500h90"/>
<path fill="url(#p)" d="M51 3a48 48 0 0 1 48 48c0 14-3 22-3 32v53a7 7 0 0 1-7 7H69a6 6 0 0 1-6-6V101A48 48 0 1 1 51 3z"/><path fill="none" stroke="#4d535f" stroke-opacity=".7" stroke-width=".8" d="M51 3a48 48 0 0 1 48 48c0 14-3 22-3 32v53a7 7 0 0 1-7 7H69a6 6 0 0 1-6-6V101A48 48 0 1 1 51 3z"/>
<circle cx="52" cy="52.500" r="45.500" fill="#2a2f39" fill-opacity=".45"/><circle cx="51" cy="51" r="45" fill="url(#d)"/>
<g fill="#fff" fill-opacity=".34"><path d="M51 51L20 18.400A45 45 0 0 1 36 8.600zM51 51l31 32.600A45 45 0 0 1 66 93.400z"/></g><g fill="#fff" fill-opacity=".2"><path d="M51 51L12 28.500A45 45 0 0 1 20 18.400zM51 51l39 22.500A45 45 0 0 1 82 83.600z"/></g><g fill="#3d4654" fill-opacity=".1"><path d="M51 51L88 25.300A45 45 0 0 1 95 41zM51 51L14 76.700A45 45 0 0 1 7 61z"/></g>
<circle cx="51" cy="51" r="45" fill="url(#e)"/><g fill="none" stroke="#5a6270" stroke-opacity=".16" stroke-width=".35"><circle cx="51" cy="51" r="40"/><circle cx="51" cy="51" r="35"/><circle cx="51" cy="51" r="30"/><circle cx="51" cy="51" r="25"/><circle cx="51" cy="51" r="20"/></g>
<circle cx="51.600" cy="52" r="15" fill="#2a2f39" fill-opacity=".35"/><circle cx="51" cy="51" r="14.500" fill="url(#h)"/><circle cx="51" cy="51" r="11.500" fill="#aab0bb"/><circle cx="51" cy="51" r="5" fill="#6a717d"/><circle cx="51" cy="51" r="4" fill="#8f96a2"/>
<g fill="#5a616d"><circle cx="51" cy="42.700" r="1.500"/><circle cx="58.900" cy="48.400" r="1.500"/><circle cx="55.900" cy="57.700" r="1.500"/><circle cx="46.100" cy="57.700" r="1.500"/><circle cx="43.100" cy="48.400" r="1.500"/></g>
<rect x="67" y="124" width="26" height="15" rx="2.500" fill="#3b414c"/><rect x="69" y="126" width="22" height="11" rx="1.500" fill="#50576439"/><path fill="none" stroke="#c58a3a" stroke-width="2.400" stroke-linecap="round" d="M74 128q6 7 12 1"/>
<g fill="#7b828e"><circle cx="5" cy="5" r="2.200"/><circle cx="97" cy="5" r="2.200"/><circle cx="5" cy="142" r="2.200"/><circle cx="97" cy="142" r="2.200"/><circle cx="4.800" cy="98" r="2"/></g><g fill="#454b57"><path d="M3.700 4.500h2.600v1H3.700zM95.700 4.500h2.600v1h-2.600zM3.700 141.500h2.600v1H3.700zM95.700 141.500h2.600v1h-2.600zM3.500 97.500h2.600v1H3.500z"/></g>'''

const ARM_ART := '''<defs><linearGradient id="a" x2="0" y2="1"><stop offset="0" stop-color="#f1f3f6"/><stop offset="1" stop-color="#959ca8"/></linearGradient></defs>
<path fill="#1c2028" fill-opacity=".28" d="M3 12.500l44-4.500q12-2 19 1.500l12 6-6 8-14-2-55-6z"/><path fill="url(#a)" d="M2 9.600l42-4.600q14-2 22 1l12 5v9l-14 1-18-3-44-5.400z"/><path fill="#6d7480" d="M22 9.300l20-2v7.400l-20-2.700z"/><path fill="#2b303a" d="M0 8.800h6.500v4.400H0z"/><path fill="#d8b45a" d="M6.500 10.600h15v.8h-15z"/>
<circle cx="66" cy="12" r="8.500" fill="#7f8793"/><circle cx="66" cy="12" r="7.300" fill="#c9ced6"/><circle cx="66" cy="12" r="3.400" fill="#5d6471"/><path d="M63.500 11.300h5v1.400h-5z" fill="#c9ced6"/>'''

static func _board_art(burnt: bool) -> String:
	var green := "#2f5d45" if not burnt else "#3b4a37"
	return '''<rect width="52" height="33" rx="1.800" fill="#173426"/><rect x=".5" y=".4" width="51" height="31.800" rx="1.500" fill="%s"/>
<path fill="none" stroke="#5f9a77" stroke-opacity=".75" stroke-width=".5" d="M3 6h8l4 4h7M3 9h6l5 5h8M3 12h4l6 6h9M33 10h6l3-3h7M33 13h8l3-2h5M33 16h6l4 4h6M33 19h4l5 5h7M16 24v5M20 24v5M24 24v5M28 24v5"/>
<rect x="21" y="7" width="13" height="13" rx="1" fill="#22262e"/><circle cx="23.200" cy="9.200" r=".7" fill="#6b7280"/><g fill="#b9bfc9"><path d="M20 8.500h1v1h-1zM20 11h1v1h-1zM20 13.500h1v1h-1zM20 16h1v1h-1zM34 8.500h1v1h-1zM34 11h1v1h-1zM34 13.500h1v1h-1zM34 16h1v1h-1z"/></g>
<rect x="6" y="19" width="9" height="6" rx=".8" fill="#262b34"/><rect x="38" y="24" width="8" height="5" rx=".8" fill="#262b34"/><g fill="#c9a24e"><path d="M4 28.500h10v2H4z"/></g><g fill="#a88a63"><path d="M24 23h3v1.600h-3zM29 23h3v1.600h-3zM40 14h1.600v3H40zM44 14h1.600v3H44z"/></g><g fill="#d9dce2"><circle cx="3" cy="3" r="1.300"/><circle cx="49" cy="3" r="1.300"/></g>''' % green + ('''<ellipse cx="29" cy="15" rx="12" ry="9" fill="#15110d" fill-opacity=".55"/><ellipse cx="28" cy="14" rx="7" ry="5.500" fill="#0c0907" fill-opacity=".85"/><path fill="none" stroke="#0c0907" stroke-width="1.200" stroke-opacity=".7" d="M22 12l-8-5M34 17l9 6M30 9l3-7"/>''' if burnt else "")

const DUST := '''<defs><radialGradient id="g"><stop offset="0" stop-color="#6b5f50" stop-opacity=".85"/><stop offset=".6" stop-color="#776b5b" stop-opacity=".55"/><stop offset="1" stop-color="#8a7d6b" stop-opacity="0"/></radialGradient></defs>
<path fill="url(#g)" d="M20 3c8-3 16 2 17 9 4 7 1 15-5 20-7 7-18 7-24 0C0 27 0 17 5 11 8 6 13 4 20 3z"/><g fill="#574b3d"><circle cx="13" cy="13" r="1.300"/><circle cx="21" cy="9" r=".9"/><circle cx="27" cy="16" r="1.500"/><circle cx="18" cy="20" r="1.100"/><circle cx="25" cy="26" r="1.200"/><circle cx="12" cy="24" r="1"/><circle cx="31" cy="23" r=".8"/><circle cx="8" cy="18" r=".7"/><circle cx="20" cy="30" r=".8"/><circle cx="33" cy="12" r=".7"/></g><path fill="none" stroke="#5f5344" stroke-width=".5" d="M10 28q6-5 9-1t8-2M15 8q5 3 4 7"/>'''

static func disk(p: Pen) -> void: p.to.draw_texture_rect(_picture("case", SIZE, CASE), Rect2(Vector2.ZERO, SIZE), false)
static func board(p: Pen, r: Rect2, burnt := false) -> void: p.to.draw_texture_rect(_picture("burnt" if burnt else "board", Vector2(52, 33), _board_art(burnt)), r, false)
static func dust(p: Pen, at: Vector2, r: float, left: float) -> void: p.to.draw_texture_rect(_picture("dust", Vector2(40, 40), DUST), Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2), false, Color(1, 1, 1, left))

## The arm with its head `far` from the middle of the plate, as a part of the radius.
static func arm(p: Pen, far: float) -> void:
	var to_hub := HUB - PIVOT
	var d := to_hub.length()
	var rho := far * R
	var turn := acos(clampf((ARM * ARM + d * d - rho * rho) / (2 * ARM * d), -1, 1))
	p.push(PIVOT, Vector2.ONE, to_hub.angle() - turn + PI)
	p.to.draw_texture_rect(_picture("arm", Vector2(80, 24), ARM_ART), Rect2(-66, -12, 80, 24), false)
	p.pop()

## A scratch along some rings: a bright line with a dark side.
static func scratch(p: Pen, from: float, to: float, seed: int) -> void:
	var pts := PackedVector2Array()
	for i in 15: pts.append(HUB + Vector2.from_angle(2.5 + seed * 1.3 + i * 0.055) * R * lerpf(from + 0.02, to - 0.02, i / 14.0 + 0.05 * sin(i * 2.1 + seed)))
	p.to.draw_polyline(pts, Color("#3a404b"), 1.7, true)
	p.to.draw_set_transform_matrix(p._at.translated_local(Vector2(0.5, 0.6)))
	p.to.draw_polyline(pts, Color(1, 1, 1, 0.9), 0.6, true)
	p.to.draw_set_transform_matrix(p._at)

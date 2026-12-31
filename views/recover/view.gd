class_name RecoverView extends View
## The bench where lost data is recovered: a stand with four opened disks, and a screen with what they give together.
## Wipe dust with a finger, drag a disk to another place, drag a loose board onto a disk. Reading is a button.

const SCREEN := Vector2(480, 300)
const GAP := 16.0
const PER_RING := 0.09 ## seconds the arm spends on a ring

var job := ""
var _wide := false
var _held := {} # { disk | board, offset, at } or { wipe }
var _pos: Array = [] # disk -> where it is drawn
var _reading: Dictionary = {} # disk -> { t, rings }
var _cloth := Vector2.INF
var _bench: Layer
var _picture: Layer
var _top: Layer
# the screen: `new` fades in over `old`, block by block
var _old := {}
var _new := {}
var _since: Array = [] # block -> seconds since it began to appear; below 0 it waits
var _key := ""

func title() -> String: return "Lost data"
func in_dock() -> bool: return false
func part() -> RecoverPart: return game.part("recover")

func _ready() -> void:
	_bench = add_layer(_draw_bench, -5)
	_picture = add_layer(_draw_screen, 0)
	_top = add_layer(_draw_disks, 5)
	game.changed.connect(func(_w: String) -> void: if visible: _follow(); redraw())
	App.selected_changed.connect(func() -> void: if visible: redraw())

func enter(where: Dictionary) -> void:
	job = where.get("job", job)
	if not part().job(job): job = RecoverJobs.LIST[0].id
	resized()
	_pos = range(4).map(func(d: int) -> Vector2: return spot(place(d)))
	_reading = {}
	_held = {}
	_key = ""
	_old = {}
	_new = {}
	_follow()
	redraw()

func place(d: int) -> int: return part().bench(job).places.find(d)

# ---------- where things are ----------

func resized() -> void:
	var f := Vector2(App.get_tree().root.size) # the whole window, so that opening a card does not move the disks about
	var was := _wide
	_wide = f.x > f.y * 1.2
	if was != _wide and _pos: _pos = range(4).map(func(d: int) -> Vector2: return spot(place(d)))
	redraw()
func home() -> Rect2:
	var boards: bool = part().job(job).has("boards") if job else false
	return Rect2(-24, -24, SCREEN.x + 48 + 274, SCREEN.y + 92 + (78 if boards else 0)) if _wide else Rect2(-24, -24, SCREEN.x + 48, SCREEN.y + 92 + 190 + (92 if boards else 0))
func bounds() -> Rect2: return home().grow(150)
func zooms() -> Vector2: return Vector2(0.3, 6)
func spot(p: int) -> Vector2: ## the corner of a place in the stand
	if _wide: return Vector2(SCREEN.x + 44 + p % 2 * (DiskArt.SIZE.x + GAP), 4 + p / 2 * (DiskArt.SIZE.y + 34))
	return Vector2(12 + p * (DiskArt.SIZE.x + GAP), SCREEN.y + 66)
func boards() -> Array: return part().job(job).get("boards", []).filter(func(b: String) -> bool: return not part().bench(job).disks.any(func(d: Dictionary) -> bool: return d.board == b))
func board_box(i: int) -> Rect2: return Rect2(Vector2((SCREEN.x - 368 if _wide else 56) + i * (DiskArt.LOOSE.x + 24), SCREEN.y + (60 if _wide else 256)), DiskArt.LOOSE)
func disk_box(d: int) -> Rect2: return Rect2(_pos[d] if _pos else spot(place(d)), DiskArt.SIZE)

func pick(p: Vector2, reach: float) -> String:
	for d in 4: if disk_box(d).grow(minf(reach, 6)).has_point(p): return "lost-disk%d" % d
	if Rect2(Vector2.ZERO, SCREEN).grow(16).has_point(p): return "lost-file"
	return ""
func place_of(id: String) -> Rect2:
	if id == "lost-file": return Rect2(Vector2.ZERO, SCREEN)
	if id.begins_with("lost-disk"): return disk_box(id.right(1).to_int())
	if id.begins_with("lost-board"): return board_box(id.right(1).to_int())
	return Rect2()
func bring(id: String) -> bool: return visible and id.begins_with("lost-")

func tap(p: Vector2, reach: float) -> void:
	for i in boards().size(): if board_box(i).has_point(p): App.say("A board for %s. Drag it onto a disk." % RecoverPart._a(boards()[i])); return
	App.select(pick(p, reach))

# ---------- hands ----------

func grab(p: Vector2, reach: float) -> bool:
	for i in boards().size(): if board_box(i).grow(minf(reach, 8)).has_point(p):
		_held = { board = boards()[i], at = p, offset = p - board_box(i).position }
		App.felt.emit("grab", "", 0.3)
		return true
	for d in 4: if disk_box(d).has_point(p):
		var q := (p - disk_box(d).position - DiskArt.HUB) / DiskArt.R
		if part().bench(job).disks[d].dust.any(func(s: Array) -> bool: return s[3] > 0.0 and q.distance_to(Vector2(s[0], s[1])) < s[2] + reach / DiskArt.R * 0.5 + 0.1):
			_held = { wipe = d, by = clampf(reach / DiskArt.R * 0.6, 0.12, 0.3) } # a finger covers more than a mouse, so fewer strokes do
			drag(p)
			return true
		_held = { disk = d, at = p, offset = p - disk_box(d).position }
		App.felt.emit("grab", "", 0.6)
		return true
	return false
func drag(p: Vector2) -> void:
	if _held.has("wipe"):
		_cloth = p
		if part().wipe(job, _held.wipe, (p - disk_box(_held.wipe).position - DiskArt.HUB) / DiskArt.R, _held.by): App.felt.emit("wipe", "", 0.2)
	else: _held.at = p
	_top.queue_redraw()
func drop(p: Vector2) -> void:
	var h := _held
	_held = {}
	_cloth = Vector2.INF
	if p.is_finite() and h.has("disk"):
		var middle: Vector2 = p - h.offset + DiskArt.SIZE / 2
		_pos[h.disk] = p - h.offset
		for to in 4: if Rect2(spot(to), DiskArt.SIZE).grow(GAP / 2).has_point(middle) and to != place(h.disk): part().swap(job, place(h.disk), to); break
		App.felt.emit("thud", "", 0.5)
	elif p.is_finite() and h.has("board"):
		for d in 4: if disk_box(d).has_point(p):
			if App.did(part().fit(job, d, h.board), "It clicks into place, and the disk turns again."): App.felt.emit("tick", "", 0.6)
	redraw()

func tools() -> Array: return [{ id = "read", label = "Read the disks", icon = "M5 4h14v16H5zM12 8v7M9 12l3 3 3-3", run = read_all }]

## Read every disk that still has something to give.
func read_all() -> void:
	var said := ""
	var n := 0
	for d in 4:
		var r := read(d, false)
		if r.ok and r.rings: n += 1
		elif r.ok and part().dusty(job, d): said = "Dust stops the arm in place %d. Wipe the plate with your finger." % (place(d) + 1)
		elif not r.ok and not part().job(job).disks[d].get("dead", false): said = "Place %d: %s" % [place(d) + 1, r.why]
	if not n: App.say(said if said else "Every disk has given all it can.")

func read(d: int, tell := true) -> Dictionary:
	var had: int = part().bench(job).disks[d].read
	var r := part().read(job, d)
	if r.ok and r.rings: _reading[d] = { t = 0.0, had = had }
	if tell: App.did(r, r.get("said", ""))
	return r

# ---------- moving ----------

## The screen follows what the disks give. New blocks come in ring by ring, as the arm passes.
func _follow() -> void:
	if not part().job(job): return
	var f := part().file(job)
	if f.key == _key: return
	var first := _key == ""
	_key = f.key
	_old = _new
	_new = _shown(f)
	if first or not _old or Player.get_set("calm"): _old = _new
	_since = range(RecoverPart.BLOCKS).map(func(b: int) -> float: return -float(b / 3) * PER_RING if _reading else 0.0)

func _shown(f: Dictionary) -> Dictionary:
	if part().job(job).kind == "text": return { bytes = f.bytes, blocks = f.blocks }
	var img := Image.create_from_data(LostPictures.W, LostPictures.H, false, Image.FORMAT_RGB8, part().pixels(job))
	return { picture = ImageTexture.create_from_image(img), blocks = f.blocks }

func _process(dt: float) -> void:
	if not _pos: return
	var moved := false
	for d in 4:
		if _held.get("disk") == d: continue
		var to := spot(place(d))
		if _pos[d] != to:
			_pos[d] = to if Player.get_set("calm") or _pos[d].distance_to(to) < 0.3 else _pos[d].lerp(to, 1 - exp(-dt * 14))
			moved = true
	for d: int in _reading.keys():
		_reading[d].t += dt
		if _reading[d].t > PER_RING * (RecoverPart.ROWS + 3): _reading.erase(d)
		moved = true
	if moved: _top.queue_redraw()
	if _old != _new:
		var busy := false
		for b in _since.size():
			_since[b] += dt
			busy = busy or _since[b] < 0.3
		if not busy: _old = _new
		_picture.queue_redraw()

# ---------- drawing ----------

func _draw_bench(p: Pen) -> void:
	p.rect(&"wall", Rect2(-9000, -9000, 18000, 18000), Look.c.wall)
	var stand := Rect2(spot(0) - Vector2(12, 12), spot(3) + DiskArt.SIZE - spot(0) + Vector2(24, 40))
	p.rect(&"plastic", stand, Look.c.frame, 12, 1.5, 14)
	for i in 4:
		p.rect(&"hole", Rect2(spot(i), DiskArt.SIZE).grow(3), Look.c.deep, 7, -1)
		p.text(str(i + 1), spot(i) + Vector2(DiskArt.SIZE.x / 2, DiskArt.SIZE.y + 14), 15, Look.ink_on(Look.c.frame), 0, 650)
	if part().job(job).has("boards"):
		var tray := board_box(0).merge(board_box(2)).grow(8)
		p.rect(&"hole", tray, Look.c.floor, 10, -1)
		p.outline(tray, Look.c.line, 1.2, 10)
	# the screen: a thin frame on a foot
	var foot := Rect2(SCREEN.x / 2 - 60, SCREEN.y + 12, 120, 22)
	p.shape(PackedVector2Array([foot.position + Vector2(24, 0), foot.position + Vector2(96, 0), foot.position + Vector2(104, 16), foot.position + Vector2(16, 16)]), Look.shade(Look.c.frame, -0.2))
	p.rect(&"steel", Rect2(foot.position + Vector2(0, 15), Vector2(120, 7)), Look.c.frame, 3.5, 1, 6)
	p.rect(&"plastic", Rect2(Vector2.ZERO, SCREEN).grow(12), Look.c.frame, 12, 1.5, 16)
	if App.selected == "lost-file": p.outline(Rect2(Vector2.ZERO, SCREEN).grow(15), Look.c.accent, 3 * p.px, 14)

func _draw_screen(p: Pen) -> void:
	p.rect(&"glass", Rect2(Vector2.ZERO, SCREEN), Color("#10141c"), 3)
	if not _new: return
	if _new.blocks.count("") == RecoverPart.BLOCKS and _old == _new: p.text("Nothing has been read yet", SCREEN / 2, 20, Color("#8d97aa"), 0, 500)
	elif _new.has("picture"): _draw_picture(p)
	else: _draw_words(p)

func _alpha(b: int) -> float: return 1.0 if _old == _new else smoothstep(0.0, 0.3, _since[b])

func _draw_picture(p: Pen) -> void:
	var from := Vector2(LostPictures.W, LostPictures.H) / Vector2(RecoverPart.ACROSS, RecoverPart.BLOCKS / RecoverPart.ACROSS)
	var to := SCREEN / Vector2(RecoverPart.ACROSS, RecoverPart.BLOCKS / RecoverPart.ACROSS)
	for s: Dictionary in [_old, _new] if _old != _new else [_new]:
		if s.blocks.count("") == 0 and s == _new and _old == _new: p.to.draw_texture_rect(s.picture, Rect2(Vector2.ZERO, SCREEN), false); return
		for b in RecoverPart.BLOCKS:
			if s.blocks[b] == "": continue
			var i := Vector2(b % RecoverPart.ACROSS, b / RecoverPart.ACROSS)
			p.to.draw_texture_rect_region(s.picture, Rect2(i * to, to), Rect2(i * from, from), Color(1, 1, 1, _alpha(b) if s == _new else 1.0))

func _draw_words(p: Pen) -> void:
	var n := part().size(job)
	var bytes := PackedByteArray()
	for b in RecoverPart.BLOCKS: bytes.append_array((_new if _alpha(b) > 0.5 else _old).bytes.slice(b * n, (b + 1) * n))
	var size := 17.0
	var y := 26.0
	for line in Bits.read({ type = "text", bytes = bytes }).split("\n"):
		var now := ""
		for word: String in line.split(" "):
			while Pen.width(word, size, 450) > SCREEN.x - 48: # a long row of dots where nothing is known
				var k := word.length()
				while Pen.width(word.left(k), size, 450) > SCREEN.x - 48: k -= 4
				p.text(word.left(k), Vector2(24, y), size, Color("#dfe6f2"), -1, 450)
				y += 23
				word = word.substr(k)
			if now and Pen.width(now + " " + word, size, 450) > SCREEN.x - 48:
				p.text(now, Vector2(24, y), size, Color("#dfe6f2"), -1, 450)
				y += 23
				now = word
			else: now = now + " " + word if now else word
		p.text(now, Vector2(24, y), size, Color("#dfe6f2"), -1, 450)
		y += 23
		if y > SCREEN.y - 10: return

func _draw_disks(p: Pen) -> void:
	if not _pos: return
	var list := range(4)
	if _held.has("disk"): list.erase(_held.disk)
	for d: int in list: _draw_disk(p, d, _pos[d], false)
	var b := boards()
	for i in b.size(): if _held.get("board") != b[i]: _draw_board(p, b[i], board_box(i).position)
	if _held.has("disk"): _draw_disk(p, _held.disk, _held.at - _held.offset, true)
	if _held.has("board"):
		p.rect(&"plastic", Rect2(_held.at - _held.offset, DiskArt.LOOSE), Color.TRANSPARENT, 3, 0, 14)
		_draw_board(p, _held.board, _held.at - _held.offset)
	if _cloth.is_finite(): # a folded cloth under the finger
		p.rect(&"plastic", Rect2(_cloth - Vector2(17, 12), Vector2(34, 24)), Color("#f4f6fa"), 6, 1, 8)
		p.line(_cloth + Vector2(-12, -3), _cloth + Vector2(13, -5), Color("#cdd4e0"), 1.2)
		p.line(_cloth + Vector2(-13, 4), _cloth + Vector2(11, 3), Color("#cdd4e0"), 1.2)

func _draw_board(p: Pen, name: String, at: Vector2) -> void:
	DiskArt.board(p, Rect2(at, DiskArt.LOOSE))
	p.rect(&"plastic", Rect2(at + Vector2(6, 47), Vector2(92, 15)), Color("#fbfbf8"), 2)
	p.text(name, at + Vector2(52, 54.5), 12.5, Color("#2b2f38"), 0, 650)

func _draw_disk(p: Pen, d: int, at: Vector2, held: bool) -> void:
	var b: Dictionary = part().bench(job).disks[d]
	if held: p.rect(&"steel", Rect2(at, DiskArt.SIZE), Color.TRANSPARENT, 6, 0, 26)
	p.push(at)
	DiskArt.disk(p)
	DiskArt.board(p, DiskArt.BOARD, b.board == "burnt")
	p.rect(&"plastic", Rect2(11, 127, 46, 9), Color("#fbfbf8"), 1.2)
	p.text(part().model(job, d), Vector2(34, 131.5), 6.6, Color("#2b2f38"), 0, 650)
	var far := 1.12 # the arm rests beside the plate
	var upto := RecoverPart.ROWS
	if _reading.has(d):
		var t: float = _reading[d].t / PER_RING
		upto = int(t)
		far = RecoverPart.ring(0) - (RecoverPart.ring(0) - RecoverPart.INNER) * clampf(t / RecoverPart.ROWS, 0, 1)
		if t > RecoverPart.ROWS: far = lerpf(RecoverPart.INNER, 1.12, smoothstep(0, 1, (t - RecoverPart.ROWS) / 3))
	var width := (RecoverPart.OUTER - RecoverPart.INNER) / RecoverPart.ROWS * DiskArt.R
	for r in RecoverPart.ROWS: # rings that have been read shine a little
		if b.read >> r & 1 and (r <= upto or _reading.get(d, {}).get("had", 0) >> r & 1): p.to.draw_arc(DiskArt.HUB, RecoverPart.ring(r) * DiskArt.R, 0, TAU, 90, Color(Look.c.live, 0.3), width * 0.8, true)
	var bad := part().scratched(job, d)
	var r0 := 0
	while r0 < RecoverPart.ROWS:
		if not bad >> r0 & 1: r0 += 1; continue
		var r1 := r0
		while bad >> (r1 + 1) & 1: r1 += 1
		DiskArt.scratch(p, RecoverPart.ring(r0) + 0.02, RecoverPart.ring(r1) - 0.02, d + r0)
		r0 = r1 + 1
	for s: Array in b.dust: if s[3] > 0.0: DiskArt.dust(p, DiskArt.HUB + Vector2(s[0], s[1]) * DiskArt.R, s[2] * DiskArt.R * 1.35, minf(1, 0.25 + s[3] * 0.75))
	DiskArt.arm(p, far)
	if b.out: p.rect(&"glass", Rect2(Vector2.ZERO, DiskArt.SIZE), Color(Look.c.deep, 0.62), 6); p.text("Left out", DiskArt.SIZE / 2, 15, Color("#eef1f6"), 0, 650)
	if App.selected == "lost-disk%d" % d: p.outline(Rect2(Vector2.ZERO, DiskArt.SIZE).grow(2.5), Look.c.accent, 3 * p.px, 7)
	p.pop()

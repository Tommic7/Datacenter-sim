class_name RecoverPart extends Part
## Recovering lost data: people bring four disks, and the player gets back what was on them. All of it is optional.
## The disks hold real bytes and the picture on the screen is worked out from them, so there is nothing to fake: a
## block of a missing disk comes from the XOR of the other three, and disks in the wrong order give a jumbled picture.
## The jobs are in rules/recover/jobs.gd. A disk is known by its number in the job, 0 to 3; a place in the stand too.
## happened: "recovered" { job, name, what } when a file is given back for the first time.

const N := 4
const ROWS := 12 ## rings on a disk. Ring r of all four disks together is three blocks of the file and their XOR
const BLOCKS := ROWS * (N - 1)
const ACROSS := 9 ## blocks side by side in a picture
const OUTER := 0.94 ## the first ring, as a part of the plate's radius
const INNER := 0.42
const ALL := (1 << ROWS) - 1

var _true: Dictionary = {} # job -> the bytes every disk really held
var _seen: Dictionary = {} # what file() last said

func order() -> int: return 60
func fresh() -> Dictionary: return { jobs = {}, done = [] } ## jobs: id -> { places, disks: [{ dust, board, read, out }] }

func loaded() -> void:
	_seen = {}
	data.done = data.done.filter(func(j: Variant) -> bool: return j is String and job(j))
	for id: Variant in data.jobs.keys(): if not (id is String and job(id) and _sound(data.jobs[id])): data.jobs.erase(id)
## Wiping and reading are not moves on the board: undo leaves them alone.
func undone(was: Dictionary) -> void: game.state.parts[id] = was

func _sound(j: Variant) -> bool:
	if not (j is Dictionary and j.get("places") is Array and j.get("disks") is Array and j.disks.size() == N): return false
	var places: Array = j.places.duplicate()
	if not places.all(func(x: Variant) -> bool: return x is int): return false
	places.sort()
	return places == [0, 1, 2, 3] and j.disks.all(func(d: Variant) -> bool:
		return d is Dictionary and d.get("board") is String and d.get("read") is int and d.get("out") is bool and d.get("dust") is Array and d.dust.all(func(s: Variant) -> bool:
			return s is Array and s.size() == 4 and s.all(func(v: Variant) -> bool: return v is float and is_finite(v))))

# ---------- the jobs ----------

func job(j: String) -> Dictionary:
	for x in RecoverJobs.LIST: if x.id == j: return x
	return {}
func done(j: String) -> bool: return j in data.done
## Who is waiting now: three at a time, the easier ones first.
func waiting() -> Array: return RecoverJobs.LIST.filter(func(x: Dictionary) -> bool: return not done(x.id)).slice(0, 3)
func finished() -> Array: return RecoverJobs.LIST.filter(func(x: Dictionary) -> bool: return done(x.id))

## The job as it is on the bench. Taking one on costs nothing, and it can be left halfway.
func bench(j: String) -> Dictionary:
	if not data.jobs.has(j):
		var x := job(j)
		data.jobs[j] = {
			places = x.get("at", [0, 1, 2, 3]).duplicate(),
			disks = x.disks.map(func(d: Dictionary) -> Dictionary: return {
				dust = d.get("dust", []).map(func(s: Array) -> Array: return [float(s[0]), float(s[1]), float(s[2]), 1.0]), # the last: how much is left
				board = "burnt" if d.get("board", false) else "", read = 0, out = false }) }
	return data.jobs[j]
func again(j: String) -> void: ## as it was brought in
	data.jobs.erase(j)
	game.touch("recover")

func model(j: String, d: int) -> String: return job(j).disks[d].get("model", "HX-40 rev C")
func year(j: String, d: int) -> int: return job(j).old_year if job(j).disks[d].get("old", false) else job(j).year
func in_place(j: String, place: int) -> int: return bench(j).places[place]

# ---------- one disk ----------

static func ring(r: int) -> float: return lerpf(OUTER, INNER, r / float(ROWS - 1))
## The rings that dust still covers, as bits.
func dusty(j: String, d: int) -> int:
	var out := 0
	for s: Array in bench(j).disks[d].dust:
		if s[3] <= 0.0: continue
		for r in ROWS: if absf(Vector2(s[0], s[1]).length() - ring(r)) < s[2] + 0.01: out |= 1 << r
	return out
func scratched(j: String, d: int) -> int:
	var out := 0
	for r: int in job(j).disks[d].get("scratch", []): out |= 1 << r
	return out
## Why it does not turn, or "".
func stuck(j: String, d: int) -> String:
	if job(j).disks[d].get("dead", false): return "Its motor is stuck for good. The other three have to do without it."
	if bench(j).disks[d].board == "burnt": return "Its circuit board is burnt. It needs one from the same model."
	return ""

## A cloth over the plate, `at` as a part of the radius. True when it took dust away.
func wipe(j: String, d: int, at: Vector2, by := 0.12) -> bool:
	var hit := false
	for s: Array in bench(j).disks[d].dust:
		if s[3] > 0.0 and at.distance_to(Vector2(s[0], s[1])) < s[2] + 0.1:
			s[3] = 0.0 if s[3] - by < 0.01 else s[3] - by
			hit = true
	if hit: game.touch("recover")
	return hit

## Read what can be read. Dust never hurts the disk: the arm stops in front of it.
func read(j: String, d: int) -> Dictionary:
	var b: Dictionary = bench(j).disks[d]
	var why := stuck(j, d)
	if why: return Game.no(why)
	var dust := dusty(j, d)
	var was: int = b.read
	b.read = was | (ALL & ~dust & ~scratched(j, d))
	game.touch("recover")
	var said := "Read, all of it."
	if dust: said = "The arm stops at the dust. Wipe the plate, then read it again."
	elif scratched(j, d): said = "Read, except where it is scratched. The other disks can fill that in."
	return Game.yes({ rings = b.read & ~was, said = said })

func fit(j: String, d: int, board: String) -> Dictionary:
	if board not in job(j).get("boards", []): return Game.no("There is no such board here.")
	var b: Dictionary = bench(j).disks[d]
	if job(j).disks[d].get("dead", false): return Game.no("A new board does not help. The motor itself is stuck.")
	if b.board != "burnt": return Game.no("This disk has a good board already.")
	if board != model(j, d): return Game.no("That board is for %s, and this disk is %s. Nothing broke." % [_a(board), _a(model(j, d))])
	b.board = board
	game.touch("recover")
	return Game.yes()
static func _a(m: String) -> String: return ("an " if m[0] in "AEFHILMNORSX" else "a ") + m

func swap(j: String, a: int, b: int) -> void: ## two places
	var p: Array = bench(j).places
	var x: int = p[a]
	p[a] = p[b]
	p[b] = x
	game.touch("recover")
func leave_out(j: String, d: int, out: bool) -> void:
	bench(j).disks[d].out = out
	game.touch("recover")

# ---------- the file ----------

func size(j: String) -> int: ## bytes in one block, whole eights
	return LostPictures.W * LostPictures.H * 3 / BLOCKS if job(j).kind == "picture" else ceili(job(j).file.to_utf8_buffer().size() / float(BLOCKS) / 8.0) * 8

func _file(j: String, which := "file") -> PackedByteArray: # in the order of the blocks
	var x := job(j)
	if x.kind == "text":
		var t: PackedByteArray = x.file.to_utf8_buffer()
		while t.size() < size(j) * BLOCKS: t.append(32)
		return t
	var from := LostPictures.bytes(x[which])
	var out := PackedByteArray()
	var wide := LostPictures.W / ACROSS * 3
	var high := LostPictures.H * ACROSS / BLOCKS
	for b in BLOCKS: for y in high:
		var at := ((b / ACROSS * high + y) * LostPictures.W * 3) + b % ACROSS * wide
		out.append_array(from.slice(at, at + wide))
	return out

static func _xor(list: Array) -> PackedByteArray:
	var a: PackedInt64Array = list[0].to_int64_array()
	for k in range(1, list.size()):
		var b: PackedInt64Array = list[k].to_int64_array()
		for i in a.size(): a[i] ^= b[i]
	return a.to_byte_array()

static func parity(row: int) -> int: return N - 1 - row % N ## the place that holds the XOR of the others

func _held(j: String) -> Array: # disk -> its bytes: ring after ring
	if not _true.has(j):
		var made := func(file: PackedByteArray) -> Array:
			var n := size(j)
			var out := range(N).map(func(_i: int) -> PackedByteArray: return PackedByteArray())
			for r in ROWS:
				var blocks := range(N - 1).map(func(i: int) -> PackedByteArray: return file.slice((r * (N - 1) + i) * n, (r * (N - 1) + i + 1) * n))
				var i := 0
				for d in N:
					if d == parity(r): out[d].append_array(_xor(blocks))
					else: out[d].append_array(blocks[i]); i += 1
			return out
		var disks: Array = made.call(_file(j))
		for d in N: if job(j).disks[d].get("old", false): disks[d] = made.call(_file(j, "other"))[d]
		_true[j] = disks
	return _true[j]

## What the four disks give together, as they stand now: { bytes, blocks, whole }. blocks: "read", "worked" (worked out from
## the other three) or "" (not there yet). whole: it is really what was lost.
func file(j: String) -> Dictionary:
	var b := bench(j)
	var key := str([j, b.places, b.disks.map(func(d: Dictionary) -> int: return 0 if d.out else d.read)])
	if _seen.get("key") == key: return _seen
	var n := size(j)
	var held := _held(j)
	var none := PackedByteArray()
	none.resize(n)
	var out := PackedByteArray()
	var blocks := []
	for r in ROWS:
		var got := range(N).map(func(p: int) -> PackedByteArray: # by place
			var d: int = b.places[p]
			return held[d].slice(r * n, (r + 1) * n) if not b.disks[d].out and b.disks[d].read >> r & 1 else PackedByteArray())
		for p in N:
			if p == parity(r): continue
			if got[p]: out.append_array(got[p]); blocks.append("read"); continue
			var rest := got.filter(func(x: PackedByteArray) -> bool: return not x.is_empty())
			out.append_array(_xor(rest) if rest.size() == N - 1 else none)
			blocks.append("worked" if rest.size() == N - 1 else "")
	_seen = { key = key, bytes = out, blocks = blocks, whole = "" not in blocks and out == _file(j) }
	return _seen

## Rings of which all four blocks are known, but do not add up: a disk is old.
func odd(j: String) -> int:
	var b := bench(j)
	if b.disks.any(func(d: Dictionary) -> bool: return d.out): return 0
	var n := size(j)
	var out := 0
	for r in ROWS:
		if not b.disks.all(func(d: Dictionary) -> bool: return d.read >> r & 1): continue
		var sum := _xor(range(N).map(func(d: int) -> PackedByteArray: return _held(j)[d].slice(r * n, (r + 1) * n)))
		if sum.count(0) != sum.size(): out += 1
	return out

## The picture as pixels for an Image: three bytes each, row by row.
func pixels(j: String) -> PackedByteArray:
	var from: PackedByteArray = file(j).bytes
	var out := PackedByteArray()
	var wide := LostPictures.W / ACROSS * 3
	var high := LostPictures.H * ACROSS / BLOCKS
	for y in LostPictures.H: for x in ACROSS:
		var at := (y / high * ACROSS + x) * wide * high + y % high * wide
		out.append_array(from.slice(at, at + wide))
	return out
func words(j: String) -> String: return Bits.read({ type = "text", bytes = file(j).bytes })

func give_back(j: String) -> Dictionary:
	if done(j): return Game.no("You gave this back already.")
	if not file(j).whole: return Game.no("It is not whole yet.")
	data.done.append(j)
	game.money.earn(job(j).pay)
	game.touch("recover")
	game.happened.emit("recovered", { job = j, name = job(j).who, what = job(j).what })
	return Game.yes({ said = job(j).thanks })

## One thing to try next, for who asks. It never does it for them.
func hint(j: String) -> String:
	var b := bench(j)
	if file(j).whole: return "It is whole. You can give it back."
	for d in N:
		var x: Dictionary = b.disks[d]
		if x.out and not job(j).disks[d].get("old", false): return "The disk of place %d is left out, but it is a good one." % (b.places.find(d) + 1)
		if x.board == "burnt": return "The disk in place %d is a %s. Look for a board with exactly that name." % [b.places.find(d) + 1, model(j, d)]
	for d in N: if dusty(j, d): return "There is dust on the plate in place %d. Wipe it with your finger." % (b.places.find(d) + 1)
	for d in N: if not stuck(j, d) and b.disks[d].read != ALL & ~scratched(j, d): return "The disk in place %d has not been read yet." % (b.places.find(d) + 1)
	for d in N: if job(j).disks[d].get("old", false) and not b.disks[d].out: return "The disks do not agree with each other. One stopped years before the others. Leave that one out."
	return "Everything has been read, but it is jumbled. Try the disks in another order."

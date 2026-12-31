class_name Disks extends RefCounted
## Four small disks that hold one message together, so any one of them can fail. Real disk arrays work the same way (RAID 5).
## A stripe is three blocks of data and their XOR, three bytes each, and the XOR moves to another disk every stripe.
## A disk is the bytes on it, or null when it is pulled. A blank one is simply short, and rebuilding makes it longer.
## Nothing else is remembered, so what you read back is always worked out from what is on the disks.

const N := 4
const B := 3
const D := B * (N - 1)
const MOST := 4000 ## bytes

var type := "text"
var length := 0
var disks: Array = [PackedByteArray(), PackedByteArray(), PackedByteArray(), PackedByteArray()]

## From the text in a save. Anything may come in.
static func from_text(s: Variant) -> Disks:
	var a := Disks.new()
	var p := str(s).split("/")
	if p.size() > 0 and p[0] in Bits.TYPES: a.type = p[0]
	if p.size() > 1 and p[1].is_valid_int(): a.length = clampi(p[1].to_int(), 0, MOST)
	for i in N:
		var h := p[i + 2] if p.size() > i + 2 else ""
		if h == "x": a.disks[i] = null; continue
		var b := h.hex_decode() if h.length() % 2 == 0 and h.length() <= MOST * 2 and (h == "" or h.is_valid_hex_number()) and not h.begins_with("-") else PackedByteArray()
		a.disks[i] = b.slice(0, mini(a.stripes(), b.size() / B) * B)
	return a
func to_text() -> String: return "/".join([type, str(length)] + disks.map(func(d: Variant) -> String: return "x" if d == null else d.hex_encode()))

func stripes() -> int: return ceili(length / float(D))
static func parity(stripe: int) -> int: return N - 1 - stripe % N ## the disk that holds the XOR
static func others(d: int) -> Array: return range(N).filter(func(x: int) -> bool: return x != d)
func block(d: int, s: int) -> PackedByteArray: ## empty if it is not there
	return disks[d].slice(s * B, (s + 1) * B) if disks[d] != null and disks[d].size() >= (s + 1) * B else PackedByteArray()
func _xor(ds: Array, s: int) -> PackedByteArray: # empty if one of them is missing
	var out := PackedByteArray([0, 0, 0])
	for d: int in ds:
		var b := block(d, s)
		if not b: return b
		for k in B: out[k] ^= b[k]
	return out

func store(m: Dictionary) -> void: ## a pulled disk stays out, so its share is not written
	var src: PackedByteArray = m.bytes.slice(0, MOST)
	type = m.type
	length = src.size()
	var full: Array = range(N).map(func(_i: int) -> PackedByteArray: var b := PackedByteArray(); b.resize(stripes() * B); return b)
	for s in stripes():
		var i := 0
		for d: int in others(parity(s)):
			for k in B:
				var at := s * D + i * B + k
				var v := src[at] if at < length else 0
				full[d][s * B + k] = v
				full[parity(s)][s * B + k] ^= v
			i += 1
	for d in N: if disks[d] != null: disks[d] = full[d]

## { bytes, worked, lost }: worked counts the blocks worked out from the other disks, lost those nobody can tell.
func open() -> Dictionary:
	var out := PackedByteArray()
	out.resize(stripes() * D)
	var worked := 0
	var lost := 0
	for s in stripes():
		var i := -1
		for d: int in others(parity(s)):
			i += 1
			if s * D + i * B >= length: continue
			var b := block(d, s)
			if not b:
				b = _xor(others(d), s)
				if b: worked += 1
				else: lost += 1; continue
			for k in B: out[s * D + i * B + k] = b[k]
	return { bytes = out.slice(0, length), worked = worked, lost = lost }

func wrong() -> int: ## stripes that no longer add up
	var n := 0
	for s in stripes(): if _xor(range(N), s) not in [PackedByteArray(), PackedByteArray([0, 0, 0])]: n += 1
	return n
func short() -> int: ## the first disk that is not full yet, or -1
	for d in N: if disks[d] != null and disks[d].size() < stripes() * B: return d
	return -1
func rebuild() -> bool: ## one block further
	var d := short()
	var b := _xor(others(d), disks[d].size() / B) if d >= 0 else PackedByteArray()
	if b: disks[d] = disks[d] + b
	return not b.is_empty()
func swap(d: int) -> void: disks[d] = PackedByteArray() if disks[d] == null else null ## pull it, or put a blank one in
func flip(d: int, byte: int, bit: int) -> void: if disks[d] != null and byte >= 0 and byte < disks[d].size(): disks[d][byte] ^= 128 >> (bit & 7)

func say() -> String:
	var out := disks.count(null)
	if length == 0: return "Empty, and %d of 4 disks pulled" % out if out else "Empty. Send it something to keep"
	var r := open()
	if r.lost: return "%d of %d blocks are gone. One disk can be worked out, two can’t" % [r.lost, ceili(length / float(B))]
	var w := short()
	if w >= 0 and _xor(others(w), disks[w].size() / B): return "Rebuilding disk %d, %d%%" % [w + 1, disks[w].size() / B * 100 / stripes()]
	if out: return "One disk missing. Its part is worked out from the other three"
	var bad := wrong()
	if bad: return "%d stripe%s add up. Something changed on a disk" % [bad, " doesn’t" if bad == 1 else "s don’t"]
	return "All four disks agree"

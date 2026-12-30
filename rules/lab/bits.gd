class_name Bits
## Messages of the Lab and what can be done to their bytes. A message is { type, bytes }: type is "text", "picture" or "tune",
## and says only how to show the bytes. So anything can feed anything.

const TYPES := ["text", "picture", "tune"]
const WIDE := 24 ## dots across a drawing, one bit each, so three bytes a row and 72 for a square one
const MORSE := {
	"A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.", "G": "--.", "H": "....", "I": "..", "J": ".---", "K": "-.-", "L": ".-..", "M": "--", "N": "-.", "O": "---", "P": ".--.", "Q": "--.-", "R": ".-.", "S": "...", "T": "-", "U": "..-", "V": "...-", "W": ".--", "X": "-..-", "Y": "-.--", "Z": "--..", "0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-", "5": ".....", "6": "-....", "7": "--...", "8": "---..", "9": "----.", "?": "..--..", "!": "-.-.--",
}

static func text(s: Variant) -> Dictionary: return { type = "text", bytes = str(s).to_utf8_buffer() }
static func like(m: Dictionary, bytes: PackedByteArray) -> Dictionary: return { type = m.type, bytes = bytes }
## The bytes as text. Bytes that are no letters show as dots, so damaged text never breaks anything.
static func read(m: Dictionary) -> String:
	var out := ""
	var b: PackedByteArray = m.bytes
	var i := 0
	while i < b.size():
		var n := 1 if b[i] < 0x80 else 2 if b[i] >= 0xC2 and b[i] < 0xE0 else 3 if b[i] >= 0xE0 and b[i] < 0xF0 else 4 if b[i] >= 0xF0 and b[i] < 0xF5 else 0
		var fine := n > 0 and i + n <= b.size() and (b[i] >= 32 or b[i] in [9, 10])
		for k in range(1, n): fine = fine and b[i + k] & 0xC0 == 0x80
		var code := 0
		if fine and n > 1:
			code = b[i] & (0xFF >> (n + 1))
			for k in range(1, n): code = code << 6 | b[i + k] & 0x3F
			fine = code >= [0, 0, 0x80, 0x800, 0x10000][n] and code <= 0x10FFFF and (code < 0xD800 or code > 0xDFFF)
		out += (char(b[i]) if n == 1 else char(code)) if fine else "·"
		i += n if fine else 1
	return out
## The first number in it, or NAN.
static func number(m: Dictionary) -> float:
	var r := RegEx.create_from_string("-?\\d+([.,]\\d+)?").search(read(m))
	return r.get_string().replace(",", ".").to_float() if r else NAN
static func tidy(v: float) -> String: return String.num(v, 2).trim_suffix(".0")

static func bits_off(a: PackedByteArray, b: PackedByteArray) -> int: ## how many bits differ
	var n := absi(a.size() - b.size()) * 8
	for i in mini(a.size(), b.size()):
		var x := a[i] ^ b[i]
		while x: n += x & 1; x >>= 1
	return n

static func crc(b: PackedByteArray) -> PackedByteArray: ## CRC-32, as in every network packet and zip file
	var c := 0xFFFFFFFF
	for v in b:
		c ^= v
		for k in 8: c = (c >> 1) ^ 0xEDB88320 if c & 1 else c >> 1
	c ^= 0xFFFFFFFF
	return PackedByteArray([c >> 24 & 255, c >> 16 & 255, c >> 8 & 255, c & 255])

static func scramble(b: PackedByteArray, key: String) -> PackedByteArray: ## the same key turns it back
	var k := key.to_utf8_buffer()
	var out := b.duplicate()
	if k: for i in b.size(): out[i] = b[i] ^ k[i % k.size()]
	return out

static func shift(b: PackedByteArray, by: int) -> PackedByteArray:
	var out := b.duplicate()
	for i in b.size():
		var from := 65 if b[i] >= 65 and b[i] <= 90 else 97 if b[i] >= 97 and b[i] <= 122 else 0
		if from: out[i] = posmod(b[i] - from + by, 26) + from
	return out

static func to_morse(s: String) -> String:
	var out := PackedStringArray()
	for c in s.to_upper():
		if c == " ": out.append("/")
		elif MORSE.has(c): out.append(MORSE[c])
	return " ".join(out)
static func from_morse(s: String) -> String:
	var out := ""
	for w in s.replace("\n", " ").split(" ", false):
		var c: Variant = MORSE.find_key(w)
		out += " " if w == "/" else c if c != null else "?"
	return out

static func thrice(b: PackedByteArray) -> PackedByteArray: return b + b + b
static func vote(b: PackedByteArray) -> Dictionary: ## { bytes, fixed }: every bit goes with the majority of the three copies
	var n := b.size() / 3
	var out := PackedByteArray()
	var fixed := 0
	for i in n:
		var x := b[i]
		var y := b[i + n]
		var z := b[i + 2 * n]
		out.append((x & y) | (y & z) | (x & z))
		if x != y or y != z: fixed += 1
	return { bytes = out, fixed = fixed }

## Makes it shorter by pointing back at what was there before. Repeats shrink, noise and scrambled bytes grow a little.
## 0..127: that many + 1 plain bytes follow. 128..255: copy that - 125 bytes from as far back as the next byte says.
static func squeeze(b: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var plain := PackedByteArray()
	var seen: Dictionary = {} # three bytes -> where they were last, so long messages stay quick
	var i := 0
	while i < b.size():
		var best := 0
		var back := 0
		if i + 2 < b.size():
			back = i - seen.get(b[i] << 16 | b[i + 1] << 8 | b[i + 2], -999)
			if back <= 255: while best < 130 and i + best < b.size() and b[i + best] == b[i + best - back]: best += 1
			for k in range(i, mini(i + maxi(best, 1), b.size() - 2)): seen[b[k] << 16 | b[k + 1] << 8 | b[k + 2]] = k
		if best >= 3:
			if plain: out.append(plain.size() - 1); out.append_array(plain); plain.clear()
			out.append(best + 125)
			out.append(back)
			i += best
		else:
			plain.append(b[i])
			i += 1
			if plain.size() == 128: out.append(127); out.append_array(plain); plain.clear()
	if plain: out.append(plain.size() - 1); out.append_array(plain)
	return out
## The other way. { bytes, ok }: not ok when it makes no sense, with as much as could be read.
static func unsqueeze(b: PackedByteArray, most := 20000) -> Dictionary:
	var out := PackedByteArray()
	var i := 0
	while i < b.size():
		if out.size() > most: return { bytes = out, ok = false }
		if b[i] < 128:
			var n := b[i] + 1
			out.append_array(b.slice(i + 1, i + 1 + n))
			if i + 1 + n > b.size(): return { bytes = out, ok = false }
			i += n + 1
		else:
			if i + 1 >= b.size() or b[i + 1] == 0 or b[i + 1] > out.size(): return { bytes = out, ok = false }
			for k in b[i] - 125: out.append(out[out.size() - b[i + 1]])
			i += 2
	return { bytes = out, ok = true }

## A round smiling face, for a new drawing.
static func face() -> String:
	var b := PackedByteArray()
	b.resize(72)
	var dot := func(x: int, y: int) -> void: b[y * 3 + (x >> 3)] |= 128 >> (x & 7)
	for a in 200: dot.call(roundi(11.5 + 9.9 * cos(a / 31.8)), roundi(11.5 + 9.9 * sin(a / 31.8)))
	for a in 60: dot.call(roundi(11.5 + 5.5 * cos(0.35 + a / 60.0 * 2.44)), roundi(12.0 + 5.5 * sin(0.35 + a / 60.0 * 2.44)))
	for y in [8, 9]: for x in [8, 15]: dot.call(x, y)
	return b.hex_encode()

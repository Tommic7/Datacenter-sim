class_name SoundMix extends RefCounted
## Decides what reaches the ear: noises from rules/parts/noise.gd in, voices out. Plays nothing, so a test can ask it anything.
## A voice: { key, file, over, db, over_db, pan -1 to 1, cut in Hz, rate, bus, alarm, starts }

const OWN := 8 ## machines that get a voice of their own. The rest share one
const MOST := 14 ## other voices at once

## ear: { room, rack, selected, at }. rack is "" when the player sees the whole room.
## at(id) gives where it is on the screen, -1 to 1 both ways, or null.
static func mix(noises: Array, sorts: Dictionary, ear: Dictionary) -> Array:
	var fans := []
	var others := []
	for n: Dictionary in by_rack(noises, ear.rack):
		var v := voice(n, sorts[n.sort], ear)
		if v.db > -60.0: (fans if n.sort == "fan" else others).append(v)
	var by_loudness := func(a: Dictionary, b: Dictionary) -> bool: return a.db > b.db if a.db != b.db else a.key < b.key
	fans.sort_custom(by_loudness)
	others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.trouble > b.trouble if a.trouble != b.trouble else by_loudness.call(a, b))
	var rest := fans.slice(OWN)
	fans = fans.slice(0, OWN)
	if rest: # many far machines together: as loud as all of them, from where most of it comes
		var one: Dictionary = rest[0].duplicate()
		var total := 0.0
		for f: String in ["pan", "cut", "rate"]: one[f] = 0.0
		for v: Dictionary in rest:
			var e := db_to_linear(v.db) ** 2
			total += e
			for f: String in ["pan", "cut", "rate"]: one[f] += v[f] * e
		for f: String in ["pan", "cut", "rate"]: one[f] /= total
		one.key = "fan rest"
		one.over_db += linear_to_db(sqrt(total)) - one.db
		one.db = linear_to_db(sqrt(total))
		fans.append(one)
	return fans + others.slice(0, MOST)

## The fans of a rack the player does not stand at become one sound, so a hall costs no more than a room.
static func by_rack(noises: Array, near: String) -> Array:
	var out := []
	var racks := {}
	for n: Dictionary in noises:
		if n.sort != "fan" or n.rack == near or not n.rack: out.append(n); continue
		if not racks.has(n.rack): racks[n.rack] = { sort = "fan", id = n.rack, rack = n.rack, room = n.room, level = 0.0, size = 0.0 }
		var e := db_to_linear(n.size) ** 2
		racks[n.rack].size += e
		racks[n.rack].level += n.level * e
	for r: Dictionary in racks.values():
		r.level /= r.size
		r.size = linear_to_db(sqrt(r.size))
		out.append(r)
	return out

static func voice(n: Dictionary, s: Dictionary, ear: Dictionary) -> Dictionary:
	var place := heard(n, s, ear)
	var which: int = number(n.id) % s.files.size()
	var db: float = lerpf(s.quiet, s.loud, n.level) + n.size + place.db
	var own := 1.0 + 0.02 * sin(number(n.id) * 2.4) if s.over else 1.0 # no two fans turn at quite the same speed
	return { key = "%s %s" % [n.sort, n.id], file = s.files[which], over = s.over + str(which + 1) if s.over else "", db = db, over_db = db + s.under + 6.0 * n.level,
		pan = place.pan, cut = minf(place.cut, s.dull * pow(s.bright / s.dull, n.level)), rate = lerpf(s.slow, s.fast, n.level) * own, bus = s.bus, alarm = s.alarm, starts = s.starts, trouble = int(s.tell != "") }

## How a thing sounds from where the player looks: { db, pan, cut }.
static func heard(n: Dictionary, s: Dictionary, ear: Dictionary) -> Dictionary:
	var out := { db = 0.0, pan = 0.0, cut = 20000.0 }
	if n.sort == "room": out.db = 0.0 if n.room == ear.room else -80.0; return out
	var at: Variant = ear.at.call(n.id)
	if at == null and n.rack: at = ear.at.call(n.rack)
	if at != null:
		out.pan = clampf(at.x, -1.0, 1.0) * 0.6
		out.db = -5.0 * clampf(at.length() - 0.8, 0.0, 2.0) # further off the screen is further away
	if ear.room and n.room and n.room != ear.room: out.db = -24.0; out.cut = 700.0
	elif ear.rack and n.rack != ear.rack: out.db -= 9.0; out.cut = 2500.0 # you stand with your head in one rack
	elif not ear.rack: out.db -= 5.0; out.cut = 7000.0
	if n.id == ear.selected: out.db += 4.0
	elif ear.selected and not s.tell: out.db -= 3.0 # listen to that one
	if s.alarm: out.cut = 20000.0; out.db = maxf(out.db, -6.0)
	return out

static func number(id: String) -> int: return maxi(0, id.to_int())

## Which one-shots an event of the rules makes: { sound, id, db }, or {}.
static func shot(game: Game, what: String, info: Dictionary) -> Dictionary:
	match what:
		"connected":
			var c := game.cable(info.cable)
			if not c: return {}
			return { sound = "plug_power" if c.type == "power" else "plug_data", id = c.b }
		"unplugged": return { sound = "unplug", id = info.b }
		"mounted": return { sound = "slide_in", id = info.device }
		"unmounted": return { sound = "slide_out", id = info.device }
		"switched": return { sound = "button", id = info.device }
		"tripped": return { sound = "breaker", id = info.device }
		"part_in": return { sound = "part_in", id = info.device }
		"part_out": return { sound = "part_out", id = info.device }
		"fault", "fault_over": if info.name in ["feed", "grid"]: return { sound = "contactor", id = "" }
	return {}

## Heavy things sound lower.
static func pitch_of(kg: float) -> float: return clampf(pow(14.0 / maxf(kg, 1.0), 0.18), 0.75, 1.25)

## The bytes a Lab speaker gets, as notes: a higher byte is a higher note.
static func notes(bytes: PackedByteArray) -> AudioStreamWAV:
	const RATE := 22050
	var step := int(RATE * 0.11)
	var few := bytes.slice(0, 24)
	var out := PackedByteArray()
	out.resize((step * few.size() + RATE / 4) * 2)
	var line := PackedFloat32Array()
	line.resize(out.size() / 2)
	for i in few.size():
		var hz := 110.0 * pow(2.0, few[i] / 51.0)
		for k in mini(int(RATE * 0.35), line.size() - i * step):
			var t := float(k) / RATE
			line[i * step + k] += (sin(TAU * hz * t) + 0.25 * sin(TAU * hz * 3.0 * t) * exp(-t * 30.0)) * exp(-t * 14.0) * minf(1.0, t * 400.0) * 0.18
	for k in line.size(): out.encode_s16(k * 2, int(clampf(line[k], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = out
	return w

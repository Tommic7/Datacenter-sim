class_name Traffic extends RefCounted
## Real data on the network. A message or file is cut into packets, each packet travels the route the network works out,
## lost ones are sent again, and the far end puts the original bytes back together and checks them.
##
## A job: { id, from, to, name, type, want, data, size, total, state: sending|stalled|done|failed, why, lost, real,
##          air: packets on their way [{ seq, path, leg: hops done, k: 0 to 1 along this hop }] }

signal told(event: String, job: Dictionary, packet: Dictionary) ## start, lost, stall, resume, done, fail

var net: Callable ## gives the current Net
var files := {} ## machine -> [{ name, type, bytes, from }]
var jobs: Array = []
var hop_seconds := 0.28 ## time a packet takes to cross one hop on screen
var chance := RandomNumberGenerator.new()
var _next := 1

static var _table := PackedInt64Array()
static func crc32(b: PackedByteArray) -> int:
	if not _table:
		for n in 256:
			var v := n
			for k in 8: v = 0xedb88320 ^ (v >> 1) if v & 1 else v >> 1
			_table.append(v)
	var c := 0xffffffff
	for x in b: c = _table[(c ^ x) & 255] ^ (c >> 8)
	return c ^ 0xffffffff

func has(id: String) -> Array: return files.get(id, [])
func find(id: String, name: String) -> Dictionary:
	for f: Dictionary in has(id): if f.name == name: return f
	return {}
func put(id: String, name: String, bytes: PackedByteArray, type := "text", from := "") -> void:
	drop(id, name)
	files.get_or_add(id, []).append({ name = name, type = type, bytes = bytes, from = from })
func drop(id: String, name: String) -> void:
	if files.has(id): files[id] = files[id].filter(func(f: Dictionary) -> bool: return f.name != name)

## `want` asks the far end for a file instead of giving it one.
func send(from: String, to: String, bytes: PackedByteArray, name := "message", type := "text", want := "") -> Dictionary:
	var load := ("GET " + want).to_utf8_buffer() if want else bytes
	var size := maxi(1400, ceili(load.size() / 48.0))
	var total := maxi(1, ceili(load.size() / float(size)))
	var j := { id = _next, from = from, to = to, name = name, type = type, want = want, data = load, size = size, total = total, state = "sending", why = {},
		have = {}, queue = range(total), tries = {}, air = [], gap = 0.0, wait = 0.0, lost = 0, real = 0.0, slow = 1000.0 }
	_next += 1
	jobs.append(j)
	told.emit("start", j, {})
	return j
func ask(from: String, to: String, name: String) -> Dictionary: return send(from, to, PackedByteArray(), "request for " + name, "text", name)
func progress(j: Dictionary) -> float: return j.have.size() / float(j.total)
func stop(j: Dictionary) -> void: _end(j, "failed", Net.because("stopped", "You stopped it.", ""))

func _end(j: Dictionary, state: String, why := {}) -> void:
	j.state = state
	j.why = why
	j.air = []
	jobs = jobs.filter(func(x: Dictionary) -> bool: return x.id != j.id)
func _fail(j: Dictionary, why: Dictionary) -> void:
	_end(j, "failed", why)
	told.emit("fail", j, {})

func step(seconds: float) -> void:
	if not jobs: return
	for j: Dictionary in jobs.duplicate(): _step(j, net.call(), seconds)

func _step(j: Dictionary, n: Net, seconds: float) -> void:
	j.gap -= seconds
	for p: Dictionary in j.air.duplicate():
		p.k += seconds / hop_seconds
		var h := n.hop(p.path[p.leg + 1].link)
		# a hop that went down loses what was on it; a dirty or weak one loses some
		if h.keep == 0.0 or (p.k >= 1.0 and chance.randf() >= h.keep):
			j.air.erase(p)
			j.lost += 1
			j.tries[p.seq] = j.tries.get(p.seq, 0) + 1
			j.queue.append(p.seq)
			told.emit("lost", j, p)
			continue
		if p.k < 1.0: continue
		p.k = 0.0
		p.leg += 1
		if p.leg < p.path.size() - 1: continue
		j.air.erase(p)
		j.have[p.seq] = j.data.slice(p.seq * j.size, (p.seq + 1) * j.size)
	if j.have.size() == j.total: _finish(j, n); return
	if j.gap > 0 or j.air.size() >= 6 or not j.queue: return
	var r := n.ping(j.from, j.to)
	if not r.ok:
		if j.state != "stalled":
			j.state = "stalled"
			j.why = r.why
			told.emit("stall", j, {})
		j.wait += seconds
		if j.wait > 30 or r.why.code == "gone": _fail(j, r.why)
		return
	if j.state == "stalled":
		j.state = "sending"
		j.why = {}
		j.wait = 0.0
		told.emit("resume", j, {})
	var seq: int = j.queue.pop_front()
	if j.tries.get(seq, 0) > 15: _fail(j, Net.because("lossy", "Too many packets were lost, so it gave up.", "Look for a dirty connector or a weak signal on the way.")); return
	if r.path.size() < 2: # to itself
		for i: int in j.total: j.have[i] = j.data.slice(i * j.size, (i + 1) * j.size)
		_finish(j, n)
		return
	j.slow = INF
	for p: Dictionary in r.path.slice(1): j.slow = minf(j.slow, n.hop(p.link).mbps)
	j.gap = hop_seconds * 0.45
	j.air.append({ seq = seq, path = r.path, leg = 0, k = 0.0 })

func _finish(j: Dictionary, n: Net) -> void:
	var got := PackedByteArray()
	for i: int in j.total: got.append_array(j.have[i])
	var r := n.ping(j.from, j.to)
	j.sum = crc32(got)
	j.real = (r.ms if r.ok else 0.0) + j.data.size() * 8 / (j.slow * 1000.0) # milliseconds it would really take
	if j.sum != crc32(j.data): _fail(j, Net.because("damaged", "It arrived damaged.", "Send it again.")); return
	_end(j, "done")
	if j.want:
		told.emit("done", j, {})
		var f := find(j.to, j.want)
		if f: send(j.to, j.from, f.bytes, f.name, f.type)
		else: send(j.to, j.from, ("404: there is no file called %s here." % j.want).to_utf8_buffer(), "answer")
		return
	put(j.to, j.name, got, j.type, j.from)
	told.emit("done", j, {})

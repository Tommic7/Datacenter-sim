class_name NetMap extends RefCounted
## Where everything stands on the network map: a tree that hangs from the outside lines. A box with many machines keeps them in a
## block, and boxes that lead further get a column of their own. On a narrow screen everything goes below each other.

const BOX := Vector2(196, 80)
const GAP := Vector2(28, 40)

var game: Game
var narrow := false
var boxes := {} ## id -> Rect2. "internet" is the cloud on top
var ways := {} ## cable, "wan:d1" or "air:w1" -> { a, b, pts, side }: side is a cable that is not part of the tree
var apart := NAN ## height of the line above what is connected to nothing, or NAN
var apart_from := 0.0 ## where the words under that line start
var _kids := {}
var _at := {} # id -> [[link, other id]]

func build(g: Game, tall: bool) -> void:
	game = g
	narrow = tall
	boxes = {}
	ways = {}
	_kids = {}
	_at = {}
	apart = NAN
	apart_from = 0.0
	var net := game.network.net()
	var ids := []
	for d: Dictionary in game.devices(): if game.network.placed(d) and not game.gear.is_strip(d) and (game.network.ports(d) or game.network.manage_port(d)): ids.append(d.id)
	for w: String in game.part("wireless").data.clients: ids.append(w)
	for id: String in ids: _at[id] = []
	for c: Dictionary in game.cables():
		var a: String = game.gear.owner(c.a).get("id", "")
		var b: String = game.gear.owner(c.b).get("id", "")
		if c.type == "power" or not _at.has(a) or not _at.has(b): continue
		_at[a].append([c.id, b])
		_at[b].append([c.id, a])
	for w: String in game.part("wireless").data.clients:
		var air: Dictionary = net.iface(w).get("air", {})
		if air and _at.has(air.ap): _at[w].append(["air:" + w, air.ap]); _at[air.ap].append(["air:" + w, w])
	# the tree: first the lines, then whatever hangs on them, the nearest first
	var lines: Array = ids.filter(func(id: String) -> bool: return game.device(id) and game.network.is_line(game.device(id)))
	lines = Net.ordered(lines, func(id: String) -> int: return 1 if game.kind(game.device(id)).get("needs_router", false) else 0)
	var done := {}
	var extra := {}
	_spread(lines, done, extra)
	var x := 0.0
	var foot := 0.0
	for id: String in lines:
		var s := _size(id)
		var at := Vector2(x, 0)
		if x > 0 and s.w <= BOX.x + 1: # a second line and its firewall fit right beside the first, above its machines
			var beside := Vector2(boxes[lines[0]].end.x + GAP.x, 0)
			if not _hits(Rect2(beside, Vector2(s.w, s.h))): at = beside
		_stand(id, s, at)
		x = maxf(x, at.x + s.w + GAP.x)
	for r: Rect2 in boxes.values(): foot = maxf(foot, r.end.y)
	if lines:
		var top: Rect2 = boxes[lines[0]]
		var last: Rect2 = boxes[lines[-1]]
		boxes[Net.INTERNET] = Rect2(Vector2((top.position.x + last.position.x) / 2, -BOX.y - GAP.y), BOX)
		for i in lines.size(): _way("wan:" + lines[i], Net.INTERNET, lines[i])
	# what is on nothing
	var loose: Array = Net.ordered(ids.filter(func(id: String) -> bool: return not done.has(id)), func(id: String) -> int: return -_at[id].size())
	if loose:
		var wide := maxf(BOX.x * 2 + GAP.x if narrow else (BOX.x + GAP.x) * 5, x)
		foot += 34 if lines else 0
		if lines: apart = foot
		var before := boxes.keys()
		var had := ways.keys()
		var p := Vector2(0, foot + 34)
		var high := 0.0
		for id: String in loose:
			if done.has(id): continue
			_spread([id], done, extra)
			var s := _size(id)
			if p.x > 0 and p.x + s.w > wide + 1: p = Vector2(0, p.y + high + GAP.y / 2); high = 0
			_stand(id, s, p)
			p.x += s.w + GAP.x
			high = maxf(high, s.h)
		if p.y == foot + 34: # one row goes in the middle, clear of the buttons in the corner
			apart_from = maxf(0, (x - p.x) / 2)
			var by := Vector2(apart_from, 0)
			for id: String in boxes: if not id in before: boxes[id].position += by
			for id: String in ways: if not id in had: ways[id].pts = Transform2D(0, by) * ways[id].pts
	for id: String in extra: if not ways.has(id): ways[id] = { a = extra[id][0], b = extra[id][1], side = true, pts = _bow(boxes[extra[id][0]], boxes[extra[id][1]]) }

func whole() -> Rect2:
	var r := Rect2()
	for b: Rect2 in boxes.values(): r = b if r.size == Vector2.ZERO else r.merge(b)
	return r if r.size else Rect2(Vector2.ZERO, BOX)

func _spread(from: Array, done: Dictionary, extra: Dictionary) -> void:
	var todo := from.duplicate()
	for id: String in from: done[id] = true
	while todo:
		var id: String = todo.pop_front()
		_kids[id] = []
		for l: Array in _at[id]:
			if not done.has(l[1]):
				done[l[1]] = true
				_kids[id].append(l)
				todo.append(l[1])
			elif not (_kids.get(l[1], []) as Array).any(func(k: Array) -> bool: return k[0] == l[0]): extra[l[0]] = [id, l[1]]

func _hits(r: Rect2) -> bool: return boxes.values().any(func(b: Rect2) -> bool: return b.grow(6).intersects(r))

func _size(id: String) -> Dictionary:
	var ends: Array = _kids[id].filter(func(k: Array) -> bool: return not _kids.get(k[1]))
	var subs: Array = _kids[id].filter(func(k: Array) -> bool: return not _kids.get(k[1], []).is_empty()).map(func(k: Array) -> Dictionary: return { link = k[0], id = k[1], s = _size(k[1]) })
	var cols := 0 if not ends else mini(2, ends.size()) if narrow else ends.size() if ends.size() < 4 else ceili(sqrt(ends.size() * 1.3))
	var rows := ceili(ends.size() / float(cols)) if cols else 0
	var gw := cols * (BOX.x + GAP.x) - GAP.x if cols else 0.0
	var gh := rows * (BOX.y + GAP.y * 0.6)
	var w := maxf(BOX.x, gw)
	var h := BOX.y + GAP.y
	if narrow:
		for s: Dictionary in subs: w = maxf(w, s.s.w)
		h += gh
		for s: Dictionary in subs: h += s.s.h + GAP.y
	else:
		var sum := gw
		var high := gh
		for s: Dictionary in subs: sum += s.s.w + (GAP.x if sum > 0 else 0.0); high = maxf(high, s.s.h)
		w = maxf(w, sum)
		h += high
	if not ends and not subs: h = BOX.y
	return { ends = ends, subs = subs, cols = cols, gw = gw, gh = gh, w = w, h = h, row = _row(gw, subs) }
func _row(gw: float, subs: Array) -> float: return subs.reduce(func(n: float, s: Dictionary) -> float: return n + s.s.w + (GAP.x if n > 0 else 0.0), gw)

func _stand(id: String, s: Dictionary, at: Vector2) -> void:
	boxes[id] = Rect2(at + Vector2((s.w - BOX.x) / 2, 0), BOX)
	var y := at.y + BOX.y + GAP.y
	var x: float = at.x + (s.w - (s.gw if narrow else s.row)) / 2
	for i: int in s.ends.size():
		var k: Array = s.ends[i]
		var row: int = i / s.cols
		var in_row: int = mini(s.cols, s.ends.size() - row * s.cols)
		var push: float = (s.cols - in_row) * (BOX.x + GAP.x) / 2 if row else 0.0 # a last row that is not full stands in the middle
		boxes[k[1]] = Rect2(Vector2(x + push + (i % int(s.cols)) * (BOX.x + GAP.x), y + row * (BOX.y + GAP.y * 0.6)), BOX)
	if not narrow: x += s.gw + (GAP.x if s.gw else 0.0)
	else: y += s.gh
	for k: Dictionary in s.subs:
		if narrow:
			_stand(k.id, k.s, Vector2(at.x + (s.w - k.s.w) / 2, y))
			y += k.s.h + GAP.y
		else:
			_stand(k.id, k.s, Vector2(x, y))
			x += k.s.w + GAP.x
	var all: Array = s.ends + s.subs.map(func(k: Dictionary) -> Array: return [k.link, k.id])
	for i in all.size(): _way(all[i][0], id, all[i][1])

## Down from the box above, along a lane, and into the one below. Things further down are reached through the gap beside them.
func _way(link: String, a: String, b: String) -> void:
	var p: Rect2 = boxes[a]
	var q: Rect2 = boxes[b]
	var from := Vector2(p.get_center().x, p.end.y)
	var into := Vector2(q.get_center().x, q.position.y)
	var lane := from.y + (13.0 if _kids.get(b) and not narrow else 23.0) # cables run together until each one turns off, like a tidy bundle
	var pts: Array
	if absf(from.x - into.x) < 2: pts = [Vector2(into.x, from.y), into]
	elif into.y - from.y <= GAP.y + 1: pts = [from, Vector2(from.x, lane), Vector2(into.x, lane), into]
	else:
		var gap := q.position.x - GAP.x / 2
		pts = [from, Vector2(from.x, lane), Vector2(gap, lane), Vector2(gap, q.get_center().y), Vector2(q.position.x, q.get_center().y)]
	ways[link] = { a = a, b = b, side = false, pts = _rounded(pts, 10.0) }

static func _rounded(pts: Array, r: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var k: Vector2 = pts[i]
		var a: Vector2 = pts[i - 1] - k
		var b: Vector2 = pts[i + 1] - k
		var s := minf(r, minf(a.length(), b.length()) / 2)
		if s < 0.5: out.append(k); continue
		for t in 9: out.append((k + a.normalized() * s).bezier_interpolate(k, k, k + b.normalized() * s, t / 8.0))
	out.append(pts[-1])
	return out

## A cable that is not part of the tree hangs in a wide curve between its boxes.
static func _bow(a: Rect2, b: Rect2) -> PackedVector2Array:
	if a.position.y > b.position.y: var c := a; a = b; b = c
	var level := absf(a.position.y - b.position.y) < 10
	var side := 1.0 if b.get_center().x >= a.get_center().x else -1.0
	var from := Vector2(a.get_center().x + side * 34, a.end.y)
	var to := Vector2(b.get_center().x - side * 34, b.end.y) if level else Vector2(b.get_center().x - side * 34 * (0 if absf(a.get_center().x - b.get_center().x) < 2 else 1), b.position.y)
	var down := 60.0 if level else maxf(40, (to.y - from.y) * 0.5)
	var out := PackedVector2Array()
	for t in 33: out.append(from.bezier_interpolate(from + Vector2(0, down), to + Vector2(0, down if level else -down), to, t / 32.0))
	return out

## The point a share of the way along a cable, leaving from this box.
func along(link: String, from: String, share: float) -> Vector2:
	if not ways.has(link): return Vector2.INF
	var w: Dictionary = ways[link]
	var pts: PackedVector2Array = w.pts
	var long := 0.0
	for i in range(1, pts.size()): long += pts[i].distance_to(pts[i - 1])
	var starts: bool = boxes[from].grow(1).has_point(pts[0]) if boxes.has(from) else true
	var left := long * (share if starts else 1 - share)
	for i in range(1, pts.size()):
		var d := pts[i].distance_to(pts[i - 1])
		if left <= d and d > 0: return pts[i - 1].lerp(pts[i], left / d)
		left -= d
	return pts[-1]
func near(p: Vector2, reach: float) -> String: ## the cable under a finger
	var best := ""
	for id: String in ways:
		var pts: PackedVector2Array = ways[id].pts
		for i in range(1, pts.size()):
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i]))
			if d < reach: reach = d; best = id
	return best

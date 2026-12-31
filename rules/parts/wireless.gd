class_name WirelessPart extends Part
## Access points, the people in the building who use them, and everything else that transmits.
## Each place has a made-up storey around it, so radio has walls to go through. Metres from the place's own corner.

const SPOTS := [Vector2(0.48, 0.40), Vector2(0.8, 0.1), Vector2(0.46, 0.74), Vector2(0.82, 0.74), Vector2(0.15, 0.74), Vector2(0.18, 0.54), Vector2(0.91, 0.54), Vector2(0.12, 0.13)] ## shares of the storey

var more_walls: Array[Callable] = [] ## func(room) -> [[x1, y1, x2, y2, sort]]: walls that others put up. Touch the game after changing one
var _ethers := {} # place -> Ether
var ether: Ether: ## transmitters in the first place. After changing one, call refresh()
	get: return ether_in("")
## The air of a place, shared by everything that transmits there besides Wi-Fi.
func ether_in(room: String) -> Ether: return _ethers.get_or_add(_home(room), Ether.new())

func order() -> int: return 19

func fresh() -> Dictionary: return { clients = {} } ## people and things on Wi-Fi: id -> { id, kind, name, room, x, y, only2 }

func kinds() -> Dictionary:
	return { ap = {
		name = "Access point", about = "Hangs on the ceiling and turns one network cable into Wi-Fi. A PoE switch powers it through that cable.",
		sort = "passive", lock = "kind:ap", u = 2, price = 240, idle = 9.0, max = 15.4, kg = 0.7, radio = true, by_cable = true, ports = [{ id = "eth1", type = "rj45", x = 234.0, y = 60.0, label = "network port" }],
	} }

func begin() -> void:
	game.happened.connect(func(what: String, info: Dictionary) -> void:
		if what == "delivered" and is_ap(game.device(info.device)): hang(info.device))

func seed_game() -> void:
	var s := storey()
	for c: Array in [["w1", "laptop", "Laptop", 0.782, 0.2, false], ["w2", "phone", "Phone", 0.88, 0.836, false], ["w3", "tablet", "Tablet", 0.42, 0.853, false], ["w4", "sensor", "Door sensor", 0.56, 0.0, true]]:
		data.clients[c[0]] = { id = c[0], kind = c[1], name = c[2], room = s.room, x = s.w * c[3], y = s.h * c[4] if c[4] else s.corridor + 0.4, only2 = c[5] }

func loaded() -> void:
	for id in data.clients.keys():
		if not (id is String and data.clients[id] is Dictionary): data.clients.erase(id); continue
		data.clients[id] = Game.fill(data.clients[id], { id = id, kind = "phone", name = "Phone", room = "", x = 1.0, y = 1.0, only2 = false })
	for d: Dictionary in game.devices():
		if not d.has("floor"): continue
		if not is_ap(d) or not d.floor is Dictionary: d.erase("floor"); continue
		d.floor = Game.fill(d.floor, { room = "", x = 1.0, y = 1.0 })
		if not is_finite(d.floor.x) or not is_finite(d.floor.y): d.floor.x = 1.0; d.floor.y = 1.0
		d.radio = _tuned(d.get("radio") if d.get("radio") is Dictionary else {})

func is_ap(d: Dictionary) -> bool: return not d.is_empty() and game.kind(d).get("radio", false)
func aps() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return is_ap(d) and d.has("floor"))
func _home(room: String) -> String: return room if game.room.get_room(room) and room else game.room.get_room().get("id", "")

## The storey around a place: { room, w, h, corridor, rooms: [[name, x, y, w, h]], walls: [[x1, y1, x2, y2, sort]], doors: [[x, y, width, swing]] }.
## Walls are centre lines and doors are gaps.
func storey(room := "") -> Dictionary:
	room = _home(room)
	return game.remember("storey " + room, func() -> Dictionary:
		var r := game.room.get_room(room)
		if not r: return { room = "", w = 12.0, h = 12.0, corridor = 6.0, rooms = [], walls = [], doors = [] }
		var w: float = r.w + 5.2 # an office beside it, a corridor below, and three rooms under that
		var c: float = r.h + 0.2
		var b := c + 1.6
		var h := b + 4.4
		var p := w * 0.29
		var q := w * 0.613
		var e: float = r.w + 0.1
		var walls := [
			[-0.1, -0.1, w + 0.1, -0.1, "conc"], [w + 0.1, -0.1, w + 0.1, h + 0.1, "conc"], [w + 0.1, h + 0.1, -0.1, h + 0.1, "conc"], [-0.1, h + 0.1, -0.1, -0.1, "conc"],
			[e, -0.1, e, c - 0.1, "brick"], [-0.1, c - 0.1, r.door.x, c - 0.1, "brick"], [r.door.x + r.door.w, c - 0.1, e, c - 0.1, "brick"],
			[e, c - 0.1, w - 1.5, c - 0.1, "glass"], [w - 0.5, c - 0.1, w + 0.1, c - 0.1, "glass"],
			[-0.1, b - 0.1, p * 0.333, b - 0.1, "conc"], [p * 0.333 + 1, b - 0.1, p + 0.1, b - 0.1, "conc"], [p + 0.1, b - 0.1, (p + q) / 2, b - 0.1, "dry"], [(p + q) / 2 + 1, b - 0.1, q + 0.1, b - 0.1, "dry"],
			[q + 0.1, b - 0.1, q + (w - q) * 0.375, b - 0.1, "glass"], [q + (w - q) * 0.375 + 1.2, b - 0.1, w + 0.1, b - 0.1, "glass"],
			[p + 0.1, b - 0.1, p + 0.1, h + 0.1, "conc"], [q + 0.1, b - 0.1, q + 0.1, h + 0.1, "dry"],
		]
		return { room = room, w = w, h = h, corridor = c,
			rooms = [[r.name, 0.0, 0.0, r.w, r.h], ["Office", r.w + 0.2, 0.0, 5.0, r.h], ["Corridor", 0.0, c, w, 1.4], ["Stock room", 0.0, b, p, 4.4], ["Workshop", p + 0.2, b, q - p - 0.2, 4.4], ["Lounge", q + 0.2, b, w - q - 0.2, 4.4]],
			walls = walls, doors = [[r.door.x, c - 0.1, r.door.w, -1], [w - 1.5, c - 0.1, 1.0, -1], [p * 0.333, b - 0.1, 1.0, 1], [(p + q) / 2, b - 0.1, 1.0, 1], [q + (w - q) * 0.375, b - 0.1, 1.2, 1]] })
## Everything radio has to go through in a place: its walls, and the racks.
func walls(room := "") -> Array:
	room = _home(room)
	return game.remember("walls " + room, func() -> Array:
		var out: Array = storey(room).walls.duplicate()
		for r: Dictionary in game.room.racks_in(room):
			var b := game.room.box(r)
			out.append([b.get_center().x, b.position.y, b.get_center().x, b.end.y, "rack"])
			out.append([b.position.x, b.get_center().y, b.end.x, b.get_center().y, "rack"])
		for more in more_walls: out.append_array(more.call(room))
		return out)

## Which access point everybody on Wi-Fi joins: id -> { ap, rssi, snr, rate, share }, or {} when they hear none.
func air() -> Dictionary: return game.remember("air", _listen)
func _listen() -> Dictionary:
	var on := {}
	for d: Dictionary in aps(): if game.power.running(d): on.get_or_add(_home(d.floor.room), []).append({ id = d.id, x = d.floor.x, y = d.floor.y }.merged(settings(d.id)))
	var out := {}
	for c: Dictionary in data.clients.values():
		var room := _home(c.room)
		var others := ether_in(room)
		others.walls = walls(room)
		out[c.id] = Wifi.join(c, on.get(room, []), others.walls, others if others.list else null)
	return out
## Call after something in `ether` changed. Tells the game only when somebody on Wi-Fi notices.
func refresh() -> void:
	var key := func(a: Dictionary) -> String: return ",".join(a.keys().map(func(id: String) -> String: return id + ("%s %d %d %d" % [a[id].ap, roundi(a[id].rssi), roundi(a[id].rate), roundi(a[id].snr)] if a[id] else "-")))
	if key.call(_listen()) != key.call(air()): game.touch("radio")

static func _tuned(p: Dictionary) -> Dictionary:
	var out := Game.fill(p, { band = 5, ch = 36, pw = 17.0 })
	if not Wifi.BAND.has(out.band): out.band = 5
	if out.ch not in Wifi.BAND[out.band].ch: out.ch = Wifi.BAND[out.band].ch[0]
	out.pw = clampf(out.pw, 0.0, 23.0)
	return out
## { band, ch, pw }
func settings(id: String) -> Dictionary: return _tuned(game.device(id).get("radio", {}))
func tune(id: String, change: Dictionary) -> Dictionary:
	if not is_ap(game.device(id)): return Game.no("That is not an access point.")
	game.mark("tune " + id)
	game.device(id).radio = _tuned(settings(id).merged(change, true))
	game.touch("network")
	return Game.yes()

## Hang an access point on the ceiling. Without a place: the best spot that is still free, on a channel of its own.
func hang(id: String, room := "", at := Vector2.INF) -> void:
	var d := game.device(id)
	var s := storey(room)
	if not at.is_finite():
		for p: Vector2 in SPOTS:
			at = p * Vector2(s.w, s.h)
			if not aps().any(func(o: Dictionary) -> bool: return o.id != id and _home(o.floor.room) == s.room and at.distance_to(Vector2(o.floor.x, o.floor.y)) < 0.8): break
	if not d.has("floor"): d.radio = _tuned({ ch = Wifi.BAND[5].ch[aps().size() % 4] })
	d.floor = { room = s.room, x = clampf(at.x, 0.15, s.w - 0.15), y = clampf(at.y, 0.15, s.h - 0.15) }
	d.rack = ""
	d.on = true
	d.erase("at")
	game.touch("floor")
## What an access point needs next, one step at a time: { step, text, button }. step "" when it works.
func next_step(id: String) -> Dictionary:
	var net := game.network
	var d := game.device(id)
	if not is_ap(d): return { step = "", text = "", button = "" }
	var on: Dictionary = game.gear.owner(game.gear.far_end(net.ports(d)[0]))
	var box := func(x: Dictionary) -> bool: return game.kind(x).get("feeds", 0.0) > 0.0
	var all := game.devices().filter(box)
	var s: Dictionary = on if on and box.call(on) else all.reduce(func(a: Dictionary, x: Dictionary) -> Dictionary: return x if not a or (x.rack and not a.rack) else a, {})
	var say := func(step: String, text: String, button: String) -> Dictionary: return { step = step, text = text, button = button, with = s.get("id", "") }
	if not s:
		var k := game.catalog.kind("poe")
		var why := game.lock_reason(k.lock) if k.lock else ""
		return say.call("buy", "An access point gets its power through its network cable, from a PoE switch. You have none yet.%s" % ("" if not why else " " + why), "" if why else "Buy a PoE switch%s" % (" for " + MoneyPart.euro(k.price) if game.rules.money else ""))
	if not s.rack: return say.call("mount", "%s is still on the trolley." % s.name, "Put it in the rack")
	if on and on.id != s.id: return say.call("move", "%s gives no power through its ports." % on.name, "Move the cable to %s" % s.name)
	if game.gear.wants(s): return say.call("wire", "%s joins the access point to your other switches and servers. It needs its own cables first." % s.name, "Connect %s" % s.name)
	if not s.on: return say.call("on", "%s is switched off." % s.name, "Switch it on")
	if not on: return say.call("plug", "Now the access point itself goes on %s." % s.name, "Run the cable")
	if not net.online(d): return say.call("", net.needs(d) + "." if net.needs(d) else "", "")
	return say.call("", "Everybody on this Wi-Fi can reach your servers.", "")
## Do that step.
func do_step(id: String) -> Dictionary:
	var n := next_step(id)
	match n.step:
		"buy": return game.gear.buy("poe")
		"mount":
			for r: Dictionary in game.racks():
				var out := game.gear.mount(n.with, r.id)
				if out.ok or r == game.racks()[-1]: return out
		"move":
			game.mark("move cable")
			game.gear.unplug(game.gear.cable_at(game.network.ports(game.device(id))[0]).id)
			var out := game.gear.cable_up(id)
			game.end_group()
			return out
		"wire": return game.gear.cable_up(n.with)
		"on": return game.power.switch_on(n.with, true)
		"plug": return game.gear.cable_up(id)
	return Game.no("There is nothing left to do.")

## Move an access point, or somebody with a phone.
func move(id: String, x: float, y: float) -> void:
	var it: Dictionary = data.clients.get(id, game.device(id).get("floor", {}))
	if not it: return
	var s := storey(it.room)
	game.mark("move " + id)
	it.x = clampf(x, 0.15, s.w - 0.15)
	it.y = clampf(y, 0.15, s.h - 0.15)
	game.touch("floor")
## Where something is: { room, x, y }, or {}. A machine is where its rack is.
func place(id: String) -> Dictionary:
	if data.clients.has(id): return { room = _home(data.clients[id].room), x = data.clients[id].x, y = data.clients[id].y }
	var d := game.device(id)
	if d.has("floor"): return { room = _home(d.floor.room), x = d.floor.x, y = d.floor.y }
	var r := game.rack(d.get("rack", ""))
	return { room = r.room, x = game.room.box(r).get_center().x, y = game.room.box(r).get_center().y } if r else {}

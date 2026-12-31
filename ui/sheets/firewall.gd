extends Sheet
## What the firewalls stopped: in short, then one by one. Opened from the card of a firewall.

var _which := ""

func title() -> String: return "What was stopped"
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	var box: FirewallPart = game.part("firewall")
	var walls := game.network.racked(game.network.is_wall)
	if not walls: into.add_child(Kit.words("You have no firewall yet.")); return
	if walls.any(func(d: Dictionary) -> bool: return d.id == App.selected): _which = App.selected
	if not walls.any(func(d: Dictionary) -> bool: return d.id == _which): _which = walls[0].id
	if walls.size() > 1: into.add_child(Kit.choice(walls.map(func(d: Dictionary) -> Array: return [d.id, d.name]), _which, func(v: String) -> void: _which = v; App.open_sheet("firewall")))
	var r := box.report(_which)
	if not r.count: into.add_child(Kit.words("Nobody tried anything this week.")); return
	into.add_child(Kit.words("Programs on the internet try every address they can find, all day long. They do not know you, and nothing got in.", false))
	into.add_child(Kit.fact("This week", "%d tries" % r.count))
	into.add_child(Kit.fact("From", "%d %s" % [r.from, "address" if r.from == 1 else "addresses"]))
	into.add_child(Kit.label("What they were after", 17, 600))
	for w: Array in r.wanted.slice(0, 5): into.add_child(_bar(w[0], w[1], r.wanted[0][1]))
	into.add_child(Kit.label("The latest", 17, 600))
	var all := box.stopped(_which)
	for i in range(all.size() - 1, maxi(-1, all.size() - 16), -1): into.add_child(_line(all[i]))

func _bar(text: String, n: int, most: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = 6
	c.draw.connect(func() -> void:
		for part: Array in [[1.0, Look.c.sunken], [float(n) / most, Look.c.accent]]: c.draw_style_box(Kit.box(part[1], 3, Vector2.ZERO), Rect2(0, 0, maxf(6, c.size.x * part[0]), 6)))
	return Kit.column([Kit.row([Kit.stretch(Kit.words(Net.cap(text), false)), Kit.label(str(n), 16, 600)]), c], 4)
func _line(l: Dictionary) -> Control:
	var ago: float = game.state.hours - l.at
	var when := "Just now" if ago < 1 else "%d h ago" % floori(ago) if ago < 48 else "%d days ago" % floori(ago / 24)
	return Kit.column([Kit.row([Kit.stretch(Kit.label(when, 15, 500, true)), Kit.label(l.from + ("" if not l.port else ", port %d" % l.port), 15, 500, true)]), Kit.words(Net.cap(l.text), false)], 0)

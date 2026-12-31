extends Sheet
## Your networks and their addresses. Opened from the network map and from a router.

var _name := ""
var _drafts := {}

func title() -> String: return "Networks"
func icon() -> String: return "network"
func in_dock() -> bool: return false

func fill(into: VBoxContainer) -> void:
	var net := game.network
	if net.managed():
		into.add_child(Kit.words("The carrier’s box runs one simple network for everybody and hands out the addresses. With your own router you can make separate networks, for example one for each customer."))
		into.add_child(Kit.button("See routers in the shop", func() -> void: App.open_sheet("shop"), "Main"))
	for v: Dictionary in net.nets():
		var here := net.net().addr.values().filter(func(a: Dictionary) -> bool: return a.get("ip", "") != "" and Net.in_net(Net.parse(a.ip), Net.parse(v.ip), v.prefix)).size()
		var kids := [Kit.row([_dot(v.id), Kit.stretch(Kit.label(v.name, 17, 600)), Kit.label("%d online" % here if here else "Empty", 15, 500, true)])]
		if not net.managed():
			kids.append(Kit.fact("Router’s address", "%s/%d" % [v.ip, v.prefix]))
			var more := [Kit.toggle("Automatic addresses", v.dhcp, func(on: bool) -> void: App.did(net.set_net(v.id, { dhcp = on })))]
			if v.id != 10: more.append(Kit.button("Remove", func() -> void: App.did(net.drop_net(v.id), "Its machines are back in Servers.")))
			kids.append(Kit.flow(more))
			kids.append(Kit.field(v.name, "Name", func(t: String) -> void: if t != v.name: App.did(net.rename_net(v.id, t))))
			var e := Kit.field(_drafts.get(v.id, "%s/%d" % [v.ip, v.prefix]), "Address and size", func(t: String) -> void:
				_drafts.erase(v.id)
				App.did(net.set_net(v.id, { ip = t.get_slice("/", 0).strip_edges(), prefix = t.get_slice("/", 1).to_int() if "/" in t else 24 }), "Saved."))
			e.text_changed.connect(func(t: String) -> void: _drafts[v.id] = t)
			kids.append(e)
		var box := PanelContainer.new()
		box.theme_type_variation = "Field"
		for f in kids.filter(func(x: Control) -> bool: return x is LineEdit): f.add_theme_stylebox_override("normal", Kit.box(Look.c.panel, 12))
		box.add_child(Kit.column(kids, 8))
		into.add_child(box)
	if not net.managed():
		into.add_child(Kit.button("Add a network", func() -> void: App.did(net.add_net()), "Main"))
	into.add_child(Kit.toggle("Loop protection", net.data.guard, func(on: bool) -> void: App.did(net.set_guard(on))))
	into.add_child(Kit.words("With it, cables in a ring wait quietly until they are needed. Without it, messages race round the ring until nothing else gets through."))
	var p: PracticePart = game.part("practice")
	into.add_child(Kit.label("Practice", 17, 600))
	if p.data.fault:
		var n: int = p.data.fault.hurt.size()
		into.add_child(Kit.words("Something is broken: %d %s cannot reach the internet. Find it on the map. Follow a message from one of them to see where it stops." % [n, "device" if n == 1 else "devices"], false))
		into.add_child(Kit.button("I give up, put it back", func() -> void:
			var r := p.mend()
			App.say("It was this: %s." % r.tell if r.ok else r.why)))
	else:
		into.add_child(Kit.words("The game makes one mistake in your network, and you find it. Undo takes you back."))
		into.add_child(Kit.button("Break something", func() -> void:
			if not App.did(p.start(), "Somebody lost the internet. Can you find out why?"): return
			App.close_sheet()
			App.go("network")))

static func _dot(id: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(14, 14)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func() -> void: c.draw_circle(Vector2(7, 7), 6, Look.net(id), true, -1.0, true))
	return c

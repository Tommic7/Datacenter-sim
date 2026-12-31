extends Sheet
## Who wants to come, who is being built for, and who runs here. One of them can be open: `at` is an offer or a deal.

var at := ""
var asking := false # the page with your own price and focus

func title() -> String: return "Customers"
func heading() -> String:
	var c := people()
	if asking: return "What you ask"
	if c.offer(at): return Clients.who(c.offer(at).client).name
	if c.deal(at): return Clients.who(c.deal(at).client).name
	return "Customers"
func icon() -> String: return "customers"
func order() -> int: return 25 # customers are the heart of the game: in reach on a phone too
func in_dock() -> bool: return game.rules.customers
func people() -> CustomersPart: return game.part("customers")

func _to(id: String, ask := false) -> void:
	at = id
	asking = ask
	again()

func fill(into: VBoxContainer) -> void:
	var c := people()
	if asking: _asking(into)
	elif c.offer(at): _offer(into, c.offer(at))
	elif c.deal(at): _deal(into, c.deal(at))
	else: _list(into)

func _back(into: VBoxContainer) -> void: 
	var b := Kit.button("All customers", func() -> void: _to(""), "Bare", "back")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	into.add_child(b)

# ---------- the list ----------

func _list(into: VBoxContainer) -> void:
	var c := people()
	var jobs := c.open_jobs()
	if jobs:
		into.add_child(Kit.label("You promised to build", 17, 650))
		for d: Dictionary in jobs: _line(into, d.id, Clients.who(d.client).name, _left(d), c.why_not(c.job_of(d, not d.next.is_empty())), "")
	if c.data.offers:
		into.add_child(Kit.label("Would like to come", 17, 650))
		if not jobs and not c.live(): into.add_child(Kit.words("They wait for as long as you like. Only a signed job has a date."))
		for o: Dictionary in c.data.offers:
			var t := c.terms(o)
			_line(into, o.id, Clients.who(o.client).name, "%s a month" % MoneyPart.euro(t.pays), c.offer_fits(o), "Fits now")
	var live := c.live()
	if live:
		into.add_child(Kit.label("Run here", 17, 650))
		live.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pays > b.pays)
		for d: Dictionary in live:
			var why: String = c.now().out.get(d.id, "")
			var broken: String = c.kept().out.get(d.id, "") if not why and d.needs else ""
			_line(into, d.id, Clients.who(d.client).name, "%s a month" % MoneyPart.euro(c.rent(d)), ("Offline. " + why) if why else ("A promise is broken. " + broken) if broken else "", "")
	into.add_child(Kit.button("What you ask: %d%% of the usual price" % roundi(c.data.price * 100), func() -> void: _to("", true)))
	if game.part("rivals").around(): into.add_child(Kit.button("Rivals", func() -> void: App.open_sheet("rivals")))

func _line(into: VBoxContainer, id: String, name: String, value: String, bad: String, good: String) -> void:
	var b := Kit.button("", func() -> void: _to(id))
	b.name = "Open " + name
	var side := Kit.label(value, 15, 600)
	var kids: Array = [Kit.row([Kit.stretch(_short(name)), side])]
	if bad or good:
		var l := Kit.words(bad if bad else good)
		l.add_theme_color_override("font_color", Look.c.warn_ink if bad else Look.c.good_ink)
		l.add_theme_font_size_override("font_size", 15)
		kids.append(l)
	_wrap(b, Kit.column(kids, 0))
	into.add_child(b)

static func _short(name: String) -> Label:
	var l := Kit.label(name, 16, 600)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	return l

## A whole block that can be pressed.
static func _wrap(b: Button, inside: Control) -> void:
	var m := MarginContainer.new()
	for side: String in ["left", "right"]: m.add_theme_constant_override("margin_" + side, 12)
	for side: String in ["top", "bottom"]: m.add_theme_constant_override("margin_" + side, 8)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(inside)
	b.add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for c: Control in m.find_children("*", "Control", true, false): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fit := func() -> void: b.custom_minimum_size.y = m.get_combined_minimum_size().y
	m.minimum_size_changed.connect(fit)
	fit.call()

func _left(d: Dictionary) -> String:
	var due: float = d.next.due if d.next else d.due
	if due <= 0: return "No date"
	var days: float = (due - game.state.hours) / 24.0
	return "%d days left" % ceili(days) if days > 1 else "Today"

# ---------- one offer ----------

func _offer(into: VBoxContainer, o: Dictionary) -> void:
	var c := people()
	var t := c.terms(o)
	_back(into)
	into.add_child(Kit.words("“%s”" % t.say, false))
	_wants(into, o.client, t)
	var why := c.offer_fits(o)
	var state := Kit.words(why if why else "This fits on what you have.", false)
	state.add_theme_color_override("font_color", Look.c.warn_ink if why else Look.c.good_ink)
	into.add_child(state)
	var rival := c.beaten_by(o)
	if rival or o.meet:
		var who: Dictionary = RivalsPart.LIST[o.bid.rival]
		into.add_child(Kit.words(("%s asks %d%% of the usual price, and you ask %d%%. Meet that, or promise something they cannot." % [who.name, roundi(who.share * 100), roundi(c.data.price * 100)]) if rival else "You meet the price of %s." % who.name, false))
		into.add_child(Kit.toggle("Meet their price", o.meet, func(on: bool) -> void: c.meet(o.id, on)))
	for n: Dictionary in t.notices:
		var l := Kit.words(n.text)
		into.add_child(Kit.row([Kit.stretch(l), Kit.label("+4%" if n.good else "-4%", 15, 600, not n.good)]))
	var box := PanelContainer.new()
	box.theme_type_variation = "Field"
	box.add_child(Kit.column([Kit.fact("Every month", MoneyPart.euro(t.pays)), Kit.fact("Once it runs", MoneyPart.euro(t.fee - t.now)), Kit.fact("When you sign", MoneyPart.euro(t.now)), Kit.fact("Time to build", "%d days" % t.days if t.days else "No date")], 4))
	into.add_child(box)
	var sign := Kit.button("Sign", func() -> void:
		if App.did(c.accept(o.id)): _to(""), "Main")
	sign.disabled = rival != ""
	into.add_child(Kit.flow([
		sign,
		Kit.button("No, thank you", func() -> void: c.decline(o.id); _to(""))]))
	into.add_child(Kit.label("When it has to run", 16, 600))
	into.add_child(Kit.choice(CustomersPart.DATES.keys().map(func(k: String) -> Array: return [k, CustomersPart.DATES[k].name]), o.date, func(v: String) -> void: c.set_date(o.id, v)))
	into.add_child(Kit.label("How they pay", 16, 600))
	into.add_child(Kit.choice(CustomersPart.PAYS.keys().map(func(k: String) -> Array: return [k, CustomersPart.PAYS[k].name]), o.pay, func(v: String) -> void: c.set_pay(o.id, v)))
	var can := c.can_promise(o)
	if can:
		into.add_child(Kit.label("Promise more, for more money", 16, 600))
		for n: String in can: into.add_child(Kit.toggle("%s  +%d%%" % [Clients.NEEDS[n].name, roundi(Clients.NEEDS[n].more * 100)], n in o.promise, func(_on: bool) -> void: App.did(c.promise(o.id, n))))

## What they need, and how that falls over the day beside everybody else.
func _wants(into: VBoxContainer, client: String, t: Dictionary) -> void:
	var c := people()
	if t.cores:
		var day := Clients.day(client)
		var mine := PackedFloat32Array()
		for v in day: mine.append(v * t.cores)
		var under := PackedFloat32Array()
		under.resize(48)
		var most := 0
		var old := c.deal_of(client)
		for d: Dictionary in c.online_servers():
			most += c.gives(d, "cores")
			for x: Dictionary in c.now().on.get(d.id, []): if x.what == "cores" and x.id != old.get("id", ""): for i in 48: under[i] += x.n * Clients.day(x.client)[i]
		into.add_child(DayChart.make(under, mine, most))
		into.add_child(Kit.fact("At their busiest", CustomersPart.cores(t.cores)))
	if t.disks: into.add_child(Kit.fact("Files", "%d TB" % t.disks))
	for n: String in t.needs: into.add_child(Kit.column([Kit.label(Clients.NEEDS[n].name, 16, 600), Kit.words(Clients.NEEDS[n].about)], 0))

# ---------- one customer ----------

func _deal(into: VBoxContainer, d: Dictionary) -> void:
	var c := people()
	_back(into)
	if d.live:
		var why: String = c.now().out.get(d.id, "")
		into.add_child(Kit.fact("State", "Offline" if why else "Online", Look.c.warn_ink if why else Look.c.good_ink))
		if why: into.add_child(Kit.words(why, false))
		into.add_child(Kit.fact("Pays", "%s a month" % MoneyPart.euro(c.rent(d))))
	if d.next or not d.live:
		var why := c.why_not(c.job_of(d, not d.next.is_empty()))
		into.add_child(Kit.fact("To build", _left(d)))
		if why: into.add_child(Kit.words(why, false))
	_wants(into, d.client, d.next if d.next else d)
	var on := c.servers_of(d.id)
	if on:
		into.add_child(Kit.label("Runs on", 16, 600))
		into.add_child(Kit.flow(on.map(func(s: String) -> Button: return Kit.button(game.device(s).get("name", "A machine that is gone"), func() -> void: App.show_thing(s)))))
	if d.live and d.disks and "copies" not in d.needs: into.add_child(Kit.toggle("Keep every file twice", d.twice, func(yes: bool) -> void: App.did(c.keep_twice(d.id, yes))))
	if c.data.homes.has(d.id) and c.now().out.has(d.id): into.add_child(Kit.button("Move their files to another server", func() -> void: App.did(c.move_files(d.id))))

# ---------- your price ----------

func _asking(into: VBoxContainer) -> void:
	var c := people()
	_back(into)
	into.add_child(Kit.words("This holds for new deals. Whoever cannot pay it does not call. Everything on your record makes people pay more.", false))
	var less := Kit.button("Lower", func() -> void: c.set_price(c.data.price - 0.05))
	var more := Kit.button("Higher", func() -> void: c.set_price(c.data.price + 0.05))
	less.disabled = c.data.price <= CustomersPart.PRICE_LEAST + 0.001
	more.disabled = c.data.price >= CustomersPart.PRICE_MOST - 0.001
	var now := Kit.label("%d%%" % roundi(c.data.price * 100), 26, 700)
	now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	into.add_child(Kit.row([less, Kit.stretch(now), more]))
	into.add_child(Kit.fact("Can pay this", "%d in 100" % roundi(c.can_pay(c.data.price) * 100)))
	into.add_child(Kit.label("Known for", 17, 650))
	into.add_child(Kit.words("Half of the people who call will be of this kind, and they pay up to 8% more. You can change it at any time."))
	var all := [["", "Everything"]]
	for f: String in Clients.FOCUS: all.append([f, Clients.FOCUS[f].name])
	into.add_child(Kit.choice(all, c.data.focus, c.set_focus))
	if c.data.focus: into.add_child(Kit.words(Clients.FOCUS[c.data.focus].about))

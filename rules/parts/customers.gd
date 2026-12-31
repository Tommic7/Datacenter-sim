class_name CustomersPart extends Part
## Customers: offers, deals, who runs on which server, and what they pay.
## Offers wait for as long as the player likes. Only a signed job has a date.
## `place()` is the one answer to "who runs where, and why does this one not fit".

const HALF_HOURS := 48
## Share of the fee a customer pays when signing, by how many jobs you still have to finish. Nobody pays far ahead
## to somebody who is busy with everyone else.
const DEPOSIT := [0.5, 0.25, 0.0]
const SIZE := { cores = 116.0, disks = 10.0 } ## euro a month for one

## What the player chooses on the deal sheet, next to the promises. The price follows at once, so nobody has to guess.
const DATES := {
	soon = { name = "Quickly", days = 0.5, price = 1.12 },
	normal = { name = "Normal", days = 1.0, price = 1.0 },
	easy = { name = "No hurry", days = 2.0, price = 0.92 },
}
const PAYS := {
	now = { name = "More now", months = 1.5, price = 0.88 },
	even = { name = "Even", months = 1.0, price = 1.0 },
	later = { name = "More each month", months = 0.4, price = 1.14 },
}
## True things a visitor can see. Each customer looks at two of them.
const NOTICED := {
	spare = ["There is room to spare here.", "There is no room to spare here."],
	tidy = ["The cables hang neatly.", "The cables are a tangle."],
	labels = ["The cables have labels.", "Not one cable has a label."],
	cool = ["It is nice and cool in here.", "It is warm in here."],
	paths = ["Every server has a second way out.", "One loose network cable would cut a server off."],
}

func order() -> int: return 60
static func cores(n: int) -> String: return "one core" if n == 1 else "%d cores" % n

func rules() -> Dictionary:
	return {
		customers = true, ## false: nobody calls
		fee_months = 4.0, ## the one-time fee, counted in months of rent
		deadline = 1.0, ## multiplies the days to build; 0 means no date at all
		patience = 240.0, ## game hours offline before a customer leaves; 0 means they never do
		offers_shown = 4,
		goodwill = 0.0, ## what everybody pays more, as a share of the usual price
	}

func fresh() -> Dictionary:
	return {
		offers = [], ## [{ id, client, n, promise = [], date, pay }]
		deals = {}, ## id -> { id, client, n, cores, disks, needs, pays, live, due, fee, next, down, signed }
		homes = {}, ## deal id -> [[[device, terabytes], …], …]: one list for each copy of the files
		at = {}, ## deal id -> servers it ran on last, so that nobody moves without a reason
		done = {}, ## client -> how many wishes were finished
		turn = {}, ## client -> when they were last on the list; lowest calls first
		trust = {}, ## client -> 1 more for each finished wish, 1 less for each broken promise
		calls = 0,
		price = 1.0, ## what you ask, as a share of the usual price. See set_price
		focus = "", ## what you want to be known for, from Clients.FOCUS. "" is everything
		jobs = 0, ## how many jobs were ever finished
		met = 0, ## how many customers from the wide world have called
		upset = {}, ## client -> how many jobs you must finish for others before they call again
	}

func seed_game() -> void: refill()

func loaded() -> void:
	for id in data.deals.keys():
		var d: Variant = data.deals[id]
		if not d is Dictionary or not d.get("client") is String or not Clients.who(d.client): data.deals.erase(id); continue
		data.deals[id] = Game.fill(d, _blank_deal())
	data.offers = data.offers.filter(func(o: Variant) -> bool: return o is Dictionary and o.get("client") is String and o.get("n") is int and o.n >= 0 and Clients.wish(o.client, o.n) and o.get("id") is String and DATES.has(o.get("date")) and PAYS.has(o.get("pay")) and o.get("promise") is Array)
	for o: Dictionary in data.offers: if not o.get("bid") is Dictionary or (o.bid and not RivalsPart.LIST.has(o.bid.get("rival"))): o.bid = {}
	for o: Dictionary in data.offers: o.meet = o.get("meet") == true
	for id in data.homes.keys(): if not data.deals.has(id) or not data.homes[id] is Array: data.homes.erase(id)

static func _blank_deal() -> Dictionary:
	return { id = "", client = "", n = 0, cores = 0, disks = 0, needs = [], pays = 0.0, fee = 0.0, live = false, due = 0.0, next = {}, down = 0.0, signed = 0.0, twice = false, paid = 0.0 }

## A signature, a finished job and a moved customer stay as they are when the player takes back a cable.
func undone(was: Dictionary) -> void:
	for k in was: data[k] = was[k]

# ---------- the list of offers ----------

func ready_for(client: String) -> bool: ## would this customer call now?
	var n: int = data.done.get(client, 0)
	var w := Clients.wish(client, n)
	if not w or data.upset.get(client, 0) > 0: return false
	for d: Dictionary in data.deals.values(): if d.client == client and (not d.live or d.next): return false
	return data.price <= most(client) + 0.001 and w.after.all(func(p: String) -> bool: return proved(p))

## The most this customer would pay, as a share of the usual price. Everything on the record makes it more,
## and so does every job you finished for them.
func most(client: String) -> float:
	var known: float = game.part("record").data.proofs.size() * 0.03 + clampf(data.trust.get(client, 0) * 0.04, -0.1, 0.12)
	return Clients.most(client) + known + game.rules.goodwill + (0.08 if data.focus and Clients.who(client).get("sector", "") in Clients.FOCUS[data.focus].sectors else 0.0)

const PRICE_LEAST := 0.7
const PRICE_MOST := 2.0
## Your price for everything from now on. Signed deals keep theirs. Whoever cannot pay it does not call.
func set_price(share: float) -> void:
	data.price = clampf(snappedf(share, 0.05), PRICE_LEAST, PRICE_MOST)
	data.offers = data.offers.filter(func(o: Dictionary) -> bool: return data.price <= most(o.client) + 0.001)
	refill()
	game.touch("offer")
func set_focus(focus: String) -> void:
	if focus != "" and not Clients.FOCUS.has(focus): return
	data.focus = focus
	refill()
	game.touch("offer")
## Which share of all sorts of customers can pay this price now, 0 to 1. For the line beside the price.
func can_pay(share: float) -> float:
	var all := Clients.LIST.keys() + Clients.SECTORS.keys().map(func(s: String) -> String: return s + ".2.10")
	return float(all.filter(func(c: String) -> bool: return share <= most(c) + 0.001).size()) / all.size()

func proved(proof: String) -> bool:
	if proof.begins_with("place:"): return game.room.rooms().any(func(r: Dictionary) -> bool: return r.sort == proof.substr(6))
	var record := game.part("record")
	return record != null and record.data.proofs.has(proof)

## Fill the list again. Called when something happened, never because time passed.
func refill(not_now := "") -> void:
	if not game.rules.customers: return
	var on_list := {}
	for o: Dictionary in data.offers: on_list[o.client] = true
	var waiting := Clients.LIST.keys().filter(func(c: String) -> bool: return c != not_now and not on_list.has(c) and ready_for(c))
	var order_of := Clients.LIST.keys()
	waiting.sort_custom(func(a: String, b: String) -> bool:
		var x: int = data.turn.get(a, 0)
		var y: int = data.turn.get(b, 0)
		return x < y or (x == y and order_of.find(a) < order_of.find(b)))
	for d: Dictionary in deals(): # those from the wide world who want to grow
		if not Clients.LIST.has(d.client) and d.client != not_now and not on_list.has(d.client) and ready_for(d.client): waiting.append(d.client)
	while data.offers.size() < game.rules.offers_shown:
		if not waiting:
			var new := _new_caller()
			if not new: return
			waiting.append(new)
		var client: String = waiting.pop_front()
		data.calls += 1
		data.turn[client] = data.calls
		_add_offer(client)

func _add_offer(client: String) -> void:
	var n: int = data.done.get(client, 0)
	data.offers.append({ id = game.new_id("k"), client = client, n = n, promise = [], date = "normal", pay = "even", bid = game.part("rivals").bid(client, Clients.wish(client, n).needs, data.calls), meet = false })

## A rival failed, and one of their customers is looking for somebody else.
func call_in(cores: float) -> void:
	var client := "%s.%d.%d" % [Clients.SECTORS.keys()[data.met % Clients.SECTORS.size()], data.met, maxi(3, roundi(cores))]
	data.met += 1
	if data.offers.size() < 12 and ready_for(client): _add_offer(client)
	game.touch("offer")

## You bought a rival. Their customers are yours now, and each wants a place here in time. They paid their fee long ago.
func take_over(cores: float) -> void:
	for i in 3:
		var client := "%s.%d.%d" % [["shops", "night", "games"][i], data.met, maxi(3, roundi(cores * 0.2))]
		data.met += 1
		var o := { client = client, n = 0, promise = [], date = "easy", pay = "even" }
		var t := terms(o)
		var d := _blank_deal().merged({ id = game.new_id("k"), client = client, cores = t.cores, disks = t.disks, needs = [], pays = t.pays, due = game.state.hours + 40 * 24.0, signed = game.state.hours }, true)
		data.deals[d.id] = d
	_seen = -1
	game.touch("deal")

## Somebody from the wide world, or "" when nobody can pay this price. Large and small ones take turns, and all of
## them grow with the number of cores you have online.
func _new_caller() -> String:
	var cores := 0
	for d: Dictionary in online_servers(): cores += gives(d, "cores")
	for i in 60:
		var n: int = data.met
		data.met += 1
		if n % 9 == 8 and game.part("rivals").around(): # a rival is full, and rents from you
			for r: String in RivalsPart.LIST: if game.part("rivals").open(r):
				var them := "rival.%s.%d" % [r, maxi(4, roundi(maxf(40.0, cores) * 0.12))]
				if not deal_of(them) and ready_for(them): return them
		var sectors: Array = Clients.FOCUS[data.focus].sectors if data.focus and n % 2 else Clients.SECTORS.keys()
		var client := "%s.%d.%d" % [sectors[(n / 2 if data.focus else n) % sectors.size()], n, maxi(3, roundi(maxf(40.0, cores) * [0.1, 0.3, 0.16, 0.07, 0.22][n % 5]))]
		if ready_for(client): return client
	return ""

func offer(id: String) -> Dictionary:
	for o: Dictionary in data.offers: if o.id == id: return o
	return {}
func deal(id: String) -> Dictionary: return data.deals.get(id, {})
func deal_of(client: String) -> Dictionary:
	for d: Dictionary in data.deals.values(): if d.client == client: return d
	return {}
func deals() -> Array: return data.deals.values()
func open_jobs() -> Array: return deals().filter(func(d: Dictionary) -> bool: return not d.live or not d.next.is_empty()) ## signed and not finished
func live() -> Array: return deals().filter(func(d: Dictionary) -> bool: return d.live)

## Everything the deal sheet shows for an offer as it is filled in now.
func terms(o: Dictionary) -> Dictionary:
	var w := Clients.wish(o.client, o.n)
	var needs: Array = w.needs + o.promise
	var share := 1.0
	for n: String in needs: share += Clients.NEEDS[n].more
	var seen := notices(o.client)
	var look: float = seen.reduce(func(s: float, x: Dictionary) -> float: return s + (0.04 if x.good else -0.04), 0.0)
	var trust := clampf(data.trust.get(o.client, 0) * 0.05, -0.2, 0.15)
	var share_asked := asked(o, needs)
	var pays := snappedf((w.cores * SIZE.cores + w.disks * SIZE.disks) * share * (1.0 + look + trust) * share_asked * DATES[o.date].price * PAYS[o.pay].price, 10.0)
	var before := deal_of(o.client)
	var fee: float = snappedf((pays - (before.pays * 0.5 if before else 0.0)) * game.rules.fee_months * PAYS[o.pay].months, 10.0)
	var days := roundi((8 + 2 * needs.size() + ceili(w.cores / 8.0) + ceili(w.disks / 80.0)) * DATES[o.date].days * game.rules.deadline)
	return { cores = w.cores, disks = w.disks, needs = needs, pays = pays, fee = fee, now = snappedf(fee * DEPOSIT[mini(open_jobs().size(), DEPOSIT.size() - 1)], 10.0), days = days, notices = seen, trust = trust, say = w.say, grows = not before.is_empty() }

## The price of this offer as a share of the usual one: yours, or the rival's when you meet it.
func asked(o: Dictionary, needs: Array) -> float: return minf(data.price, game.part("rivals").asks(o.bid, needs)) if o.get("meet", false) else data.price
## The rival who is cheaper for this job as it stands, or "".
func beaten_by(o: Dictionary) -> String:
	var needs: Array = Clients.wish(o.client, o.n).needs + o.promise
	return o.bid.rival if o.get("bid") and asked(o, needs) > game.part("rivals").asks(o.bid, needs) + 0.001 else ""
func meet(id: String, on: bool) -> void:
	if not offer(id): return
	offer(id).meet = on
	game.touch("offer")

## Promises that could be added: proved, and not asked for already.
func can_promise(o: Dictionary) -> Array:
	var w := Clients.wish(o.client, o.n)
	return Clients.NEEDS.keys().filter(func(n: String) -> bool: return n not in w.needs and proved(Clients.NEEDS[n].proof) and (n != "copies" or w.disks > 0) and (n != "spare" or w.cores > 0))

## What this customer says about the place: [{ what, good, text }].
func notices(client: String) -> Array:
	return Clients.who(client).likes.map(func(what: String) -> Dictionary:
		var good := looks(what)
		return { what = what, good = good, text = NOTICED[what][0 if good else 1] })

func looks(what: String) -> bool:
	return game.remember("looks " + what, func() -> bool:
		var servers := online_servers()
		var wires := game.cables().filter(func(c: Dictionary) -> bool: return c.type != "power")
		match what:
			"spare": return servers.size() > 1 and filled() < 0.75
			"tidy": return not wires.is_empty() and wires.all(func(c: Dictionary) -> bool: return c.tidy)
			"labels": return not wires.is_empty() and wires.filter(func(c: Dictionary) -> bool: return c.label != "").size() * 2 >= wires.size()
			"cool": return not servers.is_empty() and servers.all(func(d: Dictionary) -> bool: return game.air.inlet(d) <= 25.0)
			"paths": return not servers.is_empty() and servers.all(func(d: Dictionary) -> bool: return ways(d).size() > 1)
		return false)

# ---------- what the player does ----------

func set_date(id: String, date: String) -> void: _change(id, "date", date, DATES)
func set_pay(id: String, pay: String) -> void: _change(id, "pay", pay, PAYS)
func _change(id: String, what: String, to: String, from: Dictionary) -> void:
	if offer(id) and from.has(to):
		offer(id)[what] = to
		game.touch("offer")

func promise(id: String, need: String) -> Dictionary: ## on or off
	var o := offer(id)
	if not o: return Game.no("That offer is gone.")
	if need in o.promise: o.promise.erase(need)
	elif need in can_promise(o): o.promise.append(need)
	else: return Game.no("Prove it first, then you can promise it.")
	game.touch("offer")
	return Game.yes()

func accept(id: String) -> Dictionary:
	var o := offer(id)
	if not o: return Game.no("That offer is gone.")
	if beaten_by(o): return Game.no("%s asks less. Meet their price, or promise something they cannot." % RivalsPart.LIST[beaten_by(o)].name)
	var t := terms(o)
	var due: float = game.state.hours + t.days * 24.0 if t.days > 0 else 0.0
	var job := { n = o.n, cores = t.cores, disks = t.disks, needs = t.needs, pays = t.pays, fee = t.fee, paid = t.now, due = due, signed = game.state.hours }
	var d := deal_of(o.client)
	if d: d.next = job
	else:
		d = _blank_deal().merged(job, true)
		d.id = game.new_id("k")
		d.client = o.client
		data.deals[d.id] = d
	data.offers.erase(o)
	game.money.earn(t.now)
	game.part("rivals").settled(o.get("bid", {}), t.cores, true)
	refill()
	game.touch("deal")
	game.happened.emit("signed", { deal = d.id, client = o.client, now = t.now })
	_seen = -1
	return Game.yes({ deal = d.id })

func decline(id: String) -> Dictionary:
	var o := offer(id)
	if not o: return Game.no("That offer is gone.")
	data.offers.erase(o)
	game.part("rivals").settled(o.get("bid", {}), Clients.wish(o.client, o.n).cores, false)
	refill(o.client)
	game.touch("offer")
	return Game.yes()

## Keep every file of this customer twice, without being asked. Costs disks, and saves them when a server dies.
func keep_twice(deal_id: String, on: bool) -> Dictionary:
	var d := deal(deal_id)
	if not d or not d.disks: return Game.no("This customer has no files here.")
	if on and d.live:
		var job := job_of(d).merged({ twice = true, home = [] }, true)
		var got := place(live().filter(func(x: Dictionary) -> bool: return x.id != d.id).map(job_of) + [job], true)
		if got.out.has(d.id): return Game.no(got.out[d.id])
		data.homes[d.id] = got.homes[d.id]
	elif not on and "copies" not in d.needs and data.homes.has(d.id): data.homes[d.id].resize(1)
	d.twice = on
	game.touch("deal")
	return Game.yes()

## Let the files of this customer find a new home, for example after a storage server died for good.
func move_files(deal_id: String) -> Dictionary:
	if not data.homes.has(deal_id): return Game.no("This customer has no files here.")
	data.homes.erase(deal_id)
	game.touch("deal")
	_seen = -1
	return Game.yes()

# ---------- who runs where ----------

func gives(d: Dictionary, what: String) -> int: return int(game.kind(d).gives.get("compute" if what == "cores" else "storage", 0))
func online_servers() -> Array:
	return game.remember("servers", func() -> Array: return game.devices().filter(func(d: Dictionary) -> bool: return game.kind(d).gives and game.network.online(d)))

## Switches this server can lose one of: those its network ports hang on that work. Two ways out means two switches.
func ways(d: Dictionary) -> Array:
	return game.remember("ways " + d.id, func() -> Array:
		var out := []
		for ref: String in game.gear.refs(d, "net"):
			var far := game.gear.far_end(ref)
			if not far: continue
			var s := game.gear.owner(far)
			if s.id not in out and game.network.online(s): out.append(s.id)
		return out)

func meets(d: Dictionary, need: String) -> bool:
	match need:
		"feeds": return game.power.on_both_feeds(d) and ways(d).any(func(s: String) -> bool: return game.power.inlets(game.device(s)).is_empty() or game.power.on_both_feeds(game.device(s)) or (ways(d).size() > 1 and _split(ways(d))))
		"switches": return ways(d).size() > 1
		"cool": return game.air.inlet(d) <= 27.0
		"checked": return "breakin" in game.network.guarded(d.id).stops
		"near": return game.room.room_of(d.rack).sort == "tower"
	return true # own, spare and copies are about more than one server

func _split(switches: Array) -> bool: # do these switches hang on different feeds?
	var feeds := {}
	for s: String in switches: for f: String in game.power.feeds_of(game.device(s)): feeds[f] = true
	return feeds.size() > 1

## A deal as place() wants it: { id, client, cores, disks, needs, home }.
func job_of(d: Dictionary, next := false) -> Dictionary:
	var from: Dictionary = d.next if next else d
	return { id = d.id, client = d.client, cores = from.cores, disks = from.disks, needs = from.needs, twice = d.twice, home = [] if next else data.homes.get(d.id, []), was = data.at.get(d.id, []) }

## Put jobs on servers, first come first served. strict: every promise must be kept, not only "it works now".
## Gives { on = { server: [{ id, what, n }] }, out = { job: why not }, homes = { job: … } }.
func place(jobs: Array, strict := false) -> Dictionary:
	var servers := online_servers()
	var by := {}
	for d: Dictionary in game.devices(): if game.kind(d).gives: by[d.id] = { d = d, up = false, load = PackedFloat32Array(), disks = gives(d, "disks"), cores = floori(gives(d, "cores") * game.part("hackers").speed_left(d.id)), owner = "", jobs = {} }
	for s: Dictionary in by.values(): s.load.resize(HALF_HOURS)
	for d: Dictionary in servers: by[d.id].up = true
	var out := { on = {}, out = {}, homes = {} }
	for id: String in by: out.on[id] = []

	for j: Dictionary in jobs: # files stay where they are, even while that server is down
		if not j.disks or not j.home or not j.home.all(func(copy: Array) -> bool: return copy.all(func(x: Array) -> bool: return by.has(x[0]))): j.home = []
		for copy: Array in j.home: for x: Array in copy:
			by[x[0]].disks -= x[1]
			_note(out, by, x[0], j, "disks", x[1])
	for j: Dictionary in jobs:
		var why := ""
		if j.disks:
			if j.home:
				var works := func(copy: Array) -> bool: return copy.all(func(x: Array) -> bool: return by[x[0]].up)
				if not j.home.any(works): why = "The server with their files is offline."
				elif strict and ("copies" in j.needs or j.get("twice", false)) and (j.home.size() < 2 or not j.home.all(works)): why = "Only one copy of their files is online."
			else:
				why = _put_files(j, by, out, strict)
		if not why and j.cores: why = _put_cores(j, by, out, strict)
		if why:
			out.out[j.id] = why
			if not j.home: _take_out(out, by, j)
	if strict: # could we lose any one server?
		for d: Dictionary in servers:
			var moved: Array = out.on[d.id].filter(func(x: Dictionary) -> bool: return x.what == "cores")
			if not moved.any(func(x: Dictionary) -> bool: return "spare" in _needs(jobs, x.id)): continue
			var loads := {} # what the others carry once they take over
			for x: Dictionary in moved:
				if _take_over(x, _needs(jobs, x.id), d.id, by, loads) and "spare" in _needs(jobs, x.id):
					out.out[x.id] = "If %s stops, there is no room for them elsewhere." % d.name
	return out

func _needs(jobs: Array, id: String) -> Array:
	for j: Dictionary in jobs: if j.id == id: return j.needs
	return []

## Cores that find no place when `gone` stops and its customers move to the others.
func _take_over(x: Dictionary, needs: Array, gone: String, by: Dictionary, loads: Dictionary) -> int:
	var left: int = x.n
	for id: String in by:
		var s: Dictionary = by[id]
		if left <= 0: break
		if id == gone or not s.up or s.cores == 0 or (s.owner and s.owner != x.id): continue
		if "own" in needs and not s.jobs.keys().all(func(o: String) -> bool: return o == x.id): continue
		var copy := { cores = s.cores, load = loads.get(id, s.load) }
		var n := mini(left, _room(copy, x.client))
		if n <= 0: continue
		_load(copy, x.client, n)
		loads[id] = copy.load
		left -= n
	return left

func _note(out: Dictionary, by: Dictionary, server: String, j: Dictionary, what: String, n: int) -> void:
	out.on[server].append({ id = j.id, client = j.client, what = what, n = n })
	by[server].jobs[j.id] = true
	if "own" in j.needs: by[server].owner = j.id

func _take_out(out: Dictionary, by: Dictionary, j: Dictionary) -> void:
	out.homes.erase(j.id)
	for id: String in out.on:
		for x: Dictionary in out.on[id].filter(func(e: Dictionary) -> bool: return e.id == j.id):
			if x.what == "disks": by[id].disks += x.n
			else: _load(by[id], j.client, -x.n)
			out.on[id].erase(x)
			by[id].jobs.erase(j.id)
			if by[id].owner == j.id: by[id].owner = ""

func _load(s: Dictionary, client: String, n: int) -> void:
	var day := Clients.day(client)
	var now: PackedFloat32Array = s.load
	for i in HALF_HOURS: now[i] += n * day[i]
	s.load = now

## Whole cores of this customer that still fit under this server's cores, at every half hour.
func _room(s: Dictionary, client: String) -> int:
	var day := Clients.day(client)
	var load: PackedFloat32Array = s.load
	var cores: float = s.cores
	var most := 9999.0
	for i in HALF_HOURS:
		var n := (cores - load[i]) / day[i]
		if n < most:
			most = n
			if n < 1.0: return 0
	return floori(most + 0.001)

## Servers this job may use, or a sentence about what is missing.
func _allowed(j: Dictionary, by: Dictionary, what: String, strict: bool) -> Variant:
	var list := by.values().filter(func(s: Dictionary) -> bool: return s.up and gives(s.d, what) > 0)
	if not list: return "No %s server is online." % ("compute" if what == "cores" else "storage")
	if strict:
		for need: String in j.needs:
			list = list.filter(func(s: Dictionary) -> bool: return meets(s.d, need))
			if not list: return { feeds = "No server keeps running when one feed fails. Its switch counts too.", switches = "No server is connected to two switches.", cool = "Every server breathes air above 27 degrees.", checked = "The street can reach every server. They need a firewall in front.", near = "No server stands in the middle of the city." }[need]
	list = list.filter(func(s: Dictionary) -> bool: return (s.owner == "" or s.owner == j.id) and ("own" not in j.needs or s.jobs.keys().all(func(id: String) -> bool: return id == j.id)))
	if not list: return "Every server already has another customer on it." if "own" in j.needs else "Every server belongs to a customer who wants it alone."
	return list

func _put_files(j: Dictionary, by: Dictionary, out: Dictionary, strict: bool) -> String:
	var home := []
	var used := {}
	for copy in (2 if "copies" in j.needs or j.get("twice", false) else 1):
		var list: Variant = _allowed(j, by, "disks", strict)
		if list is String: return list
		list = list.filter(func(s: Dictionary) -> bool: return s.disks > 0 and not used.has(s.d.id))
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: # the tightest server that takes everything, otherwise the emptiest
			var x: bool = a.disks >= j.disks
			var y: bool = b.disks >= j.disks
			if x and y and a.cores != b.cores: return a.cores < b.cores # files belong on storage servers, away from the work
			return x if x != y else (a.disks < b.disks if x else a.disks > b.disks))
		var left: int = j.disks
		var here := []
		for s: Dictionary in list:
			var n := mini(left, s.disks)
			if n <= 0: break
			here.append([s.d.id, n])
			used[s.d.id] = true
			left -= n
		if left > 0:
			if copy == 1: return "The second copy needs %d more terabytes on another storage server." % left
			return "Short of %d terabytes on storage servers." % left
		home.append(here)
	for copy: Array in home: for x: Array in copy:
		by[x[0]].disks -= x[1]
		_note(out, by, x[0], j, "disks", x[1])
	out.homes[j.id] = home
	return ""

func _put_cores(j: Dictionary, by: Dictionary, out: Dictionary, strict: bool) -> String:
	var list: Variant = _allowed(j, by, "cores", strict)
	if list is String: return list
	var room := {}
	for s: Dictionary in list: room[s.d.id] = _room(s, j.client)
	var left: int = j.cores
	while left > 0:
		var best := {}
		var score := -INF
		for s: Dictionary in list:
			var n: int = room[s.d.id]
			if n <= 0: continue
			var v := float(-n) if n >= left else float(n) - 100000.0 # the tightest that takes all of it, otherwise the roomiest
			if s.d.id in j.was: v += 200000.0
			if v > score: score = v; best = s
		if not best: break
		var take := mini(left, room[best.d.id])
		_load(best, j.client, take)
		_note(out, by, best.d.id, j, "cores", take)
		room[best.d.id] = 0
		left -= take
	if left <= 0: return ""
	if "own" in j.needs: return "Short of %s on servers of their own." % cores(left)
	return "Short of %s around %s." % [cores(left), _worst(j, list)]

func _worst(j: Dictionary, list: Array) -> String: # the moment their busy hours clash most with the others
	var day := Clients.day(j.client)
	var at := 0
	var least := INF
	for i in HALF_HOURS:
		var free := 0.0
		for s: Dictionary in list: free += s.cores - s.load[i]
		if free - j.cores * day[i] < least: least = free - j.cores * day[i]; at = i
	return "%02d:%02d" % [at >> 1, 30 * (at % 2)]

## The customers who are online now, on their servers.
func now() -> Dictionary: return game.remember("placed", func() -> Dictionary: return place(live().map(job_of)))
## The same, but counting every promise.
func kept() -> Dictionary: return game.remember("kept", func() -> Dictionary: return place(live().map(job_of), true))

func is_up(deal_id: String) -> bool: return deal(deal_id).get("live", false) and not now().out.has(deal_id)

## Every server this customer runs on, or ran on before they went offline.
func servers_of(deal_id: String) -> Array:
	var out: Array = data.at.get(deal_id, []).duplicate()
	for copy: Array in data.homes.get(deal_id, []): for x: Array in copy: if x[0] not in out: out.append(x[0])
	return out

## The customers who would go offline if this server stopped now: [deal id].
func lost_without(server: String) -> Array:
	var got := now()
	var by := {}
	for d: Dictionary in online_servers():
		var load := PackedFloat32Array()
		load.resize(HALF_HOURS)
		by[d.id] = { up = true, cores = floori(gives(d, "cores") * game.part("hackers").speed_left(d.id)), load = load, owner = "", jobs = {} }
		for x: Dictionary in got.on[d.id]:
			by[d.id].jobs[x.id] = true
			if "own" in deal(x.id).needs: by[d.id].owner = x.id
			if x.what == "cores": _load(by[d.id], x.client, x.n)
	var out := []
	var loads := {}
	for x: Dictionary in got.on.get(server, []):
		var fails: bool
		if x.what == "cores": fails = _take_over(x, deal(x.id).needs, server, by, loads) > 0
		else: fails = not data.homes[x.id].any(func(copy: Array) -> bool: return copy.all(func(h: Array) -> bool: return h[0] != server and by.has(h[0])))
		if fails and x.id not in out: out.append(x.id)
	return out

## Would this offer or signed job fit now, next to everybody who is live? "" or why not.
func why_not(job: Dictionary) -> String:
	var others := live().filter(func(d: Dictionary) -> bool: return d.id != job.id).map(job_of)
	return place(others + [job], true).out.get(job.id, "")
func offer_fits(o: Dictionary) -> String:
	var t := terms(o)
	var d := deal_of(o.client)
	return why_not({ id = d.get("id", "new"), client = o.client, cores = t.cores, disks = t.disks, needs = t.needs, twice = d.get("twice", false), home = [], was = [] })

## How busy a server is at this moment, 0 to 1. The power part asks this.
func load_of(d: Dictionary, hour := -1.0) -> float:
	if hour < 0: hour = fposmod(game.state.hours, 24.0)
	var i := int(hour * 2) % HALF_HOURS
	var used := 0.0
	var has := maxf(1.0, gives(d, "cores") if gives(d, "cores") else gives(d, "disks"))
	for x: Dictionary in now().on.get(d.id, []): used += x.n * Clients.day(x.client)[i]
	return clampf(used / has, 0.0, 1.0)

## Cores in use through the day on one server, for the chart on its card.
func day_of(d: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(HALF_HOURS)
	for x: Dictionary in now().on.get(d.id, []): if x.what == "cores": for i in HALF_HOURS: out[i] += x.n * Clients.day(x.client)[i]
	return out

## Share of all cores in use at the busiest moment.
func filled() -> float:
	var total := 0.0
	var use := PackedFloat32Array()
	use.resize(HALF_HOURS)
	for d: Dictionary in online_servers():
		total += gives(d, "cores")
		var day := day_of(d)
		for i in HALF_HOURS: use[i] += day[i]
	var most := 0.0
	for v in use: most = maxf(most, v)
	return most / total if total else 1.0

# ---------- the clock ----------

var _seen := -1

func tick(hours: float, _seconds: float) -> void:
	if not data.deals: return
	if game.revision != _seen:
		_go_live()
		_seen = game.revision
	var income := 0.0
	var lost := []
	for d: Dictionary in deals():
		var date: float = d.next.due if d.next else 0.0 if d.live else d.due
		if date > 0 and game.state.hours > date: lost.append([d.id, "late"]); continue
		if not d.live: continue
		if now().out.has(d.id):
			if d.down == 0.0: game.happened.emit("customer_off", { customer = d.id, name = Clients.who(d.client).name, machines = servers_of(d.id), why = now().out[d.id] })
			if game.part("rivals").carries(d.cores): # the partner runs them for now, for half the money
				d.down = maxf(d.down, hours)
				income += d.pays * 0.5
				continue
			d.down += hours
			if game.rules.patience > 0 and d.down > game.rules.patience: lost.append([d.id, "down"])
			continue
		if d.down > 0:
			d.down = 0.0
			game.happened.emit("customer_on", { customer = d.id })
		income += rent(d)
	game.money.earn(income * hours / MoneyPart.MONTH * game.rules.income)
	for x: Array in lost: _lose(x[0], x[1])

## What this customer pays a month now. A promise that is not kept is not paid for.
func rent(d: Dictionary) -> float:
	if not d.live or now().out.has(d.id): return 0.0
	if not d.needs or not kept().out.has(d.id): return d.pays
	var share := 1.0
	for n: String in d.needs: share += Clients.NEEDS[n].more
	return d.pays / share
func income() -> float: return live().reduce(func(n: float, d: Dictionary) -> float: return n + rent(d), 0.0) * game.rules.income

func _go_live() -> void:
	for d: Dictionary in deals():
		if d.live and not d.next: continue
		var job := job_of(d, not d.next.is_empty())
		job.home = []
		var others := live().filter(func(x: Dictionary) -> bool: return x.id != d.id).map(job_of)
		var got := place(others + [job], true)
		if got.out.has(d.id): continue
		if d.next:
			d.merge(d.next, true)
			d.next = {}
		d.live = true
		d.due = 0.0
		d.down = 0.0
		if got.homes.has(d.id): data.homes[d.id] = got.homes[d.id]
		else: data.homes.erase(d.id)
		data.done[d.client] = d.n + 1
		data.trust[d.client] = data.trust.get(d.client, 0) + 1
		game.money.earn(d.fee - d.paid)
		for c: String in data.upset: data.upset[c] = maxi(0, data.upset[c] - 1)
		refill()
		game.touch("deal")
		var known := [] # who may come and try the door from now on
		if live().size() >= 3: known.append("breakin")
		if d.n > 1: known.append("flood")
		if "checked" in d.needs: known.append("clever")
		data.jobs += 1
		if data.jobs % 3 == 0: game.part("hackers").stir(known) # so there is time to do something after a warning
		game.happened.emit("live", { deal = d.id, client = d.client, n = d.n, needs = d.needs })
	var on: Dictionary = now().on
	for d: Dictionary in live(): if not now().out.has(d.id): data.at[d.id] = on.keys().filter(func(s: String) -> bool: return on[s].any(func(x: Dictionary) -> bool: return x.id == d.id and x.what == "cores"))

func _lose(id: String, why: String) -> void:
	var d := deal(id)
	data.trust[d.client] = data.trust.get(d.client, 0) - 1
	data.upset[d.client] = 2
	if why == "late": game.money.earn(-(d.next.paid if d.next else d.paid)) # the deposit goes back
	if d.next and why == "late": d.next = {} # they stay with what they had
	else:
		data.deals.erase(id)
		data.homes.erase(id)
		data.at.erase(id)
	refill()
	game.touch("deal")
	if deal(id).is_empty(): game.happened.emit("customer_left", { customer = id, name = Clients.who(d.client).name, why = why })
	else: game.happened.emit("too_late", { customer = id, name = Clients.who(d.client).name })

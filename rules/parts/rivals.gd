class_name RivalsPart extends Part
## Three other companies in the same business. They only move when the player does: when a job is signed, turned down
## or finished. Rule `rivals`: false in easy mode and the sandbox.
## happened: rival_failed, rival_bought { rival, name }.

## share: what they ask, of the usual price. strong: the promises they can keep.
const LIST := {
	north = { name = "Northwind Hosting", about = "Cheap, and proud of it. One feed, one switch, no spare server.", share = 0.8, strong = [], cores = 90 },
	lantern = { name = "Blue Lantern", about = "Never down. Everything in there is double.", share = 1.0, strong = ["spare", "feeds", "switches", "cool"], cores = 220 },
	kestrel = { name = "Kestrel Vaults", about = "Safe and private. Every file twice, behind two doors.", share = 1.1, strong = ["own", "copies", "checked", "cool"], cores = 160 },
}
const FROM_JOB := 5 ## they notice you after this many finished jobs
const CORE_PRICE := 420.0 ## euro for each core of a company you buy
const HELP := 0.3 ## share of a partner's cores that your customers may use when you are down

func order() -> int: return 65
func rules() -> Dictionary: return { rivals = true }
func choices() -> Dictionary: return { rivals = { group = "Customers", name = "Rivals", about = "Off: nobody else bids for your customers." } }

func fresh() -> Dictionary:
	var all := {}
	for r: String in LIST: all[r] = { cores = float(LIST[r].cores), most = float(LIST[r].cores), state = "open", won = 0, lost = 0 } ## state: open, failed, yours. won: jobs they took from you
	return { all = all, partner = "" }

func loaded() -> void:
	var blank := fresh()
	var out := {}
	for r: String in LIST:
		out[r] = Game.fill(data.all[r], blank.all[r]) if data.all.get(r) is Dictionary else blank.all[r]
		if not is_finite(out[r].cores) or out[r].cores < 0: out[r].cores = blank.all[r].cores
		if out[r].state not in ["open", "failed", "yours"]: out[r].state = "open"
	data.all = out
	if not open(data.partner): data.partner = ""
func undone(was: Dictionary) -> void: for k in was: data[k] = was[k]

func begin() -> void: game.happened.connect(func(what: String, _info: Dictionary) -> void: if what == "live" and around(): _grow())

func around() -> bool: return game.rules.rivals and game.rules.customers and game.part("customers").data.jobs >= FROM_JOB
func open(r: String) -> bool: return data.all.has(r) and data.all[r].state == "open"
func racks(r: String) -> int: return ceili(data.all[r].cores / 64.0)

## Every job you finish, the whole market grows a little.
func _grow() -> void: for r: String in LIST: if open(r): _size(r, data.all[r].cores * 0.02)
func _size(r: String, by: float) -> void:
	var x: Dictionary = data.all[r]
	x.cores = maxf(0.0, x.cores + by)
	x.most = maxf(x.most, x.cores)
	if x.cores < x.most * 0.3: _fail(r)

func _fail(r: String) -> void:
	data.all[r].state = "failed"
	if data.partner == r: data.partner = ""
	game.happened.emit("rival_failed", { rival = r, name = LIST[r].name })
	for i in 3: game.part("customers").call_in(data.all[r].most * 0.12)

## A bid on this job, or {}. Every third job, by somebody who can keep everything it asks.
func bid(client: String, needs: Array, turn: int) -> Dictionary:
	if not around() or turn % 3 or client.begins_with("rival"): return {}
	var able := LIST.keys().filter(func(r: String) -> bool: return open(r) and needs.all(func(n: String) -> bool: return n in LIST[r].strong))
	if not able: return {}
	return { rival = able[(turn / 3) % able.size()] }
## What they ask for this job, as a share of the usual price. INF: they cannot do what you promise.
func asks(b: Dictionary, needs: Array) -> float:
	if not b or not open(b.get("rival", "")) or not needs.all(func(n: String) -> bool: return n in LIST[b.rival].strong): return INF
	return LIST[b.rival].share

func settled(b: Dictionary, cores: float, mine: bool) -> void: ## the customer has chosen
	if not b or not open(b.get("rival", "")): return
	data.all[b.rival]["lost" if mine else "won"] += 1
	_size(b.rival, -maxf(cores, 4.0) * 1.5 if mine else maxf(cores, 4.0))

# ---------- what the player does ----------

func price(r: String) -> float: return roundf(data.all[r].cores * CORE_PRICE / 100.0) * 100.0
func fee(r: String) -> float: return snappedf(data.all[r].cores * 6.0, 10.0) ## a month, for working together

func team_up(r: String) -> Dictionary: ## "" to stop
	if r and not open(r): return Game.no("They are not there any more.")
	data.partner = r
	game.touch("rivals")
	return Game.yes()

## Their customers move to you, their machines come on the trolley, and you learn from it.
func buy(r: String) -> Dictionary:
	if not open(r): return Game.no("They are not there any more.")
	var why := game.money.cannot(price(r))
	if why: return Game.no(why)
	var size: float = data.all[r].cores
	game.money.pay(price(r), LIST[r].name)
	data.all[r].state = "yours"
	if data.partner == r: data.partner = ""
	for i in clampi(int(size / 40.0), 1, 8): game.gear.add("compute")
	game.part("customers").take_over(size)
	game.touch("rivals")
	game.happened.emit("rival_bought", { rival = r, name = LIST[r].name })
	game.forget_undo()
	return Game.yes()

## While your customer is offline: does the partner run them for now?
func carries(cores: float) -> bool: return open(data.partner) and cores <= data.all[data.partner].cores * HELP
func tick(hours: float, _s: float) -> void: if open(data.partner): game.money.earn(-fee(data.partner) * hours / MoneyPart.MONTH)

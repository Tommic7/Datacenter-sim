class_name MoneyPart extends Part
## Cash, what was earned and spent, and the electricity bill.

const MONTH := 720.0 ## game hours

func order() -> int: return 2

func rules() -> Dictionary:
	return {
		money = true, ## false: nothing costs anything
		start_cash = 24000.0,
		energy_price = 0.28, ## euro for one kWh
		income = 1.0, ## multiplies what customers pay
	}

func fresh() -> Dictionary: return { cash = 0.0, earned = 0.0, energy = 0.0, spent = 0.0 }
func seed_game() -> void: data.cash = game.rules.start_cash

## Why the player cannot pay this, or "".
func cannot(price: float) -> String:
	if not game.rules.money or price <= data.cash: return ""
	return "That costs %s, and you have %s." % [euro(price), euro(data.cash)]

func pay(price: float, what: String) -> void:
	if not game.rules.money or price <= 0: return
	data.cash -= price
	data.spent += price
	game.happened.emit("paid", { price = price, what = what })

func refund(price: float) -> void: if game.rules.money: data.cash += price

## Money customers bring in, bit by bit. Undo does not take it back.
func earn(amount: float) -> void:
	if not game.rules.money: return
	data.cash += amount
	data.earned += amount

## What electricity costs a month at the load of now, with what the sun, wind and water make taken off.
func energy_a_month() -> float: return game.green.cost_now() * MONTH

func tick(hours: float, _s: float) -> void:
	var cost := game.green.settle(hours)
	if not game.rules.money: return
	data.cash -= cost
	data.energy += cost

func undone(was: Dictionary) -> void: # what was earned and used in the meantime stays
	data.cash += (was.earned - data.earned) - (was.energy - data.energy)
	data.earned = was.earned
	data.energy = was.energy

static func euro(n: float) -> String:
	var t := str(absi(roundi(n)))
	var out := ""
	for i in t.length(): out += ("," if i and (t.length() - i) % 3 == 0 else "") + t[i]
	return ("-€" if roundi(n) < 0 else "€") + out

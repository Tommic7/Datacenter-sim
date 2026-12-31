class_name PlacesPart extends Part
## Moving on to a bigger place. The old one stays yours, and customers may run in any of them.

## sort -> { price, rent (a month), about }. The size of each place is in RoomPart.PLACES.
const OFFER := {
	closet = { price = 0, rent = 60, about = "One small rack, one power feed, and only the door for cooling." },
	garage = { price = 2800, rent = 220, about = "Two or three racks, a wall cooler, and still one power feed." },
	room = { price = 9500, rent = 700, about = "Two power feeds, so a power fault no longer has to stop you. Rows of racks fit." },
	factory = { price = 90000, rent = 5200, about = "Huge, with tall racks and twice the power on each strip." },
	tower = { price = 260000, rent = 16000, about = "Small and dear, but in the middle of the city. Customers who want quick answers only look here." },
}

func order() -> int: return 4
func rules() -> Dictionary: return { rent = 1.0 } ## multiplies the rent of every place

func rent() -> float:
	return game.room.rooms().reduce(func(n: float, r: Dictionary) -> float: return n + OFFER.get(r.sort, { rent = 0 }).rent, 0.0) * game.rules.rent

func tick(hours: float, _seconds: float) -> void:
	if game.rules.customers: game.money.earn(-rent() * hours / MoneyPart.MONTH)

func cannot(sort: String) -> String:
	if not OFFER.has(sort): return "There is no such place."
	return game.money.cannot(OFFER[sort].price)

## Rent a new place. It comes with one rack and a carrier panel.
func open(sort: String) -> Dictionary:
	var why := cannot(sort)
	if why: return Game.no(why)
	game.mark()
	game.money.pay(OFFER[sort].price, RoomPart.PLACES[sort].name)
	var r := game.room.add_room(sort)
	var rack := game.room.add_rack(RoomPart.PLACES[sort].rack_at, "down", RoomPart.PLACES[sort].units, r.id)
	game.gear.add("carrier", { rack = rack.id, slot = 0, on = true })
	game.touch("place")
	game.happened.emit("moved_in", { room = r.id, sort = sort })
	return Game.yes({ room = r.id, rack = rack.id })

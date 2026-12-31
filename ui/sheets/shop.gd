extends Sheet
func title() -> String: return "Shop"
func icon() -> String: return "shop"
func order() -> int: return 50

func fill(into: VBoxContainer) -> void:
	for k: Dictionary in game.catalog.for_sale():
		var why := game.lock_reason(k.lock) if k.lock else ""
		_offer(into, k.name, why if why else k.about, k.price, why != "", func() -> void:
			if App.did(game.gear.buy(k.kind), "%s is on the trolley." % k.name): App.go("rack"))
	var units: int = game.room.PLACES.get(game.room.get_room().sort, {}).get("units", 24)
	_offer(into, "Rack, %d units" % units, "With a power strip for every feed. It is placed for you; drag it where you want it.", game.room.rack_price(units), false, func() -> void:
		var room: String = App.stage.views.room.room().id
		var at := game.room.free_spot(room)
		if at.x < 0: App.say("There is no floor left for a rack."); return
		var r := game.room.buy_rack(at, "down", units, room)
		if App.did(r): App.go("room", { room = room }); App.show_thing(r.rack))

	var here: String = App.stage.views.room.room().id
	var w := game.water
	var no_unit := game.lock_reason("water:unit")
	_offer(into, "Cooling unit", no_unit if no_unit else "Pumps cool water round this place, for racks with hoses and for liquid baths.", int(game.rules.unit_price), no_unit != "", func() -> void:
		var r := w.buy_unit(here)
		if App.did(r): App.go("room", { room = here }); App.show_thing(r.unit))
	if w.units_in(here):
		var no_bath := game.lock_reason("water:bath")
		_offer(into, "Liquid bath, %d units" % units, no_bath if no_bath else "Machines lie in a liquid that carries no current. No fans, no noise, no warm air. Hard disks cannot go in.", w.bath_price(units), no_bath != "", func() -> void:
			var at := game.room.free_spot(here)
			if at.x < 0: App.say("There is no floor left for a bath."); return
			var r := w.buy_bath(at, here)
			if App.did(r): App.go("room", { room = here }); App.show_thing(r.rack))

	var saved: TemplatesPart = game.part("templates")
	for t: Dictionary in saved.data.list.values():
		var why := saved.locked(t)
		_offer(into, t.name, why if why else "Your own rack with %d machines, cables and all." % t.machines.size(), saved.price(t), why != "", func() -> void:
			var room: String = App.stage.views.room.room().id
			var at := game.room.free_spot(room)
			if at.x < 0: App.say("There is no floor left for a rack."); return
			var r := saved.build(t.id, at, "down", room)
			if App.did(r): App.go("room", { room = room }); App.show_thing(r.rack))

func _offer(into: VBoxContainer, name: String, about: String, price: int, locked: bool, run: Callable) -> void:
	var buy := Kit.button(MoneyPart.euro(price) if game.rules.money else "Take", run, "Tint")
	buy.name = "Buy " + name
	buy.disabled = locked or game.money.cannot(price) != ""
	buy.custom_minimum_size.x = 84
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	into.add_child(Kit.row([Kit.stretch(Kit.column([Kit.label(name, 17, 600), Kit.words(about)], 2)), buy], 14))

extends CardPart
func order() -> int: return 10
func title(id: String) -> String: return game.room.cooler(id).get("name", "")

func fill(into: VBoxContainer, id: String) -> void:
	if game.room.cooler(id): into.add_child(Kit.words("Keeps the room cool. Drag it to another place if you like."))

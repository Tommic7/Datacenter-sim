extends CardPart
## What a thing would tell you if you listened to it. For players without sound this says the same.
func order() -> int: return 12
func fill(into: VBoxContainer, id: String) -> void:
	for t: String in App.game.part("noise").about(id): into.add_child(Kit.words(t, false))

extends CardPart
## On the card of a machine that is down, or was a moment ago: the way to "What went wrong".
func order() -> int: return 80

func fill(into: VBoxContainer, id: String) -> void:
	if game.part("story").tells_about(id): into.add_child(Kit.button("What went wrong?", func() -> void: App.open_sheet("story")))

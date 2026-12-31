class_name CardPart extends RefCounted
## Something on the card of a selected thing. Put a script that extends CardPart in ui/cards/ and it is found by itself.
## Several files may add to the same card, in the order they ask for.

var game: Game:
	get: return App.game

## Show the card again after a change that is not in the game, such as an open choice.
func again() -> void: App.selected_changed.emit()

func order() -> int: return 100
## `id` is a machine "d3", a port "d3:eth1", a cable "c7", a rack "r2", an air handler "a1"…
func title(_id: String) -> String: return ""
## Return nothing, and leave `into` alone, when this part has nothing to say about `id`.
func fill(_into: VBoxContainer, _id: String) -> void: pass

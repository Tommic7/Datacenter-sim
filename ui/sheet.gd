class_name Sheet extends RefCounted
## A panel such as the shop. Put a script that extends Sheet in ui/sheets/ and it is found by itself; its file name is its id.

var game: Game:
	get: return App.game

## Show the panel again after a change that is not in the game, such as an open choice.
func again() -> void: App.selected_changed.emit()

func title() -> String: return "" ## on its button
func heading() -> String: return title() ## above the panel
func icon() -> String: return "more"
func order() -> int: return 100
func in_dock() -> bool: return true
## A small number on its button, or 0.
func badge() -> int: return 0
## Put controls from Kit in `into`. Called again whenever the game changes while the sheet is open.
func fill(_into: VBoxContainer) -> void: pass
func beside() -> bool: return false ## true: the view stays in use while this is open, so it keeps room on a phone

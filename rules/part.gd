class_name Part extends RefCounted
## One system of the game: power, network, customers and so on.
## Put a script that extends Part in rules/parts/ and the game finds it by itself. The file name is its id.
## A part holds no state of its own: everything that must be saved goes in `data`, as plain values.

var game: Game
var id: StringName

## This part's own section of the save.
var data: Dictionary:
	get: return game.state.parts[id]

## Lower runs first, at the start and on every tick. Core parts use 0 to 50.
func order() -> int: return 100

## Rules this part adds, with the numbers a normal game uses. Modes and the player can change them.
func rules() -> Dictionary: return {}

## Which of them the player may change one by one, in words. See LIST in rules/parts/ownrules.gd.
func choices() -> Dictionary: return {}

## Rules this part changes while the game runs, on top of everything the mode and the player chose. `now` is what they are.
## Call game.bend_again() when the answer changes.
func bends(_now: Dictionary) -> Dictionary: return {}

## The section as it is in a new game.
func fresh() -> Dictionary: return {}

## Machine kinds this part adds, id -> spec. See rules/catalog.gd.
func kinds() -> Dictionary: return {}

## Sorts of part this part adds for the workbench, id -> spec. See SORTS in rules/parts/bench.gd.
func part_sorts() -> Dictionary: return {}

## Called once, when every part exists. Connect to the game's signals here.
func begin() -> void: pass

## Put things in a brand-new game.
func seed_game() -> void: pass

## A save was opened, or an undo happened. Check values that came from outside.
func loaded() -> void: pass

## Undo just put an older state back. `was` is this part's section from a moment ago:
## copy over what an undo may not give back, such as money earned since.
func undone(_was: Dictionary) -> void: pass

## Fixed steps of the clock. The same length every time, however fast the screen draws.
func tick(_hours: float, _seconds: float) -> void: pass

## Why this thing cannot be used yet, in one plain sentence, or "" if this part has no objection.
func lock_reason(_what: String) -> String: return ""

## Warnings this part has for the player right now: [{ id, level, target, title, fix }]. See rules/parts/alerts.gd.
func alerts() -> Array: return []

## True on one tick of every ten. Slow things such as heat and wear need no more than that.
func each_second() -> bool: return posmod(roundi(game.state.hours / maxf(Game.TICK * game.rules.hours_per_second, 0.00001)), 10) == 0

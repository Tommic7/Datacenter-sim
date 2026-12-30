class_name AirPart extends Part
## The temperature of the air. A placeholder: the power and cooling thread replaces the inside of this file.

func order() -> int: return 15

## Degrees in front of this machine.
func inlet(d: Dictionary) -> float: return room(game.rack(d.rack).get("room", ""))
## Degrees in the room.
func room(id := "") -> float: return game.room.get_room(id).get("target", 22.0)

class_name AirPart extends Part
## The temperature of the air. A placeholder: the power and cooling thread replaces the inside of this file.

func order() -> int: return 15

## Degrees in front of this machine.
func inlet(_d: Dictionary) -> float: return room()
## Degrees in the room.
func room() -> float: return game.room.data.target

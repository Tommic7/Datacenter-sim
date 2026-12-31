extends Node
## What belongs to the player and not to one game: looks and comfort. Autoloaded as Player, kept in its own file.
## A new setting needs one line in DEFAULTS, and shows up in the settings sheet once it is in ROWS there.

signal setting_changed(name: String)

const FILE := "user://settings.json"
const DEFAULTS := {
	look = "auto", ## a key of Look.LOOKS, or "auto": Daylight, and After hours when the device is dark
	shading = true, textures = true, roughness = true,
	calm = false, ## less movement, steady lights
	wait = true, ## time stands still while another program is in front
	buzz = true, ## a phone shakes a little when something clicks or lands
	text = 1.0, ## size of the interface
	sound = 0.7, ## 0 is silence, 0.7 as made, 1 louder
	hear_machines = true, hear_rooms = true, hear_hands = true,
}

var _all: Dictionary = DEFAULTS.duplicate()
var keep := true ## false in tests and plays, so they never touch the player's own settings

func _init() -> void:
	if FileAccess.file_exists(FILE):
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if read is Dictionary: _all.merge(Game.fill(read, DEFAULTS), true)
	_colours()

func _ready() -> void: DisplayServer.set_system_theme_change_callback(func() -> void: if _all.look == "auto": change("look", "auto"))

func get_set(name: String) -> Variant: return _all.get(name)

func change(name: String, value: Variant) -> void:
	_all[name] = value
	if keep:
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(_all, "\t"))
	if name == "look": _colours()
	setting_changed.emit(name)

func dark_device() -> bool: return DisplayServer.is_dark_mode_supported() and DisplayServer.is_dark_mode()
func _colours() -> void:
	if not Look.LOOKS.has(_all.look): _all.look = "auto"
	Look.use(_all.look if _all.look != "auto" else "after_hours" if dark_device() else "daylight")
	RenderingServer.set_default_clear_color(Look.c.wall)

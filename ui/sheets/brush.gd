extends Sheet
## The paint brush: choose a colour, then tap or stroke over anything in any view.
static var colour := "#2f62b5"
static var alike := false

func title() -> String: return "Paint"
func icon() -> String: return "M4 20c3 0 5-1 5-3.5A2.5 2.5 0 0 0 4 16c0 2-1 3-2 3.5M8.5 14.5 19 4l2 2-10.500 10.500"
func order() -> int: return 60
func beside() -> bool: return true

func fill(into: VBoxContainer) -> void:
	into.add_child(Kit.words("Tap or stroke over what you want to paint."))
	into.add_child(Swatches.pick(colour, func(c: String) -> void: colour = c; App.sheet_changed.emit()))
	into.add_child(Kit.toggle("Everything alike", alike, func(on: bool) -> void: alike = on; App.sheet_changed.emit()))
	if not App.stage.brush.is_valid():
		App.stage.brush = _stroke
		if not App.sheet_changed.is_connected(_stop): App.sheet_changed.connect(_stop)

func _stroke(id: String) -> bool:
	var r := game.looks.paint(game.looks.alike(id) if alike else [id], colour)
	return r.ok
func _stop() -> void:
	if App.sheet == "brush": return
	App.stage.brush = Callable()
	game.end_group()
	App.sheet_changed.disconnect(_stop)

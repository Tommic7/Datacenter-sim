extends Node
## Puts the window together: the stage with the views, and the interface around it.

func _ready() -> void:
	get_window().min_size = Vector2i(320, 320)
	add_child(Stage.new())
	var top := CanvasLayer.new()
	add_child(top)
	App.stage.go("rack")
	top.add_child(Shell.new())
	add_child(Ears.new())
	if App.slot: App.open_slot(App.slot)
	App.stage.fit(false)

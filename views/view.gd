class_name View extends Node2D
## A place you can pan and zoom. Put a script that extends View in views/<name>/view.gd and it is found by itself.
## Everything is in millimetres. Drawing goes in Layers: things that rarely change apart from things that move.

var game: Game:
	get: return App.game
var zoom := 1.0 ## screen pixels in one millimetre. The stage sets this.
var at := Vector2.ZERO ## the millimetre in the middle of the free part of the screen
var framed := true ## still showing home(), so it may be fitted again when the window changes

func title() -> String: return name
func icon() -> String: return "room"
func order() -> int: return 100
func in_dock() -> bool: return true

## What to show at first, and how far the player may move and zoom.
func home() -> Rect2: return Rect2(0, 0, 1000, 1000)
func bounds() -> Rect2: return home()
func zooms() -> Vector2: return Vector2(0.05, 12)

func enter(_where: Dictionary) -> void: pass
func leave() -> void: pass
## The free part of the screen changed.
func resized() -> void: pass

## The one question about what is under a finger: an id, or "". `reach` is how far off a finger may be, in mm.
func pick(_p: Vector2, _reach: float) -> String: return ""
## Where a thing is, or an empty Rect2 when it is not in this view.
func place_of(_id: String) -> Rect2: return Rect2()
## Turn to where this thing can be seen. False when it is not in this view.
func bring(_id: String) -> bool: return false

func tap(p: Vector2, reach: float) -> void: App.select(pick(p, reach))
## A finger or the mouse starts to drag. Return true to take it; otherwise the view pans.
func grab(_p: Vector2, _reach: float) -> bool: return false
func drag(_p: Vector2) -> void: pass
func drop(_p: Vector2) -> void: pass
func hover(_p: Vector2, _reach: float) -> void: pass
func cancel() -> void: drop(Vector2.INF)

## Round buttons beside the view: [{ id, label, icon, run }]
func tools() -> Array: return []
func redraw() -> void:
	for l in find_children("*", "Node2D", true, false): l.queue_redraw()

## Draw under (z < 0) or over (z > 0) the view. Other parts use this for heat, signals, warnings and so on.
func add_layer(paint: Callable, z := 10, moving := false, under: Node = null) -> Layer:
	var l := Layer.new(paint, moving)
	l.view = self
	l.z_index = z
	(under if under else self).add_child(l)
	return l

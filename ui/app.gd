extends Node
## The running program: the game that is open, what is on screen and what is selected. Autoloaded as App.
## Everything on screen has an id: a machine "d3", a port "d3:psu1", a cable "c7", a rack "r2", an air handler "a1".

signal selected_changed
signal view_changed
signal sheet_changed
## Something a player would hear or feel that is not part of the rules: "thud", "grab", "tick". `at` is in mm in the view on screen.
signal felt(what: String, id: String, strength: float)
signal said(text: String, action: String, run: Callable)

var game: Game
var slot := "main"
var view := "" ## name of the folder in views/
var selected := ""
var sheet := "" ## name of the file in ui/sheets/, or ""
var stage: Stage
var shell: Shell
var _away := false # the window is behind another one, or the phone shows another app
var _dirty := false
var _since := 0.0

func _init() -> void: game = Game.new()

func _ready() -> void:
	game.changed.connect(func(_w: String) -> void: _dirty = true)
	game.restored.connect(func() -> void: if selected and not exists(selected): select(""))
	game.happened.connect(_tell)
	felt.connect(_buzz)

## A short shake of the phone for what a hand does.
func _buzz(what: String, _id: String, strength: float) -> void:
	if not OS.has_feature("mobile") or not Player.get_set("buzz"): return
	Input.vibrate_handheld({ grab = 8, press = 12, click = 18, thud = 14 }.get(what, 10) + int(14 * clampf(strength, 0, 1)))

func _tell(what: String, info: Dictionary) -> void:
	match what:
		"tripped": say(("%s stands in water, so it switched itself off." if info.get("by") == "water" else "%s switched itself off. It carried too much.") % game.device(info.device).name, "Show it", func() -> void: show_thing(info.device))
		"live":
			var d: Dictionary = game.part("customers").deal(info.deal)
			say("%s is online." % Clients.who(info.client).name + (" %s came in." % MoneyPart.euro(d.fee - d.paid) if d.fee > d.paid else ""))
		"customer_off": say("%s went offline. %s" % [info.name, info.get("why", "")])
		"customer_left": say("%s left. %s" % [info.name, "It was not ready in time." if info.why == "late" else "They were offline for too long."])
		"too_late": say("%s stays with what they had. The new part was not ready in time." % info.name)
		"test_over": say("Proved: %s." % game.part("record").tests[info.test].name if info.passed else info.why, "" if info.passed else "Try again", func() -> void: open_sheet("progress"))
		"hackers_warn", "hackers_in": say(info.text + " " + info.fix, "Show it" if info.targets else "", func() -> void: if info.targets: show_thing(info.targets[0]))
		"goal": say("You reached your goal: %s." % info.text)
		"rival_failed": say("%s went out of business. Some of their customers are calling you." % info.name, "Customers", func() -> void: open_sheet("customers"))
		"outage_over": say("Everything is back online.", "What went wrong?", func() -> void: open_sheet("story"))

## Open the player's save, or begin a new game.
func open_slot(name: String) -> void:
	slot = name
	if Store.exists(slot):
		var why := Store.read(game, slot)
		if why == "": return
		say(why + " A copy is kept, and a new game is open.")
	game.start()

func save() -> void:
	if slot: Store.write(game, slot)
	_dirty = false
	_since = 0.0

func _process(dt: float) -> void:
	if not (_away and Player.get_set("wait")): game.advance(dt)
	_since += dt
	if _since > (1.5 if _dirty else 15.0): save()
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: _away = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN: _away = false
	# closing the window, or leaving the app on a phone
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST] and game and game.state.next > 1: save()

func exists(id: String) -> bool:
	if ":" in id: return not game.gear.port(id).is_empty()
	return game.device(id) or game.cable(id) or game.rack(id) or game.room.cooler(id) or id in ["internet", "message"] or game.part("wireless").data.clients.has(id) or stage.views.values().any(func(v: View) -> bool: return v.place_of(id) != Rect2())

func select(id: String) -> void:
	if id: close_sheet()
	if id == selected: return
	selected = id
	selected_changed.emit()

func go(name: String, where := {}) -> void: stage.go(name, where)
func open_sheet(name: String) -> void:
	if name: select("")
	sheet = name
	sheet_changed.emit()
func close_sheet() -> void: if sheet: open_sheet("")

## Take the player to a thing, wherever it is, and select it.
func show_thing(id: String) -> void:
	close_sheet()
	stage.show_thing(id)
	select(id)

## A short message. `action` puts a button beside it.
func say(text: String, action := "", run := Callable()) -> void: said.emit(text, action, run)

## Show the player why something did not work, or say that it did.
func did(result: Dictionary, text := "") -> bool:
	if not result.ok: say(result.why)
	elif text: say(text)
	return result.ok

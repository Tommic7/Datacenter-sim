class_name SandboxPart extends Part
## What only sandbox mode can do: play in a copy of a save, go back in time, bend the laws of nature, and share a layout as text.
## Everything free and unlocked comes from the mode's own rules, see modes.gd.

const SLOT := "sandbox"
const SPEEDS := [0.0, 0.1, 1.0, 3.0, 8.0] ## 0.1 is slow enough to follow one packet
const EVERY := 5.0 ## seconds of game clock between two moments to go back to
const KEEP := 13 ## moments, so a little over a minute
const CODE := "DE1."
const BIGGEST := 20_000_000 ## bytes of an opened code

var laws: Dictionary = {} # name of a rule -> how it is shown, see law()
var _moments: Array[Dictionary] = [] # { at, state }, oldest first, never saved
var _clock := 0.0 # seconds

func order() -> int: return 95
func fresh() -> Dictionary: return { copy_of = "" } ## the save this is a copy of

func begin() -> void:
	game.changed.connect(func(why: String) -> void: if why in ["new", "restore"]: _moments.clear())
	law("busy", "How hard machines work", 0.0, 1.0, 0.05)
	law("start_seconds", "Seconds to start up", 0.0, 60.0, 1.0)
	law("hours_per_second", "Hours in one second", 0.1, 24.0, 0.1)

func on() -> bool: return game.state.mode == "sandbox"

# ---------- a copy of a save ----------

## Copy the save in `slot` into the sandbox's own slot and open it here. The save itself is only read.
func open_copy(slot: String) -> String:
	if slot == SLOT: return "That is the sandbox itself."
	var copy := Game.new()
	var why := Store.read(copy, slot)
	if why: return why
	copy.state.parts.sandbox.copy_of = slot
	return _enter(copy)

func _enter(copy: Game) -> String:
	copy.state.own_rules = {}
	copy.set_mode("sandbox")
	return game.from_text(copy.to_text())

# ---------- time ----------

## Seconds the player can go back now.
func can_rewind() -> float: return _clock - _moments[0].at if on() and _moments else 0.0

## Put the whole room back as it was at least so many seconds ago. Unlike undo this also takes back what happened by itself.
func rewind(seconds := EVERY) -> bool:
	if not on() or not _moments: return false
	var i := _moments.size() - 1
	while i > 0 and _clock - _moments[i].at < seconds - 0.01: i -= 1
	var then: Dictionary = _moments[i].state.duplicate(true)
	then.speed = game.state.speed
	_clock = _moments[i].at
	_moments = _moments.slice(0, i)
	game.state = then
	game.forget_undo()
	game.set_mode("sandbox") # the rules of that moment
	game.restored.emit()
	return true

func tick(_hours: float, seconds: float) -> void:
	if not on(): return
	_clock += seconds
	if _moments and _clock - _moments[-1].at < EVERY: return
	_moments.append({ at = _clock, state = game.state.duplicate(true) })
	if _moments.size() > KEEP: _moments.pop_front()

# ---------- laws of nature ----------

## Let players bend a rule in the sandbox, with a slider. Any part can add its own in begin().
func law(rule: String, label: String, least: float, most: float, step: float) -> void: laws[rule] = { rule = rule, label = label, least = least, most = most, step = step }

func bend(rule: String, value: float) -> Dictionary:
	if not on(): return Game.no("Laws only bend in the sandbox.")
	if not laws.has(rule) or not game.rules.has(rule): return Game.no("There is no such law.")
	game.mark("law " + rule)
	game.set_rule(rule, clampf(value, laws[rule].least, laws[rule].most))
	return Game.yes()
func bent() -> Array: return laws.keys().filter(func(r: String) -> bool: return game.state.own_rules.has(r))
func straighten() -> void: ## everything back to normal
	game.mark()
	for r: String in bent(): game.state.own_rules.erase(r)
	game.set_mode("sandbox")

# ---------- layouts as text ----------

func to_code() -> String:
	return CODE + Marshalls.raw_to_base64(game.to_text().to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))

## Open somebody's layout. It comes from outside, so it goes through the same checks as a save.
func from_code(code: String) -> String:
	var bad := "That is not a layout code."
	for space in ["\n", "\r", " ", "\t"]: code = code.replace(space, "") # chat apps break long lines
	if not code.begins_with(CODE): return bad
	var raw := Marshalls.base64_to_raw(code.substr(CODE.length()))
	if raw.size() < 18 or raw[0] != 0x1f or raw[1] != 0x8b: return bad
	var text := raw.decompress_dynamic(BIGGEST, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	if not text: return bad
	var copy := Game.new()
	var why := copy.from_text(text)
	if why: return bad
	return _enter(copy)

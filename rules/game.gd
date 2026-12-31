class_name Game extends RefCounted
## One running game. Knows nothing about screens, so tests and the automatic player use it without a window.
## All of the state is plain data in `state`. Keep ids, not the dictionaries: an undo replaces them all.

## Anything changed. `why` is a short word such as "cable" or "restore".
signal changed(why: String)
## Something worth reacting to happened: "delivered", "tripped", "connected"…
signal happened(what: String, info: Dictionary)
## The whole state was replaced: a new game, an opened save or an undo.
signal restored
signal rules_changed

const VERSION := 1
const TICK := 0.1 ## seconds of game clock in one step
const UNDO := 60

const BASE_RULES := {
	hours_per_second = 1.0, ## game hours in one second at speed 1
	locks = true, ## false: everything can be used from the start
}

var state: Dictionary = {}
var rules: Dictionary = {}
var catalog: Catalog
var parts: Dictionary = {} ## id -> Part, in the order they run
var revision := 0

# The parts everyone asks questions of. Another file can take over the job as long as it keeps the class name.
var room: RoomPart
var gear: GearPart
var money: MoneyPart
var power: PowerPart
var network: NetworkPart
var air: AirPart
var faults: FaultsPart
var supply: SupplyPart
var hardware: HardwarePart
var alerts: AlertsPart
var bench: BenchPart
var wiring: WiringPart
var looks: LooksPart

## Who is acting now: "player", "rule" or "robot". See act_as.
var who := "player"

var _past: Array[Dictionary] = []
var _group := ""
var _left := 0.0
var _memo: Dictionary = {}
var _holding := 0

func _init(mode := "realistic") -> void:
	catalog = Catalog.new(self)
	var found: Array[Part] = []
	for file in ResourceLoader.list_directory("res://rules/parts"):
		if file.ends_with(".gd") and ResourceLoader.exists("res://rules/parts/" + file):
			var p: Part = load("res://rules/parts/" + file).new()
			p.id = StringName(file.get_basename())
			p.game = self
			found.append(p)
	found.sort_custom(func(a: Part, b: Part) -> bool: return a.order() < b.order() or (a.order() == b.order() and String(a.id) < String(b.id)))
	for p in found:
		parts[p.id] = p
		if p.id in self: set(p.id, p)
		catalog.add_all(p.kinds())
	state = _fresh(mode)
	_merge_rules()
	for p in found: p.begin()

func part(name: StringName) -> Part: return parts.get(name)

# ---------- state ----------

func _fresh(mode: String) -> Dictionary:
	var sections := {}
	for p: Part in parts.values(): sections[p.id] = p.fresh()
	return { v = VERSION, next = 1, mode = mode, own_rules = {}, hours = 0.0, speed = 1.0, kinds = {}, racks = {}, devices = {}, cables = {}, parts = sections }

## A new game in one of the modes in rules/modes.gd. `seed` false gives an empty room, for tests and the sandbox.
func start(mode := "realistic", seed := true, own := {}) -> Game:
	state = _fresh(mode)
	state.own_rules = own.duplicate(true)
	forget_undo()
	_merge_rules()
	for p: Part in parts.values(): p.loaded()
	if seed: for p: Part in parts.values(): p.seed_game()
	forget_undo()
	touch("new")
	restored.emit()
	return self

## A fresh id such as "d12".
func new_id(prefix: String) -> String:
	var n: int = state.next
	state.next = n + 1
	return prefix + str(n)

## Say that something changed. Every action calls this once.
func touch(why: String) -> void:
	revision += 1
	_memo.clear()
	if _holding == 0: changed.emit(why)

## Run several changes and tell the rest of the game only once.
func together(why: String, work: Callable) -> Variant:
	_holding += 1
	var out: Variant = work.call()
	_holding -= 1
	touch(why)
	return out

## Work something out once, and keep the answer until anything changes.
func remember(key: String, work: Callable) -> Variant:
	if not _memo.has(key): _memo[key] = work.call()
	return _memo[key]

static func no(why: String) -> Dictionary: return { ok = false, why = why }
static func yes(more := {}) -> Dictionary: return { ok = true, why = "" }.merged(more, true)

# ---------- rules, in three layers ----------

func _merge_rules() -> void:
	rules = BASE_RULES.duplicate(true)
	for p: Part in parts.values(): rules.merge(p.rules(), true)
	_layer(Modes.LIST.get(state.mode, {}).get("rules", {}))
	_layer(state.own_rules)
	for p: Part in parts.values(): _layer(p.bends(rules))

func _layer(changes: Dictionary) -> void:
	for k in changes: # an unknown name or a wrong sort of value from an old save is left out
		if not rules.has(k): continue
		var was: Variant = rules[k]
		var now: Variant = changes[k]
		if typeof(was) == TYPE_FLOAT and typeof(now) == TYPE_INT: now = float(now)
		if typeof(was) == typeof(now) and not (now is float and not is_finite(now)): rules[k] = now

## A part's bends() would answer something else now.
func bend_again() -> void:
	_merge_rules()
	rules_changed.emit()
	touch("rules")

func set_mode(mode: String) -> void:
	state.mode = mode
	_merge_rules()
	rules_changed.emit()
	touch("rules")

## The player's own change to one rule. null puts the mode's own value back.
func set_rule(name: String, value: Variant) -> void:
	if value == null: state.own_rules.erase(name)
	else: state.own_rules[name] = value
	_merge_rules()
	rules_changed.emit()
	touch("rules")

# ---------- locks ----------

func lock_reason(what: String) -> String:
	if not rules.locks: return ""
	for p: Part in parts.values():
		var why := p.lock_reason(what)
		if why: return why
	return ""

func unlocked(what: String) -> bool: return lock_reason(what) == ""

# ---------- undo ----------

## Call before changing anything the player may want back. Calls with the same `group` in a row are one step,
## for a brush stroke or a drag. end_group() closes it.
func mark(group := "") -> void:
	if who != "player": return
	if group and group == _group and not _past.is_empty(): return
	_group = group
	_past.append(state.duplicate(true))
	if _past.size() > UNDO: _past.pop_front()

func end_group() -> void: _group = ""
func unmark() -> void: if who == "player": _past.pop_back()
func can_undo() -> bool: return not _past.is_empty()
func forget_undo() -> void:
	_past.clear()
	_group = ""

func undo() -> bool:
	if _past.is_empty(): return false
	var was := state
	state = _past.pop_back()
	_group = ""
	state.hours = was.hours # the clock never runs backwards
	state.speed = was.speed
	for p: Part in parts.values(): p.undone(was.parts[p.id])
	_merge_rules()
	touch("undo")
	restored.emit()
	return true

## Let a rule or a robot do something. Undo then takes back the player's own moves and leaves this standing:
## the change is made in the older states as well.
func act_as(name: String, work: Callable) -> Variant:
	var before := state.duplicate(true)
	var was := who
	who = name
	var out: Variant = work.call()
	who = was
	if not _past.is_empty():
		var change := _difference(before, state)
		for old in _past: _apply(old, change)
	return out

static func _difference(a: Dictionary, b: Dictionary) -> Dictionary: # key -> { gone }, { now } or { inside }
	var out := {}
	for k in a: if not b.has(k): out[k] = { gone = true }
	for k in b:
		if not a.has(k): out[k] = { now = b[k], fresh = true }
		elif a[k] is Dictionary and b[k] is Dictionary:
			var inside := _difference(a[k], b[k])
			if inside: out[k] = { inside = inside }
		elif typeof(a[k]) != typeof(b[k]) or a[k] != b[k]:
			out[k] = { more = b[k] - a[k] } if a[k] is float and b[k] is float else { now = b[k] }
	return out

static func _apply(to: Dictionary, change: Dictionary) -> void:
	for k in change:
		var c: Dictionary = change[k]
		if c.has("gone"): to.erase(k)
		elif c.has("inside"):
			if to.get(k) is Dictionary: _apply(to[k], c.inside)
		elif c.has("more"):
			if to.get(k) is float: to[k] += c.more
		elif to.has(k) or c.has("fresh"): to[k] = c.now.duplicate(true) if c.now is Dictionary or c.now is Array else c.now

# ---------- the clock ----------

## Call with real seconds since the last call. Runs whole ticks and keeps the rest for next time.
func advance(real_seconds: float) -> void:
	if state.speed <= 0.0: return
	_left += minf(real_seconds, 0.25) * state.speed
	while _left >= TICK:
		_left -= TICK
		tick()

func tick() -> void:
	var hours: float = TICK * rules.hours_per_second
	state.hours += hours
	for p: Part in parts.values(): p.tick(hours, TICK)

## Let game time pass at once, for tests and the automatic player.
func run_hours(hours: float) -> void:
	for i in roundi(hours / (TICK * rules.hours_per_second)): tick()
func run_seconds(seconds: float) -> void:
	for i in roundi(seconds / TICK): tick()

# ---------- things ----------

func rack(id: String) -> Dictionary: return state.racks.get(id, {})
func device(id: String) -> Dictionary: return state.devices.get(id, {})
func cable(id: String) -> Dictionary: return state.cables.get(id, {})
## What this machine is made of: its kind, then what its parts add up to, then the machine's own changes in d.spec.
func kind(d: Dictionary) -> Dictionary:
	if not d.has("parts") and not d.get("spec"): return catalog.kind(d.kind)
	return remember("kind " + d.id, func() -> Dictionary: return built(d, catalog.kind(d.kind)))
func built(d: Dictionary, base: Dictionary) -> Dictionary:
	var k := bench.kind_of(d, base) if d.has("parts") and base.build else base
	return k.merged(d.spec, true) if d.get("spec") else k
func racks() -> Array: return state.racks.values()
func devices() -> Array: return state.devices.values()
func cables() -> Array: return state.cables.values()

# ---------- saving ----------

## Plain text with nothing in it that can run. Types survive: 5 stays whole, 5.0 stays a fraction.
func to_text() -> String: return JSON.stringify(JSON.from_native(state), "", false, true)

## Open a save. Returns "" when it worked, or a plain sentence. Nothing changes when it did not.
func from_text(text: String) -> String:
	var read := JSON.new()
	if read.parse(text) != OK: return "This save is damaged and cannot be read."
	var raw: Variant = JSON.to_native(read.data)
	if not raw is Dictionary or not raw.get("v") is int: return "This is not a save of this game."
	if raw.v > VERSION: return "This save was made by a newer version of the game."
	var clean := _checked(raw)
	if clean.is_empty(): return "This save is damaged and cannot be read."
	state = clean
	forget_undo()
	_merge_rules()
	for p: Part in parts.values(): p.loaded()
	touch("restore")
	restored.emit()
	return ""

## Keep what fits, leave out what does not, and refuse a save whose main shape is wrong.
func _checked(raw: Dictionary) -> Dictionary:
	var out := _fresh("realistic")
	for k in out:
		if not raw.has(k) or k == "parts": continue
		if typeof(raw[k]) == typeof(out[k]): out[k] = raw[k]
		elif out[k] is float and raw[k] is int: out[k] = float(raw[k])
		else: return {}
	if not is_finite(out.hours) or not is_finite(out.speed) or out.next < 1: return {}
	if not Modes.LIST.has(out.mode): out.mode = "realistic"
	var sections: Variant = raw.get("parts")
	if sections is Dictionary:
		for p in out.parts: # a part added since this save was made starts fresh
			if sections.get(p) is Dictionary: out.parts[p] = fill(sections[p], out.parts[p])
	bench.learn(out)
	for k in out.kinds.keys():
		if not (k is String and out.kinds[k] is Dictionary and catalog.good(out.kinds[k])): out.kinds.erase(k)
	return gear.checked(out)

## `given`, with every missing or wrongly typed value taken from `base`. Extra keys stay.
static func fill(given: Dictionary, base: Dictionary) -> Dictionary:
	var out := given.duplicate(true)
	for k in base:
		if out.get(k) is int and base[k] is float: out[k] = float(out[k])
		if not out.has(k) or (base[k] != null and typeof(out[k]) != typeof(base[k])): out[k] = base[k]
	return out

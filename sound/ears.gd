class_name Ears extends Node
## Plays what SoundMix decides, from where the player looks. It only listens and never changes the game.
## Hands: App.felt("lid", id, 1.0) plays sound/files/lid_1 to _4, so a new sound needs a file and that line, no code here.

const FILES := "res://sound/files/"
const BUSES := ["Machines", "Rooms", "Hands"]
const VOICES := 24
const SHOTS := 6
const REST_AFTER := 3 ## rounds of an alarm
## How a look sounds: the material changes, the meaning does not. A look can also say it itself: sound = "soft", "dry" or "toy".
const STYLE := { blueprint = "dry", dark = "soft", night = "soft", after_hours = "soft", toy = "toy", toybox = "toy", toy_box = "toy" }

var playing: Dictionary = {} ## key -> { spot, v, db, over_db, pan, cut, rate, time }
var shots: Array = [] ## the last few one-shots, for tests: { sound, id }
var _free: Array = [] # spots nobody uses: { bus, main, over, pan, low }
var _hands: Array = []
var _next_hand := 0
var _kinds: Dictionary = {} # "plug_data" -> how many files
var _last: Dictionary = {} # sound -> the variant heard last
var _taken := "" # the machine a hand just pulled out of its rack
var _tripped: Dictionary = {}
var _due: Dictionary = {} # sound -> the moment the next one may begin
var _since := 1.0
var _clock := 0.0
var _heard_now: Array = [] # [noises], waiting to be mixed
var _rested: Dictionary = {}
var _marks: Array = [] # layers that show what is heard
var _trouble: Array = []
var _style := ""

func _ready() -> void:
	name = "Ears"
	for f in ResourceLoader.list_directory(FILES):
		var base := f.get_basename()
		if f.ends_with(".ogg") and base.right(2).trim_prefix("_").is_valid_int(): _kinds[base.left(-2)] = maxi(_kinds.get(base.left(-2), 0), base.right(1).to_int())
	if AudioServer.get_bus_effect_count(0) == 0:
		var hall := AudioEffectReverb.new() # effect 0, for halls. The recordings already hold a small room
		hall.room_size = 0.85
		hall.damping = 0.7
		hall.hipass = 0.2
		hall.dry = 1.0
		hall.wet = 0.0
		AudioServer.add_bus_effect(0, hall)
		AudioServer.add_bus_effect(0, AudioEffectLowPassFilter.new()) # effect 1, for looks
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for b: String in BUSES: AudioServer.set_bus_volume_db(_bus(b, "Master"), 0.0 if b == "Hands" else 6.0)
	for i in VOICES: _free.append(_spot("Voice %d" % i, "Machines"))
	for i in SHOTS: _hands.append(_spot("Hand %d" % i, "Hands"))
	App.game.happened.connect(_on_happened)
	App.game.changed.connect(_on_changed)
	App.game.restored.connect(_on_restored)
	App.felt.connect(_on_felt)
	App.view_changed.connect(func() -> void: _since = 1.0)
	App.selected_changed.connect(func() -> void: _since = 1.0)
	Player.setting_changed.connect(func(_n: String) -> void: _settings())
	for v: String in ["rack", "room"]:
		if App.stage.views.has(v): _marks.append(App.stage.views[v].add_layer(_draw_marks, 8))
	_on_restored()
	_settings()

func _bus(called: String, to: String) -> int:
	var i := AudioServer.get_bus_index(called)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(i, called)
	AudioServer.set_bus_send(i, to)
	return i

func _spot(called: String, to: String) -> Dictionary:
	var i := _bus(called, to)
	while AudioServer.get_bus_effect_count(i): AudioServer.remove_bus_effect(i, 0)
	var s := { bus = called, main = AudioStreamPlayer.new(), over = AudioStreamPlayer.new(), pan = AudioEffectPanner.new(), low = AudioEffectLowPassFilter.new() }
	s.low.resonance = 0.5
	AudioServer.add_bus_effect(i, s.low)
	AudioServer.add_bus_effect(i, s.pan)
	for p: AudioStreamPlayer in [s.main, s.over]:
		p.bus = called
		add_child(p)
	return s

func _settings() -> void:
	var loud: float = Player.get_set("sound")
	AudioServer.set_bus_mute(0, loud <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(loud * loud, 0.0001) / 0.49))
	for b: String in BUSES: AudioServer.set_bus_mute(AudioServer.get_bus_index(b), not Player.get_set("hear_" + b.to_lower()))
	var look: String = Player.get_set("look")
	_style = Look.LOOKS.get(look, {}).get("sound", STYLE.get(look, ""))
	var low: AudioEffectLowPassFilter = AudioServer.get_bus_effect(0, 1)
	low.cutoff_hz = { soft = 5500.0, toy = 6500.0, dry = 11000.0 }.get(_style, 20000.0)
	low.resonance = 0.5

# ---------- the steady sounds ----------

func ear() -> Dictionary:
	var views := App.stage.views
	var out := { room = "", rack = "", selected = App.selected, at = _at }
	if App.view == "rack": out.rack = views.rack.rack().get("id", ""); out.room = views.rack.rack().get("room", "")
	elif App.view == "room": out.room = views.room.room().get("id", "")
	else: out.room = App.game.room.get_room().get("id", "")
	if ":" in out.selected: out.selected = App.game.gear.owner(out.selected).get("id", "")
	return out

## Where a thing is on the screen, -1 to 1 both ways, or null when it is not in this view.
func _at(id: String) -> Variant:
	if not App.stage.now or not id: return null
	var r: Rect2 = App.stage.now.place_of(id)
	if r.size == Vector2.ZERO: return null
	var half := App.stage.free.size / 2
	return (App.stage.to_screen(r.get_center()) - App.stage.free.get_center()) / half.max(Vector2.ONE)

func _process(dt: float) -> void:
	_clock += dt
	_since += dt
	if _heard_now: _listen() # in the next frame, so that a big hall never costs two things at once
	elif _since > 0.25:
		_since = 0.0
		_heard_now = [App.game.part("noise").now()]
	for key: String in playing.keys(): _follow(key, dt)
	if _trouble and not Player.get_set("calm"): _show()

func _listen() -> void:
	var noise: NoisePart = App.game.part("noise")
	var all: Array = _heard_now[0]
	_heard_now = []
	var was := _trouble
	_trouble = all.filter(func(n: Dictionary) -> bool: return noise.sorts[n.sort].tell != "")
	if _trouble != was: _show()
	var want := {}
	for v: Dictionary in SoundMix.mix(all, noise.sorts, ear()): want[v.key] = v
	for key: String in _rested.keys(): if not want.has(key): _rested.erase(key) # it stopped, so next time it may sound again
	for key: String in playing: if not want.has(key): playing[key].v = {}
	for key: String in want:
		if _rested.has(key): continue
		if playing.has(key): playing[key].v = want[key]
		elif _free: _begin(key, want[key])
	var place := App.game.room.get_room(ear().room)
	(AudioServer.get_bus_effect(0, 0) as AudioEffectReverb).wet = clampf((place.w * place.h - 60.0) / 600.0, 0.0, 1.0) * 0.2 if place and _style != "dry" else 0.0

func _begin(key: String, v: Dictionary) -> void:
	var s: Dictionary = _free.pop_back()
	AudioServer.set_bus_send(AudioServer.get_bus_index(s.bus), v.bus)
	playing[key] = { spot = s, v = v, db = -60.0, over_db = -60.0, pan = v.pan, cut = v.cut, rate = v.rate, time = 0.0 }
	s.main.stream = _loop(v.file)
	var from: float = fposmod(SoundMix.number(key) * 3.7, s.main.stream.get_length()) if not v.alarm else 0.0 # so machines with the same recording are not in step
	s.main.volume_db = -60.0
	s.main.play(from)
	s.over.stream = _loop(v.over) if v.over else null
	s.over.volume_db = -60.0
	if v.over: s.over.play(from)
	if v.starts: play(v.starts, "")

func _loop(file: String) -> AudioStream:
	var s: AudioStream = load(FILES + file + ".ogg")
	if s is AudioStreamOggVorbis: s.loop = true
	return s

func _follow(key: String, dt: float) -> void:
	var p: Dictionary = playing[key]
	var s: Dictionary = p.spot
	var v: Dictionary = p.v
	p.time += dt
	if v and v.alarm and p.time > s.main.stream.get_length() * REST_AFTER: _rested[key] = true; p.v = {}; v = {}
	# fans take a moment to speed up, and less to slow down. A new voice comes in from silence
	var up: float = v.db if v else -70.0
	var ease_by := 1.0 - exp(-dt / (0.9 if up > p.db and key.begins_with("fan") else 0.35))
	p.db = _ease_db(p.db, up, ease_by)
	p.over_db = _ease_db(p.over_db, v.over_db if v else -70.0, ease_by)
	if v:
		for f: String in ["pan", "cut", "rate"]: p[f] = lerpf(p[f], v[f], 1.0 - exp(-dt / 0.4))
	elif p.db < -58.0:
		s.main.stop()
		s.over.stop()
		_free.append(s)
		playing.erase(key)
		return
	s.main.volume_db = p.db
	s.over.volume_db = p.over_db
	s.main.pitch_scale = lerpf(1.0, p.rate, 0.25) if s.over.stream else p.rate # moving air has no note, so only the hum on top follows
	s.over.pitch_scale = p.rate
	s.pan.pan = p.pan
	s.low.cutoff_hz = p.cut

## Halfway between linear and dB, so that a sound neither jumps in nor hangs around.
static func _ease_db(a: float, b: float, by: float) -> float: return linear_to_db(maxf(0.0003, lerpf(sqrt(db_to_linear(a)), sqrt(db_to_linear(b)), by) ** 2))

# ---------- hands, switches and relays ----------

func _on_restored() -> void: # another game, or an undo: nothing clicks
	_tripped = App.game.power.data.tripped.duplicate()
	_taken = ""
	_heard_now = []
	_since = 1.0

func _on_changed(_why: String) -> void:
	var now: Dictionary = App.game.power.data.tripped
	for id: String in _tripped: if not now.has(id): play("breaker", id, -3.0, 1.12) # put back by hand
	_tripped = now.duplicate()

func _on_happened(what: String, info: Dictionary) -> void:
	if what == "lab_sound":
		_sound(SoundMix.notes(info.bytes), _heard(info.gadget), 0.0, 1.0)
		return
	if what in ["mounted", "unmounted"]:
		var by_hand: bool = what == "unmounted" and _taken == info.device
		_taken = ""
		if by_hand: return # heard when it was taken hold of
	var s := SoundMix.shot(App.game, what, info)
	if s: play(s.sound, s.id)

func _on_felt(what: String, id: String, strength: float) -> void:
	match what:
		"grab":
			if App.game.device(id).get("rack"): _taken = id; play("slide_out", id)
		"thud": if strength > 0.04: play("set_down", id, linear_to_db(clampf(strength, 0.05, 1.0)))
		_: if _kinds.has(what): play(what, id, linear_to_db(clampf(strength, 0.05, 1.0)))

## Play one of the variants of a one-shot, never the same one twice in a row. Many at once come one after another.
func play(sound: String, id: String, db := 0.0, rate := 1.0) -> void:
	var file := "toy_" + sound if _style == "toy" and _kinds.has("toy_" + sound) else sound
	if not _kinds.has(file): return
	var wait: float = maxf(0.0, _due.get(sound, 0.0) - _clock)
	if wait > 0.5: return # a whole rack at once: a few clicks say enough
	_due[sound] = _clock + wait + 0.1
	var pick: int = (_last.get(file, 0) + randi_range(1, _kinds[file] - 1)) % _kinds[file] if _kinds[file] > 1 else 0
	_last[file] = pick
	shots.append({ sound = sound, id = id })
	if shots.size() > 20: shots.pop_front()
	var d := App.game.gear.owner(id) if ":" in id else App.game.device(id)
	if sound in ["slide_in", "slide_out", "set_down"] and d: rate *= SoundMix.pitch_of(App.game.kind(d).kg)
	var where := _heard(d.get("id", id))
	if wait > 0.0: await get_tree().create_timer(wait).timeout
	_sound(load(FILES + file + "_%d.ogg" % (pick + 1)), where, db + randf_range(-1.5, 1.0), rate * randf_range(0.96, 1.04))

func _heard(id: String) -> Dictionary:
	var e := ear()
	e.selected = ""
	var rack: String = App.game.device(id).get("rack", "")
	return SoundMix.heard({ sort = "", id = id, rack = rack if rack else e.rack, room = App.game.room.room_of(rack).get("id", e.room) }, NoisePart.SORT, e)

func _sound(stream: AudioStream, where: Dictionary, db: float, rate: float) -> void:
	var s: Dictionary = _hands[_next_hand]
	_next_hand = (_next_hand + 1) % SHOTS
	s.pan.pan = where.pan
	s.low.cutoff_hz = where.cut
	s.main.stream = stream
	s.main.volume_db = where.db + db
	s.main.pitch_scale = rate
	s.main.play()
	if _style == "dry": # short, without its echo
		var t := create_tween()
		t.tween_interval(0.14)
		t.tween_property(s.main, "volume_db", where.db + db - 30.0, 0.12)

# ---------- everything heard is also shown ----------

func _show() -> void: for l: Layer in _marks: if l.is_visible_in_tree(): l.queue_redraw()

func _draw_marks(p: Pen) -> void:
	var done := {}
	for n: Dictionary in _trouble:
		var id: String = n.id
		var r: Rect2 = App.stage.now.place_of(id)
		if r.size == Vector2.ZERO and App.view == "room": id = n.rack; r = App.stage.now.place_of(id)
		if r.size == Vector2.ZERO or done.has(id): continue
		done[id] = true
		var size := clampf(15.0 * p.px, 0.0, r.size.y * 1.4)
		var at := Vector2(r.end.x - size * 1.7, r.get_center().y) if App.view == "rack" else r.position + Vector2(r.size.x, 0)
		if App.view == "rack" and r.size.x < 100: at = Vector2(r.get_center().x, r.position.y + size)
		p.circle(at, size, Look.c.panel)
		for i in 3: # three waves that run outward
			var glow := 1.0 if Player.get_set("calm") else 0.35 + 0.65 * maxf(0.0, sin(_clock * 5.0 - i * 1.1))
			p.to.draw_arc(at - Vector2(size * 0.5, 0), size * (0.35 + 0.3 * i), -0.75, 0.75, 14, Color(Look.c.warn_ink, glow), size * 0.13, true)

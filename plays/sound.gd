# real time
extends Play
## Listens to the real game: what plays, how loud it comes out, and what the player sees of it.
## The recording of the whole play lands in shots/sound.wav.

var tape := AudioEffectCapture.new()
var all := PackedVector2Array()

## Seconds of the real output, as dB (average).
func listen(seconds := 1.5) -> float:
	_keep()
	var from := all.size()
	await wait(seconds)
	_keep()
	var sum := 0.0
	for i in range(from, all.size()): sum += all[i].length_squared() / 2
	return linear_to_db(sqrt(sum / maxf(1.0, all.size() - from)) + 0.000001)
func _keep() -> void: all.append_array(tape.get_buffer(tape.get_frames_available()))
func heard(what: String) -> bool: return ears().shots.any(func(s: Dictionary) -> bool: return s.sound == what)
func ears() -> Ears: return tree.root.find_child("Ears", true, false)
func voice(key: String) -> Dictionary: return ears().playing.get(key, {})

func run() -> void:
	tape.buffer_length = 20.0
	AudioServer.add_bus_effect(0, tape)
	var g := App.game
	var view: RackView = App.stage.now
	var rack: String = g.racks()[0].id
	var sw: String = g.gear.loose()[0].id
	var pc: String = g.gear.loose()[1].id
	await wait(1.0)
	ok(not heard("button"), "nothing clicks by itself")
	var slot := App.stage.to_screen(Vector2(Catalog.W / 2, Catalog.U * 1.5))
	await pull(on_screen(sw), slot)
	ok(heard("slide_in"), "sliding in can be heard")
	g.gear.mount(pc, rack)
	for id: String in [sw, pc]:
		g.gear.cable_up(id)
		g.power.switch_on(id, true)
	ok(heard("plug_power") and heard("plug_data") and heard("button"), "plugs and the button can be heard")
	await wait(2.5)
	ok(voice("fan " + pc), "the server blows while it starts")
	g.run_seconds(6)
	g.rules.busy = 0.0
	g.touch("power")
	await wait(3.0)
	var idle := await listen()
	g.rules.busy = 1.0
	g.touch("power")
	await wait(3.0)
	var busy := await listen()
	ok(busy > idle + 2.0, "work is louder: %.1f and %.1f dB" % [idle, busy])
	ok(busy < -14.0, "and never loud: %.1f dB" % busy)
	g.rules.busy = 0.3
	g.device(pc).parts.fan1.wear = 0.95
	g.touch("power")
	App.select(pc)
	await wait(2.0)
	await shot("sound-1-worn")
	ok(voice("fan_worn " + pc), "the worn fan rattles")
	ok(App.game.part("noise").about(pc), "and the card says it")
	await listen(2.0)
	App.go("room")
	await wait(1.0)
	await shot("sound-2-room")
	App.go("rack")
	g.device(pc).parts.fan1.wear = 0.0
	g.faults.start("grid")
	for f: String in g.power.feeds(): g.faults.start("feed", f) # and no batteries to go on with
	await wait(3.0)
	ok(heard("contactor"), "the power goes with a clunk")
	var dark := await listen()
	ok(dark < idle - 20.0, "then it is dark and still: %.1f dB" % dark)
	ok(ears().playing.is_empty(), "nothing plays on")
	g.faults.stop("grid")
	await wait(2.0)
	App.open_sheet("settings")
	await wait(0.4)
	await shot("sound-3-settings")
	await press("Off")
	await wait(0.3)
	ok(AudioServer.is_bus_mute(0), "off is silence") # the tape sits before the main volume
	await press("Normal")
	Player.change("look", "blueprint")
	App.close_sheet()
	await wait(0.4)
	g.gear.unplug_all(pc)
	await wait(0.6)
	Player.change("look", "clean")
	g.gear.unmount(pc)
	ok(heard("unplug") and heard("slide_out"), "out it comes")
	await wait(2.5)
	g.happened.emit("lab_sound", { gadget = "", bytes = "Hello".to_utf8_buffer() })
	await listen(1.2)
	_keep()
	print("idle %.1f, busy %.1f, dark %.1f dB" % [idle, busy, dark])
	_save()

func _save() -> void:
	var out := PackedByteArray()
	out.resize(all.size() * 4)
	for i in all.size():
		out.encode_s16(i * 4, int(clampf(all[i].x, -1, 1) * 32767))
		out.encode_s16(i * 4 + 2, int(clampf(all[i].y, -1, 1) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = int(AudioServer.get_mix_rate())
	w.data = out
	DirAccess.make_dir_recursive_absolute("res://shots")
	w.save_to_wav("res://shots/%ssound.wav" % prefix)

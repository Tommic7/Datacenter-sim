extends Test

const AP := { id = "W1", x = 0.0, y = 0.0, pw = 17.0, band = 5, ch = 36 }
const CONCRETE := [[5.0, -9.0, 5.0, 9.0, "conc"]]
func with(more: Dictionary) -> Dictionary: return AP.merged(more, true)
func ether() -> Ether:
	var e := Ether.new()
	e.chance.seed = 7
	return e

func test_signal_falls_with_distance_and_walls() -> void:
	ok(Wifi.rssi(AP, 2, 0, []) > Wifi.rssi(AP, 4, 0, []), "distance")
	near(Wifi.rssi(AP, 10, 0, []) - Wifi.rssi(AP, 10, 0, CONCRETE), 23.0, "a concrete wall")
	near(Wifi.rssi(AP, 4, 0, []) - Wifi.rssi(AP, 4, 0, CONCRETE), 0.0, "a wall behind it")
	ok(Wifi.rssi(with({ band = 2, ch = 1 }), 10, 0, CONCRETE) > Wifi.rssi(AP, 10, 0, CONCRETE) + 10, "2.4 GHz goes through better")
	near(Wifi.path_loss(2437, 1), 40.2, "one metre of air", 0.1)

func test_sharing_a_channel_halves_the_speed() -> void:
	var c := { x = 2.0, y = 0.0 }
	var one := Wifi.join(c, [AP, with({ id = "W2", x = 8.0, ch = 52 })], [])
	var two := Wifi.join(c, [AP, with({ id = "W2", x = 8.0 })], [])
	near(two.rate, one.rate / 2, "half")
	same(Wifi.join({ x = 900.0, y = 0.0 }, [AP], []), {}, "too far")
	same(Wifi.join({ x = 1.0, y = 0.0, only2 = true }, [AP], []), {}, "an old device hears no 5 GHz")

func test_near_is_clean_far_is_garbled() -> void:
	var e := ether()
	e.add({ id = "a", mhz = 868.0, width = 0.125, pw = 0.0 })
	var msg := "open the door please, it is cold out here".to_utf8_buffer()
	ok(e.send("a", 5, 0, msg).bytes == msg, "near")
	ok(e.send("a", 60000, 0, msg).flips > 10, "far")
	e.list.a.on = false
	same(e.send("a", 5, 0, msg), {}, "off")

func test_every_modulation_reads_its_own_symbols() -> void:
	var e := ether()
	e.add({ id = "a" })
	var all := PackedByteArray(range(256))
	for mod: String in Ether.MOD: same(e.send("a", 3, 0, all, mod).flips, 0, mod)

func test_measured_errors_match_theory() -> void:
	var e := ether()
	e.add({ id = "a" })
	e.list.a.pw -= e.hear("a", 1, 0).snr - 4
	var b := PackedByteArray()
	b.resize(40000)
	b.fill(170)
	near(e.send("a", 1, 0, b, "bpsk").ber, 0.0125, "BPSK at 4 dB", 0.0015)

func test_jammers() -> void:
	var e := ether()
	e.add({ id = "a", mhz = 868.0, width = 0.125, pw = 0.0 })
	var clean: float = e.hear("a", 5, 0).snr
	e.add({ id = "j", x = 6.0, mhz = 433.0, width = 1.0 })
	near(e.hear("a", 5, 0).snr, clean, "another frequency")
	e.list.j.mhz = 868.0
	ok(e.hear("a", 5, 0).snr < clean - 30 and e.hear("a", 5, 0).jammed, "the same frequency")

func test_a_microwave_oven() -> void:
	var e := ether()
	var c := { x = 6.0, y = 0.0 }
	var two := with({ band = 2, ch = 6 })
	var was: float = Wifi.join(c, [two], [], e).rate
	var five: float = Wifi.join(c, [AP], [], e).rate
	e.add({ id = "oven", x = 8.0, mhz = 2450.0, width = 60.0, pw = 0.0 })
	ok(Wifi.join(c, [two], [], e).get("rate", 0.0) < was, "slows 2.4 GHz")
	near(Wifi.join(c, [AP], [], e).rate, five, "leaves 5 GHz alone")

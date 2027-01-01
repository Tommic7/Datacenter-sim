# Data Everywhere

A 2D game about building and running a datacenter. Made with Godot 4.8, in GDScript. It is a normal program for Windows, and later for phones. It is not a web page.

The name is not final. It is written in one place, `config/name` in `project.godot`, and here. Saves live in a folder that does not follow the name.

- **Play it from the source:** open the folder in Godot 4.8 and press F5.
- **Run the tests of the rules:** `tools/test.sh`, or `tools/test.sh gear` for a part of them. No window needed.
- **Play the game by script and take pictures:** `tools/play.sh first_rack`. Pictures land in `shots/`.
- **Make the Windows program:** `tools/build.sh`, or `tools/build.sh Linux`. It lands in `build/`.

`tools/godot.sh` finds Godot, and fetches it in a cloud container that has none.

## Where things go

| Folder | What | Rule |
|---|---|---|
| `rules/` | How the game works | Never touches a screen, a node or the mouse |
| `rules/parts/` | One file for each system. The game finds them by itself | |
| `drawing/` | How things look, in millimetres. Colours are in `drawing/look.gd` and nowhere else | Never changes the game |
| `views/` | The screens you can pan and zoom: rack, room | One folder each, found by itself |
| `ui/` | Bar, dock, cards, sheets, buttons | |
| `ui/sheets/` | One file for each sheet or settings page, found by itself | |
| `tests/` | `test_*.gd`, one for each system | |
| `plays/` | Scripts that play the real game with a mouse or a finger | |

Two threads that work on two systems should never have to edit the same file. If you must change a shared one, keep it to a line or two.

## Rules

`Game` (rules/game.gd) is one running game. `game.state` is plain data: numbers, text, lists and dictionaries, nothing else.

```gdscript
var game := Game.new().start("easy")          # or start("realistic", false) for an empty room
game.gear.buy("compute")                       # -> { ok, why, device }
game.gear.mount("d6", "r2")                    # why is a plain sentence for the player
game.run_hours(24)                             # as fast as the computer can
```

**Keep ids, not dictionaries.** After an undo or a restore every dictionary is a new one. Use `game.device("d6")` again.

### A new system
```gdscript
# rules/parts/battery.gd  ->  game.part("battery")
class_name BatteryPart extends Part
func rules() -> Dictionary: return { battery_minutes = 8.0 }      # numbers a mode or the player can change
func fresh() -> Dictionary: return { charge = 1.0 }                # its own section of the save, read it as `data`
func begin() -> void: game.happened.connect(_on)                   # once, when everything exists
func tick(hours: float, seconds: float) -> void: data.charge = …  # always the same small step
func lock_reason(what: String) -> String: return ""                # or why `what` cannot be used yet
```
`rules/part.gd` lists everything a part can do. Write your numbers as rules, so they can be tuned and tested without touching code. Add the ones a player may like to change to `choices()`, in words.

### Changing something
```gdscript
game.mark()                 # before the change: the player can undo it. mark("paint") joins a whole stroke into one step
device.paint = "#2f62b5"
game.touch("paint")         # after it: everyone hears `changed`
game.happened.emit("painted", { device = id })   # only if others may want to react
```
Undo never turns the clock back. If your part earns or records something undo must not take away, copy it over in `undone(was)`.

A rule or a robot acts through `game.act_as("robot", func() -> Dictionary: return game.gear.mount(…))`. `game.who` says who is acting. Undo takes back only what the player did.

Time: `game.state.speed` may be anything from 0.1 up, 0 stops it, and `game.tick()` runs exactly one step. `Store.read(Game.new(), "main")` opens a copy of a save, and nothing is written until `Store.write`.

`game.remember(key, work)` keeps an answer until the next `touch`. Use it for anything asked often.

### Questions everyone may ask
| Question | Answer |
|---|---|
| `game.power.running(d)`, `condition(d)` | on and working; or `off starting running dark broken` |
| `game.power.feeds_of(d)`, `on_both_feeds(d)`, `watts(d)`, `loads()` | power now |
| `game.network.online(d)`, `reach()`, `switches_of(d)`, `needs(d)` | network now, and what a machine needs next |
| `game.network.ping(from, to)`, `address(id)`, `link(id)`, `guarded(id)`, `exposure()` | see "The network" |
| `game.room.rooms()`, `get_room(id)`, `racks_in(id)`, `room_of(rack)` | places. There can be many, so never assume one |
| `game.air.inlet(d)`, `room(id)` | degrees |
| `game.part("auto").list()`, `tell(rule)`, `about(id)`, `holds(d.id)`, `lit(rack)` | the player's rules |
| `game.faults.start("feed", "p1:A")`, `stop(…)`, `on(…)` | trouble by name. Add a sort with `faults.add(name, start, stop)` |
| `game.gear.cable_at("d6:psu1")`, `far_end(ref)`, `best_port(ref)`, `in_rack(id)`, `loose()` | machines and cables |
| `game.money.cannot(price)`, `pay`, `refund`, `earn` | money |
| `game.part("story").chains()` | why it went wrong, see below |
| `game.unlocked("part:gpu")`, `lock_reason(…)` | locks |

### Power, cooling and wear
The same small steps run it all, so what happens follows from how the place is built. Nothing breaks by itself: the rules `breakdowns` and `grid_cuts` are 0 until the player changes them.

- **Supply** (`supply.gd`): each place has a grid, generators, and batteries behind every feed. `game.supply.grid_up(place)`, `bus(place)` (power before the batteries), `feed(f)` (`kw batt health bad`), `seconds_left(f)`, `generators(place)`, `buy_battery(f)`, `buy_generator(place)`. `full(place)` gives a power room that carries anything, for a rescue or a test. A closet has no batteries, a room starts with small ones. Tune with the rules `start_battery_kw` and `start_generators`.
- **Strips and machines** (`power.gd`): a breaker warms up and then opens: `trips_in(strip)` gives the seconds. When power returns every cord draws a surge, so `together(strip)` machines may start at once, and `one_by_one(rack, true)` lets them take turns. `forecast(rack)` says what happens when a feed goes. `condition(d)` is `broken` for anything that has power and does not work, and `trouble(d)` and `trouble_text(d)` say why. `work(d)` is how much of its speed it gives.
- **Air** (`air.gd`): air handlers push cold air under the floor, open tiles let it up, and a rack with too little of it or with gaps breathes its own warm air. `inlet(d)`, `rack(id)` (`bottom`, `top`), `temp(d)`, `tiles(rack)`, `leak(rack)`, `cooler(id)`, `cooler_kw(id)`. A place without air handlers only loses heat through its walls. `room.aisle_doors = true` keeps warm and cold air apart.
- **Parts** (`hardware.gd`): `wrong(d)` lists what is dead, worn or missing, `swap(machine, "disk3")` changes one, `fix(machine)` all, `restore(machine)` brings a backup back. `array(d)` is the state of its disks. They are the parts of the workbench, so `bench.take` and `put` work too. `kill` and `warn` break one.
- **Trouble by name**: `faults.list()` has every sort and `targets(name)` what it can happen to: `grid feed breaker ups battery generator cooler-fan cooler-compressor filter heatwave disk fan psu memory`. `start(name, target, strength)` takes a strength from 0 to 1. When the player repairs it, `fault_over` is told by itself.
- **Warnings**: `game.alerts.list()`, worst first, and `about(id)`. A part adds its own in `alerts()`.

### The player's rules
`rules/parts/auto.gd` runs rules such as "when the air in Rack 1 passes 27°C, switch off every machine nobody uses". Any part can add something to watch or to do, in its `begin()`. One entry is enough: the rule gets its sentence, its place in the list, its undo and its saving from it.
```gdscript
var auto: AutoPart = game.part("auto")
auto.sense("battery", { group = "Power", limit = [60.0, 10.0, 95.0, 5.0, "%"], all = feeds, there = is_feed,
	text = func(t, v): return "the batteries on feed %s fall below %d%%" % [t, v], bad = func(t, v, _live): return charge(t) < v })
auto.switch_deeds("cooler", { group = "Cooling", all = …, there = …, called = name_of, is_on = …, turn = … })   # "switch on" and "switch off"
auto.add_user(func(d): return somebody_runs_on(d))   # machines nobody needs are spare, and may be switched off
```
`sense()` and `deed()` in that file list every field. How rules behave is one test each in `tests/test_auto.gd`.

### Robots and the sandbox
`rules/parts/robots.gd`: a robot does what the player could do, through the same actions, only slower, and only jobs the player has done by hand. Teach it another with `game.part("robots").job("swap disk", { learn = "part_swapped", steps = …, step = …, hurts = … })`; `job()` lists the fields. `send(job, device)` returns `ask = true` when something that works would stop, so the screen can ask first.

`rules/parts/sandbox.gd`: `open_copy(slot)` plays on in a copy and only reads the real save, `rewind(seconds)` goes back about a minute at most, `bend(rule, value)` changes a law of nature, `to_code()` and `from_code(text)` share a layout. Any part can offer a law with `law(rule, label, least, most, step)`.

`rules/parts/wild.gd`: heavy gravity pulls loose plugs out, `shake()`, `pour()` water, `drop_magnet()`, `let_loose()` a robot. Sandbox only. They act on whatever is there, through the usual actions. A part that knows more can ask `wet(box, room)` or `magnet(at, room)`.

### The Lab
`rules/parts/lab.gd`, with its gadgets in `rules/lab/gadgets.gd`. Gadgets lie on the floor, and wires carry messages of real bytes between them. A gadget only knows how to take a message and how to send one, so new ones work with all the others by themselves. Your part can add one in `begin()`: `game.part("lab").gadget("tuner", { name, group, about, takes, sends, settings, take, tick, act })`. A new thing to measure goes in `sensors`. `now(gadget)` holds what a screen shows (`say`, `show`, `lit`, `blink`, `last`), and `flying` the messages on their way. Gadgets that work the room do so in the sandbox only.

### Machines, ports and cables are data
- A server or switch is a case with parts in named places: `d.parts = { cpu1 = part, disk3 = part, bay2 = part }`. A part is `{ id, sort, wear, broken, ports }`. Shop machines are built from the same parts (`build` in their kind), so price, watts, ports and what it gives always add up. Never write those numbers beside a `build`.
- `game.kind(d)` is the answer to what a machine is now: its kind, then what its parts add up to, then `d.spec` on top. `gives` can have `compute` (cores), `speed`, `storage`, `graphics`, `encryption`. `lacks` says why it could not start. A broken part gives nothing.
- `game.bench` does the work: `buy_part sell_part take put set_port design quote refit`, `data.shelf` for parts in no machine. New sorts of part: `part_sorts()` in your own part. `tune(machine, place, -3 to 3)` makes a processor or card frugal or fast. `game.part("chips")` lets the player design a processor: `look_at(side, cells)` tells everything about it before it is paid for.
- **Ports.** A port in a bay belongs to the block in it, and its ref is `"x12:1"`: the block's id and the number. Moving the block takes its settings and cables along. Fixed ports stay `"d3:psu1"`. Never build a ref by hand: `game.gear.ref_of(d, port)`, or `game.gear.refs(d, "net")` (`net power manage`). `game.gear.owner(ref)` gives the machine. Never split a ref to get the machine's id.
- Port settings (`name`, `network`, `speed`, `on`…) go through `game.bench.set_port(ref, name, value)` and come back in `game.gear.port(ref)`.
- Designs made by the player: `game.catalog.design(spec)` checks one, keeps it in the save and gives its id.
- Traffic passes through a machine whose `passes` is `"network"` (between all ports, a switch) or `"pairs"` (in at a port, out at its partner in `pairs`, a firewall).
- A cable has a type, two ends, `paint`, `label`, `tidy`, and `spec` with `sort length stripe plug_a plug_b`. Leave them out for Automatic: the usual sort in the shortest length that reaches. `game.wiring` answers `rating(c)` (speed, reach), `length_of(c)`, `need(a, b)`, `slack_in(rack)` and `use_of(a, b)`; `plan(a, b, choice)` gives the price before `gear.connect_ports(a, b, choice)`. Presets: `save_preset`, `follow("feed A", preset)`.
- Paint is `"#rrggbb"`, or `""` for a thing that follows the look. `game.looks` paints anything by id or port ref, finds everything `alike`, and keeps the company's name and logo.
- `game.wiring.hand_made(a, b, [order, order])` joins two copper ports with wires in the order the player put them. `wire_speed(cable)` is what comes through.
- `game.part("templates")` saves a finished rack and builds it again.

### The network
`rules/net.gd` works out addresses, routes and rings from plain data and knows nothing about the game. `rules/parts/network.gd` makes that data from the racks and cables, once after each change, and holds the settings.

- **Without a router** the carrier's box runs one simple network, and nobody has to set anything. **With a router** there are up to 20 networks; it starts with Servers (10), Management (20) and Wi-Fi (30).
- `ping(from, to)` gives `{ ok, path, ms, loss }`, or `ok = false` and `why = { code, text, fix, at }`. `from` and `to` are a machine, its management port `"d3.m"`, a person on Wi-Fi `"w1"`, `Net.ROUTER` or `Net.INTERNET`. `tell(from, to)` says the same step by step.
- `address(id)` is `{ ip, prefix, gw, from… }`. `link(id)` is `{ vlan, switches }`: the network it is in and the switches it hangs on now.
- Settings: `set_host set_port set_net add_net rename_net drop_net set_lan set_guard`. `set_lan(machine, network)` is the easy one: the machine's switch ports follow it wherever it is plugged in. `set_dirt(cable, 0 to 2)` for a dirty fibre.
- `game.part("patching")` picks the ports for "Connect its cables". `second(id)` and `add_second(id)` hang a second cable on another switch. `between(a, b)` picks the two ports for a cable from one machine to another, or says why none will do.
- An access point explains itself: `game.part("wireless").next_step(id)` gives `{ step, text, button, with }`, and `do_step(id)` does it.
- Trouble: `game.faults.start("line", line)` cuts a line in the street. The carrier mends it in `line_hours`.
- `game.part("practice").start()` breaks something that matters and `mend()` puts it back. `mended` is told when the player has solved it.

**Firewalls** are kinds with `passes = "pairs"`, `pairs = [[in, out]]`, `stops = ["breakin", "flood", "clever"]` and `checks` in Gb/s. Cable from outside into IN, and from OUT to the router. `exposure()` gives, for each outside line, `{ line, name, stops, open = { attack: [machines] }, gap = { attack: { cable, text, fix, at } } }`. `guarded(id)` gives `{ all, stops }` for one machine. `pair_state(d, i)` and `swap_pair(id, i)` are for its lights and for cables the wrong way round.

**Hackers** (`rules/parts/hackers.gd`) only come when `stir(kinds)` is called, because something new went online. The first visit warns, and a line behind the right firewall is always safe. Rule `hackers`: `off`, `warn` or `on`. `speed_left(id)`, `clean(id)`, `restart_line(line)`, `test(attack)`.

**Radio.** `game.part("wireless")` has the floor plan with walls (`storey`), access points (`hang tune move`), people (`data.clients`) and `air()`: who hears which access point, how well. `ether` carries everything else as real bytes with real noise: `add({ id, x, y, mhz, width, pw, on })`, `remove(id)`, `hear(id, x, y)`, `power(x, y, { mhz, width })`, `send(id, x, y, bytes, modulation)`, `scan(x, y)`.

**Data.** `game.part("traffic").mail` moves real files in packets over the real cables: `send(from, to, bytes, name, type)`, `ask(from, to, name)`, `put(machine, name, bytes)`, `has(machine)`, `jobs`, `progress(job)`, and in each job `state`, `why` (when it is stuck) and `air`: its packets on their way, with the hop they are on. Bytes are always a `PackedByteArray`.

### Events
`game.happened` tells what took place: `part_in part_out refit delivered mounted connected unplugged started tripped fault fault_over paid`, and `online { device, first }` / `offline { device }`, `too_hot { device, stopped }`, `part_worn part_dead part_swapped data_lost backup_back rebuilt`, `battery_empty { feed }`, `generator_on generator_stuck generator_empty { generator }`, `repaired`, `hackers_warn` / `hackers_in { attack, line, text, fix, gap, targets }`, `hackers_gone`, `firewall_worn` / `firewall_half` / `firewall_dead { device }`.

### What went wrong
The card is `ui/sheets/story.gd`. `App` offers it when an outage is over, and `App.open_sheet("story")` opens it.

`game.part("story")` follows an outage back to its first cause. `chains()` gives the lines for the card, worst first: `{ steps = [{ text, after, at }], hurt, left, seconds, over, tip }`. `happened` tells `outage` and `outage_over`. It works from the wiring, so most new things need nothing extra. A part that knows more teaches it, in its own `begin()`:

```gdscript
var story := game.part("story")
story.explain("feed", func(feed: String) -> Array:    # also "breaker", "network" and "machine", see story.gd
	if not flat(feed): return []                       # nothing to say about this one
	return [story.known("batt " + feed, func() -> int: return story.note("batt " + feed, "batt", "The batteries on feed B", "ran out",
		{ group = "sets of batteries", because = [the_grid_note], tip = "Batteries only buy time." }))])
story.clear("batt " + feed)                           # when it is over, so the next time is a new note
```
- Whoever owns customers says `customer_off { customer, name, machines, why }`, `customer_on { customer }` and `customer_left { customer, name }`. `why` is a sentence for when no machine explains it.
- `tripped` carries `device`, `watts` (what it carried) and `starting` (ids of machines that were starting).

### Places
A place is an entry in `game.room.data.rooms`: size, feeds, amps for one strip, air handlers, open floor tiles, paint. A rack knows its place in `rack.room`. A feed is written `p1:A`. `RoomPart.PLACES` has the sorts, and the rule `place` picks the first: `Game.new().start("realistic", true, { place = "closet" })` starts in a closet with 8 units and one 10 A feed.

### Saves
Text without anything that can run. Everything is checked on opening: what does not fit is left out, and a damaged save is refused and kept. Check your own section in `loaded()`. `Store` keeps each save in its own slot.

## Screens

`App` is the running program: `App.game`, `App.selected`, `App.select(id)`, `App.go("room")`, `App.open_sheet("shop")`, `App.say("text", "Button", work)`, `App.did(result)` (tells the player why something failed) and **`App.show_thing(id)`**, which takes the player to anything and selects it. Everything on screen has an id: machine `d3`, port ref, cable `c7`, rack `r2`, air handler `a1`.

`Player` holds what belongs to the person and not to one game, in its own file: look, calm, sizes, volume. `Player.get_set("calm")`, `Player.change("calm", true)`, signal `setting_changed`. A new one is a line in `DEFAULTS` and a line in `ui/sheets/settings.gd`.

### Add something to a card
```gdscript
# ui/cards/temperature.gd: found by itself. Several files may add to one card, in order().
extends CardPart
func order() -> int: return 30
func fill(into: VBoxContainer, id: String) -> void:
	var d := game.device(id)
	if d: into.add_child(Kit.fact("Air", "%d°C" % roundi(game.air.inlet(d))))
```
### Add a sheet
```gdscript
# ui/sheets/customers.gd: found by itself. in_dock() puts it in the dock; badge() gives it a number.
extends Sheet
func title() -> String: return "Customers"
func icon() -> String: return "customers"      # a name from ui/icons.gd, or an SVG path
func order() -> int: return 40
func fill(into: VBoxContainer) -> void: into.add_child(Kit.words("Nobody yet."))
```
Cards and sheets are filled again after every change, so keep nothing in them. Build only from `Kit` (`button label words fact field toggle choice row column flow`): it has the colours, the font and buttons large enough for a finger. A button's style is `"Main"` (one on a screen), `"Tint"` (repeated ones) or nothing. For a part that needs its own drawing, make a `Control` and draw on it with a `Pen`.

### The workbench, paint and own chips

- `views/bench` shows a machine from the front, the rear and inside, `App.stage.go("bench", { machine = id })`, or a design that is not built yet, `{ plan = build }`. Things on it are called `place/cpu1` and `shelf/x12`.
- `views/chip` is the drawing board of an own processor.
- `App.stage.brush = func(id: String) -> bool` lends the view to a tool: every tap and stroke calls it with whatever is touched, until it is set back to `Callable()`. The Paint sheet uses it. Such a sheet returns true from `beside()`, so a phone keeps room for the view.
- `Swatches.pick(colour, run)` is the choice of a colour, with every other colour behind "Any colour".

### Ports the player designs

- A port is a dictionary: `points` (corners from 0 to 1) with `w h` in mm and `round`, `pins` (`{ x, y, job, first }`), `thick metal lock features shell inside`. `PlugsPart` (`rules/parts/plugs.gd`) has the choices (`SHAPES JOBS METALS LOCKS FEATURES`) and the real connectors in the same form (`KNOWN`).
- `PlugsPart.report(def)` is what the port can do and why not more: `{ speed, amps, reach, plug, port, notes, why }`. Speed comes from the pairs, the metal, the space between contacts and the shield. Nothing is made up on the screen.
- `game.plugs.make(def)` builds the tools for it. From then on it is a port type like any other, `own_…`, with a block for the port bays, and cables for it are cut to size. `to_code` and `from_code` share one.
- **A new feature** needs an entry in `FEATURES` that says what it does, its price and its lock, and something in the rules that does it. An entry that does nothing is not a feature.
- `views/plug` shows any port cut open, `App.stage.go("plug", { ref = "x12:1" })` with the real cable in it, `{ known = "rj45" }`, or `{ make = true }` to design one. `drawing/plug_art.gd` draws every port and cable from the dictionary alone.

### Cables the player designs

- A cable is a recipe: `wires fibres cores`, `twist wire core shields strength filling`, `sleeve clear flat coil`, `features` and colours. `CordsPart` (`rules/parts/cords.gd`) has the choices, and the real cables in the same words (`KNOWN`).
- `CordsPart.report(r)` says what a recipe can do and why not more, and `CordsPart.link(r, a, b)` what it does between two types of port. A finished one is a sort in `WiringPart.SORTS`, `cord_…`, so everything that asks `game.wiring.rating(cable)` knows it.
- `game.cords`: `make`, `swap_all(ids, sort)` for many at once, `bundle(id)`, `by_hand(id, sort, work, many)`, `feature(cable, "light")`, `amps_in(cable)`, `break_cable(id, by)`. Events: `cable_made { design }`, `cable_broke { cable, by, between }`.
- What a cable does in the room: a thin power cord gets hot and burns through, a weak one tears when its plug holds better, a loose one gets wet, and a thick loose one is in the way of the air.
- `views/cord` shows any cable cut through and peeled open, `App.stage.go("cord", { cable = id })`, designs one, `{ make = true }`, and is where the player puts one together by hand.

### Draw in a view
```gdscript
var rack: RackView = App.stage.views.rack
var layer := rack.add_layer(func(p: Pen) -> void:
	for d in rack.here(): p.rect(&"glass", rack.box_of(d), Color(Look.c.warn, 0.3), 3), 3)   # 3: above the machines
layer.queue_redraw()   # when it must change. A third argument `true` redraws it all the time, for things that move
```
Everything is in millimetres. `rack.box_of(d)`, `rack.port_at(ref)`, `view.place_of(id)`, `view.pick(point, reach)`. Colours come only from `Look.c`, edges and text only from `Pen`.

- **Something to press or pull on a machine:** `rack.hands.add(func(d, k, face): return [{ id = "bell", box = Rect2(400, 10, 20, 20), press = ring }])`, in mm from the machine's corner. See `views/rack/hands.gd`; `plays/hands.gd` tries the built-in ones.
- **A new view:** `views/<name>/view.gd` that extends `View`. Panning, zooming, pinching, taps and drags come with it: fill in `home pick tap grab drag drop place_of bring tools`.
- **Things that stand in the room:** `App.stage.views.room.add_things({ list, free, move, draw })`. Racks and air handlers use the same call.
- **How a machine looks:** `drawing/machines/<kind or sort>.gd`, worked out from the numbers in `k`.
- **A look:** one entry in `Look.LOOKS`, with only what differs from the first. `Look.c` holds the colours, `Look.k` corners, strengths and movement. `tests/test_look.gd` checks that text stays readable, and `tools/play.sh looks` takes pictures of all of them.
- **Movement:** `Spring.new(at, kilos)`. The look gives it its character, the weight its speed.
- **Sounds:** `game.happened` for what the game does, `App.felt` (`grab`, `thud`…) for what a hand does.
- **Phones:** never assume a size. `Shell.shape` is `wide`, `tall` or `low`; `stage.free` is the part no panel covers. A finger is 44 units.

### Show what something looks like
```gdscript
into.add_child(Preview.new("part/cpu-8"))   # a picture in a card or a shop, tap it to look closer. Also "kind/compute", "rack/24", "d3"
App.look_at("d3")                            # the close-up: front, rear, its parts, and each part opened
PartArt.draw(pen, game.bench.sort(id), box, part)   # one part, as large as fits in the box, with its wear and damage
```
Everything is drawn in real millimetres. A new sort of part gets its own drawing in `drawing/part_art.gd`; until then it is a box with its name. `plays/parts.gd` shows all of them.

### Sound
`rules/parts/noise.gd` knows what everything sounds like now, `sound/mix.gd` decides what reaches the ear from where the player looks, and `sound/ears.gd` plays that. Where the files come from: `sound/CREDITS.md` and `sound/source/make_sounds.py`.
```gdscript
App.felt.emit("lid", "d3", 1.0)           # any one-shot by name: sound/files/lid_1.ogg to lid_4.ogg is enough
var noise: NoisePart = game.part("noise")  # a steady sound, in your part's begin()
noise.source("generators", func() -> Array: return [{ sort = "generator", id = "g1", level = 0.5, room = "p1" }])
```
- Ready and waiting for a source: `battery`, `battery_low`, `generator` (its starter comes by itself) and `filter_clogged`. `source("rooms", …)` replaces the simple air handlers. A new sort: `noise.sort(…)`.
- Fans follow the watts and the air. `wear` from 0.7 on a fan, disk or power supply is heard, marked in the view and said on the card.
- Every steady sound comes from something on the screen, and trouble is always shown as well. No music and no beeps from the interface.
- A look can say how it sounds: `sound = "soft"`, `"dry"` or `"toy"` in its entry in `LOOKS`.
- `tools/play.sh sound` plays it all and leaves a recording in `shots/sound.wav`.

### The network views
- `views/network`: the map. `map.gd` (`NetMap`) decides where the boxes and cables go and draws nothing; `view.gd` draws. Drag from box to box to hang a cable. `follow(from, to)` sends one message and `step(1)` or `step(-1)` moves it; while it runs `App.selected` is `"message"`. The outside world is `"internet"`.
- `views/wifi`: the floor plan, reached from the map. `field.gdshader` works out the signal behind walls once per change, for up to 8 access points and 96 walls; `waves.gdshader` draws the waves and the coverage.
- `NetChain` in `ui/net_chain.gd` is the small drawing of access point, PoE switch and servers.

### Play it by script
`plays/first_rack.gd` plays the first minutes with a mouse. `tools/play.sh first_rack phone` does the same with fingers on an upright phone, `sideways` on its side. Write one for your part and look at its pictures before you ask for a merge.


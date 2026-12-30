# Cold Aisle

A 2D game about building and running a small datacenter: put gear in racks, plug in every cable, keep customers online.

Open `index.html` in a browser. There is nothing to install or build. Rules are tested with `node --test test/*.test.js`. `node test/play.js` plays the first morning in a browser with a mouse and with touch (it needs Playwright), and `node test/play-tutorial.js` does the whole tutorial by hand on six screen sizes, three of them a phone held sideways.

## How the code is laid out

Plain scripts, loaded in order by `index.html`, all under one global, `DC`. No modules, so the game also runs straight from disk.

| File | What it does |
| --- | --- |
| `src/core.js` | events, rules, state, saving, undo, the clock |
| `src/catalog.js` | what you can own, with every port and its position in millimetres |
| `src/model.js` | every player action, power, network reach, customers |
| `src/physics.js` | springs, ropes and falling boxes |
| `src/view.js` | canvas, camera, touch and mouse, palette, paint helpers, scene registry |
| `src/materials.js` | textures, shading, surface roughness and light |
| `src/art.js` | how each machine looks |
| `src/sound.js` | everything you hear, worked out from the state of the game. See `docs/sound.md` |
| `src/scene-room.js`, `src/scene-rack.js` | the two places |
| `src/ui.js`, `css/game.css` | everything around the canvas |
| `src/modes.js`, `src/help.js`, `css/modes.css` | easy and realistic mode, the picker, and what their rules do |
| `src/coach.js`, `src/tutorial.js` | the strip that walks through steps, and the steps |
| `src/sandbox.js`, `src/sandbox-core.js`, `src/lab.js`, `src/labview.js`, `css/sandbox.css` | sandbox mode and the Lab, see `docs/sandbox.md` |
| `src/net.js` | network rules: VLANs, addresses, routing, and why something fails |
| `src/radio.js`, `src/traffic.js` | radio and Wi-Fi, and real bytes cut into packets |
| `src/network.js` | the network of this game: router, PoE switch, access points, settings, faults |
| `src/scene-net.js`, `src/net-ui.js`, `css/network.css` | the Network screen: map, floor plan with waves, cards |
| `src/story.js`, `src/story-ui.js`, `css/story.css` | "What went wrong": why an outage happened, and the card that shows it |
| `src/rescue.js`, `src/rescue-ui.js` | the five-minute rescues, and the list and pointer for playing them |

## Adding to the game

Put new code in a new file in `src/`, and add it to `index.html` just before `src/main.js`. Run your set-up in `DC.on('ready', ...)`, or straight away if you only need to register things.

**State** is `DC.state`, plain JSON. `racks` `{id, name, x, y, facing, units}` in metres, origin at the room's inside top-left corner. `devices` `{id, kind, name, rack, slot, on, side?, tripped?, broken?}`, slot 0 is the top. `cables` `{id, type, a, b, tidy}` with ends written `device:port`. Also `contracts`, `offers`, `orders`, `feeds.A.up`, `cash`, `hours`, `speed`.

**Events**: `DC.on(name, fn)` with `ready`, `frame` (real seconds, always runs), `tick` (`{seconds, hours}`, only while the clock runs), `change` (why), `restore`, `select`, `scene`, `settings`, `palette`, `rules`, `delivered`, `connected`, `unplugged`, `tripped`, `offer`, `left`, `thud`, `plug`.

**Rules**: `DC.setRules({money: false, delivery: 0, ...})`. The defaults are at the top of `core.js`; anything you add there is yours to read.

**Modes**: `MODE.add('id', {n: 'Name', d: 'One line.', rules, enter(DC), exit()})` puts another mode in the picker, with its own save. `rules` only needs what differs from realistic; `MODE.rulesOf('easy')` returns a full copy and `MODE.tweak({...})` changes the current mode while playing. Read numbers from `DC.rules`, and never check a mode by name.

**Tutorial**: `COACH.start(steps, whenDone)` runs any list of steps; the shape of a step is at the top of `src/coach.js`.

**Actions**: `DC.act.*` checks, charges, records undo and returns `{ok, why}`: `order buyRack moveRack mount unmount sell connect unplug cableUp tidy power reset vent accept decline`. `DC.place.device / rack / remove` do the same without any checks. `DC.findPort(ref)` finds the port a careful technician would pick, `DC.needs(device)` says what is missing.

**Replaceable questions**: `DC.live(outletRef)`, `DC.loads()`, `DC.busy(device)`, `DC.running(device)`, `DC.online(device)`, `DC.hint()`. Assign a new function; keep the old one if you want to call it.

**Save data of your own**: `DC.persist('mykey', {save: () => plainObject, load: (objectOrUndefined) => {}})`. It is part of saving and undo. `DC.serialise()` and `DC.restore(data)` handle the whole game, `DC.useSlot('name')` switches to a separate save.

**Things to own**: `DC.addKind(kind, spec)` and `DC.art[kind] = {front(c, k), rear(c, k), lights(c, device, face, time)}`, in millimetres. `passes: 'network'` makes it a switch, `source: 'network'` an outside line. A device with `floor: {x, y}` stands in the room, not in a rack.

**Daily rhythm** (`src/rhythm.js`): each customer has a 24-hour curve and runs on particular machines, so `DC.busy(d)` changes through the day. `DC.rhythm.level(who, hour)`, `.allot()` (who runs where), `.day()` (watts ahead), `DC.act.moveCustomer(id)`. The rule `rhythm: false` keeps the fixed 55%. A day starts at eight in the morning: use `DC.rhythm.clock()` for the time.

**Tugging a cable**: a gentle pull makes both plugs twitch, a hard one takes the nearer plug out. The rule `tugOut: false` stops the second part.

**Scenes**: `DC.addScene(name, {label, icon, home(), draw(c, view), frame(dt), tap(p), grab(p), hover(p), rect(id), badge()})`. `grab` returns `{start, move, up}` to take over a drag, or null to let the view pan. `p` has `x, y` in world units and `reach`, a finger's width. It gets its own dock button; `dock: false` leaves it out, and `parent: 'name'` lights up that place's button instead. `DC.addLayer('room', (c, view) => {}, {under: false})` draws over an existing scene. `DC.addFixture({id, name, about, x, y, w, h, solid, draw(c), facts(), buttons()})` puts something on the floor plan.

**Finding things**: `DC.focus(id)` goes to an object and frames it, `DC.screenRect(id)` gives its rectangle in CSS pixels. Ids are device, rack, fixture, `device:port` or `tile:x,y`.

**Interface**: `DC.addTool`, `DC.addSheet`, `DC.addSheetPart(sheet, () => node or null)` to add to the end of someone else's sheet, `DC.addPanelPart(id => node)`, `DC.addSetting({name, label, about})`, `DC.say(text)`, `DC.el`, `DC.button`. Buttons in the page carry `data-act`, `data-dock` or `data-tool`.

**Drawing** is Canvas 2D. Fill physical surfaces with `DC.paint.rect(c, material, x, y, w, h, {radius, tint, raise, seed})`, `DC.paint.path(c, material, path2d, bounds, {tint, raise})` and `DC.paint.shadow(c, x, y, w, h, {height})`, so textures and shading apply. Draw cables with `DC.paint.cable(c, trace, width, colour)`, where `trace(c)` begins and lays the centre line. Colours are in `DC.pal` and change with day and night. Machine faces are kept as sprites; call `DC.clearSprites()` if your change affects them.

**Materials** are in `src/materials.js`: `steel enamel aluminium galvanised plastic gloss rubber glass copper brass mesh honeycomb floor floorvent concrete wall ceiling pcb cardboard hole`. `tint` is the part's real colour. Textures, shading and roughness only add light and dark on top, and with all three switched off the part is exactly that flat colour, so everything must read well without them. `raise` above 0 stands out, below 0 is a recess such as a port. Give parts that repeat side by side a different `seed`. To add a material, add an entry to `MATERIALS`; the comment above it explains the fields. A scene drawn in metres instead of millimetres needs `metres: true`.

**Light**: `DC.light(sceneName)` returns `{ambient: [r, g, b], lights: [{x, y, radius, color, power, glow}]}` in the scene's units, or null for none. Replace it to change the light, for a blackout say. `glow` adds a halo, for lamps.

**Speed**: paint anything that covers much of the screen once, not every frame. `DC.still(c, name, key, box, draw)` keeps a picture of whatever `draw(c, region)` paints inside `box`, and paints it again only when `key` changes, the view leaves it, or a zoom ends. Put everything the picture depends on in `key`, but nothing that changes every frame. `DC.clearStills()` drops them all, and `DC.clearSprites()` does too. A scene can have `backdrop(c, view)`, drawn before layers with `under: true`. End a still with `DC.paint.light(c, region)` to light it. Light what you draw live with `DC.paint.lit(c, x, y, w, h)`, or pass `light: DC.paint.lightAt(x, y)` to `DC.paint.cable`. In the two built-in scenes, lamps stay unlit so they shine in the dark. A `DC.light` that changes every frame repaints the stills every frame, so change it in steps. `DC.drawMachine` takes `'body'` or `'lights'` as its last argument to draw only that half.
## Power, cooling and breakdowns

| File | What it does |
| --- | --- |
| `src/plant.js` | the one simulation of feeds, batteries, generators, breakers, air, wear and repair. Pure rules, plain JSON state |
| `src/plant-game.js` | describes the room to it, runs it on the clock, keeps it in the save, answers `DC.running`, `DC.loads`, `DC.draw`, `DC.needs` |
| `src/service.js`, `src/power.js` | the opened server and the power room, as scenes that only need a canvas |
| `src/air.js` | the air in the room, for the airflow view |
| `src/plant-ui.js` | puts all of that in the game: scenes, tools, fixtures, warnings, card facts |

**Modes** tune it through the rules: `speed boot breakers heat throttle batteryMinutes outages genFail faultRate maxFaults spares autoRepair warnEarly setpoint`. Defaults are in `PLANT.TUNE`. `boot` is how many seconds a machine takes to start, divided by `speed`. Breakers follow `breakerWatts`, and `oneStep` puts a "Fix it" button on broken machines and air handlers. Machines take a short surge when they start: too many at once on one breaker (`PLANT.together(amps)`) open it, unless the rack starts them one by one (`PLANT.act` verb `sequence`).

**Events**: `DC.on('plant', (e) => {})` gets `{type, target, kind, slot}`. Types: `part-warning part-dead part-pulled part-fitted repaired rebuilt data-lost restored machine-dark machine-up machine-hot machine-overheated breaker-tripped breaker-opened breaker-reset grid-lost grid-back generator-on generator-stuck generator-empty battery-empty ups-failed cooler-failed filter-clogged heatwave delivered`.

**For other files**: `DC.plantFaults()` lists every fault with `start stop over`, `DC.plantTargets(kind)` names what each can hit, `DC.plant.alerts()` is the sorted list of problems, `DC.showAlert(alert)` goes to one, `DC.plant.act({do, target, ...})` is every repair, `DC.act.orderPart(kind)` buys a spare, `DC.openLid(deviceId)` opens a server, `DC.roomTemp()` is the average air temperature at the racks. In the opened server and the power room, `DC.screenRect` takes `disk/3`, `spare/fan`, `bin/0`, `gen/0`, `feed/A`, `cooler/c1` and `breaker/<rack>/A`.

**A new machine** can say what is inside it with `parts: {disk, fan, dimm, psu, raid}` in `DC.addKind`.

`node test/play-plant.js` breaks things and mends them in a real browser.

## The network

`DC.net.now()` is the current network; `DC.net.ping(fromId, toId | 'router' | 'internet')` returns `{ok, ms, path}` or `{ok: false, why: {code, text, fix, at}}`. `DC.online(device)` means it can really reach the internet. Change things with `DC.net.setHost / setPort / setNet / setAp`, move access points and people with `DC.net.move(id, x, y)`, and use `DC.net.breakIt()` and `DC.net.mend()` for faults. Until a router is cabled to the carrier panel, the carrier's box runs one network with automatic addresses, so a first server just works. The rule `manualAddresses: true` makes servers start without an address.

`DC.net.now().tell({from, to, ...ping})` puts a journey into words, one line per stop, and `DC.net.scene.follow({from, to, ...ping})` rides along with it: the clock stops, the view follows, and Next moves on. Players start it by tapping a moving packet or with Follow the message under a test.

Rings of cables are found in `net.js`: `rings`, `standby(cableId)` and `storm`. With `DC.net.setGuard(false)` a ring floods every cable it touches, and pulling one cable out of it cures that.

**A network of its own.** `DC.net.addNet(name)` returns `{ok, id}` (20 networks at most), `renameNet(id, name)` and `dropNet(id)` do the rest. `DC.net.setLan(machineId, netId)` moves a machine: the switch ports it is plugged into follow, on any switch, and so does a fixed address. A port set by hand with `setPort` wins until then. Networks 10, 20 and 30 are Servers, Management and Wi-Fi. `DC.net.link(machineId)` gives `{vlan, switches}`, with the running switches it is directly plugged into.

**Two switches.** `DC.findPort('server:eth2')` picks a switch the machine isn't on yet, and `DC.act.cableUp(id, {second: true})` runs that cable. A machine keeps its automatic address while it, or a switch, is away.

**Two lines out.** `line2` is a second way to the internet. It needs a router, which uses the first line that works. `DC.net.cutLine(id)` and `mendLine(id)` cut and mend a line, `DC.net.lines()` lists `{id, name, cut, hours, used}`, and `DC.on('line', ({id, cut}) => {})` tells you. In `DC.plantFaults()` it is `line`, with `DC.plantTargets('line')`. The carrier mends it by itself after `DC.rules.lineHours` game hours, 24 unless a mode says otherwise. It never happens at random.

`DC.ether` is the one shared radio space and `DC.traffic` moves real bytes; both report through `DC.on('data', ({event, job, packet}) => {})`. `DC.netDevices()` lists `{id, name, x, y}` in metres, `DC.radioWalls()` all walls, and `DC.addRadioWalls(() => walls)` adds more. `DC.plan` is the storey around the room.

Simplified or guessed: the floor plan and its walls are made up, wall losses are typical survey figures, waves are drawn about ten times longer than real ones, and an access point uses one band at a time. Loop protection is one switch for the whole network and works per network at once, where real switches take a few seconds. A cut line is noticed at once, where real routers need seconds to minutes, and repairs always take the same time. The price of the second line is a guess. A storm blocks everything it touches completely, and is drawn from the clock instead of simulated packet by packet.

## Outages and rescues

**What went wrong.** `DC.story.chains()` returns `[{steps: [{text, after, at}], hurt, seconds, over, tip}]`, worst first. A chain has at most five steps and starts at the true first cause, worked out from how the room is wired, not from what happened first. Two separate faults give two chains. `DC.on('outage')` fires when customers or machines go down and `DC.on('outage-over')` when all is back. `DC.tellStory()` opens the card. A new `plant` event only needs a line in `src/story.js` if it can be a cause.

**Rescues** are entries in `RESCUE.LIST`; the shape is at the top of `src/rescue.js`. `build()` sets up a room and breaks it with the normal rules, so any real repair counts. A rescue plays in its own save, and the player's own game is not touched. Best times are kept in the browser.

**Dirty fibre.** A cable can have `dirt` from 0 to 1. From 0.5 on a fibre carries no light: `DC.unlit(cable)` says so, the network reports `nolight`, and `DC.act.clean(cableId)` cleans it.

`node test/play-rescue.js` solves all three rescues by hand on a desktop and four phone sizes.

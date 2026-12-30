# Cold Aisle

A 2D game about building and running a small datacenter: put gear in racks, plug in every cable, keep customers online.

Open `index.html` in a browser. There is nothing to install or build. Rules are tested with `node --test test/*.test.js`. `node test/play.js` plays the first morning in a browser with a mouse and with touch (it needs Playwright).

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
| `src/scene-room.js`, `src/scene-rack.js` | the two places |
| `src/ui.js`, `css/game.css` | everything around the canvas |
| `src/net.js` | network rules: VLANs, addresses, routing, and why something fails |
| `src/radio.js`, `src/traffic.js` | radio and Wi-Fi, and real bytes cut into packets |
| `src/network.js` | the network of this game: router, PoE switch, access points, settings, faults |
| `src/scene-net.js`, `src/net-ui.js`, `css/network.css` | the Network screen: map, floor plan with waves, cards |

## Adding to the game

Put new code in a new file in `src/`, and add it to `index.html` just before `src/main.js`. Run your set-up in `DC.on('ready', ...)`, or straight away if you only need to register things.

**State** is `DC.state`, plain JSON. `racks` `{id, name, x, y, facing, units}` in metres, origin at the room's inside top-left corner. `devices` `{id, kind, name, rack, slot, on, side?, tripped?, broken?}`, slot 0 is the top. `cables` `{id, type, a, b, tidy}` with ends written `device:port`. Also `contracts`, `offers`, `orders`, `feeds.A.up`, `cash`, `hours`, `speed`.

**Events**: `DC.on(name, fn)` with `ready`, `frame` (real seconds, always runs), `tick` (`{seconds, hours}`, only while the clock runs), `change` (why), `restore`, `select`, `scene`, `settings`, `palette`, `rules`, `delivered`, `connected`, `unplugged`, `tripped`, `offer`, `left`, `thud`, `plug`.

**Rules**: `DC.setRules({money: false, delivery: 0, ...})`. The defaults are at the top of `core.js`; anything you add there is yours to read.

**Actions**: `DC.act.*` checks, charges, records undo and returns `{ok, why}`: `order buyRack moveRack mount unmount sell connect unplug cableUp tidy power reset vent accept decline`. `DC.place.device / rack / remove` do the same without any checks. `DC.findPort(ref)` finds the port a careful technician would pick, `DC.needs(device)` says what is missing.

**Replaceable questions**: `DC.live(outletRef)`, `DC.loads()`, `DC.busy(device)`, `DC.running(device)`, `DC.online(device)`, `DC.hint()`. Assign a new function; keep the old one if you want to call it.

**Save data of your own**: `DC.persist('mykey', {save: () => plainObject, load: (objectOrUndefined) => {}})`. It is part of saving and undo. `DC.serialise()` and `DC.restore(data)` handle the whole game, `DC.useSlot('name')` switches to a separate save.

**Things to own**: `DC.addKind(kind, spec)` and `DC.art[kind] = {front(c, k), rear(c, k), lights(c, device, face, time)}`, in millimetres. `passes: 'network'` makes it a switch, `source: 'network'` an outside line. A device with `floor: {x, y}` stands in the room, not in a rack.

**Daily rhythm** (`src/rhythm.js`): each customer has a 24-hour curve and runs on particular machines, so `DC.busy(d)` changes through the day. `DC.rhythm.level(who, hour)`, `.allot()` (who runs where), `.day()` (watts ahead), `DC.act.moveCustomer(id)`. The rule `rhythm: false` keeps the fixed 55%. A day starts at eight in the morning: use `DC.rhythm.clock()` for the time.

**Tugging a cable**: a gentle pull makes both plugs twitch, a hard one takes the nearer plug out. The rule `tugOut: false` stops the second part.

**Scenes**: `DC.addScene(name, {label, icon, home(), draw(c, view), frame(dt), tap(p), grab(p), hover(p), rect(id), badge()})`. `grab` returns `{start, move, up}` to take over a drag, or null to let the view pan. `p` has `x, y` in world units and `reach`, a finger's width. It gets its own dock button; `dock: false` leaves it out, and `parent: 'name'` lights up that place's button instead. `DC.addLayer('room', (c, view) => {}, {under: false})` draws over an existing scene. `DC.addFixture({id, name, about, x, y, w, h, solid, draw(c), facts(), buttons()})` puts something on the floor plan.

**Finding things**: `DC.focus(id)` goes to an object and frames it, `DC.screenRect(id)` gives its rectangle in CSS pixels. Ids are device, rack, fixture, `device:port` or `tile:x,y`.

**Interface**: `DC.addTool`, `DC.addSheet`, `DC.addPanelPart(id => node)`, `DC.addSetting({name, label, about})`, `DC.say(text)`, `DC.el`, `DC.button`. Buttons in the page carry `data-act`, `data-dock` or `data-tool`.

**Drawing** is Canvas 2D. Fill physical surfaces with `DC.paint.rect(c, material, x, y, w, h, {radius, tint, raise, seed})`, `DC.paint.path(c, material, path2d, bounds, {tint, raise})` and `DC.paint.shadow(c, x, y, w, h, {height})`, so textures and shading apply. Draw cables with `DC.paint.cable(c, trace, width, colour)`, where `trace(c)` begins and lays the centre line. Colours are in `DC.pal` and change with day and night. Machine faces are kept as sprites; call `DC.clearSprites()` if your change affects them.

**Materials** are in `src/materials.js`: `steel enamel aluminium galvanised plastic gloss rubber glass copper brass mesh honeycomb floor floorvent concrete wall ceiling pcb cardboard hole`. `tint` is the part's real colour. Textures, shading and roughness only add light and dark on top, and with all three switched off the part is exactly that flat colour, so everything must read well without them. `raise` above 0 stands out, below 0 is a recess such as a port. Give parts that repeat side by side a different `seed`. To add a material, add an entry to `MATERIALS`; the comment above it explains the fields. A scene drawn in metres instead of millimetres needs `metres: true`.

**Light**: `DC.light(sceneName)` returns `{ambient: [r, g, b], lights: [{x, y, radius, color, power, glow}]}` in the scene's units, or null for none. Replace it to change the light, for a blackout say. `glow` adds a halo, for lamps.

## The network

`DC.net.now()` is the current network; `DC.net.ping(fromId, toId | 'router' | 'internet')` returns `{ok, ms, path}` or `{ok: false, why: {code, text, fix, at}}`. `DC.online(device)` means it can really reach the internet. Change things with `DC.net.setHost / setPort / setNet / setAp`, move access points and people with `DC.net.move(id, x, y)`, and use `DC.net.breakIt()` and `DC.net.mend()` for faults. Until a router is cabled to the carrier panel, the carrier's box runs one network with automatic addresses, so a first server just works. The rule `manualAddresses: true` makes servers start without an address.

`DC.net.now().tell({from, to, ...ping})` puts a journey into words, one line per stop, and `DC.net.scene.follow({from, to, ...ping})` rides along with it: the clock stops, the view follows, and Next moves on. Players start it by tapping a moving packet or with Follow the message under a test.

Rings of cables are found in `net.js`: `rings`, `standby(cableId)` and `storm`. With `DC.net.setGuard(false)` a ring floods every cable it touches, and pulling one cable out of it cures that.

`DC.ether` is the one shared radio space and `DC.traffic` moves real bytes; both report through `DC.on('data', ({event, job, packet}) => {})`. `DC.netDevices()` lists `{id, name, x, y}` in metres, `DC.radioWalls()` all walls, and `DC.addRadioWalls(() => walls)` adds more. `DC.plan` is the storey around the room.

Simplified or guessed: the floor plan and its walls are made up, wall losses are typical survey figures, waves are drawn about ten times longer than real ones, and an access point uses one band at a time. Loop protection is one switch for the whole network and works per network at once, where real switches take a few seconds. A storm blocks everything it touches completely, and is drawn from the clock instead of simulated packet by packet.

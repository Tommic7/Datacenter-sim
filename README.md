# Cold Aisle

A 2D game about building and running a small datacenter: put gear in racks, plug in every cable, keep customers online.

Open `index.html` in a browser. There is nothing to install or build. Rules are tested with `node --test test/*.test.js`. `node test/play.js` plays the first morning in a browser with a mouse and with touch (it needs Playwright), and `node test/play-tutorial.js` does the whole tutorial by hand on three screen sizes.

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
| `src/modes.js`, `src/help.js`, `css/modes.css` | easy and realistic mode, the picker, and what their rules do |
| `src/coach.js`, `src/tutorial.js` | the strip that walks through steps, and the steps |
| `src/sandbox.js`, `src/sandbox-core.js`, `src/lab.js`, `src/labview.js`, `css/sandbox.css` | sandbox mode and the Lab, see `docs/sandbox.md` |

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

**Scenes**: `DC.addScene(name, {label, icon, home(), draw(c, view), frame(dt), tap(p), grab(p), hover(p), rect(id), badge()})`. `grab` returns `{start, move, up}` to take over a drag, or null to let the view pan. `p` has `x, y` in world units and `reach`, a finger's width. It gets its own dock button. `DC.addLayer('room', (c, view) => {}, {under: false})` draws over an existing scene. `DC.addFixture({id, name, about, x, y, w, h, solid, draw(c), facts(), buttons()})` puts something on the floor plan.

**Finding things**: `DC.focus(id)` goes to an object and frames it, `DC.screenRect(id)` gives its rectangle in CSS pixels. Ids are device, rack, fixture, `device:port` or `tile:x,y`.

**Interface**: `DC.addTool`, `DC.addSheet`, `DC.addPanelPart(id => node)`, `DC.addSetting({name, label, about})`, `DC.say(text)`, `DC.el`, `DC.button`. Buttons in the page carry `data-act`, `data-dock` or `data-tool`.

**Drawing** is Canvas 2D. Fill physical surfaces with `DC.paint.rect(c, material, x, y, w, h, {radius, tint, raise, seed})`, `DC.paint.path(c, material, path2d, bounds, {tint, raise})` and `DC.paint.shadow(c, x, y, w, h, {height})`, so textures and shading apply. Draw cables with `DC.paint.cable(c, trace, width, colour)`, where `trace(c)` begins and lays the centre line. Colours are in `DC.pal` and change with day and night. Machine faces are kept as sprites; call `DC.clearSprites()` if your change affects them.

**Materials** are in `src/materials.js`: `steel enamel aluminium galvanised plastic gloss rubber glass copper brass mesh honeycomb floor floorvent concrete wall ceiling pcb cardboard hole`. `tint` is the part's real colour. Textures, shading and roughness only add light and dark on top, and with all three switched off the part is exactly that flat colour, so everything must read well without them. `raise` above 0 stands out, below 0 is a recess such as a port. Give parts that repeat side by side a different `seed`. To add a material, add an entry to `MATERIALS`; the comment above it explains the fields. A scene drawn in metres instead of millimetres needs `metres: true`.

**Light**: `DC.light(sceneName)` returns `{ambient: [r, g, b], lights: [{x, y, radius, color, power, glow}]}` in the scene's units, or null for none. Replace it to change the light, for a blackout say. `glow` adds a halo, for lamps.

**Speed**: paint anything that covers much of the screen once, not every frame. `DC.still(c, name, key, box, draw)` keeps a picture of whatever `draw(c, region)` paints inside `box`, and paints it again only when `key` changes, the view leaves it, or a zoom ends. Put everything the picture depends on in `key`, but nothing that changes every frame. `DC.clearStills()` drops them all, and `DC.clearSprites()` does too. A scene can have `backdrop(c, view)`, drawn before layers with `under: true`. End a still with `DC.paint.light(c, region)` to light it. Light what you draw live with `DC.paint.lit(c, x, y, w, h)`, or pass `light: DC.paint.lightAt(x, y)` to `DC.paint.cable`. In the two built-in scenes, lamps stay unlit so they shine in the dark. A `DC.light` that changes every frame repaints the stills every frame, so change it in steps. `DC.drawMachine` takes `'body'` or `'lights'` as its last argument to draw only that half.

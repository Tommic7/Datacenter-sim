# Sandbox mode

Free building without money or a clock, control of time, events on purpose, and the Lab.

| File | What it does |
| --- | --- |
| `src/sandbox.js` | Dock, sheet, undo, events and their reports, saved and shared layouts |
| `src/lab.js` | The Lab's gadgets and wires. No page access |
| `src/labview.js` | Draws the Lab, handles touch, shows gadget settings |
| `src/sandbox.css` | Styles. Set `--sb-ink`, `--sb-paper`, `--sb-soft`, `--sb-dim`, `--sb-accent` to match the game |
| `dev/sandbox.html` | A stand-in game for trying the sandbox alone. Open it in a browser |

Load `net.js`, `radio.js` and `traffic.js` first, then `lab.js`, `labview.js`, `sandbox.js`.
Run the tests with `node --test test/*.test.js`.

## Plugging it in

`Sandbox.enter(host)` when the mode starts, `Sandbox.exit()` when it ends, `Sandbox.tick(gameSeconds)` every frame, and
`Sandbox.changed('add server')` after anything the player builds, moves or removes, so undo works.

`host` needs `layout()` and `setLayout(o)` (plain data; `setLayout` throws if it can't read it), `setSpeed(n)` (0 is paused) and
`status()` returning `{ up, total }` machines. A part of the sheet is hidden when its functions are missing:

- Build: `catalogue()` gives `[{ id, name, group, note }]`; `arm(id)` puts the player in placing mode, `arm(null)` ends it; `erase(on)`.
- Break: `faults()` gives `[{ id, name, group, note, target, severity, start(target, 1 to 3), stop(target), over(target) }]`.
  Leave out `stop` for one-off events. `start` may return false to refuse. `targets(kind)` gives `[{ id, name }]` and
  `pick(kind, done)` lets the player tap one, `pick(null)` ends that.
- Rules: `rules()` gives `[{ id, name, note, get, set }]`, `world()` gives `[{ id, name, min, max, unit, get, set }]`.
- Layouts: `templates()` gives `[{ id, name, note, layout }]`.
- Lab: `lab`, made with `Lab.create({ ether, traffic, host: { room, walls, machines, sensors, actions } })`, using the game's
  shared Ether and Traffic. Add `...Sandbox.actions()` to the Lab's actions so gadgets can trigger events. `floor(options)` is
  optional: return `{ lv: LabView.create({ lab, view, ...options }), show(on), w, h }` to draw the Lab on the game's own floor plan.

## Adding a gadget

Add one entry to `KINDS` in `lab.js` and one icon in `labview.js`. `take` receives a message, `L.emit` sends one, and every
message is `{ type, bytes }`, so a new gadget works with all the others straight away. The tests try every pair.

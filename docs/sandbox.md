# Sandbox mode

Free building, rules you can switch, events on purpose, shareable layouts, and the Lab. Open it from the mode picker, or from
Settings while there is no picker. It has its own save.

| File | What it does |
| --- | --- |
| `src/sandbox.js` | Connects everything to the game: rules, events, layouts, quick building, the Sandbox sheet and the Lab scene |
| `src/sandbox-core.js` | Event timing, the report of what an event did, saved layouts and layout codes. No page access |
| `src/lab.js` | The Lab's gadgets and wires. No page access |
| `src/labview.js` | Draws the Lab, handles touch, builds the settings for a gadget |

## Events

The panel lists the sandbox's own events until another file provides `DC.plantFaults()`, a list of
`{ id, name, group, note, target, start(targetId, severity), stop(targetId), over(targetId) }`. Severity runs from 0 to 1.
Leave out `stop` for a one-off. `start` may return false to refuse, and `over` returns true once the player has repaired it.
`DC.plantTargets(kind)` returns `[{ id, name }]`. Notes and which faults have a severity are in `NOTE` and `GRADED` in `sandbox.js`.

With `plant.js` loaded, machines need time to start. `settle()` runs it for a moment after a layout opens, so a layout opens running.

When things recover, the panel says how many machines went down and for how long. "Run it again" repeats the same events with the
same timing and compares.

## The Lab

A gadget knows how to take a message and how to send one. Every message is `{ type: 'text' | 'picture' | 'tune', bytes }`, so
anything can feed anything and no combination is scripted. Radio goes through `DC.ether`, and a weak or jammed signal damages the
bytes by itself. Network gadgets appear when `DC.traffic` exists. The Lab also reads `DC.radioWalls()`, `DC.netDevices()` and
`DC.roomTemp()` when they are there. Walls built in the Lab are registered with `DC.addRadioWalls`, so they weaken the Wi-Fi too.

The disk array keeps real bytes on four small disks of its own, with XOR parity (`RAID` in `lab.js`). They are not the disks in the
servers. What it reads back, rebuilds or loses is worked out from those bytes alone.

To add a gadget, add one entry to `KINDS` in `lab.js` and one icon in `labview.js`. The tests try every pair of gadgets.

Layout codes come from other people, so `vet()` in `sandbox.js` rebuilds a layout field by field. Extend it when the save gains fields.

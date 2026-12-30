# Materials

Textures, shading and surface roughness for Canvas 2D, each with its own switch.
`materials.js` is one ES module with no dependencies. Open `demo.html` through a
local web server to see every material.

```js
import { createMaterials } from './materials/materials.js';

const mat = createMaterials({ settings: saved.look, unitsPerMm: 1, onChange: redraw });

mat.begin(zoom * devicePixelRatio);                      // each frame, before drawing
mat.shadow(ctx, x, y, w, h, { height: 10 });             // before the part itself
mat.rect(ctx, 'powdercoat', x, y, w, h, { color: '#30353a', raise: 2, radius: 3 });
mat.path(ctx, 'plastic', shape, x, y, h, { color });     // Path2D relative to its top left
mat.cable(ctx, curve, 6, '#3f7fae');                     // Path2D centre line
mat.light(ctx, visibleArea, lights);                     // last, before the interface

mat.set({ textures: false });                            // textures, shading, roughness
save.look = mat.settings;
```

## What to know

- Your `color` is always the base. With all three switches off, a part is exactly
  that colour, so the game must be readable without materials.
- Status and interface text belongs above `mat.light`, so it stays legible.
- `raise` is in world units. Above 0 a part stands out; below 0 it is a recess,
  such as a port or an empty bay.
- `seed` shifts the texture, so identical parts side by side do not look cloned.
- Sizes are real: each material states how many millimetres one tile covers.
  Set `unitsPerMm` to match the world.
- Textures bake in the background. Until one is ready, the part is drawn without
  it and `onChange` is called when it arrives. If you cache a layer, redraw the
  cache in `onChange`. `mat.preload(names)` bakes at once, for a loading screen.
- `quality` is `auto`, `high` or `low`. `auto` picks smaller textures and a
  smaller light map on touch devices.
- Draw things that rarely change, such as walls and racks, into a cached canvas.

## Lights

`{ x, y, radius, color: [255, 246, 232], power: 0.75, glow: 0 }`. `power` lights
nearby surfaces. `glow` adds a halo, for LEDs. `ambient` in the last argument is
the room's base light; lower it for a power cut.

## Materials

steel, powdercoat, aluminium, galvanised, plastic, gloss, rubber, glass, copper,
gold, mesh, honeycomb, floor, floorvent, concrete, plaster, ceiling, pcb, cardboard.
To add one, add an entry to `MATERIALS`; the comment above it explains the fields.

Tests: `node --test materials/materials.test.js`

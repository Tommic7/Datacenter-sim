# Where the recordings come from
All CC0 1.0 (no credit required), taken from the npm package `game-sound-effects`, whose README states the licence. Everything not listed here is computed by `source/make_sounds.py`.

- Kenney (kenney.nl), RPG Audio, UI Audio and Impact Sounds: latches, switches, plates, soft hits, wood, cloth, creaks.
- Freesound, through the FSD50K data set: `fridge-1` https://freesound.org/s/413566/ by p0lter (compressor), `generator-2` https://freesound.org/s/367175/ by DiscoveryME.
- OpenGameArt: `lever-1`, `lever-2` (a real circuit breaker, "sfx-circuit-breaker"), `clock_tick-3`, `clock_tick-4` ("ticking-clock"), `electric-1` ("spell-sounds"), `plastic-1` to `plastic-4`. The package's list names the packs, not the authors.

The page numbers come from the package's own list, matched by order. The pages themselves were not opened.

To make the files again: `python sound/source/make_sounds.py <folder with the recordings> <output folder>`. The recordings are not in this repository, because the game does not need them.

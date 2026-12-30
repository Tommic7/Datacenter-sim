# Sound

Nothing is a recording. `src/sound.js` makes its raw sounds from numbers and decides many times a second what is heard, only from the state of the game. Silence until the first tap is the browser's rule. Players switch it off in Settings or with M.

| You hear | It means |
| --- | --- |
| fans getting higher and louder | hotter air going in, more work, or a dead fan the others make up for |
| fans at full speed for a moment | a machine starting |
| a rattle, faster and louder over time | a fan with a worn bearing |
| clicking in groups | a disk about to fail |
| a thin whine that crackles | a power supply about to fail |
| a low buzz | a breaker close to opening |
| an air handler with hum but no rush, or rush but no hum | its fan, or its compressor, has stopped |
| a whistle | a clogged air filter |
| short beeps, then quick ones | running on batteries, then nearly empty |
| one long beep now and then | a battery unit has failed |
| nothing at all | nothing has power |

Failing memory makes no sound, as in life. The ear is where the player looks: zooming in brings it closer, a selected machine drowns out the others, and in an opened server a bad part is heard from its own side. "Show sounds" draws small waves where something sounds wrong and names it on the details card, so nothing can only be heard.

The parts that need power, cooling and breakdowns stay quiet until `DC.plant` exists. To add a sound, add a loop to `LOOPS` and a line to `mix()`. Anything else that plays audio should check `DC.settings.sound`. `node test/play-sound.js [folder]` listens in a real browser and saves a recording.

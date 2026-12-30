# Rules the player makes

Status: finished and tested in the JavaScript version, saved here as the reference for the port to a native engine. No pull request was opened for it.

A rule is plain data: `{id, on, when: {k, t, v}, act: {k, t}, back}`. `src/auto.js` holds all behaviour and draws nothing; `src/auto-ui.js` is only the card part, the list and the rack lamp.

**When** (`k`): `grid` fails, `feed` A/B goes dead, `batt` below v%, `load` of a strip above v% of its breaker, `heat` at a rack above v °C, `cool` (an air handler stops), `down` (a machine that was online goes offline), `cust` (a customer, or any, goes offline).

**Then** (`k`): `off` / `on` for picked machines, `off` with `t: 'spare'` for every machine no customer uses, `airOn` / `airOff`, `light` (lamp on a rack), `pause`.

Behaviour worth keeping:

- A cause must last 1 s before a rule acts, and be over for 4 s before it puts things back. A rule that acted 3 times in 120 s waits for that window to pass, so rules cannot chase each other.
- Machines return one at a time, 2 s apart, because a joint start trips the breaker.
- `heat` lets go 2 °C below its limit. `load` lets go only when the strip has room for what was switched off.
- Nothing is spare while a customer is waiting for capacity it could give.
- Two rules on one machine: it returns when both are over.
- Undo takes back the player's move, never what a rule did since.
- A first start-up does not count as going offline.
- `light` without `back` blinks until the player looks at the rack.
- Locked until `DC.unlocked('rules')`; the reason comes from `DC.lockReason('rules')`. Only the power board's card shows the entry while locked.

`test/auto.test.js` has one test for each of these; port them first. `test/play-auto.js` is the same by hand at four screen sizes.

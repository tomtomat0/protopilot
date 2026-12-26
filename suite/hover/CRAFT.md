# /craft.txt for the hover core, format 1

One Lua table (`textutils.serialize`, JSON with the same keys on the PC). It extends the table in `suite/BLUEPRINT.md`; nothing there changed its meaning.
Fields marked * are needed, everything else has the default in brackets. Unknown fields are ignored, so tools may add their own. The format stays at 1 as long as old files keep working.
`luajit mkcraft.lua craft` writes 19 examples into `craft/`; the four that fly in the game are `pp_vquad`, `pp_pquad`, `scout_heli`, `pp_airship`.

## Frame and units
- Vectors are `{ f, r, u }` = forward, right, up, in blocks, seen from the pilot. A list `{1,2,3}` means the same order.
- `pos` counts from the centre of mass written in the file (see "Centre of mass"). `dir` is where the FORCE pushes the craft.
- Force in kpg*m/s2 at air pressure 1 (weight = mass * 11), time in s, angles in degrees.
- `tq` > 0: the craft is turned counter-clockwise, seen from the tip of `dir` looking back. Nothing in this modpack has a reaction torque (mod, measured), so normally 0.

## Top level
| field | meaning |
|---|---|
| `format`* | 1 |
| `name`, `kind`* | `heli`, `multi`, `vtol`, `airship`. Only `airship` changes the way of flying (height with buoyancy, no leaning, turn then drive); the rest follows from the engines |
| `mass`* , `inertia` | start values only: the live values of CC:Sable replace them at every start and every 10 s. `inertia = { pitch, roll, yaw }` (from `size` when missing) |
| `size` | `{ span, length, height }` (8, 8, 3) |
| `gear` | blocks from the centre of mass down to the lowest point (half the height) |
| `forward` | `north`, `south`, `east`, `west`: where the nose points in the plot (north) |
| `act`* | list of engines, see below |
| `shafts` | `{ name = { ctl, tau (0.1), steps (0), min (0.1) } }`: one motor for several engines, used with `act[].shaft` |
| `lift` | balloons and levitite, see below |
| `wings` | `{ A, B, pos, area }`: lift = p * V * (A + B * sin(angle of attack)). With wings and engines that push forward, or that tilt 60 degrees or more, the core flies on the wing |
| `drag` | `{ f, r, u, pos }`: force per m/s at pressure 1, acting at `pos` (at the centre of mass). The universal drag of Sable (mass * 0.09 * v, measured) is added by the core |
| `gyro` | `true` when a gyroscope stands on the craft (it fights the computer: warning, or refusal when nothing else can push) |
| `fuel` | `{ src = { { per, call, arg, cap } } }`: contents = `per.call(arg)`, full at `cap`; gives range and LOW FUEL when *Read tanks* is on and no program reports the fuel |
| `limits` | `{ tilt (22), climb (5), sink (4), speed (14), yawRate (40) }`; airships 0, 2, 1.5, 8, 12. The pilot can change them (`/hover_cfg.txt`). No `speed` given and a wing: the core picks the cruise speed itself (about 1.6 x stall speed, less if the wing lifts too much or the pusher is weak) |

## Centre of mass (one of these; the first that is there wins)
1. `computer = { x, y, z }` (plot block of the computer) + `computerAt = { f, r, u }` (the same block in the file's coordinates): all `pos` may then count from any fixed block, the live centre of mass does the rest.
2. `com = { x, y, z }` (plot coordinates): `pos` counts from there; the core corrects by the live value.
3. `comOffset = { f, r, u }`: the centre of mass seen from the origin that `pos` counts from. For craft without a known plot place. Correct while nothing is loaded or rebuilt.

If the plot moved (live value further away than 0.6 lengths) 1 and 2 are ignored and `comOffset` counts.

## `act[]`, one engine
| field | meaning |
|---|---|
| `id`*, `type` | name shown to the pilot; key into the parts database (for tools only) |
| `pos`*, `dir`*, `max`* | place, direction of the force, full force |
| `min` (0) | negative when it can reverse |
| `pexp` (1) | force grows with pressure^pexp. 0 for thrusters whose force does not depend on the air |
| `vdep` (0) | force lost per m/s in the direction of the push. Small propellers 10. Turning on the spot costs nothing (measured) |
| `tau` (0.1) | s until 63 % of a new command |
| `steps` (15) | steps of the command, 0 = continuous. The core gets values in between by quick changes and by using several engines |
| `curve` | list of force shares for equal steps of the command, e.g. `{ 0, 0.2, 1 }` |
| `idle` | lowest share in flight (one step, or 0.04; 0 for thrusters that push sideways) |
| `spool` | `true`: a jet or thruster that needs time to start and free blocks at its nozzle |
| `room` | free blocks between the nozzle and the ground when parked (from `gear` for `spool` engines that push up). Thrust near the ground is at most free blocks / 10 (measured) |
| `unsure` | `true`: the sign of the direction is a guess. The first flight finds it with short pushes and saves it |
| `level`, `cone` | `level = true, cone = 12`: gyroscopic propeller bearing, stays upright in the world inside the cone |
| `hinge` | smart propeller, turns about one axis only. `hinge = { f = 1 }` keeps itself upright in roll, `{ r = 1 }` in pitch; needs `cone = 45` |
| `tilt`, `tilt2` | `{ axis, from, to, rate (60), tau (0.1), steps (15), rest (0), ctl }`: swivel. The engine's direction is `dir` turned about `axis` by the angle. A range of 60 degrees or more makes it a tiltrotor (moved slowly by the speed, not for balance) Right-hand rule: a rotor that points up swivels **forward** for a positive angle about axis `r = -1` (= +y, left) and backward about `r = +1` |
| `vector` | `{ per, call = "setVector", unsure }`: vector thruster, one call with two values -1..1. `vax = {{..},{..}}` is learned when `unsure` |
| `surf` | `true`: a control surface (force grows with the speed ahead) |
| `shaft` | name in `shafts`: force = shaft speed * this engine's own share (transmission) |
| `follow` | `{ id, k }`: bolted to another engine's shaft, k times its force, no command of its own |
| `slow` | `true`: changes slowly, treat it like a burner |
| `ctl`* | the output, see below. Not with `follow` |
| `neg` | second output for the reverse direction (two redstone sides) |
| `init` | `{ { call, args } ... }`: calls made once at the start, e.g. `{ call = "setPeripheralMode", args = { true } }` |

## Outputs: `ctl`
`{ per, call, side, lo, hi, inv, unit }`. Share 0..1 becomes `lo + (hi - lo) * share`; `inv = true` turns it round.
- `per`: a peripheral name; or `{ router = { x, y, z } }` (also `{ x, y, z }`): the block at this place seen from the router, through CC: Relative Routing.
- `call` missing: redstone. By name = `setAnalogOutput(side, n)` of a relay; by place = `setRedstone(x, y, z, side, n)` of the redstone router. `side = "all"` feeds the block from six sides at once.
- `unit`: `redstone` (whole 0..15, default), `rpm` (whole), `0..1` or `force` (any number). An engine with `min` < 0 uses `lo` for full reverse.
- Motors: `call = "setGeneratedSpeed"`, `unit = "rpm"`, `lo = 0`, `hi = -256` (negative = along the facing, measured). Electric motor: `setSpeed`.

## `lift`
- `pos`: middle of the balloon's air. `pexp` (1).
- `burn = { { id, max, cap, steps (15), pos, ctl, law } }`: `max` = 11 * 1.5 * gas in m3 at full signal, `cap` = inside volume / gas at full signal (at most 1). The gas follows the mod's own law; `law = "lag"` with `tau` for anything else. The first flight confirmed law and drag in the game (measured).
- `static`: force that is always there and falls with the pressure. `parts = { { force, pos, pexp (0) } }`: levitite, 110 per block (measured), never more than the weight.

## Files of the core on the computer
| file | contents |
|---|---|
| `/craft.txt` | this file, never written by the core |
| `/hover_tune.txt` | learned in flight: `kF` (force, 1 = as in the file), `eta = {roll, pitch, yaw}` (authority), `tauK` (lag of the engines, times the file), `tauT` (the same for swivels), `delay` (s until a command arrives, 0.05 to 0.5; measured in the test movements and watched in every flight), `d0` (constant turning), `sg` and `vax` (signs and axes found), `mass`, `tuned`. Delete it after a rebuild, or `forget` |
| `/hover_cfg.txt` | settings: `terr`, `terrMargin`, `cruise`, `lim`, `clock`, `pads = { NAME = { x, y, z, hdg } }` (`HOME` is saved at the first takeoff; `pad save HOME` changes it) |
| `/hover_state.txt` | what it is doing now, for a restart in flight |
| `/hover_log.txt`, `/hover_log.old` | one line per message: `date time;seconds;phase;x;y;z;message`, and between them where it is (the message is empty): once a second when it moved 3 m, else every 10 s. 48 kB each, less on a small disk: 40 kB always stay free |
| `/hover_link.txt` | radio: `{ on, code, name, rem, rules }` (written by `hoverlink.lua`) |
| `/hover_cmd.txt` | write commands into it, one per line; it is read and deleted twice a second |

All tables keep a `.bak`. All are tables of `textutils.serialize`, the log is plain text.

## Radio (`hoverlink.lua`, optional)
`startup.lua` loads it when `hoverlink.lua` (same folder or `/hover/`) and `pp_radio.lua` (same folder, `/hover/` or `/`) are both there. Without them nothing changes. `HOVER.link` = the add-on.
- Off until a group code is entered; `rem` (REMOTE ALLOWED) is off by default. Page: PLANE, RADIO LINK.
- `pos` (once a second in flight, every 5 s on the ground, at once when the phase changes): `x y z` (y = under the gear) `vx vy vz hdg ph gnd rem ap ty sp ln ht un msg fuel dest dtg eta tx tz hx hz no` (`ht` = its height in blocks, `un` = "+3;-5;": it stays above number 3 and below number 5, `hx hz` = its pad HOME, `no` = what still has to be done on board before it takes orders), and at a pad of its own `rwy rx rz re` (a pad has no `rcrs`, `rlen`). `HOME` is sent as `<NAME> PAD`. `ph` = the core's phase; in flight also `APPROACH` (comes down to land) and `HOLD` (a trip was stopped by radio and can go on).
- `cmd`: `goto { x, z }` = its own pad within 150 m of that place, else the place itself; `goto { x, z, y }` = a player stands there: it lands beside, half its size + 7 m from the player to its middle, on the side it comes from; `goto { apt }` = a pad by its name; `land`, `hold`, `hold { off = true }` (fly on), `takeoff` (10 m, hovers), `abort` (before lift-off: stops; coming down: up again; else like hold). The answer `ack` says what it does or why not.
- Refused: not allowed; a touch or key in the last 10 s, or STICK; first flight not done; no terrain line (for `goto`); engine failed, low fuel, not enough fuel for the way; higher than it can climb; somebody stands on the spot; somebody rolls or flies low beside it (takeoff); all reasons of the preflight check.
- Keeping apart (`rules`): no takeoff while another one rolls or flies lower than 30 m within 25 m (more for large ones), now or in the next 10 s; it waits 60 m beside a pad where that is so or where one stands; on the way 30 m of height from others that come within 150 m in the next 25 s (the lower computer number keeps its height, unless the other one cannot move); near ones: it stops, never climbs or sinks through their height (who goes above and who below is settled once for a meeting and sent in `un`), and before it starts to move it looks along the way it is about to go. By hand (STICK, FLY HEADING, HOVER, CIRCLE) it only warns.
- Core: `landat x z [y] [name]` lands anywhere and feels for the ground. Hooks: `H.gate()` before a takeoff, `H.avoid(T, vmax, amax)` after the way was worked out, `H.touchT` = last touch.
- Tests: `test.sh` (core), `test.sh wide` (random aircraft with lag, gusts and wrong numbers), `test.sh link`, `test.sh linkproof` (breaks it on purpose), `luajit uitest.lua`. `J=3 test.sh` uses three processes instead of five.

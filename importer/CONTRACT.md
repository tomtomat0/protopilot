# Protopilot Import: how the parts fit together

Goal: a player picks an aircraft from a world save (a Sable sublevel) or a Create schematic (.nbt) and gets, with as little
work as possible, a finished Protopilot configuration and tuning for it, plus an honest report on whether it will fly and what to change.

Python 3.10+, standard library only (a player on Windows, Mac or Linux runs it by double click or one command). Lua 5.4 may be used for
the flight simulator when it is installed; without it the program still gives the configuration and says the simulated flights were skipped.

    importer/protopilot_import.py      the program (command line + a small local page in the browser, 127.0.0.1 only)   -> agent D
    importer/ppimport/reader.py        list_sources(path) -> [source]; load(source) -> model                                -> agent A
    importer/ppimport/analyze.py       analyze(model) -> analysis                                                            -> agent B
    importer/ppimport/tune.py          tune(analysis, progress=None, stop=None) -> tuned                                     -> agent C
    importer/tests/                    each agent: test_<part>.py (unittest), fixtures small; no copies of the player's whole builds

All of these are plain dicts/lists that json.dump can write. Coordinates: whole blocks as stored (plot coordinates for a sublevel, schematic
coordinates for a schematic), x east, y up, z south. Never convert silently: put every assumption in "notes".

source   = { "kind": "sublevel"|"schematic", "path": file, "id": text, "name": text or None, "dim": text or None, "blocks": n or None, "size": [x,y,z] or None, "hint": text }
model    = { "format": 1, "source": source, "palette": [ {"name": "create:shaft", "props": {..}} ], "blocks": [ [x,y,z,paletteIndex] ],
             "be": { "x,y,z": {block entity NBT as plain data} },
             "moving": [ { "id": text, "type": entity id, "anchor": [x,y,z] (the bearing/part it hangs on), "pos": [..], "axis": "x|y|z"|None, "angle": deg or None,
                           "palette": [...], "blocks": [[x,y,z,pi]] (same frame as the main blocks, at angle 0), "be": {..} } ],
             "saved": { "mass":.., "com":[..], "inertia":.. if the file itself has them }, "warnings": [text], "notes": [text] }
analysis = { "format": 1, "source": source, "mass":.., "com":[x,y,z], "inertia":[..], "forward": "east|west|north|south", "size": {span, tail, tailH, nose, noseH, tipH, height},
             "engines": [..], "wheels": [..], "surfaces": [..], "wings": [..], "computer":.., "routers": [..], "monitors": [..], "fuel": [..],
             "props": [ propellers that push along the nose axis and can be set by the computer, one entry per control: pos, control (words), sails, thrust, "used": true if the profile
                        flies with them. Only used when no thruster pushes ahead. ],
             "profile": the content of /aircraft.txt as the Lua program setup.lua would write it (same keys, same meaning), as far as it can be known offline,
             "liftRead": { block: [L, Kp, Kd, "facing" | "axis"] } numbers of wing blocks read from the mods folder (analyze_lift.py),
             "liftUnknown": [ {"block", "count", "places", "why"} ] wing blocks whose lift nobody knows: not counted, measured in flight,
             "liftOpen": true when these are more than 3 % of the wing (then no test flights and no lift number in the files),
             "unknown": [ keys of the profile the setup program in the game still has to measure, with why ],
             "confidence": { key: 0..1 }, "findings": [ {"level": "error|warn|info", "text": plain words for a player, "fix": what to change or None } ] }
An engine in the profile is a place {x,y,z} (a thruster, setPower 0..15) or a place with a propeller, the numbers standing still at sea level and at full speed:
  { x, y, z, prop = { ctl = { per = { router = {x,y,z} } or the name on the wired modem, call = "setTargetSpeed", hi = signed rpm at full power, unit = "rpm", kind = peripheral type },
                      F = static thrust, a = airspeed at which it gives nothing, tau = lag in s, n = propellers on this control, sails = blades of one, r = place to the right (blocks),
                      out = { {x,y,z, r = place to the right}, .. } the propellers themselves, seen from the computer: read for their push. Left out: nothing is read } }
tuned    = { "format": 1, "ok": bool, "simModel": numbers in the form of tools/sim/planes60/N.lua, "files": { "/aircraft.txt": text, ... every file to put on the computer ... },
             "numbers": { liftoff speed, takeoff run, landing run, cruise speed, climb rate, ceiling, turn radius ... }, "flights": [ {name, result, numbers} ],
             "findings": [ same form ], "log": text }

Rules for everybody
- World saves and the game's folders are READ ONLY. Never write there, never open them for writing, never lock them. The game is running.
- Write only inside importer/ (your own files) and the scratchpad. Do not change src/, tools/, protopilot/, backup/, NEXT-STEPS.md. Need a change there: say so in your report.
- Do not talk to the running game (no tools/br.py, mccmd.py, deploy.sh, terrainflight.py), do not start or stop it, no commits, nothing published or sent anywhere.
- At most 4 processes at once, with nice; no single command over 90 seconds; keep memory under 2 GB. Another program is rendering on this computer.
- Block masses, lift and engine numbers come from the mods themselves (jar data files in the instance's mods folder: read-only, extract only to the scratchpad) or from
  measured values in this project, never from guesses. If something is a guess, it goes into "notes"/"confidence" as one.
- Plain words for the player, English, no jargon without explanation.
- Check your work against the owner's own plane, for which the truth is known (see your brief), and report the differences honestly.

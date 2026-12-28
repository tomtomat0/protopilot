# Protopilot

[![Release: v3.5.21](https://img.shields.io/badge/Release-v3.5.21-22d3ee?style=flat)](../../releases/latest)
[![Minecraft: 1.21.1](https://img.shields.io/badge/Minecraft-1.21.1-34d399?style=flat)](#requirements)
[![Loader: NeoForge](https://img.shields.io/badge/Loader-NeoForge-f97316?style=flat)](#requirements)
[![Platform: Windows | Linux | Mac](https://img.shields.io/badge/Platform-Windows%20%7C%20Linux%20%7C%20Mac-3b82f6?style=flat)](#start)
[![Python: 3.9+, only for the zip](https://img.shields.io/badge/Python-3.9%2B%20for%20the%20zip-3776ab?style=flat&logo=python&logoColor=white)](#start)
[![License: MIT](https://img.shields.io/badge/License-MIT-a78bfa?style=flat)](LICENSE)

An autopilot for your own aircraft in Minecraft with Create Aeronautics. For planes, helicopters, multicopters, VTOLs and airships of any size.

![The desktop program: an aircraft, and a flight played back](docs/program.jpg)

- **Flies the whole way by itself:** takeoff, climb, cruise, approach, landing, go-around, holding, diversions.
- **No destination needed:** fly to any place, circle it or sweep an area in lanes, and choose the runway later.
- **Easy screen or full MCDU**, with a map you can drag, runways with their own glideslope and speeds, no-fly zones, and real terrain.
- **A desktop program sets it up:** it reads your aircraft from the world or a schematic, says whether it can fly, test-flies it in a simulator, tunes the autopilot and puts it on the computer. Later it plays your flights back and says what to improve.

## Requirements
| | |
|---|---|
| **Game** | Minecraft 1.21.1 with NeoForge |
| **Mods, on the server and on your PC** | [Create Aeronautics](https://modrinth.com/mod/create-aeronautics) (with Create), [CC: Tweaked](https://modrinth.com/mod/cc-tweaked), [CC: Relative Routing](https://modrinth.com/mod/cc-relative-routing) (the two routers), [CC: Sable](https://modrinth.com/mod/cc-sable) (height, position and attitude) |
| **Only for a map of the land on a server** | [Distant Horizons](https://modrinth.com/mod/distanthorizons) on your PC. In single player the map works without it. |
| **On the aircraft** | A computer, best an advanced (golden) one. A plane also needs a peripheral router and a redstone router. |
| **PC** | Windows or Linux, with a browser such as Edge, Chrome or Firefox. The zip, also for Mac, needs Python 3.9 or newer. |

**New here? Follow the [step-by-step tutorial with pictures](TUTORIAL.md)**: from the download to the first flight, also on a server.

**It flies, but not the way you want?** The [questions and answers](FAQ.md) say which setting to change: it flies too far out before landing, too high, too slowly, keeps going around ...

## Start
| | |
|---|---|
| **Windows** | Download `Protopilot.exe` from the [latest release](../../releases/latest) and double-click it. Windows may warn about an unknown program: *More info*, then *Run anyway*. |
| **Linux** | Unpack `Protopilot-linux.tar.gz` and double-click `Protopilot-linux`. |
| **Mac, or with your own Python** | Unpack the zip and follow the `README.md` inside. |

Nothing has to be installed. The first start unpacks the program, which takes a few seconds. It opens in a window of its own, drawn by a browser that is there anyway (Edge on Windows), and works only on your computer.

![Tap a destination, tap TAKE OFF twice, and it flies there and lands](docs/guide/first-flight.gif)

How to fly: [the manual, with pictures](MCDU-GUIDE.md). What to change when you don't like something: [questions and answers](FAQ.md). Every message, setting and number: [the reference](REFERENCE.md). All three as one page for offline reading: `Manual.html`. How the program works, step by step: [suite/app/README.md](suite/app/README.md).

## What is where
| Folder | What |
|---|---|
| `src/` | The flight computer of planes (`fms.lua`), its screens (`mcdu.lua`), the setup in the game, add-ons |
| `suite/hover/` | The autopilot of everything that hovers |
| `suite/ground/` | Tower and pocket remote |
| `suite/voice/` | The cockpit voice |
| `suite/app/`, `importer/` | The desktop program, and what reads and understands an aircraft |
| `suite/parts/` | What the engines, propellers and wings of the mods do |
| `docs/guide/`, `tools/book/` | The pictures of the manual, and what makes them |
| `tools/sim/` | The simulator of planes, with more than 470 test flights |

## Build and test
Python 3.9 or newer and Lua 5.4 (LuaJIT for the hover tests). Nothing else.
```
python3 suite/app/protopilot_app.py                                  # start the program from here
python3 -W ignore suite/app/tests/test_suite.py                      # its tests
suite/hover/test.sh                                                  # hovering craft
python3 tools/sim/regress.py src/fms.lua src/mcdu.lua zone           # planes; without a name: all of them
```
The one-file versions are built on GitHub: *Actions > build > Run workflow*, or a tag like `v3.5`, which also makes a draft release.

## Licence
[MIT](LICENSE): use it, change it and pass it on, as long as the copyright notice stays with it. Parts made by others, and their licences: [THIRD-PARTY.md](THIRD-PARTY.md).

A fan project: not made or approved by Mojang, Microsoft or the makers of the mods.


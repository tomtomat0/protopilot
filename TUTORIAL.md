# Set up Protopilot on a server

For planes, helicopters, multicopters, VTOLs and airships. From the download to the first flight, step by step. No experience needed.

![An airship, a helicopter, an airliner, a VTOL and a quadcopter, all built from blocks](docs/guide/title.jpg)

You need your aircraft, a PC with Windows, Linux or macOS, and about 20 minutes. You do **not** need to be an admin, but the server must have the mods from step 1.

**The steps:** [1 Mods](#1-check-the-mods) · [2 Blocks](#2-put-the-computer-into-your-aircraft) · [3 Download](#3-download-the-program) · [4 Save the aircraft](#4-save-your-aircraft-as-a-schematic) · [5 Test flight on the PC](#5-let-the-program-test-it) · [6 Into the game](#6-drag-the-file-into-the-game) · [7 Questions](#7-planes-answer-the-questions) · [8 First flight](#8-first-flight) · [Problems](#something-does-not-work)

---

## 1. Check the mods

![The four mods are needed on the server and on the PC of every player](docs/guide/tut-mods.svg)

The game is **Minecraft 1.21.1 with NeoForge**. These mods must be on the server **and** on your PC:

- [Create](https://modrinth.com/mod/create) and [Create Aeronautics](https://modrinth.com/mod/create-aeronautics)
- [CC: Tweaked](https://modrinth.com/mod/cc-tweaked): the computer and the monitor
- [CC: Relative Routing](https://modrinth.com/mod/cc-relative-routing): the two routers
- [CC: Sable](https://modrinth.com/mod/cc-sable): tells the computer its height and position

**How to check:** search for `router` in the creative inventory or in your recipe viewer. If you find the *peripheral router* and the *redstone router*, that mod is there. If one of the four is missing, ask the owner of the server to add it.

## 2. Put the computer into your aircraft

![Computer, peripheral router, redstone router and golden monitor, placed side by side](docs/guide/parts.png)

| Block | Plane | Helicopter, multicopter, VTOL, airship |
|---|---|---|
| **Advanced (golden) computer** | needed | needed |
| **Peripheral router** and **redstone router** | needed | the program says in step 5 whether yours needs them |
| **Golden monitor**, 3 wide and 2 high | optional | optional |

1. Place the computer anywhere in the aircraft.
2. Place both routers so that they **touch the computer**, both **facing the same way**.
3. If you want a touch screen, put the monitor against the computer too.

No room? [Join them with wired modems and cable](MCDU-GUIDE.md#how-to-connect-them).

**Then get it ready to fly:** assembled, engines with fuel, and flaps with power. A plane needs at least three wheels and flaps on flap bearings:

![Top view of a plane: elevators at the tail, ailerons on the wings, rudder, engines and wheels](docs/guide/layout.svg)

## 3. Download the program

It runs on your PC, not in the game. It looks at your aircraft, test-flies it and makes the file for the game.

1. Open the **[latest release](../../releases/latest)**.
2. Under **Assets**, click the file for your PC.

![Which file to download: Protopilot.exe for Windows, the tar.gz for Linux, the zip for Mac](docs/guide/tut-download.svg)

3. Open it. Nothing has to be installed.
   - **Windows:** double-click `Protopilot.exe`. If Windows warns about an unknown program: **More info**, then **Run anyway**.
   - **Linux:** unpack the file and double-click `Protopilot-linux`.
   - **Mac:** unpack the zip and follow the `README.md` inside. It needs Python 3.9 or newer.

## 4. Save your aircraft as a schematic

The program cannot look into a server, so you hand it a copy of your aircraft. You need the **Schematic and Quill** from Create.

![Save the aircraft with the Schematic and Quill: two corners, check the box, name, save](docs/guide/tut-quill.svg)

1. Hold the Schematic and Quill and **right-click one corner**, low and outside the aircraft.
2. **Right-click the opposite corner**: on the other side, at the other end, and above the highest block. To pick a spot in the air, hold **Ctrl**.
3. Is the whole aircraft inside the box? If not, look at a side of the box and turn the mouse wheel while holding **Ctrl**.
4. **Right-click again**, type a name and save.

The file is now on your PC. Nothing changes on the server.

## 5. Let the program test it

![Animation: choose the aircraft, press Get it ready, watch the test flight, press Install it, press Get the file](docs/guide/program-tour.gif)

1. On the left, click **Schematics**, then your aircraft. Not there? Press **Open a schematic (.nbt)** and choose the file in the folder `schematics` of your game.
2. Check on the right: is the **kind** right, and does the **nose** point the right way?
3. Press **Get it ready**. The program checks the aircraft and flies it in a simulator. This takes up to a few minutes.
4. **It flies?** Press **Install it**, then **Get the file**. You get `protopilot.lua`.

**Something is red?** The program says what is missing and shows where to build it. Build it on the server, save the schematic again (step 4), and press the button **I changed it**.

## 6. Drag the file into the game

![Animation: drag protopilot.lua onto the open computer, type protopilot, it unpacks and starts](docs/guide/tut-drag.gif)

1. Park on flat ground with free space around you.
2. In the game, right-click **the computer in the aircraft**, not the monitor.
3. Drag `protopilot.lua` from your download folder onto the game window. In full screen, press **F11** first so that you see both.
4. Type `protopilot` and press **Enter**.

It unpacks itself, restarts the computer and starts. From now on it also starts by itself whenever the computer is switched on.

**Helicopter, multicopter, VTOL or airship?** You are done here. Go to [step 8](#8-first-flight).

## 7. Planes: answer the questions

The computer moves each group of flaps and asks whether it looks right.

![Animation: PUSH, then NOSE UP, ROLL RIGHT and NOSE RIGHT, each answered with ALL RIGHT](docs/guide/tut-setup.gif)

1. **PUSH:** the engines push for a moment, so that the computer knows where the nose is. Keep the way ahead free.
2. **NOSE UP, ROLL RIGHT, NOSE RIGHT:** go outside, look at the flaps and compare them with the drawing. Then press what you see.

> **Take your time here.** A wrong answer can crash the plane. This is what the flaps should do:

![What each flap does: nose up, roll and turn](docs/guide/flaps.svg)

**Pressed the wrong answer?** You can check and turn them round later: [The flaps move the wrong way](FAQ.md#the-flaps-move-the-wrong-way).

## 8. First flight

### Plane

**Save your runway.** Park at its start and look along it. Tap **SAVE RUNWAY**, set the length and tap **SAVE**. Any long, flat strip works. Use the longest one you have.

![Animation: SAVE RUNWAY, set the length with +500, SAVE](docs/guide/save-runway.gif)

**Fly.**

1. Tap **ROUND TRIP FROM HERE**. The plane flies round and lands here again.
2. It asks **How high is the land?** Tap FLAT, HILLS or MOUNTAINS. Not sure? HILLS.
3. Tap **TAKE OFF**, and tap it **again**. Keep your hands off the keys.

When you have a second runway, tap its name instead, and the plane flies there:

![Animation: choose LAKE, tap FLAT, tap TAKE OFF twice; the plane flies there and lands](docs/guide/first-flight.gif)

**It flew, but something was not right?**

- [It stopped the takeoff](FAQ.md#why-does-it-stop-the-takeoff)
- [It flew far out before it landed](FAQ.md#why-does-it-fly-so-far-out-before-it-lands)
- [It flew too high](FAQ.md#why-does-it-fly-so-high)
- [It kept going around](FAQ.md#why-does-it-keep-going-around)
- [It touched down too far along the runway](FAQ.md#it-touches-down-too-far-along-the-runway), or [too hard](FAQ.md#it-lands-too-hard)

### Helicopter, multicopter, VTOL or airship

![Animation: TAKE OFF, test movements, hovering, then FLY & LAND at FARM](docs/guide/hover.gif)

1. Leave **15 blocks free** on every side.
2. On the page **TUNE**, set the **terrain line** to the height of the highest mountain around.
3. On the page **FLY**, tap **TAKE OFF** twice. It climbs 3 blocks and makes small test movements for about 30 seconds. Let it finish.
4. Tap **LAND HERE** twice, or **HOME** to fly back to where it started.
5. To save a landing pad, stand on it, open **PLACES** and tap **SAVE THIS SPOT**. **FLY & LAND** takes you there from anywhere.

**That's it, your aircraft flies by itself.** The [manual](MCDU-GUIDE.md) shows the rest, with pictures. Which setting changes what on a plane: [questions and answers](FAQ.md).

---

## Good to know on a server

- **Stay on board.** When no player is near, a server usually stops that part of the world, and the aircraft and its computer with it. [It stopped in mid-air?](FAQ.md#it-stopped-in-mid-air-when-i-got-off)
- **The server is slow?** [That is not dangerous](FAQ.md#the-server-is-slow-is-that-dangerous).
- **It flew better in your test world?** The server may have [different air](FAQ.md#it-flies-worse-on-the-server-than-in-my-test-world).
- **Worried about other players?** [Who can take control of your plane](FAQ.md#can-other-players-take-control-of-my-plane).
- **The aircraft cannot see mountains.** It only knows the number you gave it. If you use **[Distant Horizons](https://modrinth.com/mod/distanthorizons)**, the program can make a [map of the land](MCDU-GUIDE.md#the-better-way-a-map-of-the-land), and the aircraft flies round the high ones.
- **Turrets or bases to avoid?** Draw a [no-fly zone](MCDU-GUIDE.md#11-no-fly-zones).
- **Already tuned the same aircraft in single player?** [Take its settings with you](MCDU-GUIDE.md#two-aircraft-that-are-built-the-same).
- **New version, or you rebuilt the aircraft?** Do steps 3 to 6 again. Park first and hold **Ctrl+T** in the computer until Protopilot stops. When it asks whether to overwrite a file, answer `yes`.

## Something does not work

| What you see | What to do |
|---|---|
| Nothing happens when you drag the file | Open the computer itself, not the monitor. If a program is running, hold **Ctrl+T** until it stops. |
| *You must turn the computer on before uploading files* | Right-click the computer so that its screen is on, then drag again. |
| *Your files are too large to be uploaded* | The owner of the server made the limit smaller. It is `upload_max_size` in `computercraft-server.toml`; the normal value, 524288, is enough. |
| *This computer is too full* | Delete old files on it, or use a new computer. |
| `protopilot`: *No such program* | The file did not arrive, or has another name. Type `ls` to see it. |
| It says that a router or CC: Sable is missing | Check steps 1 and 2: both routers touch the computer and face the same way. |
| *The file does not fit this plane* | You changed the plane after saving it. Do steps 4 to 6 again. |
| The plane does not get off the ground | More engines, less weight or a longer runway. The program shows in step *Will it fly?* what is weak. More: [Why does it stop the takeoff?](FAQ.md#why-does-it-stop-the-takeoff) |

More help: [Questions and answers](FAQ.md) · [When something goes wrong](MCDU-GUIDE.md#13-when-something-goes-wrong) · [every message](REFERENCE.md#what-the-message-row-says)

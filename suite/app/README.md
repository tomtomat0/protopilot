# Protopilot

Sets up an autopilot for your aircraft from Create Aeronautics: planes, helicopters, multicopters, VTOLs and airships. It reads your aircraft from the world or a schematic, says whether it can fly, test-flies it in a simulator, and puts the autopilot on its computer.

## Requirements
- In the game (Minecraft 1.21.1 with NeoForge): Create Aeronautics, CC: Tweaked, CC: Relative Routing and CC: Sable (server and player). Distant Horizons only for the map of the land on a server (single player works without it).
- On the aircraft: a computer, best an Advanced (golden) one. A plane also needs a Peripheral Router and a Redstone Router, touching the computer or joined to it by wired modems: through them it reaches engines and flaps. Something missing? Step 3 shows where to put it.

`Manual.html` in this folder explains flying, with pictures and animations. Double-click it: it opens in your browser and needs no internet. The button *Manual* in the program opens it too.

## Start
**Easiest: the version in one file.** `Protopilot.exe` for Windows, `Protopilot-linux` for Linux. Double-click it; nothing has to be installed, and everything below about Python is not for you. The first start takes a few seconds longer.

**The zip** (also for Mac): unpack it first. Then:
- **Windows:** double-click `Start on Windows.bat`. If Python is missing, it offers to install it: press Y.
- **Mac:** right-click `Start on Mac.command`, then Open.
- **Linux:** `start.sh`, or double-click `Protopilot.desktop`.
- That is all. It runs on [Python 3.9 or newer](https://www.python.org/downloads/). For the simulated flights it borrows what your game already has: the Java of your Minecraft launcher and the Lua inside CC: Tweaked. (A Lua 5.4 of your own is used first; it is about three times as fast.)
- It opens in a window of its own. Close it to end the program. It runs only on your computer and sends nothing to the internet.
- The window is drawn by a browser that is there anyway, but apart from your own tabs, accounts and extensions: Edge on Windows, else Chrome, Chromium, Brave, Vivaldi or Firefox.

## The short way
Choose your aircraft, press *Get it ready*, wait for the test flights, press *Install it* and then *Get the file*. The solid button at the bottom right always leads to the next step.

## The six steps
1. **Choose.** Your Minecraft folders are found by themselves. The world you played last is open already. Take an aircraft, another world or your schematics, or drop an `.nbt` file on the page.
2. **Look.** Turn the aircraft with the mouse or the arrow keys, zoom with the wheel or + and -. Switch on what you want to see: centre of mass, engines, wings. Click a part to see what the program believes, and correct it if it is wrong.
3. **Will it fly?** Green is good, yellow is worth a look, red must change. If something must change, you get one numbered list: begin at the top. Click a point to see the parts. A boat, a train or a machine is not an aircraft; the program says so. If it is wrong, say what kind it is in step 2.
   Is the computer, a router or a mod missing? The list names the block and the mod, and *Show the place* marks a free place in the picture. Build it, save, and press *I changed it: read it again*.
4. **Test flights.** Press *Start the test flights* and watch. The page says how long it still takes: usually 1 to 3 minutes for a plane, a few seconds for the others. Under *Change how it flies* you can say how gently, how fast and how high it shall fly, and how high the highest mountain on your server is (the *terrain line*). Read *Good to know before you fly* too: it can be there although everything is green.
5. **Install.**
   - *Single-player world that is closed:* press Install. The old files are saved first, and one click puts them back.
   - *Server, or the world is open:* press *Get the file*, drag `protopilot.lua` onto the computer in the game, and type `protopilot`.
   - *The first time in the game:* a plane checks itself once. Park on flat ground with free space ahead, tap PUSH, then look from outside how the flaps move and tap what you see. **A wrong answer can crash it.** Then stand at the start of your runway, looking along it, tap **SAVE RUNWAY**, set its *Length* and tap **SAVE**. Tap **ROUND TRIP FROM HERE** and then **TAKE OFF** twice. Helicopters, multicopters, VTOLs and airships climb 3 blocks and make small test movements for about 30 seconds: leave 15 blocks free on every side.
6. **After flying.** Every flight again, with a grade and what to change. The grades fit the aircraft: 5 m/s too fast is much for a small slow plane and little for a fast jet.
   - *Getting the flights:* first switch the recording on in the aircraft, because it is off by default: MORE > LOGBOOK > *RECORD OFF* in a plane, PLANE > MESSAGES > *RECORD OFF* in everything else (it then says *RECORD ON*). After the flight: in a single-player world open the aircraft in step 1 and press *Read computer*. On a server, ask the owner for the files: they lie in the world folder in `computercraft/computer/` and the number of your computer (type `id` on it). Drop them on the page. Planes: `log.csv` (and `log.old`), `logbook.txt`, `airports.txt`, `lperf.txt`, `fms_learn.txt`. Only `log.csv` is really needed. Helicopters, multicopters, VTOLs and airships: `hover_log.txt`, `hover_tune.txt`, `hover_cfg.txt`. No flight yet? *Show me an example*.
   - *The replay:* click a flight. Space plays and stops, the arrow keys go 5 seconds back and forth, `1` to `4` change the camera, `,` and `.` the speed. A click in the curves goes to that moment.
   - *The debriefing* on the right says how takeoff, climb, cruise, approach, landing and rollout were, what was good and what to change. Press a time to see that moment.
   - *Is it getting better?* below the list compares your flights. The computer in the aircraft keeps only the last flight or two, so read it after each flight: this program remembers up to 80 flights of each aircraft.
   - *Save to share* makes one file with the replay and the debriefing. It opens in every browser and does not tell where in the world you flew.

## Map of the land
The button at the top shows the real hills of your worlds and servers, so that you need not type hilltops.
- **Where it comes from:** the mod Distant Horizons remembers the land you have seen, also on servers. For your own worlds the saved chunks are read too. Nothing there is ever changed. Hatched means: nobody was there yet. Fly or walk there once with Distant Horizons on.
- *Make the map* writes one small file, `heights.dat`, with 20 km around your runways. In a closed single-player world the program puts it on the computer. Otherwise press *Get the file*, park, drag it onto the computer in the game and restart that computer (hold Ctrl+R). On a server, first drop `airports.txt` (a plane) or `hover_cfg.txt` (a helicopter, multicopter, VTOL or airship) from that computer on the page, so that the map covers your runways or landing pads.
- *Hills before your runways* says for every direction whether hills stand in the way. *Good terrain line* is the number for PERF > VERTICAL.
- *Find a place for a runway* looks in the part you see: flat, dry, with a free way in, and counts the blocks you would have to move.
- Was the land changed since you saw it? Then look at it again: the map knows only what you have seen. While you play, the newest minutes are missing.

## Good to know
- It never writes into a world that the game has open, and never without asking.
- The number at the end of a name like `Create_RotationSpeedController_0` cannot always be seen in the blocks. Step 5 lists what you have to connect and check.
- Make every first flight over open, flat land. A simulator is not the game.
- **Your aircraft is not in the list?** It must be assembled, and the game must have saved it: press Esc once, or save and quit.
- **It has the wrong kind or nose?** Change it in step 2, on the right.
- **No window opens?** Start it from a terminal: `python3 protopilot_app.py --tab` (Windows: `py protopilot_app.py --tab`). It then opens as a tab of your browser.
- Light or dark: the round button at the top right.
- Corrections, flights and backups are kept in `%LOCALAPPDATA%\Protopilot` (Windows), `~/Library/Application Support/Protopilot` (Mac) or `~/.local/share/protopilot` (Linux).
- Protopilot is free software under the MIT licence: `LICENSE.txt`.

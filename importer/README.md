# Protopilot Import

Pick an aircraft from your Minecraft world, or a Create schematic. You get an autopilot (Protopilot) that is already set up and tuned for it, and a report that says whether it flies and what to change.

Your worlds and the game are only read, never changed.

## You need

- **Python 3.9 or newer** (free, <https://www.python.org/downloads/>). On Windows the start file offers to install it. Nothing else has to be installed.
- Nothing for the simulated test flights: they borrow the Java of your Minecraft launcher and the Lua inside CC: Tweaked. A Lua 5.4 of your own (free) is used first; it is about three times as fast.
- In the game: Create Aeronautics, CC: Tweaked, CC: Relative Routing and CC: Sable.

## Start

- **Windows:** unpack the download, then double-click `Start on Windows.bat`.
- **Mac:** double-click `Start on Mac.command`. If the Mac refuses the first time: right-click it, then Open.
- **Linux:** `./start.sh`, or `python3 protopilot_import.py`
- **From the source folder:** the start files are only in the packed download. Use `python3 protopilot_import.py`. The desktop program Protopilot can do all of this, too.

A page opens in your browser. It works without internet, and only this computer can see it.

1. **Where is your aircraft?** Pick the world or the schematics. Not in the list? Paste the path.
2. **Which one is it?** Pick it by its picture. A plane from a world is read as it was when the game last saved. Built something just now? Press Esc in the game once, so that it saves, then choose the world again.
3. **ANALYSE AND TUNE.** STOP works at any time.
4. **Does it fly?** Red numbers in the picture show the places the text talks about.
5. **SAVE FILES.** This makes a new folder. Read `INSTALL.txt` in it: it says how the files get onto the computer in your plane.

To end the program: *Close program* on the page, or close the black window.

## On the command line

    python3 protopilot_import.py places                                 Minecraft folders on this computer
    python3 protopilot_import.py list PATH                              what is in a world, a folder or a schematic
    python3 protopilot_import.py import PATH --id ID --out FOLDER       analyse, tune and save

`list` leaves out builds under 50 blocks, `list --all` shows them too. `--no-flights` skips the simulated flights, `--json` gives data instead of text, `--no-browser` only says the address of the page. Without `--out`, `import` only shows the report. The exit code is 0 if the plane is ready, 2 if something must be fixed first, 1 for an error.

## Good to know

- It never writes into a world or a Minecraft folder and never overwrites a folder. You put the files into the game yourself.
- The simulator is good, but it is not the game. Look closely at the flap check that starts by itself in the game, and make the first flight over open, flat land.
- *Propellers:* a plane may be driven by thrusters or by propellers. The autopilot sets a propeller through a Rotation Speed Controller in its shaft (one for each propeller, or one for several). The report says so if it is missing.
- *Nothing found in my world:* only assembled aircraft (those that can move) are looked for. Glue it together and assemble it first, or save it as a schematic.

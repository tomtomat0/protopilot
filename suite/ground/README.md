# Protopilot Tower and Remote

**Tower**: a computer on the ground that shows all your aircraft live on a map, warns when two come too close, and can send them somewhere. With an arrivals and departures board like in a real airport.

**Remote**: a pocket computer that shows where your aircraft is and calls it: COME HERE.

Both only watch until you allow more: an aircraft takes orders only when REMOTE is allowed on its own page RADIO LINK, and whoever sits at the controls always wins.

## Tower

1. Place a golden (advanced) computer with an **ender modem** on it (it reaches everywhere; a normal wireless modem only a few hundred blocks). Any golden monitors you like touch the computer: from 2 x 2 up to 8 x 6 blocks, several if you want.
2. Right-click the computer and drag all files of this folder onto its window: `startup.lua`, `tower.lua`, `remote.lua`, `pp_ground.lua` and `pp_radio.lua`.
   Or put the files on a floppy disk, and the disk into a drive next to the computer: it installs them by itself.
3. Hold Ctrl+R until it restarts.
4. Type the group code that your aircraft shows on its page RADIO LINK. No code yet? Tap NEW CODE and type that one into the aircraft.

That is all. Aircraft and airports appear by themselves as soon as an aircraft sends. The largest monitor shows the map, the next one the board; change it in SETUP, SCREENS.

- **Tap an aircraft** (or its name in the list): height, speed, fuel, time to landing, and the buttons GO TO, LAND, HOLD, TAKE OFF, ABORT. The first tap asks, the second one sends. Then you see what the aircraft answers, or NO ANSWER.
- **Map**: + and - zoom, ALL shows everything again, a tap on an empty place moves the map there. On the computer's own screen you can also pull it with the mouse and use the wheel.
- **Board**: tap it for its menu; AIRPORT chooses one airport, so each airport can have its own board.
- **Airports** come from the aircraft. A plane sends all its runways by itself when it hears a new tower; RADIO LINK, AIRPORTS, SHARE MINE on the plane sends them again. Helicopters, multicopters, VTOLs and airships only tell the pad they fly to or stand on. SEND TO ALL in SETUP, AIRPORTS offers the tower's list to every aircraft.
- **LOCK** (SETUP, SCREENS) makes a monitor for looking only: good for a public hall.
- With a speaker next to the computer it rings when there is a new warning.

## Remote

Easy way: switch a golden (advanced) pocket computer on once, craft it together with an ender modem, put it into a disk drive next to the tower, and in SETUP tap MAKE ONE, then COPY. It knows the group code already.

Or drag the same five files onto the pocket computer, hold Ctrl+R and type the code.

- The arrow shows the way to your aircraft (up = north), next to it how far.
- **COME HERE**, twice: it flies to the airport closest to you and lands there. A helicopter, quadcopter, VTOL or airship can also come to you: RIGHT TO ME. It lands some metres beside you, and the answer says on which side.
- It finds you by GPS if your server has GPS towers. If not, tell it once at which airport you are, or type X and Z from F3.

## Good to know

- Minecraft stops everything where no player is near. An aircraft that stands or flies alone in unloaded land does not hear you; the screens then show the last place it was seen.
- Whoever knows the group code can see your aircraft, and send them orders if REMOTE is allowed. Give it only to friends; NEW CODE locks everybody else out (then type it into all aircraft again).
- Stop a program: hold Ctrl+T. Start it: hold Ctrl+R.

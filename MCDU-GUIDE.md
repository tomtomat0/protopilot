# Protopilot manual

![An airship, a helicopter, an airliner, a VTOL with swivelling engines and a quadcopter, all built from blocks](docs/guide/title.jpg)

Protopilot is an autopilot for your own aircraft in Create Aeronautics. You tap a destination. It takes off, flies there and lands.

This manual shows how to do things, one task per chapter. Every message, setting and number is in the [reference](REFERENCE.md). It flies, but not the way you want? See [questions and answers](FAQ.md).

**New here?** Read chapters 1 to 5 in order. It takes about ten minutes, and then you have flown.

**Helicopter, multicopter, VTOL or airship?** Read chapters 1 and 2, then go to [chapter 14](#14-helicopters-multicopters-vtols-and-airships).

## 1. Requirements

| | You need |
|---|---|
| **Game** | Minecraft 1.21.1 with NeoForge |
| **Mods** | Create Aeronautics, CC: Tweaked, CC: Relative Routing, CC: Sable |
| **Only for a land map on a server** | Distant Horizons |
| **On the aircraft** | A computer. A plane also needs a peripheral router and a redstone router |
| **PC** | Windows or Linux, with a browser such as Edge, Chrome or Firefox. Nothing else to install. On a Mac use the zip, which needs Python 3.9 or newer. |

### The mods

Protopilot runs on a computer from CC: Tweaked, and that computer needs two small add-ons to feel and steer the aircraft. All four mods must be installed, **on the server and on your PC**:

| Mod | What it is for |
|---|---|
| **[Create Aeronautics](https://modrinth.com/mod/create-aeronautics)** (with Create) | The aircraft itself |
| **[CC: Tweaked](https://modrinth.com/mod/cc-tweaked)** | The computer and the monitor |
| **[CC: Relative Routing](https://modrinth.com/mod/cc-relative-routing)** | The two routers. Through them the computer reaches engines, wheels and flaps |
| **[CC: Sable](https://modrinth.com/mod/cc-sable)** | Tells the computer its height, position and attitude |

Useful, but not required: **[Create Propulsion: Simulated](https://modrinth.com/mod/create-propulsion-simulated)** for thrusters (propellers work too), and **[Create: Avionics](https://modrinth.com/mod/create-avionics)** for radars and for better monitoring of propellers.

For the **map of the land** (chapter 10) you also need **[Distant Horizons](https://modrinth.com/mod/distanthorizons)** on your PC if you play on a server. In single player the map works without it.

### The blocks

![Computer, peripheral router, redstone router and golden monitor, placed side by side](docs/guide/parts.png)

| Block | What it is for |
|---|---|
| **Advanced (golden) computer** | Runs the autopilot. A grey one works too, but its window takes no clicks. |
| **Peripheral router** (CC: Relative Routing) | Lets the computer read and drive engines, wheels and sensors, without cables. |
| **Redstone router** (CC: Relative Routing) | Lets the computer move the flaps. |
| **Golden monitor**, 3 wide and 2 high or bigger | The touch screen. Not required: the computer's own window shows the same page. |

**The computer can be anywhere on the aircraft:** in the cockpit, in the tail or in the cargo hold. The two routers touch it or are joined to it by cable, and both must **face the same way**. They reach 128 blocks in every direction, which matters only on gigantic aircraft.

### How to connect them

The simplest way is to let everything touch the computer, as in the picture above. If there is no room, use wired modems and cable:

![Computer, routers and monitor joined by wired modems and networking cable](docs/guide/wired.png)

| Part | Touching the computer | By wired modem | Only through the peripheral router |
|---|---|---|---|
| Peripheral router | yes | yes | – |
| Redstone router | yes | yes | – |
| Monitor | yes, with touch | yes, with touch if you allow it in setup | shows the flight instruments, **no touch** |

Right-click every wired modem once, so that its ring turns red. Otherwise the computer does not see the block behind it.

### The aircraft itself

![Top view of a plane: elevators at the tail, ailerons on the wings, rudder, engines and wheels](docs/guide/layout.svg)

A plane needs engines, at least three wheels, and flaps on flap bearings: at the tail for up and down, one on each wing for leaning, and a rudder if you like. The engines need fuel and the flap bearings need power.

![What each flap does: nose up, roll and turn](docs/guide/flaps.svg)

## 2. Install it

You need the desktop program on your PC. It reads your aircraft, says whether it will fly, test-flies it in a simulator, and makes one file for the game. Nothing in your worlds is changed unless you press Install.

![Animation: choose the aircraft, press Get it ready, watch the test flight, press Install it, press Get the file](docs/guide/program-tour.gif)

**Start it.** Windows: double-click `Protopilot.exe`. Linux: unpack `Protopilot-linux.tar.gz` and double-click `Protopilot-linux`. Windows may warn about an unknown program: *More info*, then *Run anyway*.

The steps 1 to 6 are at the top of the window. From step 2 on there is **one bright button at the bottom right: that is the way on.** You can click any earlier step to go back.

### Step 1: Choose your aircraft

![Step 1: worlds and schematics on the left, the aircraft in them as pictures](docs/guide/program-1-choose.jpg)

On the left are your worlds and your schematics. Click one, then click your aircraft.

- **Single player:** choose the world. The aircraft must be assembled, and the game must have saved the world.
- **On a server:** save the aircraft as a schematic with Create's *Schematic and Quill*. It then appears under **Schematics**.
- **Not in the list?** Press **Open a schematic (.nbt)**, or drag the file onto the window.

### Step 2: Look at it

Turn the picture with the mouse. Check two things on the right: **is the kind right** (plane, helicopter, airship …), and **does the nose point the right way?** If not, choose the right one from the list. Then press **Get it ready**: the program does steps 3 and 4 by itself, and stops at step 3 if something is missing. **Step by step** lets you look at each of them.

### Step 3: Will it fly?

Green means good, yellow means read this, red means it cannot fly yet. A red line says what to build and marks the place in the picture:

![Step 3 says Not yet: the computer is missing, and a free place for it is marked in green](docs/guide/program-3-missing.jpg)

Build it in the game, save, and press **I changed it: open the new file**.

### Step 4: Test flights

![Step 4: It flies. The simulated flight from above and from the side, with a play button](docs/guide/program-4-flies.jpg)

The program flies your aircraft in a simulator and finds the best settings. You can watch the flight. Under **Change how it flies** you can set its name, gentle or agile, the cruise speed, and how high the mountains are on your server. All of that can stay as it is.

**In which world will it fly?** Some worlds and servers change how thin the air gets high up. That decides how high and how fast your aircraft can fly. A schematic does not say where it belongs, so choose it under **Change how it flies → Air of the world**:

- **One of your worlds:** pick it in the list. If one of them has its own air, the program asks you by itself.
- **A server:** choose *From a file of the server*. You need its data pack (`.zip`) or the `.json` file with the air. Ask the server's admin for it.
- **You do not know:** leave it at *Normal air*. The numbers for high altitudes may then be wrong, but the autopilot itself reads the real air in the game.

### Step 5: Put it into the game

![Step 5: the four steps from the program into the game](docs/guide/program-install.jpg)

1. Press **Get the file**. You get `protopilot.lua`.
2. In the game, right-click the computer **in the aircraft**. If a program runs on it, hold Ctrl+T until it stops.
3. Drag `protopilot.lua` onto the game window.
4. Type `protopilot` and press Enter. It unpacks itself and starts.

If your world is closed, the program can also put the autopilot on the computer by itself (**Straight into your world**). It makes a backup first, and one click puts everything back.

### Step 6 and the map: for later

- **After flying** shows your flights again and says what to improve (chapter 15).
- **Map of the land** makes a map of your world, so the aircraft knows the hills (chapter 10).
- **Manual** opens this page.

### The questions in the game (planes)

Park on flat ground with free space ahead. The computer then looks for the parts and asks a few things. It takes about two minutes.

- **"Is this right?"** It moves the flaps and shows a drawing. Look from outside and compare. **Look closely: a wrong answer here can crash the plane.**
- **"A big monitor hangs on a cable. Use it?"** Whoever touches that monitor can steer the plane, so think of the cabin before you say yes.
- **"One more monitor is on this plane."** Only the peripheral router reaches it. It can show the flight instruments, but it cannot be touched.

To do the setup again: park, hold Ctrl+T until Protopilot stops, then type `setup`.

## 3. Save your first runway

![Animation: SAVE RUNWAY, set the length with +500, SAVE](docs/guide/save-runway.gif)

1. Park at the **start** of the runway and look along it.
2. Tap **SAVE RUNWAY**.
3. Set the **Length** with **+500**, **−** and **+**, or tap the number and type it.
4. The page says *Landing: OK* and *Takeoff: OK* if the runway is long enough. Tap **SAVE**.

A flat strip of ground is enough. Before the first flight nobody knows how much runway your plane needs, so **use the longest one you have**.

For another **airport**, stand on its runway and tap **AIRPORTS → + NEW RUNWAY**. You can also type its coordinates there without going to it.

### An airport with several runways

An airport can have as many runways as you like, side by side or across each other.

1. Tap **AIRPORTS**, then **OPEN** beside the airport.
2. Tap **+ RUNWAY** and fill in the page as before. The name of the airport is already there.

![The page of the airport CITY with four runways: 09/27, 18L/36R, 18C/36C and 18R/36L](docs/guide/airport.png)

- **1** Tap a runway to fly to exactly that one. Or tap the airport on the page before, and the plane picks the best one itself.
- **2** **EDIT** changes or deletes a single runway.
- **3** **+ RUNWAY** adds one.
- **4** **DELETE ALL** removes the whole airport (two taps).

**The names come by themselves,** as at real airports. A runway is called after its direction: 36 is north, 09 east, 18 south, 27 west. Runways side by side get a letter, from left to right as you see them when you land:

| Side by side | Names |
|---|---|
| 2 | 36L · 36R |
| 3 | 36L · 36C · 36R |
| 4 | 35L · 35R · 36L · 36R |
| 5 or more | up to three for each number, for example 35L · 35C · 35R · 36L · 36R |

If you add or delete one, the others may get a new letter. Your destination and saved routes follow.

## 4. Your first flight

![Animation: choose LAKE, tap FLAT, tap TAKE OFF twice; the plane flies there and lands](docs/guide/first-flight.gif)

1. Engines on, flap bearings with power.
2. Tap a **destination**. The airport you are at is the first one in the list: tap it for a **round trip**, and the plane flies round and lands here again.
3. The first time it asks **How high is the land?** Tap FLAT, HILLS or MOUNTAINS. Not sure? Tap HILLS.
4. Tap **TAKE OFF**, then **tap it again**. Now keep your hands off the keys.

It takes off, flies there and lands. Then a card shows how soft the landing was:

![The card after a landing: soft, 0.3 m off the centre, 17 km in 3 minutes](docs/guide/landed.png)

**On its very first flight** a plane makes small movements for about 30 seconds. The autopilot is measuring how the plane answers. That is normal.

**Did it fly far out before it landed?** You can [make that shorter](FAQ.md#why-does-it-fly-so-far-out-before-it-lands). **Did it stop the takeoff?** [What the message means](FAQ.md#why-does-it-stop-the-takeoff).

> **Two taps.** Buttons that change a lot want a second tap within 10 seconds. The button turns orange and says TAP AGAIN.

## 5. The screen

![The FLY page in flight, with numbers](docs/guide/screen.png)

| | |
|---|---|
| **1** | What flies the plane right now. *AP* means the autopilot is on. On the right: height above the ground and speed. |
| **2** | The pages. **FLY** is the one you need most. |
| **3** | What the plane is doing, what comes next, and how far it still is. |
| **4** | Speed, heading and altitude. Green **AUTO** means the computer decides. |
| **5** | Small map. Tap it for the big one. |
| **6** | Live numbers of the plane. |
| **7** | The message row. **White on red** is a danger, **orange** a warning, **light blue** is only news. |
| **8** | The big buttons for this moment. |

**?** at the top left explains the page you are on.

### Blocks cover a part of the monitor

The page can keep out of that part.

![The same monitor with a column of blocks in front of it: first the page is partly hidden, then it has moved to the free part](docs/guide/covered.png)

1. Open **MORE → EXTRAS → MONITORS**. If the buttons are hidden, do it on the computer itself: its window shows the same page.
2. With several monitors, tap the blue name until yours is shown.
3. Tap **+** at the covered edge: **Left**, **Right**, **Top** or **Bottom**. One tap is a quarter of a block, so four taps are one block.
4. Stop when you can see the whole page.

The touch page needs about 2.6 × 1.5 free blocks. With less, the monitor shows only the flight instruments, so a 3 × 2 monitor with a whole block column covered is too small for it. **ALL OF IT IS FREE** undoes everything. A helicopter has the same settings under **PLANE → FUEL + MONITORS**.

### Find a name in a long list

![Animation: tap SEARCH, tap C and A, only CANYON and CASTLE are left, tap CASTLE](docs/guide/search.gif)

Lists with more than one entry have a **SEARCH** bar at the top: airports, waypoints, saved flight plans and no-fly zones.

- **On a monitor:** tap SEARCH, then the letters. One or two are often enough.
- **On the computer itself:** just type.
- The red **X** shows the whole list again.

## 6. What happens on a flight

![Animation: takeoff, climb, cruise, descent, final approach and touchdown](docs/guide/flight.svg)

| Part | What the plane does | What you can do |
|---|---|---|
| **Takeoff** | Full thrust, straight ahead, nose up when fast enough | **REJECT TAKEOFF** (one tap) stops it, as long as there is room to stop |
| **Climb and cruise** | Climbs, then follows the route | Everything in chapter 7 |
| **Descent** | Slows down and lines up with the runway | **DIVERT**, **HOLD HERE** |
| **Final approach** | Follows a straight sloping line to the runway, the *glideslope* | **GO AROUND** (two taps): climbs away and tries again |
| **Landing** | Touches down, engines off, rolls to a stop | Nothing |

If three landings in a row fail, it flies to another airport by itself.

**Something you want to change?** [It flies far out before it lands](FAQ.md#why-does-it-fly-so-far-out-before-it-lands) · [It keeps going around](FAQ.md#why-does-it-keep-going-around) · [Too steep or too flat](FAQ.md#it-comes-in-too-steeply-or-too-flat) · [Touches down too far along](FAQ.md#it-touches-down-too-far-along-the-runway) · [Lands too hard](FAQ.md#it-lands-too-hard)

### Taxi

| When | Do this |
|---|---|
| **Right after a landing** | Wait until the plane is below 16 m/s. Then a **TAXI** button appears on FLY. It leaves the runway without stopping first |
| **Parked, with the keys** | **MANUAL** on the FLY page |
| **Parked, with buttons** | **MORE → TAXI → ROLL** (two taps) |
| **Parked, with a thrust lever at the computer** | Push the lever forward |

- **With a typewriter:** **A** and **D** steer, **R** and **F** or **−** and **+** set the thrust, **SPACE** brakes while you hold it. Without thrust the plane soon stops and parks. **With MANUAL on there is no speed limit**, so a little thrust is enough.
- **Without a typewriter:** the plane rolls slowly for 30 seconds. **LEFT**, **AHEAD** and **RIGHT** steer, **ROLL ON** gives 30 seconds more.
- On a trip with several landings, the plane then waits for you instead of taking off by itself.

Look where you are going: the plane does not see houses.

## 7. Change something in flight

| I want to … | Do this |
|---|---|
| land somewhere else | **DIVERT**, then tap the airport |
| choose the runway there too | **DIVERT**, then **RWY** beside the airport |
| get down quickly | **LAND NEAREST** (two taps) |
| wait | **HOLD HERE**. **EXIT HOLD** goes on |
| fly faster, slower, higher, lower or another way | **−** and **+** at SPEED, HDG or ALT. The number turns yellow |
| make a big change | Tap the **number** between − and + |
| give it back to the computer | **AUTO** beside the number |
| steer myself | Hold a flight key for half a second, or **MANUAL** (two taps). See [Fly it yourself](#fly-it-yourself) |
| break off a landing | **GO AROUND** (two taps) |

![The page behind the ALT number: big steps, LEVEL OFF, or type a number](docs/guide/altitude.png)

**The plane must be on AUTO to land.** If you changed altitude or heading yourself, tap **AUTO** at ALT and at HDG before the landing.

### Fly it yourself

You need a linked typewriter in the plane, or a [joystick](#a-joystick).

| Key | What it does |
|---|---|
| **S** / **W** | nose up / nose down |
| **A** / **D** | lean left / lean right |
| **R** / **F** | faster / slower |

**The MANUAL switch** decides who flies. Green **MANUAL ON** means you do, on the ground and in the air. Switched off, the autopilot does.

- **Take over in the air:** hold W, S, A or D for half a second, or tap **MANUAL** twice. A short press does nothing.
- **Let go** of the keys and the plane keeps its direction, its climb and its lean.
- **Give it back:** tap **MANUAL ON**. The autopilot goes on with the trip from where you are.
- Thrust is automatic at first. **OWN THRUST** gives you that too.

![Left: lined up by hand, 60 m too far right and too high. Right: the page behind PROTECTIONS, one switch for each](docs/guide/by-hand.png)

**It helps you.** The computer stops you before you lean too far, fly too slowly or too fast, or pull too hard. It doesn't stop you from flying into a hill: it says **PULL UP** or **HILL AHEAD**, and you steer. If you want it to pull up by itself, tap **PROTECTIONS** and switch **Pull up** on. To switch one of the protections off, tap **PROTECTIONS** on the flight page: two taps for off, one for on. What is off stands in red on the flight page. **With a protection off, the plane can crash.**

**Land by hand:**

1. Line up with a saved runway. The flight page then shows how far it is, whether you are left or right of the line, and too high or too low.
2. Leave the thrust on automatic. It slows down for you.
3. Shortly before the ground, pull gently with **S** and let the plane settle.
4. On the ground it brakes by itself. To take off again at once, hold **R**.

If it doesn't look right, tap **GO AROUND** twice: the autopilot climbs and tries again.

**Land where there is no runway:** pick a flat, open place.

1. Fly towards it and tap **LAND HERE**.
2. Look at **Ground Y**. If it says *a guess*, set the height of the ground there with **«** **-** **+** **»**. A little too high is better than too low.
3. Come down and pull gently at the end, as on a runway. It slows down, softens the touchdown and brakes.

It can't see trees, holes or slopes. **NOT HERE** switches it off.

**Take off by hand:** let the autopilot do the first flight of a new plane, so that it knows its speeds. Then:

1. Tap **MANUAL** on the FLY page. You can now taxi: **R** and **F** for the thrust, **A** and **D** to steer.
2. On the runway, or on any flat ground with room ahead, hold **R** until the thrust is at 100 %, or push the lever all the way.
3. At **ROTATE**, pull with **S** until it leaves the ground, then let go.

To stop instead, hold **SPACE**: thrust off, and it brakes. After the landing the switch stays on, so you can taxi to where you want to park.

**To change it for every trip:** [fly faster](FAQ.md#can-it-fly-faster) · [tighter turns](FAQ.md#why-does-it-turn-so-wide) · [climb or descend faster](FAQ.md#can-it-climb-or-descend-faster)

## 8. The map

![The map page with numbers](docs/guide/map.png)

| | |
|---|---|
| **1** | The land. Green is a little higher than the runway, dark red is high, dark blue is very high. **Bright red** means that the plane is not safely above it. |
| **2** | Your route. Green is the part it is flying now. |
| **3** | Tap any place to add a stop or a no-fly zone. |
| **4** | Zoom in and out |
| **5** | Keep the plane in the middle |
| **6** | Show the whole trip |
| **7** | Turn the map: north up, or the plane's nose up |
| **8** | List of no-fly zones |
| **9** | What comes next, where it lands, where you are |

- **Tap an airport**, then **FLY HERE**.
- **Tap an empty place**, then **ADD WPT HERE**. The plane flies over it on the way.
- **Move the map** with the small arrows at the edges.

The map shows hills only if you gave the plane a map of the land ([chapter 10](#10-hills-and-mountains)).

## 9. Longer trips

### Several landings, one after the other

![The page AFTER LAKE FLY ON TO, with FAR as the next landing](docs/guide/then.png)

**FPLN → + THEN FLY ON TO → + ADD LANDING.** After each landing the plane waits 30 seconds and takes off again. **DON'T GO** keeps it on the ground. It does not leave by itself if anything is wrong, and says why.

For a line that repeats all day, see *Airline* in [chapter 15](#15-extras).

### Fly without a runway in mind

![The page for sweeping an area: width, length, lane gap and direction](docs/guide/area.png)

On FLY, tap **ANY PLACE**, choose a place, then what to do there:

- **ROUND IT** flies circles around it. You set the radius.
- **AREA** flies over a whole area in lanes, for example to explore it.
- **OVER IT** waits above it.

Choose a runway whenever you are ready: **DIVERT**.

## 10. Hills and mountains

**The plane cannot see hills by itself.** You tell it about them in one of two ways.

![Animation: with only a terrain line the plane flies above every peak; with a map it goes round them](docs/guide/terrain.svg)

### The quick way: one number

![The question How high is the land, with FLAT, HILLS, MOUNTAINS and a number](docs/guide/how-high.png)

Tell it how high the highest mountain is: **PERF → VERTICAL → Terrain line**. The plane then cruises at least 40 m above that height, everywhere. **Too high for you?** [What to change](FAQ.md#why-does-it-fly-so-high).

### The better way: a map of the land

The plane then knows every hill on the map and flies round the high ones. Where the heights come from:

- **On a server:** you need the mod **[Distant Horizons](https://modrinth.com/mod/distanthorizons)** (2.1 or newer) on your PC. It remembers the land you have seen, and the desktop program reads that. Fly or walk over the area once with the mod on.
- **In single player:** the program reads your saved world, so no extra mod is needed. With Distant Horizons the map also covers land that only that mod has loaded.

Without a map, the terrain line above still works everywhere.

1. In the desktop program press **Map of the land** at the top, choose your world or server on the left, and press **Make the map**. It only reads your world.

   ![The page Map of the land: the land in colours, its highest point, and the button Get the file](docs/guide/program-map.jpg)

2. Press **Get the file**. You get `heights.dat`.
3. Drag it onto the screen of the computer in the plane. It says TERRAIN MAP LOADED.

![Animation: the plane follows a bent route between red peaks and lands](docs/guide/map-flight.gif)

If you build a tower or remove a mountain, make the map again. Land that is not on the map counts as unknown: there the terrain line still protects you.

### Hills right before a runway

![Animation: a steeper glideslope passes above a hill before the runway](docs/guide/hill.svg)

If you chose HILLS or MOUNTAINS and gave it no map, the plane asks **HILLS BEFORE IT?** once for every runway.

- Nothing there: **NO, ALL LOW THERE**.
- There are hills: stand on each top, read X, Y and Z from F3, type them and tap **SAVE THE TOP**. The plane then comes in steeper.
- Too high: **OTHER SIDE** lands from the other direction, **TOO HIGH: BEST WAY IN?** looks for a curved way in.

## 11. No-fly zones

Mark places the plane must stay away from, for example around anti-air turrets.

![Animation: tap the map, NO-FLY ZONE, make it smaller, SAVE; the route moves away from it](docs/guide/zone.gif)

1. On the **MAP**, tap the place, then **NO-FLY ZONE**.
2. **SMALLER** and **BIGGER** set the size. **CORNERS** draws any shape. **HEIGHT** lets the plane fly over it above a certain height.
3. **SAVE**.

The route moves away from the zone at once. The plane cannot see turrets, so it knows only the zones you draw. In an emergency, reaching a runway counts more than a zone.

## 12. Other aircraft

Aircraft with the same group code see each other and keep apart.

![Animation: two aircraft meet; one climbs, the other descends](docs/guide/tcas.svg)

1. Put an **ender modem** on the computer of each aircraft.
2. **MORE → ADD-ONS → RADIO LINK → NEW CODE**. Type the same code into the other aircraft.
3. Tap **RADIO ON** and **RULES ON**.

When two planes meet, one climbs and the other descends. Neither goes below what is safe for it. The voice says "climb, climb" or "descend, descend", then "clear of conflict". Your plane also waits when the runway is taken.

When you fly by hand it only warns you.

**Can a stranger take over my plane?** Not without the group code. The radio is off until you turn it on, all messages are encrypted and signed, and the code itself is never sent. Somebody who has the code still cannot send your plane anywhere until you allow it with **REMOTE ALLOWED**, and whoever touches the controls on board always wins.

- Use **NEW CODE**, not a word or a name. Give it only to friends.
- Did the code get around? Tap **NEW CODE** again, and type it into your other aircraft.
- Protect the aircraft itself, for example with a land claim. Whoever can open its computer can read the code, and could fly it anyway.

## 13. When something goes wrong

Read the message row first. It says in plain words what is wrong.

| What you see | What to do |
|---|---|
| **ENGINE 1 STOPPED: LAND SOON** | Tap **LAND NEAREST** twice. |
| **LANDING STRAIGHT AHEAD** | Nothing. It lands as softly as it can. |
| **PULL UP** · **TERRAIN AHEAD** | Keep your hands off the keys. |
| **THE FUEL MAY NOT REACH …** | **LAND NEAREST**, or **DIVERT** to a closer place. Fuel messages only come when something [tells it the fuel](#fuel-let-a-program-tell-it). |
| **THE FUEL PROGRAM IS SILENT …** | Your fuel program has stopped. Look at the tanks yourself. |
| **THE TANKS FILL UP AGAIN** | Nothing. Your engines are supplied from another tank, and the fuel warning is taken back. |
| **THE CONTROLS HAVE NO POWER** | The flaps do not move. Get the steam or power back. |
| **GOING AROUND** | Nothing. It comes round and tries again. |
| **TAKEOFF REJECTED: …** | It says why. When the plane stands still, repair that and try again. |
| **THIS RUNWAY IS TOO SHORT** | **GO AROUND**, then **DIVERT**. |
| **TAP AUTO AT ALT TO LAND** | Tap **AUTO** at ALT and at HDG. |
| **ALL SYSTEMS OK** is missing before takeoff | Tap that line: it lists the parts that are gone. |

Every other message is in the [reference](REFERENCE.md#what-the-message-row-says).

**The computer was switched off in flight?** Switch it on again. It needs about two seconds, holds the plane straight, and goes on with the trip.

**The flaps work the wrong way round?** Park and tap **PERF → SYSTEMS → CONTROLS**. Tap NOSE UP, ROLL RIGHT and NOSE RIGHT and look from outside. **TURN ROUND** reverses a group that goes the wrong way. The computer does not do this by itself: it only warns you, unless you switch **Auto-fix** on there.

**Not sure?** After the first flight, **CONTROLS CHECK** on the same page rolls about 600 m straight ahead and tells you which group is reversed. Make sure that 800 m ahead are flat and free.

**You rebuilt the plane?** Read it in again with the desktop program, or run `setup` again.

**It says an engine stopped, but it did not?** Switch the check off: **PERF → SYSTEMS → Engines: CHECK ON** (two taps). Then nothing helps you if an engine really stops.

![The SYSTEMS page with Tones, Flaps and the engine check](docs/guide/systems.png)

## 14. Helicopters, multicopters, VTOLs and airships

Install it as in chapter 2. These aircraft have their own screen. **Built something like a Harrier?** Go to [VTOLs that are also planes](#vtols-that-are-also-planes).

![Animation: TAKE OFF, test movements, hovering, then FLY & LAND at FARM](docs/guide/hover.gif)

1. Leave **15 blocks free** on every side.
2. Tap **TAKE OFF** twice. On the first flight it climbs 3 blocks and makes small test movements for about 30 seconds.

   ![Animation: on its first flight a helicopter climbs 3 blocks and makes small test movements](docs/guide/hover.svg)

3. To save a landing pad, open **PLACES** and tap **SAVE SPOT**. With many places, **SEARCH** finds one by its name.
4. **FLY & LAND** (two taps) goes there and lands. The place you stand on says **HERE**: it takes off and lands there again.

![The FLY page of a hovering craft with numbers](docs/guide/hover-fly.png)

| | |
|---|---|
| **1** | What it is doing |
| **2** | Its numbers, and how hard the engines work |
| **3** | Altitude, speed and heading |
| **4** | **FLY HEADING** flies that way until you stop it. **CIRCLE** goes round. **STICK** lets you steer |
| **5** | **HOVER** stops it in the air. **LAND HERE** comes down (two taps). **HOME** flies back and lands |

- **HOME** is where it first took off.
- **Hills:** set the terrain line on the **TUNE** page, or use the same `heights.dat` as in chapter 10.
- **No-fly zones:** **MAP → NO-FLY ZONES**.
- **If one engine fails,** many craft tip over. The computer works this out before every takeoff and says so. Six engines in a ring are the safest.

### Fly a hovering craft yourself

For helicopters, multicopters, VTOLs and airships, after the first automatic flight. Good for getting somewhere quickly without typing anything, or for hovering up to a dock.

1. Tap **MANUAL** on the FLY page. Parked, hold **S** to lift off. In the air, holding W, A, S or D for half a second takes over too.
2. Let go of all keys and it keeps its height, speed and direction.
3. Tap **MANUAL ON** to give it back. It goes on with the trip.

| Key | |
|---|---|
| **S** / **W** | up / down |
| **A** / **D** | turn left / right |
| **R** / **F** | faster / slower |
| **SPACE** | stop and hover |

**Going slowly, for example to a dock:** tap **R** or **F** briefly for a little speed, **SPACE** stops. To move sideways, use **STICK** on the FLY page.

**Airships** answer late. They need a while to stop, and they turn a bit further after you let go: let go early. While an airship hovers, its nose stays where you put it. Without engines that push sideways it can drift a little to the side.

It warns you about hills on the terrain map, but it doesn't steer away from them.

### VTOLs that are also planes

A VTOL like a Harrier gets the whole plane autopilot, with the plane's screens and everything in chapters 3 to 13. It only takes off and lands differently. The desktop program chooses this by itself when your VTOL has:

- **wings**, an **elevator** and **ailerons**
- engines that **push forward**, and other engines that **lift** it. Neither of them swivel
- **at least 3 wheels**

If one of these is missing, it gets the hovering screen of this chapter instead.

1. Park where it should land later. Tap **SAVE LANDING PAD** and type a name.
2. Pick another airport with a pad and tap **TAKE OFF** twice, as in a plane. On the first flight, leave 15 blocks free on every side for the test movements, and about 2 km of open land ahead.
3. It climbs straight up, turns, gets faster and flies on its wings. Before the pad the lift engines take over and it lands straight down.

- **Pad or runway:** on a pad it takes off straight up, on a runway it rolls. To choose yourself, tap **Takes off straight up** on the page before takeoff. An airport can have both. Taking off and landing on a runway works like in any plane.
- **Hover:** tap **HOLD HERE**, then **HOVER**. It slows down and stands still in the air. **FLY ON** continues the trip, **LAND HERE** comes down.
- **MANUAL** works on the wings as in a plane. While it hovers, the keys are the ones in the table above. Hold **R** until it is fast enough, and it goes over to its wings by itself.
- Several landings, restarts in the air and go-arounds work on pads too.
- **Don't switch off the computer while it changes between hovering and flying.** Even three seconds can make it crash.

### Use a VTOL like a plane

This is for the other VTOLs, the ones with the hovering screen.


A VTOL with enough wing flies on its wings by itself as soon as it is fast enough. With wheels it can also use runways. That saves lift power, so it can take off heavier.

It needs **at least 3 wheels**, **enough wing**, and **engines that push forward**. Engines that swivel don't count, those craft keep taking off straight up.

1. Stand at the beginning of the runway, with the nose along it.
2. **PLACES → + AIRPORT**, type a name, then **+ RUNWAY** and its length. The runway names itself after its direction, like `09/27`.
3. Tap the runway. **ROLL + TAKE OFF** starts on the wheels, **LAND ON WHEELS** lands on them (two taps each).

On the same page you can set the **glideslope** (− and +) and use the runway in one direction only (tap **BOTH WAYS**).

**Taxiing:** tap a pad or runway of the airport while parked, then **TAXI THERE**. ROLL + TAKE OFF also taxis to the runway first. **It rolls in a straight line and doesn't see buildings**, so look at the way first. **STOP** on the FLY page stops it.

### Airports with several pads and runways

This works for every hovering craft, runways only for the VTOLs above.

1. **PLACES → + AIRPORT**, and type a name.
2. Stand on a pad and tap **+ PAD**. Do the same on the next pad. They are called P1, P2 and so on.
3. **FLY & LAND** at the airport takes the nearest free pad. To choose one yourself, tap it.

A pad counts as taken when another aircraft with the [radio link](#12-other-aircraft) stands on it or flies there.

### Several landings in a row

1. Tap **+ ROUTE: LAND** at every airport you want to visit, or **ADD TO ROUTE** at a single place. **+ ROUTE: ROLL** lands on the runway.
2. **PLACES → ROUTE → FLY ROUTE.**

It lands, waits 30 seconds and flies on. You set the waiting time on the ROUTE page. While it waits, the FLY page has **DON'T GO** and **GO NOW**.

### When it says no

**PLANE → MORE → OVERRIDE**, then tap the switch twice. A refusal then becomes a warning, and the same order again does it. Limits on the TUNE page can go past the safe range too: the safe range is green, values past it are red. Tap a topic so that it says **SAFE**, and Override leaves it alone. **Your craft can crash with it.**

### Voice, display, logbook

**PLANE → MORE** has the cockpit voice, the head-up display, a logbook of the last 30 flights and Override. Voice and display need the same blocks as on a plane, see [chapter 15](#15-extras).

More: [hovering craft in the reference](REFERENCE.md#helicopters-multicopters-vtols-airships).

## 15. Extras

All of them are under **MORE → ADD-ONS**.

| Add-on | What it does | What it needs |
|---|---|---|
| **Voice** | Says what an airliner says: "V1", "rotate", "retard", heights, warnings | A speaker near the computer |
| **Radio link** | Aircraft see each other and keep apart (chapter 12) | An ender modem |
| **Airline** | Flies A → B → C → A again and again, with stops | Runways with a length |
| **HUD** | Flight data in your glasses, or as a flight display on a monitor | The mod HUD Glasses CC for the glasses |

On the ground you can also build a **tower** with a map and a departures board, or call an aircraft with a **pocket computer**. The files are in the folder `ground`.

### Fuel: let a program tell it

**Protopilot assumes that there is enough fuel.** It never warns, refuses or turns round for fuel, unless something tells it how much there is. You can write that something yourself, for any kind of tank.

Then it warns in time, plans with the fuel, and lands before the tanks are empty. **MORE → EXTRAS → FUEL** shows what it was told.

**The easy way:** put a file named `pp_fuel.lua` on the aircraft's computer. Park, open the computer and hold Ctrl+T until Protopilot stops, then type `edit pp_fuel.lua`. The file gives back a function, and Protopilot calls that every two seconds:

```lua
local tank = peripheral.wrap("bottom")   -- a tank that touches the computer
local full = 8000                        -- how much fits in
return function()
  local t = tank.tanks()[1]
  return { amount = t and t.amount or 0, capacity = full }
end
```

Save it and type `reboot`. Do that after every change.

**What you can report:**

| Name | Meaning |
|---|---|
| `amount` | How much is left, in any unit |
| `minutes` | How long it lasts. Use it instead of `amount` if you know it. |
| `capacity` | How much fits in. Only for the percentage on the screen. |
| `burn` | How much is used per second. Without it, Protopilot measures it in flight. |

`amount` or `minutes` is enough. Give back `nil` when you do not know: then there is enough again.

**From another computer:** join both computers with wired modems and networking cable, and send a report every few seconds.

```lua
local modem = peripheral.wrap("back")    -- a wired modem
while true do
  modem.transmit(7710, 7710, { pp_fuel = { minutes = 42 } })
  sleep(5)
end
```

- A report counts for 30 seconds. After that Protopilot says once that the program is silent, and assumes there is enough.
- Reports by radio (wireless and ender modems) are ignored, so that nobody else can tell your plane that it is empty.
- **No program, but tanks or engines the computer can read?** Switch **Read tanks** on, on the same page. Protopilot then measures the fuel itself.

More for programmers: [reference](REFERENCE.md#fuel-reports-from-other-programs).

### A joystick

Instead of the W, A, S and D keys you can use a joystick that sends redstone, such as the one from the mod Aeroworks. The further you tilt it, the more the plane does.

1. Give each of the four directions its own redstone link frequency.
2. Place four redstone link receivers so that each one powers a different side of the flight computer. No free sides? Use a redstone relay from CC: Tweaked, connected by a wired modem.
3. **MORE → EXTRAS → Override → MANUAL FLIGHT → JOYSTICK → SET UP**.
4. Tilt it left, right, back and forward, as the page asks. Let go in between.

In flight, tilt it for half a second to take over. Tapping **MANUAL ON** gives the plane back, also when the stick is still tilted. If the signal is lost, the plane keeps flying the way it was.

The joystick is new and has only been tried in the simulator so far, not in the game.

### Watch a flight again

![The desktop program plays a flight back in 3D, with instruments and advice](docs/guide/program-replay.jpg)

The desktop program plays a flight back in 3D and says what to improve. For that the flight must be recorded, and **recording is off by default** because it takes storage on the computer.

1. Before the flight: **MORE → LOGBOOK**, tap **RECORD OFF**. It then says RECORD ON.
2. After the flight, choose your aircraft in the desktop program and open step 6, **After flying**. In single player press **Read computer**. On a server, ask its owner for the files named there and drop them on the page.
3. Every flight gets a grade from A to E. Click one to watch it. **Show me an example** works without any files.

   ![Step 6: a list of flights with grades from A to C and the most important point of each](docs/guide/program-6-flights.jpg)

![The logbook page with the button RECORD OFF](docs/guide/logbook.png)

If the storage gets full, older recordings are overwritten. Your settings and runways are never deleted for that.

## 16. Settings worth knowing

Most planes need none of these. In **PERF**, light blue means the computer decides, and yellow means you did. **Tap a yellow number to give it back.** Which setting helps with what: [questions and answers](FAQ.md).

![The PERF page VERTICAL: cruise altitude, climb and descent angles, glideslope, terrain line](docs/guide/vertical.png)

| I want to … | Where |
|---|---|
| fly faster or slower on every trip | PERF → SPEEDS |
| set the cruise altitude | PERF → VERTICAL |
| make it fly less far out before landing | PERF → APPROACH → TOUCHDOWN + FINAL → Final leg |
| come in steeper at one airport | PERF → APPROACH |
| allow very steep landings between mountains (first plane only) | PERF → VERTICAL → Limits |
| set or forbid a landing direction | AIRPORTS → OPEN → EDIT → RULES |
| turn the warning tones off | PERF → SYSTEMS → Tones |
| keep the plane exactly as it flies now | PLANE → LEARNING ON |
| record flights | MORE → LOGBOOK |
| remember ground heights after a restart | MORE → EXTRAS → SAVE OFF |
| get fuel warnings | MORE → EXTRAS → FUEL (chapter 15) |
| keep the page off a covered part of the monitor | MORE → EXTRAS → MONITORS (chapter 5) |
| use the airliner-style MCDU | MORE → EXTRAS → PRO MODE |
| do something it refuses (short runway, speed beyond the limit) | MORE → EXTRAS → Override, switch at the top, two taps. **It can crash.** |
| let Override change some things only | MORE → EXTRAS → Override, tap a topic: SAFE |
| switch off a protection for flying by hand | MORE → EXTRAS → Override → MANUAL FLIGHT, two taps. **It can crash.** |

### Stop learning when it flies perfectly

The plane learns from its takeoffs and landings: how much runway it needs, where it touches down, how well its wings carry. Once you are happy with it, open **PLANE** and tap **LEARNING ON**, so that it says **LEARNING OFF**. What it has learned then stays as it is.

- It still learns what it has **never** measured, and a new plane learns until its first landing.
- Thrust and fuel use are still measured, because they change with the fuel.
- If a takeoff or landing takes much longer than learned, it tells you. Then tap **LEARNING OFF** to let it learn again.
- After you **rebuild** the plane, switch learning on, or better: read it into the program again (chapter 2).

### Test world with the air of your server

Some servers change how thin the air gets with the height. Your single player world should have the same air, or the aircraft flies differently there.

1. Start the desktop program and click **Air of a test world ...** under the list of worlds.
2. Paste the server's curve, or drop its data pack or .json file on the page.
3. Choose the world and click **Set the air**.
4. If the world is open, leave it and open it again.

### Two aircraft that are built the same

You have tuned one and want the same settings on the other? In the same world, copy them with a floppy disk:

1. Install Protopilot on the second aircraft as in chapter 2. You can use the same `protopilot.lua`.
2. In the **tuned** aircraft, put a **disk drive** beside the computer and a **floppy disk** into it. Park, hold Ctrl+T until Protopilot stops, and type `clone`. Answer `y`.
3. Put the disk into a drive beside the computer of the **second** aircraft. Stop Protopilot there in the same way, type `clone` and choose `1`.
4. It compares both aircraft. If they are the same, it takes over the speeds, the settings and everything the first one learned. It also asks whether you want the runways, waypoints and no-fly zones.

Then restart the first aircraft with Ctrl+R. The second one restarts by itself.

**From single player to a server (no disk needed):**

1. In the tuned aircraft: park, hold Ctrl+T until Protopilot stops, and type `clone`. Choose to save the settings as a file in this computer. It shows where the file is on your PC: in the folder of your world, `computercraft/computer/NUMBER/protopilot_clone.txt`.
2. On the server, install Protopilot on the aircraft as in chapter 2. Park, open the computer itself (not a monitor) and hold Ctrl+T until Protopilot stops.
3. Drag the file onto the game window, type `clone` and choose the file.
4. Say no to the runways and waypoints, unless the server has the same map.

From a server to somewhere else you need the server's files, because the file is saved there and not on your PC.

"The same" means: engines and flaps in the same places, and the computer and both routers in the same places too. If something is different, `clone` says so and leaves the learned values out, because they would be wrong there. The second aircraft keeps its own name on the radio, its logbook and its timetable.

## 17. Words

| On the screen | Meaning |
|---|---|
| **AP** | Autopilot |
| **ALT, HDG, V/S** | Altitude, heading (direction), vertical speed |
| **RA** | Height above the ground |
| **Y** | Height as in F3 |
| **FPLN, WPT** | Flight plan, waypoint (a point on the way) |
| **G/S** | Glideslope, the sloping line down to the runway |
| **Hold** | Flying laps while waiting |
| **Go around** | Breaking off a landing and trying again |
| **Divert** | Flying to another airport than planned |
| **MSA** | Lowest safe altitude: the terrain line plus 40 m |

![The runway number is its direction: 09 points east, 27 points west](docs/guide/runway.svg)

A runway has two names, one for each direction. The number is the heading divided by ten: **09** means you fly east, **27** means you fly west.

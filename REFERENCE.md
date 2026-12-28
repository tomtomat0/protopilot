# Protopilot reference

Every screen, message, setting and number. To learn how to fly, read the [manual](MCDU-GUIDE.md): it is short and has pictures. Which setting to change when the plane does not fly the way you want: [questions and answers](FAQ.md).

**Screens and messages:** [Words used on the screen](#words-used-on-the-screen) · [The mode line](#the-mode-line) · [Easy mode](#easy-mode-no-flying-experience-needed) · [Flying without choosing a runway: circle a place, sweep an area](#flying-without-choosing-a-runway-circle-a-place-sweep-an-area) · [The big map](#the-big-map-map-tab) · [The screen on a monitor](#the-screen-on-a-monitor-touch-display) · [What the message row says](#what-the-message-row-says) · [Main screen](#main-screen-easy-mode) · [More about these screens](#more-about-these-screens) · [New buttons and pages](#new-buttons-and-pages) · [HOLD HERE](#hold-here) · [Several landings in one trip](#several-landings-in-one-trip)

**Takeoff, speeds and landing:** [The check before takeoff](#the-check-before-takeoff-all-systems-ok) · [Taking off from a runway](#taking-off-from-a-runway) · [Takeoff thrust](#takeoff-thrust) · [Messages when a takeoff is stopped](#messages-when-a-takeoff-is-stopped) · [Speeds, angles and approaches](#speeds-angles-and-approaches-perf-tab) · [Fastest cruise altitude](#fastest-cruise-altitude-perf--vertical--fastest-at) · [Runways with two ends](#runways-with-two-ends-length-aware-landings-and-takeoffs) · [Runway rules](#runway-rules-airports--open--edit--rules) · [No wheel brakes](#no-wheel-brakes) · [Thrust lever](#thrust-lever)

**Hills and no-fly zones:** [High land](#high-land-hills-and-mountains) · [Terrain map: let it know every hill](#terrain-map-let-it-know-every-hill) · [No-fly zones](#no-fly-zones) · [Extended limits](#extended-limits-perf--vertical--limits) · [Override](#override-more--extras)

**The aircraft:** [Putting Protopilot into another aircraft](#putting-protopilot-into-another-aircraft) · [After rebuilding the plane: controls check](#after-rebuilding-the-plane-controls-check) · [Wing blocks from different mods](#wing-blocks-from-different-mods) · [Do landing flaps help?](#do-landing-flaps-help) · [Landing flaps of their own](#landing-flaps-of-their-own) · [Small and slow planes](#small-and-slow-planes) · [Planes with propellers](#planes-with-propellers) · [Engine thrust setting](#engine-thrust-setting) · [Air curves](#air-curves-plane--air-curves) · [Clearance under the tail, nose and wing tips](#clearance-under-the-tail-nose-and-wing-tips-no-sensors)

**Problems:** [If an engine stops, and fuel](#if-an-engine-stops-and-fuel) · [Fuel reports from other programs](#fuel-reports-from-other-programs) · [If the computer is switched off in flight](#if-the-computer-is-switched-off-in-flight) · [Gusts and turbulence](#gusts-and-turbulence) · [More good to know](#more-good-to-know)

**Add-ons:** [Add-ons](#add-ons-more--add-ons) · [Radio link: other aircraft](#radio-link-other-aircraft) · [Airline mode: the plane flies a line by itself](#airline-mode-the-plane-flies-a-line-by-itself) · [Tower and pocket remote](#tower-and-pocket-remote) · [Cockpit voice](#cockpit-voice) · [Head-up display](#head-up-display)

**The desktop program:** [Set up another aircraft with the desktop program](#set-up-another-aircraft-with-the-desktop-program) · [Every flight again: the replay](#every-flight-again-the-replay-desktop-program-step-6)

**Hovering craft:** [Helicopters, multicopters, VTOLs, airships](#helicopters-multicopters-vtols-airships) · [VTOLs that are also planes](#vtols-that-are-also-planes) · [Terrain map for helicopters, quadcopters, VTOLs and airships](#terrain-map-for-helicopters-quadcopters-vtols-and-airships) · [No-fly zones for hovering craft](#no-fly-zones-for-hovering-craft) · [Radio for helicopters, multicopters, VTOLs and airships](#radio-for-helicopters-multicopters-vtols-and-airships)

**PRO mode:** [What PRO mode is for](#what-pro-mode-is-for) · [Using the MCDU](#using-the-mcdu) · [Entering waypoints](#entering-waypoints) · [Pages](#pages) · [Holding patterns](#holding-patterns) · [A typical flight](#a-typical-flight) · [Manual flying](#manual-flying-at-the-typewriter)

---

# Screens and messages

## Words used on the screen

| Short | Means |
|---|---|
| AP, A/THR | Autopilot, automatic thrust |
| FPLN, F-PLN, WPT | Flight plan, waypoint (a point on the way) |
| HDG, ALT, V/S | Heading (direction), altitude (the game's Y), vertical speed |
| G/S, FPA | Glideslope (angle of the final approach), flight path angle |
| Vapp, VMO | Approach speed, highest allowed speed |
| RA | Radio altitude: metres above the ground |
| Hold | Flying laps on the spot, waiting |
| Go around, missed approach | Breaking off a landing, and the way flown after it |
| Divert | Flying to another airport than planned |

### The mode line

The top line shows what flies the plane at the moment, for example `AP SPD LNAV CRZ`: autopilot on, thrust holds the speed, it follows the flight plan, and it is cruising.

- Thrust: SPD (holds a speed), TOGA (full takeoff thrust), IDLE, THR (you set the thrust).
- Direction: LNAV (flight plan), HDG (your heading), HOLD, RWY (straight on after takeoff), LOC (runway centre line).
- Up and down: CLB, CRZ, DES (climb, cruise, descent), ALT (your altitude), G/S (glideslope), FLARE (touching down).
- MANUAL in orange: you are flying.

## Easy mode (no flying experience needed)

Easy mode swaps the MCDU for a full-screen touch display. Switch it on with **DATA → EASY MODE>**. **MORE → EXTRAS → PRO MODE** (tap twice) switches back. The choice is remembered after a reboot.

Buttons that change a lot need a **second tap within 10 seconds**: the button turns orange and says TAP AGAIN (small ones say SURE or GO ANYWAY), and the page says what the second tap will do.

**?** at the top left explains the page you are on; WORDS there explains the pilots' words (LNAV, VNAV, RA and so on).

- **On the ground:** the **DESTINATION?** screen lists the known airports, nearest first, with distance and flight time, or in red why this plane cannot land there (`too short`, `hill`, `no landing`, `thin air`, `no-fly zone`; `no runway` means that no runway is saved for it). Tap one, check the summary, then tap **TAKE OFF** twice. The system picks the runway, the cruise height (from the trip length and the land), the route and the arrival.
  - The first time it asks "How high is the land?", see *High land*. Not sure? Tap HILLS.
  - `! NOT ON A RUNWAY`: TAKE OFF would roll straight ahead over whatever is there.
  - **Round trip:** the airport the plane stands at is the first in the list, marked *here*. A tap flies round and lands here again, on the runway the nose points along, or on the best one when the plane is not lined up yet. **RWY** beside it chooses another. It works the same from AIRPORTS and from the map. For a trip with a place on the way: ANY PLACE, then PICK RUNWAY and the airport here.
- **During the takeoff roll:** one tap on the red **REJECT TAKEOFF** lets it roll to a stop. The button is only there while the runway ahead is still long enough to stop. While the plane is rolling, the trip and the runway cannot be changed.
- **In flight (FLY):** the screen shows what the plane is doing ("EN ROUTE TO FAR", "HOLDING", "FINAL APPROACH FAR"), what comes next, a progress bar, the distance and time left, and how long the fuel lasts. The top line shows what the autopilot is doing right now, then height above the ground (RA) and speed, see *The mode line*.
  - **HOLD HERE** circles just ahead (between mountains: at the nearest place with room for the circle, also in PRO with HOLD HERE). A new destination chosen while you hold is kept until you tap EXIT HOLD; if the plane itself is circling and asks WHERE TO, it leaves at once. **EXIT HOLD** finishes the lap and flies on (up to 3 minutes); before the circle has begun it cancels it at once. **KEEP HOLDING** takes EXIT HOLD back.
  - **DIVERT** sends the plane somewhere else. One tap on the airport is enough, and the stops of the old trip are removed.
  - **RWY** beside an airport (on DIVERT and on DESTINATION?) lists all its runways, each direction by itself, with length and flight time. Tap the one it shall land on. *BEST* marks the one the plane would take, red means it cannot land there and a tap says why. *BEST ONE* leaves the choice to the plane. Another runway of the airport it already flies to: the waypoints stay.
  - **LAND NEAREST** (tap twice) goes to the runway where the plane can be down soonest and safely (not always the closest one). The first tap shows the airport and the time.
  - **MANUAL** (tap twice) hands you the controls: **S** nose up, **W** nose down, **A/D** bank left/right. Speed is held for you and the safety limits stay on. The button is then green and says **MANUAL ON**. Tap it once to give the plane back, and it carries on with the trip.
  - **The number between − and +** (SPEED, HDG, ALT) is a button, too: it opens a page with big steps, see *New buttons and pages*.
  - Line 2 also says when the plane begins to come down (`descent in 4 min`). The fuel line says how much is left after landing: `fuel 40 min, 28 to spare`. In orange, `fuel 9 min, needs 12` means it will not reach: pick a closer place.
- **While landing:** the only button is **GO AROUND** (tap twice). The plane climbs away and tries again.
- **If landing does not work:** after three failed tries the plane flies to another airport by itself. If there is none it can use, or not enough fuel to get there, it circles and asks you to pick a place.
- **After landing:** a card shows how soft the landing was (in m/s; under 2 is soft, 3 and more is hard), how far off the centre line, the trip, the fuel used, and whether the runway ahead is long enough to take off again. If it says "turn the plane round", do that first. **WHERE NEXT?** closes the card, **BACK TO ...** plans the flight home. The last 30 landings are kept in the file `/logbook.txt` on the computer.
- **LIVE panel** (under the map):
  - In flight: vertical speed (V/S), heading, engine %, bank, steam (control power), lava fuel, distance flown, flight time, air pressure (AIR) and target altitude (TGT).
  - On the ground also: position, burner supply, and each engine's tank, or length and top height of the last flight.
  - Other aircraft show CTRLS for steam, WEIGHT for lava, and FLIES (takeoff speed) for the burner.
- **Small map** (on the right of most tabs): the nose points up. Tap it to open the big one; its top row changes the zoom (2 to 40 km).
- **MAP:** the big map, see below.
- **MORE:**
  - SAVE WPT keeps the present position. Type a name first, or leave it empty for an automatic one.
  - NEW RUNWAY (on the ground) opens the runway form, see AIRPORTS below.
  - SAVED F-PLANS opens the list of saved trips, five on a page: tap one to load it (twice in flight, because the plane follows it at once).
  - LOGBOOK, MESSAGES, TAXI, EXTRAS and ADD-ONS: see *New buttons and pages* and *Add-ons*.
  - SYSTEMS: tones, tuning and the controls check.

### Flying without choosing a runway: circle a place, sweep an area

You do not need to know where you will land. On FLY (or FLY > CHANGE) tap **ANY PLACE**:

1. Choose where to: a saved waypoint, **TYPE X AND Z** and then **GO THERE**, or **RIGHT HERE** (where the plane is now).
2. Choose what it does there:
   - **ROUND IT:** a circle with the place in the middle. *Radius*, *Turns* and *Rounds* can be set; without a number of rounds it goes on until you choose something else. A circle tighter than the plane can turn is flown as tight as it can, and the page says so.
   - **AREA:** it flies over the whole area in parallel lanes, for example to map it or collect data. *Width* is across the lanes, *Length* along them, *Lane gap* is the distance between two lanes, *Lanes run* is their direction. The page shows how many lanes that makes and how long they take. **MAP** shows the area. At most 40 lanes; if the gap would need more, it is made wider. You can change *Altitude* at any time, also between two lanes: higher up the plane turns wider, so it plans the turns and the remaining lanes again. Lanes it has flown stay done.
   - **OVER IT:** the usual holding pattern over the place.
3. Tap **OK, NEXT: TAKE OFF**, then **TAKE OFF** twice.

In the air:

- After an area, or at the last waypoint of a trip without a runway, the plane circles and waits.
- You know the runway before takeoff after all? Tap **Runway: pick it later** on the FLY page; the circle or area stays in the plan.
- **DIVERT** chooses the runway whenever you are ready; it lands there by itself. **LAND NEAREST** takes the quickest safe one.
- **NEXT PLACE** (while it circles) sends it to another place. **STOP AREA** (two taps) leaves the lanes that are not flown yet.
- When it is told that the fuel gets low, it flies to a runway by itself and lands.
- Radius, direction and rounds can be changed while it circles. If a hill or a no-fly zone stands in the way of the new circle, it stays on the old one and says so. If a zone is added across the circle, it leaves the circle, holds where there is room and asks what to do.
- Changing the size, gap or direction of an area while it is flown starts that area again.
- Hills on the terrain map and no-fly zones are respected: it begins the circle from a free side, and a lane with something in the way is left out (`LANE 5 BLOCKED: NEXT ONE`).

Circles and areas also work on the way to a runway: FPLN > tap the waypoint > HOLD THERE: YES > the blue button below it. After the area, or after the set number of rounds, it flies on.

SAVE F-PLN keeps such a trip, too.

### The big map (MAP tab)

It shows the whole trip by itself: the plane (yellow), the leg it is flying (green), the rest (light blue), the way down to the runway (dashed), the way already flown (grey), runways, circles and all airports with names. Ground that is known to be high is dark red, very high ground dark blue. It turns bright red when the plane is not well above it.

- **Tap an airport:** FLY HERE makes a new trip to it (in flight it asks for a second tap), OVERFLY IT adds a stop there, LANDING opens the choices for the runway if it is the destination already.
- **Tap an empty place:** ADD WPT HERE. The stop goes where it makes the trip the least longer.
- **Tap a stop:** REMOVE WPT, or EDIT WPT for its height, speed and circling.
- **Move it:** drag it with the mouse in the computer's own window, or use the arrow keys. A monitor in the world knows only taps, so tap the small arrows at the edges there.
- **Centre a place:** tap it twice, or tap it and then **CENTER**.
- **FOLLOW** keeps the plane in the middle while it flies. **ALL** shows the whole trip again. The grey one of the two is on; both are blue when you moved the map yourself.
- **+** and **-** zoom. The mouse wheel does too, and keeps the place under the mouse where it is.
- **N / NOSE** turns the map: north up, or the nose of the plane up.
- The three lines below say what comes next and when, where it lands, and where you are.
- **The plane's icon** is a small yellow arrow that points where the nose points. To change it, tap the plane on the map and then **ICON**, or use MORE > EXTRAS > *Plane on map*: ARROW, BIG ARROW, PLANE (nose, wings and tail) or DOT (with a line ahead). It is remembered.
- Circles are drawn in their real size, areas as a frame. Lanes are drawn when the map is close enough to tell them apart.

### The screen on a monitor (touch display)

Put an **advanced (golden) monitor of 3x2 blocks or more** against any side of the computer. It then shows the same page as the computer's own window, and you touch the buttons instead of clicking them. No setting is needed. The window keeps working at the same time.

| Monitor (wide x high) | What it shows |
|---|---|
| 3x2 up to 5x5 | the whole screen, normal text |
| 6x3 or bigger | the same with text twice as big |
| 8x5 or bigger | text three times as big |
| smaller, or less than 2 high or 3 wide | the flight instruments (speed, height, autopilot), as big as they fit |
| left or right of the computer, too small for the page | the small instruments, as before |
| normal (grey) monitor of any size | the instruments; a grey monitor cannot be touched |

- **Two big monitors** show the same page, for pilot and co-pilot. A third one shows the instruments.
- **Important buttons** still need a second tap (TAP AGAIN). It does not matter on which display.
- **Typing:** touch a field (a name, X, Z) and keys come up on the right, over the map. NEXT FIELD goes on, CLOSE KEYS brings the map back. As soon as someone types on the real keyboard or clicks in the window, the keys go away. PRO mode has no touch keys: type on the computer.
- **You can build on it in flight:** break the monitor, put it back or make it bigger. The autopilot flies on, and after about a second the page is there again.
- **Monitors joined by wired modem** are touch displays too, but only if you said yes in setup (*A big monitor hangs on a cable. Use it?*), because anybody who touches such a display can steer. Think of the cabin before you say yes.
- **Monitors that only the peripheral router reaches** show the flight instruments, up to four of them. They cannot be touched: the router passes on the picture, but no taps. Setup asks *Show the instruments there?* For a touch screen, let the monitor touch the computer, or join both by wired modem. The plane looks for these monitors again every 10 seconds.

**With a normal (grey) computer:** its window takes no clicks, and it says so in the message row. It flies all the same. Use a touch display, or the keyboard: the arrows left and right go from button to button (the marks show which one), Enter taps it. PRO mode needs clicks and stays off there.

## What the message row says

The row above the bottom buttons speaks plain words. **White on red** is a danger and stays as long as the cause lasts. **Orange** is a warning (15 seconds) or the answer to your last tap. **Light blue** is only news. On FLY, a red line starting with `!` near the top repeats what is still wrong. PRO mode shows short codes instead.

| Red message | What to do |
|---|---|
| ENGINE 1 STOPPED: LAND SOON | Tap LAND NEAREST twice. |
| THE RUDDER IS TOO WEAK: LANDING STRAIGHT AHEAD | Nothing. With the engine out it could stay up, but not keep level or get any nearer to the runway for 6 minutes. It lands while it still can. A bigger rudder, or engines closer to the middle, help. |
| TOO WEAK TO STAY UP: LANDING STRAIGHT AHEAD · ALL ENGINES STOPPED · NO ENGINES: COMING DOWN STRAIGHT AHEAD | Nothing; the computer lands as softly as it can. See *If an engine stops*. |
| PULL UP: TOO LOW · TOO LOW: THE AUTOPILOT TOOK OVER · TERRAIN AHEAD: PULLING UP · TERRAIN TOO HIGH: TURNING BACK | Keep your hands off the keys. |
| TERRAIN TOO HIGH: HOLDING. PICK ANOTHER WAY | DIVERT, or add stops that lead round it. |
| THE CONTROLS HAVE NO POWER | The plane cannot steer. Get the steam (or power) back, for example by filling the burner. |
| FUEL LOW: LANDING AT ... | Nothing, it goes there by itself. |
| FUEL FOR ONLY 4 MINUTES: LAND SOON | Tap LAND NEAREST twice, unless you are almost there. |
| NO-FLY ZONE AHEAD: TURNING AWAY · PEAK OR ZONE AHEAD: TURNING AWAY · IN NO-FLY ZONE ...: TAKING THE SHORTEST WAY OUT | Nothing, it does that by itself. See *No-fly zones*. |
| THE ENGINES GET WEAKER: LANDING AT ... | Nothing, it goes to the nearest runway. See *If an engine stops, and fuel*. |

| Orange message | What to do |
|---|---|
| THE FUEL MAY NOT REACH ... | Pick a closer place, or LAND NEAREST. |
| THE FUEL PROGRAM IS SILENT: ASSUMING ENOUGH FUEL | Your fuel program stopped reporting. Look at the tanks yourself. |
| FUEL PROGRAM FAILED: LINE 3: ... · FUEL REPORT NOT UNDERSTOOD: ... | Repair `/pp_fuel.lua`, see *Fuel reports from other programs*. After five failures it is left alone until the next start. |
| ENGINE 1 HAS NO FUEL · THE CONTROLS HAVE NO POWER: CANNOT GO | Before takeoff: fill up, or wait until LIVE shows STEAM OK. |
| TAKEOFF REJECTED: ... | See *Messages when a takeoff is stopped*. |
| YOU STOPPED THE TAKEOFF | Nothing. When it stands still, tap TAKE OFF twice to try again; turn round first if the runway ahead is too short. |
| TOO LATE TO STOP: IT TAKES OFF | Nothing. Let it climb, then LAND NEAREST if something is wrong. |
| THE COMPUTER RESTARTED: LANDING GOES ON | Nothing. It was close to the runway and lands as planned. |
| (airport) IS TOO SHORT FOR THIS PLANE (1200 m, NEEDS 1270 m): PICK ANOTHER | Shown soon after takeoff, when the hills before that runway turn out to need a steeper, longer landing. Tap DIVERT and choose another airport. If you do nothing, it flies there, checks again and goes to the nearest one that fits. |
| THAT RUNWAY IS TOO SHORT: GOING TO ... | Nothing. It measured on the way that it could not stop there, and flies to the nearest one that fits. |
| THIS RUNWAY IS TOO SHORT: HOLDING, PICK ANOTHER | No other saved runway fits. Tap DIVERT and choose one, or save a longer runway. |
| NOT NOW: LANDING STRAIGHT AHEAD | The engines are too weak to stay up. It lands ahead; nothing can be changed any more. |
| UNSTABLE APPROACH: GOING AROUND · FLOATED TOO FAR: GOING AROUND | Nothing, it comes round again. |
| TOO FAST TO LAND: GOING AROUND · TOO HIGH TO LAND: GOING AROUND | Nothing, it comes round again. High up in thin air a fast plane cannot slow down on the short way to the runway. If it keeps happening, put the terrain map on the plane: over land it knows, the plane may come down earlier. After three tries it goes to another runway. |
| TERRAIN AHEAD: TURNING AWAY | Nothing. A peak on the map was close ahead and there was no way round it: the plane turns tightly to the free side, stays on that heading and flies on by itself as soon as it has a clear way (CLEAR OF THE PEAKS: GOING ON). If it finds none within 2 minutes it circles and asks where to go. |
| 3 TRIES AT ... FAILED | GOING TO ...: nothing. HOLDING: tap DIVERT. |
| ALTITUDE SET BY HAND: TAP AUTO AT ALT TO LAND | To land after all, tap AUTO at ALT and at HDG, so that both are green. |
| THIS RUNWAY IS TOO SHORT FOR THIS PLANE | GO AROUND, then DIVERT. |
| END OF THE FLIGHT PLAN · NO RUNWAY ...: PICK A DESTINATION | Tap DIVERT. |
| TOO SLOW ... · STALL PROTECTION: LOWERING THE NOSE · OVERSPEED: THRUST REDUCED · ... CORRECTED | Nothing, it is dealt with. |
| HOLD DONE: TAP DIVERT TO LAND SOMEWHERE · AREA FLOWN: TAP DIVERT TO LAND SOMEWHERE | The rounds or lanes are finished and no runway was chosen. It circles until you do. |
| NO ROOM FOR THAT CIRCLE: HOLDS HERE. OTHER RADIUS OR DIVERT · SOMETHING STANDS THERE: STAYS ON THE OLD CIRCLE | A hill or a no-fly zone is in the way of the circle you chose. Take another radius or place. |
| NO TYPEWRITER OR JOYSTICK: NOBODY COULD STEER THE PLANE | MANUAL needs one of them in the plane. Without it the autopilot keeps flying. |
| PULL UP: TOO LOW · HILL AHEAD | You fly by hand and come close to the ground. It is only a warning, you steer. |
| TOO LOW: PULLING UP. TO LAND THERE: LAND HERE | The same with **Pull up** switched on: now it steers away. |
| TOO SLOW: FULL THRUST · YOUR THRUST AGAIN | You fly by hand with your own thrust and got too slow. It gives full thrust until you are fast enough. |
| JOYSTICK LOST | Its signals no longer arrive. The plane flies on as it was. Use the keys, or tap MANUAL ON to give the plane to the autopilot. |
| THE COMPUTER RESTARTED: FLYING ON TO ... / HOLDING ON | Nothing, it goes on with what it was doing. |
| HOLDING HEADING: PICK A DESTINATION | After a restart it does not know a trip to go on with. Tap DIVERT. |
| THE COMPUTER RESTARTED: ROLLING TO A STOP / TAKEOFF REJECTED: THE COMPUTER RESTARTED | It stops on the runway. Then start again (turn round first if there is not enough runway left). |
| FILE DAMAGED: OLDER COPY USED (...) / ... LOST | The power went while something was saved. Check what is named there (for SAVED RUNWAYS: the AIRPORTS page) before you fly. |
| LONGER LANDING (or TAKEOFF) THAN LEARNED: SWITCH LEARNING ON | Learning is off, and the plane needed at least a quarter more runway than it had learned. Once can be the wind. If it comes again, tap PLANE > LEARNING OFF. |
| THE WINGS LIFT DIFFERENTLY NOW: MEASURED AGAIN | The wings carry clearly more or less than learned (at least 15 %), as after a rebuild. The plane has already corrected it. If you rebuilt it, read it into the desktop program again. |
| THE AIR SETTING DOES NOT FIT THIS WORLD | PLANE > AIR CURVES, choose one that says *fits*. |
| AIR CURVE ... CANNOT BE READ: USING DEFAULT | The file of that curve is damaged. Import it again. |
| THE PROPELLERS LOOK TOO WEAK: MORE SAILS, OR LESS WEIGHT · THE SPEED CONTROL OF PROPELLER 1 IS NOT THERE | Repair that before you fly. See *Planes with propellers*. |
| THE THRUST LEVER DOES NOT MOVE | Use the buttons instead. |
| COMPUTER PROBLEM: SEE MORE > MESSAGES | Something in the program went wrong. The full text is under MORE > MESSAGES: pass it on to whoever looks after the program. |

## Main screen (Easy mode)

Row 2 has tabs: **FLY**, **MAP**, **FPLN** (flight plan), **AIRPORTS**, **PERF** (speeds, angles, approaches), **PLANE**, **MORE**.

- **FLY** in the air shows the autopilot panel. Three rows: SPEED, HDG, ALT. The green AUTO button means the
  computer decides. The two buttons left of it set your own value (speed in steps of 5, or 2 on slow planes, heading in
  steps of 10 degrees, height in steps of 10 m); the number turns yellow. Tap AUTO to hand it back. While you set the
  heading, the trip waits. The panel hides while circling, landing or flying by hand.
- **SEARCH** stands above every list with more than one entry (destination, DIVERT, AIRPORTS, waypoints, SAVED F-PLANS, the next landing,
  NO-FLY ZONES). It finds a part of a name; names that begin with it come first. Tap it for the keys, or just type on the computer. The red X
  shows everything again, and so does leaving the page.
- **FPLN** lists the stops of the trip. Each row has up, down and X (remove, one tap). **Tap the name of a stop** for more
  choices: DIRECT TO (two taps, in flight) goes straight there and skips the stops before it; HOLD THERE: YES makes
  the plane circle over that stop until you tap EXIT HOLD. *Altitude* sets the height it should have at that stop, for example to be high enough before a mountain; AS CRUISE takes it back. The blue button under it says how strictly: AT THIS ALTITUDE, AT OR ABOVE THIS or AT OR BELOW THIS. It levels off softly, so allow about 6 m. After a height below the cruise height (exact, or not higher) the plane stays that low for the rest of the flight. Heights it would not fly anyway cannot be set: it keeps 80 m above the airport it is going to. *Speed to it* sets the speed on the way to that stop; AUTO takes it back. High up, thin air may need more speed than you set; then it flies faster. Stops already behind the plane say `done`. + WAYPOINT picks a saved spot
  (X there deletes the spot, two taps), CLEAR WPTS (two taps) removes all stops, SAVE F-PLN keeps the trip under the
  name of its destination, for example `FAR 1`; load it with MORE > SAVED F-PLANS (X there
  deletes a trip, two taps). Changes apply at once, also in flight.
- **AIRPORTS** lists the airports with runway length: green is fine, yellow is short (firm landing), red cannot be used and
  says why. Tap one to fly there (in flight: tap twice): the plane takes the runway it can be on soonest.
  OPEN shows all runways of the airport, each with both directions, for example 18L/36R. Tap one to fly to exactly that one, EDIT to change it, + RUNWAY to add one, DELETE ALL (two taps) to remove the airport. "only 36L" means that this plane can land there in that direction only.
  + NEW RUNWAY opens the form: name, START X/Z, END X/Z, Ground Y (HERE fills in the plane's position when on the ground).
  The name of an airport that exists adds the runway to it (SAVE twice). In the form of a saved runway, a new name renames the whole airport; the name of another airport moves this runway there.
  A name has up to 6 letters and digits. Tap a field and type; the first key replaces the old number. Standing on the runway you need only the Length: tap the number to type it. It shows the length and whether this plane can land and
  take off there before you save. You may look at other tabs meanwhile; BACK throws a new runway away.
- **PLANE** shows what this plane needs (landing, short-field landing and takeoff distance, learned from its own
  flights), the air (pressure at the plane, top height, gravity, which air curve is in use, see "Air curves" below) and the
  room under nose, tail and wing tips. *short field* is the distance for a short runway, with a firmer landing. FORGET (two taps) goes back to estimates and switches learning on. LEARNING ON / OFF: see "Learning on or off" below. FLIGHT DATA shows the exact numbers: position, heading and track, how far off the route and off the path it is, how far to the descent, flaps.
- **Arriving from the wrong side:** when the plane is sent to the approach from close to the airport, it now flies a
  base leg first instead of trying a turn that is too sharp.

### More about these screens
- **MAP: tap a place** to add a stop there. Zoom in first for a precise spot.
- **AIRPORTS > OPEN > EDIT > DELETE** (two taps) removes one runway with both its directions; **DELETE ALL** on the page before removes the airport. Not possible while flying there or during
  takeoff or landing.
- **Circle on the way down the final:** the circle is now placed on the runway's centreline, at least 2.5 km before the
  final approach fix, flown along the runway course. Leaving it means the plane is already lined up.
- **Joining the final from the side** (autopilot switched back on, a direct-to): the plane now steers onto the extended
  centreline instead of straight at the fix. If there is not enough room left it says TOO CLOSE TO INTERCEPT FINAL: FLYING A PATTERN
  and flies out to the start of the approach, which is quicker than a go-around.
- **PLANE: Tail clearance** (takeoff, landing) shows the smallest gap under the tail end during the last takeoff and landing, worked
  out from the plane's dimensions, attitude and height. Yellow under 0.8 m, red under 0.4 m.

### New buttons and pages

**Big steps (FLY, tap the number between − and +).** It shows the same thing as the panel, with fewer taps.
- *HDG*: eight directions, or 30 or 90 degrees to the left or right. LNAV (AUTO) goes back to the trip.
- *ALT*: 50 or 100 m up or down. LEVEL OFF levels off now.
- *SPEED*: 10 or 20 m/s more or less, SLOWEST, NORMAL, FASTEST.
- **Exact numbers:** tap the field at *or type it*, type the number (keys appear on the screen), then SET.
- *ALT* also has **V/S** (metres per second) and **FPA** (the angle of the path): how it gets to the new altitude. Below the lowest step it is automatic again.
- *SPEED* also has **THRUST BY HAND**: the plane keeps flying, but you set the thrust with − and + on the panel. AUTO gives it back. The protection against flying too slowly stays on.
- *HDG* also has **DIRECT TO FINAL** (two taps): skips all waypoints, flies to the final approach and lands. If there is no room to turn in, it flies out first. It is on the arrival page, too.
- The limits are the same as with − and +. AUTO gives the setting back to the computer.

**V/S (vertical speed; FLY, next to ALT).** Shows only while you set the height yourself. Each tap picks how fast the plane climbs or sinks: 1, 2, 3, 5, 8 m/s, then automatic again. Slow planes offer fewer steps. The plane keeps the rate until it is almost at the height you set, then levels off. AUTO at ALT forgets it. It is accurate to about half a metre per second.

**Arrival page.** Tap the line *LAND FAR rwy 36* on FPLN, or *Lands on runway 36* before takeoff.
- Tap the end of the runway you want to use. In flight this needs two taps. An end this plane cannot use says so.
- *Glideslope*: how steeply it comes down. Steeper keeps you higher above houses and hills for longer. Tap a yellow number to give it back to the computer. It is saved with the runway. APPROACH SETUP opens all settings of this approach, see *Speeds, angles and approaches*. Up to about 5 degrees, steeper needs a longer runway (about 160 m more at 4 degrees). From there on, an aircraft with a strong elevator rounds out late and firmly, and needs less again. The computer counts that in.
- On the final approach it is too late to change anything. Tap GO AROUND first, then choose the other end.
- **MISSED APPR** sets what the plane does after an aborted landing on this runway: turn LEFT or RIGHT (choose the side without hills), then NEW APPROACH AT ONCE, HOLD ONCE, THEN RETRY (tap again for up to 9 laps), or HOLD AND WAIT (until you tap EXIT HOLD). *Climbs to* is the altitude it climbs to first; automatic is the cruise altitude. ALL AUTO: right, and again at once. It is saved with the runway.

**Hold page.** Tap HOLD PATTERN while circling, or HOLD PATTERN on the page of a stop.
- *Turns*: LEFT or RIGHT. A plane that is already circling changes over when it has finished the present round.
- *Size*: SMALL is nearly round. MID and BIG add straight pieces of 1 and 2 minutes on each side; the bends stay the same.
- *Leg*: the straight pieces exactly, a quarter of a minute to 5 minutes.
- *Rounds*: how many rounds before it flies on by itself. `-` means until you tap EXIT HOLD.
- *Height* (while circling) or *Hold alt* (at a stop): the altitude of the hold. Tap the yellow number at a stop for automatic.
- *Passes it* (at a stop): the direction in which it flies over the stop on every round, in steps of 10 degrees. This turns the whole circle, for example away from a mountain. AUTO: the direction it arrives from.

**A place by its numbers.** FPLN > + WAYPOINT > TYPE X AND Z. Tap a field and type; Enter goes to the next one. The page shows how far away the place is. ADD AS WPT saves it and adds it to the trip, ONLY SAVE IT just saves it.

**Keep a waypoint of the trip:** tap its name on FPLN, then SAVE THIS WPT, and give it a name.

**Name a flight plan:** MORE > SAVED F-PLANS > SAVE WITH A NAME (up to 9 letters and digits).

**MORE > LOGBOOK.** The last 30 landings, newest first: how soft, how far, how long, how far off the centre line. The recorded flights behind them share the computer's storage: when it gets tight, older flight logs are overwritten, and settings always come before recordings. If there is no room even then, this page and MORE > MESSAGES say so, and only they: the main screens do not show it, and the plane flies as always. STORAGE FULL: NOT LOGGED means that new flights are not recorded, so there is no replay of them. STORAGE FULL: NOT SAVING means that new settings are lost at the next restart: delete files you do not need from the computer.

**Recording flights: off by default.** Flight recordings take storage, so the plane only makes them when you want it: tap *RECORD OFF* at the bottom of MORE > LOGBOOK (it then says *RECORD ON*). *DELETE* beside it (two taps) removes the recorded flights and shows how much storage they use. In PRO mode: `/flightlog on`, `/flightlog off`, `/flightlog delete`. When recording is on, the flights take up to four fifths of the free storage, but never more than about 400 KB. **Switch it on before a flight if you want its replay and debriefing in the desktop program, or want to be able to look up what happened after a crash.** The list of landings, your settings and everything the plane has learned are kept either way. The setting stays after a restart.

**MORE > MESSAGES.** The last 20 messages with their age (s, m, h), in case one was gone too quickly. A computer problem is shown with its full text. The list is empty again after a restart.

**MORE > TAXI** (on the ground; also on the card after a landing when the plane has to turn round). Rolls slowly, about 6 m/s, without lever or keys. ROLL needs two taps. LEFT, AHEAD and RIGHT steer; AHEAD holds the direction. **TURN ROUND** (from standing too, no ROLL first) turns to the opposite direction and stops: to the right, or to the left after LEFT. On a saved runway it then drives back onto the middle line and stops there, ready for the takeoff. On a long plane the main wheels help by steering the other way (only at walking pace on the ground, never in a takeoff or a landing). The first plane needs about 75 seconds and 150 m of room beside it for that, the time back to the middle line included. It stops by itself after 30 seconds; ROLL ON gives 30 more. STOP, BACK or the thrust lever end it. This plane has no brakes, so it rolls on for some metres. Look where you are going: it does not see houses. **MANUAL** (needs a typewriter or a joystick in the plane) lets you do it all: A and D steer, R and F or − and + set the thrust, SPACE brakes. There is no speed limit then: full thrust is a takeoff.

**TAXI after a landing or a rejected takeoff:** below 16 m/s the FLY page shows a **TAXI** button, so that the plane can leave the runway without stopping first. With a typewriter you steer by hand at once; set some thrust with +, or it soon stands. Without one it rolls on slowly, with LEFT, AHEAD and RIGHT. The landing is in the logbook as usual, only the length of its roll is not learned. A trip with further landings waits for you (NOT FLYING ON: YOU TAXI). Typed command: `taxi` (above that speed: TAXI: ONLY BELOW 16 M/S).

**MORE > EXTRAS.** Look for radars, forget the ground heights, save them or not (*SAVE OFF* / *SAVE ON*), *Override* (see [Override](#override-more--extras)), *Times* (real time or game time), *FUEL* (see [Fuel reports](#fuel-reports-from-other-programs)), *MONITORS* (blocks that cover a part of a monitor; in PRO mode `/screen top left 1`, `/screen top all`), the plane's icon on the map, the version, PRO MODE.

## HOLD HERE

The plane holds just ahead at its present height, but at least 80 m above the ground (it climbs first if needed).
EXIT HOLD leaves after the present lap and carries on with the leg it was flying. It does not work below 15 m or while
landing (GO AROUND first). The circle is about 5 to 7 km across, and a lap takes about 3 minutes.

## Several landings in one trip

The plane can land somewhere, wait half a minute and fly on to the next place by itself, for example to TEST, then HOME, then FAR.

- **Set it up:** pick the first place as usual. Then **FPLN → + THEN FLY ON TO → + ADD LANDING** and tap the next place. Up to five further landings. **X** removes one. FPLN and the page before TAKE OFF show the list: `then HOME, FAR`. You can change it in flight, too.
- **After each landing** the plane stands still and counts down from 30 seconds. The top line shows `TAKES OFF IN 27 s` on every page. **Stay on board, or stop it.**
  - **DON'T GO** (one tap): it stays until you tap TAKE OFF yourself. The rest of the trip is kept.
  - **WAIT 1 MIN MORE** adds a minute, as often as you like (up to ten minutes).
  - **GO NOW** (two taps) goes at once. In the first 25 seconds or so it may answer NOT YET: STILL CHECKING THE PLANE.
  - Using the screen in the last seconds gives you at least ten seconds more. While you type in a form, or in PRO mode, it does not count.
- **It does not go by itself if anything is not right.** It says `IT WAITS FOR YOU: ...`, and the page shows `Waits:` with the reason. When all is well again, tap TAKE OFF twice.

| It says | Why |
|---|---|
| HARD LANDING · LANDED FAR FROM THE MIDDLE · IT NEEDED MORE THAN ONE TRY · AN ENGINE STOPPED IN FLIGHT · THE TAKEOFF WAS STOPPED | Something was not normal. Look at the plane first. |
| RUNWAY AHEAD TOO SHORT · RUNWAY AHEAD IS NOT KNOWN | It cannot turn round by itself. Turn the plane, or save the runway with both ends (AIRPORTS > OPEN > EDIT). |
| THE HILL AHEAD IS TOO HIGH · NO TAKEOFF ALLOWED THIS WAY · MOUNTAINS TOO HIGH · CANNOT LAND AT ... | The way is not safe, or the next runway does not suit this plane. |
| FUEL IS LOW · FUEL MAY NOT REACH ... · ENGINE 1 HAS NO FUEL · THE CONTROLS HAVE NO POWER | Fill up, or wait for steam. |
| ... IS MISSING · PLANE WAS CHANGED | A part is gone. See the check line. |
| THRUST LEVER IS NOT AT ZERO · THE PLANE WAS MOVED · YOU TOUCHED THE CONTROLS | You are doing something with the plane, so it leaves the takeoff to you. |
| THE COMPUTER RESTARTED | After a restart it always asks first. The list is kept. |
| YOU CHOSE LAND NEAREST · LANDED AT ANOTHER PLACE | It is not where the trip was meant to stop. |

- **DIVERT** (or tapping another airport) starts a new trip: the further landings are removed, and it says so.
- **LAND NEAREST**, or going somewhere else by itself (fuel, three failed tries), keeps them, but it asks before flying on.
- **SAVE F-PLN** keeps the further landings; SAVED F-PLANS shows `lands 3x`. Stops to fly over belong to the first flight only; for the next one add them while it waits.
- How much runway the first plane needs: about 460 m to land, and to take off again about 530 m (800 m until it has flown its first short takeoff). A 1600 m runway is enough for both, straight ahead.

---

# Takeoff, speeds and landing

## The check before takeoff (ALL SYSTEMS OK)

After every good landing the computer notes which part stood where, and the plane's weight. While parked it looks at
them again every 10 seconds. The line at the bottom of the READY TO FLY screen says what it found:

| It says | What it means |
|---|---|
| ALL SYSTEMS OK | Every part is where it was on the last good flight, and the weight is the same. |
| SYSTEMS OK | Nothing is wrong, but there is no record yet. It is made by the first landing. |
| CHECKING ... | A part did not answer; it looks again. Wait about half a minute. |
| ENGINE 2 MISSING, 2 CONTROLS MISSING ... | Tap it for the list. Put the part back, or run `setup` if you moved it on purpose (park, open the computer, hold Ctrl+T until Protopilot has stopped, type `setup`). |
| PLANE WAS CHANGED | Other parts, or more than 3 % heavier or lighter. Tap it, do CONTROLS CHECK, or tap IT IS FINE (two taps). |
| ENGINE 2 NO FUEL | Fill it up. |

TAKE OFF then warns once; tap it again within 10 seconds to go anyway. Only a missing control surface always stops the takeoff.
A wire that was moved is not noticed: after changing the wiring, do the controls check below.

## Taking off from a runway

Standing on a saved runway, the takeoff follows the runway centreline. If the plane stands askew (up to 30 degrees), it
first rolls forward slowly and straightens out, then applies takeoff thrust.

**Staying on the centreline.** A rolling plane often pulls to one side. Protopilot finds out how strongly while it rolls, and holds against it with the nose wheel and the rudder together, during the takeoff and after the landing. It remembers the pull until the computer is restarted. On the test plane this brought the distance from the centreline at liftoff from 15 m down to 1.4 m. If your plane still wanders off, look whether a nose wheel is set up and turns the right way (the controls check tells you).

## Takeoff thrust

You choose under PERF > TAKEOFF, or on the PRO page FLIGHT PHASE (T/O THRUST):

- **FULL (TOGA)**, as delivered: always everything the engines have.
- **FLEX**: only as much thrust as this runway needs, as airliners do it. Never less than 60 %, the same limit as in real life. The page and the start screen show the
  value, for example "Thrust: FLEX 60 %". On the first plane it needs about 930 m of runway ahead; in the real game it left the ground after 632 m instead of 588 m.
- With FLEX chosen it still takes full thrust when the runway is too short or its length is unknown, a hill is ahead, the air is thin, an engine has stopped,
  the plane was changed, or it has never flown with full thrust. The page says why. Propeller planes always use full thrust.
- **During a FLEX takeoff** the button **TOGA** gives full thrust at once. The computer does the same by itself when the plane gains speed too slowly.

What happens on the roll is the same with both:

- Between 64 and 76 m/s the thrust is eased back to climb thrust (the amount the plane was tuned on, a third of the
  engines at the 3x setting), so the plane leaves the ground at its usual speed. The nose comes up faster than before.
- After liftoff it climbs out on climb thrust, then speed hold takes over. **Speed hold may use up to 100%** when it
  needs it (a steep climb, speed running low); normally it needs far less.
- **Short runway (less than about 930 m ahead):** the elevator goes up at once instead of slowly, and the plane leaves the ground
  after about 400 m instead of 650 m. In real life this is called a short-field takeoff. Once it has flown one, it accepts
  runways from about 530 m; before that, 800 m. This only counts for the weight it was flown with: heavier, it asks for 800 m again.
- The takeoff distance is learned from real full-thrust takeoffs; until one has been flown it is a cautious estimate.
  PLANE shows "Takeoff dist"; the runway form says "Takeoff: OK" or "Takeoff: NO".
- Pulling the lever well below where the computer has it, before the nose comes up, still rejects the takeoff.

## Messages when a takeoff is stopped

All begin with TAKEOFF REJECTED (`... WITH THE LEVER` if you pulled the lever back):

- `THE NOSE DID NOT COME UP`: the elevator has been at its stop and the nose is still down. The elevators are not working, or the plane is too heavy in front.
- `THE PLANE DID NOT LIFT OFF`: the roll is 2.5 times longer than this plane ever needed. If it leaves the ground after all,
  it flies on (`IT LIFTED OFF AFTER ALL`): in the air, going on is safer than stopping.
- `ENGINE 1 GIVES NO THRUST`: check that engine and its fuel.

These say directly what to do:

- `THE RUNWAY WAS ENDING: NEEDS A LONGER ONE`: there was only just room left to stop.
- `TOO WEAK TO FLY: MORE ENGINES, OR LESS WEIGHT`: it stopped getting faster before it could fly.
- `NOSE STAYS DOWN: NEEDS MORE THRUST OR ELEVATOR`: fast enough, but the elevator cannot lift the nose.
- `TAIL COMES UP: BIGGER ELEVATOR, OR A NOSE WHEEL`: the plane stands on a tail wheel, and its elevator is too weak to hold the tail down while the wheels drag. Put the tail wheel under the nose and the main wheels about 2 blocks behind the balance point, all legs equally long. Moving the main wheels further forward does not help. The desktop program works out the number of blocks. A bigger elevator helps too.
- `TAIL CAME UP: ONCE MORE, AT FULL POWER`: on this plane the drag of the wheels lifts the tail before the wings carry it. The autopilot has stopped safely and tries once more by itself, with full power and full up elevator, so that it is through that speed range in one or two seconds. It watches the nose and stops again if it comes down too far. Once a plane has flown like that, it does so on every takeoff.
- `TAIL CAME UP: TAXI BACK AND TAKE OFF AGAIN`: the same, but there is less than 500 m of runway left. Turn round, go back to the start and press **TAKE OFF** again. If it stops a second time, the plane needs a rebuild: a nose wheel instead of the tail wheel, with the main wheels about 4 blocks further back, or a much bigger elevator.
- `A CONTROL SEEMS REVERSED`: it answered the wrong way. Look at it on the page [CONTROLS](#controls-that-go-the-wrong-way) before you take off again.
- `TAIL CAME UP: ELEVATOR REVERSED, TAKE OFF AGAIN`: only with auto-fix on. The computer now tries the elevator the other way round. If the tail comes up once more, it was not that: see the line above.
- `AIR TOO THIN UP HERE: TRY FROM A LOWER RUNWAY`: the same aircraft may well fly from lower ground.
- `THIN AIR: NEEDS A LONGER OR A LOWER RUNWAY`: it was still getting faster when the runway ended. High up it needs more speed, so more runway.
- `TAIL COMES UP: LOWER RUNWAY OR BIGGER ELEVATOR`: like *TAIL COMES UP* above, but thin air is part of the cause.

**An elevator connected the wrong way round:** the computer does not turn it round by itself unless auto-fix is on (see [CONTROLS](#controls-that-go-the-wrong-way)). With auto-fix on, it tries the elevator the other way for about half a second when the nose does not follow on the first takeoff, and keeps what works. That stays after a restart.

`THE NOSE DIRECTION WAS READ WRONG: CORRECTED`: the plane lies differently in its physics body than assumed (after a
rebuild). The computer corrected it and stopped the takeoff; start again. Only the push of its own engines counts for
this: a plane that is towed, or rolls back down a slope, keeps its direction.

## Speeds, angles and approaches (PERF tab)

Light blue = the computer decides (AUTO), yellow = set by you, red = beyond the normal limits (only with [Override](#override-more--extras)). **Tap a yellow number to give it back to AUTO.** Everything can be changed on the ground and in flight, and is kept after a restart.

**TAKEOFF**

| Setting | What it does |
|---|---|
| VR | The speed at which the nose comes up. |
| V2 | The speed of the first climb. |
| Thrust | FULL or FLEX, see "Takeoff thrust". |
| JUST TAKE OFF | Two taps, no destination needed: climbs straight ahead to the cruise altitude and holds its heading there. Then pick a destination or steer on FLY. It removes the flight plan. |

You can normally leave VR and V2 on AUTO: on the first plane they hardly change the takeoff. They can be changed on the ground, and not before a new plane's first flight, because it finds them itself. The page also says how much runway the takeoff needs and how much is ahead.

**SPEEDS**

| Setting | What it does |
|---|---|
| Climb, Cruise, Descent | Speed in m/s for each part of the flight, in steps of 5. In thin air the plane may need more speed than you set; then it flies faster instead of stalling. There is also a top speed for each altitude (about 105 m/s at Y 160 on the first plane): above it the wings lift too much. The page then says `top speed at Y 160: 105`; higher up it can go faster. It still slows down by itself for turns that would not fit, holds and the approach. |
| Vapp | The usual speed on the final approach. Slower lands shorter but harder, faster needs more runway. Only a few m/s either way are safe (83 to 92 on the first plane, normally 88). |
| VMO (max) | The limit: the plane never cruises faster than this. It may also be set below the usual cruise speed, down to the slowest speed. |
| Bank limit | How steeply it turns, 15 to 30 degrees. Gentle turns need more room, so below 18 degrees the final starts further out. |
| Auto cruise | MAX CRUISE: as fast as the air and VMO allow. ECON: the normal, slower speed. Shown while Cruise is on AUTO. |

**VERTICAL**

| Setting | What it does |
|---|---|
| Cruise alt | Cruise altitude as the game's Y (F3), in steps of 10 m. |
| new trips | AUTO: the cruise altitude fits the distance. Tap it to use the present altitude for every new trip. Trips are still kept clear of the ground. |
| Climb FPA, Desc. FPA | How steeply it climbs (3 to 9 degrees) and descends (2 to 5 degrees). FPA = flight path angle. |
| Glideslope | The usual angle of the final approach, for every airport that is on AUTO. |
| Terrain line | The highest mountain on this server (Y). The plane stays 40 m above it, see *High land*. |

**APPROACH: every runway has its own.** NEXT goes through all saved runways. On AUTO the computer fits the approach to the airport:

- **Obstacle before the runway** (set under RULES): the glideslope gets as steep as needed to pass 15 m above it.
- **Short runway:** the approach speed goes down as far as needed, at most 6 %, and a steep standard glideslope gets flatter.
- **Hills or mountains around:** a steeper glideslope, 3 or 3.5 degrees.
- **High airport with thin air:** a faster approach and a longer final.

The grey line under the glideslope says why it is what it is. To set your own:

| Setting | What it does |
|---|---|
| G/S | Glideslope for this runway, 2 to 10 degrees (8 on aircraft other than the first one), in steps of 0.5 or 0.1. If an obstacle needs a steeper one, that wins. |
| Vapp | Approach speed for this runway. Slopes above 4 degrees allow less slowing down. |
| Max arrival | Speed limit for the last 15 km before this airport. |
| Final from | How high above the runway the final approach starts. |
| Pattern | STRAIGHT-IN, over a LEFT or RIGHT traffic pattern, or CURVED FROM the left or right, see *Curved approaches*. |

**TOUCHDOWN + FINAL** opens the finer settings of the same runway:

| Setting | What it does |
|---|---|
| Aim point | Where on the runway it touches down, 150 to 400 m behind the start. AUTO: 170 m on runways under 800 m, 250 m under 1200 m, 300 m under 2400 m, 400 m on longer ones, like the aiming marks on real runways. On a runway that is too short for that it lands as early as it can. |
| Threshold | How high it crosses the start of the runway (TCH). Higher means it lands further along. |
| Final leg | How long it flies straight towards the runway. Automatic is on the long side: an agile aircraft can do with much less, down to about 1 km. |
| Pattern | How far beside the runway the traffic pattern lies. |

The last line shows how much runway the landing needs. On the final approach it is too late for changes: tap GO AROUND first. The same page opens with APPROACH SETUP from the arrival page and from RULES.

ALL AUTO (top right, two taps) resets speeds (VR and V2 too), angles, bank and the standard glideslope. What you set for single airports, the cruise altitude and the terrain stay.

**SYSTEMS** has the warning tones and *Engines: CHECK* (see below). In flight also LEVEL OFF (stop climbing or sinking now), TUNE (two taps; rocks the plane for 30 seconds to learn its controls) and ENG. DRILL (practice: one engine off for 15 seconds, it comes back by itself). *Flaps* sets the wing flaps by hand in flight; for the landing they are automatic again. On the ground it has CONTROLS CHECK (two taps), which rolls about 600 m straight ahead.

## Fastest cruise altitude (PERF > VERTICAL > Fastest at)

Thin air makes this plane faster: at Y 150 it can do about 104 m/s, at Y 340 130 m/s. **Fastest at** shows the altitude where it flies fastest and the speed there. One tap takes it and switches the cruise speed to MAX CRUISE. The message says how much time that saves on this trip.

- It is the *lowest* altitude that reaches the top speed (VMO): climbing higher gains almost nothing. Raise VMO on the SPEEDS page and the suggestion moves up (VMO 170: about Y 570).
- On short trips it only suggests what climb and descent leave room for. Under about 20 km a higher cruise saves nothing, so it stays low.
- It never suggests an altitude below the highest terrain you entered.
- PRO mode: PROG shows it as OPT next to CRZ. Type OPT and press the CRZ key to take it.

## Runways with two ends (length-aware landings and takeoffs)

Save a runway from its two end points and the computer knows its length in both directions.

**Several runways at one airport.** Any number, side by side or crossing. Runways with the same number get letters from left to right as the pilot sees them: 36L 36R, or 36L 36C 36R. From four on, some take the number next to it that is still free: 35L 35R 36L 36R. The letters are worked out anew whenever a runway is added or deleted; the destination, saved routes and rules go along, also in flight. Saved again at the same place (less than 20 m beside it, nearly the same direction), a runway is replaced; further to the side it is a second one. For the radio link two runways less than 60 m apart count as one: nobody takes off or lands there while the other is in use.

- **PRO:** DATA > RUNWAYS, type `APT/X1/Z1/X2/Z2` (optionally `/ELEV`) and press the left key of the bottom row.
  The list shows each runway's length. Typing only `APT` still saves a one-point runway at the plane's position (no length).
- **Raw commands:** `/RWY START APT` at one end and `/RWY END` at the other, or
  `/RWY LEN APT/NN 600` to give an existing runway a length.
- **Landing:** if a normal landing does not fit, the computer flies a short-field landing: it aims at the threshold,
  touches down more firmly and brakes fully as soon as the nose is down ("APPR: SHORT FIELD LDG"). If it floats too far
  it goes around. Easy mode refuses to pick a runway shorter than the plane's short-field distance.
- **Takeoff:** on a runway with a known length the takeoff is refused once if it is too short: `RUNWAY TOO SHORT:
  400 m, NEEDS 549`. The button then says **GO ANYWAY**; one more tap within 10 seconds takes off all the same.
- **Per plane:** the distances come from this plane's own last landings and takeoffs (file `/lperf.txt`).
  Before its first takeoff nobody knows how far a new aircraft needs. From 300 m of runway on it simply tries, and stops by itself in time if
  the runway is not enough (THE RUNWAY WAS ENDING: NEEDS A LONGER ONE). After the first flight it knows its own numbers, with extra room until it has done three.
- **Stop or go:** like an airliner's V1. If something is wrong early in the takeoff roll it stops. Once it is too fast to stop
  before the end, it goes on, but only if the way it gains speed says that it lifts off in time (other aircraft than the first one).

## Runway rules (AIRPORTS > OPEN > EDIT > RULES)

Rules count for one landing direction. The button at the top switches to the other one.

- **APPROACH** (blue): opens glideslope, speeds and pattern for this runway, see *Speeds, angles and approaches*.
- **Hill before / its height:** a hill (or tower) this far in front of the runway and this high. Measure to the side of the hilltop nearest to the runway, because the plane is lowest there; the height is above the runway. The plane comes in steeper, and touches down further along the runway if that is not enough. If it cannot work, the page says so. Taking off towards that hill, it warns you or climbs out steeply.
- **LANDING OK / NO LANDING, TAKEOFF OK / NO TAKEOFF:** for one-way airports. Tap to change.
- **CLEAR RULES** (two taps) removes them all at once, also the hill you gave there.

## No wheel brakes

The computer does not use the wheel brakes on this plane. After touchdown it cuts the thrust and the plane coasts to a
stop on its own rolling drag: about 290 m from a normal landing. Parked, the brakes stay off as well. The brake key in
manual taxi still works. Landing distances and the "runway too short" warnings are worked out for coasting.
(To bring braking back: `wheelBrakes = true` in the configuration at the top of `fms.lua`.)

## Thrust lever

**Where it may stand:** at the computer or anywhere on the aircraft. **Keep it away from the wheels.** The lever gives off redstone, also through the block it stands on, and a wheel brakes on redstone. On a real jet the nose wheel was right under that block: the more thrust, the harder it braked, and the jet got no faster than 44 m/s. Glass under the lever stops that. The desktop program warns when a lever brakes a wheel.

The lever in the cockpit shows what the computer is doing with the thrust, and you can take over with it:

- **Parked:** push it forward to taxi. Pull it back to zero and the plane parks itself once it has stopped.
- **Takeoff roll:** pull it back to idle (below a third) before the nose lifts to reject the takeoff.
- **In the air:** move it and you have the thrust (MANUAL THRUST: AUTO AT SPEED = AUTOTHRUST). The SPEED row on FLY becomes a THRUST row;
  minus and plus nudge it by one notch, AUTO hands it back and the speed settles gradually. A lever left forward cannot
  run the plane away: above the top speed the thrust fades out (OVERSPEED: THRUST REDUCED) and the lever moves back. If the speed drops close to the takeoff safety speed with
  the autopilot on, the computer takes the thrust back by itself.
- **On approach:** push it fully forward for a go-around.

A move counts only when the lever really moves to somewhere the computer did not send it. After your move the computer
leaves the lever alone for 3 seconds. A lever that never follows the computer is reported (THE THRUST LEVER DOES NOT MOVE)
and from then on only read.

---

# Hills and no-fly zones

## High land (hills and mountains)
Many worlds have hills and mountains, and Protopilot cannot see them without help. These things keep it clear of the ground:

- **Terrain line.** Tell the plane once how high the highest mountain on your server is: **PERF > VERTICAL > Terrain line**, then tap a number (100 to 500), or FLAT. With - and + you change it by 10, or type any number. The start screen asks for it too: FLAT, HILLS (100 m above the sea), MOUNTAINS (Y 319, the top of a normal world), or SET for your own number. It is saved.
- **MSA** (minimum safe altitude) is the terrain line + 40. With the line at 350 the MSA is Y 390 and the plane cruises at Y 400 or higher, even if you typed a lower cruise altitude or a stop has a lower one. It goes below the MSA only to take off, on the final approach, to land and to climb away from a missed landing.
- **Climbing first.** If the mountains are so high that the plane cannot reach the MSA close to the airport, it circles up over the airport first: "CIRCLING UP TO MSA 540 BEFORE IT LEAVES". EXIT HOLD sends it on its way at the end of the lap.
- **You decide.** If you select a lower altitude yourself, it flies there, but warns you. While you are below the MSA away from an airport, the screen shows **BELOW MSA 390** in orange. AUTO at ALT brings it back up.
- **Too high for this air.** If the air is too thin to fly at the MSA, it says so, and again before takeoff. If you go anyway, the plane cannot clear the highest peaks: plan your stops around them.
- The line does not know what stands right next to a runway: answer *HILLS BEFORE IT?* and type hilltops as before. If the approach is clear, say so: after one landing there the plane then touches down nearer the start of the runway.
- Typed command: `terrain 350`, `terrain off`. PRO mode: PERF page, bottom left key.
- **Hills before the runway.** With HILLS or MOUNTAINS chosen, TAKE OFF asks once for every runway and landing direction: *HILLS BEFORE IT?* The screen says how far to look (the last 3 km, further in high mountains, because the final descent begins higher up there). Answer:
  - **NO, ALL LOW THERE**: it lands at its normal angle.
  - **Type the hilltops:** stand on each top, read X, Y and Z from F3, type them and tap SAVE THE TOP. Start next to the runway: a low hill 200 m before it matters more than a high one 2 km away. Type every hill in the way, the computer finds out which one decides. The plane comes in just steeply enough to pass 15 m above it, or says TOO HIGH: LAND FROM THE OTHER SIDE.
  - **OTHER SIDE**: lands on the same runway from the opposite direction.
  - **STRAIGHT IN / CURVED** (the button under the runway): comes in round a bend instead, from the left or the right. If the tops you typed are too high, tap **TOO HIGH: BEST WAY IN?** and the plane picks the way that works. Then type the hills along the bend too, or tap NO MORE HILLS.
  - **I DON'T KNOW**: it comes in as steeply as it can. That clears many hills but not all of them, so watch it and be ready to tap GO AROUND.

  After a landing there, the plane knows that way is free and does not ask again. You can add or change hilltops any time with **HILLTOP** on the runway's RULES page. Typed command: `hill LAKE/18 1200 151 -3400`, or `hill LAKE/18 no`.
- **Steep approaches.** The first plane comes down at up to 10°, other aircraft at up to 8°. Steeper clears a hill sooner. With a strong elevator and enough room to slow down first, the aircraft then rounds out late and firmly, so steeper also means a shorter landing behind that hill. In the simulator a small jet stopped 720 m behind the start of the runway at 8°, and 550 m at 12° (with Override). With a weak elevator, on a fast aircraft and on the first plane the round-out stays long and gentle: about 90 m more runway per degree. With a hill in the way the computer tries every slope up to the limit and takes the one that leaves the most runway. The needed length it shows counts from where it aims behind the hill.
- **Steep onto a short runway without a hill:** the slope then ends before the runway, so that the aircraft crosses the start low and touches down early.
- **It touches down on the aim point.** The last part before the touchdown (the flare) is flown along a curve that ends exactly there, on every glideslope, the way real autoland systems do it. In the simulator most landings, on slopes from 2.5 to 35 degrees, came within about 120 m of the aim point; before, they varied by more than 400 m. If a plane has less lift than its data say, it lands up to 200 m early. **The first landing may miss it by up to 200 m.** Every plane answers a little differently, so Protopilot remembers where the last three landings really touched down (separately for normal, steep and very steep slopes) and moves the glideslope by that much. Where hills stand before the runway, or nobody has said that none do, it does not come in lower for this, and touches down further along. With hills before the runway it touches down later, often 400 to 700 m in: the way in has to pass over them, and a steep way down needs a longer flare. The needed runway length includes that, and with a terrain map it lands as early as the hills allow.
- **Curved approaches.** The plane flies the bend as slowly as its wings safely carry it, because a slower plane turns tighter, and speeds up again for the touchdown. With an engine out it can bank less, so the bend is laid out wider. The last 1 to 2.5 km are always straight. A bend therefore goes round a tall peak from about 2.5 km before the runway on. It does not help with a hill right in front of the runway: land from the other side there, or build a longer runway. In thin air (high up, or in worlds with the normal Sable air) the bend gets much wider. Set it under PERF > APPROACH > Pattern (tap until it says CURVED FROM ...), and how far it turns (30° to 90°) under TOUCHDOWN + FINAL. With a map of the land, the whole curved way is checked for hills, not only the straight line. If the plane rolls out of the bend too late and has to go around, it rolls out earlier on the next try.
- **Runway height.** When you add a runway, the form has a field *Ground Y (F3)*: the Y you stand at on that runway. HERE fills it in. For a place you only type in, you have to give it, because a landing 12 m off in height is a crash.
- **Too high for this air.** If a runway or the highest peaks are too close to the greatest height the air allows, TAKE OFF first says so. Tapping it twice more flies anyway.
- **It remembers.** Every ground height it learns is kept for each 128 m square, and the plane stays 40 m above the highest ground known on the way. It forgets them when the computer restarts, because saving them takes storage (up to about 70 KB). To keep them for the next flights, switch on MORE > EXTRAS > *SAVE OFF* (it then says *SAVE ON*) or type `/ground on`. This is mainly useful for planes with a radar: without one, only the places where the plane was parked are known. Switching it off again deletes the file. **MORE > EXTRAS > FORGET THE GROUND** (two taps, on the ground) forgets them all.
- **Radar (optional).** Fit one or two *Radar Mk.1* blocks (Create: Avionics): one under the belly facing down, one in the nose facing forward. No wiring or setup is needed: the computer looks for them once by itself, and again with MORE > EXTRAS > LOOK FOR RADARS, while parked.
  - Belly radar: it knows the true height above the ground, climbs along with rising land and keeps about 50 m. Trees and houses are mostly ignored.
  - Nose radar: it sees 256 m ahead. Over land it does not know yet, the plane flies at normal speed instead of full speed, so that this is enough warning.
  - A mountain that is too high: it says MOUNTAIN TOO HIGH, turns back, and circles until you choose another way. If it gets over after all, it goes on by itself.

### Terrain map: let it know every hill
The easiest way to fly among mountains. The desktop program reads the ground heights from your saved world. **For a server it needs the mod [Distant Horizons](https://modrinth.com/mod/distanthorizons)** (2.1 or newer) on your PC, and reads the land that mod has already seen. It writes one small file, `heights.dat` (60 KB at most). It only reads your world and never changes it.

1. In the desktop program press **Map of the land**, choose your world or server, then **Make the map**. For your runways to be covered, drop the file `airports.txt` from the plane's computer on the page first. With a closed world, **Put it on the computer** does steps 1 and 2 for you: it asks first and makes a backup.
2. Drag `heights.dat` onto the screen of the plane's computer, as you did with the installer. It says TERRAIN MAP LOADED. If the file is damaged (TERRAIN MAP DAMAGED) or too big for the free storage (NO STORAGE LEFT FOR THE TERRAIN MAP), the map it had before stays.

If the map does not show all the land between your runways, the plane says THE MAP SHOWS ONLY A PART: HOW HIGH IS THE LAND? and still asks you for the terrain line. If you type a line that is lower than the ground on the map, it is raised at once (LINE RAISED).

The same page shows the hills before each of your runways, suggests a terrain line, and finds places for a new runway: type the length, **Find a place**, and it gives you both ends, the height and how much earth has to be moved.

From then on, without any typing:

- **Hills before a runway** are known. It no longer asks *HILLS BEFORE IT?* where the map covers the way in, picks the slope that clears them, or says that the hill is too high. If the other end of the runway is free, one tap on TAKE OFF offers it. A top you typed, or "NO", still counts more than the map.
- **The route goes round peaks** that are too high: ROUTE GOES ROUND THE PEAKS. The points RND1, RND2 ... on the way are the bends it added. If there is no way, it says so before the takeoff.
- **It keeps checking in flight.** Every three seconds the plane works out where the rest of the route will take it, with its real speed and bank, and also a little slower, because a turn costs speed and is then tighter. If a peak is in that path, it changes the route in time (ROUTE GOES ROUND THE PEAKS). If it finds no way at all, it circles where there is room and asks: NO WAY ROUND THE PEAKS: HOLDING. PICK ANOTHER RUNWAY. While it circles it keeps looking, and goes on by itself when it finds a way (FOUND A WAY ROUND THE PEAKS: GOING ON). If you press HOLD among mountains, it may first fly a little to the side, to a place where the whole circle is clear. If there is no such place near by, it stays on its way. It can only avoid hills that are on the map: land that nobody has seen yet counts as unknown. For a hold it takes land the map knows, if there is room.
- **No endless detours.** Sometimes a way shows up from far away and is gone again close by. After four failed attempts in more than four minutes, without getting nearer to the place, the plane stops trying, circles and asks WHERE TO. If nobody answers, it looks for another runway after about 2 to 3 minutes; that can also be the same runway from the other side.
- **Nobody answers?** If the plane circles and asks WHERE TO, it goes on looking for a way by itself. After 5 minutes without an answer it also looks for a clear way to your other runways, the nearest first, and goes there: NO WAY TO LAKE/04: GOING TO HOME/22. To go somewhere else, choose a destination at any time.
- **Last way out.** If a peak is close ahead and there is neither a way round nor room to circle, the plane turns away tightly (up to 35 degrees of bank) to the side that is free on the map: TERRAIN AHEAD: TURNING AWAY. It then flies straight on over clear land and looks for a new way from there.
- **Takeoff between hills.** It looks at the hills ahead and beside the runway: it climbs steeply with full thrust, goes straight on first, or turns to the free side. If the hill ahead is too high for that, it says so and names the other direction if that one is free: HILL AHEAD: TAKE OFF THE OTHER WAY, LAKE/18.
- **The descent.** On the last straight leg the plane may go lower than the terrain line, but it plans to stay 40 m above the ground the map shows there (in simulated flights the closest passes were 25 to 60 m). It comes down in two steps, as on a real approach chart: it stays at the height of the terrain line until it is lined up with the runway *and* has passed the high ground, then goes down to the height where the glideslope begins. If peaks stand under the last leg, the leg is made shorter, as far as the plane still has room to line up. If that is not enough, it says MOUNTAINS TOO HIGH FOR THIS AIR before the takeoff: believe it, and take another runway. When the map shows that the other end of the same runway can be reached safely, it names that one: PEAKS IN THE WAY: BETTER LAKE/36. The same warning comes when more than a small part of the way lies outside the map, because nobody knows the hills there: make a bigger map in that case. In thin air this matters: high up a plane must fly fast, and it needs the way down to slow down. If it still comes in too fast it goes around (TOO FAST) and tries a better way, or says LAKE/18 WANTS A SLOWER PLANE and lands elsewhere. The READY page shows the same before the takeoff (`! PEAKS IN THE WAY`) with the better runway end below it: one tap on *land on 04* takes it.
- **Going around between peaks.** With a map, the way of a go-around is checked too, including how fast the plane can climb. If peaks are in the way, it climbs straight on for longer, turns to the other side, or flies round them.
- **Turns.** High up a fast plane swings 1 to 5 km off the line in a turn. The whole route is flown in thought before the takeoff, with the turns this aircraft really makes; where one would come too close to a peak, a point is added. The time the aircraft needs to roll into and out of a bank counts, too: some big ones need 15 seconds.
- **Room to line up.** If the way round the peaks leaves too little straight way before the runway for this aircraft, the last leg begins further out, so that the first approach works.
- **If the terrain check itself fails** (TERRAIN CHECK HAS A FAULT), the autopilot flies on, but nothing looks out for peaks any more: watch them yourself and choose a way you know.
- **Too steep for this aircraft.** Heavy planes with a weak elevator begin the descent earlier. If one still cannot slow down on a steep final behind a hill, the runway is refused: HILL BEFORE LAKE/18 TOO HIGH.
- **A hill that nothing gets over.** If the map shows a hill before a runway that no way in passes, the plane does not fly there at all, neither from the ground nor when you choose it in flight: THE MAP SHOWS A HILL BEFORE LAKE/18: NOT FLOWN THERE. If the other end of the runway will do, the message names it (TRY LAKE/36). If the hill is gone in the world, make a new map, or type `hill LAKE/18 no`.
- **The terrain line** is set from the map if you have not given one, and raised if yours is lower than the highest peak on it.
- **The map page** shows the land in colours: green is a little higher than the runway, dark red is high, dark blue is very high, and bright red means that the plane is not safely above it. Tap a point to see its height (GND).

A place that is not on the map is treated as before: the terrain line and your own hilltops count there. After big changes to the land (a new tower, a mountain removed) make the map again.

**What it cannot do:** a steep wall much higher than the plane flies (300 m of rock in front of a plane at 80 m) comes up faster than any plane can climb or turn, even with both radars. Set the land height for worlds like that.

All heights on the screens are the game's Y, the same number as in F3.

## No-fly zones
Mark areas the plane must stay out of, for example around automatic anti-air turrets. It then flies round them by itself, like round a mountain: on the way, on the approach, and when it changes its destination.

**Draw one:** MAP tab, tap the place, then **NO-FLY ZONE**. The new zone is yellow until you save it.
- **SMALLER / BIGGER** change the radius. Tap the map again to move the centre.
- **CORNERS** makes it a polygon: tap the corner points one after another, in the order you would walk round it. UNDO takes the last one back. Three corners are the least, 40 the most. CIRCLE makes it round again. If its sides cross each other the zone would have holes, and the message says so.
- **HEIGHT** decides how far up it goes: ANY HEIGHT, or up to a Y. With a height the plane may also fly over it. Take the range of the turrets, and rather too much than too little.
- **SAVE**. The zone is red on the map. CANCEL throws your changes away. A zone may be up to 60 km wide.

**Change one:** tap it on the map: CHANGE IT, SWITCH OFF or DELETE (two taps). Or tap **ZONES** at the right edge for the list. ON / OFF there switches a zone off without deleting it. DRAW ON MAP starts a new one, TYPE NUMBERS is for a circle whose X, Z and radius you know.

What the plane does with them:
- **Before takeoff** it plans the way round. If the runway cannot be reached without crossing a zone, it takes the other landing direction or a curved approach. If nothing helps, it says so and stays on the ground; tapping TAKE OFF again flies through, for this flight only.
- **In flight** a zone you add is flown round from then on. If the plane is already inside one, it takes the shortest way out.
- **When you steer yourself** (HDG or by hand) it does not turn for you. It warns 30 seconds before the edge: *NO-FLY ZONE GUNS IN 30 SECONDS: TURN AWAY*.
- **In an emergency** (engine out, fuel nearly gone) reaching a runway counts more than a zone.
- **HOLD HERE** looks for a circle that stays clear.

Zones are known only where you draw them: the plane cannot see turrets. Helicopters, quadcopters, VTOLs and airships know them too: see "No-fly zones for hovering craft" below. To take the zones over, copy the file `zones.txt` from one aircraft's computer to the other (a floppy disk will do) and restart that computer.

At the keyboard: `zone GUNS 2000 -1500 900` (name, X, Z, radius), a height limit as fifth value, `zone BASE corner 2600 -800` for each corner, `zone BASE top 200` or `top any`, `zone GUNS off`, `zone GUNS del`, `zone` for the list.

## Override (MORE > EXTRAS)

Off by default. *Override* turns refusals into warnings. The button in EXTRAS opens its page. Tap the switch at the top twice to switch it on, once to switch it off.

**Choose what it may change.** The page has nine topics. *FREE* means Override may go beyond the limits there, *SAFE* means the normal limits stay, even with Override on. At first all are *FREE*. For everything except the bank, tap *Bank* so that it says *SAFE*. For one topic only, tap *ALL SAFE*, then that topic. A tap on *SAFE* also brings the values of that topic back inside their limits; the others stay as they are. Your choice is kept when you switch Override off and on again.

| Topic | What belongs to it |
|---|---|
| Runway refused | too short, landing not allowed, thin air, hill, no-fly zone |
| Takeoff refused | a control surface is missing, no control power |
| Speeds | climb, cruise, descent, selected speed, VMO, VR, V2, the speed limit of an arrival, flaps when too fast |
| Approach speed | Vapp |
| Bank | bank limit |
| Climb, descent | climb and descent angle, V/S, FPA |
| Altitude | selected altitude |
| Glideslope | glideslope |
| Final, touchdown | final leg, final from, aim point, threshold, pattern |

The button MANUAL FLIGHT on that page leads to the [protections while you fly by hand](#manual-flying-at-the-typewriter). They have switches of their own, and Override does not change them.

In PRO mode: `/override on`, `/override off`, `/override all` and `/override none` for all topics, or one topic with `/override bank off`. The names are `land`, `takeoff`, `speed`, `vapp`, `bank`, `climb`, `alt`, `gs` and `final`. `/override` alone says how it stands.

With it on, the first tap shows what can go wrong and ends with `AGAIN = GO`. The same tap again within 20 seconds does it. For the next 30 seconds further steps of the same value are not asked again. In PRO mode the message is `DANGEROUS. AGAIN = GO`: press CLR, then the same line key again.

| What | Normally | With override |
|---|---|---|
| Runway too short, landing not allowed, thin air, hill, no-fly zone | refused | lands there. It aims at the start of the runway and does not go around because the runway is ending |
| Speeds, VMO | from the slowest safe speed to VMO, VMO up to 250 | 3 to 400 m/s, also slower than the wings carry it |
| Vapp | about -6 % to +5 % | -40 % to +60 % |
| VR, V2 | 85 % to 125 % | 50 % to 200 % |
| Bank | up to 30 degrees | 3 to 60 degrees |
| Climb and descent angle | 3 to 9, 2 to 5 degrees | 0.5 to 30 degrees |
| V/S and FPA (page *SELECT ALTITUDE*, PRO: FCU) | up to the climb angle, or the descent angle + 3 degrees, at the present speed | up to 30 degrees: half the speed, so 50 m/s at 100 m/s |
| Glideslope | up to 8 or 10 degrees | 1 to 20 degrees |
| Aim point | up to 400 m | up to 2000 m |
| Final leg | about 1 km (longer if a hill, the terrain line or the plane needs more height) to 25 km | up to 60 km. Also shorter than the terrain line allows, and shorter than the plane needs with a bend or a very steep approach |
| Final from (height) | 40 to 250 m | 15 to 600 m, but not lower than a hill needs and not above the ceiling |
| Threshold (crossing height) | up to 15 m | up to 60 m |
| Pattern (width) | 1.5 to 6 km | 300 m to 20 km |
| Selected altitude | between the ground and the ceiling | lower, or above the ceiling as far as the wings carry it |
| Takeoff with a control surface missing or without control power | refused | goes |

What it does not switch off: the pull-up in front of the ground or a hill, and the stall protection that lowers the nose. So before a hill that is really in the way it may still pull up and go around.

**The safe range stays on the screen.** With Override on, every setting it may change shows in green what is safe: under the value (`safe 57-250`), or in its name where there is no room (`V/S 0.5-9.1`, `Bank 15-30`, `Final 2.8-25`). In PRO it stands beside the value. So you can go beyond the limit with one setting and keep the others inside theirs. The safe V/S depends on the speed and on whether the plane climbs or sinks, so it changes in flight. A very steep V/S levels off earlier than usual. If the engines or the height are not enough, the plane does not reach the V/S you chose.

**Red values** are outside the normal limits: only Override allows them. Yellow ones you set yourself inside the limits, cyan ones are automatic. A tap on a red or yellow value makes it automatic again.

**A short final leg** needs no Override. Straight in, the final is as short as you set it. From the side or from behind, the plane slows down and starts its turn as early as it needs to, so it is lined up in time: agile aircraft about 1 km before the runway, slow-rolling ones 1.5 km or more. If the final is shorter than the usual descent, the plane comes in lower than usual and says so: check for hills yourself, because it only knows the ones you told it about or that are in its terrain data. **With a terrain line set**, the plane stays above it until the final begins, so it comes down more steeply when you shorten the final (`STEEPER, 7.6°: STAYS ABOVE THE TERRAIN LINE`). With the line at 350 and a runway at sea level, most jets get down to about 2.8 km this way, heavy ones with slow controls to 3 to 4 km. A glideslope you set yourself is kept: clear it (tap the yellow number) if the final won't get shorter. For an even shorter final, turn on [Override](#override-more--extras) and tap twice: the plane then goes below the terrain line before the final (`UNDER THE TERRAIN LINE: MIND HILLS`). Do that only where you know the land is clear. Hills you told it about, and hills on its terrain map, still count with Override on. If it still misses, it goes around and tries again with the same length. With *after a miss: LONGER* (the button under *Final leg*, for all airports; or type `final longer`) the next try gets a final halfway to the automatic length, and the one after that the full automatic length. The next takeoff starts with your length again. It is off (*SAME*) by default: if the plane misses twice, it says *FINAL TOO SHORT?*, and you should set a longer final. Tested only in the simulator.

Switching it off brings every value back inside the normal limits, also those of single airports.

## The slowest speed

A speed you choose yourself can go down to where the nose stands about 11 degrees up. That counts what the engines carry with the nose up, as in the recordings of real flights: the airliner of the tests may go down to about 80 m/s at Y 150 in normal air, where it used to stop at about 105. On its own the plane still keeps a little faster than that. In turns, or with little thrust on the way down, it speeds up by itself before the nose gets too high. Higher up the air is thinner, so the slowest speed is higher there.

**Know the price:** at the slowest speed there is no speed left to trade for height. If an engine stops there, the plane drops before it is fast enough again: the airliner of the tests lost 70 blocks, and close to the ground it touched down at 7 to 8 m/s instead of 2 to 3. Fly that slowly only with some 150 blocks of air below you, and with fuel in every engine.

## Extended limits (PERF > VERTICAL > Limits)

Normally the autopilot flies like that of an airliner: gentle banks, glideslopes of 10 degrees at most. **Limits: EXTENDED** (two taps) raises the maximum it *may* use when hills leave no other way in. In easy land nothing changes. It stays on until you tap it again or tap ALL AUTO. On other aircraft than the first one it is not available yet.

| | NORMAL | EXTENDED |
|---|---|---|
| Glideslope | up to 10 degrees | up to about 32 degrees, with an early pull-up |
| Bank in a curved approach | 20 degrees | 33 degrees: the bend is about 40 % tighter |
| Bank limit you can set (PERF > SPEEDS) | 30 degrees | 45 degrees |
| Load when pulling up | about 1.2 g | up to about 2 g |

- **How a very steep approach works:** it brakes to about 75 m/s, tips over with the engines at idle, comes down the steep line and pulls up with full power well above the runway. From there it lands as usual (the Space Shuttle did it that way). For the steepest ones it first makes a short hop upwards: at the top it is slow, and a slow plane tips over in much less room.
- **Slow is the key.** At normal approach speed 26 degrees was the limit. Coming in slowly the same plane manages 32 (flown for real: 20, 26, 28, 30 and 34 degrees, each landed at the first try). 45 degrees would need a ceiling 100 blocks higher.
- **Steeper is not always better.** The pull-up and the flat part behind it are long. A very steep approach helps over a high wall far out; a low hill close to the runway is cleared better with 6 to 12 degrees. The computer tries them all and takes what fits.
- **The risk:** the way down takes about 20 seconds. If an engine stops, the dive is broken off at once and the plane lands ahead on the other engine. In the simulator (26 and 33 degrees) 6 of 10 of these landings were soft enough (about 3 m/s or less); at the worst moment, slow and just nosing over, it is still a crash (8 to 16 m/s). With both engines gone it is a crash.
- **By itself:** when a hill top you typed in blocks the normal way, it takes the gentlest steep angle that passes 30 m above it.
- **By hand:** tap + at *Glideslope* past 10 degrees: 12, 15, 20, 25 ...
- **How steep is possible** depends on the height under the ceiling: tipping over needs room, because the wings carry nearly the whole weight even with the nose level. If you ask for more than fits, it takes the steepest that does and says so.
- **It only goes down when it is lined up.** Not lined up when the steep part begins, or more than about 45 m off the path on the way down: it goes around at once, while it is still high, and tries again.
- **It needs the hill tops** (*HILLS BEFORE IT?*, or HILLTOP on the runway's RULES page). Where nobody has said what stands there, it does not come in this way.
- Runways of 2 km and more gain the most. On short ones with a wall right before them there is no room for the pull-up either.

---

# The aircraft

## Putting Protopilot into another aircraft

The files come from the desktop program on your PC (see *Set up another aircraft with the desktop program*). It also reads your aircraft and does nearly everything for you: then the setup in the game only looks for the parts, pushes the engines and moves the flaps (steps 1, 2, 4 and 5 below). The full setup described here asks about everything. It comes when you type `setup`, or tap LOOK MYSELF because the file does not fit the plane.

You need the mods Create Aeronautics, CC: Tweaked, **CC: Relative Routing** (it brings the two routers) and **CC: Sable** (it tells the computer height, position and attitude), on the server and on your PC. And these blocks: a computer (best an ADVANCED one: golden, takes clicks), a peripheral router and a redstone router, all three on the aircraft, both routers **touching the computer or joined to it by wired modem**, and both facing the same way; engines (thrusters), at least three wheels, and flaps on flap bearings with power. The computer and its routers can be anywhere on the aircraft. The routers reach 128 blocks in every direction; if a gigantic aircraft needs more, raise `maxRange` (flaps) and `peripheralMaxRange` (engines, wheels, sensors) in `config/ccrelativerouting-common.toml` on the server.

1. In the desktop program press **Get the file**, drag `protopilot.lua` onto the window of the new computer and type `protopilot`. (The files in the source folder `src` are too big for the game: it takes no more than 512 KB at once.) Park on flat ground with free space ahead.
2. A list shows what is still missing and what to do. It looks again every second, so just build on. When all is there, it goes on.
3. It looks for the parts, about half a minute, and draws your plane from above. **Count the parts.** Tap THAT IS ALL, or SOMETHING IS MISSING to search on.
4. Tap PUSH: the engines push for a moment, and it knows where the nose is.
5. It moves the flaps in three groups: NOSE UP, ROLL RIGHT, NOSE RIGHT. The drawing shows what you should see. Look from outside, then tap ALL RIGHT, ALL THE WRONG WAY, ONLY SOME ARE WRONG (it asks flap by flap) or NOTHING MOVED. **Look closely: a wrong answer here can crash the plane.** If it finds landing flaps, it asks about them too (FLAPS DOWN). Air brakes stay unused.
6. Compare the sizes and the name, tap LOOKS RIGHT. It saves and starts the autopilot by itself.
7. Stand at the start of your runway, looking along it. Tap SAVE RUNWAY, set its Length with − and +, and SAVE. Then ROUND TRIP FROM HERE, say how high the land is, and tap TAKE OFF twice. **Use the longest runway you have:** the plane does not know its flying speed yet and finds it by lifting off.

Every button also has a key, shown in brackets, for grey computers. If the setup is interrupted, restart the computer: engines and flaps go to zero and it begins again. To repeat it later, hold Ctrl+T until Protopilot has stopped, then type `setup`. `setup test` goes through everything without changing the saved plane.

If the nose stays down on the first takeoff, the elevator may be reversed: look at it on the page [CONTROLS](#controls-that-go-the-wrong-way).

On the first long straight stretch above 60 m the plane makes small movements for 30 seconds to measure how it answers. To repeat that: PERF > SYSTEMS > TUNE. After that it checks in every turn how quickly it really rolls and corrects the value by itself, so a measurement that went wrong does not stay. (Up to 3.5.10 it could stay, and the plane then swung from side to side on the approach.)

Engines on one side only do not work. Without a rudder it flies; without a typewriter it flies too, but nobody can take over by hand. Any number of engines, one or several steered wheels and any weight work. A big advanced monitor becomes a touch display. A throttle lever may touch the computer or stand anywhere else on the aircraft: then the peripheral router reads it. Not beside a wheel, and not on a full block that touches a wheel: its redstone brakes the wheel (see [Thrust lever](#thrust-lever)). Planes that park nose-high on a tail wheel are the least tested kind.

## Controls that go the wrong way

You do not need the whole setup for this. Park, then tap PERF > SYSTEMS > CONTROLS. The controls need power.

- **NOSE UP, ROLL RIGHT, NOSE RIGHT** move that group for 6 seconds. Look from outside: for NOSE UP the rear edge at the tail goes up, for ROLL RIGHT the rear edge of the right wing goes up and the left one down, for NOSE RIGHT the rear edge of the rudder goes to the right.
- **TURN ROUND** (two taps) reverses the group beside it and moves it again, so that you can check.
- **Only one of them** does the same for a single flap. The grey button goes to the next flap and moves it.
- **Nose** shows which way the computer thinks the nose points. If that is wrong, IT IS NOT turns it a quarter to the right.
- **AS IN SETUP** takes back every change since setup, also those the computer made by itself. The title says whether anything is different from setup.
- **NUMBERS** shows the sizes from setup: distance to the wing tip, tail end and nose tip, their heights when parked, and the direction of the nose wheel. Change one, tap SAVE twice, and the computer restarts. The old file stays as `aircraft.old`.
- **Auto-fix** is off. The computer then never turns a control round by itself. It says `A CONTROL SEEMS REVERSED` and stops the takeoff if it still can. **In the air it only warns: a reversed control will most likely crash the plane, so check the directions before the first flight.** Switched on, it swaps the control in flight, as versions up to 3.5.15 always did. That can save a plane, but it can also be wrong.

What the plane has learned, its runways and its speeds stay. `setup check` also asks for the directions again and forgets older corrections. In PRO mode: `controls`, `controls move roll`, `controls turn roll`, `controls flap 2 turn`, `controls nose`, `controls setup`, `controls set span 22`, `autofix on`.

## After rebuilding the plane: controls check

The computer finds the two routers by kind and looks for the wheels up to 4 blocks fore and aft of where they were. Anything moved further needs mapping again: run `setup` once more (park, hold Ctrl+T until Protopilot has stopped, type `setup`), or read the plane in again with the desktop program.

If the plane was taken apart and put back together, the control surfaces may answer the wrong way round, and that cannot
be seen while parked. The computer can measure it on the ground, once the plane has made its first flight:

1. Park with about 800 m of clear, flat ground straight ahead.
2. Tap PERF > SYSTEMS > CONTROLS CHECK (two taps), or type `/ctlchk` in PRO mode.
3. The plane rolls straight ahead at about 40 m/s (far below flying speed), moves the elevators, ailerons and rudder both
   ways, measures how the plane answers, coasts to a stop and parks.
4. The message says the result, for example `CONTROLS: PITCH OK, ROLL OK, YAW OK`. `ROLL IS REVERSED` means: turn
   it round on the page CONTROLS. With auto-fix on it is corrected at once (`... WAS REVERSED - CORRECTED`). `NO ANSWER` means the answer was too small to judge; nothing is changed.

It stops by itself if the plane leaves the ground, leans, turns more than 12 degrees off its line or rolls more than 2.2 km.
Moving the thrust lever by hand also stops it.

## Wing blocks from different mods

Not every wing block carries the same. Some lift even when they lie flat, others only with the nose up, and each mod sets its own numbers. The desktop program looks at every wing block of your aircraft and adds up what each one really gives:

| Blocks | Lift lying flat | Extra lift with the nose up |
|---|---|---|
| Sails of *Create*, wing blocks and copycat wings of *Create: Propulsion*, copycat sails of *AeroEngine* | normal | normal |
| Copycat Wing (8m) / (12m) | 1.5 times / 2 times | normal |
| Symmetric sails | none | 2.3 times |
| Sails of *Create: High Seas* | none, only drag | none |

- **A block from another mod:** the program reads its numbers from the mod's file in your `mods` folder. It only reads the file and runs nothing in it. For that, open the aircraft from inside the game folder.
- **If the numbers cannot be found,** the findings say *Lift not known* and name the blocks. They are not counted as normal wings. When they are more than a small part of the wing, there are no test flights on the PC. The autopilot then finds the flying speed on the first takeoff and measures the wing in flight, so use your longest runway for that flight.
- **In flight** the autopilot keeps comparing the lift at different angles. If the wing turns out clearly different from what it assumed, it corrects its numbers and writes `WINGS MEASURED` into MORE > MESSAGES.

## Do landing flaps help?

Yes, but less than on a real aircraft. In this game every sail block pushes on its own. Its push grows with speed and with how steeply it meets the air; there is no curve over the whole wing, and a wing never stalls. (Worked out from the mod's formula, wing 5 degrees nose up.)

| Flap angle | Lift of that block | Drag of that block |
|---|---|---|
| 0 | normal | normal |
| 15 | +28 % | 5 times |
| 30 | +38 %, the most there is | 11 times |
| 45 | +25 % | 17 times |

- A quarter of the wing at 25 degrees gives about 9 % more lift, so the plane can fly about 8 % slower. Raising the nose by 3 to 4 degrees does the same with less drag.
- They help most when the tail would touch the ground with the nose that high, or as a brake on a steep approach.
- *Symmetric* sails give no lift lying flat, but react more than twice as strongly when tilted. Good for rudders and elevators; as part of a wing they carry little while they are not tilted.
- Without landing flaps, Protopilot can lower both ailerons a little instead (PERF > SYSTEMS, in flight). On the first plane 8 of 15 steps let the nose sink by only about half a degree in level flight, because its ailerons are small.

### Landing flaps of their own

**Building them:** one flap bearing on each wing, close to the balance point (seen from the side) and closer in than the ailerons. Both the same size, with symmetric sails, and 25 degrees set on the bearing. Connect them to the redstone router like the other flaps, then run `setup` again (or read the aircraft in with the desktop program). Setup moves them and asks *FLAPS DOWN: is this right?*: the rear edges of both must point down.

**The first flight:** once the aircraft is trimmed, the autopilot tries the flaps in five steps while flying straight and level (TRYING THE LANDING FLAPS: it slows down to near its approach speed first, then about half a minute, in several pieces if it has to turn; a straight leg of 2 km is enough for a slow plane, a fast one needs more). It measures what each step gives in lift, drag and pull on the nose, and picks the best one for landing. It remembers that.

**After that it works by itself:**

| When | Landing flaps |
|---|---|
| Takeoff | half way, up again when fast enough |
| Approach | half way first, fully down once slow |
| Go-around | half way, then up |
| Cruise, very steep approaches | up |

Aircraft that reach flying speed in less than two seconds take off with the flaps up: they need no help, and the flaps would only throw them upwards.

**Which sails?** Symmetric ones. Tried in the real game on the same small propeller plane, with 10 flap blocks on each wing (a tenth of its wing) and 25 degrees:

| Flaps made of | Extra lift by lowering them | Approach, flaps up | Approach, flaps down | Touchdown, flaps up / down |
|---|---|---|---|---|
| normal sails | 0.019 | 24 m/s | 23 m/s | 339 / 252 m |
| symmetric sails | 0.060 | 26 m/s | 23 m/s | 322 / 272 m |

- With the flaps down both land at the same speed.
- Symmetric flaps carry almost nothing while they are up. Added to a plane that flies well already, they leave its cruise as it is, and they hardly push the nose down when lowered.
- Normal sails carry all the time, up or down. They are extra wing more than they are flaps: right if the plane needs a lower takeoff speed anyway.
- If you *replace* wing blocks by symmetric flaps, the plane needs more speed whenever they are up. Add them, do not swap them.

In the simulator, 18 of 21 aircraft with normal flaps could use them on their first flight and landed 3 to 12 % slower. Very strong flaps are lowered only as far as the 12 % need, otherwise the plane floats far down the runway. When one of the two flaps failed on final approach, the small plane landed normally with one degree of bank.

**PERF > SYSTEMS > LANDING FLAPS** shows what they do now and how much slower the final approach is. UP, HALF, FULL and AUTO set them by hand in flight; *For landing* chooses how far they go down when landing. MEASURE AGAIN is for when you have changed them.

**They stay up, and the page says why,** when they go the wrong way round, only one of them works, they are too small, they pull the nose too hard (move them closer to the balance point) or they brake too much for the engines (set a smaller angle). If they pull to one side in flight, they go up at once and the aircraft lands without them (FLAPS UNEVEN).

In PRO: `flap 0` to `flap 15`, `flap` (automatic), `flap ldg 0`, `flap ldg 1`, `flap ldg full`, `flap test`.

## Small and slow planes

A slow plane needs less room, so Protopilot flies a smaller landing pattern with it. A light plane that flies about 30 m/s starts its final about 3 km before the runway, not 9 km, and one circuit takes about 5 minutes in the simulator (it was 14). You do not have to set anything.

You can still change it for each runway: the length of the final and the width of the pattern can be set shorter for a slow plane than for a fast one.

## Planes with propellers

The autopilot can fly planes with thrusters or with propellers. It sets a propeller's speed through a *Rotation Speed Controller* in the shaft, reached by the peripheral router or on a wired modem. A clutch or gearshift alone is not enough. Several propellers may share one controller; the autopilot then treats them as one engine.

Setup turns one controller after the other for a moment and asks you once which way the plane rolled. With the mod *Create: Avionics* it reads the size and push of every propeller itself. Without that mod it asks you how many propellers and sails there are. If it says "A propeller does not push", look at that propeller: overstressed means more engines or fewer sails; not turning means a gap in the shaft, a powered clutch, or a bearing without its sails. If it says DO NOT FLY, repair it first.

A propeller pushes less the faster you fly and the higher you are. So a propeller plane has its own top speed and top height, and the autopilot works them out. On the first takeoff it weighs the real thrust ("PROPELLERS WEIGHED").

With Create: Avionics the autopilot is made to notice within about half a second when a propeller stops, is overstressed or comes apart, and names it, counted from the left: "PROPELLER 2 (RIGHT) STOPPED - LAND SOON". On the runway it stops the takeoff. Without the mod it can only tell from the way the plane slows down and swings; that takes a few seconds, and it can miss it.

**If a propeller stops:** the computer holds the nose straight, gives the other propellers only as much power as the rudder can hold, and lands ahead. In simulated flights over flat land in calm air, with at least one propeller still pulling, 3 of 280 crashed; most came down in a field, not on a runway. All three were small twins that lost one of their two propellers in the climb. Very heavy planes with much drag do worse. A bigger rudder helps most.

If **all** propellers stop, nearly every propeller plane hits the ground hard: most fall too fast without thrust for any pilot to catch them (in the simulator 78 of 90 crashed; perfect flying would have saved 24). So keep an eye on the power supply of the shafts.

A small propeller plane (one propeller with 25 sails, approach at 25 m/s) was set up with the one-file installer and has flown in the real game five times in a row without a mishap: takeoff after about 55 m, circuits with a go-around, and with the newest version a landing 300 m behind the start of the runway at 1 m/s, on the centreline. An earlier version crashed on its very first takeoff, and the cause is fixed. Not yet tried in the game: several propellers, heavy planes, wind, and a propeller that stops in flight; those were flown in the simulator only. Make the first flight without anything you would miss.

Two things to know: the thrust a propeller shows is what it pulls standing still, in flight it is less. And if you remove a plane with `/sable remove`, its propeller may stay hanging in the air; remove it separately.

## Engine thrust setting

How strong a thruster is depends on the server's settings (Create Propulsion, `config/createpropulsion-common.toml`) and on the
fuel. You never have to type these numbers. The engines report the thrust they really give, and the computer measures it on
every takeoff and rescales itself: ENGINE THRUST IS x1.10 - ADJUSTED. It keeps the value in `/thrust.txt`.

- **Another fuel during a flight:** if the engines suddenly give over 40 % more or less, it notices in the air as well. The
  exact number follows the next time they run at full power.
- **Weaker than before:** if it finds that out at the start of the roll and the runway is now too short, it stops at once:
  ENGINES WEAKER THAN BEFORE: RUNWAY 600 M, NEEDS 984.
- **Weak engines:** a heavy plane may get no faster than 50 to 60 m/s on its wheels. The autopilot then raises the nose
  early (the first plane from about 28 m/s), so that the wings carry and the wheels drag less. With default thrusters the first plane lifted off after about 700 m
  in the game; with thrusters three times as strong after 400 to 600 m.
- The lever shows engine power: 15 of 15 is everything the engines have. Takeoff uses all of it.
- Taxi by lever fades the thrust out towards 16 m/s, however far the lever is pushed. With MANUAL on it does not: full thrust is a takeoff.

## Learning on or off (PLANE > LEARNING ON)

Learning is on by default. One tap switches it off or on, in PRO mode `/learning off` and `/learning on`. The switch is saved.

| | Learning off |
|---|---|
| Landing and takeoff distances, touchdown point, lift-off speed, usual trip speed | stay as they are. What was never measured is measured once |
| Lift of the wings | stays as it is. Only if it is off by 15 % or more for 20 seconds (in a fast cruise 25 %), it is measured again on that flight, for safety |
| Thrust, fuel use, engine check | always measured: they depend on the fuel and the server |
| How quickly it rolls | corrected during the flight if it is wrong, but not saved |
| TUNE, and the measuring of landing flaps | only happen once or when you ask for them, so the switch does not change them |

A plane that has never landed learns until its first landing, also with learning off. FORGET switches learning on. `clone` copies the switch together with the learned values. Helicopters and other hovering aircraft do not have this switch: they correct their thrust all the time to hold their height.

## Air curves (PLANE > AIR CURVES)

The air curve says how thin the air gets with height. It sets the plane's top height. Curves are kept as presets:

- **DEFAULT** is the curve the mod ships with. It is built in and is the one in use until you pick another.
- **SERVER** is read from Sable itself: the curve this server really applies in the dimension the plane is in.
- **Your own files:** every imported Sable dimension-physics JSON file becomes a preset named after the file
  (10 letters at most). X, then SURE, deletes it; DEFAULT and SERVER cannot be deleted.

Tap a preset to use it. The choice is remembered across restarts. Lift is proportional to air pressure, so half the air needs twice the speed for the same lift.

Each preset shows its top height and **fits** or **differs**: whether it matches the curve the server reports.
**The plane obeys the curve you select**, nothing else: its top height becomes the plane's ceiling. Besides DEFAULT and
your imported files there are two built-in choices: **SERVER** (the curve the server itself reports) and **MEASURED**
(the air as measured at the plane right now). If the one in use differs from this world, the PLANE tab says
"Air differs!" in orange and the message row says so at startup, but it still obeys your choice. Flying itself always uses
the pressure the world reports at the plane.

Two ways to import a file:
- Drag the .json file onto the plane computer's own screen (the computer's window, not the monitors).
- Put the file into the computer's `/air` folder as `NAME.json`.

**In the desktop program** the curve decides the top height, the speeds and the test flights. An aircraft picked from a world gets that world's own curve (data packs that are switched on, and mods). For any other air, choose it in step 4 under **Air of the world**: normal, one of your own curves, or a world on this computer. The choice is remembered for that aircraft. It is a copy: if the world's curve changes later, choose it again. It is not written to the aircraft, which uses the curve chosen under PLANE > AIR CURVES.

**Test with a server's curve, without any world:**

1. In step 4 click **Add a curve ...** (or **Add an air curve ...** under the list of worlds in step 1).
2. Paste the curve. A piece like `"pressure_function": [ ... ]` is enough. Or choose the `.json` file, the data pack (`.zip`) or the mod (`.jar`).
3. Give it a name and click **Save and use it**. Then start the test flights.

The curve stays in the list for all your aircraft. **Change or delete it ...** appears when it is chosen. You can also just drop the file on the page or paste the text with Ctrl+V: it is saved and used at once.

On the command line: `python protopilot_import.py import PLANE.nbt --air curve.json`.

**Give a test world the same air:** click **Air of a test world ...** under the list of worlds in step 1 (or **Give a test world this air ...** in step 4), choose the air and the world, then **Set the air**. It counts from the next time the world is opened. *Normal air* takes it back. The program writes a small data pack called `protopilot_air` into the world and touches no other data pack.

**Runways far below sea level**, as in a superflat world at Y -60: the air is denser there, up to 1.5 times with the usual air. The plane lands slower to match. (Up to version 3.5.10 it kept the sea-level speed, floated and went around again and again.)

## Clearance under the tail, nose and wing tips (no sensors)

The four distance sensors on the plane are no longer read. The computer works out the room under the tail, the nose and
both wing tips from the plane's dimensions, its pitch and bank, and its height over the ground. The strike protections
(tail at rotation and flare, nose near the ground, wing tips in a low bank) use those figures, and the PLANE tab shows them.
This assumes flat ground at the usual height; a hill or a building under the plane is not seen.
If the plane is rebuilt with other dimensions, change `geom`, `distPark`, `halfSpan` and `tailSensBack` at the top of `fms.lua`.

---

# Problems

## If an engine stops, and fuel

- **An engine stops (`ENGINE 1 STOPPED: LAND SOON`):** noticed within about half a second. The rudder holds the nose straight, and the other engines only get as much power as the rudder can hold. Without that limit the plane spins round (found on a real test flight). The computer measures in flight how much that is, so it works for any aircraft.
- **If the rest is enough:** it flies on to your destination with a longer final approach.
- **If not (`TOO WEAK TO STAY UP: LANDING STRAIGHT AHEAD`):** it lands straight ahead at once, because holding the height would only cost speed. **The first plane belongs here:** its rudder cannot hold as much power on one side as level flight needs. The nose goes down at once to keep the speed, and it flares just above the ground. In the simulator nearly all of these landings end well (2 crashes in 171 flights; 26 before version 102). Off an airport the computer has to guess the height of the ground; a radar block pointing down measures it and makes this landing safer, sometimes with the tail touching first. Not tried in the real game. It assumes flat land ahead. A rudder about three times as strong, or engines closer to the middle, would let it fly on; then every simulated case ends on the runway.
- **Other jets:** Protopilot works out from the engines' place and the weight how hard the plane will swing, and holds against it at once. A jet with three or more engines flies on and lands on a runway in almost every simulated case (86 of 88, no crash). With two engines it depends on the plane: 78 of 113 simulated failures ended on a runway, 24 in the open, 10 in a crash (36 before version 156). Most of those crashes are two planes that cannot fly on one engine at all. If the rest cannot hold the height or keep the wings level, it lands straight ahead, with a short burst of full power just before the ground. A strong jet takes the power back as it gets faster, so that it really comes down. If it then turns out that it does hold (8 seconds without sinking), it flies on after all: `FLYING ON`. Height and speed help, and so do engines close to the middle and a bigger rudder. Propeller planes use the older, simpler emergency landing. All of this is tried in the simulator only.
- **Building your own? Use three or four engines.** One engine was stopped in the simulator while made-up jets crossed high mountains. With three or more engines 106 of 139 still landed on a runway, 13 in the open, 18 were still on their way after 20 minutes, 2 crashed. With two engines none of 91 got to a runway: 37 came down softly in the open, 54 crashed. (Close to the runway about half of the twins still make it.) If it has to be two: put them close to the middle and make the rudder big.
- **The engine comes back:** it flies on (`FLYING ON`), or climbs away and tries again if that happens during the landing.
- **On the runway:** the takeoff is always stopped when the remaining engine would push the plane sideways.
- **The power gets weaker and weaker** (steam, fuel supply, rotation: what all engines share): this is likelier in the game than one engine that stops. The computer compares what the engines give with what they gave before. Only a loss that goes on steadily for about 10 seconds counts; a short dip or a drop that stays is flown through. Then `THE ENGINES GET WEAKER: LANDING AT ...` takes the nearest runway, and if that would take too long, it lands in the field ahead while there is still thrust. In the simulator that turned a crash into a landing with 3.5 m/s when the power went away within 3 minutes. Within 40 seconds it is still a hard landing. Not watched on propeller planes. Afterwards: `THE ENGINES GOT WEAKER, FIND OUT WHY`.
- **All engines stop:** this plane comes down too fast for a safe landing. Watch the fuel.
- **Fuel: without a report it assumes there is enough,** and gives no warning at all. Everything below needs a program that tells it the fuel, or *Read tanks* switched on; see the next section.
- **Fuel warnings:** the computer learns on each flight how much is burnt. `THE FUEL MAY NOT REACH ...` comes when the trip is too long, and with less than 5 minutes left it lands at a clearly closer runway by itself. The start screen warns before takeoff (`! Fuel for 38 km only`).
- **Tanks that fill up in flight** (with *Read tanks* on, or a report of the amount alone): engines on a pump, a hose or a tank the computer does not know are no problem. It watches whether the level comes back or stays, and then gives no fuel warning, does not turn round for it and shows no fuel time. If the supply stops, it notices that the level goes on falling and warns. If a warning came too early, `THE TANKS FILL UP AGAIN: FUEL IS FINE` takes it back. After such a flight it remembers the supply, so the start screen does not warn either.
  - On the very first flight of an aircraft whose tanks hold less than a minute of fuel, a long dip can still give a false warning.
  - With a pump that brings less than the engines burn, the warning is right: the tanks do run empty, only more slowly.
  - *Read tanks* sees only the engines' own tanks and the tanks named at setup. While they are kept full, it cannot know how much is left in the tank behind them.
- **Ion, creative and solid fuel thrusters** cannot tell the computer their fuel. Let a program tell it, or watch it yourself.
- **Circling with little fuel:** it leaves the circle in time for the nearest runway (`FUEL LOW: LANDING AT ...`). If a landing then fails, it flies a short way round for the next try. If the fuel ends before any runway is reached, it lands under power in the field ahead (`TOO LITTLE FUEL: LANDING IN THE FIELD AHEAD`), only over flat land. Afterwards the screen says `LANDED IN A FIELD`; your destination is kept: fill the tanks, tap WHERE NEXT? and take off from there. 
- **The server is slow (less than 20 ticks a second):** the autopilot counts the ticks of the game, so it flies the same way, only in slow motion. Simulated down to 5 ticks a second. Up to 3.5.16 the planes used the real clock: below about 15 ticks a second they could swing badly and crash. 
- **Times on the screens are real time:** arrival, trip time and how long the fuel lasts. The computer measures how fast the server really ran during the last minute and adjusts them, so they also fit at 10 ticks a second or when the speed keeps changing. If the server gets slower or faster on the way, they change with it. MORE > EXTRAS > *Times* switches to game time (`/times game` in PRO mode; on helicopters TUNE > *TIMES SHOWN* or `times game`). Speeds are always per second of the game, and so are the lengths you set yourself, like the minutes of a holding pattern.
- **After the update from an older version** a plane measures its controls once more by itself, on the first long, level stretch, and a helicopter repeats its small test movements at the next takeoff with somebody on board. Up to 3.5.16 (helicopters: 3.5.17) a slow server could make them measure wrong. With learning switched off, a plane keeps its old values.
- **The game's computer stands still for some seconds (server lag):** the plane flies on with the controls as they were. When it happens again within a minute, the autopilot steers more gently for 30 seconds.
- **Switching the engine check off:** PERF > SYSTEMS > *Engines: CHECK ON* (two taps), or `/engcheck off` in PRO mode. Then the autopilot never says that an engine stopped or gets weaker, stops no takeoff for it and starts no emergency landing for it. Switched off in flight, it also forgets a false alarm and flies on. The setting stays until you change it, also after a restart. **But if an engine really stops, nothing helps you any more:** the plane tries to fly on as if all engines were running, and will probably crash. The checks for fuel, terrain and traffic stay on.
- **Practice (above 60 m, PRO mode):** `/drill 1 15` switches engine 1 off for 15 seconds, `/drill off` ends it. If the plane cannot hold its height without that engine, the practice ends by itself (`PRACTICE ENDED`), but it has lost height by then.

## Fuel reports from other programs

Protopilot does not judge the fuel by itself. Another program can tell it, and whoever is told nothing assumes that there is enough. The same on planes, helicopters and all other craft.

**A report is a table:**

| Field | Type | Meaning |
|---|---|---|
| `amount` | number, 0 or more | what is left, in any unit |
| `minutes` | number, 0 or more | how long it lasts; it is believed as it is, from the first second |
| `capacity` | number | what fits in, same unit as `amount`; only for the percentage |
| `burn` | number | what is used per second, same unit; smoothed over about a minute |

`amount` or `minutes` must be there. With `amount` alone the use is measured in flight (that takes a minute) and remembered for the check before the next takeoff. Anything that is not a number is refused, and the message row says which field.

**Three ways to send it:**

| Way | How |
|---|---|
| File `/pp_fuel.lua` on the aircraft's computer | Gives back a function (or `{ fuel = function }`) that is called every 2 seconds and gives back a report, or `nil` for "not known". Or it is a whole program with its own loop that uses the event below. It is read once: restart the computer after a change. |
| Event | `os.queueEvent("pp_fuel", { amount = 5000 })` from any program on the same computer |
| Another computer by cable | `modem.transmit(7710, 7710, { pp_fuel = { minutes = 42 } })` through a wired modem. Add `to = 12` when only computer 12 is meant, for example when several aircraft hang on one cable at the airport. |

- **It counts for 30 seconds.** Send one every 2 to 10 seconds. If they stop in flight, it says THE FUEL PROGRAM IS SILENT once and assumes enough.
- **Radio does not count.** Reports through wireless or ender modems are ignored: anybody could send them.
- **Your program cannot stop the flight.** An error is caught, tried again after 10 seconds, and after five in a row the file is left alone until the next start. One thing it must do: `sleep` in every loop. A loop without it holds up the whole computer.
- **What it does with it:** the time left on the FLY page, `FUEL MAY NOT REACH`, `FUEL LOW`, leaving a circle in time, landing at a closer runway, the check before the takeoff, the airline's check, and FUEL on the LIVE page.
- **`minutes` or `burn` at the gate:** an engine that idles uses little. Give the figure for cruise, or leave it out while parked.
- **Read tanks** (MORE > EXTRAS > FUEL, `/fuel own on` in PRO mode, PLANE > FUEL + MONITORS on a helicopter): off by default. Protopilot then reads the engines and the tanks named at setup itself. It counts only while no program reports.
- `/fuel` in PRO mode says what is known.

## If the computer is switched off in flight

Switch it back on; it needs about 1.6 seconds. It holds heading and height for 4 seconds (THE COMPUTER RESTARTED: FLYING STRAIGHT ON)
and then goes on with the trip by itself. If you chose another destination just before, it flies there. After more than 30 minutes
it does not go on by itself: tap DIVERT. Any key or button you use in those 4 seconds keeps the plane in your hands.

- Close to the runway and lined up, it simply goes on landing (THE COMPUTER RESTARTED: LANDING GOES ON).
- Rolling on the ground (takeoff, landing, controls check, TAXI) it steers straight and stops; it never takes off by itself afterwards.
- Circling, it goes on circling at the place where it is then. Landing in a field for lack of fuel, it goes on with that landing.

**If the program itself has a fault in flight.** The autopilot does not let go of the plane. From the first failed step a small, simple control keeps the wings level and the height. After half a second it drops the route and says AUTOPILOT FAULT: HOLDING HEADING AND ALTITUDE. Pick the destination again: often that is enough, because the fault was in the route. If it says BASIC CONTROL, STEER WITH THE KEYS, only the simple control still works: A and D turn the plane, W and S descend and climb, and when you let go it holds what it has. When the fault is over it says THE AUTOPILOT WORKS AGAIN: AUTO GOES ON WITH THE TRIP. During the takeoff run it stops the plane (TAKEOFF STOPPED), unless the runway left is too short for that. On the ground it sets the engines to idle. The exact text is kept in the file `error.txt` on the plane's computer.

## Gusts and turbulence

The mods of this pack have no wind that pushes such aircraft (only *Create: High Seas* has wind, and it pushes the sails of its boats). The autopilot is ready for it all the same, and for anything else that shakes the plane:

- It feels how rough the air is from the way the plane rises and sinks. There is nothing to set.
- In rough air it flies the approach faster (up to 18 %), so that a gust does not take the lift away, and lets the extra speed go before the touchdown.
- Close to the ground it keeps the nose up, so that the main wheels touch first.
- A slow plane that keeps floating along the runway in gusts gets slower bit by bit until it settles. (Before version 2.7 it could hang just above the ground until it had to go around, again and again.)
- Touchdowns are harder and scatter more than in calm air. Leave 300 m more runway than usual.
- Very small, slow planes (approach at 15 to 17 m/s, 60 km/h) are the most sensitive. In simulated gusts of a quarter of their speed, 3 of 22 flights had a hard or misplaced landing; none crashed.

## More good to know

- **Parked and nobody at the controls:** after 20 seconds the computer rests: it looks after the plane four times a second instead of twenty and draws its screens once a second. That saves the server most of the work. A tap, a key, the lever or a command wakes it at once.
- **Holding a flight key during the automatic landing** for half a second hands the plane to you (YOU ARE FLYING). You can land it yourself, or give it back with MANUAL ON.
- **ALTITUDE SET BY HAND: TAP AUTO AT ALT TO LAND:** the plane is passing its runway while following the route only sideways. Tap the same two AUTO buttons in the same order and it comes round and lands.
- **Airports close by (less than 9 km away):** the plane lines up closer to the runway and chooses the shorter side, so a hop or a round takes about 5 minutes instead of 6.5. If it does not get lined up in time, it uses the usual longer way for the next try. Other aircraft always use the longer way, because it is more reliable for them.
- **TOO CLOSE TO INTERCEPT FINAL: FLYING A PATTERN:** the plane noticed early that it cannot line up with the runway from where it is (usually after a sudden change of destination). It descends to the approach height, slows down and flies round for a proper final, instead of breaking off the landing at the last moment.
- **Hands off while flying by hand:** if you leave the controls alone for 8 seconds and the plane is sinking close to the ground, the autopilot takes over by itself, levels the wings and climbs to 80 m (TOO LOW: THE AUTOPILOT TOOK OVER). It stays out of it when the thrust is at idle or you are over or just before a saved runway, so you can land by hand.
- **Near a high airport** the automatic height stays 60 m above it (STAYING HIGH ABOVE ...), whatever cruise height is set. The computer knows only the heights of saved airports and the ground it has flown over, so for hills on the way set *Terrain* and *Highest* under PERF > VERTICAL.
- **High airports and thin air:** the final approach gets longer by itself there, because the plane flies faster and turns wider. The plane is always down at the final-approach height and slowed down before it lines up.
- **Tones:** put a speaker block next to the flight computer and it plays a warning tone (ground, stall, speed, go-around), a tone when the autopilot goes off, and one tone each at 100, 50, 40, 30, 20 and 10 m before landing. Switch: PERF > SYSTEMS > Tones.

---

# Add-ons

## Add-ons (MORE > ADD-ONS)

Each add-on is a file of its own. If one has a problem, the plane flies on without it. ADD-ONS shows which ones are there and opens their pages.

### Radio link: other aircraft

Aircraft with the same group code see each other and keep apart.

1. Put an **ender modem** on the plane's computer. A normal wireless modem reaches only 64 blocks on the ground.
2. MORE > ADD-ONS > RADIO LINK: tap NEW CODE, then type the same code into the other aircraft. A code of your own needs at least 8 letters or digits, and should not be a word or a name.
3. **RADIO ON**: the list shows who is near, how far away, how much higher or lower, and what they are doing.
4. **RULES ON**: your plane waits before the takeoff, circles or goes around while the runway is taken, and climbs, descends or turns away from others. Whatever you choose yourself counts.
   - Two planes that meet share the work, like TCAS on an airliner: the higher one climbs, the lower one descends, each about half of the way, until 40 m lie between them. They agree on it by radio, also when both fly at the same height. The screen says for example TRAFFIC PP-12: CLIMBING TO 240, and CLEAR OF TRAFFIC when it is over; then the plane goes back to its planned height.
   - Neither leaves what is safe for itself: never below the terrain line, the hills of the map or 50 m above the ground, never above its ceiling. What one of them cannot do, the other one does. If neither has room, one of them turns.
   - Both need this version and RULES ON. With an older one, or a helicopter, only one of the two moves, as before.
   - It only warns (TRAFFIC PP-12 CLOSE, 200 M) when you fly by hand, with RULES OFF, or shortly before the landing. Then keeping apart is your job.
   - WAITING: ... before a takeoff means that it goes by itself as soon as the runway is free. DON'T GO on the RADIO LINK page stops that.
5. Somebody is parked in the way, but you know it is fine? Tap that row twice: it is ignored until it moves. One that flies cannot be ignored.
6. **REMOTE ALLOWED** (two taps): the tower and your pocket computer may send this plane somewhere. Off means only you decide. Whoever touches the controls always wins.
7. AIRPORTS: SHARE MINE sends your runways to the others. Runways from others are only saved when you tap ADD.

If a runway stays blocked, the plane circles until you decide something else or the fuel gets low. If the radio stops, the flight goes on as planned. Tried in the real game with two planes on two runways, twelve landings: one waited with its takeoff until the other had passed or landed, went around, circled while the runway was taken (even across a restart of its computer), and flew in when it was free.

**Who can send it orders?** Only somebody who has the group code, and only while REMOTE ALLOWED is on.

- The radio is off at first, and without a code nothing is sent. Every message is encrypted and signed with keys made from the code. The code itself is never sent.
- Orders with another code, made-up ones, changed ones and recorded ones that are played again do nothing (all of these were tried in the simulator, on a plane and on a multicopter).
- NEW CODE makes 12 letters and digits. A code you type needs at least 8: whoever records your messages can try out short ones at home. A shorter code from an older version goes on working; better make a new one.
- Whoever has the code sees all aircraft of the group. Give it only to friends. NEW CODE locks the others out until they have the new one too.
- The code lies in a file on each computer, and on the disk that a tower makes for the remote. Protect them (land claim), and do not leave the disk lying around.
- A stranger with a modem can disturb the radio by sending a lot. Then your aircraft may not see each other, but they cannot be steered that way, and the flight goes on as planned.

### Airline mode: the plane flies a line by itself

The aircraft flies A > B > C > A, again and again, with a stop at each airport.

1. MORE > ADD-ONS > AIRLINE > ADD STOP: pick at least two airports, eight at most.
2. Tap a stop to choose what it waits for: **TIME** (30 s to 1 h), **SIGNAL** (redstone on a side of the computer, from a loading station for example), or **GO TAP** (somebody on board taps GO NOW).
3. **Rounds**: once, a number, or forever.
4. Tap START twice. The page shows what comes next, and the countdown is on every page: TAKES OFF IN 9 s.

Every stop needs a runway whose **length** is known. A stop without one is red in the list, and START names it. Open that runway under AIRPORTS and set *Length* with - and +.

- Every takeoff has the same checks as always: parts, runway ahead, fuel, hills, traffic. The airline never overrides a "no". It then pauses and says why.
- **Runway too short from where it stopped?** Tap the stop and choose the side where it may turn round, N SIDE for example. That side must be flat and free; the page says how many metres (230 at first; after the first turn it knows what your aircraft really needs, for a jet about 150). With STAY it waits for you.
- **You can always step in.** Touch the controls, move the thrust lever, or pick another airport, and it pauses. CONTINUE goes on.
- It also pauses after a hard landing, when the plane has changed its weight (something broke off?), or when an engine stopped. If it is only the cargo, tap the button with the difference, for example **+5% IS OK** (two taps).
- While it waits: GO NOW leaves at once, + 1 MIN waits longer, PAUSE HERE keeps it there. In the air, PAUSE AFTER THIS LANDING lets it finish the flight first. STOP NOW (two taps) ends the airline.
- **DOOR SIGNAL** gives redstone while the plane stands and it is safe to board: STEADY all the time, or as a PULSE. STEADY goes off before the plane moves.
- It goes on after the world was closed or the computer restarted. The parts of the world along the route must stay loaded: somebody on board is enough.
- The airline checks the fuel only when it is told (*Fuel reports from other programs*): otherwise it assumes there is enough, so keep the tanks filled. On the very first flight nobody knows yet how much it needs. Fill up before you let it go on alone.

Tried in the real game: two flights in a row without anybody touching anything, from TEST to HOME and back, both landings on the line.

### Tower and pocket remote

A computer on the ground shows all your aircraft on a map, can send them orders, and has an arrivals and departures board like a real airport. A pocket computer shows where your aircraft is and calls it with COME HERE. The files are in the folder `ground`; its README explains the setup in five steps. An aircraft only obeys when REMOTE is allowed on its own RADIO LINK page. Where no player is near, Minecraft stops everything, so an aircraft there cannot hear you.

Tried in the real game: a tower beside the runway sent the parked plane off with TAKE OFF, sent it to another airport with GO TO in the air, and showed ON TIME and LANDING on its board. While REMOTE was not allowed, the button stayed grey. The pocket remote has called and sent a hovering craft in the real game as well. If it hears several aircraft it first asks which one is yours; the airports appear by themselves.

### Cockpit voice

It needs a **speaker**: next to the computer, on a wired modem, or simply near the peripheral router, without a cable: up to 12 blocks to the sides and 6 up or down. The computer looks for the nearest one by itself while parked, and uses it for its warning tones too. The voice says what an airliner's crew hears: V1, rotate, positive rate, the heights before the landing, retard, and warnings such as "terrain, pull up". With the radio link it also says "traffic, traffic", then "climb, climb" or "descend, descend" when it moves out of the way, and "clear of conflict" when that is over. MORE > ADD-ONS > VOICE switches it on or off and sets the volume (1 to 5) and what it says: HEIGHTS, TAKEOFF, WARNINGS and AUTOPILOT each have their own button. TEST plays a sample. SOUND IS OFF means that Tones are switched off under PERF > SYSTEMS: then the voice is silent, too. NO SPEAKER means that there is none that near; after you have placed one, press TEST and it looks again.

The callouts were recorded with a neural voice (Qwen3-TTS), a deep, calm cockpit voice that was made up for this and belongs to no real person. They need no internet and no extra mod: the sounds are in the file `pp_voice.dat` (70 KB). If you record your own, put them into `suite/voice/takes` and run `suite/voice/build.py`.

### Head-up display

With the mod **HUD Glasses CC**: put its HUD modem next to the computer, hold the glasses, right-click the HUD modem, and put the glasses on. MORE > ADD-ONS > HUD chooses the picture; AUTO always shows the right one.

- The circle with the dot shows where the plane is really flying to. Put it on the runway.
- Pink marks are what the autopilot is aiming for. Red stripes are speeds or heights to stay out of.
- If the letters are hard to read, change EDGE (none, shadow or outline). GLASSES ON / OFF switches the picture in the glasses.

**Without the mod**: tap the button next to "Monitor" on the same page until your monitor is shown. It becomes a flight display with blue sky and brown ground, 2 x 2 blocks or larger.

---

# The desktop program

## Set up another aircraft with the desktop program
A program for your PC. Its six steps: choose the aircraft, look at it, will it fly, tune, install, after flying.
- **Windows:** double-click `Protopilot.exe`. Nothing else is needed. Windows may warn about an unknown program: *More info*, *Run anyway*.
- **Linux:** unpack `Protopilot-linux.tar.gz`, double-click `Protopilot-linux`.
- **Mac, or if you prefer to use your own Python:** unpack `Protopilot-3.5.23.zip` and double-click the start file.
- It opens in its own window. Closing the window ends the program.
- It works for planes, helicopters, multicopters, VTOLs and airships.
- The one-file versions bring all they need. The zip runs on Python 3.9 or newer; if Windows has none, its start file offers to install it: press Y. Its test flights borrow the Java of your Minecraft launcher and the Lua inside CC: Tweaked.
- On a server, or while the world is open: press **Get the file**, drag `protopilot.lua` onto the computer in the aircraft and type `protopilot`. It unpacks itself in a few seconds, clears out what an earlier aircraft left there, and starts the autopilot.
- **Stuck?** Each step has one main button and says what is missing. Missing blocks (computer, router) are marked in the 3D picture with the place and the exact block name. An error stays on the page with a **Try again** button.
- **"Will it fly?" is a forecast** from weight, wings and engines. The test flights in step 4 know more: they find a plane that is too tail-heavy or has its wheels too far back. Look at them before you fly.
- **Green, but with a yellow point?** Read "Good to know before you fly". It can say, for example, that the aircraft crashes if one engine stops.
- **After flying** (step 6): in single player the program finds the flight logs itself (recording is off by default, so switch it on before the flight: MORE > LOGBOOK in a plane, PLANE > MESSAGES in everything else). On a server, ask its owner for them: they lie in the world folder in `computercraft/computer/` and the number of your computer (type `id` on it). Drop them on the page. Helicopters, multicopters, VTOLs and airships: `hover_log.txt`, `hover_tune.txt`, `hover_cfg.txt`. Planes: `log.csv` (and `log.old`), `logbook.txt`, `airports.txt`, `lperf.txt`, `fms_learn.txt`.
- It only reads your worlds and schematics. It writes to an aircraft only when you press Install in a world that is closed, and keeps a copy of the old files.
- Planes check themselves once in the game after that: are all parts there, where is the nose, do the flaps move the right way? Look closely at the flaps. `setup check` on the computer repeats it.
- Four small aircraft to try are in the folder `example-aircraft` of the project page (schematics for the Create schematicannon; give the finished one an assembler).
- **The same settings on a second aircraft:** the program `clone` on the aircraft's computer copies them with a floppy disk (disk drive beside the computer, or on a wired modem), or as the file `protopilot_clone.txt` that you drag onto the other computer, for example from single player to a server. Stop Protopilot with Ctrl+T first. Planes: speeds, PERF settings, learned lift, takeoff and landing distances, thrust setting, voice, HUD and screen choice. Helicopters, multicopters, VTOLs and airships: the learned tuning, limits and cruise speed. Runways or pads, waypoints and no-fly zones only if you say yes; what the second aircraft knows already stays. Never copied: where the nose is, which way the flaps move, HOME, the radio name, the timetable and the logbook. An engine may be up to 2 blocks off (a big thruster has several blocks), a flap 1 block. It warns if the weight differs by more than 5 %.
- After you rebuilt an aircraft, run it through the program again. The autopilot notices the change and repeats its test movements at the next takeoff.

## Every flight again: the replay (desktop program, step 6)

The desktop program plays your flights back in 3D and says what was good and what to change.

1. Before the flight, switch the recording on in the plane: MORE > LOGBOOK > *RECORD OFF* (it then says *RECORD ON*). After it, open your aircraft in step 1 and press *Read computer* in step 6. On a server, ask its owner for the files named in step 6 and drop them on the page; only `log.csv` is really needed. *Show me an example* works without any files.
2. Every flight gets a grade from A to E. Click one: watch it from behind, from the tower or as a whole, with the instruments and curves beside it.
3. The debriefing names the points that count most. Press a time and you see that moment.
4. *Save to share* makes one file for friends. It opens in every browser and does not tell where in the world you flew.

When recording is on, the computer in the plane writes everything near the ground and only a little in cruise, so the last flight fits on it. It never takes more than four fifths of the free space. Read it after a flight you want to keep: the desktop program remembers 80 flights of each aircraft.

---

# Hovering craft

## Helicopters, multicopters, VTOLs, airships
They get their own flight core with its own touch screen, not this MCDU. The exception is a VTOL that is also a complete plane, see the next section.
- **First flight:** it climbs 3 blocks and makes small test movements for about 30 seconds. Leave 15 blocks free on every side.
- **HOME** is where it first took off. `land HOME` brings it back.
- **The screen** needs a golden monitor of 3x2 blocks or more that touches the computer or is joined to it by wired modem, or the computer's own window. A monitor that only the peripheral router reaches shows the page but cannot be touched. It has five pages:
  - **FLY:** TAKE OFF and LAND HERE (two taps each), HOVER, HOME, and - and + for ALT, SPD and HDG. FLY HEADING flies that way until you stop it, CIRCLE goes round, STICK lets you steer with buttons or the keys W A S D, SPACE, SHIFT, Q and E. While it comes down, GO AROUND takes it up again. STOP TAKEOFF works until it lifts off.
  - **MAP:** tap a spot, then FLY THERE (two taps, it hovers there), + WAYPOINT, SAVE PLACE or MOVE MAP.
  - **PLACES:** your landing pads. SEARCH finds a part of a name (also in the list of no-fly zones); on the computer itself just type. FLY & LAND (two taps) goes there. *HERE* marks the place it stands on: it takes off and lands there again. SAVE SPOT and TYPE X Z add one, + AIRPORT makes an airport (see below). Tap a name for HOVER ABOVE IT and ADD TO ROUTE; ROUTE > FLY ROUTE flies all its points in turn.
  - **TUNE:** the limits for speed, climb, sink and tilt, the terrain line, the cruise altitude, the engine check, and REPEAT TEST FLIGHT.
  - **PLANE:** the engines and what the check before takeoff found, MESSAGES and RADIO LINK. At the bottom of MESSAGES: *RECORD OFF* switches the recording of flights on (it is off by default) and off again, *DELETE* (two taps) removes the recordings (up to about 96 KB). Also as commands: `flightlog on`, `flightlog off`, `flightlog delete`.
- **MANUAL** (FLY page, after the first flight): you fly with S/W up and down, A/D turn, R/F faster and slower, SPACE stop. Let go and it keeps height, speed and heading. The keys work on the computer itself and on a Linked Typewriter that the peripheral router reaches (the desktop program enters its place). In the air, half a second on W, A, S or D takes over; on the ground S takes off when MANUAL is on. The limits on the TUNE page stay the protections. Hills only give a warning. Commands: `man on`, `man off`, `man spd N`, `man turn N`, `man up N`.
  - *Airships* have their own version of it, with the same keys. Letting go of a key sets the height and heading where the ship can stop. SPACE brakes with everything it has. It holds its nose while it hovers; without side engines it holds its place only ahead and back. Near the ground it sinks at 0.8 m/s at most, and slower while it swings.
  - *STICK* is the older way: it moves the craft directly ahead, back and sideways, and stops when you let go. Good for the last few metres.
- **Airports:** several pads and runways under one name. PLACES > + AIRPORT, then + PAD or + RUNWAY where it stands. Pads are called `CITY/P1`, `CITY/P2`; runways get their name from their direction, parallel ones with L, C and R (`CITY/09L`). FLY & LAND at the airport takes the nearest pad that is free. If another aircraft with the radio link takes it on the way, it goes to another one. Commands: `pad add CITY`, `rwy CITY add 600`, `land CITY`, `pad all CITY` deletes the airport.
- **Several landings:** every place in a route is landed at. It waits there (30 s, set on the ROUTE page or with `stay 60`) and flies on. DON'T GO and GO NOW are on the FLY page (`stay off`, `stay go`). Commands: `wp land CITY`, `wp roll CITY` (on the runway), `route`.
- **Runways for VTOLs:** `rwy NAME save LENGTH` at the beginning of the runway with the nose along it, then `rwy NAME takeoff` and `rwy NAME land`, or the buttons in PLACES. For an airport it picks the runway and direction: long enough, no hill in the way, nobody on it, then the shortest way. `rwy CITY land 27` chooses.
  - *Glideslope:* 2 degrees up to what it can follow, 15 at most, 6 at first. Each runway has its own. The steepest depends on its landing speed and the sink limit on TUNE: a light, slow VTOL reaches 15, a bigger one about 7. `rwy CITY/09 slope 8`.
  - *One way:* `rwy CITY/09 way 27`, `way both`.
  - *Taxiing:* `taxi CITY/P1`, `taxi X Z`, `taxi CITY takeoff`. The lift engines carry most of the weight and it turns on the spot. Up to 2000 m, straight ahead: it sees no buildings and no holes. It stops when it no longer gets closer or the ground gets steep. It needs the first test flight and the same three things as a runway.
  - *Who can:* Only for craft with at least 3 wheels, enough wing and engines that push forward and don't swivel; the desktop program counts the wheels. It refuses when the runway is too short, when it stands beside it or crooked, and when the terrain map shows a hill on the way in. On the final it goes around twice at most, then it hovers. `NO THRUST: STOPPING` means it stopped getting faster during the takeoff roll. A lift engine that stops while it rolls or flies on its wings is noticed only when that engine is needed again, usually within 20 seconds. Then it lands as after any engine failure. In the simulator (24 tries each) the bigger VTOL never crashed, but 3 times it kept hovering near the pad and did not land. A small light one crashed 4 times.
- **PLANE > MORE:**
  - *VOICE*: heights, "rotate", "positive rate", "autopilot off", traffic, engine failure, sink rate, terrain. It says heights only where it knows the ground: near the start, at a place or runway, or on the terrain map. Speaker as on a plane.
  - *HEAD-UP DISPLAY*: HUD glasses, or a second monitor. The first monitor stays for touching.
  - *LOGBOOK*: the last 30 flights with distance, time, top speed and touchdown (`/hover_logbook.txt`).
  - *OVERRIDE*: as on a plane, off by default. Two taps on the switch, then every topic marked *FREE* may be overridden; *SAFE* ones stay as they are. The first order says what can go wrong and ends with `AGAIN = GO`, the same order again within 20 seconds does it. Orders by radio never override. Switching it off brings all values back into the safe range. Commands: `override on|off|all|none`, or one topic: `override tilt off`.

    | Topic | Normally | With override |
    |---|---|---|
    | `takeoff` | refused: out of balance, would spin, jets too close to the ground, hardly any spare thrust | tries it. It still switches off when it tips over |
    | `runway` | refused: too short, a hill or a no-fly zone in the way | goes, and takes the runway with the least against it |
    | `speed` | 1 to 60 m/s | up to 200 |
    | `climb` | climb 0.5 to 15, sink 0.5 to 8 m/s | up to 40 and 20 |
    | `tilt` | 5 to 35 degrees | up to 60 |
    | `height` | above the terrain line and 4 m above the ground; no takeoff if the line is higher than it can hover | down to 1 m above the ground while it hovers, circles or flies a heading; flies below the line, as high as it can |
    | `glide` | up to what it can follow | up to 45 degrees. Too steep, and it comes in too high and goes around |
- **Airships:** put the engines a little above the centre of mass, towards the middle of the balloon, and heavy blocks in the keel. Engines far below make it lean and crawl.
- **Quadcopters:** propellers have no turning force in this mod, so it needs two small side propellers to turn its nose.
- **Rotors with sails** (propeller bearings): make the aircraft one piece *while the rotors stand still*. A bearing that already turns has taken its sails with it, and they stay behind in the world. Afterwards the rotors put themselves together as soon as the flight computer turns them.
- **Slow controls** (long relay lines, routers, big rotors): on the first flight it measures how late its commands arrive, up to half a second, and steers that much ahead.
- `ONLY ON AND OFF`: the lift engines can only be switched, nothing between. It cannot balance on that and stays on the ground. Give each engine its own speed controller.
- **If a lifting engine stops,** the computer notices it, usually within half a second (up to 3 seconds in a calm hover), and lands. Whether that works depends on how you build. Tested in the real game, one engine cut in the air: **six engines in a ring** and **four swivelling nozzles hung about 4 blocks below the arms** stayed level enough (21 degrees at most) and landed softly within about 2 blocks of the pad. **Four nozzles level with the centre of mass tipped over and crashed.** The computer works this out before every takeoff: `IF A LIFT ENGINE FAILS IT MAY TIP OVER: SIX ENGINES, OR HANG THE NOZZLES LOWER`. No such message (and no `NO SPARE LIFT`) means the calculation says it can level itself on what is left.
- **Switching the engine check off:** TUNE > *ENGINE CHECK* (tap ON, then SURE?), or `engcheck off`. Then it never reports a failed or fading engine and never lands because of one. Switched off in flight, it forgets a false alarm, uses all engines again and hovers where it is: tell it where to go. The setting stays until you change it, also after a restart. **But if an engine really stops, it does not balance on the others any more and will probably tip over.**
- **`POWER IS FADING: LANDING HERE`** (or `LANDING AT` a pad that is near enough): all engines together get weaker and weaker. It comes down while it still can. A dip, a wobble or a drop that stays does not trigger it: it flies on with what is left. In the simulator every type but one (a slow winged one with a pusher propeller) landed softly when the power went away within 2 minutes; within 25 seconds, or all at once, nothing helps.
- **`WEAK PITCH CONTROL: SHAKY WHEN THE SERVER LAGS`** (or ROLL): it flies well on a smooth server, but can wobble badly when the server keeps pausing. More distance between the engines, or more swivel angle, cures it.
- **`DRIFTED AWAY: TEST MOVEMENTS ONCE MORE`:** something pushed it away during the first test movements (uneven thrust, a bump, or lag). It goes back and tries again; if that fails too, it lands where it started.

### Terrain map for helicopters, quadcopters, VTOLs and airships

Hovering craft can use the same terrain map as the planes. With it, the craft no longer climbs above the highest mountain of the whole server for every trip. It climbs only as high as the hills on its own way ask for. There is nothing to set.

1. Make `heights.dat` with the desktop program (**Map of the land**, then **Make the map**), the same file as for the planes.
2. Drag it onto the screen of the craft's computer. It says TERRAIN MAP LOADED, and the FLY page shows TERRAIN MAP: LOADED.

What it does with the map:

- **Height.** It flies 35 m above the highest ground on the way: 25 m of air, and 10 m for trees and houses, which are not in the map. When the craft can hardly climb that high, it accepts 25 m. If you ask for more height, it flies higher. If you ask for less than is safe, it is raised.
- **Round the mountains.** If a mountain is too high for the craft, or going round is quicker, it flies round: GOING ROUND THE MOUNTAINS: Y 169, 1 BEND. The MAP page shows the bends.
- **No way.** Then it stays on the ground and says so: MOUNTAINS IN THE WAY. If you send it there while it flies, it hovers: NO WAY OVER OR ROUND THE HILLS: PICK ANOTHER PLACE.
- **In flight** it checks the rest of the way every three seconds, also after you pick another place or the wind pushes it aside. It climbs in time (HIGHER GROUND AHEAD) and never flies faster towards a hill than it can stop before it.
- **Landing** at a place whose ground height nobody gave: it comes down fast to 25 m above the ground, then slowly.
- **Emergencies.** With an engine out or little fuel it does not climb over hills to reach a pad. It lands at a pad it can reach at its height, or where it is. If the fuel will not last to the place it is going to, it says THE FUEL DOES NOT LAST THAT FAR: LANDING NEARER and comes down while the engines still run (only when it is told the fuel, see [Fuel reports](#fuel-reports-from-other-programs)).

The line on the FLY page:

| It says | It means |
|---|---|
| MAP: SAFE HEIGHT Y201 | the map has chosen this height |
| MAP: Y169, GOES ROUND | the same, on a way with bends |
| Y89, ROUND ZONE SAM | it flies round that no-fly zone |
| IN NO-FLY ZONE SAM · NO-FLY ZONE AHEAD | see *No-fly zones for hovering craft* |
| TERRAIN MAP: READING · MAP: LOOKING FOR A WAY | wait a moment |
| MAP: HILL AHEAD | it slows down or waits until it is high enough |
| MAP: HILL AHEAD, CLIMB | the same warning while you steer by hand |
| MAP: ONLY A PART KNOWN, MAP: THIS LAND UNKNOWN, TERRAIN MAP: A PART | the terrain line counts here, as without a map |
| TERRAIN MAP: UNREADABLE | make the file again and drag it once more. It flies as without a map |
| TERRAIN MAP: OFF (FAULT) | the map part had an error and is switched off. The craft flies on by the terrain line |

Good to know:

- **Keep a terrain line** (TUNE page). It still counts wherever the map does not know the land. An order by radio is accepted with a terrain line, or with a map that shows all of the way.
- When you steer by hand (STICK, FLY HEADING) it only warns: HILL AHEAD: CLIMB OR STOP. It does not stop for you.
- Trees higher than 10 m and tall towers are not in the map. Fly higher there.
- Forget the map: TUNE, the terrain line, **FORGET THE MAP** (two taps, on the ground).

### No-fly zones for hovering craft

The same zones as for the planes, for example around automatic turrets. They work with and without a terrain map.

**Make one:** MAP page, then **NO-FLY ZONES**.

- **+ CIRCLE** asks for the middle, the radius and, if you like, a height. If you tapped a spot on the map first, its X and Z are already filled in. Without a height the zone reaches up to any height.
- **+ CORNERS** takes you back to the map: tap the corners one after another, in the order you would walk round the area. UNDO takes the last one back, MOVE MAP puts it in the middle. Then SAVE.
- In the list, ON / OFF switches a zone off without deleting it, CHANGE is for its name, height and radius, and a tap on the zone shows it on the map. Zones are red there, light grey when switched off.

What the craft does with them:

- **On the way** it flies round them: GOING ROUND NO-FLY ZONE SAM: Y 89, 2 BENDS. It may also fly over a zone with a height, if that is quicker. A zone you add in flight counts at once.
- **A place inside a zone, or no way round:** on the ground it stays there and says so, in the air it hovers. Give the same order again and it flies through, for this flight only.
- **If it stands in a zone** or you draw one over it, it leaves by the nearest way out.
- **When you steer yourself** (STICK, FLY HEADING) it only warns: NO-FLY ZONE AHEAD: TURN OR STOP.
- **In an emergency** (engine out, fuel low) landing counts more than a zone.

Tried in the real game with a craft on four thrusters: round a circle and an area with corners on the way there and back, and a place inside a zone refused.

The commands are the same as for the planes: `zone GUNS 2000 -1500 900`, `zone BASE corner 2600 -800`, `zone GUNS off` and so on.

### Radio for helicopters, multicopters, VTOLs and airships
Put an ender modem on the computer in the aircraft. Tap PLANE, then RADIO LINK.

- **NEW CODE** makes a group code. Type the same code into your other aircraft, the tower and the remote. Without a code nothing is sent. Who can send orders, and who cannot: see *Radio link: other aircraft*.
- Now everybody in the group sees each other on the map, and aircraft on autopilot keep apart by themselves. If a pad is taken, yours waits beside it. Four aircraft on three pads work well; eight get along, but it is tight and some wait long.
- **REMOTE ALLOWED** (tap twice) lets the tower and the pocket remote send this aircraft. It is off until you want it. Whoever touches the controls always wins.
- The first flight needs somebody on board, and you must have told it once how high the land is (TUNE).
- **COME HERE, RIGHT TO ME** on the remote: it lands some metres beside you and says on which side. Keep away from that side.
- "PP-12 TAKES OFF THERE. ONCE MORE = ANYWAY" means somebody is moving close by. Wait, or tap again if you are sure.
- When you fly by hand it only warns you. Keeping apart is then your job.

- **GO TO, ITS PAD (HOME)** sends it back to where it first took off. **HOLD** stops it in the air, FLY ON lets it go on.
- The remote says beforehand what is still missing ("FIRST FLIGHT: SOMEBODY HAS TO BE ON BOARD", "SAY FIRST ON BOARD HOW HIGH THE LAND IS").

Tried in the real game with a craft on four thrusters: COME HERE (it landed 13 m beside the player), HOLD and FLY ON on the way, and back to its pad (0.1 m beside the middle). Several hovering aircraft at the same pad have been tested in the simulator only.

---

# PRO mode

Right-click the cockpit computer to open the MCDU. The left half of the screen works like an Airbus MCDU. The right half shows the flight mode annunciator (FMA), flight data and a heading-up map.

## VTOLs that are also planes
Like a Harrier: `fms.lua` flies it as a plane, and `hover.lua` flies only while the lift engines carry it. `pp_vert.lua` joins the two in one program on one computer. Everything in this reference about planes holds, plus:
- **Which aircraft:** a VTOL with wings, elevator, ailerons, at least 3 wheels, and engines that push apart from those that lift. No lift engine may swivel. The desktop program decides, does test flights for both halves, and writes `aircraft.txt` and `craft.txt`. If the plane half is not good enough, it says so and installs the hovering program alone.
- **Pads:** `pad NAME` saves one where it stands, `pad NAME X Z Y` anywhere, `pad NAME/P1 del` deletes one. They are entries in the airport list like runways: `dest CITY/P1`, `leg add CITY`. Other planes refuse them.
- **Takeoff:** `vto auto` (on a runway it rolls, anywhere else straight up), `vto up`, `vto roll`. It climbs 12 to 40 blocks, depending on its size, turns to the way and speeds up. The plane autopilot takes over when it is fast enough and the engines carry less than a quarter of the weight. On the first flight it measures what the wings carry on the way. If it is not fast enough 45 s after it stopped getting faster, it lands.
- **Landing:** the normal approach, aimed at a point above the pad. The lift engines take over in time to stop there. `ga` goes around until shortly before touchdown.
- **Hover:** `hover` stops it in the air, `auto` flies on, `land` comes down where it is.
- **If an engine fails:** a lift engine while hovering is treated as on any hovering craft. If it gets too slow on its wings at full power, the lift engines take over and it lands.
- **Space on the computer:** such a VTOL needs about 870 of 1000 KB. `mcdu.lua`, `hover.lua` and `pp_vert.lua` are packed and unpack at every start.

## What PRO mode is for

You do not need it: everything it can set is in Easy mode, too. Where the two differ, Easy is the simpler one:

| PRO page | In Easy mode |
|---|---|
| INIT, F-PLN, DIR, WPTS, ROUTES | FPLN, AIRPORTS and MORE > SAVED F-PLANS |
| HOLD | FPLN > tap the waypoint > HOLD PATTERN |
| PERF (takeoff, speeds, angles) | PERF > TAKEOFF, SPEEDS, VERTICAL |
| PERF APPR, ARRIVAL | PERF > APPROACH and its button TOUCHDOWN + FINAL; MISSED APPR |
| FCU (autopilot panel) | FLY, and the pages behind its numbers |
| PROG, POS | FLY and PLANE > FLIGHT DATA |
| PHASE | the buttons on FLY, PERF > TAKEOFF > JUST TAKE OFF |

Left out on purpose: the FROM airport (only a label) and the commands for testing (`/set`, `/kick`, `/save`).

## Using the MCDU

- **Typing** goes into the **scratchpad** (the grey line under the display).
- **Line select keys:** click a data line. The left half of a line is L1–L6 and the right half is R1–R6; a small arrow marks lines you can select.
  - Selecting a line with text in the scratchpad enters that text into the field.
  - Selecting it with an empty scratchpad opens or selects the item.
- **Scratchpad keys:**
  - Backspace (or **CLR**) deletes the last character. On an empty scratchpad it writes `CLR`.
  - Delete (or **DEL**) writes `CLR`. Select a line while `CLR` is in the scratchpad to delete or reset that entry.
- **Page keys:** DIR, PROG, PERF, INIT, DATA, F-PLN, FCU and ARPT (jumps to your destination in the F-PLN).
- **Other keys:**
  - `<PAGE` / `PAGE>` and the left/right arrow keys switch sub-pages.
  - UP/DN, the arrow keys or the mouse wheel scroll lists.
- **Raw commands:** type `/` plus a command, then press Enter (for example `/ap alt 150`).
- **Map range:** click the map to change it.
- **Colours:**
  - white: active
  - green: computed
  - blue: you can change it
  - magenta: constraints
  - amber: required or warning
  - yellow: temporary flight plan

## Entering waypoints

Type one of these into the scratchpad:

| Entry | Meaning |
|---|---|
| `ALPHA` | Waypoint from the database, an airport (its runway threshold) or `PPOS` |
| `2000/9000` | X/Z coordinates (named WP1, WP2 …) |
| `HOME/04` | Runway threshold |
| `HOME/090/5000` | Place/bearing/distance: 5000 m on bearing 090 from HOME |
| `ALPHA/2000/9000` | New named point; it is also saved to the database |

Altitude and speed constraints go on the right-hand line keys of the F-PLN page:

| Entry | Meaning |
|---|---|
| `140` | At 140 |
| `+140` | At or above 140 |
| `-130` | At or below 130 |
| `/90` | Speed 90 |
| `90/+140` | Speed 90 and at or above 140 |
| `CLR` | Remove the constraints |

## Pages

- **INIT**
  - CO RTE: load a saved route.
  - FROM/TO: for example `TST/HOME`. If the airport has more than one runway, the runway list opens.
  - Also: cruise altitude, cruise speed and present position.
- **F-PLN:** the flight plan.
  - Insert a waypoint: type it, then select the line it should go *before*.
  - Delete a waypoint: `CLR`, then select its line.
  - Open its revision page: select the line with an empty scratchpad.
  - Every change goes into a yellow **TMPY** plan. Press **INSERT\*** (R6) to apply it or **ERASE** (L6) to discard it.
  - In flight, the plan is replanned from the current TO waypoint; it never turns back to waypoint 1.
  - The approach legs come from the destination runway: pattern points, IF, FAF and the runway. Select one to open the ARRIVAL page.
- **LAT REV:**
  - DIR TO this waypoint
  - DELETE
  - NEXT WPT (insert after it)
  - NEW DEST
  - constraint
  - store the point as a database waypoint
- **DIR:** direct-to any remaining waypoint or the FAF, or type a new point (it becomes the next waypoint).
- **PROG:**
  - cruise altitude and VNAV target
  - TO waypoint and destination, with distance and time
  - cross-track error, vertical deviation, glideslope deviation and top of descent
  - learned lift constant, air pressure and hydraulics
- **PERF 1/2 (speeds):** VR, V2, climb/cruise/descent/approach speeds, climb and descent angles, max bank and default cruise altitude. These are saved, and they are the same settings as on the Easy page PERF.
  - **What you can type depends on your aircraft.** Speeds go from the slowest safe speed to VMO, so a slow propeller plane takes 30 and a fast jet 150. Anything else is refused, and the message names the limits, for example `OUT OF RANGE: 28-45`.
  - **Back to automatic:** press DEL (the line shows CLR), then the key next to the value.
  - VR and V2 can only be changed on the ground.
  - **A new aircraft:** no speed can be typed before its first flight (`FIRST FLIGHT: AUTOMATIC`), because nobody knows yet how fast it has to be. It finds that out itself.
- **PERF 2/2 (approach) for each runway; saved with the runway:**
  - glideslope angle
  - FAF height
  - IF distance
  - threshold crossing height
  - aim point
  - missed-approach side and altitude
  - **arrival via**: straight-in, or a left/right traffic pattern
  - pattern width
  - runway elevation and course
- **DATA:**
  - WAYPOINTS: add `NAME/X/Z`, or just `NAME` to store your present position.
  - RUNWAYS: add a runway at your present position by typing `APT`. Its number comes from your heading.
  - STORED ROUTES: select a route to load it, or save the active route under a name.
  - POSITION.
  - APPR opens the approach page of your destination, EASY MODE goes back to the touch display.
  - **Search:** in all three lists, letters in the scratchpad search the names while you type; the title counts them (`WAYPOINTS 2/16`). Select a line of the result as if the scratchpad were empty. If nothing fits, the whole list stays, so you can still type a new name.
  - In WAYPOINTS and RUNWAYS, select an item to copy its name into the scratchpad. In all three lists, `CLR` deletes it.
- **FCU 1/2:**
  - SPD: a number selects a speed (from the slowest safe speed to VMO); an empty selection returns to managed speed.
  - A/THR
  - HDG / LNAV
  - ALT / VNAV
  - V/S and FPA
  - AP1 on/off
  - APPR arm
  - **AUTO FLIGHT**: fully autonomous takeoff, route, approach and landing. Press it twice to confirm on the ground.
- **FCU 2/2:** TAKEOFF, GO AROUND, MANUAL and PARK (each needs a second press to confirm), TAXI, flap override and manual thrust.

## Holding patterns

On the LAT REV page of any waypoint, choose **<HOLD**, then set:
- the inbound course
- the turn direction: L/R, or an empty entry to toggle
- the leg: minutes like `1.0`, or a distance like `/5000`
- the laps: a number, or `CLR` for "until I exit"
- an optional hold height
- a radius: type a number of metres (50 to 30000) on the ENTRY key and the plane circles *round* the waypoint instead of over it; `CLR` there goes back

The page also shows which entry the plane will fly: DIRECT, TEARDROP or PARALLEL. Like real FMS changes, these edits go into a temporary plan, so press **INSERT*** to apply them.

- The plane flies over the fix, then flies the entry, then the racetrack: about 5 km × 3.8 km, roughly 4½ min a lap. Timing starts abeam the fix.
- While holding, the HOLD page shows the state and lap. **IMM EXIT*** leaves at the next pass over the fix; **RESUME*** cancels that.
- Holds are saved with routes. F-PLN marks them `HR`/`HL`, and the map draws the racetrack.
- **Missed-approach hold:** PERF page 2, **MA HOLD**. Set OFF, a number of laps, or `H` for manual exit. After a go-around the plane holds at MA1 before coming back in.

## A typical flight

1. INIT: type `TST/HOME`, press R1. Choose the runway if asked.
2. F-PLN: type waypoints and select the line *before* which each one goes. Add constraints on the right-hand keys. Press INSERT\*.
3. Optional: PERF, `PAGE>`, then ARRIVAL VIA to pick a traffic pattern.
4. DATA, STORED ROUTES: type a name and press L6 to save the route.
5. FCU: press AUTO FLIGHT twice.

## Manual flying (at the typewriter)

How to do it, step by step: [Fly it yourself](MCDU-GUIDE.md#fly-it-yourself). This is how it works.

Your keys ask for a movement and the computer moves the controls, as in an Airbus (*normal law*). It is the same in Easy and PRO. This chapter is about planes. Helicopters, multicopters, VTOLs and airships have a MANUAL of their own, see [Helicopters, multicopters, VTOLs, airships](#helicopters-multicopters-vtols-airships).

- **S** and **W** pull and push gently, **A** and **D** roll. How fast depends on what the plane can do. Let go and it keeps its flight path and its bank.
- **Bank:** let go, and it keeps up to 33°. Hold the key and it goes on to what the wings can carry at this speed and height, 67° at most. Slow or heavy planes have less. The flight page shows both numbers.
- **Turning:** up to 33° of bank it keeps the height by itself. Steeper, you pull.
- **Thrust:** AUTOTHRUST keeps the speed you set with R and F, and slows down by itself when you line up with a runway. With OWN THRUST, R and F set the thrust, and it stays yours.
- **The MANUAL switch.** On: you have the plane, from parked to parked, and taxiing, takeoff, flight and landing need no other button. Off: the autopilot has it. It is on the FLY page on the ground and in the air, and on the TAXI page. Switching it on in the air takes two taps, everything else one. On the first flight of a plane it asks once more.
- **Taking over in the air:** holding a flight key for half a second does the same, and the switch then shows MANUAL ON. The trip, the runway and the map stay.
- **Switching it off on the ground** stops the plane. Starting the automatic takeoff or ROLL switches it off too.

**The protections.** Page MANUAL FLIGHT: tap PROTECTIONS on the flight page, or MORE > EXTRAS > Override > MANUAL FLIGHT. All are on at first, except *Pull up*. Two taps switch one off, one tap switches it on. NORMAL puts everything back. The switches are kept after a restart. They only count while you fly; the autopilot always keeps its own limits, and Override does not change them.

| Switch | What it does | With it off |
|---|---|---|
| Bank angle | stops at the limit above | it banks as far as you hold the key |
| Nose angle | stops the nose at 30° up and 15° down, less if the plane cannot climb that steeply | no limit |
| Too slow | lowers the nose and gives full thrust for a moment before a stall | **it can stall** |
| Too fast | raises the nose and takes thrust away at VMO | it goes faster than is safe |
| Hard pulls | limits how hard it pulls and pushes | it pulls as hard as it can |
| Soft landing | slows the sinking just above a saved runway or with LAND HERE | it comes down as hard as you fly it |
| Pull up (off at first) | climbs away from the ground and from hills by itself | it only warns |

**Hills and mountains.** By hand the plane goes where you steer it, also low through a valley or into a hill. It warns you with PULL UP or HILL AHEAD, but it does not steer. It can only warn of what it knows: the height of the ground from a radar, the terrain map from the desktop program or the last airport. With *Pull up* on it steers away from the ground, and if you touch no key for 8 seconds while sinking low, the autopilot takes over.

**Landing.** Lined up with a saved runway, the page and the HUD show the distance, left or right, and high or low. The heights are called out as on an automatic landing. Below about 15 m the nose wants down a little, so you have to pull, as in the real one. After the touchdown it brakes by itself. Holding R then is a touch and go, or taxiing on once it is slower than 16 m/s. The switch stays on after the landing. Landings by hand are in the logbook, but the autopilot does not learn from them.

**On the ground.** The page shows the speed, the thrust, the speed to pull at and how much runway is left. Less than 30 % thrust is taxiing. If the plane stands for 3 seconds without thrust, it parks with the brakes on; the next push of R or of the lever lets it roll again. With MANUAL off the thrust fades out at 16 m/s, so that nobody takes off by accident.

**Taking off.** Give full thrust and pull. It works on a saved runway and on open ground. It does not know whether open ground is free ahead, and says so. ROTATE comes at the speed to pull. On the first flight of a plane it does not know that speed yet and says PULL GENTLY AND WAIT. SPACE or F stops the takeoff.

**Landing where there is no runway: LAND HERE.** Tap it on the flight page, or type `/landhere`. You then get the same help as above a runway: slower for the approach, a soft touchdown, brakes on the ground. For that it needs the height of the ground there, and the page shows where it has it from:

- *seen by the radar*: exact, if a radar looks down from the plane.
- *from the height map*: good to about 2 m.
- *a guess*: the height of the last airport. Set it with the four buttons (−10, −1, +1, +10) to the Y of the ground, for example from F3 or a map.

If the ground is lower than you said, it goes on sinking gently until the wheels touch. If it is higher, the touchdown is harder, so better set it too high than too low. It does not look for trees, holes or slopes. NOT HERE switches it off.

**HUD.** While you fly by hand it also shows a small diamond where the path goes if you let go, and orange marks at the bank limit. Lined up with a runway, a cross shows where to steer. Protections that are off stand in red at the top.

**Joystick.** Any device that sends four redstone signals from 0 to 15, one for each direction. They can arrive at the sides of the flight computer or of redstone relays. [How to set it up](MCDU-GUIDE.md#a-joystick). 1 and 2 count as the middle. A light touch, up to 4 of 15, does not take the plane from the autopilot.

**PRO commands:** `/protect` says what is on. `/protect bank off`, `/protect all on`; the names are `bank`, `nose`, `slow`, `fast`, `g`, `soft` and `gnd` (Pull up). `/man` for the switch (`/man on`, `/man off`), `/landhere` for LAND HERE, `/landhere y 70` with the height of the ground, `/landhere off`, `/stick learn` and `/stick off` for the joystick.

The height limit of the thin air (about Y 230 with the default air curve) counts for you too.

**Tested only in the simulator so far.** A simulated pilot who reacts 0.35 to 0.6 seconds late landed eight different planes by hand, also in gusts and on a slow server. 15 of 18 landings were good. The other three were a slow-rolling plane that never got lined up after starting 40 m beside the line, a hop on the runway with the slow pilot, and a touchdown 15 m beside the middle in gusts. None crashed.

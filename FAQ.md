# Questions and answers

What to change when the plane flies, but not the way you want it to.

- Everything here is on the **Easy** screen. **PERF → APPROACH** means: tap PERF, then APPROACH.
- **Light blue** numbers are automatic, **yellow** ones you set yourself, **red** ones are beyond the safe limits.
- Change one thing at a time, then watch a landing.

**Landing:** [It flies far out before it lands](#why-does-it-fly-so-far-out-before-it-lands) · [The final leg won't get shorter](#the-final-leg-wont-get-any-shorter) · [It keeps going around](#why-does-it-keep-going-around) · [Too steep or too flat](#it-comes-in-too-steeply-or-too-flat) · [Touches down too far along](#it-touches-down-too-far-along-the-runway) · [Lands too hard](#it-lands-too-hard) · [Lands from the wrong side](#it-lands-from-the-wrong-side) · [The airport is red](#why-is-an-airport-red)

**On the way:** [Round trip](#how-do-i-fly-a-round-trip) · [It flies too high](#why-does-it-fly-so-high) · [Too slow](#can-it-fly-faster) · [Wide turns](#why-does-it-turn-so-wide) · [Fly it myself](#can-i-fly-it-myself) · [Landing without a runway](#can-i-land-where-there-is-no-runway) · [Close to mountains](#can-i-fly-close-to-mountains) · [It won't lean further](#it-wont-lean-further-or-dive-when-i-fly) · [Slow climb or descent](#can-it-climb-or-descend-faster) · [Mountains](#does-it-see-mountains) · [Slow server](#the-server-is-slow-is-that-dangerous)

**Takeoff:** [The takeoff is stopped](#why-does-it-stop-the-takeoff)

**Settings:** [Back to automatic](#how-do-i-undo-a-setting) · [Beyond the limits](#it-says-that-is-the-limit-but-my-plane-can-do-more) · [Stop learning](#it-flies-perfectly-now-how-do-i-keep-it-that-way) · [A second aircraft](#can-i-use-the-same-settings-on-another-aircraft)

**Problems:** [Flaps the wrong way round](#the-flaps-move-the-wrong-way) · [False engine warning](#it-says-an-engine-stopped-but-it-did-not) · [Fuel](#why-does-it-not-warn-me-about-fuel) · [Covered monitor](#blocks-cover-a-part-of-the-monitor) · [Different on the server](#it-flies-worse-on-the-server-than-in-my-test-world) · [It stopped in mid-air](#it-stopped-in-mid-air-when-i-got-off) · [Others and my plane](#can-other-players-take-control-of-my-plane)

---

## Landing

### Why does it fly so far out before it lands?

Before it lands, the plane lines up on a long straight stretch, the **final leg**. The automatic length also suits heavy, slow-turning planes. An agile plane needs much less.

![Two screens: PERF, APPROACH, TOUCHDOWN + FINAL, then minus at Final leg](docs/guide/faq-final.png)

1. Tap **PERF**, then **APPROACH**.
2. Check the runway at the top. **NEXT** goes to the next one. Every landing direction has its own settings.
3. Tap **TOUCHDOWN + FINAL**.
4. Tap **−** at **Final leg**. Each tap makes it up to 500 m shorter.

Start with about half and watch a landing. If it lines up well, make it shorter still. Agile planes can go down to about 1 km. Heavy planes that roll slowly need more.

A short final also means coming in lower, so look for hills yourself. Set it on the ground or on the way there: on the final approach it is too late.

*PRO mode: PERF, second page, IF DISTANCE, in metres.*

### The final leg won't get any shorter

| It says | What to do |
|---|---|
| **THE TERRAIN LINE NEEDS IT: STEEPER, OR OVERRIDE** | The plane stays above your terrain line until the final begins. You set the glideslope yourself, so it can't come down more steeply. Go **BACK** and tap the yellow number at **G/S**: automatic again. |
| **THE TERRAIN LINE NEEDS IT. SHORTER: OVERRIDE** | It already comes down as steeply as it can. Is the line higher than your mountains really are? Lower it: **PERF → VERTICAL → Terrain line**. If the land there is clear, [Override](#it-says-that-is-the-limit-but-my-plane-can-do-more) lets the plane go below the line. |
| **THAT IS THE LIMIT FOR THIS PLANE** | A hill before the runway or the plane itself needs this length. |

### Why does it keep going around?

It breaks off a landing when it is not lined up, too high or too fast. After three tries it flies to another airport. The message says what was wrong.

- **You made the final leg shorter?** Make it longer again. Or let the plane do it: on the same page, tap **after a miss** so that it says **LONGER**.
- **TOO HIGH:** make the final leg longer or the glideslope flatter.
- **It comes down beside the runway:** the saved ends of the runway are probably wrong. Save them again: [Save your first runway](MCDU-GUIDE.md#3-save-your-first-runway).
- **The runway is ending:** see [It touches down too far along the runway](#it-touches-down-too-far-along-the-runway).

### It comes in too steeply, or too flat

**PERF → APPROACH**, then **-.5** or **+.5** at **G/S**. That is the angle of the final approach. 2.5 to 3 degrees is normal. Steeper keeps it higher above houses and trees, but heavy planes then need more runway.

The plane also picks a steeper angle by itself when you chose HILLS or MOUNTAINS, gave it a hill before the runway, or shortened the final leg while a terrain line is set. To change the angle for all airports: **PERF → VERTICAL → Glideslope**.

### It touches down too far along the runway

**PERF → APPROACH → TOUCHDOWN + FINAL**:

- **Aim point:** where it touches down, in metres from the start of the runway. Tap **−**.
- **Threshold:** how high it crosses the start of the runway. Lower lands earlier.

If it still floats along the runway, make **Vapp** on the page APPROACH 1 or 2 m/s slower.

### It lands too hard

**PERF → APPROACH**: make **Vapp**, the approach speed, 1 or 2 m/s faster. Set **G/S** back to 2.5 or 3 degrees if you made it steeper. A faster landing needs more runway.

### It lands from the wrong side

- **This time:** tap **FPLN**, then the line with **LAND**, and choose the other end.
- **Always:** **AIRPORTS → OPEN → EDIT → RULES**. Choose the direction you don't want at the top, and tap **LANDING OK** so that it says **NO LANDING**.

### Why is an airport red?

The plane can't land there, and the word beside it says why: *too short*, *hill*, *no landing*, *thin air* or *no-fly zone*.

For *too short*, the plane works out from its own landings how much runway it needs. A longer runway or a lighter plane helps. If you are sure it fits, use [Override](#it-says-that-is-the-limit-but-my-plane-can-do-more).

---

## On the way

### How do I fly a round trip?

Tap the airport you are at. It is the first one in the list and says **here**. The plane takes off, flies round and lands there again. Not on the runway yet? The next page tells you, and you line up before TAKE OFF.

Helicopters, multicopters, VTOLs and airships: **PLACES**, then **FLY & LAND** at the place that says **HERE**.

### Why does it fly so high?

It stays at least 40 m above the **terrain line**, the highest ground you told it about. If your mountains are lower than that, change the line: **PERF → VERTICAL → Terrain line**. The desktop program can [read the right number from your world](MCDU-GUIDE.md#the-better-way-a-map-of-the-land).

Without mountains, choose FLAT and set **Cruise alt** on the same page.

### Can it fly faster?

**PERF → SPEEDS**. The button at *Auto cruise* should say **MAX CRUISE**; if it says **ECON**, tap it. Or set **Cruise** yourself. It never flies faster than **VMO (max)**. High up the air is thinner and most planes are faster: **PERF → VERTICAL → Fastest at** shows the best altitude.

### Why does it turn so wide?

**PERF → SPEEDS → Bank limit**. More bank means tighter turns, up to 30 degrees. Slower planes turn tighter too.

### Can I fly it myself?

Yes. Hold **W**, **S**, **A** or **D** for half a second and you have it. Tap **MANUAL ON** to give it back. To taxi and take off yourself, tap **MANUAL** while parked, then give full thrust and pull with **S**. You need a typewriter or a joystick in the plane. How it works: [Fly it yourself](MCDU-GUIDE.md#fly-it-yourself).

Helicopters, multicopters, VTOLs and airships have a **MANUAL** button too: [Fly a hovering craft yourself](MCDU-GUIDE.md#fly-a-hovering-craft-yourself).

### Can helicopters have several landing pads at one airport?

Yes. **PLACES → + AIRPORT**, then stand on each pad and tap **+ PAD**. **FLY & LAND** takes the nearest free one. See [Airports with several pads and runways](MCDU-GUIDE.md#airports-with-several-pads-and-runways).

### My helicopter or VTOL refuses something. Can I do it anyway?

**PLANE → MORE → OVERRIDE**, two taps on the switch. Then give the same order twice. **It can crash.** See [When it says no](MCDU-GUIDE.md#when-it-says-no).

### My VTOL is built like a Harrier. Does it get everything a plane has?

Yes, if it has wings, an elevator, ailerons, at least 3 wheels, and separate engines for lifting and for pushing. Then the desktop program gives it the plane autopilot, and it still takes off and lands straight up and down. See [VTOLs that are also planes](MCDU-GUIDE.md#vtols-that-are-also-planes).

### Can my VTOL take off and land like a plane?

One built like a Harrier can, see the question above. For others: yes, if it has at least 3 wheels, enough wing and engines that push forward. Make an airport in **PLACES**, add the runway with its length, then use **ROLL + TAKE OFF** and **LAND ON WHEELS**. See [Use a VTOL like a plane](MCDU-GUIDE.md#use-a-vtol-like-a-plane).

### Can I land where there is no runway?

Yes, by hand. Fly to a flat, open place, tap **LAND HERE** and set the height of the ground there. Taking off works from open ground too. See [Fly it yourself](MCDU-GUIDE.md#fly-it-yourself).

### Can I fly close to mountains?

Yes, by hand. It warns you with **PULL UP** or **HILL AHEAD**, but it doesn't steer against you, so you can also hit them. To have it pull up by itself, tap **PROTECTIONS** on the flight page and switch **Pull up** on.

### It won't lean further or dive when I fly

Those are the protections. They stop you before the plane stalls or breaks a speed limit. Tap **PROTECTIONS** on the flight page and switch one off with two taps. **The plane can crash then.** These switches have nothing to do with Override.

### Can it climb or descend faster?

- **On every trip:** **PERF → VERTICAL**, then **Climb FPA** or **Desc. FPA**. With a steeper descent it also starts down later.
- **Just now:** tap **FLY**, then the number at **ALT**. Choose a height, then set **V/S**, in metres per second.

### Does it see mountains?

No. It only knows what you tell it: the terrain line, hills you typed in, and the terrain map from the desktop program. The map is the best way, because the plane then flies round the high peaks. See [Hills and mountains](MCDU-GUIDE.md#10-hills-and-mountains).

### The server is slow. Is that dangerous?

No. The autopilot counts the ticks of the game, so it flies the same way, only in slow motion. Arrival times are in real time and change when the server gets slower or faster.

---

## Takeoff

### Why does it stop the takeoff?

The message after TAKEOFF REJECTED says why. The most common ones:

| It says | What to do |
|---|---|
| **THE RUNWAY WAS ENDING** | Use a longer runway, or make the plane lighter. |
| **TOO WEAK TO FLY** | More engines or less weight. Check that all engines have fuel. |
| **THE NOSE DID NOT COME UP** | The elevator doesn't work or is too small, or the plane is too heavy in front. |
| **A CONTROL SEEMS REVERSED** | See [The flaps move the wrong way](#the-flaps-move-the-wrong-way). |

All others are in the [reference](REFERENCE.md#messages-when-a-takeoff-is-stopped).

---

## Settings

### How do I undo a setting?

Tap the yellow or red number. It turns light blue, and the computer decides again.

**ALL AUTO** resets more at once:

- On the pages TAKEOFF, SPEEDS and VERTICAL (two taps): all speeds, angles and the bank limit. What you set for single runways stays.
- On the approach pages: only this page, for this runway.

### It says that is the limit, but my plane can do more

**MORE → EXTRAS → Override**, then tap the switch at the top twice. Refusals then become warnings: the first tap says what can go wrong, the same tap again does it. Every setting shows its safe range in green, and values beyond it are red. So you can go beyond the limit with one setting and keep the others safe.

The same page has a list of topics, such as speeds, bank and glideslope. Tap one so that it says **SAFE**, and Override leaves it alone.

**Your plane can crash with it.** One tap on the switch turns it off and brings all values back inside their limits. More: [Override](REFERENCE.md#override-more--extras).

### It flies perfectly now. How do I keep it that way?

Open **PLANE** and tap **LEARNING ON**, so that it says **LEARNING OFF**. After you rebuild the plane, switch it on again.

### Can I use the same settings on another aircraft?

Yes, if it is built the same, also from single player to a server: [Two aircraft that are built the same](MCDU-GUIDE.md#two-aircraft-that-are-built-the-same).

---

## Problems

### The flaps move the wrong way

Park the plane. **PERF → SYSTEMS → CONTROLS**, then tap **NOSE UP**, **ROLL RIGHT** and **NOSE RIGHT** and look from outside. **TURN ROUND** beside a group reverses it. What must move where: [Controls that go the wrong way](REFERENCE.md#controls-that-go-the-wrong-way).

### It says an engine stopped, but it did not

**PERF → SYSTEMS → Engines: CHECK ON**, two taps, so that it says **CHECK OFF**. After that it doesn't notice a real engine failure either.

### Why does it not warn me about fuel?

It assumes that there is enough until something tells it the fuel. **MORE → EXTRAS → FUEL → Read tanks** lets it look into the tanks. Your own program can report the fuel too: [Fuel: let a program tell it](MCDU-GUIDE.md#fuel-let-a-program-tell-it).

### Blocks cover a part of the monitor

**MORE → EXTRAS → MONITORS**. Tell it which edge is covered, and the page moves to the free part.

### It flies worse on the server than in my test world

The server may have different air: some change how thin it gets with the height. [Give your test world the same air](MCDU-GUIDE.md#test-world-with-the-air-of-your-server), and set the plane up there again.

### It stopped in mid-air when I got off

When no player is near, a server usually stops that part of the world, and the computer with it. Stay on board.

### Can other players take control of my plane?

Not by radio, unless you let them. The radio link is off at first. Orders only work with your group code, and only while **REMOTE ALLOWED** is on. Whoever can reach the computer itself can use it, so protect the plane with a land claim. More: [Radio link](REFERENCE.md#radio-link-other-aircraft).

---

Still stuck? Look up the message in the [reference](REFERENCE.md#what-the-message-row-says), or open an [issue](../../issues) with the message and what the plane did.

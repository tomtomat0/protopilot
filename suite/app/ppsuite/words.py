"""The flight core for hovering aircraft (suite/hover/hover.lua) speaks in capitals, because it speaks to a small screen. Here every one of its messages becomes a plain sentence, and where there is one, a cure.
core(text) -> {"key": what it is about (the same keys as the cards of check.hover), "light", "title", "text", "fix"} or None if the message is not known."""
import re

AWAY = {"NOSE": ("nose", "tail"), "TAIL": ("tail", "nose"), "RIGHT SIDE": ("right side", "left"), "LEFT SIDE": ("left side", "right")}


def engine(i):
    """prop1 -> Propeller 1 (the names of step 2)"""
    m = re.fullmatch(r"(rotor|prop|jet)(\d+)", str(i).strip().lower())
    return "%s %s" % ({"rotor": "Rotor", "prop": "Propeller", "jet": "Thruster"}[m[1]], m[2]) if m else 'the engine "%s"' % str(i).strip()


def heavy(side, how):
    down, other = AWAY[side]
    return "It is too heavy at the %s: %s." % (down, how), "Move heavy blocks towards the %s, or more lift towards the %s." % (other, down)


TWO = "Add two small propellers that push forward, one left and one right of the middle, at the height of the centre of mass (the white ball in the picture). Give each its own rotation speed controller: then they also turn it."
# (pattern, key, light, title, text, cure); text and cure may be functions of the match
SAYS = [(re.compile(p), k, l, t, s, f) for p, k, l, t, s, f in [
    # ---- it refuses to take off
    (r"NOT CONNECTED: (.*?)\. Check the(?:se|ir)", "control", "red", "Control", lambda m: "The computer cannot reach these parts: %s." % m[1], "Connect them with a wired modem and cable, and right-click every modem until its ring is red. Then compare their names with the list in step 5."),
    (r"NO ENGINES IN THE CRAFT FILE", "control", "red", "Control", "The autopilot knows no engine of this aircraft.", "Read the aircraft in again, check in step 2 that its engines are found, then tune and install it again."),
    (r"IT WOULD SPIN: the side propeller", "yaw", "red", "Turning", "Its sideways propeller hangs on the same shaft as the main rotor, so it always pushes along and turns the nose away.", "Put a directional gearshift or a rotation speed controller of its own in front of the sideways propeller."),
    (r"IT WOULD SPIN: nothing balances", "yaw", "red", "Turning", "Nothing holds against the turning force of its rotor, so it would spin.", "Add a sideways propeller at the tail, or a second rotor that turns the other way."),
    (r"TOO HEAVY: the engines lift only (\d+) %", "lift", "red", "Hovering", lambda m: "It is too heavy: its engines lift only %s %% of its weight." % m[1], "Take weight off, or add rotors, sails or thrusters."),
    (r"TOO HEAVY: it lifts, but", "lift", "red", "Hovering", "It just leaves the ground, but nothing is left to climb or to steer.", "Take weight off, or add rotors, sails or thrusters."),
    (r"ONLY ON AND OFF", "control", "red", "Control", "The computer can only switch the rotors that lift it on and off, nothing between, so it cannot hold its balance.", "Give each rotor its own rotation speed controller and connect it to the computer with a wired modem."),
    (r"TOO HEAVY: full power", "lift", "red", "Hovering", "Full power did not lift it off the ground.", "Check that all engines run and have fuel. If they do: take weight off, or add rotors, sails or thrusters."),
    (r"TOO HEAVY TO CLIMB", "lift", "red", "Hovering", "It got too weak to climb any higher and landed where it was.", "Take weight off, or add rotors, sails or thrusters. The air gets thinner higher up, so a lower terrain line helps too."),
    (r"(NOSE|TAIL|RIGHT SIDE|LEFT SIDE) HEAVY: it would hang (\d+)", "balance", "red", "Balance", lambda m: heavy(m[1], "it would hang %s degrees askew" % m[2])[0], lambda m: heavy(m[1], "")[1]),
    (r"(NOSE|TAIL|RIGHT SIDE|LEFT SIDE) HEAVY: the centre of mass is ([\d.]+)", "balance", "red", "Balance", lambda m: heavy(m[1], "the centre of mass is %s blocks away from the middle of the lift, more than the engines can balance" % m[2])[0], lambda m: heavy(m[1], "")[1]),
    (r"CANNOT HOLD ITSELF LEVEL: nothing on board can (roll|pitch)", "tilt", "red", "Staying level", lambda m: "Nothing on it can %s, so it would tip over." % ("lean it left and right" if m[1] == "roll" else "raise and lower its nose"),
     lambda m: "Give the engines %s their own speed controllers, or use a gyroscopic propeller bearing high above the centre of mass." % ("on the left and on the right" if m[1] == "roll" else "at the front and at the back")),
    (r"THE JETS NEED FREE ROOM BELOW: .*?(\d+) %", "lift", "red", "Hovering", lambda m: "Its thrusters stand too close to the ground: there they give only %s %% of the lift it needs." % m[1], "Make the landing gear longer, or use stronger thrusters."),
    (r"CANNOT TRAVEL", "forward", "red", "Moving forward", "Nothing pushes it forward, and it always hangs straight below its rotor, so it cannot lean to move either.", TWO),
    (r"TOO MUCH GAS", "lift", "red", "Lift", "Its balloon and levitite carry more than its weight even with the burners off: it would rise and never come down.", "Add weight, or take some levitite away."),
    (r"IT ONLY TURNS ONE WAY", "yaw", "red", "Turning", "Its sideways propeller can only push to one side, so it can turn only one way.", "Put a directional gearshift or a rotation speed controller in front of it: then the computer can turn it round."),
    (r"CANNOT STEER", "yaw", "red", "Turning", "Nothing can turn its nose or move it sideways strongly enough.", "Add a sideways propeller at the nose or tail with its own speed controller. If it has a propeller left and right that push forward, give each its own speed controller: then these turn it."),
    (r"AIR TOO THIN: it can hover up to Y (-?\d+), the terrain line asks for Y (-?\d+)", "height", "red", "Highest height", lambda m: "It can hover up to height %s, but your terrain line asks for height %s." % (m[1], m[2]), "Make it lighter or stronger. If there are no such mountains where you fly, set a lower terrain line."),
    (r"TIPS OVER", "balance", "red", "Balance", "It began to tip over close to the ground, so the engines were switched off.", "Three things can cause this: the lift is not above the centre of mass, an engine did not run, or two engines are wired the wrong way round. Compare the names of the parts with the list in step 5."),
    (r"TIPPED OVER", "balance", "red", "Balance", "It tipped over. The engines were switched off.", None),
    (r"ON ITS SIDE", "balance", "red", "Balance", "It lay on its side with running engines. They were switched off.", None),
    # ---- it flies, but
    (r"HANGS (\d+) DEGREES CROOKED", "balance", "yellow", "Balance", lambda m: "It hangs %s degrees askew." % m[1], "Move heavy blocks until the rotor stands above the centre of mass."),
    (r"THE GYROSCOPE FIGHTS", "tilt", "yellow", "Staying level", "A gyroscope on it holds it upright. So it does not lean, and only its propellers move it.", "This is fine. To make it fly faster, take the gyroscope off or add propellers that push forward."),
    (r"LITTLE SPARE THRUST \((-?\d+) %\)", "lift", "yellow", "Hovering", lambda m: "It has only %s %% more thrust than it needs to hover." % m[1], "Take weight off or add lift. Do not load anything extra."),
    (r"CANNOT TURN: ", "yaw", "yellow", "Turning", "It cannot turn its nose, but it can fly in every direction without turning.", "To turn it, put a small sideways propeller at the nose and one at the tail, each with its own speed controller."),
    (r"TURNS SLOWLY", "yaw", "yellow", "Turning", "It turns its nose slowly.", "A sideways propeller farther from the middle, or a stronger one, turns it faster."),
    (r"NO DRIVE", "forward", "yellow", "Moving forward", "Nothing pushes it forward: it only goes up and down.", TWO),
    (r"ENGINES FAR FROM THE CENTRE", "forward", "yellow", "Moving forward", "Its drive pushes far above or below the centre of mass. With full push it would tip over, so the autopilot pushes only gently.", "Put these propellers at the height of the centre of mass: then it may fly faster."),
    (r"NO SPARE LIFT: IF THE LIFT ENGINE FAILS", "spare", "yellow", "If an engine fails", "All its lift hangs on one shaft or one engine. If that stops, it falls.", "That is normal for a helicopter. Keep its engines full of fuel, and fly over open land."),
    (r"NO SPARE LIFT: IF ONE LIFT ENGINE FAILS", "spare", "yellow", "If an engine fails", "If one of the engines that lift it stops, it falls: the others cannot carry it alone.", "Make it lighter, or use six engines that lift, or stronger ones."),
    (r"NO SPARE LIFT: IF (.*?) FAILS", "spare", "yellow", "If an engine fails", lambda m: "If %s stops, it falls: the others cannot carry it alone." % " or ".join(engine(x) for x in m[1].split(" OR ")), "Make it lighter, or add lift on that side."),
    (r"WEAK (PITCH|ROLL) CONTROL", "tilt", "yellow", "Staying level", lambda m: "It has little strength to %s. It becomes shaky when the server lags." % ("raise and lower its nose" if m[1] == "PITCH" else "lean left and right"),
     lambda m: "Put the engines that lift it farther apart, towards %s." % ("the nose and the tail" if m[1] == "PITCH" else "the left and the right side")),
    (r"IF A LIFT ENGINE FAILS IT MAY TIP OVER", "spare", "yellow", "If an engine fails", "If one of the engines that lift it stops, it may tip over and crash.", "Six engines that lift are safer than four. With thrusters it also helps to hang them lower. Until then: enough fuel in every engine, and open land below."),
]]


def core(text):
    s = str(text or "").strip()
    for p, key, light, title, say, fix in SAYS:
        m = p.match(s)
        if m:
            return {"key": key, "light": light, "title": title, "text": say(m) if callable(say) else say, "fix": fix(m) if callable(fix) else fix}
    return None


# what it said on a simulated flight that did not end on the pad
WAY = ((r"NO PROGRESS", "it did not get any closer to the pad and went down where it was"), (r"TOO HEAVY TO CLIMB", "it was too weak to climb over the way and went down where it was"), (r"ENGINE (\S+) FAILED", "it took %s for broken and went down"),
       (r"TEST MOVEMENTS STOPPED: LANDING", "it drifted away in its test movements"), (r"LOW FUEL", "it ran low on fuel"))


def way(said):
    """The reason why a flight ended somewhere else, from all that the core said on it"""
    for s in reversed(said):
        for p, t in WAY:
            m = re.match(p, s)
            if m:
                return t % engine(m[1]) if "%s" in t else t
    return None


def refusal(text):
    """Did the core refuse to fly with these words?"""
    c = core(text)
    return c if c and c["light"] == "red" else None

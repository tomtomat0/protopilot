# made-up planes with propellers for the simulator: python3 tools/sim/mkprop.py  writes tools/sim/planesprop/*.lua
# (law of the propellers: harness.lua, propStep; the shape of the plane by the rules of mkfuzz.py, without its chance)
import math, os
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "planesprop")
def plane(name, what, mass, v9, props, small=False, fwd=0, tail=False, el=1.0, ail=1.0, elevon=False):
    """v9 = speed at which the wings carry it at 9 degrees (it lifts off at about 0.89 of that); props = [(sideways, sails on each, how many on this control, sign, rpm)]"""
    sz = (mass / 2106) ** (1 / 2.4); N = round(mass * 11 / (.97 * .592 * v9))
    span, tl, nose = round(39.5 * sz), round(max(6, 30 * sz)), round(max(5, 30 * sz)); gh = max(2, round(5 * sz)); x0 = 20; sx = x0 + tl - 1; hs = max(3, int(span * .75))
    e, a = .0738 * (30 / tl) ** 1.5 * el, .0289 * (39.5 / span) ** 1.5 * ail
    eng = []
    for i, (z, s, n, sg, rpm) in enumerate(props):
        near = 6 if len(props) == 1 else 4      # several propellers on one control: beside each other; many small ones: a block of six by four
        at = [(x0 + 2, 0, z)] if n == 1 else [(x0 + 2, 0, z - near), (x0 + 2, 0, z + near)] if n == 2 else [(x0 + 3, 2 + k // 6, k % 6 * 2 - 5) for k in range(n)]
        F, a0, tau = (rpm * n, .1 * rpm, .31) if small else (s ** 1.5 * rpm * .2 * n, math.sqrt(s) * rpm * .05, .125 * math.sqrt(s))
        eng.append("{ %d, 0, %d, prop = { F = %.0f, a = %.1f, tau = %.2f, rpm = %d, sign = %d, n = %d, sails = %d, ctl = { %d, 1, %d },%s at = { %s } } }" % (x0 + 2, z, F, a0, tau, rpm, sg, n, 1 if small else s, x0 - 3, i - (len(props) - 1) // 2, " small = true," if small else "", ", ".join("{ %d, %d, %d }" % p for p in at)))
    wh = [(x0 - nose + 2, -gh, 0), (x0 + 2, -gh, -max(2, int(3 * sz))), (x0 + 2, -gh, max(2, int(3 * sz)))] if not tail else [(x0 - 2, -gh, -3), (x0 - 2, -gh, 3), (sx - 1, -gh + 1, 0)]
    s = [(sx - 1, 0, -hs, "pitch = 0.5, roll = 0.5"), (sx - 1, 0, hs, "pitch = 0.5, roll = -0.5")] if elevon else [(x0 + 1, 1, -hs, "roll = 1"), (x0 + 1, 1, hs, "roll = -1"), (sx, 1, -2, "pitch = 1"), (sx, 1, 2, "pitch = 1")]
    s.append((sx, 4, 0, "yaw = 1"))
    open(os.path.join(OUT, name + ".lua"), "w").write(f"""-- {what}
return {{ P = {{ mass = {mass}, N = {N}, K0 = {N}, thrustMax = 1, dragK = {mass * .16:.0f}, elEff = {e:.4f}, qDamp = {.5 / sz ** .6:.2f}, Ma = {e * .087 * .8:.5f}, alpha0 = 4.5,
 ailEff = {a:.4f}, pDamp = {min(4, .383 * (39.5 / span) ** 1.2):.2f}, gearY = {63 + gh + 1.2:.1f}, tailStrike = {min(14, max(4.5, math.degrees(math.atan(.55 * gh / tl)))):.1f}, gndDrag = 0.1 }},
 com = {{ 1000, 100, 1000 }}, fwd = {fwd}, rr = {{ 0, 0, -1 }}, engKN = 1, reach = {{ {max(40, sx + 5)} }},
 engines = {{ {", ".join(eng)} }},
 wheels = {{ {", ".join("{ %d, %d, %d }" % p for p in wh)} }},
 surf = {{ {", ".join('{ %d, %d, %d, face = "up", %s }' % p for p in s)} }},
 router = {{ {-x0}, 0.5, 0 }}, size = {{ span = {span}, tipH = {gh * .9:.1f}, tail = {tl}, tailH = {gh * .6:.1f}, nose = {nose}, noseH = {gh * .6:.1f} }}, inertia = {{ {mass * tl ** 2 / 2:.0f}, {mass * tl ** 2 / 2:.0f}, {mass * span ** 2 / 30:.0f} }} }}
""")
P = plane
P("light1", "light and slow: lifts off at about 20 m/s, one propeller with 25 sails", 200, 22.5, [(0, 25, 1, 1, 256)])
P("light1b", "the same, its propeller pushes ahead when it turns backwards, nose the other way", 200, 22.5, [(0, 25, 1, -1, 256)], fwd=3)
P("light2", "light, two propellers with 16 sails, each with its own control, one the other way round", 260, 23, [(-3, 16, 1, 1, 256), (3, 16, 1, -1, 256)], fwd=1)
P("light5", "light, five small propellers without sails would never do: 24 of them on one control, slow wings", 120, 14, [(0, 1, 24, 1, 256)], small=True)
P("tail1", "light on a tail wheel, one propeller with 30 sails", 260, 24, [(0, 30, 1, 1, 256)], tail=True)
P("med1", "medium, one propeller with 81 sails", 1000, 32, [(0, 81, 1, 1, 256)], fwd=2)
P("med2", "medium, two engines with 49 sails", 900, 32, [(-6, 49, 1, 1, 256), (6, 49, 1, 1, 256)])
P("med2s", "medium, two propellers with 49 sails on ONE control", 900, 32, [(0, 49, 2, -1, 256)], fwd=1)
P("big2", "big, two propellers with 169 sails", 3600, 50, [(-9, 169, 1, 1, 256), (9, 169, 1, 1, 256)], fwd=3)
P("big4", "big, four propellers with 121 sails, two on each control", 4200, 48, [(-10, 121, 2, 1, 256), (10, 121, 2, -1, 256)])
P("four", "big, four propellers with 121 sails, each with its own control", 4200, 48, [(-14, 121, 1, 1, 256), (-6, 121, 1, 1, 256), (6, 121, 1, -1, 256), (14, 121, 1, -1, 256)], fwd=1)
P("weak1", "one propeller with 16 sails, just enough: it cannot fly higher than about 50 m", 200, 22.5, [(0, 16, 1, 1, 256)])
P("weak2", "the same on a medium one: 49 sails", 1000, 32, [(0, 49, 1, 1, 256)], fwd=2)
P("tooweak", "never flies: the propeller is far too small for the weight", 700, 30, [(0, 16, 1, 1, 256)])

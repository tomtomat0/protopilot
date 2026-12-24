"""How an aircraft flies, worked out from its sails and wing blocks with the formulas of the mods themselves.

Sable 2.0.6, BlockSubLevelLiftProvider.contributeLiftAndDrag: every such block, at its own place and with its own speed v through the air
(the turning of the aircraft included), gives, times the air pressure p:
    L * |v|      along the side it faces                    ("lift", also without any angle)
  - Kp * (v.n) n against the speed across its face          ("parallel drag": what carries more with more angle)
  - Kd * v       against the speed
Create sails and Create: Propulsion wing blocks: L 0.475, Kp 0.75, Kd 0.0689; copycat wings 8/12 wide: L 0.7125 / 0.95; the symmetric sail
of Create: Simulated: L 0, Kp 1.75, Kd 0.0689. Other blocks have no air resistance at all, but the whole body loses 9 % of its speed each
second (DimensionPhysics.DEFAULT_UNIVERSAL_DRAG = 0.09), in thin air as well.

Everything here is seen from the centre of mass: f = blocks ahead, r = to the right, u = up. Checked with the owner's plane (see the table in
the tuner's report): elevator strength 0.123 worked out, 0.125 measured in 13 flights."""
import math

L0, KP0, KD0, UDRAG = 0.475, 0.75, 0.068882026, 0.09
G = 11.0


def kind(name):
    """(L, Kp, Kd) of a block, or None if it has nothing to do with the air."""
    n = name.split(":")[-1]
    if n.endswith("symmetric_sail"):
        return 0.0, 1.75, KD0
    if n == "copycat_wing_8":
        return 0.7125, KP0, KD0
    if n == "copycat_wing_12":
        return 0.95, KP0, KD0
    if n in ("wing", "tempered_wing") or n.startswith("copycat_wing") or n.endswith("_sail") or n == "white_sail" or n == "sail_frame":
        return L0, KP0, KD0
    return None


def forces(E, vf, vr, vu, q=0.0, p=0.0, w=0.0):
    """Force (f, r, u) and turning moment (nose up, roll right, nose right) of the elements E = [(f, r, u, nf, nr, nu, L, Kp, Kd)] at air
    pressure 1; q p w = turning rates in rad/s (nose up, right wing down, nose right)."""
    Ff = Fr = Fu = Mq = Mp = Mw = 0.0
    for f, r, u, nf, nr, nu, L, kp, kd in E:
        a, b, c = vf - q * u - w * r, vr + p * u + w * f, vu + q * f - p * r
        k = L * math.sqrt(a * a + b * b + c * c) - kp * (a * nf + b * nr + c * nu)
        x, y, z = k * nf - kd * a, k * nr - kd * b, k * nu - kd * c
        Ff += x
        Fr += y
        Fu += z
        Mq += f * z - u * x
        Mp += u * y - r * z
        Mw += f * y - r * x
    return Ff, Fr, Fu, Mq, Mp, Mw


def turned(E, pivot, axis, deg):
    """The elements of a flap, turned by deg about its bearing (right-hand rule about `axis` in f, r, u coordinates; only the size matters,
    the caller finds out which way is which)."""
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    n = math.sqrt(sum(a * a for a in axis)) or 1.0
    ax, ay, az = (a / n for a in axis)

    def rot(x, y, z):
        d = (ax * x + ay * y + az * z) * (1 - c)
        return x * c + (ay * z - az * y) * s + ax * d, y * c + (az * x - ax * z) * s + ay * d, z * c + (ax * y - ay * x) * s + az * d
    o = []
    for f, r, u, nf, nr, nu, L, kp, kd in E:
        a = rot(f - pivot[0], r - pivot[1], u - pivot[2])
        o.append((a[0] + pivot[0], a[1] + pivot[1], a[2] + pivot[2]) + rot(nf, nr, nu) + (L, kp, kd))
    return o


def body(E, mass, I, V=80.0, press=0.93):
    """The numbers the simulator wants, from all elements with the flaps in the middle. I = {pitch, roll, yaw}."""
    da = math.radians(4)

    def at(a, b=0.0, **k):
        return forces(E, V * math.cos(a) * math.cos(b), V * math.sin(b), -V * math.sin(a), **k)
    z, up, dn = at(0), at(da), at(-da)
    s = 2 * math.sin(da) * V
    lift0, slope = z[2] / V, (up[2] - dn[2]) / s - sum(e[8] for e in E)
    c0, m1 = math.degrees(z[3] / I["pitch"]) / V, (up[3] - dn[3]) / s / I["pitch"]      # nose-up turning at angle 0; more of it per degree of angle
    kd = sum(e[8] for e in E)
    e = 0.05
    qd = (at(da * 0.5, q=-e)[3] - at(da * 0.5, q=e)[3]) / (2 * e) / I["pitch"] * press + UDRAG
    pd = (at(0, p=-e)[4] - at(0, p=e)[4]) / (2 * e) / I["roll"] * press + UDRAG
    wd = (at(0, w=-e)[5] - at(0, w=e)[5]) / (2 * e) / I["yaw"] * press + UDRAG
    b = math.radians(5)
    nb = (at(0, b)[5] - at(0, -b)[5]) / (2 * math.sin(b) * V) / I["yaw"]
    return {"lift": lift0, "slope": slope, "kd": kd, "drag": max(-z[0] / V - kd, 0.0) if E else 0.0, "c0": c0, "Ma": -m1, "qDamp": qd, "pDamp": pd,
            "yDamp": wd, "nb": nb, "roll0": math.degrees(z[4] / I["roll"]) / V}


def flap(E, pivot, axis, deg, I, V=80.0, alpha=3.0):
    """What one flap does when it stands out by +deg: (nose up, roll right, nose right) in deg/s2 per m/s of speed, and lift per m/s."""
    a = math.radians(alpha)
    v = (V * math.cos(a), 0.0, -V * math.sin(a))
    o = [0.0] * 4
    for sg in (1, -1):
        F = forces(turned(E, pivot, axis, sg * deg), *v)
        o = [x + sg * y / 2 / V for x, y in zip(o, (math.degrees(F[3] / I["pitch"]), math.degrees(F[4] / I["roll"]), math.degrees(F[5] / I["yaw"]), F[2]))]
    return tuple(o)

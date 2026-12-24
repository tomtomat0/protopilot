"""Forces of the air on the sails and wing blocks, with the formula of Sable 2.0.6 (BlockSubLevelLiftProvider), and the wheels' springs.

One block, at its own place and speed v (seen from the aircraft), at air pressure 1:  L |v| n  -  Kp (v.n) n  -  Kd v   with n = the side it
faces. Everything is seen from the centre of mass: f = blocks ahead, r = to the right, u = up. An element is (f, r, u, nf, nr, nu, L, Kp, Kd)."""
import math

UDRAG = 0.09      # share of the speed (and of the turning) that is lost every second, Sable DEFAULT_UNIVERSAL_DRAG


def forces(E, v, w=(0.0, 0.0, 0.0)):
    """v: speed (f, r, u); w: turning in rad/s (nose up, right side down, nose right) -> force (f, r, u), moment (nose up, roll right, nose right)"""
    q, p, y = w
    Ff = Fr = Fu = Mq = Mp = My = 0.0
    for f, r, u, a, b, c, L, kp, kd in E:
        vf, vr, vu = v[0] - q * u - y * r, v[1] + p * u + y * f, v[2] + q * f - p * r
        k = L * math.sqrt(vf * vf + vr * vr + vu * vu) - kp * (vf * a + vr * b + vu * c)
        x, s, z = k * a - kd * vf, k * b - kd * vr, k * c - kd * vu
        Ff, Fr, Fu = Ff + x, Fr + s, Fu + z
        Mq, Mp, My = Mq + f * z - u * x, Mp + u * s - r * z, My + f * s - r * x
    return (Ff, Fr, Fu), (Mq, Mp, My)


def turned(E, pivot, axis, deg):
    """Right-hand turn about the axis; (f, r, u) with r = to the right is a left-handed frame, so the caller gives the sign for it."""
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    x, y, z = axis

    def rot(a, b, d):
        k = (x * a + y * b + z * d) * (1 - c)
        return a * c + (y * d - z * b) * s + x * k, b * c + (z * a - x * d) * s + y * k, d * c + (x * b - y * a) * s + z * k
    out = []
    for e in E:
        p = rot(e[0] - pivot[0], e[1] - pivot[1], e[2] - pivot[2])
        out.append((p[0] + pivot[0], p[1] + pivot[1], p[2] + pivot[2]) + rot(*e[3:6]) + tuple(e[6:]))
    return out


def flow(V, alpha=0.0, beta=0.0):
    a, b = math.radians(alpha), math.radians(beta)
    return V * math.cos(a) * math.cos(b), V * math.sin(b), -V * math.sin(a) * math.cos(b)


def flap(E, pivot, axis, deg, I, V=80.0, alpha=2.0):
    """The flap turned by +deg against -deg, halved: turning in deg/s2 per m/s (nose up, roll right, nose right)"""
    o = [0.0, 0.0, 0.0]
    for sg in (1, -1):
        m = forces(turned(E, pivot, axis, sg * deg), flow(V, alpha))[1]
        for i in range(3):
            o[i] += sg * math.degrees(m[i] / I[i]) / 2 / V
    return o


def whole(E, mass, I, V=80.0, press=0.93):
    """Numbers of the aircraft with the flaps in the middle, in the units of the autopilot (deg, per speed x pressure)."""
    (f0, _, u0), (q0, p0, _) = forces(E, flow(V))
    (_, _, u1), (q1, _, _) = forces(E, flow(V, 5))
    s = math.sin(math.radians(5))
    kd = sum(e[8] for e in E)
    A, B = u0 / V, (u1 - u0) / V / s
    c0, c1 = math.degrees(q0 / I[0]) / V, math.degrees((q1 - q0) / I[0]) / V / 5
    e = 0.05

    def damp(i):
        w = [0.0, 0.0, 0.0]
        w[i] = e
        return (forces(E, flow(V, 2))[1][i] - forces(E, flow(V, 2), w)[1][i]) / e / I[i] * press + UDRAG
    b = forces(E, flow(V, 0, 5))[1][2]
    return {"liftA": A, "liftB": B, "drag": -f0 / V, "dragAny": kd, "elMa": -c1, "alpha0": c0 / -c1 if c1 else None, "trim": c0, "qDamp": damp(0), "pDamp": damp(1), "yDamp": damp(2),
            "yawStab": math.degrees(b / I[2]) / V / 5, "roll0": math.degrees(p0 / I[1]) / V, "liftAt": q0 / u0 if abs(u0) > 1e-6 else None,
            "neutral": (q1 - q0) / (u1 - u0) if abs(u1 - u0) > 1e-6 else None}


def lift(A, B, alpha):
    return A + B * math.sin(math.radians(alpha))


def speed(W, A, B, alpha, press=0.97):
    k = lift(A, B, alpha) * press
    return W / k if k > 1e-9 else None


def stand(W, wheels):
    """How it stands on its wheels. wheels: [{f, u, radius, k}] (hub; k = spring per block). -> (height of the ground under the centre of mass,
    slope of the ground per block ahead, loads) or None when it falls over."""
    if not wheels:
        return None

    def load(w, a, b):
        s = 0.10833333 + (w["u"] - a - b * w["f"]) - w["radius"]
        return w["k"] * (0.65 - max(s, 0.0) + (max(-s, 0.0) * 50)) if s < 0.65 else 0.0

    def ground(b):      # the height at which the springs carry the weight
        lo, hi = -60.0, 60.0
        for _ in range(60):
            a = (lo + hi) / 2
            lo, hi = (a, hi) if sum(load(w, a, b) for w in wheels) < W else (lo, a)
        return (lo + hi) / 2

    def moment(b):
        a = ground(b)
        return sum(load(w, a, b) * w["f"] for w in wheels)
    if min(w["f"] for w in wheels) >= 0 or max(w["f"] for w in wheels) <= 0:
        return None
    lo, hi = -0.7, 0.7      # ground rising ahead: more load on the front wheels
    if moment(lo) > 0 or moment(hi) < 0:
        return None
    for _ in range(50):
        b = (lo + hi) / 2
        lo, hi = (b, hi) if moment(b) < 0 else (lo, b)
    a = ground((lo + hi) / 2)
    b = (lo + hi) / 2
    return a, b, [load(w, a, b) for w in wheels]

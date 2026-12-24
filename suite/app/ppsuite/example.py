"""A flight made of numbers, not a real one: once round the field, written down like the recorder of the plane does it. The page shows it as an example, the tests know exactly what is in it."""
import math

PLACE = {"x": 1000.0, "z": 2000.0, "crs": 90.0, "elev": 63, "len": 1600}      # the runway HOME/09
GEAR, SPAN, LENGTH = 4.0, 42.0, 38.0
AIRPORTS = '{["HOME/09"]={x=1000,z=2000,crs=90,len=1600,elev=63}}'
AIM = 300      # what the autopilot takes for this length (guide: Aim point)


def flight(t0=1790000000, sink=1.5, side=0.8, miss=20.0, offset=1.0, high=0.0, hold=1.0, v=88.0, vapp=80.0, tail=1.9, stop=True, end=None):
    """-> rows of numbers. sink m/s, side and offset (at the takeoff) m right of the centreline, miss m behind the aim point (the whole way in lies that much further on), high m above the glideslope half way in, hold m around the cruise height, tail m of room at the touchdown.
    end = seconds: the recording stops there"""
    rows, R, S1, H, dt, gs = [], 1150.0, 3600.0, 130.0, 0.1, math.tan(math.radians(3))
    td = AIM + miss
    xb = -5200.0                                          # here it is lined up again
    A, B, D = S1, math.pi * R, S1 - xb                    # straight out, half a circle, back, half a circle, straight in
    vf, T = 0.93 * vapp, 6.5
    HF = (vf * gs + sink) / 2 * (T - 0.5) + sink * 0.5     # the flare: ever more gently, the last half second with the same sink rate
    xs = td - vf * T + HF / gs                            # where its way down would meet the ground, and where the glideslope does
    x0 = xs - miss
    u = s = 0.0
    speed, h, phase, x = 0.0, 0.0, "PARKED", 60.0
    s, lift, fl, down, bank, wait, rate = 60.0, None, None, None, 0.0, 0.0, 0.0

    def place(s):
        """distance flown -> x along the runway, z to the right of it, heading, in which part"""
        if s < A:
            return s, 0.0, 90.0, 0
        s -= A
        if s < B:
            a = s / R
            return S1 + R * math.sin(a), R - R * math.cos(a), 90 + math.degrees(a), 1
        s -= B
        if s < D:
            return S1 - s, 2 * R, 270.0, 2
        s -= D
        if s < B:
            a = s / R
            return xb - R * math.sin(a), R + R * math.cos(a), 270 + math.degrees(a), 3
        return xb + s - B, 0.0, 90.0, 4
    n, level = 0, None
    while u < 900:
        x, z, hdg, part = place(s)
        lat, vert, want, hT, xtk, vs, ele, thr = "LNAV", "VNAV", v, H, 0.0, 0.0, 0.05, 0.42
        pitch, turn = 2.2, 0.0
        if phase == "PARKED":
            lat, vert, want, thr = "-", "-", 0, 0.0
            pitch = 0.2
            if u > 2 and down is None:
                phase = "TAKEOFF"
        elif phase == "TAKEOFF":
            lat, vert, thr = "RWY", "TO", 1.0
            speed += 9.0 * dt
            z = offset * min(max(s - 60, 0) / 330, 1)
            pitch = 0.2 + max(0.0, speed - 70) * 0.9
            ele = 0.7 if speed > 68 else 0.0
            if speed >= 78:
                phase, lift = "AIR", u
        elif phase == "AIR":
            speed += max(-0.8 * dt, min(0.8 * dt, (v if part < 3 else vapp) - speed))
            want = v if part < 3 else vapp
            z += offset * max(0.0, 1 - (u - lift) / 20)
            k = u - lift
            vs = min(9.0, 1.2 * k) if h < H - 25 else (H - h) * 0.3
            if h > H - 2 or level is not None:
                level = k if level is None else level
                vs = ((H + hold * math.sin(0.2 * (k - level)) - h) * 0.5 + hold * 0.2 * math.cos(0.2 * (k - level))) * (1 if part < 4 else 0.3)
            pitch = 2.0 + 0.45 * vs
            bank += max(-6 * dt, min(6 * dt, (24.0 if part in (1, 3) else 0.0) - bank))
            if part == 4 and u - lift > 30:
                phase = "APPROACH"
                bank0 = u
        if phase == "APPROACH":
            lat, vert, want, xtk = "LOC", "GS", vapp, side
            bank = max(0.0, bank - 6 * dt)
            g, hT = min((xs - x) * gs, H), min((x0 - x) * gs, H)
            w = abs(x - (xs - 1200)) / 700
            now = g + (high * (0.5 + 0.5 * math.cos(math.pi * w)) if w < 1 else 0)
            to = (-speed * gs if g < H else 0.0) + (now - h) * 0.8
            vs = rate + max(-2.5 * dt, min(2.5 * dt, to - rate))
            z = side * min(1.0, max(0.0, (u - bank0) / 20))
            pitch = 3.0
            if g <= HF:
                phase, fl, h0 = "FLARE", u, h
        if phase == "FLARE":
            lat, vert, want, xtk, hT, thr = "LOC", "FLARE", vapp, side, None, 0.1
            z = side
            q = min((u - fl) / (T - 0.5), 1.0)
            v0 = 2 * (h0 - 0.5 * sink) / (T - 0.5) - sink
            vs = -(v0 + (sink - v0) * q)
            speed += (0.86 * vapp - speed) * dt * 0.2
            most = math.degrees(math.asin(min(0.5, max(GEAR + 2.0 - tail, 0) / (LENGTH / 2))))
            pitch, ele = 3.0 + (most - 3.0) * q, 0.35
            if h + vs * dt <= 0.05:
                phase, down = "ROLLOUT", u
                h, vs = 0.0, -sink
                rows.append(None)
        elif phase == "ROLLOUT":
            lat, vert, want, thr = "RWY", "ROLLOUT", 0, 0.0
            speed = max(0.0, speed - 7.0 * dt)
            z = side * math.exp(-(u - down) / 4)
            pitch, ele, vs = max(0.2, pitch0 - 6 * (u - down)), 0.0, 0.0
            if speed == 0:
                phase = "PARKED"
                wait = u
        rate = vs
        if phase in ("AIR", "APPROACH", "FLARE"):
            h = max(h + vs * dt, 0.0)
        if phase != "ROLLOUT":
            pitch0 = pitch
        sp, sr = math.sin(math.radians(pitch)), math.sin(math.radians(bank))
        vph = "-" if phase != "AIR" else "CLB" if level is None else "CRZ"
        r = [t0 + u, phase, lat, vert, PLACE["x"] + x, PLACE["elev"] + GEAR + h, PLACE["z"] + z, speed, hdg % 360, hdg % 360, pitch, bank, math.degrees(math.atan2(vs, max(speed, 1))), vs, h, ele, bank * 0.01, 0.0, thr, bank, 0.0, xtk, 0.0, 0.0, 0.0, 0, 0, 0,
             want, PLACE["elev"] + GEAR + hT if hT is not None else -1.0, dt, 0.95, 3.0, 500.0, 0.0, 0.0, vph, h + GEAR + 1 + sp * LENGTH / 2, h + GEAR + 2 - sp * LENGTH / 2, h + GEAR + 3 + sr * SPAN / 2, h + GEAR + 3 - sr * SPAN / 2]
        if rows and rows[-1] is None:
            rows[-1] = r
        else:
            rows.append(r)
        s += speed * dt * (1 if phase != "PARKED" else 0)
        u += dt
        n += 1
        if down is not None and phase == "PARKED" and u - wait > 6 or end is not None and u >= end:
            break
    return rows


def text(rows, columns=41):
    K = "%.2f,%s,%s,%s,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.2f,%.2f,%.2f,%.1f,%.1f,%.2f,%.2f,%.2f,%.2f,%.1f,%.1f,%.1f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%.1f,%.3f,%.3f,%.2f,%.1f,%.2f,%.2f,%s,%.2f,%.2f,%.2f,%.2f"
    return "".join((K % tuple(r) if columns == 41 else ",".join((K % tuple(r)).split(",")[:columns])) + "\n" for r in rows)


def files():
    """Six flights that get better: what the button "Show me an example" reads"""
    how = [dict(sink=3.4, side=6.5, miss=160, offset=13, high=4, hold=5, tail=0.9), dict(sink=2.9, side=4, miss=190, offset=12, high=3, hold=4, tail=1.2), dict(sink=2.4, side=-3.2, miss=-120, offset=-14, high=-3, hold=3), dict(sink=2.6, side=2.2, miss=90, offset=6, high=3, hold=2),
           dict(sink=1.9, side=1.2, miss=60, offset=4, high=2, hold=1.5), dict(sink=1.6, side=-0.7, miss=5, offset=2, high=1)]
    return {"log.csv": "".join(text(flight(t0=1790000000 + 5400 * i, **k)) for i, k in enumerate(how)), "airports.txt": AIRPORTS}

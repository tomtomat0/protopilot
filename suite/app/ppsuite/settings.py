"""What the player decides in step 4, and what that means for the files of the autopilot."""
import re

from ppimport import air

USUAL = 34      # simulated flights of an aeroplane that flies well
PRESETS = [("Flat world", 100), ("Hills", 200), ("Normal terrain", 256), ("High mountains", 320), ("Terrain mods", 350)]


def name(s):
    return re.sub(r"\s+", " ", re.sub(r"[^A-Za-z0-9 \-._]", "", str(s))).strip().upper()[:20] or "AIRCRAFT"


def number(v, lo, hi):
    try:
        v = float(v)
    except (TypeError, ValueError):
        return None
    return max(lo, min(hi, round(v))) if v == v else None


def clean(q):
    """style -2 (gentle) .. 2 (agile), cruise speed (m/s) or None, terrain line (Y) or None, runway length or None, air: a chosen pressure curve or None"""
    q = q if isinstance(q, dict) else {}
    return {"style": number(q.get("style"), -2, 2) or 0, "cruise": number(q.get("cruise"), 5, 250), "line": number(q.get("line"), -60, 2000), "runway": number(q.get("runway"), 20, 20000), "dVapp": number(q.get("dVapp"), 0, 10), "air": air.clean(q.get("air"))}


def plane_fly(S):
    """Keys of /apset.txt (src/fms.lua, FR.setFly): bank limit, climb and descent angle, cruise speed, top speed"""
    f = {}
    if S["style"]:
        f["maxBank"] = {-2: 14, -1: 18, 1: 26, 2: 30}[S["style"]]
        f["climbFpa"] = {-2: 4, -1: 5, 1: 7, 2: 8}[S["style"]]
        f["descFpa"] = {-2: 2.5, -1: 3, 1: 4, 2: 4.5}[S["style"]]
    if S["cruise"]:
        f["vCrz"] = S["cruise"]
        if S["cruise"] > 130:
            f["Vmo"] = S["cruise"] + 5
    if S["dVapp"]:
        f["dVapp"] = S["dVapp"]
    return f


def world_files(S):
    """/terrain.txt: no mountain is higher than `top` (src/fms.lua FR.terr)"""
    if S["line"] is None:
        return {}
    return {"/terrain.txt": '{\n  top = %d,\n  kind = "%s",\n}\n' % (S["line"], "mountains" if S["line"] - 63 > 110 else "hills")}


def craft_limits(C, S, R, A):
    """limits of /craft.txt. Rules of thumb of this program, not measured: say so in the notes"""
    k = {-2: 0.5, -1: 0.75, 0: 1.0, 1: 1.3, 2: 1.6}[S["style"]]
    ship = C["kind"] == "airship"
    L = {"tilt": round((5 if ship else 15) * k), "climb": round((2 if ship else 6) * k, 1), "sink": round((1.5 if ship else 4) * k, 1), "yawRate": round((10 if ship else 45) * k)}
    if S["cruise"]:
        L["speed"] = S["cruise"]
    C["limits"] = L
    return C


def compare(S, numbers, A):
    """The player's wishes against what came out -> [{light, text}]"""
    n = {x.get("key"): x.get("value") for x in numbers or []}

    def val(k):
        try:
            return float(str(n.get(k)).replace(",", "").split()[0])
        except (ValueError, IndexError):
            return None
    out = []
    need = val("runwayNeeded")
    first = val("firstFlightRunway")
    if S["runway"] and need:
        if S["runway"] >= max(need, first or 0):
            out.append({"light": "green", "text": "Your runway of %d blocks is long enough, also for the first flight." % S["runway"]})
        elif S["runway"] >= need:
            out.append({"light": "yellow", "text": "Your runway of %d blocks is enough later, but for the first flight it should be %d." % (S["runway"], first)})
        else:
            out.append({"light": "red", "text": "Your runway of %d blocks is too short: it needs %d, and %d for the first flight." % (S["runway"], need, first or need)})
    top = val("ceiling")
    if S["line"] is not None and top:
        want = S["line"] + 50      # the autopilot stays 40 above the line and aims a little higher (src/fms.lua FR.terrFloor)
        out.append({"light": "green", "text": "It can cruise above your terrain line (it reaches height %d)." % top} if top >= want else
                   {"light": "red", "text": "It only reaches height %d. With the terrain line at %d it needs %d: more wing, or fly around the mountains." % (top, S["line"], want)})
    return out

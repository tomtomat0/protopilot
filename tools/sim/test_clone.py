"""python3 tools/sim/test_clone.py : clone.lua between made-up computers (a mock of the game's functions), in folders of their own"""
import re, subprocess, tempfile
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
MOCK = r'''
local root, disk, answers = arg[1], arg[2], {}; for i = 3, #arg do answers[#answers + 1] = arg[i] end
local function real(p) p = "/" .. p:gsub("^/+", ""); if p:sub(1, 5) == "/disk" then return disk .. p:sub(6) end return root .. p end
unpack = table.unpack
colors = setmetatable({}, { __index = function() return 1 end }); term = { isColor = function() return true end, setTextColor = function() end }
function write(s) io.write(s) end; function read() local a = table.remove(answers, 1); assert(a, "asked more than expected"); print("> " .. a); return a end; sleep = function() end
os.reboot = function() print("REBOOT"); os.exit(0) end; os.getComputerLabel = function() end; os.getComputerID = function() return 7 end
if os.getenv("DIR") then shell = { resolve = function(p) return os.getenv("DIR") .. "/" .. p end } end
fs = {}; function fs.exists(p) return os.rename(real(p), real(p)) and true or false end; function fs.delete(p) os.remove(real(p)) end; function fs.move(a, b) assert(os.rename(real(a), real(b))) end
function fs.combine(a, b) return a .. "/" .. b end; function fs.getDir(p) return p:match("(.*)/") or "" end
function fs.open(p, m) local f = io.open(real(p), m); if not f then return nil end; return { readAll = function() return f:read("a") end, write = function(s) f:write(s) end, close = function() f:close() end } end
local function ser(t) if type(t) ~= "table" then return type(t) == "string" and ("%q"):format(t) or tostring(t) end; local K = {}; for k in pairs(t) do K[#K + 1] = k end; table.sort(K, function(a, b) return tostring(a) < tostring(b) end)
  local o = {}; for _, k in ipairs(K) do o[#o + 1] = "[" .. ser(k) .. "]=" .. ser(t[k]) end return "{" .. table.concat(o, ",") .. "}" end
textutils = { serialize = ser, unserialize = function(s) local f = load("return " .. s, "t", "t", {}); local ok, v = pcall(f or error); return ok and v or nil end }
local KG, MOVE = tonumber(os.getenv("KG") or 100), tonumber(os.getenv("MOVE") or 0)
sublevel = { getMass = function() return KG end, getLinearVelocity = function() return { x = MOVE, y = 0, z = 0 } end }
local drive = { isDiskPresent = function() return not os.getenv("NODISK") end, hasData = function() return true end, getMountPath = function() return "disk" end, setDiskLabel = function(s) print("LABEL " .. s) end }
peripheral = { find = function(k) if k == "drive" and not os.getenv("NODRIVE") then return drive end end }
local df = dofile; dofile = function(p) return df(real(p)) end; df(os.getenv("CLONE"))
'''
D = Path(tempfile.mkdtemp(prefix="clone-")); (D / "mock.lua").write_text(MOCK); bad = 0; N = 0


def pc(name, **files):
    d = D / name; d.mkdir()
    for n, t in files.items():
        (d / (n + ".txt")).write_text(t)
    return d


def run(d, disk, *answers, **env):
    import os
    r = subprocess.run(["lua5.4", str(D / "mock.lua"), str(d), str(disk), *answers], env={**os.environ, "CLONE": str(ROOT / "src/clone.lua"), **env}, capture_output=True, text=True, timeout=20)
    return r.stdout + r.stderr


def check(name, ok, more=""):
    global bad, N
    N += 1; bad += not ok; print("ok  " if ok else "FAIL", name, "" if ok else more)


PL = '{name="%s",engines={{22,0,-2},{22,0,2}},mixer={{30,1,5},{30,1,-5},{44,3,2}},rrOff={0,0,2}}'
A = pc("a", aircraft=PL % "JET", apset="{noEng=true}", fms_perf="{Vapp=61}", fms_learn="{burn=12}", lperf="{nb=true}", frame="{k=1}", fms_cfg="{sign={roll=1}}", logbook="{}", link='{name="ONE"}', airports='{["HOME/09"]={x=1,z=2},FIELD={x=9,tmp=true}}', zones='{{name="GUN",x=1}}')
disk = D / "disk"; disk.mkdir()
o = run(A, disk, "y"); check("plane: saved", "Saved" in o and (disk / "protopilot_clone.txt").exists(), o)
B = pc("b", aircraft=PL % "SECOND", frame="{k=3}", fms_learn="{burn=99}", airports='{["LAKE/36"]={x=5,z=6},["HOME/09"]={x=7,z=7}}'); (B / "fms_learn.txt.bak").write_text("{burn=98}")
o = run(B, disk, "1", "y", "y"); T = {n: (B / (n + ".txt")).read_text() if (B / (n + ".txt")).exists() else "" for n in ("apset", "fms_perf", "fms_learn", "lperf", "frame", "airports", "zones", "aircraft", "link", "logbook", "fms_cfg")}
check("plane: settings and learned values arrive", "REBOOT" in o and "noEng" in T["apset"] and "61" in T["fms_perf"] and "12" in T["fms_learn"] and "nb" in T["lperf"] and not (B / "fms_learn.txt.bak").exists(), o + str(T))
check("plane: its nose, name, parts and radio name stay", "3" in T["frame"] and "SECOND" in T["aircraft"] and T["link"] == T["logbook"] == T["fms_cfg"] == "", str(T))
check("plane: places are added, its own stay, no field", "LAKE/36" in T["airports"] and "7" in T["airports"] and "FIELD" not in T["airports"] and "GUN" in T["zones"], str(T))
C = pc("c", aircraft=(PL % "OTHER").replace("{22,0,2}", "{25,0,6}")); o = run(C, disk, "1", "n"); check("built differently: nothing learned is copied", "built differently" in o and not (C / "fms_learn.txt").exists() and "Nothing changed" in o, o)
E = pc("e", aircraft=(PL % "NEAR").replace("{22,0,2}", "{23,1,2}")); o = run(E, disk, "1", "y", "n", KG="130"); check("another block of the same engine, other weight: fits, says so", "REBOOT" in o and "weighs 130" in o and (E / "fms_learn.txt").exists() and not (E / "airports.txt").exists(), o)
F = pc("f", parts='{p={["ENGINE 1"]={22,0,-2,"thruster"},["ENGINE 2"]={22,0,2,"thruster"},["WING FLAP 1"]={30,1,3,"b"},["WING FLAP 2"]={30,1,-7,"b"},RUDDER={44,3,0,"b"},["WHEEL 1"]={1,1,1,"w"}}}'); o = run(F, disk, "1", "y", "n"); check("the first aircraft, without a file of its own, fits by its parts", "REBOOT" in o, o)
o = run(B, disk, "1", MOVE="20"); check("not while it moves", "park first" in o, o)
o = run(B, disk, "n", NODRIVE="1"); check("no drive: says what to build", "disk drive" in o, o); (B / "protopilot_clone.txt").unlink(missing_ok=True); o = run(pc("n"), D / "disk", "2"); check("an unknown aircraft is not saved", "do not know" in o, o)
# without a disk: a file, from one world to another
o = run(A, disk, "y", NODRIVE="1"); f = A / "protopilot_clone.txt"; check("no drive: saved as a file, says where it is", "computercraft/computer/7/protopilot_clone.txt" in o and f.exists() and "LABEL" not in o, o)
o = run(A, disk, "n", NODRIVE="1") if f.unlink() is None else ""; check("no drive, no: nothing is written", not f.exists(), o); run(A, disk, "y", NODRIVE="1")
def drop(d, sub=""):
    (d / sub).mkdir(exist_ok=True); (d / sub / f.name).write_text(f.read_text()); return d
G = drop(pc("g", aircraft=PL % "SERVER", frame="{k=8}")); o = run(G, disk, "1", "y", "n", NODRIVE="1")
check("file dropped on the other aircraft: loaded, places left out", "REBOOT" in o and "61" in (G / "fms_perf.txt").read_text() and "8" in (G / "frame.txt").read_text() and not (G / "airports.txt").exists(), o)
G2 = drop(pc("g2", aircraft=PL % "SERVER"), "air"); o = run(G2, disk, "1", "y", "n", NODRIVE="1", DIR="air"); check("file dropped into another folder: found", "REBOOT" in o and (G2 / "fms_perf.txt").exists(), o)
G3 = drop(pc("g3", aircraft=PL % "BOTH")); o = run(G3, disk, "2", "y", "n"); check("disk and file: both offered, the file chosen", "from the disk" in o and "In the file: JET" in o and "REBOOT" in o, o)
G4 = drop(pc("g4", aircraft=(PL % "OTHER").replace("{22,0,2}", "{25,0,6}"))); o = run(G4, disk, "1", "n", NODRIVE="1"); check("file of another build: nothing learned is copied", "built differently" in o and not (G4 / "fms_learn.txt").exists(), o)
G5 = pc("g5", aircraft=PL % "BAD"); (G5 / f.name).write_text("{v=1,set={"); o = run(G5, disk, "n", NODRIVE="1"); check("a damaged file is left alone", "damaged" in o and (G5 / f.name).read_text() == "{v=1,set={", o)
o = run(G3, disk, "9"); check("a wrong number changes nothing", "Nothing changed" in o, o)
# hovering craft, real ones
def craft(n):
    return (ROOT / "suite/hover/craft" / (n + ".txt")).read_text()
def hover(name, c, **f):
    d = pc(name, craft=craft(c), **f); (d / "hover.lua").write_bytes((ROOT / "suite/hover/hover.lua").read_bytes()); return d
H1 = hover("h1", "scout_heli", hover_tune="{sig=5,kF=1.1,tuned=true}", hover_cfg='{cruise=17,pads={HOME={x=1,z=1},LAKE={x=4,z=4}}}'); d2 = D / "disk2"; d2.mkdir()
o = run(H1, d2, "y"); H2 = hover("h2", "scout_heli", hover_cfg="{cruise=9,pads={HOME={x=50,z=50}}}"); o2 = run(H2, d2, "1", "y", "y"); t, c = (H2 / "hover_tune.txt").read_text() if (H2 / "hover_tune.txt").exists() else "", (H2 / "hover_cfg.txt").read_text()
check("hovering craft: tuning and settings arrive, home stays", "REBOOT" in o2 and "1.1" in t and '["cruise"]=17' in c and "50" in c and "LAKE" in c, o + o2 + t + c)
sig = subprocess.run(["lua5.4", "-e", "unpack=table.unpack; peripheral={find=function() end}; local H=dofile(os.getenv('HV')); local f=io.open(os.getenv('CR')); print(('%d'):format(H.craftSig(load('return '..f:read('a'))())))"], env={"HV": str(H2 / "hover.lua"), "CR": str(H2 / "craft.txt"), "PATH": "/usr/bin:/bin"}, capture_output=True, text=True)
check("hovering craft: the flight program will accept it", re.search(r'\["sig"\]=(\d+)', t) and re.search(r'\["sig"\]=(\d+)', t)[1] == sig.stdout.strip(), t + sig.stdout + sig.stderr)
o = run(hover("h3", "hexa"), d2, "1", "n"); check("hovering craft: another build is refused", "built differently" in o, o); o = run(hover("h4", "scout_heli"), disk, "1"); check("a plane's disk in a helicopter is refused", "do not fit" in o, o)
print("%d of %d good" % (N - bad, N)); import shutil; shutil.rmtree(D); raise SystemExit(bad > 0)

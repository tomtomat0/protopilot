-- every reason not to take off by itself. WHY=name; after the landing at TEST nothing may move for 250 s, and the screen says why
local L = dofile("tools/sim/lib_legs.lua"); local T = L.T
local W = os.getenv("WHY") or "none"
local S = { t0 = 1000, duration = 1900, events = {}, init = L.init }
-- name = { words that must be on the READY page, what happens: air (once, in cruise) / roll (once, at touchdown) / wait (every tick while it waits) }
local C = {
  hard = { "HARD LANDING", roll = function(F) F.api.FR.trip.sink = 3.4 end },
  side = { "LANDED FAR FROM", roll = function(F) F.api.FR.trip.side = 15 end },
  beside = { "LANDED FAR FROM", roll = function(F, SIM) SIM.x = SIM.x + 22 end },
  engine = { "AN ENGINE STOPPED", air = function(F, SIM) SIM.engDead[1] = true; S.back = true end },
  abort = { "IT NEEDED MORE", appr = function(F) T.tap("GO AROUND"); T.tap("TAP AGAIN") end },
  short = { "RUNWAY AHEAD TOO SHORT" },      -- with TLEN=900
  power = { "", once = function(F) S.nohyd = true end, page = "THE CONTROLS HAVE NO POWER" },
  nofuel = { "ENGINE 1 HAS NO FUEL", wait = function(F) F.FUEL.fuelN = (F.FUEL.fuelN or 0) + 1; F.FUEL.e[1] = 0; F.FUEL.e[2] = 9000 end },
  part = { "TAIL FLAP 1 IS MISSING", wait = function(F) F.api.FR.st.bad = { { id = "TAIL FLAP 1", kind = "bearing", nm = "TAIL FLAP" } } end },
  engpart = { "ENGINE 2 IS MISSING", wait = function(F) F.api.FR.st.bad = { { id = "ENGINE 2", kind = "thruster", nm = "ENGINE" } } end },
  unknown = { "RUNWAY AHEAD IS NOT", roll = function(F) for _, k in ipairs({ "TEST/36", "TEST/18" }) do F.AIRPORTS[k].len = nil end end },
  weight = { "PLANE WAS CHANGED", n = 2, dest = "FAR", roll = function(F, SIM, P) P.mass = P.mass * 0.94 end },      -- at the second landing: something broke off
  rto = { "THE TAKEOFF WAS STOPPED", n = 2 },      -- an engine gives no thrust in the automatic takeoff
  hill = { "THE HILL AHEAD IS TOO", air = function(F) F.AIRPORTS["TEST/18"].app = { obsD = 100, obsH = 160 } end },
  noto = { "NO TAKEOFF ALLOWED", air = function(F) F.AIRPORTS["TEST/36"].app = { noTo = true, note = "HOUSES" } end },
  thin = { "CANNOT LAND AT HOME", roll = function(F) for _, k in ipairs({ "HOME/36", "HOME/18" }) do F.AIRPORTS[k].elev = F.CFG.ceiling - 50 end end },
  peaks = { "MOUNTAINS TOO HIGH", roll = function(F) F.api.FR.terr.top = F.CFG.ceiling end },
  small = { "CANNOT LAND AT HOME", roll = function(F) F.cmd("rwy ends HOME 9000 -30000 9000 -30300 63") end },
  gone = { "", air = function(F) F.AIRPORTS["HOME/36"] = nil; F.AIRPORTS["HOME/18"] = nil end, dest = "TEST" },
  fuel = { "FUEL MAY NOT REACH", wait = function(F) F.FUEL.fuelN = 1; F.FUEL.e[1] = 2000; F.FUEL.e[2] = 2000; F.FUEL.tanks = {}; F.api.LEARN.burn = 39 end },
  lowfuel = { "FUEL IS LOW", roll = function(F) F.api.FR.fuel.said = true end },
  land = { "", wait = function(F) F.api.FR.terr.kind = nil end, page = "How high is the land?" },
  lever = { "THE PLANE WAS MOVED", once = function(F, SIM) SIM.lever.state = 4 end },
  levstuck = { "THRUST LEVER IS NOT", wait = function(F, SIM) SIM.lever.stuck = true; F.api.LV.ro = true; F.api.LV.last = 3; SIM.lever.state = 3 end },
  keys = { "YOU TOUCHED", once = function(F, SIM) SIM.keys[87] = true end },
  stop = { "YOU STOPPED IT", once = function() T.tap("DON'T GO") end, thengo = true },
  restarted = { "THE COMPUTER RESTARTED", roll = function(F) F.api.FR.lgRun = nil end },
  ctrl = { "THE COMPUTER HAD", once = function(F) local g = F.api.FR.frozenTick; F.api.FR.frozenTick = function() F.api.FR.frozenTick = g; error("test") end end, skip = true },
  near = { "YOU CHOSE LAND NEAREST", air = function(F) T.tap("LAND NEAREST"); T.tap("TAP AGAIN"); T.shot("land nearest"); S.near = F.PLAN.dest end },
  divert = { "LANDED AT ANOTHER", air = function(F) F.cmd("divert FAR/36") end },
  newplace = { "", air = function(F) T.tap("DIVERT"); T.shot("new place"); T.click(5, 5); T.shot("new place taken"); T.chk("further landings gone", #F.api.FR.legs() == 0, T.toast()) end, dest = false },
  newtrip = { "", once = function(F) T.tap("AIRPORTS"); for i, r in ipairs(T.mc().dump()) do if i > 3 and r:sub(1, 20):find("START", 1, true) then T.click(4, i); break end end; T.shot("another place while waiting") end, dest = "START" },
  pro = { "", once = function(F) T.mc().setEasy(false) end, page = "" },
  form = { "", once = function(F) T.tap("AIRPORTS"); T.tap("+ NEW RUNWAY") end, page = "" },
  drive = { "THE PLANE WAS MOVED", once = function(F) F.cmd("drive go"); F.cmd("drive stop") end },
  cut = { "", wait = function(F) S.hid = true end, page = "" },      -- the screen is not drawn any more
}
local X = C[W]; local st = 0
function S.init(SIM) L.init(SIM) end
S.events[1] = { t = 0.5, fn = function(F) L.world(F); L.setup(F) end }
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = not S.nohyd; if not S.hid then L.tick(F, SIM, el) end; local M, lg = F.M, F.api.FR.lg
  if st == 0 and el > 12 then st = 1; L.go() end
  if st == 1 and M.phase == "AIR" and el > 70 and M.lat == "LNAV" then st = 2; S.a = el; if X.air then X.air(F, SIM, P) end end
  if S.back and el > S.a + 6 then S.back = nil; SIM.engDead[1] = nil end
  if X.appr and st == 2 and M.phase == "APPROACH" and F.S.ra < 50 and not S.ap then S.ap = true; X.appr(F, SIM) end
  if st == 2 and X.n and not S.two and M.phase == "TAKEOFF" and #L.take == 2 then S.two = true; if W == "rto" then S.r = el end end
  if S.r and el > S.r + 3 then S.r = nil; SIM.engDead[1] = true end
  if st == 2 and M.phase == "ROLLOUT" and (not X.n or S.two) then st = 3; if X.roll then X.roll(F, SIM, P) end end
  if st == 3 and M.phase == "PARKED" then st = 4; S.p = el end
  if st == 4 then
    if X.wait then X.wait(F, SIM, P) end
    if X.once and not S.o and el > S.p + 6 then S.o = true; X.once(F, SIM, P) end
    if not S.sh and el > S.p + 120 and X.page ~= "" then S.sh = true; T.shot("what it says: " .. W) end
    if el > S.p + 250 then st = 5; T.chk("no takeoff by itself", #L.take == (X.n or 1), table.concat(L.take, ", "))
      if X[1] ~= "" then T.chk("why", lg and lg.why and lg.why:find(X[1], 1, true), lg and lg.why); T.chk("on the page", T.has("Waits: ") , "") end
      if X.page and X.page ~= "" then T.chk("page says it", T.has(X.page) or lg and lg.why == X.page, lg and lg.why) end
      if X.dest ~= false then local d = X.dest or "HOME"; T.chk("destination " .. d, tostring(F.PLAN.dest):find(d), F.PLAN.dest) end
      if X.thengo then T.tap("\16 TAKE OFF"); T.tap("TAP AGAIN"); T.chk("the player can still go", M.phase == "TAKEOFF", M.msg) end
      S.duration = el + 1 end
  end
end
function S.report(F, SIM) T.chk("finished", st == 5, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return W .. "\n" .. T.report(F, SIM) end
if W == "list" then local l = {} for k, v in pairs(C) do if not v.skip then l[#l + 1] = k end end; table.sort(l); print(table.concat(l, " ")); os.exit(0) end
return S

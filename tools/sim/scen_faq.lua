-- every step of FAQ.md, tapped: the pages, buttons and answers it names are there. SHOTDIR: its pictures
local T = dofile("tools/sim/lib_taps.lua"); local chk, shot = T.chk, T.shot
local S = { t0 = 1000, duration = 9, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -30000 0 -32400 63") end }
local function line(n) for y, q in ipairs(T.mc().dump()) do if q:find(n, 1, true) == 2 then return y end end; chk("line " .. n, false) end
local function pm(n, s) local y = line(n); if y then T.click(s == "-" and 15 or 24, y) end end
local function go(...) T.mc().ezReset(); for _, l in ipairs({ ... }) do T.tap(l) end end
local function has(...) for _, w in ipairs({ ... }) do chk("shows " .. w, T.has(w), T.toast()) end end
S.events[2] = { t = 4, fn = function(F) local ok, e = xpcall(function()
  local FR, A = F.api.FR, F.api; for i in pairs(F.AIRPORTS) do if i:find("^CITY/36") then F.cmd("dest " .. i) end end; local r = F.AIRPORTS[F.PLAN.dest]; local function ap() return A.APP(r) end
  -- landing
  go("PERF", "APPROACH"); has("CITY", "NEXT", "TOUCHDOWN + FINAL", "G/S", "Vapp"); shot("app"); T.tap("TOUCHDOWN"); has("Final leg", "after a miss", "SAME", "Aim point", "Threshold"); local a0 = ap().ifDist
  pm("Final leg", "-"); chk("a tap: up to 500 m", a0 - ap().ifDist > 0 and a0 - ap().ifDist <= 501, a0 - ap().ifDist); while ap().ifDist > a0 / 2 do pm("Final leg", "-") end; shot("touch"); T.tap("AFTER A MISS"); has("LONGER"); T.tap("AFTER A MISS")
  local d = ap().aim; pm("Aim point", "-"); chk("aim point nearer", ap().aim < d); pm("Threshold", "-"); T.tap("Aim point AUTO"); T.tap("Threshold AUTO"); T.tap("Final leg AUTO"); chk("a tap on yellow: automatic", math.abs(ap().ifDist - a0) < 1)
  T.tap("BACK"); local g = ap().gs; T.tap("+.5"); chk("steeper", ap().gs > g + 0.4, ap().gs); T.tap("G/S AUTO"); chk("G/S automatic", math.abs(ap().gs - g) < 0.01); local v = ap().vapp; pm("Vapp", "-"); chk("Vapp slower", ap().vapp < v); T.tap("Vapp AUTO"); pm("Vapp", "+"); chk("Vapp faster", ap().vapp > v); T.tap("Vapp AUTO")
  -- the messages of the final leg
  F.cmd("terrain 250"); go("PERF", "APPROACH", "TOUCHDOWN"); for _ = 1, 60 do pm("Final leg", "-") end; chk("line: as steep as it can", T.toast():find("THE TERRAIN LINE NEEDS IT. SHORTER: OVERRIDE", 1, true), T.toast()); chk("steeper by itself", ap().gs > g + 1, ap().gs)
  T.tap("Final leg AUTO"); T.tap("BACK"); T.tap("-.5"); T.tap("TOUCHDOWN"); for _ = 1, 60 do pm("Final leg", "-") end; chk("line, own glideslope", T.toast():find("THE TERRAIN LINE NEEDS IT: STEEPER, OR OVERRIDE", 1, true), T.toast()); T.tap("Final leg AUTO"); T.tap("BACK"); T.tap("G/S AUTO")
  F.cmd("terrain off"); go("PERF", "APPROACH", "TOUCHDOWN"); for _ = 1, 60 do pm("Final leg", "-") end; chk("the plane's own limit", T.toast():find("THAT IS THE LIMIT FOR THIS PLANE", 1, true), T.toast()); T.tap("Final leg AUTO")
  -- the other end, and never from there
  go("FPLN"); has("LAND"); T.tap("LANDING"); has("ARRIVAL CITY", "Runway 18", "Runway 36", "CHOSEN"); T.tap("RUNWAY 18"); chk("other end", F.PLAN.dest:find("/18"), F.PLAN.dest); T.tap("RUNWAY 36"); chk("and back", F.PLAN.dest:find("/36"), F.PLAN.dest); go("AIRPORTS"); has("OPEN"); T.tap("OPEN"); T.tap("EDIT"); T.tap("RULES"); has("RULES", "TO ", "LANDING OK"); T.tap("LANDING OK"); has("NO LANDING"); T.tap("NO LANDING")
  -- on the way
  go("PERF", "VERTICAL"); has("Terrain line", "Cruise alt", "Climb FPA", "Desc. FPA", "Glideslope", "Fastest at"); T.tap("TERRAIN LINE"); has("FLAT"); go("PERF", "SPEEDS"); has("Auto cruise", "Cruise", "VMO (max)", "Bank limit"); local a, b = "ECON", "MAX CRUISE"; if T.has(b) then a, b = b, a end; T.tap(a); has(b); T.tap(b); has(a)
  for _ = 1, 12 do pm("Bank limit", "+") end; chk("bank up to 30", F.CFG.maxBank == 30, F.CFG.maxBank); has("ALL AUTO"); T.tap("ALL AUTO"); T.tap("TAP AGAIN"); chk("all automatic", FR.isNormal())
  -- settings and problems
  go("MORE", "EXTRAS"); has("Override", "FUEL", "MONITORS"); T.tap("OVERRIDE"); T.tap("OVERRIDE SWITCH"); T.tap("OVERRIDE SWITCH"); chk("two taps: on", FR.set.risk == true); has("ON: DANGER"); T.tap("OVERRIDE SWITCH"); chk("one tap: off", not FR.set.risk); T.tap("BACK")
  T.tap("FUEL"); has("FUEL", "Read tanks"); go("MORE", "EXTRAS", "MONITORS"); has("MONITORS"); go("PLANE"); has("LEARNING ON"); T.tap("LEARNING ON"); has("LEARNING OFF"); T.tap("LEARNING OFF")
  go("PERF", "SYSTEMS"); has("Engines", "CHECK ON"); T.tap("ENGINE CHECK"); T.tap("ENGINE CHECK"); has("CHECK OFF"); T.tap("ENGINE CHECK"); T.tap("CONTROLS"); has("NOSE UP", "ROLL RIGHT", "NOSE RIGHT", "TURN ROUND")
  end, debug.traceback); if not ok then chk("no error", false, e) end end }
function S.report(F, SIM) return T.report(F, SIM) end
return S

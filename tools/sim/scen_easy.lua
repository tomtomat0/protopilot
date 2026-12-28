-- Easy mode end to end, touch only: pick SIM on the WHERE TO screen, TAKE OFF (2 taps), CIRCLE HERE, CONTINUE, land
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local MC
local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local log, shots = {}, {}
local function shot(tag) local d = mc().dump(); shots[#shots + 1] = "---- " .. tag .. "\n" .. table.concat(d, "\n") end
local function tap(l) mc().dump(); local ok = mc().easyTap(l); log[#log + 1] = string.format("tap %-14s %s  buttons=[%s]", l, ok and "ok" or "MISSING", table.concat(mc().easyButtons(), "|")) end
table.remove(S.events, 2)   -- no scripted "auto": everything is done by tapping
S.events[#S.events + 1] = { t = 0.5, fn = function(F)
  -- start from nothing: empty plan, no destination; a second airport FAR 15 km away
  F.cmd("rwy add FAR/22 8817 -12135 216 63")
  F.cmd("wp clr"); F.PLAN.dest = nil
  mc().setEasy(true)
  shot("ground, no plan")
  tap("")   -- first airport button (label empty, the text is drawn over it)
  shot("after picking")
  tap("FLAT"); tap("\16 TAKE OFF"); tap("TAP AGAIN")
end }
local did = {}
local ev0 = S.every
function S.every(F, SIM, P, el)
  ev0(F, SIM, P, el)
  if F.M.phase == "PARKED" and did.a and not did.p then did.p = el; shot("arrived") end
  if not did.a then S.parkedT = nil; S.duration = tonumber(os.getenv("DUR") or 1500) end
  if os.getenv("EZ2") then
    -- in flight: change destination back to SIM, then fly by hand for 25 s, then autopilot on again
    if F.M.phase == "AIR" and SIM.y > 105 and not did.n and el > 120 then did.n = el; tap("DIVERT"); shot("pick in flight"); tap("") end
    if did.n and not did.m and el > did.n + 30 then did.m = el; tap("MANUAL"); tap("TAP AGAIN"); shot("manual") end
    if did.m and not did.o and el > did.m + 25 then did.o = el; tap("MANUAL ON"); log[#log + 1] = "AP back: lat=" .. F.M.lat .. " vert=" .. F.M.vert .. " dest=" .. tostring(F.PLAN.dest) end
    if F.M.phase == "APPROACH" and not did.a then did.a = el; shot("landing") end
    return
  end
  if F.M.phase == "AIR" and SIM.y > 105 and not did.c and el > 120 then did.c = el; shot("cruise"); tap("HOLD HERE")
    local R, li = F.ROUTE(); local nm = {}
    for k = 1, #R do nm[#nm + 1] = (k == li and ">" or "") .. tostring(R[k].name) .. (R[k].hold and "(H)" or "") end
    log[#log + 1] = "after circle: msg=" .. tostring(F.M.msg) .. " lat=" .. F.M.lat .. " route=" .. table.concat(nm, " ") .. " wps=" .. #F.PLAN.wps end
  if did.c and F.M.hold and F.M.hold.lap >= 1 and not did.x then did.x = el; shot("circling"); tap("EXIT HOLD") end
  if F.M.phase == "APPROACH" and not did.a then did.a = el; shot("landing") end
  if F.M.phase == "PARKED" and did.a and not did.p then did.p = el; shot("arrived") end
end
local rep0 = S.report
function S.report(F, SIM)
  local rw = F.AIRPORTS[F.PLAN.dest] or {}
  return rep0(F, SIM):gsub("along.*maxRoll", "maxRoll") .. string.format("  distFromDest=%.0f dest=%s", math.sqrt((SIM.x - (rw.x or 0)) ^ 2 + (SIM.z - (rw.z or 0)) ^ 2), tostring(F.PLAN.dest)) .. "\n" .. table.concat(log, "\n") .. "\n" .. table.concat(shots, "\n") end
return S

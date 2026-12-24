-- hold at XWD (2 laps) with a chosen inbound course/turn -> direct / teardrop / parallel entry; must exit and land
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = 1900
local CRS, TURN = tonumber(os.getenv("CRS") or "109"), os.getenv("TURN") or "R"
S.events[#S.events + 1] = { t = 0.5, fn = function(F) F.PLAN.wps[2].hold = { crs = CRS, turn = TURN, legT = 60, laps = 2 } end }
local h = { entry = nil, maxD = 0, maxRoll = 0, t0 = nil, t1 = nil, states = {}, xtkFix = {} }
local ev0 = S.every
local lastSt
function S.every(F, SIM, P, el)
  ev0(F, SIM, P, el)
  local H = F.M.hold
  if H then
    h.entry = h.entry or H.entry; h.t0 = h.t0 or el; h.t1 = el
    local R, li = F.ROUTE(); local fx = R[li]
    h.maxD = math.max(h.maxD, math.sqrt((SIM.x - fx.x) ^ 2 + (SIM.z - fx.z) ^ 2)); h.R = H.R
    h.maxRoll = math.max(h.maxRoll, math.abs(SIM.ph))
    if H.st ~= lastSt then h.states[#h.states + 1] = H.st .. "@" .. math.floor(el); if H.st == "TURN1" and lastSt == "INB" then h.xtkFix[#h.xtkFix + 1] = string.format("%.0f", F.NAV.xtk or 0) end; lastSt = H.st end
  end
end
local rep0 = S.report
function S.report(F, SIM)
  return rep0(F, SIM) .. string.format("\nHOLD entry=%s dur=%.0fs maxDist=%.0f (R=%.0f, 1min leg=%.0f) maxRoll=%.1f xtkAtFix=%s\n  %s",
    tostring(h.entry), (h.t1 or 0) - (h.t0 or 0), h.maxD, h.R or 0, 85 * 60, h.maxRoll, table.concat(h.xtkFix, ","), table.concat(h.states, " "))
end
return S

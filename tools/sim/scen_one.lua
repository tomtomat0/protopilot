-- brand-new aircraft with ONE saved runway (the one it stands on). KIND=same: dest = own airport; KIND=to: plain takeoff, then LAND NEAREST; KIND=easy: what easy mode offers
local S = dofile(os.getenv("SIMDIR") .. "/scen_prof.lua")
local KIND = os.getenv("KIND") or "same"
local MC
local function mc() if not MC then MC = dofile(os.getenv("MCDU")); MC.init(_G.FMS) end return MC end
local note = {}
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true
  local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c); local L = tonumber(os.getenv("RLEN") or 5000)
  for k in pairs(F.AIRPORTS) do F.AIRPORTS[k] = nil end
  F.cmd(("rwy ends A 0 0 %d %d 63"):format(math.floor(dx * L), math.floor(dz * L))); F.cmd("wp clr"); F.PLAN.dest = nil
  if KIND == "easy" then local d = mc().dump(); note[#note + 1] = "EASY SCREEN:\n" .. table.concat(d, "\n") .. "\nbuttons=[" .. table.concat(mc().easyButtons(), "|") .. "]"
    local tapped = mc().easyTap("ROUND TRIP FROM HERE"); note[#note + 1] = "tapped=" .. tostring(tapped) .. "\n" .. table.concat(mc().dump(), "\n") .. "\nafter: dest=" .. tostring(F.PLAN.dest) .. " toast=" .. tostring(mc().easyState().toast) end
  if KIND == "same" then F.cmd("dest A/04"); note[#note + 1] = "dest A/04 -> dest=" .. tostring(F.PLAN.dest) .. " msg=" .. tostring(F.M.msg) end
end }
S.events[2] = { t = 3, fn = function(F)
  if KIND == "easy" then mc().easyTap("\16 TAKE OFF"); mc().dump(); mc().easyTap("TAP AGAIN"); mc().easyTap("TAP AGAIN") elseif KIND == "to" then F.cmd("to") else F.cmd("auto"); if F.M.phase ~= "TAKEOFF" then F.cmd("auto") end end
  note[#note + 1] = "after takeoff command: phase=" .. F.M.phase .. " msg=" .. tostring(F.M.msg)
end }
local ev = S.every; local did
function S.every(F, SIM, P, el)
  ev(F, SIM, P, el)
  if KIND == "to" and F and F.M.phase == "AIR" and el > 90 and not did then did = true; mc().setEasy(true); mc().dump(); local ok = mc().easyTap("LAND NEAREST"); note[#note + 1] = "LAND NEAREST tap " .. tostring(ok) .. " dest=" .. tostring(F.PLAN.dest) .. " msg=" .. tostring(F.M.msg) end
end
local rep = S.report
function S.report(F, SIM, P) return table.concat(note, "\n") .. "\n" .. rep(F, SIM, P) end
return S

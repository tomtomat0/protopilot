-- review2: the THRUST row of the autopilot panel (thrust by hand in flight) against the map panel beside it
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
S.duration = 170
local out, did = {}, {}
local ev0 = S.every
function S.every(F, SIM, P, el)
  if F.M.phase == "AIR" and SIM.y > 120 and el > 150 and not did.a then did.a = el; F.cmd("athr off") end
  if did.a and el > did.a + 1 and not did.b then did.b = true
    local MC = dofile(os.getenv("MCDU")); MC.init(F); MC.setEasy(true)
    local scr = MC.dump()
    out[#out + 1] = ("athr=%s V=%.0f; FLY tab rows 7-9 (| marks column 26; the map/stat panel starts at column 27):"):format(F.M.athr, F.S.V)
    for y = 7, 9 do out[#out + 1] = "  " .. scr[y]:sub(1, 25) .. "|" .. scr[y]:sub(26, 51) end
    F.cmd("spd managed"); scr = MC.dump(); out[#out + 1] = "same rows with autothrust on:"
    for y = 7, 9 do out[#out + 1] = "  " .. scr[y]:sub(1, 25) .. "|" .. scr[y]:sub(26, 51) end
  end
  ev0(F, SIM, P, el)
end
function S.report(F, SIM) SIM.events = {}; return "REVIEW2 ui\n" .. table.concat(out, "\n") end
return S

-- thrust lever in the cockpit. MODE = taxi | rto | air | stuck
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua")
local MODE = os.getenv("MODE") or "air"
S.duration = (MODE == "air") and 1700 or 120
local log, did, last = {}, {}, nil
local function L(el, s) log[#log + 1] = ("t=%.0f %s"):format(el, s) end
if MODE ~= "air" then table.remove(S.events, 2) end      -- no scripted takeoff
local ev0 = S.every
function S.every(F, SIM, P, el)
  local M, lv = F.M, SIM.lever
  if M.msg ~= last then last = M.msg
    if last:find("LEVER") or last:find("TAXI") or last:find("PARKED") or last:find("THRUST") or last:find("GO AROUND") or last:find("REJECT") then L(el, "MSG " .. last) end end
  if MODE == "stuck" then
    if not did.a then did.a = true; lv.stuck = true; lv.state = 6 end
    if el > 10 and not did.b then did.b = true
      L(el, ("stuck lever at 6: phase=%s thrMan=%.2f V=%.1f writes=%d readOnly=%s -> %s"):format(M.phase, M.thrMan, F.S.V, lv.writes, tostring(F.api.LV.ro), (M.phase == "PARKED" and F.S.V < 0.5) and "PASS" or "FAIL")) end
  elseif MODE == "taxi" then
    if el > 5 and not did.a then did.a = true; L(el, ("lever follows computer: state=%d confirmed=%s"):format(lv.state, tostring(F.api.LV.ok))); lv.state = 3 end
    if did.a and not did.b and el > 8 then did.b = true; L(el, ("lever pushed to 3: phase=%s thrMan=%.2f -> %s"):format(M.phase, M.thrMan, (M.phase == "TAXI" and math.abs(M.thrMan - 0.2) < 0.01) and "PASS" or "FAIL")) end
    if did.b and not did.c and el > 25 then did.c = true; L(el, ("rolling V=%.1f"):format(F.S.V)); lv.state = 0 end
    if did.c and not did.d and el > 110 then did.d = true; L(el, ("lever back to 0: phase=%s V=%.1f -> %s"):format(M.phase, F.S.V, M.phase == "PARKED" and "PASS" or "FAIL")) end
  elseif MODE == "rto" then
    if el > 3 and not did.a then did.a = true; F.cmd("auto") end
    if did.a and not did.b and M.phase == "TAKEOFF" and F.S.V > 30 then did.b = true; L(el, ("takeoff roll V=%.0f lever=%d"):format(F.S.V, lv.state)); lv.state = 0 end
    if did.b and not did.c and (el > 110 or (el > 10 and M.phase == "PARKED")) then did.c = true; L(el, ("after pulling the lever: phase=%s V=%.1f auto=%s -> %s"):format(M.phase, F.S.V, tostring(M.auto), M.phase == "PARKED" and "PASS" or "FAIL")) end
  else
    if M.phase == "AIR" and SIM.y > 120 and el > 150 and not did.a then did.a = true; did.t0 = el
      L(el, ("cruise: athr=%s lever=%d thrust=%.2f"):format(M.athr, lv.state, SIM.thr or -1)); lv.state = 2 end
    if did.a and not did.b and el > did.t0 + 3 then did.b = true
      L(el, ("lever pulled to 2: athr=%s thrMan=%.2f -> %s"):format(M.athr, M.thrMan, (M.athr == "OFF" and math.abs(M.thrMan - 2 / 15) < 0.01) and "PASS" or "FAIL")) end
    if did.b and not did.c and M.athr == "SPD" then did.c = el; L(el, ("autothrust came back by itself at V=%.0f"):format(F.S.V)) end
    if did.c and not did.d and el > did.c + 30 then did.d = el; lv.state = 13 end
    if did.d and not did.e and el > did.d + 3 then did.e = el; L(el, ("lever pushed to 13: athr=%s -> %s"):format(M.athr, M.athr == "OFF" and "PASS" or "FAIL")); F.cmd("spd managed") end
    if did.e and not did.f and el > did.e + 5 then did.f = true; L(el, ("SPEED AUTO: athr=%s lever=%d -> %s"):format(M.athr, lv.state, M.athr == "SPD" and "PASS" or "FAIL")) end
    if M.phase == "APPROACH" and F.S.ra < 60 and not did.g then did.g = true; lv.state = 15 end
  end
  ev0(F, SIM, P, el)
end
local rep0 = S.report
function S.report(F, SIM) return table.concat(log, "\n") .. "\n" .. rep0(F, SIM) end
return S

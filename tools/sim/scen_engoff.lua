-- the engine check switched off. MODE = keep (off before the flight, the gauge of engine 1 fails in the cruise: nobody may notice) | false (check on, a false alarm in the
-- cruise, then off: it must forget it and fly on) | em (the same in an emergency landing) | roll (the gauge fails on the takeoff roll: no rejected takeoff)
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local MODE = os.getenv("MODE") or "keep"
local q, bad, last = {}, {}, nil; S.duration = 1100; local ev0, rep0 = S.every, S.report
local function chk(n, ok, x) if not ok then bad[#bad + 1] = n .. " " .. tostring(x) end end
function S.every(F, SIM, P, el)
  local FR, M = F.FR or F.api and F.api.FR or q.FR, F.M
  if not FR then FR = _G.FR end; q.FR = FR
  if not q.s and el > 0.6 then q.s = true
    for _, e in ipairs(q.wrap or {}) do e() end
    if MODE == "keep" or MODE == "roll" then F.cmd("engcheck off"); chk("said", tostring(M.msg):find("ENGINE CHECK OFF"), M.msg); chk("set", FR.set.noEng == true); F.cmd("drill 1 15"); chk("no drill", not FR.drill, M.msg) end end
  if MODE == "roll" and M.phase == "TAKEOFF" and F.S.V > 12 then SIM.engDead[1] = q.g == nil and true or SIM.engDead[1]; if not q.g then q.g = el end; if el > q.g + 3 then SIM.engDead[1] = nil end end
  if MODE == "keep" and el > 60 and M.phase == "AIR" then if not q.g then q.g = el; SIM.engDead[1] = true end; if el > q.g + 3 then SIM.engDead[1] = nil end end
  if (MODE == "false" or MODE == "em") and el > 60 and M.phase == "AIR" and not q.g then q.g = el; if MODE == "em" then for i = 1, 2 do SIM.engDead[i] = true end else SIM.engDead[1] = true end end
  if (MODE == "false" or MODE == "em") and q.g and not q.o and FR.deadN > 0 and (MODE == "false" or FR.em) then q.o = el; SIM.engDead[1], SIM.engDead[2] = nil, nil; F.cmd("engcheck off"); chk("forgot", FR.deadN == 0 and not FR.em, FR.deadN) end
  if (MODE == "keep" or MODE == "roll" or q.o) and (FR.deadN > 0 or FR.em) then chk("noticed at " .. math.floor(el), false, FR.deadN) ; MODE = "x" end
  if tostring(M.msg) ~= last then last = tostring(M.msg); if last:find("^RTO") or last:find("FADING") then chk("message", false, last) end end
  ev0(F, SIM, P, el)
  if S.parkedT and not q.x then q.x = true; S.duration = S.parkedT + 3 end
end
function S.report(F, SIM, ...) if rep0 then rep0(F, SIM, ...) end
  chk("the case happened", q.g ~= nil); if os.getenv("MODE") == "false" or os.getenv("MODE") == "em" then chk("noticed before", q.o ~= nil) end; chk("landed", F.M.phase == "PARKED", F.M.phase .. " " .. tostring(F.M.msg))
  print(#bad == 0 and "PASS ENGOFF" or "FAIL ENGOFF " .. table.concat(bad, "; ")) end
return S

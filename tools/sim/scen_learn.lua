-- LEARNING OFF: MODE = off (own plane or PLANE=: a flight changes nothing that was learned) | on (it does) | long (it lands longer than learned: said and shown, not changed) |
-- lift (the wings carry 1/OFF of what was learned: from 15 % on (25 % at small angles) it is measured again although it is off, else it crashes; ON=1: the same with learning on) | first (PLANE=, switched off before its first flight: learns until it has landed) | second (PLANE=: learns on its first flight, switched off after it, a second flight changes nothing) | forget (FORGET switches it on again, estimates of this aircraft)
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 2600, events = {} }; local MODE, OWN = os.getenv("MODE") or "off", not os.getenv("PLANE")
function S.init(SIM, P) SIM.psi, SIM.onGround, SIM.x, SIM.z = 0, true, 0, 0; if OWN then SIM.y, SIM.th = 68.86, 0.5 else SIM.y = P.gearY end end
local st, was, seen, parked = 0, nil, {}, nil
local function vals(F) local L, E, r = F.api.LPERF, F.api.LEARN, {}; for k, v in pairs(L) do if k ~= "def" and not (L.def and L.def[k]) and k ~= "nb" and k ~= "soft" then r[k] = textutils.serialize(v) end end
  for i = 8, 20 do r["NP" .. i] = E.NP[i] end; r.vlo, r.toA, r.vavg = E.vlo, E.toA, E.vavg; return r end
local function diff(a, b) local r = {}; for k in pairs(b) do if a[k] ~= b[k] then r[#r + 1] = k end end; for k in pairs(a) do if b[k] == nil then r[#r + 1] = "-" .. k end end; table.sort(r); return table.concat(r, " ") end
S.events[1] = { t = 0.5, fn = function(F, SIM) F.cmd("land flat"); F.cmd(("rwy ends HOME %d %d %d %d 63"):format(SIM.x, SIM.z + 60, SIM.x, SIM.z - 3000)); F.cmd(("rwy ends FAR %d %d %d %d 63"):format(SIM.x, SIM.z - 18000, SIM.x, SIM.z - 21000))
  F.cmd(("rwy ends LAST %d %d %d %d 63"):format(SIM.x, SIM.z - 40000, SIM.x, SIM.z - 43000)); F.cmd("dest FAR/36"); F.cmd("crz 170"); T.mc().setEasy(true) end }
function S.every(F, SIM, P, el)
  local M, FR, L, E = F.M, F.api.FR, F.api.LPERF, F.api.LEARN; F.FUEL.hydOk = true
  if el - (S.tk or 0) >= 1 then S.tk = el; FR.lrTick(); FR.tripTick() end      -- (the program's main loop does that, and it does not run here)
  if M.msg and tostring(M.msg):find("LEARNED") or tostring(M.msg):find("WINGS LIFT") then seen[tostring(M.msg)] = (seen[tostring(M.msg)] or 0) + (S.lm ~= M.msg and 1 or 0) end; S.lm = M.msg
  if st == 0 and el > 1 then st = 1; T.mc().ezReset(); tap("PLANE"); chk("on by itself", has("LEARNING ON") and FR.lrn())
    if MODE == "long" then L.roll, L.rollS = { 40 }, { 40 } end
    if MODE == "lift" then for i = 8, 20 do E.NP[i] = E.NP[i] * tonumber(os.getenv("OFF") or 1.3) end end
    if os.getenv("ON") then st = 1; T.mc().ezReset(); return end
    if MODE ~= "on" and MODE ~= "second" then tap("LEARNING ON"); chk("switched off", has("LEARNING OFF") and FR.set.noLrn, T.toast()); chk("says what it does", T.toast():find(not OWN and "FIRST LANDING" or "STAY"), T.toast()); chk("saved", (SIM.disk["/apset.txt"] or ""):find("noLrn = true")) end
    shot("plane"); F.cmd("learning"); chk("the command tells", M.msg == "LEARNING IS " .. ((MODE == "on" or MODE == "second") and "ON" or "OFF"), M.msg)
    if MODE == "forget" then L.tdE = { nc = { 90, 90 } }; L.tofx90 = { 500 }; if not OWN then E.flown = true end; tap("FORGET"); tap("TAP AGAIN"); chk("on again", FR.lrn() and not FR.set.noLrn and has("LEARNING ON"), M.msg); chk("all of it", not L.tdE and not L.tofx90)
      chk("estimates of this aircraft", L.def == nil and OWN or L.def and L.def.to and math.abs(L.to[1] / (851 * FR.sv ^ 2) - 1) < 0.02, L.to[1] .. " sv " .. FR.sv); S.duration = el + 3; st = 9; return end
    T.mc().ezReset(); was = vals(F); S.np = E.NP[18] end
  if st == 1 and M.phase == "PARKED" and el > 14 and el > (S.go or 0) then S.go = el + 4; F.cmd("auto") end
  if st == 1 and M.phase == "AIR" then st = 2 end
  if st == 2 and M.phase == "PARKED" then parked = parked or el
    if el > parked + 4 and MODE == "second" and not S.two then S.two = true; T.mc().ezReset(); tap("PLANE"); tap("LEARNING ON"); chk("switched off", has("LEARNING OFF") and not FR.lrn(), T.toast()); T.mc().ezReset(); was = vals(F); st, parked = 1, nil; F.cmd("dest LAST/36")
    elseif el > parked + 4 then st = 9; S.duration = el + 1; local d = diff(was, vals(F)); T.mc().ezReset(); tap("PLANE"); shot("after"); local said = {}; for k, n in pairs(seen) do said[#said + 1] = k .. " x" .. n end; said = table.concat(said, "; ")
      if MODE == "on" then chk("learned", d:find("roll") and d:find("NP"), d); chk("nothing to say", said == "", said)
      elseif MODE == "first" then chk("learned from the first flight", d:find("roll") and d:find("NP") and E.flown, d); chk("and stops now", not FR.lrn()); chk("nothing to say", said == "", said)
      elseif MODE == "lift" then local q = S.np / E.NP[18]; chk("measured again only when it is far off", (math.abs(q - 1) > 0.14) == (math.abs(tonumber(os.getenv("OFF") or 1.3) - 1) > 0.17), ("%.2f"):format(q)); chk("said", (said == "THE WINGS LIFT DIFFERENTLY NOW x1") == (math.abs(q - 1) > 0.09), said); chk("the distances stay", not d:find("roll") and not d:find("float "), d); chk("frozen again", not FR.lrn() and not FR.lrL)
      else chk("nothing changed", (d:gsub("%S+", function(k) return was[k] == nil and "" or nil end):gsub("%s", "")) == "", "measured for the first time: " .. d)
        if MODE == "off" or MODE == "second" then chk("nothing to say", said == "", said) else
          chk("said once", said == "LONGER LANDING THAN LEARNED x1", said); chk("shown", has("No longer matches")); tap("LEARNING OFF"); chk("on: gone", FR.lrn() and not has("No longer matches")) end end end end
end
function S.report(F, SIM) chk("finished", st == 9, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S

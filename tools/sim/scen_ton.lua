-- stated takeoff distance before the first and before the second takeoff, and what it really took
local S = dofile("tools/sim/scen_circ.lua"); local ev = S.every; local o, k, x0, z0 = {}, 0, 0, 0; local on
S.every = function(F, SIM, P, el) if F then local M = F.M
  if o.cut and M.msg ~= o.ms then o.ms = M.msg; if #(o.mm or {}) < 9 then o.mm = o.mm or {}; o.mm[#o.mm + 1] = ("%.0f m %.0f/s %s"):format(math.sqrt(SIM.x ^ 2 + SIM.z ^ 2), SIM.V, tostring(M.msg):sub(1, 60)) end end
  if M.phase == "TAKEOFF" and not on then on = true; k = k + 1; x0, z0 = SIM.x, SIM.z; o[k] = { need = F.api.toNeedMin(), t = el } end
  if M.phase == "PARKED" and el > 5 then on = false end
  if on and o[k] and not o[k].run and not SIM.onGround and SIM.y - P.gearY > 1 then o[k].run = math.sqrt((SIM.x - x0) ^ 2 + (SIM.z - z0) ^ 2) end
  if on and o[k] and not o[k].r15 and SIM.y - P.gearY > 10 then o[k].r15 = math.sqrt((SIM.x - x0) ^ 2 + (SIM.z - z0) ^ 2); if k == 2 then S.duration = el end end end
  ev(F, SIM, P, el)
  if F and k == 1 and not o.cut and F.M.phase == "PARKED" and el > 60 and SIM.V < 0.3 and math.abs(SIM.x) + math.abs(SIM.z) < 1 then o.cut = true; local q = {}; for k2, v in pairs(F.api.LPERF) do if tostring(k2):match("^to") and type(v) == "table" then q[#q + 1] = k2 .. "=" .. table.concat(v, ",") end end; o.lp = table.concat(q, " ") .. " vlo " .. tostring(F.api.LEARN.vlo) .. " lv " .. table.concat(F.api.toLevels(), ",") .. " NOSE " .. tostring(F.CFG.noseLen); local c = math.rad(36)
    local L = math.max((F.api.toNeedMin()) + 1, 60); o.L = L; F.cmd(("rwy ends A 0 0 %d %d 63"):format(math.floor(math.sin(c) * L + 0.5), math.floor(-math.cos(c) * L + 0.5))) end end
S.report = function() print("LPT " .. tostring(o.lp)); print("MM " .. table.concat(o.mm or {}, " > ")); local s = {}; for i, q in ipairs(o) do s[i] = ("T%d says %s run %.0f at10m %.0f"):format(i, tostring(q.need), q.run or -1, q.r15 or -1) end; return "END TON rwy " .. tostring(o.L) .. (o[2] and o[2].run and o.L and (o[2].run < o.L * 0.95 and " OK " or " TOO LATE ") or " NOT UP ") .. table.concat(s, " | ") end
return S

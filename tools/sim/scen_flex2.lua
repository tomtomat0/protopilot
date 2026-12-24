-- FLEX of other aircraft: first a flight with full thrust, then FLEX. XL=n: runway n times as long as FLEX 60 % needs (default 3000 m)
-- stated takeoff distance before the first and before the second takeoff, and what it really took
local S = dofile("tools/sim/scen_circ.lua"); local ev = S.every; local o, k, x0, z0 = {}, 0, 0, 0; local on
S.every = function(F, SIM, P, el) if F then local M = F.M
  if o.cut and M.msg ~= o.ms then o.ms = M.msg; if #(o.mm or {}) < 9 then o.mm = o.mm or {}; o.mm[#o.mm + 1] = ("%.0f m %.0f/s %s"):format(math.sqrt(SIM.x ^ 2 + SIM.z ^ 2), SIM.V, tostring(M.msg):sub(1, 60)) end end
  if M.phase == "TAKEOFF" and not on then on = true; k = k + 1; x0, z0 = SIM.x, SIM.z; o[k] = { need = F.api.toNeedMin(), t = el } end
  if M.phase == "PARKED" and el > 5 then on = false end
  if on and o[k] and SIM.onGround and SIM.V > 4 then o[k].thr = math.max(o[k].thr or 0, F.api.FR.thrNow and F.api.FR.thrNow() or 0); o[k].v = SIM.V end
  if on and o[k] and not o[k].run and not SIM.onGround and SIM.y - P.gearY > 1 then o[k].run = math.sqrt((SIM.x - x0) ^ 2 + (SIM.z - z0) ^ 2) end
  if on and o[k] and not o[k].r15 and SIM.y - P.gearY > 10 then o[k].r15 = math.sqrt((SIM.x - x0) ^ 2 + (SIM.z - z0) ^ 2); if k == 2 then S.duration = el end end end
  ev(F, SIM, P, el)
  if F and k == 1 and not o.cut and F.M.phase == "PARKED" and el > 60 and SIM.V < 0.3 and math.abs(SIM.x) + math.abs(SIM.z) < 1 then o.cut = true; local q = {}; for k2, v in pairs(F.api.LPERF) do if tostring(k2):match("^to") and type(v) == "table" then q[#q + 1] = k2 .. "=" .. table.concat(v, ",") end end; o.lp = table.concat(q, " ") .. " vlo " .. tostring(F.api.LEARN.vlo) .. " lv " .. table.concat(F.api.toLevels(), ",") .. " NOSE " .. tostring(F.CFG.noseLen); local c = math.rad(36)
    F.cmd('flex on'); local L = tonumber(os.getenv('XL') or 3000); if L < 1 then local f = F.api.FR.fxRun(-L * F.api.toLevels()[#F.api.toLevels()]); L = f and math.floor(f + 41) or 0; if L == 0 then S.duration = el; o.no = true; return end end; o.L = L; o.vlo, o.toA = F.api.LEARN.vlo, F.api.LEARN.toA; F.cmd(("rwy ends A 0 0 %d %d 63"):format(math.floor(math.sin(c) * L + 0.5), math.floor(-math.cos(c) * L + 0.5))) end end
S.report = function() print("LPT " .. tostring(o.lp)); print("MM " .. table.concat(o.mm or {}, " > ")); local s = {}; for i, q in ipairs(o) do s[i] = ("T%d says %s run %.0f at10m %.0f thr %.0f%% v %.0f"):format(i, tostring(q.need), q.run or -1, q.r15 or -1, (q.thr or 0) * 100, q.v or -1) end; return o.no and "END FX2 no FLEX at this thrust" or "END FX2 rwy " .. tostring(o.L) .. (o[2] and o[2].run and o.L and (o[2].run < o.L * 0.95 and " OK " or " TOO LATE ") or " NOT UP ") .. table.concat(s, " | ") end
return S

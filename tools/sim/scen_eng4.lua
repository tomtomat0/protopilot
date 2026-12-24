-- An engine stops in a chosen part of the flight; how hard is the landing, and where. WHEN=roll50|roll90 (share of the lift-off speed) | lift (1 s off the ground) | climb (40 m) | cruise |
-- final60|final25|final8 (height above the runway on the approach). ENG=1 | 1+2 | 1:1 (one propeller of a control). DUMP=1: the state when the computer has noticed, for limitp.c
local S = dofile("tools/sim/scen_circ.lua"); local ev = S.every; local E = os.getenv
local when, E0 = E("WHEN") or "cruise", E("ENG") or "1"; local T0, on, due, mb, nev, told, em, out, fly = nil, nil, nil, 0, 0, 0, false, nil, nil
local L = tonumber(E("RLEN") or 1500); local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c)
local later = E("LEG") ~= "2"      -- LEG=2: not in its very first flight, but in the next one (it knows its controls by then)
local function kill(SIM) for w in E0:gmatch("[^+]+") do if tonumber(w) then SIM.engDead[tonumber(w)] = true else SIM.propBad[w] = "stop" end end end
local function dump(tag, SIM, P)
  local V = math.sqrt(SIM.vx ^ 2 + SIM.vy ^ 2 + SIM.vz ^ 2); local gh = SIM.groundH and SIM.groundH(SIM.x, SIM.z) or 0
  print(("DUMP %s %d %d V=%.2f h=%.2f vs=%.2f th=%.2f q=%.2f ph=%.2f p=%.2f beta=%.2f rb=%.2f el=%.3f"):format(tag, #SPEC.engines, SPEC.engines[1].prop and 1 or 0, V, SIM.y - P.gearY - gh, SIM.vy, SIM.th, SIM.q, SIM.ph, SIM.p, SIM.beta or 0, SIM.rb or 0, SIM.el)
    .. (" m=%.1f g=%.2f K=%.1f N=%.1f dk=%.2f ee=%.5f qd=%.4f Ma=%.5f a0=%.2f ae=%.5f pd=%.4f T=%.0f lS=%.3f y=%.1f lv=%.2f ts=%.1f psi=%.2f vx=%.3f vy=%.3f vz=%.3f as=%.3f hs=%.2f arms=%s"):format(P.mass, P.g, P.K0 or P.N, P.N, P.dragK, P.elEff, P.qDamp, P.Ma, P.alpha0, P.ailEff, P.pDamp, P.thrustMax, P.liftS or 0.75, SIM.y, (SIM.thrLv[2] or SIM.thrLv[1] or 0) / 15, P.tailStrike, SIM.psi, SIM.vx, SIM.vy, SIM.vz, SIM.asym or 0, 0, (function() local ax = (SPEC.rr[1] ~= 0) and 1 or 3; local t = {}; for i, e in ipairs(SPEC.engines) do t[i] = ("%.2f"):format((e[ax] + (ax == 3 and SPEC.router[3] or 0)) * SPEC.rr[ax]) end; return table.concat(t, ",") end)())
    .. (SPEC.engines[1].prop and (function() local ax = (SPEC.rr[1] ~= 0) and 1 or 3; local c0, hs, t = ax == 3 and SPEC.router[3] or 0, 0.5, {}
      for i, e in ipairs(SPEC.engines) do hs = math.max(hs, math.abs(e[ax] + c0)); for k, o in ipairs(e.prop.at) do hs = math.max(hs, math.abs(o[ax] + c0)); local bad = SIM.engDead[i] or SIM.propBad[i .. ":" .. k]
        t[#t + 1] = ("%.0f,%.3f,%.2f,%.3f,%d"):format(e.prop.F / #e.prop.at, e.prop.a, (o[ax] + c0) * SPEC.rr[ax], SIM.prop[i].each[k].rpm / e.prop.rpm * e.prop.sign, bad and 1 or 0) end end
      return (" np=%d phs=%.2f tau=%.3f pr=%s;"):format(#t, hs, SPEC.engines[1].prop.tau, table.concat(t, ";")) end)() or ""))
end
S.every = function(F, SIM, P, el)
  ev(F, SIM, P, el); if not F or out then return end; local M, FS = F.M, F.S; local FR = F.api.FR
  if not later and el > 60 and M.phase == "PARKED" then later = true end
  if later and not T0 and M.phase == "AIR" and FS.ra > 3 then T0 = el end
  if E("TRACE") and on and el - (S.tr or -9) >= tonumber(E("TRACE")) - 1e-6 then S.tr = el
    print(("%5.2f %s ra %5.1f V %5.1f vs %6.1f th %6.1f a %5.1f roll %5.1f beta %5.1f thr %.2f el %5.2f lvl %s dead %d em %s plan %s x %.0f"):format(el - on, M.phase, FS.ra, FS.V, SIM.vy, SIM.th, SIM.alpha or 0, SIM.ph, SIM.beta or 0, F.thr(), SIM.el, table.concat((function() local t = {} for i in ipairs(SPEC.engines) do t[i] = ("%.1f"):format(SIM.thrLv[i] or 0) end return t end)(), "/"), FR.deadN, FR.em and "y" or "n", FR.em and FR.em.p and ("d%.0f h%.0f u%.0f t%.0f j%.1f"):format(FR.em.p.d, FR.em.p.h, FR.em.p.u, FR.em.p.t, FR.em.j or 0) or "-", (SIM.x * dx + SIM.z * dz)) .. " " .. tostring(M.msg)) end
  if not on and later then
    local d = false
    if when:match("^roll") then d = M.phase == "TAKEOFF" and SIM.onGround and SIM.V > tonumber(when:match("%d+")) / 100 * F.CFG.Vr
    elseif when == "lift" then d = T0 ~= nil and el > T0 + 1
    elseif when == "climb" then d = T0 ~= nil and M.phase == "AIR" and FS.ra > 40
    elseif when == "cruise" then d = M.phase == "AIR" and T0 ~= nil and el > T0 + 15 and M.vph == "CRZ" and math.abs(FS.fpa) < 1.5 and not M.liftT; due = d and (due or el) or nil; d = d and el > due + 3 + tonumber(E("LATE") or 0)
    elseif when:match("^final") then d = M.phase == "APPROACH" and FS.ra < tonumber(when:match("%d+")) end
    if d then on = el; if E("DUMP") then dump("F", SIM, P) end; kill(SIM); S.V0, S.ra0, S.al0 = FS.V, FS.ra, SIM.x * dx + SIM.z * dz; nev = #SIM.events end
  end
  if M.phase == "PARKED" and el > 60 then S.pk = S.pk or el end; if on and FR.em then em = true end
  if on and told == 0 and FR.deadN > 0 then told = el - on; if E("DUMP") then dump("N", SIM, P) end end
  if on then mb = math.max(mb, math.abs(SIM.ph or 0)) end
  local fin; if SIM.crashed then fin = "CRASH" elseif on and el > on + 5 and SIM.onGround and math.abs(SIM.V or 0) < 1 then fin = "DOWN"
    elseif E("LEG") ~= "2" and not T0 and not on and (el > 240 or M.phase == "PARKED" and el > 40) then fin = "NOTAKEOFF" elseif not on and el > 40 and M.phase == "PARKED" and (E("LEG") ~= "2" or T0 or el > (S.pk or el) + 60) then fin = "NOTREACHED" elseif on and el > on + (tonumber(E("LIM")) or 600) then fin = "STILLFLYING" elseif not on and el > 2400 then fin = "NOTREACHED" end
  if E("DUMP") and told ~= 0 then fin = "DUMPED" end
  if fin then out = true; if later and E("LEG") == "2" then local xc, zc = SIM.x - 3000 * -dz, SIM.z - 3000 * dx; local a2, o2 = xc * dx + zc * dz, math.abs(-xc * dz + zc * dx); if o2 < 15 and a2 > 0 and a2 < L then S.onC = true end end local td, tj = "-", -1
    for i = nev + 1, #SIM.events do local s = type(SIM.events[i]) == "string" and SIM.events[i] or ""; local a, b, c, d = s:match("TOUCHDOWN vs=(%S+) pitch=(%S+) roll=(%S+) V=(%S+)"); local w = a and -a + math.max(-1.5 - b, 0) + 0.5 * math.max(math.abs(c) - 9, 0) or 0; if a and w > tj and on then tj = w; td = ("sink %.1f th %.1f roll %.0f V %.0f"):format(-a, b, c, d) end end
    local al, off = SIM.x * dx + SIM.z * dz, math.abs(-SIM.x * dz + SIM.z * dx)
    print(("ENG4 %s em=%s V=%.0f ra=%.0f after %.0fs told %.2f maxbank %.0f rw=%s al=%.0f off=%.0f sv=%.2f | %s | %s"):format(fin, em and "y" or "n", S.V0 or 0, S.ra0 or 0, on and el - on or 0, told, mb, al > 0 and al < L and off < 15 and "on" or S.onC and "on" or "off", al, off, FR.sv, td, tostring(M.msg):gsub("^CTRL ERR.*:(%d+:.*)", "CTRL ERR %1"):sub(1, 90))); os.exit(0) end
end
return S

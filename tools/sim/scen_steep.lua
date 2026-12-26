-- scen_flap with a glideslope chosen by the pilot (GS, with OVERRIDE): where it touches on a free runway, how hard, and where it stands
local S = dofile(os.getenv("SIMDIR") .. "/scen_flap.lua"); local ev = S.every; local g = tonumber(os.getenv("GS") or 8); local q = { ga = 0 }
function S.every(F, SIM, P, el)
  ev(F, SIM, P, el); if not F then return end
  local ph = F.M.phase; local h = SIM.y - P.gearY
  if ph == "AIR" and h > 40 and not q.set then q.set = true; F.cmd("override on"); F.cmd("override on"); F.cmd("gs " .. g .. " B/04"); F.cmd("gs " .. g .. " B/04"); F.cmd("dest B/04")
    -- NEED=1: the runway is exactly as long as the computer asks for
    if os.getenv("NEED") then local r = F.AIRPORTS["B/04"]; for _ = 1, 3 do r.len = math.ceil(F.api.APP(r).needS * tonumber(os.getenv("NEED"))) + 1 end; F.cmd("dest B/04") end end
  if ph == "APPROACH" and q.ph == "AIR" then local a = F.api.APP(F.AIRPORTS["B/04"]); q.gs, q.need, q.needS, q.aim = a.gs, a.need, a.needS, F.api.FR.tdOf(a) end
  if (ph == "APPROACH" or ph == "FLARE") and h < 150 then q.f = math.min(q.f or 0, F.S.fpa) end
  if ph == "FLARE" and q.ph ~= "FLARE" then q.hf = h end
  if (q.ph == "APPROACH" or q.ph == "FLARE") and ph == "AIR" then q.ga = q.ga + 1; q.why = F.M.msg end
  if q.set and SIM.onGround and not q.td and (ph == "ROLLOUT" or ph == "FLARE" or ph == "APPROACH") then q.td = { SIM.x, SIM.z }; q.sink = SIM.maxVsTd end
  if q.td and ph == "AIR" then q.td = nil end
  if ph == "PARKED" and q.td and not q.done then q.done = { SIM.x, SIM.z }; q.sink = math.max(q.sink or 0, SIM.maxVsTd or 0) end
  if os.getenv("TRACE") and (ph == "FLARE" or ph == "APPROACH") and h < tonumber(os.getenv("TRACE")) and el - (q.lp or 0) >= 0.4 then q.lp = el
    print(("@ %-8s h %5.1f vs %6.2f V %5.1f fpa %5.1f > %5.1f pitch %5.1f aoa %4.1f el %5.2f thr %.2f flD %5.0f fly %s"):format(ph, h, F.S.vs, F.S.V, F.S.fpa, F.T and F.T.fpa or 0, F.S.pitch, F.S.alpha or 0, SIM.el or 0, F.thr and F.thr() or 0, F.M.flD or 0, tostring(F.api.FR.floatV))) end
  q.ph = ph
end
function S.report(F, SIM, P)
  -- STEEP OK: down at the first try, softly, stopped on the runway (and within STOP metres)
  local r = F.AIRPORTS and F.AIRPORTS["B/04"]; local function d(p) return p and r and math.sqrt((p[1] - r.x) ^ 2 + (p[2] - r.z) ^ 2) or -1 end
  local ok = F.M.phase == "PARKED" and not SIM.crashed and q.ga == 0 and (q.sink or 9) < tonumber(os.getenv("SINK") or 2.6) and d(q.done) > 0 and d(q.done) < (r and r.len or 0) and d(q.done) < tonumber(os.getenv("STOP") or 9999)
  return (ok and "STEEP OK | " or "STEEP BAD | ") .. ("gs %.1f flown %.1f flare from %.0f | aim %.0f td %.0f stop %.0f need %.0f/%.0f | sink %.2f ga %d %s | phase %s crashed %s elk %.2f len %.0f"):format(q.gs or 0, q.f or 0, q.hf or -1, q.aim or -1, d(q.td), d(q.done), q.need or -1, q.needS or -1, q.sink or -1, q.ga, q.ga > 0 and tostring(q.why) or "", F.M.phase, tostring(SIM.crashed), F.CFG.elEff * F.CFG.Vapp, r and r.len or -1)
end
return S

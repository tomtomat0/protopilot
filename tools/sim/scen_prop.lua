-- A plane with propellers (PLANE=tools/sim/planesprop/*.lua): set up by src/setup.lua, first flight to another airport, turned round there by hand, and back.
-- GUST=2: gusts (m/s). MASSF=1.1: 10 % heavier than at the setup. THRF=0.9: 10 % less push than the profile says (harness.lua). STOPS=1: refused, or stopped on
-- the runway for want of thrust, is what is wanted here. DEAD=1 (or 12: both) DEADT=100: these engines stop 100 s after the start, DEADV=20: at that speed on the
-- runway; wanted is then only that it comes down softly. PBAD="2:1=loose": not a control but this propeller of it fails (harness.lua, SIM.propBad). WHEN=climb |
-- cruise | idle | final: in that part of the flight. MAXN=0.5: noticed later than that is TOO LATE. BACKT=5: runs again after 5 s. "noticed" = seconds from the failure to the first word about it.
local E = os.getenv
local S = { t0 = 1000, duration = tonumber(E("DUR") or 4500), events = {} }
local st = { log = {}, leg = 1, f = { {}, {} } }
local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c)
local L = tonumber(E("RLEN") or 2500); local D
function S.init(SIM, P)
  if E("MASSF") then P.mass = P.mass * tonumber(E("MASSF")) end
  D = 9000 + 260 * (P.mass * 11 / (0.97 * 0.592 * P.K0)); SIM.psi, SIM.x, SIM.z, SIM.onGround = 36, 0, 0, true end
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true
  F.cmd(("rwy ends A 0 0 %d %d 63"):format(math.floor(dx * L), math.floor(dz * L)))
  F.cmd(("rwy ends B %d %d %d %d 63"):format(math.floor(dx * D), math.floor(dz * D), math.floor(dx * (D + L)), math.floor(dz * (D + L)))); F.cmd("wp clr"); F.cmd("dest B/04")
end }
S.events[2] = { t = 3, fn = function(F) F.cmd("auto"); if F.M.phase ~= "TAKEOFF" then F.cmd("auto") end end }
local G = tonumber(E("GUST") or 0); local gx, gz, gy = 0, 0, 0
function S.every(F, SIM, P, el)
  if not F then return end
  if not st.sd then st.sd = true; math.randomseed(tonumber(E("SEED") or 1)) end      -- (not before the setup: that begins a series of its own)
  if G > 0 then gx = gx * 0.97 + (math.random() - 0.5) * G * 0.5; gz = gz * 0.97 + (math.random() - 0.5) * G * 0.5; P.windX, P.windZ = gx, gz
    if E("GV") then gy = gy * 0.95 + (math.random() - 0.5) * G * 0.4; P.windY = gy * math.min(1, math.max(0.1, (F.S.ra or 0) / 25)) end end      -- GV=1: draughts up and down as well, dying away near the ground
  local ph, when = F.M.phase, E("WHEN")
  local due = when and (when == "climb" and ph == "AIR" and SIM.y > 63 + 40 or when == "cruise" and ph == "AIR" and F.M.vph == "CRZ" and math.abs(F.S.fpa) < 1.5 and not F.M.liftT
    or when == "idle" and ph == "AIR" and el > 60 and F.thr() < 0.12 and SIM.V > 10 or when == "final" and ph == "APPROACH" and F.S.ra < 60) or false
  if when then st.due = due and (st.due or el) or nil; due = due and el - st.due > (when == "idle" and 0.3 or 3) end
  if E("PBAD") and not st.dead and (due or E("DEADT") and el > tonumber(E("DEADT")) or E("DEADV") and ph == "TAKEOFF" and SIM.V > tonumber(E("DEADV"))) then st.dead = el
    for k, w in E("PBAD"):gmatch("(%d+:%d+)=(%a+)") do SIM.propBad[k] = w end; st.log[#st.log + 1] = ("%.0f:--%s %s--"):format(el, E("PBAD"), when or "") end
  if st.dead and E("BACKT") and el > st.dead + tonumber(E("BACKT")) and not st.back then st.back = el; SIM.propBad = {}; SIM.engDead = {} end
  if st.dead and not st.seen and F.api.FR.deadN > 0 then st.seen = el - st.dead end
  if not st.dead and F.api.FR.deadN > 0 then st.false_ = true end
  if E("DEAD") and not st.dead and (due or E("DEADT") and el > tonumber(E("DEADT")) or E("DEADV") and F.M.phase == "TAKEOFF" and SIM.V > tonumber(E("DEADV"))) then st.dead = el; for k in E("DEAD"):gmatch("%d") do SIM.engDead[tonumber(k)] = true end; st.log[#st.log + 1] = ("%.0f:--STOPS--"):format(el) end
  if st.dead then st.minR = math.max(st.minR or 0, math.abs(SIM.ph)); st.beta = math.max(st.beta or 0, math.abs(SIM.beta or 0)) end
  local M, R = F.M, st.f[st.leg]; local along = SIM.x * dx + SIM.z * dz; if st.leg == 2 then along = L - along else along = along - D end      -- how far down the runway it lands on
  if M.msg ~= st.last then st.last = M.msg; if not tostring(M.msg):match("^SEQ") then st.log[#st.log + 1] = ("%.0f:%s"):format(el, M.msg) end; if tostring(M.msg):find("GO AROUND") then R.ga = (R.ga or 0) + 1 end end
  if SIM.onGround and M.phase == "TAKEOFF" then R.x0 = R.x0 or { SIM.x, SIM.z }; R.roll = math.sqrt((SIM.x - R.x0[1]) ^ 2 + (SIM.z - R.x0[2]) ^ 2) end
  if M.phase == "AIR" then R.air = true; R.vLo = R.vLo or F.S.V; R.top = math.max(R.top or 0, SIM.y - 63); R.bank = math.max(R.bank or 0, math.abs(SIM.ph))
    if M.vph == "CRZ" and not M.liftT and math.abs(F.S.fpa) < 1.5 and not F.api.FR.tune then R.n = (R.n or 0) + 1; R.v = (R.v or 0) + F.S.V; R.vv = (R.vv or 0) + F.S.V ^ 2; R.thr = math.max(R.thr or 0, F.thr()) end end
  if (M.phase == "ROLLOUT" or M.phase == "PARKED") and R.air and not R.td then R.td = along end
  if R.air and not R.down and SIM.onGround and M.phase ~= "TAKEOFF" and M.phase ~= "AIR" then R.down = true; R.sink = SIM.maxVsTd end
  if (M.phase == "PARKED" and el > 40 or SIM.crashed) and not R.stop and SIM.V < 0.3 and (st.leg == 1 or R.air or SIM.crashed or el > st.t2 + 60) then
    R.stop = along; R.off = math.abs(SIM.x * -dz + SIM.z * dx); R.ok = R.air and not SIM.crashed and R.stop > 0 and R.stop < L and R.off < 15 and SIM.maxVsTd < 2.5 and not R.ga
    if st.leg == 1 and R.ok and not st.dead then st.leg = 2; SIM.psi = 216; SIM.x, SIM.z = dx * (D + L - 100), dz * (D + L - 100); st.go, st.t2 = el + 4, el; F.cmd("dest A/22") else S.duration = el + 2 end end
  if st.go and el > st.go and M.phase == "PARKED" then st.go = nil; F.cmd("auto"); if M.phase ~= "TAKEOFF" then F.cmd("auto") end end
end
function S.report(F, SIM, P)
  local C, FR, o = F.CFG, F.api.FR, {}
  for i, R in ipairs(st.f) do local n = R.n or 0; local v = n > 0 and R.v / n or 0
    o[i] = ("leg %d %s: roll %.0f m, lift-off %.0f m/s, top %.0f m, cruise %.0f +-%.1f m/s thrust<=%.2f bank<=%.0f, touchdown %.0f stop %.0f off %.1f"):format(i, R.ok and "good" or "BAD", R.roll or -1, R.vLo or -1, R.top or -1, v, n > 0 and math.sqrt(math.max(R.vv / n - v * v, 0)) or 0, R.thr or 0, R.bank or 0, R.td or -1, R.stop or -1, R.off or -1) end
  local fl, w = 0, 0; for _, q in ipairs(SIM.prop or {}) do fl = math.max(fl, q.flick); w = math.max(w, q.n) end
  local good = st.f[1].ok and st.f[2].ok; if E("STOPS") then good = not st.f[1].air and not SIM.crashed and F.M.phase == "PARKED" and SIM.V < 0.5 end
  if E("DEAD") or E("PBAD") then good = not SIM.crashed and SIM.onGround and SIM.V < 1 and st.dead; fl = ("%d after the engine stopped: bank<=%.0f slip<=%.0f"):format(fl, st.minR or 0, st.beta or 0) end
  return ("%s\n%s\nEND PROP %s phase=%s sv=%.2f Vcrz=%.0f Vapp=%.0f ceiling=%.0f sink %.2f starts/stops %s writes %d crashed=%s | %s"):format(o[1], o[2], good and "GOOD" or "NOT GOOD", F.M.phase, FR.sv, C.Vcrz, C.Vapp, C.ceiling, SIM.maxVsTd, fl, w, tostring(SIM.crashed) .. (st.dead and (" noticed %s"):format(st.seen and ("%.2f s"):format(st.seen) or "never") or "") .. (st.dead and E("MAXN") and (st.seen or 99) > tonumber(E("MAXN")) + 0.001 and " TOO LATE" or "") .. (st.false_ and " FALSE ALARM" or "") .. (" missing<=%.2f/%.2f"):format(FR.prW and FR.prW.hi or 0, FR.prW and FR.prW.hs or 0), table.concat(st.log, " > "):sub(1, tonumber(E("LOGN") or 500)))
end
return S

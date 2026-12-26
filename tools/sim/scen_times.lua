-- Times on the screens are real time (TPS=10: an arrival in 5 minutes of the game is one in 10 minutes for the player). WANT = real seconds in a second of the game, for a steady server
local T = dofile("tools/sim/lib_taps.lua"); local chk = T.chk; local tap = T.tap
local S = { t0 = 1000, duration = 1800, events = {} }; local st, seen, real = 0, {}, nil
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -30000 0 -32400 63"); F.cmd("dest CITY/36") end }
local function shown() for _, l in ipairs(T.mc().dump()) do local m = l:match("(%d+) min") if m and not l:find("fuel") and not l:find("descent") and not l:find("next") then return tonumber(m), l end end end
local function step(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, FR = F.M, F.api.FR; local now = SIM.t + SIM.real
  if st == 0 and el > 90 then st = 1
    tap("MORE"); tap("EXTRAS"); T.shot("extras"); chk("real time by itself", T.has("REAL TIME")); tap("TIMES SHOWN"); chk("game time after a tap", T.has("GAME TIME") and FR.set.gt, T.toast()); chk("then as it is", FR.rt(100) == 100, FR.rt(100))
    tap("TIMES SHOWN"); chk("and back", T.has("REAL TIME") and not FR.set.gt, T.toast()); F.cmd("times"); chk("typed", tostring(M.msg):find("REAL TIME"), M.msg)
    local w = tonumber(os.getenv("WANT")); if w then chk("measured", math.abs(FR.rt(1) - w) < 0.02 * w, FR.rt(1)) end
    tap("FLY"); F.cmd("auto")
  elseif st == 1 and M.phase == "AIR" and el > 150 and (F.NAV.dtg or 0) > 3000 then
    for _, k in ipairs({ 24000, 12000 }) do if not seen[k] and (F.NAV.dtg or 1e9) < k then seen[k] = { now = now, eta = FR.rt(FR.timeTo(F.NAV.dtg)), n = shown(), l = select(2, shown()) }; T.shot("fly " .. k) end end
  elseif st == 1 and (M.phase == "ROLLOUT" or SIM.crashed) then st = 2; real = now
    for _, k in ipairs({ 24000, 12000 }) do local q = seen[k]; if not q then chk("seen " .. k, false) else local r = now - q.now
      chk(("%d m before: really %.0f s"):format(k, r), math.abs(q.eta - r) < 0.15 * r + 6, ("%.0f s"):format(q.eta)); chk("on the screen", q.n and math.abs(q.n * 60 - r) < 0.15 * r + 36, tostring(q.l)) end end
  elseif st == 2 and M.phase == "PARKED" and FR.last then st = 3; local L = FR.last; chk("logbook: real time too", L.rt and L.rt >= L.t * 0.97, tostring(L.rt) .. " of " .. tostring(L.t)); S.duration = el + 1 end
end
function S.every(...) if st < 0 then return end; local ok, e = xpcall(step, debug.traceback, ...); if not ok then st = -1; chk("no error", false, e) end end
function S.report(F, SIM) chk("came to the end", st == 3 and not SIM.crashed, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S

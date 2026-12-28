-- LAND HERE, THE SCREENS: takeoff by hand from open ground by taps, the button, the height of the ground with its four buttons, and down there
local W = dofile("tools/sim/walklib.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 500, events = {} }; local K = { w = 87, s = 83, r = 82 }; local st, t1 = 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat") end }
local function look(n) shot(n); W.look(T.mc(), n) end
local function step(F, SIM, el)
  local FR, M, s = F.api.FR, F.M, F.S; F.FUEL.hydOk = true; local k = SIM.keys
  if st == 0 and el > 4 then tap("MANUAL"); chk("says no runway", T.has("No runway")); chk("ready", FR.mn, T.toast()); k[K.r] = true; st = 1
  elseif st == 1 then k[K.s] = s.V > 50 and s.pitch < 6 or nil; if M.phase == "AIR" and s.ra > 50 then k[K.r], k[K.s] = nil, nil; k[K.w] = true; F.cmd("athr spd"); st = 2 end
  elseif st == 2 then k[K.w] = s.fpa > 0.5 or nil; if s.fpa < 1 then k[K.w] = nil; t1 = el; st = 3 end
  elseif st == 3 and el > t1 + 2 then look("before"); chk("offered", T.has("LAND HERE")); tap("LAND HERE"); chk("on", FR.lh and FR.lh.y == 63, FR.lh and FR.lh.y); look("land here"); chk("a guess", T.has("a guess"))
    tap("GROUND +10"); chk("+10", FR.lh.y == 73, FR.lh.y); tap("GROUND -1"); tap("GROUND -1"); tap("GROUND +1"); chk("72", FR.lh.y == 72, FR.lh.y); chk("by him", T.has("set by you")); tap("GROUND -10"); tap("GROUND +1"); chk("63 again", FR.lh.y == 63, FR.lh.y); look("set")
    tap("NOT HERE"); chk("off", not FR.lh, T.toast()); tap("LAND HERE"); chk("on again", FR.lh); F.cmd("landhere y 63"); chk("typed", FR.lh.src == "you"); st = 4; t1 = el
  elseif st == 4 then local w = s.ra > 14 and -3.5 or -0.8; k[K.w] = (M.fpaT or 0) > w + 0.3 or nil; k[K.s] = (M.fpaT or 0) < w - 0.3 or nil; if s.ra < 25 and not S.b then S.b = true; look("low") end
    if SIM.onGround then k[K.w], k[K.s] = nil, nil; st = 5 end
  elseif st == 5 and M.phase ~= "PARKED" then t1 = el
  elseif st == 5 and el > t1 + 1.5 then chk("down softly", not SIM.crashed and (FR.mlSink or 9) < 3, FR.mlSink); chk("over", not FR.lh); look("landed"); S.duration = el; st = 6 end
end
function S.every(F, SIM, P, el) if not F or st == 11 then return end; local ok, e = xpcall(function() step(F, SIM, el) end, debug.traceback); if not ok then chk("no error", false, e); st = 11; S.duration = el end end
function S.report(F, SIM) if st < 6 then chk("came to the end", false, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)) end; return T.report(F, SIM) end
return S

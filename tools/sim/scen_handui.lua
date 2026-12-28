-- FLYING BY HAND, THE SCREENS: taxi page, takeoff by hand, the page while flying, MANUAL FLIGHT with its switches, AP ON, the page before a runway, GO AROUND. All with taps and held keys
local W = dofile("tools/sim/walklib.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 900, events = {} }; local K = { w = 87, s = 83, a = 65, d = 68, r = 82, f = 70 }; local st, t1 = 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -26000 0 -29000 63") end }
local function look(n) shot(n); W.look(T.mc(), n) end
local function step(F, SIM, el)
  local FR, M, s = F.api.FR, F.M, F.S; F.FUEL.hydOk = true; local k = SIM.keys
  if st == 0 and el > 4 then for i in pairs(F.AIRPORTS) do if i:find("^CITY/36") then F.cmd("dest " .. i) end end
    look("ready"); tap("MANUAL"); chk("switch on", FR.mn and T.has("MANUAL ON"), T.toast()); look("manual parked"); chk("still parked", M.phase == "PARKED"); tap("MANUAL ON"); chk("switch off", not FR.mn and T.has("TAKE OFF"), T.toast())
    k[K.r] = true; k[K.s] = true; st = 1; t1 = el
  elseif st == 1 and el > t1 + 7 then chk("switch off: the keys do nothing", s.V < 0.5 and M.phase == "PARKED", s.V); k[K.r], k[K.s] = nil, nil; st = 2; t1 = el
  elseif st == 2 and el > t1 + 4 then tap("MORE"); tap("TAXI"); look("taxi page"); tap("MANUAL"); chk("on from the taxi page", FR.mn and T.has("steer"), T.toast()); k[K.r] = true; st = 3
  elseif st == 3 then if s.V > 60 and not S.a then S.a = true; look("rolling") end; k[K.s] = s.V > 55 and s.pitch < 5 or nil; if M.phase == "AIR" and s.ra > 30 then k[K.r], k[K.s] = nil, nil; k[K.w] = true; F.cmd("athr spd"); st = 4 end
  elseif st == 4 then k[K.w] = (M.fpaT or 0) > 1 or nil; if s.ra > 60 and not k[K.w] then k[K.d] = true; t1 = el; st = 5 end
  elseif st == 5 and el > t1 + 3 then k[K.d] = nil; chk("by hand", FR.mlOn()); look("hand page"); chk("bank shown", T.has("max")); chk("protections on", T.has("Protections on"))
    tap("PROTECTIONS"); look("manual flight"); tap("PROTECT BANK"); chk("asks first 2", T.toast():find("TAP AGAIN"), T.toast()); chk("still on", FR.mp("bank")); tap("PROTECT BANK"); chk("bank off", not FR.mp("bank") and FR.mp("nose"), T.toast())
    tap("PROTECT SOFT LANDING"); tap("PROTECT SOFT LANDING"); look("two off"); tap("BACK"); look("hand page red"); chk("red line", T.has("OFF: BANK, SOFT")); chk("no limit", T.has("no limit"))
    tap("2 OFF"); tap("PROTECT BANK"); chk("on with one tap", FR.mp("bank")); chk("pull up is off", not FR.mp("gnd") and T.has("ONLY WARNS")); tap("PROTECT PULL UP"); chk("pull up on", FR.mp("gnd"), T.toast()); tap("NORMAL"); chk("normal again", #FR.mlOff() == 0 and not FR.mp("gnd")); tap("BACK")
    tap("OWN THRUST"); chk("thrust by hand", M.athr == "OFF"); look("own thrust"); tap("AUTOTHRUST"); chk("autothrust", M.athr == "SPD"); S.b = { s.fpa, s.roll }
    tap("MANUAL ON"); chk("switch went off", T.has("DIVERT"), T.toast()); chk("autopilot", M.ap and M.auto and M.lat == "LNAV", M.lat); look("autopilot"); st = 6
  elseif st == 6 then if M.phase == "APPROACH" and F.NAV.distThr and F.NAV.distThr < 2200 then k[K.w] = true; t1 = el; st = 7 end
  elseif st == 7 and el > t1 + 1 then k[K.w] = nil; chk("taken over", FR.mlOn(), M.phase); st = 8; t1 = el
  elseif st == 8 and el > t1 + 2 then look("before the runway"); chk("runway shown", T.has("Runway in")); chk("line shown", T.has("on the line")); SIM.x = SIM.x + 60; SIM.y = SIM.y + 45; st = 9; t1 = el
  elseif st == 9 and el > t1 + 2 then look("beside the line"); chk("says left", T.has("right: go left")); chk("says high", T.has("too high")); tap("GO AROUND"); chk("asks", M.lat == "MAN"); tap("TAP AGAIN"); chk("goes round by itself", M.ap and M.auto and M.lat == "LNAV", M.msg); look("go around"); st = 10; t1 = el
    F.cmd("protect bank off"); chk("typed off", not FR.mp("bank"), M.msg); F.cmd("protect all on"); chk("typed on", FR.mp("bank"), M.msg); F.cmd("protect"); chk("typed ask", tostring(M.msg):find("6 OF 6"), M.msg)
    tap("MORE"); tap("EXTRAS"); tap("OVERRIDE"); look("override page"); tap("MANUAL FLIGHT"); chk("page from override", T.has("You fly. It stops you")); tap("BACK"); chk("back to override", T.has("SAFE = normal"))
  elseif st == 10 and el > t1 + 20 then chk("climbs away", s.ra > 40 and not SIM.crashed, s.ra); S.duration = el end
end
function S.every(F, SIM, P, el) if not F or st == 11 then return end; local ok, e = xpcall(function() step(F, SIM, el) end, debug.traceback); if not ok then chk("no error", false, e); st = 11; S.duration = el end end
function S.report(F, SIM) if st < 10 then chk("came to the end", false, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)) end; return T.report(F, SIM) end
return S

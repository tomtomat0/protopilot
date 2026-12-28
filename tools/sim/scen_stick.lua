-- JOYSTICK: set up by tilting, taking over with it, letting go, a touch, AP ON with the stick still tilted, the relay gone in flight, half tilt = half bank
local J = dofile("tools/sim/lib_stick.lua"); J.fit(); local W = dofile("tools/sim/walklib.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot
local S = { t0 = 1000, duration = 400, events = {} }; local st, t1, n = 0, 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -40000 0 -43000 63") end }
local function look(q) shot(q); W.look(T.mc(), q) end
local function sig(l, r, u, d) J.sig.l, J.sig.r, J.sig.u, J.sig.d = l, r, u, d end
local function step(F, SIM, el)
  local FR, M, s = F.api.FR, F.M, F.S; F.FUEL.hydOk = true; local w = el - t1; local function nx() st = st + 1; t1 = el end
  if st == 0 and el > 4 then tap("MORE"); tap("EXTRAS"); tap("OVERRIDE"); tap("MANUAL FLIGHT"); chk("none yet", T.has("JOYSTICK: NONE")); tap("JOYSTICK"); look("no joystick"); sig(1, 0, 0, 0); tap("SET UP"); look("asks left"); nx()
  elseif st == 1 and w > 2 then chk("waits", FR.jyL and FR.jyL.i == 1); sig(14, 0, 0, 0); nx()
  elseif st == 2 and w > 1 then chk("left found", FR.jyL and FR.jyL.i == 2, T.mc() and M.msg); look("let go"); sig(0, 0, 0, 0); nx()
  elseif st == 3 and w > 1 then sig(15, 0, 0, 0); nx()
  elseif st == 4 and w > 1 then chk("same one refused", FR.jyL and FR.jyL.i == 2 and tostring(M.msg):find("LEFT ALREADY"), M.msg); sig(0, 0, 0, 0); nx()
  elseif st == 5 and w > 1 then sig(0, 15, 0, 0); nx()
  elseif st == 6 and w > 1 then sig(0, 0, 0, 0); nx()
  elseif st == 7 and w > 1 then sig(0, 0, 15, 0); nx()
  elseif st == 8 and w > 1 then sig(0, 0, 0, 0); nx()
  elseif st == 9 and w > 1 then sig(0, 0, 0, 15); nx()
  elseif st == 10 and w > 1 then local q = FR.set.jy or {}; chk("all four", q.l == J.map.l and q.r == J.map.r and q.u == J.map.u and q.d == J.map.d, tostring(q.l) .. tostring(q.d)); sig(0, 7, 0, 0); nx()
  elseif st == 11 and w > 1 then look("joystick page"); sig(0, 0, 0, 0); chk("ready", FR.jy and tostring(M.msg):find("READY"), M.msg); for i in pairs(F.AIRPORTS) do if i:find("^CITY/36") then F.cmd("dest " .. i) end end; F.cmd("to"); F.cmd("to"); nx()
  elseif st == 12 and M.phase == "AIR" and s.ra > 75 then sig(0, 4, 0, 0); nx()
  elseif st == 13 and w > 3 then chk("a touch does nothing", M.ap, M.msg); sig(0, 15, 0, 0); nx()
  elseif st == 14 and w > 9 then chk("takes over", FR.mlOn(), M.msg); chk("banks right", s.roll > 20, s.roll); tap("FLY"); look("by stick"); S.full = s.roll; sig(0, 0, 0, 0); nx()
  elseif st == 15 and w > 4 then chk("lets go: holds the limit bank", math.abs(s.roll) <= FR.ml.B0 + 3, s.roll); sig(15, 0, 0, 0); nx()
  elseif st == 16 and (s.roll < 0 or w > 25) then sig(0, 0, 0, 0); chk("banks left", s.roll < 1, s.roll); nx()
  elseif st == 17 and w > 2 then S.r0 = s.roll; S.f0 = M.fpaT; sig(0, 0, 8, 0); nx()
  elseif st == 18 and w > 1.5 then chk("back: nose up", M.fpaT > S.f0 + 0.5, S.f0 .. " " .. M.fpaT); sig(0, 0, 0, 0); nx()
  elseif st == 19 and w > 1 then sig(0, 15, 0, 0); tap("MANUAL ON"); chk("given back", M.ap, M.msg); nx()
  elseif st == 20 and w > 4 then chk("still tilted: does not count", M.ap, M.msg); sig(0, 0, 0, 0); nx()
  elseif st == 21 and w > 1 then sig(12, 0, 0, 0); nx()
  elseif st == 22 and w > 2 then chk("tilted anew: takes over", FR.mlOn(), M.msg); J.gone = true; nx()
  elseif st == 23 and w > 1 then tap("FLY"); chk("lost: says so", tostring(M.msg):find("JOYSTICK LOST"), M.msg); S.b = s.roll; T.mc().dump(); tap("PROTECTIONS"); chk("red on the page", T.has("JOYSTICK: LOST")); tap("JOYSTICK"); look("lost"); nx()
  elseif st == 24 and w > 4 then chk("flies on as it is", s.ra > 50 and not SIM.crashed and math.abs(s.roll) < 50, s.roll); J.gone = nil; nx()
  elseif st == 25 and w > 2 then chk("back, but tilted: waits for the middle", FR.jy and FR.jyC, M.msg); sig(0, 0, 0, 0); nx()
  elseif st == 26 and w > 1 then chk("counts again", not FR.jyC, M.msg); tap("FORGET"); tap("TAP AGAIN"); chk("forgotten", FR.set.jy == nil, M.msg); nx(); S.duration = el end
end
function S.every(F, SIM, P, el) if not F or st == 99 then return end; local ok, e = xpcall(function() step(F, SIM, el) end, debug.traceback); if not ok then chk("no error", false, e); st = 99; S.duration = el end end
function S.report(F, SIM) if st < 27 then chk("came to the end", false, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)) end; return T.report(F, SIM) end
return S

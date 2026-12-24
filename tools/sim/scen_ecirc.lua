-- the circle page: circle here -> left, longer, higher, one more round; then a stop with its own circle (left, 1 round)
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot, has = T.tap, T.click, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 2500, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.psi = 0; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.cmd("rwy ends FAR 3000 -46000 3000 -48000 63"); F.cmd("wp add C 2000 -24000"); F.cmd("dest FAR/36"); T.mc().setEasy(true); F.cmd("land flat")
  tap("FPLN"); click(4, 4); tap("HOLD THERE: NO"); shot("stop with circle"); tap("HOLD PATTERN"); tap("LEFT"); click(24, 9); shot("circle at a stop")
  local h = F.PLAN.wps[1].hold; chk("stop circles left, 1 round", h.turn == "L" and h.laps == 1); tap("MID"); chk("size at the stop", F.PLAN.wps[1].hold.legT == 60); tap("SMALL"); tap("BACK"); tap("BACK"); tap("FLY") end }
local st, acc, hp = 0, 0
local function turned(F) local d = (F.S.hdg - (hp or F.S.hdg) + 180) % 360 - 180; hp = F.S.hdg; acc = acc + d end
function S.every(F, SIM, P, el)
  local M = F.M; F.FUEL.hydOk = true; turned(F)
  if M.phase == "PARKED" and st == 0 and el > 12 and el > (S.go or 0) then S.go = el + 3; F.cmd("auto") end
  if st == 0 and M.phase == "AIR" and M.lat == "LNAV" and el > 50 and math.abs(F.S.vs) < 0.5 and SIM.y > 105 then st = 1; tap("HOLD HERE") end
  if st == 1 and M.hold then st = 2; shot("circling"); tap("HOLD PATTERN"); shot("circle page"); acc = 0; S.lap = M.hold.lap; S.t = el; tap("LEFT"); chk("says when", T.toast():find("NEXT ROUND"), T.toast()) end
  if st == 2 and el > S.t + 40 and not S.r then S.r = true; chk("first round still to the right", acc > 60, math.floor(acc)) end
  if st == 2 and M.hold and M.hold.lap > S.lap then st = 3; acc = 0; S.t = el; S.h = SIM.y; click(24, 12); click(24, 12); shot("changed") end
  if st == 3 and el > S.t + 45 then st = 4; chk("now to the left", acc < -90, math.floor(acc)); chk("20 m higher", math.abs(SIM.y - S.h - 20) < 6, SIM.y - S.h); tap("MID"); chk("longer", F.ROUTE()[select(2, F.ROUTE())].hold.legT == 60); click(24, 9); S.t = el; chk("one more round", has("then it flies on")) end
  if st == 4 and not M.hold then st = 5; chk("left by itself after one round", el - S.t < 400, math.floor(el - S.t)); chk("page closed", not has("THIS HOLD")); acc = 0 end
  if st == 5 and M.hold then st = 6; chk("circles at C", math.sqrt((SIM.x - 2000) ^ 2 + (SIM.z + 24000) ^ 2) < 1500); acc = 0; S.t = el; S.d = 0 end
  if st == 6 and M.hold then S.d = math.max(S.d, math.sqrt((SIM.x - 2000) ^ 2 + (SIM.z + 24000) ^ 2)) end
  if st == 6 and not M.hold then st = 7; chk("one left round at the stop", acc < -250 and acc > -480, math.floor(acc) .. " deg, " .. math.floor(S.d) .. " m away at most") end
  if st == 7 and M.phase == "PARKED" then st = 8; chk("landed", tostring(M.msg):find("ARRIVED FAR"), M.msg); S.duration = el + 1 end
end
function S.report(F, SIM) chk("finished", st == 8, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); return T.report(F, SIM) end
return S

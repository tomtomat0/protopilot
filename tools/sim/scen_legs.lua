-- three landings in one trip, by taps only. The first stop: WAIT, the second: GO NOW, then the card
local L = dofile("tools/sim/lib_legs.lua"); local T = L.T
local S = { t0 = 1000, duration = 3000, events = {}, init = L.init }
S.events[1] = { t = 0.5, fn = function(F) L.world(F); L.setup(F)
  T.tap("FPLN"); T.tap("SAVE F-PLN"); T.chk("trip saved with both", #((F.ROUTES["TEST 1"] or {}).legs or {}) == 2); T.tap("FURTHER LANDINGS"); T.tap("X"); T.chk("one removed", #F.api.FR.legs() == 1, F.api.FR.legs()[1])
  T.tap("MORE"); T.tap("SAVED F-PLANS (1)"); T.shot("saved trips"); T.click(5, 5); T.chk("loaded with both", #F.api.FR.legs() == 2, T.toast()); T.tap("FLY") end }
local st = 0
function S.every(F, SIM, P, el)
  F.FUEL.hydOk = true; L.tick(F, SIM, el); local M, lg = F.M, F.api.FR.lg
  if st == 0 and el > 12 then st = 1; L.go(); T.chk("takeoff by two taps", M.phase == "TAKEOFF", M.msg) end
  if st == 1 and M.phase == "AIR" and el > 60 and M.lat == "LNAV" then st = 2; T.shot("in flight") end
  if st == 2 and lg and lg.left and not lg.new then st = 3; S.w = el; T.shot("waiting at TEST"); T.chk("next is HOME", F.PLAN.dest:find("HOME"), F.PLAN.dest); T.tap("FPLN"); T.shot("route while waiting"); T.tap("FLY"); T.tap("WAIT 1 MIN MORE") end
  if st == 3 and el > S.w + 33 and not S.p then S.p = true; T.chk("still there after 33 s", M.phase == "PARKED"); T.shot("one minute more") end
  if st == 3 and M.phase == "TAKEOFF" then st = 4; T.chk("goes by itself after about 90 s", math.abs(el - S.w - 90) < 6, math.floor(el - S.w)); T.shot("taking off") end
  if st == 4 and lg and lg.left and not lg.new then st = 5; S.w = el; T.shot("waiting at HOME"); T.chk("next is FAR", F.PLAN.dest:find("FAR"), F.PLAN.dest) end
  if (st == 3 or st == 5) and F.api.FR.st.s == "OK" and S.okW ~= S.w then S.okW = S.w; T.chk("plane checked after s", true, ("%.0f"):format(el - S.w)) end
  if st == 5 and el > S.w + 5 and not S.early then S.early = true; T.tap("GO NOW"); T.tap("TAP AGAIN"); T.chk("GO NOW waits for the check", M.phase == "PARKED", T.toast()) end
  if st == 5 and F.api.FR.st.s == "OK" and el > S.w + 12 then st = 6; T.tap("GO NOW"); T.chk("one tap does nothing", M.phase == "PARKED"); T.tap("TAP AGAIN"); T.chk("two taps go", M.phase == "TAKEOFF", M.msg) end
  if st == 6 and M.phase == "PARKED" and el > S.w + 60 then st = 7; S.w = el; T.shot("arrived at FAR") end
  if st == 7 and el > S.w + 200 then st = 8; T.chk("stays at the last place", M.phase == "PARKED" and #L.take == 3, table.concat(L.take, ", ")); T.chk("nothing left", not F.PLAN.legs and not lg); S.duration = el + 1 end
end
function S.report(F, SIM) T.chk("finished", st == 8, st .. " " .. F.M.phase .. " " .. tostring(F.M.msg)); T.chk("soft", SIM.maxVsTd < 3, SIM.maxVsTd); return T.report(F, SIM) end
return S

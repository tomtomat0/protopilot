-- One ridge across the way in to A/22 (WALL): the Easy screen warns, offers the other end, one tap takes it, and it lands there
local S = dofile("tools/sim/scen_pmtn.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk = T.tap, T.chk; local W = dofile("tools/sim/walklib.lua"); local ev, rp = S.every, S.report; local st, t = 0, 0
function S.every(F, SIM, P, el)
  if not F then return end
  if S.stage() == 2 and st < 4 then F.FUEL.hydOk = true; T.mc().dump()
    if st == 0 then st, t = 1, el; T.mc().setEasy(true); F.api.FR.last = nil; F.cmd("dest A/22"); if not F.api.FR.terr.kind then F.api.FR.terr.kind = "map" end
    elseif st == 1 and el > t + 3 then st, t = 2, el; T.shot("ready"); tap("\16 TAKE OFF")
    elseif st == 2 and el > t + 1 then if T.has("TAP AGAIN") then tap("TAP AGAIN") end; st, t = 3, el; T.shot("warned"); W.look(T.mc(), "warned"); chk("warns", T.has("PEAKS IN THE WAY"), tostring(F.M.msg)); chk("names the other end", T.has("land on 04"), F.api.FR.hmOpp)
      tap("OTHER END"); chk("one tap changes it", F.PLAN.dest == "A/04", F.PLAN.dest); T.mc().dump(); T.shot("changed"); chk("no warning now", not T.has("PEAKS IN THE WAY"), "still there")
    elseif st == 3 and el > t + 12 then st = 4; tap("\16 TAKE OFF"); tap("TAP AGAIN"); chk("takes off", F.M.phase == "TAKEOFF", F.M.msg) end
    return end
  ev(F, SIM, P, el)
end
function S.report(F, SIM) chk("landed there", rp(F, SIM):find("ARRIVED A/04") ~= nil, rp(F, SIM)); chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 300)); return T.report(F, SIM) end
return S

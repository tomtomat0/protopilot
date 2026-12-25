-- the recording of the flights: switched off on the LOGBOOK page nothing is written in a whole takeoff and climb; on again it is; DELETE needs two taps; the switch is saved
local S = dofile(os.getenv("SIMDIR") .. "/scen_mission.lua"); local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
S.duration = 135; local ev0, st = S.every, 0
function S.every(F, SIM, P, el)
  local FR = F.api.FR; local function n() return #(SIM.disk["/log.csv"] or "") + #(SIM.disk["/log.old"] or "") end
  local function page() T.mc().ezReset(); tap("MORE"); tap("LOGBOOK") end
  if el - (S.lt or -1) >= 0.1 then S.lt = el; FR.logLine() end      -- (the program's main loop does that, and it does not run here)
  if st == 0 and el > 1 then st = 1; T.mc().setEasy(true); page(); SIM.disk["/log.csv"] = ("x"):rep(4200); shot("on"); chk("is on by itself", has("RECORD ON") and has("DELETE 5 KB")); tap("DELETE 5 KB"); chk("asks", T.toast():find("TAP AGAIN") and n() > 4000, T.toast())
    tap("TAP AGAIN"); chk("deleted", n() < 100, n()); tap("RECORD ON"); shot("off"); chk("off", has("RECORD OFF") and has("aren't recorded") and FR.set.noLog, T.toast()); FR.logClear(); shot("off, empty"); chk("nothing to delete", not has("DELETE")); chk("saved", (SIM.disk["/apset.txt"] or ""):find("noLog")); T.mc().ezReset() end
  if st == 1 and el > 90 then st = 2; chk("flying", F.M.phase == "AIR", F.M.phase); chk("nothing written", n() == 0, n()); chk("not called full", not FR.stor(), FR.stor()); page(); tap("RECORD OFF"); chk("on again", has("RECORD ON") and not FR.set.noLog, T.toast()); T.mc().ezReset() end
  if st == 2 and el > 110 then st = 3; chk("written", n() > 1000, n()); F.cmd("flightlog"); chk("says how much", tostring(F.M.msg):find("FLIGHT LOG ON, %d+ KB"), F.M.msg); F.cmd("flightlog off"); F.cmd("flightlog delete"); chk("command", n() == 0 and F.M.msg == "RECORDED FLIGHTS DELETED", F.M.msg) end
  if st == 3 and el > 130 then st = 4; chk("stays empty", n() == 0, n()) end
  ev0(F, SIM, P, el)
end
function S.report(F, SIM) chk("finished", st == 4, st); return T.report(F, SIM) end
return S

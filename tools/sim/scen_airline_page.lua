-- the page AIRLINE with real taps: a line is built, ordered, set, started; + 1 MIN, GO NOW, pause and stop in the air, start in the air, the end after the rounds and CONTINUE
local L = dofile("tools/sim/scen_airline_lib.lua"); local T = L.T; local S = { t0 = 1000, duration = 3600, events = {} }; local st, F, air = 0, nil, nil
function S.init(SIM, P) L.init(SIM, P) end
local function stops() local s = {}; for _, x in ipairs(L.file().stops) do s[#s + 1] = x.a end; return table.concat(s, " ") end
local function shot(h) if os.getenv("SHOT") then T.shot(h) end; for i, r in ipairs(T.rows()) do if i > 2 and #r > 0 and r:find("nil", 1, true) then L.chk("no nil on the page " .. h, false, r) end end end
S.events[1] = { t = 1, fn = function(f) F = f; L.world(f); L.page(); shot("empty")
  L.chk("START refused without stops", T.tap("START") and not L.run(), T.toast())
  for _, a in ipairs({ "HOME", "FAR", "TEST" }) do T.tap("+ ADD STOP"); shot("add"); T.tap(a) end; L.chk("three added", stops() == "HOME FAR TEST", stops())
  T.click(21, 6); L.chk("TEST moved up", stops() == "HOME TEST FAR", stops()); shot("list")
  T.tap("+ ADD STOP"); T.tap("TEST"); L.chk("four", stops() == "HOME TEST FAR TEST", stops()); T.click(24, 7); L.chk("one deleted", stops() == "HOME TEST FAR", stops())
  T.click(24, 14); T.click(24, 14); L.chk("2 rounds", L.file().rep == 2, L.file().rep); T.click(11, 14); L.chk("once", L.file().rep == 1, L.file().rep)
  T.tap("DOOR SIGNAL: OFF"); shot("door"); T.click(24, 5); T.click(24, 5); T.tap("PULSE"); L.chk("door signal right, pulse", L.file().out == "right" and L.file().pulse, tostring(L.file().out)); T.tap("STEADY"); L.chk("steady", not L.file().pulse); T.tap("BACK")
  T.tap("STOP 1"); shot("time"); T.click(24, 7); L.chk("2 min", L.file().stops[1].s == 120, L.file().stops[1].s); T.click(11, 7); T.click(11, 7); T.click(11, 7); L.chk("30 s is the least", L.file().stops[1].s == 30, L.file().stops[1].s)
  for _ = 1, 14 do T.click(24, 7) end; L.chk("60 min is the most", L.file().stops[1].s == 3600, L.file().stops[1].s); for _ = 1, 14 do T.click(11, 7) end; T.tap("BACK")
  T.tap("STOP 2"); T.tap("SIGNAL"); shot("signal"); local a = L.file().stops[2]; L.chk("waits for a signal, not on the door side", a.w == "r" and a.side and a.side ~= "right", a.side)
  local seen = {}; for _ = 1, 5 do T.click(24, 7); seen[L.file().stops[2].side] = true end; local n = 0; for _ in pairs(seen) do n = n + 1 end; L.chk("5 sides to choose, never the door side", n == 5 and not seen.right, n)
  T.tap("GO TAP"); shot("go"); L.chk("waits for GO", L.file().stops[2].w == "go")
  local side; for _, b in ipairs(T.mc().easyButtons()) do if b:find(" SIDE") then side = side or b end end; T.tap(side); L.chk("turn: first tap only asks", not L.file().stops[2].turn, T.toast()); T.tap(side); L.chk("turn side set", L.file().stops[2].turn, L.file().stops[2].turn); shot("turn"); T.tap("STAY"); L.chk("STAY again", not L.file().stops[2].turn); T.tap("BACK")
  T.tap("START"); L.chk("START: first tap only asks", not L.run(), T.toast()); T.tap("START"); L.chk("started", L.run() and L.run().st == "stop"); shot("runs") end }
function S.every(f, SIM, P, el)
  if not f then return end; F = f; L.tick(f, SIM, el); local r, M = L.run() or {}, f.M; local go = #L.to
  if st == 0 and el > 10 then st = 1; local d = r.due; T.tap("+ 1 MIN"); L.chk("+ 1 MIN", math.abs(L.run().due - d - 60) < 0.1); shot("one more") end
  if st == 1 and el > 60 then st = 2; L.chk("not gone before the new time", go == 0); T.tap("GO NOW"); L.chk("GO NOW", L.run().go, T.toast()) end
  if st == 2 and go == 1 then st = 3; L.chk("left 10 s after GO NOW", el < 74, el) end
  if st == 3 and M.phase == "AIR" and el > 130 then st = 4; shot("flies"); T.tap("PAUSE AFTER THIS LANDING"); L.chk("pause asked", L.run().pz); shot("stays") end
  if st == 4 and #L.ld == 1 and el > L.ld[1].t + 8 then st = 5; L.chk("paused after the landing", r.st == "wait" and L.ld[1].at == "TEST", r.why); shot("paused"); T.tap("CONTINUE"); L.chk("goes on", L.run().st == "stop"); air = el end
  if st == 5 and el > air + 60 then st = 6; shot("waits GO"); L.chk("waits for the GO tap", go == 1 and T.has("WAITS FOR YOUR GO")); T.tap("GO NOW") end
  if st == 6 and go == 2 and M.phase == "AIR" and el > L.to[2].t + 60 then st = 7; T.tap("STOP NOW"); L.chk("STOP NOW: first tap only asks", L.run()); T.tap("STOP NOW"); L.chk("stopped in the air", not L.run(), T.toast()); L.chk("still flies to FAR", M.auto and f.PLAN.dest:find("^FAR")); shot("stopped"); T.tap("START"); T.tap("START"); L.chk("started in the air", L.run() and L.run().st == "fly" and L.run().to == 3) end
  if st == 7 and #L.ld == 2 and el > L.ld[2].t + 8 then st = 8; L.chk("waits at FAR as a stop", r.st == "stop" and r.at == 3, r.why) end
  if st == 8 and r.st == "stop" and r.at == 2 and not r.go and el > L.ld[#L.ld].t + 60 then T.tap("GO NOW") end
  if st == 8 and r.st == "end" then st = 9; air = el; shot("end"); L.chk("ended after one round", r.r == 1 and L.ld[#L.ld].at == "FAR", r.r .. " at " .. tostring(L.ld[#L.ld].at)) ; T.tap("CONTINUE"); L.chk("CONTINUE after the end", L.run().st == "stop"); S.duration = el + 60 end
end
function S.report(f, SIM) L.chk("all steps done", st == 9, st); return L.report(f, SIM) end
return S

-- ground heights: not written by themselves, only with SAVE ON; off again deletes the file; the plane knows them in memory either way
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot, has = T.tap, T.chk, T.shot, T.has
local S = { t0 = 1000, duration = 12, events = {} }; local st = 0
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
function S.every(F, SIM, P, el)
  if st > 0 or el < 4 then return end; st = 1; local FR, D = F.api.FR, SIM.disk; local function f() return D["/ground.txt"] end
  T.mc().setEasy(true); FR.mapPut(500, 500, 90); FR.mapSave(); chk("off by itself: no file", not f() and not D["/ground.txt.tmp"]); chk("but known", FR.mapAt(500, 500) == 90)
  tap("MORE"); tap("EXTRAS"); shot("extras"); chk("page says off", has("SAVE OFF")); tap("SAVE OFF"); shot("extras on"); chk("on", has("SAVE ON") and FR.set.ground, T.toast()); chk("written at once", (f() or ""):find("3,3=90", 1, true), f())
  chk("the setting is saved", (D["/apset.txt"] or ""):find("ground")); FR.mapPut(900, 900, 120); FR.mapSave(); chk("new ones too", (f() or ""):find("7,7=120", 1, true), f())
  FR.map, FR.mapN = {}, 0; FR.mapLoad(); chk("read after a restart", FR.mapAt(900, 900) == 120)
  tap("SAVE ON"); chk("off: file gone", not f() and not FR.set.ground, T.toast()); chk("off: still known", FR.mapAt(900, 900) == 120); FR.mapPut(1300, 1300, 80); FR.mapSave(); chk("off: not written", not f())
  F.cmd("ground on"); chk("command on", f() ~= nil and F.M.msg == "GROUND HEIGHTS ARE SAVED", F.M.msg); F.cmd("ground clear"); chk("forgotten", not f() and next(FR.map) == nil, F.M.msg); F.cmd("ground off"); chk("command off", not FR.set.ground, F.M.msg)
end
function S.report(F, SIM) chk("finished", st == 1, st); return T.report(F, SIM) end
return S

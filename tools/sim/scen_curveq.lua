-- curved final by taps: a hill too high for the straight way, BEST WAY IN, then the map, the approach page, flying it
dofile("tools/sim/lib_air.lua")
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot; local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 1600, events = {} }; local st, mo = 0, 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends LAKE 3000 -14000 3000 -15000 63") end }
local function key(s) for c in s:gmatch(".") do T.mc().type(c) end end
local function top(x, y, z) key(x); T.mc().key("ENTER"); key(y); T.mc().key("ENTER"); key(z); tap("SAVE THE TOP") end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, A = F.M, F.AIRPORTS; T.mc().dump(); local FR = F.api.FR; local r = A["LAKE/36"]
  if st == 0 and el > 3 then st = 1
    if os.getenv("CURVE") then F.cmd("air use SERVER") end; F.cmd("land hills"); F.cmd("dest LAKE/36"); F.cmd("crz 180"); tap("\16 TAKE OFF")
    top("3000", "110", "-12000"); chk("first top", r.tops and #r.tops == 1, T.toast()); shot("first top"); top("3000", "560", "-10700"); shot("too high"); chk("too high straight", T.has("BEST WAY IN?"), T.toast())
    chk("a curve solves it", FR.cvBest("LAKE/36") ~= nil); tap("BEST WAY"); shot("best way"); W.look(T.mc(), "best"); local a = F.api.APP(r); chk("curved now", a.cv ~= nil and not a.obsBad and not a.tooShort, tostring(a.cv) .. " " .. T.toast()); chk("the tops are still known", r.tops and #r.tops == 2)
    tap("NO MORE HILLS"); chk("the near top still counts", r.app and (r.app.obsH or 0) >= 47, r.app and r.app.obsH); shot("after"); chk("curve stays", F.api.APP(r).cv ~= nil); chk("known now", not FR.unk("LAKE/36"))
    S.app = 1; tap("MAP"); shot("map"); W.look(T.mc(), "map"); tap("FLY"); F.cmd("auto") end
  if st == 1 and el > 6 then st = 2; if M.phase == "PARKED" then F.cmd("auto") end end
  if st == 2 and M.phase == "APPROACH" then local a = FR.cvNow(r); local d, o = FR.fin(r, a); if a.vr and d < a.cvD then mo = math.max(mo, math.abs(o)); if not S.sh then S.sh = true; tap("MAP"); shot("map in the bend"); W.look(T.mc(), "bend"); tap("FLY"); shot("fly in the bend") end end end
  if st == 2 and M.phase == "PARKED" and el > 100 then st = 3; chk("lands", (SIM.z + 14000) < 0 and math.abs(SIM.x - 3000) < 6, SIM.z); chk("stays on the bend", mo > 0 and mo < 90, mo); S.duration = el + 2 end
end
function S.report(F, SIM) chk("finished", st == 3, st); chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 300)); return T.report(F, SIM) end
return S

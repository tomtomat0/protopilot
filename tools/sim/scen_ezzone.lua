-- no-fly zones set by taps only: a circle, an area with corners, height, changed, switched off, deleted, typed; then what the FLY page says
local T = dofile("tools/sim/lib_taps.lua"); local tap, click, chk, shot = T.tap, T.click, T.chk, T.shot; local has = T.has
local S = { t0 = 1000, duration = 40, events = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st, nxt = 0, 0
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends LAKE 9000 -9000 9000 -11000 63"); F.cmd("dest LAKE/36") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local FR = F.api.FR; if el >= nxt then nxt = el + 1; T.mc().dump() end
  if st == 0 and el > 3 then st = 1; tap("MAP"); shot("map"); click(20, 6); shot("spot"); chk("button", has("NO-FLY ZONE")); tap("NO-FLY ZONE"); shot("new circle"); chk("bar", has("SMALLER") and has("CORNERS"))
    tap("BIGGER"); tap("BIGGER"); click(24, 9); chk("moved", T.toast():find("CENTRE"), T.toast()); tap("HEIGHT"); chk("height", T.toast():find("Y 113"), T.toast()); shot("circle"); tap("SAVE"); chk("saved", #FR.nfL == 1 and FR.nfL[1].top == 113 and FR.nfL[1].r, T.toast()); shot("saved") end
  if st == 1 and el > 6 then st = 2; click(10, 5); tap("NO-FLY ZONE"); tap("CORNERS"); for _, p in ipairs({ { 6, 5 }, { 18, 6 }, { 16, 11 }, { 7, 10 } }) do click(p[1], p[2]) end; shot("corners"); tap("UNDO"); chk("undo", T.toast():find("3 CORNERS"), T.toast()); click(9, 12); tap("SAVE"); chk("two zones", #FR.nfL == 2 and #FR.nfL[2].p == 4, T.toast()); shot("two")
    tap("NO-FLY ZONES"); shot("list"); chk("list", has("NF1") and has("NF2") and has("4 corn")); tap("SWITCH NF1"); chk("off", FR.nfL[1].off and #FR.nfA == 1, T.toast()); shot("list off"); tap("SWITCH NF1"); chk("on", #FR.nfA == 2)
    tap("CHANGE NF2"); shot("change"); chk("its corners", has("UNDO") and has("NF2")); tap("CANCEL"); chk("cancelled", #FR.nfL[2].p == 4)
    tap("NO-FLY ZONES"); tap("TYPE NUMBERS"); shot("typed"); T.mc().type("9000"); T.mc().key("ENTER"); T.mc().type("-7000"); T.mc().key("ENTER"); T.mc().type("900"); tap("SAVE"); chk("typed zone", #FR.nfL == 3 and FR.nfL[3].r == 900 and FR.nfL[3].z == -7000, T.toast()); shot("list 3") end
  if st == 2 and el > 9 then st = 3; F.cmd("zone clear"); F.cmd("zone GUNS 9000 -9000 1500"); tap("FLY"); shot("fly"); chk("said on FLY", has("NO-FLY ZONE GUNS")); tap("AIRPORTS"); shot("airports"); tap("MAP"); tap("NO-FLY ZONES"); tap("CHANGE GUNS"); shot("change guns"); tap("SAVE"); tap("NO-FLY ZONES"); shot("list guns"); chk("no page error", FR.hmErr == nil, FR.hmErr) end
end
function S.report(F, SIM) T.chk("finished", st == 3, st); print(T.report(F, SIM)) end
return S

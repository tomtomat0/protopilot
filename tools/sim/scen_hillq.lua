-- the hill question on the Easy screen: TAKE OFF asks once, the top is typed with keys, OTHER SIDE, NO HILLS; then it flies and lands, and the runway counts as known
local T = dofile("tools/sim/lib_taps.lua"); local tap, chk, shot = T.tap, T.chk, T.shot; local W = dofile("tools/sim/walklib.lua")
local S = { t0 = 1000, duration = 1500, events = {} }; local st = 0
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; T.mc().setEasy(true); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends LAKE 3000 -14000 3000 -15400 63") end }
local function key(s) for c in s:gmatch(".") do T.mc().type(c) end end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, A = F.M, F.AIRPORTS; T.mc().dump(); local FR = F.api.FR
  if st == 0 and el > 3 then st = 1
    F.cmd("land hills"); F.cmd("dest LAKE/36"); F.cmd("crz 180"); chk("unknown at first", FR.unk("LAKE/36") and F.api.APP(A["LAKE/36"]).gs >= 4.5, F.api.APP(A["LAKE/36"]).gs)
    F.cmd("auto"); chk("typed auto asks first", M.phase == "PARKED" and tostring(M.msg):find("HILLS BEFORE"), M.msg); FR.unkOk = nil
    tap("\16 TAKE OFF"); shot("question"); W.look(T.mc(), "question"); chk("asks", T.has("HILLS BEFORE IT?") and T.has("from the S"))
    tap("SAVE THE TOP"); chk("empty is refused", T.toast():find("F3"), T.toast())
    key("3010"); T.mc().key("ENTER"); key("130"); T.mc().key("ENTER"); key("-12600"); shot("typed"); tap("SAVE THE TOP"); chk("hill is saved", A["LAKE/36"].app and A["LAKE/36"].app.obsH == 67, tostring(A["LAKE/36"].app and A["LAKE/36"].app.obsH) .. " " .. T.toast())
    local g = F.api.APP(A["LAKE/36"]).gs; chk("glideslope clears it", g > 2.5 and g < 4.5, g); do local n, t = tonumber(T.toast():match("LANDS (%d+) M IN") or T.toast():match("LANDS (%d+) m IN")), FR.tdOf(F.api.APP(A["LAKE/36"])); chk("the message says where it touches down", n and math.abs(n - t) < 2, tostring(n) .. " / " .. tostring(t)) end; shot("saved"); W.look(T.mc(), "saved")
    key("3010"); T.mc().key("ENTER"); key("90"); T.mc().key("ENTER"); key("-17000"); tap("SAVE THE TOP"); chk("a top behind the runway is refused", T.toast():find("NOT BEFORE"), T.toast())
    tap("OTHER SIDE"); chk("other side", F.PLAN.dest == "LAKE/18" and T.has("from the N"), F.PLAN.dest); tap("NO, ALL LOW THERE"); chk("known now", not FR.unk("LAKE/18") and math.abs(F.api.APP(A["LAKE/18"]).gs - 3) < 0.01, F.api.APP(A["LAKE/18"]).gs)
    tap("\16 TAKE OFF") end
  if st == 1 and el > 5 then st = 2; if M.phase == "PARKED" then tap("TAP AGAIN") end end
  if st == 2 and el > 8 then st = 3; chk("takes off", M.phase == "TAKEOFF" or M.phase == "AIR", M.phase .. " " .. tostring(M.msg)); A["LAKE/18"].clr = nil end
  if st == 3 and M.phase == "PARKED" and el > 100 then st = 4; chk("the landing makes it known", type(A["LAKE/18"].clr) == "number" and not FR.unk("LAKE/18"), A["LAKE/18"].clr)
    F.cmd("hill LAKE/18 no"); tap("AIRPORTS"); S.duration = el + 2 end
end
function S.report(F, SIM) chk("finished", st == 4, st); chk("readable", #W.warn == 0, table.concat(W.warn, "|"):sub(1, 300)); return T.report(F, SIM) end
return S

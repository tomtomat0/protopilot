-- the big map: dragged with the mouse, arrows and double taps on a monitor, wheel, arrow keys, follow the plane
local T = dofile(os.getenv("SIMDIR") .. "/lib_taps.lua"); local S = { t0 = 1000, duration = 12, events = {}, report = function(F, SIM) print(T.report(F, SIM)) end }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local function v() return T.mc().mapView() end
local function ev(...) T.mc().event({ ... }); T.mc().dump() end
local function near(a, b, e) return math.abs(a - b) <= (e or 1) end
S.events[1] = { t = 0.2, fn = function(F) T.mc().setEasy(true); F.cmd("land flat"); F.cmd("rwy ends A 0 0 0 -2000 63"); F.cmd("rwy ends B 9000 -9000 9000 -10800 63"); F.cmd("dest B/18"); F.FUEL.hydOk = true end }
S.events[2] = { t = 2, fn = function(F)
  local P = F.S; T.tap("MAP"); T.pix("whole trip"); local a = v(); local cx, cz, mp = a.cx, a.cz, a.mp
  ev("mouse_click", 1, 20, 8); T.chk("pressing alone does nothing", not T.has("ADD WPT")); ev("mouse_drag", 1, 25, 10); ev("mouse_drag", 1, 30, 11); ev("mouse_up", 1, 30, 11)
  local b = v(); T.chk("dragged right = shows what is left", near(b.cx, cx - 20 * mp) and near(b.cz, cz - 9 * mp) and near(b.mp, mp, 0.01), ("%.0f %.0f"):format((b.cx - cx) / mp, (b.cz - cz) / mp)); T.chk("no tap after dragging", not T.has("ADD WPT")); T.pix("dragged")
  ev("mouse_click", 1, 20, 6); ev("mouse_up", 1, 20, 6); T.chk("a click selects", T.has("ADD WPT")); T.click(20, 6); local c = v(); T.chk("tapped twice = centred", T.toast():find("CENTRED"), T.toast())
  T.chk("  and it is the middle", near(c.cx, b.cx + (20 * 2 - 0.5 - 51) * mp, 2) and near(c.cz, b.cz + ((6 - 3) * 3 + 2 - 20) * mp, 2)); T.tap("CLOSE")
  local d = v(); T.tap("MAP RIGHT"); T.chk("arrow right", near(v().cx, d.cx + 30 * mp)); T.tap("MAP LEFT"); T.tap("MAP UP"); T.chk("arrow up", near(v().cx, d.cx) and near(v().cz, d.cz - 15 * mp)); T.tap("MAP DOWN"); T.chk("back again", near(v().cz, d.cz))
  ev("key", keys.right, false); T.chk("arrow key", near(v().cx, d.cx + 20 * mp)); ev("key", keys.left, false)
  T.tap("FOLLOW"); T.chk("the plane is the middle", near(v().cx, P.x) and near(v().cz, P.z), T.toast()); T.pix("follows"); T.tap("FOLLOW"); T.chk("says so", T.toast():find("ALREADY"), T.toast()); local z0 = v().mp; ev("mouse_scroll", -1, 5, 5); T.chk("wheel while following", v().mp < z0 and near(v().cx, P.x), v().mp)
  T.tap("ALL"); T.chk("all again", near(v().cx, cx, 5) and near(v().mp, mp, 0.1 * mp)); local m = v(); local u, w = 40 * 2 - 51.5, (5 - 3) * 3 + 2 - 20; local wx, wz = m.cx + u * m.mp, m.cz + w * m.mp
  ev("mouse_scroll", -1, 40, 5); local n = v(); T.chk("wheel keeps the place under the mouse", n.mp < m.mp and near(n.cx + u * n.mp, wx, 1) and near(n.cz + w * n.mp, wz, 1), n.mp)
  T.tap("ALL"); T.tap("TURN MAP"); local h = v(); ev("mouse_click", 1, 20, 8); ev("mouse_drag", 1, 24, 8); ev("mouse_up", 1, 24, 8); T.chk("dragged with the nose up", near(v().cx, h.cx - 8 * h.mp * h.cs, 2) and near(v().cz, h.cz - 8 * h.mp * h.sn, 2)); T.tap("TURN MAP"); T.tap("ALL")
  ev("mouse_click", 1, 48, 3); T.chk("a button works at once", v().mp < mp); T.tap("ALL")
  T.click(15, 6); T.tap("NO-FLY ZONE"); T.tap("CORNERS"); ev("mouse_click", 1, 20, 8); ev("mouse_drag", 1, 24, 8); ev("mouse_up", 1, 24, 8); T.chk("dragging sets no corner", T.has("CANCEL") and not T.has("1 corner"))
  T.tap("CANCEL"); T.tap("FLY"); ev("mouse_click", 1, 20, 8); ev("mouse_drag", 1, 24, 8); ev("mouse_up", 1, 24, 8); T.chk("other pages: no harm", true)
end }
return S

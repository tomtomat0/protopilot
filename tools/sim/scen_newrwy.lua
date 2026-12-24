-- the first runway of a new player by taps only: standing at its start a little askew, the length with + and -, then SAVE
local T = dofile("tools/sim/lib_taps.lua"); local S = { t0 = 1000, duration = 30, events = {} }; local st = 0
function S.init(SIM, P) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = math.rad(2.4); SIM.onGround = true; SIM.x, SIM.z = 100, 200 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.FUEL.probed = true; T.mc().setEasy(true); for k in pairs(F.AIRPORTS) do F.AIRPORTS[k] = nil end end }
function S.every(F, SIM, P, el)
  if not F or el < 3 or st > 0 then return end; st = 1
  T.tap("MAP"); T.chk("the map says what to do first", T.has("save your runway")); T.tap("FLY"); T.tap("SAVE RUNWAY"); T.shot("form")
  T.click(24, 15); T.chk("600 m first", T.has("Length 600 m"), T.toast()); for _ = 1, 10 do T.click(24, 15) end; T.click(15, 15); T.chk("1050 m", T.has("Length 1050 m"), T.toast()); T.shot("length"); T.tap("SAVE")
  local n, r = 0, nil; for k, q in pairs(F.AIRPORTS) do n = n + 1; if k:find("/36") or k:find("/0") then r = q end end
  T.chk("both directions saved", n == 2, T.toast()); T.chk("straight along the axis", r and math.abs(r.crs % 360) < 0.1 and math.abs(r.x - 100) < 2 and math.abs(r.len - 1050) < 2, r and ("%s %s %s"):format(r.crs, r.x, r.len))
  T.chk("offers the first flight", T.has("ROUND TRIP FROM HERE"))
end
function S.report(F, SIM) return T.report(F, SIM) end
return S

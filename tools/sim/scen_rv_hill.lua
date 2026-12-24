-- a hill HH m high, 1500 m past the end of the runway, saved in the RULES of HOME/18. WHAT=trip: TAKE OFF with a trip; WHAT=free: JUST TAKE OFF; WHAT=final: trip, DIRECT TO FINAL right after the lift-off
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local WHAT, HH, HD = os.getenv("WHAT") or "free", tonumber(os.getenv("HH") or 90), tonumber(os.getenv("HD") or 1500)
local S = L.new{ dur = 120, r1 = -1500, r0 = 100, step = function(S, F, SIM, P, el)
  local M, q, FR = F.M, S.q, F.api.FR
  if S.st == 0 then S.st = 1; local a = F.AIRPORTS["HOME/18"]; a.app = { obsD = HD, obsH = HH }
    if os.getenv("GH") then SIM.groundH = function(x, z) return math.max(0, HH * (1 - math.abs(z + 1500 + HD + 200) / 250)) end end
    F.cmd("dest FARAWY/36"); T.mc().dump()
    for i = 1, 6 do if M.phase ~= "PARKED" then break end; if WHAT == "free" then tap("PERF"); tap("TAKEOFF"); if has("TAP AGAIN") then tap("TAP AGAIN") else tap("JUST TAKE OFF") end else F.cmd("auto") end; print(i, T.toast(), M.msg, M.phase) end end
  if S.st == 1 and M.phase == "AIR" then S.st = 2; S.t = el; print("altSel", M.altSel, "hill", M.depHill and M.depHill.h) ; if WHAT == "final" then tap("FPLN"); tap("LANDING"); tap("DIRECT TO FINAL"); tap("TAP AGAIN"); print(T.toast()) end end
  local d = -SIM.z - 1500 - HD
  if S.st == 2 and os.getenv("TR") and d < 100 and el % 1 < 0.05 then print(("  to hill %.0f y%.0f vs%.1f V%.0f roll%.0f %s %s x%.0f"):format(-d, SIM.y, SIM.vy, SIM.V, SIM.ph, M.vert, M.lat, SIM.x)) end
  if S.st == 2 and d >= -20 and not q.d then q.d = 1; S.duration = el + 1; local top = 63 + HH; chk(WHAT .. " clears the hill", SIM.y - 5 > top and not SIM.crashed, ("Y %.0f over a hill with its top at Y %d, %.0f m beside"):format(SIM.y, top, SIM.x)) end
end }
S.report = function(F, SIM) if not S.q.d then T.chk("reached the hill", false, "crashed=" .. tostring(SIM.crashed)) end; return T.report(F, SIM) end
return S

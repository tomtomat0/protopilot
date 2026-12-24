-- MODE=abort: on the final, MISSED APPR > Climbs to + ; MODE=tofin: DIRECT TO FINAL while it is lined up already (AT m before the final descent)
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local MODE = os.getenv("MODE") or "abort"
return L.new{ dur = 1500, step = function(S, F, SIM, P, el)
  local M, FR, A, q = F.M, F.api.FR, F.AIRPORTS, S.q; local far = "FARAWY/36"
  if S.st == 0 then S.st = 1; F.cmd("dest FARAWY/18"); if not A["FARAWY/18"] then for k in pairs(A) do print(k) end end; F.cmd("auto") end
  local rw = A[F.PLAN.dest]
  if S.st == 1 and MODE == "abort" and M.phase == "APPROACH" then S.st = 2; tap("FPLN"); tap("LANDING"); tap("MISSED APPR"); click(24, 15)
    chk("Climbs to: says what it did", (rw.app and rw.app.maAlt) ~= nil or not T.toast():find("CLIMBS TO"), T.toast() .. " | saved: " .. tostring(rw.app and rw.app.maAlt)); click(24, 15); print("again: ", T.toast()); T.shot("on final")
    click(5, 11); print(T.toast(), rw.app and rw.app.maHold); tap("ALL AUTO"); click(24, 15); tap("Climbs to AUTO"); print(T.toast()); tap("PERF"); tap("SYSTEMS"); click(24, 6); print(T.toast()) end
  if S.st == 1 and MODE == "tofin" then
    local R, li = F.ROUTE(); local w = R and R[li]
    if w and (w.kind == "faf") and M.lat == "LNAV" and M.phase == "AIR" and F.S.ra > 40 then S.st = 2; S.t = el; S.d = math.abs(SIM.z - rw.z)
      print("before", w.kind, w.name, "km to runway", S.d / 1000, "hdg", F.S.hdg); tap("FPLN"); tap("LANDING"); T.shot("arrival"); tap("DIRECT TO FINAL"); tap("TAP AGAIN"); print(T.toast(), M.msg); local R2, l2 = F.ROUTE(); for i, x in ipairs(R2) do print(i == l2 and ">" or " ", x.kind, x.name, math.floor(x.x), math.floor(x.z)) end end end
  if S.st == 2 and S.t and M.phase == "PARKED" then S.st = 3; print("landed after s", el - S.t, S.d); S.duration = el end
  if S.st == 2 and S.t then q.b = math.max(q.b or 0, math.abs(((F.S.hdg - rw.crs + 180) % 360) - 180)) end
  if S.st == 2 and MODE == "abort" and M.phase == "PARKED" then S.duration = el end
  if S.st == 3 and q.b then chk("no turn away", q.b < 30, q.b); q.b = nil end
end }

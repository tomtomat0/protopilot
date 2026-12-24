-- right after the lift-off (H = height): WHAT = none | final | flap | free+typed ; how low and how banked does it get?
local L = dofile("tools/sim/scen_rv_lib.lua"); local T = L.T; local tap, click, chk, has = T.tap, T.click, T.chk, T.has
local WHAT, H = os.getenv("WHAT") or "none", tonumber(os.getenv("H") or 3)
return L.new{ dur = 90, elev = tonumber(os.getenv("ELEV") or 63), step = function(S, F, SIM, P, el)
  local M, q = F.M, S.q; local ra = F.S.ra or 0
  if S.st == 0 then S.st = 1; F.cmd("dest " .. (os.getenv("RW") or "FARAWY/36")); F.cmd("auto"); F.cmd("auto") end
  if S.st == 1 and M.phase == "AIR" and ra > H then S.st = 2; S.t = el
    if WHAT == "final" then tap("FPLN"); tap("LANDING"); tap("DIRECT TO FINAL"); tap("TAP AGAIN"); print(T.toast(), M.msg, M.lat, M.vert)
    elseif WHAT == "flap" then tap("PERF"); tap("SYSTEMS"); for i = 1, 6 do click(15, 6) end; print(T.toast(), M.flapOvr)
    elseif WHAT == "dial" then T.shot("x"); tap("HDG"); T.shot("dial") ; click(15, 13); T.mc().type("180"); tap("SET"); print(T.toast(), M.lat) end end
  if S.st == 2 then q.mn = math.min(q.mn or 1e9, ra); if ra < 25 then q.b = math.max(q.b or 0, math.abs(SIM.ph)) end; if ra > 40 and not q.t40 then q.t40 = el - S.t end; q.v = math.min(q.v or 999, SIM.V)
    if os.getenv("TR") and (el - S.t) < 25 and el % 1 < 0.05 then print(("  t%.0f ra%.1f V%.1f roll%.1f flap%s vert %s lat %s vs%.1f"):format(el - S.t, ra, SIM.V, SIM.ph, tostring(F.api.flap()), M.vert, M.lat, SIM.vy)) end end
  if el > 88 and not q.d then q.d = 1; chk(WHAT .. " at " .. H .. " m", not SIM.crashed and (q.b or 0) < 11, ("lowest %.1f bank below 25 m %.1f, 40 m after %s s, slowest %.1f"):format(q.mn or -1, q.b or 0, tostring(q.t40), q.v or 0)) end
end }

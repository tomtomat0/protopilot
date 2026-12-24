-- Long direct trip and a trip with a sharp corner: how fast, at what thrust, and does it still make the turn?
local S = { t0 = 1000, duration = 1500, events = {} }
local c = math.rad(36); local dx, dz, rx, rz = math.sin(c), -math.cos(c), math.cos(c), math.sin(c)
function S.init(SIM) SIM.y = 68.86; SIM.psi = 36; SIM.th = 0.5; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
local st = { v = 0, x = 0, prev = nil, why = {} }
local CORNER = os.getenv("CORNER")
S.events[1] = { t = 0.1, fn = function(F)
  F.FUEL.hydOk = true
  F.cmd("rwy ends A 0 0 941 -1294 63"); local X, Z = math.floor(dx * 45000), math.floor(dz * 45000)
  F.cmd(("rwy ends B %d %d %d %d 63"):format(X, Z, X + 941, Z - 1294)); F.cmd("wp clr")
  if CORNER then local n = tonumber(CORNER); F.cmd(("wp add C1 %d %d"):format(math.floor(dx * 14000), math.floor(dz * 14000))); F.cmd(("wp add C2 %d %d"):format(math.floor(dx * 14000 + rx * n), math.floor(dz * 14000 + rz * n))) end
  F.cmd("crz " .. (os.getenv("CRZ") or "140")); F.cmd("dest B/04"); F.cmd("fastcrz " .. (os.getenv("FAST") or "on")) end }
S.events[2] = { t = 1, fn = function(F) F.cmd("auto") end }
function S.every(F, SIM, P, el)
  local V = F.S.V or 0
  if F.M.phase == "AIR" and not F.M.liftT then
    if V > st.v then st.v = V; st.p = F.S.pitch; st.y = F.S.y; st.thr = F.api.LV and nil end
    if F.M.vph == "CRZ" then st.sum = (st.sum or 0) + V; st.n = (st.n or 0) + 1 end
    local w = F.api.FR.slowFor; if w and not st.why[w] then st.why[w] = true; st.why[#st.why + 1] = ("%s@%.0fs"):format(w, el) end
    -- overshoot = how far it swings past the new leg (the leg runs to the right: past it = further along the old one)
    if CORNER then local al = SIM.x * dx + SIM.z * dz; local rt = SIM.x * rx + SIM.z * rz
      if rt > 200 and rt < tonumber(CORNER) - 200 and F.NAV.wpName == "C2" then st.x = math.max(st.x, al - 14000) end end
    if el % 8 < 0.05 and os.getenv("DBG") then print(("t=%.0f V=%.0f y=%.0f wp=%s d=%.0f slow=%s fpa=%.1f thr=%.2f vph=%s hT=%.0f fT=%.2f gi=%.2f crz=%s N=%.0f vmin=%.0f pit=%.1f p=%.2f"):format(el, V, SIM.y, tostring(F.NAV.wpName), F.NAV.wpDist or 0, tostring(F.api.FR.slowFor), F.S.fpa, F.api.FR.thrNow and F.api.FR.thrNow() or -1, tostring(F.M.vph), F.NAV.hTgt or -1, F.T and F.T.fpa or -9, F.I and F.I.gam.i or -9, tostring(F.PLAN.crz), F.CFG.liftN or 0, F.api.FR.vMin(), F.S.pitch, F.S.press)) end
    st.minP = math.min(st.minP or 99, F.S.pitch); st.maxR = math.max(st.maxR or 0, math.abs(F.S.roll))
  end
  if F.M.phase == "PARKED" and el > 60 and not st.done then st.done = el; S.duration = el + 1 end
end
function S.report(F, SIM) return ("CRUISE top %.0f m/s (pitch %.1f at y=%.0f), mean in cruise %.0f, trip %ss, lowest pitch %.1f, max bank %.0f, wide of the leg after the corner %.0f m, slowed for: %s, sink %.2f crashed=%s"):format(st.v, st.p or 0, st.y or 0, (st.sum or 0) / math.max(st.n or 0, 1), tostring(st.done and math.floor(st.done)), st.minP or 0, st.maxR or 0, st.x, table.concat(st.why, ", "), SIM.maxVsTd, tostring(SIM.crashed)) end
return S

-- A NEW owner: aircraft.txt as the desktop program wrote it, nothing learned, a runway at Y EL (-60), the plane flies circuits by itself: LEGS landings one after the other.
-- AC=file with the aircraft.txt (else the profile of PLANE=), RA / RP = how strong ailerons and roll damping REALLY are (else as in the profile), CURVE2=1: a server's air, BAD=0.36: it has learned that share of the real roll damping. No help, no numbers by hand
local S = { t0 = 1000, duration = tonumber(os.getenv("DUR") or 2600), events = {} }; local E = os.getenv; local EL, LEN, LEGS = tonumber(E("EL") or -60), tonumber(E("RLEN") or 1200), tonumber(E("LEGS") or 3)
local R = {}; local cur
function S.init(SIM, P)
  if SPEC and not SIM.disk["/aircraft.txt"] then return end      -- (called once before the setup)
  SIM.groundH = function() return EL - 63 end; SIM.psi = 180; SIM.x, SIM.z, SIM.onGround = 0, 45, true
  if E("RP") then P.ailEff, P.pDamp = tonumber(E("RA")), tonumber(E("RP")) end; if E("TH") then P.thrustMax = tonumber(E("TH")) end
  if E("CURVE2") then local p = {}; for a, v, m in ("-64,1.161082,-0.001365;63,1,-0.001176;200,0.851197,-0.001001;320,0.739167,-0.000869;500,0.598151,-0.000703;800,0.420331,-0.000494;1000,0,-0.004203"):gmatch("([-%d.]+),([-%d.]+),([-%d.]+)") do p[#p + 1] = { altitude = tonumber(a), value = tonumber(v), slope = tonumber(m) } end
    SIM.srvPts = p; SIM.worldP = function(y) if y <= p[1].altitude then return p[1].value end
      for i = 2, #p do local A, B = p[i - 1], p[i]; if y <= B.altitude then local h = B.altitude - A.altitude; local t = (y - A.altitude) / h; return math.max(0, (2*t^3-3*t^2+1)*A.value + (t^3-2*t^2+t)*h*A.slope + (-2*t^3+3*t^2)*B.value + (t^3-t^2)*h*B.slope) end end; return 0 end end
  local D = SIM.disk; if not D["/aircraft.txt"] then return end
  if E("AC") then local h = io.open(E("AC")); local real = assert(load("return " .. h:read("a"):gsub("^%s*return%s*", "")))(); h:close(); local mine = assert(load("return " .. (D["/aircraft.txt"]:gsub("^%s*return%s*", ""))))()
    for _, k in ipairs { "elC", "elEff", "pDamp", "qDamp", "elMa", "ailEff", "mass", "tailMargin", "tipMargin", "tailSensBack", "gearOffset", "parkPitch", "geom", "tailArm", "halfSpan", "noseLen", "wheelPark", "wheelBrakes", "name" } do mine[k] = real[k] end
    D["/aircraft.txt"] = textutils.serialize(mine) end
  if E("CURVE2") then D["/air/selected.txt"] = "SERVER" end
end
local st, last, lm = 0, 0, nil
S.events[1] = { t = 0.5, fn = function(F) F.cmd("land flat"); F.cmd(("rwy ends HOME 0 0 0 %d %d"):format(LEN, EL)); F.cmd("dest HOME/18")
  if E("BAD") then local C, L = F.CFG, F.api.LEARN; C.pDamp = C.pDamp * tonumber(E("BAD")); L.mdl = { ailEff = C.ailEff, pDamp = C.pDamp }; L.tuned = true end end }      -- (a damping it has learned wrongly)
function S.every(F, SIM, P, el) if not F then return end
  local M, s, FR = F.M, F.S, F.api.FR; F.FUEL.hydOk = true; F.FUEL.probed = true
  if el - (S.tk or 0) >= 1 then S.tk = el; if FR.lrTick then FR.lrTick() end; if FR.atTick then FR.atTick() end end
  if M.phase == "PARKED" and not (cur and cur.v) and el > (S.go or 4) and #R < LEGS then
    if st == 1 then st = 0; SIM.x, SIM.z, SIM.psi, SIM.vx, SIM.vz = 0, 45, 180, 0, 0; S.go = el + 6 else S.go = el + 5; F.cmd("dest HOME/18"); F.cmd("auto") end end
  if M.phase == "TAKEOFF" and not cur then cur = { ga = 0, side = 0, t = el, m = {} } end
  if cur then
    if M.msg ~= lm then lm = M.msg; local t = tostring(lm); if t:find("GO.?AROUND") or t:find("PULL UP") or t:find("FLOATED") then cur.ga = cur.ga + 1; cur.m[#cur.m + 1] = t elseif t:find("TUNE") or t:find("CTRL") or t:find("GETTING") then cur.m[#cur.m + 1] = t end end
    if M.phase == "FLARE" then cur.fl = true end
    if M.phase == "APPROACH" and s.ra < 50 and s.ra > 8 then cur.side = math.max(cur.side, math.abs(s.x)) end
    if M.phase == "ROLLOUT" and not cur.v then if not cur.fl then cur.ga = cur.ga + 1; cur.m[#cur.m + 1] = "NEVER FLEW: " .. tostring(M.msg) end cur.v, cur.x, cur.past, cur.sink = s.V, s.x, s.z, SIM.maxVsTd end
    if M.phase == "PARKED" and cur.v and el > cur.t + 30 then cur.stop = s.z; R[#R + 1] = cur; st = 1; S.go = el + 6
      print(("LEG %d t%.0f broken off %d, side %.1f m on short final, down at %.0f m, %.1f beside, %.0f m/s, stopped %.0f of %d, damping %.2f ailerons %.3f %s"):format(#R, el - cur.t, cur.ga, cur.side, cur.past, cur.x, cur.v, cur.stop, LEN, F.CFG.pDamp, F.CFG.ailEff, table.concat(cur.m, "; "))); cur = nil
      if #R >= LEGS then S.duration = el + 1 end end end
end
function S.report(F, SIM) local ok = #R == LEGS and not SIM.crashed; for _, r in ipairs(R) do if r.ga > 0 or r.side > 4 or math.abs(r.x) > 5 or r.stop > LEN then ok = false end end; return ("FRESH %s %d legs, crashed %s, %s %s"):format(ok and "OK" or "FAIL", #R, tostring(SIM.crashed), F.M.phase, tostring(F.M.msg)) end
return S

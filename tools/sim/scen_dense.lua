-- A runway far below sea level (superflat world, Y -60): the air is denser there, up to 1.5 times. Takeoff, circuit, landing on 1200 m at the first try.
-- (the owner, 2026-12-26: it came in with the speed for sea level, rose again in every flare and went around for ever.) CURVE2=1: a server's thicker air; RLEN; EL
local EL, L = tonumber(os.getenv("EL") or -60), tonumber(os.getenv("RLEN") or 1200)
local S = { t0 = 1000, duration = 1100, events = {} }
function S.init(SIM, P)
  if SPEC and not SIM.disk["/aircraft.txt"] then return end      -- (before the setup: the ground stays where it is)
  SIM.groundH = function() return EL - 63 end; SIM.psi = 180; SIM.x, SIM.z = 0, 45; SIM.onGround = true; if not SPEC then SIM.y = 68.86 + EL - 63; SIM.th = 0.5 end
  local pts = {}; for a, v, m in (os.getenv("CURVE2") and "-64,1.161082,-0.001365;63,1,-0.001176;200,0.851197,-0.001001;320,0.739167,-0.000869;500,0.598151,-0.000703;800,0.420331,-0.000494;1000,0,-0.004203"
    or "-38.366277,1.5,-0.006;63,1,-0.004;263,0.449329,-0.001797;280,0.41979,-0.001679;320,0,-0.02099"):gmatch("([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)") do pts[#pts + 1] = { altitude = tonumber(a), value = tonumber(v), slope = tonumber(m) } end
  SIM.srvPts = pts; SIM.worldP = function(y) if y <= pts[1].altitude then return pts[1].value end
    for i = 2, #pts do local A, B = pts[i - 1], pts[i]; if y <= B.altitude then local h = B.altitude - A.altitude; local t = (y - A.altitude) / h
      return math.max(0, (2*t^3-3*t^2+1)*A.value + (t^3-2*t^2+t)*h*A.slope + (-2*t^3+3*t^2)*B.value + (t^3-t^2)*h*B.slope) end end return 0 end
end
local st, lm, ga, vf, done = 0, nil, 0, nil, nil
function S.every(F, SIM, P, el) if not F then return end
  local M, s, FR = F.M, F.S, F.api.FR; F.FUEL.hydOk = true; F.FUEL.probed = true
  if st == 0 and el > 3 then st = 1; F.cmd(("air use %s"):format("SERVER")); F.cmd(("rwy ends HOME 0 0 0 %d %d"):format(L, EL)); F.cmd("dest HOME/18"); F.cmd("crz 100") elseif st == 1 and el > 6 then st = 2; F.cmd("auto force") end
  if M.msg ~= lm then lm = M.msg; print(("%.0f %s | %s  V%.1f ra%.1f"):format(el, M.phase, tostring(lm), s.V, s.ra or 0)); if tostring(lm):find("GO AROUND") then ga = ga + 1 end end
  if M.phase == "FLARE" and not vf then vf = s.V; S.k = FR.vk() end
  if st == 2 and el > 60 and M.phase == "PARKED" then done = true; S.duration = el end
end
function S.report(F, SIM) return ("DENSE %s | landed %s, go-arounds %d, flare at %.0f m/s, factor %.2f, touchdown %.1f, crashed %s"):format(done and vf and ga == 0 and not SIM.crashed and SIM.maxVsTd < 3 and "OK" or "FAIL", tostring(done), ga, vf or 0, S.k or 0, SIM.maxVsTd, tostring(SIM.crashed)) end
return S

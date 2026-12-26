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
local mz, lift, told = 0, nil, nil
S.events[1] = { t = 0.5, fn = function(F) F.cmd("land flat"); F.cmd(("rwy ends HOME 0 0 0 %d %d"):format(LEN, EL)); F.cmd("dest HOME/18") end }
S.events[2] = { t = 4, fn = function(F) F.cmd("auto") end }
S.events[3] = { t = 5, fn = function(F) if F.M.phase ~= "TAKEOFF" then F.cmd("auto") end end }
function S.every(F, SIM, P, el) if not F then return end
  local M, s = F.M, F.S; F.FUEL.hydOk = true; F.FUEL.probed = true
  if M.phase == "AIR" and not lift then lift = s.z; S.duration = el + 8; S.ended = true end
  if tostring(M.msg):find("^RTO") and not told then told = ("%s at %.0f, %.0f m/s, ra %.2f vs %.2f"):format(M.msg, s.z, s.V, s.ra, s.vs) end
  if not lift then mz = math.max(mz, s.z) end
  if told and M.phase == "PARKED" and not S.ended then S.ended = true; S.duration = el + 1 end end
function S.report(F, SIM) return ("ROLL %d: %s, rolled to %.0f%s%s"):format(LEN, lift and ("flew at %.0f"):format(lift) or told or ("nothing " .. F.M.phase .. " " .. tostring(F.M.msg)), mz, mz > LEN and " OFF THE END" or "", SIM.crashed and " CRASH" or "") end
return S

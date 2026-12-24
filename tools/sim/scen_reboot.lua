-- The computer is switched off and on (OFF seconds later) at the moment WHEN (a Lua condition over F, M, S, SIM, el, or one of the names below).
-- Flight A -> B, on the first aircraft or on PLANE=. Prints what the screen says and how it ends.
local T = dofile("tools/sim/lib_reboot.lua")
local E = os.getenv
local W = { roll30 = "M.phase=='TAKEOFF' and S.V>30*sv", roll60 = "M.phase=='TAKEOFF' and S.V>60*sv", rot = "M.phase=='TAKEOFF' and M.rotate and S.pitch>2", lift = "M.liftT and S.ra>1 and M.phase=='AIR'", lift5 = "M.liftT and S.ra>5",
  lift20 = "M.liftT and S.ra>20", climb = "M.phase=='AIR' and S.ra>45", app100 = "M.phase=='APPROACH' and S.ra<50", app30 = "M.phase=='APPROACH' and S.ra<30", flare = "M.phase=='FLARE' and S.ra<12*sv", flare3 = "M.phase=='FLARE' and S.ra<4", flare1 = "M.phase=='FLARE' and S.ra<1.2",
  td = "M.phase=='ROLLOUT' and S.V>50*sv", ro = "M.phase=='ROLLOUT' and S.V<40*sv", ro5 = "M.phase=='ROLLOUT' and S.V<5", tune = "FR.tune and SIM.t-1000>0 and (S.clk-(FR.tune.t0-1000))>10", tune1 = "FR.tune and ST.tn>140" }
local cond = W[E("WHEN") or ""] or E("WHEN") or "false"
local fn = assert(load("local F,M,S,SIM,FR,sv,el,ST=... return " .. cond))
local S = { t0 = 1000, duration = tonumber(E("DUR") or 1300), events = {} }
local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c)
local L, EL, ST = tonumber(E("RLEN") or 3000), tonumber(E("ELEV") or 63), { tn = 0 }
function S.init(SIM, P)
  if EL ~= 63 then SIM.groundH = function() return EL - 63 end; SIM.y = P.gearY + EL - 63 end
  if not SPEC then SIM.y = 68.86 + EL - 63 end
  SIM.psi = 36; SIM.x, SIM.z = 0, 0; SIM.onGround = true; SIM.th = SPEC and SIM.th or 0.5
end
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true; F.cmd("land flat")
  F.cmd(("rwy ends A 0 0 %d %d %d"):format(math.floor(dx * L), math.floor(dz * L), EL))
  local D = tonumber(E("DIST") or 24000); local X, Z = math.floor(dx * D + 3000), math.floor(dz * D)
  F.cmd(("rwy ends B %d %d %d %d %d"):format(X, Z, X + math.floor(dx * L), Z + math.floor(dz * L), EL)); F.cmd("wp clr"); F.cmd("dest B/04")
end }
S.events[2] = { t = 3, fn = function(F) F.cmd("auto"); if F.M.phase ~= "TAKEOFF" then F.cmd("auto") end end }
local log, last, lastSay, at = {}, nil, nil, nil
local function add(el, s) log[#log + 1] = ("%.1f %s"):format(el, s) end
function S.every(F, SIM, P, el)
  if not F then return end
  F.FUEL.hydOk = true; F.FUEL.probed = true
  if F.api.FR.tune then ST.tn = ST.tn + 1 end
  if F.M.msg ~= last then last = F.M.msg; if not tostring(last):match("^SEQ") then add(el, "[" .. tostring(last) .. "]") end end
  local ok, say = pcall(F.api.FR.say); if ok and say ~= lastSay then lastSay = say; add(el, "SCREEN: " .. tostring(say)) end
  if ST.ph ~= F.M.phase then ST.ph = F.M.phase; add(el, "phase " .. ST.ph .. (" V%.0f ra%.1f"):format(SIM.V or 0, F.S.ra)) end
  if not at and el > 4 and (tonumber(E("MINB") or 0) <= el) then
    local o, r = pcall(fn, F, F.M, F.S, SIM, F.api.FR, F.api.FR.sv, el, ST); if not o then print(r) os.exit(9) end
    if r then at = el; SIM.offS = tonumber(E("OFF") or 3); add(el, ("### OFF at %s %s/%s V%.0f ra%.1f pitch%.1f thr%.2f"):format(F.M.phase, F.M.lat, F.M.vert, F.S.V, F.S.ra, F.S.pitch, F.thr())); last = nil
      if E("SHOT") then T.shot("before") end; ST.min = 1e9 end
  elseif at and SIM.boots then
    if not ST.on then ST.on = el; add(el, ("### ON  V%.0f ra%.1f pitch%.1f roll%.1f"):format(F.S.V, F.S.ra, F.S.pitch, F.S.roll)) end
    ST.min = math.min(ST.min, SIM.y - P.gearY - (EL - 63))
    if E("SHOT") then for _, d in ipairs({ 1, 6, 20 }) do if el > ST.on + d and (ST.sh or 0) < d then ST.sh = d; T.shot("after " .. d .. " s") end end end
    if F.M.phase == "PARKED" and SIM.V < 0.3 and el > ST.on + 25 then S.duration = math.min(S.duration, el + 0.1) end
  end
  if not at and F.M.phase == "PARKED" and el > 60 then S.duration = math.min(S.duration, el + 1) end
end
function S.report(F, SIM) for i, l in ipairs(log) do print(l) end
  return ("END REBOOT %s %s crashed=%s phase=%s dest=%s V=%.0f end x=%.0f z=%.0f minAfter=%.1f sink=%.1f"):format(SPEC and E("PLANE"):match("[^/]+$") or "own", E("WHEN") or "", tostring(SIM.crashed), F.M.phase, tostring(F.PLAN.dest), SIM.V, SIM.x, SIM.z, ST.min or 0, SIM.maxVsTd) end
return S

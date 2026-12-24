-- Another aircraft (PLANE=...): setup made its profile; first takeoff finds the flying speed, TUNE, a turn, landing, second takeoff.
local S = { t0 = 1000, duration = 1500, events = {} }
local st = { log = {}, mxb = 0, osc = 0 }
local EL = tonumber(os.getenv("ELEV") or 63)      -- ELEV: the whole land lies that high; CURVE: other air; CRZ: cruise height
function S.init(SIM, P)
  if os.getenv("CURVE") then SIM.worldP, SIM.srvPts = dofile(os.getenv("SIMDIR") .. "/curvelib.lua")(os.getenv("CURVE")) end
  if EL ~= 63 then SIM.groundH = function() return EL - 63 end; SIM.y = SIM.y + EL - 63 end
  SIM.psi = 36; SIM.x, SIM.z = 0, 0; SIM.onGround = true end
local c = math.rad(36); local dx, dz = math.sin(c), -math.cos(c)
local L = tonumber(os.getenv("RLEN") or 5000)
local function say(F, el, t) st.log[#st.log + 1] = ("%.0f:%s"):format(el, t) end
S.events[1] = { t = 0.2, fn = function(F)
  F.FUEL.hydOk = true; if os.getenv("CURVE") then F.cmd("air use SERVER") end; if os.getenv("CRZ") then F.cmd("crz " .. os.getenv("CRZ")) end
  F.cmd(("rwy ends A 0 0 %d %d %d"):format(math.floor(dx * L), math.floor(dz * L), EL))
  local D = 24000; local X, Z = math.floor(dx * D + 3000), math.floor(dz * D)
  F.cmd(("rwy ends B %d %d %d %d %d"):format(X, Z, X + math.floor(dx * L), Z + math.floor(dz * L), EL)); F.cmd("wp clr"); F.cmd("dest B/04")
end }
S.events[2] = { t = 3, fn = function(F) F.cmd("auto"); if F.M.phase ~= "TAKEOFF" then F.cmd("auto") end; st.sv0 = F.api.FR.sv end }
function S.every(F, SIM, P, el)
  if not F then return end
  if F.M.msg ~= st.last then st.last = F.M.msg; if not tostring(st.last):match("^SEQ") then say(F, el, st.last) end end
  if F.M.phase == "AIR" and not F.M.liftT and F.M.vph == "CRZ" and not st.tuned and math.abs(SIM.ph) < 3 and math.abs(F.S.fpa) < 1 then
    if not st.w then st.w = el elseif el > st.w + 12 then F.cmd("tune"); st.tuned = el; st.before = ("%.4f/%.4f"):format(F.CFG.elEff, F.CFG.ailEff) end end
  if F.M.phase == "AIR" and st.tuned and el > st.tuned + 45 and F.M.vph == "CRZ" then
    st.pmin = math.min(st.pmin or 99, SIM.th); st.pmax = math.max(st.pmax or -99, SIM.th); st.hmin = math.min(st.hmin or 1e9, SIM.y - (F.NAV.hTgt or 0)); st.hmax = math.max(st.hmax or -1e9, SIM.y - (F.NAV.hTgt or 0)) end
  if F.M.phase == "AIR" or F.M.phase == "APPROACH" then st.mxb = math.max(st.mxb, math.abs(SIM.ph)); st.minth = math.min(st.minth or 99, SIM.th) end
  if F.M.phase == "PARKED" and el > 60 and not st.park then st.park = el; S.duration = el + 3 end
end
function S.report(F, SIM, P)
  local C = F.CFG
  local vp = 1
  return ("END PROF %s phase=%s sv=%.2f V2=%.0f Vcrz=%.0f Vapp=%.0f | elEff real %.4f prior/tuned %s -> %.4f, ailEff real %.4f -> %.4f | cruise pitch %.1f..%.1f height %+.1f..%+.1f | bank<=%.0f sink %.2f crashed=%s | %s"):format(
    tostring(C.profile), F.M.phase, F.api.FR.sv, C.V2, C.Vcrz, C.Vapp, P.elEff, tostring(st.before), C.elEff, P.ailEff, C.ailEff, st.pmin or 0, st.pmax or 0, st.hmin or 0, st.hmax or 0, st.mxb, SIM.maxVsTd, tostring(SIM.crashed), table.concat(st.log, " > "):sub(1, 700))
end
return S

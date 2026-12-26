-- an engine stops while it flies at the slowest speed the pilot can choose (SLOW=0: at its usual speed), AGL metres above flat ground; BACK=s: it comes back
local E = os.getenv; local S = { t0 = 1000, duration = 420, events = {} }; local st, t0, lo, v0, res, sk = 0, 0, 1e9, 0, "", 0
local H, SLOW, BACK, DEAD = tonumber(E("AGL") or 150), E("SLOW") ~= "0", tonumber(E("BACK") or 0), tonumber(E("DEAD") or 1)
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 1200 0 -4000 63"); F.cmd("wp add A 0 -60000") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, FR = F.M, F.api.FR
  if st == 0 and el > 3 then F.cmd("to free"); st, t0 = 1, el
  elseif st == 1 and M.phase == "AIR" and F.S.V > 8 and el > t0 + 60 then F.cmd("ap alt " .. math.floor(63 + H)); F.cmd("ap hdg 0"); if SLOW then F.cmd("spd 1") end; st, t0 = 2, el
  elseif st == 2 and el > t0 + 90 then v0 = F.S.V; S.h0 = SIM.y - 63; S.lo, S.vm = FR.spdLo(), FR.vMin(); SIM.engDead[DEAD] = true; st, t0 = 3, el
  elseif st == 3 then lo = math.min(lo, F.S.ra or 1e9); if BACK > 0 and el > t0 + BACK then SIM.engDead[DEAD] = nil end
    if F.S.V < 5 and SIM.onGround or SIM.crashed then st = 4; res = SIM.crashed and "CRASH" or "landed" end; if TRACE or E("TR") then if el > (S.nx or 0) then S.nx = el + 0.5; print(("%5.1f %s V%.1f ra%.0f vs%.1f p%.1f a%.1f r%.0f b%.1f thr %s | %s"):format(el - t0, M.phase, F.S.V, F.S.ra, F.S.vs, F.S.pitch, F.S.alpha, F.S.roll, F.S.beta or 0, tostring(FR.em and "EM" or "-"), tostring(M.msg))) end end end
end
function S.report(F, SIM) if st == 3 then res = "flies on" end; return ("SLOWFAIL %s from %.0f m, %.0f m/s (slowest %s, own %.0f): lowest %.0f m, now %.0f m %.0f m/s | %s | %s"):format(res, S.h0 or 0, v0, tostring(S.lo), S.vm or 0, lo, SIM.y - 63, F.S.V, table.concat(SIM.events or {}, "; "):sub(1, 90), tostring(F.M.msg)) end
return S

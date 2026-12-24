-- one takeoff with the setting FLEX from a runway of RLEN metres: thrust chosen, run, room left. HILL=1: a hill ahead. SLOW=x: the plane has only x of its thrust from 20 m/s on.
-- WANT=60: at most so many % thrust; WANT=100: full; WANT=TOGA: changes to full on the way. ENGT=s: engine 1 stops
local E = os.getenv
local S = { t0 = 1000, duration = 120, events = {} }
local L = tonumber(E("RLEN") or 1600); local o = { ms = {} }
function S.init(SIM) SIM.y = 68.86; SIM.th = 0.5; SIM.psi, SIM.x, SIM.z, SIM.onGround = 180, 0, 0, true end
S.events[1] = { t = 0.3, fn = function(F)
  F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd(("rwy ends A 0 0 0 %d 63"):format(L)); F.cmd("rwy ends B 0 20000 0 22000 63"); F.cmd("dest B/18"); F.cmd("flex " .. (E("FLEX") or "on")); o.say = tostring(F.M.msg)
  F.api.FR.first = false; if E("LP") then for k, v in E("LP"):gmatch("(%w+)=(%d+)") do F.api.LPERF[k] = { tonumber(v) } end end
  if E("HILL") then F.AIRPORTS["A/36"].app = { obsD = 1500, obsH = 60 } end end }
S.events[2] = { t = 3, fn = function(F) local x, w = F.api.FR.toFlex("A/18", L); o.pick = x and F.api.FR.toPct(x) .. "%" or w; F.cmd("auto"); if F.M.phase ~= "TAKEOFF" then F.cmd("auto") end end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M = F.M
  if M.msg ~= o.last then o.last = M.msg; if el > 2.9 and #o.ms < 12 then o.ms[#o.ms + 1] = tostring(M.msg) end end
  if M.phase == "TAKEOFF" then o.go = true; o.rt = o.rt or M.rotate and el; o.thr = math.max(o.thr or 0, SIM.V > 10 and SIM.V < 50 and (F.thr and F.thr() or F.api.FR.thrNow()) or 0) end
  if E("SLOW") and SIM.V > 20 and M.phase == "TAKEOFF" and not o.slow then o.slow = true; P.thrustMax = P.thrustMax * tonumber(E("SLOW")) end
  if E("ENGT") and el > tonumber(E("ENGT")) and not o.dead then o.dead = true; SIM.engDead[1] = true end
  if o.go and not o.up and not SIM.onGround and SIM.y - P.gearY > 1.5 then o.up = math.abs(SIM.z); o.v = SIM.V; o.t = el end
  if o.go and not o.up and SIM.V < 0.5 and el > 15 then o.stop = math.abs(SIM.z); S.duration = el end
  if o.up and el > o.t + 25 then S.duration = el end
end
function S.report(F, SIM)
  local t = math.floor((o.thr or 0) * 100 + 0.5); local w = E("WANT") or "100"; local toga = table.concat(o.ms, " "):find("FLEX IS NOT ENOUGH") ~= nil
  local ok = o.up and o.up < L - 15 and not SIM.crashed and (w == "TOGA" and toga or w == "100" and t > 95 or tonumber(w) and tonumber(w) < 100 and t <= tonumber(w) and not toga)
  if w == "STOP" then ok = o.stop and o.stop < L and not SIM.crashed end
  return ("END FLEX %s rwy %d pick %s thrust %d%% up %s v %.0f rot %.1f s stop %s crashed %s | %s | %s"):format(ok and "GOOD" or "NOT GOOD", L, tostring(o.pick), t, tostring(o.up and math.floor(o.up)), o.v or 0, o.t and o.rt and o.t - o.rt or -1, tostring(o.stop and math.floor(o.stop)), tostring(SIM.crashed), o.say, table.concat(o.ms, " > "))
end
return S

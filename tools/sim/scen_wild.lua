-- SOMEBODY HAMMERS THE KEYS, PROTECTIONS ON: random keys held for random times for four minutes, thrust now and then his own. It may not stall, hit the ground or leave the limits
local E = os.getenv; local S = { t0 = 1000, duration = 420, events = {} }; local keys = {}; local sd = tonumber(E("SEED") or "1") * 7919 + 13; local t1, tn, n = nil, 0, 0; local R = { lo = 1e9, al = 0, b = 0, th = 0, tl = 0, vm = 0 }
local function rnd() sd = (sd * 1103515245 + 12345) % 2147483648; return sd / 2147483648 end
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.api.FR.setMp("gnd", true); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
S.events[2] = { t = 3, fn = function(F) F.cmd("to force"); F.cmd("to force") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s = F.M, F.S; if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end
  if not t1 then if M.phase == "AIR" and s.ra > 60 and not M.liftT then t1 = el; F.cmd("ap off"); S.duration = el + 240 end; return end
  R.lo = math.min(R.lo, s.ra); R.al = math.max(R.al, s.alpha); R.b = math.max(R.b, math.abs(s.roll)); R.th = math.max(R.th, s.pitch); R.tl = math.min(R.tl, s.pitch); R.vm = math.max(R.vm, s.V - F.CFG.Vmo)
  if s.ra < 14 and not R.low then R.low = ("%.0f s: V %.0f roll %.0f vs %.1f why %s %s"):format(el - t1, s.V, s.roll, s.vs, tostring(F.api.FR.ml and F.api.FR.ml.why), tostring(M.msg)) end
  if el > tn then n = n + 1; tn = el + 0.2 + rnd() ^ 2 * 9; keys = {}; local a, b = rnd(), rnd(); if a < 0.35 then keys[65] = true elseif a < 0.7 then keys[68] = true end; if b < 0.35 then keys[83] = true elseif b < 0.7 then keys[87] = true end
    if rnd() < 0.12 then F.cmd(rnd() < 0.5 and "athr off" or "athr on") end; if rnd() < 0.2 then keys[rnd() < 0.5 and 82 or 70] = true end end
end
function S.report(F, SIM) local ok = t1 and not SIM.crashed and R.lo > 5 and R.al < F.CFG.alphaProt + 3
  return ("%s WILD %s seed %s: %d keys, lowest %.0f m, bank up to %.0f, nose %.0f to %.0f, angle of attack %.1f of %.0f, over the top speed by %.0f crashed=%s | low at %s | %s %s"):format(ok and "PASS" or "FAIL", (E("PLANE") or "airliner"):match("[^/]+$"), E("SEED") or "1", n, R.lo, R.b, R.tl, R.th, R.al, F.CFG.alphaProt, R.vm, tostring(SIM.crashed), tostring(R.low), F.M.phase, tostring(F.M.msg)) end
return S

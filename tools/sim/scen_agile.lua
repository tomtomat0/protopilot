-- HOW HARD CAN HE FLY IT BY HAND, PROTECTIONS ON: high enough, full roll one way and the other, a pull held, a half circle with the key held and the nose pulled. Prints what came out; nothing may stall, crash or leave the limits
local E = os.getenv; local S = { t0 = 1000, duration = 600, events = {} }; local K = { w = 87, s = 83, a = 65, d = 68 }; local keys = {}; local st, t1, R = 0, 0, { p = 0, g = 0, b = 0, th = -99, lo = 1e9, vmin = 1e9, vmax = 0 }
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.api.FR.keysNow = function() return keys end; F.api.FR.hands = function() return true end end }
S.events[2] = { t = 3, fn = function(F) F.cmd("to force"); F.cmd("to force"); F.cmd("rwy ends CITY 0 -60000 0 -63000 63") end }
local function nx(el) st = st + 1; t1 = el; keys = {} end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end; local w = el - t1
  if st == 0 then if M.phase == "AIR" and s.ra > 35 and not S.a then S.a = el; F.cmd("ap alt 170") end; if S.a and el > S.a + 45 and math.abs(s.vs) < 1.5 then nx(el); F.cmd("ap off") end; return end
  R.lo = math.min(R.lo, s.ra); R.vmin = math.min(R.vmin, s.V); R.vmax = math.max(R.vmax, s.V); R.b = math.max(R.b, math.abs(s.roll)); R.al = math.max(R.al or 0, s.alpha); R.vs = math.max(R.vs or -99, FR.vSlow(s.roll) - s.V)
  local g = 1 + math.rad((s.fpa - (S.f0 or s.fpa)) / 0.05) * s.V / 11; S.f0 = s.fpa; S.gs = (S.gs or 1) + (g - (S.gs or 1)) * 0.15
  if st == 1 then S.p0 = S.p0 or s.roll; if w > 1 then nx(el); S.h0 = s.hdg end
  elseif st == 2 then keys = { [K.d] = true }; R.p = math.max(R.p, s.p); if not R.t45 and s.roll > 0.9 * math.min(45, FR.ml and FR.ml.B1 or 45) then R.t45 = w end; if w > 6 then nx(el) end
  elseif st == 3 then keys = { [K.a] = true }; if s.roll < -30 or w > 12 then R.rev = w; nx(el) end
  elseif st == 4 then if math.abs(s.roll) > 5 then keys = { [s.roll > 0 and K.a or K.d] = w % 0.4 < 0.15 or nil } end; if w > 9 then nx(el); S.y0 = s.y; S.fp = s.fpa end
  elseif st == 5 then keys = { [K.s] = true }; R.g = math.max(R.g, S.gs); R.th = math.max(R.th, s.pitch); if w > 3 then R.up = s.fpa - S.fp; nx(el) end
  elseif st == 6 then keys = { [K.w] = s.fpa > 0 or nil }; if w > 8 then nx(el); S.h0 = s.trk; S.y1 = s.y end
  elseif st == 7 then keys = { [K.d] = true, [K.s] = s.fpa < 1 or nil }; if math.abs((s.trk - S.h0 + 180) % 360 - 180) > 150 or w > 60 then R.half = w; R.dy = s.y - S.y1; nx(el) end
  elseif st == 8 then if w > 6 then keys = {}; S.duration = el end end
end
function S.report(F, SIM) local ok = st == 8 and not SIM.crashed and (R.al or 99) < F.CFG.alphaProt + 0.5 and R.lo > 15
  return ("%s AGILE %s roll %.0f deg/s, to the bank limit %.1f s, other side %.1f s | pull %.1f g, %.0f deg steeper in 3 s | half circle %.0f s, height %+.0f | bank %.0f, V %.0f-%.0f, below slowest by %.1f, angle of attack %.1f of %.1f, lowest %.0f crashed=%s %s"):format(ok and "PASS" or "FAIL", (E("PLANE") or "airliner"):match("[^/]+$"), R.p, R.t45 or -1, R.rev or -1, R.g, R.up or 0, R.half or -1, R.dy or 0, R.b, R.vmin, R.vmax, R.vs or 0, R.al or 0, F.CFG.alphaProt, R.lo, tostring(SIM.crashed), tostring(F.M.msg)) end
return S

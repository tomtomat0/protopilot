-- FLYING BY HAND, DOES THE NOSE COME TO REST? A key for a moment, then hands off, at several speeds: how far the nose still swings from the third to the fourteenth second after it
local E = os.getenv; local S = { t0 = 1000, duration = 420, events = {} }; local K = { w = 87, s = 83, d = 68, a = 65 }; local keys, st, t1, i, R = {}, 0, 0, 0, {}
local FAST = tonumber(E("AFTER") or 150); local P0
local P1 = { { "w", 1.2 }, { "s", 1.2 }, { "w", 2.5, 0.82 }, { "s", 2.5 }, { "d", 2 }, { "a", 2 }, { "w", 1.2, 1.25 }, { "s", 1.2 } }
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -90000 0 -93000 63"); F.api.FR.keysNow = function() return keys end end }
S.events[2] = { t = 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("auto force"); for k, v in (E("MLK") or ""):gmatch("(%d+)=([%d%.%-]+)") do F.api.FR.mlK[tonumber(k)] = tonumber(v) end end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR
  if SIM.crashed then S.duration = math.min(S.duration, el); return end
  if st == 0 then if el > FAST and M.phase == "AIR" and s.ra > 70 and math.abs(s.vs) < 4 then FR.mlTake(); P0 = M.spdSel; st = 1; t1 = el + 6 end; return end
  if st == 1 and el > t1 then i = i + 1; local q = P1[i]; if not q then S.duration = el; st = 9; return end; if q[3] then M.spdSel = math.floor(math.max(P0 * q[3], FR.vMin() * 1.02)) end; t1 = el + (q[3] and 8 or 0); st = 2
  elseif st == 2 and el > t1 then keys = { [K[P1[i][1]]] = true }; t1 = el + P1[i][2]; st = 3
  elseif st == 3 and el > t1 then keys = {}; t1 = el; st = 4; R[i] = { V = s.V, a = 99, b = -99, u = 0, n = 0 }
  elseif st == 4 then local r = R[i]; local th = s.pitch - (FR.ml and FR.ml.f or 0); if el > t1 + 3 then r.a = math.min(r.a, th); r.b = math.max(r.b, th); r.n = r.n + 1; r.u = r.u + math.abs(SIM.q or 0) end; if E("TR") then io.stderr:write(("C %d %.1f V%.0f th%.1f fpa%.1f f%.1f q%.1f ra%.0f\n"):format(i, el - t1, s.V, s.pitch, s.fpa, FR.ml and FR.ml.f or 0, SIM.q or 0, s.ra)) end; if el > t1 + 14 or s.ra < 22 then st = 1; t1 = el + 1; if s.ra < 60 then SIM.y = SIM.y + 90 elseif SIM.y > 200 then SIM.y = SIM.y - 60 end end end
end
function S.report(F, SIM) local o, w = {}, 0; for k, r in ipairs(R) do local d = math.max(r.b - r.a, 0); if k ~= 3 then w = math.max(w, r.u / math.max(r.n, 1)) end; o[k] = ("%s V%.0f %.1f/%.1f"):format(P1[k][1], r.V, d, r.u / math.max(r.n, 1)) end
  return ("%s CALM %s worst %.2f deg/s | %s"):format(w < 1 and not SIM.crashed and i > #P1 and "PASS" or "FAIL", (E("PLANE") or "airliner"):match("[^/]+$"), w, table.concat(o, ", ")) end
return S

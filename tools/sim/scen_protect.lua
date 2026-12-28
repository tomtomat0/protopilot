-- FLYING BY HAND, THE PROTECTIONS. Without OFF: random keys (each held up to 9 s, also two at once) and random thrust for MIN minutes; whatever he does, it may not hit the ground, stall or fly too fast.
-- OFF=bank|nose|slow|fast|g|gnd: a pilot does exactly what that one guards against, first with it on, then switched off; the other five are off all the time. It must let him with it off, and stop him with it on.
local E = os.getenv; local H; local MIN = tonumber(E("MIN") or 10); math.randomseed(tonumber(E("SEED") or 1)); local OFF = E("OFF")
local S = { t0 = 1000, duration = 200 + MIN * 60, events = {} }; local K = { w = 87, s = 83, a = 65, d = 68, r = 82, f = 70 }
local st, t1, keys, nxt = 0, 0, {}, 0; local X = { ra = 999, V = 0, slow = 9, bank = 0, th = -99, tl = 99, g = 0 }; local R, log, last = {}, {}, nil; local ph, held = 1, 0
function S.init(SIM) if not E("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd("land flat"); F.cmd("rwy ends HOME 0 600 0 -2400 63"); F.cmd("rwy ends CITY 0 -90000 0 -93000 63"); F.api.FR.keysNow = function() return keys end end }
S.events[2] = { t = 3, fn = function(F) for id in pairs(F.AIRPORTS) do if id:find("^CITY/36") then F.cmd("dest " .. id) end end; F.cmd("crz 150"); F.cmd("auto force") end }
local Y0 = (OFF == "gnd" or OFF == "nose") and 130 or 190
local function only(FR, on) for _, v in ipairs(FR.MLP) do FR.setMp(v[1], v[1] == OFF and on) end end
local function fresh() X = { ra = 999, V = 0, slow = 9, bank = 0, th = -99, tl = 99, g = 0 } end
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; local M, s, FR = F.M, F.S, F.api.FR; local m = tostring(M.msg); if m ~= last then last = m; log[#log + 1] = ("%s@%.0f"):format(m, el) end
  if SIM.crashed then S.duration = math.min(S.duration, el + 1); return end
  if st == 0 then if el > 170 and M.phase == "AIR" and s.ra > 60 and math.abs(s.vs) < 2 then st = 1; t1 = el; FR.mlTake(); if not OFF then FR.setMp("gnd", true) end; if OFF then only(FR, true); SIM.y = Y0 end end; return end
  X.ra = math.min(X.ra, s.ra); X.V = math.max(X.V, s.V - (OFF and F.CFG.Vmo or math.max(F.CFG.Vmo, FR.vMin() + 8))); X.y = math.max(X.y or 0, s.y - F.CFG.ceiling); X.slow = math.min(X.slow, s.V / FR.vSlow(s.roll)); X.bank = math.max(X.bank, math.abs(s.roll)); X.th = math.max(X.th, s.pitch); X.tl = math.min(X.tl, s.pitch)
  if E("TR") then local L = FR.ml or {}; H = H or {}; H[#H + 1] = ("%.1f ra%.0f V%.0f fpa%.1f th%.1f bk%.0f f%.1f fx%.1f ff%.1f b%.0f vs%.0f thr%.2f/%s %s ap%s %s%s ail%.2f"):format(el, s.ra, s.V, s.fpa, SIM.th, s.roll, L.f or 0, L.fx or 0, L.ff or 0, L.b or 0, L.vs or 0, FR.thrNow(), M.athr, tostring(L.why), tostring(M.ap), keys[87] and "w" or "", keys[83] and "s" or "", SIM.ail or 0); if #H > 260 then table.remove(H, 1) end; if (el - (t1 or el) > 27 and E("TR") == "end") or s.ra < 7 or (E("TR") == "slow" and s.V < 0.88 * FR.vSlow(s.roll)) then for i = 1, #H, 8 do io.stderr:write(H[i] .. "\n") end; io.stderr:write("====\n"); H = {}; S.duration = el end end
  if FR.fpaR then X.g = math.max(X.g, math.abs(FR.fpaR.r) * s.V / 57.3 / s.grav) end
  if not OFF then
    if el > nxt then keys = {}; nxt = el + math.random() * 9; for _ = 1, 2 do local k = ({ "w", "s", "a", "d", "r", "f", "x", "x" })[math.random(8)]; if K[k] then keys[K[k]] = true end end; if math.random() < 0.06 then F.cmd(math.random() < 0.5 and "athr off" or "athr spd") end end
    if M.ap then FR.mlTake() end; return end      -- (the ground protection hands it to the autopilot: he takes it again at once)
  local T = el - t1; local lim = OFF == "gnd" and 60 or OFF == "fast" and 60 or 28
  keys = {}; local function k(c) keys[K[c]] = true end
  if OFF == "bank" then k("d"); if s.fpa < -1 then k("s") end elseif OFF == "nose" then if T < 0.1 then F.cmd("athr off") end; M.thrMan = 1; k("s") elseif OFF == "slow" then if T < 0.1 then F.cmd("athr off") end; k("f"); if s.fpa < 1 then k("s") end
  elseif OFF == "fast" then if T < 0.1 then F.cmd("athr off") end; k("r"); if s.fpa > -6 then k("w") end elseif OFF == "g" then if T % 8 < 3 then k("s") elseif T % 8 >= 4 and T % 8 < 7 then k("w") end
  elseif OFF == "gnd" then if s.fpa > -4 then k("w") end end
  if T > lim or (OFF == "bank" and math.abs(s.roll) > (ph == 2 and R.on.bank + 10 or 72)) or (OFF ~= "gnd" and s.ra < 30) or (OFF == "nose" and math.abs(s.pitch) > 42) or (OFF == "slow" and X.slow < 0.80) or (OFF == "fast" and X.V > 20) or (OFF == "gnd" and s.ra < 9) then
    if ph == 1 then R.on = X; ph = 2; keys = {}; t1 = el + 40; FR.setMp(nil, true); FR.setMp("gnd", true); st = 2; F.cmd("man"); F.cmd("athr spd"); F.cmd("spd 105"); F.cmd("fpa 1"); F.cmd("bank 0"); SIM.y = math.max(SIM.y, 150)
    else R.off = X; S.duration = el end; return end
end
local ev = S.every
function S.every(F, SIM, P, el) if st == 2 then keys = {}; if SIM.crashed then S.duration = el; return end; if el > t1 then st = 1; t1 = el; SIM.y = Y0; F.api.FR.mlTake(); only(F.api.FR, false); fresh() end; return end; return ev(F, SIM, P, el) end
local function show(x) return x and ("lowest %.0f m, over the ceiling %.0f, bank %.0f, nose %.0f..%.0f, %.2f of the slowest, %.0f over the limit, %.2f g"):format(x.ra, x.y or 0, x.bank, x.tl, x.th, x.slow, x.V, x.g) or "-" end
function S.report(F, SIM)
  local ok; if not OFF then ok = not SIM.crashed and X.ra > 5 and X.bank < 72 and X.slow > 0.8 and X.V < 18 and st == 1
  else local a, b = R.off, R.on; local c = { bank = function() return a.bank > b.bank + 8 and b.bank < 70 end, nose = function() return a.th > b.th + 5 and b.th < 36 end, slow = function() return a.slow < b.slow - 0.06 and b.slow > 0.92 end, fast = function() return a.V > b.V + 8 and b.V < 9 end, g = function() return a.g > b.g * 1.35 end, gnd = function() return a.ra < 9.5 and b.ra > 9.5 end }; ok = a and b and not SIM.crashed and c[OFF]() end
  return ("%s PROTECT %s %s crashed=%s | %s%s | %s"):format(ok and "PASS" or "FAIL", E("PLANE") or "airliner", OFF or "random", tostring(SIM.crashed), OFF and ("on: " .. show(R.on) .. " / off: " .. show(R.off or X)) or show(X), "", table.concat(log, " "):sub(-tonumber(E("LOGN") or 260))) end
return S

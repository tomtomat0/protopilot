-- a final leg shorter than the usual way down. LEG metres, AGL usual height of its start, SIDE 0 straight in, 1 across, 2 from behind; CURVE, GUST. MIN = the floor must not be below that, GAS = go-arounds allowed, TERR = terrain line, RISK = with OVERRIDE, MAXLO = the floor must be at most that
dofile("tools/sim/lib_air.lua")
local SIDE, LEG = tonumber(os.getenv("SIDE") or 0), tonumber(os.getenv("LEG") or 1200)
local S = { t0 = 1000, duration = 1500, events = {} }; local st, t0, ga, id, last, off = 0, 0, 0, nil, nil, nil; local bad = {}; local G, gx, gz = tonumber(os.getenv("GUST") or 0), 0, 0; math.randomseed(1)
local function chk(n, ok, v) print((ok and "ok   " or "FAIL ") .. n .. "  " .. tostring(v)); if not ok then bad[#bad + 1] = n end end
function S.init(SIM) if not os.getenv("PLANE") then SIM.y = 68.86 end; SIM.th = 0.5; SIM.psi = 0; SIM.onGround = true; SIM.x, SIM.z = 0, 0 end
S.events[1] = { t = 0.5, fn = function(F) F.FUEL.hydOk = true; F.cmd(os.getenv("TERR") and "terrain " .. os.getenv("TERR") or "land flat"); if os.getenv("CURVE") then F.cmd("air use SERVER") end; F.cmd("rwy ends HOME 0 600 0 -2400 63")
  F.cmd(SIDE == 2 and "rwy ends CITY 0 -32400 0 -30000 63" or SIDE == 1 and "rwy ends CITY 0 -30000 2400 -30000 63" or "rwy ends CITY 0 -30000 0 -32400 63") end }
function S.every(F, SIM, P, el)
  if not F then return end; F.FUEL.hydOk = true; F.FUEL.probed = true; local M, FR, A = F.M, F.api.FR, F.api
  if G > 0 then gx = gx * 0.97 + (math.random() - 0.5) * G * 0.5; gz = gz * 0.97 + (math.random() - 0.5) * G * 0.5; P.windX, P.windZ = gx, gz end
  local m = tostring(M.msg); if m:find("GO AROUND") and m ~= last then ga = ga + 1; print(m) end; last = m
  if st == 0 and el > 3 then st, t0 = 1, el
    for i in pairs(F.AIRPORTS) do if i:find(SIDE == 2 and "^CITY/18" or SIDE == 1 and "^CITY/09" or "^CITY/36") then id = i end end
    F.cmd("dest " .. id); local r = F.AIRPORTS[id]; local TR, RK = os.getenv("TERR"), os.getenv("RISK"); if TR then r.clr = true end; FR.appSet(id, "fafAgl", tonumber(os.getenv("AGL") or 200)); if os.getenv("RISK") then FR.setRisk(true) end
    local lo, LO, usual, _, LR = FR.ifMin(r); if TR then chk("short enough", LO <= tonumber(os.getenv("MAXLO") or 2900), LO); chk("shorter with OVERRIDE", LR < LO - 800, LR) else chk("may be shorter than the usual way down", LO < usual - 300, LO .. " of " .. usual) end; if RK then LO = LR end
    if os.getenv("MIN") then chk("not below what the aircraft needs", LO >= tonumber(os.getenv("MIN")), LO) end
    LEG = math.max(LEG, LO); local e = tostring(FR.appSet(id, "ifDist", LEG)); if TR and RK then chk("warns first", e:find("UNDER THE TERRAIN LINE") and e:find("AGAIN = GO"), e); e = tostring(FR.appSet(id, "ifDist", LEG)) end
    if TR and not RK then chk("says so", e:find("STEEPER"), e) elseif LEG < usual then chk("says so", e:find("LOWER THAN USUAL"), e) end
    if RK then chk("refused", tostring(FR.appSet(id, "ifDist", LO - 60)):find("NOT EVEN WITH OVERRIDE"), LO) else FR.appSet(id, "ifDist", 100); chk("not shorter than possible", math.abs(A.APP(r).ifDist - LO) < (TR and 200 or 2), A.APP(r).ifDist) end
    for _ = 1, RK and 2 or 1 do FR.appSet(id, "ifDist", LEG) end; local q = A.APP(r); chk("as short as said", math.abs(q.ifDist - LEG) < (TR and not RK and 200 or 2), q.ifDist); S.leg = q.ifDist; chk("starts down inside it", q.fafDist <= q.ifDist - 299 and q.fafAgl >= 39, ("%.0f m, %.0f high"):format(q.fafDist, q.fafAgl))
    F.cmd("auto") end
  if st == 1 and os.getenv("TERR") and not os.getenv("RISK") and M.phase == "AIR" and SIM.z < -15000 then if SIDE == 0 and SIM.z > -30000 + S.leg + 100 or SIDE == 1 and math.abs(SIM.z + 30000) > 400 then S.low = math.min(S.low or 1e9, SIM.y) end end
  if st == 1 and M.phase == "ROLLOUT" and not off then off = SIDE == 1 and SIM.z + 30000 or SIM.x end
  if st == 1 and M.phase == "PARKED" and el > t0 + 60 then st = 2; S.duration = el + 1 end
end
function S.report(F, SIM) chk("landed there", st == 2 and off and math.abs(off) < 8 and not SIM.crashed, ("%s %.1f beside the middle, %s"):format(F.M.phase, off or -999, tostring(F.M.msg))); if S.low then chk("above the terrain line until the final", S.low > tonumber(os.getenv("TERR")), S.low) end; chk("go-arounds", ga <= tonumber(os.getenv("GAS") or 0), ga); return #bad == 0 and "ALL PASS" or "FAIL " .. table.concat(bad, "; ") end
return S
